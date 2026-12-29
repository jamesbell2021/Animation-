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
	BOSS_SPECIAL, GHOST_BOAT, GHOST_BOAT_END, MONSTER_BREATH, MONSTER_STOMP, SHARK_BITE, SHARK_BREACH,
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
const FLAG_BOSS := 256
const FLAG_SPECIAL := 512
const FLAG_SIDE_BLUE := 1024
const FLAG_SIDE_SET := 2048
const FLAG_SLOWED := 4096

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
var boss_ai := true      # Kraken mode: true = the computer plays it, false = a random player
var weather_pick := C.Weather.CLEAR   # what the host chose (maybe "random")
var weather := C.Weather.CLEAR        # what it's actually doing this round
var bot_skill := C.Skill.NORMAL
var mission: Mission = null           # campaign only: scripts the round and decides who won
var team_score := [0, 0]   # Team Battle: sinks per side. Kraken mode: [fleet lives, ships sunk]
var boss_id := -1
var boss_kind := C.Boss.KRAKEN   # which boss this round (set from the mode)
var boats := {}            # Mary Celeste skeleton boats: id -> {pos, target, t, owner}
var _next_boat := 1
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
	if mission:
		mission.on_event(type, args)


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
	if C.is_boss_mode(mode):
		return a.side != b.side   # the boss is side 1, and a mission can give it helpers
	return true


## Players here right now (not the ones who have dropped out).
func human_count() -> int:
	var n := 0
	for s in ships.values():
		if s.peer > 0:
			n += 1
	return n


## "Easy" is there to help the players. In a boss battle the bots are on their side, so it only goes
## easy on the boss.
func bot_skill_for(s: SimShip) -> int:
	return maxi(bot_skill, C.Skill.NORMAL) if C.is_boss_mode(mode) and not s.boss else bot_skill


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
	s.human = not is_bot
	if is_bot:
		s.bot = BotBrain.new(_rng.randi(), bot_skill_for(s))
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
		elif C.is_boss_mode(mode):
			s.side = 0
			team_score[0] += 1   # one more ship joins the fleet
	_emit(Ev.SHIP_ADD, [s.id, s.name, s.team, is_bot])
	_emit(Ev.FEED, ["%s %s" % [s.name, "joins the fleet" if not is_bot else "sets sail"], s.team])
	_respawn(s, true)
	return s


## Campaign: a scripted ship on one side, built from C.SHIP_TYPES.
func add_mission_ship(type: String, ship_name: String, team: int, side: int, pos: Vector2, rot: float, hp_mult: float, skill: int) -> SimShip:
	if ships.size() >= C.MAX_SHIPS:
		return null
	var t: Dictionary = C.SHIP_TYPES[type]
	var s := SimShip.new()
	while ships.has(_next_ship_id):
		_next_ship_id = _next_ship_id % 250 + 1
	s.id = _next_ship_id
	_next_ship_id = _next_ship_id % 250 + 1
	s.name = ship_name.left(16)
	s.team = team
	s.side = side
	s.bot = BotBrain.new(_rng.randi(), skill)
	s.hp_mult = float(t.hp) * hp_mult
	s.spd_mult = t.speed
	s.guns = t.guns
	s.gold = t.gold
	s.pos = pos
	s.rot = rot
	s.hp = s.max_hp()
	s.life = 1
	ships[s.id] = s
	_emit(Ev.SHIP_ADD, [s.id, s.name, s.team, true])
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
	if s.boss and is_live():
		boss_id = -1
		_end_round(0, "%s fled! The fleet wins!" % C.BOSS_NAMES[boss_kind])


## Makes room for someone. A bot goes first, then whichever captain dropped out longest ago.
func remove_one_bot() -> bool:
	var pick: SimShip = null
	for s in ships.values():
		if s.boss or s.peer > 0:
			continue
		if not s.human:
			pick = s
			break
		if pick == null or s.gone_t < pick.gone_t:
			pick = s
	if pick:
		remove_ship(pick.id)
	return pick != null


# --- Captains who drop out ---------------------------------------------------------------------
# A phone gets locked, the Wi-Fi hiccups, someone closes the game by mistake. Their first mate (a
# bot) minds the ship, so they come back to the same ship, gold and upgrades. It's kept for them
# until the round is over.

func first_mate(s: SimShip) -> void:
	if s.bot == null:
		s.bot = BotBrain.new(_rng.randi(), bot_skill_for(s))
		s.bot.minding = true


func captain_gone(s: SimShip) -> void:
	s.peer = 0
	s.gone_t = time
	first_mate(s)
	announce_gone(s)


func announce_gone(s: SimShip) -> void:
	if not s.missed:
		s.missed = true
		_emit(Ev.FEED, ["%s's first mate takes the helm" % s.name, s.team])


## They're back. Their game counts its shots from `fire` and `mine`, so nothing goes off by itself.
func captain_back(s: SimShip, peer: int, fire := [0, 0], mine := 0) -> void:
	s.peer = peer
	s.bot = null
	s.in_sail = 0
	s.in_rudder = 0.0
	for side in 2:
		s.in_fire[side] = fire[side]
		s.done_fire[side] = fire[side]
	s.in_mine = mine
	s.done_mine = mine
	if s.missed:
		s.missed = false
		_emit(Ev.FEED, ["%s is back at the helm" % s.name, s.team])


## The ship this person was sailing before, if it's still here.
func ship_of(who: String) -> SimShip:
	var found: SimShip = null
	for s in ships.values():
		if who != "" and s.human and s.who == who and s.peer != 1 and (found == null or s.peer == 0):
			found = s
	return found


