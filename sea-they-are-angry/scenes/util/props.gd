class_name Props
extends RefCounted
## Set dressing for the island: jetty and rowboat, lobster pots, crates, barrels,
## a washing line, flowers. The gear is drawn into a MeshKit, so all of it together is one
## mesh for each kind of surface.

const TAR := Color(0.16, 0.13, 0.11)
const TIMBER := Color(0.48, 0.41, 0.32)
const CORD := Color(0.6, 0.52, 0.34)
const IRON := Color(0.2, 0.17, 0.15)

## A short timber jetty running out to sea from a point on the shore: planks on bearers on
## tarred piles, braced across, a rail down one side, the first plank bedded in the shingle.
static func jetty(parent: Node, b: MeshKit, thin: MeshKit, start: Vector3, angle: float) -> void:
	var root := Node3D.new()
	root.name = "Jetty"
	root.position = start + Vector3(0.0, -0.05, 0.0)
	root.rotation.y = angle
	parent.add_child(root)
	b.xf = Transform3D(Basis(Vector3.UP, angle), root.position)
	thin.xf = b.xf
	var deck_y := Terrain.SEA_LEVEL + 0.45 - root.position.y
	# Two planks to each of the walkway's steps, worn, gapped, none quite square.
	for i in 18:
		var z := 0.2 + float(i) * 0.21
		var y := lerpf(0.05, deck_y, minf(1.0, float(i) / 4.0))
		var w := 1.3 + 0.1 * float((i * 7) % 3 - 1)
		var tone := TIMBER.darkened(0.07 * float((i * 5) % 4)).lerp(Color(0.5, 0.5, 0.46), 0.25)
		b.bevelled("beam", Vector3(w, 0.06, 0.185), Vector3(0.02 * float((i * 5) % 3 - 1), y, z), tone, Basis(Vector3.UP, 0.014 * float((i * 5) % 5 - 2)) * Basis(Vector3.BACK, 0.01 * float((i * 3) % 3 - 1)), 0.014)
		for sx: float in [-0.46, 0.46]:
			b.cyl("iron", 0.012, 0.012, 0.01, Vector3(sx, y + 0.033, z), IRON, 5)
	# Bearers under them, and the piles: green at the foot, their heads cut on the slant.
	for sx: float in [-0.48, 0.48]:
		b.timber("beam", Vector3(sx, 0.0, 0.2), Vector3(sx, deck_y - 0.09, 1.05), 0.12, 0.12, TAR.lightened(0.12))
		b.timber("beam", Vector3(sx, deck_y - 0.09, 1.0), Vector3(sx, deck_y - 0.09, 3.95), 0.12, 0.12, TAR.lightened(0.12))
	var sea := Terrain.SEA_LEVEL - root.position.y
	for i in 4:
		var z := 1.1 + float(i) * 0.9
		for side: float in [-0.66, 0.66]:
			var tall := deck_y + (0.34 if side < 0.0 or i == 3 else 0.1)
			var lean := Vector3(-side * 0.05, 0.0, 0.02 * float(i % 3 - 1))
			b.rod("beam", Vector3(side * 1.1, deck_y - 1.9, z), Vector3(side * 1.02, sea + 0.25, z) , 0.092, TAR.lerp(RockKit.WEED_GREEN, 0.5), 8)
			b.rod("beam", Vector3(side * 1.02, sea + 0.25, z), Vector3(side, tall, z) + lean, 0.085, TIMBER.darkened(0.35), 8, 0.075)
			b.cyl("paint", 0.078, 0.02, 0.04, Vector3(side, tall + 0.02, z) + lean, TIMBER.darkened(0.1), 8)
		b.timber("beam", Vector3(-0.72, deck_y - 0.2, z + 0.1), Vector3(0.72, deck_y - 0.2, z + 0.1), 0.14, 0.07, TAR.lightened(0.08), Vector3.BACK)
		if i % 2 == 0:
			b.timber("beam", Vector3(-0.66, deck_y - 0.3, z - 0.09), Vector3(0.66, deck_y - 1.0, z - 0.09), 0.1, 0.05, TAR.lightened(0.05), Vector3.BACK)
	# A hand line down the north side, a turn of rope on the end pile, tyres to lie against.
	for i in 3:
		var z := 1.1 + float(i) * 0.9
		thin.hang("rope", Vector3(-0.66, deck_y + 0.27, z), Vector3(-0.66, deck_y + 0.27, z + 0.9), 0.07, 0.013, CORD, 6, 5)
	for k in 3:
		b.torus("rope", 0.1, 0.017, Vector3(0.66, deck_y + 0.12 + 0.032 * float(k), 3.8), CORD.darkened(0.06 * float(k)), Basis(Vector3.RIGHT, 0.05), 10, 5)
	for z: float in [1.7, 3.1]:
		b.torus("rope", 0.19, 0.07, Vector3(0.78, sea + 0.32, z), Color(0.05, 0.05, 0.05), Basis(Vector3.BACK, PI * 0.5), 12, 6)
		thin.rod("rope", Vector3(0.74, sea + 0.5, z), Vector3(0.62, deck_y, z), 0.011, CORD, 4)
	b.xf = Transform3D.IDENTITY
	thin.xf = Transform3D.IDENTITY

