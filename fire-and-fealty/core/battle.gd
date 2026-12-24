class_name Battle
extends RefCounted
## The whole rules engine and the whole state of one battle. It knows nothing about
## nodes, meshes, sound or the mouse.
##
## Every action changes the state at once and appends what happened to `events`, a list
## of small dictionaries in the order they happened. The table replays them at its own
## pace, so the rules never wait for an animation and an animation can never change a result.

signal acted

const PHASES := ["Short bows fire", "Crossbows, guns and engines", "Move", "Short bows fire again", "Hand to hand", "Recover the stunned"]
enum { SHORTBOWS, HEAVY_FIRE, MOVE, SHORTBOWS_AGAIN, MELEE, RECOVER }

const BLOCKED := 1 << 20
const COST := [BLOCKED, 1, 2, 2, 1, 1, 2, 1, 2, 2, BLOCKED]  # by Board terrain id
const RANGES := {"shortbow": [[25, 38], [50, 30], [75, 22]], "crossbow": [[25, 60], [75, 50], [130, 38]], "handgun": [[8, 80], [20, 60], [30, 40]]}
const FIRE_ARROWS := {"shortbow": 3, "crossbow": 2}
const WALL_HP := {"gate": 4, "stone": 4, "timber": 2}
const ENGINE_RANGE := {"bombard": [2, 20], "trebuchet": [5, 26]}
const COVER_NAMES := ["no cover", "light cover", "medium cover"]
const BURN_NAMES := {Board.T: "trees", Board.C: "scrub", Board.I: "thatched roof", Board.M: "mantlet"}

var board: Board
var dice: Dice
var scenario_id: String
var scenario: Dictionary

var turn := 1
var side := "red"
var phase := 0
var over := false
var winner := ""
var assault_on := false
var units: Array[Unit] = []
var fires: Array[Dictionary] = []      # {hex, t}
var burnt := PackedInt32Array()
var rubble := PackedInt32Array()
var wall_hits := {}                    # edge id -> hits so far
var breaches := PackedInt32Array()     # edge ids
var ladders: Array[Dictionary] = []    # {edge, hex, k, side}
var dead: Array[Dictionary] = []       # {hex, horse, alive, dog, wreck, type, side, mounted}
var log_lines: Array[Dictionary] = []  # {text, side}
var events: Array[Dictionary] = []

# Fast lookups, always derivable from the state above.
var ground := PackedByteArray()   # terrain as it is now: burnt, collapsed
var edges := PackedByteArray()    # edges as they are now: breached
var burning := PackedByteArray()
var occupant := PackedInt32Array()
var bodies := PackedInt32Array()

var _undo := {}


func _init(id: String, seed_value: int) -> void:
	scenario_id = id
	scenario = GameData.scenarios[id]
	board = Board.new(scenario.map)
	dice = Dice.new(seed_value)
	_reset_lookups()


func _reset_lookups() -> void:
	ground = board.grid.duplicate()
	edges = board.edge.duplicate()
	burning.resize(board.size)
	burning.fill(0)
	occupant.resize(board.size)
	occupant.fill(-1)
	bodies.resize(board.size)
	bodies.fill(0)


# ---------------------------------------------------------------- setting up

func deploy() -> Battle:
	for s: String in ["red", "blue"]:
		var z: Dictionary = scenario[s]
		var cells: Array[Array] = []
		for r in range(z.zone[2], z.zone[3] + 1):
			for c in range(z.zone[0], z.zone[1] + 1):
				var h := board.hex(c, r)
				var t := ground[h]
				if t == Board.X or t == Board.W:
					continue
				var score := 1
				if z.has("prefer") and t == Board.TERRAIN[z.prefer]:
					score = 2
				elif t == Board.I or t == Board.T:
					score = 0
				# Best ground first, then a fixed shuffle so a line doesn't form up in reading order.
				cells.append([-score, (r * 7 + c * 3) % 11, cells.size(), h])
		cells.sort()
		for figure: String in z.units:
			var u := Unit.new().setup(figure)
			u.side = s
			u.id = units.size()
			u.mounted = u.def.has("mounted") and not u.name in z.get("afoot", [])
			u.hex = _deploy_hex(u, z, cells)
			if u.hex < 0:
				continue
			u.ladder = u.name in z.get("ladders", [])
			u.fire_arrows = FIRE_ARROWS.get(u.weapon, 0)
			units.append(u)
			occupant[u.hex] = u.id
	_start_phase(true)
	note("[b]%s[/b] on %s. %s" % [scenario.title, board.name, scenario.text], "sys")
	return self


func _deploy_hex(u: Unit, z: Dictionary, cells: Array[Array]) -> int:
	var fixed: Dictionary = z.get("fixed", {})
	if fixed.has(u.name):
		return board.hex(fixed[u.name][0], fixed[u.name][1])
	for cell in cells:
		var h: int = cell[3]
		var t := ground[h]
		if occupant[h] >= 0:
			continue
		if u.mounted and (t == Board.T or t == Board.I or t == Board.P):
			continue
		if u.engine and t != Board.F:
			continue
		return h
	return -1


# ---------------------------------------------------------------- small questions

func unit_at(h: int) -> Unit:
	return units[occupant[h]] if h >= 0 and occupant[h] >= 0 else null


func level(h: int) -> int:
	return 1 if ground[h] == Board.P else 0


func ladder_on(h: int, k: int) -> Dictionary:
	if ladders.is_empty():
		return {}
	var e := board.edge_id(h, k)
	for l in ladders:
		if l.edge == e:
			return l
	return {}


func ladder_top(l: Dictionary) -> int:
	return board.nb[l.hex * 6 + l.k]


func wall_hp(kind: String) -> int:
	return scenario.get("wallHp", WALL_HP)[kind]


