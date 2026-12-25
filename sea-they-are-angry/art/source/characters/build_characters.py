"""Builds the game's characters in Blender: rigged, textured GLBs in art/characters/.

    blender -b -P art/source/characters/build_characters.py -- <out_dir> [name ...] [--look <prefix>]

This runs the builders and holds what they share: the joints and bones every humanoid has,
and the tools that cut, weight and hang the finished skins. The characters themselves:

  build_keepers.py     the four keepers, and each of them in the gansey
  build_townsfolk.py   the seven of Kirkhaven, and Dod Wiseman
  build_creatures.py   the Drowned (three), the Bloated, the Smotherer, the crab, the squid
                       and the eel's head
  animate.py           every clip: walks, runs, tool work, get-ups, the creatures' gaits

(The Kraken has a script of its own, build_kraken.py.) Each is exported as a GLB with its
skeleton and its clips; the game plays the clips, layers a little code on top, and swaps
the bones to physics for ragdolls. --look renders the pieces before any baking: quick.

Blender coordinates: Z up, the character faces -Y, its left is +X (bone names .L).
"""

import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_keepers  # noqa: E402
import build_townsfolk  # noqa: E402

ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ARGV = [a for a in ARGV if not a.startswith("--")]
OUT = ARGV[0] if ARGV else os.path.join(os.path.dirname(__file__), "..", "..", "characters")
ONLY = ARGV[1:]


# ---------------------------------------------------------------- scene helpers

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def link(ob):
    bpy.context.scene.collection.objects.link(ob)
    return ob


def activate(ob, others=()):
    bpy.ops.object.select_all(action='DESELECT')
    for o in others:
        o.select_set(True)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob


# ---------------------------------------------------------------- the humanoid rig

def humanoid_joints(p):
    """Where a humanoid's joints are, from a dict of proportions: {name: point}. The skin is
    modelled round them and the bones placed at them, so the skeleton always fits."""
    H = p.get("height", 1.0)
    W = p.get("width", 1.0)
    hips_z = 0.84 * H * p.get("legs", 1.0)
    chest_up = H * p.get("torso", 1.0)
    P = {}
    P["hips"] = Vector((0, 0.0, hips_z))
    P["spine"] = Vector((0, 0.005, hips_z + 0.17 * chest_up))
    P["chest"] = Vector((0, 0.0, hips_z + 0.35 * chest_up))
    P["upper"] = Vector((0, 0.01, hips_z + 0.47 * chest_up))
    P["neck"] = Vector((0, 0.005 + p.get("hunch", 0.0), hips_z + 0.55 * chest_up))
    hb = P["neck"] + Vector((0, -0.012 - p.get("hunch", 0.0) * 0.5, 0.07))
    P["head_low"] = hb
    hs = p.get("head", 1.0)
    P["head_mid"] = hb + Vector((0, 0.008, 0.09 * hs))
    P["head_top"] = hb + Vector((0, 0.012, 0.19 * hs))
    sh = 0.19 * W
    arm = p.get("arms", 1.0)
    for s, side in ((1, "L"), (-1, "R")):
        P["shoulder." + side] = Vector((s * sh, 0.01, P["upper"].z))
        # Arms hang a little out from the body: the rest pose the game animates from.
        P["elbow." + side] = Vector((s * (sh + 0.07 * arm), 0.025, P["upper"].z - 0.27 * arm))
        P["wrist." + side] = Vector((s * (sh + 0.11 * arm), -0.01, P["upper"].z - 0.5 * arm))
        P["hand." + side] = Vector((s * (sh + 0.12 * arm), -0.02, P["upper"].z - 0.585 * arm))
        P["fingers." + side] = Vector((s * (sh + 0.125 * arm), -0.025, P["upper"].z - 0.645 * arm * p.get("fingers", 1.0)))
        P["thumb." + side] = Vector((s * (sh + 0.095 * arm), -0.06, P["upper"].z - 0.545 * arm))
        lx = 0.095 * W * p.get("stance", 1.0)
        P["hip." + side] = Vector((s * lx, 0.0, hips_z - 0.04))
        P["knee." + side] = Vector((s * (lx + 0.01), -0.015, hips_z * 0.53))
        P["ankle." + side] = Vector((s * (lx + 0.01), 0.025, 0.1))
        P["toe." + side] = Vector((s * (lx + 0.015), -0.12 * p.get("feet", 1.0), 0.045))
    return P


