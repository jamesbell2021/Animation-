class_name Gull
extends Node3D
## One seabird: a herring gull, a gannet, a puffin or a shag. It flies in its own way (a
## gull soars with its wings in a shallow M, a puffin whirrs, a shag beats low and
## straight), lands on a perch or on the water, stands with its wings folded, and takes
## off again. A shag holds its wings out to dry; a gannet folds up and drops into the sea
## after a fish. GullFlocks decides where it goes; this does the flying.

enum Mode { GONE, FLY, PERCH, UNDER }

## speed: m/s; flap: beats a second; soar: how much of the time it needn't; wrist and
## shoulder: the wing's joints on the model; dry: where the shoulders are when it stands
## with its wings out; voice: its calls.
const SPECIES := {
	"gull": {"speed": 6.5, "flap": 3.6, "soar": true, "wrist": 0.32, "shoulder": Vector3(0.04, 0.045, -0.02), "voice": ["gull_call", "gull_laugh"]},
	"gannet": {"speed": 9.5, "flap": 2.8, "soar": true, "wrist": 0.42, "shoulder": Vector3(0.05, 0.045, -0.02), "voice": ["gannet"]},
	"puffin": {"speed": 9.0, "flap": 9.0, "soar": false, "wrist": 0.11, "shoulder": Vector3(0.03, 0.022, -0.01), "voice": ["puffin"]},
	"shag": {"speed": 8.0, "flap": 5.0, "soar": false, "wrist": 0.24, "shoulder": Vector3(0.04, 0.035, -0.02), "dry": Vector3(0.05, 0.33, -0.01), "voice": []},
}

const ACCEL := 9.0

var species := "gull"
var mode := Mode.GONE
var vel := Vector3.ZERO
## Where it's flying: "orbit" round orbit_c, to "perch", "leave" for good, or "dive" at someone.
var task := "orbit"
var orbit_c := Vector3.ZERO
var orbit_r := 8.0
var orbit_w := 0.4
var orbit_a := 0.0
var perch := Vector3.ZERO
var perch_yaw := 0.0
var perch_id := -1
var victim: Node3D
var leave_dir := Vector3.FORWARD
var task_t := 0.0
## What GullFlocks has it doing (colony, loafer, flock n...), and its own clock.
var role := ""
var flock := -1
var timer := 0.0
## Which perches it uses, and where it circles before it settles.
var kind := 0
var home := Vector3.ZERO
## Coming or going in a hurry (the fog's behind it).
var haste := 1.0
## Sitting on the water, not on anything.
var afloat := false

# The ground (or the sea) under it, looked up now and then while it's well above it.
var _floor := 0.0
var _floor_t := 0.0
var _flap := 0.0
var _flapping := 0.0
var _flap_burst := 0.0
var _yaw := 0.0
var _roll := 0.0
var _idle_t := 0.0
var _pose_t := 0.0
var _pose := ""
var _body: Node3D
var _wing_in: Array[Node3D] = []
var _wing_out: Array[Node3D] = []
var _fly: MeshInstance3D
var _stand_mesh: MeshInstance3D
var _swim: MeshInstance3D
var _fold: MeshInstance3D
var _wings_node: Node3D
var _k: Dictionary
## How far its wings are swept back against its sides (a gannet falling).
var _swept := 0.0

static var _parts := {}

func _ready() -> void:
	_k = SPECIES[species]
	_build()
	# (Puffins a little over life size, or nobody would ever see one.)
	if species == "puffin":
		_body.scale = Vector3.ONE * 1.35
	_flap = randf() * TAU
	visible = false

# ---- orders ----

func appear(at: Vector3) -> void:
	global_position = at
	vel = Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)).normalized() * float(_k["speed"])
	mode = Mode.FLY
	visible = true
	_show_flying(true)

func orbit(c: Vector3, r: float, w: float) -> void:
	if mode == Mode.PERCH:
		_take_off()
	task = "orbit"
	orbit_c = c
	orbit_r = r
	orbit_w = w
	orbit_a = atan2(global_position.x - c.x, global_position.z - c.z)
	task_t = 0.0

