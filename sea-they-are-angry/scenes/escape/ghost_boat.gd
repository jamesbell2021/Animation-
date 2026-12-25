class_name GhostBoat
extends Node3D
## The Guiding Star (K 214), sixteen years lost, afloat again in the middle of the
## crossing (the Escape): she comes up out of the fog to port with her bell going and
## nobody at her wheel, and keeps the Mary Ann company for half a minute. What's holding
## her up has its arms over her rails. Put the Mary Ann alongside and take the bell off
## her and it takes her back down, and looks at you on its way under; leave her be and she
## drops astern into the fog, still ringing. (If whoever's playing has her bell already
## she comes without it, and goes down when she's been seen.)
##
## She belongs to the world going past (the Escape's `world` node), but makes most of the
## Mary Ann's speed herself.

const Arm := preload("res://scenes/escape/sea_arm.gd")
const SCALE := 1.35
## She comes up from this far ahead (m) and falls back at this much of a crawl (m/s).
const FROM := 46.0
const FALLS_BACK := 2.0
const CRAWLS := 1.15
## How far to port she lies: so near, with the Mary Ann hard over, that her bell's in reach.
const BEAM := HarbourProps.BOAT_BEAM * 0.5 * SCALE
const OFF := EscapeMap.HALF_BEAM + 0.95 + BEAM
## The bell, in her own frame (bow to +X, +Z the side toward the Mary Ann).
const BELL := Vector3(0.55, 2.02, 1.28)
const REACH := 1.5
const BLUE := Color(0.10, 0.19, 0.36)
const COLD := Color(0.45, 1.0, 0.86)

var escape: Node
## How far ahead of the Mary Ann's middle she is (m; less than nothing astern).
var ahead := FROM
var bell: Find
var _had_bell := false
var done := false
var _hull: Node3D
var _hung: Node3D
var _arms: Array = []
var _eyes: Array = []
var _glow: OmniLight3D
var _drops: GPUParticles3D
var _t := 0.0
var _toll := 1.2
var _told := 0
## Seconds since it began to take her down (less than nothing: not yet).
var _down := -1.0
var _step := 0
var _swing := 0.0

func _ready() -> void:
	name = "GuidingStar"
	_hull = Node3D.new()
	add_child(_hull)
	var boat := HarbourProps.fishing_boat(BLUE, "", 214)
	boat.rotation.y = -PI * 0.5
	boat.scale = Vector3.ONE * SCALE
	_hull.add_child(boat)
	var growth := ShaderMaterial.new()
	growth.shader = load("res://shaders/drowned.gdshader")
	growth.set_shader_parameter("above", 3.4)
	for m in boat.find_children("*", "MeshInstance3D", true, false):
		(m as MeshInstance3D).material_overlay = growth
	_dress()
	_hung = Node3D.new()
	_hung.position = BELL + Vector3(0.0, 0.50, 0.0)
	_hull.add_child(_hung)
	bell = Find.lay(_hung, "star_sea", Vector3(0.0, -0.44, 0.0), 0.0)
	if bell != null:
		_had_bell = true
		bell.reach = REACH
	_glow = OmniLight3D.new()
	_glow.light_color = COLD
	_glow.light_energy = 1.5
	_glow.omni_range = 9.0
	_glow.shadow_enabled = false
	_glow.position = Vector3(-0.6, 0.5, -0.4)
	_hull.add_child(_glow)
	for i in 3:
		_arms.append(_arm(i))
	_place()

