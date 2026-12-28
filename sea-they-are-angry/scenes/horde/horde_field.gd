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
## The same, for the big ones: by the wide ways, where there are any.
var to_big := PackedInt32Array()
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
## The sea front in stretches, west to east, each the reaches of it (Reach) they can come up
## between the bollards and the boats.
var fronts: Array[Array] = []
## How far each cell is from whatever can't be walked on (metres, 4 at the most), and which
## way is away from it.
var room := PackedFloat32Array()
## What it costs a big one to go through each cell, by how narrow it is there.
var tight := PackedInt32Array()
var off := PackedVector2Array()
# Whether the quay's granite lip runs across this column of cells (it stands proud of the paving).
var _coped := PackedByteArray()
# How many cells have something built on them.
var _built_on := 0

## Part of the sea front with nothing in the way: from x to x, up the quay's wall or up a slope.
class Reach extends RefCounted:
	var from := 0.0
	var to := 0.0
	var wall := true
	## Where they stand when they're up (z).
	var top := 0.0
	var front := 0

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
			# Close in by the walls and down the narrowest close: nowhere a keeper can stand
			# may be out of their reach. (The boats and the quay's furniture are closed by
			# their own bodies: HordeMain._close_solids.)
			var ok := HarbourMap.walkable(p.x, p.y) and not HarbourMap.walled(p.x, p.y, 0.42) and not HarbourMap._under(HarbourMap.extra_solids, p.x, p.y, 0.5)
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
	_coped.resize(W)
	for i in W:
		var x := RECT.position.x + (float(i) + 0.5) * CELL
		_coped[i] = 1 if Terrain.height_at(x, HarbourMap.QUAY_Z + 1.5) < Terrain.SEA_LEVEL - 1.0 else 0
	survey()

static func centre(i: int, j: int) -> Vector2:
	return Vector2(RECT.position.x + (float(i) + 0.5) * CELL, RECT.position.y + (float(j) + 0.5) * CELL)

static func cell_of(x: float, z: float) -> Vector2i:
	return Vector2i(clampi(int(floor((x - RECT.position.x) / CELL)), 0, W - 1), clampi(int(floor((z - RECT.position.y) / CELL)), 0, H - 1))

## Which way, and how far, something that needs this much room round its middle has to go to be
## clear of the walls and the posts. It changes little by little from one square to the next,
## and halfway between two walls it's nothing. (It was all one way this side of a line and all
## the other way that side: a crab in a gap it hardly fitted swung to and fro across it, ten
## times a second, and everything round it was shoved about.)
func squeeze(at: Vector3, need: float) -> Vector3:
	var x := (at.x - RECT.position.x) / CELL - 0.5
	var z := (at.z - RECT.position.y) / CELL - 0.5
	var i := floori(x)
	var j := floori(z)
	var out := Vector2.ZERO
	var of := 0.0
	for b in [j, j + 1]:
		for a in [i, i + 1]:
			if a < 0 or b < 0 or a >= W or b >= H:
				continue
			var k: int = b * W + a
			if open[k] != 1:
				continue
			var share := (1.0 - absf(x - float(a))) * (1.0 - absf(z - float(b)))
			of += share
			if room[k] < need:
				out += off[k] * minf(need - room[k], 0.5) * share
	return Vector3(out.x, 0.0, out.y) / of if of > 0.05 else Vector3.ZERO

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
	if z > LIP.x - 1.3 and z < LIP.x and _coped[i] == 1:
		# Up on the lip.
		return maxf(lerpf(a, b, v), HarbourMap.QUAY_H) + QuayWorks.COPE_UP * smoothstep(LIP.x - 1.3, LIP.x - 1.05, z)
	return lerpf(a, b, v)

## The quay's lip: how far out it is (z) and how high it stands (y).
static var LIP := Vector2(QuayWorks.face_z() + QuayWorks.COPE_OVER, QuayWorks.cope_top())

# ---- the shore ----