## The round is over: nobody's coming back for these.
func _drop_absent() -> void:
	for s in ships.values():
		if s.human and s.peer == 0:
			remove_ship(s.id)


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
		if s.peer == peer and peer > 0:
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
	if round_state != C.Round.PLAYING or mission:
		return   # campaign upgrades are bought between missions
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
	_drop_absent()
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
	_clear_boats()
	_clear_boss()
	var slot := [0, 0]
	var order := ships.values()
	order.shuffle()
	team_score = [0, 0]
	weather = weather_pick
	if weather == C.Weather.RANDOM:
		weather = [C.Weather.CLEAR, C.Weather.FOG, C.Weather.STORM][_rng.randi() % 3]
	var n := 0
	for s in order:
		s.reset_round_stats()
		s.side = -1
		if mode == C.Mode.TEAMS:
			s.side = n % 2   # shuffled, then alternated: random but even teams
		elif C.is_boss_mode(mode):
			s.side = 0
		n += 1
	if C.is_boss_mode(mode):
		_make_boss()
	if mission == null:
		for s in ships.values():
			if s.bot:
				s.bot.skill = bot_skill_for(s)
	if mission:
		mission.begin(self)
		_emit(Ev.ROUND, [round_state, round_t])
		return
	for s in order:
		if s.boss:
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
	weather = C.Weather.CLEAR
	_slams.clear()
	_clear_boats()
	_clear_boss()
	_drop_absent()
	for s in ships.values():
		s.side = -1
	team_score = [0, 0]
	_emit(Ev.ROUND, [round_state, 0.0])


## Boss modes: turn a random player into the boss, or let the computer play it.
func _make_boss() -> void:
	var pirates := 0
	for s in ships.values():
		pirates += 1
	var k: SimShip = null
	if not boss_ai:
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
		k.name = C.BOSS_NAMES[C.boss_kind(mode)]
		k.team = 4
		k.bot = BotBrain.new(_rng.randi(), bot_skill)
		k.set_meta("ai_boss", true)
		ships[k.id] = k
		_emit(Ev.SHIP_ADD, [k.id, k.name, k.team, true])
	boss_kind = C.boss_kind(mode)
	k.boss = true
	k.side = 1
	boss_id = k.id
	team_score = [maxi(1, pirates) * C.FLEET_LIVES_PER_PIRATE + 3, 0]
	k.pos = Vector2(C.MAP_W * 0.5, C.MAP_H * 0.5)
	k.pos += map.push_out(k.pos, boss_radius() + 10.0)
	k.rot = _rng.randf() * TAU
	k.speed = 0.0
	k.alive = true
	k.life += 1
	k.hp = C.BOSS_BASE_HP[boss_kind] * boss_share(C.BOSS_SMALL_HP) + C.BOSS_HP_PER_PIRATE[boss_kind] * maxi(1, pirates)
	k.set_meta("max_hp", k.hp)
	k.shield_t = 0.0
	k.cd_q = 0.0
	k.cd_e = 0.0
	k.cd_space = 0.0
	k.special_t = 0.0
	k.breath_t = 0.0
	k.breach_t = 0.0
	k.burn_t = 0.0
	k.power = -1
	k.cargo = false
	_emit(Ev.RESPAWN, [k.id, k.life, false])
	var arrives: String = ["The Kraken rises from the deep!", "The Mary Celeste drifts out of the fog...", "The Scorchasaur stomps out of the sea!", "A huge fin cuts through the water... the Megalodon!"][boss_kind]
	_emit(Ev.BANNER, [-1, "%s is %s!" % [k.name, C.BOSS_NAMES[boss_kind].to_upper()] if not k.has_meta("ai_boss") else arrives, 4])


func _clear_boss() -> void:
	for s in ships.values():
		if s.boss:
			s.boss = false
			if s.has_meta("ai_boss"):
				ships.erase(s.id)
				_emit(Ev.SHIP_DEL, [s.id])
			else:
				_respawn(s, false)
	boss_id = -1


func _update_round(dt: float) -> void:
	match round_state:
		C.Round.COUNTDOWN:
			round_t -= dt
			if round_t <= 0.0:
				round_state = C.Round.PLAYING
				round_t = round_minutes * 60.0 if mission == null else mission.time_limit
				_emit(Ev.ROUND, [round_state, round_t])
		C.Round.PLAYING:
			round_t -= dt
			if mission:
				mission.tick(dt)
			elif round_t <= 0.0:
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
			_ when C.is_boss_mode(mode):
				winner_side = 1
				winner_text = "Time's up. %s rules the sea!" % C.BOSS_NAMES[boss_kind]
	var list := ships.values()
	list.sort_custom(func(a, b): return a.worth() > b.worth())
	var podium := []
	for s in list:
		if podium.size() < 3 and not s.boss:
			podium.append([s.id, s.name, s.team, s.worth()])
	var awards := []
	awards.append(_award("Scourge of the Seas", "most sinks", func(s): return s.kills))
	awards.append(_award("Merchant Prince", "most deliveries", func(s): return s.deliveries))
	awards.append(_award("Shipwright", "most upgrades", func(s): return s.up[0] + s.up[1] + s.up[2] + s.up[3]))
	awards.append(_award("Fish Food", "sunk the most", func(s): return s.deaths))
	if C.is_boss_mode(mode):
		awards[2] = _award(["Kraken Wrangler", "Ghostbuster", "Monster Tamer", "Shark Hunter"][boss_kind], "damage to the boss", func(s): return int(s.damage_dealt))
	results = {"podium": podium, "awards": awards, "mode": mode, "winner": winner_text, "winner_side": winner_side,
		"scores": team_score.duplicate(), "report": battle_report()}
	_emit(Ev.ROUND, [round_state, 0.0, results])


## Every captain's numbers for the end-of-round battle report, best damage first:
## [id, name, team, shots, hits, damage dealt, damage taken, sinks, sunk, deliveries, worth]
func battle_report() -> Array:
	var out := []
	for s in ships.values():
		if not s.boss or s.human:
			out.append([s.id, s.name, s.team, s.shots, s.hits, int(s.dmg_out), int(s.dmg_in), s.kills, s.deaths, s.deliveries, s.worth()])
	out.sort_custom(func(a, b): return a[5] > b[5])
	return out


