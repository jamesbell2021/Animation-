"""What the keepers put up in the street in Hold the Town, one GLB each in
art/props/defences/ (scenes/horde/horde_build.gd sets them down).

    blender -b -P art/source/props/build_defences.py -- <out_dir> [name ...] [--preview <png_dir>]

    barricade_a, _b, _c   fish boxes, a herring barrel, boards and sharpened poles, three
                          metres of it. As it's broken it loses _c and then _b
    spikes                boat nails driven up through planks, gaffs, a coil of barbed wire
    drum                  forty-five gallons of petrol
    drum_wreck            the same drum after a winter in the sea (it washes up on the rock)
    lamp                  an arc lamp on a braced post, a battery at its foot
    plank                 a broken board, for when any of it comes apart

On the ground at the origin, their long way along X. Life size and a bit: they have to be
read from the roofs.
"""

import math
import os
import random
import sys

import bmesh
import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.dont_write_bytecode = True
import kit  # noqa: E402
from kit import Matrix, Thing, Vector, noise  # noqa: E402

ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
PREVIEW = None
if "--preview" in ARGV:
    i = ARGV.index("--preview")
    PREVIEW = ARGV[i + 1]
    del ARGV[i:i + 2]
OUT = ARGV[0] if ARGV else os.path.join(os.path.dirname(__file__), "..", "..", "props", "defences")
ONLY = ARGV[1:]

# Bigger things than the ones in a hand: their grain and their shade reach further.
kit.TILE = 0.55
kit.SHADE = 0.22

RUST = (0.33, 0.17, 0.09)
RUST_PALE = (0.46, 0.27, 0.15)


def _move(g, first, at, rot):
    """Turn and set down every part made since the `first`."""
    m = Matrix.Translation(Vector(at)) @ Matrix.Rotation(rot[2], 4, 'Z') @ Matrix.Rotation(rot[1], 4, 'Y') @ Matrix.Rotation(rot[0], 4, 'X')
    for o in g.parts[first:]:
        o.data.transform(m)


def _bits(co, scale, seed):
    return 0.6 * noise.noise(co * scale + Vector((seed, seed * 2.3, 0.0))) + 0.4 * noise.noise(co * scale * 2.7 + Vector((0.0, seed, seed)))


