"""The cover's scene, built in Blender out of the game's own models and drawn (make_cover.sh runs it).

    blender -b --factory-startup -P cover_scene.py -- work_dir width samples [layout] [front]

The work folder has sky.hdr and eye.png (sky.py) and keeper.glb (export_keeper.gd) in it, and
gets all.npy (what's drawn, on nothing), front.npy (only what stands before the name) and,
for compose.py, where the camera is and where the gun's muzzle comes in the picture.
The tower, the rocks and the keeper are in tower.py; the kraken's skin and arms in kr.py.
"""
import math, os, sys, time
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import bpy
import numpy as np
from mathutils import Matrix, Vector
import kr
from kr import Nodes, mesh, to_b, link

A = sys.argv[sys.argv.index("--") + 1:]
OUT, W, SAMPLES = A[0], int(A[1]), int(A[2])
ONLY = A[3:]
H = round(W * 500 / 630)

t0 = time.time()

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.render.engine = "CYCLES"
sc.cycles.device = "CPU"
sc.render.threads_mode = "AUTO"
sc.cycles.samples = SAMPLES
sc.cycles.use_adaptive_sampling = True
sc.cycles.adaptive_threshold = 0.02
sc.cycles.use_denoising = True
sc.cycles.max_bounces = 6
sc.cycles.diffuse_bounces = 2
sc.cycles.glossy_bounces = 3
sc.cycles.transmission_bounces = 3
sc.cycles.transparent_max_bounces = 16
sc.cycles.caustics_reflective = False
sc.cycles.caustics_refractive = False
sc.cycles.sample_clamp_indirect = 4.0
sc.render.resolution_x, sc.render.resolution_y = W, H
sc.render.film_transparent = True
sc.view_settings.view_transform = "Standard"
sc.render.image_settings.file_format = "OPEN_EXR"
sc.render.image_settings.color_depth = "16"
sc.render.image_settings.color_mode = "RGBA"

front = bpy.data.collections.new("front")
back = bpy.data.collections.new("back")
sc.collection.children.link(front)
sc.collection.children.link(back)

TOWER_AT = (-9.0, -0.2, 0.15)

# ---------------------------------------------------------------- the lens
# The kraken faces +Y; the camera stands out there, low, looking back at it.
CAM = Vector((0.0, 28.0, 3.6))
LOOK = Vector((0.0, 0.0, 8.1))
cam = bpy.data.cameras.new("cam")
cam.sensor_width = 36.0
cam.lens = 38.0
co = link(bpy.data.objects.new("cam", cam))
co.location = CAM
co.rotation_euler = (LOOK - CAM).to_track_quat("-Z", "Y").to_euler()
sc.camera = co

# ---------------------------------------------------------------- the light
w = bpy.data.worlds.new("w")
sc.world = w
w.use_nodes = True
nt = w.node_tree
bg = nt.nodes["Background"]
env = nt.nodes.new("ShaderNodeTexEnvironment")
env.image = bpy.data.images.load(os.path.join(OUT, "sky.hdr"))
mp = nt.nodes.new("ShaderNodeMapping")
tc = nt.nodes.new("ShaderNodeTexCoord")
nt.links.new(tc.outputs["Generated"], mp.inputs[0])
nt.links.new(mp.outputs[0], env.inputs[0])
nt.links.new(env.outputs[0], bg.inputs[0])
# (Its middle, where the sun is, is put behind the kraken: down -Y.)
mp.inputs["Rotation"].default_value = (0, 0, math.radians(90))
bg.inputs[1].default_value = 0.62


def sun(name, frm, colour, strength, angle):
    l = bpy.data.lights.new(name, "SUN")
    l.color, l.energy, l.angle = colour, strength, math.radians(angle)
    o = link(bpy.data.objects.new(name, l))
    o.rotation_euler = (-Vector(frm)).to_track_quat("-Z", "Y").to_euler()
    return o


