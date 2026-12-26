class_name Vault
extends RefCounted
## A creature getting over something in its way: a fence, the camp's wire, sandbags. It never
## goes through. One that crawls (a squid, a crab) goes up the near side of it nose first,
## along the top and down the far side; one on two legs heaves itself up, flops over the top on
## its belly and finds its feet again beyond.
##
## Enemy.clamber looks for something to get over, and steps this till it's done.

## What stands no higher than this can be got over (the camp's wire, and not its huts);
## anything else is to be gone round.
const HIGHEST := 2.45
## What's lower than this is nothing to them.
const STEP := 0.2
## The furthest across it can be.
const BROADEST := 3.0
## How fast they go, along the way they go (m/s).
const PACE := 1.7
const PACE_CRAWLING := Balance.SQUID_CLIMB_SPEED
## The hips of one on two legs, about which it goes over.
const HIPS := 0.92

## Which way it's going.
var dir := Vector3.ZERO
## How high off the ground it is, and how far it's tipped (radians; up is its nose up).
var lift := 0.0
var tilt := 0.0
var done := false
## What it tips about, above its feet.
var pivot := HIPS

# The way it goes: how far along, how high and how tipped, point by point.
var _along := PackedFloat32Array()
var _high := PackedFloat32Array()
var _tip := PackedFloat32Array()
var _leg := 0
var _in_leg := 0.0
var _pace := PACE

## How high what's at `p` stands above the ground: 0 for nothing there, INF for what can't be
## got over.
static func stands(world: World3D, p: Vector3) -> float:
	var g := Terrain.height_at(p.x, p.z)
	var top := Vector3(p.x, g + HIGHEST, p.z)
	var space := world.direct_space_state
	var up_there := PhysicsPointQueryParameters3D.new()
	up_there.position = top
	up_there.collision_mask = 4
	if not space.intersect_point(up_there, 1).is_empty():
		return INF
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(top, Vector3(p.x, g + 0.1, p.z), 4))
	if hit.is_empty():
		return 0.0
	return maxf(0.0, (hit["position"] as Vector3).y - g) if hit["collider"] is Structure else INF

## Over whatever's `reach` ahead of `p`, going `way`: null if there's nothing there, or if
## it can't be got over. `broad` is how big round the creature is.
static func over(world: World3D, p: Vector3, way: Vector3, reach: float, broad: float, crawls: bool) -> Vault:
	var top := stands(world, p + way * reach)
	if top < STEP or is_inf(top):
		return null
	var near := reach
	while near > 0.05 and stands(world, p + way * (near - 0.08)) >= STEP:
		near -= 0.08
	var far := reach
	while true:
		var h := stands(world, p + way * (far + 0.08))
		if h < STEP:
			break
		far += 0.08
		if is_inf(h) or far - near > BROADEST:
			return null
		top = maxf(top, h)
	# Room to come down in, on the other side.
	if stands(world, p + way * (far + broad + 0.35)) >= STEP:
		return null
	var v := Vault.new()
	v.dir = way
	if crawls:
		v.pivot = 0.25
		v._pace = PACE_CRAWLING
		v._go(0.0, 0.0, 0.0)
		v._go(maxf(0.02, near - broad - 0.05), 0.0, 0.45)
		v._go(maxf(0.04, near - broad * 0.85), minf(0.35, top * 0.4), 1.2)
		v._go(maxf(0.06, near - broad * 0.7), top - 0.1, 1.2)
		v._go(maxf(0.1, near), top + 0.08, 0.2)
		v._go(maxf(0.12, far), top + 0.08, -0.25)
		v._go(far + broad * 0.7, top - 0.1, -1.2)
		v._go(far + broad * 0.85, minf(0.3, top * 0.4), -1.1)
		v._go(far + broad + 0.3, 0.0, 0.0)
	else:
		var up := maxf(0.0, top + 0.18 - HIPS)
		v._go(0.0, 0.0, 0.0)
		v._go(maxf(0.02, near - 0.42), 0.0, -0.25)
		v._go(maxf(0.06, near - 0.2), up, -0.7)
		v._go(maxf(0.1, (near + far) * 0.5), up + 0.06, -1.3)
		v._go(far + 0.6, up, -1.45)
		v._go(far + 1.3, 0.0, -0.35)
		v._go(far + 1.55, 0.0, 0.0)
	return v

func _go(along: float, high: float, tip: float) -> void:
	_along.append(maxf(along, _along[-1] if not _along.is_empty() else 0.0))
	_high.append(high)
	_tip.append(tip)

## On a bit: gives how fast it's going over the ground (m/s, along `dir`).
func step(delta: float) -> float:
	var was := _where()
	var left := _pace * delta
	while left > 0.0 and not done:
		var long := maxf(0.05, Vector2(_along[_leg + 1] - _along[_leg], _high[_leg + 1] - _high[_leg]).length())
		if _in_leg * long + left < long:
			_in_leg += left / long
			break
		left -= long * (1.0 - _in_leg)
		_in_leg = 0.0
		_leg += 1
		done = _leg >= _along.size() - 1
	if done:
		lift = 0.0
		tilt = 0.0
		return (_along[-1] - was) / maxf(delta, 0.0001)
	var k := smoothstep(0.0, 1.0, _in_leg)
	lift = lerpf(_high[_leg], _high[_leg + 1], _in_leg)
	tilt = lerpf(_tip[_leg], _tip[_leg + 1], k)
	return (_where() - was) / maxf(delta, 0.0001)

func _where() -> float:
	return lerpf(_along[_leg], _along[_leg + 1], _in_leg) if _leg < _along.size() - 1 else _along[-1]

## Where that puts its model, in its own space.
static func tipped(by: float, about: float) -> Transform3D:
	var b := Basis(Vector3.RIGHT, by)
	var hips := Vector3(0.0, about, 0.0)
	return Transform3D(b, hips - b * hips)
