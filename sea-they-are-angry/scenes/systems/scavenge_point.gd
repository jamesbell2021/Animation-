class_name ScavengePoint
extends Node3D

const COLORS := {
	"driftwood": Color(0.5, 0.38, 0.22),
	"scrap": Color(0.55, 0.35, 0.25),
	"bio": Color(0.3, 0.9, 0.9),
	"seaweed": Color(0.2, 0.5, 0.3),
	"oil": Color(0.45, 0.2, 0.12),
}

var kind := "driftwood"
var amount := 1
var available := true
## Washed up once (an oil drum): gone for good when gathered.
var once := false
## Lamp fuel somebody's put up in jars, not found on the shore.
var bottled := false
var _mesh: Node3D

func _init(p_kind: String = "driftwood", p_amount: int = 1) -> void:
	kind = p_kind
	amount = p_amount

func _ready() -> void:
	add_to_group("interactable")
	_mesh = Node3D.new()
	add_child(_mesh)
	match kind:
		"driftwood":
			_build_driftwood()
		"scrap":
			_build_scrap()
		"bio":
			_build_bio()
		"diesel":
			_build_diesel()
		"notes":
			_build_notes()
		"shells":
			_build_shells()
		"arrows":
			_build_arrows()
		"seaweed":
			_build_seaweed()
		"oil":
			_build_oil()
		"food":
			_build_food()
		"poison":
			_build_poison()
		_:
			Geo.box(_mesh, Vector3(0.9, 0.35, 0.6), COLORS.get(kind, Color.GRAY), Vector3(0.0, 0.175, 0.0))
	Bake.fold(_mesh)
	rotation.y = randf() * TAU
	_settle()
	if kind == "oil":
		_slick()
	Cycle.phase_changed.connect(_on_phase_changed)

