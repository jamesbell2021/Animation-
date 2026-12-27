class_name Bloated
extends Enemy
## The Bloated Dead: slow, swollen, walks at the light and bursts.

const BLOAT_TIME := 1.2
const BURST_RADIUS := 3.0
const BURST_STRUCT_DMG := 40
const BURST_PLAYER_DMG := 30
const LIGHT_SLOW := 0.6
const MAX_PULSE := 0.3
const BODY_COLOR := Color(0.40, 0.46, 0.39)
const GLOW_COLOR := Color(0.8, 1.0, 0.6)
## The middle of it, where what's in it glows as it swells, and how big that is.
const BELLY := Vector4(0.0, 0.84, 0.08, 0.42)
const HIT_COLOR := Color(0.95, 0.95, 0.9)
const LIT_COLOR := Color(0.9, 0.86, 0.62)
const BURN_COLOR := Color(1.0, 0.5, 0.2)
const BEAM_DPS := 10.0
const LIT_HOLD := 0.15
const LIT_FADE := 6.0
const COWER_SCALE := Vector3(1.12, 0.84, 1.12)

var _visual: Node3D
var _body_mat: StandardMaterial3D
var _hit_t := 0.0
var _lit_t := 0.0
var _lit_k := 0.0
var _burn_t := 0.0
var _burn_k := 0.0
var _burn_acc := 0.0
var _burst_done := false
var _steam_t := 0.0

func _init() -> void:
	max_hp = Balance.BLOATED_HP
	hp = Balance.BLOATED_HP
	speed = Balance.BLOATED_SPEED
	mass = 2.0
	turn_rate = 5.0
	# Heavy on its feet: three quick blows to floor it (it bursts on the third anyway).
	poise_hits = 3
	reach = 3.5

