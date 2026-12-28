class_name HordeCam
extends Node
## The fast game's cameras: one for each person playing on this machine, each following
## its own keeper from above and a little south, leading toward where they aim.
##
## One person (alone, or on the LAN with a screen each): the whole window. Two: the
## window split down the middle, a half each, always (no joining and parting), each
## half a SubViewport on the same world.

const OFFSET := Vector3(0.0, 15.4, 9.1)
## Up among the houses it looks down steeper: from the usual slant the row in front hides
## half the street behind it, and whoever's in it.
const OFFSET_STEEP := Vector3(0.0, 17.5, 4.2)
const FOV := 42.0
const LEAD := 3.2
## On the quay it looks a little out to sea: it's from there that everything comes.
const SEAWARD := 2.7
const FOLLOW := 7.0
## Split, each half is narrow: stand further back so as much ground shows.
const SPLIT_PULL := 1.22

var cams: Array[Camera3D] = []
var targets: Array = []
## Each seat's view: overhead, over the keeper's shoulder or through their eyes (V, or a
## click of the right stick, goes round them).
var views: Array[EyeView] = []
var _attr: Array[CameraAttributesPractical] = []
var _focus: Array[Vector3] = []
var _glance: Array[Vector3] = []
var _glance_t: Array[float] = []
var _steep: Array[float] = []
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
			sub.use_debanding = root.use_debanding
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
		var v := EyeView.new()
		v.seat = i
		views.append(v)
		_glance.append(Vector3.ZERO)
		_glance_t.append(0.0)
		_steep.append(0.0)
		# The far end of the street goes soft in third person (High graphics only).
		var at := CameraAttributesPractical.new()
		at.dof_blur_far_distance = 24.0
		at.dof_blur_far_transition = 26.0
		at.dof_blur_amount = 0.045
		cams[i].attributes = at
		_attr.append(at)

func _exit_tree() -> void:
	for v in views:
		v.let_go()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if split():
		get_viewport().disable_3d = false

## On to a seat's next view; returns its name.
func toggle(seat: int) -> String:
	if seat >= views.size():
		return ""
	var aim := Vector3.ZERO
	if seat < targets.size() and is_instance_valid(targets[seat]):
		aim = targets[seat].aim
	views[seat].next(aim)
	return EyeView.NAMES[views[seat].mode]

## Whether a seat's looking along the ground (third or first person) and not down on it.
func looking(seat: int) -> bool:
	return seat < views.size() and views[seat].looking()

## Look a little way along `dir` for a moment (a kick that sends something over the quay).
func glance(seat: int, dir: Vector3, metres: float = 6.0, seconds: float = 1.6) -> void:
	if seat >= 0 and seat < _glance.size():
		_glance[seat] = Vector3(dir.x, 0.0, dir.z).normalized() * metres
		_glance_t[seat] = seconds

## The way a seat's view looks, flat.
func forward(seat: int) -> Vector3:
	return views[seat].forward()

## How far ahead a seat looking along the ground is pointing.
func reach(seat: int) -> float:
	return views[seat].reach()

var has_mouse := false

## The mouse belongs to the view (hidden, turning it) while a keyboard seat is looking
## along the ground and nothing on screen needs a pointer.
func capture(on: bool) -> void:
	has_mouse = on
	var want := Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != want:
		Input.mouse_mode = want

func _input(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		for i in views.size():
			if views[i].looking() and not HordeInput.on_pad(i):
				views[i].mouse(ev.relative)

## A pad's right stick turns the view (HordeGame passes it each frame).
func turn(seat: int, stick: Vector2, delta: float) -> void:
	if looking(seat):
		views[seat].stick(stick, delta)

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
		_focus[seat] = p + _seaward(p)
		_steep[seat] = among(p)

static func _seaward(p: Vector3) -> Vector3:
	return Vector3(0.0, 0.0, SEAWARD * smoothstep(-8.0, -2.0, p.z) * smoothstep(12.0, 7.0, p.z))

## How far in among the houses a place is, for the overhead view: 0 on the quay and in
## front of the kirk, 1 in the closes and the back street.
static func among(p: Vector3) -> float:
	return smoothstep(-1.5, -5.5, p.z) * smoothstep(-25.0, -21.0, p.z)

var _sheen := -1.0

func _process(delta: float) -> void:
	var low := 0.0
	for v in views:
		low = maxf(low, v.blend)
	if not is_equal_approx(low, _sheen):
		_sheen = low
		FX.seen_along(low)
		for l in get_tree().get_nodes_in_group("street_lamps"):
			l.set_sheen(low)
	for i in cams.size():
		if i >= targets.size() or not is_instance_valid(targets[i]):
			continue
		var f: Fighter = targets[i]
		var cam := cams[i]
		var roll := cam.rotation.z
		var v := views[i]
		# From overhead.
		var want := f.global_position + _seaward(f.global_position)
		if not f.down and not v.looking():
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
		_steep[i] = lerpf(_steep[i], among(f.global_position), 1.0 - exp(-delta * 3.0))
		var off := OFFSET.lerp(OFFSET_STEEP, _steep[i]) * (SPLIT_PULL if split() else 1.0)
		var over_pos := _focus[i] + off
		var over_look := _focus[i] + Vector3(0.0, 0.8, 0.0)
		_attr[i].dof_blur_far_enabled = v.blend > 0.6 and Settings.quality >= 2
		v.place(cam, f, f.rig, f.velocity, over_pos, over_look, FOV, delta, not f.down, f.tuck())
		cam.rotation.z += roll
		# (Their own name and ring are in the way from behind: the mask leaves them out.)
		cam.cull_mask = v.mask()
		f.eyes = v if v.inside() else null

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
