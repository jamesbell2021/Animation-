"""A figure as a kit of parts, and the casting line that turns it into a mesh and its paint."""
import json
import math
import struct
import numpy as np
import meshoptimizer
import xatlas
from PIL import Image
from scipy import ndimage
from scipy.spatial import Delaunay
from skimage.measure import marching_cubes

import solid
from solid import ADD, CUT, KEEP, TINT, WIDTH, OWN

# Pots of paint. view/miniature.gd mixes them for each side and each name, in this order.
POTS = ["skin", "flush", "hair", "main", "dark", "trim", "hose", "leather", "boots", "wood", "steel", "iron", "brass", "linen",
        "earth", "rim", "grass", "white", "black", "stone", "hide", "mane", "straw", "smock", "arms"]
SLOT = {n: i for i, n in enumerate(POTS)}

# How each material takes paint: wash in the hollows, edge highlight, light from above, brush wander, base tone.
LOOSE = 1.3        # how much coarser than asked a mesh may be. Metal is held to what was asked: a faceted helmet shows.
STYLES = {
    "cloth": (0.72, 0.42, 0.2, 0.03, 0.5), "skin": (0.7, 0.26, 0.17, 0.015, 0.55), "metal": (0.85, 0.62, 0.2, 0.05, 0.47),
    "leather": (0.7, 0.5, 0.16, 0.06, 0.46), "wood": (0.65, 0.4, 0.15, 0.07, 0.5), "hair": (0.8, 0.5, 0.16, 0.02, 0.46),
    "enamel": (0.35, 0.3, 0.1, 0.015, 0.5), "earth": (0.9, 0.5, 0.16, 0.07, 0.46), "eye": (0.25, 0.0, 0.0, 0.0, 0.66),
    "hide": (0.6, 0.42, 0.26, 0.04, 0.5), "arms": (0.6, 0.36, 0.17, 0.02, 0.51),
}


def vec(*a):
    return np.array(a, float)


def unit(v):
    v = np.asarray(v, float)
    return v / (np.linalg.norm(v) + 1e-12)


def frame(y, front=(0, 0, 1)):
    """Axes in rows, with y along the given way and z as near `front` as it can be."""
    y = unit(y)
    f = np.asarray(front, float)
    z = f - y * f.dot(y)
    if np.linalg.norm(z) < 1e-4:
        z = vec(0, 1, 0) - y * y[1] if abs(y[1]) < 0.9 else vec(1, 0, 0) - y * y[0]
    z = unit(z)
    return np.array([np.cross(y, z), y, z])


def turn(axis, a):
    axis = unit(axis)
    c, s = math.cos(a), math.sin(a)
    x, y, z = axis
    return np.array([[c + x * x * (1 - c), x * y * (1 - c) - z * s, x * z * (1 - c) + y * s],
                     [y * x * (1 - c) + z * s, c + y * y * (1 - c), y * z * (1 - c) - x * s],
                     [z * x * (1 - c) - y * s, z * y * (1 - c) + x * s, c + z * z * (1 - c)]])


class Place:
    """Where a group of parts goes: turned, sized and moved."""

    def __init__(self, at=(0, 0, 0), basis=None, size=1.0):
        self.at, self.basis, self.size = np.asarray(at, float), np.eye(3) if basis is None else basis, size

    def __call__(self, p):
        return self.basis @ (np.asarray(p, float) * self.size) + self.at

    def way(self, v):
        return self.basis @ np.asarray(v, float)

    def then(self, inner):
        return Place(self(inner.at), self.basis @ inner.basis, self.size * inner.size)


