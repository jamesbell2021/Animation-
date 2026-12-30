extends SceneTree
## What the sea left, in the other two places (see slice_finds.gd): on the crossing, a
## thing adrift is hooked aboard when the Mary Ann passes close to it, and the Guiding
## Star comes up out of the fog with her bell ringing, and is taken back when it's off her;
## in Hold the Town the four are walked onto, a stone comes out of the pier's wall, and the
## keg store behind The Creel has to be broken into, for a gun as well.
##   godot --headless --path . --script res://tests/slice_finds_far.gd [-- sea|hold]

var fails := 0
var passes := 0
var F
var _was := []
var _seen := []
var _ctl := {}

func check(ok: bool, what: String) -> void:
	if ok:
		passes += 1
	else:
		fails += 1
	print(("PASS  " if ok else "FAIL  ") + what)

func _init() -> void:
	_go.call_deferred()

func _until(f: Callable, frames: int) -> bool:
	for i in frames:
		if f.call():
			return true
		await physics_frame
	return f.call()

func _press(a: String) -> void:
	Input.action_press(a)
	await physics_frame
	await physics_frame
	Input.action_release(a)
	await physics_frame

func _pilot(_g: Node, f: Node) -> Dictionary:
	var c: Dictionary = load("res://scenes/horde/horde_input.gd").blank()
	c["aim"] = f.aim
	c["point"] = f.global_position + f.aim * 6.0
	c.merge(_ctl, true)
	return c

func _go() -> void:
	var splash := root.get_node_or_null("StudioSplash")
	if splash != null:
		splash.queue_free()
	F = load("res://scenes/finds/finds.gd")
	F._load()
	_was = F._got.duplicate()
	_seen = F._seen.duplicate()
	F.forget()
	var part := ""
	for a in OS.get_cmdline_user_args():
		if a in ["sea", "hold"]:
			part = a
	if part != "hold":
		await _sea()
	if part != "sea":
		await _hold()
	F._got = _was
	F._seen = _seen
	F._keep()
	print("finds far: %d ok, %d failed" % [passes, fails])
	quit(1 if fails > 0 else 0)

func _sea() -> void:
	var run := root.get_node("Run")
	root.get_node("Players").wanted = 1
	run.enter_escape = true
	change_scene_to_file("res://scenes/escape.tscn")
	var esc = null
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.get("player") != null and current_scene.player != null:
			esc = current_scene
			break
	await _until(func(): return esc.finds != null, 30)
	var me = esc.player
	check(esc.finds._which.size() == 3, "three things adrift on the crossing")
	# The first of them, passed close: hooked aboard by itself.
	esc._next_hazard = esc.travelled + 400.0
	esc._surge = 9
	esc.travelled = esc.distance * esc.finds.AT[0] - 2.0
	var got_one := func() -> bool:
		esc.hull = esc.hull_max
		for d in esc.finds.adrift:
			esc.lateral = clampf(d["z"] - signf(d["z"]) * 2.4, -5.4, 5.4)
			esc.lateral_v = 0.0
		return F.count() == 1
	check(await _until(got_one, 60 * 30), "the first, passed close, is hooked aboard (%s)" % [F._got])
	# The Guiding Star.
	esc.travelled = esc.distance * esc.finds.STAR_AT - 1.0
	esc.lateral = -2.0
	me.global_position = Vector3(0.9, me.global_position.y, -1.5)
	check(await _until(func(): return esc.finds.star != null, 120), "the Guiding Star comes up out of the fog")
	var star = esc.finds.star
	var there := func() -> bool:
		esc.hull = esc.hull_max
		return me.interact_prompt().contains("Take her bell")
	check(await _until(there, 60 * 40), "alongside, her bell's in reach of the port rail")
	check(esc.finds.hush(), "and nothing else comes at them while she's by")
	await _press("interact")
	check(F.has("star_sea"), "[E] and it's aboard")
	check(await _until(func(): return is_instance_valid(star) and star._down > 1.0, 120), "and what brought her up has her again (%s)" % [star._down if is_instance_valid(star) else "gone"])
	check(await _until(func(): return esc.finds.star == null, 60 * 16), "and she's gone")

