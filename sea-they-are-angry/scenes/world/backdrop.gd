class_name Backdrop
extends RefCounted
## What lies beyond the ground anyone can walk on, so the world does not stop at an edge
## when it is seen from a keeper's shoulder: the sea out to the horizon, the land behind
## Kirkhaven and the headlands that hold its bay, and far land seen from the rock. Looks
## only: none of it has a collision shape, and all of it is still (no script runs).
##
## Kept inside 200 m of the middle of things: the fast game's cameras see 220 m.

## The far sea lies this far under the real one (whose swell would otherwise cut it).
const SEA_DROP := 0.45
const SEA_SIZE := 3000.0
## The bay's shore, as z at x: Kirkhaven lies at the head of a bay, the land running
## out to a headland on each hand.
const BAY_Z := 15.0
const BAY_CURVE := 0.0042
## The rings of the far land, as metres out from the walked ground's edge.
const NEAR_RINGS := [0.0, 1.5, 4.0, 8.0]
const FAR_RINGS := [7.0, 12.0, 20.0, 32.0, 48.0, 68.0, 92.0, 120.0, 150.0]
const FAR_EVERY := 8

static var _noise: FastNoiseLite

static func _n() -> FastNoiseLite:
	if _noise == null:
		_noise = FastNoiseLite.new()
		_noise.seed = 1798
		_noise.frequency = 0.012
		_noise.fractal_octaves = 4
	return _noise

## The sea out to the horizon: one big still sheet just under the real, moving one. Given
## that one's material (`water`) it's the same water, ripples and all, and nobody can see
## where one ends and the other begins; without, dark and smooth enough to take the moon.
static func far_sea(parent: Node3D, at: Vector3 = Vector3.ZERO, water: ShaderMaterial = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "FarSea"
	var pm := PlaneMesh.new()
	pm.size = Vector2(SEA_SIZE, SEA_SIZE)
	mi.mesh = pm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.035, 0.085, 0.105)
	m.roughness = 0.2
	m.metallic_specular = 0.55
	mi.material_override = m if water == null else water
	if water != null:
		mi.set_instance_shader_parameter("level_sheet", 1.0)
	mi.position = Vector3(at.x, Terrain.SEA_LEVEL - SEA_DROP, at.z)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

# ---- Kirkhaven ----

# How far inland of the bay's shore a point is (under 0: out in the bay).
static func _inland(x: float, z: float) -> float:
	var out := maxf(absf(x) - 40.0, 0.0)
	return BAY_Z + BAY_CURVE * out * out - z

## The land round Kirkhaven at a point beyond HarbourMap's own ground: low cliffs at the
## shore, moor rising behind to hills.
static func harbour_land(x: float, z: float) -> float:
	var q := _inland(x, z)
	var n := _n()
	var roll := n.get_noise_2d(x, z)
	var rough := n.get_noise_2d(x * 4.0 + 50.0, z * 4.0)
	var h := -4.0 + smoothstep(-3.0, 5.0, q + rough * 4.0) * 9.5
	var back := clampf(q, 0.0, 240.0)
	h += back * 0.17 * (0.75 + 0.7 * roll) + smoothstep(4.0, 40.0, q) * (rough * 3.0 + absf(roll) * 9.0)
	return h

# The ground past the town's own mesh: three sides of it, fanned out from its edge to
# the hills. The first ring is the town mesh's own edge, point for point.
static func harbour(parent: Node3D) -> void:
	var root := Node3D.new()
	root.name = "Backdrop"
	parent.add_child(root)
	var r := HarbourMap.GRID
	var step := Terrain.GRID_STEP
	var edge := PackedVector2Array()
	var nz := int(roundf(r.size.y / step))
	var nx := int(roundf(r.size.x / step))
	for j in range(nz, 0, -1):
		edge.append(Vector2(r.position.x, r.position.y + float(j) * step))
	for i in nx:
		edge.append(Vector2(r.position.x + float(i) * step, r.position.y))
	for j in nz + 1:
		edge.append(Vector2(r.end.x, r.position.y + float(j) * step))
	var centre := Vector2(1.0, 4.0)
	var height := func(b: Vector2, p: Vector2, d: float) -> float:
		var k := smoothstep(0.0, 24.0, d)
		return lerpf(HarbourMap.height_at(b.x, b.y), harbour_land(p.x, p.y), k)
	_fan(root, "NearLand", edge, centre, NEAR_RINGS, 1, height, 0.0)
	_fan(root, "FarLand", edge, centre, FAR_RINGS, FAR_EVERY, height, -0.25)
	# Islands out on the horizon, the way the boats go.
	_isle(root, Vector3(64.0, Terrain.SEA_LEVEL, 176.0), Vector3(54.0, 10.5, 24.0), 5)
	_isle(root, Vector3(99.0, Terrain.SEA_LEVEL, 186.0), Vector3(13.0, 7.0, 9.0), 9)
	_isle(root, Vector3(-78.0, Terrain.SEA_LEVEL, 150.0), Vector3(26.0, 5.0, 13.0), 12)