class Part:
    def __init__(self, kit, style, pot, second, fine, weight, arms, slack):
        self.kit, self.style, self.pot, self.second = kit, style, SLOT[pot], SLOT[second or pot]
        self.fine, self.weight, self.arms, self.slack = fine, weight, arms, slack
        self.lumps = []
        self.place = kit.place
        self.tex = (0, 0.0, 1.0)   # pressed into every lump unless it says otherwise

    def _add(self, kind, at, axes, own, reach, op=ADD, k=0.02, tex=None, second=0.0, strength=1.0):
        s = self.place.size
        l = np.zeros(WIDTH)
        t = tex if tex is not None else self.tex
        l[solid.KIND], l[solid.OP], l[solid.K], l[solid.SECOND] = kind, op, k * s, second
        l[solid.TEX], l[solid.AMP], l[solid.SIZE] = t[0], t[1] * s, t[2] * s
        if op == TINT:
            l[solid.AMP] = strength
        l[solid.ORIGIN:solid.ORIGIN + 3] = self.place(at)
        l[solid.AXES:solid.AXES + 9] = (np.asarray(axes) @ self.place.basis.T).reshape(9)
        l[OWN:OWN + len(own)] = own
        centre, radius = reach
        l[solid.BX:solid.BX + 3] = self.place(centre)
        l[solid.BR] = radius * s + abs(l[solid.AMP] if op != TINT else 0) * 1.5 + 0.002
        self.lumps.append(l)
        return self

    def ball(self, at, r, front=(0, 0, 1), up=(0, 1, 0), **kw):
        r = (r, r, r) if np.isscalar(r) else r
        s = self.place.size
        return self._add(solid.BALL, at, frame(up, front), [v * s for v in r], (at, max(r)), **kw)

    def rod(self, a, b, r0, r1=None, flat=1.0, front=(0, 0, 1), **kw):
        a, b, s = np.asarray(a, float), np.asarray(b, float), self.place.size
        r1 = r0 if r1 is None else r1
        h = max(np.linalg.norm(b - a), abs(r0 - r1) * 1.05 + 1e-4)
        return self._add(solid.ROD, a, frame(b - a, front), [h * s, r0 * s, r1 * s, flat], ((a + b) / 2, h / 2 + max(r0, r1) * max(1, flat)), **kw)

    def box(self, at, size, r=0.006, taper=(1, 1), up=(0, 1, 0), front=(0, 0, 1), **kw):
        h, s = [v / 2 for v in size], self.place.size
        return self._add(solid.BOX, at, frame(up, front), [h[0] * s, h[1] * s, h[2] * s, r * s, taper[0], taper[1]],
                         (at, math.sqrt((h[0] * max(1, taper[0])) ** 2 + h[1] ** 2 + (h[2] * max(1, taper[1])) ** 2)), **kw)

    def drum(self, a, b, r0, r1=None, r=0.004, flat=1.0, front=(0, 0, 1), **kw):
        a, b, s = np.asarray(a, float), np.asarray(b, float), self.place.size
        r1 = r0 if r1 is None else r1
        h = np.linalg.norm(b - a) / 2
        return self._add(solid.DRUM, (a + b) / 2, frame(b - a, front), [h * s, r0 * s, r1 * s, r * s, flat], ((a + b) / 2, math.hypot(h, max(r0, r1) * max(1, flat))), **kw)

    def ring(self, at, rx, rz, r, tall=0.0, up=(0, 1, 0), front=(0, 0, 1), **kw):
        s = self.place.size
        return self._add(solid.RING, at, frame(up, front), [rx * s, rz * s, r * s, tall * s], (at, max(rx, rz) + r + tall), **kw)

    def bend(self, a, b, c, r0, r1=None, flat=1.0, front=(0, 0, 1), **kw):
        a, b, c, s = (np.asarray(v, float) for v in (a, b, c, self.place.size))
        r1 = r0 if r1 is None else r1
        f = frame((0, 1, 0), front) if flat != 1.0 else np.eye(3)
        o = (a + c) / 2
        own = np.concatenate([(f @ (v - o)) * s for v in (a, b, c)] + [[r0 * s, r1 * s, flat]])
        mid = (a + 2 * b + c) / 4
        reach = max(np.linalg.norm(v - mid) for v in (a, c, (a + b) / 2, (b + c) / 2)) + max(r0, r1) * max(1, flat)
        return self._add(solid.BEND, o, f, own, (mid, reach), **kw)

    def plate(self, at, points, thick, up=(0, 1, 0), front=(0, 0, 1), bevel=0.0, bow=0.0, r=0.003, **kw):
        s = self.place.size
        pts = np.asarray(points, float) * s
        first = self.kit.store(pts)
        far = np.abs(points).max(0)
        return self._add(solid.PLATE, at, frame(up, front), [first, len(pts), thick * s, bevel, bow / s, r * s],
                         (at, math.hypot(far[0], far[1]) + thick + abs(bow) * far[0] ** 2), **kw)

    def loft(self, rings, at=(0, 0, 0), up=(0, 1, 0), front=(0, 0, 1), folds=0, phase=0.0, shell=0.0, r=0.006, gap=(0, 0), box=2.0, **kw):
        """Rings are (y, rx, rz[, cx, cz[, fold]]), from the bottom up."""
        s = self.place.size
        full = np.array([tuple(q) + (0,) * (6 - len(q)) for q in rings], float)
        first = self.kit.store(full * s)
        f = frame(up, front)
        mid = (full[0, 0] + full[-1, 0]) / 2
        reach = max(math.hypot(q[0] - mid, max(q[1] + abs(q[3]), q[2] + abs(q[4])) * (1.12 if box != 2 else 1.0) + q[5] * 1.3) for q in full)
        return self._add(solid.LOFT, at, f, [first, len(full), folds, phase, shell * s, r * s, gap[0], gap[1], box], (np.asarray(at, float) + f[1] * mid, reach), **kw)


