"""Builds the four keepers to the concept sheet (docs/concept/keepers_reference_sheet.png).

Run through build_characters.py, which takes the keepers from BUILDERS here:

    blender -b -P art/source/characters/build_characters.py -- art/characters callum_keeper

The look is faceted low-poly: every garment is first made as a full, smooth form (a
sweep of cross-sections along the bones, with cloth folds pushed into it), then cut down
to a few hundred flat triangles, the way a sculpt is decimated. Nothing is smooth-shaded.
The paint is flat colour per material with the light and shade painted in: each facet
gets its own tone, creases are darker and raised edges lighter, and ambient occlusion is
baked on top. Patterns (the cable knit, the check) are the only texture.

Each keeper is one mesh of separate pieces (coat, sleeves, trousers, boots, hands, head,
hair, kit) on the shared humanoid skeleton. Weights are worked out from the joints, not
by bone heat, so the pieces need not be watertight. A second UV channel carries each
triangle's part (outfits.gd PARTS), which is how the villagers' outfits know what to
repaint or take off.

Blender coordinates: Z up, the character faces -Y, its left is +X (bone names .L).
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

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import animate  # noqa: E402

ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
PREVIEW = "--preview" in ARGV
ARGV = [a for a in ARGV if not a.startswith("--")]
OUT = ARGV[0] if ARGV else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "characters")
TEX = 1024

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


def mat(name, colour, pattern=None, c2=None, pscale=60.0, rough=0.85):
    """A flat painted colour, times the 'tone' painted on each piece (paint_tone). A
    pattern mixes in a second colour: 'check' (a tartan), 'cable' (a cable knit), 'rib'
    (knitted ribs), 'plank' (wood grain along Z)."""
    key = name
    if key in MATS:
        return MATS[key]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = rough
    rgb = nt.nodes.new("ShaderNodeRGB")
    rgb.outputs[0].default_value = lin(colour)
    col = rgb.outputs[0]
    coord = nt.nodes.new("ShaderNodeTexCoord")

    def wave(direction, scale, distortion=0.0, profile='SIN'):
        w = nt.nodes.new("ShaderNodeTexWave")
        w.wave_type = 'BANDS'
        w.bands_direction = direction
        w.wave_profile = profile
        w.inputs["Scale"].default_value = scale
        w.inputs["Distortion"].default_value = distortion
        w.inputs["Detail"].default_value = 1.0
        nt.links.new(coord.outputs["Object"], w.inputs["Vector"])
        return w.outputs["Fac"]

    def step(fac, lo, hi):
        r = nt.nodes.new("ShaderNodeMapRange")
        r.inputs["From Min"].default_value = lo
        r.inputs["From Max"].default_value = hi
        nt.links.new(fac, r.inputs["Value"])
        return r.outputs["Result"]

    def mix(a, b, fac, f=None, blend='MIX'):
        n = nt.nodes.new("ShaderNodeMix")
        n.data_type = 'RGBA'
        n.blend_type = blend
        if f is not None:
            n.inputs["Factor"].default_value = f
        else:
            nt.links.new(fac, n.inputs["Factor"])
        for sock, v in (("A", a), ("B", b)):
            if isinstance(v, tuple):
                n.inputs[sock].default_value = v
            else:
                nt.links.new(v, n.inputs[sock])
        return n.outputs["Result"]

    def mul(a, b):
        n = nt.nodes.new("ShaderNodeMath")
        n.operation = 'MULTIPLY'
        nt.links.new(a, n.inputs[0])
        nt.links.new(b, n.inputs[1])
        return n.outputs[0]

    def add(a, b):
        n = nt.nodes.new("ShaderNodeMath")
        n.operation = 'MAXIMUM'
        nt.links.new(a, n.inputs[0])
        nt.links.new(b, n.inputs[1])
        return n.outputs[0]

    if pattern == 'check':
        # Broad darker bands both ways, darkest where they cross, and a thin light line.
        bx = step(wave('X', pscale), 0.55, 0.62)
        bz = step(wave('Z', pscale), 0.55, 0.62)
        col = mix(col, lin(c2), bx, blend='MIX')
        dark = tuple(v * 0.55 for v in lin(c2)[:3]) + (1.0,)
        col = mix(col, lin(c2), bz)
        col = mix(col, dark, mul(bx, bz))
        lx = step(wave('X', pscale * 0.5), 0.975, 0.99)
        lz = step(wave('Z', pscale * 0.5), 0.975, 0.99)
        light = tuple(min(1.0, v * 1.6 + 0.01) for v in lin(colour)[:3]) + (1.0,)
        col = mix(col, light, add(lx, lz))
    elif pattern == 'cable':
        # Raised cables: soft upright ribs, each crossed by slanting twists.
        ribs = step(wave('X', pscale, 0.0), 0.3, 0.7)
        twist = step(wave('DIAGONAL', pscale * 1.6, 0.0), 0.35, 0.65)
        col = mix(lin(c2), col, ribs)
        half = tuple((u + v) * 0.5 for u, v in zip(lin(c2)[:3], lin(colour)[:3])) + (1.0,)
        col = mix(col, half, mul(twist, ribs))
    elif pattern == 'rib':
        ribs = step(wave('X', pscale, 0.0), 0.3, 0.7)
        col = mix(lin(c2), col, ribs)
    elif pattern == 'plank':
        g = step(wave('X', pscale, 3.0), 0.3, 0.7)
        col = mix(lin(c2), col, g)
    # The painted light and shade.
    tone = nt.nodes.new("ShaderNodeVertexColor")
    tone.layer_name = "tone"
    col = mix(col, tone.outputs["Color"], None, f=1.0, blend='MULTIPLY')
    nt.links.new(col, bsdf.inputs["Base Color"])
    # Where the surface turns sharply (hems, seams, folds): baked apart as a mask for the
    # edge wear, 1 on the edge and fading over a centimetre or so.
    bev = nt.nodes.new("ShaderNodeBevel")
    bev.samples = 6
    bev.inputs["Radius"].default_value = 0.011
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    dot = nt.nodes.new("ShaderNodeVectorMath")
    dot.operation = 'DOT_PRODUCT'
    nt.links.new(bev.outputs["Normal"], dot.inputs[0])
    nt.links.new(geo.outputs["Normal"], dot.inputs[1])
    edge = nt.nodes.new("ShaderNodeMapRange")
    edge.inputs["From Min"].default_value = 1.0
    edge.inputs["From Max"].default_value = 0.8
    nt.links.new(dot.outputs["Value"], edge.inputs["Value"])
    emit = nt.nodes.new("ShaderNodeEmission")
    emit.name = "_edge"
    nt.links.new(edge.outputs["Result"], emit.inputs["Color"])
    MATS[key] = m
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
    bm = bmesh.new()
    vr = [[bm.verts.new(p) for p in ring] for ring in rings]
    for i in range(len(vr) - 1):
        for j in range(n):
            bm.faces.new((vr[i][j], vr[i][(j + 1) % n], vr[i + 1][(j + 1) % n], vr[i + 1][j]))
    if caps[0]:
        bm.faces.new(list(reversed(vr[0])))
    if caps[1]:
        bm.faces.new(vr[-1])
    return new_object(name, bm, mat)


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


def facet(ob, tris, jitter=0.0, seed=1):
    """Cut a form down to about `tris` flat triangles, and knock the vertices about a
    little so no two planes line up."""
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
        ob = bake_modifiers(ob)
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


# How much finer than the first, flat-faceted models: triangles per piece, times this.
DETAIL = 2.1
# Faces meeting at less than this are shaded as one curved surface; sharper, a crease.
CREASE = math.radians(40.0)


def soften(ob, angle=CREASE):
    """Smooth-shade a piece, keeping an edge hard only where its faces really turn: a
    fold, a hem, where panels meet."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    for f in bm.faces:
        f.smooth = True
    for e in bm.edges:
        e.smooth = len(e.link_faces) == 2 and e.calc_face_angle(0.0) < angle
    bm.to_mesh(ob.data)
    bm.free()
    return ob


def piece(ob, part, bone=None, w=None, tris=None, jitter=0.0, seed=1):
    """Finish a piece: cut it to its triangles, round it off, weight it (one bone, or a
    weight function) and tag it."""
    if tris is not None or jitter > 0:
        ob = facet(ob, round(tris * DETAIL) if tris else tris, jitter * 0.4, seed)
    soften(ob)
    if w is not None:
        weigh(ob, w)
    elif bone is not None:
        rigid(ob, bone)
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
    hip line, each taking the part nearest it; a share still follows the thigh under it,
    so a stride pushes the coat and doesn't come through it."""
    def fn(c):
        z = c.z
        a = sstep(P["spine"].z - 0.07, P["spine"].z + 0.05, z)
        b = sstep(P["chest"].z - 0.06, P["chest"].z + 0.06, z)
        d = sstep(P["upper"].z + 0.03, P["upper"].z + 0.1, z) * sstep(0.12, 0.07, abs(c.x))
        w = {"hips": 1.0 - a, "spine": a * (1.0 - b), "chest": b * (1.0 - d), "neck": b * d}
        top = P["hips"].z - 0.03
        if tails > 0.0 and z < top:
            k = clamp((top - z) / tails)
            side = clamp(c.x / 0.07, -1.0, 1.0)
            leg = "thigh.L" if side > 0 else "thigh.R"
            if not skirt:
                k *= 0.8
                return {"hips": 1.0 - k * abs(side), leg: k * abs(side)}
            k = k * k * (3.0 - 2.0 * k)
            ang = math.atan2(c.y, c.x)
            near = {n: max(0.0, math.cos(ang - at)) ** 3 for n, at in skirt.items()}
            tot = sum(near.values()) or 1.0
            front = 1.0 if c.y < 0.04 else 0.4
            follow = 0.34 * k * abs(side) * front
            w = {"hips": 1.0 - 0.85 * k, leg: follow}
            for n, v in near.items():
                w[n] = (0.85 * k - follow) * v / tot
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
        f = max(sstep(A.z + 0.07, A.z - 0.005, c.z), sstep(A.y - 0.03, A.y - 0.085, c.y))
        return {"shin." + side: 1.0 - f, "foot." + side: f}
    return fn


