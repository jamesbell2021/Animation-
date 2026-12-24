class_name BoardBuilder
extends RefCounted
## Turns the board as it stands right now (burnt, breached and all) into model scenery:
## hex tiles, trees, walls, ramparts, and buildings whose roofs lift off.

enum { GRASS, SCRUB, FOREST, FLAGS, BOARDS, STONE, DAUB, THATCH, SLATE, SHINGLE, WATER, ASH, TABLE, BAIZE, EARTH, PLANKS }

const RAMPART := 1.3      # how high the wall-walks stand
const ROOM_WALL := 1.15   # building walls, low enough to see over with the roof off
const BASE := 0.5         # thickness of the terrain tiles
const TILE := {Board.F: GRASS, Board.C: SCRUB, Board.T: FOREST, Board.I: BOARDS, Board.A: ASH, Board.R: ASH, Board.P: FLAGS, Board.U: EARTH, Board.M: EARTH, Board.W: WATER}
const TINT := {Board.F: Color(0.9, 0.92, 0.84), Board.C: Color(0.98, 0.95, 0.85), Board.T: Color(0.95, 1, 0.9), Board.I: Color(0.9, 0.88, 0.85), Board.A: Color.WHITE,
	Board.R: Color(1.1, 0.95, 0.9), Board.P: Color(1, 1, 0.98), Board.U: Color(1.1, 1.05, 1), Board.M: Color(1.05, 0.98, 0.8), Board.W: Color.WHITE}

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
		_mat.set_shader_parameter("tex", MeshKit.atlas("res://textures/board.png"))
	return _mat


static func ghost_material() -> ShaderMaterial:
	if not _ghost:
		_ghost = material().duplicate()
		_ghost.set_shader_parameter("ghost", true)
	return _ghost


static func water_material() -> ShaderMaterial:
	if not _water:
		_water = material().duplicate()
		# Texels a second. Not a multiple of each other, so that the two directions step in turn.
		_water.set_shader_parameter("scroll", Vector2(0.9, 1.4))
	return _water


func _init(battle: Battle) -> void:
	b = battle
	board = battle.board


static func rnd(seed_value: int) -> float:
	return float(absi(hash(seed_value * 7919 + 13)) % 10007) / 10007.0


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
	k = MeshKit.new(4)
	for h in hexes:
		if b.ground[h] != Board.W:
			_tile(h)
		_sides(h)
		match b.ground[h]:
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
	k = MeshKit.new(4)
	for h in board.hexes:
		if b.ground[h] == Board.W:
			var c := flat(board.centre(h), -0.14)
			for i in 6:
				var p := flat(board.centre(h) + Board.corner(i), -0.14)
				var q := flat(board.centre(h) + Board.corner(i + 1), -0.14)
				k.tri(c, p, q, Color.WHITE, WATER, Vector2(0.5, 0.5), Vector2(0.5, 0.5) + Board.corner(i) * 0.5, Vector2(0.5, 0.5) + Board.corner(i + 1) * 0.5)
	return k.mesh()


