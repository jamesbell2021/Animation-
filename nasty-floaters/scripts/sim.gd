class_name Sim
extends RefCounted
## The authoritative game, run only on the host. Clients send input; the host runs these rules
## and sends back snapshots (where everything is) and events (what just happened).
##
## Events are small arrays: [type, time, ...]. They drive every sound and effect on every screen,
## including the host's own, so all machines see the same thing through the same code path.

enum Ev {
	SHOT, BALL_END, PICK_ADD, PICK_DEL, MINE_ADD, MINE_DEL, SINK, RESPAWN, HIT, FEED, BANNER,
	DELIVER, LOAD, UPGRADE, POWER, ROUND, SHIP_ADD, SHIP_DEL, DEFLECT,
	KRAKEN_SLAM, KRAKEN_WAVE, KRAKEN_DIVE,
}
enum BallEnd { SPLASH, SHIP, LAND, MINE }

const FLAG_ALIVE := 1
const FLAG_CARGO := 2
const FLAG_SHIELD := 4
const FLAG_BURNING := 8
const FLAG_WANTED := 16
const FLAG_BOT := 32
const FLAG_HARBOR := 64
const FLAG_DOCKED := 128
const FLAG_KRAKEN := 256
const FLAG_DIVED := 512
const FLAG_SIDE_BLUE := 1024
const FLAG_SIDE_SET := 2048

var map := WorldMap.new()
var ships := {}            # id -> SimShip
var balls: Array[Dictionary] = []
var pickups := {}          # id -> {type, pos, amount}
var mines := {}            # id -> {pos, owner, arm_t}
var time := 0.0
var round_state := C.Round.WARMUP
var round_t := 0.0         # seconds left in the current phase
var round_minutes := 8
var leader_id := -1
var results := {}
## The mode being played (or, during warm-up, the one the next round will use).
var mode := C.Mode.PLUNDER
var kraken_ai := true      # Kraken mode: true = the computer plays it, false = a random player
var team_score := [0, 0]   # Team Battle: sinks per side. Kraken mode: [fleet lives, ships sunk]
var kraken_id := -1
var _slams: Array = []     # tentacle slams waiting to land: {pos, t, owner}

var _events: Array = []
var _next_ship_id := 1
var _next_ball := 1
var _next_pick := 1
var _next_mine := 1
var _crate_t := 0.0
var _mine_t := 0.0
var _leader_t := 0.0
var _rng := RandomNumberGenerator.new()


func setup(seed_value: int) -> void:
	_rng.seed = seed_value ^ 0x5eed
	map.generate(seed_value)
	# Start with some loot and some nasty floaters already out there.
	for i in 6:
		_spawn_sea_crate()
	for i in 8:
		_spawn_mine(map.random_open_water(_rng, 0.4), -1, true)


func take_events() -> Array:
	var e := _events
	_events = []
	return e


func _emit(type: int, args: Array = []) -> void:
	_events.append([type, time] + args)


# =============================================================================================
# Ships joining and leaving
# =============================================================================================

func free_team(wanted: int) -> int:
	var used := {}
	for s in ships.values():
		used[s.team] = true
	if wanted >= 0 and wanted < C.TEAM_COLORS.size() and not used.has(wanted):
		return wanted
	for i in C.TEAM_COLORS.size():
		if not used.has(i):
			return i
	return wanted


## Can a hurt b? Plunder: anyone. Team Battle: the other side. Kraken: fleet vs monster.
func are_enemies(a: SimShip, b: SimShip) -> bool:
	if a == null or b == null or a == b:
		return a != b
	if round_state == C.Round.WARMUP or round_state == C.Round.ENDED:
		return true
	match mode:
		C.Mode.TEAMS:
			return a.side != b.side
		C.Mode.KRAKEN:
			return a.kraken != b.kraken
	return true


func human_count() -> int:
	var n := 0
	for s in ships.values():
		if s.bot == null:
			n += 1
	return n


func add_ship(ship_name: String, team: int, peer: int, is_bot: bool) -> SimShip:
	if ships.size() >= C.MAX_SHIPS:
		if is_bot:
			return null
		if not remove_one_bot():   # a real player always bumps a bot
			return null
	var s := SimShip.new()
	while ships.has(_next_ship_id):
		_next_ship_id = _next_ship_id % 250 + 1
	s.id = _next_ship_id
	_next_ship_id = _next_ship_id % 250 + 1
	s.name = ship_name.strip_edges().left(16)
	if s.name == "":
		s.name = "Pirate %d" % s.id
	s.team = free_team(team)
	s.peer = peer
	if is_bot:
		s.bot = BotBrain.new(_rng.randi())
	ships[s.id] = s
	if round_state == C.Round.PLAYING:
		s.gold = C.LATE_JOIN_GOLD   # a little catch-up money for late arrivals
	if round_state == C.Round.PLAYING or round_state == C.Round.COUNTDOWN:
		if mode == C.Mode.TEAMS:
			var count := [0, 0]
			for o in ships.values():
				if o != s and o.side >= 0:
					count[o.side] += 1
			s.side = 0 if count[0] <= count[1] else 1
		elif mode == C.Mode.KRAKEN:
			s.side = 0
			team_score[0] += 1   # one more ship joins the fleet
	_emit(Ev.SHIP_ADD, [s.id, s.name, s.team, is_bot])
	_emit(Ev.FEED, ["%s %s" % [s.name, "joins the fleet" if not is_bot else "sets sail"], s.team])
	_respawn(s, true)
	return s


