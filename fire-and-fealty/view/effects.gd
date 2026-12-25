class_name Effects
extends MultiMeshInstance3D
## Every spark, flame, puff of cotton wool and dizzy star on the table, drawn in one call.
## Particles are plain rows in packed arrays: no nodes, no garbage.

const MAX := 640
enum { FLAME = 0, SMOKE = 4, STAR = 8, SPARK = 9, DISC = 10, CHIP = 11, DROP = 12 }

var fires := {}                        # hex -> {pos: Array[Vector3], clock}
var dizzy: Array[LeadFigure] = []
var chimneys: Array[Vector3] = []

var _n := 0
var _pos := PackedVector3Array()
var _vel := PackedVector3Array()
var _col := PackedColorArray()
var _info := PackedFloat32Array()      # per particle: age, life, size, growth, gravity, cell, frames, roll, spin, upright
const F := 10
var _smoulder := 0.0

var _places: Array[Transform3D] = []   # what is on show this frame, before it is put in order
var _tints := PackedColorArray()
var _looks := PackedColorArray()
var _order := PackedInt64Array()


func _init() -> void:
	_pos.resize(MAX)
	_vel.resize(MAX)
	_col.resize(MAX)
	_info.resize(MAX * F)
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	_places.resize(MAX + 64)
	_tints.resize(MAX + 64)
	_looks.resize(MAX + 64)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = q
	multimesh.instance_count = MAX + 64
	multimesh.visible_instance_count = 0
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/sprite.gdshader")
	MeshKit.dress(m, "res://textures/sprites.webp", 4)
	m.render_priority = 2   # after everything else that is see-through
	material_override = m
	custom_aabb = AABB(Vector3(-20, -5, -20), Vector3(90, 40, 80))


func add(at: Vector3, vel: Vector3, life: float, size: float, cell: int, col := Color.WHITE, growth := 0.0, gravity := 0.0, frames := 1, spin := 0.0, upright := false) -> void:
	if _n >= MAX:
		return
	_pos[_n] = at
	_vel[_n] = vel
	_col[_n] = col
	var i := _n * F
	_info[i] = 0.0
	_info[i + 1] = life
	_info[i + 2] = size
	_info[i + 3] = growth
	_info[i + 4] = gravity
	_info[i + 5] = cell
	_info[i + 6] = frames
	_info[i + 7] = 0.0 if upright else randf() * TAU
	_info[i + 8] = spin
	_info[i + 9] = 1.0 if upright else 0.0
	_n += 1


func clear() -> void:
	_n = 0
	fires.clear()
	dizzy.clear()
	chimneys.clear()


static func _scatter(s: float) -> Vector3:
	return Vector3(randf_range(-s, s), randf_range(-s, s), randf_range(-s, s))


# ---------------------------------------------------------------- recipes

func clash(at: Vector3) -> void:
	add(at, Vector3.ZERO, 0.14, 1.1, SPARK, Color.WHITE, 3.0)
	for i in 9:
		add(at, _scatter(3.2) + Vector3(0, 2, 0), 0.4, 0.13, CHIP, Color(1, 0.85, 0.4), -0.2, -11.0)


func thud(at: Vector3, col := Color(0.62, 0.54, 0.4), n := 6) -> void:
	for i in n:
		var a := TAU * i / n
		add(at + Vector3(cos(a) * 0.4, 0.08, sin(a) * 0.4), Vector3(cos(a) * 1.3, 0.5, sin(a) * 1.3), 0.32, 0.26, SMOKE, col, 0.5, -1.0, 4)


func smoke(at: Vector3, n: int, push := Vector3.ZERO, size := 0.5, dark := false) -> void:
	for i in n:
		add(at + _scatter(0.15), push * randf_range(0.3, 1.0) + _scatter(0.5) + Vector3(0, 0.5, 0), randf_range(0.8, 1.6), size * randf_range(0.7, 1.2), SMOKE,
			Color(0.42, 0.38, 0.38) if dark else Color(1, 0.98, 0.95), size * 0.8, 0.5, 4, randf_range(-0.8, 0.8))


func debris(at: Vector3, col: Color, n: int, power := 3.5) -> void:
	for i in n:
		add(at + _scatter(0.3), _scatter(power) + Vector3(0, power, 0), randf_range(0.6, 1.1), randf_range(0.1, 0.24), CHIP, col.darkened(randf() * 0.35), 0.0, -13.0, 1, randf_range(-9, 9))


func blood(at: Vector3) -> void:
	# Spilt red enamel, nothing worse: this is lead.
	for i in 7:
		add(at, _scatter(1.8) + Vector3(0, 2.2, 0), 0.5, 0.16, DROP, Color.WHITE, 0.0, -11.0)


func dust(at: Vector3, n: int, size := 0.9) -> void:
	for i in n:
		add(at + _scatter(0.7), _scatter(1.1) + Vector3(0, 0.8, 0), randf_range(0.9, 1.8), size * randf_range(0.7, 1.3), SMOKE, Color(0.78, 0.73, 0.64), size * 0.7, 0.0, 4, randf_range(-0.6, 0.6))