# ---------------------------------------------------------------- the trunk

class Torso:
    """A coat or jumper as stacked cross-sections: (z, y centre, half-width, half-depth
    front, half-depth back, squareness). Knows its own surface, so pockets, buttons,
    belts and straps can be laid on it."""

    def __init__(self, rows):
        self.rows = sorted(rows)

    def at(self, z):
        r = self.rows
        if z <= r[0][0]:
            return r[0][1:]
        if z >= r[-1][0]:
            return r[-1][1:]
        i = 0
        while r[i + 1][0] < z:
            i += 1
        u = (z - r[i][0]) / (r[i + 1][0] - r[i][0])
        e = u * u * (3 - 2 * u)
        return tuple(a + (b - a) * e for a, b in zip(r[i][1:], r[i + 1][1:]))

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
        return self.around(ang, z, out)

    def back(self, x, z, out=0.0):
        yc, rx, rf, rb, sq = self.at(z)
        k = clamp(abs(x) / rx, 0.0, 0.999)
        ang = math.acos(spow(k, sq / 2.0) * (1 if x >= 0 else -1))
        return self.around(ang, z, out)

    def mesh(self, name, mat, n=22, step=0.022):
        z0, z1 = self.rows[0][0], self.rows[-1][0]
        k = max(2, round((z1 - z0) / step))
        bm = bmesh.new()
        rings = []
        for i in range(k + 1):
            z = z0 + (z1 - z0) * i / k
            rings.append([bm.verts.new(self.around(2 * math.pi * (j + 0.5) / n, z)[0]) for j in range(n)])
        for i in range(k):
            for j in range(n):
                bm.faces.new((rings[i][j], rings[i][(j + 1) % n], rings[i + 1][(j + 1) % n], rings[i + 1][j]))
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
        return new_object(name, bm, mat)

    def patch(self, name, outline, mat, out=0.004, thick=0.008, back=False, grid=0.03):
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
        top = [[bm.verts.new(surf(l + (h - l) * c / cols, z, out + thick)[0]) for c in range(cols + 1)] for z, l, h in span]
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
            p, n = self.around(ang, z, out)
            pts.append(p)
            nrm.append(n)
        return band(name, pts, nrm, width, thick, mat, closed)

    def belt(self, name, z, width, thick, mat, out=0.003, n=20, tilt=0.0):
        return self.strap(name, [(2 * math.pi * i / n, z + tilt * math.cos(2 * math.pi * i / n)) for i in range(n)],
                          width, thick, mat, out, closed=True)


# ---------------------------------------------------------------- paint, bake, export

LIGHT = Vector((0.3, -0.55, 0.78)).normalized()


def paint_tone(ob, seed=0, grime=None):
    """The hand-painted light, shade and wear, as a colour attribute the materials
    multiply by. Each facet has its own tone (lighter where it faces up and forward, a
    little random); creases are darker and raised edges, folds and hems worn lighter;
    the colour is patchy, not a flat fill; `grime(co)` darkens where dirt gathers (boot
    tops, knees, cuffs, hems); and it lightens toward the head."""
    me = ob.data
    me.update()
    rnd = random.Random(seed)
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()
    bm.normal_update()
    wear = []
    for v in bm.verts:
        acc, k = 0.0, 0
        for e in v.link_edges:
            d = e.other_vert(v).co - v.co
            if d.length > 1e-6:
                acc += d.normalized().dot(v.normal)
                k += 1
        curv = acc / k if k else 0.0
        # Creases go dark gently; edges catch the light more sharply, as worn cloth does.
        t = 1.0 - (0.8 * curv if curv > 0.0 else 1.15 * curv)
        t = clamp(t, 0.62, 1.34)
        # Patches: broad uneven fading, and a finer mottle.
        p = v.co
        t *= 1.0 + 0.11 * noise.noise(Vector((p.x * 5.0 + seed, p.y * 5.0, p.z * 3.5))) + 0.04 * noise.noise(p * 17.0)
        if grime is not None:
            t *= grime(p)
        wear.append(t)
    attr = me.color_attributes.get("tone") or me.color_attributes.new("tone", 'FLOAT_COLOR', 'CORNER')
    vals = [0.0] * (len(me.loops) * 4)
    top = max(v.co.z for v in bm.verts) or 1.0
    for f in bm.faces:
        patch = rnd.uniform(-0.03, 0.03)
        for lp in f.loops:
            v = lp.vert
            # Across a smooth surface the light turns with it; across a crease it breaks.
            n = v.normal if (f.smooth and all(e.smooth for e in v.link_edges)) else f.normal
            base = 0.76 + 0.3 * max(0.0, n.dot(LIGHT)) + 0.05 * n.z + patch
            t = base * wear[v.index] * (0.9 + 0.13 * v.co.z / top)
            i = lp.index * 4
            vals[i] = vals[i + 1] = vals[i + 2] = t
            vals[i + 3] = 1.0
    bm.free()
    attr.data.foreach_set("color", vals)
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
            g -= 0.16 * gauss((p - w).length, 0.06)
        return max(0.55, g)
    return fn


def join_pieces(name, parts):
    """One mesh out of the pieces; each triangle's part goes into a second UV channel."""
    for o in parts:
        me = o.data
        while me.uv_layers:
            me.uv_layers.remove(me.uv_layers[0])
        me.uv_layers.new(name="UVMap")
        uv2 = me.uv_layers.new(name="part")
        u = (PARTS.index(o.get("part", "trim")) + 0.5) / 32.0
        for d in uv2.data:
            d.uv = (u, 0.5)
        me.uv_layers["UVMap"].active = True
        me.uv_layers["UVMap"].active_render = True
    body = parts[0]
    activate(body, parts[1:])
    bpy.ops.object.join()
    body.name = name
    body.data.name = name
    return body


