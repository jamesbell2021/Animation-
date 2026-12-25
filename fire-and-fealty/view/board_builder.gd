class_name BoardBuilder
extends RefCounted
## Turns the board as it stands right now (burnt, breached and all) into model scenery:
## hex tiles, trees, walls, ramparts, and buildings whose roofs lift off.

enum { GRASS, SCRUB, FOREST, FLAGS, BOARDS, STONE, DAUB, THATCH, SLATE, SHINGLE, WATER, ASH, TABLE, BAIZE, EARTH, PLANKS, ROCK, OAK, LEAVES, NEEDLES, BARK, IRON }   # as in tools/make_scenery.py

const RAMPART := 1.3      # how high the wall-walks stand
const ROOM_WALL := 1.15   # building walls, low enough to see over with the roof off
const BASE := 0.5         # thickness of the terrain tiles
const TILE := {Board.F: GRASS, Board.C: SCRUB, Board.T: FOREST, Board.I: BOARDS, Board.A: ASH, Board.R: ASH, Board.P: FLAGS, Board.U: EARTH, Board.M: EARTH, Board.W: WATER}
const TINT := {Board.F: Color(1.05, 1.03, 1.0), Board.C: Color(1.05, 1.02, 0.98), Board.T: Color(1.12, 1.12, 1.08), Board.I: Color(0.98, 0.96, 0.94), Board.A: Color(1.2, 1.2, 1.2),
	Board.R: Color(1.25, 1.15, 1.1), Board.P: Color(1.05, 1.04, 1.02), Board.U: Color(1.1, 1.05, 1), Board.M: Color(1.15, 1.08, 0.98), Board.W: Color.WHITE}
const PLANK_OAK := Color(0.95, 0.88, 0.8)
const GROOVE := 0.045     # how far the edges of the tiles are rubbed down, which is what shows the hexes

static var _mat: ShaderMaterial
static var _ghost: ShaderMaterial
static var _water: ShaderMaterial
static var _trees: Array[ArrayMesh] = []

var b: Battle
var board: Board
var k: MeshKit


static func material() -> ShaderMaterial:
	if not _mat:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://shaders/ps1.gdshader")
		MeshKit.dress(_mat, "res://textures/board.webp", 5, "res://textures/board_form.webp")
	return _mat


static func ghost_material() -> ShaderMaterial:
	if not _ghost:
		_ghost = material().duplicate()
		_ghost.shader = load("res://shaders/ps1_ghost.gdshader")
		_ghost.render_priority = 1   # over the hex markers, under the smoke
	return _ghost


static func water_material() -> ShaderMaterial:
	if not _water:
		_water = material().duplicate()
		# Texels a second.
		_water.set_shader_parameter("scroll", Vector2(0.9, 1.4))
	return _water


func _init(battle: Battle) -> void:
	b = battle
	board = battle.board


static func rnd(seed_value: int) -> float:
	return float(absi(hash(seed_value * 7919 + 13)) % 10007) / 10007.0


## One of five steps from 0 to 1: enough for no two neighbours to look cast from one mould, few enough to share blocks.
static func some(seed_value: int) -> float:
	return floorf(rnd(seed_value) * 5.0) * 0.25


static func flat(p: Vector2, y := 0.0) -> Vector3:
	return Vector3(p.x, y, p.y)


## Height a figure's base sits at on this hex.
static func stand(battle: Battle, h: int) -> float:
	return RAMPART if battle.ground[h] == Board.P else 0.0


## Every corner of the board is a little higher or lower, a little lighter or darker, and always
## the same amount, so neighbouring tiles meet.
func _corner(h: int, i: int) -> Vector3:
	var p := board.centre(h) + Board.corner(i)
	var id := hash(Vector2i(roundi(p.x * 4), roundi(p.y * 4)))
	return Vector3(p.x, (rnd(id) - 0.5) * 0.07, p.y)


func _shade(at: Vector3) -> float:
	return 0.86 + 0.2 * rnd(hash(Vector2i(roundi(at.x * 4), roundi(at.z * 4))) + 5)


# ---------------------------------------------------------------- the ground

## The board is built in blocks, so that knocking a hole in one wall re-carves one block.
const BLOCK := Vector2i(6, 4)

@warning_ignore("integer_division")
func block_of(h: int) -> Vector2i:
	return Vector2i(board.col(h) / BLOCK.x, board.row(h) / BLOCK.y)


func blocks() -> Dictionary:
	var out := {}
	for h in board.hexes:
		var at := block_of(h)
		if not out.has(at):
			out[at] = PackedInt32Array()
		out[at].append(h)
	return out


func ground_mesh(hexes := board.hexes) -> ArrayMesh:
	k = MeshKit.new()
	for h in hexes:
		if b.ground[h] != Board.W:
			_tile(h)
		_sides(h)
		match b.ground[h]:
			Board.F: _meadow(h)
			Board.C: _tufts(h)
			Board.M: _mantlets(h)
			Board.U: _rubble(h)
			Board.A: _stumps(h)
			Board.R: _ruin(h)
	for h in hexes:
		for i in 6:
			var n := board.nb[h * 6 + i]
			if n > h and board.grid[n] != Board.X:
				_edge(h, i, n)
	return k.mesh()


func water_mesh() -> ArrayMesh:
	k = MeshKit.new()
	for h in board.hexes:
		if b.ground[h] == Board.W:
			var c := flat(board.centre(h), -0.14)
			for i in [0, 2, 4]:
				# In three kites, with the ripples running on from one hex to the next.
				k.sprawl([c, flat(board.centre(h) + Board.corner(i), -0.14), flat(board.centre(h) + Board.corner(i + 1), -0.14), flat(board.centre(h) + Board.corner(i + 2), -0.14)], Color.WHITE, WATER, 3.0)
	return k.mesh()


func _tile(h: int) -> void:
	var t := b.ground[h]
	var lift := RAMPART if t == Board.P else 0.0
	var swatch: int = TILE[t]
	if t == Board.I and board.material.get(h, "") == "stone" and board.roof_of.get(h, "") == "flat":
		swatch = FLAGS
	var tint: Color = TINT[t]
	var smooth := t == Board.P or t == Board.I
	var mid := flat(board.centre(h), lift)
	var c0 := tint * (0.95 + 0.1 * rnd(h + 9))
	# Each tile is a casting of its own, turned at random and cut from a different part of the turf. Floors run on.
	var spin := Transform2D.IDENTITY if smooth else Transform2D(rnd(h) * TAU, Vector2(rnd(h + 3), rnd(h + 4)))
	var size := 1.4 if smooth else 2.0
	var uv := func(p: Vector3) -> Vector2: return spin * (Vector2(p.x, p.z) / size)
	for i in 6:
		var p := _corner(h, i)
		var q := _corner(h, i + 1)
		if smooth:
			p.y = 0
			q.y = 0
		p.y += lift
		q.y += lift
		# The edges are rubbed down and painted dark, which draws the grid without lines on the grass.
		var pi := mid.lerp(p, 0.92)
		var qi := mid.lerp(q, 0.92)
		p.y -= GROOVE
		q.y -= GROOVE
		var cp := tint * _shade(p)
		var cq := tint * _shade(q)
		k.fan([mid, pi, qi], [c0, cp, cq], swatch, uv)
		k.fan([pi, p, q, qi], [cp, cp * 0.5, cq * 0.5, cq], swatch, uv)


