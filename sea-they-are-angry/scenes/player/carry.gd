class_name Carry
extends Node
## How a keeper of the story holds what they carry, from whatever view they're seen.
##
## A shotgun and the flamer's lance are held in both hands: low across the body while
## there's nothing about, up to the shoulder (or the hip, for the lance) to shoot. The
## bow goes in the left hand, low at the side, then up with an arrow on the string, and
## the right hand draws it. The boathook is carried like a staff and levelled when
## something's near, in both hands if they've two free. A petrol bomb's held upright by
## its body. The lantern hangs from the left fist while that hand's free, and from the
## belt while it isn't.
##
## The thing's put in place first, where the body is now, and then the hands go to it
## (CharacterRig.placing). For a blow, a throw, a job or a fall it goes back into the
## right hand and the clips have it.

## The stances were worked out on Hold the Town's keepers (Fighter.LONG_GUNS), who stand
## at 0.85 of life.
const LIFE := 1.0 / 0.85
## How big the guns are drawn here: as there, against the keeper.
const GUN_SIZE := LIFE
const BOTTLE_SIZE := 1.15

## For each thing: where it's held in the keeper's own frame (to the right, up from the
## ground and back, m), how it's turned (pitch up, yaw to the left, roll to the left,
## rad) and how far round the body stands to it, "low" and "up"; and from the eye, "eye".
const HOLDS := {
	"shotgun": {
		"low": [Vector3(0.18, 1.13, -0.20), Vector3(-0.42, 0.80, 0.10), -0.25],
		"up": [Vector3(0.118, 1.405, -0.353), Vector3.ZERO, -0.62],
		"eye": [Vector3(0.141, -0.223, -0.282), Vector3.ZERO, -0.62],
		"slide": 0.09, "curl": 1.6},
	"flamer": {
		"low": [Vector3(0.22, 1.02, -0.13), Vector3(-0.30, 0.42, 0.0), -0.30],
		"up": [Vector3(0.20, 1.13, -0.19), Vector3.ZERO, -0.55],
		"eye": [Vector3(0.16, -0.27, -0.26), Vector3.ZERO, -0.55],
		"slide": 0.19, "curl": 2.1},
	"bow": {
		"low": [Vector3(-0.29, 0.93, -0.14), Vector3(-0.95, 0.0, 0.10), 0.0],
		"up": [Vector3(-0.05, 1.12, -0.42), Vector3(-0.22, 0.10, -0.45), -0.25],
		"drawn": [Vector3(0.015, 1.43, -0.62), Vector3(0.0, 0.0, -0.16), -0.95],
		"eye": [Vector3(-0.08, -0.29, -0.44), Vector3(-0.15, 0.05, -0.98), -0.4],
		"eye_drawn": [Vector3(0.045, -0.15, -0.60), Vector3(0.0, 0.03, -0.36), -0.8]},
	"hook": {
		"low": [Vector3(0.31, 1.04, -0.25), Vector3(1.22, 0.10, 0.0), 0.0],
		"up": [Vector3(0.24, 0.98, 0.0), Vector3(0.10, 0.22, 0.0), -0.6],
		"eye": [Vector3(0.17, -0.30, -0.18), Vector3(0.09, 0.09, 0.0), -0.6],
		"eye_lamp": [Vector3(0.27, -0.235, -0.42), Vector3(0.08, 0.12, 0.0), -0.2]},
	"bombs": {
		"low": [Vector3(0.29, 0.98, -0.22), Vector3.ZERO, 0.0],
		"up": [Vector3(0.31, 1.30, -0.26), Vector3(0.0, 0.0, -0.1), 0.0],
		"eye": [Vector3(0.24, -0.22, -0.42), Vector3.ZERO, 0.0]},
}
## The lantern's hand: held out to see by when something's near, and from the eye.
const LAMP_UP := Vector3(-0.30, 1.30, -0.38)
const LAMP_EYE := Vector3(-0.31, -0.035, -0.50)
## Where it hangs from the belt (in the rig's space).
const BELT := Vector3(-0.215, 0.985, -0.03)
## How far along the boathook the left hand takes it.
const POLE_FORE := 0.44
## How long a hand that's gone limp keeps hold (s); and how long after they've begun to get
## up it's down by what it let go of.
const KEEPS := 0.10
const REACHES := 0.36
const TURNS := [["spine", 0.4], ["chest", 0.6], ["neck", -0.45], ["head", -0.55]]
## How far a gun's kick throws each of them back (rad for a metre of it), the eyes kept on what
## it was fired at; and how fast it comes (m/s).
const JOLTS := {"spine": -0.5, "chest": -0.9, "neck": 0.4, "head": 0.6}
const KICKS := 4.8
## Clips of the arms that want their right hand back for a moment.
const TAKES := ["swing", "swing2", "swing3", "throw", "flare"]
## How near a creature has them ready (m), and how long they stay so after (s).
const WARY := 9.0
const STAY := 1.4

