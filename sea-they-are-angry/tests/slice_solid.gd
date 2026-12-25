extends SceneTree
## What stands about is to be walked round, not through: everything on the quay has a body,
## the shoulder camera stops at it, and whatever can be used in the town, in Hold the Town
## and on the rock can still be walked up to.
## Run: godot --headless --path . --script res://tests/slice_solid.gd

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

func _until(f: Callable, frames: int) -> bool:
	for i in frames:
		if f.call():
			return true
		await physics_frame
	return f.call()

func _open(path: String) -> Node:
	change_scene_to_file(path)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == path and current_scene.get("wildlife") != null:
			for k in 30:
				await physics_frame
			return current_scene
	return null

## How far apart the feet are put down, trying the ground.
var step := 0.5

# Everywhere a keeper can walk to from `from`, as cells `step` across.
func _walk(from: Vector3, within: Rect2, stride: float = 0.5) -> Dictionary:
	step = stride
	var T = load("res://scenes/util/terrain.gd")
	var space: PhysicsDirectSpaceState3D = current_scene.get_world_3d().direct_space_state
	var body := CapsuleShape3D.new()
	body.radius = 0.3
	body.height = 1.15
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = body
	q.collision_mask = 1 | 4 | 8
	var been := {}
	var first := Vector2i((Vector2(from.x, from.z) / step).round())
	var todo: Array[Vector2i] = [first]
	been[first] = T.height_at(from.x, from.z)
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n := c + d
			var p := Vector2(n) * step
			if been.has(n) or not within.has_point(p) or not T.walkable(p.x, p.y):
				continue
			var g: float = T.height_at(p.x, p.y)
			if absf(g - float(been[c])) > 0.6:
				continue
			q.transform = Transform3D(Basis.IDENTITY, Vector3(p.x, g + 0.95, p.y))
			if not space.intersect_shape(q, 1).is_empty():
				continue
			been[n] = g
			todo.append(n)
	return been

# What can be used here but not walked up to.
func _out_of_reach(ground: Dictionary, skip: Callable) -> PackedStringArray:
	var out := PackedStringArray()
	for n in get_nodes_in_group("interactable"):
		if not (n is Node3D) or not n.has_method("interact_prompt") or skip.call(n):
			continue
		var near := INF
		for c: Vector2i in ground:
			var p := Vector3(float(c.x) * step, float(ground[c]), float(c.y) * step)
			if absf(n.global_position.y - p.y) > 1.5 or Vector2(p.x - n.global_position.x, p.z - n.global_position.z).length() > 9.0:
				continue
			near = minf(near, n.surface_distance(p) if n.has_method("surface_distance") else Vector2(p.x - n.global_position.x, p.z - n.global_position.z).length())
		if near > 2.0:
			var s: Script = n.get_script()
			out.append("%s at %.1f, %.1f (%.1f m)" % [s.resource_path.get_file() if s != null else n.get_class(), n.global_position.x, n.global_position.z, near])
	return out

# Every thing set down as solid: is there something there to bump into?
func _through(space: PhysicsDirectSpaceState3D) -> PackedStringArray:
	var out := PackedStringArray()
	var ball := SphereShape3D.new()
	ball.radius = 0.12
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.collision_mask = 4
	for c in current_scene.get_children():
		if not c.has_meta("firm"):
			continue
		for s: Array in c.get_meta("firm"):
			var mid: Vector3 = s[1] if s[0] is Vector3 else Vector3(0.0, float(s[1]) * 0.5, 0.0)
			q.transform = Transform3D(Basis.IDENTITY, (c as Node3D).to_global(mid))
			if space.intersect_shape(q, 1).is_empty():
				out.append("%s at %.1f, %.1f" % [c.name, c.position.x, c.position.z])
	return out

