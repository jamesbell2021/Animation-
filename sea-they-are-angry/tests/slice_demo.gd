extends SceneTree
## The demo (autoload/demo.gd): eight minutes of play in all, and then it locks. None of it
## is in the full game. Playing's counted, in Hold the Town and in the story; the title, a
## pause, a page of the log and the end of a game aren't. Starting again gives none of it
## back, it says when it's nearly gone, and when it has gone there's one page and no way past it.
##   godot --headless --path . --script res://tests/slice_demo.gd

const TOWN := "res://scenes/harbour.tscn"
var fails := 0
var demo: Node
## The demo's clock (ms), turned by hand.
var now := 0

func check(c: bool, w: String) -> void:
	print(("PASS  " if c else "FAIL  ") + w)
	if not c:
		fails += 1

func _init() -> void:
	_go.call_deferred()

func _frames(n: int) -> void:
	for i in n:
		await process_frame

## So many half seconds, one to a frame; and how many seconds of the demo they took.
func _halves(n: int) -> float:
	var had: float = demo.left()
	for i in n:
		now += 500
		await process_frame
	return had - demo.left()

func _at(path: String, ready: Callable) -> Node:
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == path and ready.call(current_scene):
			await _frames(3)
			return current_scene
	return null

func _words(n: Node) -> String:
	var out := ""
	for c in n.find_children("*", "Control", true, false):
		if c is Label or c is Button:
			out += String(c.text) + "\n"
	return out

func _title() -> Node:
	var t: Node = load("res://scenes/ui/title.gd").new()
	root.add_child(t)
	return t

func _shut(t: Node) -> Array:
	var out := []
	for b: Button in t.find_children("*", "Button", true, false):
		if b.disabled:
			out.append(b.text.get_slice("  ", 0))
	out.sort()
	return out

func _file() -> float:
	var d = JSON.parse_string(FileAccess.get_file_as_string(demo.PATH))
	return float(d["used"]) if d is Dictionary else -1.0

