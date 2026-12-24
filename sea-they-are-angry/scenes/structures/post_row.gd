class_name PostRow
extends Node3D
## A line of posts that can be broken off one by one: the camp's concrete ones, the
## wooden ones that carry the crag's rope. All drawn as one multimesh; one that's snapped
## leaves a stump and goes flying.
##
## Whoever builds it adds each post (add()) and then calls done(). `snapped` says which
## went, so what hangs on them can come down; mend() stands them back up.

signal snapped(i: int)

const GROUP := "post_rows"
## The most pieces lying about at once.
const PIECES := 18
const PIECE_LIFE := 9.0

## The posts' feet, how they stand, and how tall.
var at: Array[Transform3D] = []
var tall := 2.0
var thick := 0.1
var broken := PackedByteArray()
var stone := false
var _whole: MultiMeshInstance3D
var _stumps: MultiMeshInstance3D
var _post: ArrayMesh
var _mat: Material
var _stump: ArrayMesh
static var _loose: Array = []

## `whole` and `stump`: one post built standing at the origin, its way out toward +Z.
func _init(whole: MeshKit, stump: MeshKit, key: String, height: float, radius: float) -> void:
	tall = height
	thick = radius
	stone = key == "concrete"
	var holder := Node3D.new()
	var a: MeshInstance3D = whole.finish(holder)[key]
	var b: MeshInstance3D = stump.finish(holder)[key]
	_post = a.mesh as ArrayMesh
	_stump = b.mesh as ArrayMesh
	_mat = a.material_override if a.material_override != null else a.get_active_material(0)
	holder.free()

func add(foot: Vector3, out: Vector3, lean: Basis = Basis.IDENTITY) -> int:
	var z := Vector3(out.x, 0.0, out.z).normalized()
	at.append(Transform3D(lean * Basis(Vector3.UP.cross(z), Vector3.UP, z), foot))
	broken.append(0)
	return at.size() - 1

func done() -> void:
	add_to_group(GROUP)
	_whole = _many(_post)
	_stumps = _many(_stump)
	for i in at.size():
		_whole.multimesh.set_instance_transform(i, at[i])
		_stumps.multimesh.set_instance_transform(i, _gone(i))

func _many(mesh: Mesh) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = at.size()
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _mat
	add_child(mi)
	return mi

func _gone(i: int) -> Transform3D:
	return Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), at[i].origin - Vector3(0.0, 2.0, 0.0))

func is_broken(i: int) -> bool:
	return broken[i] == 1

func count_broken() -> int:
	return broken.count(1)

## Snap post `i`, hit by something going `way` (m/s).
func snap(i: int, way: Vector3) -> void:
	if broken[i] == 1:
		return
	broken[i] = 1
	_whole.multimesh.set_instance_transform(i, _gone(i))
	_stumps.multimesh.set_instance_transform(i, at[i])
	var foot := global_transform * at[i].origin
	if is_inside_tree():
		_fling(global_transform * at[i], way)
		if stone:
			FX.sparks(get_parent(), foot + Vector3(0.0, 0.5, 0.0))
			FX.steam(get_parent(), foot + Vector3(0.0, 0.5, 0.0), true)
		FX.splinters(get_parent(), foot + Vector3(0.0, 0.6, 0.0))
		Audio.sfx("post_snap", foot, 0.0 if stone else 1.0, 0.18)
	snapped.emit(i)

func mend(i: int) -> void:
	if broken[i] == 0:
		return
	broken[i] = 0
	_whole.multimesh.set_instance_transform(i, at[i])
	_stumps.multimesh.set_instance_transform(i, _gone(i))

# The rest of the post, off across the ground.
func _fling(from: Transform3D, way: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _post
	mi.material_override = _mat
	fling(get_parent(), from, mi, Vector3(thick * 1.6, tall * 0.8, thick * 1.6), way)

## Throw a broken length of something: `size` its box, standing at `from` on its foot.
static func fling(parent: Node, from: Transform3D, mesh: Node3D, size: Vector3, way: Vector3) -> void:
	_loose = _loose.filter(func(b) -> bool: return is_instance_valid(b))
	if _loose.size() >= PIECES:
		(_loose.pop_front() as Node).queue_free()
	var body := RigidBody3D.new()
	body.collision_layer = 0
	body.collision_mask = 1 | 4
	body.mass = 12.0
	body.angular_damp = 0.6
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	mesh.position = Vector3(0.0, -size.y * 0.62, 0.0)
	body.add_child(mesh)
	parent.add_child(body)
	body.global_transform = Transform3D(from.basis.orthonormalized(), from.origin + from.basis.y.normalized() * size.y * 0.72)
	var push := Vector3(way.x, 0.0, way.z)
	push = push.limit_length(9.0) if push.length() > 1.0 else Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).normalized() * 3.0
	body.linear_velocity = push * randf_range(0.7, 1.05) + Vector3(randf_range(-1.0, 1.0), randf_range(3.0, 5.5), randf_range(-1.0, 1.0))
	body.angular_velocity = push.normalized().cross(Vector3.DOWN) * randf_range(3.0, 8.0) + Vector3(randf_range(-2.0, 2.0), randf_range(-3.0, 3.0), randf_range(-2.0, 2.0))
	_loose.append(body)
	# It lies there a while, then sinks into the grass (or the sea has it).
	var tw := body.create_tween()
	tw.tween_interval(PIECE_LIFE)
	tw.tween_callback(body.set_freeze_enabled.bind(true))
	tw.tween_property(body, "position:y", -0.8, 1.6).as_relative()
	tw.tween_callback(body.queue_free)
