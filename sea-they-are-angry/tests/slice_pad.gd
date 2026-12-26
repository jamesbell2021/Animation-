extends SceneTree
## The game from a gamepad and nothing else: the title, the story's page, the pause menu and
## the settings, a menu in the shed. A presses, B goes back.
## Run: godot --headless --path . --script res://tests/slice_pad.gd

var fails := 0
var passes := 0

func check(ok: bool, what: String) -> void:
	if ok:
		passes += 1
		print("PASS  ", what)
	else:
		fails += 1
		print("FAIL  ", what)

func _init() -> void:
	_go.call_deferred()

func _frames(n: int) -> void:
	for i in n:
		await process_frame

# A button on the pad, down and up. `device`: which pad.
func _press(b: JoyButton, device: int = 0) -> void:
	for down in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.device = device
		ev.button_index = b
		ev.pressed = down
		Input.parse_input_event(ev)
		await _frames(3)

func _on() -> String:
	var f := root.gui_get_focus_owner()
	return (f as Button).text if f is Button else ("" if f == null else f.get_class())

func _go() -> void:
	var splash := root.get_node_or_null("StudioSplash")
	if splash != null:
		splash.queue_free()
	var pl = root.get_node("Players")
	pl.wanted = 1
	pl.helpers = false
	change_scene_to_file("res://scenes/main.tscn")
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.get("player") != null and current_scene.player != null:
			break
	await _frames(20)
	root.get_node("Cycle").running = false
	current_scene.spawner.process_mode = Node.PROCESS_MODE_DISABLED

	# The title, over whatever's running.
	var title: CanvasLayer = load("res://scenes/ui/title.gd").new()
	root.add_child(title)
	await _frames(4)
	check(_on() == "Hold the Town", "the title opens on Hold the Town (%s)" % _on())
	for i in 4:
		await _press(JOY_BUTTON_DPAD_DOWN)
	check(_on() == "The Story", "the d-pad goes down the menu (%s)" % _on())
	await _press(JOY_BUTTON_A)
	check(title._story_box.visible and not title._main_box.visible, "A presses The Story, and its page opens")
	await _press(JOY_BUTTON_B)
	check(title._main_box.visible and not title._story_box.visible, "B goes back to the front page")
	await _press(JOY_BUTTON_DPAD_DOWN)
	var one := _on()
	await _press(JOY_BUTTON_A)
	check(title._fast_btn.has_focus() and _on() != one, "A on the number of players changes it (%s to %s)" % [one, _on()])
	# How fast they come: the slow tide till somebody asks for the other, and remembered.
	var game: GDScript = load("res://scenes/horde/horde.gd")
	var set_ = root.get_node("Settings")
	check(not game.frenzy and "tide" in title._pace_btn.text, "the slow tide, unless it's changed (%s)" % title._pace_btn.text)
	await _press(JOY_BUTTON_DPAD_DOWN)
	await _press(JOY_BUTTON_DPAD_RIGHT)
	check(title._pace_btn.has_focus() and game.frenzy and "frenzy" in title._pace_btn.text, "right on the pace makes it the frenzy (%s)" % title._pace_btn.text)
	set_.horde_frenzy = false
	set_._load()
	check(set_.horde_frenzy, "and it's remembered")
	await _press(JOY_BUTTON_A)
	check(not game.frenzy and not set_.horde_frenzy, "A puts it back")
	title.queue_free()
	await _frames(3)

	# Paused.
	await _press(JOY_BUTTON_START)
	check(paused and _on() == "Resume", "Start pauses, on Resume (%s)" % _on())
	for i in 3:
		await _press(JOY_BUTTON_DPAD_DOWN)
	await _press(JOY_BUTTON_A)
	check(_on() == "HSlider", "A opens the settings, on the volume (%s)" % _on())
	await _press(JOY_BUTTON_B)
	check(paused and _on() == "Resume", "B goes back from them to the pause menu, and no further (%s)" % _on())
	await _press(JOY_BUTTON_B)
	check(not paused, "and B again to the game")
	await _press(JOY_BUTTON_START)
	await _press(JOY_BUTTON_A)
	check(not paused, "A on Resume goes on too")

	# A menu in the game, opened by the same A that chooses in it.
	var p = current_scene.player
	var Menu = load("res://scenes/ui/choice_menu.gd")
	var did := [0]
	var rows := func() -> Array:
		return [{"text": "The first thing", "enabled": true, "do": func() -> bool:
			did[0] += 1
			return false}]
	var down := InputEventJoypadButton.new()
	down.button_index = JOY_BUTTON_A
	down.pressed = true
	Input.parse_input_event(down)
	await process_frame
	var menu = Menu.open(p, "A test", rows)
	await _frames(4)
	var up := down.duplicate() as InputEventJoypadButton
	up.pressed = false
	Input.parse_input_event(up)
	await _frames(4)
	check(did[0] == 0 and is_instance_valid(menu), "letting go of the A that opened a menu chooses nothing in it")
	await _press(JOY_BUTTON_A)
	check(did[0] == 1, "pressing it again does")
	menu = Menu.open(p, "A test", rows)
	await _frames(4)
	await _press(JOY_BUTTON_B)
	check(did[0] == 1 and not is_instance_valid(menu) and not p.in_menu, "B leaves it")
	print("%d passed, %d failed" % [passes, fails])
	quit(1 if fails > 0 else 0)
