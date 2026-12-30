extends SceneTree
## What the sea left (scenes/finds): the twenty-four are all written and all look like
## something; those in Kirkhaven, on the rock, on the holm and on Gull Rock can each be
## stood beside and taken with [E]; the four hidden rooms open, let a keeper in, and put
## them out when the horn goes; the seven say what they've noticed; and a finished set
## brings what it says. (The crossing's and Hold the Town's: slice_finds_far.gd.)
##   godot --headless --path . --script res://tests/slice_finds.gd [-- town|rock]

var fails := 0
var passes := 0
var F
var Room
var _was := []
var _seen := []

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

func _open(path: String) -> Node:
	change_scene_to_file(path)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == path and current_scene.get("wildlife") != null:
			for k in 20:
				await physics_frame
			return current_scene
	return null

func _find(id: String) -> Node:
	for f in get_nodes_in_group("finds"):
		if f.id == id:
			return f
	return null

# Somewhere on foot beside it that it can be taken from.
func _stand_by(p, id: String, ok: Callable) -> bool:
	var f := _find(id)
	if f == null:
		return false
	var want := String(F.ALL[id]["take"])
	for r: float in [1.1, 1.6, 0.7, 2.0]:
		for k in 8:
			var a := TAU * float(k) / 8.0
			var at: Vector3 = f.global_position + Vector3(cos(a) * r, 0.0, sin(a) * r)
			var y: float = ok.call(at)
			if is_nan(y):
				continue
			p.global_position = Vector3(at.x, y + 0.05, at.z)
			p.velocity = Vector3.ZERO
			await physics_frame
			await physics_frame
			if p.interact_prompt().contains(want):
				return true
	return false

func _take(p, id: String, ok: Callable, where: String) -> void:
	var by: bool = await _stand_by(p, id, ok)
	if by:
		await _press("interact")
	check(by and F.has(id) and await _until(func(): return _find(id) == null, 60), "%s: %s" % [where, F.ALL[id]["name"]])

func _only(p, others: Array) -> void:
	for k in others:
		if k != p:
			k.ai = false
			k.set_physics_process(false)
			k.global_position = Vector3(0.0, -60.0, 0.0)

func _go() -> void:
	var splash := root.get_node_or_null("StudioSplash")
	if splash != null:
		splash.queue_free()
	F = load("res://scenes/finds/finds.gd")
	Room = load("res://scenes/finds/hidden_room.gd")
	F._load()
	_was = F._got.duplicate()
	_seen = F._seen.duplicate()
	F.forget()
	var part := ""
	for a in OS.get_cmdline_user_args():
		if a in ["town", "rock"]:
			part = a
	if part != "rock":
		await _words()
		await _town()
	if part != "town":
		await _rock()
	F._got = _was
	F._seen = _seen
	F._keep()
	print("finds: %d ok, %d failed" % [passes, fails])
	quit(1 if fails > 0 else 0)

func _words() -> void:
	var M = load("res://scenes/finds/find_models.gd")
	var W = load("res://scenes/people/talk_words.gd")
	var whole: bool = F.ALL.size() == 24
	var made := true
	var told := true
	var card := 0
	var text := 0
	for s: String in F.SET_ORDER:
		for id: String in F.ids_in(s):
			whole = whole and F.ALL.has(id)
			if not F.ALL.has(id):
				continue
			for k: String in ["name", "take", "card", "text", "hint"]:
				whole = whole and String(F.ALL[id][k]).length() > 3
			card = maxi(card, String(F.ALL[id]["card"]).length())
			text = maxi(text, String(F.ALL[id]["text"]).length())
			var n: Node3D = M.build(id)
			made = made and n.find_children("*", "MeshInstance3D", true, false).size() > 0
			n.free()
			told = told and W.ODD.has(id) and (W.ODD[id] as Dictionary).size() >= 1
			for who: String in W.ODD.get(id, {}):
				told = told and W.STORY.has(who) and String(W.ODD[id][who]).length() < 190
	check(whole, "twenty-four finds, one of each set in each of the six places, all written")
	check(card < 110 and text < 460, "none too long for the card (%d letters) or the logbook (%d)" % [card, text])
	check(made, "every one looks like something")
	check(told, "one of the seven has noticed each of them, and says so in a line that fits the strip")

