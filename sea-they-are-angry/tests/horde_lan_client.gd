extends SceneTree
# The client's half of the fast game's LAN test (tests/horde_lan_host.gd).

var fails := 0
var built_asked := false

func check(c: bool, w: String) -> void:
	print(("PASS  client: " if c else "FAIL  client: ") + w)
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

# Walk east; shoot whatever's about.
func _pilot(game: Node, f: Node) -> Dictionary:
	var c: Dictionary = load("res://scenes/horde/horde_input.gd").blank()
	var m = game.swarm.nearest(f.global_position, 20.0)
	if m != null:
		var to: Vector3 = m.pos - f.global_position
		to.y = 0.0
		c["aim"] = to.normalized()
		c["fire"] = true
	elif f.global_position.x < 8.0:
		c["move"] = Vector2(1.0, 0.0)
	return c

func _go() -> void:
	var splash := root.get_node_or_null("StudioSplash")
	if splash != null:
		splash.queue_free()
	var Net = root.get_node("Net")
	var HNet = root.get_node("HordeNet")
	for i in 30:
		await physics_frame
	Net.fast = true
	var Done = root.get_node("Achievements")
	var Finds_ = load("res://scenes/finds/finds.gd")
	Done.forget()
	Finds_.forget()
	check(Net.join("127.0.0.1", "Ewan") == "", "joining 127.0.0.1")
	check(await _until(func(): return Net.lobby.size() == 2, 3600), "in the host's lobby")
	check(await _until(func(): return bool(Net.lobby[0].get("frenzy", false)), 600), "where it says it's to be the frenzy")
	check(await _until(func(): return current_scene != null and current_scene.get("swarm") != null and current_scene.swarm != null and current_scene.is_node_ready(), 7200), "the town loads when the host starts")
	var g = current_scene
	g.pilot = _pilot
	check(g.fighters.size() == 2 and g.seats.size() == 1 and g.seats[0].slot == 1, "two keepers; this machine plays the second")
	check(HNet.is_client() and not g.authority() and g.swarm.puppet, "the host decides; the creatures here are its")
	check(g.frenzy and g.swarm.frenzy, "at the host's pace")
	check(await _until(func(): return not get_nodes_in_group("churn").is_empty(), 3600), "the sea boils here where it does there")
	check(await _until(func(): return g.swarm.mobs.size() >= 1, 3600), "the host's creature shows here")
	var up = g.swarm.mobs[0]
	var low: float = up.body.global_position.y
	check(low < 1.0, "coming up out of the water (%.1f m)" % low)
	check(await _until(func(): return is_instance_valid(up.body) and up.body.global_position.y > 1.2, 1200), "till it stands on the quay")
	check(await _until(func(): return g.swarm.kills >= 1, 3600), "and dies here when it dies there")
	check(await _until(func(): return g.scrap == 50, 3600), "the crew's scrap comes from the host (%d)" % g.scrap)
	var f = g.seats[0]
	# The pause menu. The town goes on behind it, but the mouse and the keys are the menu's.
	var menu = g.get_children().filter(func(c): return c.get_script() != null and c.get_script().resource_path.ends_with("/ui/pause.gd"))[0]
	g.pilot = func(_g, _f):
		var c: Dictionary = load("res://scenes/horde/horde_input.gd").blank()
		c["fire"] = true
		return c
	g.cam.toggle(0)
	for i in 5:
		await physics_frame
	check(g.cam.looking(0) and g.cam.has_mouse and f.ctl["fire"], "in the third person the mouse is the view's, and it fires")
	menu.toggle()
	for i in 8:
		await physics_frame
	check(menu._panel.visible and not paused and not g.cam.has_mouse and not f.ctl["fire"], "the pause menu up: the mouse is let go, and a click on the menu fires nothing")
	check(not menu._note.visible, "and it says nothing of days, which this game hasn't got")
	menu.toggle()
	for i in 8:
		await physics_frame
	check(not menu._panel.visible and g.cam.has_mouse and f.ctl["fire"], "put away: the mouse is the view's again")
	for i in 2:
		g.cam.toggle(0)
	g.pilot = _pilot
	# (By them, wherever there's nothing standing on the quay already.)
	var cells: Array = []
	for by: Vector3 in [Vector3(0, 0, 3), Vector3(0, 0, -3), Vector3(3, 0, 2), Vector3(-3, 0, 2), Vector3(3, 0, -2), Vector3(-3, 0, -2), Vector3(5, 0, 0), Vector3(-5, 0, 0)]:
		cells = g.build.cells_for("barricade", f.global_position + by, false)
		if g.build.why_not("barricade", cells, 50, 1.0) == "":
			break
	HNet.send_build("barricade", cells[0], false)
	check(await _until(func(): return g.build.built.size() == 1, 1800), "a barricade asked for is built on both")
	check(await _until(func(): return not g.build.built.is_empty() and not g.build.built[0].courses[2].visible, 600) and g.build.built[0].courses[1].visible, "and what's broken off it there is off it here")
	var kegs = null
	for n in g.get_tree().get_nodes_in_group("boarded"):
		kegs = n
	if kegs == null:
		for n in g.find_children("KegStore", "", true, false):
			kegs = n
	check(await _until(func(): return kegs != null and kegs.open, 600), "the boards the host broke in are down here")
	check(await _until(func(): return Finds_.has("bottle_hold"), 300) and get_nodes_in_group("finds").all(func(f): return f.id != "bottle_hold"), "and what was behind them is in this logbook")
	check(await _until(func(): return Done.has("WAVE_4") and Done.so_far("pops") == 5, 300), "what the crew's done is done here too")
	check(Done.has("THE_BOOT") and not Done.has("NOT_A_MARK"), "each keeper's own is theirs")
	menu.toggle()
	check(await _until(func(): return g.phase == "lost", 3600), "the end comes from the host")
	for i in 8:
		await physics_frame
	check(not menu._panel.visible, "and puts the pause menu away")
	check(await _until(func(): return g.folk.living() == 0, 600) and g.lost_to == "folk", "and the seven are gone here too")
	print("ALL PASS" if fails == 0 else "FAILED %d" % fails)
	quit(1 if fails > 0 else 0)
