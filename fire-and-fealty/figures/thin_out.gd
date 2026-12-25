@tool
extends EditorScenePostImport
## Turns a figure's coarser meshes into levels of detail.
##
## tools/miniatures casts each figure five times over the same corners, and writes them as five surfaces. Godot would
## draw all five. This makes one surface of them, and Godot then picks whichever is good enough at that distance.

## How far each coarser mesh strays from the sculpt: FAR in tools/miniatures/kit.py.
const FAR := [0.006, 0.012, 0.025, 0.05]


func _post_import(scene: Node) -> Object:
	for at: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var cast: ArrayMesh = at.mesh
		assert(cast.get_surface_count() == FAR.size() + 1)
		var arrays := cast.surface_get_arrays(0)
		var lods := {}
		for i in FAR.size():
			var surface := cast.surface_get_arrays(i + 1)
			assert(surface[Mesh.ARRAY_TEX_UV] == arrays[Mesh.ARRAY_TEX_UV], "The corners have been shuffled")
			lods[FAR[i]] = _with_size(surface[Mesh.ARRAY_INDEX])
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods, cast.surface_get_format(0))
		at.mesh = m
	return scene


## Without the triangles that are only a corner, which are there to keep every corner in the list.
func _with_size(list: PackedInt32Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in range(0, list.size(), 3):
		if list[i] != list[i + 1]:
			out.append_array([list[i], list[i + 1], list[i + 2]])
	return out
