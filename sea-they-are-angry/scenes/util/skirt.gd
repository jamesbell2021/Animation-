class_name Skirt
extends RefCounted
## Walking round what's in the way: a lamp post, a crate, the corner of a wall, the lip of the
## crag. The way across the town or the rock is worked out from a map that knows the houses and
## not the small things standing about; whoever's following it feels a little ahead as they go,
## and goes round what they'd have walked into, keeping to the side they began on.
##
## Each who walks has one of these, and asks it which way to go: the helpers, the townsfolk and
## the creatures.

## How far ahead they feel (metres), how broad they are, and how high up.
const FEELS := 0.95
const BROAD := 0.29
const WAIST := 0.64
## How often (seconds).
const EVERY := 0.09
## How far off their way they'll try, the least first (radians).
const TURNS := [0.4, 0.75, 1.1, 1.5, 1.95, 2.4]
## Having gone to one side, they keep to it this long after the last thing in the way.
const KEEPS := 0.9
## How quickly they come round to it (a second).
const COMES := 11.0

## The one feeling (left out of it).
var me: Array[RID] = []
## What isn't in the way, though it's solid: a fence, to one who gets over it (called with what
## they'd come up against; true if they go on at it).
var go_at := Callable()

var _side := 0.0
var _kept := 0.0
var _in := 0.0
var _want := 0.0
var _veer := 0.0
var _waist := WAIST
var _q := PhysicsShapeQueryParameters3D.new()

func _init(who: CollisionObject3D = null, p_go_at: Callable = Callable(), broad: float = BROAD) -> void:
	if who != null:
		me = [who.get_rid()]
	go_at = p_go_at
	_waist = maxf(WAIST, broad + 0.34)
	var ball := SphereShape3D.new()
	ball.radius = broad
	_q.shape = ball
	_q.collision_mask = 1 | 4

## They've got no further for a while: try the other way about.
func other_side() -> void:
	_side = -_side if _side != 0.0 else 1.0
	_kept = KEEPS * 1.5
	_in = 0.0

func forget() -> void:
	_side = 0.0
	_kept = 0.0
	_want = 0.0
	_veer = 0.0
	_in = 0.0

## Which way to go from `p`, `way` (x, z) being straight to where they're going, `left` metres
## off: as long as `way` is, and turned as much as it takes.
func round(world: World3D, p: Vector3, way: Vector2, left: float, delta: float) -> Vector2:
	if way.length_squared() < 0.0001:
		return way
	_kept = maxf(0.0, _kept - delta)
	_in -= delta
	if _in <= 0.0:
		_in = EVERY
		_want = _feel(world.direct_space_state, p, way.normalized(), minf(FEELS, left))
	_veer = lerpf(_veer, _want, 1.0 - exp(-delta * COMES))
	return way.rotated(_veer)

## Whether there's nothing at all between `p` and `q`.
func open(world: World3D, p: Vector3, q: Vector3) -> bool:
	var to := Vector2(q.x - p.x, q.z - p.z)
	var far := to.length()
	var at := p
	while far > 0.12:
		var reach := minf(far, FEELS)
		if not _free(world.direct_space_state, at, to.normalized(), reach):
			return false
		at.x += to.normalized().x * reach
		at.z += to.normalized().y * reach
		at.y = Terrain.height_at(at.x, at.z)
		far -= reach
	return true

func _feel(space: PhysicsDirectSpaceState3D, p: Vector3, way: Vector2, reach: float) -> float:
	if reach < 0.12 or _free(space, p, way, reach):
		if _kept <= 0.0:
			_side = 0.0
		return 0.0
	# (Neither side's been begun on: whichever takes them the less out of their way.)
	var first := _side if _side != 0.0 else 1.0
	for t: float in TURNS:
		if _free(space, p, way.rotated(t * first), reach):
			_side = first
			_kept = KEEPS
			return t * first
		if _side == 0.0 and _free(space, p, way.rotated(-t), reach):
			_side = -1.0
			_kept = KEEPS
			return -t
	# Shut in on that side: the other.
	for t: float in TURNS:
		if _free(space, p, way.rotated(-t * first), reach):
			_side = -first
			_kept = KEEPS
			return -t * first
	return _want

# Whether they can walk `reach` that way.
func _free(space: PhysicsDirectSpaceState3D, p: Vector3, way: Vector2, reach: float) -> bool:
	if Terrain.walkable(p.x, p.z):
		for k: float in [0.4, 0.75]:
			var g := Vector2(p.x, p.z) + way * reach * k
			if not Terrain.walkable(g.x, g.y):
				return false
	var to := Vector2(p.x, p.z) + way * reach
	# (Along the ground, up or down as it goes. The bridge and the decks are over it.)
	var rise := clampf(Terrain.height_at(to.x, to.y) - p.y, -reach, reach) if absf(Terrain.height_at(p.x, p.z) - p.y) < 0.4 else 0.0
	for again in 2:
		_q.transform = Transform3D(Basis.IDENTITY, p + Vector3(0.0, _waist, 0.0))
		_q.motion = Vector3(to.x - p.x, rise, to.y - p.z)
		_q.exclude = me
		var got := space.cast_motion(_q)
		if got[0] >= 0.999:
			return true
		# What is it?
		_q.transform.origin += _q.motion * got[1]
		_q.motion = Vector3.ZERO
		var ground := false
		for hit: Dictionary in space.intersect_shape(_q, 4):
			var o: Object = hit["collider"]
			if (o as Node).name == &"Ground":
				# (Whether that can be walked on, Terrain says. It's never felt again.)
				ground = true
				me.append(hit["rid"])
			elif not go_at.is_valid() or not go_at.call(o):
				return false
		if not ground:
			return true
	return true