## The faces a tile shows where the ground drops away: the board's edge, a rampart, a river bank.
func _sides(h: int) -> void:
	var t := b.ground[h]
	var top := -0.14 if t == Board.W else 0.0
	for i in 6:
		var n := board.nb[h * 6 + i]
		var edge_of_board: bool = n < 0 or board.grid[n] == Board.X
		var p := _corner(h, i)
		var q := _corner(h, i + 1)
		if t == Board.P:
			# One face from the wall-walk down to whatever is outside: ground, water or the edge of the board.
			var foot := flat(Vector2(p.x, p.z))
			var end := flat(Vector2(q.x, q.z))
			if edge_of_board or b.ground[n] != Board.P:
				if not edge_of_board and _fallen(n):
					_torn(h * 6 + i, foot, end, (end - foot).cross(Vector3.UP).normalized())
				else:
					_rampart(h, i, foot, end, -BASE if edge_of_board else (-0.3 if b.ground[n] == Board.W else -0.1), 0.0 if edge_of_board else _worn(h, i))
		elif edge_of_board:
			var up := Vector3(0, top - (0.0 if t == Board.W else GROOVE), 0)
			k.panel(flat(Vector2(q.x, q.z), -BASE), q + up, p + up, flat(Vector2(p.x, p.z), -BASE), Color(0.8, 0.76, 0.7), EARTH, Color(1.05, 1, 0.92), Vector2(rnd(h), 0.1), 1.6)
		elif t != Board.W and b.ground[n] == Board.W:
			var drop := Vector3(0, -GROOVE, 0)
			k.panel(flat(Vector2(q.x, q.z), -0.3), q + drop, p + drop, flat(Vector2(p.x, p.z), -0.3), Color(0.5, 0.5, 0.45), EARTH, Color(1, 1, 0.88), Vector2(rnd(h), 0.3), 1.6)


## The outside of the castle wall: a battered foot, dressed stones up the corners, and a ledge under the battlements.
func _rampart(h: int, i: int, p: Vector3, q: Vector3, foot: float, worn: float) -> void:
	var out := ((p + q) * 0.5 - flat(board.centre(h))).normalized()
	var at := Vector2(rnd(h * 6 + i), rnd(h * 6 + i + 1))
	var up := func(y: float, far := 0.0) -> Vector3: return Vector3(0, y, 0) + out * far
	k.panel(q + up.call(0.3), q + up.call(RAMPART), p + up.call(RAMPART), p + up.call(0.3), Color(0.8, 0.79, 0.77), STONE, Color(1.06, 1.05, 1.02), at, 1.45)
	k.panel(q + up.call(foot, 0.11), q + up.call(0.3), p + up.call(0.3), p + up.call(foot, 0.11), Color(0.55, 0.56, 0.52), STONE, Color(0.85, 0.84, 0.82), at + Vector2(0.3, 0.2), 1.45)
	var turn := _along(p, q)
	if worn < 0.3:
		k.block((p + q) * 0.5 + up.call(RAMPART - 0.13 + 0.008 * _way(p, q), 0.02), Vector3(1.04, 0.1, 0.12), Color(1.05, 1.04, 1.0), ROCK, turn, 0.03, 1.4, 6, 0.0, h + i)
	else:      # lengths of it have been knocked away
		for end: Array in [[p, q, 0.4 - 0.2 * worn], [q, p, 0.3 - 0.15 * worn]]:
			k.block(end[0].move_toward(end[1], end[2] * 0.5 - 0.02) + up.call(RAMPART - 0.13 + 0.008 * _way(p, q), 0.02), Vector3(snappedf(end[2], 0.05) + 0.04, 0.1, 0.12), Color(1.05, 1.04, 1.0), ROCK, turn, 0.03, 1.4, 4, 0.014, h + i)
	# A big stone at each end of the foot closes the corner where it splays away from the next one.
	for end: Array in [[p, q], [q, p]]:
		k.block(end[0].move_toward(end[1], 0.085) + up.call((foot + 0.27) * 0.5, 0.055), Vector3(0.27, 0.27 - foot, 0.17), Color(0.92, 0.91, 0.87) * (0.9 + 0.2 * some(h * 13 + i + int(end[0] == q))), ROCK, turn, 0.03, 1.3, 4, 0.01, h * 13 + i + int(end[0] == q))
	# Long and short stones turn about, so that where two walls meet they lock into each other.
	for j in range(1, 4):
		for end: Array in [[p, q, j % 2 == 0], [q, p, j % 2 == 1]]:
			var wide := 0.25 if end[2] else 0.14
			var s := h * 53 + i * 11 + j * 3 + int(end[2])
			if rnd(s + 5) < worn * 0.6:
				continue
			k.block(end[0].move_toward(end[1], wide * 0.5 - 0.02) + up.call(0.16 + j * 0.265, 0.004), Vector3(wide, 0.25, 0.06), Color(1, 0.99, 0.95) * (0.9 + 0.2 * some(s)), ROCK, turn, 0.022, 1.3, 4, 0.007, s)


## Which of the three ways a side of a hex runs: two that meet never run the same way.
static func _way(p: Vector3, q: Vector3) -> int:
	return posmod(roundi(atan2(q.z - p.z, q.x - p.x) / (PI / 3)), 3)


## Length along x from one point to the other.
static func _along(p: Vector3, q: Vector3) -> Basis:
	var x := (q - p).normalized()
	return Basis(x, Vector3.UP, x.cross(Vector3.UP))


# ---------------------------------------------------------------- things on the ground

func _around(h: int, i: int, count: int, r0: float, r1: float) -> Vector3:
	var a := TAU * (i + rnd(h * 31 + i) * 0.7) / count
	return flat(board.centre(h) + Vector2.from_angle(a) * lerpf(r0, r1, rnd(h * 17 + i * 3)))


func _put(piece: String, at: Vector3, size: Vector3, turn: float, tint := Color.WHITE, cell := -1) -> void:
	k.stamp(piece, Transform3D(Basis(Vector3.UP, turn) * Basis.from_scale(size), at), tint, cell)


## A tile of open grass has a tuft or a stone on it here and there, but not under anybody's feet.
func _meadow(h: int) -> void:
	for i in 3:
		if rnd(h * 23 + i) < 0.34:
			var p := _around(h, i, 3, 0.66, 0.8)
			var s := 0.75 + 0.5 * rnd(h + i)
			if rnd(h * 29 + i) < 0.2:
				_put("rock_%d" % (1 + i), p, Vector3.ONE * 0.12 * s, rnd(h + i * 3) * TAU)
			else:
				_put("tuft_%d" % (1 + i % 2), p, Vector3.ONE * s, rnd(h + i * 3) * TAU, Color(1.15, 1.12, 0.95))