var keeper: Player
## How far it's up (0 low, 1 up), how far drawn the stance is (the bow), and how far the
## hands have it (0: the clips do).
var up := 0.0
var _draw := 0.0
var _w := 0.0
var _own := 0.0
var _stay := 0.0
var _side := 0.0
var _sided := false
var _kick := 0.0
var _kick_to := 0.0
var _slid := 0.0
var _bring := 1.0
var _was := ""
var _seq := -1
var _loose := 0.0
var _drew := 0.0
var _rest := Vector3.INF
var _tall := 0.0
var _held := {}
var _bail: Pendulum
var _in_fist: Node3D
var _on_belt: Node3D
## What was in their hand when they were knocked flat, while it lies where it fell.
var _fallen: Dropped
var _limp_t := 0.0
var _rise_t := 0.0
## A blow's being struck, or they're coming back from one. (Not just taking hold again, off a
## ladder: the left hand went after the end of the pole and swept across them.)
var _blow := false
var _had := Transform3D.IDENTITY
## The air behind the boathook's head as it's swung, and how far out its head is (m).
var _trail: HookTrail
const HOOK_HEAD := 1.57

func _init(p_keeper: Player = null) -> void:
	keeper = p_keeper
	name = "Carry"

func _ready() -> void:
	if keeper != null and keeper.rig != null and keeper.rig.has_clips():
		keeper.rig.placing = _place
		keeper.rig.told = ["fire"]

## The lantern on its bail: in the left fist now, with a place for it at the belt.
func lantern(bail: Pendulum) -> void:
	_bail = bail
	_in_fist = bail.get_parent()
	_on_belt = Node3D.new()
	_on_belt.name = "Belt"
	keeper.rig.attach_at("hips", _on_belt, BELT)

## The two hands are the clips' for now: a fall, a job, the oars, a ladder.
func _away() -> bool:
	var k := keeper
	return k.downed or k.rig.is_ragdoll() or k.rig.is_getting_up() or k.riding != null or k._ride_layers or k.angling != null \
		or k._climb_t >= 0.0 or k._vault_k >= 0.0 or k._job_tool != "" or k._reviving or k._prone_t > 0.0 or k.indoors

## Something to be ready for: a creature near, a shot just gone or going.
func _wary() -> bool:
	var a := keeper.arsenal
	return a.busy() or keeper._aim_face_t > 0.0 or keeper._swing_t > 0.0 or keeper._near < WARY or _kick > 0.01 or _loose > 0.0 or keeper.manning != null

## What's in their hands.
func _thing() -> Node3D:
	var a := keeper.arsenal
	if a == null:
		return null
	return keeper._hook_holder if a.weapon == "hook" else a._models.get(a.weapon)

## Tell their outline, the one that shows through walls, how they stand and what they hold.
func mask() -> void:
	Held.mask(keeper._ghost, _thing(), keeper.global_position, keeper.rig)

