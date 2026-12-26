class_name Limp
extends RefCounted
## A body gone limp: the parts of a skeleton as weights hung on one another, thrown about by
## the physics. Whoever owns the skeleton makes one (Limp.new, build), lets it go (start) and
## then steps it every physics tick (step): CharacterRig for the keepers, the townspeople and
## the story's creatures, Swarm for the horde.
##
## The engine's own cone joints twist about the wrong way for a limb and flung a body to bits
## (its parts metres apart, spinning a thousand times a second). These are plain ball joints;
## how far each may bend, and how the turning in it dies away, is done here, by turning the
## two parts against each other: nothing is put into the body that wasn't in it.

const LAYER := 32
# Bodies that start against rock get shoved out hard: never let one fly off.
const MAX_SPEED := 11.0
## No part of it whirls faster than this, and none leaves the rest behind faster than that
## (rad/s, m/s).
const MAX_SPIN := 12.0
const MAX_STRAY := 5.0
## A body like a man's: each part's thickness, and how far it swings and twists (degrees;
## JOINTS says it better for these).
const HUMANOID := {
	"hips": [0.13, 0, 0], "spine": [0.12, 25, 10], "chest": [0.14, 25, 10], "neck": [0.06, 30, 20], "head": [0.1, 35, 25],
	"upper_arm": [0.06, 80, 30], "forearm": [0.05, 70, 10], "hand": [0.045, 40, 10],
	"thigh": [0.08, 60, 15], "shin": [0.065, 70, 5], "foot": [0.05, 30, 5],
}
## How far the joints of a body made like a man's go from how it stands at rest, in degrees:
## bent their own way (the least and the most), sideways, and twisted. A knee's own way is
## back; everything else's is forward.
const JOINTS := {
	"spine": [-18, 40, 18, 18], "chest": [-18, 40, 18, 18], "neck": [-30, 40, 28, 30], "head": [-30, 35, 24, 35],
	"upper_arm": [-55, 150, 85, 50], "forearm": [0, 135, 8, 45], "hand": [-50, 50, 20, 10],
	"thigh": [-25, 105, 38, 25], "shin": [0, 135, 4, 8], "foot": [-35, 25, 12, 10],
}
const BENDS_BACK := ["shin"]
## How fast the turning in the joints dies away (a second), in the air and once it's down;
## how fast one bent too far comes back (a second, rad/s); how long the muscles take to let go.
const DRAG := 7.0
const DRAG_DOWN := 18.0
const LIMIT_RATE := 14.0
const LIMIT_SPEED := 9.0
const LET_GO := 0.32
## Thrown hard, what hangs off it is left behind: struck from in front it folds up round the
## blow, from behind it's bent back. How far each joint goes, its own way (degrees); and for
## how long it's held like that before it's only slack (seconds).
const FOLDED := {"spine": 14, "chest": 16, "neck": 16, "head": 12, "upper_arm": 64, "forearm": 24, "thigh": 62, "shin": 36}
const ARCHED := {"spine": -11, "chest": -13, "neck": -18, "head": -14, "upper_arm": -36, "forearm": 20, "thigh": -18, "shin": 46}
const FLUNG := 0.6
## A joint that goes further sideways than this is a ball in a socket (radians).
const BALL := 0.6
## How broad each part is taken to be, at least, when it comes to turning it (metres).
const BROAD := 0.19
## What each part weighs, times the body's `mass`. (The small end parts are heavier than
## they'd be: a light thing on the end of a heavy one jitters.)
const WEIGHTS := {"hips": 1.6, "spine": 1.6, "chest": 1.6, "body": 5.0, "mantle": 3.0, "shin": 0.8, "forearm": 0.8, "foot": 0.8, "hand": 0.8}
const WEIGHT_ELSE := 0.9

## Which parts there are, and what one unit of weight is.
var physics := HUMANOID
var mass := 2.5
## Scales the parts' thickness for a body bigger or smaller than a keeper's.
var thickness := 1.0
var max_speed := MAX_SPEED
## The parts by their bones' names; and in the skeleton's order.
var bodies := {}
var parts: Array[PhysicalBone3D] = []
var sim: PhysicalBoneSimulator3D
## Off the ground still: whoever threw it knows. (At the top of its arc it's hardly moving up
## or down, and was taken to be lying there.)
var flying := false
## Called each time the skeleton has been put where the physics says (for hair and rags).
var after := Callable()

