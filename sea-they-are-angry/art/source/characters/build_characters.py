"""Builds the game's characters in Blender: rigged, textured GLBs in art/characters/.

    blender -b -P art/source/characters/build_characters.py -- <out_dir> [name ...] [--preview]

Every character is made the same way, so they can be rebuilt and tweaked from here:

1. A body from a joint graph through the skin modifier (radius per joint), smoothed
   with subdivision. The same joints place the armature's bones.
2. Clothing by region (faces coloured by where they sit on the body), plus extra
   geometry for the detail that sells it: hems, cuffs, collars, boots, belts, hats,
   beards, noses, ears, brows.
3. Automatic weights for the body; rigid parts are bound to a single bone.
4. Procedural materials (wool, oilskin, leather, skin, hair) baked with ambient
   occlusion into one texture, so the game draws each character with one material.
5. Exported as a GLB with its skeleton and its animation clips (animate.py: walks,
   runs, tool work, get-ups, the creatures' gaits). The game plays the clips, layers a
   little code on top, and swaps the bones to physics for ragdolls.

Blender coordinates: Z up, the character faces -Y, its left is +X (bone names .L).
"""

import json
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import animate  # noqa: E402

ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
PREVIEW = "--preview" in ARGV
ARGV = [a for a in ARGV if not a.startswith("--")]
OUT = ARGV[0] if ARGV else os.path.join(os.path.dirname(__file__), "..", "..", "characters")
ONLY = ARGV[1:]
TEX = 1024


def lin(c):
    """sRGB 0-1 tuple to linear, with alpha."""
    return tuple(pow(v, 2.2) for v in c[:3]) + (1.0,)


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


def bake_modifiers(ob):
    """Apply every modifier by taking the evaluated mesh (no operator context needed)."""
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    old = ob.data
    ob.modifiers.clear()
    ob.data = me
    bpy.data.meshes.remove(old)
    return ob


def mesh_from_bmesh(name, bm):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    return link(bpy.data.objects.new(name, me))


def smooth(ob):
    for p in ob.data.polygons:
        p.use_smooth = True


# ---------------------------------------------------------------- materials

def pmat(name, c1, c2, scale=30.0, detail=6.0, lo=0.3, hi=0.7, rough=0.85, pattern=None, pscale=60.0, pstrength=0.35,
         form=1.0, grade=True):
    """A painted-looking material: two colours broken up by noise, with an optional
    pattern (knit ribs, cables, stripes, weave) darkening it. `form` paints in the
    shape the way a hand-painted texture does: raised edges lighter, creases darker.
    `grade` lightens toward the head and darkens toward the feet."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = rough
    coord = nt.nodes.new("ShaderNodeTexCoord")
    noise = nt.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = scale
    noise.inputs["Detail"].default_value = detail
    nt.links.new(coord.outputs["Object"], noise.inputs["Vector"])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = lo
    ramp.color_ramp.elements[0].color = lin(c1)
    ramp.color_ramp.elements[1].position = hi
    ramp.color_ramp.elements[1].color = lin(c2)
    nt.links.new(noise.outputs["Fac"], ramp.inputs["Fac"])
    col = ramp.outputs["Color"]
    if pattern:
        wave = nt.nodes.new("ShaderNodeTexWave")
        wave.inputs["Scale"].default_value = pscale
        wave.inputs["Distortion"].default_value = 1.5
        wave.wave_type = 'BANDS'
        wave.bands_direction = {'ribs': 'X', 'rings': 'Z', 'stripes': 'Z', 'weave': 'DIAGONAL', 'cables': 'X'}.get(pattern, 'X')
        if pattern == 'rings':
            wave.wave_profile = 'SAW'
        if pattern == 'cables':
            # Twisted cables: bands warped by a second, coarser wave up the body.
            wave.inputs["Distortion"].default_value = 6.0
            wave.inputs["Detail"].default_value = 3.0
        nt.links.new(coord.outputs["Object"], wave.inputs["Vector"])
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = 'RGBA'
        mix.blend_type = 'MULTIPLY'
        mix.inputs["Factor"].default_value = pstrength
        nt.links.new(col, mix.inputs["A"])
        nt.links.new(wave.outputs["Color"], mix.inputs["B"])
        col = mix.outputs["Result"]
    if form > 0:
        geo = nt.nodes.new("ShaderNodeNewGeometry")
        mr = nt.nodes.new("ShaderNodeMapRange")
        mr.inputs["From Min"].default_value = 0.44
        mr.inputs["From Max"].default_value = 0.56
        mr.inputs["To Min"].default_value = 1.0 - 0.32 * form
        mr.inputs["To Max"].default_value = 1.0 + 0.3 * form
        nt.links.new(geo.outputs["Pointiness"], mr.inputs["Value"])
        mul = nt.nodes.new("ShaderNodeMix")
        mul.data_type = 'RGBA'
        mul.blend_type = 'MULTIPLY'
        mul.inputs["Factor"].default_value = 1.0
        nt.links.new(col, mul.inputs["A"])
        nt.links.new(mr.outputs["Result"], mul.inputs["B"])
        col = mul.outputs["Result"]
    if grade:
        sep = nt.nodes.new("ShaderNodeSeparateXYZ")
        nt.links.new(coord.outputs["Object"], sep.inputs["Vector"])
        gr = nt.nodes.new("ShaderNodeMapRange")
        gr.inputs["From Min"].default_value = 0.0
        gr.inputs["From Max"].default_value = 1.8
        gr.inputs["To Min"].default_value = 0.72
        gr.inputs["To Max"].default_value = 1.08
        nt.links.new(sep.outputs["Z"], gr.inputs["Value"])
        g2 = nt.nodes.new("ShaderNodeMix")
        g2.data_type = 'RGBA'
        g2.blend_type = 'MULTIPLY'
        g2.inputs["Factor"].default_value = 1.0
        nt.links.new(col, g2.inputs["A"])
        nt.links.new(gr.outputs["Result"], g2.inputs["B"])
        col = g2.outputs["Result"]
    nt.links.new(col, bsdf.inputs["Base Color"])
    return m


def add_mat(ob, m):
    ob.data.materials.append(m)
    return len(ob.data.materials) - 1


def paint_regions(ob, rule, mats=None):
    """Give each face the material for the region rule(centre, normal) names: a key in
    `mats` when given, otherwise a material name."""
    slots = list(ob.data.materials)
    for p in ob.data.polygons:
        n = rule(Vector(p.center), Vector(p.normal))
        m = mats.get(n) if mats else bpy.data.materials.get(n)
        if m is not None and m in slots:
            p.material_index = slots.index(m)


# ---------------------------------------------------------------- shapes

def skin_body(name, joints, edges, root=0, levels=2):
    """A smooth organic mesh from joints [(pos, (rx, ry))] and edges between them."""
    me = bpy.data.meshes.new(name)
    me.from_pydata([j[0] for j in joints], edges, [])
    ob = link(bpy.data.objects.new(name, me))
    sk = ob.modifiers.new("skin", 'SKIN')
    sk.use_smooth_shade = True
    sk.branch_smoothing = 0.5
    for i, j in enumerate(joints):
        sv = me.skin_vertices[0].data[i]
        sv.radius = j[1]
        sv.use_root = i == root
    sub = ob.modifiers.new("sub", 'SUBSURF')
    sub.levels = levels
    sub.render_levels = levels
    return bake_modifiers(ob)


def blob(name, centre, size, segs=16, rings=10, mat=None):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=1.0)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    bmesh.ops.translate(bm, vec=Vector(centre), verts=bm.verts)
    ob = mesh_from_bmesh(name, bm)
    smooth(ob)
    if mat:
        add_mat(ob, mat)
    return ob


def ring(name, centre, r_major, r_minor, scale=(1, 1, 1), segs=24, mat=None, rot=None):
    bpy.ops.mesh.primitive_torus_add(major_radius=r_major, minor_radius=r_minor, major_segments=segs, minor_segments=8)
    ob = bpy.context.active_object
    ob.name = name
    ob.scale = scale
    if rot:
        ob.rotation_euler = rot
    ob.location = centre
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    smooth(ob)
    if mat:
        add_mat(ob, mat)
    return ob


def tube(name, a, b, r1, r2, segs=16, mat=None, caps=True):
    """A tapered cylinder from point a to point b."""
    a, b = Vector(a), Vector(b)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=caps, cap_tris=False, segments=segs, radius1=r1, radius2=r2, depth=(b - a).length)
    d = (b - a).normalized()
    rot = Vector((0, 0, 1)).rotation_difference(d).to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=Matrix.Translation((a + b) / 2) @ rot, verts=bm.verts)
    ob = mesh_from_bmesh(name, bm)
    smooth(ob)
    if mat:
        add_mat(ob, mat)
    return ob


def box(name, centre, size, mat=None, bevel=0.01, rot=(0, 0, 0)):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    if bevel > 0:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=2, affect='EDGES')
    from mathutils import Euler
    bmesh.ops.rotate(bm, verts=bm.verts, cent=Vector((0, 0, 0)), matrix=Euler(rot).to_matrix())
    bmesh.ops.translate(bm, vec=Vector(centre), verts=bm.verts)
    ob = mesh_from_bmesh(name, bm)
    if mat:
        add_mat(ob, mat)
    return ob


def dome(name, centre, size, cut=0.0, mat=None, segs=20, rings=12):
    """The top part of an ellipsoid above `cut` (in unit-sphere z), e.g. a cap crown."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=1.0)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < cut - 1e-4], context='VERTS')
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    bmesh.ops.translate(bm, vec=Vector(centre), verts=bm.verts)
    ob = mesh_from_bmesh(name, bm)
    smooth(ob)
    if mat:
        add_mat(ob, mat)
    return ob


def roughen(ob, strength=0.01, scale=0.05, seed=0):
    """Lumpy, hand-made surfaces: a noise displacement along the normals."""
    tex = bpy.data.textures.new(ob.name + "_n", 'CLOUDS')
    tex.noise_scale = scale
    tex.noise_depth = 2
    d = ob.modifiers.new("disp", 'DISPLACE')
    d.texture = tex
    d.strength = strength
    d.mid_level = 0.5
    return bake_modifiers(ob)


def subdivide(ob, levels=1):
    s = ob.modifiers.new("sub", 'SUBSURF')
    s.levels = levels
    s.render_levels = levels
    return bake_modifiers(ob)


# ---------------------------------------------------------------- the humanoid rig

def humanoid_joints(p, skip=()):
    """Joint graph for a humanoid from a proportions dict. Returns (joints, edges,
    named positions for the armature)."""
    H = p.get("height", 1.0)
    W = p.get("width", 1.0)
    G = p.get("girth", 1.0)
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
    r = p.get("r", {})

    def R(name, default):
        v = r.get(name, default)
        if isinstance(v, (int, float)):
            v = (v, v)
        return (v[0] * G if name in ("hips", "spine", "chest", "upper") else v[0], v[1] * G if name in ("hips", "spine", "chest", "upper") else v[1])

    order = ["hips", "spine", "chest", "upper", "neck", "head_low", "head_mid", "head_top"]
    radii = {
        "hips": R("hips", (0.165, 0.125)), "spine": R("spine", (0.165, 0.118)), "chest": R("chest", (0.2, 0.135)),
        "upper": R("upper", (0.19, 0.118)), "neck": R("neck", 0.06), "head_low": R("head_low", (0.078 * hs, 0.086 * hs)),
        "head_mid": R("head_mid", (0.092 * hs, 0.104 * hs)), "head_top": R("head_top", (0.068 * hs, 0.075 * hs)),
    }
    limb = {
        "shoulder": R("shoulder", 0.074), "elbow": R("elbow", 0.055), "wrist": R("wrist", 0.042),
        "hand": R("hand", (0.052, 0.03)), "fingers": R("fingers", (0.045, 0.024)), "thumb": R("thumb", 0.021),
        "hip": R("hip", 0.106), "knee": R("knee", 0.076), "ankle": R("ankle", 0.054), "toe": R("toe", (0.05, 0.038)),
    }
    names = [n for n in order if n not in skip]
    for side in ("L", "R"):
        for k in ("shoulder", "elbow", "wrist", "hand", "fingers", "thumb", "hip", "knee", "ankle", "toe"):
            names.append(k + "." + side)
    idx = {n: i for i, n in enumerate(names)}
    joints = []
    for n in names:
        base = n.split(".")[0]
        joints.append((P[n], radii[n] if n in radii else limb[base]))
    E = [("hips", "spine"), ("spine", "chest"), ("chest", "upper"), ("upper", "neck"), ("neck", "head_low"),
         ("head_low", "head_mid"), ("head_mid", "head_top")]
    for side in ("L", "R"):
        s = "." + side
        E += [("upper", "shoulder" + s), ("shoulder" + s, "elbow" + s), ("elbow" + s, "wrist" + s),
              ("wrist" + s, "hand" + s), ("hand" + s, "fingers" + s), ("wrist" + s, "thumb" + s),
              ("hips", "hip" + s), ("hip" + s, "knee" + s), ("knee" + s, "ankle" + s), ("ankle" + s, "toe" + s)]
    edges = [(idx[a], idx[b]) for a, b in E if a in idx and b in idx]
    return joints, edges, P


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


def bind_rigid(ob, bone):
    vg = ob.vertex_groups.new(name=bone)
    vg.add(list(range(len(ob.data.vertices))), 1.0, 'REPLACE')


def join_into(body, parts):
    activate(body, parts)
    bpy.ops.object.join()
    return body


# ---------------------------------------------------------------- baking and export

def bake_textures(ob, size=TEX):
    """Unwrap, bake the procedural colours and ambient occlusion into one image, and
    swap every material for one textured material."""
    activate(ob)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.006)
    bpy.ops.object.mode_set(mode='OBJECT')
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    sc.cycles.samples = 24
    sc.render.bake.margin = 6
    col = bpy.data.images.new(ob.name + "_col", size, size)
    ao = bpy.data.images.new(ob.name + "_ao", size, size)
    # The armature would pose the mesh during the bake; it is at rest, so that's fine.
    for img, kind in ((col, 'DIFFUSE'), (ao, 'AO')):
        for m in ob.data.materials:
            nt = m.node_tree
            node = nt.nodes.get("_bake") or nt.nodes.new("ShaderNodeTexImage")
            node.name = "_bake"
            node.image = img
            nt.nodes.active = node
        if kind == 'DIFFUSE':
            bpy.ops.object.bake(type='DIFFUSE', pass_filter={'COLOR'}, use_clear=True)
        else:
            sc.world = sc.world or bpy.data.worlds.new("w")
            bpy.ops.object.bake(type='AO', use_clear=True)
    c = np.array(col.pixels[:]).reshape(-1, 4)
    a = np.array(ao.pixels[:]).reshape(-1, 4)
    occl = 0.45 + 0.55 * np.clip(a[:, :1], 0.0, 1.0)
    c[:, :3] *= occl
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
    """Remember a point (eyes, mouth) for the game, which puts glows and effects there.
    Written in the game's model space: +Y up, the character faces -Z, its left is -X."""
    MARKERS[key] = [-p[0], p[2], p[1]]


def export(name, rig, body):
    os.makedirs(OUT, exist_ok=True)
    if MARKERS:
        with open(os.path.join(OUT, name + ".json"), "w") as f:
            json.dump(MARKERS, f, indent=1)
        MARKERS.clear()
    # The animation clips (animate.py), solved on this character's own skeleton.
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
    print("EXPORTED", path, len(body.data.polygons), "faces")
    return path


def preview(name, objs, height=1.8):
    """A Cycles render of the character, front three-quarter, for checking by eye."""
    sc = bpy.context.scene
    cam = link(bpy.data.objects.new("cam", bpy.data.cameras.new("cam")))
    cam.data.lens = 60
    # Frame the whole model: its bounds decide the distance.
    pts = [objs[0].matrix_world @ Vector(c) for c in objs[0].bound_box]
    size = max(max(p[i] for p in pts) - min(p[i] for p in pts) for i in range(3))
    mid = sum(pts, Vector()) / len(pts)
    d = max(height, size) * 1.9
    cam.location = mid + Vector((d * 0.55, -d, d * 0.35))
    direction = mid - cam.location
    cam.rotation_euler = direction.to_track_quat('-Z', 'Y').to_euler()
    sc.camera = cam
    sun = link(bpy.data.objects.new("sun", bpy.data.lights.new("sun", 'SUN')))
    sun.data.energy = 3.5
    sun.rotation_euler = (math.radians(50), 0, math.radians(30))
    fill = link(bpy.data.objects.new("fill", bpy.data.lights.new("fill", 'SUN')))
    fill.data.energy = 0.8
    fill.rotation_euler = (math.radians(70), 0, math.radians(-140))
    w = sc.world or bpy.data.worlds.new("w")
    sc.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs["Color"].default_value = (0.35, 0.4, 0.45, 1)
    w.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.6
    sc.render.engine = 'CYCLES'
    sc.cycles.samples = 32
    sc.render.resolution_x = 640
    sc.render.resolution_y = 800
    sc.render.film_transparent = False
    sc.render.filepath = os.path.join(OUT, "preview_" + name + ".png")
    bpy.ops.render.render(write_still=True)
    print("PREVIEW", sc.render.filepath)
    # And a close-up of the head and shoulders.
    head = Vector((0, 0, height * 0.86))
    cam.data.lens = 85
    cam.location = head + Vector((0.45, -1.05, 0.08))
    cam.rotation_euler = (head - cam.location).to_track_quat('-Z', 'Y').to_euler()
    sc.render.resolution_x = 640
    sc.render.resolution_y = 640
    sc.render.filepath = os.path.join(OUT, "preview_" + name + "_head.png")
    bpy.ops.render.render(write_still=True)


# ---------------------------------------------------------------- keepers

