class_name HiddenRoom
extends Node3D
## A place under the ground that a keeper can go into: a cave, a vault, a tunnel. It's
## built far off the map in the same scene, since nothing overhead could be cut away to
## show it where it is, and a pair of RoomDoors carry a keeper there and back.
##
## Its plan is a handful of round-ended and square shapes run together (`shapes`), from
## which the floor, the walls and the roof are made. From overhead the walls are cut at
## CUT and the roof isn't drawn; on the ground (EyeView) it's all there. It's lit by its
## own lamps: the sun doesn't reach it, and each camera looking into it has its
## environment (CameraDirector).
##
## Only people go in, only by day, and dusk puts them out again.

## Rooms stand from this far east (m), SPACING apart.
const FAR_X := 400.0
const SPACING := 60.0
const FLOOR_Y := 2.0
const CUT := 1.15
## The render layer its walls and furniture are on (the sun leaves it out).
const LAYER := 1 << 18
const STEP := 0.2
const RING := 0.30

static var rooms: Array = []

var id := ""
## The plan: ["cap", x0, z0, x1, z1, radius] or ["box", x, z, half x, half z].
var shapes: Array = []
## The roof's height at its middle, and where the walls stop and it begins.
var tall := 2.7
var spring := 1.9
## How broken the walls are (1 a cave, 0 built).
var rough := 1.0
var wall_mat: StandardMaterial3D
var floor_mat: StandardMaterial3D
var ambient := Color(0.30, 0.37, 0.48)
var ambient_energy := 0.30
## The camera's distance while someone's in it, of the island's usual one.
var zoom := 0.33
## Where somebody coming in stands (this room's own space) and faces; and outside.
var in_at := Vector3.ZERO
var in_yaw := 0.0
var out_at := Vector3.ZERO
var out_yaw := 0.0
var env: Environment

var _lo := Vector2.ZERO
var _hi := Vector2.ZERO
var _above: Array[GeometryInstance3D] = []
var _pool_mat: StandardMaterial3D
var _down := false
var _lamps: Array = []
var _t := 0.0
var _drip_t := 3.0
var drips := false
## A pool the sea comes up into: [x, z, radius], or nothing.
var pool: Array = []
const POOL_Y := -0.13
var _noise := FastNoiseLite.new()

## The room a point is in, or null.
static func holding(p: Vector3) -> HiddenRoom:
	if p.x < FAR_X - SPACING * 0.5:
		return null
	for r in rooms:
		if is_instance_valid(r) and absf(p.x - r.global_position.x) < SPACING * 0.5:
			return r
	return null

## Where somebody is as far as the island's concerned: at the door, if they're in a room.
static func on_the_map(p: Vector3) -> Vector3:
	var r := holding(p)
	return r.out_at if r != null else p

static func of(p_id: String) -> HiddenRoom:
	for r in rooms:
		if is_instance_valid(r) and r.id == p_id:
			return r
	return null

func _init(p_id: String = "") -> void:
	id = p_id
	name = "Room_" + p_id
	_noise.seed = hash(p_id)
	_noise.frequency = 0.9

func _enter_tree() -> void:
	rooms = rooms.filter(func(r) -> bool: return is_instance_valid(r) and r.is_inside_tree() and r != self)
	position = Vector3(FAR_X + SPACING * float(rooms.size()), FLOOR_Y, 0.0)
	rooms.append(self)

func _exit_tree() -> void:
	rooms.erase(self)

func _ready() -> void:
	# (Not drawn with nobody in it: it's a long way off, but the horizon's a long way off.)
	visible = false
	Cycle.phase_changed.connect(_on_phase)

## Signed distance from the walls at a point of the plan: under 0 inside.
func dist(p: Vector2) -> float:
	var d := INF
	for s: Array in shapes:
		if s[0] == "cap":
			var a := Vector2(s[1], s[2])
			var b := Vector2(s[3], s[4])
			var ab := b - a
			var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
			d = minf(d, p.distance_to(a + ab * t) - float(s[5]))
		else:
			var q := (p - Vector2(s[1], s[2])).abs() - Vector2(s[3], s[4])
			d = minf(d, Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0))
	return d