func remove_ship(id: int) -> void:
	if not ships.has(id):
		return
	var s: SimShip = ships[id]
	if s.alive:
		_drop_loot(s)
	ships.erase(id)
	_emit(Ev.SHIP_DEL, [id])
	_emit(Ev.FEED, ["%s has left" % s.name, s.team])
	if s.kraken and is_live():
		kraken_id = -1
		_end_round(0, "The Kraken fled! The fleet wins!")


func remove_one_bot() -> bool:
	for s in ships.values():
		if s.bot != null and not s.kraken:
			remove_ship(s.id)
			return true
	return false


func add_bot() -> void:
	var used := {}
	for s in ships.values():
		used[s.name] = true
	var names := C.BOT_NAMES.duplicate()
	names.shuffle()
	for n in names:
		if not used.has(n):
			add_ship(n, -1, 0, true)
			return
	add_ship("Bot", -1, 0, true)


func ship_for_peer(peer: int) -> SimShip:
	for s in ships.values():
		if s.peer == peer and s.bot == null:
			return s
	return null


func set_input(id: int, life: int, sail: int, rudder: float, fire_l: int, fire_r: int, mine: int) -> void:
	var s: SimShip = ships.get(id)
	if s == null or (life & 0xFFFF) != (s.life & 0xFFFF):
		return
	s.in_sail = clampi(sail, 0, 3)
	s.in_rudder = clampf(rudder, -1.0, 1.0)
	s.in_fire[0] = fire_l
	s.in_fire[1] = fire_r
	s.in_mine = mine


func buy(id: int, kind: int) -> void:
	var s: SimShip = ships.get(id)
	if s == null or not s.alive or s.docked < 0 or kind < 0 or kind > 3:
		return
	if round_state != C.Round.PLAYING:
		return
	var lv: int = s.up[kind]
	if lv >= C.UPGRADE_MAX or s.gold < C.UPGRADE_COST[lv]:
		return
	s.gold -= C.UPGRADE_COST[lv]
	s.spent += C.UPGRADE_COST[lv]
	s.up[kind] = lv + 1
	if kind == C.Up.HULL:
		s.hp = minf(s.hp + C.HP_PER_LV, s.max_hp())
	_emit(Ev.UPGRADE, [s.id, kind, lv + 1])


# =============================================================================================
# Round flow
# =============================================================================================

func start_countdown() -> void:
	if round_state != C.Round.WARMUP and round_state != C.Round.ENDED:
		return
	round_state = C.Round.COUNTDOWN
	round_t = C.COUNTDOWN_TIME
	balls.clear()
	for id in pickups.keys():
		_emit(Ev.PICK_DEL, [id, -1])
	pickups.clear()
	for id in mines.keys():
		_emit(Ev.MINE_DEL, [id, false])
	mines.clear()
	_slams.clear()
	_clear_kraken()
	var slot := [0, 0]
	var order := ships.values()
	order.shuffle()
	team_score = [0, 0]
	var n := 0
	for s in order:
		s.reset_round_stats()
		s.side = -1
		if mode == C.Mode.TEAMS:
			s.side = n % 2   # shuffled, then alternated: random but even teams
		elif mode == C.Mode.KRAKEN:
			s.side = 0
		n += 1
	if mode == C.Mode.KRAKEN:
		_make_kraken()
	for s in order:
		if s.kraken:
			continue
		var port := 0 if slot[0] <= slot[1] else 1
		if mode == C.Mode.TEAMS:
			port = s.side
		_respawn(s, false, port, slot[port])
		slot[port] += 1
	for i in 6:
		_spawn_sea_crate()
	for i in 8:
		_spawn_mine(map.random_open_water(_rng, 0.4), -1, true)
	_emit(Ev.ROUND, [round_state, round_t])


func back_to_warmup() -> void:
	round_state = C.Round.WARMUP
	round_t = 0.0
	_slams.clear()
	_clear_kraken()
	for s in ships.values():
		s.side = -1
	team_score = [0, 0]
	_emit(Ev.ROUND, [round_state, 0.0])


## Kraken mode: turn a random player into the monster, or let the computer play it.
func _make_kraken() -> void:
	var pirates := 0
	for s in ships.values():
		pirates += 1
	var k: SimShip = null
	if not kraken_ai:
		var humans := []
		for s in ships.values():
			if s.bot == null:
				humans.append(s)
		if not humans.is_empty():
			k = humans[_rng.randi() % humans.size()]
			pirates -= 1
	if k == null:
		k = SimShip.new()
		while ships.has(_next_ship_id):
			_next_ship_id = _next_ship_id % 250 + 1
		k.id = _next_ship_id
		_next_ship_id = _next_ship_id % 250 + 1
		k.name = "The Kraken"
		k.team = 4
		k.bot = BotBrain.new(_rng.randi())
		ships[k.id] = k
		_emit(Ev.SHIP_ADD, [k.id, k.name, k.team, true])
	k.kraken = true
	k.side = 1
	kraken_id = k.id
	team_score = [maxi(1, pirates) * C.FLEET_LIVES_PER_PIRATE + 3, 0]
	k.pos = Vector2(C.MAP_W * 0.5, C.MAP_H * 0.5)
	k.pos += map.push_out(k.pos, C.KRAKEN_RADIUS + 10.0)
	k.rot = _rng.randf() * TAU
	k.speed = 0.0
	k.alive = true
	k.life += 1
	k.hp = C.KRAKEN_BASE_HP + C.KRAKEN_HP_PER_PIRATE * maxi(1, pirates)
	k.set_meta("max_hp", k.hp)
	k.shield_t = 0.0
	k.slam_cd = 0.0
	k.wave_cd = 0.0
	k.dive_cd = 0.0
	k.dive_t = 0.0
	k.cargo = false
	_emit(Ev.RESPAWN, [k.id, k.life, false])
	_emit(Ev.BANNER, [-1, "%s is THE KRAKEN!" % k.name if k.bot == null else "The Kraken rises from the deep!", 4])