var _skeleton: Skeleton3D
var _joints: Array[Joint] = []
var _lengths: Lengths
var _t := 0.0
var _hold := LET_GO
var _still := 0.0
var _mean := Vector3.ZERO

# One of its joints: which part hangs on which, and how it may bend.
class Joint:
	var part: PhysicalBone3D
	var on: PhysicalBone3D
	# Where the two are in `parts`.
	var c := 0
	var p := 0
	# How the part sits on the other at rest, and how it was bent from that as it went limp.
	var rest := Quaternion.IDENTITY
	var first := Quaternion.IDENTITY
	# What it bends about its own way, and sideways, in its own frame; and how far (radians).
	var axis := Vector3.RIGHT
	var side := Vector3.BACK
	var lo := 0.0
	var hi := 0.0
	var wide := 0.0
	var twist := 0.0
	# How much of a turn is the part's and not what it hangs on; how stiff it is.
	var share := 0.5
	var stiff := 0.0

# Keeps the bones as long as they are: a joint pulled apart in the physics is never seen as a
# limb drawn out like dough.
class Lengths extends SkeletonModifier3D:
	var of: Limp
	var bones := PackedInt32Array()
	var at := PackedVector3Array()

	func _process_modification() -> void:
		var sk := get_skeleton()
		if sk == null:
			return
		for i in bones.size():
			sk.set_bone_pose_position(bones[i], at[i])
		if of != null and of.after.is_valid():
			of.after.call()

## Hang the parts on the skeleton, as it stands now.
func build(skeleton: Skeleton3D) -> void:
	_skeleton = skeleton
	sim = PhysicalBoneSimulator3D.new()
	skeleton.add_child(sim)
	_lengths = Lengths.new()
	_lengths.of = self
	for i in skeleton.get_bone_count():
		var bn := skeleton.get_bone_name(i)
		var part := bn.split(".")[0]
		var spec: Array = physics.get(part, [])
		if spec.is_empty():
			continue
		var length := 0.14
		for c in skeleton.get_bone_children(i):
			length = skeleton.get_bone_rest(c).origin.length()
			break
		var pb := PhysicalBone3D.new()
		pb.bone_name = bn
		sim.add_child(pb)
		var on := _hangs_on(i)
		# (Where it sits first, and only then its joint: a joint is made where the part is when
		# it's asked for, and made any sooner it hinges a limb at the middle of the bone.)
		pb.body_offset = Transform3D(Basis(), Vector3(0.0, length * 0.5, 0.0))
		pb.joint_offset = Transform3D(Basis(), Vector3(0.0, -length * 0.5, 0.0))
		pb.joint_type = PhysicalBone3D.JOINT_TYPE_NONE if on == "" else PhysicalBone3D.JOINT_TYPE_PIN
		if on != "":
			pb.set("joint_constraints/bias", 0.3)
			pb.set("joint_constraints/damping", 1.0)
		var col := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = float(spec[0]) * thickness * 0.85
		cap.height = maxf(length + cap.radius * 0.5, cap.radius * 2.05)
		col.shape = cap
		pb.add_child(col)
		pb.mass = mass * float(WEIGHTS.get(part, WEIGHT_ELSE))
		pb.collision_layer = LAYER
		pb.collision_mask = 1 | 4
		pb.friction = 0.9
		pb.linear_damp = 0.1
		pb.angular_damp = 1.2
		# It turns as hard as flesh does, not as the thin rod that stands for it would: that
		# was whipped round by the least touch of the ground.
		var broad := maxf(length * 0.55, BROAD)
		PhysicsServer3D.body_set_param(pb.get_rid(), PhysicsServer3D.BODY_PARAM_INERTIA, Vector3.ONE * pb.mass * broad * broad)
		bodies[bn] = pb
		parts.append(pb)
		if on != "":
			_joints.append(_joint(bn, on, spec))
			_lengths.bones.append(i)
			_lengths.at.append(skeleton.get_bone_rest(i).origin)
	# (After the physics has had its say.)
	skeleton.add_child(_lengths)

