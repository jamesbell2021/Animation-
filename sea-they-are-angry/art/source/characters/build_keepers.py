"""Builds the four keepers to the concept sheet (docs/concept/keepers_reference_sheet.png).

Run through build_characters.py, which takes the keepers from BUILDERS here:

    blender -b -P art/source/characters/build_characters.py -- art/characters callum_keeper

How a keeper is made:

- Clothes are cut as cloth. Each garment is a sheet or a tube round the body; its folds are
  laid on it one by one along lines (sculpt.Fold): where an elbow or a knee bends, from the
  armpits, over a belt, stacked on a boot. Coats are open at the front and the hem, with a
  thickness, an inside and a turned edge; lapels and collars are sheets that roll.
- The head and the hands are solid forms (keeper_heads.py, sculpt.py) with real landmarks:
  eyeballs behind lids, a nose, lips, ears. Hair and beards are overlapping locks combed
  over the skull.
- Every piece is made fine, then cut down to its share of triangles. The fine one is kept:
  its colour, its shading and its relief (knit, rib, seams, creases) are baked from it into
  the cut-down mesh's colour texture and normal map. One mesh, one material.

Each keeper is one mesh of separate pieces (coat, sleeves, trousers, boots, hands, head,
hair, kit) on the shared humanoid skeleton. Weights are worked out from the joints, not
by bone heat, so the pieces need not be watertight. A second UV channel carries each
triangle's part (outfits.gd PARTS), which is how the villagers' outfits know what to
repaint or take off.

Blender coordinates: Z up, the character faces -Y, its left is +X (bone names .L).

For a quick look while working: `-- <out dir> <name> --look <prefix>` renders the pieces
as they are, before any baking, to <prefix>_body.png and <prefix>_head.png and stops.
"""

import json
import math
import os
import random
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector, noise
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import animate  # noqa: E402
import keeper_heads as KH  # noqa: E402
import sculpt as S  # noqa: E402
from sculpt import Fold  # noqa: E402

ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
PREVIEW = "--preview" in ARGV
LOOK = None
if "--look" in ARGV:
    LOOK = ARGV.pop(ARGV.index("--look") + 1)
ARGV = [a for a in ARGV if not a.startswith("--")]
OUT = ARGV[0] if ARGV else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "characters")
TEX = 2048

X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
FWD = Vector((0, -1, 0))

# The parts outfits.gd knows (its PARTS, same order): the index goes out in UV2.
PARTS = ["", "skin", "forearms", "eyes", "brows", "hair", "bun", "braid", "beard", "hat",
         "collar", "trim", "hem", "buttons", "cuffs", "belt", "buckle", "kit", "tails", "boots", "soles",
         "coat", "trousers"]


def lin(c):
    return tuple(pow(v, 2.2) for v in c[:3]) + (1.0,)


def clamp(v, a=0.0, b=1.0):
    return max(a, min(b, v))


def sstep(a, b, x):
    """0 at a, 1 at b, eased; a may be above b."""
    t = clamp((x - a) / (b - a)) if abs(b - a) > 1e-9 else (1.0 if x >= b else 0.0)
    return t * t * (3.0 - 2.0 * t)


def spow(v, e):
    return math.copysign(abs(v) ** e, v)


# ---------------------------------------------------------------- scene helpers

def link(ob):
    bpy.context.scene.collection.objects.link(ob)
    return ob


def activate(ob, others=()):
    bpy.ops.object.select_all(action='DESELECT')
    for o in others:
        o.select_set(True)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob


def bake_modifiers(ob):
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    old = ob.data
    mats = list(old.materials)
    ob.modifiers.clear()
    ob.data = me
    bpy.data.meshes.remove(old)
    if not me.materials:
        for m in mats:
            me.materials.append(m)
    return ob


def new_object(name, bm, mat=None):
    me = bpy.data.meshes.new(name)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(me)
    bm.free()
    ob = link(bpy.data.objects.new(name, me))
    if mat is not None:
        me.materials.append(mat)
    return ob


# ---------------------------------------------------------------- materials

MATS = {}


class N:
    """Sums on shader sockets, written as sums."""

    def __init__(self, nt, v):
        self.nt, self.v = nt, v

    def op(self, kind, *others):
        n = self.nt.nodes.new("ShaderNodeMath")
        n.operation = kind
        for i, o in enumerate((self,) + others):
            v = o.v if isinstance(o, N) else o
            if isinstance(v, (int, float)):
                n.inputs[i].default_value = v
            else:
                self.nt.links.new(v, n.inputs[i])
        return N(self.nt, n.outputs[0])

    def __add__(self, o): return self.op('ADD', o)
    def __sub__(self, o): return self.op('SUBTRACT', o)
    def __mul__(self, o): return self.op('MULTIPLY', o)
    def sin(self): return self.op('SINE')
    def abs(self): return self.op('ABSOLUTE')
    def max(self, o): return self.op('MAXIMUM', o)
    def min(self, o): return self.op('MINIMUM', o)
    def pow(self, o): return self.op('POWER', o)

    def step(self, lo, hi):
        r = self.nt.nodes.new("ShaderNodeMapRange")
        r.interpolation_type = 'SMOOTHSTEP'
        r.inputs["From Min"].default_value = lo
        r.inputs["From Max"].default_value = hi
        self.nt.links.new(self.v, r.inputs["Value"])
        return N(self.nt, r.outputs["Result"])


TAU = 2 * math.pi