func _tufts(h: int) -> void:
	for i in 7:
		var p := _around(h, i, 7, 0.58, 0.76)
		var s := 0.75 + 0.7 * rnd(h * 5 + i)
		var turn := rnd(h * 3 + i) * TAU
		if i % 3 == 1:
			_put("tuft_%d" % (1 + (h + i) % 2), p, Vector3.ONE * s * 1.1, turn, Color(1.35, 1.12, 0.75))
		elif i == 3 and h % 2:
			_put("rock_%d" % (1 + h % 3), p, Vector3.ONE * 0.2 * s, turn)
		else:
			_put("bush_%d" % (1 + (h + i) % 2), p, Vector3(1, 0.9, 1) * s, turn, [Color(0.95, 0.95, 0.75), Color(1.3, 0.95, 0.62), Color(0.8, 0.9, 0.7)][int(rnd(h + i * 11) * 3)])


func _stumps(h: int) -> void:
	for i in 4:
		var p := _around(h, i, 4, 0.5, 0.75)
		var tall := 0.15 + 0.5 * rnd(h * 3 + i) * float(board.grid[h] == Board.T)
		k.tube(p, p + Vector3((rnd(h + i) - 0.5) * 0.15, tall + 0.08, 0), 0.075, 0.025, 6, Color(1.0, 0.92, 0.88), ASH, 0.7, true)
		_put("rock_%d" % (1 + i % 3), _around(h, i + 1, 4, 0.3, 0.8), Vector3.ONE * 0.1, i * 1.7, Color(1.1, 1, 0.95), ASH)


## Broken masonry, kept to the rim so that a figure can still stand in the middle.
func _rubble(h: int) -> void:
	if _fallen(h):      # a stretch of rampart came down here
		for i in 9:
			_dressed(_around(h, i, 9, 0.56, 0.86), 0.05 + 0.2 * rnd(h * 41 + i), h * 5 + i)
		for i in 16:
			_stone(_around(h, i, 16, 0.4, 0.9) - Vector3(0, 0.02, 0), 0.08 + 0.09 * rnd(h * 13 + i), h * 7 + i, Color.WHITE)
		return
	for i in 11:
		var p := _around(h, i, 11, 0.42, 0.82)
		_stone(p, 0.14 + 0.2 * rnd(h * 13 + i), h * 7 + i, Color.WHITE)


func _stone(p: Vector3, s: float, seed_value: int, tint: Color, cell := -1) -> void:
	var turn := Basis.from_euler(Vector3((rnd(seed_value) - 0.5) * 0.9, rnd(seed_value * 2) * TAU, (rnd(seed_value * 3) - 0.5) * 0.9))
	k.stamp("rock_%d" % (1 + seed_value % 3), Transform3D(turn * Basis.from_scale(Vector3.ONE * s), p + Vector3(0, s * 0.28, 0)), tint, cell)


## One of the wall's own blocks, lying as it fell.
func _dressed(p: Vector3, y: float, seed_value: int, paint := Color.WHITE) -> void:
	var turn := Basis.from_euler(Vector3(rnd(seed_value * 3) - 0.5, rnd(seed_value * 5) * TAU, rnd(seed_value * 7) - 0.5) * Vector3(1.6, 1, 1.6))
	k.block(p + Vector3(0, y, 0), [Vector3(0.3, 0.17, 0.19), Vector3(0.22, 0.18, 0.16), Vector3(0.36, 0.13, 0.2)][seed_value % 3], paint * (0.85 + 0.25 * some(seed_value)), ROCK, turn, 0.026, 1.2, 0, 0.014, seed_value)


func _ruin(h: int) -> void:
	for i in 3:
		var p := _around(h, i, 3, 0.45, 0.7)
		var q := _around(h, i + 1, 3, 0.3, 0.7)
		_beam(p + Vector3(0, 0.04, 0), q + Vector3(0, 0.25 + 0.5 * rnd(h + i), 0), 0.11, Color(0.75, 0.7, 0.68), ASH, h + i)
	for i in 5:
		_stone(_around(h, i, 5, 0.35, 0.8), 0.1 + 0.1 * rnd(h + i), h * 3 + i, Color(1.05, 1, 0.95), ASH)


func _beam(p: Vector3, q: Vector3, thick: float, tint: Color, cell: int, seed_value: int) -> void:
	var x := (q - p).normalized()
	var z := x.cross(Vector3.UP if absf(x.y) < 0.95 else Vector3.FORWARD).normalized()
	k.block((p + q) * 0.5, Vector3(p.distance_to(q), thick, thick), tint, cell, Basis(x, z.cross(x), z), thick * 0.2, 1.0, 0, thick * 0.06, seed_value + 1)


## Wooden screens along the side that faces the castle: rough planks nailed to two rails, and a prop to lean on.
func _mantlets(h: int) -> void:
	var c := board.centre(h)
	for i: int in [3, 4, 5]:
		var p := flat(c + Board.corner(i) * 0.86, -0.02)
		var q := flat(c + Board.corner(i + 1) * 0.86, -0.02)
		var turn := _along(p, q)
		var lean := flat((Board.corner(i) + Board.corner(i + 1)).normalized())
		turn = Basis(turn.x, 0.19) * turn if lean.cross(turn.x).y > 0 else Basis(turn.x, -0.19) * turn
		for j in 5:
			var s := h * 5 + i * 17 + j
			var tall := 0.6 + 0.14 * some(s)
			var tint := Color(1, 0.97, 0.92) * (0.8 + 0.35 * some(s + 1))
			k.block(p.lerp(q, 0.12 + j * 0.19) + turn.y * tall * 0.5, Vector3(0.168, tall, 0.05), tint, PLANKS, turn * Basis(Vector3.BACK, (rnd(s + 2) - 0.5) * 0.07), 0.014, 1.6, 1, 0.006, s)
		var m := p.lerp(q, 0.5)
		for y: float in [0.2, 0.5]:
			k.block(m + turn.y * y - lean * 0.045, Vector3(0.9, 0.07, 0.05), Color(0.95, 0.88, 0.8), OAK, turn, 0.012, 1.0, 0, 0.004, h + i)
		_beam(m - lean * 0.42, m + turn.y * 0.52 - lean * 0.05, 0.06, Color(1.1, 1, 0.92), OAK, h + i)


# ---------------------------------------------------------------- edges: walls, gates, stairs, banks

func _kind_of_wall(h: int, n: int) -> int:
	for x: int in [h, n]:
		if board.grid[x] == Board.I:
			return STONE if board.material[x] == "stone" else DAUB
	return STONE


func _edge(h: int, i: int, n: int) -> void:
	var e := b.edges[h * 6 + i]
	if e == Board.NONE:
		return
	var p := flat(Vector2(_corner(h, i).x, _corner(h, i).z))
	var q := flat(Vector2(_corner(h, i + 1).x, _corner(h, i + 1).z))
	var high_h := b.ground[h] == Board.P
	var high_n := b.ground[n] == Board.P
	var worn := _worn(h, i)
	var id := h * 6 + i
	var charred := b.ground[h] == Board.R or b.ground[n] == Board.R
	var paint := Color(0.42, 0.36, 0.34) if charred else Color.WHITE
	match e:
		Board.WALL:
			if high_h or high_n:
				if high_h and high_n:
					_wall(p, q, RAMPART, 0.5, 0.12, STONE, paint)
				else:
					_battlement(p, q, flat(board.centre(h if high_h else n)), worn)
			elif _fallen(h) or _fallen(n):
				_broken(p, q, 0.62, 0.2, STONE, paint, id)
			elif board.grid[h] == Board.I or board.grid[n] == Board.I:
				_wall(p, q, 0, ROOM_WALL * (0.55 if charred else 1.0), 0.13, _kind_of_wall(h, n), paint, false, worn)
			else:
				_wall(p, q, 0, 0.55, 0.16, STONE, paint, false, worn)
		Board.GATE: _gate(p, q, worn)
		Board.STAIRS:
			if high_h != high_n:
				_stairs(p, q, flat(board.centre(n if high_h else h)))
		Board.SLOPE: _bank(p, q)
		Board.DOOR:
			if not charred and (board.grid[h] == Board.I) != (board.grid[n] == Board.I):
				_door(p, q, _kind_of_wall(h, n))
		Board.BREACH:
			_breach(h, i, n, p, q, paint)
	var hits: int = b.wall_hits.get(board.edge_id(h, i), 0)
	if hits > 0:
		_scars(h, i, p, q, hits, worn, high_h, high_n)


