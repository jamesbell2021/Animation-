class_name HordeLight
extends Node3D
## The harbour light, in the keepers' hands. Kills charge it; when it's full, a keeper
## takes it (E, or B on a pad) and for a few seconds the beam is theirs: it swings from
## the tower to wherever they aim, and what it falls on stops, writhes, shrieks, smokes
## and bursts, each burst scalding the ones beside it. It is the fast game's big gun, and
## it is meant to be a pleasure to hold.

signal taken(by: int)

const TIME := 8.0
const RADIUS := 3.4
const DPS := 190.0
## Nothing goes quicker than this, however frail (seconds in the light, near enough): time to see it stop, char, shake, swell and burst, one after another.
const COOK := {"drowned": 0.75, "squid": 0.6, "smotherer": 1.0, "bloated": 1.0, "crab": 2.4}
## A burst scalds what stands this near, this much.
const POP_RADIUS := 2.4
const POP_DMG := 26
## But no more of it than this, and never two at the same moment: a crowd goes off like
## corn in a pan, one after another.
const POP_SHARE := 0.1
const POP_GAP := Vector2(0.05, 0.13)
## Kills to fill it, for one keeper (more with a bigger crew).
const KILLS_TO_FILL := 42.0
const SWING := 9.0
const COLOR := Color(1.0, 0.86, 0.6)

var game: Node
var swarm: Swarm
var lamp_at := Vector3.ZERO
## 0 to 1; taken at 1.
var charge := 1.0
var left := 0.0
var by := -1
var point := Vector3.ZERO
var pops := 0

var _cone: MeshInstance3D
var _cone_mat: ShaderMaterial
var _spot: SpotLight3D
var _pool: MeshInstance3D
var _glow: OmniLight3D
var _hum: AudioStreamPlayer
var _pop_t := 0.0
var _sizzle_t := 0.0
var _shriek_t := 0.0
var _lit := {}

func _ready() -> void:
	name = "HordeLight"
	_cone = MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.25
	c.bottom_radius = RADIUS
	c.height = 1.0
	c.radial_segments = 28
	c.cap_top = false
	c.cap_bottom = false
	_cone.mesh = c
	_cone_mat = ShaderMaterial.new()
	_cone_mat.shader = load("res://shaders/beam.gdshader")
	_cone_mat.set_shader_parameter("beam_color", COLOR)
	_cone_mat.set_shader_parameter("intensity", 0.2)
	_cone.material_override = _cone_mat
	_cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cone.visible = false
	add_child(_cone)
	_spot = SpotLight3D.new()
	_spot.light_color = COLOR
	_spot.light_energy = 0.0
	_spot.spot_range = 90.0
	_spot.spot_angle = 6.0
	_spot.shadow_enabled = true
	add_child(_spot)
	# The pool of light on the ground: a hot disc, so its edge is plain to see.
	_pool = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(RADIUS * 2.2, RADIUS * 2.2)
	q.orientation = PlaneMesh.FACE_Y
	_pool.mesh = q
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	pm.albedo_texture = _disc()
	pm.albedo_color = Color(1.0, 0.85, 0.55, 0.28)
	_pool.material_override = pm
	_pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pool.visible = false
	add_child(_pool)
	_glow = OmniLight3D.new()
	_glow.light_color = COLOR
	_glow.omni_range = RADIUS * 2.6
	_glow.light_energy = 0.0
	add_child(_glow)
	_hum = AudioStreamPlayer.new()
	_hum.stream = Audio.stream("light_hum")
	_hum.bus = "SFX"
	_hum.volume_db = -5.0
	add_child(_hum)

static func _disc() -> ImageTexture:
	var n := 96
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var r := (Vector2(x, y) + Vector2(0.5, 0.5)).distance_to(Vector2(n, n) * 0.5) / (float(n) * 0.5)
			var a := (1.0 - smoothstep(0.86, 0.93, r)) * (0.06 + 0.94 * smoothstep(0.7, 0.9, r))
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf(a, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)

func ready_to_take() -> bool:
	return charge >= 1.0 and left <= 0.0

func active() -> bool:
	return left > 0.0

