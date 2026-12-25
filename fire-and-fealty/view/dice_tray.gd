class_name DiceTray
extends SubViewport
## The baize-lined tray in the corner and the ten-sided die in it. The roll has already
## happened in the rules: the die is only being shown, so it always lands on the true number.

signal landed

const TOP := 0.5            # from the middle of the die to the point at each end
const ROUND := 0.5          # and to the corners round its waist
# How far those corners zigzag up and down. Any other height would put a fold down the middle of every face, and of the
# number on it: this is TOP times the square of tan 18 degrees.
const RISE := TOP * 0.105573
const BEVEL := 0.026
const SCALE := 1.9

const STOPS := 0.8          # the part of the roll after which it only rocks on its face
const HOPS := [0.0, 0.34, 0.6, STOPS, 1.0]
const HEIGHTS := [1.25, 0.55, 0.18, 0.0]
const WIDE := 34.0          # the camera's view while it rolls, and once it has stopped
const NEAR := 26.5

var _die := MeshInstance3D.new()
var _shade := MeshInstance3D.new()
var _cam := Camera3D.new()
var _up: Array[Basis] = []     # for each number, the turn that puts its face on top
var _skin := PackedVector3Array()   # every corner of the die, to tell how high it stands however it is turned
var _to: Basis
var _from := Vector3.ZERO
var _tumble := Vector3.FORWARD
var _turns := 13.0
var _t := 1.0
var _secs := 0.9
var _bounced := 0


func _init() -> void:
	own_world_3d = true
	size = Vector2i(200, 138)
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.05, 0.03, 0.02)
	add_child(env)
	var k := MeshKit.new()
	for i in 4:
		for j in 3:
			var a := Vector3(-2.4 + i * 1.2, 0, -1.8 + j * 1.2)
			k.quad(a + Vector3(0, 0, 1.2), a, a + Vector3(1.2, 0, 0), a + Vector3(1.2, 0, 1.2), Color(1.7, 1.7, 1.7), BoardBuilder.BAIZE)
	for i in 4:      # the table it stands on
		var a := Vector3(-6 + i % 2 * 6, -0.02, -4 + i / 2 * 4)
		k.quad(a + Vector3(0, 0, 4), a, a + Vector3(6, 0, 0), a + Vector3(6, 0, 4), Color(0.75, 0.7, 0.65), BoardBuilder.TABLE)
	for s: float in [-1.0, 1.0]:
		k.box(Vector3(0, 0.2, s * 1.62), Vector3(4.9, 0.44, 0.3), Color(1.5, 1.25, 1.05), BoardBuilder.TABLE)
		k.box(Vector3(s * 2.3, 0.2, 0), Vector3(0.3, 0.44, 2.94), Color(1.5, 1.25, 1.05), BoardBuilder.TABLE)
	var tray := MeshInstance3D.new()
	tray.mesh = k.mesh()
	tray.material_override = BoardBuilder.material()
	add_child(tray)
	_die.mesh = _cast_die()
	var paint := ShaderMaterial.new()
	paint.shader = load("res://shaders/die.gdshader")
	MeshKit.dress(paint, "res://textures/dice.png", 4)
	_die.material_override = paint
	add_child(_die)
	_cast_shade()
	_cam.fov = WIDE
	add_child(_cam)
	_cam.look_at_from_position(Vector3(0, 5.3, 1.95), Vector3(0, 0.72, 0.0))


## Ten kites, five round each point, with every edge and corner taken off.
func _cast_die() -> ArrayMesh:
	var k := MeshKit.new()
	var points: Array[Vector3] = [Vector3(0, TOP, 0), Vector3(0, -TOP, 0)]
	for i in 10:
		var a := TAU * i / 10
		points.append(Vector3(cos(a) * ROUND, RISE * (1 if i % 2 == 0 else -1), sin(a) * ROUND))
	_up.resize(10)
	var order := [1, 4, 9, 6, 3, 10, 7, 2, 5, 8]   # odd round one point, even round the other, and opposite faces make eleven
	var faces: Array[PackedInt32Array] = []
	var normals: Array[Vector3] = []
	var inner := {}       # [face, point] -> where that corner of the face is once the edges are off
	for i in 10:
		var face := PackedInt32Array([i % 2, 2 + i, 2 + (i + 1) % 10, 2 + (i + 2) % 10])
		var apex := points[face[0]]
		var a := points[face[1]]
		var b := points[face[2]]
		var c := points[face[3]]
		var n := (c - a).cross(b - apex).normalized()
		n *= signf(n.dot(b))
		faces.append(face)
		normals.append(n)
		# The number stands on the blunt corner and points at the apex, in the middle of the largest circle that fits.
		var up := (apex - b).normalized()
		var right := up.cross(n)
		var long := apex.distance_to(a)
		var short := a.distance_to(b)
		var mid := b + up * apex.distance_to(b) * short / (long + short)
		var number: int = order[i]
		var corners: Array[Vector3] = []
		var uvs: Array[Vector2] = []
		for j in 4:
			var at := points[face[j]]
			var one := (points[face[(j + 3) % 4]] - at).normalized()
			var two := (points[face[(j + 1) % 4]] - at).normalized()
			at += (one + two).normalized() * BEVEL / sin(one.angle_to(two) * 0.5)
			inner[[i, face[j]]] = at
			corners.append(at)
			uvs.append(Vector2(0.5, 0.5) + Vector2((at - mid).dot(right), -(at - mid).dot(up)) * 0.98)
		for t: Array in [[0, 1, 2], [0, 2, 3]]:
			_tri(k, [corners[t[0]], corners[t[1]], corners[t[2]]], [n, n, n], [uvs[t[0]], uvs[t[1]], uvs[t[2]]], number - 1)
		# The die's axes when this face is uppermost and its number reads the right way up.
		_up[number - 1] = Basis(right, n, -up).inverse()
	var blank := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
	for i in 10:
		for j in range(i + 1, 10):
			var shared: Array[int] = []
			for p in faces[i]:
				if p in faces[j]:
					shared.append(p)
			if shared.size() == 2:
				var a: Vector3 = inner[[i, shared[0]]]
				var b: Vector3 = inner[[i, shared[1]]]
				var c: Vector3 = inner[[j, shared[0]]]
				var d: Vector3 = inner[[j, shared[1]]]
				_tri(k, [a, b, c], [normals[i], normals[i], normals[j]], blank, 0)
				_tri(k, [b, c, d], [normals[i], normals[j], normals[j]], blank, 0)
	for p in points.size():
		var out := points[p].normalized()
		var side := out.cross(Vector3(0.31, 0.2, 0.93)).normalized()
		var round_ := []
		var middle := Vector3.ZERO
		for i in 10:
			if p in faces[i]:
				var at: Vector3 = inner[[i, p]]
				middle += at
				round_.append([atan2(at.dot(out.cross(side)), at.dot(side)), at, normals[i]])
		round_.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
		middle = middle / round_.size() + out * BEVEL * 0.3
		_skin.append(middle)
		for i in round_.size():
			var a: Array = round_[i]
			var b: Array = round_[(i + 1) % round_.size()]
			_skin.append(a[1])
			_tri(k, [middle, a[1], b[1]], [out, a[2], b[2]], blank, 0)
	return k.mesh()


