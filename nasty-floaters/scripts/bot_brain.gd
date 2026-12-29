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
var _was := Vector2.INF          # where the ship was last tick
var reverse_t := 0.0
var reverse_dir := 1.0
var aggression := 0.5
var aim_error := 0.0
var skill := C.Skill.NORMAL
var orders := ""                 # campaign ships only: see _think_orders
var minding := false             # a first mate, looking after the ship of a player who dropped out
var _dither := [0.0, 0.0]        # easy bots hesitate this long over each loaded side
var _leg := 1.0                  # which way a raider is sailing along the port


func _init(seed_value: int, skill_level := C.Skill.NORMAL) -> void:
	rng.seed = seed_value
	skill = skill_level
	aggression = rng.randf_range(0.2, 0.9)   # some bots are traders, some are bloodthirsty
	aim_error = rng.randf_range(0.08, 0.25)


func think(sim: Sim, s: SimShip, dt: float) -> void:
	if s.boss:
		match sim.boss_kind:
			C.Boss.GHOST: _think_ghost(sim, s, dt)
			C.Boss.MONSTER: _think_monster(sim, s, dt)
			C.Boss.SHARK: _think_shark(sim, s, dt)
			_: _think_kraken(sim, s, dt)
		return
	if orders != "":
		_think_orders(sim, s, dt)
		return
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
	if target != null and target.boss:
		hurt = s.hp < s.max_hp() * 0.25   # braver against the monster: everyone's in it together
	if hurt or _waits(sim):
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

	_steer(sim, s, goal, want_sail, dt)
	if target != null:
		_shoot(sim, s, target, dt)


## A first mate in a free-for-all takes the ship into port, where nobody can hurt it, and waits there.
## In the other modes the player's side still needs the ship, so it fights on.
func _waits(sim: Sim) -> bool:
	return minding and sim.mode == C.Mode.PLUNDER


func _steer(sim: Sim, s: SimShip, goal: Vector2, want_sail: int, dt: float) -> void:
	# Slow down to dock.
	for i in sim.map.docks.size():
		var dd := s.pos.distance_to(sim.map.docks[i])
		if goal == sim.map.docks[i]:
			if dd < C.DOCK_RADIUS * 0.8:
				want_sail = 0
			elif dd < 220.0:
				want_sail = 1

	# When docked: shop, then leave once the cargo is aboard and the hull is repaired.
	if s.docked >= 0 and orders == "":
		if not minding:      # it's not the first mate's gold to spend
			_shop(sim, s)
		if s.cargo and s.hp >= s.max_hp() * 0.95 and not _waits(sim):
			goal = sim.map.docks[1 - s.docked]
			want_sail = 3

	var desired := (goal - s.pos).angle()
	var rudder := clampf(angle_difference(s.rot, desired) * 2.5, -1.0, 1.0)
	rudder += _avoid_land(sim, s) + _avoid_friends(sim, s)
	if absf(angle_difference(s.rot, desired)) > 1.2 and want_sail == 3:
		want_sail = 2   # take in some sail to turn tighter

	# Unstick: if pinned against something, back off by turning hard. Go by how far the ship has really
	# moved: one pushing against the edge of the map still has its full speed.
	var moved := s.pos.distance_to(_was)
	_was = s.pos
	if (s.speed < 6.0 or moved < 8.0 * dt) and want_sail > 0 and s.docked < 0:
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


## Give way to ships on our own side. Two bots after the same target would otherwise sail into
## each other, lock hulls and stop dead.
func _avoid_friends(sim: Sim, s: SimShip) -> float:
	var push := 0.0
	for o in sim.ships.values():
		if o == s or not o.alive or o.docked >= 0 or sim.are_enemies(s, o):
			continue
		var rel: Vector2 = o.pos - s.pos
		var d := rel.length()
		if d > 80.0:
			continue
		var a := angle_difference(s.rot, rel.angle())
		if absf(a) < 2.0:      # ahead or alongside: turn away from it (dead ahead, both go right)
			push += (-1.0 if a > 0.0 else 1.0) * (1.0 - d / 80.0) * 2.0
	return clampf(push, -1.6, 1.6)