func burnable(h: int) -> bool:
	var t := ground[h]
	if t == Board.T or t == Board.C or t == Board.M:
		return true
	if t != Board.I:
		return false
	var roof: String = board.roof_of.get(h, "")
	return roof != "slate" and roof != "flat"


func held_back() -> bool:
	return scenario.has("holdLine") and not assault_on


func note(text: String, who: String) -> void:
	log_lines.append({"text": text, "side": who})
	if log_lines.size() > 160:
		log_lines.pop_front()


func _event(kind: String, data := {}) -> void:
	data["k"] = kind
	events.append(data)


## What this figure may do in the current step: "fire", "move", "melee", "batter" or "".
func can_act(u: Unit) -> String:
	if not u.alive or u.side != side or u.stunned or over:
		return ""
	if turn == 1 and scenario.get("surprise", "") == u.side:
		return ""
	if u.engine:
		if phase == HEAVY_FIRE and u.weapon != "ram" and not u.fired and turn >= u.loaded_turn:
			return "fire"
		if phase == MOVE and u.mp > 0 and not u.fired:
			return "move"
		if phase == MELEE and u.weapon == "ram" and not u.attacked and not batter_targets(u).is_empty():
			return "batter"
		return ""
	var heavy := u.weapon == "crossbow" or u.weapon == "handgun"
	match phase:
		SHORTBOWS:
			return "fire" if u.weapon == "shortbow" and not u.fired else ""
		SHORTBOWS_AGAIN:
			return "fire" if u.weapon == "shortbow" and not u.fired2 else ""
		HEAVY_FIRE:
			var loading := u.weapon == "handgun" and turn < u.loaded_turn
			return "fire" if heavy and not u.fired and not u.fought_last_turn and not loading else ""
		MOVE:
			return "move" if u.mp > 0 and not (heavy and u.fired) else ""
		MELEE:
			return "" if u.attacked else "melee"
	return ""


## True when somebody on this side has a real choice to make in this step.
func step_has_options() -> bool:
	for u in units:
		match can_act(u):
			"move", "batter":
				return true
			"fire":
				if u.engine and not engine_targets(u).is_empty():
					return true
				if not u.engine and (not fire_targets(u).is_empty() or not flame_targets(u).is_empty()):
					return true
			"melee":
				if can_push(u) or not melee_targets(u).is_empty():
					return true
	return false


# ---------------------------------------------------------------- turn sequence

func next_phase() -> void:
	if over:
		return
	_undo = {}
	phase += 1
	if phase > RECOVER:
		phase = 0
		if side == "red":
			side = "blue"
		else:
			check_end(true)
			if over:
				return
			side = "red"
			turn += 1
		note("%s phase, turn %d" % [side.to_upper(), turn], "turn")
		_event("turn", {"side": side, "turn": turn})
	_start_phase(false)
	check_end()


func _start_phase(first: bool) -> void:
	if phase == 0 and not first:
		_fires_burn()
	if held_back() and phase == 0 and side == scenario.holdLine.side and turn >= scenario.holdLine.until:
		_sound_assault("Turn %d: the horns sound, and the assault begins!" % turn)
	for u in units:
		if u.alive and phase == 0 and u.side == side:
			u.mp = u.move()
			u.fired = false
			u.fired2 = false
			u.attacked = false
			u.fought_last_turn = u.fought_this_turn
			u.fought_this_turn = false
	if phase == RECOVER:
		for u in units:
			if u.alive and u.side == side and u.stunned:
				u.stunned = false
				note("%s shakes off the stun." % u.name, side)
				_event("recover", {"id": u.id})


func check_end(end_of_turn := false) -> void:
	if over:
		return
	for s: String in ["red", "blue"]:
		var enemy := "blue" if s == "red" else "red"
		var g: Dictionary = scenario[s].goal
		var standing := 0
		var slain := 0
		var away := 0
		for u in units:
			if u.side == enemy:
				standing += int(u.alive)
				slain += int(not u.alive and not u.escaped)
			elif u.escaped:
				away += 1
		if g.has("kill") and _all_slain(g.kill, enemy):
			return _win(s, g.text)
		if g.has("killCount") and slain >= g.killCount:
			return _win(s, g.text)
		if g.has("exit") and away >= g.exit.count:
			return _win(s, g.text)
		if standing == 0:
			return _win(s, "the enemy is destroyed")
		if end_of_turn and g.has("hold") and turn >= g.hold.turn:
			var holders := holding(g.hold.region)
			if holders == s:
				return _win(s, g.text)
	if end_of_turn and turn >= scenario.limit:
		if scenario.timeout != null:
			return _win(scenario.timeout, "time runs out")
		over = true
		note("[b]Time runs out. A drawn battle.[/b]", "sys")
		_event("end", {"winner": ""})


func _all_slain(names: Array, enemy: String) -> bool:
	for n: String in names:
		var found := false
		for u in units:
			if u.side == enemy and u.name == n:
				found = not u.alive and not u.escaped
				break
		if not found:
			return false
	return true


## The one side with figures in a region, or "" when it is empty or disputed.
func holding(region: String) -> String:
	var who := ""
	for h: int in board.regions[region]:
		var u := unit_at(h)
		if u:
			if who != "" and who != u.side:
				return ""
			who = u.side
	return who


func _win(who: String, why: String) -> void:
	over = true
	winner = who
	note("[b]%s WINS: %s.[/b]" % [who.to_upper(), why], "sys")
	_event("end", {"winner": who, "why": why})


# ---------------------------------------------------------------- moving

func hex_cost(u: Unit, to: int, from: int, k: int, ignore_units := false) -> int:
	var t := ground[to]
	var cost: int = COST[t]
	if cost == BLOCKED or burning[to]:
		return BLOCKED
	if u.mounted or u.engine:
		if t == Board.T or t == Board.I or t == Board.R or t == Board.P or t == Board.U:
			return BLOCKED
		if u.engine and t == Board.M:
			return BLOCKED
	if not assault_on and scenario.has("holdLine"):
		var line: Dictionary = scenario.holdLine
		if u.side == line.side and (not u.engine or u.type == "ram") and board.row(to) < line.row:
			return BLOCKED
	if u.type == "dog":
		if t == Board.T or t == Board.C:
			cost = 1
		if not fires.is_empty():
			for j in 6:
				var n := board.nb[to * 6 + j]
				if n >= 0 and burning[n]:
					return BLOCKED
	var e := edges[from * 6 + k]
	if not ladders.is_empty() and not ladder_on(from, k).is_empty():
		if u.mounted or u.engine or u.type == "dog":
			return BLOCKED
		cost += 2
	else:
		if e == Board.WALL or e == Board.GATE:
			return BLOCKED
		if (ground[from] == Board.P) != (t == Board.P):
			if e != Board.STAIRS or u.mounted or u.engine:
				return BLOCKED
			cost += 1
		if e == Board.SLOPE or e == Board.BREACH:
			cost += 1
	if bodies[to] >= 6:
		return BLOCKED
	if bodies[to] >= 3:
		cost *= 2
	if not ignore_units and occupant[to] >= 0 and units[occupant[to]].side != u.side:
		return BLOCKED
	return cost


## Everywhere a figure can get to: hex -> {hex, cost, path}. Buckets by cost stand in for a
## priority queue, since costs are small whole numbers.
func reachable(u: Unit) -> Dictionary:
	var best := {u.hex: 0}
	var prev := {}
	var queue: Array[PackedInt32Array] = []
	for i in u.mp + 1:
		queue.append(PackedInt32Array())
	queue[0].append(u.hex)
	for d in u.mp + 1:
		var i := 0
		while i < queue[d].size():
			var h := queue[d][i]
			i += 1
			if best[h] < d:
				continue
			for k in 6:
				var n := board.nb[h * 6 + k]
				if n < 0 or ground[n] == Board.X:
					continue
				var nd := d + hex_cost(u, n, h, k)
				if nd > u.mp or nd >= best.get(n, BLOCKED):
					continue
				best[n] = nd
				prev[n] = h
				queue[nd].append(n)
	var out := {}
	for h: int in best:
		if occupant[h] >= 0 or h == u.hex:
			continue
		var path := PackedInt32Array([h])
		var p: int = prev[h]
		while p != u.hex:
			path.append(p)
			p = prev[p]
		path.append(u.hex)
		path.reverse()
		out[h] = {"hex": h, "cost": best[h], "path": path}
	return out


func move_unit(u: Unit, cell: Dictionary) -> void:
	_undo = {"id": u.id, "from": u.hex, "cost": cell.cost}
	_event("move", {"id": u.id, "path": cell.path})
	note("%s moves to %s (%d MP)." % [u.name, board.hex_name(cell.hex), cell.cost], u.side)
	_place(u, cell.hex)
	u.mp -= cell.cost
	var g: Dictionary = scenario[u.side].goal
	if g.has("exit") and u.name in g.exit.names:
		var c := board.col(u.hex)
		if c >= g.exit.cols[0] and c <= g.exit.cols[1]:
			_undo = {}
			u.alive = false
			u.escaped = true
			occupant[u.hex] = -1
			note("[b]%s slips away off the board.[/b]" % u.name, "sys")
			_event("escape", {"id": u.id})
			check_end()
	acted.emit()


func _place(u: Unit, h: int) -> void:
	occupant[u.hex] = -1
	u.hex = h
	occupant[h] = u.id


## A move risks nothing and rolls nothing, so the last one can be taken back.
func can_undo() -> bool:
	return not _undo.is_empty() and phase == MOVE and not over


func undo_move() -> Unit:
	var u := units[_undo.id]
	_event("place", {"id": u.id, "hex": _undo.from})
	_place(u, _undo.from)
	u.mp += _undo.cost
	_undo = {}
	log_lines.pop_back()
	return u


# ---------------------------------------------------------------- shooting

func fire_strength(u: Unit, distance: int) -> int:
	for band: Array in RANGES.get(u.weapon, []):
		if distance <= band[0]:
			return band[1]
	return 0


## Can `u` see to shoot at hex `to`? Returns the cover the target has (0 to 2), or -1 if the
## shot is blocked. `why` collects the reason for the player.
func line_of_fire(u: Unit, to: int, why: Array = []) -> int:
	var line := board.line(u.hex, to)
	var n := line.size()
	var cover := 0
	var blockers := 0
	var over_slope := false
	var by_door := false
	var battlement := false
	var high := ground[u.hex] == Board.P
	var target_high := ground[to] == Board.P
	for i in range(1, n):
		var h := line[i]
		var e := edges[line[i - 1] * 6 + board.edge_between(line[i - 1], h)]
		if e != Board.NONE:
			# A wall stops the shot, unless it's the battlement one of the two is standing behind.
			if e == Board.WALL or e == Board.GATE:
				if i == 1 and high:
					pass
				elif i == n - 1 and target_high:
					battlement = true
				else:
					why.append("a wall blocks the shot")
					return -1
			elif e == Board.SLOPE:
				over_slope = true
			elif e == Board.DOOR:
				by_door = true
		if i < n - 1:
			if ground[h] == Board.T and not (high and i < n - 2):
				why.append("trees block the shot")
				return -1
			if burning[h]:
				why.append("smoke blocks the shot")
				return -1
			if occupant[h] >= 0 and not high:
				blockers += 1
				if i == n - 2:
					why.append("a figure next to the target blocks the shot")
					return -1
	var t := ground[to]
	var far := n > 2
	if t == Board.T or t == Board.C or t == Board.R or t == Board.U:
		cover = 1
	if t == Board.M:
		cover = 2
	if battlement:
		cover = 2
	elif target_high and not high:
		cover = maxi(cover, 1)
	if t == Board.I and by_door and far:
		cover = 2
	if over_slope and far:
		cover = maxi(cover, 2)
	if blockers > 0:
		if u.weapon != "shortbow":
			why.append("only short bows can shoot over figures")
			return -1
		if blockers > 4:
			why.append("too many figures in the way")
			return -1
		if cover > 1:
			why.append("can't shoot over figures at a target in medium cover")
			return -1
	return cover


