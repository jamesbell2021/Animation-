class_name Lamp
extends Node3D
## The single fail axis of the game. If this goes DARK, the run ends.

enum State { OFF, BURNING, GUTTERING, DARK }
enum Mode { WIDE, FOCUSED }

signal state_changed(s: int)
signal smothered_changed(on: bool)

const GUTTER_WINDOW := Balance.LAMP_GUTTER_WINDOW
const FUEL_MAX := Balance.LAMP_FUEL_MAX
const WIDE_ANGLE := 35.0
const FOCUS_ANGLE := 10.0
const WIDE_RANGE := 26.0
const FOCUS_RANGE := 29.0
const BURN_WIDE := Balance.LAMP_BURN_WIDE
const BURN_FOCUSED := Balance.LAMP_BURN_FOCUSED
const UNMANNED_MULT := 0.8
## Hard Light (Run.hard_light): how much faster the lamp burns.
const HARD_LIGHT := 1.25
const AUTO_SWEEP_DEG := 20.0
const AIM_SHARPNESS := 6.0
# Tipped down far enough that the focused beam lands on the beaches from the crag top.
const TILT_DEG := -38.0
const BOOST_TIME := 30.0
const BOOST_MULT := 1.3
## How strong it is on what it falls on, spread wide and drawn in. A lens throws its light
## whole: with the usual falling off it was weaker on the beach than the moon.
const WIDE_ENERGY := 1.2
const FOCUS_ENERGY := 3.4
## The pool it makes where it lands, drawn in: how bright, and how deep a slab it's thrown on
## (m either side of the ground, along the beam) at the least. The flatter the beam comes in,
## the longer the pool lies, and the deeper the slab.
const POOL := 1.5
const POOL_DEEP := Vector2(3.4, 2.2)
const GUTTER_ENERGY := 0.35
const LOW_HP_FLICKER := 0.3
const CONE_INTENSITY := 0.09
const FOG_ENERGY := 0.45
const FOCUS_FOG := 0.16
const GLOW_RANGE := 5.0
# A Smotherer wrapped over the lantern: the light barely gets out.
const SMOTHER_ENERGY := 0.12
const SMOTHER_RANGE := 0.3
# Dirty fuel: a brighter, hotter flame for a while (the sea doesn't like the smell).
const BOOST_DPS := 1.5

## Focused-beam damage multiplier from the lighthouse upgrades (Upgrades.apply sets it).
static var focus_mult := 1.0
## What creatures multiply their beam burn by: the upgrade, and dirty fuel's boost.
static var dps_mult := 1.0

var lighthouse: Structure
var state: int = State.OFF
var mode: int = Mode.WIDE
var fuel: float = FUEL_MAX
var operator: Node3D = null
var yaw: float = 0.0
# On the title screen the lamp sweeps for show: no fuel burn, no effect on creatures.
var showcase := false
## How far down the beam points. The harbour light stands lower than the rock's, so it
## points flatter to reach the slips.
var tilt_deg := TILT_DEG

var _pivot: Node3D
var _light: SpotLight3D
var _cone: MeshInstance3D
var _cone_mat: ShaderMaterial
var _glow: OmniLight3D
var _pool: Decal
var _pool_on := 0.0
var _pool_far := 0.0
var _pool_t := 0.0
var _pool_want := 0.0
static var _rings: ImageTexture
var _gutter_t := 0.0
var _boost_t := 0.0
var _flicker_t := 0.0
var _smothered := 0

func _ready() -> void:
	fuel = Run.lamp_fuel
	_pivot = Node3D.new()
	add_child(_pivot)
	_light = SpotLight3D.new()
	_light.rotation.x = deg_to_rad(tilt_deg)
	_light.light_color = Color(1.0, 0.8, 0.5)
	_light.shadow_enabled = true
	_light.spot_attenuation = 0.0
	_pivot.add_child(_light)
	# Where it lands, drawn in: the lens's rings, thrown on whatever's there, water and all.
	_pool = Decal.new()
	_pool.texture_emission = rings()
	_pool.modulate = Color(1.0, 0.84, 0.56)
	_pool.emission_energy = 0.0
	_pool.upper_fade = 0.2
	_pool.lower_fade = 0.2
	_pool.cull_mask = 0xFFFFF & ~Enemy.LAYER
	_pool.visible = false
	_light.add_child(_pool)
	_glow = OmniLight3D.new()
	_glow.light_color = Color(1.0, 0.72, 0.4)
	_glow.omni_range = GLOW_RANGE
	_glow.light_volumetric_fog_energy = 2.0
	add_child(_glow)
	_cone = Look.beam(CONE_INTENSITY)
	_cone_mat = _cone.material_override
	# Its apex (+Y) is turned onto +Z, and it's pushed down -Z so the apex sits at the light.
	_cone.rotation.x = deg_to_rad(90.0)
	_light.add_child(_cone)
	_apply_mode()
	_update_visibility()
	Cycle.phase_changed.connect(_on_phase_changed)
	if lighthouse:
		lighthouse.destroyed.connect(_on_lighthouse_destroyed)

