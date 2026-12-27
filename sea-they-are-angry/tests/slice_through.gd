extends SceneTree
## Nothing goes through anything: creatures go over a fence and round a house, never through,
## whether they're coming or going; the camp's gate stands open and solid; one knocked flat gets
## up where it landed; the dead lie, go out and melt away; and nobody stands in them, nor in
## one another.
## Run: godot --headless --path . --script res://tests/slice_through.gd

var fails := 0
var passes := 0
var main
var T

func check(ok: bool, what: String) -> void:
	if ok:
		passes += 1
		print("PASS  ", what)
	else:
		fails += 1
		print("FAIL  ", what)

func _init() -> void:
	_go.call_deferred()

func _wait(n: int) -> void:
	for i in n:
		await physics_frame

func _until(f: Callable, frames: int) -> bool:
	for i in frames:
		if f.call():
			return true
		await physics_frame
	return f.call()

func _at(x: float, z: float) -> Vector3:
	return Vector3(x, T.height_at(x, z), z)

# One of them, ashore and about its business, at `at`.
func _bring(what: String, at: Vector3, about: StringName) -> Node:
	var e = load("res://scenes/enemies/%s.gd" % what).new()
	e.lighthouse = main.lighthouse
	e.position = at
	main.get_node("Enemies").add_child(e)
	e._in_water = false
	e.change_state(about)
	e.global_position = at
	return e

# Which of these of its bones are in something solid.
func _in_something(e: Node, bones: Array) -> String:
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	for b: String in bones:
		if e.rig.skeleton.find_bone(b) < 0:
			continue
		var q := PhysicsPointQueryParameters3D.new()
		q.position = e.rig.bone_position(b)
		q.collision_mask = 4
		var hit := space.intersect_point(q, 1)
		if not hit.is_empty():
			return "%s in %s" % [b, hit[0]["collider"].name]
	return ""

const MIDDLE := ["hips", "spine", "chest", "neck", "head", "body"]

# What's been seen of the one being watched: what it went through, how high it got off the
# ground, how far its nose went up.
var saw := {}

func _watch(e: Node) -> void:
	if String(saw.get("through", "")) == "":
		saw["through"] = _in_something(e, MIDDLE)
	saw["top"] = maxf(float(saw.get("top", 0.0)), e._lift())
	saw["nose"] = maxf(float(saw.get("nose", 0.0)), e._tipped)