# A limb the sea has had for a year: crooked, fluted along its grain, worn smooth and
# silver, its ends broken and its branches snapped off short.
func _log(k: MeshKit, length: float, radius: float, pos: Vector3, yaw: float, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var turn := Basis(Vector3.UP, yaw)
	var tint := Color(0.60, 0.575, 0.53).darkened(0.14 * rng.randf())
	var path := PackedVector3Array()
	for i in 15:
		var t := float(i) / 14.0
		var bend := Vector3(0.0, sin(t * 5.0 + float(seed_value)) * 0.025, sin(t * 3.4 + float(seed_value) * 2.0) * 0.08) * length
		path.append(pos + turn * (Vector3((t - 0.5) * length, 0.0, 0.0) + bend))
	_limb(k, path, radius, radius * 0.5, tint, 13, rng)
	for i: int in [4, 9]:
		var d := (path[i + 1] - path[i - 1]).normalized()
		var side := d.cross(Vector3.UP).normalized()
		var a := rng.randf_range(0.2, 2.6)
		var out := (side * cos(a) + Vector3.UP * sin(a) + d * 0.75).normalized()
		var stub := PackedVector3Array()
		var l := radius * rng.randf_range(1.9, 3.4)
		for j in 5:
			var t := float(j) / 4.0
			stub.append(path[i] + out * (radius * 0.25 + l * t) + d * l * 0.22 * t * t)
		_limb(k, stub, radius * 0.50, radius * 0.22, tint.darkened(0.06), 8, rng)

func _limb(k: MeshKit, path: PackedVector3Array, r0: float, r1: float, tint: Color, segs: int, rng: RandomNumberGenerator) -> void:
	var n := path.size()
	var ph := rng.randf() * TAU
	var across := (path[1] - path[0]).cross(Vector3(0.13, 1.0, 0.07)).normalized()
	var pts: Array[PackedVector3Array] = []
	var tones: Array[PackedFloat32Array] = []
	var gone := PackedFloat32Array([0.0])
	for i in n:
		var d := (path[mini(i + 1, n - 1)] - path[maxi(i - 1, 0)]).normalized()
		across = (across - d * across.dot(d)).normalized()
		var up := across.cross(d)
		var t := float(i) / float(n - 1)
		var r := lerpf(r0, r1, t) * (1.0 + 0.09 * sin(t * 13.0 + ph))
		if i > 0:
			gone.append(gone[i - 1] + path[i].distance_to(path[i - 1]))
		var ring := PackedVector3Array()
		var tone := PackedFloat32Array()
		for j in segs:
			var a := TAU * float(j) / float(segs)
			# The grain winds round it as it grew.
			var w := a + t * 1.5
			var f := 0.55 * sin(w * 3.0 + ph) + 0.45 * sin(w * 5.0 - ph * 2.0 + t * 3.0)
			var jag := 0.0
			if i == 0 or i == n - 1:
				jag = r * rng.randf_range(-0.55, 0.25) * (1.0 if i > 0 else -1.0)
			ring.append(path[i] + (across * cos(a) + up * sin(a)) * r * (1.0 + 0.12 * f) + d * jag)
			tone.append(0.90 + 0.20 * f)
		pts.append(ring)
		tones.append(tone)
	var normals: Array[PackedVector3Array] = []
	for i in n:
		var row := PackedVector3Array()
		for j in segs:
			var u := pts[i][(j + 1) % segs] - pts[i][(j + segs - 1) % segs]
			var v := pts[mini(i + 1, n - 1)][j] - pts[maxi(i - 1, 0)][j]
			var nn := u.cross(v).normalized()
			row.append(nn if nn.dot(pts[i][j] - path[i]) > 0.0 else -nn)
		normals.append(row)
	var st: SurfaceTool = k._tool("beam")
	var girth := (r0 + r1) * 0.5
	for i in n - 1:
		var along := (path[i + 1] - path[i]).normalized()
		for j in segs:
			var at := [[i, j + 1], [i, j], [i + 1, j], [i + 1, j + 1]]
			for c: int in [0, 2, 1, 0, 3, 2]:
				var ri: int = at[c][0]
				var rj: int = at[c][1]
				var nn := normals[ri][rj % segs]
				# Bleached above, dark with the wet beneath.
				k._corner(st, pts[ri][rj % segs], nn, along, Vector2(TAU * float(rj) / float(segs) * girth, gone[ri]), tint * tones[ri][rj % segs] * lerpf(0.66, 1.08, nn.y * 0.5 + 0.5))
	for end: int in [0, n - 1]:
		var inward := (path[1] - path[0]) if end == 0 else (path[n - 2] - path[n - 1])
		var mid := path[end] + inward.normalized() * lerpf(r0, r1, float(end) / float(n - 1)) * 0.22
		for j in segs:
			var p := pts[end][j]
			var q := pts[end][(j + 1) % segs]
			if end == 0:
				k.tri("beam", mid, p, q, tint.darkened(0.2))
			else:
				k.tri("beam", mid, q, p, tint.darkened(0.2))

func _build_driftwood() -> void:
	var k := MeshKit.new()
	_log(k, 1.35, 0.12, Vector3(0.0, 0.1, 0.0), 0.0, 3)
	_log(k, 0.95, 0.085, Vector3(0.1, 0.07, 0.27), 0.5, 8)
	_log(k, 0.75, 0.075, Vector3(-0.15, 0.26, 0.08), -0.35, 5)
	k.finish(_mesh)

# A buckled hatch cover of rusted plate, a length of pipe and a chain washed up with it.
func _build_scrap() -> void:
	var k := MeshKit.new()
	var turn := Basis(Vector3.UP, 0.3) * Basis(Vector3.BACK, 0.14)
	var at := Vector3(-0.1, 0.18, 0.0)
	for f: Array in [[Vector3(0.55, 0.03, 0.45), Vector3(0.0, 0.17, 0.0)], [Vector3(0.55, 0.34, 0.03), Vector3(0.0, 0.0, 0.21)], [Vector3(0.55, 0.34, 0.03), Vector3(0.0, 0.0, -0.21)], [Vector3(0.03, 0.34, 0.45), Vector3(0.26, 0.0, 0.0)], [Vector3(0.03, 0.34, 0.45), Vector3(-0.26, 0.0, 0.0)]]:
		k.bevelled("rust", f[0], at + turn * (f[1] as Vector3), Color(0.8, 0.72, 0.68), turn, 0.01)
	for i in 8:
		k.box("rust", Vector3(0.024, 0.024, 0.024), at + turn * Vector3(-0.23 + 0.066 * float(i), 0.14, 0.23), Color(0.6, 0.5, 0.46), turn)
	k.torus("rust", 0.07, 0.014, at + turn * Vector3(0.05, 0.19, 0.0), Color(0.6, 0.5, 0.46), turn * Basis(Vector3.RIGHT, 0.5), 12, 5)
	var lean := Basis(Vector3.UP, 0.2) * Basis(Vector3.BACK, 0.17)
	k.bevelled("iron", Vector3(0.7, 0.03, 0.5), Vector3(0.28, 0.07, 0.16), Color(0.25, 0.25, 0.26), lean, 0.008)
	for x: float in [-0.25, 0.25]:
		k.bevelled("rust", Vector3(0.05, 0.05, 0.5), Vector3(0.28, 0.1, 0.16) + lean * Vector3(x, 0.0, 0.0), Color(0.62, 0.56, 0.52), lean, 0.008)
	var p0 := Vector3(-0.3, 0.09, -0.12)
	var p1 := Vector3(0.36, 0.09, -0.52)
	k.rod("rust", p0, p1, 0.065, Color(0.62, 0.58, 0.56), 12)
	k.rod("rust", p1, p1.lerp(p0, 0.08), 0.09, Color(0.55, 0.5, 0.48), 12)
	k.rod("paint", p1 + (p1 - p0) * 0.001, p1 + (p1 - p0) * 0.006, 0.05, Color(0.02, 0.02, 0.02), 10)
	for i in 9:
		var q := Vector3(0.45 - 0.05 * float(i), 0.04, 0.3 + 0.12 * sin(float(i) * 0.7))
		k.torus("rust", 0.032, 0.011, q, Color(0.5, 0.42, 0.38), Basis(Vector3.UP, float(i) * 0.7) * Basis(Vector3.RIGHT, 0.2 if i % 2 == 0 else 1.3), 8, 4)
	k.finish(_mesh)

# A heap of wet kelp: straps of weed, frilled at their edges, and their stalks slumped
# over a rock.
func _build_seaweed() -> void:
	Look.rock(_mesh, 61, Vector3(0.6, 0.3, 0.5), Vector3(0.0, 0.05, 0.0), Look.STONE, 0.2)
	var k := MeshKit.new()
	for i in 30:
		var a := float(i) * 2.4
		var h := fposmod(sin(float(i) * 12.99) * 43758.5, 1.0)
		var dir := Vector3(cos(a), 0.0, sin(a))
		_strap(k, dir, 0.36 + 0.36 * h, 0.030 + 0.030 * h, a, 0.21 + 0.05 * h, Color(0.13, 0.13, 0.045).lerp(Color(0.33, 0.24, 0.07), h * 0.8))
	for i in 7:
		var a := float(i) * 0.93 + 0.5
		k.hang("wet", Vector3(cos(a) * 0.05, 0.235, sin(a) * 0.05), Vector3(cos(a) * 0.44, 0.025, sin(a) * 0.44), -0.05, 0.011, Color(0.28, 0.20, 0.07), 7, 6)
	k.finish(_mesh, {"wet": Look.vertex_mat(0.22)})

func _strap(k: MeshKit, dir: Vector3, l: float, w: float, phase: float, top: float, col: Color) -> void:
	var side := Vector3(-dir.z, 0.0, dir.x)
	var parts := 10
	var rows: Array[PackedVector3Array] = []
	for j in parts + 1:
		var t := float(j) / float(parts)
		var mid := dir * (0.02 + l * t) + side * 0.075 * sin(t * 4.6 + phase) + Vector3(0.0, maxf(0.016, top - 0.30 * t * t + 0.015 * sin(t * 11.0 + phase)), 0.0)
		var half := w * smoothstep(-0.1, 0.25, t) * (1.0 - 0.9 * smoothstep(0.72, 1.0, t))
		var row := PackedVector3Array()
		for e: float in [-1.0, -0.45, 0.45, 1.0]:
			var frill := 0.011 * sin(t * 34.0 + phase * 3.0 + e * 1.7) * (1.0 if absf(e) > 0.9 else -0.15)
			row.append(mid + side * half * e * (1.0 + 0.10 * sin(t * 27.0 + phase + e)) + Vector3(0.0, maxf(0.004 - mid.y, frill - 0.006 * absf(e)), 0.0))
		rows.append(row)
	var st: SurfaceTool = k._tool("wet")
	for face: float in [1.0, -1.0]:
		for j in parts:
			for e in 3:
				var at := [[j, e], [j + 1, e], [j + 1, e + 1], [j, e + 1]]
				var order := [0, 1, 2, 0, 2, 3] if face > 0.0 else [0, 2, 1, 0, 3, 2]
				for c: int in order:
					var r: int = at[c][0]
					var q: int = at[c][1]
					var u := rows[mini(r + 1, parts)][q] - rows[maxi(r - 1, 0)][q]
					var v := rows[r][mini(q + 1, 3)] - rows[r][maxi(q - 1, 0)]
					var n := u.cross(v).normalized()
					n = (n if n.y > 0.0 else -n) * face
					# Its edges are thin, and the light comes through them.
					k._corner(st, rows[r][q], n, dir, Vector2.ZERO, col.lightened(0.16) if q == 0 or q == 3 else col.darkened(0.12))

# An oil drum the sea has had for a winter, on its side in the shingle.
func _build_oil() -> void:
	_mesh.add_child(LootLook.piece("res://art/props/defences/drum_wreck.glb", 0.92))

# What has leaked out of it: a black pool, laid over the stones as they lie.
func _slick() -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = Geo.skin(_mesh.global_transform, 2.5, Terrain.height_at, Vector3(0.2, 0.0, 0.35))
	mi.material_override = Look.spill(Color(0.055, 0.052, 0.060, 0.97))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh.add_child(mi)

# What lies on a beach lies the way the beach does (not indoors, or on a jetty).
func _settle() -> void:
	var p := global_position
	if absf(p.y - Terrain.height_at(p.x, p.z)) > 0.15:
		return
	const R := 0.45
	var up := Vector3(Terrain.height_at(p.x - R, p.z) - Terrain.height_at(p.x + R, p.z), R * 2.0, Terrain.height_at(p.x, p.z - R) - Terrain.height_at(p.x, p.z + R)).normalized()
	var lean := minf(Vector3.UP.angle_to(up), 0.5)
	if lean > 0.02:
		_mesh.global_basis = Basis(Vector3.UP.cross(up).normalized(), lean) * _mesh.global_basis

# A dented tin of twelve-bore cartridges, a few red cases spilled from it.
func _build_shells() -> void:
	var k := MeshKit.new()
	k.bevelled("iron", Vector3(0.26, 0.1, 0.18), Vector3(0.0, 0.05, 0.0), Color(0.3, 0.35, 0.28), Basis.IDENTITY, 0.01)
	k.bevelled("iron", Vector3(0.27, 0.02, 0.19), Vector3(-0.1, 0.1, -0.05), Color(0.34, 0.39, 0.31), Basis(Vector3.BACK, 0.9), 0.006)
	k.box("paint", Vector3(0.14, 0.06, 0.004), Vector3(0.0, 0.05, 0.091), Color(0.78, 0.7, 0.45))
	for i in 5:
		var a := Vector3(0.17 + 0.045 * float(i % 3), 0.028, -0.09 + 0.05 * float(i))
		var d := Vector3(cos(float(i) * 1.3), 0.0, sin(float(i) * 1.3))
		k.rod("paint", a - d * 0.02, a + d * 0.045, 0.02, Color(0.7, 0.13, 0.1), 10)
		k.rod("iron", a - d * 0.034, a - d * 0.018, 0.021, Color(0.72, 0.56, 0.22), 10)
	k.finish(_mesh)
	Look.twinkle(_mesh, Vector3(0.0, 0.16, 0.0), Color(1.0, 0.85, 0.6))

# A creel's worth of fish at the tideline: the basket on its side where the last wave left
# it, and what was in it slid out over the stones.
func _build_food() -> void:
	var k := MeshKit.new()
	# (Its mouth is toward +x, and downhill.)
	var lie := Basis(Vector3.UP, 0.15) * Basis(Vector3.BACK, -1.42)
	var from := Vector3(-0.50, 0.215, 0.0)
	var cane := Color(0.50, 0.37, 0.20)
	k.turned("sack", from, [[0.0, 0.0], [0.17, 0.0], [0.20, 0.06], [0.235, 0.36], [0.222, 0.36], [0.185, 0.07], [0.0, 0.03]], cane, 20, lie)
	for q: Array in [[0.012, 0.175], [0.13, 0.212], [0.245, 0.224], [0.36, 0.232]]:
		k.torus("rope", float(q[1]), 0.013, from + lie * Vector3(0.0, float(q[0]), 0.0), cane.darkened(0.22), lie, 22, 6)
	for i in 14:
		var a := TAU * float(i) / 14.0
		k.rod("rope", from + lie * Vector3(cos(a) * 0.184, 0.01, sin(a) * 0.184), from + lie * Vector3(cos(a) * 0.236, 0.36, sin(a) * 0.236), 0.0065, cane.darkened(0.30), 5)
	k.hang("rope", from + lie * Vector3(0.232, 0.34, 0.0), from + lie * Vector3(-0.232, 0.34, 0.0), 0.30, 0.011, Color(0.62, 0.55, 0.40), 9, 6)
	k.finish(_mesh)
	for q: Array in [["cod", 0.62, Vector3(0.10, 0.075, 0.03), 0.10], ["haddock", 0.46, Vector3(0.16, 0.060, -0.20), 0.65], ["mackerel", 0.36, Vector3(0.28, 0.045, 0.24), -0.55], ["mackerel", 0.34, Vector3(0.44, 0.042, -0.02), 1.35],
			["herring", 0.28, Vector3(0.38, 0.036, -0.36), 0.2], ["mackerel", 0.35, Vector3(-0.22, 0.10, 0.05), 0.15], ["herring", 0.27, Vector3(0.52, 0.034, 0.34), 0.95], ["haddock", 0.42, Vector3(-0.16, 0.13, -0.04), -0.12]]:
		var mi := MeshInstance3D.new()
		mi.mesh = Gull.parts_of(String(q[0]))["fish"]
		var m := Shoal.skin(String(q[0]))
		m.set_shader_parameter("alone", true)
		m.set_shader_parameter("under", 0.0)
		m.set_shader_parameter("lone", Vector4(float(q[1]) * 9.0, 0.0, 0.0, 1.0))
		m.set_shader_parameter("bend", sin(float(q[3]) * 7.0) * 0.14)
		mi.material_override = m
		mi.basis = (Basis(Vector3.UP, PI * 0.5 + float(q[3])) * Basis(Vector3.BACK, PI * 0.5 * (1.0 if float(q[3]) > 0.0 else -1.0))).scaled(Vector3.ONE * float(q[1]))
		mi.position = q[2]
		_mesh.add_child(mi)
	Look.twinkle(_mesh, Vector3(0.1, 0.34, 0.0), Color(1.0, 0.95, 0.85))

# The camp's own rat poison: a box of the yellow tins, one of them out of it.
func _build_poison() -> void:
	var k := MeshKit.new()
	var lie := Basis(Vector3.UP, -0.3)
	Furniture.crate(k, Transform3D(lie, Vector3.ZERO), 0.50, 0.34, 0.17, Color(0.36, 0.38, 0.27))
	var big := Basis.from_scale(Vector3.ONE * 1.55)
	for q: Array in [[Vector3(-0.14, 0.015, -0.06), 0.3], [Vector3(0.05, 0.015, -0.07), -0.4], [Vector3(-0.05, 0.015, 0.08), 2.7]]:
		Furniture.poison(k, Transform3D(lie * Basis(Vector3.UP, float(q[1])) * big, lie * (q[0] as Vector3)))
	Furniture.poison(k, Transform3D(Basis(Vector3.UP, 0.7) * Basis(Vector3.BACK, PI * 0.5) * Basis(Vector3.UP, 1.4) * big, Vector3(0.40, 0.085, 0.16)))
	k.finish(_mesh, {"tinware": Look.vertex_mat(0.4)})
	Look.twinkle(_mesh, Vector3(0.0, 0.30, 0.0), Color(1.0, 0.9, 0.5))

# A rusted tin box, its lid off, a sheaf of damp pages in it.
func _build_notes() -> void:
	var k := MeshKit.new()
	for f: Array in [[Vector3(0.32, 0.02, 0.22), Vector3(0.0, 0.01, 0.0)], [Vector3(0.32, 0.12, 0.012), Vector3(0.0, 0.06, 0.11)], [Vector3(0.32, 0.12, 0.012), Vector3(0.0, 0.06, -0.11)], [Vector3(0.012, 0.12, 0.22), Vector3(0.16, 0.06, 0.0)], [Vector3(0.012, 0.12, 0.22), Vector3(-0.16, 0.06, 0.0)]]:
		k.box("rust", f[0], f[1], Color(0.78, 0.72, 0.68))
	k.bevelled("rust", Vector3(0.34, 0.03, 0.24), Vector3(-0.27, 0.09, 0.02), Color(0.78, 0.72, 0.68), Basis(Vector3.BACK, 1.0), 0.008)
	for i in 5:
		k.box("paint", Vector3(0.19, 0.004, 0.26), Vector3(0.03 * float(i - 1), 0.115 + 0.009 * float(i), 0.0), Color(0.84, 0.79, 0.64).darkened(0.06 * float(i % 2)), Basis(Vector3.UP, 0.22 * float(i - 2)) * Basis(Vector3.BACK, 0.05 * float(i - 2)))
	k.finish(_mesh)
	Look.twinkle(_mesh, Vector3(0.0, 0.2, 0.0), Color(0.95, 0.9, 0.7))

# A jerrycan of diesel washed up from somewhere, half on its side in the shingle.
func _build_diesel() -> void:
	var k := MeshKit.new()
	k.xf = Transform3D(Basis.from_euler(Vector3(0.0, 0.6, 0.35)), Vector3(0.0, 0.2, 0.0))
	var paint := Color(0.3, 0.34, 0.2)
	k.bevelled("iron", Vector3(0.17, 0.42, 0.32), Vector3.ZERO, paint, Basis.IDENTITY, 0.03)
	k.box("iron", Vector3(0.176, 0.4, 0.012), Vector3.ZERO, paint.darkened(0.3))
	for s: float in [-1.0, 1.0]:
		for t: float in [-1.0, 1.0]:
			k.timber("iron", Vector3(s * 0.087, -0.14, t * 0.1), Vector3(s * 0.087, 0.12, -t * 0.1), 0.022, 0.012, paint.lightened(0.08), Vector3(s, 0.0, 0.0), 0.004)
	for z: float in [-0.12, -0.05, 0.02]:
		k.rod("iron", Vector3(-0.045 + (z + 0.05) * 0.6, 0.25, -0.12), Vector3(-0.045 + (z + 0.05) * 0.6, 0.25, 0.03), 0.01, paint.darkened(0.15), 6)
	k.rod("iron", Vector3(0.0, 0.2, 0.1), Vector3(0.0, 0.265, 0.125), 0.035, Color(0.18, 0.18, 0.17), 10)
	k.finish(_mesh)

# What glows in the sea's creatures: a clutch of it stuck to the shingle, or, where somebody
# sells it, four sweetie jars of it in a crate.
func _build_bio() -> void:
	if bottled:
		_mesh.add_child(LootLook.piece("jars", 1.15))
		return
	_mesh.add_child(LootLook.piece("sacs", 1.15))

# Half a dozen arrows, tied.
func _build_arrows() -> void:
	for i in 6:
		var a := Held.tool("arrow")
		var turn := TAU * float(i) / 6.0
		a.position = Vector3(cos(turn) * 0.028, 0.045 + sin(turn) * 0.024, 0.32 + 0.02 * float(i % 3))
		a.rotation = Vector3(0.02 * sin(turn), 0.03 * cos(turn), turn)
		_mesh.add_child(a)
	Geo.cyl(_mesh, 0.048, 0.03, Color(0.2, 0.17, 0.13), Vector3(0.0, 0.045, 0.02)).rotation.x = PI * 0.5
	Look.twinkle(_mesh, Vector3(0.0, 0.16, 0.0), Color(1.0, 0.85, 0.6))

## A LAN client: there to gather or not, as the host has it.
func net_set_available(v: bool) -> void:
	available = v
	_mesh.visible = v

func _on_phase_changed(p: int) -> void:
	if p == Cycle.Phase.DAWN and not once:
		available = true
		_mesh.visible = true

func interact_prompt() -> String:
	if available:
		if kind == "notes":
			return "[E] Pick up the papers (notes for the research desk)"
		if kind == "shells":
			return "[E] Pick up the tin of cartridges (%d)" % amount
		if bottled:
			return "[E] Take the lamp fuel (%d)" % amount
		return "[E] Gather %s" % kind
	return ""

func interact(_player: Node) -> bool:
	if not available:
		return false
	available = false
	_mesh.visible = false
	Stock.add(kind, amount)
	Events.did.emit("gather", _player)
	Audio.sfx("gather", global_position, -2.0, 0.05)
	if kind == "notes":
		# The next page of the internees' diary, read as it's picked up.
		Events.lore.emit(Lore.page(Run.notes_found))
		Run.notes_found += 1
	Events.message.emit("+%d %s" % [amount, kind.replace("_", " ")] + ("  (mix it into dirty fuel at the cottage)" if kind == "oil" else ""))
	if once:
		queue_free()
	return true
