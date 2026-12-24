extends SceneTree
## Headless test of the phone version: taps and drags its way through a game with several
## fingers at once.
##   godot --headless --path . -s tools/touch_test.gd -- --touch

var _ok := true
var _main: Node


func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	load("res://scripts/settings.gd").file = "user://test_settings.cfg"
	var profile = load("res://scripts/profile.gd")
	profile.file = "user://test_touch.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(profile.file))
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	await _wait(0.3)

	# --- Menus ---
	check("the phone menu opens", _is(_main.menu, "phone_menu") and _main.menu._home.visible)
	await _tap_button("Play together on Wi-Fi")
	check("play together", _main.menu._together.visible)
	await _tap_button("Host a game")
	check("setting up a game", _main.menu._setup.visible)
	_main.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check("Back goes back", _main.menu._together.visible)
	_main.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_main.menu._mode.select(0)
	_main.menu._update_mode_help()
	await _tap_button("Battle the bots")
	check("no Boss choice unless there's a boss", not _main.menu._boss_pick.get_parent().visible)
	_main.menu._bots.value = 6
	_main.menu._mode.select(0)
	_main.menu._update_mode_help()
	_main.menu._weather.select(0)
	await _tap_button("START")
	await _wait(0.3)
	check("a solo battle starts", _main.game != null and _main.game.solo and _main.game.pad != null)

	# --- Sailing and shooting ---
	var g = _main.game
	g.sim.round_t = 0.01
	await _wait(0.4)
	var me = g.sim.ships[g.my_id]
	me.pos = Vector2(1600, 300)      # out at sea, sailing east
	me.rot = 0.0
	for s in g.sim.ships.values():
		if s != me:
			s.pos = Vector2(400 + s.id * 60, 1600)
	me.hp = 100.0
	await _wait(0.3)
	var sz: Vector2 = g.hud.sheet()
	_touch(0, Vector2(150, sz.y - 120), true)
	await process_frame
	_drag(0, Vector2(150, sz.y - 60))         # push the stick down the screen
	await _wait(0.2)
	check("pushing the stick sets sail", g.sail == 2)
	_touch(1, _middle("fire_starboard"), true)  # a second finger, while still steering
	await _wait(0.3)
	check("two fingers: steering and firing", g.pad.steering() and g._fire[1] > 0 and g._fire[0] == 0)
	await _wait(1.6)
	check("the ship turns to face that way", absf(angle_difference(me.rot, PI * 0.5)) < 0.35)
	check("the guns went off", me.shots > 0)
	_touch(1, _middle("fire_starboard"), false)
	await process_frame
	check("letting go stops the guns only", not g.pad.holding("fire_starboard") and g.pad.steering())
	_touch(0, Vector2(150, sz.y - 60), false)
	await process_frame
	check("letting go of the stick straightens up", not g.pad.steering() and g._rudder() == 0.0)
	await _tap("sail_up")
	check("faster", g.sail == 3)
	await _tap("sail_down")
	await _tap("sail_down")
	check("slower", g.sail == 1)
	me.mines = 2
	await _wait(0.2)
	await _tap("keg")
	await _wait(0.2)
	check("a keg goes over the side", me.mines == 1)

	# --- Auto-fire ---
	var touch = load("res://scripts/touch.gd")
	var foe = g.sim.ships.values().filter(func(s): return s != me)[0]
	touch.auto_fire = true
	for i in 60:
		foe.alive = true
		foe.pos = me.pos + Vector2.from_angle(me.rot - PI * 0.5) * 130.0
		await process_frame
	check("auto-fire shoots the side with an enemy on it", g._fire[0] > 0)
	touch.auto_fire = false

	# --- The shop ---
	me.pos = g.sim.map.docks[0]
	me.speed = 0.0
	g.sail = 0
	me.gold = 500
	for i in 30:
		me.speed = 0.0
		await process_frame
	await _wait(0.3)
	if me.docked >= 0:
		var before: int = me.gold
		await _tap("buy1")
		await _wait(0.2)
		check("one tap buys one upgrade", me.up[1] == 1 and me.gold == before - 100)
	else:
		check("docked", false)

	# --- Stopping ---
	await _tap("scores")
	check("scores", g.hud.show_scores)
	_touch(0, Vector2(sz.x * 0.5, sz.y * 0.6), true)
	_touch(0, Vector2(sz.x * 0.5, sz.y * 0.6), false)
	await _wait(0.1)
	check("a tap closes them", not g.hud.show_scores)
	g.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	var t: float = g.sim.time
	await _wait(0.3)
	check("a phone call pauses the game", g.paused and g.sim.time == t)
	await _tap("resume")
	await _wait(0.2)
	check("carry on", not g.paused and g.sim.time > t)
	await _tap("menu")
	await _tap("leave")
	await _wait(0.3)
	check("leave", _main.menu != null and _main.game == null)

	# --- The campaign ---
	await _tap_button("Campaign: the story")
	await _wait(0.2)
	await _tap_button("SET SAIL")
	await _wait(0.3)
	check("the story opens", _is(_main.screen, "popup_book"))
	await _tap_button("Skip")
	await _wait(0.3)
	check("skip to the mission", _main.game != null and _main.game.mission != null)
	g = _main.game
	var first: int = g.get_instance_id()
	g.sim.round_t = 0.01
	g.sim.round_state = 2
	await _wait(1.6)
	await _tap("again")
	await _wait(0.3)
	check("try again", _main.game != null and _main.game.get_instance_id() != first)
	print("PASS" if _ok else "FAIL")
	quit(0 if _ok else 1)


func _is(node: Node, script: String) -> bool:
	return node != null and node.get_script().resource_path.ends_with(script + ".gd")


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


## Where a point on the HUD's sheet is on the actual screen.
func _screen(p: Vector2) -> Vector2:
	var hud = _main.game.hud
	return root.get_final_transform() * (hud.origin() + p * hud.scale_now())


func _middle(id: String) -> Vector2:
	if not _main.game.pad._buttons.has(id):
		check("there's a %s button" % id, false)
		return Vector2.ZERO
	return _main.game.pad._buttons[id].r.get_center()


func _touch(finger: int, p: Vector2, down: bool) -> void:
	_send(finger, _screen(p), down)


func _send(finger: int, at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = finger
	e.position = at
	e.pressed = down
	Input.parse_input_event(e)


func _drag(finger: int, p: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = finger
	e.position = _screen(p)
	Input.parse_input_event(e)


func _tap(id: String) -> void:
	var at := _screen(_middle(id))     # worked out once: the tap may close the game
	_send(0, at, true)
	await process_frame
	await process_frame
	_send(0, at, false)
	await process_frame
	await process_frame


func _tap_button(text: String) -> void:
	for b in root.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and b.text.begins_with(text):
			var at: Vector2 = root.get_final_transform() * b.get_global_rect().get_center()
			_send(0, at, true)
			await process_frame
			await process_frame
			_send(0, at, false)
			await process_frame
			await process_frame
			return
	check("there's a \"%s\" button" % text, false)


func check(what: String, good: bool) -> void:
	print("  ok  " if good else "FAILED: ", what)
	_ok = _ok and good
