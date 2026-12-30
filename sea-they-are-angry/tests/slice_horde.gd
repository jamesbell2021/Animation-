extends SceneTree
## Hold the Town (the fast game, scenes/horde): the scene loads on Kirkhaven; the flow
## field leads from the quay to a keeper and to the kirk door; a wave comes up over the
## front; the revolver kills what it's aimed at and a bullet stops at a wall; the
## boathook's sweep throws a crowd back; a roll passes through a blow; the dead leave
## sea-glass that levels the crew; a barricade costs scrap, turns the field aside, and
## the horde tears it down; a petrol drum takes a crowd with it; the kirk doors giving,
## or every keeper down, ends it.
##   godot --headless --path . --script res://tests/slice_horde.gd

var fails := 0
var _aim := Vector3(1.0, 0.0, 0.0)
## Keys pressed for one frame.
var _press := []

# The controls while the test runs: aim where the test says, touch nothing else (so the
# mouse, wherever it is, doesn't).
func _pilot(_g: Node, f: Node) -> Dictionary:
	var c: Dictionary = load("res://scenes/horde/horde_input.gd").blank()
	c["aim"] = _aim
	c["point"] = f.global_position + _aim * 6.0
	for k: String in _press:
		c[k] = true
	_press.clear()
	return c

func check(c: bool, w: String) -> void:
	print(("PASS  " if c else "FAIL  ") + w)
	if not c:
		fails += 1

func _init() -> void:
	_go.call_deferred()

func _wait(frames: int) -> void:
	for i in frames:
		await physics_frame

func _until(cond: Callable, frames: int) -> bool:
	for i in frames:
		if cond.call():
			return true
		await physics_frame
	return cond.call()

# The arrows at the screen's edge: no words over other words, nor over the building line.
func _edge_marks(g: Node, f: Node) -> void:
	var hud = g.hordehud
	var font: Font = load("res://scenes/util/fonts.gd").logbook()
	if font == null:
		font = ThemeDB.fallback_font
	var k: Vector3 = f.global_position
	var sea: Color = hud.FROTH
	var one: Array = hud.lay_marks(0, [[k + Vector3(-34.0, 0.0, 3.0), sea, "The sea boils"], [k + Vector3(-34.0, 0.0, 3.6), sea, "The sea boils"]], font)
	check(one.size() == 1, "two boils side by side: one arrow (%d)" % one.size())
	var worst := 0
	var low := 0.0
	var foot := 0.0
	for build: bool in [false, true]:
		f.building = build
		for turn in 24:
			var way := Vector3(sin(TAU * turn / 24.0), 0.0, cos(TAU * turn / 24.0)) * 36.0
			var side := Vector3(way.z, 0.0, -way.x).normalized()
			var marks: Array = []
			for n in 4:
				marks.append([k + way + side * (float(n) * 2.2 - 3.3), sea if n % 2 == 0 else hud.RED, "The sea boils" if n % 2 == 0 else ["Nan Buchan", "Tam Geddes"][n / 2]])
			var laid: Array = hud.lay_marks(0, marks, font)
			for i in laid.size():
				for j in i:
					if laid[i]["text"] != "" and laid[j]["text"] != "" and laid[i]["box"].intersects(laid[j]["box"]):
						worst += 1
				if build and laid[i]["text"] != "":
					low = maxf(low, laid[i]["box"].end.y)
	f.building = false
	foot = g.cam.rect(0).end.y - 150.0
	check(worst == 0, "and wherever they are, no words lie over others (%d do)" % worst)
	check(low <= foot, "nor on the line that says what can be built (%.0f, and it starts at %.0f)" % [low, foot])

