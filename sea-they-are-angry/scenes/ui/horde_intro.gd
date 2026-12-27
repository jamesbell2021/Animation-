class_name HordeIntro
extends CanvasLayer
## Hold the Town's opening: thirteen seconds, drawn as the keeper's log draws (the live
## town through shaders/sketch_live.gdshader), in three pictures.
##
##   1. From off the pier: the fog on the quay, and the street lamps coming on one
##      after another, west to east.
##   2. The kirk: candlelight in the open doors, the doors swung to and barred.
##   3. Up and back over the keepers to where the fight is watched from, the colour
##      soaking in through the paper as it goes, and the name: Hold the Town.
##
## HordeGame calls HordeIntro.play(self) at the end of its _ready and nothing else: the
## opening holds the first wave off (it keeps phase_t at FIRST_BREATH), stills the
## keepers (it stands in as the game's `pilot`), hides the HUD, and hands all of it back
## when it ends or is skipped (any key, click or button). It does not play at all when
## HordeGame.quick is set, on a LAN (the machines must start together), headless, with a
## bot at the controls, or a second time in one sitting (Again goes straight to the
## fight). Two on one machine see the third picture only: the split screen's cameras are
## the game's own.

const LENGTH := 13.0
## Where each picture begins.
const KIRK_AT := 4.7
const RISE_AT := 8.5
## The colour soaks in over this stretch.
const SOAK_FROM := 9.6
const SOAK_TO := 11.8
const SLAM_AT := 6.5
const PENCIL := Color(0.16, 0.16, 0.19)
const PALE := Color(0.92, 0.94, 0.96)
## The page itself, rubbed clean round the words where they cross the drawing.
const PAGE := Color(0.87, 0.81, 0.65, 0.78)
const GOLD := Color(1.0, 0.8, 0.45)
const SHADER := "res://shaders/sketch_live.gdshader"

## Played once a sitting.
static var seen := false

var game: Node
var _t := 0.0
var _cam: Camera3D
var _own_cam := false
var _mat: ShaderMaterial
var _shade: ColorRect
var _under: TextureRect
var _line: Label
var _title: Label
var _sub: Label
var _hint: Label
var _lines: Array = []
var _line_i := -1
var _line_t := 0.0
var _typed := 0
var _cues: Array = []
var _lamps: Array = []
var _lamps_lit := 0
var _planks: Array = []
var _rest: Array = []
var _glow := 0.25
var _doors_shut := false
var _jolt := 0.0
var _done := false
var _stood_in := false
var _rng := RandomNumberGenerator.new()

## Play the opening over `g` (a HordeGame just built), or do nothing and return null.
static func play(g: Node) -> HordeIntro:
	if seen or g == null or HordeGame.quick or HordeNet.online() or DisplayServer.get_name() == "headless":
		return null
	if (g.pilot as Callable).is_valid() or g.cam == null or g.seats.is_empty():
		return null
	seen = true
	var intro := HordeIntro.new()
	intro.game = g
	g.add_child(intro)
	return intro

func _ready() -> void:
	layer = 6
	_rng.seed = 1798
	_own_cam = game.seats.size() < 2
	_t = 0.0 if _own_cam else RISE_AT
	_build()
	# The fight waits; the keepers stand; the screen is the picture's.
	game.pilot = _stand
	_stood_in = true
	if game.hordehud != null:
		game.hordehud.visible = false
	if _own_cam:
		_cam = Camera3D.new()
		_cam.fov = 42.0
		_cam.far = 220.0
		game.add_child(_cam)
		_cam.current = true
		_stage()
	_cues = [[0.25, "foghorn", -9.0], [1.0, "fog_roll", -5.0], [KIRK_AT - 0.25, "page_turn", -6.0], [KIRK_AT + 0.2, "kirk_bell", -9.0],
		[SLAM_AT, "door_slam", -1.0], [RISE_AT - 0.25, "page_turn", -6.0], [RISE_AT + 0.3, "night_sting", -3.0], [SOAK_FROM, "sting_rise", -8.0]]
	_lines = [[0.7, "Kirkhaven. The fog is on the quay."], [KIRK_AT + 0.5, "Seven people. The kirk will keep them, if they can get to it."], [RISE_AT + 0.4, "Three keepers, and the harbour light."]]
	Audio.music("harbour_night", 2.0)
	_frame(0.0)

