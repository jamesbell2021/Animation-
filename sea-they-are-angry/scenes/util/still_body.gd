class_name StillBody
extends RefCounted
## A rigged model held in one pose and turned into plain triangles, for drawing a crowd of
## them at once (a MultiMesh can't bend its bodies). The model's own size, facing -Z. The
## sums are done on a worker thread: begin(), look at done() now and then, take() the mesh
## (or finish(), if it's not wanted after all: it can't be let go of half done).

## Where things marked on the model (the .json beside it) are in the pose.
var marks := {}

var _arrays: Array = []
var _bones: Array[Transform3D] = []
var _mat: Material
var _task := -1

static func path(model: String) -> String:
	return "res://art/characters/%s.glb" % model

static func begin(model: String, scene: PackedScene, clip: String, at: float) -> StillBody:
	var b := StillBody.new()
	b._pose(model, scene, clip, at)
	b._task = WorkerThreadPool.add_task(b._run, false, "still body")
	return b

func done() -> bool:
	return _task >= 0 and WorkerThreadPool.is_task_completed(_task)

func finish() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1

## The mesh, with the model's own material on it.
func take() -> ArrayMesh:
	finish()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arrays)
	mesh.surface_set_material(0, _mat)
	return mesh

func _pose(model: String, scene: PackedScene, clip: String, at: float) -> void:
	var inst := scene.instantiate() as Node3D
	var mi: MeshInstance3D = inst.find_children("*", "MeshInstance3D", true, false)[0]
	var sk: Skeleton3D = inst.find_children("*", "Skeleton3D", true, false)[0]
	var anim: Animation = (inst.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer).get_animation(clip)
	for t in anim.get_track_count():
		var bone := sk.find_bone(anim.track_get_path(t).get_concatenated_subnames())
		if bone < 0:
			continue
		match anim.track_get_type(t):
			Animation.TYPE_ROTATION_3D:
				sk.set_bone_pose_rotation(bone, anim.rotation_track_interpolate(t, at))
			Animation.TYPE_POSITION_3D:
				sk.set_bone_pose_position(bone, anim.position_track_interpolate(t, at))
			Animation.TYPE_SCALE_3D:
				sk.set_bone_pose_scale(bone, anim.scale_track_interpolate(t, at))
	# From the skeleton's space to the model's, turned to face -Z.
	var out := Transform3D.IDENTITY
	var n: Node = sk
	while n != null:
		if n is Node3D:
			out = (n as Node3D).transform * out
		n = n.get_parent()
	out = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO) * out
	for k in mi.skin.get_bind_count():
		var bone := mi.skin.get_bind_bone(k)
		if bone < 0:
			bone = sk.find_bone(mi.skin.get_bind_name(k))
		_bones.append(out * sk.get_bone_global_pose(bone) * mi.skin.get_bind_pose(k))
	_arrays = mi.mesh.surface_get_arrays(0)
	_mat = mi.mesh.surface_get_material(0)
	var file := path(model).get_basename() + ".json"
	var head := sk.find_bone("head")
	if head >= 0 and FileAccess.file_exists(file):
		var data = JSON.parse_string(FileAccess.get_file_as_string(file))
		var move := out * sk.get_bone_global_pose(head) * (out * sk.get_bone_global_rest(head)).affine_inverse()
		if data is Dictionary:
			for k in data:
				marks[k] = move * Vector3(data[k][0], data[k][1], data[k][2])
	inst.free()

func _run() -> void:
	var verts: PackedVector3Array = _arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = _arrays[Mesh.ARRAY_NORMAL]
	var tangents: PackedFloat32Array = _arrays[Mesh.ARRAY_TANGENT] if _arrays[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
	var bones: PackedInt32Array = _arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = _arrays[Mesh.ARRAY_WEIGHTS]
	var each := bones.size() / verts.size()
	for i in verts.size():
		var p := Vector3.ZERO
		var nm := Vector3.ZERO
		var tg := Vector3.ZERO
		var was := Vector3(tangents[i * 4], tangents[i * 4 + 1], tangents[i * 4 + 2]) if not tangents.is_empty() else Vector3.ZERO
		for j in each:
			var w := weights[i * each + j]
			if w <= 0.0:
				continue
			var m := _bones[bones[i * each + j]]
			p += (m * verts[i]) * w
			nm += (m.basis * normals[i]) * w
			tg += (m.basis * was) * w
		verts[i] = p
		normals[i] = nm.normalized()
		if not tangents.is_empty():
			tg = tg.normalized()
			tangents[i * 4] = tg.x
			tangents[i * 4 + 1] = tg.y
			tangents[i * 4 + 2] = tg.z
	_arrays[Mesh.ARRAY_VERTEX] = verts
	_arrays[Mesh.ARRAY_NORMAL] = normals
	if not tangents.is_empty():
		_arrays[Mesh.ARRAY_TANGENT] = tangents
	_arrays[Mesh.ARRAY_BONES] = null
	_arrays[Mesh.ARRAY_WEIGHTS] = null
