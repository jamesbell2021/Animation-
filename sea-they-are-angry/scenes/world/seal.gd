class_name Seal
extends Node3D
## A grey seal. Out of the water it lies on the rock or the sand, looks about, scratches,
## yawns and sings; come too close (or let the fog come) and it humps down the beach and
## slides in. In the water it bottles: just its head, turning to watch whoever is ashore,
## then a breath and gone, to come up somewhere else. One with a bed comes back to it when
## there's nobody by.

enum Mode { HAULED, GOING, UP, DOWN, GONE, COMING }

const SEA := Terrain.SEA_LEVEL
const FLUSH := 5.0

var mode := Mode.HAULED
## Where it can swim, a list of Vector2; where it lies, if it's one that hauls out.
var waters: Array = []
var bed := Vector3.INF
var bed_yaw := 0.0
var here := true
var t := 0.0
var _haul: MeshInstance3D
var _bob: MeshInstance3D
var _look := 0.0
var _hump := 0.0
var _slide_dir := Vector3.ZERO
var _size := randf_range(0.88, 1.12)
var _sing := randf_range(4.0, 20.0)
var _going_t := 0.0

func _ready() -> void:
	var parts := Gull.parts_of("seal")
	_haul = MeshInstance3D.new()
	_haul.mesh = parts["haul"]
	add_child(_haul)
	_bob = MeshInstance3D.new()
	_bob.mesh = parts["bob"]
	add_child(_bob)
	for m: MeshInstance3D in [_haul, _bob]:
		m.scale = Vector3.ONE * _size
	# Wet and thick-coated: a soft shine.
	var mat := _haul.mesh.surface_get_material(0) as BaseMaterial3D
	if mat != null:
		mat.roughness = 0.42
	mode = Mode.GONE
	visible = false

func _lie() -> void:
	mode = Mode.HAULED
	global_position = bed
	rotation = Vector3(_lean().x, bed_yaw, _lean().y)
	_haul.visible = true
	_bob.visible = false
	t = randf_range(2.0, 7.0)

# How the ground lies under it.
func _lean() -> Vector2:
	var f := Vector3(-sin(bed_yaw), 0.0, -cos(bed_yaw))
	var r := Vector3(-f.z, 0.0, f.x)
	var h := func(o: Vector3) -> float: return maxf(Terrain.height_at(bed.x + o.x, bed.z + o.z), SEA - 0.1)
	return Vector2(clampf(atan2(h.call(f * 0.7) - h.call(-f * 0.7), 1.4), -0.4, 0.4), clampf(atan2(h.call(r * 0.4) - h.call(-r * 0.4), 0.8), -0.3, 0.3))

func _dive(for_s: float) -> void:
	mode = Mode.DOWN
	t = for_s
	_haul.visible = false

func _people() -> Array:
	return get_tree().get_nodes_in_group("player") + get_tree().get_nodes_in_group("fighters")

func _nearest() -> Node3D:
	var best: Node3D = null
	var d := 30.0
	for p in _people():
		if p is Node3D and Geo.flat_dist(p.global_position, global_position) < d:
			d = Geo.flat_dist(p.global_position, global_position)
			best = p
	return best

func _process(delta: float) -> void:
	t -= delta
	match mode:
		Mode.HAULED:
			_rest(delta)
		Mode.GOING:
			_go(delta)
		Mode.UP:
			_bottle(delta)
		Mode.DOWN:
			_bob.position.y = move_toward(_bob.position.y, -0.8, delta * 0.7)
			_bob.visible = _bob.position.y > -0.6 and _bob.visible
			if t <= 0.0:
				if not here:
					mode = Mode.GONE
					visible = false
				elif bed != Vector3.INF and randf() < 0.55 and _bed_clear():
					_haul_out()
				else:
					_surface()
		Mode.GONE:
			if here:
				visible = true
				_bob.visible = false
				_dive(randf_range(1.0, 8.0))
		Mode.COMING:
			_come(delta)

func _rest(delta: float) -> void:
	var who := _nearest()
	if not here or (who != null and Geo.flat_dist(who.global_position, global_position) < FLUSH):
		_going_t -= delta
		if _going_t < -0.0 and mode == Mode.HAULED:
			_flee()
		return
	_going_t = randf_range(0.0, 0.8)
	# Breathing, and its head going round to see.
	if t <= 0.0:
		t = randf_range(2.5, 7.0)
		_look = randf_range(-0.35, 0.35)
	_haul.rotation.y = lerpf(_haul.rotation.y, _look * 0.5, delta * 1.4)
	_haul.scale = Vector3(1.0 + 0.012 * sin(Time.get_ticks_msec() * 0.0016 + bed.x), 1.0 + 0.02 * sin(Time.get_ticks_msec() * 0.0016 + bed.x), 1.0) * _size
	_sing -= delta
	if _sing <= 0.0:
		_sing = randf_range(14.0, 38.0)
		Audio.ambient_sfx("seal", global_position, -7.0, 0.16)

