class_name RockKit
extends RefCounted
## Rock, cut the way these islands' rock breaks: in beds. A stone is a pile of slabs, each
## a rough many-sided plate with its arrises knocked off, stepped in and out from the one
## under it, the whole tipped a few degrees. Any number of stones are drawn into one mesh
## (one draw call), painted by the vertices: paler on the worn edges, dark in the clefts
## between the beds, moss or turf on what faces the sky, and below the tide's reach black
## and wet with weed on the ledges.

const WEED := Color(0.13, 0.13, 0.05)
const WEED_GREEN := Color(0.17, 0.24, 0.07)
const BARNACLE := Color(0.55, 0.54, 0.48)
## How far above the sea's level the rock stays wet, and how high the weed grows.
const WET_TO := 0.62
const WEED_TO := 0.38

var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()

static func _h(a: int, b: int, c: int = 0) -> float:
	var h := (a * 73856093) ^ (b * 19349663) ^ (c * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	return float((h ^ (h >> 16)) & 0xFFFF) / 65535.0

func is_empty() -> bool:
	return _v.is_empty()

func mesh() -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = _v
	arr[Mesh.ARRAY_NORMAL] = _n
	arr[Mesh.ARRAY_COLOR] = _c
	var m := ArrayMesh.new()
	if not _v.is_empty():
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

## Hang everything drawn so far on `parent` as one mesh.
func build(parent: Node, mesh_name: String, mat: Material = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = mesh_name
	mi.mesh = mesh()
	mi.material_override = mat if mat != null else Look._rock_shared()
	parent.add_child(mi)
	return mi

func _tri(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 0.0000001:
		return
	n = n.normalized()
	_v.append(a)
	_v.append(b)
	_v.append(c)
	_n.append(n)
	_n.append(n)
	_n.append(n)
	_c.append(ca)
	_c.append(cb)
	_c.append(cc)

## A stone. `size` is its whole width, height and depth; `xf` stands it in the world, its
## foot a quarter of its height below its origin. `tide` is the sea's height in the mesh's
## frame (INF: no tide here).
func stone(xf: Transform3D, seed_value: int, size: Vector3, base: Color, moss: float = 0.5, tide: float = INF, sides: int = 0) -> void:
	var beds := clampi(int(round(size.y * 0.75 / 0.75)), 2, 6)
	if sides <= 0:
		sides = 6 if maxf(size.x, size.z) < 0.7 else (8 if maxf(size.x, size.z) < 2.0 else 10)
	var tip := Basis(Vector3(_h(seed_value, 1) - 0.5, 0.0, _h(seed_value, 2) - 0.5).normalized(), 0.05 + 0.13 * _h(seed_value, 3))
	# The outline all its beds share, so that it splits down the same faces.
	var out := PackedFloat32Array()
	var ang := PackedFloat32Array()
	for i in sides:
		ang.append(TAU * (float(i) + 0.85 * (_h(seed_value, i, 5) - 0.5)) / float(sides))
		out.append(0.78 + 0.36 * _h(seed_value, i, 7))
	var gone: Array = []
	for i in sides:
		var g := _h(seed_value, i / 2, 43)
		gone.append([1.0, 1.0 if g < 0.45 else 0.62 + 0.2 * _h(seed_value, i / 2, 47), 0.3 + 0.55 * _h(seed_value, i / 2, 45)])
	var y0 := -0.25 * size.y
	var y1 := 0.5 * size.y
	# Beds of uneven thickness.
	var marks := PackedFloat32Array([0.0])
	var total := 0.0
	for k in beds:
		total += 0.35 + 1.3 * _h(seed_value, k, 11)
		marks.append(total)
	var step := 0.0
	for k in beds:
		var t0 := marks[k] / total
		var t1 := marks[k + 1] / total
		var tm := (t0 + t1) * 0.5
		# Broad at the foot, drawn in toward the top: more so the squatter it is.
		var prof := pow(maxf(0.0, 1.0 - pow(tm, 2.6)), 0.42)
		prof = lerpf(prof, 0.55 + 0.45 * prof, clampf(size.y / maxf(size.x, size.z) - 0.6, 0.0, 1.0))
		# Most beds lie flush with the one below; now and then one has broken back.
		if _h(seed_value, k, 13) > 0.72:
			step += 0.04 + 0.07 * _h(seed_value, k, 14)
		prof *= maxf(0.5, 1.03 - step)
		var slide := Vector3(_h(seed_value, k, 17) - 0.5, 0.0, _h(seed_value, k, 19) - 0.5) * 0.02
		var ya := lerpf(y0, y1, t0)
		var yb := lerpf(y0, y1, t1)
		var th := yb - ya
		var ch := minf(th * 0.14, 0.035)
		var foot := PackedVector3Array()
		var waist := PackedVector3Array()
		var chest := PackedVector3Array()
		var top := PackedVector3Array()
		for i in sides:
			# Whole corners have gone from some height up, along the joints; a chip here and there.
			var corner: Array = gone[i]
			var r: float = out[i] * prof * (0.97 + 0.06 * _h(seed_value, i * 31 + k, 23)) * (0.9 if _h(seed_value, i * 17 + k, 25) > 0.88 else 1.0) * (1.0 if tm < float(corner[2]) else float(corner[1]))
			var d := Vector3(cos(ang[i]) * size.x * 0.5, 0.0, sin(ang[i]) * size.z * 0.5) * r + Vector3(slide.x * size.x, 0.0, slide.z * size.z)
			var in_f := 1.0 - minf(0.12, ch * 0.9 / maxf(0.05, r * minf(size.x, size.z) * 0.5))
			var lift := (_h(seed_value, i, 29 + k) - 0.5) * th * 0.12
			foot.append(xf * (tip * (Vector3(d.x * in_f, ya, d.z * in_f))))
			waist.append(xf * (tip * (Vector3(d.x, ya + ch * 0.8, d.z))))
			chest.append(xf * (tip * (Vector3(d.x * 0.985, yb - ch + lift, d.z * 0.985))))
			top.append(xf * (tip * (Vector3(d.x * in_f, yb + lift * 0.5, d.z * in_f))))
		var tone := 0.88 + 0.22 * _h(seed_value, k, 37)
		var mid_top := Vector3.ZERO
		for p in top:
			mid_top += p
		mid_top = mid_top / float(sides) + xf.basis * Vector3(0.0, th * 0.06, 0.0)
		for i in sides:
			var j := (i + 1) % sides
			var f := tone * (0.92 + 0.16 * _h(seed_value, i, 41 + k))
			var body := _col(base, f)
			var cleft := _col(base, f * 0.4)
			var worn := _col(base, f * 1.18)
			_quad(foot[i], foot[j], waist[j], waist[i], cleft, body, tide, 0.0, seed_value + i)
			_quad(waist[i], waist[j], chest[j], chest[i], body, body, tide, 0.0, seed_value + i)
			_quad(chest[i], chest[j], top[j], top[i], worn, worn, tide, moss * 0.35, seed_value + i)
			# Its top: a ledge where the next bed is stepped in, the whole of it on the last.
			var cc := _paint(_col(base, f * 1.05), mid_top, 1.0, tide, moss, seed_value + i)
			var ci := _paint(_col(base, f * 1.05), top[i], 1.0, tide, moss, seed_value + i)
			var cj := _paint(_col(base, f * 1.05), top[j], 1.0, tide, moss, seed_value + i)
			_tri(mid_top, top[i], top[j], cc, ci, cj)

## A sea stack: a pillar the sea has cut off from its cliff. The same beds, thin and thick,
## each standing out or worn back by how hard it is; squared off down the joints, with a
## cleft or two running up it and whole corners gone from some height; undercut where the
## waves work; and white where the birds sit. `at` is where it comes out of the water,
## `size` how wide, how high out of the water and how deep, `turn` which way it's squared.
## Returns its top.
func stack(at: Vector3, seed_value: int, size: Vector3, base: Color, turn: float = 0.0) -> Vector3:
	const SIDES := 18
	const DEEP := 1.3
	var way := Basis(Vector3.UP, turn)
	# Its plan: roughly squared, the corners knocked off.
	var ang := PackedFloat32Array()
	var plan := PackedFloat32Array()
	for i in SIDES:
		var a := TAU * (float(i) + 0.6 * (_h(seed_value, i, 5) - 0.5)) / float(SIDES)
		ang.append(a)
		var square := pow(pow(absf(cos(a)), 5.0) + pow(absf(sin(a)), 5.0), -0.2)
		var r := lerpf(1.0, square, 0.6) * (0.86 + 0.26 * _h(seed_value, i, 7))
		plan.append(r * (0.76 if _h(seed_value, i, 9) > 0.82 else 1.0))
	# What has fallen away: [which way, how wide, from how high up, how much is left].
	var gone: Array = []
	for g in 4:
		gone.append([TAU * (float(g) / 4.0 + 0.3 * _h(seed_value, g, 61)), 0.45 + 0.55 * _h(seed_value, g, 63),
			0.22 + 0.6 * _h(seed_value, g, 65), 0.60 + 0.24 * _h(seed_value, g, 67)])
	var birds := TAU * _h(seed_value, 5, 61)
	var lean := Vector3(_h(seed_value, 3, 61) - 0.5, 0.0, _h(seed_value, 4, 61) - 0.5) * 0.2
	var under := PackedVector3Array()
	var under_c := PackedColorArray()
	var y := -DEEP
	var k := 0
	var top := at
	while y < size.y - 0.02:
		# Thin beds, and now and then a thick one that has stood better than the rest.
		var th := (0.10 + 0.85 * pow(_h(seed_value, k, 11), 2.4)) * clampf(size.y / 4.5, 0.75, 1.3)
		var ya := y
		var yb := minf(size.y, y + th)
		if size.y - yb < 0.1:
			yb = size.y
		th = yb - ya
		var t := clampf((ya + yb) * 0.5 / size.y, 0.0, 1.0)
		# Broad under the water, eaten back at the waves' height, then drawing in as it goes up.
		var mid := (ya + yb) * 0.5
		var prof := lerpf(1.08, 0.66, pow(t, 1.25)) * lerpf(1.18, 1.0, smoothstep(-0.5, 0.2, mid)) * (1.0 - 0.17 * smoothstep(0.0, 0.3, mid) * (1.0 - smoothstep(0.7, 1.4, mid)))
		var hard := _h(seed_value, k, 13)
		prof *= 0.90 if hard < 0.3 and th < 0.4 else 0.95 + 0.09 * hard
		var tone := 0.74 + 0.42 * _h(seed_value, k, 37)
		var rust := 0.28 * smoothstep(0.7, 1.0, _h(seed_value, k, 39))
		var slip := Vector3(sin(mid * 1.7 + float(seed_value)), 0.0, cos(mid * 1.1 + float(seed_value) * 0.7)) * 0.035
		var ch := minf(th * 0.24, 0.06)
		var rings: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
		var cols: Array[PackedColorArray] = [PackedColorArray(), PackedColorArray(), PackedColorArray(), PackedColorArray()]
		for i in SIDES:
			var r := plan[i] * prof * (0.955 + 0.09 * _h(seed_value, i * 31 + k, 23)) * (0.9 if _h(seed_value, i * 17 + k, 25) > 0.9 else 1.0)
			for g: Array in gone:
				var off := absf(angle_difference(ang[i], float(g[0])))
				if t > float(g[2]) and off < float(g[1]):
					r *= float(g[3])
			var f := tone * (0.86 + 0.28 * _h(seed_value, i, 41 + k / 3))
			# Whitest on the side the birds like, high up, and streaked down from every ledge.
			var side := 1.0 - smoothstep(0.6, 2.4, absf(angle_difference(ang[i], birds)))
			var down := lerpf(0.88, 0.38, _h(seed_value, i, 71) * (0.45 + 0.55 * side))
			var drip := smoothstep(down - 0.06, down + 0.16, t) * (0.45 + 0.55 * _h(seed_value, i * 7 + k, 73))
			for q in 4:
				var rq: float = r * [0.95, 1.0, 0.985, 0.93][q]
				var yq: float = [ya, ya + ch, yb - ch + (_h(seed_value, i, 29 + k) - 0.5) * minf(th, 0.4) * 0.2, yb][q]
				var p := at + way * Vector3((cos(ang[i]) * rq + slip.x) * size.x * 0.5, yq, (sin(ang[i]) * rq + slip.z) * size.z * 0.5) + lean * maxf(0.0, yq)
				var up: float = [0.0, 0.0, 0.2, 0.75][q]
				var c := _col(base, f * [0.42, 0.94, 1.04, 1.2][q]).lerp(Color(0.46, 0.31, 0.19), rust)
				c = _paint(c, p, up, at.y + 0.3, 0.0, seed_value + i + k * 3)
				rings[q].append(p)
				cols[q].append(c.lerp(GUANO, drip * [0.15, 0.45, 0.85, 1.0][q]))
		for i in SIDES:
			var j := (i + 1) % SIDES
			# From the bed below: a ledge where this one's worn back, a roof where it stands out.
			if not under.is_empty():
				_band(under[i], under[j], rings[0][j], rings[0][i], under_c[i], under_c[j], cols[0][j], cols[0][i])
			for q in 3:
				_band(rings[q][i], rings[q][j], rings[q + 1][j], rings[q + 1][i], cols[q][i], cols[q][j], cols[q + 1][j], cols[q + 1][i])
		under = rings[3]
		under_c = cols[3]
		y = yb
		k += 1
	# The top: rank grass and droppings.
	for p in under:
		top += (p - at) / float(SIDES)
	top += Vector3(0.0, 0.12, 0.0)
	var crown := Look.MOSS.lerp(GUANO, 0.2)
	for i in SIDES:
		var j := (i + 1) % SIDES
		var rim := under[i].lerp(top, 0.3) + Vector3(0.0, 0.05, 0.0)
		var rim_j := under[j].lerp(top, 0.3) + Vector3(0.0, 0.05, 0.0)
		var ci := crown.lerp(GUANO, 0.6 * _h(seed_value, i, 79))
		var cj := crown.lerp(GUANO, 0.6 * _h(seed_value, j, 79))
		_band(under[i], under[j], rim_j, rim, under_c[i], under_c[j], cj, ci)
		_tri(rim, rim_j, top, ci, cj, crown)
	# What has come off it lies round its foot.
	for i in 5:
		var a := float(gone[i % 4][0]) + (_h(seed_value, i, 85) - 0.5) * 0.9
		var s := size.x * (0.18 + 0.22 * _h(seed_value, i, 87))
		var d := Vector3(cos(a) * (size.x * 0.52 + s * 0.35), 0.0, sin(a) * (size.z * 0.52 + s * 0.35))
		stone(Transform3D(Basis(Vector3.UP, a * 3.0), at + way * d - Vector3(0.0, s * 0.2, 0.0)), seed_value + 7 * i, Vector3(s * 1.4, s * 0.9, s), base, 0.0, at.y + 0.2)
	return top

const GUANO := Color(0.80, 0.79, 0.73)

func _band(a: Vector3, b: Vector3, c: Vector3, d: Vector3, ca: Color, cb: Color, cc: Color, cd: Color) -> void:
	_tri(a, b, c, ca, cb, cc)
	_tri(a, c, d, ca, cc, cd)

static func _col(c: Color, k: float) -> Color:
	return Color(minf(1.0, c.r * k), minf(1.0, c.g * k), minf(1.0, c.b * k), 1.0)

func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, low: Color, high: Color, tide: float, moss: float, s: int) -> void:
	var up := 0.75 if moss > 0.0 else 0.0
	var ca := _paint(low, a, up, tide, moss, s)
	var cb := _paint(low, b, up, tide, moss, s)
	var cc := _paint(high, c, up, tide, moss, s)
	var cd := _paint(high, d, up, tide, moss, s)
	_tri(a, b, c, ca, cb, cc)
	_tri(a, c, d, ca, cc, cd)

# What a place on the rock is painted: its own colour, moss if it faces up, and the tide.
static func _paint(c: Color, p: Vector3, up: float, tide: float, moss: float, s: int) -> Color:
	if tide != INF:
		var h := p.y - tide + (_h(s, 3, 9) - 0.5) * 0.16
		if h < WET_TO + 0.2:
			moss = 0.0
		if h < WET_TO:
			var w := clampf((WET_TO - h) / 0.12, 0.0, 1.0)
			# A thin crust of barnacles along the top of the wet.
			if h > WEED_TO and _h(s, 7, 5) > 0.55:
				c = c.lerp(BARNACLE, 0.3 * w)
			else:
				c = Color(c.r * lerpf(1.0, 0.42, w), c.g * lerpf(1.0, 0.44, w), c.b * lerpf(1.0, 0.47, w), 1.0)
			if h < WEED_TO:
				c = c.lerp(WEED if _h(s, 1, 3) > 0.35 else WEED_GREEN, clampf((WEED_TO - h) / 0.15, 0.0, 1.0) * (0.35 + 0.5 * up))
	if moss > 0.0 and up > 0.0:
		c = c.lerp(Look.MOSS, moss * up * (0.55 + 0.45 * _h(s, 11, 2)))
	c.a = 1.0
	return c

## A clod of turf lying over an edge: a thin mat of grass, its rim torn into tongues that
## hang on the side `out` looks to, dark earth under it. Its top is lit as level ground is,
## so that it's part of the field behind it.
func sod(at: Vector3, out: Vector3, size: float, thick: float, green: Color, earth: Color, seed_value: int, drop: float = 0.3) -> void:
	var sides := 12
	var side := out.cross(Vector3.UP).normalized()
	var flat := Vector3(out.x, 0.0, out.z).normalized()
	var top := PackedVector3Array()
	var rim := PackedVector3Array()
	var under := PackedVector3Array()
	for i in sides:
		var a := TAU * (float(i) + 0.6 * (_h(seed_value, i, 3) - 0.5)) / float(sides)
		var f := cos(a)     # 1 straight out over the edge
		var r := size * (0.42 + 0.16 * _h(seed_value, i, 5))
		var hang := maxf(0.0, f)
		var d := out * f * r * (0.55 if f > 0.0 else 0.8) + side * sin(a) * r * 1.4
		var tongue := drop * hang * (0.25 + 1.1 * _h(seed_value, i, 7))
		top.append(at + d * 0.72 + Vector3(0.0, thick * (0.25 - 0.5 * hang), 0.0))
		rim.append(at + d + flat * hang * 0.05 + Vector3(0.0, -thick * 0.4 - tongue, 0.0))
		under.append(at + d * 0.75 + Vector3(0.0, -thick * 1.1 - tongue * 0.7, 0.0))
	var mid := at + Vector3(0.0, thick * 0.3, 0.0)
	for i in sides:
		var j := (i + 1) % sides
		var g := _col(green, 0.92 + 0.16 * _h(seed_value, i, 9))
		var gj := _col(green, 0.92 + 0.16 * _h(seed_value, j, 9))
		var g2 := _col(green, 0.7 + 0.2 * _h(seed_value, i, 13))
		var from := _v.size()
		_tri(mid, top[i], top[j], green, g, gj)
		_tri(top[i], rim[j], top[j], g, g2, gj)
		_tri(top[i], rim[i], rim[j], g, g2, g2)
		for k in range(from, _n.size()):
			_n[k] = (_n[k] * 0.35 + Vector3.UP).normalized()
		_tri(rim[i], under[j], rim[j], g2, earth, g2)
		_tri(rim[i], under[i], under[j], g2, earth, earth)

## A hank of wrack: strap-like fronds lying down a rock or a ledge from `at`, down `fall`.
func wrack(at: Vector3, fall: Vector3, n: Vector3, size: float, seed_value: int) -> void:
	var side := fall.cross(n).normalized()
	for k in 5:
		var a := (_h(seed_value, k, 2) - 0.5) * 1.9
		var dir := (fall * cos(a) + side * sin(a)).normalized()
		var l := size * (0.5 + 0.7 * _h(seed_value, k, 3))
		var w := size * (0.07 + 0.06 * _h(seed_value, k, 4))
		var across := dir.cross(n).normalized() * w
		var c := WEED.lerp(WEED_GREEN, _h(seed_value, k, 6) * 0.7) * 1.5
		c.a = 1.0
		var p0 := at + side * (_h(seed_value, k, 8) - 0.5) * size * 0.5 + n * 0.02
		var p1 := p0 + dir * l * 0.5 + n * 0.05
		var p2 := p0 + dir * l + n * 0.01
		_both(p0 - across * 0.5, p0 + across * 0.5, p1 + across, p1 - across, c)
		_both(p1 - across, p1 + across, p2 + across * 0.3, p2 - across * 0.3, _col(c, 1.25))

func _both(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	_tri(a, b, c, col, col, col)
	_tri(a, c, d, col, col, col)
	_tri(a, c, b, col, col, col)
	_tri(a, d, c, col, col, col)

## A cushion of sea thrift: a green dome of fine leaf with its pink heads on it (`heads`:
## which way each leans, its height in y).
func thrift(at: Vector3, size: float, heads: PackedVector3Array, seed_value: int) -> void:
	var from := _v.size()
	var green := Color(0.25, 0.36, 0.17)
	var pink := Color(0.93, 0.55, 0.70)
	var prev := PackedVector3Array()
	for j in 3:
		var phi := float(j) / 2.0 * PI * 0.45
		var row := PackedVector3Array()
		for i in 8:
			var a := TAU * float(i) / 8.0
			var r := 0.17 * size * cos(phi) * (0.85 + 0.3 * _h(seed_value, i, j))
			row.append(at + Vector3(cos(a) * r, 0.11 * size * sin(phi) - 0.02, sin(a) * r))
		if j > 0:
			for i in 8:
				var n := (i + 1) % 8
				var c := _col(green, 0.8 + 0.4 * _h(seed_value, i, j + 5))
				_tri(prev[i], prev[n], row[n], _col(c, 0.7), _col(c, 0.7), c)
				_tri(prev[i], row[n], row[i], _col(c, 0.7), c, c)
		prev = row
	for h in heads:
		var foot := at + Vector3(h.x * 0.06, 0.08, h.z * 0.06) * size
		var top := at + Vector3(h.x * 0.11, 0.14 + h.y * 0.05, h.z * 0.11) * size
		var side := Vector3(h.z, 0.0, -h.x) * 0.006
		_both(foot - side, foot + side, top + side, top - side, Color(0.45, 0.4, 0.25))
		var r := 0.032 * size
		for i in 5:
			var a := TAU * float(i) / 5.0
			var b := TAU * float(i + 1) / 5.0
			var p := top + Vector3(cos(a) * r, 0.0, sin(a) * r)
			var q := top + Vector3(cos(b) * r, 0.0, sin(b) * r)
			var c := _col(pink, 0.85 + 0.3 * _h(seed_value, i, 3))
			_tri(top + Vector3(0.0, r * 0.8, 0.0), p, q, c, pink, pink)
			_tri(top - Vector3(0.0, r * 0.7, 0.0), q, p, _col(pink, 0.6), pink, pink)
	# The cushion sits tight; the heads nod (alpha: shaders/foliage.gdshader).
	for k in range(from, _v.size()):
		var c := _c[k]
		c.a = clampf((_v[k].y - at.y - 0.09 * size) * 2.4, 0.0, 1.0)
		_c[k] = c