## Outward from the nearest wall.
func away(p: Vector2) -> Vector2:
	var e := 0.02
	var g := Vector2(dist(p + Vector2(e, 0)) - dist(p - Vector2(e, 0)), dist(p + Vector2(0, e)) - dist(p - Vector2(0, e)))
	return g.normalized() if g.length() > 0.0001 else Vector2.RIGHT

func contains(p: Vector3) -> bool:
	var l := to_local(p)
	return l.y > -1.0 and l.y < tall + 1.0 and dist(Vector2(l.x, l.z)) < 0.3

## Where the camera looks for somebody at `p`: toward them, but keeping the room in view.
func focus(p: Vector3) -> Vector3:
	var mid := to_global(Vector3((_lo.x + _hi.x) * 0.5, 0.4, (_lo.y + _hi.y) * 0.5))
	return mid.lerp(Vector3(p.x, mid.y, p.z), 0.62)

# ---- building it ----

## Build the floor, the walls and the roof from the plan, then hang `dress`'s furniture
## in it: a Callable given a MeshKit to draw with.
func build(dress: Callable = Callable()) -> void:
	_lo = Vector2(INF, INF)
	_hi = Vector2(-INF, -INF)
	for s: Array in shapes:
		var r := Vector2(s[5], s[5]) if s[0] == "cap" else Vector2(s[3], s[4])
		for c: Vector2 in ([Vector2(s[1], s[2]), Vector2(s[3], s[4])] if s[0] == "cap" else [Vector2(s[1], s[2])]):
			_lo = _lo.min(c - r)
			_hi = _hi.max(c + r)
	if wall_mat == null:
		wall_mat = _coat("rock", Color(2.1, 2.02, 1.92), 1.6)
	if floor_mat == null:
		floor_mat = _coat("dirt", Color(1.8, 2.4, 3.8), 1.4)
	var loop := _outline()
	_build_floor()
	_build_walls(loop)
	_build_roof()
	if not pool.is_empty():
		_build_pool()
	_build_shell(loop)
	if dress.is_valid():
		var k := MeshKit.new()
		dress.call(k)
		k.finish(self)
	for g in find_children("*", "GeometryInstance3D", true, false):
		var gi := g as GeometryInstance3D
		if gi.layers == 1:
			gi.layers = LAYER
	_show_above(false)

static func _coat(kind: String, tint: Color, tile: float, roughness: float = 0.95, bump: float = 1.2) -> StandardMaterial3D:
	var m := Look.textured(kind, tint, tile, roughness, bump)
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.metallic_specular = 0.25
	return m

