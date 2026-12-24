extends SceneTree
## Replays the games in tests/golden/original_traces.json (played by the original web game's own
## rules with fixed dice) and checks that this rules engine passes through the same state after
## every single action.
##
##   godot --headless --path . -s tests/parity_test.gd -- [scenario] [dump]

var B := func(x: bool) -> int: return 1 if x else 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var only := args[0] if args.size() > 0 else ""
	var failed := 0
	var states := 0
	var games := 0
	for g: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://tests/golden/original_traces.json")):
		if only != "" and g.scenario != only:
			continue
		games += 1
		var n := _replay(g, args.has("dump"))
		states += absi(n)
		if n < 0:
			failed += 1
	print("%s: %d games, %d states, %d diverged" % ["FAIL" if failed or games == 0 else "PASS", games, states, failed])
	quit(1 if failed or games == 0 else 0)


func _replay(g: Dictionary, dump: bool) -> int:
	var b := Battle.new(g.scenario, int(g.seed)).deploy()
	var captain := Captain.new(b)
	var file: FileAccess
	if dump:
		file = FileAccess.open("user://gd_%s_%d_%s.txt" % [g.scenario, g.seed, g.mode], FileAccess.WRITE)
	for i in g.hashes.size():
		if i > 0:
			if g.mode == "ai":
				captain.act()
			else:
				_chaos(b)
			if b.phase == Battle.RECOVER and not b.over:
				b.next_phase()
		var s := _state(b)
		if file:
			file.store_line(s)
		if _fnv(s) != int(g.hashes[i]):
			print("  %s seed %d %s: diverged at action %d of %d: %s" % [g.scenario, g.seed, g.mode, i, g.hashes.size(), s.left(30)])
			if not dump:
				return -(i + 1)
			for l in b.log_lines.slice(-6):
				print("     ", l.text)
			return -(i + 1)
	if not b.over and g.end.split("/")[3] == "1":
		print("  %s seed %d %s: original had finished, this has not" % [g.scenario, g.seed, g.mode])
		return -g.hashes.size()
	return g.hashes.size()


## Any legal action, chosen with the same dice in the same order as the reference player.
func _chaos(b: Battle) -> void:
	var actors := b.units.filter(func(u: Unit) -> bool: return b.can_act(u) != "")
	if actors.is_empty() or b.dice.unit() < 0.08:
		b.next_phase()
		return
	var u: Unit = actors[b.dice.pick(actors.size())]
	if b.can_raise(u) and b.dice.unit() < 0.6:
		b.raise_ladder(u)
		return
	if b.can_push(u) and b.dice.unit() < 0.6:
		b.push_ladder(u)
		return
	var flame := b.dice.unit() < 0.5
	var mode := b.can_act(u)
	flame = flame and mode == "fire" and u.fire_arrows > 0
	if mode == "move":
		var cells := b.reachable(u).values()
		if cells.is_empty():
			u.mp = 0
			return
		b.move_unit(u, cells[b.dice.pick(cells.size())])
		return
	var targets: Array[Dictionary] = []
	if mode == "batter":
		targets = b.batter_targets(u)
	elif mode == "melee":
		targets = b.melee_targets(u)
	elif flame:
		targets = b.flame_targets(u)
	elif u.engine:
		targets = b.engine_targets(u)
	else:
		targets = b.fire_targets(u)
	if targets.is_empty():
		if b.phase == Battle.MELEE:
			u.attacked = true
		elif b.phase == Battle.SHORTBOWS_AGAIN:
			u.fired2 = true
		else:
			u.fired = true
		return
	var t := targets[b.dice.pick(targets.size())]
	if mode == "batter":
		b.batter(u, t)
	elif mode == "melee":
		b.fight(u, t)
	elif flame:
		b.loose_flame(u, t)
	elif u.engine:
		b.fire_engine(u, t)
	else:
		b.fire_at(u, t)


func _cr(b: Battle, h: int) -> String:
	return "%d,%d" % [b.board.col(h), b.board.row(h)]


@warning_ignore("integer_division")
func _edge_name(b: Battle, e: int) -> String:
	var h := e / 6
	var k := e % 6
	var x := "%s|%d" % [_cr(b, h), k]
	var y := "%s|%d" % [_cr(b, b.board.nb[e]), (k + 3) % 6]
	return x if x < y else y


func _state(b: Battle) -> String:
	var us := b.units.map(func(u: Unit) -> String:
		return ",".join([u.id, _cr(b, u.hex), B.call(u.alive), B.call(u.escaped), B.call(u.mounted), B.call(u.wounded), B.call(u.stunned), u.mp,
			B.call(u.fired), B.call(u.fired2), B.call(u.attacked), B.call(u.fought_this_turn), B.call(u.fought_last_turn), u.loaded_turn, u.fire_arrows, B.call(u.ladder)].map(func(x: Variant) -> String: return str(x))))
	var hits := b.wall_hits.keys().map(func(e: int) -> String: return "%s=%d" % [_edge_name(b, e), b.wall_hits[e]])
	hits.sort()
	var gaps := Array(b.breaches).map(func(e: int) -> String: return _edge_name(b, e))
	gaps.sort()
	var bodies := b.dead.map(func(d: Dictionary) -> String:
		return "%s,%d,%d,%d,%d" % [_cr(b, d.hex), int(d.get("horse", false)), int(d.get("alive", false)), int(d.get("dog", false)), int(d.get("wreck", false))])
	bodies.sort()
	return "/".join([str(b.turn), b.side, str(b.phase), str(int(b.over)), b.winner if b.winner != "" else "-", str(int(b.assault_on)), ";".join(us),
		";".join(b.fires.map(func(f: Dictionary) -> String: return "%s,%d" % [_cr(b, f.hex), f.t])),
		";".join(Array(b.burnt).map(func(h: int) -> String: return _cr(b, h))), ";".join(hits), ";".join(gaps),
		";".join(Array(b.rubble).map(func(h: int) -> String: return _cr(b, h))),
		";".join(b.ladders.map(func(l: Dictionary) -> String: return _edge_name(b, l.edge) + l.side)), ";".join(bodies)])


static func _fnv(s: String) -> int:
	var h := 0x811c9dc5
	for byte in s.to_ascii_buffer():
		h = ((h ^ byte) * 0x01000193) & 0xffffffff
	return h
