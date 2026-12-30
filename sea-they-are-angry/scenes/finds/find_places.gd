class_name FindPlaces
extends RefCounted
## Where each of the finds (Finds) lies, and the hidden places some of them are in: the
## smugglers' hole at the end of the strand, the old oil store under the crag, the
## internees' tunnel, the hermit's cell on Gull Rock. Each place calls its own when it's
## built; what's on the sea is the Escape's (GhostBoat, Flotsam), and what's in Hold the
## Town's is here too.
##
## Every hidden place is hinted at where it can be seen: from overhead with the view
## turned, or on foot.

const CHALK := Color(0.78, 0.77, 0.72)
const OLD := Color(0.62, 0.56, 0.48)
const DEAL := Color(0.80, 0.70, 0.56)

# ---- Kirkhaven ----

static func town(main: Node3D) -> void:
	# The box Peter Main came home on, up against the net loft where he sits on it.
	Find.lay(main, "star_town", _on(33.35, -6.3), 1.45)
	# Tam's boat, where he put it down one day and was never seen to pick it up: on the
	# sill of a coal bunker behind his own office.
	var b := MeshKit.new()
	b.xf = Transform3D(Basis(Vector3.UP, 0.06), _on(-29.9, -7.35))
	b.bevelled("stone", Vector3(1.5, 0.62, 0.75), Vector3(0.0, 0.31, 0.0))
	b.timber("boards", Vector3(-0.8, 0.66, -0.2), Vector3(0.8, 0.66, -0.2), 0.42, 0.05, OLD)
	b.timber("boards", Vector3(-0.8, 0.665, 0.22), Vector3(0.8, 0.655, 0.22), 0.40, 0.05, OLD.darkened(0.12))
	b.finish(main)
	_solid(main, Vector3(1.6, 1.0, 0.85), _on(-29.9, -7.35) + Vector3(0.0, 0.5, 0.0), 0.06)
	Find.lay(main, "carved_town", _on(-29.8, -7.3) + Vector3(0.0, 0.69, 0.0), 0.5)
	# The Board's clock, that they took out and left lying on the seaward side.
	Find.lay(main, "kept_town", _on(-1.6, 28.9), -0.5)
	_smugglers_hole(main)

# ---- Hold the Town ----

## The fast game's four: walked onto, not asked for (nobody has a key to spare).
static func hold(game: Node3D) -> void:
	var store := KegStore.new()
	store.game = game
	store.position = Vector3(3.6, Terrain.height_at(3.6, -9.1) - 0.10, -8.1)
	store.rotation.y = PI
	game.add_child(store)
	# Dougie's tin, behind a stone in the pier's wall that anyone can lean on.
	var stone := LooseStone.new()
	stone.position = Vector3(-4.56, QuayWorks.cope_top(), 23.3)
	stone.rotation.y = PI * 0.5
	game.add_child(stone)
	# The hare, on the flat stone behind the kirk, and what the bairns left with it.
	var at := _on(-1.2, -35.95)
	var k := MeshKit.new()
	k.xf = Transform3D(Basis(Vector3.UP, 0.05), at)
	for x: float in [-0.52, 0.52]:
		k.bevelled("stone", Vector3(0.20, 0.44, 0.42), Vector3(x, 0.20, 0.0), Color(0.58, 0.58, 0.56), Basis.IDENTITY, 0.02)
	k.bevelled("dressed", Vector3(1.45, 0.11, 0.62), Vector3(0.0, 0.47, 0.0), Color(0.56, 0.57, 0.54), Basis(Vector3.BACK, 0.02), 0.025)
	var rng := RandomNumberGenerator.new()
	rng.seed = 43
	for i in 9:
		var p := Vector3(rng.randf_range(-0.62, 0.62), 0.535, rng.randf_range(-0.20, 0.20))
		if absf(p.x - 0.05) < 0.2:
			p.x += 0.32
		if i < 5:
			k.ball("dressed", Vector3.ONE * rng.randf_range(0.016, 0.030), p, [Color(0.9, 0.86, 0.76), Color(0.55, 0.62, 0.70), Color(0.86, 0.62, 0.50)][i % 3], 8, 5)
		else:
			k.cyl("tin", 0.018, 0.018, 0.006, p, Color(0.7, 0.6, 0.35).darkened(0.1 * float(i % 3)), 10)
	# (A jam jar, with what's left of some flowers in it.)
	k.cyl("glass", 0.035, 0.035, 0.10, Vector3(-0.42, 0.575, 0.04), Color(0.5, 0.6, 0.56), 12)
	for i in 5:
		var a := TAU * float(i) / 5.0
		k.rod("cloth", Vector3(-0.42, 0.56, 0.04), Vector3(-0.42 + cos(a) * 0.05, 0.72 + 0.02 * float(i % 3), 0.04 + sin(a) * 0.05), 0.003, Color(0.30, 0.32, 0.16), 5)
		k.ball("cloth", Vector3.ONE * 0.014, Vector3(-0.42 + cos(a) * 0.05, 0.725 + 0.02 * float(i % 3), 0.04 + sin(a) * 0.05), Color(0.52, 0.42, 0.24), 6, 4)
	k.finish(game)
	_touch(Find.lay(game, "carved_hold", at + Vector3(0.05, 0.535, 0.0), 0.6))
	# And the scissors, on the harbour light's doorstep, where the laddie put them down.
	_touch(Find.lay(game, "kept_hold", _on(1.75, 26.7) + Vector3(0.0, 0.02, 0.0), 0.9))

static func _touch(f: Find) -> void:
	if f != null:
		f.by_touch = true

# A stone in the pier's wall that was never mortared back. Whoever comes up to it leans on
# it, and out it comes, and what was behind it. Its own +Z is out of the wall.
class LooseStone extends Node3D:
	const NEAR := 1.25
	var find: Find
	var _stone := Node3D.new()
	var _out := false
	var _t := 0.0
	func _ready() -> void:
		name = "LooseStone"
		# The gap: dark, with a lip of the stones round it, so it goes in and isn't painted on.
		var lip := MeshKit.new()
		var c := Color(0.55, 0.55, 0.55)
		lip.bevelled("stone", Vector3(0.44, 0.045, 0.05), Vector3(0.0, 0.40 - 0.135, 0.012), c.lightened(0.15), Basis.IDENTITY, 0.012)
		lip.bevelled("stone", Vector3(0.05, 0.27, 0.05), Vector3(-0.215, 0.40, 0.010), c, Basis(Vector3.BACK, 0.03), 0.012)
		lip.bevelled("stone", Vector3(0.05, 0.26, 0.05), Vector3(0.215, 0.40, 0.010), c.darkened(0.1), Basis(Vector3.BACK, -0.04), 0.012)
		lip.bevelled("stone", Vector3(0.44, 0.04, 0.06), Vector3(0.0, 0.40 + 0.135, 0.014), c.darkened(0.25), Basis.IDENTITY, 0.012)
		lip.finish(self)
		var hole := QuadMesh.new()
		hole.size = Vector2(0.40, 0.25)
		var h := MeshInstance3D.new()
		h.mesh = hole
		h.material_override = HarbourProps.void_mat()
		h.position = Vector3(0.0, 0.40, 0.006)
		h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(h)
		add_child(_stone)
		_stone.position = Vector3(0.0, 0.40, 0.03)
		_stone.rotation = Vector3(0.03, 0.05, 0.045)
		var k := MeshKit.new()
		k.bevelled("dressed", Vector3(0.38, 0.225, 0.22), Vector3(0.0, 0.0, -0.05), Color(0.66, 0.64, 0.58), Basis.IDENTITY, 0.022)
		k.finish(_stone)
		find = Find.lay(self, "star_hold", Vector3(-0.10, 0.36, -0.08), 0.3)
		if find == null:
			# Somebody's been here already: it's lying where they left it.
			_out = true
			_t = 9.0
			_lie()
			return
		find.by_touch = true
		find.shut = true
		find.visible = false
	func _process(delta: float) -> void:
		if _out:
			if _t < 9.0:
				_t += delta
				_tumble()
			return
		for p in Find.people(get_tree()):
			if Geo.flat_dist(p.global_position, global_position) < NEAR:
				_out = true
				Audio.sfx("creak", global_position, -5.0, 0.1)
				find.visible = true
				return
	func _lie() -> void:
		_stone.position = Vector3(0.34, 0.11, 0.62)
		_stone.rotation = Vector3(0.10, 0.75, 0.0)
	func _tumble() -> void:
		# Out, over the edge, down on the flags; the tin comes after it.
		var k := clampf(_t / 0.55, 0.0, 1.0)
		var from := Vector3(0.0, 0.40, 0.03)
		var to := Vector3(0.34, 0.11, 0.62)
		_stone.position = from.lerp(to, k)
		_stone.position.y = 0.40 - 0.29 * k * k
		_stone.rotation = Vector3(0.03, 0.05, 0.045).lerp(Vector3(-PI * 2.0 + 0.10, 0.75, 0.0), k)
		var j := clampf((_t - 0.18) / 0.45, 0.0, 1.0)
		if is_instance_valid(find) and not find.taken:
			find.position = Vector3(-0.10, 0.36, -0.08).lerp(Vector3(-0.22, 0.0, 0.46), j)
			find.position.y = 0.36 * (1.0 - j * j) + 0.012
			find.rotation = Vector3(-TAU * j, 0.3 + 0.8 * j, 0.0)
		if _t > 0.55 and _t - get_process_delta_time() <= 0.55:
			Audio.sfx("thunk", global_position, 0.0, 0.1)
		if _t > 0.95:
			_t = 9.0
			_lie()
			if is_instance_valid(find):
				find.shut = false