def mat(name, colour, pattern=None, c2=None, size=0.03, rough=0.85, relief=None):
    """A painted colour, times the 'tone' painted on each piece (paint_tone), with its
    relief for the normal map. Patterns run along each piece's own cloth (its "cloth" UVs,
    in metres): 'check' (a tartan, `size` its repeat), 'cable' (a cable knit, `size` a
    cable's width), 'rib' (knitted ribs, `size` a rib). `relief`: 'cloth' (a weave and
    fine creases), 'wax' (creases), 'leather', 'skin', 'hair', 'wood' or None."""
    if name in MATS:
        return MATS[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = rough
    uv = nt.nodes.new("ShaderNodeUVMap")
    uv.uv_map = "cloth"
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(uv.outputs[0], sep.inputs[0])
    u, v = N(nt, sep.outputs[0]), N(nt, sep.outputs[1])
    coord = nt.nodes.new("ShaderNodeTexCoord")

    def rgb(c):
        n = nt.nodes.new("ShaderNodeRGB")
        n.outputs[0].default_value = lin(c)
        return n.outputs[0]

    def noisy(scale, detail=2.0, vec=None, stretch=None):
        n = nt.nodes.new("ShaderNodeTexNoise")
        n.inputs["Scale"].default_value = scale
        n.inputs["Detail"].default_value = detail
        src = vec or coord.outputs["Object"]
        if stretch:
            mp = nt.nodes.new("ShaderNodeMapping")
            mp.inputs["Scale"].default_value = stretch
            nt.links.new(src, mp.inputs["Vector"])
            src = mp.outputs[0]
        nt.links.new(src, n.inputs["Vector"])
        return N(nt, n.outputs["Fac"])

    def mix(a, b, fac, blend='MIX'):
        n = nt.nodes.new("ShaderNodeMix")
        n.data_type = 'RGBA'
        n.blend_type = blend
        socks = {k: next(s for s in n.inputs if s.name == k and s.type == 'RGBA') for k in ("A", "B")}
        f = next(s for s in n.inputs if s.name == "Factor" and s.type == 'VALUE')
        if isinstance(fac, N):
            nt.links.new(fac.v, f)
        else:
            f.default_value = fac
        nt.links.new(a, socks["A"])
        nt.links.new(b, socks["B"])
        return next(o for o in n.outputs if o.type == 'RGBA')

    col = rgb(colour)
    bumps = []          # (height 0..1, how deep in metres)
    if pattern == 'check':
        # Bands both ways, darkest where they cross, with thin lines between.
        k = TAU / size
        bu, bv = (u * k).sin().step(0.0, 0.25), (v * k).sin().step(0.0, 0.25)
        dark = tuple(q * 0.62 for q in c2)
        col = mix(col, rgb(c2), bu)
        col = mix(col, rgb(c2), bv * 0.75)
        col = mix(col, rgb(dark), bu * bv)
        lu, lv = (u * k + 1.2).sin().step(0.985, 0.997), (v * k + 1.2).sin().step(0.985, 0.997)
        col = mix(col, rgb(tuple(min(1.0, q * 1.35 + 0.03) for q in colour)), lu.max(lv) * 0.6)
    elif pattern == 'cable':
        # Ropes of two strands crossing over each other, a purl furrow and a rib between.
        k = TAU / size
        a = (v * (TAU / (size * 1.7))).sin()
        x = (u * k).sin()          # -1 to 1 across half a repeat
        s1 = ((x - a * 0.55).abs()).step(0.62, 0.05)
        s2 = ((x + a * 0.55).abs()).step(0.62, 0.05) * 0.85
        rib = ((u * k * 2.0).sin().abs()).step(0.2, 0.9) * 0.35
        h = s1.max(s2).max(rib)
        stitch = ((v * (TAU / 0.007)).sin() * 0.5 + 0.5) * 0.18
        h2 = h * 0.85 + stitch * h
        col = mix(rgb(c2), col, h.step(0.0, 0.6))
        bumps.append((h2, 0.0034))
    elif pattern == 'rib':
        h = ((u * (math.pi / size)).sin().abs()).step(0.0, 0.8)
        stitch = ((v * (TAU / 0.006)).sin() * 0.5 + 0.5) * 0.15
        col = mix(rgb(c2), col, h)
        bumps.append((h * 0.85 + stitch * h, 0.0026))
    if relief == 'cloth':
        w = ((u + v) * (TAU / 0.0042)).sin() * 0.5 + 0.5
        bumps.append((w, 0.00022))
        bumps.append((noisy(55.0, 3.0), 0.0016))
        bumps.append((noisy(1.0, 2.0, uv.outputs[0], (28.0, 70.0, 1.0)), 0.0022))
        col = mix(col, rgb(tuple(q * 0.86 for q in colour)), w * 0.35)
    elif relief == 'wax':
        r = (noisy(26.0, 3.0) * 2.0 - 1.0).abs().step(0.0, 0.25)
        bumps.append((r, 0.0010))
        bumps.append((noisy(70.0, 2.0), 0.0009))
        col = mix(rgb(tuple(min(1.0, q * 1.16 + 0.01) for q in colour)), col, r.max(0.55))
    elif relief == 'leather':
        bumps.append((noisy(160.0, 2.0), 0.0006))
    elif relief == 'skin':
        bumps.append((noisy(420.0, 2.0), 0.00022))
        bumps.append((noisy(90.0, 2.0), 0.00035))
    elif relief == 'hair':
        g = noisy(1.0, 2.0, uv.outputs[0], (900.0, 26.0, 1.0))
        bumps.append((g, 0.0011))
        col = mix(rgb(tuple(q * 0.62 for q in colour)), rgb(tuple(min(1.0, q * 1.25) for q in colour)), g.step(0.32, 0.68))
    elif relief == 'wood':
        g = noisy(1.0, 2.0, uv.outputs[0], (220.0, 12.0, 1.0))
        bumps.append((g, 0.0005))
        col = mix(rgb(tuple(q * 0.7 for q in colour)), col, g.step(0.3, 0.7))
    tone = nt.nodes.new("ShaderNodeVertexColor")
    tone.layer_name = "tone"
    col = mix(col, tone.outputs["Color"], 1.0, blend='MULTIPLY')
    nt.links.new(col, bsdf.inputs["Base Color"])
    nrm = None
    for h, deep in bumps:
        b = nt.nodes.new("ShaderNodeBump")
        b.inputs["Distance"].default_value = deep
        nt.links.new(h.v, b.inputs["Height"])
        if nrm is not None:
            nt.links.new(nrm, b.inputs["Normal"])
        nrm = b.outputs[0]
    if nrm is not None:
        nt.links.new(nrm, bsdf.inputs["Normal"])
    MATS[name] = m
    return m


# ---------------------------------------------------------------- shapes

class St:
    """One cross-section of a sweep: where it is, its half-width (rx, along `right`),
    its half-depth toward the front (rf) and the back (rb), and how square it is (2 is an
    ellipse, 4 and up a rounded box)."""

    def __init__(self, pos, rx, rf=None, rb=None, sq=2.4):
        self.pos = Vector(pos)
        self.rx = rx
        self.rf = rx if rf is None else rf
        self.rb = self.rf if rb is None else rb
        self.sq = sq


def section(rx, rf, rb, sq, n, phase=0.0):
    pts = []
    for i in range(n):
        a = 2 * math.pi * (i + phase) / n
        ca, sa = math.cos(a), math.sin(a)
        pts.append((spow(ca, 2.0 / sq) * rx, spow(sa, 2.0 / sq) * (rf if sa > 0 else rb)))
    return pts


def curve(xs, ys, x):
    """Values between keys by a curve that never overshoots them (monotone cubic).
    ys may be (n, k); x a number or an array."""
    xs = np.asarray(xs, float)
    ys = np.asarray(ys, float)
    one = ys.ndim == 1
    Y_ = ys[:, None] if one else ys
    x = np.atleast_1d(np.clip(x, xs[0], xs[-1])).astype(float)
    if len(xs) == 1:
        out = np.repeat(Y_, len(x), 0)
        return out[:, 0] if one else out
    h = np.diff(xs)
    h = np.where(h < 1e-9, 1e-9, h)
    d = np.diff(Y_, axis=0) / h[:, None]
    m = np.zeros_like(Y_)
    m[0], m[-1] = d[0], d[-1]
    if len(xs) > 2:
        a, b = d[:-1], d[1:]
        w1, w2 = (2 * h[1:] + h[:-1])[:, None], (h[1:] + 2 * h[:-1])[:, None]
        same = a * b > 0
        with np.errstate(divide='ignore', invalid='ignore'):
            hm = (w1 + w2) / (w1 / np.where(same, a, 1.0) + w2 / np.where(same, b, 1.0))
        m[1:-1] = np.where(same, hm, 0.0)
    i = np.clip(np.searchsorted(xs, x, side='right') - 1, 0, len(xs) - 2)
    t = ((x - xs[i]) / h[i])[:, None]
    H = h[i][:, None]
    t2, t3 = t * t, t * t * t
    out = (2 * t3 - 3 * t2 + 1) * Y_[i] + (t3 - 2 * t2 + t) * H * m[i] + (-2 * t3 + 3 * t2) * Y_[i + 1] + (t3 - t2) * H * m[i + 1]
    return out[:, 0] if one else out


def even_section(rx, rf, rb, sq, n, phase=0.0):
    """n points round a section, evenly spaced along it: (n, 2)."""
    a = np.linspace(0, TAU, 241)
    ca, sa = np.cos(a), np.sin(a)
    e = 2.0 / sq
    x = np.sign(ca) * np.abs(ca) ** e * rx
    y = np.sign(sa) * np.abs(sa) ** e * np.where(sa > 0, rf, rb)
    s_ = np.concatenate([[0], np.cumsum(np.hypot(np.diff(x), np.diff(y)))])
    q = (np.arange(n) + phase) / n * s_[-1]
    return np.stack([np.interp(q, s_, x), np.interp(q, s_, y)], 1), s_[-1]


def grid_object(name, G, mat, closed=False, u=None, v=None, caps=(False, False)):
    """A mesh from a grid of points G (rows, columns, 3), with "cloth" UVs in metres."""
    G = np.asarray(G, float)
    m, n = G.shape[:2]
    if u is None:
        d = np.sqrt((np.diff(G, axis=1) ** 2).sum(-1)).mean(0)
        u = np.concatenate([[0], np.cumsum(d)])
        if closed:
            u = np.append(u, u[-1] + np.sqrt(((G[:, 0] - G[:, -1]) ** 2).sum(-1)).mean())
    if v is None:
        d = np.sqrt((np.diff(G, axis=0) ** 2).sum(-1)).mean(1)
        v = np.concatenate([[0], np.cumsum(d)])
    faces, uvs = [], []
    for i in range(m - 1):
        for j in range(n if closed else n - 1):
            k = (j + 1) % n
            faces.append((i * n + j, i * n + k, (i + 1) * n + k, (i + 1) * n + j))
            uvs += [(u[j], v[i]), (u[j + 1], v[i]), (u[j + 1], v[i + 1]), (u[j], v[i + 1])]
    for end, on in zip((0, m - 1), caps):
        if on:
            loop = [end * n + j for j in range(n)]
            if end == 0:
                loop.reverse()
            faces.append(tuple(loop))
            uvs += [(u[q % n], v[end]) for q in loop]
    me = bpy.data.meshes.new(name)
    me.from_pydata(G.reshape(-1, 3).tolist(), [], faces)
    layer = me.uv_layers.new(name="cloth")
    layer.data.foreach_set("uv", np.array(uvs, float).ravel())
    if mat is not None:
        me.materials.append(mat)
    me.update()
    return link(bpy.data.objects.new(name, me))


class Tube:
    """A sleeve, a trouser leg, a finger of rubber: cross-sections along a line, smoothly
    joined. at(s, deg) is a point on it: s metres from its start, deg round it (0 toward
    `right`, 90 toward `front`). `lip` turns the far end in on itself by (thickness, how
    far back up inside), so an open end shows its edge and its inside."""

    def __init__(self, sts, n=36, step=0.006, right=X, front=FWD, lip=None):
        pos = np.array([list(q.pos) for q in sts], float)
        s_ = np.concatenate([[0], np.cumsum(np.sqrt((np.diff(pos, axis=0) ** 2).sum(1)))])
        self.len = s_[-1]
        k = max(2, int(round(self.len / step)))
        self.s = np.linspace(0, self.len, k + 1)
        self.n = n
        C = np.stack([np.interp(self.s, s_, pos[:, i]) for i in range(3)], 1)
        # The centre line, rounded where it bends.
        w = max(1, min(int(0.03 / step), len(C) // 3))
        for _ in range(2):
            pad = np.concatenate([2 * C[0] - C[1:w + 1][::-1], C, 2 * C[-1] - C[-w - 1:-1][::-1]])
            ker = np.ones(2 * w + 1) / (2 * w + 1)
            C = np.stack([np.convolve(pad[:, i], ker, 'valid') for i in range(3)], 1)
        R = curve(s_, [[q.rx, q.rf, q.rb, q.sq] for q in sts], self.s)
        T = np.gradient(C, axis=0)
        T /= np.sqrt((T ** 2).sum(1))[:, None]
        rr = np.array(list(right), float)
        ff = np.array(list(front), float)
        r_ = rr - T * (T @ rr)[:, None]
        r_ /= np.sqrt((r_ ** 2).sum(1))[:, None]
        f_ = ff - T * (T @ ff)[:, None] - r_ * (r_ @ ff)[:, None]
        f_ /= np.sqrt((f_ ** 2).sum(1))[:, None]
        self.C, self.R, self.T, self.r, self.f = C, R, T, r_, f_
        rows = []
        for i in range(len(C)):
            sec, per = even_section(*R[i], n)
            rows.append(C[i] + sec[:, :1] * r_[i] + sec[:, 1:] * f_[i])
        self.G = np.array(rows)
        self.lip = lip

    def at(self, s, deg, out=0.0):
        i = min(len(self.s) - 1, max(0, int(round(s / self.len * (len(self.s) - 1)))))
        rx, rf, rb, sq = self.R[i]
        a = math.radians(deg)
        ca, sa = math.cos(a), math.sin(a)
        x, y = spow(ca, 2.0 / sq) * rx, spow(sa, 2.0 / sq) * (rf if sa > 0 else rb)
        p = self.C[i] + x * self.r[i] + y * self.f[i]
        d = p - self.C[i]
        return Vector(p + d / max(np.linalg.norm(d), 1e-9) * out)

    def line(self, *keys, n=10):
        """Points on the surface through (s, deg) keys."""
        k = np.array(keys, float)
        t = np.linspace(0, len(keys) - 1, n)
        ks = np.stack([np.interp(t, range(len(keys)), k[:, 0]), np.interp(t, range(len(keys)), k[:, 1])], 1)
        return [self.at(a, b) for a, b in ks]

    def mesh(self, name, mat, folds=(), rough=0.0, seed=0, caps=(True, True)):
        G = self.G
        co = drape_points(G, folds, rough, seed, closed=True)
        v = np.linspace(0, self.len, len(G))
        if self.lip:
            th, up = self.lip
            last = co[-1]
            c = last.mean(0)
            d = last - c
            L = np.sqrt((d ** 2).sum(1))[:, None]
            inner = c + d * (L - th) / L
            extra = [c + d * (L + th * 0.25) / L + self.T[-1] * th * 0.5, c + d * (L - th * 0.7) / L + self.T[-1] * th * 0.6, inner - self.T[-1] * 0.004]
            for q in (0.5, 1.0):
                extra.append(inner - self.T[-1] * up * q)
            co = np.concatenate([co, np.array(extra)])
            v = np.concatenate([v, v[-1] + np.array([th, th * 2, th * 3, th * 3 + up * 0.5, th * 3 + up])])
        ob = grid_object(name, co, mat, closed=True, v=v, caps=caps)
        # Whichever way the tube runs, its outside faces out.
        i = len(G) // 2
        f = ob.data.polygons[i * self.n]
        if (f.center - Vector(G[i].mean(0))).dot(f.normal) < 0:
            ob.data.flip_normals()
        return ob


def grid_normals(G, closed=False):
    """Outward normals of a grid of points (rows down it, columns round it)."""
    if closed:
        du = np.roll(G, -1, 1) - np.roll(G, 1, 1)
    else:
        du = np.gradient(G, axis=1)
    dv = np.gradient(G, axis=0)
    n = np.cross(du, dv)
    n /= np.maximum(np.sqrt((n ** 2).sum(-1)), 1e-12)[..., None]
    return n


def drape_points(G, folds, rough=0.0, seed=0, closed=False, flip=None):
    """Lay the folds on a grid of points, over a little unevenness of `rough` metres."""
    shape = G.shape
    no = grid_normals(G, closed)
    c = G.reshape(-1, 3).mean(0)
    if flip is None:
        # Outward is away from the middle, on the whole.
        mid = G.mean(1, keepdims=True)
        flip = ((G - mid) * no).sum() < 0
    if flip:
        no = -no
    co, no = G.reshape(-1, 3), no.reshape(-1, 3)
    out = co + S.fold_shift(co, no, folds) if len(folds) else co.copy()
    if rough > 0:
        off = Vector((seed * 7.3, seed * 3.1, seed * 5.7))
        k = np.array([1.0 - 2.4 * abs(noise.noise(Vector((p[0] * 13, p[1] * 13, p[2] * 10)) + off)) for p in co])
        out = out + no * (rough * k)[:, None]
    return out.reshape(shape)


def sweep(name, sts, n=12, dense=3, right=X, front=FWD, caps=(True, True), mat=None, phase=0.5):
    """A closed form through the stations: rings of n points, `dense` rings per span,
    the radii eased between stations."""
    rings = []
    m = len(sts)
    tang = []
    for i in range(m):
        a = sts[max(i - 1, 0)].pos
        b = sts[min(i + 1, m - 1)].pos
        d0 = (sts[i].pos - a)
        d1 = (b - sts[i].pos)
        t = (d0.normalized() if d0.length > 1e-6 else Vector()) + (d1.normalized() if d1.length > 1e-6 else Vector())
        tang.append(t.normalized() if t.length > 1e-6 else Vector((0, 0, 1)))
    for i in range(m - 1):
        a, b = sts[i], sts[i + 1]
        steps = dense if i < m - 2 else dense + 1
        for k in range(steps):
            u = k / dense
            e = u * u * (3 - 2 * u)
            pos = a.pos.lerp(b.pos, u)
            T = tang[i].lerp(tang[i + 1], u).normalized()
            r = Vector(right) - T * Vector(right).dot(T)
            r.normalize()
            f = Vector(front) - T * Vector(front).dot(T) - r * Vector(front).dot(r)
            f.normalize()
            sec = section(a.rx + (b.rx - a.rx) * e, a.rf + (b.rf - a.rf) * e, a.rb + (b.rb - a.rb) * e,
                          a.sq + (b.sq - a.sq) * e, n, phase)
            rings.append([pos + r * x + f * y for x, y in sec])
    G = np.array([[list(p) for p in ring] for ring in rings])
    return grid_object(name, G, mat, closed=True, caps=caps)


def solid(ob, thick, lining=None, above=None):
    """Give a sheet its thickness: an inside and an edge all round. `lining` is the
    inside's material; the inside is left off above the height `above`, where the body
    hides it."""
    if lining is not None:
        ob.data.materials.append(lining)
    md = ob.modifiers.new("solid", 'SOLIDIFY')
    md.thickness = thick
    md.offset = -1.0
    md.use_rim = True
    md.use_quality_normals = True
    n = len(ob.data.polygons)
    if lining is not None:
        md.material_offset = 1
    ob = bake_modifiers(ob)
    if above is not None:
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bm.faces.ensure_lookup_table()
        gone = [f for f in bm.faces[n:] if min(v.co.z for v in f.verts) > above]
        bmesh.ops.delete(bm, geom=gone, context='FACES')
        bm.to_mesh(ob.data)
        bm.free()
    return ob


def box_uv(ob):
    """"cloth" UVs in metres for a piece that has none: flat from whichever side it faces."""
    me = ob.data
    if "cloth" in me.uv_layers:
        return ob
    lay = me.uv_layers.new(name="cloth")
    for f in me.polygons:
        n = f.normal
        a = max(range(3), key=lambda i: abs(n[i]))
        i, j = ((1, 2), (0, 2), (0, 1))[a]
        for li in f.loop_indices:
            c = me.vertices[me.loops[li].vertex_index].co
            lay.data[li].uv = (c[i], c[j])
    return ob


def band(name, pts, normals, width, thick, mat=None, closed=False):
    """A strap: a flat band through pts, lying on a surface whose outward normals are
    given; width (or a list of widths) across, thick out from the surface."""
    m = len(pts)
    ws = width if isinstance(width, (list, tuple)) else [width] * m
    bm = bmesh.new()
    rings = []
    for i in range(m):
        a = pts[(i - 1) % m] if closed else pts[max(i - 1, 0)]
        b = pts[(i + 1) % m] if closed else pts[min(i + 1, m - 1)]
        T = (Vector(b) - Vector(a)).normalized()
        N = Vector(normals[i]).normalized()
        B = T.cross(N).normalized()
        N = B.cross(T).normalized()
        p = Vector(pts[i])
        w = ws[i] * 0.5
        rings.append([bm.verts.new(p + B * w - N * thick * 0.5), bm.verts.new(p + B * w + N * thick),
                      bm.verts.new(p - B * w + N * thick), bm.verts.new(p - B * w - N * thick * 0.5)])
    last = m if closed else m - 1
    for i in range(last):
        r0, r1 = rings[i], rings[(i + 1) % m]
        for j in range(4):
            bm.faces.new((r0[j], r0[(j + 1) % 4], r1[(j + 1) % 4], r1[j]))
    if not closed:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
    return new_object(name, bm, mat)


def strip(name, pts, nrm, width, thick, m, puff=0.0, ends=0.0):
    """A padded strap through pts: rounded edges, fuller by `puff` down the middle, drawn
    in over the last `ends` (a share) at both ends."""
    k = len(pts)
    prof = [(-0.5, -0.4), (-0.5, 0.45), (-0.44, 0.9), (-0.22, 1.0), (0.0, 1.0), (0.22, 1.0), (0.44, 0.9), (0.5, 0.45), (0.5, -0.4)]
    P = np.array([list(p) for p in pts], float)
    N_ = np.array([list(n) for n in nrm], float)
    T = np.gradient(P, axis=0)
    T /= np.sqrt((T ** 2).sum(1))[:, None]
    N_ = N_ - T * (N_ * T).sum(1)[:, None]
    N_ /= np.sqrt((N_ ** 2).sum(1))[:, None]
    B = np.cross(T, N_)
    G = []
    for i in range(k):
        t = i / (k - 1)
        w = width(t) if callable(width) else width
        e = 1.0 if ends <= 0 else 0.45 + 0.55 * sstep(0.0, ends, min(t, 1.0 - t))
        G.append([P[i] + B[i] * (w * a) + N_[i] * (thick * b * e + puff * e * max(0.0, 1.0 - (2 * a) ** 2) * (b > 0)) for a, b in prof])
    ob = grid_object(name, np.array(G), m, closed=True, caps=(True, True))
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(ob.data)
    bm.free()
    return ob


def block(name, centre, size, mat=None, rot=None, taper=1.0, bevel=0.0):
    """A box (tapering toward +Z by `taper`), optionally turned by a rotation matrix."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        k = taper if v.co.z > 0 else 1.0
        v.co = Vector((v.co.x * size[0] * k, v.co.y * size[1] * k, v.co.z * size[2]))
    if bevel > 0:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=1, affect='EDGES')
    if rot is not None:
        bmesh.ops.rotate(bm, verts=bm.verts, cent=Vector(), matrix=rot)
    bmesh.ops.translate(bm, vec=Vector(centre), verts=bm.verts)
    return new_object(name, bm, mat)


def ball(name, centre, size, mat=None, subdiv=2):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2])) + Vector(centre)
    return new_object(name, bm, mat)


def prism(name, a, b, r1, r2, n=6, mat=None):
    """A tapered n-sided stick from a to b."""
    a, b = Vector(a), Vector(b)
    d = b - a
    ref = X if abs(d.normalized().x) < 0.9 else Y
    return sweep(name, [St(a, r1), St(b, r2)], n=n, dense=1, right=ref, front=d.cross(ref), mat=mat)


def aim(direction, up=Z):
    """A rotation that takes +Z to `direction`."""
    return Vector((0, 0, 1)).rotation_difference(Vector(direction).normalized()).to_matrix()


def deform(ob, fn):
    """Move every vertex: fn(co, normal) -> new co."""
    me = ob.data
    me.update()
    cos = [fn(v.co.copy(), v.normal.copy()) for v in me.vertices]
    for v, c in zip(me.vertices, cos):
        v.co = c
    me.update()
    return ob


def crumple(ob, amp=0.008, freq=(9.0, 9.0, 22.0), seed=0, where=None):
    """Cloth folds: ridged noise pushed along the normals. `freq` per axis: a high Z
    frequency with low X and Y gives the bunched, horizontal folds of a sleeve or a
    trouser leg; the other way round, the hanging folds of a coat. `where(co)` scales it."""
    off = Vector((seed * 7.3, seed * 3.1, seed * 5.7))

    def fn(co, n):
        p = Vector((co.x * freq[0], co.y * freq[1], co.z * freq[2])) + off
        v = 1.0 - 2.0 * abs(noise.noise(p))
        v += 0.5 * noise.noise(p * 2.1 + off)
        k = where(co) if where else 1.0
        return co + n * (amp * v * k)
    return deform(ob, fn)


def fuse(name, parts, voxel=0.006, mat=None):
    """Join overlapping closed shapes into one skin (a voxel remesh)."""
    ob = parts[0]
    if len(parts) > 1:
        activate(ob, parts[1:])
        bpy.ops.object.join()
    ob.name = name
    r = ob.modifiers.new("remesh", 'REMESH')
    r.mode = 'VOXEL'
    r.voxel_size = voxel
    r.adaptivity = 0.0
    ob = bake_modifiers(ob)
    if mat is not None:
        ob.data.materials.clear()
        ob.data.materials.append(mat)
    return ob


def no_needles(bm):
    """Turn the long edge of every triangle far longer than it is tall, where the two faces
    it makes with its neighbour lie better: a needle on edge shades as a black hair."""
    def face(a, b, c):
        n = (b - a).cross(c - a)
        long_ = max((b - a).length, (c - b).length, (a - c).length, 1e-9)
        return n.normalized() if n.length > 1e-14 else Vector(), n.length / long_ ** 2
    for _ in range(3):
        turned = 0
        for f in [f for f in bm.faces if len(f.verts) == 3]:
            if not f.is_valid:
                continue
            p = [v.co for v in f.verts]
            if face(*p)[1] > 0.10:
                continue
            e = max(f.edges, key=lambda q: q.calc_length())
            if len(e.link_faces) != 2:
                continue
            g = [q for q in e.link_faces if q is not f][0]
            if len(g.verts) != 3:
                continue
            a, b = e.verts
            c = [v for v in f.verts if v not in e.verts][0]
            d = [v for v in g.verts if v not in e.verts][0]
            if c is d or bm.edges.get((c, d)) is not None:
                continue
            ng, qg = face(*[v.co for v in g.verts])
            n0, q0 = face(a.co, c.co, d.co)
            n1, q1 = face(b.co, d.co, c.co)
            if n0.dot(ng) < 0:
                n0, n1 = -n0, -n1
            if min(q0, q1) > face(*p)[1] and n0.dot(ng) > 0.6 and n1.dot(ng) > 0.6:
                bmesh.ops.rotate_edges(bm, edges=[e], use_ccw=False)
                turned += 1
        if not turned:
            break


def facet(ob, tris, jitter=0.0, seed=1, save=None):
    """Cut a form down to about `tris` triangles. `save` is a vertex group of detail to
    spare: the rest of the form gives up its triangles first."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.to_mesh(ob.data)
    have = len(bm.faces)
    bm.free()
    if tris and have > tris:
        d = ob.modifiers.new("dec", 'DECIMATE')
        d.decimate_type = 'COLLAPSE'
        d.ratio = tris / have
        d.use_collapse_triangulate = True
        if save:
            d.vertex_group = save
            d.vertex_group_factor = 1.0
        ob = bake_modifiers(ob)
        # Needles left by the cutting shade as black hairs: fold them away.
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bmesh.ops.dissolve_degenerate(bm, dist=0.0005, edges=bm.edges[:])
        bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
        no_needles(bm)
        bm.to_mesh(ob.data)
        bm.free()
    if jitter > 0:
        rnd = random.Random(seed)
        ob.data.update()
        for v in ob.data.vertices:
            v.co += v.normal * rnd.uniform(-jitter, jitter)
    ob.data.update()
    return ob


# ---------------------------------------------------------------- weights and parts

def weigh(ob, fn):
    """Vertex groups from fn(co) -> {bone: weight} (normalised here)."""
    groups = {}
    for v in ob.data.vertices:
        w = fn(v.co)
        tot = sum(max(0.0, x) for x in w.values())
        for b, x in w.items():
            if x <= 1e-4:
                continue
            g = groups.get(b)
            if g is None:
                g = groups[b] = ob.vertex_groups.new(name=b)
            g.add([v.index], x / tot, 'REPLACE')
    return ob


def rigid(ob, bone):
    vg = ob.vertex_groups.new(name=bone)
    vg.add(list(range(len(ob.data.vertices))), 1.0, 'REPLACE')
    return ob


def tag(ob, part):
    """Say which part of the outfit a piece is (written to UV2 when the pieces join)."""
    ob["part"] = part
    return ob


# Faces meeting at less than this are shaded as one curved surface; sharper, a crease.
CREASE = math.radians(55.0)
# The fine versions of the pieces, which the textures are baked from.
FINE = []


def soften(ob, angle=CREASE):
    """Smooth-shade a piece, keeping an edge hard only where its faces really turn: a
    hem, a buckle's corner, where panels meet."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    for f in bm.faces:
        f.smooth = True
    for e in bm.edges:
        e.smooth = len(e.link_faces) == 2 and e.calc_face_angle(0.0) < angle
    bm.to_mesh(ob.data)
    bm.free()
    return ob


def coords(me):
    co = np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get("co", co)
    return co.reshape(-1, 3)


def tint(ob, fn):
    """Paint a piece: fn(points) -> (n, 3) multipliers over its material's colour."""
    me = ob.data
    a = me.color_attributes.get("tint") or me.color_attributes.new("tint", 'FLOAT_COLOR', 'POINT')
    c = np.ones((len(me.vertices), 4))
    if fn is not None:
        c[:, :3] = fn(coords(me))
    a.data.foreach_set("color", c.ravel())


def piece(ob, part, bone=None, w=None, tris=None, seed=1, paint=None, after=None, crease=CREASE, save=None):
    """Finish a piece: paint it, keep the fine version for the bake, cut it to its
    triangles, round it off, weight it (one bone, or a weight function) and tag it.
    `after(ob)` finishes both versions (gives a sheet its thickness)."""
    box_uv(ob)
    tint(ob, paint)
    fine = ob.copy()
    fine.data = ob.data.copy()
    link(fine)
    if tris is not None:
        ob = facet(ob, int(tris * (1.0 if part == "skin" else max(0.9, THIN[0]) if part == "boots" else THIN[0])), save=save)
    if after is not None:
        ob, fine = after(ob), after(fine)
    soften(ob, crease)
    soften(fine, crease)
    fine["part"] = part
    FINE.append(fine)
    if w is not None:
        weigh(ob, w)
    elif bone is not None:
        rigid(ob, bone)
    # Not cut down: it is its own fine version (bake_textures).
    ob["whole"] = tris is None and after is None
    return tag(ob, part)


# ---------------------------------------------------------------- the skeleton

HUMANOID_BONES = [
    # name, head joint, tail joint, parent
    ("hips", "hips", "spine", None),
    ("spine", "spine", "chest", "hips"),
    ("chest", "chest", "upper", "spine"),
    ("neck", "upper", "head_low", "chest"),
    ("head", "head_low", "head_top", "neck"),
]
for _s in ("L", "R"):
    HUMANOID_BONES += [
        ("upper_arm." + _s, "shoulder." + _s, "elbow." + _s, "chest"),
        ("forearm." + _s, "elbow." + _s, "wrist." + _s, "upper_arm." + _s),
        ("hand." + _s, "wrist." + _s, "hand." + _s, "forearm." + _s),
        ("fingers." + _s, "hand." + _s, "fingers." + _s, "hand." + _s),
        ("thumb." + _s, "wrist." + _s, "thumb." + _s, "hand." + _s),
        ("thigh." + _s, "hip." + _s, "knee." + _s, "hips"),
        ("shin." + _s, "knee." + _s, "ankle." + _s, "thigh." + _s),
        ("foot." + _s, "ankle." + _s, "toe." + _s, "shin." + _s),
    ]

SIDES = (("L", 1.0), ("R", -1.0))


def joints(s=1.0, wide=1.0, hips=1.0):
    """The joints of an adult about seven and a half heads tall: 1.76 m to the top of the
    skull at s = 1. `wide` is the shoulders' width, `hips` the hips'."""
    P = {}
    P["hips"] = Vector((0, 0.0, 0.95))
    P["spine"] = Vector((0, 0.005, 1.115))
    P["chest"] = Vector((0, 0.0, 1.29))
    P["upper"] = Vector((0, 0.01, 1.41))
    P["neck"] = Vector((0, 0.005, 1.49))
    P["head_low"] = Vector((0, -0.005, 1.57))
    P["head_top"] = Vector((0, 0.005, 1.76))
    sh = 0.18 * wide
    for side, sx in SIDES:
        P["shoulder." + side] = Vector((sx * sh, 0.01, 1.41))
        # Arms hang a little out from the body: the rest pose the game animates from.
        P["elbow." + side] = Vector((sx * (sh + 0.06), 0.025, 1.12))
        P["wrist." + side] = Vector((sx * (sh + 0.10), -0.01, 0.875))
        # The knuckles are set high in the hand, so the fingers close round what the palm
        # holds: the game hangs tools 5 cm below the wrist.
        P["hand." + side] = Vector((sx * (sh + 0.107), -0.019, 0.8))
        P["fingers." + side] = Vector((sx * (sh + 0.112), -0.03, 0.705))
        P["thumb." + side] = Vector((sx * (sh + 0.09), -0.066, 0.812))
        lx = 0.095 * hips
        P["hip." + side] = Vector((sx * lx, 0.0, 0.905))
        P["knee." + side] = Vector((sx * (lx + 0.01), -0.015, 0.5))
        P["ankle." + side] = Vector((sx * (lx + 0.01), 0.025, 0.1))
        P["toe." + side] = Vector((sx * (lx + 0.015), -0.15, 0.04))
    return {k: v * s for k, v in P.items()}


# The cloth and hair bones of the keeper being built: (name, head, tail, parent). The
# game swings every bone called sway.* as a damped pendulum; no clip keys them.
SWAY = []


def sway(name, head, tail, parent):
    SWAY.append(("sway." + name, Vector(head), Vector(tail), parent))
    return "sway." + name


def hung(bone, share, **others):
    """Weights for a stiff thing that hangs: only part of its bone's swing. The game's
    pendulum lies over at its limit, near seventy degrees, for as long as anyone runs, and
    a satchel or a braid that went all that way would be inside the body. `others`: what
    else it goes with (thigh_R=0.4); the hips have the rest."""
    w = {k.replace("_", "."): v for k, v in others.items()}
    return lambda c: {bone: share, "hips": 1.0 - share - sum(w.values()), **w}


def make_armature(name, P, extra=()):
    arm = bpy.data.armatures.new(name + "_rig")
    rig = link(bpy.data.objects.new(name + "_rig", arm))
    activate(rig)
    bpy.ops.object.mode_set(mode='EDIT')
    eb = arm.edit_bones
    for bname, h, t, parent in HUMANOID_BONES:
        b = eb.new(bname)
        b.head = P[h]
        b.tail = P[t]
        b.roll = 0.0
        if parent:
            b.parent = eb[parent]
            b.use_connect = False
    for bname, h, t, parent in extra:
        b = eb.new(bname)
        b.head, b.tail, b.roll = h, t, 0.0
        b.parent = eb[parent]
        b.use_connect = False
    bpy.ops.object.mode_set(mode='OBJECT')
    return rig


# ---- weights from the joints ----

def w_torso(P, tails=0.0, skirt=None):
    """The trunk by height; below the hips a coat's skirt hangs free. `tails` is how far
    down it goes (m). `skirt` is its sway bones as {name: angle round the body it hangs
    at (as Torso.around)}: the cloth goes over to them with a smooth falloff from the
    hip line, each taking the part nearest it."""
    def fn(c):
        z = c.z
        a = sstep(P["spine"].z - 0.07, P["spine"].z + 0.05, z)
        b = sstep(P["chest"].z - 0.06, P["chest"].z + 0.06, z)
        d = sstep(P["upper"].z + 0.03, P["upper"].z + 0.1, z) * sstep(0.12, 0.07, abs(c.x))
        w = {"hips": 1.0 - a, "spine": a * (1.0 - b), "chest": b * (1.0 - d), "neck": b * d}
        top = P["hips"].z - 0.03
        if tails > 0.0 and z < top:
            k = clamp((top - z) / tails)
            if not skirt:
                skirt_ = {}
            else:
                skirt_ = skirt
            # The skirt goes with the legs exactly as the trousers under it do (see
            # trousers()), so a stride or a kick lifts the cloth and never comes through
            # it; what the legs leave, the sway bones have.
            h = sstep(P["hip.L"].z - 0.06, P["hip.L"].z + 0.05, z)
            left = sstep(-0.075, 0.075, c.x)
            follow = (1.0 - h) * 0.86
            ang = math.atan2(c.y, c.x)
            near = {n: max(0.0, math.cos(ang - at)) ** 3 for n, at in skirt_.items()}
            tot = sum(near.values()) or 1.0
            swing = min(0.09 * k * k * (3.0 - 2.0 * k), 1.0 - follow) if skirt_ else 0.0
            w = {"hips": 1.0 - follow - swing, "thigh.L": follow * left, "thigh.R": follow * (1.0 - left)}
            for n, v in near.items():
                w[n] = swing * v / tot
        return w
    return fn


def skirt_bones(T, P, hem, names=("coat.L", "coat.R", "coat.B"), parent="hips"):
    """Sway bones down a coat's skirt, on its surface: front left, front right and back.
    Returns the {bone: angle} that w_torso wants."""
    top = P["hips"].z - 0.03
    out = {}
    for n, ang in zip(names, (math.radians(-55.0), math.radians(235.0), math.radians(90.0))):
        h, _ = T.around(ang, top, 0.0)
        t, _ = T.around(ang, hem, 0.0)
        out[sway(n, h, t, parent)] = math.atan2(h.y, h.x)
    return out


def w_arm(P, side):
    S, E, Wr = P["shoulder." + side], P["elbow." + side], P["wrist." + side]
    axis = ((E - S).normalized() + (Wr - E).normalized()).normalized()

    def fn(c):
        b = sstep(-0.045, 0.045, (c - E).dot(axis))
        return {"upper_arm." + side: 1.0 - b, "forearm." + side: b}
    return fn


def w_leg(P, side, pelvis=True):
    H, K, A = P["hip." + side], P["knee." + side], P["ankle." + side]
    axis = ((K - H).normalized() + (A - K).normalized()).normalized()

    def fn(c):
        b = sstep(-0.05, 0.05, (c - K).dot(axis))
        w = {"thigh." + side: 1.0 - b, "shin." + side: b}
        if pelvis:
            h = sstep(H.z - 0.04, H.z + 0.05, c.z)
            w = {"hips": h, "thigh." + side: (1.0 - h) * (1.0 - b), "shin." + side: (1.0 - h) * b}
        return w
    return fn


def w_boot(P, side):
    A = P["ankle." + side]

    def fn(c):
        # The instep is the foot's, but only low down: the shaft's front is the shin's.
        f = max(sstep(A.z + 0.07, A.z - 0.005, c.z), sstep(A.y - 0.03, A.y - 0.085, c.y) * sstep(A.z + 0.115, A.z + 0.045, c.z))
        return {"shin." + side: 1.0 - f, "foot." + side: f}
    return fn


# ---------------------------------------------------------------- the trunk

class Torso:
    """A coat or jumper as stacked cross-sections: (z, y centre, half-width, half-depth
    front, half-depth back, squareness). Knows its own surface, so pockets, buttons,
    belts and straps can be laid on it."""

    def __init__(self, rows):
        self.rows = sorted(rows)
        self.skin = None

    def wear(self, ob):
        """Lay everything put on after this over `ob` as it is, folds and all."""
        dg = bpy.context.evaluated_depsgraph_get()
        self.skin = BVHTree.FromObject(ob, dg)
        return ob

    def on(self, ang, z, out=0.0):
        """As around(), but on the garment as it hangs (wear)."""
        p, n = self.around(ang, z)
        if self.skin is not None:
            hit, hn, _, d = self.skin.ray_cast(p + n * 0.05, -n, 0.09)
            if hit is not None:
                p = hit
        return p + n * out, n

    def at(self, z):
        r = self.rows
        return tuple(curve([q[0] for q in r], [q[1:] for q in r], z)[0])

    def around(self, ang, z, out=0.0):
        """A point on the surface at height z, `ang` round from the left side (+X) by way
        of the back; the front is -90 degrees. Returns (point, outward normal)."""
        yc, rx, rf, rb, sq = self.at(z)
        ca, sa = math.cos(ang), math.sin(ang)
        ry = rb if sa > 0 else rf
        x, y = spow(ca, 2.0 / sq) * rx, spow(sa, 2.0 / sq) * ry
        n = Vector((spow(ca, 2.0 - 2.0 / sq) / rx, spow(sa, 2.0 - 2.0 / sq) / ry, 0.0))
        n = n.normalized() if n.length > 1e-9 else Vector((ca, sa, 0))
        return Vector((x, yc + y, z)) + n * out, n

    def front(self, x, z, out=0.0):
        """The point on the front at (x, z), and the normal there."""
        yc, rx, rf, rb, sq = self.at(z)
        k = clamp(abs(x) / rx, 0.0, 0.999)
        ang = -math.acos(spow(k, sq / 2.0) * (1 if x >= 0 else -1))
        return self.on(ang, z, out)

    def back(self, x, z, out=0.0):
        yc, rx, rf, rb, sq = self.at(z)
        k = clamp(abs(x) / rx, 0.0, 0.999)
        ang = math.acos(spow(k, sq / 2.0) * (1 if x >= 0 else -1))
        return self.on(ang, z, out)

    def grid(self, z0, z1, open_=None, n=130, step=0.0075, front=0.0):
        """Points over the surface from height z1 down to z0: right round, or from one
        front edge round the back to the other where open_(z) is the half-width of the
        opening. `front` lets the edges fall a little forward."""
        rows = []
        zs = np.linspace(z1, z0, max(3, int(round((z1 - z0) / step)) + 1))
        for z in zs:
            yc, rx, rf, rb, sq = self.at(z)
            w = 0.0 if open_ is None else max(open_(z), 0.0)
            k = clamp(w / rx, 0.0, 0.98)
            a0 = -math.acos(k ** (sq / 2.0))          # the left front edge
            a = np.linspace(a0, math.pi - a0, 361)
            ca, sa = np.cos(a), np.sin(a)
            e = 2.0 / sq
            x = np.sign(ca) * np.abs(ca) ** e * rx
            y = np.sign(sa) * np.abs(sa) ** e * np.where(sa > 0, rb, rf) + yc
            q = np.concatenate([[0], np.cumsum(np.hypot(np.diff(x), np.diff(y)))])
            t = np.linspace(0, q[-1], n) if open_ is not None else np.arange(n) / n * q[-1]
            rows.append(np.stack([np.interp(t, q, x), np.interp(t, q, y), np.full(n, z)], 1))
        return np.array(rows)

    def mesh(self, name, mat, n=60, step=0.012):
        G = self.grid(self.rows[0][0], self.rows[-1][0], None, n, step)
        return grid_object(name, G, mat, closed=True, caps=(True, True))

    def patch(self, name, outline, mat, out=0.004, thick=0.008, back=False, grid=0.012, puff=0.0):
        """A flat piece sewn on the front (or back): `outline` is its (x, z) corners in
        order. It is laid out in rows across, so it follows the surface under it however
        that curves, standing `out` proud of it."""
        surf = self.back if back else self.front
        pts = [Vector(p) for p in outline]
        m = len(pts)
        z0, z1 = min(p.y for p in pts), max(p.y for p in pts)
        rows = max(2, round((z1 - z0) / grid))
        span = []
        for r in range(rows + 1):
            z = z0 + (z1 - z0) * (0.004 + 0.992 * r / rows)
            xs = []
            for i in range(m):
                a, b = pts[i], pts[(i + 1) % m]
                if (a.y - z) * (b.y - z) <= 0.0 and abs(a.y - b.y) > 1e-9:
                    xs.append(a.x + (b.x - a.x) * (z - a.y) / (b.y - a.y))
            lo_x, hi_x = min(xs), max(xs)
            if hi_x - lo_x < 0.003:
                mid = (lo_x + hi_x) * 0.5
                lo_x, hi_x = mid - 0.0015, mid + 0.0015
            span.append((z, lo_x, hi_x))
        cols = max(1, round(max(h - l for _, l, h in span) / grid))
        bm = bmesh.new()
        top = [[bm.verts.new(surf(l + (h - l) * c / cols, z, out + thick * (0.55 if c in (0, cols) or r in (0, rows) else 1.0)
                                    + puff * math.sin(math.pi * c / cols) * math.sin(math.pi * r / rows))[0]) for c in range(cols + 1)] for r, (z, l, h) in enumerate(span)]
        for r in range(rows):
            for c in range(cols):
                bm.faces.new((top[r][c], top[r][c + 1], top[r + 1][c + 1], top[r + 1][c]))
        # The edge, turned down into the cloth.
        ring = [(0, c) for c in range(cols + 1)] + [(r, cols) for r in range(1, rows + 1)] + \
               [(rows, c) for c in range(cols - 1, -1, -1)] + [(r, 0) for r in range(rows - 1, 0, -1)]
        low = []
        for r, c in ring:
            z, l, h = span[r]
            low.append(bm.verts.new(surf(l + (h - l) * c / cols, z, min(out - 0.012, -0.004))[0]))
        k = len(ring)
        for i in range(k):
            r0, c0 = ring[i]
            r1, c1 = ring[(i + 1) % k]
            bm.faces.new((top[r0][c0], low[i], low[(i + 1) % k], top[r1][c1]))
        return new_object(name, bm, mat)

    def strap(self, name, angs_z, width, thick, mat, out=0.004, closed=False):
        """A band laid on the surface through (angle, z) points."""
        pts, nrm = [], []
        for ang, z in angs_z:
            p, n = self.on(ang, z, out)
            pts.append(p)
            nrm.append(n)
        return band(name, pts, nrm, width, thick, mat, closed)

    def belt(self, name, z, width, thick, mat, out=0.003, n=40, tilt=0.0):
        return self.strap(name, [(2 * math.pi * i / n, z + tilt * math.cos(2 * math.pi * i / n)) for i in range(n)],
                          width, thick, mat, out, closed=True)


# ---------------------------------------------------------------- paint, bake, export

LIGHT = Vector((0.3, -0.55, 0.78)).normalized()


def paint_tone(ob, seed=0, grime=None):
    """The hand-painted light, shade and wear, as a colour attribute the materials
    multiply by: lighter where it faces up and forward; dark in the valleys of the folds
    and pale along their crests, as worn cloth is; patchy, not a flat fill; darker where
    dirt gathers (`grime(co)`: boot tops, knees, cuffs, hems); lighter toward the head.
    Each piece's own paint ("tint") goes on top."""
    me = ob.data
    me.update()
    co = coords(me)
    n = len(co)
    no = np.empty(n * 3)
    me.vertex_normals.foreach_get("vector", no)
    no = no.reshape(-1, 3)
    ed = np.empty(len(me.edges) * 2, int)
    me.edges.foreach_get("vertices", ed)
    a, b = ed[0::2], ed[1::2]
    deg = np.maximum(np.bincount(a, minlength=n) + np.bincount(b, minlength=n), 1)

    def spread(x):
        return np.stack([(np.bincount(a, x[b, i], n) + np.bincount(b, x[a, i], n)) / deg for i in range(x.shape[1])], 1)
    # How far the surface lies under its own surroundings, close to and further out.
    avg = co
    for _ in range(3):
        avg = spread(avg)
    near = ((avg - co) * no).sum(1)
    for _ in range(14):
        avg = spread(avg)
    far = ((avg - co) * no).sum(1)
    t = 1.0 - np.clip(near / 0.0016, -1.0, 1.0) * 0.15 - np.clip(far / 0.0055, -1.0, 1.0) * 0.30
    t *= np.array([1.0 + 0.10 * noise.noise(Vector((p[0] * 5.0 + seed, p[1] * 5.0, p[2] * 3.5))) + 0.05 * noise.noise(Vector((p[0] * 19, p[1] * 19, p[2] * 15 + seed))) for p in co])
    if grime is not None:
        t *= np.array([grime(Vector(p)) for p in co])
    top = max(co[:, 2].max(), 1e-3)
    t *= 0.92 + 0.12 * co[:, 2] / top
    li = np.empty(len(me.loops), int)
    me.loops.foreach_get("vertex_index", li)
    cn = np.empty(len(me.loops) * 3)
    me.corner_normals.foreach_get("vector", cn)
    cn = cn.reshape(-1, 3)
    light = 0.84 + 0.2 * np.clip(cn @ np.array(LIGHT), 0, 1) + 0.05 * cn[:, 2]
    c = np.ones((len(li), 4))
    own = np.ones((n, 4))
    ti = me.color_attributes.get("tint")
    if ti is not None:
        buf = np.empty(n * 4)
        ti.data.foreach_get("color", buf)
        own = buf.reshape(-1, 4)
    c[:, :3] = (light * t[li])[:, None] * own[li][:, :3]
    attr = me.color_attributes.get("tone") or me.color_attributes.new("tone", 'FLOAT_COLOR', 'CORNER')
    attr.data.foreach_set("color", c.ravel())
    me.update()


def grime_of(P):
    """Where a working keeper's clothes are dirty: mud up the boots, darkest at the sole;
    the knees; the cuffs and the hands' backs; the seat and the hem of a coat."""
    knee = P["knee.L"].z
    wrists = [P["wrist.L"], P["wrist.R"]]
    hem = P["hips"].z - 0.12

    def fn(p):
        g = 1.0 - 0.3 * gauss(p.z, 0.09) - 0.12 * gauss(p.z - 0.2, 0.14)
        g -= 0.16 * gauss(p.z - knee + 0.02, 0.06) * (1.0 if p.y < 0.0 else 0.4) * (1.0 if abs(p.x) < 0.2 else 0.0)
        g -= 0.1 * gauss(p.z - hem, 0.07) * (1.0 if abs(p.x) < 0.24 else 0.0)
        for w in wrists:
            g -= 0.1 * gauss((p - w).length, 0.06)
        return max(0.55, g)
    return fn


# How much of the texture each part gets for its size: a face is looked at closely.
SHARP = {"skin": 1.7, "eyes": 3.0, "brows": 1.6, "hair": 1.15, "beard": 1.15, "hat": 1.15, "soles": 0.6, "boots": 0.9}


def join_pieces(name, parts):
    """One mesh out of the pieces; each triangle's part goes into a second UV channel."""
    for o in parts:
        me = o.data
        for lay in [q.name for q in me.uv_layers if q.name != "cloth"]:
            me.uv_layers.remove(me.uv_layers[lay])
        me.uv_layers.new(name="UVMap")
        uv2 = me.uv_layers.new(name="part")
        u = (PARTS.index(o.get("part", "trim")) + 0.5) / 32.0
        for d in uv2.data:
            d.uv = (u, 0.75 if o.get("whole") else 0.5)
        me.uv_layers["UVMap"].active = True
        me.uv_layers["UVMap"].active_render = True
    body = parts[0]
    activate(body, parts[1:])
    bpy.ops.object.join()
    body.name = name
    body.data.name = name
    return body


def unwrap(ob, top):
    """Lay the mesh out flat in the texture, the face larger than its size."""
    activate(ob)
    me = ob.data
    me.uv_layers["UVMap"].active = True
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.0)
    bpy.ops.object.mode_set(mode='OBJECT')
    uv, pt = me.uv_layers["UVMap"].data, me.uv_layers["part"].data
    # Every island to its true size first (metres), then each part by how close it's seen.
    for f in me.polygons:
        k = SHARP.get(PARTS[int(pt[f.loop_start].uv[0] * 32.0)], 1.0)
        if PARTS[int(pt[f.loop_start].uv[0] * 32.0)] == "skin" and f.center.z < top - 0.32:
            k = 1.1
        for li in f.loop_indices:
            uv[li].uv = uv[li].uv * k
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.select_all(action='SELECT')
    bpy.ops.uv.pack_islands(rotate=True, scale=True, margin_method='FRACTION', margin=0.0025, shape_method='CONCAVE')
    bpy.ops.object.mode_set(mode='OBJECT')


def whole_texels(ob, size):
    """Which texels belong to pieces that were never cut down (join_pieces marks them)."""
    me = ob.data
    n = len(me.loops)
    uv, pt = np.empty(n * 2), np.empty(n * 2)
    me.uv_layers["UVMap"].data.foreach_get("uv", uv)
    me.uv_layers["part"].data.foreach_get("uv", pt)
    uv, pt = uv.reshape(-1, 2) * size, pt.reshape(-1, 2)
    out = np.zeros((size, size), bool)
    me.calc_loop_triangles()
    for t in me.loop_triangles:
        if pt[t.loops[0], 1] < 0.6:
            continue
        a, b, c = uv[list(t.loops)]
        lo = np.maximum(np.floor(np.minimum(np.minimum(a, b), c)).astype(int) - 3, 0)
        hi = np.minimum(np.ceil(np.maximum(np.maximum(a, b), c)).astype(int) + 3, size - 1)
        det = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
        if abs(det) < 1e-9:
            continue
        x, y = np.meshgrid(np.arange(lo[0], hi[0] + 1) + 0.5, np.arange(lo[1], hi[1] + 1) + 0.5)
        inside = np.ones(x.shape, bool)
        for p, q in ((a, b), (b, c), (c, a)):
            d = ((q[0] - p[0]) * (y - p[1]) - (q[1] - p[1]) * (x - p[0])) * np.sign(det)
            inside &= d >= -2.0 * np.hypot(*(q - p))
        out[lo[1]:hi[1] + 1, lo[0]:hi[0] + 1] |= inside
    for d in me.uv_layers["part"].data:
        d.uv[1] = 0.5
    return out.reshape(-1, 1)


def stand_off(ob, part, by):
    """Move one part's pieces by a vector."""
    me = ob.data
    lay = me.uv_layers["part"].data
    k = PARTS.index(part)
    at = sorted({v for f in me.polygons if int(lay[f.loop_start].uv[0] * 32) == k for v in f.vertices})
    for v in at:
        me.vertices[v].co += Vector(by)
    me.update()


def bake_textures(ob, fine, size=TEX):
    """Bake the fine pieces' colours, shading and relief into the cut-down mesh's colour
    texture and normal map, and swap every material for one that uses them."""
    unwrap(ob, max(v.co.z for v in ob.data.vertices))
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    bk = sc.render.bake
    bk.margin = 8
    bk.margin_type = 'EXTEND'
    bk.cage_extrusion = 0.006
    bk.max_ray_distance = 0.02
    sc.world = sc.world or bpy.data.worlds.new("w")
    sc.world.light_settings.distance = 0.35
    mats = [m for m in ob.data.materials]
    whole = whole_texels(ob, size)
    # What hangs from the belt or a strap is baked clear of the body: an arm at rest beside
    # the satchel would take its colour, and its shade would stay behind when it swings.
    for o in (ob, fine):
        stand_off(o, "kit", (3.0, 0.0, 0.0))

    def bake(kind, spp, from_fine, data=False):
        img = bpy.data.images.new("%s_%s_%d" % (ob.name, kind, from_fine), size, size, alpha=True)
        if data:
            img.colorspace_settings.name = 'Non-Color'
        for m in mats:
            nt = m.node_tree
            node = nt.nodes.get("_bake") or nt.nodes.new("ShaderNodeTexImage")
            node.name = "_bake"
            node.image = img
            nt.nodes.active = node
        sc.cycles.samples = spp
        bk.use_selected_to_active = from_fine
        fine.hide_render = not from_fine
        # The mesh being baked to must not shade the fine one it lies among.
        for way in ("visible_shadow", "visible_diffuse", "visible_glossy"):
            setattr(ob, way, not from_fine)
        activate(ob, [fine] if from_fine else [])
        kw = {"pass_filter": {'COLOR'}} if kind == 'DIFFUSE' else {}
        bpy.ops.object.bake(type=kind, use_clear=True, use_selected_to_active=from_fine, cage_extrusion=bk.cage_extrusion,
                            max_ray_distance=bk.max_ray_distance, margin=8, margin_type='EXTEND', **kw)
        px = np.empty(size * size * 4, np.float32)
        img.pixels.foreach_get(px)
        return px.reshape(-1, 4)

    def fill(px, has):
        """Spread the colours over the empty texels, so the smaller copies of the texture
        the game draws from far off have no black creeping in along the seams."""
        px, has = px.reshape(size, size, 3), has.reshape(size, size, 1).astype(float)
        levels = [(px * has, has)]
        while levels[-1][1].shape[0] > 1:
            a, k = levels[-1]
            n = a.shape[0] // 2
            a, k = a.reshape(n, 2, n, 2, 3).sum((1, 3)), k.reshape(n, 2, n, 2, 1).sum((1, 3))
            d = np.maximum(k, 1.0)
            levels.append((a / d, (k > 0).astype(float)))
        up = levels[-1][0]
        for a, k in reversed(levels[:-1]):
            up = np.where(k > 0, a, np.repeat(np.repeat(up, 2, 0), 2, 1))
        return up.reshape(-1, 3)

    lost = [np.zeros((size * size, 1), bool)]
    drawn = [None]

    def both(kind, spp, data=False):
        """From the fine pieces; where no fine surface is near, from the mesh itself."""
        own = bake(kind, max(1, spp // 2), False, data)
        drawn[0] = own[:, 3] > 0.5
        a = bake(kind, spp, True, data)
        if kind == 'NORMAL':
            # Facing away: the ray came out through the back of some other piece.
            lost[0] = a[:, 2:3] < 0.55
        hit = (a[:, 3:4] > 0.5) & ~whole & ~lost[0]
        return np.where(hit, a, own)[:, :3]
    nm = both('NORMAL', 6, True).astype(float)
    c = both('DIFFUSE', 6).astype(float)
    ao = np.clip(both('AO', 20, True)[:, :1], 0.0, 1.0)
    # Shut the pinholes a stray ray leaves in the shading, without touching the folds.
    q = ao.reshape(size, size)
    for pick in (np.maximum, np.minimum):
        for axis in (0, 1):
            q = pick.reduce([np.roll(q, d, axis) for d in (-3, -2, -1, 0, 1, 2, 3)])
    ao = q.reshape(-1, 1)
    # Shadows gather in the folds, a grain over everything as brushed paint has.
    grain = np.random.default_rng(7).normal(0.0, 0.007, (size // 2, size // 2))
    grain = np.kron(grain, np.ones((2, 2))).reshape(-1, 1)
    c = np.clip(c * (1.0 + grain) * (0.5 + 0.5 * ao), 0.0, 1.0)
    L = np.sqrt(((nm * 2 - 1) ** 2).sum(1))
    nm = np.where(((L < 0.5) | (nm[:, 2] < 0.52))[:, None], np.array([0.5, 0.5, 1.0]), nm)
    c, nm = fill(c, drawn[0]), fill(nm, drawn[0])

    def image(name, px, data):
        img = bpy.data.images.new(name, size, size, alpha=False)
        if data:
            img.colorspace_settings.name = 'Non-Color'
        img.pixels.foreach_set(np.concatenate([px, np.ones((len(px), 1))], 1).astype(np.float32).ravel())
        img.file_format = 'PNG'
        img.pack()
        return img
    stand_off(ob, "kit", (-3.0, 0.0, 0.0))
    m = bpy.data.materials.new(ob.name + "_mat")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.88
    bsdf.inputs["Specular IOR Level"].default_value = 0.25
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = image(ob.name, c, False)
    nt.links.new(t.outputs["Color"], bsdf.inputs["Base Color"])
    t2 = nt.nodes.new("ShaderNodeTexImage")
    t2.image = image(ob.name + "_normal", nm, True)
    nn = nt.nodes.new("ShaderNodeNormalMap")
    nn.uv_map = "UVMap"
    nt.links.new(t2.outputs["Color"], nn.inputs["Color"])
    nt.links.new(nn.outputs["Normal"], bsdf.inputs["Normal"])
    ob.data.uv_layers.remove(ob.data.uv_layers["cloth"])
    for a in ("tone", "tint"):
        if a in ob.data.color_attributes:
            ob.data.color_attributes.remove(ob.data.color_attributes[a])
    ob.data.materials.clear()
    ob.data.materials.append(m)
    for f in ob.data.polygons:
        f.material_index = 0


MARKERS = {}


def mark(key, p):
    """A point for the game (the eyes), in its model space: +Y up, facing -Z, left -X."""
    MARKERS[key] = [-p[0], p[2], p[1]]


def export(name, rig, body):
    os.makedirs(OUT, exist_ok=True)
    with open(os.path.join(OUT, name + ".json"), "w") as f:
        json.dump(MARKERS, f, indent=1)
    MARKERS.clear()
    for pb in rig.pose.bones:
        pb.rotation_mode = 'QUATERNION'
    meta = animate.build(name, rig)
    if meta:
        with open(os.path.join(OUT, name + ".anims.json"), "w") as f:
            json.dump(meta, f, indent=1)
    activate(rig, [body])
    path = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_apply=False,
                              export_animations=bool(meta), export_animation_mode='ACTIONS', export_force_sampling=True,
                              export_anim_single_armature=True, export_reset_pose_bones=True,
                              export_skins=True, export_yup=True,
                              export_image_format='JPEG', export_jpeg_quality=92, export_texcoords=True, export_normals=True)
    unkey_sway(path)
    me = body.data
    me.calc_loop_triangles()
    print("EXPORTED", path, len(me.loop_triangles), "triangles")
    return path


def unkey_sway(path):
    """Take the sway bones out of every clip in a GLB. The exporter samples every bone,
    moving or not; the game swings these itself, and a clip that held them at rest would
    fight it."""
    import struct
    with open(path, "rb") as f:
        head = f.read(12)
        n, kind = struct.unpack("<II", f.read(8))
        doc = json.loads(f.read(n))
        rest = f.read()
    swaying = {i for i, node in enumerate(doc["nodes"]) if node.get("name", "").startswith("sway.")}
    for anim in doc.get("animations", []):
        keep = [c for c in anim["channels"] if c["target"]["node"] not in swaying]
        used = sorted({c["sampler"] for c in keep})
        anim["samplers"] = [anim["samplers"][i] for i in used]
        for c in keep:
            c["sampler"] = used.index(c["sampler"])
        anim["channels"] = keep
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    with open(path, "wb") as f:
        f.write(head[:8] + struct.pack("<I", 12 + 8 + len(text) + len(rest)))
        f.write(struct.pack("<II", len(text), kind) + text + rest)


def finish(name, P, s, parts):
    """Join, scale to the keeper's height, rig, paint, bake and export."""
    tris = {}
    for o in parts:
        o.data.calc_loop_triangles()
        tris[o["part"]] = tris.get(o["part"], 0) + len(o.data.loop_triangles)
    print("TRIS", sum(tris.values()), sorted(tris.items(), key=lambda q: -q[1]))
    body = join_pieces(name, parts)
    body.data.validate()
    for f in FINE:
        f.vertex_groups.clear()
    fine = join_pieces(name + "_fine", FINE)
    for ob in (body, fine):
        for v in ob.data.vertices:
            v.co *= s
        ob.data.update()
    for k in MARKERS:
        MARKERS[k] = [c * s for c in MARKERS[k]]
    grime = grime_of({k: v * s for k, v in P.items()})
    for ob in (body, fine):
        paint_tone(ob, seed=len(name), grime=grime)
    if LOOK:
        look(body, fine, LOOK)
        MARKERS.clear()
        return
    rig = make_armature(name, {k: v * s for k, v in P.items()}, [(n, Vector(h) * s, Vector(t) * s, par) for n, h, t, par in SWAY])
    bake_textures(body, fine)
    bpy.data.objects.remove(fine)
    mod = body.modifiers.new("rig", 'ARMATURE')
    mod.object = rig
    body.parent = rig
    export(name, rig, body)


def look(body, fine, out):
    """A quick look before any baking: the body from four sides, the head from three."""
    sc = bpy.context.scene
    fine.hide_render = True
    top = max(v.co.z for v in body.data.vertices)
    cam = link(bpy.data.objects.new("cam", bpy.data.cameras.new("cam")))
    sc.camera = cam
    cam.data.type = 'ORTHO'
    sun = link(bpy.data.objects.new("sun", bpy.data.lights.new("sun", 'SUN')))
    sun.data.energy = 3.0
    sun.data.angle = 0.12
    sun.rotation_euler = (math.radians(50), 0, math.radians(38))
    w = sc.world = bpy.data.worlds.new("look")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.5, 0.55, 0.62, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 0.7
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    sc.cycles.samples = 14
    sc.cycles.max_bounces = 1
    sc.cycles.use_denoising = True
    sc.view_settings.view_transform = 'Standard'
    for tag_, angs, gap, mid, tall, px in (("body", (0, 35, 90, 180), 0.98, 0.9, 1.95, 900), ("head", (0, 40, 90), 0.46, top - 0.17, 0.46, 620)):
        obs = []
        for i, a in enumerate(angs):
            o = body.copy()
            link(o)
            o.rotation_euler = (0, 0, math.radians(a))
            o.location = (i * gap, 0, 0)
            obs.append(o)
        wide = gap * len(angs)
        cam.location = ((len(angs) - 1) * gap / 2, -6, mid + 0.5)
        cam.rotation_euler = (math.pi / 2 - math.atan2(0.5, 6), 0, 0)
        cam.data.ortho_scale = max(wide, tall)
        sc.render.resolution_x, sc.render.resolution_y = int(px * wide / tall), px
        body.hide_render = True
        for o in obs:
            o.hide_render = False
        sc.render.filepath = "%s_%s.png" % (out, tag_)
        bpy.ops.render.render(write_still=True)
        for o in obs:
            bpy.data.objects.remove(o)


# ---------------------------------------------------------------- the body's pieces
# Everything below is built at the reference size (1.76 m) and scaled in finish().

# How far each keeper's cloth and gear is thinned to stay under 16,000 triangles; the
# relief lost goes into the normal map.
THIN = [1.0]


def begin(thin=1.0):
    THIN[0] = thin
    bpy.ops.wm.read_factory_settings(use_empty=True)
    MATS.clear()
    MARKERS.clear()
    SWAY.clear()
    FINE.clear()


def sstep_(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def lerp3(a, b, t):
    return Vector(a).lerp(Vector(b), t)


def gauss(d, r):
    return math.exp(-(d / r) ** 2)


# ---- how cloth folds

def crook(t, s, front, amp, w=0.021, rnd=None, reach=118, spread=0.052):
    """Where a limb bends: folds that fan out from the point of the joint and crowd into
    the crook of it. `front` is the angle of the crook."""
    out = []
    for i, o in enumerate((-1.25, -0.5, 0.22, 1.0)):
        j = rnd.uniform(-0.006, 0.006)
        k = 1.0 - 0.18 * abs(o)
        q = rnd.uniform(-0.022, 0.022)
        a, b = rnd.uniform(0.62, 1.05), rnd.uniform(0.62, 1.05)
        out.append(Fold(t.line((s + o * spread * 0.25 + q, front - reach * a), (s + o * spread + j + q * 0.4, front - 38), (s + o * spread - j - q * 0.4, front + 34), (s + o * spread * 0.25 - q, front + reach * b), n=14),
                        w, amp * k * rnd.uniform(0.85, 1.15), sag=0.35, ends=0.42))
    return out


def stack(t, s, count, gap, amp, rnd, sweep_=235):
    """Cloth that has slid down and piled up: slack rings one over another, none of them
    level or all the way round, each running into the next."""
    out = []
    for k in range(count):
        a0 = rnd.uniform(0, 360)
        for half in range(2):
            a = a0 + half * 180 + rnd.uniform(-15, 15)
            z = [rnd.uniform(-0.3, 0.3) * gap for _ in range(4)]
            span = sweep_ * rnd.uniform(0.7, 0.95)
            at = s - k * gap + half * gap * 0.35
            out.append(Fold(t.line(*[(at + z[i] + (i - 1.5) * gap * 0.3 * (1 if half else -1), a + span * i / 3) for i in range(4)], n=14),
                            gap * 0.78, amp * rnd.uniform(0.75, 1.15) * (1.0 - 0.16 * k), sag=0.55, ends=0.3))
    return out


def arm_folds(t, P, side, rnd, amp=1.0, cuff_s=None, slack=2):
    sx = 1 if side == "L" else -1
    elbow = (P["elbow." + side] - P["shoulder." + side]).length + t.lead

    def A(d):                  # 0 outward, 90 front, 180 toward the body, 270 behind
        return d if sx > 0 else 180 - d
    out = crook(t, elbow, 90, 0.0078 * amp, rnd=rnd)
    # Drawn from the armpit round to the point of the elbow, before and behind.
    for keys, a in ((((t.lead + 0.05, A(196)), (t.lead + 0.13, A(140)), (elbow - 0.055, A(62))), 0.0065),
                    (((t.lead + 0.085, A(188)), (t.lead + 0.17, A(118)), (elbow - 0.02, A(40))), 0.005),
                    (((t.lead + 0.05, A(172)), (t.lead + 0.14, A(236)), (elbow - 0.04, A(300))), 0.0065),
                    (((t.lead + 0.10, A(178)), (t.lead + 0.19, A(228)), (elbow, A(282))), 0.0045)):
        out.append(Fold(t.line(*keys, n=12), 0.021, a * amp, sag=0.2, ends=0.45))
    # The sleeve's head, eased into the armhole.
    for d in (-52, -18, 20, 58):
        out.append(Fold(t.line((t.lead + 0.004, A(d)), (t.lead + 0.075, A(d * 1.1 + rnd.uniform(-6, 6)))), 0.014, 0.0032 * amp, ends=0.5))
    end = cuff_s or t.len
    if end - elbow > 0.1:
        for i, (d0, d1) in enumerate(((210, 60), (20, 170), (300, 130))):
            z = elbow + 0.055 + (end - elbow - 0.09) * (i + 0.4) / 3.0
            out.append(Fold(t.line((z - 0.022, A(d0)), (z, A((d0 + d1) / 2)), (z + 0.026, A(d1)), n=12), 0.019, 0.0058 * amp, sag=0.4, ends=0.4))
        if slack:
            out += stack(t, end - 0.012, slack, 0.024, 0.0058 * amp, rnd)
    return out


def leg_folds(t, P, side, rnd, amp=1.0, end=None, piles=3, gap=0.034, pile_amp=0.011):
    sx = 1 if side == "L" else -1
    knee = (P["knee." + side] - P["hip." + side]).length + t.lead

    def A(d):
        return d if sx > 0 else 180 - d
    out = crook(t, knee, 270, 0.0095 * amp, w=0.026, rnd=rnd, spread=0.06)
    # From the crotch across the thigh, from the hip down to the knee, and hanging from
    # the knee's front.
    for keys, w, a in ((((t.lead + 0.03, A(165)), (t.lead + 0.09, A(115)), (t.lead + 0.17, A(60))), 0.024, 0.0070),
                       (((t.lead + 0.075, A(172)), (t.lead + 0.16, A(120)), (t.lead + 0.26, A(75))), 0.024, 0.0055),
                       (((t.lead + 0.05, A(200)), (t.lead + 0.13, A(250)), (t.lead + 0.24, A(300))), 0.026, 0.0065),
                       (((t.lead + 0.10, A(20)), (t.lead + 0.24, A(38)), (knee - 0.05, A(70))), 0.027, 0.0060),
                       (((knee - 0.045, A(50)), (knee - 0.06, A(92)), (knee - 0.035, A(140))), 0.021, 0.0055),
                       (((knee + 0.03, A(66)), (knee + 0.09, A(30)), (knee + 0.15, A(-8))), 0.024, 0.0075),
                       (((knee + 0.035, A(112)), (knee + 0.10, A(150)), (knee + 0.16, A(190))), 0.024, 0.0070)):
        out.append(Fold(t.line(*keys, n=12), w, a * amp, sag=0.25, ends=0.4))
    if end:
        out += stack(t, end, piles, gap, pile_amp * amp, rnd)
    return out


def around(T, keys, n=12):
    """Points on a coat through (degrees, height) keys: 0 the front, 90 its left side, 180
    the back, 270 its right."""
    k = np.array(keys, float)
    t = np.linspace(0, len(keys) - 1, n)
    d, z = np.interp(t, range(len(keys)), k[:, 0]), np.interp(t, range(len(keys)), k[:, 1])
    return [T.around(math.radians(a - 90.0), h)[0] for a, h in zip(d, z)]


def coat_folds(T, rnd, waist=1.08, hem=0.74, amp=1.0, flutes=11, belt=None, chest=1.0):
    """How a coat hangs: pulled from the armpits across chest and back, creased at the
    waist where the body bends, the skirt falling in flutes that open toward the hem; with
    a `belt`, gathered in above and below it."""
    out = []
    for sx in (1, -1):
        def D(d):
            return d if sx > 0 else 360 - d
        for keys, w, a in ((((82, 1.345), (62, 1.29), (40, 1.255)), 0.026, 0.0065 * chest),
                           (((86, 1.30), (66, 1.225), (44, 1.17)), 0.026, 0.0060 * chest),
                           (((104, 1.36), (128, 1.30), (156, 1.27)), 0.030, 0.0085),
                           (((100, 1.31), (126, 1.225), (158, 1.165)), 0.030, 0.0080),
                           (((98, 1.25), (116, 1.16), (142, 1.09)), 0.028, 0.0060),
                           (((150, 1.415), (165, 1.375), (180, 1.365)), 0.022, 0.0035)):
            out.append(Fold(around(T, [(D(d), z) for d, z in keys]), w, a * amp, sag=0.25, ends=0.45))
    if belt is None:
        for i, (d0, d1) in enumerate(((58, 128), (232, 302), (100, 172), (190, 262))):
            z = waist + (0.02 if i % 2 else -0.018)
            out.append(Fold(around(T, [(d0, z + 0.02), ((d0 + d1) / 2, z - 0.008), (d1, z + 0.016)]), 0.024, 0.0068 * amp, sag=0.4, ends=0.45))
        top = waist - 0.05
    else:
        k = 19
        for i in range(k):
            d = 360.0 * (i + rnd.uniform(-0.3, 0.3)) / k
            long_ = rnd.uniform(0.05, 0.1)
            out.append(Fold(around(T, [(d, belt + 0.012), (d + rnd.uniform(-7, 7), belt + long_)], 6), 0.017, 0.0072 * amp * rnd.uniform(0.7, 1.2), sag=0.2, ends=0.5))
        top = belt - 0.012
        flutes = 15
    for i in range(flutes):
        d = 360.0 * (i + 0.5 + rnd.uniform(-0.25, 0.25)) / flutes
        t0 = top - rnd.uniform(0.0, 0.05)
        out.append(Fold(around(T, [(d, t0), (d + rnd.uniform(-5, 5), (t0 + hem) / 2), (d + rnd.uniform(-7, 7), hem - 0.09)], 10), 0.031, 0.0088 * amp * rnd.uniform(0.6, 1.15), ends=0.55))
    return out


# ---- clothes

def coat(T, P, m, lining, z0, z1, w, folds, open_=None, tris=2400, inside=None, thick=0.007, rough=0.0016, seed=2, part="coat", hem=0.026, edge=0.0):
    """The body of a coat, a jacket, a shirt: a sheet hung on the sections of T, folded,
    with a stitched hem and (open_) front edges, an inside and a thickness. Everything
    put on after it lies on it (Torso.wear)."""
    n = 150
    G = T.grid(z0, z1, open_, n=n)
    closed = open_ is None
    G = drape_points(G, folds, rough, seed, closed=closed, flip=True)
    no = -grid_normals(G, closed)
    z = np.linspace(z1, z0, len(G))
    up = 0.0022 * (z < z0 + hem) - 0.0014 * (np.abs(z - z0 - hem - 0.004) < 0.005)
    G = G + no * up[:, None, None]
    if edge:
        d = np.sqrt(((G - G[:, :1]) ** 2).sum(-1))
        d = np.minimum(d, np.sqrt(((G - G[:, -1:]) ** 2).sum(-1)))
        G = G + no * (0.0022 * (d < edge))[..., None]
    ob = grid_object("coat", G[:, ::-1], m, closed=closed)
    T.wear(ob)
    inside = (z0 + 0.2) if inside is None else inside
    return piece(ob, part, w=w, tris=tris, seed=seed, after=lambda o: solid(o, thick, lining, above=inside))


def front_only(ob, deg):
    """Keep the part of a closed body that shows in an open coat: within `deg` of the
    front."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    gone = [f for f in bm.faces if abs(math.degrees(math.atan2(f.calc_center_median().x, -f.calc_center_median().y))) > deg or len(f.verts) > 4]
    bmesh.ops.delete(bm, geom=gone, context='FACES')
    bm.to_mesh(ob.data)
    bm.free()
    return ob


def lapel(T, sx, z0, z1, open_, width, m, w, tris=170, thick=0.006, part="collar", roll=0.011):
    """A coat front turned back on itself: it rolls out of the front edge and lies on the
    chest, `width(z)` across."""
    rows, k = 26, 15
    G = []
    for i in range(rows):
        z = z0 + (z1 - z0) * i / (rows - 1)
        x0, W = open_(z), max(width(z), 0.004)
        row = []
        for j in range(k):
            t = j / (k - 1)
            d = W * t
            # Up out of the edge, over the roll, then down flat; the outer edge just lifts.
            o = 0.003 + roll * (1.0 - math.exp(-(d / 0.006) ** 2)) * (0.45 + 0.55 * math.exp(-(d / 0.030) ** 2)) + 0.004 * t ** 4
            x = x0 - 0.004 * math.exp(-(d / 0.004) ** 2) + d
            p, n = T.front(sx * x, z, 0.0)
            row.append(p + n * o)
        G.append(row)
    G = np.array([[list(p) for p in r] for r in G])
    if sx < 0:
        G = G[:, ::-1]
    ob = grid_object("lapel", G, m)
    return piece(ob, part, w=w, tris=tris, after=lambda o: solid(o, thick))


def collar(m, base, stand, out, fall, open_deg, bone="chest", w=None, thick=0.007, tris=420, lean=0.010, part="collar", n=44, wave=0.0, lining=None):
    """A collar cut as cloth: it stands up from the neck of a coat, rolls over and falls
    outward to its edge. Each is a function of c, 1 at the nape to 0 at its front ends:
    stand (how high), out and fall (how far out and down the edge lies). base(ang) is the
    neck's line. `open_deg` is how far round past the shoulders its ends come."""
    G = []
    for i in range(n):
        f = i / (n - 1)
        ang = math.radians(-open_deg + (180 + 2 * open_deg) * f)
        c = clamp(0.5 + 0.5 * math.sin(ang) + 0.0)
        B = Vector(base(ang))
        e = Vector((math.cos(ang), math.sin(ang), 0))
        h, o, fl = stand(c), out(c), fall(c)
        wob = wave * math.sin(f * 17.0)
        C = B + Z * h + e * lean
        D = C + e * (o + wob) - Z * fl
        pts = [B - Z * 0.012, B.lerp(C, 0.35), B.lerp(C, 0.75), C + Z * 0.002 + e * 0.001, C + Z * 0.0045 + e * 0.006, C + Z * 0.002 + e * 0.0115]
        a = pts[-1]
        for t in (0.2, 0.4, 0.6, 0.8, 1.0):
            pts.append(a.lerp(D, t) + (e * 0.35 + Z).normalized() * (0.0045 * math.sin(math.pi * t) + 0.0015 * t ** 3))
        G.append([list(p) for p in pts])
    # Fine enough between to shade smoothly.
    G = np.array(G)
    k = np.linspace(0, G.shape[1] - 1, 26)
    G = np.stack([np.stack([curve(np.arange(G.shape[1]), G[i, :, a], k) for a in range(3)], 1) for i in range(len(G))])
    ob = grid_object("collar", G, m)
    return piece(ob, part, bone=None if w else bone, w=w, tris=tris, after=lambda q: solid(q, thick, lining))


def trousers(P, m, end, boots_top=None, girth=1.0, tris=2100, amp=1.0, seed=3, knee=1.0, low=1.0, seat=0.94, piles=3, gap=0.034, pile_amp=0.011, hem=False, hidden=None):
    """A pair of trousers in one piece: the seat, and two legs that fold at the knee and
    pile up at the bottom, over the boots (`hem`: an open turned hem) or stuffed into
    their tops. `end` is the height they come down to."""
    g = girth
    rnd = random.Random(seed)
    pel = Torso([(0.80, 0.008, 0.10, 0.085, 0.10, 2.4), (0.86, 0.008, 0.160 * g, 0.110 * g, 0.124 * g, 2.6),
                 (0.94, 0.006, 0.160 * g * seat, 0.112 * g * seat, 0.118 * g * seat, 2.6), (1.03, 0.005, 0.142 * g * seat, 0.104 * g * seat, 0.100 * g * seat, 2.6)])
    bits = [pel.mesh("pelvis", m, n=48, step=0.012)]
    folds = []
    for side, sx in SIDES:
        H, K, A = P["hip." + side], P["knee." + side], P["ankle." + side]

        def shin(z):
            return K.lerp(A, (K.z - z) / (K.z - A.z))
        o = Vector((sx * 0.008, 0, 0)) * g
        sts = [St(H + Vector((0, 0, 0.07)), 0.045 * g, 0.056 * g),
               St(H + o * 0.5, 0.0795 * g, 0.092 * g, 0.102 * g),
               St(H.lerp(K, 0.45) + o * 1.5, 0.088 * g, 0.094 * g, 0.094 * g),
               St(K + o + Vector((0, -0.004, 0.02)), 0.079 * g * knee, 0.084 * g * knee, 0.074 * g * knee),
               St(shin(0.38) + o, 0.077 * g * knee, 0.074 * g * knee, 0.083 * g * knee)]
        if hem:
            sts += [St(shin(end + 0.09) + o, 0.079 * g * low, 0.082 * g * low), St(shin(end) + o, 0.077 * g * low, 0.086 * g * low, 0.080 * g * low)]
        else:
            sts[-1] = St(shin(end + 0.07) + o * 0.6, 0.080 * g * low, 0.079 * g * low, 0.085 * g * low)
            sts += [St(shin(end + 0.025) + o * 0.3, 0.079 * g * low, 0.079 * g * low, 0.084 * g * low),
                    St(shin(end - 0.006), 0.070, 0.070, 0.074), St(shin(end - 0.05), 0.056, 0.056)]
        t = Tube(sts, n=56, step=0.008, lip=(0.007, 0.035) if hem else None)
        t.lead = 0.07
        leg = t.mesh("leg." + side, m, caps=(True, True))
        # The legs never touch below the crotch: joined there, one leg would pull at the
        # other's cloth.
        for v in leg.data.vertices:
            if v.co.z < 0.815:
                v.co.x = sx * max(v.co.x * sx, 0.012)
        bits.append(leg)
        foot = (H.z + 0.07 - end) - (0.046 if hem else 0.028)
        folds += leg_folds(t, P, side, rnd, amp, end=foot, piles=piles, gap=gap, pile_amp=pile_amp)
    ob = fuse("trousers", bits, 0.0062, m)
    # The seat: whiskers from the crotch out over the hips, creases under it.
    for sx in (1, -1):
        for z0, z1, a in ((0.862, 0.90, 0.006), (0.850, 0.868, 0.005)):
            folds.append(Fold([pel.front(sx * 0.02, z0)[0], pel.front(sx * 0.07, (z0 + z1) / 2 + 0.004)[0], pel.front(sx * 0.13, z1)[0]], 0.017, a * amp, ends=0.5))
        folds.append(Fold([pel.back(sx * 0.025, 0.862)[0], pel.back(sx * 0.08, 0.848)[0], pel.back(sx * 0.13, 0.862)[0]], 0.022, 0.007 * amp, sag=0.4, ends=0.5))
    # Smooth away the join's steps, then fold.
    sm = ob.modifiers.new("smooth", 'SMOOTH')
    sm.factor, sm.iterations = 0.5, 5
    ob = bake_modifiers(ob)
    was = coords(ob.data)

    def middle(c):
        # Only by the hem is there an inside: up the leg every face looks out.
        out = np.zeros_like(c)
        for side, sx in SIDES:
            K, A = np.array(P["knee." + side]), np.array(P["ankle." + side])
            t = np.clip((K[2] - c[:, 2]) / (K[2] - A[2]), 0, 1.2)[:, None]
            out = np.where((c[:, :1] * sx > 0), K + (A - K) * t, out)
        return out
    drape(ob, folds, 0.0017, seed, middle if hem else None)
    now = coords(ob.data)
    low_ = was[:, 2] < 0.80
    now[low_, 0] = np.where(was[low_, 0] > 0, np.maximum(now[low_, 0], 0.008), np.minimum(now[low_, 0], -0.008))
    ob.data.vertices.foreach_set("co", now.ravel())
    ob.data.update()

    def w(c):
        out = {}
        for side, sx in SIDES:
            H, K, A = P["hip." + side], P["knee." + side], P["ankle." + side]
            axis = ((K - H).normalized() + (A - K).normalized()).normalized()
            both = 0.0005 + 0.0175 * sstep(0.80, 0.86, c.z)
            share = sstep(-both, both, c.x * sx)
            # All the shin's by the time it reaches the boot, or a bent knee lifts it off.
            b = sstep(-0.062, 0.018, (c - K).dot(axis))
            h = sstep(H.z - 0.06, H.z + 0.05, c.z)
            out["hips"] = out.get("hips", 0.0) + h * share
            out["thigh." + side] = (1.0 - h) * (1.0 - b) * share
            out["shin." + side] = (1.0 - h) * b * share
        return out
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.calc_center_median().z < 0.79 and min(v.co.x for v in f.verts) < 0 < max(v.co.x for v in f.verts)], context='FACES')
    bm.to_mesh(ob.data)
    bm.free()
    if hidden is not None:
        # What the coat always covers isn't there: it can't come through.
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if hidden(f.calc_center_median())], context='FACES')
        bm.to_mesh(ob.data)
        bm.free()
    return [piece(ob, "trousers", w=w, tris=tris)]


def drape(ob, folds, rough=0.0, seed=0, middle=None):
    """Folds on any mesh. `middle(points)` is the line a tube of cloth goes round: its inside
    then moves with its outside instead of through it."""
    me = ob.data
    me.update()
    co = coords(me)
    no = np.empty(len(co) * 3)
    me.vertex_normals.foreach_get("vector", no)
    no = no.reshape(-1, 3)
    if middle is not None:
        no = np.where((((co - middle(co)) * no).sum(1) < 0)[:, None], -no, no)
    out = co + S.fold_shift(co, no, folds)
    if rough:
        off = Vector((seed * 7.3, seed * 3.1, seed * 5.7))
        k = np.array([1.0 - 2.4 * abs(noise.noise(Vector((p[0] * 13, p[1] * 13, p[2] * 10)) + off)) for p in co])
        out += no * (rough * k)[:, None]
    me.vertices.foreach_set("co", out.ravel())
    me.update()
    return ob


def sleeves(P, m, girth=1.0, end=0.96, tris=850, lining=None, seed=7, amp=1.0, wrist=1.0, slack=2, roll=None, m_roll=None, cap=1.0):
    """Sleeves set into the armholes, down to a cuff at `end` along the forearm, open at
    the wrist. `roll` is the height of a sleeve turned back on itself."""
    parts = []
    g = girth
    for side, sx in SIDES:
        rnd = random.Random(seed + (0 if sx > 0 else 5))
        S_, E, W = P["shoulder." + side], P["elbow." + side], P["wrist." + side]
        du, dl = (E - S_).normalized(), (W - E).normalized()
        tip = E.lerp(W, end)
        o = Vector((sx * 0.004, 0, 0))
        ck = 1.0 if roll is None else 1.06
        top = Vector((sx * 0.030, 0, 0))          # the sleeve's head leans in to the shoulder
        sts = [St(S_ + du * 0.004 - top * 1.25, 0.018 * g, 0.032 * g),
               St(S_ + du * 0.008 - top * 0.95, 0.034 * g, 0.049 * g),
               St(S_ + du * 0.020 - top * 0.45, 0.0510 * g, 0.064 * g, 0.066 * g),
               St(S_ + du * 0.042 - top * 0.10, 0.0630 * g, 0.074 * g, 0.076 * g),
               St(S_ + du * 0.09 + o, 0.0665 * g, 0.074 * g, 0.075 * g),
               St(S_.lerp(E, 0.7) + o, 0.0605 * g, 0.064 * g, 0.066 * g),
               St(E + o, 0.0575 * g, 0.060 * g, 0.063 * g),
               St(E.lerp(tip, 0.5) + o * 0.5, 0.0545 * g * ck, 0.057 * g * ck),
               St(tip, 0.049 * g * wrist * ck, 0.051 * g * wrist * ck)]
        t = Tube(sts, n=44, step=0.0065, lip=(0.006, 0.03))
        t.lead = 0.010 * cap
        cuff = t.len - (roll or 0.0)
        ob = t.mesh("sleeve." + side, m, arm_folds(t, P, side, rnd, amp, cuff_s=cuff, slack=slack), 0.0014, seed)
        w0 = w_arm(P, side)

        def w(c, S_=S_, du=du, w0=w0, side=side):
            # The sleeve's head moves a little with the chest it is sewn to.
            k = 0.4 * sstep(0.005, -0.05, (c - S_).dot(du))
            q = {b: x * (1.0 - k) for b, x in w0(c).items()}
            q["chest"] = k
            return q
        parts.append(piece(ob, "coat", w=w, tris=tris, seed=seed))
        if roll:
            r = [St(tip - dl * (roll + 0.004), 0.0535 * g * wrist * ck, 0.0555 * g * wrist * ck), St(tip - dl * roll * 0.86, 0.0600 * g * wrist * ck, 0.0620 * g * wrist * ck),
                 St(tip - dl * roll * 0.4, 0.0590 * g * wrist * ck, 0.0610 * g * wrist * ck), St(tip + dl * 0.004, 0.0585 * g * wrist * ck, 0.0605 * g * wrist * ck),
                 St(tip + dl * 0.008, 0.0565 * g * wrist * ck, 0.0585 * g * wrist * ck)]
            c = Tube(r, n=40, step=0.004, lip=(0.007, 0.03))
            fl = [Fold(c.line((c.len * 0.52, 20), (c.len * 0.44, 110), (c.len * 0.58, 200)), 0.009, 0.0035, ends=0.4), Fold(c.line((c.len * 0.36, 190), (c.len * 0.5, 280), (c.len * 0.4, 380)), 0.009, 0.0035, ends=0.4),
                  Fold(c.line((c.len * 0.1, 300), (c.len * 0.8, 330)), 0.011, 0.003, ends=0.5), Fold(c.line((c.len * 0.1, 95), (c.len * 0.8, 70)), 0.011, 0.003, ends=0.5)]
            parts.append(piece(c.mesh("cuff." + side, m_roll or m, fl, 0.001, seed + 3), "cuffs", w=w0, tris=300))
        else:
            # A plain cuff: a stitched band and a tab.
            r = [St(tip - dl * 0.060, 0.0505 * g * wrist, 0.0525 * g * wrist), St(tip - dl * 0.056, 0.0535 * g * wrist, 0.0555 * g * wrist),
                 St(tip + dl * 0.004, 0.0525 * g * wrist, 0.0545 * g * wrist)]
            c = Tube(r, n=36, step=0.004, lip=(0.006, 0.03))
            parts.append(piece(c.mesh("cuff." + side, m_roll or m, (), 0.0008, seed + 3), "cuffs", w=w0, tris=200))
    return parts


# ---- boots

def boot_shape(P, side, top, shaft=(0.066, 0.068, 0.073), toe_up=0.034):
    """A boot as shapes to fuse: the shaft up the shin and the foot along the ground."""
    K, A = P["knee." + side], P["ankle." + side]

    def shin(z):
        return K.lerp(A, (K.z - z) / (K.z - A.z))
    rx, rf, rb = shaft
    mid = (A.z + top) * 0.5
    sts = [St(A + Vector((0, 0.004, -0.03)), 0.05, 0.058, 0.055),
           St(A + Vector((0, 0.0, 0.05)), 0.051, 0.055, 0.057),
           St(shin(mid), (0.050 + rx) * 0.5, (0.054 + rf) * 0.5, (0.056 + rb) * 0.5 + 0.004),
           St(shin(top - 0.03), rx, rf, rb),
           St(shin(top), rx + 0.001, rf + 0.001, rb + 0.001)]
    sh = sweep("shaft", sts, n=28, dense=8)
    zc = 0.062
    ft = [St((A.x, A.y + 0.088, zc), 0.026, 0.03, 0.03, 3.0),
          St((A.x, A.y + 0.06, zc), 0.043, 0.055, 0.034, 3.0),
          St((A.x, A.y, zc), 0.05, 0.075, 0.034, 3.0),
          St((A.x, A.y - 0.07, zc), 0.053, 0.050, 0.034, 3.0),
          St((A.x, A.y - 0.14, zc), 0.057, toe_up + 0.004, 0.034, 3.0),
          St((A.x, A.y - 0.185, zc), 0.052, toe_up, 0.034, 3.0),
          St((A.x, A.y - 0.214, zc), 0.03, toe_up * 0.6, 0.03, 3.0)]
    foot = sweep("foot", ft, n=28, dense=8, right=X, front=Z)
    return [sh, foot]


def sole_shape(P, side, thick=0.03, heel=0.012, wide=0.004):
    A = P["ankle." + side]
    zc = thick * 0.5 + 0.002
    up = thick * 0.5
    dn, arch = thick * 0.5 + 0.002, thick * 0.5 + 0.002 - heel
    w = wide
    st = [St((A.x, A.y + 0.088, zc + 0.002), 0.024 + w, up - 0.002, dn - 0.006, 3.4),
          St((A.x, A.y + 0.080, zc), 0.036 + w, up, dn, 4.2),
          St((A.x, A.y + 0.056, zc), 0.045 + w, up, dn, 5.0),
          St((A.x, A.y + 0.012, zc), 0.05 + w, up, dn, 5.0),
          St((A.x, A.y - 0.004, zc), 0.049 + w, up, arch, 5.0),
          St((A.x, A.y - 0.050, zc), 0.05 + w, up, arch, 5.0),
          St((A.x, A.y - 0.066, zc), 0.054 + w, up, dn, 5.0),
          St((A.x, A.y - 0.14, zc), 0.059 + w, up, dn, 5.0),
          St((A.x, A.y - 0.182, zc + 0.002), 0.053 + w, up, dn - 0.002, 4.5),
          St((A.x, A.y - 0.206, zc + 0.005), 0.040 + w, up, dn - 0.007, 4.0),
          St((A.x, A.y - 0.218, zc + 0.008), 0.026 + w, up - 0.003, dn - 0.014, 3.4)]
    return sweep("sole", st, n=14, dense=2, right=X, front=Z)


def fatten(ob, P, side, k):
    """Make a boot chunkier: wider and longer about the ankle's line, no taller."""
    A = P["ankle." + side]
    yc = A.y - 0.06
    for v in ob.data.vertices:
        v.co.x = A.x + (v.co.x - A.x) * k
        v.co.y = yc + (v.co.y - yc) * (1.0 + (k - 1.0) * 0.6)
    return ob


def smoothed(ob, times=4):
    sm = ob.modifiers.new("smooth", 'SMOOTH')
    sm.factor, sm.iterations = 0.5, times
    return bake_modifiers(ob)


def ankle_folds(P, side, fat, amp=1.0, rnd=None):
    """Rubber and leather crease over the instep and behind the heel."""
    A = P["ankle." + side]
    out = []
    for z, y, half, a in ((0.142, -0.056, 0.052, 0.0046), (0.182, -0.054, 0.046, 0.0036)):
        z += rnd.uniform(-0.005, 0.005)
        out.append(Fold([Vector((A.x - half * fat, A.y - 0.002, z + 0.026)), Vector((A.x - half * 0.5 * fat, A.y + y * 0.85 * fat - 0.004, z + 0.006)), Vector((A.x + half * 0.4 * fat, A.y + y * 0.9 * fat - 0.005, z - 0.003)),
                         Vector((A.x + half * fat, A.y - 0.002, z + 0.020))], 0.018, a * amp, sag=0.3, ends=0.45))
    out.append(Fold([Vector((A.x - 0.04 * fat, A.y + 0.045, 0.178)), Vector((A.x, A.y + 0.07, 0.166)), Vector((A.x + 0.04 * fat, A.y + 0.045, 0.176))], 0.016, 0.0036 * amp, ends=0.45))
    return out


def boot_rim(P, side, top, shaft, fat, m, tall=0.02, proud=0.005):
    """The band round a boot's top, open to its inside."""
    K, A = P["knee." + side], P["ankle." + side]

    def shin(z):
        return K.lerp(A, (K.z - z) / (K.z - A.z))
    rx, rf, rb = shaft
    # Turned over so the lip that closes it comes out at the top.
    sts = [St(shin(top - tall), rx + 0.001, rf + 0.001, rb + 0.001), St(shin(top - tall + 0.003), rx + proud, rf + proud, rb + proud), St(shin(top + 0.004), rx + proud, rf + proud, rb + proud)]
    t = Tube(sts, n=32, step=0.004, right=X, front=FWD, lip=(0.007, 0.03))
    return fatten(t.mesh("rim", m), P, side, fat)


def wellies(P, m_boot, m_sole, m_rim, top=0.43, tris=390, fat=1.24, shaft=(0.0705, 0.0725, 0.078), seed=4):
    """Tall rubber boots: a banded top standing off the leg, creases over the instep, a
    toe cap, a cleated sole with a heel."""
    parts = []
    rnd = random.Random(seed)
    for side, sx in SIDES:
        A = P["ankle." + side]
        b = smoothed(fatten(fuse("boot." + side, boot_shape(P, side, top, shaft), 0.0055, m_boot), P, side, fat), 3)
        zf = 0.050
        folds = ankle_folds(P, side, fat, 1.0, rnd)
        # The rubber's seams: round the toe, over the foot, a rand above the sole.
        folds.append(Fold([Vector((A.x - 0.075, A.y - 0.115, 0.03)), Vector((A.x, A.y - 0.125, 0.112)), Vector((A.x + 0.075, A.y - 0.115, 0.03))], 0.006, 0.0022, ends=0.1))
        b = drape(b, folds, 0.0008, seed)
        parts.append(piece(b, "boots", w=w_boot(P, side), tris=tris))
        parts.append(piece(boot_rim(P, side, top, shaft, fat, m_rim), "boots", w=w_boot(P, side), tris=120))
        so = fatten(sole_shape(P, side, thick=0.036, heel=0.014, wide=0.005), P, side, fat)
        so.data.materials.append(m_sole)
        parts.append(piece(so, "soles", bone="foot." + side, tris=130))
    return parts


def work_boots(P, m_boot, m_cap, m_sole, m_lace, top=0.215, tris=460, fat=1.28):
    """Ankle work boots: a padded collar, a tongue, a steel toe cap, laces through hooks, a
    heavy welted sole."""
    parts = []
    rnd = random.Random(9)
    shaft = (0.060, 0.064, 0.066)
    for side, sx in SIDES:
        A = P["ankle." + side]
        b = smoothed(fatten(fuse("boot." + side, boot_shape(P, side, top, shaft, toe_up=0.044), 0.0055, m_boot), P, side, fat), 3)
        b = drape(b, ankle_folds(P, side, fat, 0.9, rnd), 0.001, 3)
        parts.append(piece(b, "boots", w=w_boot(P, side), tris=tris))
        parts.append(piece(boot_rim(P, side, top + 0.004, shaft, fat, m_cap, tall=0.034, proud=0.007), "boots", w=w_boot(P, side), tris=150))
        zc = 0.066
        cap_ = sweep("toecap", [St((A.x, A.y - 0.138, zc), 0.062, 0.050, 0.03, 3.0), St((A.x, A.y - 0.142, zc), 0.0635, 0.0515, 0.03, 3.0), St((A.x, A.y - 0.19, zc), 0.0565, 0.048, 0.03, 3.0),
                                St((A.x, A.y - 0.224, zc), 0.032, 0.03, 0.028, 3.0)], n=20, dense=4, right=X, front=Z, mat=m_cap)
        parts.append(piece(fatten(cap_, P, side, fat), "boots", bone="foot." + side, tris=130))
        # The facings either side of the tongue, and the laces crossing between them.
        bvh = BVHTree.FromObject(b if b.name in bpy.data.objects else parts[-3], bpy.context.evaluated_depsgraph_get())

        def on(x, k):
            """On the instep: k from the toe cap (0) up to the collar (1)."""
            o = Vector((A.x + x, A.y - 0.30 + 0.12 * k, 0.24 + 0.05 * k))
            to = Vector((A.x + x * 0.8, A.y - 0.112 + 0.062 * k, 0.09 + 0.105 * k))
            hit, n, _, _ = bvh.ray_cast(o, (to - o).normalized(), 0.5)
            return (hit, n) if hit is not None else (to, Vector((0, -0.7, 0.7)))
        for q in range(4):
            k0, k1 = 0.08 + q / 4.4, 0.08 + (q + 1) / 4.4
            for a, b_ in ((-0.024, 0.024), (0.024, -0.024)):
                pts, ns = [], []
                for u in (0.0, 1.0):
                    p, n = on(a + (b_ - a) * u, k0 + (k1 - k0) * u)
                    pts.append(p + n * (0.0045))
                    ns.append(n)
                bn = "foot." + side if k1 < 0.72 else "shin." + side
                parts.append(piece(band("lace", pts, ns, 0.0065, 0.0035, m_lace), "boots", bone=bn))
        so = fatten(sole_shape(P, side, thick=0.044, heel=0.016, wide=0.008), P, side, fat)
        so.data.materials.append(m_sole)
        parts.append(piece(so, "soles", bone="foot." + side, tris=130))
    return parts


# ---- arms and hands

def forearms(P, m, start=0.4, girth=1.0, hand=1.0):
    """Bare forearms below a rolled sleeve: the muscle high up, the wrist flat."""
    parts = []
    for side, sx in SIDES:
        E, W = P["elbow." + side], P["wrist." + side]
        g = girth
        t = Tube([St(E.lerp(W, start - 0.16), 0.039 * g, 0.042 * g), St(E.lerp(W, start + 0.06), 0.0405 * g, 0.0425 * g),
                  St(E.lerp(W, 0.72), 0.034 * g, 0.034 * g), St(E.lerp(W, 0.93), 0.0262 * hand, 0.0275 * hand), St(E.lerp(W, 0.985), 0.0205 * hand, 0.0225 * hand), St(E.lerp(W, 1.015), 0.011 * hand, 0.013 * hand)], n=28, step=0.008, right=X)
        cords = [Fold(t.line((t.len * 0.35, 80), (t.len * 0.95, 75)), 0.009, 0.0020, ends=0.4), Fold(t.line((t.len * 0.35, 120), (t.len * 0.95, 105)), 0.009, 0.0018, ends=0.4),
                 Fold(t.line((t.len * 0.2, 30 if sx > 0 else 150), (t.len * 0.8, 50 if sx > 0 else 130)), 0.014, 0.0025, ends=0.45)]
        parts.append(piece(t.mesh("forearm." + side, m, cords, 0.0004), "forearms", bone="forearm." + side, tris=190))
    return parts


def hands(P, m, size=1.0, tris=520):
    """A working hand sculpted whole: a palm with its two pads, knuckles, four fingers of
    three joints that close together (the `fingers` bone), and a thumb."""
    parts = []
    for side, sx in SIDES:
        W, K, F, T = P["wrist." + side], P["hand." + side], P["fingers." + side], P["thumb." + side]
        d = (K - W).normalized()
        a = (FWD - d * FWD.dot(d)).normalized()          # along the knuckles, toward the index finger
        n = (d.cross(a) * sx).normalized()                # out of the palm, toward the body
        k = size
        o = n * (-0.014 * k)      # the hand sits a little to the back: what it holds lies in the palm
        v = lambda q: np.array(list(q), float)
        R = np.stack([v(a), v(n), v(d)], 1)
        lengths = (0.080, 0.090, 0.084, 0.066)
        digits = []
        for j in range(4):
            u = 1.5 - j
            L = lengths[j] * k
            base = K + a * (u * 0.0208 * k) + d * (0.004 - 0.0035 * abs(u - 0.4)) * k + o
            p1 = base + d * (L * 0.43) + n * (0.003 * k)
            p2 = p1 + (d * 0.93 + n * 0.36).normalized() * (L * 0.31)
            p3 = p2 + (d * 0.80 + n * 0.60).normalized() * (L * 0.24)
            r = (0.0100, 0.0098, 0.0100, 0.0088)[j] * k
            digits.append(([v(base), v(p1), v(p2), v(p3)], [r, r * 0.95, r * 0.88, r * 0.76]))
        tb = W + d * 0.024 * k + a * 0.024 * k + o * 0.4 + n * 0.004
        tm = tb.lerp(T, 0.52) + a * 0.006 * k
        tpts, trs = [v(tb), v(tm), v(T)], [0.0145 * k, 0.0122 * k, 0.0092 * k]

        def palm(Q):
            q = S.chain(Q, [v(W - d * 0.045 + o * 0.1), v(W - d * 0.012 + o * 0.3), v(W + d * 0.006 + o * 0.6)], [0.0215 * k, 0.0248 * k, 0.0240 * k])
            q = S.smin(q, S.box(Q, v(W.lerp(K, 0.60) + o), (0.037 * k, 0.0125 * k, 0.040 * k), 0.011 * k, R), 0.016)
            q = S.smin(q, S.ell(Q, v(W.lerp(K, 0.42) + a * 0.022 * k + o + n * 0.010 * k), (0.017 * k, 0.012 * k, 0.027 * k), R), 0.010)
            q = S.smin(q, S.ell(Q, v(W.lerp(K, 0.45) - a * 0.022 * k + o + n * 0.007 * k), (0.013 * k, 0.010 * k, 0.029 * k), R), 0.010)
            return q

        def f(Q):
            q = palm(Q)
            fg = None
            for pts, rs in digits:
                one = S.chain(Q, pts, rs, 0.004)
                # Knuckles stand up on the back of the hand and at the middle joint.
                one = S.smin(one, S.ell(Q, pts[0] - v(n) * 0.0045 * k, (0.0085 * k,) * 3), 0.006)
                one = S.smin(one, S.ell(Q, pts[1] - v(n) * 0.0022 * k, (0.0090 * k,) * 3), 0.005)
                fg = one if fg is None else S.smin(fg, one, 0.0022)
            q = S.smin(q, fg, 0.007)
            for pts, rs in digits:
                q = S.crease(Q, q, [v(W + d * 0.02 - n * 0.030 * k), pts[0] - v(n) * 0.017 * k], 0.0045, -0.0016)
            q = S.smin(q, S.chain(Q, tpts, trs, 0.004), 0.009)
            return q
        allp = np.array([v(W - d * 0.05), v(F), v(T)] + [q for pts, _ in digits for q in pts])
        co, quads = S.mesh_field(f, allp.min(0) - 0.03, allp.max(0) + 0.03, 0.0019)
        me = bpy.data.meshes.new("hand")
        me.from_pydata(co.tolist(), [], quads.tolist())
        me.materials.append(m)
        ob = link(bpy.data.objects.new("hand." + side, me))

        def paint(Q, digits=digits, tpts=tpts, n=n):
            c = np.ones((len(Q), 3))
            for pts, rs in digits + [(tpts, trs)]:
                # The nail, paler, on the back of the tip; red knuckles.
                tip = pts[-1] - v(n) * rs[-1] * 0.85 if len(pts) == 4 else pts[-1] + v(a) * rs[-1] * 0.8
                e = np.exp(-(S.length(Q - tip) / (0.0065 * k)) ** 4)[:, None]
                c = c * (1 - e) + e * np.array([1.12, 1.12, 1.14])
                for q in pts[:-1]:
                    e = 0.55 * np.exp(-(S.length(Q - q + v(n) * 0.008) / 0.009) ** 2)[:, None]
                    c = c * (1 - e) + e * np.array([1.0, 0.78, 0.73])
            return c

        def w(c, digits=digits, tpts=tpts, trs=trs, side=side, K=K, d=d, W=W):
            Q = np.array([list(c)])
            df = min(float(S.chain(Q, pts, rs)[0]) for pts, rs in digits)
            dt = float(S.chain(Q, tpts, trs)[0])
            along = (c - K).dot(d)
            fi = sstep(-0.006, 0.014, along) if df < dt else 0.0
            th = sstep(0.004, -0.006, dt - max(df, float(palm(Q)[0]) + 0.004)) * sstep(0.02, 0.034, (c - W).dot(d) + (c - W).dot(a) * 0.5)
            fi *= 1.0 - th
            # The wrist is the forearm's, easing over to the hand: a bent hand folds it, and
            # its end stays in the cuff.
            wr = sstep(0.013, -0.020, (c - W).dot(d)) * (1.0 - th)
            return {"hand." + side: 1.0 - fi - th - wr, "forearm." + side: wr, "fingers." + side: fi, "thumb." + side: th}
        parts.append(piece(ob, "skin", w=w, tris=tris, paint=paint))
    return parts


# ---------------------------------------------------------------- heads

HEAD_AT = Vector((0, -0.021, 1.643))


class Head:
    """One keeper's head: the sculpted form (keeper_heads.py) set on the neck, with its
    eyes and brows, and the places hair and hats are fitted to."""

    def __init__(self, who, scale=1.0):
        self.look = KH.LOOKS[who]
        self.k = scale
        self.o = np.array(list(HEAD_AT))
        self.field = KH.head_field(self.look)

    def out(self, q):
        """From head space to the keeper's."""
        return np.asarray(q, float) * self.k + self.o

    def skull(self, Q):
        return KH.skull(Q, self.look)

    def object(self, name, co, faces, m, part="hair"):
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.out(co).tolist(), [], [tuple(int(i) for i in f) for f in faces])
        if m is not None:
            me.materials.append(m)
        me.update()
        return link(bpy.data.objects.new(name, me))

    def parts(self, M, P, tris=2100, stubble=0.0, rosy=1.0, low=-0.19):
        L = self.look
        co, quads = S.mesh_field(self.field, (-0.1, -0.125, low), (0.1, 0.13, 0.125), 0.00135)
        ob = self.object("head", co, quads, M["skin"])
        box_uv(ob)
        # Keep the triangles for the face; the crown and the neck can spare them.
        vg = ob.vertex_groups.new(name="_spare")
        q = co.copy()
        q[:, 0] = np.abs(q[:, 0])
        near = np.exp(-(((q[:, 1] + 0.075) / 0.045) ** 2 + ((q[:, 2] + 0.022) / 0.055) ** 2 + (q[:, 0] / 0.055) ** 2) ** 2)
        near = np.maximum(near, 0.8 * np.exp(-(((q - np.array([0.078, 0.016, -0.015])) / 0.034) ** 2).sum(1) ** 2))
        lev = np.round((1.0 - 0.94 * near) * 12) / 12
        for x in np.unique(lev):
            vg.add(np.nonzero(lev == x)[0].tolist(), float(x), 'REPLACE')
        paint = lambda pts: KH.skin_paint(L, (pts - self.o) / self.k, stubble, rosy)
        hz = HEAD_AT.z

        def w(c):
            k = sstep(hz - 0.150, hz - 0.075, c.z - 0.55 * min(0.0, c.y - 0.0) - 0.25 * max(0.0, c.y))
            low_ = sstep(hz - 0.15, hz - 0.20, c.z)
            return {"head": k, "neck": (1.0 - k) * (1.0 - low_), "chest": (1.0 - k) * low_}
        for g in [vg]:
            pass
        hd = piece(ob, "skin", tris=tris, paint=paint, save="_spare")
        hd.vertex_groups.clear()
        weigh(hd, w)
        out = [hd]
        for side, sx in SIDES:
            out += self.eye(side, sx, M)
        return out

    def eye(self, side, sx, M):
        """An eyeball: pupil, iris, a dark ring round it, the white; and the wet light on
        it, on the same side of both eyes."""
        L = self.look
        E = np.array([sx * KH.EYE[0] * L["wide"], KH.EYE[1] + L["deep"], KH.EYE[2]])
        r = KH.BALL
        rings = [(0.0, "pupil"), (10.5, "pupil"), (10.5, "iris"), (25.0, "iris"), (25.0, "limbus"), (29.5, "limbus"), (29.5, "eye_white"), (48.0, "eye_white"), (75.0, "eye_white")]
        n = 18
        # Looking level, a hair down.
        g = np.array([sx * 0.015, -1.0, -0.03])
        g /= np.linalg.norm(g)
        s_ = np.cross(g, [0, 0, 1.0])
        s_ /= np.linalg.norm(s_)
        t_ = np.cross(s_, g)
        out = []
        for i in range(len(rings) - 1):
            (a0, m0), (a1, m1) = rings[i], rings[i + 1]
            if a0 == a1:
                continue
            v = []
            for a in (a0, a1):
                b = math.radians(a)
                rr = r * (1.0 + 0.035 * math.exp(-(a / 24.0) ** 4))
                for j in range(n):
                    c = TAU * j / n
                    # Wider than tall, to fill the lids to their corners.
                    v.append(E + rr * (g * math.cos(b) + (s_ * math.cos(c) * (1.0 + 0.17 * sstep(29.0, 62.0, a)) + t_ * math.sin(c)) * math.sin(b)))
            f = [(j, (j + 1) % n, n + (j + 1) % n, n + j) for j in range(n)]
            if a0 == 0.0:
                v = [v[0]] + v[n:]
                f = [(0, 1 + j, 1 + (j + 1) % n) for j in range(n)]
            ob = self.object("eye", np.array(v), f, M[m1])
            bm = bmesh.new()
            bm.from_mesh(ob.data)
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
            if bm.faces[0].normal.y > 0 and i < 4:
                bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
            bm.to_mesh(ob.data)
            bm.free()
            # Under the upper lid the eye is in shadow.
            sh = lambda pts, z=E[2]: 1.0 - np.clip(((pts[:, 2] - self.o[2]) / self.k - z - 0.0008) / 0.005, 0, 1)[:, None] * np.array([0.5, 0.48, 0.45])
            out.append(piece(ob, "eyes", bone="head", paint=sh, crease=math.radians(80)))
        c = E + r * 1.04 * (g * 0.93 + s_ * 0.17 * (1 if s_[0] > 0 else -1) + t_ * 0.26)
        nn = (c - E) / np.linalg.norm(c - E)
        a_ = np.cross(nn, [0, 0, 1.0])
        a_ /= np.linalg.norm(a_)
        b_ = np.cross(a_, nn)
        v = [c + nn * 0.0004 + 0.0017 * (a_ * math.cos(TAU * j / 6) + b_ * math.sin(TAU * j / 6)) for j in range(6)]
        ob = self.object("glint", np.array(v), [tuple(range(6))], M["glint"])
        if ob.data.polygons[0].normal.y > 0:
            ob.data.flip_normals()
        out.append(piece(ob, "eyes", bone="head"))
        mark("eye." + side, Vector(self.out(E + g * r * 1.04)))
        return out

    def brows(self, m, thick=1.0, lift=0.0, tilt=0.0, long_=1.0, tris=130):
        """Eyebrows of short overlapping hairs, a clump at a time, swept outward."""
        L = self.look
        v, f = [], []
        for sx in (1, -1):
            for i in range(5):
                t = i / 4.0
                x = (0.0105 + 0.0350 * t * long_) * L["wide"]
                z = float(np.interp(t, [0.0, 0.35, 0.68, 1.0], [0.0094, 0.0130, 0.0162, 0.0140])) + lift + tilt * (t - 0.35)
                w_ = (0.0080 - 0.0030 * abs(t - 0.3)) * thick
                flow = lambda p, u, t=t: (sx * (0.9 + 0.1 * t), 0.35 * t, 0.45 - 0.95 * t)
                pts, nrm = S.comb(self.field, (sx * x, -0.085 + 0.022 * t, z), flow, 2, 0.0075, lambda u: 0.0004)
                a, b = S.lock_mesh(pts, nrm, lambda u: w_ * (1.0 - 0.55 * u), lambda u: 0.0030 * (thick ** 0.5) * (1.0 - 0.5 * u))
                f += [tuple(q + len(v) for q in face) for face in b]
                v += a.tolist()
        ob = self.object("brows", np.array(v), f, m)
        return [piece(ob, "brows", bone="head", crease=math.radians(38))]

    def locks(self, name, starts, flow, m, part, w=None, form=None, crease=math.radians(35)):
        """Many locks as one piece. Each start is (point, length, width, thick, lift,
        lift at the tip, how much of it lies on the form, kink)."""
        v, f, uv = [], [], []
        form = form or self.field
        for i, (p, long_, wide, thick, l0, l1, free, seg_) in enumerate(starts):
            pts, nrm = S.comb(form, p, flow, seg_, long_ / seg_, lambda t: l0 + (l1 - l0) * t, free)
            a, b = S.lock_mesh(pts, nrm, lambda t: 1.18 * wide * (0.35 + 0.75 * math.sin(math.pi * min(1.0, t * 0.72 + 0.14))) * (1.0 - 0.85 * t ** 3.0),
                               lambda t: thick * (0.12 + 0.88 * sstep(0.0, 0.35, t)) * (1.0 - 0.7 * t ** 2.5), ridge=0.22 if i % 2 else -0.18)
            base = len(v)
            n = len(pts)
            for face in b:
                f.append(tuple(q + base for q in face))
                rows = [q // 4 for q in face]
                cols = [q % 4 for q in face]
                uv += [(c * wide / 3.0 + i * 0.37, r * long_ / (n - 1)) for r, c in zip(rows, cols)]
            v += a.tolist()
        ob = self.object(name, np.array(v), f, m)
        lay = ob.data.uv_layers.new(name="cloth")
        lay.data.foreach_set("uv", np.array(uv, float).ravel())
        rnd = random.Random(3)
        shade = np.repeat([rnd.uniform(0.86, 1.12) for _ in starts], [4 * (q[7] + 1) for q in starts])
        root = np.concatenate([np.repeat(np.linspace(0.84, 1.12, q[7] + 1), 4) for q in starts])
        return piece(ob, part, bone=None if w else "head", w=w, paint=lambda pts: np.repeat((shade * root)[:, None], 3, 1), crease=crease)

    def pelt(self, name, m, part, thick, hides, tris, h=0.0024, box_=((-0.1, -0.125, -0.13), (0.1, 0.14, 0.14)), form=None, tone=0.72):
        """A close layer of hair on the head, `thick` metres deep (or thick(Q)), where hides(Q) (outside
        the hair, positive) is below zero: what the locks grow out of."""
        form = form or self.field

        def f(Q):
            # Thinning out to its edge, as hair does, not a slab.
            edge = hides(Q)
            return S.smax(form(Q) - (thick(Q) if callable(thick) else thick) * (0.12 + 0.88 * sstep_(0.0, 0.020, -edge)), edge, 0.004)
        co, quads = S.mesh_field(f, box_[0], box_[1], h)
        ob = self.object(name, co, quads, m)
        return piece(ob, part, bone="head", tris=tris, paint=lambda p: np.full((len(p), 3), tone))


def hairline(front, ear, nape, back=0.0):
    """Outside a head of hair (positive below the hairline): `front` over the forehead,
    `ear` above the ears, `nape` at the back of the neck, as heights in head space."""
    def f(Q):
        c = -Q[:, 1] + 0.012
        a = np.arctan2(np.abs(Q[:, 0]), c)            # 0 the face, pi the back
        line = np.interp(a, [0.0, 0.55, 0.95, 1.25, 1.75, 2.2, 2.7, math.pi], [front, front - 0.002, front - 0.018, ear + 0.012, ear, (ear + nape) * 0.5, nape, nape])
        return (line - Q[:, 2]) * 0.8
    return f


def common_mats(skin=(0.78, 0.56, 0.44), brows=(0.3, 0.2, 0.14), iris=(0.2, 0.24, 0.24)):
    return {
        "skin": mat("skin", skin, relief='skin'),
        "eye_white": mat("eye_white", (0.80, 0.76, 0.71)),
        "iris": mat("iris", iris),
        "limbus": mat("limbus", tuple(q * 0.35 for q in iris)),
        "pupil": mat("pupil", (0.02, 0.02, 0.025)),
        "glint": mat("glint", (1.0, 1.0, 1.0)),
        "brows": mat("brows", brows, relief='hair'),
        "sole": mat("sole", (0.09, 0.085, 0.08)),
        "brass": mat("brass", (0.62, 0.46, 0.19), relief='leather'),
        "steel": mat("steel", (0.44, 0.46, 0.48), relief='leather'),
        "button": mat("button", (0.10, 0.09, 0.09)),
    }


def button(T, x, z, m, r=0.013, out=0.0, back=False):
    """A button with a rim and a sunk middle."""
    p, n = (T.back if back else T.front)(x, z, out)
    ref = X if abs(n.x) < 0.9 else Y
    r_ = (ref - n * ref.dot(n)).normalized()
    f_ = n.cross(r_)
    G = []
    for h, k in ((-0.002, 1.0), (0.004, 0.95), (0.0045, 0.70), (0.003, 0.55)):
        G.append([list(p + n * h + (r_ * math.cos(TAU * j / 8) + f_ * math.sin(TAU * j / 8)) * r * k) for j in range(8)])
    ob = grid_object("button", np.array(G), m, closed=True, caps=(False, True))
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(ob.data)
    bm.free()
    return ob


def torso_bone(P, z):
    return "hips" if z < P["spine"].z - 0.02 else ("spine" if z < P["chest"].z else "chest")


def coat_rows(P, low, neck=0.072, slim=1.0, k=1.0):
    """A coat's sections: `low` are the rows from the hem to the chest; above that they
    slope in from the shoulder joints, where the sleeves are set, to the neck. `slim` is for what goes under a coat."""
    sx = P["shoulder.L"].x
    rows = [(z, y, rx, rf, rb, sq) for z, y, rx, rf, rb, sq in low]
    rows += [(1.385, 0.008, (sx + 0.006) * slim, 0.118 * k, 0.124 * k, 2.7), (1.425, 0.012, (sx + 0.006) * slim, 0.102 * k, 0.114 * k, 2.7),
             (1.451, 0.014, sx * 0.86 * slim, 0.084 * k, 0.098 * k, 2.5), (1.474, 0.015, 0.108 * slim, 0.074 * slim ** 0.5, 0.084, 2.2), (1.492, 0.014, neck, neck - 0.003, neck + 0.004, 2.1)]
    return Torso(rows)


def mirror(outline, sx):
    pts = [(sx * x, z) for x, z in outline]
    if sx < 0:
        pts.reverse()
    return pts


def pocket(T, P, x0, x1, z0, z1, m, m_flap=None, flap=0.036, wt=None, part="trim", both=(1, -1), puff=0.006):
    """A patch pocket, a little full, with a flap buttoned down over it."""
    parts = []
    for sx in both:
        parts.append(piece(T.patch("pocket", mirror([(x0, z0), (x1, z0), (x1, z1), (x0, z1)], sx), m, out=0.001, thick=0.005, puff=puff), part, w=wt, tris=110))
        parts.append(piece(T.patch("flap", mirror([(x0 - 0.005, z1 - flap + 0.008), ((x0 + x1) / 2, z1 - flap - 0.004), (x1 + 0.005, z1 - flap + 0.008), (x1 + 0.005, z1 + 0.008), (x0 - 0.005, z1 + 0.008)], sx),
                                   m_flap or m, out=0.006 + puff * 0.6, thick=0.005), part, w=wt, tris=90))
    return parts


# ---- hats, hair, beards (all in head space)

def beanie(hd, m, m_brim, front=0.042, back=0.004, slouch=0.026, tris=700, brim_tris=440, ribs=54):
    """A knitted watch cap: ribbed, slumped back off the crown, its edge turned up in a
    thick roll."""
    n = 324
    ang = np.arange(n) / n * TAU                 # 0 her left, a quarter turn the back
    c0 = np.array([0.0, 0.018, 0.012])
    fr = 0.5 - 0.5 * np.sin(ang)                 # 1 the front, 0 the back
    zr = back + (front - back) * fr ** 0.8 - 0.004 * np.cos(ang) ** 2

    def shell(z_or_dir, off):
        """Points `off` outside the skull along rays from c0."""
        d = z_or_dir / np.sqrt((z_or_dir ** 2).sum(-1))[:, None]
        r = np.full(len(d), 0.17)
        for _ in range(40):
            r = r - (hd.skull(c0 + d * r[:, None]) - off) * 0.9
        return c0 + d * r[:, None]
    rim = np.stack([np.cos(ang) * 0.08, np.sin(ang) * 0.10, zr - c0[2]], 1)
    crown = np.array([0.0, 0.22, 1.0])
    rib = (0.5 + 0.5 * np.cos(ang * ribs)) ** 0.7
    rows = []
    k = 44
    for i in range(k):
        t = i / (k - 1)
        a = t * 0.995
        d = rim / np.sqrt((rim ** 2).sum(1))[:, None] * (1 - a) + crown / np.linalg.norm(crown) * a * 1.0
        off = 0.0085 + slouch * np.sin(math.pi * min(1.0, t * 0.95)) ** 2 * (0.30 + 0.70 * (1 - fr)) + 0.019 * t ** 1.4
        p = shell(d, off)
        nn = d / np.sqrt((d ** 2).sum(1))[:, None]
        rows.append(p + nn * (0.0020 * rib * (1 - 0.75 * t))[:, None])
    G = np.array(rows)
    line = lambda *keys: [G[int(clamp(t) * (k - 1)), int(deg / 360.0 * n) % n] for t, deg in keys]
    folds = [Fold(line((0.25, 20), (0.42, 60), (0.40, 110)), 0.020, 0.0060, sag=0.4), Fold(line((0.40, 95), (0.30, 140), (0.22, 175)), 0.018, 0.0055, sag=0.4),
             Fold(line((0.62, 40), (0.58, 100), (0.66, 150)), 0.018, 0.0050, sag=0.3), Fold(line((0.30, 200), (0.55, 230), (0.80, 260)), 0.017, 0.0040),
             Fold(line((0.30, 330), (0.55, 310), (0.82, 285)), 0.017, 0.0042), Fold(line((0.12, 250), (0.22, 275), (0.14, 300)), 0.013, 0.0030)]
    # The gathers at the crown.
    folds += [Fold(line((0.74, d), (0.99, d + 8)), 0.007, -0.0028, ends=0.2) for d in (10, 70, 130, 190, 250, 310)]
    G = drape_points(G, folds, 0.0, 1, closed=True)
    u, v = np.linspace(0, 0.62, n + 1), np.linspace(0, 0.19, k)
    cap = grid_object("cap", hd.out(G), m, closed=True, u=u, v=v, caps=(False, True))
    # The turned-up edge.
    rows = []
    prof = [(0.036, 0.007), (0.042, 0.0105), (0.044, 0.0145), (0.0405, 0.0180), (0.033, 0.0196), (0.024, 0.0200), (0.014, 0.0198), (0.004, 0.0190), (-0.004, 0.0170), (-0.007, 0.0130), (-0.004, 0.0080), (0.004, 0.0035)]
    prof = [curve(np.arange(len(prof)), [q[a] for q in prof], np.linspace(0, len(prof) - 1, 30)) for a in (0, 1)]
    wob = 0.0016 * np.sin(ang * 3 + 1.0) + 0.0012 * np.sin(ang * 5)
    for up, off in zip(*prof):
        d = np.stack([np.cos(ang) * 0.08, np.sin(ang) * 0.10, zr + up + wob * 0.8 - c0[2]], 1)
        d2 = d / np.sqrt((d ** 2).sum(1))[:, None]
        p = shell(d, np.full(n, 0.0))
        flat = d2 * np.array([1, 1, 0.25])
        flat /= np.sqrt((flat ** 2).sum(1))[:, None]
        rows.append(p + flat * (off + (0.0022 * rib + wob) * sstep(0.004, 0.016, off))[:, None])
    B = grid_object("brim", hd.out(np.array(rows)), m_brim, closed=True, u=u, v=np.linspace(0, 0.08, 30))
    out = []
    for ob, q in ((cap, tris), (B, brim_tris)):
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        bm.to_mesh(ob.data)
        bm.free()
        # An open form has no inside to go by: outward is away from the head.
        c = Vector(hd.out(c0))
        if sum((f.center - c).dot(f.normal) * f.area for f in ob.data.polygons) < 0:
            ob.data.flip_normals()
        out.append(piece(ob, "hat", bone="head", tris=q))
    return out


def beard_edge(high=0.0):
    """Outside a beard (positive): the bare cheeks, the mouth, behind the jaw."""
    def f(Q):
        ax = np.abs(Q[:, 0])
        line = np.interp(ax, [0.0, 0.018, 0.030, 0.042, 0.052, 0.061, 0.066], [-0.0545, -0.0555, -0.058, -0.052, -0.036, -0.016, 0.004]) + high
        d = (Q[:, 2] - line) * 0.75
        d = np.maximum(d, Q[:, 1] - 0.004 + 0.3 * (Q[:, 2] + 0.05))
        # Along the jaw's underside, rising to the ear.
        d = np.maximum(d, (-0.074 + 0.75 * np.minimum(Q[:, 1], 0.0) - Q[:, 2]) * 0.8)
        d = np.maximum(d, -0.124 - Q[:, 2])
        mouth = S.ell(np.stack([Q[:, 0], np.zeros(len(Q)), Q[:, 2]], 1), (0, 0, -0.0725), (0.0185, 0.01, 0.0052))
        return np.maximum(d, -mouth)
    return f


def beard(hd, m, full=1.0, long_=1.0, seed=3, tris=420, spread=1.0):
    """A full beard of overlapping locks: a close layer along the jaw, and rows of locks
    laid over each other like slates, from under the chin up to the sideburns, with a
    moustache parted under the nose."""
    rnd = random.Random(seed)
    parts = [hd.pelt("beard", m, "beard", lambda Q: full * np.interp(Q[:, 2], [-0.09, -0.05, -0.02, 0.005], [0.0070, 0.0060, 0.0035, 0.0020]), beard_edge(), tris)]
    starts = []

    def lay(x, y, z, L, wide, thick, l0, l1, free, k=4):
        starts.append(((x, y, z), L * long_ * rnd.uniform(0.88, 1.14), wide * rnd.uniform(0.9, 1.12), thick * full, l0 * full, l1 * full, free, k))
    rows = [(-0.099, (0.0, 0.015, 0.030, 0.043), 0.046, 0.0025, 0.0050, 0.45),
            (-0.088, (0.008, 0.023, 0.037, 0.050), 0.050, 0.0040, 0.0075, 0.55),
            (-0.072, (0.031, 0.043, 0.053), 0.046, 0.0045, 0.0090, 0.75),
            (-0.052, (0.041, 0.051, 0.058), 0.040, 0.0040, 0.0090, 0.9),
            (-0.030, (0.054, 0.061), 0.034, 0.0030, 0.0080, 1.0)]
    for z, xs, L, l0, l1, free in rows:
        for x in xs:
            for sx in ((1, -1) if x > 0 else (1,)):
                y = -0.085 + 1.05 * max(0.0, x - 0.012) ** 1.0
                if z < -0.095:
                    y += 0.012
                lay(sx * (x + rnd.uniform(-0.002, 0.002)), y, z + rnd.uniform(-0.003, 0.003), L, 0.0185, 0.0062, l0, l1, free)
    for sx in (1, -1):
        for x, y, z, L in ((0.066, -0.020, -0.008, 0.030), (0.066, -0.006, -0.010, 0.030), (0.064, -0.012, -0.030, 0.036), (0.063, -0.004, -0.044, 0.034), (0.060, -0.016, -0.055, 0.038), (0.058, -0.030, -0.066, 0.040), (0.050, -0.022, -0.080, 0.036)):
            lay(sx * x, y, z, L, 0.0175, 0.0050, 0.0022, 0.0055, 1.0, 3)
        lay(sx * 0.0055, -0.088, -0.0825, 0.036, 0.0135, 0.0055, 0.0045, 0.0110, 0.5)
        # The moustache, over the lip and down past the corners of the mouth.
        lay(sx * 0.0235, -0.080, -0.0555, 0.026, 0.0115, 0.0055, 0.0030, 0.0060, 1.0, 4)
        lay(sx * 0.0130, -0.086, -0.0545, 0.030, 0.0125, 0.0062, 0.0030, 0.0060, 1.0, 4)
        lay(sx * 0.0035, -0.090, -0.0540, 0.028, 0.0125, 0.0068, 0.0025, 0.0055, 1.0, 4)

    def flow(p, t):
        x, y, z = p
        if z > -0.0675 and abs(x) < 0.034 and y < -0.06:      # the moustache
            sx = 1.0 if x >= 0 else -1.0
            return (sx * (0.95 - 0.5 * t), 0.2, -0.35 - 0.95 * t)
        return (-x * 6.0 * (0.4 + t) * spread, -0.10 - 0.28 * t if z < -0.09 else (-0.15 if y < -0.03 else -0.45), -1.0)
    parts.append(hd.locks("beard_locks", starts, flow, m, "beard"))
    return parts


# ---------------------------------------------------------------- the four keepers

def neckline(rx, rf, rb, z, dip, y=0.014):
    """A coat's neck seen from above, lower in front by `dip`."""
    def f(ang):
        sa, ca = math.sin(ang), math.cos(ang)
        return Vector((ca * rx, y + sa * (rb if sa > 0 else rf), z - dip * (0.5 - 0.5 * sa) ** 1.5))
    return f


def build_callum():
    """Callum MacLeod, lamp keeper: a navy double-breasted peacoat hanging open, with a
    big collar and lapels, over a cream cable-knit jumper; dark trousers bunched into tall
    wellingtons, a navy knit cap, a full grey beard, the brass keys at his hip."""
    begin(0.80)
    name, s = "callum_keeper", 0.977
    P = joints(wide=1.08, hips=1.03)
    M = common_mats(skin=(0.72, 0.52, 0.42), brows=(0.36, 0.35, 0.34), iris=(0.24, 0.31, 0.34))
    navy = mat("navy", (0.150, 0.163, 0.228), relief='cloth')
    navy_in = mat("navy_lining", (0.085, 0.09, 0.125), relief='cloth')
    cream = mat("cream", (0.75, 0.70, 0.57), 'cable', (0.50, 0.45, 0.34), size=0.034)
    cream_r = mat("cream_rib", (0.75, 0.70, 0.57), 'rib', (0.60, 0.55, 0.43), size=0.0095)
    grey = mat("grey", (0.55, 0.54, 0.52), relief='hair')
    cap_m = mat("cap", (0.145, 0.160, 0.225), 'rib', (0.085, 0.094, 0.14), size=0.0115)
    parts = []
    rnd = random.Random(21)
    parts += trousers(P, mat("trousers", (0.20, 0.185, 0.19), relief='cloth'), end=0.435, girth=1.10, low=1.12, seed=3, hidden=lambda c: c.z > (0.99 if abs(c.x) < 0.10 and c.y < 0 else 0.85), tris=1900)
    parts += wellies(P, mat("wellies", (0.158, 0.168, 0.145), relief='leather'), M["sole"], mat("welly_rim", (0.33, 0.30, 0.22)), top=0.43)
    # The jumper under the coat: its front, ribbed at the hem, and the collar rolled over.
    jp = coat_rows(P, [(0.955, 0.006, 0.158, 0.118, 0.12, 2.5), (0.975, 0.006, 0.168, 0.125, 0.12, 2.5), (1.02, 0.006, 0.172, 0.130, 0.12, 2.5), (1.10, 0.006, 0.166, 0.127, 0.11, 2.5),
                       (1.29, 0.0, 0.166, 0.126, 0.11, 2.5)], k=0.90, slim=0.84)
    wj = w_torso(P)
    jf = [Fold(around(jp, keys), 0.022, a, sag=0.3, ends=0.45) for keys, a in (
        ([(-34, 1.07), (0, 1.045), (30, 1.075)], 0.006), ([(-22, 1.13), (12, 1.10), (38, 1.125)], 0.005), ([(-36, 1.34), (-12, 1.25), (-8, 1.17)], 0.0045), ([(36, 1.34), (14, 1.26), (10, 1.18)], 0.0045))]
    G = jp.grid(0.955, 1.47, None, n=150)
    G = drape_points(G, jf, 0.0015, 4, closed=True, flip=True)
    parts.append(piece(front_only(grid_object("jumper", G[:, ::-1], cream, closed=True), 66), "trim", w=wj, tris=460))
    hem = [jp.grid(0.950, 0.99, None, n=150, step=0.004)]
    hem = hem[0] + (-grid_normals(hem[0], True)) * 0.0045
    parts.append(piece(front_only(grid_object("jumper_hem", hem[:, ::-1], cream_r, closed=True), 66), "trim", w=wj, tris=160))
    roll = Tube([St((0, 0.012, 1.440), 0.080, 0.080, 0.084), St((0, 0.008, 1.462), 0.0725, 0.0740, 0.078), St((0, 0.004, 1.482), 0.0730, 0.0760, 0.077), St((0, 0.0, 1.512), 0.0710, 0.0745, 0.0745),
                 St((0, -0.002, 1.526), 0.0665, 0.0700, 0.070)], n=96, step=0.005, lip=(0.009, 0.02))
    parts.append(piece(roll.mesh("rollneck", cream_r, [Fold(roll.line((0.05, 60), (0.043, 100), (0.052, 140)), 0.011, 0.004), Fold(roll.line((0.028, 20), (0.034, 70)), 0.011, 0.0035)], 0.001), "trim", bone="neck", tris=330))
    # The coat.
    T = coat_rows(P, [(0.735, 0.006, 0.234, 0.164, 0.164, 2.9), (0.86, 0.006, 0.216, 0.152, 0.152, 2.7), (0.98, 0.006, 0.194, 0.139, 0.134, 2.5),
                      (1.10, 0.006, 0.184, 0.137, 0.122, 2.5), (1.29, 0.0, 0.190, 0.141, 0.126, 2.6)])
    open_ = lambda z: float(np.interp(z, [0.70, 0.95, 1.18, 1.36, 1.44, 1.50], [0.118, 0.094, 0.080, 0.070, 0.072, 0.066]))
    wt = w_torso(P, tails=0.2, skirt=skirt_bones(T, P, 0.735))
    parts.append(coat(T, P, navy, navy_in, 0.735, 1.478, wt, coat_folds(T, rnd, 1.10, 0.735, 1.45), open_=open_, tris=1900, inside=0.95, edge=0.014))
    parts += sleeves(P, navy, girth=1.10, end=0.97, tris=720, seed=7)
    for sx in (1, -1):
        width = lambda z: float(np.interp(z, [1.10, 1.17, 1.30, 1.392, 1.425, 1.448], [0.008, 0.034, 0.080, 0.110, 0.060, 0.034]))
        parts.append(lapel(T, sx, 1.105, 1.448, open_, width, navy, wt))
        # A slanted pocket, welted.
        parts.append(piece(T.patch("welt", mirror([(0.135, 0.935), (0.193, 0.905), (0.200, 0.934), (0.142, 0.964)], sx), navy, out=0.002, thick=0.006), "hem", w=wt, tris=70))
        for z in (1.135, 1.02, 0.905):
            parts.append(piece(button(T, sx * (open_(z) + 0.040), z, M["brass"], r=0.0140, out=0.002), "buttons", w=wt))
    parts.append(collar(navy, neckline(0.084, 0.083, 0.086, 1.462, 0.018), lambda c: 0.022 + 0.030 * c, lambda c: 0.050 + 0.004 * c, lambda c: 0.052 + 0.020 * c, 38, tris=330, lean=0.008, wave=0.0015))
    # The brass keys on their ring, at the right hip.
    kp, kn = T.on(math.radians(212), 0.905, 0.017)
    side = kn.cross(Z).normalized()
    ring = [kp + (side * math.cos(t) + Z * math.sin(t)) * 0.024 for t in [TAU * i / 12 for i in range(12)]]
    parts.append(piece(band("keyring", ring, [kn] * 12, 0.0055, 0.004, M["brass"], closed=True), "kit", bone="hips"))
    for k, lean in ((0, -0.22), (1, 0.2)):
        top = kp - Z * 0.022 + side * (0.004 * (k * 2 - 1)) + kn * 0.004 * k
        d = (-Z + side * lean).normalized()
        bow = [top - d * 0.004 + (side * math.cos(t) + d * math.sin(t)) * 0.011 for t in [TAU * i / 8 for i in range(8)]]
        parts.append(piece(band("bow", bow, [kn] * 8, 0.0055, 0.0035, M["brass"], closed=True), "kit", bone="hips"))
        parts.append(piece(prism("key", top + d * 0.006, top + d * 0.085, 0.0052, 0.0045, 6, M["brass"]), "kit", bone="hips"))
        for q in (0.064, 0.078):
            parts.append(piece(block("bit", top + d * q + side * 0.010, (0.016, 0.005, 0.009), M["brass"]), "kit", bone="hips"))
    parts += hands(P, M["skin"], 1.10)
    hd = Head("callum", 1.0)
    parts += hd.parts(M, P)
    parts += hd.brows(M["brows"], thick=1.5, lift=-0.0005, tilt=0.003)
    hides = hairline(0.075, 0.004, -0.060)
    parts.append(hd.pelt("hair", grey, "hair", 0.006, lambda Q: np.maximum(hides(Q), Q[:, 2] - 0.05), 330))
    st = []
    for sx in (1, -1):
        for y, z, L in ((-0.022, 0.012, 0.034), (-0.004, 0.020, 0.034), (0.050, -0.002, 0.042), (0.066, -0.010, 0.046), (0.084, -0.016, 0.046), (0.097, -0.022, 0.044)):
            st.append(((sx * (0.07 if y < 0.05 else 0.078 - 0.7 * (y - 0.045)), y, z), L, 0.019, 0.005, 0.004, 0.007, 0.85, 3))
    parts.append(hd.locks("hair_locks", st, lambda p, t: (0, 0.35 if p[1] > 0.02 else -0.05, -1.0), grey, "hair"))
    parts += beard(hd, grey, full=1.0, long_=1.08)
    parts += beanie(hd, cap_m, cap_m)
    finish(name, P, s, parts)


def build_hamish():
    """Hamish Fraser, engineer: the biggest of them, in an olive wax jacket open at the
    throat, chest pockets, sleeves rolled, a brown belt over it with a hammer in its loop,
    baggy khaki trousers over brown steel-toe boots, red-brown hair swept back and a full
    red beard."""
    begin(0.60)
    name, s = "hamish_keeper", 0.995
    P = joints(wide=1.16, hips=1.06)
    M = common_mats(skin=(0.77, 0.54, 0.43), brows=(0.36, 0.17, 0.09), iris=(0.20, 0.25, 0.22))
    olive = mat("olive", (0.268, 0.277, 0.192), relief='wax')
    olive_d = mat("olive_dark", (0.222, 0.231, 0.160), relief='wax')
    liner = mat("liner", (0.12, 0.13, 0.17), relief='cloth')
    khaki = mat("khaki", (0.43, 0.345, 0.225), relief='cloth')
    leather = mat("leather", (0.30, 0.185, 0.11), relief='leather')
    red = mat("red_hair", (0.46, 0.215, 0.105), relief='hair')
    beard_m = mat("red_beard", (0.47, 0.22, 0.11), relief='hair')
    parts = []
    rnd = random.Random(33)
    parts += trousers(P, khaki, end=0.135, girth=1.20, knee=1.10, low=1.10, seat=0.86, seed=6, hem=True, piles=4, gap=0.040, pile_amp=0.0108, amp=1.15, hidden=lambda c: c.z > 0.925, tris=2000)
    parts += work_boots(P, mat("boot_brown", (0.26, 0.165, 0.105), relief='leather'), mat("boot_cap", (0.33, 0.215, 0.135), relief='leather'), M["sole"], mat("lace", (0.42, 0.33, 0.22)))
    # The shirt and the dark liner at the open throat.
    T0 = coat_rows(P, [(1.20, 0.0, 0.16, 0.128, 0.11, 2.5), (1.29, 0.0, 0.17, 0.133, 0.11, 2.5)], neck=0.074, k=1.0)
    G = T0.grid(1.22, 1.472, None, n=120)
    parts.append(piece(front_only(grid_object("shirt", G[:, ::-1], mat("shirt", (0.42, 0.43, 0.45), relief='cloth'), closed=True), 48), "trim", bone="chest", tris=180))
    T = coat_rows(P, [(0.835, 0.008, 0.240, 0.164, 0.170, 2.7), (0.93, 0.008, 0.222, 0.154, 0.156, 2.6), (1.015, 0.006, 0.190, 0.140, 0.134, 2.5), (1.035, 0.006, 0.192, 0.141, 0.134, 2.5),
                      (1.085, 0.006, 0.206, 0.152, 0.140, 2.5), (1.18, 0.004, 0.204, 0.152, 0.136, 2.5), (1.30, 0.0, 0.208, 0.154, 0.140, 2.6)], neck=0.078, k=1.09)
    open_ = lambda z: float(np.interp(z, [0.8, 1.30, 1.42, 1.50], [0.0, 0.0, 0.050, 0.070]))
    wt = w_torso(P, tails=0.1, skirt=skirt_bones(T, P, 0.835, ("hem.L", "hem.R", "hem.B")))
    bz = 1.022
    parts.append(coat(T, P, olive, liner, 0.835, 1.478, wt, coat_folds(T, rnd, 1.10, 0.835, 1.45, belt=bz), open_=open_, tris=1900, inside=0.95, seed=4, edge=0.012))
    parts += sleeves(P, olive, girth=1.19, end=0.40, tris=600, seed=9, roll=0.066, m_roll=olive_d, amp=1.15, slack=1)
    parts += forearms(P, M["skin"], start=0.40, girth=1.22, hand=1.18)
    parts.append(piece(T.patch("placket", [(-0.019, 0.84), (0.019, 0.84), (0.019, 1.315), (-0.019, 1.315)], olive_d, out=0.000, thick=0.006), "trim", w=wt, tris=150))
    # The collar, worn open: the fronts fall back over the chest.
    for sx in (1, -1):
        width = lambda z: float(np.interp(z, [1.295, 1.33, 1.40, 1.435, 1.452], [0.006, 0.030, 0.070, 0.072, 0.045]))
        parts.append(lapel(T, sx, 1.295, 1.452, open_, width, liner, wt, tris=170, thick=0.006, roll=0.009))
    parts.append(collar(olive_d, neckline(0.090, 0.088, 0.092, 1.464, 0.022), lambda c: 0.030 + 0.034 * c, lambda c: 0.048 + 0.004 * c, lambda c: 0.050 + 0.004 * c, 42, tris=340, lean=0.018, wave=0.003, lining=liner))
    parts += pocket(T, P, 0.062, 0.150, 1.185, 1.300, olive, olive_d, wt=wt, part="trim")
    parts += pocket(T, P, 0.075, 0.175, 0.858, 0.955, olive, olive_d, wt=wt, part="hem", puff=0.004)
    for z in (1.285, 1.19, 1.10, 0.94):
        parts.append(piece(button(T, 0.0, z, M["button"], r=0.0095, out=0.006), "buttons", w=wt))
    for sx in (1, -1):
        parts.append(piece(button(T, sx * 0.106, 1.272, M["button"], r=0.008, out=0.013), "buttons", w=wt))
    # The belt over the jacket: a buckle, two pouches, the hammer in its loop.
    parts.append(piece(T.belt("belt", bz, 0.048, 0.007, leather, out=0.003), "belt", bone="hips"))
    bp, bn = T.front(0.0, bz, 0.012)
    for dx, dz, w_, h_ in ((-0.028, 0, 0.008, 0.062), (0.028, 0, 0.008, 0.062), (0, 0.027, 0.056, 0.008), (0, -0.027, 0.056, 0.008), (0.004, 0, 0.042, 0.006)):
        parts.append(piece(block("buckle", bp + Vector((dx, 0, dz)), (w_, 0.009, h_), M["steel"], bevel=0.0015), "buckle", bone="hips"))
    parts.append(piece(T.strap("belt_end", [(math.radians(-90 - 3 - 4 * i), bz - 0.001 * i) for i in range(8)], 0.040, 0.005, leather, out=0.011), "belt", bone="hips"))
    for ang, size in ((236, (0.080, 0.042, 0.100)), (304, (0.060, 0.034, 0.072))):
        pp, pn = T.on(math.radians(ang), bz - 0.036, 0.024)
        yaw = math.atan2(pn.y, pn.x) + math.pi / 2
        rot = Matrix.Rotation(yaw, 3, 'Z')
        parts.append(piece(block("pouch", pp, size, leather, rot=rot, taper=0.92, bevel=0.008), "kit", bone="hips"))
        parts.append(piece(block("pouch_flap", pp + pn * 0.003 + Z * size[2] * 0.24, (size[0] * 1.06, size[1] * 1.06, size[2] * 0.52), leather, rot=rot, taper=0.96, bevel=0.007), "kit", bone="hips"))
        parts.append(piece(block("pouch_stud", pp + pn * (size[1] * 0.56 + 0.002) - Z * size[2] * 0.02, (0.010, 0.006, 0.010), M["brass"], rot=rot, bevel=0.002), "kit", bone="hips"))
    hp_, hn = T.on(math.radians(-28), bz - 0.01, 0.022)
    yaw = math.atan2(hn.y, hn.x) + math.pi / 2
    rot = Matrix.Rotation(yaw, 3, 'Z')
    parts.append(piece(block("loop", hp_, (0.044, 0.034, 0.050), leather, rot=rot, bevel=0.005), "kit", bone="hips"))
    wood = mat("wood", (0.47, 0.31, 0.17), relief='wood')
    top = hp_ + hn * 0.012 + Z * 0.05
    # The hammer hangs in its loop and swings from it.
    hb = sway("hammer", top - Z * 0.03, top - Z * 0.27 + hn * 0.012, "hips")
    hx = hn.cross(Z).normalized()
    shaft_ = sweep("handle", [St(top, 0.012, 0.015), St(top - Z * 0.12 + hn * 0.003, 0.0115, 0.0145), St(top - Z * 0.20 + hn * 0.008, 0.0135, 0.0175), St(top - Z * 0.27 + hn * 0.012, 0.0145, 0.019)], n=10, dense=3, right=hn, front=hx, mat=wood)
    wh = hung(hb, 0.30)
    parts.append(piece(shaft_, "kit", w=wh, tris=110))
    hc = top + Z * 0.018
    parts.append(piece(block("hammerhead", hc, (0.052, 0.034, 0.040), M["steel"], rot=rot, bevel=0.005), "kit", w=wh))
    parts.append(piece(prism("poll", hc + hx * 0.022, hc + hx * 0.062, 0.017, 0.020, 8, M["steel"]), "kit", w=wh))
    parts.append(piece(block("peen", hc - hx * 0.044, (0.050, 0.030, 0.022), M["steel"], rot=rot, bevel=0.006), "kit", w=wh))
    parts += hands(P, M["skin"], 1.18)
    hd = Head("hamish", 1.02)
    parts += hd.parts(M, P)
    parts += hd.brows(M["brows"], thick=1.5, tilt=0.002)
    parts.append(hd.pelt("hair", red, "hair", lambda Q: np.interp(Q[:, 2], [0.0, 0.066, 0.080, 0.105], [0.006, 0.004, 0.010, 0.015]) + 0.004 * np.exp(-((Q[:, 1] + 0.05) / 0.03) ** 2) * sstep_(0.07, 0.095, Q[:, 2]), hairline(0.064, 0.008, -0.066), 420, tone=0.70))
    st = []
    rnd = random.Random(8)

    def lk(x, y, z, L, wide, thick, l0, l1, free, k=5):
        st.append(((x, y, z), L * rnd.uniform(0.9, 1.1), wide, thick, l0, l1, free, k))
    # Swept back: a quiff standing over the forehead, the crown behind it, the sides
    # combed back over the ears, and the back down to the collar.
    for i, x in enumerate((-0.050, -0.030, -0.010, 0.010, 0.030, 0.050)):
        j = 0.005 if i % 2 else -0.004
        lk(x, -0.086 + 7.0 * x * x, 0.063 - 1.6 * x * x, 0.092, 0.032 - 3.0 * x * x, 0.013, 0.005, 0.034 - 10.0 * x * x, 1.0, 5)
        lk(x * 0.92 + 1.6 * j, -0.074 + 6.0 * x * x, 0.076, 0.085, 0.030 - 2.0 * x * x, 0.012, 0.010, 0.032 - 8.0 * x * x, 1.0, 4)
        lk(x * 0.95 + j, -0.040 + 5 * x * x, 0.098, 0.085, 0.034, 0.011, 0.016, 0.025 - 2.0 * x * x, 1.0, 4)
        lk(x * 1.1 - j, 0.000, 0.112, 0.085, 0.036, 0.010, 0.013, 0.020, 1.0)
        lk(x * 1.2 + j, 0.050, 0.105, 0.085, 0.036, 0.010, 0.012, 0.017, 1.0)
        lk(x * 1.2 - j, 0.092, 0.070, 0.085, 0.034, 0.010, 0.010, 0.014, 1.0)
        lk(x * 1.15 + j, 0.112, 0.020, 0.085, 0.032, 0.010, 0.005, 0.018, 0.75)
    for sx in (1, -1):
        for y, z, L in ((-0.052, 0.050, 0.070), (-0.042, 0.032, 0.062), (-0.015, 0.055, 0.075), (-0.012, 0.030, 0.062), (0.018, 0.045, 0.072), (0.026, 0.018, 0.064), (0.048, 0.038, 0.075), (0.052, 0.004, 0.066), (0.070, 0.020, 0.070), (0.072, -0.016, 0.060)):
            lk(sx * 0.075, y, z, L, 0.030, 0.008, 0.004, 0.011, 0.9, 4)
        lk(sx * 0.068, -0.024, 0.010, 0.032, 0.018, 0.005, 0.003, 0.006, 1.0, 3)

    def flow(p, t):
        x, y, z = p
        back = sstep(0.02, 0.10, y)
        if y < -0.020 and z < 0.014 and abs(x) > 0.05:
            return (0, -0.1, -1.0)
        return (x * 3.0, 1.0, -0.10 - 0.25 * sstep(0.045, 0.07, abs(x)) - 1.6 * back)
    parts.append(hd.locks("hair_locks", st, flow, red, "hair"))
    parts += beard(hd, beard_m, full=1.35, long_=1.22, seed=6, spread=0.8)
    finish(name, P, s, parts)


def build_mairi():
    """Mairi Campbell, gardener and runner: a dark green jumper with its sleeves pushed
    up over a red tartan shirt (its collar, cuffs and tails showing), a canvas satchel on
    a strap across her, dark trousers in green wellingtons, her auburn hair in a long
    braid over her right shoulder."""
    begin(0.76)
    name, s = "mairi_keeper", 0.935
    P = joints(wide=0.92, hips=1.0)
    M = common_mats(skin=(0.80, 0.59, 0.48), brows=(0.33, 0.15, 0.085), iris=(0.22, 0.34, 0.26))
    green = mat("jumper_green", (0.165, 0.235, 0.185), 'check', (0.115, 0.165, 0.14), size=0.052, relief='cloth')
    rib_g = mat("jumper_rib", (0.165, 0.235, 0.185), 'rib', (0.085, 0.145, 0.115), size=0.0085)
    tartan = mat("tartan", (0.43, 0.155, 0.13), 'check', (0.17, 0.115, 0.125), size=0.040, relief='cloth')
    auburn = mat("auburn", (0.42, 0.175, 0.095), relief='hair')
    canvas = mat("canvas", (0.47, 0.375, 0.225), relief='cloth')
    canvas_d = mat("canvas_dark", (0.39, 0.305, 0.18), relief='cloth')
    leather = mat("leather", (0.27, 0.17, 0.10), relief='leather')
    parts = []
    rnd = random.Random(44)
    parts += trousers(P, mat("trousers", (0.262, 0.240, 0.185), relief='cloth'), end=0.425, girth=1.03, low=1.10, knee=0.98, seat=0.88, seed=8, hidden=lambda c: c.z > 0.862, tris=1850)
    parts += wellies(P, mat("wellies", (0.205, 0.225, 0.155), relief='leather'), M["sole"], mat("welly_rim", (0.34, 0.36, 0.23)), top=0.42, fat=1.14, shaft=(0.067, 0.069, 0.074))
    # The shirt's tails, hanging out below the jumper in points.
    U = Torso([(0.780, 0.010, 0.216, 0.146, 0.160, 2.6), (0.865, 0.008, 0.191, 0.128, 0.141, 2.5), (0.90, 0.008, 0.176, 0.116, 0.128, 2.5), (0.94, 0.006, 0.160, 0.106, 0.118, 2.5)])
    wt = w_torso(P, tails=0.12)
    G = U.grid(0.782, 0.94, None, n=150, step=0.0065)
    a = np.arctan2(G[0, :, 1], G[0, :, 0])
    drop = 0.034 * np.abs(np.sin(a * 1.0)) ** 1.6 + 0.006 * np.sin(a * 7 + 1)
    v = np.linspace(0, 1, len(G))[:, None]
    G[:, :, 2] += (v * (0.034 - drop))
    fl = [Fold(around(U, [(d, 0.925), (d + 4, 0.86), (d + 1, 0.72)]), 0.024, 0.0078, ends=0.5) for d in range(12, 360, 30)]
    G = drape_points(G, fl, 0.0014, 3, closed=True, flip=True)
    parts.append(piece(grid_object("tails", G[:, ::-1], tartan, closed=True), "hem", w=wt, tris=420, after=lambda o: solid(o, 0.004)))
    T = coat_rows(P, [(0.880, 0.008, 0.192, 0.130, 0.142, 2.5), (0.915, 0.007, 0.187, 0.127, 0.138, 2.5), (0.93, 0.007, 0.190, 0.132, 0.141, 2.5), (0.99, 0.006, 0.167, 0.119, 0.124, 2.4),
                      (1.08, 0.006, 0.143, 0.106, 0.104, 2.4), (1.20, 0.002, 0.151, 0.124, 0.108, 2.4), (1.285, -0.002, 0.158, 0.137, 0.110, 2.45), (1.34, 0.002, 0.163, 0.130, 0.112, 2.5)], neck=0.066, k=0.96)
    # Close to the figure: soft rolls at the waist, drawn from under the arms.
    folds = coat_folds(T, rnd, 1.075, 0.70, 1.05, flutes=0, chest=0.8)
    for keys, a_ in (([(-60, 1.02), (0, 0.992), (55, 1.018)], 0.0070), ([(40, 1.055), (95, 1.03), (150, 1.055)], 0.0070), ([(210, 1.05), (265, 1.03), (320, 1.055)], 0.0070),
                     ([(-40, 0.965), (20, 0.952), (70, 0.970)], 0.0062), ([(110, 0.985), (180, 0.962), (250, 0.985)], 0.0070), ([(130, 1.10), (180, 1.085), (230, 1.10)], 0.006)):
        folds.append(Fold(around(T, keys), 0.020, a_, sag=0.5, ends=0.4))
    # Mended, buttoned at the throat, its neck low enough for the shirt's collar.
    parts.append(coat(T, P, green, None, 0.915, 1.482, wt, folds, open_=lambda z: float(np.interp(z, [1.385, 1.46, 1.5], [0.0, 0.040, 0.05])), tris=1700, inside=0.99, thick=0.006, seed=5, hem=0.0))
    H = T.grid(0.878, 0.925, None, n=150, step=0.004)
    H = H - grid_normals(H, True) * 0.002
    parts.append(piece(grid_object("welt", H[:, ::-1], rib_g, closed=True), "trim", w=wt, tris=320, after=lambda o: solid(o, 0.006)))
    parts += sleeves(P, green, girth=0.93, end=0.40, tris=700, seed=11, roll=0.050, m_roll=green, slack=1, amp=0.95)
    for side, sx in SIDES:
        # The shirt's cuff, turned out below the jumper's.
        E, W = P["elbow." + side], P["wrist." + side]
        dl = (W - E).normalized()
        tip = E.lerp(W, 0.40)
        c = Tube([St(tip - dl * 0.012, 0.046, 0.048), St(tip + dl * 0.004, 0.0505, 0.0525), St(tip + dl * 0.034, 0.0515, 0.0535), St(tip + dl * 0.040, 0.050, 0.052)], n=36, step=0.004, lip=(0.004, 0.03))
        parts.append(piece(c.mesh("shirt_cuff", tartan, [Fold(c.line((0.004, 20), (c.len, 40)), 0.010, 0.003, ends=0.2), Fold(c.line((0.004, 200), (c.len, 180)), 0.010, 0.003, ends=0.2)], 0.001, 3), "cuffs", bone="forearm." + side, tris=190))
    parts += forearms(P, M["skin"], start=0.45, girth=0.96, hand=0.96)
    parts.append(collar(tartan, neckline(0.076, 0.073, 0.078, 1.472, 0.026), lambda c: 0.022 + 0.013 * c, lambda c: 0.041 + 0.004 * (1 - c), lambda c: 0.019 + 0.016 * (1 - c), 62, tris=420, lean=0.004, thick=0.005))
    parts.append(piece(T.patch("placket", [(-0.014, 1.30), (0.014, 1.30), (0.016, 1.39), (-0.016, 1.39)], green, out=0.0, thick=0.004), "trim", w=wt, tris=50))
    for z in (1.365, 1.325):
        parts.append(piece(button(T, 0.0, z, M["button"], r=0.0075, out=0.003), "buttons", w=wt))
    # The satchel at her right hip, its strap over the left shoulder.
    n = 44
    strap = []
    for i in range(n):
        t = TAU * i / n
        z = 1.2 + 0.262 * math.cos(t)
        x = 0.012 + 0.165 * math.cos(t)
        ang = math.atan2(math.sin(t), math.cos(t))
        zz = min(z, 1.452 - 0.2 * abs(x - 0.11) if x > 0.05 else 9.9)
        p, nr = T.on(ang, min(zz, 1.45), 0.005)
        if zz > 1.4:
            p.z = max(p.z, zz + 0.006)
            nr = (nr + Z * 1.2).normalized()
        strap.append([p, nr])
    # The strap is stiffer than the cloth under it.
    for _ in range(2):
        strap = [[(strap[i - 1][0] + strap[i][0] * 2 + strap[(i + 1) % n][0]) / 4 + strap[i][1] * 0.0006, strap[i][1]] for i in range(n)]
    parts.append(piece(band("strap", [p for p, _ in strap], [q for _, q in strap], 0.036, 0.006, canvas_d, closed=True), "kit", w=wt))
    bp, bn = T.on(math.radians(205), 0.91, 0.040)
    yaw = math.atan2(bn.y, bn.x) + math.pi / 2
    rot = Matrix.Rotation(yaw, 3, 'Z')
    v_ = lambda q: np.array(list(q), float)
    Rm = np.array(rot)
    # The satchel hangs from its strap and swings at the hip.
    sb = sway("satchel", bp + Z * 0.1, bp - Z * 0.09, "hips")
    wb = hung(sb, 0.12, thigh_R=0.42)

    def sack(half, c, r, sag):
        def f(Q):
            q = (Q - v_(c)) @ Rm
            # Slumped: fuller low down, the top edge dipping.
            full = 1.0 + sag * np.clip(-q[:, 2] / half[2], -1, 1)
            q = np.stack([q[:, 0] / (1 + 0.06 * (full - 1) / max(sag, 1e-6)), q[:, 1] / full, q[:, 2] + 0.010 * (q[:, 0] / half[0]) ** 2 - 0.004], 1)
            return S.box(q, (0, 0, 0), half, r) * 0.9
        return f
    for half, c, r, sag, m_, q_ in (((0.104, 0.034, 0.092), bp, 0.022, 0.30, canvas, 420), ((0.108, 0.036, 0.056), bp + bn * 0.004 + Z * 0.043, 0.020, 0.16, canvas_d, 300)):
        co, qu = S.mesh_field(sack(half, c, r, sag), v_(c) - 0.16, v_(c) + 0.16, 0.0045)
        me = bpy.data.meshes.new("satchel")
        me.from_pydata(co.tolist(), [], qu.tolist())
        me.materials.append(m_)
        ob = link(bpy.data.objects.new("satchel", me))
        side_ = bn.cross(Z).normalized()
        fd = [Fold([c + side_ * a0 + Z * z0 + bn * 0.045, c + side_ * a1 + Z * z1 + bn * 0.05], 0.018, a_, ends=0.4) for a0, z0, a1, z1, a_ in
              ((-0.09, -0.02, 0.01, -0.055, 0.006), (0.095, 0.0, 0.03, -0.06, 0.006), (-0.09, 0.03, -0.03, -0.02, 0.005), (0.09, 0.035, 0.02, 0.01, 0.004))]
        parts.append(piece(drape(ob, fd, 0.001, 5), "kit", w=wb, tris=q_))
    for dx in (-0.045, 0.045):
        sd = bn.cross(Z).normalized()
        c = bp + sd * dx + bn * 0.046 - Z * 0.012
        parts.append(piece(block("satchel_strap", c, (0.020, 0.008, 0.070), leather, rot=rot, bevel=0.002), "kit", w=wb))
        parts.append(piece(block("satchel_clasp", c + bn * 0.005 - Z * 0.010, (0.026, 0.006, 0.018), M["brass"], rot=rot, bevel=0.002), "kit", w=wb))
    parts += hands(P, M["skin"], 0.96, tris=560)
    hd = Head("mairi", 0.97)
    parts += hd.parts(M, P, rosy=0.8, low=-0.262)
    parts += hd.brows(M["brows"], thick=0.72, lift=0.0035, tilt=0.004)
    parts.append(hd.pelt("hair", auburn, "hair", lambda Q: np.interp(Q[:, 2], [-0.03, 0.02, 0.08], [0.007, 0.013, 0.018]) - 0.006 * np.exp(-((Q[:, 0] - 0.012) / 0.006) ** 2) * (Q[:, 1] < 0.05), hairline(0.064, -0.012, -0.062), 480, tone=0.70))
    root = np.array([-0.040, 0.078, -0.052])          # where the braid begins, behind her right ear
    st, rnd = [], random.Random(12)

    def lk(x, y, z, L, wide, thick, l0, l1, free=1.0, k=5):
        st.append(((x, y, z), L * rnd.uniform(0.92, 1.08), wide, thick, l0, l1, free, k))
    part_x = 0.012
    # Combed from a parting: down across the temples, back over the ears to the braid.
    for y, z in ((-0.072, 0.080), (-0.050, 0.099), (-0.018, 0.114), (0.012, 0.117), (0.042, 0.112)):
        for sx in (1, -1):
            lk(part_x + sx * 0.005, y, z, 0.120 + (0.02 if sx > 0 else 0.0), 0.036, 0.012, 0.012, 0.0205)
            lk(part_x + sx * 0.026, y + 0.012, z - 0.002, 0.110, 0.034, 0.010, 0.013, 0.0200)
    for sx in (1, -1):
        for y, z, L in ((-0.046, 0.050, 0.09), (-0.030, 0.034, 0.08), (-0.006, 0.046, 0.09), (0.006, 0.020, 0.08), (0.030, 0.050, 0.09), (0.036, 0.016, 0.08), (0.060, 0.050, 0.09), (0.066, 0.008, 0.07), (0.090, 0.036, 0.09), (0.084, -0.010, 0.06)):
            lk(sx * 0.074, y, z, L, 0.034, 0.009, 0.008, 0.0160)
        # The front, swept off the brow to the temple; and a loose lock before each ear.
        for x, z, L in ((0.004, 0.0665, 0.088), (0.022, 0.0655, 0.066)):
            lk(part_x + sx * x, -0.082 + 0.3 * x, z, L, 0.024, 0.010, 0.011, 0.0165, 1.0, 6)
        lk(sx * 0.063, -0.050, 0.046, 0.100 if sx > 0 else 0.085, 0.015, 0.006, 0.013, 0.010, 0.62, 6)

    def flow(p, t):
        p = np.asarray(p)
        if p[1] < -0.052 and p[2] > 0.05 and abs(p[0]) < 0.056:
            return (1.0 if p[0] > part_x else -1.0, 0.35, -0.12 - 0.5 * t)
        if abs(p[0]) > 0.045 and p[1] < -0.030 and p[2] < 0.052:
            return (0.12 * np.sign(p[0]), 0.10 - 0.25 * t, -1.0)
        d = root - p
        d = d / np.linalg.norm(d)
        sx = 1.0 if p[0] > part_x else -1.0
        side_ = np.array([sx * 1.0, 0.25, -0.35])
        k = sstep(0.040, 0.105, p[2])
        q = d * np.array([0.5 if p[1] < 0.05 else 1.0, 1.0, 0.8]) + np.array([0, 0.25, 0])
        return q * (1 - k) + side_ * k
    parts.append(hd.locks("hair_locks", st, flow, auburn, "hair"))
    # The braid: three strands over and under, from the nape over the right shoulder and
    # down the front.
    a0 = Vector(hd.out(root))
    path = [a0 + Vector((0.004, -0.012, 0.010)), a0 + Vector((-0.022, 0.0, -0.035)), Vector((-0.093, 0.032, 1.520)), Vector((-0.106, -0.045, 1.487)),
            Vector((-0.100, -0.112, 1.42)), Vector((-0.094, -0.150, 1.33)), Vector((-0.090, -0.158, 1.25)), Vector((-0.088, -0.150, 1.165))]
    # Clear of the jumper it lies on.
    path[4:] = [p + Vector((-0.004, -0.013, 0.0)) for p in path[4:]]
    pk = np.array([list(p) for p in path])
    L_ = np.concatenate([[0], np.cumsum(np.sqrt((np.diff(pk, axis=0) ** 2).sum(1)))])
    m_ = 74
    ss = np.linspace(0, L_[-1], m_)
    C = np.stack([curve(L_, pk[:, i], ss) for i in range(3)], 1)
    for _ in range(4):
        C[1:-1] = (C[:-2] + 2 * C[1:-1] + C[2:]) / 4
    Tn = np.gradient(C, axis=0)
    Tn /= np.sqrt((Tn ** 2).sum(1))[:, None]
    ref = np.stack([np.zeros(m_), np.interp(ss, [0, 0.12, 0.22], [0.9, 0.1, -1.0]), np.interp(ss, [0, 0.1, 0.2, 0.26], [0.1, 1.0, 0.6, 0.1])], 1)
    ref[:, 0] = np.interp(ss, [0, 0.1, 0.2], [-0.8, -0.4, -0.15])
    Nn = ref - Tn * (ref * Tn).sum(1)[:, None]
    Nn /= np.sqrt((Nn ** 2).sum(1))[:, None]
    Bn = np.cross(Tn, Nn)
    per = 0.082
    G_all, bits = [], []
    for q in range(3):
        ph = TAU * (ss / per + q / 3.0)
        fat = np.interp(ss, [0, 0.03, L_[-1] * 0.6, L_[-1]], [0.7, 1.0, 0.92, 0.66])
        c = C + Bn * (0.0155 * fat * np.sin(ph))[:, None] + Nn * (0.0085 * fat * np.sin(2 * ph) + 0.004)[:, None]
        T3 = np.gradient(c, axis=0)
        T3 /= np.sqrt((T3 ** 2).sum(1))[:, None]
        n3 = Nn - T3 * (Nn * T3).sum(1)[:, None]
        n3 /= np.sqrt((n3 ** 2).sum(1))[:, None]
        b3 = np.cross(T3, n3)
        k = 12
        rows = [c[i] + np.stack([(b3[i] * math.cos(TAU * j / k) * 0.0148 + n3[i] * math.sin(TAU * j / k) * 0.0098) * fat[i] for j in range(k)]) for i in range(m_)]
        ob = grid_object("strand", np.array(rows), auburn, closed=True, caps=(True, True))
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        bm.to_mesh(ob.data)
        bm.free()
        bits.append(ob)
    # It leaves the head, lies over the shoulder, and from there down swings as a chain.
    end = Vector(C[-1])
    b1 = sway("braid.1", path[3], path[5], "chest")
    b2 = sway("braid.2", path[5], path[6], b1)
    b3_ = sway("braid.3", path[6], path[7] + Vector((0, 0, -0.012)), b2)

    def w_braid(co):
        k = sstep(1.49, 1.565, co.z)
        t1, t2, t3 = sstep(1.47, 1.39, co.z), sstep(1.36, 1.3, co.z), sstep(1.28, 1.22, co.z)
        # It lies on the jumper, goes with it, and only shifts there (see hung()).
        m = 0.20
        w = {n: v * (1.0 - k) * (1.0 - t1 * m) for n, v in on_jumper(co).items() if n in ("chest", "spine", "hips")}
        w["chest"] = w.get("chest", 0.0) + (1.0 - k) * (1.0 - t1 * m) - sum(w.values())
        w.update({"head": k, b1: m * t1 * (1.0 - t2), b2: m * t2 * (1.0 - t3), b3_: m * t3})
        return w
    on_jumper = w_torso(P)
    for ob in bits:
        parts.append(piece(ob, "braid", w=w_braid, tris=330))
    tie = Tube([St(end + Z * 0.012, 0.0165, 0.0165), St(end + Z * 0.004, 0.019, 0.019), St(end - Z * 0.006, 0.0165, 0.0165)], n=14, step=0.004)
    parts.append(piece(tie.mesh("tie", tartan), "braid", bone=b3_, tris=60))
    v, f = [], []
    for q in range(5):
        an = TAU * q / 5
        d = np.array([math.cos(an), math.sin(an), 0])
        pts = np.array([list(end)]) + np.array([[0, 0, -0.004], [0, 0, -0.022], [0, 0, -0.045], [0, 0, -0.066]]) + d * np.array([[0.005], [0.0095], [0.007], [0.001]])
        a, b = S.lock_mesh(pts, np.repeat(d[None], 4, 0), lambda t: 0.017 * (1 - 0.7 * t ** 2), lambda t: 0.007 * (1 - 0.6 * t))
        f += [tuple(i + len(v) for i in face) for face in b]
        v += a.tolist()
    me = bpy.data.meshes.new("tuft")
    me.from_pydata(v, [], f)
    me.materials.append(auburn)
    parts.append(piece(link(bpy.data.objects.new("tuft", me)), "braid", bone=b3_))
    finish(name, P, s, parts)


def build_ewan():
    """Ewan Reid, the young one: a navy smock with its hood down and its sleeves rolled,
    the padded orange straps and buckles of a life jacket over it, a fisherman's jumper at
    the neck, dark trousers in dark wellingtons, tousled dark hair, clean-shaven."""
    begin(0.84)
    name, s = "ewan_keeper", 0.983
    P = joints(wide=1.05, hips=1.02)
    M = common_mats(skin=(0.77, 0.57, 0.46), brows=(0.11, 0.09, 0.085), iris=(0.24, 0.19, 0.14))
    navy = mat("smock", (0.148, 0.168, 0.245), relief='cloth')
    navy_d = mat("smock_dark", (0.120, 0.136, 0.20), relief='cloth')
    navy_in = mat("smock_lining", (0.085, 0.095, 0.14), relief='cloth')
    cream = mat("cream", (0.72, 0.68, 0.56), 'rib', (0.58, 0.54, 0.43), size=0.0095)
    cream_k = mat("cream_knit", (0.72, 0.68, 0.56), 'cable', (0.48, 0.44, 0.34), size=0.032)
    orange = mat("orange", (0.74, 0.31, 0.125), relief='cloth')
    black = mat("webbing", (0.13, 0.115, 0.105), relief='cloth')
    dark = mat("dark_hair", (0.155, 0.135, 0.125), relief='hair')
    parts = []
    rnd = random.Random(55)
    parts += trousers(P, mat("trousers", (0.17, 0.175, 0.22), relief='cloth'), end=0.405, girth=1.08, low=1.12, seed=12, hidden=lambda c: c.z > 0.875, tris=1850)
    parts += wellies(P, mat("wellies", (0.155, 0.16, 0.165), relief='leather'), M["sole"], mat("welly_rim", (0.30, 0.26, 0.20)), top=0.40)
    T0 = coat_rows(P, [(1.20, 0.0, 0.15, 0.118, 0.10, 2.5), (1.29, 0.0, 0.16, 0.123, 0.10, 2.5)], neck=0.070, k=0.95)
    G = T0.grid(1.24, 1.478, None, n=120)
    parts.append(piece(front_only(grid_object("jumper", G[:, ::-1], cream_k, closed=True), 42), "trim", bone="chest", tris=140))
    rn = Tube([St((0, 0.012, 1.448), 0.074, 0.075, 0.078), St((0, 0.008, 1.478), 0.0665, 0.0690, 0.072), St((0, 0.005, 1.492), 0.0655, 0.0680, 0.0700)], n=96, step=0.004, lip=(0.008, 0.02))
    parts.append(piece(rn.mesh("neckband", cream), "trim", bone="neck", tris=240))
    T = coat_rows(P, [(0.785, 0.007, 0.228, 0.160, 0.162, 2.8), (0.92, 0.007, 0.206, 0.147, 0.147, 2.6), (1.03, 0.006, 0.187, 0.137, 0.128, 2.5), (1.07, 0.006, 0.186, 0.137, 0.126, 2.5),
                      (1.16, 0.005, 0.186, 0.139, 0.124, 2.5), (1.29, 0.0, 0.188, 0.142, 0.126, 2.6)])
    open_ = lambda z: float(np.interp(z, [0.7, 1.31, 1.42, 1.5], [0.0, 0.0, 0.044, 0.062]))
    wt = w_torso(P, tails=0.15, skirt=skirt_bones(T, P, 0.785, ("smock.L", "smock.R", "smock.B")))
    parts.append(coat(T, P, navy, navy_in, 0.785, 1.478, wt, coat_folds(T, rnd, 1.09, 0.785, 1.35, belt=1.045, chest=0.6), open_=open_, tris=1750, inside=0.93, seed=7, edge=0.010))
    parts.append(piece(T.patch("placket", [(-0.017, 0.79), (0.017, 0.79), (0.017, 1.325), (-0.017, 1.325)], navy_d, out=0.0, thick=0.005), "hem", w=wt, tris=130))
    for z in (0.98, 0.87):
        parts.append(piece(button(T, 0.0, z, M["button"], r=0.009, out=0.005), "buttons", w=wt))
    parts += sleeves(P, navy, girth=1.07, end=0.46, tris=600, seed=13, roll=0.058, m_roll=navy_d, slack=1)
    parts += forearms(P, M["skin"], start=0.46, girth=1.08, hand=1.08)
    # The hood, down: a deep collar standing round the neck, open at the throat, and the
    # hood's weight lying in folds behind.
    hb = sway("hood", (0.0, 0.1, 1.5), (0.0, 0.19, 1.36), "chest")

    def w_hood(co):
        k = 0.30 * sstep(0.08, 0.17, co.y)
        return {"chest": 1.0 - k, hb: k}
    parts.append(collar(navy, neckline(0.092, 0.092, 0.096, 1.462, 0.034), lambda c: 0.050 + 0.026 * c, lambda c: 0.034 + 0.010 * c, lambda c: 0.036 + 0.034 * c, 46, w=w_hood, tris=380, lean=0.024, thick=0.009, wave=0.004, lining=navy_in))

    def sack(Q):
        q = np.stack([np.abs(Q[:, 0]), Q[:, 1], Q[:, 2]], 1)
        d = S.chain(q, [np.array([0.0, 0.158, 1.392]), np.array([0.060, 0.150, 1.420]), np.array([0.110, 0.095, 1.468])], [0.052, 0.046, 0.024], 0.02)
        d = S.smin(d, S.ell(q, (0, 0.135, 1.462), (0.098, 0.052, 0.050)), 0.03)
        # The mouth of the hood, a hollow at the top.
        return S.smax(d, -S.ell(q, (0, 0.128, 1.530), (0.074, 0.034, 0.050)), 0.012)
    co, qu = S.mesh_field(sack, (-0.18, 0.02, 1.30), (0.18, 0.25, 1.56), 0.005)
    me = bpy.data.meshes.new("hood")
    me.from_pydata(co.tolist(), [], qu.tolist())
    me.materials.append(navy)
    hood = link(bpy.data.objects.new("hood", me))
    hf = [Fold([Vector(p) for p in pts], 0.022, a, sag=0.4, ends=0.4) for pts, a in (
        (((-0.11, 0.12, 1.475), (-0.05, 0.20, 1.44), (0.03, 0.205, 1.405)), 0.010), (((0.11, 0.12, 1.470), (0.06, 0.195, 1.435), (-0.02, 0.21, 1.375)), 0.010),
        (((-0.10, 0.13, 1.42), (-0.05, 0.19, 1.385), (0.0, 0.195, 1.36)), 0.008), (((0.09, 0.14, 1.41), (0.05, 0.19, 1.38), (0.0, 0.20, 1.355)), 0.007), (((-0.06, 0.175, 1.485), (0.0, 0.195, 1.465), (0.07, 0.175, 1.48)), 0.008))]
    parts.append(piece(drape(hood, hf, 0.002, 3), "collar", w=w_hood, tris=400))
    # The life jacket: padded orange straps over the shoulders, webbing and buckles.
    for sx in (1, -1):
        path = [T.front(sx * float(np.interp(z, [1.05, 1.2, 1.38], [0.076, 0.081, 0.089])), z, 0.0) for z in np.linspace(1.055, 1.375, 14)]
        for y in np.linspace(-0.088, 0.100, 11):
            hit, n, _, _ = T.skin.ray_cast(Vector((sx * 0.090, y, 1.62)), Vector((0, 0, -1)))
            if hit is not None:
                path.append((hit, n if n.z > 0 else -n))
        path += [T.back(sx * float(np.interp(z, [1.09, 1.38], [0.074, 0.089])), z, 0.0) for z in np.linspace(1.375, 1.095, 11)]
        pp_ = np.array([list(q[0]) for q in path])
        nn_ = np.array([list(q[1]) for q in path])
        for _ in range(3):
            pp_[1:-1] = (pp_[:-2] + 2 * pp_[1:-1] + pp_[2:]) / 4
            nn_[1:-1] = (nn_[:-2] + 2 * nn_[1:-1] + nn_[2:]) / 4
        nn_ /= np.sqrt((nn_ ** 2).sum(1))[:, None]
        # Thinner over the shoulder, where the hood's collar lies on it.
        pp_ += nn_ * 0.005
        parts.append(piece(strip("lj", pp_, nn_, lambda t: 0.060 + 0.008 * math.sin(math.pi * min(1.0, t * 2.4)), 0.009, orange, puff=0.008, ends=0.06), "trim", w=wt, tris=430))
        # The stitched channels across the padding, and the buckle at its foot.
        for z in (1.33, 1.24, 1.15):
            x0 = float(np.interp(z, [1.055, 1.2, 1.36], [0.046, 0.044, 0.052])) - 0.002
            x1 = float(np.interp(z, [1.055, 1.2, 1.36], [0.104, 0.118, 0.128])) + 0.002
            pts, ns = zip(*[T.front(sx * (x0 + (x1 - x0) * i / 4), z, 0.0145 + 0.007 * math.sin(math.pi * i / 4)) for i in range(5)])
            if z != 1.24:
                parts.append(piece(band("lj_stitch", list(pts), list(ns), 0.006, 0.0025, mat("orange_dark", (0.50, 0.20, 0.08))), "trim", w=wt))
        bp, bn = T.front(sx * 0.076, 1.095, 0.026)
        yaw = math.atan2(bn.y, bn.x) + math.pi / 2
        parts.append(piece(block("lj_buckle", bp, (0.050, 0.014, 0.046), M["steel"], rot=Matrix.Rotation(yaw, 3, 'Z'), bevel=0.004), "buckle", w=wt))
    for z, half in ((1.285, 62), (1.125, 60)):
        for a0, a1 in ((-90 - 17, -90 + 17), (-90 + 34, -90 + half + 26), (-90 - half - 26, -90 - 34)):
            pts = [(math.radians(a0 + (a1 - a0) * i / 6), z) for i in range(7)]
            parts.append(piece(T.strap("webbing", pts, 0.026, 0.005, black, out=0.009), "belt", bone=torso_bone(P, z)))
        bp, _ = T.front(0.0, z, 0.016)
        parts.append(piece(block("buckle", bp, (0.048, 0.012, 0.034), mat("buckle_brown", (0.24, 0.17, 0.11), relief='leather'), bevel=0.004), "buckle", bone=torso_bone(P, z)))
        parts.append(piece(block("buckle_in", bp + Vector((0, -0.005, 0)), (0.022, 0.008, 0.016), black, bevel=0.002), "buckle", bone=torso_bone(P, z)))
    parts.append(piece(T.belt("waist", 1.045, 0.032, 0.006, black, out=0.003), "belt", bone="hips"))
    # The loose ends of the straps hang at the front and swing.
    for side, sx in SIDES:
        top, tn = T.front(sx * 0.076, 1.062, 0.018)
        pts = [top + Vector((sx * 0.003 * i, -0.003 * i, -0.030 * i)) for i in range(6)]
        sb = sway("strap." + side, pts[0], pts[-1], "hips")

        def w_strap(co, top=top, sb=sb):
            k = sstep(top.z - 0.01, top.z - 0.06, co.z)
            w = {n: v * (1.0 - 0.18 * k) for n, v in wt(co).items()}
            w[sb] = 0.18 * k
            return w
        parts.append(piece(band("strap_end", pts, [tn] * 6, 0.026, 0.004, black), "belt", w=w_strap))
    parts += hands(P, M["skin"], 1.08)
    hd = Head("ewan", 1.0)
    parts += hd.parts(M, P, stubble=0.35)
    parts += hd.brows(M["brows"], thick=1.15, tilt=0.0)
    parts.append(hd.pelt("hair", dark, "hair", 0.012, hairline(0.060, 0.0, -0.066), 460))
    st, rnd = [], random.Random(16)
    crown = np.array([0.012, 0.045, 0.110])
    k = 0
    for i in range(400):
        z = 0.118 - 0.18 * (i + 0.5) / 400
        a = i * 2.39996
        p = np.array([math.cos(a) * 0.076 * math.sqrt(max(0.0, 1 - ((z - 0.034) / 0.084) ** 2)) if z > 0.034 else math.cos(a) * 0.075, 0.0, z])
        r = math.sqrt(max(0.0, 1 - ((z - 0.034) / 0.084) ** 2)) if z > 0.034 else 1.0
        p[1] = 0.021 + math.sin(a) * 0.096 * r
        if i % 5 or float(hairline(0.056, 0.004, -0.045)(p[None])[0]) > -0.004:
            continue
        near = 0.02 < np.linalg.norm(p - crown) < 0.045
        flat = p[2] > 0.106
        st.append((tuple(p), rnd.uniform(0.060, 0.084), rnd.uniform(0.021, 0.029), rnd.uniform(0.010, 0.013), 0.009, 0.013 if flat else rnd.uniform(0.018, 0.030) + (0.006 if near else 0.0), rnd.uniform(0.60, 0.8), 4))
        k += 1
    # The fringe, falling over the brow, and tufts before the ears.
    for x, L in ((-0.040, 0.050), (-0.026, 0.060), (-0.011, 0.054), (0.004, 0.062), (0.019, 0.050), (0.034, 0.056), (0.046, 0.044)):
        st.append(((x, -0.060, 0.082), L, 0.021, 0.009, 0.009, 0.018, 0.8, 5))
    for sx in (1, -1):
        st.append(((sx * 0.070, -0.026, 0.022), 0.036, 0.016, 0.006, 0.006, 0.008, 0.8, 4))
        st.append(((sx * 0.074, -0.004, 0.028), 0.036, 0.018, 0.007, 0.008, 0.012, 0.7, 4))
    phase = {}

    def flow(p, t):
        p = np.asarray(p)
        d = p - crown
        d = d / max(np.linalg.norm(d), 1e-6)
        n_ = noise.noise(Vector((p[0] * 22 + 3, p[1] * 22, p[2] * 22)))
        m_ = noise.noise(Vector((p[0] * 22, p[1] * 22 + 9, p[2] * 22)))
        d = d + np.array([0.8 * n_ + 0.25, 0.7 * m_ - 0.15, -0.35 - 0.4 * t])
        if p[1] < -0.05:
            d = np.array([0.35 * n_ + 0.15, -0.35, -1.0])
        return d
    parts.append(hd.locks("hair_locks", st, flow, dark, "hair"))
    finish(name, P, s, parts)


BUILDERS = {
    "callum_keeper": build_callum,
    "hamish_keeper": build_hamish,
    "mairi_keeper": build_mairi,
    "ewan_keeper": build_ewan,
}

if __name__ == "__main__":
    # Normally run through build_characters.py; this builds the keepers alone.
    for n, fn in BUILDERS.items():
        if ARGV[1:] and n not in ARGV[1:]:
            continue
        fn()
