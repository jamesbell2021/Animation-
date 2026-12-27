class_name RockDress
extends RefCounted
## What makes the islands' edges rock rather than a bank of painted ground: buttresses and
## fallen blocks standing out of the cliffs, split in the same beds as the terrain's own
## rock; clods of turf breaking over the clifftop; wrack hanging off the ledges the tide
## leaves. Looks only: nothing here can be walked on or bumped into, and nothing stands
## higher than the ground beside it where a keeper walks. Each island's is one mesh of
## rock and one of turf.

const EARTH := Color(0.17, 0.12, 0.08)

static var _turf: StandardMaterial3D

static func turf_mat() -> StandardMaterial3D:
	if _turf == null:
		_turf = Look.textured("grass", Color(3.6, 3.0, 5.0), 1.6, 0.97, 1.0)
		_turf.vertex_color_use_as_albedo = true
		_turf.vertex_color_is_srgb = true
		_turf.metallic_specular = 0.15
	return _turf

## Points along a coast: marching out from `c` on each bearing until `past` (a signed
## distance: negative on the island) changes sign, then keeping one every `every` metres.
## Each is [place on the edge, the way out].
static func edge(c: Vector2, past: Callable, every: float, reach: float = 34.0) -> Array:
	var ring: Array[Vector2] = []
	for i in 360:
		var a := deg_to_rad(float(i))
		var d := Vector2(sin(a), cos(a))
		var r0 := 1.0
		var r := 1.0
		while r < reach and float(past.call(c.x + d.x * r, c.y + d.y * r)) < 0.0:
			r0 = r
			r += 0.7
		for k in 5:
			var m := (r0 + r) * 0.5
			if float(past.call(c.x + d.x * m, c.y + d.y * m)) < 0.0:
				r0 = m
			else:
				r = m
		ring.append(c + d * r)
	var out := []
	var last := Vector2.INF
	for i in 360:
		var p := ring[i]
		if last != Vector2.INF and p.distance_to(last) < every:
			continue
		var t := ring[(i + 3) % 360] - ring[(i + 357) % 360]
		var n := Vector2(-t.y, t.x).normalized()
		if n.dot(p - c) < 0.0:
			n = -n
		out.append([p, n])
		last = p
	return out

static func _stand(p: Vector2, y: float, out: Vector2, lean: float = 0.0) -> Transform3D:
	var b := Basis(Vector3.UP, atan2(out.x, out.y))
	return Transform3D(b * Basis(Vector3.RIGHT, lean), Vector3(p.x, y, p.y))

# Whether anything has to be kept clear here: beaches, the bridge's ends, a slip.
static func _clear(p: Vector2) -> bool:
	if Terrain.beach_weight(p.x, p.y) > 0.03 or Terrain.holm_beach_weight(p.x, p.y) > 0.03 or Terrain.islet_slip_weight(p.x, p.y) > 0.03:
		return false
	var b := Terrain.bridge_coords(p.x, p.y)
	return not (b.x > -0.12 and b.x < 1.12 and b.y < 1.5)

