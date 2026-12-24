extends Node
## Plays a few actions with a real pointer, real keys and real fingers, through the real camera.
##   godot --headless --path . res://tests/input_test.tscn -- --no-splash

var game: Game
var bad := 0


func _ready() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	Settings.values.pace = 200.0
	Settings.values.auto_end = true
	game.start_battle("pool", {"red": "human", "blue": "human"}, 3)
	await _until_ready()
	while game.battle.phase != Battle.MOVE:
		game.end_step()
		await _until_ready()

	# Click a figure, click a hex: it should go there, and U should bring it back.
	var u: Unit = game.battle.units.filter(func(x: Unit) -> bool: return x.name == "Geoffrey")[0]
	game.rig.look(game.table.at(u.hex))
	game.rig.distance = 20
	game.rig.snap()
	await _frames(3)
	await _click(_over(u))
	_check(game.selected == u, "clicking a figure picks it up")
	var home := u.hex
	var goal := _some_target()
	await _click(game._to_screen(game.table.at(goal)))
	await _until_ready()
	_check(u.hex == goal, "clicking a hex moves it there")
	await _key(KEY_U)
	_check(u.hex == home and game.selected == u, "U takes the move back")
	_check(game.table.figures[u.id].position.distance_to(game.table.at(home)) < 0.01, "and puts the figure back")

	# Right click puts it down, Tab picks up another.
	await _click(game._to_screen(game.table.at(home)), MOUSE_BUTTON_RIGHT)
	_check(game.selected == null, "right click puts it down")
	await _key(KEY_TAB)
	_check(game.selected != null, "Tab picks up the next figure")
	await _key(KEY_ESCAPE)
	_check(game.selected == null and game.menus.page == "", "Esc puts it down first")
	await _key(KEY_ESCAPE)
	_check(game.menus.page == "pause", "Esc again opens the menu")
	await _key(KEY_ESCAPE)
	_check(game.menus.page == "", "and closes it")

	# Dragging slides the table and must not count as a click.
	var was := game.rig.target
	var p := _over(u)
	await _button(p, MOUSE_BUTTON_LEFT, true)
	for i in 10:
		p += Vector2(9, 4)
		_send_motion(p, Vector2(9, 4))
	await _button(p, MOUSE_BUTTON_LEFT, false)
	_check(game.rig.target.distance_to(was) > 0.5 and game.selected == null, "dragging slides the view without picking anything up")
	var d := game.rig.distance
	await _button(p, MOUSE_BUTTON_WHEEL_UP, true)
	_check(game.rig.distance < d, "the wheel leans in")

	# A finger: tap to pick up, tap a hex to see, tap again to go.
	game.rig.look(game.table.at(u.hex))
	game.rig.distance = 20
	game.rig.snap()
	await _frames(3)
	await _tap(_over(u))
	_check(game.selected == u, "a tap picks a figure up")
	goal = _some_target()
	await _tap(game._to_screen(game.table.at(goal)))
	_check(u.hex == home and game._armed == goal, "the first tap only shows the move")
	await _tap(game._to_screen(game.table.at(goal)))
	await _until_ready()
	_check(u.hex == goal, "the second tap makes it")

	# A finger on a button must press the button and nothing under it.
	var step := game.battle.phase
	var end: Button = game.hud._buttons.end
	for down: bool in [true, false]:
		var e := InputEventScreenTouch.new()
		e.position = get_viewport().get_screen_transform() * end.get_global_rect().get_center()
		e.pressed = down
		Input.parse_input_event(e)
		await _frames(2)
		_check(game._touches.is_empty(), "the board doesn't feel a finger on a button")
	await _until_ready()
	_check(game.battle.phase != step, "and the button does")

	# Ending the step by key, all the way round to Blue and back.
	for i in 12:
		if game.battle.turn == 2:
			break
		await _key(KEY_ENTER)
		await _until_ready()
	_check(game.battle.turn == 2 and game.battle.side == "red", "Enter walks through both sides' steps")

	# Save, leave, come back.
	var before := JSON.stringify(game.battle.to_dict())
	game.save()
	game.go_to_title()
	await _frames(20)
	_check(game.menus.has_save, "the title offers the saved battle")
	game.carry_on()
	await _until_ready()
	_check(JSON.stringify(game.battle.to_dict()) == before, "and it carries on exactly where it was")
	print("PASS" if bad == 0 else "FAIL")
	DirAccess.remove_absolute(Game.SAVE)
	get_tree().quit(mini(bad, 1))


func _check(ok: bool, what: String) -> void:
	print("  ok   " if ok else "  BAD  ", what)
	bad += int(not ok)


func _over(u: Unit) -> Vector2:
	return game._to_screen(game.table.at(u.hex) + Vector3(0, 0.9, 0))


## A reachable hex a few steps off with nobody standing in front of it.
func _some_target() -> int:
	for h: int in game.targets:
		if game.targets[h].cost >= 3:
			var s := game._to_screen(game.table.at(h))
			var v := s / game.size * Vector2(game.view.size)
			var got := game.table.pick(game.rig.camera.project_ray_origin(v), game.rig.camera.project_ray_normal(v))
			if got.hex == h and got.figure == null and get_viewport().get_visible_rect().grow(-140).has_point(s):
				return h
	return -1


func _until_ready() -> void:
	await get_tree().process_frame
	while game.state != Game.READY:
		await get_tree().process_frame


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _button(p: Vector2, b: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = b
	e.pressed = down
	e.position = p
	e.global_position = p
	get_viewport().push_input(e, true)
	await _frames(1)


func _send_motion(p: Vector2, by: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	e.relative = by
	get_viewport().push_input(e, true)


func _click(p: Vector2, b := MOUSE_BUTTON_LEFT) -> void:
	_send_motion(p, Vector2.ZERO)
	await _button(p, b, true)
	await _button(p, b, false)


func _tap(p: Vector2) -> void:
	for down: bool in [true, false]:
		var e := InputEventScreenTouch.new()
		e.position = p
		e.pressed = down
		get_viewport().push_input(e, true)
		await _frames(1)


func _key(k: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = true
	get_viewport().push_input(e, true)
	await _frames(2)
