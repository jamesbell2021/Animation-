extends SceneTree
## Nothing jumps from one frame to the next. Each of these did: they're gone in a sixtieth of
## a second, and what's left is a feeling that it's badly made. tools/scan_jumps.gd plays the
## game and looks for more of them.
##   godot --headless --fixed-fps 60 --path . --script res://tests/slice_smooth.gd

var fails := 0
var g: Node
var sw: Node

func check(c: bool, w: String) -> void:
	print(("PASS  " if c else "FAIL  ") + w)
	if not c:
		fails += 1

func _init() -> void:
	_go.call_deferred()

func _wait(frames: int) -> void:
	for i in frames:
		await physics_frame
		if g != null and is_instance_valid(g) and g.has_method("picking") and g.picking():
			g.choose(0, 1)

func _stand(_g: Node, f: Node) -> Dictionary:
	var c: Dictionary = load("res://scenes/horde/horde_input.gd").blank()
	c["aim"] = f.aim
	return c

# Where a bone's seen to be.
func _at(sk: Skeleton3D, bone: String) -> Vector3:
	return sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bone)).origin

# The furthest these bones go in one frame, over so many of them; and the furthest one goes
# and is back on the next (which nothing alive does).
func _watch(sk: Skeleton3D, bones: Array, frames: int, each: Callable = Callable()) -> Dictionary:
	var most := 0.0
	var there := 0.0
	var last := {}
	for i in frames:
		await _wait(1)
		if not is_instance_valid(sk):
			break
		if each.is_valid():
			each.call(i)
		for b: String in bones:
			var p := _at(sk, b)
			var ps: Array = last.get(b, [])
			ps.append(p)
			last[b] = ps
			if ps.size() < 3:
				continue
			var a := (ps[-1] as Vector3).distance_to(ps[-2])
			most = maxf(most, a)
			if (ps[-1] as Vector3).distance_to(ps[-3]) < a * 0.5:
				there = maxf(there, a)
	return {"most": most, "there": there}

func _go() -> void:
	var splash := root.get_node_or_null("StudioSplash")
	if splash != null:
		splash.queue_free()
	var script = load("res://scenes/horde/horde.gd")
	script.local_players = 1
	script.quick = false
	script.frenzy = false
	change_scene_to_file("res://scenes/horde/horde.tscn")
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.get("swarm") != null:
			break
	g = current_scene
	sw = g.swarm
	g.pilot = _stand
	g.phase = "breath"
	g.phase_t = 9999.0
	for v in g.folk.all:
		v.state = g.folk.INSIDE
	await _wait(6)
	_clips()
	await _climbers()
	await _thief()
	await _struck()
	await _limp()
	await _keeper()
	await _walkers()
	print("ALL PASS" if fails == 0 else "FAILED: %d" % fails)
	quit(0 if fails == 0 else 1)

# In the clips themselves: what a creature does once leaves it standing as it stands (it had
# its hands on its hips after every blow), and no arm goes most of the way in one frame of it.
func _clips() -> void:
	var arms := ["upper_arm.L", "upper_arm.R", "forearm.L", "forearm.R"]
	var off := 0.0
	var off_in := ""
	var fast := 0.0
	var fast_in := ""
	for who: String in ["drowned", "drowned_b", "drowned_c", "bloated", "smotherer"]:
		var n: Node = load("res://art/characters/%s.glb" % who).instantiate()
		var p: AnimationPlayer = n.find_children("*", "AnimationPlayer", true, false)[0]
		var idle := p.get_animation("idle")
		for clip: String in ["claw", "strike", "hit", "stagger_back", "stagger_fwd", "getup_back", "getup_front", "emerge"]:
			if not p.has_animation(clip):
				continue
			var a := p.get_animation(clip)
			for t in a.get_track_count():
				var bone := String(a.track_get_path(t)).get_slice(":", 1)
				if a.track_get_type(t) != Animation.TYPE_ROTATION_3D or not (bone in arms or bone in ["spine", "chest", "neck", "head"]):
					continue
				var stands := idle.rotation_track_interpolate(idle.find_track(a.track_get_path(t), Animation.TYPE_ROTATION_3D), 0.0)
				var d := rad_to_deg(a.rotation_track_interpolate(t, a.length).angle_to(stands))
				if d > off:
					off = d
					off_in = "%s, %s, %s" % [who, clip, bone]
				if not (clip in ["claw", "strike"]) or not (bone in arms):
					continue
				for i in ceili(a.length * 60.0):
					var turn := rad_to_deg(a.rotation_track_interpolate(t, i / 60.0).angle_to(a.rotation_track_interpolate(t, (i + 1) / 60.0)))
					if turn > fast:
						fast = turn
						fast_in = "%s, %s, %s" % [who, clip, bone]
		n.free()
	check(off < 6.0, "a blow, a stagger or getting up leaves a creature as it stands (%.0f degrees off, %s)" % [off, off_in])
	check(fast < 32.0, "no arm whips round in a frame of a blow (%.0f degrees, %s)" % [fast, fast_in])

