class_name HordeCam
extends Node
## The fast game's cameras: one for each person playing on this machine, each following
## its own keeper from above and a little south, leading toward where they aim.
##
## One person (alone, or on the LAN with a screen each): the whole window. Two: the
## window split down the middle, a half each, always (no joining and parting), each
## half a SubViewport on the same world.

const OFFSET := Vector3(0.0, 17.0, 10.0)
const FOV := 42.0
const LEAD := 3.2
const FOLLOW := 7.0
## Split, each half is narrow: stand further back so as much ground shows.
const SPLIT_PULL := 1.22

## Third person: how far behind and above the keeper's shoulder, and how fast it turns.
const BACK := 4.4
const UP := 2.25
const SIDE := 0.7
const THIRD_FOV := 62.0
const MOUSE_TURN := 0.0032
const STICK_TURN := 3.0
const PITCH_MIN := -0.32
const PITCH_MAX := 0.5

var cams: Array[Camera3D] = []
var targets: Array = []
## Each seat's view: false from overhead, true from behind the keeper's shoulder (V, or
## a click of the right stick, goes from one to the other).
var third: Array[bool] = []
var yaw: Array[float] = []
var pitch: Array[float] = []
var _blend: Array[float] = []
## Third person's own easing: where the camera's hung (it trails the keeper a little), how
## far out it stands (in quickly when a wall comes between, out again slowly), and how
## much it opens up as they run.
var _hang: Array[Vector3] = []
var _dist: Array[float] = []
var _open: Array[float] = []
var _attr: Array[CameraAttributesPractical] = []
var _focus: Array[Vector3] = []
var _glance: Array[Vector3] = []
var _glance_t: Array[float] = []
var _containers: Array[SubViewportContainer] = []
var _subs: Array[SubViewport] = []
var _line: ColorRect
var _layer: CanvasLayer

func setup(n: int) -> void:
	name = "HordeCam"
	if n < 2:
		var main := Camera3D.new()
		main.fov = FOV
		main.far = 220.0
		add_child(main)
		main.current = true
		cams.append(main)
		_focus.append(Vector3.ZERO)
	else:
		# Two halves, each its own viewport on the same world; the window itself draws no
		# 3D of its own (it would be drawn and then covered).
		var root := get_viewport()
		root.disable_3d = true
		_layer = CanvasLayer.new()
		_layer.layer = -1
		add_child(_layer)
		for i in 2:
			var cont := SubViewportContainer.new()
			cont.stretch = true
			cont.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_layer.add_child(cont)
			var sub := SubViewport.new()
			sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			sub.msaa_3d = root.msaa_3d
			sub.screen_space_aa = root.screen_space_aa
			sub.scaling_3d_mode = root.scaling_3d_mode
			sub.scaling_3d_scale = root.scaling_3d_scale
			sub.positional_shadow_atlas_size = root.positional_shadow_atlas_size
			sub.audio_listener_enable_3d = i == 0
			sub.add_to_group("game_views")
			cont.add_child(sub)
			var cam := Camera3D.new()
			cam.fov = FOV
			cam.far = 220.0
			sub.add_child(cam)
			cam.current = true
			cams.append(cam)
			_focus.append(Vector3.ZERO)
			_containers.append(cont)
			_subs.append(sub)
		_line = ColorRect.new()
		_line.color = Color(0.02, 0.02, 0.03)
		_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_layer.add_child(_line)
		_layout()
		root.size_changed.connect(_layout)
	Feel.use_cameras(cams)
	for i in cams.size():
		third.append(false)
		_glance.append(Vector3.ZERO)
		_glance_t.append(0.0)
		yaw.append(0.0)
		pitch.append(0.12)
		_blend.append(0.0)
		_hang.append(Vector3.INF)
		_dist.append(1.0)
		_open.append(0.0)
		# The far end of the street goes soft in third person (High graphics only).
		var at := CameraAttributesPractical.new()
		at.dof_blur_far_distance = 24.0
		at.dof_blur_far_transition = 26.0
		at.dof_blur_amount = 0.045
		cams[i].attributes = at
		_attr.append(at)

func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if split():
		get_viewport().disable_3d = false