# Rings of ground fanned out from `edge` away from `centre`; `height` gives a point's
# height from its edge point, itself and how far out it is. Every `every`-th edge point
# is used. Painted and textured as the terrain is.
static func _fan(root: Node3D, title: String, edge: PackedVector2Array, centre: Vector2, rings: Array, every: int, height: Callable, drop: float) -> void:
	var cols := PackedInt32Array()
	var k := 0
	while k < edge.size():
		cols.append(k)
		k += every
	if cols[cols.size() - 1] != edge.size() - 1:
		cols.append(edge.size() - 1)
	var nc := cols.size()
	var nr := rings.size()
	var pos := PackedVector3Array()
	pos.resize(nc * nr)
	for c in nc:
		var b := edge[cols[c]]
		var dir := (b - centre).normalized()
		for ri in nr:
			var d := float(rings[ri])
			var p := b + dir * d
			pos[c * nr + ri] = Vector3(p.x, float(height.call(b, p, d)) + (drop if d > 0.0 else 0.0), p.y)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	for c in nc:
		for ri in nr:
			var p := pos[c * nr + ri]
			var nrm: Vector3
			if float(rings[ri]) <= 0.0:
				nrm = Terrain.normal_at(p.x, p.z)
			else:
				var a := pos[maxi(c - 1, 0) * nr + ri]
				var b2 := pos[mini(c + 1, nc - 1) * nr + ri]
				var lo := pos[c * nr + maxi(ri - 1, 0)]
				var hi := pos[c * nr + mini(ri + 1, nr - 1)]
				nrm = (b2 - a).cross(hi - lo).normalized()
				if nrm.y < 0.0:
					nrm = -nrm
			var steep := 1.0 - absf(nrm.y)
			verts.append(p)
			normals.append(nrm)
			colors.append(Terrain.color_at(p.x, p.z, p.y, steep))
			var l := Terrain.layers_at(p.x, p.z, p.y, steep)
			uv.append(Vector2(l.x, l.y))
			uv2.append(Vector2(l.z, l.w))
	var idx := PackedInt32Array()
	for c in nc - 1:
		for ri in nr - 1:
			var a := c * nr + ri
			var b := (c + 1) * nr + ri
			var tri := [a, b, b + 1, a, b + 1, a + 1]
			# Wound to face up, whichever way the edge runs.
			if (verts[b] - verts[a]).cross(verts[a + 1] - verts[a]).y > 0.0:
				tri = [a, b + 1, b, a, a + 1, b + 1]
			idx.append_array(PackedInt32Array(tri))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.name = title
	mi.mesh = mesh
	mi.material_override = Look.terrain_mat()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)

# ---- far rock and far land, as dark shapes ----

static var _far_mat: StandardMaterial3D

static func _far() -> StandardMaterial3D:
	if _far_mat == null:
		_far_mat = Look.vertex_mat(0.95)
		_far_mat.metallic_specular = 0.1
	return _far_mat