def spot(name, at, to, colour, watts, size, angle=60, blend=0.6):
    l = bpy.data.lights.new(name, "SPOT")
    l.color, l.energy, l.shadow_soft_size, l.spot_size, l.spot_blend = colour, watts, size, math.radians(angle), blend
    o = link(bpy.data.objects.new(name, l))
    o.location = at
    o.rotation_euler = (Vector(to) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
    return o


# Low behind it and to either side, for the bright edge all round; and from our own side the
# lamp's light on its face.
BEHIND = [sun("behind", (0.62, -1.0, 0.50), (1.0, 0.50, 0.12), 13.0, 2.0),
    sun("behind2", (-0.95, -0.9, 0.55), (1.0, 0.42, 0.08), 9.0, 2.0)]
sun("face", (0.75, 1.0, 0.95), (0.86, 0.97, 1.0), 2.6, 9.0)
KEY = spot("keeper", (-1.0, 27.0, 5.5), (2.6, 20.2, 3.0), (1.0, 0.93, 0.78), 3600.0, 0.5, 18, 0.7)

# ---------------------------------------------------------------- the kraken
UP = 3.95            # how far it's heaved itself up out of the water
SIZE = 1.18
bpy.ops.import_scene.gltf(filepath=kr.KR + "kraken.glb")
got = {o.name: o for o in bpy.context.selected_objects if o.type == "MESH"}
hide = kr.head_material()
body = link(bpy.data.objects.new("body", None))
body.location = (0.0, 0.0, UP)
body.scale = (SIZE,) * 3
body.rotation_euler = (math.radians(-11), math.radians(0), math.radians(-6))
head_bits = []


def under(o, parent, m=Matrix()):
    o.parent = parent
    o.matrix_parent_inverse = Matrix()
    o.matrix_local = m
    o.data.materials.clear()
    o.data.materials.append(hide)
    head_bits.append(o)


under(got["head"], body)
got["arm"].hide_render = True
bpy.data.objects.remove(got["arm"])
G2B = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))    # the game's axes to these


def looking(d, up=(0, 1, 0)):
    """The game's Basis.looking_at: -z along d."""
    z = -Vector(d).normalized()
    x = Vector(up).cross(z).normalized()
    y = z.cross(x)
    return Matrix((x, y, z)).transposed().to_4x4()


eye_mat = kr.eye_material(os.path.join(OUT, "eye.png"), 1.5)
for side in (-1.0, 1.0):
    at_g = Vector((2.5 * side, 3.05, -2.75))
    gaze = Vector((0.46 * side, 0.34, -0.82)).normalized()
    # The brows slant down toward the middle of the face: more than in the game. It's angry.
    rig = Matrix.Translation(at_g) @ looking(gaze) @ Matrix.Rotation(0.45 * side, 4, "Z")
    for which, turn in (("lid_upper", 0.38), ("lid_lower", -0.56)):
        o = got[which] if side < 0 else got[which].copy()
        if side > 0:
            o.data = got[which].data
            link(o)
        under(o, body, G2B @ rig @ Matrix.Rotation(turn, 4, "X") @ G2B.inverted())
    bpy.ops.mesh.primitive_uv_sphere_add(segments=64, ring_count=32, radius=1.0)
    ball = bpy.context.object
    for p in ball.data.polygons:
        p.use_smooth = True
    ball.data.materials.append(eye_mat)
    ball.parent = body
    # The eye itself is on the keeper: down, and at us.
    look_g = Vector((0.10 * side, 0.03, -1.0)).normalized()
    r2 = Matrix.Translation(at_g) @ looking(look_g) @ Matrix.Rotation(0.12 * side, 4, "Z") @ Matrix.Scale(1.05, 4)
    ball.matrix_local = G2B @ r2 @ G2B.inverted()
    head_bits.append(ball)
# The beak, wide open, and bigger than its own: this is the poster.
mouth = Matrix.Translation(Vector((0, -0.95, -2.75)) + Vector((0, -0.45, -0.89)).normalized() * 0.15) @ looking((0, -0.45, -0.89))
under(got["beak_upper"], body, G2B @ mouth @ Matrix.Rotation(0.78, 4, "X") @ Matrix.Scale(1.35, 4) @ G2B.inverted())

# (The lower half would be down in the shadow under the mouth, where all it makes is a black patch.)
got["beak_lower"].hide_render = True