func _go() -> void:
	var splash := root.get_node_or_null("StudioSplash")
	if splash != null:
		splash.queue_free()
	var game_script = load("res://scenes/horde/horde.gd")
	game_script.local_players = 1
	game_script.quick = false
	change_scene_to_file("res://scenes/horde/horde.tscn")
	var g: Node = null
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.get("swarm") != null and current_scene.swarm != null:
			g = current_scene
			break
	check(g != null, "the scene loads")
	if g == null:
		quit(1)
		return
	g.pilot = _pilot
	await _wait(6)
	var field = g.field
	var f = g.fighters[0]
	check(g.fighters.size() == 1 and g.seats.size() == 1, "one keeper, one seat")
	check(field.edges.size() > 40, "the sea front has places to come up (%d)" % field.edges.size())
	check(field.is_open(f.global_position.x, f.global_position.z), "the keeper stands on open ground")
	_edge_marks(g, f)
	# The flow field.
	for i in 3:
		g.swarm._refresh_fields(1.0)
		field.finish()
	var far := Vector3(-24.0, 0.0, 3.0)
	var here = field.cell_of(far.x, far.z)
	var cost: int = field.to_keepers[here.y * 80 + here.x]
	check(cost > 150 and cost < 800, "the field knows the way from the west quay to the keeper (cost %d)" % cost)
	var d: Vector3 = field.downhill(field.to_keepers, far.x, far.z)
	check(d.x > 0.3, "and it leads east along the quay (%.2f, %.2f)" % [d.x, d.z])
	var kc: int = field.to_kirk[here.y * 80 + here.x]
	check(kc > 200 and kc < 1500, "and the way up the wynds to the kirk door (cost %d)" % kc)
	# A creature comes for the keeper.
	g.phase_t = 999.0
	var m = g.swarm.spawn("drowned", Vector3(-10.0, 0.0, 3.0))
	var start_d: float = m.pos.distance_to(f.global_position)
	await _wait(150)
	var nearer: float = start_d - m.pos.distance_to(f.global_position)
	check(nearer > 2.4 and nearer < 4.6, "a drowned man comes on at a walk (%.1f m nearer)" % nearer)
	# Its shadow's thrown by a few hundred triangles on the same bones, and goes as it does.
	var tris: int = m.shade.mesh.surface_get_array_index_len(0) / 3
	check(tris > 200 and tris < 1000 and m.shade.get_node(m.shade.skeleton) == m.skel and m.shade.is_visible_in_tree()
		and m.mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "a light body throws its shadow (%d triangles)" % tris)
	m.fade = 0.6
	await _wait(3)
	check(not m.shade.visible, "and as it goes, so does its shadow")
	# And in the frenzy, as fast as it can.
	g.swarm.clear()
	g.swarm.frenzy = true
	m = g.swarm.spawn("drowned", Vector3(-14.0, 0.0, 3.0))
	start_d = m.pos.distance_to(f.global_position)
	await _wait(150)
	nearer = start_d - m.pos.distance_to(f.global_position)
	check(nearer > 7.0, "in the frenzy he runs (%.1f m)" % nearer)
	g.swarm.frenzy = false
	# The revolver.
	g.swarm.clear()
	m = g.swarm.spawn("drowned", f.global_position + Vector3(6.0, 0.0, 0.0))
	m.state = 1
	m.speed = 0.0
	f.aim = Vector3(1.0, 0.0, 0.0)
	f.ctl["aim"] = f.aim
	await _wait(3)
	var arms = load("res://scenes/horde/horde_arms.gd")
	var hp0: int = m.hp
	arms.fire(f, g, true)
	check(m.hp < hp0, "a revolver shot hits what it's aimed at (%d -> %d)" % [hp0, m.hp])
	arms.fire(f, g, true)
	arms.fire(f, g, true)
	check(m.state >= 8, "three kill a drowned man")
	check(g.swarm.kills == 1 and g.loot.items.size() >= 1, "and he leaves sea-glass")
	# A wall stops a bullet: the pub stands north of the start.
	var reach: float = g.swarm.shot_reach(f.global_position + Vector3(0.0, 1.0, 0.0), Vector3(0.0, 0.0, -1.0), 22.0)
	check(reach < 8.0, "a wall stops a shot (%.1f m)" % reach)
	# The sweep.
	g.swarm.clear()
	var crowd: Array = []
	for i in 5:
		var c = g.swarm.spawn("drowned", f.global_position + Vector3(1.6, 0.0, -0.8 + 0.4 * float(i)))
		c.state = 1
		c.speed = 0.0
		crowd.append(c)
	var x0: float = crowd[2].pos.x
	arms.sweep(f, g, true)
	await _wait(20)
	var thrown := 0
	for c in crowd:
		if c.state >= 8 or c.pos.x > x0 + 0.8:
			thrown += 1
	check(thrown >= 4, "the boathook's sweep throws a crowd back (%d of 5)" % thrown)
	# Its three blows: one after another, each when the hook gets there.
	g.swarm.clear()
	var post = g.swarm.spawn("drowned", f.global_position + Vector3(1.6, 0.0, 0.0))
	var stand := func() -> void:
		post.state = 1
		post.speed = 0.0
		post.hp = 5000
		post.knock = Vector3.ZERO
		post.pos = f.global_position + _aim * 1.6
	await _wait(60)
	var struck := []
	var blows := []
	var late := []
	for i in 4:
		stand.call()
		_press = ["sweep"]
		await _wait(2)
		var n := 1
		var early: bool = post.hp < 5000
		while post.hp == 5000 and n < 30:
			await physics_frame
			n += 1
		struck.append(5000 - post.hp)
		blows.append(f.rig.last_shot)
		late.append(n)
		check(not early and f._hook.visible and not f._guns["revolver"].visible, "blow %d: not as the key goes down; the boathook's out" % (i + 1))
		while f._sweep_cd > 0.0:
			await physics_frame
	check(blows == ["swing", "swing2", "swing3", "swing"] and late.all(func(n: int) -> bool: return n >= 6 and n <= 16), "one way, back, and down, and round again (%s, in %s frames)" % [str(blows), str(late)])
	check(struck[0] == arms.SWEEP_DMG and struck[1] == struck[0] and struck[2] > struck[0], "and the one brought down hurts more (%s)" % str(struck))
	await _wait(50)
	check(f._guns["revolver"].visible and not f._hook.visible, "then it's the revolver again")
	_press = ["sweep"]
	await _wait(3)
	check(f.rig.last_shot == "swing" and f._sweep_seq == 7, "and after a while it's the first of them again")
	await _wait(50)
	# (Whoever's looking on from another machine goes by the count.)
	f._sweep_seq = 9
	await _wait(3)
	check(f.rig.last_shot == "swing3", "the same blow on every machine")
	await _wait(60)
	# The chest kick.
	g.swarm.clear()
	var kicked = g.swarm.spawn("drowned", f.global_position + Vector3(1.4, 0.0, 0.0))
	kicked.state = 1
	kicked.speed = 0.0
	kicked.hp = 500
	var kx: float = kicked.pos.x
	arms.kick(f, g, true)
	check(kicked.state == 6, "a kick lifts a drowned man off his feet")
	await _until(func() -> bool: return kicked.state != 6, 400)
	check(kicked.state == 7 and kicked.pos.x > kx + 5.0 and kicked.pos.x < kx + 14.0, "he lands well away, and lies there (%.1f m)" % (kicked.pos.x - kx))
	check(kicked.hp < 500, "the worse for it (%d)" % kicked.hp)
	await _until(func() -> bool: return kicked.state == 1, 300)
	check(kicked.state == 1, "then gets up")
	# Over the quay's edge is the sea.
	g.swarm.clear()
	var edge := Vector3(-8.0, 0.0, 5.0)
	f.global_position = Vector3(edge.x, field.height(edge.x, edge.z), edge.z - 1.4)
	_aim = Vector3(0.0, 0.0, 1.0)
	await _wait(4)
	var swimmer = g.swarm.spawn("drowned", edge)
	swimmer.state = 1
	swimmer.speed = 0.0
	swimmer.hp = 500
	var kills0: int = g.swarm.kills
	arms.kick(f, g, true)
	await _until(func() -> bool: return swimmer.sunk or swimmer.state == 7, 500)
	check(swimmer.sunk and g.swarm.kills == kills0 + 1, "kicked off the quay, it's gone into the sea")
	_aim = Vector3(1.0, 0.0, 0.0)
	f.global_position = Vector3(-1.5, field.height(-1.5, 2.2), 2.2)
	await _wait(4)
	# The roll.
	g.swarm.clear()
	f.hp = f.max_hp
	f._mercy = 0.0
	f._start_roll(Vector3(1.0, 0.0, 0.0))
	f.take_hit(30, f.global_position + Vector3(1.0, 0.0, 0.0))
	check(f.hp == f.max_hp, "a roll passes through a blow")
	await _wait(40)
	f.take_hit(30, f.global_position + Vector3(1.0, 0.0, 0.0))
	check(f.hp == f.max_hp - 30, "standing takes it (%d)" % f.hp)
	# Levels.
	var lvl: int = g.level
	g.quick = true
	g.add_xp(g.xp_needed())
	await _wait(5)
	check(g.level == lvl + 1 and f.perks.size() == 1, "sea-glass levels the crew and the keeper takes a knack (%s)" % str(f.perks.keys()))
	g.quick = false
	# Building.
	var build = g.build
	var at: Vector3 = Vector3(-10.0, 0.0, 2.0)
	var cells: Array = build.cells_for("barricade", at, true)
	f.perks = {}
	g.loot.clear()
	var scrap0: int = g.scrap
	check(g.place(f, "barricade", cells, true), "a barricade is built")
	check(g.scrap == scrap0 - 3, "for three scrap (%d -> %d)" % [scrap0, g.scrap])
	check(field.built_at(at.x, at.z) != null, "and stands on the grid")
	check(not g.place(f, "barricade", cells, true), "nothing can be built on top of it")
	var wall = build.built[0]
	var raider = g.swarm.spawn("crab", Vector3(at.x - 1.6, 0.0, at.z))
	raider.state = 1
	g.swarm._begin_blow(raider, g.swarm.KINDS["crab"], at, wall)
	await _wait(40)
	check(wall.hp < wall.max_hp, "a crab's claw breaks it down (%d of %d)" % [int(wall.hp), int(wall.max_hp)])
	build.damage(wall, wall.hp - wall.max_hp * 0.5)
	check(wall.courses.size() == 3 and wall.courses[1].visible and not wall.courses[2].visible, "half broken, it has lost its top course")
	var gone_back := 0
	for board: Array in build.wreck._flying:
		gone_back += int(board[3].x < 0.0)
	check(not build.wreck._flying.is_empty() and gone_back == 0, "and the boards of it fly, the way the claw went (%d, none of them back at it)" % build.wreck._flying.size())
	build.mend(wall)
	build.mend(wall)
	check(wall.courses[2].visible, "mended, it has it back")
	build.damage(wall, 9999.0)
	check(build.built.is_empty() and field.built_at(at.x, at.z) == null, "and when it's gone the way is open")
	# Building, the key that swaps guns turns the piece instead.
	g.swarm.clear()
	f.give_gun("shotgun")
	_press = ["build"]
	await _wait(4)
	var way: bool = bool(g._build_turn[0])
	_press = ["swap"]
	await _wait(4)
	check(f.building and bool(g._build_turn[0]) != way and f.gun == "shotgun", "building, Tab turns the piece and the gun in hand stays (%s)" % f.gun)
	_press = ["build"]
	await _wait(4)
	_press = ["swap"]
	await _wait(4)
	check(not f.building and f.gun == "revolver", "done building, it's the guns again (%s)" % f.gun)
	f.found = ""
	# A petrol drum.
	g.swarm.clear()
	g.scrap = 20
	var dcells: Array = build.cells_for("barrel", Vector3(-9.5, 0.0, 1.5), false)
	g.place(f, "barrel", dcells, false)
	var near: Array = []
	for i in 6:
		var c = g.swarm.spawn("drowned", Vector3(-9.5 + cos(float(i)) * 1.8, 0.0, 1.5 + sin(float(i)) * 1.8))
		c.state = 1
		c.speed = 0.0
		near.append(c)
	build.damage(build.built[0], 999.0)
	await _wait(10)
	var dead := 0
	for c in near:
		if c.state >= 8:
			dead += 1
	check(dead >= 5, "a petrol drum takes a crowd with it (%d of 6)" % dead)
	check(build.wreck._shells.size() == 1, "its shell goes up")
	var lain := await _until(func() -> bool:
		return build.wreck._shells.size() == 1 and build.wreck._shells[0][4] >= 0.0 and build.wreck._flying.is_empty(), 500)
	check(lain, "and comes down, and the boards lie")
	check(not build.fires.is_empty(), "and leaves the ground burning")
	# The harbour light.
	g.swarm.clear()
	build.clear()
	var light = g.light
	light.charge = 0.0
	check(not light.take(f), "the light can't be taken before it's charged")
	for i in 60:
		light.on_kill(1)
	check(light.ready_to_take(), "kills charge it")
	var lit: Array = []
	for i in 6:
		var c = g.swarm.spawn("drowned", f.global_position + Vector3(6.0 + cos(float(i)) * 1.5, 0.0, sin(float(i)) * 1.5))
		c.state = 1
		c.speed = 0.0
		lit.append(c)
	f.point = f.global_position + Vector3(6.0, 0.0, 0.0)
	f.ctl["point"] = f.point
	check(light.take(f) and light.active(), "a keeper takes it")
	await _wait(90)
	var popped := 0
	for c in lit:
		if c.state >= 8:
			popped += 1
	check(popped == 6 and light.pops >= 4, "what it falls on burns and bursts (%d of 6, %d burst)" % [popped, light.pops])
	await _wait(400)
	check(not light.active() and light.charge < 0.5, "and it goes out, to be charged again")
	# A crowd packed close, half in the light and half beside it: they go off one after
	# another, out through the ones that aren't in it.
	g.swarm.clear()
	light.charge = 1.0
	for i in 24:
		var c = g.swarm.spawn("drowned", f.global_position + Vector3(6.0 + 0.55 * float(i % 12), 0.0, 1.2 * float(i / 12)))
		c.state = 1
		c.speed = 0.0
	var before: int = g.swarm.kills
	check(light.take(f), "it's taken again")
	var most := 0
	var last := before
	var took := 0
	while took < 300 and g.swarm.kills < before + 24:
		await physics_frame
		took += 1
		most = maxi(most, g.swarm.kills - last)
		last = g.swarm.kills
	check(g.swarm.kills >= before + 24, "a crowd half in the light all go (%d of 24, %.1f s)" % [g.swarm.kills - before, float(took) / 60.0])
	check(most <= 3 and took > 60, "one after another, not all at once (at most %d in a frame)" % most)
	light.left = 0.0
	await _wait(4)
	# A wave.
	g.swarm.clear()
	build.clear()
	g.loot.clear()
	var plan: Array = g.wave_plan(1)
	var n1 := 0
	for row in plan:
		n1 += int(row[1])
	var n8 := 0
	for row in g.wave_plan(8):
		n8 += int(row[1])
	check(n1 >= 15 and n8 > n1 * 3, "the waves grow (%d in the first, %d in the eighth)" % [n1, n8])
	g.phase = "breath"
	g.phase_t = 0.01
	var ok := await _until(func() -> bool: return g.swarm.alive >= 8, 600)
	check(ok and g.wave == 1 and g.phase == "wave", "the first wave comes up over the front (%d ashore)" % g.swarm.alive)
	# The seven.
	var folk = g.folk
	if f.down:
		f.get_up(1.0)
	f.hp = f.max_hp
	# (One may have been snatched already, if the wave was a while coming up.)
	for v in folk.all:
		if v.state > 2:
			v.state = 1
			v.pos = v.spot
	check(folk.living() == 7 and folk.count(0) == 0, "at the horn the seven run for the kirk")
	g.phase = "breath"
	g.phase_t = 9999.0
	g.swarm.clear()
	ok = await _until(func() -> bool: return folk.count(2) == 7, 2600)
	check(ok, "and get there, with nothing in the way (%d in)" % folk.count(2))
	var scrap_was: int = g.scrap
	folk.let_out()
	ok = await _until(func() -> bool: return folk.all.all(func(v) -> bool: return v.did), 1200)
	check(ok and g.scrap >= scrap_was + 4, "in the slack water they come out and lend a hand")
	f.global_position = Vector3(-20.0, field.height(-20.0, 2.0), 2.0)
	var v0 = folk.all[3]
	# (Nearer to them than to anyone else.)
	var thief = g.swarm.spawn("drowned", v0.pos + Vector3(1.7, 0.0, 0.5), true)
	thief.state = 1
	ok = await _until(func() -> bool: return v0.state == 3, 400)
	check(ok and thief.carry == 3, "a Drowned seizes one of them")
	g.swarm.kick(thief, Vector3(-1.0, 0.0, 0.0), 0)
	check(v0.state == 1 and thief.carry == -1, "kicked, it lets go, and they run for it")
	g.swarm.clear()
	v0.grace = 0.0
	thief = g.swarm.spawn("drowned", v0.pos + Vector3(0.4, 0.0, 0.0), true)
	thief.state = 1
	await _until(func() -> bool: return v0.state == 3, 400)
	g.swarm.hurt(thief, 999, Vector3(1.0, 0.0, 0.0), 0)
	check(v0.state == 1, "killed, the same")
	g.swarm.clear()
	v0.grace = 0.0
	thief = g.swarm.spawn("drowned", v0.pos + Vector3(0.4, 0.0, 0.0), true)
	thief.state = 1
	ok = await _until(func() -> bool: return v0.state == 4, 2600)
	check(ok and folk.living() == 6 and g.phase != "lost", "left alone, it takes them into the sea (%d left)" % folk.living())
	g.phase = "wave"
	# (With the rest of that wave held back: now and then it killed the keeper before the six
	# were in, and then it was over.)
	var surge: int = g._surge
	g._surge = 0
	g._spawn_t = 999.0
	folk.call_in()
	await _until(func() -> bool: return folk.count(2) == 6, 2600)
	g.take_hit(99999.0)
	check(g.phase == "wave", "the kirk doors going isn't the end of it")
	g._plan = ["drowned"]
	g._spawn_t = 999.0
	var kp: Vector3 = g.swarm.kirk_point
	thief = g.swarm.spawn("drowned", kp + Vector3(0.0, 0.0, 1.5), true)
	thief.state = 1
	ok = await _until(func() -> bool: return folk.count(3) == 1, 900)
	check(ok, "but with them down the seven are dragged out")
	g._surge = surge
	g.swarm.clear()
	for i in 7:
		folk.drown(i)
	check(g.phase == "lost" and g.lost_to == "folk", "all of them gone before the last night ends it")
	# The last night: the town falls, and that's not the end.
	g.phase = "wave"
	g.wave = g.WAVES
	g.lost_to = ""
	g.hordehud._end = null
	folk.all[0].state = 2
	folk.drown(0)
	check(g.phase == "flee" and g.boat.waiting, "on the last night it doesn't: the Mary Ann sounds her horn")
	g.phase_t = 9999.0
	g._spawn_t = 999.0
	await _wait(5)
	check(g.phase == "flee", "she waits for the keepers")
	var bp: Vector3 = g.board_point()
	check(field.is_open(bp.x, bp.z), "the plank can be walked to")
	if f.down:
		f.get_up(1.0)
	f.hp = f.max_hp
	f.global_position = bp
	await _wait(5)
	check(g.phase == "won", "and once they're aboard they're away")
	var dn = load("res://scenes/horde/horde.gd")
	check(dn != null and g.has_method("to_crossing"), "with the crossing to follow")
	var ground = load("res://scenes/util/terrain.gd")
	# Down, the gun's out of their hands and on the stones beside them (it was simply gone);
	# got up again, they have it.
	f.gun = "shotgun"
	f.global_position = Vector3(2.0, ground.height_at(2.0, 1.0), 1.0)
	await _wait(5)
	f.go_down()
	await _wait(110)
	var shot: Node3D = f._guns["shotgun"]
	var lies: float = shot.global_position.y - f.global_position.y
	check(f._fallen != null and shot.is_visible_in_tree() and absf(lies) < 0.25 and Vector2(shot.global_position.x - f.global_position.x, shot.global_position.z - f.global_position.z).length() < 3.5,
		"a keeper who goes down drops their gun by them (%.0f cm up)" % (lies * 100.0))
	f.get_up(1.0)
	await _wait(70)
	check(f._fallen == null and shot.is_visible_in_tree() and shot.global_position.y - f.global_position.y > 0.7, "and has it again when they're got up")
	# From overhead you can see a keeper in the street behind the front row too, over its
	# roofs, with their lantern turned up for the dark there.
	for spot: Vector3 in [Vector3(3.6, 0.0, -9.6), Vector3(-9.0, 0.0, -10.5)]:
		spot.y = ground.height_at(spot.x, spot.z) + 0.1
		f.global_position = spot
		g.cam.snap_to(0, spot)
		await _wait(6)
		var eye: Camera3D = g.cam.cams[0]
		var look := PhysicsRayQueryParameters3D.create(eye.global_position, f.global_position + Vector3(0.0, 1.4, 0.0), 4)
		var hit: Dictionary = eye.get_world_3d().direct_space_state.intersect_ray(look)
		check(hit.is_empty(), "seen from overhead behind the front row, at %.0f, %.0f%s" % [spot.x, spot.z, "" if hit.is_empty() else ": %s's in the way" % hit.collider.name])
	# (The lantern at the belt, and a little all round them.)
	var glow: float = f._lantern.light_energy + f._lamp.light_energy
	check(glow > 4.5, "and lit by their own lantern (%.1f)" % glow)
	# The views: overhead, third person, first person, and round.
	var lamps := get_nodes_in_group("street_lamps").filter(func(l: Node3D) -> bool: return l.global_position.z > -2.0)
	var steel: MeshInstance3D = lamps[0]._post.find_children("*", "MeshInstance3D", true, false)[0]
	f.global_position = lamps[0].global_position + Vector3(2.2, 0.1, -0.5)
	f.aim = Vector3(1.0, 0.0, 0.0)
	f.ctl["aim"] = f.aim
	await _wait(10)
	var said: Array = []
	for i in 3:
		said.append(g.cam.toggle(0))
		await _wait(60)
		if i == 0:
			var through: float = steel.transparency
			g.cam.views[0].yaw += PI
			await _wait(50)
			check(through > 0.6 and steel.transparency == 0.0, "a lamp post between them and the view is seen through, and is itself again when it isn't (%.1f, %.1f)" % [through, steel.transparency])
		if i == 1:
			check(g.cam.views[0].inside() and f.eyes != null, "first person: looking out of their own eyes")
			check(f._ring.layers & g.cam.cams[0].cull_mask == 0, "with no ring round their feet in it")
	check(said == ["Third person", "First person", "Overhead"] and f.eyes == null, "V goes round the three views: %s" % ", ".join(said))
	print("ALL PASS" if fails == 0 else "FAILED %d" % fails)
	quit(1 if fails > 0 else 0)
