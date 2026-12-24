class_name Mission
extends RefCounted
## A campaign mission: reads a mission file (JSON), then directs one round of the Sim with it.
##
## The Sim stays in charge of sailing, shooting and sinking. The Mission only sends in ships,
## watches the Sim's events, and decides when you've won or lost. Every objective has a clock and
## a way to lose, so no mission can get stuck half-finished.
##
## MISSION_GUIDE.txt explains the file format. Students can write their own.

const OBJECTIVES := ["sink", "collect", "defend", "escort", "boss", "survive"]
const BOSSES := ["kraken", "mary_celeste", "scorchasaur", "megalodon"]
const WEATHERS := ["clear", "fog", "storm"]
const REGIONS := ["west", "middle", "east", "north", "south", "anywhere"]
const ENEMY_ORDERS := ["hunt", "raid", "pirate"]
const ALLY_ORDERS := ["guard", "hunt", "merchant"]
const SHOTS := {"chain": C.Pick.CHAIN, "grape": C.Pick.GRAPE, "fire": C.Pick.FIRE}
const KEYS := ["title", "story", "map_seed", "weather", "time_limit", "par_time", "lives", "reward", "boss", "boss_health",
	"allies", "objective", "waves", "messages", "powder_kegs", "crates", "ship", "cutscene", "ending"]
# What the pop-up book can draw (see popup_book.gd).
const SKIES := ["day", "sunset", "night", "storm", "fog", "fire"]
const ARTS := ["ship", "enemy_ship", "ghost_ship", "merchant", "rowboat", "captain", "port", "island", "burning_island",
	"kraken", "dinosaur", "shark", "fin", "chest", "map", "sun", "moon", "cloud", "storm_cloud", "fog_bank", "skeleton", "crown", "teacup", "waves"]
const MOVES := ["still", "bob", "sway", "shake", "slide", "rise"]
const CHESTS_AT_ONCE := 5

var spec := {}
var difficulty := C.Skill.NORMAL
var time_limit := 300.0
var player_id := -1
var lives := 3
var ship_up: Array = [0, 0, 0, 0]      # the player's upgrades and special shot for this mission
var ship_ammo := -1

# Progress
var sunk := 0
var collected := 0
var saved := 0
var merchants_lost := 0
var port_hp := C.PORT_HP
var ships_lost := 0
var elapsed := 0.0
var boss_dead := false
var outcome := ""          # "", "won" or "lost"

var _sim: Sim
var _waves_sent := 0
var _queue: Array = []     # ships waiting for room on the sea: [type, orders, region]
var _said := {}
var _radio: Array = []     # lines for the first mate to say
var _merchants := {}       # ids still sailing
var _shelled := false
var _clear_t := 0.0
var _rng := RandomNumberGenerator.new()


# =============================================================================================
# Loading and checking mission files
# =============================================================================================

## Reads a mission file. Returns {"spec": ..., "errors": [...]}: any errors mean it can't be played.
static func load_file(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"spec": {}, "errors": ["Can't open the file."]}
	return parse(f.get_as_text())