KNIT_NAVY = ((0.10, 0.13, 0.22), (0.17, 0.21, 0.33))
SKIN = ((0.66, 0.45, 0.36), (0.80, 0.58, 0.47))


def gauss(d, r):
    return math.exp(-(d / r) ** 2)


def seg_dist(c, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (c - a).dot(ab) / max(ab.length_squared, 1e-9)))
    return (c - (a + ab * t)).length, t


def is_hand(c, P, margin=0.0):
    """True on the hand: near the wrist-to-fingers line, past the wrist."""
    for side in ("L", "R"):
        w, f = P["wrist." + side], P["fingers." + side]
        d, t = seg_dist(c, w, f + (f - w) * 0.3)
        if t > -0.12 + margin and d < 0.09:
            return True
    return False


# ---------------------------------------------------------------- heads

def sculpt_head(name, C, dims, mat, look):
    """A head from a dense sphere pushed into shape: a jaw that narrows to the chin, a
    heavy brow, sunken eye sockets, cheekbones, a full cranium. `look` tunes it:
    jaw (width), chin, brow, cheeks, gaunt (hollow cheeks, for the drowned)."""
    a, b, c = dims
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=36, v_segments=26, radius=1.0)
    jaw = look.get("jaw", 1.0)
    chin = look.get("chin", 1.0)
    brow = look.get("brow", 1.0)
    cheeks = look.get("cheeks", 1.0)
    gaunt = look.get("gaunt", 0.0)
    for v in bm.verts:
        u = v.co.copy()
        x, y, z = u.x * a, u.y * b, u.z * c
        front = max(0.0, -u.y)
        # The lower head narrows to the jaw, and to the neck at the back.
        if u.z < 0:
            x *= 1.0 - (0.22 / jaw) * (-u.z)
            if u.y > 0:
                y *= 1.0 - 0.38 * (-u.z)
        # Jaw corners and chin pushed forward and down.
        y -= 0.016 * chin * front * gauss(u.z + 0.75, 0.3) * gauss(u.x, 0.45)
        z -= 0.012 * chin * front * gauss(u.z + 0.85, 0.25) * gauss(u.x, 0.5)
        # Flatter face, fuller cranium behind.
        y += 0.012 * front * gauss(u.z - 0.1, 0.6)
        y += 0.012 * max(0.0, u.y) * max(0.0, u.z)
        # Heavy brow ridge, eye sockets under it.
        y -= 0.016 * brow * front * gauss(u.z - 0.28, 0.12) * gauss(abs(u.x) - 0.3, 0.32)
        for s in (-1, 1):
            d = math.hypot(u.x - s * 0.36, u.z - 0.12)
            y += 0.014 * front * gauss(d, 0.17)
            # Cheekbones out to the side and forward.
            d2 = math.hypot(u.x - s * 0.55, u.z + 0.12)
            x += s * 0.008 * cheeks * gauss(d2, 0.22) * (0.5 + front)
            y -= 0.006 * cheeks * front * gauss(d2, 0.2)
            if gaunt > 0:
                d3 = math.hypot(u.x - s * 0.5, u.z + 0.4)
                x -= s * 0.012 * gaunt * gauss(d3, 0.25)
        v.co = Vector((x, y, z)) + Vector(C)
    ob = mesh_from_bmesh(name, bm)
    smooth(ob)
    add_mat(ob, mat)
    return ob


def head_parts(C, dims, mats, look):
    """Nose, eyes with lids, ears and brows for a sculpted head (all bound to the head)."""
    a, b, c = dims
    C = Vector(C)
    parts = []
    nose = look.get("nose", 1.0)
    # Nose: bridge from between the brows to a fleshy tip, with nostril wings.
    nj = [(C + Vector((0, -b * 0.92, c * 0.12)), (0.011 * nose, 0.012 * nose)),
          (C + Vector((0, -b * 1.08, -c * 0.12)), (0.017 * nose, 0.018 * nose)),
          (C + Vector((0, -b * 1.12, -c * 0.24)), (0.021 * nose, 0.02 * nose))]
    n = skin_body("nose", nj, [(0, 1), (1, 2)], levels=2)
    add_mat(n, mats["skin"])
    parts.append(n)
    for s in (-1, 1):
        parts.append(blob("nostril", C + Vector((s * 0.016 * nose, -b * 1.03, -c * 0.27)), (0.012, 0.012, 0.01), 10, 6, mats["skin"]))
        # Small, deep-set eyes under heavy lids.
        e = C + Vector((s * a * 0.4, -b * 0.76, c * 0.1))
        mark("eye." + ("L" if s > 0 else "R"), e + Vector((0, -0.012, 0)))
        parts.append(blob("eye", e, (0.0135, 0.009, 0.0105), 12, 8, mats["eye_white"]))
        parts.append(blob("iris", e + Vector((0, -0.0072, 0)), (0.0072, 0.004, 0.0072), 10, 6, mats["iris"]))
        lid = dome("lid", e + Vector((0, -0.0015, 0.001)), (0.0165, 0.0125, 0.0135), cut=-0.05, mat=mats["skin"], segs=12, rings=8)
        parts.append(lid)
        if look.get("brows"):
            bw = look.get("brow_size", 1.0)
            inner = C + Vector((s * a * 0.16, -b * 0.95, c * 0.24))
            outer = C + Vector((s * a * 0.62, -b * 0.8, c * 0.27))
            brow = skin_body("brow", [(inner, (0.009 * bw, 0.007 * bw)), (outer, (0.006 * bw, 0.005 * bw))], [(0, 1)], levels=1)
            add_mat(brow, mats[look["brows"]])
            parts.append(roughen(brow, 0.002, 0.006))
        # Ears: a flattened shell with a rim.
        ear = blob("ear", C + Vector((s * a * 0.98, b * 0.05, c * 0.0)), (0.012, 0.03, 0.04), 12, 8, mats["skin"])
        parts.append(ear)
    for o in parts:
        bind_rigid(o, "head")
    return parts


def beard(C, dims, mat, kind="full", seed=1):
    """A chunky beard: a mass on the jaw with clumps hanging from it, and a moustache."""
    import random
    rnd = random.Random(seed)
    a, b, c = dims
    C = Vector(C)
    parts = []
    if kind in ("full", "long"):
        drop = 0.16 if kind == "long" else 0.1
        bj = [(C + Vector((0, -b * 0.5, -c * 0.45)), (a * 0.95, b * 0.55)),
              (C + Vector((0, -b * 0.82, -c * 0.85)), (a * 0.72, 0.05)),
              (C + Vector((0, -b * 0.85, -c * 0.85 - drop)), (a * 0.38, 0.032))]
        mass = skin_body("beard", bj, [(0, 1), (1, 2)], levels=2)
        parts.append(roughen(mass, 0.008, 0.025))
        for i in range(11):
            ang = -1.1 + 2.2 * i / 10.0
            top = C + Vector((math.sin(ang) * a * 0.66, -b * (0.6 + 0.3 * math.cos(ang)), -c * (0.72 + 0.1 * math.cos(ang))))
            bot = top + Vector((math.sin(ang) * 0.012, -0.012 * math.cos(ang), -(drop * 0.75 + rnd.uniform(0.0, 0.04))))
            parts.append(roughen(tube("clump", top, bot, 0.02, 0.004, 8), 0.003, 0.008))
    if kind == "short":
        bj = [(C + Vector((0, -b * 0.55, -c * 0.5)), (a * 0.98, b * 0.5)), (C + Vector((0, -b * 0.8, -c * 0.85)), (a * 0.6, 0.04))]
        parts.append(roughen(skin_body("beard", bj, [(0, 1)], levels=2), 0.006, 0.02))
    if kind != "none":
        for s in (-1, 1):
            m0 = C + Vector((s * 0.006, -b * 1.02, -c * 0.38))
            m1 = C + Vector((s * a * 0.55, -b * 0.85, -c * 0.52))
            parts.append(roughen(tube("tache", m0, m1, 0.017, 0.008, 8), 0.003, 0.01))
            # Sideburns down to the jaw.
            sb = skin_body("sideburn", [(C + Vector((s * a * 0.9, -b * 0.15, c * 0.12)), (0.012, 0.016)),
                                        (C + Vector((s * a * 0.78, -b * 0.42, -c * 0.42)), (0.018, 0.022))], [(0, 1)], levels=2)
            parts.append(roughen(sb, 0.003, 0.01))
    for o in parts:
        if not o.data.materials:
            add_mat(o, mat)
        bind_rigid(o, "head")
    return parts


def hair_back(C, dims, mat, low=-0.45, top=0.25):
    """Hair round the back and sides under a hat."""
    a, b, c = dims
    h = dome("hair", Vector(C) + Vector((0, 0.006, 0.0)), (a * 1.06, b * 1.05, c * 1.04), cut=low, mat=mat, segs=24, rings=14)
    # Only the back and sides, and only below the hat: drop the face and the crown.
    bm = bmesh.new()
    bm.from_mesh(h.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if (v.co - Vector(C)).y < -b * 0.25 or (v.co - Vector(C)).z > c * top], context='VERTS')
    bm.to_mesh(h.data)
    bm.free()
    h = roughen(h, 0.006, 0.02)
    bind_rigid(h, "head")
    return h


# ---------------------------------------------------------------- keepers

def keeper_body(name, p, mats, region):
    joints, edges, P = humanoid_joints(p, skip=("head_low", "head_mid", "head_top"))
    body = skin_body(name, joints, edges)
    for m in mats.values():
        add_mat(body, m)
    paint_regions(body, lambda c, n: region(c, n, P), mats)
    return body, P


def head_frame(P, hs):
    """Centre and half-sizes of the sculpted head on top of the neck."""
    C = P["head_low"] + Vector((0, 0.006, 0.075 * hs))
    return C, (0.083 * hs, 0.1 * hs, 0.118 * hs)


def boots(P, mats, side, top=0.26):
    a = P["ankle." + side]
    t = P["toe." + side]
    parts = []
    # A rubber sea boot: a shaft, a rolled top and a broad toe on a thick sole.
    parts.append(tube("boot", a + Vector((0, 0.008, -0.05)), a + Vector((0, 0.004, top)), 0.066, 0.072, 18, mats["boots"]))
    parts.append(ring("boot_top", a + Vector((0, 0.004, top)), 0.072, 0.014, mat=mats["boots"]))
    toe = skin_body("toe", [(a + Vector((0, 0.01, -0.04)), (0.062, 0.07)), (Vector((t.x, t.y - 0.02, 0.05)), (0.055, 0.045))], [(0, 1)], levels=2)
    add_mat(toe, mats["boots"])
    parts.append(toe)
    sole = box("sole", (a.x, (a.y + t.y) * 0.5 - 0.02, 0.016), (0.112, 0.3, 0.032), mats["sole"], 0.012)
    parts.append(sole)
    for o in parts[:2]:
        bind_rigid(o, "shin." + side)
    for o in parts[2:]:
        bind_rigid(o, "foot." + side)
    return parts


def keeper_mats(jumper, trousers, extra=None):
    m = {
        "jumper": jumper,
        "trousers": trousers,
        "boots": pmat("boots", (0.05, 0.05, 0.05), (0.13, 0.12, 0.11), scale=18, rough=0.35, form=1.4),
        "sole": pmat("sole", (0.03, 0.03, 0.03), (0.07, 0.07, 0.07), scale=30, rough=0.6),
        "skin": pmat("skin", *SKIN, scale=22, lo=0.35, hi=0.75, form=1.3),
        "eye_white": pmat("eye_white", (0.8, 0.78, 0.72), (0.9, 0.88, 0.82), rough=0.2, form=0.0, grade=False),
        "iris": pmat("iris", (0.08, 0.12, 0.16), (0.16, 0.24, 0.3), rough=0.15, form=0.0, grade=False),
        "leather": pmat("leather", (0.22, 0.13, 0.07), (0.36, 0.22, 0.12), scale=25, rough=0.5, form=1.5),
        "brass": pmat("brass", (0.55, 0.42, 0.18), (0.8, 0.66, 0.3), scale=40, rough=0.3, form=1.5),
    }
    m.update(extra or {})
    return m


def is_forearm(c, P):
    for side in ("L", "R"):
        d, t = seg_dist(c, P["elbow." + side], P["wrist." + side])
        if t > 0.12 and d < 0.085:
            return True
    return False


def keeper_region(rolled=False, coat=False):
    def region(c, n, P):
        if is_hand(c, P):
            return "skin"
        if rolled and is_forearm(c, P):
            return "skin"
        if c.z > P["neck"].z - 0.02 and abs(c.x) < 0.1:
            return "skin"
        if c.z < 0.3 and abs(c.x) < 0.22:
            return "boots"
        if c.z < P["hips"].z - 0.02 and abs(c.x) < 0.25:
            return "trousers"
        return "jumper"
    return region


def finish(name, body, rig, parts):
    body = join_into(body, parts)
    smooth(body)
    bake_textures(body)
    export(name, rig, body)
    if PREVIEW:
        preview(name, [body])


def build_callum():
    """Callum MacLeod, principal keeper: navy cable-knit gansey, dark oilskin trousers,
    sea boots, a big grey-shot beard and a rolled red wool watch cap."""
    name = "callum_keeper"
    hs = 1.15
    p = {"height": 1.0, "width": 1.08, "girth": 1.08, "head": hs}
    mats = keeper_mats(
        pmat("jumper", *KNIT_NAVY, scale=60, pattern='cables', pscale=55, pstrength=0.5, form=1.6),
        pmat("trousers", (0.13, 0.12, 0.10), (0.22, 0.2, 0.17), scale=25, pattern='weave', pscale=90, pstrength=0.25, rough=0.5, form=1.4),
        {
            "beard": pmat("beard", (0.3, 0.28, 0.26), (0.66, 0.64, 0.6), scale=120, detail=8, lo=0.25, hi=0.8, pattern='stripes', pscale=220, pstrength=0.35, form=1.8),
            "hair": pmat("hair", (0.3, 0.28, 0.26), (0.55, 0.53, 0.5), scale=120, detail=8, pattern='stripes', pscale=200, pstrength=0.35, form=1.6),
            "cap": pmat("cap", (0.42, 0.09, 0.07), (0.62, 0.16, 0.12), scale=60, pattern='ribs', pscale=160, pstrength=0.45, form=1.6),
        })
    body, P = keeper_body(name, p, mats, keeper_region(None))
    rig = make_armature(name, P, HUMANOID_BONES)
    bind_auto(body, rig)
    C, dims = head_frame(P, hs)
    head = sculpt_head("head", C, dims, mats["skin"], {"jaw": 1.1, "brow": 1.2, "cheeks": 1.0, "chin": 1.0})
    bind_rigid(head, "head")
    parts = [head] + head_parts(C, dims, mats, {"nose": 1.15, "brows": "beard"})
    parts += beard(C, dims, mats["beard"], "full", seed=3)
    parts.append(hair_back(C, dims, mats["hair"], low=-0.35))
    a, b, c = dims
    crown = dome("cap", Vector(C) + Vector((0, 0.008, c * 0.28)), (a * 1.14, b * 1.1, c * 0.95), cut=0.0, mat=mats["cap"])
    crown = roughen(crown, 0.004, 0.02)
    brim = ring("brim", Vector(C) + Vector((0, 0.008, c * 0.36)), a * 1.1, 0.024, (1.0, b / a, 1.0), mat=mats["cap"])
    for o in (crown, brim):
        bind_rigid(o, "head")
    parts += [crown, brim]
    # Gansey: rib at the hem and cuffs, a turned-down roll collar, a yoke seam.
    hem = ring("hem", P["hips"] + Vector((0, 0.0, 0.025)), 0.172, 0.024, (1.02, 0.78, 1.0), mat=mats["jumper"])
    collar = ring("collar", P["neck"] + Vector((0, 0.004, 0.0)), 0.066, 0.026, mat=mats["jumper"])
    bind_rigid(hem, "hips")
    bind_rigid(collar, "neck")
    parts += [hem, collar]
    for s, side in ((1, "L"), (-1, "R")):
        w, e = P["wrist." + side], P["elbow." + side]
        d = (e - w).normalized()
        cuff = tube("cuff", w + d * 0.0, w + d * 0.055, 0.05, 0.054, 14, mats["jumper"])
        bind_rigid(cuff, "forearm." + side)
        parts.append(cuff)
        parts += boots(P, mats, side)
    belt = ring("belt", P["hips"] + Vector((0, 0.0, -0.03)), 0.168, 0.02, (1.02, 0.76, 0.7), mat=mats["leather"])
    buckle = box("buckle", P["hips"] + Vector((0, -0.132, -0.03)), (0.05, 0.012, 0.04), mats["brass"], 0.004)
    knife = box("sheath", P["hips"] + Vector((-0.15, -0.06, -0.09)), (0.03, 0.02, 0.15), mats["leather"], 0.008)
    for o in (belt, buckle, knife):
        bind_rigid(o, "hips")
    parts += [belt, buckle, knife]
    finish(name, body, rig, parts)


def skirt(name, P, top, bottom, r_top, r_bot, mat, depth=0.8):
    """A coat skirt from the waist down: each side follows its thigh more toward the hem."""
    a = Vector((0, 0.01, top))
    b = Vector((0, 0.02, bottom))
    ob = tube(name, a, b, r_top, r_bot, 24, mat, caps=False)
    for v in ob.data.vertices:
        v.co.y *= depth
    ob.data.update()
    hips = ob.vertex_groups.new(name="hips")
    tl = ob.vertex_groups.new(name="thigh.L")
    tr = ob.vertex_groups.new(name="thigh.R")
    for v in ob.data.vertices:
        k = max(0.0, min(1.0, (top - v.co.z) / max(top - bottom, 0.01))) * 0.75
        side = max(-1.0, min(1.0, v.co.x / 0.08))
        hips.add([v.index], 1.0 - k, 'REPLACE')
        if side > 0:
            tl.add([v.index], k * side, 'REPLACE')
            hips.add([v.index], 1.0 - k * side, 'REPLACE')
        elif side < 0:
            tr.add([v.index], k * -side, 'REPLACE')
            hips.add([v.index], 1.0 - k * -side, 'REPLACE')
    return ob


