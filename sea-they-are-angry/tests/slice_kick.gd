extends SceneTree
## The story's chest kick: on the rock, a keeper's kick sends a Bloated off its feet as
## a ragdoll and it lands some way off, hurt; a Crab is too heavy and only takes the blow.
##   godot --headless --path . --script res://tests/slice_kick.gd

var fails := 0

func check(c: bool, w: String) -> void:
	print(("PASS  " if c else "FAIL  ") + w)
	if not c:
		fails += 1

func _init() -> void:
	_go.call_deferred()

func _wait(frames: int) -> void:
	for i in frames:
		await physics_frame

func _go() -> void:
	if FileAccess.file_exists("user://run.json"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://run.json"))
	var pl = root.get_node("Players")
	pl.wanted = 1
	pl.helpers = false
	change_scene_to_file("res://scenes/main.tscn")
	for i in 600:
		if current_scene != null and current_scene.get("player") != null and current_scene.player != null:
			break
		await process_frame
	await _wait(3)
	var main = current_scene
	check(main != null and main.player != null, "the rock loads with a keeper")
	if main == null or main.player == null:
		quit(1)
		return
	var p = main.player
	root.get_node("Cycle").running = false
	var terrain = load("res://scenes/util/terrain.gd")
	var spot: Vector3 = terrain.beach_point(1, 0.8)
	var b = load("res://scenes/enemies/bloated.gd").new()
	b.lighthouse = main.lighthouse
	b.position = spot
	main.get_node("Enemies").add_child(b)
	await _wait(140)
	b.speed = 0.0
	# The keeper a step up the beach from it, facing it.
	var up: Vector3 = terrain.beach_point(1, 0.95) - spot
	up.y = 0.0
	var dir := -up.normalized()
	p.global_position = b.global_position - dir * 1.5 + Vector3(0.0, 0.3, 0.0)
	p.facing = atan2(-dir.x, -dir.z)
	p.rotation.y = p.facing
	await _wait(8)
	var hp0: int = b.hp
	var from: Vector3 = b.global_position
	var done = root.get_node("Achievements")
	var k0: int = done.so_far("kicks")
	p._kick()
	check(b.hp == hp0, "nothing until the boot lands")
	await _wait(8)
	check(b.hp < hp0, "the kick hurts (%d -> %d)" % [hp0, b.hp])
	check(b.state == &"Ragdoll", "and takes a Bloated off its feet")
	check(done.so_far("kicks") == k0 + 1, "one more towards the hundred")
	p.ai = true
	var aim0: Vector3 = p._aim
	p._aim = dir
	p._kick()
	p._aim = aim0
	p.ai = false
	await _wait(8)
	check(done.so_far("kicks") == k0 + 1, "but not a helper's")
	await _wait(80)
	var moved := 99.0
	if is_instance_valid(b) and b.hp > 0:
		var now: Vector3 = b.rig.ragdoll_centre() if b.state == &"Ragdoll" else b.global_position
		moved = (now - from).dot(dir)
	check(moved > 1.5, "it goes some way down the beach (%.1f m; 99: into the sea)" % moved)
	print("ALL PASS" if fails == 0 else "FAILED %d" % fails)
	quit(1 if fails > 0 else 0)