def _smooth(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


def _board(g, a, b, wide, thick, stuff, face=(0, -1, 0), rnd=None, bevel=0.004):
    """A sawn board from a to b, its broad side to `face`, its ends not quite square."""
    a, b = Vector(a), Vector(b)
    d = (b - a).normalized()
    n = Vector(face)
    n = (n - d * n.dot(d)).normalized()
    w = d.cross(n)
    ln = (b - a).length
    bm = Thing._new()
    vs = {}
    for i, t in enumerate((0.0, 0.34, 0.68, 1.0)):
        for su in (-1, 1):
            for sv in (-1, 1):
                skew = 0.0 if rnd is None or i in (1, 2) else rnd.uniform(-0.03, 0.03) * su
                bow = 0.0 if rnd is None else 0.010 * math.sin(t * math.pi) * (1 if len(g.parts) % 2 else -1)
                vs[i, su, sv] = bm.verts.new(a + d * (ln * t + skew) + w * su * wide * 0.5 + n * (sv * thick * 0.5 + bow))
    for i in range(3):
        for (su, sv), (tu, tv) in (((-1, -1), (1, -1)), ((1, -1), (1, 1)), ((1, 1), (-1, 1)), ((-1, 1), (-1, -1))):
            bm.faces.new((vs[i, su, sv], vs[i, tu, tv], vs[i + 1, tu, tv], vs[i + 1, su, sv]))
    for i in (0, 3):
        bm.faces.new([vs[i, su, sv] for su, sv in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    Thing._bevel(bm, bevel, 1)
    # Its grain along it, whichever way it lies.
    uv = bm.loops.layers.uv[0]
    off = Vector((random.random(), random.random()))
    bm.normal_update()
    for f in bm.faces:
        across = w if abs(f.normal.dot(n)) > 0.5 else n
        for lp in f.loops:
            c = lp.vert.co - a
            lp[uv].uv = Vector((c.dot(d) / kit.TILE, c.dot(across) / kit.TILE)) + off
    return g._part(bm, stuff)


def _nail(g, at, out, stuff="iron", r=0.011):
    g.lathe([(r, 0.0), (r * 0.9, 0.004), (r * 0.4, 0.007)], stuff, at, out, sides=6, worn=(0, 1))


def _pole(g, a, b, r, stuff="bleached", point=0.0, seed=0, tip="ash"):
    """A rough pole, cut to a point at b over the last `point` metres."""
    a, b = Vector(a), Vector(b)
    d = (b - a)
    ln = d.length
    body = ln - point

    def knots(ang, i):
        return 1.0 + 0.10 * noise.noise(Vector((math.cos(ang) * 1.3, math.sin(ang) * 1.3, i * 0.9 + seed * 3.1)))
    n = 6
    g.lathe([(r * 0.93, 0.0)] + [(r * (1.0 + 0.05 * math.sin(k * 1.9 + seed)), 0.01 + (body - 0.01) * k / n) for k in range(n + 1)], stuff, a, d, sides=9, wave=knots, caps=True)
    if point > 0.0:
        # Hewn with an axe: flats, and the clean wood showing.
        g.lathe([(r * 0.99, body - 0.002), (r * 0.72, body + point * 0.36), (r * 0.36, body + point * 0.72), (r * 0.05, body + point)], tip, a, d, sides=5)


def _sack(g, at, yaw, size=(0.60, 0.36, 0.20), seed=0, tilt=0.0):
    bm = Thing._new()
    bmesh.ops.create_cube(bm, size=2.0)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=5, use_grid_fill=True)
    for v in bm.verts:
        p = v.co.copy()
        # A pillow: fat in the middle, pinched along the ends where it's tied.
        ex, ey = abs(p.x), abs(p.y)
        fat = (1.0 - ex ** 4) ** 0.5 * 0.86 + 0.14
        q = Vector((p.x * (1.0 - 0.10 * ey ** 3), p.y * (0.80 + 0.20 * (1.0 - ex ** 3)) * (1.0 - 0.10 * abs(p.z) ** 2), p.z * fat * (1.0 - 0.62 * ey ** 4)))
        lump = noise.noise(Vector((p.x * 2.1 + seed * 5.0, p.y * 2.1, p.z * 2.1 + seed)))
        q *= 1.0 + 0.10 * lump
        # Slumped on the ground.
        if q.z < 0.0:
            q.z *= 0.80
        v.co = Vector((q.x * size[0] * 0.5, q.y * size[1] * 0.5, q.z * size[2] * 0.5))
    Thing._layout(bm)
    Thing._place(bm, (0, 0, 0), (0, tilt, yaw))
    bmesh.ops.translate(bm, vec=Vector(at), verts=bm.verts)
    g._part(bm, "hessian")
    # The tied neck.
    d = Vector((math.cos(yaw), math.sin(yaw), 0.0))
    e = Vector(at) + d * size[0] * 0.5 * 0.94
    g.lathe([(0.030, -0.02), (0.017, 0.0), (0.034, 0.045), (0.010, 0.055)], "hessian", tuple(e), d, sides=8, wave=lambda a, i: 1.0 + 0.22 * math.sin(a * 4.0))


def _fish_box(g, at, rot, rnd, size=(0.90, 0.54, 0.34), stuff="bleached", ends="ash_dark"):
    """The boxes the market sends out: slatted, with a stout end and a slot for the hands."""
    first = len(g.parts)
    lx, ly, lz = size
    t = 0.022
    for sx in (-1, 1):
        x = sx * (lx * 0.5 - t * 0.7)
        # An end is two boards, the slot for the hands between them.
        lo = lz * 0.56
        g.box((t * 1.5, ly - t * 2.0, lo), (x, 0, lo * 0.5 + 0.004), ends, bevel=0.004, segs=1)
        hi = lz * 0.27
        g.box((t * 1.5, ly - t * 2.0, hi), (x, 0, lz - hi * 0.5), ends, bevel=0.004, segs=1)
        for sy in (-1, 1):
            g.box((0.045, 0.045, lz - 0.01), (sx * (lx * 0.5 - t * 1.5 - 0.024), sy * (ly * 0.5 - t - 0.023), lz * 0.5), ends, bevel=0.003, segs=1)
    slats = 3
    h = (lz - 0.028) / slats
    for sy in (-1, 1):
        for k in range(slats):
            g.box((lx, t, h - 0.012), (rnd.uniform(-0.006, 0.006), sy * (ly * 0.5 - t * 0.5), 0.016 + h * (k + 0.5)), stuff, rot=(0, rnd.uniform(-0.008, 0.008), 0), bevel=0.003, segs=1)
            for sx in (-1, 1):
                _nail(g, (sx * (lx * 0.5 - 0.045), sy * (ly * 0.5), 0.016 + h * (k + 0.5)), (0, sy, 0), r=0.008)
    for k in range(3):
        w = (ly - 0.02) / 3
        g.box((lx - 0.01, w - 0.016, 0.016), (0, -ly * 0.5 + 0.01 + w * (k + 0.5), 0.010), stuff, bevel=0.003, segs=1)
    _move(g, first, at, rot)


def _stones(g, at, spread, n, rnd, size=0.11):
    for k in range(n):
        s = size * rnd.uniform(0.7, 1.25)
        p = (at[0] + rnd.uniform(-1, 1) * spread[0], at[1] + rnd.uniform(-1, 1) * spread[1], at[2] + rnd.uniform(-0.02, 0.05))
        g.lump(p, (s * 1.2, s, s * 0.8), "whinstone", rough=0.18, scale=1.3, seed=rnd.random() * 9.0, detail=2, rot=(rnd.random(), rnd.random(), rnd.random() * 6.0))


def _damp(g, reach=0.35, salt=True):
    """Wood that has stood on a quay: black and green at the foot, bleached on top."""
    def stain(co, n, stuff):
        if stuff in ("bleached", "ash_dark", "ash"):
            low = 1.0 - _smooth(0.02, reach, co.z + 0.10 * _bits(co, 5.0, 3.0)) if reach > 0.0 else 0.0
            if low > 0.02:
                return (0.10, 0.095, 0.07), low * 0.72
            if salt and n.z > 0.6:
                return (0.66, 0.64, 0.58), 0.34 + 0.2 * _bits(co, 6.0, 8.0)
        elif stuff == "hessian":
            return (0.20, 0.17, 0.11), 0.55 * (1.0 - _smooth(0.0, 0.16, co.z)) + 0.25 * max(0.0, _bits(co, 7.0, 1.0))
        elif stuff == "iron":
            return RUST, 0.62 + 0.4 * _bits(co, 22.0, 5.0)
        return None
    g.stain = stain


def build_barricade_a():
    """What's left to the last: a row of fish boxes full of stones, two posts, boards."""
    g = Thing("barricade_a")
    rnd = random.Random(4)
    for i, x in enumerate((-0.985, 0.0, 0.985)):
        yaw = (-0.05, 0.035, 0.07)[i]
        y = (0.02, -0.03, 0.03)[i]
        _fish_box(g, (x, y, 0.0), (0, 0, yaw), rnd, size=(0.93, 0.60, 0.40), stuff="bleached" if i != 1 else "ash_dark", ends="ash_dark" if i != 1 else "bleached")
        _stones(g, (x, y, 0.29), (0.32, 0.16), 9, rnd, 0.12)
    for i, x in enumerate((-0.49, 0.49)):
        g.box((0.105, 0.105, 1.24), (x, 0.0, 0.62), "ash_dark", rot=(0.02 - 0.05 * i, 0.03 - 0.07 * i, 0.12 * i), bevel=0.008, segs=1)
    # Boards along its foot, both sides.
    for sy in (-1, 1):
        _board(g, (-1.40, sy * 0.355, 0.17 + 0.03 * sy), (1.42, sy * 0.350, 0.20 - 0.02 * sy), 0.150, 0.028, "ash_dark" if sy < 0 else "bleached", (0, sy, 0), rnd)
        for x in (-1.30, -0.52, 0.46, 1.32):
            _nail(g, (x, sy * 0.371, 0.185 + 0.02 * sy + rnd.uniform(-0.03, 0.03)), (0, sy, 0))
    # Sacks of sand to keep it there.
    for k, (x, y, yaw) in enumerate(((-1.02, -0.56, 0.12), (0.22, -0.58, -0.10), (1.05, 0.56, 3.0), (-0.28, 0.57, 0.16))):
        _sack(g, (x, y, 0.082), yaw, seed=k)
    _damp(g)
    return g


def build_barricade_b():
    """The second course: boxes on their sides, a herring barrel, boards nailed across."""
    g = Thing("barricade_b")
    rnd = random.Random(9)
    z = 0.40
    _fish_box(g, (-0.92, 0.02, z + 0.27), (math.pi * 0.5, 0.0, 0.10), rnd, size=(0.88, 0.40, 0.46), stuff="ash_dark", ends="bleached")
    _fish_box(g, (0.02, -0.02, z), (0.0, 0.03, -0.09), rnd, size=(0.84, 0.52, 0.34), stuff="bleached", ends="ash_dark")
    _stones(g, (0.02, -0.02, z + 0.24), (0.28, 0.13), 7, rnd, 0.11)
    # The barrel, lying along it.
    c, r = Vector((0.98, 0.0, z + 0.235)), 0.205
    first = len(g.parts)
    prof = [(r * 0.86, -0.37), (r * 0.905, -0.366), (r * 0.97, -0.24), (r * 1.07, -0.10), (r * 1.09, 0.0), (r * 1.07, 0.10), (r * 0.97, 0.24), (r * 0.905, 0.366), (r * 0.86, 0.37)]
    g.lathe(prof, "ash_dark", (0, 0, 0), (1, 0, 0), sides=36, wave=lambda a, i: 1.0 - 0.030 * (1.0 if int(a / kit.TAU * 36 + 0.5) % 3 == 0 else 0.0), caps=False)
    for sx in (-1, 1):
        g.lathe([(r * 0.86, 0.0), (r * 0.84, -0.030 * sx), (0.002, -0.030 * sx)], "bleached", (0.366 * sx, 0, 0), (1, 0, 0), sides=24, caps=False)
    for h in (-0.31, -0.20, 0.20, 0.31):
        rr = r * (0.955 if abs(h) > 0.25 else 1.012)
        g.lathe([(rr, -0.018), (rr + 0.006, -0.018), (rr + 0.006 + 0.004 * (1 if abs(h) < 0.25 else 0), 0.018), (rr, 0.018)], "iron", (h, 0, 0), (1, 0, 0), sides=28, caps=False)
    _move(g, first, tuple(c), (0.4, 0.02, -0.07))
    # Boards across both faces, one of them a door's.
    for sy in (-1, 1):
        a = 0.055 * sy
        _board(g, (-1.44, sy * 0.33, 0.62 - a), (1.40, sy * 0.33, 0.66 + a), 0.165, 0.030, "bleached" if sy < 0 else "ash_dark", (0, sy, 0), rnd)
        _board(g, (-1.18, sy * 0.36, 0.88 + a), (1.10, sy * 0.36, 0.80 - a), 0.135, 0.028, "ash_dark" if sy < 0 else "bleached", (0, sy, 0), rnd)
        for x in (-1.32, -0.50, 0.49, 1.28):
            _nail(g, (x, sy * 0.349, 0.64 + 0.03 * sy * x + rnd.uniform(-0.03, 0.03)), (0, sy, 0))
        for x in (-1.06, -0.50, 0.49, 0.98):
            _nail(g, (x, sy * 0.378, 0.84 - 0.04 * sy * x + rnd.uniform(-0.02, 0.02)), (0, sy, 0))
    # Lashings round the posts.
    for x in (-0.49, 0.49):
        for k in range(5):
            zz = 0.965 + 0.019 * k
            g.pipe([(x - 0.066, -0.066, zz), (x + 0.066, -0.066, zz + 0.006), (x + 0.066, 0.066, zz + 0.010), (x - 0.066, 0.066, zz + 0.014)], 0.0098, "rope", sides=6, steps=3, closed=True)
    _damp(g, 0.0)
    return g


def build_barricade_c():
    """What goes first: the baulk along the top and the sharpened poles through it."""
    g = Thing("barricade_c")
    rnd = random.Random(21)
    g.box((2.92, 0.135, 0.135), (0.0, 0.0, 1.155), "ash_dark", rot=(0.12, 0.016, 0.012), bevel=0.014, segs=1)
    for i in range(7):
        x = -1.32 + 0.44 * i + rnd.uniform(-0.05, 0.05)
        s = -1.0 if i % 2 == 0 else 1.0
        foot = Vector((x + rnd.uniform(-0.06, 0.06), -s * 0.50, 0.24))
        over = Vector((x, s * 0.03, 1.235 + 0.018 * (i % 3)))
        d = (over - foot).normalized()
        _pole(g, foot, over + d * rnd.uniform(0.52, 0.70), 0.034 + 0.004 * (i % 2), stuff="bleached" if i % 3 else "ash_dark", point=0.21, seed=i)
        # Lashed where it crosses.
        for k in range(4):
            c = over - d * (0.030 - 0.020 * k)
            q = Vector((0, 0, 1)).rotation_difference(d)
            g.pipe([tuple(c + q @ Vector((0.043 * math.cos(kit.TAU * j / 6), 0.043 * math.sin(kit.TAU * j / 6), 0.004 * j / 6))) for j in range(6)], 0.0085, "rope", sides=5, steps=2, closed=True)
    # The head rope of a net, its corks still on it, slung along the front and the back.
    for s in (-1, 1):
        pts = []
        for k in range(17):
            t = k / 16
            x = -1.38 + 2.76 * t
            pts.append((x, s * (0.17 + 0.05 * abs(math.sin(t * math.pi * 3.0))), 1.10 - 0.17 * abs(math.sin(t * math.pi * 3.0 + 0.3 * s)) + 0.02 * s))
        g.pipe(pts, 0.0090, "tarred", sides=6, steps=2)
        for k in range(1, 16, 2):
            a, b = Vector(pts[k]), Vector(pts[k + 1])
            d = (b - a).normalized()
            g.lathe([(0.026, -0.052), (0.040, -0.036), (0.043, 0.0), (0.040, 0.036), (0.026, 0.052)], "cork", tuple(a), d, sides=10)
    _damp(g, 0.0)
    return g


def build_spikes():
    """A mat of planks with boat nails driven up through it, gaff hooks between them, and
    barbed wire over the lot."""
    g = Thing("spikes")
    rnd = random.Random(5)
    for x in (-0.60, 0.62):
        g.box((0.095, 1.86, 0.050), (x, 0.0, 0.026), "ash_dark", rot=(0, 0, 0.02 * x), bevel=0.006, segs=1)
    feet = []
    for i in range(6):
        y = -0.79 + 0.316 * i
        w = rnd.uniform(0.21, 0.25)
        ln = rnd.uniform(1.72, 1.90)
        a = rnd.uniform(-0.018, 0.018)
        x0 = rnd.uniform(-0.03, 0.03)
        _board(g, (x0 - ln * 0.5, y - a * ln * 0.5, 0.070), (x0 + ln * 0.5, y + a * ln * 0.5, 0.070), w, 0.034, "bleached" if i % 2 else "ash_dark", (0, 0, 1), rnd)
        n = 6 if i % 2 else 5
        for k in range(n):
            x = -0.80 + 1.60 * (k + (0.0 if i % 2 else 0.5)) / (n - 1 if i % 2 else n) + rnd.uniform(-0.05, 0.05)
            foot = Vector((x, y + rnd.uniform(-0.05, 0.05), 0.084))
            h = rnd.uniform(0.27, 0.42)
            d = Vector((rnd.uniform(-0.30, 0.30), rnd.uniform(-0.30, 0.30), 1.0)).normalized()
            r = rnd.uniform(0.0125, 0.0165)
            # Square iron, hammered to a point; its top is bright.
            g.lathe([(r * 1.05, 0.0), (r, h * 0.45)], "iron", foot, d, sides=4, caps=False)
            g.lathe([(r, h * 0.45), (r * 0.62, h * 0.80), (0.0006, h)], "steel", foot, d, sides=4, caps=False)
            feet.append(foot)
    # Gaffs, their shafts sawn off and nailed down.
    for x, y, yaw in ((-0.45, -0.42, 0.5), (0.40, 0.26, 2.7), (0.10, -0.66, 1.5), (-0.62, 0.52, -0.6)):
        d = Vector((math.cos(yaw), math.sin(yaw), 0.0))
        o = Vector((x, y, 0.108))
        _pole(g, o - d * 0.24, o + d * 0.10, 0.019, "ash", seed=x)
        g.wrap(tuple(o + d * 0.02), tuple(o + d * 0.10), 0.019, 0.0045, "tarred")
        g.pipe([tuple(o + d * 0.09), tuple(o + d * 0.18 + Vector((0, 0, 0.02))), tuple(o + d * 0.24 + Vector((0, 0, 0.12))), tuple(o + d * 0.17 + Vector((0, 0, 0.235))), tuple(o + d * 0.09 + Vector((0, 0, 0.225)))], 0.0095, "steel", sides=7, steps=4, r2=0.0022)
    # Barbed wire, sprung out in coils.
    for row, (y, r) in enumerate(((-0.34, 0.150), (0.46, 0.165))):
        turns, per = 5, 11
        pts = []
        for k in range(turns * per + 1):
            t = k / (turns * per)
            a = kit.TAU * t * turns
            pts.append((-0.88 + 1.76 * t + 0.03 * math.sin(a * 0.7), y + r * math.cos(a) * 1.15 + 0.05 * math.sin(t * 9.0), 0.092 + r + r * math.sin(a) + 0.006 * math.sin(k * 2.1)))
        g.pipe(pts, 0.0036, "rusty", sides=4, steps=1)
        for k in range(2, len(pts) - 1, 3):
            p = Vector(pts[k])
            t = (Vector(pts[k + 1]) - Vector(pts[k - 1])).normalized()
            q = t.orthogonal().normalized()
            for s in (-1, 1):
                e = (q * math.cos(k * 1.3 + s) + t.cross(q) * math.sin(k * 1.3 + s))
                g.lathe([(0.0030, -0.020), (0.0034, 0.0), (0.0004, 0.026)], "worn", tuple(p + t * 0.006 * s), e * s + t * 0.4, sides=3, caps=False)

    def stain(co, n, stuff):
        if stuff in ("bleached", "ash_dark"):
            near = min((co - f).length for f in feet)
            k = 1.0 - _smooth(0.02, 0.10, near + 0.03 * _bits(co, 14.0, 2.0))
            if k > 0.05:
                return (0.20, 0.10, 0.05), k * 0.75
            return (0.12, 0.11, 0.08), 0.30 + 0.35 * _bits(co, 4.0, 6.0)
        if stuff == "iron":
            return RUST, 0.55 + 0.5 * _bits(co, 30.0, 4.0)
        return None
    g.stain = stain
    return g


# ---- the drum ----

DRUM_R, DRUM_H = 0.318, 0.93


def _lettering(g, text, high, r, z, middle, stuff, stretch=1.0):
    """A stencilled word round a drum's side, its middle at the angle `middle`."""
    cu = bpy.data.curves.new("word", 'FONT')
    cu.body = text
    cu.size = high * 1.38
    cu.align_x, cu.align_y = 'CENTER', 'CENTER'
    cu.resolution_u = 4
    ob = bpy.data.objects.new("word", cu)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.update()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bpy.data.objects.remove(ob)
    bm = Thing._new()
    bm.from_mesh(me)
    bpy.data.meshes.remove(me)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    for _ in range(2):
        long = [e for e in bm.edges if abs(e.verts[0].co.x - e.verts[1].co.x) > 0.045]
        if long:
            bmesh.ops.subdivide_edges(bm, edges=long, cuts=1)
            bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
    for v in bm.verts:
        a = middle + v.co.x * stretch / r
        v.co = Vector((r * math.cos(a), r * math.sin(a), z + v.co.y))
    me = bpy.data.meshes.new("part")
    # (Facing out, whichever way the letters were wound.)
    bm.normal_update()
    for f in bm.faces:
        c = f.calc_center_median()
        if f.normal.dot(Vector((c.x, c.y, 0.0))) < 0.0:
            f.normal_flip()
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("part", me)
    me.materials.append(kit.material(stuff))
    bpy.context.scene.collection.objects.link(ob)
    g.parts.append(ob)


def _drum(name, stuff, dents, seed):
    g = Thing(name)
    r, h = DRUM_R, DRUM_H
    band = (0.395, 0.535)
    prof = [(r - 0.020, 0.016), (r - 0.004, 0.0), (r + 0.010, 0.004), (r + 0.013, 0.016), (r + 0.009, 0.030), (r, 0.038)]
    for z in (0.075, 0.110, 0.145, 0.180, 0.215):
        prof.append((r - (0.0055 if int(z * 1000) in (110, 180) else 0.0), z))
    for z in (0.300, 0.615):
        prof += [(r, z - 0.030), (r + 0.010, z - 0.016), (r + 0.0155, z - 0.005), (r + 0.0155, z + 0.005), (r + 0.010, z + 0.016), (r, z + 0.030)]
        if z < 0.5:
            prof += [(r, band[0] - 0.001), (r, band[0] + 0.001), (r, 0.465), (r, band[1] - 0.001), (r, band[1] + 0.001)]
    for z in (0.700, 0.735, 0.770, 0.805, 0.840):
        prof.append((r - (0.0055 if int(z * 1000) in (735, 805) else 0.0), z))
    prof += [(r, h - 0.038), (r + 0.009, h - 0.030), (r + 0.013, h - 0.016), (r + 0.010, h - 0.004), (r - 0.002, h), (r - 0.014, h - 0.006), (r - 0.017, h - 0.034), (r - 0.040, h - 0.037), (r - 0.080, h - 0.033)] + [((r - 0.080) * k, h - 0.033) for k in (0.86, 0.72, 0.58, 0.44, 0.30, 0.16, 0.01)]

    def wave(a, i):
        z = prof[i][1]
        if prof[i][0] < r - 0.012:
            return 1.0
        k = 1.0
        for da, dz, deep, wa, wz in dents:
            off = (a - da + math.pi) % kit.TAU - math.pi
            k -= deep * math.exp(-((off / wa) ** 2) - ((z - dz) / wz) ** 2)
        return k
    g.lathe(prof, stuff, sides=44, wave=wave, caps=True, worn=(1, 2, 3, 12, 13, 14, len(prof) - 15, len(prof) - 14, len(prof) - 13))
    # The bungs.
    top = h - 0.033
    g.lathe([(0.040, 0.0), (0.040, 0.006), (0.034, 0.009), (0.034, 0.020), (0.030, 0.023), (0.020, 0.023), (0.018, 0.014), (0.001, 0.014)], "worn", (0.205, 0.03, top), sides=20, worn=(1, 3))
    g.box((0.030, 0.007, 0.010), (0.205, 0.03, top + 0.020), "worn", rot=(0, 0, 0.6), bevel=0.001, segs=1)
    g.lathe([(0.022, 0.0), (0.022, 0.012), (0.019, 0.015), (0.001, 0.015)], "worn", (-0.215, -0.02, top), sides=14, wave=lambda a, i: 1.0 if i in (0, 3) else math.cos(math.pi / 6) / math.cos((a % (math.pi / 3)) - math.pi / 6), worn=(1,))
    return g, band


def build_drum():
    g, band = _drum("drum", "red", ((0.75, 0.74, 0.050, 0.34, 0.075), (3.6, 0.22, 0.045, 0.40, 0.060), (5.1, 0.80, 0.030, 0.22, 0.050)), 1)
    for mid in (-math.pi * 0.5, math.pi * 0.5):
        _lettering(g, "PETROL", 0.092, DRUM_R + 0.0022, 0.466, mid, "stencil")
        _lettering(g, "HIGHLY  INFLAMMABLE", 0.030, DRUM_R + 0.0022, 0.690, mid, "enamel")

    def stain(co, n, stuff):
        if stuff != "red":
            return None
        a = Vector((math.cos(math.atan2(co.y, co.x)) * 2.0, math.sin(math.atan2(co.y, co.x)) * 2.0, co.z * 1.1))
        # Rust from the foot up and down from the hoops, run in streaks by the rain.
        runs = 0.5 * noise.noise(Vector((a.x * 5.0, a.y * 5.0, co.z * 1.5))) + 0.5 * noise.noise(Vector((a.x * 11.0, a.y * 11.0, co.z * 2.5 + 4.0)))
        low = 1.0 - _smooth(0.0, 0.16, co.z)
        under = max(1.0 - _smooth(0.0, 0.15, abs(co.z - 0.24)) if co.z < 0.30 else 0.0, 1.0 - _smooth(0.0, 0.14, 0.60 - co.z) if co.z < 0.60 else 0.0)
        k = _smooth(0.30, 0.62, 0.62 * low + 0.34 * under + 0.62 * runs + 0.30 * _bits(co, 9.0, 7.0))
        lid = n.z > 0.7 and co.z > 0.5
        if lid:
            k = _smooth(0.05, 0.45, _bits(co, 7.0, 3.0) + 0.28 * _smooth(0.18, 0.30, math.hypot(co.x, co.y)))
        if k > 0.03:
            return (RUST if _bits(co, 17.0, 2.0) < 0.12 else RUST_PALE), k * 0.92
        if band[0] <= co.z <= band[1] and not lid:
            return (0.80, 0.77, 0.69), 0.94
        # Sun-faded, more on one side.
        return (0.60, 0.22, 0.16), 0.26 + 0.24 * _bits(co, 3.0, 5.0)
    g.stain = stain
    return g


def build_drum_diesel():
    """What the camp's generator drinks: a green drum that has stood out for years."""
    g, _ = _drum("drum_diesel", "green", ((1.9, 0.70, 0.055, 0.36, 0.085), (4.4, 0.30, 0.050, 0.42, 0.070), (0.2, 0.20, 0.035, 0.25, 0.055)), 5)
    for mid in (-math.pi * 0.5, math.pi * 0.5):
        _lettering(g, "DIESEL", 0.080, DRUM_R + 0.0022, 0.466, mid, "white")

    def stain(co, n, stuff):
        if stuff == "white":
            # The stencil has worn with the paint under it.
            k = _smooth(0.02, 0.30, _bits(co, 14.0, 6.0) + 0.05)
            return (0.30, 0.33, 0.26), k * 0.85
        if stuff != "green":
            return None
        th = math.atan2(co.y, co.x)
        a = Vector((math.cos(th) * 2.0, math.sin(th) * 2.0, 0.0))
        runs = 0.5 * noise.noise(Vector((a.x * 5.0 + 9.0, a.y * 5.0, co.z * 1.5))) + 0.5 * noise.noise(Vector((a.x * 11.0, a.y * 11.0 + 3.0, co.z * 2.5)))
        low = 1.0 - _smooth(0.0, 0.22, co.z)
        under = max(1.0 - _smooth(0.0, 0.17, abs(co.z - 0.24)) if co.z < 0.30 else 0.0, 1.0 - _smooth(0.0, 0.16, 0.60 - co.z) if co.z < 0.60 else 0.0)
        k = _smooth(0.22, 0.58, 0.70 * low + 0.36 * under + 0.66 * runs + 0.34 * _bits(co, 9.0, 11.0))
        if n.z > 0.7 and co.z > 0.5:
            k = _smooth(-0.05, 0.35, _bits(co, 7.0, 8.0) + 0.30 * _smooth(0.16, 0.30, math.hypot(co.x, co.y)))
        if k > 0.03:
            return (RUST if _bits(co, 17.0, 2.0) < 0.12 else RUST_PALE), k * 0.92
        # Chalked by the salt and the sun.
        return (0.42, 0.47, 0.37), 0.22 + 0.26 * _bits(co, 3.0, 5.0)
    g.stain = stain
    return g


def build_drum_wreck():
    g, _ = _drum("drum_wreck", "rusty", ((0.5, 0.45, 0.17, 0.55, 0.16), (3.3, 0.70, 0.12, 0.50, 0.12), (4.6, 0.20, 0.10, 0.40, 0.10), (2.0, 0.12, 0.06, 0.35, 0.08)), 2)
    # Barnacles have had it a while: a crust of them along the side that was under.
    rnd = random.Random(6)
    for k in range(72):
        a = rnd.gauss((3.9, 4.7)[k % 2], 0.17)
        z = rnd.gauss((0.24, 0.66)[k % 2], 0.09)
        d = Vector((math.cos(a), math.sin(a), 0.0))
        s = rnd.uniform(0.004, 0.0105)
        g.lathe([(s, -0.006), (s * 0.80, s * 0.55), (s * 0.34, s * 1.05)], "white", tuple(d * (DRUM_R * 0.975) + Vector((0, 0, z))), d, sides=5)

    def stain(co, n, stuff):
        if stuff == "white":
            return (0.44, 0.40, 0.33), 0.75
        if stuff != "rusty":
            return None
        # A little of its blue left, in flakes.
        k = _smooth(0.10, 0.20, _bits(co, 5.0, 4.0) - 0.16 * (co.y < 0.0) + 0.05)
        if k > 0.02:
            return (0.20, 0.33, 0.38), k * 0.88
        b = _bits(co, 13.0, 9.0)
        return (RUST_PALE if b > 0.05 else (0.24, 0.12, 0.07)), 0.55
    g.stain = stain
    # It lies on its side, half in the shingle.
    for o in g.parts:
        o.data.transform(Matrix.Translation(Vector((0.0, 0.0, DRUM_R * 0.80))) @ Matrix.Rotation(0.05, 4, 'Y') @ Matrix.Rotation(math.pi * 0.5, 4, 'Y') @ Matrix.Translation(Vector((0, 0, -DRUM_H * 0.5))))
    return g


# ---- the lamp ----

def build_lamp():
    g = Thing("lamp")
    rnd = random.Random(12)
    # The foot: two sleepers crossed, a strut from the end of each.
    g.box((1.06, 0.115, 0.095), (0, 0, 0.048), "ash_dark", rot=(0, 0, 0.785), bevel=0.008, segs=1)
    g.box((1.06, 0.115, 0.095), (0, 0, 0.140), "ash_dark", rot=(0, 0, -0.785), bevel=0.008, segs=1)
    for k in range(4):
        a = math.pi * 0.25 + math.pi * 0.5 * k
        d = Vector((math.cos(a), math.sin(a), 0.0))
        zf = 0.095 if k % 2 == 0 else 0.187
        g.pipe([tuple(d * 0.46 + Vector((0, 0, zf))), tuple(d * 0.037 + Vector((0, 0, 0.84)))], 0.0, "iron", sides=8, steps=1, flat=(0.036, 0.009, tuple(d.cross(Vector((0, 0, 1))))))
        _nail(g, tuple(d * 0.445 + Vector((0, 0, zf + 0.010))), (0, 0, 1), "worn", 0.014)
    # The post, in two lengths of scaffold tube, and the neck that brings the lamp back
    # over the middle.
    g.tube((0, 0, 0.18), (0, 0, 1.62), 0.0300, "worn", sides=16)
    g.lathe([(0.036, 0.0), (0.043, 0.006), (0.043, 0.094), (0.036, 0.100)], "iron", (0, 0, 1.50), sides=16, worn=(0, 2))
    for z in (1.525, 1.575):
        g.tube((0.030, -0.036, z), (0.030, 0.050, z), 0.0075, "steel", sides=6)
    g.lathe([(0.040, 0.0), (0.048, 0.006), (0.048, 0.050), (0.040, 0.056)], "iron", (0, 0, 0.80), sides=16, worn=(0, 2))
    neck = [(0, 0, 1.58), (0, 0, 2.30), (0, 0.012, 2.72), (0, 0.11, 3.06), (0, 0.165, 3.26), (0, 0.10, 3.40), (0, 0.0, 3.36), (0, 0.0, 3.26)]
    g.pipe(neck, 0.0240, "worn", sides=12, steps=5)
    # The shade: green enamel over white, chipped at its rim, and the lamp house on top.
    z0 = 2.86
    g.lathe([(0.045, 0.40), (0.062, 0.385), (0.066, 0.29), (0.082, 0.27), (0.088, 0.235), (0.150, 0.175), (0.255, 0.055), (0.316, 0.004), (0.322, 0.0)], "green", (0, 0, z0), sides=36, worn=(1, 3, 7), caps=False)
    g.lathe([(0.322, 0.0), (0.312, 0.002), (0.250, 0.046), (0.146, 0.165), (0.084, 0.222), (0.002, 0.226)], "enamel", (0, 0, z0), sides=36, worn=(0,), caps=False)
    for k in range(6):
        a = kit.TAU * k / 6
        g.lathe([(0.0062, 0.0), (0.0062, 0.030)], "black", (0.0655 * math.cos(a), 0.0655 * math.sin(a), z0 + 0.32), (0, 0, 1), sides=6)
    # The cage.
    for k in range(8):
        a = kit.TAU * k / 8
        c, s = math.cos(a), math.sin(a)
        g.pipe([(0.296 * c, 0.296 * s, z0 + 0.012), (0.235 * c, 0.235 * s, z0 - 0.060), (0.120 * c, 0.120 * s, z0 - 0.105), (0.020 * c, 0.020 * s, z0 - 0.116)], 0.0040, "worn", sides=5, steps=3)
    g.hoop((0, 0, z0 - 0.060), 0.235, 0.0040, "worn", axis=(0, 0, 1), segs=28, sides=5)
    g.hoop((0, 0, z0 - 0.105), 0.120, 0.0040, "worn", axis=(0, 0, 1), segs=20, sides=5)
    # The cable, down from the lamp round the post to a battery on the sleepers.
    pts = [(0.03, 0.02, z0 + 0.375), (0.075, 0.13, 3.18), (0.045, 0.075, 2.80)]
    for k in range(15):
        t = k / 14
        a = 0.8 + t * 15.0
        pts.append((0.042 * math.cos(a), 0.042 * math.sin(a) + 0.006, 2.62 - 1.95 * t))
    pts += [(0.10, -0.06, 0.50), (0.20, -0.22, 0.42), (0.25, -0.30, 0.405)]
    g.pipe(pts, 0.0088, "rubber", sides=6, steps=3)
    first = len(g.parts)
    g.box((0.345, 0.180, 0.205), (0, 0, 0.1025), "rubber", bevel=0.010, segs=2)
    g.box((0.355, 0.190, 0.028), (0, 0, 0.206), "black", bevel=0.006, segs=1)
    for k in range(6):
        g.lathe([(0.015, 0.0), (0.015, 0.010), (0.011, 0.013)], "black", (-0.135 + 0.054 * k, 0.045, 0.219), sides=8)
    for sx, st in ((-1, "red"), (1, "rubber")):
        g.lathe([(0.012, 0.0), (0.010, 0.028)], "brass", (sx * 0.130, -0.045, 0.219), sides=10)
        g.box((0.040, 0.030, 0.024), (sx * 0.130, -0.045, 0.238), "brass", rot=(0, 0, 0.3 * sx), bevel=0.003, segs=1)
        g.pipe([(sx * 0.130, -0.055, 0.242), (sx * 0.10, -0.115, 0.262), (sx * 0.05, -0.120, 0.215), (sx * 0.01, -0.105, 0.150)], 0.0066, st, sides=6, steps=3)
    g.pipe([(-0.180, 0.0, 0.05), (-0.180, 0.0, 0.226), (0.180, 0.0, 0.226), (0.180, 0.0, 0.05)], 0.0, "webbing", sides=6, steps=1, flat=(0.032, 0.005, (0, 1, 0)))
    _move(g, first, (0.235, -0.255, 0.188), (0.0, 0.0, -0.785 + math.pi * 0.5))
    # Two sacks of sand on the far feet.
    _sack(g, (-0.33, 0.33, 0.265), 0.72, (0.54, 0.32, 0.19), 3)
    _sack(g, (-0.32, -0.30, 0.170), -0.70, (0.54, 0.32, 0.19), 5)
    g.mark("Glow", (0, 0, z0 + 0.060))

    def stain(co, n, stuff):
        if stuff == "hessian":
            return (0.20, 0.17, 0.11), 0.30 + 0.3 * _bits(co, 7.0, 1.0)
        if stuff == "ash_dark":
            return (0.12, 0.11, 0.08), 0.42 + 0.4 * _bits(co, 5.0, 6.0)
        if stuff in ("worn", "iron"):
            return RUST, max(0.0, 0.30 + 0.8 * _bits(co, 8.0, 4.0))
        if stuff in ("green", "enamel"):
            return RUST, 0.8 * _smooth(0.24, 0.34, _bits(co, 13.0, 2.0) + 0.10 * (math.hypot(co.x, co.y) > 0.30))
        return None
    g.stain = stain
    return g


def build_plank():
    """Broken across: long splinters at one end."""
    g = Thing("plank")
    rnd = random.Random(2)
    n = 9
    wide, thick, ln = 0.135, 0.026, 0.62
    bm = Thing._new()
    rows = []
    for j in range(n + 1):
        x = -wide * 0.5 + wide * j / n
        tear = 0.05 + 0.20 * abs(noise.noise(Vector((j * 0.83, 2.7, 0.0)))) * (1.0 if j % 2 else 0.35)
        rows.append([bm.verts.new((x, y, z)) for y, z in ((-ln * 0.5, -thick * 0.5), (-ln * 0.5, thick * 0.5), (ln * 0.24, thick * 0.5), (ln * 0.24 + tear, thick * 0.12), (ln * 0.24, -thick * 0.5))])
    for a, b in zip(rows, rows[1:]):
        for k in range(5):
            m = (k + 1) % 5
            bm.faces.new((a[k], a[m], b[m], b[k]))
    for r in (rows[0], rows[-1]):
        bm.faces.new(r)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    Thing._layout(bm)
    g._part(bm, "bleached")
    for x in (-0.035, 0.038):
        g.tube((x, -0.24 + x, -0.052), (x * 1.1, -0.24 + x, 0.018), 0.0040, "rusty", sides=5)

    def stain(co, nn, stuff):
        if stuff == "bleached" and co.y > ln * 0.23:
            return (0.70, 0.56, 0.38), 0.8
        return (0.14, 0.12, 0.09), 0.30 + 0.5 * _bits(co, 9.0, 2.0)
    g.stain = stain
    return g


BUILDERS = {
    "barricade_a": build_barricade_a, "barricade_b": build_barricade_b, "barricade_c": build_barricade_c, "spikes": build_spikes,
    "drum": build_drum, "drum_diesel": build_drum_diesel, "drum_wreck": build_drum_wreck, "lamp": build_lamp, "plank": build_plank,
}
# There may be a dozen of these in the street at once: a few materials between them.
MERGE = {
    "ash": "bleached", "ash_dark": "bleached",
    "whinstone": "rope", "tarred": "rope", "cork": "rope", "webbing": "rope", "white": "rope", "stencil": "rope", "rubber": "rope", "black": "rope",
    "steel": "iron", "worn": "iron", "brass": "iron",
    "green": "enamel",
}
VIEW = {"barricade": (3.7, 0.75), "spikes": (2.7, 0.15), "drum": (1.35, 0.46), "drum_diesel": (1.35, 0.46), "drum_wreck": (1.35, 0.25), "lamp": (3.9, 1.7), "plank": (0.9, 0.0)}


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    built = {}
    for name in BUILDERS:
        if ONLY and name not in ONLY:
            continue
        random.seed(7)
        g = BUILDERS[name]()
        g.merge = MERGE
        ob, empties = g.finish()
        kit.export(OUT, name, ob, empties)
        built[name] = ob
    if PREVIEW:
        os.makedirs(PREVIEW, exist_ok=True)
        wall = [built[n] for n in built if n.startswith("barricade")]
        for name, (across, z) in VIEW.items():
            show = wall if name == "barricade" else [built[name]] if name in built else []
            if show:
                kit.picture(os.path.join(PREVIEW, name + ".png"), show, size=(1100, 900), across=across, middle=(0, 0, z), eye=(2.4, -4.0, 2.6), samples=24)


main()