def cuffs(P, mats, key, r=0.05, at_elbow=False):
    parts = []
    for side in ("L", "R"):
        w, e = P["wrist." + side], P["elbow." + side]
        d = (e - w).normalized()
        if at_elbow:
            cuff = tube("cuff", e - d * 0.02, e + d * 0.04, r + 0.008, r + 0.01, 14, mats[key])
            bind_rigid(cuff, "upper_arm." + side)
        else:
            cuff = tube("cuff", w, w + d * 0.055, r, r + 0.004, 14, mats[key])
            bind_rigid(cuff, "forearm." + side)
        parts.append(cuff)
    return parts


def build_hamish():
    """Hamish Fraser, engineer: stocky, in a blue-grey boiler suit with the sleeves rolled
    to the elbow, a tweed flat cap, a short dark beard and a big moustache."""
    name = "hamish_keeper"
    hs = 1.13
    p = {"height": 0.97, "width": 1.14, "girth": 1.2, "head": hs, "arms": 0.97}
    suit = pmat("suit", (0.22, 0.27, 0.32), (0.32, 0.38, 0.43), scale=35, pattern='weave', pscale=110, pstrength=0.2, rough=0.7, form=1.5)
    mats = keeper_mats(suit, suit, {
        "beard": pmat("beard", (0.08, 0.06, 0.05), (0.2, 0.15, 0.11), scale=120, detail=8, pattern='stripes', pscale=220, pstrength=0.35, form=1.8),
        "tweed": pmat("tweed", (0.28, 0.24, 0.17), (0.42, 0.36, 0.26), scale=90, detail=8, pattern='weave', pscale=140, pstrength=0.35, form=1.4),
        "oil": pmat("oil", (0.12, 0.12, 0.13), (0.3, 0.3, 0.32), scale=40, rough=0.3, form=1.6),
    })
    mats["skin"] = pmat("skin", (0.7, 0.47, 0.37), (0.84, 0.6, 0.48), scale=22, lo=0.35, hi=0.75, form=1.3)
    body, P = keeper_body(name, p, mats, keeper_region(rolled=True))
    rig = make_armature(name, P, HUMANOID_BONES)
    bind_auto(body, rig)
    C, dims = head_frame(P, hs)
    a, b, c = dims
    head = sculpt_head("head", C, dims, mats["skin"], {"jaw": 1.3, "brow": 1.0, "cheeks": 1.3, "chin": 0.8})
    bind_rigid(head, "head")
    parts = [head] + head_parts(C, dims, mats, {"nose": 1.3, "brows": "beard"})
    parts += beard(C, dims, mats["beard"], "short", seed=5)
    parts.append(hair_back(C, dims, mats["beard"], low=-0.3))
    # Flat cap: a squashed crown leaning forward over a stiff peak.
    crown = blob("cap", Vector(C) + Vector((0, -0.008, c * 0.6)), (a * 1.2, b * 1.22, c * 0.5), 24, 12, mats["tweed"])
    crown = roughen(crown, 0.003, 0.02)
    peak = box("peak", Vector(C) + Vector((0, -b * 1.05, c * 0.46)), (a * 1.6, 0.07, 0.012), mats["tweed"], 0.006, rot=(0.18, 0, 0))
    for o in (crown, peak):
        bind_rigid(o, "head")
    parts += [crown, peak]
    # Boiler suit: a collar, chest pockets, sleeves rolled to the elbow, a work belt.
    collar = ring("collar", P["neck"] + Vector((0, 0.006, -0.01)), 0.072, 0.02, mat=mats["jumper"])
    bind_rigid(collar, "neck")
    parts.append(collar)
    for s in (1, -1):
        pk = box("pocket", P["chest"] + Vector((s * 0.09, -0.142, 0.06)), (0.075, 0.012, 0.085), mats["jumper"], 0.003)
        flap = box("flap", P["chest"] + Vector((s * 0.09, -0.15, 0.1)), (0.08, 0.012, 0.025), mats["jumper"], 0.003)
        for o in (pk, flap):
            bind_rigid(o, "chest")
            parts.append(o)
    parts += cuffs(P, mats, "jumper", 0.058, at_elbow=True)
    for side in ("L", "R"):
        parts += boots(P, mats, side, top=0.2)
    belt = ring("belt", P["hips"] + Vector((0, 0.0, -0.02)), 0.18, 0.022, (1.02, 0.76, 0.7), mat=mats["leather"])
    buckle = box("buckle", P["hips"] + Vector((0, -0.142, -0.02)), (0.055, 0.012, 0.045), mats["brass"], 0.004)
    spanner = box("spanner", P["hips"] + Vector((0.17, -0.07, -0.1)), (0.02, 0.012, 0.2), mats["oil"], 0.004)
    rag = box("rag", P["hips"] + Vector((-0.16, 0.06, -0.1)), (0.05, 0.02, 0.14), mats["tweed"], 0.01)
    for o in (belt, buckle, spanner, rag):
        bind_rigid(o, "hips")
    parts += [belt, buckle, spanner, rag]
    finish(name, body, rig, parts)


def build_mairi():
    """Mairi Campbell, gardener and runner: lighter build, auburn hair in a bun and a
    long braid, a green waxed jacket over a cream jumper, cord trousers, green wellies."""
    name = "mairi_keeper"
    hs = 1.1
    p = {"height": 0.96, "width": 0.98, "girth": 0.95, "head": hs, "arms": 0.96}
    jacket = pmat("jacket", (0.14, 0.2, 0.13), (0.24, 0.3, 0.18), scale=28, rough=0.45, form=1.6)
    cords = pmat("cords", (0.3, 0.2, 0.12), (0.42, 0.3, 0.18), scale=30, pattern='ribs', pscale=260, pstrength=0.3, form=1.4)
    mats = keeper_mats(jacket, cords, {
        "hair": pmat("hair", (0.36, 0.13, 0.06), (0.62, 0.27, 0.12), scale=120, detail=8, pattern='stripes', pscale=220, pstrength=0.4, form=1.8),
        "cream": pmat("cream", (0.72, 0.68, 0.58), (0.86, 0.82, 0.72), scale=60, pattern='ribs', pscale=160, pstrength=0.3, form=1.4),
    })
    mats["boots"] = pmat("boots", (0.06, 0.16, 0.08), (0.12, 0.26, 0.14), scale=18, rough=0.35, form=1.4)
    mats["skin"] = pmat("skin", (0.74, 0.55, 0.45), (0.88, 0.68, 0.57), scale=22, lo=0.35, hi=0.75, form=1.2)
    body, P = keeper_body(name, p, mats, keeper_region())
    rig = make_armature(name, P, HUMANOID_BONES)
    bind_auto(body, rig)
    C, dims = head_frame(P, hs)
    a, b, c = dims
    head = sculpt_head("head", C, dims, mats["skin"], {"jaw": 0.85, "brow": 0.6, "cheeks": 1.1, "chin": 0.7})
    bind_rigid(head, "head")
    parts = [head] + head_parts(C, dims, mats, {"nose": 0.9, "brows": "hair", "brow_size": 0.7})
    # Hair: a full cap of hair with a side parting, a bun and a braid down the back.
    hair = dome("hair", Vector(C) + Vector((0, 0.006, -c * 0.02)), (a * 1.08, b * 1.07, c * 1.07), cut=-0.35, mat=mats["hair"], segs=28, rings=16)
    bm = bmesh.new()
    bm.from_mesh(hair.data)
    # Off the face: a hairline high on the forehead, swept back at the temples.
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if (v.co - Vector(C)).y < -b * 0.5 and (v.co - Vector(C)).z < c * 0.5], context='VERTS')
    bm.to_mesh(hair.data)
    bm.free()
    hair = roughen(hair, 0.005, 0.02)
    bun = roughen(blob("bun", Vector(C) + Vector((0, b * 0.95, c * 0.25)), (0.05, 0.045, 0.05), 14, 10, mats["hair"]), 0.004, 0.015)
    parts += [hair, bun]
    for k in range(7):
        seg = blob("braid", Vector(C) + Vector((0.006 * (-1) ** k, b * 1.02 + 0.012 * k, -c * 0.25 - 0.042 * k)), (0.03 - 0.002 * k, 0.026, 0.032), 10, 8, mats["hair"])
        parts.append(seg)
    for o in [hair, bun] + parts[-7:]:
        bind_rigid(o, "head")
    # Jumper roll neck under the jacket, the jacket's collar, pockets and cuffs.
    neck = ring("rollneck", P["neck"] + Vector((0, 0.004, 0.0)), 0.062, 0.028, mat=mats["cream"])
    bind_rigid(neck, "neck")
    jcollar = ring("jcollar", P["neck"] + Vector((0, 0.01, -0.035)), 0.088, 0.02, (1.0, 1.0, 1.0), mat=mats["jumper"])
    bind_rigid(jcollar, "chest")
    parts += [neck, jcollar]
    hem = skirt("jskirt", P, P["hips"].z + 0.02, P["hips"].z - 0.17, 0.175, 0.19, mats["jumper"], depth=0.78)
    parts.append(hem)
    for s in (1, -1):
        pk = box("pocket", P["hips"] + Vector((s * 0.12, -0.14, -0.07)), (0.09, 0.03, 0.08), mats["jumper"], 0.01)
        bind_rigid(pk, "hips")
        parts.append(pk)
    parts += cuffs(P, mats, "cream", 0.046)
    for side in ("L", "R"):
        parts += boots(P, mats, side, top=0.3)
    finish(name, body, rig, parts)


def build_ewan():
    """Ewan Reid, frontline: tall and young, a yellow oilskin coat to the knee buttoned
    up, a sou'wester, dark stubble."""
    name = "ewan_keeper"
    hs = 1.12
    p = {"height": 1.04, "width": 1.06, "girth": 1.02, "head": hs}
    oilskin = pmat("oilskin", (0.72, 0.52, 0.06), (0.9, 0.7, 0.14), scale=25, rough=0.3, form=1.8)
    mats = keeper_mats(oilskin, pmat("trousers", (0.1, 0.1, 0.1), (0.2, 0.19, 0.17), scale=25, pattern='weave', pscale=90, pstrength=0.25, form=1.4), {
        "beard": pmat("stubble", (0.2, 0.14, 0.1), (0.32, 0.22, 0.15), scale=200, detail=8, form=0.8),
        "hair": pmat("hair", (0.12, 0.08, 0.05), (0.26, 0.17, 0.1), scale=120, detail=8, pattern='stripes', pscale=220, pstrength=0.4, form=1.8),
        "toggle": pmat("toggle", (0.15, 0.1, 0.06), (0.3, 0.2, 0.12), scale=40, form=1.4),
    })
    body, P = keeper_body(name, p, mats, keeper_region())
    rig = make_armature(name, P, HUMANOID_BONES)
    bind_auto(body, rig)
    C, dims = head_frame(P, hs)
    a, b, c = dims
    head = sculpt_head("head", C, dims, mats["skin"], {"jaw": 1.15, "brow": 0.9, "cheeks": 0.9, "chin": 1.2})
    bind_rigid(head, "head")
    parts = [head] + head_parts(C, dims, mats, {"nose": 1.0, "brows": "hair"})
    parts += beard(C, dims, mats["beard"], "short", seed=7)
    parts.append(hair_back(C, dims, mats["hair"], low=-0.25))
    # Sou'wester: a rounded crown and a brim that sweeps down longer at the back.
    crown = dome("hat", Vector(C) + Vector((0, 0.01, c * 0.3)), (a * 1.16, b * 1.12, c * 0.9), cut=0.0, mat=mats["jumper"])
    brim = tube("brim", Vector(C) + Vector((0, 0.02, c * 0.33)), Vector(C) + Vector((0, 0.03, c * 0.26)), a * 1.12, a * 1.55, 28, mats["jumper"], caps=False)
    brim = subdivide(brim, 1)
    for v in brim.data.vertices:
        back = max(0.0, v.co.y - C[1])
        v.co.z -= back * 0.45
        v.co.y += back * 0.25
    brim.data.update()
    for o in (crown, brim):
        bind_rigid(o, "head")
    parts += [crown, brim]
    # The coat: a high collar, toggles down the front, a long skirt to the knee.
    collar = tube("collar", P["neck"] + Vector((0, 0.01, -0.04)), P["neck"] + Vector((0, 0.01, 0.06)), 0.09, 0.085, 20, mats["jumper"], caps=False)
    bind_rigid(collar, "neck")
    parts.append(collar)
    for k in range(4):
        tg = box("toggle", P["spine"] + Vector((0, -0.135 - 0.005 * k, 0.17 - 0.1 * k)), (0.035, 0.016, 0.014), mats["toggle"], 0.005)
        bind_rigid(tg, "spine" if k > 1 else "chest")
        parts.append(tg)
    coat = skirt("coat", P, P["hips"].z + 0.03, P["knee.L"].z - 0.02, 0.18, 0.22, mats["jumper"], depth=0.8)
    parts.append(coat)
    parts += cuffs(P, mats, "jumper", 0.058)
    for side in ("L", "R"):
        parts += boots(P, mats, side, top=0.28)
    finish(name, body, rig, parts)


# ---------------------------------------------------------------- the creatures' toolkit
#
# The creatures are made the way a low-poly sculptor would make them, so they sit beside
# the concept sheet's keepers (docs/concept/keepers_reference_sheet.png):
#
# 1. A detailed "clay" of solid parts: a skin-modifier figure with real anatomy (calves,
#    forearms, shoulder blades, ribs), plus lumps, folds, hems and anything else, each
#    with a painted material. Parts just overlap: nothing has to join up.
# 2. lp_fuse() runs the clay through a voxel remesh (one watertight skin) and collapses
#    it to the triangle budget. The result is the faceted, planar look of the concept
#    art, with the silhouette kept. lp_cut() puts a clean loop of edges through elbows,
#    knees and the like so they bend well.
# 3. Thin things a remesh would lose (rag strips, weed, fingers, tentacles) are modelled
#    straight in low-poly: lp_loft(), lp_ribbon(), lp_hand().
# 4. lp_bake() paints the low-poly from the clay (colour and occlusion, ray-cast from
#    the detailed surface), so creases the triangles can't hold are painted in dark and
#    raised edges come out worn and light; every facet then gets a slightly different
#    value, as if brushed in by hand. Everything is flat shaded.

