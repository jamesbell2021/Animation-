class_name MeshKit
extends HarbourProps.Batch
## The rock's and the holm's buildings and gear are drawn with this: HarbourProps.Batch
## with its texture coordinates in metres and always running along the grain (planks and
## corrugations along the length of a part, courses of brick level round a wall), so that
## parts turned any way keep their texture right once they're one mesh; and with timbers
## whose arrises are taken off, so an edge catches the light instead of vanishing.
##
## One material for each surface, shared by everything drawn with it; the vertices carry
## each part's own paint, so the whole camp's timber is one draw call.

## [texture, lift, metres to a repeat, roughness, metallic, relief]. The lift brings a
## texture's own mean up so that the vertex colour is the colour you get ("" is no
## texture; a lift of 0 keeps the texture's own colours, the vertices tinting them).
const SURFACES := {
	"boards": ["planks", 2.4, 0.9, 0.9, 0.0, 1.1],
	"beam": ["timber", 2.6, 0.9, 0.92, 0.0, 1.0],
	"concrete": ["concrete", 0.95, 1.5, 0.92, 0.0, 1.0],
	"brick": ["brick", 1.75, 0.9, 0.9, 0.0, 1.0],
	"tin": ["corrugated", 1.6, 1.2, 0.62, 0.3, 1.0],
	"rust": ["rust", 1.1, 0.8, 0.75, 0.35, 0.8],
	"felt": ["tarfelt", 1.7, 1.5, 0.9, 0.0, 1.0],
	"sack": ["hessian", 1.15, 0.6, 1.0, 0.0, 1.0],
	"stone": ["rubble", 1.75, 1.15, 0.92, 0.0, 1.2],
	"dressed": ["dressed", 1.8, 1.4, 0.9, 0.0, 1.0],
	"slate": ["slate", 1.25, 1.15, 0.5, 0.0, 1.4],
	"soil": ["dirt", 1.5, 0.9, 0.97, 0.0, 1.0],
	"paint": ["", 1.0, 1.0, 0.75, 0.0, 0.0],
	"cloth": ["", 1.0, 1.0, 0.98, 0.0, 0.0],
	"iron": ["", 1.0, 1.0, 0.5, 0.45, 0.0],
	"wire": ["", 1.0, 1.0, 0.55, 0.55, 0.0],
	"brass": ["", 1.0, 1.0, 0.38, 0.72, 0.0],
	"glass": ["", 1.0, 1.0, 0.08, 0.0, 0.0],
	"rope": ["", 1.0, 1.0, 0.95, 0.0, 0.0],
}
## Laid level whichever way a wall runs, not along the longest side.
const COURSED := ["brick", "stone", "concrete", "slate"]

## What gives in the wind (shaders/foliage.gdshader): growing leaves, washing pegged on a
## line, a flag. While `give` is set, it says how much a point gives: metres of stem or
## cloth between it and where it's held.
const SOFT := {"leaf": 0, "pegged": 1, "flag": 2}
var give := Callable()

static var _soft := {}

static func soft(key: String, sway: float = 1.0) -> ShaderMaterial:
	var id := "%s%.2f" % [key, sway]
	if not _soft.has(id):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/foliage.gdshader")
		m.set_shader_parameter("hung", SOFT[key])
		m.set_shader_parameter("sway", sway)
		_soft[id] = m
	return _soft[id]

func _corner(st: SurfaceTool, p: Vector3, n: Vector3, t: Vector3, uv: Vector2, col: Color) -> void:
	if give.is_valid():
		col.a = clampf(float(give.call(p)), 0.0, 1.0)
	super(st, p, n, t, uv, col)

static var _surf := {}
static var _turned: ImageTexture

static func surface(key: String) -> StandardMaterial3D:
	if _surf.has(key):
		return _surf[key]
	var d: Array = SURFACES[key]
	var m: StandardMaterial3D
	if String(d[0]) == "":
		m = Look.vertex_mat(float(d[3]))
	else:
		m = Look.textured(String(d[0]), Color(d[1], d[1], d[1]), float(d[2]), float(d[3]), float(d[5]))
		m.uv1_triplanar = false
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
	m.metallic = float(d[4])
	m.metallic_specular = 0.75 if key == "glass" else 0.35
	if key == "beam":
		# The timber texture's grain lies across it: stood up, to run the way the rest do.
		if _turned == null and DisplayServer.get_name() != "headless":
			var img := m.albedo_texture.get_image()
			if img.is_compressed():
				img.decompress()
			img.clear_mipmaps()
			img.rotate_90(CLOCKWISE)
			img.generate_mipmaps()
			_turned = ImageTexture.create_from_image(img)
		if _turned != null:
			m.albedo_texture = _turned
			m.normal_enabled = false
	_surf[key] = m
	return m