# Round the plan's edge, in order, a point every RING m: marching squares on dist().
func _outline() -> PackedVector2Array:
	var o := _lo - Vector2(0.6, 0.6)
	var nx := int(ceil((_hi.x - _lo.x + 1.2) / STEP)) + 1
	var nz := int(ceil((_hi.y - _lo.y + 1.2) / STEP)) + 1
	var v := PackedFloat32Array()
	v.resize(nx * nz)
	for j in nz:
		for i in nx:
			v[j * nx + i] = dist(o + Vector2(float(i), float(j)) * STEP)
	var next := {}
	var spot := {}
	for j in nz - 1:
		for i in nx - 1:
			var c := [Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i + 1, j + 1), Vector2i(i, j + 1)]
			var outs := []
			var ins := []
			for e in 4:
				var a: Vector2i = c[e]
				var b: Vector2i = c[(e + 1) % 4]
				var va := v[a.y * nx + a.x]
				var vb := v[b.y * nx + b.x]
				if (va < 0.0) == (vb < 0.0):
					continue
				var lo_n := a if (a.x < b.x or a.y < b.y) else b
				var key := Vector3i(lo_n.x, lo_n.y, 0 if a.y == b.y else 1)
				spot[key] = (o + Vector2(a) * STEP).lerp(o + Vector2(b) * STEP, va / (va - vb))
				if va < 0.0:
					outs.append(key)
				else:
					ins.append(key)
			for q in outs.size():
				next[outs[q]] = ins[q]
	# (The longest loop: there's only the one, unless a shape stands apart.)
	var best: Array = []
	var seen := {}
	for start in next:
		if seen.has(start):
			continue
		var loop: Array = []
		var at = start
		while next.has(at) and not seen.has(at):
			seen[at] = true
			loop.append(spot[at])
			at = next[at]
		if loop.size() > best.size():
			best = loop
	var length := 0.0
	for i in best.size():
		length += (best[i] as Vector2).distance_to(best[(i + 1) % best.size()])
	var n := maxi(8, int(round(length / RING)))
	var out := PackedVector2Array()
	var want := 0.0
	var gone := 0.0
	var i := 0
	while out.size() < n and i < best.size():
		var a: Vector2 = best[i]
		var b: Vector2 = best[(i + 1) % best.size()]
		var l := a.distance_to(b)
		while want <= gone + l and out.size() < n:
			out.append(a.lerp(b, (want - gone) / maxf(l, 0.00001)))
			want += length / float(n)
		gone += l
		i += 1
	return out

func _wall_at(p: Vector2, y: float) -> Vector3:
	var n := away(p)
	var out := 0.03 * y
	if y > CUT:
		# Leaning in to meet the roof.
		out -= 0.30 * pow(minf(1.0, (y - CUT) / maxf(spring - CUT, 0.01)), 2.0) * (1.0 if rough > 0.0 else 0.0)
	if rough > 0.0:
		var q := Vector3(p.x, y * 1.4, p.y)
		out += rough * (0.17 * (_noise.get_noise_3dv(q) + 0.55) + 0.07 * _noise.get_noise_3dv(q * 3.7))
	return Vector3(p.x + n.x * out, y, p.y + n.y * out)

func _shade(p: Vector2, y: float) -> Color:
	var c := 0.86 + 0.16 * _noise.get_noise_2dv(p * 2.3 + Vector2(y * 3.0, 7.0))
	# Damp, and dirt off the floor, at the foot.
	c *= lerpf(0.55, 1.0, smoothstep(-0.05, 0.75, y))
	return Color(c, c, c)

