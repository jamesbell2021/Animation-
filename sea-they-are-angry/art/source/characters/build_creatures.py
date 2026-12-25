"""The creatures: what the sea sends up.

Run through build_characters.py, which takes them from BUILDERS here:

    blender -b -P art/source/characters/build_characters.py -- art/characters drowned

How one is made:

- The body is one solid form with real anatomy (dead_flesh.py: ribs, shoulder blades, shins,
  a skull with the jaw fallen open, hands with nails), and what's left of its clothes stands
  on it as a skin of its own, folded and torn off ragged. It is meshed fine (sculpt.py).
- What hangs loose (rags, coat tails, hair, wrack) is separate sheets on sway bones, which
  the game swings.
- Everything is painted (skin with its veins, slipped flesh, sodden wool, weed) and then
  baked from the fine version into a mesh the game can draw a crowd of: a colour texture, a
  normal map and how wet it is.

The skeletons, the clips (animate.py) and the marks for the eyes are the ones the game has
always used: a new body fits them.

For a quick look before any baking: `-- <out dir> <name> --look <prefix>` renders it to
<prefix>_body.png and <prefix>_head.png and stops.

Blender coordinates: Z up, facing -Y, left is +X (bone names .L).
"""

import math
import os
import random
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.kdtree import KDTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_characters as B  # noqa: E402
import build_keepers as K  # noqa: E402
import dead_flesh as D  # noqa: E402
import sculpt as S  # noqa: E402
from dead_flesh import arr, bell, fbm, noise, ridged, step  # noqa: E402
from sculpt import V, cap, chain, ell, length, smax, smin  # noqa: E402

SIDES = (("L", 1.0), ("R", -1.0))
# How much of the texture each part gets for its size.
SHARP = {"skin": 1.55, "hair": 0.9, "trim": 0.8, "kit": 0.8, "coat": 1.0, "hat": 0.9}


# ---------------------------------------------------------------- meshes from fields

def smoothed(f, co, times=3):
    for _ in range(times):
        d = f(co)
        co = co - S.gradient(f, co, 0.0010) * np.clip(d, -0.003, 0.003)[:, None] * 0.9
    return co


def no_crumbs(co, quads, least=400):
    """Leave out what isn't joined to anything: specks a torn edge has shed (fewer than
    `least` faces to them)."""
    lab = np.arange(len(co))
    while True:
        m = lab[quads].min(1)
        new = lab.copy()
        np.minimum.at(new, quads.ravel(), np.repeat(m, 4))
        new = new[new]
        if (new == lab).all():
            break
        lab = new
    of = lab[quads[:, 0]]
    n = np.bincount(of, minlength=len(co))
    keep = n[of] >= least
    quads = quads[keep]
    used = np.zeros(len(co), bool)
    used[quads.ravel()] = True
    to = np.cumsum(used) - 1
    return co[used], to[quads]


def skin_of(name, f, lo, hi, h, close=None, least=400):
    """The surface of a field as a mesh; where close(points) is so, twice as fine."""
    co, quads = S.mesh_field(f, lo, hi, h)
    co, quads = no_crumbs(co, quads, least)
    out = np.minimum(co - lo, hi - co).min()
    if out < h * 1.5:
        print("CLIPPED", name, "runs out of its box", co.min(0).round(3), co.max(0).round(3))
    me = bpy.data.meshes.new(name)
    me.from_pydata(co.tolist(), [], quads.tolist())
    if close is not None:
        near = close(co)
        bm = bmesh.new()
        bm.from_mesh(me)
        bm.verts.ensure_lookup_table()
        ed = [e for e in bm.edges if near[e.verts[0].index] and near[e.verts[1].index]]
        bmesh.ops.subdivide_edges(bm, edges=ed, cuts=1, use_grid_fill=True)
        bmesh.ops.triangulate(bm, faces=[q for q in bm.faces if len(q.verts) > 4])
        bm.to_mesh(me)
        bm.free()
        co = K.coords(me)
        sel = close(co)
        co[sel] = smoothed(f, co[sel])
        me.vertices.foreach_set("co", co.ravel())
    me.update()
    return K.link(bpy.data.objects.new(name, me))


def solid_again(ob, h):
    """Mesh a form afresh as one sound solid: a torn edge can leave a tangle that won't cut
    down, and that takes the triangles everything else needs."""
    ob.data.materials.clear()
    ob.data.remesh_voxel_size = h
    ob.data.remesh_voxel_adaptivity = 0.0
    ob.data.use_remesh_fix_poles = False
    ob.data.use_remesh_preserve_volume = True
    K.activate(ob, [])
    bpy.ops.object.voxel_remesh()
    return ob


def centres(me):
    c = np.empty(len(me.polygons) * 3)
    me.polygons.foreach_get("center", c)
    return c.reshape(-1, 3)


def mask(ob, fn=None):
    """What the materials need to know about each point (dead_flesh.Mix): fn(points) gives
    (n, 3): skin gone, weed, wrinkles."""
    me = ob.data
    a = me.color_attributes.get("mask") or me.color_attributes.new("mask", 'FLOAT_COLOR', 'POINT')
    c = np.zeros((len(me.vertices), 4))
    c[:, 3] = 1.0
    if fn is not None:
        c[:, :3] = np.clip(fn(K.coords(me)), 0.0, 1.0)
    a.data.foreach_set("color", c.ravel())
    return ob


class Wear:
    """Something worn, or grown, on the body: `on(Q)` says how far inside its edge each point
    is, in metres (negative outside it); it stands `thick(Q)` off what's under it."""

    def __init__(self, mat, on, thick, crisp=0.003, over=None):
        self.mat, self.on, self.thick, self.crisp, self.over = mat, on, thick, crisp, over

    def field(self, Q, d):
        t = self.thick(Q) if callable(self.thick) else self.thick
        if self.over is not None:
            d = self.over(Q)
        return smax(d - t, -self.on(Q), self.crisp)


class Creature:
    """One creature being built: its skeleton's joints P, its materials, its pieces."""

    def __init__(self, name, P, size=1024):
        K.begin(coarse=True)
        self.name, self.P, self.size = name, P, size
        self.M, self.parts, self.sway, self.rig = {}, [], [], None

    # ---- the body

    def body(self, solids, wears, lo, hi, h, tris, close=None, paint=None, marks=None, spare=None, parts_of=None, detail=None):
        """The body: `solids` are [(material, field)] run together (the first is the skin), each
        `wears` on top of all of that in order. Painted, cut down to `tris`."""
        base = solids

        def naked(Q):
            d = base[0][1](Q)
            for m, f, k in base[1:]:
                d = smin(d, f(Q), k) if k else np.minimum(d, f(Q))
            return d

        def layers(Q):
            d = naked(Q)
            out = [d]
            for w in wears:
                c = w.field(Q, d)
                out.append(c)
                d = np.minimum(d, c)
            return d, out

        def f(Q):
            d = layers(Q)[0]
            return d if detail is None else d - detail(Q)
        ob = skin_of(self.name, f, lo, hi, h, close)
        me = ob.data
        mid = centres(me)
        d, out = layers(mid)
        what = np.zeros(len(mid), int)
        names = [base[0][0]]
        if len(base) > 1:
            q = np.stack([b[1](mid) for b in base], 1)
            near = np.argmin(q, 1)
            for i, b in enumerate(base[1:]):
                if b[0] != base[0][0]:
                    if b[0] not in names:
                        names.append(b[0])
                    what[near == i + 1] = names.index(b[0])
        under = out[0]
        for w, c in zip(wears, out[1:]):
            if w.mat not in names:
                names.append(w.mat)
            on = c < under - 0.0004
            what[on] = names.index(w.mat)
            under = np.minimum(under, c)
        if marks is not None:
            extra = marks(mid)
            for m, sel in extra:
                if m not in names:
                    names.append(m)
                what[sel & (what == 0)] = names.index(m)
        for n in names:
            me.materials.append(self.M[n])
        me.polygons.foreach_set("material_index", what)
        me.update()
        self.names = names
        if os.environ.get("CR_WHERE"):
            for i, n in enumerate(names):
                q = mid[(what == i) & (np.abs(mid[:, 0]) > 0.24) & (mid[:, 2] < 0.76)]
                if len(q):
                    print("WHERE", n, len(q), q.min(0).round(3), q.max(0).round(3), [o[(what == i) & (np.abs(mid[:, 0]) > 0.24) & (mid[:, 2] < 0.76)].mean().round(4) for o in out])
        mask(ob, paint[0] if paint else None)
        # Cut it down, keeping the triangles where it bends and where it's looked at.
        low = ob.copy()
        low.data = ob.data.copy()
        K.link(low)
        solid_again(low, h * 0.92)
        if spare is not None:
            co = K.coords(low.data)
            vg = low.vertex_groups.new(name="_spare")
            lev = np.round(np.clip(spare(co), 0.05, 1.0) * 20) / 20
            for x in np.unique(lev):
                vg.add(np.nonzero(lev == x)[0].tolist(), float(x), 'REPLACE')
        low = K.facet(low, tris, save="_spare" if spare is not None else None)
        low.vertex_groups.clear()
        for v in low.data.vertices:
            v.co.z = max(v.co.z, 0.0) if lo[2] > -0.05 else v.co.z
        tree = KDTree(len(mid))
        for i, p in enumerate(mid):
            tree.insert(p, i)
        tree.balance()
        for n in names:
            low.data.materials.append(self.M[n])
        low.data.polygons.foreach_set("material_index", [int(what[tree.find(p)[1]]) for p in centres(low.data)])
        low = K.piece(ob, "coat", low=low, paint=paint[1] if paint else None, crease=math.radians(80.0), parts_of=parts_of)
        fine = K.FINE[-1]
        self.fine, self.low = fine, low
        self.parts.append(low)
        self.at = B.lp_surface([fine])
        return low

    def solid(self, name, f, lo, hi, h, mat, tris, bone=None, marks=None, paint=None, part="coat", crease=80.0, close=None, spare=None):
        """One piece all of a kind, cut down to `tris`: `marks(points)` gives [(material,
        which)] for patches of another; fixed to `bone` if given."""
        ob = skin_of(name, f, lo, hi, h, close, 40)
        me = ob.data
        mid = centres(me)
        names, what = [mat], np.zeros(len(mid), int)
        for m, sel in marks(mid) if marks else []:
            if m not in names:
                names.append(m)
            what[sel] = names.index(m)
        for n in names:
            me.materials.append(self.M[n])
        me.polygons.foreach_set("material_index", what)
        me.update()
        mask(ob, paint[0] if paint else None)
        save = None
        if spare is not None:
            vg = ob.vertex_groups.new(name="_spare")
            lev = np.round(np.clip(spare(K.coords(me)), 0.05, 1.0) * 20) / 20
            for x in np.unique(lev):
                vg.add(np.nonzero(lev == x)[0].tolist(), float(x), 'REPLACE')
            save = "_spare"
        out = K.piece(ob, part, tris=tris, paint=paint[1] if paint else None, crease=math.radians(crease), save=save)
        out.vertex_groups.clear()
        if bone is not None:
            K.rigid(out, bone)
        self.parts.append(out)
        return out

    def bake_in(self, obs, fine=None):
        """Small things joined to a fine piece only (the body, unless another is given): they
        go into its textures."""
        fine = fine or self.fine
        for o in obs:
            if "tint" not in o.data.color_attributes:
                K.tint(o, None)
            if "mask" not in o.data.color_attributes:
                mask(o)
            K.box_uv(o)
            K.soften(o, math.radians(50.0))
            a = o.data.attributes.new("part_of", 'INT', 'FACE')
            a.data.foreach_set("value", [K.PARTS.index("coat")] * len(o.data.polygons))
        K.activate(fine, obs)
        bpy.ops.object.join()

    # ---- the skeleton

    def hang(self, name, parent, pts):
        """A chain of sway bones through pts."""
        return B.lp_sway(self.sway, name, parent, [Vector(p) for p in pts])

    def make_rig(self, bones):
        self.rig = B.make_armature(self.name, self.P, bones + self.sway)
        return self.rig

    def bind_man(self, plain, head=None, hands=(), lo=V(-0.42, -0.25, -0.01), hi=V(0.42, 0.20, 1.72), cut=1.35, h=0.013):
        """Weights for a man's skin. The solver is given `plain`, his body as one simple shape,
        and each point of what he wears takes the weights of the nearest point of that; then
        the head goes whole (`head(Q)`: how much of it each point is) and the hands finger by
        finger."""
        ob = self.low
        keep = [m for m in ob.data.materials]
        B.lp_cut(ob, [(p, n, r * cut) for p, n, r in B.lp_joint_cuts(self.P)])
        ob.data.update()
        nor = np.empty(len(ob.data.vertices) * 3)
        ob.data.vertices.foreach_get("normal", nor)
        W, names = solve(plain, self.rig, lo, hi, K.coords(ob.data), skip=("head", "hand.", "fingers.", "thumb."), h=h, facing=nor.reshape(-1, 3))
        co = K.coords(ob.data)
        W[W < 0.02] = 0.0
        W /= np.maximum(W.sum(1), 1e-9)[:, None]

        def col(n):
            if n not in names:
                names.append(n)
            return names.index(n)

        def give(share, by):
            """share (n,) of each point goes to {bone: (n,)}, the rest stays as it was."""
            nonlocal W
            while W.shape[1] < len(names) + 6:
                W = np.pad(W, ((0, 0), (0, 8)))
            W *= (1.0 - share)[:, None]
            for b, w in by.items():
                W[:, col(b)] += share * w
        if head is not None:
            give(head(co), {"head": np.ones(len(co))})
        for hd in hands:
            s = hd.side
            # Only what is the hand: a stout man's hang beside his hips.
            near = ((co > hd.lo - 0.02) & (co < hd.hi + 0.02)).all(1) & ((co - hd.W) @ hd.d > -0.045) & (hd.field(co) < 0.012)
            q = hd.weights(co)
            give(near.astype(float), {"hand." + s: q[:, 0], "fingers." + s: q[:, 1], "thumb." + s: q[:, 2], "forearm." + s: q[:, 3]})
        ob.vertex_groups.clear()
        # No more than four to a point, as the game has it.
        order = np.argsort(-W, 1)[:, 4:]
        np.put_along_axis(W, order, 0.0, 1)
        W[W < 0.01] = 0.0
        W /= np.maximum(W.sum(1), 1e-9)[:, None]
        for j, n in enumerate(names):
            if not W[:, j].any():
                continue
            g = ob.vertex_groups.new(name=n)
            for i in np.nonzero(W[:, j])[0]:
                g.add([int(i)], float(W[i, j]), 'REPLACE')
        for m in keep[len(ob.data.materials):]:
            ob.data.materials.append(m)
        return ob

    # ---- what hangs from it

    def add(self, ob, bone=None, chain_=None, body=None, lead=0.4):
        """A finished piece, fixed to a bone or hung on a chain of sway bones."""
        if chain_ is not None:
            B.lp_hang(ob, self.rig, body, chain_, lead=lead)
        elif bone is not None:
            K.rigid(ob, bone)
        self.parts.append(ob)
        return ob

    def rag(self, top, long_, mat, out=(0, -1, 0), seed=0, waves=2.5, fold=0.014, flare=0.03, taper=0.2, tear=0.35, rips=2, thick=0.006, lean=(0, 0, 0),
            tris=90, part="trim", grown=0.25, step_=0.010, tone=1.0, rough=0.004):
        """A piece of sodden cloth hanging from the line `top`: it falls `long_`, billows out by
        `flare`, is thrown into `waves` folds that deepen as it goes down, narrows (`taper`), and
        ends in a torn edge with `rips` ripped up into it."""
        rnd = random.Random(seed * 13 + 5)
        top = np.array([list(p) for p in top], float)
        out = np.array(list(out), float)
        out /= np.linalg.norm(out)
        lean = np.array(list(lean), float)
        run = np.concatenate([[0], np.cumsum(length(np.diff(top, axis=0)))])
        nu, nv = max(6, int(run[-1] / step_)), max(8, int(long_ / step_))
        u = np.linspace(0, 1, nu + 1)
        at = np.stack([np.interp(u * run[-1], run, top[:, i]) for i in range(3)], 1)
        mid = np.array([np.interp(0.5 * run[-1], run, top[:, i]) for i in range(3)])
        k = 1.0 - tear * (0.5 + 0.5 * noise(np.stack([u * run[-1], u * 0, u * 0 + seed], 1), max(0.03, run[-1] * 0.28), seed)) - 0.05 * np.abs(noise(np.stack([u * run[-1], u * 0 + 3, u * 0], 1), 0.012, seed))
        for _ in range(rips):
            c, w, deep = rnd.uniform(0.12, 0.88), rnd.uniform(0.03, 0.07), rnd.uniform(0.25, 0.6)
            k *= 1.0 - deep * np.exp(-((u - c) / w) ** 2)
        Lu = long_ * np.clip(k, 0.15, 1.0)
        v = np.linspace(0, 1, nv + 1)[:, None]
        s = v * Lu[None, :]
        t = s / long_
        G = at[None] + (mid - at)[None] * (taper * t)[..., None] + np.array([0, 0, -1.0]) * s[..., None] + lean * (t * t * long_)[..., None]
        ph = TAU_ * waves * u[None, :] + seed * 1.7 + 1.1 * noise(np.stack([np.broadcast_to(u * 2.0, s.shape).ravel(), (s / 0.16).ravel(), np.full(s.size, seed * 1.0)], 1), 1.0, seed).reshape(s.shape)
        amp = fold * step(0.0, 0.45, t) * (1.0 - 0.25 * t)
        G = G + out * (flare * np.sin(0.5 * math.pi * np.clip(t, 0, 1)) + amp * np.sin(ph) + 0.35 * amp * np.sin(ph * 2.3 + 1.0))[..., None]
        q = G.reshape(-1, 3)
        G = G + out * (rough * fbm(q, (0.030, 0.030, 0.055), seed + 2)).reshape(s.shape)[..., None]
        ob = K.grid_object("rag", G, self.M[mat], u=u * run[-1], v=-np.linspace(0, 1, nv + 1) * long_)
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bm.normal_update()
        if sum((f.normal for f in bm.faces), Vector()).dot(Vector(out)) < 0:
            bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
        bm.to_mesh(ob.data)
        bm.free()
        z1 = q[:, 2].max()
        mask(ob, lambda p: np.stack([p[:, 0] * 0, step(0.0, 1.0, (z1 - p[:, 2]) / long_) * grown + 0.1 * noise(p, 0.07, seed), p[:, 0] * 0], 1))
        return K.piece(ob, part, tris=tris, paint=lambda p: (tone * (1.0 - 0.25 * step(0.2, 1.0, (z1 - p[:, 2]) / long_)))[:, None] * np.ones(3),
                       after=lambda o: K.solid(o, thick), crease=math.radians(70.0))

    def frond(self, top, long_, out, seed=0, wide=0.05, lean=(0, 0, 0), mat="weed", tris=56, over=0.0):
        """A frond of bladder wrack: a ribbon with a rib down it and bladders in pairs, that
        forks, and forks again, its edges waved. With `over`, it first bends over something
        that round (a crown), and hangs from there."""
        o = np.array(list(Vector(out).normalized()))
        side = np.cross(o, np.array([0, 0, 1.0]))
        side /= np.linalg.norm(side)
        lean = np.array(list(lean), float)
        rnd = random.Random(seed * 7 + 3)
        top = np.array(list(top), float)
        made = []

        def ribbon(s0, u0, heading, L, w, depth):
            n = max(5, int(L / 0.006))
            t = np.linspace(0, 1, n + 1)
            bend = rnd.uniform(-0.5, 0.5)
            ph = rnd.uniform(0, TAU_)
            head = heading + bend * t + 0.25 * np.sin(5.0 * t + ph)
            s = s0 + np.concatenate([[0], np.cumsum(np.cos(head[:-1]) * L / n)])
            u = u0 + np.concatenate([[0], np.cumsum(np.sin(head[:-1]) * L / n)])
            last = depth == 0
            ww = w * (0.62 + 0.38 * np.sin(np.pi * np.clip(0.18 + 0.75 * t, 0, 1))) * (np.clip((1.0 - t) / 0.35, 0.12, 1.0) ** 0.7 if last else 1.0)
            c_ = np.linspace(-0.5, 0.5, 9)
            G = np.zeros((n + 1, 9, 3))
            down = np.array([0, 0, -1.0])
            for i in range(n + 1):
                k = np.clip(s[i] / long_, 0, 1.2)
                th = min(s[i] / over, 0.5 * math.pi) if over else 0.5 * math.pi
                go = over * math.sin(th) * o + (over * (1.0 - math.cos(th)) + max(0.0, s[i] - over * 0.5 * math.pi)) * down
                up_ = o * math.sin(th) - down * math.cos(th)
                mid = top + side * u[i] + go + o * (0.012 * math.sin(7.0 * k + seed) * k + 0.004 * depth) + lean * (k * k * long_)
                ruff = min(0.0105, 0.010 * w / 0.03) * np.sin(s[i] / 0.013 + np.sign(c_) * 1.6 + ph + 1.7 * math.sin(s[i] / 0.05)) * (2 * np.abs(c_)) ** 2
                rib = 0.0032 * np.exp(-(c_ / 0.10) ** 2)
                b = 0.0050 * np.exp(-((np.mod(s[i] + 0.017, 0.048) - 0.024) / 0.0085) ** 2) * np.exp(-((np.abs(c_) - 0.27) / 0.13) ** 2) * (w > 0.013)
                G[i] = mid + side * (c_ * ww[i])[:, None] + up_ * (ruff + rib + b)[:, None]
            made.append(K.grid_object("wrack", G, self.M[mat]))
            if depth > 0:
                for q in (-1, 1):
                    ribbon(s[-1] - 0.004, u[-1] + q * ww[-1] * 0.22, head[-1] * 0.4 + q * rnd.uniform(0.18, 0.42), L * rnd.uniform(0.62, 1.05), w * 0.74, depth - 1)
        ribbon(0.0, 0.0, rnd.uniform(-0.12, 0.12), long_ * 0.38, wide * 0.62, 2)
        ob = together(made)
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bm.normal_update()
        for isl in [bm.faces[:]]:
            if sum((f.normal for f in isl), Vector()).dot(Vector(o)) < 0:
                bmesh.ops.reverse_faces(bm, faces=isl)
        bm.to_mesh(ob.data)
        bm.free()
        mask(ob)
        z1 = top[2]
        return K.piece(ob, "trim", tris=tris, paint=lambda p: (1.05 - 0.35 * step(0.0, 1.0, (z1 - p[:, 2]) / long_))[:, None] * np.ones(3),
                       after=lambda q: K.solid(q, 0.0035), crease=math.radians(75.0))

    def on(self, ang, z, lift=0.005, centre=(0.0, 0.008), rmax=0.24):
        """A point on the body at a height, looking in from an angle (0 the front)."""
        return B.lp_ring_line(self.at, Vector((centre[0], centre[1], z)), ang, 0.0, 0, lift, rmax)[0]

    def line(self, ang, half, z, steps=4, lift=0.004, centre=(0.0, 0.008), rmax=0.24):
        return B.lp_ring_line(self.at, Vector((centre[0], centre[1], z)), ang, half, steps, lift, rmax)

    def barnacles(self, spots, seed=1, size=0.013, many=(5, 9), spread=2.6, sides=9):
        """Clusters of barnacles as fine meshes, to be baked into the skin under them: spots
        are (from, toward). Fluted cones with a mouth."""
        rnd = random.Random(seed)
        out = []
        for a, b in spots:
            p, n = self.at(a, b)
            side = n.cross(Vector((0.3, 0.2, 1.0))).normalized()
            up = n.cross(side)
            for k in range(rnd.randint(*many)):
                r = size * (1.35 if k == 0 else rnd.uniform(0.35, 0.95))
                q, m = p, n
                if k:
                    w = p + (side * rnd.gauss(0, 1) + up * rnd.gauss(0, 1)) * size * spread * 0.6
                    q, m = self.at(w + n * 0.05, w - n * 0.05)
                    if abs((q - w).dot(n)) > size * 2.0:
                        continue
                out.append(limpet(q, m, r, r * rnd.uniform(0.75, 1.1), self.M["barnacle"], rnd, sides))
        return out

    # ---- and done

    def finish(self, sharp=None):
        """Join the pieces, paint, bake, rig and export."""
        tris = {}
        for o in self.parts:
            o.data.calc_loop_triangles()
            tris[o["part"]] = tris.get(o["part"], 0) + len(o.data.loop_triangles)
        print("TRIS", self.name, sum(tris.values()), sorted(tris.items(), key=lambda q: -q[1]))
        body = K.join_pieces(self.name, self.parts)
        body.data.validate()
        for f in K.FINE:
            f.vertex_groups.clear()
        fine = K.join_pieces(self.name + "_fine", K.FINE)
        for ob in (body, fine):
            K.paint_tone(ob, seed=len(self.name))
        if K.LOOK:
            look(self, body, fine, K.LOOK)
            K.MARKERS.clear()
            return
        K.bake_textures(body, fine, self.size, dict(SHARP, **(sharp or {})), gloss=True)
        bpy.data.objects.remove(fine)
        me = body.data
        me.uv_layers.remove(me.uv_layers["part"])
        for a in ("mask", "part_of", "clear"):
            if a in me.attributes:
                me.attributes.remove(me.attributes[a])
        if self.rig is None:
            B.MARKERS.update(K.MARKERS)
            K.MARKERS.clear()
            B.export_static(self.name, body, 'JPEG')
            return
        mod = body.modifiers.new("rig", 'ARMATURE')
        mod.object = self.rig
        body.parent = self.rig
        K.export(self.name, self.rig, body)


