class_name Angler
extends Node3D
## Somebody fishing off a pier: the rod in their hands, the line, the float, and whatever
## takes it. The mechanics and what's seen of them are here; whoever's using it says
## whose figure holds the rod, reads the controls into `ctl` each frame, moves the camera
## and shows the words (FishingDay for the mini game, FishingSpot in the story).
##
## Hold to draw back and let go to cast, further the longer it's held; a ring on the water
## shows where. Wait. The float trembles, and then it goes under: strike. Then wind, and
## let it run when it runs (the line takes only so much), and lean the rod against the way
## it's going to tire it. Something will take a slack line off the hook, too.

signal said(text: String)
## It's in their hands: {"id", "kg", "long", "rec"} (rec: "new", "best" or "").
signal landed(what: Dictionary)
## And then into the box, or back over the side.
signal kept(what: Dictionary)
signal returned(what: Dictionary)
signal lost(why: String)

enum { READY, DRAW, FLY, WAIT, BITE, FIGHT, LAND, SHOW, STOW, HAUL }

const SEA := Terrain.SEA_LEVEL
## How far a cast goes, tapped and held.
const CAST := Vector2(6.5, 30.0)
const DRAW_TIME := 1.15
const TURN_MOST := 0.95
const ROD := 3.0
const BUTT := 0.52
## Where it stands by itself, while they've both hands full: its grip, and how it leans.
const STOOD := Vector3(-0.47, 0.53, -0.14)
const STOOD_LEAN := Vector3(0.12, 0.98, 0.13)
const REEL := 2.6
## All the line there is on the reel.
const SPOOL := 48.0
## Nearer than this and it comes up.
const AT_WALL := 3.8
## Over the breaking strain for this long, and it breaks.
const SNAP_TIME := 0.85
const SLACK_TIME := 1.6
const FLOAT_TALL := 0.36
## Long fish are held in both hands; and a flat one longer than this would be on the ground.
const TWO_HANDS := 0.78
const SHOWN := 1.40
const SEAL_CHANCE := 0.10
const SEAL_TIME := 9.0

## Whose hands. `body` is turned to face the water; `rig` is posed.
var body: Node3D
var rig: CharacterRig
## The way out to sea from here (yaw), and how far round from it they're facing.
var seaward := PI
var turn := 0.0
## {"fire": held, "hit": pressed now, "back": pressed now, "lean": -1 to 1, "turn": radians}
var ctl := {}

var state := READY
var bait := 0
## How late in the day it is (0 to 1): what comes in with the dark (FishData.pick).
var late := 0.0
var luck := 0.0
## Where fish are feeding at the top: [Vector2, how long it lasts] or empty.
var boil: Array = []
## Nothing will bite (the fog's in).
var dead := false
## Seals about, that may want what's on the line.
var seals := true
## Seen through their own eyes: the rod's held a bit to the side, so there's something to
## see past it, and what's caught is held out where it can be looked at.
var own := false
var rng := RandomNumberGenerator.new()

var power := 0.0
var out := 0.0
var tension := 0.0
var strain := 0.0
var what := {}
## What's left in it, 1 to 0.
var wind := 1.0
## Which way it's running: -1, 0, 1 (across the view, + to the right).
var side := 0
var seal_t := -1.0

var _t := 0.0
var _st := 0.0
var _slack := 0.0
var _mode := ""
var _mode_t := 0.0
var _surges := 0
var _brg := 0.0
var _brg_v := 0.0
var _deep := 0.8
var _fish_at := Vector3.ZERO
var _fish_v := Vector3.ZERO
var _was_at := Vector3.ZERO
var _float_at := Vector3.ZERO
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _dip := 0.0
var _dip_v := 0.0
var _tilt := 0.0
var _bite_t := 4.0
var _nibbles := 0
var _nib_t := 0.0
var _win := 0.0
var _coming := ""
var _coming_kg := 0.0
var _leap := -1.0
var _leap_h := 0.0
var _tick := 0.0
var _wake := 0.0
var _drag := 0.0
var _crank := 0.0
var _snapped := false
var _let_go := false
var _haul_t := 0.0
var _flap := 0.0
var _flap_t := 0.0
var _shown_t := 0.0

# How the rod's held: where the left hand is (in the body's own space), how far it's
# raised, how far across; and how it's loaded and quivering.
var _grip := Vector3(0.02, 1.06, -0.40)
var _pitch := 0.84
var _across := 0.0
var _load := 0.0
var _load_v := 0.0
var _lean_back := 0.0
var _grip_w := 1.0
var _down := 0.0
var tip := Vector3.ZERO

var _rod: MeshInstance3D
var _rod_mesh := ImmediateMesh.new()
var _line: MeshInstance3D
var _line_mesh := ImmediateMesh.new()
var _reel: Node3D
var _handle: Node3D
var _float: Node3D
var _fish: MeshInstance3D
var _fish_mat: ShaderMaterial
var _junk: Node3D
var _mark: MeshInstance3D
var _mark_mat: ShaderMaterial
var _seal: MeshInstance3D

func _ready() -> void:
	name = "Angler"
	rng.randomize()
	top_level = true
	global_transform = Transform3D.IDENTITY
	_build()

# ---- the numbers of it ----

func forward() -> Vector3:
	return Vector3(-sin(seaward), 0.0, -cos(seaward))

func _dir(a: float) -> Vector3:
	# (Positive to the right as they look out.)
	return forward().rotated(Vector3.UP, -a)

## Where they're standing.
func stand() -> Vector3:
	return body.global_position if body != null else global_position

func fish_point() -> Vector3:
	return _fish_at

func float_point() -> Vector3:
	return _float_at

## What the camera should be looking at.
func focus() -> Vector3:
	match state:
		DRAW:
			return _landing()
		FLY, WAIT, BITE:
			return _float_at
		FIGHT, HAUL:
			return _fish_at
	return stand() + _dir(turn) * 14.0 + Vector3(0.0, -0.6, 0.0)

func line_out() -> float:
	return out

func busy() -> bool:
	return state in [FIGHT, LAND, SHOW, STOW, HAUL]

## How far the cast that's being drawn would go.
func out_to() -> float:
	return lerpf(CAST.x, CAST.y, power)

func _landing() -> Vector3:
	var p := stand() + _dir(turn) * lerpf(CAST.x, CAST.y, power)
	return Vector3(p.x, SeaWaves.y(p), p.z)

# ---- every frame ----

func step(delta: float) -> void:
	_t += delta
	_st += delta
	var fire := bool(ctl.get("fire", false))
	var hit := bool(ctl.get("hit", false))
	var back := bool(ctl.get("back", false))
	if state in [READY, DRAW]:
		turn = clampf(turn + float(ctl.get("turn", 0.0)), -TURN_MOST, TURN_MOST)
	match state:
		READY:
			tension = move_toward(tension, 0.0, delta * 3.0)
			if hit:
				_go(DRAW)
				power = 0.0
				Audio.sfx("swing", stand() + Vector3(0.0, 1.5, 0.0), -16.0, 0.1)
		DRAW:
			if fire:
				power = minf(1.0, _st / DRAW_TIME)
			elif back:
				_go(READY)
			else:
				_cast()
			if back and state == DRAW:
				power = 0.0
				_go(READY)
		FLY:
			_flying(delta)
		WAIT:
			_waiting(delta, fire, hit)
		BITE:
			_biting(delta, hit)
		FIGHT:
			_fighting(delta, fire)
		LAND:
			_landing_it(delta)
		SHOW:
			_showing(delta, hit, back)
		STOW:
			if _st > 0.55:
				_put_down()
				_go(READY)
		HAUL:
			_hauling(delta, fire, back)
	_run_seal(delta)
	_hold_rod(delta)
	_draw_rod()
	_place_float(delta)
	_draw_line()
	_draw_fish(delta)
	_draw_mark()