# The dead's proportions (a man of the usual build is all ones).
DROWNED_P = {"height": 1.0, "width": 0.98, "head": 1.0, "arms": 1.08, "hunch": 0.03, "feet": 1.05}
BLOATED_P = {"height": 1.06, "legs": 0.82, "width": 1.35, "head": 0.95, "arms": 1.18, "hunch": 0.07, "stance": 1.3}
SMOTHERER_P = {"height": 1.1, "legs": 1.05, "width": 0.92, "head": 1.0, "arms": 1.4, "fingers": 1.25, "hunch": 0.06}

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
        # The fingers in one piece and the thumb, so a hand can close round a grip.
        ("fingers." + _s, "hand." + _s, "fingers." + _s, "hand." + _s),
        ("thumb." + _s, "wrist." + _s, "thumb." + _s, "hand." + _s),
        ("thigh." + _s, "hip." + _s, "knee." + _s, "hips"),
        ("shin." + _s, "knee." + _s, "ankle." + _s, "thigh." + _s),
        ("foot." + _s, "ankle." + _s, "toe." + _s, "shin." + _s),
    ]


def make_armature(name, P, bones):
    arm = bpy.data.armatures.new(name + "_rig")
    rig = link(bpy.data.objects.new(name + "_rig", arm))
    activate(rig)
    bpy.ops.object.mode_set(mode='EDIT')
    eb = arm.edit_bones
    for bname, h, t, parent in bones:
        b = eb.new(bname)
        b.head = P[h] if isinstance(h, str) else Vector(h)
        b.tail = P[t] if isinstance(t, str) else Vector(t)
        b.roll = 0.0
        if parent:
            b.parent = eb[parent]
            b.use_connect = False
    bpy.ops.object.mode_set(mode='OBJECT')
    return rig


def bind_auto(body, rig):
    activate(rig, [body])
    bpy.ops.object.parent_set(type='ARMATURE_AUTO')


def seg_dist(c, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (c - a).dot(ab) / max(ab.length_squared, 1e-9)))
    return (c - (a + ab * t)).length, t


def head_frame(P, hs):
    """Centre and half-sizes of the sculpted head on top of the neck."""
    C = P["head_low"] + Vector((0, 0.006, 0.075 * hs))
    return C, (0.083 * hs, 0.1 * hs, 0.118 * hs)


# ---------------------------------------------------------------- finished skins


