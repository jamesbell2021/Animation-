extends SceneTree
## The rods left standing in the story (FishingSpot): at the end of the pier in Kirkhaven
## and by the garden on the rock. Who's offered them and when, what's put away while
## somebody fishes and comes back after, what a catch puts in the store, and the ways it
## ends: enough of it, a blow, the light going, the scene left.
##   godot --headless --path . --script res://tests/slice_fishspot.gd

const DT := 1.0 / 60.0

var fails := 0
var FD
var A
var Spot
var Director
var run
var cycle
var stock
var players
var weather
var main
var spot
var p

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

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

# So many seconds of the fishing go by, or till something's so.
func _on(seconds: float, until := Callable()) -> bool:
	for i in int(seconds * 60.0):
		if until.is_valid() and until.call():
			return true
		if spot.fishing == null:
			break
		spot.fishing._physics_process(DT)
		if spot.fishing == null:
			break
		spot._physics_process(DT)
	return until.is_valid() and until.call()

func _hands(c: Dictionary) -> void:
	spot.fishing.pilot = func() -> Dictionary:
		var o := {"fire": false, "hit": false, "back": false, "lean": 0.0, "turn": 0.0}
		o.merge(c, true)
		return o

# In their hands: this one, this heavy.
func _land(id: String, kg: float) -> void:
	var a = spot.fishing.angler
	_hands({})
	a.hook(id, kg)
	a.wind = 0.0
	a.out = 4.0
	a.what = {"id": id, "kg": kg, "long": FD.length(id, kg)}
	a._land()
	_on(5.0, func() -> bool: return a.state == A.SHOW)
	_on(1.2)

func _find_spot() -> void:
	spot = null
	for c in main.get_children():
		if c is Node3D and c.has_method("open_to"):
			spot = c

func _to_it() -> void:
	p.global_position = spot.global_position + spot.global_basis.z * 1.3 + Vector3(0.0, 0.1, 0.0)
	p.velocity = Vector3.ZERO
	for i in 14:
		await physics_frame

func _go() -> void:
	var sp := root.get_node_or_null("StudioSplash")
	if sp != null:
		sp.queue_free()
	FD = load("res://scenes/fishing/fish_data.gd")
	A = load("res://scenes/fishing/angler.gd")
	Spot = load("res://scenes/fishing/fishing_spot.gd")
	Director = load("res://scenes/world/camera_director.gd")
	run = root.get_node("Run")
	cycle = root.get_node("Cycle")
	stock = root.get_node("Stock")
	players = root.get_node("Players")
	weather = load("res://scenes/world/weather.gd")
	var save = root.get_node("SaveSys")
	var d: Dictionary = save.load_profile()
	d.erase("fish")
	save._save_profile(d)
	_worth()
	await _town()
	await _rock()
	print("ALL PASS" if fails == 0 else "FAILED %d" % fails)
	quit(1 if fails > 0 else 0)

func _worth() -> void:
	var of := func(id: String, kg: float) -> Array: return Spot.worth({"id": id, "kg": kg})
	check(of.call("herring", 0.3) == ["food", 1] and of.call("cod", 3.0) == ["food", 2] and of.call("cod", 8.0) == ["food", 3] and of.call("skate", 30.0) == ["food", 5], "a bigger fish is more meals")
	check(of.call("weed", 2.0) == ["seaweed", 1] and of.call("crab", 0.2) == ["food", 1] and of.call("boot", 1.2) == [], "kelp's kelp, a crab's a meal and a boot's a boot")

# ---- the pier ----

