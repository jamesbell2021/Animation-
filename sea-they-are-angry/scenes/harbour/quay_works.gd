class_name QuayWorks
extends RefCounted
## Kirkhaven's sea walls, for looking at (the ground's own shape is HarbourMap's, and is
## not touched): the quay's face, the pier's sides and end, and a cheek wall down each
## side of each slip, in coursed ashlar with a little batter, weed-dark at the tide's
## reach; a coping of big chamfered stones, each its own block; setts on the slips.
##
## The terrain is a 0.45 m grid, so its half-metre drop from the quay to the basin is
## drawn by one or two rows of triangles, lumpy, and up to half a metre out from where
## HarbourMap puts it. The walls stand OUT (0.75 m) from the ground's own edge, far
## enough that none of that shows past them, and the coping reaches back over the gap.
## Everything here is two meshes (walls, coping) and one more for the slips' setts.

## How far the wall's face stands out from the ground's own edge, at the top.
const OUT := 0.75
## The wall leans back this much for each metre it rises.
const BATTER := 0.04
## The coping: how far it oversails the face, how far back over the quay it reaches,
## how thick, and how far it stands over the paving.
const COPE_OVER := 0.06
const COPE_BACK := 1.02
const COPE_T := 0.24
const COPE_UP := 0.11
const CHAMFER := 0.035
const COPE_LEN := 1.25
## The slips' cheek walls: where their faces stand from a slip's centre line, and how
## far their tops stand over the ramp.
const CHEEK_IN := 2.72
const CHEEK_OUT := 3.6
const CHEEK_UP := 0.16
const CHEEK_END := 21.4
## Metres of wall per repeat of the ashlar (four courses to a repeat).
const TILE := 2.2

static var _mat: StandardMaterial3D

## The quay's face (z) and the like, for whatever stands against the walls.
static func face_z() -> float:
	return HarbourMap.QUAY_Z + OUT

static func pier_half() -> float:
	return HarbourMap.PIER_HALF + OUT

static func head_half() -> float:
	return HarbourMap.PIER_HEAD_HALF + OUT

static func head_from() -> float:
	return HarbourMap.PIER_HEAD_FROM - 0.6 - OUT + 0.1

static func pier_end() -> float:
	return HarbourMap.PIER_END + OUT

static func cope_top() -> float:
	return HarbourMap.QUAY_H + COPE_UP

## Ashlar laid by the mesh's own UVs (so its courses lie level), tinted by the vertices.
static func ashlar_mat() -> StandardMaterial3D:
	if _mat == null:
		_mat = Look.textured("ashlar", Color(1.5, 1.5, 1.5), 1.0, 0.86, 1.0)
		_mat.uv1_triplanar = false
		_mat.uv1_scale = Vector3.ONE
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
	return _mat

# The slip's ramp carried on in a straight line (HarbourMap levels it out under water).
static func _ramp(z: float) -> float:
	return HarbourMap.QUAY_H - (HarbourMap.QUAY_H - HarbourMap.SLIP_SEA_H) * (z - HarbourMap.QUAY_Z) / (HarbourMap.SLIP_FOOT - HarbourMap.QUAY_Z)

# The top of a cheek's coping at z.
static func _cheek_top(z: float) -> float:
	return minf(cope_top(), _ramp(z) + CHEEK_UP)

# What the sea has done to the stone at a height: pale and dry above, dark and wet in
# the tide's reach, green-black with weed at the water and below.
static func _tide(y: float) -> Color:
	var sea := Terrain.SEA_LEVEL
	var dry := Color(0.94, 0.93, 0.9)
	var damp := Color(0.52, 0.52, 0.48)
	var weed := Color(0.2, 0.25, 0.14)
	var deep := Color(0.1, 0.14, 0.12)
	if y > sea + 0.75:
		return damp.lerp(dry, clampf((y - sea - 0.75) / 0.5, 0.0, 1.0))
	if y > sea + 0.1:
		return weed.lerp(damp, (y - sea - 0.1) / 0.65)
	return deep.lerp(weed, clampf((y - sea + 0.9) / 1.0, 0.0, 1.0))