skin = kr.arm_material()
# Each arm: x, y, z, the way its suckers face (x, y, z), how thick against the usual.
# (From the front: x to the right of it is the left of the picture.)
ARMS = {
    # Up the left of the picture, its back to us at the foot, and curling in over the name.
    "a": ([(3.0, -0.4, 1.4, 0, -.4, -1), (6.4, 0.0, 0.6, .2, -.6, -1), (9.4, 0.4, 1.9, .9, -.6, -.4), (11.6, 0.9, 5.2, -.2, .9, .3), (12.0, 1.2, 9.4, -.6, 1, 0), (11.4, 1.6, 13.2, -.4, 1, -.2), (9.9, 2.2, 15.6, 0, .8, -.8), (8.0, 2.8, 15.7, .6, .8, -.6), (7.2, 3.2, 14.3, .8, .7, .3), (8.1, 3.4, 13.6, -.2, .7, .8)], 1.2, "front"),
    # Round the lighthouse, and up past the top of it.
    "b": ([(-3.0, 0.5, 1.2, 0, 0, -1), (-5.4, 2.2, .3, 0, -.5, -1), (-7.4, 3.0, 1.9, .5, -.9, -.2), (-9.3, 2.3, 3.4, .1, -1, .2), (-11.0, 0.5, 4.4, .9, -.3, .1), (-10.6, -1.9, 5.1, .5, .9, .1), (-8.4, -2.1, 5.7, -.4, .9, .1), (-6.9, -0.5, 6.3, -.9, 0, .1), (-7.6, 1.5, 6.9, -.4, -1, .1), (-9.7, 2.0, 7.6, .3, -1, .1), (-11.9, 1.7, 9.4, .8, .1, .2), (-12.9, 1.6, 12.2, .8, .8, 0), (-12.2, 1.9, 15.0, .5, .8, -.5), (-10.4, 2.4, 15.9, 0, .8, -.8), (-9.2, 2.8, 14.9, -.8, .8, 0), (-9.8, 3.0, 14.0, -.2, .8, .8)], 1.02, "front"),
    # Behind it, spread against the sun.
    "c": ([(2.6, -2.2, 1.6, 0, 1, 0), (5.0, -3.2, 3.6, -.3, 1, .3), (6.6, -3.6, 6.4, -.7, 1, .2), (7.4, -3.4, 9.0, -.5, 1, 0), (9.2, -3.0, 10.6, 0, 1, -.6), (11.0, -2.6, 10.2, .6, 1, -.3), (11.4, -2.4, 8.8, .8, 1, .3), (10.4, -2.3, 8.2, .1, 1, .8)], 0.95, "back"),
    # Lying forward through the water, backs up, one to each side.
    "e": ([(1.8, 2.2, 1.0, 0, .2, -1), (3.6, 4.0, 1.9, 0, .1, -1), (5.6, 5.6, 1.5, 0, .1, -1), (7.4, 7.2, -.1, 0, .1, -1), (8.6, 8.8, -1.6, 0, .3, -1), (9.4, 10.4, -2.4, 0, .3, -1), (10.0, 12.0, -3.0, 0, .3, -1)], 0.85, "front"),
    "f": ([(-1.6, 2.6, 0.9, 0, .2, -1), (-3.4, 5.6, 1.5, 0, .1, -1), (-5.6, 8.6, 0.9, 0, .1, -1), (-7.9, 11.0, 0.7, .4, .2, -1), (-9.6, 12.4, 1.9, .9, .5, -.2), (-9.7, 13.2, 3.7, .7, .9, 0), (-8.4, 13.9, 5.0, .1, .8, -.8), (-7.1, 14.2, 4.6, -.7, .8, -.1), (-7.2, 14.3, 3.7, -.3, .8, .7)], 0.95, "front"),
}
for k, (pts, girth, where) in ARMS.items():
    kr.arm("arm_" + k, pts, skin, girth, front if where == "front" else back, seed=ord(k), rings=300, sides=32)

# ---------------------------------------------------------------- the sea
bpy.ops.mesh.primitive_plane_add(size=1)
sea = bpy.context.object
om = sea.modifiers.new("sea", "OCEAN")
om.geometry_mode = "GENERATE"
om.repeat_x, om.repeat_y = 2, 2
om.resolution = 14 if W < 900 else 18
om.viewport_resolution = om.resolution
om.spatial_size = 62
om.size = 1.0
om.depth = 200
om.wave_scale = 1.5
om.wave_scale_min = 0.02
om.choppiness = 1.35
om.wind_velocity = 11.0
om.wave_alignment = 0.35
om.wave_direction = math.radians(70)
om.random_seed = 4
om.time = 3.1
om.use_normals = False
om.use_foam = True
om.foam_layer_name = "foam"
om.foam_coverage = 0.18
sea.location = (0, 0, 0)
m = Nodes("sea")
foam = m.n("Attribute", attribute_name="foam", attribute_type="GEOMETRY").outputs["Fac"]
pos = m.n("NewGeometry").outputs["Position"]
hgt = m.n("SeparateXYZ", {"Vector": pos}).outputs[2]
lift = m.n("MapRange", {"Value": hgt, "From Min": -1.0, "From Max": 1.3}).outputs[0]
deep = m.ramp(lift, [(0.0, (0.0, 0.045, 0.055)), (0.40, (0.0, 0.14, 0.15)), (0.70, (0.01, 0.34, 0.30)), (1.0, (0.08, 0.62, 0.48))])
rip = m.n("TexNoise", {"Vector": pos, "Scale": 2.4, "Detail": 6.0, "Roughness": 0.6}).outputs[0]
nrm = m.n("Bump", {"Height": rip, "Strength": 0.5, "Distance": 0.10}).outputs[0]
lace = m.n("TexVoronoi", {"Vector": m.n("VectorMath", {0: pos, 1: (1, 1, 0.2)}, operation="MULTIPLY").outputs[0], "Scale": 1.5}, feature="DISTANCE_TO_EDGE").outputs["Distance"]
lace2 = m.n("TexVoronoi", {"Vector": pos, "Scale": 4.2}, feature="DISTANCE_TO_EDGE").outputs["Distance"]
net = m.math("ADD", m.math("SUBTRACT", 0.6, m.math("MULTIPLY", lace, 2.4)), m.math("SUBTRACT", 0.35, m.math("MULTIPLY", lace2, 1.8)))
# White round where it comes up through the water, and where each arm does.
near = 0.0
spots = [(0.0, 0.3, 5.4), (6.6, 0.0, 2.4), (-5.6, 2.0, 2.2), (6.8, 6.7, 2.2), (-6.6, 9.8, 2.6), (3.6, 18.9, 2.7), (TOWER_AT[0], TOWER_AT[1], 4.6)]