func _part_sphere(r: float, scale: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 8
	m.rings = 5
	mi.mesh = m
	mi.material_override = mat
	mi.scale = scale
	mi.position = pos
	_visual.add_child(mi)
	return mi

func _build() -> void:
	_visual = Node3D.new()
	add_child(_visual)
	if _load_rig("bloated", _visual):
		rig.mass = 4.0
		rig.thickness = 1.5
		var eye := Color(0.8, 1.0, 0.35)
		_rig_eye("eye.L", eye, 0.32)
		_rig_eye("eye.R", eye, 0.32)
		Geo.cyl_shape(self, 0.5, 1.7, Vector3(0.0, 0.9, 0.0))
		return
	_build_primitive()

func _build_primitive() -> void:
	# Low roughness gives the drowned skin a wet sheen in the lamp light.
	_body_mat = Look.flat_mat(BODY_COLOR, 0.32)
	var limb := Look.flat_mat(Color(0.33, 0.39, 0.32), 0.4)
	var weed := Look.flat_mat(Color(0.12, 0.20, 0.10), 0.9)
	# Swollen, hunched torso and a sagging belly.
	_part_sphere(0.6, Vector3(1.0, 1.25, 0.9), Vector3(0.0, 1.0, 0.0), _body_mat)
	_part_sphere(0.45, Vector3(1.0, 0.85, 1.0), Vector3(0.0, 0.72, -0.18), _body_mat)
	# Head slumped forward, with two drowned-lantern eyes that glint in the dark.
	_part_sphere(0.27, Vector3(1.0, 0.9, 1.05), Vector3(0.0, 1.72, -0.28), limb)
	var eye := Look.eye_mat(Color(0.8, 1.0, 0.35))
	_part_sphere(0.06, Vector3.ONE, Vector3(-0.1, 1.76, -0.53), eye)
	_part_sphere(0.06, Vector3.ONE, Vector3(0.1, 1.76, -0.53), eye)
	for side in [-1.0, 1.0]:
		Look.glint(_visual, Vector3(side * 0.1, 1.76, -0.6), Color(0.8, 1.0, 0.35))
	# Long arms hanging to the knees, stubby legs.
	for side in [-1.0, 1.0]:
		var arm := Geo.box(_visual, Vector3(0.16, 0.95, 0.16), Color.WHITE, Vector3(side * 0.62, 0.95, -0.12))
		arm.material_override = limb
		arm.rotation.z = side * deg_to_rad(10.0)
		arm.rotation.x = deg_to_rad(-12.0)
		var leg := Geo.cyl(_visual, 0.15, 0.5, Color.WHITE, Vector3(side * 0.24, 0.25, 0.0), 0.12)
		leg.material_override = limb
	# Strands of kelp and a few barnacles.
	for i in 5:
		var a := float(i) * 1.3
		var strand := Geo.box(_visual, Vector3(0.05, 0.55, 0.02), Color.WHITE, Vector3(sin(a) * 0.5, 0.9 + float(i % 2) * 0.35, cos(a) * 0.45))
		strand.material_override = weed
		strand.rotation.y = a
	for i in 6:
		var a := float(i) * 1.05 + 0.4
		_part_sphere(0.05, Vector3.ONE, Vector3(sin(a) * 0.55, 0.85 + float(i % 3) * 0.25, cos(a) * 0.48), Look.flat_mat(Color(0.75, 0.72, 0.64)))
	# Shape bottom sits 0.05 above the body origin so it never snags the island rim.
	Geo.cyl_shape(self, 0.5, 1.7, Vector3(0.0, 0.9, 0.0))

## Set by the spawner for a group that comes for the cottage, shed and garden instead of the light.
var raid := false

func pick_target() -> Node3D:
	var prey := Enemy.nearest_prey(global_position)
	if prey != null:
		return prey
	if _goal_standing():
		return raid_goal
	if camp_raid:
		return Enemy.nearest_camp(global_position)
	if raid:
		var home := Enemy.nearest_home(global_position)
		if home != null:
			return home
	return lighthouse

func in_light(mode: int, delta: float) -> void:
	# Wide beam slows the Bloated; the focused beam burns it instead.
	if mode != Lamp.Mode.FOCUSED:
		speed_mult = LIGHT_SLOW
		_lit_t = LIT_HOLD
	elif state != &"Emerge" and not is_bursting():
		_burn_t = LIT_HOLD
		_burn_acc += BEAM_DPS * Lamp.dps_mult * delta
		var dmg := floori(_burn_acc)
		if dmg > 0:
			_burn_acc -= float(dmg)
			last_hit = "beam"
			take_damage(dmg, Vector3.ZERO, null)
			# The burn has its own glow; skip the white hit flash it would trigger every tick.
			_hit_t = 0.0
		if is_bursting():
			return
		# Held where it stands, writhing, frying and crackling, groaning.
		burn_tick(delta, "groan", 0.0)
		_steam_t -= delta
		if _steam_t <= 0.0:
			_steam_t = 0.14
			FX.steam(get_parent(), global_position + Vector3(randf_range(-0.3, 0.3), 1.5, randf_range(-0.3, 0.3)), true)

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if is_bursting() or not is_inside_tree():
		return
	_hit_t = maxf(0.0, _hit_t - delta)
	_lit_t = maxf(0.0, _lit_t - delta)
	_burn_t = maxf(0.0, _burn_t - delta)
	_burn_k = move_toward(_burn_k, 1.0 if _burn_t > 0.0 else 0.0, LIT_FADE * delta)
	# Ease in and out of the lit look so a sweeping beam reads as a wash, not a flicker.
	var lit_target := 1.0 if _lit_t > 0.0 else 0.0
	_lit_k = move_toward(_lit_k, lit_target, LIT_FADE * delta)
	var c := BODY_COLOR.lerp(LIT_COLOR, _lit_k)
	if _burn_k > 0.0 and rig == null:
		var flicker := 0.85 + 0.15 * sin(state_t * 40.0)
		c = c.lerp(BURN_COLOR, _burn_k * flicker)
	if _hit_t > 0.0:
		c = c.lerp(HIT_COLOR, _hit_t / 0.1)
	if rig != null:
		# The texture carries the colour: tint it by how far the look has moved.
		rig.tint(Color.WHITE.lerp(Color(c.r / BODY_COLOR.r, c.g / BODY_COLOR.g, c.b / BODY_COLOR.b), 0.45), BURN_COLOR, _burn_k * 0.13)
		_animate_walk(delta, 2.2, 0.45, 0.25, 0.35 + _lit_k * 0.3, 0.15 + _lit_k * 0.6)
		_cower()
		if not rig.is_ragdoll():
			_visual.scale = Vector3.ONE.lerp(COWER_SCALE, _lit_k)
		return
	_body_mat.albedo_color = c
	# Cower: squat and swell while the light is on it.
	_visual.scale = Vector3.ONE.lerp(COWER_SCALE, _lit_k)

# Cowering from the beam: hunched lower, the arms up over its face.
func _cower() -> void:
	if not rig.has_clips():
		return
	rig.layer("spine", Vector3(0.25 * _lit_k, 0.0, 0.0))
	rig.layer("upper_arm.L", Vector3(-0.9 * _lit_k, 0.0, -0.2 * _lit_k))
	rig.layer("upper_arm.R", Vector3(-0.9 * _lit_k, 0.0, 0.2 * _lit_k))
	rig.layer("forearm.L", Vector3(-0.8 * _lit_k, 0.0, 0.0))
	rig.layer("forearm.R", Vector3(-0.8 * _lit_k, 0.0, 0.0))

func _on_hit() -> void:
	_hit_t = 0.1

func _enter_Arrived() -> void:
	last_hit = "reached"
	change_state(&"Bloat")

func is_bursting() -> bool:
	return state == &"Bloat" or state == &"Burst"

func can_ragdoll() -> bool:
	return not is_bursting()

func _die() -> void:
	if is_bursting():
		return
	_killed = true
	change_state(&"Bloat")

## Killed (not burst at a wall of its own accord): it may leave a hank of the kelp it's
## wrapped in.
var _killed := false

func on_dawn() -> void:
	if is_bursting():
		return
	super.on_dawn()

func _enter_Bloat() -> void:
	velocity = Vector3.ZERO
	Audio.sfx("groan", global_position, -2.0, 0.05)
	if last_hit == "beam":
		# Cooked: the steam goes out of it with a long hiss before it pops.
		Audio.sfx("burn_hiss", global_position + Vector3(0.0, 1.2, 0.0), 3.0, 0.05)
	_knock = Vector3.ZERO
	if rig != null:
		# Swelling to burst: up off the ground at once, wherever it was lying.
		if rig.is_ragdoll():
			rig.get_up(0.1)
		if rig.has_clips():
			rig.activity("bloat", rig.clip_length("bloat") / BLOAT_TIME)
		return
	_body_mat.emission_enabled = true

## How fast it straightens up out of its cower as it swells (it snapped upright).
const UNBENDS := 3.5

func _tick_Bloat(delta: float) -> void:
	velocity = Vector3.ZERO
	_lit_k = move_toward(_lit_k, 0.0, UNBENDS * delta)
	_burn_k = move_toward(_burn_k, 0.0, UNBENDS * delta)
	_swells(state_t)
	if state_t >= BLOAT_TIME:
		change_state(&"Burst")

func _puppet_looks(t: float) -> void:
	if state == &"Bloat":
		_swells(t)

# The warning, `t` seconds in: it fills, greens and throbs.
func _swells(t: float) -> void:
	var k := clampf(t / BLOAT_TIME, 0.0, 1.0)
	if rig != null:
		var lit := Color.WHITE.lerp(Color(LIT_COLOR.r / BODY_COLOR.r, LIT_COLOR.g / BODY_COLOR.g, LIT_COLOR.b / BODY_COLOR.b), 0.45 * _lit_k)
		rig.tint(lit.lerp(Color(1.10, 1.16, 0.86), k), BURN_COLOR, _burn_k * 0.13)
		_cower()
		rig.swell(k, BELLY)
		if not rig.has_clips():
			rig.pose("upper_arm.L", Vector3(-0.4 * k, 0.0, -0.6 * k))
			rig.pose("upper_arm.R", Vector3(-0.4 * k, 0.0, 0.6 * k))
	else:
		_body_mat.albedo_color = BODY_COLOR.lerp(GLOW_COLOR, k)
		_body_mat.emission = GLOW_COLOR * k * 0.6
	var s := 1.0 + MAX_PULSE * k * absf(sin(t * 12.0))
	_visual.scale = Vector3.ONE.lerp(COWER_SCALE, _lit_k) * s

func _enter_Burst() -> void:
	if _burst_done:
		return
	_burst_done = true
	velocity = Vector3.ZERO
	var c := global_position
	for s in get_tree().get_nodes_in_group("structures"):
		if s is Structure and s.surface_distance(c) <= BURST_RADIUS:
			s.take_damage(BURST_STRUCT_DMG)
	for p in get_tree().get_nodes_in_group("player"):
		if p is Node3D and Geo.flat_dist(c, p.global_position) <= BURST_RADIUS:
			p.take_damage(BURST_PLAYER_DMG, c)
	for v in get_tree().get_nodes_in_group("prey"):
		if Geo.flat_dist(c, (v as Node3D).global_position) <= BURST_RADIUS:
			v.take()
	FX.burst(get_parent(), c + Vector3(0.0, 0.9, 0.0))
	Audio.sfx("burst", c, 0.0)
	if last_hit == "beam":
		Audio.sfx("pop", c + Vector3(0.0, 1.0, 0.0), 5.0, 0.08)
		FX.steam_burst(get_parent(), c + Vector3(0.0, 1.0, 0.0), true)
	Events.enemy_killed.emit(self)
	if _killed and not puppet and randf() < Balance.DROP_BLOATED_KELP_CHANCE:
		Salvage.drop(get_parent(), c, "seaweed", 1)
	queue_free()
