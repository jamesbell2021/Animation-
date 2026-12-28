extends "res://tools/trailer/play_director.gd"
## For the cover: one keeper out of the fast game, in the skipper's oilskins, at the shoulder
## of a shotgun, frozen as he stands and written out as a plain model for Blender.

const TAKE := {"x_keeper": {"scene": "hold", "len": 2.0, "warm": 75, "draw": 2, "wave": 0, "gun": "shotgun"}}
var _mine := {}

func shots() -> Dictionary:
	if _mine.is_empty():
		_mine = super.shots().duplicate()
		_mine.merge(TAKE)
	return _mine

func _setup_x_keeper() -> void:
	indoors()
	post(0, 0.0, 6.2, Vector3(0.0, 0.0, 30.0))
	var f = g.fighters[0]
	f._mercy = 60.0
	var body := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("body="):
			body = a.substr(5)
	if body != "":
		print("body ", body, " ", Outfits._change(f.rig, body))

func _direct_x_keeper(t: float) -> void:
	point_at(0, at_quay(0.0, 30.0, 14.0))
	hands[0]["fire"] = false
	shoot(at_quay(1.6, 2.6, 1.7), at_quay(0.0, 6.2, 1.1), 50.0)
	if t >= 0.6 and at(0.6, t, "out"):
		_write(g.fighters[0])

func _write(f: Node3D) -> void:
	var top := Node3D.new()
	var inv := f.global_transform.affine_inverse()
	for mi: MeshInstance3D in f.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		print("  mesh ", mi.get_path(), " seen ", mi.is_visible_in_tree())
		if not mi.is_visible_in_tree():
			continue
		var one := _frozen(mi, inv)
		if one != null:
			one.name = String(mi.name).validate_node_name()
			top.add_child(one, true)
			one.owner = top
			print("  ", mi.get_path(), " ", mi.mesh.get_surface_count(), " ", one.mesh.get_aabb())
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	print("append ", doc.append_from_scene(top, st), " write ", doc.write_to_filesystem(st, _out.path_join("keeper.glb")))
	top.free()

func _frozen(mi: MeshInstance3D, inv: Transform3D) -> MeshInstance3D:
	var out := ArrayMesh.new()
	var sk: Skeleton3D = mi.get_node_or_null(mi.skeleton) as Skeleton3D if mi.skin != null else null
	var mats := []
	for s in mi.mesh.get_surface_count():
		var arr := mi.mesh.surface_get_arrays(s)
		if arr.is_empty() or arr[Mesh.ARRAY_VERTEX] == null or mi.mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		if sk != null:
			var pose: Array[Transform3D] = []
			for b in mi.skin.get_bind_count():
				var bone := mi.skin.get_bind_bone(b)
				if bone < 0:
					bone = sk.find_bone(mi.skin.get_bind_name(b))
				pose.append(sk.global_transform * sk.get_bone_global_pose(bone) * mi.skin.get_bind_pose(b))
			var bi: PackedInt32Array = arr[Mesh.ARRAY_BONES]
			var w: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
			var per := bi.size() / v.size()
			for i in v.size():
				var p := Vector3.ZERO
				var q := Vector3.ZERO
				for k in per:
					var ww := w[i * per + k]
					if ww > 0.0:
						var x := pose[bi[i * per + k]]
						p += (x * v[i]) * ww
						q += (x.basis * n[i]) * ww
				v[i] = inv * p
				n[i] = (inv.basis * q).normalized()
		else:
			var x := inv * mi.global_transform
			var nb := x.basis.inverse().transposed()
			for i in v.size():
				v[i] = x * v[i]
				n[i] = (nb * n[i]).normalized()
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_TANGENT] = null
		arr[Mesh.ARRAY_BONES] = null
		arr[Mesh.ARRAY_WEIGHTS] = null
		arr[Mesh.ARRAY_TEX_UV2] = null
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var m := mi.get_active_material(s)
		if m is ShaderMaterial:
			# (A gun's own paint is under the game's; the marks and glows round a keeper have none.)
			m = mi.mesh.surface_get_material(s)
			if not m is BaseMaterial3D:
				print("  left out: ", mi.get_path())
				out = null
				break
		if m is BaseMaterial3D:
			m = m.duplicate()
			m.next_pass = null
		mats.append(m)
	if out == null or out.get_surface_count() == 0:
		return null
	for i in mats.size():
		out.surface_set_material(i, mats[i])
	var one := MeshInstance3D.new()
	one.mesh = out
	return one
