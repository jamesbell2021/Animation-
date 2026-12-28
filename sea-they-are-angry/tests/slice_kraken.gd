extends SceneTree
## Act Two as the story tells it, and its end: the survivors in the camp, what they
## bring, the diary, the kraken (rising, the camp, the lighthouse, blinded by the beam,
## its arms cut back), its death, the clear sky and the end card.
##   godot --headless --path . --script res://tests/slice_kraken.gd

var fails := 0
var _ended := ""

func check(c: bool, w: String) -> void:
	print(("PASS  " if c else "FAIL  ") + w)
	if not c:
		fails += 1

func _init() -> void:
	_go.call_deferred()

func _wait(frames: int) -> void:
	for i in frames:
		await physics_frame

# An arm that's up over the water and not flinching (nor striking, if it's to be `idle`):
# waits for one, for they go under when they're hurt.
func _an_arm(kr: Kraken, idle: bool = false, but: int = -1) -> int:
	for t in 900:
		for i in 8:
			if i != but and kr.body.arm_out(i) and not kr.body.arm_recoiling(i) and not (idle and kr.body.arm_busy(i)):
				return i
		await physics_frame
	check(false, "it has an arm up")
	return 0

# One of its two set pieces, by hand (they don't play headless).
func _cine(main: Node, kr: Node3D, story: Node, dying: bool) -> Node:
	var c = load("res://scenes/ui/kraken_cine.gd").new()
	c.main = main
	c.kraken = kr
	c.story = story
	c.dying = dying
	main.add_child(c)
	return c

func _names_showing(main: Node) -> int:
	var n := 0
	for l: Label3D in main.find_children("*", "Label3D", true, false):
		n += 1 if l.no_depth_test and l.layers != 0 else 0
	return n

# Its camera isn't in the ground, the sea or a wall, and that point's in the picture.
func _in_the_open(cam: Camera3D) -> bool:
	var p := cam.global_position
	if p.y < maxf(Terrain.height_at(p.x, p.z), Terrain.SEA_LEVEL) + 0.5:
		return false
	var q := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 0.25
	q.shape = ball
	q.transform.origin = p
	q.collision_mask = 1
	return cam.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

# How near the nearest of its arms, as they're drawn, comes to a point.
func _arm_off(kr: Node3D, p: Vector3) -> float:
	var least := 99.0
	for a in kr.body._arms:
		if not a.inst.visible:
			continue
		for i in a.spine.size():
			var thick: float = kr.body.arm_thick(roundi(float(i) / float(a.spine.size() - 1) * float(kr.body.RINGS - 1)))
			least = minf(least, p.distance_to(a.spine[i]) - 0.6 * thick * a.bent)
	return least

