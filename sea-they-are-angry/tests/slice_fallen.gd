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
	await _cut_short(main, p)
	print("\n%s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)

# The ground under them, by the mesh they stand on (Terrain.height_at can be a hand out).
func _floor(p: Player) -> float:
	var q := PhysicsRayQueryParameters3D.create(p.global_position + Vector3(0.0, 1.0, 0.0), p.global_position - Vector3(0.0, 2.0, 0.0), 1)
	var hit := p.get_world_3d().direct_space_state.intersect_ray(q)
	return (hit["position"] as Vector3).y if not hit.is_empty() else INF

# Do they stand on the ground: their own feet find it within six centimetres below them,
# and they aren't down in it? (Not by a ray down the middle of them: on the lip of a rock
# they stand with the slope against one side of a rounded foot, and nothing under the rest.)
func _stands(p: Player) -> bool:
	return p.test_move(p.global_transform, Vector3.DOWN * 0.06) and p.global_position.y > _floor(p) - 0.06

func _up_again(p: Player) -> void:
	for i in 500:
		await physics_frame
		if not p.rig.is_ragdoll():
			break
	await _wait(20)

# Whatever they were in the middle of, a blow ends it: once they're up they're where they
# were knocked to, and solid.
func _cut_short(main: Node, p: Player) -> void:
	main.begin_run(false, 1)
	await _wait(2)
	check(get_nodes_in_group("player").size() == 1, "a run begun is begun once: there's one of them, not two")
	var mask := p.collision_mask
	p.hp = 100
	p.global_position = Vector3(45.0, Terrain.height_at(45.0, 3.0), 3.0)
	await _wait(30)
	p.scramble(p.global_position + Vector3(0.0, 0.0, 2.6))
	await _wait(12)
	check(p.is_vaulting(), "halfway over something")
	p.knock(Vector3(3.4, 1.6, 0.0) * Player.RAG_MASS, 1.2)
	await _wait(60)
	var lay := p.rig.ragdoll_centre()
	await _up_again(p)
	await _wait(60)
	check(not p.is_vaulting() and p.collision_mask == mask and Geo.flat_dist(p.global_position, lay) < 1.8,
		"knocked off it, they get up where they fell, solid, and aren't put back to finish it (%.1f m from where they lay)" % Geo.flat_dist(p.global_position, lay))
	var stood := absf(p.global_position.y - _floor(p))
	check(stood < 0.06, "and stand on the ground there (%.0f cm off it)" % (stood * 100.0))
	# Into the sea: under, and thrown back up, to get up from there.
	for off: Array in [[Vector3(48.5, 0.0, -9.0), Vector3(0.0, 0.0, -1.0), "the beach"], [Vector3(48.5, 0.0, 13.0), Vector3(0.0, 0.0, 1.0), "the south shore"], [Vector3(-9.0, 0.0, 3.0), Vector3(-1.0, 0.0, 0.0), "the lighthouse's rock"]]:
		p.hp = 100
		# The last of the dry land that way, and a step back from it.
		var out: Vector3 = off[1]
		var stand: Vector3 = off[0]
		while Terrain.walkable(stand.x, stand.z) and stand.distance_to(off[0]) < 40.0:
			stand += out * 0.25
		stand -= out * 0.9
		p.global_position = Vector3(stand.x, Terrain.height_at(stand.x, stand.z) + 0.05, stand.z)
		await _wait(30)
		p.knock((out * 9.0 + Vector3(0.0, 2.6, 0.0)) * Player.RAG_MASS, 0.6)
		var wet := 0
		var dry := 0.0
		var was := Vector3.INF
		for i in 700:
			await physics_frame
			# (As it's about to be drawn. The ground shoves a part of a body out of it, half a metre
			# in a step now and then, and Limp puts it back before anybody sees: _hold_root.)
			await process_frame
			var c := p.rig.bone_position("hips") if p.rig.is_limp() else Vector3.INF
			if p._under > 0.0:
				# (And a wave throws them up: that one step's meant.)
				wet += 1
				c = Vector3.INF
			elif was != Vector3.INF and c != Vector3.INF and was.y > Terrain.SEA_LEVEL + 0.2:
				dry = maxf(dry, c.distance_to(was))
			was = c
			if i > 60 and not p.rig.is_ragdoll():
				break
		await _wait(30)
		# (On ground a keeper can walk on, that is: it may be over their ankles.)
		check(wet > 40 and not p.rig.is_ragdoll() and Terrain.walkable(p.global_position.x, p.global_position.z) and _stands(p) and dry < 0.3,
			"knocked off %s (%.0f, %.0f) into the sea, it has them %.1f s, throws them back, and they get up at (%.0f, %.1f, %.0f) (%.2f m in a frame at most)" % [off[2], stand.x, stand.z, wet / 60.0, p.global_position.x, p.global_position.y, p.global_position.z, dry])
	# Gone down on a ladder, and got up: at the foot of it, or wherever they fell; not on it.
	p.global_position = Vector3(45.0, Terrain.height_at(45.0, 3.0), 3.0)
	await _wait(20)
	p.climb(p.global_position + Vector3(0.0, 3.0, 0.2), 1.6)
	await _wait(60)
	var up := p.global_position.y
	p.go_down()
	await _wait(90)
	p.revive(0.5)
	await _up_again(p)
	await _wait(60)
	check(up > 2.2 and p.global_position.y < 2.0 and absf(p.global_position.y - _floor(p)) < 0.06, "gone down on a ladder, they aren't back on it once they're got up (were %.1f m up, now at %.2f)" % [up, p.global_position.y])