## A lobster creel: a slatted base, three hazel bows, netting laced over them, its rope
## and its cork float beside it.
static func lobster_pot(b: MeshKit, pos: Vector3, yaw: float) -> void:
	b.xf = Transform3D(Basis(Vector3.UP, yaw), pos)
	var wood := Color(0.42, 0.33, 0.23)
	for k in 4:
		b.bevelled("beam", Vector3(0.62, 0.025, 0.07), Vector3(0.0, 0.05, -0.165 + 0.11 * float(k)), wood.darkened(0.06 * float(k % 2)))
	for sx: float in [-0.27, 0.0, 0.27]:
		b.bevelled("beam", Vector3(0.05, 0.04, 0.44), Vector3(sx, 0.02, 0.0), wood.darkened(0.2))
		var prev := Vector3(sx, 0.05, -0.2)
		for i in range(1, 9):
			var a := PI * float(i) / 8.0
			var p := Vector3(sx, 0.05 + sin(a) * 0.3, -cos(a) * 0.2)
			b.rod("beam", prev, p, 0.013, wood.lightened(0.08), 5)
			prev = p
	# The net: cords both ways over the bows.
	var net := Color(0.16, 0.25, 0.27)
	for i in 9:
		var a := PI * (0.06 + 0.88 * float(i) / 8.0)
		var y := 0.05 + sin(a) * 0.295
		b.rod("rope", Vector3(-0.27, y, -cos(a) * 0.197), Vector3(0.27, y - 0.008, -cos(a) * 0.197), 0.005, net, 3)
	for k in 9:
		var x := -0.24 + 0.06 * float(k)
		var prev := Vector3(x, 0.05, -0.197)
		for i in range(1, 7):
			var a := PI * float(i) / 6.0
			var p := Vector3(x + (0.03 if i % 2 == 1 else 0.0), 0.05 + sin(a) * 0.29, -cos(a) * 0.197)
			b.rod("rope", prev, p, 0.0045, net, 3)
			prev = p
	b.rod("beam", Vector3(-0.27, 0.35, 0.0), Vector3(0.27, 0.35, 0.0), 0.012, wood, 5)
	for k in 3:
		b.torus("rope", 0.14 - 0.02 * float(k), 0.013, Vector3(0.52, 0.02 + 0.022 * float(k), 0.12), CORD, Basis(Vector3.UP, float(k)), 12, 5)
	b.ball("paint", Vector3(0.085, 0.07, 0.085), Vector3(0.5, 0.11, 0.1), Color(0.8, 0.33, 0.14), 10, 6)
	b.torus("paint", 0.08, 0.012, Vector3(0.5, 0.11, 0.1), Color(0.86, 0.83, 0.74), Basis.IDENTITY, 10, 4)
	b.xf = Transform3D.IDENTITY

