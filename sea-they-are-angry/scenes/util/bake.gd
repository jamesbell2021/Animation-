class_name Bake
extends RefCounted
## Folds the still parts of something built from many small pieces (Geo.box and the like)
## into one mesh for each kind of surface. What each piece looked like is kept: its colour
## goes to the vertices, and a texture projected from three sides in the piece's own space
## is laid down as texture coordinates, so its grain still runs along it.
##
## Only plain, opaque, unlit pieces are taken. Anything with a script, a name in `keep`,
## a transparent or a glowing material, or that's hidden, stays as it is, and so does
## everything under it: whatever is opened, broken, lit or swung goes on working.

static var _mats := {}

## Fold `root`'s pieces together (its own frame is the new meshes'). Returns how many went.
## `own`: materials the owner goes on changing (a wall that darkens as it's hurt). Pieces in
## one of those become one mesh that still wears that very material.
static func fold(root: Node3D, keep: Array = [], own: Array = []) -> int:
	var pieces: Array = []
	# (Copied: the caller's may be an array of one type, which can't be asked for a name.)
	var left: Array = []
	left.append_array(keep)
	_gather(root, Transform3D.IDENTITY, left, pieces)
	if pieces.size() < 2:
		return 0
	var groups := {}
	for p: Array in pieces:
		var mi: MeshInstance3D = p[0]
		var m := mi.material_override as StandardMaterial3D
		var mine := own.has(m)
		var key := "own%d|%d" % [m.get_instance_id(), mi.cast_shadow] if mine else _key(m, mi.cast_shadow)
		if not groups.has(key):
			groups[key] = [m if mine else _mat_for(key, m), PackedVector3Array(), PackedVector3Array(), PackedFloat32Array(), PackedVector2Array(), PackedColorArray(), mi.cast_shadow]
		_add(groups[key], mi, m, p[1], mine)
	for m: StandardMaterial3D in own:
		m.uv1_triplanar = false
		m.uv1_scale = Vector3.ONE
	for key: String in groups:
		var g: Array = groups[key]
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = g[1]
		arr[Mesh.ARRAY_NORMAL] = g[2]
		arr[Mesh.ARRAY_TANGENT] = g[3]
		arr[Mesh.ARRAY_TEX_UV] = g[4]
		arr[Mesh.ARRAY_COLOR] = g[5]
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var out := MeshInstance3D.new()
		out.name = "Folded"
		out.mesh = mesh
		out.material_override = g[0]
		out.cast_shadow = g[6]
		root.add_child(out)
	for p: Array in pieces:
		var n: Node = p[0]
		if is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()
	return pieces.size()

## Every mesh under `root` in the material `m`: what to leave out of a fold.
static func wearing(root: Node, m: Material) -> Array:
	return root.find_children("*", "MeshInstance3D", true, false).filter(func(n: MeshInstance3D) -> bool: return n.material_override == m)

static func _gather(n: Node, xf: Transform3D, keep: Array, out: Array) -> bool:
	# Children first, so a parent is only freed once nothing kept hangs from it.
	var all := true
	for c in n.get_children():
		var c3 := c as Node3D
		if c3 == null or c.get_script() != null or keep.has(c) or keep.has(String(c.name)) or not c3.visible or c is CollisionObject3D or c is Light3D:
			all = false
			continue
		var cx := xf * c3.transform
		var under := _gather(c, cx, keep, out)
		if c is MeshInstance3D and under and _plain(c):
			out.append([c, cx])
		else:
			all = false
	return all

static func _plain(mi: MeshInstance3D) -> bool:
	var m := mi.material_override as StandardMaterial3D
	if mi.mesh == null or m == null or mi.skin != null or mi.mesh.get_surface_count() != 1:
		return false
	return m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and not m.emission_enabled and m.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED \
		and not m.uv1_world_triplanar and m.billboard_mode == BaseMaterial3D.BILLBOARD_DISABLED and m.cull_mode == BaseMaterial3D.CULL_BACK

static func _key(m: StandardMaterial3D, shadow: int) -> String:
	var tex := m.albedo_texture.get_instance_id() if m.albedo_texture != null else 0
	return "%d|%d|%d|%.1f|%d" % [tex, roundi(m.roughness * 5.0), roundi(m.metallic * 4.0), m.normal_scale if tex != 0 else 0.0, shadow]

