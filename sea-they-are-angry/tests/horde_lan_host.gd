extends SceneTree
# The host's half of the fast game's LAN test (tests/run_horde_lan.sh): hosts, starts,
# and checks that the other machine's keeper walks, shoots and builds here.

var fails := 0

func check(c: bool, w: String) -> void:
	print(("PASS  host: " if c else "FAIL  host: ") + w)
	if not c:
		fails += 1

func _init() -> void:
	_go.call_deferred()

func _until(cond: Callable, frames: int) -> bool:
	for i in frames:
		if cond.call():
			return true
		await physics_frame
	return cond.call()

func _go() -> void:
	var splash := root.get_node_or_null("StudioSplash")
	if splash != null:
		splash.queue_free()
	var Net = root.get_node("Net")
	var HNet = root.get_node("HordeNet")
	for i in 20:
		await physics_frame
	Net.fast = true
	var Done = root.get_node("Achievements")
	Done.forget()
	load("res://scenes/finds/finds.gd").forget()
	check(Net.host("Callum") == "", "hosting")
	check(await _until(func(): return Net.lobby.size() == 2, 3600), "the other machine is in the lobby")
	# This one likes it fast.
	load("res://scenes/horde/horde.gd").frenzy = true
	Net.set_pace(true)
	for i in 30:
		await physics_frame
	Net.start_game(false)
	check(await _until(func(): return current_scene != null and current_scene.get("swarm") != null and current_scene.swarm != null and current_scene.is_node_ready(), 3600), "the town loads")
	var g = current_scene
	g.phase_t = 9999.0
	check(g.fighters.size() == 2 and g.seats.size() == 1, "two keepers, one of them played here")
	check(HNet.is_host() and g.authority(), "this machine decides")
	var other = g.fighters[1]
	var x0: float = other.global_position.x
	check(await _until(func(): return other.global_position.x > x0 + 2.0, 1800), "the other keeper walks (%.1f m east)" % (other.global_position.x - x0))
	# The first wave waits for whoever's still loading, and for nobody else.
	check(HNet.waiting_for() == "", "everybody's in the town")
	HNet._in.clear()
	var t0: float = g.phase_t
	for i in 20:
		await physics_frame
	check(HNet.waiting_for() == String(Net.lobby[1]["name"]) and g.phase_t == t0, "with %s still loading, the first wave waits" % HNet.waiting_for())
	HNet._there = HNet.LATE + 1.0
	for i in 20:
		await physics_frame
	check(HNet.waiting_for() == "" and g.phase_t < t0, "but not for ever")
	# The sea off the quay comes to the boil, and one climbs out of it.
	var wall = g.field.fronts[0][0]
	var up = g.swarm.come_ashore("drowned", (wall.from + wall.to) * 0.5, wall, false, 1.0)
	g.boil(Vector3((wall.from + wall.to) * 0.5, -0.35, 8.0), Vector2(3.0, 1.3), 3.0)
	check(up != null and up.state == 0, "one's on its way up the quay wall")
	check(await _until(func(): return up.state != 0, 900) and up.pos.y > 1.2, "and over the top of it")
	up.speed = 0.0
	for i in 60:
		await physics_frame
	g.swarm.clear()
	for i in 30:
		await physics_frame
	# Something for it to shoot.
	var m = g.swarm.spawn("drowned", other.global_position + Vector3(7.0, 0.0, 0.0))
	m.speed = 0.0
	check(await _until(func(): return m.state >= 6, 1800), "its shots kill here")
	check(m.last_by == 1 and other.kills == 1, "and the kill is its own")
	# A place to build: the client asks when it sees the scrap. (What the dead dropped is
	# worth nothing here, or whoever walked over it would upset the sum.)
	for it: Dictionary in g.loot.items:
		it["value"] = 0
	g.scrap = 50
	check(await _until(func(): return g.build.built.size() == 1, 1800), "it builds a barricade here")
	check(g.scrap == 47, "for the crew's scrap (%d)" % g.scrap)
	if not g.build.built.is_empty():
		g.build.damage(g.build.built[0], g.build.built[0].max_hp * 0.5)
	# The boarded store behind the pub, what's in it, and what the crew's done.
	for b in get_nodes_in_group("boarded"):
		b.hurt(1000.0)
	load("res://scenes/finds/finds.gd").take("bottle_hold", other)
	Done.earn("WAVE_4")
	Done.earn("NOT_A_MARK", 0)
	Done.earn("THE_BOOT", 1)
	Done.count("pops", 5)
	for i in 30:
		await physics_frame
	for i in 7:
		g.folk.drown(i)
	check(g.phase == "lost", "the run ends")
	for i in 90:
		await physics_frame
	print("ALL PASS" if fails == 0 else "FAILED %d" % fails)
	quit(1 if fails > 0 else 0)
