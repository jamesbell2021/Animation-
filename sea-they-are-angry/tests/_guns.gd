extends SceneTree
# Close-ups of a keeper holding each gun. Args: move ("stand"|"run"|"back"|"side"), slot.
var mode := "stand"
func _init() -> void:
	_go.call_deferred()

func _pilot(_g: Node, f: Node) -> Dictionary:
	var c: Dictionary = load("res://scenes/horde/horde_input.gd").blank()
	c["aim"] = Vector3(1.0, 0.0, 0.0)
	c["point"] = f.global_position + Vector3(8.0, 0.0, 0.0)
	if mode == "run":
		c["move"] = Vector2(1.0, 0.0)
	elif mode == "back":
		c["move"] = Vector2(-1.0, 0.0)
	elif mode == "side":
		c["move"] = Vector2(0.0, 1.0)
	elif mode == "fire":
		c["fire"] = true
	return c

func _go() -> void:
	var splash := root.get_node_or_null("StudioSplash")
	if splash != null:
		splash.queue_free()
	var args := OS.get_cmdline_user_args()
	mode = args[0] if args.size() > 0 else "stand"
	var slot := int(args[1]) if args.size() > 1 else 0
	var out := args[2] if args.size() > 2 else "/tmp"
	var gs = load("res://scenes/horde/horde.gd")
	gs.local_players = 1
	gs.quick = true
	change_scene_to_file("res://scenes/horde/horde.tscn")
	var g: Node = null
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.get("swarm") != null and current_scene.swarm != null:
			g = current_scene
			break
	g.phase_t = 99999.0
	g.pilot = _pilot
	if g.hordehud != null:
		g.hordehud.visible = false
	var f = g.fighters[0]
	if slot != 0:
		f.slot = slot
	var cam := Camera3D.new()
	cam.fov = 30.0
	g.add_child(cam)
	cam.current = true
	for i in 20:
		await physics_frame
	var views := [["front", Vector3(2.2, 1.45, 1.3)], ["right", Vector3(0.3, 1.3, 2.4)], ["left", Vector3(0.3, 1.4, -2.4)], ["top", Vector3(0.5, 3.4, 0.9)]]
	var only: String = args[3] if args.size() > 3 else ""
	for gun: String in ["revolver", "shotgun", "sten", "harpoon", "flamer"]:
		if only != "" and gun != only:
			continue
		if gun != "revolver":
			f.give_gun(gun)
			f.ammo = 9999
		f.global_position = Vector3(-11.0, g.field.height(-11.0, 2.6), 2.6)
		for v: Array in views:
			# Let it run a moment so the pose settles (and, moving, a stride is caught).
			for i in 9:
				await physics_frame
				if mode != "stand" and mode != "fire":
					f.global_position = Vector3(clampf(f.global_position.x, -12.0, -10.0), f.global_position.y, clampf(f.global_position.z, 1.6, 3.6))
			cam.position = f.global_position + (v[1] as Vector3)
			cam.look_at(f.global_position + Vector3(0.25, 1.05, 0.0), Vector3.UP)
			await process_frame
			await process_frame
			root.get_viewport().get_texture().get_image().save_png("%s/%s_%s_%s.png" % [out, mode, gun, v[0]])
	quit(0)