func _go(s: int) -> void:
	state = s
	_st = 0.0

func _cast() -> void:
	power = clampf(power, 0.0, 1.0)
	_from = tip
	_to = _landing()
	_float_at = _from
	Audio.sfx("cast", stand() + Vector3(0.0, 1.6, 0.0), -3.0, 0.06)
	_go(FLY)

func _flying(delta: float) -> void:
	# (The rod comes over first; the float leaves it as it passes the top.)
	var t := (_st - 0.13) / _fly_time()
	if t <= 0.0:
		_float_at = tip
		_from = tip
		return
	if t < 1.0:
		_to.y = SeaWaves.y(_to)
		_float_at = _from.lerp(_to, t) + Vector3.UP * (1.6 + _from.distance_to(_to) * 0.13) * 4.0 * t * (1.0 - t)
		return
	_float_at = _to
	out = Vector2(_to.x - stand().x, _to.z - stand().z).length()
	FX.ripple(get_parent(), Vector3(_to.x, SEA, _to.z), 0.9)
	FX.ambient_plunge(get_parent(), _to, 0.22)
	Audio.sfx("plop", _to, 3.0, 0.08)
	_dip = -0.5
	_dip_v = 0.0
	_next_bite(true)
	_go(WAIT)

func _fly_time() -> float:
	return 0.55 + _from.distance_to(_to) * 0.026

# How long till something looks at it, and what it'll be.
func _next_bite(fresh: bool) -> void:
	_bite_t = rng.randf_range(2.2, 7.0) if fresh else rng.randf_range(2.5, 6.0)
	if in_boil():
		_bite_t = rng.randf_range(0.6, 1.8)
	_nibbles = 0 if in_boil() else rng.randi_range(0, 2)
	_nib_t = 0.0
	_coming = ""

## Whether the float's in among the fish that are feeding at the top.
func in_boil() -> bool:
	return not boil.is_empty() and Vector2(_float_at.x, _float_at.z).distance_to(boil[0]) < 3.0

func _waiting(delta: float, fire: bool, hit: bool) -> void:
	tension = move_toward(tension, 0.10 if fire else 0.04, delta)
	var drift := Vector3(sin(_t * 0.31), 0.0, cos(_t * 0.23)) * 0.05 * delta
	_float_at += drift
	if fire and _st > 0.25 and _nib_t <= 0.0:
		# Winding in, a bit at a time: the line comes back, and feathers look alive.
		var to := stand() - _float_at
		to.y = 0.0
		_float_at += to.normalized() * 1.5 * delta
		_tilt = move_toward(_tilt, 0.6, delta * 2.0)
		_wind_on(delta, 0.8)
		if to.length() < 4.2:
			_go(READY)
			said.emit("")
			return
	else:
		_tilt = move_toward(_tilt, 0.0, delta * 1.5)
	out = Vector2(_float_at.x - stand().x, _float_at.z - stand().z).length()
	if dead:
		return
	if _nib_t > 0.0:
		# Something has its nose to it.
		_nib_t -= delta
		if hit:
			Audio.sfx("reel", stand(), -4.0, 0.1)
			lost.emit("early")
			_next_bite(false)
			_bite_t += 1.5
			return
		if _nib_t <= 0.0:
			if _nibbles > 0:
				_nibble()
			else:
				_take()
		return
	_bite_t -= delta * (1.9 if fire and bait == 0 else (0.45 if fire else 1.0)) * (1.0 + 0.35 * luck)
	if _bite_t <= 0.0:
		_coming = FishData.pick(bait, out, late, in_boil(), rng)
		_coming_kg = FishData.weigh(_coming, 0.35 * luck + (0.3 if in_boil() else 0.0), rng)
		if _nibbles > 0:
			_nibble()
		else:
			_take()

func _nibble() -> void:
	_nibbles -= 1
	_dip_v -= 0.9 + 0.5 * rng.randf()
	_load_v += 1.6
	_nib_t = rng.randf_range(0.45, 1.05)
	FX.ripple(get_parent(), Vector3(_float_at.x, SEA, _float_at.z), 0.28)
	Audio.sfx("plop", _float_at, -13.0, 0.3)

func _take() -> void:
	_nib_t = 0.0
	_win = float(FishData.about(_coming).get("win", 1.3))
	FX.ripple(get_parent(), Vector3(_float_at.x, SEA, _float_at.z), 0.7)
	Audio.sfx("plop", _float_at, 4.0, 0.05)
	Feel.rumble(0.25, 0.1, 0.12)
	_load_v += 4.0
	_go(BITE)

func _biting(delta: float, hit: bool) -> void:
	_win -= delta
	tension = move_toward(tension, 0.35, delta * 4.0)
	_tick -= delta
	if _tick <= 0.0:
		_tick = 0.24
		_load_v += 2.0
	if hit:
		_strike()
	elif _win <= 0.0:
		lost.emit("late")
		_dip_v = 1.4
		_next_bite(false)
		_go(WAIT)

func _strike() -> void:
	hook(_coming, _coming_kg)

## On the hook: a fish of this kind and weight (a test or a trailer may ask for one).
func hook(id: String, kg: float) -> void:
	what = {"id": id, "kg": kg, "long": FishData.length(id, kg)}
	wind = 1.0
	strain = 0.0
	_slack = 0.0
	_surges = 0
	_leap = -1.0
	_brg = turn
	_brg_v = 0.0
	if out < AT_WALL + 2.0:
		out = AT_WALL + 2.0
	_deep = 0.9
	_fish_at = _under(out, _brg, _deep)
	_was_at = _fish_at
	seal_t = -1.0
	tension = 0.5
	_load_v += 7.0
	_wear(id)
	Audio.sfx("swing", stand() + Vector3(0.0, 1.6, 0.0), -4.0, 0.1)
	Audio.sfx("splash", _float_at, -4.0, 0.1)
	FX.ambient_plunge(get_parent(), _float_at, 0.35)
	Feel.rumble(0.5, 0.35, 0.2)
	if not FishData.is_fish(id):
		_mode = "dead"
		_mode_t = 99.0
	else:
		_run()
		if seals and kg > 0.5 and kg < 7.0 and rng.randf() < SEAL_CHANCE:
			seal_t = SEAL_TIME + 2.5
	_go(FIGHT)

func _under(o: float, b: float, deep: float) -> Vector3:
	var p := stand() + _dir(b) * o
	return Vector3(p.x, SeaWaves.y(p) - deep, p.z)

# Where the line goes into the water.
func _enters() -> Vector3:
	var p := _fish_at.lerp(Vector3(tip.x, _fish_at.y, tip.z), clampf(_deep * 0.05, 0.0, 0.4))
	return Vector3(p.x, SeaWaves.y(p), p.z)