## Point the beam flatter or steeper (degrees below level, negative).
func set_tilt(deg: float) -> void:
	tilt_deg = deg
	if _light != null:
		_light.rotation.x = deg_to_rad(deg)

func current_angle() -> float:
	return WIDE_ANGLE if mode == Mode.WIDE else FOCUS_ANGLE

func current_range() -> float:
	var r: float = (WIDE_RANGE if mode == Mode.WIDE else FOCUS_RANGE) + Upgrades.pick("lighthouse", Upgrades.RANGE_BONUS)
	return r * SMOTHER_RANGE if is_smothered() else r

## Something is wrapped over the lantern (counted, in case more than one is up there).
func smother(on: bool) -> void:
	var was := is_smothered()
	_smothered = maxi(0, _smothered + (1 if on else -1))
	if was != is_smothered():
		_apply_mode()
		smothered_changed.emit(is_smothered())

func is_smothered() -> bool:
	return _smothered > 0

func is_lit() -> bool:
	return state == State.BURNING or state == State.GUTTERING

func burn_rate() -> float:
	var rate := BURN_WIDE if mode == Mode.WIDE else BURN_FOCUSED
	if operator == null:
		rate *= UNMANNED_MULT
	# Hard Light (an unlock, Run.hard_light): the rock's lamp burns a quarter faster.
	if Run.hard_light and Run.chapter == 1:
		rate *= HARD_LIGHT
	if Run.has_prize("kept"):
		rate *= Finds.THRIFT
	return rate * Upgrades.pick("lighthouse", Upgrades.BURN_MULT)

func _apply_mode() -> void:
	var a := current_angle()
	var r := current_range()
	_light.spot_angle = a
	# (Further than it does anything, so that it's still whole where it lands; spread wide, it
	# goes about as far as it's any use.)
	_light.spot_range = r * (1.25 if mode == Mode.WIDE else 1.6)
	_light.spot_angle_attenuation = 1.0 if mode == Mode.WIDE else 0.5
	_light.light_volumetric_fog_energy = FOG_ENERGY if mode == Mode.WIDE else FOCUS_FOG
	Look.beam_shape(_cone, 0.05, r * tan(deg_to_rad(a)), r)
	_cone.position = Vector3(0.0, 0.0, -r * 0.5)

func toggle_mode() -> void:
	mode = Mode.FOCUSED if mode == Mode.WIDE else Mode.WIDE
	_apply_mode()

func set_operator(p: Node3D) -> void:
	operator = p
	if p == null:
		mode = Mode.WIDE
		_apply_mode()

func _on_phase_changed(p: int) -> void:
	if state == State.DARK:
		return
	if p == Cycle.Phase.DUSK:
		if lighthouse and lighthouse.is_destroyed():
			_set_state(State.GUTTERING)
		elif fuel <= 0.0:
			_set_state(State.GUTTERING)
		else:
			_set_state(State.BURNING)
	elif p == Cycle.Phase.DAWN:
		_set_state(State.OFF)

func _on_lighthouse_destroyed() -> void:
	if state == State.BURNING:
		_set_state(State.GUTTERING)

## LAN, on a client: where the host has the lamp pointing.
var _net_yaw := 0.0

func net_apply(a: Array) -> void:
	_net_yaw = float(a[0])
	if int(a[1]) != state:
		# As _set_state, but the host decides when the lamp has gone dark for good.
		state = int(a[1])
		_update_visibility()
		state_changed.emit(state)
		Events.lamp_state_changed.emit(state)
	if int(a[2]) != mode:
		mode = int(a[2])
		_apply_mode()
	fuel = float(a[3])
	if int(a[4]) != _smothered:
		var was := is_smothered()
		_smothered = int(a[4])
		if was != is_smothered():
			_apply_mode()
			smothered_changed.emit(is_smothered())