## `hangs` is for lintels and parapets that can be seen from below.
func _wall(p: Vector3, q: Vector3, y: float, tall: float, thick: float, swatch: int, paint: Color, hangs := false, worn := 0.0) -> void:
	# Walls run three ways, and where two meet at a corner their ends overlap. If their tops were level, the
	# graphics card would pick one or the other afresh every frame and the corner would flicker, so each
	# direction is built a hair taller than the last.
	var way := _way(p, q)
	var top := tall + 0.012 * way
	var foot := 0.0 if y > 0 else 0.08      # down into the groove between the tiles
	var mid := (p + q) * 0.5 + Vector3(0, y, 0)
	var turn := _along(p, q)
	var long := p.distance_to(q) + thick * 0.55
	var id := hash(Vector2i(roundi(mid.x * 7), roundi(mid.z * 7))) % 997
	if swatch == DAUB:
		_timbered(mid, turn, long, top, thick, paint, id, way)
		return
	if tall < 0.4 or hangs:
		if hangs:
			mid.y += 0.01 * way
		k.block(mid + Vector3(0, (top - foot) * 0.5, 0), Vector3(long, top + foot, thick), paint, ROCK if swatch == STONE else swatch, turn, 0.025, 1.3, 0 if hangs else 1, 0.0 if long > 0.6 else 0.008, id, 0.75)
		return
	# Rough stone below and a course of flat slabs on top, each its own length.
	var cap := 0.09
	k.block(mid + Vector3(0, (top - cap - foot) * 0.5, 0), Vector3(long, top - cap + foot, thick), paint, swatch, turn, 0.02, 1.45, 1, 0.0, id, 0.68)
	var x := -long * 0.5
	for j in 3:
		var wide := long / 3.0 * (0.85 + 0.3 * some(id + j)) if j < 2 else long * 0.5 - x
		# The slabs are the first to go, the middle one before the others.
		if worn < [0.7, 0.15, 0.45][j]:
			k.block(mid + turn.x * (x + wide * 0.5) + Vector3(0, top - cap * 0.5, 0), Vector3(wide - 0.012, cap, thick + 0.05 + 0.004 * way), paint * (0.98 + 0.14 * some(id + j + 5)), ROCK, turn, 0.024, 1.3, 0, 0.007, id + j)
		x += wide


## Plaster between oak timbers.
func _timbered(mid: Vector3, turn: Basis, long: float, tall: float, thick: float, paint: Color, id: int, way: int) -> void:
	k.block(mid + Vector3(0, tall * 0.5, 0), Vector3(long - 0.05, tall - 0.04, thick - 0.02), paint, DAUB, turn, 0.01, 1.2, 1, 0.0, id, 0.72)
	var oak := Color(1.05, 1, 0.95) * paint
	var up := func(x: float, y: float) -> Vector3: return mid + turn.x * x + Vector3(0, y, 0)
	var half := long * 0.5
	var full := long > 0.8
	# Each timber is a hair thicker than the one it crosses, so that no two faces share a plane.
	k.block(up.call(0, 0.03 + 0.014 * way), Vector3(long, 0.13, thick + 0.05), oak, OAK, turn, 0.014, 1.0, 1, 0.005, id + 1)
	k.block(up.call(0, tall - 0.05 + 0.004 * way), Vector3(long + 0.02, 0.11, thick + 0.058), oak * 1.05, OAK, turn, 0.014, 1.0, 0, 0.005, id + 2)
	var posts: Array = [-half + 0.055, half - 0.055]
	if full:
		posts.append(0.0)
	for j in posts.size():
		k.block(up.call(posts[j], tall * 0.5), Vector3(tall - 0.1, 0.11, thick + 0.036 + j * 0.004), oak * (0.92 + 0.16 * some(id + j)), OAK, turn * Basis(Vector3.BACK, PI / 2), 0.014, 1.0, 2, 0.004, id + 3 + j)
	if full and tall > 0.8:
		for s: float in [-1.0, 1.0]:
			var a := Vector2(s * (half - 0.12), 0.1)
			var c := Vector2(s * 0.09, tall - 0.14)
			var m := (a + c) * 0.5
			k.block(up.call(m.x, m.y), Vector3(a.distance_to(c), 0.09, thick + 0.022 + s * 0.003), oak, OAK, turn * Basis(Vector3.BACK, (c - a).angle()), 0.012, 1.0, 2, 0.004, id + 8 + int(s))


func _battlement(p: Vector3, q: Vector3, inside: Vector3, worn: float) -> void:
	var inward := (inside - (p + q) * 0.5).normalized() * 0.098   # just behind the face of the rampart
	inward.y = 0
	_crenels(p + inward, q + inward, RAMPART, 0.18, worn)


## A parapet with three merlons, each with a sloping cap stone.
func _crenels(p: Vector3, q: Vector3, y: float, thick: float, worn := 0.0) -> void:
	_wall(p, q, y, 0.18, thick, STONE, Color(1, 1, 0.97), true)
	var turn := _along(p, q)
	var id := roundi(p.x * 31 + p.z * 17)
	var hair := Vector3(0, 0.007 * _way(p, q), 0)
	for j in 3:
		var t: float = [0.19, 0.53, 0.86][j]
		var at := p.lerp(q, t) + Vector3(0, y, 0)
		var s := id + int(t * 9)
		if worn > [0.1, 0.35, 0.65][posmod(id + j, 3)]:      # knocked down to a stump
			k.block(at + hair + Vector3(0, 0.2, 0), Vector3(0.2, 0.1, thick), Color(0.95, 0.93, 0.9), ROCK, turn, 0.03, 1.2, 1, 0.022, s, 0.8, 0.8)
			continue
		k.block(at + hair + Vector3(0, 0.27, 0), Vector3(0.215, 0.22, thick + 0.012), Color(1.04, 1.03, 1.0) * (0.93 + 0.14 * some(s)), ROCK, turn, 0.022, 1.2, 1, 0.008, s)
		k.block(at + hair + Vector3(0, 0.405, 0), Vector3(0.25, 0.075, thick + 0.06), Color(1.12, 1.11, 1.07), ROCK, turn, 0.026, 1.2, 0, 0.006, s + 3, 0.8, 0.86)