# The sea front, sorted into stretches with nothing in the way, and those into fronts.
func _survey_shore() -> void:
	fronts = []
	var tops := {}
	for e in edges:
		if not tops.has(e.x) or e.y > int(tops[e.x]):
			tops[e.x] = e.y
	var cols := tops.keys()
	cols.sort()
	var was: Reach = null
	var col := -9
	for i: int in cols:
		var c := centre(i, int(tops[i]))
		var wall := c.y < HarbourMap.QUAY_Z
		if wall and height(c.x, LIP.x - 0.3) < LIP.y - 0.1:
			# (The quay falls away to the strand here: there's no wall to climb.)
			continue
		if was == null or i != col + 1 or was.wall != wall:
			var r := Reach.new()
			r.from = c.x - 0.5
			r.wall = wall
			r.top = LIP.x - 0.9 if wall else c.y
			# (A bollard, or a post, doesn't make another front of it.)
			if was == null or was.wall != wall or r.from - was.to > 3.5:
				fronts.append([])
			r.front = fronts.size() - 1
			fronts[-1].append(r)
			was = r
		was.to = c.x + 0.5
		if not wall:
			was.top = minf(was.top, c.y)
		col = i
	# (Where the brae comes down to the end of the quay, it stands higher than the edge they
	# haul themselves over: they stood up in it to the knees, and were on top of it the next
	# moment.)
	for front in fronts:
		for r: Reach in front:
			while r.wall and r.to - r.from > 1.0 and height(r.from, r.top) > LIP.y + 0.04:
				r.from += 0.1
			while r.wall and r.to - r.from > 1.0 and height(r.to, r.top) > LIP.y + 0.04:
				r.to -= 0.1

## Which stretch of the shore this is on, or null.
func reach_at(x: float, z: float) -> Reach:
	for front in fronts:
		for r: Reach in front:
			if x >= r.from - 0.6 and x <= r.to + 0.6 and z > r.top - 2.0:
				return r
	return null

## Places for a rank of them abreast along a front (`girths`: how much room each takes to
## either side): [[x, its Reach, its row], ...], the next row starting when one is full.
## Nowhere `near` any of these points (x, z).
func abreast(front: int, girths: Array, clear_of: Array, near: float, rng: RandomNumberGenerator) -> Array:
	var out: Array = []
	var reaches: Array = fronts[front]
	var long := 0.0
	for r: Reach in reaches:
		long += r.to - r.from + 0.6
	var need := 0.0
	for g: float in girths:
		need += 2.0 * g + 0.2
	var spare := clampf((long - need) / float(girths.size() + 1), 0.0, 1.5)
	var row := 0
	var at := 0
	var x: float = (reaches[0] as Reach).from - 0.4 + rng.randf() * spare
	var tries := 0
	for g: float in girths:
		while tries < 400:
			tries += 1
			var r: Reach = reaches[at]
			var edge := maxf(0.0, g - 0.7)
			var cx := maxf(x + g, r.from + edge)
			if cx > r.to - edge:
				# On to the next stretch, or the next row.
				at += 1
				if at >= reaches.size():
					at = 0
					row += 1
				# (Every other row comes up between the ones before.)
				x = (reaches[at] as Reach).from - 0.4 + rng.randf() * spare + (g if row % 2 == 1 else 0.0)
				continue
			x = cx + g + rng.randf_range(0.06, 0.3) + rng.randf() * spare
			var ok := true
			for p: Vector2 in clear_of:
				if p.distance_to(Vector2(cx, r.top)) < near:
					ok = false
			if ok:
				out.append([cx, r, row])
				break
	return out

# How much room there is about each cell.
func _survey_room() -> void:
	room.resize(W * H)
	off.resize(W * H)
	for k in W * H:
		room[k] = 5.0 if open[k] == 1 else 0.0
	for j in range(1, H - 1):
		for i in range(1, W - 1):
			var k := j * W + i
			if open[k] == 1:
				room[k] = minf(room[k], minf(minf(room[k - 1], room[k - W]) + 1.0, minf(room[k - W - 1], room[k - W + 1]) + 1.414))
	for j in range(H - 2, 0, -1):
		for i in range(W - 2, 0, -1):
			var k := j * W + i
			if open[k] == 1:
				room[k] = minf(room[k], minf(minf(room[k + 1], room[k + W]) + 1.0, minf(room[k + W + 1], room[k + W - 1]) + 1.414))
	for j in range(1, H - 1):
		for i in range(1, W - 1):
			var k := j * W + i
			off[k] = Vector2(room[k + 1] - room[k - 1], room[k + W] - room[k - W]).normalized() if open[k] == 1 else Vector2.ZERO
	tight.resize(W * H)
	for k in W * H:
		room[k] = clampf(room[k] - 0.5, 0.0, 4.0)
		tight[k] = 0 if room[k] > 1.05 else (14 if room[k] > 0.7 else 34)