## Broadsides: fire a side when the target sits in its arc and range. Easy bots dither first;
## hard ones aim where the target is going to be.
func _shoot(sim: Sim, s: SimShip, target: SimShip, dt: float) -> void:
	var rel := target.pos - s.pos
	var dist := rel.length()
	if dist > C.BALL_SPEED * C.BALL_FLIGHT * 0.95:
		return
	var arc := 0.3 + aim_error
	if skill == C.Skill.HARD:
		var t := dist / C.BALL_SPEED
		rel += (Vector2.from_angle(target.rot) * target.speed - Vector2.from_angle(s.rot) * s.speed * 0.6) * t
		arc = 0.24
	if target.boss:
		arc += atan2(sim.boss_radius(), maxf(dist, 1.0))   # a big target is easier to hit
	for side in 2:
		var a := absf(angle_difference(C.side_dir(s.rot, side).angle(), rel.angle()))
		if a < arc and s.reload[side] <= 0.0:
			_dither[side] += dt
			if _dither[side] >= C.SKILL_REACTION[skill]:
				_dither[side] = 0.0
				s.in_fire[side] += 1
	# Drop a keg when being chased.
	if s.mines > 0 and dist < 70.0 and rel.dot(Vector2.from_angle(s.rot)) < 0.0 and rng.randf() < 0.05:
		s.in_mine += 1


# --- Campaign orders -----------------------------------------------------------------------------
## hunt ...... go after the nearest enemy, wherever it is
## raid ...... sail up and down outside the player's port, shelling it
## pirate .... go for the merchants first
## guard ..... stay with the merchants (or the captain) and fight whatever comes close
## merchant .. keep sailing for the far port
## auto ...... play the mission like a human would (used by the tests)
func _think_orders(sim: Sim, s: SimShip, dt: float) -> void:
	var job := orders
	if job == "auto":
		job = {"escort": "guard", "collect": "collect"}.get(sim.mission.goal_type(), "hunt")
	think_t -= dt
	if think_t <= 0.0:
		think_t = rng.randf_range(0.4, 0.8)
		target_id = _mission_target(sim, s, job)
	var target: SimShip = sim.ships.get(target_id)
	if target != null and (not target.alive or sim.untouchable(target)):
		target = null
	var goal := Vector2(C.MAP_W, C.MAP_H) * 0.5
	var sail := 3
	var home: Vector2 = sim.map.docks[0]

	# The good guys go home for repairs; the villains fight to the last plank.
	var mending := s.docked >= 0 and s.hp < s.max_hp() * 0.9
	if s.side == 0 and job != "merchant" and (s.hp < s.max_hp() * 0.3 or mending):
		_steer(sim, s, home, sail, dt)
		if target != null:
			_shoot(sim, s, target, dt)
		return

	match job:
		"merchant":
			goal = sim.map.docks[1]
		"raid":
			# Up and down a line just outside the harbour, so each pass brings the guns to bear.
			var x := home.x + C.HARBOR_RADIUS + 70.0
			if absf(s.pos.x - x) < 90.0 and (s.pos.y - home.y) * _leg > 170.0:
				_leg = -_leg
			goal = Vector2(x, home.y + 260.0 * _leg)
			for side in 2:
				var a := absf(angle_difference(C.side_dir(s.rot, side).angle(), (home - s.pos).angle()))
				if a < 0.45 and s.pos.distance_to(home) < 330.0:
					sail = 1      # slow down to aim at the port, which makes them easier to hit
					if s.reload[side] <= 0.0:
						s.in_fire[side] += 1
		"guard":
			var lead := _leader(sim, s)
			if target != null:
				goal = _engage(s, target)
			elif lead != null:
				var post := lead.pos + Vector2.from_angle(lead.rot + (1.2 if s.id % 2 == 0 else -1.2)) * 90.0
				goal = post
				sail = 1 if s.pos.distance_to(post) < 60.0 else 3
		"collect":
			var best := INF
			for pk in sim.pickups.values():
				var d: float = s.pos.distance_to(pk.pos)
				if pk.type == C.Pick.CHEST and d < best:
					best = d
					goal = pk.pos
			if absf(angle_difference(s.rot, (goal - s.pos).angle())) > 0.7:
				sail = 1   # a tight turn, or it circles the chest for ever
		_:
			if target != null:
				goal = _engage(s, target)
	_steer(sim, s, goal, sail, dt)
	if target != null:
		_shoot(sim, s, target, dt)


