class_name KrakenBody
extends Node3D
## The kraken's body: how it looks and how it moves, and nothing else. No damage, no
## health, no collision, no sound, no rules: the fight's own script sets this node's
## global_position (always at sea level, in water; do not rotate it, use face()) and
## calls the functions below. It animates itself.
##
## A head (the mantle) with two huge pale eyes on the side that faces its prey, and
## eight arms rooted round it under the water. Arms 0 and 1 are the pair nearest the
## eyes (0 on its own left, 1 on its own right), then 2 and 3, 4 and 5, and 6 and 7 at
## the back: even arms on its left, odd on its right.
##
## The head, its lids, its beak and one arm are modelled in Blender
## (art/source/characters/build_kraken.py). Each arm is that one mesh swept along a curve
## in a shader (kraken_arm.gdshader), and the skin between the arms hangs from the same
## curves (kraken_web.gdshader).
##
## Every arm has two curves. `pts` (and `centres` through them) are the fight's: where
## its blows land and where it can be hit, with their timings; change those and the fight
## changes. `shown` is what is seen: it follows the first as a heavy thing on a spring
## would, the tip last, draws back before a blow, curls at its end and wraps the tower;
## by the time a blow lands the two are one. Looks belong in the second.

## An arm's slam has landed: where its tip came down.
signal slammed(arm: int, at: Vector3)
## The death animation has finished and it is under.
signal died

const ARMS := 8

# ---- sizes, in metres ----
const HEAD_RADIUS := 4.8
const HEAD_HEIGHT := 6.6
# How far down the head lies when it is under.
const HEAD_SUNK := 10.5
const EYE_RADIUS := 1.05
const EYE_AT := Vector3(2.5, 3.05, -2.75)
const ARM_LEN := 24.0
const ARM_ROOT_AT := 3.4
const ARM_ROOT_DEPTH := 0.9
const ARM_THICK := 1.45
const ARM_TIP := 0.13
# How the arm thins from root to tip: above 1 it keeps its thickness longer.
const TAPER := 1.1
# How far out an idling arm lies in the water.
const IDLE_REACH := 15.0
# An arm leaves the body outwards before it bends toward what it wants.
const OUT_PUSH := 3.5
# What is left of a severed arm, as a share of its length.
const STUMP := 0.4

# ---- the fight's curve through each arm ----
const CTRL := 9
const RINGS := 24
const HIT_POINTS := 8
# The ground under an arm's point is asked of the terrain again only when the point has
# moved this far (metres): asking is the dearest thing an arm does.
const GROUND_STEP := 0.35

# ---- what is seen ----
const ART := "res://art/characters/kraken/"
## Points along the curve an arm is swept along (POINTS in kraken_arm.gdshader).
const SPINE := 33
const FINE := 44
## The arm's length and which way its mouth lies, as modelled (build_kraken.py).
const ARM_NATURAL := 20.0
const BEAK_AT := Vector3(0.0, -0.95, -2.75)
const BEAK_DIR := Vector3(0.0, -0.45, -0.89)
## How quickly the seen arm follows the fight's, at its root and at its tip, and how much
## it swings past (1 is not at all).
const FOLLOW_ROOT := 12.0
const FOLLOW_TIP := 4.6
const FOLLOW_DAMP := 0.62
## The seen arm is never further from the fight's than this.
const FOLLOW_MOST := 3.0
## From here to its tip an arm can curl.
const CURL_FROM := 19
## The most any arm turns, in radians for each metre along it.
const BEND_MOST := 0.75
## The skin between arms: how far out along them it runs, in points of the curve.
const WEB_REACH := 15.5
const WEB_POINTS := 18
## The arms in order round it, for the skin between them.
const ROUND := [6, 4, 2, 0, 1, 3, 5, 7]

# ---- timings, in seconds ----
const SLAM_TIME := 0.25
const SLAM_LIE := 1.2
const SEVER_THRASH := 1.1
const SEVER_WITHDRAW := 0.9
const FLASH_TIME := 0.16
const TURN_RATE := 1.3
const EYE_GLOW := 0.8
## How long a blink takes (s).
const BLINK := 0.3
const MILKY := Color(0.60, 0.64, 0.66)
## What runs in it: dark, and blue-green in a light. (Any paler and a burst of it seen from
## above was a frost fern.)
const ICHOR := Color(0.13, 0.27, 0.25)
# Blinded, its hide blanches: every colour on it is multiplied toward this.
const BLANCH := Color(1.25, 1.22, 1.16)

# Degrees round from the way it faces, for each arm's root.
const ARM_ANGLES := [-22.5, 22.5, -67.5, 67.5, -112.5, 112.5, -157.5, 157.5]

enum Order { REST, REACH }
enum Act { NONE, WINDUP, STRIKE, LIE, THRASH, WITHDRAW, GONE, REGROW, RECOIL }
## A recoiling arm (fire, or a light held on it) whips about for this long, then sinks.
const RECOIL_WHIP := 0.55
## How high the last-gasp rear lifts the head and the roots of its arms.
const REAR_UP := 5.0
const WOUND := Color(0.45, 1.0, 0.5)
## No nearer the tip than this: past it there's nothing thick enough to be torn open.
const WOUND_LAST := 0.95

## One arm: where its control points are, what it has been told, and what it is doing.
class Arm:
	var pts := PackedVector3Array()
	var from := PackedVector3Array()
	var to := PackedVector3Array()
	var centres := PackedVector3Array()
	var order := 0
	var order_at := Vector3.ZERO
	var act := 0
	var act_t := 0.0
	var act_len := 0.0
	var slam_at := Vector3.ZERO
	var grown := 1.0
	var stump := false
	var fall := 0.0
	var phase := 0.0
	var spray_t := 0.0
	var out := Vector3.FORWARD
	var near_land := false
	# How far each point of the seen arm is held up off the ground.
	var lift := PackedFloat32Array()
	# How far it is drawn aside to lie under its wound mark, and about which point.
	var pull := Vector3.ZERO
	var pull_speed := Vector3.ZERO
	var pull_at := 16.0
	# How far the corners its points make are rounded off: not at all as a blow lands.
	var smooth := 1.0
	var ground := PackedFloat32Array()
	var ground_at := PackedVector2Array()
	var lag := 0.0
	var drawn := false
	## How long it lies where a slam put it.
	var lie := SLAM_LIE
	## Where its wound mark (the place it can be cut) shows, or INF for none.
	var wound := Vector3.INF
	## How far open it is (0 to 1), and where along the arm it is (0 to 1).
	var raw := 0.0
	var wound_at := 0.8
	var mark: MeshInstance3D
	var inst: MeshInstance3D
	# What is seen: its points, how fast they move, where a blow began, the curve.
	var shown := PackedVector3Array()
	var speed := PackedVector3Array()
	var whip := PackedVector3Array()
	var spine := PackedVector3Array()
	var back := PackedVector3Array()
	var mat: ShaderMaterial
	var curl := 0.0
	var curl_speed := 0.0
	var grip := 0.0
	var wet := 1.0
	var showing := false
	var lay := 0.0
	var bent := 0.0

## Its side, measured all round at so many heights up it (metres, its own frame), out from a
## middle that's this far back from where it turns.
const SIDES := 24
const LEVELS := 24
const SIDE_LOW := -2.7
const SIDE_STEP := 0.4
const MIDDLE := 1.5
## In how many places round it the head's told how high the sea is.
const PLACES := 12
static var _sides: Array[PackedFloat32Array] = []
var _round := PackedFloat32Array()
var _through := PackedVector3Array()
var _water := PackedFloat32Array()
var _white := 0.0
var _was_white := false

## 0 under the water, 1 fully up.
var risen := 0.0
## Tunable: read once, when the body is built.
var eye := Color(1.0, 0.80, 0.30)

var _arms: Array[Arm] = []
var _goal := PackedVector3Array()
var _landed: Array = []
var _t := 0.0
var _frame := 0
var _rise_dir := 0.0
var _emerge := 0.0
var _yaw := 0.0
var _yaw_goal := 0.0
var _turn := Basis.IDENTITY
var _blind_on := false
var _blind := 0.0
var _aside := 1.0
var _roar_t := 0.0
var _roar_len := 1.0
var _roar := 0.0
var _die_t := -1.0
var _die_len := 7.0
var _fall_at := PackedFloat32Array()
var _dead := false
var _flash_t := 0.0
var _splash_t := 0.0
var _runoff_t := 0.0
var _blink_t := 5.0
var _blink_len := BLINK
var _rear_t := 0.0
var _rear_len := 1.0
var _rear := 0.0

var _pivot: Node3D
var _head: Node3D
var _meshes := {}
var _head_mat: ShaderMaterial
var _lid_mat: ShaderMaterial
var _eye_mat: ShaderMaterial
var _web_mats: Array[ShaderMaterial] = []
var _webs: Array[MeshInstance3D] = []
var _web_reach := PackedFloat32Array()
var _eyes: Array[Node3D] = []
var _lids: Array = []
var _glints: Array[MeshInstance3D] = []
var _jaw: Array[Node3D] = []
var _gape := 0.0
var _runoff: GPUParticles3D
var _drips: GPUParticles3D
var _drip_t := 0.0
var _pieces: Array = []
# The lighthouse's foot, while an arm has hold of it.
var _tower := Vector3.ZERO
# The bag of the mantle, trailing after the rest: where it has got to and its speed.
var _bag := Vector3.INF
var _bag_v := Vector3.ZERO
func _ready() -> void:
	_goal.resize(CTRL)
	_fall_at.resize(ARMS)
	_load_art()
	_build_head()
	_build_arms()
	_step(0.0)

func _process(delta: float) -> void:
	_step(delta)

func _exit_tree() -> void:
	SeaWaves.stand_beast(Vector2.ZERO, 0.0, _round, _through, 0.0)

# ---- what the fight asks of it ----

## Brings it up out of the water over `time` seconds, water streaming off it.
func rise(time: float = 6.0) -> void:
	_dead = false
	_die_t = -1.0
	_rise_dir = 1.0 / maxf(time, 0.1)
	_swell(2.0)

## Takes it under over `time` seconds.
func sink(time: float = 5.0) -> void:
	_rise_dir = -1.0 / maxf(time, 0.1)

## Turns the head (it eases round) so the eyes look at the point.
func face(point: Vector3) -> void:
	var to := point - global_position
	if absf(to.x) + absf(to.z) > 0.01:
		_yaw_goal = atan2(-to.x, -to.z)

## Its eyes shut, to be opening again this long from now, and as slowly as that.
func open_eyes(after: float, slowly: float) -> void:
	_blink_t = after - slowly
	_blink_len = 2.0 * slowly