TAU_ = 2 * math.pi


def together(obs):
    """Several objects as one."""
    K.activate(obs[0], obs[1:])
    if len(obs) > 1:
        bpy.ops.object.join()
    return obs[0]


def limpet(p, n, r, h, mat, rnd, sides=9):
    """One barnacle: a fluted cone, its mouth sunk."""
    n = Vector(n).normalized()
    a = n.cross(Vector((0.21, 0.94, 0.27))).normalized()
    b = n.cross(a)
    ph = rnd.uniform(0, TAU_)
    rows = ((1.12, -0.15), (0.92, 0.35), (0.62, 0.85), (0.46, 1.0), (0.34, 0.80), (0.16, 0.55))
    G = []
    for rr, hh in rows:
        ring = []
        for k in range(sides * 2):
            t = ph + math.pi * k / sides
            w = r * rr * (1.0 + (0.10 if k % 2 else -0.08) * (hh > -0.2) + 0.06 * math.sin(3 * t + ph))
            ring.append(Vector(p) + (a * math.cos(t) + b * math.sin(t)) * w + n * (h * hh))
        G.append(ring)
    ob = K.grid_object("barnacle", np.array([[list(q) for q in ring] for ring in G]), mat, closed=True, caps=(False, True))
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    if sum(((f.calc_center_median() - Vector(p)).dot(f.normal) for f in bm.faces)) < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
    bm.to_mesh(ob.data)
    bm.free()
    return ob


def cord(pts, r, mat, sides=6):
    """A rope through pts, as a mesh."""
    P = np.array([list(p) for p in pts], float)
    T = np.gradient(P, axis=0)
    T /= length(T)[:, None]
    a = np.cross(T, np.array([0.31, 0.17, 0.93]))
    a /= length(a)[:, None]
    b = np.cross(T, a)
    G = np.stack([P + r * (a * math.cos(TAU_ * k / sides) + b * math.sin(TAU_ * k / sides)) for k in range(sides)], 1)
    return K.grid_object("cord", G, mat, closed=True, caps=(True, True))


def cork(p, along, r, long_, mat):
    """A net's cork float, threaded on its rope: an oval, a groove round its middle."""
    n = 11
    T = np.array(list(Vector(along).normalized()))
    a = np.cross(T, np.array([0.13, 0.21, 0.97]))
    a /= np.linalg.norm(a)
    b = np.cross(T, a)
    G = []
    for i in range(n):
        t = -1.0 + 2.0 * i / (n - 1)
        rr = r * (max(0.0, 1.0 - abs(t) ** 3.0) ** 0.5 * 0.86 + 0.14) * (1.0 - 0.13 * math.exp(-(t / 0.16) ** 2))
        G.append([np.array(list(p)) + T * (t * long_ * 0.5) + (a * math.cos(TAU_ * k / 12) + b * math.sin(TAU_ * k / 12)) * rr for k in range(12)])
    ob = K.grid_object("cork", np.array(G), mat, closed=True, caps=(True, True))
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(ob.data)
    bm.free()
    return mask(ob)


def trawl(C, zc, wide, mat, pitch=0.044, r=0.0027, round_=0.115, edge=0.0058, seed=1):
    """A band of net drawn tight round a body, as cords: C(angle, height, lift) is its
    surface, zc(angle) the height of the band's middle."""
    rnd = random.Random(seed)
    out = []
    m = int(TAU_ * round_ / pitch)
    for k in range(m):
        a0 = TAU_ * k / m
        for way in (1, -1):
            if rnd.random() < 0.10:
                continue        # torn there
            pts = []
            for j in range(13):
                v = (j / 12 - 0.5) * wide
                a = a0 + way * v / round_ + 0.03 * math.sin(k * 2.1 + j)
                pts.append(C(math.remainder(a, TAU_), zc(a) + v, r * 0.5))
            out.append(cord(pts, r, mat, 5))
    for v in (-0.5, 0.5):
        pts = []
        for j in range(65):
            a = TAU_ * j / 64
            pts.append(C(math.remainder(a, TAU_), zc(a) + v * wide + 0.004 * math.sin(a * 5 + v), edge * 0.6))
        out.append(cord(pts, edge, mat, 7))
    return out


class Skull:
    """Where the head is: head space (dead_flesh.head_field) to the creature's own."""

    def __init__(self, at, k=1.0, pitch=0.0, roll=0.0, yaw=0.0, g=None, long_=1.0):
        # `long_` draws out the face below the eyes.
        self.long_ = long_
        cx, sx, cy, sy, cz, sz = math.cos(pitch), math.sin(pitch), math.cos(roll), math.sin(roll), math.cos(yaw), math.sin(yaw)
        X = np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]])
        Y = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]])
        Z = np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]])
        self.R, self.o, self.k, self.g = Z @ Y @ X, np.asarray(at, float), k, g or {}
        self.f = D.head_field(self.g)

    def into(self, Q):
        q = (Q - self.o) @ self.R / self.k
        if self.long_ != 1.0:
            q[:, 2] = np.where(q[:, 2] < 0, q[:, 2] / self.long_, q[:, 2])
        return q

    def out(self, p):
        p = np.array(p, float)
        p[..., 2] = np.where(p[..., 2] < 0, p[..., 2] * self.long_, p[..., 2])
        return p @ self.R.T * self.k + self.o

    def field(self, Q):
        return self.f(self.into(Q)) * self.k

    def marks(self):
        for side, s in SIDES:
            K.mark("eye." + side, self.out((s * 0.0315, -0.0665, -0.001)))
        m = 0.5 * (np.array([0, -0.0815, -0.059]) + D.jaw_at((0, -0.080, -0.079), self.g))
        K.mark("mouth", self.out(m))


def solve(plain, rig, lo, hi, co, skip=(), h=0.013, facing=None):
    """Bone heat on a plain closed shape (a field), taken over by the points co from the
    nearest place on it: (weights, bone names). Bones in `skip`, and sway bones, take no
    part. With their normals (`facing`), the nearest place that faces the same way: the
    side of a trouser leg can lie nearer the arm hanging beside it than the leg in it."""
    from mathutils.bvhtree import BVHTree
    ob = skin_of("plain", plain, lo, hi, h)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    # One shape only: the biggest.
    left, best = set(bm.verts), []
    while left:
        stack, isl = [left.pop()], []
        while stack:
            v = stack.pop()
            isl.append(v)
            for e in v.link_edges:
                o = e.other_vert(v)
                if o in left:
                    left.discard(o)
                    stack.append(o)
        if len(isl) > len(best):
            best = isl
    best = set(best)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v not in best], context='VERTS')
    bm.to_mesh(ob.data)
    bm.free()
    off = [b for b in rig.data.bones if b.use_deform and (b.name.startswith("sway.") or any(b.name.startswith(k) for k in skip))]
    for b in off:
        b.use_deform = False
    B.bind_auto(ob, rig)
    for b in off:
        b.use_deform = True
    names = [g.name for g in ob.vertex_groups]
    P = K.coords(ob.data)
    w = np.zeros((len(P), len(names)))
    for v in ob.data.vertices:
        for g in v.groups:
            w[v.index, g.group] = g.weight
    bare = w.sum(1) < 1e-4
    if bare.any():
        print("WEIGHTS", rig.name, "solver left", int(bare.sum()), "of", len(P))
        bn = [(names.index(b.name), arr(b.head_local), arr(b.tail_local)) for b in rig.data.bones if b.use_deform and b.name in names]
        d = np.stack([S.seg(P[bare], h_, t_)[0] for _, h_, t_ in bn], 1)
        w[np.nonzero(bare)[0], np.array([i for i, _, _ in bn])[np.argmin(d, 1)]] = 1.0
    w /= np.maximum(w.sum(1), 1e-9)[:, None]
    tri = [tuple(f.vertices) for f in ob.data.polygons]
    tree = BVHTree.FromPolygons([Vector(p) for p in P], tri)
    out = np.zeros((len(co), len(names)))
    for i, p in enumerate(co):
        q, _, f, near = tree.find_nearest(Vector(p))
        if facing is not None:
            n = Vector(facing[i])
            _, f, q = min(((d_ + 0.03 * (1.0 - n.dot(n_)), f_, q_) for q_, n_, f_, d_ in tree.find_nearest_range(Vector(p), near + 0.05)), key=lambda t: t[0])
        a, b, c = (P[k] for k in tri[f])
        v0, v1, v2 = b - a, c - a, np.array(q) - a
        d00, d01, d11, d20, d21 = v0 @ v0, v0 @ v1, v1 @ v1, v2 @ v0, v2 @ v1
        den = max(d00 * d11 - d01 * d01, 1e-18)
        y, z = (d11 * d20 - d01 * d21) / den, (d00 * d21 - d01 * d20) / den
        out[i] = w[tri[f][0]] * (1 - y - z) + w[tri[f][1]] * y + w[tri[f][2]] * z
    bpy.data.objects.remove(ob)
    return np.clip(out, 0.0, 1.0), names


def look(self, body, fine, out):
    """A quick look before any baking, at the fine version: K.look's views of a man, or a
    beast from four sides and three nearer to its eyes."""
    body.hide_render = True
    if "hips" in self.P:
        K.look(fine, body, out)
        return
    co = K.coords(fine.data)
    mid = 0.5 * (co.min(0) + co.max(0))
    size = float(length((co - mid)[:, :2]).max()) * 1.9
    face = np.mean([[-p[0], p[2], p[1]] for p in K.MARKERS.values()], 0) if K.MARKERS else mid
    sc = bpy.context.scene
    cam = K.link(bpy.data.objects.new("cam", bpy.data.cameras.new("cam")))
    sc.camera = cam
    cam.data.type = 'ORTHO'
    sun = K.link(bpy.data.objects.new("sun", bpy.data.lights.new("sun", 'SUN')))
    sun.data.energy, sun.data.angle = 3.0, 0.12
    sun.rotation_euler = (math.radians(42), 0, math.radians(38))
    w = sc.world = bpy.data.worlds.new("look")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.5, 0.55, 0.62, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 0.7
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    sc.cycles.samples, sc.cycles.max_bounces, sc.cycles.use_denoising = 14, 1, True
    sc.view_settings.view_transform = 'Standard'
    fine.hide_render = False
    for tag_, views, at, wide in (("body", ((0, 14), (40, 32), (90, 10), (200, 35)), mid, size), ("head", ((0, 8), (42, 20), (-60, -12)), 0.55 * face + 0.45 * mid, size * 0.46)):
        sc.render.resolution_x, sc.render.resolution_y = (900, 700) if tag_ == "body" else (760, 620)
        cam.data.ortho_scale = wide * (1.0 if tag_ == "body" else 1.0)
        for i, (turn, up) in enumerate(views):
            t, e = math.radians(turn), math.radians(up)
            d = V(math.sin(t) * math.cos(e), -math.cos(t) * math.cos(e), math.sin(e))
            cam.location = Vector(at + d * 8.0)
            cam.rotation_euler = (math.pi / 2 - e, 0, t)
            sc.render.filepath = "%s_%s%d.png" % (out, tag_, i)
            bpy.ops.render.render(write_still=True)


# ---------------------------------------------------------------- how cloth sits on a body

def wet_folds(seed, amp=0.006, tall=0.11, wide=0.034, cross=0.6):
    """Cloth clinging to what's under it: smooth, but for narrow rucks running down it that
    fork and die away, and here and there a few drawn across."""
    def fn(Q):
        W = Q + 0.030 * np.stack([noise(Q, 0.13, seed + 20 + k) for k in range(3)], 1)
        a = (1.0 - ridged(W, (wide, wide, tall), seed, 1)) ** 2.2 * step(-0.35, 0.25, noise(Q, 0.12, seed + 3))
        b = (1.0 - ridged(W, (wide * 2.2, wide * 2.2, wide * 0.75), seed + 9, 1)) ** 2.6 * step(0.0, 0.45, noise(Q, 0.10, seed + 6))
        return amp * (0.95 * a + cross * b - 0.10) + amp * 0.55 * noise(Q, 0.085, seed + 4)
    return fn


def arm_along(P, side, reach=0.10, inside=0.035):
    """fn(Q) -> (how far down the arm: 0 the shoulder, 1 the elbow, 2 the wrist; on it?)."""
    a, b, c = (arr(P[j + "." + side]) for j in ("shoulder", "elbow", "wrist"))
    sx = 1.0 if side == "L" else -1.0

    def fn(Q):
        d1, t1 = S.seg(Q, a, b)
        d2, t2 = S.seg(Q, b, c + (c - b) * 0.5)
        t = np.where(d1 < d2, t1, 1.0 + t2 * 1.5)
        on = (np.minimum(d1, d2) < reach) & (Q[:, 0] * sx > a[0] * sx - inside)
        return t, on
    return fn


def torn(Q, depth=0.05, size=0.045, seed=0):
    """How far a torn edge strays, round the limb."""
    q = Q * np.array([1.0, 1.0, 0.25])
    return depth * (noise(q, size, seed) * 0.8 + noise(q, size * 0.35, seed + 2) * 0.35)


# ---------------------------------------------------------------- the Drowned

def drowned_mats():
    return {
        "skin": D.skin("skin"),
        "gansey": D.wool("gansey", (0.105, 0.135, 0.205), (0.030, 0.040, 0.066)),
        "trousers": D.canvas("trousers", (0.205, 0.175, 0.140), (0.095, 0.082, 0.072)),
        "oilskin": D.oilskin("oilskin"),
        "boot": D.leather("boot"),
        "weed": D.wrack("weed"),
        "hair": D.hair("hair"),
        "barnacle": D.barnacle("barnacle"),
        "tooth": D.bone("tooth"),
        "maw": D.gore("maw"),
        "nail": D.plain("nail", (0.27, 0.235, 0.165), 0.36, dark=(0.10, 0.075, 0.055)),
        "net": D.plain("net", (0.185, 0.155, 0.100), 0.8, dark=(0.100, 0.088, 0.058)),
        "netting": D.canvas("netting", (0.165, 0.140, 0.095), (0.045, 0.042, 0.034), mud=0.3),
        "cork": D.plain("cork", (0.260, 0.215, 0.155), 0.85, dark=(0.135, 0.115, 0.085)),
    }


def boot(P, side, top):
    """A sea boot, as a field."""
    sx = 1.0 if side == "L" else -1.0
    an, to = arr(P["ankle." + side]), arr(P["toe." + side])
    kn = arr(P["knee." + side])

    def fn(Q):
        leg = an + (kn - an) * ((top - an[2]) / (kn[2] - an[2]))
        d = chain(Q, [leg + V(0, 0.010, 0), an + V(0, 0.008, 0.075), an + V(0, 0.004, -0.020)], [0.0640, 0.0580, 0.0555], 0.02)
        d = smin(d, chain(Q, [an + V(0, 0.016, -0.050), V((an[0] + to[0]) / 2, (an[1] + to[1]) / 2, 0.055), V(to[0], to[1] + 0.022, 0.046)], [0.0470, 0.0455, 0.0470], 0.02), 0.030)
        d = smin(d, ell(Q, V(to[0], to[1] + 0.020, 0.040), (0.0520, 0.0640, 0.0430)), 0.020)
        # Rucked at the ankle, a welt round the sole, its top cut off with a turned edge.
        d = d - 0.0060 * (1.0 - ridged(Q, (0.09, 0.09, 0.022), 3)) * bell(Q[:, 2] - 0.135, 0.055)
        d = smax(d, -(Q[:, 2] - 0.0), 0.004)
        r = np.abs(Q[:, 2] - 0.022)
        d = d - 0.0050 * step(0.010, 0.004, r)
        d = d - 0.0055 * step(0.013, 0.007, np.abs(Q[:, 2] - (top - 0.012)))
        return smax(d, Q[:, 2] - top, 0.003)
    lo, hi = np.array([an[0] - 0.09, to[1] - 0.06, 0.0]), np.array([an[0] + 0.09, an[1] + 0.10, top])
    return lambda Q: D.within(Q, lo, hi, fn, 0.03)


def scalp(sk, low=0.048, back=-0.050, bald=0.35, seed=1, thick=0.0030):
    """What hair is left, plastered down over the crown and the nape in strings, bald between."""
    def on(Q):
        q = sk.into(Q)
        a = np.arctan2(q[:, 0], -(q[:, 1] - 0.02))
        edge = np.interp(q[:, 1], (-0.080, -0.050, -0.010, 0.030, 0.090), (low + 0.034, low + 0.016, low - 0.012, back * 0.4, back))
        # It ends in points, each a string of wet hair.
        s_ = np.stack([a * 0.09, 0.10 * q[:, 2], 0.10 * q[:, 1]], 1)
        r = q[:, 2] - edge + 0.020 * noise(s_, 0.0060, seed) + 0.012 * noise(s_, 0.022, seed + 1)
        # Patches gone from the scalp.
        gone = noise(q * V(1, 0.60, 0.60), 0.050, seed + 5) + 0.40 * noise(s_, 0.0050, seed + 2)
        r = np.minimum(r, (0.60 - 1.1 * bald - gone) * 0.05)
        return np.where(length(q - V(0, 0.02, 0.02)) < 0.15, r * sk.k, -0.05)

    def stands(Q):
        q = sk.into(Q)
        a = np.arctan2(q[:, 0], -(q[:, 1] - 0.02))
        g = noise(np.stack([a * 0.09, q[:, 2] * 0.16 + 0.05 * np.abs(a), q[:, 1] * 0.1], 1), 0.0042, seed)
        return thick * (0.75 + 0.65 * g)
    return Wear("hair", on, stands, 0.0015)


def plastered(sk, seed=1, many=26, thick=0.0022):
    """A bald head with what strands are left stuck to it, wandering down from the crown."""
    rnd = random.Random(seed)
    lines = [(rnd.uniform(-math.pi, math.pi), rnd.uniform(-0.030, 0.060), rnd.uniform(0.0016, 0.0032), rnd.uniform(0, TAU_), rnd.uniform(0.10, 0.34)) for _ in range(many)]

    def on(Q):
        q = sk.into(Q)
        x, y = q[:, 0], q[:, 1] - 0.03
        a, rho = np.arctan2(x, -y), np.hypot(x, y)
        r = np.full(len(Q), -0.05)
        for a0, end, w, ph, wander in lines:
            if abs(a0) < 0.9:
                end = max(end, 0.030 + 0.030 * (w * 300 % 1.0))        # clear of the eyes
            z = q[:, 2]
            d = np.abs(np.mod(a - a0 - wander * np.sin(z * 38.0 + ph) + math.pi, TAU_) - math.pi) * rho
            r = np.maximum(r, np.minimum(w * step(end - 0.004, end + 0.030, z) - d, 0.05))
        r = np.minimum(r, z - (-0.045))
        return np.where(length(q - V(0, 0.02, 0.02)) < 0.15, r * sk.k, -0.05)
    return Wear("hair", on, thick, 0.0010)


def locks(c, sk, angles, seed, long_=(0.09, 0.17), wide=0.019, wave=0.35, mat="hair", tris=30):
    """Lank strings of hair from the crown, plastered down the skull and hanging past it."""
    rnd = random.Random(seed)
    out = []
    for ang in angles:
        o = np.array([math.sin(ang), -math.cos(ang), 0.0])
        z = rnd.uniform(0.050, 0.082)
        p0 = np.array([o[0] * 0.066, 0.02 + o[1] * 0.090, z])
        n = 9
        L = rnd.uniform(*long_)
        w0 = rnd.uniform(0.7, 1.3) * wide
        sw = rnd.uniform(-1, 1) * wave

        def flow(p, t, o=o, sw=sw):
            side = np.array([-o[1], o[0], 0.0])
            return np.array([0, 0, -1.0]) + o * 0.10 * (1 - t) + side * sw * math.sin(5.0 * t + sw * 4.0)
        pts, nrm = S.comb(sk.f, p0, flow, n, L / n, lambda t: 0.0030 + 0.003 * t, free=0.70)
        pts = np.array([sk.out(p) for p in pts])
        nrm = nrm @ sk.R.T
        v, f = S.lock_mesh(pts, nrm, lambda t: w0 * (0.55 + 1.3 * t - 1.75 * t ** 2.2), lambda t: 0.0042 * (1.0 - 0.6 * t), under=True)
        me = bpy.data.meshes.new("lock")
        me.from_pydata(v.tolist(), [], f)
        me.materials.append(c.M[mat])
        ob = K.link(bpy.data.objects.new("lock", me))
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        bm.to_mesh(me)
        bm.free()
        mask(ob)
        out.append(K.piece(ob, "hair", tris=tris, crease=math.radians(60.0)))
    return out


