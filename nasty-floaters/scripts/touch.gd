class_name Touch
## Is this a touch screen, and how should it behave? On a PC, --touch turns it on for testing
## (the mouse then acts as one finger).

static var on := false
static var auto_fire := false      # the guns go off by themselves when an enemy is lined up
static var show_fps := false

## Phone menus are laid out on a smaller sheet, so everything on them comes out bigger.
const MENU_SCALE := 1.4


static func setup(args: Dictionary) -> void:
	on = OS.has_feature("mobile") or args.has("touch")
	if on and not OS.has_feature("mobile"):
		Input.emulate_touch_from_mouse = true
	var cfg := ConfigFile.new()
	cfg.load(Settings.file)
	auto_fire = cfg.get_value("touch", "auto_fire", false)
	show_fps = cfg.get_value("touch", "show_fps", false)


static func toggle_auto_fire() -> void:
	auto_fire = not auto_fire
	Settings.save_value("touch", "auto_fire", auto_fire)


static func toggle_fps() -> void:
	show_fps = not show_fps
	Settings.save_value("touch", "show_fps", show_fps)


## How much of the left and right edges is lost to a camera hole or rounded corners, in the same
## units as `view_size`.
static func insets(view_size: Vector2) -> Vector2:
	if not OS.has_feature("mobile"):
		return Vector2.ZERO
	var win := Vector2(DisplayServer.window_get_size())
	var safe := DisplayServer.get_display_safe_area()
	if win.x <= 0.0 or safe.size.x <= 0:
		return Vector2.ZERO
	var k := view_size.x / win.x
	return Vector2(clampf(safe.position.x * k, 0.0, 160.0), clampf((win.x - safe.end.x) * k, 0.0, 160.0))