# An island: cliffs with the swell white at their feet and turf over the top of them,
# `size` across and high, its high end to one side.
static func _isle(root: Node3D, at: Vector3, size: Vector3, seed_value: int) -> void:
	var n := FastNoiseLite.new()
	n.seed = seed_value
	n.frequency = 1.0
	n.fractal_octaves = 3
	var nx := 96
	var nz := 44
	var pts := PackedVector3Array()
	for j in nz + 1:
		for i in nx + 1:
			var u := (float(i) / float(nx) * 2.0 - 1.0) * 1.15
			var v := (float(j) / float(nz) * 2.0 - 1.0) * 1.15
			var r := sqrt(u * u + v * v)
			var way := Vector2(u, v) / maxf(r, 0.001)
			# In and out along the shore: geos and points.
			r *= 1.0 + 0.24 * n.get_noise_2d(way.x * 1.4, way.y * 1.4 + 9.0) + 0.05 * n.get_noise_2d(way.x * 5.0, way.y * 5.0)
			var top := 0.40 + 0.60 * smoothstep(-0.85, 0.25, u) * (1.0 - 0.75 * smoothstep(0.30, 0.95, u))
			top += 0.20 * n.get_noise_2d(u * 1.7, v * 1.7 + 30.0) + 0.05 * n.get_noise_2d(u * 7.0, v * 7.0)
			var cliff := 1.0 - smoothstep(0.66, 0.90, r + 0.10 * n.get_noise_2d(u * 4.0 + 50.0, v * 4.0))
			# Skirts of broken rock under them.
			var foot := 0.10 * (1.0 - smoothstep(0.86, 1.0, r)) * (0.6 + n.get_noise_2d(u * 9.0, v * 9.0 + 70.0))
			pts.append(Vector3(u * size.x * 0.5, size.y * (maxf(0.0, top) * cliff + foot) - 0.9 * smoothstep(0.92, 1.06, r), v * size.z * 0.5))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in nz + 1:
		for i in nx + 1:
			var k := j * (nx + 1) + i
			var p := pts[k]
			var ex := pts[k + (1 if i < nx else 0)] - pts[k - (1 if i > 0 else 0)]
			var ez := pts[k + (nx + 1 if j < nz else 0)] - pts[k - (nx + 1 if j > 0 else 0)]
			var normal := ez.cross(ex).normalized()
			var lumps := n.get_noise_2d(p.x * 0.45, p.z * 0.45 + p.y * 0.5)
			var rock := Terrain.WHIN_DARK.lerp(Terrain.ROCK_DARK, 0.5 + 0.9 * lumps).lightened(0.05 + 0.10 * maxf(0.0, normal.x))
			# Where the birds sit it's white.
			rock = rock.lerp(Color(0.80, 0.80, 0.76), 0.55 * smoothstep(0.18, 0.5, n.get_noise_2d(p.x * 0.8, p.z * 0.8 - 40.0)) * smoothstep(0.3, 0.6, p.y / size.y))
			var turf := Terrain.GRASS_A.lerp(Terrain.HEATHER, clampf(0.45 + 0.9 * lumps, 0.0, 1.0))
			var col := rock.lerp(turf, smoothstep(0.62, 0.86, normal.y + 0.10 * lumps) * smoothstep(0.22, 0.40, p.y / size.y))
			# The tide's black, and the white of the swell at the bottom of it.
			col = col.lerp(Color(0.05, 0.05, 0.045), 0.7 * (1.0 - smoothstep(0.5, 1.4, p.y)))
			col = col.lerp(Color(0.86, 0.90, 0.92), 0.75 * (1.0 - smoothstep(0.10, 0.42 + 0.35 * lumps, p.y)))
			col.a = 1.0
			st.set_normal(normal)
			st.set_color(col)
			st.add_vertex(p)
	for j in nz:
		for i in nx:
			var a := j * (nx + 1) + i
			if maxf(maxf(pts[a].y, pts[a + 1].y), maxf(pts[a + nx + 1].y, pts[a + nx + 2].y)) < -0.6:
				continue
			for q: int in [a, a + 1, a + nx + 2, a, a + nx + 2, a + nx + 1]:
				st.add_index(q)
	var mi := MeshInstance3D.new()
	mi.name = "Isle"
	mi.mesh = st.commit()
	mi.material_override = _far()
	mi.position = at
	mi.rotation.y = float(seed_value) * 0.13
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)

## A long line of far land: a ridge `length` long centred on `at`, turned by `yaw`,
## `height` at its highest, falling to the sea at both ends. For the horizon as seen
## from the rock and from the boat.
static func far_coast(parent: Node3D, at: Vector3, yaw: float, length: float, height: float, seed_value: int = 3) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := _n()
	var segs := 56
	var depth := length * 0.12
	var rows := [[-0.5, 0.0], [-0.32, 0.55], [-0.1, 1.0], [0.25, 0.8], [0.5, 0.0]]
	var pts := []
	for i in segs + 1:
		var t := float(i) / float(segs)
		var x := (t - 0.5) * length
		var taper := sin(t * PI)
		var top := height * pow(taper, 0.6) * (0.55 + 0.45 * absf(n.get_noise_2d(x * 0.9 + float(seed_value) * 91.0, 13.0)) * 2.0)
		var line := []
		for row: Array in rows:
			var w := n.get_noise_2d(x * 2.0, float(row[0]) * 400.0 + float(seed_value) * 17.0)
			line.append(Vector3(x, top * float(row[1]) * (1.0 + w * 0.5) - 0.6, float(row[0]) * depth * (0.4 + taper) + w * depth * 0.1))
		pts.append(line)
	for i in segs:
		for j in rows.size() - 1:
			var a: Vector3 = pts[i][j]
			var b: Vector3 = pts[i + 1][j]
			var c: Vector3 = pts[i + 1][j + 1]
			var d: Vector3 = pts[i][j + 1]
			for tri: Array in [[a, c, b], [a, d, c]]:
				var mid: Vector3 = (tri[0] + tri[1] + tri[2]) / 3.0
				var shade := 0.8 + 0.4 * n.get_noise_2d(mid.x * 5.0, mid.z * 5.0 + mid.y * 7.0)
				var col := Terrain.HEATHER.lerp(Terrain.GRASS_A, clampf(mid.y / maxf(height, 0.1), 0.0, 1.0) * 0.6).lerp(Terrain.ROCK_DARK, 0.45) * shade
				col.a = 1.0
				for p: Vector3 in tri:
					st.set_color(col)
					st.add_vertex(p)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "FarCoast"
	mi.mesh = st.commit()
	mi.material_override = _far()
	mi.position = at
	mi.rotation.y = yaw
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi
