class_name Churn
extends Node3D
## The sea coming to the boil where something's on its way up out of it: domes of water
## heaving and bursting, froth, spray, a breath of mist off it, and a sick light underneath.
## It starts before they break the surface and is worst as they do; then it dies down and the
## froth thins out and is gone, and so is it.
##
## A strip of it, so long and so wide: off a quay wall, along a beach, round a landing.
## (FX.churn makes one; the horde's and the story's creatures come up through it.) It rides
## the sea it's in: the story's own (SeaWaves), or that of whatever it's somewhere under that
## has a `sea_height(x, z)`: the Escape, where it goes astern with the water.

## How quickly it comes to the boil, and goes off it (seconds).
const COMING := 1.1
const GOING := 1.5
const LIES := 4.0
## How many drops there are in the air for each square metre of it, and no more than so many.
const DROPS := 34.0
const MOST_DROPS := 640
## Longer than this (half of it, m), it takes a finer sheet.
const LONG := 5.0

## At the foot of a wall, in the lamps' light: whoever's up on it sees nothing of the water
## itself, so it spouts up over the edge. If not, it's off a beach in the fog, and its froth
## catches the glow of that.
var wall := false

## Half its length (along its own x) and half its width (z).
var half := Vector2(2.0, 1.5)
## How long it has left, in seconds.
var left := 3.0

var _on := 0.0
var _froth := 0.0
var _sea: Node
var _mat: ShaderMaterial
var _spray: GPUParticles3D
var _gouts: GPUParticles3D
var _spouts: GPUParticles3D
var _mist: GPUParticles3D
var _sound: AudioStreamPlayer3D

static var _plane: PlaneMesh
static var _small: PlaneMesh

func _ready() -> void:
	add_to_group("churn")
	add_to_group("fog_lights")
	if _plane == null:
		_plane = PlaneMesh.new()
		_plane.size = Vector2.ONE
		_plane.subdivide_width = 111
		_plane.subdivide_depth = 17
		_small = PlaneMesh.new()
		_small.size = Vector2.ONE
		_small.subdivide_width = 31
		_small.subdivide_depth = 23
	_sea = get_parent()
	while _sea != null and not _sea.has_method("sea_height"):
		_sea = _sea.get_parent()
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/churn.gdshader")
	_mat.render_priority = 2
	_mat.set_shader_parameter("half_size", half)
	_mat.set_shader_parameter("sea_y", Terrain.SEA_LEVEL)
	SeaWaves.lend_shores(_mat)
	_mat.set_shader_parameter("odd", randf() * 40.0)
	_mat.set_shader_parameter("in_fog", 0.0 if wall else 0.34)
	_mat.set_shader_parameter("foam_tex", Look.mipped("res://art/textures/sea_foam.png"))
	var sheet := MeshInstance3D.new()
	sheet.mesh = _plane if half.x >= LONG else _small
	sheet.material_override = _mat
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# (Its rags hang out over its edges: churn.gdshader.)
	var rags := half.y * 0.5 + 0.5
	sheet.custom_aabb = AABB(Vector3(-half.x - rags, -1.5, -half.y - rags), Vector3((half.x + rags) * 2.0, 3.0, (half.y + rags) * 2.0))
	add_child(sheet)
	var box := Vector3(half.x * 0.82, 0.02, half.y * 0.72)
	var area := 4.0 * half.x * half.y
	# Drops thrown up all over it.
	_spray = _emitter(FX.flying("water", 0.006, 0.13, 0.0008), Color(0.80, 0.88, 0.90, 0.75), clampi(int(area * DROPS), 60, MOST_DROPS), 1.1 if wall else 0.7, 16.0 if wall else 26.0, 1.2, 6.4 if wall else 3.9, 9.8, 0.7, 1.7, box)
	(_spray.process_material as ParticleProcessMaterial).particle_flag_align_y = true
	# Gouts of it, torn up whole.
	_gouts = _emitter(FX.white_sheet(), Color(0.72, 0.79, 0.80, 0.70), clampi(int(area * 1.3), 6, 26), 0.8, 14.0, 1.2, 2.9, 7.5, 0.40, 0.95, box)
	var gm := _gouts.process_material as ParticleProcessMaterial
	gm.scale_curve = FX.sheet_grow()
	gm.angle_min = -16.0
	gm.angle_max = 16.0
	if wall:
		_spouts = _emitter(FX.white_sheet(), Color(0.74, 0.81, 0.82, 0.66), clampi(int(half.x * 3.0), 9, 44), 1.2, 6.0, 4.4, 6.8, 9.8, 0.55, 1.3, Vector3(half.x * 0.9, 0.02, half.y * 0.5))
		var sm := _spouts.process_material as ParticleProcessMaterial
		sm.scale_curve = FX.sheet_grow()
		sm.angle_min = -9.0
		sm.angle_max = 9.0
	# And the breath of it.
	_mist = _emitter(FX.soft_puff(), Color(0.50, 0.62, 0.60, 0.17), clampi(int(area * 0.7), 5, 16), 2.1, 40.0, 0.25, 0.8, -0.12, 0.9, 1.9, box)
	(_mist.process_material as ParticleProcessMaterial).scale_curve = FX._grow()
	if DisplayServer.get_name() != "headless":
		_sound = AudioStreamPlayer3D.new()
		_sound.stream = Audio.stream("sea_boil")
		_sound.bus = "SFX"
		_sound.unit_size = 9.0
		_sound.max_distance = 80.0
		_sound.volume_db = -40.0
		add_child(_sound)
		if _sound.stream != null:
			_sound.play(randf() * _sound.stream.get_length())
	_show(0.0)

