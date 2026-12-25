"""Fits the straps of what's worn on the back to each keeper's own clothes, in Blender.

    blender -b -P art/source/props/build_straps.py -- <out_dir> <model.glb> [...] [--preview <png_dir>]

For each character model (art/characters/<name>.glb) it writes <name>_pack.glb (the two
shoulder straps of the flamer's bottle) and <name>_quiver.glb (the quiver's one). The path
of a strap is laid roughly round the body and then drawn in until it lies on the cloth, so
it neither sinks into a thick coat nor hangs off a thin jersey. The mark "Back" in each is
where the bottle's frame (or the quiver) rests on that back.

The origin is a point on the keeper's middle line, ORIGIN up from the ground; the game
hangs them there from the chest (scenes/util/gas_pack.gd). The kit is kit.py; Blender
axes: Z up, the keeper faces -Y, their left is +X.
"""

import math
import os
import random
import sys

import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit  # noqa: E402
from kit import Thing  # noqa: E402

ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
PREVIEW = None
if "--preview" in ARGV:
    i = ARGV.index("--preview")
    PREVIEW = ARGV[i + 1]
    del ARGV[i:i + 2]
OUT, MODELS = ARGV[0], ARGV[1:]
ORIGIN = 1.20
#: Bones whose cloth a strap lies on (not the sleeves, nor a plait or a hood).
TRUNK = ("hips", "spine", "chest", "neck", "sway.coat", "sway.skirt")


def trunk(path):
    """The character's body and clothes without arms, legs or head, as a BVH."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    verts, polys = [], []
    for ob in new:
        if ob.type != 'MESH' or not ob.vertex_groups:
            continue
        names = {g.index: g.name for g in ob.vertex_groups}
        base = len(verts)
        mine = []
        for v in ob.data.vertices:
            verts.append(ob.matrix_world @ v.co)
            best = max(v.groups, key=lambda g: g.weight, default=None)
            n = names.get(best.group, "") if best else ""
            # (The shoulder's cloth hangs on the upper arm, but the strap lies on that too.)
            arm = sum(g.weight for g in v.groups if names.get(g.group, "").startswith(("upper_arm", "forearm", "hand", "fingers", "thumb")))
            mine.append(n.startswith(TRUNK) or (n.startswith("upper_arm") and arm < 0.75))
        for p in ob.data.polygons:
            if all(mine[i] for i in p.vertices):
                polys.append(tuple(base + i for i in p.vertices))
    tall = max(v.z for v in verts)
    return BVHTree.FromPolygons(verts, polys), new, tall


FRONT, BACK, UP = Vector((0, -1, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))


def cast(tree, at, way):
    """The outermost point of the clothes seen from `way` (a direction, out of the body)
    over the point `at`. None if there's nothing there."""
    way = Vector(way).normalized()
    hit = tree.ray_cast(Vector(at) + way * 0.7, -way)
    return hit[0]


def lie(tree, rough, off, step=0.012, ends=3, rounds=40):
    """Lay a strap: `rough` is a list of (a point near its path, which way is out of the
    body there). It's drawn in on the cloth, smoothed and pushed out to `off` of it over
    and over, its ends (which are off the body, on the frame) left where they are. Gives
    the points and which way is out at each."""
    pts, ways = [], []
    for i, (p, w) in enumerate(rough):
        p, w = Vector(p), Vector(w).normalized()
        if 1 < i < len(rough) - 2:
            hit = cast(tree, p, w)
            if hit is not None:
                p = hit + w * off
        pts.append(p)
        ways.append(w)
    fine = kit.catmull([tuple(p) for p in pts], 14)
    wide = kit.catmull([tuple(w) for w in ways], 14)
    line, out = [Vector(fine[0])], [Vector(wide[0]).normalized()]
    for p, w in zip(fine[1:], wide[1:]):
        if (Vector(p) - line[-1]).length >= step:
            line.append(Vector(p))
            out.append(Vector(w).normalized())
    n = len(line)
    for _ in range(rounds):
        soft = [p.copy() for p in line]
        for i in range(ends, n - ends):
            soft[i] = line[i] * 0.5 + (line[i - 1] + line[i + 1]) * 0.25
        line = soft
        for i in range(ends, n - ends):
            hit = cast(tree, line[i], out[i])
            if hit is None:
                continue
            gap = (line[i] - hit).dot(out[i]) - off
            # Out of the cloth at once; in to it, gently (a strap spans a hollow).
            line[i] = line[i] - out[i] * (gap if gap < 0.0 else gap * 0.25)
    return line, out


def ribbon(g, line, out, width, thick, stuff):
    """A strap along the line, lying flat to `out`."""
    n = len(line)
    rows = []
    for i, p in enumerate(line):
        t = (line[min(i + 1, n - 1)] - line[max(i - 1, 0)]).normalized()
        o = (out[i] - t * out[i].dot(t)).normalized()
        side = t.cross(o)
        row = []
        for a, b in ((-1, -0.7), (-0.94, -1), (0.94, -1), (1, -0.7), (1, 0.7), (0.94, 1), (-0.94, 1), (-1, 0.7)):
            row.append(tuple(p + side * a * width * 0.5 + o * b * thick * 0.5))
        rows.append(row)
    g.rings(rows, stuff)