## A material of its own like the shared one, for something that changes as it's hurt.
static func own(key: String) -> StandardMaterial3D:
	return surface(key).duplicate() as StandardMaterial3D

static func _off(p: Vector3) -> Vector2:
	return Vector2(fposmod(p.x * 0.73 + p.z * 1.31 + p.y * 0.37, 1.0), fposmod(p.x * 1.17 - p.z * 0.61 + p.y * 0.83, 1.0))

# A face in a part's own frame, corners anticlockwise from outside, its texture running
# along `grain` (or level, if it's coursed).
func _face(key: String, at: Transform3D, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, grain: Vector3, off: Vector2) -> void:
	var uvs := PackedVector2Array()
	uvs.resize(4)
	var ab := b - a
	var ad := d - a
	var pts := [a, b, c, d]
	var n := ab.cross(c - a).normalized()
	if COURSED.has(key) and absf(n.y) < 0.8:
		var along := Vector3.UP.cross(n).normalized()
		for i in 4:
			uvs[i] = Vector2((pts[i] as Vector3).dot(along), -(pts[i] as Vector3).y)
	elif absf(ab.normalized().dot(grain)) > absf(ad.normalized().dot(grain)):
		var u := ad.normalized()
		var v := ab.normalized()
		for i in 4:
			uvs[i] = Vector2(((pts[i] as Vector3) - a).dot(u), ((pts[i] as Vector3) - a).dot(v)) + off
	else:
		var u := ab.normalized()
		var v := -ad.normalized()
		for i in 4:
			uvs[i] = Vector2(((pts[i] as Vector3) - a).dot(u), ((pts[i] as Vector3) - a).dot(v)) + off
	quad(key, at * a, at * b, at * c, at * d, col, uvs)

static func _longest(size: Vector3) -> Vector3:
	if size.y >= size.x and size.y >= size.z:
		return Vector3.UP
	return Vector3.RIGHT if size.x >= size.z else Vector3.BACK

func box(key: String, size: Vector3, pos: Vector3, col: Color = Color.WHITE, basis: Basis = Basis.IDENTITY) -> void:
	bevelled(key, size, pos, col, basis, 0.0)

## A box with its arrises off by `bev` metres.
func bevelled(key: String, size: Vector3, pos: Vector3, col: Color = Color.WHITE, basis: Basis = Basis.IDENTITY, bev: float = 0.012, grain: Vector3 = Vector3.ZERO) -> void:
	var h := size * 0.5
	bev = minf(bev, minf(h.x, minf(h.y, h.z)) * 0.6)
	if grain == Vector3.ZERO:
		grain = _longest(size)
	var coursed := COURSED.has(key)
	var at := Transform3D(basis, pos)
	# Coursed work is laid from the wall's own origin, so neighbouring runs line up.
	var shift := pos if coursed else Vector3.ZERO
	if coursed:
		at = Transform3D(basis, pos - basis * pos)
	var off := Vector2.ZERO if coursed else _off(pos)
	var i := h - Vector3.ONE * bev
	for axis in 3:
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		for s: float in [1.0, -1.0]:
			var n := Vector3.ZERO
			n[axis] = s * h[axis]
			var du := Vector3.ZERO
			du[u] = i[u]
			var dv := Vector3.ZERO
			dv[v] = i[v] * s
			_face(key, at, shift + n - du - dv, shift + n + du - dv, shift + n + du + dv, shift + n - du + dv, col, grain, off)
	if bev <= 0.0:
		return
	# The twelve edges (lighter: worn) and the eight corners.
	var worn := col.lightened(0.1)
	worn.a = 1.0
	for axis in 3:
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		for su: float in [1.0, -1.0]:
			for sv: float in [1.0, -1.0]:
				var p0 := Vector3.ZERO
				p0[u] = su * h[u]
				p0[v] = sv * i[v]
				var p1 := Vector3.ZERO
				p1[u] = su * i[u]
				p1[v] = sv * h[v]
				var l := Vector3.ZERO
				l[axis] = i[axis]
				var q := [p0 - l, p0 + l, p1 + l, p1 - l]
				if ((q[1] as Vector3) - q[0]).cross((q[3] as Vector3) - q[0]).dot(p0 + p1) < 0.0:
					q = [q[3], q[2], q[1], q[0]]
				_face(key, at, shift + q[0], shift + q[1], shift + q[2], shift + q[3], worn, grain, off)
	for sx: float in [1.0, -1.0]:
		for sy: float in [1.0, -1.0]:
			for sz: float in [1.0, -1.0]:
				var a := Vector3(sx * h.x, sy * i.y, sz * i.z)
				var b := Vector3(sx * i.x, sy * h.y, sz * i.z)
				var c := Vector3(sx * i.x, sy * i.y, sz * h.z)
				if sx * sy * sz > 0.0:
					tri(key, at * (shift + a), at * (shift + b), at * (shift + c), worn)
				else:
					tri(key, at * (shift + a), at * (shift + c), at * (shift + b), worn)