func _leader(sim: Sim, s: SimShip) -> SimShip:
	var best: SimShip = sim.ships.get(sim.mission.player_id)
	if best == s or (best != null and not best.alive):
		best = null
	var best_d := INF
	for o in sim.ships.values():
		if o.alive and o.bot != null and o.bot.orders == "merchant" and o.pos.distance_to(s.pos) < best_d:
			best_d = o.pos.distance_to(s.pos)
			best = o
	return best


func _mission_target(sim: Sim, s: SimShip, job: String) -> int:
	var lead := _leader(sim, s) if job == "guard" else null
	var best := -1
	var best_d := INF
	for o in sim.ships.values():
		if not o.alive or not sim.are_enemies(s, o) or o.harbor >= 0 or sim.untouchable(o):
			continue
		var d: float = s.pos.distance_to(o.pos)
		if job in ["raid", "collect", "merchant"] and d > 270.0:
			continue
		if lead != null and minf(d, o.pos.distance_to(lead.pos)) > 420.0:
			continue
		if job == "pirate" and o.bot != null and o.bot.orders == "merchant":
			d -= 700.0
		if o.boss and sim.mission.goal_type() != "boss":
			d += 400.0   # deal with the small fry first
		if d < best_d:
			best_d = d
			best = o.id
	return best


func _pick_target(sim: Sim, s: SimShip) -> int:
	if s.hp < s.max_hp() * 0.4 or not sim.is_live():
		return -1
	var best := -1
	var best_score := 0.0
	var reach: float = (280.0 + aggression * 260.0) * [0.75, 1.0, 1.15][skill]
	if sim.weather == C.Weather.FOG:
		reach = minf(reach, C.FOG_SIGHT)   # bots can't see through fog either
	if C.is_boss_mode(sim.mode) and sim.round_state == C.Round.PLAYING:
		# The whole fleet hunts the monster, wherever it is (unless it's underwater).
		var k: SimShip = sim.ships.get(sim.boss_id)
		if k != null and k.alive and not sim.untouchable(k):
			return k.id
		return -1
	for o in sim.ships.values():
		if not sim.are_enemies(s, o) or not o.alive or o.harbor >= 0 or o.shield_t > 0.0 or not sim.are_enemies(s, o):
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
	if t.boss:
		# Circle the boss at cannon range, outside its reach, broadside on.
		if dist > 300.0:
			return t.pos
		var around := rel.angle() + PI * 0.5 * (1.0 if aggression > 0.5 else -1.0)
		var radial_k := (dist - 190.0) / 120.0
		return s.pos + Vector2.from_angle(around) * 100.0 + rel.normalized() * radial_k * 90.0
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
		# Twice as strong as the pull of wherever it's going. If the two were equal they'd cancel out,
		# and it would sail straight on into the corner.
		steer += clampf(angle_difference(s.rot, to_mid) * 2.0, -1.0, 1.0) * 2.0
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


