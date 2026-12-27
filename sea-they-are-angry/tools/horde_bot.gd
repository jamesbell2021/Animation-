class_name HordeBot
extends RefCounted
## A stand-in player for the fast game, for filming it and for soak tests: it aims at
## the nearest creature and holds the trigger, backs away from a crowd, sweeps when
## they close in, rolls out when hurt, and builds a barricade and a drum in the slack
## between waves. It is not clever; a person plays better.
##   game.pilot = HordeBot.ctl  (HordeGame calls it for each seat every frame)

static var _roll_t := {}
static var _built := {}
# Where each was a moment ago, how long it's been walking on the spot, and which way it's
# trying instead (up against a wall, or a stack of creels).
static var _was := {}
static var _stuck := {}
static var _round := {}
# The way its stick was a moment ago, the way it last made up its mind to go and for how long
# yet, and the one it's shooting at.
static var _stick := {}
static var _going := {}
static var _mark := {}
# The next corner on its way to a thief, and how long before it looks again.
static var _corner := {}

# The nearest it could hit from here: not the far side of a house.
# (`mark`: the one it's at already, which it keeps to unless another's a good deal nearer.)
static func _in_sight(swarm: Swarm, here: Vector3, reach: float, mark: int = -1) -> Mob:
	var best: Mob = null
	var best_d := reach
	for o in swarm.mobs:
		if o.state >= Mob.DYING or not swarm._shows(o):
			continue
		var d := Geo.flat_dist(o.pos, here) - (1.2 if o.id == mark else 0.0)
		if d < best_d and (d < 2.0 or swarm._clear(here, o.pos)):
			best_d = d
			best = o
	return best

## How fast it brings its gun round (radians a second), and how near it has to be before it
## fires: nobody's aim is on the next one the moment the last is down.
const TURN := 15.0
const ON_IT := 0.35
## How quickly it goes over from one way to another (a second). It thinks again on every frame,
## and nobody's thumb does: in the thick of them it was off and stopped again ten times a second.
const THUMB := 9.0
const HOLDS := 0.2

static func ctl(game: Node, f: Fighter) -> Dictionary:
	var c := _what_now(game, f)
	var want: Vector3 = c["aim"]
	if want.length() > 0.1 and f.aim.length() > 0.1:
		var off := f.aim.signed_angle_to(want, Vector3.UP)
		if absf(off) > TURN / 60.0:
			c["aim"] = f.aim.rotated(Vector3.UP, signf(off) * TURN / 60.0)
			c["fire"] = c["fire"] and absf(off) < ON_IT
	var key := f.get_instance_id()
	var here := f.global_position
	var held: Array = _going.get(key, [Vector2.ZERO, 0.0])
	held[1] = float(held[1]) - 1.0 / 60.0
	if float(held[1]) <= 0.0:
		held = [c["move"], HOLDS]
	_going[key] = held
	c["move"] = held[0]
	var way: Vector2 = c["move"]
	if way != Vector2.ZERO and Geo.flat_dist(here, _was.get(key, Vector3.INF)) < 0.02:
		_stuck[key] = float(_stuck.get(key, 0.0)) + 1.0 / 60.0
	else:
		_stuck[key] = maxf(0.0, float(_stuck.get(key, 0.0)) - 1.0 / 120.0)
	_was[key] = here
	if float(_stuck[key]) > 0.35:
		_stuck[key] = 0.0
		_round[key] = [way.rotated((1.0 if randf() < 0.5 else -1.0) * randf_range(1.3, 2.4)), 0.8]
	if _round.has(key):
		_round[key][1] = float(_round[key][1]) - 1.0 / 60.0
		if float(_round[key][1]) <= 0.0:
			_round.erase(key)
		elif way != Vector2.ZERO:
			c["move"] = _round[key][0]
	var stick: Vector2 = (_stick.get(key, Vector2.ZERO) as Vector2).lerp(c["move"], 1.0 - exp(-THUMB / 60.0))
	_stick[key] = stick
	c["move"] = stick if stick.length() > 0.12 else Vector2.ZERO
	return c

# Which way to walk to get to somewhere, round whatever's between.
static func _toward(game: Node, f: Fighter, to: Vector3) -> Vector2:
	var key := f.get_instance_id()
	var next: Array = _corner.get(key, [0.0, to])
	next[0] = float(next[0]) - 1.0 / 60.0
	if float(next[0]) <= 0.0:
		next = [0.25, game.field.route(f.global_position, to)[0]]
	_corner[key] = next
	var by: Vector3 = next[1] - f.global_position
	return Vector2(by.x, by.z).normalized() if Vector2(by.x, by.z).length() > 0.1 else Vector2.ZERO