## A gatehouse small enough for one side of a hex: two drum towers, an arch, and an iron-bound door.
func _gate(p: Vector3, q: Vector3, worn := 0.0) -> void:
	var turn := _along(p, q)
	var iron := Color(1.0, 1.0, 1.05)
	var mid := (p + q) * 0.5
	for j in 5:
		var plank := PLANK_OAK * (0.85 + 0.3 * rnd(j * 5 + 1))
		var at := p.lerp(q, 0.18 + j * 0.16)
		if worn > [0.8, 0.35, 0.1, 0.55, 0.9][j]:      # stove in: what is left is a splintered end above and below
			k.block(at + Vector3(0, 0.12, 0), Vector3(0.15, 0.5 - 0.2 * some(j), 0.09), plank, PLANKS, turn * Basis(Vector3.BACK, 0.05), 0.014, 1.5, 1, 0.016, j + 1, 0.8, 0.6)
			k.block(at + Vector3(0, 1.08, 0), Vector3(0.13, 0.34, 0.085), plank, PLANKS, turn, 0.014, 1.5, 0, 0.018, j + 2)
		else:
			k.block(at + Vector3(0, 0.55, 0), Vector3(0.156, 1.3, 0.09), plank, PLANKS, turn, 0.014, 1.5, 1, 0.004, j + 1)
	for y: float in [0.24, 0.62, 0.98]:
		k.block(mid + Vector3(0, y, 0), Vector3(0.8, 0.075, 0.125), iron, IRON, turn, 0.014, 1.0, 2)
		for j in 5:
			for s: float in [-1.0, 1.0]:
				k.ball(p.lerp(q, 0.18 + j * 0.16) + Vector3(0, y, 0) + turn.z * s * 0.066, 0.024, Color(1.5, 1.5, 1.55), IRON, Vector3.ONE, 6, 0.8, 3)
	# The arch: seven wedges, with the walls carried up over them.
	for s: float in [-1.0, 1.0]:
		for j in 7:
			var a := lerpf(-1.28, 1.28, j / 6.0)
			var at := mid + turn * Vector3(sin(a) * 0.42, 0.88 + cos(a) * 0.36, s * 0.155)
			k.block(at, Vector3(0.17, 0.17 if j != 3 else 0.23, 0.07), Color(1.08, 1.07, 1.03) * (0.92 + 0.16 * rnd(j)), ROCK, turn * Basis(Vector3.BACK, -a), 0.02, 1.2, 0, 0.005, j + 2)
	k.block(mid + Vector3(0, 1.53, 0), Vector3(0.9, 0.5, 0.3), Color.WHITE, STONE, turn, 0.02, 1.45, 0, 0.0, 5)
	_crenels(p.lerp(q, 0.02), p.lerp(q, 0.98), 1.77, 0.34, worn)
	for x: Vector3 in [p, q]:
		_drum(x)


func _drum(x: Vector3, tall := 2.1) -> void:
	var foot := x - Vector3(0, 0.12, 0)
	var whole := tall > 2.0
	k.column(foot, tall, 0.25, 0.23, 14, Color(0.72, 0.72, 0.7), STONE, Color(1.04, 1.03, 1.0), 1.45, not whole)
	k.column(foot, 0.36, 0.33, 0.245, 14, Color(0.6, 0.6, 0.58), STONE, Color(0.9, 0.9, 0.87), 1.45)
	if whole:
		k.column(x + Vector3(0, 1.72, 0), 0.09, 0.275, 0.275, 14, Color(0.85, 0.85, 0.82), ROCK, Color(1.15, 1.14, 1.1), 1.3, true)
		k.column(x + Vector3(0, 1.98, 0), 0.12, 0.29, 0.29, 14, Color(0.85, 0.85, 0.82), ROCK, Color(1.1, 1.09, 1.05), 1.3, true)
	for j in 6:
		var a := (j + 0.5) * TAU / 6
		var out := Vector3(cos(a), 0, sin(a))
		var turn := Basis(Vector3.UP.cross(out), Vector3.UP, out)
		if whole:
			k.block(x + out * 0.225 + Vector3(0, 2.18, 0), Vector3(0.15, 0.19, 0.1), Color(1.1, 1.09, 1.05), ROCK, turn, 0.02, 1.2, 1, 0.006, j + 4)
		else:      # broken off: its last courses stand up unevenly
			var up := 0.08 + 0.28 * some(j * 7 + 3)
			k.block(x + out * 0.15 + Vector3(0, tall - 0.14 + up * 0.5, 0), Vector3(0.2, up + 0.06, 0.15), Color(0.95, 0.93, 0.9), ROCK, turn, 0.03, 1.2, 1, 0.02, j + 4)


func _stairs(p: Vector3, q: Vector3, low: Vector3) -> void:
	var out := (low - (p + q) * 0.5).normalized()
	for i in 6:
		var tall := RAMPART * (1.0 - (i + 0.4) / 6.4)
		var wide := 0.34 + i * 0.008   # each step a hair wider than the one above, so their ends aren't level
		var at := (p + q) * 0.5 + out * (0.08 + i * 0.115)
		var turn := _along(p, q)
		k.block(at + Vector3(0, tall * 0.5 - 0.07, 0), Vector3(wide * 2, tall, 0.13), Color.WHITE, STONE, turn, 0.01, 1.45, 1, 0.0, i + 3, 0.65)
		k.block(at + out * 0.012 + Vector3(0, tall - 0.045, 0), Vector3(wide * 2 + 0.04, 0.075, 0.15), Color(1.12, 1.1, 1.05), ROCK, turn, 0.022, 1.2, 0, 0.006, i + 11)


## A slope: a grassed bank along the edge, with the earth showing.
func _bank(p: Vector3, q: Vector3) -> void:
	var side := (q - p).cross(Vector3.UP).normalized() * 0.24
	var foot := Vector3(0, -GROOVE, 0)
	for s: float in [1.0, -1.0]:
		var steps := 5
		var shape := func(t: float, r: float) -> Vector3:
			# Rounded over the top, and sagging here and there.
			var up := 0.21 * sqrt(maxf(0.0, 1.0 - r * r)) * (0.85 + 0.3 * rnd(hash(Vector2i(roundi((p.x + q.x) * 9 + t * 40), roundi((p.z + q.z) * 9)))))
			return p.lerp(q, t) + side * s * r + Vector3(0, up, 0) + foot * r
		for i in steps:
			for j in 3:
				var t0 := float(i) / steps
				var t1 := float(i + 1) / steps
				var a: Vector3 = shape.call(t0, j / 3.0)
				var c: Vector3 = shape.call(t1, j / 3.0)
				var d: Vector3 = shape.call(t1, (j + 1) / 3.0)
				var e: Vector3 = shape.call(t0, (j + 1) / 3.0)
				var quad: Array[Vector3] = [a, c, d, e]
				if s < 0:
					quad.reverse()
				k.sprawl(quad, Color(1.1, 1.06, 0.98) * (1.08 - 0.13 * j), SCRUB if j == 2 else GRASS, 2.0)
	for i in 3:
		_put("tuft_%d" % (1 + i % 2), p.lerp(q, 0.2 + i * 0.3) + Vector3(0, 0.16, 0), Vector3.ONE * 0.7, i * 2.1, Color(1.2, 1.15, 0.9))


