extends SceneTree
# Run: godot --headless --path sea-they-are-angry --script res://tests/slice_helpers.gd
# The helper keepers and the shed's weapons: the lighthouse keeper takes the shotgun off
# the wall and a person can take it back; a longbow made for a helper; a helper fires
# the shotgun at something close and looses arrows at something further off.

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

func _bloated(main, at: Vector3):
	var b = load("res://scenes/enemies/bloated.gd").new()
	b.lighthouse = main.lighthouse
	b.position = at
	main.get_node("Enemies").add_child(b)
	return b

func _clear() -> void:
	for e in get_nodes_in_group("enemies"):
		e.queue_free()
	await _wait(2)

func _go() -> void:
	if FileAccess.file_exists("user://run.json"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://run.json"))
	var pl = root.get_node("Players")
	pl.wanted = 1
	pl.helpers = true
	change_scene_to_file("res://scenes/main.tscn")
	for i in 600:
		if current_scene != null and current_scene.get("player") != null and current_scene.player != null:
			break
		await process_frame
	await _wait(3)
	var main = current_scene
	var Cyc = root.get_node("Cycle")
	var Stk = root.get_node("Stock")
	var Run = root.get_node("Run")
	var p: Player = main.player
	p.camera = null
	Cyc.running = false
	main.spawner.process_mode = Node.PROCESS_MODE_DISABLED
	var h: Player = main.players[1]
	check(h.ai and h.get_node("KeeperAI").role == "light", "keeper two is the computer's lighthouse keeper")
	Stk.set_all({"driftwood": 10, "scrap": 6, "seaweed": 4, "bio": 4, "shells": 10, "poison": 4, "arrows": 10})
	var shed = null
	for s in get_nodes_in_group("structures"):
		if s.get_script().get_global_name() == "Shed":
			shed = s

	# The shotgun on the wall, cartridges in the box: the helper goes and takes it.
	h.global_position = shed.global_position + Vector3(2.5, 0.2, -2.5)
	h.global_position.y = Terrain.height_at(h.global_position.x, h.global_position.z) + 0.2
	for i in 600:
		if h.arsenal.carries("shotgun"):
			break
		await physics_frame
	check(h.arsenal.carries("shotgun") and h.arsenal.weapon == "hook", "the helper takes the shotgun off the wall (the boathook in hand till there's a fight)")
	var rows: Array = shed.menu_rows(p)
	var back = null
	for r in rows:
		if r["text"].begins_with("Take the shotgun back"):
			back = r
	check(back != null, "the workbench offers to take it back from %s" % h.keeper_name())
	back["do"].call()
	check(p.arsenal.carries("shotgun") and not h.arsenal.carries("shotgun"), "taken back: the person has it")
	await _wait(60)
	check(not h.arsenal.carries("shotgun"), "the helper doesn't take it off a person")
	p.arsenal.take_away("shotgun")

	# A longbow for the helper, once the person has their own.
	rows = shed.menu_rows(p)
	var for_h := false
	for r in rows:
		for_h = for_h or r["text"].begins_with("Make a longbow for")
	check(not for_h, "no bow for a helper until the person has one")
	shed.make_bow(p)
	rows = shed.menu_rows(p)
	for r in rows:
		if r["text"] .begins_with("Make a longbow for %s" % h.keeper_name()):
			r["do"].call()
	check(h.arsenal.carries("bow") and Stk.get_amount("driftwood") == 4, "a longbow made for %s (another 3 driftwood)" % h.keeper_name())

	# A fight: the shotgun at close range. (It took the shotgun back off the wall by now.)
	for i in 600:
		if h.arsenal.carries("shotgun"):
			break
		await physics_frame
	check(h.arsenal.carries("shotgun"), "with the shotgun back on the wall, the helper has it again")
	var spot := Terrain.at_angle(-18.0, 10.5)
	h.global_position = spot + Vector3(0.0, 0.3, 0.0)
	p.global_position = Terrain.at_angle(150.0, 9.0) + Vector3(0.0, 0.5, 0.0)
	await _wait(10)
	var at: Vector3 = spot + Vector3(4.5, 0.0, 0.0)
	at.y = Terrain.height_at(at.x, at.z) + 0.3
	var shells_before: int = Stk.get_amount("shells") + Run.barrels
	var b = _bloated(main, at)
	b.state = &"Approach"
	var hp0: int = b.hp
	var fired := false
	for i in 300:
		if not is_instance_valid(b) or b.hp < hp0:
			fired = true
			break
		await physics_frame
	check(fired and Stk.get_amount("shells") + Run.barrels < shells_before, "a creature close: the helper fires the shotgun")
	check(h.arsenal.weapon == "shotgun", "shotgun in hand")
	await _clear()

	# Further off, without the shotgun: the bow.
	h.arsenal.take_away("shotgun")
	Stk.set_amount("shells", 0)
	Run.barrels = 0
	h.global_position = spot + Vector3(0.0, 0.3, 0.0)
	await _wait(10)
	var arrows0: int = Stk.get_amount("arrows")
	at = spot + Vector3(5.5, 0.0, 1.0)
	at.y = Terrain.height_at(at.x, at.z) + 0.3
	b = _bloated(main, at)
	b.state = &"Approach"
	hp0 = b.hp
	var loosed := false
	for i in 400:
		if Stk.get_amount("arrows") < arrows0:
			loosed = true
			break
		await physics_frame
	check(loosed and h.arsenal.weapon == "bow", "something past the boathook's reach: the helper draws and looses an arrow")
	var hit := false
	for i in 200:
		if not is_instance_valid(b) or b.hp < hp0:
			hit = true
			break
		await physics_frame
	check(hit, "the arrow finds it")
	await _clear()

	# By day: the salvage the night left lying, picked up before the sea takes it back.
	for sv in get_nodes_in_group("salvage"):
		sv.queue_free()
	main.lighthouse.lamp.fuel = Lamp.FUEL_MAX
	Stk.set_amount("scrap", 0)
	Stk.set_amount("seaweed", 0)
	h.global_position = spot + Vector3(0.0, 0.3, 0.0)
	await _wait(5)
	Salvage.drop(main, Terrain.at_angle(-40.0, 9.0), "scrap", 2)
	Salvage.drop(main, Terrain.at_angle(5.0, 8.0), "seaweed", 1)
	var gone := false
	for i in 1800:
		if get_nodes_in_group("salvage").is_empty():
			gone = true
			break
		await physics_frame
	check(gone and Stk.get_amount("scrap") == 2 and Stk.get_amount("seaweed") == 1, "by day the helper picks up the salvage lying about (2 scrap, 1 kelp)")

	# Nothing in the store to eat and kelp to spare: the helper boils a broth at the cottage.
	var cot = null
	for s in get_nodes_in_group("structures"):
		if s is Cottage:
			cot = s
	var broth := false
	for r in cot.menu_rows(p):
		broth = broth or (r["text"].begins_with("Boil a kelp broth (3 kelp)") and not r["enabled"])
	check(broth, "the cottage offers a kelp broth (3 kelp); not with 1 kelp")
	for i in Run.crops.size():
		Run.crops[i] = GardenPlot.PLANTED
	Stk.set_amount("food", 0)
	Stk.set_amount("seaweed", 8)
	var cooked := false
	for i in 1800:
		if Stk.get_amount("food") > 0:
			cooked = true
			break
		await physics_frame
	check(cooked and Stk.get_amount("seaweed") <= 5, "no food in the store: %s boils a kelp broth (+1 food, kelp %d)" % [h.keeper_name(), Stk.get_amount("seaweed")])

	# A person wants what a helper is working: the helper stands aside.
	var lamp: Lamp = main.lighthouse.lamp
	if p.operating:
		p._toggle_operate()
	h.global_position = main.lighthouse.global_position + Vector3(0.0, 0.3, 3.0)
	p.global_position = main.lighthouse.global_position + Vector3(1.0, 0.3, 3.0)
	await _wait(5)
	if not h.operating:
		h._toggle_operate()
	await _wait(5)
	check(h.operating and lamp.operator == h, "the helper is on the lamp")
	p._toggle_operate()
	await _wait(5)
	check(p.operating and lamp.operator == p and not h.operating, "the person goes to the lamp: the helper hands it over and comes out")
	p._toggle_operate()
	await _wait(30)
	var sl: Searchlight = null
	for n in get_nodes_in_group("searchlights"):
		sl = n
	if sl == null:
		for n in main.find_children("*", "Node3D", true, false):
			if n is Searchlight:
				sl = n
				break
	if sl != null:
		if sl.operator != null:
			sl.operator.give_way()
		h.man(sl)
		check(sl.operator == h and sl.interact_prompt().begins_with("[E] Take over the searchlight from"), "a helper on a searchlight: the prompt offers to take it over")
		check(sl.interact(p) and sl.operator == p and h.manning == null and p.manning == sl, "the person takes the searchlight; the helper lets go")
		p.leave_light()
	else:
		check(false, "found a searchlight to test")
	Run.arms[h.idx].append("shotgun")
	for i in Run.arms.size():
		if i != h.idx:
			Run.arms[i].erase("shotgun")
	h.arsenal.select("shotgun")
	check(p.arsenal.take_from_helper("shotgun") and p.arsenal.carries("shotgun") and not h.arsenal.carries("shotgun") and h.arsenal.weapon != "shotgun", "the person asks for the shotgun a helper has: it changes hands")
	check(not h.arsenal.take_from_helper("shotgun"), "a helper never takes it back from a person that way")

	# ---- somebody down, and the helpers up at the lights ----
	# (They stayed there. In the camp, whoever it was lay under the tower till the dawn.)
	p.leave_light()
	p.arsenal.select("hook")
	Cyc._enter(Cyc.Phase.NIGHT)
	Cyc.running = false
	await _clear()
	var w: Player = main.players[2]
	var tower = null
	for l in get_nodes_in_group("searchlights"):
		if l.is_lit():
			tower = l
			break
	check(tower != null, "a searchlight lit in the camp")
	if tower != null:
		# (Its ladder's top, where they'd stand to work it.)
		var stand: Vector3 = w.get_node("KeeperAI")._ladder_top(tower)
		w.global_position = stand + Vector3(0.0, 0.1, 0.0)
		w.man(tower)
		if not h.operating:
			h.global_position = lamp.lighthouse.global_position + Vector3(2.0, 0.0, 3.4)
			h.lamp = lamp
			h._toggle_operate()
		for i in 400:
			await _wait(1)
			if h.operating:
				break
		check(w.manning == tower and h.operating, "the camp's keeper at a searchlight, the other at the lamp")
		p.global_position = Vector3(48.0, 1.5, 4.0)
		await _wait(3)
		p.take_damage(500)
		var up := false
		for i in 1500:
			await physics_frame
			if not p.downed:
				up = true
				break
		check(up, "somebody goes down in the camp: the one on the searchlight comes down to them")
		check(h.operating and lamp.operator == h, "and the one at the lamp, much further off, stays at it")

		# From one tower to another, at the same height: not straight across, through the air.
		var other = null
		for l in get_nodes_in_group("searchlights"):
			if l != tower and l.global_position.distance_to(tower.global_position) > 12.0:
				other = l
				break
		var mind = w.get_node("KeeperAI")
		mind._feeler()
		for from: Vector3 in [stand, Vector3(tower.global_position.x, stand.y, tower.global_position.z)]:
			var way: Array = load("res://scenes/util/keeper_nav.gd").route(from, mind._ladder_top(other), func(a: Vector3, b: Vector3): return mind._skirt.open(w.get_world_3d(), a, b))
			var climbs := way.filter(func(step: Dictionary): return step.has("climb")).size()
			check(climbs == 2 and way[0].has("climb") and way[0]["p"].distance_to(stand) < 0.6, "from one watch tower to another: down its ladder, across and up (%d ladders)" % climbs)

	print("\n%s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)