static func _smugglers_hole(main: Node3D) -> void:
	var door_at := _on(38.35, 4.7)
	var r := HiddenRoom.new("smugglers")
	r.shapes = [["box", -2.9, 0.05, 1.7, 0.92], ["cap", 1.0, -0.1, 2.6, -0.5, 2.5], ["cap", 0.3, 1.1, 1.6, 1.4, 1.5]]
	r.tall = 2.75
	r.spring = 1.7
	r.drips = true
	r.pool = [3.6, -0.9, 1.12]
	r.in_at = Vector3(-3.5, 0.0, 0.08)
	r.in_yaw = -PI * 0.5
	r.out_at = _on(37.2, 4.7)
	r.out_yaw = PI * 0.5
	main.add_child(r)
	r.build(func(k: MeshKit) -> void:
		# Brandy, cradled along the back wall, and what it stood on.
		for i in 4:
			_cask(k, Transform3D(Basis(Vector3.UP, 0.10 * float(i % 2) - 0.05) * Basis(Vector3.RIGHT, PI * 0.5), Vector3(-0.35 + 0.72 * float(i), 0.40, -2.02 - 0.06 * float(i))), 0.33, 0.82, i)
		for i in 2:
			_cask(k, Transform3D(Basis(Vector3.UP, 0.06) * Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.02 + 0.72 * float(i), 0.98, -2.06)), 0.33, 0.82, 7 + i)
		k.timber("beam", Vector3(-0.8, 0.05, -1.75), Vector3(2.2, 0.05, -1.95), 0.12, 0.10, OLD)
		k.timber("beam", Vector3(-0.8, 0.05, -2.32), Vector3(2.2, 0.05, -2.45), 0.12, 0.10, OLD)
		_cask(k, Transform3D(Basis(Vector3.UP, 0.9), Vector3(-0.05, 0.41, 2.05)), 0.33, 0.82, 11)
		_cask(k, Transform3D(Basis(Vector3.UP, 2.1), Vector3(1.45, 0.41, 2.25)), 0.33, 0.82, 12)
		# A plank over two of them for a table: a candle, a mug, the ledger.
		k.timber("boards", Vector3(-0.55, 0.85, 2.05), Vector3(1.95, 0.85, 2.28), 0.42, 0.05, DEAL.darkened(0.25))
		_candle(k, Vector3(0.35, 0.875, 2.12), 0.13)
		_candle(k, Vector3(0.52, 0.875, 2.02), 0.06)
		k.cyl("iron", 0.045, 0.05, 0.10, Vector3(1.15, 0.925, 2.12), Color(0.34, 0.33, 0.31), 10)
		k.bevelled("cloth", Vector3(0.30, 0.035, 0.22), Vector3(0.80, 0.895, 2.16), Color(0.30, 0.22, 0.15), Basis(Vector3.UP, 0.25), 0.008)
		# Rope, thrown down in a coil.
		for i in 4:
			k.torus("rope", 0.24 - 0.012 * float(i), 0.028, Vector3(-0.75 + 0.02 * float(i), 0.03 + 0.05 * float(i), -1.15), Color(0.50, 0.42, 0.30), Basis(Vector3.RIGHT, 0.05 * float(i - 1)), 18, 5)
	)
	# Stones round the pool, and a few off the roof.
	var rk := RockKit.new()
	for i in 13:
		var a := TAU * float(i) / 13.0 + 0.2
		if cos(a - PI) > 0.55:
			continue
		rk.stone(Transform3D(Basis(Vector3.UP, a * 2.0), Vector3(3.6 + cos(a) * 1.36, 0.02, -0.9 + sin(a) * 1.30)), 300 + i, Vector3(0.62, 0.34 + 0.12 * float(i % 3), 0.5), Color(0.26, 0.25, 0.24), 0.0, -0.35)
	rk.stone(Transform3D(Basis(Vector3.UP, 0.4), Vector3(-1.25, 0.0, 0.85)), 331, Vector3(0.5, 0.3, 0.4), Color(0.28, 0.27, 0.26), 0.0)
	rk.build(r, "PoolStones").layers = HiddenRoom.LAYER
	r.block(Vector3(3.2, 1.4, 0.95), Vector3(0.75, 0.7, -2.15))
	r.block(Vector3(2.6, 1.0, 0.75), Vector3(0.7, 0.5, 2.18), -0.09)
	_dark_fleet(r)
	var chest := _chest(r, Vector3(2.75, 0.0, 1.35), -2.3, "smugglers_chest")
	chest.words = "[E] Open the sea-chest"
	chest.says = "Brandy. A hundred and thirty years old, and it burns like it."
	chest.what = {"bombs": 2, "shells": 4}
	r.block(Vector3(0.85, 0.7, 0.55), Vector3(2.75, 0.35, 1.35), -2.3)
	var f := Feeler.new()
	f.position = Vector3(2.72, 0.0, -0.75)
	f.rotation.y = PI - 0.25
	r.add_child(f)
	Find.lay(r, "bottle_town", Vector3(1.72, 0.875, 2.24), 0.7)
	r.daylight(Vector3(-4.56, 0.0, 0.05), Vector3(1.0, 0.0, 0.0), 2.1, 2.1)
	r.lamp(Vector3(3.2, 1.6, -0.6), Color(0.35, 0.62, 0.66), 1.25, 4.6)
	r.lamp(Vector3(1.2, 1.7, -0.7), Color(0.55, 0.72, 0.74), 0.55, 3.4)
	r.motes(Vector3(0.6, 1.1, 0.0), Vector3(6.0, 1.8, 4.0), 50)
	# Outside: a black hole between two stones, and somebody's boards over it.
	var o := RockKit.new()
	var g := _on(39.0, 4.7)
	for s: Array in [[39.7, 3.15, 1.9, 2.9, 1.5, 0.3], [39.55, 6.25, 1.7, 2.6, 1.6, 1.1], [40.4, 4.7, 2.4, 2.2, 3.4, 2.0], [39.95, 4.0, 1.7, 1.2, 1.7, 0.7], [39.9, 5.5, 1.6, 1.1, 1.6, 2.6], [39.0, 2.35, 0.9, 0.9, 0.9, 1.7], [38.9, 7.0, 0.8, 0.7, 0.8, 0.2]]:
		var top := 0.0
		if s[1] == 4.7:
			top = 1.95
		elif s[1] == 4.0 or s[1] == 5.5:
			top = 1.78
		o.stone(Transform3D(Basis(Vector3.UP, s[5]), Vector3(s[0], g.y + top + float(s[3]) * 0.12, s[1])), int(float(s[0]) * 97.0 + float(s[1]) * 31.0), Vector3(s[2], s[3], s[4]), Color(0.36, 0.34, 0.32), 0.35)
	o.build(main, "SmugglersHole")
	_void(main, g + Vector3(0.05, 0.85, 0.0), Vector3(-1.0, 0.0, 0.0), 2.4, 2.1)
	var boards := Node3D.new()
	boards.position = g + Vector3(-0.32, 0.0, 0.0)
	main.add_child(boards)
	for i in 5:
		var n := Node3D.new()
		boards.add_child(n)
		var k := MeshKit.new()
		var y := 0.22 + 0.34 * float(i)
		var lean := [0.05, -0.12, 0.03, 0.16, -0.06][i] as float
		k.timber("boards", Vector3(0.02 * float(i % 2), y - lean, -1.05), Vector3(0.02 * float(i % 2), y + lean, 1.05), 0.19, 0.03, OLD.darkened(0.08 * float(i % 3)), Vector3.LEFT)
		k.finish(n)
	var sign_n := Node3D.new()
	boards.add_child(sign_n)
	var sk := MeshKit.new()
	sk.bevelled("paint", Vector3(0.03, 0.34, 0.78), Vector3(-0.06, 1.12, 0.12), Color(0.66, 0.62, 0.52), Basis(Vector3.RIGHT, -0.09))
	sk.finish(sign_n)
	var words := HarbourProps.lettering("DANGER  FALLING ROCK", 0.70, 0.10, Color(0.42, 0.10, 0.07), false)
	words.position = Vector3(-0.08, 1.12, 0.12)
	words.rotation = Vector3(0.0, -PI * 0.5, 0.0)
	sign_n.add_child(words)
	_doors(main, r, door_at, Vector3(-4.7, 0.0, 0.1), "smugglers", boards, "[E] Pull the boards off", "[E] Go in")

# Forty boats chalked on a ship's hatch, and the ones that had no lamp struck out.
static func _dark_fleet(r: HiddenRoom) -> void:
	var n := Node3D.new()
	n.position = Vector3(2.9, 0.0, -2.62)
	n.rotation = Vector3(-0.20, -0.22, 0.0)
	r.add_child(n)
	var k := MeshKit.new()
	for i in 5:
		k.timber("boards", Vector3(-0.82, 0.14 + 0.235 * float(i), 0.0), Vector3(0.82, 0.14 + 0.235 * float(i), 0.0), 0.225, 0.045, OLD.darkened(0.30 + 0.05 * float(i % 2)), Vector3.BACK)
	for x: float in [-0.62, 0.62]:
		k.timber("beam", Vector3(x, 0.02, -0.05), Vector3(x, 1.24, -0.05), 0.09, 0.06, OLD.darkened(0.3), Vector3.BACK)
	var z := 0.026
	for i in 40:
		var at := Vector3(-0.70 + 0.155 * float(i % 10), 0.98 - 0.235 * float(i / 10), z)
		var j := 0.012 * sin(float(i) * 12.9)
		_stroke(k, at + Vector3(-0.045, j, 0.0), at + Vector3(0.045, -j, 0.0))
		_stroke(k, at + Vector3(0.0, 0.0, 0.0), at + Vector3(j, 0.11, 0.0))
		_stroke(k, at + Vector3(j, 0.105, 0.0), at + Vector3(0.045, 0.022, 0.0))
		# (Nine had a light.)
		if not [3, 8, 11, 17, 22, 25, 26, 34, 39].has(i):
			_stroke(k, at + Vector3(-0.06, -0.035 + j, 0.002), at + Vector3(0.06, 0.13 - j, 0.002), 0.010)
		else:
			k.box("paint", Vector3(0.016, 0.016, 0.003), at + Vector3(j, 0.135, 0.0), Color(1.0, 0.80, 0.34))
	k.finish(n)