func _physics_process(delta: float) -> void:
	if not is_lit():
		return
	if Net.is_client() and Net.playing():
		# A client's lamp turns as the host's does; its beam still lights what it falls on.
		yaw = lerp_angle(yaw, _net_yaw, 1.0 - exp(-delta * Net.FOLLOW))
		_pivot.rotation.y = yaw
		_sweep(delta)
		_flicker(delta)
		return
	if showcase:
		_aim(delta)
		_flicker(delta)
		return
	if not Run.active:
		return
	if operator != null and not is_instance_valid(operator):
		set_operator(null)
	_aim(delta)
	_burn(delta)
	if not is_lit():
		return
	_sweep(delta)
	_flicker(delta)

func _aim(delta: float) -> void:
	if operator != null and operator.has_method("aim_yaw"):
		var want: float = operator.aim_yaw()
		# A mouse gives a point on the ground: aim from the lamp itself, not from the keeper beside it.
		if operator.has_method("lamp_target"):
			var t: Vector3 = operator.lamp_target()
			if t != Vector3.INF:
				var d := t - global_position
				if Vector2(d.x, d.z).length() > 0.5:
					want = atan2(-d.x, -d.z)
		yaw = lerp_angle(yaw, want, 1.0 - exp(-delta * AIM_SHARPNESS))
	else:
		yaw = wrapf(yaw + deg_to_rad(AUTO_SWEEP_DEG) * delta, -PI, PI)
	_pivot.rotation.y = yaw

func _burn(delta: float) -> void:
	if _boost_t > 0.0:
		_boost_t = maxf(0.0, _boost_t - delta)
	Lamp.dps_mult = focus_mult * (BOOST_DPS if _boost_t > 0.0 else 1.0)
	if state == State.GUTTERING:
		_gutter_t += delta
		if _gutter_t >= GUTTER_WINDOW:
			_set_state(State.DARK)
		return
	fuel = maxf(0.0, fuel - burn_rate() * delta)
	if fuel <= 0.0:
		_set_state(State.GUTTERING)

func _sweep(delta: float) -> void:
	# True 3D cone test, so only what the player can see lit is affected.
	# The lamp is high and tilted, so it cannot reach the ground near its own base.
	var origin := _light.global_position
	var fwd := -_light.global_transform.basis.z
	var r := current_range()
	var half := deg_to_rad(current_angle())
	for e in get_tree().get_nodes_in_group("enemies"):
		if not (e is Node3D) or not e.has_method("in_light"):
			continue
		var probes: Array = []
		if e.has_method("light_probe_points"):
			probes = e.light_probe_points()
		else:
			probes = [e.global_position]
		for p in probes:
			var to: Vector3 = p - origin
			if to.length() <= r and fwd.angle_to(to) <= half:
				if "lit_this_frame" in e:
					e.lit_this_frame = true
				e.in_light(mode, delta)
				break

func _flicker(delta: float) -> void:
	_flicker_t += delta
	var base := 1.0 if state == State.BURNING else GUTTER_ENERGY
	var low_hp := lighthouse != null and lighthouse.health_ratio() < LOW_HP_FLICKER
	if state == State.GUTTERING or low_hp:
		var n := 0.8 + 0.2 * sin(_flicker_t * 37.0) * sin(_flicker_t * 13.0 + 1.3) + randf_range(-0.2, 0.2)
		# Reduced flashing (Settings): a steady, dimmer light in place of the flicker.
		base *= 0.7 if Settings.calm_lights else clampf(n, 0.2, 1.2)
	if _boost_t > 0.0:
		base *= BOOST_MULT
	if is_smothered():
		base *= SMOTHER_ENERGY
	_light.light_energy = base * (WIDE_ENERGY if mode == Mode.WIDE else FOCUS_ENERGY)
	_throw_pool(delta, base)
	_glow.light_energy = base * 1.6
	_cone_mat.set_shader_parameter("intensity", CONE_INTENSITY * base)
	if lighthouse and lighthouse.has_method("set_lantern"):
		lighthouse.set_lantern(base)