def wounds(spots, seed=0):
    """fn(Q) -> how far gone the skin is there: spots are (point, radius, how much)."""
    def fn(Q):
        w = np.zeros(len(Q))
        for p, r, k in spots:
            w = np.maximum(w, k * np.exp(-(length(Q - np.asarray(p, float)) / r) ** 2))
        return w
    return fn


def head_paint(sk):
    """fn(Q) -> multipliers for the face: dark in the sockets, livid round them, stained
    below the mouth and the nose."""
    def fn(Q):
        q = sk.into(Q)
        x = np.abs(q[:, 0])
        near = length(q - V(0, 0, -0.01)) < 0.2
        t = np.ones((len(Q), 3))

        def lay(k, c):
            nonlocal t
            k = np.clip(k * near, 0, 1)[:, None]
            t = t * (1 - k + k * np.asarray(c, float))
        e = np.sqrt(((x - 0.0315) / 0.021) ** 2 + ((q[:, 2] + 0.002) / 0.016) ** 2)
        lay(np.exp(-e ** 2) * step(-0.030, -0.045, q[:, 1]), (0.30, 0.24, 0.25))
        lay(0.8 * np.exp(-(e / 1.9) ** 2) * step(-0.030, -0.045, q[:, 1]), (0.62, 0.50, 0.56))
        m = np.sqrt((x / 0.034) ** 2 + ((q[:, 2] + 0.080) / 0.042) ** 2)
        lay(0.7 * np.exp(-(m / 1.15) ** 4) * step(-0.045, -0.060, q[:, 1]), (0.56, 0.38, 0.35))
        run = noise(np.stack([q[:, 0], q[:, 1] * 0, q[:, 2] * 0.12], 1), 0.006, 4)
        lay(0.6 * step(0.1, 0.6, run) * step(-0.050, -0.075, q[:, 2]) * step(0.040, 0.020, x) * step(-0.030, -0.050, q[:, 1]), (0.35, 0.16, 0.14))
        return t
    return fn


def face_marks(sk):
    """Which faces are teeth, and which the inside of the mouth."""
    def fn(mid):
        q = sk.into(mid)
        near = length(q - V(0, 0, -0.06)) < 0.12
        lu, ll = D.lips(sk.g)
        xq = np.stack([np.abs(q[:, 0]), q[:, 1], q[:, 2]], 1)
        # Between the lips, and behind them.
        zu = np.interp(xq[:, 0], [p[0] for p in lu], [p[2] for p in lu]) - 0.0010
        zl = np.interp(xq[:, 0], [p[0] for p in ll], [p[2] for p in ll]) + 0.0015
        yf = np.interp(xq[:, 0], [p[0] for p in lu], [p[1] for p in lu]) + 0.0015
        yf = np.maximum(yf, -0.0800 + 0.5 * np.abs(q[:, 2] - 0.5 * (zu + zl)) * 0.0)
        mouth = near & (xq[:, 0] < 0.0275) & (q[:, 2] < zu) & (q[:, 2] > zl) & (q[:, 1] > np.minimum(yf, -0.05) - 0.02) & (q[:, 1] < 0.05)
        t = D.teeth(q / V(sk.g.get("wide", 1.0), 1, 1), sk.g)
        return [("maw", mouth & (t > 0.0006)), ("tooth", near & (t <= 0.0006))]
    return fn


def build_drowned(variant="a"):
    """The Drowned: the horde's rank and file. A fisherman the sea kept and sent back: wasted,
    grey-green, slack-jawed, in what is left of his working clothes. Three looks on one
    skeleton, sharing every clip:
      a  drowned    a torn navy gansey, trousers gone at one knee, one sea boot left
      b  drowned_b  sou'wester and a long oilskin coat hanging in strips
      c  drowned_c  bare to the waist, ribs showing, a trawl net and wrack draped on him"""
    name = {"a": "drowned", "b": "drowned_b", "c": "drowned_c"}[variant]
    P = B.humanoid_joints(B.DROWNED_P)
    c = Creature(name, P)
    c.M = drowned_mats()
    hz, kz = P["hips"].z, P["knee.L"].z
    up, nk = arr(P["upper"]), arr(P["neck"])
    build = {"flesh": 0.55, "bone": 1.2, "ribs": 1.35 if variant == "c" else 0.8, "belly": -1.1, "hips": 0.90, "leg": 0.84, "arm": 0.88, "chest": 1.05, "waist": 1.12, "foot": 1.02}
    man = D.body_field(P, build)
    g = {"a": {"gape": 0.34, "nose": 0.75, "gone": (2, 9, 12)}, "b": {"gape": 0.22, "nose": 1.0, "drop": 0.006, "jut": 0.006, "gone": (5, 8)},
         "c": {"gape": 0.42, "drop": 0.012, "jut": 0.014, "nose": 0.10, "gaunt": 1.35, "gone": (3, 6, 13)}}[variant]
    sk = Skull((0, -0.0144, 1.543), 0.99, 0.05, {"a": 0.06, "b": -0.04, "c": -0.09}[variant], g=g)
    hands = [D.Hand(P, s, 1.0, 1.10, 0.75, 0.55 if s == "L" else 0.75, 0.014) for s, _ in SIDES]

    def flesh(Q):
        d = man(Q)
        d = smin(d, D.within(Q, (-0.10, -0.14, 1.36), (0.10, 0.13, 1.70), sk.field), 0.014)
        for h in hands:
            d = smin(d, D.within(Q, h.lo, h.hi, h.field, 0.02), 0.010)
        return d
    arms = {s: arm_along(P, s) for s, _ in SIDES}

    def sleeves(Q, ends, body):
        """How far inside a jersey's edge: `body` over the trunk, and down each arm as far as
        `ends` (arm_along's measure)."""
        r = body
        for s, _ in SIDES:
            t, on = arms[s](Q)
            r = np.where(on, (ends[s] - t) * 0.27 + torn(Q, 0.030, 0.030, 3 if s == "L" else 8), r)
        return r
    wears, solids = [], [("skin", flesh)]
    folds = {"trousers": wet_folds(2, 0.0070, 0.13, 0.036), "gansey": wet_folds(5, 0.0060, 0.10, 0.034), "coat": wet_folds(7, 0.0085, 0.15, 0.046)}
    # At the knees, the elbows and the waist cloth gathers across.
    def gather(Q, zs, amp=0.005, w=0.05):
        r = (1.0 - ridged(Q + 0.012 * noise(Q, 0.05, 3)[:, None], (0.085, 0.085, 0.022), 12, 1)) ** 1.6
        return amp * r * sum(bell(Q[:, 2] - z, w) for z in zs)
    low = {"a": {"L": 0.24, "R": kz - 0.015}, "b": {"L": 0.24, "R": 0.22}, "c": {"L": kz + 0.105, "R": kz - 0.15}}[variant]
    paws = [(arr(P["hand." + s]), arr(P["fingers." + s]) * 1.0 + (arr(P["fingers." + s]) - arr(P["hand." + s])) * 0.6, arr(P["wrist." + s]), arr(P["thumb." + s])) for s, _ in SIDES]

    def off_hands(Q):
        return np.min([np.minimum(S.seg(Q, a, b)[0] - 0.062, S.seg(Q, w + (t - w) * 0.55, t)[0] - 0.050) for a, b, w, t in paws], 0)

    def legs_on(Q):
        cut = np.where(Q[:, 0] > 0, low["L"], low["R"])
        r = np.minimum(Q[:, 2] - cut - torn(Q, 0.055, 0.040, 1), hz + (0.085 if variant != "c" else 0.055) - Q[:, 2] + torn(Q, 0.018, 0.05, 6))
        # Only what's on the legs and the hips: not a hand hanging beside them.
        q = np.stack([np.abs(Q[:, 0]), Q[:, 1], Q[:, 2]], 1)
        hj, kn, an = (arr(P[j + ".L"]) for j in ("hip", "knee", "ankle"))
        near = np.min([S.seg(q, hj, kn)[0], S.seg(q, kn, an)[0], S.seg(q, V(0, 0, hz), V(0.06, 0, hz + 0.10))[0] - 0.05], 0)
        return np.minimum(r, 0.112 - near)
    wears.append(Wear("trousers", legs_on, lambda Q: 0.0095 + folds["trousers"](Q) + gather(Q, (kz + 0.02, 0.33, hz - 0.10)), over=flesh))
    if variant == "a":
        solids_boots = ("L",)
        ends = {"L": 1.52, "R": 0.62}
        holes = [(V(-0.080, -0.090, 1.075), 0.042, 0.060), (V(0.120, -0.040, 1.310), 0.034, 0.040), (V(0.050, 0.100, 1.120), 0.050, 0.075), (V(-0.105, -0.04, 0.955), 0.030, 0.034)]

        def on(Q):
            body = np.minimum(Q[:, 2] - (hz - 0.045) - torn(Q, 0.030, 0.055, 4), nk[2] + 0.022 - Q[:, 2] - 0.55 * np.maximum(0.0, -Q[:, 1] - 0.0))
            r = np.minimum(sleeves(Q, ends, body), off_hands(Q))
            # Holes torn in it.
            for p, a, b in holes:
                q = (Q - p) / V(a, 0.05, b)
                r = np.minimum(r, (length(q) - 1.0 + 0.55 * noise(Q, 0.018, 7) + 0.25 * noise(Q, 0.007, 9)) * min(a, b))
            return r

        def thick(Q):
            t = 0.0105 + folds["gansey"](Q) + gather(Q, (P["elbow.L"].z, hz + 0.07, P["spine"].z), 0.0045)
            t = t + 0.0050 * step(0.020, 0.010, np.abs(Q[:, 2] - nk[2] - 0.004)) * (np.abs(Q[:, 0]) < 0.10)
            return t
        wears.append(Wear("gansey", on, thick))
    if variant == "b":
        solids_boots = ("L", "R")

        def vest(Q):
            return np.minimum(np.minimum(np.minimum(Q[:, 2] - (hz - 0.02), nk[2] + 0.02 - Q[:, 2]), 0.30 - np.abs(Q[:, 0]) * 2.0), off_hands(Q))
        wears.append(Wear("gansey", vest, lambda Q: 0.0070 + folds["gansey"](Q) * 0.7))
        ends = {"L": 1.86, "R": 1.72}

        def skirt(Q):
            z = Q[:, 2]
            rx = np.interp(z, (hz - 0.20, hz - 0.08, hz + 0.05, hz + 0.15), (0.186, 0.172, 0.142, 0.124))
            ry = np.interp(z, (hz - 0.20, hz - 0.08, hz + 0.05, hz + 0.15), (0.142, 0.130, 0.108, 0.094))
            r = np.sqrt((Q[:, 0] / rx) ** 2 + ((Q[:, 1] - 0.010) / ry) ** 2)
            d = (r - 1.0) * np.minimum(rx, ry)
            return smax(smax(d, hz - 0.185 - z + torn(Q, 0.02, 0.05, 3), 0.004), z - hz - 0.15, 0.02)

        def coat_on(Q):
            # It hangs open down the front.
            open_ = np.abs(Q[:, 0] + 0.014 * noise(Q * V(0, 0, 1), 0.07, 5)) - np.interp(Q[:, 2], (hz - 0.2, P["chest"].z, nk[2]), (0.055, 0.022, 0.034))
            r = np.where(Q[:, 1] < 0.0, open_, 0.05)
            r = np.minimum(np.minimum(r, Q[:, 2] - (hz - 0.21)), nk[2] + 0.050 - Q[:, 2])
            return np.minimum(sleeves(Q, ends, r), off_hands(Q))

        class Coat(Wear):
            def field(self, Q, d):
                k = D.within(Q, (-0.2, -0.16, hz - 0.2), (0.2, 0.17, hz + 0.16), skirt, 0.03)
                return smax(smin(d - self.thick(Q), k - folds["coat"](Q), 0.03), -self.on(Q), 0.003)

        def thick(Q):
            t = 0.0150 + folds["coat"](Q) + gather(Q, (P["elbow.L"].z, P["spine"].z), 0.0055)
            # A collar turned up round the neck, the storm flaps' edges.
            t = t + 0.0110 * step(nk[2] - 0.030, nk[2] - 0.004, Q[:, 2]) * (np.abs(Q[:, 0]) < 0.13)
            return t
        wears.append(Coat("oilskin", coat_on, thick))
    if variant == "c":
        solids_boots = ()
    for s in solids_boots:
        solids.append(("boot", boot(P, s, 0.315 if s == "L" else 0.290), 0.0))
    if variant == "b":
        wears += souwester_on(sk)
    else:
        wears.append(scalp(sk, seed=1 if variant == "a" else 6, low=0.040 if variant == "a" else 0.052, bald=0.22 if variant == "a" else 0.55))
    # Where the skin has gone, where weed has hold, where the water has wrinkled it.
    gone = {"a": [((-0.232, 0.0, 1.16), 0.055, 0.9), ((-0.105, -0.05, 0.33), 0.060, 0.75), (sk.out((0.050, -0.045, -0.050)), 0.026, 0.8)],
            "b": [(sk.out((-0.048, -0.050, -0.030)), 0.024, 0.9), ((0.300, -0.01, 0.78), 0.05, 0.6)],
            "c": [((0.085, -0.080, 1.115), 0.060, 1.0), ((-0.070, 0.080, 1.21), 0.075, 0.85), ((-0.250, 0.02, 1.05), 0.050, 0.8), ((0.100, -0.05, 0.36), 0.075, 0.8),
                  (sk.out((0.045, -0.045, -0.055)), 0.030, 0.95), (sk.out((-0.03, -0.045, 0.075)), 0.030, 0.6)]}[variant]
    raw = wounds(gone)

    def masks(Q):
        weed = 0.40 * step(0.42, 0.02, Q[:, 2]) + 0.36 * step(0.35, 0.9, noise(Q, 0.13, 7)) + 0.20 * step(up[2] - 0.05, up[2] + 0.06, Q[:, 2]) * step(0.05, 0.14, np.abs(Q[:, 0]))
        wr = np.max([step(0.09, 0.02, length(Q - arr(P["hand." + s]))) for s, _ in SIDES] + [step(0.13, 0.03, Q[:, 2])], 0)
        near_face = step(0.16, 0.10, length(Q - sk.o))
        return np.stack([raw(Q) + 0.10 * noise(Q, 0.05, 3), weed * (1.0 - 0.7 * near_face), wr * np.where(Q[:, 2] < 0.2, 0.40, 0.75)], 1)
    face = head_paint(sk)

    def tints(Q):
        t = face(Q)
        # The blood has settled in the hands and the feet; the belly has gone green.
        k = np.max([step(0.20, 0.05, length(Q - arr(P["fingers." + s]))) for s, _ in SIDES] + [step(0.34, 0.03, Q[:, 2])], 0)[:, None]
        t = t * (1 - k + k * np.array([0.60, 0.52, 0.60]))
        k = (0.55 * np.exp(-(length((Q - arr(P["spine"]) - V(0, -0.06, -0.02)) / V(0.13, 0.12, 0.13))) ** 2))[:, None]
        return t * (1 - k + k * np.array([0.74, 0.86, 0.60]))

    def close(Q):
        return (length(Q - sk.o - V(0, 0.01, -0.02)) < 0.150) | np.any([((Q > h.lo) & (Q < h.hi)).all(1) for h in hands], 0)
    marks0 = face_marks(sk)

    def marks(mid):
        nail = np.max([h.nails(mid) for h in hands], 0) > 0.5
        return marks0(mid) + [("nail", nail)]

    def spare(Q):
        face_ = step(0.155, 0.10, length(Q - sk.o - V(0, -0.03, -0.03)))
        hd = np.max([step(0.03, 0.0, np.maximum(h.lo - Q, Q - h.hi).max(1)) for h in hands], 0)
        bend = np.max([bell(length(Q - arr(P[j + "." + s])), 0.06) for s, _ in SIDES for j in ("elbow", "knee", "shoulder")], 0)
        return 1.0 - np.maximum(np.maximum(0.62 * face_, 0.66 * hd), 0.35 * bend)
    parts_of = lambda m: "skin" if (np.linalg.norm(np.array(m) - sk.o) < 0.15 and m.z > 1.42) or min((np.linalg.norm(np.array(m) - h.K) for h in hands)) < 0.12 else "coat"
    c.at = None
    c.body(solids, wears, V(-0.42, -0.25, -0.01), V(0.42, 0.20, 1.72), 0.0036, {"a": 4300, "b": 3300, "c": 4900}[variant], close, (masks, tints), marks, spare, parts_of=parts_of,
           detail=lambda Q: 0.0011 * fbm(Q, 0.020, 5))
    # Barnacles, baked into what they grow on.
    spots = {"a": [((-0.6, 0.35, 1.42), P["shoulder.R"]), ((0.55, -0.4, 0.5), P["knee.L"]), ((0.1, 0.6, 1.3), P["upper"] + Vector((0.06, 0, -0.05)))],
             "b": [((-0.5, 0.5, 1.4), P["shoulder.R"]), ((0.6, 0.2, 1.1), P["elbow.L"]), ((-0.4, -0.5, 0.2), P["ankle.R"] + Vector((0, 0, 0.12)))],
             "c": [((0.6, 0.3, 1.45), P["shoulder.L"]), ((-0.5, 0.5, 1.2), P["chest"] + Vector((-0.08, 0, 0.02))), ((-0.6, -0.3, 0.9), P["elbow.R"] + Vector((0, 0, -0.1))),
                   ((0.3, -0.6, 0.3), P["knee.L"] + Vector((0, 0, -0.12)))]}[variant]
    grown = c.barnacles([(Vector(a), Vector(b)) for a, b in spots], seed=len(name) + ord(variant), size=0.0105)
    C = c.on
    S_ = {}
    for key, ang in (("fl", 0.7), ("fr", -0.7), ("bl", 2.45), ("br", -2.45)):
        x, y = math.sin(ang) * 0.17, -math.cos(ang) * 0.125 + 0.01
        S_["tail_" + key] = c.hang("tail_" + key, "hips", [(x, y, hz - 0.1), (x * 1.1, y * 1.1, kz + 0.13), (x * 1.15, y * 1.15, kz - 0.1)])
    nape = sk.out((0, 0.108, 0.020))
    S_["nape"] = c.hang("nape", "head", [nape, nape + V(0, 0.045, -0.135)])
    S_["wrack_l"] = c.hang("wrack_l", "chest", [P["upper"] + Vector((0.11, -0.125, -0.03)), P["upper"] + Vector((0.11, -0.14, -0.36))])
    S_["wrack_r"] = c.hang("wrack_r", "chest", [P["upper"] + Vector((-0.09, 0.125, -0.03)), P["upper"] + Vector((-0.09, 0.14, -0.4))])
    if variant == "c":
        # A trawl net still drawn tight round him, high on one side.
        grown += trawl(lambda a, z, lift: C(a, z, lift, rmax=0.19), lambda a: 1.020 + 0.060 * math.sin(a), 0.225, c.M["net"])
    c.make_rig(B.HUMANOID_BONES)
    c.bake_in(grown)

    def is_head(Q):
        dh, db = sk.field(Q), man(Q)
        return np.where((Q[:, 2] > nk[2] - 0.02) & (length(Q - sk.o) < 0.24), step(-0.010, 0.016, db - dh), 0.0)
    c.bind_man(man, is_head, hands)
    sk.marks()
    tails = (("fl", 0.7), ("fr", -0.7), ("bl", 2.45), ("br", -2.45))

    def frond(top, L, chain_, bones, out, seed, wide=0.05):
        o = Vector(out).normalized()
        p, n = c.at(Vector(top) + o * 0.6, Vector(top) - o * 0.2)
        c.add(c.frond(p + o * 0.006, L, o, seed, wide, lean=o * -0.08), chain_=S_[chain_], body=bones, lead=0.3)

    def knee_flaps(z, side="R"):
        for k, yy in enumerate((-1, 1)):
            x = P["knee." + side].x
            p, n = c.at(Vector((x, yy * 0.6, z)), Vector((x, 0, z)))
            t = c.rag([p + Vector((-0.040, -yy * 0.006, 0)), p + Vector((0, yy * 0.004, 0)), p + Vector((0.040, -yy * 0.006, 0))], 0.13, "trousers", out=(0, yy, 0), seed=k + 5, waves=1.2,
                      fold=0.009, flare=0.014, taper=0.30, tear=0.5, rips=1, thick=0.005, tris=34)
            B.lp_bind(t, c.rig, ["thigh." + side, "shin." + side])
            c.parts.append(t)
    if variant == "a":
        for k, (key, ang) in enumerate(tails):
            L = (0.21, 0.13, 0.17, 0.27)[k]
            o = (math.sin(ang), -math.cos(ang), 0)
            c.add(c.rag(c.line(ang, 0.42, hz - 0.025, 4, 0.002), L, "gansey", out=o, seed=k, waves=1.6, fold=0.012, flare=-0.008, taper=0.18, tear=0.45, tris=60), chain_=S_["tail_" + key], body=["hips"], lead=0.5)
        knee_flaps(kz + 0.005)
        frond(P["upper"] + Vector((0.11, -0.118, -0.015)), 0.36, "wrack_l", ["chest"], (0, -1, 0), 1)
        frond(P["upper"] + Vector((0.15, -0.105, -0.03)), 0.22, "wrack_l", ["chest"], (0.4, -1, 0), 2, 0.036)
        frond(P["upper"] + Vector((-0.09, 0.118, -0.01)), 0.42, "wrack_r", ["chest"], (0, 1, 0), 3)
        for o in locks(c, sk, (-2.7, -2.2, -1.75, -1.35, -0.85, 0.55, 1.2, 1.6, 2.1, 2.6), 3):
            c.add(o, bone="head")
    if variant == "b":
        for k, (key, ang) in enumerate(tails):
            half = 0.70 if abs(ang) < 1.5 else 0.68
            L = (0.47, 0.37, 0.52, 0.41)[k]
            o = (math.sin(ang), -math.cos(ang), 0)
            c.add(c.rag(c.line(ang, half, hz - 0.145, 6, 0.0015), L, "oilskin", out=o, seed=k + 1, waves=2.2, fold=0.020, flare=0.040, taper=0.06, tear=0.30, rips=3, thick=0.007, tris=130, grown=0.45), chain_=S_["tail_" + key], body=["hips"], lead=0.45)
        for side, sx in SIDES:
            w0 = P["wrist." + side] + Vector((sx * 0.030, 0.0, 0.05))
            c.add(c.rag([w0 + Vector((-sx * 0.012, -0.034, 0)), w0, w0 + Vector((-sx * 0.012, 0.034, 0))], 0.12, "oilskin", out=(sx, 0, 0), seed=20 + int(sx), waves=1.0, fold=0.008, flare=0.012, taper=0.3, tear=0.5, tris=34), bone="forearm." + side)
        frond(P["upper"] + Vector((-0.08, 0.13, -0.02)), 0.40, "wrack_r", ["chest"], (0, 1, 0), 4)
        frond(P["upper"] + Vector((0.12, -0.135, -0.03)), 0.26, "wrack_l", ["chest"], (0, -1, 0), 6, 0.042)
        for o in locks(c, sk, (-1.5, -1.15, 1.35, 1.75), 9, long_=(0.10, 0.17)):
            c.add(o, bone="head")
        for o in locks(c, sk, (-2.7, 2.6, 3.1), 14, long_=(0.20, 0.26)):
            c.add(o, chain_=S_["nape"], body=["head"], lead=0.5)
    if variant == "c":
        for k, (key, ang) in enumerate(tails):
            o = Vector((math.sin(ang), -math.cos(ang), 0))
            if key in ("fl", "br"):
                L = 0.42 if key == "fl" else 0.54
                c.add(c.rag(c.line(ang, 0.62, hz + 0.035, 5, 0.006), L, "netting", out=o, seed=k + 3, waves=2.6, fold=0.022, flare=0.030, taper=0.22, tear=0.42, rips=3, thick=0.007, tris=110), chain_=S_["tail_" + key], body=["hips"], lead=0.5)
                for j in (-1, 1):
                    q0, q1 = C(ang + 0.42 * j - 0.08, hz + 0.035, 0.018), C(ang + 0.42 * j + 0.08, hz + 0.030, 0.018)
                    c.add(K.piece(cork((q0 + q1) / 2, q1 - q0, 0.0150, 0.058, c.M["cork"]), "kit", tris=70, crease=math.radians(60)), bone="hips")
            else:
                p = C(ang, hz + 0.03, 0.010)
                c.add(c.frond(p, 0.44 if key == "fr" else 0.34, o, k + 10, 0.06), chain_=S_["tail_" + key], body=["hips"], lead=0.3)
        frond(P["upper"] + Vector((0.10, -0.1, 0.035)), 0.34, "wrack_l", ["chest"], (0, -1, 0), 21)
        frond(P["upper"] + Vector((-0.1, 0.105, -0.01)), 0.44, "wrack_r", ["chest"], (0, 1, 0), 22)
        knee_flaps(kz + 0.125, "L")
        for o in locks(c, sk, (-2.8, -2.3, -1.6, 1.5, 2.0, 2.5, 3.0), 11, long_=(0.12, 0.24)):
            c.add(o, bone="head")
    c.finish()


