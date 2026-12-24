extends Node
## Whole battles, computer against computer, through the real game and its animations at high
## speed. Afterwards every figure on the table must be exactly where the rules say it is.
##   godot --headless --path . res://tests/playthrough.tscn -- --no-splash --play=tax,siege --turns=99

var game: Game


func _ready() -> void:
	var names := PackedStringArray()
	var turns := 99
	var bad := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--play="):
			names = a.substr(7).split(",")
		if a.begins_with("--turns="):
			turns = int(a.substr(8))
	game = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	Settings.values.pace = 400.0
	var kinds := {}
	game.playback.acting.connect(func(k: String) -> void: kinds[k] = true)
	for id in names:
		var clock := Time.get_ticks_msec()
		kinds.clear()
		game.start_battle(id, {"red": "computer", "blue": "computer"}, 11)
		while game.state != Game.OVER and game.battle.turn <= turns:
			await get_tree().process_frame
			bad += _check_bounds()
		while game.playback.now != "":
			await get_tree().process_frame
		var wrong := _compare()
		bad += wrong
		var seen := kinds.keys()
		seen.sort()
		print("%s %s: %s on turn %d, %d fallen, %.0f s. Saw %s" % ["ok  " if wrong == 0 else "BAD ", id, game.battle.winner if game.battle.winner else "no winner yet", game.battle.turn,
			game.battle.dead.size(), (Time.get_ticks_msec() - clock) / 1000.0, " ".join(PackedStringArray(seen))])
	print("PASS" if bad == 0 else "FAIL")
	get_tree().quit(mini(bad, 1))


func _compare() -> int:
	var wrong := 0
	for u in game.battle.units:
		var f: LeadFigure = game.table.figures[u.id]
		if f.visible != u.alive:
			print("  %s visible %s, alive %s" % [u.name, f.visible, u.alive])
			wrong += 1
		elif u.alive and f.position.distance_to(game.table.at(u.hex)) > 0.01:
			print("  %s stands in the wrong place" % u.name)
			wrong += 1
		elif u.alive and (f.is_stunned() != u.stunned or f.busy):
			print("  %s stunned or busy when it shouldn't be" % u.name)
			wrong += 1
	var bodies := game.battle.dead.filter(func(d: Dictionary) -> bool: return not d.get("alive", false)).size()
	if game.table._fallen.size() != bodies:
		print("  %d bodies shown, %d in the rules" % [game.table._fallen.size(), bodies])
		wrong += 1
	if game.table._ladders.size() != game.battle.ladders.size() or game.table.effects.fires.size() != game.battle.fires.size():
		print("  ladders or fires don't match")
		wrong += 1
	return wrong


func _check_bounds() -> int:
	return int(game.table.effects._n > Effects.MAX or not game.rig.target.is_finite())