# Her name along each bow, weed trailing off her rails, and the iron the bell hangs from.
func _dress() -> void:
	for sz: float in [-1.0, 1.0]:
		var label := HarbourProps.lettering("GUIDING STAR   K 214", 2.0, 0.24, Color(0.72, 0.73, 0.68), false)
		label.position = Vector3(2.15, 1.34, sz * (BEAM * 0.93))
		label.rotation = Vector3(0.0, 0.0 if sz > 0.0 else PI, 0.0)
		label.rotate_y(sz * 0.16)
		_hull.add_child(label)
	var k := MeshKit.new()
	var iron := Color(0.20, 0.14, 0.10)
	k.rod("iron", BELL + Vector3(0.0, 0.52, -0.62), BELL + Vector3(0.0, 0.54, 0.06), 0.028, iron, 8)
	k.rod("iron", BELL + Vector3(0.0, 0.18, -0.62), BELL + Vector3(0.0, 0.52, -0.16), 0.020, iron, 6)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1971
	for i in 150:
		var sz := 1.0 if rng.randf() < 0.6 else -1.0
		var x := rng.randf_range(-4.5, 3.9)
		var w := BEAM * (1.0 if x < 1.4 else lerpf(1.0, 0.45, (x - 1.4) / 2.5))
		var top := Vector3(x, 1.52 + 0.12 * maxf(0.0, x - 1.0) + rng.randf_range(-0.06, 0.03), sz * (w + 0.03))
		if i % 6 == 0:
			# Off the wheelhouse's roof and the stay.
			top = Vector3(rng.randf_range(0.5, 2.6), 3.36, sz * 0.88)
		var long := rng.randf_range(0.25, 1.15)
		var wide := rng.randf_range(0.025, 0.085)
		var col := Color(0.16, 0.15, 0.06).lerp(Color(0.10, 0.17, 0.07), rng.randf()).darkened(0.35 * rng.randf())
		var a := top
		for j in 3:
			var b := a + Vector3(rng.randf_range(-0.05, 0.05), -long / 3.0, sz * rng.randf_range(-0.01, 0.03))
			k.timber("cloth", a, b, wide * (1.0 - 0.28 * float(j)), 0.008, col, Vector3(0.0, 0.0, sz), 0.0)
			a = b
	k.finish(_hull)
	# The sea still coming out of her.
	_drops = GPUParticles3D.new()
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(4.2, 0.10, 0.06)
	m.direction = Vector3(0.0, -1.0, 0.25)
	m.spread = 6.0
	m.initial_velocity_min = 0.2
	m.initial_velocity_max = 0.9
	m.gravity = Vector3(0.0, -7.5, 0.0)
	m.scale_min = 0.6
	m.scale_max = 1.5
	_drops.process_material = m
	var q := QuadMesh.new()
	q.size = Vector2(0.018, 0.16)
	var look := StandardMaterial3D.new()
	look.albedo_color = Color(0.72, 0.84, 0.86, 0.55)
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	look.roughness = 0.2
	q.material = look
	_drops.draw_pass_1 = q
	_drops.amount = 150
	_drops.lifetime = 0.5
	_drops.position = Vector3(-0.3, 1.40, BEAM + 0.03)
	_drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hull.add_child(_drops)

func _arm(i: int) -> Dictionary:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/sea_arm.gdshader")
	mat.set_shader_parameter("thick", [0.78, 0.62, 0.70][i])
	mat.set_shader_parameter("tip", 0.10)
	mat.set_shader_parameter("glow_color", SeaArm.GLOW)
	mat.set_shader_parameter("glow", 0.55)
	var inst := MeshInstance3D.new()
	inst.mesh = Arm._arm_mesh()
	inst.material_override = mat
	inst.custom_aabb = AABB(Vector3(-12.0, -9.0, -12.0), Vector3(24.0, 22.0, 24.0))
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)
	return {"mat": mat, "i": i}

## Near enough to go after: whether whoever has the wheel should hold her course (or, with
## somebody leaning out at the port rail, lay her alongside).
func alongside() -> bool:
	return _down < 0.0 and ahead < 24.0 and ahead > -2.5

## Nothing else comes at the Mary Ann while she's by.
func hush() -> bool:
	return not done and ahead < 34.0 and ahead > -16.0

func step(delta: float) -> void:
	_t += delta
	var way: float = clampf(float(escape.get("speed")) / float(escape.get("SPEED")), 0.0, 1.0)
	if _down < 0.0:
		# She hangs back when she's nearly level, as if she'd been brought to be looked at.
		var pace := lerpf(CRAWLS, FALLS_BACK, smoothstep(2.0, 12.0, absf(ahead - 0.6)))
		ahead -= pace * delta * way
		_words()
		# (Once it's been taken it's soon freed: not there and never there aren't the same.)
		if _had_bell and (not is_instance_valid(bell) or bell.taken):
			_take_down()
		elif not _had_bell and ahead < -0.5:
			_take_down()
		elif ahead < -40.0:
			done = true
	else:
		_down += delta
		ahead -= 0.7 * delta * way
		_going_down()
	_place()
	_ring(delta)
	# (The overhead view leans over to port to see her.)
	var look := smoothstep(30.0, 14.0, ahead) * smoothstep(-22.0, -10.0, ahead) * (1.0 - smoothstep(9.0, 10.0, _down))
	EscapeMap.lean = Vector3(-1.6, 0.0, -4.6) * look
	EscapeMap.lean_zoom = 0.07 * look
	_draw_arms()
	_draw_eyes()

func _words() -> void:
	if _told == 0 and ahead < 40.0:
		_told = 1
		if _had_bell:
			Events.message.emit("A bell, out in the fog, to port.")
	elif _told == 1 and ahead < 19.0:
		_told = 2
		var peter := false
		for v in escape.call("people_aboard"):
			if String(v.get("id")) == "main":
				peter = true
		Events.message.emit("Peter Main: \"That's her. That's the Star. I was on her.\"" if peter else "The Guiding Star. There's nobody at her wheel.")
		Audio.sfx("creak", global_position, 2.0, 0.1)
		Audio.sfx("sting_deep", Vector3.INF, -6.0, 0.0)
	elif _told == 2 and ahead < 9.0:
		_told = 3
		if _had_bell:
			Events.message.emit("Get the bell off her: lay alongside, and [E] at the port rail.")

