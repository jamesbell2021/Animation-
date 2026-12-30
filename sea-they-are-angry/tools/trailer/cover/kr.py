"""The kraken for the cover: its hide, its eyes and its arms, from the game's own models and
paint (art/characters/kraken), done over for daylight. cover_scene.py puts it together."""
import math, os, sys
import bpy, bmesh
import numpy as np
from mathutils import Matrix, Vector

GAME = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../.."))
KR = GAME + "/art/characters/kraken/"
TEX = GAME + "/art/textures/scans/"

# ---------------------------------------------------------------- small helpers

def to_b(p):
    """The game's axes (y up, -z ahead) to Blender's (z up)."""
    p = np.asarray(p, np.float64)
    return np.stack([p[..., 0], -p[..., 2], p[..., 1]], -1)


def link(ob, coll=None):
    (coll or bpy.context.scene.collection).objects.link(ob)
    return ob


def mesh(name, v, f, uv=None, coll=None, smooth=True):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(map(float, p)) for p in v], [], [tuple(int(i) for i in q) for q in f])
    me.update()
    if uv is not None:
        lay = me.uv_layers.new(name="UVMap")
        li = np.empty(len(me.loops), np.int64)
        me.loops.foreach_get("vertex_index", li)
        lay.data.foreach_set("uv", np.asarray(uv, np.float32)[li].ravel())
    if smooth:
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    return link(bpy.data.objects.new(name, me), coll)


class Nodes:
    """A material's nodes, joined up with as little said as possible."""

    def __init__(self, name):
        self.m = bpy.data.materials.new(name)
        self.m.use_nodes = True
        self.t = self.m.node_tree
        self.t.nodes.clear()
        self.out = self.t.nodes.new("ShaderNodeOutputMaterial")

    def n(self, kind, _in=None, **props):
        x = self.t.nodes.new("ShaderNode" + kind)
        for k, v in props.items():
            setattr(x, k, v)
        for k, v in (_in or {}).items():
            s = x.inputs[k]
            if isinstance(v, bpy.types.NodeSocket):
                self.t.links.new(v, s)
            elif v is not None:
                s.default_value = v
        return x

    def join(self, a, b):
        self.t.links.new(a, b)

    def math(self, op, a, b=0.0, c=0.0, clamp=False):
        x = self.t.nodes.new("ShaderNodeMath")
        x.operation = op
        x.use_clamp = clamp
        for i, v in enumerate((a, b, c)):
            if isinstance(v, bpy.types.NodeSocket):
                self.t.links.new(v, x.inputs[i])
            else:
                x.inputs[i].default_value = v
        return x.outputs[0]

    def mix(self, k, a, b, how="MIX"):
        x = self.t.nodes.new("ShaderNodeMix")
        x.data_type = "RGBA"
        x.blend_type = how
        for s, v in ((x.inputs[0], k), (x.inputs[6], a), (x.inputs[7], b)):
            if isinstance(v, bpy.types.NodeSocket):
                self.t.links.new(v, s)
            else:
                s.default_value = v if not isinstance(v, tuple) else (*v, 1.0) if len(v) == 3 else v
        return x.outputs[2]

    def ramp(self, k, stops, interp="LINEAR"):
        x = self.t.nodes.new("ShaderNodeValToRGB")
        x.color_ramp.interpolation = interp
        e = x.color_ramp.elements
        while len(e) > 1:
            e.remove(e[-1])
        e[0].position, e[0].color = stops[0][0], (*stops[0][1], 1.0)
        for p, c in stops[1:]:
            q = e.new(p)
            q.color = (*c, 1.0)
        self.t.links.new(k, x.inputs[0])
        return x.outputs[0]

    def image(self, path, linear=False, vector=None, **props):
        x = self.t.nodes.new("ShaderNodeTexImage")
        x.image = bpy.data.images.load(path, check_existing=True)
        if linear:
            x.image.colorspace_settings.name = "Non-Color"
        x.image.alpha_mode = "CHANNEL_PACKED"
        for k, v in props.items():
            setattr(x, k, v)
        if vector is not None:
            self.t.links.new(vector, x.inputs[0])
        return x

    def surface(self, s, disp=None):
        self.t.links.new(s, self.out.inputs["Surface"])
        if disp is not None:
            self.t.links.new(disp, self.out.inputs["Displacement"])
        return self.m


# ---------------------------------------------------------------- the kraken's hide

HIDE_GAIN = 2.1      # its paint is for a night: brighter, for a day


def wet_hide(m, col, rough, normal, spec=0.6, coat=0.35):
    """Skin with the wet lying on it."""
    b = m.n("BsdfPrincipled", {"Base Color": col, "Roughness": rough, "Normal": normal,
        "Specular IOR Level": spec, "Coat Weight": coat, "Coat Roughness": 0.10, "Coat IOR": 1.33,
        "Subsurface Weight": 0.10, "Subsurface Radius": (0.35, 0.16, 0.10), "Subsurface Scale": 0.35})
    return b


def hide_paint(m, tex, gain=HIDE_GAIN):
    """Its own paint, brighter and richer than in the game."""
    c = m.n("HueSaturation", {"Hue": 0.5, "Saturation": 1.45, "Value": gain, "Color": tex.outputs["Color"]}).outputs[0]
    return c


def head_material():
    m = Nodes("hide")
    uv = m.n("UVMap", uv_map="UVMap").outputs[0]
    a = m.image(KR + "kraken_head_albedo.png", vector=uv)
    a.image.colorspace_settings.name = "sRGB"
    nt = m.image(KR + "kraken_head_normal.png", linear=True, vector=uv)
    sep = m.n("SeparateColor", {"Color": nt.outputs["Color"]})
    # The normals are in the head's own space, in the game's axes: x, -z, y here.
    s = [m.math("SUBTRACT", m.math("MULTIPLY", sep.outputs[i], 2.0), 1.0) for i in range(3)]
    v = m.n("CombineXYZ", {"X": s[0], "Y": m.math("MULTIPLY", s[2], -1.0), "Z": s[1]}).outputs[0]
    w = m.n("VectorTransform", {"Vector": v}, vector_type="NORMAL", convert_from="OBJECT", convert_to="WORLD").outputs[0]
    own = m.n("NewGeometry").outputs["Normal"]
    pick = m.math("GREATER_THAN", nt.outputs["Alpha"], 0.5)
    mx = m.n("Mix", data_type="VECTOR")
    m.join(pick, mx.inputs[0]); m.join(own, mx.inputs[4]); m.join(w, mx.inputs[5])
    n = m.n("VectorMath", {0: mx.outputs[1]}, operation="NORMALIZE").outputs[0]
    # Pores and pebbling finer than its texture.
    co = m.n("TexCoord").outputs["Object"]
    fine = m.n("TexVoronoi", {"Vector": co, "Scale": 7.0}, feature="SMOOTH_F1").outputs["Distance"]
    grit = m.n("TexNoise", {"Vector": co, "Scale": 22.0, "Detail": 4.0}).outputs[0]
    h = m.math("ADD", m.math("MULTIPLY", fine, 0.6), m.math("MULTIPLY", grit, 0.4))
    n = m.n("Bump", {"Height": h, "Strength": 0.35, "Distance": 0.05, "Normal": n}).outputs[0]
    b = wet_hide(m, hide_paint(m, a), m.math("MULTIPLY", a.outputs["Alpha"], 0.8), n)
    return m.surface(b.outputs[0])


def arm_material(name="arm", gain=HIDE_GAIN):
    m = Nodes(name)
    uv = m.n("UVMap", uv_map="UVMap").outputs[0]
    a = m.image(KR + "kraken_arm_albedo.png", vector=uv)
    a.image.colorspace_settings.name = "sRGB"
    nt = m.image(KR + "kraken_arm_normal.png", linear=True, vector=uv)
    n = m.n("NormalMap", {"Color": nt.outputs["Color"], "Strength": 1.3}, uv_map="UVMap").outputs[0]
    co = m.n("TexCoord").outputs["Object"]
    fine = m.n("TexVoronoi", {"Vector": co, "Scale": 8.0}, feature="SMOOTH_F1").outputs["Distance"]
    n = m.n("Bump", {"Height": fine, "Strength": 0.22, "Distance": 0.04, "Normal": n}).outputs[0]
    b = wet_hide(m, hide_paint(m, a, gain), m.math("MULTIPLY", a.outputs["Alpha"], 0.85), n)
    return m.surface(b.outputs[0])