static func _stroke(k: MeshKit, a: Vector3, b: Vector3, w: float = 0.0075) -> void:
	k.timber("paint", a, b, w, 0.002, CHALK, Vector3.BACK, 0.0)

# ---- things every hidden place has some of ----

static func _on(x: float, z: float) -> Vector3:
	return Vector3(x, Terrain.height_at(x, z), z)

static func _solid(parent: Node3D, size: Vector3, at: Vector3, yaw: float = 0.0) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	b.collision_mask = 0
	parent.add_child(b)
	Geo.box_shape(b, size, Vector3.ZERO)
	b.position = at
	b.rotation.y = yaw

## The way in and the way out of a room.
static func _doors(main: Node3D, r: HiddenRoom, at: Vector3, inside: Vector3, key: String, cover: Node3D, shut_words: String, in_words: String, sound: String = "post_snap") -> void:
	var a := RoomDoor.new()
	a.name = "Door_" + r.id
	a.room = r
	a.key = key
	a.cover = cover
	a.shut_words = shut_words
	a.in_words = in_words
	a.break_sound = sound
	a.position = at
	main.add_child(a)
	var b := RoomDoor.new()
	b.name = "WayOut_" + r.id
	b.room = r
	b.inside = true
	b.position = inside
	b.reach = 0.35
	r.add_child(b)

## Nothing but dark: what's behind a hole in the rock.
static func _void(parent: Node3D, at: Vector3, out: Vector3, w: float, h: float) -> void:
	var q := QuadMesh.new()
	q.size = Vector2(w, h)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = HarbourProps.void_mat()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = at
	mi.rotation.y = atan2(out.x, out.z)
	parent.add_child(mi)

static func _cask(k: MeshKit, xf: Transform3D, rad: float, h: float, seed_value: int) -> void:
	var was := k.xf
	k.xf = was * xf
	var c := OLD.darkened(0.22 + 0.14 * sin(float(seed_value) * 5.1))
	var prof := []
	for i in 7:
		var u := float(i) / 6.0
		prof.append(Vector2(rad * (0.80 + 0.20 * sin(PI * u)), (u - 0.5) * h))
	FindModels._turn(k, "boards", prof, c, 16)
	for s: float in [-1.0, 1.0]:
		k.cyl("boards", rad * 0.74, rad * 0.74, 0.02, Vector3(0.0, s * (h * 0.5 - 0.035), 0.0), c.darkened(0.12), 16)
		for q: float in [0.24, 0.42]:
			var u := 0.5 + s * q
			k.cyl("iron", rad * (0.805 + 0.20 * sin(PI * u)), rad * (0.805 + 0.20 * sin(PI * u)), 0.035, Vector3(0.0, (u - 0.5) * h, 0.0), Color(0.20, 0.16, 0.13), 16, Basis.IDENTITY, 0.0, TAU, false)
	k.xf = was

static func _candle(k: MeshKit, at: Vector3, h: float) -> void:
	k.cyl("cloth", 0.030, 0.016, 0.02, at + Vector3(0.0, 0.01, 0.0), Color(0.82, 0.78, 0.66), 9)
	k.cyl("cloth", 0.014, 0.013, h, at + Vector3(0.0, h * 0.5, 0.0), Color(0.86, 0.82, 0.70), 9)
	k.rod("rope", at + Vector3(0.0, h, 0.0), at + Vector3(0.004, h + 0.012, 0.0), 0.0015, Color(0.05, 0.05, 0.05), 4)

## A sea-chest with a lid that opens, once a run (Cache).
static func _chest(r: HiddenRoom, at: Vector3, yaw: float, key: String, paint: Color = Color(0.20, 0.27, 0.26)) -> Cache:
	var c := Cache.new()
	c.key = key
	c.position = at
	c.rotation.y = yaw
	var k := MeshKit.new()
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		k.timber("boards", Vector3(-0.36, 0.20, s * 0.20), Vector3(0.36, 0.20, s * 0.20), 0.38, 0.025, paint, Vector3.BACK)
		k.timber("boards", Vector3(s * 0.36, 0.20, -0.21), Vector3(s * 0.36, 0.20, 0.21), 0.38, 0.025, paint.darkened(0.1), Vector3.RIGHT)
	k.box("cloth", Vector3(0.70, 0.02, 0.38), Vector3(0.0, 0.10, 0.0), Color(0.10, 0.08, 0.07))
	for i in 3:
		k.cyl("iron", 0.034, 0.034, 0.20, Vector3(-0.2 + 0.2 * float(i), 0.21, 0.02 * float(i)), Color(0.10, 0.16, 0.10), 9)
		k.cyl("iron", 0.013, 0.013, 0.07, Vector3(-0.2 + 0.2 * float(i), 0.34, 0.02 * float(i)), Color(0.10, 0.16, 0.10), 8)
	k.box("iron", Vector3(0.05, 0.09, 0.012), Vector3(0.0, 0.31, 0.218), Color(0.35, 0.28, 0.16))
	k.finish(c)
	c.lid = Node3D.new()
	c.lid.position = Vector3(0.0, 0.40, -0.21)
	c.add_child(c.lid)
	var l := MeshKit.new()
	l.timber("boards", Vector3(-0.38, 0.015, 0.21), Vector3(0.38, 0.015, 0.21), 0.46, 0.035, paint.lightened(0.05))
	for x: float in [-0.24, 0.24]:
		l.box("iron", Vector3(0.04, 0.008, 0.46), Vector3(x, 0.036, 0.21), Color(0.20, 0.16, 0.13))
	l.finish(c.lid)
	r.add_child(c)
	for g in c.find_children("*", "GeometryInstance3D", true, false):
		(g as GeometryInstance3D).layers = HiddenRoom.LAYER
	return c

# ---- the rock ----

static func rock(main: Node3D) -> void:
	# Her name-board, in the wrack along the north shore.
	var at := _shore(Vector2(0.13, -1.0), 1.55)
	var k := MeshKit.new()
	_wrack(k, at + Vector3(0.0, 0.0, -0.2), 1.35, 150, 4)
	k.finish(main)
	Find.lay(main, "star_rock", at + Vector3(0.0, 0.05, 0.0), 0.35, Basis(Vector3.RIGHT, 0.06))
	# Giuseppe's gull, on a stone on the crag's top, behind the tower from the door.
	var o := RockKit.new()
	var g := _on(-0.5, -4.7)
	o.stone(Transform3D(Basis(Vector3.UP, 0.7), g + Vector3(0.0, 0.05, 0.0)), 771, Vector3(0.62, 0.50, 0.55), Color(0.44, 0.43, 0.40), 0.5)
	# A crack by the foot of the ladder, and the bottle down it.
	var c := _on(8.05, 1.35)
	o.stone(Transform3D(Basis(Vector3.UP, 0.3), c + Vector3(-0.42, 0.05, -0.18)), 772, Vector3(0.75, 0.85, 0.7), Color(0.40, 0.39, 0.37), 0.5)
	o.stone(Transform3D(Basis(Vector3.UP, 1.5), c + Vector3(0.36, 0.0, -0.30)), 773, Vector3(0.62, 0.55, 0.6), Color(0.42, 0.41, 0.38), 0.6)
	o.build(main, "FindStones")
	_solid(main, Vector3(1.3, 0.8, 0.55), c + Vector3(-0.05, 0.4, -0.3))
	Find.lay(main, "carved_rock", g + Vector3(0.0, 0.40, 0.0), 2.6)
	Find.lay(main, "bottle_rock", c + Vector3(0.02, 0.10, 0.10), 0.2, Basis(Vector3.BACK, 0.5))
	_oil_store(main)