def souwester_on(sk):
    """A sou'wester pulled down on the head: a round crown in gores, a band, and a brim short
    in front that turns down at the sides and runs long over the neck behind."""
    def crown(Q):
        q = sk.into(Q)
        z = q[:, 2] + 0.16 * (q[:, 1] - 0.02)
        d = ell(q, (0, 0.021, 0.036), (0.0985, 0.1190, 0.1010))
        a = np.arctan2(q[:, 0], q[:, 1] - 0.02)
        seam = np.abs(np.sin(a * 2.0 + 0.8))
        d = d + 0.0026 * np.exp(-(seam / 0.09) ** 2) - 0.0060 * (1.0 - ridged(q, (0.09, 0.09, 0.030), 6, 1)) ** 2 + 0.0030 * noise(q, 0.05, 2)
        d = smax(d, 0.0320 - z, 0.004)
        band = smax(ell(q, (0, 0.021, 0.036), (0.1005, 0.1210, 0.1030)), np.abs(z - 0.0400) - 0.0070, 0.002)
        return smin(d, band, 0.002) * sk.k

    def brim(Q):
        q = sk.into(Q)
        x, y = q[:, 0], q[:, 1] - 0.021
        e = (np.sqrt((x / 0.0975) ** 2 + (y / 0.1180) ** 2) - 1.0) * 0.106
        a = np.abs(np.arctan2(x, -y))       # 0 in front, pi behind
        L = np.interp(a, (0.0, 0.7, 1.6, 2.3, math.pi), (0.044, 0.042, 0.034, 0.062, 0.088))
        k = np.interp(a, (0.0, 0.7, 1.6, 2.3, math.pi), (0.12, 0.30, 0.62, 0.80, 0.85))
        z = 0.0365 - 0.16 * y - k * np.maximum(e, 0.0) * (1.15 - 1.6 * np.maximum(e, 0.0)) + 0.0050 * np.sin(np.arctan2(x, -y) * 4.0 + 1.0) * np.clip(e / 0.05, 0, 1)
        d = np.abs(q[:, 2] - z) / np.sqrt(1.0 + k * k) - 0.0040
        rim = e - L - 0.006 * noise(np.stack([a, a * 0, np.sign(x)], 1), 0.30, 4) - 0.004 * np.maximum(0, noise(q, 0.012, 8))
        d = smax(d, rim, 0.003)
        # A turned hem round its edge, and rows of stitching.
        d = d - 0.0012 * step(0.008, 0.004, np.abs(e - L + 0.005)) * (d < 0.004)
        return smax(d, -0.012 - e, 0.003) * sk.k

    class Hat(Wear):
        def field(self, Q, d):
            return D.within(Q, sk.o - 0.18, sk.o + V(0.18, 0.24, 0.17), lambda q: np.minimum(crown(q), brim(q)), 0.02)
    return [Hat("oilskin", None, 0.0)]


# ---------------------------------------------------------------- the Bloated

def build_bloated():
    """The Bloated Dead: a drowned man swollen tight with seawater and gas. A belly that hangs
    over what is left of his trousers, its skin stretched and split and mapped with veins, the
    chest and neck run together in rolls, the small head sunk between heaped shoulders; a torn
    oilskin still on one shoulder and arm, barnacles on the other, wrack hung on him. It swells
    and bursts."""
    name = "bloated"
    P = B.humanoid_joints(B.BLOATED_P)
    c = Creature(name, P, 1536)
    c.M = drowned_mats()
    c.M["skin"] = D.skin("skin", pale=(0.610, 0.590, 0.490), grey=(0.420, 0.420, 0.335), livid=(0.335, 0.205, 0.290), vein=(0.150, 0.100, 0.165), veins=1.5, blotch=1.4, wet=0.34)
    hz, kz = P["hips"].z, P["knee.L"].z
    up, nk, ch, sp, hp = (arr(P[j]) for j in ("upper", "neck", "chest", "spine", "hips"))
    sh, el, wr = (arr(P[j + ".L"]) for j in ("shoulder", "elbow", "wrist"))
    hj, kn, an = (arr(P[j + ".L"]) for j in ("hip", "knee", "ankle"))
    base = D.body_field(P, {"flesh": 1.35, "bone": 0.12, "ribs": 0.0, "chest": 1.62, "waist": 1.95, "hips": 1.66, "arm": 2.15, "leg": 1.62, "foot": 1.32, "neck": 1.9, "belly": 0.0})
    bc = sp + V(0, -0.115, -0.045)

    def belly(Q):
        w = Q[:, 2] - bc[2]
        q = np.stack([Q[:, 0], np.where(w < 0, Q[:, 1] - 0.10 * w, Q[:, 1] - 0.24 * w), bc[2] + np.where(w < 0, w / 1.26, w / 1.02)], 1)
        d = ell(q, bc, (0.292, 0.250, 0.250))
        # The navel turned out, a crease from it down, and slack folds low on the bag.
        d = smin(d, ell(Q, bc + V(0.004, -0.250, -0.065), (0.019, 0.015, 0.016)), 0.022)
        d = D.groove(Q, d, [bc + V(-0.010, -0.264, -0.060), bc + V(0.004, -0.268, -0.055), bc + V(0.018, -0.264, -0.060)], 0.0045, 0.0050)
        d = D.groove(Q, d, [bc + V(0.0, -0.265, -0.095), bc + V(0.003, -0.235, -0.200), bc + V(0.0, -0.170, -0.270)], 0.018, 0.0085)
        return d

    def trunk(Q, big=True):
        d = D.within(Q, (0, -0.24, hp[2] - 0.20), (0.36, 0.26, nk[2] + 0.13), base.torso, 0.08)
        d = smin(d, D.within(Q, (0, -0.30, 0), (hj[0] + 0.18, 0.20, hj[2] + 0.12), base.leg, 0.08), 0.045)
        if big:
            d = smin(d, belly(Q), 0.016)
        # Rolls: the breasts hung on the belly, two at each flank, three down the back.
        q = Q + V(0, 0, 1) * (0.30 * np.maximum(0.0, ch[2] + 0.02 - Q[:, 2]))[:, None]
        d = smin(d, ell(q, ch + V(0.112, -0.128, -0.005), (0.118, 0.088, 0.092)), 0.014)
        d = smin(d, ell(Q, ch + V(0.112, -0.206, -0.055), (0.012, 0.012, 0.011)), 0.012)
        d = smin(d, ell(Q, sp + V(0.140, 0.045, 0.045), (0.098, 0.150, 0.058)), 0.012)
        d = smin(d, ell(Q, sp + V(0.145, 0.040, -0.065), (0.102, 0.160, 0.062)), 0.012)
        d = smin(d, ell(Q, ch + V(0.105, 0.125, 0.030), (0.130, 0.080, 0.072)), 0.014)
        d = smin(d, ell(Q, ch + V(0.105, 0.120, -0.085), (0.130, 0.080, 0.060)), 0.012)
        # Shoulders heaped up round the neck, and the neck itself in rolls.
        d = smin(d, chain(Q, [up + V(0.02, 0.080, 0.045), up + V(0.12, 0.060, 0.045), sh + V(-0.02, 0.010, 0.010)], [0.100, 0.092, 0.094], 0.02), 0.030)
        d = smin(d, ell(Q, nk + V(0, -0.060, -0.040), (0.142, 0.112, 0.056)), 0.013)
        d = smin(d, ell(Q, nk + V(0, -0.082, 0.014), (0.108, 0.088, 0.040)), 0.012)
        d = smin(d, ell(Q, nk + V(0, 0.040, 0.030), (0.098, 0.072, 0.040)), 0.012)
        return d

    def limbs(Q):
        d = D.within(Q, (sh[0] - 0.12, -0.16, wr[2] - 0.06), (wr[0] + 0.12, 0.18, sh[2] + 0.13), base.arm, 0.04)
        # The forearm blown up like a glove, pinched at the elbow and the wrist.
        m = el + (wr - el) * 0.42
        d = smin(d, ell(Q, m, (0.076, 0.080, 0.112), D.frame(wr - el)), 0.018)
        return smin(d, ell(Q, sh + (el - sh) * 0.45 + V(0.012, 0.010, 0), (0.082, 0.086, 0.135), D.frame(el - sh)), 0.022)

    def beside(Q, arm_=None):
        """How far each point is from his arms and hands, which hang against his sides."""
        d = limbs(D.mirrored(Q)) if arm_ is None else arm_
        return np.min([d] + [D.within(Q, h.lo, h.hi, h.field, 0.07) for h in hands], 0)

    def room(Q):
        """The gap there has to be between them and the rest of him: none in the armpit, more
        where there's a sleeve. (Run together, a sheet of skin follows the arm when it lifts.)"""
        low = step(sh[2] - 0.17, sh[2] - 0.29, Q[:, 2])
        sleeve = step(0.0, -0.05, Q[:, 0]) * step(el[2] - 0.16, el[2] - 0.10, Q[:, 2])
        return -0.08 + low * (0.103 + 0.030 * sleeve)

    def plain(Q):
        q = D.mirrored(Q)
        k = 0.0035 + 0.032 * step(sh[2] - 0.150, sh[2] - 0.045, q[:, 2])
        arm_ = limbs(q)
        return smin(smax(trunk(q), room(Q) - beside(Q, arm_), 0.045), arm_, k)

    gash = [bc + V(0.085, -0.225, 0.085), bc + V(0.108, -0.232, 0.0), bc + V(0.098, -0.222, -0.095), bc + V(0.070, -0.195, -0.170)]

    def man(Q):
        d = plain(Q)
        # The belly split open down one side, its edges curled.
        r, t = D.line_dist(Q, gash)
        w = np.sin(np.pi * np.clip(t, 0.02, 0.98)) ** 0.7 * (1.0 + 0.35 * noise(Q, 0.04, 3))
        d = d + w * (0.0165 * np.exp(-(r / 0.017) ** 2) - 0.0060 * np.exp(-((r - 0.033) / 0.010) ** 2))
        d = d - 0.0085 * noise(Q, 0.150, 4) * step(0.45, 0.60, Q[:, 2])
        # Stretched skin puckers along the folds; dimples of fat.
        return d - 0.0022 * noise(Q, 0.034, 6) - 0.0010 * noise(Q, 0.014, 8)
    sk = Skull((0, -0.0395, 1.4065), 1.02, 0.02, 0.05, g={"gape": 0.26, "drop": 0.012, "jut": 0.004, "fat": 1.0, "wide": 1.07, "nose": 0.85, "gaunt": 0.0, "brow": 0.8, "gone": (2, 7, 11, 14)})
    hands = [D.Hand(P, s, 1.22, 0.92, -0.55, 0.50, 0.007, 0.13) for s, _ in SIDES]

    def flesh(Q):
        d = man(Q)
        d = smin(d, D.within(Q, sk.o - V(0.12, 0.13, 0.16), sk.o + V(0.12, 0.15, 0.16), sk.field), 0.012)
        for h in hands:
            d = smin(d, D.within(Q, h.lo, h.hi, h.field, 0.02), 0.014)
        return d
    arms = {s: arm_along(P, s, 0.135, 0.075) for s, _ in SIDES}
    folds = {"trousers": wet_folds(3, 0.0085, 0.13, 0.044), "coat": wet_folds(8, 0.0105, 0.13, 0.050)}
    paw = [arr(P["hand." + s]) for s, _ in SIDES]

    def legs_on(Q):
        q = np.stack([np.abs(Q[:, 0]), Q[:, 1], Q[:, 2]], 1)
        near = np.min([S.seg(q, hj, kn)[0], S.seg(q, kn, an)[0], S.seg(q, V(0, 0.02, hz), V(0.10, 0.02, hz))[0] - 0.05], 0)
        cut = np.where(Q[:, 0] > 0, kz - 0.075, 0.235)
        r = np.minimum(Q[:, 2] - cut - torn(Q, 0.105, 0.046, 2), hz + 0.055 + 0.35 * Q[:, 1] - Q[:, 2])
        return np.minimum(np.minimum(r, 0.185 - near), beside(Q) - room(Q) + 0.007)

    def legs_only(Q):
        """What the trousers go on: not the belly, which hangs outside them."""
        q = D.mirrored(Q)
        return D.within(q, (0, -0.30, 0), (hj[0] + 0.20, 0.24, hj[2] + 0.16), lambda p: smin(base.leg(p), base.torso(p), 0.045), 0.05)

    def coat_on(Q):
        x, y, z = Q[:, 0], Q[:, 1], Q[:, 2]
        side = np.maximum(-x - 0.015 + torn(Q, 0.040, 0.055, 5), y - 0.085)
        high = np.interp(y, (-0.20, -0.02, 0.08), (up[2] - 0.030, up[2] + 0.050, nk[2] + 0.025))
        r = np.minimum(np.minimum(z - (ch[2] - 0.075) - torn(Q, 0.085, 0.060, 6), high - z + torn(Q * V(1, 1, 0), 0.040, 0.050, 11)), side)
        r = np.minimum(r, length(Q - sk.o - V(0, 0, 0.02)) - 0.135)
        t, on = arms["R"](Q)
        q = D.mirrored(Q)
        on &= (limbs(q) < trunk(q)) | (z > sh[2] - 0.20)
        r = np.where(on, (1.34 - t) * 0.30 + torn(Q, 0.040, 0.045, 9), r)
        # The left shoulder is bare.
        return np.minimum(r, sh[0] - 0.085 - x + torn(Q, 0.050, 0.055, 3))

    def coat_thick(Q):
        t = 0.0150 + folds["coat"](Q) + 0.0055 * (1.0 - ridged(Q + 0.012 * noise(Q, 0.05, 3)[:, None], (0.095, 0.095, 0.026), 12, 1)) ** 1.6 * bell(Q[:, 2] - el[2], 0.10)
        return t
    wears = [Wear("trousers", legs_on, lambda Q: 0.0120 + folds["trousers"](Q), over=legs_only), Wear("oilskin", coat_on, coat_thick),
             plastered(sk, 4)]
    # Split where the belly is tightest, slipped on the arm, gone from the shin.
    spots = wounds([((0.395, -0.05, 0.80), 0.065, 0.9), ((-0.19, -0.08, 0.20), 0.070, 0.85), (ch + V(-0.125, -0.21, 0.0), 0.05, 0.75), (sk.out((0.055, -0.03, -0.055)), 0.03, 0.8),
                    (sp + V(0.20, 0.15, 0.0), 0.07, 0.9)])

    def raw(Q):
        r, t = D.line_dist(Q, gash)
        wide = 0.030 * np.sin(np.pi * np.clip(t, 0.02, 0.98)) ** 0.7
        return np.maximum(spots(Q), 1.05 * np.exp(-(r / wide) ** 2))

    def masks(Q):
        weed = 0.42 * step(0.40, 0.02, Q[:, 2]) + 0.40 * step(0.30, 0.9, noise(Q, 0.16, 7)) + 0.30 * step(up[2] - 0.05, up[2] + 0.09, Q[:, 2]) * step(0.05, 0.20, Q[:, 0])
        wr_ = np.max([step(0.12, 0.03, length(Q - p)) for p in paw] + [step(0.13, 0.03, Q[:, 2]) * 0.5], 0)
        return np.stack([raw(Q) + 0.08 * noise(Q, 0.06, 3), weed * (1.0 - 0.8 * step(0.17, 0.11, length(Q - sk.o))), wr_ * 0.8], 1)
    face = head_paint(sk)

    def tints(Q):
        t = face(Q)

        def lay(k, col):
            nonlocal t
            k = np.clip(k, 0, 1)[:, None]
            t = t * (1 - k + k * np.asarray(col, float))
        lay(np.max([step(0.24, 0.06, length(Q - p + V(0, 0, 0.05))) for p in paw] + [step(0.30, 0.03, Q[:, 2])], 0), (0.58, 0.50, 0.60))
        # The belly's drum-tight front is paler, near see-through; the blood lies along its underside.
        f_ = step(-0.16, -0.34, Q[:, 1])
        lay(0.8 * f_ * step(0.70, 0.86, Q[:, 2]) * step(1.02, 0.92, Q[:, 2]), (1.22, 1.20, 0.98))
        lay(0.75 * step(0.72, 0.56, Q[:, 2]) * step(-0.06, -0.16, Q[:, 1]), (0.72, 0.50, 0.66))
        return t

    def close(Q):
        return (length(Q - sk.o - V(0, 0.01, -0.02)) < 0.150) | np.any([((Q > h.lo) & (Q < h.hi)).all(1) for h in hands], 0)
    marks0 = face_marks(sk)

    def marks(mid):
        return marks0(mid) + [("nail", np.max([h.nails(mid) for h in hands], 0) > 0.5)]

    def spare(Q):
        face_ = step(0.165, 0.10, length(Q - sk.o - V(0, -0.03, -0.03)))
        hd = np.max([step(0.03, 0.0, np.maximum(h.lo - Q, Q - h.hi).max(1)) for h in hands], 0)
        return 1.0 - np.maximum(0.62 * face_, 0.55 * hd)
    parts_of = lambda m: "skin" if np.linalg.norm(np.array(m) - sk.o) < 0.16 or min((np.linalg.norm(np.array(m) - h.K) for h in hands)) < 0.13 else "coat"
    lo, hi = V(-0.56, -0.44, -0.01), V(0.56, 0.32, 1.60)
    c.body([("skin", flesh)], wears, lo, hi, 0.0046, 5600, close, (masks, tints), marks, spare, parts_of=parts_of, detail=lambda Q: 0.0010 * fbm(Q, 0.018, 5))
    mid = P["chest"]
    spots_ = [(mid + Vector((0.5, -0.1, 0.25)), P["shoulder.L"]), (mid + Vector((0.3, 0.6, 0.2)), P["upper"] + Vector((0.12, 0, -0.02))), (mid + Vector((0.6, 0.2, -0.1)), P["elbow.L"] + Vector((0, 0, 0.10))),
              (mid + Vector((0.2, -0.7, 0.0)), P["chest"] + Vector((0.17, 0, 0.05))), (mid + Vector((-0.2, 0.7, -0.2)), P["spine"] + Vector((-0.1, 0, 0.0))), (mid + Vector((0.5, -0.5, -0.4)), P["hips"] + Vector((0.16, 0, 0.1)))]
    grown = c.barnacles(spots_, seed=5, size=0.017, many=(8, 13))
    at = c.at
    c.bake_in(grown)
    # Sway bones where the game has always had them.
    S_ = {}
    axis = Vector((0, 0.02, P["chest"].z - 0.03))
    for key, ang in (("coat_b", 2.95), ("coat_r", -2.25)):
        o = Vector((math.sin(ang), -math.cos(ang), 0))
        p, n = at(axis + o * 1.5, axis)
        S_[key] = c.hang(key, "spine", [p + o * 0.02 + Vector((0, 0, -0.06)), p + o * 0.05 + Vector((0, 0, -0.3)), p + o * 0.06 + Vector((0, 0, -0.54))])
    e_ = P["elbow.R"] + Vector((-0.09, 0.02, 0.0))
    S_["sleeve"] = c.hang("sleeve", "upper_arm.R", [e_ + Vector((0, 0, -0.03)), e_ + Vector((-0.01, 0, -0.27))])
    wrack = {}
    for key, bone, frm, to, L in (("wrack_1", "upper_arm.L", P["shoulder.L"] + Vector((0.8, -0.1, 0.02)), P["shoulder.L"] + Vector((0, 0, -0.02)), 0.5),
                                  ("wrack_2", "chest", P["upper"] + Vector((0.16, 1.0, -0.04)), P["upper"] + Vector((0.16, 0, -0.04)), 0.62),
                                  ("wrack_3", "spine", P["spine"] + Vector((-0.1, -1.0, -0.17)), P["spine"] + Vector((-0.1, 0, -0.17)), 0.4)):
        p, n = at(frm, to)
        o = Vector((frm.x - to.x, frm.y - to.y, 0)).normalized()
        p = p + o * 0.010
        wrack[key] = (p, o, L, bone)
        S_[key] = c.hang(key, bone, [p + Vector((0, 0, -0.04)), p + o * 0.02 + Vector((0, 0, -L * 0.52)), p + o * 0.02 + Vector((0, 0, -L))] if L > 0.45 else [p + Vector((0, 0, -0.04)), p + o * 0.02 + Vector((0, 0, -L))])
    c.make_rig(B.HUMANOID_BONES)

    def is_head(Q):
        return np.where(Q[:, 2] > sk.o[2] - 0.17, step(-0.012, 0.014, man(Q) - sk.field(Q)), 0.0) * (length(Q - sk.o) < 0.24)
    c.bind_man(plain, is_head, hands, lo, hi, cut=1.7, h=0.0125)
    sk.marks()
    # The oilskin's torn skirts, its sleeve, the trouser legs' ends.
    c.add(c.rag(c.line(2.85, 0.70, ch[2] - 0.055, 7, 0.004, (0, 0.02), 0.40), 0.50, "oilskin", out=(math.sin(2.95), -math.cos(2.95), 0), seed=2, waves=3.0, fold=0.022, flare=0.035, taper=0.08, tear=0.45, rips=3, thick=0.008, tris=170, grown=0.4), chain_=S_["coat_b"], body=["spine", "chest"], lead=0.5)
    c.add(c.rag(c.line(-2.15, 0.42, ch[2] - 0.045, 5, 0.006, (0, 0.02), 0.40), 0.40, "oilskin", out=(math.sin(-2.25), -math.cos(-2.25), 0), seed=3, waves=2.0, fold=0.020, flare=0.040, taper=0.12, tear=0.45, rips=2, thick=0.008, tris=110, grown=0.4), chain_=S_["coat_r"], body=["spine", "chest"], lead=0.5)
    q0 = P["elbow.R"].lerp(P["wrist.R"], 0.20)
    ring = [q0 + Vector((-0.062, -0.062, 0.0)), q0 + Vector((-0.090, 0.0, 0.0)), q0 + Vector((-0.062, 0.062, 0.0))]
    c.add(c.rag(ring, 0.27, "oilskin", out=(-1, 0, 0), seed=9, waves=1.6, fold=0.018, flare=0.028, taper=0.25, tear=0.5, rips=2, thick=0.008, tris=80), chain_=S_["sleeve"], body=["upper_arm.R"], lead=0.45)
    for k, key in enumerate(("wrack_1", "wrack_2", "wrack_3")):
        p, o, L, bone = wrack[key]
        sd = o.cross(Vector((0, 0, 1)))
        for j, (dx, dl, w) in enumerate(((0.0, 1.0, 0.075), (0.070, 0.7, 0.055), (-0.055, 0.55, 0.045))):
            c.add(c.frond(p + sd * dx + o * 0.004 * j, L * dl, o, k * 3 + j, w, tris=60), chain_=S_[key], body=[bone], lead=0.3)
    for o in locks(c, sk, (-2.8, -2.4, -1.9, -1.45, 1.3, 1.75, 2.2, 2.6, 3.05), 5, long_=(0.12, 0.22), wide=0.0085, tris=24):
        c.add(o, bone="head")
    c.finish()