for (x, y, r) in spots:
    d = m.n("VectorMath", {0: m.n("VectorMath", {0: pos, 1: (1, 1, 0)}, operation="MULTIPLY").outputs[0], 1: (x, y, 0)}, operation="DISTANCE").outputs["Value"]
    k = m.n("MapRange", {"Value": d, "From Min": r * 0.75, "From Max": r * 1.75, "To Min": 1.0, "To Max": 0.0}, interpolation_type="SMOOTHSTEP").outputs[0]
    near = k if near == 0.0 else m.math("MAXIMUM", near, k)
fo = m.math("ADD", m.math("MULTIPLY", foam, 1.1), m.math("MULTIPLY", near, 0.95))
fo = m.math("ADD", fo, m.math("MULTIPLY", m.math("SUBTRACT", net, 0.45), 0.9))
fo = m.n("MapRange", {"Value": fo, "From Min": 0.66, "From Max": 1.12}, interpolation_type="SMOOTHSTEP").outputs[0]
water = m.n("BsdfPrincipled", {"Base Color": deep, "Roughness": 0.10, "IOR": 1.33, "Normal": nrm, "Specular IOR Level": 0.16,
    "Emission Color": deep, "Emission Strength": 0.55})
white = m.n("BsdfPrincipled", {"Base Color": (0.42, 0.62, 0.66, 1), "Roughness": 0.85, "Normal": nrm, "Specular IOR Level": 0.0, "Emission Color": (0.55, 0.95, 1.0, 1), "Emission Strength": 0.28})
mx = m.n("MixShader", {"Fac": fo})
m.join(water.outputs[0], mx.inputs[1]); m.join(white.outputs[0], mx.inputs[2])
sea.data.materials.append(m.surface(mx.outputs[0]))
# (What the generated sea wears.)
for p in sea.data.polygons:
    p.use_smooth = True

# Spray, thrown up wherever something breaks the water: x, y, how far out, how much, how high.
rnd = np.random.RandomState(7)
SV, SF = [], []
ICO = [(0, 0, 1)] + [(.894 * math.cos(2 * math.pi * k / 5), .894 * math.sin(2 * math.pi * k / 5), .447) for k in range(5)] + [(.894 * math.cos(2 * math.pi * (k + .5) / 5), .894 * math.sin(2 * math.pi * (k + .5) / 5), -.447) for k in range(5)] + [(0, 0, -1)]
ICOF = [(0, k + 1, (k + 1) % 5 + 1) for k in range(5)] + [(k + 1, k + 6, (k + 1) % 5 + 1) for k in range(5)] + [((k + 1) % 5 + 1, k + 6, (k + 1) % 5 + 6) for k in range(5)] + [(11, (k + 1) % 5 + 6, k + 6) for k in range(5)]
ICO = np.array(ICO)
for (x, y, r, n, high) in [(6.6, 0.4, 1.7, 420, 2.6), (-5.4, 2.4, 1.6, 420, 2.4), (6.9, 6.8, 1.5, 460, 2.2), (-6.4, 9.4, 1.9, 520, 1.9), (0.2, 4.2, 3.4, 520, 1.6), (4.6, 18.0, 2.0, 420, 1.5), (-9.0, 2.4, 3.6, 420, 1.7)]:
    for _ in range(n * 5):
        a = rnd.uniform(0, 2 * math.pi)
        out = r * (0.75 + 0.55 * rnd.rand())
        up = high * rnd.rand() ** 2.6
        fly = np.array([math.cos(a) * (0.35 + 0.3 * rnd.rand()), math.sin(a) * (0.35 + 0.3 * rnd.rand()), 1.0 - 1.3 * (up / high) * rnd.rand()])
        fly /= np.linalg.norm(fly)
        at = np.array([x + math.cos(a) * (out + 0.35 * up), y + math.sin(a) * (out + 0.35 * up), 0.1 + up])
        s_ = 0.006 + 0.034 * rnd.rand() ** 4
        q = ICO * s_
        q = q + np.outer(q @ fly, fly) * rnd.uniform(0.2, 1.6)
        b0 = len(SV)
        SV.extend((at + q).tolist()); SF.extend([(b0 + i_, b0 + j_, b0 + k_) for i_, j_, k_ in ICOF])