# ---- what's built ----

## A built thing takes these cells: `cost` 0 to 1 is how much of it still stands.
func set_built(cells: Array, who: Object, cost: float) -> void:
	for c: Vector2i in cells:
		var k := c.y * W + c.x
		built[k] = int(BUILT_COST * clampf(cost, 0.05, 1.0)) if who != null else 0
		if (built_by[k] == null) != (who == null):
			_built_on += 1 if who != null else -1
		built_by[k] = who
		if _ways != null:
			_ways.set_point_weight_scale(c, 1.0 + float(built[k]) / float(STEP))

func built_at(x: float, z: float) -> Object:
	if _built_on <= 0 or not RECT.has_point(Vector2(x, z)):
		return null
	var c := cell_of(x, z)
	var o: Object = built_by[c.y * W + c.x]
	return o if o != null and is_instance_valid(o) else null

# ---- one person's way ----

var _ways: AStarGrid2D

## Somebody's way on foot from one place to another, as the corners of it: straight wherever
## there's nothing between, and round what's been built if there's any way round. (The story's
## paths go by the story's squares, and what's shut on this grid may be open on that one: a
## villager sent at such a corner was turned back from it, and sent at it again, for good.)
func route(from: Vector3, to: Vector3) -> Array:
	if sees(from, to):
		return [to]
	if _ways == null:
		_ways = AStarGrid2D.new()
		_ways.region = Rect2i(0, 0, W, H)
		_ways.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		_ways.update()
		for k in open.size():
			var c := Vector2i(k % W, k / W)
			if open[k] == 0:
				_ways.set_point_solid(c)
			elif built[k] > 0:
				_ways.set_point_weight_scale(c, 1.0 + float(built[k]) / float(STEP))
	var cells := _ways.get_id_path(nearest_open(Vector2(from.x, from.z)), nearest_open(Vector2(to.x, to.z)))
	var way: Array[Vector3] = []
	for c in cells.slice(1):
		var mid := centre(c.x, c.y)
		way.append(Vector3(mid.x, height(mid.x, mid.y), mid.y))
	if way.is_empty():
		return [to]
	way[-1] = to
	var out: Array = []
	var at := from
	var i := 0
	while i < way.size():
		while i + 1 < way.size() and sees(at, way[i + 1]):
			i += 1
		out.append(way[i])
		at = way[i]
		i += 1
	return out

## Whether somebody could walk straight across, with room for their shoulders.
func sees(p: Vector3, q: Vector3) -> bool:
	var way := Vector2(q.x - p.x, q.z - p.z)
	var far := way.length()
	if far < 0.01:
		return true
	way /= far
	var wide := way.orthogonal() * 0.3
	var n := ceili(far / 0.35)
	var here := cell_of(p.x, p.z)
	for i in n + 1:
		var on := Vector2(p.x, p.z) + way * (far * float(i) / float(n))
		for side: Vector2 in [on, on + wide, on - wide]:
			if cell_of(side.x, side.y) != here and (not is_open(side.x, side.y) or built_at(side.x, side.y) != null):
				return false
	return true

# ---- the flood ----

# Where each cell leads: its ways out are _to[_first[k]] up to _to[_first[k + 1]], and what
# each step costs is beside it. Looked up once (survey), so a flood is only sums.
var _first := PackedInt32Array()
var _to := PackedInt32Array()
var _step := PackedInt32Array()
var _job: Job

## Work out which cells lead to which. Call it again if `open` is changed.
func survey() -> void:
	# (A flood may be at it on another thread, by these same lists: they mustn't be pulled out
	# from under it. The furniture on the quay is closed off three ticks after the first of them's
	# asked for, and now and then that was too soon.)
	finish()
	_ways = null
	_survey_room()
	_survey_shore()
	_first.resize(W * H + 1)
	_to.clear()
	_step.clear()
	for j in H:
		for i in W:
			var k := j * W + i
			_first[k] = _to.size()
			if open[k] == 0:
				continue
			for n in 8:
				var ni: int = i + [1, -1, 0, 0, 1, 1, -1, -1][n]
				var nj: int = j + [0, 0, 1, -1, 1, -1, 1, -1][n]
				if ni < 0 or nj < 0 or ni >= W or nj >= H or open[nj * W + ni] == 0:
					continue
				# No cutting a corner between two closed cells.
				if n >= 4 and (open[j * W + ni] == 0 or open[nj * W + i] == 0):
					continue
				_to.append(nj * W + ni)
				_step.append(STEP if n < 4 else DIAG)
	_first[W * H] = _to.size()