# Its coming, watched all through.
func _cine_rise(main: Node, kr: Node3D) -> void:
	var names0 := _names_showing(main)
	var mode0: int = main.director.process_mode
	var c = _cine(main, kr, null, false)
	var glow = c._glow
	var own := func() -> int:
		return kr.find_children("*", "MeshInstance3D", true, false).filter(func(m: Node) -> bool: return (m as MeshInstance3D).layers & KrakenCine.ITS_LAYER != 0).size()
	var lit_up: int = own.call()
	check(paused and names0 > 0 and _names_showing(main) == 0 and not main.hud.visible, "as it comes the world holds still, and no names (%d) or cards are in the way" % names0)
	var open := true
	var seen := [0, 0, 0]
	var of := [0, 0, 0]
	var lit := false
	var room := 99.0
	var lids := [-9.0, 9.0]
	for i in 200000:
		await process_frame
		if not is_instance_valid(c) or c._done:
			break
		if c._going:
			Engine.time_scale = 1.0
		open = open and _in_the_open(c._cam)
		var body = kr.body
		room = minf(room, _arm_off(kr, c._cam.global_position))
		if c._t > c.RISE_CUT + 1.2:
			var shot := 0 if c._t < c.RISE_CUT2 else (1 if c._t < c.RISE_CUT3 else 2)
			of[shot] += 1
			if c._cam.is_position_in_frustum(kr.global_position + Vector3(0.0, 0.5 + 3.0 * body.risen, 0.0)) and (shot == 0 or body.eye_points().all(func(e: Vector3) -> bool: return c._cam.is_position_in_frustum(e))):
				seen[shot] += 1
		if absf(c._t - c.RISE_CUT3) < 0.12:
			lids[0] = maxf(lids[0], -body._lids[0][0].rotation.x)
		elif c._t > c.RISE_CUT3 + 0.7:
			lids[1] = minf(lids[1], -body._lids[0][0].rotation.x)
		for sl: Searchlight in get_nodes_in_group("searchlights"):
			lit = lit or (sl.is_lit() and Geo.flat_dist(sl.aim_point(), kr.global_position) < 3.0)
	check(open, "wherever its camera stands is out in the open")
	check(of.min() > 0 and seen == of, "and it's in the picture: from out at sea, and both its eyes through the wire and face to face (%s of %s frames)" % [seen, of])
	check(room > 1.0, "none of its arms comes across the lens (%.1f m off at the nearest)" % room)
	check(lids[0] > 0.0 and lids[1] < -0.4, "its eyes are shut as we come to its face, and open (%.2f, %.2f)" % lids)
	check(lit, "a searchlight has found it")
	await process_frame
	check(lit_up > 0 and own.call() == 0 and not is_instance_valid(glow), "the lamplight on its face is put away after (%d parts of it were lit)" % lit_up)
	var parted := 0.0
	for h: Vector3 in main.atmosphere.fog._holes():
		if Vector2(h.x - kr.global_position.x, h.y - kr.global_position.z).length() < 1.0:
			parted = h.z
	check(parted > 25.0, "and the fog has parted round it (%.0f m)" % parted)
	check(not paused and _names_showing(main) == names0 and main.hud.visible and main.director.process_mode == mode0 and kr.phase == "camp_east", "then everything's as it was, and it has turned on the camp")

