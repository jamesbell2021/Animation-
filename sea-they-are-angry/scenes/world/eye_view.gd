class_name EyeView
extends RefCounted
## One person's view from the ground: over their keeper's shoulder, or through their
## keeper's own eyes. HordeCam has one for each seat; CameraDirector has one for
## whoever's playing the story alone. It's asked each frame to place a camera, starting
## from where the overhead view would have put it, so going from one to the other is a
## move and not a cut.
##
## In first person the keeper's own body is left out of their own view but for the arms
## and legs (CharacterRig.own_view), and their hands come up to where they can be seen.

enum { OVER, THIRD, FIRST }
const NAMES := ["Overhead", "Third person", "First person"]

## Third person: how far behind and above the keeper's shoulder.
const BACK := 4.4
const UP := 2.25
const SIDE := 0.7
const THIRD_FOV := 62.0
## With less room behind them than this (their back to a wall), it goes up over their head.
const ROOM := 1.7
const FIRST_FOV := 68.0
## Talking to somebody, over the shoulder: in closer, lower and further out to the side,
## and turned this far off the line between them, so that neither hides the other.
const TALK_BACK := 2.3
const TALK_UP := 1.66
const TALK_SIDE := 0.95
const TALK_FOV := 45.0
const TALK_OFF := 0.40
## (It turns to them for this long, or until it's turned by hand.)
const TALK_TURN := 1.1
## How fast it turns.
const MOUSE_TURN := 0.0032
const STICK_TURN := 3.0
## How far up and down each can look (radians; down is more than 0).
const THIRD_PITCH := Vector2(-0.32, 0.5)
const FIRST_PITCH := Vector2(-1.05, 1.0)
## Eyes over the ground when a model can't say.
const EYE := 1.42

var mode := OVER
var yaw := 0.0
var pitch := 0.12
## How far it's gone from overhead to the ground (0 to 1), and from the shoulder to the
## eyes.
var blend := 0.0
var close := 0.0
## Where the camera's hung (it trails the keeper a little), how far out it stands (in at
## once when a wall comes between, out again slowly), and how much it opens up as
## they run.
var _hang := Vector3.INF
var _dist := 1.0
## How much of the way out to the side there's room for.
var _aside := 1.0
var _open := 0.0
var _stride := 0.0
var _bob := 0.0
var _own: Node = null
var _near := -1.0
## Who their keeper's talking to, if anybody.
var with: Node3D = null:
	set(who):
		if who != null and who != with:
			_turn_t = TALK_TURN
		with = who
var _talk := 0.0
var _turn_t := 0.0

## Off the overhead view: the view is the aim, and "up" is away from the camera.
func looking() -> bool:
	return mode != OVER

func first() -> bool:
	return mode == FIRST

## In the keeper's head now (not still on the way there).
func inside() -> bool:
	return close > 0.75

## Go to a view, facing the way `aim` points if it's coming down from overhead.
func go(to: int, aim: Vector3) -> void:
	if to == mode:
		return
	if mode == OVER and Vector2(aim.x, aim.z).length() > 0.01:
		yaw = atan2(-aim.x, -aim.z)
		pitch = 0.12 if to == THIRD else 0.06
	mode = to
	_clamp()

## The next view round: overhead, third person, first person.
func next(aim: Vector3) -> void:
	go((mode + 1) % 3, aim)

## Somewhere else altogether, at once (in at a hidden door): nothing eases across from
## where it was.
func cut() -> void:
	_hang = Vector3.INF
	_dist = 1.0
	_aside = 1.0

func _clamp() -> void:
	var lim := FIRST_PITCH if mode == FIRST else THIRD_PITCH
	pitch = clampf(pitch, lim.x, lim.y)

func mouse(rel: Vector2) -> void:
	if rel.length() > 3.0:
		_turn_t = 0.0
	yaw = wrapf(yaw - rel.x * MOUSE_TURN, -PI, PI)
	pitch += rel.y * MOUSE_TURN * (1.0 if mode == FIRST else 0.7)
	_clamp()

func stick(v: Vector2, delta: float) -> void:
	if v.length() > 0.2:
		_turn_t = 0.0
	yaw = wrapf(yaw - v.x * STICK_TURN * delta, -PI, PI)
	pitch += v.y * STICK_TURN * (0.65 if mode == FIRST else 0.5) * delta
	_clamp()

## The way it looks, flat.
func forward() -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))

## The way it looks.
func gaze() -> Vector3:
	return forward() * cos(pitch) + Vector3.DOWN * sin(pitch)

## How far ahead it's pointing (looking down brings it nearer).
func reach() -> float:
	if mode == FIRST:
		return clampf(EYE / maxf(tan(pitch), 0.001), 2.5, 22.0) if pitch > 0.0 else 22.0
	return lerpf(22.0, 4.0, clampf((pitch - THIRD_PITCH.x) / (THIRD_PITCH.y - THIRD_PITCH.x), 0.0, 1.0))

