class_name Room
extends RefCounted
## The table the battle is fought on, and the clutter of the people who painted it.

static func build(size: Vector2) -> Node3D:
	var root := Node3D.new()
	var y := -BoardBuilder.BASE
	var k := MeshKit.new(4)
	var half := size * 0.5 + Vector2(13, 11)
	var mid := Vector3(size.x * 0.5, y, size.y * 0.5)
	var n := 12
	for i in n:
		for j in n:
			var a := mid + Vector3(lerpf(-half.x, half.x, float(i) / n), 0, lerpf(-half.y, half.y, float(j) / n))
			var d := Vector3(half.x * 2 / n, 0, half.y * 2 / n)
			k.quad(a + Vector3(0, 0, d.z), a, a + Vector3(d.x, 0, 0), a + d, Color(1, 0.96, 0.9), BoardBuilder.TABLE)
	for s: float in [-1.0, 1.0]:
		k.box(mid + Vector3(0, -0.7, s * half.y), Vector3(half.x * 2 + 0.5, 1.5, 0.5), Color(0.9, 0.85, 0.8), BoardBuilder.TABLE, 1.0, Basis.IDENTITY, 0.8, false)
		k.box(mid + Vector3(s * half.x, -0.7, 0), Vector3(0.5, 1.5, half.y * 2 - 0.5), Color(0.9, 0.85, 0.8), BoardBuilder.TABLE, 1.0, Basis.IDENTITY, 0.8, false)

	# Baize dice tray.
	var tray := mid + Vector3(half.x - 6.2, 0, 4.4)
	k.box(tray + Vector3(0, 0.06, 0), Vector3(6, 0.12, 6), Color(1.6, 1.6, 1.6), BoardBuilder.BAIZE, 1.0, Basis.IDENTITY, 0.8, false)
	for s: float in [-1.0, 1.0]:
		k.box(tray + Vector3(s * 3, 0.35, 0), Vector3(0.3, 0.7, 6.3), Color(1.3, 1.1, 0.9), BoardBuilder.TABLE, 1.0, Basis.IDENTITY, 0.8, false)
		k.box(tray + Vector3(0, 0.35, s * 3), Vector3(5.7, 0.7, 0.3), Color(1.3, 1.1, 0.9), BoardBuilder.TABLE, 1.0, Basis.IDENTITY, 0.8, false)
	# A mug of tea, long cold.
	var mug := mid + Vector3(half.x - 4.4, 0, -6.4)
	k.tube(mug, mug + Vector3(0, 2.2, 0), 1.05, 1.1, 10, Color(1.5, 1.45, 1.35), BoardBuilder.STONE, 0.8, false)
	k.tube(mug + Vector3(0, 1.9, 0), mug + Vector3(0, 1.92, 0), 1.0, 1.0, 10, Color(1.1, 0.7, 0.45), BoardBuilder.EARTH, 1.0)
	k.box(mug + Vector3(1.45, 1.1, 0), Vector3(0.7, 0.25, 0.25), Color(1.5, 1.45, 1.35), BoardBuilder.STONE)
	k.box(mug + Vector3(1.45, 1.75, 0), Vector3(0.7, 0.25, 0.25), Color(1.5, 1.45, 1.35), BoardBuilder.STONE)
	k.box(mug + Vector3(1.75, 1.42, 0), Vector3(0.25, 0.85, 0.29), Color(1.5, 1.45, 1.35), BoardBuilder.STONE)
	var m := MeshInstance3D.new()
	m.mesh = k.mesh()
	m.material_override = BoardBuilder.material()
	root.add_child(m)

	# Little tins of enamel, a brush, and dice left where they fell.
	var p := MeshKit.new(8)
	var tins := [Color(0.75, 0.14, 0.12), Color(0.16, 0.28, 0.66), Color(0.85, 0.7, 0.3), Color(0.3, 0.45, 0.2), Color(0.85, 0.85, 0.82), Color(0.2, 0.18, 0.18)]
	for i in tins.size():
		var t := mid + Vector3(-half.x + 3.4 + (i % 3) * 1.7 + 0.4 * (i / 3), 0, -8.6 + (i / 3) * 1.9)
		p.tube(t, t + Vector3(0, 1.1, 0), 0.68, 0.68, 10, Color(0.85, 0.85, 0.88), Sculptor.PLATE, 0.7, false)
		p.tube(t + Vector3(0, 0.25, 0), t + Vector3(0, 0.85, 0), 0.7, 0.7, 10, tins[i], Sculptor.ENAMEL, 0.8, false)
		p.tube(t + Vector3(0, 1.1, 0), t + Vector3(0, 1.16, 0), 0.72, 0.6, 10, tins[i] if i % 2 else Color(0.85, 0.85, 0.88), Sculptor.PLATE, 0.9)
	var br := mid + Vector3(-half.x + 3.2, 0.12, -4.2)
	var dir := Vector3(1, 0.03, 0.35).normalized()
	p.tube(br, br + dir * 3.6, 0.07, 0.12, 5, Color(0.75, 0.2, 0.15), Sculptor.ENAMEL)
	p.tube(br + dir * 3.6, br + dir * 4.2, 0.13, 0.12, 5, Color(0.85, 0.85, 0.9), Sculptor.PLATE)
	p.tube(br + dir * 4.2, br + dir * 4.9, 0.12, 0.01, 5, Color(0.35, 0.22, 0.14), Sculptor.HAIR)
	var m2 := MeshInstance3D.new()
	m2.mesh = p.mesh()
	m2.material_override = Sculptor.material()
	root.add_child(m2)

	# The rulebook, open at the results tables, on top of the box it all came in.
	var g := MeshKit.new(2)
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
	m3.material_override = Sculptor.material().duplicate()
	m3.material_override.set_shader_parameter("tex", MeshKit.atlas("res://textures/props.png"))
	m3.material_override.set_shader_parameter("last_copy", 6.0)
	root.add_child(m3)
	return root


static func _flat(g: MeshKit, c: Vector3, size: Vector2, turn: Basis, cell: int) -> void:
	var x := turn.x * size.x * 0.5
	var z := turn.z * size.y * 0.5
	g.quad(c - x + z, c - x - z, c + x - z, c + x + z, Color.WHITE, cell)