# Where she lies: on the swell, a little too high, with a list on her toward you.
func _place() -> void:
	var z := -(float(escape.get("CHANNEL")) + OFF)
	position = Vector3(float(escape.get("travelled")) + ahead, 0.0, z)
	var lz := z - float(escape.get("lateral"))
	var h: float = escape.call("sea_height", ahead, lz)
	var h1: float = escape.call("sea_height", ahead + 2.6, lz)
	var h0: float = escape.call("sea_height", ahead - 2.6, lz)
	var held := 0.42 + 0.10 * sin(_t * 0.7)
	_hull.position = Vector3(0.0, Terrain.SEA_LEVEL - 0.34 + h * 0.55 + held, 0.0)
	_hull.rotation = Vector3(0.07 + 0.05 * sin(_t * 0.9), 0.05 * sin(_t * 0.33), (h1 - h0) / 5.2 * 0.6 + 0.03 * sin(_t * 0.62 + 1.0))
	if _down >= 0.0:
		# A jerk; a wrench over; then stern first, and quicker all the way.
		var jerk := 0.35 * exp(-_down * 5.0) * sin(_down * 26.0) if _down < 1.2 else 0.0
		var k := clampf((_down - 1.1) / 2.7, 0.0, 1.0)
		_hull.position.y += -7.5 * k * k - 0.25 * smoothstep(0.0, 0.6, _down) + jerk * 0.3
		_hull.rotation.z += 0.62 * smoothstep(0.7, 2.9, _down)
		_hull.rotation.x += -0.42 * smoothstep(0.2, 1.8, _down) + jerk * 0.25
		_hull.visible = k < 1.0
	_hung.rotation = Vector3(0.0, 0.0, 0.0)
	_hung.rotate_object_local(Vector3.RIGHT, _swing)

# The bell swings to the swell and strikes: one, and one, and a hurried pair.
func _ring(delta: float) -> void:
	if bell == null or not is_instance_valid(bell) or bell.taken:
		return
	_toll -= delta
	_swing = 0.42 * sin(_t * 2.1) * (0.6 + 0.4 * sin(_t * 0.37))
	if _toll <= 0.0:
		_toll = [2.9, 3.4, 0.75, 3.8, 2.6][randi() % 5]
		Audio.sfx("ship_bell", bell.global_position, 5.0 - clampf(ahead, 0.0, 40.0) * 0.22, 0.004)

func _take_down() -> void:
	_down = 0.0
	_step = 0
	Audio.music("", 0.6)

func _going_down() -> void:
	var at := global_position + Vector3(0.0, 1.0, BEAM)
	if _step == 0:
		_step = 1
		Audio.sfx("creak", at, 6.0, 0.05)
		Audio.sfx("groan", at, 3.0, 0.1)
		Feel.shake(0.25)
	elif _step == 1 and _down > 0.9:
		_step = 2
		for i in 3:
			FX.splinters(escape as Node, at + Vector3(-2.0 + 2.0 * float(i), 0.6, -BEAM * 0.6))
		Audio.sfx("post_snap", at, 6.0, 0.08)
		Audio.sfx("door_slam", at, 2.0, 0.08)
	elif _step == 2 and _down > 1.6:
		_step = 3
		escape.set("_kick", 0.09)
		Feel.shake(0.45)
		Audio.sfx("wave_crash", at, 5.0, 0.05)
		Audio.sfx("kraken_slam", at, -8.0, 0.05)
	elif _step == 3 and _down > 3.4:
		_step = 4
		FX.smash(get_parent(), _on_sea(Vector3(0.0, 0.0, 0.0)), 0.9)
		FX.plunge(get_parent(), _on_sea(Vector3(1.5, 0.0, 0.6)))
		Audio.sfx("wave_crash", at, 3.0, 0.2)
	elif _step == 4 and _down > 5.0:
		# And a look at who took it.
		_step = 5
		_open_eyes()
		Audio.sfx("sting_deep", Vector3.INF, 0.0, 0.0)
		Audio.sfx("heartbeat", Vector3.INF, 0.0, 0.0)
	elif _step == 5 and _down > 7.6:
		_step = 6
		escape.set("_kick", 0.075)
		Feel.shake(0.35)
		Audio.sfx("creak", Vector3(0.0, 1.0, 0.0), 5.0, 0.1)
		Events.message.emit("It went under her.")
	elif _step == 6 and _down > 10.5:
		_step = 7
		done = true
		if Run.active and not bool(escape.get("_finale")):
			Audio.music("harbour_night", 5.0)
	if _down < 3.8 and randf() < 0.32:
		FX.splash(get_parent(), _on_sea(Vector3(randf_range(-4.6, 4.6), 0.1, randf_range(-1.2, 1.9))), 0.5 + 0.5 * _down)