func _place(delta: float) -> void:
	var k := keeper
	var a := k.arsenal
	if a == null:
		return
	var rig := k.rig
	var w := a.weapon
	var thing := _thing()
	if w != _was:
		# Changed: the last thing's put back as the clips hold it, and this one's brought up.
		_back_in_hand(_was)
		_was = w
		_bring = 0.0
		_kick = 0.0
		_kick_to = 0.0
		_draw = 0.0
		_loose = 0.0
	_bring = move_toward(_bring, 1.0, delta * 4.5)
	_watch_shots(delta)
	if _wary():
		_stay = STAY
	_stay = maxf(0.0, _stay - delta)
	up = move_toward(up, 1.0 if _stay > 0.0 else 0.0, delta * (7.0 if _stay > 0.0 else 2.2))
	var away := _away()
	var taken: bool = rig.shot_playing("upper") and rig.last_shot in TAKES and not rig.struck() and not (w in ["shotgun", "flamer", "bow"] and rig.last_shot != "flare")
	_own = move_toward(_own, 1.0 if k.own_eyes() and not away else 0.0, delta * 5.0)
	if k.outlined():
		mask()
	if thing == null or not thing.is_visible_in_tree() or away:
		if _falls(delta, thing):
			rig.grip("R", 0.0)
		else:
			_let_go(delta, thing)
		_blow = false
		_lamp(delta, true, away)
		return
	_w = move_toward(_w, 0.0 if taken else 1.0, delta * (16.0 if taken else 6.0))
	if taken:
		_blow = true
	elif _w >= 1.0:
		_blow = false
	var body := k.body_stands()
	var at := _stance(delta, w, body)
	_put(thing, at, _w)
	_hands(delta, w, thing, at, body)
	if w == "hook" and _blow and _w < 1.0 and int(rig.clips.get(rig.last_shot, {}).get("hands", 2)) > 1 and not (_bail != null and k._lantern_light.visible):
		_follow_blow(delta, body.basis.x)
	if w == "hook":
		_leave_trail(rig)
	_turn(delta, w)
	_lamp(delta, _left_free(w), false)

# A shot or a loosed arrow since last frame: the gun kicks, the hands stay up for a moment.
func _watch_shots(delta: float) -> void:
	var rig := keeper.rig
	if _seq >= 0 and rig.shot_seq != _seq and rig.last_shot == "fire" and keeper.arsenal.weapon == "shotgun":
		_kick_to = 0.13
	_seq = rig.shot_seq
	_kick_to = move_toward(_kick_to, 0.0, delta * maxf(0.3, _kick_to * 7.0))
	_kick = move_toward(_kick, _kick_to, delta * KICKS)
	var d := keeper.arsenal.draw
	if d < 0.0 and _drew > Arsenal.MIN_DRAW:
		_loose = 0.4
	_drew = d
	_loose = maxf(0.0, _loose - delta)

func _smooth(x: float) -> float:
	return x * x * (3.0 - 2.0 * x)

