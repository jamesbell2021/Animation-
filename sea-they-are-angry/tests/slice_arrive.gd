extends SceneTree
## Everything that comes, comes up out of the sea, and nowhere else: in Hold the Town at both
## its paces, in Kirkhaven, on the rock and on the holm, each of them is wholly under water
## when it's first there, at a place where the sea has been on the boil a good while already;
## and it's on its way up the shore before its feet are out of the water.
##   godot --headless --path . --script res://tests/slice_arrive.gd

var fails := 0
## Every boil there's been: where, how big, turned which way, and when it began.
var _boils := {}
## What's been seen of each of them (by its id).
var _seen := {}
var _now := 0.0

func check(c: bool, w: String) -> void:
	print(("PASS  " if c else "FAIL  ") + w)
	if not c:
		fails += 1

func _init() -> void:
	_go.call_deferred()

func _tick() -> void:
	await physics_frame
	_now += 1.0 / float(Engine.physics_ticks_per_second)
	for c in get_nodes_in_group("churn"):
		if not _boils.has(c.get_instance_id()):
			_boils[c.get_instance_id()] = {"at": c.global_position, "yaw": c.global_rotation.y, "half": c.half, "since": _now}

func _wait(n: int) -> void:
	for i in n:
		await _tick()

# How long the sea had been on the boil at `p` when something came up there (s), or -1.
func _boiled(p: Vector3) -> float:
	var longest := -1.0
	for b: Dictionary in _boils.values():
		var d := (p - (b["at"] as Vector3)).rotated(Vector3.UP, -float(b["yaw"]))
		if absf(d.x) <= (b["half"] as Vector2).x + 0.8 and absf(d.z) <= (b["half"] as Vector2).y + 0.8:
			longest = maxf(longest, _now - float(b["since"]))
	return longest

# The top of it: its highest bone.
func _top(body: Node) -> float:
	var top := -INF
	for sk: Skeleton3D in body.find_children("*", "Skeleton3D", true, false):
		for i in sk.get_bone_count():
			top = maxf(top, (sk.global_transform * sk.get_bone_global_pose(i)).origin.y)
	return top

# Note one down, the first time it's seen: where, how deep the ground is there, how far its
# head is under, and how long that place had boiled.
func _note(id: int, what: String, p: Vector3, ground: float, body: Node) -> void:
	if not _seen.has(id):
		_seen[id] = {"what": what, "at": p, "ground": ground, "under": Terrain.SEA_LEVEL - _top(body), "boiled": _boiled(p)}

# All of them so far, held against what they should be.
func _judge(where: String, at_least: int, boil: float) -> void:
	var worst := ""
	var least := INF
	var under := INF
	var kinds := {}
	var shallow := {}
	for s: Dictionary in _seen.values():
		kinds[s["what"]] = int(kinds.get(s["what"], 0)) + 1
		shallow[s["what"]] = snappedf(minf(shallow.get(s["what"], INF), s["under"]), 0.01)
		least = minf(least, s["boiled"])
		under = minf(under, s["under"])
		if float(s["ground"]) > Terrain.SEA_LEVEL - 0.5 or float(s["under"]) < 0.0 or float(s["boiled"]) < boil:
			worst += " %s at (%.1f, %.1f): ground %.2f, %.2f m under, boiled %.1f s;" % [s["what"], s["at"].x, s["at"].z, s["ground"], s["under"], s["boiled"]]
	check(_seen.size() >= at_least and worst == "", "%s: all %d of them %s come up from under the sea (%.1f m down at the least), where it had boiled %.1f s or more%s" % [where, _seen.size(), str(kinds), under, least, worst])
	print("   (how far under, by kind: %s)" % str(shallow))
	_seen.clear()
	_boils.clear()

