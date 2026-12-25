"""The wildlife: seabirds, fish, seals, a porpoise, a minke whale, a jellyfish and a shore
crab, each a mesh lofted along a spine and a painted texture, written to art/wildlife/*.glb.

    blender -b --python art/source/wildlife/build_wildlife.py [-- name name ...]

Nothing here has bones. Wings are parts turned by code (scenes/world/gull.gd), and what
swims is bent in the vertex shader (shaders/swimmer.gdshader), so a shoal is one draw.

Everything is written in the game's own axes (x right, y up, nose along -z) and turned to
Blender's on the way out. Fish are one metre long and scaled by the game.
"""
import math
import os
import sys

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "..", "..", "wildlife"))
TEX = 512

# ---- noise ----


def grid_noise(h, w, cy, cx, seed, wrap=False):
    r = np.random.default_rng(seed)
    g = r.random((cy + 2, cx + 2))
    y = np.linspace(0, cy, h, endpoint=False)
    x = np.linspace(0, cx, w, endpoint=False)
    yi, xi = y.astype(int), x.astype(int)
    fy, fx = y - yi, x - xi
    fy, fx = (fy * fy * (3 - 2 * fy))[:, None], (fx * fx * (3 - 2 * fx))[None, :]
    a, b = g[yi][:, xi], g[yi][:, xi + 1]
    c, d = g[yi + 1][:, xi], g[yi + 1][:, xi + 1]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy


def fbm(h, w, cy, cx, seed, octaves=4):
    out, amp, tot = np.zeros((h, w)), 1.0, 0.0
    for o in range(octaves):
        out += grid_noise(h, w, cy << o, cx << o, seed + o) * amp
        tot += amp
        amp *= 0.5
    return out / tot


