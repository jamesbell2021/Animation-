extends "res://tools/trailer/trailer_director.gd"
## Records the game being played: the gameplay video, the itch page's pictures and GIFs,
## and the tall promo for phones (README.md here). It is trailer_director.gd with more
## shots: Hold the Town and the fishing evening as well as the story. Those marked "play"
## in the table go through the game's own cameras with its HUD showing, as a player sees
## it; the rest have a camera of their own and nothing over the picture. The arguments
## are the same. Shots called t_... are for a tall picture: record them at 720x1280.

const MORE_SCENES := {"hold": "res://scenes/horde/horde.tscn", "fishing": "res://scenes/fishing/fishing.tscn"}
## As SHOTS, and: "play" (above); "draw", how many of the settling frames are drawn; for
## Hold the Town "wave" (0: none comes, the shot sets out its own creatures), "gun", and
## "people" on this machine.
const MORE := {
	# ---- Hold the Town, played ----
	"over": {"scene": "hold", "len": 9.0, "warm": 660, "draw": 16, "play": true, "wave": 7, "gun": "shotgun"},
	"third": {"scene": "hold", "len": 8.0, "warm": 480, "draw": 16, "play": true, "wave": 6, "gun": "sten"},
	"first": {"scene": "hold", "len": 8.0, "warm": 480, "draw": 16, "play": true, "wave": 5, "gun": "shotgun"},
	"build": {"scene": "hold", "len": 11.0, "warm": 90, "draw": 16, "play": true, "wave": 0},
	"light": {"scene": "hold", "len": 8.0, "warm": 150, "draw": 16, "play": true, "wave": 0, "gun": "sten"},
	"crab": {"scene": "hold", "len": 6.0, "warm": 90, "draw": 16, "play": true, "wave": 0, "gun": "flamer"},
	"rescue": {"scene": "hold", "len": 6.0, "warm": 90, "draw": 16, "play": true, "wave": 0, "gun": "shotgun"},
	"split": {"scene": "hold", "len": 6.0, "warm": 600, "draw": 16, "play": true, "wave": 6, "people": 2, "gun": "shotgun"},
	"knack": {"scene": "hold", "len": 3.6, "warm": 480, "draw": 16, "play": true, "wave": 5, "gun": "sten"},
	# ---- the tall ones ----
	"t_climb": {"scene": "hold", "len": 3.4, "warm": 75, "draw": 24, "wave": 0},
	"t_gun": {"scene": "hold", "len": 3.4, "warm": 75, "draw": 20, "wave": 0, "gun": "shotgun"},
	"t_kick": {"scene": "hold", "len": 3.2, "warm": 75, "draw": 20, "wave": 0},
	"t_drum": {"scene": "hold", "len": 3.2, "warm": 75, "draw": 20, "wave": 0},
	"t_light": {"scene": "hold", "len": 4.4, "warm": 75, "draw": 20, "wave": 0},
	"t_crab": {"scene": "hold", "len": 3.4, "warm": 75, "draw": 20, "wave": 0, "gun": "flamer"},
	"t_taken": {"scene": "hold", "len": 3.4, "warm": 75, "draw": 20, "wave": 0},
}

## The fast game, when that's the scene.
var g = null
var _all := {}
var _bot = null
var _aims := {}
var _still := []
var _look := {}
## For the staged shots: what the keepers' hands do next ({} is nothing).
var hands := [{}, {}]

func shots() -> Dictionary:
	if _all.is_empty():
		_all = SHOTS.duplicate()
		_all.merge(MORE)
	return _all

func scenes() -> Dictionary:
	var d := SCENES.duplicate()
	d.merge(MORE_SCENES)
	return d

func holding() -> bool:
	return String(take()["scene"]) == "hold"

func playing() -> bool:
	return bool(take().get("play", false))

func tall() -> bool:
	var s := root.get_visible_rect().size
	return s.y > s.x

func _open() -> void:
	seed(hash(shot))
	root.get_node("Settings").achievement_notes = false
	if holding():
		var game = load("res://scenes/horde/horde.gd")
		game.local_players = int(take().get("people", 1))
		load("res://scenes/ui/horde_intro.gd").seen = true
	super._open()