# ---------------------------------------------------------------- the Smotherer

def build_smotherer():
    """The Smotherer: seven feet of it, all bone. A cage of ribs over a pinched waist, arms
    that hang past its knees and end in long black fingers, a long face with the jaw dropped
    open, under a mane of wrack and hair that hangs to its waist. Fish-belly white, going
    blue-black toward the hands and feet. It climbs the tower and wraps itself over the
    lantern."""
    name = "smotherer"
    P = B.humanoid_joints(B.SMOTHERER_P)
    c = Creature(name, P, 1536)
    c.M = drowned_mats()
    c.M["skin"] = D.skin("skin", pale=(0.700, 0.715, 0.665), grey=(0.505, 0.545, 0.530), livid=(0.335, 0.330, 0.435), vein=(0.110, 0.115, 0.210), veins=1.5, blotch=0.8, wet=0.36)
    c.M["shroud"] = D.canvas("shroud", (0.245, 0.225, 0.180), (0.105, 0.100, 0.085), mud=0.5)
    c.M["mane"] = D.wrack("mane", (0.165, 0.160, 0.075), (0.070, 0.080, 0.045), 0.36)
    hz, kz = P["hips"].z, P["knee.L"].z
    up, nk, ch, sp, hp = (arr(P[j]) for j in ("upper", "neck", "chest", "spine", "hips"))
    man = D.body_field(P, {"flesh": 0.16, "bone": 1.7, "ribs": 2.1, "chest": 1.02, "waist": 0.80, "hips": 0.84, "arm": 0.74, "leg": 0.62, "foot": 0.98, "neck": 0.70, "belly": -1.9, "knobs": 1.32})
    sk = Skull((0, -0.0185, 1.755), 1.0, 0.10, 0.05, 0.0, {"gape": 0.52, "drop": 0.022, "jut": 0.014, "nose": 0.0, "gaunt": 1.9, "brow": 1.25, "wide": 0.92, "ears": 0.0, "gone": (4, 11)}, long_=1.28)
    hands = [D.Hand(P, s, 1.0, 3.35, 1.0, 0.42, 0.026, 0.085) for s, _ in SIDES]

    def flesh(Q):
        d = man(Q)
        d = smin(d, D.within(Q, sk.o - V(0.11, 0.13, 0.22), sk.o + V(0.11, 0.15, 0.15), sk.field), 0.012)
        for h in hands:
            d = smin(d, D.within(Q, h.lo, h.hi, h.field, 0.02), 0.009)
        return d
    folds = wet_folds(4, 0.0075, 0.12, 0.034)
    paws = [(arr(P["wrist." + s]), arr(P["hand." + s]), arr(P["fingers." + s])) for s, _ in SIDES]

    def wrap(Q):
        # Sailcloth wound round the hips and falling from them.
        z = Q[:, 2]
        rx = np.interp(z, (hz - 0.17, hz - 0.05, hz + 0.05), (0.132, 0.138, 0.112))
        ry = np.interp(z, (hz - 0.17, hz - 0.05, hz + 0.05), (0.102, 0.100, 0.082))
        d = (np.sqrt((Q[:, 0] / rx) ** 2 + ((Q[:, 1] - 0.008) / ry) ** 2) - 1.0) * np.minimum(rx, ry)
        return smax(smax(d, hz - 0.155 - z + torn(Q, 0.03, 0.05, 3), 0.004), z - hz - 0.075, 0.02)

    class Shroud(Wear):
        def field(self, Q, d):
            k = D.within(Q, (-0.16, -0.13, hz - 0.2), (0.16, 0.14, hz + 0.10), wrap, 0.03)
            r = np.minimum(np.minimum(Q[:, 2] - (hz - 0.17), hz + 0.055 + torn(Q, 0.02, 0.06, 2) + 0.06 * np.sin(np.arctan2(Q[:, 0], -Q[:, 1])) - Q[:, 2]), 0.17 - np.abs(Q[:, 0]))
            t = 0.0090 + folds(Q) + 0.0045 * (1.0 - ridged(Q + 0.010 * noise(Q, 0.05, 3)[:, None], (0.12, 0.12, 0.024), 9, 1)) ** 1.6
            return smax(smin(d - t, k - folds(Q), 0.025), -r, 0.003)
    wears = [Shroud("shroud", None, 0.0), scalp(sk, seed=9, low=0.062, back=-0.085, bald=0.34, thick=0.0060)]
    raw = wounds([(ch + V(-0.09, -0.06, -0.02), 0.055, 0.95), ((0.100, -0.04, 0.70), 0.060, 0.8), ((-0.262, -0.020, 1.225), 0.047, 0.85), (up + V(0.07, 0.10, -0.08), 0.07, 0.95), (sk.out((-0.045, -0.045, -0.050)), 0.028, 0.9)])

    def dark(Q):
        """How far the blue-black has crept up from the hands and the feet."""
        n = 0.10 * noise(Q * V(1, 1, 0.45), 0.055, 6)
        k = step(0.42, 0.10, Q[:, 2] + n)
        for w, h_, f_ in paws:
            e = w + (w - h_) * 1.9
            _, t = S.seg(Q, e, h_)
            near = length(Q - (e + (h_ - e) * t[:, None])) < 0.09
            k = np.where(near, np.maximum(k, step(0.10, 0.75, t + n)), k)
            k = np.where(np.min([D.line_dist(Q, h.thumb[0])[0] for h in hands], 0) < 0.030, 1.0, k)
            k = np.where(((Q - h_) @ ((h_ - w) / np.linalg.norm(h_ - w)) > 0) & (np.abs(Q[:, 0]) > 0.22) & (Q[:, 2] < h_[2] + 0.02), 1.0, k)
        return k

    def masks(Q):
        weed = 0.30 * step(0.35, 0.02, Q[:, 2]) + 0.34 * step(0.35, 0.9, noise(Q, 0.14, 7)) + 0.26 * step(up[2] - 0.06, up[2] + 0.06, Q[:, 2])
        k = dark(Q)
        return np.stack([raw(Q) + 0.10 * noise(Q, 0.05, 3), weed * (1.0 - 0.8 * step(0.20, 0.13, length(Q - sk.o + V(0, 0, 0.03)))), 0.55 * k], 1)
    face = head_paint(sk)

    def tints(Q):
        k = (0.96 * dark(Q))[:, None]
        return face(Q) * (1 - k + k * np.array([0.155, 0.175, 0.225]))

    def close(Q):
        return (length(Q - sk.o - V(0, 0.01, -0.04)) < 0.175) | np.any([((Q > h.lo) & (Q < h.hi)).all(1) for h in hands], 0)
    marks0 = face_marks(sk)

    def marks(mid):
        return marks0(mid) + [("nail", np.max([h.nails(mid) for h in hands], 0) > 0.5)]

    def spare(Q):
        face_ = step(0.18, 0.11, length(Q - sk.o - V(0, -0.03, -0.05)))
        hd = np.max([step(0.03, 0.0, np.maximum(h.lo - Q, Q - h.hi).max(1)) for h in hands], 0)
        rib = step(sp[2] - 0.02, ch[2] - 0.10, Q[:, 2]) * step(up[2] + 0.10, up[2] + 0.02, Q[:, 2]) * (np.abs(Q[:, 0]) < 0.20)
        return 1.0 - np.maximum(np.maximum(0.62 * face_, 0.60 * hd), 0.30 * rib)
    parts_of = lambda m: "skin" if np.linalg.norm(np.array(m) - sk.o + np.array([0, 0, 0.03])) < 0.18 or min((np.linalg.norm(np.array(m) - h.K) for h in hands)) < 0.10 else "coat"
    lo, hi = V(-0.44, -0.27, -0.01), V(0.44, 0.22, 1.93)
    c.body([("skin", flesh)], wears, lo, hi, 0.0036, 6000, close, (masks, tints), marks, spare, parts_of=parts_of, detail=lambda Q: 0.0010 * fbm(Q, 0.018, 5))
    C, dims = B.head_frame(P, B.SMOTHERER_P["head"])
    a, b, cc = dims[0] * 0.85, dims[1], dims[2] * 1.25
    C = C + Vector((0, -0.03, 0.02))
    c.bake_in(c.barnacles([(P["upper"] + Vector((0.5, 0.6, 0.1)), P["shoulder.L"]), (P["chest"] + Vector((-0.5, 0.5, 0.0)), P["chest"] + Vector((-0.06, 0, 0))), (P["hips"] + Vector((-0.5, -0.5, 0.0)), P["hips"] + Vector((-0.08, 0, 0.02))),
                           (P["knee.R"] + Vector((-0.5, -0.4, 0.1)), P["knee.R"])], seed=8, size=0.0115))
    S_ = {}
    S_["hair_back"] = c.hang("hair_back", "head", [C + Vector((0, b * 1.1, cc * 0.2)), Vector((0, 0.145, P["upper"].z - 0.02)), Vector((0, 0.15, P["chest"].z - 0.05)), Vector((0, 0.145, P["spine"].z - 0.08))])
    for side, sx in (("l", 1), ("r", -1)):
        S_["hair_" + side] = c.hang("hair_" + side, "head", [C + Vector((sx * a * 1.0, 0.0, cc * 0.1)), Vector((sx * 0.105, -0.075, P["upper"].z - 0.04)), Vector((sx * 0.11, -0.1, P["chest"].z - 0.08))])
    rags = (("rag_f", 0.15, 0.56), ("rag_b", 3.0, 0.66), ("rag_l", 1.6, 0.36), ("rag_r", -1.7, 0.44))
    for key, ang, L in rags:
        o = Vector((math.sin(ang), -math.cos(ang), 0))
        p = P["hips"] + Vector((o.x * 0.135, o.y * 0.105 + 0.008, -0.13))
        S_[key] = c.hang(key, "hips", [p, p + o * 0.02 + Vector((0, 0, -L * 0.5)), p + o * 0.03 + Vector((0, 0, -L))] if L > 0.5 else [p, p + o * 0.02 + Vector((0, 0, -L))])
    c.make_rig(B.HUMANOID_BONES)

    def is_head(Q):
        return np.where((Q[:, 2] > nk[2] - 0.04) & (length(Q - sk.o) < 0.28), step(-0.010, 0.014, man(Q) - sk.field(Q)), 0.0)
    c.bind_man(man, is_head, hands, lo, hi)
    sk.marks()
    # The mane: down the back in long torn fronds and strings of hair, over each shoulder,
    # and across the brow.
    for k, (x, L, w) in enumerate(((0.0, 0.88, 0.120), (-0.065, 0.66, 0.085), (0.070, 0.74, 0.090), (-0.030, 0.52, 0.075), (0.035, 0.60, 0.070))):
        root = sk.out((x * 0.7, 0.050 - abs(x) * 0.3, 0.106 + 0.004 * (k % 2) - abs(x) * 0.12))
        c.add(c.frond(root, L + 0.05, (x * 1.5, 1, 0.0), k + 1, w, lean=(x * 0.9, 0.045 + 0.01 * k, 0), mat="mane", tris=104 if k == 0 else 76, over=0.074), chain_=S_["hair_back"], body=["head"], lead=0.4)
    for side, sx in (("l", 1), ("r", -1)):
        for j, (ang, L) in enumerate(((1.15, 0.42), (1.6, 0.56), (2.1, 0.50))):
            o = Vector((sx * math.sin(ang), -math.cos(ang), 0))
            root = sk.out((o.x * 0.034, 0.02 + o.y * 0.050, 0.104 + 0.004 * j))
            c.add(c.frond(root, L + 0.04, o, 10 + j + (sx > 0) * 5, 0.066, lean=(sx * 0.02, -0.10 if j == 0 else 0.03, 0), mat="mane", tris=58, over=0.056), chain_=S_["hair_" + side], body=["head"], lead=0.4)
    for o in locks(c, sk, (-2.9, -2.5, -2.0, 2.0, 2.4, 2.8), 6, long_=(0.42, 0.62), wide=0.022, mat="hair", tris=36):
        c.add(o, chain_=S_["hair_back"], body=["head"], lead=0.4)
    for side, sx in (("l", 1), ("r", -1)):
        for o in locks(c, sk, (sx * 1.0, sx * 1.35, sx * 1.75), 21 + (sx > 0), long_=(0.28, 0.42), wide=0.020, mat="hair", tris=32):
            c.add(o, chain_=S_["hair_" + side], body=["head"], lead=0.4)
    for o in locks(c, sk, (-0.75, 0.55), 30, long_=(0.09, 0.14), wide=0.014, mat="hair", tris=24):
        c.add(o, bone="head")
    # The shroud's rags.
    for k, (key, ang, L) in enumerate(rags):
        o = Vector((math.sin(ang), -math.cos(ang), 0))
        c.add(c.rag(c.line(ang, 0.80 if L > 0.5 else 0.42, hz - 0.135, 5, 0.002, rmax=0.2), L, "shroud", out=o, seed=k + 4, waves=2.6 if L > 0.5 else 1.4, fold=0.018, flare=0.010, taper=0.30 if L > 0.5 else 0.45, tear=0.45, rips=3, thick=0.006,
                    tris=130 if L > 0.5 else 60, grown=0.35), chain_=S_[key], body=["hips"], lead=0.45)
    c.finish()


# ---------------------------------------------------------------- the Armoured Crab