# --- The Kraken's brain --------------------------------------------------------------------------
## Hunts the nearest pirate outside the harbours. Slams when a ship is in front, sends a wave when
## it's surrounded, and dives to escape when hurt or to cross the map quickly.
func _think_kraken(sim: Sim, s: SimShip, dt: float) -> void:
	think_t -= dt
	if think_t <= 0.0:
		think_t = rng.randf_range(0.4, 0.8)
		target_id = -1
		var best_d := INF
		for o in sim.ships.values():
			if not sim.are_enemies(s, o) or not o.alive or o.harbor >= 0:
				continue
			var d: float = s.pos.distance_to(o.pos)
			d -= (1.0 - o.hp / o.max_hp()) * 120.0   # finish off the wounded
			if d < best_d:
				best_d = d
				target_id = o.id
	var target: SimShip = sim.ships.get(target_id)
	if target != null and (not target.alive or target.harbor >= 0):
		target = null
	var goal := Vector2(C.MAP_W, C.MAP_H) * 0.5
	if target != null:
		goal = target.pos + Vector2.from_angle(target.rot) * target.speed * 0.5
	var rel := goal - s.pos
	var dist := rel.length()
	var desired := rel.angle()
	s.in_rudder = clampf(angle_difference(s.rot, desired) * 3.0, -1.0, 1.0)
	s.in_sail = 3 if absf(angle_difference(s.rot, desired)) < 1.6 else 1
	if s.special_t > 0.0:
		return
	var mhp: float = s.get_meta("max_hp", 1000.0)
	# Slam: something sits where the tentacle would land.
	var reach_pt := s.pos + Vector2.from_angle(s.rot) * C.KRAKEN_SLAM_REACH
	var near := 0
	for o in sim.ships.values():
		if not sim.are_enemies(s, o) or not o.alive:
			continue
		var d: float = o.pos.distance_to(s.pos)
		if d < C.KRAKEN_WAVE_RADIUS * 0.8:
			near += 1
		if s.cd_q <= 0.0 and o.pos.distance_to(reach_pt) < C.KRAKEN_SLAM_RADIUS * 0.9:
			s.in_fire[0] += 1
	if s.cd_e <= 0.0 and near >= 2:
		s.in_fire[1] += 1
	# Dive: escape when it hurts, or travel fast to a far target.
	if s.cd_space <= 0.0:
		var hurting := sim.time - s.last_hit_time < 1.0 and s.hp < mhp * 0.6
		if hurting or dist > 1000.0 or (near >= 5 and rng.randf() < 0.01):
			s.in_mine += 1


## Shared by the boss brains: the nearest (and weakest) pirate outside the harbours.
func _boss_target(sim: Sim, s: SimShip, dt: float) -> SimShip:
	think_t -= dt
	if think_t <= 0.0:
		think_t = rng.randf_range(0.4, 0.8)
		target_id = -1
		var best_d := INF
		for o in sim.ships.values():
			if not sim.are_enemies(s, o) or not o.alive or o.harbor >= 0:
				continue
			var d: float = s.pos.distance_to(o.pos) - (1.0 - o.hp / o.max_hp()) * 120.0
			if d < best_d:
				best_d = d
				target_id = o.id
	var target: SimShip = sim.ships.get(target_id)
	if target != null and (not target.alive or target.harbor >= 0):
		return null
	return target


# --- The Mary Celeste's brain --------------------------------------------------------------------
## A slow-turning galleon: it closes in, then turns side-on so its 7-gun broadsides bear. Sends
## the skeleton boarders when there are ships about, and goes phantom when it's taking a beating.
func _think_ghost(sim: Sim, s: SimShip, dt: float) -> void:
	var target := _boss_target(sim, s, dt)
	var goal := Vector2(C.MAP_W, C.MAP_H) * 0.5
	var dist := 9999.0
	if target != null:
		var rel := target.pos - s.pos
		dist = rel.length()
		if dist > 240.0:
			goal = target.pos
		else:
			# Turn the beam towards the target: steer along the perpendicular nearest our heading.
			var pa := rel.angle() + PI * 0.5
			var pb := rel.angle() - PI * 0.5
			var h := pa if absf(angle_difference(s.rot, pa)) < absf(angle_difference(s.rot, pb)) else pb
			goal = s.pos + Vector2.from_angle(h) * 120.0
	var desired := (goal - s.pos).angle()
	s.in_rudder = clampf(angle_difference(s.rot, desired) * 2.5, -1.0, 1.0) + _avoid_land(sim, s) * (0.0 if s.special_t > 0.0 else 1.0)
	s.in_rudder = clampf(s.in_rudder, -1.0, 1.0)
	s.in_sail = 3
	if s.special_t > 0.0:
		return
	var mhp: float = s.get_meta("max_hp", 1000.0)
	var near := 0
	var broadside := false
	for o in sim.ships.values():
		if not sim.are_enemies(s, o) or not o.alive or o.harbor >= 0:
			continue
		var rel: Vector2 = o.pos - s.pos
		var d := rel.length()
		if d < 400.0:
			near += 1
		if d < 260.0:
			for side in 2:
				if absf(angle_difference(C.side_dir(s.rot, side).angle(), rel.angle())) < 0.5:
					broadside = true
	if s.cd_q <= 0.0 and broadside:
		s.in_fire[0] += 1
	if s.cd_e <= 0.0 and near >= 1:
		s.in_fire[1] += 1
	if s.cd_space <= 0.0:
		var hurting := sim.time - s.last_hit_time < 1.0 and s.hp < mhp * 0.7
		if hurting or dist > 900.0:
			s.in_mine += 1


