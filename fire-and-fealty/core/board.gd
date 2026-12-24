class_name Board
extends RefCounted
## The printed board: terrain, walls and buildings, as they stand before a shot is fired.
##
## Hexes are flat-topped with odd columns shifted down. Each has one integer id into flat
## arrays with a one-hex margin of void all round, so rules can look at any neighbour
## without a bounds check. `hex(c, r)`, `col(h)` and `row(h)` convert.

enum { X, F, C, T, I, A, R, P, U, M, W }  # void, flat, scrub, trees, inside, ash, ruin, rampart, rubble, mantlet, water
enum { NONE, WALL, GATE, STAIRS, SLOPE, DOOR, BREACH }

const TERRAIN := {"X": X, "F": F, "C": C, "T": T, "I": I, "P": P, "M": M, "W": W}
const EDGE_PRIORITY := [["L", WALL], ["G", GATE], ["T", STAIRS], ["S", SLOPE]]
## Neighbour offsets by column parity; k runs clockwise from the lower right.
const NB := [
	[[1, 0], [0, 1], [-1, 0], [-1, -1], [0, -1], [1, -1]],
	[[1, 1], [0, 1], [-1, 1], [-1, 0], [0, -1], [1, 0]],
]
const SQ3 := 1.7320508075688772

var id: String
var name: String
var cols: int
var rows: int
var stride: int
var size: int
var grid := PackedByteArray()
## Every real hex in reading order, which is the order the rules scan the board.
var hexes := PackedInt32Array()
var nb := PackedInt32Array()     # h * 6 + k -> neighbour, or -1 off the margin
var edge := PackedByteArray()    # h * 6 + k -> edge kind
var material := {}               # hex -> "stone" / "timber"
var roof_of := {}                # hex -> roof kind
var building_of := {}            # hex -> index into buildings
var buildings: Array[Dictionary] = []
var regions := {}                # name -> PackedInt32Array

var _lines := {}


func _init(map_id: String) -> void:
	id = map_id
	var m: Dictionary = GameData.maps[map_id]
	name = m.name
	cols = m.cols
	rows = m.rows
	stride = cols + 2
	size = stride * (rows + 2)
	grid.resize(size)
	for r in rows:
		for c in cols:
			grid[hex(c, r)] = TERRAIN[m.grid[r][c]]
	nb.resize(size * 6)
	nb.fill(-1)
	for h in size:
		var c := col(h)
		for k in 6:
			var off: Array = NB[c & 1][k]
			var nc: int = c + off[0]
			var nr: int = row(h) + off[1]
			if nc >= -1 and nc <= cols and nr >= -1 and nr <= rows:
				nb[h * 6 + k] = hex(nc, nr)
	_tidy()
	for r in rows:
		for c in cols:
			if grid[hex(c, r)] != X:
				hexes.append(hex(c, r))
	_build_edges(m.edges)
	_build_regions()
	_build_materials(m.buildings)


func hex(c: int, r: int) -> int:
	return (r + 1) * stride + c + 1


func col(h: int) -> int:
	return h % stride - 1


@warning_ignore("integer_division")
func row(h: int) -> int:
	return h / stride - 1


func hex_name(h: int) -> String:
	return "%s%02d" % [String.chr(65 + col(h)), row(h) + 1]


## Centre of a hex on the table, one unit from centre to corner.
func centre(h: int) -> Vector2:
	return Vector2(1.5 * col(h), SQ3 * (row(h) + (0.5 if col(h) & 1 else 0.0)))


static func corner(k: int) -> Vector2:
	return Vector2.from_angle(PI / 3.0 * k)


func at_point(p: Vector2) -> int:
	var best := -1
	var best_d := 1.0
	var c0 := roundi(p.x / 1.5)
	for c in range(c0 - 1, c0 + 2):
		var r0 := roundi(p.y / SQ3 - (0.5 if c & 1 else 0.0))
		for r in range(r0 - 1, r0 + 2):
			if c < 0 or r < 0 or c >= cols or r >= rows:
				continue
			var d := centre(hex(c, r)).distance_squared_to(p)
			if d < best_d:
				best_d = d
				best = hex(c, r)
	return best if best >= 0 and grid[best] != X else -1


@warning_ignore("integer_division")
func distance(a: int, b: int) -> int:
	var ac := col(a)
	var bc := col(b)
	var az := row(a) - (ac - (ac & 1)) / 2
	var bz := row(b) - (bc - (bc & 1)) / 2
	return maxi(absi(ac - bc), maxi(absi(az - bz), absi((ac + az) - (bc + bz))))