# Cut into the back of the crag, when the light burned oil: an iron door nobody's opened
# since it was turned over to electricity.
static func _oil_store(main: Node3D) -> void:
	var a := deg_to_rad(290.0)
	var out := Vector3(cos(a), 0.0, sin(a))
	var foot := _on(out.x * 7.55, out.z * 7.55)
	var r := HiddenRoom.new("oilstore")
	r.rough = 0.0
	r.tall = 2.75
	r.spring = 1.75
	r.shapes = [["box", -3.7, 0.0, 1.2, 0.66], ["box", 0.2, 0.0, 2.9, 1.95]]
	r.wall_mat = HiddenRoom._coat("rubble", Color(2.4, 2.55, 2.8), 1.25)
	r.floor_mat = HiddenRoom._coat("dressed", Color(0.92, 0.92, 0.95), 1.5)
	r.ambient = Color(0.34, 0.36, 0.42)
	r.in_at = Vector3(-4.0, 0.0, 0.0)
	r.in_yaw = -PI * 0.5
	r.out_at = _on(out.x * 8.6, out.z * 8.6)
	r.out_yaw = atan2(-out.x, -out.z)
	main.add_child(r)
	r.build(func(k: MeshKit) -> void:
		# Stone shelves down the north side, the Board's cans along them.
		for y: float in [0.42, 1.18]:
			k.bevelled("dressed", Vector3(4.3, 0.09, 0.46), Vector3(0.55, y, -1.72), Color(0.62, 0.61, 0.58), Basis.IDENTITY, 0.015)
			for i in 4:
				k.bevelled("stone", Vector3(0.22, y - 0.05 if y < 1.0 else 0.67, 0.42), Vector3(-1.45 + 1.34 * float(i), (y - 0.05) * 0.5 if y < 1.0 else 0.80, -1.73), Color(0.62, 0.61, 0.58))
		for i in 13:
			if i == 5 or i == 6:
				continue
			var low := i % 3 != 1
			_can(k, Vector3(-1.32 + 0.31 * float(i), 0.465 if low else 1.225, -1.70 + 0.05 * float(i % 2)), 0.9 + 0.1 * float(i % 3), i)
		for i in 7:
			_can(k, Vector3(-1.20 + 0.52 * float(i), 1.225, -1.72), 0.85, 20 + i)
		# Casks on a stillage down the other, a copper pump in the last.
		k.timber("beam", Vector3(-2.3, 0.10, 1.12), Vector3(1.5, 0.10, 1.12), 0.14, 0.14, OLD.darkened(0.2))
		k.timber("beam", Vector3(-2.3, 0.10, 1.66), Vector3(1.5, 0.10, 1.66), 0.14, 0.14, OLD.darkened(0.2))
		for i in 4:
			_cask(k, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(-1.85 + 0.98 * float(i), 0.62, 1.40)), 0.45, 0.94, 40 + i)
		var pump := Vector3(1.09, 1.05, 1.32)
		k.rod("iron", pump, pump + Vector3(0.0, 0.55, 0.0), 0.028, Color(0.62, 0.36, 0.22), 10)
		k.rod("iron", pump + Vector3(0.0, 0.42, 0.0), pump + Vector3(0.0, 0.36, -0.34), 0.018, Color(0.62, 0.36, 0.22), 8)
		k.rod("iron", pump + Vector3(0.0, 0.36, -0.34), pump + Vector3(0.0, 0.24, -0.36), 0.018, Color(0.62, 0.36, 0.22), 8)
		k.rod("iron", pump + Vector3(0.0, 0.55, 0.0), pump + Vector3(0.26, 0.66, 0.0), 0.012, Color(0.20, 0.19, 0.18), 6)
		# The plinth at the end that the old lens stands on.
		k.bevelled("dressed", Vector3(0.72, 0.62, 1.0), Vector3(2.62, 0.31, -0.35), Color(0.55, 0.54, 0.52), Basis.IDENTITY, 0.03)
		# Buckets, and a broom.
		k.cyl("iron", 0.12, 0.16, 0.28, Vector3(2.55, 0.14, 0.75), Color(0.30, 0.31, 0.32), 14, Basis.IDENTITY, 0.0, TAU, false)
		k.torus("iron", 0.16, 0.008, Vector3(2.55, 0.28, 0.75), Color(0.38, 0.39, 0.40), Basis.IDENTITY, 16, 4)
		k.rod("beam", Vector3(2.92, 0.05, 1.20), Vector3(3.02, 1.45, 1.40), 0.014, OLD, 6)
	)
	r.block(Vector3(4.4, 1.6, 0.6), Vector3(0.55, 0.8, -1.72))
	r.block(Vector3(4.0, 1.2, 1.0), Vector3(-0.4, 0.6, 1.42))
	r.block(Vector3(0.8, 1.6, 1.1), Vector3(2.62, 0.8, -0.35))
	_keepers_board(r)
	var lens := OldLens.new()
	lens.position = Vector3(2.60, 0.62, -0.35)
	r.add_child(lens)
	var oil := Cache.new()
	oil.key = "oilstore_oil"
	oil.position = Vector3(1.09, 0.0, 0.72)
	oil.words = "[E] Work the pump"
	oil.says = "Eighty-year-old colza, and clear as the day it was put down."
	oil.what = {"oil": 3, "bio": 2}
	oil.sound = "refuel"
	r.add_child(oil)
	Find.lay(r, "kept_rock", Vector3(0.40, 0.465, -1.62), -0.4)
	r.daylight(Vector3(-4.86, 0.0, 0.0), Vector3(1.0, 0.0, 0.0), 1.5, 1.95)
	r.lamp(Vector3(-0.9, 1.7, -0.2), Color(1.0, 0.86, 0.66), 0.55, 4.6)
	r.motes(Vector3(0.0, 1.0, 0.0), Vector3(6.0, 1.7, 3.0), 70)
	# Outside: a door frame of the Board's own granite let into the rock.
	var k := MeshKit.new()
	var yaw := atan2(out.x, out.z)
	k.xf = Transform3D(Basis(Vector3.UP, yaw), foot)
	var gran := Color(0.70, 0.69, 0.66)
	for sx: float in [-1.0, 1.0]:
		for i in 4:
			k.bevelled("dressed", Vector3(0.34 + 0.10 * float(i % 2), 0.47, 1.30), Vector3(sx * (0.68 + 0.05 * float(i % 2)), 0.20 + 0.475 * float(i), -0.60), gran.darkened(0.06 * float((i * 5) % 3)), Basis.IDENTITY, 0.03)
	k.bevelled("dressed", Vector3(2.05, 0.36, 1.35), Vector3(0.0, 2.06, -0.58), gran, Basis.IDENTITY, 0.035)
	k.bevelled("dressed", Vector3(1.30, 0.14, 0.62), Vector3(0.0, 0.0, 0.02), gran.darkened(0.12), Basis.IDENTITY, 0.03)
	k.finish(main)
	var date := HarbourProps.lettering("1862", 0.52, 0.16, Color(0.16, 0.15, 0.14), true)
	main.add_child(date)
	date.transform = Transform3D(Basis(Vector3.UP, yaw), foot + Basis(Vector3.UP, yaw) * Vector3(0.0, 2.06, 0.105))
	_void(main, foot + out * -0.62 + Vector3(0.0, 0.95, 0.0), out, 1.05, 1.95)
	for sx: float in [-1.0, 1.0]:
		_solid(main, Vector3(0.46, 2.4, 1.3), foot + Basis(Vector3.UP, yaw) * Vector3(sx * 0.72, 1.2, -0.60), yaw)
	var door := Node3D.new()
	door.position = foot
	door.rotation.y = yaw
	main.add_child(door)
	var leaf := IronDoor.new()
	leaf.key = "oilstore"
	leaf.position = Vector3(-0.50, 0.08, -0.10)
	door.add_child(leaf)
	var d := MeshKit.new()
	# Red lead, gone pink with the weather, and rust running down from every bolt.
	var lead := Color(0.50, 0.21, 0.16)
	for i in 4:
		d.bevelled("paint", Vector3(0.246, 1.80, 0.045), Vector3(0.125 + 0.25 * float(i), 0.90, 0.0), lead.darkened(0.05 * float((i * 3) % 4)), Basis.IDENTITY, 0.006)
	for y: float in [0.28, 0.90, 1.52]:
		d.bevelled("iron", Vector3(0.96, 0.10, 0.022), Vector3(0.50, y, 0.034), Color(0.26, 0.20, 0.18), Basis.IDENTITY, 0.004)
		for i in 7:
			var x := 0.10 + 0.133 * float(i)
			d.ball("iron", Vector3(0.017, 0.017, 0.012), Vector3(x, y, 0.046), Color(0.42, 0.33, 0.28), 8, 4)
			var l := 0.10 + 0.16 * RockKit._h(i, int(y * 100.0))
			d.box("paint", Vector3(0.012 + 0.010 * RockKit._h(i, 3), l, 0.002), Vector3(x, y - 0.05 - l * 0.5, 0.0238), Color(0.30, 0.13, 0.06))
	d.torus("iron", 0.065, 0.013, Vector3(0.86, 0.84, 0.065), Color(0.30, 0.27, 0.25), Basis(Vector3.RIGHT, PI * 0.5), 16, 6)
	d.bevelled("iron", Vector3(0.10, 0.16, 0.02), Vector3(0.86, 0.90, 0.036), Color(0.22, 0.18, 0.17), Basis.IDENTITY, 0.004)
	d.finish(leaf)
	_doors(main, r, foot + out * 0.25, Vector3(-4.75, 0.0, 0.0), "oilstore", null, "[E] Put a shoulder to the door", "[E] Go in", "door_slam")

# The names of everybody who ever had charge of the light, painted up in gold.
static func _keepers_board(r: HiddenRoom) -> void:
	var n := Node3D.new()
	n.position = Vector3(-2.15, 0.0, -1.86)
	r.add_child(n)
	var k := MeshKit.new()
	k.bevelled("paint", Vector3(0.88, 1.06, 0.03), Vector3(0.0, 0.62, 0.0), Color(0.035, 0.065, 0.055), Basis.IDENTITY, 0.008)
	k.finish(n)
	var rows := ["KEEPERS OF THIS LIGHT", "1862  R. LAMONT", "1880  D. ROSS", "1897  A. MAIN", "1920  J. BAIN", "1938  W. SPENCE", "1959  H. TODD", "1978", "KEEP IT"]
	for i in rows.size():
		var big := i == 0 or i == rows.size() - 1
		var l := HarbourProps.lettering(rows[i], 0.74 if i == 0 else (0.30 if big else (0.16 if i == 7 else 0.54)), 0.075 if big else 0.085, Color(0.80, 0.63, 0.27), true)
		l.position = Vector3(0.0 if big else (-0.06 if i != 7 else -0.25), 1.07 - 0.112 * float(i), 0.017)
		n.add_child(l)