# The keepers' controls while the opening plays: none.
func _stand(_g: Node, _f: Node) -> Dictionary:
	return HordeInput.blank()

func _build() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	var paper := ColorRect.new()
	paper.set_anchors_preset(Control.PRESET_FULL_RECT)
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(SHADER):
		_mat = ShaderMaterial.new()
		_mat.shader = load(SHADER)
		paper.material = _mat
	else:
		paper.color = Color(0.0, 0.0, 0.0, 0.0)
	root.add_child(paper)
	# The dark the name stands on, so the shops' signs don't read through it.
	var fall := Gradient.new()
	fall.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
	fall.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	fall.colors = PackedColorArray([Color(0.01, 0.02, 0.04, 0.86), Color(0.01, 0.02, 0.04, 0.62), Color(0.01, 0.02, 0.04, 0.0)])
	var pool := GradientTexture2D.new()
	pool.gradient = fall
	pool.fill = GradientTexture2D.FILL_RADIAL
	pool.fill_from = Vector2(0.5, 0.5)
	pool.fill_to = Vector2(1.0, 0.5)
	pool.width = 256
	pool.height = 256
	_under = TextureRect.new()
	_under.texture = pool
	_under.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_under.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_under.modulate.a = 0.0
	root.add_child(_under)
	_line = _label(root, Fonts.logbook(), 30, PENCIL)
	_line.add_theme_constant_override("outline_size", 14)
	_title = _label(root, Fonts.title(), 120, GOLD)
	_title.text = "Hold the Town"
	_title.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	_title.add_theme_constant_override("outline_size", 14)
	_title.modulate.a = 0.0
	_sub = _label(root, Fonts.logbook(), 26, PALE)
	_sub.text = "Keep the seven out of the sea."
	_sub.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	_sub.add_theme_constant_override("outline_size", 6)
	_sub.modulate.a = 0.0
	_hint = _label(root, Fonts.logbook(), 16, Color(0.86, 0.80, 0.68, 0.55))
	_hint.text = "Any key to skip"
	_shade = ColorRect.new()
	_shade.color = Color(0.0, 0.0, 0.0, 1.0)
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_shade)

func _label(parent: Node, font: Font, size: int, color: Color) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if font != null:
		l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l

# The town as the opening finds it: the lamps out, the kirk doors standing open with
# the candles showing. (Everything here is asked for, not assumed: the town is built
# elsewhere and may change.)
func _stage() -> void:
	var lamps = game.get("lamps")
	if lamps is Array:
		for l in lamps:
			if l != null and "on" in l:
				_lamps.append(l)
				l.on = false
		_lamps.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.x < b.global_position.x)
	var kirk = game.get("kirk")
	if kirk != null:
		var planks = kirk.get("_planks")
		var rest = kirk.get("_rest")
		if planks is Array and rest is Array and planks.size() == rest.size() and planks.size() >= 2:
			_planks = planks
			_rest = rest
			_swing(1.0)
		if kirk.has_method("set_glow"):
			_glow = float(kirk.get("glow")) if kirk.get("glow") != null else 0.25
			kirk.set_glow(1.0, 0.1)

