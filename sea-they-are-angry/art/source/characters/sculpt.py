"""Sculpting tools for build_keepers.py: solid forms blended together as distance fields
(faces, hands, boots), folds of cloth laid along lines, and locks of hair combed over a
form. Only numpy and Blender; nothing here knows about keepers.

A field is a function f(P) -> d: P is (n, 3) points, d is about how far each lies outside
the form (negative inside).
"""

import math

import numpy as np


def V(*a):
    return np.array(a, dtype=float)


# ---------------------------------------------------------------- fields

def length(p):
    return np.sqrt((p * p).sum(-1))


def ell(P, c, r, R=None):
    """An ellipsoid of radii r; R (3x3) turns it."""
    q = P - np.asarray(c, float)
    if R is not None:
        q = q @ np.asarray(R, float)
    r = np.asarray(r, float)
    k0 = length(q / r)
    k1 = length(q / (r * r))
    return np.where(k1 > 1e-9, k0 * (k0 - 1.0) / np.maximum(k1, 1e-9), -r.min())


def seg(P, a, b):
    """Distance to a segment, and how far along it (0 to 1)."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    ab = b - a
    t = np.clip(((P - a) @ ab) / max(float(ab @ ab), 1e-12), 0.0, 1.0)
    return length(P - a - t[:, None] * ab), t


def cap(P, a, b, ra, rb=None):
    """A round-ended stick from a to b, tapering from ra to rb."""
    d, t = seg(P, a, b)
    return d - (ra + ((ra if rb is None else rb) - ra) * t)


def chain(P, pts, rs, k=0.0):
    """A stick through several points, its radius given at each."""
    out = None
    for i in range(len(pts) - 1):
        d = cap(P, pts[i], pts[i + 1], rs[i], rs[i + 1])
        out = d if out is None else (np.minimum(out, d) if k <= 0 else smin(out, d, k))
    return out


def line_dist(P, pts):
    """Distance to a polyline, and how far along the whole of it (0 to 1)."""
    pts = np.asarray(pts, float)
    ls = np.sqrt(((pts[1:] - pts[:-1]) ** 2).sum(1))
    tot = max(ls.sum(), 1e-9)
    best = np.full(len(P), 1e9)
    at = np.zeros(len(P))
    run = 0.0
    for i in range(len(pts) - 1):
        d, t = seg(P, pts[i], pts[i + 1])
        near = d < best
        best = np.where(near, d, best)
        at = np.where(near, (run + t * ls[i]) / tot, at)
        run += ls[i]
    return best, at


def box(P, c, half, r=0.0, R=None):
    q = P - np.asarray(c, float)
    if R is not None:
        q = q @ np.asarray(R, float)
    q = np.abs(q) - (np.asarray(half, float) - r)
    return length(np.maximum(q, 0.0)) + np.minimum(q.max(-1), 0.0) - r


def smin(a, b, k):
    """Union, with a fillet of about k."""
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
    return b + (a - b) * h - k * h * (1.0 - h)


def smax(a, b, k):
    return -smin(-a, -b, k)


def crease(P, d, pts, w, depth):
    """Press a groove (or, with a negative depth, raise a ridge) along a line."""
    r, _ = line_dist(P, pts)
    return d + depth * np.exp(-(r / w) ** 2)


def dent(P, d, c, r, depth):
    """Press the surface in round a point (out, with a negative depth)."""
    q = (P - np.asarray(c, float)) / np.asarray(r, float)
    return d + depth * np.exp(-(q * q).sum(-1))


def gradient(f, P, e=0.0008):
    g = np.empty_like(P)
    for i in range(3):
        o = np.zeros(3)
        o[i] = e
        g[:, i] = f(P + o) - f(P - o)
    return g / np.maximum(length(g), 1e-12)[:, None]


def mesh_field(f, lo, hi, h, coarse=4, polish=2):
    """The surface of a field inside a box, as (vertices, quads): surface nets on a grid
    of step h, looked at closely only near the surface."""
    lo, hi = np.asarray(lo, float), np.asarray(hi, float)
    cells = np.maximum(np.ceil((hi - lo) / (h * coarse)).astype(int), 1)
    n = cells * coarse + 1

    def grid(shape, step):
        ax = [lo[i] + step * np.arange(shape[i]) for i in range(3)]
        return np.stack(np.meshgrid(*ax, indexing='ij'), -1).reshape(-1, 3)

    def run(P):
        return np.concatenate([f(P[i:i + 300000]) for i in range(0, len(P), 300000)])
    C = run(grid(cells + 1, h * coarse)).reshape(cells + 1)
    near = np.zeros(cells, bool)
    signs = []
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                c = C[dx:cells[0] + dx, dy:cells[1] + dy, dz:cells[2] + dz]
                near |= np.abs(c) < h * coarse * 2.0
    want = np.zeros(n, bool)
    for i, j, k in np.argwhere(near):
        want[i * coarse:(i + 1) * coarse + 1, j * coarse:(j + 1) * coarse + 1, k * coarse:(k + 1) * coarse + 1] = True
    big = np.repeat(np.repeat(np.repeat(C[:-1, :-1, :-1], coarse, 0), coarse, 1), coarse, 2)
    D = np.pad(big, ((0, 1), (0, 1), (0, 1)), mode='edge')
    idx = np.argwhere(want)
    D[want] = run(lo + idx * h)
    D[D == 0.0] = 1e-9
    ins = D < 0
    m = n - 1
    corner = lambda A, o: A[o[0]:m[0] + o[0], o[1]:m[1] + o[1], o[2]:m[2] + o[2]]
    offs = [(a, b, c) for a in (0, 1) for b in (0, 1) for c in (0, 1)]
    cnt = sum(corner(ins, o).astype(int) for o in offs)
    act = np.argwhere((cnt > 0) & (cnt < 8))
    vid = -np.ones(m, int)
    vid[tuple(act.T)] = np.arange(len(act))
    pos = np.zeros((len(act), 3))
    num = np.zeros(len(act))
    for a in offs:
        for ax in range(3):
            if a[ax]:
                continue
            b = list(a)
            b[ax] = 1
            da = D[act[:, 0] + a[0], act[:, 1] + a[1], act[:, 2] + a[2]]
            db = D[act[:, 0] + b[0], act[:, 1] + b[1], act[:, 2] + b[2]]
            cr = (da < 0) != (db < 0)
            t = np.where(cr, da / np.where(cr, da - db, 1.0), 0.0)
            p = np.tile(np.array(a, float), (len(act), 1))
            p[:, ax] = t
            pos += np.where(cr[:, None], p, 0.0)
            num += cr
    verts = lo + (act + pos / num[:, None]) * h
    faces = []
    for ax in range(3):
        u, v = (ax + 1) % 3, (ax + 2) % 3
        sl0 = [slice(None)] * 3
        sl1 = [slice(None)] * 3
        sl0[ax], sl1[ax] = slice(0, m[ax]), slice(1, m[ax] + 1)
        ch = ins[tuple(sl0)] != ins[tuple(sl1)]
        e = np.argwhere(ch)
        e = e[(e[:, u] > 0) & (e[:, u] < m[u]) & (e[:, v] > 0) & (e[:, v] < m[v])]
        if not len(e):
            continue
        out = ins[tuple(e.T)]
        q = []
        for du, dv in ((-1, -1), (0, -1), (0, 0), (-1, 0)):
            c = e.copy()
            c[:, u] += du
            c[:, v] += dv
            q.append(vid[tuple(c.T)])
        q = np.stack(q, 1)
        q[~out] = q[~out][:, ::-1]
        faces.append(q)
    for _ in range(polish):
        g = gradient(f, verts, h * 0.4)
        verts = verts - g * np.clip(f(verts), -0.4 * h, 0.4 * h)[:, None] * 0.8
    return verts, np.concatenate(faces)


# ---------------------------------------------------------------- cloth

def ease_ends(t, k=0.25):
    e = np.clip(np.minimum(t, 1.0 - t) / k, 0.0, 1.0)
    return e * e * (3.0 - 2.0 * e)


class Fold:
    """One fold of cloth: a crest along a line of points, `w` metres to its foot each side,
    `amp` metres high, with a valley beside it; `sag` slumps the crest downhill so the
    cloth hangs over itself. A negative amp presses a tuck in."""

    def __init__(self, pts, w, amp, sag=0.0, ends=0.3, sharp=1.35):
        self.pts, self.w, self.amp, self.sag, self.ends, self.sharp = pts, w, amp, sag, ends, sharp


# Cloth folds about as deep as a third of their width.
GAIN = 1.75


def fold_shift(co, no, folds):
    """How far each vertex moves under a set of folds: along the normals, and down where a
    fold sags. Crests don't pile up on each other: the biggest wins, the rest add a third."""
    up = np.zeros(len(co))
    top = np.zeros(len(co))
    down = np.zeros(len(co))
    for f in folds:
        amp = f.amp * GAIN
        lo = np.min(np.asarray(f.pts, float), 0) - f.w * 2.2
        hi = np.max(np.asarray(f.pts, float), 0) + f.w * 2.2
        sel = np.nonzero(((co > lo) & (co < hi)).all(1))[0]
        if not len(sel):
            continue
        d, t = line_dist(co[sel], f.pts)
        r = d / f.w
        e = ease_ends(t, f.ends)
        crest = np.clip(1.0 - r, 0.0, 1.0) ** f.sharp
        valley = np.exp(-((r - 1.2) / 0.42) ** 2)
        h = amp * e * (crest - 0.4 * valley)
        up[sel] += h * 0.35
        big = np.abs(h) > np.abs(top[sel])
        top[sel] = np.where(big, h, top[sel])
        down[sel] += abs(amp) * f.sag * e * crest
    out = no * (up + top * 0.65)[:, None]
    out[:, 2] -= down
    return out


