extends SceneTree
## Headless test: goes through the single-player screens the way a player does, by pressing keys.
##   godot --headless --path . -s tools/flow_test.gd

var _ok := true
var _main: Node


func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	load("res://scripts/settings.gd").file = "user://test_settings.cfg"
	var profile = load("res://scripts/profile.gd")
	profile.file = "user://test_flow.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(profile.file))
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	await _wait(0.2)
	check("starts on the menu", _main.menu != null)
	_main.menu.campaign_requested.emit("Flow", 3)
	await _wait(0.2)
	check("campaign screen opens", _on("campaign_screen"))
	await _key(KEY_ENTER)     # SET SAIL has the focus
	await _wait(0.2)
	check("the story plays first", _on("popup_book"))
	var pages: int = _main.screen.pages.size()
	for i in 60:
		if not _on("popup_book"):
			break
		await _key(KEY_SPACE)
		await _wait(0.15)
	check("reading %d pages leads to the mission" % pages, _main.game != null and _main.game.mission != null)
	var g = _main.game
	await _wait(0.3)
	await _key(KEY_ESCAPE)
	var t: float = g.sim.time
	await _wait(0.4)
	check("ESC pauses", g.paused and g.sim.time == t)
	await _key(KEY_ESCAPE)
	await _wait(0.3)
	check("ESC carries on", not g.paused and g.sim.time > t)
	await _key(KEY_ESCAPE)
	await _key(KEY_R)
	await _wait(0.2)
	check("R restarts", _main.game != null and _main.game != g and not _main.game.paused)

	# Win it: hurry the clock along and sink whatever turns up.
	g = _main.game
	for i in 60 * 200:
		if g.sim.round_state == 3:
			break
		g.sim.tick(1.0 / 60.0)
		for s in g.sim.ships.values():
			if s.side == 1 and s.alive:
				s.shield_t = 0.0
				g.sim.damage(s, 9999.0, g.my_id, false)
	await _wait(0.2)
	check("sinking three wins", g.view.results.get("won", false))
	check("gold and stars are paid", profile.gold > 0 and profile.star_count("1_first_blood") == 3)
	await _key(KEY_ENTER)
	check("results can't be skipped by accident", _main.game == g)
	await _wait(1.2)
	await _key(KEY_ENTER)
	await _wait(0.2)
	check("back at the campaign with mission 2 chosen", _on("campaign_screen") and _main.screen.selected == 1)
	await _key(KEY_ENTER)
	await _wait(0.2)
	check("mission 2's story", _on("popup_book"))
	await _key(KEY_ESCAPE)
	await _wait(0.2)
	check("ESC skips the story", _main.game != null)
	g = _main.game
	g.sim.round_t = 0.01     # out of time
	g.sim.round_state = 2
	await _wait(1.5)
	check("running out of time loses", not g.view.results.get("won", true) and g.view.results.get("why", "") == "Out of time.")
	await _key(KEY_ESCAPE)
	await _wait(0.2)
	await _key(KEY_ESCAPE)
	await _wait(0.2)
	check("ESC, ESC gets back to the menu", _main.menu != null and _main.game == null and _main.screen == null)
	_main.menu._host(false, true)
	await _wait(0.4)
	check("a solo battle starts without the network", _main.game != null and _main.game.solo and root.get_node("Net").mode == 0)
	print("PASS" if _ok else "FAIL")
	quit(0 if _ok else 1)


func _on(script: String) -> bool:
	return _main.screen != null and _main.screen.get_script().resource_path.ends_with(script + ".gd")


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _key(k: int) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k as Key
		e.physical_keycode = k as Key
		e.pressed = down
		Input.parse_input_event(e)
		await process_frame
		await process_frame


func check(what: String, good: bool) -> void:
	print("  ok  " if good else "FAILED: ", what)
	_ok = _ok and good