## Campaign: the mission has decided. Called once, from Mission.tick.
func finish_mission(info: Dictionary) -> void:
	round_state = C.Round.ENDED
	results = info
	results["mode"] = mode
	results["report"] = battle_report()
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
	_update_boats(dt)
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
			if mission and not mission.may_respawn(s):
				if s.id != mission.player_id:
					ships.erase(s.id)   # campaign ships stay sunk
					_emit(Ev.SHIP_DEL, [s.id])
				return
			_respawn(s, false)
		return
	s.shield_t = maxf(0.0, s.shield_t - dt)
	s.ram_cd = maxf(0.0, s.ram_cd - dt)
	s.slow_t = maxf(0.0, s.slow_t - dt)
	if s.power >= 0:
		s.power_t -= dt
		if s.power_t <= 0.0:
			s.power = -1
	for side in 2:
		s.reload[side] = maxf(0.0, s.reload[side] - dt)
	if s.boss:
		_update_boss(s, dt)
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
	if weather == C.Weather.STORM and s.harbor < 0 and is_live():
		s.pos += C.wind(time) * dt   # gusts shove you off course; harbours are sheltered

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
	if mission and s.side == 1:
		s.harbor = -1   # no port will shelter the campaign's villains
	var was_docked := s.docked
	s.docked = -1
	if s.harbor >= 0 and s.pos.distance_to(map.docks[s.harbor]) < C.DOCK_RADIUS and s.speed < C.DOCK_MAX_SPEED:
		s.docked = s.harbor
	if s.docked >= 0:
		s.hp = minf(s.max_hp(), s.hp + C.DOCK_REPAIR_PER_SEC * dt)
		s.burn_t = 0.0
		if mission == null and (was_docked != s.docked or not s.cargo):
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
	var n := s.cannons()
	if n <= 0:
		return
	# A special-shot powerup beats whatever the ship's own locker holds.
	var special: int = s.power if s.power in [C.Pick.FIRE, C.Pick.CHAIN, C.Pick.GRAPE] else s.ammo
	var kind := C.Shot.ROUND
	var dmg := C.BALL_DAMAGE
	var spread := C.BALL_SPREAD
	var range_k := 1.0
	var pellets := 1
	match special:
		C.Pick.FIRE:
			kind = C.Shot.FIRE
		C.Pick.CHAIN:
			kind = C.Shot.CHAIN
			dmg = C.CHAIN_DAMAGE
		C.Pick.GRAPE:
			kind = C.Shot.GRAPE
			dmg = C.GRAPE_DAMAGE
			spread = C.GRAPE_SPREAD
			range_k = C.GRAPE_FLIGHT / C.BALL_FLIGHT
			pellets = C.GRAPE_PELLETS
	dmg *= battle_guns()
	if s.bot:
		spread *= C.SKILL_SPREAD[s.bot.skill]
	var rows := 2 if s.power == C.Pick.TRIPLE else 1
	var out := C.side_dir(s.rot, side)
	var along := Vector2.from_angle(s.rot)
	var ship_vel := along * s.speed
	var volley := _next_ball     # every ball of this broadside carries the number of the first
	var shot := []
	for row in rows:
		for i in n * pellets:
			var gun := i / pellets
			var k := (float(gun) / maxf(1.0, n - 1.0) - 0.5) if n > 1 else 0.0
			var origin := s.pos + along * k * C.SHIP_HALF_LEN * 1.5 + out * 6.0
			var dir := out.rotated(_rng.randf_range(-spread, spread) + (row - 0.5) * 0.12 * (rows - 1))
			var spd := C.BALL_SPEED * _rng.randf_range(0.95, 1.05) * (1.0 + 0.1 * row)
			var vel := dir * spd + ship_vel * 0.6
			var flight := C.BALL_FLIGHT * range_k * _rng.randf_range(0.92, 1.0)
			var b := {"id": _next_ball, "o": origin, "v": vel, "t0": time, "flight": flight,
				"owner": s.id, "kind": kind, "delay": row * 0.12 + gun * 0.03, "dmg": dmg, "volley": volley}
			_next_ball += 1
			balls.append(b)
			shot.append([b.id, origin.x, origin.y, vel.x, vel.y, flight, kind, b.delay])
	if is_live():
		s.shots += shot.size()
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
			if a.boss or b.boss:
				_boss_bump(a if a.boss else b, b if a.boss else a)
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
			if closing > 0.0:     # only while pushing together, or touching hulls would be glued in place
				a.speed = maxf(a.speed * 0.7, minf(a.speed, C.BUMP_SPEED))
				b.speed = maxf(b.speed * 0.7, minf(b.speed, C.BUMP_SPEED))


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
			if s.boss:
				struck = not untouchable(s) and s.pos.distance_squared_to(p) < boss_radius() * boss_radius()
			else:
				struck = Geometry2D.get_closest_point_to_segment(p, s.stern(), s.bow()).distance_squared_to(p) < C.SHIP_RADIUS * C.SHIP_RADIUS
			if struck:
				end = BallEnd.SHIP
				target_id = s.id
				if shooter and is_live():
					shooter.hits += 1
				_ball_hits(s, b)
				if s.alive and is_live() and (s.harbor < 0 or s.boss) and s.shield_t <= 0.0:
					if b.kind == C.Shot.FIRE:
						s.burn_t = C.FIRE_BURN_TIME
						s.burn_by = b.owner
					elif b.kind == C.Shot.CHAIN:
						s.slow_t = C.CHAIN_SLOW_TIME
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


func _ball_hits(s: SimShip, b: Dictionary) -> void:
	var hurt: float = b.dmg
	if mission == null and not s.boss and b.has("volley"):
		if s.volley != b.volley:
			s.volley = b.volley
			s.volley_dmg = 0.0
		hurt = minf(hurt, s.max_hp() * C.BROADSIDE_MOST - s.volley_dmg)
		s.volley_dmg += hurt
	if hurt > 0.0:
		damage(s, hurt, b.owner, true)