## The hexes a shot crosses, both ends included. Cached: the computer asks for the
## same lines thousands of times in a turn.
@warning_ignore("integer_division")
func line(a: int, b: int) -> PackedInt32Array:
	var cache_key := a * size + b
	if _lines.has(cache_key):
		return _lines[cache_key]
	var out := PackedInt32Array()
	var n := distance(a, b)
	if n == 0:
		out.append(a)
	else:
		var ax := col(a)
		var az := row(a) - (ax - (ax & 1)) / 2
		var bx := col(b)
		var bz := row(b) - (bx - (bx & 1)) / 2
		for i in n + 1:
			var t := float(i) / float(n)
			# The tiny nudge settles lines that run exactly along an edge, always the same way.
			var x := ax + (bx - ax) * t + 1e-6
			var y := (-ax - az) + ((-bx - bz) - (-ax - az)) * t + 2e-6
			var z := az + (bz - az) * t - 3e-6
			var rx := floorf(x + 0.5)
			var ry := floorf(y + 0.5)
			var rz := floorf(z + 0.5)
			var dx := absf(rx - x)
			var dy := absf(ry - y)
			var dz := absf(rz - z)
			if dx > dy and dx > dz:
				rx = -ry - rz
			elif not dy > dz:
				rz = -rx - ry
			var c := int(rx)
			out.append(hex(c, int(rz) + (c - (c & 1)) / 2))
	_lines[cache_key] = out
	return out


func edge_between(a: int, b: int) -> int:
	for k in 6:
		if nb[a * 6 + k] == b:
			return k
	return -1


## One id for an edge whichever side you name it from.
func edge_id(h: int, k: int) -> int:
	return mini(h * 6 + k, nb[h * 6 + k] * 6 + (k + 3) % 6)


func wall_material(h: int, k: int) -> String:
	if edge[h * 6 + k] == GATE:
		return "gate"
	var a: String = material.get(h, "")
	var b: String = material.get(nb[h * 6 + k], "")
	if a == "stone" or b == "stone":
		return "stone"
	if a != "":
		return a
	return b if b != "" else "stone"


## A lone hex ringed by rooms is a room the map-maker missed.
func _tidy() -> void:
	for r in rows:
		for c in cols:
			var h := hex(c, r)
			if grid[h] == I or grid[h] == X:
				continue
			var n := 0
			for k in 6:
				if nb[h * 6 + k] >= 0 and grid[nb[h * 6 + k]] == I:
					n += 1
			if n >= 4:
				grid[h] = I


func _build_edges(src: Dictionary) -> void:
	edge.resize(size * 6)
	var codes := {}
	for k: String in src:
		var cr := k.split(",")
		codes[hex(int(cr[0]), int(cr[1]))] = src[k]
	for h in hexes:
		for k in 6:
			var n := nb[h * 6 + k]
			if n < 0 or grid[n] == X:
				continue
			var mine: String = codes.get(h, "......")[k]
			var theirs: String = codes.get(n, "......")[(k + 3) % 6]
			var kind := NONE
			for p: Array in EDGE_PRIORITY:
				if mine == p[0] or theirs == p[0]:
					kind = p[1]
					break
			if kind == NONE and (grid[h] == I) != (grid[n] == I):
				kind = DOOR
			edge[h * 6 + k] = kind


## Rooms joined without a wall between them.
func _rooms_from(start: int, seen: Dictionary) -> PackedInt32Array:
	var comp := PackedInt32Array()
	var stack: Array[int] = [start]
	seen[start] = true
	while not stack.is_empty():
		var h: int = stack.pop_back()
		comp.append(h)
		for k in 6:
			var n := nb[h * 6 + k]
			if n >= 0 and grid[n] == I and not seen.has(n) and edge[h * 6 + k] != WALL:
				seen[n] = true
				stack.append(n)
	return comp


func _build_regions() -> void:
	var seen := {}
	var barn := PackedInt32Array()
	for h in hexes:
		if grid[h] == I and not seen.has(h):
			var comp := _rooms_from(h, seen)
			if comp.size() > barn.size():
				barn = comp
	var pool := PackedInt32Array()
	for h in hexes:
		if grid[h] == W:
			for k in 6:
				var n := nb[h * 6 + k]
				if n >= 0 and grid[n] != X and grid[n] != W and not pool.has(n):
					pool.append(n)
	regions = {"barn": barn, "keep": barn, "pool": pool}


func _build_materials(kinds: Dictionary) -> void:
	var seen := {}
	for h in hexes:
		if grid[h] == P:
			material[h] = "stone"
		if grid[h] != I or seen.has(h):
			continue
		var comp := _rooms_from(h, seen)
		var kind: Dictionary = kinds.base
		for b: Dictionary in kinds.list:
			if comp.has(hex(b.at[0], b.at[1])):
				kind = b
				break
		for x in comp:
			material[x] = kind.walls
			roof_of[x] = kind.get("roof", "thatch")
			building_of[x] = buildings.size()
		buildings.append({"hexes": comp, "kind": kind})