func _go() -> void:
	await process_frame
	demo = root.get_node("Demo")
	if FileAccess.file_exists(demo.PATH):
		DirAccess.remove_absolute(demo.PATH)
	var run: Node = root.get_node("Run")
	var horde: GDScript = load("res://scenes/horde/horde.gd")

	# ---- the full game has none of it ----
	check(not demo.on and not demo.is_processing() and not demo.over(), "the full game isn't a demo")
	var t := _title()
	check(_shut(t).is_empty() and not _words(t).to_lower().contains("demo"), "nothing on its title is shut, or says demo")
	t.free()
	var presets := ConfigFile.new()
	presets.load("res://export_presets.cfg")
	var made := []
	for s in presets.get_sections():
		if presets.has_section_key(s, "custom_features") and String(presets.get_value(s, "custom_features")).contains("demo"):
			made.append(presets.get_value(s, "name"))
	check(made == ["Windows Demo"], "one build is the demo: %s" % [made])

	# ---- the title ----
	demo.clock = func() -> int: return now
	demo.switch_on()
	check(is_equal_approx(demo.left(), 480.0), "eight minutes to begin with")
	t = _title()
	check(_words(t).contains("The demo: 8 minutes of play in all."), "the title says so")
	var shut := _shut(t)
	check(shut == ["An Evening's Fishing", "Play on a network", "Play on the LAN", "Start on the Rock"], "what's in the full game only is there, and shut: %s" % ", ".join(shut))
	var used: float = await _halves(6)
	check(used == 0.0, "the title doesn't use any of it")
	t.free()

	# ---- Hold the Town ----
	horde.quick = true
	horde.start(self, 1)
	var g := await _at(horde.SCENE, func(n: Node) -> bool: return n.hordehud != null)
	check(g != null, "Hold the Town opens")
	g.pilot = func(_g: Node, _f: Node) -> Dictionary: return load("res://scenes/horde/horde_input.gd").blank()
	used = await _halves(4)
	check(demo._note.visible and demo._note.text.begins_with("The demo: 8 minutes"), "it says how much there is as play begins (%s)" % demo._note.text)
	used += await _halves(8)
	check(absf(used - 6.0) < 0.01, "six seconds of it use six (%.2f)" % used)
	check(not demo._note.visible, "and then lets them play")
	check(absf(_file() - demo._used) < demo.EVERY, "and writes it down as it goes")
	paused = true
	used = await _halves(12)
	check(used == 0.0, "none while it's paused")
	check(absf(_file() - demo._used) < 0.01, "and by then it's all written down")
	paused = false
	var had: float = demo.left()
	now += 30000
	await process_frame
	check(absf(had - demo.left() - 1.0) < 0.01, "a frame that takes half a minute counts as a second")
	g._finish(true)
	await process_frame
	used = await _halves(6)
	check(used == 0.0, "none once the game's over")

	# ---- the story ----
	run.enter_harbour = true
	change_scene_to_file(TOWN)
	g = await _at(TOWN, func(_n: Node) -> bool: return run.active)
	check(g != null, "Kirkhaven opens")
	used = await _halves(8)
	check(absf(used - 4.0) < 0.01, "four seconds there use four (%.2f)" % used)
	var page := Node.new()
	page.add_to_group("hush")
	g.add_child(page)
	used = await _halves(6)
	check(used == 0.0, "none while a page of the log is up")
	page.free()

	# ---- begun again ----
	await _halves(3)
	demo._write()
	had = demo.left()
	demo._used = 0.0
	demo.switch_on()
	check(absf(demo.left() - had) < 0.01 and had < 470.0, "starting again gives none of it back (%.1f s left)" % demo.left())
	DirAccess.remove_absolute(demo.PATH)
	await _halves(12)
	check(_file() > 480.0 - had, "nor does losing the file while it's being played")

	# ---- nearly gone ----
	for w: Array in [[121.0, "2 minutes left"], [61.0, "a minute left"], [10.4, "ends in 10"], [3.3, "ends in 3"]]:
		demo._used = 480.0 - float(w[0])
		demo._note.visible = false
		await _halves(3 if float(w[0]) > 11.0 else 1)
		check(demo._note.visible and demo._note.text.contains(w[1]), "with %d seconds left it says \"%s\"" % [int(w[0]), demo._note.text])

	# ---- gone ----
	demo._used = 479.7
	now += 500
	g = await _at(demo.END, func(_n: Node) -> bool: return true)
	check(g != null and not run.active and not paused, "then it's the last page, and nothing's being played")
	check(not demo._note.visible, "with no note left over it")
	check(g.buttons.all(func(b: Button) -> bool: return b.disabled), "its buttons wait a moment")
	for i in 12:
		# (Still firing, five times a second.)
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = i % 2 == 0
		Input.parse_input_event(click)
		await create_timer(0.2).timeout
	check(g._t > g.RISE and g.buttons.all(func(b: Button) -> bool: return b.disabled), "and for whoever's still firing")
	await create_timer(1.2).timeout
	check(g.buttons.all(func(b: Button) -> bool: return not b.disabled) and g.buttons[0].has_focus(), "and then they work")
	check(g.buttons.map(func(b: Button) -> String: return b.text) == ["Get the full game", "Quit"] and demo.PAGE.begins_with("https://"), "the full game, or the way out")
	var says := _words(g)
	check(says.contains("That's the demo.") and says.contains("Search for Sea They Are Angry on itch.io."), "it says what it was, and where the rest is")
	check(not says.to_lower().contains("free") and not says.contains("£") and not says.contains("$"), "and nothing of a price")
	for key: String in ["pause", "ui_cancel"]:
		var ev := InputEventAction.new()
		ev.action = key
		ev.pressed = true
		Input.parse_input_event(ev)
		await _frames(3)
	check(current_scene == g and not paused, "Esc doesn't get past it")

	# ---- and stays gone ----
	demo._used = 0.0
	demo.switch_on()
	check(demo.over(), "started again, there's still none left")
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await _frames(2)
	g = await _at(demo.END, func(_n: Node) -> bool: return true)
	check(g != null and not run.active, "and the game opens on that page, not on the rock")
	print("ALL PASS" if fails == 0 else "FAILED: %d" % fails)
	quit(1 if fails > 0 else 0)