func _update_mines(dt: float) -> void:
	for id in mines.keys():
		if not mines.has(id):
			continue   # already gone in a chain reaction this tick
		var m: Dictionary = mines[id]
		m.arm_t -= dt
		if m.arm_t > 0.0:
			continue
		for s in ships.values():
			var reach := boss_radius() if s.boss else 15.0
			if s.alive and not untouchable(s) and s.pos.distance_squared_to(m.pos) < reach * reach:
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
			if not s.alive or s.boss or s.pos.distance_squared_to(pk.pos) > C.PICKUP_RADIUS * C.PICKUP_RADIUS:
				continue
			if pk.type == C.Pick.CARGO and s.cargo:
				continue   # the hold is full
			if mission and (s.side == 1 or (pk.type == C.Pick.CHEST and s.id != mission.player_id)):
				continue   # loot is for the good guys, and treasure is for you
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
		C.Pick.CHEST:
			s.gold += pk.amount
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
		if crates < (C.MAX_SEA_CRATES if mission == null else mission.max_crates()):
			_spawn_sea_crate()
	_mine_t -= dt
	if _mine_t <= 0.0:
		_mine_t = C.MINE_SPAWN_EVERY
		var wild := 0
		for m in mines.values():
			if m.owner == -1:
				wild += 1
		if wild < (C.MAX_SEA_MINES if mission == null else mission.max_mines()):
			_spawn_mine(map.random_open_water(_rng, 0.4), -1, true)


func _spawn_sea_crate() -> void:
	var roll := _rng.randf()
	var t: int
	if roll < 0.17: t = C.Pick.REPAIR
	elif roll < 0.29: t = C.Pick.TRIPLE
	elif roll < 0.40: t = C.Pick.FIRE
	elif roll < 0.51: t = C.Pick.CHAIN
	elif roll < 0.62: t = C.Pick.GRAPE
	elif roll < 0.73: t = C.Pick.SPEED
	elif roll < 0.82: t = C.Pick.SHIELD
	elif roll < 0.91: t = C.Pick.MINES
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
	if untouchable(s):
		return
	if not is_live() or (s.harbor >= 0 and not s.boss) or s.shield_t > 0.0:
		_emit(Ev.DEFLECT, [s.id])
		return
	if attacker and attacker.boss:
		amount *= C.DIFF_BOSS_DAMAGE[mission.difficulty] if mission else boss_share(C.BOSS_SMALL_DAMAGE)
	var dealt := minf(amount, s.hp)
	s.dmg_in += dealt
	if attacker and attacker != s:
		# Piracy pays: a good fight should earn as much as a trade run. (Bosses pay separately, below.)
		attacker.gold += int((attacker.dmg_out + dealt) * hit_gold()) - int(attacker.dmg_out * hit_gold())
		attacker.dmg_out += dealt
	s.hp -= amount
	if s.boss and attacker and attacker != s:
		attacker.damage_dealt += amount
		var before := int((attacker.damage_dealt - amount) * C.BOSS_GOLD_PER_DAMAGE)
		attacker.gold += int(attacker.damage_dealt * C.BOSS_GOLD_PER_DAMAGE) - before
	if by >= 0 and by != s.id:
		s.last_hit_by = by
		s.last_hit_time = time
	_emit(Ev.HIT, [s.id, int(round(amount)), by])
	if s.hp <= 0.0:
		var killer := by
		if (killer < 0 or killer == s.id) and time - s.last_hit_time < 6.0:
			killer = s.last_hit_by   # whoever softened you up gets the credit
		_sink(s, killer)


## In a small group you don't meet many ships, so every fight has to count. In a full class there's
## always one going on. (The campaign and the bosses are balanced for ordinary guns.)
func battle_guns() -> float:
	if mission or C.is_boss_mode(mode):
		return 1.0
	var crowd := float(ships.size() - C.BATTLE_FEW) / (C.MAX_SHIPS - C.BATTLE_FEW)
	return lerpf(C.BATTLE_GUNS, 1.0, clampf(crowd, 0.0, 1.0))


## Gold per point of damage, when it's pirate against pirate.
func hit_gold() -> float:
	return 0.0 if mission or C.is_boss_mode(mode) else C.HIT_GOLD


func bounty(s: SimShip) -> int:
	if mission or (C.is_boss_mode(mode) and round_state != C.Round.WARMUP):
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
	if s.boss:
		s.respawn_t = 9999.0   # a boss doesn't come back: the round is over
		s.breath_t = 0.0
		s.breach_t = 0.0
		var bn: String = C.BOSS_NAMES[boss_kind]
		if killer:
			killer.gold += C.BOSS_SLAYER_PAY
			killer.kills += 1
		_emit(Ev.FEED, ["%s defeated %s!  +%d" % [killer.name, bn, C.BOSS_SLAYER_PAY] if killer else "%s is beaten!" % bn, 4])
		_emit(Ev.SINK, [s.id, killer_id, C.BOSS_SLAYER_PAY if killer else 0])
		_clear_boats()
		if mission:
			return   # the mission decides what a dead boss means
		_end_round(0, ["The Kraken is slain!", "The Mary Celeste is laid to rest!", "The Scorchasaur is beaten!", "The Megalodon is landed!"][boss_kind] + " The fleet wins!")
		return
	if killer != null and killer.boss:
		killer.kills += 1
		_emit(Ev.FEED, [["The Kraken dragged %s under", "The Mary Celeste claimed %s", "The Scorchasaur sank %s", "The Megalodon devoured %s"][boss_kind] % s.name, s.team])
		killer = null
		killer_id = boss_id
	if C.is_boss_mode(mode) and is_live() and mission == null:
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
		if mission:
			pass   # no rampage banners: the first mate does the talking
		elif killer.streak == 3:
			_emit(Ev.BANNER, [-1, "%s is on a rampage!" % killer.name, killer.team])
		elif killer.streak == 5:
			_emit(Ev.BANNER, [-1, "%s is the TERROR OF THE SEAS!" % killer.name, killer.team])
	else:
		_emit(Ev.FEED, ["%s went to Davy Jones" % s.name, s.team])
	if s.streak >= 3 and killer != null and mission == null:
		_emit(Ev.BANNER, [-1, "%s ended %s's rampage!" % [killer.name, s.name], killer.team])
	s.streak = 0
	s.clean_runs = 0
	_drop_loot(s)
	_emit(Ev.SINK, [s.id, killer_id, pay])
	if C.is_boss_mode(mode) and is_live() and mission == null and team_score[0] <= 0:
		_end_round(1, "The fleet is lost! %s wins!" % C.BOSS_NAMES[boss_kind])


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
		_spawn_pickup([C.Pick.REPAIR, C.Pick.TRIPLE, C.Pick.FIRE, C.Pick.SPEED, C.Pick.SHIELD, C.Pick.MINES, C.Pick.CHAIN, C.Pick.GRAPE][_rng.randi() % 8],
			s.pos + Vector2.from_angle(_rng.randf() * TAU) * 20.0)