func _tile(h: int) -> void:
	var t := b.ground[h]
	var lift := RAMPART if t == Board.P else 0.0
	var swatch: int = TILE[t]
	if t == Board.I and board.material.get(h, "") == "stone" and board.roof_of.get(h, "") == "flat":
		swatch = FLAGS
	var tint: Color = TINT[t]
	var smooth := t == Board.P or t == Board.I
	var spin := int(rnd(h) * 6) if not smooth else 0
	var mid := flat(board.centre(h), lift)
	var c0 := tint * (0.95 + 0.1 * rnd(h + 9))
	for i in 6:
		var p := _corner(h, i)
		var q := _corner(h, i + 1)
		if smooth:
			p.y = 0
			q.y = 0
		p.y += lift
		q.y += lift
		# A darker rim draws the grid without painting lines on the grass.
		var pi := mid.lerp(p, 0.93)
		var qi := mid.lerp(q, 0.93)
		var uv := func(j: int, r: float) -> Vector2: return Vector2(0.5, 0.5) + Board.corner(j + spin) * r * 0.5
		var cp := tint * _shade(p)
		var cq := tint * _shade(q)
		k.tri(mid, pi, qi, c0, swatch, Vector2(0.5, 0.5), uv.call(i, 0.93), uv.call(i + 1, 0.93), cp, cq)
		var dp := cp * 0.62
		var dq := cq * 0.62
		k.tri(pi, q, qi, cp * 0.9, swatch, uv.call(i, 0.93), uv.call(i + 1, 1), uv.call(i + 1, 0.93), dq, cq * 0.9)
		k.tri(pi, p, q, cp * 0.9, swatch, uv.call(i, 0.93), uv.call(i, 1), uv.call(i + 1, 1), dp, dq)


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
			if edge_of_board or b.ground[n] != Board.P:
				var foot := -BASE if edge_of_board else (-0.3 if b.ground[n] == Board.W else -0.15)
				k.quad(flat(Vector2(q.x, q.z), foot), flat(Vector2(q.x, q.z), RAMPART), flat(Vector2(p.x, p.z), RAMPART), flat(Vector2(p.x, p.z), foot), Color(0.62, 0.62, 0.6), STONE, Color(1.05, 1.05, 1))
		elif edge_of_board:
			var up := Vector3(0, top, 0)
			k.quad(flat(Vector2(q.x, q.z), -BASE), q + up, p + up, flat(Vector2(p.x, p.z), -BASE), Color(0.7, 0.66, 0.6), EARTH, Color(1, 0.95, 0.85))
		elif t != Board.W and b.ground[n] == Board.W:
			k.quad(flat(Vector2(q.x, q.z), -0.3), q, p, flat(Vector2(p.x, p.z), -0.3), Color(0.5, 0.5, 0.45), EARTH, Color(0.95, 0.95, 0.8))


# ---------------------------------------------------------------- things on the ground

func _around(h: int, i: int, count: int, r0: float, r1: float) -> Vector3:
	var a := TAU * (i + rnd(h * 31 + i) * 0.7) / count
	return flat(board.centre(h) + Vector2.from_angle(a) * lerpf(r0, r1, rnd(h * 17 + i * 3)))


func _tufts(h: int) -> void:
	for i in 7:
		var p := _around(h, i, 7, 0.58, 0.78)
		var s := 0.14 + 0.14 * rnd(h * 5 + i)
		var c := [Color(0.62, 0.72, 0.3), Color(0.85, 0.7, 0.35), Color(0.5, 0.6, 0.28)][int(rnd(h + i * 11) * 3)] as Color
		k.ball(p + Vector3(0, s * 0.4, 0), s, c * 1.25, SCRUB if i % 3 else GRASS, Vector3(1.1, 0.9, 1.1), 5, 0.5, 2)


func _stumps(h: int) -> void:
	for i in 4:
		var p := _around(h, i, 4, 0.5, 0.75)
		var tall := 0.15 + 0.5 * rnd(h * 3 + i) * float(board.grid[h] == Board.T)
		k.tube(p, p + Vector3((rnd(h + i) - 0.5) * 0.15, tall + 0.08, 0), 0.06, 0.02, 4, Color(0.55, 0.5, 0.48), ASH, 0.7, false)


## Broken masonry, kept to the rim so that a figure can still stand in the middle.
func _rubble(h: int) -> void:
	for i in 9:
		var p := _around(h, i, 9, 0.4, 0.8)
		var s := 0.12 + 0.2 * rnd(h * 13 + i)
		k.box(p + Vector3(0, s * 0.3, 0), Vector3(s * 1.4, s, s), Color(1, 0.98, 0.94), STONE, 0.8, Basis.from_euler(Vector3(rnd(h + i) * 0.7, rnd(h * 2 + i) * TAU, rnd(h * 3 + i) * 0.6)), 0.6)