# The kirk's two leaves, `open` of the way open (1) or shut (0): each plank turned about
# its leaf's hinge from where it hangs.
func _swing(open: float) -> void:
	if _planks.is_empty():
		return
	var lo := INF
	var hi := -INF
	for r: Transform3D in _rest:
		lo = minf(lo, r.origin.x)
		hi = maxf(hi, r.origin.x)
	var half := (hi - lo) / float(maxi(1, _rest.size() - 1)) * 0.5
	var mid := (lo + hi) * 0.5
	for i in _planks.size():
		var plank = _planks[i]
		if not is_instance_valid(plank):
			continue
		var r: Transform3D = _rest[i]
		var left := r.origin.x < mid
		var hinge := Vector3(lo - half if left else hi + half, r.origin.y, r.origin.z)
		var turn := Basis(Vector3.UP, (-1.25 if left else 1.25) * open)
		plank.transform = Transform3D(turn * r.basis, hinge + turn * (r.origin - hinge))

func _input(event: InputEvent) -> void:
	if _done or event is InputEventMouseMotion or event is InputEventJoypadMotion:
		return
	if event is InputEventKey and event.echo:
		return
	if event.is_pressed() and _t > (0.4 if _own_cam else RISE_AT + 0.4):
		get_viewport().set_input_as_handled()
		_end()

func _physics_process(_delta: float) -> void:
	if _done or not is_instance_valid(game):
		return
	# The tide waits on the opening.
	game.phase_t = HordeGame.FIRST_BREATH
	game.time = 0.0

func _process(delta: float) -> void:
	if _done:
		return
	_t += delta
	_jolt = maxf(0.0, _jolt - delta * 2.5)
	while not _cues.is_empty() and _t >= float(_cues[0][0]):
		var c: Array = _cues.pop_front()
		if _own_cam or float(c[0]) >= RISE_AT - 0.3:
			Audio.sfx(String(c[1]), Vector3.INF, float(c[2]), 0.02)
	_frame(delta)
	if _t >= LENGTH:
		_end()

# The opening as it stands `_t` seconds in.
func _frame(delta: float) -> void:
	var soak := smoothstep(SOAK_FROM, SOAK_TO, _t)
	if _mat != null:
		_mat.set_shader_parameter("amount", 1.0 - soak)
		_mat.set_shader_parameter("boil", floorf(_t * 6.0))
		# The kirk's wall is lit by its own lamp: read it lower, or it is all bare paper.
		_mat.set_shader_parameter("gain", 3.2 if _t < KIRK_AT else (1.5 if _t < RISE_AT else 2.6))
		_mat.set_shader_parameter("lamp_flicker", 1.0 + 0.022 * sin(_t * 9.1) * sin(_t * 2.3))
	# Up out of the dark; a page's shadow across each change of picture; out at the end.
	var dark := 1.0 - smoothstep(0.0, 0.8, _t - (0.0 if _own_cam else RISE_AT))
	if _own_cam:
		dark = maxf(dark, 1.0 - smoothstep(0.0, 0.28, absf(_t - KIRK_AT)))
		dark = maxf(dark, 1.0 - smoothstep(0.0, 0.28, absf(_t - RISE_AT)))
	_shade.color.a = dark
	# The lamps, west to east.
	if _own_cam and _lamps_lit < _lamps.size() and _t >= 1.0 + 0.28 * float(_lamps_lit):
		var l = _lamps[_lamps_lit]
		if is_instance_valid(l):
			l.on = true
		_lamps_lit += 1
		Audio.sfx("lamp_on", Vector3.INF, -15.0, 0.06)
	# The doors: to, and the bar dropped.
	if not _planks.is_empty() and not _doors_shut:
		var shut := smoothstep(SLAM_AT - 0.75, SLAM_AT, _t)
		_swing(1.0 - shut * shut)
		if _t >= SLAM_AT:
			_doors_shut = true
			_jolt = 1.0
			var kirk = game.get("kirk")
			if kirk != null and kirk.has_method("set_glow"):
				kirk.set_glow(_glow, 0.25)
	_camera()
	_words(delta, soak)
	_layout()
	# The name.
	var name_a := smoothstep(SOAK_FROM + 0.3, SOAK_FROM + 1.3, _t) * (1.0 - smoothstep(LENGTH - 0.8, LENGTH - 0.1, _t))
	_title.modulate.a = name_a
	_under.modulate.a = name_a
	_title.scale = Vector2.ONE * (1.0 + 0.04 * smoothstep(SOAK_FROM, LENGTH, _t))
	_sub.modulate.a = smoothstep(SOAK_FROM + 1.2, SOAK_FROM + 2.0, _t) * (1.0 - smoothstep(LENGTH - 0.8, LENGTH - 0.1, _t))
	_hint.modulate.a = 1.0 - soak