## Flood outward from the cells given (Dijkstra with a bucket for each cost; the costs are
## small whole numbers, so this is as quick as a plain flood). It touches nothing but what
## it's handed: it runs beside the game (Job).
static func solve(first: PackedInt32Array, to: PackedInt32Array, step: PackedInt32Array, extra: PackedInt32Array, from: PackedInt32Array) -> PackedInt32Array:
	var cost := PackedInt32Array()
	cost.resize(W * H)
	cost.fill(FAR)
	var buckets: Array[Array] = []
	buckets.resize(64)
	for b in 64:
		buckets[b] = []
	var left := 0
	for k in from:
		if cost[k] != 0:
			cost[k] = 0
			buckets[0].append(k)
			left += 1
	# Circular buckets: every edge costs less than 64 * the bucket's width.
	var width := 8
	var at := 0
	while left > 0:
		var bucket := buckets[at % 64]
		if bucket.is_empty():
			at += 1
			continue
		buckets[at % 64] = []
		left -= bucket.size()
		for k: int in bucket:
			var c := cost[k]
			if c / width != at:
				continue
			for e in range(first[k], first[k + 1]):
				var nk := to[e]
				var nc := c + step[e] + extra[nk]
				if nc < cost[nk]:
					cost[nk] = nc
					buckets[(nc / width) % 64].append(nk)
					left += 1
	return cost

# One flood away from the game's own thread: what it needs, and what it finds. Done on
# that thread, all of the town at once, it made one frame in ten three times as long.
class Job:
	extends RefCounted
	var which := &""
	var first: PackedInt32Array
	var to: PackedInt32Array
	var step: PackedInt32Array
	var extra: PackedInt32Array
	var tight: PackedInt32Array
	var from: PackedInt32Array
	var found: PackedInt32Array
	var task := -1

	func run() -> void:
		if not tight.is_empty():
			for k in tight.size():
				extra[k] += tight[k]
		found = HordeField.solve(first, to, step, extra, from)

## Ask for a field again ("to_keepers", "to_big", "to_folk", "to_kirk", "to_sea"), from these
## points: it's put in place by take() when it's worked out, a frame or two on. (`wide`: for
## the big ones, who'd sooner go round than squeeze through.)
func ask(which: StringName, from: PackedInt32Array, wide: bool = false) -> void:
	finish()
	var job := Job.new()
	job.which = which
	job.first = _first
	job.to = _to
	job.step = _step
	job.extra = built.duplicate()
	if wide:
		job.tight = tight
	job.from = from
	job.task = WorkerThreadPool.add_task(job.run, true, "horde field")
	_job = job

func busy() -> bool:
	return _job != null

## Each tick: the field asked for, once it's ready.
func take() -> void:
	if _job != null and WorkerThreadPool.is_task_completed(_job.task):
		finish()

## Wait for whatever's being worked out (before leaving).
func finish() -> void:
	if _job == null:
		return
	WorkerThreadPool.wait_for_task_completion(_job.task)
	set(_job.which, _job.found)
	_job = null

func _flood(from: PackedInt32Array) -> PackedInt32Array:
	return solve(_first, _to, _step, built, from)

## The open cells nearest these points, to flood from (the kirk's, if there are none).
func cells_near(points: Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	for p: Vector3 in points:
		var c := nearest_open(Vector2(p.x, p.z))
		if open[c.y * W + c.x] == 1:
			out.append(c.y * W + c.x)
	return out

func kirk_cells() -> PackedInt32Array:
	return PackedInt32Array([kirk_cell.y * W + kirk_cell.x])

func sea_cells() -> PackedInt32Array:
	var out := PackedInt32Array()
	for e in edges:
		if open[e.y * W + e.x] == 1:
			out.append(e.y * W + e.x)
	return out

func flood_sea() -> void:
	to_sea = _flood(sea_cells())

func flood_quay() -> void:
	to_quay = _flood(cells_near([Vector3(-6.0, 0.0, 1.5), Vector3(6.0, 0.0, 1.5)]))

## What a field says from a point (FAR where nothing leads).
func cost_at(field: PackedInt32Array, x: float, z: float) -> int:
	var c := cell_of(x, z)
	return field[c.y * W + c.x]

func flood_kirk() -> void:
	to_kirk = _flood(kirk_cells())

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
