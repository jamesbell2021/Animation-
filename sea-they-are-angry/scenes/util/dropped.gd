class_name Dropped
extends Node3D
## Something that was in somebody's hands when they were knocked off their feet. It falls
## from the hand, turning over as it goes, and lies where it lands, never far from them; as
## they get up it comes back to the hand. That's only how it looks: they have it all the
## while, as far as the game goes.
##
## Dropped.let_go(what, by, near) has it fall; come_back(delta, hand), each frame, brings it
## back, and says when it's there and is only the hand's again.
##
## It's two weights, its ends, at the length of it apart. (A box of the engine's own as thin
## as a pole went straight through the ground.)

const GRAVITY := 9.8
## It never lies further from them than this (m, flat).
const FAR := 1.5
## How long it takes to come back to the hand (s).
const BACK := 0.38
## From further off than this, or up out of the sea, nobody sees it come: it's in the hand.
const TOO_FAR := 3.2
## The fastest an end of it leaves the hand (m/s): a limp arm whips a long pole about.
const FASTEST := 3.8
## How much of a bounce is left in it, and how fast it stops sliding (a second).
const BOUNCE := 0.22
const GRIP := 9.0
const WALLS := 1 | 4

var thing: Node3D
## Where the one who dropped it lies: gives a place in the world.
var near := Callable()

var _home := Transform3D.IDENTITY
var _from := Transform3D.IDENTITY
var _back := 0.0
## Its ends, in the world, and how each is moving.
var _ends: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _going: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _down: Array[bool] = [false, false]
var _long := 1.0
## Half as thick as it is.
var _thick := 0.03
## In its own frame: its middle, which way it's long, and which way it's broad.
var _middle := Vector3.ZERO
var _along := Vector3.FORWARD
var _broad := Vector3.UP
var _turn := Basis.IDENTITY
var _size := Vector3.ONE

## Let `what` go from the hand it's in, into the world `by` is in. `was` and `ago` say where
## it was a moment before (s), for how it's moving as it's let go.
static func let_go(what: Node3D, by: Node3D, where: Callable, was: Transform3D = Transform3D.IDENTITY, ago: float = 0.0) -> Dropped:
	var room := Held.room(what)
	if by.get_parent() == null or room.size == Vector3.ZERO:
		return null
	var d := Dropped.new()
	d.name = "Dropped"
	d.thing = what
	d.near = where
	d._home = what.transform
	var now := what.global_transform
	d._size = now.basis.get_scale()
	d._turn = now.basis.orthonormalized()
	var size := room.size * d._size
	var longest := size.max_axis_index()
	var least := size.min_axis_index()
	var broad := 3 - longest - least if longest != least else (longest + 1) % 3
	d._long = maxf(size[longest], 0.12)
	d._thick = clampf(size[least] * 0.5, 0.015, 0.06)
	d._middle = room.get_center()
	d._along = Vector3.ZERO
	d._along[longest] = 1.0
	d._broad = Vector3.ZERO
	d._broad[broad] = 1.0
	for i in 2:
		var end := d._middle + d._along * room.size[longest] * (0.5 if i == 1 else -0.5)
		d._ends[i] = now * end
		if ago > 0.0:
			d._going[i] = ((now * end - was * end) / ago).limit_length(FASTEST)
	by.get_parent().add_child(d)
	# An end of it that's in a wall or a bank as it leaves the hand comes out of it first.
	var space := d.get_world_3d().direct_space_state
	for i in 2:
		var into := d._ends[i] - now.origin
		if into.length() > 0.05:
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(now.origin, d._ends[i], WALLS))
			if hit:
				var back: Vector3 = (hit["position"] as Vector3) + (hit["normal"] as Vector3) * d._thick * 1.5 - d._ends[i]
				d._ends[0] += back
				d._ends[1] += back
	what.top_level = true
	what.global_transform = now
	return d