func fire_targets(u: Unit) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e in units:
		if not e.alive or e.side == u.side or e.engine:
			continue
		var strength := fire_strength(u, board.distance(u.hex, e.hex))
		if strength == 0:
			continue
		var cover := line_of_fire(u, e.hex)
		if cover < 0:
			continue
		@warning_ignore("integer_division")
		var base := mini(12, strength / e.defence())
		if base - cover >= 1:
			out.append({"hex": e.hex, "unit": e, "col": base - cover, "base": base, "cover": cover, "strength": strength, "label": "%d-1" % (base - cover)})
	return out


func fire_at(u: Unit, target: Dictionary) -> void:
	_undo = {}
	var e: Unit = target.unit
	var roll := dice.d10()
	var table := "missile_mounted" if e.mounted else "missile_foot"
	if u.weapon == "handgun":
		u.loaded_turn = turn + 2
		if roll == 10:
			u.fired = true
			note("%s's hand cannon misfires (rolled 10): the powder flashes in the pan and %s is stunned." % [u.name, u.name], u.side)
			_roll_event(u, "%s fires at %s" % [u.name, e.name], roll, "%d-1" % target.col, "Misfire! The gunner is stunned.", false, table, target.col)
			_event("shot", {"id": u.id, "from": u.hex, "to": e.hex, "weapon": "handgun", "misfire": true, "hit": false})
			stun(u)
			check_end()
			acted.emit()
			return
	if phase == SHORTBOWS_AGAIN:
		u.fired2 = true
	else:
		u.fired = true
	var res: String = GameData.tables[table][roll - 1][target.col - 1]
	var outcome: String = "no effect" if res == "." else GameData.tables.keys[table][res]
	note("%s shoots %s at %d hexes: %d vs %d = %d-1, %s, so %d-1. Rolls [b]%d[/b]: %s." % [u.name, e.name, board.distance(u.hex, e.hex),
		target.strength, e.defence(), target.base, COVER_NAMES[target.cover], target.col, roll, outcome if res == "." else "[b]%s[/b], %s" % [res, outcome]], u.side)
	_roll_event(u, "%s shoots %s" % [u.name, e.name], roll, "%d-1" % target.col, outcome, res != ".", table, target.col)
	_event("shot", {"id": u.id, "from": u.hex, "to": e.hex, "weapon": u.weapon, "hit": res != ".", "target": e.id})
	if res != ".":
		_apply_missile(e, res, u.hex)
	check_end()
	acted.emit()


func _roll_event(u: Unit, title: String, roll: int, odds: String, outcome: String, good: bool, table := "", column := 0) -> void:
	_event("roll", {"side": u.side, "title": title, "value": roll, "odds": odds, "outcome": outcome, "good": good, "table": table, "col": column})


func _apply_missile(e: Unit, res: String, from: int) -> void:
	if e.mounted:
		match res:
			"A": _retreat(e, from, 4)
			"B":
				_unhorse(e, true)
				stun(e)
			"C":
				_unhorse(e, false)
				wound(e)
			"D":
				_unhorse(e, true)
				wound(e)
			"E": _slay_rider(e, false)
			"F": _slay_rider(e, true)
	else:
		match res:
			"A": _retreat(e, from, 2)
			"B": wound(e)
			"C": kill(e)


# ---------------------------------------------------------------- fire arrows and burning

## A roof can be shot at from outside: the only wall in the way may be the target's own.
func _roof_line(u: Unit, to: int) -> bool:
	var line := board.line(u.hex, to)
	var high := ground[u.hex] == Board.P
	for i in range(1, line.size()):
		var h := line[i]
		var e := edges[line[i - 1] * 6 + board.edge_between(line[i - 1], h)]
		var last := i == line.size() - 1
		if (e == Board.WALL or e == Board.GATE) and not last and not (i == 1 and high):
			return false
		if not last and (ground[h] == Board.T or burning[h] or (occupant[h] >= 0 and not high)):
			return false
	return true


func flame_targets(u: Unit) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if u.fire_arrows <= 0:
		return out
	var bands: Array = RANGES[u.weapon]
	for h in board.hexes:
		if not burnable(h) or burning[h]:
			continue
		var d := board.distance(u.hex, h)
		if d < 1 or d > bands[2][0]:
			continue
		var t := ground[h]
		if t == Board.I:
			if not _roof_line(u, h):
				continue
		elif line_of_fire(u, h) < 0:
			continue
		var band := 0
		while d > bands[band][0]:
			band += 1
		var bonus := 2 if t == Board.C or t == Board.M else (-1 if t == Board.I else 0)
		var chance := maxi(1, 6 - band + bonus)
		var o := unit_at(h)
		out.append({"hex": h, "chance": chance, "occupant": o if o and o.side != u.side else null, "label": "%d or less" % chance})
	return out


