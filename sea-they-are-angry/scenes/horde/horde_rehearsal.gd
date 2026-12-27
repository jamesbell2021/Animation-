class_name HordeRehearsal
## What may yet come in Hold the Town, for its rehearsal (Rehearsal): each thing that isn't
## in the town from the start, once. (What's there and hidden, the guns and the pooled
## effects and the harbour light, is drawn with everything else.)

static func acts(g: HordeGame, r: Rehearsal) -> Array[Callable]:
	var out: Array[Callable] = []
	var f: Fighter = g.seats[0]
	var at := f.global_position + Vector3(0.0, 0.0, 1.5)
	var near := func(k: int) -> Vector3: return at + Vector3(-4.0 + 1.3 * float(k % 7), 0.0, 0.6 * float(k / 7))
	# The creatures: every one of their bodies.
	for kind: String in Swarm.KINDS:
		for i in (Swarm.KINDS[kind]["models"] as Array).size():
			out.append(func() -> void: g.swarm.spawn(kind, near.call(g.swarm.mobs.size())))
	# The sea they come up out of, off the quay's wall and off the beach.
	var sea := Vector3(at.x, Terrain.SEA_LEVEL, HordeField.LIP.x + 1.25)
	out.append(func() -> void:
		FX.churn(r.stage, sea, 0.0, Vector2(3.0, HordeGame.WALL_BOIL), 1.0, true)
		FX.churn(r.stage, sea, 0.0, Vector2(Churn.LONG + 1.0, 2.2), 1.0))
	# What a fight throws about.
	out.append_array(r.effects(at, sea))
	out.append(func() -> void:
		g.fx.ring(at, 3.0, Color(1.0, 0.8, 0.5))
		g.fx.arc(f, 2.0, 60.0))
	# What's built, the shape of it before it's put down, and what's left of it after.
	for kind: String in HordeBuild.PIECES:
		out.append(func() -> void: r.put(g.build._model(kind, false), at))
	out.append(func() -> void:
		r.put(g.build.ghost("barricade", false), at)
		g.build.wreck.shell(at)
		g.build.wreck.boards(at, Vector3.RIGHT, 2))
	out.append(func() -> void:
		g.build.light_fire(at, 1.9, 1.0, 0)
		g.build._flicker(g.build.fires[-1], 0.6))
	# What's picked up, and what's thrown.
	out.append(func() -> void:
		for kind: String in HordeLoot.COLORS:
			g.loot.drop(kind, at, 1, "sten" if kind == "crate" else "")
		r.put(Held.tool("petrolbomb", 1.4), at))
	# Slime on the glass.
	var hud: Node = g.hordehud
	var shown: bool = hud.visible if hud != null else false
	if hud != null:
		out.append(func() -> void:
			hud.visible = true
			g.gore.on_lens(3, Color(0.4, 0.6, 0.2))
			hud._show_lens())
	# And the town itself, from the ground: over a keeper's shoulder, and out of their eyes;
	# with the keeper struck, and behind a wall.
	r.looks.append(func() -> void:
		for c in g.cam.cams:
			c.current = true
		_look(g, EyeView.THIRD)
		f._hurt_t = Fighter.HURT_SHOWS
		f._show_hurt())
	r.looks.append(func() -> void:
		f._hurt_t = 0.0
		f._show_hurt()
		Ghost.new(Color.WHITE, Ghost.FAST).wear(f.rig, true))
	r.looks.append(func() -> void:
		f._overlay()
		_look(g, EyeView.FIRST))
	r.after = func() -> void:
		f._hurt_t = 0.0
		f._show_hurt()
		f._overlay()
		_look(g, EyeView.OVER)
		_as_it_was(g)
		if hud != null:
			hud._show_lens()
			hud.visible = shown
	return out

static func _look(g: HordeGame, how: int) -> void:
	for v in g.cam.views:
		v.go(how, Vector3(0.0, 0.0, -1.0))
	# (All the way there at once.)
	g.cam._process(1.0)

static func _as_it_was(g: HordeGame) -> void:
	g.swarm.clear()
	g.swarm._limps = 0
	g.build.clear()
	g.loot.clear()
	g.fx._process(10.0)
	g.gore._process(10.0)
	g.gore.clear()
	for i in g.seats.size():
		g.cam.snap_to(i, g.seats[i].global_position)
		g.cam._glance_t[i] = 0.0
		g.cam.views[i]._dist = 1.0
	g.cam._process(0.0)