def sm(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mix(a, b, k):
    return a + (b - a) * k[..., None]


def rgb(*c):
    return np.array(c, float)


# ---- the sheet: where on the texture each part is painted ----
# The body takes the bottom (v 0 to 0.5), a wing's or fin's upper side the band above it,
# the under side the next, and the top has eight plain swatches.
BODY_V = (0.0, 0.5)
TOP_V = (0.515, 0.695)
UNDER_V = (0.71, 0.885)
SWATCH_V = (0.9, 1.0)


def in_band(band, u, k):
    return (u, band[0] + (band[1] - band[0]) * k)


def swatch(i):
    return ((i + 0.5) / 8.0, 0.95)


# ---- meshes ----


class Mesh:
    def __init__(self):
        self.v, self.f, self.uv = [], [], []

    def face(self, idx, uvs):
        self.f.append(tuple(idx))
        self.uv.append(list(uvs))

    def loft(self, spine, segs=16, band=BODY_V, whole=False, close=True, su=(0.0, 1.0), power=2.0):
        """spine: rows of (s, y, z, up, down, half width): how far along (for the paint),
        where its middle is, and its reach above, below and to each side. The paint runs
        nose to tail across, back to belly up; both sides share it."""
        rows = np.array(spine, float)
        p = rows[:, 1:3]
        t = np.gradient(p, axis=0)
        t /= np.maximum(np.linalg.norm(t, axis=1, keepdims=True), 1e-9)
        base = len(self.v)
        n = len(rows)
        for i, (s, y, z, up, dn, w) in enumerate(rows):
            # The ring's own "up": square to the way the spine runs here.
            ty, tz = t[i]
            uy, uz = tz, -ty
            for j in range(segs):
                a = math.tau * j / segs
                c, q = math.cos(a), math.sin(a)
                c2 = math.copysign(abs(c) ** (2 / power), c)
                q2 = math.copysign(abs(q) ** (2 / power), q)
                r = up if c2 > 0 else dn
                self.v.append((q2 * w, y + uy * c2 * r, z + uz * c2 * r))

        def uv(i, j):
            h = j / segs * 2.0
            h = h if h <= 1.0 else 2.0 - h
            k = min(max(h, 0.01), 0.99)
            u = su[0] + (su[1] - su[0]) * min(max(rows[i][0], 0.003), 0.997)
            return in_band(band, u, k)
        for i in range(n - 1):
            for j in range(segs):
                k = (j + 1) % segs
                self.face([base + i * segs + j, base + i * segs + k, base + (i + 1) * segs + k, base + (i + 1) * segs + j],
                          [uv(i, j), uv(i, j + 1), uv(i + 1, j + 1), uv(i + 1, j)])
        if close:
            for i, flip in ((0, True), (n - 1, False)):
                m = len(self.v)
                self.v.append((0.0, rows[i][1], rows[i][2]))
                for j in range(segs):
                    k = (j + 1) % segs
                    q = [m, base + i * segs + j, base + i * segs + k]
                    uu = [uv(i, segs // 4), uv(i, j), uv(i, j + 1)]
                    if flip:
                        q, uu = [q[0], q[2], q[1]], [uu[0], uu[2], uu[1]]
                    self.face(q, uu)

    def sheet(self, rows, uvs, two_sided_band=None):
        """A thin thing from a grid of points. With a second band, an under side too."""
        for side in range(2 if two_sided_band else 1):
            base = len(self.v)
            n, m = len(rows), len(rows[0])
            for r in rows:
                for q in r:
                    self.v.append((q[0], q[1] - 0.0015 * side, q[2]) if two_sided_band else tuple(q))
            for i in range(n - 1):
                for j in range(m - 1):
                    q = [base + i * m + j, base + i * m + j + 1, base + (i + 1) * m + j + 1, base + (i + 1) * m + j]
                    uu = [uvs[i][j], uvs[i][j + 1], uvs[i + 1][j + 1], uvs[i + 1][j]]
                    if side:
                        uu = [(a, two_sided_band[0] + (b - TOP_V[0]) / (TOP_V[1] - TOP_V[0]) * (two_sided_band[1] - two_sided_band[0])) for a, b in uu]
                        q, uu = q[::-1], uu[::-1]
                    self.face(q, uu)

    def ball(self, c, r, sw, squash=(1, 1, 1), segs=10, rings=6, look=None, sw2=None, cut=0.0):
        """A ball of one swatch. With `look` (a direction) and `sw2`, the part facing that
        way beyond `cut` (a cosine) is the second swatch: an eye with its pupil."""
        base = len(self.v)
        look = None if look is None else np.array(look, float) / np.linalg.norm(look)
        # The poles lie along `look`, so the pupil is round.
        ax = look if look is not None else np.array([0.0, 1.0, 0.0])
        o = np.array([0.0, 0.0, 1.0]) if abs(ax[2]) < 0.9 else np.array([1.0, 0.0, 0.0])
        b1 = np.cross(ax, o)
        b1 /= np.linalg.norm(b1)
        b2 = np.cross(ax, b1)
        for i in range(rings + 1):
            t = math.pi * i / rings
            for j in range(segs):
                a = math.tau * j / segs
                d = ax * math.cos(t) + (b1 * math.cos(a) + b2 * math.sin(a)) * math.sin(t)
                self.v.append(tuple(np.array(c) + d * r * np.array(squash)))
        for i in range(rings):
            u = swatch(sw2 if sw2 is not None and math.cos(math.pi * (i + 0.5) / rings) > cut else sw)
            for j in range(segs):
                k = (j + 1) % segs
                self.face([base + i * segs + j, base + i * segs + k, base + (i + 1) * segs + k, base + (i + 1) * segs + j], [u] * 4)

    def tube(self, pts, radii, sw, segs=6):
        rows = []
        p = np.array(pts, float)
        base = len(self.v)
        t = np.gradient(p, axis=0)
        for i in range(len(p)):
            d = t[i] / max(np.linalg.norm(t[i]), 1e-9)
            o = np.array([1.0, 0.0, 0.0]) if abs(d[0]) < 0.9 else np.array([0.0, 1.0, 0.0])
            a = np.cross(d, o)
            a /= np.linalg.norm(a)
            b = np.cross(d, a)
            for j in range(segs):
                an = math.tau * j / segs
                self.v.append(tuple(p[i] + (a * math.cos(an) + b * math.sin(an)) * radii[i]))
        u = swatch(sw)
        for i in range(len(p) - 1):
            for j in range(segs):
                k = (j + 1) % segs
                self.face([base + i * segs + j, base + i * segs + k, base + (i + 1) * segs + k, base + (i + 1) * segs + j], [u] * 4)
        for i in (0, len(p) - 1):
            self.face([base + i * segs + j for j in range(segs)], [u] * segs)


def smooth_rows(ctrl, n):
    """Rows between the given ones, eased (Catmull-Rom), at even steps along."""
    c = np.array(ctrl, float)
    s = np.linspace(c[0, 0], c[-1, 0], n)
    # A finer step at the nose, where it turns quickly.
    k = np.linspace(0, 1, n)
    s = c[0, 0] + (c[-1, 0] - c[0, 0]) * (k * 0.55 + 0.45 * (1 - np.cos(k * math.pi)) / 2)
    out = [s]
    for col in range(1, c.shape[1]):
        m = np.gradient(c[:, col], c[:, 0])
        i = np.clip(np.searchsorted(c[:, 0], s, side="right") - 1, 0, len(c) - 2)
        h = c[i + 1, 0] - c[i, 0]
        t = (s - c[i, 0]) / h
        a, b = c[i, col], c[i + 1, col]
        out.append((2 * t**3 - 3 * t**2 + 1) * a + (t**3 - 2 * t**2 + t) * h * m[i] + (-2 * t**3 + 3 * t**2) * b + (t**3 - t**2) * h * m[i + 1])
    r = np.stack(out, 1)
    if r.shape[1] >= 6:
        r[:, 3:6] = np.maximum(r[:, 3:6], 0.0008)
    return r


def write(name, parts, img):
    """One .glb: a mesh for each part, sharing the painted sheet."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    im = bpy.data.images.new(name, TEX, TEX)
    px = np.ones((TEX, TEX, 4), np.float32)
    px[..., :3] = np.clip(img, 0, 1)
    im.pixels.foreach_set(px.ravel())
    im.update()
    im.pack()
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = im
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.5
    for part, m in parts.items():
        me = bpy.data.meshes.new(part)
        me.from_pydata([(x, -z, y) for x, y, z in m.v], [], m.f)
        uvl = me.uv_layers.new(name="UVMap")
        i = 0
        for poly in m.uv:
            for u in poly:
                uvl.data[i].uv = u
                i += 1
        me.materials.append(mat)
        me.validate()
        for p in me.polygons:
            p.use_smooth = True
        ob = bpy.data.objects.new(part, me)
        bpy.context.scene.collection.objects.link(ob)
        # Every face outward.
        bpy.context.view_layer.objects.active = ob
        ob.select_set(True)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.remove_doubles(threshold=0.00005)
        bpy.ops.object.mode_set(mode="OBJECT")
        ob.select_set(False)
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB", export_yup=True,
                              export_animations=False, export_image_format="AUTO")
    print("WROTE", name, sum(len(m.f) for m in parts.values()), "faces")


# ---- paint ----


def new_sheet(swatches):
    img = np.zeros((TEX, TEX, 3))
    h0 = int(SWATCH_V[0] * TEX)
    for i, c in enumerate(swatches):
        img[h0 - 6:, i * TEX // 8:(i + 1) * TEX // 8] = c
    return img


def band_px(band):
    return int(band[0] * TEX), int(band[1] * TEX)


def body_axes(band=BODY_V):
    a, b = band_px(band)
    h = (np.arange(b - a) + 0.5) / (b - a)
    s = (np.arange(TEX) + 0.5) / TEX
    S, H = np.meshgrid(s, h)
    return S, H


def put(img, band, col):
    a, b = band_px(band)
    img[a:b] = col
    # (Bled up into the gap, so nothing between shows at a distance.)
    img[b:b + 6] = col[-1]
    img[max(0, a - 2):a] = col[0]


# ---- birds ----


def bird_paint(b):
    S, H = body_axes()
    n = fbm(*S.shape, 10, 24, 5)
    fine = fbm(*S.shape, 40, 60, 9, 2)
    img = new_sheet(b["swatches"])
    put(img, BODY_V, np.clip(b["body"](S, H, n) * (0.93 + 0.14 * fine)[..., None], 0, 1))
    for band, key in ((TOP_V, "wing_top"), (UNDER_V, "wing_under")):
        U, V = body_axes(band)
        nn = fbm(*U.shape, 8, 40, 14)
        c = b[key](U, V, nn)
        # Flight feathers: a line between each, fanning along the hand; over them, the
        # coverts in rows like slates.
        vane = np.abs(((U * 34 + (V - 0.5) * (2.0 * U)) % 1.0) - 0.5) * 2
        shade = 1 - 0.22 * sm(0.75, 1.0, vane) * sm(0.38, 0.5, V)
        row = V * 14
        sc = ((U * 60 + (np.floor(row) % 2) * 0.5) % 1.0 - 0.5) * 2
        edge = sm(0.55, 0.95, (row % 1.0) + 0.45 * sc * sc)
        shade *= 1 - 0.13 * edge * (1 - sm(0.4, 0.5, V))
        shade *= 0.95 + 0.1 * nn
        put(img, band, np.clip(c * shade[..., None], 0, 1))
    return img


def bird_eye(m, at, r, sw_ring, sw_pupil, out=(1, 0.1, -0.25)):
    for s in (-1, 1):
        m.ball((at[0] * s, at[1], at[2]), r, sw_ring, look=(out[0] * s, out[1], out[2]), sw2=sw_pupil, cut=0.35, segs=10, rings=8)


def bird_bill(m, at, length, w, h, droop, sw_top, sw_low, sw_tip=None, pitch=0.0):
    """Two mandibles from the face, the upper hooked down over the lower at the tip."""
    x0, y0, z0 = 0.0, at[0], at[1]
    n = 9
    for part in range(2):
        rows = []
        for i in range(n):
            t = i / (n - 1)
            taper = (1 - t) ** 0.7
            y = y0 + pitch * t - droop * t**4 * (1 if part == 0 else 0.0)
            up = h * (0.62 if part == 0 else 0.1) * taper + 0.0006
            dn = h * (0.06 if part == 0 else 0.42) * taper + 0.0006
            zz = z0 - length * t * (1.0 if part == 0 else 0.92)
            rows.append((t, y, zz, up, dn, w * taper + 0.0006))
        base = len(m.f)
        m.loft(rows, 8)
        for k in range(base, len(m.f)):
            far = np.mean([m.v[i][2] for i in m.f[k]]) < z0 - length * 0.72
            u = swatch(sw_tip if (sw_tip is not None and far) else (sw_top if part == 0 else sw_low))
            m.uv[k] = [u] * len(m.uv[k])


def bird_wing(length_in, length_out, lead, trail, notch):
    """The arm and the hand as two parts, x out from their joints. `lead` and `trail` give
    the edges (z) at how far out along the whole wing (0 to 1)."""
    whole = length_in + length_out
    parts = []
    for a, b in ((0.0, length_in), (length_in, whole)):
        m = Mesh()
        nx = 26 if a else 14
        rows, uvs = [], []
        for i in range(nx + 1):
            x = a + (b - a) * i / nx
            u = x / whole
            z0, z1 = lead(u), trail(u)
            # Between the flight feathers' ends the edge goes in a little.
            z1 -= notch * abs(math.sin(u * 34 * math.pi)) * (0.5 + 1.6 * max(0.0, u - 0.5))
            r, q = [], []
            for j in range(7):
                k = j / 6
                z = z0 + (z1 - z0) * k
                # A wing's section: thick near the front, thin behind, hollow under.
                lift = 0.16 * (z1 - z0) * math.sin(math.pi * min(1.0, k * 1.15) ** 0.7) * (1 - 0.6 * u)
                r.append((x - a, max(lift, 0.0), z))
                q.append(in_band(TOP_V, min(max(u, 0.004), 0.996), min(max(k, 0.02), 0.98)))
            rows.append(r)
            uvs.append(q)
        m.sheet(rows, uvs, UNDER_V)
        # (The front edge has a little thickness to it.)
        m.tube([(p[0][0], p[0][1] - 0.001, p[0][2] + 0.003) for p in rows], [0.012 * whole * (1 - 0.75 * (a + (b - a) * i / nx) / whole) for i in range(nx + 1)], 7, 6)
        for k in range(len(m.f)):
            if m.uv[k][0] == swatch(7):
                u = min(max((a + np.mean([m.v[i][0] for i in m.f[k]])) / whole, 0.004), 0.996)
                m.uv[k] = [in_band(TOP_V, u, 0.05)] * len(m.uv[k])
        parts.append(m)
    return parts


def bird_folded(m, side, x, y, z0, z1, h, drop):
    """A folded wing laid along the body, its tips over the tail."""
    rows = []
    for i in range(14):
        t = i / 13
        r = h * math.sin(math.pi * min(1.0, 0.12 + t * 0.95) ** 0.8) + 0.002
        rows.append((t, y - drop * t, z0 + (z1 - z0) * t, r * 0.75, r, 0.012 * (1 - 0.6 * t)))
    base = len(m.v)
    m.loft(rows, 10, TOP_V)
    for i in range(base, len(m.v)):
        vx, vy, vz = m.v[i]
        t = (vz - z0) / (z1 - z0)
        # It follows the body's side in toward the tail.
        m.v[i] = (side * (x * (1 - 0.72 * max(0.0, t) ** 1.6) + vx * 1.0) , vy, vz)


def bird_legs(m, x, top, z, sw, foot, spread=1.0):
    for s in (-1, 1):
        m.tube([(s * x, top, z), (s * x * 1.05, top * 0.5, z + 0.012), (s * x * 1.1, 0.008, z)], [foot * 0.13, foot * 0.09, foot * 0.1], sw)
        # The web between three toes.
        c = (s * x * 1.1, 0.006, z + 0.004)
        toes = [(c[0] + math.sin(a) * foot * spread, 0.004, c[2] - math.cos(a) * foot) for a in (-0.55 + 0.1 * s, 0.1 * s, 0.55 + 0.1 * s)]
        for t in toes:
            m.tube([c, t], [foot * 0.08, foot * 0.05], sw, 5)
        b = len(m.v)
        m.v += [c, toes[0], toes[1], toes[2]]
        u = swatch(sw)
        for tri in ((0, 1, 2), (0, 2, 3), (0, 2, 1), (0, 3, 2)):
            m.face([b + i for i in tri], [u] * 3)


def tail_fan(m, y, z0, z1, w0, w1, droop=0.0, ub=0.05):
    rows, uvs = [], []
    for i in range(6):
        t = i / 5
        r, q = [], []
        for j in range(9):
            k = j / 8 * 2 - 1
            zz = z0 + (z1 - z0) * t * (1 - 0.1 * k * k) 
            r.append((k * (w0 + (w1 - w0) * t), y - droop * t - 0.004 * abs(k), zz - 0.006 * (j % 2) * (i == 5)))
            q.append(in_band(TOP_V, ub + 0.06 * abs(k), 0.6 + 0.3 * t))
        rows.append(r)
        uvs.append(q)
    m.sheet(rows, uvs, UNDER_V)


WHITE = rgb(0.93, 0.93, 0.9)


def gull():
    grey, black = rgb(0.60, 0.64, 0.69), rgb(0.06, 0.06, 0.07)

    def body(S, H, n):
        c = np.ones(S.shape + (3,)) * WHITE
        back = sm(0.40, 0.47, S) * (1 - sm(0.80, 0.86, S)) * (1 - sm(0.30, 0.40, H + 0.03 * n))
        c = mix(c, grey, back)
        # A little grime: streaks on the crown, shade under.
        c = mix(c, c * 0.86, sm(0.55, 0.8, n) * (1 - sm(0.2, 0.35, S)) * 0.6)
        return mix(c, c * rgb(0.84, 0.87, 0.92), sm(0.65, 1.0, H))

    def top(U, V, n):
        c = np.ones(U.shape + (3,)) * grey
        c = mix(c, WHITE, sm(0.84, 0.9, V) * (1 - sm(0.62, 0.72, U)))
        c = mix(c, WHITE, (1 - sm(0.03, 0.09, V)) * 0.6)
        tip = sm(0.74, 0.8, U + 0.12 * (V - 0.4))
        c = mix(c, black, tip)
        spot = ((U - 0.93) / 0.022) ** 2 + ((V - 0.55) / 0.3) ** 2
        return mix(c, WHITE, (1 - sm(0.7, 1.1, spot)))

    def under(U, V, n):
        c = np.ones(U.shape + (3,)) * WHITE * 0.95
        c = mix(c, grey * 1.15, sm(0.5, 0.7, V) * sm(0.35, 0.6, U) * 0.6)
        return mix(c, black * 1.6, sm(0.80, 0.86, U + 0.1 * (V - 0.4)))
    pal = [rgb(0.92, 0.70, 0.14), rgb(0.80, 0.16, 0.08), rgb(0.85, 0.60, 0.56), black, rgb(0.93, 0.82, 0.35), WHITE, grey, WHITE]
    img = bird_paint({"swatches": pal, "body": body, "wing_top": top, "wing_under": under})
    # Flying: head out along the line of the back.
    fly = Mesh()
    fly.loft(smooth_rows([
        (0.0, 0.050, -0.315, 0.012, 0.012, 0.011), (0.05, 0.055, -0.300, 0.030, 0.026, 0.026), (0.13, 0.056, -0.262, 0.044, 0.038, 0.040),
        (0.22, 0.046, -0.210, 0.043, 0.043, 0.042), (0.32, 0.028, -0.140, 0.055, 0.062, 0.060), (0.46, 0.012, -0.030, 0.072, 0.082, 0.080),
        (0.60, 0.010, 0.070, 0.068, 0.078, 0.076), (0.75, 0.016, 0.170, 0.050, 0.052, 0.056), (0.88, 0.022, 0.250, 0.030, 0.026, 0.036), (1.0, 0.024, 0.320, 0.012, 0.010, 0.022)], 30), 18)
    tail_fan(fly, 0.026, 0.25, 0.42, 0.034, 0.075)
    bird_bill(fly, (0.046, -0.308), 0.066, 0.011, 0.021, 0.011, 0, 0, None)
    fly.ball((0, 0.036, -0.352), 0.0055, 1, (1.2, 0.8, 1.3), 6, 4)
    bird_eye(fly, (0.029, 0.072, -0.283), 0.0085, 4, 3)
    for s in (-1, 1):
        fly.tube([(s * 0.02, -0.055, 0.17), (s * 0.02, -0.03, 0.27)], [0.005, 0.004], 2)
    wi, wo = bird_wing(0.32, 0.44, lambda u: -0.085 - 0.045 * math.sin(math.pi * min(1, u / 0.42)) * (u < 0.42) + 0.17 * max(0, u - 0.42) ** 1.35 * 1.9,
                       lambda u: 0.115 - 0.02 * u + (0.02 if u < 0.42 else 0.02 - 0.0 * u) + 0.095 * max(0.0, u - 0.72) * (1 if u < 0.98 else 0.9), 0.012)
    # Standing: chest up, neck in an S, its head level, wings folded.
    st = Mesh()
    st.loft(smooth_rows([
        (0.0, 0.372, -0.222, 0.012, 0.012, 0.011), (0.05, 0.378, -0.207, 0.030, 0.026, 0.026), (0.12, 0.380, -0.170, 0.043, 0.040, 0.040),
        (0.20, 0.356, -0.130, 0.040, 0.044, 0.041), (0.29, 0.300, -0.108, 0.048, 0.050, 0.050), (0.40, 0.232, -0.064, 0.066, 0.078, 0.074),
        (0.54, 0.196, 0.030, 0.072, 0.086, 0.082), (0.68, 0.186, 0.125, 0.060, 0.068, 0.068), (0.82, 0.186, 0.215, 0.036, 0.036, 0.042), (1.0, 0.184, 0.320, 0.010, 0.010, 0.020)], 34), 18)
    tail_fan(st, 0.186, 0.25, 0.41, 0.03, 0.05, 0.012)
    bird_bill(st, (0.368, -0.215), 0.066, 0.011, 0.021, 0.011, 0, 0, None)
    st.ball((0, 0.358, -0.259), 0.0055, 1, (1.2, 0.8, 1.3), 6, 4)
    bird_eye(st, (0.029, 0.394, -0.190), 0.0085, 4, 3)
    for s in (-1, 1):
        bird_folded(st, s, 0.078, 0.222, -0.075, 0.46, 0.062, 0.022)
    bird_legs(st, 0.034, 0.13, 0.03, 2, 0.052)
    # Afloat (y = 0 is the water): sitting level and high, its neck up, wing tips crossed
    # over the tail and out of the wet.
    sw = Mesh()
    sw.loft(smooth_rows([
        (0.0, 0.222, -0.245, 0.012, 0.012, 0.011), (0.05, 0.228, -0.230, 0.030, 0.026, 0.026), (0.12, 0.230, -0.193, 0.043, 0.040, 0.040),
        (0.20, 0.200, -0.160, 0.040, 0.044, 0.041), (0.29, 0.135, -0.150, 0.048, 0.050, 0.050), (0.40, 0.060, -0.110, 0.066, 0.078, 0.074),
        (0.54, 0.030, -0.010, 0.072, 0.086, 0.084), (0.68, 0.034, 0.095, 0.060, 0.066, 0.070), (0.82, 0.050, 0.195, 0.036, 0.036, 0.042), (1.0, 0.066, 0.300, 0.010, 0.010, 0.020)], 34), 18)
    tail_fan(sw, 0.068, 0.23, 0.39, 0.03, 0.05)
    bird_bill(sw, (0.218, -0.238), 0.066, 0.011, 0.021, 0.011, 0, 0, None)
    sw.ball((0, 0.208, -0.282), 0.0055, 1, (1.2, 0.8, 1.3), 6, 4)
    bird_eye(sw, (0.029, 0.244, -0.213), 0.0085, 4, 3)
    for s in (-1, 1):
        bird_folded(sw, s, 0.078, 0.062, -0.105, 0.44, 0.062, -0.034)
    write("gull", {"fly": fly, "wing_in": wi, "wing_out": wo, "stand": st, "swim": sw}, img)


def gannet():
    black, buff = rgb(0.05, 0.045, 0.045), rgb(0.90, 0.72, 0.42)

    def body(S, H, n):
        c = np.ones(S.shape + (3,)) * WHITE
        c = mix(c, buff, 1 - sm(0.12, 0.30, S + 0.05 * n))
        lore = sm(0.02, 0.05, S) * (1 - sm(0.07, 0.10, S)) * sm(0.36, 0.42, H) * (1 - sm(0.5, 0.56, H))
        return mix(mix(c, black, lore), c * rgb(0.86, 0.88, 0.92), sm(0.7, 1.0, H) * 0.8)

    def top(U, V, n):
        c = np.ones(U.shape + (3,)) * WHITE
        return mix(c, black, sm(0.68, 0.74, U + 0.1 * (V - 0.3)))
    pal = [rgb(0.62, 0.70, 0.76), rgb(0.5, 0.58, 0.64), rgb(0.14, 0.15, 0.13), black, rgb(0.70, 0.82, 0.88), WHITE, WHITE, WHITE]
    img = bird_paint({"swatches": pal, "body": body, "wing_top": top, "wing_under": top})
    # A cigar with a point at each end.
    fly = Mesh()
    fly.loft(smooth_rows([
        (0.0, 0.03, -0.50, 0.020, 0.020, 0.018), (0.06, 0.034, -0.465, 0.036, 0.034, 0.033), (0.14, 0.034, -0.41, 0.046, 0.044, 0.044),
        (0.24, 0.026, -0.32, 0.046, 0.050, 0.047), (0.36, 0.012, -0.19, 0.068, 0.074, 0.072), (0.50, 0.004, -0.03, 0.086, 0.092, 0.092),
        (0.64, 0.004, 0.12, 0.076, 0.080, 0.080), (0.80, 0.010, 0.29, 0.046, 0.046, 0.050), (0.92, 0.014, 0.41, 0.022, 0.020, 0.026), (1.0, 0.016, 0.49, 0.008, 0.008, 0.014)], 32), 18)
    tail_fan(fly, 0.016, 0.36, 0.60, 0.028, 0.030)
    bird_bill(fly, (0.026, -0.49), 0.135, 0.017, 0.032, 0.008, 0, 1, None)
    bird_eye(fly, (0.037, 0.050, -0.455), 0.0095, 4, 3)
    wi, wo = bird_wing(0.42, 0.52, lambda u: -0.11 - 0.05 * math.sin(math.pi * min(1, u / 0.45)) * (u < 0.45) + 0.30 * max(0, u - 0.45) ** 1.3,
                       lambda u: 0.11 - 0.05 * u + 0.09 * max(0.0, u - 0.6), 0.010)
    st = Mesh()
    st.loft(smooth_rows([
        (0.0, 0.62, -0.27, 0.020, 0.020, 0.018), (0.06, 0.628, -0.24, 0.036, 0.034, 0.033), (0.13, 0.625, -0.19, 0.046, 0.044, 0.044),
        (0.22, 0.57, -0.15, 0.044, 0.046, 0.045), (0.33, 0.46, -0.15, 0.052, 0.054, 0.054), (0.46, 0.33, -0.08, 0.082, 0.092, 0.090),
        (0.60, 0.25, 0.05, 0.088, 0.096, 0.094), (0.74, 0.20, 0.19, 0.066, 0.070, 0.070), (0.88, 0.165, 0.32, 0.034, 0.034, 0.038), (1.0, 0.14, 0.43, 0.010, 0.010, 0.018)], 36), 18)
    tail_fan(st, 0.15, 0.36, 0.56, 0.026, 0.024, 0.03)
    bird_bill(st, (0.616, -0.262), 0.135, 0.017, 0.032, 0.008, 0, 1, None)
    bird_eye(st, (0.037, 0.645, -0.232), 0.0095, 4, 3)
    for s in (-1, 1):
        bird_folded(st, s, 0.094, 0.315, -0.11, 0.55, 0.075, 0.16)
    bird_legs(st, 0.045, 0.17, 0.04, 2, 0.075)
    sw = Mesh()
    sw.loft(smooth_rows([
        (0.0, 0.345, -0.30, 0.020, 0.020, 0.018), (0.06, 0.352, -0.27, 0.036, 0.034, 0.033), (0.13, 0.350, -0.22, 0.046, 0.044, 0.044),
        (0.22, 0.300, -0.185, 0.044, 0.046, 0.045), (0.33, 0.190, -0.185, 0.052, 0.054, 0.054), (0.46, 0.085, -0.120, 0.082, 0.092, 0.090),
        (0.60, 0.040, 0.02, 0.088, 0.096, 0.096), (0.74, 0.040, 0.17, 0.066, 0.070, 0.072), (0.88, 0.060, 0.31, 0.034, 0.034, 0.038), (1.0, 0.080, 0.43, 0.010, 0.010, 0.018)], 36), 18)
    tail_fan(sw, 0.082, 0.36, 0.56, 0.026, 0.024)
    bird_bill(sw, (0.341, -0.292), 0.135, 0.017, 0.032, 0.008, 0, 1, None)
    bird_eye(sw, (0.037, 0.369, -0.262), 0.0095, 4, 3)
    for s in (-1, 1):
        bird_folded(sw, s, 0.094, 0.095, -0.13, 0.55, 0.075, -0.028)
    write("gannet", {"fly": fly, "wing_in": wi, "wing_out": wo, "stand": st, "swim": sw}, img)


def puffin():
    black, face = rgb(0.045, 0.045, 0.055), rgb(0.80, 0.80, 0.78)

    def body(S, H, n):
        c = np.ones(S.shape + (3,)) * WHITE
        c = mix(c, black, 1 - sm(0.36, 0.42, H + 0.04 * n))
        collar = sm(0.27, 0.30, S) * (1 - sm(0.40, 0.44, S))
        c = mix(c, black, collar)
        disc = (1 - sm(0.8, 1.0, ((S - 0.12) / 0.13) ** 2 + ((H - 0.55) / 0.33) ** 2))
        c = mix(c, face, disc)
        eye = 1 - sm(0.7, 1.0, ((S - 0.115) / 0.022) ** 2 + ((H - 0.42) / 0.06) ** 2)
        return mix(c, rgb(0.35, 0.36, 0.42), eye * 0.6)

    def top(U, V, n):
        return np.ones(U.shape + (3,)) * black * 1.3

    def under(U, V, n):
        return np.ones(U.shape + (3,)) * rgb(0.42, 0.42, 0.43)
    pal = [rgb(0.90, 0.24, 0.06), rgb(0.95, 0.72, 0.22), rgb(0.93, 0.36, 0.08), black, rgb(0.75, 0.12, 0.06), rgb(0.22, 0.28, 0.38), black, black]
    img = bird_paint({"swatches": pal, "body": body, "wing_top": top, "wing_under": under})

    def bill(m, y, z):
        # Deep and flat-sided: slate at the face, a yellow line, then red to the tip.
        for a, b, sw in ((0.0, 0.34, 5), (0.34, 0.42, 1), (0.42, 1.0, 0)):
            rows = []
            for i in range(5):
                t = a + (b - a) * i / 4
                hh = 0.026 * (1 - t**2.2) + 0.002
                rows.append((t, y - 0.004 * t, z - 0.046 * t, hh, hh * 0.85, 0.0075 * (1 - 0.7 * t) + 0.0006))
            f0 = len(m.f)
            m.loft(rows, 10)
            for k in range(f0, len(m.f)):
                m.uv[k] = [swatch(sw)] * len(m.uv[k])
    fly = Mesh()
    fly.loft(smooth_rows([
        (0.0, 0.014, -0.150, 0.016, 0.016, 0.012), (0.06, 0.016, -0.140, 0.030, 0.028, 0.026), (0.14, 0.016, -0.112, 0.036, 0.034, 0.034),
        (0.26, 0.010, -0.070, 0.036, 0.038, 0.038), (0.42, 0.002, -0.015, 0.046, 0.050, 0.050), (0.60, 0.000, 0.040, 0.044, 0.048, 0.048),
        (0.80, 0.004, 0.095, 0.028, 0.030, 0.034), (1.0, 0.008, 0.145, 0.008, 0.008, 0.014)], 24), 16)
    tail_fan(fly, 0.008, 0.11, 0.165, 0.016, 0.026)
    bill(fly, 0.014, -0.146)
    bird_eye(fly, (0.027, 0.026, -0.126), 0.0055, 4, 3)
    for s in (-1, 1):
        fly.tube([(s * 0.016, -0.03, 0.085), (s * 0.026, -0.014, 0.15)], [0.004, 0.008], 2)
    wi, wo = bird_wing(0.11, 0.17, lambda u: -0.032 + 0.055 * max(0, u - 0.4), lambda u: 0.042 - 0.018 * u, 0.005)
    # Bolt upright, like a small waiter.
    st = Mesh()
    st.loft(smooth_rows([
        (0.0, 0.254, -0.074, 0.016, 0.016, 0.012), (0.06, 0.258, -0.064, 0.030, 0.028, 0.026), (0.14, 0.258, -0.036, 0.036, 0.035, 0.034),
        (0.25, 0.224, -0.012, 0.036, 0.037, 0.037), (0.38, 0.176, -0.006, 0.046, 0.050, 0.049), (0.56, 0.118, 0.010, 0.048, 0.056, 0.053),
        (0.76, 0.074, 0.044, 0.034, 0.042, 0.042), (0.90, 0.058, 0.076, 0.018, 0.022, 0.026), (1.0, 0.050, 0.104, 0.007, 0.007, 0.012)], 28), 16)
    tail_fan(st, 0.052, 0.08, 0.125, 0.014, 0.02, 0.012)
    bill(st, 0.254, -0.070)
    bird_eye(st, (0.027, 0.268, -0.050), 0.0055, 4, 3)
    for s in (-1, 1):
        rows = []
        for i in range(12):
            t = i / 11
            r = 0.030 * math.sin(math.pi * min(1.0, 0.14 + t * 0.93)) + 0.002
            rows.append((t, 0.182 - 0.125 * t, 0.008 + 0.094 * t, r, r * 0.8, 0.007))
        b0 = len(st.v)
        st.loft(rows, 10, TOP_V)
        for i in range(b0, len(st.v)):
            x, y, z = st.v[i]
            t = (0.182 - y) / 0.125
            st.v[i] = (s * (0.050 - 0.022 * max(0, t) ** 2) + x, y, z)
    bird_legs(st, 0.022, 0.05, 0.026, 2, 0.032)
    # Afloat, a cork.
    sw = Mesh()
    sw.loft(smooth_rows([
        (0.0, 0.112, -0.118, 0.016, 0.016, 0.012), (0.06, 0.116, -0.108, 0.030, 0.028, 0.026), (0.14, 0.116, -0.080, 0.036, 0.035, 0.034),
        (0.25, 0.088, -0.056, 0.036, 0.038, 0.038), (0.38, 0.048, -0.038, 0.045, 0.050, 0.050), (0.56, 0.024, 0.010, 0.046, 0.052, 0.054),
        (0.76, 0.026, 0.066, 0.034, 0.040, 0.044), (0.90, 0.036, 0.108, 0.018, 0.020, 0.026), (1.0, 0.044, 0.138, 0.007, 0.007, 0.012)], 28), 16)
    tail_fan(sw, 0.044, 0.11, 0.155, 0.014, 0.02)
    bill(sw, 0.112, -0.114)
    bird_eye(sw, (0.027, 0.126, -0.094), 0.0055, 4, 3)
    for s in (-1, 1):
        bird_folded(sw, s, 0.050, 0.046, -0.030, 0.135, 0.028, -0.006)
    write("puffin", {"fly": fly, "wing_in": wi, "wing_out": wo, "stand": st, "swim": sw}, img)


def shag():
    dark = rgb(0.035, 0.05, 0.045)

    def scal(S, H, a, b):
        row = H * b
        sc = ((S * a + (np.floor(row) % 2) * 0.5) % 1.0 - 0.5) * 2
        return sm(0.5, 0.95, (row % 1.0) + 0.4 * sc * sc)

    def body(S, H, n):
        c = np.ones(S.shape + (3,)) * dark
        c = mix(c, rgb(0.05, 0.13, 0.10), sm(0.35, 0.7, n))
        c = mix(c, rgb(0.015, 0.02, 0.02), scal(S, H, 44, 22) * sm(0.36, 0.5, S) * 0.8)
        gape = (1 - sm(0.7, 1.0, ((S - 0.03) / 0.035) ** 2 + ((H - 0.62) / 0.16) ** 2))
        return mix(c, rgb(0.85, 0.66, 0.12), gape)

    def top(U, V, n):
        c = np.ones(U.shape + (3,)) * rgb(0.05, 0.075, 0.06)
        return mix(c, rgb(0.09, 0.10, 0.06), sm(0.4, 0.7, n))
    pal = [rgb(0.16, 0.15, 0.13), rgb(0.62, 0.50, 0.16), rgb(0.05, 0.05, 0.05), rgb(0.02, 0.02, 0.02), rgb(0.12, 0.62, 0.45), dark, dark, dark]
    img = bird_paint({"swatches": pal, "body": body, "wing_top": top, "wing_under": top})
    fly = Mesh()
    fly.loft(smooth_rows([
        (0.0, 0.05, -0.43, 0.012, 0.012, 0.011), (0.05, 0.056, -0.41, 0.026, 0.024, 0.022), (0.12, 0.056, -0.37, 0.033, 0.030, 0.029),
        (0.20, 0.044, -0.31, 0.027, 0.028, 0.027), (0.32, 0.026, -0.20, 0.032, 0.036, 0.034), (0.44, 0.010, -0.08, 0.060, 0.068, 0.068),
        (0.60, 0.004, 0.06, 0.068, 0.076, 0.078), (0.78, 0.010, 0.20, 0.046, 0.048, 0.054), (0.92, 0.016, 0.31, 0.020, 0.020, 0.028), (1.0, 0.018, 0.37, 0.008, 0.008, 0.016)], 32), 16)
    tail_fan(fly, 0.018, 0.28, 0.49, 0.03, 0.055)
    bird_bill(fly, (0.046, -0.424), 0.072, 0.008, 0.017, 0.013, 0, 1, None)
    bird_eye(fly, (0.0245, 0.066, -0.392), 0.006, 4, 3)
    wi, wo = bird_wing(0.24, 0.29, lambda u: -0.085 - 0.03 * math.sin(math.pi * min(1, u / 0.45)) * (u < 0.45) + 0.13 * max(0, u - 0.45), lambda u: 0.105 - 0.05 * u, 0.012)
    st = Mesh()
    st.loft(smooth_rows([
        (0.0, 0.572, -0.13, 0.012, 0.012, 0.011), (0.05, 0.580, -0.11, 0.026, 0.024, 0.022), (0.11, 0.580, -0.07, 0.033, 0.030, 0.029),
        (0.18, 0.540, -0.032, 0.027, 0.028, 0.027), (0.28, 0.450, -0.040, 0.030, 0.032, 0.031), (0.38, 0.360, -0.050, 0.046, 0.054, 0.050),
        (0.54, 0.250, 0.000, 0.068, 0.080, 0.078), (0.70, 0.160, 0.066, 0.060, 0.068, 0.070), (0.86, 0.090, 0.140, 0.032, 0.034, 0.042), (1.0, 0.050, 0.200, 0.010, 0.010, 0.020)], 36), 16)
    tail_fan(st, 0.066, 0.16, 0.30, 0.028, 0.045, 0.05)
    bird_bill(st, (0.568, -0.124), 0.072, 0.008, 0.017, 0.013, 0, 1, None)
    bird_eye(st, (0.0245, 0.590, -0.092), 0.006, 4, 3)
    # (Its wings, folded, are a part of their own: it stands with them held out to dry.)
    fold = Mesh()
    for s in (-1, 1):
        rows = []
        for i in range(12):
            t = i / 11
            r = 0.050 * math.sin(math.pi * min(1.0, 0.14 + t * 0.93)) + 0.002
            rows.append((t, 0.335 - 0.25 * t, -0.010 + 0.215 * t, r, r * 0.8, 0.010))
        b0 = len(fold.v)
        fold.loft(rows, 10, TOP_V)
        for i in range(b0, len(fold.v)):
            x, y, z = fold.v[i]
            t = (0.335 - y) / 0.25
            fold.v[i] = (s * (0.074 - 0.034 * max(0, t) ** 2) + x, y, z)
    bird_legs(st, 0.036, 0.10, 0.05, 2, 0.055)
    # Afloat it's half under: a snake's neck, and a back the water washes over.
    sw = Mesh()
    sw.loft(smooth_rows([
        (0.0, 0.330, -0.235, 0.012, 0.012, 0.011), (0.05, 0.338, -0.215, 0.026, 0.024, 0.022), (0.11, 0.338, -0.175, 0.033, 0.030, 0.029),
        (0.18, 0.298, -0.140, 0.027, 0.028, 0.027), (0.28, 0.210, -0.150, 0.030, 0.032, 0.031), (0.38, 0.105, -0.140, 0.044, 0.050, 0.048),
        (0.54, 0.018, -0.030, 0.066, 0.076, 0.076), (0.70, 0.004, 0.090, 0.062, 0.070, 0.074), (0.86, 0.012, 0.220, 0.034, 0.036, 0.044), (1.0, 0.024, 0.320, 0.010, 0.010, 0.020)], 36), 16)
    tail_fan(sw, 0.022, 0.26, 0.44, 0.028, 0.045)
    bird_bill(sw, (0.326, -0.229), 0.072, 0.008, 0.017, 0.013, 0, 1, None)
    bird_eye(sw, (0.0245, 0.348, -0.197), 0.006, 4, 3)
    for s in (-1, 1):
        bird_folded(sw, s, 0.070, 0.046, -0.09, 0.30, 0.050, 0.0)
    write("shag", {"fly": fly, "wing_in": wi, "wing_out": wo, "stand": st, "fold": fold, "swim": sw}, img)


# ---- fish ----


def fish_scales(S, H, size=70):
    row = H * size * 0.62
    c = ((S * size + (np.floor(row) % 2) * 0.5) % 1.0 - 0.5) * 2
    return sm(0.45, 1.0, (row % 1.0) + 0.45 * c * c)


def fish_paint(f):
    S, H = body_axes()
    n = fbm(*S.shape, 8, 16, f.get("seed", 3))
    fine = fbm(*S.shape, 50, 80, 21, 2)
    c = f["body"](S, H, n)
    ga = f.get("gill", 0.23)
    sc = fish_scales(S, H, f.get("scales", 70)) * sm(ga, ga + 0.03, S)
    c = c * (1 - 0.16 * sc * f.get("scaly", 1.0))[..., None]
    # The gill cover's edge, the mouth, and a shade over the head.
    arc = np.abs(S - (ga - 0.05 * (np.abs(H - 0.55) / 0.45) ** 2))
    c = mix(c, c * 0.45, (1 - sm(0.004, 0.016, arc)) * sm(0.18, 0.26, H) * (1 - sm(0.82, 0.9, H)))
    mouth = np.abs(H - (0.58 + f.get("mouth", 0.6) * S)) 
    c = mix(c, c * 0.3, (1 - sm(0.008, 0.028, mouth)) * (1 - sm(0.06, 0.09, S)))
    c = c * (0.93 + 0.14 * fine)[..., None]
    img = new_sheet(f["swatches"])
    put(img, BODY_V, np.clip(c, 0, 1))
    for band, dark in ((TOP_V, 1.0), (UNDER_V, 0.85)):
        U, V = body_axes(band)
        ray = np.abs(((U * 26) % 1.0) - 0.5) * 2
        fc = np.ones(U.shape + (3,)) * f["fin"]
        fc = mix(fc, fc * 0.55, sm(0.6, 1.0, ray) * 0.8)
        fc = mix(fc, f.get("fin_edge", f["fin"] * 0.7), sm(0.55, 1.0, V))
        put(img, band, np.clip(fc * dark, 0, 1))
    return img


def fin(m, pts_base, pts_tip, band=TOP_V, bulge=0.0):
    """A fin between two lines of points (its root and its edge)."""
    n = len(pts_base)
    rows, uvs = [], []
    for i in range(n):
        a, b = np.array(pts_base[i], float), np.array(pts_tip[i], float)
        r, q = [], []
        for j in range(5):
            k = j / 4
            p = a + (b - a) * k
            p[0] += bulge * math.sin(k * math.pi)
            r.append(tuple(p))
            q.append(in_band(band, min(max(i / (n - 1), 0.01), 0.99), min(max(k, 0.02), 0.98)))
        rows.append(r)
        uvs.append(q)
    m.sheet(rows, uvs)


def fish(name, f):
    m = Mesh()
    rows = smooth_rows([(s, f.get("arch", lambda s: 0.0)(s), s - 0.5, u, d, w) for s, u, d, w in f["shape"]], 34)
    rows[:, 0] = np.clip(rows[:, 0] / f["shape"][-1][0], 0, 1)
    m.loft(rows, 18, power=f.get("power", 2.0))
    zs = rows[:, 2]

    def at(s, col):
        return float(np.interp(s - 0.5, zs, rows[:, col]))
    # Fins along the back and under: from s0 to s1, how high, how far swept back, shape.
    for top, s0, s1, h, sweep, kind in f["fins"]:
        nseg = 15
        base, tip = [], []
        for i in range(nseg):
            t = i / (nseg - 1)
            s = s0 + (s1 - s0) * t
            y = (at(s, 1) + at(s, 3) * 0.93) if top else (at(s, 1) - at(s, 4) * 0.93)
            prof = {"sail": (1 - t) ** 0.6 * sm(0, 0.12, np.array(t)) * 1.0 + 0.12 * (1 - t),
                    "round": math.sin(math.pi * (0.08 + 0.9 * t)) ** 0.7, "long": 0.75 * float(sm(0, 0.08, np.array(t))) * (1 - 0.25 * t) + 0.02,
                    "spiky": (0.85 if i % 2 else 0.6) * math.sin(math.pi * (0.1 + 0.85 * t)) ** 0.5,
                    "shark": max(0.0, (1 - abs(t * 1.0 - 0.45) * 1.7)) ** 1.0}[kind]
            prof = float(prof)
            base.append((0, y, s - 0.5))
            tip.append((0, y + (1 if top else -1) * h * prof, s - 0.5 + sweep * prof))
        fin(m, base, tip)
    # The little finlets a mackerel has behind.
    for s in f.get("finlets", []):
        for top in (1, -1):
            y = at(s, 1) + top * at(s, 3 if top > 0 else 4) * 0.9
            fin(m, [(0, y, s - 0.5), (0, y, s - 0.485)], [(0, y + top * 0.004, s - 0.483), (0, y + top * 0.011, s - 0.472)])
    # Breast fins and belly fins.
    ps, ph, pl, pw = f.get("pectoral", (0.25, -0.1, 0.12, 0.05))
    for s in (-1, 1):
        x, y = at(ps, 5) * 0.96, at(ps, 1) + ph * at(ps, 3)
        nn = 7
        base = [(s * x, y - 0.014 * (i / (nn - 1) - 0.5), ps - 0.5 + 0.004 * i) for i in range(nn)]
        tip = [(s * (x + pl * 0.45), y - pw * (i / (nn - 1) - 0.25), ps - 0.5 + pl * (0.95 - 0.35 * (i / (nn - 1)))) for i in range(nn)]
        fin(m, base, tip, bulge=s * 0.01)
        if "pelvic" in f:
            vs, vl = f["pelvic"]
            y = at(vs, 1) - at(vs, 4) * 0.9
            fin(m, [(s * 0.012, y, vs - 0.5 + 0.006 * i) for i in range(5)], [(s * (0.02 + vl * 0.3), y - vl * 0.55, vs - 0.5 + vl * (0.85 - 0.12 * i)) for i in range(5)])
    # The tail.
    tl, th, fork = f["tail"]
    s_end = f["shape"][-1][0]
    r = f["shape"][-1]
    nn = 17
    base, tip = [], []
    for i in range(nn):
        k = i / (nn - 1) * 2 - 1
        up = f.get("tail_up", 1.0) if k > 0 else 1.0
        base.append((0, at(s_end, 1) + k * max(r[1], 0.012) * 0.9, s_end - 0.5 - 0.012))
        ln = tl * ((1 - fork) + fork * abs(k) ** 1.2) * up * (1 - 0.12 * (abs(k) ** 8))
        tip.append((0, at(s_end, 1) + k * th * (up if k > 0 else 1.0), s_end - 0.5 + ln))
    fin(m, base, tip)
    # Eyes, and the barbel under a cod's chin.
    es, eh, er = f["eye"]
    for s in (-1, 1):
        a = eh * math.pi
        x, y = math.sin(a) * at(es, 5), at(es, 1) + math.cos(a) * at(es, 3)
        m.ball((s * (x - er * 0.35), y, es - 0.5), er, 1, look=(s, 0.12, -0.12), sw2=2, cut=0.5, segs=12, rings=10)
    if f.get("barbel"):
        y = at(0.045, 1) - at(0.045, 4)
        m.tube([(0, y + 0.004, -0.455), (0, y - 0.02, -0.45), (0, y - 0.034, -0.438)], [0.0035, 0.0025, 0.001], 0, 5)
    for part in f.get("also", []):
        part(m, at)
    write(name, {"fish": m}, fish_paint(f))


def paint_silver(back, flank, belly, line=0.36, soft=0.1, extra=None):
    def go(S, H, n):
        c = np.ones(S.shape + (3,)) * flank
        c = mix(c, belly, sm(0.62, 0.85, H))
        c = mix(c, back, 1 - sm(line - soft, line + soft, H + 0.06 * (n - 0.5)))
        # A sheen of pink and green along the flank.
        c = c * (1 + 0.10 * np.sin(S[..., None] * 9 + H[..., None] * 14 + np.array([0.0, 2.1, 4.2])))
        return extra(c, S, H, n) if extra else c
    return go


def lateral(c, S, H, colour, where, width=0.012, k=1.0):
    return mix(c, colour, (1 - sm(width * 0.5, width * 1.6, np.abs(H - where))) * sm(0.2, 0.26, S) * k)


def spots(S, H, count, size, seed, s_range=(0.2, 1.0), h_range=(0.0, 0.5)):
    r = np.random.default_rng(seed)
    out = np.zeros(S.shape)
    for _ in range(count):
        cs, ch, z = r.uniform(*s_range), r.uniform(*h_range), size * r.uniform(0.6, 1.3)
        d = ((S - cs) / z) ** 2 + ((H - ch) / (z * 2.6)) ** 2
        out = np.maximum(out, 1 - sm(0.5, 1.0, d))
    return out


COD_SHAPE = [(0.0, 0.010, 0.012, 0.012), (0.04, 0.034, 0.036, 0.034), (0.10, 0.058, 0.062, 0.054), (0.20, 0.082, 0.086, 0.066), (0.32, 0.094, 0.098, 0.070),
             (0.46, 0.082, 0.086, 0.058), (0.62, 0.056, 0.056, 0.038), (0.76, 0.032, 0.030, 0.020), (0.86, 0.019, 0.018, 0.010), (0.90, 0.020, 0.020, 0.006)]


def fishes():
    eye = [rgb(0.5, 0.5, 0.45), rgb(0.80, 0.76, 0.55), rgb(0.01, 0.01, 0.015)]
    sw = eye + [rgb(0.5, 0.5, 0.5)] * 5
    silver, white = rgb(0.68, 0.72, 0.74), rgb(0.90, 0.90, 0.87)

    def stripes(c, S, H, n):
        wave = np.sin((S * 25 + 1.1 * np.sin(H * 17 + S * 6) + 1.6 * (n - 0.5)) * math.tau * 1.0)
        k = sm(0.05, 0.45, wave) * (1 - sm(0.30, 0.42, H)) * sm(0.12, 0.2, S)
        return mix(c, rgb(0.01, 0.03, 0.045), k * 0.95)
    three = [(1, 0.27, 0.42, 0.075, 0.03, "round"), (1, 0.44, 0.62, 0.062, 0.03, "sail"), (1, 0.64, 0.80, 0.052, 0.03, "sail"),
             (0, 0.42, 0.62, 0.052, 0.03, "sail"), (0, 0.64, 0.79, 0.045, 0.03, "sail")]
    ALL = {
        "mackerel": {"shape": [(0.0, 0.006, 0.006, 0.006), (0.05, 0.028, 0.026, 0.022), (0.14, 0.054, 0.052, 0.042), (0.28, 0.074, 0.074, 0.056), (0.42, 0.076, 0.078, 0.056),
                               (0.58, 0.058, 0.060, 0.042), (0.74, 0.032, 0.032, 0.022), (0.86, 0.012, 0.012, 0.009), (0.91, 0.009, 0.009, 0.007)],
                     "fins": [(1, 0.32, 0.47, 0.062, 0.05, "sail"), (1, 0.60, 0.70, 0.036, 0.03, "sail"), (0, 0.61, 0.71, 0.036, 0.03, "sail")],
                     "finlets": [0.735, 0.765, 0.795, 0.825, 0.85], "tail": (0.11, 0.095, 0.78), "eye": (0.085, 0.42, 0.0145), "pelvic": (0.31, 0.05),
                     "pectoral": (0.245, 0.15, 0.08, 0.035), "swatches": sw, "fin": rgb(0.24, 0.30, 0.32), "scaly": 0.25,
                     "body": paint_silver(rgb(0.04, 0.24, 0.27), rgb(0.70, 0.76, 0.76), white, 0.37, 0.05, stripes)},
        "herring": {"shape": [(0.0, 0.008, 0.008, 0.006), (0.05, 0.034, 0.036, 0.020), (0.15, 0.060, 0.072, 0.034), (0.30, 0.078, 0.102, 0.042), (0.45, 0.074, 0.102, 0.040),
                              (0.60, 0.054, 0.072, 0.030), (0.76, 0.028, 0.034, 0.016), (0.86, 0.018, 0.020, 0.009), (0.90, 0.020, 0.020, 0.006)],
                    "fins": [(1, 0.42, 0.55, 0.07, 0.04, "sail"), (0, 0.67, 0.80, 0.03, 0.02, "sail")], "tail": (0.12, 0.10, 0.75), "eye": (0.085, 0.42, 0.0175),
                    "pelvic": (0.47, 0.05), "pectoral": (0.23, -0.6, 0.09, 0.03), "swatches": sw, "fin": rgb(0.38, 0.42, 0.42), "scales": 48,
                    "body": paint_silver(rgb(0.05, 0.16, 0.25), rgb(0.76, 0.80, 0.80), white, 0.27, 0.08)},
        "cod": {"shape": COD_SHAPE, "fins": three, "tail": (0.10, 0.075, 0.08), "eye": (0.10, 0.36, 0.0175), "pelvic": (0.21, 0.07), "barbel": True, "mouth": 1.2,
                "swatches": sw, "fin": rgb(0.26, 0.22, 0.12), "seed": 12, "scaly": 0.5,
                "body": lambda S, H, n: lateral(mix(mix(np.ones(S.shape + (3,)) * rgb(0.42, 0.36, 0.19), rgb(0.20, 0.17, 0.08), np.maximum(sm(0.45, 0.75, n), spots(S, H, 240, 0.011, 4, (0.08, 0.95), (0.0, 0.62)) * 0.85)),
                                                    white, sm(0.60, 0.82, H + 0.12 * (n - 0.5))), S, H, rgb(0.78, 0.74, 0.55), 0.40 - 0.10 * np.exp(-((S - 0.36) / 0.14) ** 2), 0.014)},
        "haddock": {"shape": COD_SHAPE, "fins": [(1, 0.27, 0.40, 0.11, 0.05, "sail")] + three[1:], "tail": (0.11, 0.085, 0.35), "eye": (0.10, 0.36, 0.0195), "pelvic": (0.21, 0.06),
                    "swatches": sw, "fin": rgb(0.24, 0.22, 0.25),
                    "body": paint_silver(rgb(0.22, 0.20, 0.25), rgb(0.62, 0.62, 0.66), white, 0.34, 0.12,
                                         lambda c, S, H, n: mix(lateral(c, S, H, rgb(0.03, 0.03, 0.04), 0.40 - 0.08 * np.exp(-((S - 0.36) / 0.14) ** 2), 0.012), rgb(0.05, 0.05, 0.07),
                                                                (1 - sm(0.5, 1.0, ((S - 0.31) / 0.035) ** 2 + ((H - 0.46) / 0.10) ** 2)) * 0.85))},
        "pollack": {"shape": [(s, u * 0.86, d * 0.90, w * 0.9) for s, u, d, w in COD_SHAPE], "fins": three, "tail": (0.105, 0.085, 0.3), "eye": (0.10, 0.36, 0.0195), "pelvic": (0.21, 0.045),
                    "mouth": -0.6, "swatches": sw, "fin": rgb(0.28, 0.24, 0.10),
                    "body": paint_silver(rgb(0.20, 0.20, 0.08), rgb(0.62, 0.54, 0.28), rgb(0.86, 0.82, 0.64), 0.40, 0.14,
                                         lambda c, S, H, n: lateral(c, S, H, rgb(0.10, 0.09, 0.04), 0.42 - 0.16 * np.exp(-((S - 0.34) / 0.12) ** 2), 0.012))},
        "saithe": {"shape": [(s, u * 0.88, d * 0.88, w * 0.92) for s, u, d, w in COD_SHAPE], "fins": three, "tail": (0.115, 0.09, 0.55), "eye": (0.10, 0.38, 0.0165), "pelvic": (0.21, 0.045),
                   "swatches": sw, "fin": rgb(0.13, 0.15, 0.14),
                   "body": paint_silver(rgb(0.06, 0.09, 0.09), rgb(0.55, 0.58, 0.58), white, 0.42, 0.12, lambda c, S, H, n: lateral(c, S, H, rgb(0.82, 0.84, 0.80), 0.40 + 0 * S, 0.012))},
        "ling": {"shape": [(0.0, 0.008, 0.008, 0.010), (0.04, 0.026, 0.026, 0.026), (0.10, 0.042, 0.044, 0.040), (0.20, 0.052, 0.056, 0.046), (0.36, 0.050, 0.056, 0.042),
                           (0.55, 0.040, 0.042, 0.032), (0.75, 0.027, 0.027, 0.018), (0.90, 0.015, 0.015, 0.007), (0.94, 0.014, 0.014, 0.005)],
                 "fins": [(1, 0.24, 0.32, 0.035, 0.02, "round"), (1, 0.34, 0.90, 0.034, 0.02, "long"), (0, 0.48, 0.90, 0.030, 0.02, "long")], "tail": (0.06, 0.036, -0.2),
                 "eye": (0.075, 0.34, 0.0115), "pelvic": (0.16, 0.06), "pectoral": (0.18, 0.0, 0.07, 0.035), "barbel": True, "gill": 0.17, "swatches": sw, "fin": rgb(0.24, 0.21, 0.15), "fin_edge": rgb(0.75, 0.72, 0.62), "seed": 31, "scaly": 0.3,
                 "body": lambda S, H, n: mix(mix(np.ones(S.shape + (3,)) * rgb(0.40, 0.35, 0.25), rgb(0.17, 0.15, 0.10), sm(0.42, 0.62, n)), white, sm(0.66, 0.85, H + 0.1 * (n - 0.5)))},
        "wrasse": {"shape": [(0.0, 0.010, 0.010, 0.010), (0.05, 0.040, 0.038, 0.030), (0.14, 0.088, 0.080, 0.050), (0.28, 0.130, 0.118, 0.062), (0.45, 0.132, 0.120, 0.058),
                             (0.62, 0.100, 0.092, 0.044), (0.76, 0.062, 0.058, 0.028), (0.84, 0.050, 0.048, 0.018), (0.88, 0.050, 0.048, 0.010)],
                   "fins": [(1, 0.24, 0.62, 0.050, 0.03, "spiky"), (1, 0.60, 0.80, 0.085, 0.05, "round"), (0, 0.56, 0.78, 0.075, 0.05, "round")], "tail": (0.13, 0.085, -0.12),
                   "eye": (0.115, 0.30, 0.0155), "pelvic": (0.27, 0.09), "pectoral": (0.26, -0.15, 0.12, 0.07), "scales": 34, "scaly": 1.8, "mouth": 1.0, "swatches": [rgb(0.7, 0.4, 0.3), rgb(0.78, 0.45, 0.2), rgb(0.01, 0.01, 0.015)] + sw[3:],
                   "fin": rgb(0.36, 0.25, 0.12), "fin_edge": rgb(0.20, 0.38, 0.34), "seed": 44,
                   "body": lambda S, H, n: mix(mix(mix(np.ones(S.shape + (3,)) * rgb(0.30, 0.36, 0.17), rgb(0.50, 0.20, 0.09), sm(0.40, 0.66, n)), rgb(0.82, 0.74, 0.50), spots(S, H, 260, 0.007, 8, (0.02, 0.98), (0.0, 1.0)) * 0.75), rgb(0.72, 0.50, 0.32), sm(0.7, 1.0, H) * 0.7)},
        "trout": {"shape": [(0.0, 0.010, 0.010, 0.010), (0.05, 0.036, 0.036, 0.030), (0.14, 0.066, 0.068, 0.048), (0.28, 0.092, 0.096, 0.060), (0.44, 0.094, 0.098, 0.058),
                            (0.60, 0.074, 0.076, 0.044), (0.76, 0.046, 0.046, 0.026), (0.86, 0.034, 0.034, 0.014), (0.90, 0.036, 0.036, 0.008)],
                  "fins": [(1, 0.42, 0.56, 0.075, 0.04, "sail"), (1, 0.735, 0.765, 0.026, 0.03, "round"), (0, 0.66, 0.77, 0.060, 0.04, "sail")], "tail": (0.115, 0.095, 0.3),
                  "eye": (0.085, 0.38, 0.0135), "pelvic": (0.52, 0.05), "pectoral": (0.21, -0.55, 0.09, 0.04), "mouth": 1.0, "swatches": sw, "fin": rgb(0.30, 0.31, 0.29),
                  "body": paint_silver(rgb(0.16, 0.20, 0.19), rgb(0.74, 0.76, 0.76), white, 0.27, 0.12, lambda c, S, H, n: mix(c, rgb(0.03, 0.03, 0.03), spots(S, H, 130, 0.0065, 17, (0.08, 0.9), (0.02, 0.5)) * 0.9))},
        "conger": {"shape": [(0.0, 0.008, 0.008, 0.009), (0.03, 0.022, 0.022, 0.022), (0.08, 0.032, 0.032, 0.030), (0.18, 0.040, 0.040, 0.036), (0.36, 0.040, 0.042, 0.036),
                             (0.58, 0.033, 0.034, 0.027), (0.78, 0.022, 0.022, 0.014), (0.92, 0.011, 0.011, 0.005), (0.985, 0.004, 0.004, 0.002)],
                   "fins": [(1, 0.20, 0.985, 0.028, 0.008, "long"), (0, 0.42, 0.985, 0.024, 0.008, "long")], "tail": (0.02, 0.012, -0.4), "eye": (0.052, 0.36, 0.0085),
                   "pectoral": (0.155, 0.0, 0.05, 0.03), "gill": 0.14, "scaly": 0.0, "mouth": 0.9, "swatches": sw, "fin": rgb(0.20, 0.21, 0.23), "fin_edge": rgb(0.03, 0.03, 0.03),
                   "body": paint_silver(rgb(0.13, 0.14, 0.17), rgb(0.33, 0.34, 0.37), rgb(0.74, 0.73, 0.70), 0.52, 0.2)},
        "dogfish": {"shape": [(0.0, 0.006, 0.006, 0.012), (0.04, 0.020, 0.018, 0.034), (0.12, 0.036, 0.034, 0.054), (0.24, 0.048, 0.044, 0.056), (0.40, 0.044, 0.040, 0.044),
                              (0.58, 0.030, 0.028, 0.028), (0.76, 0.018, 0.017, 0.015), (0.90, 0.010, 0.010, 0.007), (0.95, 0.008, 0.008, 0.004)],
                    "fins": [(1, 0.50, 0.60, 0.055, 0.04, "shark"), (1, 0.68, 0.76, 0.040, 0.03, "shark"), (0, 0.60, 0.68, 0.035, 0.03, "shark"), (0, 0.83, 0.94, 0.030, 0.02, "shark")], "tail": (0.06, 0.018, 0.1), "tail_up": 1.9,
                    "eye": (0.085, 0.34, 0.0085), "pectoral": (0.25, -0.65, 0.14, 0.07), "pelvic": (0.45, 0.05), "gill": 0.20, "scaly": 0.0, "mouth": 3.0,
                    "swatches": [rgb(0.5, 0.4, 0.3), rgb(0.72, 0.66, 0.42), rgb(0.01, 0.01, 0.015)] + sw[3:], "fin": rgb(0.44, 0.34, 0.22), "fin_edge": rgb(0.36, 0.28, 0.18),
                    "body": lambda S, H, n: mix(mix(np.ones(S.shape + (3,)) * rgb(0.52, 0.41, 0.27), rgb(0.16, 0.11, 0.07), spots(S, H, 420, 0.0048, 6, (0.02, 1.0), (0.0, 0.62)) * 0.85), rgb(0.86, 0.82, 0.74), sm(0.60, 0.74, H))},
    }
    return ALL


def flatfish(name, skate):
    """Plaice and skate: broad and flat, both eyes up, painted from above."""
    m = Mesh()
    brown = rgb(0.34, 0.26, 0.15) if not skate else rgb(0.36, 0.29, 0.20)
    rows, uvs = [], []
    n, w = 30, 21
    for i in range(n + 1):
        s = i / n
        if skate:
            half = 0.36 * (1 - abs((s - 0.34) / 0.34) ** 1.25) if s < 0.68 else 0.0
            half = max(half, 0.016 * (1 - s * 0.7) + 0.002) if s > 0.05 else max(half, 0.004)
            thick = 0.045 * math.sin(math.pi * min(1.0, 0.1 + s * 1.2)) if s < 0.7 else 0.012
            z = s * 1.0 - 0.5
        else:
            half = 0.235 * math.sin(math.pi * min(1.0, 0.02 + s * 1.06)) ** 0.75 + 0.004
            half = max(half, 0.03) if s > 0.86 else half
            thick = 0.038
            z = s * 0.86 - 0.5
        r, q = [], []
        for j in range(w):
            k = j / (w - 1) * 2 - 1
            lift = thick * (1 - abs(k) ** 1.6) + 0.002
            r.append((k * half, lift, z + (0.0 if not skate else 0.03 * abs(k))))
            q.append((min(max(s, 0.004), 0.996), 0.25 + 0.245 * k))
        rows.append(r)
        uvs.append(q)
    m.sheet(rows, uvs)
    m.sheet([[(x, -y * 0.35, z) for x, y, z in r][::-1] for r in rows], [[swatch(5)] * w for _ in rows])
    if not skate:
        fin(m, [(k * 0.028, 0.003, 0.34) for k in np.linspace(-1, 1, 11)], [(k * 0.085, 0.002, 0.5 - 0.02 * abs(k)) for k in np.linspace(-1, 1, 11)])
        for x, z in ((0.022, -0.40), (-0.032, -0.385)):
            m.ball((x, 0.044, z), 0.0165, 1, look=(0.25 if x > 0 else -0.25, 1, 0), sw2=2, cut=0.45, segs=12, rings=10)
    else:
        for s in (-1, 1):
            m.ball((s * 0.042, 0.05, -0.30), 0.013, 1, look=(s, 0.7, 0), sw2=2, cut=0.45, segs=12, rings=10)
        for s in (0.80, 0.88):
            fin(m, [(0, 0.008, s - 0.5 + 0.01 * i) for i in range(4)], [(0, 0.03, s - 0.48 + 0.01 * i) for i in range(4)])
        for i in range(12):
            m.ball((0, 0.02 + 0.03 * max(0.0, 0.55 - i * 0.07), -0.05 + i * 0.045), 0.005, 0, (0.7, 1.4, 1.0), 6, 4)
    a, b = band_px(BODY_V)
    s = (np.arange(TEX) + 0.5) / TEX
    k = ((np.arange(b - a) + 0.5) / (b - a)) * 2 - 1
    S, K = np.meshgrid(s, k)
    nn = fbm(*S.shape, 14, 22, 61 + skate)
    c = mix(np.ones(S.shape + (3,)) * brown, brown * 0.5, sm(0.4, 0.7, nn))
    r = np.random.default_rng(5 + skate)
    for _ in range(46 if not skate else 70):
        cs, ck, z = r.uniform(0.1, 0.92), r.uniform(-0.85, 0.85), r.uniform(0.010, 0.017) * (1.0 if not skate else 0.8)
        d = ((S - cs) / z) ** 2 + ((K - ck) / (z * 2.3)) ** 2
        c = mix(c, rgb(0.86, 0.33, 0.07) if not skate else rgb(0.62, 0.54, 0.40), 1 - sm(0.5, 1.0, d))
        c = mix(c, brown * 0.4, (1 - sm(0.0, 0.5, np.abs(d - 1.25))) * 0.5)
    if not skate:
        # The frill of fin round it, rays out from the body.
        c = mix(c, c * (0.75 + 0.25 * np.sin(S * 260))[..., None], sm(0.72, 0.8, np.abs(K)))
    c = c * (0.9 + 0.2 * fbm(*S.shape, 60, 60, 71, 2))[..., None]
    img = new_sheet([rgb(0.75, 0.7, 0.58), rgb(0.80, 0.70, 0.40), rgb(0.01, 0.01, 0.015), brown, brown, rgb(0.90, 0.88, 0.84), brown, brown])
    put(img, BODY_V, np.clip(c, 0, 1))
    for band in (TOP_V, UNDER_V):
        U, V = body_axes(band)
        put(img, band, np.ones(U.shape + (3,)) * brown * (0.8 + 0.2 * np.sin(U * 150))[..., None])
    write(name, {"fish": m}, img)


# ---- beasts ----


def seal():
    def body(S, H, n):
        dark, pale = rgb(0.17, 0.165, 0.16), rgb(0.55, 0.53, 0.48)
        c = mix(np.ones(S.shape + (3,)) * rgb(0.33, 0.32, 0.30), pale, sm(0.5, 0.85, H + 0.15 * (n - 0.5)))
        patch = fbm(*S.shape, 16, 26, 88, 3)
        c = mix(c, dark, sm(0.56, 0.68, patch) * 0.85)
        c = mix(c, dark * 0.8, (1 - sm(0.0, 0.035, S)) * 0.9)
        mouth = np.abs(H - (0.62 + 1.6 * S))
        return mix(c, dark * 0.4, (1 - sm(0.01, 0.035, mouth)) * (1 - sm(0.05, 0.075, S)))
    S, H = body_axes()
    n = fbm(*S.shape, 6, 12, 80)
    img = new_sheet([rgb(0.05, 0.045, 0.04), rgb(0.02, 0.018, 0.015), rgb(0.70, 0.68, 0.62), rgb(0.22, 0.21, 0.20)] + [rgb(0.25, 0.24, 0.22)] * 4)
    # Fur, wet and lying back.
    fur = fbm(*S.shape, 110, 26, 90, 2)
    put(img, BODY_V, np.clip(body(S, H, n) * (0.86 + 0.28 * fur)[..., None], 0, 1))
    for band in (TOP_V, UNDER_V):
        U, V = body_axes(band)
        ray = np.abs(((U * 5) % 1.0) - 0.5) * 2
        put(img, band, np.ones(U.shape + (3,)) * rgb(0.24, 0.23, 0.215) * (1 - 0.35 * sm(0.6, 1.0, ray) * sm(0.2, 0.6, V))[..., None])

    def head(m, y, z, pitch=0.0):
        for s in (-1, 1):
            m.ball((s * 0.074, y + 0.062, z + 0.135), 0.023, 1, look=(s, 0.3, -0.6), segs=12, rings=8)
            m.ball((s * 0.018, y + 0.012, z + 0.004), 0.010, 0, (0.7, 1.2, 0.8), 8, 5)
            for i in range(5):
                a = -0.4 + 0.2 * i
                p = np.array([s * 0.045, y - 0.012 + 0.008 * i, z + 0.035])
                m.tube([p, p + np.array([s * 0.055, 0.02 * a, 0.015]), p + np.array([s * 0.10, 0.05 * a - 0.015, 0.045])], [0.0016, 0.0012, 0.0006], 2, 4)

    def flipper(m, root, tip, w0, w1, up):
        root, tip, up = np.array(root, float), np.array(tip, float), np.array(up, float)
        d = tip - root
        side = np.cross(d, up)
        side /= np.linalg.norm(side)
        rows, uvs = [], []
        for i in range(8):
            t = i / 7
            r, q = [], []
            for j in range(11):
                k = j / 10 * 2 - 1
                wd = w0 + (w1 - w0) * t
                p = root + d * t * (1 - 0.12 * k * k * t) + side * wd * k + up * 0.018 * (1 - k * k) * (1 - 0.7 * t) + d * (0.05 * (j % 2) * (i == 7))
                r.append(tuple(p))
                q.append(in_band(TOP_V, j / 10 * 0.98 + 0.01, t * 0.96 + 0.02))
            rows.append(r)
            uvs.append(q)
        m.sheet(rows, uvs, UNDER_V)
    # Hauled out: head up to look, tail flippers up behind, all belly between.
    m = Mesh()
    m.loft(smooth_rows([
        (0.0, 0.435, -0.995, 0.030, 0.028, 0.038), (0.03, 0.440, -0.965, 0.052, 0.046, 0.058), (0.09, 0.455, -0.88, 0.086, 0.070, 0.082), (0.16, 0.445, -0.77, 0.104, 0.098, 0.102),
        (0.24, 0.385, -0.65, 0.120, 0.124, 0.128), (0.34, 0.300, -0.49, 0.170, 0.200, 0.200), (0.46, 0.245, -0.24, 0.215, 0.240, 0.262), (0.60, 0.225, 0.08, 0.205, 0.222, 0.258),
        (0.74, 0.180, 0.40, 0.150, 0.176, 0.196), (0.87, 0.130, 0.70, 0.088, 0.100, 0.118), (0.95, 0.125, 0.88, 0.054, 0.056, 0.078), (1.0, 0.150, 0.97, 0.026, 0.026, 0.044)], 40), 24)
    head(m, 0.435, -0.995)
    for s in (-1, 1):
        flipper(m, (s * 0.19, 0.12, -0.34), (s * 0.40, 0.02, -0.13), 0.055, 0.085, (0, 1, 0))
        flipper(m, (s * 0.03, 0.15, 0.93), (s * 0.13, 0.31, 1.20), 0.035, 0.10, (0, 0.6, -0.8) if s > 0 else (0, 0.6, -0.8))
    # In the water: bolt upright, "bottling", only its head and neck out.
    b = Mesh()
    b.loft(smooth_rows([
        (0.0, 0.235, -0.215, 0.030, 0.028, 0.038), (0.03, 0.240, -0.185, 0.052, 0.046, 0.058), (0.09, 0.250, -0.10, 0.086, 0.070, 0.082), (0.16, 0.222, 0.00, 0.104, 0.100, 0.104),
        (0.24, 0.10, 0.062, 0.120, 0.130, 0.130), (0.34, -0.06, 0.080, 0.150, 0.170, 0.170), (0.50, -0.34, 0.090, 0.180, 0.200, 0.200)], 26), 22)
    head(b, 0.235, -0.215)
    write("seal", {"haul": m, "bob": b}, img)


def cetacean(name, L, whale):
    """A porpoise, or a minke whale: the same build at very different sizes."""
    dark, pale = (rgb(0.10, 0.11, 0.13), rgb(0.78, 0.78, 0.76)) if not whale else (rgb(0.075, 0.085, 0.10), rgb(0.80, 0.80, 0.78))

    def body(S, H, n):
        c = np.ones(S.shape + (3,)) * dark
        line = 0.62 + 0.10 * np.sin(S * 7 + 0.6) + 0.10 * (n - 0.5)
        c = mix(c, (dark + pale) * 0.45, sm(line - 0.22, line, H) * (0.8 if not whale else 0.5))
        c = mix(c, pale, sm(line, line + 0.10, H))
        mouth = np.abs(H - (0.56 + (0.5 if not whale else 0.15) * S))
        c = mix(c, dark * 0.35, (1 - sm(0.006, 0.02, mouth)) * (1 - sm(0.10 if not whale else 0.17, 0.12 if not whale else 0.19, S)))
        if whale:
            groove = np.abs(((H * 34) % 1.0) - 0.5) * 2
            c = mix(c, c * 0.6, sm(0.6, 1.0, groove) * sm(0.66, 0.72, H) * (1 - sm(0.45, 0.52, S)))
            sc = fbm(*S.shape, 9, 60, 19, 3)
            c = mix(c, pale * 0.7, sm(0.70, 0.74, sc) * 0.35)
        return c
    S, H = body_axes()
    n = fbm(*S.shape, 6, 12, 33)
    img = new_sheet([dark, rgb(0.02, 0.02, 0.02), rgb(0.05, 0.05, 0.05), pale] + [dark] * 4)
    put(img, BODY_V, np.clip(body(S, H, n) * (0.94 + 0.12 * fbm(*S.shape, 50, 60, 35, 2))[..., None], 0, 1))
    for band in (TOP_V, UNDER_V):
        U, V = body_axes(band)
        c = np.ones(U.shape + (3,)) * dark
        if whale:
            c = mix(c, pale, sm(0.38, 0.44, V) * (1 - sm(0.62, 0.68, V)) * (U < 0.5))
        put(img, band, c)
    m = Mesh()
    if whale:
        prof = [(0.0, 0.0, 0.004, 0.004, 0.004), (0.04, 0.0, 0.016, 0.020, 0.018), (0.12, 0.0, 0.036, 0.050, 0.040), (0.22, 0.0, 0.060, 0.078, 0.066), (0.36, 0.0, 0.080, 0.092, 0.084),
                (0.52, 0.0, 0.078, 0.082, 0.078), (0.68, 0.0, 0.056, 0.054, 0.052), (0.82, 0.0, 0.034, 0.030, 0.026), (0.93, 0.0, 0.018, 0.016, 0.012), (0.98, 0.0, 0.010, 0.009, 0.008)]
    else:
        prof = [(0.0, 0.0, 0.020, 0.018, 0.018), (0.03, 0.0, 0.048, 0.040, 0.044), (0.10, 0.0, 0.076, 0.070, 0.070), (0.22, 0.0, 0.104, 0.104, 0.098), (0.38, 0.0, 0.118, 0.118, 0.110),
                (0.54, 0.0, 0.100, 0.096, 0.088), (0.70, 0.0, 0.066, 0.060, 0.050), (0.84, 0.0, 0.036, 0.032, 0.022), (0.94, 0.0, 0.018, 0.016, 0.010), (0.98, 0.0, 0.010, 0.010, 0.007)]
    m.loft(smooth_rows([(s, y * L, (s - 0.5) * L, u * L, d * L, w * L) for s, y, u, d, w in prof], 38), 22)

    def blade(root, tip, c0, c1, sweep, band_u, th=0.012):
        root, tip = np.array(root, float) * L, np.array(tip, float) * L
        rows, uvs = [], []
        for i in range(8):
            t = i / 7
            ch = (c0 + (c1 - c0) * t ** 0.8) * L
            r, q = [], []
            for j in range(9):
                k = j / 8
                p = root + (tip - root) * t + np.array([0, 0, (k - 0.35) * ch + sweep * L * t * t])
                r.append(tuple(p))
                q.append(in_band(TOP_V, band_u + 0.4 * k, t * 0.96 + 0.02))
            rows.append(r)
            uvs.append(q)
        m.sheet(rows, uvs)
        # The other face, a little apart.
        nrm = np.cross(tip - root, [0, 0, 1.0])
        nrm /= np.linalg.norm(nrm)
        m.sheet([[tuple(np.array(p) + nrm * th * L * math.sin(math.pi * min(1, 0.1 + j / 8 * 0.85)) * (1 - i / 9)) for j, p in enumerate(r)] for i, r in enumerate(rows)], uvs)
    ds = 0.18 if whale else 0.06
    dz = (0.68 if whale else 0.52) - 0.5
    up = np.interp(dz + 0.5, [p[0] for p in prof], [p[2] for p in prof])
    blade((0, up * 0.8, dz), (0, up + (0.045 if whale else 0.085), dz + 0.05), 0.085 if whale else 0.15, 0.012, 0.03, 0.55)
    for s in (-1, 1):
        fz = -0.24 if whale else -0.27
        blade((s * 0.055, -0.035, fz), (s * 0.15, -0.085, fz + 0.06), 0.055 if whale else 0.075, 0.012, 0.03, 0.05)
        blade((0, 0, 0.455), (s * 0.13, 0.0, 0.49), 0.075, 0.010, 0.03, 0.55, 0.008)
        e = 0.17 if whale else 0.10
        w = np.interp(e, [p[0] for p in prof], [p[4] for p in prof])
        m.ball((s * w * 0.97 * L, -0.004 * L, (e - 0.5) * L), 0.006 * L if not whale else 0.0035 * L, 1, segs=8, rings=6)
    write(name, {"body": m}, img)


def jelly():
    """A moon jelly, one metre across (scaled down): a clear bell, four rings in it, a
    fringe, and its arms trailing. shaders/jelly.gdshader makes it glass and pulses it."""
    m = Mesh()
    rows, uvs = [], []
    for i in range(15):
        t = i / 14
        r = 0.5 * math.sin(t * math.pi * 0.5) ** 0.85
        y = 0.24 * math.cos(t * math.pi * 0.52)
        rr, q = [], []
        for j in range(33):
            a = math.tau * j / 32
            rr.append((math.cos(a) * r, y, math.sin(a) * r))
            q.append((0.25 + 0.245 * math.cos(a) * t, 0.25 + 0.245 * math.sin(a) * t))
        rows.append(rr)
        uvs.append(q)
    m.sheet(rows, uvs)
    for k in range(4):
        a = math.tau * k / 4 + 0.4
        rows, uvs = [], []
        for i in range(12):
            t = i / 11
            c = np.array([math.cos(a) * 0.09 * (1 + t), 0.08 - 0.62 * t, math.sin(a) * 0.09 * (1 + t)])
            w = 0.05 * (1 - 0.75 * t)
            side = np.array([-math.sin(a), 0, math.cos(a)])
            rows.append([tuple(c + side * w * q + np.array([math.cos(a), 0, math.sin(a)]) * 0.02 * math.sin(i * 1.7 + q * 2)) for q in (-1, -0.33, 0.33, 1)])
            uvs.append([(0.6 + 0.3 * j / 3, 0.02 + 0.44 * t) for j in range(4)])
        m.sheet(rows, uvs)
    for k in range(48):
        a = math.tau * k / 48
        rows = []
        for i in range(5):
            t = i / 4
            p = np.array([math.cos(a) * (0.495 - 0.03 * t), 0.0 - 0.17 * t, math.sin(a) * (0.495 - 0.03 * t)])
            side = np.array([-math.sin(a), 0, math.cos(a)]) * 0.004
            rows.append([tuple(p - side), tuple(p + side)])
        m.sheet(rows, [[(0.95, 0.02 + 0.4 * i / 4), (0.97, 0.02 + 0.4 * i / 4)] for i in range(5)])
    y, x = np.mgrid[0:TEX, 0:TEX] / TEX
    dx, dy = (x - 0.25) / 0.245, (y - 0.25) / 0.245
    r = np.hypot(dx, dy)
    a = np.arctan2(dy, dx)
    img = np.ones((TEX, TEX, 3)) * rgb(0.72, 0.80, 0.90)
    img = mix(img, rgb(0.92, 0.95, 1.0), sm(0.86, 0.98, r))
    img = mix(img, rgb(0.86, 0.90, 0.96), (0.5 + 0.5 * np.sin(a * 32)) * sm(0.45, 0.6, r) * 0.4)
    for k in range(4):
        q = math.tau * k / 4 + 0.78
        cx, cy = 0.27 * math.cos(q), 0.27 * math.sin(q)
        d = np.hypot(dx - cx, dy - cy)
        ring = (1 - sm(0.02, 0.06, np.abs(d - 0.14))) * sm(-0.6, 0.0, ((dx - cx) * math.cos(q) + (dy - cy) * math.sin(q)) / 0.14 + 0.35)
        img = mix(img, rgb(0.72, 0.42, 0.70), ring * 0.9)
    write("jelly", {"body": m}, img)


def shore_crab():
    green, dark = rgb(0.24, 0.27, 0.13), rgb(0.10, 0.11, 0.06)
    m = Mesh()
    rows, uvs = [], []
    for i in range(13):
        t = i / 12 * 2 - 1
        w = 0.5 * (1 - abs(t) ** 2.4) ** 0.5 * (1.0 - 0.22 * t)
        r, q = [], []
        for j in range(17):
            k = j / 16 * 2 - 1
            teeth = 0.035 * (j in (0, 16)) * (i % 2) * (t < 0.1)
            r.append((k * (w + teeth), 0.20 * max(0.0, 1 - k * k) ** 0.6 * (1 - t * t * 0.6) + 0.16, t * 0.36))
            q.append((0.25 + 0.24 * k, 0.25 + 0.24 * t))
        rows.append(r)
        uvs.append(q)
    m.sheet(rows, uvs)
    m.sheet([[(x, 0.32 - y, z) if False else (x * 0.96, 0.17 - (y - 0.16) * 0.5, z) for x, y, z in r][::-1] for r in rows], [[swatch(2)] * 17 for _ in rows])
    for s in (-1, 1):
        for i in range(4):
            z = -0.12 + 0.13 * i
            a = -0.45 + 0.34 * i
            d = np.array([s * math.cos(a), 0, math.sin(a)])
            p0 = np.array([s * 0.38, 0.17, z])
            m.tube([p0, p0 + d * 0.24 + np.array([0, 0.16, 0]), p0 + d * 0.46 + np.array([0, 0.02, 0]), p0 + d * 0.62 + np.array([0, -0.16, 0])], [0.045, 0.045, 0.032, 0.008], 0, 7)
        # Claws, held out in front.
        big = 1.15 if s > 0 else 0.95
        p0 = np.array([s * 0.36, 0.16, -0.22])
        e = p0 + np.array([s * 0.22, 0.08, -0.10])
        h = e + np.array([-s * 0.05, -0.02, -0.20])
        m.tube([p0, e, h], [0.05, 0.065, 0.055], 0, 8)
        m.ball(tuple(h + np.array([-s * 0.03, 0, -0.06])), 0.105 * big, 1, (0.8, 0.62, 1.2), 12, 8)
        for q in (-1, 1):
            m.tube([h + np.array([-s * 0.03 + q * 0.045, 0, -0.14]), h + np.array([-s * 0.05 + q * 0.06, 0, -0.23]), h + np.array([-s * 0.08 + q * 0.012, 0, -0.32])], [0.045 * big, 0.034 * big, 0.006], 3, 7)
        m.tube([(s * 0.10, 0.24, -0.33), (s * 0.11, 0.33, -0.38)], [0.018, 0.018], 0, 6)
        m.ball((s * 0.11, 0.345, -0.385), 0.026, 4, segs=8, rings=6)
    y, x = np.mgrid[0:TEX, 0:TEX] / TEX
    n = fbm(TEX, TEX, 18, 18, 51)
    img = mix(np.ones((TEX, TEX, 3)) * green, dark, sm(0.42, 0.68, n))
    img = mix(img, rgb(0.55, 0.52, 0.30), sm(0.66, 0.74, fbm(TEX, TEX, 40, 40, 53, 2)) * 0.7)
    sw = new_sheet([green * 1.1, rgb(0.34, 0.30, 0.14), rgb(0.62, 0.46, 0.22), rgb(0.42, 0.24, 0.10), rgb(0.02, 0.02, 0.02), green, green, green])
    h0 = int(SWATCH_V[0] * TEX) - 6
    img[h0:] = sw[h0:]
    write("shore_crab", {"body": m}, img)


BUILD = {"gull": gull, "gannet": gannet, "puffin": puffin, "shag": shag, "seal": seal, "porpoise": lambda: cetacean("porpoise", 1.7, False),
         "minke": lambda: cetacean("minke", 8.5, True), "jelly": jelly, "shore_crab": shore_crab,
         "plaice": lambda: flatfish("plaice", False), "skate": lambda: flatfish("skate", True)}
for _n, _f in fishes().items():
    BUILD[_n] = lambda n=_n, f=_f: fish(n, f)

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
for name in args or BUILD:
    BUILD[name]()