static func _vert(st: SurfaceTool, p: Vector3, n: Vector3, t: Vector3, uv: Vector2, col: Color) -> void:
	st.set_normal(n)
	st.set_tangent(Plane(t.x, t.y, t.z, 1.0))
	st.set_uv(uv)
	st.set_color(col)
	st.add_vertex(p)

# A four-sided face, corners anticlockwise from outside: a (low, left), b (low, right),
# c (high, right), d (high, left).
static func _face(st: SurfaceTool, p: Array, uv: Array, col: Array, n: Vector3, t: Vector3) -> void:
	for k: int in [0, 2, 1, 0, 3, 2]:
		_vert(st, p[k] as Vector3, n, t, uv[k] as Vector2, col[k] as Color)

# A wall along `pts` (x, z; the masonry on the left of the way they run, the water on
# the right), its top at `tops`, down to the basin's floor. Corners are mitred.
static func _wall(st: SurfaceTool, pts: PackedVector2Array, tops: PackedFloat32Array) -> void:
	var n := pts.size()
	var bottom := HarbourMap.BASIN - 0.5
	var sea := Terrain.SEA_LEVEL
	var levels := [sea + 1.25, sea + 0.75, sea + 0.1, sea - 0.9, bottom]
	# Each point's way out (mitred between the two faces that meet there).
	var out := PackedVector2Array()
	for i in n:
		var a := Vector2.ZERO
		var b := Vector2.ZERO
		if i > 0:
			var t := (pts[i] - pts[i - 1]).normalized()
			a = Vector2(-t.y, t.x)
		if i < n - 1:
			var t := (pts[i + 1] - pts[i]).normalized()
			b = Vector2(-t.y, t.x)
		if a == Vector2.ZERO:
			a = b
		if b == Vector2.ZERO:
			b = a
		out.append((a + b) / (1.0 + a.dot(b)))
	var run := 0.0
	for i in n - 1:
		var t2 := (pts[i + 1] - pts[i]).normalized()
		var length := pts[i].distance_to(pts[i + 1])
		var normal := Vector3(-t2.y, BATTER, t2.x).normalized()
		var along := Vector3(t2.x, 0.0, t2.y)
		var hi := [tops[i], tops[i + 1]]
		for row in levels.size():
			var lo := [minf(float(levels[row]), tops[i]), minf(float(levels[row]), tops[i + 1])]
			if hi[0] - lo[0] > 0.001 or hi[1] - lo[1] > 0.001:
				var p := []
				var uv := []
				var col := []
				for c: Array in [[0, lo[0]], [1, lo[1]], [1, hi[1]], [0, hi[0]]]:
					var k: int = i + int(c[0])
					var y: float = c[1]
					var q := pts[k] + out[k] * BATTER * (tops[k] - y)
					p.append(Vector3(q.x, y, q.y))
					uv.append(Vector2((run + length * float(c[0])) / TILE, -y / TILE))
					col.append(_tide(y))
				_face(st, p, uv, col, normal, along)
			hi = lo
		run += length