func land_at(p: Vector3, yaw: float, id: int, on_water: bool = false) -> void:
	if mode == Mode.PERCH:
		_take_off()
	task = "perch"
	perch = p
	perch_yaw = yaw
	perch_id = id
	afloat = on_water
	task_t = 0.0

## A gannet's dive: over the water at `at`, straight down, under, and up again.
func plunge(at: Vector3) -> void:
	if mode != Mode.FLY:
		return
	task = "plunge"
	perch = at
	task_t = 0.0

func leave(dir: Vector3) -> void:
	if mode == Mode.GONE:
		return
	if mode == Mode.UNDER:
		mode = Mode.GONE
		return
	if mode == Mode.PERCH:
		_take_off()
	task = "leave"
	leave_dir = Vector3(dir.x, 0.0, dir.z).normalized()
	task_t = 0.0

func dive(at: Node3D) -> void:
	if mode != Mode.FLY:
		return
	task = "dive"
	victim = at
	task_t = 0.0

func is_perched() -> bool:
	return mode == Mode.PERCH

func _take_off() -> void:
	mode = Mode.FLY
	perch_id = -1
	if afloat:
		_splash(0.3)
	afloat = false
	vel = Vector3(-sin(_yaw), 0.0, -cos(_yaw)) * 2.0 + Vector3(0.0, 3.2, 0.0)
	_flap_burst = 1.2
	_show_flying(true)
	rotation = Vector3(0.0, _yaw, 0.0)

# ---- flying ----

func _process(delta: float) -> void:
	if mode == Mode.GONE:
		return
	task_t += delta
	timer -= delta
	if mode == Mode.PERCH:
		_stand(delta)
		return
	if mode == Mode.UNDER:
		_under(delta)
		return
	var target := global_position
	var top := float(_k["speed"]) * haste
	var speed := top
	match task:
		"orbit":
			orbit_a += orbit_w * delta
			target = orbit_c + Vector3(sin(orbit_a), 0.0, cos(orbit_a)) * orbit_r + Vector3(0.0, sin(orbit_a * 2.3) * 0.8, 0.0)
		"perch":
			target = perch
			var d := global_position.distance_to(target)
			# Come in from above and slow down to land.
			if d > 2.5:
				target += Vector3(0.0, minf(d * 0.35, 3.0), 0.0)
			speed = clampf(d * 1.6, 1.0, top)
			if d < 0.3 or (d < 0.8 and task_t > 25.0):
				_land()
				return
		"leave":
			target = global_position + leave_dir * 20.0 + Vector3(0.0, 6.0 if global_position.y < 28.0 else 0.0, 0.0)
			speed = top * 1.15
			if task_t > 16.0 / haste:
				mode = Mode.GONE
				visible = false
				return
		"plunge":
			var over := Vector3(perch.x, global_position.y, perch.z)
			if _swept < 0.5 and Geo.flat_dist(global_position, perch) > 2.2 and task_t < 9.0:
				target = over
			else:
				# Wings back, nose down, and let go.
				_swept = move_toward(_swept, 1.0, delta * 4.0)
				target = perch + Vector3(0.0, -4.0, 0.0)
				speed = 19.0
				vel = vel.lerp((target - global_position).normalized() * speed, 1.0 - exp(-delta * 5.0))
				if global_position.y <= Terrain.SEA_LEVEL + 0.2:
					_splash(1.15)
					FX.ambient_plunge(get_parent(), Vector3(global_position.x, Terrain.SEA_LEVEL, global_position.z), 0.6)
					mode = Mode.UNDER
					visible = false
					timer = randf_range(1.4, 2.6)
					_swept = 0.0
					return
		"dive":
			if victim == null or not is_instance_valid(victim) or task_t > 2.5:
				task = "orbit"
			else:
				target = victim.global_position + Vector3(0.0, 2.4, 0.0)
				speed = top * 1.25
				if global_position.distance_to(target) < 1.0:
					task = "orbit"
					vel.y += 4.0
	var want := (target - global_position)
	want = want.normalized() * speed if want.length() > 0.05 else Vector3.ZERO
	vel = vel.move_toward(want, ACCEL * delta)
	global_position += vel * delta
	# Never into the ground or the sea.
	if task == "plunge":
		_orient(delta)
		_wings(delta)
		return
	_floor_t -= delta
	if _floor_t <= 0.0 or global_position.y < _floor + 4.0:
		_floor_t = randf_range(0.15, 0.25)
		_floor = maxf(Terrain.height_at(global_position.x, global_position.z), Terrain.SEA_LEVEL) + 0.35
	if global_position.y < _floor and task != "perch":
		global_position.y = _floor
		vel.y = maxf(vel.y, 1.0)
	_orient(delta)
	_wings(delta)

