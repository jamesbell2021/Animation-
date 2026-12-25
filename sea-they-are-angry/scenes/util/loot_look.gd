class_name LootLook
extends RefCounted
## What there is to pick up, as it's seen (art/props/loot, built by
## art/source/props/build_loot.py): one mesh for each thing, shared by all of them lying
## about, with its finishes on and, where it has to be told from the clutter, a rim of
## light in its own colour.

const DIR := "res://art/props/loot/%s.glb"

# path -> [mesh, its materials, {mark: where}]
static var _pieces := {}
static var _rims := {}

## One of them (a name in art/props/loot, or a whole path), `size` times life, its middle
## where the model has it. `rim`: the colour round its edge (clear: none).
static func piece(what: String, size: float = 1.0, rim: Color = Color.TRANSPARENT) -> MeshInstance3D:
	var p := _piece(what)
	var mi := MeshInstance3D.new()
	mi.mesh = p[0]
	for i in (p[1] as Array).size():
		mi.set_surface_override_material(i, p[1][i])
	mi.scale = Vector3.ONE * size
	if rim.a > 0.0:
		mi.material_overlay = _rim(rim)
	return mi

## Where one of its marks is, in its own space (the gun's place on the crate).
static func mark(what: String, key: String) -> Vector3:
	return (_piece(what)[2] as Dictionary).get(key, Vector3.ZERO)

static func _piece(what: String) -> Array:
	var path := what if what.begins_with("res://") else DIR % what
	if not _pieces.has(path):
		var scene := (load(path) as PackedScene).instantiate()
		var mesh: Mesh
		var mats := []
		var marks := {}
		for n in scene.find_children("*", "Node3D", true, false):
			if n is MeshInstance3D:
				mesh = (n as MeshInstance3D).mesh
			else:
				marks[String(n.name)] = (n as Node3D).position
		for i in mesh.get_surface_count():
			var was := mesh.surface_get_material(i) as BaseMaterial3D
			mats.append(Look.held_mat(was.resource_name, was.roughness, was.metallic))
		scene.free()
		_pieces[path] = [mesh, mats, marks]
	return _pieces[path]

static func _rim(color: Color) -> ShaderMaterial:
	if not _rims.has(color):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/pickup_rim.gdshader")
		m.set_shader_parameter("color", color)
		_rims[color] = m
	return _rims[color]