# One coping stone: a block from (x0, z0) to (x1, z1) on plan, COPE_T thick, its top
# edges chamfered; `top` gives the height of its top at a point (a slip's cheek slopes).
static func _cope(st: SurfaceTool, x0: float, x1: float, z0: float, z1: float, top: Callable, tint: float) -> void:
	var c := CHAMFER
	var col := Color(tint, tint, tint * 0.97)
	var side := Color(tint * 0.86, tint * 0.86, tint * 0.83)
	var outer := [Vector2(x0, z1), Vector2(x1, z1), Vector2(x1, z0), Vector2(x0, z0)]
	var inner := [Vector2(x0 + c, z1 - c), Vector2(x1 - c, z1 - c), Vector2(x1 - c, z0 + c), Vector2(x0 + c, z0 + c)]
	var up: Array[Vector3] = []
	var mid: Array[Vector3] = []
	var low: Array[Vector3] = []
	for k in 4:
		var o: Vector2 = outer[k]
		var i2: Vector2 = inner[k]
		var y: float = top.call(o.x, o.y)
		up.append(Vector3(i2.x, y, i2.y))
		mid.append(Vector3(o.x, y - c, o.y))
		low.append(Vector3(o.x, y - COPE_T, o.y))
	var tn := (up[1] - up[0]).cross(up[3] - up[0]).normalized()
	if tn.y < 0.0:
		tn = -tn
	var uvs := []
	for k in 4:
		uvs.append(Vector2(up[k].x, up[k].z) / 1.4)
	_face(st, [up[0], up[1], up[2], up[3]], uvs, [col, col, col, col], tn, Vector3.RIGHT)
	for k in 4:
		var k1 := (k + 1) % 4
		var edge: Vector3 = mid[k1] - mid[k]
		var fn := Vector3(-edge.z, 0.0, edge.x).normalized()
		var cn := (fn + Vector3.UP).normalized()
		var et := edge.normalized()
		var u0 := float(k) * 0.37
		var u1 := u0 + edge.length() / 1.4
		_face(st, [mid[k], mid[k1], up[k1], up[k]], [Vector2(u0, 0.05), Vector2(u1, 0.05), Vector2(u1, 0.0), Vector2(u0, 0.0)], [col, col, col, col], cn, et)
		_face(st, [low[k], low[k1], mid[k1], mid[k]], [Vector2(u0, 0.2), Vector2(u1, 0.2), Vector2(u1, 0.05), Vector2(u0, 0.05)], [side, side, side, side], fn, et)

# A run of coping stones along a straight, level or sloping edge: from `a` to `b` (x, z)
# along the face, `back` deep behind it (to the left of the way a to b runs).
static func _cope_run(st: SurfaceTool, a: Vector2, b: Vector2, back: float, over: float, top: Callable, rng: RandomNumberGenerator) -> void:
	var total := a.distance_to(b)
	if total < 0.05:
		return
	var t := (b - a) / total
	var out := Vector2(-t.y, t.x)
	var count := maxi(1, roundi(total / COPE_LEN))
	# Every stone its own length, the joints a finger wide.
	var cuts := PackedFloat32Array([0.0])
	for i in range(1, count):
		cuts.append((float(i) + rng.randf_range(-0.22, 0.22)) / float(count) * total)
	cuts.append(total)
	for i in count:
		var p := a + t * (cuts[i] + 0.008)
		var q := a + t * (cuts[i + 1] - 0.008)
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for c: Vector2 in [p - out * back, p + out * over, q - out * back, q + out * over]:
			lo = Vector2(minf(lo.x, c.x), minf(lo.y, c.y))
			hi = Vector2(maxf(hi.x, c.x), maxf(hi.y, c.y))
		_cope(st, lo.x, hi.x, lo.y, hi.y, top, rng.randf_range(0.58, 0.74))

# The square stone where two coped faces meet at `at`; `n1` and `n2` are the ways out of
# the two faces.
static func _cope_corner(st: SurfaceTool, at: Vector2, n1: Vector2, n2: Vector2, top: Callable, rng: RandomNumberGenerator) -> void:
	var lo := Vector2.ZERO
	var hi := Vector2.ZERO
	for n: Vector2 in [n1, n2]:
		var p := at - n * COPE_BACK
		var q := at + n * COPE_OVER
		if absf(n.x) > 0.5:
			lo.x = minf(p.x, q.x) + 0.008
			hi.x = maxf(p.x, q.x) - 0.008
		else:
			lo.y = minf(p.y, q.y) + 0.008
			hi.y = maxf(p.y, q.y) - 0.008
	_cope(st, lo.x, hi.x, lo.y, hi.y, top, rng.randf_range(0.6, 0.72))

# Coping all the way along a path of square corners (as _wall's `pts`).
static func _cope_path(st: SurfaceTool, pts: PackedVector2Array, top: Callable, rng: RandomNumberGenerator, from_trim: float = 0.0, to_trim: float = 0.0) -> void:
	var n := pts.size()
	for i in n - 1:
		var t := (pts[i + 1] - pts[i]).normalized()
		var out := Vector2(-t.y, t.x)
		var length := pts[i].distance_to(pts[i + 1])
		var s0 := from_trim
		var s1 := length - to_trim
		if i > 0:
			var tp := (pts[i] - pts[i - 1]).normalized()
			# A turn to the right is an inside corner (the water in the angle).
			var inside := tp.x * t.y - tp.y * t.x > 0.0
			s0 = COPE_OVER if inside else COPE_BACK
		if i < n - 2:
			var tn := (pts[i + 2] - pts[i + 1]).normalized()
			var inside := t.x * tn.y - t.y * tn.x > 0.0
			s1 = length - (COPE_OVER if inside else COPE_BACK)
			_cope_corner(st, pts[i + 1], out, Vector2(-tn.y, tn.x), top, rng)
		_cope_run(st, pts[i] + t * s0, pts[i] + t * s1, COPE_BACK, COPE_OVER, top, rng)