func _door(p: Vector3, q: Vector3, wall: int) -> void:
	var paint := Color(1.2, 1.1, 1.0)
	var turn := _along(p, q)
	_wall(p, p.lerp(q, 0.24), 0, ROOM_WALL, 0.13, wall, Color.WHITE)
	_wall(p.lerp(q, 0.76), q, 0, ROOM_WALL, 0.13, wall, Color.WHITE)
	for t: float in [0.26, 0.74]:
		k.block(p.lerp(q, t) + Vector3(0, ROOM_WALL * 0.5, 0), Vector3(ROOM_WALL + 0.12, 0.09, 0.215), paint, OAK, turn * Basis(Vector3.BACK, PI / 2), 0.016, 1.0, 0, 0.004, 3)
	k.block((p + q) * 0.5 + Vector3(0, ROOM_WALL + 0.0, 0), Vector3(0.64, 0.13, 0.235), paint * 1.05, OAK, turn, 0.018, 1.0, 0, 0.005, 5)


# ---------------------------------------------------------------- damage

## A hex that was rampart and has come down.
func _fallen(h: int) -> bool:
	return b.ground[h] == Board.U and board.grid[h] == Board.P


## How near a wall is to giving way: 0 untouched, 1 gone.
func _worn(h: int, i: int) -> float:
	var hits: int = b.wall_hits.get(board.edge_id(h, i), 0)
	return float(hits) / b.wall_hp(board.wall_material(h, i)) if hits else 0.0


## The shot holes themselves, cracks running from them, and what has dropped off. The rest of a battered wall is missing
## stones: `worn` in _rampart, _crenels, _wall and _gate.
func _scars(h: int, i: int, p: Vector3, q: Vector3, hits: int, worn: float, high_h: bool, high_n: bool) -> void:
	# On whichever face an attacker sees: outside the rampart, or the open side of a building.
	var inside := board.centre(h if high_h or board.grid[h] == Board.I else board.nb[h * 6 + i])
	if high_n and not high_h:
		inside = board.centre(board.nb[h * 6 + i])
	var out := ((p + q) * 0.5 - flat(inside)).normalized()
	var rampart := high_h or high_n
	var room := board.grid[h] == Board.I or board.grid[board.nb[h * 6 + i]] == Board.I
	var gate := board.wall_material(h, i) == "gate"
	var tall := RAMPART - 0.2 if rampart else (ROOM_WALL - 0.12 if room else 0.42)
	var face := 0.012 if rampart else (0.068 if room else 0.092)
	var along := (q - p).normalized()
	for j in mini(hits, 7):
		var t := 0.22 + 0.56 * fposmod(j * 0.618 + rnd(h + i) * 0.3, 1.0)
		if not gate:
			var r := minf(0.15 + 0.05 * worn - 0.01 * j, tall * 0.3)
			var at := p.lerp(q, t) + out * (face + 0.004 * j) + Vector3(0, lerpf(r + 0.08, tall - r, fposmod(j * 0.37 + 0.35, 1.0)), 0)
			_crater(at, along, out, r, h * 7 + i + j)
			for s in 1 + int(worn * 3.0):
				_crack(at + out * (0.004 + 0.002 * s), along, r * 0.8, 0.16 + 0.3 * worn, tall, h * 11 + i * 5 + j * 3 + s)
		_stone(p.lerp(q, t) + out * (0.24 + 0.1 * (j % 3)), 0.12 + 0.07 * rnd(h + j), h + j, Color.WHITE)
		if j % 2:
			_dressed(p.lerp(q, 1.0 - t) + out * (0.26 + 0.05 * (j % 3)), 0.05, h * 3 + j)


## Where a shot struck: a ragged dish with a broken lip, black at the bottom and freshly chipped round the rim.
func _crater(at: Vector3, along: Vector3, out: Vector3, r: float, seed_value: int) -> void:
	var rim: Array[Vector3] = []
	var lip: Array[Vector3] = []
	for j in 9:
		var a := j * TAU / 9
		var way := along * cos(a) + Vector3(0, sin(a), 0)
		var far := r * (0.72 + 0.5 * rnd(seed_value * 11 + j))
		lip.append(at + way * far * 0.62 + out * 0.034)
		rim.append(at + way * far - out * 0.004)
	var uv := func(x: Vector3) -> Vector2: return Vector2(x.dot(along), -x.y) * 0.9
	var soot := Color(0.2, 0.18, 0.18)
	for j in 9:
		var n := (j + 1) % 9
		# The two run opposite ways round if the wall is seen from its other side.
		var a := j if along.cross(Vector3.UP).dot(out) > 0 else n
		var c := n if a == j else j
		k.fan([at + out * 0.006, lip[c], lip[a]], [soot, Color(0.62, 0.58, 0.55), Color(0.62, 0.58, 0.55)], ROCK, uv)
		k.fan([lip[a], lip[c], rim[c], rim[a]], [Color(1.2, 1.18, 1.12), Color(1.2, 1.18, 1.12), Color(0.8, 0.78, 0.75), Color(0.8, 0.78, 0.75)], ROCK, uv)


## A crack, wandering off from the edge of a hole and dying out.
func _crack(at: Vector3, along: Vector3, from: float, long: float, tall: float, seed_value: int) -> void:
	var a := rnd(seed_value) * TAU
	var here := Vector2.from_angle(a) * from
	var wide := 0.026
	var out := along.cross(Vector3.UP)
	var black := Color(0.13, 0.12, 0.12)
	for j in 4:
		a += (rnd(seed_value * 3 + j) - 0.5) * 1.7
		var next := here + Vector2.from_angle(a) * long * 0.25
		next.y = clampf(next.y, 0.04 - at.y, tall - at.y)
		var side := (next - here).orthogonal().normalized()
		var thin := wide * 0.62 if j < 3 else 0.0
		var spots: Array[Vector2] = [here - side * wide, next - side * thin, next + side * thin, here + side * wide]
		var at3 := func(v: Vector2) -> Vector3: return at + along * v.x + Vector3(0, v.y, 0)
		k.fan(spots.map(at3), [black, black, black, black], ROCK, func(v: Vector3) -> Vector2: return Vector2(v.dot(along), -v.y))
		here = next
		wide = thin


## The raw end of a rampart whose neighbour has come down: courses torn off at different lengths, with the rubble that
## filled the middle spilling out.
func _torn(id: int, p: Vector3, q: Vector3, out: Vector3) -> void:
	if out.dot((p + q) * 0.5 - flat(board.centre(id / 6))) < 0:
		out = -out
	var turn := _along(p, q)
	var up := func(y: float, far := 0.0) -> Vector3: return Vector3(0, y, 0) + out * far
	k.panel(q + up.call(-0.1), q + up.call(RAMPART), p + up.call(RAMPART), p + up.call(-0.1), Color(0.5, 0.46, 0.42), EARTH, Color(0.85, 0.8, 0.74), Vector2(rnd(id), rnd(id + 1)), 1.1)
	for row in 5:
		for j in 4:
			var s := id * 7 + row * 4 + j
			# The outer courses hold together longest, and the foot longer than the top.
			var far := 0.06 + 0.26 * some(s) * (1.0 - row * 0.13) + (0.05 if j in [0, 3] else 0.0)
			if rnd(s + 3) < 0.16 and row > 0:
				continue
			k.block(p.lerp(q, 0.13 + j * 0.247) + up.call(0.12 + row * 0.262, far * 0.5 - 0.02), Vector3(0.23, 0.24, snappedf(far, 0.04) + 0.04), Color(1, 0.98, 0.94) * (0.74 + 0.06 * row + 0.16 * some(s + 1)), ROCK, turn, 0.028, 1.3, 0, 0.018, s)
	for j in 9:      # a slope of it at the bottom
		var far := 0.1 + 0.34 * rnd(id + j * 3)
		_stone(p.lerp(q, 0.06 + j * 0.11) + up.call(maxf(0.0, 0.34 - far * 0.9), far), 0.17 + 0.12 * rnd(id * 3 + j), id + j, Color.WHITE)