func _joint(bn: String, on: String, spec: Array) -> Joint:
	var part := bn.split(".")[0]
	var j := Joint.new()
	j.part = bodies[bn]
	j.on = bodies[on]
	j.c = parts.find(j.part)
	j.p = parts.find(j.on)
	var g := _skeleton.get_bone_global_rest(_skeleton.find_bone(bn)).basis.get_rotation_quaternion()
	j.rest = _skeleton.get_bone_global_rest(_skeleton.find_bone(on)).basis.get_rotation_quaternion().inverse() * g
	# It bends about a line across it: the way that takes its end forward (a knee's, back).
	var along := g * Vector3.UP
	var ahead := Vector3.FORWARD if part in BENDS_BACK else Vector3.BACK
	var about := along.cross(ahead)
	if about.length() < 0.35:
		about = Vector3.RIGHT - along * along.x
	j.axis = (g.inverse() * about.normalized()).normalized()
	j.side = Vector3.UP.cross(j.axis).normalized()
	var lim: Array = JOINTS[part] if physics == HUMANOID and JOINTS.has(part) else [-spec[1], spec[1], spec[1], spec[2]]
	j.lo = deg_to_rad(float(lim[0]))
	j.hi = deg_to_rad(float(lim[1]))
	j.wide = deg_to_rad(float(lim[2]))
	j.twist = deg_to_rad(float(lim[3]))
	var trunk := part in ["spine", "chest", "neck", "head"]
	j.share = 0.5 if trunk else 0.8
	j.stiff = 1.5 if trunk else 0.0
	return j

# The nearest bone above this one with a part of its own, or "" for the first of them all.
func _hangs_on(i: int) -> String:
	var p := _skeleton.get_bone_parent(i)
	while p >= 0:
		if physics.has(_skeleton.get_bone_name(p).split(".")[0]):
			return _skeleton.get_bone_name(p)
		p = _skeleton.get_bone_parent(p)
	return ""

## Let it go: it carries on the way it was going (m/s), as bent as it was.
func start(going: Vector3 = Vector3.ZERO) -> void:
	sim.influence = 1.0
	sim.physical_bones_start_simulation()
	_t = 0.0
	_hold = LET_GO
	_still = 0.0
	_mean = going
	for pb in parts:
		pb.linear_velocity = going
	for j in _joints:
		j.first = (_turn_of(j.on) * j.rest).inverse() * _turn_of(j.part)

## What it weighs altogether: a blow of this much (kg·m/s) for every metre a second it's to
## be sent off at.
func weight() -> float:
	var all := 0.0
	for pb in parts:
		all += pb.mass
	return all

## A blow (kg·m/s) goes through the whole of it, most where it lands: put into the one part
## alone it wrenched that away and left the body where it stood.
func push(impulse: Vector3, at_bone: String = "chest") -> void:
	if impulse == Vector3.ZERO or parts.is_empty():
		return
	_still = 0.0
	var hit: PhysicalBone3D = bodies.get(at_bone, parts[0])
	var at := hit.global_position
	var all := 0.0
	var felt := 0.0
	var share := PackedFloat32Array()
	for pb in parts:
		var s := lerpf(1.45, 0.6, clampf(pb.global_position.distance_to(at) / 0.9, 0.0, 1.0))
		share.append(s)
		all += pb.mass
		felt += pb.mass * s
	var dv := impulse / maxf(all, 0.01)
	_mean += dv
	for i in parts.size():
		parts[i].linear_velocity += dv * share[i] * all / felt

## Thrown this way, and its arms and legs trail after it. `hard`: 0 (not so you'd see) to 1.
func fling(way: Vector3, hard: float = 1.0) -> void:
	way.y = 0.0
	if physics != HUMANOID or hard <= 0.0 or way.length() < 0.01:
		return
	var into := way.normalized().dot(faces())
	var pose := ARCHED if into > 0.0 else FOLDED
	for j in _joints:
		var part: String = j.part.bone_name.split(".")[0]
		if pose.has(part):
			# (No two the same, nor one arm as the other.)
			var bend := deg_to_rad(float(pose[part])) * randf_range(0.55, 1.3) * hard * lerpf(0.45, 1.0, absf(into))
			j.first = Quaternion(j.axis, clampf(bend, j.lo, j.hi))
	_t = 0.0
	_hold = FLUNG
	_still = 0.0

## Turn the whole of it over as it goes (rad/s, about its middle).
func tumble(spin: Vector3) -> void:
	_still = 0.0
	var c := middle()
	for pb in parts:
		pb.angular_velocity = spin
		pb.linear_velocity += spin.cross(pb.global_position - c)

## Send its middle this way (m/s), however its parts are swinging about it.
func steer(v: Vector3, hold: float = 1.0) -> void:
	_still = 0.0
	var by := (v - going()) * hold
	for pb in parts:
		pb.linear_velocity += by