# A texture's colour is lifted by the material as far as anything folded into it could
# want (the vertices can only darken).
const LIFT := 3.4

static func _mat_for(key: String, m: StandardMaterial3D) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	# (As the rest of its kind: how rough it is, where it's bare metal, how it takes the wet.)
	var o := Look.another(m) if m.albedo_texture != null else StandardMaterial3D.new()
	o.vertex_color_use_as_albedo = true
	o.vertex_color_is_srgb = true
	if m.albedo_texture != null:
		o.albedo_color = Color(LIFT, LIFT, LIFT)
		o.uv1_triplanar = false
		o.uv1_scale = Vector3.ONE
	else:
		o.roughness = m.roughness
		o.metallic = m.metallic
		o.metallic_specular = m.metallic_specular
	_mats[key] = o
	return o

static func _add(g: Array, mi: MeshInstance3D, m: StandardMaterial3D, xf: Transform3D, mine: bool) -> void:
	var a := (mi.mesh as PrimitiveMesh).get_mesh_arrays() if mi.mesh is PrimitiveMesh else mi.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var cols = a[Mesh.ARRAY_COLOR]
	var uvs = a[Mesh.ARRAY_TEX_UV]
	var idx = a[Mesh.ARRAY_INDEX]
	var count: int = idx.size() if idx != null else v.size()
	var tint := m.albedo_color.srgb_to_linear()
	if m.albedo_texture != null:
		var l := Color(LIFT, LIFT, LIFT).srgb_to_linear()
		tint = Color(tint.r / l.r, tint.g / l.g, tint.b / l.b)
	if mine:
		tint = Color.WHITE
	var flat := _srgb(tint)
	var painted: bool = m.vertex_color_use_as_albedo and cols != null and cols.size() > 0
	var tri: bool = m.uv1_triplanar
	var s := m.uv1_scale
	var nb := xf.basis.inverse().transposed()
	var flip := xf.basis.determinant() < 0.0
	var vs: PackedVector3Array = g[1]
	var ns: PackedVector3Array = g[2]
	var ts: PackedFloat32Array = g[3]
	var us: PackedVector2Array = g[4]
	var cs: PackedColorArray = g[5]
	var k := 0
	while k + 2 < count:
		var i0: int = idx[k] if idx != null else k
		var i1: int = idx[k + 1] if idx != null else k + 1
		var i2: int = idx[k + 2] if idx != null else k + 2
		var fn := n[i0] + n[i1] + n[i2]
		var ax := absf(fn.x)
		var ay := absf(fn.y)
		var az := absf(fn.z)
		var axis := 2
		if ay >= ax and ay >= az:
			axis = 1
		elif ax >= az:
			axis = 0
		var t := Vector3.BACK if axis == 0 else Vector3.RIGHT
		var w := 1.0
		if axis == 0:
			w = -signf(fn.x)
		elif axis == 1:
			w = signf(fn.y)
		else:
			w = signf(fn.z)
		var tw := (xf.basis * t).normalized()
		for i: int in ([i0, i2, i1] if flip else [i0, i1, i2]):
			var p := v[i]
			vs.append(xf * p)
			ns.append((nb * n[i]).normalized())
			ts.append(tw.x)
			ts.append(tw.y)
			ts.append(tw.z)
			ts.append(w)
			if tri:
				if axis == 0:
					us.append(Vector2(p.z * s.z, -p.y * s.y))
				elif axis == 1:
					us.append(Vector2(p.x * s.x, p.z * s.z))
				else:
					us.append(Vector2(p.x * s.x, -p.y * s.y))
			elif uvs != null and uvs.size() > i:
				us.append(uvs[i] * Vector2(s.x, s.y))
			else:
				us.append(Vector2.ZERO)
			if painted:
				var c: Color = cols[i].srgb_to_linear()
				cs.append(_srgb(Color(c.r * tint.r, c.g * tint.g, c.b * tint.b)))
			else:
				cs.append(flat)
		k += 3
	# (Packed arrays are values: hand the grown ones back.)
	g[1] = vs
	g[2] = ns
	g[3] = ts
	g[4] = us
	g[5] = cs

static func _srgb(c: Color) -> Color:
	var o := c.linear_to_srgb()
	return Color(clampf(o.r, 0.0, 1.0), clampf(o.g, 0.0, 1.0), clampf(o.b, 0.0, 1.0), 1.0)
