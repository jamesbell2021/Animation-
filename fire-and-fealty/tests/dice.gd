extends Node
## Is the die honest? Every face must be flat, with its whole number on it, and the number rolled must end up on top and
## the right way up. With a file name it also photographs all ten, and a roll from start to finish.
##   godot --headless --path . res://tests/dice.tscn
##   godot --path . --rendering-driver opengl3 res://tests/dice.tscn -- OUT.png [old]        old: the 1997 console look

const W := 480
const H := 330

func _ready() -> void:
	var tray := DiceTray.new()
	add_child(tray)
	var bad := _check(tray)
	print("PASS" if bad == 0 else "FAIL")
	var args := OS.get_cmdline_user_args()
	if args.size():
		await _photograph(tray, args[0], args.size() > 1)
	get_tree().quit(1 if bad else 0)


func _check(tray: DiceTray) -> int:
	var bad := 0
	var a: Array = tray._die.mesh.surface_get_arrays(0)
	var numbers: Image = load("res://textures/dice.png").get_image()
	var cell := numbers.get_width() / 4
	for value in range(1, 11):
		var up: Basis = tray._up[value - 1]
		var corners: Array[Vector2] = []       # of the face, on its cell of the sheet
		var marks := {}
		for i in range(0, a[Mesh.ARRAY_VERTEX].size(), 3):
			var p: Array = [0, 1, 2].map(func(j: int) -> Vector3: return a[Mesh.ARRAY_VERTEX][i + j])
			var uv: Array = [0, 1, 2].map(func(j: int) -> Vector2: return a[Mesh.ARRAY_TEX_UV][i + j])
			if int(a[Mesh.ARRAY_TEX_UV2][i].x) != value - 1 or uv[0].distance_to(uv[1]) < 0.01:
				continue
			var n: Vector3 = (p[2] - p[0]).cross(p[1] - p[0]).normalized()
			if n.dot(a[Mesh.ARRAY_NORMAL][i]) < 0.9999 or (up * n).dot(Vector3.UP) < 0.9999:
				print("BAD %d: its face is folded or not on top" % value)
				bad += 1
			# Moving up the sheet has to be moving away from the player.
			for j in 3:
				var across: Vector2 = uv[(j + 1) % 3] - uv[j]
				var over: Vector3 = up * (p[(j + 1) % 3] - p[j])
				if across.normalized().dot(Vector2(over.x, over.z).normalized()) < 0.999:
					print("BAD %d: it is not the right way up" % value)
					bad += 1
			for y in cell:
				for x in cell:
					if numbers.get_pixel((value - 1) % 4 * cell + x, (value - 1) / 4 * cell + y).r > 0.5:
						var at := (Vector2(x, y) + Vector2(0.5, 0.5)) / cell
						marks[at] = marks.get(at, false) or Geometry2D.point_is_inside_triangle(at, uv[0], uv[1], uv[2])
		var cut := marks.values().count(false)
		if marks.is_empty() or cut > 0:
			print("BAD %d: %d of its %d dots are off the face" % [value, cut, marks.size()])
			bad += 1
	return bad


func _photograph(tray: DiceTray, file: String, old: bool) -> void:
	tray.size = Vector2i(200, 138) if old else Vector2i(W, H)
	tray.msaa_3d = Viewport.MSAA_DISABLED if old else Viewport.MSAA_4X
	RenderingServer.global_shader_parameter_set("snap_res", Vector2(200, 138) if old else Vector2(1e5, 1e5))
	RenderingServer.global_shader_parameter_set("smooth_picture", not old)
	var sheet := Image.create(W * 5, H * 4, false, Image.FORMAT_RGB8)
	tray.set_process(false)
	for i in 20:
		tray.roll(i + 1 if i < 10 else 7, 1.0)
		if i >= 10:
			seed(3)
			tray.roll(7, 1.0)
		tray._t = 1.0 if i < 10 else (i - 10) / 9.0
		tray._pose()
		for f in 2:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var one := tray.get_texture().get_image()
		one.convert(Image.FORMAT_RGB8)
		one.resize(W, H, Image.INTERPOLATE_NEAREST)
		sheet.blit_rect(one, Rect2i(0, 0, W, H), Vector2i(i % 5 * W, i / 5 * H))
	sheet.save_png(file)
