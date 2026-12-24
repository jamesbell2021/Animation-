class_name Captain
extends RefCounted
## The computer opponent: a plain heuristic captain. Each call to `act()` takes one action
## (one shot, one move, one blow, or ending the step), so the table can show it happening.
##
## Weighing up a move is the slow part, so it can be spread over several frames:
## call `act(budget_usec)` until it returns true.

var battle: Battle

var _mover: Unit
var _cells: Array[Dictionary] = []
var _next := 0
var _best: Dictionary
var _best_score := -INF
var _ctx := {}


func _init(b: Battle) -> void:
	battle = b


## Returns true once something has been done, false if it ran out of time thinking.
func act(budget_usec := 0) -> bool:
	if battle.over:
		return true
	if _mover:
		return _think(budget_usec)
	var goal: Dictionary = battle.scenario[battle.side].goal
	match battle.phase:
		Battle.HEAVY_FIRE:
			if not _fire_engines(goal):
				_shoot(goal)
		Battle.SHORTBOWS, Battle.SHORTBOWS_AGAIN:
			_shoot(goal)
		Battle.MOVE:
			return _start_moving(budget_usec)
		Battle.MELEE:
			_melee(goal)
		Battle.RECOVER:
			battle.next_phase()
	return true


func _actors() -> Array[Unit]:
	return battle.units.filter(func(u: Unit) -> bool: return battle.can_act(u) != "")


static func _worth(e: Unit, goal: Dictionary) -> int:
	var v := 0
	if goal.has("kill") and e.name in goal.kill:
		v += 15
	if e.type == "knight":
		v += 8
	elif e.type == "squire" or e.type == "sergeant":
		v += 5
	if e.wounded or e.stunned:
		v += 6
	return v


static func _best_target(targets: Array[Dictionary], goal: Dictionary) -> Dictionary:
	var best := {}
	var top := -INF
	for t in targets:
		var v: int = t.col * 10 + _worth(t.unit, goal)
		if v > top:
			top = v
			best = t
	return best


func _fire_engines(goal: Dictionary) -> bool:
	for u in _actors():
		if not u.engine:
			continue
		var targets := battle.engine_targets(u)
		if targets.is_empty():
			u.fired = true
			continue
		var keep: PackedInt32Array = battle.board.regions.keep
		var best := {}
		var top := -INF
		for t in targets:
			var v: float = t.chance * 2.0
			if t.wall_hex >= 0:
				v += 12 + battle.wall_hits.get(battle.board.edge_id(t.wall_hex, t.wall_k), 0) * 6
				if battle.edges[t.wall_hex * 6 + t.wall_k] == Board.GATE:
					v += 6
			elif t.walls:
				v += 6 + t.walls
			if t.occupant and t.wall_hex < 0 and battle.ground[t.hex] != Board.I:
				v += 8 + _worth(t.occupant, goal)
			if not keep.is_empty():
				v -= battle.board.distance(t.hex, keep[0]) * 0.4
			if v > top:
				top = v
				best = t
		battle.fire_engine(u, best)
		return true
	return false


func _shoot(goal: Dictionary) -> void:
	for u in _actors():
		if u.engine:
			continue
		if u.fire_arrows > 0:
			var smoke_out := {}
			for t in battle.flame_targets(u):
				if t.occupant and t.chance >= 5 and t.chance > smoke_out.get("chance", 0):
					smoke_out = t
			if not smoke_out.is_empty():
				battle.loose_flame(u, smoke_out)
				return
		var best := _best_target(battle.fire_targets(u), goal)
		if not best.is_empty() and (best.col >= 2 or best.unit.wounded or best.unit.stunned):
			battle.fire_at(u, best)
			return
	battle.next_phase()


func _melee(goal: Dictionary) -> void:
	for u in _actors():
		if battle.can_act(u) == "batter":
			var pick := {}
			for t in battle.batter_targets(u):
				if pick.is_empty() or (t.gate and not pick.gate) or (t.gate == pick.gate and t.hits > pick.hits):
					pick = t
			battle.batter(u, pick)
			return
		if u.engine:
			continue
		if battle.can_push(u):
			battle.push_ladder(u)
			return
		var best := _best_target(battle.melee_targets(u), goal)
		if best.is_empty():
			u.attacked = true
			continue
		var brave := u.type == "knight" or u.type == "squire" or u.type == "sergeant"
		if best.col >= 2 or brave or best.unit.wounded or best.unit.stunned:
			battle.fight(u, best)
			return
		u.attacked = true
	battle.next_phase()