# ---------------------------------------------------------------- one arm, as fine as you like

ARM_LEN, ARM_THICK, ARM_TIP, STRIP, KINDS = 20.0, 1.28, 0.10, 0.84, 6


def arm_radius(s):
    return ARM_THICK + (ARM_TIP - ARM_THICK) * np.asarray(s, np.float64) ** 0.92


def section(a):
    x, y = np.cos(a), np.sin(a)
    low = y < 0
    return np.where(low, x * (1.0 + 0.05 * np.abs(y)), x), np.where(low, y * 0.78, y)


def catmull(p, n):
    """n points evenly along a smooth curve through p."""
    p = np.asarray(p, np.float64)
    q = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
    fine = []
    for i in range(1, len(q) - 2):
        a, b, c, d = q[i - 1], q[i], q[i + 1], q[i + 2]
        # (Centripetal: no loops where the points crowd.)
        t0 = 0.0
        t1 = t0 + max(np.linalg.norm(b[:3] - a[:3]), 1e-6) ** 0.5
        t2 = t1 + max(np.linalg.norm(c[:3] - b[:3]), 1e-6) ** 0.5
        t3 = t2 + max(np.linalg.norm(d[:3] - c[:3]), 1e-6) ** 0.5
        t = np.linspace(t1, t2, 60, endpoint=False)[:, None]
        A1 = (t1 - t) / (t1 - t0) * a + (t - t0) / (t1 - t0) * b
        A2 = (t2 - t) / (t2 - t1) * b + (t - t1) / (t2 - t1) * c
        A3 = (t3 - t) / (t3 - t2) * c + (t - t2) / (t3 - t2) * d
        B1 = (t2 - t) / (t2 - t0) * A1 + (t - t0) / (t2 - t0) * A2
        B2 = (t3 - t) / (t3 - t1) * A2 + (t - t1) / (t3 - t1) * A3
        fine.append((t2 - t) / (t2 - t1) * B1 + (t - t1) / (t2 - t1) * B2)
    fine.append(q[-2][None])
    f = np.vstack(fine)
    # A little smoothing, then even steps.
    for _ in range(12):
        f[1:-1] = 0.5 * f[1:-1] + 0.25 * (f[:-2] + f[2:])
    d = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(f[:, :3], axis=0), axis=1))])
    at = np.linspace(0, d[-1], n)
    return np.stack([np.interp(at, d, f[:, k]) for k in range(f.shape[1])], 1), d[-1]