func _run() -> void:
	_mode = "run"
	var f := FishData.about(String(what["id"]))
	_mode_t = float(f["run"]) * rng.randf_range(0.7, 1.3)
	side = 1 if rng.randf() < 0.5 else -1
	# (Not round behind the pier.)
	if _brg > 0.55:
		side = -1
	elif _brg < -0.55:
		side = 1

## How hard it can pull, fresh (0 to about 1.1).
func strength() -> float:
	var f := FishData.about(String(what.get("id", "")))
	if not f.has("pull"):
		return 0.16
	var k: Vector2 = f["kg"]
	return float(f["pull"]) * (0.68 + 0.5 * sqrt(clampf((float(what["kg"]) - k.x) / (k.y - k.x), 0.0, 1.0)))

func _stamina() -> float:
	var f := FishData.about(String(what.get("id", "")))
	if not f.has("wind"):
		return 1.0
	var k: Vector2 = f["kg"]
	return float(f["wind"]) * (0.75 + 0.9 * clampf((float(what["kg"]) - k.x) / (k.y - k.x), 0.0, 1.0))

func _fighting(delta: float, fire: bool) -> void:
	var f := FishData.about(String(what["id"]))
	var lean := clampf(float(ctl.get("lean", 0.0)), -1.0, 1.0)
	_mode_t -= delta
	if _mode_t <= 0.0:
		_next_mode(f)
	var tired := lerpf(0.40, 1.0, clampf(wind * 1.25, 0.0, 1.0))
	if wind <= 0.0:
		tired = 0.18
	if seal_t > 0.0 and seal_t < SEAL_TIME:
		tired = maxf(tired, 0.75)
	var pull := strength() * tired
	match _mode:
		"rest":
			pull *= 0.38
		"shake":
			pull *= 0.62 + 0.42 * sin(_t * 21.0)
		"dead":
			pull *= 0.8 + 0.2 * sin(_t * 2.0)
		"leap":
			pull *= 0.55
	var going := side if _mode == "run" else 0
	var against := -lean * float(going)
	# The line: winding tightens it, and so does holding the rod against the run.
	var want := pull * 0.62
	if fire:
		want = 0.30 + pull * 1.02 + (0.20 if _mode == "run" else 0.0) + (0.28 if _mode == "leap" else 0.0)
	want += 0.12 * maxf(against, 0.0) * minf(1.0, pull * 1.6) - 0.08 * maxf(-against, 0.0)
	tension = move_toward(tension, maxf(want, 0.0), delta * (2.3 if want > tension else 3.4))
	strain = clampf(strain + (delta / SNAP_TIME * clampf(tension, 1.0, 1.35) if tension > 1.0 else -delta * 1.4), 0.0, 1.0)
	if strain >= 1.0:
		_snap("snap")
		return
	_slack = _slack + delta if tension < 0.075 and FishData.is_fish(String(what["id"])) else maxf(0.0, _slack - delta * 2.0)
	if _slack > SLACK_TIME:
		_off("slack")
		return
	# How far out it is.
	if fire:
		out -= REEL * (1.0 - 0.72 * clampf(pull, 0.0, 1.0)) * (0.22 if _mode == "run" else 1.0) * delta
		_wind_on(delta, 1.0 - 0.5 * clampf(tension, 0.0, 1.0))
	elif _mode == "run":
		out += (1.0 + 3.6 * pull) * (1.0 - 0.3 * maxf(against, 0.0)) * delta
		_drag -= delta
		if _drag <= 0.0:
			_drag = 0.5
			Audio.sfx("drag", stand() + Vector3(0.0, 1.2, 0.0), -9.0 + 8.0 * pull, 0.05)
			Feel.rumble(0.12 + 0.3 * pull, 0.1 * pull, 0.4)
	if out > SPOOL:
		_snap("spool")
		return
	# Along the coast.
	var fast := float(going) * (1.4 + 3.0 * pull) / maxf(out, 5.0)
	if _mode != "run":
		fast = -(_brg - turn) * 0.35 + 0.10 * sin(_t * 1.3)
	fast -= maxf(against, 0.0) * float(going) * 0.9 / maxf(out, 5.0)
	_brg_v = lerpf(_brg_v, fast, 1.0 - exp(-delta * 3.5))
	_brg = clampf(_brg + _brg_v * delta, -1.05, 1.05)
	turn = lerpf(turn, clampf(_brg * 0.85, -TURN_MOST, TURN_MOST), 1.0 - exp(-delta * 2.2))
	wind = maxf(0.0, wind - delta * (0.22 + 0.95 * tension) * (1.0 + 0.9 * maxf(against, 0.0)) / _stamina())
	# Up as it tires, down as it runs, and right out of it now and then.
	var deep := 1.15 if _mode == "run" else lerpf(0.22, 0.75, wind)
	if String(what["id"]) in ["conger", "ling", "skate", "plaice"]:
		deep += 0.35 * wind
	_deep = lerpf(_deep, deep, 1.0 - exp(-delta * 1.6))
	_was_at = _fish_at
	_fish_at = _under(out, _brg, _deep)
	if _mode == "leap":
		_leap += delta
		var k := _leap / 0.85
		if k >= 1.0:
			_mode = "rest"
			_mode_t = 0.7
			_leap = -1.0
			_break_water(0.55)
		else:
			_fish_at.y = SeaWaves.y(_fish_at) + _leap_h * 4.0 * k * (1.0 - k)
	_fish_v = _fish_v.lerp((_fish_at - _was_at) / maxf(delta, 0.001), 1.0 - exp(-delta * 8.0))
	# The line cuts a track through the water after it.
	_wake -= delta
	if _wake <= 0.0 and _mode != "leap":
		_wake = 0.24 if _mode == "run" else 0.5
		var at := _enters()
		FX.ripple(get_parent(), Vector3(at.x, SEA, at.z), (0.34 + 0.75 * pull) if _mode == "run" else 0.3)
		if _mode == "run":
			FX.ambient_plunge(get_parent(), at, 0.05 + 0.13 * pull)
	# At the top it shows: water thrown about.
	_tick -= delta
	if _tick <= 0.0 and _deep < 0.5 and _mode != "leap":
		_tick = rng.randf_range(0.25, 0.7)
		FX.ripple(get_parent(), Vector3(_fish_at.x, SEA, _fish_at.z), 0.5 + float(what["long"]) * 0.6)
		if _mode != "rest" or rng.randf() < 0.35:
			_break_water(0.16 + 0.28 * clampf(float(what["long"]), 0.0, 1.2))
	if strain > 0.25:
		_flap_t -= delta
		if _flap_t <= 0.0:
			_flap_t = 0.42
			Audio.sfx("creak", stand() + Vector3(0.0, 1.3, 0.0), -10.0 + 10.0 * strain, 0.05)
	if out <= AT_WALL:
		if wind > 0.28 and _surges < 2 and FishData.is_fish(String(what["id"])) and strength() > 0.33:
			# It's seen the wall.
			_surges += 1
			_run()
			_mode_t = 1.1
			out = AT_WALL + 0.1
			_break_water(0.5)
			said.emit("It's seen the pier!")
		else:
			_land()