def buckle(g, line, out, at, width):
    i = min(range(1, len(line) - 1), key=lambda k: (line[k] - at).length)
    t = (line[i + 1] - line[i - 1]).normalized()
    o = (out[i] - t * out[i].dot(t)).normalized()
    side = t.cross(o)
    c = line[i] + o * 0.004
    hw, hl = width * 0.5 + 0.004, 0.014
    ring = [tuple(c + side * a * hw + t * b * hl) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    g.pipe(ring, 0.0026, "brass", sides=6, steps=1, closed=True)
    g.pipe([tuple(c - t * hl), tuple(c + t * hl)], 0.0020, "brass", sides=6, steps=1)


def rest_on(tree, k, xs, zs):
    """How far behind the middle line the back is, over these spots."""
    return max((cast(tree, (x, 0, z * k), BACK) or Vector((0, 0.1, 0))).y for x in xs for z in zs)


def pack(tree, k):
    """The bottle's frame against the back, and a strap over each shoulder. `k` is how tall
    this one is against Callum."""
    g = Thing("pack")
    back = rest_on(tree, k, (-0.06, 0.0, 0.06), (1.32, 1.24, 1.10, 1.00)) + 0.004
    g.mark("Back", (0, back, 0))
    for sx in (-1, 1):
        side = Vector((sx, 0, 0))
        rough = [((sx * 0.060, back + 0.024, 1.352), BACK), ((sx * 0.066, back + 0.010, 1.376), BACK + UP)]
        for x, y, z, way in ((0.082, 0.085, 1.38, UP + BACK), (0.092, 0.030, 1.38, UP + BACK * 0.3), (0.098, -0.030, 1.38, UP + FRONT * 0.5), (0.102, -0.10, 1.355, FRONT + UP),
                             (0.106, 0, 1.31, FRONT + UP * 0.2), (0.112, 0, 1.25, FRONT), (0.120, 0, 1.18, FRONT), (0.134, 0, 1.125, FRONT + side * 0.4),
                             (0.150, -0.070, 1.085, FRONT + side), (0.150, -0.010, 1.062, side), (0.150, 0.050, 1.045, side + BACK * 0.6)):
            rough.append(((sx * x * k, y, z * k), way))
        rough += [((sx * 0.112, back + 0.006, 1.030), BACK + side * 0.3), ((sx * 0.086, back + 0.020, 1.022), BACK)]
        line, out = lie(tree, rough, 0.0062)
        ribbon(g, line, out, 0.034, 0.0050, "webbing")
        buckle(g, line, out, Vector((sx * 0.114 * k, -0.2, 1.24 * k)), 0.034)
    return g


def quiver(tree, k):
    """One strap: over the right shoulder (-X), across the chest, round under the left arm."""
    g = Thing("quiver")
    back = rest_on(tree, k, (-0.05, 0.05), (1.32, 1.20, 1.06)) + 0.012
    g.mark("Back", (0, back, 0))
    left = Vector((1, 0, 0))
    rough = [((-0.084, back + 0.030, 1.322), BACK), ((-0.088, back + 0.014, 1.370), BACK + UP)]
    for x, y, z, way in ((-0.092, 0.080, 1.38, UP + BACK), (-0.098, 0.030, 1.38, UP + BACK * 0.3), (-0.098, -0.030, 1.38, UP + FRONT * 0.5), (-0.092, -0.10, 1.35, FRONT + UP),
                         (-0.074, 0, 1.30, FRONT + UP * 0.2), (-0.040, 0, 1.24, FRONT), (0.000, 0, 1.18, FRONT), (0.045, 0, 1.12, FRONT), (0.095, 0, 1.055, FRONT + left * 0.3),
                         (0.140, -0.060, 1.005, FRONT + left), (0.150, 0.0, 0.982, left), (0.146, 0.060, 0.970, left + BACK * 0.6)):
        rough.append(((x * k, y, z * k), way))
    rough += [((0.120, back + 0.012, 0.972), BACK + left * 0.3), ((0.094, back + 0.036, 0.984), BACK)]
    line, out = lie(tree, rough, 0.0062)
    ribbon(g, line, out, 0.030, 0.0050, "leather")
    buckle(g, line, out, Vector((-0.02 * k, -0.2, 1.21 * k)), 0.030)
    return g


def main():
    built = []
    for path in MODELS:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        random.seed(3)
        name = os.path.splitext(os.path.basename(path))[0]
        tree, body, tall = trunk(path)
        k = tall / 1.79
        for kind, fn in (("pack", pack), ("quiver", quiver)):
            g = fn(tree, k)
            for ob in g.parts:
                ob.location.z -= ORIGIN
                bpy.context.view_layer.update()
                ob.data.transform(ob.matrix_world)
                ob.location = (0, 0, 0)
            ob, empties = g.finish()
            kit.export(OUT, "%s_%s" % (name, kind), ob, empties)
            built.append(ob.name)
            if PREVIEW:
                for o in body:
                    o.location.z = -ORIGIN if o.parent is None else o.location.z
                    if o.type == 'ARMATURE':
                        o.data.pose_position = 'REST'
                os.makedirs(PREVIEW, exist_ok=True)
                show = [o for o in body if o.type == 'MESH'] + [ob]
                kit.picture(os.path.join(PREVIEW, "%s_%s_f.png" % (name, kind)), show, size=(700, 700), across=0.95, middle=(0, 0, 0.0), eye=(1.4, -2.6, 0.7), samples=10)
                kit.picture(os.path.join(PREVIEW, "%s_%s_b.png" % (name, kind)), show, size=(700, 700), across=0.95, middle=(0, 0, 0.0), eye=(-1.6, -0.4, 0.5), samples=10)


main()