func _ruin(h: int) -> void:
	for i in 3:
		var p := _around(h, i, 3, 0.45, 0.7)
		var q := _around(h, i + 1, 3, 0.3, 0.7)
		k.tube(p + Vector3(0, 0.04, 0), q + Vector3(0, 0.25 + 0.5 * rnd(h + i), 0), 0.06, 0.05, 4, Color(0.6, 0.52, 0.48), ASH, 0.7)


## Wooden screens along the side that faces the castle.
func _mantlets(h: int) -> void:
	var c := board.centre(h)
	for i: int in [3, 4, 5]:
		var p := flat(c + Board.corner(i) * 0.86)
		var q := flat(c + Board.corner(i + 1) * 0.86)
		var tall := Vector3(0, 0.62, 0)
		var lean := flat((Board.corner(i) + Board.corner(i + 1)).normalized() * 0.12)
		k.sheet(p.lerp(q, 0.04), p.lerp(q, 0.04) + tall + lean, p.lerp(q, 0.96) + tall + lean, p.lerp(q, 0.96), Color(0.8, 0.78, 0.7), PLANKS, Color.WHITE)
		var m := p.lerp(q, 0.5)
		k.tube(m - lean * 3.2, m + tall * 0.8 + lean * 0.7, 0.035, 0.035, 4, Color(0.9, 0.8, 0.7), PLANKS, 0.7, false)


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
	var charred := b.ground[h] == Board.R or b.ground[n] == Board.R
	var paint := Color(0.42, 0.36, 0.34) if charred else Color.WHITE
	match e:
		Board.WALL:
			if high_h or high_n:
				if high_h and high_n:
					_wall(p, q, RAMPART, 0.5, 0.12, STONE, paint)
				else:
					_battlement(p, q, flat(board.centre(h if high_h else n)))
			elif board.grid[h] == Board.I or board.grid[n] == Board.I:
				_wall(p, q, 0, ROOM_WALL * (0.55 if charred else 1.0), 0.13, _kind_of_wall(h, n), paint)
			else:
				_wall(p, q, 0, 0.55, 0.16, STONE, paint)
		Board.GATE: _gate(p, q)
		Board.STAIRS:
			if high_h != high_n:
				_stairs(p, q, flat(board.centre(n if high_h else h)))
		Board.SLOPE: _bank(p, q)
		Board.DOOR:
			if not charred and (board.grid[h] == Board.I) != (board.grid[n] == Board.I):
				_door(p, q, _kind_of_wall(h, n))
		Board.BREACH:
			for j in 7:
				var at := p.lerp(q, (j + 0.3 + rnd(h * 7 + j) * 0.4) / 7.0) + flat(Vector2(rnd(h + j) - 0.5, rnd(h * 3 + j) - 0.5) * 0.5)
				var s := 0.14 + 0.2 * rnd(h * 19 + j)
				k.box(at + Vector3(0, s * 0.3, 0), Vector3(s * 1.3, s, s), paint, _kind_of_wall(h, n) if _kind_of_wall(h, n) == STONE else PLANKS, 0.8, Basis.from_euler(Vector3(rnd(j) * 0.8, rnd(h + j) * TAU, 0.3)), 0.6)
			if not (high_h or high_n) and (board.grid[h] == Board.I or board.grid[n] == Board.I):
				_wall(p, p.lerp(q, 0.18), 0, 0.7, 0.13, _kind_of_wall(h, n), paint)
				_wall(p.lerp(q, 0.85), q, 0, 0.45, 0.13, _kind_of_wall(h, n), paint)
	var hits: int = b.wall_hits.get(board.edge_id(h, i), 0)
	if hits > 0:
		_scars(h, i, p, q, hits, high_h, high_n)