func _next_mode(f: Dictionary) -> void:
	var r := rng.randf()
	if _mode == "run":
		_mode = "rest" if r < 0.68 else "shake"
		_mode_t = rng.randf_range(0.9, 2.1) if _mode == "rest" else rng.randf_range(0.6, 1.2)
	elif r < float(f.get("leap", 0.0)) * 0.75 and out > 6.0 and wind > 0.12:
		_mode = "leap"
		_mode_t = 5.0
		_leap = 0.0
		_leap_h = 0.55 + 0.55 * float(what["long"])
		_break_water(0.5)
		Audio.sfx("fish_flap", _fish_at, 0.0, 0.1)
	elif r < 0.25 + 0.45 * float(f.get("shake", 0.3)) and _mode == "rest":
		_mode = "shake"
		_mode_t = rng.randf_range(0.5, 1.1)
	else:
		_run()
		_mode_t *= 0.55 + 0.45 * wind

func _break_water(size: float) -> void:
	var at := Vector3(_fish_at.x, SeaWaves.y(_fish_at), _fish_at.z)
	FX.ambient_plunge(get_parent(), at, size)
	Audio.sfx("splash", at, -10.0 + 8.0 * size, 0.2)

func _wind_on(delta: float, rate: float) -> void:
	var was := _crank
	_crank += delta * 9.0 * rate
	if floorf(was / TAU) != floorf(_crank / TAU):
		Audio.sfx("reel", stand() + Vector3(0.0, 1.2, 0.0), -11.0, 0.05)

func _snap(why: String) -> void:
	Audio.sfx("line_snap", stand() + Vector3(0.0, 1.6, 0.0), 2.0, 0.05)
	Feel.shake(0.12)
	Feel.rumble(0.7, 0.8, 0.15)
	_snapped = true
	_load_v -= 14.0
	_off(why)

func _off(why: String) -> void:
	_break_water(0.4)
	_undress()
	what = {}
	side = 0
	strain = 0.0
	seal_t = -1.0
	tension = 0.0
	lost.emit(why)
	_go(READY)

# ---- up the wall and into their hands ----

func _land() -> void:
	side = 0
	strain = 0.0
	_was_at = _fish_at
	what["seal"] = seal_t > 0.0
	seal_t = -1.0
	_break_water(0.6)
	Audio.sfx("swing", stand(), -6.0, 0.1)
	_go(LAND)

const LAND_TIME := 0.95

func _landing_it(delta: float) -> void:
	tension = move_toward(tension, 0.42 + 0.3 * strength(), delta * 3.0)
	turn = lerpf(turn, 0.0, 1.0 - exp(-delta * 3.0))
	var k := clampf(_st / LAND_TIME, 0.0, 1.0)
	var to := _hand_point()
	var e := smoothstep(0.0, 1.0, k)
	_fish_at = _was_at.lerp(to, e)
	_fish_at.y = lerpf(_was_at.y, to.y, smoothstep(0.0, 0.8, k)) + 0.25 * sin(PI * k)
	_tick -= delta
	if _tick <= 0.0:
		_tick = 0.07
		FX.ripple(get_parent(), Vector3(_fish_at.x, SEA, _fish_at.z), 0.25)
	if k >= 1.0:
		_go(SHOW)
		what["rec"] = FishData.record(String(what["id"]), float(what["kg"]))
		_flap = 1.0
		_flap_t = 0.0
		Audio.sfx("fish_flap", to, 1.0, 0.1)
		landed.emit(what)

func big() -> bool:
	return float(what.get("long", 0.0)) > TWO_HANDS

func flat() -> bool:
	return String(what.get("id", "")) in ["plaice", "skate"]

# Where it's held up, in the body's own space.
func _hand_point() -> Vector3:
	var b := body.global_transform.orthonormalized() if body != null else Transform3D.IDENTITY
	if own:
		return b * (Vector3(0.0, 1.30, -0.60) if flat() and big() else (Vector3(0.0, 1.06, -0.62) if big() else Vector3(0.12, 1.42, -0.50)))
	if big():
		return b * (Vector3(0.0, 1.26, -0.42) if flat() else Vector3(0.0, 1.10, -0.44))
	return b * Vector3(0.40, 1.44, -0.40)

func _showing(delta: float, hit: bool, back: bool) -> void:
	tension = move_toward(tension, 0.0, delta * 2.0)
	turn = lerpf(turn, 0.0, 1.0 - exp(-delta * 5.0))
	_fish_at = _hand_point()
	_flap_t -= delta
	if _flap_t <= 0.0:
		_flap_t = rng.randf_range(0.5, 1.7)
		_flap = 1.0
		if _st < 5.0:
			Audio.sfx("fish_flap", _fish_at, -9.0, 0.15)
	_flap = maxf(0.0, _flap - delta * 1.7)
	if _st < 0.55:
		return
	if hit:
		kept.emit(what)
		Audio.sfx("thunk", stand(), -8.0, 0.2)
		luck = maxf(0.0, luck - 0.25)
		_go(STOW)
		_undress()
	elif back:
		returned.emit(what)
		luck = minf(1.0, luck + 0.5)
		_throw_back()
		_go(STOW)

func _throw_back() -> void:
	var at := stand() + _dir(0.35) * 3.4
	at.y = SEA
	_undress()
	get_tree().create_timer(0.35).timeout.connect(func() -> void:
		if is_inside_tree():
			FX.ambient_plunge(get_parent(), at, 0.5)
			Audio.sfx("splash", at, -3.0, 0.1))

func _put_down() -> void:
	what = {}
	side = 0

# ---- something else has it ----

## The float goes out to sea by itself, and under, without a ring. (The end of the day:
## FishingDay says when the light comes round, and it lets go.)
func haul() -> void:
	what = {"id": "it", "kg": 0.0, "long": 0.0}
	_haul_t = 0.0
	_let_go = false
	_fish_at = _float_at
	_brg = turn
	out = maxf(out, 8.0)
	strain = 0.0
	Audio.sfx("sting_deep", Vector3.INF, -4.0, 0.0)
	Feel.rumble(0.4, 0.2, 0.6)
	_go(HAUL)

func hauled() -> float:
	return _haul_t

func _hauling(delta: float, fire: bool, back: bool) -> void:
	_haul_t += delta
	var k := smoothstep(0.0, 3.0, _haul_t)
	tension = move_toward(tension, lerpf(0.35, 0.97, k) + (0.04 if fire else 0.0), delta * 1.2)
	strain = move_toward(strain, 0.55 if fire else 0.25, delta * 0.5)
	out = minf(SPOOL - 1.0, out + lerpf(0.5, 4.2, k) * (0.45 if fire else 1.0) * delta)
	_brg = lerpf(_brg, 0.0, 1.0 - exp(-delta * 0.4))
	turn = lerpf(turn, _brg, 1.0 - exp(-delta * 1.5))
	_deep = lerpf(_deep, 2.2, 1.0 - exp(-delta * 0.9))
	_fish_at = _under(out, _brg, _deep)
	_drag -= delta
	if _drag <= 0.0:
		_drag = 0.5
		Audio.sfx("drag", stand() + Vector3(0.0, 1.2, 0.0), -8.0 + 8.0 * k, 0.03)
		Feel.rumble(0.2 + 0.4 * k, 0.2 * k, 0.45)
	_tick -= delta
	if _tick <= 0.0:
		_tick = 0.55
		Audio.sfx("creak", stand() + Vector3(0.0, 1.3, 0.0), -5.0 + 7.0 * k, 0.05)
	if back:
		let_go("cut")

