extends SceneTree
## Photographs the whole army on parade, whole and wounded, in both colours.
##   godot --path . --rendering-driver opengl3 --resolution 1600x900 -s tests/lineup.gd -- out.png

const FOOT := [
	["knight", "Sir Roland"], ["knight", "Sir Gilbert"], ["squire", "Sir Peter"], ["squire", "Sir John"], ["sergeant", "Sgt Arnim"], ["sergeant", "Sgt Martin"],
	["halberdier", "Ben"], ["halberdier", "Frederick"], ["halberdier", "Geoffrey"], ["billman", "Guy"], ["billman", "Jean"], ["billman", "Rees"],
	["spearman", "Ben"], ["spearman", "Bertin"], ["spearman", "Crispin"], ["crossbowman", "Arbalester"], ["crossbowman", "Codemar"], ["crossbowman", "Denys"],
	["shortbowman", "Aylward"], ["shortbowman", "Bowyer"], ["gunner", "Black Will"], ["gunner", "Peg Powder"],
	["peasant", "Farmer"], ["peasant", "Baker"], ["peasant", "Gam"], ["peasant", "Smith"], ["peasant", "Cedric"], ["peasant", "Carpenter"], ["dog", "Grip"], ["dog", "Fang"]]
const BIG := [["knight", "Sir Conrad", true], ["squire", "Sir Thomas", true], ["horse", "Sir Conrad", false], ["ram", "Ironhead", false], ["bombard", "Thunderer", false], ["trebuchet", "Old Nick", false]]


func _initialize() -> void:
	root.get_node("StudioSplash").queue_free()
	var world := Node3D.new()
	root.add_child(world)
	root.msaa_3d = Viewport.MSAA_4X
	RenderingServer.global_shader_parameter_set("snap_res", Vector2(1, 1) * 32768.0)
	RenderingServer.global_shader_parameter_set("lamp_pos", Vector3(6, 16, 16))
	RenderingServer.set_default_clear_color(Color(0.17, 0.15, 0.14))
	for i in BIG.size():
		_put(world, BIG[i], ["red", "blue"][i % 2], false, Vector3((i - 2.5) * 2.5, 0, -5.4), 0.5)
	for i in FOOT.size():
		_put(world, FOOT[i], ["red", "blue"][i / 15], false, Vector3((i % 15 - 7) * 1.14, 0, -3.2 + i / 15 * 1.9), 0.3)
	var hurt := ["knight", "squire", "sergeant", "halberdier", "billman", "spearman", "crossbowman", "shortbowman", "gunner", "peasant", "dog"]
	for i in hurt.size():
		_put(world, [hurt[i], ""], ["red", "blue"][i % 2], true, Vector3((i - 6) * 1.14, 0, 0.7), 0.3)
	for i in 2:
		_put(world, BIG[i], ["blue", "red"][i], true, Vector3(6.2 + i * 1.9, 0, 0.9), 0.3)
	var cam := Camera3D.new()
	cam.fov = 26
	world.add_child(cam)
	cam.look_at_from_position(Vector3(0, 9.5, 17.5), Vector3(0, 0.5, -1.9))
	for i in 5:
		await process_frame
	print("triangles drawn: ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	quit()


func _put(world: Node3D, who: Array, side: String, wounded: bool, at: Vector3, yaw: float) -> void:
	var m := Miniature.new()
	m.cast(who[0], who[1], side, who.size() > 2 and who[2], false, wounded)
	m.position = at
	m.rotation.y = yaw
	world.add_child(m)