def bake_textures(ob, size=TEX):
    """Unwrap, bake the painted colours and ambient occlusion into one image, and swap
    every material for one textured material."""
    activate(ob)
    me = ob.data
    me.uv_layers["UVMap"].active = True
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(50), island_margin=0.004)
    bpy.ops.object.mode_set(mode='OBJECT')
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    sc.cycles.samples = 24
    sc.render.bake.margin = 6
    col = bpy.data.images.new(ob.name + "_col", size, size)
    ao = bpy.data.images.new(ob.name + "_ao", size, size)
    edge = bpy.data.images.new(ob.name + "_edge", size, size)
    for img, kind in ((col, 'DIFFUSE'), (ao, 'AO'), (edge, 'EMIT')):
        for m in ob.data.materials:
            nt = m.node_tree
            node = nt.nodes.get("_bake") or nt.nodes.new("ShaderNodeTexImage")
            node.name = "_bake"
            node.image = img
            nt.nodes.active = node
            if kind == 'EMIT':
                out = next(n for n in nt.nodes if n.type == 'OUTPUT_MATERIAL')
                nt.links.new(nt.nodes["_edge"].outputs[0], out.inputs["Surface"])
        if kind == 'DIFFUSE':
            bpy.ops.object.bake(type='DIFFUSE', pass_filter={'COLOR'}, use_clear=True)
        elif kind == 'AO':
            sc.world = sc.world or bpy.data.worlds.new("w")
            bpy.ops.object.bake(type='AO', use_clear=True)
        else:
            bpy.ops.object.bake(type='EMIT', use_clear=True)
    c = np.array(col.pixels[:]).reshape(-1, 4)
    a = np.clip(np.array(ao.pixels[:]).reshape(-1, 4)[:, :1], 0.0, 1.0)
    e = np.clip(np.array(edge.pixels[:]).reshape(-1, 4)[:, :1], 0.0, 1.0)
    # The wear pass, in the texture: an edge out in the open is rubbed pale, one down in
    # a fold holds the dirt; and a grain over everything, as brushed paint has.
    openness = np.clip((a - 0.55) / 0.3, 0.0, 1.0)
    c[:, :3] *= 1.0 + e * (0.42 * openness - 0.26 * (1.0 - openness))
    grain = np.random.default_rng(7).normal(0.0, 0.035, (size // 2, size // 2))
    grain = np.kron(grain, np.ones((2, 2))).reshape(-1, 1)
    c[:, :3] *= 1.0 + grain
    occl = 0.5 + 0.5 * a
    c[:, :3] = np.clip(c[:, :3] * occl, 0.0, 1.0)
    final = bpy.data.images.new(ob.name, size, size)
    final.pixels = c.flatten().tolist()
    final.file_format = 'PNG'
    m = bpy.data.materials.new(ob.name + "_mat")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.88
    bsdf.inputs["Specular IOR Level"].default_value = 0.25
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = final
    nt.links.new(t.outputs["Color"], bsdf.inputs["Base Color"])
    ob.data.materials.clear()
    ob.data.materials.append(m)
    final.pack()
    return final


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
                              export_image_format='AUTO', export_texcoords=True, export_normals=True)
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
    body = join_pieces(name, parts)
    for v in body.data.vertices:
        v.co *= s
    body.data.update()
    for k in MARKERS:
        MARKERS[k] = [c * s for c in MARKERS[k]]
    rig = make_armature(name, {k: v * s for k, v in P.items()}, [(n, Vector(h) * s, Vector(t) * s, par) for n, h, t, par in SWAY])
    paint_tone(body, seed=len(name), grime=grime_of({k: v * s for k, v in P.items()}))
    bake_textures(body)
    mod = body.modifiers.new("rig", 'ARMATURE')
    mod.object = rig
    body.parent = rig
    export(name, rig, body)


# ---------------------------------------------------------------- the body's pieces
# Everything below is built at the reference size (1.76 m) and scaled in finish().

def begin():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    MATS.clear()
    MARKERS.clear()
    SWAY.clear()


def lerp3(a, b, t):
    return Vector(a).lerp(Vector(b), t)


def trousers(P, m, bottom=0.3, tuck=0.45, girth=1.0, tris=190, cuff=False, seed=3):
    """The pelvis and two legs. Tucked into boots (`tuck` is where they bunch over the
    boot top) or, with `cuff`, hanging to a hem at `bottom`."""
    g = girth
    parts = []
    pel = Torso([(0.8, 0.005, 0.09, 0.09, 0.1, 2.6), (0.86, 0.005, 0.158 * g, 0.108 * g, 0.118 * g, 2.6),
                 (0.95, 0.005, 0.165 * g, 0.112 * g, 0.12 * g, 2.6), (1.05, 0.005, 0.15 * g, 0.105 * g, 0.1 * g, 2.6)])
    parts.append(piece(pel.mesh("pelvis", m, n=14, step=0.04), "trousers", w=w_torso(P), tris=110, jitter=0.002, seed=seed))
    for side, sx in SIDES:
        H, K, A = P["hip." + side], P["knee." + side], P["ankle." + side]

        def shin(z):
            return K.lerp(A, (K.z - z) / (K.z - A.z))
        sts = [St(H + Vector((0, 0, 0.075)), 0.05 * g, 0.06 * g),
               St(H, 0.088 * g, 0.096 * g, 0.102 * g),
               St(H.lerp(K, 0.5), 0.081 * g, 0.086 * g, 0.088 * g),
               St(K + Vector((0, -0.006, 0)), 0.068 * g, 0.076 * g, 0.064 * g),
               St(shin(0.36), 0.064 * g, 0.06 * g, 0.072 * g)]
        if cuff:
            sts += [St(shin(bottom + 0.05), 0.058 * g, 0.062 * g, 0.064 * g), St(shin(bottom), 0.062 * g, 0.07 * g, 0.066 * g),
                    St(shin(bottom) + Vector((0, 0, 0.001)), 0.04, 0.04)]
        else:
            sts += [St(shin(tuck + 0.02), 0.066 * g, 0.066 * g, 0.072 * g), St(shin(tuck - 0.04), 0.052, 0.052),
                    St(shin(bottom), 0.045, 0.045)]
        leg = sweep("leg." + side, sts, n=12, dense=4, mat=m)
        low = bottom if cuff else tuck

        def where(co, K=K, low=low):
            return 0.55 + 0.9 * math.exp(-((co.z - K.z) / 0.09) ** 2) + 1.1 * math.exp(-((co.z - low - 0.04) / 0.07) ** 2)
        crumple(leg, 0.011, (8.0, 8.0, 22.0), seed + (0 if sx > 0 else 5), where)
        parts.append(piece(leg, "trousers", w=w_leg(P, side), tris=tris, jitter=0.0025, seed=seed))
    return parts


def boot_shape(P, side, top, shaft=(0.066, 0.068, 0.073), lip=0.006, toe_up=0.034):
    """A boot as shapes to fuse: the shaft up the shin and the foot along the ground."""
    K, A = P["knee." + side], P["ankle." + side]

    def shin(z):
        return K.lerp(A, (K.z - z) / (K.z - A.z))
    rx, rf, rb = shaft
    mid = (A.z + top) * 0.5
    sts = [St(A + Vector((0, 0.004, -0.03)), 0.05, 0.058, 0.055),
           St(A + Vector((0, 0.0, 0.05)), 0.048, 0.052, 0.054),
           St(shin(mid), (0.048 + rx) * 0.5, (0.052 + rf) * 0.5, (0.054 + rb) * 0.5 + 0.004),
           St(shin(top - 0.03), rx, rf, rb),
           St(shin(top), rx + lip, rf + lip, rb + lip),
           St(shin(top + 0.012), rx + lip, rf + lip, rb + lip),
           St(shin(top + 0.013), rx - 0.012, rf - 0.012, rb - 0.012)]
    sh = sweep("shaft", sts, n=12, dense=3)
    zc = 0.062
    ft = [St((A.x, A.y + 0.088, zc), 0.026, 0.03, 0.03, 3.0),
          St((A.x, A.y + 0.06, zc), 0.043, 0.055, 0.034, 3.0),
          St((A.x, A.y, zc), 0.05, 0.075, 0.034, 3.0),
          St((A.x, A.y - 0.07, zc), 0.053, 0.048, 0.034, 3.0),
          St((A.x, A.y - 0.14, zc), 0.057, toe_up + 0.004, 0.034, 3.0),
          St((A.x, A.y - 0.185, zc), 0.052, toe_up, 0.034, 3.0),
          St((A.x, A.y - 0.214, zc), 0.03, toe_up * 0.6, 0.03, 3.0)]
    foot = sweep("foot", ft, n=12, dense=3, right=X, front=Z)
    return [sh, foot]


def sole_shape(P, side, thick=0.03, heel=0.012, wide=0.004):
    A = P["ankle." + side]
    zc = thick * 0.5 + 0.002
    up = thick * 0.5
    dn, arch = thick * 0.5 + 0.002, thick * 0.5 + 0.002 - heel
    w = wide
    st = [St((A.x, A.y + 0.094, zc), 0.028 + w, up, dn, 5.0),
          St((A.x, A.y + 0.062, zc), 0.045 + w, up, dn, 5.0),
          St((A.x, A.y + 0.012, zc), 0.05 + w, up, dn, 5.0),
          St((A.x, A.y + 0.002, zc), 0.049 + w, up, arch, 5.0),
          St((A.x, A.y - 0.05, zc), 0.05 + w, up, arch, 5.0),
          St((A.x, A.y - 0.062, zc), 0.054 + w, up, dn, 5.0),
          St((A.x, A.y - 0.14, zc), 0.059 + w, up, dn, 5.0),
          St((A.x, A.y - 0.19, zc), 0.054 + w, up, dn, 5.0),
          St((A.x, A.y - 0.222, zc), 0.032 + w, up, dn, 5.0)]
    return sweep("sole", st, n=10, dense=2, right=X, front=Z)


def fatten(ob, P, side, k):
    """Make a boot chunkier: wider and longer about the ankle's line, no taller."""
    A = P["ankle." + side]
    yc = A.y - 0.06
    for v in ob.data.vertices:
        v.co.x = A.x + (v.co.x - A.x) * k
        v.co.y = yc + (v.co.y - yc) * (1.0 + (k - 1.0) * 0.6)
    return ob


def wellies(P, m_boot, m_sole, top=0.43, tris=300, fat=1.16):
    """Tall rubber boots with a rolled top, a round toe and a cleated sole with a heel."""
    parts = []
    for side, sx in SIDES:
        b = fatten(fuse("boot." + side, boot_shape(P, side, top), 0.006, m_boot), P, side, fat)
        parts.append(piece(b, "boots", w=w_boot(P, side), tris=tris, jitter=0.0012, seed=4))
        so = fatten(sole_shape(P, side, thick=0.036, heel=0.014), P, side, fat)
        so.data.materials.append(m_sole)
        parts.append(piece(so, "soles", bone="foot." + side, tris=70))
    return parts


def work_boots(P, m_boot, m_cap, m_sole, m_lace, top=0.215, tris=260, fat=1.18):
    """Ankle work boots: a padded collar, a steel toe cap, laces, a heavy sole."""
    parts = []
    for side, sx in SIDES:
        A = P["ankle." + side]
        b = fatten(fuse("boot." + side, boot_shape(P, side, top, shaft=(0.058, 0.062, 0.064), lip=0.008, toe_up=0.044), 0.006, m_boot), P, side, fat)
        parts.append(piece(b, "boots", w=w_boot(P, side), tris=tris, jitter=0.0012, seed=4))
        zc = 0.066
        cap = sweep("toecap", [St((A.x, A.y - 0.142, zc), 0.061, 0.049, 0.03, 3.0), St((A.x, A.y - 0.19, zc), 0.056, 0.047, 0.03, 3.0),
                               St((A.x, A.y - 0.222, zc), 0.032, 0.03, 0.028, 3.0)], n=10, dense=2, right=X, front=Z, mat=m_cap)
        parts.append(piece(fatten(cap, P, side, fat), "boots", bone="foot." + side, tris=60))
        for k in range(4):
            y = A.y - 0.035 - 0.026 * k
            z = 0.062 + 0.072 - 0.0115 * k * (1.0 + 0.25 * k) + 0.004
            parts.append(piece(block("lace", (A.x, y, z), (0.06, 0.007, 0.012), m_lace, rot=Matrix.Rotation(math.radians(-18 - 6 * k), 3, 'X')),
                               "boots", bone="foot." + side))
        so = fatten(sole_shape(P, side, thick=0.042, heel=0.016, wide=0.007), P, side, fat)
        so.data.materials.append(m_sole)
        parts.append(piece(so, "soles", bone="foot." + side, tris=70))
    return parts


def sleeves(P, m, girth=1.0, end=0.96, tris=150, cuff=None, m_cuff=None, seed=7, flare=0.0):
    """Sleeves from a round shoulder cap to the cuff (`end` along the forearm). `cuff`
    is the height of a turned-back band there."""
    parts = []
    g = girth
    for side, sx in SIDES:
        S, E, W = P["shoulder." + side], P["elbow." + side], P["wrist." + side]
        du = (E - S).normalized()
        tip = E.lerp(W, end)
        sts = [St(S - du * 0.03, 0.03 * g, 0.034 * g),
               St(S - du * 0.004, 0.054 * g, 0.064 * g),
               St(S + du * 0.05, 0.061 * g, 0.07 * g),
               St(S.lerp(E, 0.55), 0.057 * g, 0.061 * g),
               St(E + Vector((0, 0.004, 0)), 0.052 * g, 0.056 * g),
               St(E.lerp(tip, 0.55), 0.049 * g, 0.051 * g),
               St(tip, (0.045 + flare) * g, (0.046 + flare) * g),
               St(tip + (W - E).normalized() * 0.001, 0.03, 0.03)]
        sl = sweep("sleeve." + side, sts, n=10, dense=4, mat=m)

        def where(co, E=E, tip=tip):
            return 0.5 + 1.0 * math.exp(-((co - E).length / 0.08) ** 2) + 0.7 * math.exp(-((co - tip).length / 0.07) ** 2)
        crumple(sl, 0.01, (8.0, 8.0, 26.0), seed + (0 if sx > 0 else 4), where)
        parts.append(piece(sl, "coat", w=w_arm(P, side), tris=tris, jitter=0.0025, seed=seed))
        if cuff:
            df = (W - E).normalized()
            c = sweep("cuff." + side, [St(tip - df * cuff, 0.05 * g + flare, 0.052 * g + flare), St(tip - df * (cuff - 0.006), 0.053 * g + flare, 0.055 * g + flare),
                                       St(tip + df * 0.004, 0.053 * g + flare, 0.055 * g + flare), St(tip + df * 0.005, 0.03, 0.03)], n=8, dense=1, mat=m_cuff or m)
            parts.append(piece(c, "cuffs", bone="forearm." + side, jitter=0.001))
    return parts


def forearms(P, m, start=0.4, girth=1.0):
    """Bare forearms below a short or pushed-up sleeve."""
    parts = []
    for side, sx in SIDES:
        E, W = P["elbow." + side], P["wrist." + side]
        g = girth
        a = sweep("forearm." + side, [St(E.lerp(W, start - 0.1), 0.04 * g, 0.042 * g), St(E.lerp(W, start + 0.1), 0.04 * g, 0.043 * g),
                                      St(E.lerp(W, 0.8), 0.031 * g, 0.03 * g), St(W, 0.028 * g, 0.022 * g)], n=8, dense=2, mat=m)
        parts.append(piece(a, "forearms", bone="forearm." + side, tris=60, jitter=0.0008))
    return parts


def hands(P, m, size=1.0):
    """Hands a proper size: a palm, four fingers (on the `fingers` bone, so they close
    round a grip together) and a thumb."""
    parts = []
    for side, sx in SIDES:
        W, K, F, T = P["wrist." + side], P["hand." + side], P["fingers." + side], P["thumb." + side]
        d = (K - W).normalized()
        a = (FWD - d * FWD.dot(d)).normalized()          # along the knuckles, toward the index finger
        n = (d.cross(a) * sx).normalized()                # out of the palm, toward the body
        k = size
        # The hand sits a little to the back of its bones: what it holds lies in the palm.
        o = n * (-0.014 * k)
        palm = sweep("palm." + side, [St(W - d * 0.012 + o * 0.3, 0.027 * k, 0.019 * k, sq=3.0), St(W + d * 0.025 + o, 0.036 * k, 0.019 * k, sq=3.0),
                                      St(W.lerp(K, 0.7) + o, 0.043 * k, 0.017 * k, sq=3.0), St(K + d * 0.012 + o, 0.041 * k, 0.015 * k, sq=3.0)],
                     n=8, dense=2, right=a, front=n, mat=m)
        parts.append(piece(palm, "skin", bone="hand." + side, jitter=0.0006))
        lengths = (0.084, 0.093, 0.087, 0.072)
        for j in range(4):
            off = a * ((1.5 - j) * 0.0205 * k)
            L = lengths[j] * k
            base = K + off - d * 0.004 + o
            mid = base + d * (L * 0.5) + n * 0.004
            tip = mid + (d * 0.9 + n * 0.42).normalized() * (L * 0.5)
            f = sweep("finger", [St(base, 0.0098 * k, 0.0095 * k, sq=4.0), St(mid, 0.0093 * k, 0.009 * k, sq=4.0), St(tip, 0.0075 * k, 0.007 * k, sq=4.0)],
                      n=4, dense=1, right=a, front=n, mat=m)
            parts.append(piece(f, "skin", bone="fingers." + side))
        tb = W + d * 0.028 + a * 0.03 * k + o * 0.5
        tm = tb.lerp(T, 0.55) + a * 0.004
        th = sweep("thumb", [St(tb, 0.015 * k, 0.013 * k, sq=3.0), St(tm, 0.0115 * k, 0.011 * k, sq=3.0), St(T, 0.0085 * k, 0.008 * k, sq=3.0)],
                   n=5, dense=1, right=n, front=a, mat=m)
        parts.append(piece(th, "skin", bone="thumb." + side))
    return parts


def neck(P, m, r=1.0):
    nk = sweep("neck", [St((0, 0.012, 1.43), 0.056 * r, 0.056 * r, 0.06 * r), St((0, 0.004, 1.5), 0.05 * r, 0.052 * r, 0.056 * r),
                        St((0, -0.004, 1.585), 0.052 * r, 0.056 * r, 0.06 * r)], n=8, dense=2, mat=m)
    return [piece(nk, "skin", bone="neck", jitter=0.0008)]


# ---------------------------------------------------------------- heads

HEAD_C = Vector((0, -0.014, 1.638))
HEAD_DIMS = (0.08, 0.101, 0.122)


def gauss(d, r):
    return math.exp(-(d / r) ** 2)


def head_form(C, dims, look):
    """The skull and face as a dense form: a jaw that narrows to the chin, a brow ridge
    over sunken sockets, cheekbones, a full cranium. `look`: jaw, chin, brow, cheeks."""
    a, b, c = dims
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=40, v_segments=28, radius=1.0)
    jaw, chin, brow, cheeks = look.get("jaw", 1.0), look.get("chin", 1.0), look.get("brow", 1.0), look.get("cheeks", 1.0)
    for v in bm.verts:
        u = v.co.copy()
        x, y, z = u.x * a, u.y * b, u.z * c
        front = max(0.0, -u.y)
        if u.z < 0:
            # Narrowing to the jaw, and in to the neck at the back.
            x *= 1.0 - (0.3 / jaw) * (-u.z) ** 1.5
            if u.y > 0:
                y *= 1.0 - 0.42 * (-u.z)
        # The chin forward and down, squared off.
        y -= 0.014 * chin * front * gauss(u.z + 0.8, 0.28) * gauss(u.x, 0.4)
        z -= 0.012 * chin * front * gauss(u.z + 0.9, 0.25) * gauss(u.x, 0.5)
        # A flatter face, a fuller back to the skull.
        y += 0.014 * front * gauss(u.z - 0.05, 0.7)
        y += 0.012 * max(0.0, u.y) * max(0.0, u.z + 0.2)
        # The brow ridge and the sockets under it.
        y -= 0.019 * brow * front * gauss(u.z - 0.3, 0.09) * gauss(abs(u.x) - 0.3, 0.36)
        for sgn in (-1, 1):
            d = math.hypot(u.x - sgn * 0.37, (u.z - 0.13) * 1.3)
            y += 0.016 * front * gauss(d, 0.15)
            d2 = math.hypot(u.x - sgn * 0.58, u.z + 0.1)
            x += sgn * 0.011 * cheeks * gauss(d2, 0.2) * (0.5 + front)
            y -= 0.008 * cheeks * front * gauss(d2, 0.18)
            # Hollow under the cheekbone.
            d3 = math.hypot(u.x - sgn * 0.55, u.z + 0.42)
            x -= sgn * 0.011 * gauss(d3, 0.2) * front
            # The corner of the jaw, square under the ear.
            d4 = math.hypot(u.x - sgn * 0.75, u.z + 0.58)
            x += sgn * 0.009 * jaw * gauss(d4, 0.2)
            z -= 0.006 * jaw * gauss(d4, 0.22)
        v.co = Vector((x, y, z)) + Vector(C)
    return new_object("skull", bm)