## A slatted crate, nailed at the corners, its lid a board short.
static func crate(b: MeshKit, pos: Vector3, yaw: float, s: float = 0.55) -> void:
	b.xf = Transform3D(Basis(Vector3.UP, yaw), pos)
	var wood := Color(0.52, 0.42, 0.29)
	b.box("paint", Vector3(s * 0.88, s * 0.86, s * 0.88), Vector3(0.0, s * 0.46, 0.0), Color(0.07, 0.055, 0.04))
	var bw := s / 4.0
	for face in 4:
		var turn := Basis(Vector3.UP, PI * 0.5 * float(face))
		for k in 4:
			var y := bw * (float(k) + 0.5)
			b.bevelled("beam", Vector3(s * 0.96, bw * 0.88, 0.022), turn * Vector3(0.0, y, s * 0.47), wood.darkened(0.06 * float((k + face) % 3)), turn, 0.005)
		b.bevelled("beam", Vector3(0.06, s, 0.05), turn * Vector3(s * 0.47, s * 0.5, s * 0.47), wood.darkened(0.22), turn, 0.008)
	for k in 4:
		if k == 2 and s < 0.5:
			continue
		b.bevelled("beam", Vector3(s, 0.022, bw * 0.86), Vector3(0.0, s + 0.005, -s * 0.5 + bw * (float(k) + 0.5)), wood.lightened(0.05 * float(k % 2)), Basis(Vector3.UP, 0.02 * float(k - 1)), 0.005)
	b.xf = Transform3D.IDENTITY

## A coopered barrel: bellied staves, four hoops, its head set down inside the chime.
static func barrel(b: MeshKit, pos: Vector3, color: Color = Color(0.40, 0.29, 0.18)) -> void:
	var staves := 14
	var rows := [[0.0, 0.235], [0.16, 0.275], [0.4, 0.3], [0.64, 0.275], [0.8, 0.235]]
	for i in staves:
		var a0 := TAU * float(i) / float(staves)
		var a1 := TAU * float(i + 1) / float(staves)
		var c := color.darkened(0.1 * float((i * 5) % 3)).lightened(0.04 * float(i % 2))
		for k in rows.size() - 1:
			var y0: float = rows[k][0]
			var y1: float = rows[k + 1][0]
			var r0: float = rows[k][1]
			var r1: float = rows[k + 1][1]
			var q := func(a: float, r: float, y: float) -> Vector3: return pos + Vector3(cos(a) * r, y, sin(a) * r)
			var u := float(i) * 0.13
			b.quad("beam", q.call(a1, r0, y0), q.call(a0, r0, y0), q.call(a0, r1, y1), q.call(a1, r1, y1), c,
				PackedVector2Array([Vector2(u + 0.12, y1 - y0 - y0), Vector2(u, y1 - y0 - y0), Vector2(u, -y0), Vector2(u + 0.12, -y0)]))
	b.cyl("beam", 0.22, 0.22, 0.02, pos + Vector3(0.0, 0.75, 0.0), color.lightened(0.05), staves)
	b.torus("beam", 0.23, 0.018, pos + Vector3(0.0, 0.795, 0.0), color.darkened(0.15), Basis.IDENTITY, staves, 4)
	for h: Array in [[0.07, 0.258], [0.22, 0.29], [0.58, 0.29], [0.73, 0.258]]:
		b.cyl("iron", float(h[1]) + 0.004, float(h[1]) + 0.004, 0.045, pos + Vector3(0.0, h[0], 0.0), Color(0.17, 0.13, 0.11), staves, Basis.IDENTITY, 0.0, TAU, false)