# Where the thing is now, in the world: between its low and its raised place, moved with
# the chest, or beside the eye when it's their own eyes we're looking out of.
func _stance(delta: float, w: String, body: Transform3D) -> Transform3D:
	var h: Dictionary = HOLDS[w]
	var k := keeper
	var s := _smooth(up)
	var pos: Vector3 = (h["low"][0] as Vector3).lerp(h["up"][0], s)
	var turn := Quaternion.from_euler(h["low"][1]).slerp(Quaternion.from_euler(h["up"][1]), s)
	if w == "bow":
		var aim := k.arsenal.draw >= 0.0 or _loose > 0.15
		_draw = move_toward(_draw, 1.0 if aim else 0.0, delta * (6.0 if aim else 3.0))
		var ds := _smooth(_draw)
		pos = pos.lerp(h["drawn"][0], ds)
		turn = turn.slerp(Quaternion.from_euler(h["drawn"][1]), ds)
	var speed := Vector2(k.velocity.x, k.velocity.z).length()
	var pace := clampf(speed / Player.SPEED, 0.0, 1.2)
	var stride := k._walk_phase
	if w in ["hook", "bow"]:
		# Carried by one arm at the side: it swings a little with the stride, and the
		# staff leans into a run.
		var idle := 1.0 - s
		pos += Vector3(0.0, absf(cos(stride)) * 0.02, sin(stride) * 0.05) * pace * idle
		if w == "hook":
			turn = turn * Quaternion(Vector3.RIGHT, -0.42 * pace * idle)
	# (Worked out on Callum: the others are taller or shorter.)
	if _tall <= 0.0:
		_tall = k.rig.skeleton.get_bone_global_rest(k.rig.skeleton.find_bone("upper_arm.R")).origin.y / 1.378
	pos *= _tall
	# It goes where the chest goes: down and forward as they lean into a run.
	var ci := k.rig.skeleton.find_bone("chest")
	if ci >= 0:
		if _rest == Vector3.INF:
			_rest = k.rig.to_local(k.rig.skeleton.global_transform * k.rig.skeleton.get_bone_global_rest(ci).origin)
		pos += k.rig.basis * (k.rig.to_local(k.rig.bone_position("chest")) - _rest)
	# Brought up from the belt as it's taken in hand.
	var bring := 1.0 - _smooth(_bring)
	pos += Vector3(0.0, -0.28 * bring, 0.06 * bring)
	turn = turn * Quaternion(Vector3.RIGHT, -0.7 * bring)
	# The kick: straight back into the shoulder, and up. (The shoulder goes with it, so it's
	# that far from where it was and not from him: at the whole of it the fist was in his neck.)
	pos += Vector3(0.0, _kick * 0.12, _kick * 0.5)
	turn = turn * Quaternion(Vector3.RIGHT, _kick * 1.1)
	var there := body * Transform3D(Basis(turn), pos)
	if _own > 0.0:
		var eye: Array = h["eye"]
		var ep: Vector3 = eye[0]
		var et := Quaternion.from_euler(eye[1])
		if w == "bow":
			ep = ep.lerp(h["eye_drawn"][0], _smooth(_draw))
			et = et.slerp(Quaternion.from_euler(h["eye_drawn"][1]), _smooth(_draw))
		elif w == "hook" and _bail != null and k._lantern_light.visible:
			ep = h["eye_lamp"][0]
			et = Quaternion.from_euler(h["eye_lamp"][1])
		var look := Basis(Vector3.UP, k.facing) * Basis(Vector3.RIGHT, -CameraDirector.eye.pitch * (1.0 if w in ["shotgun", "flamer", "bow"] else 0.9))
		ep += Vector3(sin(stride) * 0.012, -absf(cos(stride)) * 0.014, 0.0) * pace
		ep += Vector3(0.0, -0.24 * bring + _kick * 0.05, _kick * 0.5)
		et = et * Quaternion(Vector3.RIGHT, _kick * 0.7 - 0.5 * bring)
		var from := k.global_position + Vector3(0.0, EyeView.eye_height(k.rig), 0.0)
		there = there.interpolate_with(Transform3D(look * Basis(et), from + look * ep), _smooth(_own))
	return there.orthonormalized()

# A blow with two hands free: the clip swings the right, and the left goes with it on the
# pole, wherever along it that arm can reach.
func _follow_blow(delta: float, br: Vector3) -> void:
	var rig := keeper.rig
	var fist := _fist_now()
	var fwd := -fist.basis.z.normalized()
	var from := rig.bone_position("upper_arm.L")
	var far := rig.arm_reach("L")
	var best := 0.0
	var best_d := INF
	for i in 14:
		var along := 0.16 + 0.03 * float(i)
		var d := absf(from.distance_to(fist.origin + fwd * along) - far * 0.86)
		if d < best_d:
			best_d = d
			best = along
	_slid = lerpf(_slid, best, 1.0 - exp(-delta * 20.0))
	var at := fist.origin + fwd * _slid
	var past := clampf((from.distance_to(at) - far) / 0.12, 0.0, 1.0)
	var over := fwd.cross(-br).normalized()
	rig.hold("L", at, (fwd * 0.4 + br * 0.9).normalized(), over if over.y > 0.0 else -over, Vector3.DOWN - br * 0.6, 2.0, 1.0 - past)

# (Where the hook's drawn: in the fist, for a blow.)
func _leave_trail(rig: CharacterRig) -> void:
	var on := rig.strikes_now() and _w < 0.5
	if _trail == null:
		if not on or DisplayServer.get_name() == "headless":
			return
		_trail = HookTrail.new()
		keeper.add_child(_trail)
	var fist := _fist_now()
	var back := fist.basis.z.normalized()
	_trail.follow(fist.origin - back * HOOK_HEAD * fist.basis.get_scale().x, back, on)

