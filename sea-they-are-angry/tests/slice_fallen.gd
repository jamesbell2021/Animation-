extends SceneTree
# Run: godot --headless --fixed-fps 60 --path sea-they-are-angry --script res://tests/slice_fallen.gd
# Knocked flat, a keeper of the story drops what's in their hands. It falls out of a limp
# fist, lies on the ground by them (a boathook stood straight up out of him and down through
# the beach), and it's in hand again once they're up. The lantern on the belt lies on the
# ground too, and not under it. (Hold the Town's is in slice_horde.)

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
	root.get_node("Run").story_next = true
	change_scene_to_file("res://scenes/main.tscn")
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.has_method("begin_run"):
			break
	var main = current_scene
	main.begin_run(false, 1)
	await _wait(30)
	var cyc = root.get_node("Cycle")
	cyc._enter(cyc.Phase.NIGHT)
	cyc.running = false
	var p: Player = main.player
	p.ai = false
	var arms = p.arsenal
	# The camp's yard, and the slope down from the lighthouse's door.
	for run: Array in [["hook", 40.0, 2.6, Vector3(3.2, 1.6, 0.8)], ["shotgun", 40.0, 2.6, Vector3(3.2, 1.6, -0.8)],
			["bow", 47.0, 3.0, Vector3(-3.4, 1.4, 0.0)], ["flamer", 40.0, 2.6, Vector3(2.0, 2.4, 0.6)], ["hook", 7.0, 4.0, Vector3(0.6, 1.8, 3.2)]]:
		var w: String = run[0]
		p.hp = p.max_hp if "max_hp" in p else 100
		p.global_position = Vector3(run[1], Terrain.height_at(run[1], run[2]), run[2])
		if w != "hook":
			arms.give(w)
		arms.select(w)
		await _wait(50)
		var thing: Node3D = p._hook_holder if w == "hook" else arms._models[w]
		p.knock((run[3] as Vector3) * Player.RAG_MASS, 1.8)
		var deepest := 0.0
		for i in 105:
			await physics_frame
			if p._carry._fallen != null:
				for e: Vector3 in p._carry._fallen._ends:
					deepest = maxf(deepest, Terrain.height_at(e.x, e.z) - e.y)
		var fell: Dropped = p._carry._fallen
		var high := INF
		var off := INF
		if fell != null:
			high = 0.0
			for e: Vector3 in fell._ends:
				high = maxf(high, e.y - Terrain.height_at(e.x, e.z))
			off = Geo.flat_dist((fell._ends[0] + fell._ends[1]) * 0.5, p.rig.ragdoll_centre())
		check(fell != null and fell.thing == thing and thing.is_visible_in_tree() and high < 0.35 and off < 2.2,
			"knocked flat at %.0f, %.0f, a keeper drops the %s: it lies by them (%.0f cm up, %.1f m off)" % [run[1], run[2], w, high * 100.0, off])
		check(deepest < 0.06, "and never goes through the ground (%.0f cm at most)" % (deepest * 100.0))
		var lamp: Vector3 = p._carry._bail.hang.global_position
		var up_by := lamp.y - Terrain.height_at(lamp.x, lamp.z)
		check(up_by > 0.02 and up_by < 0.5, "the lantern on the belt lies on it too (%.0f cm up)" % (up_by * 100.0))
		for i in 400:
			await physics_frame
			if not p.rig.is_ragdoll() and p._carry._fallen == null:
				break
		await _wait(60)
		var hand: Vector3 = p.rig.bone_position("hand.L" if w == "bow" else "hand.R")
		var from := thing.global_position.distance_to(hand)
		check(p._carry._fallen == null and thing.is_visible_in_tree() and from < 0.35, "and it's in hand again once they're up (%.0f cm from it)" % (from * 100.0))
	# Something else in hand while they're down: the one that fell isn't left lying.
	arms.select("shotgun")
	await _wait(40)
	p.knock(Vector3(2.0, 1.4, 0.4) * Player.RAG_MASS, 1.4)
	await _wait(60)
	var was: Node3D = arms._models["shotgun"]
	arms.select("hook")
	await _wait(12)
	check(not was.top_level and not was.is_visible_in_tree(), "changing what's in hand while they're down leaves nothing lying")
	await _wait(200)
	print("\n%s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)