func _respawn(s: SimShip, first: bool, port := -1, slot := -1) -> void:
	if s.boss:
		return
	if mission:
		port = 0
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
	s.slow_t = 0.0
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
	if best != null and best.worth() >= 300 and is_live() and mode == C.Mode.PLUNDER and mission == null:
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
		if s.slow_t > 0.0: flags |= FLAG_SLOWED
		var rl := C.reload_time(s.up[C.Up.RELOAD])
		var ready_l: float = 1.0 - s.reload[0] / rl
		var ready_r: float = 1.0 - s.reload[1] / rl
		var mhp: float = s.max_hp()
		var mines_or_dive: int = s.mines
		if s.boss:
			flags |= FLAG_BOSS
			if s.special_t > 0.0: flags |= FLAG_SPECIAL
			var cds: Array = C.BOSS_COOLDOWNS[boss_kind]
			ready_l = 1.0 - s.cd_q / cds[0]
			ready_r = 1.0 - s.cd_e / cds[1]
			mines_or_dive = int(100.0 * (1.0 - s.cd_space / cds[2]))
			if s.breath_t > 0.0 or s.breach_t > 0.0:
				flags |= FLAG_BURNING   # the view reads this as "breathing fire" or "in the air"
			mhp = s.get_meta("max_hp", mhp)
		out[s.id] = [s.pos.x, s.pos.y, s.rot, s.hp, mhp, s.speed, flags,
			s.power, maxf(s.power_t, 0.0), s.docked, ready_l, ready_r,
			s.sink_t, mines_or_dive, s.gold, s.life, s.cargo_from, s.respawn_t]
	return {"t": time, "state": round_state, "round_t": round_t, "ships": out,
		"mode": mode, "weather": weather, "score_a": team_score[0], "score_b": team_score[1]}


## Slower-changing per-player numbers for the scoreboard.
func stats() -> Array:
	var out := []
	for s in ships.values():
		out.append([s.id, s.gold, s.spent, s.kills, s.deaths, s.deliveries, s.up[0], s.up[1], s.up[2], s.up[3], bounty(s), s.clean_runs, int(s.damage_dealt)])
	return out


func welcome_state() -> Dictionary:
	var roster := []
	for s in ships.values():
		roster.append([s.id, s.name, s.team, not s.human])
	var pk := []
	for id in pickups:
		pk.append([id, pickups[id].type, pickups[id].pos.x, pickups[id].pos.y, pickups[id].amount])
	var mn := []
	for id in mines:
		mn.append([id, mines[id].pos.x, mines[id].pos.y, mines[id].owner])
	return {"seed": map.map_seed, "roster": roster, "pickups": pk, "mines": mn,
		"state": round_state, "round_t": round_t, "time": time, "results": results, "minutes": round_minutes, "mode": mode, "weather": weather,
		"hit_gold": C.HIT_GOLD}


# =============================================================================================
# Bosses: the Kraken, the Mary Celeste and the Scorchasaur
# =============================================================================================
# A boss is a SimShip with boss = true, so it reuses the input, snapshot and network code.
# Its "guns" are abilities on the same three buttons for every boss:
#   port fire (Q) / starboard fire (E) / powder keg (SPACE).

func boss_radius() -> float:
	return C.BOSS_RADIUS[boss_kind]


## How much of its strength a boss brings against this many ships: `small` for one or two, rising to
## 1 for C.BOSS_FULL_FLEET or more. Campaign bosses have their own numbers.
func boss_share(small: float) -> float:
	if mission:
		return 1.0
	var fleet := ships.size() - 1     # everyone but the boss
	return lerpf(small, 1.0, clampf((fleet - 2.0) / (C.BOSS_FULL_FLEET - 2.0), 0.0, 1.0))


## Dived Kraken and phantom Mary Celeste can't be hurt or touched. A charging Scorchasaur can.
func untouchable(s: SimShip) -> bool:
	if not s.boss:
		return false
	if s.breach_t > 0.0:
		return true   # a breaching Megalodon is in the air
	return s.special_t > 0.0 and (boss_kind == C.Boss.KRAKEN or boss_kind == C.Boss.GHOST)