## How fast its middle is going.
func going() -> Vector3:
	var all := 0.0
	var v := Vector3.ZERO
	for pb in parts:
		v += pb.linear_velocity * pb.mass
		all += pb.mass
	return v / maxf(all, 0.01)

## Where its middle is.
func middle() -> Vector3:
	var all := 0.0
	var p := Vector3.ZERO
	for pb in parts:
		p += pb.global_position * pb.mass
		all += pb.mass
	return p / maxf(all, 0.01)

## The lowest any part of it is.
func lowest() -> float:
	var y := INF
	for pb in parts:
		y = minf(y, pb.global_position.y)
	return y

## Which way it lies, head from hips, flat.
func lies() -> Vector3:
	if not bodies.has("head") or not bodies.has("hips"):
		return Vector3.FORWARD
	var d: Vector3 = bodies["head"].global_position - bodies["hips"].global_position
	d.y = 0.0
	return d.normalized() if d.length() > 0.01 else Vector3.FORWARD

## Which way the first of its parts looks, flat.
func faces() -> Vector3:
	if parts.is_empty():
		return Vector3.FORWARD
	var g := _skeleton.get_bone_global_rest(_skeleton.find_bone(parts[0].bone_name)).basis.get_rotation_quaternion()
	var d := parts[0].global_basis.orthonormalized() * (g.inverse() * Vector3.BACK)
	d.y = 0.0
	return d.normalized() if d.length() > 0.05 else Vector3.FORWARD

## Lying on its back, or on its face (which way its chest looks).
func face_up() -> bool:
	var bn := "chest" if bodies.has("chest") else "hips"
	if not bodies.has(bn):
		return true
	var g := _skeleton.get_bone_global_rest(_skeleton.find_bone(bn)).basis.get_rotation_quaternion()
	return ((bodies[bn] as Node3D).global_basis.orthonormalized() * (g.inverse() * Vector3.BACK)).y > 0.0

## How it gets up from where it lies, with a get-up clip (`clips`: what animate.py says of
## them; `size`: the scale its owner is at): which clip, off its back or its front; which way
## to face; and where to stand its owner so that the clip's first frame lies where the body
## does. Empty when there's no clip for it.
func rising(clips: Dictionary, size: float = 1.0) -> Dictionary:
	if not bodies.has("hips") or not bodies.has("head"):
		return {}
	var up := face_up()
	var clip := "getup_back" if up else "getup_front"
	if not clips.has(clip):
		return {}
	var hips: Vector3 = bodies["hips"].global_transform * (bodies["hips"] as PhysicalBone3D).body_offset.affine_inverse().origin
	# Off its back it ends facing its feet; off its front, where its head was.
	var d := -lies() if up else lies()
	var off: Array = clips[clip].get("hips", [0.0, 0.0, 0.0])
	var root := hips - d.cross(Vector3.UP) * float(off[0]) * size + d * float(off[2]) * size
	return {"clip": clip, "facing": d, "root": Vector3(root.x, hips.y, root.z)}

## Stop it as it lies: the skeleton keeps the pose it has come to, and the weights go. (What
## was playing on the skeleton must be stopped first, or it'll have it back.)
func freeze() -> void:
	if _skeleton != null and is_instance_valid(_skeleton):
		var here := _skeleton.global_transform.affine_inverse()
		for k in parts.size():
			var pb := parts[k]
			var i := _skeleton.find_bone(pb.bone_name)
			var p := _skeleton.get_bone_parent(i)
			var over := _skeleton.get_bone_global_pose(p) if p >= 0 else Transform3D.IDENTITY
			var own := over.affine_inverse() * (here * pb.global_transform * pb.body_offset.affine_inverse())
			_skeleton.set_bone_pose_rotation(i, own.basis.get_rotation_quaternion())
			if k == 0:
				_skeleton.set_bone_pose_position(i, own.origin)
	free_parts()

## Whether it has been lying still for a while.
func settled() -> bool:
	return _still > 0.5

static func _turn_of(pb: PhysicalBone3D) -> Quaternion:
	return pb.global_basis.get_rotation_quaternion()

# A turn as a line to turn about, as long as the angle.
static func _turn_vector(q: Quaternion) -> Vector3:
	if q.w < 0.0:
		q = -q
	var v := Vector3(q.x, q.y, q.z)
	var l := v.length()
	return v * (2.0 * atan2(l, q.w) / l) if l > 0.0001 else Vector3.ZERO