static func _what_now(game: Node, f: Fighter) -> Dictionary:
	var c := HordeInput.blank()
	var swarm: Swarm = game.swarm
	var here := f.global_position
	# The town lost: down the pier to the boat, shooting what's near.
	if game.phase == "flee":
		var goal: Vector3 = game.board_point()
		# Round by the foot of the pier.
		if here.z < 6.0 and absf(here.x) > 1.6:
			goal = Vector3(0.0, 0.0, 5.0)
		elif here.z < 17.0:
			goal = Vector3(0.0, 0.0, 19.0)
		var way := goal - here
		way.y = 0.0
		if here.z < 0.0:
			way = game.field.downhill(game.field.to_quay, here.x, here.z)
		c["move"] = Vector2(way.x, way.z).normalized() if way.length() > 0.9 else Vector2.ZERO
		var near := swarm.nearest(here, 12.0)
		if near != null:
			var a := near.pos - here
			a.y = 0.0
			c["aim"] = a.normalized()
			c["point"] = near.pos
			c["fire"] = true
			c["kick"] = a.length() < 2.0
		return c
	var key := f.get_instance_id()
	# Whoever has one of the seven, before anything else.
	var thief: Mob = null
	for o in swarm.mobs:
		if o.carry >= 0 and o.state < Mob.FLYING and (thief == null or Geo.flat_dist(o.pos, here) < Geo.flat_dist(thief.pos, here)):
			thief = o
	if thief != null:
		# Round the houses after it, shooting whatever's in the way. (It used to make for the
		# sea, to cut it off, and stand at the edge of the quay until it was killed.)
		var off := Geo.flat_dist(thief.pos, here)
		var open := swarm._clear(here, thief.pos)
		if off > 4.0 or not open:
			c["move"] = _toward(game, f, thief.pos)
		var at := thief if open and off < 16.0 else _in_sight(swarm, here, 9.0)
		if at != null:
			var a := at.pos - here
			a.y = 0.0
			c["aim"] = a.normalized()
			c["point"] = at.pos
			c["fire"] = true
			c["kick"] = a.length() < 2.0
		elif c["move"] != Vector2.ZERO:
			c["aim"] = Vector3(c["move"].x, 0.0, c["move"].y)
		c["sweep"] = swarm.in_radius(here, 2.4).size() >= 3
		return c
	var m := _in_sight(swarm, here, 24.0, int(_mark.get(key, -1)))
	_mark[key] = m.id if m != null else -1
	_roll_t[key] = float(_roll_t.get(key, 0.0)) - 1.0 / 60.0
	if m == null and game.phase == "wave" and swarm.nearest(game.swarm.kirk_point, 9.0) != null:
		# Something at the kirk's doors: up there.
		var up: Vector3 = game.field.downhill(game.field.to_kirk, here.x, here.z)
		c["move"] = Vector2(up.x, up.z)
		if up != Vector3.ZERO:
			c["aim"] = up
		return c
	if m == null:
		# Nothing about: drift back toward the middle of the quay, pick up what's lying.
		var home := Vector3(0.0, 0.0, 2.0)
		var best := INF
		for it: Dictionary in game.loot.items:
			var d := Geo.flat_dist(it["pos"], here)
			if (it["pos"] as Vector3).z > 6.0:
				continue
			if d < best and d < 30.0:
				best = d
				home = it["pos"]
		var to := home - here
		to.y = 0.0
		if to.length() > 1.0:
			c["move"] = Vector2(to.x, to.z).normalized()
			c["aim"] = to.normalized()
		return c
	var to_m := m.pos - here
	to_m.y = 0.0
	var d := to_m.length()
	c["aim"] = to_m.normalized()
	c["point"] = m.pos
	c["fire"] = d < 20.0
	# Away from the weight of them, sliding sideways so as not to back into a wall.
	var away := Vector3.ZERO
	var close := 0
	for o: Mob in swarm.in_radius(here, 7.0):
		var v := here - o.pos
		v.y = 0.0
		var l := maxf(v.length(), 0.3)
		away += v / l / l
		if l < 2.6:
			close += 1
	if away.length() > 0.05:
		var side := away.normalized().rotated(Vector3.UP, 1.1 if int(game.time / 4.0) % 2 == 0 else -1.1)
		var go := (away.normalized() + side * 0.9).normalized()
		# Not off the quay.
		var ahead := here + go * 2.0
		# Off the pier: it's a dead end.
		if here.z > 6.0:
			go = (go + Vector3(0.0, 0.0, -1.5)).normalized()
			ahead = here + go * 2.0
		if not game.field.is_open(ahead.x, ahead.z):
			go = side
			ahead = here + go * 2.0
			if not game.field.is_open(ahead.x, ahead.z):
				go = -side
		c["move"] = Vector2(go.x, go.z)
	elif d > 12.0:
		c["move"] = Vector2(to_m.x, to_m.z).normalized() * 0.6
	# Never out along the pier: it's a dead end behind the tower.
	if here.z > 5.0 and absf(here.x) < 8.0:
		c["move"] = Vector2(0.4 if here.x >= 0.0 else -0.4, -1.0).normalized()
	if close >= 3:
		c["sweep"] = true
	elif d < 2.2:
		c["kick"] = true
	if close >= 5 and float(_roll_t[key]) <= 0.0:
		c["roll"] = true
		_roll_t[key] = 1.4
	if game.light.ready_to_take() and swarm.in_radius(m.pos, 4.0).size() >= 5:
		c["light"] = true
	if f.bombs > 0 and swarm.in_radius(m.pos, 3.0).size() >= 6 and d > 5.0:
		c["throw"] = true
	return c
