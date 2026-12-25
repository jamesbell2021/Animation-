class_name CameraRig
extends Node3D
## Someone leaning over a table. Looks at a point on the board from a bearing, a height and
## a distance, and eases towards wherever it has been told to look.

var camera := Camera3D.new()
var bounds := Rect2(0, 0, 39, 28)
var viewport_aspect := 1.78:
	set(v):
		# The lens covers the same angle across the short side of the window, whichever that is.
		viewport_aspect = v
		camera.keep_aspect = Camera3D.KEEP_HEIGHT if v >= 1.0 else Camera3D.KEEP_WIDTH

var target := Vector3(18, 0, 13)
var yaw := 0.0
var pitch := 0.85
var distance := 34.0

var _at := Vector3(18, 0, 13)
var _yaw := 0.0
var _pitch := 0.85
var _distance := 34.0
var _shake := 0.0


func _init() -> void:
	camera.fov = 36
	camera.near = 0.4
	camera.far = 420   # to the far corner of the room (view/den.gd)
	add_child(camera)


func _ready() -> void:
	snap()


func snap() -> void:
	_at = target
	_yaw = yaw
	_pitch = pitch
	_distance = distance
	_place()


func fit() -> void:
	target = Vector3(bounds.get_center().x, 0, bounds.get_center().y + 0.5)
	pitch = 0.95
	if viewport_aspect < 1.0:
		# A tall window looks along the board from its end.
		yaw = PI / 2 + roundf((yaw - PI / 2) / PI) * PI
		distance = 50.0
		return
	yaw = roundf(yaw / (PI / 3)) * PI / 3
	# Far enough back for the long side, however wide the window is.
	distance = maxf(41.0, 74.0 / viewport_aspect)


## Leaning in over one side's figures.
func lean_in(at: Vector3) -> void:
	fit()
	pitch = 0.8
	distance = 27.0
	look(at)


## Down at the level of the figures, the way you check whether an archer can see.
func eye_level(at: Vector3) -> void:
	target = at
	pitch = 0.17
	distance = 9.0


func look(at: Vector3, closest := 0.0) -> void:
	target = Vector3(at.x, 0, at.z)
	_clamp()
	if closest > 0 and distance > closest:
		distance = closest


func pan(screen: Vector2) -> void:
	# In world units per screen height, so the table sticks to the finger.
	var scale_ := _distance * tan(deg_to_rad(camera.fov * 0.5)) * 2.0 / minf(viewport_aspect, 1.0)
	var right := Vector3(cos(_yaw), 0, -sin(_yaw))
	var back := Vector3(sin(_yaw), 0, cos(_yaw))
	target -= right * screen.x * scale_ + back * screen.y * scale_ / maxf(0.45, sin(_pitch))
	_clamp()


func orbit(by: Vector2) -> void:
	yaw -= by.x
	pitch = clampf(pitch + by.y, 0.14, 1.5)


func turn(steps: int) -> void:
	yaw = (roundf(yaw / (PI / 6)) + steps) * PI / 6


func zoom(factor: float) -> void:
	distance = clampf(distance * factor, 6.0, 75.0)


func shake(amount: float) -> void:
	_shake = maxf(_shake, amount)


func _clamp() -> void:
	target.x = clampf(target.x, bounds.position.x - 3, bounds.end.x + 3)
	target.z = clampf(target.z, bounds.position.y - 3, bounds.end.y + 3)


func _process(delta: float) -> void:
	var k := 1.0 - exp(-delta * 7.0)
	_at = _at.lerp(target, k)
	_yaw = lerpf(_yaw, yaw, k)
	_pitch = lerpf(_pitch, pitch, k)
	_distance = lerpf(_distance, distance, k)
	_shake = maxf(0.0, _shake - delta * 1.8)
	_place()


func _place() -> void:
	var dir := Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), cos(_yaw) * cos(_pitch))
	var focus := _at + Vector3(0, 0.6, 0)
	camera.position = focus + dir * _distance
	if camera.is_inside_tree():
		camera.look_at(focus, Vector3.UP if _pitch < 1.52 else -Vector3(sin(_yaw), 0, cos(_yaw)))
	if _shake > 0:
		var a := _shake * _shake * _distance * 0.02
		camera.h_offset = randf_range(-a, a)
		camera.v_offset = randf_range(-a, a)
	else:
		camera.h_offset = 0
		camera.v_offset = 0


## True if a point is comfortably inside the picture.
func sees(p: Vector3, margin := 0.14) -> bool:
	if camera.is_position_behind(p):
		return false
	var size := camera.get_viewport().get_visible_rect().size
	var s := camera.unproject_position(p) / size
	return s.x > margin and s.x < 1.0 - margin and s.y > margin and s.y < 1.0 - margin * 1.6
