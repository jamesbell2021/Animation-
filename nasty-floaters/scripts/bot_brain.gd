class_name BotBrain
extends RefCounted
## A simple AI captain. It "presses" the same inputs a player does (sail, rudder, fire counters),
## so bots obey exactly the same rules as people. Good enough to fill a small class to 20 ships
## and to test the game alone.
##
## Priorities: flee to port when badly hurt > fight a nearby enemy > grab nearby loot >
## run cargo between the ports > shop when docked with gold.

var rng := RandomNumberGenerator.new()
var target_id := -1
var think_t := 0.0
var stuck_t := 0.0
var reverse_t := 0.0
var reverse_dir := 1.0
var aggression := 0.5
var aim_error := 0.0


func _init(seed_value: int) -> void:
	rng.seed = seed_value
	aggression = rng.randf_range(0.2, 0.9)   # some bots are traders, some are bloodthirsty
	aim_error = rng.randf_range(0.08, 0.25)


func think(sim: Sim, s: SimShip, dt: float) -> void:
	think_t -= dt
	if think_t <= 0.0:
		think_t = rng.randf_range(0.6, 1.2)
		target_id = _pick_target(sim, s)

	var goal := Vector2.ZERO
	var want_sail := 3
	var target: SimShip = sim.ships.get(target_id)
	if target != null and not target.alive:
		target = null

	var hurt := s.hp < s.max_hp() * 0.35
	if hurt:
		goal = sim.map.docks[_nearest_port(sim, s.pos)]
		target = null
	elif target != null:
		goal = _engage(s, target)
	else:
		var loot := _nearby_loot(sim, s)
		if loot != Vector2.INF:
			goal = loot
		elif s.cargo:
			goal = sim.map.docks[_destination(sim, s)]
		else:
			goal = sim.map.docks[_nearest_port(sim, s.pos)]

	# Slow down to dock.
	for i in sim.map.docks.size():
		var dd := s.pos.distance_to(sim.map.docks[i])
		if goal == sim.map.docks[i]:
			if dd < C.DOCK_RADIUS * 0.8:
				want_sail = 0
			elif dd < 220.0:
				want_sail = 1

	# When docked: shop, then leave once the cargo is aboard and the hull is repaired.
	if s.docked >= 0:
		_shop(sim, s)
		if s.cargo and s.hp >= s.max_hp() * 0.95:
			goal = sim.map.docks[1 - s.docked]
			want_sail = 3

	var desired := (goal - s.pos).angle()
	var rudder := clampf(angle_difference(s.rot, desired) * 2.5, -1.0, 1.0)
	rudder += _avoid_land(sim, s)
	if absf(angle_difference(s.rot, desired)) > 1.2 and want_sail == 3:
		want_sail = 2   # take in some sail to turn tighter

	# Unstick: if pinned against something, back off by turning hard.
	if s.speed < 6.0 and want_sail > 0 and s.docked < 0:
		stuck_t += dt
	else:
		stuck_t = 0.0
	if stuck_t > 1.5:
		stuck_t = 0.0
		reverse_t = 1.6
		reverse_dir = 1.0 if rng.randf() < 0.5 else -1.0
	if reverse_t > 0.0:
		reverse_t -= dt
		rudder = reverse_dir

	s.in_sail = want_sail
	s.in_rudder = clampf(rudder, -1.0, 1.0)

	# Broadsides: fire a side when the target sits in its arc and range.
	if target != null:
		var rel := target.pos - s.pos
		var dist := rel.length()
		if dist < C.BALL_SPEED * C.BALL_FLIGHT * 0.95:
			for side in 2:
				var a := absf(angle_difference(C.side_dir(s.rot, side).angle(), rel.angle()))
				if a < 0.3 + aim_error and s.reload[side] <= 0.0:
					s.in_fire[side] += 1
		# Drop a keg when being chased.
		if s.mines > 0 and dist < 70.0 and rel.dot(Vector2.from_angle(s.rot)) < 0.0 and rng.randf() < 0.05:
			s.in_mine += 1


