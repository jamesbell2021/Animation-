extends SceneTree
## Photographs each board after some computer-played turns. One with a `!` after it has been burnt and
## battered, and `!!` differently.
##   godot --path . --rendering-driver opengl3 -s tests/scenery.gd -- outdir scenario actions [roofs] [far near low top gate town hits breach tv east south west]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var wrecks := args[1].count("!")
	var name_ := args[1].replace("!", "")
	var b := Battle.new(name_, 4).deploy()
	var cap := Captain.new(b)
	for i in int(args[2]):
		cap.act()
	if wrecks:
		Wreck.through(b, wrecks)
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
			var m := Miniature.new()
			m.become(u)
			vp.add_child(m)
			m.position = BoardBuilder.flat(b.board.centre(u.hex), BoardBuilder.stand(b, u.hex))
			m.rotation.y = PI if name_ in ["siege", "assault"] and u.side == "red" else (PI / 2 if u.side == "red" else -PI / 2)
	vp.add_child(Room.build(Vector2(39, 28)))
	var cam := Camera3D.new()
	cam.fov = 35
	cam.far = 420
	vp.add_child(cam)
	for shot: Array in [["far", Vector3(19, 40, 52), Vector3(19, 0, 15)], ["near", Vector3(16, 9, 27), Vector3(17, 0, 14)], ["low", Vector3(9, 4.5, 21), Vector3(16, 0.5, 11)], ["top", Vector3(14, 20, 34), Vector3(17, 0, 13)], ["gate", Vector3(20.5, 4.2, 25), Vector3(18.6, 0.9, 17)], ["town", Vector3(24, 6, 22), Vector3(26, 0.6, 9)], ["hits", Vector3(12.6, 1.5, 20.2), Vector3(14.8, 0.6, 17)], ["breach", Vector3(12.0, 3.0, 20.5), Vector3(13.2, 0.4, 16.5)], ["tv", Vector3(26, 13, 58), Vector3(16, -6, -40)], ["east", Vector3(-30, 14, 4), Vector3(60, 0, 20)], ["south", Vector3(20, 14, -40), Vector3(16, -4, 40)], ["west", Vector3(70, 14, 20), Vector3(-30, -4, 12)]]:
		if args.size() > 4 and not args.has(shot[0]):
			continue
		cam.look_at_from_position(shot[1], shot[2])
		for i in 2:
			await process_frame
		vp.get_texture().get_image().save_png("%s/%s_%s.png" % [args[0], args[1].replace("!", "_x"), shot[0]])
	quit()

func _put(at: Node, m: ArrayMesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	at.add_child(mi)
	return mi
