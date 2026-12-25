class_name MeshKit
extends RefCounted
## Builds scenery out of tubes, slabs, hewn blocks and ready-made sculpts. Every face takes one surface from a sheet of
## them and one colour, so that a whole block of board is a single mesh with a single paint.

const PIECES := "res://scenery/pieces.glb"

var transform := Transform3D.IDENTITY

static var _sheets := {}    # path -> Texture2DArray
static var _pieces := {}    # name -> the arrays of one ready-made sculpt
static var _hewn := {}      # what a block was asked to be -> its corners, ready to be set down

var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _u := PackedVector2Array()
var _s := PackedVector2Array()   # x: which surface


## Gives a ps1.gdshader material its sheet of `side` by `side` surfaces, each a layer of its own together with its half,
## quarter, eighth... size copies. In one flat texture the small copies would run into their neighbours.
static func dress(paint: ShaderMaterial, path: String, side: int, form := "") -> void:
	paint.set_shader_parameter("tex", _cut(path, side))
	paint.set_shader_parameter("cells", float(side))   # sprite.gdshader wants to know
	if form:
		paint.set_shader_parameter("form", _cut(form, side))
		paint.set_shader_parameter("relief", 1.0)


@warning_ignore("integer_division")
static func _cut(path: String, side: int) -> Texture2DArray:
	if not _sheets.has(path):
		var img: Image = load(path).get_image()
		if img.is_compressed():
			img.decompress()
		img.convert(Image.FORMAT_RGBA8)
		img.fix_alpha_edges()   # or the smaller copies would mix the invisible texels' black into the edges
		var wide := img.get_width() / side
		var layers: Array[Image] = []
		for i in side * side:
			var one := img.get_region(Rect2i(i % side * wide, i / side * wide, wide, wide))
			one.generate_mipmaps()
			layers.append(one)
		var all := Texture2DArray.new()
		all.create_from_images(layers)
		_sheets[path] = all
	return _sheets[path]


func _corner(p: Vector3, n: Vector3, c: Color, cell: int, uv: Vector2) -> void:
	_v.append(transform * p)
	_n.append((transform.basis * n).normalized())
	_c.append(c)
	_u.append(uv)
	_s.append(Vector2(cell, 0))


## `uv` from 0 to 1 across the surface. A hair is kept clear round the edge, so that a picture doesn't show a line of its
## far side there.
func vert(p: Vector3, n: Vector3, c: Color, cell: int, uv: Vector2) -> void:
	_corner(p, n, c, cell, uv.clamp(Vector2.ZERO, Vector2.ONE) * 0.97 + Vector2(0.015, 0.015))


func tri(a: Vector3, b: Vector3, c: Vector3, col: Color, cell: int, ua := Vector2(0, 1), ub := Vector2(1, 1), uc := Vector2(0.5, 0), cb := Color(-1, 0, 0), cc := Color(-1, 0, 0)) -> void:
	var n := (c - a).cross(b - a).normalized()
	vert(a, n, col, cell, ua)
	vert(b, n, col if cb.r < 0 else cb, cell, ub)
	vert(c, n, col if cc.r < 0 else cc, cell, uc)


## Corners clockwise seen from outside: bottom left, top left, top right, bottom right. A long thin face, such as the
## top of a wall, takes only a strip of the swatch: all 64 texels squeezed across it would twinkle at any resolution.
func quad(bl: Vector3, tl: Vector3, tr: Vector3, br: Vector3, low: Color, cell: int, high := Color(-1, 0, 0), uv := Rect2()) -> void:
	if high.r < 0:
		high = low
	if not uv.has_area():
		uv = Rect2(0, 0, 1, 1)
		var wide := maxf(bl.distance_to(br), tl.distance_to(tr))
		var tall := maxf(bl.distance_to(tl), br.distance_to(tr))
		if wide < tall * 0.5:
			uv.size.x = maxf(wide / tall, 0.05)
		elif tall < wide * 0.5:
			uv.size.y = maxf(tall / wide, 0.05)
	var u0 := uv.position
	var u1 := uv.end
	tri(bl, tl, tr, low, cell, Vector2(u0.x, u1.y), u0, Vector2(u1.x, u0.y), high, high)
	tri(bl, tr, br, low, cell, Vector2(u0.x, u1.y), Vector2(u1.x, u0.y), u1, high, low)