## Two poles and a sagging line with washing pegged on it, each piece hanging in its folds.
static func washing_line(b: MeshKit, a: Vector3, c: Vector3) -> void:
	var wood := Color(0.42, 0.33, 0.23)
	for p: Vector3 in [a, c]:
		b.rod("beam", p - Vector3(0.0, 0.2, 0.0), p + Vector3(0.0, 1.9, 0.0), 0.055, wood, 8, 0.042)
		b.bevelled("beam", Vector3(0.05, 0.05, 0.4), p + Vector3(0.0, 1.82, 0.0), wood.darkened(0.15), Basis.looking_at((c - a).cross(Vector3.UP), Vector3.UP), 0.008)
	b.hang("rope", a + Vector3(0.0, 1.8, 0.0), c + Vector3(0.0, 1.8, 0.0), 0.12, 0.009, Color(0.8, 0.78, 0.7), 10, 4)
	var colors := [Color(0.80, 0.77, 0.69), Color(0.24, 0.29, 0.40), Color(0.50, 0.22, 0.19), Color(0.33, 0.40, 0.28)]
	var along := (c - a).normalized()
	var face := along.cross(Vector3.UP).normalized()
	for i in 4:
		var t := (float(i) + 0.5) / 4.0
		var top := a.lerp(c, t) + Vector3(0.0, 1.8 - 0.12 * 4.0 * t * (1.0 - t), 0.0)
		hung(b, top, along, face, 0.44 + 0.05 * float(i % 2), 0.5 + 0.14 * float((i * 3) % 4) / 3.0, colors[i], i, i % 2 == 1)

## A cloth pegged by its top edge at `top`, `w` along the line and `h` down: it hangs in
## folds, deeper at the foot. `shirt`: with sleeves.
static func hung(b: MeshKit, top: Vector3, along: Vector3, face: Vector3, w: float, h: float, col: Color, salt: int, shirt: bool = false) -> void:
	b.give = func(p: Vector3) -> float: return top.y - p.y
	var nx := 8
	var ny := 4
	var at := func(i: int, j: int) -> Vector3:
		var u := float(i) / float(nx) - 0.5
		var v := float(j) / float(ny)
		var fold := sin(u * 15.0 + float(salt) * 1.9) * 0.035 * v + sin(u * 6.0 + float(salt)) * 0.05 * v * v + 0.07 * v * v
		return top + along * u * w * (1.0 - 0.08 * v) + face * fold - Vector3(0.0, h * v + 0.025 * sin((u + 0.5) * PI * 2.0) * (1.0 - v), 0.0)
	for j in ny:
		for i in nx:
			var p: Array = [at.call(i, j + 1), at.call(i + 1, j + 1), at.call(i + 1, j), at.call(i, j)]
			var n: Vector3 = ((p[1] as Vector3) - p[0]).cross((p[3] as Vector3) - p[0]).normalized()
			var cc := col.darkened(0.16) if (i + salt) % 3 == 0 else col
			b.quad("pegged", p[0], p[1], p[2], p[3], cc)
			b.quad("pegged", p[1], p[0], p[3], p[2], cc.darkened(0.12))
	if shirt:
		for s: float in [-1.0, 1.0]:
			var sh := top + along * s * w * 0.44 - Vector3(0.0, 0.05, 0.0)
			var cuff := sh + along * s * 0.1 - Vector3(0.0, h * 0.62, 0.0) + face * 0.08
			b.rod("pegged", sh, cuff, 0.06, col.darkened(0.08), 6, 0.042)
	for s: float in [-0.4, 0.0, 0.4]:
		b.box("beam", Vector3(0.016, 0.07, 0.016), top + along * s * w + Vector3(0.0, 0.0, 0.0), Color(0.62, 0.52, 0.38))
	b.give = Callable()

const FLOWERS := [Color(0.55, 0.32, 0.62), Color(0.88, 0.50, 0.66), Color(0.95, 0.80, 0.16), Color(0.92, 0.92, 0.88)]
const STEM := Color(0.16, 0.26, 0.08)

static func _leaf(st: SurfaceTool, at: Array, col: Array) -> void:
	for j in 3:
		st.set_color(col[j])
		st.add_vertex(at[j])

