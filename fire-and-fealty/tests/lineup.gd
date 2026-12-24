extends SceneTree
## Photographs every figure type in both colours. For looking at while sculpting.
##   godot --path . --rendering-driver opengl3 -s tests/lineup.gd -- out.png

func _initialize() -> void:
	var world := Node3D.new()
	root.add_child(world)
	RenderingServer.global_shader_parameter_set("snap_res", Vector2(1280, 720))
	RenderingServer.global_shader_parameter_set("lamp_pos", Vector3(6, 14, 12))
	var types := ["knight", "squire", "sergeant", "halberdier", "billman", "spearman", "crossbowman", "shortbowman", "gunner", "peasant", "peasant", "dog"]
	var names := ["Sir Roland", "Sir Peter", "Sgt Tyler", "Ben", "Guy", "Hal", "Giles", "Aylward", "Black Will", "Gam", "Smith", "Grip"]
	var big := [["knight", "Sir Richard", true], ["squire", "Sir Thomas", true], ["horse", "x", false], ["ram", "Ironhead", false], ["bombard", "Thunderer", false], ["trebuchet", "Old Nick", false], ["spearman", "Crispin", false]]
	var tris := []
	for s in 2:
		for i in types.size():
			tris.append(_put(world, Sculptor.cast(types[i], names[i], ["red", "blue"][s]), Vector3((i - 5.5) * 1.3, 0, 2.0 - s * 4.4), 0.35 if s == 0 else -0.5))
		for i in big.size():
			tris.append(_put(world, Sculptor.cast(big[i][0], big[i][1], ["red", "blue"][s], big[i][2], big[i][1] == "Crispin"), Vector3((i - 3) * 2.2, 0, -0.1 - s * 4.4), 0.7 if s == 0 else -0.6))
	print("triangles: ", tris)
	var floor_kit := MeshKit.new(8)
	floor_kit.quad(Vector3(-14, 0, 8), Vector3(-14, 0, -12), Vector3(14, 0, -12), Vector3(14, 0, 8), Color(0.3, 0.42, 0.25), 8)
	_put(world, floor_kit.mesh(), Vector3.ZERO, 0)
	var cam := Camera3D.new()
	cam.fov = 34
	world.add_child(cam)
	cam.look_at_from_position(Vector3(0, 8.5, 16.5), Vector3(0, 0.4, -1.4))
	for i in 5:
		await process_frame
	root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	quit()

func _put(world: Node3D, m: ArrayMesh, at: Vector3, yaw: float) -> int:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = Sculptor.material()
	mi.position = at
	mi.rotation.y = yaw
	world.add_child(mi)
	return m.surface_get_array_len(0) / 3