## `hangs` is for lintels and parapets that can be seen from below.
func _wall(p: Vector3, q: Vector3, y: float, tall: float, thick: float, swatch: int, paint: Color, hangs := false) -> void:
	var along := (q - p).normalized()
	var mid := (p + q) * 0.5 + Vector3(0, y + tall * 0.5, 0)
	# Walls run three ways, and where two meet at a corner their ends overlap. If their tops were level, the
	# graphics card would pick one or the other afresh every frame and the corner would flicker, so each
	# direction is built a hair taller than the last.
	var hair := 0.012 * posmod(roundi(atan2(along.z, along.x) / (PI / 3)), 3)
	k.box(mid, Vector3(p.distance_to(q) + thick * 0.55, tall + hair * 2.0, thick), paint, swatch, 1.0, Basis(along, Vector3.UP, along.cross(Vector3.UP)), 0.7, hangs)


func _battlement(p: Vector3, q: Vector3, inside: Vector3) -> void:
	var inward := (inside - (p + q) * 0.5).normalized() * 0.098   # just behind the face of the rampart
	inward.y = 0
	_wall(p + inward, q + inward, RAMPART, 0.2, 0.18, STONE, Color(1, 1, 0.97))
	for t: float in [0.2, 0.54, 0.87]:
		_wall(p.lerp(q, t - 0.12) + inward, p.lerp(q, t + 0.1) + inward, RAMPART + 0.2, 0.24, 0.192, STONE, Color(1.08, 1.08, 1.04))


func _gate(p: Vector3, q: Vector3) -> void:
	var up := Vector3(0, 1.25, 0)
	var iron := Color(0.38, 0.36, 0.38)
	k.sheet(p, p + up, q + up, q, Color(0.75, 0.68, 0.6), PLANKS, Color.WHITE)
	for y: float in [0.25, 0.65, 1.05]:
		_wall(p, q, y, 0.09, 0.1, STONE, iron)
	_wall(p.lerp(q, 0.47), p.lerp(q, 0.53), 0, 1.25, 0.12, STONE, iron)
	_wall(p, q, 1.25, 0.6, 0.34, STONE, Color.WHITE, true)
	for t: float in [0.15, 0.5, 0.85]:
		_wall(p.lerp(q, t - 0.04), p.lerp(q, t + 0.04), 1.85, 0.2, 0.352, STONE, Color(1.08, 1.08, 1.04))
	for x: Vector3 in [p, q]:
		k.tube(x - Vector3(0, 0.1, 0), x + Vector3(0, 2.15, 0), 0.24, 0.22, 6, Color.WHITE, STONE, 0.7)


func _stairs(p: Vector3, q: Vector3, low: Vector3) -> void:
	var out := (low - (p + q) * 0.5).normalized()
	for i in 5:
		var tall := RAMPART * (1.0 - (i + 0.5) / 5.5)
		var wide := 0.35 + i * 0.008   # each step a hair wider than the one above, so their ends aren't level
		_wall(p.lerp(q, 0.5 - wide) + out * (0.09 + i * 0.13), p.lerp(q, 0.5 + wide) + out * (0.09 + i * 0.13), 0, tall, 0.14, STONE, Color(1.1, 1.08, 1.02))


## A slope: a grassed bank along the edge, with the earth showing.
func _bank(p: Vector3, q: Vector3) -> void:
	var side := (q - p).cross(Vector3.UP).normalized() * 0.2
	var a := p + Vector3(0, 0.2, 0)
	var c := q + Vector3(0, 0.2, 0)
	k.quad(q + side, c, a, p + side, Color(0.95, 0.85, 0.65), EARTH, Color(1.1, 1.15, 0.8))
	k.quad(p - side, a, c, q - side, Color(0.95, 0.85, 0.65), EARTH, Color(1.1, 1.15, 0.8))
	for s: float in [1.0, -1.0]:
		k.tri(p + side * s, p - side * s, a, Color(0.8, 0.8, 0.6), GRASS)
		k.tri(q - side * s, q + side * s, c, Color(0.8, 0.8, 0.6), GRASS)