# Where the right hand has what's in it as the body stands now (its attachment follows a
# frame behind).
func _fist_now() -> Transform3D:
	var sk := keeper.rig.skeleton
	var holder := keeper._hook_pivot.get_parent() as Node3D
	return sk.global_transform * sk.get_bone_global_pose(sk.find_bone("hand.R")) * holder.transform * keeper._hook_pivot.transform

# Put it there, or (as `w` goes to nothing) back as the right hand has it.
func _put(thing: Node3D, at: Transform3D, w: float) -> void:
	var size: Vector3 = _held.get(thing, Vector3.ZERO)
	if size == Vector3.ZERO:
		size = thing.scale
		_held[thing] = size
	if w <= 0.0:
		_drop_back(thing)
		return
	thing.top_level = true
	var hand := _fist_now().orthonormalized()
	var to := hand.interpolate_with(at, _smooth(w)) if w < 1.0 else at
	thing.global_transform = Transform3D(to.basis.scaled(size), to.origin)

func _drop_back(thing: Node3D) -> void:
	if thing == null or not thing.top_level:
		return
	if _fallen != null and is_instance_valid(_fallen) and _fallen.thing == thing:
		_pick_up()
		return
	thing.top_level = false
	thing.transform = Transform3D(Basis.IDENTITY.scaled(_held.get(thing, Vector3.ONE)), Vector3.ZERO)

func _back_in_hand(w: String) -> void:
	if w == "":
		return
	_drop_back(keeper._hook_holder if w == "hook" else keeper.arsenal._models.get(w))

## Whether the left hand has nothing else to hold, so the lantern can hang from it.
func _left_free(w: String) -> bool:
	return w == "hook" or w == "bombs"

func _hands(delta: float, w: String, thing: Node3D, at: Transform3D, body: Transform3D) -> void:
	var rig := keeper.rig
	var fwd := -at.basis.z
	var right := at.basis.x
	var over := at.basis.y
	var br := body.basis.x
	var weight := _smooth(_w)
	var lamp := _bail != null and keeper._lantern_light.visible
	rig.empty = false
	rig.grip("R", 1.35)
	rig.grip("L", 1.4 if lamp and _left_free(w) else 0.0)
	match w:
		"shotgun", "flamer":
			var g := GUN_SIZE * HordeArms.GUN_SCALE
			# The trigger hand closes on the grip: knuckles forward, palm to the gun. The
			# other cradles the fore-end from below.
			rig.hold("R", at.origin + right * 0.02 * g, (fwd * 0.9 + over * 0.12).normalized(), -right, Vector3.DOWN + br * 0.7, 1.25, weight)
			var fore := _fore(delta, thing, at, HOLDS[w]["slide"])
			var across := (fwd * lerpf(0.55, 0.4, _own) + right * lerpf(0.8, 0.9, _own)).normalized()
			rig.hold("L", fore - over * 0.012 * g, across, over, Vector3.DOWN - br * 0.5, HOLDS[w]["curl"], weight)
		"bow":
			# The bow hand: the stave upright through the fist, the arm behind it.
			rig.hold("L", at.origin - right * 0.004, (fwd * 0.92 - over * 0.12).normalized(), right, Vector3.DOWN - br * lerpf(0.4, 1.0, _draw), 1.5, weight)
			var string := maxf(_draw, _smooth(up) if keeper.arsenal.nocked() or _loose > 0.0 else 0.0)
			if string > 0.0:
				# The string hand: the first joints of the fingers round the string, the
				# elbow out behind it. Loosed, it stays by the jaw a moment.
				var nock := keeper.arsenal.string_at(1.0 if _loose > 0.0 and keeper.arsenal.draw < 0.0 else -1.0)
				var elbow := (br * 0.6 - Vector3.UP * 0.9).lerp(br * 0.3 - fwd * 1.0 - Vector3.UP * 0.05, _draw).normalized()
				rig.hold("R", nock - fwd * 0.018 + right * 0.006, (fwd * 0.95 - over * 0.05).normalized(), -right, elbow, 1.3, weight * string)
			else:
				rig.reach_free("R")
			if string < 0.5:
				rig.empty = true
				rig.grip("R", 0.4)
		"hook":
			var both := not lamp and up > 0.0
			_pole_hand("R", at.origin, at, br, weight)
			if both:
				var from := rig.bone_position("upper_arm.L")
				var far := rig.arm_reach("L")
				var along := POLE_FORE
				while along > 0.16 and from.distance_to(at.origin + fwd * along) > far:
					along -= 0.01
				_slid = lerpf(_slid, along, 1.0 - exp(-delta * 14.0))
				var across := (fwd * 0.4 + right * 0.9).normalized()
				rig.hold("L", at.origin + fwd * _slid - over * 0.012, across, over, Vector3.DOWN - br * 0.6, 2.0, weight * _smooth(up))
			elif not lamp:
				rig.reach_free("L")
				rig.grip("L", 0.5)
		"bombs":
			rig.hold("R", at.origin, (fwd * 0.95 + over * 0.05).normalized(), -right, Vector3.DOWN + br * 0.6, 1.1, weight)
			if not lamp:
				rig.reach_free("L")
				rig.grip("L", 0.5)

