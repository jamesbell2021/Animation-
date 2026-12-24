class_name Fishing
extends Node3D
## A spell of fishing: the rod and line (Angler), the controls, the camera that goes with
## them, the fish that come up to feed, the box the catch goes in, and what's said on the
## screen (FishingHud). The mini game (FishingDay) is one long one; in the story a keeper
## starts one at a rod (FishingSpot) and stops when they like.

signal stopped
## Something's gone in the box.
signal boxed(what: Dictionary)

const FIRST_BOIL := 26.0
const BOIL_EVERY := Vector2(32.0, 58.0)
const BOIL_FOR := Vector2(13.0, 19.0)
## The most fish drawn in the box.
const IN_BOX := 26

var angler: Angler
var cam: Camera3D
var hud: FishingHud
## Looking out of their own eyes (V).
var first := false
## In the story: [E] and it's over.
var may_stop := false
## Nothing's read and nothing moves on (a card's up at the end).
var still := false
## Something else at the controls (a test, a film): returns the control dictionary.
var pilot: Callable
## What's been kept, and what it weighs.
var caught: Array = []
var weight := 0.0
var let_back := 0
## How many have been landed one way and another (the prompts stop after a few).
var landed_n := 0
var wildlife: Wildlife

var _box: Node3D
var _in_box: Array[MeshInstance3D] = []
var _was_fire := false
var _mlean := 0.0
var _mturn := 0.0
var _boil_t := FIRST_BOIL
var _boil_left := 0.0
var _boil_at := Vector2.ZERO
var _boil_tick := 0.0
var _boil_jump := 0.0
var _jumper: MeshInstance3D
var _jump_v := Vector3.ZERO
var _t := 0.0
# The camera: round the angler (0 in front, PI behind, on their right), how far, how
# high, what at.
var _ang := 2.8
var _rad := 3.4
var _hgt := 2.3
var _look := Vector3.INF
var _fov := 55.0
var _in := 0.0

## Start: whose body and figure, which way the sea is, and where the box stands (INF for
## none).
func begin(body: Node3D, rig: CharacterRig, seaward: float, box_at: Vector3 = Vector3.INF) -> void:
	HordeInput.configure(1)
	angler = Angler.new()
	add_child(angler)
	angler.body = body
	angler.rig = rig
	angler.seaward = seaward
	angler.landed.connect(_on_landed)
	angler.kept.connect(_on_kept)
	angler.returned.connect(func(_w: Dictionary) -> void: let_back += 1)
	cam = Camera3D.new()
	cam.far = 900.0
	add_child(cam)
	cam.make_current()
	hud = FishingHud.new()
	hud.fishing = self
	add_child(hud)
	if box_at != Vector3.INF:
		_build_box(box_at)
	_view(0.0)
	grab_mouse(true)