## It has let go, or been let go of ("light", "cut").
func let_go(why: String) -> void:
	if state != HAUL:
		return
	what = {}
	strain = 0.0
	tension = 0.0
	_load_v -= 11.0
	if why == "cut":
		_snapped = true
		Audio.sfx("line_snap", stand() + Vector3(0.0, 1.4, 0.0), 0.0, 0.05)
	# They were leaning on it with everything they had.
	if rig != null:
		rig.shot("stagger_back")
	lost.emit(why)
	_go(READY)

# ---- a seal that wants it ----

func _run_seal(delta: float) -> void:
	if state != FIGHT or seal_t <= 0.0:
		if _seal != null and _seal.visible:
			_seal.visible = false
		return
	var was := seal_t
	seal_t -= delta
	if was > SEAL_TIME and seal_t <= SEAL_TIME:
		said.emit("A seal's after it. Get it in!")
		Audio.sfx("seal", _fish_at, 2.0, 0.1)
	if seal_t > SEAL_TIME:
		return
	if _seal == null:
		_seal = MeshInstance3D.new()
		_seal.mesh = Gull.parts_of("seal")["bob"]
		add_child(_seal)
	_seal.visible = true
	var k := clampf(seal_t / SEAL_TIME, 0.0, 1.0)
	var behind := (_fish_at - stand()) * Vector3(1.0, 0.0, 1.0)
	var at := _fish_at + behind.normalized() * (0.7 + 7.5 * k) + behind.normalized().cross(Vector3.UP) * sin(_t * 1.1) * 1.6 * k
	at.y = SeaWaves.y(at) - 0.04 + 0.05 * sin(_t * 2.6)
	_seal.global_position = at
	var to := _fish_at - at
	_seal.rotation = Vector3(0.0, atan2(to.x, to.z), 0.06 * sin(_t * 3.0))
	if fmod(_t, 0.5) < delta:
		FX.ripple(get_parent(), Vector3(at.x, SEA, at.z), 0.55)
	if seal_t <= 0.0:
		_seal.visible = false
		_break_water(1.0)
		Audio.sfx("seal", _fish_at, 4.0, 0.1)
		_off("seal")

# ---- the rod, held ----

func _hold_rod(delta: float) -> void:
	var grip := Vector3(0.02, 1.06, -0.40)
	var pitch := 0.80
	var across := 0.0
	var quick := 6.0
	var lean := clampf(float(ctl.get("lean", 0.0)), -1.0, 1.0)
	var back := 0.0
	var laid := 0.0
	match state:
		DRAW:
			var k := smoothstep(0.0, 0.5, _st)
			grip = Vector3(0.20, 1.06, -0.40).lerp(Vector3(0.24, 1.44, -0.12), k)
			pitch = lerpf(0.80, 1.90 + 0.10 * power, k)
			across = 0.35 * k
			back = 0.10 * k
			quick = 11.0
		FLY:
			var k := smoothstep(0.0, 0.17, _st)
			grip = Vector3(0.24, 1.44, -0.12).lerp(Vector3(0.05, 1.28, -0.56), k)
			pitch = lerpf(2.0, 0.36, k) if _st < 0.4 else 0.55
			across = 0.35 * (1.0 - k)
			back = -0.16 * k * (1.0 - smoothstep(0.4, 0.9, _st))
			quick = 26.0 if _st < 0.3 else 5.0
		WAIT, BITE:
			grip = Vector3(0.03, 1.03, -0.38)
			pitch = 0.56
		FIGHT:
			var h := clampf(tension, 0.0, 1.1)
			grip = Vector3(0.02 + 0.05 * lean, 1.10 + 0.05 * h, -0.36)
			pitch = 1.12 - 0.30 * h
			across = lean * 0.75
			back = 0.05 + 0.26 * h
			quick = 7.0
		HAUL:
			grip = Vector3(0.02, 1.08, -0.52)
			pitch = 0.42 + 0.05 * sin(_t * 9.0)
			back = 0.40
			quick = 5.0
		LAND:
			# (A big one wants both hands: the rod's brought to their left, to be stood there.)
			grip = Vector3(-0.42, 1.14, -0.22) if big() else Vector3(-0.10, 1.20, -0.34)
			pitch = 1.44 if big() else 1.38
			back = 0.16
			quick = 5.0
		SHOW, STOW:
			if state == SHOW and big():
				laid = 1.0
			grip = Vector3(-0.36, 1.02, -0.16)
			pitch = 1.50
			across = -0.05
			quick = 7.0
	if own and not state in [LAND, SHOW, STOW]:
		grip.x += 0.17
		across += 0.13
	var e := 1.0 - exp(-delta * quick)
	_grip = _grip.lerp(grip, e)
	_pitch = lerpf(_pitch, pitch, e)
	_across = lerpf(_across, across, e)
	_down = move_toward(_down, laid, delta * 4.0)
	_lean_back = lerpf(_lean_back, back, 1.0 - exp(-delta * 6.0))
	# The tip's a spring: it bends to the pull, and quivers when it's let go.
	var want := clampf(tension, 0.0, 1.15)
	if state == FLY and _st < 0.3:
		want = -0.55 * (1.0 - _st / 0.3)
	elif state == DRAW:
		want = -0.10
	var a := (want - _load) * 210.0 - _load_v * 9.0
	_load_v += a * delta
	_load = clampf(_load + _load_v * delta, -0.8, 1.3)
	if body != null:
		body.global_rotation.y = seaward - turn
	if rig == null:
		return
	rig.locomote(0.0)
	rig.layer("spine", Vector3(-_lean_back * 0.6, 0.0, 0.0))
	rig.layer("chest", Vector3(-_lean_back * 0.4, -_across * 0.35, 0.0))
	rig.look_at_point(focus() if not state in [SHOW, STOW] else stand() + _dir(0.0) * 3.0 + Vector3(0.0, 1.3, 0.0), 0.8)
	_hands()

func _frame() -> Array:
	# The rod's own: [the left hand's place, along it, its upper side, to its right].
	var b := body.global_transform.orthonormalized() if body != null else Transform3D.IDENTITY
	var right := b.basis.x
	var fwd := -b.basis.z
	var along := (fwd * cos(_pitch) + Vector3.UP * sin(_pitch)).normalized()
	along = (along + right * _across * 0.8).normalized()
	var up := right.cross(along).normalized()
	var at := b * _grip
	if _down > 0.0:
		# Stood on its butt on the flags, leaning on their left shoulder.
		var stood := smoothstep(0.0, 1.0, _down)
		at = at.lerp(b * STOOD, stood)
		along = along.slerp((b.basis * STOOD_LEAN).normalized(), stood).normalized()
		up = right.cross(along).normalized()
	return [at, along, up, along.cross(up).normalized()]