spray = mesh("spray", SV, SF, coll=back)
sm = Nodes("spray")
sb = sm.n("BsdfPrincipled", {"Base Color": (0.9, 0.95, 0.95, 1), "Roughness": 0.25, "Emission Color": (0.85, 0.95, 1.0, 1), "Emission Strength": 0.25})
spray.data.materials.append(sm.surface(sb.outputs[0]))

exec(open(os.path.join(HERE, "tower.py")).read())

# ---------------------------------------------------------------- drawn in layers
def keep(name):
    # (As plain numbers, for the lettering and the colour: compose.py.)
    im = bpy.data.images.load(os.path.join(OUT, name + ".exr"), check_existing=False)
    a = np.empty(W * H * 4, np.float32)
    im.pixels.foreach_get(a)
    np.save(os.path.join(OUT, name + ".npy"), a.reshape(H, W, 4)[::-1].astype(np.float16))
    os.remove(os.path.join(OUT, name + ".exr"))


from bpy_extras.object_utils import world_to_camera_view
bpy.context.view_layer.update()
best = None
for o in KEEPER.children_recursive:
    if o.type == "MESH" and "gun" in (o.name + o.data.name).lower():
        for q in o.data.vertices:
            p = o.matrix_world @ q.co
            if best is None or p.y - 0.6 * p.z < best.y - 0.6 * best.z:
                best = p
# The light meant for him falls on him, and not on the rock or the sea round him.
only = bpy.data.collections.new("his light")
for o in KEEPER.children_recursive:
    only.objects.link(o)
KEY.light_linking.receiver_collection = only
# Nor do the suns behind it fall on the sea: they'd turn the foam to sand.
ashore = bpy.data.collections.new("all but the sea")
for o in bpy.data.objects:
    if o.type == "MESH" and o not in (sea, spray):
        ashore.objects.link(o)
for l_ in BEHIND:
    l_.light_linking.receiver_collection = ashore
# The shot going off.
fl = bpy.data.lights.new("shot", "POINT")
fl.color, fl.energy, fl.shadow_soft_size = (1.0, 0.62, 0.22), 420.0, 0.12
link(bpy.data.objects.new("shot", fl)).location = best + Vector((0, -0.35, 0.15))
marks = {"muzzle": best, "aim": best + Vector((-0.10, -1.0, 0.42)), "lamp": Vector(TOWER_AT) + Vector((0, 0, 11.2)), "eye": body.matrix_world @ (G2B @ Vector((-2.5, 3.05, -2.75)))}
with open(os.path.join(OUT, "marks.txt"), "w") as fh:
    for k_, p in marks.items():
        if p is not None:
            q = world_to_camera_view(sc, co, p)
            fh.write("%s %.4f %.4f\n" % (k_, q.x, 1 - q.y))
np.save(os.path.join(OUT, "lens.npy"), np.array([*CAM, *LOOK, cam.lens / cam.sensor_width], np.float64))
if "layout" in ONLY:
    sc.cycles.max_bounces = 3
sc.render.filepath = os.path.join(OUT, "all.exr")
os.makedirs(OUT, exist_ok=True)
print("built in %.1f s" % (time.time() - t0), flush=True)
bpy.ops.render.render(write_still=True)
keep("all")
print("all in %.1f s" % (time.time() - t0), flush=True)
if "front" in ONLY:
    # Only what stands in front of the name; the rest still lights it and shades it.
    for o in list(back.objects) + [sea] + BACK_THINGS + head_bits:
        o.visible_camera = False
    sc.render.filepath = os.path.join(OUT, "front.exr")
    bpy.ops.render.render(write_still=True)
    keep("front")
    print("front in %.1f s" % (time.time() - t0), flush=True)
