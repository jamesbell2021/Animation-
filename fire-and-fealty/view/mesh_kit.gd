class_name MeshKit
extends RefCounted
## Builds low-polygon meshes out of tubes, slabs and plates. Every face takes one swatch from a
## texture atlas and one colour, the way a small art team painted models in 1997.

var atlas_cells: int        # cells along one side of the atlas
var transform := Transform3D.IDENTITY

static var _atlases := {}   # path -> Texture2DArray

var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _u := PackedVector2Array()


func _init(cells: int) -> void:
	atlas_cells = cells


## Gives a ps1.gdshader material its texture: an atlas cut into swatches, each a layer of its own together with its
## half, quarter, eighth... size copies. In one flat texture the small copies would run into their neighbours.
@warning_ignore("integer_division")
static func dress(paint: ShaderMaterial, path: String, cells: int) -> void:
	if not _atlases.has(path):
		var img: Image = load(path).get_image()
		if img.is_compressed():
			img.decompress()
		img.convert(Image.FORMAT_RGBA8)
		img.fix_alpha_edges()   # or the smaller copies would mix the invisible texels' black into the edges
		var side := img.get_width() / cells
		var layers: Array[Image] = []
		for i in cells * cells:
			var one := img.get_region(Rect2i(i % cells * side, i / cells * side, side, side))
			one.generate_mipmaps()
			layers.append(one)
		var all := Texture2DArray.new()
		all.create_from_images(layers)
		_atlases[path] = all
	paint.set_shader_parameter("tex", _atlases[path])
	paint.set_shader_parameter("cells", float(cells))


@warning_ignore("integer_division")
func _uv(cell: int, uv: Vector2) -> Vector2:
	# A hair inside the swatch, so the shader can tell which one it is from any corner.
	uv = uv.clamp(Vector2.ZERO, Vector2.ONE) * 0.97 + Vector2(0.015, 0.015)
	return (Vector2(cell % atlas_cells, cell / atlas_cells) + uv) / atlas_cells


func vert(p: Vector3, n: Vector3, c: Color, cell: int, uv: Vector2) -> void:
	_v.append(transform * p)
	_n.append((transform.basis * n).normalized())
	_c.append(c)
	_u.append(_uv(cell, uv))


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


## A flat shape with a little thickness: axe heads, shields, wheels. Points are in the plane of
## `at`'s x and y axes, and it is extruded along z. The front face is mapped across the swatch.
func plate(points: PackedVector2Array, thick: float, at: Transform3D, col: Color, cell: int, edge_cell := -1, edge_col := Color(-1, 0, 0)) -> void:
	if edge_cell < 0:
		edge_cell = cell
	if edge_col.r < 0:
		edge_col = col.darkened(0.3)
	var box2 := Rect2(points[0], Vector2.ZERO)
	for p in points:
		box2 = box2.expand(p)
	var span := box2.size.max(Vector2(0.001, 0.001))
	var idx := Geometry2D.triangulate_polygon(points)
	var z := Vector3(0, 0, thick * 0.5)
	for i in range(0, idx.size(), 3):
		var q: Array[Vector2] = [points[idx[i]], points[idx[i + 1]], points[idx[i + 2]]]
		if (q[1] - q[0]).cross(q[2] - q[0]) > 0:
			q = [q[0], q[2], q[1]]
		var uv := func(p: Vector2) -> Vector2: return Vector2((p.x - box2.position.x) / span.x, 1.0 - (p.y - box2.position.y) / span.y)
		for p in q:
			vert(at * (Vector3(p.x, p.y, 0) + z), at.basis.z, col, cell, uv.call(p))
		for p: Vector2 in [q[0], q[2], q[1]]:
			vert(at * (Vector3(p.x, p.y, 0) - z), -at.basis.z, edge_col, edge_cell, uv.call(p))
	var ccw := not Geometry2D.is_polygon_clockwise(points)
	for i in points.size():
		var a := points[i]
		var b := points[(i + 1) % points.size()]
		if ccw:
			var t := a
			a = b
			b = t
		quad(at * (Vector3(a.x, a.y, 0) - z), at * (Vector3(a.x, a.y, 0) + z), at * (Vector3(b.x, b.y, 0) + z), at * (Vector3(b.x, b.y, 0) - z), edge_col, edge_cell)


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
	# Each face's true normal, which the shader needs to keep it in its plane: see snap.gdshaderinc.
	var flat := PackedFloat32Array()
	flat.resize(_v.size() * 3)
	var at := 0
	for i in range(0, _v.size(), 3):
		var n := (_v[i + 2] - _v[i]).cross(_v[i + 1] - _v[i]).normalized()
		for j in 3:
			flat[at] = n.x
			flat[at + 1] = n.y
			flat[at + 2] = n.z
			at += 3
	a[Mesh.ARRAY_CUSTOM0] = flat
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return m