func _up(cs: Node) -> bool:
	if not holding():
		return super._up(cs)
	if cs == null or cs.get("hordehud") == null or cs.fighters.is_empty():
		return false
	g = cs
	main = cs
	return true

func _common() -> void:
	if not holding():
		super._common()
		return
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Music"), true)
	root.get_node("Settings").damage_numbers = false
	g._rng.seed = hash(shot)
	_bot = load("res://tools/horde_bot.gd")
	for f in g.fighters:
		if take().has("gun"):
			f.give_gun(String(take()["gun"]))
		f.bombs = 2
	g.scrap = 26
	var n := int(take().get("wave", 0))
	if n > 0:
		g.wave = n - 1
		g.phase_t = 0.0
		g.level = n + 1
		g.pilot = _play
	else:
		# No wave of its own: the night's on, and what comes is what the shot brings.
		g.wave = 6
		g.level = 7
		g.phase_t = 1.0e6 if not playing() else 46.0 + float(take()["warm"]) / 60.0
		g._fog_to(1.0, 0.2)
		g.wildlife.hold = 0
		g.pilot = _by_hand
	if not playing():
		g.hordehud.visible = false
		g.cam.views[0].go(1, Vector3(0.0, 0.0, 1.0))
		cam = Camera3D.new()
		cam.name = "TrailerCamera"
		cam.far = 600.0
		g.add_child(cam)
		cam.current = true

func _quiet() -> void:
	if not holding():
		super._quiet()
		return
	# Somebody at the controls who knows what they're about: never quite out of anything.
	for f in g.fighters:
		f.hp = maxi(f.hp, int(f.max_hp * 0.6))
		if f.gun != "revolver" and f.ammo < 9:
			f.ammo += 6
		if not playing():
			f._ring.visible = false
			f._tag.visible = false
	if not playing():
		# No names over anyone, and nothing left lying right in front of the lens.
		if frame % 10 == 0 or frame - _ready_at < 3:
			for l in g.find_children("*", "Label3D", true, false):
				l.layers = 0
		for it in g.loot.items:
			var n = it.get("node")
			if n is Node3D:
				n.visible = n.global_position.distance_to(cam.global_position) > 4.5
	if shot != "knack" and g.picking():
		for i in g.seats.size():
			g.choose(i, 1)

# ---- somebody playing Hold the Town ----

func _play(game, f) -> Dictionary:
	if shot == "first" or shot == "third":
		return _along(game, f)
	var c: Dictionary = _bot.ctl(game, f)
	# A hand on a mouse swings from one to the next, it doesn't jump.
	var a: Vector3 = c["aim"]
	var was: Vector3 = _aims.get(f.slot, a)
	if a.length() > 0.1:
		var yaw := lerp_angle(atan2(-was.x, -was.z), atan2(-a.x, -a.z), 0.22)
		var now := Vector3(-sin(yaw), 0.0, -cos(yaw))
		_aims[f.slot] = now
		c["aim"] = now
		if c["point"] != Vector3.INF:
			c["point"] = f.global_position + now * ((c["point"] as Vector3) - f.global_position).length()
	return c

## Third and first person: the view's the aim, turned as a mouse would turn it.
func _along(game, f) -> Dictionary:
	var c: Dictionary = _bot.ctl(game, f)
	var v = game.cam.views[f.seat]
	if not v.looking():
		v.go(2 if shot == "first" else 1, f.aim)
	# Whoever's nearest, but sooner one that's nearly in front than one behind.
	var here: Vector3 = f.global_position
	var best = null
	var least := INF
	for m in game.swarm.in_radius(here, 20.0):
		if m.state >= 6 or m.state == 0:
			continue
		var d: Vector3 = m.pos - here
		var off := absf(angle_difference(v.yaw, atan2(-d.x, -d.z)))
		var s := Vector2(d.x, d.z).length() * (1.0 + 1.1 * off)
		if s < least:
			least = s
			best = m
	c["fire"] = false
	if best != null:
		var d: Vector3 = best.pos - here
		var far := Vector2(d.x, d.z).length()
		var want := atan2(-d.x, -d.z)
		v.yaw = lerp_angle(v.yaw, want, 0.13)
		v.pitch = lerpf(v.pitch, clampf(0.32 / maxf(far, 1.0), 0.02, 0.24), 0.1)
		c["fire"] = absf(angle_difference(v.yaw, want)) < 0.16 and far < 17.0
		c["kick"] = far < 1.9 and absf(angle_difference(v.yaw, want)) < 0.6
		c["sweep"] = game.swarm.in_radius(here, 2.4).size() >= 3
	c["roll"] = false
	c["aim"] = v.forward()
	c["point"] = here + v.forward() * game.cam.reach(f.seat)
	return c

# ---- the staged shots of Hold the Town ----

func _by_hand(_game, f) -> Dictionary:
	var c: Dictionary = load("res://scenes/horde/horde_input.gd").blank()
	c["aim"] = f.aim
	var h: Dictionary = hands[f.slot] if f.slot < hands.size() else {}
	for k in h:
		if c.has(k):
			c[k] = h[k]
	# Over the shoulder or from their eyes, the view turns to what they look at.
	var v = g.cam.views[f.seat]
	if h.has("look") and v.looking():
		var d: Vector3 = (h["look"] as Vector3) - f.global_position
		var far := Vector2(d.x, d.z).length()
		v.yaw = lerp_angle(v.yaw, atan2(-d.x, -d.z), 0.12)
		v.pitch = lerpf(v.pitch, clampf(0.32 / maxf(far, 1.0), 0.02, 0.24), 0.1)
		c["aim"] = v.forward()
		c["point"] = f.global_position + v.forward() * g.cam.reach(f.seat)
	# Pressed, not held.
	for k in ["kick", "sweep", "roll", "build", "next", "prev", "swap", "throw", "light", "cancel"]:
		h.erase(k)
	return c

## Keys at their times: each row is a second and what's pressed (or held, or pointed at)
## from then on. The trigger's let go again the frame after.
func _keys(t: float, rows: Array, i: int = 0) -> void:
	hands[i]["fire"] = false
	for n in rows.size():
		if at(rows[n][0], t, "key%d" % n):
			hands[i].merge(rows[n][1], true)

func at_quay(x: float, z: float, up: float = 0.0) -> Vector3:
	return Vector3(x, g.field.height(x, z) + up, z)

## Stand a keeper somewhere in the fast game, facing a point.
func post(i: int, x: float, z: float, toward: Vector3) -> void:
	var f = g.fighters[i]
	f.global_position = at_quay(x, z)
	point_at(i, toward)

func point_at(i: int, p: Vector3) -> void:
	var f = g.fighters[i]
	var d: Vector3 = p - f.global_position
	d.y = 0.0
	hands[i]["aim"] = d.normalized()
	hands[i]["point"] = p

## Bring a creature up; it stands where it is until let_go() (or `goes` at once).
func bring(kind: String, x: float, z: float, goes: bool = false) -> Object:
	var m = g.swarm.spawn(kind, Vector3(x, 0.0, z))
	if not goes:
		_still.append([m, m.speed])
		m.speed = 0.0
	return m

func let_go() -> void:
	for a in _still:
		a[0].speed = a[1]
	_still.clear()

func living(m) -> bool:
	return m != null and m.state < 6

## Mark a creature to be looked at: the nearest of a list to a keeper that's still up.
func nearest_up(list: Array, i: int = 0) -> Object:
	var best = null
	var least := INF
	for m in list:
		if not living(m):
			continue
		var d: float = Vector2(m.pos.x - g.fighters[i].global_position.x, m.pos.z - g.fighters[i].global_position.z).length()
		if d < least:
			least = d
			best = m
	return best

func _setup_over() -> void:
	pass
func _direct_over(_t: float) -> void:
	pass
func _setup_third() -> void:
	pass
func _direct_third(_t: float) -> void:
	pass
func _setup_first() -> void:
	pass
func _direct_first(_t: float) -> void:
	pass
func _setup_split() -> void:
	pass
func _direct_split(_t: float) -> void:
	pass

# A crew level in the thick of it: three knacks to choose from.
func _setup_knack() -> void:
	pass
func _direct_knack(t: float) -> void:
	if at(0.7, t, "level"):
		g.add_xp(g.xp_needed() - g.xp)
	if at(2.7, t, "pick"):
		g.choose(0, 2)

# Building: a petrol drum out in front, two barricades across the quay behind it, and what
# comes to break them.
func _setup_build() -> void:
	g.scrap = 60
	post(0, -6.6, 2.8, Vector3(-9.8, 0.0, 3.0))
func _direct_build(t: float) -> void:
	_keys(t, [[0.10, {"build": true}], [0.35, {"next": true}], [0.55, {"next": true}],
		[0.95, {"fire": true}], [1.15, {"move": Vector2(1.0, 0.0), "prev": true}], [1.35, {"prev": true}], [1.55, {"swap": true}],
		[1.70, {"move": Vector2.ZERO}], [2.15, {"fire": true}], [2.85, {"fire": true}], [3.15, {"build": true}],
		[3.2, {"move": Vector2(0.6, 0.0)}], [3.7, {"move": Vector2.ZERO}]])
	if t < 1.1:
		point_at(0, at_quay(-9.8, 3.0))
	elif t < 2.2:
		point_at(0, at_quay(-7.4, 1.7))
	elif t < 3.1:
		point_at(0, at_quay(-7.4, 4.7))
	if at(0.6, t, "come"):
		for k in 16:
			bring("drowned", -17.5 + randf() * 3.5, 1.2 + randf() * 4.2, true)
	if at(3.0, t, "soft"):
		# (Knocked together out of fish boxes: they won't hold long.)
		for b in g.build.built:
			if b.kind == "barricade":
				b.hp = minf(b.hp, 95.0)
	var drum = null
	for b in g.build.built:
		if b.kind == "barrel":
			drum = b
	if t > 3.2:
		var m = nearest_up(g.swarm.mobs)
		if t > 6.5 and drum != null:
			point_at(0, drum.node.global_position)
			hands[0]["fire"] = true
			if t > 7.1:
				g.build.destroy(drum)
		elif m != null:
			point_at(0, m.pos)
			hands[0]["fire"] = t > 7.4 and fmod(t, 0.4) < 0.2

# The harbour light, taken when it's ready and swung through a crowd.
func _setup_light() -> void:
	post(0, 3.2, 2.2, Vector3(-4.0, 0.0, 3.0))
	g.light.charge = 1.0
	for i in 34:
		bring("drowned", -13.0 + 9.5 * randf(), 1.2 + 4.3 * randf())
func _direct_light(t: float) -> void:
	if at(0.0, t, "go"):
		let_go()
	_keys(t, [[0.9, {"light": true}], [4.0, {"move": Vector2(0.5, 0.0)}], [4.8, {"move": Vector2.ZERO}]])
	# Slowly along them and back, as somebody would who was enjoying it.
	var m = nearest_up(g.swarm.mobs)
	var to := at_quay(-3.5, 3.2)
	if m != null:
		to = (m.pos as Vector3) + Vector3(-1.4, 0.0, 0.0)
	var was: Vector3 = _a.get("to", to)
	_a["to"] = was.lerp(to + Vector3(1.6 * sin(t * 1.9), 0.0, 0.8 * cos(t * 1.4)), 0.08)
	point_at(0, _a["to"])

# Over the keeper's shoulder: the great crab through a barricade and into the flames.
func _setup_crab() -> void:
	post(0, 1.6, 2.6, Vector3(8.0, 0.0, 2.8))
	g.cam.views[0].go(1, Vector3(1.0, 0.0, 0.0))
	var b = g.build
	b.place("barricade", b.cells_for("barricade", Vector3(5.2, 0.0, 2.8), true), true, 0)
	b.built[-1].hp *= 0.35
	_a["m"] = bring("crab", 9.6, 2.8)
	for s in [[10.6, 1.6], [11.0, 3.4], [11.8, 2.4], [12.4, 4.2]]:
		bring("drowned", s[0], s[1])
func _direct_crab(t: float) -> void:
	if at(0.0, t, "go"):
		let_go()
	var m = _a["m"] if living(_a["m"]) else nearest_up(g.swarm.mobs)
	if m != null:
		hands[0]["look"] = (m.pos as Vector3) + Vector3(0.0, 0.7, 0.0)
	hands[0]["fire"] = t > 1.9
	hands[0]["move"] = Vector2(-0.45, 0.1) if t > 2.6 and t < 4.4 else Vector2.ZERO