func _pick_target(sim: Sim, s: SimShip) -> int:
	if s.hp < s.max_hp() * 0.4 or not sim.is_live():
		return -1
	var best := -1
	var best_score := 0.0
	var reach := 280.0 + aggression * 260.0
	for o in sim.ships.values():
		if o == s or not o.alive or o.harbor >= 0 or o.shield_t > 0.0:
			continue
		var d: float = s.pos.distance_to(o.pos)
		if d > reach:
			continue
		var score := 1.0 - d / reach
		if o.cargo:
			score += 0.4 * aggression     # juicy merchant
		if sim.bounty(o) >= C.WANTED_AT:
			score += 0.5
		score += (1.0 - o.hp / o.max_hp()) * 0.5
		if s.cargo:
			score -= 0.6 * (1.0 - aggression)   # traders keep their cargo safe
		if score > best_score:
			best_score = score
			best = o.id
	return best


## Where to steer to line up a broadside on the target.
func _engage(s: SimShip, t: SimShip) -> Vector2:
	var rel := t.pos - s.pos
	var dist := rel.length()
	if dist > 230.0:
		return t.pos + Vector2.from_angle(t.rot) * t.speed * 0.8   # close in, leading the target
	# Sail across the target's line: pick the perpendicular nearest our current heading.
	var perp_a := rel.angle() + PI * 0.5
	var perp_b := rel.angle() - PI * 0.5
	var heading := perp_a if absf(angle_difference(s.rot, perp_a)) < absf(angle_difference(s.rot, perp_b)) else perp_b
	# Drift in if too far, out if too close.
	var radial := (dist - 160.0) / 160.0
	return s.pos + Vector2.from_angle(heading) * 100.0 + rel.normalized() * radial * 80.0


func _nearby_loot(sim: Sim, s: SimShip) -> Vector2:
	var best := Vector2.INF
	var best_d := 260.0
	for pk in sim.pickups.values():
		if pk.type == C.Pick.CARGO and s.cargo:
			continue
		var d: float = s.pos.distance_to(pk.pos)
		if d < best_d and sim.map.harbor_of(pk.pos) < 0:
			best_d = d
			best = pk.pos
	return best


func _avoid_land(sim: Sim, s: SimShip) -> float:
	var fwd := Vector2.from_angle(s.rot)
	var side := Vector2(-fwd.y, fwd.x)
	var steer := 0.0
	for lc in sim.map.land_circles():
		var c: Vector2 = lc[0]
		var r: float = lc[1] + 26.0
		var rel := c - s.pos
		var ahead := rel.dot(fwd)
		if ahead < 0.0 or ahead > r + 140.0:
			continue
		var lateral := rel.dot(side)
		if absf(lateral) < r:
			# Turn away from the side the island is on, harder the closer it is.
			var strength := 1.0 - ahead / (r + 140.0)
			steer += (-1.0 if lateral > 0.0 else 1.0) * (0.6 + strength * 1.6)
	# Mines too: give powder kegs a wide berth.
	for m in sim.mines.values():
		var rel: Vector2 = m.pos - s.pos
		var ahead := rel.dot(fwd)
		if ahead > 0.0 and ahead < 90.0 and absf(rel.dot(side)) < 24.0:
			steer += -1.0 if rel.dot(side) > 0.0 else 1.0
	# Map edges.
	var probe := s.pos + fwd * 120.0
	if probe.x < 40.0 or probe.x > C.MAP_W - 40.0 or probe.y < 40.0 or probe.y > C.MAP_H - 40.0:
		var to_mid := (Vector2(C.MAP_W, C.MAP_H) * 0.5 - s.pos).angle()
		steer += clampf(angle_difference(s.rot, to_mid) * 2.0, -1.0, 1.0)
	return steer


func _shop(sim: Sim, s: SimShip) -> void:
	if rng.randf() > 0.1:
		return
	var order := [C.Up.CANNONS, C.Up.HULL, C.Up.RELOAD, C.Up.SAILS]
	if aggression < 0.5:
		order = [C.Up.SAILS, C.Up.HULL, C.Up.RELOAD, C.Up.CANNONS]
	for k in order:
		var lv: int = s.up[k]
		if lv < C.UPGRADE_MAX and s.gold >= C.UPGRADE_COST[lv]:
			sim.buy(s.id, k)
			return


static func _nearest_port(sim: Sim, p: Vector2) -> int:
	return 0 if p.distance_to(sim.map.docks[0]) < p.distance_to(sim.map.docks[1]) else 1


static func _destination(sim: Sim, s: SimShip) -> int:
	if s.cargo_from == -2:
		return _nearest_port(sim, s.pos)
	return 1 - s.cargo_from