# --- The Scorchasaur's brain ---------------------------------------------------------------------
## Stomps straight at its prey (over islands, if need be), breathes fire when it's lined up,
## stomps when crowded and charges when the target is a little way ahead.
func _think_monster(sim: Sim, s: SimShip, dt: float) -> void:
	var target := _boss_target(sim, s, dt)
	var goal := Vector2(C.MAP_W, C.MAP_H) * 0.5
	var dist := 9999.0
	if target != null:
		goal = target.pos + Vector2.from_angle(target.rot) * target.speed * 0.4
		dist = s.pos.distance_to(target.pos)
	var rel := goal - s.pos
	var desired := rel.angle()
	var off := absf(angle_difference(s.rot, desired))
	if s.special_t <= 0.0:
		s.in_rudder = clampf(angle_difference(s.rot, desired) * 3.0, -1.0, 1.0)
	s.in_sail = 3 if off < 1.4 else 1
	if s.special_t > 0.0 or s.breath_t > 0.0:
		return
	var near := 0
	for o in sim.ships.values():
		if sim.are_enemies(s, o) and o.alive and o.harbor < 0 and o.pos.distance_to(s.pos) < C.MONSTER_STOMP_RADIUS * 0.9:
			near += 1
	if target != null:
		var to_t := (target.pos - s.pos).angle()
		var aligned := absf(angle_difference(s.rot, to_t))
		if s.cd_q <= 0.0 and dist < C.MONSTER_BREATH_RANGE * 0.9 and aligned < C.MONSTER_BREATH_ANGLE:
			s.in_fire[0] += 1
			return
		if s.cd_space <= 0.0 and dist > 150.0 and dist < 350.0 and aligned < 0.15:
			s.in_mine += 1
			return
	if s.cd_e <= 0.0 and near >= 2:
		s.in_fire[1] += 1


# --- The Megalodon's brain -----------------------------------------------------------------------
## A shark: it goes for the weakest ship it can find (it smells blood), bites whatever is in its
## jaws, breaches onto groups or to close a gap fast, and goes into a frenzy when the fight is on.
func _think_shark(sim: Sim, s: SimShip, dt: float) -> void:
	var target := _boss_target(sim, s, dt)
	var goal := Vector2(C.MAP_W, C.MAP_H) * 0.5
	var dist := 9999.0
	if target != null:
		goal = target.pos + Vector2.from_angle(target.rot) * target.speed * 0.35
		dist = s.pos.distance_to(target.pos)
	var desired := (goal - s.pos).angle()
	s.in_rudder = clampf(angle_difference(s.rot, desired) * 3.0 + _avoid_land(sim, s) * 0.6, -1.0, 1.0)
	s.in_sail = 3 if absf(angle_difference(s.rot, desired)) < 1.5 else 1
	if s.breach_t > 0.0:
		return
	var fwd := Vector2.from_angle(s.rot)
	var mouth := s.pos + fwd * 14.0
	var land_pt := s.pos + fwd * C.SHARK_BREACH_DIST
	var in_jaws := false
	var near := 0
	var at_landing := 0
	for o in sim.ships.values():
		if not sim.are_enemies(s, o) or not o.alive or o.harbor >= 0:
			continue
		var d: Vector2 = o.pos - mouth
		if d.length() < C.SHARK_BITE_RANGE * 0.95 and absf(angle_difference(s.rot, d.angle())) < C.SHARK_BITE_ANGLE * 0.9:
			in_jaws = true
		if o.pos.distance_to(s.pos) < 220.0:
			near += 1
		if o.pos.distance_to(land_pt) < C.SHARK_BREACH_RADIUS * 0.8:
			at_landing += 1
	if s.cd_q <= 0.0 and in_jaws:
		s.in_fire[0] += 1
	if s.cd_e <= 0.0 and (at_landing >= 2 or (at_landing >= 1 and dist > 160.0)):
		s.in_fire[1] += 1
	if s.cd_space <= 0.0 and s.special_t <= 0.0 and (near >= 3 or (target != null and dist < 160.0 and target.hp < target.max_hp() * 0.5)):
		s.in_mine += 1