# One of the seven being carried off, and somebody getting to them in time.
func _setup_rescue() -> void:
	post(0, -3.4, 1.4, Vector3(6.0, 0.0, 3.0))
	_a["m"] = bring("drowned", 6.2, 3.4)
	bring("drowned", 7.6, 4.4)
	bring("drowned", 7.4, 2.2)
	bring("drowned", 1.2, 2.4)
func _direct_rescue(t: float) -> void:
	var m = _a["m"]
	var f = g.fighters[0]
	if at(-0.8, t, "grab"):
		g.folk.grab(1, m)
	if at(0.0, t, "go"):
		let_go()
		m.speed *= 0.4
	if living(m):
		# In between it and the houses, so the boot sends it into the harbour.
		var to: Vector3 = m.pos + Vector3(-0.35, 0.0, -1.55)
		var d: Vector3 = to - f.global_position
		d.y = 0.0
		hands[0]["move"] = Vector2(d.x, d.z).limit_length(1.0) if t > 0.0 else Vector2.ZERO
		point_at(0, m.pos)
		var near: Vector3 = m.pos - f.global_position
		near.y = 0.0
		if near.length() < 1.95 and near.normalized().z > 0.7 and not _done.has("boot"):
			_done["boot"] = true
			hands[0]["kick"] = true
	else:
		hands[0]["move"] = Vector2.ZERO
		var o = nearest_up(g.swarm.mobs)
		if o != null:
			point_at(0, o.pos)
			hands[0]["fire"] = true

# ---- tall ----
# (All on the clear stretch of quay east of the pier: x 3 to 10, the houses at z 0, the
# coping from z 6, the lamps at x 0.7 and 11.3.)

# Hands over the edge of the quay, and then the rest of them, the harbour light behind.
func _setup_t_climb() -> void:
	post(0, -9.0, 1.0, Vector3(-5.0, 0.0, 4.0))
func _direct_t_climb(t: float) -> void:
	var n := 0
	for s in [[-0.3, 6.2, 5.4], [0.0, 7.3, 5.7], [0.25, 5.3, 5.6], [0.55, 6.8, 5.2], [0.8, 8.0, 5.5], [1.1, 5.9, 5.7], [1.45, 4.8, 5.3], [1.8, 7.2, 5.6]]:
		n += 1
		if at(s[0], t, "up%d" % n):
			var m = bring("drowned", s[1], s[2], true)
			m.speed *= 0.55
	var k := t / 3.4
	shoot(mix(at_quay(7.5, 1.9, 0.5), at_quay(7.4, 1.3, 0.62), k), at_quay(6.3, 6.4, 1.45), 60.0)

# Both barrels, from in front, over the backs of what's coming at them.
func _setup_t_gun() -> void:
	post(0, 8.6, 2.7, Vector3(3.0, 0.0, 2.8))
	_a["list"] = []
	for s in [[5.2, 2.0], [4.6, 3.2], [4.0, 1.4], [3.4, 2.6], [2.8, 3.6], [2.2, 1.9], [1.4, 2.9], [0.6, 2.2]]:
		_a["list"].append(bring("drowned", s[0], s[1]))
func _direct_t_gun(t: float) -> void:
	if at(0.0, t, "go"):
		let_go()
	var m = nearest_up(_a["list"])
	if m != null:
		point_at(0, m.pos)
	hands[0]["fire"] = t > 0.3 and m != null
	var k := t / 3.4
	shoot(mix(at_quay(5.7, 4.5, 0.7), at_quay(6.2, 4.2, 0.8), k), at_quay(8.3, 2.6, 1.2), 56.0)

# The chest kick: off the quay and into the harbour.
func _setup_t_kick() -> void:
	post(0, 7.0, 3.2, Vector3(7.0, 0.0, 7.0))
	_a["m"] = bring("drowned", 7.0, 5.6)
	_a["m2"] = bring("drowned", 5.8, 5.9)
