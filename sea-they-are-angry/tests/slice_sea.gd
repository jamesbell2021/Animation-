extends SceneTree
## The sea and the wind: the waves the code rides are bigger in a storm and smaller by a
## shore and behind the harbour's arms; boats and buoys ride them; the clocks run on and
## never jump; what grows and hangs has the wind's material.
## Run: godot --headless --path . --script res://tests/slice_sea.gd

var fails := 0
var passes := 0

func check(ok: bool, what: String) -> void:
	if ok:
		passes += 1
		print("PASS  ", what)
	else:
		fails += 1
		print("FAIL  ", what)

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

# The height between the highest crest and the lowest trough at a place over half a minute.
func _range_at(W, p: Vector2) -> float:
	var lo := INF
	var hi := -INF
	var was: float = W.sea_t
	for i in 200:
		W.sea_t = was + float(i) * 0.15
		var h: float = W.height(p.x, p.y)
		lo = minf(lo, h)
		hi = maxf(hi, h)
	W.sea_t = was
	return hi - lo

func _go() -> void:
	var splash := root.get_node_or_null("StudioSplash")
	if splash != null:
		splash.queue_free()
	var W = load("res://scenes/util/sea_waves.gd")
	var Weather_ = load("res://scenes/world/weather.gd")
	var T = load("res://scenes/util/terrain.gd")
	var Kit = load("res://scenes/util/mesh_kit.gd")
	Weather_.forced = 0
	root.get_node("Cycle").running = false
	var g = await _open("res://scenes/main.tscn")
	check(g != null, "the rock opens")
	var we = g.atmosphere.weather
	we.storm = 0.1
	we._target = 0.1
	var out := Vector2(-4.0, 46.0)
	Weather_.storm_now = 0.1
	check(W.shore_dist(Vector2.ZERO) < -5.0 and W.shore_dist(Vector2(48.5, 3.0)) < -5.0, "the rock and the holm are ashore")
	check(W.shore_dist(out) > 15.0, "the open sea isn't (%.1f m off)" % W.shore_dist(out))
	# The baked shore is where the ground meets the sea.
	var worst := 0.0
	for i in 12:
		var a := TAU * float(i) / 12.0
		var d := Vector2(sin(a), cos(a))
		var r := 8.0
		while r < 24.0 and T._main_height(d.x * r, d.y * r) > T.SEA_LEVEL:
			r += 0.1
		worst = maxf(worst, absf(W.shore_dist(d * r)))
	check(worst < 0.9, "and the shore between is where the ground goes under (within %.2f m)" % worst)
	var calm := _range_at(W, out)
	Weather_.storm_now = 0.9
	var gale := _range_at(W, out)
	check(calm > 0.12 and calm < 0.7, "a calm sea still moves (%.2f m)" % calm)
	check(gale > 1.0 and gale < 3.5 and gale > calm * 2.5, "a gale's is big (%.2f m)" % gale)
	Weather_.storm_now = 0.1
	var t0: float = W.sea_t
	var w0: float = W.wind_t
	for i in 30:
		await physics_frame
	check(W.sea_t > t0 and W.wind_t > w0 and W.sea_t - t0 < 3.0, "the sea's clock and the wind's run on")
	we.storm = 0.9
	we._target = 0.9
	t0 = W.sea_t
	await process_frame
	await process_frame
	check(W.sea_t - t0 < 0.5, "and a storm getting up doesn't throw them forward")
	var b = g.rowing_boat
	check(absf(b.global_position.y - W.y(b.global_position)) < 0.25, "the rowing boat rides it")
	var buoy = g.atmosphere._buoy
	check(absf(buoy.position.y - W.y(buoy.position)) < 0.25, "so does the bell buoy")
	check(we._breaks.size() == we.BREAKS or we._breaks.is_empty() == false, "waves break at places all round (%d)" % we._breaks.size())
	check(we._breaks.any(func(q): return q[2]) , "against the rock")
	# What's rooted and hung.
	var leaf = Kit.soft("leaf")
	var peg = Kit.soft("pegged")
	var fl = Kit.soft("flag")
	var found := {}
	for n in g.find_children("*", "MeshInstance3D", true, false):
		if n.material_override in [leaf, peg, fl]:
			found[n.material_override] = true
			var c: PackedColorArray = n.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
			var most := 0.0
			for q in c:
				most = maxf(most, q.a)
			if most < 0.05:
				found["still"] = n.name
	check(found.has(leaf) and found.has(peg) and found.has(fl), "garden, thrift, washing and flag are in the wind")
	check(not found.has("still"), "and every one of them gives %s" % found.get("still", ""))

	root.get_node("Run").enter_harbour = true
	var h = await _open("res://scenes/harbour.tscn")
	check(h != null, "Kirkhaven opens")
	Weather_.storm_now = 0.5
	var inside := _range_at(W, Vector2(10.0, 13.0))
	var outside := _range_at(W, Vector2(10.0, 60.0))
	check(inside < outside * 0.75, "the harbour is quieter than the sea outside (%.2f, %.2f)" % [inside, outside])
	check(absf(h._boats[0].position.y + 0.25 - W.y(h._boats[0].position)) < 0.3, "the boats at their moorings ride it")
	print("sea: %d ok, %d failed" % [passes, fails])
	quit(1 if fails > 0 else 0)