## The eyes' height for a keeper, standing.
static func eye_height(rig: CharacterRig) -> float:
	if rig == null or rig.skeleton == null:
		return EYE
	var h := rig.skeleton.find_bone("head")
	if h < 0:
		return EYE
	var top := rig.global_transform.affine_inverse() * (rig.skeleton.global_transform * rig.skeleton.get_bone_global_rest(h).origin)
	return (top.y + 0.1) * rig.global_basis.get_scale().y

## Put `cam` where this view has got to. `over_pos`, `over_look`, `over_fov`: the overhead
## view's. `able`: standing on their own feet (down or tumbling, first person stands back
## behind them). `low`: how far down the head has gone (a roll), 0 to 1.
func place(cam: Camera3D, body: Node3D, rig: CharacterRig, velocity: Vector3, over_pos: Vector3, over_look: Vector3, over_fov: float,
		delta: float, able: bool = true, low: float = 0.0) -> void:
	if _near < 0.0:
		_near = cam.near
	blend = move_toward(blend, 1.0 if looking() else 0.0, delta * 3.5)
	close = move_toward(close, 1.0 if first() and able else 0.0, delta * 4.0)
	if blend <= 0.0:
		_hang = Vector3.INF
		_keep_body(null)
		cam.fov = over_fov
		cam.near = _near
		cam.position = over_pos
		cam.look_at(over_look, Vector3.UP)
		return
	# Somebody to talk to: round to them.
	var talking := with != null and is_instance_valid(with) and looking()
	_talk = move_toward(_talk, 1.0 if talking and mode == THIRD else 0.0, delta * 1.5)
	if talking and _turn_t > 0.0:
		_turn_t -= delta
		var d := with.global_position - body.global_position
		if Vector2(d.x, d.z).length() > 0.3:
			var round_ := 1.0 - exp(-delta * 5.0)
			yaw = lerp_angle(yaw, atan2(-d.x, -d.z) + (TALK_OFF if mode == THIRD else 0.0), round_)
			pitch = lerpf(pitch, 0.04 if mode == THIRD else 0.0, round_)
	var tk := _ease(_talk)
	# From behind the shoulder: back along the view, up, and a little to the right;
	# pulled in if a wall is in the way.
	var at := body.global_position
	if body.has_method("lag"):
		# (Up a step as the body's seen to go up it.)
		at += body.lag()
	var fwd := forward()
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	if _hang == Vector3.INF or _hang.distance_to(at) > 4.0:
		_hang = at
	_hang = _hang.lerp(at, 1.0 - exp(-delta * 13.0))
	var p := clampf(pitch, THIRD_PITCH.x, THIRD_PITCH.y)
	var side := lerpf(SIDE, TALK_SIDE, tk)
	var out := lerpf(BACK, TALK_BACK, tk)
	# A wall in the way: feel for it with a ball, not a thread, so the camera never
	# clips a corner; come in at once, and ease back out when it's clear. It's felt from
	# over the middle of them, where there's always room, out to the shoulder and then back:
	# a ball that starts off touching a wall doesn't feel it at all, and with one close on
	# their right the view went straight through it.
	var ball := SphereShape3D.new()
	ball.radius = 0.28
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.collision_mask = 4 | 1 | Geo.OVERHEAD
	var past: Array[RID] = []
	past.assign(Geo.slim.keys())
	if body is CollisionObject3D:
		past.append((body as CollisionObject3D).get_rid())
	q.exclude = past
	var space := cam.get_world_3d().direct_space_state
	var mid := at + Vector3(0.0, 1.5, 0.0)
	q.transform = Transform3D(Basis.IDENTITY, mid)
	q.motion = right * side
	var room: float = space.cast_motion(q)[0]
	_aside = move_toward(_aside, room, delta * (8.0 if room < _aside else 2.0))
	var head := mid + right * side * minf(_aside * 0.5, room)
	side *= _aside
	var back := out * cos(p)
	var pos := _hang - fwd * back + right * side + Vector3(0.0, lerpf(UP, TALK_UP, tk) + out * sin(p) * 0.9, 0.0)
	q.transform = Transform3D(Basis.IDENTITY, head)
	q.motion = pos - head
	var clear_to: float = space.cast_motion(q)[0]
	var length := (pos - head).length()
	if clear_to < _dist:
		_dist = minf(lerpf(_dist, clear_to, 1.0 - exp(-delta * 45.0)), clear_to + 0.2 / length)
	# A corner that's coming round as they turn is felt a little before it gets there, and
	# the view's already on its way in when it does.
	var soon := clear_to
	for ahead: float in [-0.55, -0.25, 0.25, 0.55]:
		q.motion = (pos - head).rotated(Vector3.UP, ahead)
		soon = minf(soon, lerpf(clear_to, space.cast_motion(q)[0], 0.75 if absf(ahead) < 0.4 else 0.45))
	_dist = lerpf(_dist, soon, 1.0 - exp(-delta * 11.0)) if soon < _dist else move_toward(_dist, soon, delta * 1.3)
	var short := ROOM - _dist * length
	var clear := head.lerp(pos, minf(_dist, clear_to))
	pos = head.lerp(pos, _dist)
	if short > 0.0:
		# (Felt for with a smaller ball, from where the first one had room: it's touching the
		# wall it was stopped by, and what a ball's in to begin with it goes straight through.)
		ball.radius = 0.22
		q.transform.origin = clear
		q.motion = Vector3(0.0, short * 1.15, 0.0)
		pos += q.motion * space.cast_motion(q)[0]
	for post: Array in Geo.slim.values():
		var off := Vector2(pos.x - post[0].x, pos.z - post[0].z)
		var need: float = post[1] + 0.12
		if post[1] > 0.0 and pos.y < post[2] and off.length() < need:
			off = (off.normalized() if off.length() > 0.001 else Vector2(right.x, right.z)) * need
			pos.x = post[0].x + off.x
			pos.z = post[0].z + off.y
	if close < 0.5:
		_part(pos, at, fwd, right)
	var look := _hang + fwd * 7.0 + right * side * lerpf(0.35, -0.3, tk) + Vector3(0.0, lerpf(1.3, 0.85, tk) - 5.0 * sin(p), 0.0)
	var speed := Vector2(velocity.x, velocity.z).length()
	_open = lerpf(_open, clampf(speed / 6.0, 0.0, 1.6), 1.0 - exp(-delta * 4.0))
	var k := _ease(blend)
	var fov := lerpf(THIRD_FOV + 5.0 * _open, TALK_FOV, tk)
	# In at the eyes.
	var tilt := 0.0
	if close > 0.0:
		_stride += delta * speed * 1.7
		_bob = move_toward(_bob, clampf(speed / 5.0, 0.0, 1.0), delta * 4.0)
		var sway := _bob * (1.0 if Settings.shake else 0.0)
		var eye := at + Vector3(0.0, eye_height(rig) * (1.0 - 0.55 * low) + absf(sin(_stride)) * 0.035 * sway, 0.0) \
			+ right * sin(_stride) * 0.018 * sway + fwd * 0.04
		var c := _ease(close)
		pos = pos.lerp(eye, c)
		look = pos + (look - pos).normalized().slerp(gaze(), c) * 6.0
		fov = lerpf(fov, FIRST_FOV + 3.0 * _open, c)
		tilt = c * (0.12 * low + 0.004 * sin(_stride) * sway)
	cam.near = 0.03 if close > 0.5 else minf(_near, 0.05)
	cam.fov = lerpf(over_fov, fov, k)
	cam.position = over_pos.lerp(pos, k)
	cam.look_at(over_look.lerp(look, k), Vector3.UP)
	if tilt != 0.0:
		cam.rotate_object_local(Vector3.BACK, tilt)
	_keep_body(rig if close > 0.6 else null)