func _clear_kraken() -> void:
	for s in ships.values():
		if s.kraken:
			s.kraken = false
			if s.bot != null and s.name == "The Kraken":
				ships.erase(s.id)
				_emit(Ev.SHIP_DEL, [s.id])
			else:
				_respawn(s, false)
	kraken_id = -1


func _update_round(dt: float) -> void:
	match round_state:
		C.Round.COUNTDOWN:
			round_t -= dt
			if round_t <= 0.0:
				round_state = C.Round.PLAYING
				round_t = round_minutes * 60.0
				_emit(Ev.ROUND, [round_state, round_t])
		C.Round.PLAYING:
			round_t -= dt
			if round_t <= 0.0:
				_end_round()


func _end_round(winner_side := -2, winner_text := "") -> void:
	if round_state == C.Round.ENDED:
		return
	round_state = C.Round.ENDED
	round_t = 0.0
	if winner_text == "":
		match mode:
			C.Mode.TEAMS:
				if team_score[0] == team_score[1]:
					winner_side = -1
					winner_text = "It's a draw!"
				else:
					winner_side = 0 if team_score[0] > team_score[1] else 1
					winner_text = "The %s win!" % C.SIDE_NAMES[winner_side]
			C.Mode.KRAKEN:
				winner_side = 1
				winner_text = "Time's up. The Kraken rules the sea!"
	var list := ships.values()
	list.sort_custom(func(a, b): return a.worth() > b.worth())
	var podium := []
	for s in list:
		if podium.size() < 3 and not s.kraken:
			podium.append([s.id, s.name, s.team, s.worth()])
	var awards := []
	awards.append(_award("Scourge of the Seas", "most sinks", func(s): return s.kills))
	awards.append(_award("Merchant Prince", "most deliveries", func(s): return s.deliveries))
	awards.append(_award("Shipwright", "most upgrades", func(s): return s.up[0] + s.up[1] + s.up[2] + s.up[3]))
	awards.append(_award("Fish Food", "sunk the most", func(s): return s.deaths))
	if mode == C.Mode.KRAKEN:
		awards[2] = _award("Kraken Wrangler", "damage to the Kraken", func(s): return int(s.damage_dealt))
	results = {"podium": podium, "awards": awards, "mode": mode, "winner": winner_text, "winner_side": winner_side,
		"scores": team_score.duplicate()}
	_emit(Ev.ROUND, [round_state, 0.0, results])


func _award(title: String, why: String, score: Callable) -> Array:
	var best: SimShip = null
	var best_v := 0
	for s in ships.values():
		var v: int = score.call(s)
		if v > best_v:
			best_v = v
			best = s
	if best == null:
		return [title, why, "nobody", 0, 0]
	return [title, why, best.name, best.team, best_v]


func is_live() -> bool:
	return round_state == C.Round.PLAYING


func controls_locked() -> bool:
	return round_state == C.Round.COUNTDOWN or round_state == C.Round.ENDED


# =============================================================================================
# The tick
# =============================================================================================

func tick(dt: float) -> void:
	time += dt
	_update_round(dt)
	for s in ships.values():
		if s.bot != null and s.alive:
			s.bot.think(self, s, dt)
		_update_ship(s, dt)
	_ship_collisions()
	_update_slams()
	_update_balls(dt)
	_update_mines(dt)
	_update_pickups()
	_update_spawners(dt)
	_leader_t -= dt
	if _leader_t <= 0.0:
		_leader_t = 1.0
		_update_leader()


func _update_ship(s: SimShip, dt: float) -> void:
	if not s.alive:
		s.sink_t += dt
		s.respawn_t -= dt
		if s.respawn_t <= 0.0:
			_respawn(s, false)
		return
	s.shield_t = maxf(0.0, s.shield_t - dt)
	s.ram_cd = maxf(0.0, s.ram_cd - dt)
	if s.power >= 0:
		s.power_t -= dt
		if s.power_t <= 0.0:
			s.power = -1
	for side in 2:
		s.reload[side] = maxf(0.0, s.reload[side] - dt)
	if s.kraken:
		_update_kraken(s, dt)
		return

	# --- Sailing ---
	var locked := controls_locked()
	var sail := 0 if locked else s.in_sail
	var rudder := 0.0 if locked else s.in_rudder
	var target := s.top_speed() * sail / 3.0
	s.speed = move_toward(s.speed, target, (C.ACCEL if target > s.speed else C.DECEL) * dt)
	# Steerage: a ship needs way on to turn well, but can still creep round when slow.
	var steer := clampf(0.4 + 0.6 * s.speed / C.BASE_SPEED, 0.4, 1.1)
	s.rot = wrapf(s.rot + rudder * C.TURN_RATE * steer * dt, -PI, PI)
	s.pos += Vector2.from_angle(s.rot) * s.speed * dt

	# --- Land: test bow and stern circles so long ships can't poke their nose into islands ---
	var fwd := Vector2.from_angle(s.rot) * 8.0
	var hit := false
	for p in [s.pos + fwd, s.pos - fwd]:
		var corr := map.push_out(p, 8.0)
		if corr != Vector2.ZERO:
			s.pos += corr
			hit = true
	if hit:
		s.speed *= 0.6
	s.pos.x = clampf(s.pos.x, 20.0, C.MAP_W - 20.0)
	s.pos.y = clampf(s.pos.y, 20.0, C.MAP_H - 20.0)

	# --- Harbour, docking, trade ---
	s.harbor = map.harbor_of(s.pos)
	var was_docked := s.docked
	s.docked = -1
	if s.harbor >= 0 and s.pos.distance_to(map.docks[s.harbor]) < C.DOCK_RADIUS and s.speed < C.DOCK_MAX_SPEED:
		s.docked = s.harbor
	if s.docked >= 0:
		s.hp = minf(s.max_hp(), s.hp + C.DOCK_REPAIR_PER_SEC * dt)
		s.burn_t = 0.0
		if was_docked != s.docked or not s.cargo:
			_trade(s)

	# --- Burning ---
	if s.burn_t > 0.0:
		s.burn_t -= dt
		s.burn_tick -= dt
		if s.burn_tick <= 0.0:
			s.burn_tick = 0.5
			damage(s, C.BURN_DPS * 0.5, s.burn_by, false)
			if not s.alive:
				return

	# --- Guns ---
	for side in 2:
		if s.in_fire[side] != s.done_fire[side]:
			s.done_fire[side] = s.in_fire[side]
			_try_fire(s, side)
	if s.in_mine != s.done_mine:
		s.done_mine = s.in_mine
		if s.mines > 0 and not locked and s.harbor < 0:
			s.mines -= 1
			_spawn_mine(s.stern() - Vector2.from_angle(s.rot) * 10.0, s.id, false)