## Buttresses and blocks down a sea cliff. `top` is the height of the ground behind it at a
## point; `foot` how far out from the edge the cliff's foot is.
static func cliffs(kit: RockKit, coast: Array, foot: float, base: Color, dark: Color, salt: int) -> void:
	var sea := Terrain.SEA_LEVEL
	for i in coast.size():
		var p: Vector2 = coast[i][0]
		var n: Vector2 = coast[i][1]
		var s := salt + i * 7
		if not _clear(p) or not _clear(p + n * foot):
			continue
		var back := p - n * 0.5
		var top := Terrain.height_at(back.x, back.y)
		var rise := top - sea
		if rise < 0.8:
			continue
		# A buttress: a tall split block, its head just under the turf.
		var tall := RockKit._h(s, 1)
		var head := top - 0.16 - 0.75 * tall * tall * rise
		var h := head - (sea - 0.7)
		var wide := 1.5 + 1.1 * RockKit._h(s, 2)
		var deep := 1.2 + 0.6 * RockKit._h(s, 3)
		var out_by := foot * (0.42 + 0.22 * RockKit._h(s, 4))
		# (A stone's foot is a quarter of its height under its origin, its head half over.)
		kit.stone(_stand(p + n * out_by, sea - 0.7 + h / 3.0, n, -0.06), s, Vector3(wide, h / 0.75, deep), base.lerp(dark, 0.55 * RockKit._h(s, 5)), 0.45, sea, 10)
		# A fallen block or two at its foot, awash.
		if RockKit._h(s, 6) > 0.35:
			var q := p + n * (foot * (1.0 + 0.5 * RockKit._h(s, 7))) + Vector2(-n.y, n.x) * (RockKit._h(s, 8) - 0.5) * 1.6
			var z := 0.5 + 0.75 * RockKit._h(s, 9)
			kit.stone(Transform3D(Basis(Vector3.UP, float(s)), Vector3(q.x, maxf(Terrain.height_at(q.x, q.y), sea - 0.45) + z * 0.1, q.y)), s + 3, Vector3(z * 1.4, z * 0.95, z * 1.1), dark.lerp(base, 0.5), 0.0, sea)
		# Wrack hung over the wet ledges.
		if RockKit._h(s, 10) > 0.4:
			var w := p + n * (out_by + deep * 0.52)
			kit.wrack(Vector3(w.x, sea + 0.3, w.y), Vector3(n.x * 0.25, -1.0, n.y * 0.25).normalized(), Vector3(n.x, 0.25, n.y).normalized(), 0.55, s)

## Turf breaking over the edge. `drop` is how far its tongues hang.
static func lip(kit: RockKit, coast: Array, green: Color, salt: int, drop: float = 0.3) -> void:
	for i in coast.size():
		var p: Vector2 = coast[i][0]
		var n: Vector2 = coast[i][1]
		var s := salt + i * 5
		if not _clear(p):
			continue
		var j := RockKit._h(s, 2)
		if j < 0.1:
			continue
		var at := p + n * (0.05 + 0.2 * RockKit._h(s, 3))
		# Where the ground has begun to fall, and no further: a clod can't hang on nothing.
		var y := Terrain.height_at(at.x, at.y)
		var in_y := Terrain.height_at(at.x - n.x * 0.5, at.y - n.y * 0.5)
		if in_y - y > 0.75 or in_y < Terrain.SEA_LEVEL + 0.9:
			continue
		var tone := green.lerp(Terrain.GRASS_B, 0.35 + 0.5 * RockKit._h(s, 4)).lerp(Color(0.44, 0.42, 0.2), 0.3 * RockKit._h(s, 5))
		var dir := Vector3(n.x, -clampf((in_y - y) * 1.2, 0.0, 0.7), n.y).normalized()
		kit.sod(Vector3(at.x, lerpf(y, in_y, 0.35) + 0.02, at.y), dir, 0.8 + 0.4 * j, 0.1, tone, EARTH, s, drop)