func _hands() -> void:
	var f := _frame()
	var at: Vector3 = f[0]
	var along: Vector3 = f[1]
	var up: Vector3 = f[2]
	var b := body.global_transform.orthonormalized() if body != null else Transform3D.IDENTITY
	var right := b.basis.x
	var over := along.cross(right).normalized()
	if state in [SHOW] and big():
		# Both under it.
		var l := float(what["long"])
		var p := _hand_point()
		var w := clampf(l * 0.24, 0.17, 0.30)
		var fwd := -b.basis.z
		if flat():
			# By the edges of its wings, either side of its nose.
			for s: float in [-1.0, 1.0]:
				rig.hold("L" if s < 0.0 else "R", p + right * s * 0.21 * minf(l, SHOWN) + Vector3.DOWN * 0.20 * minf(l, SHOWN), (fwd - right * s * 0.5).normalized(), -right * s, Vector3.DOWN + right * s * 0.8, 1.0)
			return
		rig.hold("L", p - right * w + Vector3.DOWN * 0.05, (fwd + right * 0.35).normalized(), Vector3.UP, Vector3.DOWN - right * 0.7, 0.75)
		rig.hold("R", p + right * w + Vector3.DOWN * 0.05, (fwd - right * 0.35).normalized(), Vector3.UP, Vector3.DOWN + right * 0.7, 0.75)
		return
	rig.hold("L", at, over, right, Vector3.DOWN - right * 0.55, 1.45)
	if state == SHOW or (state == LAND and _st > LAND_TIME * 0.75):
		var p := _hand_point()
		rig.hold("R", p + Vector3.UP * 0.015, (-right * 0.6 - b.basis.z * 0.8).normalized(), Vector3.DOWN, Vector3.DOWN + right * 0.8, 1.3, 1.0 if state == SHOW else 0.7)
		return
	var winding: bool = bool(ctl.get("fire", false)) and state in [WAIT, FIGHT, HAUL]
	_grip_w = move_toward(_grip_w, 1.0 if winding else 0.0, get_physics_process_delta_time() * 7.0)
	var butt := at - along * 0.33
	var crank := _handle.global_position if _handle != null and _handle.is_inside_tree() else butt
	rig.hold("R", butt.lerp(crank, _grip_w), over, -right, Vector3.DOWN + right * 0.75, lerpf(1.45, 1.1, _grip_w))

# ---- what's drawn ----

const CANE := Color(0.62, 0.40, 0.17)
const WHIP := Color(0.20, 0.07, 0.05)
const CORK := Color(0.74, 0.58, 0.40)

func _build() -> void:
	_rod = MeshInstance3D.new()
	_rod.mesh = _rod_mesh
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.38
	m.clearcoat_enabled = true
	m.clearcoat = 0.5
	_rod.material_override = m
	add_child(_rod)
	_line = MeshInstance3D.new()
	_line.mesh = _line_mesh
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lm.albedo_color = Color(0.88, 0.93, 0.95, 0.52)
	lm.cull_mode = BaseMaterial3D.CULL_DISABLED
	lm.disable_receive_shadows = true
	_line.material_override = lm
	_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_line)
	# The reel: a drum in a brass cage under the rod, and its handle.
	_reel = Node3D.new()
	add_child(_reel)
	var k := MeshKit.new()
	var side_on := Basis(Vector3.BACK, PI * 0.5)
	k.cyl("brass", 0.044, 0.044, 0.012, Vector3(0.031, 0.0, 0.0), Color(1.0, 0.86, 0.55), 20, side_on)
	k.cyl("brass", 0.044, 0.044, 0.012, Vector3(-0.031, 0.0, 0.0), Color(0.95, 0.80, 0.50), 20, side_on)
	k.cyl("rope", 0.034, 0.034, 0.052, Vector3.ZERO, Color(0.86, 0.90, 0.90), 18, side_on)
	k.box("brass", Vector3(0.018, 0.034, 0.10), Vector3(0.0, 0.052, 0.0), Color(0.85, 0.72, 0.45))
	k.finish(_reel)
	var arm := Node3D.new()
	arm.name = "Arm"
	arm.position.x = 0.044
	_reel.add_child(arm)
	var h := MeshKit.new()
	h.bevelled("iron", Vector3(0.008, 0.016, 0.115), Vector3.ZERO, Color(0.75, 0.75, 0.75), Basis.IDENTITY, 0.003)
	h.cyl("boards", 0.011, 0.014, 0.036, Vector3(0.024, 0.0, -0.048), Color(0.30, 0.17, 0.10), 10, side_on)
	h.finish(arm)
	_handle = Node3D.new()
	_handle.position = Vector3(0.028, 0.0, -0.048)
	arm.add_child(_handle)
	_build_float()
	_mark = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2.ONE
	pm.subdivide_width = 6
	pm.subdivide_depth = 6
	_mark.mesh = pm
	_mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mark.custom_aabb = AABB(Vector3(-0.5, -1.5, -0.5), Vector3(1.0, 3.0, 1.0))
	_mark.visible = false
	add_child(_mark)

# A cork the size of a fist, red over white over the bare cork, on a quill.
func _build_float() -> void:
	_float = Node3D.new()
	add_child(_float)
	var rows := [[0.0, 0.010], [0.05, 0.014], [0.07, 0.030], [0.11, 0.058], [0.16, 0.070], [0.20, 0.064], [0.24, 0.044], [0.265, 0.020], [0.28, 0.011], [0.36, 0.008]]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 16
	for i in rows.size() - 1:
		var y0: float = rows[i][0]
		var y1: float = rows[i + 1][0]
		var r0: float = rows[i][1]
		var r1: float = rows[i + 1][1]
		var mid := (y0 + y1) * 0.5
		var c := Color(0.86, 0.10, 0.06) if mid > 0.155 else (Color(0.95, 0.94, 0.90) if mid > 0.11 else CORK)
		if mid > 0.27:
			c = Color(1.0, 0.36, 0.10)
		elif mid < 0.06:
			c = Color(0.25, 0.18, 0.12)
		for j in n:
			var a0 := TAU * float(j) / float(n)
			var a1 := TAU * float(j + 1) / float(n)
			var slope := (r0 - r1) / maxf(0.001, y1 - y0)
			var q := [Vector3(cos(a0) * r0, y0, sin(a0) * r0), Vector3(cos(a1) * r0, y0, sin(a1) * r0), Vector3(cos(a1) * r1, y1, sin(a1) * r1), Vector3(cos(a0) * r1, y1, sin(a0) * r1)]
			var nn := [Vector3(cos(a0), slope, sin(a0)).normalized(), Vector3(cos(a1), slope, sin(a1)).normalized()]
			for t: int in [0, 2, 1, 0, 3, 2]:
				st.set_color(c)
				st.set_normal(nn[0] if t == 0 or t == 3 else nn[1])
				st.add_vertex(q[t])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.3
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.position.y = -0.15
	_float.add_child(mi)