def surface(ob, x, z, from_y=-1.0):
    """Where a ray from the front at (x, z) first meets a mesh."""
    hit, loc, nrm, _ = ob.ray_cast(Vector((x, from_y, z)), Vector((0, 1, 0)))
    return (loc, nrm) if hit else (Vector((x, 0, z)), Vector((0, -1, 0)))


def head(P, mats, look, tris=380):
    """The head with its nose and ears, eyes, brows and mouth. Returns (parts, skull)."""
    C, (a, b, c) = HEAD_C, HEAD_DIMS
    k = look.get("nose", 1.0)
    skull = head_form(C, (a, b, c), look)
    nose = sweep("nose", [St(C + Vector((0, -b * 0.9, c * 0.22)), 0.008 * k, 0.008, sq=3.0),
                          St(C + Vector((0, -b * 1.01, -c * 0.06)), 0.01 * k, 0.012, sq=3.0),
                          St(C + Vector((0, -b * 1.055, -c * 0.2)), 0.015 * k, 0.014, sq=3.0),
                          St(C + Vector((0, -b * 0.94, -c * 0.27)), 0.013 * k, 0.006, sq=3.0)], n=6, dense=2, right=X, front=FWD)
    bits = [skull, nose]
    for sx in (1, -1):
        ear = block("ear", C + Vector((sx * a * 0.99, b * 0.1, -c * 0.02)), (0.014, 0.026, 0.056),
                    rot=Matrix.Rotation(sx * 0.25, 3, 'Y') @ Matrix.Rotation(-0.25 * sx, 3, 'Z'), bevel=0.004)
        bits.append(ear)
    form = fuse("head", bits, 0.004, mats["skin"])
    hd = piece(form, "skin", bone="head", tris=tris, jitter=0.0006, seed=2)
    parts = [hd]
    ey = look.get("eye_z", 0.11)
    for side, sx in SIDES:
        ex, ez = sx * a * 0.43, C.z + c * ey
        p, _ = surface(hd, ex, ez)
        mark("eye." + side, p + Vector((0, -0.004, 0)))
        parts.append(piece(block("eye", p + Vector((0, 0.001, 0)), (0.021, 0.008, 0.0085), mats["eye_white"]), "eyes", bone="head"))
        parts.append(piece(block("iris", p + Vector((sx * -0.001, -0.002, 0.0003)), (0.0095, 0.008, 0.0095), mats["iris"]), "eyes", bone="head"))
        parts.append(piece(block("lid", p + Vector((0, -0.001, 0.0062)), (0.026, 0.012, 0.004), mats["lid"],
                                 rot=Matrix.Rotation(sx * -0.1, 3, 'Y')), "eyes", bone="head"))
        bz = ez + 0.021 + look.get("brow_up", 0.0)
        bp, _ = surface(hd, ex * 1.02, bz)
        tilt = look.get("brow_tilt", 0.16)
        bw = look.get("brow_size", 1.0)
        brow = block("brow", bp + Vector((0, 0.002, 0)), (0.04, 0.012, 0.0095 * bw), mats["brows"], rot=Matrix.Rotation(sx * tilt, 3, 'Y') @ Matrix.Rotation(sx * 0.3, 3, 'Z'), taper=0.8)
        parts.append(piece(brow, "brows", bone="head"))
    if look.get("mouth", True):
        mz = C.z - c * 0.52
        mp, _ = surface(hd, 0.0, mz)
        parts.append(piece(block("mouth", mp + Vector((0, 0.002, 0)), (0.04 * look.get("mouth_w", 1.0), 0.008, 0.007), mats["lips"]), "skin", bone="head"))
    return parts, hd