# A fist round a pole: the hand square across it, knuckles below when it's level and in
# front when it's upright.
func _pole_hand(side: String, point: Vector3, at: Transform3D, br: Vector3, weight: float) -> void:
	var s := 1.0 if side == "R" else -1.0
	var along := (-at.basis.y * 0.94 - at.basis.z * 0.30).normalized()
	keeper.rig.hold(side, point, along, -at.basis.x * s, Vector3.DOWN + br * 0.6 * s - at.basis.z * -0.3, 1.45, weight)

# Where the left hand takes a long gun: its fore-end, or as far along it as the arm goes.
func _fore(delta: float, thing: Node3D, at: Transform3D, most: float) -> Vector3:
	var mark := thing.get_node_or_null("Fore") as Node3D
	if mark == null:
		return at.origin - at.basis.z * 0.3
	var fore := mark.global_position
	var back := at.basis.z
	var from := keeper.rig.bone_position("upper_arm.L")
	var far := keeper.rig.arm_reach("L")
	var want := 0.0
	while want < most and from.distance_to(fore + back * (want + 0.03)) > far:
		want += 0.01
	_slid = lerpf(_slid, want, 1.0 - exp(-delta * 14.0))
	return fore + back * _slid

# Side-on to what they're aiming, from the waist up, and the head turned back along it.
func _turn(delta: float, w: String) -> void:
	var h: Dictionary = HOLDS[w] if w != "" else {}
	var want := 0.0
	if not h.is_empty():
		want = lerpf(h["low"][2], h["up"][2], _smooth(up))
		if w == "bow":
			want = lerpf(want, h["drawn"][2], _smooth(_draw))
		if w == "hook" and _bail != null and keeper._lantern_light.visible:
			want *= 0.3
		want *= _w
	_side = lerpf(_side, want, 1.0 - exp(-delta * 12.0))
	if absf(_side) < 0.01 and want == 0.0 and _kick <= 0.0:
		if _sided:
			_sided = false
			for part: Array in TURNS:
				keeper.rig.layer(part[0], Vector3.ZERO)
		return
	_sided = true
	for part: Array in TURNS:
		var jolt := _kick * float(JOLTS[part[0]])
		keeper.rig.layer(part[0], Vector3(jolt, _side * float(part[1]) + jolt * 0.6, 0.0))

# Knocked flat, what's in their hand falls out of it and lies where it lands till they're
# getting up. (A boathook in a limp fist stood straight up out of him and down through the
# beach.) True while it's out of their hand.
func _falls(delta: float, thing: Node3D) -> bool:
	var rig := keeper.rig
	if _fallen != null and (not is_instance_valid(_fallen) or _fallen.thing != thing):
		# (There's something else in hand now.)
		_pick_up()
	if rig.is_limp():
		_rise_t = 0.0
		if _fallen != null:
			return true
		if thing == null or not thing.is_visible_in_tree():
			return false
		if _limp_t <= 0.0 or thing.top_level:
			_limp_t = 0.0
			_back_in_hand(_was)
			_had = thing.global_transform
		_limp_t += delta
		if _limp_t > KEEPS:
			_fallen = Dropped.let_go(thing, keeper, rig.ragdoll_centre, _had, _limp_t - delta)
		return _fallen != null
	_limp_t = 0.0
	if _fallen == null:
		return false
	_rise_t += delta
	if rig.is_getting_up() and _rise_t < REACHES:
		return true
	if _fallen.come_back(delta, _fist_now()):
		_fallen = null
	return _fallen != null