func _update_boss(s: SimShip, dt: float) -> void:
	var locked := controls_locked()
	s.cd_q = maxf(0.0, s.cd_q - dt)
	s.cd_e = maxf(0.0, s.cd_e - dt)
	s.cd_space = maxf(0.0, s.cd_space - dt)
	if boss_kind == C.Boss.SHARK and s.special_t > 0.0:
		s.cd_q = maxf(0.0, s.cd_q - dt * (C.SHARK_FRENZY_BITE_RATE - 1.0))   # frenzy: bite, bite, bite
	s.burn_t = 0.0   # bosses don't catch fire
	var mhp: float = s.get_meta("max_hp", s.hp)
	if time - s.last_hit_time > 4.0:
		s.hp = minf(mhp, s.hp + C.BOSS_REGEN * dt * (boss_share(C.BOSS_SMALL_REGEN) if mission == null else 0.25))
	var before := s.pos
	var sail := 0 if locked else s.in_sail
	var rudder := 0.0 if locked else s.in_rudder
	match boss_kind:
		C.Boss.KRAKEN:
			_move_kraken(s, sail, rudder, dt)
		C.Boss.GHOST:
			_move_ghost(s, sail, rudder, dt)
		C.Boss.MONSTER:
			_move_monster(s, sail, rudder, dt)
		C.Boss.SHARK:
			_move_shark(s, sail, rudder, dt)
	if s.slow_t > 0.0 and s.breach_t <= 0.0 and s.special_t <= 0.0:
		s.pos = before.lerp(s.pos, C.CHAIN_BOSS_SLOW)   # chain shot tangles even a monster a little
	# Harbours are sanctuaries: no boss can come in.
	for d in map.docks:
		var away := s.pos - d
		var keep := C.HARBOR_RADIUS + boss_radius()
		if away.length() < keep:
			s.pos = d + away.normalized() * keep
	s.pos.x = clampf(s.pos.x, 40.0, C.MAP_W - 40.0)
	s.pos.y = clampf(s.pos.y, 40.0, C.MAP_H - 40.0)
	# The SPACE ability running out.
	if s.special_t > 0.0:
		s.special_t -= dt
		if s.special_t <= 0.0:
			s.special_t = 0.0
			if boss_kind == C.Boss.KRAKEN:
				_emit(Ev.KRAKEN_DIVE, [s.id, false, s.pos.x, s.pos.y])
				_area_damage(s, s.pos, C.KRAKEN_SURFACE_RADIUS, C.KRAKEN_SURFACE_DAMAGE, 30.0)
			else:
				_emit(Ev.BOSS_SPECIAL, [s.id, false, s.pos.x, s.pos.y])
	if boss_kind == C.Boss.MONSTER:
		_monster_breath(s, dt)
	# Abilities use the same press counters as broadsides and kegs.
	var wants := [s.in_fire[0] != s.done_fire[0], s.in_fire[1] != s.done_fire[1], s.in_mine != s.done_mine]
	s.done_fire[0] = s.in_fire[0]
	s.done_fire[1] = s.in_fire[1]
	s.done_mine = s.in_mine
	if locked:
		return
	var cds: Array = C.BOSS_COOLDOWNS[boss_kind].duplicate()
	if s.bot:
		for i in 3:
			cds[i] *= C.SKILL_BOSS_COOLDOWN[s.bot.skill]
	# Nothing else while dived or phantom; a charging monster can still breathe and stomp.
	var busy := untouchable(s)
	if wants[0] and s.cd_q <= 0.0 and not busy:
		s.cd_q = cds[0]
		match boss_kind:
			C.Boss.KRAKEN: _kraken_slam(s)
			C.Boss.GHOST: _ghost_broadside(s)
			C.Boss.MONSTER: _monster_start_breath(s)
			C.Boss.SHARK: _shark_bite(s)
	if wants[1] and s.cd_e <= 0.0 and not busy:
		s.cd_e = cds[1]
		match boss_kind:
			C.Boss.KRAKEN:
				_emit(Ev.KRAKEN_WAVE, [s.id, s.pos.x, s.pos.y])
				_area_damage(s, s.pos, C.KRAKEN_WAVE_RADIUS, C.KRAKEN_WAVE_DAMAGE, 45.0)
			C.Boss.GHOST:
				_ghost_launch_boats(s)
			C.Boss.MONSTER:
				_emit(Ev.MONSTER_STOMP, [s.id, s.pos.x, s.pos.y])
				_area_damage(s, s.pos, C.MONSTER_STOMP_RADIUS, C.MONSTER_STOMP_DAMAGE, 60.0)
			C.Boss.SHARK:
				_shark_breach(s)
	if wants[2] and s.cd_space <= 0.0 and s.special_t <= 0.0:
		s.cd_space = cds[2]
		match boss_kind:
			C.Boss.KRAKEN:
				s.special_t = C.KRAKEN_DIVE_TIME
				_emit(Ev.KRAKEN_DIVE, [s.id, true, s.pos.x, s.pos.y])
			C.Boss.GHOST:
				s.special_t = C.GHOST_PHANTOM_TIME
				_emit(Ev.BOSS_SPECIAL, [s.id, true, s.pos.x, s.pos.y])
			C.Boss.MONSTER:
				s.special_t = C.MONSTER_CHARGE_TIME
				_emit(Ev.BOSS_SPECIAL, [s.id, true, s.pos.x, s.pos.y])
			C.Boss.SHARK:
				s.special_t = C.SHARK_FRENZY_TIME
				_emit(Ev.BOSS_SPECIAL, [s.id, true, s.pos.x, s.pos.y])


# --- Movement ----------------------------------------------------------------------------------

## The Kraken swims and turns on the spot, much faster underwater.
func _move_kraken(s: SimShip, sail: int, rudder: float, dt: float) -> void:
	var top: float = C.BOSS_SPEED[0] * (C.KRAKEN_DIVE_SPEED if s.special_t > 0.0 else 1.0)
	s.speed = move_toward(s.speed, top * sail / 3.0, 140.0 * dt)
	s.rot = wrapf(s.rot + rudder * C.BOSS_TURN[0] * dt, -PI, PI)
	s.pos += Vector2.from_angle(s.rot) * s.speed * dt
	var corr := map.push_out(s.pos, boss_radius() - 4.0)
	if corr != Vector2.ZERO:
		s.pos += corr
		s.speed *= 0.7


## The Mary Celeste sails like a real galleon: it needs way on to turn. As a phantom it drifts
## through anything, islands included.
func _move_ghost(s: SimShip, sail: int, rudder: float, dt: float) -> void:
	var phantom := s.special_t > 0.0
	var top: float = C.BOSS_SPEED[1] * (C.GHOST_PHANTOM_SPEED if phantom else 1.0)
	s.speed = move_toward(s.speed, top * sail / 3.0, 50.0 * dt)
	var steer := clampf(0.45 + 0.55 * s.speed / C.BOSS_SPEED[1], 0.45, 1.2)
	s.rot = wrapf(s.rot + rudder * C.BOSS_TURN[1] * steer * dt, -PI, PI)
	s.pos += Vector2.from_angle(s.rot) * s.speed * dt
	if phantom:
		return
	var fwd := Vector2.from_angle(s.rot) * 18.0
	var hit := false
	for p in [s.pos + fwd, s.pos - fwd]:
		var corr := map.push_out(p, 16.0)
		if corr != Vector2.ZERO:
			s.pos += corr
			hit = true
	if not phantom:
		# If it surfaced from a phantom run on top of an island, nudge it off.
		var c2 := map.push_out(s.pos, 12.0)
		s.pos += c2
	if hit:
		s.speed *= 0.6