# Whatever slim thing stands between the view and its keeper, or in the middle of where
# they're aiming, nearer than they are: it's asked to be seen through.
func _part(pos: Vector3, at: Vector3, fwd: Vector3, right: Vector3) -> void:
	var to := at - pos
	var far := to.dot(fwd)
	if far < 0.5:
		return
	var off := to.dot(right)
	for post: Array in Geo.slim.values():
		if post[1] <= 0.0 or pos.y > post[2]:
			continue
		var d: Vector3 = post[0] - pos
		var ahead := d.dot(fwd)
		if ahead < 0.0 or ahead > far - 0.15:
			continue
		var aside := d.dot(right)
		var line := off * ahead / far
		if aside > minf(line, 0.0) - post[1] - 0.3 and aside < maxf(line, 0.0) + post[1] + 0.2:
			post[3].stand_aside()

# Their own body out of their own way, while they're looking out of it.
func _keep_body(rig: Node) -> void:
	if rig == _own:
		return
	if _own != null and is_instance_valid(_own):
		(_own as CharacterRig).own_view(false)
	_own = rig
	if rig != null:
		(rig as CharacterRig).own_view(true, seat)

## Which seat's this is (split screen: the other half must still see all of them).
var seat := 0

## What a seat's camera draws: everything but the other seat's floating arms, and, while
## it's in its own keeper's head, not that keeper's body.
func mask() -> int:
	var m := 0xFFFFF & ~(CharacterRig.arms_bit(0) | CharacterRig.arms_bit(1) | CharacterRig.marks_bit(seat))
	if _own != null:
		m = (m | CharacterRig.arms_bit(seat)) & ~CharacterRig.body_bit(seat)
	elif blend < 0.5:
		m |= CharacterRig.marks_bit(seat)
	return m

func let_go() -> void:
	_keep_body(null)

static func _ease(x: float) -> float:
	return x * x * (3.0 - 2.0 * x)