## Build the lot as children of `parent`.
static func build(parent: Node3D) -> void:
	var root := Node3D.new()
	root.name = "QuayWorks"
	parent.add_child(root)
	var walls := SurfaceTool.new()
	walls.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cope := SurfaceTool.new()
	cope.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1798
	var f := face_z()
	var ph := pier_half()
	var hh := head_half()
	var hf := head_from()
	var pe := pier_end()
	var wt := cope_top() - COPE_T + 0.01
	var level := func(_x: float, _z: float) -> float: return cope_top()
	var s0 := float(HarbourMap.SLIPS[0])
	var s1 := float(HarbourMap.SLIPS[1])
	# The quay's face in three runs, the middle one out round the pier and back.
	var west := PackedVector2Array([Vector2(HarbourMap.WEST - 9.0, f), Vector2(s0 - CHEEK_OUT, f)])
	var mid := PackedVector2Array([Vector2(s0 + CHEEK_OUT, f), Vector2(-ph, f), Vector2(-ph, hf), Vector2(-hh, hf), Vector2(-hh, pe),
		Vector2(hh, pe), Vector2(hh, hf), Vector2(ph, hf), Vector2(ph, f), Vector2(s1 - CHEEK_OUT, f)])
	# The quay ends where the ground begins to fall to the strand, and returns inland.
	var east_x := HarbourMap.STRAND_X - 0.25
	var east := PackedVector2Array([Vector2(s1 + CHEEK_OUT, f), Vector2(east_x, f), Vector2(east_x, HarbourMap.QUAY_Z - 1.6)])
	for path: PackedVector2Array in [west, mid, east]:
		var tops := PackedFloat32Array()
		for i in path.size():
			tops.append(wt)
		_wall(walls, path, tops)
	_cope_path(cope, west, level, rng, 0.0, COPE_OVER)
	_cope_path(cope, mid, level, rng, COPE_OVER, COPE_OVER)
	_cope_path(cope, east, level, rng, COPE_OVER, 0.0)
	# The slips' cheeks: a wall each side, its top falling with the ramp to the water
	# and under it; the face to the ramp, the end, and the face to the basin.
	for s: float in [s0, s1]:
		for side: float in [-1.0, 1.0]:
			var x_in := s + side * CHEEK_IN
			var x_out := s + side * CHEEK_OUT
			var z0 := HarbourMap.QUAY_Z - 0.28
			var path := PackedVector2Array([Vector2(x_in, z0), Vector2(x_in, CHEEK_END), Vector2(x_out, CHEEK_END), Vector2(x_out, f - 0.05)])
			if side < 0.0:
				path.reverse()
			var tops := PackedFloat32Array()
			for p: Vector2 in path:
				tops.append(_cheek_top(p.y) - COPE_T + 0.01)
			_wall(walls, path, tops)
			var slope := func(_x: float, z: float) -> float: return _cheek_top(z)
			var a := Vector2(x_in - side * 0.04, z0)
			var b := Vector2(x_in - side * 0.04, CHEEK_END)
			if side < 0.0:
				_cope_run(cope, b, a, CHEEK_OUT - CHEEK_IN + 0.1, 0.0, slope, rng)
			else:
				_cope_run(cope, a, b, CHEEK_OUT - CHEEK_IN + 0.1, 0.0, slope, rng)
	var wm := MeshInstance3D.new()
	wm.name = "Walls"
	wm.mesh = walls.commit()
	wm.material_override = ashlar_mat()
	root.add_child(wm)
	var cm := MeshInstance3D.new()
	cm.name = "Coping"
	cope.index()
	cm.mesh = cope.commit()
	cm.material_override = HarbourProps.dressed()
	root.add_child(cm)
	_slips(root)
	_pier_shoulders(root)
	# Rock armour tipped against the quay's end, where its face gives way to the strand.
	var arng := RandomNumberGenerator.new()
	arng.seed = 77
	for i in 9:
		var x := east_x + 0.5 + arng.randf_range(0.0, 2.6)
		var z := HarbourMap.QUAY_Z + arng.randf_range(-0.2, 2.4)
		var sz := arng.randf_range(0.7, 1.3)
		Look.rock(root, 900 + i, Vector3(sz * 1.2, sz, sz), Vector3(x, Terrain.height_at(x, z) + sz * 0.12, z), Terrain.WHIN.lerp(Terrain.WHIN_DARK, arng.randf()), 0.15)