func _build_walls(loop: PackedVector2Array) -> void:
	# (Its top goes up past the roof's edge, so the two never part.)
	var rows := [-0.08, 0.28, 0.58, 0.88, CUT]
	var k := maxi(1, int(round((spring - CUT) / 0.34)))
	for q in k:
		rows.append(lerpf(CUT, spring, float(q + 1) / float(k)))
	rows.append(spring + 0.42)
	var n := loop.size()
	var pt: Array = []
	var cl: Array = []
	for y: float in rows:
		var a := PackedVector3Array()
		var c := PackedColorArray()
		for i in n:
			a.append(_wall_at(loop[i], y))
			c.append(_shade(loop[i], y))
		pt.append(a)
		cl.append(c)
	# Its slope at each point from the points about it, so the low part and the high part
	# are one wall though they're drawn apart.
	var nm: Array = []
	for r in rows.size():
		var a := PackedVector3Array()
		for i in n:
			var along: Vector3 = pt[r][(i + 1) % n] - pt[r][(i + n - 1) % n]
			var up: Vector3 = pt[mini(r + 1, rows.size() - 1)][i] - pt[maxi(r - 1, 0)][i]
			var o := along.cross(up).normalized()
			var w := away(loop[i])
			a.append(-o if o.dot(Vector3(w.x, 0.0, w.y)) > 0.0 else o)
		nm.append(a)
	# Wound to face in, whichever way round the loop came out.
	var t0: Vector3 = pt[1][0]
	var turned: bool = (t0 - (pt[2][1] as Vector3)).cross(t0 - (pt[1][1] as Vector3)).dot(nm[1][0]) < 0.0
	for high in 2:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for r in rows.size() - 1:
			if (float(rows[r]) > CUT - 0.01) != (high == 1):
				continue
			for i in n:
				var j := (i + 1) % n
				var q := [[r, i], [r, j], [r + 1, j], [r + 1, i]]
				var order := [0, 1, 2, 0, 2, 3] if (i + r) % 2 == 0 else [0, 1, 3, 1, 2, 3]
				if turned:
					order.reverse()
				for t: int in order:
					var e: Array = q[t]
					st.set_normal(nm[e[0]][e[1]])
					st.set_color(cl[e[0]][e[1]])
					st.add_vertex(pt[e[0]][e[1]])
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = wall_mat
		add_child(mi)
		if high == 1:
			_above.append(mi)
	# The cut: the rock the wall's face stands in, near black, a hand's breadth of it.
	var cut := SurfaceTool.new()
	cut.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		var a := loop[i]
		var b := loop[(i + 1) % n]
		var na := away(a) * 0.55
		var nb := away(b) * 0.55
		var p := [_wall_at(a, CUT), _wall_at(b, CUT), Vector3(b.x + nb.x, CUT, b.y + nb.y), Vector3(a.x + na.x, CUT, a.y + na.y)]
		for t: int in [0, 1, 2, 0, 2, 3]:
			cut.set_color(Color(0.10, 0.10, 0.11) if t < 2 else Color(0.0, 0.0, 0.0))
			cut.add_vertex(p[t])
		# And down the back of it, so nothing under the near wall shows past its foot.
		var d := [p[3], p[2], p[2] + Vector3(nb.x, -CUT - 0.25, nb.y), p[3] + Vector3(na.x, -CUT - 0.25, na.y)]
		for t: int in [0, 1, 2, 0, 2, 3]:
			cut.set_color(Color.BLACK)
			cut.add_vertex(d[t])
	var cm := StandardMaterial3D.new()
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.vertex_color_use_as_albedo = true
	cm.vertex_color_is_srgb = true
	cm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var ci := MeshInstance3D.new()
	ci.mesh = cut.commit()
	ci.material_override = cm
	ci.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ci)
	# And under it all, dark: the sea's down there, and it shines.
	var under := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(SPACING, SPACING) * 0.98
	under.mesh = pm
	under.material_override = cm
	under.position.y = -0.24 if pool.is_empty() else -1.3
	under.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var black := StandardMaterial3D.new()
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.albedo_color = Color.BLACK
	under.material_override = black
	add_child(under)

# A grid over the plan, `y_of` high, wherever it's within `reach` of the inside.
func _sheet(reach: float, step: float, y_of: Callable, col_of: Callable) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var o := _lo - Vector2(reach + 0.1, reach + 0.1)
	var nx := int(ceil((_hi.x - o.x + reach + 0.1) / step))
	var nz := int(ceil((_hi.y - o.y + reach + 0.1) / step))
	for j in nz:
		for i in nx:
			var a := o + Vector2(float(i), float(j)) * step
			if dist(a + Vector2(step, step) * 0.5) > reach:
				continue
			var c := [a, a + Vector2(step, 0.0), a + Vector2(step, step), a + Vector2(0.0, step)]
			for t: int in [0, 1, 2, 0, 2, 3]:
				var p: Vector2 = c[t]
				st.set_color(col_of.call(p))
				st.add_vertex(Vector3(p.x, y_of.call(p), p.y))
	st.generate_normals()
	return st.commit()

func _build_floor() -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _sheet(0.45, 0.16, func(p: Vector2) -> float: return rough * 0.035 * _noise.get_noise_2dv(p * 2.6) - _dip(p),
		func(p: Vector2) -> Color:
			var c := (0.90 + 0.18 * _noise.get_noise_2dv(p * 1.7 + Vector2(40.0, 0.0))) * lerpf(1.0, 0.62, smoothstep(-0.7, 0.05, dist(p)))
			return Color(c, c, c))
	mi.material_override = floor_mat
	add_child(mi)