## The fog lying on the sea is torn open over it (FogBank): x, z and how far across; and how
## far open it is.
func fog_hole() -> Vector3:
	return Vector3(global_position.x, global_position.z, 0.0 if wall else half.x * 1.5)

func fog_open() -> float:
	return smoothstep(0.0, 0.8, maxf(_on, _froth))

func _emitter(mesh: Mesh, color: Color, amount: int, lifetime: float, spread: float, slow: float, fast: float, gravity: float, small: float, large: float, box: Vector3) -> GPUParticles3D:
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.UP
	pm.spread = spread
	pm.initial_velocity_min = slow
	pm.initial_velocity_max = fast
	pm.gravity = Vector3(0.0, -gravity, 0.0)
	pm.scale_min = small
	pm.scale_max = large
	pm.color_ramp = FX._fade(color)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = box
	var p := GPUParticles3D.new()
	p.process_material = pm
	p.draw_pass_1 = mesh
	p.amount = amount
	p.lifetime = lifetime
	p.randomness = 0.7
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-half.x - 2.0, -1.0, -half.y - 2.0), Vector3(half.x * 2.0 + 4.0, 5.0, half.y * 2.0 + 4.0))
	p.emitting = false
	add_child(p)
	return p

func _process(delta: float) -> void:
	left = maxf(0.0, left - delta)
	_on = move_toward(_on, 1.0 if left > 0.0 else 0.0, delta / (COMING if left > 0.0 else GOING))
	_froth = move_toward(_froth, _on, delta / (0.8 if _on > _froth else LIES))
	if left <= 0.0 and _on <= 0.0 and _froth <= 0.0:
		queue_free()
		return
	_show(delta)

func _show(_delta: float) -> void:
	_mat.set_shader_parameter("on", smoothstep(0.0, 1.0, _on))
	_mat.set_shader_parameter("froth", _froth)
	var y := 0.0
	if _sea != null:
		var c := global_position
		var h: float = _sea.call("sea_height", c.x, c.z)
		var hx: float = _sea.call("sea_height", c.x + 1.0, c.z)
		var hz: float = _sea.call("sea_height", c.x, c.z + 1.0)
		_mat.set_shader_parameter("lies", Vector4(h, hx - h, hz - h, 1.0))
		y = Terrain.SEA_LEVEL + h - c.y
	else:
		y = SeaWaves.y(global_position) - global_position.y
	for p: GPUParticles3D in ([_spray, _gouts, _mist, _spouts] if wall else [_spray, _gouts, _mist]):
		p.emitting = _on > 0.12 and left > 0.0
		p.amount_ratio = clampf(_on, 0.05, 1.0)
		p.position.y = y + 0.05
	if _sound != null:
		_sound.volume_db = linear_to_db(maxf(0.004, 0.9 * _on))
