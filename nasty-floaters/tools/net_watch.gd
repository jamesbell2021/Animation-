extends SceneTree
## Runs the real game and prints a line whenever something changes, for tools/dropout_test.sh.
## On the host: who is sailing which ship, and what they're worth ("SHIPS Ann#2=1000 Ben#3=1000").
## A ship that's being minded by its first mate isn't listed. For a player: "IN #2", "WAITING" when the
## host has gone quiet, or "MENU" and why.
##   godot --headless --path . -s tools/net_watch.gd -- --host ...  or  --join=IP --name=NAME
## The host leaves the game when the file given with --leave-when=FILE turns up.

const NEST_EGG := 700        # given to every player at the start, so there's something to lose

var _main: Node
var _last := ""
var _given := {}


func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	var leave_when := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--leave-when="):
			leave_when = a.substr(13)
	while true:
		await create_timer(0.1).timeout
		var now := _ships() if _main.game and _main.game.is_host else _player()
		if now != _last:
			_last = now
			print("%6.1f %s" % [Time.get_ticks_msec() / 1000.0, now])
		if leave_when != "" and _main.game and FileAccess.file_exists(leave_when):
			_main.game.leave()


func _ships() -> String:
	var out := "SHIPS"
	for s in _main.game.sim.ships.values():
		if s.peer <= 1 or s.bot != null:
			continue
		if _main.game.sim.round_state == 2 and not _given.has(s.who):
			_given[s.who] = true
			s.gold += NEST_EGG
			s.up[0] = 2
			s.spent += 300
		out += " %s#%d=%d" % [s.name, s.id, s.worth()]
	return out


func _player() -> String:
	if _main.game:
		var net := root.get_node("Net")
		return "WAITING" if net.silence > 2.0 or net.rejoining else "IN #%d" % _main.game.my_id
	var why := ""
	if _main.menu:
		for l in _main.menu.find_children("*", "Label", true, false):
			if l.text.begins_with("The host closed") or l.text.begins_with("Lost touch"):
				why = " " + l.text
	return "MENU" + why