func _town() -> void:
	var Map = load("res://scenes/harbour/harbour_map.gd")
	var T = load("res://scenes/people/talk.gd")
	var W = load("res://scenes/people/talk_words.gd")
	var run := root.get_node("Run")
	var cycle := root.get_node("Cycle")
	var stock := root.get_node("Stock")
	run.enter_harbour = true
	var h = await _open("res://scenes/harbour.tscn")
	cycle.running = false
	await _until(func(): return run.active and h.player != null, 300)
	var p = h.player
	_only(p, h.players)
	var ok := func(at: Vector3) -> float:
		return Map.height_at(at.x, at.z) if Map.walkable(at.x, at.z) and not Map._blocked(at.x, at.z) and not Map.path(Vector3(2.0, 1.3, 2.0), at, false).is_empty() else NAN
	# What they've noticed.
	run.heard["duthie"] = 9
	run.heard["duthie:met"] = 3
	var talk = T.new("duthie", p, h)
	var odd: Array = talk.choices().filter(func(c): return c[0] == "odd")
	check(odd.size() == 1 and talk.say("odd") == [W.ODD["star_town"]["duthie"]], "ask Morag Duthie, and she's noticed a fish box")
	check(not talk.choices().any(func(c): return c[0] == "odd"), "and she's asked the once")
	var scrap := int(stock.get_amount("scrap"))
	await _take(p, "star_town", ok, "Kirkhaven")
	check(int(stock.get_amount("scrap")) == scrap + 1, "and there's a bit of scrap in it")
	talk = T.new("duthie", p, h)
	check(talk.say("odd") == [W.ODD["star_sea"]["duthie"]], "that one found, she's heard a bell out past the pier")
	await _take(p, "carved_town", ok, "Kirkhaven")
	await _take(p, "kept_town", ok, "Kirkhaven")
	await _room(p, h, cycle, "smugglers", "bottle_town", "the smugglers' hole")

# To the door of a hidden room, in, take what's in it, and out; and out again with the horn.
func _room(p, main, cycle, id: String, holds: String, what: String) -> void:
	var run := root.get_node("Run")
	var door = main.find_child("Door_" + id, true, false)
	check(door != null, what + ": there's a door to it")
	if door == null:
		return
	p.global_position = door.global_position + (door.room.out_at - door.global_position) * Vector3(0.6, 0.0, 0.6) + Vector3(0.0, 0.1, 0.0)
	p.velocity = Vector3.ZERO
	await _until(func(): return p.interact_prompt() == (door.shut_words if door.key != "" else door.in_words), 30)
	if door.key != "":
		check(door.is_shut() and p.interact_prompt() == door.shut_words, "shut: " + p.interact_prompt())
		await _press("interact")
		check(run.secrets.has(door.key) and not door.is_shut(), "[E] and it's open, for the rest of the run")
		await _until(func(): return p.interact_prompt() == door.in_words, 20)
	await _press("interact")
	check(Room.holding(p.global_position) == door.room, "in at the door of " + what)
	for i in 30:
		await physics_frame
	check(absf(p.global_position.y - door.room.global_position.y) < 0.4, "on its floor")
	var inside := func(at: Vector3) -> float:
		var l: Vector3 = door.room.to_local(at)
		return door.room.global_position.y if door.room.dist(Vector2(l.x, l.z)) < -0.35 else NAN
	await _take(p, holds, inside, what)
	cycle._enter(1)
	check(await _until(func(): return Room.holding(p.global_position) == null, 60), "the horn goes, and they're out")
	cycle._enter(0)
	await physics_frame