func _dip(p: Vector2) -> float:
	if pool.is_empty():
		return 0.0
	return 1.1 * smoothstep(float(pool[2]) + 0.35, float(pool[2]) - 0.45, p.distance_to(Vector2(pool[0], pool[1])))

func _build_pool() -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.035, 0.085, 0.09)
	m.roughness = 0.06
	m.metallic_specular = 0.9
	m.normal_enabled = true
	m.normal_texture = Look.mipped("res://art/textures/sea_ripples.png", true)
	m.normal_scale = 0.22
	m.uv1_scale = Vector3(1.6, 1.6, 1.6)
	var d := PlaneMesh.new()
	d.size = Vector2(2.0, 2.0) * (float(pool[2]) + 0.5)
	var mi := MeshInstance3D.new()
	mi.name = "Pool"
	mi.mesh = d
	mi.material_override = m
	mi.position = Vector3(pool[0], POOL_Y, pool[1])
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_pool_mat = m
	var b := StaticBody3D.new()
	b.collision_layer = 1
	b.collision_mask = 0
	add_child(b)
	var c := CylinderShape3D.new()
	c.radius = float(pool[2]) - 0.05
	c.height = 1.2
	var cs := CollisionShape3D.new()
	cs.shape = c
	cs.position = Vector3(pool[0], 0.6, pool[1])
	b.add_child(cs)

func _build_roof() -> void:
	var wide := 0.0
	for s: Array in shapes:
		wide = maxf(wide, float(s[5]) if s[0] == "cap" else minf(s[3], s[4]))
	var mi := MeshInstance3D.new()
	mi.mesh = _sheet(0.6, 0.3, func(p: Vector2) -> float:
			var d := dist(p)
			var u := clampf(-d / maxf(minf(wide, 2.2), 0.1), 0.0, 1.0)
			return spring + (tall - spring) * sqrt(1.0 - pow(1.0 - u, 2.0)) + rough * 0.16 * _noise.get_noise_2dv(p * 1.9 + Vector2(0.0, 60.0)),
		func(p: Vector2) -> Color:
			var c := 0.72 + 0.20 * _noise.get_noise_2dv(p * 2.1 + Vector2(20.0, 20.0))
			return Color(c, c, c))
	mi.material_override = wall_mat
	add_child(mi)
	_above.append(mi)
	# The vault as it's drawn, for the view from behind a keeper to stay under: it comes down a
	# good way lower at the walls than the lid does.
	var vault := ConcavePolygonShape3D.new()
	vault.backface_collision = true
	vault.set_faces(mi.mesh.get_faces())
	var cs := CollisionShape3D.new()
	cs.shape = vault
	Geo.overhead(self).add_child(cs)

# What stops a keeper (and the ground view's camera): the walls, a floor, a lid.
func _build_shell(loop: PackedVector2Array) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	var f := PackedVector3Array()
	var n := loop.size()
	for i in n:
		var a := Vector3(loop[i].x, -0.5, loop[i].y)
		var b := Vector3(loop[(i + 1) % n].x, -0.5, loop[(i + 1) % n].y)
		var up := Vector3(0.0, 4.5, 0.0)
		f.append_array([a, b, b + up, a, b + up, a + up])
	var tri := ConcavePolygonShape3D.new()
	tri.backface_collision = true
	tri.set_faces(f)
	var cs := CollisionShape3D.new()
	cs.shape = tri
	body.add_child(cs)
	var mid := (_lo + _hi) * 0.5
	var size := _hi - _lo + Vector2(3.0, 3.0)
	Geo.box_shape(body, Vector3(size.x, 1.0, size.y), Vector3(mid.x, -0.5, mid.y))
	Geo.box_shape(body, Vector3(size.x, 0.5, size.y), Vector3(mid.x, tall + 0.35, mid.y))