# The pool goes where the beam does, over whatever it comes to first.
func _throw_pool(delta: float, base: float) -> void:
	_pool_on = move_toward(_pool_on, 1.0 if mode == Mode.FOCUSED and is_lit() else 0.0, delta * 3.5)
	_pool.visible = _pool_on > 0.0
	if not _pool.visible:
		_pool_far = 0.0
		return
	_pool_t -= delta
	if _pool_t <= 0.0:
		_pool_t = 0.05
		_pool_want = _landing()
	if _pool_want <= 0.0:
		_pool.visible = false
		return
	_pool_far = _pool_want if _pool_far <= 0.0 else lerpf(_pool_far, _pool_want, 1.0 - exp(-delta * 14.0))
	# (Drawn in or spread again, it comes and goes at the one size.)
	var across := 2.0 * _pool_far * tan(deg_to_rad(FOCUS_ANGLE)) * 1.05
	var down := clampf(_light.global_basis.z.y, 0.12, 0.99)
	var lies := minf(0.55 * across * sqrt(1.0 - down * down) / down, 0.7 * _pool_far)
	var near := maxf(POOL_DEEP.x, lies)
	var past := maxf(POOL_DEEP.y, lies)
	_pool.size = Vector3(across, near + past, across)
	# Its -Y runs down the beam, and it turns a little all the while.
	_pool.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5) * Basis(Vector3.UP, _flicker_t * 0.13), Vector3(0.0, 0.0, -_pool_far + 0.5 * (near - past)))
	_pool.emission_energy = POOL * base * _pool_on * (1.0 + 0.05 * sin(_flicker_t * 31.0))

# How far along the beam the ground is, or the sea (0: further than it goes).
func _landing() -> float:
	var from := _light.global_position
	var way := -_light.global_basis.z
	var far := current_range() + 5.0
	var d := 4.0
	while d < far:
		var p := from + way * d
		var over := p.y - maxf(Terrain.height_at(p.x, p.z), Terrain.SEA_LEVEL)
		if over <= 0.0:
			return d
		# (Never past it: it can't be nearer than straight down.)
		d += maxf(over, 0.25)
	return 0.0

## The rings of a lens, as it throws them: a hot middle, the rings lying faintly round it,
## and a soft lip, so that its edge can be seen and steered (light_pool.gdshader's, still).
static func rings() -> ImageTexture:
	if _rings == null:
		var n := 128
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		var rough := FastNoiseLite.new()
		rough.seed = 11
		rough.frequency = 0.021
		for y in n:
			for x in n:
				var p := (Vector2(x, y) + Vector2(0.5, 0.5)) / float(n) * 2.0 - Vector2.ONE
				var r := p.length() + 0.03 * rough.get_noise_2d(x, y)
				var quick := 0.5 + 0.5 * rough.get_noise_2d(x * 3.1 + 90.0, y * 3.1)
				var ring := pow(0.5 + 0.5 * cos(r * 36.0), 3.0) * smoothstep(0.12, 0.45, r)
				var lip := smoothstep(0.70, 0.86, r) * (1.0 - smoothstep(0.86, 0.97, r))
				var k := (1.0 - smoothstep(0.78, 0.93, r)) * (0.10 + 0.52 * exp(-r * r * 3.4) + 0.14 * ring * (0.5 + quick)) + lip * 0.26 * (0.6 + 0.8 * quick)
				img.set_pixel(x, y, Color(k, k, k, 1.0).linear_to_srgb())
		_rings = ImageTexture.create_from_image(img)
	return _rings

func refuel_clean(units: float) -> void:
	fuel = minf(FUEL_MAX, fuel + units)
	_recover()

func refuel_dirty(units: float) -> void:
	fuel = minf(FUEL_MAX, fuel + units)
	_boost_t = BOOST_TIME
	Anger.add(1)
	_recover()

func is_boosted() -> bool:
	return _boost_t > 0.0

func boost_left() -> float:
	return _boost_t

func _recover() -> void:
	if state == State.GUTTERING and fuel > 0.0 and lighthouse != null and lighthouse.hp > 0:
		_set_state(State.BURNING)

func _set_state(s: int) -> void:
	if s == state:
		return
	state = s
	_gutter_t = 0.0
	_update_visibility()
	state_changed.emit(s)
	Events.lamp_state_changed.emit(s)
	if s == State.BURNING and is_inside_tree():
		FX.sparks(self, global_position)
	if s == State.DARK:
		Run.end_run("The harbour light went dark." if Run.chapter == 2 else "The lamp went dark.")

func _update_visibility() -> void:
	_light.visible = is_lit()
	_cone.visible = is_lit()
	_glow.visible = is_lit()
	if lighthouse and lighthouse.has_method("set_lantern"):
		lighthouse.set_lantern(1.0 if is_lit() else 0.0)

func gutter_left() -> float:
	if state != State.GUTTERING:
		return GUTTER_WINDOW
	return maxf(0.0, GUTTER_WINDOW - _gutter_t)