def build_crab():
    """The Armoured Crab: a shore crab the size of a rowing boat. A broad domed back, widest
    ahead of the middle and toothed down both shoulders, marked by the grooves all crabs
    carry, beaded, scabbed with barnacles and worm tubes and hung with wrack; the iron of a
    harpoon somebody once put in it still standing there, its rope trailing. Six plated legs.
    On its right a crusher claw as big as its body's front, on its left a small quick one."""
    name = "crab"
    P = {"body_h": Vector((0, 0.35, 0.58)), "body_t": Vector((0, -0.35, 0.58))}
    bones = [("body", "body_h", "body_t", None)]
    for side, s in SIDES:
        for i in range(3):
            P[f"hip{i}{side}"] = Vector((s * 0.6, -0.28 + 0.3 * i, 0.5))
            P[f"knee{i}{side}"] = Vector((s * 1.0, -0.34 + 0.34 * i, 0.78))
            P[f"tip{i}{side}"] = Vector((s * 1.38, -0.42 + 0.4 * i, 0.02))
            bones += [(f"leg{i}.{side}", f"hip{i}{side}", f"knee{i}{side}", "body"),
                      (f"leg{i}.{side}.tip", f"knee{i}{side}", f"tip{i}{side}", f"leg{i}.{side}")]
    P["arm0R"], P["arm1R"], P["clawR"] = Vector((-0.5, -0.45, 0.55)), Vector((-0.78, -0.92, 0.62)), Vector((-0.74, -1.5, 0.6))
    P["arm0L"], P["arm1L"], P["clawL"] = Vector((0.5, -0.45, 0.55)), Vector((0.66, -0.82, 0.55)), Vector((0.62, -1.08, 0.5))
    for side in ("L", "R"):
        bones += [(f"claw_arm.{side}", f"arm0{side}", f"arm1{side}", "body"), (f"claw.{side}", f"arm1{side}", f"claw{side}", f"claw_arm.{side}")]
    c = Creature(name, P, 1536)
    c.M = {
        "shell": D.shell("shell"),
        "under": D.shell("under", (0.450, 0.360, 0.245), (0.255, 0.165, 0.115), (0.600, 0.510, 0.375), (0.265, 0.245, 0.145), 0.50, 0.8, 0.6),
        "claw": D.shell("claw", (0.300, 0.148, 0.088), (0.130, 0.074, 0.060), (0.560, 0.390, 0.255), (0.170, 0.155, 0.085), 0.36, 0.9, 0.7),
        "tips": D.plain("tips", (0.070, 0.056, 0.052), 0.24, dark=(0.022, 0.018, 0.020), grain=40.0, deep=0.002),
        "tooth": D.bone("tooth", (0.600, 0.520, 0.390)),
        "joint": D.plain("joint", (0.370, 0.215, 0.150), 0.35, dark=(0.190, 0.090, 0.070)),
        "maw": D.gore("maw"),
        "eye": D.plain("eye", (0.024, 0.022, 0.026), 0.09, deep=0.0),
        "rust": D.plain("rust", (0.215, 0.118, 0.070), 0.80, dark=(0.080, 0.054, 0.046), grain=70.0, deep=0.004),
        "pole": D.plain("pole", (0.250, 0.205, 0.150), 0.80, dark=(0.110, 0.090, 0.068), grain=50.0, deep=0.003),
        "rope": D.plain("rope", (0.300, 0.265, 0.185), 0.85, dark=(0.135, 0.120, 0.085), grain=90.0, deep=0.003),
        "bristle": D.plain("bristle", (0.170, 0.115, 0.062), 0.60),
        "barnacle": D.barnacle("barnacle"),
        "weed": D.wrack("weed"),
    }
    # The outline from above: how far out each point is, 1 at the rim.
    def outline(ax, y):
        yy = y - 0.02
        v = np.where(yy < 0, yy / (0.84 + 0.16 * np.minimum(1.0, ax / 0.86 * 1.35)), yy) / 0.66
        return ax / (0.86 * np.where(v < 0, 1.0 + 0.12 * np.minimum(1.0, -v * 1.5), 1.0 - 0.30 * np.minimum(v, 1.0) ** 2)), v

    def top(x, y):
        u, v = outline(np.array([abs(float(x))]), np.array([float(y)]))
        return V(x, y, 0.62 + 0.265 * math.sqrt(max(0.0, 1.0 - math.hypot(u[0], v[0]) ** 2.8)))
    line = lambda *q: [top(x, y) for x, y in q]
    # The grooves, and the swellings between them (each: x, y, how wide, how high).
    cuts = [(line((0, 0.03), (0.13, 0.02), (0.24, -0.07), (0.38, -0.20), (0.55, -0.29), (0.74, -0.30)), 0.026, 0.026), (line((0.09, -0.46), (0.17, -0.34), (0.24, -0.20), (0.25, -0.08)), 0.020, 0.015),
            (line((0.13, 0.02), (0.20, 0.14), (0.16, 0.27), (0.17, 0.42)), 0.022, 0.018), (line((0.26, -0.06), (0.40, 0.02), (0.55, 0.00), (0.72, -0.06)), 0.020, 0.012), (line((0.0, 0.30), (0.10, 0.31), (0.16, 0.27)), 0.018, 0.012)]
    lumps = ((0.0, -0.18, 0.13, 0.030), (0.15, -0.30, 0.09, 0.022), (0.36, -0.36, 0.10, 0.022), (0.50, -0.12, 0.13, 0.030), (0.42, 0.20, 0.17, 0.034), (0.66, 0.12, 0.13, 0.024), (0.0, 0.16, 0.11, 0.030), (0.07, 0.40, 0.08, 0.014))
    teeth_ = []
    for k in range(5):
        a = math.radians(26 + 15 * k)
        rim = V(math.sin(a) * 0.93, -math.cos(a) * 0.60 + 0.02, 0.625)
        o = V(math.sin(a) * 0.75, -math.cos(a) - 0.35, 0.16)
        o /= np.linalg.norm(o)
        L = (0.150, 0.150, 0.160, 0.175, 0.225)[k]
        teeth_.append(([rim - o * 0.12, rim + o * L * 0.36, rim + o * L + V(-0.012, -0.030, 0.026)], np.cross(o, V(0, 0, 1))))
    stalk = [V(0.160, -0.440, 0.660), V(0.180, -0.520, 0.790), V(0.207, -0.588, 0.950)]
    ball = V(0.210, -0.605, 1.008)

    def body(Q):
        q = np.stack([np.abs(Q[:, 0]), Q[:, 1], Q[:, 2]], 1)
        u, v = outline(q[:, 0], q[:, 1])
        z = Q[:, 2] - 0.62
        h = np.where(z > 0, 0.265, 0.15)
        w = z / h
        rho = np.sqrt(u * u + v * v)
        d = (rho ** 2.8 + w * w - 1.0) / np.sqrt((2.8 * rho ** 1.8 / 0.74) ** 2 + (2.0 * w / h) ** 2 + 0.4)
        over_ = step(-0.02, 0.05, z)
        for x0, y0, r, up in lumps:
            d = d - up * np.exp(-((q[:, 0] - x0) ** 2 + (Q[:, 1] - y0) ** 2) / (r * r)) * over_
        for pts, wide, deep in cuts:
            d = D.groove(q, d, pts, wide, deep, (0.0, 0.25))
        # The hard rim, scalloped, and its teeth.
        rim = smax((rho - 1.045 - 0.012 * np.sin(np.arctan2(u, -v) * 23.0)) * 0.70, np.abs(z + 0.004) - 0.024, 0.014)
        d = smin(d, rim, 0.024)
        for pts, side in teeth_:
            d = smin(d, D.within(q, np.min(pts, 0) - 0.10, np.max(pts, 0) + 0.10, lambda p, pts=pts, side=side: D.limb(p, pts, (0.106, 0.070, 0.006), (0.060, 0.038, 0.006), side, 0.0, 1.7), 0.03), 0.014)
        for x in (0.0, 0.082):
            d = smin(d, D.limb(q, [V(x, -0.46, 0.635), V(x * 1.05, -0.565, 0.625), V(x * 1.10, -0.640, 0.612)], (0.052, 0.036, 0.005), (0.040, 0.024, 0.005), (1, 0, 0)), 0.014)
        # The sockets the eyes stand in; a bite long healed out of the left rim.
        d = smax(d, -ell(q, V(0.180, -0.575, 0.690), (0.066, 0.085, 0.066)), 0.014)
        d = smax(d, -ell(Q, V(0.935, 0.120, 0.66), (0.085, 0.090, 0.12)), 0.012)
        for a, b in (((0.30, -0.08), (0.42, -0.02)), ((0.30, -0.08), (0.22, 0.02)), ((0.30, -0.08), (0.33, -0.20))):
            m = (0.5 * (a[0] + b[0]) + 0.012, 0.5 * (a[1] + b[1]) - 0.012)
            d = D.groove(Q, d, line(a, m, b), 0.0075, 0.012, (0.0, 0.5))
        # Uneven all over, and beaded with tubercles: bigger toward the front and the rim.
        d = d - over_ * (0.0085 * noise(Q, 0.17, 4) + (0.0070 + 0.0050 * step(0.0, -0.45, Q[:, 1]) + 0.004 * step(0.70, 0.95, rho)) * np.clip(noise(Q, 0.036, 11), 0.0, 1.0) ** 1.4)
        # Underneath: plates between the legs, the tail tucked up, the mouth's two shutters.
        b = ell(Q, V(0, 0.0, 0.47), (0.74, 0.56, 0.15))
        for i in range(3):
            hp = arr(P[f"hip{i}L"])
            b = smin(b, D.limb(q, [V(0.16, hp[1] * 0.8 + 0.02, 0.415), hp + V(-0.10, 0, -0.045), hp + V(0.02, 0, 0.0)], (0.105, 0.120, 0.098), (0.070, 0.090, 0.085), (0, 1, 0)), 0.012)
        for j in range(5):
            b = smin(b, ell(Q, V(0, 0.545 - 0.095 * j, 0.440 - 0.034 * min(j, 2)), (0.215 - 0.034 * j, 0.070, 0.052)), 0.007)
        b = smin(b, ell(Q, V(0, -0.330, 0.500), (0.50, 0.225, 0.125)), 0.03)
        # Cheeks beaded in rows, the frame of the mouth, its two shutters and what works them.
        b = b - 0.0070 * np.clip(noise(Q, (0.060, 0.050, 0.026), 14), 0, 1) - 0.007 * noise(Q, 0.12, 15)
        b = D.groove(q, b, [V(0.150, -0.560, 0.575), V(0.162, -0.545, 0.470), V(0.120, -0.480, 0.385)], 0.012, 0.016)
        b = D.groove(q, b, [V(0.200, -0.560, 0.560), V(0.330, -0.500, 0.500), V(0.430, -0.380, 0.440)], 0.011, 0.012)
        m = D.limb(q, [V(0.074, -0.545, 0.560), V(0.072, -0.566, 0.490), V(0.058, -0.545, 0.415), V(0.040, -0.500, 0.375)], (0.060, 0.063, 0.050, 0.028), (0.026, 0.034, 0.032, 0.022), (1, 0, 0), 0.01, 3.0)
        m = D.groove(q, m, [V(0.010, -0.605, 0.478), V(0.070, -0.612, 0.466), V(0.135, -0.590, 0.480)], 0.007, 0.012, (0, 0))
        m = smin(m, D.limb(q, [V(0.140, -0.555, 0.440), V(0.146, -0.572, 0.520), V(0.122, -0.606, 0.578), V(0.070, -0.620, 0.580), V(0.030, -0.622, 0.550)], (0.022, 0.024, 0.023, 0.018, 0.007), (0.020, 0.022, 0.020, 0.016, 0.007), (1, 0, 0)), 0.006)
        b = np.minimum(b, m)
        d = smin(d, b, 0.022)
        # The eyes.
        e = D.limb(q, stalk, (0.060, 0.036, 0.047), (0.054, 0.034, 0.046), (1, 0, 0), 0.03)
        e = e - 0.0050 * np.clip(noise(Q, 0.030, 5), 0, 1)
        e = smin(e, ell(q, ball + V(0, 0.018, -0.010), (0.061, 0.054, 0.058)), 0.012)
        return np.minimum(smin(d, e, 0.022), ell(q, ball + V(0, -0.006, 0.002), (0.058, 0.060, 0.058)))
    at_ball = lambda Q: np.stack([np.abs(Q[:, 0]), Q[:, 1], Q[:, 2]], 1) - ball

    def marks(mid):
        q = at_ball(mid)
        eye = ell(q, V(0, -0.006, 0.002), (0.058, 0.060, 0.058)) < 0.0030
        eye &= ell(q, V(0, 0.018, -0.010), (0.061, 0.054, 0.058)) > 0.0010
        low = mid[:, 2] < 0.560 + 0.020 * noise(mid, 0.10, 3)
        ax = np.abs(mid[:, 0])
        seam = (np.min([length(mid * V(1, 1, 1) - V(s * 0.6, -0.28 + 0.3 * i, 0.5)) for i in range(3) for s in (1, -1)], 0) < 0.085) & (ax > 0.585)
        lips = (ax < 0.022) & (mid[:, 1] < -0.56) & (mid[:, 2] < 0.55) & (mid[:, 2] > 0.37)
        return [("eye", eye), ("maw", lips), ("joint", seam), ("under", low)]

    def masks(Q):
        up = step(0.60, 0.80, Q[:, 2])
        weed = up * (0.34 + 0.34 * step(0.0, 0.8, noise(Q, 0.22, 7)) + 0.30 * step(0.1, 0.5, Q[:, 1])) * step(1.02, 0.94, Q[:, 2] + 0.0 * up)
        return np.stack([weed * 0, weed, weed * 0], 1)

    def tints(Q):
        q = np.stack([np.abs(Q[:, 0]), Q[:, 1], Q[:, 2]], 1)
        dark = np.max([np.exp(-(S.line_dist(q, pts)[0] / (wide * 1.7)) ** 2) for pts, wide, _ in cuts], 0) * step(0.60, 0.70, Q[:, 2])
        k = 1.0 - 0.45 * dark
        # Paler along the rim and the teeth.
        u, v = outline(q[:, 0], q[:, 1])
        r = step(0.90, 1.06, np.sqrt(u * u + v * v)) * step(0.50, 0.60, Q[:, 2])
        t = np.stack([k, k, k], 1)
        t = t * (1 - r[:, None] + r[:, None] * V(1.50, 1.32, 1.10))
        # The mouth brown and wet, its seams dark.
        m = np.exp(-((np.maximum(q[:, 0] - 0.10, 0) / 0.05) ** 2)) * step(-0.50, -0.56, Q[:, 1]) * step(0.60, 0.56, Q[:, 2])
        t = t * (1 - m[:, None] + m[:, None] * V(0.72, 0.60, 0.52))
        g = step(0.030, 0.006, q[:, 0]) * m
        return t * (1 - 0.75 * g[:, None])

    def spare(Q):
        front = step(-0.30, -0.52, Q[:, 1])
        eye = step(0.16, 0.08, length(at_ball(Q)))
        low = step(0.55, 0.48, Q[:, 2]) * step(-0.52, -0.40, Q[:, 1])
        return np.clip(1.0 - 0.35 * front - 0.35 * eye + 0.0 * low, 0.1, 1.0)
    lo, hi = V(-1.14, -0.84, 0.30), V(1.14, 0.74, 1.10)
    c.body([("shell", body)], [], lo, hi, 0.0100, 2850, lambda Q: (Q[:, 1] < -0.44) & (np.abs(Q[:, 0]) < 0.34), (masks, tints), marks, spare)
    K.rigid(c.low, "body")
    for side, s in SIDES:
        K.mark("eye." + side, (s * 0.21, -0.66, 1.01))
    at = c.at
    down = lambda x, y: (Vector((x, y, 2.0)), Vector((x, y, 0.6)))
    grown = c.barnacles([down(x, y) for x, y in ((0.44, 0.26), (-0.52, 0.04), (0.08, 0.45), (-0.24, -0.26), (0.66, -0.10), (-0.40, 0.36), (-0.70, -0.14))], seed=3, size=0.030, many=(9, 16), spread=3.0, sides=9)
    # The harpoon: iron sunk through the shell, its socket, the stub of the pole snapped off.
    hp, hn = at(*down(0.30, -0.08))
    hd = Vector((0.35, 0.30, 1.0)).normalized()
    hp_, hd_ = arr(hp), arr(hd)

    def iron(Q):
        d = S.chain(Q, [hp_ - hd_ * 0.07, hp_ + hd_ * 0.30, hp_ + hd_ * 0.36], [0.0165, 0.0150, 0.0200])
        d = smin(d, S.chain(Q, [hp_ + hd_ * 0.36, hp_ + hd_ * 0.47], [0.0230, 0.0330]), 0.010)
        t = (Q - hp_) @ hd_
        d = smin(d, smax(length(Q - hp_ - hd_ * t[:, None]) - 0.0390, np.abs(t - 0.462) - 0.010, 0.004), 0.004)
        side = np.cross(hd_, V(0, 1, 0))
        pole = smax(length(Q - hp_ - hd_ * t[:, None]) - 0.0265, np.maximum(0.40 - t, t - 0.600 - 0.055 * noise(Q * V(1, 1, 0.2), 0.016, 3) - 0.9 * ((Q - hp_) @ side)), 0.002)
        return np.minimum(d, pole) - 0.0022 * noise(Q, 0.020, 9)
    c.solid("harpoon", iron, hp_ - 0.12, hp_ + hd_ * 0.70 + 0.09, 0.0060, "rust", 190, "body", marks=lambda m: [("pole", (m - hp_) @ hd_ > 0.474)], part="kit")
    turns = []
    for k in range(3):
        o = hp_ + hd_ * (0.345 + 0.022 * k)
        a_ = np.cross(hd_, V(0, 1, 0))
        a_ /= np.linalg.norm(a_)
        b_ = np.cross(hd_, a_)
        turns.append(cord([o + (a_ * math.cos(TAU_ * j / 16) + b_ * math.sin(TAU_ * j / 16)) * 0.029 + hd_ * 0.022 * j / 16 for j in range(17)], 0.0105, c.M["rope"], 7))
    c.bake_in(turns, K.FINE[-1])
    # Its rope, lying over the back and off the edge.
    run = []
    for x, y in ((0.36, 0.0), (0.33, 0.12), (0.20, 0.22), (0.06, 0.27), (-0.07, 0.36), (-0.12, 0.48), (-0.10, 0.58), (-0.11, 0.645)):
        q, n = at(*down(x, y))
        run.append(arr(q) + arr(n) * 0.012)
    first = hp_ + hd_ * 0.36 + V(0.02, 0.03, -0.02)
    run = [first, first * 0.45 + run[0] * 0.55 + V(0.03, 0, 0.02)] + run + [run[-1] + V(-0.01, 0.055, -0.085), run[-1] + V(0.005, 0.065, -0.24), run[-1] + V(-0.015, 0.06, -0.40)]
    path = D.spline(run, 60)[0]
    c.solid("rope", lambda Q: S.line_dist(Q, path)[0] - 0.0125 * (1.0 + 0.10 * np.sin(S.line_dist(Q, path)[1] * 420.0 + 6.0 * np.arctan2(Q[:, 0], Q[:, 1]))), path.min(0) - 0.03, path.max(0) + 0.03, 0.0062, "rope", 260, "body", part="kit")
    # Wrack off the back of the shell, on the sway bones it has always had.
    hanks = []
    for k, (ang, L) in enumerate(((2.45, 0.42), (3.3, 0.5), (-2.3, 0.36))):
        o = Vector((math.sin(ang), -math.cos(ang), 0))
        p = at(Vector((0, 0.02, 0.65)) + o * 3.0, Vector((0, 0.02, 0.65)))[0]
        chain_ = c.hang("wrack_%d" % (k + 1), "body", [p + Vector((0, 0, -0.03)), p + o * 0.04 + Vector((0, 0, -L * 0.5)), p + o * 0.05 + Vector((0, 0, -L))])
        hanks.append((p, L, o, chain_))
    c.make_rig(bones)
    for k, (p, L, o, chain_) in enumerate(hanks):
        sd = o.cross(Vector((0, 0, 1)))
        for j, (dx, dl, w) in enumerate(((0.0, 1.0, 0.120), (0.10, 0.72, 0.090), (-0.09, 0.60, 0.080))):
            q = at(Vector((0, 0.02, 0.675)) + o * 3.0 + sd * dx, Vector((0, 0.02, 0.675)) + sd * dx)[0]
            c.add(c.frond(q - o * 0.10 + Vector((0, 0, 0.055 + 0.008 * j)), L * dl + 0.13, o, 40 + k * 3 + j, w, tris=66, over=0.085), chain_=chain_, body=["body"], lead=0.35)
    # Feelers.
    for side, s in SIDES:
        for (x, y, z), L, bend in (((0.115, -0.600, 0.585), 0.44, 0.5), ((0.050, -0.615, 0.570), 0.17, 0.1)):
            pts = D.spline([V(s * x, y, z), V(s * (x + 0.10 * bend), y - L * 0.38, z + L * 0.26), V(s * (x + 0.42 * bend * L / 0.44), y - L * 0.80, z + L * 0.30)], 14)[0]
            t = np.linspace(0, 1, 14)
            c.solid("feeler", lambda Q, pts=pts, t=t: S.chain(Q, pts, 0.0125 * (1.0 - 0.72 * t)), pts.min(0) - 0.03, pts.max(0) + 0.03, 0.0052, "claw", 60, "body", part="kit")
    c.bake_in(grown)
    # The legs: flattened, ridged, a row of spines along the top, a black point.
    for side, s in SIDES:
        for i in range(3):
            hip, knee, tip = (arr(P[f"{j}{i}{side}"]) for j in ("hip", "knee", "tip"))
            d1, d2 = knee - hip, tip - knee
            L1, L2 = np.linalg.norm(d1), np.linalg.norm(d2)
            f1, f2 = d1 / L1, d2 / L2
            up1 = V(0, 0, 1) - f1 * f1[2]
            up1 /= np.linalg.norm(up1)
            out2 = V(s, 0, 0.4) - f2 * (V(s, 0, 0.4) @ f2)
            out2 /= np.linalg.norm(out2)
            sd = 10 * i + (3 if s > 0 else 0)
            p1, a1_, b1_ = D.spline([hip - d1 * 0.14, hip + d1 * 0.12, hip + d1 * 0.42, hip + d1 * 0.78, knee], 14, (0.056, 0.078, 0.104, 0.086, 0.054), (0.042, 0.046, 0.050, 0.046, 0.042))

            def upper(Q):
                d = D.limb(Q, p1, a1_, b1_, up1, 0.0, 1.45)
                d = D.groove(Q, d, [hip + d1 * 0.15 + up1 * 0.076, hip + d1 * 0.45 + up1 * 0.100, hip + d1 * 0.90 + up1 * 0.070], 0.011, -0.010)
                for j in range(5):
                    q = hip + d1 * (0.24 + 0.15 * j) + up1 * (0.090 + 0.014 * math.sin(math.pi * (0.2 + 0.2 * j)))
                    d = smin(d, cap(Q, q, q + up1 * 0.034 + f1 * 0.016, 0.0155, 0.003), 0.012)
                return d - 0.0050 * noise(Q, 0.10, sd) - 0.0045 * np.clip(noise(Q, 0.032, sd + 1), 0, 1) ** 1.4
            p2, a2_, b2_ = D.spline([knee - d2 * 0.050, knee + d2 * 0.05, knee + d2 * 0.17, knee + d2 * 0.245, knee + d2 * 0.33, knee + d2 * 0.50, knee + d2 * 0.605, knee + d2 * 0.68, knee + d2 * 0.82, knee + d2 * 0.94 + out2 * -0.004, tip], 26,
                                    (0.044, 0.066, 0.078, 0.050, 0.072, 0.062, 0.036, 0.047, 0.034, 0.019, 0.004), (0.042, 0.050, 0.050, 0.037, 0.043, 0.037, 0.027, 0.031, 0.023, 0.014, 0.004))

            def lower(Q):
                d = D.limb(Q, p2, a2_, b2_, out2, 0.0, 1.5)
                for lo_, hi_, w_ in ((0.02, 0.22, 0.066), (0.28, 0.58, 0.058), (0.66, 0.92, 0.036)):
                    d = D.groove(Q, d, [knee + d2 * lo_ + out2 * w_, knee + d2 * (lo_ + hi_) / 2 + out2 * (w_ + 0.012), knee + d2 * hi_ + out2 * w_ * 0.72], 0.012, -0.0095)
                    d = D.groove(Q, d, [knee + d2 * lo_ + np.cross(f2, out2) * w_ * 0.62, knee + d2 * hi_ + np.cross(f2, out2) * w_ * 0.5], 0.012, 0.0060)
                    d = D.groove(Q, d, [knee + d2 * lo_ - np.cross(f2, out2) * w_ * 0.62, knee + d2 * hi_ - np.cross(f2, out2) * w_ * 0.5], 0.012, 0.0060)
                t = ((Q - knee) @ f2) / L2
                return d - (0.0042 * noise(Q, 0.09, sd + 2) + 0.0040 * np.clip(noise(Q, 0.030, sd + 3), 0, 1) ** 1.4) * step(0.98, 0.70, t)
            along2 = lambda m: ((m - knee) @ f2) / L2
            c.solid("leg", upper, p1.min(0) - 0.14, p1.max(0) + 0.14, 0.0085, "shell", 150, f"leg{i}.{side}",
                    marks=lambda m: [("joint", (length(m - knee) < 0.050) | (((m - hip) @ f1) < -0.02))], paint=(None, lambda Q: (1.05 - 0.25 * step(0.7, 1.0, ((Q - hip) @ f1) / L1))[:, None] * np.ones(3)), crease=70.0)
            c.solid("shin", lower, p2.min(0) - 0.10, p2.max(0) + 0.10, 0.0080, "shell", 232, f"leg{i}.{side}.tip",
                    marks=lambda m: [("joint", (np.abs(along2(m) - 0.245) < 0.012) | (np.abs(along2(m) - 0.606) < 0.012)), ("tips", along2(m) + 0.02 * noise(m, 0.03, 4) > 0.845)],
                    paint=(None, lambda Q: (1.10 - 0.35 * step(0.55, 0.85, along2(Q)))[:, None] * np.ones(3)), crease=70.0)
    # The claws.
    for side, k, long_, budget in (("R", 1.0, 1.0, (270, 1150)), ("L", 0.56, 1.32, (150, 560))):
        sx = 1.0 if side == "L" else -1.0
        a0, a1, cl = (arr(P[j + side]) for j in ("arm0", "arm1", "claw"))
        da = a1 - a0
        LA = np.linalg.norm(da)
        fa = da / LA
        n_ = np.cross(fa, V(0, 0, 1))
        n_ /= np.linalg.norm(n_)
        pa, aa, ba = D.spline([a0 - da * 0.12, a0 + da * 0.10, a0 + da * 0.36, a0 + da * 0.62, a0 + da * 0.72, a0 + da * 0.86, a1, a1 + da * 0.10], 18,
                              [q * k for q in (0.070, 0.095, 0.122, 0.118, 0.094, 0.150, 0.146, 0.090)], [q * k for q in (0.064, 0.082, 0.100, 0.102, 0.084, 0.130, 0.128, 0.080)])

        def arm(Q):
            d = D.limb(Q, pa, aa, ba, (0, 0, 1), 0.0, 1.7)
            for j in range(4):
                q = a0 + da * (0.26 + 0.13 * j) + V(0, 0, 0.100 * k) + n_ * sx * 0.020 * k
                d = smin(d, cap(Q, q, q + V(0, 0, 0.055 * k) + fa * 0.030 * k, 0.030 * k, 0.004), 0.018 * k)
            q = a0 + da * 0.90 - n_ * sx * 0.115 * k
            d = smin(d, cap(Q, q, q - n_ * sx * 0.075 * k + fa * 0.060 * k, 0.040 * k, 0.005), 0.02 * k)
            return d - k * (0.0075 * noise(Q, 0.12, 21) + 0.0070 * np.clip(noise(Q, 0.036, 22), 0, 1) ** 1.4)
        c.solid("claw_arm", arm, pa.min(0) - 0.24 * k, pa.max(0) + 0.24 * k, 0.0088 if k > 0.9 else 0.0062, "claw", budget[0], f"claw_arm.{side}",
                marks=lambda m: [("joint", (np.abs(((m - a0) @ fa) / LA - 0.72) < 0.022) | (((m - a0) @ fa) / LA > 1.05))], crease=70.0)
        f = cl - a1
        L = np.linalg.norm(f) * long_
        f = f / np.linalg.norm(f)
        up = V(0, 0, 1) - f * f[2]
        up /= np.linalg.norm(up)
        w_ = np.cross(f, up) * -sx       # outward
        at_ = lambda t, h, o=0.0: a1 + f * L * t + up * h * k + w_ * o * k
        pp, ap, bp = D.spline([at_(-0.05, 0.0), at_(0.08, 0.0), at_(0.26, 0.0), at_(0.44, 0.0), at_(0.58, -0.012), at_(0.70, -0.03)], 14, [q * k for q in (0.080, 0.150, 0.222, 0.246, 0.226, 0.145)], [q * k for q in (0.076, 0.118, 0.168, 0.182, 0.160, 0.100)])
        fu = D.spline([at_(0.50, 0.115), at_(0.68, 0.190), at_(0.88, 0.212), at_(1.08, 0.145), at_(1.25, 0.022)], 14, [q * k for q in (0.092, 0.090, 0.074, 0.050, 0.008)], [q * k for q in (0.078, 0.074, 0.060, 0.040, 0.008)])
        fl = D.spline([at_(0.46, -0.105), at_(0.66, -0.150), at_(0.86, -0.160), at_(1.05, -0.108), at_(1.20, -0.012)], 14, [q * k for q in (0.120, 0.096, 0.074, 0.048, 0.008)], [q * k for q in (0.110, 0.080, 0.060, 0.040, 0.008)])
        if side == "R":
            bite = [(at_(t, h), r * k) for t, h, r in ((0.70, 0.100, 0.044), (0.82, 0.125, 0.050), (0.94, 0.122, 0.040), (1.05, 0.092, 0.028), (0.70, -0.052, 0.050), (0.81, -0.078, 0.054), (0.93, -0.072, 0.044), (1.04, -0.050, 0.028))]
        else:
            bite = [(at_(0.70 + 0.062 * j, 0.112 + 0.016 * math.sin(1.0 + j * 0.45) - 0.0035 * j * j), 0.026 * k) for j in range(7)] + [(at_(0.70 + 0.062 * j, -0.070 - 0.012 * math.sin(1.0 + j * 0.45) + 0.0030 * j * j), 0.026 * k) for j in range(7)]

        def hand(Q):
            d = D.limb(Q, pp, ap, bp, up, 0.02 * k, 1.8)
            lower_ = D.limb(Q, fl[0], fl[1], fl[2], up, 0.0, 1.7)
            d = smin(d, lower_, 0.050 * k)
            # Where the finger hinges: a ring sunk round its root.
            hinge = [at_(0.62, 0.030, 0.0), at_(0.565, 0.050, 0.135), at_(0.530, 0.130, 0.110), at_(0.520, 0.200, 0.0), at_(0.530, 0.130, -0.110), at_(0.565, 0.050, -0.135), at_(0.62, 0.030, 0.0)]
            upper_ = D.limb(Q, fu[0], fu[1], fu[2], up, 0.0, 1.7)
            d = smin(d, upper_, 0.012 * k)
            d = D.groove(Q, d, hinge, 0.012 * k, 0.020 * k, (0, 0))
            for q, r in bite:
                d = smin(d, ell(Q, q, (r * 0.80, r * 1.05, r)), 0.014 * k)
            for j in range(4):
                q = at_(0.10 + 0.125 * j, 0.135 + 0.095 * math.sin(math.pi * (0.22 + 0.16 * j)) - 0.02, 0.015)
                d = smin(d, cap(Q, q, q + up * 0.060 * k + f * 0.024 * k, 0.034 * k, 0.005), 0.020 * k)
            t = ((Q - a1) @ f) / L
            rough = step(0.98, 0.70, t)
            d = d - k * rough * (0.0105 * noise(Q, 0.15 * k, 31) + (0.0080 + 0.0050 * step(0.10, 0.22, (Q - a1) @ up / k)) * np.clip(noise(Q, 0.040, 32), 0, 1) ** 1.4)
            for j in range(3):
                d = D.groove(Q, d, [at_(0.22 + 0.07 * j, 0.10 - 0.02 * j, 0.170), at_(0.30 + 0.07 * j, 0.0, 0.186), at_(0.36 + 0.06 * j, -0.085, 0.168)], 0.0070 * k, 0.0085 * k)
            return d
        teeth_at = lambda m: np.min([length(m - q) - r for q, r in bite], 0)
        t_ = lambda m: ((m - a1) @ f) / L
        allp = np.concatenate([pp, fu[0], fl[0]])
        c.solid("claw", hand, allp.min(0) - 0.27 * k, allp.max(0) + 0.27 * k, 0.0095 if k > 0.9 else 0.0062, "claw", budget[1], f"claw.{side}",
                marks=lambda m: [("joint", t_(m) < -0.02), ("tooth", (teeth_at(m) < 0.006 * k) & (t_(m) > 0.6)), ("tips", t_(m) + 0.05 * noise(m, 0.06 * k, 8) > 0.965)],
                paint=(lambda Q: np.stack([Q[:, 0] * 0, 0.32 * step(0.2, 0.9, noise(Q, 0.2, 5)) + 0.25 * step(0.05, 0.2, (Q - a1) @ up / k), Q[:, 0] * 0], 1),
                       lambda Q: (1.10 - 0.30 * step(-0.02, -0.18, (Q - a1) @ up / k) * 0.0 - 0.45 * step(0.80, 0.97, t_(Q)))[:, None] * np.ones(3)), crease=70.0)
        if side == "R":
            see = B.lp_surface([K.FINE[-1]])
            was, c.at = c.at, see
            c.bake_in(c.barnacles([(Vector(at_(0.30, 0.10, 1.0)), Vector(at_(0.30, 0.05, 0.0))), (Vector(at_(0.12, -0.05, 1.0)), Vector(at_(0.12, -0.05, 0.0))), (Vector(at_(0.42, 1.0, 0.0)), Vector(at_(0.42, 0.0, 0.0)))], seed=6, size=0.026, many=(8, 13), spread=2.8), K.FINE[-1])
            c.at = was
    c.finish()