# ---------------------------------------------------------------- hair

def comb(f, p0, flow, n, step, lift, free=1.0):
    """A lock's path: from p0 along flow(p) for n steps, held `lift(t)` off the form f
    until `free` of the way along, and from there loose. Returns (points, normals)."""
    p = np.asarray(p0, float).reshape(1, 3)
    pts, nrm = [], []
    g = gradient(f, p)
    p = p - g * (f(p)[:, None] - lift(0.0))
    for i in range(n + 1):
        t = i / n
        g = gradient(f, p)
        pts.append(p[0].copy())
        nrm.append(g[0].copy())
        d = np.asarray(flow(p[0], t), float).reshape(1, 3)
        if t < free:
            d = d - g * (d * g).sum()
        d = d / max(float(length(d)[0]), 1e-9)
        p = p + d * step
        if t < free:
            g = gradient(f, p)
            p = p - g * (f(p)[:, None] - lift((i + 1) / n))
    return np.array(pts), np.array(nrm)


def lock_mesh(pts, nrm, width, thick, ridge=0.2, under=False):
    """A lock of hair as a blade through pts: `width` and `thick` are functions of t. Its
    face is three planes with the ridge off centre, so it reads as a chiselled clump; it
    has no underside (it lies on the hair beneath) unless `under`, for one that hangs
    free. Returns (vertices, faces)."""
    n = len(pts)
    verts, faces = [], []
    for i in range(n):
        t = i / (n - 1)
        a, b = pts[max(i - 1, 0)], pts[min(i + 1, n - 1)]
        T = (b - a) / max(np.linalg.norm(b - a), 1e-9)
        N = nrm[i] - T * (nrm[i] @ T)
        N /= max(np.linalg.norm(N), 1e-9)
        B = np.cross(T, N)
        w, h = width(t) * 0.5, thick(t)
        p = pts[i]
        verts += [p + B * w - N * h * 0.6, p + B * w * (ridge + 0.38) + N * h * 0.85, p + B * w * (ridge - 0.42) + N * h, p - B * w - N * h * 0.6]
    for i in range(n - 1):
        for j in range(4 if under else 3):
            k = (j + 1) % 4
            faces.append((i * 4 + j + 4, i * 4 + k + 4, i * 4 + k, i * 4 + j))
    if under:
        faces += [(0, 1, 2, 3), (n * 4 - 1, n * 4 - 2, n * 4 - 3, n * 4 - 4)]
    return np.array(verts), faces
