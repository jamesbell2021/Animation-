class_name HordeField
extends RefCounted
## The ground the horde fights over, as numbers: a one-metre grid across Kirkhaven
## (HarbourMap) saying where a creature can stand, how high the ground is there, and for
## every cell which way to go to reach the nearest keeper, or the kirk door.
##
## The way is a flow field: one flood outward from the targets across the whole grid, so
## a hundred and fifty creatures path for the price of one. A barricade's cells are not
## walls in it: they only cost more to cross (the more of it stands, the more). So where
## going round is cheaper the horde flows round, and where it isn't the field leads
## straight through, and whoever arrives there tears at it (Swarm). That is all the
## rule there is for "the horde destroys what you build".

const CELL := 1.0
const RECT := Rect2(-38.0, -39.0, 80.0, 74.0)
const W := 80
const H := 74
## A cell nothing can cross, in the fields.
const FAR := 1 << 28
## What one step costs, straight and on the slant (x10, whole numbers for the flood).
const STEP := 10
const DIAG := 14
## What crossing a built thing costs on top, at full health: about this many metres of
## detour are worth taking before the horde chooses to break through instead.
const BUILT_COST := 220

## 1 where a creature can stand.
var open := PackedByteArray()
## Ground height at each cell's corner ((W + 1) x (H + 1)).
var heights := PackedFloat32Array()
## Extra cost of each cell (what's built there), and whose it is.
var built := PackedInt32Array()
var built_by: Array = []
## Cost to the nearest keeper, and to the kirk door, from each cell.
var to_keepers := PackedInt32Array()
var to_kirk := PackedInt32Array()
## And to the nearest villager in the open, to the sea (whoever has one of them), and to
## the middle of the quay (the villagers coming down from the kirk).
var to_folk := PackedInt32Array()
var to_sea := PackedInt32Array()
var to_quay := PackedInt32Array()
## Open cells with the sea beside them: where they haul themselves up over the quay's
## lip, the pier's sides, the slips and the strand.
var edges: Array[Vector2i] = []
var kirk_cell := Vector2i.ZERO

var _queue := PackedInt32Array()

func _init() -> void:
	open.resize(W * H)
	built.resize(W * H)
	built_by.resize(W * H)
	to_keepers.resize(W * H)
	to_kirk.resize(W * H)
	to_folk.resize(W * H)
	to_folk.fill(FAR)
	to_sea.resize(W * H)
	to_sea.fill(FAR)
	to_quay.resize(W * H)
	to_quay.fill(FAR)
	to_keepers.fill(FAR)
	to_kirk.fill(FAR)
	heights.resize((W + 1) * (H + 1))
	for j in H + 1:
		for i in W + 1:
			var x := RECT.position.x + float(i) * CELL
			var z := RECT.position.y + float(j) * CELL
			heights[j * (W + 1) + i] = Terrain.height_at(x, z)
	for j in H:
		for i in W:
			var p := centre(i, j)
			var ok := HarbourMap.walkable(p.x, p.y) and not HarbourMap._blocked(p.x, p.y)
			open[j * W + i] = 1 if ok else 0
	for j in range(1, H - 1):
		for i in range(1, W - 1):
			if open[j * W + i] == 0:
				continue
			# The sea front only: south of the houses' fronts.
			var p := centre(i, j)
			if p.y < 1.0:
				continue
			# Not out along the pier: the fight belongs on the quay and in the streets, and
			# the tower hides what happens behind it. The slips and the strand, yes.
			if p.y > HarbourMap.QUAY_Z + 3.0 and absf(p.x) < HarbourMap.PIER_HEAD_HALF + 2.0:
				continue
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q := centre(i + d.x, j + d.y)
				if open[(j + d.y) * W + i + d.x] == 0 and Terrain.height_at(q.x, q.y) < Terrain.SEA_LEVEL + 0.2:
					edges.append(Vector2i(i, j))
					break
	var gate := HarbourMap.KIRK_GATE
	kirk_cell = nearest_open(Vector2(HarbourMap.KIRK_AT.x, gate.y - 2.5))

static func centre(i: int, j: int) -> Vector2:
	return Vector2(RECT.position.x + (float(i) + 0.5) * CELL, RECT.position.y + (float(j) + 0.5) * CELL)

static func cell_of(x: float, z: float) -> Vector2i:
	return Vector2i(clampi(int(floor((x - RECT.position.x) / CELL)), 0, W - 1), clampi(int(floor((z - RECT.position.y) / CELL)), 0, H - 1))

func is_open(x: float, z: float) -> bool:
	if not RECT.has_point(Vector2(x, z)):
		return false
	var c := cell_of(x, z)
	return open[c.y * W + c.x] == 1

func nearest_open(p: Vector2) -> Vector2i:
	var c := cell_of(p.x, p.y)
	if open[c.y * W + c.x] == 1:
		return c
	for r in range(1, 14):
		var best := Vector2i(-1, -1)
		var best_d := INF
		for dj in range(-r, r + 1):
			for di in range(-r, r + 1):
				if maxi(absi(di), absi(dj)) != r:
					continue
				var q := c + Vector2i(di, dj)
				if q.x < 0 or q.y < 0 or q.x >= W or q.y >= H or open[q.y * W + q.x] == 0:
					continue
				var d := centre(q.x, q.y).distance_squared_to(p)
				if d < best_d:
					best_d = d
					best = q
		if best.x >= 0:
			return best
	return c

