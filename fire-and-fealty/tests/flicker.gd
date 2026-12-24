extends Node
## Counts flicker: pixels that change as the camera creeps along and change straight back again on the next frame.
## A steady picture slides; only a fault (or fire) goes there and back. Needs a display.
##   godot --path . res://tests/flicker.tscn -- --no-splash --battle=siege [--steps=2] [--warp=0.5] [--soften=0.5] [--still] [--save=DIR]
## Prints thousandths of the picture that flicker per frame, for several views of the table.

const FRAMES := 14
const VIEWS := {
	"whole": [0.0, 0.95, 41.0], "battle": [0.35, 0.7, 24.0], "close": [0.8, 0.5, 13.0], "eye": [0.3, 0.2, 10.0],
}
var opts := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		opts[a.trim_prefix("--").get_slice("=", 0)] = a.get_slice("=", 1)
	var game: Game = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	await get_tree().create_timer(2.5).timeout
	game.hud.visible = false
	game.menus.visible = false
	game.process_mode = Node.PROCESS_MODE_DISABLED
	game.table.mark([])
	if opts.has("steps"):
		RenderingServer.global_shader_parameter_set("snap_res", Vector2(game.view.size) * float(opts.steps))
	for m: ShaderMaterial in [BoardBuilder.material(), BoardBuilder.ghost_material(), BoardBuilder.water_material(), Sculptor.material()]:
		if opts.has("warp") and m != Sculptor.material():
			m.set_shader_parameter("warp", float(opts.warp))
		if opts.has("soften"):
			m.set_shader_parameter("soften", float(opts.soften))
	var rig := game.rig
	var line := ""
	for name_: String in VIEWS:
		var v: Array = VIEWS[name_]
		var shots: Array[Image] = []
		for i in FRAMES:
			# A slow turn with a little lean: a third of a pixel or so a frame.
			var creep := 0 if opts.has("still") else i
			rig.yaw = v[0] + creep * 0.0011
			rig.pitch = v[1] + creep * 0.0004
			rig.distance = v[2]
			rig.snap()
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			shots.append(game.view.get_texture().get_image())
		line += "%s %5.1f  " % [name_, _flicker(shots, name_)]
	print("FLICKER %s %s" % [opts.get("battle", ""), line])
	get_tree().quit()


func _flicker(shots: Array[Image], view_name: String) -> float:
	var w := shots[0].get_width()
	var h := shots[0].get_height()
	var data: Array[PackedByteArray] = []
	for s in shots:
		s.convert(Image.FORMAT_L8)
		data.append(s.get_data())
	var heat := Image.create(w, h, false, Image.FORMAT_L8)
	var total := 0
	for i in w * h:
		var n := 0
		for t in range(1, FRAMES - 1):
			var before: int = data[t - 1][i]
			var there: int = data[t][i] - before
			if absi(there) >= 14 and absi(data[t + 1][i] - before) * 3 <= absi(there):
				n += 1
		if n:
			total += n
			heat.set_pixel(i % w, i / w, Color(minf(1.0, 0.25 + n * 0.2), 0, 0))
	if opts.has("save"):
		heat.save_png("%s/%s_heat.png" % [opts.save, view_name])
		shots[0].save_png("%s/%s.png" % [opts.save, view_name])
	return 1000.0 * total / (w * h * (FRAMES - 2))