## Go from overhead to third person or back, for a seat.
func toggle(seat: int) -> void:
	if seat >= third.size():
		return
	third[seat] = not third[seat]
	if third[seat] and seat < targets.size() and is_instance_valid(targets[seat]):
		var a: Vector3 = targets[seat].aim
		yaw[seat] = atan2(-a.x, -a.z)

## Look a little way along `dir` for a moment (a kick that sends something over the quay).
func glance(seat: int, dir: Vector3, metres: float = 6.0, seconds: float = 1.6) -> void:
	if seat >= 0 and seat < _glance.size():
		_glance[seat] = Vector3(dir.x, 0.0, dir.z).normalized() * metres
		_glance_t[seat] = seconds

## The way a seat's third-person view looks, flat.
func forward(seat: int) -> Vector3:
	return Vector3(-sin(yaw[seat]), 0.0, -cos(yaw[seat]))

## How far ahead a seat in third person is pointing (looking down brings it nearer).
func reach(seat: int) -> float:
	return lerpf(22.0, 4.0, clampf((pitch[seat] - PITCH_MIN) / (PITCH_MAX - PITCH_MIN), 0.0, 1.0))

## The mouse belongs to the view (hidden, turning it) while a keyboard seat is in third
## person and nothing on screen needs a pointer.
func capture(on: bool) -> void:
	var want := Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != want:
		Input.mouse_mode = want