# ---------------------------------------------------------------- the Wall-Crawling Squid

def cup(p, n, r, mat):
    """One sucker: a cup on a short neck, its rim beaded."""
    n = Vector(n).normalized()
    a = n.cross(Vector((0.21, 0.94, 0.27))).normalized()
    b = n.cross(a)
    G = []
    for rr, hh in ((0.80, -0.45), (0.86, 0.10), (1.05, 0.36), (1.02, 0.56), (0.84, 0.62), (0.66, 0.46), (0.46, 0.16), (0.14, 0.06)):
        G.append([list(Vector(p) + (a * math.cos(TAU_ * k / 14) + b * math.sin(TAU_ * k / 14)) * (r * rr * (1.0 + (0.05 if k % 2 and 0.3 < hh else 0.0))) + n * (r * hh)) for k in range(14)])
    ob = K.grid_object("cup", np.array(G), mat, closed=True, caps=(False, True))
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    if sum(((f.calc_center_median() - Vector(p)).dot(f.normal) for f in bm.faces)) < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
    bm.to_mesh(ob.data)
    bm.free()
    return ob


def build_squid():
    """The Wall-Crawling Squid: a blunt arrow of a mantle with a pair of fins at its tail,
    its lip standing open round the neck; a head that is mostly two great lidless eyes; six
    heavy arms, webbed at the root and suckered underneath, that it hauls itself over rock
    with, and two long tentacles trailed out ahead. Dusky red, freckled dark, scarred with
    the rings of bigger suckers than its own. (The game sets the glowing spots along its
    arms.)"""
    name = "squid"
    P = {"m_h": Vector((0, 0.75, 0.55)), "m_t": Vector((0, -0.12, 0.34))}
    bones = [("mantle", "m_h", "m_t", None)]
    arms = []
    for i in range(6):
        a = 2 * math.pi * i / 6 + 0.5
        d = Vector((math.sin(a), -math.cos(a), 0))
        root = Vector((0, -0.12, 0.3)) + d * 0.18
        pts = [root, root + d * 0.35 + Vector((0, 0, -0.12)), root + d * 0.68 + Vector((0, 0, -0.17)), root + d * 0.98 + Vector((0, 0, -0.2))]
        for k in range(3):
            P[f"t{i}_{k}"] = pts[k]
            P[f"t{i}_{k + 1}"] = pts[k + 1]
        arms.append(pts)
        bones += [(f"arm{i}.a", f"t{i}_0", f"t{i}_1", "mantle"), (f"arm{i}.b", f"t{i}_1", f"t{i}_2", f"arm{i}.a"), (f"arm{i}.c", f"t{i}_2", f"t{i}_3", f"arm{i}.b")]
    c = Creature(name, P, 1024)
    c.M = {
        "skin": D.slick("skin"),
        "sucker": D.plain("sucker", (0.660, 0.500, 0.440), 0.24, dark=(0.340, 0.170, 0.170), grain=80.0, deep=0.0006),
        "eye": D.plain("eye", (0.016, 0.018, 0.026), 0.07, deep=0.0),
        "iris": D.plain("iris", (0.470, 0.430, 0.250), 0.10, dark=(0.230, 0.180, 0.100), grain=70.0, deep=0.0),
        "dark": D.plain("dark", (0.075, 0.026, 0.036), 0.25, dark=(0.030, 0.010, 0.016)),
        "barnacle": D.barnacle("barnacle"),
    }
    ax0, ax1 = V(0, -0.095, 0.318), V(0, 0.95, 0.630)
    T = (V(0, 0.42, 0.50) - ax0) / np.linalg.norm(V(0, 0.42, 0.50) - ax0)
    mp, ma, mb = D.spline([V(0, -0.14, 0.305), V(0, -0.02, 0.348), V(0, 0.14, 0.410), V(0, 0.30, 0.458), V(0, 0.46, 0.508), V(0, 0.62, 0.553), V(0, 0.78, 0.592), ax1], 18,
                          (0.182, 0.214, 0.250, 0.238, 0.204, 0.154, 0.094, 0.020), (0.156, 0.180, 0.210, 0.202, 0.174, 0.132, 0.082, 0.020))
    eye, gaze = V(0.186, -0.172, 0.366), V(0.78, -0.42, 0.46)
    gaze = gaze / np.linalg.norm(gaze)
    lines = []
    for pts in arms:
        q = [arr(p) for p in pts]
        d = (q[3] - q[0]) / np.linalg.norm(q[3] - q[0])
        u = np.array([0.0, 0.10, 0.36, 0.69, 1.0])
        curl = np.cross(d, V(0, 0, 1)) * (1.0 if len(lines) % 2 else -1.0)
        way = [q[0] - d * 0.10 + V(0, 0, 0.020), q[0], q[1], q[2], q[3], q[3] + d * 0.075 + curl * 0.030 + V(0, 0, 0.012), q[3] + d * 0.085 + curl * 0.092 + V(0, 0, 0.022), q[3] + d * 0.035 + curl * 0.112 + V(0, 0, 0.030)]
        r = [0.078, 0.092, 0.066, 0.041, 0.020, 0.0145, 0.0095, 0.0050]
        way = [w + V(0, 0, x * 0.25) for w, x in zip(way, r)]
        lines.append((D.spline(way, 22, r, [x * 0.84 for x in r]), np.cross(d, V(0, 0, 1)), d))
    rings_ = [(V(0.13, 0.12, 0.62), 0.042), (V(-0.15, 0.24, 0.66), 0.052), (V(-0.17, 0.08, 0.53), 0.032), (V(0.19, 0.30, 0.60), 0.036), (V(0.06, 0.25, 0.70), 0.030), (V(-0.10, 0.40, 0.72), 0.036)]

    def fins(q):
        x = q[:, 0]
        yc, half = np.interp(x, (0.04, 0.20, 0.40, 0.54), (0.650, 0.620, 0.575, 0.590)), np.interp(x, (0.04, 0.16, 0.30, 0.44, 0.54, 0.58), (0.210, 0.245, 0.225, 0.140, 0.050, 0.004))
        zc = np.interp(x, (0.0, 0.05, 0.27, 0.45, 0.56), (0.572, 0.566, 0.556, 0.528, 0.505)) + 0.040 * x * np.sin(q[:, 1] * 19.0 + x * 8.0) + 0.24 * (q[:, 1] - 0.62) * np.clip(1.0 - x * 1.6, 0.0, 1.0)
        th = np.interp(x, (0.05, 0.30, 0.56), (0.024, 0.0125, 0.0070))
        return smax(smax(np.abs(q[:, 1] - yc) - half, np.abs(q[:, 2] - zc) - th * np.clip(1.25 - (np.abs(q[:, 1] - yc) / np.maximum(half, 0.01)) ** 2, 0.45, 1.0), 0.010), x - 0.565, 0.006)

    hollow = lambda Q: D.limb(Q, [V(0, -0.20, 0.285), V(0, -0.02, 0.348), V(0, 0.20, 0.425), V(0, 0.34, 0.468)], (0.176, 0.184, 0.204, 0.160), (0.150, 0.154, 0.168, 0.120), (1, 0, 0))

    def two(Q):
        """The mantle with its fins, and all that comes out from under it."""
        q = np.stack([np.abs(Q[:, 0]), Q[:, 1], Q[:, 2]], 1)
        m = D.limb(Q, mp, ma, mb, (1, 0, 0), 0.02)
        s = (Q - ax0) @ T
        # A keel down the back; the muscle in long low bands; pinched folds behind the lip.
        m = m - 0.018 * np.exp(-(Q[:, 0] / 0.034) ** 2) * step(0.02, 0.22, s) * step(0.95, 0.70, s) * step(0.42, 0.52, Q[:, 2])
        m = m - 0.0065 * noise(Q, (0.075, 0.22, 0.075), 3) - 0.0055 * noise(Q, 0.12, 5)
        m = m + 0.0060 * (1.0 - ridged(Q + 0.02 * noise(Q, 0.08, 2)[:, None], (0.11, 0.032, 0.05), 7, 1)) ** 2 * step(0.34, 0.06, s)
        # The lip: cut off open, its edge rolled out; a point over the back of the head, and
        # swept back underneath, where the hind arms come out.
        under = np.maximum(0.0, np.interp(Q[:, 1], (-0.14, 0.14, 0.46), (0.315, 0.420, 0.510)) - Q[:, 2])
        edge = s - 0.012 + 0.050 * np.exp(-(Q[:, 0] / 0.055) ** 2) * step(0.30, 0.45, Q[:, 2]) - 1.55 * under + 0.010 * noise(Q, 0.09, 13)
        m = m - 0.0100 * np.exp(-((edge - 0.016) / 0.016) ** 2)
        m = smax(m, -edge, 0.008)
        m = smax(m, -hollow(Q), 0.008)
        m = smin(m, fins(q), 0.035)
        # Neck and head, the eyes bulging from the sides of it.
        h = smin(ell(Q, V(0, 0.100, 0.360), (0.150, 0.270, 0.122)), ell(Q, V(0, -0.190, 0.300), (0.168, 0.185, 0.138)), 0.05)
        r = q - eye
        rr = length(r)
        ca = (r @ gaze) / np.maximum(rr, 1e-6)
        h = smin(h, rr - 0.100, 0.045)
        h = smax(h, -np.maximum(rr - 0.128, (0.60 - ca) * 0.115), 0.010)
        h = smin(h, np.sqrt(np.maximum(rr - 0.099, -1) ** 2 + ((ca - 0.60) * 0.115) ** 2) - 0.0125, 0.010)
        h = h - 0.0040 * noise(Q, 0.055, 6)
        # The arms, webbed where they meet.
        rho = length((Q - V(0, -0.12, 0))[:, :2])
        web = np.interp(rho, (0.18, 0.46, 0.60), (0.075, 0.030, 0.008))
        for (lp, la, lb), w, d in lines:
            one = D.within(Q, lp.min(0) - 0.12, lp.max(0) + 0.12, lambda p, lp=lp, la=la, lb=lb, w=w: D.limb(p, lp, la, lb, w, 0.012), 0.05)
            h = smin(h, one, web)
        h = h - 0.0035 * noise(Q, 0.060, 8) * step(1.0, 0.6, rho)
        f = D.limb(Q, [V(0, -0.14, 0.215), V(0, -0.30, 0.165), V(0, -0.415, 0.150)], (0.074, 0.062, 0.054), (0.060, 0.052, 0.046), (1, 0, 0))
        f = smax(f, -D.limb(Q, [V(0, -0.33, 0.160), V(0, -0.50, 0.138)], (0.040, 0.044), (0.034, 0.038), (1, 0, 0)), 0.006)
        h = smin(h, f, 0.020)
        return m, np.minimum(h, rr - 0.0835)

    def body(Q):
        m, h = two(Q)
        d = np.minimum(m, h)
        rr = length(np.stack([np.abs(Q[:, 0]), Q[:, 1], Q[:, 2]], 1) - eye)
        # Warts, and the rings scarred into it.
        return d - 0.0040 * np.clip(noise(Q, 0.040, 12), 0, 1) ** 1.6 * step(0.24, 0.40, Q[:, 2]) * step(0.105, 0.125, rr)
    scar = lambda Q: np.max([np.exp(-((length(Q - p) * (1.0 + 0.10 * noise(Q, 0.05, 9)) - r) / 0.0105) ** 2) for p, r in scars], 0) * step(-0.5, 0.1, noise(Q, 0.035, 10))
    scars = []
    for p, r in rings_:
        # Down onto the skin.
        o = V(0, p[1], np.interp(p[1], (0.0, 0.3, 0.6), (0.355, 0.458, 0.547)))
        t = np.linspace(0, 1, 200)[:, None]
        L = o + (p - o) * 1.6 * t
        scars.append((L[np.nonzero(body(L) < 0)[0].max()], r))
    form = lambda Q: body(Q) + 0.0060 * scar(Q) * step(0.30, 0.40, Q[:, 2])

    def marks(mid):
        q = np.stack([np.abs(mid[:, 0]), mid[:, 1], mid[:, 2]], 1)
        r = q - eye
        rr = length(r)
        h_ = np.cross(gaze, V(0, 0, 1))
        h_ /= np.linalg.norm(h_)
        v_ = np.cross(h_, gaze)
        a, b = (r @ h_) / 0.083, (r @ v_) / 0.083
        ball = (rr < 0.0862) & ((r @ gaze) > 0.02)
        pupil = ball & (np.abs(b + 0.10 * np.cos(a * 5.0)) < 0.20 - 0.10 * a * a) & (np.abs(a) < 0.72)
        m, h = two(mid)
        gap = (hollow(mid) < 0.004) & (m < h) & ((mid - ax0) @ T > 0.030)
        hole = (length(mid - V(0, -0.40, 0.150)) < 0.040) & (mid[:, 1] > -0.41)
        return [("eye", pupil), ("iris", ball), ("dark", gap | hole)]

    def tints(Q):
        # Pale beneath, the arms' ends flushed; a dark ring round each eye; the scars white.
        q = np.stack([np.abs(Q[:, 0]), Q[:, 1], Q[:, 2]], 1)
        low = step(-0.05, -0.62, S.gradient(body, Q, 0.004)[:, 2] + 0.30 * noise(Q, 0.08, 4))
        t = np.ones((len(Q), 3))
        t = t * (1 - low[:, None] + low[:, None] * V(1.75, 2.35, 2.15))
        rr = length(q - eye)
        k = (np.exp(-((rr - 0.104) / 0.012) ** 2) * 0.65)[:, None]
        t = t * (1 - k) + k * V(0.25, 0.20, 0.25)
        k = (0.55 * scar(Q) * step(0.30, 0.40, Q[:, 2]))[:, None]
        return t * (1 - k) + k * V(1.7, 2.3, 2.2)
    masks = lambda Q: np.stack([Q[:, 0] * 0, 0.40 * step(0.3, 0.9, noise(Q, 0.16, 7)) * step(0.35, 0.50, Q[:, 2]), Q[:, 0] * 0], 1)

    def spare(Q):
        q = np.stack([np.abs(Q[:, 0]), Q[:, 1], Q[:, 2]], 1)
        e = step(0.17, 0.10, length(q - eye))
        rho = length((Q - V(0, -0.12, 0))[:, :2])
        return np.clip(1.0 - 0.60 * e - 0.45 * step(0.45, 0.75, rho) * (Q[:, 2] < 0.32), 0.1, 1.0)
    lo, hi = V(-1.36, -1.46, -0.01), V(1.36, 1.24, 0.80)
    c.body([("skin", form)], [], lo, hi, 0.0072, 5600, lambda Q: (length(np.stack([np.abs(Q[:, 0]), Q[:, 1], Q[:, 2]], 1) - eye) < 0.13), (masks, tints), marks, spare)
    for side, s in SIDES:
        K.mark("eye." + side, (s * 0.25, -0.20, 0.40))
    # Suckers, two rows under each arm, shrinking toward the tip.
    grown = []

    def row(at, lp, la, lb, side_, first, last, big=0.33, off=0.42):
        run = np.concatenate([[0], np.cumsum(length(np.diff(lp, axis=0)))])
        s = first * run[-1]
        j = 0
        while s < last * run[-1]:
            p = np.array([np.interp(s, run, lp[:, i]) for i in range(3)])
            r = float(np.interp(s, run, la))
            for way in (1, -1):
                q = p + side_ * r * off * way
                if j % 2 and way > 0:
                    q = q + (lp[-1] - lp[0]) / np.linalg.norm(lp[-1] - lp[0]) * r * 0.2
                hit = at(Vector(q - V(0, 0, 0.5)), Vector(q))
                if hit[1].z < -0.2:
                    grown.append(cup(hit[0], hit[1], max(0.0055, r * big), c.M["sucker"]))
            s += max(0.012, r * big * 2.35)
            j += 1
    for (lp, la, lb), w, d in lines:
        row(c.at, lp, la, lb, w, 0.13, 0.95)
    c.bake_in(grown)
    c.bake_in(c.barnacles([(Vector((0.10, 0.30, 2.0)), Vector((0.10, 0.30, 0.45))), (Vector((-0.07, 0.48, 2.0)), Vector((-0.07, 0.48, 0.5)))], seed=4, size=0.014, many=(5, 8)))
    # The feeding tentacles: a thin stalk swelling to a flat club, on the sway bones.
    tent, S_ = {}, {}
    for side, sx in (("l", 1), ("r", -1)):
        tent[side] = [Vector((sx * 0.07, -0.3, 0.22)), Vector((sx * 0.2, -0.7, 0.09)), Vector((sx * 0.25, -1.1, 0.06)), Vector((sx * 0.17, -1.5, 0.055))]
        S_[side] = c.hang("tentacle_" + side, "mantle", tent[side])
    c.make_rig(bones)
    for side in ("l", "r"):
        t = [arr(p) for p in tent[side]]
        way = [t[0] + V(0, 0.10, 0.03)] + t + [t[3] + (t[3] - t[2]) / np.linalg.norm(t[3] - t[2]) * 0.10 + V(0, 0, 0.012)]
        lp = D.spline(way, 26)[0]
        u = np.linspace(0, 1, 26)
        club = np.exp(-((u - 0.84) / 0.105) ** 2)
        la, lb = 0.0310 - 0.0130 * u + 0.0480 * club, 0.0270 - 0.0110 * u + 0.0060 * club
        la, lb = la * np.clip((1.0 - u) / 0.10 + 0.08, 0, 1), lb * np.clip((1.0 - u) / 0.10 + 0.10, 0, 1)
        d = (t[3] - t[0]) / np.linalg.norm(t[3] - t[0])
        w = np.cross(d, V(0, 0, 1))
        w /= np.linalg.norm(w)
        ob = c.solid("tentacle", lambda Q: D.limb(Q, lp, la, lb, w, 0.008) - 0.0022 * noise(Q, 0.04, 5), lp.min(0) - 0.09, lp.max(0) + 0.09, 0.0060, "skin", 330, None,
                     paint=(None, lambda Q: np.where((Q[:, 2] < np.interp(Q[:, 1], lp[::-1, 1], lp[::-1, 2]) - 0.004)[:, None], V(1.75, 2.35, 2.15), V(1.05, 1.1, 1.1))), part="kit")
        c.parts.pop()
        fine = K.FINE[-1]
        grown.clear()
        row(B.lp_surface([fine]), lp, la, lb, w, 0.66, 0.985, 0.215, 0.62)
        row(B.lp_surface([fine]), lp, la, lb, w, 0.70, 0.95, 0.165, 0.22)
        c.bake_in(grown, fine)
        c.add(ob, chain_=S_[side], body=["mantle"], lead=0.3)
    # Whose each point is: the arm it is nearest, taken up bone by bone along it.
    ob = c.low
    co = K.coords(ob.data)
    names = ["mantle"]
    W = np.zeros((len(co), 1 + 18))
    dist, along_ = [], []
    for i, pts in enumerate(arms):
        q = [arr(p) for p in pts]
        dv = (q[3] - q[0]) * V(1, 1, 0)
        dv /= np.linalg.norm(dv)
        dist.append(S.line_dist(co, np.array(q))[0])
        along_.append((co - q[0]) @ dv)
        names += [f"arm{i}.a", f"arm{i}.b", f"arm{i}.c"]
    dist, along_ = np.array(dist), np.array(along_)
    near = 1.0 / np.maximum(dist, 0.004) ** 5
    near /= near.sum(0)
    m, h = two(co)
    still = np.clip(step(0.36, 0.42, co[:, 2]) + (m < h), 0.0, 1.0)
    for i, pts in enumerate(arms):
        q = [arr(p) for p in pts]
        cut_ = [length((p - q[0]) * V(1, 1, 0)) for p in q]
        s = along_[i]
        mine = near[i] * step(-0.02, 0.13, s) * (1.0 - still)
        b1, b2 = step(cut_[1] - 0.075, cut_[1] + 0.075, s), step(cut_[2] - 0.065, cut_[2] + 0.065, s)
        W[:, 1 + i * 3] = mine * (1.0 - b1)
        W[:, 2 + i * 3] = mine * b1 * (1.0 - b2)
        W[:, 3 + i * 3] = mine * b2
    W[:, 0] = np.clip(1.0 - W.sum(1), 0.0, 1.0)
    order = np.argsort(-W, 1)[:, 4:]
    np.put_along_axis(W, order, 0.0, 1)
    W[W < 0.01] = 0.0
    W /= W.sum(1)[:, None]
    ob.vertex_groups.clear()
    for j, n in enumerate(names):
        g = ob.vertex_groups.new(name=n)
        for i in np.nonzero(W[:, j])[0]:
            g.add([int(i)], float(W[i, j]), 'REPLACE')
    c.finish()