static func _can(k: MeshKit, at: Vector3, s: float, seed_value: int) -> void:
	var col := [Color(0.22, 0.30, 0.24), Color(0.44, 0.17, 0.12), Color(0.36, 0.35, 0.33)][seed_value % 3] as Color
	k.cyl("iron", 0.105 * s, 0.105 * s, 0.24 * s, at + Vector3(0.0, 0.12 * s, 0.0), col, 14)
	k.cyl("iron", 0.105 * s, 0.035 * s, 0.05 * s, at + Vector3(0.0, 0.265 * s, 0.0), col.lightened(0.06), 14, Basis.IDENTITY, 0.0, TAU, false)
	k.cyl("iron", 0.030 * s, 0.030 * s, 0.04 * s, at + Vector3(0.0, 0.305 * s, 0.0), Color(0.55, 0.42, 0.20), 10)
	k.torus("iron", 0.106 * s, 0.005, at + Vector3(0.0, 0.03, 0.0), col.lightened(0.12), Basis.IDENTITY, 14, 4)

# An iron door that's opened once, the wrong way for its hinges.
class IronDoor extends Node3D:
	var key := ""
	func _ready() -> void:
		add_to_group("secrets")
	func _process(_d: float) -> void:
		if Run.secrets.has(key) and rotation.y == 0.0:
			rotation.y = 1.9
	func on_secret(k: String) -> void:
		if k != key:
			return
		rotation.y = 0.001
		var tw := create_tween()
		tw.tween_property(self, "rotation:y", 0.35, 0.18).set_ease(Tween.EASE_OUT)
		tw.tween_interval(0.12)
		tw.tween_property(self, "rotation:y", 1.9, 0.9).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)

# What was in the tower before the lamp there is now: rings of cut glass in a brass cage,
# on a table that still turns if there's a light by it. A keeper's lantern is a light.
class OldLens extends Node3D:
	const BARS := 5
	var _turn := Node3D.new()
	var _bars: Array[SpotLight3D] = []
	var _k := 0.0
	func _ready() -> void:
		add_child(_turn)
		var k := MeshKit.new()
		var brass := Color(0.62, 0.45, 0.20)
		k.cyl("iron", 0.30, 0.30, 0.05, Vector3(0.0, 0.025, 0.0), brass.darkened(0.3), 24)
		k.cyl("iron", 0.26, 0.26, 0.03, Vector3(0.0, 0.98, 0.0), brass, 24)
		for i in 6:
			var a := TAU * float(i) / 6.0
			k.rod("iron", Vector3(cos(a) * 0.27, 0.05, sin(a) * 0.27), Vector3(cos(a) * 0.25, 0.98, sin(a) * 0.25), 0.011, brass, 6)
		k.finish(_turn)
		# Prisms above and below, leaning in to the ends; a bull's-eye belt at the middle.
		var g := MeshKit.new()
		var glass := Color(0.62, 0.86, 0.82)
		g.cyl("glass", 0.225, 0.262, 0.07, Vector3(0.0, 0.455, 0.0), glass, 32)
		g.cyl("glass", 0.262, 0.225, 0.07, Vector3(0.0, 0.565, 0.0), glass, 32)
		k = MeshKit.new()
		for i in 5:
			for s: float in [-1.0, 1.0]:
				var y := 0.51 + s * (0.135 + 0.068 * float(i))
				var rad := 0.245 - 0.022 * float(i) - 0.004 * float(i * i)
				g.cyl("glass", rad if s < 0.0 else rad + 0.012, rad + 0.012 if s < 0.0 else rad, 0.018, Vector3(0.0, y - s * 0.014, 0.0), glass, 32)
				g.cyl("rib", rad - 0.045 if s < 0.0 else rad, rad if s < 0.0 else rad - 0.045, 0.030, Vector3(0.0, y + s * 0.010, 0.0), glass, 32)
				k.torus("iron", rad - 0.02, 0.005, Vector3(0.0, y + s * 0.030, 0.0), brass, Basis.IDENTITY, 28, 4)
		k.finish(_turn)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.55, 0.80, 0.76, 0.55)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = 0.03
		m.metallic_specular = 1.0
		m.rim_enabled = true
		m.rim = 0.9
		m.emission_enabled = true
		m.emission = Color(0.35, 0.55, 0.50)
		m.emission_energy_multiplier = 0.12
		var rib := m.duplicate() as StandardMaterial3D
		rib.albedo_color = Color(0.86, 0.96, 0.93, 0.80)
		rib.emission_energy_multiplier = 0.35
		g.finish(_turn, {"glass": m, "rib": rib}, false)
		for i in BARS:
			var s := SpotLight3D.new()
			s.position = Vector3(0.0, 0.42, 0.0)
			s.rotation = Vector3(0.10, TAU * float(i) / float(BARS), 0.0)
			s.spot_range = 7.0
			s.spot_angle = 9.0 + 3.0 * float(i % 2)
			s.spot_angle_attenuation = 0.7
			s.spot_attenuation = 0.6
			s.light_color = [Color(1.0, 0.78, 0.46), Color(1.0, 0.90, 0.68), Color(0.80, 0.95, 0.90)][i % 3]
			s.light_energy = 0.0
			_turn.add_child(s)
			_bars.append(s)
		for x in find_children("*", "GeometryInstance3D", true, false):
			(x as GeometryInstance3D).layers = HiddenRoom.LAYER
	func _process(delta: float) -> void:
		var near := INF
		for p in get_tree().get_nodes_in_group("player"):
			if p is Node3D:
				near = minf(near, p.global_position.distance_to(global_position))
		_k = move_toward(_k, clampf(inverse_lerp(6.5, 1.8, near), 0.0, 1.0), delta * 0.8)
		_turn.rotation.y += delta * (0.10 + 0.34 * _k) if _k > 0.0 else 0.0
		for s in _bars:
			s.light_energy = 5.5 * _k
			s.visible = _k > 0.01

# ---- the holm ----

static func camp(main: Node3D, c: Node3D) -> void:
	# The spoke, on the shore outside the wire.
	var at := _on(67.1, 3.1)
	var k := MeshKit.new()
	_wrack(k, at + Vector3(0.2, 0.0, 0.3), 1.2, 110, 9)
	k.finish(main)
	Find.lay(main, "star_camp", at + Vector3(0.0, 0.05, 0.0), 0.9, Basis(Vector3.RIGHT, PI * 0.5 - 0.08))
	# Herr Brandt's knight, on the board where it stood, on the mess table.
	var mess := c.get_node_or_null("Mess") as Node3D
	if mess != null:
		var b := MeshKit.new()
		for i in 64:
			var q := Vector2(float(i % 8) - 3.5, float(i / 8) - 3.5) * 0.054
			b.box("paint", Vector3(0.053, 0.004, 0.053), Vector3(0.53 + q.x, 0.797, 0.01 + q.y), Color(0.70, 0.62, 0.46) if (i + i / 8) % 2 == 0 else Color(0.16, 0.11, 0.08))
		b.finish(mess)
		Find.lay(mess, "kept_camp", Vector3(0.53 + 0.027, 0.80, 0.01 - 0.081), 0.4)
	# The letter, up the tower that looks at the light.
	var towers: Array = c.get("towers")
	var best: Node3D = null
	for t in towers:
		if best == null or (t as Node3D).global_position.length() < best.global_position.length():
			best = t
	if best != null:
		Find.lay(best, "bottle_camp", Vector3(-0.95, Camp.TOWER_DECK + 0.09, -0.72), 0.8)
	var quarters := c.get_node_or_null("Quarters") as Node3D
	if quarters != null:
		_tunnel(main, quarters)

