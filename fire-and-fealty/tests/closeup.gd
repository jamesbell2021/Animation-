extends SceneTree
## Photographs figures close to, lit as they are on the table. For looking at while sculpting.
##   godot --path . --rendering-driver opengl3 --resolution 1600x900 -s tests/closeup.gd -- out.png halberdier_1 "knight_1/blue/Sir Roland" ... [--high=1.6] [--far=4.4] [--turn=0.4]

func _initialize() -> void:
	root.get_node("StudioSplash").queue_free()
	var words := OS.get_cmdline_user_args()
	var set := {"high": 1.7, "far": 4.3, "turn": 0.35, "gap": 1.15, "fov": 24.0, "look": 0.85}
	var names: Array[String] = []
	for a in words.slice(1):
		if a.begins_with("--"):
			set[a.get_slice("=", 0).trim_prefix("--")] = a.get_slice("=", 1).to_float()
		else:
			names.append(a)
	var world := Node3D.new()
	root.add_child(world)
	root.msaa_3d = Viewport.MSAA_4X
	RenderingServer.global_shader_parameter_set("snap_res", Vector2(1, 1) * 32768.0)
	RenderingServer.global_shader_parameter_set("lamp_pos", Vector3(5, 14, 14))
	RenderingServer.set_default_clear_color(Color(0.17, 0.15, 0.14))
	for i in names.size():
		var m := Miniature.new()
		var part := names[i].split("/")
		m.wear(part[0], part[0].get_slice("_", 0), part[2] if part.size() > 2 else str(i * 7), part[1] if part.size() > 1 else "red")
		m.position.x = (i - (names.size() - 1) * 0.5) * set.gap
		m.rotation.y = set.turn
		world.add_child(m)
	var cam := Camera3D.new()
	cam.fov = set.fov
	world.add_child(cam)
	cam.look_at_from_position(Vector3(0, set.high, set.far), Vector3(0, set.look, 0))
	for i in 5:
		await process_frame
	root.get_texture().get_image().save_png(words[0])
	quit()