func loose_flame(u: Unit, target: Dictionary) -> void:
	_undo = {}
	var roll := dice.d10()
	var caught: bool = roll <= target.chance
	u.fire_arrows -= 1
	if phase == SHORTBOWS_AGAIN:
		u.fired2 = true
	else:
		u.fired = true
	var what: String = BURN_NAMES[ground[target.hex]]
	note("%s looses a fire arrow at %s (%s%s): needs %d or less, rolls [b]%d[/b]: %s" % [u.name, board.hex_name(target.hex), what,
		", %s inside" % target.occupant.name if target.occupant else "", target.chance, roll, "[b]it catches![/b]" if caught else "the arrow gutters out."], u.side)
	_roll_event(u, "%s: fire arrow at the %s" % [u.name, what], roll, target.label, "It catches!" if caught else "The arrow gutters out", caught)
	_event("shot", {"id": u.id, "from": u.hex, "to": target.hex, "weapon": u.weapon, "hit": caught, "flame": true})
	if caught:
		_ignite(target.hex, u.hex)
	check_end()
	acted.emit()


func _ignite(h: int, from: int) -> void:
	if burning[h] or not burnable(h):
		return
	var t := ground[h]
	fires.append({"hex": h, "t": 3 if t == Board.I else (2 if t == Board.T else 1)})
	burning[h] = 1
	_event("ignite", {"hex": h})
	var o := unit_at(h)
	if o:
		_flee(o, from)


func _flee(o: Unit, from: int) -> void:
	var best := -1
	var best_d := -1
	for k in 6:
		var n := board.nb[o.hex * 6 + k]
		if n < 0 or ground[n] == Board.X or hex_cost(o, n, o.hex, k) == BLOCKED or occupant[n] >= 0:
			continue
		var d := board.distance(n, from)
		if d > best_d:
			best_d = d
			best = n
	if best >= 0:
		_event("move", {"id": o.id, "path": PackedInt32Array([o.hex, best]), "retreat": true})
		_place(o, best)
		note("%s flees the flames to %s." % [o.name, board.hex_name(best)], "sys")
	else:
		note("%s is trapped in the fire!" % o.name, "sys")
		wound(o)


func _fires_burn() -> void:
	if fires.is_empty():
		return
	for f in fires:
		f.t -= 1
	var spread: Array[Array] = []
	var catching := {}
	for f in fires:
		if f.t <= 0:
			continue
		for k in 6:
			var n := board.nb[f.hex * 6 + k]
			if n < 0 or not burnable(n) or burning[n] or catching.has(n):
				continue
			var need := 4
			if ground[n] == Board.I:
				need = 4 if ground[f.hex] == Board.I else 2
			elif ground[n] == Board.T:
				need = 3
			if dice.d10() <= need:
				spread.append([n, f.hex])
				catching[n] = true
	# Hexes that burn out this turn still count as alight until all of them are dealt with.
	var out := fires.filter(func(f: Dictionary) -> bool: return f.t <= 0)
	for f in out:
		var h: int = f.hex
		var roof := ground[h] == Board.I
		var timber: bool = roof and board.material.get(h, "") == "timber"
		burnt.append(h)
		_char(h)
		note("The fire at %s burns out, leaving %s%s." % [board.hex_name(h), "a gutted ruin" if roof else "ash", ", and its timber walls come down" if timber else ""], "sys")
		_event("burntout", {"hex": h})
		if timber:
			for k in 6:
				if edges[h * 6 + k] == Board.WALL:
					_breach(h, k, true)
	fires = fires.filter(func(f: Dictionary) -> bool: return f.t > 0)
	for f in out:
		burning[f.hex] = 0
	for s in spread:
		note("The fire spreads to %s." % board.hex_name(s[0]), "sys")
		_ignite(s[0], s[1])
	for u in units:
		if u.alive and burning[u.hex]:
			note("%s is caught in the flames." % u.name, "sys")
			_flee(u, u.hex)
			if burning[u.hex]:
				wound(u)


func _char(h: int) -> void:
	if ground[h] == Board.I:
		ground[h] = Board.R
	elif ground[h] == Board.T or ground[h] == Board.C or ground[h] == Board.M:
		ground[h] = Board.A


# ---------------------------------------------------------------- hand to hand

## The edge two neighbours fight across: {k, ladder, stairs}, or {} if a wall or a drop is in the way.
func melee_edge(a: int, b: int) -> Dictionary:
	var k := board.edge_between(a, b)
	if k < 0:
		return {}
	if not ladder_on(a, k).is_empty():
		return {"k": k, "climb": true}
	var e := edges[a * 6 + k]
	if e == Board.WALL or e == Board.GATE or (level(a) != level(b) and e != Board.STAIRS):
		return {}
	return {"k": k, "climb": e == Board.STAIRS}


func _footing(h: int) -> int:
	var t := ground[h]
	if t == Board.I or t == Board.P:
		return 1
	if t == Board.R:
		return 0
	for k in 6:
		if edges[h * 6 + k] == Board.SLOPE:
			return -1
	return 0


static func _terrain_shift(att: int, def: int) -> int:
	if att == def:
		return 0
	if att < 0:
		return -2 if def > 0 else -1
	if att == 0:
		return 1 if def < 0 else -1
	return 2 if def < 0 else 1


func melee_targets(u: Unit) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e in units:
		if not e.alive or e.side == u.side or board.distance(u.hex, e.hex) != 1:
			continue
		var across := melee_edge(u.hex, e.hex)
		if across.is_empty():
			continue
		@warning_ignore("integer_division")
		var base := u.attack() / e.defence()
		var dog := 1 if u.type == "dog" and e.mounted else 0
		if base + dog < 1:
			continue
		var mine := _footing(u.hex)
		var theirs := _footing(e.hex)
		if across.climb:
			if level(u.hex) < level(e.hex):
				mine = -1
			elif level(u.hex) > level(e.hex):
				theirs = -1
		var shift := _terrain_shift(mine, theirs)
		var column := clampi(base + shift + dog, 1, 12)
		out.append({"hex": e.hex, "unit": e, "col": column, "base": base, "shift": shift, "dog": dog, "label": "%d-1" % column})
	return out