## The Scorchasaur wades: it turns on the spot and walks straight over islands (slowly).
func _move_monster(s: SimShip, sail: int, rudder: float, dt: float) -> void:
	var charging := s.special_t > 0.0
	var turn: float = C.BOSS_TURN[2] * (0.45 if s.breath_t > 0.0 else 1.0)   # sweep the flames slowly
	if charging:
		s.speed = C.MONSTER_CHARGE_SPEED
		turn *= 0.25
	else:
		var top: float = C.BOSS_SPEED[2] * (C.MONSTER_LAND_SPEED if map.is_land(s.pos) else 1.0)
		s.speed = move_toward(s.speed, top * sail / 3.0, 160.0 * dt)
	s.rot = wrapf(s.rot + rudder * turn * dt, -PI, PI)
	s.pos += Vector2.from_angle(s.rot) * s.speed * dt


# --- The Kraken --------------------------------------------------------------------------------

func _kraken_slam(s: SimShip) -> void:
	var at := s.pos + Vector2.from_angle(s.rot) * C.KRAKEN_SLAM_REACH
	var hit_t := time + C.KRAKEN_SLAM_WINDUP
	_slams.append({"pos": at, "t": hit_t, "owner": s.id})
	_emit(Ev.KRAKEN_SLAM, [s.id, at.x, at.y, hit_t])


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


# --- The Mary Celeste --------------------------------------------------------------------------

## Both sides at once, with ghostly green cannonballs that hit a little harder.
func _ghost_broadside(s: SimShip) -> void:
	var along := Vector2.from_angle(s.rot)
	var shot := []
	for side in 2:
		var out := C.side_dir(s.rot, side)
		for i in C.GHOST_GUNS:
			var k := float(i) / (C.GHOST_GUNS - 1.0) - 0.5
			var origin := s.pos + along * k * 56.0 + out * 12.0
			var vel := out.rotated(_rng.randf_range(-C.BALL_SPREAD, C.BALL_SPREAD)) * C.BALL_SPEED * _rng.randf_range(0.95, 1.05) + along * s.speed * 0.6
			var flight := C.BALL_FLIGHT * _rng.randf_range(0.92, 1.0)
			var b := {"id": _next_ball, "o": origin, "v": vel, "t0": time, "flight": flight,
				"owner": s.id, "kind": C.Shot.GHOST, "delay": i * 0.04, "dmg": C.GHOST_BALL_DAMAGE}
			_next_ball += 1
			balls.append(b)
			shot.append([b.id, origin.x, origin.y, vel.x, vel.y, flight, C.Shot.GHOST, b.delay])
	_emit(Ev.SHOT, [s.id, 0, shot])


## Rowing boats full of skeletons, each chasing one of the nearest ships.
func _ghost_launch_boats(s: SimShip) -> void:
	var prey := []
	for o in ships.values():
		if o.alive and are_enemies(s, o) and o.harbor < 0:
			prey.append(o)
	prey.sort_custom(func(a, b): return a.pos.distance_squared_to(s.pos) < b.pos.distance_squared_to(s.pos))
	for i in mini(C.GHOST_BOATS, prey.size()):
		var t: SimShip = prey[i]
		var start := s.pos + (t.pos - s.pos).normalized() * 30.0
		var id := _next_boat
		_next_boat += 1
		boats[id] = {"pos": start, "target": t.id, "t": C.GHOST_BOAT_LIFE, "owner": s.id}
		_emit(Ev.GHOST_BOAT, [id, start.x, start.y, t.id])


func _update_boats(dt: float) -> void:
	for id in boats.keys():
		var b: Dictionary = boats[id]
		b.t -= dt
		var t: SimShip = ships.get(b.target)
		var owner: SimShip = ships.get(b.owner)
		if t == null or not t.alive or t.harbor >= 0 or owner == null or b.t <= 0.0 or not is_live():
			boats.erase(id)
			_emit(Ev.GHOST_BOAT_END, [id, b.pos.x, b.pos.y, -1])
			continue
		var to: Vector2 = t.pos - b.pos
		b.pos += to.normalized() * minf(C.GHOST_BOAT_SPEED * dt, to.length())
		if to.length() < 16.0:
			boats.erase(id)
			_emit(Ev.GHOST_BOAT_END, [id, b.pos.x, b.pos.y, t.id])
			t.speed *= 0.4   # skeletons swarming over the rail slow you right down
			damage(t, C.GHOST_BOAT_DAMAGE, owner.id, false)


func _clear_boats() -> void:
	for id in boats:
		_emit(Ev.GHOST_BOAT_END, [id, boats[id].pos.x, boats[id].pos.y, -1])
	boats.clear()


# --- The Scorchasaur ---------------------------------------------------------------------------

func _monster_start_breath(s: SimShip) -> void:
	s.breath_t = C.MONSTER_BREATH_TIME
	s.breath_tick = 0.0
	_emit(Ev.MONSTER_BREATH, [s.id, C.MONSTER_BREATH_TIME])


## The flame cone: every 0.15 s it hurts and ignites everything in front of the jaws, and
## sets off any powder kegs it touches.
func _monster_breath(s: SimShip, dt: float) -> void:
	if s.breath_t <= 0.0:
		return
	s.breath_t -= dt
	s.breath_tick -= dt
	if s.breath_tick > 0.0:
		return
	s.breath_tick = 0.15
	var mouth := s.pos + Vector2.from_angle(s.rot) * 26.0
	for o in ships.values():
		if o.alive and are_enemies(s, o) and _in_cone(mouth, s.rot, o.pos):
			damage(o, C.MONSTER_BREATH_DAMAGE, s.id, false)
			if o.alive and is_live() and o.harbor < 0 and o.shield_t <= 0.0:
				o.burn_t = C.FIRE_BURN_TIME
				o.burn_by = s.id
	for id in mines.keys():
		if mines.has(id) and _in_cone(mouth, s.rot, mines[id].pos):
			_explode_mine(id, s.id)


func _in_cone(from: Vector2, rot: float, p: Vector2) -> bool:
	var d := p - from
	return d.length() < C.MONSTER_BREATH_RANGE and absf(angle_difference(rot, d.angle())) < C.MONSTER_BREATH_ANGLE


# --- The Megalodon -----------------------------------------------------------------------------

## A shark swims fast and turns on the spot, but can't leave the water: islands push it off.
## In a breach it flies along a fixed arc, over anything, and crashes down at the end.
func _move_shark(s: SimShip, sail: int, rudder: float, dt: float) -> void:
	if s.breach_t > 0.0:
		s.breach_t -= dt
		var k := clampf(1.0 - s.breach_t / C.SHARK_BREACH_TIME, 0.0, 1.0)
		s.pos = s.breach_from.lerp(s.breach_to, k)
		if s.breach_t <= 0.0:
			s.breach_t = 0.0
			s.pos = s.breach_to
			s.pos += map.push_out(s.pos, boss_radius())
			_area_damage(s, s.pos, C.SHARK_BREACH_RADIUS, C.SHARK_BREACH_DAMAGE, 50.0)
			for id in mines.keys():
				if mines.has(id) and mines[id].pos.distance_to(s.pos) < C.SHARK_BREACH_RADIUS:
					_explode_mine(id, s.id)
		return
	var frenzy := s.special_t > 0.0
	var mult := C.SHARK_FRENZY_SPEED if frenzy else 1.0
	s.speed = move_toward(s.speed, C.BOSS_SPEED[3] * mult * sail / 3.0, 180.0 * dt)
	s.rot = wrapf(s.rot + rudder * C.BOSS_TURN[3] * mult * dt, -PI, PI)
	s.pos += Vector2.from_angle(s.rot) * s.speed * dt
	var corr := map.push_out(s.pos, boss_radius() - 4.0)
	if corr != Vector2.ZERO:
		s.pos += corr
		s.speed *= 0.7


## Chomp: everything in the jaws gets bitten. Wounded ships (under 40%) bleed, and the shark
## bites them harder. In a frenzy, bites heal it.
func _shark_bite(s: SimShip) -> void:
	var fwd := Vector2.from_angle(s.rot)
	var mouth := s.pos + fwd * 14.0
	var hits := 0
	var healed := 0.0
	for o in ships.values():
		if not o.alive or not are_enemies(s, o):
			continue
		var d: Vector2 = o.pos - mouth
		if d.length() > C.SHARK_BITE_RANGE or absf(angle_difference(s.rot, d.angle())) > C.SHARK_BITE_ANGLE:
			continue
		var amount := C.SHARK_BITE_DAMAGE
		if o.hp < o.max_hp() * 0.4:
			amount *= C.SHARK_BLOOD_BONUS
		var before: float = o.hp
		damage(o, amount, s.id, false)
		if o.hp < before:
			hits += 1
			healed += (before - maxf(o.hp, 0.0)) * C.SHARK_FRENZY_HEAL
			if o.harbor < 0:
				o.speed *= 0.3   # shaken like a toy
	if s.special_t > 0.0 and healed > 0.0:
		s.hp = minf(s.get_meta("max_hp", s.hp), s.hp + healed)
	for id in mines.keys():
		if mines.has(id) and mines[id].pos.distance_to(mouth) < C.SHARK_BITE_RANGE * 0.6:
			_explode_mine(id, s.id)
	_emit(Ev.SHARK_BITE, [s.id, mouth.x, mouth.y, hits])


## Breach: a leap ahead that lands on the water (it picks a spot clear of islands if it can).
func _shark_breach(s: SimShip) -> void:
	var fwd := Vector2.from_angle(s.rot)
	var to := s.pos + fwd * C.SHARK_BREACH_DIST
	for k in [1.0, 1.25, 0.75, 1.5, 0.5]:
		var p: Vector2 = s.pos + fwd * C.SHARK_BREACH_DIST * k
		p.x = clampf(p.x, 60.0, C.MAP_W - 60.0)
		p.y = clampf(p.y, 60.0, C.MAP_H - 60.0)
		if not map.is_land(p) and map.harbor_of(p) < 0:
			to = p
			break
	to.x = clampf(to.x, 60.0, C.MAP_W - 60.0)
	to.y = clampf(to.y, 60.0, C.MAP_H - 60.0)
	s.breach_from = s.pos
	s.breach_to = to
	s.breach_t = C.SHARK_BREACH_TIME
	s.speed = 0.0
	_emit(Ev.SHARK_BREACH, [s.id, s.pos.x, s.pos.y, to.x, to.y, time + C.SHARK_BREACH_TIME])


# --- Shared ------------------------------------------------------------------------------------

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


## A ship touching a boss gets shoved aside (the boss doesn't budge) and takes a knock.
## A charging Scorchasaur hits much harder and flings ships out of its way.
func _boss_bump(k: SimShip, s: SimShip) -> void:
	if untouchable(k):
		return   # underneath you, or straight through you
	var d := s.pos - k.pos
	var min_d := boss_radius() + 10.0
	if d.length_squared() >= min_d * min_d:
		return
	var l := maxf(d.length(), 0.01)
	var charging := boss_kind == C.Boss.MONSTER and k.special_t > 0.0
	s.pos = k.pos + d / l * (min_d + (30.0 if charging else 0.0))
	s.pos += map.push_out(s.pos, 10.0)
	s.speed *= 0.5
	if s.ram_cd <= 0.0:
		s.ram_cd = 0.8
		damage(s, C.MONSTER_CHARGE_DAMAGE if charging else C.BOSS_TOUCH_DAMAGE, k.id, false)