func _hold() -> void:
	var game_script = load("res://scenes/horde/horde.gd")
	game_script.local_players = 1
	game_script.quick = false
	change_scene_to_file("res://scenes/horde/horde.tscn")
	var g: Node = null
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.get("swarm") != null and current_scene.swarm != null:
			g = current_scene
			break
	g.pilot = _pilot
	g.phase_t = 9999.0
	for i in 10:
		await physics_frame
	var f = g.fighters[0]
	var put := func(x: float, z: float, dir: Vector3) -> void:
		f.global_position = Vector3(x, g.field.height(x, z), z)
		f.aim = dir
	var by := {}
	for n in get_nodes_in_group("finds"):
		by[n.id] = n
	check(by.size() == 4, "four of them in Hold the Town")
	for id: String in ["carved_hold", "kept_hold"]:
		var n: Node3D = by[id]
		var c = g.field.nearest_open(Vector2(n.global_position.x, n.global_position.z))
		var at: Vector2 = load("res://scenes/horde/horde_field.gd").centre(c.x, c.y)
		put.call(at.x, at.y, Vector3.FORWARD)
		check(await _until(func(): return F.has(id), 40), "%s: walked onto, and picked up" % F.ALL[id]["name"])
	# The loose stone.
	var tin: Node3D = by["star_hold"]
	check(tin.shut and not tin.visible, "a stone in the pier's wall, and nothing to be seen behind it")
	put.call(-3.4, 23.3, Vector3.LEFT)
	check(await _until(func(): return F.has("star_hold"), 120), "lean on it, and out it comes, and Dougie's tin")
	# The keg store.
	var store = get_nodes_in_group("boarded")[0]
	var bottle: Node3D = by["bottle_hold"]
	put.call(store.global_position.x, store.global_position.z - 2.2, Vector3(0.0, 0.0, 1.0))
	for i in 40:
		await physics_frame
	check(bottle.shut and not F.has("bottle_hold") and not store.open, "the keg store behind The Creel: boarded up")
	f.aim = Vector3(0.0, 0.0, -1.0)
	_ctl = {"sweep": true}
	await physics_frame
	await physics_frame
	_ctl = {}
	for i in 50:
		await physics_frame
	check(is_equal_approx(store.left, store.HP), "a swing the other way does nothing to it")
	var swings := 0
	while not store.open and swings < 8:
		f.aim = Vector3(0.0, 0.0, 1.0)
		_ctl = {"sweep": true}
		await physics_frame
		await physics_frame
		_ctl = {}
		swings += 1
		# (Till the hook gets there.)
		for i in 14:
			await physics_frame
		if swings == 1:
			check(store.left < store.HP and store._standing() < store.BOARDS, "the boathook has a board or two off it")
		for i in 50:
			await physics_frame
	check(store.open and swings == 3, "and breaks it in (%d swings)" % swings)
	check(await _until(func(): return f.found == "shotgun" or g.loot.items.any(func(it): return it["kind"] == "crate" and it["gun"] == "shotgun"), 30), "the gun from under the bar")
	check(f.bombs >= 1 and (f.bombs + g.loot.items.filter(func(it): return it["kind"] == "bomb").size()) == 3, "and two bottles with rags in them")
	put.call(store.global_position.x - 0.3, store.global_position.z - 1.5, Vector3(0.0, 0.0, 1.0))
	check(await _until(func(): return F.has("bottle_hold"), 60), "and the bottle nobody wrote")
	# Shots and a boot break it in as well.
	check(root.get_node("Achievements").has("BOARDED_UP"), "and somewhere hidden is an achievement")
	var KS = load("res://scenes/horde/keg_store.gd")
	F.forget()
	var two = KS.new()
	two.game = g
	two.position = store.position
	two.rotation = store.rotation
	store.queue_free()
	g.add_child(two)
	await physics_frame
	put.call(two.global_position.x, two.global_position.z - 3.6, Vector3(0.0, 0.0, 1.0))
	f.gun = "revolver"
	_ctl = {"fire": true}
	check(await _until(func(): return two.open, 60 * 4), "it's shot in")
	_ctl = {}
	for i in 5:
		await physics_frame
	# What the prizes do here.
	var run := root.get_node("Run")
	run.prizes = []
	var was: float = g.light.charge
	g.light.charge = 0.0
	g.light.on_kill(1)
	var step: float = g.light.charge
	run.prizes = ["kept", "carved"]
	g.light.charge = 0.0
	g.light.on_kill(1)
	check(absf(g.light.charge / step - 1.2) < 0.01, "with the keepers' things, the light fills a fifth faster")
	g.light.charge = was
	g.scrap = 50
	g.place(f, "barricade", [Vector2i(40, 41), Vector2i(41, 41), Vector2i(42, 41)], false)
	check(g.build.built.any(func(b): return b.kind == "barricade" and is_equal_approx(b.max_hp, 170.0 * 1.25)), "and with Giuseppe's, a barricade stands a quarter more")