func _bed_clear() -> bool:
	for p in _people():
		if p is Node3D and Geo.flat_dist(p.global_position, bed) < FLUSH + 3.0:
			return false
	return true

# Out of the sea and up to where it likes to lie, a heave at a time.
func _haul_out() -> void:
	global_position = bed
	var r := _to_water()
	global_position = bed + _slide_dir * r
	global_position.y = SEA - 0.4
	rotation = Vector3(0.0, atan2(_slide_dir.x, _slide_dir.z), 0.0)
	_bob.visible = false
	_haul.visible = true
	_haul.rotation.y = 0.0
	mode = Mode.COMING
	_going_t = 0.0
	FX.ripple(get_parent(), Vector3(global_position.x, SEA, global_position.z), 1.2)

func _come(delta: float) -> void:
	_going_t += delta
	_hump += delta * 6.0
	var lunge := maxf(0.0, sin(_hump))
	var left := Geo.flat_dist(global_position, bed)
	global_position += -_slide_dir * minf(left, (0.3 + 1.5 * lunge) * delta)
	global_position.y = maxf(Terrain.height_at(global_position.x, global_position.z), SEA - 0.45) + 0.07 * lunge
	rotation.x = 0.12 * cos(_hump)
	if not here or not _bed_clear():
		_flee()
	elif left < 0.12:
		bed_yaw = rotation.y
		_lie()

func _flee() -> void:
	mode = Mode.GOING
	_going_t = 0.0
	_to_water()
	if randf() < 0.6:
		Audio.ambient_sfx("seal", global_position, -5.0, 0.2)

# The nearest water, the straightest way down: sets _slide_dir, gives how far.
func _to_water() -> float:
	var best := INF
	for i in 16:
		var a := TAU * float(i) / 16.0
		var d := Vector3(sin(a), 0.0, cos(a))
		for r: float in [2.0, 4.0, 7.0]:
			var h := Terrain.height_at(global_position.x + d.x * r, global_position.z + d.z * r)
			if h < SEA - 0.6 and r < best:
				best = r
				_slide_dir = d
	if best == INF:
		_slide_dir = Vector3(-sin(rotation.y), 0.0, -cos(rotation.y))
		return 4.0
	return best

func _go(delta: float) -> void:
	_going_t += delta
	_hump += delta * 9.0
	var y := atan2(-_slide_dir.x, -_slide_dir.z)
	rotation.y = lerp_angle(rotation.y, y, minf(1.0, delta * 5.0))
	var lunge := maxf(0.0, sin(_hump))
	global_position += _slide_dir * (0.6 + 2.6 * lunge) * delta
	var g := Terrain.height_at(global_position.x, global_position.z)
	global_position.y = maxf(g, SEA - 0.45) + 0.10 * lunge
	rotation.x = 0.14 * cos(_hump)
	if g < SEA - 0.55 or _going_t > 9.0:
		FX.ambient_plunge(get_parent(), Vector3(global_position.x, SEA, global_position.z), 0.7)
		Audio.ambient_sfx("splash", global_position, -6.0, 0.15)
		_haul.visible = false
		_haul.rotation.y = 0.0
		_bob.visible = false
		rotation = Vector3.ZERO
		_dive(randf_range(5.0, 10.0))

func _surface() -> void:
	if waters.is_empty():
		mode = Mode.GONE
		visible = false
		return
	var near: Array = waters.filter(func(w: Vector2) -> bool: return w.distance_to(Vector2(global_position.x, global_position.z)) < 12.0)
	var w: Vector2 = near[randi() % near.size()] if not near.is_empty() else waters[randi() % waters.size()]
	global_position = Vector3(w.x + randf_range(-1.2, 1.2), SEA, w.y + randf_range(-1.2, 1.2))
	rotation = Vector3(0.0, randf() * TAU, 0.0)
	mode = Mode.UP
	t = randf_range(7.0, 18.0)
	_bob.position.y = -0.55
	_bob.visible = true
	FX.ripple(get_parent(), global_position, 0.9)
	Audio.ambient_sfx("porpoise_blow", global_position, -16.0, 0.25)

func _bottle(delta: float) -> void:
	var ms := Time.get_ticks_msec() * 0.001
	_bob.position.y = lerpf(_bob.position.y, 0.02 + 0.05 * sin(ms * 1.2 + global_position.x), minf(1.0, delta * 2.2))
	_bob.rotation.z = 0.05 * sin(ms * 0.9)
	var who := _nearest()
	if who != null:
		# It can't help looking.
		var d := who.global_position - global_position
		rotation.y = lerp_angle(rotation.y, atan2(-d.x, -d.z), minf(1.0, delta * 1.2))
	if t <= 0.0 or not here or (who != null and Geo.flat_dist(who.global_position, global_position) < 2.6):
		FX.ripple(get_parent(), global_position, 1.1)
		if not here or randf() < 0.3:
			Audio.ambient_sfx("fish_jump", global_position, -9.0, 0.2)
		_dive(randf_range(5.0, 14.0))