func _trade(s: SimShip) -> void:
	if round_state == C.Round.COUNTDOWN or round_state == C.Round.ENDED:
		return
	var port := s.docked
	if s.cargo and (s.cargo_from == -2 or s.cargo_from != port):
		var pay := C.DELIVERY_PAY + C.CLEAN_RUN_BONUS * mini(s.clean_runs, 5)
		if s.cargo_from == -2:
			pay = C.DELIVERY_PAY   # salvage pays flat
		s.cargo = false
		s.cargo_from = -1
		if is_live():
			s.gold += pay
			s.deliveries += 1
			s.clean_runs += 1
		else:
			pay = 0
		_emit(Ev.DELIVER, [s.id, pay, port])
	if not s.cargo:
		s.cargo = true
		s.cargo_from = port
		_emit(Ev.LOAD, [s.id, 1 - port])


func _try_fire(s: SimShip, side: int) -> void:
	if s.reload[side] > 0.0 or controls_locked():
		return
	if s.harbor >= 0:
		return   # no firing in the harbour: it's a safe zone
	s.reload[side] = C.reload_time(s.up[C.Up.RELOAD])
	var n := C.cannons(s.up[C.Up.CANNONS])
	var rows := 2 if s.power == C.Pick.TRIPLE else 1
	var fire := s.power == C.Pick.FIRE
	var out := C.side_dir(s.rot, side)
	var along := Vector2.from_angle(s.rot)
	var ship_vel := along * s.speed
	var shot := []
	for row in rows:
		for i in n:
			var k := (float(i) / maxf(1.0, n - 1.0) - 0.5) if n > 1 else 0.0
			var origin := s.pos + along * k * C.SHIP_HALF_LEN * 1.5 + out * 6.0
			var dir := out.rotated(_rng.randf_range(-C.BALL_SPREAD, C.BALL_SPREAD) + (row - 0.5) * 0.12 * (rows - 1))
			var spd := C.BALL_SPEED * _rng.randf_range(0.95, 1.05) * (1.0 + 0.1 * row)
			var vel := dir * spd + ship_vel * 0.6
			var flight := C.BALL_FLIGHT * _rng.randf_range(0.92, 1.0)
			var b := {"id": _next_ball, "o": origin, "v": vel, "t0": time, "flight": flight,
				"owner": s.id, "fire": fire, "delay": row * 0.12 + i * 0.03}
			_next_ball += 1
			balls.append(b)
			shot.append([b.id, origin.x, origin.y, vel.x, vel.y, flight, fire, b.delay])
	_emit(Ev.SHOT, [s.id, side, shot])


func _ship_collisions() -> void:
	var list := ships.values()
	for i in list.size():
		var a: SimShip = list[i]
		if not a.alive:
			continue
		for j in range(i + 1, list.size()):
			var b: SimShip = list[j]
			if not b.alive:
				continue
			if a.kraken or b.kraken:
				_kraken_bump(a if a.kraken else b, b if a.kraken else a)
				continue
			var d := b.pos - a.pos
			var min_d := 22.0
			if d.length_squared() >= min_d * min_d:
				continue
			var l := maxf(d.length(), 0.01)
			var n := d / l
			var push := (min_d - l) * 0.5
			a.pos -= n * push
			b.pos += n * push
			var closing := (Vector2.from_angle(a.rot) * a.speed - Vector2.from_angle(b.rot) * b.speed).dot(n)
			if closing > 50.0 and a.ram_cd <= 0.0 and b.ram_cd <= 0.0 and are_enemies(a, b):
				# Ramming: the target takes the brunt, the rammer gets a scratch.
				a.ram_cd = 0.8
				b.ram_cd = 0.8
				damage(b, C.RAM_DAMAGE * closing / 60.0, a.id, false)
				damage(a, C.RAM_DAMAGE * 0.4, b.id, false)
			a.speed *= 0.7
			b.speed *= 0.7