## Where the two eyes are (its own left eye first).
func eye_points() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for e in _eyes:
		out.append(e.global_position)
	return out

## That arm's tip works its way toward the point and holds near it, arching up and over.
func arm_reach(arm: int, target: Vector3) -> void:
	var a := _arms[arm]
	a.order = Order.REACH
	a.order_at = target

## Lets the arm go back to idling in the water round the body.
func arm_rest(arm: int) -> void:
	_arms[arm].order = Order.REST

## Rears the arm high over the target for `windup` seconds, whips it down in a quarter
## of a second, emits `slammed`, lies there a moment, then goes back to what it was
## doing. Ignored if the arm is already slamming, is not out, or the kraken is blinded,
## dying or under. Being blinded in the wind-up calls the slam off (no signal).
## `lie` is how long it lies there before it lifts again.
func arm_slam(arm: int, target: Vector3, windup: float = 1.2, lie: float = SLAM_LIE) -> void:
	var a := _arms[arm]
	if a.act != Act.NONE or _blind_on or _die_t >= 0.0 or _dead or _emerge < 0.5 or _rear > 0.05:
		return
	a.act = Act.WINDUP
	a.act_t = 0.0
	a.act_len = maxf(windup, 0.05)
	a.slam_at = target
	a.lie = maxf(lie, 0.1)

## The arm flinches from fire or a light held on it: it whips about, then pulls back
## under the water for `time` seconds, and then comes out to idle again. Calls off a
## slam it was winding up or lying after. Ignored for an arm cut back or regrowing.
func recoil(arm: int, time: float = 2.5) -> void:
	var a := _arms[arm]
	if a.act >= Act.THRASH and a.act != Act.RECOIL:
		return
	a.act = Act.RECOIL
	a.act_t = 0.0
	a.act_len = maxf(time, RECOIL_WHIP + 0.1)
	a.spray_t = 0.0
	a.order = Order.REST

## True while the arm is recoiling.
func arm_recoiling(arm: int) -> bool:
	return _arms[arm].act == Act.RECOIL

## Tears a glowing wound in the arm at `at` (a point on it), the place it can be cut;
## Vector3.INF closes it.
func set_wound(arm: int, at: Vector3) -> void:
	_arms[arm].wound = at

## The last gasp: it heaves its whole head up out of the sea on its arms, arms flung
## wide, for `time` seconds, then drops back. No slams while it is up.
func rear(time: float = 8.0) -> void:
	_rear_len = maxf(time, 0.5)
	_rear_t = _rear_len
	_swell(2.6)

## True while it is reared up (or still coming down).
func is_reared() -> bool:
	return _rear > 0.05

## True while the arm is winding up, coming down, or lying where it landed.
func arm_busy(arm: int) -> bool:
	var act := _arms[arm].act
	return act == Act.WINDUP or act == Act.STRIKE or act == Act.LIE

## Where the arm's tip is.
func arm_tip(arm: int) -> Vector3:
	var a := _arms[arm]
	return a.centres[RINGS - 1] if _arm_shows(a) else _root(arm)