## What is left standing of a low wall: jagged, and with `gap` open in the middle.
func _broken(p: Vector3, q: Vector3, tall: float, thick: float, swatch: int, paint: Color, id: int, gap := false) -> void:
	var turn := _along(p, q)
	for j in 7:
		var up: float = [1.0, 0.72, 0.36, 0.0, 0.0, 0.42, 0.86][j] if gap else 0.3 + 0.7 * some(id + j * 3)
		if up <= 0.0:
			continue
		up = snappedf(tall * up * (0.86 + 0.28 * some(id + j)), 0.03)
		k.block(p.lerp(q, (j + 0.5) / 7.0) + Vector3(0, up * 0.5 - 0.04, 0), Vector3(0.155, up + 0.08, thick - 0.006 * (j % 2)), paint * (0.92 + 0.16 * some(id + j * 5)), swatch if swatch != STONE else ROCK, turn, 0.028, 1.3, 1, 0.014, id + j, 0.72)


func _breach(h: int, i: int, n: int, p: Vector3, q: Vector3, paint: Color) -> void:
	var id := h * 6 + i
	var kind := board.wall_material(h, i)
	var high := b.ground[h] == Board.P or b.ground[n] == Board.P
	var room := board.grid[h] == Board.I or board.grid[n] == Board.I
	var out := (q - p).cross(Vector3.UP).normalized()
	if kind == "gate":
		_smashed_gate(p, q, out)
	elif not high:
		var swatch := _kind_of_wall(h, n)
		_broken(p, q, ROOM_WALL * 0.9 if room else (0.8 if _fallen(h) or _fallen(n) else 0.5), 0.14, swatch, paint, id, true)
		if swatch == DAUB:      # a snapped post each side, and one across the hole
			_beam(p.lerp(q, 0.06), p.lerp(q, 0.1) + Vector3(0, 0.95, 0), 0.1, Color(1.05, 1, 0.95) * paint, OAK, id)
			_beam(p.lerp(q, 0.94), p.lerp(q, 0.87) + Vector3(0, 0.7, 0), 0.1, Color(1.05, 1, 0.95) * paint, OAK, id + 1)
			_beam(p.lerp(q, 0.3) + out * 0.3 + Vector3(0, 0.04, 0), p.lerp(q, 0.75) - out * 0.1 + Vector3(0, 0.12, 0), 0.09, Color(1.05, 1, 0.95) * paint, OAK, id + 2)
	# The heap it made, to either side.
	var earth := kind == "timber"
	for j in 14:
		var far := (rnd(id * 3 + j) - 0.5) * 0.8
		var at := p.lerp(q, (j + 0.5) / 14.0) + out * far
		at.y = 0.12 * (1.0 - absf(far) * 2.2) - (0.2 if b.ground[h if out.dot(flat(board.centre(h)) - p) * far > 0 else n] == Board.W else 0.03)
		_stone(at, 0.12 + 0.15 * rnd(id * 19 + j), id + j, paint, (DAUB if j % 2 else ASH) if earth else -1)
	if not earth:
		for j in 5:
			var far := (rnd(id * 5 + j) - 0.5) * 0.9
			_dressed(p.lerp(q, 0.12 + j * 0.19) + out * far, 0.05, id + j, paint)


## The towers of a gatehouse with the front knocked out of it, and the door in pieces on the ground.
func _smashed_gate(p: Vector3, q: Vector3, out: Vector3) -> void:
	var turn := _along(p, q)
	_drum(p)
	_drum(q, 1.35)
	for j in 6:
		var flat_out := Basis(Vector3.UP, rnd(j * 7 + 2) * TAU) * Basis(Vector3.RIGHT, PI / 2 + (rnd(j) - 0.5) * 0.35)
		k.block(p.lerp(q, 0.2 + 0.12 * j) + out * (rnd(j * 3 + 1) - 0.5) * 1.1 + Vector3(0, 0.06 + 0.035 * j, 0), Vector3(0.15, 0.5 + 0.4 * some(j), 0.07), PLANK_OAK * (0.85 + 0.3 * some(j + 1)), PLANKS, flat_out, 0.014, 1.5, 0, 0.016, j + 1)
	# One plank still hangs from the hinge, and a strap with it.
	k.block(p.lerp(q, 0.25) + Vector3(0, 0.62, 0), Vector3(0.15, 1.05, 0.08), PLANK_OAK, PLANKS, turn * Basis(Vector3.BACK, -0.16), 0.014, 1.5, 0, 0.02, 3, 0.8, 0.8)
	k.block(p.lerp(q, 0.36) + Vector3(0, 0.88, 0), Vector3(0.42, 0.07, 0.11), Color(1.0, 1.0, 1.05), IRON, turn * Basis(Vector3.BACK, -0.24), 0.014, 1.0, 0, 0.008, 2)
	# The stub of the arch.
	k.block(p.lerp(q, 0.24) + Vector3(0, 1.3, 0), Vector3(0.24, 0.42, 0.28), Color(1, 0.98, 0.95), ROCK, turn, 0.03, 1.3, 0, 0.03, 4)


# ---------------------------------------------------------------- trees

## Six clumps of model trees, reused all over the board and turned to suit.
static func tree_mesh(i: int) -> ArrayMesh:
	if _trees.is_empty():
		for v in 6:
			var t := MeshKit.new()
			for j in 3:
				var a := TAU * (j + 0.35 * rnd(v * 9 + j)) / 3
				var s := 0.82 + 0.34 * rnd(v * 5 + j)
				var fir := (v + j) % 3 == 0
				var g := Color(1.0, 1.05, 1.0) if fir else Color(0.85, 0.98, 0.8).lerp(Color(1.3, 1.08, 0.7), rnd(v * 3 + j))
				t.stamp("pine_%d" % (1 + v % 2) if fir else "oak_%d" % (1 + (v + j) % 3), Transform3D(Basis(Vector3.UP, rnd(v * 7 + j) * TAU) * Basis.from_scale(Vector3.ONE * s), flat(Vector2.from_angle(a) * 0.6)), g)
			_trees.append(t.mesh())
	return _trees[i % 6]


# ---------------------------------------------------------------- roofs

func standing(i: int) -> bool:
	for h: int in board.buildings[i].hexes:
		if b.ground[h] == Board.I:
			return true
	return false