# A place on the water by her (effects want it in the world's frame, not the sea's).
func _on_sea(by: Vector3) -> Vector3:
	return Vector3(global_position.x + by.x, Terrain.SEA_LEVEL + by.y, global_position.z + by.z)

# ---- what has hold of her ----

# Three arms, in her frame: one up over her far rail and across her deck, one round her
# bow, and one standing over her that sways like a cat's tail. They pull, and go with her.
func _draw_arms() -> void:
	var sink := 0.0
	var grip := 0.0
	if _down >= 0.0:
		grip = smoothstep(0.0, 0.9, _down)
		var k := clampf((_down - 1.1) / 2.7, 0.0, 1.0)
		sink = -8.5 * k * k
	var y := _hull.position.y + sink * 0.12
	for a: Dictionary in _arms:
		var i: int = a["i"]
		var s := _t * (0.9 + 0.13 * float(i)) + float(i) * 2.0
		var p: Array
		if i == 0:
			p = [Vector3(-3.4, -4.0, -4.6), Vector3(-3.0, y + 5.4 - grip * 0.8, -4.4), Vector3(-2.2, y + 3.4 - grip * 0.8, 0.4), Vector3(-1.9 + 0.12 * sin(s), y + 0.75 - grip * 0.35, BEAM + 0.25 + 0.10 * sin(s * 0.7))]
		elif i == 1:
			p = [Vector3(6.4, -4.0, 1.4), Vector3(6.1, y + 3.7 - grip * 0.9, 1.6), Vector3(3.8, y + 3.3 - grip * 0.9, 1.0), Vector3(2.9, y + 1.35 - grip * 0.3, -1.3 + 0.10 * sin(s))]
		else:
			var up := 1.0 - grip
			p = [Vector3(0.8, -4.0, -5.2), Vector3(0.7, y + 7.0 - grip * 2.4, -6.0 + grip), Vector3(1.0 + 0.7 * sin(s), y + 7.4 * up + 4.0 * grip, -1.9 + 0.5 * cos(s * 0.8)), Vector3(1.5 + 1.1 * sin(s + 0.5) * up, y + 5.0 * up + 2.3 * grip, -0.2 + 0.4 * cos(s))]
		var toward: Vector3 = (p[3] as Vector3) - (p[0] as Vector3)
		toward.y = 0.0
		var m: ShaderMaterial = a["mat"]
		for j in 4:
			m.set_shader_parameter("p%d" % j, (p[j] as Vector3) + Vector3(0.0, sink, 0.0))
		m.set_shader_parameter("toward", toward.normalized())
		m.set_shader_parameter("sway", s)
		m.set_shader_parameter("glow", 0.55 + 0.75 * grip + 0.12 * sin(s * 2.0))
	_glow.light_energy = (1.5 + 0.3 * sin(_t * 1.7)) * (1.0 + grip) * clampf(1.0 + sink * 0.14, 0.0, 1.0)
	_drops.emitting = _down < 2.6

# Two lamps of eyes, lying as wide apart as she was long, that come on where she went
# down and go by underneath.
func _open_eyes() -> void:
	for i in 2:
		var q := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(6.6, 6.6)
		q.mesh = pm
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/eyes_below.gdshader")
		m.render_priority = 6
		m.set_shader_parameter("seed", float(i) * 13.0)
		m.set_shader_parameter("open", 0.0)
		q.material_override = m
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		escape.add_child(q)
		_eyes.append(q)
	_draw_eyes()

func _draw_eyes() -> void:
	if _eyes.is_empty():
		return
	var t := _down - 5.0
	var z0 := -(float(escape.get("CHANNEL")) + OFF) - float(escape.get("lateral"))
	var go := smoothstep(1.2, 5.2, t)
	for i in _eyes.size():
		var q: MeshInstance3D = _eyes[i]
		var x := clampf(ahead, -2.5, 4.0) + (4.1 if i == 0 else -4.1) + 0.6 * sin(_t * 0.6)
		var z := lerpf(z0 + 1.5, 9.5, go)
		q.global_position = Vector3(x, Terrain.SEA_LEVEL + 0.62, z)
		var m := q.material_override as ShaderMaterial
		m.set_shader_parameter("open", smoothstep(0.0, 0.7, t) * (1.0 - smoothstep(4.4, 5.3, t)))
		m.set_shader_parameter("seen", smoothstep(0.0, 0.5, t) * (1.0 - smoothstep(4.2, 5.4, t)))

func _exit_tree() -> void:
	EscapeMap.lean = Vector3.ZERO
	EscapeMap.lean_zoom = 0.0
	for q in _eyes:
		if is_instance_valid(q):
			q.queue_free()
	_eyes.clear()