# Under a bunk in the quarters: the boards lift. Forty feet of somebody's winter.
static func _tunnel(main: Node3D, hut: Node3D) -> void:
	var r := HiddenRoom.new("tunnel")
	r.shapes = [["cap", -4.6, 0.3, -3.0, 0.2, 0.70], ["cap", -3.0, 0.2, -0.9, -0.35, 0.68], ["cap", -0.9, -0.35, 0.9, 0.0, 0.70], ["cap", 2.4, 0.0, 3.5, 0.1, 1.75]]
	r.tall = 2.75
	r.spring = 1.95
	r.rough = 0.75
	r.wall_mat = HiddenRoom._coat("dirt", Color(1.9, 2.7, 4.4), 1.5)
	r.floor_mat = HiddenRoom._coat("dirt", Color(1.5, 2.1, 3.4), 1.2)
	r.ambient = Color(0.40, 0.36, 0.33)
	r.in_at = Vector3(-4.3, 0.0, 0.25)
	r.in_yaw = -PI * 0.5
	var lid_at := Vector3(-0.3, 0.0, 0.92)
	main.add_child(r)
	r.out_at = hut.to_global(Vector3(-0.3, 0.14, 0.25))
	r.out_yaw = 0.0
	# (What's over their heads isn't drawn from above.)
	var over := MeshKit.new()
	r.build(func(k: MeshKit) -> void:
		# Pit props and a lid of bunk boards every pace, and wire along them for a light.
		var line := [Vector2(-3.9, 0.25), Vector2(-2.9, 0.18), Vector2(-1.9, -0.10), Vector2(-0.9, -0.35), Vector2(0.15, -0.14)]
		for i in line.size():
			var p: Vector2 = line[i]
			var wood := OLD.darkened(0.10 + 0.08 * float(i % 3))
			for s: float in [-1.0, 1.0]:
				k.timber("beam", Vector3(p.x, -0.05, p.y + s * 0.62), Vector3(p.x + 0.02 * s, 2.06, p.y + s * 0.56), 0.10, 0.10, wood)
			over.timber("beam", Vector3(p.x, 2.10, p.y - 0.70), Vector3(p.x, 2.10, p.y + 0.70), 0.12, 0.09, wood.darkened(0.1))
			for j in 3:
				over.timber("boards", Vector3(p.x - 0.42 + 0.02 * float(j), 2.17, p.y - 0.45 + 0.42 * float(j)), Vector3(p.x + 0.50, 2.17, p.y - 0.43 + 0.42 * float(j)), 0.17, 0.02, OLD.darkened(0.2))
		# The boat they never got to use: a canoe of bed slats and hospital sheets.
		_canvas_boat(k, Transform3D(Basis(Vector3.UP, 0.14), Vector3(2.9, 0.20, 0.95)))
		# The ledge, a candle burnt right down before it, and the wax run over the edge.
		k.timber("boards", Vector3(2.15, 0.60, -1.52), Vector3(3.55, 0.60, -1.50), 0.36, 0.05, OLD.darkened(0.15))
		for x: float in [2.35, 3.35]:
			k.timber("beam", Vector3(x, 0.0, -1.54), Vector3(x, 0.58, -1.54), 0.09, 0.09, OLD.darkened(0.3))
		_candle(k, Vector3(2.62, 0.625, -1.40), 0.03)
		_candle(k, Vector3(3.08, 0.625, -1.40), 0.018)
		for i in 5:
			k.rod("cloth", Vector3(2.60 + 0.012 * float(i), 0.625, -1.335), Vector3(2.60 + 0.012 * float(i), 0.52 - 0.02 * float(i % 3), -1.328), 0.006, Color(0.86, 0.82, 0.70), 5, 0.002)
		# A bedside of a room: a crate, a mug, a blanket on the ground.
		k.bevelled("boards", Vector3(0.42, 0.34, 0.34), Vector3(4.55, 0.17, -0.75), OLD, Basis(Vector3.UP, 0.3), 0.01)
		k.cyl("paint", 0.042, 0.046, 0.09, Vector3(4.50, 0.385, -0.72), Color(0.80, 0.80, 0.76), 12)
		k.bevelled("cloth", Vector3(0.9, 0.05, 0.62), Vector3(1.55, 0.03, -0.85), Color(0.33, 0.32, 0.27), Basis(Vector3.UP, -0.35), 0.02)
	)
	r.overhead(over)
	r.block(Vector3(2.9, 0.8, 0.75), Vector3(2.9, 0.4, 0.98), 0.14)
	r.block(Vector3(1.5, 1.0, 0.35), Vector3(2.85, 0.5, -1.55))
	_charcoal(r)
	var tin := _chest(r, Vector3(4.15, 0.0, 0.0), -PI * 0.5, "tunnel_tin", Color(0.44, 0.12, 0.10))
	tin.words = "[E] Open the Red Cross box"
	tin.says = "Milk powder, tinned plum pudding, and a map of the coast drawn on a pillowcase."
	tin.what = {"food": 4, "scrap": 3}
	r.block(Vector3(0.5, 0.7, 0.85), Vector3(4.15, 0.35, 0.0))
	Find.lay(r, "carved_camp", Vector3(2.85, 0.625, -1.53), 0.0)
	r.lamp(Vector3(-4.7, 1.6, 0.3), Color(1.0, 0.86, 0.66), 0.9, 3.4)
	r.lamp(Vector3(2.85, 1.05, -1.05), Color(1.0, 0.62, 0.30), 0.55, 2.8, 0.18)
	r.motes(Vector3(1.0, 0.9, 0.0), Vector3(8.0, 1.4, 2.4), 60)
	var t := Tremor.new()
	t.position = Vector3(2.9, 0.0, 0.0)
	r.add_child(t)
	# In the hut: a hatch of floorboards at the bunk's side, and a hole when it's up.
	var floor_y := 0.045
	var hole := MeshKit.new()
	var ring := OLD.darkened(0.2)
	for s: float in [-1.0, 1.0]:
		hole.timber("beam", lid_at + Vector3(s * 0.40, floor_y, -0.36), lid_at + Vector3(s * 0.40, floor_y, 0.36), 0.06, 0.05, ring)
		hole.timber("beam", lid_at + Vector3(-0.40, floor_y, s * 0.36), lid_at + Vector3(0.40, floor_y, s * 0.36), 0.06, 0.05, ring)
	for s: float in [-1.0, 1.0]:
		hole.rod("beam", lid_at + Vector3(s * 0.17, -0.3, -0.20), lid_at + Vector3(s * 0.17, 0.30, -0.28), 0.022, OLD, 6)
	hole.rod("beam", lid_at + Vector3(-0.17, 0.16, -0.26), lid_at + Vector3(0.17, 0.16, -0.26), 0.016, OLD, 6)
	hole.finish(hut)
	var dark := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(0.78, 0.70)
	dark.mesh = pm
	dark.material_override = HarbourProps.void_mat()
	dark.position = lid_at + Vector3(0.0, floor_y + 0.006, 0.0)
	dark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hut.add_child(dark)
	var lid := HatchLid.new()
	lid.key = "tunnel"
	lid.position = lid_at + Vector3(0.0, floor_y + 0.03, 0.38)
	hut.add_child(lid)
	var lk := MeshKit.new()
	for i in 5:
		lk.timber("boards", Vector3(-0.42, 0.012, -0.075 - 0.152 * float(i)), Vector3(0.42, 0.012, -0.075 - 0.152 * float(i)), 0.146, 0.024, DEAL.darkened(0.32 + 0.05 * float(i % 2)))
	lk.torus("rope", 0.055, 0.010, Vector3(0.0, 0.034, -0.62), Color(0.55, 0.47, 0.34), Basis(Vector3.RIGHT, 0.2), 12, 5)
	lk.finish(lid)
	_doors(main, r, hut.to_global(lid_at), Vector3(-5.0, 0.0, 0.3), "tunnel", null, "[E] Lift the loose boards", "[E] Down the hole", "door_creak")
	for n in main.get_children():
		if n is RoomDoor and n.room == r:
			(n as RoomDoor).reach = 0.5
			(n as RoomDoor).in_words = "[E] Climb down"
			(n as RoomDoor).hollow = true
	for n in r.get_children():
		if n is RoomDoor:
			(n as RoomDoor).out_words = "[E] Climb back up"

class HatchLid extends Node3D:
	var key := ""
	func _ready() -> void:
		add_to_group("secrets")
	func _process(_d: float) -> void:
		if Run.secrets.has(key) and rotation.x == 0.0:
			rotation.x = 1.75
	func on_secret(k: String) -> void:
		if k == key:
			rotation.x = 0.001
			create_tween().tween_property(self, "rotation:x", 1.75, 0.7).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)

static func _canvas_boat(k: MeshKit, xf: Transform3D) -> void:
	var was := k.xf
	k.xf = xf
	var sheet := Color(0.60, 0.57, 0.49)
	var n := 12
	var girth := 7
	var pts := []
	for i in n + 1:
		var u := float(i) / float(n) * 2.0 - 1.0
		var w := 0.36 * pow(maxf(0.0, 1.0 - u * u), 0.62) + 0.006
		var ring := []
		for j in girth:
			var a := PI * float(j) / float(girth - 1)
			ring.append(Vector3(u * 1.42, 0.30 - sin(a) * (0.26 - 0.10 * u * u) + 0.05 * u * u, -cos(a) * w))
		pts.append(ring)
	for i in n:
		for j in girth - 1:
			var c := sheet.darkened(0.06 * float((i + j) % 2))
			k.quad("cloth", pts[i][j], pts[i + 1][j], pts[i + 1][j + 1], pts[i][j + 1], c)
			k.quad("cloth", pts[i][j + 1], pts[i + 1][j + 1], pts[i + 1][j], pts[i][j], c.darkened(0.25))
	for s: int in [0, girth - 1]:
		for i in n:
			k.rod("beam", pts[i][s], pts[i + 1][s], 0.016, OLD, 6)
	for i in [3, 5, 7, 9]:
		k.timber("beam", pts[i][0], pts[i][girth - 1], 0.06, 0.018, OLD.darkened(0.1))
	k.timber("boards", Vector3(-0.9, 0.36, 0.06), Vector3(0.75, 0.38, 0.12), 0.05, 0.02, DEAL)
	k.xf = was

# Drawn on a table top in burnt stick: a round head, two eyes, and arms and arms.
static func _charcoal(r: HiddenRoom) -> void:
	var n := Node3D.new()
	n.position = Vector3(1.15, 0.0, -1.18)
	n.rotation = Vector3(-0.16, 0.62, 0.0)
	r.add_child(n)
	var k := MeshKit.new()
	for i in 4:
		k.timber("boards", Vector3(-0.52, 0.16 + 0.225 * float(i), 0.0), Vector3(0.52, 0.16 + 0.225 * float(i), 0.0), 0.22, 0.03, DEAL.darkened(0.05 * float(i % 2)), Vector3.BACK)
	var black := Color(0.03, 0.03, 0.03)
	var c := Vector3(0.0, 0.66, 0.018)
	for i in 18:
		var a0 := TAU * float(i) / 18.0
		var a1 := TAU * float(i + 1) / 18.0
		k.timber("paint", c + Vector3(cos(a0) * 0.17, sin(a0) * 0.20, 0.0), c + Vector3(cos(a1) * 0.17, sin(a1) * 0.20, 0.0), 0.014, 0.002, black, Vector3.BACK, 0.0)
	for s: float in [-1.0, 1.0]:
		k.ball("paint", Vector3(0.034, 0.034, 0.002), c + Vector3(s * 0.07, -0.05, 0.001), black, 12, 4)
		k.ball("paint", Vector3(0.012, 0.012, 0.002), c + Vector3(s * 0.07, -0.05, 0.002), Color(0.85, 0.80, 0.68), 8, 4)
	for i in 9:
		var a := PI * (1.04 + 0.92 * float(i) / 8.0)
		var p := c + Vector3(cos(a) * 0.16, sin(a) * 0.17, 0.0)
		for j in 7:
			var u := float(j) / 6.0
			var bend := a + sin(u * 4.0 + float(i) * 1.7) * 0.85
			var q := p + Vector3(cos(bend), sin(bend), 0.0) * 0.058
			q.x = clampf(q.x, -0.49, 0.49)
			q.y = clampf(q.y, 0.07, 0.94)
			k.timber("paint", p, q, 0.016 * (1.0 - 0.7 * u), 0.002, black, Vector3.BACK, 0.0)
			p = q
	# And the holm under it, to size, with the huts on.
	k.timber("paint", Vector3(-0.20, 0.10, 0.018), Vector3(0.20, 0.10, 0.018), 0.010, 0.002, black, Vector3.BACK, 0.0)
	for x: float in [-0.10, 0.02]:
		k.box("paint", Vector3(0.05, 0.022, 0.002), Vector3(x, 0.115, 0.018), black)
	k.finish(n)

