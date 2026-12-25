extends SceneTree
## Photographs the box-art knight for icon.png, at 64 x 64 and blown up, the way the game would show him.
##   godot --path . --rendering-driver opengl3 --script res://tools/make_icon.gd

const SMALL := 64

func _initialize() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(SMALL, SMALL)
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var sky := WorldEnvironment.new()
	sky.environment = Environment.new()
	sky.environment.background_mode = Environment.BG_COLOR
	sky.environment.background_color = Color("2a1410")
	view.add_child(sky)
	RenderingServer.global_shader_parameter_set("snap_res", Vector2(SMALL, SMALL))
	RenderingServer.global_shader_parameter_set("smooth_picture", false)
	RenderingServer.global_shader_parameter_set("lamp_pos", Vector3(4, 7, 7))
	RenderingServer.global_shader_parameter_set("fire_a", Vector4(-1.6, 0.6, -1.2, 2.6))
	var knight := MeshInstance3D.new()
	knight.mesh = Sculptor.cast("knight", "Sir Roland", "red")
	knight.material_override = Sculptor.material()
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
	# Fifteen bits of colour and a brass edge, like everything else on screen.
	for y in SMALL:
		for x in SMALL:
			var c := img.get_pixel(x, y)
			if mini(mini(x, y), mini(SMALL - 1 - x, SMALL - 1 - y)) < 2:
				c = Color("c9a227") if (x + y) % 9 else Color("fff0a8")
			img.set_pixel(x, y, Color(roundf(c.r * 31) / 31, roundf(c.g * 31) / 31, roundf(c.b * 31) / 31))
	img.resize(256, 256, Image.INTERPOLATE_NEAREST)
	img.save_png("res://icon.png")
	quit()
