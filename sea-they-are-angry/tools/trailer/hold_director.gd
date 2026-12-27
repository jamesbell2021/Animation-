extends "res://tools/trailer/trailer_director.gd"
## Hold the Town, filmed: more shots for the recorder (README.md here; play_director.gd is
## the one to run, and has the story and the fishing too). Those marked "play" go through
## the game's own cameras with its HUD showing, as a player sees it; the rest have a camera
## of their own and nothing over the picture. Shots called t_... are for a tall picture.

const HOLD_SCENE := {"hold": "res://scenes/horde/horde.tscn"}
## As SHOTS, and: "play" (above); "draw", how many of the settling frames are drawn; for
## Hold the Town "wave" (0: none comes, the shot sets out its own creatures), "lull" (the
## seconds into the shot the next one does come), "gun", and "people" on this machine.
##
## They come out of the sea, always. A shot either lets the game send them, or calls rank()
## (the way the game does it: the water boils and they come up through it, abreast, row
## behind row); or sets them out with bring() while the scene settles, as if they'd come
## ashore a while ago, and has them walking well before the take starts. Nothing is ever set
## down once it has. It's filmed at the game's own pace, the slow tide ("frenzy": the other).
const HOLD := {
	# ---- Hold the Town, played ----
	"over": {"scene": "hold", "len": 9.0, "warm": 330, "draw": 60, "play": true, "wave": 0, "gun": "shotgun"},
	"third": {"scene": "hold", "len": 8.0, "warm": 330, "draw": 60, "play": true, "wave": 0, "gun": "sten"},
	"first": {"scene": "hold", "len": 8.0, "warm": 150, "draw": 30, "play": true, "wave": 0, "gun": "shotgun"},
	"build": {"scene": "hold", "len": 12.0, "warm": 240, "draw": 20, "play": true, "wave": 0, "lull": 0.4, "gun": "shotgun"},
	"light": {"scene": "hold", "len": 8.0, "warm": 180, "draw": 30, "play": true, "wave": 0, "gun": "sten"},
	"crab": {"scene": "hold", "len": 6.0, "warm": 120, "draw": 16, "play": true, "wave": 0, "gun": "shotgun"},
	"rescue": {"scene": "hold", "len": 6.0, "warm": 90, "draw": 16, "play": true, "wave": 0, "gun": "shotgun"},
	"split": {"scene": "hold", "len": 6.0, "warm": 330, "draw": 60, "play": true, "wave": 0, "people": 2, "gun": "shotgun"},
	"knack": {"scene": "hold", "len": 3.6, "warm": 480, "draw": 16, "play": true, "wave": 5, "gun": "sten"},
	"frenzy": {"scene": "hold", "len": 7.0, "warm": 330, "draw": 60, "play": true, "wave": 0, "gun": "sten", "frenzy": true},
	# ---- the horde coming in, for the trailer ----
	"tide": {"scene": "hold", "len": 5.0, "warm": 150, "draw": 60, "wave": 0},
	"wall": {"scene": "hold", "len": 5.0, "warm": 120, "draw": 60, "wave": 0},
	# ---- the tall ones ----
	"t_climb": {"scene": "hold", "len": 3.4, "warm": 120, "draw": 60, "wave": 0},
	"t_tide": {"scene": "hold", "len": 3.4, "warm": 240, "draw": 60, "wave": 0},
	"t_gun": {"scene": "hold", "len": 3.4, "warm": 75, "draw": 20, "wave": 0, "gun": "shotgun"},
	"t_kick": {"scene": "hold", "len": 3.2, "warm": 75, "draw": 20, "wave": 0},
	"kick": {"scene": "hold", "len": 3.2, "warm": 75, "draw": 20, "wave": 0},
	"t_drum": {"scene": "hold", "len": 3.2, "warm": 75, "draw": 20, "wave": 0},
	"t_light": {"scene": "hold", "len": 4.4, "warm": 75, "draw": 20, "wave": 0},
	"t_crab": {"scene": "hold", "len": 3.4, "warm": 120, "draw": 20, "wave": 0, "gun": "flamer"},
	"t_taken": {"scene": "hold", "len": 3.4, "warm": 75, "draw": 20, "wave": 0},
	# ---- the page's cover, banner and icon (make_art.py: stills only) ----
	"a_cover": {"scene": "hold", "len": 3.4, "warm": 75, "draw": 20, "wave": 0, "gun": "shotgun"},
	"t_end": {"scene": "hold", "len": 1.4, "warm": 75, "draw": 20, "wave": 0, "gun": "shotgun"},
	"a_banner": {"scene": "hold", "len": 3.4, "warm": 75, "draw": 20, "wave": 0},
	"a_icon": {"scene": "hold", "len": 2.4, "warm": 75, "draw": 20, "wave": 0},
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
var _roll_now := false

func shots() -> Dictionary:
	if _all.is_empty():
		_all = SHOTS.duplicate()
		_all.merge(HOLD)
	return _all

func scenes() -> Dictionary:
	var d := SCENES.duplicate()
	d.merge(HOLD_SCENE)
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
		game.frenzy = bool(take().get("frenzy", false))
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
		if take().has("lull"):
			g.phase_t = float(take()["lull"]) + settle()
		else:
			g.wave = 7
			g.phase = "wave"
			g._plan = ["drowned"]
			_a["none"] = true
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
	if _a.has("none"):
		# (Every frame: with few of them left the game would bring its next surge forward.)
		g._spawn_t = 1.0e6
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
	if not _still.is_empty():
		# (They're being held till the take starts; so's whoever's to meet them.)
		var c0: Dictionary = load("res://scenes/horde/horde_input.gd").blank()
		var v0 = game.cam.views[f.seat]
		if (shot == "first" or shot == "third" or (shot == "split" and f.seat == 1)) and not v0.looking():
			v0.go(2 if shot == "first" else 1, f.aim)
		c0["aim"] = v0.forward() if v0.looking() else f.aim
		return c0
	if shot == "first" or shot == "third" or (shot == "split" and f.seat == 1):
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
	_keep_apart(game, f, c)
	if shot == "over" or shot == "frenzy":
		# On the quay, where the fight is, whoever they chase up a close.
		var here: Vector3 = f.global_position
		if here.z < 1.4:
			c["move"] = Vector2((c["move"] as Vector2).x, maxf((c["move"] as Vector2).y, 0.5)).limit_length(1.0)
		if absf(here.x - 0.6) > (3.0 if shot == "over" else 6.0):
			c["move"] = Vector2(-signf(here.x - 0.6), (c["move"] as Vector2).y).limit_length(1.0)
	if _a.has("none"):
		_let_them_come(c)
	return c

# Until the take's about to start whoever's playing only waits for them: the fight's what
# it's for.
func _let_them_come(c: Dictionary) -> void:
	if frame - _ready_at - settling() < -int(0.3 * fps):
		for k in ["fire", "kick", "sweep", "roll", "throw", "light"]:
			c[k] = false

# Two of them don't stand in each other's boots: one has the west of the quay, one the east.
func _keep_apart(game, f, c: Dictionary) -> void:
	if game.fighters.size() < 2 or shot != "split":
		return
	var home := Vector3(-7.0 if f.slot == 0 else 6.0, 0.0, 3.0)
	var d: Vector3 = home - f.global_position
	if absf(d.x) > 4.0:
		c["move"] = ((c["move"] as Vector2) * 0.4 + Vector2(signf(d.x), 0.0)).limit_length(1.0)

## Third and first person: the view's the aim, turned as a mouse would turn it.
func _along(game, f) -> Dictionary:
	var c: Dictionary = _bot.ctl(game, f)
	var v = game.cam.views[f.seat]
	if not v.looking():
		v.go(2 if shot == "first" else 1, Vector3(1.0, 0.0, 0.1) if f.slot == 0 else Vector3(-1.0, 0.0, 0.1))
	# Whoever's nearest, but sooner one that's nearly in front than one behind.
	var here: Vector3 = f.global_position
	var best = null
	var least := INF
	for m in game.swarm.in_radius(here, 20.0):
		# (Not one round the back of the houses.)
		if m.state >= 6 or m.state == 0 or m.pos.z < 0.4:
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
	if shot != "first":
		# On their toes, as anyone would be: side to side, back from what's close, on when
		# there's room, and a roll when they're nearly on them.
		var far := 9.0 if best == null else Vector2(best.pos.x - here.x, best.pos.z - here.z).length()
		var on: Vector3 = v.forward()
		var side := Vector3(-on.z, 0.0, on.x) * sin(float(frame) / fps * 2.1 + 1.7 * float(f.slot)) * 0.85
		var go := side - on * clampf((5.5 - far) / 2.5, 0.0, 1.0) + on * clampf((far - 7.0) / 3.0, 0.0, 1.0) * 0.8
		c["move"] = Vector2(go.x, go.z).limit_length(1.0)
		if _roll_now:
			_roll_now = false
			c["roll"] = true
	# Off the wall: with a house at your elbow there's nothing to see. And off the edge.
	if here.z < 2.0:
		c["move"] = ((c["move"] as Vector2) + Vector2(0.0, 0.8)).limit_length(1.0)
	elif here.z > 5.0:
		c["move"] = ((c["move"] as Vector2) + Vector2(0.0, -0.9)).limit_length(1.0)
	if shot == "first":
		# Standing their ground, more or less: it's no picture of a fight from down the street.
		c["move"] = (c["move"] as Vector2) * 0.45
		if here.x < 4.4 and (c["move"] as Vector2).x < 0.0:
			c["move"].x = 0.0
	_keep_apart(game, f, c)
	_let_them_come(c)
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

## The seven all in the kirk, out of the picture and out of harm's way (but those named,
## by number or by name).
func indoors(but: Array = []) -> void:
	for i in g.folk.all.size():
		if not but.has(i) and not but.has(g.folk.all[i].id):
			g.folk.all[i].state = g.folk.INSIDE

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
	if not g.field.is_open(x, z) and g.field.height(x, z) > 0.3:
		# (Not in the middle of what stands on the quay.)
		var c: Vector2i = g.field.nearest_open(Vector2(x, z))
		var p: Vector2 = g.field.centre(c.x, c.y)
		x = p.x + randf_range(-0.3, 0.3)
		z = p.y + randf_range(-0.3, 0.3)
	var m = g.swarm.spawn(kind, Vector3(x, 0.0, z))
	if not goes:
		_still.append([m, m.speed])
		m.speed = 0.0
	return m

func let_go() -> void:
	for a in _still:
		a[0].speed = a[1]
	_still.clear()

## Up out of the sea, as the game sends them: it boils along one of the town's fronts (west
## to east: 0 wall, 1 the west slip, 2 wall, 3 the wall east of the pier, 4 the east slip,
## 5 wall, 6 the strand), and they come up through it abreast, so many rows deep. About a
## second and three quarters after this there's the first of them to see; up the wall and
## over it takes three more.
func rank(front: int, kinds: Array, rows: int = 3, tough: float = 1.0, wait: float = 0.0) -> void:
	var had: int = g._coming.size()
	var over: Array = g._rank_on(front, kinds, 0.0, wait, rows)
	for i in range(had, g._coming.size()):
		g._coming[i]["hp"] = float(g._coming[i]["hp"]) * tough
	if not over.is_empty():
		print("rank: no room for %d of %d on front %d" % [over.size(), kinds.size(), front])

## So many of these and so many of those, in any order.
func lot(kinds: Dictionary) -> Array:
	var out: Array = []
	for k: String in kinds:
		for i in int(kinds[k]):
			out.append(k)
	# (Shuffled by the shot's own dice, so it's the same lot every time.)
	for i in range(out.size() - 1, 0, -1):
		var j := randi() % (i + 1)
		var s = out[i]
		out[i] = out[j]
		out[j] = s
	return out

## A body of them already ashore, drawn up shoulder to shoulder along the quay from x `from`
## away toward `to`, and walking: `n` of these, `deep` to a row across it (z 1 to 5.6). Only
## while the scene settles.
func column(kinds: Array, from: float, to: float, tough: float = 1.0, deep: int = 5, apart: float = 1.05) -> Array:
	var out: Array = []
	var way := signf(to - from)
	for i in kinds.size():
		var row := i / deep
		var z := lerpf(1.2, 5.5, (float(i % deep) + 0.5) / float(deep)) + randf_range(-0.22, 0.22)
		var x := from + way * (float(row) * apart + randf_range(-0.25, 0.25) + (0.3 if (i % deep) % 2 == 1 else 0.0))
		if absf(x - from) > absf(to - from):
			break
		var m = bring(kinds[i], x, z)
		m.hp *= tough
		out.append(m)
	return out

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
	# From above, in the middle of the quay: a crowd coming along it from either hand, more
	# over the edge in front, and a drum of petrol standing where the east lot will be.
	indoors()
	post(0, 0.6, 3.0, Vector3(9.0, 0.0, 3.4))
	g.pilot = _play
	g.fighters[0].bombs = 0
	var b = g.build
	# (Strong enough to stand there till it's wanted.)
	b.place("barrel", b.cells_for("barrel", Vector3(7.4, 0.0, 3.2), false), false, 0, 80.0)
	_a["drum"] = b.built[-1]
	column(lot({"drowned": 54}), 9.6, 22.0, 2.8)
	column(lot({"drowned": 46}), -8.8, -20.0, 2.8)
func _direct_over(t: float) -> void:
	if at(-2.4, t, "go"):
		let_go()
	if at(-1.4, t, "walls"):
		rank(2, lot({"drowned": 7}), 1, 1.6)
		rank(3, lot({"drowned": 8}), 1, 1.6)
	if at(0.4, t, "slips"):
		rank(1, lot({"drowned": 14}), 4, 1.6)
		rank(4, lot({"drowned": 14}), 4, 1.6)
	if at(1.6, t, "a bomb") or at(6.4, t, "another"):
		g.fighters[0].bombs = 1
	if at(2.6, t, "more"):
		rank(2, lot({"drowned": 7}), 1, 1.6)
		rank(3, lot({"drowned": 8}), 1, 1.6)
	if at(4.7, t, "bang") and g.build.built.has(_a["drum"]):
		g.build.destroy(_a["drum"])
func _setup_third() -> void:
	# West of the pier and looking along the quay: they come over the edge on the one hand
	# and up the slip at the far end.
	indoors()
	post(0, 3.2, 3.2, Vector3(9.0, 0.0, 3.4))
	g.pilot = _play
	# (One bomb, for when they're thick.)
	g.fighters[0].bombs = 0
	column(lot({"drowned": 46, "bloated": 3}), 10.6, 22.0, 2.0)
func _direct_third(t: float) -> void:
	if at(-2.4, t, "go"):
		let_go()
	if at(-2.0, t, "slip"):
		rank(4, lot({"drowned": 18, "smotherer": 2}), 4, 1.3)
	if at(0.4, t, "wall"):
		rank(3, lot({"drowned": 8}), 1, 1.3)
	if at(3.4, t, "bomb"):
		g.fighters[0].bombs = 1
	if at(4.6, t, "roll"):
		_roll_now = true
# Through the keeper's own eyes, with a score of them coming up the quay.
func _setup_first() -> void:
	indoors()
	post(0, 5.0, 3.0, Vector3(11.0, 0.0, 3.0))
	g.pilot = _play
	# (No bombs: they'd never get near enough to look at.)
	g.fighters[0].bombs = 0
	column(lot({"drowned": 62, "bloated": 3}), 12.2, 26.5, 2.2)
func _direct_first(t: float) -> void:
	# (They've been walking a while: a rank of them right across the quay, and no end to it.)
	if at(-2.6, t, "go"):
		let_go()
	# And up over the edge of it close by, out of the boiling dark.
	if at(-2.0, t, "wall"):
		rank(3, lot({"drowned": 8}), 1, 1.2)
	if at(1.2, t, "and again"):
		rank(3, lot({"drowned": 8}), 1, 1.2)
# Two at one machine, back to back: one from overhead, one over the shoulder, and a crowd
# coming along the quay at each of them.
func _setup_split() -> void:
	indoors()
	post(0, -4.6, 3.0, Vector3(-12.0, 0.0, 3.4))
	post(1, 3.4, 3.2, Vector3(9.0, 0.0, 3.4))
	g.pilot = _play
	g.fighters[1].aim = Vector3(1.0, 0.0, 0.0)
	g.fighters[1].give_gun("sten")
	g.fighters[0].bombs = 0
	g.fighters[1].bombs = 0
	# (None that burst: one sets off the next, and there's nobody left on the quay.)
	column(lot({"drowned": 36}), -10.2, -21.0, 3.0)
	column(lot({"drowned": 46}), 10.2, 22.0, 3.0)
func _direct_split(t: float) -> void:
	if at(-2.4, t, "go"):
		let_go()
	if at(-2.0, t, "slips"):
		rank(1, lot({"drowned": 16}), 4, 1.8)
		rank(4, lot({"drowned": 16}), 4, 1.8)
	if at(-0.6, t, "walls"):
		rank(2, lot({"drowned": 6}), 1, 1.8)
		rank(3, lot({"drowned": 8}), 1, 1.8)
	if at(2.2, t, "bomb"):
		g.fighters[0].bombs = 1

# A crew level in the thick of it: three knacks to choose from.
func _setup_knack() -> void:
	pass
func _direct_knack(t: float) -> void:
	if at(-3.0, t, "more"):
		# (Out on the open quay, wherever the wave had got them to.)
		post(0, 4.4, 3.4, Vector3(9.0, 0.0, 3.0))
		column(lot({"drowned": 24, "bloated": 1}), 11.0, 18.5, 1.4)
		column(lot({"drowned": 18}), -3.5, -14.0, 1.4)
	if at(-2.6, t, "go"):
		let_go()
	if at(-2.0, t, "wall"):
		rank(3, lot({"drowned": 8}), 1, 1.2)
	if at(0.6, t, "level"):
		g.add_xp(g.xp_needed() - g.xp)
	if at(1.7, t, "pick"):
		g.choose(0, 2)

# Building: a petrol drum out in front, spikes, two barricades across the quay behind them,
# and what comes to break it all.
# When the drum behind the barricade goes up.
const BANG := 9.15
func _setup_build() -> void:
	indoors()
	g.scrap = 60
	post(0, 3.8, 3.0, Vector3(8.4, 0.0, 3.0))
	# (Along the front from the east, to be up against it when it goes.)
	column(lot({"drowned": 42, "bloated": 1}), 18.0, 31.0, 1.5, 5, 1.0)
func _direct_build(t: float) -> void:
	if at(-1.2, t, "go"):
		let_go()
	_keys(t, [[0.10, {"build": true}], [0.28, {"next": true}], [0.44, {"next": true}], [0.80, {"fire": true}],
		[0.95, {"prev": true}], [1.35, {"fire": true}], [1.50, {"prev": true}], [1.60, {"swap": true}],
		[1.95, {"fire": true}], [2.45, {"fire": true}], [2.70, {"build": true}],
		[BANG - 0.75, {"move": Vector2(-0.6, 0.0)}], [BANG - 0.05, {"move": Vector2.ZERO}]])
	if t < 0.9:
		point_at(0, at_quay(8.3, 3.2))
	elif t < 1.45:
		point_at(0, at_quay(7.7, 1.5))
	elif t < 2.05:
		point_at(0, at_quay(6.0, 1.7))
	elif t < 2.65:
		point_at(0, at_quay(6.0, 4.7))
	if at(-7.0, t, "slip"):
		# (Up the east slip while there's still something to nail together.)
		rank(4, lot({"drowned": 24, "crab": 1}), 6, 1.8)
	if g.phase == "breath":
		# (Slack water, and nothing's sent up in it but what this has called for.)
		g._bring_up(1.0 / fps)
	if at(0.6, t, "only"):
		# (And only these come.)
		g._plan = ["drowned"]
		_a["none"] = true
	if at(1.6, t, "more"):
		rank(3, lot({"drowned": 5}), 1, 1.4)
	var drum = null
	for b in g.build.built:
		if b.kind == "barrel":
			drum = b
	if t > 2.9:
		var m = nearest_up(g.swarm.mobs)
		if drum != null:
			_a["bang"] = drum.node.global_position
		if t > BANG - 0.3 and t < BANG + 1.6 and _a.has("bang"):
			# (And stands and looks at it: swung off after the next of them, the view left
			# the fire behind.)
			point_at(0, _a["bang"])
			hands[0]["fire"] = drum != null
			if drum != null and t > BANG:
				g.build.destroy(drum)
		elif m != null:
			point_at(0, m.pos)
			# (He lets them come up to it before he lets the drum go.)
			hands[0]["fire"] = (t > 4.4 and t < 5.8 and fmod(t, 0.8) < 0.2) or t > BANG + 1.6

# The harbour light, taken when it's ready and swung through a crowd.
func _setup_light() -> void:
	indoors()
	post(0, 3.2, 2.2, Vector3(-4.0, 0.0, 3.0))
	g.light.charge = 1.0
	column(lot({"drowned": 76, "bloated": 2}), -4.5, -20.0, 2.2, 5, 0.95)
func _direct_light(t: float) -> void:
	if at(-2.2, t, "go"):
		let_go()
	# (And no end of them behind those, for it to go on through.)
	if at(-3.6, t, "slip"):
		rank(1, lot({"drowned": 18}), 4, 2.0)
	if at(-1.0, t, "wall"):
		rank(2, lot({"drowned": 6}), 1, 2.0)
	if at(1.0, t, "and again"):
		rank(2, lot({"drowned": 7}), 1, 2.0)
	_keys(t, [[0.9, {"light": true}], [4.0, {"move": Vector2(0.5, 0.0)}], [4.8, {"move": Vector2.ZERO}]])
	# Slowly along them and back, as somebody would who was enjoying it.
	var m = nearest_up(g.swarm.mobs)
	var to := at_quay(-3.5, 3.2)
	if m != null:
		to = (m.pos as Vector3) + Vector3(-1.4, 0.0, 0.0)
	var was: Vector3 = _a.get("to", to)
	_a["to"] = was.lerp(to + Vector3(1.6 * sin(t * 1.9), 0.0, 0.8 * cos(t * 1.4)), 0.08)
	point_at(0, _a["to"])

# The great crab through a barricade and into the flames, from over the shoulder.
func _setup_crab() -> void:
	indoors()
	# (Down the front from its east end: clear paving, the light off to one side, and
	# nothing standing about for the camera to go through as they give ground.)
	post(0, 20.2, 3.3, Vector3(14.0, 0.0, 2.4))
	g.cam.views[0].go(1, Vector3(-1.0, 0.0, -0.16))
	var b = g.build
	b.place("barricade", b.cells_for("barricade", Vector3(16.2, 0.0, 2.5), true), true, 0)
	b.built[-1].hp *= 0.3
	# (From well back: it's to be seen coming, and stopped by the thing, and going through it.)
	_a["m"] = bring("crab", 10.4, 2.5)
	_a["m"].hp *= 2.4
	column(lot({"drowned": 26}), 7.6, -1.5, 1.0, 5, 1.1)
func _direct_crab(t: float) -> void:
	if at(-2.2, t, "go"):
		let_go()
	var m = _a["m"] if living(_a["m"]) else nearest_up(g.swarm.mobs)
	var h: Dictionary = hands[0]
	if m != null:
		# (A little to one side of it: it's what's to be seen, and not their own back.)
		h["look"] = m.pos + Vector3(0.0, 0.0, 0.7)
	h["fire"] = t > 0.6 and m != null and fmod(t - 0.6, 1.05) < 0.12
	# Giving ground, a step at a time: it's bigger than they are.
	h["move"] = Vector2(0.16, 0.0) if t > 3.4 and t < 5.6 else Vector2.ZERO

# One of the seven being carried off, and somebody getting to them in time.
func _setup_rescue() -> void:
	indoors([1])
	post(0, 2.4, 2.1, Vector3(7.0, 0.0, 2.0))
	g.cam.views[0].go(1, Vector3(1.0, 0.0, 0.12))
	_a["m"] = bring("drowned", 7.0, 0.9)
	_a["m"].hp *= 6.0
	# (Well to one side of them, so what's fired at this one doesn't set the other free.)
	_a["way"] = [bring("drowned", 5.1, 3.6)]
	column(lot({"drowned": 22, "bloated": 1}), 13.5, 21.0)
func _direct_rescue(t: float) -> void:
	var m = _a["m"]
	var f = g.fighters[0]
	if at(-0.8, t, "grab"):
		g.folk.grab(1, m)
	if at(-0.7, t, "go"):
		let_go()
		# (Off with them at its own pace, or there'd be no catching up in the time there is.)
		m.speed *= 0.62
	var h: Dictionary = hands[0]
	h["fire"] = false
	# Whatever's in the way first, then whoever has hold of them.
	var first = nearest_up(_a["way"])
	if first != null and living(m):
		h["look"] = first.pos
		h["move"] = Vector2.ZERO
		h["fire"] = t > 0.45 and fmod(t, 0.2) < 0.1
		return
	if living(m):
		# In between it and the houses, so the boot sends it into the harbour.
		var to: Vector3 = m.pos + Vector3(-0.35, 0.0, -1.4)
		var d: Vector3 = to - f.global_position
		d.y = 0.0
		h["look"] = m.pos
		h["move"] = Vector2(d.x, d.z).limit_length(1.0) if t > 0.75 else Vector2.ZERO
		var near: Vector3 = m.pos - f.global_position
		near.y = 0.0
		if near.length() < 1.9 and near.normalized().z > 0.62 and absf(angle_difference(g.cam.views[0].yaw, atan2(-near.x, -near.z))) < 0.35 and not _done.has("boot"):
			_done["boot"] = true
			print("BOOT at %.2f" % t)
			h["kick"] = true
		return
	h["move"] = Vector2.ZERO
	var o = nearest_up(g.swarm.mobs)
	if o != null and not _done.has("since"):
		_done["since"] = true
		_a["since"] = t
	if o != null and t > float(_a.get("since", t)) + 0.7:
		h["look"] = o.pos
		h["fire"] = t > float(_a["since"]) + 1.2

# ---- tall ----
# (All on the clear stretch of quay east of the pier: x 3 to 10, the houses at z 0, the
# coping from z 6, the lamps at x 0.7 and 11.3.)

# Hands over the edge of the quay, and then the rest of them, the harbour light behind.
func _setup_t_climb() -> void:
	indoors()
	post(0, 6.6, -3.0, Vector3(6.0, 0.0, 4.0))
func _direct_t_climb(t: float) -> void:
	# (The boil first, white over the edge; then hands on the coping.)
	if at(-3.4, t, "up"):
		rank(3, lot({"drowned": 16}), 3)
	var k := t / 3.4
	shoot(mix(at_quay(7.6, 2.3, 0.34), at_quay(7.4, 1.5, 0.42), k), mix(at_quay(6.4, 6.0, 1.0), at_quay(6.2, 6.4, 1.6), k), 60.0)

# Down the east slip to the water, and what's coming up it.
func _setup_tide() -> void:
	indoors()
	post(0, 15.0, -2.0, Vector3(15.0, 0.0, 6.0))
func _direct_tide(t: float) -> void:
	if at(-4.2, t, "up"):
		rank(4, lot({"drowned": 28, "bloated": 2, "smotherer": 2}), 7)
	# (From over the water beside it, no higher than they are.)
	var k := t / 5.0
	shoot(mix(Vector3(11.9, 0.75, 9.6), Vector3(11.7, 1.15, 7.6), k), mix(Vector3(15.6, 0.0, 15.6), Vector3(15.3, 0.8, 11.0), k), 46.0)
func _setup_t_tide() -> void:
	_setup_tide()
func _direct_t_tide(t: float) -> void:
	if at(-6.4, t, "up"):
		rank(4, lot({"drowned": 26, "bloated": 2, "smotherer": 2}), 7)
	# (From above the head of the slip: any lower and its lip hides all but their hats.)
	var k := t / 3.4
	shoot(mix(Vector3(15.4, 2.75, 6.4), Vector3(15.3, 2.5, 5.2), k), mix(Vector3(15.0, -0.1, 14.5), Vector3(15.0, 0.6, 11.5), k), 56.0)

# Over the edge of the quay, all along it.
func _setup_wall() -> void:
	indoors()
	post(0, 6.6, -3.0, Vector3(6.0, 0.0, 4.0))
func _direct_wall(t: float) -> void:
	if at(-3.7, t, "up"):
		rank(3, lot({"drowned": 20, "smotherer": 1}), 3)
	# (From the far side of the lamp post: it's as wide as three of them, close to.)
	var k := t / 5.0
	shoot(mix(at_quay(4.5, 4.7, 0.95), at_quay(4.2, 3.4, 1.2), k), mix(Vector3(9.4, 1.35, 6.9), Vector3(8.6, 1.9, 6.2), k), 54.0)

# The other pace: the same quay, and they're all running.
func _setup_frenzy() -> void:
	indoors()
	post(0, 0.6, 3.0, Vector3(9.0, 0.0, 3.4))
	g.pilot = _play
	g.fighters[0].bombs = 1
	column(lot({"drowned": 54, "squid": 5}), 15.0, 31.0, 1.5)
	column(lot({"drowned": 40, "squid": 4}), -14.0, -27.0, 1.5)
func _direct_frenzy(t: float) -> void:
	if at(-2.6, t, "walls"):
		rank(2, lot({"drowned": 7}), 1, 1.4)
		rank(3, lot({"drowned": 8}), 1, 1.4)
	if at(-1.9, t, "go"):
		let_go()
	if at(0.2, t, "slips"):
		rank(1, lot({"drowned": 14, "squid": 2}), 4, 1.4)
		rank(4, lot({"drowned": 14, "squid": 2}), 4, 1.4)
	if at(1.2, t, "again"):
		rank(2, lot({"drowned": 7}), 1, 1.4)
		rank(3, lot({"drowned": 8}), 1, 1.4)

# Both barrels, from beside the muzzle: the keeper on one side, what's coming on the other.
func _setup_t_gun() -> void:
	indoors()
	post(0, 8.8, 2.6, Vector3(3.0, 0.0, 2.8))
	_a["list"] = []
	for s in [[4.6, 2.3], [4.2, 3.6], [3.5, 1.4], [3.1, 2.7], [2.4, 3.7], [1.8, 1.8], [1.2, 2.9], [0.4, 2.1], [0.0, 3.5], [-1.0, 1.7], [-1.4, 2.9], [-2.4, 2.2]]:
		var m = bring("drowned", s[0], s[1])
		m.hp *= 1.9
		_a["list"].append(m)
func _direct_t_gun(t: float) -> void:
	if at(-1.0, t, "go"):
		let_go()
	var m = nearest_up(_a["list"])
	if m != null:
		point_at(0, m.pos)
	hands[0]["fire"] = t > 0.35 and m != null
	var k := t / 3.4
	shoot(mix(at_quay(9.9, 5.6, 0.85), at_quay(9.7, 5.2, 0.95), k), mix(at_quay(7.3, 2.6, 1.35), at_quay(7.0, 2.6, 1.3), k), 58.0)

# The chest kick: off the quay and into the harbour.
func _setup_t_kick() -> void:
	# (Down at the west end, where no boat lies: it's all open water they come down in.)
	_kick_at(-21.7, -1.0)
func _direct_t_kick(t: float) -> void:
	# (They give ground before the kick, and an upright picture's narrow: a wide lens, to
	# have room for both, and close, to be inside the lamp post.)
	_kicked(t, at_quay(-24.8, 3.3, 0.9), at_quay(-21.7, 3.75, 1.1), at_quay(-23.9, 5.0, 1.7), 75.0, 27.0)
# (For a screen that lies down: what they fly into is a boat lying there, and then the water.)
func _setup_kick() -> void:
	_kick_at(7.0, 1.0)
func _direct_kick(t: float) -> void:
	_kicked(t, at_quay(9.9, 2.5, 1.15), at_quay(7.1, 4.15, 1.15), at_quay(9.0, 4.7, 1.5), 44.0, 34.0)
# (Far enough off that they've to come to the boot: any nearer and it's their blow that
# lands first.)
func _kick_at(x: float, side: float) -> void:
	indoors()
	post(0, x, 2.9, Vector3(x, 0.0, 7.0))
	_a["m"] = bring("drowned", x + 0.3 * side, 6.0)
	_a["m2"] = bring("drowned", x - 0.7 * side, 6.1)
func _kicked(t: float, from: Vector3, first: Vector3, last: Vector3, wide: float, close: float) -> void:
	var m = _a["m"]
	if at(-0.4, t, "go"):
		let_go()
	# (Between the two of them, and as soon as the nearer's near enough: both go.)
	var here: Vector3 = g.fighters[0].global_position
	var far := INF
	var mid := Vector3.ZERO
	var n := 0
	for o in [m, _a["m2"]]:
		if living(o):
			mid += o.pos
			n += 1
			far = minf(far, Vector2(o.pos.x - here.x, o.pos.z - here.z).length())
	if n > 0:
		point_at(0, mid / float(n))
	if t > 0.25 and not _done.has("kick") and far < 1.95:
		_done["kick"] = true
		hands[0]["kick"] = true
	# (From the side, or the boot's behind their own coat; then round after it as it goes
	# out over the edge, moving up as it turns so that no lamp post comes across it.)
	var look: Vector3 = _a.get("look", first)
	if m.state == 6 and m.fly_t > 0.05:
		if not _a.has("away"):
			_a["away"] = t
			print("KICKED at %.2f" % t)
		look = look.lerp(m.arc, 0.28 if _tall() else 0.2)
	_a["look"] = look
	var since := t - float(_a.get("away", 99.0))
	shoot(mix(from, last, smoothstep(0.1, 0.9, since)), look, lerpf(wide, close, smoothstep(0.15, 0.8, since)))

# A petrol drum among them.
func _setup_t_drum() -> void:
	indoors()
	post(0, 0.0, 1.4, Vector3(7.0, 0.0, 3.2))
	var b = g.build
	b.place("barrel", b.cells_for("barrel", Vector3(7.2, 0.0, 3.4), false), false, 0)
	_a["drum"] = b.built[-1]
	for s in [[9.4, 2.8], [9.0, 4.2], [7.4, 4.8], [7.0, 2.2], [8.4, 1.8], [10.2, 3.6], [8.0, 5.3], [6.2, 4.0], [10.8, 2.4], [11.2, 4.4]]:
		bring("drowned", s[0], s[1])
func _direct_t_drum(t: float) -> void:
	if at(-0.7, t, "go"):
		let_go()
	if at(0.55, t, "bang") and g.build.built.has(_a["drum"]):
		g.build.destroy(_a["drum"])
	var k := t / 3.2
	shoot(mix(at_quay(2.7, 2.0, 0.8), at_quay(2.3, 1.9, 1.0), k), at_quay(7.2, 3.3, 2.3), 62.0)

# The harbour light brought down on a crowd of them, looking up the beam.
func _setup_t_light() -> void:
	indoors()
	post(0, 9.4, 1.0, Vector3(6.0, 0.0, 3.0))
	for i in 20:
		var m = bring("drowned", 5.9 + randf_range(-2.4, 2.4), 2.6 + randf_range(-0.8, 2.6))
		# (They take longer over it: there's more to look at.)
		m.hp *= randf_range(2.5, 6.0)
func _direct_t_light(t: float) -> void:
	if at(0.0, t, "go"):
		g.light.charge = 1.0
		hands[0]["light"] = true
	if at(1.7, t, "come"):
		let_go()
	point_at(0, mix(at_quay(2.0, 9.0), at_quay(5.9, 3.5), t / 0.9))
	var k := t / 4.4
	shoot(mix(at_quay(6.9, 0.35, 0.8), at_quay(6.5, 0.3, 1.0), k), at_quay(4.6, 6.0, 2.7), 64.0)

# The great crab through a barricade, from down on the stones in front of it.
func _setup_t_crab() -> void:
	indoors()
	post(0, -1.0, 2.8, Vector3(8.0, 0.0, 2.8))
	var b = g.build
	b.place("barricade", b.cells_for("barricade", Vector3(5.6, 0.0, 2.8), true), true, 0)
	b.built[-1].hp *= 0.22
	_a["m"] = bring("crab", 10.2, 2.8)
	_a["m"].hp *= 5.0
	for s in [[11.8, 1.3], [12.0, 4.4], [13.2, 2.4], [13.6, 3.8], [14.4, 1.6]]:
		bring("drowned", s[0], s[1])
func _direct_t_crab(t: float) -> void:
	if at(-2.2, t, "go"):
		let_go()
	var m = _a["m"]
	var p: Vector3 = m.pos if living(m) else _a.get("last", at_quay(5.0, 2.8))
	_a["last"] = p
	point_at(0, p)
	# (The camera gives ground in front of it, and doesn't look away.)
	var on: Vector3 = (_a.get("on", p) as Vector3).lerp(p, 0.14)
	_a["on"] = on
	shoot(at_quay(maxf(on.x - 4.3, -1.5), 3.3, 0.5), on + Vector3(0.0, 0.75, 0.0), 60.0)

# One of the seven, over a shoulder, on the way to the water. The camera goes backwards
# ahead of them.
func _setup_t_taken() -> void:
	indoors([1])
	post(0, 12.5, -0.2, Vector3(7.0, 0.0, 3.0))
	_a["m"] = bring("drowned", 6.8, 0.9)
	_a["m2"] = bring("drowned", 8.0, 0.7)
	_a["m3"] = bring("drowned", 5.4, 0.8)
func _direct_t_taken(t: float) -> void:
	var m = _a["m"]
	if at(-0.6, t, "grab"):
		g.folk.grab(1, m)
	if at(-0.5, t, "go"):
		let_go()
	var p: Vector3 = m.pos if m.pos.z < 5.6 else _a.get("last", m.pos)
	_a["last"] = p
	var on: Vector3 = _a.get("on", p)
	_a["on"] = on.lerp(p, 0.12)
	var c: Vector3 = _a["on"]
	# (From her own side of it, and ahead: who it is, and where she's going.)
	shoot(at_quay(c.x - 0.55, minf(c.z + 2.75, 6.9), 0.95), c + Vector3(-0.22, 1.28, 0.0), 62.0)

# ---- the page's cover, banner and icon ----

## A creature in one particular skin (each comes up in whichever of its kind's it likes).
func bring_as(model: String, kind: String, x: float, z: float) -> Object:
	for i in 60:
		var m = bring(kind, x, z)
		if String(m.body.get_meta("model")) == model:
			return m
		_still.pop_back()
		g.swarm.alive -= 1
		g.swarm._remove(m)
	return bring(kind, x, z)

# The cover: a keeper at the head of the pier, what's coming down it, and the light.
func _tall() -> bool:
	return root.size.y > root.size.x
func _setup_a_cover() -> void:
	indoors()
	post(0, -0.3 if _tall() else -0.55, 6.2, Vector3(0.0, 0.0, 14.0))
	_a["list"] = []
	for i in 30:
		var m = bring("drowned", 2.1 * sin(float(i) * 2.4), 8.4 + 0.42 * float(i))
		m.hp *= 5.0
		_a["list"].append(m)
	_a["list"].append(bring_as("drowned_b", "drowned", -0.7, 8.0))
	_a["list"][-1].hp *= 5.0
	# (Nothing lands a blow while the name's up: the keeper went red all over, behind it.)
	g.fighters[0]._mercy = 60.0
func _direct_a_cover(t: float) -> void:
	if at(-0.3, t, "go"):
		let_go()
	if at(0.0, t, "light"):
		g.light.charge = 1.0
		hands[0]["light"] = true
	point_at(0, at_quay(0.2, 13.0))
	hands[0]["fire"] = t > 0.5
	shoot(at_quay(0.4, 3.5, 1.2), at_quay(-0.1, 13.0, 3.55), 67.0 if _tall() else 46.0)

# The same, for the end of the tall film.
func _setup_t_end() -> void:
	_setup_a_cover()
func _direct_t_end(t: float) -> void:
	_direct_a_cover(t)

# The banner: the same night, from the other side of the keeper: the pier and the light to
# the right of them, and dark water to the left for the name.
func _setup_a_banner() -> void:
	_setup_a_cover()
	post(0, 2.3, 6.2, Vector3(0.0, 0.0, 14.0))
func _direct_a_banner(t: float) -> void:
	_direct_a_cover(t)
	var up: float = g.field.height(0.0, 3.0)
	shoot(Vector3(1.2, up + 1.15, 3.4), Vector3(4.5, up + 3.1, 13.0), 40.0)

# The icon: one of them close to, still in his sou'wester, the dark behind him.
func _setup_a_icon() -> void:
	indoors()
	post(0, -14.0, 1.0, Vector3(-5.0, 0.0, 4.0))
	_a["m"] = bring_as("drowned_b", "drowned", 6.0, 4.4)
	_a["m"].yaw = 0.0
	for l: Array in [[Vector3(7.3, 2.5, 3.0), Color(1.0, 0.80, 0.50), 2.6], [Vector3(4.7, 2.6, 5.6), Color(0.35, 0.75, 0.95), 6.0]]:
		var lamp := OmniLight3D.new()
		lamp.light_color = l[1]
		lamp.light_energy = l[2]
		lamp.omni_range = 4.0
		g.add_child(lamp)
		lamp.global_position = l[0]
func _direct_a_icon(_t: float) -> void:
	var m = _a["m"]
	var on := Vector3(-sin(m.yaw), 0.0, -cos(m.yaw))
	var head: Vector3 = m.pos + Vector3(0.0, 1.45, 0.0) + on * 0.12
	for sk: Skeleton3D in m.body.find_children("*", "Skeleton3D", true, false):
		var b := sk.find_bone("head")
		if b >= 0:
			head = sk.global_transform * sk.get_bone_global_pose(b).origin
	shoot(head + on * 1.02 + Vector3(on.z, 0.0, -on.x) * 0.24 + Vector3(0.0, -0.02, 0.0), head + Vector3(0.0, 0.07, 0.0), 31.0)