func _town() -> void:
	run.enter_harbour = true
	change_scene_to_file("res://scenes/harbour.tscn")
	await _until(func() -> bool: return current_scene != null and current_scene.get("player") != null and run.active, 900)
	main = current_scene
	p = main.player
	_find_spot()
	var T = load("res://scenes/util/terrain.gd")
	check(spot != null and T.walkable(spot.global_position.x, spot.global_position.z), "a rod stands at the end of the pier, where somebody can stand to it")
	if spot == null:
		return
	weather.storm_now = 0.0
	await _to_it()
	check(p.interact_prompt().contains("Fish off the pier"), "by day it's offered to whoever's playing  (%s)" % p.interact_prompt())
	check(spot.prompt_for(main.players[1]) == "" and not spot.interact(main.players[1]), "and not to a helper")
	var news: String = main.talk_news("main")
	check(news.contains("rod"), "Peter Main tells them it's there")
	# When it isn't.
	players.wanted = 2
	check(spot.prompt_for(p) == "", "not with two of them on the one screen")
	players.wanted = 1
	weather.storm_now = 0.6
	check(spot.prompt_for(p).begins_with("Too rough") and not spot.interact(p), "nor in a gale, and it says so")
	weather.storm_now = 0.0
	var was: int = cycle.phase
	for ph in [1, 2, 3]:
		cycle.phase = ph
		if spot.prompt_for(p) != "":
			check(false, "never but by day (phase %d)" % ph)
	cycle.phase = was
	# Up with it.
	var hook_shown: bool = p._hook_holder.visible
	await _press("interact")
	check(spot.fishing != null and p.angling == spot, "[E] takes it up")
	if spot.fishing == null:
		return
	spot.fishing.set_physics_process(false)
	spot.set_physics_process(false)
	_hands({})
	_on(1.0)
	var f = spot.fishing
	var hud = f.hud
	hud.set_process(false)
	hud._process(DT)
	check(p.global_position.distance_to(spot.global_position) < 0.2 and absf(wrapf(p.global_rotation.y - PI, -PI, PI)) < 0.05, "they step to the edge and face the sea")
	check(f.cam.is_current() and not main.hud.visible and Director.away, "the picture's the fishing's, and the town's panels are put away")
	check(hook_shown and not p._hook_holder.visible, "the boathook's put by")
	check(cycle.pace == 0.5 and hud.clock >= 0.0, "the day goes by at half the pace, with the sun shown going over")
	check(p.interact_prompt() == "" and not spot._rod.visible, "the rod's in their hands, not against the wall")
	var at: Vector3 = p.global_position
	Input.action_press("move_up")
	for i in 20:
		await physics_frame
	Input.action_release("move_up")
	check(p.global_position.distance_to(at) < 0.02, "they don't walk off with it")
	var view: int = main.director._view
	await _press("cam_view")
	check(main.director._view == view, "V is for their own eyes here, not the town's camera")
	check(hud.words().contains("puts the rod down"), "it says how to stop")
	check(main.talk_news("main") != news, "Peter's said his piece about it")
	# Something for the pot.
	var had: int = stock.get_amount("food")
	_land("cod", 6.0)
	hud._process(DT)
	check(hud.words().contains("+3 food"), "the card says what it's worth to the store")
	_hands({"hit": true})
	_on(0.1)
	_hands({})
	check(stock.get_amount("food") == had + 3 and spot.food == 3, "kept, it's food in the store")
	_on(1.0)
	_land("herring", 0.3)
	_hands({"back": true})
	_on(0.1)
	_hands({})
	_on(1.0)
	check(stock.get_amount("food") == had + 3 and f.let_back == 1, "put back, it isn't")
	check(FD.landed("cod") == 1 and FD.best("cod") >= 5.99, "and the logbook has it either way")
	check(spot._box.get_children().any(func(c) -> bool: return c.has_meta("fish")), "it's in the box on the pier")
	# Enough.
	var said := []
	var ear := func(t: String) -> void: said.append(t)
	root.get_node("Events").message.connect(ear)
	_hands({"stop": true})
	_on(0.1)
	root.get_node("Events").message.disconnect(ear)
	check(spot.fishing == null and p.angling == null, "they put it down when they've had enough")
	check(main.camera.is_current() and main.hud.visible and not Director.away and cycle.pace == 1.0 and spot._rod.visible, "and everything's as it was")
	check(said.any(func(t) -> bool: return String(t).contains("+3 food")), "with a word on what came of it  (%s)" % [said])
	await physics_frame
	await physics_frame
	check(p._hook_holder.visible == hook_shown and not p.rig._own, "the boathook's back in their hand")
	at = p.global_position
	Input.action_press("move_up")
	for i in 20:
		await physics_frame
	Input.action_release("move_up")
	check(p.global_position.distance_to(at) > 0.3, "and they can walk away")
	# The real key, held down through a whole second, doesn't take it up and put it straight back.
	await _to_it()
	Input.action_press("interact")
	for i in 60:
		await physics_frame
	var still_at_it: bool = spot.fishing != null
	Input.action_release("interact")
	check(still_at_it, "holding the key down doesn't put it straight back")
	if spot.fishing != null:
		await _press("interact")
		check(spot.fishing == null, "[E] again does")
	# A blow.
	await _to_it()
	spot.interact(p)
	p.take_damage(5, p.global_position + Vector3(0.0, 0.0, -1.0))
	check(spot.fishing == null and p.angling == null and cycle.pace == 1.0, "a blow puts the rod down")
	await _until(func() -> bool: return not p.rig.is_ragdoll() and p._stagger_t <= 0.0, 400)
	# The light goes.
	p.hp = p.max_hp
	await _to_it()
	spot.interact(p)
	spot.fishing.set_physics_process(false)
	spot.set_physics_process(false)
	_hands({})
	_on(0.5)
	cycle.phase = 1
	_on(1.0)
	check(spot.fishing != null and spot.fishing.angler.dead, "at dusk nothing more bites")
	_on(3.0)
	check(spot.fishing == null and p.angling == null, "and the rod's put down")
	cycle.phase = 0
	await _to_it()
	spot.interact(p)
	spot.fishing.set_physics_process(false)
	spot.set_physics_process(false)
	_hands({})
	_on(0.5)
	spot.fishing.angler.hook("cod", 4.0)
	cycle.phase = 1
	_on(3.5)
	check(spot.fishing != null, "with a fish on, it's played out first")
	cycle.phase = 2
	_on(0.1)
	check(spot.fishing == null, "but nobody fishes into the night")
	cycle.phase = 0
	# Out of the town with the rod still in their hands.
	await _to_it()
	spot.set_physics_process(true)
	spot.interact(p)
	check(cycle.pace == 0.5, "(up with it again)")

