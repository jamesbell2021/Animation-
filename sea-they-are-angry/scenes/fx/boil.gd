class_name Boil
extends Node3D
## Mackerel driving small fry up to the top: a patch of sea that froths and jumps for a
## while, with fish coming clear out of it, and then is only the sea again. (Fishing casts
## into them; Wildlife has them come up off the pier and the rock with the birds after them.)

const RADIUS := 3.3
const FISH := 7

## How long it has left, in seconds.
var left := 0.0

var _sheet: MeshInstance3D
var _mat: ShaderMaterial
var _spray: GPUParticles3D
var _fish: Array[MeshInstance3D] = []
var _v: Array[Vector3] = []
var _on := 0.0
var _next := 0.0
var _say := 0.0
var _t := 0.0

func _ready() -> void:
	var q := PlaneMesh.new()
	q.size = Vector2.ONE * RADIUS * 2.8
	q.subdivide_width = 14
	q.subdivide_depth = 14
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/boil.gdshader")
	_mat.render_priority = 2
	_mat.set_shader_parameter("radius", RADIUS)
	_mat.set_shader_parameter("sea_y", Terrain.SEA_LEVEL)
	_sheet = MeshInstance3D.new()
	_sheet.mesh = q
	_sheet.material_override = _mat
	_sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sheet.custom_aabb = AABB(Vector3(-5.0, -1.5, -5.0), Vector3(10.0, 3.0, 10.0))
	add_child(_sheet)
	# Drops thrown up all over it.
	_spray = GPUParticles3D.new()
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_height = 0.05
	pm.emission_ring_radius = RADIUS * 0.8
	pm.emission_ring_inner_radius = 0.0
	pm.direction = Vector3.UP
	pm.spread = 20.0
	pm.initial_velocity_min = 1.1
	pm.initial_velocity_max = 3.3
	pm.gravity = Vector3(0.0, -9.8, 0.0)
	pm.particle_flag_align_y = true
	pm.scale_min = 0.7
	pm.scale_max = 1.9
	pm.color = Color(0.86, 0.92, 0.95, 0.9)
	_spray.process_material = pm
	_spray.amount = 340
	_spray.lifetime = 0.55
	_spray.randomness = 0.6
	var drop := SphereMesh.new()
	drop.radius = 0.014
	drop.height = 0.11
	drop.radial_segments = 5
	drop.rings = 2
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.86, 0.92, 0.95)
	dm.roughness = 0.35
	dm.vertex_color_use_as_albedo = true
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop.material = dm
	_spray.draw_pass_1 = drop
	_spray.emitting = false
	_spray.visibility_aabb = AABB(Vector3(-4.0, -1.0, -4.0), Vector3(8.0, 3.0, 8.0))
	add_child(_spray)
	for i in FISH:
		var f := MeshInstance3D.new()
		f.mesh = Gull.parts_of("mackerel")["fish"]
		var m := Shoal.skin("mackerel")
		m.set_shader_parameter("alone", true)
		m.set_shader_parameter("under", 0.0)
		f.material_override = m
		f.visible = false
		add_child(f)
		_fish.append(f)
		_v.append(Vector3.ZERO)
	visible = false

## They come up here, for so long.
func up(at: Vector3, seconds: float) -> void:
	global_position = Vector3(at.x, Terrain.SEA_LEVEL, at.z)
	_mat.set_shader_parameter("calm", SeaWaves.calm_at(at.x, at.z))
	left = seconds
	visible = true
	_next = 0.1

func down() -> void:
	left = 0.0

func going() -> bool:
	return left > 0.0

func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	left = maxf(0.0, left - delta)
	_on = move_toward(_on, 1.0 if left > 0.0 else 0.0, delta * (1.6 if left > 0.0 else 0.8))
	_mat.set_shader_parameter("on", _on)
	var y := SeaWaves.y(global_position)
	_spray.emitting = left > 0.0
	_spray.position.y = y - global_position.y + 0.02
	if left > 0.0:
		_next -= delta
		if _next <= 0.0:
			_next = randf_range(0.07, 0.24)
			_jump()
		_say -= delta
		if _say <= 0.0:
			_say = randf_range(0.10, 0.32)
			Audio.ambient_sfx("fish_jump", global_position, randf_range(-14.0, -7.0), 0.35)
	var busy := false
	for i in FISH:
		busy = _fly(i, delta) or busy
	if _on <= 0.0 and left <= 0.0 and not busy:
		visible = false

func _jump() -> void:
	for i in FISH:
		if _fish[i].visible:
			continue
		var w := randf() * TAU
		var r := RADIUS * 0.7 * sqrt(randf())
		var f := _fish[i]
		f.visible = true
		f.scale = Vector3.ONE * randf_range(0.34, 0.50)
		f.global_position = Vector3(global_position.x + cos(w) * r, SeaWaves.y(global_position) - 0.1, global_position.z + sin(w) * r)
		var go := randf() * TAU
		_v[i] = Vector3(cos(go) * 1.4, randf_range(2.4, 3.9), sin(go) * 1.4)
		return

func _fly(i: int, delta: float) -> bool:
	var f := _fish[i]
	if not f.visible:
		return false
	_v[i].y -= 9.8 * delta
	f.global_position += _v[i] * delta
	var way := _v[i].normalized()
	f.global_basis = Basis.looking_at(way, Vector3.RIGHT if absf(way.y) > 0.95 else Vector3.UP).scaled(Vector3.ONE * f.scale.x)
	(f.material_override as ShaderMaterial).set_shader_parameter("lone", Vector4(_t * 22.0 + float(i), 1.0, 0.35, 1.0))
	if _v[i].y < 0.0 and f.global_position.y < SeaWaves.y(f.global_position) - 0.05:
		f.visible = false
		FX.ambient_plunge(get_parent(), f.global_position, 0.22)
	return true