func _pick_up() -> void:
	if is_instance_valid(_fallen):
		_fallen.done()
	_fallen = null

func _let_go(delta: float, thing: Node3D) -> void:
	if _w > 0.0 or (thing != null and thing.top_level):
		_w = 0.0
		_slid = 0.0
		_back_in_hand(_was)
		keeper.rig.reach_free("R")
		keeper.rig.reach_free("L")
	keeper.rig.empty = thing == null
	keeper.rig.grip("R", 1.35 if keeper._job_tool != "" or (thing != null and thing.is_visible_in_tree()) else 0.0)
	if keeper.rig.is_ragdoll() or keeper._ride_layers:
		# (The oars and the ragdoll have the spine: only hand it back.)
		if _sided:
			_sided = false
			_side = 0.0
			for part: Array in TURNS:
				keeper.rig.layer(part[0], Vector3.ZERO)
	else:
		_turn(delta, "")

# ---- the lantern ----

func _lamp(_delta: float, free: bool, away: bool) -> void:
	if _bail == null:
		return
	var k := keeper
	var lit := k._lantern_light.visible
	# Put by in the day.
	if _bail.visible != lit:
		_bail.visible = lit
	_bail.ground = INF
	if k.rig.is_ragdoll():
		var under := k.rig.ragdoll_ground()
		if under != Vector3.INF:
			# On the ground by them, clear of the body on the side the belt has it: under it,
			# it was dark.
			_bail.ground = under.y
			var long := k.rig.ragdoll_facing()
			var off := _bail.global_position - k.rig.ragdoll_centre()
			off -= long * off.dot(long)
			off.y = 0.0
			_bail.aside = (off.normalized() if off.length() > 0.03 else long.cross(Vector3.UP)) * maxf(0.01, 0.28 - off.length())
	var fist := free and (not away or k._job_tool != "")
	var want := _in_fist if fist else _on_belt
	if _bail.get_parent() != want:
		_bail.reparent(want, false)
		_bail.settle()
		if fist:
			# (Theirs to see in first person, as anything in the hands is.)
			for g in _bail.find_children("*", "GeometryInstance3D", true, false):
				(g as GeometryInstance3D).layers = 1
	if not lit or not fist or away:
		_bail.turn = PI * 0.5
		if away:
			k.rig.grip("L", 1.4 if lit and fist else 0.0)
		return
	# Held up to see by when something's near; from their own eyes, always.
	var w := maxf(_smooth(up), _own) * _smooth(_w)
	_bail.turn = PI * 0.5 * (1.0 - w)
	if w <= 0.01:
		k.rig.reach_free("L")
		return
	var body := k.body_stands()
	var pace := clampf(Vector2(k.velocity.x, k.velocity.z).length() / Player.SPEED, 0.0, 1.2)
	# (Lower and further out at a run, clear of a face that's leaning into it.)
	var at := body * ((LAMP_UP + Vector3(-0.05, -0.26, -0.10) * pace) * maxf(_tall, 0.8))
	var right := body.basis.x
	if _own > 0.0:
		var look := body.basis * Basis(Vector3.RIGHT, -CameraDirector.eye.pitch * 0.9)
		var from := k.global_position + Vector3(0.0, EyeView.eye_height(k.rig), 0.0)
		var ride := Vector3(sin(k._walk_phase) * 0.012, -absf(cos(k._walk_phase)) * 0.014, 0.0) * pace
		at = at.lerp(from + look * (LAMP_EYE - ride), _smooth(_own))
	# The bail lies across the palm, the knuckles over it.
	k.rig.hold("L", at, (body.basis * Vector3(0.0, 0.12, -1.0)).normalized(), Vector3.DOWN, Vector3.DOWN - right * 0.8, 1.7, w)
