extends SceneTree
## What lives round the rock and the harbour: it's there by day, it goes when the fog
## comes in, and it comes back.
## Run: godot --headless --path . --script res://tests/slice_wild.gd

var fails := 0
var passes := 0

func check(ok: bool, what: String) -> void:
	if ok:
		passes += 1
		print("PASS  ", what)
	else:
		fails += 1
		print("FAIL  ", what)

func _until(f: Callable, frames: int) -> bool:
	for i in frames:
		if f.call():
			return true
		await physics_frame
	return f.call()

func _init() -> void:
	_go.call_deferred()

func _open(path: String) -> Node:
	change_scene_to_file(path)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == path and current_scene.get("wildlife") != null:
			for k in 20:
				await physics_frame
			return current_scene
	return null

# Five minutes of swimming for every shoal, with a look at where they are every two seconds.
func _swim(w: Node) -> void:
	var T = load("res://scenes/util/terrain.gd")
	for s in w.shoals:
		var worst := 0
		for i in 3000:
			s._process(0.1)
			if i % 20 == 0:
				var dry := 0
				for p: Vector2 in s._pos:
					if T.height_at(p.x, p.y) > -0.35:
						dry += 1
				worst = maxi(worst, dry)
		check(worst <= s.count / 8, "the %s keep to the water (%d of %d over land at the most)" % [s.kind, worst, s.count])