func _update_balls(dt: float) -> void:
	var i := 0
	while i < balls.size():
		var b: Dictionary = balls[i]
		var age: float = time - b.t0 - b.delay
		if age < 0.0:
			i += 1
			continue
		var p: Vector2 = b.o + b.v * age
		var end := -1
		var target_id := -1
		# Ships: capsule test against each hull.
		var shooter: SimShip = ships.get(b.owner)
		for s in ships.values():
			if not s.alive or s.id == b.owner or (shooter and not are_enemies(shooter, s)):
				continue   # allies' shots sail straight past
			var struck := false
			if s.kraken:
				struck = s.dive_t <= 0.0 and s.pos.distance_squared_to(p) < C.KRAKEN_RADIUS * C.KRAKEN_RADIUS
			else:
				struck = Geometry2D.get_closest_point_to_segment(p, s.stern(), s.bow()).distance_squared_to(p) < C.SHIP_RADIUS * C.SHIP_RADIUS
			if struck:
				end = BallEnd.SHIP
				target_id = s.id
				damage(s, C.BALL_DAMAGE, b.owner, true)
				if b.fire and s.alive and is_live() and s.harbor < 0 and s.shield_t <= 0.0:
					s.burn_t = C.FIRE_BURN_TIME
					s.burn_by = b.owner
				break
		if end < 0:
			for id in mines.keys():
				if mines[id].pos.distance_squared_to(p) < 64.0:
					end = BallEnd.MINE
					_explode_mine(id, b.owner)
					break
		if end < 0 and map.is_land(p):
			end = BallEnd.LAND
		if end < 0 and age >= b.flight:
			end = BallEnd.SPLASH
		if end >= 0:
			_emit(Ev.BALL_END, [b.id, p.x, p.y, end, target_id])
			balls.remove_at(i)
		else:
			i += 1


func _update_mines(dt: float) -> void:
	for id in mines.keys():
		if not mines.has(id):
			continue   # already gone in a chain reaction this tick
		var m: Dictionary = mines[id]
		m.arm_t -= dt
		if m.arm_t > 0.0:
			continue
		for s in ships.values():
			var reach := C.KRAKEN_RADIUS if s.kraken else 15.0
			if s.alive and s.dive_t <= 0.0 and s.pos.distance_squared_to(m.pos) < reach * reach:
				_explode_mine(id, m.owner)
				break


func _explode_mine(id: int, by: int) -> void:
	if not mines.has(id):
		return
	var m: Dictionary = mines[id]
	mines.erase(id)
	_emit(Ev.MINE_DEL, [id, true, m.pos.x, m.pos.y])
	for s in ships.values():
		if not s.alive:
			continue
		var d: float = s.pos.distance_to(m.pos)
		if d < C.MINE_BLAST_RADIUS:
			damage(s, C.MINE_DAMAGE * (1.0 - 0.5 * d / C.MINE_BLAST_RADIUS), by, false)
	# Chain reactions are half the fun.
	for other in mines.keys():
		if mines.has(other) and mines[other].pos.distance_to(m.pos) < C.MINE_BLAST_RADIUS:
			_explode_mine(other, by)


func _update_pickups() -> void:
	for id in pickups.keys():
		var pk: Dictionary = pickups[id]
		if pk.type == C.Pick.COIN and time - pk.born > C.COIN_LIFETIME:
			pickups.erase(id)   # loot sinks eventually, so the sea never fills up with coins
			_emit(Ev.PICK_DEL, [id, -1])
			continue
		for s in ships.values():
			if not s.alive or s.kraken or s.pos.distance_squared_to(pk.pos) > C.PICKUP_RADIUS * C.PICKUP_RADIUS:
				continue
			if pk.type == C.Pick.CARGO and s.cargo:
				continue   # the hold is full
			_collect(s, pk)
			pickups.erase(id)
			_emit(Ev.PICK_DEL, [id, s.id])
			break


func _collect(s: SimShip, pk: Dictionary) -> void:
	var t: int = pk.type
	match t:
		C.Pick.COIN:
			if is_live():
				s.gold += pk.amount
		C.Pick.CARGO:
			s.cargo = true
			s.cargo_from = -2
		C.Pick.REPAIR:
			s.hp = minf(s.max_hp(), s.hp + C.REPAIR_AMOUNT)
			s.burn_t = 0.0
		C.Pick.MINES:
			s.mines += C.MINES_PER_PICKUP
		_:
			s.power = t
			s.power_t = C.POWER_TIME[t]
			if t == C.Pick.SHIELD:
				s.shield_t = maxf(s.shield_t, s.power_t)
	_emit(Ev.POWER, [s.id, t, pk.amount])


func _update_spawners(dt: float) -> void:
	if round_state == C.Round.ENDED or round_state == C.Round.COUNTDOWN:
		return
	_crate_t -= dt
	if _crate_t <= 0.0:
		_crate_t = C.CRATE_SPAWN_EVERY
		var crates := 0
		for pk in pickups.values():
			if pk.type != C.Pick.COIN:
				crates += 1
		if crates < C.MAX_SEA_CRATES:
			_spawn_sea_crate()
	_mine_t -= dt
	if _mine_t <= 0.0:
		_mine_t = C.MINE_SPAWN_EVERY
		var wild := 0
		for m in mines.values():
			if m.owner == -1:
				wild += 1
		if wild < C.MAX_SEA_MINES:
			_spawn_mine(map.random_open_water(_rng, 0.4), -1, true)


func _spawn_sea_crate() -> void:
	var roll := _rng.randf()
	var t: int
	if roll < 0.18: t = C.Pick.REPAIR
	elif roll < 0.34: t = C.Pick.TRIPLE
	elif roll < 0.50: t = C.Pick.FIRE
	elif roll < 0.64: t = C.Pick.SPEED
	elif roll < 0.76: t = C.Pick.SHIELD
	elif roll < 0.88: t = C.Pick.MINES
	else: t = C.Pick.COIN
	_spawn_pickup(t, map.random_open_water(_rng), 40 if t == C.Pick.COIN else 0)