## Both sides, for cloth, leaves and blades with no thickness.
func sheet(bl: Vector3, tl: Vector3, tr: Vector3, br: Vector3, low: Color, cell: int, high := Color(-1, 0, 0)) -> void:
	quad(bl, tl, tr, br, low, cell, high)
	quad(br, tr, tl, bl, low, cell, high)


static func frame(dir: Vector3) -> Basis:
	var y := dir.normalized()
	var side := Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT
	var x := y.cross(side).normalized()
	return Basis(x, y, x.cross(y))


## A tapering tube from a to b. `flat_y` squashes it front to back for torsos.
func tube(a: Vector3, b: Vector3, ra: float, rb: float, sides: int, col: Color, cell: int, wash := 0.78, caps := true, squash := 1.0, col_b := Color(-1, 0, 0)) -> void:
	var f := frame(b - a)
	if col_b.r < 0:
		col_b = col
	var low := Color(col.r * wash, col.g * wash, col.b * wash)
	var rim_a: Array[Vector3] = []
	var rim_b: Array[Vector3] = []
	var nrm: Array[Vector3] = []
	for i in sides + 1:
		var t := TAU * (i + 0.5) / sides
		var d := f.x * cos(t) + f.z * sin(t)
		d.z *= squash
		nrm.append(d.normalized())
		rim_a.append(a + d * ra)
		rim_b.append(b + d * rb)
	for i in sides:
		var u0 := float(i) / sides * 2.0
		var u1 := float(i + 1) / sides * 2.0
		u0 = u0 if u0 <= 1.0 else 2.0 - u0
		u1 = u1 if u1 <= 1.0 else 2.0 - u1
		_smooth([[rim_a[i], nrm[i], low, Vector2(u0, 1)], [rim_a[i + 1], nrm[i + 1], low, Vector2(u1, 1)], [rim_b[i + 1], nrm[i + 1], col_b, Vector2(u1, 0)], [rim_b[i], nrm[i], col_b, Vector2(u0, 0)]], cell)
	if caps:
		for i in range(1, sides - 1):
			if rb > 0.001:
				_face([rim_b[0], rim_b[i + 1], rim_b[i]], f.y, col_b, cell)
			if ra > 0.001:
				_face([rim_a[0], rim_a[i], rim_a[i + 1]], -f.y, low, cell)


func _smooth(p: Array, cell: int) -> void:
	for i: int in [0, 1, 2, 0, 2, 3]:
		vert(p[i][0], p[i][1], p[i][2], cell, p[i][3])


func _face(p: Array, n: Vector3, col: Color, cell: int) -> void:
	# Wind whichever way faces along n.
	if (p[2] - p[0]).cross(p[1] - p[0]).dot(n) < 0:
		p = [p[0], p[2], p[1]]
	vert(p[0], n, col, cell, Vector2(0.2, 0.2))
	vert(p[1], n, col, cell, Vector2(0.8, 0.2))
	vert(p[2], n, col, cell, Vector2(0.5, 0.8))