class Kit:
    def __init__(self):
        self.parts, self.place, self._pool, self._used = [], Place(), [], 0

    def store(self, a):
        a = np.asarray(a, float).reshape(-1)
        self._pool.append(a)
        self._used += len(a)
        return self._used - len(a)

    def part(self, style, pot, second=None, fine=0.011, weight=1.0, arms=None, slack=0.0032):
        """fine: how small a thing the mesh must follow. weight: share of the paint's texels. slack: how far the
        finished mesh may stray from the sculpt. arms: (centre, x, y, width, height) of a coat of arms."""
        if arms:
            c, x, y, w, h = arms
            arms = (self.place(c), self.place.way(unit(x)), self.place.way(unit(y)), w * self.place.size, h * self.place.size)
        p = Part(self, style, pot, second, fine, weight, arms, slack)
        self.parts.append(p)
        return p

    class _At:
        def __init__(self, kit, place):
            self.kit, self.place = kit, place

        def __enter__(self):
            self.old = self.kit.place
            self.kit.place = self.old.then(self.place)

        def __exit__(self, *_):
            self.kit.place = self.old

    def at(self, *a, **kw):
        return Kit._At(self, Place(*a, **kw))

    # ------------------------------------------------------------ casting

    def freeze(self):
        self.parts = [p for p in self.parts if p.lumps]
        L = np.array([l for p in self.parts for l in p.lumps])
        for i, p in enumerate(self.parts):
            for l in p.lumps:
                l[solid.PART] = i
        ends = np.cumsum([len(p.lumps) for p in self.parts])
        spans = np.stack([ends - [len(p.lumps) for p in self.parts], ends], 1).astype(np.int64)
        bounds = []
        self.boxes = []
        for p in self.parts:
            solidly = [l for l in p.lumps if l[solid.OP] == ADD]
            lo = np.min([l[solid.BX:solid.BX + 3] - l[solid.BR] for l in solidly], 0) - 0.012
            hi = np.max([l[solid.BX:solid.BX + 3] + l[solid.BR] for l in solidly], 0) + 0.012
            for l in p.lumps:
                if l[solid.OP] == KEEP:
                    lo = np.maximum(lo, l[solid.BX:solid.BX + 3] - l[solid.BR] - 0.012)
                    hi = np.minimum(hi, l[solid.BX:solid.BX + 3] + l[solid.BR] + 0.012)
            self.boxes.append((lo, hi))
            c = (lo + hi) / 2
            bounds.append([*c, np.linalg.norm(hi - c)])
        return L, spans, np.array(bounds), np.concatenate(self._pool + [np.zeros(1)])

    def cast(self, size=512, trim=1.0):
        L, spans, bounds, pool = self.freeze()
        verts, faces, owner, count = [], [], [], 0
        for i, p in enumerate(self.parts):
            flat = [l for l in p.lumps if l[solid.KIND] == solid.PLATE and l[solid.OP] == ADD]
            v, t = np.zeros((0, 3)), np.zeros((0, 3), int)
            for l in flat:
                v2, t2 = plate(l, pool)
                v, t = np.concatenate([v, v2]), np.concatenate([t, t2 + len(v)])
            if len(flat) < sum(l[solid.OP] == ADD for l in p.lumps):
                rest = np.array([l for l in p.lumps if not any(l is f for f in flat)])
                lo, hi = self.boxes[i]
                step = p.fine * p.place.size
                n = np.ceil((hi - lo) / step).astype(int) + 1
                f = solid.field(rest, 0, len(rest), pool, lo, step, *n)
                v2, t2, _, _ = marching_cubes(f, 0.0)
                v2, _ = solid.settle(rest, 0, len(rest), pool, (v2 * step + lo).astype(float))
                v, t = np.concatenate([v, v2]), np.concatenate([t, t2 + len(v)])
            hidden = solid.buried(L, spans, bounds, pool, v.astype(float), i, 0.008 * p.place.size)
            t = t[~hidden[t].all(1)]
            if len(t) == 0:
                continue
            v, t = tidy(v, t)
            idx = t.astype(np.uint32).reshape(-1)
            out = np.zeros_like(idx)
            v = np.ascontiguousarray(v, np.float32)
            k = meshoptimizer.simplify(out, idx, v, target_index_count=36, target_error=p.slack * (1.0 if p.style == "metal" else LOOSE) * trim * p.place.size,
                                       options=meshoptimizer.SIMPLIFY_ERROR_ABSOLUTE | meshoptimizer.SIMPLIFY_PRUNE)
            v, t = tidy(v, out[:k].reshape(-1, 3))
            if len(t) == 0:
                continue
            verts.append(v); faces.append(t + count); owner.append(np.full(len(v), i)); count += len(v)
        v, t, own = np.concatenate(verts), np.concatenate(faces), np.concatenate(owner)
        nrm = np.zeros_like(v)
        for i in np.unique(own):
            nrm[own == i] = solid.settle(L, *spans[i], pool, v[own == i].astype(float))[1]
        # Unwrap. Parts that matter more are blown up first, so that they are given more of the sheet.
        weights = np.array([p.weight for p in self.parts])[own][:, None]
        atlas = xatlas.Atlas()
        atlas.add_mesh((v * weights).astype(np.float32), t.astype(np.uint32), nrm.astype(np.float32))
        charts, pack = xatlas.ChartOptions(), xatlas.PackOptions()
        charts.max_cost = 4.0
        pack.resolution, pack.padding, pack.bilinear = size, 2, True
        pack.bruteForce = False
        atlas.generate(charts, pack)
        assert atlas.atlas_count == 1, atlas.atlas_count
        remap, t, uv = atlas[0]
        v, nrm, own = v[remap], nrm[remap], own[remap]
        t = np.asarray(t, np.int64)
        # Paint every texel where it lies on the figure.
        who, w = solid.fill(uv.astype(float), t, size)
        yy, xx = np.nonzero(who >= 0)
        tri, b1, b2 = t[who[yy, xx]], w[yy, xx, 0:1], w[yy, xx, 1:2]
        pts = v[tri[:, 0]] * (1 - b1 - b2) + v[tri[:, 1]] * b1 + v[tri[:, 2]] * b2
        styles = np.array([STYLES[p.style] for p in self.parts])
        pts, whose = pts.astype(float), own[tri[:, 0]].astype(np.int64)
        few = np.nonzero((yy % 2 == 0) & (xx % 2 == 0))[0]
        light = solid.share(yy, xx, few, solid.daylight(L, spans, bounds, pool, pts[few], whose[few]), whose, size)
        job = solid.paint(L, spans, bounds, pool, pts, whose, styles, light)
        sheet = np.zeros((size, size, 5), np.float32)
        sheet[yy, xx] = job
        bare = who < 0
        near = ndimage.distance_transform_edt(bare, return_distances=False, return_indices=True)
        sheet = sheet[near[0], near[1]]
        self.mesh = (v.astype(np.float32), nrm.astype(np.float32), uv.astype(np.float32), t.astype(np.uint32), own)
        self.sheet = sheet
        self.used = 1 - bare.mean()
        return self

    def save(self, path):
        v, n, uv, t, own = self.mesh
        assert len(v) < 65536
        # Small numbers in as few bytes as they need. Paint pots are bytes that stand for themselves, times 255.
        pots = np.array([(SLOT["arms"] if p.arms else p.pot, p.second, 0, 0) for p in self.parts], np.uint8)[own]
        arms = np.zeros((len(v), 2))
        for i, p in enumerate(self.parts):
            if p.arms:
                c, x, y, w, h = p.arms
                m = own == i
                arms[m] = np.stack([(v[m] - c) @ x / w + 0.5, 0.5 - (v[m] - c) @ y / h], 1)
        short = lambda a: np.round(np.clip(a, 0, 1) * 65535).astype(np.uint16)
        glb(path + ".glb", [("POSITION", v, 3), ("NORMAL", n, 3), ("TEXCOORD_0", short(uv), 2), ("TEXCOORD_1", pots, 2)] + ([("TEXCOORD_2", short(arms), 2)] if any(p.arms for p in self.parts) else []), [t] + coarser(v, t))
        byte = lambda a: np.clip(np.round(a * 255), 0, 255).astype(np.uint8)
        Image.fromarray(byte(self.sheet[:, :, 0]), "L").save(path + "_tone.webp", quality=92, method=6)
        Image.fromarray(byte(np.round(self.sheet[:, :, 1] * 15) / 15), "L").save(path + "_mask.png", optimize=True)
        Image.fromarray(byte(self.sheet[:, :, 2:] * 0.5 + 0.5), "RGB").save(path + "_form.webp", quality=88, method=6)