# Everything in its place for the screen there is (drawn for one 900 high).
func _layout() -> void:
	var size := Vector2(get_viewport().get_visible_rect().size)
	var u := size.y / 900.0
	_line.add_theme_font_size_override("font_size", maxi(8, roundi(30.0 * u)))
	_title.add_theme_font_size_override("font_size", maxi(12, roundi(150.0 * u)))
	_sub.add_theme_font_size_override("font_size", maxi(8, roundi(26.0 * u)))
	_hint.add_theme_font_size_override("font_size", maxi(6, roundi(16.0 * u)))
	for l: Label in [_line, _title, _sub, _hint]:
		l.size = l.get_minimum_size()
	_line.position = Vector2(170.0 * u, size.y - 150.0 * u)
	if _mat != null:
		# (Room for the whole of this picture's line, before a word of it's typed.)
		var said: String = _lines[0 if _t < KIRK_AT else (1 if _t < RISE_AT else 2)][1]
		var font := _line.get_theme_font("font")
		var wide := font.get_string_size(said, HORIZONTAL_ALIGNMENT_LEFT, -1, 30)
		_mat.set_shader_parameter("words", Vector4(170.0, 900.0 - 150.0, wide.x, wide.y))
	_title.pivot_offset = _title.size * 0.5
	_title.position = Vector2((size.x - _title.size.x) * 0.5, size.y * 0.40 - _title.size.y * 0.5)
	_sub.position = Vector2((size.x - _sub.size.x) * 0.5, _title.position.y + _title.size.y + 4.0 * u)
	_hint.position = size - _hint.size - Vector2(46.0, 26.0) * u
	_under.size = Vector2(_title.size.x * 1.55, _title.size.y * 3.4)
	_under.position = Vector2(size.x * 0.5, _title.position.y + _title.size.y * 0.72) - _under.size * 0.5

# The log's line under the picture, typed in.
func _words(delta: float, soak: float) -> void:
	if _line_i + 1 < _lines.size() and _t >= float(_lines[_line_i + 1][0]):
		_line_i += 1
		_line.text = String(_lines[_line_i][1])
		_line_t = 0.0
		_typed = 0
	if _line_i < 0:
		_line.visible_characters = 0
		return
	_line_t += delta
	var n := clampi(int(_line_t * 30.0), 0, _line.text.length())
	if n > _typed:
		_typed = n
		if n % 2 == 1:
			Audio.sfx("type_key", Vector3.INF, -19.0, 0.1)
	_line.visible_characters = -1 if n >= _line.text.length() else n
	# (Pencil on the paper, the drawing rubbed out round it; pale with a dark edge, which reads
	# on either, from when it turns.)
	var turned := smoothstep(0.18, 0.34, soak)
	_line.add_theme_color_override("font_color", PENCIL.lerp(PALE, turned))
	_line.add_theme_color_override("font_outline_color", PAGE.lerp(Color(0.0, 0.0, 0.0, 0.85), turned))
	var edge := roundi(lerpf(14.0, 6.0, turned))
	if _line.get_theme_constant("outline_size") != edge:
		_line.add_theme_constant_override("outline_size", edge)
	_line.modulate.a = 1.0 - smoothstep(SOAK_TO - 0.4, SOAK_TO + 0.6, _t)
	# Gone for the turn of the page.
	if _own_cam:
		_line.modulate.a *= smoothstep(0.0, 0.3, absf(_t - KIRK_AT)) * smoothstep(0.0, 0.3, absf(_t - RISE_AT))

