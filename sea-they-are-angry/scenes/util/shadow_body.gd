class_name ShadowBody
extends RefCounted
## What a body throws its shadow with: the same shape in several hundred triangles in place
## of six to sixteen thousand, moved by the same bones. A body is drawn into the shadows once
## for every lamp that throws them and every stretch of the moon's, so ninety of the drowned
## on the quay were ten million triangles of shadow that nobody could tell from these, and
## the horde's skin worked out its colour for every speck of them.

const MOST := 700
## How far in from the skin it lies (m): a corner cut across a hollow would throw a patch of
## shadow on the very body it's in.
const IN := 0.01

static var _shapes := {}
static var _plain: StandardMaterial3D

## Give a body its own (`model`: whose shape it is, by the file's name in art/characters).
## The body itself throws none from then on. Null if it can't have one, and it goes on as it was.
static func give(body: MeshInstance3D, model: String) -> MeshInstance3D:
	var shape := of(model, body.mesh)
	if shape == null or body.skin == null:
		return null
	if _plain == null:
		_plain = StandardMaterial3D.new()
		# (Coats are open at the hem.)
		_plain.cull_mode = BaseMaterial3D.CULL_DISABLED
	var out := MeshInstance3D.new()
	out.name = "Shadow"
	out.mesh = shape
	out.skin = body.skin
	out.material_override = _plain
	out.extra_cull_margin = body.extra_cull_margin
	out.layers = body.layers
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	out.transform = body.transform
	body.get_parent().add_child(out)
	out.skeleton = body.skeleton
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return out

## The shape itself: made once for each model, and kept with a build of the game (Baked).
## Null for what isn't one mesh hung on bones.
static func of(model: String, mesh: Mesh) -> ArrayMesh:
	if not _shapes.has(model):
		var can := mesh is ArrayMesh and mesh.get_surface_count() == 1 and (mesh as ArrayMesh).surface_get_format(0) & Mesh.ARRAY_FORMAT_BONES != 0
		_shapes[model] = Baked.take("shadow_" + model, _make.bind(mesh)) if can else null
	return _shapes[model]

## Every body's there is, for a build of the game (tools/bake.gd).
static func every() -> void:
	for file: String in DirAccess.get_files_at(CharacterRig.DIR.get_base_dir()):
		if file.ends_with(".glb"):
			var inst := (load(CharacterRig.DIR.get_base_dir().path_join(file)) as PackedScene).instantiate()
			var found := inst.find_children("*", "MeshInstance3D", true, false)
			if found.size() == 1:
				of(file.get_basename(), (found[0] as MeshInstance3D).mesh)
			inst.free()

# The mesh with nothing but where it is and which bones move it, corners in one place made
# one, and then as few triangles as will still do.
static func _make(mesh: Mesh) -> ArrayMesh:
	var from := mesh.surface_get_arrays(0)
	var bare := []
	bare.resize(Mesh.ARRAY_MAX)
	for k: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS, Mesh.ARRAY_INDEX]:
		bare[k] = from[k]
	var st := SurfaceTool.new()
	st.create_from_arrays(bare)
	st.deindex()
	st.index()
	var few := st.generate_lod(1.0, MOST * 3)
	var all := st.commit_to_arrays()
	var at: PackedVector3Array = all[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = all[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = all[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / at.size()
	# Only the corners still in use.
	var now := {}
	var kept := PackedVector3Array()
	var its_bones := PackedInt32Array()
	var its_weights := PackedFloat32Array()
	var idx := PackedInt32Array()
	for i in few:
		if not now.has(i):
			now[i] = kept.size()
			kept.append(at[i])
			its_bones.append_array(bones.slice(i * per, (i + 1) * per))
			its_weights.append_array(weights.slice(i * per, (i + 1) * per))
		idx.append(now[i])
	# In from the skin. (A triangle's front is the side it goes round clockwise seen from.)
	var out_of := PackedVector3Array()
	out_of.resize(kept.size())
	for t in idx.size() / 3:
		var a := kept[idx[t * 3]]
		var n := (kept[idx[t * 3 + 2]] - a).cross(kept[idx[t * 3 + 1]] - a)
		for j in 3:
			out_of[idx[t * 3 + j]] += n
	for i in kept.size():
		kept[i] -= out_of[i].normalized() * IN
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = kept
	arrays[Mesh.ARRAY_BONES] = its_bones
	arrays[Mesh.ARRAY_WEIGHTS] = its_weights
	arrays[Mesh.ARRAY_INDEX] = idx
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if per == 8 else 0)
	return out