func fight(u: Unit, target: Dictionary) -> void:
	_undo = {}
	var e: Unit = target.unit
	var roll := dice.d10()
	var table := "combat_mounted" if e.mounted else "combat_foot"
	var res: String = GameData.tables[table][roll - 1][target.col - 1]
	var outcome: String = "no effect" if res == "." else GameData.tables.keys[table][res]
	u.attacked = true
	u.fought_this_turn = true
	e.fought_this_turn = true
	var steps := ""
	if target.shift:
		steps += ", terrain %+d" % target.shift
	if target.dog:
		steps += ", the dog goes for the horse +1"
	note("%s attacks %s: %d vs %d = %d-1%s, so %d-1. Rolls [b]%d[/b]: %s." % [u.name, e.name, u.attack(), e.defence(), target.base, steps,
		target.col, roll, outcome if res == "." else "[b]%s[/b], %s" % [res, outcome]], u.side)
	var bad := res == "." or res == "A" or res == "B"
	_roll_event(u, "%s attacks %s" % [u.name, e.name], roll, "%d-1" % target.col, outcome, not bad, table, target.col)
	_event("clash", {"id": u.id, "target": e.id, "from": u.hex, "to": e.hex})
	if res == "A":
		wound(u)
	elif res == "B":
		_retreat(u, e.hex, 1)
	elif res == "C":
		_retreat(e, u.hex, 1)
	elif e.mounted:
		match res:
			"D":
				_unhorse(e, true)
				stun(e)
			"E": wound(e)
			"F":
				_unhorse(e, true)
				wound(e)
			"G": _slay_rider(e, false)
			"H": _slay_rider(e, true)
	else:
		match res:
			"D": stun(e)
			"E": wound(e)
			"F": kill(e)
	check_end()
	acted.emit()


# ---------------------------------------------------------------- what happens to people

func _lay_body(data: Dictionary) -> void:
	dead.append(data)
	if data.get("horse", false) or data.get("wreck", false):
		bodies[data.hex] += 0 if data.get("alive", false) else 3
	else:
		bodies[data.hex] += 1


func _unhorse(e: Unit, horse_dies: bool) -> void:
	if horse_dies:
		_lay_body({"hex": e.hex, "horse": true, "side": e.side, "name": e.name})
	e.mounted = false
	note("%s is unhorsed and fights on foot." % e.name, "sys")
	_event("unhorse", {"id": e.id, "dead": horse_dies})
	if not horse_dies:
		_lay_body({"hex": e.hex, "horse": true, "alive": true, "side": e.side, "name": e.name})


func _slay_rider(e: Unit, horse_dies: bool) -> void:
	_lay_body({"hex": e.hex, "horse": true, "alive": not horse_dies, "side": e.side, "name": e.name})
	kill(e)


## A figure already stunned or wounded that takes another hit of either sort is killed.
func stun(e: Unit) -> void:
	if not e.alive:
		return
	if e.stunned or e.wounded:
		kill(e)
		return
	e.stunned = true
	_event("stun", {"id": e.id})


func wound(e: Unit) -> void:
	if not e.alive:
		return
	if e.stunned or e.wounded:
		kill(e)
		return
	e.wounded = true
	_event("wound", {"id": e.id})
	e.mp = mini(e.mp, e.move())


func kill(e: Unit) -> void:
	if not e.alive:
		return
	e.alive = false
	occupant[e.hex] = -1
	_lay_body({"hex": e.hex, "dog": e.type == "dog", "wreck": e.engine, "type": e.type, "side": e.side, "name": e.name, "id": e.id})
	note("[b]%s is slain.[/b]" % e.name, "sys")
	_event("kill", {"id": e.id})


func _enemy_beside(h: int, who: String) -> bool:
	for k in 6:
		var o := unit_at(board.nb[h * 6 + k])
		if o and o.side != who:
			return true
	return false


func _retreat(e: Unit, from: int, n: int) -> void:
	var path := PackedInt32Array([e.hex])
	while path.size() <= n:
		var best := -1
		var best_d := board.distance(e.hex, from)
		for k in 6:
			var to := board.nb[e.hex * 6 + k]
			if to < 0 or ground[to] == Board.X or hex_cost(e, to, e.hex, k) == BLOCKED or occupant[to] >= 0 or _enemy_beside(to, e.side):
				continue
			var d := board.distance(to, from)
			if d > best_d:
				best_d = d
				best = to
		if best < 0:
			break
		_place(e, best)
		path.append(best)
	var moved := path.size() - 1
	if moved > 0:
		_event("move", {"id": e.id, "path": path, "retreat": true})
	if moved < n:
		note("%s cannot complete the retreat and is wounded instead." % e.name, "sys")
		wound(e)
	else:
		note("%s retreats %d hex%s." % [e.name, moved, "es" if moved > 1 else ""], "sys")


# ---------------------------------------------------------------- sieges: ladders

func ladder_spots(u: Unit) -> PackedInt32Array:
	var out := PackedInt32Array()
	if level(u.hex) != 0:
		return out
	for k in 6:
		var n := board.nb[u.hex * 6 + k]
		if n < 0 or ground[n] != Board.P or edges[u.hex * 6 + k] != Board.WALL or not ladder_on(u.hex, k).is_empty():
			continue
		var o := unit_at(n)
		if not o or o.side == u.side:
			out.append(k)
	return out


func can_raise(u: Unit) -> bool:
	return u.alive and u.ladder and phase == MOVE and u.side == side and u.mp >= 2 and not u.stunned and not u.wounded and not ladder_spots(u).is_empty()


func raise_ladder(u: Unit) -> void:
	_undo = {}
	var k := ladder_spots(u)[0]
	var top := board.nb[u.hex * 6 + k]
	ladders.append({"edge": board.edge_id(u.hex, k), "hex": u.hex, "k": k, "side": u.side})
	u.ladder = false
	u.mp = 0
	note("%s raises a scaling ladder against the wall at %s." % [u.name, board.hex_name(top)], u.side)
	_event("ladder", {"hex": u.hex, "edge": k, "id": u.id})
	acted.emit()