def shell(name, C, dims, m, keep, scale=(1.08, 1.08, 1.06), offset=(0, 0, 0), inner=0.6, subdiv=4, bump=0.0, seed=0, shape=None):
    """Hair, a beard or a cap as a skin over the head: an ellipsoid a little bigger than
    the skull, which dives inside the head wherever keep(u) (u on the unit sphere: x to
    the left, -y the face, z up) says there is none. `shape(u, co)` reshapes what's kept."""
    a, b, c = dims
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=1.0)
    off = Vector((seed * 3.7, seed * 1.3, seed * 2.9))
    for v in bm.verts:
        u = v.co.copy()
        k = clamp(keep(u))
        sc = inner + (1.0 - inner) * k
        co = Vector((u.x * a * scale[0], u.y * b * scale[1], u.z * c * scale[2])) * sc
        if bump > 0 and k > 0:
            co += u * (bump * k * (noise.noise(u * 3.2 + off) + 0.5 * noise.noise(u * 7.0 + off)))
        if shape is not None and k > 0:
            co = co.lerp(shape(u, co), k)
        v.co = co + Vector(C) + Vector(offset)
    return new_object(name, bm, m)


def head_band(name, C, dims, z_front, z_back, scale, width, thick, m, n=14, tilt=0.0):
    """A band round the head (a cap's rolled brim), lower at the back or the front."""
    a, b, c = dims
    pts, nrm = [], []
    for i in range(n):
        ang = 2 * math.pi * i / n
        ca, sa = math.cos(ang), math.sin(ang)
        z = C.z + c * (z_front + (z_back - z_front) * (0.5 + 0.5 * sa))
        pts.append(Vector((C.x + ca * a * scale, C.y + sa * b * scale, z)))
        nrm.append(Vector((ca / a, sa / b, tilt)).normalized())
    return band(name, pts, nrm, width, thick, m, closed=True)


def common_mats(skin=(0.78, 0.56, 0.44), brows=(0.3, 0.2, 0.14), iris=(0.07, 0.06, 0.06)):
    return {
        "skin": mat("skin", skin),
        "eye_white": mat("eye_white", (0.74, 0.72, 0.68)),
        "iris": mat("iris", iris),
        "lid": mat("lid", (skin[0] * 0.36, skin[1] * 0.34, skin[2] * 0.34)),
        "lips": mat("lips", (skin[0] * 0.8, skin[1] * 0.62, skin[2] * 0.62)),
        "brows": mat("brows", brows),
        "sole": mat("sole", (0.06, 0.06, 0.06)),
        "brass": mat("brass", (0.78, 0.58, 0.2)),
        "steel": mat("steel", (0.55, 0.56, 0.58)),
        "button": mat("button", (0.07, 0.07, 0.09)),
    }


def button(T, x, z, m, r=0.013, back=False):
    p, n = (T.back if back else T.front)(x, z, 0.0)
    return prism("button", p - n * 0.004, p + n * 0.008, r, r * 0.85, 7, m)


def torso_bone(P, z):
    return "hips" if z < P["spine"].z - 0.02 else ("spine" if z < P["chest"].z else "chest")


# ---------------------------------------------------------------- hair, beards, kit

def hair_keep(front=0.05, nape=-0.62, ear=-0.05, soft=0.12):
    """Where a head of hair grows: above a hairline that runs from the forehead
    (`front`, higher is further back) round over the ears (`ear`) to the nape."""
    def keep(u):
        if u.y < 0.0:
            line = ear + (0.5 + front - ear) * sstep(0.15, 0.85, -u.y)
        else:
            line = ear + (nape - ear) * sstep(0.1, 0.8, u.y)
        return sstep(line - soft * 0.5, line + soft * 0.5, u.z)
    return keep


def beard(hd, C, dims, m, full=1.0, drop=0.045, tris=260, seed=3):
    """A beard along the jaw and round the mouth, with a moustache: the cheeks stay bare.
    `full` thickens it, `drop` is how far it hangs below the chin."""
    a, b, c = dims

    def keep(u):
        ax = abs(u.x)
        line = -0.4 + 0.3 * sstep(0.3, 0.95, ax)
        return sstep(line + 0.05, line - 0.08, u.z) * sstep(0.5, 0.25, u.y)

    def shape(u, co):
        co = co.copy()
        co.x *= 1.0 - 0.24 * max(0.0, -u.z) ** 1.5
        k = gauss(u.x, 0.55) * max(0.0, -u.y)
        co.z -= drop * k * sstep(-0.35, -0.95, u.z)
        co.y -= 0.016 * full * k * sstep(-0.3, -0.75, u.z)
        return co
    parts = []
    bd = shell("beard", C, dims, m, keep, scale=(1.04 + 0.06 * full, 1.05 + 0.07 * full, 1.07), inner=0.62, bump=0.012 * full, seed=seed, shape=shape)
    parts.append(piece(bd, "beard", bone="head", tris=tris, jitter=0.002, seed=seed))
    for sx in (1, -1):
        mp, _ = surface(hd, sx * 0.017, C.z - c * 0.385)
        parts.append(piece(block("tache", mp + Vector((sx * 0.006, -0.002, -0.004)), (0.044, 0.018, 0.017 * (0.8 + 0.2 * full)), m,
                                 rot=Matrix.Rotation(sx * 0.4, 3, 'Y') @ Matrix.Rotation(sx * 0.32, 3, 'Z'), taper=0.65), "beard", bone="head"))
    return parts


def collar_band(m, z=1.462, rise=0.04, r=(0.093, 0.09), width=(0.05, 0.09), lean=0.5, open_deg=52, thick=0.012, y=0.016):
    """A coat collar: a band round the back of the neck, open at the front, taller
    behind, leaning out by `lean`."""
    pts, nrm, wid = [], [], []
    for i in range(13):
        ang = math.radians(-open_deg + (180 + 2 * open_deg) * i / 12)
        ca, sa = math.cos(ang), math.sin(ang)
        back = 0.5 + 0.5 * sa
        pts.append(Vector((ca * r[0], y + sa * r[1], z + rise * back)))
        nrm.append(Vector((ca, sa, lean)).normalized())
        wid.append(width[0] + (width[1] - width[0]) * back)
    return band("collar", pts, nrm, wid, thick, m)


def coat_body(T, m, P, tails, tris=300, amp=0.012, seed=2, part="coat", w=None):
    body = T.mesh("coat", m)
    z0 = T.rows[0][0]
    crumple(body, amp, (15.0, 15.0, 5.5), seed, lambda co: 0.45 + 0.9 * sstep(1.15, z0 + 0.05, co.z))
    crumple(body, amp * 0.6, (6.0, 6.0, 24.0), seed + 9, lambda co: gauss(co.z - 1.1, 0.09))
    return piece(body, part, w=w or w_torso(P, tails), tris=tris, jitter=0.003, seed=seed)


def coat_rows(P, low, k=1.0, neck=0.07):
    """A coat's sections: `low` are the rows from the hem to the chest, made `k` times as
    big round; the shoulders are set from the shoulder joints, so the sleeves hang from
    under them, and slope in to the neck."""
    sx = P["shoulder.L"].x
    rows = [(z, y, rx * k, rf * k, rb * k, sq) for z, y, rx, rf, rb, sq in low]
    rows += [(1.4, 0.006, sx + 0.04, 0.124 * k, 0.122 * k, 3.0), (1.444, 0.01, sx + 0.036, 0.106 * k, 0.112 * k, 3.2),
             (1.474, 0.012, 0.125, 0.083, 0.095, 2.4), (1.492, 0.012, neck, neck - 0.005, neck + 0.003, 2.2)]
    return Torso(rows)


def mirror(outline, sx):
    pts = [(sx * x, z) for x, z in outline]
    if sx < 0:
        pts.reverse()
    return pts


def pocket(T, P, x0, x1, z0, z1, m, flap=0.035, wt=None, part="trim"):
    """A patch pocket with a flap, on both sides."""
    parts = []
    for sx in (1, -1):
        bone = torso_bone(P, (z0 + z1) * 0.5)
        parts.append(piece(T.patch("pocket", mirror([(x0, z0), (x1, z0), (x1, z1), (x0, z1)], sx), m, out=0.002, thick=0.007), part, bone=bone))
        parts.append(piece(T.patch("flap", mirror([(x0 - 0.004, z1 - flap), (x1 + 0.004, z1 - flap + 0.006), (x1 + 0.004, z1 + 0.008), (x0 - 0.004, z1 + 0.008)], sx),
                                   m, out=0.007, thick=0.007), part, bone=bone))
    return parts


# ---------------------------------------------------------------- the four keepers

