class_name Geo
extends RefCounted

static func mat(color: Color, unshaded: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m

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