func _rock() -> void:
	var T = load("res://scenes/people/talk.gd")
	var run := root.get_node("Run")
	var cycle := root.get_node("Cycle")
	var stock := root.get_node("Stock")
	var pl := root.get_node("Players")
	pl.wanted = 1
	# With three of the four sets but for what's here: each prize comes with the last of it.
	F.forget()
	for id: String in F.ALL:
		if F.place_of(id) in ["town", "sea", "hold"]:
			F._got.append(id)
	F._keep()
	var m = await _open("res://scenes/main.tscn")
	if m.player == null:
		m.begin_run(false, 1)
	await _until(func(): return run.active and m.player != null, 300)
	cycle.running = false
	var p = m.player
	p.camera = null
	_only(p, m.players)
	m.spawner.process_mode = Node.PROCESS_MODE_DISABLED
	var ok := func(at: Vector3) -> float:
		return Terrain.height_at(at.x, at.z) if Terrain.walkable(at.x, at.z) else NAN
	var fence: Node = null
	for s in get_nodes_in_group("structures"):
		if s.id == "fence":
			fence = s
			break
	var before := int(fence.max_hp)
	var burn: float = m.lighthouse.lamp.burn_rate()
	var up := func(at: Vector3) -> float:
		return m.lighthouse.global_position.y
	await _take(p, "star_rock", ok, "The rock")
	# (The gallery's by the lamp, up the tower: from inside.)
	var gull := _find("carved_rock")
	check(gull != null, "The rock: the gull's by the light")
	await _take(p, "carved_rock", func(at: Vector3) -> float: return gull.global_position.y - 0.4, "The rock")
	await _take(p, "bottle_rock", ok, "The rock")
	await _room(p, m, cycle, "oilstore", "kept_rock", "the old oil store")
	await _take(p, "star_camp", ok, "The holm")
	var knight := _find("kept_camp")
	await _take(p, "kept_camp", func(at: Vector3) -> float: return Terrain.height_at(at.x, at.z), "The holm")
	var tower := _find("bottle_camp")
	await _take(p, "bottle_camp", func(at: Vector3) -> float: return tower.global_position.y - 0.09, "The holm, up a tower")
	await _room(p, m, cycle, "tunnel", "carved_camp", "the tunnel")
	await _take(p, "star_gull", ok, "Gull Rock")
	check(F.prize("star"), "the sixth thing off the Guiding Star")
	var Out = load("res://scenes/people/outfits.gd")
	check(Out.coats().has(2), "and Dougie's gansey's theirs to wear")
	var shade0: Mesh = p.rig._shadow.mesh
	Out.wear(p.rig, "gansey", p.rig.model)
	check(p.rig.worn == "gansey_" + p.rig.model and p.rig._shadow.mesh != shade0 and p.rig._shadow.skin == p.rig.mesh.skin, "it throws a gansey's shadow when it's on")
	check(not run.has_prize("carved") and int(fence.max_hp) == before, "five of what Giuseppe carved: a fence is a fence")
	await _take(p, "carved_gull", ok, "Gull Rock")
	check(run.has_prize("carved") and int(fence.max_hp) == roundi(before * 1.25), "the sixth, and it stands a quarter more (%d, was %d)" % [fence.max_hp, before])
	await _take(p, "bottle_gull", ok, "Gull Rock")
	check(String(F.about("bottle_hold")["text"]).contains("2030"), "with all six letters read, the empty bottle isn't empty")
	await _room(p, m, cycle, "cell", "kept_gull", "the hermit's cell")
	check(run.has_prize("kept") and absf(m.lighthouse.lamp.burn_rate() / burn - 0.9) < 0.01, "and the lamp burns a tenth less")
	check(F.everything(), "that's all twenty-four")
	run.start_new()
	check(int(stock.get_amount("bombs")) == 2, "the next run begins with two petrol bombs in the store")
	F.forget()
	run.start_new()
	check(int(stock.get_amount("bombs")) == 0 and run.prizes.is_empty(), "and without the letters, none")