# Something goes by, under the holm, once: the props tick, earth comes down off the
# boards, and the light shakes. It takes its time.
class Tremor extends Node3D:
	var _wait := 5.0
	var _t := -1.0
	var _dust: CPUParticles3D
	func _ready() -> void:
		_dust = CPUParticles3D.new()
		_dust.emitting = false
		_dust.amount = 90
		_dust.lifetime = 1.5
		_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		_dust.emission_box_extents = Vector3(1.9, 0.05, 1.3)
		_dust.direction = Vector3.DOWN
		_dust.spread = 12.0
		_dust.gravity = Vector3(0.0, -2.6, 0.0)
		_dust.initial_velocity_min = 0.1
		_dust.initial_velocity_max = 0.6
		_dust.scale_amount_min = 0.5
		_dust.scale_amount_max = 1.6
		var b := SphereMesh.new()
		b.radius = 0.010
		b.height = 0.020
		b.radial_segments = 5
		b.rings = 3
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.36, 0.28, 0.20)
		m.roughness = 1.0
		b.material = m
		_dust.mesh = b
		_dust.position = Vector3(0.0, 2.6, 0.0)
		add_child(_dust)
	func _process(delta: float) -> void:
		var room := get_parent() as HiddenRoom
		var here: Node3D = null
		for p in get_tree().get_nodes_in_group("player"):
			if p is Node3D and HiddenRoom.holding(p.global_position) == room and room.to_local(p.global_position).x > 0.9:
				here = p
		if _t < 0.0:
			if here == null or _wait <= 0.0:
				return
			_wait -= delta
			if _wait <= 0.0:
				_t = 0.0
				Audio.ambient_sfx("far_moan", global_position, 8.0, 0.02)
				Audio.ambient_sfx("rope_creak", global_position, 6.0, 0.1)
			return
		_t += delta
		_dust.emitting = _t > 0.9 and _t < 4.2
		if _t > 0.6 and _t < 4.6:
			if fmod(_t, 0.12) < delta:
				Feel.shake(0.05 * sin(clampf((_t - 0.6) / 4.0, 0.0, 1.0) * PI))
		if _t > 7.0:
			set_process(false)

# ---- Gull Rock ----

static func gull(main: Node3D, nests: Array) -> void:
	# The masthead lamp, in among the nests: by the one with the most of the others round it.
	var best := Vector3.INF
	var score := INF
	for n: Vector3 in nests:
		var s := 0.0
		for m: Vector3 in nests:
			s += Geo.flat_dist(n, m)
		if s < score and Geo.flat_dist(n, CELL) > 3.0:
			score = s
			best = n
	if best != Vector3.INF:
		for i in 8:
			var a := TAU * float(i) / 8.0 + 0.4
			var p := Vector2(best.x + cos(a) * 0.95, best.z + sin(a) * 0.95)
			if Terrain.walkable(p.x, p.y):
				Find.lay(main, "star_gull", _on(p.x, p.y), a)
				break
	var o := RockKit.new()
	# The whale, on a flat stone, looking out.
	var w := _on(28.7, -39.5)
	o.stone(Transform3D(Basis(Vector3.UP, 0.2), w + Vector3(0.0, 0.05, 0.0)), 781, Vector3(1.0, 0.55, 0.7), Color(0.45, 0.44, 0.41), 0.3)
	# And the oldest of the letters, in a crack with its back to the wind.
	var c := _on(25.3, -42.0)
	o.stone(Transform3D(Basis(Vector3.UP, 0.9), c + Vector3(-0.44, 0.1, -0.1)), 782, Vector3(0.8, 0.95, 0.75), Color(0.42, 0.41, 0.38), 0.4)
	o.stone(Transform3D(Basis(Vector3.UP, 2.2), c + Vector3(0.40, 0.0, -0.22)), 783, Vector3(0.7, 0.7, 0.65), Color(0.44, 0.43, 0.40), 0.5)
	o.build(main, "GullStones")
	_solid(main, Vector3(1.4, 0.9, 0.5), c + Vector3(0.0, 0.45, -0.28))
	Find.lay(main, "carved_gull", w + Vector3(0.0, 0.44, 0.0), -0.5)
	Find.lay(main, "bottle_gull", c + Vector3(-0.02, 0.08, 0.12), 1.2, Basis(Vector3.BACK, 0.6))
	_cell(main)

## Where the hermit's cell stands.
const CELL := Vector3(21.3, 3.1, -41.0)

# A house of stones laid each a little further in than the last, till they meet.
static func _cell(main: Node3D) -> void:
	var r := HiddenRoom.new("cell")
	r.shapes = [["box", -2.5, 0.0, 0.95, 0.46], ["cap", 0.0, 0.0, 0.15, 0.0, 1.78]]
	r.tall = 3.0
	r.spring = 1.45
	r.rough = 0.55
	r.wall_mat = HiddenRoom._coat("rubble", Color(1.75, 1.95, 2.3), 1.35)
	r.floor_mat = HiddenRoom._coat("dirt", Color(1.8, 2.5, 4.0), 1.3)
	r.ambient = Color(0.38, 0.42, 0.50)
	r.in_at = Vector3(-2.6, 0.0, 0.0)
	r.in_yaw = -PI * 0.5
	var g := _on(CELL.x, CELL.z)
	var face := Vector3(0.18, 0.0, 1.0).normalized()
	r.out_at = _on(CELL.x + face.x * 3.0, CELL.z + face.z * 3.0)
	r.out_yaw = atan2(-face.x, -face.z)
	main.add_child(r)
	r.build(func(k: MeshKit) -> void:
		# A bed of three slabs, a hollow worn in it.
		k.bevelled("stone", Vector3(1.75, 0.34, 0.62), Vector3(0.35, 0.17, 1.12), Color(0.58, 0.56, 0.52), Basis(Vector3.UP, 0.08), 0.05)
		k.bevelled("dressed", Vector3(1.80, 0.08, 0.66), Vector3(0.35, 0.37, 1.12), Color(0.56, 0.55, 0.52), Basis(Vector3.UP, 0.08), 0.03)
		# The shelf the lamp's on, black over it where the flame went up.
		k.bevelled("dressed", Vector3(0.80, 0.10, 0.42), Vector3(0.55, 0.62, -1.42), Color(0.55, 0.54, 0.51), Basis.IDENTITY, 0.03)
		k.bevelled("stone", Vector3(0.30, 0.58, 0.30), Vector3(0.55, 0.29, -1.46), Color(0.55, 0.53, 0.50), Basis(Vector3.UP, 0.2), 0.04)
		# Limpet shells and fish bones in a heap, a night's worth for a very long time.
		for i in 46:
			var a := float(i) * 2.399
			var d := 0.050 * sqrt(float(i))
			k.cyl("cloth", 0.026, 0.003, 0.018, Vector3(1.42 + cos(a) * d, 0.02 + 0.05 * maxf(0.0, 1.0 - d * 2.6), -0.45 + sin(a) * d), Color(0.66, 0.60, 0.50).darkened(0.25 * float(i % 4) / 3.0), 7, Basis(Vector3(cos(a), 0.0, sin(a)), 0.7 * float(i % 3)))
	)
	r.block(Vector3(1.85, 0.8, 0.7), Vector3(0.35, 0.4, 1.12), 0.08)
	r.block(Vector3(0.85, 1.0, 0.5), Vector3(0.55, 0.5, -1.42))
	_cross_slab(r)
	var lamp_find := Find.lay(r, "kept_gull", Vector3(0.55, 0.67, -1.36), 0.4)
	var stash := Cache.new()
	stash.key = "cell_feathers"
	stash.position = Vector3(0.95, 0.42, 1.05)
	stash.words = "[E] Look under the slab"
	stash.says = "Somebody since has kept a dry store here. Eggs in sand, and driftwood."
	stash.what = {"eggs": 3, "driftwood": 3}
	stash.sound = "place"
	r.add_child(stash)
	r.daylight(Vector3(-3.38, 0.0, 0.0), Vector3(1.0, 0.0, 0.0), 1.05, 1.5, 1.5)
	# Day down the smoke-hole, onto the slab.
	var s := SpotLight3D.new()
	s.position = Vector3(0.5, 3.4, 0.5)
	s.rotation = Vector3(-PI * 0.5 + 0.42, 0.0, 0.0)
	s.spot_range = 5.5
	s.spot_angle = 13.0
	s.spot_angle_attenuation = 0.5
	s.spot_attenuation = 0.4
	s.light_energy = 5.0
	s.light_color = Color(0.86, 0.93, 1.0)
	r.add_child(s)
	_shaft(r, Vector3(0.5, 3.45, 0.72), Vector3(0.5, 0.0, -0.80), 0.10, 0.62)
	r.motes(Vector3(0.5, 1.4, 0.0), Vector3(1.2, 2.4, 1.6), 60, Color(0.85, 0.92, 1.0, 0.5))
	var hum := Hum.new()
	hum.find = lamp_find
	r.add_child(hum)
	# Outside: rings of stones, and a door you have to bend for.
	var o := RockKit.new()
	var yaw := atan2(face.x, face.z)
	for ring in 9:
		var u := float(ring) / 8.0
		var rad := 1.72 * sqrt(maxf(0.0, 1.0 - pow(u * 0.97, 2.1)))
		var y := g.y - 0.45 + 0.36 * float(ring)
		var n := maxi(4, int(round(TAU * rad / 0.56)))
		for i in n:
			var a := TAU * (float(i) + 0.5 * float(ring % 2)) / float(n)
			var d := Vector3(sin(a), 0.0, cos(a))
			if ring >= 1 and ring <= 3 and d.dot(face) > cos(0.36 / maxf(rad, 0.4) + 0.10):
				continue
			o.stone(Transform3D(Basis(Vector3.UP, a), Vector3(CELL.x + d.x * rad, y, CELL.z + d.z * rad)), 900 + ring * 40 + i, Vector3(0.66, 0.46, 0.58), Color(0.42, 0.41, 0.39).darkened(0.10 * RockKit._h(ring, i)), 0.45 if ring > 3 else 0.2, INF, 7)
	o.stone(Transform3D(Basis(Vector3.UP, yaw), Vector3(CELL.x, g.y + 2.72, CELL.z)), 991, Vector3(0.9, 0.35, 0.8), Color(0.40, 0.39, 0.37), 0.7)
	# The lintel, and the two that hold it.
	var fc := Vector3(CELL.x, g.y, CELL.z) + face * 1.62
	var side := Vector3(face.z, 0.0, -face.x)
	o.stone(Transform3D(Basis(Vector3.UP, yaw), fc + Vector3(0.0, 1.22, 0.0)), 992, Vector3(1.55, 0.42, 0.62), Color(0.45, 0.44, 0.42), 0.3)
	for sx: float in [-1.0, 1.0]:
		o.stone(Transform3D(Basis(Vector3.UP, yaw), fc + side * 0.60 * sx + Vector3(0.0, 0.10, 0.0)), 993 + int(sx), Vector3(0.46, 1.45, 0.60), Color(0.44, 0.43, 0.41), 0.1)
	o.build(main, "HermitsCell")
	# (Dark behind them: no daylight through the chinks.)
	var core := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 1.42
	ball.height = 2.84
	core.mesh = ball
	core.material_override = Look.flat_mat(Color(0.045, 0.043, 0.04), 1.0)
	core.scale = Vector3(1.0, 1.72, 1.0)
	core.position = Vector3(CELL.x, g.y + 0.10, CELL.z)
	main.add_child(core)
	_void(main, fc - face * 0.12 + Vector3(0.0, 0.45, 0.0), face, 1.05, 1.6)
	var b := StaticBody3D.new()
	b.collision_layer = 1
	b.collision_mask = 0
	main.add_child(b)
	b.position = Vector3(CELL.x, g.y + 1.2, CELL.z)
	var cy := CylinderShape3D.new()
	cy.radius = 1.95
	cy.height = 3.6
	var cs := CollisionShape3D.new()
	cs.shape = cy
	b.add_child(cs)
	_doors(main, r, fc + face * 0.45, Vector3(-3.0, 0.0, 0.0), "", null, "", "[E] Bend down and go in")