def plate(l, pool):
    """A blade or a shield, cut out clean. Meshing one from the inside out would leave its edges ragged."""
    first, n, thick, bevel, bow = int(l[OWN]), int(l[OWN + 1]), *l[OWN + 2:OWN + 5]
    rim = pool[first:first + n * 2].reshape(-1, 2)
    gap = 0.018 if bevel > 0 else 0.035
    edge = []
    for a, b in zip(rim, np.roll(rim, -1, 0)):
        m = max(1, int(np.ceil(np.linalg.norm(b - a) / gap)))
        edge += [a + (b - a) * i / m for i in range(m)]
    edge = np.array(edge)

    def depth(p):       # how far inside the outline
        a, b = rim, np.roll(rim, -1, 0)
        e = b - a
        t = np.clip(((p[:, None] - a) * e).sum(2) / ((e * e).sum(1) + 1e-12), 0, 1)
        d = np.linalg.norm(p[:, None] - a - e * t[:, :, None], axis=2).min(1)
        over = (a[:, 1] > p[:, None, 1]) != (b[:, 1] > p[:, None, 1])
        x = (b[:, 0] - a[:, 0]) * (p[:, None, 1] - a[:, 1]) / (b[:, 1] - a[:, 1] + 1e-12) + a[:, 0]
        return np.where((over & (p[:, None, 0] < x)).sum(1) % 2 == 1, d, -d)

    lo, hi = rim.min(0), rim.max(0)
    g = np.stack(np.meshgrid(np.arange(lo[0], hi[0], gap), np.arange(lo[1], hi[1], gap)), 2).reshape(-1, 2)
    p = np.concatenate([edge, g[depth(g) > gap * 0.45]])
    t = Delaunay(p).simplices
    t = t[depth(p[t].mean(1)) > 1e-5]
    a, b, c = p[t[:, 0]], p[t[:, 1]], p[t[:, 2]]
    back = (b[:, 0] - a[:, 0]) * (c[:, 1] - a[:, 1]) - (b[:, 1] - a[:, 1]) * (c[:, 0] - a[:, 0]) < 0
    t[back] = t[back][:, ::-1]
    half = np.minimum(thick / 2, np.maximum(depth(p), 0) * bevel + solid.EDGE) if bevel > 0 else np.full(len(p), thick / 2)
    z = -bow * p[:, 0] ** 2
    v = np.concatenate([np.column_stack([p, z + half]), np.column_stack([p, z - half])])
    m, i = len(p), np.arange(len(edge))
    j = np.roll(i, -1)
    if (rim[:, 0] * np.roll(rim[:, 1], -1) - rim[:, 1] * np.roll(rim[:, 0], -1)).sum() < 0:
        i, j = j, i
    t = np.concatenate([t, t[:, ::-1] + m, np.column_stack([i, i + m, j + m]), np.column_stack([i, j + m, j])])
    return v @ l[solid.AXES:solid.AXES + 9].reshape(3, 3) + l[solid.ORIGIN:solid.ORIGIN + 3], t


