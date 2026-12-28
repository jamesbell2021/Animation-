extends SceneTree
# The host's half of the LAN test: run tests/run_lan.sh (it starts the client too).
# The two sides step along together: the host shows how far it's got in the store's
# rat poison (the client sees it in the state; nobody else touches it); the client says it's done by holding the
# "sprint" control (the host sees it in the input).

var fails := 0

func check(c: bool, w: String) -> void:
	print(("PASS  host: " if c else "FAIL  host: ") + w)
	if not c:
		fails += 1

func _init() -> void:
	_go.call_deferred()

func _wait(frames: int) -> void:
	for i in frames:
		await physics_frame

func _until(cond: Callable, frames: int) -> bool:
	for i in frames:
		if cond.call():
			return true
		await physics_frame
	return cond.call()

func _stage(n: int) -> void:
	root.get_node("Stock").set_amount("poison", 100 + n)

func _ack() -> bool:
	return await _until(func(): return root.get_node("Net").held(1, "sprint"), 3600)

func _unack() -> bool:
	return await _until(func(): return not root.get_node("Net").held(1, "sprint"), 3600)

# The run saved on this machine that's its player's own.
func _own(run: Dictionary) -> void:
	var f := FileAccess.open("user://run.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(run))

func _own_is(run: Dictionary) -> bool:
	return FileAccess.get_file_as_string("user://run.json") == JSON.stringify(run)

func _go() -> void:
	var Sv = root.get_node("SaveSys")
	if FileAccess.file_exists(Sv.LAN_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Sv.LAN_PATH))
	var Net = root.get_node("Net")
	var Run = root.get_node("Run")
	var Stk = root.get_node("Stock")
	var Cyc = root.get_node("Cycle")
	var Done = root.get_node("Achievements")
	Done.forget()
	load("res://scenes/finds/finds.gd").forget()
	check(Net.host("Morag") == "", "hosting on port %d" % Net.PORT)
	# The host's own story, half played, is nothing to do with what's played on the network.
	_own({"night": 5, "chapter": 1, "story": false})
	check(int(Sv.load_run().get("night", 0)) == 5, "a network's run saved by an older version can be gone on with")
	var story := {"night": 7, "chapter": 2, "story": true}
	_own(story)
	check(Sv.load_run().is_empty(), "the host's own story isn't offered")
	change_scene_to_file("res://scenes/main.tscn")
	await _wait(10)
	check(await _until(func(): return Net.lobby.size() == 2, 3600), "the client joins the lobby (%s)" % str(Net.lobby))
	Net.start_game(false)
	await _wait(5)
	var main = current_scene
	check(Run.active and main.players.size() == 3, "the run starts: three keepers")
	var me = main.players[0]
	var them = main.players[1]
	check(not me.remote and them.remote and main.players[2].ai, "keeper 1 is the host's, keeper 2 the client's, keeper 3 the computer's")
	check(main.director.players.size() == 1 and main.director.players[0] == me, "the host's screen follows only its own keeper")
	me.camera = null
	Cyc.running = false
	check(await _until(func(): return bool(Net.input_for(1).get("live", false)), 3600), "the client's controls are coming in")
	_stage(1)

	# 1: the client walks its keeper.
	var start: Vector3 = them.global_position
	check(await _ack(), "the client walked")
	check(them.global_position.x > start.x + 1.5, "and its keeper walked right here (%.1f m)" % (them.global_position.x - start.x))

	# 2: the world, as the host has it, on the client's screen.
	var b = load("res://scenes/enemies/bloated.gd").new()
	b.lighthouse = main.lighthouse
	b.position = Terrain.beach_point(0, 0.7)
	main.get_node("Enemies").add_child(b)
	await _wait(2)
	b.speed = 0.0
	check(b.net_id > 0, "a creature gets a network id (%d)" % b.net_id)
	var fence = null
	for s in get_nodes_in_group("structures"):
		if s is Fence and fence == null:
			fence = s
	fence.take_damage(30)
	Stk.set_amount("shells", 42)
	Cyc._enter(Cyc.Phase.DUSK)
	Cyc.running = false
	root.get_node("Events").message.emit("Hello over the LAN")
	main.hud.warn("A warning for everyone")
	FX.burst(main, b.global_position)
	root.get_node("Audio").sfx("hit", b.global_position)
	# What there is to read, what's been found and opened, and what the crew's done.
	main.hud.page("A page of the internees' notes", "Something to read.", 60.0)
	load("res://scenes/finds/finds.gd").take("star_rock", me)
	load("res://scenes/finds/hidden_room.gd").open_secret("oilstore")
	Done.earn("CROSSING")
	Done.earn("NOT_A_MARK", 0)
	Done.count("kicks", 3)
	_stage(2)
	await _unack()
	check(await _ack(), "the client saw it all")

	# 3: the client takes the shotgun at the shed (a menu run here, shown there).
	var shed = null
	for s in get_nodes_in_group("structures"):
		if s.get_script().get_global_name() == "Shed":
			shed = s
	them.global_position = shed.global_position + Vector3(0.2, 0.1, -1.9)
	_stage(3)
	await _unack()
	check(await _ack(), "the client used the shed")
	check(Run.arms[1].has("shotgun"), "the client's keeper took the shotgun: %s" % str(Run.arms[1]))
	check(ChoiceMenu.current == null and not them.in_menu, "and the menu's closed")

	# 4: the client fires it at a Bloated in front of its keeper.
	Run.night = 1
	them.global_position = Terrain.beach_point(1, 0.95) + Vector3(0.0, 0.2, 0.0)
	# Let the client's aim settle from the keeper's new place before standing the Bloated in it.
	await _wait(90)
	var aim: Vector3 = Net.input_for(1).get("aim", Vector3.FORWARD)
	aim.y = 0.0
	aim = aim.normalized()
	b.global_position = them.global_position + aim * 3.0
	b.global_position.y = Terrain.height_at(b.global_position.x, b.global_position.z)
	var hp0: int = b.hp
	_stage(4)
	await _unack()
	check(await _ack(), "the client fired")
	print("   keeper %s aim %s, Bloated %s" % [them.global_position, them.aim_dir(), b.global_position if is_instance_valid(b) else Vector3.ZERO])
	check(not is_instance_valid(b) or b.hp < hp0, "the shot hit the Bloated here (%d -> %d)" % [hp0, b.hp if is_instance_valid(b) else 0])
	check(Run.barrels == 1, "one barrel spent")

	# 5: a squid inks, and the host's keeper throws the boathook: both seen on the client.
	var sq = load("res://scenes/enemies/squid.gd").new()
	sq.lighthouse = main.lighthouse
	sq.position = me.global_position + Vector3(4.0, 0.0, 0.0)
	main.get_node("Enemies").add_child(sq)
	await _wait(5)
	sq._ink_t = 0.0
	sq._ink(0.016)
	check(me.has_hook, "the host's keeper has the boathook to throw")
	me._let_fly(null)
	# (And a crab, off on the west beach, that rears up to slam over and over.)
	var crab = load("res://scenes/enemies/crab.gd").new()
	crab.lighthouse = main.lighthouse
	crab.position = Terrain.beach_point(2, 0.9)
	main.get_node("Enemies").add_child(crab)
	_stage(5)
	await _unack()
	var rears := func() -> bool:
		if not (crab.state in [&"WindUp", &"Slam", &"Recover"]):
			crab.change_state(&"WindUp")
		return root.get_node("Net").held(1, "sprint")
	check(await _until(rears, 3600), "the client saw the ink, the boathook and the crab rear up")
	crab.queue_free()
	for h in get_nodes_in_group("harpoons"):
		h._give_back()

	# 6: the host's keeper rows out to Gull Rock: the client sees the boat go, with it aboard.
	Cyc._enter(0)
	if me.downed:
		me.revive(1.0)
	await _wait(60)
	me.global_position = main.rowing_boat.landings[0].global_position + Vector3(0.0, 0.3, 0.0)
	await _wait(5)
	check(main.rowing_boat.use_from(0, me), "the host's keeper takes the boat out")
	_stage(6)
	await _unack()
	check(await _ack(), "the client saw it rowing")

	# 7: the end, for everyone.
	_stage(7)
	await _wait(60)
	Sv.save_run()
	check(int(Sv.load_run().get("night", 0)) == Run.night and FileAccess.file_exists(Sv.LAN_PATH) and _own_is(story), "the network's run is saved apart from the host's own story")
	Run.end_run("Test over")
	check(Sv.load_run().is_empty() and _own_is(story), "and it's lost without it")
	await _wait(240)

	# 6: a new run for everyone, from the game-over screen.
	var old = current_scene
	Net.restart()
	check(await _until(func(): return current_scene != old and current_scene != null and current_scene.get("players") != null and current_scene.players.size() == 3 and Run.active, 3600), "New Run starts a new run on the LAN")
	main = current_scene
	check(main.players[1].remote and not main.players[1].ai, "the client's keeper is still the client's")

	# 7: the client leaves: its keeper is the computer's now.
	check(await _until(func(): return main.players[1].ai, 3600), "the client leaves: its keeper goes on, run by the computer")
	check(main.players[1].get_node_or_null("KeeperAI") != null and not main.players[1].remote, "with a helper's brain")
	Net.leave()
	print("\nHOST %s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)