def build_callum():
    """Callum MacLeod, lamp keeper: a navy double-breasted peacoat with a big collar over
    a cream cable-knit jumper, dark trousers in tall dark-green wellingtons, a navy knit
    cap, a full grey beard, the brass keys at his hip."""
    begin()
    name, s = "callum_keeper", 0.977
    P = joints(wide=1.08, hips=1.03)
    M = common_mats(skin=(0.76, 0.55, 0.44), brows=(0.45, 0.45, 0.46))
    navy = mat("navy", (0.15, 0.175, 0.26))
    cream = mat("cream", (0.8, 0.76, 0.63), 'cable', (0.64, 0.6, 0.48), pscale=22.0)
    grey = mat("grey", (0.66, 0.66, 0.65))
    cap_m = mat("cap", (0.14, 0.17, 0.28), 'rib', (0.09, 0.11, 0.2), pscale=45.0)
    parts = []
    parts += trousers(P, mat("trousers", (0.12, 0.13, 0.17)), tuck=0.46, girth=1.14)
    parts += wellies(P, mat("wellies", (0.16, 0.23, 0.16)), M["sole"], top=0.44)
    coat = coat_rows(P, [(0.735, 0.008, 0.212, 0.132, 0.14, 2.8), (0.95, 0.006, 0.192, 0.124, 0.13, 2.7),
                         (1.1, 0.006, 0.18, 0.122, 0.112, 2.6), (1.29, 0.0, 0.194, 0.134, 0.12, 2.6)], 1.09)
    # The open coat's two fronts and its back skirt swing free.
    wt = w_torso(P, tails=0.2, skirt=skirt_bones(coat, P, 0.735))
    parts.append(coat_body(coat, navy, P, 0.2, w=wt))
    parts.append(piece(coat.belt("hem", 0.75, 0.03, 0.007, navy, out=0.009, n=28), "coat", w=wt, jitter=0.001))
    parts += sleeves(P, navy, girth=1.1, cuff=0.065)
    # The coat hangs open: the jumper down the middle, the belt and trousers below it, the
    # coat's front edges and lapels standing proud either side, the collar up behind.
    trs = mat("trousers", (0.12, 0.13, 0.17))
    parts.append(piece(coat.patch("jumper", [(-0.078, 1.46), (0.078, 1.46), (0.1, 1.0), (-0.1, 1.0)], cream, out=0.008, thick=0.006, grid=0.04), "trim", w=wt, jitter=0.0015))
    parts.append(piece(coat.patch("front", [(-0.1, 1.0), (0.1, 1.0), (0.118, 0.74), (-0.118, 0.74)], trs, out=0.008, thick=0.005, grid=0.045), "trousers", w=wt, jitter=0.0015))
    parts.append(piece(coat.patch("belt", [(-0.102, 0.975), (0.102, 0.975), (0.102, 1.015), (-0.102, 1.015)], mat("leather", (0.3, 0.18, 0.09)), out=0.018, thick=0.005), "belt", bone="hips"))
    bp, _ = coat.front(0.0, 0.995, 0.026)
    parts.append(piece(block("buckle", bp, (0.044, 0.01, 0.046), M["brass"]), "buckle", bone="hips"))
    for sx in (1, -1):
        parts.append(piece(coat.patch("edge", mirror([(0.09, 0.737), (0.138, 0.737), (0.132, 1.22), (0.084, 1.22)], sx), navy, out=0.015, thick=0.012, grid=0.05),
                           "coat", w=wt, jitter=0.0015))
        parts.append(piece(coat.patch("lapel", mirror([(0.084, 1.22), (0.132, 1.22), (0.165, 1.37), (0.125, 1.442), (0.045, 1.464), (0.07, 1.33)], sx), navy, out=0.016, thick=0.013, grid=0.04),
                           "collar", w=wt, jitter=0.0015))
        parts.append(piece(coat.patch("flap", mirror([(0.15, 0.885), (0.212, 0.892), (0.212, 0.94), (0.15, 0.932)], sx), navy, out=0.003, thick=0.006), "hem", bone="hips"))
    parts.append(piece(collar_band(navy, r=(0.1, 0.096), width=(0.055, 0.095)), "collar", bone="chest", jitter=0.001))
    for z in (1.15, 1.03, 0.91):
        p_, n_ = coat.front(0.113, z, 0.032)
        parts.append(piece(prism("button", p_ - n_ * 0.004, p_ + n_ * 0.007, 0.014, 0.012, 7, M["button"]), "buttons", bone=torso_bone(P, z)))
    # The brass keys on their ring, at the right hip.
    kp, kn = coat.around(math.radians(212), 0.905, 0.012)
    side = kn.cross(Z).normalized()
    ring = [kp + (side * math.cos(t) + Z * math.sin(t)) * 0.024 for t in [2 * math.pi * i / 8 for i in range(8)]]
    parts.append(piece(band("keyring", ring, [kn] * 8, 0.006, 0.004, M["brass"], closed=True), "kit", bone="hips"))
    for k, lean in ((0, -0.22), (1, 0.2)):
        top = kp - Z * 0.022 + side * (0.004 * (k * 2 - 1)) + kn * 0.004 * k
        d = (-Z + side * lean).normalized()
        parts.append(piece(prism("key", top, top + d * 0.085, 0.006, 0.005, 4, M["brass"]), "kit", bone="hips"))
        parts.append(piece(block("bit", top + d * 0.075 + side * 0.011, (0.018, 0.006, 0.02), M["brass"]), "kit", bone="hips"))
    parts += hands(P, M["skin"], 1.1)
    parts += neck(P, M["skin"])
    roll = sweep("rollneck", [St((0, 0.008, 1.452), 0.07, 0.07, 0.072), St((0, 0.004, 1.5), 0.064, 0.066, 0.068), St((0, 0.002, 1.532), 0.062, 0.064, 0.066),
                              St((0, 0.002, 1.533), 0.04, 0.04)], n=10, dense=2, mat=cream)
    parts.append(piece(roll, "trim", bone="neck", jitter=0.001))
    hp, hd = head(P, M, {"jaw": 1.12, "brow": 1.25, "cheeks": 1.0, "chin": 1.0, "nose": 1.15, "mouth": False, "brow_size": 1.2})
    parts += hp
    C, dims = HEAD_C, HEAD_DIMS
    parts += beard(hd, C, dims, grey, full=1.0, drop=0.05)
    hair = shell("hair", C, dims, grey, hair_keep(front=0.3, nape=-0.6, ear=-0.2), scale=(1.07, 1.06, 1.04), bump=0.006, seed=1)
    parts.append(piece(hair, "hair", bone="head", tris=160, jitter=0.0015))

    def cap_keep(u):
        return sstep(0.3, 0.44, u.z + 0.36 * max(0.0, u.y))

    def cap_shape(u, co):
        co = co.copy()
        top = sstep(0.5, 1.0, u.z)
        co.y += 0.024 * top
        co.z += 0.014 * top
        return co
    cap = shell("cap", C, dims, cap_m, cap_keep, scale=(1.13, 1.11, 1.13), bump=0.006, seed=2, shape=cap_shape)
    parts.append(piece(cap, "hat", bone="head", tris=200, jitter=0.0015))
    parts.append(piece(head_band("brim", C + Vector((0, 0.004, 0)), dims, 0.5, 0.2, 1.14, 0.046, 0.013, cap_m), "hat", bone="head", jitter=0.0012))
    finish(name, P, s, parts)