func _orient(delta: float) -> void:
	var flat := Vector2(vel.x, vel.z)
	if flat.length() > 0.3:
		var yaw := atan2(-vel.x, -vel.z)
		var turn := angle_difference(_yaw, yaw) / maxf(delta, 0.001)
		_yaw = yaw
		_roll = lerpf(_roll, clampf(-turn * 0.22, -0.8, 0.8), minf(1.0, delta * 4.0))
	var pitch := clampf(atan2(vel.y, maxf(flat.length(), 0.1)) * 0.6, -0.5, 0.5)
	pitch = lerpf(pitch, atan2(vel.y, maxf(flat.length(), 0.1)), _swept)
	rotation = Vector3(pitch, _yaw, _roll)

func _wings(delta: float) -> void:
	# Flap climbing, slow, or in a burst now and then; otherwise soar, if it's one that can.
	_flap_burst -= delta
	if _flap_burst < -randf_range(3.0, 7.0):
		_flap_burst = randf_range(0.8, 1.6)
	var hard: bool = not bool(_k["soar"]) or vel.y > 0.6 or Vector2(vel.x, vel.z).length() < 3.5 or _flap_burst > 0.0 or task == "perch"
	_flapping = move_toward(_flapping, 1.0 if hard else 0.0, delta * 3.0)
	_flap += delta * TAU * float(_k["flap"]) * (1.0 + 0.3 * _flapping)
	var beat := sin(_flap) * 0.85 * _flapping
	# Soaring, the arm raised a little and the hand bent down: the gull's M.
	var inner := 0.12 * (1.0 - _flapping) + beat
	var outer := -0.22 * (1.0 - _flapping) + sin(_flap - 0.6) * 0.35 * _flapping
	if task == "perch" and global_position.distance_to(perch) < 1.4:
		# Flaring to land: wings up and back.
		inner = 0.9
		outer = 0.3
	inner = lerpf(inner, -0.15, _swept)
	outer = lerpf(outer, 0.0, _swept)
	for i in 2:
		var s := 1.0 if i == 0 else -1.0
		_wing_in[i].rotation = Vector3(0.0, -s * 1.15 * _swept, s * inner)
		# (The hand is inside the arm's mirror: it needs no sign of its own.)
		_wing_out[i].rotation = Vector3(0.0, -0.35 * _swept, outer)

func _land() -> void:
	mode = Mode.PERCH
	global_position = perch
	if afloat:
		_splash(0.35)
	_yaw = perch_yaw
	rotation = Vector3(0.0, _yaw, 0.0)
	vel = Vector3.ZERO
	_show_flying(false)
	_idle_t = randf_range(1.0, 4.0)