def cmat(name, c1, c2, scale=6.0, edge=1.0, top=0.22, grade=0.0, height=1.8, mottle=None, mscale=9.0, mamount=0.5,
         pattern=None, pscale=60.0, pstrength=0.3, speck=None, sscale=70.0, samount=0.5):
    """A hand-painted-looking colour: two tones in broad blotches (not fine cloud noise),
    raised edges worn lighter and creases darker (`edge`), surfaces facing up a little
    lighter (`top`, painted light), darker toward the feet (`grade`), optional blotches of
    a third colour (`mottle`: bruising, rust, algae), fine flecks (`speck`: sand, salt,
    barnacle spat) and a band pattern (knit ribs, planks)."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    N, L = nt.nodes, nt.links
    bsdf = N["Principled BSDF"]
    coord = N.new("ShaderNodeTexCoord")
    geo = N.new("ShaderNodeNewGeometry")

    def mul(col, fac_socket):
        mx = N.new("ShaderNodeMix")
        mx.data_type = 'RGBA'
        mx.blend_type = 'MULTIPLY'
        mx.inputs["Factor"].default_value = 1.0
        L.new(col, mx.inputs["A"])
        L.new(fac_socket, mx.inputs["B"])
        return mx.outputs["Result"]

    def blend(col, colour, fac_socket):
        mx = N.new("ShaderNodeMix")
        mx.data_type = 'RGBA'
        L.new(fac_socket, mx.inputs["Factor"])
        L.new(col, mx.inputs["A"])
        mx.inputs["B"].default_value = lin(colour)
        return mx.outputs["Result"]

    def remap(sock, a, b, lo, hi):
        mr = N.new("ShaderNodeMapRange")
        mr.inputs["From Min"].default_value = a
        mr.inputs["From Max"].default_value = b
        mr.inputs["To Min"].default_value = lo
        mr.inputs["To Max"].default_value = hi
        L.new(sock, mr.inputs["Value"])
        return mr.outputs["Result"]

    noise = N.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = scale
    noise.inputs["Detail"].default_value = 1.5
    noise.inputs["Roughness"].default_value = 0.45
    L.new(coord.outputs["Object"], noise.inputs["Vector"])
    ramp = N.new("ShaderNodeValToRGB")
    ramp.color_ramp.interpolation = 'EASE'
    ramp.color_ramp.elements[0].position = 0.36
    ramp.color_ramp.elements[0].color = lin(c1)
    ramp.color_ramp.elements[1].position = 0.64
    ramp.color_ramp.elements[1].color = lin(c2)
    L.new(noise.outputs["Fac"], ramp.inputs["Fac"])
    col = ramp.outputs["Color"]
    if mottle:
        n2 = N.new("ShaderNodeTexNoise")
        n2.inputs["Scale"].default_value = mscale
        n2.inputs["Detail"].default_value = 2.5
        n2.inputs["Roughness"].default_value = 0.6
        n2.inputs["Distortion"].default_value = 0.6
        L.new(coord.outputs["Object"], n2.inputs["Vector"])
        col = blend(col, mottle, remap(n2.outputs["Fac"], 0.5, 0.68, 0.0, mamount))
    if speck:
        vor = N.new("ShaderNodeTexVoronoi")
        vor.inputs["Scale"].default_value = sscale
        L.new(coord.outputs["Object"], vor.inputs["Vector"])
        col = blend(col, speck, remap(vor.outputs["Distance"], 0.12, 0.2, samount, 0.0))
    if pattern:
        wave = N.new("ShaderNodeTexWave")
        wave.inputs["Scale"].default_value = pscale
        wave.inputs["Distortion"].default_value = 1.0
        wave.wave_type = 'BANDS'
        wave.bands_direction = pattern
        L.new(coord.outputs["Object"], wave.inputs["Vector"])
        col = mul(col, remap(wave.outputs["Fac"], 0.0, 1.0, 1.0 - pstrength, 1.0 + pstrength * 0.4))
    if edge > 0:
        col = mul(col, remap(geo.outputs["Pointiness"], 0.42, 0.6, 1.0 - 0.45 * edge, 1.0 + 0.5 * edge))
    if top > 0:
        sep = N.new("ShaderNodeSeparateXYZ")
        L.new(geo.outputs["Normal"], sep.inputs["Vector"])
        col = mul(col, remap(sep.outputs["Z"], -1.0, 1.0, 1.0 - top, 1.0 + top * 0.6))
    if grade > 0:
        sep = N.new("ShaderNodeSeparateXYZ")
        L.new(coord.outputs["Object"], sep.inputs["Vector"])
        col = mul(col, remap(sep.outputs["Z"], 0.0, height, 1.0 - grade, 1.0 + grade * 0.25))
    L.new(col, bsdf.inputs["Base Color"])
    return m


def lp_shape(ob, fn):
    """Push every vertex of a clay part: fn(position, normal) -> new position."""
    ob.data.update()
    for v in ob.data.vertices:
        v.co = fn(v.co.copy(), v.normal.copy())
    ob.data.update()
    return ob


def lp_loft(name, rings, n=6, mat=None, u=(1, 0, 0), caps=(True, True), phase=0.0):
    """A low-poly tube straight from rings [(centre, rx, ry)]: n sides, rx along `u`
    (squared to the tube's run), ry across it. A ring with no radius closes to a point."""
    u = Vector(u)
    cs = [Vector(r[0]) for r in rings]
    bm = bmesh.new()
    loops = []
    for i, r in enumerate(rings):
        t = (cs[min(i + 1, len(cs) - 1)] - cs[max(i - 1, 0)])
        t = t.normalized() if t.length > 1e-6 else Vector((0, 0, 1))
        uu = u - t * u.dot(t)
        if uu.length < 1e-4:
            uu = Vector((0, 1, 0)) - t * t.y
        uu.normalize()
        vv = t.cross(uu)
        if r[1] <= 1e-5 and r[2] <= 1e-5:
            loops.append([bm.verts.new(cs[i])])
        else:
            loops.append([bm.verts.new(cs[i] + uu * r[1] * math.cos(phase + 2 * math.pi * k / n) + vv * r[2] * math.sin(phase + 2 * math.pi * k / n))
                          for k in range(n)])
    for a, b in zip(loops, loops[1:]):
        for k in range(n):
            a0, a1 = a[k % len(a)], a[(k + 1) % len(a)]
            b0, b1 = b[k % len(b)], b[(k + 1) % len(b)]
            vs = [a0, a1, b1, b0]
            vs = [v for j, v in enumerate(vs) if v not in vs[:j]]
            if len(vs) >= 3:
                bm.faces.new(vs)
    if caps[0] and len(loops[0]) > 1:
        bm.faces.new(list(reversed(loops[0])))
    if caps[1] and len(loops[-1]) > 1:
        bm.faces.new(loops[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    ob = mesh_from_bmesh(name, bm)
    if mat:
        add_mat(ob, mat)
    return ob


def lp_ribbon(name, pts, widths, face=(0, -1, 0), mat=None, fork=0.0):
    """A flat strip along pts (a rag, a frond, a lock of hair), `widths` across it, its
    flat side turned toward `face`; both sides are drawn. `fork` splits the end in two."""
    face = Vector(face)
    pts = [Vector(p) for p in pts]
    bm = bmesh.new()
    rows = []
    for i, p in enumerate(pts):
        t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        side = t.cross(face)
        if side.length < 1e-4:
            side = t.cross(Vector((1, 0, 0)))
        side.normalize()
        rows.append((p - side * widths[i] * 0.5, p + side * widths[i] * 0.5, side))
    for sgn in (1, -1):
        vr = [(bm.verts.new(a), bm.verts.new(b)) for a, b, _ in rows]
        for (a0, b0), (a1, b1) in zip(vr, vr[1:]):
            f = [a0, b0, b1, a1] if sgn > 0 else [a1, b1, b0, a0]
            if (a1.co - b1.co).length < 1e-5:
                f = [a0, b0, b1] if sgn > 0 else [b1, b0, a0]
            bm.faces.new(f)
        if fork > 0:
            a, b, side = rows[-1]
            mid = (a + b) / 2
            d = (pts[-1] - pts[-2]).normalized() * fork
            va, vb = vr[-1]
            t1 = bm.verts.new(a + d + side * widths[-1] * 0.1)
            t2 = bm.verts.new(b + d * 0.6 - side * widths[-1] * 0.1)
            vm = bm.verts.new(mid - d * 0.15)
            for f in ([va, vm, t1], [vm, vb, t2]):
                bm.faces.new(f if sgn > 0 else list(reversed(f)))
    ob = mesh_from_bmesh(name, bm)
    if mat:
        add_mat(ob, mat)
    return ob


def lp_tris(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def lp_copy(ob):
    c = ob.copy()
    c.data = ob.data.copy()
    return link(c)


def lp_fuse(name, parts, tris, voxel=0.012):
    """One faceted skin from overlapping clay parts (which are left as they are, to be
    painted from): voxel remesh, then collapsed to about `tris` triangles."""
    copies = [lp_copy(p) for p in parts]
    ob = join_into(copies[0], copies[1:]) if len(copies) > 1 else copies[0]
    ob.name = name
    ob.vertex_groups.clear()
    ob.data.materials.clear()
    rm = ob.modifiers.new("remesh", 'REMESH')
    rm.mode = 'VOXEL'
    rm.voxel_size = voxel
    rm.adaptivity = 0.0
    rm.use_smooth_shade = True
    bake_modifiers(ob)
    de = ob.modifiers.new("dec", 'DECIMATE')
    de.decimate_type = 'COLLAPSE'
    de.ratio = min(1.0, tris / max(1, lp_tris(ob)))
    de.use_collapse_triangulate = True
    bake_modifiers(ob)
    return ob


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


def lp_auto(body, rig, fallback):
    """Automatic weights; if the solver gives up on a vertex, lp_bind does it instead."""
    bind_auto(body, rig)
    names = {g.index: g.name for g in body.vertex_groups}
    bare = [v for v in body.data.vertices if not any(g.weight > 1e-4 and g.group in names for g in v.groups)]
    if bare:
        print("WEIGHTS", body.name, "solver left", len(bare), "of", len(body.data.vertices), "vertices: bound by distance")
        for g in body.vertex_groups:
            g.remove([v.index for v in bare])
        segs = [(b, rig.data.bones[b].head_local.copy(), rig.data.bones[b].tail_local.copy()) for b in fallback]
        for v in bare:
            best = min(segs, key=lambda s: seg_dist(v.co, s[1], s[2])[0])
            (body.vertex_groups.get(best[0]) or body.vertex_groups.new(name=best[0])).add([v.index], 1.0, 'REPLACE')
    return body


def lp_flat(ob):
    for p in ob.data.polygons:
        p.use_smooth = False


def lp_bake(ob, clay, size=1024, extrude=0.03, facet=0.24, ao_floor=0.3):
    """Paint the low-poly `ob` from the clay parts: their colours and their ambient
    occlusion, ray-cast onto one texture; then every facet's value is nudged a little,
    like brushwork. Leaves `ob` flat shaded with the one textured material."""
    import random
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    sc.cycles.samples = 32
    sc.world = sc.world or bpy.data.worlds.new("w")
    ob.data.materials.clear()
    rnd = random.Random(len(ob.data.polygons))
    fj = ob.data.attributes.new("fj", 'FLOAT', 'FACE')
    fj.data.foreach_set("value", [rnd.random() for _ in ob.data.polygons])
    for p in ob.data.polygons:
        p.use_smooth = True
    activate(ob)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.005 * 1024 / size)
    bpy.ops.object.mode_set(mode='OBJECT')
    m = bpy.data.materials.new(ob.name + "_mat")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    att = nt.nodes.new("ShaderNodeAttribute")
    att.attribute_name = "fj"
    emit = nt.nodes.new("ShaderNodeEmission")
    nt.links.new(att.outputs["Fac"], emit.inputs["Color"])
    out = nt.nodes["Material Output"]
    tex = nt.nodes.new("ShaderNodeTexImage")
    nt.nodes.active = tex
    ob.data.materials.append(m)
    imgs = {}
    for kind in ("col", "ao", "fj"):
        imgs[kind] = bpy.data.images.new(ob.name + "_" + kind, size, size, alpha=True)
        tex.image = imgs[kind]
        if kind == "fj":
            nt.links.new(emit.outputs["Emission"], out.inputs["Surface"])
            activate(ob)
            bpy.ops.object.bake(type='EMIT', use_clear=True, margin=8)
            nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
        else:
            activate(ob, clay)
            kw = dict(use_selected_to_active=True, cage_extrusion=extrude, max_ray_distance=0.0, use_clear=True, margin=8)
            if kind == "col":
                bpy.ops.object.bake(type='DIFFUSE', pass_filter={'COLOR'}, **kw)
            else:
                bpy.ops.object.bake(type='AO', **kw)
    c = np.array(imgs["col"].pixels[:]).reshape(-1, 4)
    a = np.array(imgs["ao"].pixels[:]).reshape(-1, 4)
    j = np.array(imgs["fj"].pixels[:]).reshape(-1, 4)
    occl = ao_floor + (1.0 - ao_floor) * np.clip(a[:, :1], 0.0, 1.0) ** 1.3
    c[:, :3] *= occl * (1.0 + facet * (j[:, :1] - 0.5) * 2.0)
    c[:, 3] = 1.0
    final = bpy.data.images.new(ob.name, size, size)
    final.pixels = np.clip(c, 0.0, 1.0).flatten().tolist()
    final.file_format = 'PNG'
    final.pack()
    tex.image = final
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.88
    bsdf.inputs["Specular IOR Level"].default_value = 0.25
    ob.data.attributes.remove(ob.data.attributes["fj"])
    for kind in imgs:
        bpy.data.images.remove(imgs[kind])
    lp_flat(ob)
    return final

# ---------------------------------------------------------------- drowned men (clay)

def lp_r(v):
    return (v, v) if isinstance(v, (int, float)) else tuple(v)


def lp_figure(name, P, R, levels=3):
    """The clay of a human figure on the skeleton's joints P, with the anatomy the
    armature has no bones for: collar bones, the swell of forearm and calf, a foot with a
    heel and a ball. R gives each joint's radius (side to side, front to back)."""
    J, E = [], []

    def add(pos, r, to=None):
        J.append((Vector(pos), lp_r(r)))
        if to is not None:
            E.append((to, len(J) - 1))
        return len(J) - 1

    hips = add(P["hips"] + Vector((0, 0.005, -0.02)), R["hips"])
    waist = add(P["spine"], R["waist"], hips)
    ribs = add(P["chest"] + Vector((0, -0.005, 0.02)), R["ribs"], waist)
    upper = add(P["upper"] + Vector((0, 0.012, -0.025)), R["upper"], ribs)
    neck = add(P["neck"], R["neck"], upper)
    add(P["head_low"] + Vector((0, 0.0, 0.02)), R["neck"], neck)
    for side, sx in (("L", 1.0), ("R", -1.0)):
        s = "." + side
        sh, el, wr = P["shoulder" + s], P["elbow" + s], P["wrist" + s]
        a = add(sh + Vector((-sx * 0.015, 0.0, -0.005)), R["shoulder"], upper)
        a = add(sh.lerp(el, 0.45) + Vector((0, 0.004, 0)), R["bicep"], a)
        a = add(el, R["elbow"], a)
        a = add(el.lerp(wr, 0.28) + Vector((0, 0.004, 0)), R["fore"], a)
        a = add(wr, R["wrist"], a)
        hp, kn, an, toe = P["hip" + s], P["knee" + s], P["ankle" + s], P["toe" + s]
        l = add(hp, R["hip"], hips)
        l = add(hp.lerp(kn, 0.45) + Vector((0, -0.006, 0)), R["thigh"], l)
        l = add(kn, R["knee"], l)
        l = add(kn.lerp(an, 0.3) + Vector((0, 0.022, 0)), R["calf"], l)
        l = add(an, R["ankle"], l)
        ball = Vector((toe.x, an.y + (toe.y - an.y) * 0.62, R["ball"][1] if not isinstance(R["ball"], (int, float)) else R["ball"]))
        l = add(ball, R["ball"], l)
        add(Vector((toe.x, toe.y, lp_r(R["toe"])[1])), R["toe"], l)
    return skin_body(name, J, E, root=0, levels=levels)


def lp_dress(ob, rule, mats, puff=None):
    """Clothe a clay part: rule(position) names each point's material; `puff` lifts a
    material's surface off the skin {key: (thickness, fold depth, fold size)}, which
    leaves a hem standing where cloth ends and wrinkles in the cloth itself."""
    from mathutils import noise
    puff = puff or {}
    for m in mats.values():
        add_mat(ob, m)
    slots = list(ob.data.materials)
    ob.data.update()
    for v in ob.data.vertices:
        k = rule(v.co)
        if k in puff:
            th, depth, size = puff[k]
            f = noise.noise(v.co / size) if depth else 0.0
            v.co = v.co + v.normal * (th + depth * f)
    ob.data.update()
    for p in ob.data.polygons:
        m = mats.get(rule(Vector(p.center)))
        if m is not None:
            p.material_index = slots.index(m)
    return ob


def lp_ragged(v, at, depth=0.05, size=0.035):
    """A torn edge: `at` moved up and down by noise round the limb."""
    from mathutils import noise
    return at + depth * noise.noise(Vector((v.x, v.y, 0.0)) / size)


def lp_along(c, P, a, b):
    """(distance from the line a-b, how far along it 0..1) for joints named a and b."""
    return seg_dist(c, P[a], P[b])


def lp_hand(P, side, mat, rig_bones=True, fingers=4, length=0.1, width=0.04, thick=0.017, curl=0.25, sides=3):
    """A low-poly hand: a wedge of palm, fingers that taper to points and curl in a
    little, and a thumb. Bound to the hand, fingers and thumb bones."""
    sx = 1.0 if side == "L" else -1.0
    w, h, t = P["wrist." + side], P["hand." + side], P["thumb." + side]
    d = (h - w).normalized()
    td = (t - w) - d * (t - w).dot(d)
    td.normalize()
    pn = d.cross(td)
    if pn.x * sx > 0:
        pn = -pn
    palm = lp_loft("palm", [(w - d * 0.012, width * 0.62, thick * 1.2), (w.lerp(h, 0.55), width * 1.05, thick), (h + d * 0.008, width * 1.1, thick * 0.85)],
                   6, mat, u=td)
    bind_rigid(palm, "hand." + side)
    parts = [palm]
    for i in range(fingers):
        k = i / max(1, fingers - 1)
        o = lerp_f(-width * 0.82, width * 0.82, k)
        L = length * (0.78, 0.98, 1.0, 0.86)[min(3, round((1 - k) * 3))]
        base = h + td * o
        r = thick * 0.62
        f = lp_loft("finger", [(base - d * 0.006, r, r), (base + d * L * 0.5 + pn * curl * L * 0.12 + td * o * 0.25, r * 0.85, r * 0.8),
                               (base + d * L * 0.82 + pn * curl * L * 0.4 + td * o * 0.3, r * 0.6, r * 0.55),
                               (base + d * L + pn * curl * L * 0.75 + td * o * 0.32, 0, 0)], sides, mat, u=td, caps=(True, False))
        bind_rigid(f, "fingers." + side)
        parts.append(f)
    tb = w.lerp(h, 0.2) + td * width * 0.6
    tt = w + (t - w) * 1.7 + pn * 0.012
    th = lp_loft("thumb", [(tb, thick * 0.75, thick * 0.7), (tb.lerp(tt, 0.55) + td * 0.008, thick * 0.6, thick * 0.55), (tt, 0, 0)], sides, mat, u=pn,
                 caps=(True, False))
    bind_rigid(th, "thumb." + side)
    parts.append(th)
    return parts


def lerp_f(a, b, t):
    return a + (b - a) * t


def lp_face(name, C, dims, mats, look=None):
    """The clay of a dead man's head: sculpt_head's skull pushed further (sockets sunk
    deep under the brow, cheeks fallen in, the jaw hanging open on a dark mouth), a
    broken wedge of nose and ears. Sockets and mouth are painted black: the game sets its
    glowing eyes in them. Returns (parts, eye points, mouth point)."""
    look = dict({"jaw": 0.85, "chin": 1.2, "brow": 1.7, "cheeks": 1.7, "gaunt": 2.2, "gape": 1.0, "long": 1.0}, **(look or {}))
    a, b, c = dims
    C = Vector(C)
    skull = sculpt_head(name, C, dims, mats["skin"], look)
    eyes = {s: C + Vector((s * a * 0.42, -b * 0.8, c * 0.1)) for s in (1, -1)}
    mouth = C + Vector((0, -b * 0.84, -c * 0.6 * look["long"]))
    gape = look["gape"]

    def push(co, n):
        r = co - C
        # A longer, slacker lower face.
        if r.z < -c * 0.2:
            r.z -= 0.03 * look["long"] * min(1.0, (-r.z - c * 0.2) / (c * 0.6)) * max(0.0, -r.y / b + 0.3)
        co = C + r
        if r.y < 0:
            for s in (1, -1):
                d = math.hypot((co.x - eyes[s].x) / 1.25, co.z - eyes[s].z)
                co.y += 0.02 * gauss(d, 0.017)
            d = math.hypot((co.x - mouth.x) / 1.3, (co.z - mouth.z) / (0.7 + 0.5 * gape))
            co.y += 0.02 * gape * gauss(d, 0.016)
            # Temples and the hollow under the cheekbone.
            for s in (1, -1):
                d = (co - (C + Vector((s * a * 0.85, -b * 0.35, -c * 0.3)))).length
                co.x -= s * 0.008 * gauss(d, 0.035)
        return co
    lp_shape(skull, push)
    for k in ("socket",):
        add_mat(skull, mats[k])
    slots = list(skull.data.materials)
    for p in skull.data.polygons:
        pc = Vector(p.center)
        if pc.y < C.y:
            dark = any(math.hypot((pc.x - eyes[s].x) / 1.3, pc.z - eyes[s].z) < 0.0135 for s in (1, -1))
            dark = dark or math.hypot((pc.x - mouth.x) / 1.3, (pc.z - mouth.z) / (0.7 + 0.5 * gape)) < 0.0135
            if dark:
                p.material_index = slots.index(mats["socket"])
    parts = [skull]
    nose = lp_loft("nose", [(C + Vector((0, -b * 0.9, c * 0.16)), 0.009, 0.008), (C + Vector((0, -b * 1.1, -c * 0.14)), 0.016, 0.014),
                            (C + Vector((0, -b * 0.93, -c * 0.24)), 0.014, 0.008)], 5, mats["skin"])
    parts.append(nose)
    for s in (1, -1):
        parts.append(blob("ear", C + Vector((s * a * 0.99, b * 0.08, -c * 0.02)), (0.011, 0.026, 0.036), 10, 6, mats["skin"]))
        parts.append(blob("brow", eyes[s] + Vector((s * 0.004, -0.004, 0.027)), (0.03, 0.014, 0.011), 10, 6, mats["skin"]))
    return parts, eyes, mouth


def lp_weed(root, length, mat, seed=0, width=0.035, lean=(0, 0, 0), face=(0, -1, 0), segs=4, fork=0.03):
    """A hanging frond of wrack: a ribbon that wavers and tapers."""
    import random
    rnd = random.Random(seed)
    root = Vector(root)
    lean = Vector(lean)
    ph = rnd.random() * 6.0
    pts, ws = [], []
    for k in range(segs + 1):
        u = k / segs
        pts.append(root + lean * u * u * length + Vector((0.018 * math.sin(ph + u * 4.0), 0.012 * math.cos(ph * 1.3 + u * 3.0), -length * u)))
        ws.append(width * (0.55 + 0.9 * math.sin(math.pi * min(1.0, u * 0.9 + 0.12))))
    return lp_ribbon("weed", pts, ws, face, mat, fork=fork)


def lp_tatter(top, length, width, mat, seed=0, out=(0, -1, 0), segs=3, flare=0.02):
    """A torn strip of cloth hanging from `top`, its flat side facing `out`."""
    import random
    rnd = random.Random(seed)
    top, out = Vector(top), Vector(out).normalized()
    pts, ws = [], []
    for k in range(segs + 1):
        u = k / segs
        side = out.cross(Vector((0, 0, 1)))
        pts.append(top + out * (flare * u + 0.012 * math.sin(seed + u * 5.0)) + side * (0.25 * width * u * u * math.sin(seed * 1.7)) + Vector((0, 0, -length * u)))
        ws.append(width * (1.0 - 0.75 * u ** 1.5) * rnd.uniform(0.85, 1.1))
    return lp_ribbon("tatter", pts, ws, out, mat, fork=length * 0.12)


DROWNED_P = {"height": 1.0, "width": 0.98, "head": 1.0, "arms": 1.08, "hunch": 0.03, "feet": 1.05}
DROWNED_R = {"hips": (0.148, 0.1), "waist": (0.122, 0.09), "ribs": (0.15, 0.105), "upper": (0.15, 0.092), "neck": 0.045,
             "shoulder": 0.052, "bicep": 0.041, "elbow": 0.034, "fore": 0.037, "wrist": 0.025,
             "hip": 0.082, "thigh": 0.066, "knee": 0.048, "calf": 0.05, "ankle": 0.036, "ball": (0.048, 0.03), "toe": (0.044, 0.02)}
HUMANOID_SKIN_BONES = ["hips", "spine", "chest", "neck", "upper_arm.L", "forearm.L", "upper_arm.R", "forearm.R",
                       "thigh.L", "shin.L", "foot.L", "thigh.R", "shin.R", "foot.R"]


def drowned_mats():
    return {
        "skin": cmat("skin", (0.40, 0.48, 0.47), (0.60, 0.67, 0.61), scale=5, mottle=(0.33, 0.33, 0.43), mamount=0.55, edge=1.0, grade=0.12),
        "socket": cmat("socket", (0.015, 0.02, 0.025), (0.03, 0.035, 0.04), edge=0.0, top=0.0),
        "gansey": cmat("gansey", (0.08, 0.11, 0.17), (0.15, 0.19, 0.27), scale=4, pattern='X', pscale=75, pstrength=0.3, edge=1.3, grade=0.2,
                       mottle=(0.16, 0.2, 0.2), mamount=0.5),
        "trousers": cmat("trousers", (0.10, 0.09, 0.085), (0.21, 0.18, 0.15), scale=5, edge=1.1, grade=0.25, mottle=(0.2, 0.24, 0.16)),
        "oilskin": cmat("oilskin", (0.36, 0.29, 0.10), (0.56, 0.46, 0.17), scale=4, edge=1.3, grade=0.35, mottle=(0.15, 0.15, 0.08), mscale=6, mamount=0.85),
        "boot": cmat("boot", (0.035, 0.04, 0.045), (0.11, 0.12, 0.12), scale=6, edge=1.4),
        "weed": cmat("weed", (0.07, 0.12, 0.05), (0.17, 0.22, 0.08), scale=9, edge=0.6, mottle=(0.2, 0.13, 0.06), mamount=0.6, top=0.1),
        "hair": cmat("hair", (0.05, 0.05, 0.05), (0.14, 0.13, 0.11), scale=10, edge=1.0),
        "net": cmat("net", (0.16, 0.13, 0.09), (0.34, 0.28, 0.18), scale=12, edge=0.8),
        "cork": cmat("cork", (0.50, 0.33, 0.18), (0.70, 0.50, 0.30), scale=14, edge=1.2),
        "barnacle": cmat("barnacle", (0.62, 0.60, 0.52), (0.86, 0.84, 0.74), scale=20, edge=1.6),
    }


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


def build_drowned(variant="a"):
    """The Drowned: the horde's rank and file. A fisherman the sea kept and sent back:
    thin, grey-green, slack-jawed, in what is left of his working clothes. Three looks
    on one skeleton, sharing every clip:
      a  drowned    a torn navy gansey, trousers gone at one knee, one sea boot left
      b  drowned_b  sou'wester and a long oilskin coat hanging in strips
      c  drowned_c  bare to the waist, ribs showing, a trawl net and wrack draped on him"""
    name = {"a": "drowned", "b": "drowned_b", "c": "drowned_c"}[variant]
    hs = DROWNED_P["head"]
    _, _, P = humanoid_joints(DROWNED_P, skip=("head_low", "head_mid", "head_top"))
    rig = make_armature(name, P, HUMANOID_BONES)
    M = drowned_mats()
    hz, kz = P["hips"].z, P["knee.L"].z
    fig = lp_figure(name + "_clay", P, DROWNED_R)

    def arm_t(c, side):
        """How far down an arm a point is: 0 shoulder, 1 elbow, 2 wrist; None off it."""
        d1, t1 = lp_along(c, P, "shoulder." + side, "elbow." + side)
        d2, t2 = lp_along(c, P, "elbow." + side, "wrist." + side)
        if min(d1, d2) > 0.075 or abs(c.x) < abs(P["shoulder." + side].x) - 0.02:
            return None
        return t1 if d1 < d2 else 1.0 + t2

    def rule(c):
        side = "L" if c.x > 0 else "R"
        at = arm_t(c, side)
        if variant == "a":
            # Gansey: the left sleeve to mid-forearm, the right torn off above the elbow.
            if at is not None:
                end = 1.55 if side == "L" else 0.7
                return "gansey" if at < lp_ragged(c, end, 0.12, 0.03) else "skin"
            if c.z > P["neck"].z + 0.012:
                return "skin"
            if c.z > lp_ragged(c, hz - 0.03, 0.035, 0.05):
                return "gansey"
            if side == "L":
                return "boot" if c.z < 0.3 else "trousers"
            return "trousers" if c.z > lp_ragged(c, kz - 0.02, 0.05, 0.03) else "skin"
        if variant == "b":
            if at is not None:
                return "oilskin" if at < lp_ragged(c, 1.82, 0.1, 0.03) else "skin"
            if c.z > P["neck"].z + 0.02:
                return "skin"
            if c.z > hz - 0.2:
                # The coat hangs open down the front on what is left of a gansey.
                return "gansey" if c.y < 0 and abs(c.x) < lp_ragged(Vector((c.z, 0, 0)), 0.02, 0.02, 0.06) else "oilskin"
            if c.z < 0.3:
                return "boot"
            return "trousers"
        # c: bare to the waist.
        if at is not None or c.z > lp_ragged(c, hz + 0.04, 0.02, 0.05):
            return "skin"
        if c.z > lp_ragged(c, kz + (0.1 if side == "L" else -0.14), 0.05, 0.03):
            return "trousers"
        return "skin"

    puff = {"gansey": (0.011, 0.007, 0.05), "trousers": (0.009, 0.008, 0.06), "oilskin": (0.02, 0.012, 0.09), "boot": (0.012, 0.0, 1.0)}
    if variant == "c":
        # Ribs and a hollow belly cut into the clay before it is dressed.
        def starve(co, n):
            if P["spine"].z + 0.02 < co.z < P["upper"].z - 0.06 and abs(co.x) < 0.14 and co.y < 0.02:
                co = co - n * 0.013 * (0.5 + 0.5 * math.sin((co.z - P["spine"].z) * 2 * math.pi / 0.045)) * min(1.0, abs(co.x) / 0.03)
            if P["hips"].z + 0.06 < co.z < P["chest"].z and co.y < 0 and abs(co.x) < 0.1:
                co.y += 0.02 * gauss(co.z - (P["spine"].z + 0.02), 0.07) * gauss(co.x, 0.08)
            return co
        lp_shape(fig, starve)
    lp_dress(fig, rule, M, puff)
    clay = [fig]
    # Shoulder blades, the bones of the hips, heels.
    for s in (1, -1):
        if variant != "c":
            clay.append(blob("blade", P["upper"] + Vector((s * 0.07, 0.066, -0.07)), (0.05, 0.028, 0.07), 12, 8,
                             M["oilskin" if variant == "b" else "gansey"]))
        side = "L" if s > 0 else "R"
        booted = variant == "b" or (variant == "a" and side == "L")
        clay.append(blob("heel", P["ankle." + side] + Vector((0, 0.022, -0.062)), (0.036, 0.04, 0.038), 10, 6, M["boot" if booted else "skin"]))
        if booted:
            clay.append(ring("boot_top", P["ankle." + side] + Vector((0, 0.008, 0.2)), 0.058, 0.016, mat=M["boot"]))
            clay.append(blob("toecap", (P["toe." + side].x, P["toe." + side].y + 0.03, 0.045), (0.052, 0.085, 0.045), 12, 8, M["boot"]))
    if variant == "a":
        clay.append(ring("hem", P["hips"] + Vector((0, 0.005, -0.035)), 0.118, 0.022, scale=(1.3, 0.92, 1.0), mat=M["gansey"]))
        clay.append(ring("collar", P["neck"] + Vector((0, 0.0, 0.0)), 0.05, 0.02, mat=M["gansey"]))
    if variant == "b":
        # The coat: a stiff skirt over the hips, a collar turned up.
        coat = lp_loft("coat", [(P["hips"] + Vector((0, 0, 0.14)), 0.14, 0.1), (P["hips"] + Vector((0, 0.008, -0.1)), 0.175, 0.125),
                                (Vector((0, 0.012, kz + 0.06)), 0.205, 0.15)], 14, M["oilskin"])
        clay.append(roughen(subdivide(coat, 3), 0.035, 0.07))
        clay.append(ring("collar", P["neck"] + Vector((0, 0.01, 0.015)), 0.062, 0.022, scale=(1.1, 1.0, 1.6), mat=M["oilskin"]))
    if variant == "c":
        clay.append(ring("waist", P["hips"] + Vector((0, 0.0, 0.05)), 0.118, 0.014, scale=(1.2, 0.86, 1.0), mat=M["net"]))
    body = lp_fuse(name, clay, {"a": 1750, "b": 1800, "c": 1480}[variant], voxel=0.009)
    lp_cut(body, lp_joint_cuts(P))
    lp_auto(body, rig, HUMANOID_SKIN_BONES)

    # The head.
    C, dims = head_frame(P, hs)
    C = C + Vector((0, -0.012, -0.004))
    a, b, c = dims
    hclay, eyes, mouth = lp_face("skull", C, dims, M, {"gape": 1.2 if variant != "b" else 0.8})
    for s in (1, -1):
        mark("eye." + ("L" if s > 0 else "R"), eyes[s] + Vector((0, -0.004, 0)))
    mark("mouth", mouth + Vector((0, -0.01, 0)))
    direct = []
    if variant == "b":
        # A sou'wester: a round crown and a wide brim, longest over the neck.
        crown = dome("crown", C + Vector((0, 0.008, c * 0.34)), (a * 1.14, b * 1.12, c * 0.86), cut=0.0, mat=M["oilskin"], segs=20, rings=12)
        hclay.append(crown)
        bz = C.z + c * 0.34
        brim = lp_loft("brim", [(Vector((C.x, C.y + 0.035, bz - 0.012)), a * 2.5, b * 2.75), (Vector((C.x, C.y + 0.035, bz + 0.006)), a * 2.5, b * 2.75)], 20, M["oilskin"])
        brim = subdivide(brim, 2)

        def droop(co, n):
            r = co - C
            back = max(0.0, r.y / (b * 2.7))
            rim = min(1.0, math.hypot(r.x / (a * 2.5), (r.y - 0.035) / (b * 2.75)))
            co.z -= 0.07 * back * back + 0.028 * rim * rim + 0.012 * math.sin(math.atan2(r.x, r.y) * 5.0) * rim
            return co
        hclay.append(lp_shape(brim, droop))
    else:
        scalp = dome("scalp", C + Vector((0, 0.012, c * 0.06)), (a * 1.04, b * 1.03, c * 1.02), cut=0.25, mat=M["hair"], segs=18, rings=12)
        hclay.append(roughen(scalp, 0.004, 0.02))
        # Lank hair plastered down the face and neck.
        import random
        rnd = random.Random(7 if variant == "a" else 11)
        for ang in ((-2.6, -2.0, -1.35, 0.45, 1.3, 1.9, 2.5) if variant == "a" else (-2.4, -1.6, -0.5, 1.4, 2.1, 2.8)):
            root = C + Vector((math.sin(ang) * a * 0.85, -math.cos(ang) * b * 0.85, c * 0.62))
            out = Vector((math.sin(ang), -math.cos(ang), 0))
            L = rnd.uniform(0.1, 0.17)
            pts = [root, root + out * 0.03 + Vector((0, 0, -L * 0.35)), root + out * 0.036 + Vector((0, 0, -L * 0.7)), root + out * 0.03 + Vector((0, 0, -L))]
            direct.append(lp_ribbon("lock", pts, [0.035, 0.04, 0.03, 0.006], out, M["hair"]))
    head = lp_fuse("head", hclay, 520 if variant != "b" else 640, voxel=0.004 if variant != "b" else 0.0035)
    bind_rigid(head, "head")
    for o in direct:
        bind_rigid(o, "head")

    for side in ("L", "R"):
        direct += lp_hand(P, side, M["skin"], length=0.105, curl=0.3)
    import random
    rnd = random.Random(3)
    if variant == "a":
        # The gansey's hem in rags, wrack caught on a shoulder, the torn trouser leg.
        for k, ang in enumerate((-2.5, -1.2, 0.3, 1.5, 2.6)):
            o = Vector((math.sin(ang), -math.cos(ang), 0))
            t = lp_tatter(P["hips"] + Vector((o.x * 0.15, o.y * 0.105, -0.04)), rnd.uniform(0.09, 0.19), 0.07, M["gansey"], k, o)
            direct.append(lp_bind(t, rig, ["hips", "thigh.L", "thigh.R"]))
        for k, x in enumerate((-0.03, 0.03)):
            t = lp_tatter(P["knee.R"] + Vector((x, -0.05 if k else 0.05, 0.0)), 0.13, 0.06, M["trousers"], k + 5, (0, -1 if k else 1, 0))
            direct.append(lp_bind(t, rig, ["thigh.R", "shin.R"]))
        for k, (x, y, L) in enumerate(((0.12, -0.115, 0.34), (0.2, 0.0, 0.26), (0.1, 0.125, 0.42))):
            w = lp_weed(P["upper"] + Vector((x, y, 0.02)), L, M["weed"], k, face=(0, -1 if y < 0 else 1, 0))
            direct.append(lp_bind(w, rig, ["chest", "spine"]))
    if variant == "b":
        # The coat's skirt in long strips to the calf, and its torn cuffs.
        for k in range(9):
            ang = -math.pi + 2 * math.pi * (k + 0.5) / 9
            o = Vector((math.sin(ang), -math.cos(ang), 0))
            top = Vector((o.x * 0.19, o.y * 0.14 + 0.012, kz + 0.1))
            t = lp_tatter(top, rnd.uniform(0.16, 0.36), 0.125, M["oilskin"], k, o, segs=3, flare=0.03)
            direct.append(lp_bind(t, rig, ["hips", "thigh.L", "thigh.R"], power=3.0))
        for side, sx in (("L", 1), ("R", -1)):
            t = lp_tatter(P["wrist." + side] + Vector((sx * 0.02, 0.02, 0.04)), 0.12, 0.06, M["oilskin"], 20 + sx, (sx, 0.3, 0))
            direct.append(bind_rigid(t, "forearm." + side) or t)
        w = lp_weed(C + Vector((-a * 1.7, 0.05, c * 0.2)), 0.3, M["weed"], 4, face=(-1, 0, 0))
        bind_rigid(w, "head")
        direct.append(w)
    if variant == "c":
        # A trawl net over one shoulder and across the chest, with its cork floats, and
        # wrack hanging off it.
        def on_body(ang, z, extra=0.006):
            # A point just off the trunk at height z, ang round it (0 is the front).
            t = (z - P["hips"].z) / (P["upper"].z - P["hips"].z)
            rx = lerp_f(0.135, 0.16, t) + extra
            ry = lerp_f(0.095, 0.105, t) + extra
            return Vector((math.sin(ang) * rx, -math.cos(ang) * ry + 0.008, z))
        z0, z1 = P["hips"].z + 0.08, P["upper"].z + 0.035
        strands = []
        for k in range(7):
            for lean in (1, -1):
                pts = []
                for j in range(5):
                    u = j / 4
                    ang = -2.6 + 5.2 * (k / 6) + lean * (u - 0.5) * 1.2
                    z = lerp_f(z0, z1, u) - 0.1 * abs(math.sin(ang * 0.5)) * (1 - u) - 0.16 * max(0.0, math.sin(ang)) * u
                    pts.append(on_body(ang, z))
                strands.append(pts)
        for pts in strands:
            direct.append(lp_bind(lp_loft("net", [(p, 0.0045, 0.0045) for p in pts], 3, M["net"]), rig, ["spine", "chest", "hips"]))
        for k, ang in enumerate((-2.2, -1.0, 0.2, 1.3, 2.4)):
            p0 = on_body(ang, z0 - 0.04 - 0.1 * abs(math.sin(ang * 0.5)), 0.02)
            fl = lp_loft("cork", [(p0 + Vector((0, 0, 0.03)), 0, 0), (p0 + Vector((0, 0, 0.018)), 0.022, 0.022), (p0 - Vector((0, 0, 0.018)), 0.022, 0.022),
                                  (p0 - Vector((0, 0, 0.03)), 0, 0)], 5, M["cork"], caps=(False, False))
            direct.append(lp_bind(fl, rig, ["hips", "spine"]))
        for k, (ang, L) in enumerate(((-1.6, 0.4), (-0.5, 0.3), (0.7, 0.46), (1.9, 0.34), (2.9, 0.5))):
            o = Vector((math.sin(ang), -math.cos(ang), 0))
            w = lp_weed(on_body(ang, z0 + 0.02, 0.02), L, M["weed"], k + 10, face=o, width=0.045)
            direct.append(lp_bind(w, rig, ["hips", "thigh.L", "thigh.R"], power=3.0))
        for k, (x, y, L) in enumerate(((-0.14, -0.03, 0.3), (-0.16, 0.05, 0.4))):
            w = lp_weed(P["upper"] + Vector((x, y, 0.03)), L, M["weed"], k + 20, face=(0, -1 if y < 0 else 1, 0))
            direct.append(lp_bind(w, rig, ["chest", "spine"]))
        for k, x in enumerate((-0.04, 0.03)):
            t = lp_tatter(P["knee.R"] + Vector((x, -0.05 if k else 0.05, 0.14)), 0.12, 0.06, M["trousers"], k + 5, (0, -1 if k else 1, 0))
            direct.append(lp_bind(t, rig, ["thigh.R"]))
    sources = clay + hclay + [lp_copy(o) for o in direct]
    body = join_into(body, [head] + direct)
    lp_bake(body, sources, 512)
    print("TRIS", name, lp_tris(body))
    export(name, rig, body)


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


def lp_barnacles(at, spots, mat, seed=1, size=0.022):
    """Clusters of barnacles on the clay: spots are (origin, toward) rays; each grows a
    big one and a few small round it."""
    import random
    rnd = random.Random(seed)
    out = []
    for origin, toward in spots:
        p, n = at(origin, toward)
        side = n.cross(Vector((0.3, 0.2, 1.0))).normalized()
        up = n.cross(side)
        for k in range(rnd.randint(3, 5)):
            r = size * (1.25 if k == 0 else rnd.uniform(0.5, 0.9))
            q = p if k == 0 else p + (side * rnd.uniform(-1, 1) + up * rnd.uniform(-1, 1)) * size * 1.5
            if k:
                q, n2 = at(q + n * 0.1, q - n * 0.1)
            else:
                n2 = n
            out.append(tube("barnacle", q - n2 * 0.006, q + n2 * r * 1.15, r, r * 0.42, 6, mat))
    return out


BLOATED_P = {"height": 1.06, "legs": 0.82, "width": 1.35, "girth": 1.0, "head": 0.95, "arms": 1.18, "hunch": 0.07, "stance": 1.3}
BLOATED_R = {"hips": (0.26, 0.2), "waist": (0.29, 0.24), "ribs": (0.285, 0.23), "upper": (0.25, 0.16), "neck": 0.1,
             "shoulder": 0.105, "bicep": 0.092, "elbow": 0.074, "fore": 0.082, "wrist": 0.058,
             "hip": 0.145, "thigh": 0.128, "knee": 0.098, "calf": 0.1, "ankle": 0.072, "ball": (0.082, 0.05), "toe": (0.078, 0.034)}


def build_bloated():
    """The Bloated Dead: a drowned man swollen tight with seawater and gas. A belly that
    hangs over what is left of his trousers, the chest and neck run together in rolls,
    the small head sunk forward between heaped shoulders; skin the green-white of a
    fish's belly, blotched purple; a torn oilskin still on one shoulder and arm;
    barnacles on the other, and wrack hung on him. It swells and bursts."""
    name = "bloated"
    hs = BLOATED_P["head"]
    _, _, P = humanoid_joints(BLOATED_P, skip=("head_low", "head_mid", "head_top"))
    rig = make_armature(name, P, HUMANOID_BONES)
    M = drowned_mats()
    M["skin"] = cmat("skin", (0.38, 0.46, 0.38), (0.63, 0.68, 0.54), scale=3.5, mottle=(0.36, 0.27, 0.40), mscale=5.0, mamount=0.8,
                     edge=1.1, grade=0.3, height=1.5, speck=(0.26, 0.33, 0.27), sscale=30, samount=0.35)
    hz, kz = P["hips"].z, P["knee.L"].z
    fig = lp_figure(name + "_clay", P, BLOATED_R)

    def on_right_arm(c):
        if c.x > -(abs(P["shoulder.R"].x) - 0.07):
            return None
        d1, t1 = lp_along(c, P, "shoulder.R", "elbow.R")
        d2, t2 = lp_along(c, P, "elbow.R", "wrist.R")
        if min(d1, d2) > 0.13:
            return None
        return t1 if d1 < d2 else 1.0 + t2

    def rule(c):
        at = on_right_arm(c)
        if at is not None:
            return "oilskin" if at < lp_ragged(c, 1.25, 0.25, 0.05) else "skin"
        if c.z > P["chest"].z + lp_ragged(c, 0.0, 0.07, 0.09) and c.z < P["neck"].z + 0.03 and (c.x < -0.02 + 0.1 * (c.y > 0.05) or c.y > 0.1):
            return "oilskin"
        if c.z < hz + 0.02 and abs(c.x) < 0.42:
            end = kz - 0.07 if c.x > 0 else 0.3
            if c.z > lp_ragged(c, end, 0.07, 0.04) and lp_along(c, P, "wrist.L", "fingers.L")[0] > 0.1:
                return "trousers"
        return "skin"
    lp_dress(fig, rule, M, {"oilskin": (0.02, 0.014, 0.08), "trousers": (0.012, 0.01, 0.07)})
    clay = [fig]
    # The belly: a great sagging bag that hangs out over the waistband, and the rolls
    # above it.
    belly = blob("belly", P["spine"] + Vector((0, -0.12, -0.05)), (0.3, 0.27, 0.27), 28, 18, M["skin"])
    bc = P["spine"] + Vector((0, -0.12, -0.05))

    def sag(co, n):
        r = co - bc
        if r.z < 0:
            co.z -= 0.11 * (-r.z / 0.27) * max(0.0, -r.y / 0.27 + 0.4)
            co.y -= 0.05 * (-r.z / 0.27) * max(0.0, -r.y / 0.27)
        else:
            # Slack above, the weight all gone to the bottom of the bag.
            co.y += 0.07 * (r.z / 0.27) * max(0.0, -r.y / 0.27)
        # A split navel and a crease down the middle.
        co.y += 0.03 * gauss(math.hypot(r.x, r.z + 0.06), 0.03) + 0.012 * gauss(r.x, 0.02) * max(0.0, -r.y / 0.27)
        return co
    clay.append(roughen(lp_shape(belly, sag), 0.012, 0.12))
    for s in (1, -1):
        br = blob("breast", P["chest"] + Vector((s * 0.13, -0.15, 0.03)), (0.135, 0.09, 0.1), 16, 10, M["skin"])
        bz = P["chest"].z + 0.03
        clay.append(lp_shape(br, lambda co, n, bz=bz: co + Vector((0, 0, -0.05 * max(0.0, (P["chest"].y - 0.15 - co.y) / 0.09 + 0.6) - 0.3 * max(0.0, bz - co.z)))))
        clay.append(blob("flank", P["spine"] + Vector((s * 0.25, 0.04, -0.02)), (0.1, 0.17, 0.12), 14, 10, M["skin"]))
        clay.append(blob("roll", P["chest"] + Vector((s * 0.13, 0.16, 0.0)), (0.15, 0.09, 0.1), 14, 10, M["oilskin"]))
        clay.append(blob("heel", P["ankle." + ("L" if s > 0 else "R")] + Vector((0, 0.04, -0.045)), (0.07, 0.075, 0.055), 10, 6, M["skin"]))
    clay.append(blob("hump", P["upper"] + Vector((0, 0.1, -0.02)), (0.2, 0.11, 0.1), 16, 10, M["oilskin"]))
    clay.append(blob("goitre", P["neck"] + Vector((0, -0.08, -0.02)), (0.12, 0.085, 0.075), 14, 10, M["skin"]))
    # The left forearm blown up like a glove.
    clay.append(blob("glove", P["elbow.L"].lerp(P["wrist.L"], 0.4), (0.086, 0.088, 0.13), 14, 10, M["skin"]))
    at = lp_surface(clay)
    mid = P["chest"]
    clay += lp_barnacles(at, [(mid + Vector((0.5, -0.1, 0.25)), P["shoulder.L"]), (mid + Vector((0.3, 0.6, 0.2)), P["upper"] + Vector((0.12, 0, -0.02))),
                              (mid + Vector((0.6, 0.2, -0.1)), P["elbow.L"] + Vector((0, 0, 0.08))), (mid + Vector((0.2, -0.7, 0.0)), P["chest"] + Vector((0.14, 0, 0.02))),
                              (mid + Vector((-0.2, 0.7, -0.2)), P["spine"] + Vector((-0.1, 0, 0.0))), (mid + Vector((0.4, -0.5, -0.4)), P["hips"] + Vector((0.14, 0, 0.1)))],
                         M["barnacle"], seed=5, size=0.028)
    body = lp_fuse(name, clay, 3500, voxel=0.011)
    cuts = lp_joint_cuts(P)
    lp_cut(body, [(p, n, r * 1.6) for p, n, r in cuts])
    lp_auto(body, rig, HUMANOID_SKIN_BONES)

    C, dims = head_frame(P, hs)
    C = C + Vector((0, -0.06, -0.06))
    a, b, c = dims
    hclay, eyes, mouth = lp_face("skull", C, dims, M, {"jaw": 1.5, "chin": 0.5, "brow": 1.0, "cheeks": 2.2, "gaunt": 0.0, "gape": 1.3, "long": 0.5})
    for s in (1, -1):
        hclay.append(blob("jowl", C + Vector((s * a * 0.62, -b * 0.3, -c * 0.62)), (0.05, 0.06, 0.05), 12, 8, M["skin"]))
        mark("eye." + ("L" if s > 0 else "R"), eyes[s] + Vector((0, -0.004, 0)))
    mark("mouth", mouth + Vector((0, -0.01, 0)))
    scalp = dome("scalp", C + Vector((0, 0.02, c * 0.1)), (a * 1.03, b * 1.0, c * 1.0), cut=0.45, mat=M["hair"], segs=16, rings=10)
    hclay.append(scalp)
    head = lp_fuse("head", hclay, 560, voxel=0.0045)
    bind_rigid(head, "head")
    direct = [head]
    for side in ("L", "R"):
        direct += lp_hand(P, side, M["skin"], length=0.1, width=0.056, thick=0.028, curl=0.2, sides=4)
    # Lank hair, the oilskin's torn skirt and sleeve, the trouser legs, and wrack.
    import random
    rnd = random.Random(2)
    for ang in (-2.5, -1.7, 1.5, 2.2, 3.0):
        root = C + Vector((math.sin(ang) * a * 0.85, -math.cos(ang) * b * 0.8, c * 0.6))
        out = Vector((math.sin(ang), -math.cos(ang), 0))
        L = rnd.uniform(0.1, 0.17)
        lock = lp_ribbon("lock", [root, root + out * 0.03 + Vector((0, 0, -L * 0.5)), root + out * 0.03 + Vector((0, 0, -L))], [0.035, 0.035, 0.006], out, M["hair"])
        bind_rigid(lock, "head")
        direct.append(lock)
    for k, (ang, L) in enumerate(((1.9, 0.3), (2.6, 0.42), (-2.9, 0.34), (-2.2, 0.26), (-1.5, 0.36))):
        o = Vector((math.sin(ang), -math.cos(ang), 0))
        p, n = at(P["chest"] + Vector((0, 0, -0.02)) + o * 1.0, P["chest"] + Vector((0, 0, -0.02)))
        t = lp_tatter(p + n * 0.012, L, 0.17, M["oilskin"], k, o, segs=3, flare=0.02)
        direct.append(lp_bind(t, rig, ["chest", "spine", "hips"], power=3.0))
    for k in range(3):
        p0 = P["elbow.R"] + Vector((-0.07 + 0.05 * k, 0.07 - 0.07 * k, -0.02))
        t = lp_tatter(p0, rnd.uniform(0.14, 0.24), 0.09, M["oilskin"], k + 9, (-1, 0.5 - 0.5 * k, 0))
        direct.append(lp_bind(t, rig, ["upper_arm.R", "forearm.R"], power=3.0))
    for side, sx, z in (("L", 1, kz - 0.07), ("R", -1, 0.3)):
        for k, yy in enumerate((-1, 1)):
            p, n = at(Vector((P["knee." + side].x, yy * 0.6, z + 0.03)), Vector((P["knee." + side].x, 0, z + 0.03)))
            t = lp_tatter(p + n * 0.01, rnd.uniform(0.1, 0.17), 0.11, M["trousers"], k, (0, yy, 0))
            direct.append(lp_bind(t, rig, ["thigh." + side, "shin." + side]))
    for k, (x, y, L, bone) in enumerate(((0.2, -0.6, 0.5, "chest"), (0.3, 0.6, 0.62, "chest"), (-0.12, -0.6, 0.34, "chest"), (0.05, 0.6, 0.45, "chest"))):
        p, n = at(P["upper"] + Vector((x, y, 0.3)), P["upper"] + Vector((x, 0, -0.04)))
        w = lp_weed(p + n * 0.012 + Vector((0, 0, 0.01)), L, M["weed"], k + 30, width=0.06, face=(0, -1 if y < 0 else 1, 0), lean=(0, -0.25 if y < 0 else 0.12, 0))
        direct.append(lp_bind(w, rig, ["chest", "spine"], power=3.0))
    sources = clay + hclay + [lp_copy(o) for o in direct[1:]]
    body = join_into(body, direct)
    lp_bake(body, sources, 1024)
    print("TRIS", name, lp_tris(body))
    export(name, rig, body)


SMOTHERER_P = {"height": 1.1, "legs": 1.05, "width": 0.92, "girth": 0.62, "head": 1.0, "arms": 1.4, "fingers": 1.25, "hunch": 0.06}
SMOTHERER_R = {"hips": (0.118, 0.078), "waist": (0.086, 0.066), "ribs": (0.128, 0.095), "upper": (0.13, 0.074), "neck": 0.034,
               "shoulder": 0.046, "bicep": 0.03, "elbow": 0.031, "fore": 0.029, "wrist": 0.022,
               "hip": 0.062, "thigh": 0.047, "knee": 0.043, "calf": 0.038, "ankle": 0.029, "ball": (0.04, 0.022), "toe": (0.037, 0.015)}


def build_smotherer():
    """The Smotherer: seven feet of it, all bone. A cage of ribs over a pinched waist,
    arms that hang past its knees and end in long black fingers, a long face with the
    jaw dropped open, under a mane of wrack that hangs to its waist. Fish-belly white,
    going blue-black toward the hands and feet. It climbs the tower and wraps itself
    over the lantern."""
    name = "smotherer"
    hs = SMOTHERER_P["head"]
    _, _, P = humanoid_joints(SMOTHERER_P, skip=("head_low", "head_mid", "head_top"))
    rig = make_armature(name, P, HUMANOID_BONES)
    M = drowned_mats()
    M["skin"] = cmat("skin", (0.54, 0.60, 0.60), (0.74, 0.78, 0.74), scale=4, mottle=(0.42, 0.46, 0.55), mamount=0.55, edge=0.9, grade=0.1)
    M["stain"] = cmat("stain", (0.10, 0.13, 0.17), (0.22, 0.27, 0.31), scale=6, edge=1.4)
    M["shroud"] = cmat("shroud", (0.13, 0.12, 0.10), (0.27, 0.24, 0.19), scale=5, edge=1.3, mottle=(0.14, 0.2, 0.12), pattern='DIAGONAL', pscale=90, pstrength=0.2)
    hz, kz = P["hips"].z, P["knee.L"].z
    fig = lp_figure(name + "_clay", P, SMOTHERER_R)

    def bones(co, n):
        # Ribs, a hollow belly, the breastbone.
        if P["spine"].z + 0.03 < co.z < P["upper"].z - 0.05 and abs(co.x) < 0.125:
            rib = 0.5 + 0.5 * math.sin((co.z - P["spine"].z + 0.012 * abs(co.x) / 0.1) * 2 * math.pi / 0.05)
            co = co - n * 0.014 * rib * min(1.0, abs(co.x) / 0.025)
        if hz + 0.06 < co.z < P["chest"].z - 0.02 and co.y < 0.0:
            co.y += 0.03 * gauss(co.z - (P["spine"].z + 0.0), 0.08) * gauss(co.x, 0.07)
        return co
    lp_shape(fig, bones)

    def rule(c):
        side = "L" if c.x > 0 else "R"
        d2, t2 = lp_along(c, P, "elbow." + side, "wrist." + side)
        if d2 < 0.06 and t2 > lp_ragged(c, 0.5, 0.3, 0.03):
            return "stain"
        if c.z < lp_ragged(c, 0.36, 0.1, 0.03):
            return "stain"
        if hz - 0.2 < c.z < hz + lp_ragged(c, 0.05, 0.03, 0.04) and abs(c.x) < 0.2 and lp_along(c, P, "elbow." + side, "wrist." + side)[0] > 0.07:
            return "shroud"
        return "skin"
    lp_dress(fig, rule, M, {"shroud": (0.014, 0.01, 0.05)})
    clay = [fig]
    # The knobs of the spine, shoulder blades like plates, hip bones, collar bones.
    for k in range(9):
        z = lerp_f(hz + 0.04, P["upper"].z + 0.02, k / 8)
        y = 0.07 + 0.028 * math.sin(math.pi * k / 8) + 0.012 * (k / 8)
        clay.append(blob("knob", (0, y - 0.006, z), (0.015, 0.018, 0.02), 8, 6, M["skin"]))
    for s in (1, -1):
        clay.append(blob("blade", P["upper"] + Vector((s * 0.075, 0.06, -0.075)), (0.05, 0.022, 0.085), 12, 8, M["skin"]))
        clay.append(tube("collar", P["upper"] + Vector((s * 0.02, -0.06, 0.028)), P["shoulder." + ("L" if s > 0 else "R")] + Vector((0, -0.015, 0.03)), 0.014, 0.017, 8, M["skin"]))
        clay.append(blob("heel", P["ankle." + ("L" if s > 0 else "R")] + Vector((0, 0.022, -0.06)), (0.03, 0.036, 0.034), 10, 6, M["stain"]))
        for j in ("elbow", "knee"):
            clay.append(blob("joint", P[j + "." + ("L" if s > 0 else "R")] + Vector((0, 0.012 if j == "elbow" else -0.014, 0)), (0.031, 0.034, 0.04) if j == "elbow" else (0.042, 0.045, 0.052),
                             10, 6, M["skin"]))
    shroud = lp_loft("shroud", [(P["hips"] + Vector((0, 0, 0.06)), 0.118, 0.082), (P["hips"] + Vector((0, 0.005, -0.06)), 0.132, 0.096),
                                (P["hips"] + Vector((0.02, 0.008, -0.16)), 0.125, 0.1)], 12, M["shroud"])
    clay.append(roughen(subdivide(shroud, 3), 0.03, 0.06))
    body = lp_fuse(name, clay, 3300, voxel=0.007)
    lp_cut(body, lp_joint_cuts(P))
    lp_auto(body, rig, HUMANOID_SKIN_BONES)

    C, dims = head_frame(P, hs)
    dims = (dims[0] * 0.85, dims[1], dims[2] * 1.25)
    C = C + Vector((0, -0.03, 0.02))
    a, b, c = dims
    hclay, eyes, mouth = lp_face("skull", C, dims, M, {"jaw": 0.75, "chin": 1.3, "brow": 1.9, "cheeks": 1.5, "gaunt": 2.8, "gape": 2.0, "long": 1.7})
    for s in (1, -1):
        mark("eye." + ("L" if s > 0 else "R"), eyes[s] + Vector((0, -0.004, 0)))
    mark("mouth", mouth + Vector((0, -0.01, 0)))
    hclay.append(roughen(dome("scalp", C + Vector((0, 0.012, c * 0.05)), (a * 1.07, b * 1.05, c * 1.04), cut=0.42, mat=M["weed"], segs=18, rings=12), 0.006, 0.02))
    head = lp_fuse("head", hclay, 520, voxel=0.0045)
    bind_rigid(head, "head")
    direct = [head]
    for side in ("L", "R"):
        direct += lp_hand(P, side, M["stain"], length=0.2, width=0.034, thick=0.014, curl=0.45, sides=3)
    # The mane: long fronds from the crown, parted over the face, to the waist behind.
    import random
    rnd = random.Random(4)
    n = 13
    for k in range(n):
        ang = -math.pi + 2 * math.pi * (k + 0.5) / n
        front = abs(ang) < 1.0
        if abs(ang) < 0.55:
            continue
        out = Vector((math.sin(ang), -math.cos(ang), 0))
        root = C + Vector((out.x * a * 0.8, out.y * b * 0.8 + 0.01, c * (0.7 if not front else 0.55)))
        side = not front and abs(ang) < 2.2
        L = rnd.uniform(0.2, 0.3) if front else rnd.uniform(0.3, 0.42) if side else rnd.uniform(0.55, 0.85)
        drop = [0.0, 0.2, 0.45, 0.72, 1.0]
        push = a * (0.5 if front else 0.7)
        pts = [root + out * (push * math.sin(math.pi * min(1.0, u * 1.6) * 0.5)) + Vector((0.012 * math.sin(k * 2.1 + u * 5.0), 0, -L * u)) for u in drop]
        if not front and not side:
            for q in pts[2:]:
                # Lie it down the back: nothing hangs through the body.
                q.y = max(q.y, 0.105 + 0.03 * abs(q.x) / 0.1)
        fr = lp_ribbon("mane", pts, [0.05, 0.062, 0.058, 0.045, 0.012], out, M["weed"], fork=0.05)
        if front or side:
            bind_rigid(fr, "head")
            direct.append(fr)
        else:
            direct.append(lp_bind(fr, rig, ["head", "neck", "chest", "spine"], power=3.0))
    # The shroud's hem in strips.
    for k in range(7):
        ang = -math.pi + 2 * math.pi * (k + 0.5) / 7
        o = Vector((math.sin(ang), -math.cos(ang), 0))
        t = lp_tatter(P["hips"] + Vector((o.x * 0.125, o.y * 0.1 + 0.008, -0.13)), rnd.uniform(0.2, 0.62), 0.11, M["shroud"], k, o, segs=4, flare=0.02)
        direct.append(lp_bind(t, rig, ["hips", "thigh.L", "thigh.R"], power=3.0))
    sources = clay + hclay + [lp_copy(o) for o in direct[1:]]
    body = join_into(body, direct)
    lp_bake(body, sources, 1024, extrude=0.02)
    print("TRIS", name, lp_tris(body))
    export(name, rig, body)


# ---------------------------------------------------------------- crab, squid and eel

def bind_parts(parts, bone):
    for o in parts:
        bind_rigid(o, bone)
    return parts


def lp_rigid(name, clay, tris, bone, voxel=0.012):
    """A faceted rigid part (a shell, a claw) fused from clay and bound to one bone."""
    ob = lp_fuse(name, clay, tris, voxel)
    bind_rigid(ob, bone)
    return ob


def lp_finish(name, rig, parts, sources, size=1024, extrude=0.03):
    """Join low-poly parts that already carry their weights, paint them from the clay
    and export with the rig."""
    body = join_into(parts[0], parts[1:]) if len(parts) > 1 else parts[0]
    body.name = name
    mod = body.modifiers.new("rig", 'ARMATURE')
    mod.object = rig
    body.parent = rig
    lp_bake(body, sources, size, extrude=extrude)
    print("TRIS", name, lp_tris(body))
    export(name, rig, body)
    return body


def build_crab():
    """The Armoured Crab: a shore crab the size of a rowing boat. A broad carapace,
    widest toward the front and toothed along both shoulders, cut by the grooves all
    crabs carry, crusted with barnacles and trailing wrack; a harpoon somebody once put
    in it, still there. Six plated legs. On its right a crusher claw as big as its
    body's front, on its left a small quick one."""
    name = "crab"
    M = {
        "shell": cmat("shell", (0.2, 0.085, 0.065), (0.4, 0.18, 0.11), scale=3, mottle=(0.16, 0.14, 0.09), mscale=4, mamount=0.75, edge=1.4,
                      speck=(0.55, 0.36, 0.22), sscale=16, samount=0.25, top=0.3),
        "claw": cmat("claw", (0.34, 0.12, 0.07), (0.6, 0.27, 0.13), scale=3, mottle=(0.2, 0.1, 0.07), mamount=0.5, edge=1.5,
                     speck=(0.75, 0.5, 0.3), sscale=18, samount=0.4, top=0.3),
        "under": cmat("under", (0.55, 0.46, 0.34), (0.76, 0.66, 0.5), scale=5, edge=1.2, mottle=(0.5, 0.3, 0.2)),
        "tips": cmat("tips", (0.03, 0.03, 0.03), (0.11, 0.09, 0.08), edge=1.5),
        "rust": cmat("rust", (0.2, 0.1, 0.06), (0.45, 0.24, 0.12), scale=14, edge=1.6, mottle=(0.1, 0.09, 0.09)),
        "barnacle": cmat("barnacle", (0.62, 0.60, 0.52), (0.86, 0.84, 0.74), scale=20, edge=1.6),
        "eye": cmat("eye", (0.02, 0.02, 0.02), (0.06, 0.05, 0.05), edge=0.6),
        "weed": cmat("weed", (0.07, 0.12, 0.05), (0.17, 0.22, 0.08), scale=9, edge=0.6, mottle=(0.2, 0.13, 0.06), mamount=0.6, top=0.1),
    }
    P = {"body_h": Vector((0, 0.35, 0.58)), "body_t": Vector((0, -0.35, 0.58))}
    bones = [("body", "body_h", "body_t", None)]
    for s, side in ((1, "L"), (-1, "R")):
        for i in range(3):
            hip = Vector((s * 0.6, -0.28 + 0.3 * i, 0.5))
            knee = Vector((s * 1.0, -0.34 + 0.34 * i, 0.78))
            tip = Vector((s * 1.38, -0.42 + 0.4 * i, 0.02))
            P[f"hip{i}{side}"], P[f"knee{i}{side}"], P[f"tip{i}{side}"] = hip, knee, tip
            bones += [(f"leg{i}.{side}", f"hip{i}{side}", f"knee{i}{side}", "body"),
                      (f"leg{i}.{side}.tip", f"knee{i}{side}", f"tip{i}{side}", f"leg{i}.{side}")]
    P["arm0R"], P["arm1R"], P["clawR"] = Vector((-0.5, -0.45, 0.55)), Vector((-0.78, -0.92, 0.62)), Vector((-0.74, -1.5, 0.6))
    P["arm0L"], P["arm1L"], P["clawL"] = Vector((0.5, -0.45, 0.55)), Vector((0.66, -0.82, 0.55)), Vector((0.62, -1.08, 0.5))
    for side in ("L", "R"):
        bones += [(f"claw_arm.{side}", f"arm0{side}", f"arm1{side}", "body"), (f"claw.{side}", f"arm1{side}", f"claw{side}", f"claw_arm.{side}")]
    rig = make_armature(name, P, bones)

    # The carapace.
    cc = Vector((0, 0.02, 0.62))
    cara = blob("carapace", cc, (0.86, 0.66, 0.3), 56, 28, M["shell"])

    def shell(co, n):
        r = co - cc
        u, v, w = r.x / 0.86, r.y / 0.66, r.z / 0.3
        # Widest ahead of the middle, drawn in toward the back; a straight brow.
        r.x *= (1.0 + 0.12 * min(1.0, -v * 1.5)) if v < 0 else (1.0 - 0.3 * v * v)
        if v < 0:
            r.y *= 0.84 + 0.16 * min(1.0, abs(u) * 1.4)
        # Flat underneath, a hard rim.
        if w < 0:
            r.z *= 0.5
        r.x *= 1.0 + 0.05 * gauss(w, 0.22)
        r.y *= 1.0 + 0.05 * gauss(w, 0.22)
        if w > 0:
            # The grooves: an H across the back, and the swellings between.
            g = gauss(abs(u) - 0.26, 0.045) * (1.0 if -0.35 < v < 0.5 else 0.0) + gauss(v + 0.02, 0.06) * (1.0 if abs(u) < 0.26 else 0.0)
            g += 0.7 * gauss(abs(u) - 0.55 - 0.3 * v, 0.04) * (1.0 if v < 0.2 else 0.0)
            r.z -= 0.035 * min(1.0, g) * w
            r.z += 0.03 * (gauss(math.hypot(u, v + 0.35), 0.2) + gauss(math.hypot(abs(u) - 0.45, v - 0.2), 0.2)) * w
        return cc + r
    lp_shape(cara, shell)
    under = blob("under", (0, 0.0, 0.47), (0.74, 0.56, 0.15), 28, 12, M["under"])
    body_clay = [cara, under]
    # Teeth: five down each shoulder, three small ones between the eyes.
    for s in (1, -1):
        for k in range(5):
            a = math.radians(26 + 15 * k)
            rim = Vector((s * math.sin(a) * 0.95, -math.cos(a) * 0.6 + 0.02, 0.6))
            out = Vector((s * math.sin(a) * 0.6, -math.cos(a) - 0.5, 0.06)).normalized()
            body_clay.append(tube("tooth", rim - out * 0.06, rim + out * (0.13 - 0.012 * k), 0.075, 0.004, 8, M["shell"]))
    for x in (-0.08, 0.0, 0.08):
        body_clay.append(tube("brow", Vector((x, -0.52, 0.62)), Vector((x, -0.66, 0.6)), 0.05, 0.006, 8, M["shell"]))
    # Eyes on stalks, mouthparts, the tail flap.
    for s in (1, -1):
        st0, st1 = Vector((s * 0.17, -0.5, 0.68)), Vector((s * 0.21, -0.6, 0.98))
        body_clay.append(tube("stalk", st0, st1, 0.075, 0.045, 8, M["shell"]))
        body_clay.append(blob("eye", st1 + Vector((0, -0.01, 0.03)), (0.062, 0.062, 0.062), 10, 8, M["eye"]))
        mark("eye." + ("L" if s > 0 else "R"), st1 + Vector((0, -0.06, 0.03)))
        body_clay.append(box("jawplate", (s * 0.075, -0.6, 0.47), (0.13, 0.07, 0.17), M["under"], 0.02, rot=(0.2, 0, s * 0.12)))
        for i in range(3):
            body_clay.append(blob("socket", P[f"hip{i}{'L' if s > 0 else 'R'}"] + Vector((-s * 0.02, 0, 0)), (0.1, 0.1, 0.09), 10, 6, M["under"]))
    body_clay.append(box("flap", (0, 0.5, 0.42), (0.3, 0.3, 0.06), M["under"], 0.02, rot=(-0.25, 0, 0)))
    at = lp_surface([cara])
    top = cc + Vector((0, 0, 1.5))
    body_clay += lp_barnacles(at, [(top + Vector((x, y, 0)), cc + Vector((x, y, 0))) for x, y in ((0.42, 0.22), (-0.5, 0.05), (0.1, 0.42), (-0.2, -0.3), (0.6, -0.12), (-0.05, 0.1))],
                              M["barnacle"], seed=3, size=0.05)
    body = lp_rigid("crab", body_clay, 1900, "body", voxel=0.014)
    parts, clay = [body], list(body_clay)
    # A harpoon head rusted into the shell, and wrack trailing off the back.
    hp, hn = at(top + Vector((0.3, -0.08, 0)), cc + Vector((0.3, -0.08, 0)))
    hd = (Vector((0.35, 0.3, 1.0))).normalized()
    shaft = lp_loft("harpoon", [(hp - hd * 0.05, 0.022, 0.022), (hp + hd * 0.42, 0.018, 0.018), (hp + hd * 0.44, 0.03, 0.03), (hp + hd * 0.5, 0.012, 0.012)], 5, M["rust"])
    parts.append(bind_rigid(shaft, "body") or shaft)
    for k, (x, y, L) in enumerate(((-0.35, 0.5, 0.42), (0.1, 0.62, 0.5), (0.5, 0.44, 0.36))):
        p, n = at(top + Vector((x, y, 0)), cc + Vector((x, y * 0.9, 0)))
        w = lp_weed(p + Vector((0, 0.02, 0.02)), L, M["weed"], k, width=0.11, lean=(0.2 * x, 0.55, 0), face=(0, 1, 0.3))
        parts.append(bind_rigid(w, "body") or w)

    # Legs: flat plated segments, a knuckle at each joint, a black point.
    for s, side in ((1, "L"), (-1, "R")):
        for i in range(3):
            hip, knee, tip = P[f"hip{i}{side}"], P[f"knee{i}{side}"], P[f"tip{i}{side}"]
            d1, d2 = knee - hip, tip - knee
            up = lp_loft("leg", [(hip - d1 * 0.12, 0.07, 0.05), (hip + d1 * 0.3, 0.105, 0.062), (hip + d1 * 0.78, 0.09, 0.055), (knee + d1 * 0.06, 0.075, 0.06)],
                         6, M["shell"], u=(0, 0, 1))
            lo = lp_loft("shin", [(knee - d2 * 0.04, 0.07, 0.058), (knee + d2 * 0.22, 0.082, 0.052), (knee + d2 * 0.52, 0.06, 0.042), (knee + d2 * 0.58, 0.044, 0.034),
                                  (knee + d2 * 0.64, 0.052, 0.036), (knee + d2 * 0.8, 0.036, 0.026)], 6, M["shell"], u=(s, 0, 0.4))
            point = lp_loft("point", [(knee + d2 * 0.79, 0.036, 0.026), (knee + d2 * 0.9, 0.022, 0.017), (tip, 0, 0)], 5, M["tips"], u=(s, 0, 0.4), caps=(True, False))
            parts += bind_parts([up], f"leg{i}.{side}") + bind_parts([lo, point], f"leg{i}.{side}.tip")

    # Claws: the right one a crusher, the left small.
    for side, k, budget in (("R", 1.0, (220, 760)), ("L", 0.56, (120, 330))):
        sx = 1.0 if side == "L" else -1.0
        a0, a1, c = P[f"arm0{side}"], P[f"arm1{side}"], P[f"claw{side}"]
        da = a1 - a0
        arm = [tube("arm", a0 - da * 0.1, a1, 0.1 * k, 0.12 * k, 12, M["claw"]), blob("elbow", a1, (0.125 * k, 0.125 * k, 0.12 * k), 12, 8, M["claw"])]
        for j in range(3):
            q = a0 + da * (0.3 + 0.25 * j) + Vector((sx * 0.08 * k, 0, 0.06 * k))
            arm.append(tube("spine", q, q + Vector((sx * 0.07 * k, -0.02, 0.06 * k)), 0.04 * k, 0.004, 6, M["claw"]))
        parts.append(lp_rigid("claw_arm", arm, budget[0], f"claw_arm.{side}", voxel=0.012))
        d = c - a1
        L = d.length
        f = d.normalized()
        palm = blob("palm", a1 + d * 0.3, (0.23 * k, 0.5 * L * 0.72, 0.23 * k), 20, 14, M["claw"])

        def swell(co, n, mid=a1 + d * 0.3, k=k, f=f):
            r = co - mid
            # Deep behind, narrowing to the fingers; a ridge along the top.
            t = r.dot(f) / (0.4 * L)
            r.z *= 1.0 - 0.25 * max(0.0, t)
            r.z += 0.03 * k * gauss(r.x, 0.06 * k) * (1.0 if r.z > 0 else 0.0)
            return mid + r
        lp_shape(palm, swell)
        hand = [palm]
        # The fixed finger below and the moving one above, hooked toward each other.
        for sgn, r0 in ((1, 0.115), (-1, 0.095)):
            base = a1 + d * 0.5 + Vector((0, 0, sgn * 0.11 * k))
            mid = a1 + d * 0.88 + Vector((0, 0, sgn * 0.19 * k))
            end = a1 + d * 1.25 + Vector((0, 0, sgn * 0.04 * k))
            fj = [(base, (r0 * k, r0 * k * 0.9)), (mid, (r0 * k * 0.72, r0 * k * 0.6)), (end.lerp(mid, 0.35), (r0 * k * 0.42, r0 * k * 0.36)), (end, (0.012, 0.012))]
            fin = skin_body("finger", fj, [(0, 1), (1, 2), (2, 3)], levels=2)
            for m in ("claw", "tips"):
                add_mat(fin, M[m])
            paint_regions(fin, lambda cc_, n_, a1=a1, f=f, L=L: "tips" if (cc_ - a1).dot(f) > 1.0 * L else "claw", M)
            hand.append(fin)
            for j in range(4):
                q = base.lerp(mid, 0.25 + 0.25 * j) + Vector((0, 0, -sgn * r0 * k * (0.85 - 0.1 * j)))
                hand.append(blob("tooth", q, (0.03 * k, 0.035 * k, 0.035 * k), 8, 6, M["tips" if j > 1 else "under"]))
        for j in range(3):
            q = a1 + d * (0.18 + 0.16 * j) + Vector((sx * 0.1 * k, 0, 0.15 * k))
            hand.append(tube("spine", q, q + Vector((sx * 0.05 * k, -0.03, 0.08 * k)), 0.045 * k, 0.004, 6, M["claw"]))
        parts.append(lp_rigid("claw", hand, budget[1], f"claw.{side}", voxel=0.012 if k > 0.9 else 0.008))
        clay += arm + hand
    clay += [lp_copy(o) for o in parts if o.name.split(".")[0] in ("harpoon", "weed", "leg", "shin", "point")]
    lp_finish(name, rig, parts, clay, 1024)


def build_squid():
    """The Wall-Crawling Squid: a blunt arrow of a mantle with a pair of fins at its
    tail, a head that is mostly two great lidless eyes, and six heavy arms it hauls
    itself over rock with. Dusky red, freckled dark, pale underneath. (The game sets
    the glowing spots along its arms.)"""
    name = "squid"
    M = {
        "skin": cmat("skin", (0.30, 0.12, 0.15), (0.52, 0.25, 0.25), scale=3.5, mottle=(0.2, 0.1, 0.16), mamount=0.7, edge=1.3,
                     speck=(0.14, 0.05, 0.08), sscale=30, samount=0.6, top=0.3),
        "belly": cmat("belly", (0.56, 0.46, 0.44), (0.78, 0.68, 0.62), scale=5, edge=1.2, speck=(0.86, 0.8, 0.74), sscale=26, samount=0.6),
        "eye": cmat("eye", (0.015, 0.02, 0.03), (0.05, 0.06, 0.08), edge=0.5, top=0.0),
        "rim": cmat("rim", (0.5, 0.42, 0.3), (0.7, 0.6, 0.42), scale=10, edge=1.0),
    }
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
        bones += [(f"arm{i}.a", f"t{i}_0", f"t{i}_1", "mantle"), (f"arm{i}.b", f"t{i}_1", f"t{i}_2", f"arm{i}.a"),
                  (f"arm{i}.c", f"t{i}_2", f"t{i}_3", f"arm{i}.b")]
    rig = make_armature(name, P, bones)
    mj = [(Vector((0, -0.06, 0.33)), (0.2, 0.17)), (Vector((0, 0.14, 0.41)), (0.26, 0.22)), (Vector((0, 0.42, 0.5)), (0.22, 0.19)),
          (Vector((0, 0.68, 0.57)), (0.12, 0.105)), (Vector((0, 0.86, 0.61)), (0.03, 0.03))]
    mantle = skin_body("mantle", mj, [(0, 1), (1, 2), (2, 3), (3, 4)], levels=3)
    for m in ("skin", "belly"):
        add_mat(mantle, M[m])
    paint_regions(mantle, lambda c, n: "belly" if n.z < -0.45 else "skin", M)
    mantle = roughen(mantle, 0.012, 0.1)
    clay = [mantle]
    clay.append(ring("collar", (0, -0.07, 0.325), 0.185, 0.035, scale=(1.0, 1.0, 0.86), mat=M["skin"], rot=(math.radians(90 - 22), 0, 0)))
    for s in (1, -1):
        # Fins: broad kites off the tail.
        fin = lp_loft("fin", [(Vector((s * 0.06, 0.6, 0.555)), 0.14, 0.03), (Vector((s * 0.26, 0.62, 0.56)), 0.19, 0.022), (Vector((s * 0.42, 0.7, 0.55)), 0.02, 0.01)],
                      10, M["skin"], u=(0, 1, 0))
        clay.append(subdivide(fin, 1))
        clay.append(blob("eye", (s * 0.19, -0.17, 0.37), (0.085, 0.095, 0.092), 14, 10, M["eye"]))
        clay.append(ring("lid", (s * 0.165, -0.17, 0.37), 0.088, 0.022, mat=M["rim"], rot=(0, math.radians(90 - s * 0), 0)))
        mark("eye." + ("L" if s > 0 else "R"), Vector((s * 0.25, -0.2, 0.4)))
    head = blob("head", (0, -0.17, 0.3), (0.2, 0.2, 0.16), 18, 12, M["skin"])
    for m in ("belly",):
        add_mat(head, M[m])
    paint_regions(head, lambda c, n: "belly" if n.z < -0.3 else "skin", M)
    clay.append(head)
    clay.append(tube("siphon", (0, -0.2, 0.2), (0, -0.4, 0.14), 0.07, 0.05, 10, M["belly"]))
    body = lp_rigid("squid", clay, 1900, "mantle", voxel=0.011)
    parts = [body]
    for i, pts in enumerate(arms):
        d = (pts[3] - pts[0]).normalized()
        line = [pts[0] - d * 0.14 + Vector((0, 0, 0.02))]
        for k in range(3):
            for j in range(1, 4):
                line.append(pts[k].lerp(pts[k + 1], j / 3))
        rings = []
        for j, q in enumerate(line):
            u = j / (len(line) - 1)
            r = lerp_f(0.085, 0.012, u ** 0.8)
            rings.append((q + Vector((0, 0, r * 0.25)), r, r * 0.8))
        rings.append((pts[3] + d * 0.05 + Vector((0, 0, 0.03)), 0, 0))
        arm = lp_loft("arm", rings, 7, M["skin"], u=d.cross(Vector((0, 0, 1))), caps=(True, False))
        add_mat(arm, M["belly"])
        for p in arm.data.polygons:
            if p.normal.z < -0.35:
                p.material_index = 1
        parts.append(lp_bind(arm, rig, [f"arm{i}.a", f"arm{i}.b", f"arm{i}.c"], power=4.0))
    clay += [lp_copy(o) for o in parts[1:]]
    lp_finish(name, rig, parts, clay, 1024, extrude=0.025)


def export_static(name, ob):
    os.makedirs(OUT, exist_ok=True)
    if MARKERS:
        with open(os.path.join(OUT, name + ".json"), "w") as f:
            json.dump(MARKERS, f, indent=1)
        MARKERS.clear()
    activate(ob)
    path = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_apply=True,
                              export_animations=False, export_yup=True, export_image_format='AUTO')
    print("EXPORTED", path, len(ob.data.polygons), "faces")


def build_eel_head():
    """The Constrictor Eel's head: a conger's, the size of a skiff. A long wedge of
    skull, a heavy brow over small pale eyes, slack jaws full of needle teeth round a
    raw maw, gill slits, a torn fin starting behind the head, and the old scars of
    whatever it has fought. The body is drawn in the game as a tube through its coils."""
    name = "eel_head"
    M = {
        "skin": cmat("skin", (0.09, 0.13, 0.11), (0.21, 0.28, 0.22), scale=2.5, mottle=(0.3, 0.3, 0.16), mscale=3.5, mamount=0.5, edge=1.4,
                     speck=(0.3, 0.33, 0.2), sscale=7, samount=0.35, top=0.3),
        "belly": cmat("belly", (0.42, 0.42, 0.28), (0.62, 0.6, 0.4), scale=4, edge=1.2, mottle=(0.3, 0.34, 0.26)),
        "maw": cmat("maw", (0.2, 0.03, 0.04), (0.42, 0.09, 0.09), scale=8, edge=1.2),
        "teeth": cmat("teeth", (0.74, 0.72, 0.6), (0.92, 0.9, 0.8), edge=1.0),
        "eye": cmat("eye", (0.02, 0.02, 0.02), (0.05, 0.05, 0.04), edge=0.4, top=0.0),
        "gill": cmat("gill", (0.03, 0.02, 0.02), (0.12, 0.04, 0.04), edge=0.6),
        "scar": cmat("scar", (0.4, 0.36, 0.32), (0.56, 0.5, 0.44), scale=20, edge=1.0),
    }
    skull = skin_body("skull", [(Vector((0, 0.7, 0.05)), (0.55, 0.5)), (Vector((0, 0.1, 0.12)), (0.46, 0.38)),
                                (Vector((0, -0.5, 0.08)), (0.28, 0.21)), (Vector((0, -0.95, 0.04)), (0.13, 0.09))], [(0, 1), (1, 2), (2, 3)], levels=3)
    skull = roughen(skull, 0.02, 0.2)
    for m in ("skin", "belly", "maw"):
        add_mat(skull, M[m])
    paint_regions(skull, lambda c, n: ("maw" if c.y < 0.3 else "belly") if n.z < -0.45 else "skin", M)
    jaw = skin_body("jaw", [(Vector((0, 0.5, -0.2)), (0.44, 0.17)), (Vector((0, -0.25, -0.42)), (0.27, 0.1)),
                            (Vector((0, -0.84, -0.52)), (0.11, 0.06))], [(0, 1), (1, 2)], levels=3)
    for m in ("skin", "belly", "maw"):
        add_mat(jaw, M[m])
    paint_regions(jaw, lambda c, n: "maw" if n.z > 0.45 else ("belly" if n.z < 0.0 else "skin"), M)
    clay = [skull, jaw, blob("maw", (0, 0.1, -0.17), (0.3, 0.42, 0.14), 16, 10, M["maw"]),
            blob("tongue", (0, -0.2, -0.38), (0.12, 0.3, 0.05), 12, 8, M["maw"])]
    # The start of the back fin, torn; a ridge down the snout.
    crest = lp_loft("crest", [(Vector((0, -0.3, 0.3)), 0.02, 0.02), (Vector((0, 0.25, 0.47)), 0.03, 0.06), (Vector((0, 0.72, 0.5)), 0.035, 0.09)], 8, M["skin"], u=(1, 0, 0))
    clay.append(subdivide(crest, 1))
    for s in (1, -1):
        e = Vector((s * 0.29, -0.32, 0.24))
        clay.append(blob("eye", e, (0.075, 0.085, 0.075), 12, 8, M["eye"]))
        mark("eye." + ("L" if s > 0 else "R"), e + Vector((s * 0.05, -0.05, 0)))
        brow = skin_body("brow", [(e + Vector((-s * 0.1, 0.24, 0.03)), (0.08, 0.05)), (e + Vector((-s * 0.03, 0.0, 0.07)), (0.075, 0.045)), (e + Vector((-s * 0.06, -0.2, 0.0)), (0.04, 0.03))],
                         [(0, 1), (1, 2)], levels=2)
        add_mat(brow, M["skin"])
        clay.append(brow)
        clay.append(blob("cheek", (s * 0.36, 0.28, -0.04), (0.2, 0.3, 0.24), 14, 10, M["skin"]))
        clay.append(tube("nostril", (s * 0.07, -0.93, 0.1), (s * 0.1, -1.04, 0.17), 0.035, 0.028, 8, M["skin"]))
        for g in range(3):
            clay.append(box("gill", (s * (0.4 + 0.035 * g), 0.3 + 0.1 * g, 0.03), (0.04, 0.03, 0.26), M["gill"], 0.008, rot=(0, 0, s * 0.25)))
        clay.append(box("scar", (s * 0.3, -0.05 + 0.2 * s, 0.33), (0.02, 0.3, 0.03), M["scar"], 0.006, rot=(0, s * 0.5, 0.5 * s)))
    head = lp_fuse(name, clay, 2300, voxel=0.016)
    parts = [head]
    # Needle teeth along both jaws, raked back, uneven; two long fangs at the front.
    import random
    rnd = random.Random(8)
    for k in range(10):
        t = k / 9.0
        for s in (1, -1):
            L = (0.2 if k == 1 else 0.1 + 0.05 * rnd.random()) * (1.0 - 0.3 * t)
            up = Vector((s * (0.06 + 0.22 * t), -0.9 + 0.95 * t, -0.03 - 0.04 * t))
            parts.append(lp_loft("tooth", [(up + Vector((0, 0, 0.03)), 0.022, 0.022), (up + Vector((0, 0.04, -L)), 0, 0)], 4, M["teeth"], caps=(True, False)))
            lo = Vector((s * (0.05 + 0.18 * t), -0.8 + 0.9 * t, -0.47 + 0.2 * t))
            parts.append(lp_loft("tooth", [(lo - Vector((0, 0, 0.03)), 0.02, 0.02), (lo + Vector((0, 0.04, L * 0.9)), 0, 0)], 4, M["teeth"], caps=(True, False)))
    clay += [lp_copy(o) for o in parts[1:]]
    head = join_into(head, parts[1:])
    lp_bake(head, clay, 1024, extrude=0.04)
    print("TRIS", name, lp_tris(head))
    export_static(name, head)


BUILDERS = {
    "eel_head": build_eel_head,
    "crab": build_crab,
    "squid": build_squid,
    "bloated": build_bloated,
    "drowned": lambda: build_drowned("a"),
    "drowned_b": lambda: build_drowned("b"),
    "drowned_c": lambda: build_drowned("c"),
    "smotherer": build_smotherer,
    "callum_keeper": build_callum,
    "hamish_keeper": build_hamish,
    "mairi_keeper": build_mairi,
    "ewan_keeper": build_ewan,
}

if __name__ == "__main__":
    for n, fn in BUILDERS.items():
        if ONLY and n not in ONLY:
            continue
        reset()
        fn()