var _days: Array = []

## Day, seen from inside: the way out. (Overhead, only as much of it as there's wall.)
func daylight(at: Vector3, into: Vector3, w: float, h: float, energy: float = 1.8) -> void:
	# A hazy sky, brightest low down, and something greyer under it.
	var haze := GradientTexture2D.new()
	haze.gradient = Gradient.new()
	haze.gradient.offsets = PackedFloat32Array([0.0, 0.34, 0.52, 0.66, 1.0])
	haze.gradient.colors = PackedColorArray([Color(0.70, 0.83, 0.99), Color(0.86, 0.93, 1.0), Color(0.97, 0.98, 0.98), Color(0.74, 0.82, 0.85), Color(0.60, 0.68, 0.70)])
	haze.fill_from = Vector2(0.0, 0.0)
	haze.fill_to = Vector2(0.0, 1.0)
	var mats: Array[StandardMaterial3D] = []
	for part in 2:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_texture = haze
		mats.append(m)
		var q := QuadMesh.new()
		var lo := 0.0 if part == 0 else CUT
		var hi := CUT if part == 0 else h
		q.size = Vector2(w, hi - lo)
		var mi := MeshInstance3D.new()
		mi.mesh = q
		m.uv1_scale = Vector3(1.0, (hi - lo) / h, 1.0)
		m.uv1_offset = Vector3(0.0, 1.0 - hi / h, 0.0)
		mi.material_override = m
		mi.position = Vector3(at.x, (lo + hi) * 0.5, at.z)
		mi.rotation.y = atan2(into.x, into.z)
		mi.layers = LAYER
		if part == 0:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			_above.append(mi)
		add_child(mi)
	_days.append([mats, lamp(at + into * 0.7 + Vector3(0.0, 1.0, 0.0), Color(0.68, 0.82, 1.0), energy, 4.6), energy])
	_show_above(_down)

## Beams and boards over people's heads: drawn on the ground, not from above.
func overhead(k: MeshKit) -> void:
	var out := k.finish(self)
	for key in out:
		(out[key] as GeometryInstance3D).layers = LAYER
		_above.append(out[key])
	_show_above(_down)

## Something solid in the room, to walk round.
func block(size: Vector3, at: Vector3, yaw: float = 0.0) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	b.collision_mask = 0
	add_child(b)
	Geo.box_shape(b, size, Vector3.ZERO)
	b.position = at
	b.rotation.y = yaw

## A lamp in it. `flicker`: a flame's.
func lamp(at: Vector3, col: Color, energy: float, reach: float, flicker: float = 0.0, shadows: bool = false) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = at
	l.light_color = col
	l.light_energy = energy
	l.omni_range = reach
	l.omni_attenuation = 1.3
	l.shadow_enabled = shadows
	l.shadow_blur = 1.6
	add_child(l)
	_lamps.append([l, energy, flicker, randf() * 10.0])
	return l

static var _soft: GradientTexture2D

## Dust in the light, drifting.
func motes(at: Vector3, size: Vector3, n: int, col: Color = Color(1.0, 0.9, 0.7, 0.35)) -> void:
	var p := CPUParticles3D.new()
	p.amount = n
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = size * 0.5
	p.direction = Vector3(0.3, 0.2, 0.1)
	p.spread = 180.0
	p.gravity = Vector3(0.0, -0.004, 0.0)
	p.initial_velocity_min = 0.01
	p.initial_velocity_max = 0.05
	var q := QuadMesh.new()
	q.size = Vector2(0.016, 0.016)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.disable_fog = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_color = col
	if _soft == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		_soft = GradientTexture2D.new()
		_soft.gradient = g
		_soft.fill = GradientTexture2D.FILL_RADIAL
		_soft.fill_from = Vector2(0.5, 0.5)
		_soft.fill_to = Vector2(1.0, 0.5)
		_soft.width = 32
		_soft.height = 32
	m.albedo_texture = _soft
	q.material = m
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = at
	add_child(p)

