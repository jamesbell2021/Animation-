"""Builds the kraken in Blender: its head and one arm, and their painted textures.

    blender -b -P art/source/characters/build_kraken.py -- <out_dir> [--quick]

Writes into <out_dir> (art/characters/kraken unless told):
  kraken.glb                 the meshes: head, lid_upper, lid_lower, beak_upper,
                             beak_lower, arm (no materials: the game sets its shaders)
  kraken_head_albedo.png     2048, painted; alpha is roughness
  kraken_head_normal.png     2048, in the head's own space (not tangent space); where its
                             alpha is nought the mesh's own normals serve
  kraken_arm_albedo.png      1024, painted; alpha is roughness. Arm above, suckers below
  kraken_arm_normal.png      1024, tangent space

How it is made:

- The head is sculpted as a solid field (`head_field`): the mantle's bag, the skull, the
  eye turrets, the brows, the arms' shoulders and the lips are simple solids melted into
  one another, with folds, wrinkles, warts and scars cut into the surface. A dense skin is
  drawn over it (`surface_nets`) and collapsed to the triangle budget.
- The paint is worked out for every texel in the head's own space, on the sculpt itself
  (`paint_head`): dark creases, worn ridges, broad blotches, old scars, pale toward the
  water. So the detail the triangles cannot hold is painted in, as on the other creatures.
- The arm is modelled straight, lying along -Z with its back up, at its natural length.
  The game bends it along a curve in a shader (scenes/enemies/kraken_arm.gdshader), so it has
  real suckers and never a seam or a kink.

Everything here is in the game's own axes (x its right, y up, -z the way it faces);
`to_blender` turns it round for the export.
"""

import math
import os
import sys
from concurrent.futures import ThreadPoolExecutor

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
QUICK = "--quick" in ARGV
ARGV = [a for a in ARGV if not a.startswith("--")]
OUT = ARGV[0] if ARGV else os.path.join(os.path.dirname(__file__), "..", "..", "characters", "kraken")
HEAD_TEX = 1024 if QUICK else 2048
ARM_TEX = 1024
HEAD_TRIS = 16000
CELL = 0.12 if QUICK else 0.075

# ---- the colours (sRGB) ----
DEEP = (0.055, 0.075, 0.085)
SKIN = (0.135, 0.185, 0.19)
SLATE = (0.25, 0.32, 0.31)
PLUM = (0.25, 0.13, 0.13)
PALE = (0.50, 0.49, 0.40)
BELLY = (0.62, 0.52, 0.43)
SUCKER = (0.78, 0.68, 0.56)
SCAR = (0.60, 0.56, 0.50)
HORN = (0.17, 0.12, 0.09)
HORN_EDGE = (0.66, 0.50, 0.30)
MAW = (0.50, 0.13, 0.12)
SHELL = (0.70, 0.68, 0.60)
WEED = (0.12, 0.17, 0.06)
WEED_TIP = (0.32, 0.31, 0.10)

# ---- where the game puts things (kraken_body.gd): keep these the same there ----
EYE_AT = np.array([2.5, 3.05, -2.75])
EYE_R = 1.05
GAZE = np.array([0.46, 0.34, -0.82])
BROW_TILT = 0.2
ARM_ANGLES = [-22.5, 22.5, -67.5, 67.5, -112.5, 112.5, -157.5, 157.5]
BEAK_AT = np.array([0.0, -0.95, -2.75])
BEAK_DIR = np.array([0.0, -0.45, -0.89])
ARM_LEN = 20.0
ARM_THICK = 1.28
ARM_TIP = 0.10


def unit(v):
    v = np.asarray(v, dtype=np.float64)
    return v / np.linalg.norm(v)


# The bottom of the head's sheet, for the barnacles' and the weed's own patches.
STRIP_LOW = 0.07
# Metres of weed hanging free that the second UV's whole height stands for (HANG_MOST in
# scenes/enemies/kraken_head.gdshader).
HANG_MOST = 4.0


def eye_axes(side):
    """The eye rig's axes as the game builds them: looking_at(gaze), then rolled."""
    f = unit(GAZE * np.array([side, 1, 1]))
    r = unit(np.cross(f, [0, 1, 0]))
    u = np.cross(r, f)
    # rotate_object_local(FORWARD, a): about the rig's own -Z, which is the gaze.
    a = BROW_TILT * side
    r2 = r * math.cos(a) + np.cross(f, r) * math.sin(a)
    u2 = u * math.cos(a) + np.cross(f, u) * math.sin(a)
    return r2, u2, -f


# ------------------------------------------------------------------ noise

_perm = np.random.RandomState(1944).permutation(256).astype(np.int32)
_perm = np.concatenate([_perm, _perm, _perm])
_grad = np.random.RandomState(7).normal(size=(256, 3)).astype(np.float32)
_grad /= np.linalg.norm(_grad, axis=1, keepdims=True)


def noise(p, freq=1.0, seed=0.0):
    """Gradient noise, about -0.7 to 0.7."""
    q = (p * freq + np.array([seed * 17.13, seed * 5.71, seed * 9.37], np.float32)).astype(np.float32)
    i = np.floor(q).astype(np.int32)
    f = q - i
    w = f * f * f * (f * (f * 6 - 15) + 10)
    i &= 255
    out = np.zeros(len(p), np.float32)
    for dx in (0, 1):
        a = _perm[i[:, 0] + dx]
        wx = w[:, 0] if dx else 1 - w[:, 0]
        for dy in (0, 1):
            b = _perm[a + i[:, 1] + dy]
            wy = w[:, 1] if dy else 1 - w[:, 1]
            for dz in (0, 1):
                g = _grad[_perm[b + i[:, 2] + dz]]
                wz = w[:, 2] if dz else 1 - w[:, 2]
                out += wx * wy * wz * (g[:, 0] * (f[:, 0] - dx) + g[:, 1] * (f[:, 1] - dy) + g[:, 2] * (f[:, 2] - dz))
    return out * 1.35


def fbm(p, freq, octaves=3, seed=0.0):
    out, a = 0.0, 1.0
    for k in range(octaves):
        out = out + a * noise(p, freq * 2 ** k, seed + k)
        a *= 0.5
    return out


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


# ------------------------------------------------------------------ solids

