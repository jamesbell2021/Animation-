class_name LeadFigure
extends Node3D
## One painted miniature on the table: where it stands and how it is handled.
## It is moved the way a player moves lead, lifted and put down, never walked.

const HEIGHT := 1.65

var id := -1
var side := ""
var busy := false          # being moved by a playback, so leave its position alone
var stand_y := 0.0         # height of the ground under it

var _body := MeshInstance3D.new()
var _shadow := MeshInstance3D.new()
var _wound := MeshInstance3D.new()
var _paint: ShaderMaterial
var _what := []
var _held := 0.0
var _hold_wanted := false
var _stunned := false
var _bob := 0.0
var _spread := 1.0

static var _shadow_mesh: ArrayMesh
static var _shadow_paint: ShaderMaterial
static var _bead: ArrayMesh


func _init() -> void:
	_paint = Sculptor.material().duplicate()
	_body.material_override = _paint
	_shadow.mesh = _shadow_disc()
	_shadow.material_override = _shadow_paint
	_shadow.position.y = 0.045
	_wound.mesh = _wound_bead()
	_wound.material_override = Sculptor.material()
	_wound.position = Vector3(0.4, 0.14, 0.34)
	_wound.visible = false
	add_child(_shadow)
	add_child(_body)
	_body.add_child(_wound)


func dress(u: Unit) -> void:
	id = u.id
	side = u.side
	var what := [u.type, u.name, u.side, u.mounted, u.ladder]
	if what != _what:
		_what = what
		_body.mesh = Sculptor.cast(u.type, u.name, u.side, u.mounted, u.ladder)
		_spread = 1.35 if u.mounted or u.engine else 1.0
	_wound.visible = u.wounded
	set_stunned(u.stunned)


## Swap the casting without touching anything else.
func wear(m: ArrayMesh) -> void:
	_body.mesh = m
	_what = []


## Where the lead itself is, base and tilt included.
func body_transform() -> Transform3D:
	return transform * _body.transform


func set_wounded(on: bool) -> void:
	_wound.visible = on


## A stunned figure is left leaning on its base.
func set_stunned(on: bool) -> void:
	_stunned = on


func is_stunned() -> bool:
	return _stunned


func set_held(on: bool) -> void:
	_hold_wanted = on


func set_glow(g: float) -> void:
	_paint.set_shader_parameter("glow", g)


func set_tint(c: Color) -> void:
	_paint.set_shader_parameter("tint", c)


func face(at: Vector3) -> void:
	var d := at - position
	if Vector2(d.x, d.z).length() > 0.05:
		rotation.y = atan2(d.x, d.z)


func top() -> Vector3:
	return global_position + Vector3(0, HEIGHT + _held * 0.35, 0)


func _process(delta: float) -> void:
	_held = move_toward(_held, 1.0 if _hold_wanted else 0.0, delta * 6.0)
	_bob += delta
	if busy:
		return
	var lift := ease(_held, 0.4) * 0.35 + (sin(_bob * 3.0) * 0.03 if _held > 0.9 else 0.0)
	_body.position.y = lift
	_body.rotation.z = lerpf(_body.rotation.z, 0.42 if _stunned else 0.0, minf(1.0, delta * 9.0))
	_body.position.x = sin(_body.rotation.z) * -0.1
	_shadow.scale = Vector3.ONE * _spread * (1.0 - _held * 0.2)


# ---------------------------------------------------------------- handling

## Pick the figure up, carry it over each hex and set it down. `at` are the points on the way.
func carry(points: PackedVector3Array, secs_per_hex: float, on_land: Callable, skid := false) -> void:
	busy = true
	for i in range(1, points.size()):
		var from := position
		var to := points[i]
		if not skid:
			face(to)
		var arc := 0.12 if skid else 0.55 + absf(to.y - from.y) * 0.5
		var tw := create_tween()
		tw.tween_method(func(t: float) -> void:
			position = from.lerp(to, t)
			_body.position.y = sin(t * PI) * arc
			_body.rotation.x = sin(t * TAU) * (0.1 if not skid else -0.22), 0.0, 1.0, secs_per_hex)
		await tw.finished
		position = to
		stand_y = to.y
		_body.position.y = 0
		_body.rotation.x = 0
		if on_land.is_valid():
			on_land.call()
	busy = false


## A quick shove forward and back: a blow, a bowshot, a ram's swing.
func jab(towards: Vector3, reach: float, secs: float) -> void:
	busy = true
	face(towards)
	var tw := create_tween()
	var set_z := func(z: float) -> void:
		_body.position.z = z
		_body.rotation.x = z * 0.7
	tw.tween_method(set_z, 0.0, -reach * 0.35, secs * 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_method(set_z, -reach * 0.35, reach, secs * 0.2).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_method(set_z, reach, 0.0, secs * 0.45).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	await tw.finished
	busy = false


func rattle(secs: float) -> void:
	busy = true
	var tw := create_tween()
	tw.tween_method(func(t: float) -> void: _body.rotation.z = sin(t * 34.0) * 0.2 * (1.0 - t), 0.0, 1.0, secs)
	await tw.finished
	busy = false


## Knocked over: it tips on the edge of its base, hits the table, and bounces once.
func topple(away_from: Vector3, secs: float, on_land: Callable) -> void:
	busy = true
	face(away_from)
	var tw := create_tween()
	var tip := func(a: float) -> void:
		_body.rotation.x = -a
		_body.position.z = -sin(a) * 0.42
		_body.position.y = sin(a) * 0.3
	tw.tween_method(tip, 0.0, PI * 0.5, secs * 0.6).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	if on_land.is_valid():
		tw.tween_callback(on_land)
	tw.tween_method(tip, PI * 0.5, PI * 0.43, secs * 0.18).set_ease(Tween.EASE_OUT)
	tw.tween_method(tip, PI * 0.43, PI * 0.5, secs * 0.22).set_ease(Tween.EASE_IN)
	await tw.finished


## Lifted off the table altogether.
func lift_off(secs: float) -> void:
	busy = true
	var tw := create_tween()
	tw.tween_property(self, "position", position + Vector3(0, 9, 5), secs).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	await tw.finished
	visible = false


# ---------------------------------------------------------------- small parts

static func _shadow_disc() -> ArrayMesh:
	if not _shadow_mesh:
		var v := PackedVector3Array()
		var c := PackedColorArray()
		for i in 10:
			v.append_array([Vector3.ZERO, _rim(i), _rim(i + 1)])
			c.append_array([Color(0.02, 0.02, 0.05, 0.75), Color(0.02, 0.02, 0.05, 0.0), Color(0.02, 0.02, 0.05, 0.0)])
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_COLOR] = c
		_shadow_mesh = ArrayMesh.new()
		_shadow_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		_shadow_paint = ShaderMaterial.new()
		_shadow_paint.shader = load("res://shaders/overlay.gdshader")
	return _shadow_mesh


static func _rim(i: int) -> Vector3:
	return Vector3(cos(TAU * i / 10), 0, sin(TAU * i / 10)) * 0.82


static func _wound_bead() -> ArrayMesh:
	if not _bead:
		var k := MeshKit.new(8)
		k.ball(Vector3(0, 0.07, 0), 0.1, Color(1.5, 0.12, 0.1), Sculptor.ENAMEL, Vector3.ONE, 6, 0.8)
		k.ball(Vector3(0.14, 0.05, 0.05), 0.07, Color(1.3, 0.1, 0.1), Sculptor.ENAMEL, Vector3.ONE, 5, 0.8)
		_bead = k.mesh()
	return _bead