## It's on this one now (so what kills it is the light, not that it's alight).
func holds(m: Mob) -> bool:
	return left > 0.0 and _lit.has(m)

## A kill charges it (not the light's own).
func on_kill(crew: int) -> void:
	if left <= 0.0:
		var was := charge
		charge = minf(1.0, charge + (Finds.QUICK if Run.has_prize("kept") else 1.0) / (KILLS_TO_FILL * (1.0 + 0.5 * float(crew - 1))))
		if charge >= 1.0 and was < 1.0:
			Audio.sfx("bell", Vector3.INF, -4.0, 0.0)
			if game != null:
				game.announce("The light is ready", "E to take it" if not HordeInput.on_pad(0) else "B to take it")

## A keeper takes the light (the host, or alone).
func take(f: Fighter) -> bool:
	if not ready_to_take() or f.down:
		return false
	begin(f.slot, f.point if f.point != Vector3.INF else f.global_position + f.aim * 8.0)
	return true

func begin(slot: int, at: Vector3) -> void:
	by = slot
	left = TIME
	charge = 0.0
	point = at
	pops = 0
	_lit.clear()
	Audio.sfx("foghorn_short", Vector3.INF, -3.0, 0.0)
	Audio.sfx("ignite", Vector3.INF, 0.0, 0.0)
	Feel.shake(0.35)
	_hum.play()
	taken.emit(slot)

func _physics_process(delta: float) -> void:
	if left <= 0.0:
		if _cone.visible:
			_cone.visible = false
			_pool.visible = false
			_spot.light_energy = 0.0
			_glow.light_energy = 0.0
			_hum.stop()
			for m: Mob in _lit:
				m.burning = minf(m.burning, 0.5)
			_lit.clear()
		return
	left -= delta
	var real: bool = game == null or game.authority()
	# Where the keeper holding it aims.
	if real and game != null and by >= 0 and by < game.fighters.size():
		var f: Fighter = game.fighters[by]
		var want: Vector3 = f.point if f.point != Vector3.INF else f.global_position + f.aim * 8.0
		want.y = game.field.height(want.x, want.z)
		point = point.lerp(want, 1.0 - exp(-delta * SWING))
	_place()
	if swarm == null:
		return
	# What it falls on.
	_pop_t -= delta
	var under := swarm.in_radius(point, RADIUS)
	var now := {}
	for m: Mob in under:
		now[m] = true
		swarm.slow(m, 0.3)
		m.burning = maxf(m.burning, 1.2)
		m.burn_by = by
		if not _lit.has(m):
			# Caught: it stops dead and throws its arms up.
			if not swarm._play(m, "burn", 1.4, 0.08):
				swarm._play(m, "hit", 1.0, 0.05)
			if real:
				swarm._let_go(m)
			if swarm._fx_ok():
				FX.steam(get_parent(), m.pos + Vector3(0.0, 1.0, 0.0), true)
		m.swell = maxf(m.swell, clampf(1.0 - 1.6 * float(m.hp) / float(maxi(1, m.max_hp)), 0.05, 1.0))
		if not real:
			continue
		# Held there, writhing, for as long as it's on them (a crab only slows).
		if m.kind != "crab" and (m.state == Mob.CHASE or m.state == Mob.STAGGER):
			m.state = Mob.STAGGER
			m.t = 0.25
			if m.anim != null and not m.anim.is_playing():
				swarm._play(m, "burn", 1.5, 0.1)
		var takes := float(COOK.get(m.kind, 0.8)) * (0.7 + 0.9 * fposmod(float(m.id) * 0.618, 1.0))
		m.cook += minf(DPS, float(m.max_hp) / takes) * delta
		var n := int(m.cook)
		if n > 0:
			m.cook -= float(n)
			if n >= m.hp:
				# Done: it hangs there, shaking, until it's its turn.
				if _pop_t > 0.0:
					m.swell = 1.0
					continue
				_pop_t = randf_range(POP_GAP.x, POP_GAP.y)
			swarm.hurt(m, n, Vector3.ZERO, by, 0.0, true)
	_lit = now
	_sizzle_t -= delta
	if _sizzle_t <= 0.0 and not under.is_empty():
		_sizzle_t = randf_range(0.07, 0.14)
		var m: Mob = under[randi() % under.size()]
		Audio.sfx("sizzle" if randf() < 0.6 else "crackle", m.pos, -2.0, 0.25)
		if swarm._fx_ok():
			FX.embers(get_parent(), m.pos + Vector3(0.0, 1.1, 0.0))
			if randf() < 0.5:
				FX.steam(get_parent(), m.pos + Vector3(0.0, 1.3, 0.0), true)
	_shriek_t -= delta
	if _shriek_t <= 0.0 and not under.is_empty():
		_shriek_t = randf_range(0.25, 0.5)
		var m: Mob = under[randi() % under.size()]
		Audio.sfx("shriek", m.pos, 0.0, 0.3)
	_glow.light_energy = 0.8 + randf_range(-0.2, 0.2) + 0.03 * float(mini(under.size(), 10))

