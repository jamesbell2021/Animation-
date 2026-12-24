class_name DiceTray
extends SubViewport
## The baize-lined tray in the corner and the ten-sided die in it. The roll has already
## happened in the rules: the die is only being shown, so it always lands on the true number.

signal landed

const TOP := 0.42          # height of the points at each end of the die
const RISE := 0.105 * 0.78  # how far the zigzag round the middle goes up and down

const SCALE := 1.9

var _die := MeshInstance3D.new()
var _up: Array[Basis] = []     # for each number, the turn that puts its face on top
var _paint: ShaderMaterial
var _from: Basis
var _to: Basis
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
	env.environment.background_color = Color(0.06, 0.13, 0.1)
	add_child(env)
	var k := MeshKit.new(4)
	for i in 4:
		for j in 3:
			var a := Vector3(-3.2 + i * 1.6, 0, -1.8 + j * 1.2)
			k.quad(a + Vector3(0, 0, 1.2), a, a + Vector3(1.6, 0, 0), a + Vector3(1.6, 0, 1.2), Color(1.7, 1.7, 1.7), BoardBuilder.BAIZE)
	k.box(Vector3(0, 0.35, -1.75), Vector3(6.6, 0.7, 0.25), Color(1.2, 1, 0.85), BoardBuilder.TABLE)
	for s: float in [-1.0, 1.0]:
		k.box(Vector3(s * 2.55, 0.35, 0.1875), Vector3(0.25, 0.7, 3.625), Color(1.2, 1, 0.85), BoardBuilder.TABLE)
	var tray := MeshInstance3D.new()
	tray.mesh = k.mesh()
	tray.material_override = BoardBuilder.material()
	add_child(tray)
	_die.mesh = _cast_die()
	_paint = Sculptor.material().duplicate()
	_paint.set_shader_parameter("tex", MeshKit.atlas("res://textures/dice.png"))
	_die.material_override = _paint
	_die.scale = Vector3.ONE * SCALE
	add_child(_die)
	var cam := Camera3D.new()
	cam.fov = 38
	cam.position = Vector3(0, 4.1, 2.1)
	cam.rotation = Vector3(-1.1, 0, 0)
	add_child(cam)


## Ten kites: five round the top point, five round the bottom.
func _cast_die() -> ArrayMesh:
	var k := MeshKit.new(4)
	var ring: Array[Vector3] = []
	for i in 10:
		var a := TAU * i / 10
		ring.append(Vector3(cos(a) * 0.5, RISE * (1 if i % 2 else -1) * 0.65, sin(a) * 0.5))
	_up.resize(10)
	var order := [1, 7, 5, 9, 3, 10, 4, 8, 6, 2]   # opposite faces add up to eleven, near enough
	for i in 10:
		var apex := Vector3(0, TOP if i % 2 == 0 else -TOP, 0)
		var a := ring[i]
		var b := ring[(i + 1) % 10]
		var c := ring[(i + 2) % 10]
		var n := (c - apex).cross(a - apex).normalized()
		if n.dot(b) < 0:
			n = -n
		var number: int = order[i]
		# The number stands on the blunt corner and points at the apex.
		var mid := (a + b + c + apex) * 0.25 + (b - apex) * 0.09
		var up := (apex - b).slide(n).normalized()
		var right := up.cross(n)
		var uv := func(p: Vector3) -> Vector2: return Vector2(0.5, 0.5) + Vector2((p - mid).dot(right), -(p - mid).dot(up)) * 1.2
		for t: Array in [[apex, a, b], [apex, b, c]]:
			var p: Array = t
			if (p[2] - p[0]).cross(p[1] - p[0]).dot(n) < 0:
				p = [p[0], p[2], p[1]]
			for v: Vector3 in p:
				k.vert(v, n, Color.WHITE, number - 1, uv.call(v))
		# The die's axes when this face is uppermost and its number reads the right way up.
		_up[number - 1] = Basis(right, n, -up).inverse()
	return k.mesh()


func roll(value: int, secs: float) -> void:
	_secs = maxf(secs, 0.05)
	_t = 0.0
	_bounced = 0
	_to = Basis(Vector3.UP, randf_range(-0.35, 0.35)) * _up[value - 1]
	_from = Basis.from_euler(Vector3(randf(), randf(), randf()) * TAU)
	render_target_update_mode = SubViewport.UPDATE_ALWAYS


func rest() -> void:
	render_target_update_mode = SubViewport.UPDATE_DISABLED


func _process(delta: float) -> void:
	if _t >= 1.0:
		return
	_t = minf(1.0, _t + delta / _secs)
	# Three bounces, each lower and shorter, while the spin dies away.
	var at := 1.0 - (1.0 - _t) * (1.0 - _t)
	var x := lerpf(-3.4, 0.0, at)
	var hops := [0.0, 0.42, 0.72, 0.9, 1.0]
	var y := 0.0
	for i in 4:
		if _t >= hops[i] and _t <= hops[i + 1]:
			var u: float = (_t - hops[i]) / (hops[i + 1] - hops[i])
			y = 4 * u * (1 - u) * [1.4, 0.7, 0.28, 0.08][i]
			if i > _bounced:
				_bounced = i
				Sound.play("die", 1.0 / i)
	var spin := pow(1.0 - _t, 1.6)
	var q := Basis(Vector3(0.6, 0.35, -1).normalized(), spin * 16.0) * _to
	_die.basis = q.scaled(Vector3.ONE * SCALE)
	_die.position = Vector3(x, 0.62 + y, sin(x * 1.3) * 0.25)
	if _t >= 1.0:
		landed.emit()