## The lift-off top of one building. Whatever has burnt out is left open to the sky.
func roof_mesh(i: int) -> ArrayMesh:
	k = MeshKit.new()
	var bd: Dictionary = board.buildings[i]
	var hexes := {}
	for h: int in bd.hexes:
		if b.ground[h] == Board.I:
			hexes[h] = true
	var kind: String = bd.kind.get("roof", "thatch")
	if kind == "flat":
		_tower_top(hexes, bd.kind)
	else:
		_pitched(hexes, {"thatch": THATCH, "slate": SLATE, "shingle": SHINGLE}[kind], bd.kind)
	return k.mesh()


func _pitched(hexes: Dictionary, swatch: int, kind: Dictionary) -> void:
	var peak := ROOM_WALL + 0.95
	var eave := ROOM_WALL - 0.02   # any lower and the tops of the walls show through
	for h: int in hexes:
		var c := board.centre(h)
		var top := flat(c, peak + 0.03 * rnd(h))
		for i in 6:
			var a := _eave(h, i, hexes)
			var d := _eave(h, i + 1, hexes)
			var joined := hexes.has(board.nb[h * 6 + i])
			var pa := flat(a, _roof_height(h, i, hexes, eave, peak))
			var pd := flat(d, _roof_height(h, i + 1, hexes, eave, peak))
			var sh := 0.85 + 0.25 * rnd(h * 6 + i)
			var col := Color(sh, sh, sh)
			if joined:
				var m := flat(c + (Board.corner(i) + Board.corner(i + 1)) * 0.5, peak - 0.05)
				# Courses that run straight on over the whole of the top.
				var lie := func(p: Vector3) -> Vector2: return Vector2(p.x, p.z) / 1.25
				k.fan([top, pa, m], [col, col, col], swatch, lie)
				k.fan([top, m, pd], [col, col, col], swatch, lie)
			else:
				k.tri(pd, top, pa, col * 0.92, swatch, Vector2(0, 1), Vector2(0.5, 0), Vector2(1, 1), col * 1.12, col * 0.92)
				# As thick as thatch is, and tucked back under.
				var out := ((pa + pd) * 0.5 - flat(c)).normalized()
				var drop := Vector3(-out.x * 0.05, -0.17 if swatch == THATCH else -0.08, -out.z * 0.05)
				k.quad(pd + drop, pd, pa, pa + drop, col * 0.5, swatch, col * 0.85, Rect2(0, 0.75, 1, 0.24) if swatch == THATCH else Rect2())
	var at := func(key: String) -> Vector3: return flat(board.centre(board.hex(kind[key][0], kind[key][1])), peak)
	if kind.has("spire") and hexes.has(board.hex(kind.spire[0], kind.spire[1])):
		var p: Vector3 = at.call("spire")
		k.box(p + Vector3(0, 0.1, 0), Vector3(0.6, 1.1, 0.6), Color.WHITE, STONE)
		k.tube(p + Vector3(0, 0.62, 0), p + Vector3(0, 1.9, 0), 0.5, 0.01, 4, Color(1.1, 1.1, 1.15), SLATE, 0.8)
		k.box(p + Vector3(0, 2.02, 0), Vector3(0.05, 0.36, 0.05), Color(1.6, 1.3, 0.5), PLANKS)
		k.box(p + Vector3(0, 2.06, 0), Vector3(0.2, 0.05, 0.035), Color(1.6, 1.3, 0.5), PLANKS)
	if kind.has("chimney") and hexes.has(board.hex(kind.chimney[0], kind.chimney[1])):
		k.box(at.call("chimney") + Vector3(0.3, 0.05, 0.1), Vector3(0.3, 0.75, 0.3), Color(1, 0.9, 0.85), STONE, 0.9)


## Where the roof comes down at one corner of a hex: out past the wall, by the same amount for every
## hex that shares the corner, so the courses meet.
func _eave(h: int, i: int, hexes: Dictionary) -> Vector2:
	var at := board.centre(h) + Board.corner(i)
	var sum := board.centre(h)
	var n := 1
	for j: int in [posmod(i, 6), posmod(i - 1, 6)]:
		var other := board.nb[h * 6 + j]
		if hexes.has(other):
			sum += board.centre(other)
			n += 1
	return at if n == 3 else at + (at - sum / n).normalized() * 0.17


func _roof_height(h: int, i: int, hexes: Dictionary, eave: float, peak: float) -> float:
	# A corner is under cover only when both the other hexes that meet there are roofed too.
	var inside := hexes.has(board.nb[h * 6 + posmod(i, 6)]) and hexes.has(board.nb[h * 6 + posmod(i - 1, 6)])
	return peak - 0.12 if inside else eave


func _tower_top(hexes: Dictionary, kind: Dictionary) -> void:
	var tall := 2.5 if kind.name == "keep" else 1.75
	for h: int in hexes:
		var c := board.centre(h)
		for i in 6:
			var p := flat(c + Board.corner(i))
			var q := flat(c + Board.corner(i + 1))
			k.tri(flat(c, tall), p + Vector3(0, tall, 0), q + Vector3(0, tall, 0), Color(0.95, 0.95, 0.93), FLAGS, Vector2(0.5, 0.5), Vector2(0.5, 0.5) + Board.corner(i) * 0.5, Vector2(0.5, 0.5) + Board.corner(i + 1) * 0.5)
			if hexes.has(board.nb[h * 6 + i]):
				continue
			var y := Vector3(0, ROOM_WALL, 0)
			var up := Vector3(0, tall, 0)
			k.quad(q + y, q + up, p + up, p + y, Color(0.8, 0.8, 0.78), STONE, Color(1.05, 1.05, 1.0))
			_wall(p, q, tall, 0.18, 0.2, STONE, Color.WHITE, true)
			for t: float in [0.2, 0.54, 0.87]:
				_wall(p.lerp(q, t - 0.12), p.lerp(q, t + 0.1), tall + 0.18, 0.22, 0.212, STONE, Color(1.08, 1.08, 1.04))
			var m := p.lerp(q, 0.5)
			var out := (m - flat(c)).normalized() * 0.02
			if tall > 2:
				k.quad(m.lerp(q, 0.16) + out + Vector3(0, 1.6, 0), m.lerp(q, 0.16) + out + Vector3(0, 2.05, 0), m.lerp(p, 0.16) + out + Vector3(0, 2.05, 0), m.lerp(p, 0.16) + out + Vector3(0, 1.6, 0), Color(0.3, 0.28, 0.28), ASH)
	if kind.has("flag"):
		var f := flat(board.centre(board.hex(kind.flag[0], kind.flag[1])), tall)
		k.tube(f, f + Vector3(0, 0.85, 0), 0.5, 0.46, 8, Color.WHITE, STONE, 0.7)
		k.tube(f + Vector3(0, 0.85, 0), f + Vector3(0, 1.8, 0), 0.62, 0.02, 8, Color(1.1, 1.1, 1.15), SLATE, 0.75)
		k.tube(f + Vector3(0, 1.75, 0), f + Vector3(0, 2.6, 0), 0.03, 0.03, 4, Color.WHITE, PLANKS)
		k.sheet(f + Vector3(0, 2.1, 0), f + Vector3(0, 2.55, 0), f + Vector3(0.75, 2.4, 0.1), f + Vector3(0.7, 2.15, 0.14), Color(0.9, 1.3, 2.6), DAUB, Color(1.2, 1.6, 3.0))