## Every physics tick while it's limp.
func step(delta: float) -> void:
	_t += delta
	var n := parts.size()
	var turns: Array[Quaternion] = []
	var spins := PackedVector3Array()
	var speeds := PackedVector3Array()
	var most := 0.0
	var all := 0.0
	var mean := Vector3.ZERO
	for pb in parts:
		turns.append(_turn_of(pb))
		var w := pb.angular_velocity
		var v := pb.linear_velocity
		spins.append(w)
		speeds.append(v)
		mean += v * pb.mass
		all += pb.mass
		most = maxf(most, v.length() + 0.15 * w.length())
	mean /= maxf(all, 0.01)
	_mean = mean
	# Lying still: left alone, until something moves it.
	_still = _still + delta if most < 0.35 else 0.0
	if _still > 0.6:
		return
	var tone := 1.0 - smoothstep(_hold * 0.4 if _hold > LET_GO else 0.0, _hold, _t)
	# (Down, it lies: the ground takes the last of the flailing out of it.)
	var down := not flying and _t > LET_GO and absf(mean.y) < 1.0
	var keep := exp(-(DRAG_DOWN if down else DRAG) * delta)
	for j in _joints:
		var rest := turns[j.p] * j.rest
		var d := rest.inverse() * turns[j.c]
		if d.w < 0.0:
			d = -d
		var was := spins[j.c] - spins[j.p]
		var want := was * keep
		# How it's twisted about its own length, and swung from how it sits at rest.
		var twisted := 2.0 * atan2(d.y, d.w)
		var tl := sqrt(d.y * d.y + d.w * d.w)
		var swing := d * Quaternion(0.0, -d.y / tl, 0.0, d.w / tl) if tl > 0.0001 else d
		var s := Vector3(swing.x, swing.y, swing.z)
		var sl := s.length()
		var bent := s * (2.0 * atan2(sl, swing.w) / sl) if sl > 0.0001 else Vector3.ZERO
		var f := bent.dot(j.axis)
		var a := bent.dot(j.side)
		var to_f := clampf(f, j.lo, j.hi)
		var to_a := clampf(a, -j.wide, j.wide)
		if j.wide > BALL:
			# A shoulder or a hip goes as far as it can one way or the other, not both at once.
			var r := Vector2(f / (j.hi if f >= 0.0 else -j.lo), a / j.wide).length()
			if r > 1.0:
				to_f = f / r
				to_a = a / r
		# (Swung right round, there's no telling how far it's twisted: put right for that, an arm
		# flung up behind the head was wrung one way and the other for as long as it lay there.)
		var sure := smoothstep(0.30, 0.65, tl)
		var over := j.axis * (to_f - f) + j.side * (to_a - a) + Vector3.UP * (clampf(twisted, -j.twist, j.twist) - twisted) * sure
		# The muscles let go in a moment, not at once; the back is never quite slack.
		if tone > 0.0:
			want = want.lerp(rest * _turn_vector(j.first * d.inverse()) * 12.0, tone * 0.5)
		elif j.stiff > 0.0:
			want -= rest * (bent + Vector3.UP * twisted * sure) * j.stiff
		var ol := over.length()
		if ol > 0.001:
			var way := rest * (over / ol)
			var back := minf(ol * LIMIT_RATE, LIMIT_SPEED + ol * 4.0)
			var now := want.dot(way)
			if now < back:
				want += way * (back - now)
		var change := want - was
		spins[j.c] += change * j.share
		spins[j.p] -= change * (1.0 - j.share)
	mean = mean.limit_length(max_speed)
	var lying := exp(-3.0 * delta) if down else 1.0
	for i in n:
		var pb := parts[i]
		pb.angular_velocity = spins[i].limit_length(MAX_SPIN) * lying
		var v := mean + (speeds[i] - mean).limit_length(MAX_STRAY)
		if v != speeds[i]:
			pb.linear_velocity = v

## Done with: the skeleton is its own again.
func free_parts() -> void:
	if sim != null and is_instance_valid(sim):
		sim.physical_bones_stop_simulation()
		sim.queue_free()
	sim = null
	if _lengths != null and is_instance_valid(_lengths):
		_lengths.of = null
		_lengths.queue_free()
	_lengths = null
	after = Callable()
	bodies.clear()
	parts.clear()
	_joints.clear()
