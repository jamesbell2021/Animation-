extends SceneTree
# Film the fast game with the bot at the controls. Args after --: seconds, start wave.
func _init() -> void:
	_go.call_deferred()

func _go() -> void:
	var splash := root.get_node_or_null("StudioSplash")
	if splash != null:
		splash.queue_free()
	var args := OS.get_cmdline_user_args()
	var secs := float(args[0]) if args.size() > 0 else 12.0
	var from_wave := int(args[1]) if args.size() > 1 else 1
	var people := int(args[2]) if args.size() > 2 else 1
	var gs = load("res://scenes/horde/horde.gd")
	gs.local_players = people
	gs.quick = true
	change_scene_to_file("res://scenes/horde/horde.tscn")
	var g: Node = null
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.get("swarm") != null and current_scene.swarm != null:
			g = current_scene
			break
	g.pilot = load("res://tools/horde_bot.gd").ctl
	g.wave = from_wave - 1
	g.phase_t = 0.3
	if from_wave > 2:
		g.fighters[0].give_gun("shotgun")
		g.fighters[0].bombs = 3
		g.scrap = 30
	var third := args.size() > 3 and args[3] == "third"
	if third:
		g.cam.toggle(0)
	var frames := int(secs * 60.0)
	for i in frames:
		await physics_frame
		if third:
			var a: Vector3 = g.fighters[0].aim
			g.cam.views[0].yaw = lerp_angle(g.cam.views[0].yaw, atan2(-a.x, -a.z), 0.06)
	quit(0)
