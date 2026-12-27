extends Node
## Measures how much the finished picture twinkles as the camera turns, exactly as it reaches the screen. Needs a display.
##   godot --path . res://tests/flicker.tscn -- --no-splash --battle=siege [--set=dither:0,warp:0,lines:720] [--ease=1..3 as after so many slowdowns] [--views=close,eye] [--still] [--crop=4] [--save=DIR]
##
## The camera turns by a fraction of a pixel a frame, which is where a turn at full speed leaves every edge too, only
## at random. A steady picture then changes smoothly. For several views of the table this prints two numbers:
##   (--crop=4 with a window a quarter the size shows the middle of the same picture, sixteen times quicker)
##   twinkle   thousandths of the picture that jump and jump straight back again, per frame
##   rough     how unevenly brightness changes from frame to frame, on average, out of 255

const FRAMES := 9
const STEP := 7           # look at one pixel in seven: plenty, and seven times quicker
const VIEWS := {
	"whole": [0.0, 0.95, 41.0], "battle": [0.35, 0.7, 24.0], "close": [0.8, 0.5, 13.0], "eye": [0.3, 0.2, 10.0],
}
var opts := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		opts[a.trim_prefix("--").get_slice("=", 0)] = a.get_slice("=", 1)
	# Straight into the values, so the player's own settings file isn't touched.
	for key: String in Settings.DEFAULTS:
		Settings.values[key] = Settings.DEFAULTS[key]
	Settings.values.lines = Settings.FINEST   # what a machine that can keep up settles on
	for pair: String in opts.get("set", "").split(",", false):
		var key := pair.get_slice(":", 0)
		Settings.values[key] = type_convert(float(pair.get_slice(":", 1)), typeof(Settings.DEFAULTS[key]))
	var game: Game = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	await get_tree().create_timer(1.0).timeout
	while game.state == Game.BUSY:   # still laying the table: that must not be taken for twinkling
		await get_tree().process_frame
	if opts.has("ease"):   # not before now, or laying the table on a slow machine would ease it further
		Settings.values.lines = 0
		game.ease_off(int(opts.ease))
	game.hud.visible = false
	game.menus.visible = false
	game.process_mode = Node.PROCESS_MODE_DISABLED
	game.table.mark([])
	# The moat moves by the clock, not by the frame. It is measured with --still.
	if not opts.has("still"):
		BoardBuilder.water_material().set_shader_parameter("scroll", Vector2.ZERO)
	var rig := game.rig
	rig.target = Vector3(18, 0, 13)   # the same place every time
	var line := ""
	var sum := Vector2.ZERO
	if opts.has("crop"):
		rig.camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(rig.camera.fov) * 0.5) / float(opts.crop)))
	for i in 4:   # a slow machine is a few pictures behind to begin with
		await RenderingServer.frame_post_draw
	var views: PackedStringArray = opts.get("views", ",".join(VIEWS.keys())).split(",")
	for name_ in views:
		var v: Array = VIEWS[name_]
		var shots: Array[Image] = []
		for i in range(-1, FRAMES):
			var turn := 0 if opts.has("still") else i
			rig.yaw = v[0] + turn * 0.0005
			rig.pitch = v[1] + turn * 0.0002
			rig.distance = v[2]
			rig.snap()
			if opts.has("crop"):   # the middle hardly moves in a turn: slide it as the outside of the picture does
				rig.camera.translate_object_local(Vector3(0.00033, 0.00017, 0) * v[2] * turn)
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			if i >= 0:   # the first picture of a view may still show the one before
				shots.append(get_viewport().get_texture().get_image())
		var got := _measure(shots, name_)
		sum += got
		line += "%s %5.1f %4.2f | " % [name_, got.x, got.y]
	print("TWINKLE %-7s %sall %5.1f %4.2f" % [opts.get("battle", ""), line, sum.x / views.size(), sum.y / views.size()])
	get_tree().quit()


func _measure(shots: Array[Image], view_name: String) -> Vector2:
	if opts.has("save"):
		for i in shots.size():
			shots[i].save_png("%s/%s_%02d.png" % [opts.save, view_name, i])
	var data: Array[PackedByteArray] = []
	for s in shots:
		s.convert(Image.FORMAT_L8)
		data.append(s.get_data())
	var jumps := 0
	var rough := 0
	var looked := 0
	for t in range(1, FRAMES - 1):
		var a := data[t - 1]
		var b := data[t]
		var c := data[t + 1]
		for i in range(t % STEP, b.size(), STEP):
			var there := b[i] - a[i]
			var back := c[i] - a[i]
			rough += absi(back - 2 * there)
			looked += 1
			if absi(there) >= 10 and absi(back) * 3 <= absi(there):
				jumps += 1
	return Vector2(1000.0 * jumps, rough) / looked
