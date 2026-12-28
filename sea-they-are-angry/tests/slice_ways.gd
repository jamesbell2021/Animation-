extends SceneTree
## Getting through the town (docs/HOLD_THE_TOWN.md): whatever comes up out of the sea, big
## or small and at the far end of the quay, gets to whoever it's after; two that meet in a
## narrow place don't stand there face to face; and one that has lost its way where nobody's
## looking goes back to the sea and comes up again somewhere else, so a wave always ends.
##   godot --headless --path . --script res://tests/slice_ways.gd

var fails := 0

func check(c: bool, w: String) -> void:
	print(("PASS  " if c else "FAIL  ") + w)
	if not c:
		fails += 1

func _init() -> void:
	_go.call_deferred()

func _stand(_g: Node, f: Node) -> Dictionary:
	var c: Dictionary = load("res://scenes/horde/horde_input.gd").blank()
	c["aim"] = f.aim
	return c

func _wait(n: int) -> void:
	for i in n:
		await physics_frame

func _go() -> void:
	var splash := root.get_node_or_null("StudioSplash")
	if splash != null:
		splash.queue_free()
	var script = load("res://scenes/horde/horde.gd")
	script.local_players = 1
	script.quick = false
	script.frenzy = false
	change_scene_to_file("res://scenes/horde/horde.tscn")
	await process_frame
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.get("swarm") != null:
			break
	var g := current_scene
	g.pilot = _stand
	await _wait(6)
	for f in g.fighters:
		f.max_hp = 1000000
		f.hp = 1000000
	g.phase = "breath"
	g.phase_t = 999.0
	# (The seven are indoors: nobody to be carried off on the way.)
	for v in g.folk.all:
		v.state = g.folk.INSIDE
	_made_again(g)
	await _from_the_end(g)
	await _face_to_face(g)
	await _lost(g)
	paused = false
	print("ALL PASS" if fails == 0 else "FAILED: %d" % fails)
	quit(1 if fails > 0 else 0)

# The map of the ways made again while a flood's being worked out by it, on another thread.
func _made_again(g: Node) -> void:
	var field = g.field
	field.finish()
	var right: PackedInt32Array = field.solve(field._first, field._to, field._step, field.built, field.kirk_cells())
	var wrong := 0
	for i in 40:
		field.ask(&"to_kirk", field.kirk_cells())
		OS.delay_usec(300 * (i % 8))
		field.survey()
		field.finish()
		if field.to_kirk != right:
			wrong += 1
	check(wrong == 0 and right.size() == field.open.size(), "the ways can be worked out again in the middle of a flood (%d of 40 came out wrong)" % wrong)

func _clear(g: Node, keeper: Vector3) -> void:
	g.swarm.clear()
	for f in g.fighters:
		f.global_position = keeper
		f.velocity = Vector3.ZERO
	await _wait(40)

# One of every kind, and more of the drowned, up the wall at the quay's far west end, where the
# way along to the rest of it's a yard wide.
func _from_the_end(g: Node) -> void:
	await _clear(g, Vector3(-17.0, 1.3, 2.6))
	var kinds := ["drowned", "crab", "squid", "drowned", "bloated", "drowned", "smotherer"]
	var girths := []
	for k in kinds:
		girths.append(float(g.swarm.KINDS[k]["girth"]))
	var places: Array = g.field.abreast(0, girths, [], 0.0, g._rng)
	check(places.size() == kinds.size(), "there's room for seven of them along the quay's west end (%d)" % places.size())
	for i in places.size():
		g.swarm.come_ashore(kinds[i], places[i][0], places[i][1], false, 1.0)
	var there := {}
	var slow := 0
	for i in 60 * 45:
		await physics_frame
		# (One of them bursting among the rest can be a knack earned: the game waits for it.)
		if g.picking():
			g.choose(0, 1)
		for f in g.fighters:
			f.global_position = Vector3(-17.0, 1.3, 2.6)
		for m in g.swarm.mobs:
			if Geo.flat_dist(m.pos, Vector3(-17.0, 0.0, 2.6)) < 5.0:
				there[m.id] = m.kind
		if there.size() >= kinds.size():
			slow = i / 60
			break
	check(there.size() == kinds.size(), "and every one of them gets to a keeper fifteen metres along it (%d of %d, %d s)" % [there.size(), kinds.size(), slow])

# Two crabs, the broadest of them, in a close no wider than they are, each wanting to be where
# the other's come from. (Neither would give way, once, and there they stood.)
func _face_to_face(g: Node) -> void:
	await _clear(g, Vector3(30.0, 1.5, -9.0))
	var swarm = g.swarm
	var a = swarm.spawn("bloated", Vector3(-9.0, 1.3, -3.4), true)
	var b = swarm.spawn("crab", Vector3(-9.0, 1.3, -6.2), false)
	for i in 60 * 16:
		await physics_frame
		if g.picking():
			g.choose(0, 1)
		# (Round by the quay's the way to the keeper for the crab: held to it here.)
		for f in g.fighters:
			f.global_position = Vector3(-9.0, 1.3, 6.0)
		if a.pos.z < -7.6 and b.pos.z > -2.0:
			break
	check(a.pos.z < -7.6 and b.pos.z > -2.0, "two that meet in a narrow close get past one another (%.1f and %.1f)" % [a.pos.z, b.pos.z])

func _lost(g: Node) -> void:
	await _clear(g, Vector3(30.0, 1.5, -9.0))
	var swarm = g.swarm
	var far = swarm.spawn("drowned", Vector3(-30.0, 1.3, 1.5), false)
	var near = swarm.spawn("drowned", Vector3(22.0, 1.5, -9.0), false)
	for m in [far, near]:
		m.speed = 0.0
	await _wait(30)
	for m in [far, near]:
		m.rest_t = swarm.LOST_AFTER - 0.5
	g.wave = 3
	g._plan = []
	g._coming = []
	g._spawn_t = 0.0
	g.phase = "wave"
	var again := false
	for i in 60 * 12:
		await physics_frame
		if g.picking():
			g.choose(0, 1)
		if g.phase != "wave":
			break
		for m in swarm.mobs:
			if m != far and m != near:
				again = true
		if again:
			break
	check(not swarm.mobs.has(far) and swarm.mobs.has(near), "one that's lost its way out of sight goes back to the sea; one by a keeper doesn't")
	check(again and g.phase == "wave", "and it comes up again out of the sea before the wave's done")