func _draw_rod() -> void:
	var f := _frame()
	var at: Vector3 = f[0]
	var along: Vector3 = f[1]
	var up: Vector3 = f[2]
	var right: Vector3 = f[3]
	# Which way the line pulls the tip.
	var pull_to := Vector3.DOWN
	if state in [FLY, WAIT, BITE]:
		pull_to = (_float_at - tip).normalized()
	elif state in [FIGHT, HAUL, LAND]:
		pull_to = (_fish_at - tip).normalized()
	if _load < 0.0 or tip == Vector3.ZERO:
		pull_to = -up
	var bend := _load * 1.55 * (1.0 - _down)
	var turn_to := along.angle_to(pull_to)
	bend = clampf(bend, -1.2, maxf(0.0, turn_to - 0.08)) if _load >= 0.0 else bend
	var axis := along.cross(pull_to)
	if axis.length() < 0.01:
		axis = right
	axis = axis.normalized()
	var pts: Array[Vector3] = []
	var p := at - along * BUTT
	pts.append(p)
	pts.append(at - along * 0.34)
	pts.append(at - along * 0.10)
	pts.append(at + along * 0.10)
	p = pts[3]
	var n := 16
	var dirs: Array[Vector3] = [along, along, along, along]
	for i in n:
		var s := float(i + 1) / float(n)
		var d := along.rotated(axis, bend * pow(s, 1.55))
		p += d * ((ROD - 0.10) / float(n))
		pts.append(p)
		dirs.append(d)
	tip = p
	_rod_mesh.clear_surfaces()
	_rod_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 7
	var total := pts.size()
	for i in total - 1:
		var r := [_thick(i, total), _thick(i + 1, total)]
		var col := [_paint(i), _paint(i)]
		for j in sides:
			var a0 := TAU * float(j) / float(sides)
			var a1 := TAU * float(j + 1) / float(sides)
			var ring := []
			for q in 2:
				var d: Vector3 = dirs[i + q]
				var x := axis if absf(d.dot(axis)) < 0.9 else right
				var y := d.cross(x).normalized()
				x = y.cross(d).normalized()
				ring.append([x * cos(a0) + y * sin(a0), x * cos(a1) + y * sin(a1)])
			for t: Array in [[0, 0], [1, 1], [0, 1], [0, 0], [1, 0], [1, 1]]:
				var nn: Vector3 = ring[t[0]][t[1]]
				_rod_mesh.surface_set_normal(nn)
				_rod_mesh.surface_set_color(col[t[0]])
				_rod_mesh.surface_add_vertex(pts[i + t[0]] + nn * float(r[t[0]]))
	_rod_mesh.surface_end()
	# The reel under it, a hand behind the grip.
	_reel.global_transform = Transform3D(Basis(right, up, -along).orthonormalized(), at - along * 0.17 - up * 0.075)
	(_reel.get_node("Arm") as Node3D).rotation.x = -_crank

func _thick(i: int, total: int) -> float:
	if i <= 1:
		return 0.0165
	if i <= 3:
		return 0.0145
	return lerpf(0.0115, 0.0036, float(i - 3) / float(total - 4))

func _paint(i: int) -> Color:
	if i == 0:
		return CORK
	if i == 1:
		return Color(0.20, 0.17, 0.14)
	if i == 2:
		return CORK
	return WHIP if (i - 3) % 4 == 0 else CANE.lightened(0.05 * float(i % 3))

func _place_float(delta: float) -> void:
	var shown := state in [FLY, WAIT, BITE, HAUL] or (state in [READY, DRAW])
	_float.visible = shown and not (state == HAUL and _haul_t > 1.6)
	if state in [READY, DRAW]:
		# Hanging off the tip on a foot or two of line.
		var sway := Vector3(sin(_t * 1.7), 0.0, cos(_t * 1.3)) * 0.05
		var hang := Vector3.DOWN * (0.55 if state == READY else 0.34)
		_float_at = _float_at.lerp(tip + hang + sway, 1.0 - exp(-delta * 9.0)) if _float_at.distance_to(tip) < 6.0 else tip + hang
		_float.global_position = _float_at
		_float.rotation = Vector3(sway.z, _t * 0.4, -sway.x) * 2.0
		return
	if state == FLY:
		_float.global_position = _float_at
		_float.rotation = Vector3(_t * 7.0, 0.0, _t * 3.0)
		return
	if state == HAUL:
		# Away, against the wind, and under.
		_float.global_position = Vector3(_fish_at.x, SeaWaves.y(_fish_at) - 0.55 * smoothstep(0.6, 1.6, _haul_t), _fish_at.z)
		return
	# Riding the sea, and its own bob on top of that.
	var goal := -0.62 if state == BITE else 0.0
	_dip_v += ((goal - _dip) * 60.0 - _dip_v * 7.0) * delta
	_dip = clampf(_dip + _dip_v * delta, -0.8, 0.12)
	_float_at.y = SeaWaves.y(_float_at)
	_float.global_position = _float_at + Vector3.UP * (_dip * 0.55 + 0.02)
	var to := (stand() - _float_at) * Vector3(1.0, 0.0, 1.0)
	var lie := Basis(to.normalized().cross(Vector3.UP).normalized(), -_tilt - 0.10 * sin(_t * 1.9)) if to.length() > 0.1 else Basis.IDENTITY
	_float.basis = lie
	if state == BITE:
		_float_at += _dir(turn + 0.6 * sin(_t)) * 0.35 * delta

func _draw_line() -> void:
	_line_mesh.clear_surfaces()
	var cam := get_viewport().get_camera_3d()
	if cam == null or _down > 0.5 or state == STOW:
		return
	var to := _float_at + Vector3.UP * 0.2
	var sag := 0.0
	match state:
		READY, DRAW:
			to = _float_at + Vector3.UP * 0.2
		FLY:
			to = _float_at
			sag = 0.35
		WAIT:
			to = _float.global_position + Vector3.UP * 0.12
			sag = 0.34 - 0.22 * _tilt
		BITE:
			to = _float.global_position
			sag = 0.15
		FIGHT:
			to = _fish_at if _fish_at.y > SeaWaves.y(_fish_at) else _enters()
			sag = 0.7 * (1.0 - clampf(tension * 3.0, 0.0, 1.0))
		HAUL:
			to = Vector3(_fish_at.x, SeaWaves.y(_fish_at), _fish_at.z)
		LAND:
			to = _fish_at
		SHOW:
			to = _fish_at + Vector3.UP * 0.02
			sag = 0.5
	var n := 22
	var eye := cam.global_position
	var span := tip.distance_to(to)
	_line_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in n + 1:
		var s := float(i) / float(n)
		var p := tip.lerp(to, s)
		p.y -= sag * minf(3.2, span * 0.16) * 4.0 * s * (1.0 - s)
		if state in [WAIT] and p.y < SEA + 0.02:
			p.y = SEA + 0.02
		var q := tip.lerp(to, s + 0.02)
		var across := (q - p).cross(eye - p)
		across = across.normalized() if across.length() > 0.0001 else Vector3.RIGHT
		var w := maxf(0.0014, eye.distance_to(p) * 0.00092)
		_line_mesh.surface_add_vertex(p - across * w)
		_line_mesh.surface_add_vertex(p + across * w)
	_line_mesh.surface_end()

# Put it on: the fish's own shape and skin, or whatever else it is.
func _wear(id: String) -> void:
	_undress()
	if FishData.is_fish(id):
		_fish = MeshInstance3D.new()
		_fish.mesh = Gull.parts_of(String(FishData.ALL[id]["model"]))["fish"]
		_fish_mat = Shoal.skin(String(FishData.ALL[id]["model"]))
		_fish_mat.set_shader_parameter("alone", true)
		_fish.material_override = _fish_mat
		_fish.custom_aabb = AABB(Vector3(-0.8, -4.0, -0.8), Vector3(1.6, 8.0, 1.6))
		add_child(_fish)
	else:
		_junk = _junk_model(id)
		add_child(_junk)

func _undress() -> void:
	if _fish != null:
		_fish.queue_free()
		_fish = null
	if _junk != null:
		_junk.queue_free()
		_junk = null