## The crag the lighthouse stands on: split blocks up the walls either side of the ledge,
## none of them out over it, and turf along the ledge's edge and round the top.
static func crag(kit: RockKit, turf: RockKit, base: Color, dark: Color) -> void:
	var a := 0.0
	var i := 0
	while a < 360.0:
		var s := 5200 + i * 7
		var d := Vector2(sin(deg_to_rad(a)), cos(deg_to_rad(a)))
		var at := Terrain.ledge_s(d.x, d.y)
		var by_ladder := absf(wrapf(a - 66.0, -180.0, 180.0)) < 9.0
		if not by_ladder:
			if at >= 0.0:
				var rho := Terrain.ledge_radius(at)
				var ledge := Terrain.ledge_height(at)
				# Under the ledge.
				if ledge - Terrain.PLATEAU_HEIGHT > 0.9:
					_block(kit, d * (rho + Terrain.LEDGE_HALF + Terrain.CRAG_BLEND * 0.45), d, Terrain.PLATEAU_HEIGHT - 0.3, ledge - 0.14 - 0.5 * RockKit._h(s, 1) * (ledge - Terrain.PLATEAU_HEIGHT), 0.95, s, base, dark)
				if ledge - Terrain.PLATEAU_HEIGHT > 0.5 and RockKit._h(s, 8) > 0.45:
					var e := d * (rho + Terrain.LEDGE_HALF - 0.02)
					turf.sod(Vector3(e.x, ledge - 0.06, e.y), Vector3(d.x, -0.35, d.y).normalized(), 0.6, 0.07, Terrain.GRASS_A.lerp(Terrain.GRASS_B, RockKit._h(s, 9)), EARTH, s, 0.16)
				# Over it: thin, back in the wall.
				if Terrain.CRAG_TOP - ledge > 0.9:
					_block(kit, d * (rho - Terrain.LEDGE_HALF - Terrain.CRAG_BLEND * 0.62), d, ledge - 0.3, Terrain.CRAG_TOP - 0.12 - 0.45 * RockKit._h(s, 2) * (Terrain.CRAG_TOP - ledge), 0.62, s + 3, base, dark)
			else:
				_block(kit, d * (Terrain.LEDGE_R0 - Terrain.LEDGE_HALF + Terrain.CRAG_BLEND * 0.5), d, Terrain.PLATEAU_HEIGHT - 0.3, Terrain.CRAG_TOP - 0.14 - 1.6 * RockKit._h(s, 3), 0.95, s, base, dark)
			if at < 0.0 or Terrain.CRAG_TOP - Terrain.ledge_height(at) > 0.7:
				var rr := (Terrain.ledge_radius(at) if at >= 0.0 else Terrain.LEDGE_R0) - Terrain.LEDGE_HALF - (Terrain.CRAG_BLEND if at >= 0.0 else 0.0)
				var e := d * (rr + 0.06)
				if RockKit._h(s, 12) > 0.15:
					turf.sod(Vector3(e.x, Terrain.CRAG_TOP - 0.05, e.y), Vector3(d.x, -0.35, d.y).normalized(), 0.75, 0.08, Terrain.GRASS_A.lerp(Terrain.GRASS_B, RockKit._h(s, 13)), EARTH, s + 1, 0.22)
		a += 8.0
		i += 1

static func _block(kit: RockKit, p: Vector2, out: Vector2, y0: float, y1: float, deep: float, s: int, base: Color, dark: Color) -> void:
	var h := y1 - y0
	if h < 0.5:
		return
	kit.stone(_stand(p, y0 + h / 3.0, out, -0.04), s, Vector3(0.9 + 0.7 * RockKit._h(s, 21), h / 0.75, deep * (0.85 + 0.3 * RockKit._h(s, 22))), base.lerp(dark, 0.6 * RockKit._h(s, 23)), 0.5, INF, 9)

## The holm's ground starts a hand's breadth past where the main island's stops (its grid
## doesn't divide the width evenly), which showed as a ribbon of sea along the foot of the
## holm's cliff. This closes it: looks only, the two meshes and their collision are as they were.
static func seam() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Seam"
	mi.mesh = Baked.take("ground_seam", _seam_mesh)
	mi.material_override = Look.crag_mat()
	return mi

static func _seam_mesh() -> ArrayMesh:
	var half := Terrain.GRID_HALF
	var step := Terrain.GRID_STEP
	var n := int(roundf(half * 2.0 / step)) + 1
	var x0 := -half + float(n - 1) * step
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in n - 1:
		var z0 := -half + float(j) * step
		for q: Vector2 in [Vector2(x0, z0), Vector2(half, z0), Vector2(half, z0 + step), Vector2(x0, z0), Vector2(half, z0 + step), Vector2(x0, z0 + step)]:
			var h := Terrain.height_at(q.x, q.y)
			var nrm := Terrain.normal_at(q.x, q.y)
			var steep := 1.0 - absf(nrm.y)
			var l := Terrain.layers_at(q.x, q.y, h, steep)
			st.set_normal(nrm)
			st.set_color(Terrain.color_at(q.x, q.y, h, steep))
			st.set_uv(Vector2(l.x, l.y))
			st.set_uv2(Vector2(l.z, l.w))
			st.add_vertex(Vector3(q.x, h, q.y))
	return st.commit()