## A box, optionally tapering towards the top. One that stands on something needs no underside.
func box(centre: Vector3, size: Vector3, col: Color, cell: int, taper := 1.0, turn := Basis.IDENTITY, wash := 0.8, underside := true) -> void:
	var h := size * 0.5
	var p: Array[Vector3] = []
	for y: float in [-1.0, 1.0]:
		var s := 1.0 if y < 0 else taper
		for q: Vector2 in [Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			p.append(centre + turn * Vector3(q.x * h.x * s, y * h.y, q.y * h.z * s))
	var low := Color(col.r * wash, col.g * wash, col.b * wash)
	for i in 4:
		var j := (i + 1) % 4
		quad(p[i], p[i + 4], p[j + 4], p[j], low, cell, col)
	quad(p[4], p[7], p[6], p[5], col, cell)
	if underside:
		quad(p[3], p[0], p[1], p[2], low, cell)


## A low-polygon ball, squashed or stretched by `scale`.
func ball(centre: Vector3, r: float, col: Color, cell: int, scale := Vector3.ONE, sides := 6, wash := 0.72, rings := 3) -> void:
	var at := func(i: int, j: int) -> Array:
		var lat := PI * j / rings - PI / 2
		var lon := TAU * (i + 0.5 * (j % 2)) / sides
		var d := Vector3(cos(lat) * cos(lon), sin(lat), cos(lat) * sin(lon))
		return [centre + d * r * scale, (d / scale).normalized(), col.darkened((1.0 - wash) * (1.0 - float(j) / rings)), Vector2(float(i % 2), 1.0 - float(j) / rings)]
	for j in rings:
		for i in sides:
			var a: Array = at.call(i, j)
			var b: Array = at.call(i + 1, j)
			var c: Array = at.call(i, j + 1)
			var d: Array = at.call(i + 1, j + 1)
			var tris := [[a, c, d], [a, d, b]] if j % 2 == 0 else [[a, c, b], [b, c, d]]
			for t: Array in tris:
				if (t[1][0] - t[0][0]).cross(t[2][0] - t[0][0]).length_squared() < 1e-9:
					continue
				var out: Vector3 = (t[2][0] - t[0][0]).cross(t[1][0] - t[0][0])
				if out.dot(t[0][1] + t[1][1] + t[2][1]) < 0:
					t = [t[0], t[2], t[1]]
				for q: Array in t:
					vert(q[0], q[1], q[2], cell, q[3])


## A face whose surface runs on past its edge at a steady size: one square of it covers `scale` of the world. `at` is
## where on the surface the top left corner lies, so that two walls side by side needn't show the same stones.
func panel(bl: Vector3, tl: Vector3, tr: Vector3, br: Vector3, low: Color, cell: int, high: Color, at := Vector2.ZERO, scale := 1.0) -> void:
	var n := (br - bl).cross(tl - bl).normalized()
	var x := (tr - tl).normalized()
	var y := n.cross(x)
	var q: Array[Vector3] = [bl, tl, tr, br]
	var uv: Array[Vector2] = []
	for p in q:
		uv.append(at + Vector2((p - tl).dot(x), -(p - tl).dot(y)) / scale)
	for i: int in [0, 1, 2, 0, 2, 3]:
		_corner(q[i], n, high if i == 1 or i == 2 else low, cell, uv[i])


## A flat or bent patch, its surface laid on from above, so that it runs on into the next patch.
func sprawl(q: Array, col: Color, cell: int, scale: float) -> void:
	fan(q, [col, col, col, col], cell, func(p: Vector3) -> Vector2: return Vector2(p.x, p.z) / scale)


## Triangles spread from the first corner. Corners clockwise seen from outside. `uv` finds where on the surface each lies.
func fan(q: Array, cols: Array, cell: int, uv: Callable) -> void:
	for i in range(1, q.size() - 1):
		var n: Vector3 = (q[i + 1] - q[0]).cross(q[i] - q[0]).normalized()
		for j: int in [0, i, i + 1]:
			_corner(q[j], n, cols[j], cell, uv.call(q[j]))


## A round tower or pillar, its surface wrapped on at a steady size.
func column(foot: Vector3, tall: float, ra: float, rb: float, sides: int, low: Color, cell: int, high: Color, scale := 1.0, lid := false, wraps := 0.0) -> void:
	var round_ := wraps if wraps else roundf(TAU * maxf(ra, rb) / scale * 4.0) / 4.0
	for i in sides:
		var q := []
		for c: Vector2 in [Vector2(i, 0), Vector2(i, 1), Vector2(i + 1, 1), Vector2(i + 1, 0)]:
			var a := c.x * TAU / sides
			var out := Vector3(cos(a), 0, sin(a))
			q.append([foot + out * (rb if c.y else ra) + Vector3(0, tall * c.y, 0), (out + Vector3(0, (ra - rb) / tall, 0)).normalized(), high if c.y else low, Vector2(-c.x / sides * maxf(round_, 0.25), -tall * c.y / scale)])
		for j: int in [0, 2, 1, 0, 3, 2]:
			_corner(q[j][0], q[j][1], q[j][2], cell, q[j][3])
		if lid:
			var top := foot + Vector3(0, tall, 0)
			for p: Vector3 in [top, q[1][0], q[2][0]]:
				_corner(p, Vector3.UP, high, cell, Vector2(p.x, p.z) / scale)


## A knob, sticking out along z.
func column_out(at: Vector3, tall: float, r: float, sides: int, col: Color, cell: int) -> void:
	tube(at, at + Vector3(0, 0, tall), r, r * 0.9, sides, col, cell, 0.8)


## A hewn block: a box with its edges taken off, and the brush drawn along them. `ends` leaves off the faces nobody will
## see: 1 the underside, 2 the two along its length, 4 the one along z. `rough` knocks its corners about.
func block(centre: Vector3, size: Vector3, col: Color, cell: int, turn := Basis.IDENTITY, edge := 0.03, scale := 1.0, hide := 1, rough := 0.0, seed_value := 0, wash := 0.8, taper := 1.0) -> void:
	# A castle is thousands of blocks but only a few hundred different ones, and setting down a copy costs next to
	# nothing: the board has to be re-carved between one frame and the next when a wall comes down.
	seed_value = seed_value % 7 + 1 if seed_value else 0
	col = Color(snappedf(col.r, 0.03), snappedf(col.g, 0.03), snappedf(col.b, 0.03))
	var key := [size.snapped(Vector3.ONE * 0.001), col, snappedf(edge, 0.001), scale, hide, rough, seed_value, wash, taper]
	if not _hewn.has(key):
		var k := MeshKit.new()
		k._hew(size, col, edge, scale, hide, rough, seed_value, wash, taper)
		_hewn[key] = k
	_copy(_hewn[key], transform * Transform3D(turn, centre), cell)


func _copy(k: MeshKit, at: Transform3D, cell: int) -> void:
	_v.append_array(at * k._v)
	_n.append_array(Transform3D(at.basis.inverse().transposed(), Vector3.ZERO) * k._n)
	_c.append_array(k._c)
	_u.append_array(k._u)
	if cell >= 0:
		var s := PackedVector2Array()
		s.resize(k._v.size())
		s.fill(Vector2(cell, 0))
		_s.append_array(s)
	else:
		_s.append_array(k._s)


func _hew(size: Vector3, col: Color, edge: float, scale: float, hide: int, rough: float, seed_value: int, wash: float, taper: float) -> void:
	const cell := 0
	var h := size * 0.5
	edge = minf(edge, minf(h.x, minf(h.y, h.z)) * 0.6)
	var at := Vector2(fposmod(seed_value * 0.379, 1.0), fposmod(seed_value * 0.617, 1.0)) if seed_value else Vector2.ZERO
	var low := Color(col.r * wash, col.g * wash, col.b * wash)
	var bright := Color(col.r * 1.22, col.g * 1.2, col.b * 1.14)
	# Each corner of the box, where it meets each of its three faces.
	var spot := []
	for i in 8:
		var s := Vector3(1 if i & 1 else -1, 1 if i & 2 else -1, 1 if i & 4 else -1)
		var c := s * h
		if s.y > 0:
			c.x *= taper
			c.z *= taper
		if rough > 0.0:
			c += Vector3(sin(seed_value * 12.9 + i * 78.2), sin(seed_value * 39.3 + i * 11.1), sin(seed_value * 73.1 + i * 53.7)) * rough
		spot.append([(c - Vector3(0, s.y, s.z) * edge), (c - Vector3(s.x, 0, s.z) * edge), (c - Vector3(s.x, s.y, 0) * edge), c])
	for axis in 3:
		var u := (axis + 1) % 3
		var w := (axis + 2) % 3
		for side in 2:
			var skip := (axis == 1 and side == 0 and hide & 1) or (axis == 0 and hide & 2) or (axis == 2 and side == 1 and hide & 4)
			var out := Vector3.ZERO
			out[axis] = 1 if side else -1
			var ids: Array[int] = []
			for q: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				ids.append((side << axis) | (q.x << u) | (q.y << w))
			if not skip:
				_facet(ids.map(func(i: int) -> Array: return [spot[i][axis], spot[i][3]]), out, axis, low, col, cell, at, scale)
		# The four chamfers that run along this axis.
		for a in 2:
			for b in 2:
				if (hide & 1 and ((u == 1 and a == 0) or (w == 1 and b == 0))) or (hide & 4 and ((u == 2 and a == 1) or (w == 2 and b == 1))):
					continue
				var out := Vector3.ZERO
				out[u] = 1 if a else -1
				out[w] = 1 if b else -1
				var i := (a << u) | (b << w)
				var j := i | (1 << axis)
				_facet([[spot[i][u], spot[i][3]], [spot[j][u], spot[j][3]], [spot[j][w], spot[j][3]], [spot[i][w], spot[i][3]]], out, u, bright * wash, bright, cell, at, scale)
	for i in 8:
		if (i & 2 or not hide & 1) and not (i & 4 and hide & 4):
			var out := Vector3(1 if i & 1 else -1, 1 if i & 2 else -1, 1 if i & 4 else -1)
			_facet([[spot[i][0], spot[i][3]], [spot[i][1], spot[i][3]], [spot[i][2], spot[i][3]]], out, 0, bright, bright, cell, at, scale)


## One flat of a block: corners as [where, which corner of the box it was cut from].
func _facet(q: Array, out: Vector3, axis: int, low: Color, high: Color, cell: int, at: Vector2, scale: float) -> void:
	var n := out.normalized()
	if (q[2][0] - q[0][0]).cross(q[1][0] - q[0][0]).dot(n) < 0:
		q = q.duplicate()
		q.reverse()
	var top := -INF
	var foot := INF
	for p: Array in q:
		top = maxf(top, p[1].y)
		foot = minf(foot, p[1].y)
	for i in range(1, q.size() - 1):
		for p: Array in [q[0], q[i], q[i + 1]]:
			var b: Vector3 = p[0]
			var uv := Vector2(b.z, -b.y) if axis == 0 else (Vector2(b.x, b.z) if axis == 1 else Vector2(b.x, -b.y))
			_corner(b, n, high if top - foot < 0.001 else low.lerp(high, (p[1].y - foot) / (top - foot)), cell, at + uv / scale)


## Copies in one of the sculpts from tools/make_pieces.py. `cell` puts another surface on it than its own.
func stamp(piece: String, at: Transform3D, tint := Color.WHITE, cell := -1) -> void:
	if _pieces.is_empty():
		var box: Node = load(PIECES).instantiate()
		for m: MeshInstance3D in box.find_children("*", "MeshInstance3D", true, false):
			_pieces[String(m.name)] = m.mesh.surface_get_arrays(0)
		box.free()
	tint = Color(snappedf(tint.r, 0.05), snappedf(tint.g, 0.05), snappedf(tint.b, 0.05))
	var key := [piece, tint]
	if not _hewn.has(key):
		var a: Array = _pieces[piece]
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var k := MeshKit.new()
		for i: int in (range(v.size()) if a[Mesh.ARRAY_INDEX] == null else a[Mesh.ARRAY_INDEX]):
			var c: Color = a[Mesh.ARRAY_COLOR][i]
			k._corner(v[i], a[Mesh.ARRAY_NORMAL][i], Color(tint.r * c.r * 2, tint.g * c.g * 2, tint.b * c.b * 2), roundi(c.a * 255.0), a[Mesh.ARRAY_TEX_UV][i])
		_hewn[key] = k
	_copy(_hewn[key], transform * at, cell)


func size() -> int:
	return _v.size()


func mesh() -> ArrayMesh:
	var m := ArrayMesh.new()
	if _v.is_empty():
		return m
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _v
	a[Mesh.ARRAY_NORMAL] = _n
	a[Mesh.ARRAY_COLOR] = _c
	a[Mesh.ARRAY_TEX_UV] = _u
	a[Mesh.ARRAY_TEX_UV2] = _s
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m