func _go() -> void:
	T = load("res://scenes/util/terrain.gd")
	var splash := root.get_node_or_null("StudioSplash")
	if splash != null:
		splash.queue_free()
	root.get_node("Players").helpers = true
	root.get_node("Run").story_next = true
	change_scene_to_file("res://scenes/main.tscn")
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.get("player") != null:
			break
	await _wait(30)
	main = current_scene
	var cycle := root.get_node("Cycle")
	cycle._enter(2)
	await _wait(5)
	cycle.running = false
	main.spawner._queue.clear()
	main.spawner._pending.clear()
	var p = main.player
	var helper: Node = null
	for k in get_nodes_in_group("player"):
		if k.ai:
			if helper == null:
				helper = k
			for c in k.get_children():
				if c.name == "KeeperAI":
					c.set_physics_process(false)
			k.global_position = _at(6.0 + 2.0 * float(k.idx), 8.0)
	p.max_hp = 100000
	p.hp = 100000
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state

	# ---- the camp's gate ----
	var gate: Vector2 = T.camp_gate()
	var body := CapsuleShape3D.new()
	body.radius = 0.4
	body.height = 1.5
	var fit := PhysicsShapeQueryParameters3D.new()
	fit.shape = body
	fit.collision_mask = 4
	var tight := ""
	for i in 17:
		for side: float in [-0.7, 0.0, 0.7]:
			var at := _at(gate.x - 2.0 + 0.25 * float(i), gate.y + side)
			fit.transform = Transform3D(Basis.IDENTITY, at + Vector3(0.0, 1.0, 0.0))
			var hit := space.intersect_shape(fit, 1)
			if not hit.is_empty():
				tight = "%s at %.1f, %.1f" % [hit[0]["collider"].name, at.x, at.z]
	check(tight == "", "the camp's gate stands open, with room to come through %s" % tight)
	var leaves := 0
	for n in main.find_children("GateLeaf*", "StaticBody3D", true, false):
		var q := PhysicsPointQueryParameters3D.new()
		q.position = n.global_position
		q.collision_mask = 4
		if not space.intersect_point(q, 1).is_empty():
			leaves += 1
	check(leaves == 2, "and its two leaves are to be walked round (%d)" % leaves)

	# ---- over the wire ----
	p.global_position = _at(48.0, -2.6)
	p.velocity = Vector3.ZERO
	var sq = _bring("squid", _at(48.0, -8.4), &"Stalk")
	saw = {}
	var over := await _until(func() -> bool:
		_watch(sq)
		return sq.global_position.z > -4.6 and sq._vault == null, 700)
	check(over and saw["top"] > 1.9, "a squid after someone in the camp goes over the wire (%.1f m up)" % saw["top"])
	check(saw["through"] == "", "over it, and never through %s" % saw["through"])
	check(saw["nose"] > 0.8, "up the face of it nose first (%.1f)" % saw["nose"])
	check(await _until(func(): return p.hp < 100000, 400), "and it has them")
	sq.queue_free()

	# ---- round a house ----
	var hut: Node3D = null
	for s in get_nodes_in_group("structures"):
		if s.id == "quarters":
			hut = s
	var h: Vector3 = hut.global_position
	p.global_position = _at(h.x, h.z + 5.0)
	p.velocity = Vector3.ZERO
	p.hp = 100000
	sq = _bring("squid", _at(h.x + 0.4, h.z - 2.9), &"Stalk")
	saw = {}
	var had := await _until(func() -> bool:
		_watch(sq)
		return p.hp < 100000, 1500)
	check(had and saw["through"] == "", "with a hut between them it comes round, not through it %s" % saw["through"])
	sq.queue_free()
	await _wait(3)

	# ---- and back to the sea ----
	p.global_position = _at(-20.0, 0.0) if T.walkable(-20.0, 0.0) else _at(0.0, 5.0)
	var fence: Node3D = null
	for s in get_nodes_in_group("structures"):
		if s.id == "fence" and absf(s.length - 2.5) < 0.1 and s.global_position.x > 8.0:
			fence = s
	var out := Vector3(fence.global_position.x, 0.0, fence.global_position.z).normalized()
	for what: String in ["bloated", "smotherer", "squid", "crab"]:
		var from := fence.global_position - out * 2.2
		var e = _bring(what, _at(from.x, from.z), &"Approach")
		var hp0: int = fence.hp
		e.on_dawn()
		saw = {}
		var gone := await _until(func() -> bool:
			if not is_instance_valid(e) or e.is_queued_for_deletion():
				return true
			_watch(e)
			return e._in_water, 1500)
		check(gone and saw["through"] == "" and saw["top"] > 0.4 and fence.hp == hp0, "at dawn a %s goes back over the stakes into the sea (%.1f m up) %s" % [what, saw["top"], saw["through"]])
		if is_instance_valid(e):
			e.queue_free()
		await _wait(2)

	# ---- knocked flat ----
	for what: String in ["squid", "smotherer"]:
		var at := _at(46.0, 3.0)
		var e = _bring(what, at, &"Approach")
		e.speed = 0.0
		await _wait(4)
		e.global_position = at
		e.knock_down(Vector3(5.0, 3.0, 0.0), 0.8)
		saw = {"lay": at}
		await _until(func() -> bool:
			if e.state == &"Ragdoll":
				saw["lay"] = e.rig.ragdoll_centre()
			return e.state != &"Ragdoll" and e.state_t < 0.5, 400)
		var up: Vector3 = e.global_position
		var lay: Vector3 = saw["lay"]
		check(lay.x > at.x + 0.8 and Vector2(up.x - lay.x, up.z - lay.z).length() < 1.1, "a %s knocked flat goes %.1f m, and gets up where it lies (%.1f m off)" % [what, lay.x - at.x, Vector2(up.x - lay.x, up.z - lay.z).length()])
		e.queue_free()
		await _wait(2)
	# Up again with a keeper standing over it, it isn't solid till they've gone; and knocked flat
	# a second time before they have, nothing solid stands up out of it where it lies.
	var again = _bring("smotherer", _at(46.0, 3.0), &"Approach")
	again.speed = 0.0
	await _wait(4)
	again.global_position = _at(46.0, 3.0)
	again.knock_down(Vector3(1.0, 2.0, 0.0), 0.3)
	saw = {"up": false, "post": 0, "lay": 0}
	await _until(func() -> bool:
		p.hp = 100000
		p.global_position = again.global_position
		p.velocity = Vector3.ZERO
		return again.state != &"Ragdoll" and again.state != &"GetUp", 600)
	saw["up"] = again.collision_layer == 0
	again.knock_down(Vector3(1.0, 2.0, 0.0), 0.8)
	await _until(func() -> bool:
		p.hp = 100000
		p.global_position = _at(40.0, 3.0)
		p.velocity = Vector3.ZERO
		if again.state == &"Ragdoll":
			saw["lay"] += 1
			saw["post"] += int(again.collision_layer != 0)
		return saw["lay"] > 0 and again.state != &"Ragdoll" and again.state != &"GetUp" and again.collision_layer != 0, 600)
	check(saw["up"] and saw["lay"] > 20 and saw["post"] == 0 and again.collision_layer != 0, "one that's up under a keeper's feet waits to be solid, and flat again it's nothing to walk into (%d of %d steps)" % [saw["post"], saw["lay"]])
	again.queue_free()
	await _wait(2)

	# ---- the dead ----
	var dead = _bring("smotherer", _at(45.0, 3.4), &"Approach")
	await _wait(4)
	dead.take_damage(500, Vector3(1.0, 0.0, 0.0), p)
	check(dead.is_in_group("fallen") and not dead.is_in_group("enemies"), "a dead one is one of the fallen")
	await _wait(75)
	var lit := 0
	for e in dead._eyes:
		lit += int(e.visible)
	check(dead._eyes.size() == 2 and lit == 0, "the light's gone out of its eyes")
	# A helper with nothing to do, set down in the middle of it.
	var mind = helper.get_node("KeeperAI")
	var c: Vector3 = dead.rig.ragdoll_centre()
	helper.global_position = _at(c.x, c.z) + Vector3(0.0, 0.05, 0.0)
	helper.velocity = Vector3.ZERO
	mind._task = ""
	mind._route.clear()
	mind._goal = Vector3.INF
	check(dead.step_off(helper.global_position, 0.4) != Vector3.ZERO, "a helper set down in it is standing in it")
	mind.set_physics_process(true)
	for i in 90:
		mind._think = 9.0
		await physics_frame
	check(dead.step_off(helper.global_position, 0.4) == Vector3.ZERO, "and steps off it")
	# On their way past it, they go round.
	c = dead.rig.ragdoll_centre()
	helper.global_position = _at(c.x - 3.0, c.z + 0.05)
	mind._go(_at(c.x + 3.0, c.z))
	var nearest := INF
	var there := false
	for i in 240:
		mind._think = 9.0
		if not is_instance_valid(dead):
			break
		nearest = minf(nearest, Vector2(helper.global_position.x - c.x, helper.global_position.z - c.z).length())
		if helper.global_position.x > c.x + 2.2:
			there = true
			break
		await physics_frame
	check(there and nearest > 0.45, "one bound past it goes round it (%.2f m from its middle)" % nearest)
	mind.set_physics_process(false)
	saw = {"going": 0.0}
	await _until(func() -> bool:
		if not is_instance_valid(dead):
			return true
		var f = dead.rig.mesh.get_instance_shader_parameter("fade")
		saw["going"] = maxf(saw["going"], float(f) if f != null else 0.0)
		return false, 700)
	check(not is_instance_valid(dead) and saw["going"] > 0.9, "and then it melts away (%.2f), and is gone" % saw["going"])

	# ---- elbow room ----
	# Two of them set down in the same place, both making for the same thing.
	var pair := []
	for i in 2:
		pair.append(_bring("bloated", _at(-15.0, 0.6), &"Approach"))
	await _wait(100)
	saw = {"near": INF}
	for i in 120:
		saw["near"] = minf(saw["near"], Geo.flat_dist(pair[0].global_position, pair[1].global_position))
		await physics_frame
	check(saw["near"] > 0.7, "two creatures in the same place come apart, and stay so (%.2f m)" % saw["near"])
	var come := minf(Geo.flat_dist(pair[0].global_position, _at(-15.0, 0.6)), Geo.flat_dist(pair[1].global_position, _at(-15.0, 0.6)))
	for e in pair:
		e.queue_free()
	await _wait(2)
	check(come > 1.4, "and both get on (%.1f m)" % come)
	var minds := []
	for k in get_nodes_in_group("player"):
		if k.ai:
			minds.append(k.get_node("KeeperAI"))
	for m in minds:
		m._task = ""
		m._task_target = null
		m._route.clear()
		m._goal = Vector3.INF
		m.set_physics_process(true)
	var a = minds[0].keeper
	var b = minds[1].keeper
	# One spot, and both of them wanting it.
	a.global_position = _at(45.0, 3.0)
	b.global_position = _at(45.0, 5.0)
	var spot := _at(48.5, 4.0)
	for m in minds:
		m._think = 99.0
		m._go(spot)
	await _wait(150)
	var off := Geo.flat_dist(a.global_position, b.global_position)
	check(off > 0.5 and minds[0]._arrived() and minds[1]._arrived(), "two helpers bound for one spot stand beside each other at it (%.2f m)" % off)
	# Head on.
	a.global_position = _at(44.0, 4.0)
	b.global_position = _at(50.0, 4.0)
	minds[0]._go(_at(50.0, 4.0))
	minds[1]._go(_at(44.0, 4.0))
	saw = {"near": INF}
	var past := await _until(func() -> bool:
		saw["near"] = minf(saw["near"], Geo.flat_dist(a.global_position, b.global_position))
		return a.global_position.x > 49.0 and b.global_position.x < 45.0, 300)
	check(past and saw["near"] > 0.45, "two who meet head on go by each other (%.2f m)" % saw["near"])
	# On top of the person playing: it's the helper that moves.
	for m in minds:
		m._route.clear()
		m._goal = Vector3.INF
	p.global_position = _at(47.0, 6.5)
	p.velocity = Vector3.ZERO
	await _wait(10)
	var stood: Vector3 = p.global_position
	a.global_position = stood + Vector3(0.1, 0.0, 0.0)
	await _wait(60)
	check(Geo.flat_dist(a.global_position, p.global_position) > 0.5 and Geo.flat_dist(p.global_position, stood) < 0.03, "a helper makes room for the person playing, and not the other way about (%.2f m)" % Geo.flat_dist(a.global_position, p.global_position))
	# And there's no sense in both of them going for the same thing.
	var thing = minds[0]._nearest_scavenge(true)
	if thing != null:
		minds[0]._set_task("gather", thing, thing.global_position)
		minds[1]._set_task("", null, b.global_position)
		check(minds[1]._nearest_scavenge(true) != thing, "what one helper's gone for the other leaves to them")
	else:
		check(false, "something washed up on the holm to gather")

	print("%d passed, %d failed" % [passes, fails])
	print("ALL PASS" if fails == 0 else "FAILED: %d" % fails)
	quit(1 if fails > 0 else 0)
