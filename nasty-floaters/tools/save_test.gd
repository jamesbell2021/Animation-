extends SceneTree
## Headless test: saved settings, key swapping, and the campaign's gold and stars.
##   godot --headless --path . -s tools/save_test.gd

var _ok := true


func _init() -> void:
	Settings.file = "user://test_settings.cfg"
	Profile.file = "user://test_campaign.cfg"
	for f in [Settings.file, Profile.file]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	Settings.load_all()
	Profile.load_all()

	Settings.save_value("display", "fullscreen", true)
	check("default key", Settings.key_of("sail_up") == KEY_W)
	check("bind works", Settings.bind("sail_up", KEY_I) == "")
	Settings.bind("steer_left", KEY_D)      # D was steer right
	check("keys swap", Settings.key_of("steer_left") == KEY_D and Settings.key_of("steer_right") == KEY_A)
	Settings.bind("drop_mine", KEY_J)       # J is the spare key for the left guns
	var j := InputEventKey.new()
	j.physical_keycode = KEY_J
	j.pressed = true
	check("a spare key gives way", InputMap.event_is_action(j, "drop_mine") and not InputMap.event_is_action(j, "fire_port"))
	check("reserved keys refused", Settings.bind("sail_up", KEY_ESCAPE) != "" and Settings.key_of("sail_up") == KEY_I)
	Settings.load_all()
	check("keys remembered", Settings.key_of("sail_up") == KEY_I and Settings.key_of("steer_right") == KEY_A)
	var cfg := ConfigFile.new()
	cfg.load(Settings.file)
	check("other settings kept", cfg.get_value("display", "fullscreen", false))
	Settings.reset_keys()
	Settings.load_all()
	check("keys reset", Settings.key_of("sail_up") == KEY_W and Settings.key_of("drop_mine") == KEY_SPACE)

	var files := Profile.mission_files()
	check("eight missions", files.size() == 8)
	check("only the first is open", Profile.is_open(0, files) and not Profile.is_open(1, files))
	var id := Profile.id_of(files[0])
	Profile.bank(id, 200, {"won": false, "plunder": 100, "stars": [false, false, false]})
	check("a loss pays half the plunder", Profile.gold == 50 and not Profile.is_open(1, files))
	Profile.bank(id, 200, {"won": true, "plunder": 100, "stars": [true, false, true]})
	check("first win", Profile.gold == 50 + 100 + 200 + 2 * C.STAR_GOLD and Profile.is_open(1, files))
	Profile.bank(id, 200, {"won": true, "plunder": 0, "stars": [true, true, false]})
	check("replay pays less and adds stars", Profile.gold == 450 + 60 + C.STAR_GOLD and Profile.star_count(id) == 3)
	check("buy an upgrade", Profile.buy_upgrade(C.Up.HULL) and Profile.up[C.Up.HULL] == 1 and Profile.gold == 460)
	check("buy and load a locker", Profile.use_locker(C.Pick.CHAIN) and Profile.ammo == C.Pick.CHAIN and Profile.gold == 210)
	check("can't overspend", not Profile.use_locker(C.Pick.FIRE) and Profile.gold == 210)
	Profile.use_locker(C.Pick.CHAIN)
	check("unload it", Profile.ammo == -1)
	Profile.gold = 0
	Profile.load_all()
	check("campaign remembered", Profile.gold == 210 and Profile.up[C.Up.HULL] == 1 and Profile.star_count(id) == 3)

	check("the example mission works", Mission.load_file("res://custom_missions/example_mission.json").errors.is_empty())
	print("PASS" if _ok else "FAIL")
	quit(0 if _ok else 1)


func check(what: String, good: bool) -> void:
	if not good:
		_ok = false
		print("FAILED: ", what)