## The ground's height at a point, from the grid (smooth, and cheap enough for a horde).
func height(x: float, z: float) -> float:
	var fx := clampf((x - RECT.position.x) / CELL, 0.0, float(W) - 0.001)
	var fz := clampf((z - RECT.position.y) / CELL, 0.0, float(H) - 0.001)
	var i := int(fx)
	var j := int(fz)
	var u := fx - float(i)
	var v := fz - float(j)
	var k := j * (W + 1) + i
	var a := lerpf(heights[k], heights[k + 1], u)
	var b := lerpf(heights[k + W + 1], heights[k + W + 2], u)
	return lerpf(a, b, v)

# ---- what's built ----

## A built thing takes these cells: `cost` 0 to 1 is how much of it still stands.
func set_built(cells: Array, who: Object, cost: float) -> void:
	for c: Vector2i in cells:
		var k := c.y * W + c.x
		built[k] = int(BUILT_COST * clampf(cost, 0.05, 1.0)) if who != null else 0
		built_by[k] = who

func built_at(x: float, z: float) -> Object:
	if not RECT.has_point(Vector2(x, z)):
		return null
	var c := cell_of(x, z)
	var o: Object = built_by[c.y * W + c.x]
	return o if o != null and is_instance_valid(o) else null

# ---- the flood ----

## Flood `field` outward from the cells given (Dijkstra with a bucket for each cost; the
## costs are small whole numbers, so this is as quick as a plain flood).
func flood(field: PackedInt32Array, sources: Array) -> PackedInt32Array:
	field.fill(FAR)
	var buckets: Array = []
	buckets.resize(64)
	for b in 64:
		buckets[b] = []
	var left := 0
	for s: Vector2i in sources:
		var k := s.y * W + s.x
		if open[k] == 1 and field[k] != 0:
			field[k] = 0
			(buckets[0] as Array).append(k)
			left += 1
	# Circular buckets: every edge costs less than 64 * the bucket's width.
	var width := 8
	var at := 0
	while left > 0:
		var bucket: Array = buckets[at % 64]
		if bucket.is_empty():
			at += 1
			continue
		buckets[at % 64] = []
		for k: int in bucket:
			left -= 1
			var c := field[k]
			if c / width != at:
				continue
			var i := k % W
			var j := k / W
			for n in 8:
				var di: int = [1, -1, 0, 0, 1, 1, -1, -1][n]
				var dj: int = [0, 0, 1, -1, 1, -1, 1, -1][n]
				var ni := i + di
				var nj := j + dj
				if ni < 0 or nj < 0 or ni >= W or nj >= H:
					continue
				var nk := nj * W + ni
				if open[nk] == 0:
					continue
				# No cutting a corner between two closed cells.
				if n >= 4 and (open[j * W + ni] == 0 or open[nj * W + i] == 0):
					continue
				var nc := c + (STEP if n < 4 else DIAG) + built[nk]
				if nc < field[nk]:
					field[nk] = nc
					var slot := nc / width
					(buckets[slot % 64] as Array).append(nk)
					left += 1
	return field

func flood_keepers(points: Array) -> void:
	var src: Array = []
	for p: Vector3 in points:
		src.append(nearest_open(Vector2(p.x, p.z)))
	if src.is_empty():
		src.append(kirk_cell)
	to_keepers = flood(to_keepers, src)

func flood_folk(points: Array) -> void:
	var src: Array = []
	for p: Vector3 in points:
		src.append(nearest_open(Vector2(p.x, p.z)))
	to_folk = flood(to_folk, src)

func flood_sea() -> void:
	to_sea = flood(to_sea, edges)

func flood_quay() -> void:
	to_quay = flood(to_quay, [nearest_open(Vector2(-6.0, 1.5)), nearest_open(Vector2(6.0, 1.5))])

## What a field says from a point (FAR where nothing leads).
func cost_at(field: PackedInt32Array, x: float, z: float) -> int:
	var c := cell_of(x, z)
	return field[c.y * W + c.x]

func flood_kirk() -> void:
	to_kirk = flood(to_kirk, [kirk_cell])

## Which way to go from a point to get nearer the field's target: toward the cheapest
## neighbouring cell, flat. Vector3.ZERO where there's nowhere better.
func downhill(field: PackedInt32Array, x: float, z: float) -> Vector3:
	var c := cell_of(x, z)
	var k := c.y * W + c.x
	var best := field[k]
	if open[k] == 0:
		# Off the grid (in the water, thrown into a wall): make for the nearest open cell.
		var o := nearest_open(Vector2(x, z))
		var t := centre(o.x, o.y) - Vector2(x, z)
		return Vector3(t.x, 0.0, t.y).normalized() if t.length() > 0.05 else Vector3.ZERO
	var bi := 0
	var bj := 0
	for dj in range(-1, 2):
		for di in range(-1, 2):
			if di == 0 and dj == 0:
				continue
			var ni := c.x + di
			var nj := c.y + dj
			if ni < 0 or nj < 0 or ni >= W or nj >= H:
				continue
			var nk := nj * W + ni
			if open[nk] == 0:
				continue
			if di != 0 and dj != 0 and (open[c.y * W + ni] == 0 or open[nj * W + c.x] == 0):
				continue
			if field[nk] < best:
				best = field[nk]
				bi = di
				bj = dj
	if bi == 0 and bj == 0:
		return Vector3.ZERO
	var to := centre(c.x + bi, c.y + bj) - Vector2(x, z)
	return Vector3(to.x, 0.0, to.y).normalized()