def arm(name, points, mat, girth=1.0, coll=None, sides=40, rings=420, seed=0, tip=1.0):
    """An arm along points: rows of x, y, z (Blender's), the way its suckers face there
    (x, y, z), and optionally how thick it is there against the usual."""
    pts = np.asarray([list(p) + [1.0] * (7 - len(p)) for p in points], np.float64)
    c, length = catmull(pts, rings)
    P, D, G = c[:, :3], c[:, 3:6], c[:, 6]
    T = np.gradient(P, axis=0)
    T /= np.linalg.norm(T, axis=1, keepdims=True)
    up = -(D - (D * T).sum(1, keepdims=True) * T)
    up /= np.maximum(np.linalg.norm(up, axis=1, keepdims=True), 1e-6)
    side = np.cross(T, up)
    s = np.linspace(0, 1, rings)
    r = arm_radius(s) * girth * G
    r *= 1.0 - 0.8 * np.clip((s - 0.93) / 0.07, 0, 1) ** 2 * 0.6
    r *= 1.0 + 0.03 * np.sin(s * 41.0 + seed)
    a = math.pi / 2 + 2 * math.pi * np.arange(sides + 1) / sides
    x, y = section(a)
    v = (P[:, None] + side[:, None] * (x[None, :, None] * r[:, None, None]) + up[:, None] * (y[None, :, None] * r[:, None, None]))
    n = sides + 1
    uv = np.stack([np.broadcast_to(s[:, None], (rings, n)), np.broadcast_to(1.0 - STRIP * np.arange(n)[None] / sides, (rings, n))], -1)
    V = list(v.reshape(-1, 3)); UV = list(uv.reshape(-1, 2)); F = []
    for i in range(rings - 1):
        for k in range(sides):
            F.append((i * n + k, (i + 1) * n + k, (i + 1) * n + k + 1, i * n + k + 1))
    V.append(P[-1] + T[-1] * r[-1] * 0.8); UV.append((1.0, 1.0 - STRIP * 0.5))
    for k in range(sides):
        F.append(((rings - 1) * n + k, len(V) - 1, (rings - 1) * n + k + 1))
    # The suckers: a rim that stands up, a ridged face and a deep hole.
    rnd = np.random.RandomState(5 + seed)
    cell = 1.0 - STRIP
    rel = length / ARM_LEN
    m = 22
    prof = [(-0.25, 0.80), (0.10, 0.98), (0.34, 1.04), (0.47, 0.98), (0.48, 0.86), (0.38, 0.74), (0.30, 0.56), (0.24, 0.40), (0.02, 0.32), (-0.22, 0.22), (-0.30, 0.0)]
    for row in (0, 1):
        ss = 0.07 + (0.0 if row else 0.018)
        while ss < 0.972:
            f = ss * (rings - 1)
            i = min(int(f), rings - 2); u = f - i
            rr = r[i] + (r[i + 1] - r[i]) * u
            size = rr * 0.36 * (0.92 + 0.16 * rnd.random_sample())
            an = math.radians(-90 + (1 if row else -1) * 33)
            sx, sy = section(np.array(an)); sx, sy = float(sx), float(sy)
            C = P[i] + (P[i + 1] - P[i]) * u
            sd, uu, tt = side[i], up[i], T[i]
            c0 = C + (sd * sx + uu * sy) * rr * 0.97
            nn = sd * sx * 0.75 + uu * sy * 1.25
            nn /= np.linalg.norm(nn)
            nn = nn + tt * rnd.uniform(-0.12, 0.12); nn /= np.linalg.norm(nn)
            t = tt - nn * (tt @ nn); t /= np.linalg.norm(t)
            b = np.cross(nn, t)
            kind = rnd.randint(KINDS)
            cu, cv = (kind + 0.5) * cell, cell * 0.5
            start = len(V)
            for h, k in prof[:-1]:
                for j in range(m):
                    q = 2 * math.pi * j / m
                    wob = 1.0 + 0.05 * math.sin(3 * q + kind) + 0.03 * math.sin(7 * q + kind * 2)
                    d = b * math.cos(q) + t * math.sin(q)
                    V.append(c0 + nn * h * size + d * k * size * wob)
                    UV.append((cu + math.cos(q) * min(k, 1.0) * cell * 0.47, cv + math.sin(q) * min(k, 1.0) * cell * 0.47))
            V.append(c0 + nn * prof[-1][0] * size); UV.append((cu, cv))
            rows = len(prof) - 1
            for i2 in range(rows - 1):
                for j in range(m):
                    F.append((start + i2 * m + j, start + i2 * m + (j + 1) % m, start + (i2 + 1) * m + (j + 1) % m, start + (i2 + 1) * m + j))
            for j in range(m):
                F.append((start + (rows - 1) * m + j, start + (rows - 1) * m + (j + 1) % m, start + rows * m))
            ss += max(rr * 0.80, 0.16) / length
    ob = mesh(name, V, F, UV, coll)
    ob.data.materials.append(mat)
    return ob


# ---------------------------------------------------------------- its eyes

def eye_material(path, glow=1.6):
    m = Nodes("eye")
    co = m.n("TexCoord").outputs["Object"]
    sep = m.n("SeparateXYZ", {"Vector": co})
    # The ball looks along its own +Y (the game's -z).
    u = m.math("ADD", m.math("MULTIPLY", sep.outputs[0], 0.5), 0.5)
    v = m.math("ADD", m.math("MULTIPLY", sep.outputs[2], 0.5), 0.5)
    t = m.image(path, vector=m.n("CombineXYZ", {"X": u, "Y": v}).outputs[0])
    # (Little shine on it: the sky in its pupils made them grey.)
    b = m.n("BsdfPrincipled", {"Base Color": t.outputs[0], "Roughness": 0.12, "Specular IOR Level": 0.1, "Coat Weight": 0.12,
        "Coat Roughness": 0.03, "Emission Color": t.outputs[0], "Emission Strength": glow})
    return m.surface(b.outputs[0])