func _clear() -> void:
	for o in sw.mobs.duplicate():
		sw._remove(o)
	await _wait(2)

# Shot back as it hauls itself over the quay's edge, and on again, and shot back again.
func _climbers() -> void:
	for far: float in [0.03, 0.12, 0.25]:
		var m = sw.come_ashore("drowned", 4.0, g.field.reach_at(4.0, 7.0), false, 50.0)
		for i in 1500:
			await _wait(1)
			if sw._how_high(m) / 2.2 > far:
				break
		var blows := {"n": 0}
		var w: Dictionary = await _watch(m.skel, ["head", "hips", "hand.L", "hand.R", "foot.L"], 200, func(i: int) -> void:
			if i % 30 == 1 and m.state == 0 and sw._how_high(m) / 2.2 > far * 0.6:
				blows["n"] += 1
				m.slip += 0.05)
		check(blows["n"] >= 2 and w["most"] < 0.2 and w["there"] < 0.12, "shot back off the edge %d times as it comes over it, %.0f%% of the way: it slides, and never jumps (%.2f m in a frame at most)" % [blows["n"], far * 100.0, w["most"]])
		await _clear()

# Over the quay's edge with one of the seven, and the light finds it in mid-air.
func _thief() -> void:
	var m = sw.spawn("drowned", Vector3(3.5, 0.0, 3.0), true)
	g.folk.all[3].pos = m.pos
	g.folk.all[3].state = g.folk.RUNNING
	m.carry = 3
	g.folk.grab(3, m)
	for i in 400:
		await _wait(1)
		if m.state == 6:
			break
	check(m.state == 6 and m.carry == 3, "off the quay with one of the seven")
	await _wait(6)
	var from: Vector3 = m.pos
	sw._let_go(m)
	var w: Dictionary = await _watch(m.skel, ["hips"], 30)
	check(w["most"] < 0.2 and Vector2(m.pos.x - from.x, m.pos.z - from.z).length() < 3.0 and m.pos.z >= from.z, "made to let go in mid-air, it goes on down without them, and not from somewhere else (%.2f m in a frame)" % w["most"])
	await _wait(60)
	check(not sw.mobs.has(m), "and into the sea")
	check(g.folk.all[3].state == g.folk.RUNNING, "they're left on the quay")
	g.folk.all[3].state = g.folk.INSIDE
	await _clear()

# Shot, shot again and caught in the light, all within a few frames.
func _struck() -> void:
	var m = sw.spawn("drowned", Vector3(-9.0, 0.0, 3.0), false, 100.0)
	await _wait(60)
	var w: Dictionary = await _watch(m.skel, ["head", "hips"], 40, func(i: int) -> void:
		if i in [2, 5, 9]:
			sw._play(m, ["hit", "stagger_back", "burn"][[2, 5, 9].find(i)], 1.1, 0.08, true))
	check(w["most"] < 0.14 and w["there"] < 0.04, "one clip on top of another on top of another: it goes from each to the next (%.2f m in a frame)" % w["most"])
	# From behind.
	await _wait(60)
	var on := Vector3(-sin(m.yaw), 0.0, -cos(m.yaw))
	var turn := {"most": 0.0, "was": m.yaw}
	sw.hurt(m, 1, on, 0, 2.6)
	var pitched: bool = m.state == 5 and m.clip == "stagger_fwd"
	for i in 40:
		await _wait(1)
		turn["most"] = maxf(turn["most"], absf(angle_difference(turn["was"], m.yaw)))
		turn["was"] = m.yaw
	check(pitched, "struck from behind, it's pitched on forward")
	check(turn["most"] < 0.3, "and doesn't spin round to face the blow (%.0f degrees in a frame)" % rad_to_deg(turn["most"]))
	await _clear()

