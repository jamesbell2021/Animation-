extends SceneTree
## Photographs the box-art knight for icon.png.
##   godot --path . --rendering-driver opengl3 --script res://tools/make_icon.gd

const SIDE := 256
const FINE := 4      # drawn this many times larger and averaged down

func _initialize() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(SIDE, SIDE) * FINE
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var sky := WorldEnvironment.new()
	sky.environment = Environment.new()
	sky.environment.background_mode = Environment.BG_COLOR
	sky.environment.background_color = Color("2a1410")
	view.add_child(sky)
	RenderingServer.global_shader_parameter_set("snap_res", Vector2(SIDE, SIDE) * FINE * 256.0)
	RenderingServer.global_shader_parameter_set("smooth_picture", true)
	RenderingServer.global_shader_parameter_set("lamp_pos", Vector3(4, 7, 7))
	RenderingServer.global_shader_parameter_set("fire_a", Vector4(-1.6, 0.6, -1.2, 2.6))
	var knight := Miniature.new()
	knight.cast("knight", "Sir Roland", "red")
	knight.rotation.y = 0.45
	view.add_child(knight)
	var cam := Camera3D.new()
	cam.fov = 30
	view.add_child(cam)
	cam.look_at_from_position(Vector3(0.1, 1.5, 3.7), Vector3(0.05, 0.86, 0))
	for i in 5:
		await process_frame
	var img := view.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.resize(SIDE, SIDE, Image.INTERPOLATE_LANCZOS)
	# A brass edge, like everything else on screen.
	for y in SIDE:
		for x in SIDE:
			var rim := mini(mini(x, y), mini(SIDE - 1 - x, SIDE - 1 - y))
			if rim < 8:
				img.set_pixel(x, y, Color("5a3a12") if rim < 1 or rim == 7 else (Color("fff0a8") if rim == 2 else Color("c9a227")))
	img.save_png("res://icon.png")
	quit()