func grab_mouse(on: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var want := Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != want:
		Input.mouse_mode = want

func _exit_tree() -> void:
	grab_mouse(false)
	if angler != null and is_instance_valid(angler) and angler.rig != null and is_instance_valid(angler.rig):
		angler.rig.own_view(false)
		for s in ["spine", "chest"]:
			angler.rig.layer(s, Vector3.ZERO)
		angler.rig.reach_free()

# ---- the controls ----

func _unhandled_input(ev: InputEvent) -> void:
	HordeInput.note(ev)
	if ev is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var rel: float = (ev as InputEventMouseMotion).relative.x
		_mturn += rel * 0.0024
		_mlean = clampf(_mlean + rel * 0.007, -1.0, 1.0)

func _read(delta: float) -> Dictionary:
	if pilot.is_valid():
		var p: Dictionary = pilot.call()
		var f := bool(p.get("fire", false))
		if not p.has("hit"):
			p["hit"] = f and not _was_fire
		_was_fire = f
		return p
	var c := HordeInput.read(0, Vector3.ZERO, Vector3.INF)
	var s := 1 if HordeInput.on_pad(0) else 0
	var fire: bool = bool(c["fire"]) or Input.is_action_pressed(HordeInput.act(s, "roll"))
	var keys: float = (c["move"] as Vector2).x
	if absf((c["stick"] as Vector2).x) > absf(keys):
		keys = (c["stick"] as Vector2).x
	_mlean = move_toward(_mlean, 0.0, delta * 1.3)
	var out := {"fire": fire, "hit": fire and not _was_fire, "back": bool(c["cancel"]),
		"lean": clampf(keys + _mlean, -1.0, 1.0), "turn": keys * 0.9 * delta + _mturn}
	_mturn = 0.0
	_was_fire = fire
	if bool(c["view"]):
		first = not first
	if HordeInput.on_pad(0):
		if bool(c["next"]):
			bait_to(angler.bait + 1)
		elif bool(c["prev"]):
			bait_to(angler.bait - 1)
	elif int(c["pick"]) > 0:
		bait_to(int(c["pick"]) - 1)
	elif bool(c["next"]) and not Input.is_physical_key_pressed(KEY_E):
		bait_to(angler.bait + 1)
	elif bool(c["prev"]) and not Input.is_physical_key_pressed(KEY_Q):
		bait_to(angler.bait - 1)
	return out

## Another bait. Only with the line in: what's on the hook is what's on the hook.
func bait_to(i: int) -> void:
	if angler.state != Angler.READY:
		hud.nudge_bait()
		return
	var n := FishData.BAITS.size()
	var to := posmod(i, n)
	if to != angler.bait:
		angler.bait = to
		Audio.sfx("ui_move", Vector3.INF, -4.0, 0.05)

func _physics_process(delta: float) -> void:
	if angler == null or not is_instance_valid(angler.body):
		return
	_t += delta
	angler.ctl = {} if still else _read(delta)
	angler.step(delta)
	_boils(delta)
	_jump_on(delta)

func _process(delta: float) -> void:
	if angler == null or not is_instance_valid(angler.body):
		return
	grab_mouse(not still and not get_tree().paused and pilot.is_null())
	_view(delta)

# ---- the camera ----

func _view(delta: float) -> void:
	var a := angler
	var at := a.stand()
	var fwd := a._dir(a.turn)
	var ang := 2.80
	var rad := 3.35
	var hgt := 2.30
	var look := at + fwd * 9.0 + Vector3(0.0, 0.45, 0.0)
	var fov := 55.0
	var quick := 3.0
	var fish := a.fish_point()
	match a.state:
		Angler.DRAW:
			ang = 2.66
			rad = 4.1
			hgt = 2.35
			look = at + fwd * 11.0 + Vector3(0.0, -0.2, 0.0)
			fov = 58.0
		Angler.FLY:
			ang = 2.70
			rad = 2.8
			look = a.float_point().lerp(at + fwd * 12.0, 0.35)
			fov = 50.0
			quick = 5.0
		Angler.WAIT, Angler.BITE:
			ang = 2.62
			rad = 1.95
			hgt = 2.32
			look = a.float_point() + Vector3(0.0, 0.25, 0.0)
			fov = clampf(59.0 - 1.25 * a.out, 26.0, 48.0) - (3.0 if a.state == Angler.BITE else 0.0)
			quick = 2.0 if a.state == Angler.WAIT else 7.0
		Angler.FIGHT:
			ang = 2.72
			rad = 3.0
			hgt = 2.35 + 0.35 * (1.0 - smoothstep(4.0, 10.0, a.out))
			look = a.tip.lerp(fish, 0.62)
			look.y = maxf(look.y, fish.y + 0.2)
			fov = clampf(58.0 - 0.75 * a.out, 38.0, 54.0) - 3.0 * a.strain
			quick = 3.4
		Angler.HAUL:
			ang = 2.66
			rad = 4.3
			hgt = 1.95
			look = a.tip.lerp(fish, 0.8) + Vector3(0.0, 1.1, 0.0)
			fov = 50.0
			quick = 1.5
		Angler.LAND, Angler.SHOW:
			ang = 0.36
			rad = 2.35 + (0.35 if a.big() else 0.0)
			hgt = 1.52
			look = at + Vector3(0.0, 1.18, 0.0) + fwd * 0.25
			fov = 41.0
			quick = 3.6
		Angler.STOW:
			ang = 2.2
			rad = 3.0
			quick = 3.0
	if _look == Vector3.INF or delta <= 0.0:
		_ang = ang
		_rad = rad
		_hgt = hgt
		_look = look
		_fov = fov
	else:
		var e := 1.0 - exp(-delta * quick)
		_ang = lerpf(_ang, ang, e)
		_rad = lerpf(_rad, rad, e)
		_hgt = lerpf(_hgt, hgt, e)
		_look = _look.lerp(look, 1.0 - exp(-delta * quick * 1.5))
		_fov = lerpf(_fov, fov, e)
	_in = move_toward(_in, 1.0 if first else 0.0, delta * 3.0)
	a.own = first
	# On their right hand: 0 in front, PI behind.
	var pos := at + fwd.rotated(Vector3.UP, -_ang) * _rad + Vector3(0.0, _hgt, 0.0)
	var to := _look
	var f := _fov
	if _in > 0.0:
		var k := _in * _in * (3.0 - 2.0 * _in)
		var eye := at + Vector3(0.0, EyeView.eye_height(a.rig), 0.0) + fwd * 0.05
		if a.state in [Angler.READY, Angler.DRAW]:
			to = to.lerp(at + fwd * 12.0 + Vector3(0.0, 0.2, 0.0), k)
		elif a.state in [Angler.LAND, Angler.SHOW]:
			to = to.lerp(fish + (Vector3.DOWN * 0.40 * float(a.what.get("long", 0.3)) if a.flat() or not a.big() else Vector3.ZERO), k)
		pos = pos.lerp(eye, k)
		f = lerpf(f, clampf(_fov + 9.0, 38.0, 64.0), k)
	cam.near = 0.03 if _in > 0.5 else 0.05
	cam.fov = f
	cam.position = pos
	# The strain comes back up the line.
	if Settings.shake and a.state in [Angler.FIGHT, Angler.HAUL]:
		var s := 0.010 * a.tension + 0.03 * a.strain
		cam.position += Vector3(sin(_t * 31.0), sin(_t * 37.0 + 1.0), 0.0) * s
	if (to - cam.position).length() > 0.05:
		cam.look_at(to, Vector3.UP)
	if a.rig != null:
		a.rig.own_view(_in > 0.6)
		var m := 0xFFFFF & ~(CharacterRig.arms_bit(0) | CharacterRig.arms_bit(1))
		if _in > 0.6:
			m = (m | CharacterRig.arms_bit(0)) & ~CharacterRig.body_bit(0)
		cam.cull_mask = m

# ---- fish at the top ----

func boiling() -> bool:
	return _boil_left > 0.0

func boil_at() -> Vector2:
	return _boil_at

## They come up now, `out` metres off and `round` to the right (a test, a film).
func boil_now(off: float, bearing: float, seconds: float = 16.0) -> void:
	var p := angler.stand() + angler._dir(bearing) * off
	_boil_at = Vector2(p.x, p.z)
	_boil_left = seconds
	Audio.ambient_sfx("fish_jump", Vector3(p.x, Terrain.SEA_LEVEL, p.z), 4.0, 0.1)
	Audio.ambient_sfx("gull_alarm", Vector3(p.x, 4.0, p.z), -4.0, 0.1)

func _boils(delta: float) -> void:
	if angler.dead:
		_boil_left = 0.0
	if _boil_left <= 0.0:
		angler.boil = []
		if angler.dead or still:
			return
		_boil_t -= delta
		if _boil_t <= 0.0 and not angler.busy():
			_boil_t = randf_range(BOIL_EVERY.x, BOIL_EVERY.y)
			boil_now(randf_range(11.0, 25.0), randf_range(-0.75, 0.75), randf_range(BOIL_FOR.x, BOIL_FOR.y))
		return
	_boil_left -= delta
	_boil_at += Vector2(sin(_t * 0.4), cos(_t * 0.33)) * 0.35 * delta
	angler.boil = [_boil_at]
	_boil_tick -= delta
	if _boil_tick <= 0.0:
		_boil_tick = randf_range(0.06, 0.16)
		var r := 2.3 * sqrt(randf())
		var w := randf() * TAU
		var at := Vector3(_boil_at.x + cos(w) * r, Terrain.SEA_LEVEL, _boil_at.y + sin(w) * r)
		at.y = SeaWaves.y(at)
		FX.ambient_plunge(get_parent(), at, randf_range(0.14, 0.36))
		if randf() < 0.3:
			Audio.ambient_sfx("fish_jump", at, -9.0, 0.3)
	_boil_jump -= delta
	if _boil_jump <= 0.0:
		_boil_jump = randf_range(0.5, 1.3)
		_jump()
		# And what's above them sees it.
		if wildlife != null and wildlife.birds != null and randf() < 0.55:
			for g: Gull in wildlife.birds.birds:
				if g.role == "diver" and g.mode == Gull.Mode.FLY and g.task == "orbit" and randf() < 0.5:
					g.plunge(Vector3(_boil_at.x + randf_range(-1.8, 1.8), Terrain.SEA_LEVEL, _boil_at.y + randf_range(-1.8, 1.8)))
					g.timer = 9.0
					break

func _jump() -> void:
	if _jumper == null:
		_jumper = MeshInstance3D.new()
		_jumper.mesh = Gull.parts_of("mackerel")["fish"]
		var m := Shoal.skin("mackerel")
		m.set_shader_parameter("alone", true)
		m.set_shader_parameter("under", 0.0)
		_jumper.material_override = m
		_jumper.scale = Vector3.ONE * 0.42
		add_child(_jumper)
	if _jumper.visible and _jump_v != Vector3.ZERO:
		return
	var w := randf() * TAU
	_jumper.visible = true
	_jumper.global_position = Vector3(_boil_at.x + cos(w) * 1.5 * randf(), Terrain.SEA_LEVEL, _boil_at.y + sin(w) * 1.5 * randf())
	_jump_v = Vector3(cos(w * 1.7) * 1.5, randf_range(2.6, 3.8), sin(w * 1.7) * 1.5)

func _jump_on(delta: float) -> void:
	if _jumper == null or not _jumper.visible:
		return
	_jump_v.y -= 9.8 * delta
	_jumper.global_position += _jump_v * delta
	var s := _jumper.scale
	_jumper.global_basis = Basis.looking_at(_jump_v.normalized(), Vector3.RIGHT if absf(_jump_v.normalized().y) > 0.95 else Vector3.UP).scaled(s)
	(_jumper.material_override as ShaderMaterial).set_shader_parameter("lone", Vector4(_t * 20.0, 1.0, 0.3, 1.0))
	if _jump_v.y < 0.0 and _jumper.global_position.y < SeaWaves.y(_jumper.global_position):
		FX.ambient_plunge(get_parent(), _jumper.global_position, 0.25)
		_jumper.visible = false
		_jump_v = Vector3.ZERO

# ---- the catch ----

func _on_landed(_what: Dictionary) -> void:
	landed_n += 1

func _on_kept(what: Dictionary) -> void:
	var id := String(what["id"])
	if FishData.is_fish(id):
		caught.append(what.duplicate())
		weight += float(what["kg"])
		if _box != null:
			lay(id, float(what["long"]))
	boxed.emit(what)

## The heaviest of them, or {}.
func heaviest() -> Dictionary:
	var best := {}
	for w: Dictionary in caught:
		if best.is_empty() or float(w["kg"]) > float(best["kg"]):
			best = w
	return best

const BOX := Vector3(0.86, 0.22, 0.52)

# An open fish box with ice in the bottom of it.
func _build_box(at: Vector3) -> void:
	_box = Node3D.new()
	_box.name = "CatchBox"
	add_child(_box)
	_box.global_position = at
	_box.rotation.y = 0.22
	var k := MeshKit.new()
	var c := Color(0.80, 0.42, 0.16)
	var t := 0.022
	k.box("paint", Vector3(BOX.x, t, BOX.z), Vector3(0.0, t * 0.5, 0.0), c.darkened(0.2))
	for s: float in [-1.0, 1.0]:
		k.bevelled("paint", Vector3(BOX.x, BOX.y, t), Vector3(0.0, BOX.y * 0.5, s * (BOX.z - t) * 0.5), c, Basis.IDENTITY, 0.005)
		k.bevelled("paint", Vector3(t, BOX.y, BOX.z), Vector3(s * (BOX.x - t) * 0.5, BOX.y * 0.5, 0.0), c, Basis.IDENTITY, 0.005)
		# The lip, and a hand-hole in each end.
		k.bevelled("paint", Vector3(BOX.x + 0.04, 0.028, 0.034), Vector3(0.0, BOX.y - 0.004, s * BOX.z * 0.5), c.darkened(0.1), Basis.IDENTITY, 0.008)
		k.bevelled("paint", Vector3(0.034, 0.028, BOX.z + 0.04), Vector3(s * BOX.x * 0.5, BOX.y - 0.004, 0.0), c.darkened(0.1), Basis.IDENTITY, 0.008)
		k.box("iron", Vector3(0.004, 0.045, 0.14), Vector3(s * (BOX.x * 0.5 + 0.001), BOX.y * 0.62, 0.0), Color(0.05, 0.04, 0.04))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 90:
		var p := Vector3(rng.randf_range(-0.40, 0.40), 0.035 + rng.randf() * 0.022, rng.randf_range(-0.23, 0.23))
		var r := rng.randf_range(0.014, 0.032)
		k.box("glass", Vector3(r, r * 0.8, r * 1.2), p, Color(0.86, 0.93, 0.96), Basis.from_euler(Vector3(rng.randf() * 3.0, rng.randf() * 3.0, rng.randf() * 3.0)))
	k.finish(_box)

## Lay one in the box (or, if it's too long for it, on the flags beside it).
func lay(id: String, long: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = Gull.parts_of(String(FishData.ALL[id]["model"]))["fish"]
	var m := Shoal.skin(String(FishData.ALL[id]["model"]))
	m.set_shader_parameter("alone", true)
	m.set_shader_parameter("under", 0.0)
	m.set_shader_parameter("lone", Vector4(randf() * TAU, 0.05, 0.05, 1.0))
	m.set_shader_parameter("bend", randf_range(-0.12, 0.12))
	mi.material_override = m
	_box.add_child(mi)
	var n := _in_box.size()
	var is_flat := id in ["plaice", "skate"]
	var yaw := PI * 0.5 + randf_range(-0.22, 0.22) + (PI if randf() < 0.4 else 0.0)
	var lie := Basis(Vector3.UP, yaw)
	if not is_flat:
		lie = lie * Basis(Vector3.BACK, PI * 0.5 * (1.0 if randf() < 0.5 else -1.0))
	mi.basis = lie.scaled(Vector3.ONE * long)
	if long < 0.80:
		var slack := maxf(0.0, BOX.x * 0.5 - 0.03 - long * 0.5)
		mi.position = Vector3(randf_range(-slack, slack), 0.075 + 0.016 * float(mini(n, 14)), randf_range(-0.13, 0.13))
	else:
		# On the stones in front of it.
		var beside := 0
		for f in _in_box:
			if f.position.z > BOX.z * 0.5:
				beside += 1
		mi.position = Vector3(randf_range(-0.12, 0.12), 0.05 * long + 0.01, BOX.z * 0.5 + 0.18 + 0.20 * float(beside % 4))
	_in_box.append(mi)
	if _in_box.size() > IN_BOX:
		_in_box.pop_front().queue_free()

func stop() -> void:
	stopped.emit()