func _spawn_pickup(t: int, p: Vector2, amount := 0) -> void:
	p.x = clampf(p.x, 30.0, C.MAP_W - 30.0)
	p.y = clampf(p.y, 30.0, C.MAP_H - 30.0)
	if map.is_land(p):
		p += map.push_out(p, 12.0)
	var id := _next_pick
	_next_pick += 1
	pickups[id] = {"type": t, "pos": p, "amount": amount, "born": time}
	_emit(Ev.PICK_ADD, [id, t, p.x, p.y, amount])


func _spawn_mine(p: Vector2, owner: int, instant: bool) -> void:
	var id := _next_mine
	_next_mine += 1
	mines[id] = {"pos": p, "owner": owner, "arm_t": 0.0 if instant else C.MINE_ARM_TIME}
	_emit(Ev.MINE_ADD, [id, p.x, p.y, owner])


# =============================================================================================
# Damage, sinking, loot
# =============================================================================================

func damage(s: SimShip, amount: float, by: int, from_ball: bool) -> void:
	if not s.alive:
		return
	var attacker: SimShip = ships.get(by)
	if attacker and attacker != s and not are_enemies(attacker, s):
		return   # no friendly fire
	if s.kraken and s.dive_t > 0.0:
		return
	if not is_live() or (s.harbor >= 0 and not s.kraken) or s.shield_t > 0.0:
		_emit(Ev.DEFLECT, [s.id])
		return
	s.hp -= amount
	if s.kraken and attacker and attacker != s:
		attacker.damage_dealt += amount
		var before := int((attacker.damage_dealt - amount) * C.KRAKEN_GOLD_PER_DAMAGE)
		attacker.gold += int(attacker.damage_dealt * C.KRAKEN_GOLD_PER_DAMAGE) - before
	if by >= 0 and by != s.id:
		s.last_hit_by = by
		s.last_hit_time = time
	_emit(Ev.HIT, [s.id, int(round(amount)), by])
	if s.hp <= 0.0:
		var killer := by
		if (killer < 0 or killer == s.id) and time - s.last_hit_time < 6.0:
			killer = s.last_hit_by   # whoever softened you up gets the credit
		_sink(s, killer)


func bounty(s: SimShip) -> int:
	if mode == C.Mode.KRAKEN and round_state != C.Round.WARMUP:
		return 0
	var b := s.streak * C.STREAK_BOUNTY
	if s.id == leader_id:
		b += C.LEADER_BOUNTY
	return b


func _sink(s: SimShip, killer_id: int) -> void:
	s.alive = false
	s.hp = 0.0
	s.speed = 0.0
	s.sink_t = 0.0
	s.respawn_t = C.RESPAWN_TIME
	s.burn_t = 0.0
	s.power = -1
	s.deaths += 1
	var killer: SimShip = ships.get(killer_id)
	if killer != null and not are_enemies(killer, s):
		killer = null
	var pay := 0
	if s.kraken:
		s.respawn_t = 9999.0   # the Kraken doesn't come back: the round is over
		if killer:
			killer.gold += C.KRAKEN_SLAYER_PAY
			killer.kills += 1
		_emit(Ev.FEED, ["%s slew the Kraken!  +%d" % [killer.name, C.KRAKEN_SLAYER_PAY] if killer else "The Kraken is dead!", 4])
		_emit(Ev.SINK, [s.id, killer_id, C.KRAKEN_SLAYER_PAY if killer else 0])
		_end_round(0, "The Kraken is slain! The fleet wins!")
		return
	if killer != null and killer.kraken:
		killer.kills += 1
		_emit(Ev.FEED, ["The Kraken dragged %s under" % s.name, s.team])
		killer = null
		killer_id = kraken_id
	if mode == C.Mode.KRAKEN and is_live():
		team_score[0] -= 1
		team_score[1] += 1
	if killer != null and killer != s:
		pay = C.KILL_PAY + bounty(s)
		if mode == C.Mode.TEAMS and killer.side >= 0:
			team_score[killer.side] += 1
		killer.kills += 1
		killer.streak += 1
		killer.gold += pay
		_emit(Ev.FEED, ["%s sank %s  +%d" % [killer.name, s.name, pay], killer.team])
		if killer.streak == 3:
			_emit(Ev.BANNER, [-1, "%s is on a rampage!" % killer.name, killer.team])
		elif killer.streak == 5:
			_emit(Ev.BANNER, [-1, "%s is the TERROR OF THE SEAS!" % killer.name, killer.team])
	else:
		_emit(Ev.FEED, ["%s went to Davy Jones" % s.name, s.team])
	if s.streak >= 3 and killer != null:
		_emit(Ev.BANNER, [-1, "%s ended %s's rampage!" % [killer.name, s.name], killer.team])
	s.streak = 0
	s.clean_runs = 0
	_drop_loot(s)
	_emit(Ev.SINK, [s.id, killer_id, pay])
	if mode == C.Mode.KRAKEN and is_live() and team_score[0] <= 0:
		_end_round(1, "The fleet is lost! The Kraken wins!")


func _drop_loot(s: SimShip) -> void:
	var lost := int(s.gold * C.LOOT_DROP_FRACTION)
	if lost > 0 and is_live():
		s.gold -= lost
		var piles := clampi(lost / 15, 1, 6)
		for i in piles:
			var amt := lost / piles + (lost % piles if i == 0 else 0)
			_spawn_pickup(C.Pick.COIN, s.pos + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(8.0, 34.0), amt)
	if s.cargo:
		_spawn_pickup(C.Pick.CARGO, s.pos + Vector2(_rng.randf_range(-10, 10), _rng.randf_range(-10, 10)))
		s.cargo = false
		s.cargo_from = -1
	if _rng.randf() < 0.45:
		_spawn_pickup([C.Pick.REPAIR, C.Pick.TRIPLE, C.Pick.FIRE, C.Pick.SPEED, C.Pick.SHIELD, C.Pick.MINES][_rng.randi() % 6],
			s.pos + Vector2.from_angle(_rng.randf() * TAU) * 20.0)