# A slab stood on its end with a cross cut in it, and a boat under the cross.
static func _cross_slab(r: HiddenRoom) -> void:
	var n := Node3D.new()
	n.position = Vector3(-0.72, 0.0, -1.52)
	n.rotation = Vector3(-0.10, 0.42, 0.0)
	r.add_child(n)
	var k := MeshKit.new()
	k.bevelled("dressed", Vector3(0.56, 1.10, 0.10), Vector3(0.0, 0.52, 0.0), Color(0.60, 0.59, 0.56), Basis(Vector3.BACK, 0.03), 0.04)
	var cut := Color(0.13, 0.13, 0.12)
	var z := 0.052
	k.timber("paint", Vector3(0.0, 0.46, z), Vector3(0.0, 0.98, z), 0.026, 0.003, cut, Vector3.BACK, 0.0)
	k.timber("paint", Vector3(-0.16, 0.80, z), Vector3(0.16, 0.80, z), 0.026, 0.003, cut, Vector3.BACK, 0.0)
	for i in 20:
		var a0 := TAU * float(i) / 20.0
		var a1 := TAU * float(i + 1) / 20.0
		k.timber("paint", Vector3(cos(a0) * 0.115, 0.80 + sin(a0) * 0.115, z), Vector3(cos(a1) * 0.115, 0.80 + sin(a1) * 0.115, z), 0.014, 0.003, cut, Vector3.BACK, 0.0)
	var hull := [Vector2(-0.17, 0.36), Vector2(-0.10, 0.27), Vector2(0.10, 0.27), Vector2(0.17, 0.36), Vector2(-0.17, 0.36)]
	for i in 4:
		k.timber("paint", Vector3(hull[i].x, hull[i].y, z), Vector3(hull[i + 1].x, hull[i + 1].y, z), 0.014, 0.003, cut, Vector3.BACK, 0.0)
	# And, under the boat, what he'd seen: a long line, and another, and another.
	for j in 3:
		var p := Vector3(-0.20, 0.20 - 0.045 * float(j), z)
		for i in 8:
			var q := Vector3(-0.20 + 0.05 * float(i + 1), 0.20 - 0.045 * float(j) + 0.016 * sin(float(i + 1) * 1.6 + float(j)), z)
			k.timber("paint", p, q, 0.009, 0.003, cut, Vector3.BACK, 0.0)
			p = q
	k.finish(n)

# A bar of light with the dust in it: a tube, open at its ends, that only ever adds.
static func _shaft(r: HiddenRoom, a: Vector3, b: Vector3, ra: float, rb: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y := (b - a).normalized()
	var x := y.cross(Vector3.RIGHT).normalized()
	var z := x.cross(y)
	for i in 24:
		var q := []
		for e: Array in [[a, ra, i, 0.0], [a, ra, i + 1, 0.0], [b, rb, i + 1, 1.0], [b, rb, i, 1.0]]:
			var g := TAU * float(e[2]) / 24.0
			q.append([(e[0] as Vector3) + (x * cos(g) + z * sin(g)) * float(e[1]), x * cos(g) + z * sin(g), Color(1, 1, 1, 1.0 - float(e[3]))])
		for t: int in [0, 1, 2, 0, 2, 3]:
			st.set_normal(q[t][1])
			st.set_color(q[t][2])
			st.add_vertex(q[t][0])
	var sm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;\nvoid fragment() {\n\tfloat rim = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.6);\n\tALBEDO = vec3(0.62, 0.74, 0.88);\n\tALPHA = rim * rim * (0.03 + 0.13 * COLOR.a);\n}\n"
	sm.shader = sh
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = sm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = HiddenRoom.LAYER
	r.add_child(mi)

# Somebody singing the office, a long way down in the stones. It stops when the lamp's
# lifted, and if it's been lifted already there's only the wind.
class Hum extends Node:
	var find: Find
	var _on_now := false
	func _process(_d: float) -> void:
		var room := get_parent() as HiddenRoom
		var here := false
		if find != null and is_instance_valid(find) and not find.taken:
			for p in get_tree().get_nodes_in_group("player"):
				if p is Node3D and p.get("ai") != true and HiddenRoom.holding(p.global_position) == room:
					here = true
		if here != _on_now:
			_on_now = here
			Audio.loop("chant", here, 0.0, 2.5 if here else 0.5)
	func _exit_tree() -> void:
		if _on_now:
			Audio.loop("chant", false, 0.0, 0.3)

# ---- shores ----

# The last of the ground a keeper can stand on going out that way from the middle, less `back`.
static func _shore(dir: Vector2, back: float) -> Vector3:
	var d := dir.normalized()
	var r := 7.0
	var last := r
	while r < 30.0:
		if Terrain.walkable(d.x * r, d.y * r):
			last = r
		r += 0.1
	last -= back
	return _on(d.x * last, d.y * last)

# Tangle the tide's left: leathery brown straps, a few green, thrown down anyhow.
static func _wrack(k: MeshKit, at: Vector3, reach: float, n: int, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for i in n:
		var a := rng.randf() * TAU
		var d := reach * sqrt(rng.randf())
		var p := at + Vector3(cos(a) * d * 1.3, 0.0, sin(a) * d * 0.7)
		var turn := rng.randf() * TAU
		var col := Color(0.27, 0.19, 0.08).lerp(Color(0.19, 0.23, 0.09), rng.randf()).darkened(0.35 * rng.randf())
		var l := rng.randf_range(0.18, 0.42)
		var w := rng.randf_range(0.03, 0.075)
		var prev := p + Vector3(0.0, Terrain.height_at(p.x, p.z) - p.y + 0.02, 0.0)
		for j in 3:
			turn += rng.randf_range(-0.7, 0.7)
			var q := prev + Vector3(cos(turn), 0.0, sin(turn)) * l * 0.4
			q.y = Terrain.height_at(q.x, q.z) + 0.02 + 0.06 * rng.randf()
			k.timber("iron" if i % 3 == 0 else "cloth", prev, q, w * (1.0 - 0.25 * float(j)), 0.007, col, Vector3(0.25 * sin(turn), 1.0, 0.25 * cos(turn)).normalized(), 0.0)
			prev = q