# Setts down each slip, between its cheeks: dry and pale at the head, dark and wet
# lower, green with slime at the water and under it.
static func _slips(root: Node3D) -> void:
	var sheet := Paving.Sheet.new()
	var normal := Vector3(0.0, HarbourMap.SLIP_FOOT - HarbourMap.QUAY_Z, HarbourMap.QUAY_H - HarbourMap.SLIP_SEA_H).normalized()
	for s: float in HarbourMap.SLIPS:
		var nx := 12
		var nz := 28
		var ids := PackedInt32Array()
		for j in nz + 1:
			var z := lerpf(HarbourMap.QUAY_Z, HarbourMap.SLIP_FOOT + 0.2, float(j) / float(nz))
			var y := _ramp(z) + 0.03
			for i in nx + 1:
				var x := s + lerpf(-CHEEK_IN, CHEEK_IN, float(i) / float(nx))
				var wob := sin(x * 2.1 + z * 0.7) * 0.12
				var dry := clampf((y - Terrain.SEA_LEVEL - 0.25 + wob) / 0.9, 0.0, 1.0)
				var slime := 1.0 - clampf((y - Terrain.SEA_LEVEL + 0.1 + wob) / 0.5, 0.0, 1.0)
				var c := Color(0.5, 0.5, 0.48).lerp(Color(0.95, 0.94, 0.9), dry).lerp(Color(0.22, 0.3, 0.14), slime * 0.85)
				# Darker in under the cheeks, where the weed holds.
				c = c * lerpf(0.72, 1.0, clampf((CHEEK_IN - absf(x - s)) / 0.5, 0.0, 1.0))
				ids.append(sheet.point(Vector3(x, y, z), Vector2(x, z) / Paving.SETT_TILE, Paving._pack(c), normal, Vector3.RIGHT))
		for j in nz:
			for i in nx:
				var a := j * (nx + 1) + i
				sheet.quad(ids[a], ids[a + 1], ids[a + nx + 2], ids[a + nx + 1])
	root.add_child(sheet.commit("SlipSetts", Paving.sett_mat()))

# The pier's deck carried out to the coping where the stem widens to the head (the
# ground's own corner there is a slope, and stands in from the walls).
static func _pier_shoulders(root: Node3D) -> void:
	var sheet := Paving.Sheet.new()
	var y := HarbourMap.QUAY_H + Paving.SETT_LIFT - 0.004
	var col := Paving._pack(Color(0.72, 0.72, 0.7))
	var rects := []
	var z0 := head_from() + COPE_BACK - 0.06
	for side: float in [-1.0, 1.0]:
		var x0 := side * (HarbourMap.PIER_HALF - 0.15)
		var x1 := side * (head_half() - COPE_BACK + 0.06)
		rects.append(Rect2(minf(x0, x1), z0, absf(x1 - x0), HarbourMap.PIER_HEAD_FROM - 0.1 - z0))
	for r: Rect2 in rects:
		var ids := PackedInt32Array()
		for p: Vector2 in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
			ids.append(sheet.point(Vector3(p.x, y, p.y), p / Paving.BLOCK_TILE, col))
		sheet.quad(ids[0], ids[1], ids[2], ids[3])
	root.add_child(sheet.commit("PierEdge", Paving.block_mat()))