def build_hamish():
    """Hamish Fraser, engineer: the biggest of them, in an olive wax jacket with chest
    pockets, a brown belt over it with a hammer in its loop, khaki trousers over brown
    steel-toe boots, bare-headed, red-brown hair and a full red beard."""
    begin()
    name, s = "hamish_keeper", 0.995
    P = joints(wide=1.16, hips=1.06)
    M = common_mats(skin=(0.8, 0.56, 0.43), brows=(0.4, 0.17, 0.08))
    olive = mat("olive", (0.29, 0.31, 0.19))
    olive_d = mat("olive_dark", (0.23, 0.25, 0.15))
    khaki = mat("khaki", (0.38, 0.35, 0.22))
    leather = mat("leather", (0.36, 0.21, 0.1))
    red = mat("red_hair", (0.44, 0.19, 0.09))
    beard_m = mat("red_beard", (0.5, 0.22, 0.1))
    parts = []
    parts += trousers(P, khaki, bottom=0.165, cuff=True, girth=1.2, seed=6)
    parts += work_boots(P, mat("boot_brown", (0.33, 0.2, 0.11)), mat("boot_cap", (0.42, 0.27, 0.15)), M["sole"], mat("lace", (0.62, 0.52, 0.36)))
    jk = coat_rows(P, [(0.835, 0.008, 0.2, 0.128, 0.136, 2.8), (0.95, 0.006, 0.192, 0.127, 0.132, 2.7),
                       (1.02, 0.006, 0.182, 0.124, 0.12, 2.6), (1.12, 0.006, 0.186, 0.126, 0.116, 2.6),
                       (1.29, 0.0, 0.2, 0.138, 0.124, 2.6)], 1.16, neck=0.074)
    wt = w_torso(P, tails=0.1, skirt=skirt_bones(jk, P, 0.835, ("hem.L", "hem.R", "hem.B")))
    parts.append(coat_body(jk, olive, P, 0.1, seed=4, w=wt))
    parts.append(piece(jk.belt("hem", 0.848, 0.026, 0.007, olive_d, out=0.009, n=28), "hem", w=wt, jitter=0.001))
    parts += sleeves(P, olive, girth=1.18, end=0.42, cuff=0.06, m_cuff=olive_d, seed=9, flare=0.006, tris=130)
    parts += forearms(P, M["skin"], start=0.4, girth=1.2)
    # The placket, a grey shirt at the throat, the collar, the pockets.
    parts.append(piece(jk.patch("placket", [(-0.016, 0.84), (0.016, 0.84), (0.016, 1.4), (-0.016, 1.4)], olive_d, out=0.002, thick=0.006, grid=0.07), "trim", w=wt))
    parts.append(piece(jk.patch("shirt", [(-0.05, 1.47), (0.05, 1.47), (0.0, 1.385)], mat("shirt", (0.5, 0.5, 0.48)), out=0.002, thick=0.006), "trim", bone="chest"))
    parts.append(piece(collar_band(olive_d, z=1.458, rise=0.03, r=(0.09, 0.088), width=(0.045, 0.06), lean=0.9, open_deg=58), "collar", bone="chest", jitter=0.001))
    for sx in (1, -1):
        parts.append(piece(jk.patch("point", mirror([(0.02, 1.415), (0.085, 1.47), (0.1, 1.42), (0.05, 1.385)], sx), olive_d, out=0.006, thick=0.008), "collar", bone="chest"))
    parts += pocket(jk, P, 0.058, 0.15, 1.2, 1.3, olive, part="trim")
    parts += pocket(jk, P, 0.07, 0.17, 0.855, 0.945, olive, part="hem")
    for z in (1.34, 1.2, 1.1):
        parts.append(piece(button(jk, 0.0, z, M["button"], r=0.01), "buttons", bone=torso_bone(P, z)))
    # The belt over the jacket: a buckle, two pouches, the hammer in its loop.
    bz = 1.02
    parts.append(piece(jk.belt("belt", bz, 0.046, 0.011, leather, out=0.002), "belt", bone="hips"))
    bp, bn = jk.front(0.0, bz, 0.012)
    parts.append(piece(block("buckle", bp, (0.056, 0.012, 0.056), M["steel"]), "buckle", bone="hips"))
    parts.append(piece(block("buckle_in", bp + Vector((0, -0.004, 0)), (0.034, 0.012, 0.034), leather), "buckle", bone="hips"))
    for ang, size in ((238, (0.075, 0.04, 0.085)), (300, (0.06, 0.035, 0.075))):
        pp, pn = jk.around(math.radians(ang), bz - 0.035, 0.02)
        yaw = math.atan2(pn.y, pn.x) + math.pi / 2
        parts.append(piece(block("pouch", pp, size, leather, rot=Matrix.Rotation(yaw, 3, 'Z'), taper=0.9, bevel=0.006), "kit", bone="hips"))
    hp_, hn = jk.around(math.radians(-28), bz - 0.01, 0.022)
    yaw = math.atan2(hn.y, hn.x) + math.pi / 2
    rot = Matrix.Rotation(yaw, 3, 'Z')
    parts.append(piece(block("loop", hp_, (0.05, 0.03, 0.07), leather, rot=rot), "kit", bone="hips"))
    wood = mat("wood", (0.55, 0.38, 0.2))
    top = hp_ + hn * 0.012 + Z * 0.05
    # The hammer hangs in its loop and swings from it.
    hb = sway("hammer", top - Z * 0.03, top - Z * 0.33 + hn * 0.01, "hips")
    parts.append(piece(prism("handle", top, top - Z * 0.33 + hn * 0.01, 0.014, 0.017, 8, wood), "kit", bone=hb))
    parts.append(piece(block("hammerhead", top + Z * 0.018, (0.115, 0.036, 0.04), M["steel"], rot=rot, bevel=0.005), "kit", bone=hb))
    parts += hands(P, M["skin"], 1.18)
    parts += neck(P, M["skin"], 1.08)
    hp, hd = head(P, M, {"jaw": 1.28, "brow": 1.15, "cheeks": 1.2, "chin": 1.1, "nose": 1.2, "mouth": False, "brow_size": 1.25, "brow_tilt": 0.2})
    parts += hp
    C, dims = HEAD_C, HEAD_DIMS
    parts += beard(hd, C, dims, beard_m, full=1.5, drop=0.06, tris=300, seed=6)

    def quiff(u, co):
        co = co.copy()
        k = sstep(0.2, 0.9, u.z)
        co.z += 0.006 * k * (1.0 + 0.8 * sstep(0.2, -0.6, u.y))
        co.y -= 0.01 * k * sstep(0.0, -0.8, u.y)
        return co
    hair = shell("hair", C, dims, red, hair_keep(front=0.06, nape=-0.5, ear=0.02), scale=(1.08, 1.07, 1.06), bump=0.014, seed=4, shape=quiff)
    parts.append(piece(hair, "hair", bone="head", tris=280, jitter=0.0025, seed=8))
    finish(name, P, s, parts)


def build_mairi():
    """Mairi Campbell, gardener and runner: a dark green checked shirt over a red tartan
    one, a canvas satchel on a strap across her, dark trousers in green wellingtons, her
    auburn hair in a long braid over her right shoulder."""
    begin()
    name, s = "mairi_keeper", 0.935
    P = joints(wide=0.92, hips=1.0)
    M = common_mats(skin=(0.82, 0.6, 0.48), brows=(0.36, 0.14, 0.07))
    green = mat("check_green", (0.17, 0.29, 0.2), 'check', (0.1, 0.18, 0.13), pscale=7.0)
    tartan = mat("tartan", (0.5, 0.15, 0.12), 'check', (0.24, 0.07, 0.07), pscale=14.0)
    auburn = mat("auburn", (0.42, 0.16, 0.08))
    canvas = mat("canvas", (0.6, 0.5, 0.32))
    canvas_d = mat("canvas_dark", (0.47, 0.38, 0.23))
    parts = []
    parts += trousers(P, mat("trousers", (0.2, 0.22, 0.16)), tuck=0.45, girth=1.03, seed=8)
    parts += wellies(P, mat("wellies", (0.2, 0.3, 0.17)), M["sole"], top=0.43)
    sh = coat_rows(P, [(0.862, 0.008, 0.184, 0.118, 0.13, 2.7), (0.95, 0.006, 0.178, 0.114, 0.127, 2.6),
                       (1.11, 0.006, 0.146, 0.102, 0.098, 2.5), (1.29, -0.002, 0.16, 0.13, 0.108, 2.5)], 1.04, neck=0.062)
    wt = w_torso(P, tails=0.08)
    parts.append(coat_body(sh, green, P, 0.08, tris=280, amp=0.009, seed=5, w=wt))
    under = Torso([(0.822, 0.008, 0.188, 0.121, 0.134, 2.7), (0.875, 0.008, 0.185, 0.118, 0.131, 2.7)])
    parts.append(piece(under.mesh("under", tartan, n=16, step=0.03), "hem", bone="hips", jitter=0.002))
    parts += sleeves(P, green, girth=0.93, end=0.5, cuff=0.045, tris=200, seed=11, flare=0.004)
    parts += forearms(P, M["skin"], start=0.45)
    # An open collar, the skin at the throat.
    parts.append(piece(sh.patch("throat", [(-0.036, 1.468), (0.036, 1.468), (0.0, 1.385)], M["skin"], out=0.002, thick=0.005), "skin", bone="chest"))
    parts.append(piece(collar_band(green, z=1.455, rise=0.028, r=(0.08, 0.08), width=(0.04, 0.055), lean=1.0, open_deg=60, thick=0.01), "collar", bone="chest", jitter=0.001))
    for sx in (1, -1):
        parts.append(piece(sh.patch("point", mirror([(0.012, 1.4), (0.07, 1.465), (0.088, 1.42), (0.04, 1.375)], sx), green, out=0.005, thick=0.007), "collar", bone="chest"))
    for z in (1.3, 1.2, 1.1, 1.0):
        parts.append(piece(button(sh, 0.0, z, M["button"], r=0.008), "buttons", bone=torso_bone(P, z)))
    # The satchel at her right hip, its strap over the left shoulder.
    n = 22
    strap = []
    for i in range(n):
        t = 2 * math.pi * i / n
        # A tilted loop: highest over the left shoulder, lowest at the right hip.
        x = 0.012 + 0.165 * math.cos(t)
        z = 1.2 + 0.262 * math.cos(t)
        ang = math.atan2(math.sin(t), math.cos(t))
        zz = min(z, 1.452 - 0.2 * abs(x - 0.11) if x > 0.05 else 9.9)
        p, nr = sh.around(ang, min(zz, 1.45), 0.004)
        if zz > 1.4:
            p.z = zz
            nr = (nr + Z * 1.2).normalized()
        strap.append((p, nr))
    parts.append(piece(band("strap", [p for p, _ in strap], [q for _, q in strap], 0.034, 0.008, canvas_d, closed=True), "kit", w=wt))
    bp, bn = sh.around(math.radians(205), 0.91, 0.03)
    yaw = math.atan2(bn.y, bn.x) + math.pi / 2
    rot = Matrix.Rotation(yaw, 3, 'Z')
    # The satchel hangs from its strap and swings at the hip.
    sb = sway("satchel", bp + Z * 0.1, bp - Z * 0.09, "hips")
    parts.append(piece(block("satchel", bp, (0.2, 0.07, 0.19), canvas, rot=rot, taper=0.92, bevel=0.012), "kit", bone=sb, jitter=0.002))
    parts.append(piece(block("satchel_flap", bp + bn * 0.006 + Z * 0.04, (0.208, 0.074, 0.115), canvas_d, rot=rot, taper=1.0, bevel=0.01), "kit", bone=sb, jitter=0.002))
    parts.append(piece(block("satchel_clasp", bp + bn * 0.045 - Z * 0.012, (0.03, 0.012, 0.045), mat("leather", (0.36, 0.21, 0.1)), rot=rot), "kit", bone=sb))
    parts += hands(P, M["skin"], 0.97)
    parts += neck(P, M["skin"], 0.86)
    hp, hd = head(P, M, {"jaw": 0.88, "brow": 0.55, "cheeks": 1.1, "chin": 0.75, "nose": 0.72, "brow_size": 0.7, "brow_tilt": 0.1, "mouth_w": 0.9})
    parts += hp
    C, dims = HEAD_C, HEAD_DIMS
    a, b, c = dims

    def swept(u, co):
        co = co.copy()
        co.y += 0.012 * sstep(0.0, 0.9, u.y) * sstep(-0.6, 0.3, u.z)
        return co
    hair = shell("hair", C, dims, auburn, hair_keep(front=0.12, nape=-0.55, ear=-0.12), scale=(1.09, 1.07, 1.07), bump=0.01, seed=5, shape=swept)
    parts.append(piece(hair, "hair", bone="head", tris=260, jitter=0.002, seed=3))
    # The braid: from the nape over the right shoulder and down the front.
    path = [Vector((-0.02, 0.085, 1.6)), Vector((-0.06, 0.07, 1.54)), Vector((-0.1, 0.02, 1.5)), Vector((-0.105, -0.05, 1.47)),
            Vector((-0.1, -0.1, 1.41)), Vector((-0.095, -0.125, 1.33)), Vector((-0.09, -0.128, 1.25)), Vector((-0.088, -0.122, 1.18))]
    dense = []
    for i in range(len(path) - 1):
        for k in range(3):
            dense.append(path[i].lerp(path[i + 1], k / 3.0))
    dense.append(path[-1])
    sts = []
    for i, p in enumerate(dense):
        fat = 0.026 - 0.008 * i / len(dense)
        wob = Vector((0.007 * (1 if i % 2 else -1), 0, 0))
        sts.append(St(p + wob, fat * (1.0 if i % 2 else 0.72), fat * (0.9 if i % 2 else 0.68), sq=3.0))
    sts[0] = St(dense[0], 0.012, 0.012)
    sts.append(St(dense[-1] + Vector((0, 0, -0.012)), 0.006, 0.006))
    br = sweep("braid", sts, n=8, dense=2, right=X, front=FWD, mat=auburn)

    # The braid leaves the head, lies over the shoulder, and from there down swings as a
    # chain of three.
    b1 = sway("braid.1", path[3], path[5], "chest")
    b2 = sway("braid.2", path[5], path[6], b1)
    b3 = sway("braid.3", path[6], path[7] + Vector((0, 0, -0.012)), b2)

    def w_braid(co):
        k = sstep(1.47, 1.56, co.z)
        t1, t2, t3 = sstep(1.47, 1.39, co.z), sstep(1.36, 1.3, co.z), sstep(1.28, 1.22, co.z)
        return {"head": k, "chest": (1.0 - k) * (1.0 - t1), b1: t1 * (1.0 - t2), b2: t2 * (1.0 - t3), b3: t3}
    parts.append(piece(br, "braid", w=w_braid, jitter=0.0015))
    parts.append(piece(block("tie", dense[-4], (0.036, 0.036, 0.014), tartan), "braid", bone=b3))
    finish(name, P, s, parts)