# ---- the rock ----

func _rock() -> void:
	run.story_next = true
	change_scene_to_file("res://scenes/main.tscn")
	await _until(func() -> bool: return current_scene != null and current_scene != main and current_scene.has_method("begin_run") and current_scene.get("wildlife") != null, 900)
	main = current_scene
	check(cycle.pace == 1.0 and not Director.away, "leaving in the middle of it leaves nothing behind")
	main.begin_run(false, 1)
	for i in 20:
		await physics_frame
	p = main.player
	_find_spot()
	weather.storm_now = 0.0
	var T = load("res://scenes/util/terrain.gd")
	check(spot != null and T.walkable(spot.global_position.x, spot.global_position.z), "there's one on the rock, on the edge")
	if spot == null:
		return
	var out: Vector3 = -spot.global_basis.z
	var deep := true
	for i in range(4, 31):
		var q: Vector3 = spot.global_position + out * float(i)
		deep = deep and T.height_at(q.x, q.z) < T.SEA_LEVEL - 0.3
	check(deep, "with nothing but water in front of it as far as anybody can cast")
	check(main.days == null or not main.has_method("talk_news"), "(the rock's news is StoryRock's)")
	await _to_it()
	check(p.interact_prompt().contains("Fish off the edge"), "by day it's offered  (%s)" % p.interact_prompt())
	var story = null
	for c in main.get_children():
		if c.has_method("talk_news"):
			story = c
	check(story != null and String(story.talk_news("main")).contains("rod"), "Peter Main tells them about this one too")
	check(spot.interact(p) and spot.fishing != null, "and up it comes")
	spot.fishing.set_physics_process(false)
	spot.set_physics_process(false)
	_hands({})
	_on(1.0)
	check(story != null and not String(story.talk_news("main")).contains("rod"), "and then he's back to the kraken")
	var a = spot.fishing.angler
	_hands({"fire": true, "hit": true})
	_on(3.0, func() -> bool: return a.power >= 0.7)
	_hands({})
	_on(4.0, func() -> bool: return a.state == A.WAIT)
	check(a.state == A.WAIT and a.out > 12.0, "a cast off the edge lands in the water  (%.0f m)" % a.out)
	var had: int = stock.get_amount("food")
	_land("pollack", 2.0)
	_hands({"hit": true})
	_on(0.1)
	check(stock.get_amount("food") == had + 2, "and what comes up it is food for the camp")
	spot.put_down()
	check(p.angling == null and main.hud.visible, "and down it goes")