# ---------------------------------------------------------------- choosing where to go

func _start_moving(budget_usec: int) -> bool:
	for u in _actors():
		if u.engine and u.weapon != "ram":
			u.mp = 0
			continue
		if battle.can_raise(u):
			battle.raise_ladder(u)
			return true
		_begin(u)
		if _cells.is_empty():
			u.mp = 0
			continue
		_mover = u
		return _think(budget_usec)
	battle.next_phase()
	return true


func _think(budget_usec: int) -> bool:
	var u := _mover
	var stop_at := Time.get_ticks_usec() + budget_usec
	while _next < _cells.size():
		var cell := _cells[_next]
		_next += 1
		var score := _score(u, cell)
		if score > _best_score:
			_best_score = score
			_best = cell
		if budget_usec > 0 and Time.get_ticks_usec() > stop_at:
			return false
	_mover = null
	if _best.is_empty() or _best.cost == 0:
		u.mp = 0
		# Standing still is no action; go straight on to the next figure.
		return _start_moving(budget_usec) if battle.phase == Battle.MOVE else true
	battle.move_unit(u, _best)
	if battle.can_raise(u):
		battle.raise_ladder(u)
	u.mp = 0
	return true


func _begin(u: Unit) -> void:
	_cells.clear()
	_next = 0
	_best = {}
	_best_score = -INF
	_ctx = {}
	var enemies := battle.units.filter(func(e: Unit) -> bool: return e.alive and e.side != u.side)
	if enemies.is_empty():
		return
	_cells.append({"hex": u.hex, "cost": 0})
	_cells.append_array(battle.reachable(u).values())

	# Ladder carriers make for the walls and the ram for the gate, by the shortest walk.
	if u.ladder or u.weapon == "ram":
		var to := _ladder_hexes(u.side) if u.ladder else _gate_hexes()
		if not to.is_empty():
			var field := walk_field(u, to)
			var near := {}
			var least := INF
			for cell in _cells:
				if field[cell.hex] < 0:
					continue
				var d: float = field[cell.hex] + cell.cost * 0.01
				if d < least:
					least = d
					near = cell
			if not near.is_empty():
				_cells.assign([near])
				_ctx = {"settled": true}
				return
		if u.weapon == "ram":
			_cells.clear()
			return

	var goal: Dictionary = battle.scenario[u.side].goal
	var ranged := Battle.RANGES.has(u.weapon)
	var runner: bool = goal.has("exit") and u.name in goal.exit.names
	var hold := PackedInt32Array()
	if goal.has("hold"):
		hold = battle.board.regions[goal.hold.region]
	var field := PackedInt32Array()
	if not ranged and not runner:
		var sources := hold
		if not goal.has("hold"):
			sources = PackedInt32Array()
			for e: Unit in enemies:
				sources.append(e.hex)
		field = walk_field(u, sources)
		if not _cells.any(func(c: Dictionary) -> bool: return field[c.hex] >= 0):
			var foot := _ladder_hexes(u.side)
			field = walk_field(u, foot) if not foot.is_empty() and battle.board.id == "castle" else PackedInt32Array()
	var guard: String = battle.scenario[u.side].get("guard", {}).get(u.name, "")
	_ctx = {"settled": false, "enemies": enemies, "goal": goal, "ranged": ranged, "runner": runner, "hold": hold, "holding": goal.has("hold"), "field": field,
		"defensive": not (goal.has("kill") or goal.has("killCount") or goal.has("exit") or goal.has("hold")),
		"here": _nearest(u.hex, enemies), "guard": battle.board.regions[guard] if guard != "" else PackedInt32Array()}


func _nearest(h: int, list: Array[Unit]) -> int:
	var d := 1 << 30
	for e in list:
		d = mini(d, battle.board.distance(h, e.hex))
	return d