def build_ewan():
    """Ewan Reid, the young one: a navy smock with its hood down, the orange straps and
    buckles of a life jacket over it, a fisherman's jumper at the neck, dark trousers in
    dark wellingtons, tousled dark hair, clean-shaven."""
    begin()
    name, s = "ewan_keeper", 0.983
    P = joints(wide=1.05, hips=1.02)
    M = common_mats(skin=(0.8, 0.59, 0.47), brows=(0.1, 0.08, 0.07))
    navy = mat("smock", (0.16, 0.185, 0.28))
    navy_d = mat("smock_dark", (0.12, 0.14, 0.22))
    cream = mat("cream", (0.8, 0.76, 0.64), 'rib', (0.58, 0.54, 0.44), pscale=30.0)
    orange = mat("orange", (0.85, 0.37, 0.1))
    black = mat("webbing", (0.07, 0.07, 0.08))
    dark = mat("dark_hair", (0.12, 0.1, 0.09))
    parts = []
    parts += trousers(P, mat("trousers", (0.13, 0.14, 0.2)), tuck=0.43, girth=1.1, seed=12)
    parts += wellies(P, mat("wellies", (0.1, 0.12, 0.15)), M["sole"], top=0.41)
    sm = coat_rows(P, [(0.785, 0.008, 0.206, 0.13, 0.138, 2.8), (0.95, 0.006, 0.194, 0.126, 0.13, 2.7),
                       (1.1, 0.006, 0.184, 0.124, 0.116, 2.6), (1.29, 0.0, 0.192, 0.132, 0.12, 2.6)], 1.08)
    wt = w_torso(P, tails=0.15, skirt=skirt_bones(sm, P, 0.785, ("smock.L", "smock.R", "smock.B")))
    parts.append(coat_body(sm, navy, P, 0.15, seed=7, w=wt))
    parts.append(piece(sm.belt("hem", 0.805, 0.04, 0.006, navy_d, out=0.001), "hem", w=wt))
    parts += sleeves(P, navy, girth=1.08, cuff=0.05, m_cuff=navy_d, seed=13)
    # The hood, down: a roll round the neck and a heap of it behind.
    roll = [St((0.0, 0.012, 1.44), 0.128, 0.118, 0.11), St((0.0, 0.016, 1.492), 0.122, 0.108, 0.122), St((0.0, 0.03, 1.545), 0.092, 0.07, 0.105),
            St((0.0, 0.04, 1.56), 0.06, 0.04, 0.075)]
    heap = ball("heap", (0, 0.135, 1.44), (0.15, 0.085, 0.12), subdiv=3)
    hood = fuse("hood", [sweep("roll", roll, n=12, dense=3), heap], 0.007, navy)
    crumple(hood, 0.007, (16.0, 16.0, 16.0), 3)
    # The heap of the hood behind the neck bounces; the roll round the neck stays put.
    hb = sway("hood", (0.0, 0.1, 1.5), (0.0, 0.19, 1.36), "chest")

    def w_hood(co):
        k = 0.85 * sstep(0.07, 0.17, co.y)
        return {"chest": 1.0 - k, hb: k}
    parts.append(piece(hood, "collar", w=w_hood, tris=240, jitter=0.002))
    rn = sweep("jumper", [St((0, 0.006, 1.47), 0.066, 0.066, 0.068), St((0, 0.003, 1.535), 0.06, 0.062, 0.064), St((0, 0.003, 1.536), 0.04, 0.04)], n=10, dense=2, mat=cream)
    parts.append(piece(rn, "trim", bone="neck", jitter=0.001))
    # The life jacket: padded orange straps over the shoulders, black webbing and buckles.
    for sx in (1, -1):
        parts.append(piece(sm.patch("lj_front", mirror([(0.036, 1.06), (0.108, 1.06), (0.128, 1.38), (0.118, 1.445), (0.05, 1.45), (0.04, 1.38)], sx), orange, out=0.006, thick=0.018, grid=0.06),
                           "trim", w=wt, jitter=0.0015))
        parts.append(piece(sm.patch("lj_back", mirror([(0.04, 1.1), (0.11, 1.1), (0.122, 1.44), (0.05, 1.445)], -sx), orange, out=0.006, thick=0.016, back=True, grid=0.06),
                           "trim", w=wt, jitter=0.0015))
        over = [sm.front(sx * 0.085, 1.44, 0.012)[0], Vector((sx * 0.086, 0.012, 1.485)), sm.back(sx * 0.085, 1.44, 0.012)[0]]
        parts.append(piece(band("lj_over", over, [Vector((0, -0.5, 1)), Z, Vector((0, 0.5, 1))], 0.07, 0.014, orange), "trim", bone="chest"))
    for z, half in ((1.3, 66), (1.13, 62)):
        angs = [(math.radians(-90 - half + 2 * half * i / 8), z) for i in range(9)]
        parts.append(piece(sm.strap("webbing", angs, 0.03, 0.006, black, out=0.024), "belt", bone=torso_bone(P, z)))
        bp, _ = sm.front(0.0, z, 0.03)
        parts.append(piece(block("buckle", bp, (0.05, 0.012, 0.042), M["steel"]), "buckle", bone=torso_bone(P, z)))
        parts.append(piece(block("buckle_in", bp + Vector((0, -0.004, 0)), (0.026, 0.012, 0.022), black), "buckle", bone=torso_bone(P, z)))
    parts.append(piece(sm.belt("waist", 1.045, 0.034, 0.008, black, out=0.004), "belt", bone="hips"))
    # The loose ends of the waist strap hang from it at the front and swing.
    for side, sx in SIDES:
        top, tn = sm.front(sx * 0.07, 1.04, 0.012)
        pts = [top + Vector((sx * 0.004 * i, -0.004 * i, -0.036 * i)) for i in range(5)]
        sb = sway("strap." + side, pts[0], pts[-1], "hips")

        def w_strap(co, top=top, sb=sb):
            k = sstep(top.z - 0.01, top.z - 0.06, co.z)
            return {"hips": 1.0 - k, sb: k}
        parts.append(piece(band("strap_end", pts, [tn] * 5, 0.026, 0.005, black), "belt", w=w_strap))
    parts += hands(P, M["skin"], 1.08)
    parts += neck(P, M["skin"], 0.97)
    hp, hd = head(P, M, {"jaw": 1.0, "brow": 0.9, "cheeks": 0.95, "chin": 1.05, "nose": 1.0, "brow_size": 1.0})
    parts += hp
    C, dims = HEAD_C, HEAD_DIMS
    a, b, c = dims
    hair = shell("hair", C, dims, dark, hair_keep(front=0.0, nape=-0.5, ear=0.0), scale=(1.09, 1.08, 1.08), bump=0.016, seed=9)
    rnd = random.Random(4)
    tufts = [hair]
    for i in range(22):
        th = rnd.uniform(0, 2 * math.pi)
        up = rnd.uniform(0.25, 1.0)
        u = Vector((math.cos(th) * math.sqrt(1 - up * up), math.sin(th) * math.sqrt(1 - up * up) * 0.9 - 0.1, up)).normalized()
        base = C + Vector((u.x * a * 1.0, u.y * b * 1.0, u.z * c * 1.0))
        tip = base + (u + Vector((rnd.uniform(-0.7, 0.7), -0.6 + rnd.uniform(-0.4, 0.4), 0.1))).normalized() * rnd.uniform(0.026, 0.042)
        tufts.append(prism("tuft", base, tip, 0.024, 0.004, 5))
    hair = fuse("hair", tufts, 0.005, dark)
    parts.append(piece(hair, "hair", bone="head", tris=380, jitter=0.002, seed=5))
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