func _go() -> void:
	var splash := root.get_node_or_null("StudioSplash")
	if splash != null:
		splash.queue_free()
	var Weather_ = load("res://scenes/world/weather.gd")
	var Terrain_ = load("res://scenes/util/terrain.gd")
	var Gull_ = load("res://scenes/world/gull.gd")
	var Seal_ = load("res://scenes/world/seal.gd")
	Weather_.forced = 0
	var cycle := root.get_node("Cycle")
	var audio := root.get_node("Audio")

	# ---- every model has the parts the game asks for ----
	for bird: String in Gull_.SPECIES:
		var parts: Dictionary = Gull_.parts_of(bird)
		check(parts.has("fly") and parts.has("wing_in") and parts.has("wing_out") and parts.has("stand"), "the %s has its parts" % bird)
		for v: String in Gull_.SPECIES[bird]["voice"]:
			check(audio._streams.has(v), "and its voice (%s)" % v)
	check(Gull_.parts_of("seal").has("haul") and Gull_.parts_of("seal").has("bob"), "the seal has both its shapes")
	for f: String in ["mackerel", "herring", "cod", "haddock", "pollack", "saithe", "ling", "wrasse", "trout", "conger", "dogfish", "plaice", "skate"]:
		check(Gull_.parts_of(f).has("fish"), "a %s" % f)

	# ---- the rock ----
	var g = await _open("res://scenes/main.tscn")
	check(g != null, "the rock opens with its wildlife")
	var w = g.wildlife
	cycle.running = false
	cycle._enter(0)
	g.atmosphere.weather.storm = 0.05
	g.atmosphere.weather._target = 0.05
	Engine.time_scale = 4.0
	check(w.waters.size() > 20 and w.offing.size() > 10, "there's open water round it (%d, %d)" % [w.waters.size(), w.offing.size()])
	var wet := true
	for p: Vector2 in w.waters + w.offing:
		wet = wet and Terrain_.height_at(p.x, p.y) < -0.8
	check(wet, "none of it is on the land")
	check(w.beds.size() >= 3, "there are places for seals to lie (%d)" % w.beds.size())
	check(await _until(func(): return w.here and w.birds.present, 60), "by day it's all here")
	for s: String in ["gull", "puffin", "shag", "gannet"]:
		check(w.birds.birds.any(func(b): return b.species == s and b.mode != Gull_.Mode.GONE), "%ss about" % s)
	check(await _until(func(): return w.birds.birds.any(func(b): return b.species == "puffin" and b.is_perched()), 1500), "the puffins land on the turf")
	check(await _until(func(): return w.birds.birds.any(func(b): return b.species == "shag" and b._pose == "dry"), 3000), "a shag hangs its wings out")
	check(await _until(func(): return w.birds.birds.any(func(b): return b.mode == Gull_.Mode.UNDER), 4000), "a gannet drops into the sea")
	check(await _until(func(): return w.birds.birds.any(func(b): return b.species == "gannet" and b.afloat), 600), "and comes up")
	check(w.shoals.all(func(s): return s.shown > 0.9), "the shoals are in")
	var s0 = w.shoals[0]
	_swim(w)
	var spread := func() -> float:
		var t := 0.0
		for i in s0.count:
			t += s0._pos[i].distance_to(s0.centre)
		return t / float(s0.count)
	var before: float = spread.call()
	w.startle(Vector3(s0.centre.x, 0.0, s0.centre.y))
	for i in 12:
		await physics_frame
	check(spread.call() > before + 0.3, "a splash scatters them (%.1f to %.1f m)" % [before, spread.call()])
	check(await _until(func(): return w._jump.visible, 1500), "one jumps")
	w._pod_t = 0.0
	check(await _until(func(): return w._pod.any(func(p): return p.visible), 600), "porpoises go by")
	w._whale_t = 0.0
	check(await _until(func(): return w._whale.visible, 900), "a whale rolls, a long way off")
	# A seal lies there until somebody comes too near.
	check(await _until(func(): return w.seals.any(func(s): return s.mode == Seal_.Mode.HAULED), 6000), "seals haul out and lie")
	var lying = null
	for s in w.seals:
		if s.mode == Seal_.Mode.HAULED:
			lying = s
	if lying != null:
		var me = get_nodes_in_group("player")[0]
		me.global_position = lying.global_position + Vector3(2.0, 0.4, 0.0)
		check(await _until(func(): return lying.mode != Seal_.Mode.HAULED, 400), "a keeper too near puts it in the water")
		check(await _until(func(): return lying.mode == Seal_.Mode.DOWN, 1200), "down the beach and in")
		me.global_position = Vector3(0.0, Terrain_.height_at(0.0, 6.0) + 0.5, 6.0)
		check(await _until(func(): return lying.mode in [Seal_.Mode.UP, Seal_.Mode.COMING], 1500), "it comes up again")

	# ---- the fog ----
	audio.ambient_duck = 0.0
	cycle._enter(1)
	check(await _until(func(): return not w.here, 30), "at dusk the fog comes and it all goes")
	check(await _until(func(): return audio.ambient_duck < -10.0, 300), "the wind and the sea drop: a hush")
	check(await _until(func(): return w.birds.about() == 0, 2400), "not a bird")
	check(await _until(func(): return w.shoals.all(func(s): return not s.visible), 600), "not a fish")
	check(await _until(func(): return w.seals.all(func(s): return s.mode == Seal_.Mode.GONE), 3000), "not a seal")
	check(await _until(func(): return audio.ambient_duck > -0.5, 600), "the sea comes back; they don't")
	cycle._enter(2)
	for i in 60:
		await physics_frame
	check(w.birds.about() == 0 and not w._jump.visible, "nor all night")
	cycle._enter(0)
	check(await _until(func(): return w.birds.about() > 30 and w.shoals[0].visible, 600), "with the day they come back")

	# ---- the fast game: they come in the breath between waves ----
	Engine.time_scale = 1.0
	load("res://scenes/ui/horde_intro.gd").seen = true
	var h = await _open("res://scenes/horde/horde.tscn")
	check(h != null, "Hold the Town opens with its wildlife")
	w = h.wildlife
	check(not w.here and w.birds.about() == 0, "nothing lives here while they come")
	check(w.waters.size() >= 8 and w.birds.perches.size() > 25, "roofs and lamps to land on (%d)" % w.birds.perches.size())
	Engine.time_scale = 4.0
	h._plan = []
	h._end_wave()
	h.phase_t = 18.0
	check(await _until(func(): return w.birds.about() >= 10, 300), "between waves the gulls come in")
	check(await _until(func(): return w.birds.birds.any(func(b): return b.is_perched()), 900), "and settle on the town")
	check(h.atmosphere.fog.share < 0.9, "the bank draws off (%.2f of it left)" % h.atmosphere.fog.share)
	h.phase_t = h.HUSH - 0.1
	check(await _until(func(): return not w.here, 30), "they know before you do")
	check(await _until(func(): return h.phase == "wave", 600), "and then it comes")
	Engine.time_scale = 1.0
	print("wild: %d ok, %d failed" % [passes, fails])
	quit(1 if fails > 0 else 0)
