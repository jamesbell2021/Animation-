extends SceneTree
## Starting the game: the empty first scene opens the rock (scenes/boot.gd); the window's
## the same near-black, with "Loading" on it, from the moment it opens; every place that
## puts up the loading line takes it down again; and what's made once for a build and only
## read when it's played (scenes/util/baked.gd) does come out the same every time.
##   godot --headless --path . --script res://tests/slice_start.gd

var fails := 0

func check(c: bool, w: String) -> void:
	print(("PASS  " if c else "FAIL  ") + w)
	if not c:
		fails += 1

func _init() -> void:
	_go.call_deferred()

func _open(path: String, gets_to: String) -> Node:
	root.get_node("Run").enter_harbour = gets_to.contains("harbour")
	change_scene_to_file(path)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == gets_to and current_scene.get("wildlife") != null:
			for k in 3:
				await process_frame
			return current_scene
	return null

func _go() -> void:
	const ROCK := "res://scenes/main.tscn"
	const TOWN := "res://scenes/harbour.tscn"
	var loading: GDScript = load("res://scenes/ui/loading.gd")
	var baked: GDScript = load("res://scenes/util/baked.gd")
	var bake: GDScript = load("res://tools/bake.gd")

	# ---- the window ----
	var dark: Color = loading.DARK
	check(ProjectSettings.get_setting("application/boot_splash/bg_color") == dark, "the window opens near-black")
	check(ProjectSettings.get_setting("rendering/environment/defaults/default_clear_color") == dark, "and stays so with nothing drawn on it")
	var pic := Image.load_from_file(ProjectSettings.get_setting("application/boot_splash/image"))
	check(pic != null and pic.get_size() == Vector2i(1600, 900), "there's a picture for it to open with")
	check(absf(pic.get_pixel(4, 4).r - dark.r) < 0.01 and absf(pic.get_pixel(4, 4).b - dark.b) < 0.01, "of the same near-black")
	var line := pic.get_pixel(800, 451)
	check(line.r > dark.r + 0.08 and pic.get_pixel(800 - loading.WIDE / 2 - 4, 451).r < dark.r + 0.01, "with the line where the loading line goes")

	# ---- the first scene ----
	var first := String(ProjectSettings.get_setting("application/run/main_scene"))
	baked.baking = true
	var g := await _open(first, ROCK)
	check(g != null and root.get_node("Run").active, "%s opens the rock" % first.get_file())
	check(not loading._canvas.is_valid(), "with no window there's no loading line")

	# ---- begun, and done ----
	for path: String in ["res://scenes/main.gd", "res://scenes/harbour/harbour.gd", "res://scenes/horde/horde.gd", "res://scenes/fishing/fishing_day.gd", "res://scenes/escape/escape.gd"]:
		var text := FileAccess.get_file_as_string(path)
		# (The rock twice: when it's opened, and when it's played from the title.)
		var times := 2 if path.ends_with("main.gd") else 1
		check(text.count("Loading.begin(") == times and text.count("Loading.done(") == times and text.find("Loading.begin(") < text.find("Loading.done(") and text.rfind("Loading.begin(") < text.rfind("Loading.done("), "%s puts the line up and takes it down" % path.get_file())

	# (Told how to draw it on Low, the card hasn't been told how on High.)
	var place := Node.new()
	place.scene_file_path = "res://scenes/main.tscn"
	var kept: int = root.get_node("Settings").quality
	var ways := {}
	for q in 3:
		root.get_node("Settings").quality = q
		ways[Loading._as_seen(place, false)] = true
		ways[Loading._as_seen(place, true)] = true
	root.get_node("Settings").quality = kept
	place.free()
	check(ways.size() == 6, "a place is gone through again when the graphics are set to something else")

	# (Whoever closes the window meanwhile has closed the game. With the other call for this,
	# on Windows, the window went and the game played on without one.)
	var line_by := FileAccess.get_file_as_string("res://scenes/ui/loading.gd")
	check(line_by.contains("\tDisplayServer.process_events()\n") and not line_by.contains("DisplayServer.force_process_and_drop_events()"), "the window can be closed while it loads")

	# ---- the same every time ----
	await _open(TOWN, TOWN)
	var once: Dictionary = baked.made.duplicate()
	check(once.has("ground_rock") and once.has("ground_harbour") and once.has("grass"), "%d things to keep for a build" % once.size())
	baked.made.clear()
	# (These are remembered from one place to the next.)
	load("res://scenes/util/shadow_body.gd")._shapes.clear()
	await _open(ROCK, ROCK)
	await _open(TOWN, TOWN)
	var other: Array = once.keys().filter(func(k: String) -> bool: return not baked.made.has(k) or not bake._same(once[k], baked.made[k]))
	check(baked.made.size() == once.size() and other.is_empty(), "and they come out the same the next time%s" % ("" if other.is_empty() else ": not %s" % ", ".join(other)))
	baked.baking = false
	baked.made.clear()
	var audio: Node = root.get_node("Audio")
	var sounds: Dictionary = audio.made_sounds()
	other = sounds.keys().filter(func(k: String) -> bool: return audio._to_pcm(audio.call(audio.SOUNDS[k][0])) != sounds[k])
	check(sounds.size() > 100 and other.is_empty(), "nor do the %d sounds differ from one making to the next%s" % [sounds.size(), "" if other.is_empty() else ": but %s" % ", ".join(other)])
	print("ALL PASS" if fails == 0 else "FAILED: %d" % fails)
	quit(1 if fails > 0 else 0)
