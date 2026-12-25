class_name Hose
extends MeshInstance3D
## A rubber hose hanging between two things that move (the flamer's bottle and its lance).
## It leaves the first along `out`, comes into the second from behind it, and what's left
## of its length sags.

const SIDES := 7
const STEPS := 14

var from: Node3D
var to: Node3D
var length := 1.0
var radius := 0.011
## Which way it leaves `from`, in the frame of `about` (so it goes round the body).
var out := Vector3(1.0, -0.3, 0.0)
var about: Node3D

var _rows := PackedVector3Array()
var _norms := PackedVector3Array()
var _uvs := PackedVector2Array()
var _index := PackedInt32Array()

static func between(a: Node3D, b: Node3D, body: Node3D, long: float, thick: float) -> Hose:
	var h := Hose.new()
	h.from = a
	h.to = b
	h.about = body
	h.length = long
	h.radius = thick
	return h

func _ready() -> void:
	top_level = true
	mesh = ArrayMesh.new()
	material_override = Look.flat_mat(Color(0.075, 0.07, 0.068), 0.7)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var n := (STEPS + 1) * (SIDES + 1)
	_rows.resize(n)
	_norms.resize(n)
	_uvs.resize(n)
	for i in STEPS:
		for j in SIDES:
			var a := i * (SIDES + 1) + j
			var b := a + SIDES + 1
			_index.append_array([a, a + 1, b, a + 1, b + 1, b])

func _process(_delta: float) -> void:
	if from == null or to == null or not is_instance_valid(from) or not is_instance_valid(to):
		return
	var show_it := from.is_visible_in_tree() and to.is_visible_in_tree()
	if visible != show_it:
		visible = show_it
	if not show_it:
		return
	var a := from.global_position
	var d := to.global_position
	var slack := maxf(0.0, length - a.distance_to(d))
	var leave := (about.global_basis.orthonormalized() * out).normalized() if about != null else Vector3.RIGHT
	var back := to.global_basis.z.normalized()
	var pull := 0.10 + slack * 0.55
	var b := a + leave * pull + Vector3.DOWN * slack * 0.25
	var c := d + back * pull * 0.8 + Vector3.DOWN * slack * 0.35
	global_transform = Transform3D(Basis.IDENTITY, a)
	var side := Vector3.UP
	var prev := a
	for i in STEPS + 1:
		var t := float(i) / float(STEPS)
		var p := a.bezier_interpolate(b, c, d, t)
		var ahead := a.bezier_interpolate(b, c, d, minf(t + 0.02, 1.0)) - (p if t < 1.0 else prev)
		var along := ahead.normalized() if ahead.length() > 0.0001 else back
		side = (side - along * side.dot(along)).normalized()
		var over := along.cross(side)
		for j in SIDES + 1:
			var g := TAU * float(j) / float(SIDES)
			var o := side * cos(g) + over * sin(g)
			var at := i * (SIDES + 1) + j
			_rows[at] = p + o * radius - a
			_norms[at] = o
			_uvs[at] = Vector2(t * 8.0, float(j) / float(SIDES))
		prev = p
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _rows
	arrays[Mesh.ARRAY_NORMAL] = _norms
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	arrays[Mesh.ARRAY_INDEX] = _index
	var am := mesh as ArrayMesh
	am.clear_surfaces()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