func _pushable(u: Unit) -> Dictionary:
	if ground[u.hex] == Board.P:
		for l in ladders:
			if l.side != u.side and ladder_top(l) == u.hex:
				return l
	return {}


func can_push(u: Unit) -> bool:
	return u.alive and phase == MELEE and u.side == side and not u.attacked and not u.stunned and not u.engine and not _pushable(u).is_empty()


func push_ladder(u: Unit) -> void:
	_undo = {}
	var l := _pushable(u)
	u.attacked = true
	var roll := dice.d10()
	var climber := unit_at(l.hex)
	var need := 4 if climber else 6
	var falls := roll <= need
	_roll_event(u, "%s heaves at the ladder" % u.name, roll, "%d or less" % need, "Down it goes!" if falls else "It will not shift", falls)
	if falls:
		ladders.erase(l)
		note("%s pushes the ladder away from the wall (needs %d, rolls [b]%d[/b])%s." % [u.name, need, roll, ": %s comes down with it" % climber.name if climber else ""], u.side)
		_event("ladderfall", {"hex": l.hex, "edge": l.k})
		if climber:
			stun(climber)
	else:
		note("%s heaves at the ladder but it will not shift (needs %d, rolls [b]%d[/b])." % [u.name, need, roll], u.side)
	check_end()
	acted.emit()


# ---------------------------------------------------------------- sieges: walls

func is_wall(h: int, k: int) -> bool:
	var e := edges[h * 6 + k]
	return e == Board.WALL or e == Board.GATE


func _damage_wall(h: int, k: int, hits: int) -> String:
	if not is_wall(h, k):
		return ""
	var e := board.edge_id(h, k)
	var kind := board.wall_material(h, k)
	var what := "the gate" if kind == "gate" else "the %s wall" % kind
	wall_hits[e] = wall_hits.get(e, 0) + hits
	_event("wallhit", {"hex": h, "edge": k})
	if wall_hits[e] >= wall_hp(kind):
		_breach(h, k)
		return "[b]%s gives way![/b]" % what
	return "%s takes %s (%d of %d)." % [what, "two hits" if hits > 1 else "a hit", wall_hits[e], wall_hp(kind)]


func _sound_assault(why: String) -> void:
	assault_on = true
	note("[b]%s[/b]" % why, "sys")
	_event("horn")


func _breach(h: int, k: int, quiet := false) -> void:
	if held_back():
		_sound_assault("The wall is breached! The horns sound, and the assault begins.")
	var e := board.edge_id(h, k)
	if not breaches.has(e):
		breaches.append(e)
	wall_hits.erase(e)
	_open_edge(h, k)
	ladders = ladders.filter(func(l: Dictionary) -> bool: return l.edge != e)
	_event("breach", {"hex": h, "edge": k, "quiet": quiet})
	for x: int in [h, board.nb[h * 6 + k]]:
		if ground[x] != Board.P:
			continue
		rubble.append(x)
		ground[x] = Board.U
		ladders = ladders.filter(func(l: Dictionary) -> bool: return ladder_top(l) != x)
		var o := unit_at(x)
		note("The rampart at %s collapses %s." % [board.hex_name(x), "under %s" % o.name if o else "into rubble"], "sys")
		if o:
			wound(o)


func _open_edge(h: int, k: int) -> void:
	edges[h * 6 + k] = Board.BREACH
	edges[board.nb[h * 6 + k] * 6 + (k + 3) % 6] = Board.BREACH


func batter_targets(u: Unit) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if u.weapon != "ram":
		return out
	for k in 6:
		if not is_wall(u.hex, k):
			continue
		var kind := board.wall_material(u.hex, k)
		var hits: int = wall_hits.get(board.edge_id(u.hex, k), 0)
		out.append({"hex": board.nb[u.hex * 6 + k], "k": k, "gate": kind == "gate", "hits": hits, "label": "%d of %d" % [hits, wall_hp(kind)]})
	return out


func batter(u: Unit, target: Dictionary) -> void:
	_undo = {}
	u.attacked = true
	var roll := dice.d10()
	var what := "the gate" if target.gate else "the wall"
	_roll_event(u, "%s swings at %s" % [u.name, what], roll, "6 or less", "It strikes home!" if roll <= 6 else "It holds", roll <= 6)
	_event("batter", {"id": u.id, "from": u.hex, "to": target.hex})
	note("%s swings against %s (needs 6, rolls [b]%d[/b]): %s" % [u.name, what, roll, _damage_wall(u.hex, target.k, 2 if roll == 1 else 1) if roll <= 6 else "it holds."], u.side)
	check_end()
	acted.emit()


# ---------------------------------------------------------------- sieges: the bombard and the trebuchet

## A bombard needs a clear flat shot. Returns [clear, wall_hex, wall_k]; wall_hex is -1 when no wall is struck.
func _engine_line(u: Unit, to: int) -> Array:
	var line := board.line(u.hex, to)
	var n := line.size()
	for i in range(1, n - 1):
		if is_wall(line[i - 1], board.edge_between(line[i - 1], line[i])) or ground[line[i]] == Board.T or burning[line[i]]:
			return [false, -1, 0]
	if n < 2:
		return [false, -1, 0]
	var p := line[n - 2]
	var k := board.edge_between(p, to)
	return [true, p, k] if is_wall(p, k) else [true, -1, 0]