func _camera() -> void:
	if _cam == null:
		return
	var from: Vector3
	var to: Vector3
	var look_a: Vector3
	var look_b: Vector3
	var k: float
	var shake := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), 0.0) * _jolt * 0.07
	if _t < KIRK_AT:
		# Off the pier's west side, low over the water, the quay and its lamps ahead.
		k = _t / KIRK_AT
		from = Vector3(-13.0, 2.2, 31.0)
		to = Vector3(-10.5, 2.9, 24.5)
		look_a = Vector3(-2.0, 3.5, 4.0)
		look_b = Vector3(0.0, 4.0, 2.0)
		_cam.fov = 46.0
	elif _t < RISE_AT:
		# The kirk yard: the doors, from a little to one side.
		k = (_t - KIRK_AT) / (RISE_AT - KIRK_AT)
		var door := _door()
		from = door + Vector3(2.0, 1.75, 3.3)
		to = door + Vector3(1.1, 1.7, 2.5)
		look_a = door + Vector3(0.0, 1.6, 0.0)
		look_b = door + Vector3(0.0, 1.7, 0.0)
		_cam.fov = 62.0
	else:
		# Up from behind the keepers to where the game watches from.
		var gc: Camera3D = game.cam.cams[0] if not game.cam.cams.is_empty() else null
		if gc == null:
			return
		k = smoothstep(0.0, 1.0, clampf((_t - RISE_AT) / (LENGTH - RISE_AT - 0.3), 0.0, 1.0))
		# The game's own view from far back along its line of sight (the whole town under
		# it), coming down that line to where the game's camera stands.
		var end := gc.global_transform
		_cam.global_transform = Transform3D(end.basis, end.origin + end.basis.z * 30.0 * (1.0 - k) + Vector3(-9.0, 0.0, 0.0) * (1.0 - k))
		_cam.fov = gc.fov
		return
	k = k * k * (3.0 - 2.0 * k) * 0.5 + k * 0.5
	_cam.global_position = from.lerp(to, k) + shake
	_cam.look_at(look_a.lerp(look_b, k), Vector3.UP)

func _door() -> Vector3:
	var kirk = game.get("kirk")
	if kirk != null and kirk.has_method("door_point"):
		return kirk.door_point() - Vector3(0.0, 0.0, 1.2)
	return Vector3(0.0, 1.0, -24.0)

# Hand the town back as the fight expects it: every lamp lit, the doors hung where they
# hang, the game's own camera, the HUD, the keepers' controls, a full first breath.
func _end() -> void:
	if _done:
		return
	_done = true
	if is_instance_valid(game):
		for l in _lamps:
			if is_instance_valid(l):
				l.on = true
		if not _planks.is_empty():
			_swing(0.0)
		var kirk = game.get("kirk")
		if not _doors_shut and kirk != null and kirk.has_method("set_glow"):
			kirk.set_glow(_glow, 0.25)
		if _stood_in:
			game.pilot = Callable()
		game.phase_t = HordeGame.FIRST_BREATH
		game.time = 0.0
		if game.cam != null and not game.cam.cams.is_empty() and _own_cam:
			game.cam.cams[0].current = true
		if game.hordehud != null:
			game.hordehud.visible = true
	if _cam != null:
		_cam.queue_free()
	if _mat != null:
		_mat.set_shader_parameter("amount", 0.0)
	var tw := create_tween()
	tw.tween_property(self, "offset", Vector2.ZERO, 0.01)
	for l: Control in [_line, _title, _sub, _hint, _under]:
		tw.parallel().tween_property(l, "modulate:a", 0.0, 0.35)
	tw.parallel().tween_property(_shade, "color:a", 0.0, 0.2)
	tw.tween_callback(queue_free)

func _exit_tree() -> void:
	# Freed some other way (the scene changed under it): leave nothing held.
	if not _done and is_instance_valid(game) and _stood_in:
		game.pilot = Callable()
