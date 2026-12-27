class_name Shoal
extends MultiMeshInstance3D
## A shoal of fish under the surface: one draw for all of them. They circle as they go,
## each a little out of step with the next, turning over with a flash of silver; they
## shy from whoever comes to the edge, and when they are sent away they go down out of
## sight. Seen through the water by shaders/swimmer.gdshader.

const SEA := Terrain.SEA_LEVEL

var kind := "mackerel"
var count := 40
## How long each fish is (m), how fast they go, how wide the shoal is.
var length := 0.42
var pace := 1.0
var width := 1.9
## The open water it wanders between.
var waters: Array = []
var here := true
## 0 gone, 1 here.
var shown := 0.0
var centre := Vector2.ZERO

var _goal := Vector2.ZERO
var _stay := 0.0
var _pos := PackedVector2Array()
var _yaw := PackedFloat32Array()
var _phase := PackedFloat32Array()
var _speed := PackedFloat32Array()
var _deep := PackedFloat32Array()
var _size := PackedFloat32Array()
var _slot := PackedVector2Array()
var _glint := PackedFloat32Array()
var _scare := Vector2.ZERO
var _scare_t := 0.0
var _t := randf() * 100.0

static func skin(model: String) -> ShaderMaterial:
	var mesh: Mesh = Gull.parts_of(model)["fish"]
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/swimmer.gdshader")
	m.set_shader_parameter("albedo_tex", (mesh.surface_get_material(0) as BaseMaterial3D).albedo_texture)
	m.set_shader_parameter("sea_y", SEA)
	return m

func _ready() -> void:
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = Gull.parts_of(kind)["fish"]
	multimesh.instance_count = count
	material_override = skin(kind)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-90, -6, -90), Vector3(180, 12, 180))
	if not waters.is_empty():
		var roomy := waters.filter(func(w: Vector2) -> bool: return SeaWaves.shore_dist(w) > width * 1.25)
		centre = roomy.pick_random() if not roomy.is_empty() else waters.pick_random()
	_next_goal()
	for i in count:
		var a := randf() * TAU
		var r := sqrt(randf()) * width
		_slot.append(Vector2(cos(a), sin(a)) * r)
		_pos.append(centre + _slot[i])
		_yaw.append(randf() * TAU)
		_phase.append(randf() * TAU)
		_speed.append(pace)
		_deep.append(randf_range(0.18, 0.95))
		_size.append(length * randf_range(0.75, 1.15))
		_glint.append(0.0)

func _next_goal() -> void:
	if waters.is_empty():
		return
	# One of the nearer waters, with room for them all the way there: so it goes along the
	# shore, round the headlands and not through them. If there's none, it stays where it is
	# for a while.
	var near: Array = waters.filter(func(w: Vector2) -> bool: return w.distance_to(centre) < 9.0 and w.distance_to(centre) > 0.5 and _wet(w))
	_goal = near[randi() % near.size()] if not near.is_empty() else centre
	_stay = 5.0 if near.is_empty() else 0.0

# Does the way there keep off the shore by as much as the shoal is wide, and a bit over (they
# swing wide on a turn)? Or, from somewhere tighter, by as much as here.
func _wet(to: Vector2) -> bool:
	var room := minf(width * 1.25, SeaWaves.shore_dist(centre) - 0.05)
	for i in range(1, 11):
		if SeaWaves.shore_dist(centre.lerp(to, float(i) / 10.0)) < room:
			return false
	return true

## Something frightened them.
func startle(at: Vector3) -> void:
	_scare = Vector2(at.x, at.z)
	_scare_t = 1.3

func _process(delta: float) -> void:
	shown = move_toward(shown, 1.0 if here else 0.0, delta * 0.45)
	visible = shown > 0.01
	if not visible:
		return
	_t += delta
	_scare_t -= delta
	centre = centre.move_toward(_goal, delta * 0.55 * pace)
	if centre.distance_to(_goal) < 0.3:
		_stay -= delta
		if _stay <= 0.0:
			_next_goal()
	var turn := _t * 0.42 * pace
	var cs := cos(turn)
	var sn := sin(turn)
	for i in count:
		var s := _slot[i]
		var at := _pos[i]
		var want := centre + Vector2(s.x * cs - s.y * sn, s.x * sn + s.y * cs) - at
		# Along with the wheel of the shoal, and in toward its own place in it.
		var go := want + Vector2(-s.y, s.x).rotated(turn).normalized() * 0.9
		var fast := pace * clampf(0.55 + want.length() * 0.5, 0.5, 2.2)
		if _scare_t > 0.0:
			var off := at - _scare
			if off.length() < 5.0:
				go = off + Vector2(randf() - 0.5, randf() - 0.5) * 2.0
				fast = pace * 4.5
		var y := atan2(-go.x, -go.y)
		var by := angle_difference(_yaw[i], y)
		var step := clampf(by, -4.5 * delta, 4.5 * delta) * (2.0 if _scare_t > 0.0 else 1.0)
		_yaw[i] += step
		_speed[i] = lerpf(_speed[i], fast, 1.0 - exp(-delta * 4.0))
		at += Vector2(-sin(_yaw[i]), -cos(_yaw[i])) * _speed[i] * delta
		_pos[i] = at
		_phase[i] += delta * (5.0 + _speed[i] * 7.0)
		# A turn shows a flank.
		_glint[i] = lerpf(_glint[i], clampf(absf(by) * 0.8, 0.0, 1.0) if sin(_phase[i] * 0.13 + float(i)) > 0.4 else 0.0, minf(1.0, delta * 6.0))
		var y_at := SEA - _deep[i] - 0.08 * sin(_t * 0.7 + float(i)) - (1.0 - shown) * 2.2
		var z := _size[i]
		var b := Basis(Vector3.UP, _yaw[i]) * Basis(Vector3.BACK, clampf(-by * 0.5, -0.7, 0.7)).scaled(Vector3(z, z, z))
		multimesh.set_instance_transform(i, Transform3D(b, Vector3(at.x, y_at, at.y)))
		multimesh.set_instance_custom_data(i, Color(_phase[i], 0.35 + 0.25 * _speed[i], _glint[i], shown))