# ---------------------------------------------------------------- the Constrictor Eel's head

def build_eel_head():
    """The Constrictor Eel's head: an old conger's, the size of a skiff. A long wedge of
    skull, great cheeks, thick folded lips, small dead eyes under a heavy brow, the jaw
    slack and full of needle teeth round a raw maw, one gill slit each side, the back fin
    starting behind it; pored, slimed, scarred by whatever it has fought, a shark hook
    rusting in the corner of its mouth. The body is drawn in the game as a tube through its
    coils."""
    name = "eel_head"
    c = Creature(name, {}, 1024)
    c.M = {
        "skin": D.eelskin("skin", (0.215, 0.250, 0.215), (0.100, 0.122, 0.112), (0.460, 0.450, 0.300)),
        "maw": D.gore("maw", (0.330, 0.085, 0.080), (0.110, 0.024, 0.030), 0.18),
        "gum": D.gore("gum", (0.460, 0.190, 0.170), (0.230, 0.070, 0.070), 0.22),
        "tooth": D.bone("tooth", (0.760, 0.700, 0.540)),
        "eye": D.plain("eye", (0.340, 0.345, 0.280), 0.08, dark=(0.130, 0.135, 0.110), grain=24.0, deep=0.0),
        "pupil": D.plain("pupil", (0.018, 0.018, 0.020), 0.06, deep=0.0),
        "rust": D.plain("rust", (0.215, 0.118, 0.070), 0.80, dark=(0.080, 0.054, 0.046), grain=60.0, deep=0.004),
        "rope": D.plain("rope", (0.270, 0.245, 0.180), 0.85, dark=(0.125, 0.115, 0.085), grain=60.0, deep=0.003),
        "barnacle": D.barnacle("barnacle"),
    }
    up_ = D.spline([V(0, 0.90, 0.030), V(0, 0.74, 0.055), V(0, 0.40, 0.095), V(0, 0.05, 0.125), V(0, -0.28, 0.115), V(0, -0.58, 0.085), V(0, -0.84, 0.060), V(0, -1.03, 0.040)], 18, (0.400, 0.470, 0.475, 0.400, 0.310, 0.222, 0.158, 0.082), (0.380, 0.425, 0.415, 0.330, 0.245, 0.165, 0.112, 0.062))
    lo_ = D.spline([V(0, 0.60, -0.140), V(0, 0.20, -0.300), V(0, -0.18, -0.415), V(0, -0.52, -0.490), V(0, -0.78, -0.525), V(0, -0.92, -0.525)], 14, (0.450, 0.345, 0.262, 0.182, 0.122, 0.064), (0.220, 0.145, 0.105, 0.080, 0.062, 0.042))
    in_ = D.spline([V(0, 0.32, -0.130), V(0, 0.02, -0.165), V(0, -0.34, -0.215), V(0, -0.70, -0.255), V(0, -1.20, -0.300)], 12, (0.150, 0.250, 0.225, 0.190, 0.240), (0.070, 0.105, 0.155, 0.200, 0.250))
    eye, gaze = V(0.292, -0.325, 0.236), V(0.86, -0.42, 0.26)
    gaze = gaze / np.linalg.norm(gaze)
    lip_u = D.spline([V(0.292, 0.06, -0.030), V(0.285, -0.20, 0.000), V(0.222, -0.50, 0.018), V(0.150, -0.78, 0.024), V(0.070, -1.00, 0.012), V(0.0, -1.05, 0.010)], 22)[0]
    lip_l = D.spline([V(0.296, 0.06, -0.150), V(0.262, -0.18, -0.320), V(0.180, -0.50, -0.420), V(0.112, -0.78, -0.480), V(0.045, -0.93, -0.495), V(0.0, -0.95, -0.495)], 22)[0]
    gill = [V(0.500, 0.400, 0.120), V(0.520, 0.445, 0.000), V(0.470, 0.440, -0.130), V(0.370, 0.390, -0.240)]
    flat = lambda Q: np.stack([np.abs(Q[:, 0]), Q[:, 1], Q[:, 2]], 1)

    def fin(Q):
        y = Q[:, 1]
        base = np.interp(y, (-0.10, 0.10, 0.40, 0.80), (0.440, 0.450, 0.500, 0.525))
        ray = np.abs(np.sin(y * 34.0 + 1.6 * (Q[:, 2] - base) * 4.0))
        tall = np.interp(y, (0.00, 0.14, 0.40, 0.80), (0.0, 0.070, 0.165, 0.205)) * (0.86 + 0.14 * ray) - 0.045 * np.clip(noise(Q * V(0, 1, 0), 0.075, 5), 0, 1)
        return smax(np.abs(Q[:, 0] - 0.020 * np.sin(y * 9.0) * (Q[:, 2] - base) * 6.0) - (0.0125 + 0.0060 * ray ** 6 + 0.020 * step(0.05, -0.02, Q[:, 2] - base)), np.max([Q[:, 2] - base - tall, 0.01 - y, base - 0.10 - Q[:, 2]], 0), 0.008)

    def form(Q):
        q = flat(Q)
        d = D.limb(Q, *up_, (1, 0, 0), 0.03)
        d = smin(d, ell(q, V(0.335, 0.215, 0.010), (0.200, 0.330, 0.250)), 0.09)
        # The skull's own shape: a crest between the eyes, hollows ahead of them, the brow.
        d = d + 0.030 * np.exp(-(((q[:, 0] - 0.13) / 0.075) ** 2 + ((Q[:, 1] + 0.42) / 0.20) ** 2)) * step(0.10, 0.20, Q[:, 2])
        d = D.groove(q, d, [V(0.0, -0.90, 0.175), V(0.0, -0.40, 0.330), V(0.0, 0.05, 0.450)], 0.050, -0.016)
        j = D.limb(Q, *lo_, (1, 0, 0), 0.03)
        j = smin(j, ell(q, V(0.315, 0.300, -0.170), (0.180, 0.270, 0.170)), 0.07)
        d = smin(d, j, 0.060)
        # The mouth.
        d = smax(d, -D.limb(Q, *in_, (1, 0, 0), 0.02), 0.030)
        # Lips folded over the jaws, a ridge of gum inside them.
        for pts, r, h in ((lip_u, 0.034, 1.0), (lip_l, 0.031, -1.0)):
            d = smin(d, D.line_dist(q, pts)[0] - r * (1.0 + 0.16 * noise(Q, 0.07, 4)), 0.024)
            d = smin(d, D.line_dist(q, pts + V(-0.034, 0.028, 0.004 * h))[0] - 0.026, 0.018)
            d = D.groove(q, d, pts + V(0.030, 0.0, 0.030 * h), 0.014, 0.016, (0.1, 0.0))
        # The corner of the mouth, stretched skin in folds.
        d = smin(d, D.limb(q, [V(0.300, 0.045, 0.02), V(0.288, 0.085, -0.090), V(0.300, 0.040, -0.190)], (0.034, 0.022, 0.034), (0.034, 0.022, 0.034), (1, 0, 0)), 0.045)
        # Folds of loose skin: round the jaw's hinge, under the throat.
        d = d - 0.011 * (1.0 - ridged(Q + 0.05 * noise(Q, 0.20, 2)[:, None], (0.30, 0.085, 0.22), 9, 1)) ** 1.6 * step(-0.20, 0.15, Q[:, 1]) - 0.020 * noise(Q, 0.26, 3) - 0.006 * noise(Q, 0.09, 6)
        r, t = D.line_dist(q, gill)
        k = np.sin(np.pi * np.clip(t, 0.03, 0.97)) ** 0.6
        d = d + 0.075 * k * np.exp(-(r / 0.022) ** 2) - 0.030 * k * np.exp(-((r - 0.058) / 0.030) ** 2) * (q[:, 1] < np.interp(Q[:, 2], (-0.24, -0.13, 0.0, 0.12), (0.39, 0.44, 0.445, 0.40)))
        # Eyes: sunk in, ringed, under a brow.
        rr = length(q - eye)
        ca = ((q - eye) @ gaze) / np.maximum(rr, 1e-6)
        d = smin(d, rr - 0.112, 0.055)
        d = smin(d, D.limb(q, [eye + V(-0.090, 0.230, 0.040), eye + V(-0.040, 0.060, 0.078), eye + V(-0.075, -0.110, 0.040)], (0.070, 0.056, 0.040), (0.050, 0.038, 0.030), (1, 0, 0)), 0.060)
        d = smax(d, -np.maximum(rr - 0.128, (0.66 - ca) * 0.110), 0.012)
        d = smin(d, np.sqrt(np.maximum(rr - 0.108, -1) ** 2 + ((ca - 0.66) * 0.110) ** 2) - 0.0135, 0.012)
        d = np.minimum(d, rr - 0.086)
        # Nostrils: a tube at the lip's end, a hole before the eye.
        d = smin(d, S.chain(q, [V(0.066, -0.960, 0.070), V(0.088, -1.030, 0.105), V(0.098, -1.090, 0.132)], [0.034, 0.027, 0.030]), 0.014)
        d = smax(d, -cap(q, V(0.094, -1.070, 0.122), V(0.104, -1.130, 0.150), 0.017), 0.004)
        d = smin(d, D.line_dist(q, [V(0.195, -0.520, 0.196), V(0.215, -0.480, 0.196)])[0] - 0.032, 0.020)
        d = smax(d, -cap(q, V(0.200, -0.510, 0.200), V(0.250, -0.540, 0.262), 0.015), 0.006)
        # The pores along its jaws and over its snout.
        for p in pores:
            d = d + 0.013 * np.exp(-(length(q - p) / 0.0135) ** 2)
        d = smin(d, fin(Q), 0.030)
        # Cut off square behind, inside where its body joins on.
        d = smax(d, Q[:, 1] - 0.96, 0.03)
        # Old wounds.
        for pts in slashes:
            r, t = D.line_dist(Q, pts)
            w = np.sin(np.pi * np.clip(t, 0.02, 0.98))
            d = d + w * (0.013 * np.exp(-(r / 0.011) ** 2) - 0.007 * np.exp(-((r - 0.024) / 0.010) ** 2))
        return d
    pores, slashes = [], []

    def onto(a, b):
        """Where a line from a to b first meets the skin."""
        L = np.asarray(a, float) + (np.asarray(b, float) - np.asarray(a, float)) * np.linspace(0, 1, 500)[:, None]
        return L[np.argmax(form(L) < 0.0)]
    found = []
    for k in range(7):
        found.append(onto((1.0, 0.02 - 0.145 * k, 0.095 - 0.004 * k), (0.0, 0.02 - 0.145 * k, 0.085)))
        found.append(onto((1.0, 0.02 - 0.130 * k, -0.300 - 0.034 * k), (0.0, 0.02 - 0.130 * k, -0.290 - 0.036 * k)))
    for k in range(4):
        found.append(onto((0.085, -0.92 + 0.13 * k, 1.0), (0.085, -0.92 + 0.13 * k, 0.0)))
    found2 = []
    for s, x0, y0, dx, dy in ((1, 0.12, -0.16, 0.030, 0.050), (1, 0.20, -0.18, 0.030, 0.050), (1, 0.05, -0.06, 0.028, 0.044), (-1, 0.10, -0.62, 0.014, 0.060)):
        found2.append(np.array([onto((s * (x0 + dx * j), y0 + dy * j, 1.2), (s * (x0 + dx * j), y0 + dy * j, 0.0)) for j in range(7)]))
    pores += found
    slashes += found2
    teeth_ = []
    rnd = random.Random(8)
    for pts, way, n in ((lip_u, -1.0, 17), (lip_l, 1.0, 16)):
        run = np.linspace(0.10, 0.965, n)
        for row_, (dx, dy, k_) in enumerate(((-0.020, 0.018, 1.0), (-0.062, 0.050, 0.62))):
            for j, t in enumerate(run):
                if row_ and j % 2:
                    continue
                i = t * (len(pts) - 1)
                p = pts[int(i)] + (pts[min(int(i) + 1, len(pts) - 1)] - pts[int(i)]) * (i % 1.0)
                L = (0.085 + 0.060 * rnd.random() + (0.085 if j in (n - 3, n - 6) and not row_ else 0.0)) * k_
                if rnd.random() < 0.10:
                    L *= 0.35
                for sx in (1.0, -1.0):
                    b0 = p + V(dx, dy, way * 0.016)
                    tip = b0 + V(0.10 * (0.5 - rnd.random()) * L - 0.12 * L, 0.34 * L + 0.10 * L * rnd.random(), way * L)
                    teeth_.append((b0 * V(sx, 1, 1), tip * V(sx, 1, 1), 0.0165 * k_ ** 0.5 * (1.15 if L > 0.16 else 1.0)))

    def marks(mid):
        q = flat(mid)
        rr = length(q - eye)
        ca = ((q - eye) @ gaze) / np.maximum(rr, 1e-6)
        ball = rr < 0.0885
        inside = (D.limb(mid, *in_, (1, 0, 0), 0.02) < 0.012) & (mid[:, 1] > -1.0)
        gum = np.minimum(D.line_dist(q, lip_u + V(-0.034, 0.028, 0.004))[0], D.line_dist(q, lip_l + V(-0.034, 0.028, -0.004))[0]) < 0.040
        gum &= np.minimum(D.line_dist(q, lip_u)[0], D.line_dist(q, lip_l)[0]) > 0.030
        slit = (D.line_dist(q, gill)[0] < 0.0125)
        cut_ = np.min([D.line_dist(mid, p)[0] for p in slashes[:2]], 0) + 0.006 * noise(mid, 0.03, 4) < 0.0045
        return [("pupil", ball & (ca > 0.945)), ("eye", ball), ("gum", gum & (mid[:, 1] < 0.10)), ("maw", inside | slit | cut_)]

    def masks(Q):
        z = np.interp(Q[:, 1], (-1.0, -0.2, 0.3, 0.8), (0.00, -0.02, -0.06, -0.10))
        pale = step(0.10, -0.20, Q[:, 2] - z + 0.05 * noise(Q, 0.18, 2))
        pale = np.where((Q[:, 2] < -0.12) & (Q[:, 1] < 0.0), np.interp(Q[:, 2] - np.interp(Q[:, 1], (-0.95, -0.2), (-0.52, -0.40)), (-0.06, 0.04), (1.0, 0.45)), pale)
        return np.stack([pale, pale * 0, pale * 0], 1)

    def tints(Q):
        q = flat(Q)
        t = np.ones((len(Q), 3))

        def lay(k, col):
            nonlocal t
            k = np.clip(k, 0, 1)[:, None]
            t = t * (1 - k + k * np.asarray(col, float))
        lay(np.exp(-((length(q - eye) - 0.125) / 0.030) ** 2) * 0.6, (0.42, 0.42, 0.44))
        lay(np.max([np.exp(-(length(q - p) / 0.013) ** 2) for p in pores], 0) * 0.8, (0.25, 0.25, 0.25))
        lay(np.max([np.exp(-((D.line_dist(Q, p)[0] - 0.022) / 0.014) ** 2) for p in slashes], 0) * 0.8, (2.4, 2.1, 1.9))
        lay(np.exp(-(D.line_dist(q, np.concatenate([lip_u[:18] + V(0.012, 0, 0.012)]))[0] / 0.030) ** 2) * 0.5, (1.7, 1.45, 1.35))
        lay(step(0.02, 0.10, Q[:, 2] - np.interp(Q[:, 1], (-0.10, 0.10, 0.40, 0.80), (0.440, 0.450, 0.500, 0.525))) * 0.8, (0.62, 0.62, 0.66))
        return t

    def spare(Q):
        q = flat(Q)
        e = step(0.20, 0.12, length(q - eye))
        m = step(0.09, 0.04, np.minimum(D.line_dist(q, lip_u)[0], D.line_dist(q, lip_l)[0]))
        return np.clip(1.0 - 0.6 * e - 0.45 * m, 0.1, 1.0)
    lo, hi = V(-0.66, -1.18, -0.70), V(0.66, 1.02, 0.80)
    close = lambda Q: (length(flat(Q) - eye) < 0.17) | ((Q[:, 1] < -0.88) & (Q[:, 2] > -0.02))
    c.body([("skin", form)], [], lo, hi, 0.0120, 3300, close, (masks, tints), marks, spare)
    for side, s in SIDES:
        K.mark("eye." + side, (s * 0.34, -0.37, 0.24))
    c.bake_in(c.barnacles([(Vector((0.35, 0.45, 1.2)), Vector((0.25, 0.45, 0.2))), (Vector((-1.0, 0.30, 0.45)), Vector((-0.2, 0.30, 0.15))), (Vector((-0.12, -0.70, 1.0)), Vector((-0.10, -0.70, 0.1)))], seed=4, size=0.030, many=(6, 11), spread=2.8))
    for k, (a, b, r) in enumerate(teeth_):
        m = 0.5 * (a + b) + V(0, -0.10 * np.linalg.norm(b - a), 0)
        c.solid("fang", lambda Q: S.chain(Q, D.spline([a, m, b], 6)[0], [r * 1.15, r, r * 0.86, r * 0.66, r * 0.42, 0.0012]), np.minimum(a, b) - 0.04, np.maximum(a, b) + 0.04, max(0.0045, r * 0.30), "tooth", 9, None, part="kit",
                paint=(None, lambda Q, a=a, b=b: (0.72 + 0.40 * np.clip(length(Q - a) / np.linalg.norm(b - a), 0, 1))[:, None] * np.ones(3)))
    # The hook in the corner of its mouth, and what is left of its line.
    h0 = V(0.330, -0.030, -0.060)
    way = D.spline([h0 + V(-0.075, -0.030, -0.045), h0 + V(-0.050, -0.105, -0.085), h0 + V(0.020, -0.125, -0.080), h0 + V(0.055, -0.060, -0.040), h0 + V(0.070, 0.030, 0.030), h0 + V(0.085, 0.130, 0.110)], 26)[0]
    c.solid("hook", lambda Q: np.minimum(S.line_dist(Q, way)[0] - 0.0160 * (1.0 + 0.10 * noise(Q, 0.02, 3)), np.abs(length((Q - way[-1] - V(0.004, 0.018, 0.016)) @ np.stack([V(1, 0, 0), V(0, 0.75, 0.66)], 1)) - 0.021) + np.abs((Q - way[-1]) @ V(0, -0.66, 0.75)) * 0.9 - 0.0085),
            way.min(0) - 0.05, way.max(0) + 0.06, 0.0055, "rust", 120, None, part="kit")
    ln = D.spline([way[-1] + V(0.004, 0.018, 0.016), way[-1] + V(0.030, 0.070, 0.000), way[-1] + V(0.070, 0.180, -0.080), way[-1] + V(0.090, 0.330, -0.200), way[-1] + V(0.080, 0.430, -0.360), way[-1] + V(0.055, 0.470, -0.520)], 30)[0]
    c.solid("line", lambda Q: S.line_dist(Q, ln)[0] - 0.0100, ln.min(0) - 0.03, ln.max(0) + 0.03, 0.0056, "rope", 110, None, part="kit")
    c.finish()


BUILDERS = {
    "drowned": lambda: build_drowned("a"),
    "drowned_b": lambda: build_drowned("b"),
    "drowned_c": lambda: build_drowned("c"),
    "bloated": build_bloated,
    "smotherer": build_smotherer,
    "crab": build_crab,
    "squid": build_squid,
    "eel_head": build_eel_head,
}