## What a camera in here sees by: the world's own picture settings, with the sky, the
## fog and nearly all the light taken out.
func environment(world: Environment) -> Environment:
	if env == null:
		env = world.duplicate() as Environment if world != null else Environment.new()
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color.BLACK
		env.fog_enabled = false
		env.volumetric_fog_enabled = false
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = ambient
		env.ambient_light_energy = ambient_energy
		env.ambient_light_sky_contribution = 0.0
		env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
		env.adjustment_saturation = 1.0
		env.adjustment_brightness = 1.0
	return env

func _show_above(on: bool) -> void:
	_down = on
	# (Bright enough to be seen by from above, it burned the walls beside it white from close to.)
	for d: Array in _days:
		for m: StandardMaterial3D in d[0]:
			m.albedo_color = Color.WHITE * (0.92 if on else 1.15)
		(d[1] as OmniLight3D).light_energy = float(d[2]) * (0.34 if on else 1.0)
	for g in _above:
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY

func _process(delta: float) -> void:
	_t += delta
	var here := false
	for p in get_tree().get_nodes_in_group("player"):
		if p is Node3D and holding(p.global_position) == self:
			here = true
			break
	# Nobody in it: nothing burning, nothing drawn for it.
	visible = here
	for a: Array in _lamps:
		var l: OmniLight3D = a[0]
		l.visible = here
		if here and float(a[2]) > 0.0:
			var t := _t + float(a[3])
			l.light_energy = float(a[1]) * (1.0 + float(a[2]) * (0.5 * sin(t * 9.1) * sin(t * 6.3) + 0.5 * sin(t * 2.7)))
	if not here:
		return
	var ground := CameraDirector.eye != null and CameraDirector.eye.blend > 0.55
	if ground != _down:
		_show_above(ground)
	if _pool_mat != null:
		_pool_mat.uv1_offset = Vector3(0.03 * _t, 0.02 * sin(_t * 0.3), 0.0)
	if drips:
		_drip_t -= delta
		if _drip_t <= 0.0:
			_drip_t = randf_range(1.4, 5.0)
			Audio.ambient_sfx("drip", to_global(Vector3(randf_range(_lo.x, _hi.x), 0.0, randf_range(_lo.y, _hi.y))), -7.0, 0.25)

# ---- in and out ----

func go_in(k: Node3D) -> void:
	visible = true
	_carry(k, to_global(in_at), in_yaw)

func go_out(k: Node3D) -> void:
	_carry(k, out_at, out_yaw)

static func _carry(k: Node3D, at: Vector3, yaw: float) -> void:
	k.global_position = at + Vector3(0.0, 0.05, 0.0)
	k.set("velocity", Vector3.ZERO)
	k.set("facing", yaw)
	k.rotation.y = yaw

# The horn: out, whoever's in there.
func _on_phase(p: int) -> void:
	if p == Cycle.Phase.DAY or Net.is_client():
		return
	var any := false
	for k in get_tree().get_nodes_in_group("player"):
		if k is Node3D and holding(k.global_position) == self:
			go_out(k)
			any = true
	if any:
		Events.message.emit("The horn's going. Out, and pull the door to behind you.")

# ---- what's been opened, for the rest of the run ----

## Something hidden's been opened: known for the rest of the run, on every machine.
## Whoever decides calls it (this machine alone, or the LAN's host).
static func open_secret(key: String) -> void:
	if Run.secrets.has(key):
		return
	Net.relay_secret(key)
	heard_secret(key)

static func heard_secret(key: String) -> void:
	if not Run.secrets.has(key):
		Run.secrets.append(key)
		Events.secret_found.emit(key)
	for n in Engine.get_main_loop().get_nodes_in_group("secrets"):
		n.on_secret(key)