func _go() -> void:
	var splash := root.get_node_or_null("StudioSplash")
	if splash != null:
		splash.queue_free()
	if FileAccess.file_exists("user://run.json"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://run.json"))
	await _hold()
	await _town()
	await _rock()
	print("ALL PASS" if fails == 0 else "FAILED: %d" % fails)
	quit(1 if fails > 0 else 0)

func _load(scene: String, what: String) -> Node:
	paused = false
	change_scene_to_file(scene)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == scene and current_scene.get(what) != null:
			break
	await _wait(10)
	return current_scene

# ---- the fast game ----

func _stand(_g: Node, f: Node) -> Dictionary:
	var c: Dictionary = load("res://scenes/horde/horde_input.gd").blank()
	c["aim"] = f.aim
	return c

# Every kind of them, all along every slope: where each starts from and where it breaks the
# surface are both in the froth.
func _slopes(g: Node) -> void:
	var missed := ""
	var asked := 0
	for front in g.field.fronts.size():
		if g.field.fronts[front].all(func(r) -> bool: return r.wall):
			continue
		for kind: String in g.swarm.KINDS:
			for turn in 6:
				var had := get_nodes_in_group("churn")
				g._coming.clear()
				g._rank_on(front, [kind, kind, kind, kind, kind, kind], 0.0, 0.0, 3)
				var froth := get_nodes_in_group("churn").filter(func(c: Node) -> bool: return not had.has(c))
				for one: Dictionary in g._coming:
					if one["where"].wall:
						continue
					for z: float in [g.swarm.goes_under(kind, one["x"], one["where"].top), g.swarm.surfaces(one["where"], one["x"])]:
						asked += 1
						if not froth.any(func(c: Node) -> bool: return absf(float(one["x"]) - c.global_position.x) <= c.half.x and absf(z - c.global_position.z) <= c.half.y):
							missed += " %s at (%.1f, %.1f)" % [kind, one["x"], z]
				for c in froth:
					c.free()
	g._coming.clear()
	check(asked > 200 and missed == "", "off the slopes, all of them start and break the surface in the froth (%d places)%s" % [asked, missed.left(400)])

func _hold() -> void:
	var script = load("res://scenes/horde/horde.gd")
	script.local_players = 1
	script.quick = false
	for frenzy: bool in [false, true]:
		script.frenzy = frenzy
		var g = await _load("res://scenes/horde/horde.tscn", "swarm")
		g.pilot = _stand
		check(g.frenzy == frenzy, "Hold the Town, %s" % ("in the frenzy" if frenzy else "at its own pace"))
		for f in g.fighters:
			f.max_hp = 1000000
			f.hp = 1000000
		_slopes(g)
		_seen.clear()
		_boils.clear()
		# The fourth wave: some of every sort of them.
		g.wave = 3
		g.phase_t = 0.0
		g.phase = "breath"
		var dry := ""
		var before := {}
		for i in 1500:
			await _tick()
			if g.picking():
				# (The fight waits while a knack's chosen.)
				g.choose(0, 1)
			for m in g.swarm.mobs:
				if m.state == m.EMERGE:
					_note(m.id, m.kind, m.pos, g.field.height(m.pos.x, m.pos.z) if not m.wall else HarbourMap.BASIN, m.body)
				elif not before.has(m.id):
					# (Its first moment on its feet: on the shore, not somewhere in the town.)
					before[m.id] = true
					if not _seen.has(m.id) or m.pos.z < HordeField.LIP.x - 2.6 and m.wall:
						dry = "%s on its feet at (%.1f, %.1f)" % [m.kind, m.pos.x, m.pos.z]
			if _seen.size() >= 60:
				break
		check(dry == "" and before.size() > 5, "none of them is on its feet but by way of the shore (%d) %s" % [before.size(), dry])
		_judge("Hold the Town" + (", the frenzy" if frenzy else ""), 18 if frenzy else 25, 0.8 if frenzy else 1.5)
	script.frenzy = false

# ---- the story ----

func _night(main: Node) -> void:
	var cycle := root.get_node("Cycle")
	cycle._enter(2)
	await _wait(5)
	cycle.running = false
	main.spawner._queue.clear()
	main.spawner._pending.clear()
	for k in get_nodes_in_group("player"):
		k.max_hp = 1000000
		k.hp = 1000000
	_seen.clear()
	_boils.clear()

# Every kind of them, at every landing (or for the camp).
func _landings(main: Node, holm: bool) -> void:
	var sp = main.spawner
	var kinds := ["B", "S", "C"] if holm else ["B", "S", "C", "M"]
	var turns: int = 6 if holm else sp.points.size()
	for i in turns:
		var kind: String = kinds[i % kinds.size()]
		sp._queue_group({"kind": kind, "count": 2, "point": i, "holm": holm})
	for i in 420:
		await _tick()
		for e in get_nodes_in_group("enemies"):
			if e is Eel:
				continue
			_note(e.get_instance_id(), String(e.get_script().get_global_name()), e.global_position, Terrain.height_at(e.global_position.x, e.global_position.z), e)
	for e in get_nodes_in_group("enemies"):
		e.queue_free()
	await _wait(3)

func _town() -> void:
	root.get_node("Players").wanted = 1
	root.get_node("Players").helpers = false
	root.get_node("Run").enter_harbour = true
	var main := await _load("res://scenes/harbour.tscn", "player")
	await _night(main)
	await _landings(main, false)
	_judge("Kirkhaven", 6, 3.5)

func _rock() -> void:
	root.get_node("Run").enter_harbour = false
	root.get_node("Run").story_next = true
	var main := await _load("res://scenes/main.tscn", "player")
	await _night(main)
	await _landings(main, false)
	_judge("the rock", 6, 3.5)
	await _landings(main, true)
	_judge("the holm", 6, 3.5)
	# And the great one, off every beach it may come at: out of deep water, in a turmoil over
	# it before it's to be seen.
	var from := ""
	for at: Vector3 in main.spawner.points:
		_boils.clear()
		main.spawner._spawn_eel(at)
		await _wait(3)
		var eel: Node3D = null
		for e in get_nodes_in_group("enemies"):
			if e is Eel:
				eel = e
		if eel == null:
			from += " none came at %v;" % at
			continue
		var deep: float = Terrain.SEA_LEVEL - Terrain.height_at(eel.origin.x, eel.origin.z)
		if deep < 0.9 or _boiled(eel.origin) < 0.0 or eel._head.is_visible_in_tree():
			from += " at %v: %.2f m deep, boiled %.1f s, seen %s;" % [eel.origin, deep, _boiled(eel.origin), eel._head.is_visible_in_tree()]
		eel.queue_free()
		await _wait(3)
	check(from == "", "the Eel, off each of the %d landings: the sea boils over it, deep, and it isn't there to be seen yet%s" % [main.spawner.points.size(), from])