func _door(p: Vector3, q: Vector3, wall: int) -> void:
	var paint := Color(0.8, 0.62, 0.45)
	_wall(p, p.lerp(q, 0.24), 0, ROOM_WALL, 0.13, wall, Color.WHITE)
	_wall(p.lerp(q, 0.76), q, 0, ROOM_WALL, 0.13, wall, Color.WHITE)
	for t: float in [0.26, 0.74]:
		_wall(p.lerp(q, t - 0.035), p.lerp(q, t + 0.035), 0, ROOM_WALL + 0.04, 0.2, PLANKS, paint)
	_wall(p.lerp(q, 0.22), p.lerp(q, 0.78), ROOM_WALL - 0.1, 0.16, 0.23, PLANKS, paint, true)


func _scars(h: int, i: int, p: Vector3, q: Vector3, hits: int, high_h: bool, high_n: bool) -> void:
	# On whichever face an attacker sees: outside the rampart, or the open side of a building.
	var inside := board.centre(h if high_h or board.grid[h] == Board.I else board.nb[h * 6 + i])
	if high_n and not high_h:
		inside = board.centre(board.nb[h * 6 + i])
	var out := ((p + q) * 0.5 - flat(inside)).normalized()
	for j in mini(hits, 7):
		var t := 0.16 + 0.68 * fposmod(j * 0.618, 1.0)
		var at := p.lerp(q, t) + out * 0.09 + Vector3(0, 0.3 + 0.7 * fposmod(j * 0.37, 1.0), 0)
		k.ball(at, 0.13, Color(0.25, 0.22, 0.2), ASH, Vector3(1.2, 1, 1.2), 5, 0.9, 2)
		k.box(p.lerp(q, t) + out * (0.25 + 0.1 * (j % 3)) + Vector3(0, 0.05, 0), Vector3(0.16, 0.12, 0.13), Color.WHITE, STONE, 0.8, Basis(Vector3.UP, j * 1.3))


# ---------------------------------------------------------------- trees

## Six clumps of model trees, reused all over the board and turned to suit.
static func tree_mesh(i: int) -> ArrayMesh:
	if _trees.is_empty():
		for v in 6:
			var t := MeshKit.new(4)
			var n := 3
			for j in n:
				var a := TAU * (j + 0.35 * rnd(v * 9 + j)) / n
				var p := flat(Vector2.from_angle(a) * 0.62)
				var s := 0.85 + 0.4 * rnd(v * 5 + j)
				var g := Color(0.75, 1.0, 0.6).lerp(Color(1.15, 1.1, 0.55), rnd(v * 3 + j))
				t.tube(p, p + Vector3(0, 0.5 * s, 0), 0.06, 0.045, 5, Color(1, 0.85, 0.7), PLANKS, 0.6, false)
				if (v + j) % 3 == 0:
					for c in 3:
						t.tube(p + Vector3(0, (0.3 + c * 0.36) * s, 0), p + Vector3(0, (0.82 + c * 0.36) * s, 0), (0.42 - c * 0.1) * s, 0.02, 6, Color(0.55, 0.85, 0.55), GRASS, 0.55, true)
				else:
					t.ball(p + Vector3(0, 0.86 * s, 0), 0.38 * s, g, GRASS, Vector3(1, 0.95, 1), 6, 0.5, 3)
					t.ball(p * 1.12 + Vector3(0.1, 1.2 * s, 0.06), 0.26 * s, g * 1.1, GRASS, Vector3.ONE, 5, 0.65, 3)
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
	k = MeshKit.new(4)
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
				k.tri(top, pa, m, col, swatch, Vector2(0, 0), Vector2(1, 1), Vector2(1, 0))
				k.tri(top, m, pd, col, swatch, Vector2(1, 0), Vector2(0, 0), Vector2(0, 1))
			else:
				k.tri(pd, top, pa, col * 0.9, swatch, Vector2(0, 1), Vector2(0.5, 0), Vector2(1, 1), col * 1.15, col * 0.9)
				var drop := Vector3(0, -0.1, 0)
				k.quad(pd + drop, pd, pa, pa + drop, col * 0.55, swatch, col * 0.8)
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
