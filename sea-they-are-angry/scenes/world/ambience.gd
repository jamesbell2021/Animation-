class_name Ambience
extends Node
## What a place sounds like when nothing is happening: water slapping the wall, a halyard
## tinking on a mast, a boat easing on her ropes, curlews and oystercatchers along the
## shore, seals singing from the rocks. Over it, the hush: when the fog comes in and
## everything alive goes (Wildlife), the wind and the sea drop away for a few seconds and
## there is nothing at all. Then, now and then, something a long way out.
##
## It has its moths and midges too: round every lit lamp at night. Each machine makes its
## own (like the weather).

const LAP_DB := -13.0
const HUSH_S := 7.0
const HUSH_DB := -16.0

var wildlife: Wildlife
## Boats and masts that creak and tink (Node3Ds), and lamps for moths: [place, node with
## an `on`, or null for one always lit].
var boats: Array = []
var lamps: Array = []
## Where the water is heard from: the shore nearest whoever is listening.
var lap_db := LAP_DB
## The fast game never lets up: only the odd far sound in it, under the guns.
var sparse := false

var _was_here := false
var _hush := 0.0
var _bird_t := 4.0
var _seal_t := 9.0
var _boat_t := 3.0
var _far_t := 18.0
var _moths: Array = []
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	name = "Ambience"
	_rng.randomize()
	Audio.loop("lap", true, -40.0, 0.1)
	_was_here = wildlife != null and wildlife.here
	for l: Array in lamps:
		_moths.append([_swarm_of_moths(l[0]), l[1]])

func _exit_tree() -> void:
	Audio.loop("lap", false)
	_duck(0.0)

func _process(delta: float) -> void:
	var here := wildlife != null and wildlife.here
	if _was_here and not here:
		_hush = HUSH_S
		_far_t = HUSH_S + 1.5
	_was_here = here
	_hush = maxf(0.0, _hush - delta)
	# Down quickly, back slowly.
	var k := smoothstep(0.0, 3.0, _hush) * (1.0 - smoothstep(HUSH_S - 1.2, HUSH_S, _hush)) if _hush > 0.0 else 0.0
	_duck(HUSH_DB * k)
	Audio.loop_volume("lap", lap_db + HUSH_DB * 0.4 * k + 5.0 * Weather.storm_now)
	for m: Array in _moths:
		var p := m[0] as GPUParticles3D
		var lit: bool = m[1] == null or not is_instance_valid(m[1]) or bool(m[1].get("on"))
		p.emitting = lit and Weather.storm_now < 0.4 and (Cycle.phase == Cycle.Phase.NIGHT or Cycle.phase == Cycle.Phase.DUSK or sparse)
	if _hush > 0.0:
		return
	if here:
		_birds(delta)
	else:
		_far(delta)
	_boat_t -= delta
	if _boat_t <= 0.0 and not boats.is_empty():
		_boat_t = _rng.randf_range(3.0, 9.0) * (0.6 if Weather.storm_now > 0.4 else 1.0)
		var b: Variant = boats[_rng.randi() % boats.size()]
		if is_instance_valid(b):
			var at: Vector3 = (b as Node3D).global_position
			if _rng.randf() < 0.5:
				Audio.ambient_sfx("rope_creak", at + Vector3.UP, -11.0, 0.22)
			else:
				Audio.ambient_sfx("halyard", at + Vector3(0.0, 4.0, 0.0), -17.0, 0.12)

# Somewhere along the shore, out of sight.
func _somewhere(from: float, to: float) -> Vector3:
	var a := _rng.randf() * TAU
	return _ear() + Vector3(sin(a), 0.1, cos(a)) * _rng.randf_range(from, to)

func _ear() -> Vector3:
	var cam := get_viewport().get_camera_3d()
	return cam.global_position if cam != null else Vector3.ZERO

func _birds(delta: float) -> void:
	_bird_t -= delta
	if _bird_t <= 0.0:
		_bird_t = _rng.randf_range(9.0, 24.0)
		if Cycle.phase == Cycle.Phase.DAWN or _rng.randf() < 0.45:
			Audio.ambient_sfx("curlew", _somewhere(24.0, 44.0), -6.0, 0.05)
		else:
			Audio.ambient_sfx("oystercatcher", _somewhere(16.0, 32.0), -11.0, 0.06)

# In the fog, with everything gone.
func _far(delta: float) -> void:
	_far_t -= delta
	if _far_t > 0.0:
		return
	_far_t = _rng.randf_range(24.0, 60.0) * (1.6 if sparse else 1.0)
	Audio.ambient_sfx("far_moan", _somewhere(30.0, 55.0), -5.0 if not sparse else -9.0, 0.18)

func _duck(db: float) -> void:
	Audio.ambient_duck = db

# Moths in a lamp's light: a dozen pale specks going round it.
func _swarm_of_moths(at: Vector3) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 9
	p.lifetime = 5.0
	p.preprocess = 5.0
	p.randomness = 1.0
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.45
	pm.gravity = Vector3.ZERO
	pm.initial_velocity_min = 0.2
	pm.initial_velocity_max = 0.7
	pm.spread = 180.0
	pm.radial_accel_min = -3.4
	pm.radial_accel_max = -1.6
	pm.tangential_accel_min = -2.4
	pm.tangential_accel_max = 2.4
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.6
	pm.turbulence_noise_scale = 1.4
	pm.turbulence_influence_min = 0.1
	pm.turbulence_influence_max = 0.3
	pm.scale_min = 0.6
	pm.scale_max = 1.3
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.12, 0.85, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var gt := GradientTexture1D.new()
	gt.gradient = fade
	pm.color_ramp = gt
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.035, 0.028)
	var m := StandardMaterial3D.new()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(0.95, 0.88, 0.72)
	m.emission_enabled = true
	m.emission = Color(0.9, 0.75, 0.5)
	m.emission_energy_multiplier = 0.5
	q.material = m
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-2, -2, -2), Vector3(4, 4, 4))
	add_child(p)
	p.global_position = at
	return p