func _stand(delta: float) -> void:
	_idle_t -= delta
	_pose_t -= delta
	if _pose_t <= 0.0 and _pose != "":
		_pose = ""
		_show_flying(false)
		_body.rotation = Vector3.ZERO
	if _idle_t <= 0.0:
		_idle_t = randf_range(2.0, 6.0)
		var r := randf()
		if r < 0.4:
			# Turn about.
			_yaw += randf_range(-1.2, 1.2)
		elif r < 0.6:
			# The long call: head thrown back.
			_pose = "call"
			_pose_t = 1.3
		elif r < 0.8:
			_pose = "peck"
			_pose_t = 1.1
		if species == "shag" and not afloat and r > 0.35:
			_pose = "dry"
			_pose_t = randf_range(7.0, 16.0)
			_idle_t = _pose_t + randf_range(2.0, 6.0)
	rotation = Vector3(0.0, lerp_angle(rotation.y, _yaw, minf(1.0, delta * 5.0)), 0.0)
	if afloat:
		# Riding the swell.
		_bob += delta
		global_position.y = perch.y + SeaWaves.height(perch.x, perch.z)
		rotation.z = 0.05 * sin(_bob * 1.1 + perch.z)
	match _pose:
		"call":
			_body.rotation.x = lerpf(_body.rotation.x, 0.14 if afloat else 0.32, minf(1.0, delta * 8.0))
		"peck":
			_body.rotation.x = lerpf(_body.rotation.x, -0.42 * absf(sin(_pose_t * 6.0)), minf(1.0, delta * 14.0))
		"dry":
			_wings_node.visible = true
			if _fold != null:
				_fold.visible = false
			var at: Vector3 = _k["dry"]
			for i in 2:
				var s := 1.0 if i == 0 else -1.0
				_wing_in[i].position = Vector3(s * at.x, at.y, at.z)
				# Hung out, trailing edge down, shivering a little.
				_wing_in[i].rotation = Vector3(0.95, 0.0, s * (0.28 + 0.03 * sin(_pose_t * 9.0)))
				_wing_out[i].rotation = Vector3(0.0, 0.0, -0.5)

# A gannet with its fish: up it comes, sits a moment, and goes back to it.
func _under(delta: float) -> void:
	timer -= delta
	if timer > 0.0:
		return
	afloat = true
	perch = Vector3(global_position.x + randf_range(-1.0, 1.0), Terrain.SEA_LEVEL, global_position.z + randf_range(-1.0, 1.0))
	perch_id = -1
	visible = true
	_land()
	timer = randf_range(3.0, 7.0)

var _bob := randf() * 10.0

func _splash(size: float) -> void:
	FX.ripple(get_parent(), Vector3(global_position.x, Terrain.SEA_LEVEL, global_position.z), size)

func _show_flying(on: bool) -> void:
	_fly.visible = on
	_wings_node.visible = on
	_stand_mesh.visible = not on and not afloat
	_swim.visible = not on and afloat
	if _fold != null:
		_fold.visible = not on and not afloat
	var at: Vector3 = _k["shoulder"]
	for i in 2:
		_wing_in[i].position = Vector3((1.0 if i == 0 else -1.0) * at.x, at.y, at.z)
	_body.rotation = Vector3.ZERO

# ---- the bird ----

func _build() -> void:
	var parts := parts_of(species)
	_body = Node3D.new()
	add_child(_body)
	_fly = _mi(_body, parts, "fly")
	_stand_mesh = _mi(_body, parts, "stand")
	_swim = _mi(_body, parts, "swim")
	_fold = _mi(_body, parts, "fold") if parts.has("fold") else null
	_wings_node = Node3D.new()
	_body.add_child(_wings_node)
	for i in 2:
		var s := 1.0 if i == 0 else -1.0
		var shoulder := Node3D.new()
		var at: Vector3 = _k["shoulder"]
		shoulder.position = Vector3(s * at.x, at.y, at.z)
		shoulder.scale = Vector3(s, 1.0, 1.0)
		_wings_node.add_child(shoulder)
		_mi(shoulder, parts, "wing_in")
		var wrist := Node3D.new()
		wrist.position = Vector3(float(_k["wrist"]), 0.0, 0.0)
		shoulder.add_child(wrist)
		_mi(wrist, parts, "wing_out")
		_wing_in.append(shoulder)
		_wing_out.append(wrist)
	_show_flying(true)

func _mi(parent: Node3D, parts: Dictionary, key: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = parts[key]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

## A model's meshes by name (art/wildlife, art/source/wildlife/build_wildlife.py), their
## one material made to show from both sides.
static func parts_of(model: String) -> Dictionary:
	if _parts.has(model):
		return _parts[model]
	var out := {}
	var inst: Node = load("res://art/wildlife/%s.glb" % model).instantiate()
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		var mat := mi.mesh.surface_get_material(0) as BaseMaterial3D
		if mat != null:
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			mat.roughness = 0.75
		out[String(mi.name)] = mi.mesh
	inst.free()
	_parts[model] = out
	return out
