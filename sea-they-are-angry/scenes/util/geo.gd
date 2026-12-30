class_name Geo
extends RefCounted

static func mat(color: Color, unshaded: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m

## Where a lot of the same thing go, as the row of numbers a MultiMesh keeps them in (its
## buffer): twelve for each.
static func many(places: Array[Transform3D]) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(places.size() * 12)
	var k := 0
	for t in places:
		var b := t.basis
		for row: Array in [[b.x.x, b.y.x, b.z.x, t.origin.x], [b.x.y, b.y.y, b.z.y, t.origin.y], [b.x.z, b.y.z, b.z.z, t.origin.z]]:
			for v: float in row:
				out[k] = v
				k += 1
	return out

## Something to bump into, not see: a box on the props' solid layer (layer 4, which keepers
## collide with), for furniture and the like that is otherwise only drawn.
static func solid(parent: Node, size: Vector3, pos: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Solid"
	body.collision_layer = 4
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	cs.shape = b
	body.add_child(cs)
	body.position = pos
	parent.add_child(body)
	return body

## What only the view from behind a keeper feels, as well as walls and the ground: roofs,
## shop signs, whatever stands out overhead where nobody can walk into it.
const OVERHEAD := 64

static func overhead(parent: Node3D) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Overhead"
	body.collision_layer = OVERHEAD
	body.collision_mask = 0
	parent.add_child(body)
	return body

## Lamp posts and the like: solid to walk into, but one going across behind a keeper doesn't
## bring the view in, which only keeps itself out of it: [foot, radius, top, the body] for
## each. One with a radius is told while it's in somebody's way (its stand_aside).
static var slim := {}

static func thin(body: CollisionObject3D, radius: float = 0.0, top: float = 0.0) -> void:
	var rid := body.get_rid()
	var foot := body.global_position if body.is_inside_tree() else Vector3.ZERO
	slim[rid] = [foot, radius, foot.y + top, body]
	body.tree_exiting.connect(func() -> void: slim.erase(rid), CONNECT_ONE_SHOT)

## A pitched roof's shape: `half` its reach each side of the ridge (which runs along x) and
## out past the gables, from the eaves up to the ridge.
static func roof_shape(parent: CollisionObject3D, half: Vector2, eaves: float, ridge: float, pos: Vector3 = Vector3.ZERO) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var s := ConvexPolygonShape3D.new()
	s.points = PackedVector3Array([
		Vector3(-half.x, eaves, -half.y), Vector3(half.x, eaves, -half.y), Vector3(half.x, eaves, half.y), Vector3(-half.x, eaves, half.y),
		Vector3(-half.x, ridge, 0.0), Vector3(half.x, ridge, 0.0)])
	cs.shape = s
	cs.position = pos
	parent.add_child(cs)
	return cs

static func box(parent: Node, size: Vector3, color: Color, pos: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	mi.mesh = m
	mi.material_override = mat(color)
	mi.position = pos
	parent.add_child(mi)
	return mi

static func cyl(parent: Node, radius: float, height: float, color: Color, pos: Vector3 = Vector3.ZERO, top_radius: float = -1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := CylinderMesh.new()
	m.bottom_radius = radius
	m.top_radius = radius if top_radius < 0.0 else top_radius
	m.height = height
	mi.mesh = m
	mi.material_override = mat(color)
	mi.position = pos
	parent.add_child(mi)
	return mi

static func sphere(parent: Node, radius: float, color: Color, pos: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	mi.mesh = m
	mi.material_override = mat(color)
	mi.position = pos
	parent.add_child(mi)
	return mi

static func box_shape(parent: CollisionObject3D, size: Vector3, pos: Vector3 = Vector3.ZERO) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	cs.shape = s
	cs.position = pos
	parent.add_child(cs)
	return cs

static func cyl_shape(parent: CollisionObject3D, radius: float, height: float, pos: Vector3 = Vector3.ZERO) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var s := CylinderShape3D.new()
	s.radius = radius
	s.height = height
	cs.shape = s
	cs.position = pos
	parent.add_child(cs)
	return cs

## A square sheet lying over the ground as the ground lies, for something spilt on it.
## `on` is what it will hang from (its place and turn, in the world), `height` gives the
## ground's height at (x, z).
static func skin(on: Transform3D, size: float, height: Callable, middle: Vector3 = Vector3.ZERO, cuts: int = 14, above: float = 0.03) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var back := on.affine_inverse()
	for j in cuts + 1:
		for i in cuts + 1:
			var uv := Vector2(float(i), float(j)) / float(cuts)
			var p := on * (middle + Vector3((uv.x - 0.5) * size, 0.0, (uv.y - 0.5) * size))
			st.set_uv(uv)
			st.set_color(Color.WHITE)
			st.add_vertex(back * Vector3(p.x, float(height.call(p.x, p.z)) + above, p.z))
	for j in cuts:
		for i in cuts:
			var a := j * (cuts + 1) + i
			for k: int in [a, a + 1, a + cuts + 1, a + 1, a + cuts + 2, a + cuts + 1]:
				st.add_index(k)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()

static func flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
