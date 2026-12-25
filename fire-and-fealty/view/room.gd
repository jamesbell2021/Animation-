class_name Room
extends RefCounted
## The table the battle is fought on, and the clutter of the people who painted it.

static func build(size: Vector2) -> Node3D:
	var root := Node3D.new()
	var y := -BoardBuilder.BASE
	var k := MeshKit.new()
	var half := size * 0.5 + Vector2(13, 11)
	var mid := Vector3(size.x * 0.5, y, size.y * 0.5)
	var n := 6
	for i in n:
		for j in n:
			var a := mid + Vector3(lerpf(-half.x, half.x, float(i) / n), 0, lerpf(-half.y, half.y, float(j) / n))
			var d := Vector3(half.x * 2 / n, 0, half.y * 2 / n)
			k.sprawl([a, a + Vector3(d.x, 0, 0), a + d, a + Vector3(0, 0, d.z)], Color(1.1, 1.05, 1.0), BoardBuilder.TABLE, 13.0)
	for s: float in [-1.0, 1.0]:
		k.box(mid + Vector3(0, -0.7, s * half.y), Vector3(half.x * 2 + 0.5, 1.5, 0.5), Color(0.9, 0.85, 0.8), BoardBuilder.TABLE, 1.0, Basis.IDENTITY, 0.8, false)
		k.box(mid + Vector3(s * half.x, -0.7, 0), Vector3(0.5, 1.5, half.y * 2 - 0.5), Color(0.9, 0.85, 0.8), BoardBuilder.TABLE, 1.0, Basis.IDENTITY, 0.8, false)

	# Baize dice tray.
	var tray := mid + Vector3(half.x - 6.2, 0, 4.4)
	k.box(tray + Vector3(0, 0.06, 0), Vector3(6, 0.12, 6), Color(1.6, 1.6, 1.6), BoardBuilder.BAIZE, 1.0, Basis.IDENTITY, 0.8, false)
	for s: float in [-1.0, 1.0]:
		k.box(tray + Vector3(s * 3, 0.35, 0), Vector3(0.3, 0.7, 6.3), Color(1.3, 1.1, 0.9), BoardBuilder.TABLE, 1.0, Basis.IDENTITY, 0.8, false)
		k.box(tray + Vector3(0, 0.35, s * 3), Vector3(5.7, 0.7, 0.3), Color(1.3, 1.1, 0.9), BoardBuilder.TABLE, 1.0, Basis.IDENTITY, 0.8, false)
	var m := MeshInstance3D.new()
	m.mesh = k.mesh()
	m.material_override = BoardBuilder.material()
	root.add_child(m)

	# Little tins of enamel, a brush, and dice left where they fell.
	var p := MeshKit.new()
	var tins := [Color(0.75, 0.14, 0.12), Color(0.16, 0.28, 0.66), Color(0.85, 0.7, 0.3), Color(0.3, 0.45, 0.2), Color(0.85, 0.85, 0.82), Color(0.2, 0.18, 0.18)]
	for i in tins.size():
		var t := mid + Vector3(-half.x + 3.4 + (i % 3) * 1.7 + 0.4 * (i / 3), 0, -8.6 + (i / 3) * 1.9)
		p.tube(t, t + Vector3(0, 1.1, 0), 0.68, 0.68, 10, Color(0.85, 0.85, 0.88), Props.PLATE, 0.7, false)
		p.tube(t + Vector3(0, 0.25, 0), t + Vector3(0, 0.85, 0), 0.7, 0.7, 10, tins[i], Props.ENAMEL, 0.8, false)
		p.tube(t + Vector3(0, 1.1, 0), t + Vector3(0, 1.16, 0), 0.72, 0.6, 10, tins[i] if i % 2 else Color(0.85, 0.85, 0.88), Props.PLATE, 0.9)
	var br := mid + Vector3(-half.x + 3.2, 0.12, -4.2)
	var dir := Vector3(1, 0.03, 0.35).normalized()
	p.tube(br, br + dir * 3.6, 0.07, 0.12, 5, Color(0.75, 0.2, 0.15), Props.ENAMEL)
	p.tube(br + dir * 3.6, br + dir * 4.2, 0.13, 0.12, 5, Color(0.85, 0.85, 0.9), Props.PLATE)
	p.tube(br + dir * 4.2, br + dir * 4.9, 0.12, 0.01, 5, Color(0.35, 0.22, 0.14), Props.HAIR)
	var m2 := MeshInstance3D.new()
	m2.mesh = p.mesh()
	m2.material_override = Props.material()
	root.add_child(m2)

	# The rulebook, open at the results tables, on top of the box it all came in.
	var g := MeshKit.new()
	var at := mid + Vector3(-half.x + 7.2, 0, 4.2)
	var lid := Basis(Vector3.UP, -0.12)
	g.box(at + Vector3(0.2, 0.45, 3.6), Vector3(8.4, 0.9, 7.0), Color(0.5, 0.2, 0.16), 3, 1.0, lid, 0.8, false)
	_flat(g, at + Vector3(0.2, 0.91, 3.6), Vector2(8.4, 7.0), lid, 2)
	var turn := Basis(Vector3.UP, 0.2)
	for s: float in [-1.0, 1.0]:
		var c := at + turn * Vector3(s * 2.15, 0, -2.4)
		g.box(c + Vector3(0, 0.09, 0), Vector3(4.3, 0.18, 6.0), Color(0.95, 0.9, 0.78), 3, 1.0, turn, 0.8, false)
		_flat(g, c + Vector3(0, 0.2, 0), Vector2(4.2, 5.8), turn, 0 if s < 0 else 1)
	var m3 := MeshInstance3D.new()
	m3.mesh = g.mesh()
	m3.material_override = Props.material().duplicate()
	MeshKit.dress(m3.material_override, "res://textures/props.png", 2)
	root.add_child(m3)
	_clutter(root, mid, half)
	var den := Den.build(half)
	den.position = mid
	root.add_child(den)
	return root


