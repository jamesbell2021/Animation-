extends SceneTree
## Photographs each board after some computer-played turns.
##   godot --path . --rendering-driver opengl3 -s tests/scenery.gd -- outdir scenario actions [roofs]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var b := Battle.new(args[1], 4).deploy()
	var cap := Captain.new(b)
	for i in int(args[2]):
		cap.act()
	var vp := SubViewport.new()
	vp.size = Vector2i(960, 540)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	RenderingServer.global_shader_parameter_set("snap_res", Vector2(960, 540) * 256.0)
	vp.msaa_3d = Viewport.MSAA_4X
	var t0 := Time.get_ticks_msec()
	var bb := BoardBuilder.new(b)
	var g := bb.ground_mesh()
	print("ground ms ", Time.get_ticks_msec() - t0, " tris ", g.surface_get_array_len(0) / 3)
	_put(vp, g, BoardBuilder.material())
	_put(vp, bb.water_mesh(), BoardBuilder.water_material())
	for h in b.board.hexes:
		if b.ground[h] == Board.T:
			var m := _put(vp, BoardBuilder.tree_mesh(h), BoardBuilder.material())
			m.position = BoardBuilder.flat(b.board.centre(h))
			m.rotation.y = BoardBuilder.rnd(h) * TAU
	if args.size() > 3:
		for i in b.board.buildings.size():
			_put(vp, bb.roof_mesh(i), BoardBuilder.material())
	for u in b.units:
		if u.alive:
			var m := _put(vp, Sculptor.cast(u.type, u.name, u.side, u.mounted, u.ladder), Sculptor.material())
			m.position = BoardBuilder.flat(b.board.centre(u.hex), BoardBuilder.stand(b, u.hex))
			m.rotation.y = PI if args[1] in ["siege", "assault"] and u.side == "red" else (PI / 2 if u.side == "red" else -PI / 2)
	vp.add_child(Room.build(Vector2(39, 28)))
	var cam := Camera3D.new()
	cam.fov = 35
	cam.far = 200
	vp.add_child(cam)
	for shot: Array in [["far", Vector3(19, 40, 52), Vector3(19, 0, 15)], ["near", Vector3(16, 9, 27), Vector3(17, 0, 14)], ["low", Vector3(9, 4.5, 21), Vector3(16, 0.5, 11)]]:
		cam.look_at_from_position(shot[1], shot[2])
		for i in 3:
			await process_frame
		vp.get_texture().get_image().save_png("%s/%s_%s.png" % [args[0], args[1], shot[0]])
	quit()

func _put(at: Node, m: ArrayMesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	at.add_child(mi)
	return mi