func _physics_process(delta: float) -> void:
	if not is_instance_valid(thing):
		queue_free()
		return
	if _back > 0.0 or delta <= 0.0:
		return
	var from: Array[Vector3] = [_ends[0], _ends[1]]
	var to: Array[Vector3] = [_ends[0], _ends[1]]
	# After them, if they've gone further than it has.
	var pull := Vector3.ZERO
	if near.is_valid():
		var off: Vector3 = (_ends[0] + _ends[1]) * 0.5 - (near.call() as Vector3)
		off.y = 0.0
		var past := off.length() - FAR
		if past > 0.0:
			pull = -off.normalized() * minf(past * 4.0, 5.0) * delta
	for i in 2:
		_going[i].y -= GRAVITY * delta
		if from[i].y < Terrain.SEA_LEVEL:
			# In the sea it slows, and goes down no faster than things do.
			_going[i] *= 1.0 - minf(1.0, delta * 5.0)
			_going[i].y = maxf(_going[i].y, -0.5)
		to[i] = from[i] + _going[i] * delta + pull
	_down = [false, false]
	var space := get_world_3d().direct_space_state
	for turn in 3:
		# As long as it is, and out of the ground at both ends and in the middle.
		var d := to[1] - to[0]
		var gap := d.length()
		if gap > 0.0001:
			d *= (gap - _long) / gap * 0.5
			to[0] += d
			to[1] -= d
		for i in 2:
			to[i] = _clear(space, from[i], to[i], i)
	var mid := (to[0] + to[1]) * 0.5
	var over := _ground(space, mid, 0.5)
	if over > mid.y:
		for i in 2:
			to[i].y += over - mid.y
	for i in 2:
		var v := (to[i] - from[i]) / delta
		if _down[i]:
			var hold := exp(-GRIP * delta)
			v = Vector3(v.x * hold, maxf(0.0, -_going[i].y) * BOUNCE if _going[i].y < -1.2 else 0.0, v.z * hold)
		_going[i] = v.limit_length(9.0)
		_ends[i] = to[i]
	_lay(delta)

# How high its underside may come at a place: the ground's height there (and its own
# thickness), or -INF. `up` is how far above to look from.
func _ground(space: PhysicsDirectSpaceState3D, p: Vector3, up: float) -> float:
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * up, p + Vector3.DOWN * (_thick + 0.02), WALLS))
	return (hit["position"] as Vector3).y + _thick if hit else -INF

func _clear(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, i: int) -> Vector3:
	# Nothing gets in its way unfelt, however fast it's going.
	var way := to - from
	if way.length_squared() > 0.000001:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to + way.normalized() * _thick, WALLS))
		if hit:
			var n: Vector3 = hit["normal"]
			var deep := ((hit["position"] as Vector3) + n * _thick - to).dot(n)
			if deep > 0.0:
				to += n * deep
			if n.y > 0.5:
				_down[i] = true
	var over := _ground(space, to, maxf(0.35, from.y - to.y + 0.1))
	if over > to.y - 0.001:
		to.y = over
		_down[i] = true
	return to

# Put it where its ends are. It keeps the turn it had about its own length, and once it's
# down rolls over on its flat.
func _lay(delta: float) -> void:
	var now := (_turn * _along).normalized()
	var want := (_ends[1] - _ends[0]).normalized()
	if want.length() > 0.5 and now.dot(want) > -0.999:
		_turn = Basis(Quaternion(now, want)) * _turn
	if _down[0] and _down[1]:
		var broad := (_turn * _broad).normalized()
		var level := Vector3(broad.x, 0.0, broad.z)
		level = (level - want * level.dot(want))
		if level.length() > 0.05:
			var off := broad.signed_angle_to(level.normalized(), want)
			_turn = Basis(want, off * (1.0 - exp(-delta * 9.0))) * _turn
	_turn = _turn.orthonormalized()
	var basis_now := _turn * Basis.from_scale(_size)
	thing.global_transform = Transform3D(basis_now, (_ends[0] + _ends[1]) * 0.5 - basis_now * _middle)

## Whether it's lying still.
func at_rest() -> bool:
	return _down[0] and _down[1] and _going[0].length() < 0.1 and _going[1].length() < 0.1

## Back to where the hand would have it (`hand`, in the world). True once it's there, and it's
## the hand's again: this is done with.
func come_back(delta: float, hand: Transform3D) -> bool:
	if not is_instance_valid(thing):
		queue_free()
		return true
	if _back <= 0.0:
		_from = thing.global_transform
		if _from.origin.distance_to(hand.origin) > TOO_FAR or (_ends[0].y + _ends[1].y) * 0.5 < Terrain.SEA_LEVEL:
			_back = 1.0
	_back += delta / BACK
	if _back >= 1.0:
		done()
		return true
	var k := smoothstep(0.0, 1.0, _back)
	var at := _from.orthonormalized().interpolate_with(hand.orthonormalized(), k)
	thing.global_transform = Transform3D(at.basis * Basis.from_scale(_size), at.origin)
	return false

## The hand has it as it did, wherever it lay.
func done() -> void:
	if is_instance_valid(thing):
		thing.top_level = false
		thing.transform = _home
	thing = null
	queue_free()
