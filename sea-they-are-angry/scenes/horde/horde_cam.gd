class_name HordeCam
extends Node
## The fast game's cameras: one for each person playing on this machine, each following
## its own keeper from above and a little south, leading toward where they aim.
##
## One person (alone, or on the LAN with a screen each): the whole window. Two: the
## window split down the middle, a half each, always (no joining and parting), each
## half a SubViewport on the same world.

const OFFSET := Vector3(0.0, 23.0, 13.5)
const FOV := 40.0
const LEAD := 3.2
const FOLLOW := 7.0
## Split, each half is narrow: stand further back so as much ground shows.
const SPLIT_PULL := 1.22

var cams: Array[Camera3D] = []
var targets: Array = []
var _focus: Array[Vector3] = []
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

func _exit_tree() -> void:
	if split():
		get_viewport().disable_3d = false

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

func _process(delta: float) -> void:
	for i in cams.size():
		if i >= targets.size() or not is_instance_valid(targets[i]):
			continue
		var f: Fighter = targets[i]
		var want := f.global_position
		if not f.down:
			var lead := f.aim * LEAD
			if f.point != Vector3.INF:
				var to := f.point - f.global_position
				to.y = 0.0
				lead = to.limit_length(9.0) * 0.36
			want += lead
		_focus[i] = _focus[i].lerp(want, 1.0 - exp(-delta * FOLLOW))
		var off := OFFSET
		var cam := cams[i]
		if split():
			off *= SPLIT_PULL
		cam.position = _focus[i] + off
		var roll := cam.rotation.z
		cam.look_at(_focus[i] + Vector3(0.0, 0.8, 0.0), Vector3.UP)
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