func confetti(at: Vector3, col: Color) -> void:
	for i in 40:
		add(at + _scatter(4.0), _scatter(2.0) + Vector3(0, 3, 0), randf_range(1.5, 3.0), 0.2, STAR if i % 3 == 0 else CHIP, col if i % 2 else Color(1, 0.85, 0.4), 0.0, -3.0, 1, randf_range(-5, 5))


# ---------------------------------------------------------------- every frame

func _process(delta: float) -> void:
	_smoulder += delta
	if _smoulder > 0.12:
		_smoulder = 0.0
		for h: int in fires:
			for p: Vector3 in fires[h]:
				if randf() < 0.55:
					add(p + Vector3(randf_range(-0.25, 0.25), 0.5, randf_range(-0.25, 0.25)), Vector3(0.25, 1.5, 0.05), 1.7, 0.35, SMOKE, Color(0.36, 0.33, 0.34), 0.45, 0.1, 4, 0.4)
				if randf() < 0.18:
					add(p + Vector3(0, 0.4, 0), _scatter(0.7) + Vector3(0, 2.4, 0), 0.9, 0.07, CHIP, Color(1, 0.7, 0.2))
		for p in chimneys:
			if randf() < 0.25:
				add(p, Vector3(0.22, 0.75, 0.04), 2.4, 0.2, SMOKE, Color(0.8, 0.78, 0.76), 0.22, 0.0, 4, 0.3)
	var i := 0
	while i < _n:
		var j := i * F
		_info[j] += delta
		if _info[j] >= _info[j + 1]:
			_n -= 1
			if i < _n:
				_pos[i] = _pos[_n]
				_vel[i] = _vel[_n]
				_col[i] = _col[_n]
				for x in F:
					_info[j + x] = _info[_n * F + x]
			continue
		_vel[i].y += _info[j + 4] * delta
		_pos[i] += _vel[i] * delta
		if _pos[i].y < 0.05 and _vel[i].y < 0 and _info[j + 4] < -5:
			_pos[i].y = 0.05
			_vel[i] = Vector3(_vel[i].x * 0.4, _vel[i].y * -0.3, _vel[i].z * 0.4)
		_info[j + 2] = maxf(0.02, _info[j + 2] + _info[j + 3] * delta)
		_info[j + 7] += _info[j + 8] * delta
		i += 1
	_draw_all()


func _draw_all() -> void:
	for i in _n:
		var j := i * F
		var t := _info[j] / _info[j + 1]
		var c := _col[i]
		c.a = clampf((1.0 - t) * 2.2, 0.0, 1.0)
		_show(i, _pos[i], _info[j + 2], c, _info[j + 5] + minf(_info[j + 6] - 1.0, floorf(t * _info[j + 6])), _info[j + 9], _info[j + 7])
	var at := _n
	var clock := Time.get_ticks_msec() * 0.001
	for h: int in fires:
		var k := 0
		for p: Vector3 in fires[h]:
			if at >= MAX + 60:
				break
			var beat := clock * 9.0 + h * 1.7 + k * 2.3
			_show(at, p + Vector3(0, 0.42, 0), 0.95 + 0.14 * sin(beat * 1.3), Color.WHITE, floorf(fposmod(beat, 4.0)), 1.0, 0.0)
			at += 1
			k += 1
	for f in dizzy:
		if not is_instance_valid(f) or at >= MAX + 61:
			break
		for k in 3:
			var a := clock * 3.5 + TAU * k / 3
			_show(at, f.top() + Vector3(cos(a) * 0.38, 0.02 + sin(a * 2.0) * 0.05, sin(a) * 0.38), 0.26, Color.WHITE, STAR, 0.0, a)
			at += 1
	_hand_over(at)


func _show(i: int, at: Vector3, size: float, tint: Color, cell: float, upright: float, roll: float) -> void:
	_places[i] = Transform3D(Basis.from_scale(Vector3.ONE * size), at)
	_tints[i] = tint
	_looks[i] = Color(cell, upright, roll, 0)


## See-through things have to be drawn furthest first, or a puff of smoke would cut a hole in the one behind it.
func _hand_over(count: int) -> void:
	var cam := get_viewport().get_camera_3d()
	var ahead := -cam.global_basis.z if cam else Vector3.FORWARD
	_order.resize(count)
	# Distance and place in the list packed into one number, so that the engine's own sort does the work.
	for i in count:
		_order[i] = int(1000000.0 - _places[i].origin.dot(ahead) * 1000.0) * 1024 + i
	_order.sort()
	for slot in count:
		var i := _order[slot] & 1023
		multimesh.set_instance_transform(slot, _places[i])
		multimesh.set_instance_color(slot, _tints[i])
		multimesh.set_instance_custom_data(slot, _looks[i])
	multimesh.visible_instance_count = count