## Eight points along the arm from its root to its tip (none while it is under).
func arm_points(arm: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	var a := _arms[arm]
	if not _arm_shows(a):
		return out
	for k in HIT_POINTS:
		out.append(a.centres[roundi(float(k) / float(HIT_POINTS - 1) * float(RINGS - 1))])
	return out

## The whole line of an arm, root to tip (empty while it isn't showing), and how thick it
## is at the k'th of those points: for what it knocks down as it goes.
func arm_line(arm: int) -> PackedVector3Array:
	return _arms[arm].centres if _arm_shows(_arms[arm]) else PackedVector3Array()

static func arm_thick(k: int) -> float:
	return lerpf(ARM_THICK, ARM_TIP, pow(float(k) / float(RINGS - 1), TAPER))

## False from the moment the arm is severed until it has grown all the way back.
func arm_out(arm: int) -> bool:
	return _arms[arm].act < Act.THRASH and not _dead

## The arm is cut back: the stump thrashes and sprays, then withdraws under the water.
func sever(arm: int) -> void:
	var a := _arms[arm]
	if a.act == Act.THRASH or a.act == Act.WITHDRAW or a.act == Act.GONE:
		return
	_drop_piece(a)
	a.act = Act.THRASH
	a.act_t = 0.0
	a.spray_t = 0.0
	a.stump = true

## Brings a severed arm back out over `time` seconds.
func regrow(arm: int, time: float = 10.0) -> void:
	var a := _arms[arm]
	if a.act < Act.THRASH or a.act == Act.REGROW or a.act == Act.RECOIL:
		return
	a.act = Act.REGROW
	a.act_len = maxf(time, 0.1)
	a.stump = false
	a.grown = 0.0

## The lamp is in its eyes: they screw shut and go milky, the head recoils and turns
## aside, and every arm goes slack and drops where it is, until this is turned off.
func set_blinded(on: bool) -> void:
	if on == _blind_on:
		return
	_blind_on = on
	if on:
		_aside = -_aside
		for a in _arms:
			a.fall = 0.0
			if a.act == Act.WINDUP or a.act == Act.STRIKE or a.act == Act.LIE:
				a.act = Act.NONE

## A brief pale flash over the head when it is hit.
func hurt_flash() -> void:
	if Settings.calm_lights:
		return
	_flash_t = FLASH_TIME

## Rears up, arms spread wide, for a roar.
func roar_pose(time: float = 2.5) -> void:
	_roar_len = maxf(time, 0.2)
	_roar_t = _roar_len

## Death: the arms thrash and fall one by one, the head rolls, it slides under; then
## `died` is emitted.
func die(time: float = 7.0) -> void:
	if _die_t >= 0.0 or _dead:
		return
	_die_len = maxf(time, 0.5)
	_die_t = 0.0
	_blind_on = false
	var turn := randi() % ARMS
	for i in ARMS:
		_fall_at[(i * 3 + turn) % ARMS] = _die_len * (0.14 + 0.36 * float(i) / float(ARMS - 1))
		var a := _arms[i]
		if a.act == Act.WINDUP or a.act == Act.STRIKE or a.act == Act.LIE:
			a.act = Act.NONE

# ---- building it ----

func _load_art() -> void:
	var scene: Node = (load(ART + "kraken.glb") as PackedScene).instantiate()
	for n in scene.find_children("*", "MeshInstance3D", true, false):
		_meshes[String(n.name)] = (n as MeshInstance3D).mesh
	scene.free()

func _shader(file: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://scenes/enemies/" + file)
	return m

func _build_head() -> void:
	_pivot = Node3D.new()
	add_child(_pivot)
	_head = Node3D.new()
	_pivot.add_child(_head)
	_head_mat = _shader("kraken_head.gdshader")
	_head_mat.set_shader_parameter("albedo_tex", Look.mipped(ART + "kraken_head_albedo.png"))
	_head_mat.set_shader_parameter("normal_tex", Look.mipped(ART + "kraken_head_normal.png"))
	_lid_mat = _head_mat.duplicate()
	_head_mat.set_shader_parameter("soft", 1.0)
	var mantle := _part("head", _head_mat, _head)
	mantle.extra_cull_margin = 2.0
	_measure(mantle.mesh)
	# The beak, two halves on one hinge.
	var mouth := Node3D.new()
	mouth.position = BEAK_AT + BEAK_DIR.normalized() * 0.15
	mouth.basis = Basis.looking_at(BEAK_DIR, Vector3.UP)
	_head.add_child(mouth)
	for which: String in ["beak_upper", "beak_lower"]:
		var hinge := Node3D.new()
		mouth.add_child(hinge)
		_part(which, _lid_mat, hinge)
		_jaw.append(hinge)
	_eye_mat = _shader("kraken_eye.gdshader")
	_eye_mat.set_shader_parameter("gold", eye)
	_eye_mat.set_shader_parameter("milk", MILKY)
	for side in [-1.0, 1.0]:
		_build_eye(side)
	_build_runoff()

func _part(which: String, mat: Material, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _meshes.get(which)
	mi.material_override = mat
	parent.add_child(mi)
	return mi

# One eye: the ball in its socket, looking along its rig's -Z, and two heavy lids that
# close over it from their hinge at its middle.
func _build_eye(side: float) -> void:
	var rig := Node3D.new()
	rig.position = Vector3(EYE_AT.x * side, EYE_AT.y, EYE_AT.z)
	var gaze := Vector3(0.46 * side, 0.34, -0.82).normalized()
	rig.basis = Basis.looking_at(gaze, Vector3.UP)
	# The brows slant down toward the middle of the face.
	rig.rotate_object_local(Vector3.FORWARD, 0.2 * side)
	_head.add_child(rig)
	_eyes.append(rig)
	var ball := _ball(rig, EYE_RADIUS, _eye_mat, Vector3.ZERO)
	(ball.mesh as SphereMesh).radial_segments = 20
	(ball.mesh as SphereMesh).rings = 10
	# A breath of light in the fog round it, faint enough that the pupil shows through.
	_glints.append(Look.glint(rig, Vector3(0.0, 0.0, -EYE_RADIUS * 1.2), eye * 0.05, EYE_RADIUS * 3.6))
	var pair: Array[Node3D] = []
	for which: String in ["lid_upper", "lid_lower"]:
		var hinge := Node3D.new()
		rig.add_child(hinge)
		_part(which, _lid_mat, hinge)
		pair.append(hinge)
	_lids.append(pair)

func _ball(parent: Node3D, radius: float, mat: Material, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = 16
	m.rings = 8
	mi.mesh = m
	mi.material_override = mat
	mi.position = at
	parent.add_child(mi)
	return mi

# Water pouring off it: long falling strings, let go from wherever the head overhangs
# (the brows, the lids of the turrets, the belly of the mantle) while it comes up, and
# from the undersides of the arms as they lift.
func _build_runoff() -> void:
	var head: Mesh = _meshes.get("head")
	if head == null:
		return
	var from := PackedVector3Array()
	var arrays := head.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i in range(0, verts.size(), 3):
		if norms[i].y < 0.12 and norms[i].y > -0.75 and verts[i].y > 0.8:
			from.append(verts[i] + norms[i] * 0.08)
	var pts := Image.create(from.size(), 1, false, Image.FORMAT_RGBF)
	for i in from.size():
		pts.set_pixel(i, 0, Color(from[i].x, from[i].y, from[i].z))
	_runoff = _strings(420, 1.0)
	var pm: ParticleProcessMaterial = _runoff.process_material
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_POINTS
	pm.emission_point_texture = ImageTexture.create_from_image(pts)
	pm.emission_point_count = from.size()
	_head.add_child(_runoff)
	_runoff.emitting = false
	_drips = _strings(260, 1.3)
	_drips.top_level = true
	add_child(_drips)
	_drips.emitting = false

func _strings(amount: int, life: float) -> GPUParticles3D:
	var g := GPUParticles3D.new()
	g.amount = amount
	g.lifetime = life
	g.local_coords = false
	g.visibility_aabb = AABB(Vector3(-30.0, -14.0, -30.0), Vector3(60.0, 34.0, 60.0))
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.DOWN
	pm.spread = 12.0
	pm.initial_velocity_min = 0.2
	pm.initial_velocity_max = 1.4
	pm.gravity = Vector3(0.0, -9.0, 0.0)
	pm.scale_min = 0.5
	pm.scale_max = 1.5
	var fade := Gradient.new()
	fade.set_color(0, Color(1.0, 1.0, 1.0, 0.0))
	fade.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	fade.add_point(0.12, Color(1.0, 1.0, 1.0, 1.0))
	fade.add_point(0.6, Color(1.0, 1.0, 1.0, 0.8))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	pm.color_ramp = ramp
	g.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.10, 0.95)
	var streak := Gradient.new()
	streak.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	streak.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	var soft := GradientTexture2D.new()
	soft.gradient = streak
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(1.0, 0.5)
	soft.width = 16
	soft.height = 32
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = soft
	m.albedo_color = Color(0.72, 0.80, 0.84, 0.4)
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	m.billboard_keep_scale = true
	m.roughness = 0.3
	# None hangs across the view a hand's breadth from the camera.
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = 5.0
	m.distance_fade_max_distance = 13.0
	quad.material = m
	g.draw_pass_1 = quad
	return g

func _arm_material() -> ShaderMaterial:
	var m := _shader("kraken_arm.gdshader")
	m.set_shader_parameter("albedo_tex", Look.mipped(ART + "kraken_arm_albedo.png"))
	m.set_shader_parameter("normal_tex", Look.mipped(ART + "kraken_arm_normal.png"))
	m.set_shader_parameter("natural", ARM_NATURAL)
	return m

# A mesh drawn where its shader puts it, in the world's own space.
func _swept(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.top_level = true
	mi.visible = false
	add_child(mi)
	mi.global_transform = Transform3D.IDENTITY
	return mi

func _build_arms() -> void:
	for i in ARMS:
		var a := Arm.new()
		a.pts.resize(CTRL)
		a.from.resize(CTRL)
		a.to.resize(CTRL)
		a.centres.resize(RINGS)
		a.shown.resize(CTRL)
		a.speed.resize(CTRL)
		a.whip.resize(CTRL)
		a.spine.resize(SPINE)
		a.back.resize(SPINE)
		a.ground.resize(CTRL)
		a.ground.fill(-10.0)
		a.ground_at.resize(CTRL)
		a.ground_at.fill(Vector2(INF, INF))
		a.phase = float(i) * 2.399
		a.mat = _arm_material()
		a.inst = _swept(_meshes.get("arm"), a.mat)
		# The wound's glow in the air, so the place to cut reads at night, and in the rain.
		a.mat.set_shader_parameter("raw_color", WOUND)
		a.mark = Look.halo(self, Vector3.ZERO, WOUND, 5.0, 0.55)
		a.mark.top_level = true
		a.mark.visible = false
		_arms.append(a)
	var sheet := _web_mesh()
	for i in ARMS:
		var m := _shader("kraken_web.gdshader")
		m.set_shader_parameter("albedo_tex", Look.mipped(ART + "kraken_arm_albedo.png"))
		m.set_shader_parameter("normal_tex", Look.mipped(ART + "kraken_arm_normal.png"))
		m.set_shader_parameter("which", float(i))
		_web_mats.append(m)
		_webs.append(_swept(sheet, m))
		_web_reach.append(0.0)

# The flat sheet the skin between two arms is hung from.
func _web_mesh() -> ArrayMesh:
	var nu := 24
	var nv := 12
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in nv + 1:
		for i in nu + 1:
			var uv := Vector2(float(i) / float(nu), float(j) / float(nv))
			st.set_uv(uv)
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(uv.x, 0.0, uv.y))
	for j in nv:
		for i in nu:
			var a := j * (nu + 1) + i
			for v in [a, a + 1, a + nu + 2, a, a + nu + 2, a + nu + 1]:
				st.add_index(v)
	return st.commit()

# ---- every frame ----

func _step(delta: float) -> void:
	_t += delta
	_frame += 1
	_step_rise(delta)
	_step_die(delta)
	_step_head(delta)
	_turn = Basis(Vector3.UP, _yaw)
	_emerge = smoothstep(0.3, 1.0, risen)
	for i in ARMS:
		_step_arm(i, delta)
		_step_mark(_arms[i], delta)
	_show(delta)
	_step_white(delta)
	if not _landed.is_empty():
		var landed := _landed
		_landed = []
		for l in landed:
			slammed.emit(l[0], l[1])

func _step_rise(delta: float) -> void:
	if _rise_dir == 0.0:
		_runoff_t = maxf(0.0, _runoff_t - delta)
	else:
		var was := risen
		risen = clampf(risen + _rise_dir * delta, 0.0, 1.0)
		if _rise_dir > 0.0:
			_runoff_t = 4.0
			_splash_t -= delta
			if _splash_t <= 0.0 and risen > 0.04 and risen < 0.97:
				_splash_t = 0.16
				var a := randf() * TAU
				var at := global_position + Vector3(cos(a), 0.0, sin(a)) * randf_range(3.5, 6.5)
				_fx_breaker(at, randf_range(1.0, 1.8))
			if risen >= 1.0:
				_rise_dir = 0.0
		else:
			# The head goes under.
			if was > 0.3 and risen <= 0.3:
				_swell(2.4)
			if risen <= 0.0:
				_rise_dir = 0.0
	if _runoff != null:
		_runoff.emitting = (_runoff_t > 0.0 or _rear > 0.1) and risen > 0.15 and not _dead
		_runoff.amount_ratio = clampf(0.15 + maxf(_runoff_t / 4.0, _rear), 0.0, 1.0)

func _step_die(delta: float) -> void:
	if _die_t < 0.0:
		return
	_die_t += delta
	if _rise_dir == 0.0 and risen > 0.0 and _die_t >= _die_len * 0.55:
		_rise_dir = -1.0 / maxf(_die_len * 0.45, 0.1)
	if _die_t >= _die_len:
		_die_t = -1.0
		_dead = true
		_rise_dir = 0.0
		risen = 0.0
		died.emit()

func _step_head(delta: float) -> void:
	_yaw = lerp_angle(_yaw, _yaw_goal, 1.0 - exp(-TURN_RATE * delta))
	# The recoil is quick; opening its eyes again is slower.
	_blind = lerpf(_blind, 1.0 if _blind_on else 0.0, 1.0 - exp(-(9.0 if _blind_on else 2.2) * delta))
	_roar_t = maxf(0.0, _roar_t - delta)
	var into := _roar_len - _roar_t
	_roar = smoothstep(0.0, 0.35, into) * smoothstep(0.0, 0.5, _roar_t) if _roar_t > 0.0 else 0.0
	var was_rear := _rear
	_rear_t = maxf(0.0, _rear_t - delta)
	_rear = smoothstep(0.0, 1.4, _rear_len - _rear_t) * smoothstep(0.0, 1.1, _rear_t) if _rear_t > 0.0 else 0.0
	if was_rear > 0.3 and _rear <= 0.3 and _rear_t < 1.0:
		# Down it comes.
		_swell(3.0)
	var dying := clampf(_die_t / _die_len, 0.0, 1.0) if _die_t >= 0.0 else 0.0
	var roll := smoothstep(0.25, 0.75, dying)
	var up := smoothstep(0.0, 1.0, risen)
	var y := -HEAD_SUNK * (1.0 - up) + sin(up * PI) * up * 0.9
	y += sin(_t * 0.9) * 0.22 * up
	y += 1.7 * _roar - 1.0 * _blind + REAR_UP * _rear
	_pivot.position.y = y
	_pivot.rotation.y = _yaw + _aside * (0.55 * _blind + 0.5 * roll)
	var shudder := sin(_t * 23.0) * 0.02 * maxf(_blind, _roar)
	shudder += sin(_t * 17.0) * 0.025 * _rear
	_head.rotation.x = 0.3 * _blind + 0.26 * _roar + 0.3 * _rear + 0.45 * roll + sin(_t * 0.6) * 0.02 + shudder
	_head.rotation.z = sin(_t * 0.43) * 0.025 + 0.9 * roll * _aside + shudder
	# Breathing: the mantle fills and empties.
	_head_mat.set_shader_parameter("breath", sin(_t * 1.1) + 0.8 * _roar - 0.6 * _blind)
	_step_bag(delta)
	_pivot.visible = risen > 0.002 and not _dead
	# The eyes.
	_blink_t -= delta
	if _blink_t < -_blink_len:
		_blink_t = randf_range(4.0, 9.0)
		_blink_len = BLINK
	var blink := sin(clampf(-_blink_t / _blink_len, 0.0, 1.0) * PI)
	var dull := maxf(_blind, smoothstep(0.1, 0.4, dying))
	var shut := clampf(maxf(dull * 0.86, blink) - 0.25 * _roar, -0.25, 1.0)
	for pair in _lids:
		# Each lid's edge, as an angle above the line of its gaze.
		pair[0].rotation.x = lerpf(0.47, -0.10, shut)
		pair[1].rotation.x = lerpf(-0.60, -0.16, shut)
	_eye_mat.set_shader_parameter("dull", dull)
	_eye_mat.set_shader_parameter("glow", EYE_GLOW * (1.0 + 0.5 * _roar))
	_eye_mat.set_shader_parameter("open", clampf(0.55 + 0.12 * sin(_t * 0.37) + 0.5 * _roar, 0.0, 1.0))
	var pale := Color.WHITE.lerp(BLANCH, _blind)
	var streaming := clampf(_runoff_t / 2.5, 0.0, 1.0)
	_flash_t = maxf(0.0, _flash_t - delta)
	for m: ShaderMaterial in [_head_mat, _lid_mat]:
		m.set_shader_parameter("pale", pale)
		m.set_shader_parameter("wet", maxf(streaming, _rear))
		m.set_shader_parameter("clock", _t)
		# (A thing that size all white for a moment looked like a ghost of it: a flinch of light.)
		m.set_shader_parameter("flash", 0.42 * _flash_t / FLASH_TIME)
	for a in _arms:
		a.mat.set_shader_parameter("pale", pale)
	for m in _web_mats:
		m.set_shader_parameter("pale", Color.WHITE.lerp(pale, 0.4))
	for g in _glints:
		g.visible = dull < 0.4
	# The beak: it works slowly to itself, and gapes for a roar.
	var want := 0.10 + 0.07 * sin(_t * 0.8) + 0.75 * maxf(_roar, _rear * (0.7 + 0.3 * sin(_t * 2.1))) + 0.3 * roll
	_gape = lerpf(_gape, want, 1.0 - exp(-7.0 * delta))
	_jaw[0].rotation.x = 0.45 * _gape
	_jaw[1].rotation.x = -0.75 * _gape

# The bag of the mantle is all water and slack: it trails after the head on a spring, and
# swings past when the head stops.
func _step_bag(delta: float) -> void:
	var at := _head.to_global(Vector3(0.0, 4.0, 4.0))
	if _bag == Vector3.INF or delta <= 0.0 or _bag.distance_squared_to(at) > 36.0:
		_bag = at
		_bag_v = Vector3.ZERO
	var left := minf(delta, 0.2)
	while left > 0.0:
		var h := minf(left, 0.02)
		left -= h
		_bag_v += ((at - _bag) * 30.0 - _bag_v * 4.2) * h
		_bag += _bag_v * h
	var off := (_head.global_basis.inverse() * (_bag - at)).limit_length(1.1)
	_head_mat.set_shader_parameter("drag", off)

# ---- the arms ----

func _root(i: int) -> Vector3:
	var a := deg_to_rad(float(ARM_ANGLES[i]))
	var out := _turn * Vector3(sin(a), 0.0, -cos(a))
	return global_position + out * (ARM_ROOT_AT + 1.2 * _rear) + Vector3(0.0, -ARM_ROOT_DEPTH - (1.0 - _emerge) * 3.0 + REAR_UP * 0.85 * _rear, 0.0)

func _arm_shows(a: Arm) -> bool:
	return a.inst.visible and a.drawn

# How thick the arm is at s along it (0 the root, 1 the tip). A stump keeps the
# thickness it was cut at, and ends blunt.
func _radius(a: Arm, s: float, share: float) -> float:
	if a.stump:
		return lerpf(ARM_THICK, ARM_TIP, pow(s * maxf(share, STUMP), TAPER)) * (1.0 - 0.3 * smoothstep(0.9, 1.0, s))
	return lerpf(ARM_THICK, ARM_TIP, pow(s, TAPER)) * lerpf(0.5, 1.0, share)

func _step_arm(i: int, delta: float) -> void:
	var a := _arms[i]
	var ang := deg_to_rad(float(ARM_ANGLES[i]))
	var out := _turn * Vector3(sin(ang), 0.0, -cos(ang))
	var root := _root(i)
	a.out = out
	# The sever and the regrowing run on whatever else is going on.
	match a.act:
		Act.THRASH:
			a.act_t += delta
			a.grown = move_toward(a.grown, STUMP, delta * 4.0)
			a.spray_t -= delta
			if a.spray_t <= 0.0 and a.inst.visible:
				a.spray_t = 0.13
				_fx_spray(a.pts[CTRL - 1], out)
			if a.act_t >= SEVER_THRASH:
				a.act = Act.WITHDRAW
				a.act_t = 0.0
				_fx_splash(Vector3(root.x, Terrain.SEA_LEVEL, root.z) + out * 2.5, 1.8)
		Act.WITHDRAW:
			a.act_t += delta
			if a.act_t >= SEVER_WITHDRAW:
				a.act = Act.GONE
				a.grown = 0.0
		Act.REGROW:
			a.grown = minf(1.0, a.grown + delta / a.act_len)
			if a.grown >= 1.0:
				a.act = Act.NONE
		Act.RECOIL:
			a.act_t += delta
			a.spray_t -= delta
			if a.act_t < RECOIL_WHIP and a.spray_t <= 0.0 and a.inst.visible:
				a.spray_t = 0.12
				_fx_spray(a.pts[CTRL - 1], out)
			if a.act_t >= a.act_len:
				a.act = Act.NONE
	var share := a.grown * _emerge
	if a.act == Act.GONE or share < 0.03 or _dead:
		# Under, and not drawn: keep its points folded at the root for when it comes out.
		_pose_under(root, out)
		for k in CTRL:
			a.pts[k] = _goal[k]
		a.inst.visible = false
		a.drawn = false
		return
	a.inst.visible = true
	var moved := 0.0
	var slack := _blind_on or (_die_t >= 0.0 and _die_t >= _fall_at[i])
	# An arm idling or holding a reach moves slowly: every other frame does for it.
	if a.act == Act.NONE and not slack and _die_t < 0.0 and _roar <= 0.02 and a.drawn:
		if (_frame + i) % 2 == 1:
			a.lag = delta
			return
		delta += a.lag
		a.lag = 0.0
	if a.act == Act.THRASH:
		_pose_thrash(a, root, out, share)
		moved = _follow(a, root, 9.0, delta)
	elif a.act == Act.WITHDRAW:
		_pose_under(root, out)
		moved = _follow(a, root, 4.5, delta)
	elif a.act == Act.RECOIL:
		if a.act_t < RECOIL_WHIP:
			_pose_thrash(a, root, out, share)
			moved = _follow(a, root, 10.0, delta)
		else:
			_pose_under(root, out)
			moved = _follow(a, root, 3.0, delta)
	elif slack:
		moved = _drop(a, root, share, delta)
	elif a.act == Act.WINDUP:
		a.act_t += delta
		_pose_windup(a, root, out, share)
		moved = _follow(a, root, 5.0 / a.act_len, delta)
		if a.act_t >= a.act_len:
			a.act = Act.STRIKE
			a.act_t = 0.0
			for k in CTRL:
				a.from[k] = a.pts[k]
			_pose_lie(a, root, out, share)
			for k in CTRL:
				a.to[k] = _goal[k]
	elif a.act == Act.STRIKE:
		a.act_t += delta
		var k_t := clampf(a.act_t / SLAM_TIME, 0.0, 1.0)
		a.pts[0] = root
		for k in range(1, CTRL):
			# A whip: the root leads and the tip comes last and fastest.
			var s := float(k) / float(CTRL - 1)
			a.pts[k] = a.from[k].lerp(a.to[k], pow(k_t, lerpf(1.5, 3.2, s)))
			_ground(a, k, a.pts[k])
		moved = 1.0
		if k_t >= 1.0:
			a.act = Act.LIE
			a.act_t = 0.0
			var at := a.to[CTRL - 1]
			_landed.append([i, at])
			_fx_impact(at)
	elif a.act == Act.LIE:
		a.act_t += delta
		for k in CTRL:
			_goal[k] = a.to[k]
		moved = _follow(a, root, 20.0, delta)
		if a.act_t >= a.lie:
			a.act = Act.NONE
	elif _die_t >= 0.0:
		_pose_thrash(a, root, out, share)
		moved = _follow(a, root, 6.0, delta)
	elif _roar > 0.02 or _rear > 0.02:
		_pose_spread(a, root, out, share)
		moved = _follow(a, root, 4.0, delta)
	elif a.order == Order.REACH:
		_pose_reach(a, root, out, share)
		moved = _follow(a, root, 1.5, delta)
	else:
		_pose_idle(a, root, out, share)
		moved = _follow(a, root, 1.6, delta)
	if not slack:
		a.fall = 0.0
	# Lying still (slack in the water or on the ground): the tube stands as it is.
	if moved < 0.00001 and a.drawn:
		return
	_trace(a, share)

# The wound is torn in the arm's own skin where the fight says (kraken_arm.gdshader), and
# its glow beats in the air over it.
func _step_mark(a: Arm, delta: float) -> void:
	var on := a.wound != Vector3.INF and _arm_shows(a) and a.act < Act.THRASH and not _dead and _die_t < 0.0
	a.mark.visible = on
	if on:
		# (Which of the points down its middle that is.)
		var best := INF
		var near := 0
		for r in range(RINGS / 3, RINGS):
			var d := Vector2(a.centres[r].x - a.wound.x, a.centres[r].z - a.wound.z).length_squared()
			if d < best:
				best = d
				near = r
		var along := minf(float(near) / float(RINGS - 1), WOUND_LAST)
		a.wound_at = along if a.raw <= 0.0 else lerpf(a.wound_at, along, 1.0 - exp(-6.0 * delta))
		a.mat.set_shader_parameter("wound", a.wound_at)
		a.mark.global_position = a.spine[roundi(a.wound_at * float(SPINE - 1))] + Vector3(0.0, 0.1 + 0.6 * arm_thick(near), 0.0)
		a.mark.set_instance_shader_parameter("level", a.raw * (0.7 + 0.3 * pow(0.5 + 0.5 * sin((_t + a.phase) * 6.5), 3.0)))
	if on or a.raw > 0.0:
		a.raw = move_toward(a.raw, 1.0 if on else 0.0, delta * 3.0)
		a.mat.set_shader_parameter("raw", a.raw)

# Eases the arm's points toward the pose in _goal, never through the ground. Returns
# the furthest any point moved, squared.
func _follow(a: Arm, root: Vector3, rate: float, delta: float) -> float:
	var moved := 0.0
	a.pts[0] = root
	a.near_land = false
	for k in range(1, CTRL):
		var s := float(k) / float(CTRL - 1)
		var p := a.pts[k].lerp(_goal[k], 1.0 - exp(-rate * lerpf(1.5, 0.85, s) * delta))
		var ground := _ground(a, k, p)
		if ground > Terrain.SEA_LEVEL - 1.4:
			a.near_land = true
			p.y = maxf(p.y, ground + 0.5 * lerpf(ARM_THICK, ARM_TIP, s))
		moved = maxf(moved, p.distance_squared_to(a.pts[k]))
		a.pts[k] = p
	return moved

# The ground under one of an arm's points.
func _ground(a: Arm, k: int, p: Vector3) -> float:
	var at := a.ground_at[k]
	if absf(p.x - at.x) + absf(p.z - at.y) > GROUND_STEP:
		a.ground_at[k] = Vector2(p.x, p.z)
		a.ground[k] = Terrain.height_at(p.x, p.z)
	return a.ground[k]

# Slack: every point falls where it is, onto the ground or to lie awash in the water.
func _drop(a: Arm, root: Vector3, share: float, delta: float) -> float:
	var moved := 0.0
	a.fall += 13.0 * delta
	a.pts[0] = root
	a.near_land = false
	for k in range(1, CTRL):
		var s := float(k) / float(CTRL - 1)
		var p := a.pts[k]
		var ground := _ground(a, k, p)
		if ground > Terrain.SEA_LEVEL - 1.4:
			a.near_land = true
		var rest := maxf(ground, Terrain.SEA_LEVEL - 0.45) + 0.6 * _radius(a, s, share)
		if p.y > rest:
			p.y = maxf(rest, p.y - a.fall * delta)
		elif p.y < rest:
			p.y = minf(rest, p.y + 1.5 * delta)
		moved = maxf(moved, p.distance_squared_to(a.pts[k]))
		a.pts[k] = p
	return moved

# A reach or a slam can only go as far as the arm is long.
func _within_reach(root: Vector3, target: Vector3, share: float) -> Vector3:
	var v := target - root
	var most := ARM_LEN * share * 0.97
	return root + v * (most / v.length()) if v.length() > most else target

# How an arm leaves the body: outwards first, whatever it is after.
func _push(out: Vector3, s: float) -> Vector3:
	return out * (OUT_PUSH * 6.0 * s * (1.0 - s) * (1.0 - s))

func _pose_under(root: Vector3, out: Vector3) -> void:
	for k in CTRL:
		var s := float(k) / float(CTRL - 1)
		_goal[k] = root + out * (s * 2.5) + Vector3(0.0, -1.8 - 1.2 * s, 0.0)

# Idling: lying out in the water, rolling in the swell, humps breaking the surface and
# now and then a tip lifting clear.
func _pose_idle(a: Arm, root: Vector3, out: Vector3, share: float) -> void:
	var lat := Vector3(-out.z, 0.0, out.x)
	var lift := pow(maxf(0.0, sin(_t * 0.31 + a.phase * 3.0)), 3.0)
	for k in CTRL:
		var s := float(k) / float(CTRL - 1)
		var sway := sin(s * 5.0 - _t * 0.55 + a.phase) * 3.2 * s + sin(_t * 0.23 + a.phase * 1.7) * 2.2 * s * s
		var p := root + out * (s * IDLE_REACH * share) + lat * sway * share
		# Awash in the sea; where it lies ashore, the same humps over the ground.
		p.y = maxf(Terrain.SEA_LEVEL, a.ground[k] + 0.4) + 0.1 + 0.7 * sin(s * 7.0 - _t * 0.9 + a.phase * 2.0) * (0.3 + 0.7 * s)
		p.y += (0.8 + lift * 3.4) * smoothstep(0.6, 1.0, s) * share
		p.y -= (1.0 - _emerge) * 2.0
		_goal[k] = p

# Reaching: up out of the water, over in an arch, and down to hold near the point,
# writhing slowly all the while.
func _pose_reach(a: Arm, root: Vector3, out: Vector3, share: float) -> void:
	var target := _within_reach(root, a.order_at, share)
	var v := target - root
	var flat := Vector3(v.x, 0.0, v.z)
	var dir := flat.normalized() if flat.length() > 0.01 else out
	var lat := Vector3(-dir.z, 0.0, dir.x)
	var arch := clampf((ARM_LEN * share - v.length()) * 0.5 + 2.2, 2.2, 9.0)
	for k in CTRL:
		var s := float(k) / float(CTRL - 1)
		var bow := sin(PI * pow(s, 0.8))
		var p := root.lerp(target, s) + _push(out, s) * share
		p.y += arch * bow + sin(s * 4.0 + _t * 0.8 + a.phase) * 0.5 * bow
		p += lat * sin(s * 6.0 - _t * 1.1 + a.phase) * 1.3 * bow
		_goal[k] = p
	# The tip feels about where it is held.
	_goal[CTRL - 1] += Vector3(cos(_t * 1.3 + a.phase), 0.4 * sin(_t * 1.9 + a.phase), sin(_t * 1.3 + a.phase)) * 0.45

# The tell before a slam: the arm reared up in a tall hook, its tip hanging over the
# way to the target, shaking harder as the blow comes.
func _pose_windup(a: Arm, root: Vector3, out: Vector3, share: float) -> void:
	var target := _within_reach(root, a.slam_at, share)
	var flat := Vector3(target.x - root.x, 0.0, target.z - root.z)
	var dist := flat.length()
	var dir := flat / dist if dist > 0.01 else out
	var lat := Vector3(-dir.z, 0.0, dir.x)
	var top := clampf(8.0 + 0.3 * dist, 9.0, 14.0) * share
	var lifted := maxf(0.0, target.y - Terrain.SEA_LEVEL)
	var quiver := 0.12 + 0.3 * smoothstep(0.4, 1.0, a.act_t / a.act_len)
	for k in CTRL:
		var s := float(k) / float(CTRL - 1)
		var p := root + dir * (dist * 0.72 * pow(s, 1.2)) + _push(out, s) * share
		p.y = root.y + top * sin(PI * 0.86 * pow(s, 0.7)) + lifted * s
		p += lat * sin(_t * 31.0 + s * 9.0) * quiver * s
		_goal[k] = p

# Where a slam ends: flat out along the ground (or awash) from the root to the target.
func _pose_lie(a: Arm, root: Vector3, out: Vector3, share: float) -> void:
	var target := _within_reach(root, a.slam_at, share)
	for k in CTRL:
		var s := float(k) / float(CTRL - 1)
		var p := root.lerp(target, s) + _push(out, s) * (0.4 * share)
		var rest := maxf(Terrain.height_at(p.x, p.z), Terrain.SEA_LEVEL - 0.45) + 0.6 * _radius(a, s, share)
		p.y = maxf(rest, lerpf(root.y, target.y, pow(s, 2.5)))
		_goal[k] = p

# The roar: every arm flung up and out, shaking.
func _pose_spread(a: Arm, root: Vector3, out: Vector3, share: float) -> void:
	var lat := Vector3(-out.z, 0.0, out.x)
	var i := _arms.find(a)
	var prop := i <= 1 or i >= 6
	for k in CTRL:
		var s := float(k) / float(CTRL - 1)
		var p := root + out * (s * 14.0 * share) + lat * sin(_t * 9.0 + s * 5.0 + a.phase) * 0.9 * s
		p.y = root.y + (11.5 + 3.0 * _rear) * share * sin(PI * 0.6 * s) + sin(_t * 11.0 + a.phase + s * 3.0) * 0.4 * s
		# Reared, it stands on the arms nearest its eyes and back: those reach down to the sea.
		if _rear > 0.02 and prop:
			p.y = lerpf(p.y, Terrain.SEA_LEVEL - 0.3 + (root.y - Terrain.SEA_LEVEL) * (1.0 - s) * (1.0 - s), _rear)
		_goal[k] = p

# Thrashing: a cut stump, or the arms of a dying animal.
func _pose_thrash(a: Arm, root: Vector3, out: Vector3, share: float) -> void:
	var lat := Vector3(-out.z, 0.0, out.x)
	var length := ARM_LEN * 0.75 * share
	for k in CTRL:
		var s := float(k) / float(CTRL - 1)
		var p := root + out * (s * length * 0.7) + lat * sin(_t * 8.0 + s * 4.0 + a.phase) * 0.3 * length * s
		p.y = root.y + 1.5 * s + length * 0.55 * s * absf(sin(_t * 6.3 + a.phase + s * 2.0))
		_goal[k] = p

# The curve the fight goes by, through the arm's points (Catmull-Rom).
func _trace(a: Arm, share: float) -> void:
	var n := CTRL - 1
	for r in RINGS:
		var f := float(r) / float(RINGS - 1) * float(n)
		var i := mini(int(f), n - 1)
		var u := f - float(i)
		var p0 := a.pts[maxi(i - 1, 0)]
		var p1 := a.pts[i]
		var p2 := a.pts[i + 1]
		var p3 := a.pts[mini(i + 2, n)]
		var c := 0.5 * ((2.0 * p1) + (-p0 + p2) * u + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * u * u + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * u * u * u)
		if a.near_land:
			# The curve between two points can dip into a cliff: lift it clear of the
			# higher ground of the two.
			var ground := maxf(a.ground[i], a.ground[i + 1])
			if ground > Terrain.SEA_LEVEL - 1.4:
				c.y = maxf(c.y, ground + 0.5 * _radius(a, float(r) / float(RINGS - 1), share))
		a.centres[r] = c
	a.drawn = true

# ---- what is seen of the arms ----

func _show(delta: float) -> void:
	var inside := _head.global_transform
	var streaming := clampf(_runoff_t / 2.5, 0.0, 1.0)
	for i in ARMS:
		var a := _arms[i]
		if not a.inst.visible:
			a.showing = false
			continue
		_step_shown(a, i, delta)
		_sweep(a, i, inside, delta)
		a.mat.set_shader_parameter("clock", _t + a.phase)
		a.mat.set_shader_parameter("wet", maxf(a.wet, streaming))
	_show_webs(delta)
	_show_drips(delta)
	_show_pieces(delta)

# The heavy arm after the light one: every point on its own spring, slacker toward the
# tip, so whatever the root does runs out along it late and swings past at the end.
func _step_shown(a: Arm, i: int, delta: float) -> void:
	var slack := _blind_on or (_die_t >= 0.0 and _die_t >= _fall_at[i])
	if not a.showing:
		a.showing = true
		a.wet = 1.0
		for k in CTRL:
			a.shown[k] = a.pts[k]
			a.speed[k] = Vector3.ZERO
	var curl := 1.9 * sin(_t * 0.27 + a.phase) - 0.9
	if a.act == Act.STRIKE:
		# Down with the fight's own arm: from wherever it had been drawn back to, onto
		# the very same place at the very same moment.
		var k_t := clampf(a.act_t / SLAM_TIME, 0.0, 1.0)
		if a.lay > 0.0:
			a.lay = 0.0
			for k in CTRL:
				a.whip[k] = a.shown[k]
				a.speed[k] = Vector3.ZERO
		for k in range(1, CTRL):
			var s := float(k) / float(CTRL - 1)
			var u := pow(k_t, lerpf(1.5, 3.2, s))
			a.shown[k] = a.whip[k].lerp(a.pts[k] + _loll(a, s), u)
		a.curl = lerpf(a.curl, 0.0, 1.0 - exp(-14.0 * delta))
		a.curl_speed = 0.0
		return
	if a.act != Act.LIE:
		a.lay = 1.0
	var aim := PackedVector3Array(a.pts)
	var stiff := 1.0
	match a.act:
		Act.WINDUP:
			# It gathers itself first, sinking; heaves up; and hangs drawn back a beat
			# before it comes.
			var u := clampf(a.act_t / a.act_len, 0.0, 1.0)
			var to := a.slam_at - a.pts[0]
			to.y = 0.0
			to = to.normalized() if to.length_squared() > 0.01 else a.out
			var gather := sin(PI * clampf(u / 0.3, 0.0, 1.0))
			var cock := smoothstep(0.55, 0.95, u)
			for k in range(1, CTRL):
				var s := float(k) / float(CTRL - 1)
				aim[k] += Vector3(0.0, -1.1 * gather * (1.0 - s * 0.4) + 0.7 * cock * s, 0.0) - to * (2.2 * cock * s * s)
			curl = lerpf(0.4, 1.4, smoothstep(0.1, 0.9, u))
			# A short warning has no time to be slow in.
			stiff = clampf(1.5 / a.act_len, 1.0, 3.0)
		Act.LIE:
			# The blow runs along it: one heave and a shiver, and it lies still.
			stiff = 2.2
			a.lay += delta
			var heave := exp(-a.lay * 5.5) * absf(sin(a.lay * 11.0))
			for k in range(1, CTRL):
				var s := float(k) / float(CTRL - 1)
				aim[k] += _loll(a, s) + Vector3(0.0, 0.8 * heave * sin(PI * s), 0.0)
			curl = 0.25
		Act.THRASH, Act.RECOIL:
			stiff = 1.6
			curl = 2.2 * sin(_t * 7.0 + a.phase)
		_:
			if slack:
				stiff = 1.4
				curl = 0.5
				for k in range(1, CTRL):
					aim[k] += _loll(a, float(k) / float(CTRL - 1)) * 1.6
			elif a.order == Order.REACH:
				curl = 1.3 + 0.5 * sin(_t * 0.9 + a.phase)
			elif _die_t >= 0.0 or _roar > 0.02:
				curl = -1.2 + 1.2 * sin(_t * 3.0 + a.phase)
			elif i < 2:
				# The pair before its eyes lie low, so as not to hide them.
				for k in [1, 2]:
					aim[k].y = minf(aim[k].y, maxf(Terrain.SEA_LEVEL - 0.55 * float(3 - k), a.ground[k] + 0.4))
	if a.wound != Vector3.INF and a.act == Act.NONE:
		# Where it can be cut it lies along the ground, not curled up off it.
		curl *= 0.15
	if _rear > 0.01 and i < 2:
		# Reared, the pair before its face part, and the beak is there between them.
		var lat := Vector3(-a.out.z, 0.0, a.out.x) * (-1.0 if i == 0 else 1.0)
		for k in range(1, 5):
			aim[k] += lat * (1.7 * _rear * sin(PI * float(k) / 5.0))
	var calm := FOLLOW_MOST if a.act != Act.LIE else 1.0
	# Going down, it drags its arms in after it over whatever they lie on.
	var hauled := _hauled()
	if hauled > 0.0:
		calm = 60.0
		for k in range(1, CTRL):
			var s := float(k) / float(CTRL - 1)
			aim[k] = aim[k].lerp(a.pts[0] + a.out * (s * 4.0) + Vector3(0.0, -1.6 - 1.6 * s, 0.0), hauled)
	var left := minf(delta, 0.2)
	while left > 0.0:
		var h := minf(left, 0.02)
		left -= h
		for k in range(1, CTRL):
			var w := lerpf(FOLLOW_ROOT, FOLLOW_TIP, float(k) / float(CTRL - 1)) * stiff
			var v := a.speed[k] + ((aim[k] - a.shown[k]) * (w * w) - a.speed[k] * (2.0 * FOLLOW_DAMP * w)) * h
			a.speed[k] = v
			a.shown[k] += v * h
	a.shown[0] = a.pts[0]
	if i < 2:
		a.shown[0] += Vector3(-a.out.z, 0.0, a.out.x) * ((0.15 + 1.1 * _rear) * (-1.0 if i == 0 else 1.0))
	for k in range(1, CTRL):
		var off := a.shown[k] - a.pts[k]
		var far := off.length()
		if far > calm:
			# Hauled in after it, not snatched.
			a.shown[k] = a.pts[k] + off * ((calm + (far - calm) * exp(-9.0 * delta)) / far)
	# (A curl has weight too: it starts slowly and settles.)
	var quick := 5.0 * minf(stiff, 2.2)
	left = minf(delta, 0.2)
	while left > 0.0:
		var h := minf(left, 0.02)
		left -= h
		a.curl_speed += ((curl - a.curl) * quick * quick - a.curl_speed * 1.7 * quick) * h
		a.curl += a.curl_speed * h
	a.grip = move_toward(a.grip, 1.0 if _on_tower(a) and a.act == Act.NONE and not slack else 0.0, delta * (0.42 if a.act == Act.NONE else 2.5))
	# Wet while any of it is in the sea, and for a while after.
	var low := minf(a.shown[4].y, a.shown[CTRL - 1].y)
	a.wet = 1.0 if low < Terrain.SEA_LEVEL + 0.4 else maxf(0.0, a.wet - delta * 0.28)

func _hauled() -> float:
	return 1.0 - smoothstep(0.08, 0.8, _emerge) if _rise_dir < 0.0 else 0.0

# An arm laid down is never straight: how far it lolls to the side, none at its ends.
func _loll(a: Arm, s: float) -> Vector3:
	return Vector3(-a.out.z, 0.0, a.out.x) * (1.5 * sin(TAU * s + a.phase * 0.2) * s * (1.0 - s) * 2.0 * (1.0 if a.phase * 0.5 - floorf(a.phase * 0.5) > 0.5 else -1.0))

# Whether what it reaches for is up the lighthouse.
func _on_tower(a: Arm) -> bool:
	if a.order != Order.REACH:
		return false
	var lh = get_parent().get("lighthouse") if get_parent() != null else null
	if not (lh is Node3D) or not is_instance_valid(lh):
		return false
	_tower = (lh as Node3D).global_position
	var d := a.order_at - _tower
	return d.y > 5.0 and Vector2(d.x, d.z).length() < 2.5

# A point on the smooth curve (a uniform B-spline, its ends drawn out so it reaches them).
func _spline(p: PackedVector3Array, f: float) -> Vector3:
	var n := p.size()
	var i := mini(int(f), n - 2)
	var u := f - float(i)
	var b := p[i]
	var c := p[i + 1]
	var a := p[i - 1] if i > 0 else b * 2.0 - c
	var d := p[i + 2] if i + 2 < n else c * 2.0 - b
	var v := 1.0 - u
	return (a * (v * v * v) + b * (3.0 * u * u * u - 6.0 * u * u + 4.0) + c * (-3.0 * u * u * u + 3.0 * u * u + 3.0 * u + 1.0) + d * (u * u * u)) / 6.0

# Evenly spaced points along the smooth curve through `p`, and where each lies on it.
# From the point `coil` on, they are set closer together, to turn tighter. Returns how
# long the curve is.
func _even(p: PackedVector3Array, out: PackedVector3Array, where: PackedFloat32Array, coil: float = INF) -> float:
	var span := float(p.size() - 1)
	var many := FINE if coil == INF else FINE * 2
	var fine := PackedVector3Array()
	var run := PackedFloat32Array()
	fine.resize(many + 1)
	run.resize(many + 1)
	var length := 0.0
	var sum := 0.0
	for q in many + 1:
		var f := span * float(q) / float(many)
		fine[q] = _spline(p, f)
		if q > 0:
			var step := fine[q].distance_to(fine[q - 1])
			length += step
			sum += step * (2.4 if f > coil else 1.0)
		run[q] = sum
	var q := 0
	for r in SPINE:
		var want := sum * float(r) / float(SPINE - 1)
		while q < many - 1 and run[q + 1] < want:
			q += 1
		var u := clampf((want - run[q]) / maxf(run[q + 1] - run[q], 0.0001), 0.0, 1.0)
		out[r] = fine[q].lerp(fine[q + 1], u)
		where[r] = span * (float(q) + u) / float(many)
	return length

# Lays the curve the arm is seen along, from deep inside the head to the tip, and gives
# it to the shader.
func _sweep(a: Arm, i: int, inside: Transform3D, delta: float) -> void:
	var ang := deg_to_rad(float(ARM_ANGLES[i]))
	var dir := Vector3(sin(ang), 0.0, -cos(ang))
	if i < 2:
		# The pair before its face spring from either side of the mouth, not through it.
		dir = Vector3(sin(ang * 2.1), 0.0, -cos(ang * 2.1))
	var line := PackedVector3Array([inside * (dir * 0.9 + Vector3(0.0, 0.35, 0.0)), inside * (dir * 2.3 + Vector3(0.0, -0.45, 0.0))])
	line.append_array(a.shown)
	match a.act:
		Act.STRIKE:
			a.smooth = minf(a.smooth, 1.0 - clampf(a.act_t / SLAM_TIME, 0.0, 1.0))
		Act.LIE:
			a.smooth = 0.0
		_:
			a.smooth = move_toward(a.smooth, 1.0, delta * 2.0)
	if a.smooth > 0.0:
		for k in range(3, line.size() - 1):
			line[k] = a.shown[k - 2].lerp((a.shown[k - 3] + a.shown[k - 1]) * 0.5, 0.5 * a.smooth)
	var where := PackedFloat32Array()
	where.resize(SPINE)
	var spine := a.spine
	var length := _even(line, spine, where)
	if a.grip > 0.0:
		length = lerpf(length, _wrap(a, line, spine), smoothstep(0.0, 0.45, a.grip))
	# The way its back faces, carried along from the root so its belly stays on the
	# inside of whatever it goes round.
	var back := a.back
	var was := (spine[1] - spine[0]).normalized()
	var up := (Vector3.UP - was * was.y)
	up = up.normalized() if up.length_squared() > 0.01 else a.out
	var held := smoothstep(0.0, 0.6, a.grip)
	for r in SPINE:
		var tan := spine[mini(r + 1, SPINE - 1)] - spine[maxi(r - 1, 0)]
		tan = tan.normalized() if tan.length_squared() > 0.000001 else was
		if was.dot(tan) > -0.999:
			up = Quaternion(was, tan) * up
		up = (up - tan * tan.dot(up)).normalized()
		was = tan
		back[r] = up
	# The tip's curl: each step along it turned a little more than the last.
	var curl := a.curl * (1.0 - held) * (0.35 if a.stump else 1.0)
	if absf(curl) > 0.02:
		var at := spine[CURL_FROM]
		var from := spine[CURL_FROM]
		var steps := float(SPINE - 1 - CURL_FROM)
		var turn := Quaternion.IDENTITY
		# (As it faced before any of this turned it.)
		var facing := back[CURL_FROM]
		for r in range(CURL_FROM, SPINE - 1):
			var seg := spine[r + 1] - from
			from = spine[r + 1]
			var side := seg.cross(facing)
			facing = back[r + 1]
			if side.length_squared() > 0.000001:
				var u := float(r - CURL_FROM + 1) / steps
				turn = Quaternion((turn * side).normalized(), -curl * 2.0 * u / steps) * turn
			at += turn * seg
			spine[r + 1] = at
			back[r + 1] = turn * back[r + 1]
	_lift(a, spine, where, 1.0 - _hauled() if a.grip < 0.5 else 0.0, delta)
	var ends := maxf(a.grown, STUMP) if a.stump else 1.0
	_under_wound(a, spine, delta)
	# Drawn out it thins, drawn in it thickens: there is only so much of it.
	var girth := clampf(pow(maxf(length, 0.5) / (ARM_NATURAL * ends), -0.45), 0.78, 1.16)
	girth *= 1.0 if a.stump else lerpf(0.5, 1.0, a.grown * _emerge)
	_unkink(spine, ends, girth)
	# The tower turns its belly to the stone.
	if held > 0.0:
		var axis := _tower
		for r in SPINE:
			var off := spine[r] - axis
			off.y = 0.0
			var near := held * smoothstep(5.0, 2.4, off.length())
			if near > 0.0:
				back[r] = back[r].slerp(off.normalized(), near).normalized() if back[r].dot(off) > -0.99 * off.length() else off.normalized()
	a.mat.set_shader_parameter("spine", spine)
	a.mat.set_shader_parameter("back", back)
	a.mat.set_shader_parameter("ends", ends)
	a.mat.set_shader_parameter("girth", girth)
	a.bent = girth
	var box := AABB(spine[0], Vector3.ZERO)
	for r in range(2, SPINE, 2):
		box = box.expand(spine[r])
	a.inst.custom_aabb = box.grow(2.0)

# No arm bends tighter than its own thickness allows, nor than BEND_MOST anywhere: a
# corner is carried on along the arm as a round turn. The tip is brought back to where it
# was, so a blow still lands where it lands.
func _unkink(spine: PackedVector3Array, ends: float, girth: float) -> void:
	var tip := spine[SPINE - 1]
	for pass_ in 3:
		var was := spine[0].direction_to(spine[1])
		var from := spine[1]
		var at := from
		var cut := false
		for r in range(1, SPINE - 1):
			var seg := spine[r + 1] - from
			from = spine[r + 1]
			var long := seg.length()
			if long < 0.0001:
				spine[r + 1] = at
				continue
			var way := seg / long
			var turn := was.angle_to(way)
			var thick := lerpf(ARM_THICK, ARM_TIP, float(r) / float(SPINE - 1) * ends) * girth
			var most := minf(0.62 / thick, BEND_MOST) * long
			if turn > most:
				var axle := was.cross(way)
				if axle.length_squared() < 0.000001:
					axle = was.cross(Vector3.UP)
				way = was.rotated(axle.normalized(), most)
				cut = true
			was = way
			at += way * long
			spine[r + 1] = at
		if not cut:
			return
		if pass_ == 2:
			return
		var drift := tip - at
		for r in range(2, SPINE):
			spine[r] += drift * smoothstep(0.0, 1.0, float(r - 1) / float(SPINE - 2))

# The arm round the lighthouse: up out of the sea to the tower's shoulder, then round it
# under the gallery, winding on as the grip closes.
func _wrap(a: Arm, line: PackedVector3Array, spine: PackedVector3Array) -> float:
	var axis := _tower
	var way := a.pts[0] - axis
	var bearing := atan2(way.z, way.x)
	# It lays hold on the south side, where it is seen from the game's camera, and winds
	# on the way it was already going.
	var hand := 1.0 if sin(bearing + 1.35) > sin(bearing - 1.35) else -1.0
	var ring := 1.9
	var on := bearing + hand * 1.35
	var foot := axis + Vector3(cos(on) * ring, 4.6, sin(on) * ring)
	var path := PackedVector3Array()
	for k in 7:
		path.append(line[k])
	# Up and over to it.
	var from := path[6]
	var top := maxf(foot.y, from.y) + 1.6
	path.append(Vector3(lerpf(from.x, foot.x, 0.5), lerpf(from.y, top, 0.75), lerpf(from.z, foot.z, 0.5)))
	var wound := 6.6 * smoothstep(0.15, 1.0, a.grip)
	var gone := 0.0
	var at := foot
	var step := 0.66
	for k in 11:
		path.append(at)
		var turn := maxf(minf(gone + step, wound) - gone, 0.0)
		if turn > 0.0:
			gone += turn
			# The coil draws in as the arm thins, so it lies on the stone.
			var g := on + hand * gone
			var near := ring - 0.055 * (gone / step - 1.0)
			at = axis + Vector3(cos(g) * near, 4.6 + 0.30 * gone / step, sin(g) * near)
		if turn < step:
			# What has not gone round yet feels about in the air beyond.
			var g := on + hand * gone
			at += Vector3(-sin(g) * hand, 0.25 + 0.2 * sin(_t * 2.0 + float(k)), cos(g) * hand) * ((step - turn) * ring * 0.8)
	var out := PackedVector3Array()
	out.resize(SPINE)
	var where := PackedFloat32Array()
	where.resize(SPINE)
	var length := _even(path, out, where, 7.5)
	var close := smoothstep(0.0, 0.45, a.grip)
	for r in SPINE:
		spine[r] = spine[r].lerp(out[r], close)
	return length

# Where the wound shows is where a weapon finds it, so the arm that is seen lies there.
func _under_wound(a: Arm, spine: PackedVector3Array, delta: float) -> void:
	var want := Vector3.ZERO
	if a.wound != Vector3.INF and a.grip <= 0.0 and a.act != Act.STRIKE:
		var best := INF
		var near := 16
		for r in range(8, SPINE):
			var d := Vector2(spine[r].x - a.wound.x, spine[r].z - a.wound.z).length_squared()
			if d < best:
				best = d
				near = r
		want = a.wound - spine[near]
		var down := want.y + 0.6 * lerpf(ARM_THICK, ARM_TIP, float(near) / float(SPINE - 1))
		want.y = 0.0
		want = want.limit_length(3.0)
		want.y = clampf(down, -1.8, 0.0)
		a.pull_at = lerpf(a.pull_at, float(near), 1.0 - exp(-5.0 * delta)) if a.pull.length_squared() > 0.01 else float(near)
	var left := minf(delta, 0.2)
	while left > 0.0:
		var h := minf(left, 0.02)
		left -= h
		a.pull_speed += ((want - a.pull) * 72.0 - a.pull_speed * 17.0) * h
		a.pull += a.pull_speed * h
	if a.pull.length_squared() < 0.0001:
		return
	for r in range(2, SPINE):
		var away := clampf(absf(float(r) - a.pull_at) / 9.0, 0.0, 1.0)
		spine[r] += a.pull * (0.5 + 0.5 * cos(PI * away)) * smoothstep(1.0, 6.0, float(r))

# Clear of the ground: what the land pushes up it pushes up gently, over its neighbours
# too, so an arm goes over an edge in a curve.
func _lift(a: Arm, spine: PackedVector3Array, where: PackedFloat32Array, share: float, delta: float) -> void:
	var up := PackedFloat32Array()
	up.resize(SPINE)
	var any := false
	for r in (SPINE if a.near_land else 0):
		var f := where[r] - 2.0
		if f <= 0.0:
			continue
		# The higher of the two points it lies between, easing into each at its place.
		var i := mini(int(f), CTRL - 2)
		var u := f - float(i)
		var top := maxf(a.ground[i], a.ground[i + 1])
		var ground := lerpf(a.ground[i], top, minf(u * 5.0, 1.0)) if u < 0.5 else lerpf(a.ground[i + 1], top, minf((1.0 - u) * 5.0, 1.0))
		var need := ground + 0.62 * lerpf(ARM_THICK, ARM_TIP, float(r) / float(SPINE - 1)) - spine[r].y
		if need > 0.0:
			up[r] = need * share * smoothstep(-2.2, -1.2, ground - Terrain.SEA_LEVEL)
			any = true
	if any:
		for pass_ in 3:
			var was := PackedFloat32Array(up)
			for r in range(1, SPINE - 1):
				up[r] = maxf(was[r], 0.27 * was[r - 1] + 0.46 * was[r] + 0.27 * was[r + 1]) if pass_ < 2 else 0.27 * was[r - 1] + 0.46 * was[r] + 0.27 * was[r + 1]
	# The ground comes and goes under it in steps; it does not hop over them.
	if a.lift.size() != SPINE:
		a.lift = up
	var quick := 1.0 - exp(-delta * (45.0 if a.act == Act.STRIKE or a.act == Act.LIE else 9.0))
	for r in SPINE:
		var held := lerpf(a.lift[r], up[r], quick)
		a.lift[r] = held
		spine[r].y += held

func _show_webs(delta: float) -> void:
	var middle := _head.global_transform * Vector3(0.0, 0.3, 0.0)
	for w in ARMS:
		var a := _arms[ROUND[w]]
		var b := _arms[ROUND[(w + 1) % ARMS]]
		var on := a.inst.visible and b.inst.visible
		var want := 0.0
		if on:
			# Where the arms part far, or either is not all there, the skin draws back.
			var apart := maxf(a.spine[7].distance_to(b.spine[7]), a.spine[11].distance_to(b.spine[11]) * 0.62)
			want = lerpf(1.0, 0.45, smoothstep(6.5, 15.0, apart)) * minf(minf(a.grown, b.grown) * _emerge * 1.5, 1.0)
		_web_reach[w] = lerpf(_web_reach[w], want, 1.0 - exp(-5.0 * delta)) if on else 0.0
		_webs[w].visible = on and _web_reach[w] > 0.05
		if not _webs[w].visible:
			continue
		var m := _web_mats[w]
		# Before the face it is cut high, for the beak.
		var front := w == 3
		m.set_shader_parameter("one", a.spine.slice(0, WEB_POINTS))
		m.set_shader_parameter("two", b.spine.slice(0, WEB_POINTS))
		# (And not run out along those two arms, where all there'd be of it is a strap.)
		m.set_shader_parameter("reach", (7.5 if front else WEB_REACH) * _web_reach[w])
		m.set_shader_parameter("hem", (6.0 if front else 9.6) * _web_reach[w])
		m.set_shader_parameter("middle", middle)
		m.set_shader_parameter("clock", _t + float(w))
		m.set_shader_parameter("sea", Terrain.SEA_LEVEL)
		m.set_shader_parameter("awash", _emerge * (1.0 - _rear))
		_webs[w].custom_aabb = a.inst.custom_aabb.merge(b.inst.custom_aabb)

# Water let go from the undersides of arms that have come up out of the sea.
func _show_drips(delta: float) -> void:
	if _drips == null or not is_inside_tree():
		return
	_drip_t += minf(delta, 0.1)
	while _drip_t > 0.03:
		_drip_t -= 0.03
		var a := _arms[randi() % ARMS]
		if not a.inst.visible or a.wet < 0.05 or randf() > a.wet:
			continue
		for n in 3:
			var r := randi_range(5, SPINE - 3)
			var p := a.spine[r]
			if p.y > Terrain.SEA_LEVEL + 1.0:
				p -= a.back[r] * a.bent * lerpf(ARM_THICK, ARM_TIP, float(r) / float(SPINE - 1)) * 0.7
				_drips.emit_particle(Transform3D(Basis.IDENTITY, p), Vector3(0.0, -0.6, 0.0), Color.WHITE, Color.WHITE,
					GPUParticles3D.EMIT_FLAG_POSITION | GPUParticles3D.EMIT_FLAG_VELOCITY)

# The end of a severed arm, falling: it drops where it was, writhes, and is still.
func _drop_piece(a: Arm) -> void:
	if not a.showing or not a.inst.visible or a.grown < 0.8:
		return
	var from := int(STUMP * float(SPINE - 1))
	var m: ShaderMaterial = a.mat.duplicate()
	var pts := PackedVector3Array()
	var back := PackedVector3Array()
	var speed := PackedVector3Array()
	# How low each bit of it will come to lie.
	var rest := PackedFloat32Array()
	for r in SPINE:
		var f := lerpf(float(from), float(SPINE - 1), float(r) / float(SPINE - 1))
		var k := mini(int(f), SPINE - 2)
		pts.append(a.spine[k].lerp(a.spine[k + 1], f - float(k)))
		back.append(a.back[k])
		rest.append(maxf(Terrain.height_at(pts[r].x, pts[r].z), Terrain.SEA_LEVEL - 0.3) + 0.4 * lerpf(0.9, 0.12, float(r) / float(SPINE - 1)))
		var s := float(r) / float(SPINE - 1)
		speed.append(a.out * lerpf(0.6, 2.6, s) + Vector3(0.0, 1.2 * sin(PI * s), 0.0))
	m.set_shader_parameter("begins", STUMP)
	m.set_shader_parameter("ends", 1.0)
	m.set_shader_parameter("back", back)
	var inst := _swept(a.inst.mesh, m)
	inst.visible = true
	_pieces.append({"inst": inst, "mat": m, "pts": pts, "speed": speed, "rest": rest, "t": 0.0, "phase": a.phase})

func _show_pieces(delta: float) -> void:
	for i in range(_pieces.size() - 1, -1, -1):
		var d: Dictionary = _pieces[i]
		var pts: PackedVector3Array = d["pts"]
		var speed: PackedVector3Array = d["speed"]
		var rest: PackedFloat32Array = d["rest"]
		d["t"] = float(d["t"]) + delta
		var t: float = d["t"]
		if t > 7.0:
			(d["inst"] as Node).queue_free()
			_pieces.remove_at(i)
			continue
		var sunk := 2.6 * smoothstep(4.0, 7.0, t)
		var alive := exp(-t * 0.7)
		var out := PackedVector3Array()
		var box := AABB(pts[0], Vector3.ZERO)
		for r in SPINE:
			var s := float(r) / float(SPINE - 1)
			speed[r].y -= 11.0 * delta
			var p := pts[r] + speed[r] * delta
			if p.y < rest[r]:
				p.y = rest[r]
				speed[r] = Vector3.ZERO
			pts[r] = p
			var writhe := Vector3(sin(t * 6.0 + s * 7.0 + float(d["phase"])), 0.6 * absf(sin(t * 7.3 + s * 5.0)), cos(t * 5.1 + s * 6.0)) * (0.75 * alive * s)
			out.append(p + writhe - Vector3(0.0, sunk, 0.0))
			box = box.expand(out[r])
		d["pts"] = pts
		d["speed"] = speed
		(d["mat"] as ShaderMaterial).set_shader_parameter("spine", out)
		(d["inst"] as MeshInstance3D).custom_aabb = box.grow(1.5)

# ---- the sea breaking white round it ----

# How far out its side is, all round, at each height up it: the line the water makes round it
# is wherever the sea has got to. Measured once, off the model.
func _measure(mesh: Mesh) -> void:
	_round.resize(SIDES)
	_through.resize(ARMS)
	_water.resize(PLACES)
	if mesh == null or not _sides.is_empty():
		return
	for k in LEVELS:
		var row := PackedFloat32Array()
		row.resize(SIDES)
		_sides.append(row)
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var hang = arrays[Mesh.ARRAY_TEX_UV2]
		for j in points.size():
			var v := points[j]
			# (Weed hangs clear of it: the sea breaks on the skin.)
			if hang != null and hang[j].x > 0.0:
				continue
			var k := clampi(roundi((v.y - SIDE_LOW) / SIDE_STEP), 0, LEVELS - 1)
			var i := posmod(roundi(atan2(v.x, v.z - MIDDLE) / TAU * float(SIDES)), SIDES)
			_sides[k][i] = maxf(_sides[k][i], Vector2(v.x, v.z - MIDDLE).length())
	# (No spikes, and no gaps.)
	for k in LEVELS:
		var row := _sides[k]
		var eased := row.duplicate()
		for i in SIDES:
			eased[i] = 0.25 * row[posmod(i - 1, SIDES)] + 0.5 * row[i] + 0.25 * row[(i + 1) % SIDES]
		_sides[k] = eased

# It churns the sea white as it moves, and the white lies there a while after it has gone.
func _step_white(delta: float) -> void:
	var want := 0.0
	if _pivot.visible:
		want = maxf(0.42, maxf(1.0 if _rise_dir != 0.0 else 0.0, maxf(0.8 * _roar, 0.9 * _rear))) * smoothstep(0.05, 0.35, risen)
	_white = move_toward(_white, want, delta * (0.9 if want > _white else 0.17))
	if _white <= 0.0 or _sides.is_empty():
		if _was_white:
			_was_white = false
			SeaWaves.stand_beast(Vector2.ZERO, 0.0, _round, _through, 0.0)
		return
	_was_white = true
	var f := clampf((Terrain.SEA_LEVEL - _head.global_position.y - SIDE_LOW) / SIDE_STEP, 0.0, float(LEVELS) - 1.001)
	var k := int(f)
	for i in SIDES:
		_round[i] = maxf(lerpf(_sides[k][i], _sides[k + 1][i], f - float(k)), _round[i] - delta * 1.1)
	var mid := _pivot.global_transform * Vector3(0.0, 0.0, MIDDLE)
	var yaw := _pivot.global_rotation.y
	# How high the water is round it, and at each arm: a few of them each frame.
	for j in range(_frame % 3, PLACES, 3):
		var a := TAU * float(j) / float(PLACES)
		var out := Vector3(sin(a), 0.0, cos(a)).rotated(Vector3.UP, yaw) * _round[j * SIDES / PLACES]
		_water[j] = Terrain.SEA_LEVEL + SeaWaves.height(mid.x + out.x, mid.z + out.z)
	_head_mat.set_shader_parameter("water", _water)
	for i in ARMS:
		var arm := _arms[i]
		_through[i] = Vector3(0.0, 0.0, -100.0)
		if not arm.showing or arm.spine.is_empty():
			arm.mat.set_shader_parameter("water", Vector4(0.0, -100.0, 0.0, 1.0))
			continue
		for r in range(1, SPINE):
			if arm.spine[r - 1].y < Terrain.SEA_LEVEL and arm.spine[r].y >= Terrain.SEA_LEVEL:
				var p := arm.spine[r]
				_through[i] = Vector3(p.x, p.z, lerpf(1.0, 0.15, float(r) / float(SPINE - 1)) * arm.bent)
				if posmod(i, 3) == _frame % 3:
					arm.mat.set_shader_parameter("water", Vector4(p.x, Terrain.SEA_LEVEL + SeaWaves.height(p.x, p.z), p.z, _through[i].z))
				break
		# (All of it clear of the water, or all under.)
		if _through[i].z < -50.0:
			arm.mat.set_shader_parameter("water", Vector4(0.0, -100.0, 0.0, 1.0))
	SeaWaves.stand_beast(Vector2(mid.x, mid.z), yaw, _round, _through, _white)

# ---- water and spray ----
# Every machine makes its own (the body is only looks), so none of it goes over the network.

# Where spray and splashes are put: the world, not whatever is carrying the body about.
func _fx_parent() -> Node:
	var scene := get_tree().current_scene
	return scene if scene != null else get_parent()

func _fx_splash(at: Vector3, size: float) -> void:
	if not is_inside_tree():
		return
	var was := FX.ambient
	FX.ambient = true
	FX.splash(_fx_parent(), at, size)
	FX.ambient = was

func _fx_breaker(at: Vector3, size: float) -> void:
	if is_inside_tree():
		FX.breaker(_fx_parent(), Vector3(at.x, Terrain.SEA_LEVEL, at.z), size)

func _fx_spray(at: Vector3, dir: Vector3) -> void:
	if not is_inside_tree():
		return
	var was := FX.ambient
	FX.ambient = true
	FX.spray(_fx_parent(), at, dir, ICHOR)
	FX.ambient = was
	# Big enough to see from the lamp room.
	FX.gout(_fx_parent(), at, (dir + Vector3.UP).normalized(), ICHOR)

# The swell as it breaks the surface or goes under: a ring of white water round it.
func _swell(size: float) -> void:
	for i in 8:
		var a := TAU * float(i) / 8.0
		_fx_splash(global_position + Vector3(cos(a), 0.0, sin(a)) * HEAD_RADIUS * 1.1, size)

# A slam landing: white water in the sea, a burst of dirt and stones on land.
func _fx_impact(at: Vector3) -> void:
	if not is_inside_tree():
		return
	if Terrain.height_at(at.x, at.z) < Terrain.SEA_LEVEL:
		_fx_breaker(at, 1.6)
		return
	var puff := FX.emitter(_fx_parent(), at + Vector3(0.0, 0.3, 0.0), FX._puff_mesh_ref(), Color(0.5, 0.46, 0.4, 0.5), 10, 1.2,
		Vector3.UP, 85.0, 1.5, 4.0, 0.5, 1.0, 2.2, true, true)
	if puff != null:
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