def lp_cut(ob, cuts):
    """Loops of edges through joints so they bend cleanly: cuts are (point, normal,
    radius); only the mesh within radius of the point is cut."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    for point, normal, radius in cuts:
        point, normal = Vector(point), Vector(normal).normalized()
        faces = [f for f in bm.faces if (f.calc_center_median() - point).length < radius]
        geom = set(faces)
        for f in faces:
            geom.update(f.edges)
            geom.update(f.verts)
        if geom:
            bmesh.ops.bisect_plane(bm, geom=list(geom), dist=0.002, plane_co=point, plane_no=normal)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
    bm.to_mesh(ob.data)
    bm.free()
    return ob


def lp_bind(ob, rig, bones, power=6.0):
    """Weights without the automatic solver, for low-poly parts made to fit their bones:
    each vertex follows the nearest of `bones`, shared smoothly where two meet."""
    segs = [(b, rig.data.bones[b].head_local.copy(), rig.data.bones[b].tail_local.copy()) for b in bones]
    groups = {b: (ob.vertex_groups.get(b) or ob.vertex_groups.new(name=b)) for b in bones}
    for v in ob.data.vertices:
        ws = []
        for b, h, t in segs:
            d, _ = seg_dist(v.co, h, t)
            ws.append((1.0 / (d + 0.01) ** power, b))
        ws.sort(reverse=True)
        ws = ws[:3]
        tot = sum(w for w, _ in ws)
        for w, b in ws:
            if w / tot > 0.02:
                groups[b].add([v.index], w / tot, 'REPLACE')
    return ob


def lp_sway(bones, name, parent, pts):
    """Add a chain of sway bones through pts to a bone list, and return their names. The
    game swings every bone called sway.* as a damped pendulum (cloth, wrack, hair): each
    lies along the thing it carries, head where it hangs from, tail at the free end, and
    no clip ever keys it. One bone is sway.<name>; a chain is sway.<name>.1, .2, .3."""
    names = []
    for k in range(len(pts) - 1):
        n = "sway.%s" % name if len(pts) == 2 else "sway.%s.%d" % (name, k + 1)
        bones.append((n, Vector(pts[k]), Vector(pts[k + 1]), names[-1] if names else parent))
        names.append(n)
    return names


def lp_hang(ob, rig, body_bones, chain, lead=0.35, power=3.0):
    """Weight a hanging part: where it is fixed it follows the nearest of body_bones;
    from there the sway chain takes it over smoothly (wholly by `lead` of the way down
    the first sway bone), each sway bone handing on to the next."""
    segs = [(rig.data.bones[b].head_local.copy(), rig.data.bones[b].tail_local.copy()) for b in chain]
    body = [(b, rig.data.bones[b].head_local.copy(), rig.data.bones[b].tail_local.copy()) for b in body_bones]
    groups = {b: (ob.vertex_groups.get(b) or ob.vertex_groups.new(name=b)) for b in list(body_bones) + list(chain)}
    for v in ob.data.vertices:
        # How far down the chain this vertex is, in bones.
        best = None
        for k, (h, t) in enumerate(segs):
            ab = t - h
            u = (v.co - h).dot(ab) / max(ab.length_squared, 1e-9)
            if k > 0:
                u = max(0.0, u)
            if k < len(segs) - 1:
                u = min(1.0, u)
            d = (v.co - (h + ab * max(0.0, min(1.0, u)))).length
            if best is None or d < best[0]:
                best = (d, k + u)
        t = best[1]
        s = ease_f(t / lead)
        w = {}
        if s < 1.0:
            ws = sorted(((1.0 / (seg_dist(v.co, h, tl)[0] + 0.01) ** power, b) for b, h, tl in body), reverse=True)[:2]
            tot = sum(x for x, _ in ws)
            for x, b in ws:
                w[b] = (1.0 - s) * x / tot
        if s > 0.0:
            sw = [max(0.0, 1.0 - abs(t - (k + 0.5))) if 0.5 <= t <= len(chain) - 0.5 else (1.0 if (k == 0 and t < 0.5) or (k == len(chain) - 1 and t > len(chain) - 0.5) else 0.0)
                  for k in range(len(chain))]
            tot = sum(sw) or 1.0
            for k, x in enumerate(sw):
                if x > 0:
                    w[chain[k]] = s * x / tot
        for b, x in w.items():
            if x > 0.01:
                groups[b].add([v.index], x, 'REPLACE')
    return ob


def ease_f(t):
    t = min(1.0, max(0.0, t))
    return t * t * (3.0 - 2.0 * t)


def lp_ring_line(at, centre, ang, half, steps=2, lift=0.007, rmax=None):
    """A line of points on the clay's surface round a body: at the height of `centre`,
    from ang - half to ang + half round it (0 is the front), lifted just clear. Surfaces
    further than rmax from the centre (an arm hanging beside the hips) are passed through."""
    centre = Vector(centre)
    pts = []
    for j in range(steps + 1):
        a_ = ang - half + 2 * half * j / max(steps, 1)
        o = Vector((math.sin(a_), -math.cos(a_), 0))
        p, n = at(centre + o * 1.5, centre)
        for _ in range(6):
            if rmax is None or (p - centre).length <= rmax:
                break
            p, n = at(p - o * 0.004, centre)
        pts.append(p + o * lift)
    return pts


def lp_joint_cuts(P):
    """Where a humanoid's skin needs edge loops to bend."""
    cuts = []
    for s in ("L", "R"):
        for a, j, b, r in (("shoulder", "elbow", "wrist", 0.09), ("hip", "knee", "ankle", 0.12)):
            d1, d2 = (P[j + "." + s] - P[a + "." + s]).normalized(), (P[b + "." + s] - P[j + "." + s]).normalized()
            n = (d1 + d2).normalized()
            for off in (-0.028, 0.028):
                cuts.append((P[j + "." + s] + n * off, n, r))
        cuts.append((P["ankle." + s] + Vector((0, 0, 0.03)), (0, 0, 1), 0.1))
        cuts.append((P["wrist." + s] + Vector((0, 0, 0.02)), P["wrist." + s] - P["elbow." + s], 0.07))
    return cuts


def lp_surface(parts):
    """A function that finds the clay's surface: at(origin, toward) -> (point, normal)
    where a ray from origin toward the point `toward` first meets any of the parts."""
    from mathutils.bvhtree import BVHTree
    dg = bpy.context.evaluated_depsgraph_get()
    trees = [BVHTree.FromObject(o, dg) for o in parts]

    def at(origin, toward):
        origin, toward = Vector(origin), Vector(toward)
        d = (toward - origin).normalized()
        best = None
        for t in trees:
            hit, n, _, dist = t.ray_cast(origin, d)
            if hit is not None and (best is None or dist < best[2]):
                best = (hit, n, dist)
        if best is None:
            return toward, -d
        return best[0], best[1]
    return at


# ---------------------------------------------------------------- export

# Points the game needs, by name, for the character being exported.
MARKERS = {}


def export_static(name, ob, pictures='AUTO'):
    """A GLB of something with no bones."""
    os.makedirs(OUT, exist_ok=True)
    if MARKERS:
        with open(os.path.join(OUT, name + ".json"), "w") as f:
            json.dump(MARKERS, f, indent=1)
        MARKERS.clear()
    activate(ob)
    path = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_apply=True,
                              export_animations=False, export_yup=True, export_image_format=pictures, export_jpeg_quality=92)
    print("EXPORTED", path, len(ob.data.polygons), "faces")


BUILDERS = {}
BUILDERS.update(build_keepers.BUILDERS)
BUILDERS.update(build_townsfolk.BUILDERS)

if __name__ == "__main__":
    # (Here and not at the top: it takes its tools from this file.)
    import build_creatures  # noqa: E402
    BUILDERS.update(build_creatures.BUILDERS)
    for n, fn in BUILDERS.items():
        if ONLY and n not in ONLY:
            continue
        reset()
        fn()
