class_name PixelFire
extends RefCounted
## The game's fire (shaders/fire.gdshader): soft, turbulent flames that glow, coloured by
## heat from a yellow-white core to deep red tips, for the flamer's roaring jet and the
## billows it throws off, creatures burning, and the pools of burning bio a petrol bomb
## leaves. It was pixel fire once (hence the name, kept so callers needn't change); the
## `pixels` argument of material() is still taken but no longer does anything.

static var _mats := {}
static var _quad: QuadMesh

static func material(mode: int, pixels: Vector2 = Vector2(14.0, 22.0)) -> ShaderMaterial:
	var key := "%d/%d/%d" % [mode, int(pixels.x), int(pixels.y)]
	if _mats.has(key):
		return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/fire.gdshader")
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("pixels", pixels)
	_mats[key] = m
	return m

static func _quad_mesh() -> QuadMesh:
	if _quad == null:
		_quad = QuadMesh.new()
		_quad.size = Vector2.ONE
	return _quad

static var _faces := {}

## A card a metre across with the fire on it already, for particles.
static func quad(mode: int) -> QuadMesh:
	if not _faces.has(mode):
		var q := QuadMesh.new()
		q.size = Vector2.ONE
		q.material = material(mode)
		_faces[mode] = q
	return _faces[mode]

## A fire standing on its base: `size` wide and tall, its middle at `pos` (local).
static func sprite(parent: Node, pos: Vector3, size: Vector2, seed_value: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _quad_mesh()
	mi.material_override = material(0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	mi.scale = Vector3(size.x, size.y, 1.0)
	parent.add_child(mi)
	mi.set_instance_shader_parameter("seed", seed_value)
	mi.set_meta("wide", size.x)
	mi.set_meta("tall", size.y)
	mi.set_meta("foot", pos.y - FOOT * size.y)
	return mi

## How far below its middle a standing fire's foot is, as a share of its height.
const FOOT := 0.42
## How long after it's lit a fire is still finding its height (s).
const CATCHING := 0.75

## How high a fire stands `age` seconds after it's lit, as a share of its height: up with a
## rush, over the top, and back. (Lit at its full height, it was there between one frame and
## the next.)
static func leap(age: float) -> float:
	return smoothstep(-0.02, 0.15, age) * (1.0 + 0.30 * smoothstep(0.55, 0.12, age))

## Stand one of sprite()'s fires at `share` of its height, its foot where it was. (Barely
## lit it's narrow too: squashed flat, it was a bright line along the ground.)
static func stand(mi: MeshInstance3D, share: float) -> void:
	var tall: float = float(mi.get_meta("tall")) * maxf(share, 0.02)
	mi.scale = Vector3(float(mi.get_meta("wide")) * maxf(smoothstep(0.0, 0.5, share), 0.01), tall, 1.0)
	mi.position.y = float(mi.get_meta("foot")) + FOOT * tall

## A spill catching: `fires` from sprite() and bed(), around the middle of the node they're on.
## It runs out from the middle, leaping up as it goes.
static func catching(fires: Array[MeshInstance3D], age: float) -> void:
	for mi in fires:
		if mi.has_meta("tall"):
			stand(mi, leap(age - 0.05 * Vector2(mi.position.x, mi.position.z).length()))
		else:
			var out := lerpf(0.3, 1.0, smoothstep(0.0, 0.22, age))
			mi.scale = Vector3(out, 1.0, out)

## Fuel burning on the ground, `radius` metres out from `parent`, which stands at `at`:
## laid to the ground (`height` gives it, for an x and a z), and none of it over an edge.
static func bed(parent: Node, at: Vector3, radius: float, seed_value: float, height: Callable) -> MeshInstance3D:
	var cells := clampi(int(radius * 4.0), 6, 14)
	var points := PackedVector3Array()
	var uvs := PackedVector2Array()
	var spans := PackedVector2Array()
	var shown := PackedColorArray()
	var corners := PackedInt32Array()
	for j in cells + 1:
		for i in cells + 1:
			var p := Vector2(float(i), float(j)) / float(cells) * 2.0 - Vector2.ONE
			var y: float = height.call(at.x + p.x * radius, at.z + p.y * radius) - at.y
			var there := absf(y) < 0.35 + 0.8 * p.length() * radius * 0.6
			points.append(Vector3(p.x * radius, (y if there else 0.0) + 0.03, p.y * radius))
			uvs.append(p * 0.5 + Vector2(0.5, 0.5))
			spans.append(Vector2(radius, 0.0))
			shown.append(Color(1.0, 1.0, 1.0, 1.0 if there else 0.0))
			if i < cells and j < cells:
				var k := j * (cells + 1) + i
				corners.append_array([k, k + 1, k + cells + 1, k + 1, k + cells + 2, k + cells + 1])
	var parts := []
	parts.resize(Mesh.ARRAY_MAX)
	parts[Mesh.ARRAY_VERTEX] = points
	parts[Mesh.ARRAY_TEX_UV] = uvs
	parts[Mesh.ARRAY_TEX_UV2] = spans
	parts[Mesh.ARRAY_COLOR] = shown
	parts[Mesh.ARRAY_INDEX] = corners
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parts)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material(3)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# (Drawn before what stands on it.)
	mi.sorting_offset = -0.5 * radius
	parent.add_child(mi)
	mi.set_instance_shader_parameter("seed", seed_value)
	return mi

## The flamer's jet. Point it each frame with aim_jet().
static func jet(parent: Node) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _quad_mesh()
	var m := material(1, Vector2(12.0, 30.0)).duplicate() as ShaderMaterial
	m.set_shader_parameter("speed", 1.0)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true
	mi.visible = false
	parent.add_child(mi)
	return mi

## Lay the jet from `from` along `dir`, `length` long and `width` wide at its end.
static func aim_jet(mi: MeshInstance3D, from: Vector3, dir: Vector3, length: float, width: float) -> void:
	var axis := dir.normalized() * maxf(length, 0.01)
	var side := axis.cross(Vector3.UP)
	if side.length() < 0.01:
		side = Vector3.RIGHT
	side = side.normalized() * width
	var normal := side.cross(axis).normalized()
	mi.global_transform = Transform3D(Basis(side, axis, normal), from + axis * 0.5)

## Billows of fire rolling off the jet, burning down as they go.
static func billows(parent: Node, amount: int = 26) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = 0.55
	p.emitting = false
	p.local_coords = false
	p.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	p.visibility_aabb = AABB(Vector3(-8, -3, -8), Vector3(16, 8, 16))
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.FORWARD
	pm.spread = 10.0
	pm.initial_velocity_min = 7.0
	pm.initial_velocity_max = 10.0
	pm.gravity = Vector3(0.0, 2.5, 0.0)
	pm.damping_min = 6.0
	pm.damping_max = 9.0
	pm.scale_min = 0.5
	pm.scale_max = 0.8
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.5))
	grow.add_point(Vector2(0.6, 1.6))
	grow.add_point(Vector2(1.0, 2.0))
	var ct := CurveTexture.new()
	ct.curve = grow
	pm.scale_curve = ct
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = material(2, Vector2(10.0, 12.0))
	p.draw_pass_1 = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	return p
