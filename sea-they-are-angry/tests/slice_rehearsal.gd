extends SceneTree
## A place gone through behind the loading line (scenes/util/rehearsal.gd) is left as it was:
## everything in it is where it was, hidden or shown as it was, with nothing added; nothing's
## heard and nobody's hurt meanwhile; and it can be left half way, or stuck, and the game goes
## on all the same.
##   godot --headless --path . --script res://tests/slice_rehearsal.gd

const TOWN := "res://scenes/harbour.tscn"

var fails := 0

func check(c: bool, w: String) -> void:
	print(("PASS  " if c else "FAIL  ") + w)
	if not c:
		fails += 1

func _init() -> void:
	_go.call_deferred()

# (With no window nothing's drawn: each frame says it has been.)
func _frames(n: int, over: Callable = Callable()) -> int:
	for i in n:
		if over.is_valid() and over.call():
			return i
		await process_frame
		RenderingServer.frame_post_draw.emit()
	return n

# What there is under `n`, and how each thing stands.
func _all(n: Node, out: Dictionary = {}) -> Dictionary:
	if n.is_queued_for_deletion():
		return out
	var is_ := [n.process_mode]
	if n is Node3D or n is CanvasItem or n is CanvasLayer:
		is_.append(n.get("visible"))
	if n is Camera3D:
		is_.append((n as Camera3D).current)
	if n is GeometryInstance3D:
		is_.append_array([(n as GeometryInstance3D).layers, (n as GeometryInstance3D).material_overlay])
	if n is GPUParticles3D:
		is_.append((n as GPUParticles3D).emitting)
	if n is Viewport:
		is_.append((n as Viewport).scaling_3d_scale)
	out[n] = is_
	for c in n.get_children():
		_all(c, out)
	return out

# The names of what's not as it was. (A keeper's own arms are made the first time anyone
# looks out of their eyes, and kept.)
func _other(was: Dictionary, now: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for n: Variant in was:
		if not is_instance_valid(n) or not now.has(n):
			out.append("something gone")
		elif was[n] != now[n]:
			out.append("%s %s, was %s" % [root.get_path_to(n), now[n], was[n]])
	for n: Node in now:
		if not was.has(n) and n.name != &"OwnArms":
			out.append("%s, new" % root.get_path_to(n))
	return out

func _through(place: Node, what: String) -> void:
	var audio: Node = root.get_node("Audio")
	var was := _all(root)
	var r := Rehearsal.new()
	var line: Array[float] = []
	r.run(place, false, func(share: float) -> void: line.append(share))
	check(paused and audio.hush and place.process_mode != Node.PROCESS_MODE_ALWAYS, "%s: held still, and quiet, while it's gone through" % what)
	var n: int = await _frames(900, func() -> bool: return not r.going_on())
	check(r.through and n < 900, "all of it, in %d frames" % n)
	var up := line.size() > 5 and line[-1] > 0.9
	for i in range(1, line.size()):
		up = up and line[i] >= line[i - 1] and line[i] <= 1.0
	check(up, "the line only ever goes up, and all the way")
	check(not paused and not audio.hush, "and then it's let go")
	var other := _other(was, _all(root))
	check(other.is_empty(), "as it was%s" % ("" if other.is_empty() else ": NOT %d, %s" % [other.size(), " | ".join(other.slice(0, 6))]))

func _go() -> void:
	var run: Node = root.get_node("Run")
	Rehearsal.longest = 600000

	# ---- the fast game ----
	HordeGame.quick = true
	HordeGame.start(self, 1)
	for i in 900:
		await process_frame
		if current_scene is HordeGame and current_scene.is_node_ready():
			break
	var g := current_scene as HordeGame
	g.process_mode = Node.PROCESS_MODE_DISABLED
	var f: Fighter = g.seats[0]
	var is_ := [f.hp, f.global_position, g.score]
	await _through(g, "Hold the Town")
	check(g.swarm.mobs.is_empty() and g.build.built.is_empty() and g.build.fires.is_empty() and g.loot.items.is_empty() and g.gore.lens.is_empty(), "nothing on the quay that wasn't: no creature, no barricade, no fire, nothing dropped")
	check(is_ == [f.hp, f.global_position, g.score], "the keeper's as well as ever, and where they stood")

	# ---- not enough time ----
	Rehearsal.longest = 0
	var was := _all(root)
	var r := Rehearsal.new()
	r.run(g, false, func(_s: float) -> void: pass)
	await _frames(20, func() -> bool: return not r.going_on())
	check(not r.going_on() and not r.through and not paused, "when there's no time left it stops, and says it hasn't been all through")
	check(_other(was, _all(root)).is_empty(), "with everything as it was")
	Rehearsal.longest = 600000

	# ---- left half way ----
	r = Rehearsal.new()
	r.run(g, false, func(_s: float) -> void: pass)
	await _frames(40)
	check(r.going_on() and paused, "in the middle of it")
	run.enter_harbour = true
	run.harbour_continue = false
	change_scene_to_file(TOWN)
	await _frames(400, func() -> bool: return current_scene != null and current_scene.scene_file_path == TOWN and current_scene.is_node_ready())
	await _frames(3)
	check(not r.going_on() and not r.through and not paused and not root.get_node("Audio").hush, "the place is left, and it's all let go")

	# ---- the story's ----
	var town := current_scene
	town.process_mode = Node.PROCESS_MODE_DISABLED
	var foes := get_nodes_in_group("enemies").size()
	await _through(town, "Kirkhaven")
	check(get_nodes_in_group("enemies").size() == foes, "and nothing's come up out of the sea")

	print("ALL PASS" if fails == 0 else "FAILED: %d" % fails)
	quit(1 if fails > 0 else 0)