func _respawn(s: SimShip, first: bool, port := -1, slot := -1) -> void:
	if s.kraken:
		return
	if port < 0 and mode == C.Mode.TEAMS and s.side >= 0 and round_state != C.Round.WARMUP:
		port = s.side
	if port < 0:
		# Respawn at the port with fewer ships around it.
		var counts := [0, 0]
		for o in ships.values():
			if o != s and o.alive:
				counts[0 if o.pos.x < C.MAP_W * 0.5 else 1] += 1
		port = 0 if counts[0] < counts[1] else (1 if counts[1] < counts[0] else _rng.randi() % 2)
	if slot < 0:
		slot = _rng.randi() % 21
	var sp := map.spawn_point(port, slot)
	s.pos = sp.pos
	s.rot = sp.rot
	s.speed = 0.0
	s.alive = true
	s.hp = s.max_hp()
	s.life += 1
	s.in_sail = 0
	s.in_rudder = 0.0
	s.reload = [0.0, 0.0]
	s.shield_t = C.SPAWN_SHIELD
	s.burn_t = 0.0
	s.cargo = false
	s.cargo_from = -1
	s.docked = -1
	_emit(Ev.RESPAWN, [s.id, s.life, first])


func _update_leader() -> void:
	var best: SimShip = null
	for s in ships.values():
		if best == null or s.worth() > best.worth():
			best = s
	var new_id := -1
	if best != null and best.worth() >= 300 and is_live() and mode == C.Mode.PLUNDER:
		new_id = best.id
	if new_id != leader_id and new_id >= 0:
		_emit(Ev.BANNER, [-1, "%s is the richest pirate: +%d bounty!" % [best.name, C.LEADER_BOUNTY], best.team])
	leader_id = new_id


# =============================================================================================
# Snapshots and the join state
# =============================================================================================

## The world as clients need to draw it. Fields per ship, in order (see View.S_* constants).
func snapshot() -> Dictionary:
	var out := {}
	for s in ships.values():
		var flags := 0
		if s.alive: flags |= FLAG_ALIVE
		if s.cargo: flags |= FLAG_CARGO
		if s.shield_t > 0.0: flags |= FLAG_SHIELD
		if s.burn_t > 0.0: flags |= FLAG_BURNING
		if bounty(s) >= C.WANTED_AT: flags |= FLAG_WANTED
		if s.bot != null: flags |= FLAG_BOT
		if s.harbor >= 0: flags |= FLAG_HARBOR
		if s.docked >= 0: flags |= FLAG_DOCKED
		if s.side >= 0: flags |= FLAG_SIDE_SET
		if s.side == 1: flags |= FLAG_SIDE_BLUE
		var rl := C.reload_time(s.up[C.Up.RELOAD])
		var ready_l: float = 1.0 - s.reload[0] / rl
		var ready_r: float = 1.0 - s.reload[1] / rl
		var mhp: float = s.max_hp()
		var mines_or_dive: int = s.mines
		if s.kraken:
			flags |= FLAG_KRAKEN
			if s.dive_t > 0.0: flags |= FLAG_DIVED
			ready_l = 1.0 - s.slam_cd / C.KRAKEN_SLAM_COOLDOWN
			ready_r = 1.0 - s.wave_cd / C.KRAKEN_WAVE_COOLDOWN
			mines_or_dive = int(100.0 * (1.0 - s.dive_cd / C.KRAKEN_DIVE_COOLDOWN))
			mhp = s.get_meta("max_hp", mhp)
		out[s.id] = [s.pos.x, s.pos.y, s.rot, s.hp, mhp, s.speed, flags,
			s.power, maxf(s.power_t, 0.0), s.docked, ready_l, ready_r,
			s.sink_t, mines_or_dive, s.gold, s.life, s.cargo_from, s.respawn_t]
	return {"t": time, "state": round_state, "round_t": round_t, "ships": out,
		"mode": mode, "score_a": team_score[0], "score_b": team_score[1]}


## Slower-changing per-player numbers for the scoreboard.
func stats() -> Array:
	var out := []
	for s in ships.values():
		out.append([s.id, s.gold, s.spent, s.kills, s.deaths, s.deliveries, s.up[0], s.up[1], s.up[2], s.up[3], bounty(s), s.clean_runs, int(s.damage_dealt)])
	return out


func welcome_state() -> Dictionary:
	var roster := []
	for s in ships.values():
		roster.append([s.id, s.name, s.team, s.bot != null])
	var pk := []
	for id in pickups:
		pk.append([id, pickups[id].type, pickups[id].pos.x, pickups[id].pos.y, pickups[id].amount])
	var mn := []
	for id in mines:
		mn.append([id, mines[id].pos.x, mines[id].pos.y, mines[id].owner])
	return {"seed": map.map_seed, "roster": roster, "pickups": pk, "mines": mn,
		"state": round_state, "round_t": round_t, "time": time, "results": results, "minutes": round_minutes, "mode": mode}


# =============================================================================================
# The Kraken
# =============================================================================================
# The Kraken is a SimShip with kraken = true, so it reuses the input, snapshot and network code.
# Its "guns" are abilities: port fire = tentacle slam, starboard = tidal wave, keg = dive.

