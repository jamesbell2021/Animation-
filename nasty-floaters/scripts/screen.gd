class_name Screen
## Borderless fullscreen on or off. Remembered in user://settings.cfg, so the projector PC
## starts fullscreen every time once it's been switched on.
## (Godot's WINDOW_MODE_FULLSCREEN is the borderless "windowed fullscreen": no title bar or
## taskbar, and alt-tabbing stays quick, which suits a classroom.)

const SETTINGS := "user://settings.cfg"


static func is_fullscreen() -> bool:
	var m := DisplayServer.window_get_mode()
	return m == DisplayServer.WINDOW_MODE_FULLSCREEN or m == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


static func set_fullscreen(on: bool, save := true) -> void:
	if DisplayServer.get_name() == "headless" or OS.has_feature("mobile"):     # phones are always fullscreen
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)
	if save:
		var cfg := ConfigFile.new()
		cfg.load(SETTINGS)
		cfg.set_value("display", "fullscreen", on)
		cfg.save(SETTINGS)


static func toggle() -> bool:
	set_fullscreen(not is_fullscreen())
	return is_fullscreen()


## Called once at startup: the saved choice, or --fullscreen / --windowed on the command line.
static func apply_saved(args: Dictionary) -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	var on: bool = cfg.get_value("display", "fullscreen", false)
	if args.has("fullscreen"):
		on = true
	elif args.has("windowed"):
		on = false
	if on:
		set_fullscreen(true, false)
