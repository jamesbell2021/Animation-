class_name Churn
extends Node3D
## The sea coming to the boil where something's on its way up out of it: domes of water
## heaving and bursting, froth, spray, a breath of mist off it, and a sick light underneath.
## It starts before they break the surface and is worst as they do; then it dies down and the
## froth thins out and is gone, and so is it.
##
## A strip of it, so long and so wide: off a quay wall, along a beach, round a landing.
## (FX.churn makes one; the horde's and the story's creatures come up through it.)

## How quickly it comes to the boil, and goes off it (seconds).
const COMING := 1.1
const GOING := 1.5
const LIES := 4.0
## How many drops there are in the air for each square metre of it, and no more than so many.
const DROPS := 34.0
const MOST_DROPS := 640

## Half its length (along its own x) and half its width (z).
var half := Vector2(2.0, 1.5)
## How long it has left, in seconds.
var left := 3.0

var _on := 0.0
var _froth := 0.0
var _mat: ShaderMaterial
var _spray: GPUParticles3D
var _gouts: GPUParticles3D
var _mist: GPUParticles3D
var _sound: AudioStreamPlayer3D

static var _plane: PlaneMesh

func _ready() -> void:
	add_to_group("churn")
	if _plane == null:
		_plane = PlaneMesh.new()
		_plane.size = Vector2.ONE
		_plane.subdivide_width = 111
		_plane.subdivide_depth = 17
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/churn.gdshader")
	_mat.render_priority = 2
	_mat.set_shader_parameter("half_size", half)
	_mat.set_shader_parameter("sea_y", Terrain.SEA_LEVEL)
	_mat.set_shader_parameter("calm", SeaWaves.calm_at(global_position.x, global_position.z))
	_mat.set_shader_parameter("odd", randf() * 40.0)
	_mat.set_shader_parameter("foam_tex", Look.mipped("res://art/textures/sea_foam.png"))
	var sheet := MeshInstance3D.new()
	sheet.mesh = _plane
	sheet.material_override = _mat
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sheet.custom_aabb = AABB(Vector3(-half.x - 1.0, -1.5, -half.y - 1.0), Vector3(half.x * 2.0 + 2.0, 3.0, half.y * 2.0 + 2.0))
	add_child(sheet)
	var box := Vector3(half.x * 0.82, 0.02, half.y * 0.72)
	var area := 4.0 * half.x * half.y
	# Drops thrown up all over it.
	_spray = _emitter(FX.flying("water", 0.006, 0.13, 0.0008), Color(0.80, 0.88, 0.90, 0.75), clampi(int(area * DROPS), 60, MOST_DROPS), 0.7, 26.0, 1.2, 3.9, 9.8, 0.7, 1.7, box)
	(_spray.process_material as ParticleProcessMaterial).particle_flag_align_y = true
	# Gouts of it, torn up whole.
	_gouts = _emitter(FX.white_sheet(), Color(0.72, 0.79, 0.80, 0.70), clampi(int(area * 1.3), 6, 26), 0.8, 14.0, 1.2, 2.9, 7.5, 0.40, 0.95, box)
	var gm := _gouts.process_material as ParticleProcessMaterial
	gm.scale_curve = FX.sheet_grow()
	gm.angle_min = -16.0
	gm.angle_max = 16.0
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
	var y := SeaWaves.y(global_position) - global_position.y
	for p: GPUParticles3D in [_spray, _gouts, _mist]:
		p.emitting = _on > 0.12 and left > 0.0
		p.amount_ratio = clampf(_on, 0.05, 1.0)
		p.position.y = y + 0.05
	if _sound != null:
		_sound.volume_db = linear_to_db(maxf(0.004, 0.9 * _on))