func _go() -> void:
	var splash := root.get_node_or_null("StudioSplash")
	if splash != null:
		splash.queue_free()
	var T = load("res://scenes/util/terrain.gd")
	var Map = load("res://scenes/harbour/harbour_map.gd")
	var Director = load("res://scenes/world/camera_director.gd")
	var run := root.get_node("Run")
	var cycle := root.get_node("Cycle")

	# ---- the town ----
	run.enter_harbour = true
	var h = await _open("res://scenes/harbour.tscn")
	cycle.running = false
	check(await _until(func(): return run.active and h.player != null, 300), "Kirkhaven, by day")
	var p = h.player
	for k in h.players:
		if k != p:
			k.set_physics_process(false)
	var space: PhysicsDirectSpaceState3D = h.get_world_3d().direct_space_state
	var things := h.get_children().filter(func(c): return c.has_meta("firm"))
	check(things.size() > 35 and _through(space).is_empty(), "%d things on the quay and in the kirkyard, all of them solid %s" % [things.size(), ", ".join(_through(space))])
	var box: Node3D
	for c in things:
		if String(c.name).begins_with("PhoneBox"):
			box = c
	# Straight at the phone box, and it stops them.
	p.global_position = box.position + Vector3(0.0, 0.1, 2.4)
	p.velocity = Vector3.ZERO
	Input.action_press("move_up")
	for i in 120:
		await physics_frame
	Input.action_release("move_up")
	var gap: float = Vector2(p.global_position.x - box.position.x, p.global_position.z - box.position.z).length()
	check(gap > 0.6, "walk at the phone box and it's in the way (%.2f m from its middle)" % gap)
	# With their back to it, over the shoulder: the camera's this side of it.
	p.global_position = box.position + Vector3(0.0, 0.1, 1.1)
	p.velocity = Vector3.ZERO
	h.director.set_view(1)
	Director.eye.yaw = PI
	await _until(func(): return Director.looking and Director.eye.blend >= 1.0, 240)
	Director.eye.yaw = PI
	for i in 60:
		await physics_frame
	var cam: Camera3D = h.director.main_camera
	var see := PhysicsRayQueryParameters3D.create(p.global_position + Vector3(0.0, 1.5, 0.0), cam.global_position, 4 | 1)
	check(space.intersect_ray(see).is_empty(), "back to back with it, the camera's on their side of it (%.1f m off)" % cam.global_position.distance_to(p.global_position))
	check(cam.global_position.distance_to(p.global_position) < 6.0, "over the shoulder, it is")
	h.director.set_view(0)
	await _until(func(): return Director.eye.blend <= 0.0, 240)
	var ground := _walk(Vector3(Map.START.x, 0.0, Map.START.y), Map.NAV_RECT)
	# (What's down in the hidden rooms is a long way off to the side, through their doors.)
	var lost := _out_of_reach(ground, func(n): return n.global_position.x > 300.0)
	check(ground.size() > 3000 and lost.is_empty(), "and all there is to use in the town can be walked up to (%d m2 of it) %s" % [ground.size() * step * step, ", ".join(lost)])
	# The town's paths keep clear of them.
	var bumps := PackedStringArray()
	for a: Vector2 in [Map.START, Map.GENERATOR_AT + Vector2(2.6, 0.0), Map.KIRK_GATE, Vector2(12.0, 2.5), Vector2(30.0, 1.0)]:
		for b: Vector2 in [Vector2(-27.0, 3.5), Vector2(0.0, 28.0), Vector2(8.6, 2.0), Vector2(-19.0, 1.8), Vector2(26.0, 1.0), Vector2(0.0, -23.0)]:
			var way: Array = Map.path(Vector3(a.x, 0.0, a.y), Vector3(b.x, 0.0, b.y), false)
			var from := Vector2(way[0].x, way[0].z) if not way.is_empty() else a
			for i in range(1, way.size()):
				var to := Vector2(way[i].x, way[i].z)
				for s in 21:
					var at := from.lerp(to, float(s) / 20.0)
					for c in things:
						if Vector2(c.position.x, c.position.z).distance_to(at) < 0.3:
							bumps.append("%s at %.1f, %.1f" % [c.name, at.x, at.y])
				from = to
	check(bumps.is_empty(), "the town's paths go round them %s" % ", ".join(bumps.slice(0, 4)))

	# ---- Hold the Town ----
	load("res://scenes/ui/horde_intro.gd").seen = true
	var g = await _open("res://scenes/horde/horde.tscn")
	var F = load("res://scenes/horde/horde_field.gd")
	var shut := 0
	var solid := 0
	for c in g.get_children():
		if c.has_meta("firm"):
			solid += 1
			var i := int(floor(c.position.x - F.RECT.position.x))
			var j := int(floor(c.position.z - F.RECT.position.y))
			for di in [-1, 0, 1]:
				for dj in [-1, 0, 1]:
					var k: int = clampi(j + dj, 0, F.H - 1) * F.W + clampi(i + di, 0, F.W - 1)
					if g.field.open[k] == 0:
						shut += 1
						break
	check(solid > 35 and shut > solid / 2, "Hold the Town: the horde goes round them (%d of them)" % solid)
	var kirk: int = g.field.kirk_cell.y * F.W + g.field.kirk_cell.x
	g.field.finish()
	g.field.flood_kirk()
	var cut_off := 0
	for k in g.field.open.size():
		if g.field.open[k] == 1 and g.field.to_kirk[k] >= F.FAR:
			cut_off += 1
	check(g.field.open[kirk] == 1 and g.field.edges.size() > 40 and cut_off == 0, "and from everywhere they climb out there's a way to the kirk (%d places), with nowhere to be penned in" % g.field.edges.size())
	var at: Vector3 = g.seats[0].global_position
	var floor_ := _walk(at, Map.NAV_RECT)
	check(floor_.size() > 3000, "the keepers have the run of the place (%d m2)" % (floor_.size() * step * step))
	# A drowned man's arm is a metre and a half long: nowhere to stand that's further than
	# that from ground they can come to.
	var safe := PackedStringArray()
	for c: Vector2i in floor_:
		var p2 := Vector2(c) * step
		var in_: Vector2i = F.cell_of(p2.x, p2.y)
		var near := INF
		for di in range(-3, 4):
			for dj in range(-3, 4):
				var i: int = in_.x + di
				var j: int = in_.y + dj
				if i < 0 or j < 0 or i >= F.W or j >= F.H or g.field.open[j * F.W + i] == 0 or g.field.to_kirk[j * F.W + i] >= F.FAR:
					continue
				var o: Vector2 = F.centre(i, j)
				near = minf(near, p2.distance_to(p2.clamp(o - Vector2(0.5, 0.5), o + Vector2(0.5, 0.5))))
		if near > 1.5:
			safe.append("%.1f, %.1f" % [p2.x, p2.y])
	check(safe.is_empty(), "and nowhere to stand that the drowned can't get at (%d) %s" % [safe.size(), " | ".join(safe.slice(0, 60))])

	# ---- the rock ----
	run.chapter = 1
	T.chapter = 1
	var m = await _open("res://scenes/main.tscn")
	await _until(func(): return m.player != null, 300)
	var c0: Vector2 = T.CAMP_C
	var camp := _walk(Vector3(c0.x, 0.0, c0.y), Rect2(c0 - Vector2(16.0, 14.0), Vector2(32.0, 28.0)), 0.25)
	lost = _out_of_reach(camp, func(n): return not T.in_camp(n.global_position.x, n.global_position.z) or n.global_position.y > T.HOLM_HEIGHT + 1.4)
	check(camp.size() * step * step > 300.0 and lost.is_empty(), "the camp on the rock: everything in it can be walked up to (%d m2) %s" % [camp.size() * step * step, ", ".join(lost)])
	print("%d passed, %d failed" % [passes, fails])
	print("ALL PASS" if fails == 0 else "FAILED: %d" % fails)
	T.chapter = 1
	quit(1 if fails > 0 else 0)