func _direct_t_kick(t: float) -> void:
	var m = _a["m"]
	if at(-0.25, t, "go"):
		let_go()
	if living(m):
		point_at(0, m.pos)
		if t > 0.1 and not _done.has("kick") and Vector2(m.pos.x - g.fighters[0].global_position.x, m.pos.z - g.fighters[0].global_position.z).length() < 1.75:
			_done["kick"] = true
			hands[0]["kick"] = true
	elif living(_a["m2"]):
		point_at(0, _a["m2"].pos)
	var k := t / 3.2
	shoot(mix(at_quay(9.3, 1.7, 0.75), at_quay(9.0, 1.5, 0.9), k), mix(at_quay(6.7, 4.4, 1.15), at_quay(6.0, 6.0, 1.3), k), 60.0)

# A petrol drum among them.
func _setup_t_drum() -> void:
	post(0, 0.0, 1.4, Vector3(7.0, 0.0, 3.2))
	var b = g.build
	b.place("barrel", b.cells_for("barrel", Vector3(7.2, 0.0, 3.4), false), false, 0)
	_a["drum"] = b.built[-1]
	for s in [[8.6, 2.8], [8.2, 4.2], [6.4, 4.4], [6.0, 2.6], [7.6, 1.8], [9.4, 3.6], [7.0, 5.0], [5.4, 3.6]]:
		bring("drowned", s[0], s[1])
func _direct_t_drum(t: float) -> void:
	if at(0.0, t, "go"):
		let_go()
	if at(0.55, t, "bang") and g.build.built.has(_a["drum"]):
		g.build.destroy(_a["drum"])
	var k := t / 3.2
	shoot(mix(at_quay(2.7, 2.0, 0.8), at_quay(2.3, 1.9, 1.0), k), at_quay(7.2, 3.3, 2.3), 62.0)

# The harbour light brought down on a crowd of them, looking up the beam.
func _setup_t_light() -> void:
	post(0, 9.4, 1.0, Vector3(6.0, 0.0, 3.0))
	for i in 18:
		bring("drowned", 5.9 + randf_range(-2.3, 2.3), 2.6 + randf_range(-0.8, 2.4))
func _direct_t_light(t: float) -> void:
	if at(0.0, t, "go"):
		g.light.charge = 1.0
		hands[0]["light"] = true
	if at(1.4, t, "come"):
		let_go()
	point_at(0, mix(at_quay(2.0, 9.0), at_quay(5.9, 3.5), t / 0.9))
	var k := t / 4.4
	shoot(mix(at_quay(6.9, 0.35, 0.8), at_quay(6.5, 0.3, 1.0), k), at_quay(4.6, 6.0, 2.7), 64.0)

# The great crab through a barricade.
func _setup_t_crab() -> void:
	post(0, 2.4, 2.4, Vector3(7.0, 0.0, 3.0))
	var b = g.build
	b.place("barricade", b.cells_for("barricade", Vector3(5.4, 0.0, 2.8), true), true, 0)
	_a["wall"] = b.built[-1]
	_a["wall"].hp *= 0.4
	_a["m"] = bring("crab", 8.4, 2.8)
	bring("drowned", 9.6, 1.8)
	bring("drowned", 9.9, 3.6)
func _direct_t_crab(t: float) -> void:
	if at(-0.4, t, "go"):
		let_go()
	var m = _a["m"]
	if living(m):
		point_at(0, m.pos)
	hands[0]["fire"] = t > 1.5
	var k := t / 3.4
	shoot(mix(at_quay(2.9, 4.5, 0.7), at_quay(3.1, 4.3, 0.8), k), at_quay(6.4, 2.7, 1.35), 60.0)

# One of the seven, over a shoulder, on the way to the water.
func _setup_t_taken() -> void:
	post(0, 10.5, 1.2, Vector3(7.0, 0.0, 3.0))
	_a["m"] = bring("drowned", 7.2, 1.4)
	_a["m2"] = bring("drowned", 8.2, 1.0)
	_a["m3"] = bring("drowned", 6.0, 0.8)
func _direct_t_taken(t: float) -> void:
	if at(-0.6, t, "grab"):
		g.folk.grab(1, _a["m"])
	if at(0.0, t, "go"):
		let_go()
	var k := t / 3.4
	shoot(mix(at_quay(6.2, 5.7, 0.7), at_quay(6.0, 5.8, 0.85), k), at_quay(7.3, 1.8, 1.3), 60.0)