func _score(u: Unit, cell: Dictionary) -> float:
	if _ctx.settled:
		return 0.0
	var h: int = cell.hex
	var stay: bool = cell.cost == 0
	var enemies: Array[Unit] = _ctx.enemies
	var field: PackedInt32Array = _ctx.field
	var walk := field[h] if not field.is_empty() else -1
	var near := _nearest(h, enemies)
	var t := battle.ground[h]
	var cover := 1 if t == Board.T or t == Board.C else (2 if t == Board.I else 0)
	var sc := 0.0
	if _ctx.runner:
		sc = battle.board.col(h) * 20 + mini(near, 4) * 6 + (-5 if stay else 0)
	elif _ctx.holding:
		var hold: PackedInt32Array = _ctx.hold
		if hold.has(h):
			sc = 200 + cover * 4 + (15 if near <= 1 else 0)
		elif walk >= 0:
			sc = -walk * 8 + (10 if near <= 1 else 0)
		else:
			var d := 1 << 20
			for x in hold:
				d = mini(d, battle.board.distance(h, x))
			sc = -d * 12 + (10 if near <= 1 else 0)
	elif _ctx.ranged:
		var from := u.hex
		battle.occupant[from] = -1
		u.hex = h
		var sees := false
		var best_col := 0
		for e in enemies:
			var strength := battle.fire_strength(u, battle.board.distance(h, e.hex))
			if strength == 0:
				continue
			var c := battle.line_of_fire(u, e.hex)
			if c >= 0:
				sees = true
				@warning_ignore("integer_division")
				best_col = maxi(best_col, mini(12, strength / e.defence()) - c)
		u.hex = from
		battle.occupant[from] = u.id
		sc = best_col * 8 + (20 if sees else 0) + cover * 5 + (8 if near >= 3 else -14 * (3 - near)) - absi(near - 5) * 1.5 + (12 if _ctx.defensive and stay else 0) - cell.cost * 0.3
	else:
		var beside := 0
		var prize := 0
		for e in enemies:
			if battle.board.distance(h, e.hex) == 1 and not battle.melee_edge(h, e.hex).is_empty():
				beside += 1
				@warning_ignore("integer_division")
				prize = maxi(prize, u.attack() / e.defence() * 6 + _worth(e, _ctx.goal))
		if _ctx.defensive and _ctx.here > 4:
			sc = (50 if stay else 0) + cover * 6 - near
		else:
			sc = (-walk * 6 if walk >= 0 else -near * 10) + (30 + prize if beside else 0) - (12 if beside > 2 else 0) + cover * 2 - cell.cost * 0.2
	var guard: PackedInt32Array = _ctx.guard
	if not guard.is_empty() and not guard.has(h):
		sc -= 1000
	return sc


func _ladder_hexes(side: String) -> PackedInt32Array:
	var out := PackedInt32Array()
	for h in battle.board.hexes:
		if battle.ground[h] == Board.P or battle.ground[h] == Board.W:
			continue
		for k in 6:
			var n := battle.board.nb[h * 6 + k]
			if n >= 0 and battle.ground[n] == Board.P and battle.edges[h * 6 + k] == Board.WALL and battle.ladder_on(h, k).is_empty():
				var o := battle.unit_at(n)
				if not o or o.side == side:
					out.append(h)
					break
	return out


func _gate_hexes() -> PackedInt32Array:
	var out := PackedInt32Array()
	for h in battle.board.hexes:
		for k in 6:
			if battle.edges[h * 6 + k] == Board.GATE and battle.ground[h] != Board.P and battle.ground[h] != Board.W:
				out.append(h)
	return out


## Walking distance from every hex to the nearest of `sources` for this figure, round walls and
## up ladders, ignoring other figures. -1 where there is no way at all.
func walk_field(u: Unit, sources: PackedInt32Array) -> PackedInt32Array:
	var field := PackedInt32Array()
	field.resize(battle.board.size)
	field.fill(-1)
	var queue: Array[PackedInt32Array] = [sources.duplicate()]
	for h in sources:
		field[h] = 0
	var d := 0
	while d < queue.size():
		var i := 0
		while i < queue[d].size():
			var h := queue[d][i]
			i += 1
			if field[h] < d:
				continue
			for k in 6:
				var n := battle.board.nb[h * 6 + k]
				if n < 0 or battle.ground[n] == Board.X:
					continue
				var cost := battle.hex_cost(u, h, n, (k + 3) % 6, true)
				if cost == Battle.BLOCKED:
					continue
				var nd := d + cost
				if field[n] < 0 or nd < field[n]:
					field[n] = nd
					while queue.size() <= nd:
						queue.append(PackedInt32Array())
					queue[nd].append(n)
		d += 1
	return field
