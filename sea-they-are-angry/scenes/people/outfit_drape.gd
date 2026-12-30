class_name OutfitDrape
extends MeshInstance3D
## A skirt hung from a villager's hips: each frame it tells its cloth (shaders/drape) where
## the thighs are, seen from the hips.

var rig: CharacterRig
var _hips := -1
var _legs := [-1, -1]
var _rest := [Transform3D.IDENTITY, Transform3D.IDENTITY]
var _mat: ShaderMaterial

func setup(r: CharacterRig, m: ShaderMaterial) -> void:
	rig = r
	_mat = m
	material_override = m
	extra_cull_margin = 1.0
	var sk := r.skeleton
	_hips = sk.find_bone("hips")
	_legs = [sk.find_bone("thigh.L"), sk.find_bone("thigh.R")]
	for i in 2:
		_rest[i] = sk.get_bone_global_rest(_legs[i]).affine_inverse() * sk.get_bone_global_rest(_hips)
	# After the rig has posed itself.
	process_priority = 50

func _process(_delta: float) -> void:
	if rig == null or rig.skeleton == null or not is_visible_in_tree():
		return
	var sk := rig.skeleton
	# (Its holder turns it to the person's own axes: CharacterRig.attach_aligned.)
	var mine: Transform3D = (get_parent() as Node3D).transform * transform
	var to_hips := mine.affine_inverse() * sk.get_bone_global_pose(_hips).affine_inverse()
	_mat.set_shader_parameter("leg_l", Projection(to_hips * sk.get_bone_global_pose(_legs[0]) * _rest[0] * mine))
	_mat.set_shader_parameter("leg_r", Projection(to_hips * sk.get_bone_global_pose(_legs[1]) * _rest[1] * mine))