# A petal from `at`, `out` long and `wide` across, round at the end: darker down in the heart
# of the flower than at its lip.
static func _petal(st: SurfaceTool, at: Vector3, out: Vector3, across: Vector3, wide: float, col: Color, heart: Color) -> void:
	var l := at + out * 0.62 - across * wide
	var r := at + out * 0.62 + across * wide
	var tip := at + out
	_leaf(st, [at, r, l], [heart, col, col])
	_leaf(st, [l, r, tip], [col, col, col.lightened(0.18)])

# What's at the top of the stem: heather's bells up a spike, the sea pink's round head, a
# buttercup's cup, a campion's white star. (They were three flat triangles, the lot of them:
# all right from up a tower, and not from a keeper's own height.)
static func _flower_head(st: SurfaceTool, kind: int, top: Vector3, half_way: Vector3, turn: float) -> void:
	var col: Color = FLOWERS[kind]
	match kind:
		0:
			for j in 8:
				var a := turn + 2.4 * float(j)
				var from := half_way.lerp(top, float(j) / 7.0)
				var out := Vector3(cos(a), -0.35, sin(a))
				_petal(st, from, out * (0.026 - 0.0016 * float(j)), Vector3(-sin(a), 0.0, cos(a)), 0.009, col.lightened(0.03 * float(j)), col.darkened(0.35))
		1:
			for j in 11:
				var up := 0.95 - 1.05 * float(j) / 10.0
				var a := turn + 2.4 * float(j)
				var out := Vector3(cos(a) * sqrt(maxf(1.0 - up * up, 0.0)), up, sin(a) * sqrt(maxf(1.0 - up * up, 0.0)))
				_petal(st, top + out * 0.006, out * 0.034, out.cross(Vector3(0.31, 0.9, 0.31)).normalized(), 0.014, col.lightened(0.12 * maxf(up, 0.0)), col.darkened(0.3))
		2:
			for j in 5:
				var a := turn + TAU * float(j) / 5.0
				_petal(st, top, Vector3(cos(a), 0.75, sin(a)) * 0.034, Vector3(-sin(a), 0.0, cos(a)), 0.018, col, Color(0.72, 0.50, 0.06))
		_:
			for j in 5:
				var a := turn + TAU * float(j) / 5.0
				_petal(st, top, Vector3(cos(a), 0.22, sin(a)) * 0.040, Vector3(-sin(a), 0.0, cos(a)), 0.013, col, Color(0.62, 0.66, 0.40))
			# (The bladder it opens out of.)
			for j in 3:
				var a := turn + TAU * float(j) / 3.0
				_petal(st, top - Vector3(0.0, 0.03, 0.0), Vector3(cos(a) * 0.012, 0.03, sin(a) * 0.012), Vector3(-sin(a), 0.0, cos(a)), 0.009, Color(0.62, 0.55, 0.50), STEM)

## Clumps of heather, sea thrift, buttercups and campion through the grass.
static func flowers(parent: Node, count: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	for k in FLOWERS.size():
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 4:
			var a := TAU * float(i) / 4.0 + 0.4
			var base := Vector3(cos(a), 0.0, sin(a)) * 0.07
			var top := base * 1.6 + Vector3(0.0, 0.2 + 0.05 * float(i % 2), 0.0)
			var side := Vector3(-sin(a), 0.0, cos(a)) * 0.005
			_leaf(st, [base - side, base + side, top], [STEM, STEM, STEM.lightened(0.1)])
			# A leaf or two at the foot of it.
			var low := base.lerp(top, 0.12)
			var tip := low + (Vector3(cos(a + 0.9), 0.55, sin(a + 0.9)) * 0.075)
			_leaf(st, [low - side * 1.6, low + side * 1.6, tip], [STEM.darkened(0.2), STEM.darkened(0.2), STEM.lightened(0.18)])
			_flower_head(st, k, top, base.lerp(top, 0.55), a)
		st.generate_normals()
		var mesh := st.commit()
		var at: PackedFloat32Array = Baked.take("flowers_%d" % k, func() -> PackedFloat32Array:
			var xforms: Array[Transform3D] = []
			for c in count / FLOWERS.size():
				var ca := rng.randf() * TAU
				var cr := rng.randf_range(4.0, 14.2)
				var centre := Vector3(sin(ca) * cr, 0.0, cos(ca) * cr)
				for f in 7:
					var p := centre + Vector3(rng.randf_range(-0.6, 0.6), 0.0, rng.randf_range(-0.6, 0.6))
					if not Terrain.is_grassy(p.x, p.z):
						continue
					p.y = Terrain.height_at_v(p)
					xforms.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.3)), p))
			return Geo.many(xforms))
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = at.size() / 12
		mm.buffer = at
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/grass.gdshader")
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mmi)