# No clip has hold of one that's gone limp.
func _limp() -> void:
	var m = sw.spawn("drowned", Vector3(-9.0, 0.0, 3.0))
	await _wait(20)
	sw.hurt(m, m.hp, Vector3(1.0, 0.0, 0.0), 0, 2.0)
	await _wait(2)
	if m.limp == null:
		check(false, "killed, it goes limp")
		return
	await _wait(20)
	var was: Vector3 = m.limp.middle()
	check(not sw._play(m, "burn", 1.4, 0.14), "the light doesn't set the fallen writhing")
	var gone := 0.0
	for i in 260:
		await _wait(1)
		if m.fade > 0.0 or not is_instance_valid(m.body):
			break
		var now: Vector3 = m.limp.middle() if m.limp != null else _at(m.skel, "hips")
		gone = maxf(gone, now.distance_to(was))
		was = now
	check(gone < 0.35, "and it lies where it fell, stiff or limp (%.2f m in a frame)" % gone)
	await _clear()

# The keeper wheels right round, and fires as fast as the gun will go.
func _keeper() -> void:
	var f: Node = g.fighters[0]
	var way := {"x": 1.0}
	g.pilot = func(_g: Node, _k: Node) -> Dictionary:
		var c: Dictionary = load("res://scenes/horde/horde_input.gd").blank()
		c["aim"] = Vector3(way["x"], 0.0, 0.1).normalized()
		c["fire"] = true
		return c
	await _wait(60)
	var sk: Skeleton3D = f.rig.skeleton
	var w: Dictionary = await _watch(sk, ["head", "hips"], 120, func(i: int) -> void:
		if i % 40 == 5:
			way["x"] = -way["x"])
	check(w["most"] < 0.15 and w["there"] < 0.04, "a keeper wheeling round to fire the other way (%.2f m in a frame)" % w["most"])

# One of the seven comes out of the kirk's gate from hard up against the post, and goes by the
# wynd to the quay: there, and not to and fro. (They walked at the post, and back, for good.)
func _walkers() -> void:
	g.pilot = _stand
	await _clear()
	var v = g.folk.all[2]
	# (The first has been shoved into the post's own square.)
	for from: Vector3 in [Vector3(1.5, 0.0, -21.9), Vector3(1.5, 0.0, -22.1), Vector3(-0.6, 0.0, -22.4), Vector3(9.0, 0.0, -1.0)]:
		v.state = g.folk.OUT
		v.did = false
		v.lead = -1
		v.facing = null
		v.pos = from
		v.seen = from
		v.out_t = 0.0
		v.way = []
		v.was_going = false
		v.spot = Vector3(1.5, 1.3, 0.5)
		var turns := 0
		var was: Vector3 = v.pos
		var way := Vector3.ZERO
		var took := 0
		for i in 900:
			await _wait(1)
			v.out_t = 0.0
			var step: Vector3 = v.pos - was
			step.y = 0.0
			was = v.pos
			took = i
			if v.did:
				break
			if step.length() > 0.01:
				if way != Vector3.ZERO and way.dot(step.normalized()) < -0.2:
					turns += 1
				way = step.normalized()
		check(v.did and turns <= 1, "from (%.1f, %.1f) one of the seven walks to their place on the quay, and doesn't turn back on the way (%.1f s, %d turns back)" % [from.x, from.z, took / 60.0, turns])
	# Let go, they've a moment's grace, whoever had its eye on them.
	var m = sw.spawn("drowned", v.pos + Vector3(0.5, 0.0, 0.0), true, 50.0)
	v.state = g.folk.RUNNING
	v.grace = 2.0
	m.victim = 2
	var taken := false
	for i in 60:
		m.victim = 2
		v.pos = m.pos + Vector3(0.4, 0.0, 0.0)
		await _wait(1)
		taken = taken or v.state == g.folk.CARRIED
	check(not taken, "only just let go, they aren't seized again on the spot")
	v.state = g.folk.INSIDE
	await _clear()