func _input(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		for i in third.size():
			if third[i] and not HordeInput.on_pad(i):
				yaw[i] = wrapf(yaw[i] - ev.relative.x * MOUSE_TURN, -PI, PI)
				pitch[i] = clampf(pitch[i] + ev.relative.y * MOUSE_TURN * 0.7, PITCH_MIN, PITCH_MAX)

## A pad's right stick turns the view (HordeGame passes it each frame).
func turn(seat: int, stick: Vector2, delta: float) -> void:
	if seat < third.size() and third[seat]:
		yaw[seat] = wrapf(yaw[seat] - stick.x * STICK_TURN * delta, -PI, PI)
		pitch[seat] = clampf(pitch[seat] + stick.y * STICK_TURN * 0.5 * delta, PITCH_MIN, PITCH_MAX)

func split() -> bool:
	return cams.size() > 1

func _layout() -> void:
	if _containers.is_empty():
		return
	var size := get_viewport().get_visible_rect().size
	for i in 2:
		_containers[i].position = Vector2(size.x * 0.5 * float(i), 0.0)
		_containers[i].size = Vector2(size.x * 0.5, size.y)
	_line.position = Vector2(size.x * 0.5 - 1.5, 0.0)
	_line.size = Vector2(3.0, size.y)

## The part of the window a seat's view takes.
func rect(seat: int) -> Rect2:
	var size := get_viewport().get_visible_rect().size
	if not split():
		return Rect2(Vector2.ZERO, size)
	return Rect2(Vector2(size.x * 0.5 * float(seat), 0.0), Vector2(size.x * 0.5, size.y))

func snap_to(seat: int, p: Vector3) -> void:
	if seat < _focus.size():
		_focus[seat] = p

var _sheen := -1.0

func _process(delta: float) -> void:
	var low := 0.0
	for b in _blend:
		low = maxf(low, b)
	if not is_equal_approx(low, _sheen):
		_sheen = low
		for l in get_tree().get_nodes_in_group("street_lamps"):
			l.set_sheen(low)
	for i in cams.size():
		if i >= targets.size() or not is_instance_valid(targets[i]):
			continue
		var f: Fighter = targets[i]
		var cam := cams[i]
		var roll := cam.rotation.z
		_blend[i] = move_toward(_blend[i], 1.0 if third[i] else 0.0, delta * 3.5)
		# From overhead.
		var want := f.global_position
		if not f.down and not third[i]:
			var lead := f.aim * LEAD
			if f.point != Vector3.INF:
				var to := f.point - f.global_position
				to.y = 0.0
				lead = to.limit_length(9.0) * 0.36
			want += lead
		# Something's going into the sea: look that way long enough to see it go in.
		if _glance_t[i] > 0.0:
			_glance_t[i] -= delta
			want += _glance[i]
		_focus[i] = _focus[i].lerp(want, 1.0 - exp(-delta * FOLLOW))
		var off := OFFSET * (SPLIT_PULL if split() else 1.0)
		var over_pos := _focus[i] + off
		var over_look := _focus[i] + Vector3(0.0, 0.8, 0.0)
		_attr[i].dof_blur_far_enabled = _blend[i] > 0.6 and Settings.quality >= 2
		# Their own name and ring are in the way from behind.
		if not split():
			f.show_marks(_blend[i] < 0.5)
		if _blend[i] <= 0.0:
			_hang[i] = Vector3.INF
			cam.fov = FOV
			cam.position = over_pos
			cam.look_at(over_look, Vector3.UP)
			cam.rotation.z = roll
			continue
		# From behind the shoulder: back along the view, up, and a little to the right;
		# pulled in if a wall is in the way.
		var fwd := forward(i)
		var right := Vector3(-fwd.z, 0.0, fwd.x)
		if _hang[i] == Vector3.INF or _hang[i].distance_to(f.global_position) > 4.0:
			_hang[i] = f.global_position
		_hang[i] = _hang[i].lerp(f.global_position, 1.0 - exp(-delta * 13.0))
		var stand := _hang[i]
		var head := f.global_position + Vector3(0.0, 1.5, 0.0) + right * SIDE * 0.5
		var back := BACK * cos(pitch[i])
		var third_pos := stand - fwd * back + right * SIDE + Vector3(0.0, UP + BACK * sin(pitch[i]) * 0.9, 0.0)
		# A wall in the way: feel for it with a ball, not a thread, so the camera never
		# clips a corner; come in at once, and ease back out when it's clear.
		var space := cam.get_world_3d().direct_space_state
		var ball := SphereShape3D.new()
		ball.radius = 0.28
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = ball
		q.collision_mask = 4 | 1
		q.transform = Transform3D(Basis.IDENTITY, head)
		q.motion = third_pos - head
		var clear_to: float = space.cast_motion(q)[0]
		if clear_to < _dist[i]:
			_dist[i] = lerpf(_dist[i], clear_to, 1.0 - exp(-delta * 30.0))
		else:
			_dist[i] = move_toward(_dist[i], clear_to, delta * 1.6)
		third_pos = head.lerp(third_pos, maxf(_dist[i], 0.12))
		var third_look := stand + fwd * 7.0 + right * SIDE * 0.35 + Vector3(0.0, 1.3 - 5.0 * sin(pitch[i]), 0.0)
		var run := clampf(Vector2(f.velocity.x, f.velocity.z).length() / Fighter.SPEED, 0.0, 1.6)
		_open[i] = lerpf(_open[i], run, 1.0 - exp(-delta * 4.0))
		var k := _blend[i] * _blend[i] * (3.0 - 2.0 * _blend[i])
		cam.fov = lerpf(FOV, THIRD_FOV + 5.0 * _open[i], k)
		cam.position = over_pos.lerp(third_pos, k)
		cam.look_at(over_look.lerp(third_look, k), Vector3.UP)
		cam.rotation.z = roll

## Where the mouse meets the ground at height `y`, through a seat's view (INF if nowhere).
func mouse_ground(seat: int, y: float) -> Vector3:
	if seat >= cams.size():
		return Vector3.INF
	var cam := cams[seat]
	var mp := get_viewport().get_mouse_position()
	if split():
		var r := rect(seat)
		mp = (mp - r.position) / r.size * Vector2(_subs[seat].size)
	var from := cam.project_ray_origin(mp)
	var dir := cam.project_ray_normal(mp)
	if absf(dir.y) < 0.0001:
		return Vector3.INF
	var t := (y - from.y) / dir.y
	if t <= 0.0:
		return Vector3.INF
	return from + dir * t

## A point in the world, as a place in the window (for a seat's view).
func to_screen(seat: int, p: Vector3) -> Vector2:
	if seat >= cams.size():
		return Vector2.ZERO
	var cam := cams[seat]
	var q := cam.unproject_position(p)
	if split():
		var r := rect(seat)
		q = q / Vector2(_subs[seat].size) * r.size + r.position
	return q