## Stakes and a sagging rope along the outer edge of the crag ledge, so the way up reads
## from above. Each stake stands in the ground under it, cut to a point and leaning out a
## little; the rope has a turn round every one.
static func ledge_rope(parent: Node3D, from_s: float, to_s: float, posts: int) -> PostRow:
	var tone := Color(0.40, 0.31, 0.21).lerp(Color(0.47, 0.45, 0.4), 0.3)
	var head := Vector3(0.0, 0.93, 0.08)
	var whole := MeshKit.new()
	whole.rod("beam", Vector3(0.0, -0.35, 0.0), head, 0.075, tone, 7, 0.06)
	whole.cyl("beam", 0.06, 0.012, 0.09, head + Vector3(0.0, 0.045, 0.0), tone.lightened(0.12), 7)
	for k in 2:
		whole.torus("beam", 0.077, 0.015, head * 0.84 + Vector3(0.0, 0.03 * float(k) - 0.015, 0.0), CORD.darkened(0.1), Basis(Vector3.RIGHT, 0.12), 8, 4)
	var stump := MeshKit.new()
	stump.rod("beam", Vector3(0.0, -0.35, 0.0), Vector3(0.0, 0.22, 0.02), 0.075, tone, 7, 0.07)
	for i in 5:
		var a := TAU * float(i) / 5.0
		var r := Vector3(cos(a), 0.0, sin(a)) * 0.045
		stump.rod("beam", Vector3(0.0, 0.2, 0.02) + r, Vector3(0.0, 0.28 + 0.05 * float((i * 3) % 4), 0.02) + r * 1.2, 0.028, tone.lightened(0.2), 4, 0.004)
	var row := PostRow.new(whole, stump, "beam", 0.98, 0.075)
	row.name = "LedgeRope"
	parent.add_child(row)
	var ropes: Array[MeshInstance3D] = []
	var prev := Vector3.INF
	for i in posts:
		var s := lerpf(from_s, to_s, float(i) / float(posts - 1))
		var a := deg_to_rad(Terrain.LEDGE_START + s * Terrain.LEDGE_SWEEP)
		var r := Terrain.ledge_radius(s) + Terrain.LEDGE_HALF - 0.2
		var base := Vector3(sin(a) * r, Terrain.ledge_height(s), cos(a) * r)
		base.y = minf(base.y, Terrain.height_at(base.x, base.z))
		row.add(base, Vector3(sin(a), 0.0, cos(a)), Basis(Vector3.UP, 0.0).rotated(Vector3(cos(a), 0.0, -sin(a)), 0.03 * float(i % 3)))
		var top := row.at[i] * (head * 0.84)
		if prev != Vector3.INF:
			var line := MeshKit.new()
			line.hang("rope", prev, top, 0.12, 0.018, CORD, 7, 5)
			ropes.append(line.finish(row, {}, false)["rope"])
		prev = top
	row.done()
	# A post gone, the rope on both sides of it's down.
	row.snapped.connect(func(i: int) -> void:
		for k: int in [i - 1, i]:
			if k >= 0 and k < ropes.size():
				ropes[k].visible = false)
	return row