func _update_kraken(s: SimShip, dt: float) -> void:
	var locked := controls_locked()
	s.slam_cd = maxf(0.0, s.slam_cd - dt)
	s.wave_cd = maxf(0.0, s.wave_cd - dt)
	s.dive_cd = maxf(0.0, s.dive_cd - dt)
	var mhp: float = s.get_meta("max_hp", s.hp)
	if time - s.last_hit_time > 4.0:
		s.hp = minf(mhp, s.hp + C.KRAKEN_REGEN * dt)
	# --- Swimming: turns on the spot, much faster underwater ---
	var sail := 0 if locked else s.in_sail
	var rudder := 0.0 if locked else s.in_rudder
	var top := C.KRAKEN_SPEED * (C.KRAKEN_DIVE_SPEED if s.dive_t > 0.0 else 1.0)
	s.speed = move_toward(s.speed, top * sail / 3.0, 140.0 * dt)
	s.rot = wrapf(s.rot + rudder * C.KRAKEN_TURN * dt, -PI, PI)
	s.pos += Vector2.from_angle(s.rot) * s.speed * dt
	var corr := map.push_out(s.pos, C.KRAKEN_RADIUS - 4.0)
	if corr != Vector2.ZERO:
		s.pos += corr
		s.speed *= 0.7
	# Harbours are sanctuaries: the Kraken can't come in.
	for d in map.docks:
		var away := s.pos - d
		var keep := C.HARBOR_RADIUS + C.KRAKEN_RADIUS
		if away.length() < keep:
			s.pos = d + away.normalized() * keep
	s.pos.x = clampf(s.pos.x, 40.0, C.MAP_W - 40.0)
	s.pos.y = clampf(s.pos.y, 40.0, C.MAP_H - 40.0)
	# --- Diving ---
	if s.dive_t > 0.0:
		s.dive_t -= dt
		if s.dive_t <= 0.0:
			_emit(Ev.KRAKEN_DIVE, [s.id, false, s.pos.x, s.pos.y])
			_area_damage(s, s.pos, C.KRAKEN_SURFACE_RADIUS, C.KRAKEN_SURFACE_DAMAGE, 30.0)
	# --- Abilities (the same press counters as broadsides and kegs) ---
	var wants_slam := s.in_fire[0] != s.done_fire[0]
	var wants_wave := s.in_fire[1] != s.done_fire[1]
	var wants_dive := s.in_mine != s.done_mine
	s.done_fire[0] = s.in_fire[0]
	s.done_fire[1] = s.in_fire[1]
	s.done_mine = s.in_mine
	if locked:
		return
	if wants_slam and s.slam_cd <= 0.0 and s.dive_t <= 0.0:
		s.slam_cd = C.KRAKEN_SLAM_COOLDOWN
		var at := s.pos + Vector2.from_angle(s.rot) * C.KRAKEN_SLAM_REACH
		var hit_t := time + C.KRAKEN_SLAM_WINDUP
		_slams.append({"pos": at, "t": hit_t, "owner": s.id})
		_emit(Ev.KRAKEN_SLAM, [s.id, at.x, at.y, hit_t])
	if wants_wave and s.wave_cd <= 0.0 and s.dive_t <= 0.0:
		s.wave_cd = C.KRAKEN_WAVE_COOLDOWN
		_emit(Ev.KRAKEN_WAVE, [s.id, s.pos.x, s.pos.y])
		_area_damage(s, s.pos, C.KRAKEN_WAVE_RADIUS, C.KRAKEN_WAVE_DAMAGE, 45.0)
	if wants_dive and s.dive_cd <= 0.0 and s.dive_t <= 0.0:
		s.dive_cd = C.KRAKEN_DIVE_COOLDOWN
		s.dive_t = C.KRAKEN_DIVE_TIME
		_emit(Ev.KRAKEN_DIVE, [s.id, true, s.pos.x, s.pos.y])


func _update_slams() -> void:
	var i := 0
	while i < _slams.size():
		var sl: Dictionary = _slams[i]
		if time < sl.t:
			i += 1
			continue
		_slams.remove_at(i)
		var k: SimShip = ships.get(sl.owner)
		if k == null or not k.alive:
			continue
		_area_damage(k, sl.pos, C.KRAKEN_SLAM_RADIUS, C.KRAKEN_SLAM_DAMAGE, 20.0)
		for id in mines.keys():
			if mines.has(id) and mines[id].pos.distance_to(sl.pos) < C.KRAKEN_SLAM_RADIUS:
				_explode_mine(id, k.id)


## Hurts every enemy of `by` within radius (full damage at the centre, half at the edge) and
## shoves them outwards.
func _area_damage(by: SimShip, centre: Vector2, radius: float, amount: float, shove: float) -> void:
	for s in ships.values():
		if not s.alive or not are_enemies(by, s):
			continue
		var d: float = s.pos.distance_to(centre)
		if d > radius:
			continue
		if shove > 0.0 and s.harbor < 0:
			s.pos += (s.pos - centre).normalized() * shove * (1.0 - d / radius)
			s.pos += map.push_out(s.pos, 10.0)
			s.speed *= 0.4
		damage(s, amount * (1.0 - 0.5 * d / radius), by.id, false)


func _kraken_bump(k: SimShip, s: SimShip) -> void:
	if k.dive_t > 0.0:
		return   # it's underneath you
	var d := s.pos - k.pos
	var min_d := C.KRAKEN_RADIUS + 10.0
	if d.length_squared() >= min_d * min_d:
		return
	var l := maxf(d.length(), 0.01)
	s.pos = k.pos + d / l * min_d   # the monster doesn't budge; the ship gets shoved
	s.speed *= 0.5
	if s.ram_cd <= 0.0:
		s.ram_cd = 0.8
		damage(s, C.KRAKEN_TOUCH_DAMAGE, k.id, false)