def melt(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b + (a - b) * h - k * h * (1 - h)


def carve(a, b, k):
    return -melt(-a, b, k)


def ball(p, c, r):
    return np.linalg.norm(p - np.asarray(c, np.float32), axis=1) - r


def egg(p, c, r, pitch=0.0):
    q = p - np.asarray(c, np.float32)
    if pitch:
        cs, sn = math.cos(pitch), math.sin(pitch)
        q = np.stack([q[:, 0], q[:, 1] * cs + q[:, 2] * sn, -q[:, 1] * sn + q[:, 2] * cs], 1)
    r = np.asarray(r, np.float32)
    k0 = np.linalg.norm(q / r, axis=1)
    k1 = np.linalg.norm(q / (r * r), axis=1) + 1e-6
    return k0 * (k0 - 1.0) / k1


def bone(p, a, b, ra, rb=None):
    """A capsule whose radius runs from ra to rb. Returns distance."""
    a, b = np.asarray(a, np.float32), np.asarray(b, np.float32)
    d = b - a
    t = np.clip((p - a) @ d / float(d @ d), 0, 1)
    rb = ra if rb is None else rb
    return np.linalg.norm(p - a - t[:, None] * d, axis=1) - (ra + (rb - ra) * t)


def arc(p, pts, rs):
    d = None
    for k in range(len(pts) - 1):
        e = bone(p, pts[k], pts[k + 1], rs[k], rs[k + 1])
        d = e if d is None else melt(d, e, 0.25)
    return d


# Old wounds: polylines close to the hide, scored in and healed pale.
SCARS = [
    [(-1.9, 5.6, -1.2), (-1.0, 6.1, 0.2), (0.3, 6.5, 1.6), (1.2, 6.5, 3.0)],
    [(-1.2, 5.7, -1.4), (-0.4, 6.2, -0.1), (0.8, 6.6, 1.1)],
    [(4.0, 2.4, 0.2), (4.5, 3.3, 1.5), (4.4, 4.4, 2.6)],
    [(4.3, 1.9, 0.9), (4.7, 2.8, 2.2)],
    [(-3.0, 1.3, -3.4), (-3.7, 2.0, -2.2), (-4.1, 1.7, -0.9)],
    [(0.3, 2.3, -4.6), (0.9, 1.5, -4.4), (1.1, 0.7, -4.3)],
]


def scar_mask(p):
    d = np.full(len(p), 9.0, np.float32)
    for s in SCARS:
        for a, b in zip(s, s[1:]):
            # Only how far off the line across the hide: they are drawn near its surface.
            d = np.minimum(d, np.maximum(bone(p, a, b, 0.0) - 0.25, 0.0))
    return d


def head_field(p, fine=True):
    """The kraken's head: below nought inside it. p is n by 3, in the head's space."""
    p = p.astype(np.float32)
    # Nothing on it is quite even.
    w = np.stack([noise(p, 0.22, 1), noise(p, 0.22, 2), noise(p, 0.22, 3)], 1)
    q = p + w * 0.42
    m = q.copy()
    m[:, 0] = np.abs(m[:, 0])
    # The mantle: a heavy bag that leans back and sags behind.
    bag = egg(q, (0.0, 3.0, 2.35), (4.25, 3.35, 4.3), pitch=-0.16)
    bag = melt(bag, egg(q, (0.35, 2.5, 4.6), (3.3, 2.6, 3.0)), 1.6)
    skull = egg(q, (0.0, 1.7, -1.35), (3.35, 2.75, 2.75))
    base = egg(q, (0.0, -0.55, 0.0), (4.0, 1.75, 3.9))
    d = melt(bag, skull, 0.55)
    d = melt(d, base, 1.3)
    # The arms' shoulders: each root swells out of the base.
    for a in ARM_ANGLES:
        r = math.radians(a)
        o = np.array([math.sin(r), 0.0, -math.cos(r)])
        d = melt(d, bone(q, o * 2.2 + [0, -0.55, 0], o * 3.7 + [0, -1.05, 0], 1.2, 1.0), 0.6)
    # The eyes stand on turrets, under a hood of brow that slants down to the middle.
    R, U, B = eye_axes(1.0)

    def at(x, y, z):
        return EYE_AT + R * x + U * y + B * z
    turret = ball(m, at(0.0, 0.0, 0.72), 1.62)
    turret = melt(turret, bone(m, at(-0.2, 0.1, 1.0), at(-0.4, 0.4, 3.0), 1.45, 1.2), 0.8)
    d = melt(d, turret, 0.7)
    brow = arc(m, [at(-1.75, 0.35, -0.55), at(-1.05, 0.98, -0.72), at(0.1, 1.2, -0.7), at(1.2, 0.95, -0.2), at(1.75, 0.3, 0.7)],
               [0.34, 0.47, 0.52, 0.44, 0.3])
    d = melt(d, brow, 0.4)
    # Horns of hide on the brow, as a horned octopus has.
    d = melt(d, bone(m, at(0.15, 1.35, -0.45), at(0.35, 2.55, 0.25), 0.36, 0.05), 0.3)
    d = melt(d, bone(m, at(-0.75, 1.3, -0.35), at(-0.85, 2.0, 0.1), 0.27, 0.05), 0.25)
    d = melt(d, bone(m, at(1.05, 1.15, 0.0), at(1.5, 1.85, 0.6), 0.28, 0.05), 0.25)
    # The bag under the eye, and the furrow of the forehead running up from the brows.
    d = melt(d, arc(m, [at(-1.3, -0.65, -0.45), at(0.0, -1.18, -0.6), at(1.25, -0.8, -0.05)], [0.2, 0.3, 0.2]), 0.3)
    d = melt(d, arc(m, [at(-1.75, 0.35, -0.55), (0.62, 4.35, -2.4), (0.8, 5.1, -0.9)], [0.3, 0.27, 0.12]), 0.75)
    # The siphon, off its left side below the eye.
    d = melt(d, bone(q, (-3.3, 1.0, 1.0), (-4.75, 1.35, -0.7), 0.85, 0.55), 0.5)
    d = carve(d, bone(q, (-4.55, 1.3, -0.45), (-5.2, 1.5, -1.3), 0.36, 0.42), 0.15)
    # The lips, puckered round where the beak sits.
    f = unit(BEAK_DIR)
    lip = p - (BEAK_AT + f * 0.75).astype(np.float32)
    h = lip @ f.astype(np.float32)
    ang = np.arctan2(lip[:, 0], lip @ np.cross([1.0, 0, 0], f).astype(np.float32))
    rad = np.sqrt(np.maximum((lip * lip).sum(1) - h * h, 0))
    d = melt(d, bone(p, BEAK_AT, BEAK_AT + f * 0.9, 1.35, 1.15), 0.4)
    d = melt(d, np.hypot(rad - 1.0, h - 0.25) - 0.34 - 0.07 * np.cos(ang * 11.0), 0.2)
    d = carve(d, bone(p, BEAK_AT + f * 0.35, BEAK_AT + f * 2.2, 0.86, 0.98), 0.15)
    if fine:
        d = d - relief(p, m)
    # The eyes' sockets, last, so the lids fit whatever the hide does.
    e = m - EYE_AT.astype(np.float32)
    loc = np.stack([e @ R.astype(np.float32), e @ U.astype(np.float32), e @ B.astype(np.float32)], 1)
    socket = np.minimum(np.linalg.norm(loc, axis=1) - EYE_R * 1.2, egg(loc, (0.0, 0.0, -1.0), (1.32, 0.98, 1.35)))
    return carve(d, socket, 0.12)


def relief(p, m):
    """What stands out of the hide: folds, wrinkles, warts, scars. Metres."""
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    n = noise(p, 0.5, 11)
    # Long folds down the bag, front to back, gathering at the neck.
    around = np.arctan2(x, y - 2.0 + 0.0001)
    fold = np.sin(around * 9.0 + n * 3.2 + z * 0.12)
    fold = (1.0 - np.abs(fold)) ** 2
    # (They die away before they meet at the back.)
    bagged = step(0.2, 2.2, z) * step(0.4, 2.0, y) * step(1.2, 2.6, np.hypot(x, y - 2.0))
    out = -0.17 * fold * bagged * (0.5 + 0.5 * step(-0.3, 0.3, noise(p, 0.35, 12)))
    # The neck's wrinkles, round it, where the bag meets the skull.
    along = z - 0.32 * (y - 3.0) + 0.35 * n
    ring = (1.0 - np.abs(np.sin(along * 3.6))) ** 2
    out -= 0.08 * ring * np.exp(-((along - 0.2) / 1.1) ** 2) * step(1.5, 3.2, y)
    # Sagging creases down the cheeks and under the eyes.
    sag = (1.0 - np.abs(np.sin(y * 4.2 + n * 2.4 + np.abs(x) * 0.7))) ** 3
    out -= 0.10 * sag * step(-0.6, -1.6, z) * step(2.4, 1.2, y) * step(-0.8, 0.2, y)
    # Warts and knots, thicker over the crown and down its back.
    crown = step(3.4, 5.4, y) + 0.45 * step(1.0, -0.6, y)
    w = noise(p, 1.15, 21)
    out += 0.30 * np.maximum(w - 0.24, 0.0) * (0.25 + 0.75 * crown)
    w = noise(p, 2.6, 22)
    out += 0.13 * np.maximum(w - 0.22, 0.0) * (0.3 + 0.7 * crown)
    # The ragged ridge down the middle of the back.
    ridge = np.exp(-(x / 0.42) ** 2) * step(5.2, 6.0, y + 0.0 * z) * step(-1.0, 0.6, z)
    out += 0.42 * ridge * np.maximum(np.sin(z * 2.9 + n), 0.0)
    # Broad unevenness.
    out += 0.10 * noise(p, 0.8, 31)
    s = scar_mask(p)
    out += -0.09 * np.exp(-(s / 0.07) ** 2) + 0.05 * np.exp(-((s - 0.2) / 0.08) ** 2)
    return out


def slope(p, field=head_field, e=0.02):
    """The field's gradient by four taps (Quilez's tetrahedron)."""
    out = np.zeros_like(p, dtype=np.float32)
    for k in ((1, -1, -1), (-1, -1, 1), (-1, 1, -1), (1, 1, 1)):
        k = np.array(k, np.float32)
        out += field(p + k * e)[:, None] * k
    return out / (4 * e)


def chunks(fn, p, n=60000):
    """fn over a lot of points, in handfuls, on every core."""
    with ThreadPoolExecutor() as pool:
        return np.concatenate(list(pool.map(fn, [p[i:i + n] for i in range(0, len(p), n)])))


# ------------------------------------------------------------------ skinning the field

def surface_nets(lo, hi, cell):
    """A quad skin over the field: a vertex in every cell its surface crosses."""
    lo, hi = np.array(lo, np.float32), np.array(hi, np.float32)
    n = np.ceil((hi - lo) / cell).astype(int) + 1
    ax = [lo[i] + np.arange(n[i]) * cell for i in range(3)]
    f = np.empty(n, np.float32)

    def sheet(i):
        g = np.stack(np.meshgrid(ax[1], ax[2], indexing="ij"), -1).reshape(-1, 2)
        f[i] = head_field(np.concatenate([np.full((len(g), 1), ax[0][i], np.float32), g], 1)).reshape(n[1], n[2])
    with ThreadPoolExecutor() as pool:
        list(pool.map(sheet, range(n[0])))
    s = f < 0
    corners = [(a, b, c) for a in (0, 1) for b in (0, 1) for c in (0, 1)]

    def cut(arr, c):
        return arr[c[0]:arr.shape[0] - 1 + c[0], c[1]:arr.shape[1] - 1 + c[1], c[2]:arr.shape[2] - 1 + c[2]]
    count = sum(cut(s, c).astype(np.int8) for c in corners)
    live = (count > 0) & (count < 8)
    idx = np.full(live.shape, -1, np.int64)
    idx[live] = np.arange(live.sum())
    cells = np.argwhere(live)
    acc = np.zeros((len(cells), 3), np.float32)
    num = np.zeros(len(cells), np.float32)
    vals = {c: cut(f, c)[live] for c in corners}
    for a in corners:
        for k in range(3):
            if a[k] == 0:
                b = tuple(1 if j == k else a[j] for j in range(3))
                va, vb = vals[a], vals[b]
                x = (va < 0) != (vb < 0)
                t = np.where(x, va / np.where(x, va - vb, 1), 0)
                pt = np.array(a, np.float32)[None] + t[:, None] * np.eye(3, dtype=np.float32)[k]
                acc[x] += pt[x]
                num[x] += 1
    v = lo + (cells + acc / num[:, None]) * cell
    quads = []
    for k in range(3):
        i, j = (k + 1) % 3, (k + 2) % 3
        sl = [slice(None)] * 3
        a = [slice(1, -1)] * 3
        a[k] = slice(0, -1)
        b = list(a)
        b[k] = slice(1, None)
        x = s[tuple(a)] != s[tuple(b)]
        e = np.argwhere(x)
        inside = s[tuple(a)][x]
        o = np.ones(3, int)
        o[k] = 0
        e = e + o
        di, dj = np.eye(3, dtype=int)[i], np.eye(3, dtype=int)[j]
        q = np.stack([idx[tuple((e - di * u - dj * w).T)] for u, w in ((0, 0), (1, 0), (1, 1), (0, 1))], 1)
        ok = (q >= 0).all(1)
        q, inside = q[ok], inside[ok]
        q[~inside] = q[~inside][:, ::-1]
        quads.append(q)
    return v, np.concatenate(quads)


# ------------------------------------------------------------------ Blender helpers

def to_blender(p):
    p = np.asarray(p, np.float64)
    return np.stack([p[..., 0], -p[..., 2], p[..., 1]], -1)


def from_blender(p):
    return np.stack([p[..., 0], p[..., 2], -p[..., 1]], -1)


def make(name, verts, faces, part=0, sway=None, uv=None, free=None):
    """An object from game-space vertices. `part` says how it is painted; `sway` is how
    freely each vertex swings, and `free` how many metres of it hang clear of the hide
    above there (they go out as a second UV for the shader)."""
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in to_blender(np.asarray(verts))], [], [tuple(int(i) for i in f) for f in faces])
    me.update()
    a = me.attributes.new("part", 'INT', 'FACE')
    a.data.foreach_set("value", [part] * len(me.polygons))
    for what, given in (("sway", sway), ("free", free)):
        s = me.attributes.new(what, 'FLOAT', 'POINT')
        s.data.foreach_set("value", np.zeros(len(me.vertices)) if given is None else np.asarray(given, np.float64))
    lay = me.uv_layers.new(name="UVMap")
    if uv is not None:
        li = np.empty(len(me.loops), np.int64)
        me.loops.foreach_get("vertex_index", li)
        lay.data.foreach_set("uv", np.asarray(uv, np.float32)[li].ravel())
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def pick(ob, others=()):
    bpy.ops.object.select_all(action='DESELECT')
    for o in others:
        o.select_set(True)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob


def join(obs):
    pick(obs[0], obs[1:])
    bpy.ops.object.join()
    return obs[0]


def tris(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def soften(ob, angle=50.0):
    """Smooth, but for the edges where two faces really meet at an angle."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    for f in bm.faces:
        f.smooth = True
    for e in bm.edges:
        e.smooth = len(e.link_faces) == 2 and e.calc_face_angle(3.2) < math.radians(angle)
    bm.to_mesh(ob.data)
    bm.free()


def lathe(rings, n, close=(False, False)):
    """Faces between rings of n vertices laid one after another."""
    faces = []
    for r in range(rings - 1):
        for k in range(n):
            a, b = r * n + k, r * n + (k + 1) % n
            faces.append((a, b, b + n, a + n))
    if close[0]:
        faces.append(tuple(range(n - 1, -1, -1)))
    if close[1]:
        faces.append(tuple(range((rings - 1) * n, rings * n)))
    return faces


# What each face is, for the painter.
HIDE, LID, BEAK, SHELLS, WRACK = 0, 1, 2, 3, 4


def ground_to(p, n_iter=5):
    """Slides points onto the sculpt's surface."""
    p = p.astype(np.float32)
    for _ in range(n_iter):
        g = chunks(slope, p)
        p = p - (chunks(head_field, p) / np.maximum((g * g).sum(1), 0.2))[:, None] * g
    return p


def barnacles(rnd):
    """Clusters of them, each a leaning cone with a hole in it, thick on the crown."""
    seeds = [(-2.2, 5.6, 1.6, 9), (-3.0, 5.0, 3.0, 7), (2.4, 5.7, 3.4, 8), (0.4, 6.4, 4.6, 6), (3.6, 4.4, 0.6, 6), (-3.9, 3.2, 0.4, 6),
             (-4.3, 3.4, 3.6, 7), (4.4, 1.6, 2.6, 6), (0.6, 4.6, -2.9, 4), (3.9, 3.3, -1.6, 4), (-1.7, 0.3, -4.3, 4), (3.2, 0.2, -3.2, 4)]
    pts, size = [], []
    for x, y, z, k in seeds:
        for i in range(k):
            r = 0.75 * math.sqrt(rnd.random_sample()) if i else 0.0
            a = rnd.random_sample() * math.tau
            pts.append((x + r * math.cos(a), y + r * (rnd.random_sample() - 0.5), z + r * math.sin(a)))
            size.append((0.27 if i == 0 else 0.11 + 0.13 * rnd.random_sample()))
    p = ground_to(np.array(pts))
    g = chunks(slope, p)
    nrm = g / np.linalg.norm(g, axis=1, keepdims=True)
    obs = []
    for c, n, r in zip(p, nrm, size):
        n = unit(n + rnd.normal(size=3) * 0.18)
        s = unit(np.cross(n, [0.3, 0.2, 1.0]))
        t = np.cross(n, s)
        sides = 6
        v = []
        for h, k in ((-0.25, 1.05), (0.75, 0.62), (0.95, 0.42), (0.55, 0.22)):
            for j in range(sides):
                a = math.tau * j / sides
                kk = k * (1.0 + 0.16 * rnd.normal()) if h < 0.9 else k
                v.append(c + n * h * r * 1.15 + (s * math.cos(a) + t * math.sin(a)) * r * kk)
        uv = [(0.01 + 0.22 * j / (sides - 1), STRIP_LOW * (0.06 + 0.8 * r_ / 3)) for r_ in range(4) for j in range(sides)]
        obs.append(make("barnacle", v, lathe(4, sides, (False, True)), SHELLS, None, uv))
    return obs


def strap(at, length, width, lean, fork, wave):
    """One strap of weed: it grows out of the hide at `at`, lies down it, and hangs free
    past the edge. `fork` is how far it parts from the other half of its stem, and which
    way; `wave` is where its frilled edges start."""
    rows = 10
    c = at.copy()
    v, sway, free, was, hung = [], [], [], None, 0.0
    for r in range(rows + 1):
        u = r / rows
        n = unit(slope(c[None])[0])
        down = unit(np.array([0.0, -1.0, 0.0]) + lean)
        down = unit(down - n * (down @ n) * (1.0 if down @ n < 0 else 0.4))
        side = unit(np.cross(down, n))
        if was is not None and side @ was < 0:
            side = -side
        was = side
        if r == 0:
            c = c + side * width * 0.6 * math.copysign(1.0, fork)
        wd = width * (0.45 + 0.75 * math.sin(math.pi * min(1.0, u * 0.82 + 0.1))) * (1.0 if r < rows else 0.12)
        # Its root is under the skin.
        lift = c + n * (-0.08 if r == 0 else 0.03 + 0.05 * u)
        curl = width * 0.55 * min(1.0, u * 4.0)
        v += [lift - side * wd + n * curl * math.sin(r * 2.1 + wave), lift + n * 0.045,
              lift + side * wd + n * curl * math.sin(r * 1.7 + wave * 1.9), lift - n * 0.012]
        sway += [u * u] * 4
        free += [hung] * 4
        c = c + unit(down + side * fork * float(step(0.12, 0.5, u))) * (length / rows)
        d = float(head_field(c[None])[0])
        if d < 0.03:
            c = c + n * (0.03 - d)
        hung = hung + length / rows if d > 0.14 else 0.0
    f = [(r * 4 + a, r * 4 + b, r * 4 + 4 + b, r * 4 + 4 + a) for r in range(rows) for a, b in ((0, 1), (1, 2), (2, 3), (3, 0))]
    uv = [(0.27 + 0.71 * r / rows, STRIP_LOW * k) for r in range(rows + 1) for k in (0.06, 0.46, 0.86, 0.46)]
    return make("wrack", v, f, WRACK, sway, uv, free)


def before_eye(p):
    """Whether any of it hangs in front of an eye."""
    for side in (-1, 1):
        rel = np.asarray(p) - EYE_AT * [side, 1, 1]
        ahead = rel @ unit(GAZE * [side, 1, 1])
        off = np.linalg.norm(rel - ahead[:, None] * unit(GAZE * [side, 1, 1]), axis=1)
        if np.any((ahead > 0.2) & (off < EYE_R * 1.05)):
            return True
    return False


def wrack(rnd):
    """Weed caught on the brows and the crown: a clump at each place, of straps that fork,
    lie down the hide, then hang. Never over its eyes."""
    roots = [(3.3, 4.7, -2.4), (2.6, 4.9, -2.3), (3.9, 4.0, -1.4), (-3.4, 4.6, -2.2), (-3.9, 4.1, -1.5), (-1.5, 6.0, 1.0), (-1.9, 5.9, 1.3),
             (2.2, 5.9, 2.0), (2.7, 5.6, 1.7), (4.0, 3.8, 3.0), (-4.1, 3.8, 2.4), (-3.9, 3.9, 2.9), (0.7, 6.2, 5.0), (-4.7, 1.6, -0.5)]
    obs = []
    for root in roots:
        longest = 1.9 + 1.6 * rnd.random_sample()
        for part in (1.0, 0.85, 0.7, 0.5):
            for _ in range(8):
                at = ground_to((np.array(root) + rnd.normal(size=3) * 0.12)[None])[0]
                length = longest * part * (0.9 + 0.2 * rnd.random_sample())
                width = 0.07 + 0.045 * rnd.random_sample()
                lean = rnd.normal(size=3) * 0.26
                fork = 0.2 + 0.35 * rnd.random_sample()
                two = [strap(at, length * k, width, lean, fork * way, rnd.random_sample() * 6) for way, k in ((-1, 1.0), (1, 0.72 + 0.25 * rnd.random_sample()))]
                if not any(before_eye(from_blender(np.array([w.co for w in o.data.vertices]))) for o in two):
                    obs += two
                    break
                for o in two:
                    bpy.data.objects.remove(o)
    return obs


def lid(upper):
    """Half a shell of hide over the eye, hinged on its corners, with a heavy rolled
    edge. The shut edge lies along the gaze (y = 0), the dome above (or below)."""
    cols, prof = 14, []
    # Across the lid's thickness, from inside its edge round and up over the dome.
    for r, a in ((1.03, 0.10), (1.05, -0.03), (1.15, -0.07), (1.235, 0.02), (1.215, 0.22), (1.165, 0.55), (1.15, 0.95), (1.12, 1.45)):
        prof.append((r * EYE_R, a))
    v = []
    for r, a in prof:
        for k in range(cols + 1):
            # From one corner of the eye round the front to the other.
            t = math.pi * k / cols
            # The roll thins into the corners.
            rr = EYE_R * 1.06 + (r - EYE_R * 1.06) * (0.35 + 0.65 * math.sin(t))
            aa = a * (0.4 + 0.6 * math.sin(t)) if a < 0.3 else a
            y = math.sin(aa)
            c = math.cos(aa)
            v.append((rr * c * math.cos(t), rr * y * (1 if upper else -1), -rr * c * math.sin(t)))
    f = []
    n = cols + 1
    for r in range(len(prof) - 1):
        for k in range(cols):
            q = (r * n + k, r * n + k + 1, (r + 1) * n + k + 1, (r + 1) * n + k)
            f.append(q if upper else q[::-1])
    return make("lid_upper" if upper else "lid_lower", v, f, LID)


def beak(upper):
    """One half of the parrot's beak: a hooked horn wedge. Its hinge is at the origin;
    it bites along -Z."""
    # (Fine enough to be looked up at from a yard off, which the cut scene does.)
    rings = []
    n, long = 26, 15
    k = 1.0 if upper else -1.0
    for i in range(long):
        u = i / (long - 1)
        if upper:
            c = np.array([0.0, 0.34 + 0.18 * math.sin(u * 2.4) - 0.72 * u ** 3, -0.1 - 1.55 * u + 0.12 * u ** 4])
            w, h = 0.72 * (1 - u) ** 0.6 + 0.02, 0.5 * (1 - u) ** 0.7 + 0.02
        else:
            c = np.array([0.0, -0.36 - 0.05 * math.sin(u * 3.0) + 0.42 * u ** 2, -0.1 - 1.12 * u])
            w, h = 0.6 * (1 - u) ** 0.6 + 0.02, 0.38 * (1 - u) ** 0.7 + 0.02
        for j in range(n):
            a = math.tau * j / n
            x, y = math.cos(a), math.sin(a) * k
            # A keel on the outside, a cutting edge along each side.
            y = y if y > 0 else y * 0.35
            rings.append(c + np.array([x * w * (1.0 + 0.12 * abs(x) ** 6), (y * (1.0 + 0.25 * max(0.0, 1 - abs(x) * 3))) * h * k, 0.0]))
    rings = [r * 1.45 for r in rings]
    f = lathe(long, n, (True, True))
    if upper:
        f = [q[::-1] for q in f]
    return make("beak_upper" if upper else "beak_lower", rings, f, BEAK)


# ------------------------------------------------------------------ the head's paint

def lay_flat(ob, sel):
    """Lays the chosen faces out flat, cut along the seams."""
    me = ob.data
    pick(ob)
    me.polygons.foreach_set("select", sel)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.context.tool_settings.mesh_select_mode = (False, False, True)
    bpy.ops.mesh.select_all(action='DESELECT')
    bpy.ops.object.mode_set(mode='OBJECT')
    me.polygons.foreach_set("select", sel)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.uv.select_all(action='SELECT')
    bpy.ops.uv.unwrap(method='ANGLE_BASED', margin=0.004)
    bpy.ops.uv.average_islands_scale()
    bpy.ops.object.mode_set(mode='OBJECT')


def doubled(me, sel, size=2048):
    """Pairs of faces that lie over one another on the sheet. Where a piece of skin folds
    over itself as it is laid flat, both sides of the fold would wear the same paint: there
    were dark triangles on its brow that way."""
    me.calc_loop_triangles()
    n = len(me.loop_triangles)
    loops, face = np.empty(n * 3, np.int32), np.empty(n, np.int32)
    me.loop_triangles.foreach_get("loops", loops)
    me.loop_triangles.foreach_get("polygon_index", face)
    uv = np.empty(len(me.loops) * 2, np.float32)
    me.uv_layers[0].data.foreach_get("uv", uv)
    at = uv.reshape(-1, 2)[loops].reshape(-1, 3, 2).astype(np.float64) * size - 0.5
    lying = np.full((size + 2, size + 2), -1, np.int64)
    pairs = set()
    for i in np.flatnonzero(sel[face]):
        lo, hi = np.ceil(at[i].min(0)).astype(int), np.floor(at[i].max(0)).astype(int) + 1
        (x0, y0), (x1, y1), (x2, y2) = at[i]
        area = (x1 - x0) * (y2 - y0) - (x2 - x0) * (y1 - y0)
        if abs(area) < 1e-6 or np.any(hi <= lo):
            continue
        x, y = np.meshgrid(np.arange(lo[0], hi[0]), np.arange(lo[1], hi[1]))
        b = ((x - x0) * (y2 - y0) - (x2 - x0) * (y - y0)) / area
        c = ((x1 - x0) * (y - y0) - (x - x0) * (y1 - y0)) / area
        inside = (b > 0.001) & (c > 0.001) & (b + c < 0.999)
        x, y = x[inside], y[inside]
        for j in np.unique(lying[y, x]):
            if j >= 0 and j != face[i]:
                pairs.add((int(j), int(face[i])))
        lying[y, x] = face[i]
    return pairs


def cut_folds(group, near, pairs, mark):
    """Cuts the smaller side of each fold out, with the faces round it, to lie on its own."""
    over = {i for p in pairs for i in p}
    side, sides = {}, []
    for i in sorted(over):
        if i in side:
            continue
        run, isle = [i], []
        side[i] = len(sides)
        while run:
            x = run.pop()
            isle.append(x)
            for j in near[x]:
                if j in over and j not in side and group[j] == group[x]:
                    side[j] = len(sides)
                    run.append(j)
        sides.append(isle)
    out = set()
    for a, b in pairs:
        out.update([max(a, b)] if side[a] == side[b] else min(sides[side[a]], sides[side[b]], key=len))
    out |= {j for i in out for j in near[i] if group[j] == group[i]}
    group[list(out)] += mark


def unwrap(ob):
    """Cuts the skin into a few broad islands, by which way the sculpt faces under all its
    folds, and lays them out flat. The barnacles, all alike, share one patch of the sheet
    (`paint_low`), and the weed another."""
    me = ob.data
    n = len(me.polygons)
    part = np.empty(n, np.int32)
    me.attributes["part"].data.foreach_get("value", part)
    mid = np.empty(n * 3)
    me.polygons.foreach_get("center", mid)
    mid = from_blender(mid.reshape(-1, 3)).astype(np.float32)
    nrm = np.empty(n * 3)
    me.polygons.foreach_get("normal", nrm)
    nrm = from_blender(nrm.reshape(-1, 3))
    hide = part == HIDE
    g = slope(mid[hide], lambda p: head_field(p, False), 0.45)
    face = g / np.linalg.norm(g, axis=1, keepdims=True)
    # Broad ways to face: round the flanks, the crown, underneath, and the sockets.
    ways = [unit(v) for v in [(0, 1, 0.1), (0, -1, 0), (0.0, 0.25, -1), (1, 0.2, -0.45), (-1, 0.2, -0.45), (0.8, 0.25, 0.8), (-0.8, 0.25, 0.8)]]
    group = np.full(n, -1)
    group[hide] = np.argmax(face @ np.array(ways).T, 1)
    m = mid.copy()
    m[:, 0] = np.abs(m[:, 0])
    hole = hide & (np.linalg.norm(m - EYE_AT.astype(np.float32), axis=1) < EYE_R * 1.27)
    group[hole] = 10 + (mid[hole][:, 0] > 0)
    f = unit(BEAK_DIR).astype(np.float32)
    lip = mid - BEAK_AT.astype(np.float32)
    ax = lip @ f
    deep = hide & (ax > 0.2) & (np.sqrt(np.maximum((lip * lip).sum(1) - ax * ax, 0)) < 0.93)
    group[deep] = 12
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    near = [[o.index for e in fc.edges for o in e.link_faces if o is not fc] for fc in bm.faces]
    for _ in range(12):
        was = group.copy()
        for i in np.flatnonzero(hide & (group < 10)):
            v = [was[j] for j in near[i] if 0 <= was[j] < 10]
            if v and v.count(was[i]) <= len(v) // 2:
                group[i] = max(set(v), key=v.count)
    # Any scrap left on its own goes in with what is round it.
    for _ in range(3):
        seen = np.zeros(n, bool)
        for i in np.flatnonzero(hide & (group < 10)):
            if seen[i]:
                continue
            run, isle, edge = [i], [], []
            seen[i] = True
            while run:
                x = run.pop()
                isle.append(x)
                for j in near[x]:
                    if group[j] == group[i]:
                        if not seen[j]:
                            seen[j] = True
                            run.append(j)
                    elif 0 <= group[j] < 10:
                        edge.append(group[j])
            if len(isle) < 120 and edge:
                group[isle] = max(set(edge), key=edge.count)
    # The lids, the beaks: outside and inside apart.
    for k in np.flatnonzero((part == LID) | (part == BEAK)):
        group[k] = 20 + int(mid[k][0] // 5)
        if part[k] == LID:
            q = mid[k] - np.array([20.0 if mid[k][0] < 25 else 30.0, 0, 0])
            group[k] += 10 if nrm[k] @ q < 0 else 0
        else:
            group[k] += 10 if nrm[k][0] < 0 else 0
    sel = np.isin(part, (HIDE, LID, BEAK))
    for turn in range(6):
        for e in bm.edges:
            fs = e.link_faces
            e.seam = len(fs) != 2 or bool(group[fs[0].index] != group[fs[1].index])
        bm.to_mesh(me)
        lay_flat(ob, sel)
        pairs = doubled(me, sel)
        print("FOLDED", len(pairs))
        if not pairs:
            break
        if turn < 3:
            cut_folds(group, near, pairs, 100 << turn)
        else:
            # A knot a finger wide, where the skin is pinched: face by face.
            for k, i in enumerate(sorted({i for p in pairs for i in p})):
                group[i] = group[i] % 100 + 100 * (1000 * turn + k)
    bm.free()
    uv = np.empty(len(me.loops) * 2, np.float32)
    me.uv_layers[0].data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    count = np.empty(n, np.int64)
    me.polygons.foreach_get("loop_total", count)
    of = np.repeat(np.arange(n), count)
    # What is under the water, or behind an eyeball, does with less.
    kind = group[of] % 100
    small = (kind == 1) | (kind >= 10) & (kind < 13)
    uv[small] *= 0.5
    me.uv_layers[0].data.foreach_set("uv", uv.ravel())
    pick(ob)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.uv.select_all(action='SELECT')
    bpy.ops.uv.pack_islands(rotate=True, scale=True, margin=0.004)
    bpy.ops.object.mode_set(mode='OBJECT')
    uv2 = np.empty(len(me.loops) * 2, np.float32)
    me.uv_layers[0].data.foreach_get("uv", uv2)
    uv = uv2.reshape(-1, 2)
    # The islands keep to the top of the sheet; a strip along the bottom is for the rest.
    main = sel[of]
    uv[main] = uv[main] * [1.0, 1.0 - STRIP_LOW] + [0.0, STRIP_LOW]
    me.uv_layers[0].data.foreach_set("uv", uv.ravel())
    print("FOLDED at the end", len(doubled(me, sel)))


def bake_vectors(ob, size):
    """Every texel's place and facing on the mesh, and which part it belongs to."""
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    sc.cycles.samples = 1
    m = bpy.data.materials.new("bake")
    m.use_nodes = True
    nt = m.node_tree
    out = nt.nodes["Material Output"]
    emit = nt.nodes.new("ShaderNodeEmission")
    nt.links.new(emit.outputs["Emission"], out.inputs["Surface"])
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    att = nt.nodes.new("ShaderNodeAttribute")
    att.attribute_name = "part"
    att2 = nt.nodes.new("ShaderNodeAttribute")
    att2.attribute_name = "sway"
    comb = nt.nodes.new("ShaderNodeCombineXYZ")
    nt.links.new(att.outputs["Fac"], comb.inputs["X"])
    nt.links.new(att2.outputs["Fac"], comb.inputs["Y"])
    comb.inputs["Z"].default_value = 1.0
    tex = nt.nodes.new("ShaderNodeTexImage")
    nt.nodes.active = tex
    ob.data.materials.clear()
    ob.data.materials.append(m)
    got = []
    for sock in (geo.outputs["Position"], geo.outputs["Normal"], comb.outputs["Vector"]):
        for l in list(emit.inputs["Color"].links):
            nt.links.remove(l)
        nt.links.new(sock, emit.inputs["Color"])
        img = bpy.data.images.new("v", size, size, alpha=True, float_buffer=True)
        img.colorspace_settings.name = 'Non-Color'
        tex.image = img
        pick(ob)
        bpy.ops.object.bake(type='EMIT', use_clear=True, margin=0)
        a = np.empty(size * size * 4, np.float32)
        img.pixels.foreach_get(a)
        got.append(a.reshape(-1, 4)[:, :3])
        bpy.data.images.remove(img)
    ob.data.materials.clear()
    hit = got[2][:, 2] > 0.5
    return from_blender(got[0]), from_blender(got[1]), np.rint(got[2][:, 0]).astype(int), got[2][:, 1], hit


def mix(a, b, t):
    return a + (np.asarray(b, np.float32) - a) * np.asarray(t, np.float32)[:, None]


def pebble(p):
    """The hide's grain: pebbles and fine cracks between them. About -1 to 1."""
    n = noise(p, 5.2, 41)
    k = noise(p, 11.0, 42)
    return 0.62 * (1.0 - np.abs(n) * 3.0) * 0.6 + 0.5 * k


def grain_slope(p, fn, e=0.012):
    out = np.zeros_like(p, dtype=np.float32)
    for k in range(3):
        d = np.zeros(3, np.float32)
        d[k] = e
        out[:, k] = (fn(p + d) - fn(p - d)) / (2 * e)
    return out


def hide_colour(p, n):
    """The hide's paint, before light and shade: blotches in the big, flecks in the small."""
    big = fbm(p, 0.33, 2, 51)
    mid = fbm(p, 0.9, 3, 55)
    c = np.tile(np.array(SKIN, np.float32), (len(p), 1))
    c = mix(c, SLATE, step(-0.08, 0.32, big + mid * 0.35))
    c = mix(c, DEEP, step(0.05, 0.38, fbm(p, 0.5, 2, 60)) * 0.75)
    c = mix(c, PLUM, step(0.1, 0.42, fbm(p, 0.42, 2, 64) + 0.2 * mid) * 0.6)
    # Pale blotches with ragged edges, each with a darker heart, like lichen.
    b = fbm(p, 0.62, 3, 70)
    c = mix(c, PALE, step(0.24, 0.31, b) * 0.62)
    c = mix(c, SLATE, step(0.38, 0.45, b) * 0.6)
    f = noise(p, 6.0, 75)
    c = mix(c, PALE, step(0.36, 0.44, f) * 0.22)
    return mix(c, DEEP, step(0.35, 0.45, noise(p, 4.0, 76)) * 0.3)


def paint_head(pos, nrm, part, sway):
    """Colour, roughness and normal for each texel (game space)."""
    n_out = nrm / np.maximum(np.linalg.norm(nrm, axis=1, keepdims=True), 1e-6)
    col = np.tile(np.array(SKIN, np.float32), (len(pos), 1))
    rough = np.full(len(pos), 0.5, np.float32)

    h = np.flatnonzero(part == HIDE)
    p = ground_to(pos[h], 3)
    # Where the low mesh strays too far from the sculpt, stay with the mesh.
    p = np.where((np.linalg.norm(p - pos[h], axis=1) < 0.35)[:, None], p, pos[h]).astype(np.float32)
    g = chunks(slope, p)
    n = g / np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-6)
    # Light that cannot get in: how soon the sculpt closes in over each point.
    shade = np.zeros(len(p), np.float32)
    for k, r in enumerate((0.12, 0.3, 0.7, 1.4)):
        shade += np.clip((r - chunks(head_field, p + n * r)) / r, 0, 1) * (0.42, 0.3, 0.2, 0.18)[k]
    ao = np.clip(1.0 - shade, 0.0, 1.0)
    # Ridges and creases, close to and broad.
    def bend(r):
        side = np.cross(n, [0.31, 0.77, 0.55])
        side /= np.maximum(np.linalg.norm(side, axis=1, keepdims=True), 1e-5)
        up = np.cross(n, side)
        s = 0.0
        for v in (side, -side, up, -up):
            s = s + chunks(head_field, (p + v * r).astype(np.float32))
        return s / (4 * r)
    ridge = bend(0.09)
    broad = bend(0.3)
    c = chunks(lambda q: hide_colour(q, None), p)
    y = p[:, 1]
    under = step(1.4, -1.0, y + 0.5 * noise(p, 0.9, 80)) * 0.75
    under = np.maximum(under, step(-0.2, -0.75, n[:, 1]) * 0.6)
    c = mix(c, np.array(BELLY) * 0.8, under * (0.75 + 0.4 * noise(p, 1.4, 81)))
    c = mix(c, np.array(DEEP) * 0.9, step(4.4, 6.6, y) * 0.35)
    s = scar_mask(p)
    c = mix(c, SCAR, np.exp(-(s / 0.10) ** 2) * 0.9)
    c = mix(c, PLUM, np.exp(-((s - 0.2) / 0.1) ** 2) * 0.45)
    # The inside of the mouth and the lips.
    f = unit(BEAK_DIR).astype(np.float32)
    lip = p - BEAK_AT.astype(np.float32)
    ax = lip @ f
    rad = np.sqrt(np.maximum((lip * lip).sum(1) - ax * ax, 0))
    mouth = step(1.45, 1.15, rad) * step(-0.2, 0.3, ax)
    c = mix(c, (0.52, 0.27, 0.24), mouth * 0.75)
    c = mix(c, MAW, step(1.0, 0.85, rad) * step(-0.2, 0.3, ax))
    # Round the eyes, a dark lash of hide, and the sockets black inside.
    m = p.copy()
    m[:, 0] = np.abs(m[:, 0])
    e = np.linalg.norm(m - EYE_AT.astype(np.float32), axis=1)
    c = mix(c, np.array(PLUM) * 0.55, step(1.75, 1.35, e) * 0.7)
    c = mix(c, (0.015, 0.014, 0.016), step(1.42, 1.29, e))
    # The painter's hand: worn ridges, dark creases, light from above.
    c = c * (1.0 + 0.9 * np.clip(ridge * 2.2, -0.65, 0.9) + 0.5 * np.clip(broad * 1.6, -0.6, 0.6))[:, None]
    c = c * (0.86 + 0.24 * n[:, 1])[:, None]
    c = c * (0.24 + 0.76 * ao ** 1.4)[:, None]
    grain = chunks(pebble, p)
    c = c * (1.0 + 0.10 * grain)[:, None]
    gs = chunks(lambda q: grain_slope(q, pebble), p)
    gs -= n * (gs * n).sum(1, keepdims=True)
    n = n - gs * 0.012
    col[h] = c
    rough[h] = np.clip(0.42 + 0.16 * noise(p, 1.3, 90) - 0.14 * np.clip(ridge * 2, -1, 1), 0.32, 0.8)
    n_out[h] = n / np.linalg.norm(n, axis=1, keepdims=True)

    l = np.flatnonzero(part == LID)
    if len(l):
        p = pos[l]
        c = hide_colour(p * 1.6, n_out[l])
        # Which lid and where in it: they are baked side by side, far off.
        q = p - np.where(p[:, :1] < 25.0, 20.0, 30.0) * np.array([1.0, 0, 0], np.float32)
        up = np.abs(q[:, 1])
        r = np.linalg.norm(q, axis=1)
        rings = (1.0 - np.abs(np.sin(up * 11.0 + 0.8 * noise(p, 1.4, 5)))) ** 2
        c = mix(c, PALE, step(0.30, 0.02, up) * 0.5)
        c = c * (1.0 - 0.5 * rings * step(0.18, 0.4, up))[:, None]
        c = mix(c, (0.4, 0.14, 0.13), step(EYE_R * 1.12, EYE_R * 1.05, r) * 0.8)
        c = c * (1.0 + 0.13 * pebble(p))[:, None]
        gs = grain_slope(p, lambda a: pebble(a) - 1.6 * (1.0 - np.abs(np.sin(np.abs(a[:, 1]) * 11.0 + 0.8 * noise(a, 1.4, 5)))) ** 2)
        nn = n_out[l]
        gs -= nn * (gs * nn).sum(1, keepdims=True)
        nn = nn - gs * 0.012
        n_out[l] = nn / np.linalg.norm(nn, axis=1, keepdims=True)
        col[l] = c
        rough[l] = 0.4

    b = np.flatnonzero(part == BEAK)
    if len(b):
        p = pos[b]
        z = -p[:, 2]
        grow = np.sin(z * 26.0 + 3.0 * noise(p, 1.5, 9))
        c = np.tile(np.array(HORN, np.float32), (len(p), 1))
        c = mix(c, HORN_EDGE, step(0.5, -0.1, z) * 0.8)
        c = mix(c, HORN_EDGE, step(0.2, 0.5, fbm(p, 2.2, 3, 12)) * 0.5)
        c = c * (1.0 + 0.16 * grow)[:, None]
        # Chipped pale along the bite.
        c = mix(c, (0.62, 0.52, 0.36), step(0.55, 0.9, np.abs(n_out[b][:, 0])) * step(0.1, 0.35, noise(p, 5.0, 14)) * 0.7)
        col[b] = c
        rough[b] = 0.3

    return np.clip(col, 0, 1), np.clip(rough, 0, 1), n_out


def paint_low(alb, nor):
    """The barnacles' patch (round them, and from the hide up over the rim into the hole)
    and the weed's (along the strap, and across it)."""
    S = alb.shape[0]
    h = int(S * STRIP_LOW) - 2
    v, u = np.meshgrid((np.arange(h) + 0.5) / (S * STRIP_LOW), (np.arange(S) + 0.5) / S, indexing="ij")
    a, b = u.ravel(), v.ravel()
    q = np.stack([a * 60, b * 6, np.zeros_like(a)], 1).astype(np.float32)
    up = (b - 0.06) / 0.8
    c = np.tile(np.array(SHELL, np.float32), (len(a), 1))
    c = mix(c, (0.40, 0.40, 0.33), step(-0.1, 0.35, fbm(q, 0.8, 3, 15)) * 0.7)
    c = c * (1.0 - 0.30 * (0.5 + 0.5 * np.sin(a * 420 + 2 * noise(q, 1.0, 16))) * step(0.36, 0.2, up))[:, None]
    c = c * (0.35 + 0.65 * step(-0.05, 0.2, up))[:, None]
    c = mix(c, (0.03, 0.03, 0.03), step(0.70, 0.95, up))
    s = (a - 0.27) / 0.71
    w = np.tile(np.array(WEED, np.float32), (len(a), 1))
    q = np.stack([a * 40, b * 3, np.full_like(a, 4.0)], 1).astype(np.float32)
    w = mix(w, WEED_TIP, step(0.1, 1.1, s + 0.35 * noise(q, 1.0, 17)))
    w = mix(w, (0.05, 0.05, 0.03), step(0.2, 0.4, noise(q, 1.7, 18)) * 0.55)
    w = w * (1.0 - 0.35 * np.exp(-((b - 0.46) / 0.05) ** 2))[:, None]
    c = np.where((a > 0.25)[:, None], w, c)
    alb[:h] = np.concatenate([c, np.where(a > 0.25, 0.34, 0.75)[:, None]], 1).reshape(h, S, 4)
    nor[:h] = (0.5, 0.5, 1.0, 0.0)


def spread(img, hit, size, times=10):
    """Bleeds the paint out past the edges of each island."""
    img = img.reshape(size, size, -1).copy()
    hit = hit.reshape(size, size).copy()
    for _ in range(times):
        acc = np.zeros_like(img)
        num = np.zeros((size, size), np.float32)
        for ax, d in ((0, 1), (0, -1), (1, 1), (1, -1)):
            h = np.roll(hit, d, ax)
            acc += np.roll(img, d, ax) * h[..., None]
            num += h
        new = ~hit & (num > 0)
        img[new] = acc[new] / num[new][:, None]
        hit |= new
    # What is left gets the average, so the small mips do not go dark at the edges.
    img[~hit] = img[hit].mean(0)
    return img


def save_png(name, rgba):
    size = rgba.shape[0]
    img = bpy.data.images.new(name, size, size, alpha=True)
    img.alpha_mode = 'CHANNEL_PACKED'
    img.pixels.foreach_set(np.clip(rgba, 0, 1).astype(np.float32).ravel())
    img.filepath_raw = os.path.join(OUT, name + ".png")
    img.file_format = 'PNG'
    img.save()
    bpy.data.images.remove(img)
    print("WROTE", name, size)


def build_head():
    rnd = np.random.RandomState(1798)
    v, q = surface_nets((-6.6, -3.6, -6.2), (6.6, 8.2, 9.0), CELL)
    print("SKIN", len(v), "vertices")
    head = make("head", v, q, HIDE)
    # Only the one skin: anything adrift inside it goes.
    bm = bmesh.new()
    bm.from_mesh(head.data)
    left, best = set(bm.verts), []
    while left:
        run, seen = [left.pop()], []
        while run:
            x = run.pop()
            seen.append(x)
            for e in x.link_edges:
                o = e.other_vert(x)
                if o in left:
                    left.remove(o)
                    run.append(o)
        if len(seen) > len(best):
            best = seen
    keep = set(best)
    bmesh.ops.delete(bm, geom=[x for x in bm.verts if x not in keep], context='VERTS')
    bm.to_mesh(head.data)
    bm.free()
    de = head.modifiers.new("dec", 'DECIMATE')
    de.ratio = HEAD_TRIS / tris(head)
    pick(head)
    bpy.ops.object.modifier_apply(modifier="dec")
    a = head.data.attributes.get("part") or head.data.attributes.new("part", 'INT', 'FACE')
    a.data.foreach_set("value", [HIDE] * len(head.data.polygons))
    extras = barnacles(rnd) + wrack(rnd)
    head = join([head] + extras)
    print("TRIS head", tris(head))
    # The lids and the beak are painted on the same sheet, laid out far off to one side.
    movers = [lid(True), lid(False), beak(True), beak(False)]
    away = [20.0, 30.0, 40.0, 50.0]
    names = [o.name for o in movers]
    for o, d in zip(movers, away):
        o.data.transform(Matrix.Translation((d, 0, 0)))
        print("TRIS", o.name, tris(o))
    whole = join([head] + movers)
    soften(whole)
    unwrap(whole)
    pos, nrm, part, sway, hit = bake_vectors(whole, HEAD_TEX)
    hit &= part < SHELLS
    print("TEXELS", hit.mean())
    c, r, n = (np.zeros((len(pos), 3), np.float32), np.full(len(pos), 0.5, np.float32), np.zeros((len(pos), 3), np.float32))
    c[hit], r[hit], n[hit] = paint_head(pos[hit], nrm[hit], part[hit], sway[hit])
    S = HEAD_TEX
    alb = spread(np.concatenate([c, r[:, None]], 1), hit, S)
    nn = np.concatenate([spread(n * 0.5 + 0.5, hit, S), np.ones((S, S, 1), np.float32)], 2)
    paint_low(alb, nn)
    save_png("kraken_head_albedo", alb)
    save_png("kraken_head_normal", nn)
    # How it swings and hangs goes out as a second UV (which the export turns upside down).
    uv2 = whole.data.uv_layers.new(name="sway_uv")
    sw, fr = np.empty(len(whole.data.vertices), np.float32), np.empty(len(whole.data.vertices), np.float32)
    whole.data.attributes["sway"].data.foreach_get("value", sw)
    whole.data.attributes["free"].data.foreach_get("value", fr)
    print("HANGS FREE", fr.max(), "m at most")
    li = np.empty(len(whole.data.loops), np.int64)
    whole.data.loops.foreach_get("vertex_index", li)
    uv2.data.foreach_set("uv", np.stack([sw[li], 1.0 - fr[li] / HANG_MOST], 1).ravel())
    # And apart again.
    out = [whole]
    for name, d in zip(names, away):
        pick(whole)
        bpy.ops.object.mode_set(mode='EDIT')
        bpy.ops.mesh.select_all(action='DESELECT')
        bm = bmesh.from_edit_mesh(whole.data)
        for f in bm.faces:
            if abs(f.calc_center_median().x - d) < 4.0:
                f.select_set(True)
        bmesh.update_edit_mesh(whole.data)
        bpy.ops.mesh.separate(type='SELECTED')
        bpy.ops.object.mode_set(mode='OBJECT')
        o = [x for x in bpy.context.selected_objects if x is not whole][0]
        o.data.transform(Matrix.Translation((-d, 0, 0)))
        o.name = o.data.name = name
        out.append(o)
    whole.name = whole.data.name = "head"
    return out


# ------------------------------------------------------------------ the arm

def arm_radius(s):
    return ARM_THICK + (ARM_TIP - ARM_THICK) * np.asarray(s, np.float64) ** 0.92


# The sheet: the arm's hide fills it down to here (v), the suckers' faces lie below.
STRIP = 0.84
SUCKER_KINDS = 6


def sucker_rows():
    """Where each sucker sits: (s, row, size). Two rows, staggered."""
    out = []
    for row in (0, 1):
        s = 0.10 + (0.0 if row else 0.018)
        while s < 0.965:
            r = float(arm_radius(s))
            out.append((s, row, r * 0.335))
            s += max(r * 0.92, 0.24) / ARM_LEN
    return out


def section(a):
    """The arm's cut across: a round back, a flattened belly. a is round from its right
    side; -90 degrees is the belly."""
    x, y = math.cos(a), math.sin(a)
    if y < 0:
        y *= 0.78
        x *= 1.0 + 0.05 * abs(math.sin(a))
    return x, y


def build_arm():
    sides, rings = 13, 42
    v, uv, f = [], [], []
    for i in range(rings):
        s = (i / (rings - 1)) ** 1.05
        r = float(arm_radius(s))
        for k in range(sides + 1):
            # The seam runs up the back... the texture joins there.
            a = math.pi / 2 + math.tau * k / sides
            x, y = section(a)
            lump = 1.0 + 0.05 * float(noise(np.array([[x * 1.2, y * 1.2, s * 14.0]]), 1.0, 91)[0]) * (1 if 0 < k < sides else 0)
            v.append((x * r * lump, y * r * lump, -s * ARM_LEN))
            uv.append((s, 1.0 - STRIP * k / sides))
    n = sides + 1
    for i in range(rings - 1):
        for k in range(sides):
            f.append((i * n + k, i * n + k + 1, (i + 1) * n + k + 1, (i + 1) * n + k))
    # The point.
    tip = len(v)
    v.append((0.0, 0.0, -ARM_LEN - 0.12))
    uv.append((1.0, 1.0 - STRIP * 0.5))
    for k in range(sides):
        f.append(((rings - 1) * n + k, (rings - 1) * n + k + 1, tip))
    rnd = np.random.RandomState(5)
    cell = (1.0 - STRIP)
    for s, row, size in sucker_rows():
        r = float(arm_radius(s))
        side = 1 if row else -1
        a = math.radians(-90 + side * 33)
        x, y = section(a)
        c = np.array([x * r, y * r, -s * ARM_LEN]) * [0.97, 0.97, 1.0]
        nrm = unit([x * 0.75, y * 1.25, 0.0])
        t = np.array([0.0, 0.0, -1.0])
        b = np.cross(nrm, t)
        big = r > 0.5
        m = 8 if big else 6
        size *= 0.92 + 0.16 * rnd.random_sample()
        prof = [(-0.15, 1.02), (0.36, 0.96), (0.40, 0.70), (0.10, 0.0)] if big else [(-0.1, 1.0), (0.36, 0.85), (0.12, 0.0)]
        kind = rnd.randint(SUCKER_KINDS)
        cu, cv = (kind + 0.5) * cell * 1.0, cell * 0.5
        start = len(v)
        for h, k in prof[:-1]:
            for j in range(m):
                an = math.tau * j / m + 0.2
                d = b * math.cos(an) + t * math.sin(an)
                v.append(tuple(c + nrm * h * size + d * k * size))
                uv.append((cu + math.cos(an) * k * cell * 0.47, cv + math.sin(an) * k * cell * 0.47))
        v.append(tuple(c + nrm * prof[-1][0] * size))
        uv.append((cu, cv))
        rows = len(prof) - 1
        for i in range(rows - 1):
            for j in range(m):
                f.append((start + i * m + j, start + i * m + (j + 1) % m, start + (i + 1) * m + (j + 1) % m, start + (i + 1) * m + j))
        for j in range(m):
            f.append((start + (rows - 1) * m + j, start + (rows - 1) * m + (j + 1) % m, start + rows * m))
    ob = make("arm", v, f, uv=uv)
    # Every face outwards (the suckers' winding depends on which side they are).
    me = ob.data
    for p in me.polygons:
        p.use_smooth = True
    for a in ("part", "sway"):
        me.attributes.remove(me.attributes[a])
    bm = bmesh.new()
    bm.from_mesh(me)
    flip = []
    for fc in bm.faces:
        c = from_blender(np.array(fc.calc_center_median()))
        nn = from_blender(np.array(fc.normal))
        if len(fc.verts) and nn @ np.array([c[0], c[1], 0.0]) < 0:
            flip.append(fc)
    # The suckers' cups face out along the arm's own side as the hide does, bar the
    # little inner slope, which faces in on itself: judge that by its ring's winding.
    bmesh.ops.reverse_faces(bm, faces=flip)
    bm.to_mesh(me)
    bm.free()
    print("TRIS arm", tris(ob), "suckers", len(sucker_rows()))
    paint_arm()
    return ob


def paint_arm():
    S = ARM_TEX
    hs = int(round(S * STRIP))
    # Rows from the top of the sheet (v = 1) down.
    s = (np.arange(S) + 0.5) / S
    k = (np.arange(hs) + 0.5) / hs
    K, U = np.meshgrid(k, s, indexing="ij")
    a = math.pi / 2 + math.tau * K
    r = arm_radius(U)
    x, y = np.cos(a), np.sin(a)
    p = np.stack([x * r, y * r, -U * ARM_LEN], -1).reshape(-1, 3).astype(np.float32)
    # Detail shrinks with the arm.
    z = np.cumsum(1.0 / np.maximum(arm_radius(s), 0.22)) / S * ARM_LEN
    q = np.stack([x * 1.4, y * 1.4, np.broadcast_to(z, x.shape) * 1.1], -1).reshape(-1, 3).astype(np.float32)
    belly = step(0.30, -0.16, y.ravel() + 0.16 * noise(q, 1.6, 101) + 0.08 * noise(q, 5.0, 102))

    def height(q, y):
        """The arm's relief, in arm radii."""
        n = noise(q, 0.9, 103)
        rings = (1.0 - np.abs(np.sin(q[:, 2] * 3.4 + 1.8 * n + 0.6 * q[:, 0]))) ** 3
        h = -0.036 * rings * (0.45 + 0.55 * step(-0.4, 0.4, y))
        w = noise(q, 1.9, 104)
        h = h + 0.16 * np.maximum(w - 0.2, 0) * step(0.0, 0.7, y)
        w = noise(q, 4.2, 105)
        h = h + 0.07 * np.maximum(w - 0.12, 0) * step(-0.1, 0.5, y)
        # A soft muscle down each flank, and the groove between the two rows of suckers.
        h = h + 0.012 * noise(q, 7.0, 106) + 0.008 * noise(q, 14.0, 107)
        return h
    yy = y.ravel()
    h = height(q, yy).reshape(hs, S)
    c = hide_colour(np.stack([q[:, 0] * 1.25, q[:, 1] * 1.25, q[:, 2] * 1.35], 1) + 30.0, None)
    under = np.tile(np.array(BELLY, np.float32), (len(q), 1))
    under = mix(under, np.array(BELLY) * [0.72, 0.62, 0.62], step(-0.1, 0.35, fbm(q, 1.2, 3, 108)) * 0.8)
    c = mix(c, under, belly)
    # A dusky line where the back's colour gives out.
    c = mix(c, PLUM, np.exp(-((belly - 0.35) / 0.22) ** 2) * 0.45)
    # Round scars left by what it has fought, and slashes.
    rnd = np.random.RandomState(12)
    for i in range(16):
        cs, ck, cr = 0.1 + 0.75 * rnd.random_sample(), rnd.choice([0.08, 0.16, 0.24, 0.8, 0.88, 0.95]), 0.16 + 0.14 * rnd.random_sample()
        rr = arm_radius(cs)
        du = (U - cs) * ARM_LEN / rr
        dk = (K - ck) * math.tau
        if i % 3:
            d = np.abs(np.hypot(du, dk) - cr) / 0.05
        else:
            d = np.hypot((du * 0.8 + dk * 0.6) / 0.05, np.maximum(np.abs(du * 0.6 - dk * 0.8) - 0.5, 0) / 0.1)
        m = np.exp(-(d ** 2)).ravel()
        c = mix(c, SCAR, m * 0.75)
        h = h - 0.03 * m.reshape(hs, S)
    # Creases dark, ridges worn.
    def blur(a, n):
        for ax in (0, 1):
            t = a
            a = sum(np.roll(t, j, ax) for j in range(-n, n + 1)) / (2 * n + 1)
        return a
    edge = (h - blur(h, 9)).ravel()
    c = c * (1.0 + np.clip(edge * 22.0, -0.55, 0.6))[:, None]
    # Shade between the suckers, and under their rims.
    occ = np.zeros((hs, S), np.float32)
    for ss, row, size in sucker_rows():
        rr = float(arm_radius(ss))
        ck = (-math.radians(90) + (1 if row else -1) * math.radians(33) - math.pi / 2) / math.tau % 1.0
        du = (U - ss) * ARM_LEN / size
        dk = (K - ck) * math.tau * rr / size
        d = np.hypot(du, dk)
        occ = np.maximum(occ, step(1.75, 0.95, d))
    c = c * (1.0 - 0.62 * occ.ravel())[:, None]
    c = c * (0.90 + 0.12 * np.clip(yy, -0.4, 1))[:, None]
    rough = np.clip(0.42 + 0.15 * noise(q, 1.2, 109) - edge * 2.0, 0.32, 0.75)
    alb = np.zeros((S, S, 4), np.float32)
    nor = np.zeros((S, S, 4), np.float32)
    nor[..., :] = (0.5, 0.5, 1.0, 1.0)
    # Image rows run from the bottom: row 0 is v = 0.
    alb[S - hs:] = np.concatenate([c, rough[:, None]], 1).reshape(hs, S, 4)[::-1]
    # Slopes in metres per metre along u (s) and v (up the sheet).
    rr = arm_radius(U)
    dhdu = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * rr / (2.0 * ARM_LEN / S)
    dhdv = -(np.roll(h, -1, 0) - np.roll(h, 1, 0)) * rr / (2.0 * math.tau * rr / hs)
    dhdu[:, 0] = dhdu[:, -1] = 0
    t = np.stack([-dhdu, -dhdv, np.ones_like(dhdu)], -1) * [1.0, 1.0, 1.0]
    t /= np.linalg.norm(t, axis=-1, keepdims=True)
    nor[S - hs:, :, :3] = (t * 0.5 + 0.5)[::-1]
    # The suckers' faces.
    sq = S - hs
    g = (np.arange(sq) + 0.5) / sq * 2 - 1
    Y, X = np.meshgrid(g, g, indexing="ij")
    for kind in range(int(S / sq)):
        d = np.hypot(X, Y) / 0.94
        an = np.arctan2(Y, X)
        q = np.stack([X.ravel() * 1.6, Y.ravel() * 1.6, np.full(sq * sq, kind * 7.0)], 1).astype(np.float32)
        n = fbm(q, 1.4, 3, 110).reshape(sq, sq)
        d = d * (1.0 + 0.05 * n)
        rays = 0.5 + 0.5 * np.cos(an * 18 + 3 * n)
        c = np.tile(np.array(SUCKER, np.float32), (sq * sq, 1))
        c = mix(c, np.array(BELLY) * [0.85, 0.7, 0.7], step(0.0, 0.4, n).ravel() * 0.7)
        c = c * (1.0 - 0.28 * (rays * step(0.42, 0.62, d) * step(0.95, 0.8, d)).ravel())[:, None]
        c = mix(c, np.array(MAW) * 0.6, (step(0.60, 0.40, d) * 0.75).ravel())
        c = mix(c, (0.05, 0.025, 0.03), step(0.34, 0.16, d).ravel())
        c = mix(c, np.array(BELLY) * 0.45, step(0.86, 1.02, d).ravel())
        x0 = kind * sq
        alb[:sq, x0:x0 + sq] = np.concatenate([c, np.full((sq * sq, 1), 0.36, np.float32)], 1).reshape(sq, sq, 4)
    save_png("kraken_arm_albedo", alb)
    save_png("kraken_arm_normal", nor)


def main():
    global OUT
    OUT = os.path.abspath(OUT)
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    obs = build_head() + [build_arm()]
    for o in obs:
        o.data.materials.clear()
    pick(obs[0], obs[1:])
    path = os.path.join(OUT, "kraken.glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_apply=True,
                              export_animations=False, export_yup=True, export_materials='NONE', export_tangents=False)
    print("EXPORTED", path)


if __name__ == "__main__":
    main()