## A triangle with a direction for each corner, whichever way round the corners were given.
static func _tri(k: MeshKit, at: Array, facing: Array, uv: Array, number: int) -> void:
	var order := [0, 1, 2]
	if (at[2] - at[0]).cross(at[1] - at[0]).dot(facing[0] + facing[1] + facing[2]) < 0:
		order = [0, 2, 1]
	for i: int in order:
		k.vert(at[i], facing[i], Color.WHITE, number, uv[i])


## A soft dark patch on the baize, without which the die would seem to float.
func _cast_shade() -> void:
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color(0, 0, 0, 0.75), Color(0, 0, 0, 0.62), Color(0, 0, 0, 0)])
	fade.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	var spot := GradientTexture2D.new()
	spot.gradient = fade
	spot.fill = GradientTexture2D.FILL_RADIAL
	spot.fill_from = Vector2(0.5, 0.5)
	spot.fill_to = Vector2(0.5, 0.0)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = spot
	var q := PlaneMesh.new()
	q.size = Vector2(2.7, 2.5)
	_shade.mesh = q
	_shade.material_override = m
	add_child(_shade)


func roll(value: int, secs: float) -> void:
	_secs = maxf(secs, 0.05)
	_t = 0.0
	_bounced = 0
	_to = Basis(Vector3.UP, randf_range(-0.16, 0.16)) * _up[value - 1]
	# Thrown in over the left-hand side, never twice along quite the same line, and rolling the way it is going.
	_from = Vector3(-2.7, 0, randf_range(-0.8, 0.8))
	_tumble = Vector3.UP.cross(-_from.normalized())
	_turns = randf_range(11.0, 15.0)
	render_target_update_mode = SubViewport.UPDATE_ALWAYS


func rest() -> void:
	render_target_update_mode = SubViewport.UPDATE_DISABLED


func _process(delta: float) -> void:
	if _t >= 1.0:
		return
	_t = minf(1.0, _t + delta / _secs)
	_pose()
	if _t >= 1.0:
		landed.emit()


func _pose() -> void:
	var going := minf(_t / STOPS, 1.0)
	var slow := 1.0 - going
	var at := _from * slow * slow
	var hop := 0.0
	for i in HEIGHTS.size():
		if _t >= HOPS[i] and _t <= HOPS[i + 1]:
			var u: float = (_t - HOPS[i]) / (HOPS[i + 1] - HOPS[i])
			hop = HEIGHTS[i] * (1.0 - u * u if i == 0 else 4.0 * u * (1.0 - u))      # the first is only the way down
			if i > _bounced:
				_bounced = i
				Sound.play("die", 1.0 / i)
	# What is left of the tumble, and then a rock or two on the face it has come down on.
	var left := -_turns * pow(slow, 1.5)
	if going >= 1.0:
		var u := (_t - STOPS) / (1.0 - STOPS)
		left = 0.2 * sin(u * TAU * 1.5) * (1.0 - u) * (1.0 - u)
	var turn := (Basis(_tumble, left) * _to).orthonormalized()
	var under := 0.0
	for p in _skin:
		under = maxf(under, -(turn * p).y)
	at.y = under * SCALE + hop
	_die.transform = Transform3D(turn.scaled(Vector3.ONE * SCALE), at)
	_shade.position = Vector3(at.x + 0.12 + hop * 0.35, 0.012, at.z - 0.06 - hop * 0.3)
	_shade.scale = Vector3.ONE * (1.0 + hop * 0.35)
	_shade.transparency = clampf(hop * 0.55, 0.0, 0.85)
	# Lean in to read it.
	_cam.fov = lerpf(WIDE, NEAR, smoothstep(STOPS - 0.15, 1.0, _t))