## What else got put down on the table in 1986.
static func _clutter(root: Node3D, mid: Vector3, half: Vector2) -> void:
	var k := MeshKit.new()
	var white := Color.WHITE
	var lying := func(at: Vector3, size: Vector3, turn: float, cell: int, side: Color) -> void:
		var b := Basis(Vector3.UP, turn)
		k.block(mid + at + Vector3(0, size.y * 0.5, 0), size, side, Den.PLASTIC, b, 0.05, 20.0)
		var c := mid + at + Vector3(0, size.y + 0.02, 0)
		var x := b.x * size.x * 0.49
		var z := b.z * size.z * 0.49
		k.quad(c - x + z, c - x - z, c + x - z, c + x + z, white, cell, white, Den.WHOLE)
	# A mug of tea, long cold, and something stronger.
	var mug := mid + Vector3(half.x - 4.4, 0, -6.4)
	k.column(mug, 4.0, 1.75, 1.8, 20, Color(0.8, 0.3, 0.12), Den.PLASTIC, Color(1.15, 0.45, 0.16), 20.0)
	k.column(mug + Vector3(0, 1.3, 0), 1.1, 1.83, 1.84, 20, Color(1.05, 0.98, 0.85), Den.PLASTIC, Color(1.1, 1.02, 0.9), 20.0)
	k.tube(mug + Vector3(0, 3.3, 0), mug + Vector3(0, 3.35, 0), 1.7, 1.7, 20, Color(0.42, 0.24, 0.12), Den.PLASTIC, 1.0)
	var last := mug + Vector3(1.7, 3.3, 0)
	for i in 8:
		var a := (i + 1) / 8.0 * PI
		var next := mug + Vector3(1.7 + sin(a) * 1.2, 2.05 + cos(a) * 1.25, 0)
		k.tube(last, next, 0.24, 0.24, 8, Color(1.1, 0.42, 0.15), Den.PLASTIC, 0.9, false)
		last = next
	var can := mid + Vector3(half.x - 8.6, 0, -8.6)
	k.column(can + Vector3(0, 0.3, 0), 5.2, 1.6, 1.6, 20, white, Den.COLA, white, 5.2, false, 1.0)
	k.column(can, 0.3, 1.3, 1.6, 20, Color(0.8, 0.8, 0.85), Den.BRUSHED, Color(1.1, 1.1, 1.15), 20.0)
	k.column(can + Vector3(0, 5.5, 0), 0.35, 1.6, 1.3, 20, Color(1.0, 1.0, 1.05), Den.BRUSHED, Color(1.25, 1.25, 1.3), 20.0, true)
	# Crisps, open.
	lying.call(Vector3(half.x - 7.6, 0, -1.6), Vector3(6.0, 0.7, 7.4), -0.5, Den.CRISPS, Color(0.2, 0.55, 0.3))
	for i in 5:
		k.ball(mid + Vector3(half.x - 10.4 - 0.9 * (i % 3), 0.2, -5.6 + i * 0.7), 0.62, Color(1.25, 0.95, 0.4), Den.PLASTIC, Vector3(1.2, 0.25, 0.9), 8, 0.8, 4)
	# A personal stereo, its headphones, and what is going to be on it next.
	var set_down := Vector3(-half.x + 13.6, 0, -half.y + 3.4)
	lying.call(set_down, Vector3(4.4, 1.5, 5.6), 0.35, Den.STEREO, Color(0.2, 0.32, 0.62))
	var ears := mid + set_down + Vector3(8.4, 0.75, -0.2)
	for s: float in [-1.0, 1.0]:
		k.column(ears + Vector3(s * 2.8, -0.65, 1.8), 0.9, 1.35, 1.35, 16, Color(1.1, 0.42, 0.1), Den.PLASTIC, Color(1.3, 0.55, 0.14), 20.0, true)
	last = ears + Vector3(-2.8, 0, 1.8)
	for i in 12:
		var a := (i + 1) / 12.0 * PI
		var next := ears + Vector3(-cos(a) * 2.9, 0, 1.8 - sin(a) * 3.9)
		k.tube(last, next, 0.16, 0.16, 6, Color(1.2, 1.2, 1.25), Den.BRUSHED, 0.9, false)
		last = next
	last = mid + set_down + Vector3(1.6, 0.5, -2.4)
	for i in 10:
		var t := (i + 1) / 10.0
		var next := (mid + set_down + Vector3(1.6, 0.3, -2.4)).lerp(ears + Vector3(-2.8, -0.45, 2.6), t) + Vector3(0, 0, sin(t * TAU) * 1.4)
		next.y = mid.y + 0.12
		k.tube(last, next, 0.1, 0.1, 5, Color(0.14, 0.14, 0.15), Den.PLASTIC, 0.9, false)
		last = next
	lying.call(Vector3(-half.x + 24.4, 0, -half.y + 3.0), Vector3(5.2, 0.6, 3.3), -0.25, Den.CASSETTE, Color(0.16, 0.16, 0.18))
	lying.call(Vector3(-half.x + 27.4, 0, -half.y + 8.4), Vector3(5.2, 0.6, 3.3), 0.5, Den.CASSETTE, Color(0.16, 0.16, 0.18))
	# The magazine with the scenario in it, and the puzzle.
	lying.call(Vector3(half.x - 14.0, 0, half.y - 5.2), Vector3(8.4, 0.25, 9.6), -0.22, Den.MAGAZINE, Color(0.9, 0.88, 0.82))
	var den := Den.new()
	den._k = k
	k.block(mid + Vector3(half.x - 5.2, 1.4, -half.y + 3.6), Vector3(2.8, 2.8, 2.8), Color(0.16, 0.16, 0.16), Den.PLASTIC, Basis(Vector3.UP, 0.5), 0.1, 20.0)
	den._cube(mid + Vector3(half.x - 5.2, 1.4, -half.y + 3.6), 2.8, 0.5)
	var m := MeshInstance3D.new()
	m.mesh = k.mesh()
	# The things in the room's paint, but under the lamp the battle is under.
	m.material_override = Props.material().duplicate()
	MeshKit.dress(m.material_override, Den.SHEET, 6)
	root.add_child(m)


static func _flat(g: MeshKit, c: Vector3, size: Vector2, turn: Basis, cell: int) -> void:
	var x := turn.x * size.x * 0.5
	var z := turn.z * size.y * 0.5
	g.quad(c - x + z, c - x - z, c + x - z, c + x + z, Color.WHITE, cell)