## Anything that dies in the light (or at its edge, scalded by a burst) bursts.
func on_mob_killed(m: Mob, _by: int) -> void:
	if left > 0.0 and not Swarm.KINDS[m.kind].get("bursts", false) and Geo.flat_dist(m.pos, point) < RADIUS + POP_RADIUS:
		_pop(m, game == null or game.authority())

# Burnt through: it goes up in steam, with a crack, and scalds its neighbours.
func _pop(m: Mob, real: bool) -> void:
	pops += 1
	var at := m.pos + Vector3(0.0, 0.9, 0.0)
	FX.steam_burst(get_parent(), at, true)
	Audio.sfx("pop", m.pos, 3.0, 0.3)
	Audio.sfx("burn_hiss", m.pos, -2.0, 0.2)
	if game != null:
		game.fx.ring(m.pos, POP_RADIUS, Color(1.0, 0.8, 0.5), 0.25)
	Feel.shake(0.1, m.pos)
	if pops % 6 == 0:
		Feel.hitstop(0.03)
	# The body's gone: nothing left to lie there.
	m.blown = true
	m.t = minf(m.t, 0.12)
	m.fade = 1.0
	if not real:
		return
	Achievements.count("burned")
	if pops == 20:
		Achievements.earn("CORN_IN_A_PAN")
	for o: Mob in swarm.in_radius(m.pos, POP_RADIUS):
		if o != m and o.state < Mob.DYING:
			swarm.hurt(o, mini(POP_DMG, mini(maxi(1, int(float(o.max_hp) * POP_SHARE)), maxi(0, o.hp - 1)) if _lit.has(o) else POP_DMG), o.pos - m.pos, by, 1.0, true)
			swarm.set_alight(o, 1.5, by)

func _place() -> void:
	var d := point - lamp_at
	var l := d.length()
	if l < 0.5:
		return
	var y := d / l
	var x := y.cross(Vector3.FORWARD)
	if x.length() < 0.01:
		x = Vector3.RIGHT
	x = x.normalized()
	var z := x.cross(y)
	# The cone's apex is at the lamp (the mesh's top, +Y): so the mesh's -Y runs down the beam.
	_cone.global_transform = Transform3D(Basis(x, -y * l, z), lamp_at + d * 0.5)
	_cone.visible = true
	var flick := 0.2 + 0.03 * sin(left * 40.0)
	_cone_mat.set_shader_parameter("intensity", flick * clampf(left / 0.4, 0.0, 1.0))
	_spot.global_position = lamp_at
	_spot.look_at(point, Vector3.UP)
	_spot.spot_angle = rad_to_deg(atan(RADIUS / l)) * 1.15
	_spot.light_energy = 4.5 * clampf(left / 0.4, 0.0, 1.0)
	_pool.global_position = point + Vector3(0.0, 0.12, 0.0)
	_pool.visible = true
	_glow.global_position = point + Vector3(0.0, 1.5, 0.0)

# ---- the LAN ----

func snap() -> Array:
	return [charge, left, by, point]

func apply_snap(a: Array) -> void:
	var was := left
	charge = float(a[0])
	by = int(a[2])
	point = point.lerp(a[3], 0.6) if was > 0.0 else a[3]
	if float(a[1]) > 0.0 and was <= 0.0:
		begin(by, a[3])
	left = float(a[1])