## A squared timber or a plank from `a` to `b`: `w` across, `t` thick, `t` measured along
## `face` (whichever way its flat looks).
func timber(key: String, a: Vector3, b: Vector3, w: float, t: float, col: Color, face: Vector3 = Vector3.UP, bev: float = 0.01) -> void:
	var y := b - a
	var l := y.length()
	if l < 0.001:
		return
	y /= l
	var x := y.cross(face)
	if x.length() < 0.01:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	bevelled(key, Vector3(w, l, t), (a + b) * 0.5, col, Basis(x, y, x.cross(y)), bev, Vector3.UP)

## A rope or a wire hanging from `a` to `b`, `sag` below straight at its middle.
func hang(key: String, a: Vector3, b: Vector3, sag: float, r: float, col: Color, parts: int = 6, segs: int = 4) -> void:
	var prev := a
	for i in range(1, parts + 1):
		var t := float(i) / float(parts)
		var p := a.lerp(b, t) - Vector3(0.0, sag * 4.0 * t * (1.0 - t), 0.0)
		rod(key, prev, p, r, col, segs)
		prev = p

## Barbs along a strand hung as hang(): a twist of two short points every `every` metres.
func barbs(key: String, a: Vector3, b: Vector3, sag: float, every: float, col: Color) -> void:
	var n := int(a.distance_to(b) / every)
	var along := (b - a).normalized()
	var side := along.cross(Vector3.UP).normalized()
	for i in range(1, n):
		var t := float(i) / float(n)
		var p := a.lerp(b, t) - Vector3(0.0, sag * 4.0 * t * (1.0 - t), 0.0)
		var turn := float(i) * 1.7
		var d := (Vector3.UP * cos(turn) + side * sin(turn)) * 0.045
		tri(key, p - d - along * 0.006, p + d, p - d + along * 0.006, col)
		tri(key, p - d - along * 0.006, p - d + along * 0.006, p + d, col)
		d = d.rotated(along, 1.4)
		tri(key, p - d - along * 0.006, p + d, p - d + along * 0.006, col)
		tri(key, p - d - along * 0.006, p - d + along * 0.006, p + d, col)

## A filled sack lying at `pos`, its length along the basis's X.
func sack(size: Vector3, pos: Vector3, col: Color, basis: Basis = Basis.IDENTITY) -> void:
	# A squashed barrel shape: a ring of eight, three rings and a tied neck at each end.
	var rings := [[-0.5, 0.35], [-0.36, 0.86], [0.0, 1.0], [0.36, 0.86], [0.5, 0.35]]
	var n := 8
	for k in rings.size() - 1:
		for i in n:
			var q := []
			var nn := []
			for e in [[k, i], [k, i + 1], [k + 1, i + 1], [k + 1, i]]:
				var a := TAU * float(e[1]) / float(n) + 0.39
				var r: Array = rings[e[0]]
				var c := cos(a)
				var s := sin(a)
				# Squared off a little: they flatten against each other.
				var p := Vector3(float(r[0]) * size.x, signf(s) * pow(absf(s), 0.7) * size.y * 0.5 * float(r[1]), signf(c) * pow(absf(c), 0.7) * size.z * 0.5 * float(r[1]))
				q.append(pos + basis * p)
				nn.append((basis * Vector3(float(r[0]) * 0.9, s / size.y * 0.3, c / size.z * 0.3)).normalized())
			var shade := col.darkened(0.12) if i >= 4 else col
			smooth_quad("sack", q[0], q[1], q[2], q[3], nn[0], nn[1], nn[2], nn[3], shade,
				PackedVector2Array([Vector2(float(k), float(i)) * 0.14, Vector2(float(k), float(i + 1)) * 0.14, Vector2(float(k + 1), float(i + 1)) * 0.14, Vector2(float(k + 1), float(i)) * 0.14]))

## Hang the finished meshes on `parent`, one for each surface. `mats` gives any that are
## its own; `shadows` false for things too thin to be worth drawing twice.
func finish(parent: Node3D, mats: Dictionary = {}, shadows: bool = true) -> Dictionary:
	var all := mats.duplicate()
	for key: String in _tools:
		if not all.has(key) and SURFACES.has(key):
			all[key] = surface(key)
		elif not all.has(key) and SOFT.has(key):
			all[key] = soft(key)
	var out := build(parent, all)
	if not shadows:
		for k in out:
			(out[k] as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return out