func engine_targets(u: Unit) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var limits: Array = ENGINE_RANGE[u.weapon]
	for h in board.hexes:
		var d := board.distance(u.hex, h)
		if d < limits[0] or d > limits[1]:
			continue
		var o := unit_at(h)
		if o and o.side == u.side:
			o = null
		var target := {"hex": h, "occupant": o, "wall_hex": -1, "wall_k": 0, "walls": 0, "chance": 5}
		if u.weapon == "bombard":
			var clear := _engine_line(u, h)
			if not clear[0] or (clear[1] < 0 and not o):
				continue
			target.wall_hex = clear[1]
			target.wall_k = clear[2]
			target.chance = 7 if d <= 10 else 5
		else:
			for k in 6:
				target.walls += int(is_wall(h, k))
			if target.walls == 0 and not o:
				continue
		target.label = "%d or less" % target.chance
		out.append(target)
	return out


func fire_engine(u: Unit, target: Dictionary) -> void:
	_undo = {}
	var stone := u.weapon == "trebuchet"
	var roll := dice.d10()
	u.fired = true
	u.loaded_turn = turn + (2 if stone else 1)
	var aim := "%s at %s" % [u.name, board.hex_name(target.hex)]
	if not stone and roll == 10:
		note("%s misfires (rolled 10): a gout of smoke, and the gunners are stunned." % u.name, u.side)
		_roll_event(u, aim, roll, target.label, "Misfire! The gunners are stunned", false)
		_event("bombard", {"id": u.id, "from": u.hex, "to": target.hex, "misfire": true})
		stun(u)
		check_end()
		acted.emit()
		return
	var land: int = target.hex
	var hit: bool = roll <= target.chance
	if stone and not hit:
		var around := PackedInt32Array()
		for k in 6:
			var n := board.nb[target.hex * 6 + k]
			if n >= 0 and ground[n] != Board.X:
				around.append(n)
		land = around[dice.pick(around.size())]
	_roll_event(u, aim, roll, target.label, "On target" if hit else ("It drops at %s" % board.hex_name(land) if stone else "The ball flies wide"), hit)
	_event("stone" if stone else "bombard", {"id": u.id, "from": u.hex, "to": land, "hit": hit or stone})
	var text := "%s %s at %s (needs %d, rolls [b]%d[/b]): " % [u.name, "hurls a stone" if stone else "fires", board.hex_name(target.hex), target.chance, roll]
	if not stone and not hit:
		note(text + "the ball flies wide.", u.side)
		check_end()
		acted.emit()
		return
	if stone and not hit:
		text += "it drops at %s. " % board.hex_name(land)
	var wall_hex: int = target.wall_hex
	var wall_k: int = target.wall_k
	if stone:
		var struck := PackedInt32Array()
		for k in 6:
			if is_wall(land, k):
				struck.append(k)
		if not struck.is_empty():
			wall_hex = land
			wall_k = struck[dice.pick(struck.size())]
	note(text + (_damage_wall(wall_hex, wall_k, 2 if roll <= 2 else 1) if wall_hex >= 0 else "it smashes into the ground."), u.side)
	# A ball that strikes a wall is spent. A stone hurts whoever is in the open or on the walls.
	var victim: Unit = null if (not stone and wall_hex >= 0) or ground[land] == Board.I else unit_at(land)
	if victim:
		var table := "missile_mounted" if victim.mounted else "missile_foot"
		var roll2 := dice.d10()
		var column := 8 if stone else 10
		var res: String = GameData.tables[table][roll2 - 1][column - 1]
		var outcome: String = "unhurt" if res == "." else GameData.tables.keys[table][res]
		note("%s is in the way: rolls [b]%d[/b]: %s." % [victim.name, roll2, outcome if res == "." else "[b]%s[/b], %s" % [res, outcome]], u.side)
		_roll_event(u, "%s is in the way" % victim.name, roll2, "%d-1" % column, outcome, res != ".", table, column)
		if res != ".":
			_apply_missile(victim, res, u.hex)
	check_end()
	acted.emit()


# ---------------------------------------------------------------- saving

func to_dict() -> Dictionary:
	var hits := {}
	for e: int in wall_hits:
		hits[str(e)] = wall_hits[e]
	return {"version": 1, "scenario": scenario_id, "dice": dice.state, "turn": turn, "side": side, "phase": phase, "over": over,
		"winner": winner, "assault_on": assault_on, "units": units.map(func(u: Unit) -> Dictionary: return u.to_dict()),
		"fires": fires.duplicate(true), "burnt": Array(burnt), "rubble": Array(rubble), "wall_hits": hits, "breaches": Array(breaches),
		"ladders": ladders.duplicate(true), "dead": dead.duplicate(true), "log": log_lines.duplicate(true)}


static func from_dict(d: Dictionary) -> Battle:
	if d.get("version", 0) != 1 or not GameData.scenarios.has(d.scenario):
		return null
	var b := Battle.new(d.scenario, d.dice)
	b.turn = d.turn
	b.side = d.side
	b.phase = d.phase
	b.over = d.over
	b.winner = d.winner
	b.assault_on = d.assault_on
	for x: Dictionary in d.units:
		var u := Unit.from_dict(x)
		b.units.append(u)
		if u.alive:
			b.occupant[u.hex] = u.id
	b.fires.assign(d.fires)
	b.burnt = PackedInt32Array(d.burnt)
	b.rubble = PackedInt32Array(d.rubble)
	b.breaches = PackedInt32Array(d.breaches)
	b.ladders.assign(d.ladders)
	b.log_lines.assign(d.log)
	for e: String in d.wall_hits:
		b.wall_hits[int(e)] = d.wall_hits[e]
	for f in b.fires:
		b.burning[f.hex] = 1
	for h in b.burnt:
		b._char(h)
	for h in b.rubble:
		b.ground[h] = Board.U
	for e in b.breaches:
		@warning_ignore("integer_division")
		b._open_edge(e / 6, e % 6)
	for x: Dictionary in d.dead:
		b._lay_body(x)
	return b