static func _junk_model(id: String) -> Node3D:
	var n := Node3D.new()
	if id == "crab":
		for part: String in Gull.parts_of("shore_crab"):
			var mi := MeshInstance3D.new()
			mi.mesh = Gull.parts_of("shore_crab")[part]
			n.add_child(mi)
		n.scale = Vector3.ONE * 0.11
		return n
	var k := MeshKit.new()
	if id == "boot":
		var c := Color(0.30, 0.34, 0.24)
		var sole := Color(0.62, 0.50, 0.34)
		k.cyl("paint", 0.060, 0.070, 0.24, Vector3(0.0, -0.16, 0.0), c, 16)
		k.torus("paint", 0.070, 0.008, Vector3(0.0, -0.040, 0.0), sole, Basis.IDENTITY, 18, 7)
		k.torus("paint", 0.063, 0.005, Vector3(0.0, -0.235, 0.0), c.darkened(0.25), Basis.IDENTITY, 18, 6)
		k.ball("paint", Vector3(0.060, 0.058, 0.078), Vector3(0.0, -0.285, -0.015), c, 14, 9)
		k.ball("paint", Vector3(0.058, 0.048, 0.118), Vector3(0.0, -0.297, -0.115), c, 16, 9)
		k.bevelled("paint", Vector3(0.106, 0.022, 0.290), Vector3(0.0, -0.335, -0.078), sole, Basis.IDENTITY, 0.009)
		k.bevelled("paint", Vector3(0.092, 0.030, 0.082), Vector3(0.0, -0.356, 0.03), sole, Basis.IDENTITY, 0.008)
		# (It's been down there since the spring.)
		k.timber("felt", Vector3(0.02, -0.05, 0.05), Vector3(0.06, -0.36, 0.07), 0.03, 0.004, Color(0.30, 0.24, 0.08), Vector3.BACK)
		for i in 6:
			k.ball("paint", Vector3.ONE * (0.008 + 0.002 * float(i % 3)), Vector3(-0.05 + 0.018 * float(i % 4), -0.26 - 0.012 * float(i % 2), -0.16 + 0.03 * float(i)), Color(0.86, 0.84, 0.78), 7, 5)
	else:
		# A frond of kelp: straps off one stalk.
		var g := Color(0.26, 0.20, 0.07)
		k.rod("rope", Vector3.ZERO, Vector3(0.0, -0.45, 0.0), 0.018, g, 7, 0.012)
		for i in 7:
			var a := TAU * float(i) / 7.0
			var p := Vector3(0.0, -0.42, 0.0)
			for j in 5:
				var q := p + Vector3(cos(a) * 0.05 * (1.0 - 0.2 * float(j)), -0.13, sin(a) * 0.05 * (1.0 - 0.2 * float(j)))
				k.timber("felt", p, q + (q - p) * 0.1, 0.045 - 0.005 * float(j), 0.004, g.lightened(0.04 * float((i + j) % 3)), Vector3(cos(a), 0.2, sin(a)))
				p = q
	k.finish(n)
	return n

func _draw_fish(delta: float) -> void:
	var held := state in [LAND, SHOW]
	if _junk != null:
		_junk.global_position = _fish_at
		_junk.rotation = Vector3(0.12 * sin(_t * 2.1), body.global_rotation.y + (0.0 if state == SHOW else _t * 1.4), 0.10 * sin(_t * 1.7))
		_junk.visible = held or _deep < 0.6
	if _fish == null:
		return
	var l := maxf(0.12, float(what.get("long", 0.4)))
	var effort := 0.5
	var bend := 0.0
	if held:
		_fish_mat.set_shader_parameter("under", 0.0)
		var k := 1.0 if state == SHOW else smoothstep(0.25, 0.75, _st / LAND_TIME)
		var b := body.global_transform.orthonormalized().basis
		var up := Basis(b.x, b.y, b.z)
		var lie: Basis
		if flat():
			l = minf(l, SHOWN)
		if big() and not flat() and state == SHOW:
			# Across them, its head to their left, its flank to whoever's looking.
			lie = up * Basis(Vector3.UP, PI * 0.5)
			_fish.global_position = _fish_at
		else:
			# Hanging by the jaw.
			lie = up * Basis(Vector3.UP, (0.0 if own else PI) if flat() else PI * 0.42) * Basis(Vector3.RIGHT, PI * 0.5)
			_fish.global_position = _fish_at + Vector3.DOWN * l * 0.47
		var from := Basis.looking_at(Vector3.UP + _dir(0.0) * 0.001, _dir(0.0)) if k < 1.0 else lie
		_fish.global_basis = Basis(from.get_rotation_quaternion().slerp(lie.get_rotation_quaternion(), k)).scaled(Vector3.ONE * l)
		effort = 0.10 + 1.0 * _flap if state == SHOW else 0.9
		bend = 0.30 * sin(_t * 15.0) * _flap if state == SHOW else 0.35 * sin(_t * 13.0)
	else:
		var out_of_it := state == FIGHT and _leap >= 0.0 and _fish_at.y > SEA
		_fish_mat.set_shader_parameter("under", 0.0 if out_of_it else 1.0)
		# Its nose to the line as it's drawn in; away from it when it runs.
		var to_rod := (stand() - _fish_at) * Vector3(1.0, 0.0, 1.0)
		var head := to_rod.normalized() * (0.35 if _mode != "run" else -0.5) + Vector3(_fish_v.x, 0.0, _fish_v.z) * 0.6
		if out_of_it:
			head = to_rod.normalized() + Vector3.UP * (1.3 - 2.6 * _leap / 0.85)
		if head.length() < 0.05:
			head = to_rod
		var lie := Basis.looking_at(head.normalized(), Vector3.UP)
		if out_of_it:
			lie = lie * Basis(Vector3.FORWARD, 0.9 * sin(_t * 9.0))
		_fish.global_basis = Basis(_fish.global_basis.get_rotation_quaternion().slerp(lie.get_rotation_quaternion(), 1.0 - exp(-delta * 7.0))).scaled(Vector3.ONE * l)
		_fish.global_position = _fish_at
		effort = 1.1 if _mode in ["run", "shake", "leap"] else 0.5
		bend = 0.35 * sin(_t * 17.0) if _mode in ["shake", "leap"] else 0.0
	_fish_mat.set_shader_parameter("lone", Vector4(_t * (16.0 if effort > 0.8 else 8.0), effort, 0.12, 1.0))
	_fish_mat.set_shader_parameter("bend", bend)

# Where it'll land, while it's being drawn back.
func _draw_mark() -> void:
	_mark.visible = state == DRAW and _st > 0.12
	if not _mark.visible:
		return
	var at := _landing()
	if _mark_mat == null:
		_mark_mat = ShaderMaterial.new()
		_mark_mat.shader = load("res://shaders/on_water.gdshader")
		_mark_mat.render_priority = 3
		FX.ripple(self, at, 0.01)
		_mark_mat.set_shader_parameter("tex", FX._ring_tex)
		_mark.material_override = _mark_mat
	_mark_mat.set_shader_parameter("sea_y", SEA)
	_mark_mat.set_shader_parameter("calm", SeaWaves.calm_at(at.x, at.z))
	_mark_mat.set_shader_parameter("tint", Color(2.6, 1.9, 0.9, 0.95))
	_mark.global_position = Vector3(at.x, SEA, at.z)
	var r := 2.3 + 0.35 * sin(_t * 8.0) + 0.05 * out_to()
	_mark.scale = Vector3(r, 1.0, r)