def tidy(v, t):
    """Drops the corners nothing uses."""
    used, t = np.unique(t, return_inverse=True)
    return v[used], t.reshape(-1, 3)


FAR = (0.006, 0.012, 0.025, 0.05)      # how far each of the coarser meshes strays, for seeing from further and further off


def coarser(v, t):
    """The same mesh with fewer and fewer triangles, using some of the same corners. Godot can do this as it imports,
    but stops at every seam in the paint, and these are nothing but seams."""
    idx, out = t.astype(np.uint32).reshape(-1), []
    for far in FAR:
        o = np.zeros_like(idx)
        k = meshoptimizer.simplify(o, idx, v, target_index_count=36, target_error=far, options=meshoptimizer.SIMPLIFY_ERROR_ABSOLUTE | meshoptimizer.SIMPLIFY_PRUNE)
        # Godot throws out corners that a surface doesn't use, and then the lists no longer agree on which is which. So
        # each of those is mentioned, in a triangle of no size, which figures/thin_out.gd takes out again.
        spare = np.setdiff1d(np.arange(len(v), dtype=np.uint32), o[:k])
        out.append(np.concatenate([o[:k], np.repeat(spare, 3)]))
    return out


def glb(path, streams, meshes):
    """One set of corners, and several lists of triangles between them."""
    blob, views, access = b"", [], []

    def put(a, target, kind, **more):
        nonlocal blob
        stride = {"byteStride": a.strides[0]} if a.ndim > 1 else {}
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": a.nbytes, "target": target, **stride})
        code = {np.dtype(np.float32): 5126, np.dtype(np.uint16): 5123, np.dtype(np.uint32): 5125, np.dtype(np.uint8): 5121}[a.dtype]
        access.append({"bufferView": len(views) - 1, "componentType": code, "count": len(a), "type": kind, **more})
        blob += a.tobytes()
        blob += b"\0" * (-len(blob) % 4)
        return len(access) - 1

    attr = {}
    for name, a, wide in streams:
        a = np.ascontiguousarray(a)
        more = {"min": a.min(0).tolist(), "max": a.max(0).tolist()} if name == "POSITION" else {}
        if a.dtype != np.float32:
            more["normalized"] = True
        attr[name] = put(a, 34962, "VEC%d" % wide, **more)
    index = [put(np.ascontiguousarray(m.reshape(-1), np.uint16), 34963, "SCALAR") for m in meshes]
    head = json.dumps({"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0, "name": "Figure"}],
                       "meshes": [{"name": "Figure", "primitives": [{"attributes": attr, "indices": i} for i in index]}],
                       "buffers": [{"byteLength": len(blob)}], "bufferViews": views, "accessors": access}, separators=(",", ":")).encode()
    head += b" " * (-len(head) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(head) + len(blob)))
        f.write(struct.pack("<II", len(head), 0x4E4F534A) + head)
        f.write(struct.pack("<II", len(blob), 0x004E4942) + blob)