# ---- green things ----

# One leaf, seen from both sides: out from `at` along `dir`, up by `rise` at its middle and
# down again by `droop` at its tip, folded a little along its rib.
static func leaf(b: MeshKit, at: Vector3, dir: Vector3, length: float, width: float, rise: float, droop: float, col: Color) -> void:
	var side := Vector3.UP.cross(dir).normalized() * width * 0.5
	var fold := Vector3(0.0, width * 0.16, 0.0)
	var m := at + dir * length * 0.52 + Vector3(0.0, rise, 0.0)
	var t := at + dir * length + Vector3(0.0, rise - droop, 0.0)
	var low := col.darkened(0.3)
	var rib := col.lightened(0.08)
	for s: float in [-1.0, 1.0]:
		var e := m + side * s + fold
		for q: Array in [[at, m, e, low], [m, t, e, col if s > 0.0 else rib]]:
			b.tri("leaf", q[0], q[1], q[2], q[3])
			b.tri("leaf", q[0], q[2], q[1], (q[3] as Color).darkened(0.18))

static func _salt(s: int, k: int) -> float:
	return fposmod(sin(float(s) * 12.9898 + float(k) * 78.233) * 43758.5453, 1.0)

# From here on the mesh gives in the wind by its height over `at` (and by how far a leaf
# reaches out).
static func _rooted(b: MeshKit, at: Vector3) -> void:
	b.give = func(p: Vector3) -> float: return maxf(p.y - at.y, 0.0) + Vector2(p.x - at.x, p.z - at.z).length() * 0.3

## A seedling: two pairs of small leaves.
static func sprout(b: MeshKit, at: Vector3, size: float, col: Color, seed_value: int) -> void:
	_rooted(b, at)
	for k in 4:
		var a := TAU * float(k) / 4.0 + _salt(seed_value, 1) * TAU
		leaf(b, at + Vector3(0.0, 0.03 * float(k / 2), 0.0), Vector3(cos(a), 0.0, sin(a)), size * (0.8 + 0.4 * _salt(seed_value, k)), size * 0.45, size * 0.6, size * 0.25, col)

## A bushy plant: leaves all round a stem, tier over tier.
static func haulm(b: MeshKit, at: Vector3, r: float, h: float, col: Color, seed_value: int, leaves: int = 18, root_y: float = INF) -> void:
	_rooted(b, at if root_y == INF else Vector3(at.x, root_y, at.z))
	for k in leaves:
		var t := float(k) / float(leaves)
		var a := float(k) * 2.4 + _salt(seed_value, 3) * TAU
		var dir := Vector3(cos(a), 0.0, sin(a))
		leaf(b, at + Vector3(0.0, h * t * 0.85, 0.0), dir, r * (1.15 - 0.55 * t) * (0.8 + 0.4 * _salt(seed_value, k)), r * 0.55, h * 0.22, h * 0.16, col.darkened(0.2 * _salt(seed_value, k + 40)))

## A cabbage: broad outer leaves lying open, the inner ones wrapped into a head.
static func cabbage(b: MeshKit, at: Vector3, r: float, col: Color, seed_value: int) -> void:
	_rooted(b, at)
	b.ball("cloth", Vector3(r * 0.55, r * 0.5, r * 0.55), at + Vector3(0.0, r * 0.45, 0.0), col.lightened(0.16), 10, 6)
	for k in 12:
		var a := float(k) * 2.4 + _salt(seed_value, 5) * TAU
		var inner := k >= 7
		leaf(b, at + Vector3(0.0, 0.01 + (0.02 if inner else 0.0), 0.0), Vector3(cos(a), 0.0, sin(a)), r * (0.75 if inner else 1.15), r * 0.85, r * (0.75 if inner else 0.35), r * (-0.15 if inner else 0.2), col.lightened(0.08 if inner else 0.0).darkened(0.12 * _salt(seed_value, k)))