static func parse(text: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(text) != OK:
		return {"spec": {}, "errors": ["Line %d isn't valid JSON: %s. Look for a missing comma, quote or bracket." % [json.get_error_line() + 1, json.get_error_message()]]}
	if not json.data is Dictionary:
		return {"spec": {}, "errors": ["The file should start with { and end with }."]}
	return {"spec": json.data, "errors": check(json.data)}


## Plain-English problems with a mission, including ones that would make it impossible to win.
static func check(m: Dictionary) -> Array[String]:
	var e: Array[String] = []
	for k in m:
		if not k in KEYS:
			e.append("\"%s\" isn't a setting I know. The settings are: %s." % [k, ", ".join(KEYS)])
	if not m.get("title") is String or str(m.get("title", "")).strip_edges() == "":
		e.append("Give the mission a \"title\".")
	if m.has("story") and not m.story is String:
		e.append("\"story\" should be text in quotes.")
	for k in ["map_seed", "reward", "boss_health", "powder_kegs", "crates"]:
		_number(e, m, k, 0, 1000000000 if k == "map_seed" else (20 if k in ["powder_kegs", "crates"] else 20000))
	_number(e, m, "time_limit", 30, 1800)
	_number(e, m, "par_time", 1, 1800)
	_number(e, m, "lives", 1, 9)
	_choice(e, m, "weather", WEATHERS)
	_choice(e, m, "boss", BOSSES)
	var limit := _num(m, "time_limit", 300)

	var merchants := 0
	var allies := 0
	if m.has("allies"):
		if not m.allies is Array:
			e.append("\"allies\" should be a list: [ ... ].")
		else:
			for a in m.allies:
				if _check_ship(e, a, "allies", ALLY_ORDERS):
					allies += int(a.get("count", 1))
					if a.ship == "merchant":
						merchants += int(a.get("count", 1))
	if allies > 8:
		e.append("That's %d allies. The most is 8." % allies)

	var foes := 0
	var waves := 0
	if m.has("waves"):
		if not m.waves is Array:
			e.append("\"waves\" should be a list: [ ... ].")
		else:
			for w in m.waves:
				waves += 1
				if not w is Dictionary or not w.get("ships") is Array:
					e.append("Wave %d needs a \"ships\" list." % waves)
					continue
				for k in w:
					if not k in ["at", "from", "ships", "message"]:
						e.append("Wave %d: \"%s\" isn't a setting I know (use at, from, ships, message)." % [waves, k])
				_number(e, w, "at", 0, 1800)
				_choice(e, w, "from", REGIONS)
				if _num(w, "at", 0) >= limit:
					e.append("Wave %d arrives after the time limit runs out." % waves)
				for s in w.ships:
					if _check_ship(e, s, "wave %d" % waves, ENEMY_ORDERS):
						foes += int(s.get("count", 1))
	if foes > 60:
		e.append("That's %d enemy ships. The most is 60." % foes)

	if m.has("messages"):
		var ok: bool = m.messages is Array
		if ok:
			for x in m.messages:
				ok = ok and x is Dictionary and x.get("text") is String and _is_num(x.get("at", 0))
		if not ok:
			e.append("\"messages\" should be a list like [ {\"at\": 5, \"text\": \"Hello!\"} ].")

	for k in ["cutscene", "ending"]:
		if m.has(k):
			_check_pages(e, m[k], k)

	if m.has("ship"):
		if not m.ship is Dictionary:
			e.append("\"ship\" should look like {\"hull\": 1, \"cannons\": 2}.")
		else:
			for k in m.ship:
				if k == "shot":
					_choice(e, m.ship, "shot", SHOTS.keys())
				elif k in ["hull", "cannons", "reload", "sails"]:
					_number(e, m.ship, k, 0, C.UPGRADE_MAX)
				else:
					e.append("\"ship\" can only have hull, cannons, reload, sails and shot, not \"%s\"." % k)

	# Is it possible to win?
	if not m.get("objective") is Dictionary:
		e.append("The mission needs an \"objective\", like {\"type\": \"sink\", \"count\": 3}.")
		return e
	var o: Dictionary = m.objective
	if not o.get("type") in OBJECTIVES:
		e.append("The objective \"type\" should be one of: %s." % ", ".join(OBJECTIVES))
		return e
	_number(e, o, "count", 1, 60)
	var n := int(_num(o, "count", 1))
	match o.type:
		"sink":
			if n > foes:
				e.append("Impossible: the goal is to sink %d ships but only %d ever arrive." % [n, foes])
		"collect":
			if n > 30:
				e.append("That's a lot of treasure! Use a count of 30 or less.")
		"defend":
			if waves == 0:
				e.append("A \"defend\" mission needs at least one wave to defend against.")
		"escort":
			if n > merchants:
				e.append("Impossible: the goal is to save %d merchants but there are only %d (add allies with \"ship\": \"merchant\")." % [n, merchants])
		"boss":
			if not m.has("boss"):
				e.append("A \"boss\" objective needs a \"boss\": %s." % ", ".join(BOSSES))
	return e


static func _check_pages(e: Array[String], scene: Variant, where: String) -> void:
	if not scene is Array:
		e.append("\"%s\" should be a list of pages: [ ... ]." % where)
		return
	for i in scene.size():
		var p: Variant = scene[i]
		var name := "%s page %d" % [where, i + 1]
		if not p is Dictionary or not p.get("text") is String:
			e.append("%s needs some \"text\"." % name)
			continue
		for k in p:
			if not k in ["text", "sky", "props"]:
				e.append("%s: \"%s\" isn't a setting I know (use text, sky, props)." % [name, k])
		if p.has("sky") and not p.sky in SKIES:
			e.append("%s: \"sky\" should be one of: %s." % [name, ", ".join(SKIES)])
		if not p.get("props", []) is Array:
			e.append("%s: \"props\" should be a list." % name)
			continue
		for pr in p.get("props", []):
			if not pr is Dictionary or not pr.get("art") in ARTS:
				e.append("%s: \"art\" should be one of: %s." % [name, ", ".join(ARTS)])
				continue
			if pr.has("move") and not pr.move in MOVES:
				e.append("%s: \"move\" should be one of: %s." % [name, ", ".join(MOVES)])
			for k in ["x", "row", "size"]:
				if pr.has(k) and not (pr[k] is float or pr[k] is int):
					e.append("%s: \"%s\" should be a number." % [name, k])


static func _is_num(v: Variant) -> bool:
	return v is float or v is int


static func _num(d: Dictionary, k: String, def: float) -> float:
	var v: Variant = d.get(k, def)
	return float(v) if _is_num(v) else def


static func _number(e: Array[String], d: Dictionary, k: String, lo: float, hi: float) -> void:
	if not d.has(k):
		return
	if not _is_num(d[k]):
		e.append("\"%s\" should be a number (no quotes)." % k)
	elif d[k] < lo or d[k] > hi:
		e.append("\"%s\" should be between %d and %d." % [k, lo, hi])


static func _choice(e: Array[String], d: Dictionary, k: String, options: Array) -> void:
	if d.has(k) and not d[k] in options:
		e.append("\"%s\" should be one of: %s." % [k, ", ".join(options)])


static func _check_ship(e: Array[String], s: Variant, where: String, orders: Array) -> bool:
	if not s is Dictionary or not s.get("ship") in C.SHIP_TYPES:
		e.append("In %s, \"ship\" should be one of: %s." % [where, ", ".join(C.SHIP_TYPES.keys())])
		return false
	for k in s:
		if not k in ["ship", "count", "orders", "name"]:
			e.append("In %s, \"%s\" isn't a setting I know (use ship, count, orders, name)." % [where, k])
	var before := e.size()
	_number(e, s, "count", 1, 12)
	_choice(e, s, "orders", orders)
	if s.has("name") and not s.name is String:
		e.append("In %s, \"name\" should be text in quotes." % where)
	return e.size() == before


static func mode_for(m: Dictionary) -> int:
	return C.Mode.KRAKEN + BOSSES.find(m.boss) if m.has("boss") else C.Mode.TEAMS


static func weather_for(m: Dictionary) -> int:
	return maxi(0, WEATHERS.find(m.get("weather", "clear")))


func _init(mission_spec: Dictionary, diff: int) -> void:
	spec = mission_spec
	difficulty = diff
	time_limit = _num(spec, "time_limit", 300)
	lives = maxi(1, int(_num(spec, "lives", 3)) + C.DIFF_LIVES[diff])


# =============================================================================================
# Directing the round
# =============================================================================================

func goal_type() -> String:
	return spec.objective.type


func goal_count() -> int:
	return int(_num(spec.objective, "count", 1))


func max_crates() -> int:
	return int(_num(spec, "crates", 6))


func max_mines() -> int:
	return int(_num(spec, "powder_kegs", 6))


## Called by the Sim as the countdown starts.
func begin(sim: Sim) -> void:
	_sim = sim
	_rng.seed = sim.map.map_seed ^ Time.get_ticks_usec()
	var me: SimShip = sim.ships.get(player_id)
	me.side = 0
	for i in 4:
		me.up[i] = ship_up[i]
	me.ammo = ship_ammo
	sim._respawn(me, false, 0, 3)
	var boss: SimShip = sim.ships.get(sim.boss_id)
	if boss:
		boss.hp = _num(spec, "boss_health", 700) * C.DIFF_HP[difficulty]
		boss.set_meta("max_hp", boss.hp)
		boss.bot.skill = difficulty
		boss.pos = _spawn_pos("middle")
	var slot := 0
	for a in spec.get("allies", []):
		for i in int(_num(a, "count", 1)):
			var sp := sim.map.spawn_point(0, 7 + slot)
			slot += 1
			var type: String = a.ship
			var nm: String = a.get("name", C.BOT_NAMES[(slot * 7 + int(_num(spec, "map_seed", 0))) % C.BOT_NAMES.size()] if type != "merchant" else "Merchant %d" % slot)
			var s := sim.add_mission_ship(type, nm, 2 if type == "merchant" else 3 + slot % 5, 0, sp.pos, sp.rot, 1.0, C.Skill.NORMAL)
			s.bot.orders = "merchant" if type == "merchant" else a.get("orders", "guard")
			s.shield_t = C.SPAWN_SHIELD
			if type == "merchant":
				s.cargo = true
				s.cargo_from = 0
				_merchants[s.id] = true
	for i in max_crates():
		sim._spawn_sea_crate()
	for i in max_mines():
		sim._spawn_mine(sim.map.random_open_water(sim._rng, 0.4), -1, true)
	if goal_type() == "collect":
		_top_up_chests()


## Every event the Sim emits passes through here. Only take notes: acting on them waits for
## tick(), when the Sim isn't halfway through something.
func on_event(type: int, args: Array) -> void:
	if _sim == null or outcome != "":
		return
	match type:
		Sim.Ev.SINK:
			var s: SimShip = _sim.ships.get(args[0])
			if s == null:
				return
			if s.boss:
				boss_dead = true
			elif s.id == player_id:
				lives -= 1
				ships_lost += 1
				if lives == 1:
					say("That's our last ship, Captain. Make it count!")
			elif s.side == 1:
				sunk += 1
			elif _merchants.has(s.id):
				_merchants.erase(s.id)
				merchants_lost += 1
				say("We've lost a merchant!")
		Sim.Ev.POWER:
			if args[0] == player_id and args[1] == C.Pick.CHEST:
				collected += 1
		Sim.Ev.SHOT:
			_maybe_shell_port(args)


func _maybe_shell_port(args: Array) -> void:
	if goal_type() != "defend":
		return
	var s: SimShip = _sim.ships.get(args[0])
	if s == null or s.side != 1:
		return
	var to_port: Vector2 = _sim.map.docks[0] - s.pos
	if to_port.length() > 340.0 or absf(angle_difference(C.side_dir(s.rot, args[1]).angle(), to_port.angle())) > 0.6:
		return
	port_hp = maxf(0.0, port_hp - C.PORT_SHOT_DAMAGE * args[2].size())
	if not _shelled:
		_shelled = true
		say("They're shelling the port! Drive them off!")


func may_respawn(s: SimShip) -> bool:
	return s.id == player_id and lives > 0


func tick(dt: float) -> void:
	if outcome != "":
		return
	elapsed += dt
	_say_scheduled()
	_send_waves(dt)
	if goal_type() == "collect":
		_top_up_chests()
	for id in _merchants.keys():
		var m: SimShip = _sim.ships.get(id)
		if m and m.alive and m.pos.distance_to(_sim.map.docks[1]) < C.DOCK_RADIUS * 1.4:
			_merchants.erase(id)
			saved += 1
			say("%s made it to %s!" % [m.name, WorldMap.PORT_NAMES[1]])
			_sim.ships.erase(id)
			_sim._emit(Sim.Ev.DELIVER, [id, 0, 1])
			_sim._emit(Sim.Ev.SHIP_DEL, [id])
	_judge()


func _judge() -> void:
	var n := goal_count()
	var won := boss_dead     # sinking the boss always wins, whatever the goal was
	var why := ""
	match goal_type():
		"sink": won = won or sunk >= n
		"collect": won = won or collected >= n
		"escort":
			won = won or saved >= n
			if saved + _merchants.size() < n:
				why = "Too many merchants were lost."
		"defend":
			won = won or (_all_waves_in() and foes_afloat() == 0)
			if port_hp <= 0.0:
				why = "The port has fallen."
	if lives <= 0:
		why = "You've run out of ships."
	elif why == "" and _sim.round_t <= 0.0:
		if goal_type() == "survive":
			won = true
		else:
			why = "Out of time."
	if won and lives > 0:
		_finish(true, "")
	elif why != "":
		_finish(false, why)


func _finish(won: bool, why: String) -> void:
	outcome = "won" if won else "lost"
	var me: SimShip = _sim.ships.get(player_id)
	var fast := elapsed <= par_time()
	_sim.finish_mission({
		"mission": true, "won": won, "why": why, "time": elapsed, "par": par_time(),
		"stars": [won, won and ships_lost == 0, won and fast],
		"plunder": me.gold if me else 0, "winner": "", "winner_side": 0 if won else 1,
		"podium": [], "awards": [], "scores": [],
	})


func par_time() -> float:
	return _num(spec, "par_time", time_limit * 0.6)


## Fits out the player's ship: from the mission file if it says, or else the ship they've built.
func fit_out(up: Array, ammo: int) -> void:
	ship_up = up.duplicate()
	ship_ammo = ammo
	if spec.has("ship"):
		var i := 0
		for k in ["hull", "cannons", "reload", "sails"]:
			ship_up[i] = int(_num(spec.ship, k, 0))
			i += 1
		ship_ammo = SHOTS.get(spec.ship.get("shot", ""), -1)


# --- Sending in ships --------------------------------------------------------------------------

func _all_waves_in() -> bool:
	return _waves_sent >= spec.get("waves", []).size() and _queue.is_empty()


func foes_afloat() -> int:
	var n := 0
	for s in _sim.ships.values():
		if s.side == 1 and s.alive and not s.boss:
			n += 1
	return n


## A wave arrives at its time, or a few seconds after the sea is clear, so there's never a long
## wait with nothing to shoot at. (In a "survive" mission they stick to the clock.)
func _send_waves(dt: float) -> void:
	var waves: Array = spec.get("waves", [])
	_clear_t = _clear_t + dt if foes_afloat() == 0 and _queue.is_empty() else 0.0
	if _waves_sent < waves.size():
		var w: Dictionary = waves[_waves_sent]
		if elapsed >= _num(w, "at", 0) or (_clear_t > 4.0 and _waves_sent > 0 and goal_type() != "survive"):
			_waves_sent += 1
			_clear_t = 0.0
			var region: String = w.get("from", "east")
			for g in w.ships:
				for i in int(_num(g, "count", 1)):
					_queue.append([g.ship, g.get("orders", _default_orders()), region, g.get("name", C.SHIP_TYPES[g.ship].name)])
			say(w.get("message", "Sails to the %s, Captain!" % region if region in ["north", "south", "east", "west"] else "Enemy sails, Captain!"))
	while not _queue.is_empty():
		var q: Array = _queue[0]
		var p := _spawn_pos(q[2])
		var aim := (_sim.map.docks[0] - p).angle()
		var s := _sim.add_mission_ship(q[0], q[3], 9, 1, p, aim, C.DIFF_HP[difficulty], difficulty)
		if s == null:
			return   # the sea is full: the rest follow as soon as there's room
		s.bot.orders = q[1]
		_queue.pop_front()


func _default_orders() -> String:
	return {"defend": "raid", "escort": "pirate"}.get(goal_type(), "hunt")


## Somewhere in a region of the map with open water, out of sight of the player.
func _spawn_pos(region: String) -> Vector2:
	var r := Rect2(0.3, 0.1, 0.6, 0.8)
	match region:
		"west": r = Rect2(0.2, 0.1, 0.12, 0.8)
		"middle": r = Rect2(0.42, 0.2, 0.16, 0.6)
		"east": r = Rect2(0.72, 0.15, 0.14, 0.7)
		"north": r = Rect2(0.25, 0.04, 0.35, 0.12)
		"south": r = Rect2(0.25, 0.84, 0.35, 0.12)
	var me: SimShip = _sim.ships.get(player_id)
	var best := Vector2(C.MAP_W * 0.5, 80.0)
	for i in 80:
		var p := Vector2(_rng.randf_range(r.position.x, r.end.x) * C.MAP_W, _rng.randf_range(r.position.y, r.end.y) * C.MAP_H)
		if _sim.map.push_out(p, 40.0) != Vector2.ZERO or _sim.map.harbor_of(p) >= 0:
			continue
		best = p
		if me == null or p.distance_to(me.pos) > 520.0:
			break
	return best


func _top_up_chests() -> void:
	var out := 0
	for pk in _sim.pickups.values():
		if pk.type == C.Pick.CHEST:
			out += 1
	while out < mini(CHESTS_AT_ONCE, goal_count() - collected):
		_sim._spawn_pickup(C.Pick.CHEST, _sim.map.random_open_water(_rng, 0.5), 15)
		out += 1


# --- What the player is told -------------------------------------------------------------------

func say(text: String) -> void:
	_radio.append(text)


func take_radio() -> Array:
	var r := _radio
	_radio = []
	return r


func _say_scheduled() -> void:
	var list: Array = spec.get("messages", [])
	for i in list.size():
		if not _said.has(i) and elapsed >= _num(list[i], "at", 0):
			_said[i] = true
			say(list[i].text)


static func goal_text(m: Dictionary) -> String:
	var n := int(_num(m.objective, "count", 1))
	var minutes := "%d:%02d" % [int(_num(m, "time_limit", 300)) / 60, int(_num(m, "time_limit", 300)) % 60]
	var boss: String = C.BOSS_NAMES[BOSSES.find(m.boss)].replace("The ", "the ") if m.has("boss") else ""
	match m.objective.type:
		"sink": return "Sink %d enemy ship%s%s" % [n, "" if n == 1 else "s", ", or %s itself" % boss if boss != "" else ""]
		"collect": return "Collect %d treasure chests" % n
		"defend": return "Defend %s against %d waves" % [WorldMap.PORT_NAMES[0], m.get("waves", []).size()]
		"escort": return "Get %d merchant%s safely to %s" % [n, "" if n == 1 else "s", WorldMap.PORT_NAMES[1]]
		"boss": return "Defeat %s" % boss
	return "Stay afloat for %s" % minutes


func progress() -> String:
	match goal_type():
		"sink": return "Sunk %d / %d" % [mini(sunk, goal_count()), goal_count()]
		"collect": return "Chests %d / %d" % [collected, goal_count()]
		"defend": return "Wave %d / %d    Enemies left: %d" % [_waves_sent, spec.waves.size(), foes_afloat() + _queue.size()]
		"escort": return "Safe in port: %d / %d    Still sailing: %d" % [saved, goal_count(), _merchants.size()]
	return ""


## Where the arrow at the edge of the screen should point: {} for nowhere.
func pointer(from: Vector2) -> Dictionary:
	var best := {}
	var best_d := INF
	match goal_type():
		"collect":
			for pk in _sim.pickups.values():
				var d: float = pk.pos.distance_to(from)
				if pk.type == C.Pick.CHEST and d < best_d:
					best_d = d
					best = {"pos": pk.pos, "label": "Treasure", "color": Color("ffd23f")}
			return best
		"escort":
			for id in _merchants:
				var m: SimShip = _sim.ships.get(id)
				if m and m.alive and m.pos.distance_to(from) < best_d:
					best_d = m.pos.distance_to(from)
					best = {"pos": m.pos, "label": "Merchants", "color": Color("7dffa0")}
			return best
	for s in _sim.ships.values():
		if s.side == 1 and s.alive and not _sim.untouchable(s) and (not s.boss or goal_type() == "boss") and s.pos.distance_to(from) < best_d:
			best_d = s.pos.distance_to(from)
			best = {"pos": s.pos, "label": "BOSS" if s.boss else "Enemy", "color": Color("ff6a5a")}
	return best
