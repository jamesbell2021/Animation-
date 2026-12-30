extends SceneTree
# Run: godot --headless --path sea-they-are-angry --script res://tests/slice_settings.gd
# The settings: volumes, graphics quality and render scale, keeper one's keys (changed,
# swapped, saved, put back, named in the game's text), the menu's rebinding, and a pad
# for keeper one when they play alone.

var fails := 0

func check(c: bool, w: String) -> void:
	print(("PASS  " if c else "FAIL  ") + w)
	if not c:
		fails += 1

func _init() -> void:
	_go.call_deferred()

func _wait(frames: int) -> void:
	for i in frames:
		await physics_frame

func _has_key(action: String, key: Key) -> bool:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey and ev.keycode == key:
			return true
	return false

func _has_pad(action: String) -> bool:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventJoypadButton or ev is InputEventJoypadMotion:
			return true
	return false

func _key(k: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.pressed = true
	Input.parse_input_event(ev)

func _go() -> void:
	if FileAccess.file_exists("user://run.json"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://run.json"))
	var St = root.get_node("Settings")
	var Inp = root.get_node("InputSetup")
	var pl = root.get_node("Players")
	St.reset_controls()

	# Keys.
	check(St.key_name("interact") == "F" and St.key_name("attack") == "Left mouse", "defaults: F to use, left mouse to swing")
	check(St.key_name("cam_left") == "Q" and St.key_name("cam_right") == "E" and St.key_name("beam_mode") == "B" and St.key_name("use_dirty") == "G", "Q and E turn the camera; the beam is on B, dirty fuel on G")
	check(St.keys_in("[E] Repair the fence") == "[F] Repair the fence" and St.keys_in("[Q] switch") == "[B] switch", "the hints name the keys as they are")
	St.rebind("interact", "key:%d" % KEY_T)
	check(_has_key("interact", KEY_T) and not _has_key("interact", KEY_F), "use moved to T: on T, off F")
	check(St.keys_in("[E] Repair the fence") == "[T] Repair the fence", "hints name the new key")
	St.rebind("interact", "key:%d" % KEY_R)
	check(_has_key("interact", KEY_R) and _has_key("operate", KEY_T) and not _has_key("operate", KEY_R), "use onto the lamp's R: the lamp takes T (they swap)")
	St.rebind("weapon_next", "key:%d" % KEY_V)
	var wheel := false
	for ev in InputMap.action_get_events("weapon_next"):
		wheel = wheel or ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_WHEEL_DOWN
	check(_has_key("weapon_next", KEY_V) and not _has_key("weapon_next", KEY_TAB) and wheel, "next weapon onto V keeps the wheel too")
	St.save()
	var fresh = load("res://autoload/settings.gd").new()
	fresh._defaults = St._defaults.duplicate()
	fresh._load()
	check(fresh.binds.get("interact", "") == "key:%d" % KEY_R and fresh.binds.get("operate", "") == "key:%d" % KEY_T, "the keys are saved and read back")
	fresh.free()
	St.reset_controls()
	check(_has_key("interact", KEY_F) and _has_key("operate", KEY_R) and _has_key("weapon_next", KEY_TAB) and St.binds.is_empty(), "put back: F, R and Tab again")

	# Sound.
	St.set_volume("Music", 0.5)
	var db := AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music"))
	check(absf(db - linear_to_db(0.5)) < 0.05, "music at half: %.1f dB" % db)
	St.set_volume("SFX", 0.0)
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")), "sounds at nothing: muted")
	St.set_volume("SFX", 1.0)
	St.set_volume("Ambience", 0.0)
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index("Ambience")) and not AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")), "the sea and the birds have a slider of their own")
	St.set_volume("Ambience", 1.0)
	var au := root.get_node("Audio")
	au.ambient_sfx("gull_call", Vector3.ZERO)
	au.sfx("hammer", Vector3.ZERO)
	var buses: Array = au._pool3d.filter(func(p) -> bool: return p.playing or p.stream != null).map(func(p) -> String: return "%s" % p.bus)
	check(buses.has("Ambience") and buses.has("SFX"), "a gull is on it, a hammer isn't")
	var page = load("res://scenes/ui/settings_menu.gd").new()
	root.add_child(page)
	check(page.find_children("*", "HSlider", true, false).size() == St.VOLUMES.size(), "the settings screen has a slider for each (%d)" % St.VOLUMES.size())
	page.queue_free()
	St.set_volume("Music", 0.8)

	# The game: graphics on the real sky and sun, a pad for keeper one.
	pl.wanted = 1
	pl.helpers = false
	change_scene_to_file("res://scenes/main.tscn")
	for i in 600:
		if current_scene != null and current_scene.get("player") != null and current_scene.player != null:
			break
		await process_frame
	await _wait(3)
	var main = current_scene
	root.get_node("Cycle").running = false
	check(St.env == main._env and St.sun == main._sun, "main hands its sky and sun to the settings")
	St.quality = 0
	St.scale_idx = 0
	St.apply_graphics()
	check(not main._env.ssao_enabled and not main._env.ssr_enabled and main._sun.directional_shadow_max_distance < 50.0, "low: no ambient shadows or reflections, short sun shadows")
	check(Look.raised == 0, "and the stones lie flat")
	check(is_equal_approx(root.scaling_3d_scale, 0.5) and root.scaling_3d_mode == Viewport.SCALING_3D_MODE_FSR, "half render scale, sharpened")
	var views := get_nodes_in_group("game_views")
	check(views.size() > 0 and is_equal_approx((views[0] as Viewport).scaling_3d_scale, 0.5), "the split-screen views follow")
	St.quality = 2
	St.scale_idx = St.SCALES.size() - 1
	St.apply_graphics()
	check(main._env.ssao_enabled and main._env.ssr_enabled and is_equal_approx(root.scaling_3d_scale, 1.0), "high, full scale: all back on")
	check(Look.raised == 2, "and they stand up, and shade each other")

	# How bright the world is, and the picture off a video tape, from their rows in the menu.
	var rows = load("res://scenes/ui/settings_menu.gd").new()
	root.add_child(rows)
	await _wait(2)
	var row: Button = null
	var light: Button = null
	for b: Button in rows.find_children("*", "Button", true, false):
		if b.text.begins_with("Picture"):
			row = b
		if b.text.begins_with("Brightness"):
			light = b
	var as_it_was: float = main._env.tonemap_exposure
	light.pressed.emit()
	check(light.text.contains("125%") and is_equal_approx(main._env.tonemap_exposure, as_it_was * 1.25), "a press of Brightness, and the world's lighter (%s, %.2f from %.2f)" % [light.text, main._env.tonemap_exposure, as_it_was])
	St.save()
	var kept := ConfigFile.new()
	check(kept.load("user://settings.cfg") == OK and int(kept.get_value("display", "bright", -1)) == St.bright_idx, "and it's kept")
	St.bright_idx = 2
	St.apply_bright()
	check(is_equal_approx(main._env.tonemap_exposure, as_it_was), "and back")
	check(row != null and row.text.contains("Clean") and St.get_node_or_null("Tape") == null, "the picture's clean until it's asked for (%s)" % (row.text if row != null else "no such row"))
	# (Everything that's played goes out by one way, that a tape can be put on.)
	var way := AudioServer.get_bus_index("Tape")
	var by_it: Array = ["Music", "SFX", "Ambience"].filter(func(b: String) -> bool:
		var i := AudioServer.get_bus_index(b)
		return AudioServer.get_bus_send(i) == &"Tape" and i > way)
	check(way > 0 and AudioServer.get_bus_send(way) == &"Master" and by_it.size() == 3 and AudioServer.get_bus_effect_count(way) == 0, "and so is the sound: it all goes by the tape's way out, with nothing on it")
	row.pressed.emit()
	var tape = St.get_node_or_null("Tape")
	check(St.tape == 1 and tape != null and not tape.worn and row.text.contains("VHS"), "one press: %s" % row.text)
	await process_frame
	await process_frame
	var heard = tape._sound
	check(AudioServer.get_bus_effect_count(way) >= 5 and heard._machine.playing and heard._machine.stream == au.stream("tape_in"), "the sound's off it too (%d things done to it), and in it goes with a clunk" % AudioServer.get_bus_effect_count(way))
	var quiet: float = heard._hiss.volume_db
	for i in 20:
		heard.step(0.1, 0.0, 0.0, false)
	var good := {"top": heard._low.cutoff_hz, "foot": heard._high.cutoff_hz, "wide": heard._wide.pan_pullout, "hiss": heard._hiss.volume_db, "wow": heard._wow.get_voice_depth_ms(0)}
	check(quiet < -60.0 and heard._hiss.playing and heard._hiss.bus == &"Master" and good.hiss > -40.0 and good.top < 7000.0, "then the hiss (%.0f dB), and nothing much over %d Hz" % [good.hiss, good.top])
	heard.step(0.1, 0.0, 1.0, false)
	check(heard._buzz.playing and heard._low.cutoff_hz < float(good.top) * 0.7 and heard._dip.volume_db < 0.5, "the tracking goes: it dips, and buzzes")
	heard.step(0.1, 0.0, 0.0, false)
	check(not heard._buzz.playing and is_equal_approx(heard._low.cutoff_hz, good.top), "and comes back")
	for i in 5:
		heard.step(0.1, 0.0, 0.0, true)
	check(heard._hiss.volume_db < -60.0 and heard._machine.stream == au.stream("tape_key"), "paused: a click, and no hiss")
	heard.step(0.1, 0.0, 0.0, false)
	var top := -1000
	for c: CanvasLayer in root.find_children("*", "CanvasLayer", true, false):
		if c != tape:
			top = maxi(top, c.layer)
	var caught: Array = tape.find_children("*", "Control", true, false).filter(func(c: Control) -> bool: return c.mouse_filter != Control.MOUSE_FILTER_IGNORE)
	check(tape.layer > maxi(top, 128) and caught.is_empty(), "it's over everything on the screen, and takes no clicks")
	await process_frame
	await process_frame
	check(tape._word._said == "PLAY", "PLAY, in the corner")
	paused = true
	await process_frame
	await process_frame
	check(tape._word._said == "PAUSE" and tape._mat.get_shader_parameter("still") > 0.5, "PAUSE, when it's paused")
	# (The kraken's rising stops the game and goes on itself: a film isn't paused for that.)
	var scene := Node.new()
	scene.add_to_group("hush")
	root.add_child(scene)
	await process_frame
	await process_frame
	check(tape._word._said != "PAUSE" and tape._mat.get_shader_parameter("still") < 0.5, "but not when it's the game's own doing (%s)" % tape._word._said)
	scene.free()
	paused = false
	tape._says = 0.0
	tape._paused = false
	await process_frame
	await process_frame
	check(tape._word._said == "", "and the word goes away")
	tape._spell = 1.0
	tape._long = 2.0
	tape._bad = 1.0
	await process_frame
	await process_frame
	var out_by: float = (tape._mat.get_shader_parameter("track") as Vector2).y
	St.calm_lights = true
	tape._settle = 1.0
	await process_frame
	await process_frame
	check(out_by > 0.1 and (tape._mat.get_shader_parameter("track") as Vector2).y == 0.0 and tape._mat.get_shader_parameter("settle") == 0.0, "the tracking goes now and then (%.2f), but never with flashing turned down" % out_by)
	St.calm_lights = false
	row.pressed.emit()
	check(St.tape == 2 and St.get_node("Tape") == tape and tape.worn, "another: %s, on the same machine" % row.text)
	for i in 20:
		heard.step(0.1, 0.0, 0.0, false)
	check(heard._low.cutoff_hz < float(good.top) * 0.8 and heard._high.cutoff_hz > float(good.foot) and heard._wide.pan_pullout < float(good.wide) and heard._wide.pan_pullout > 0.2 and heard._hiss.volume_db > float(good.hiss) + 2.0 and heard._wow.get_voice_depth_ms(0) > float(good.wow) * 3.0, "duller, narrower, noisier, and it wavers (nothing much over %d Hz, hiss %.0f dB)" % [heard._low.cutoff_hz, heard._hiss.volume_db])
	St.save()
	var again = load("res://autoload/settings.gd").new()
	again._defaults = St._defaults.duplicate()
	again._load()
	check(again.tape == 2, "it's saved and read back")
	again.free()
	row.pressed.emit()
	check(St.tape == 0 and St.get_node_or_null("Tape") == null and row.text.contains("Clean"), "and a third: clean again, and nothing left over the screen")
	check(AudioServer.get_bus_effect_count(way) == 0, "nor on the sound")
	St.save()
	rows.queue_free()

	check(_has_pad("interact") and _has_pad("move_left") and _has_pad("aim_right"), "playing alone: a pad works for keeper one")
	var p: Player = main.player
	var stick := InputEventJoypadMotion.new()
	stick.device = 0
	stick.axis = JOY_AXIS_RIGHT_X
	stick.axis_value = 1.0
	Input.parse_input_event(stick)
	# Input events reach the game on the next drawn frame.
	for f in 3:
		await process_frame
	await _wait(3)
	check(Inp.pad_active, "the stick pushed: keeper one is on the pad")
	check(p.aim_dir().dot(Vector3.RIGHT) > 0.95, "the right stick aims: %s" % p.aim_dir())
	check(St.keys_in("[E] Repair the fence") == "[A] Repair the fence", "on the pad the hints name its buttons")
	stick.axis_value = 0.0
	Input.parse_input_event(stick)
	var mm := InputEventMouseMotion.new()
	mm.relative = Vector2(30, 0)
	mm.position = Vector2(400, 300)
	Input.parse_input_event(mm)
	# (Drawn frames again: on a busy machine two of the physics' can go by inside one.)
	for f in 3:
		await process_frame
	await _wait(2)
	check(not Inp.pad_active, "the mouse moved: back on the mouse")
	pl.configure(2)
	check(not _has_pad("interact"), "two keepers on one screen: the pads go to keeper two")
	pl.configure(1)

	# The menu: pick a control, press a key.
	var menu = load("res://scenes/ui/settings_menu.gd").new()
	root.add_child(menu)
	await _wait(2)
	menu._listen("sprint")
	await process_frame
	await process_frame
	_key(KEY_1)
	await process_frame
	check(menu._listening == "sprint", "a weapon's number key isn't taken")
	_key(KEY_K)
	await process_frame
	check(St.key_name("sprint") == "K" and _has_key("sprint", KEY_K) and menu._listening == "", "the menu: sprint onto K")
	menu._listen("flare")
	await process_frame
	await process_frame
	_key(KEY_ESCAPE)
	await process_frame
	check(St.key_name("flare") == "Right mouse" and is_instance_valid(menu), "Esc leaves a control as it was, menu still open")
	menu._close()
	await process_frame
	var cf := ConfigFile.new()
	check(cf.load("user://settings.cfg") == OK and cf.get_value("controls", "sprint", "") == "key:%d" % KEY_K, "closing the menu saves")
	St.reset_controls()
	St.save()

	print("ALL PASS" if fails == 0 else "FAILED: %d" % fails)
	quit(fails)