func _go() -> void:
	if FileAccess.file_exists("user://run.json"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://run.json"))
	var prof := FileAccess.get_file_as_string("user://profile.json") if FileAccess.file_exists("user://profile.json") else ""
	var pl = root.get_node("Players")
	var run = root.get_node("Run")
	var stock = root.get_node("Stock")
	var cyc = root.get_node("Cycle")
	pl.wanted = 1
	pl.helpers = true
	run.story_next = true
	change_scene_to_file("res://scenes/main.tscn")
	for i in 900:
		if current_scene != null and current_scene.get("player") != null and current_scene.player != null:
			break
		await process_frame
	await _wait(5)
	var main = current_scene
	cyc.running = false
	main.spawner.process_mode = Node.PROCESS_MODE_DISABLED
	for k in main.players:
		if k.ai:
			k.get_node("KeeperAI").process_mode = Node.PROCESS_MODE_DISABLED
	root.get_node("Events").run_ended.connect(func(reason: String, _n: int) -> void: _ended = reason)
	var story = main.story

	# The survivors.
	check(run.story and story != null and story.people.size() == 7 and run.villagers.size() == 7, "the story on the rock: all seven in the camp")
	var one: Villager = story.people[0]
	check(Terrain.in_camp(one.global_position.x, one.global_position.z, 1.0) and one.visible, "by day they are about the camp")
	check(Rescue.night() > 2 and Rescue.countdown().contains("it comes in"), "nothing is coming to take them off: %s" % Rescue.countdown())
	cyc._enter(cyc.Phase.DUSK)
	cyc.running = false
	await _wait(3)
	check(not one.visible and one.state == "inside", "at dusk they keep to the huts")
	cyc._enter(cyc.Phase.NIGHT)
	cyc.running = false
	var hut: Structure = main.camp.buildings.values()[0]
	hut.take_damage(100000)
	await _wait(3)
	check(run.villagers.size() == 6 and run.lost.size() == 1, "a hut wrecked in the night costs one of them (%s)" % str(run.lost))
	stock.set_amount("shells", 0)
	stock.set_amount("arrows", 0)
	main.player.hp = 30
	cyc._enter(cyc.Phase.DAWN)
	cyc.running = false
	await _wait(3)
	check(stock.get_amount("shells") == (2 if run.villagers.has("geddes") else 0) and stock.get_amount("arrows") == (4 if run.villagers.has("main") else 0), "at dawn the living bring what they can")
	check(main.player.hp == main.player.max_hp or not run.villagers.has("buchan"), "and the nurse sees to the keepers")
	check(one.state == "lost" or one.visible, "and they come out again")
	check(not run.diary_read, "the diary's last pages are not read yet")
	run.night = Rescue.night() - 2
	cyc._enter(cyc.Phase.NIGHT)
	cyc.running = false
	cyc._enter(cyc.Phase.DAWN)
	cyc.running = false
	await _wait(3)
	check(run.diary_read and run.night == Rescue.night() - 1, "with a few nights left, they are")

	# The last night.
	run.night = Rescue.night()
	cyc._enter(cyc.Phase.DUSK)
	cyc.running = false
	await _wait(3)
	var living: Array = story._living()
	var on_crag := 0
	for v in living:
		if v.fighting and Vector2(v.global_position.x, v.global_position.z).length() < 4.0 and v.global_position.y > Terrain.CRAG_TOP - 1.0:
			on_crag += 1
	check(on_crag == living.size() and living.size() == 6, "the last dusk: the survivors stand with the keepers on the crag")
	check(living.all(func(v): return v.huddled and not v._label.visible), "and there's no heap of names over them")
	cyc._enter(cyc.Phase.NIGHT)
	cyc.running = false
	check(story.kraken == null, "it has not come yet")
	story.raise_kraken()
	var kr: Kraken = story.kraken
	check(kr != null and kr.phase == "rise" and kr.hp == kr.max_hp and kr.max_hp >= Kraken.BASE_HP * 0.5, "it rises off the east of the holm (%d)" % kr.max_hp)
	check(kr.fighters.size() == 6 and kr.eye_points().is_empty(), "the survivors are its enemies too; its eyes are still under")
	check((kr._head + kr._tips).all(func(p): return not p.is_in_group("enemies")), "and there's nothing of it for anything to take for a creature")
	var stages: Array = []
	kr.stage_changed.connect(func(n: int) -> void: stages.append(n))
	Engine.time_scale = 6.0
	await _cine_rise(main, kr)
	for i in 3000:
		await physics_frame
		if kr.phase == "camp_east":
			break
	Engine.time_scale = 1.0
	check(kr.phase == "camp_east" and kr.body.risen > 0.9 and kr.stage == 1 and stages == [1], "and turns on the camp: stage 1, it takes the camp")
	var sides: PackedFloat32Array = main._sea_mat.get_shader_parameter("beast_round")
	var wide := 0.0
	var narrow := 99.0
	for r in sides:
		wide = maxf(wide, r)
		narrow = minf(narrow, r)
	check(float(main._sea_mat.get_shader_parameter("beast_white")) > 0.3 and wide < 9.0 and narrow > 2.0, "the sea breaks white all round it, %.1f to %.1f m out" % [narrow, wide])
	var arms_up := 0
	for p: Vector3 in main._sea_mat.get_shader_parameter("beast_arms"):
		arms_up += 1 if p.z > 0.0 else 0
	check(arms_up >= 3, "and round its arms where they come up through it (%d)" % arms_up)
	check(kr.camp_had >= 3, "what is left of the camp stands when it comes (%d)" % kr.camp_had)
	# From the light it's off the side of the picture: one arrow for it, however many places
	# there are on it to hit, and none for what's still under the water.
	var its := 0
	var arms_ashore := 0
	for p in kr._tips:
		arms_ashore += 0 if KrakenPart.put_by(p) else 1
	var pointed := 0
	for m: Array in main.hud.markers._gather():
		its += 1 if m[3] else 0
		pointed += int(m[2])
	check(its == 1 and pointed <= 1 + arms_ashore, "one arrow points to it, at the edge of the picture (%d marked, %d arms ashore)" % [pointed, arms_ashore])

	# Stage 1: fire drives an arm back over the wire.
	var hut0: Node3D = main.camp.buildings["mess"]
	# (The camp's own lights drive its arms back too as they sweep, now and then every one of
	# them: they're put out for this.)
	for sl: Searchlight in get_nodes_in_group("searchlights"):
		sl.process_mode = Node.PROCESS_MODE_DISABLED
	var fa: int = await _an_arm(kr, true)
	kr.body.arm_slam(fa, hut0.global_position, 3.0)
	await _wait(20)
	var hp_f := kr.hp
	var rec0: int = kr.recoils
	kr.struck(fa, 20, "flame", Vector3.FORWARD, null, hut0.global_position)
	check(kr.body.arm_recoiling(fa) and not kr.body.arm_busy(fa) and kr.recoils == rec0 + 1 and kr._arm_shy[fa] > 0.0, "flame on a camp arm makes it recoil (and calls its slam off)")
	await _wait(60)
	check(kr.hp < hp_f - 20 and kr._burning > 0.0, "and it burns (%d -> %d)" % [hp_f, kr.hp])
	check(kr._free_arm(hut0.global_position) != fa, "a burnt arm won't come again for a while")
	var gone_under: bool = not kr.body.arm_out(fa)
	check(kr._tips[fa].light_probe_points().is_empty() == gone_under and kr._tips[fa].is_in_group("enemies") != gone_under, "and once it's under there's nothing there to aim at")
	var fb: int = await _an_arm(kr, false, fa)
	kr.burn(3.0, fb)
	check(kr.body.arm_recoiling(fb), "a petrol bomb's fire on an arm does it too")
	# A searchlight held on an arm.
	var fc: int = await _an_arm(kr)
	check(not kr._tips[fc].light_probe_points().is_empty(), "over the wire a light can find its arms")
	# (The helpers are shooting: only this light is to count.)
	kr._arm_lit[fc] = 0.0
	kr._arm_sting[fc] = -100000
	kr._arm_hp[fc] = Kraken.ARM_HP
	for i in 12:
		kr._tips[fc].in_light(Lamp.Mode.WIDE, 1.0 / 60.0)
		await physics_frame
	check(not kr.body.arm_recoiling(fc), "a light just passing over an arm does nothing")
	for i in 60:
		kr._tips[fc].in_light(Lamp.Mode.WIDE, 1.0 / 60.0)
		await physics_frame
		if kr.body.arm_recoiling(fc):
			break
	check(kr.body.arm_recoiling(fc), "a searchlight held on an arm makes it pull back")
	# Arrows sting.
	var fd: int = await _an_arm(kr)
	# (The helpers are shooting at it too: whatever they've done to this one doesn't count.)
	kr._arm_sting[fd] = 0
	kr._arm_hp[fd] = Kraken.ARM_HP
	kr.struck(fd, 22, "arrow", Vector3.FORWARD, null, hut0.global_position)
	var stung_once: bool = kr.body.arm_recoiling(fd)
	kr.struck(fd, 22, "arrow", Vector3.FORWARD, null, hut0.global_position)
	check(not stung_once and kr.body.arm_recoiling(fd), "two good arrows sting an arm back")
	for sl: Searchlight in get_nodes_in_group("searchlights"):
		sl.process_mode = Node.PROCESS_MODE_INHERIT

	# An arm coming down on the wire takes its posts with it.
	Engine.time_scale = 1.0
	var row: PostRow = main.camp.posts
	check(row.at.size() > 20, "the wire hangs on posts of its own (%d)" % row.at.size())
	var near := -1
	for i in row.at.size():
		if not row.is_broken(i) and (near < 0 or Geo.flat_dist(row.at[i].origin, kr.global_position) < Geo.flat_dist(row.at[near].origin, kr.global_position)):
			near = i
	var strung: CampWire = null
	for w in main.camp.wire:
		if w.post_ids.has(near):
			strung = w
	var gone0 := row.count_broken()
	var hp_w := strung.hp
	var arm := -1
	for t in 400:
		arm = kr._free_arm(row.at[near].origin)
		if arm >= 0:
			break
		await physics_frame
	kr.body.arm_slam(arm, row.at[near].origin, 0.3)
	for t in 120:
		await physics_frame
		if row.is_broken(near):
			break
	check(row.is_broken(near) and row.count_broken() > gone0, "a kraken's arm snaps the posts it hits (%d gone)" % (row.count_broken() - gone0))
	var b := strung.post_ids.find(near)
	await _wait(3)
	check(strung.hp < hp_w and strung._bay_down(mini(b, strung.bays.size() - 1)) and not strung.bays[mini(b, strung.bays.size() - 1)][0].visible, "and the wire between them comes down (%d of %d)" % [strung.hp, hp_w])
	check(PostRow._loose.any(func(p) -> bool: return is_instance_valid(p)), "the pieces fly")
	for t in 20:
		strung.repair(30)
	check(not row.is_broken(near) and strung.bays[0][0].visible, "mended, they stand again")
	var stakes: Fence = null
	for s in get_nodes_in_group("structures"):
		if s is Fence and not s.is_destroyed():
			stakes = s
	stakes.smash(Vector3(4.0, 0.0, 0.0))
	check(stakes.is_destroyed(), "a fence on the rock goes the same way")
	stakes.repair(1000)
	var ledge: PostRow = main.get_node("LedgeRope")
	ledge.snap(3, Vector3(3.0, 0.0, 0.0))
	check(ledge.is_broken(3) and ledge.get_children().filter(func(n) -> bool: return n is MeshInstance3D and not n.visible).size() == 2, "and so do the crag's rope posts, with the rope")

	# It brings the camp down, then works round the north.
	Engine.time_scale = 6.0
	var standing: int = main.camp.targets().size() + main.camp.wire.filter(func(w): return not w.is_destroyed()).size()
	for i in 3000:
		await physics_frame
		var now: int = main.camp.targets().size() + main.camp.wire.filter(func(w): return not w.is_destroyed()).size()
		if now < standing - 2 or kr.phase != "camp_east":
			break
	var after: int = main.camp.targets().size() + main.camp.wire.filter(func(w): return not w.is_destroyed()).size()
	check(after < standing, "its arms bring the camp down (%d standing, was %d)" % [after, standing])
	if kr.phase == "camp_east":
		kr._phase_t = Kraken.CAMP_TIME + 1.0
	for i in 600:
		await physics_frame
		if kr.phase == "camp_north" and kr._way.is_empty():
			break
	check(kr.phase == "camp_north" and kr.stage == 1, "then works round the north of the holm, still at the camp")
	if kr.phase == "camp_north":
		kr._phase_t = Kraken.CAMP_TIME * 2.0
	for i in 60:
		await physics_frame
		if kr.phase == "cross":
			break
	Engine.time_scale = 1.0
	check(kr.phase == "cross" and kr.stage == 2 and stages == [1, 2] and kr.camp_left >= 0 and kr.camp_left <= kr.camp_had, "stage 2: it comes round for the light (the camp: %d of %d left)" % [kr.camp_left, kr.camp_had])

	# Stage 2: an arm laid on the rock shows its wound, and cutting it slows it.
	await _wait(30)
	var lh: Vector3 = main.lighthouse.global_position
	var land := Vector3.INF
	var dir: Vector3 = (lh - kr.global_position)
	dir.y = 0.0
	for k in 40:
		var q: Vector3 = kr.global_position + dir.normalized() * (6.0 + float(k) * 0.5)
		if Terrain.height_at(q.x, q.z) > Terrain.SEA_LEVEL + 0.6:
			land = q + dir.normalized() * 2.5
			break
	land.y = Terrain.height_at(land.x, land.z)
	var ca := kr._free_arm(land)
	kr.body.arm_slam(ca, land, 0.4, Kraken.LIE_CROSS)
	var lay := false
	for i in 240:
		await physics_frame
		if kr._tips[ca].global_position.y > -10.0 and kr.body._arms[ca].mark.visible:
			lay = true
			break
	check(lay and kr._told_cut, "an arm laid on the rock in the crossing can be cut, and shows a glowing wound")
	await _wait(60)
	check(kr.body.arm_busy(ca) and kr._tips[ca].global_position.y > -10.0, "and lies there long enough to cut (%.1f s)" % Kraken.LIE_CROSS)
	var sp0: float = kr.cross_speed()
	var hp_c := kr.hp
	kr.struck(ca, Kraken.ARM_HP, "hook", Vector3.FORWARD, null, land)
	check(kr.cross_cuts == 1 and kr.cross_speed() == 0.0 and hp_c - kr.hp == Kraken.SEVER_DAMAGE_CROSS, "cut in the crossing: it stops, and it costs it dear (%d)" % (hp_c - kr.hp))
	kr._stall = 0.0
	check(kr.cross_speed() < sp0 - 0.01, "and it is slower after (%.2f, was %.2f m/s)" % [kr.cross_speed(), sp0])
	check(kr._arm_back[ca] > Kraken.ARM_REGROW, "and the arm does not grow again on the way")
	Engine.time_scale = 6.0
	for i in 6000:
		await physics_frame
		if kr.phase == "light":
			break
	Engine.time_scale = 1.0
	check(kr.phase == "light" and kr.stage == 3 and stages == [1, 2, 3] and Geo.flat_dist(kr.global_position, Vector3(Kraken.LIGHT_AT.x, 0.0, Kraken.LIGHT_AT.y)) < 1.5, "stage 3: then it comes round to the east beach, for the lighthouse")
	# The view leans to have both of them in it: half the width of the picture is some 29 m.
	var view: Vector3 = CameraDirector.focus_for(Vector3.ZERO)
	check(view.x > 5.0 and absf(kr.global_position.x - view.x) < 13.0 and absf(view.x) < 13.0, "the view leans towards it, with the tower on one side and the kraken on the other (%.1f m)" % view.x)
	check(kr._arm_back[ca] <= Kraken.ARM_REGROW and kr._tips[0].light_probe_points().is_empty(), "the arm cut on the way grows back now; the lamp is for its eyes")
	await _wait(10)
	var eyes: Array = kr.eye_points()
	check(eyes.size() == 2, "its eyes are up")

	# The lamp in its eyes.
	var lamp: Lamp = main.lighthouse.lamp
	lamp._set_state(Lamp.State.BURNING)
	lamp.mode = Lamp.Mode.FOCUSED
	lamp._apply_mode()
	lamp.showcase = false
	var d: Vector3 = (eyes[0] + eyes[1]) * 0.5 - lamp.global_position
	var dep := rad_to_deg(atan2(lamp.global_position.y - (eyes[0] as Vector3).y, Vector2(d.x, d.z).length()))
	lamp.operator = null
	var hp0 := kr.hp
	for i in 240:
		lamp.yaw = atan2(-d.x, -d.z)
		lamp._pivot.rotation.y = lamp.yaw
		lamp._sweep(1.0 / 60.0)
		await physics_frame
		if kr.is_blind():
			break
	check(kr.is_blind(), "the focused beam held in its eyes blinds it (eyes %.0f degrees below the lamp, %.0f m off)" % [dep, Vector2(d.x, d.z).length()])
	var first_blind: float = kr.blind_length() / Kraken.BLIND_LEARN
	check(kr.blinds == 1 and absf(first_blind - Kraken.BLIND_TIME) < 0.01 and kr.blinded <= Kraken.BLIND_TIME, "the first blinding holds it %.1f s" % first_blind)
	kr.body.arm_slam(0, main.player.global_position)
	var struck0 := kr.hp
	kr.struck(-1, 100, "shot", Vector3.FORWARD, null, kr.global_position)
	check(struck0 - kr.hp == roundi(100 * Kraken.BLIND_MULT), "blind, a hit counts for more (%d)" % (struck0 - kr.hp))
	kr.blinded = 0.01
	await _wait(5)
	check(not kr.is_blind() and kr._rest > 0.0, "it gets its sight back, and keeps its head turned a while")
	struck0 = kr.hp
	kr.struck(-1, 100, "shot", Vector3.FORWARD, null, kr.global_position)
	check(struck0 - kr.hp == 100, "sighted, a hit is a hit")
	struck0 = kr.hp
	kr.struck(-1, 40, "bomb", Vector3.FORWARD, null, kr.global_position)
	kr.struck(-1, 40, "bomb", Vector3.FORWARD, null, kr.global_position)
	check(struck0 - kr.hp == 40, "one blast across its head counts once")
	struck0 = kr.hp
	var cut0: int = kr.arms_cut
	var sa := 2 if kr.body.arm_out(2) else 3
	kr.struck(sa, Kraken.ARM_HP, "hook", Vector3.FORWARD, null, kr.global_position)
	check(kr.arms_cut == cut0 + 1 and not kr.body.arm_out(sa) and struck0 - kr.hp == Kraken.SEVER_DAMAGE, "at the light, an arm cut back costs it")
	var up := 0
	for part in kr._head:
		if part.global_position.y > -10.0 and Arsenal._live(part):
			up += 1
	check(up == Kraken.HEAD_SPOTS, "the keepers' weapons can find its head (%d places)" % up)

	# A slam.
	var lh0: int = main.lighthouse.hp
	kr._on_slammed(1, main.lighthouse.global_position + Vector3(1.8, 0.0, 0.0))
	check(main.lighthouse.hp == lh0 - Kraken.SLAM_LIGHTHOUSE, "an arm down on the tower hurts it")

	# It learns: each blinding is shorter.
	var lens: Array = []
	for n in 6:
		kr._rest = 0.0
		kr._blind()
		lens.append(kr.blinded)
		kr.blinded = 0.01
		await _wait(2)
	var shorter := true
	for n in range(1, lens.size()):
		if lens[n] > lens[n - 1] + 0.001:
			shorter = false
	check(shorter and lens[1] < lens[0] and lens[lens.size() - 1] >= Kraken.BLIND_MIN, "each blinding is shorter than the last, never under %.1f s (%s)" % [Kraken.BLIND_MIN, ", ".join(lens.map(func(x): return "%.1f" % x))])

	# Between blindings it reaches up the tower and shakes the keeper out of the lamp room.
	kr._rest = 0.0
	var me: Player = main.player
	me.global_position = KeeperNav.door_point()
	await _wait(3)
	if not me.operating:
		me._toggle_operate()
	await _wait(5)
	# (In the thick of it every arm can be busy, or shy of the fire, for the moment; the
	# helpers may have hurt it enough to have it rear; and the lamp may be on its face, and
	# just about to blind it.)
	var idle := func() -> void:
		kr._dazzle = 0.0
		if kr.blinded > 0.0:
			kr._unblind()
			kr._rest = 0.0
		kr.hp = maxi(kr.hp, roundi(float(kr.max_hp) * 0.7))
		kr._all_rest()
		for i in 8:
			kr._arm_shy[i] = 0.0
	idle.call()
	kr._grip_t = Kraken.GRIP_EVERY
	await _wait(3)
	check(kr.gripping(), "sighted a while, it gets an arm up the tower (%s, stage %d, %d of %d, rearing %.1f, blinded %.1f)" % [kr.phase, kr.stage, kr.hp, kr.max_hp, kr._rear_left, kr.blinded])
	kr._blind()
	check(not kr.gripping(), "blinding it lets go of the tower")
	kr.blinded = 0.01
	await _wait(3)
	kr._rest = 0.0
	idle.call()
	kr._grip_t = Kraken.GRIP_EVERY
	await _wait(3)
	var lh1: int = main.lighthouse.hp
	var was_on: bool = me.operating
	kr._grip_left = 0.01
	await _wait(3)
	check(was_on and not me.operating and main.lighthouse.hp == lh1 - Kraken.GRIP_DAMAGE and not kr.gripping(), "left gripping, it shakes the tower: the lamp hurt, the keeper thrown out")

	# The last gasp: low, it rears up out of the sea.
	check(not kr.reared and not kr.is_rearing(), "not reared yet (%d%%)" % roundi(kr.health_ratio() * 100.0))
	kr.hp = roundi(float(kr.max_hp) * Kraken.REAR_AT) - 1
	await _wait(3)
	check(kr.reared and kr.is_rearing(), "at %d%% it rears up" % roundi(Kraken.REAR_AT * 100.0))
	await _wait(60)
	check(kr.body.is_reared(), "its whole body up out of the sea")
	struck0 = kr.hp
	kr.struck(-1, 100, "shot", Vector3.FORWARD, null, kr.global_position)
	check(struck0 - kr.hp == roundi(100 * Kraken.REAR_MULT), "reared, every hit counts for more (%d)" % (struck0 - kr.hp))
	var fa2 := kr._free_arm(main.player.global_position)
	kr.body.arm_slam(maxi(fa2, 0), main.player.global_position)
	check(not kr.body.arm_busy(maxi(fa2, 0)), "reared, it does not strike")
	kr.lit(Lamp.Mode.FOCUSED, 5.0)
	check(not kr.is_blind(), "nor can it be blinded up there")

	# Its death.
	root.get_node("Achievements").forget()
	kr._hurt(kr.hp)
	check(kr.phase == "dying", "its strength gone, it dies")
	var cine = _cine(main, kr, story, true)
	var beacon: Lamp = main.lighthouse.lamp
	var open := true
	var beam := [0, 0]
	var there := [0, 0]
	Engine.time_scale = 6.0
	for i in 200000:
		await process_frame
		if story.done or not is_instance_valid(cine):
			break
		open = open and _in_the_open(cine._cam)
		if beacon.is_lit() and cine._t > 1.0:
			beam[1] += 1
			# On its face, or on the water where it was.
			var fwd: Vector3 = -beacon._light.global_transform.basis.z
			var off := fwd.angle_to(kr.global_position - beacon.global_position)
			for e: Vector3 in kr.body.eye_points():
				off = minf(off, fwd.angle_to(e - beacon.global_position))
			beam[0] += 1 if off < deg_to_rad(10.0) else 0
		if kr.body.risen > 0.3:
			there[1] += 1
			there[0] += 1 if cine._cam.is_position_in_frustum(kr.global_position + Vector3(0.0, 0.5 + 2.0 * kr.body.risen, 0.0)) else 0
	check(open and there[1] > 0 and there[0] == there[1], "its end's in the picture all the way down (%d of %d frames), from out in the open" % there)
	check(beam[1] > 0 and beam[0] == beam[1], "with the light held on it (%d of %d)" % beam)
	for i in 4000:
		await physics_frame
		if story._cine != null:
			break
	check(beacon.is_lit(), "the lamp burns on after it into the morning")
	await _wait(12)
	for i in 2400:
		await physics_frame
		if float(main._sea_mat.get_shader_parameter("beast_white")) <= 0.0:
			break
	check(float(main._sea_mat.get_shader_parameter("beast_white")) <= 0.0, "the white water it left settles")
	for i in 2400:
		if story._cine_t > StoryRock.LAMP_OUT + 0.2:
			break
		await physics_frame
	check(not beacon.is_lit(), "and it's put out once the day has come")
	check(story._cine != null and story._cine.current and story._cine.is_in_group("hush") and _names_showing(main) == 0 and not main.hud.visible, "then the last look at the sky: no names, no cards, and achievements wait")
	Engine.time_scale = 1.0
	check(story.done and not run.active and _ended == "" and root.get_node("SaveSys").chapter_done(1), "the story is finished")
	check(main._lighting[0]["bg"] == StoryRock.CLEAR_DAY["bg"], "and the sky is clearing blue")
	var done = root.get_node("Achievements")
	check(done.has("KRAKEN") and done.has("ALL_HOME") == (run.villagers.size() == 7) and done.has("RAGING") == (run.difficulty >= 2), "the end is remembered, with who lived to see it (%d) and how angry the sea was" % run.villagers.size())
	story._end_t = 0.05
	await _wait(10)
	check(main.get_node_or_null("StoryEnd") != null, "the end card comes up")
	if prof != "":
		FileAccess.open("user://profile.json", FileAccess.WRITE).store_string(prof)
	print("ALL PASS" if fails == 0 else "FAILED: %d" % fails)
	quit(1 if fails > 0 else 0)
