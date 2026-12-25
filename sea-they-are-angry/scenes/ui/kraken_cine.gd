class_name KrakenCine
extends CanvasLayer
## The kraken's two set pieces, staged the way a creature feature stages its monster:
## the camera down at a man's height in a boat off the shore, a long lens, the thing filling the
## frame from below while the lightning shows it, and the picture held on it.
##
##   KrakenCine.rise(main, kraken)          as it comes up off the holm
##   KrakenCine.death(main, kraken, story)  as it goes down by the light
##
## StoryRock calls each once. The rise holds the world still (the tree is paused, as it
## is for the diary's pages; only the kraken and the weather move) for the six seconds
## it takes to come up, with the diary's own line under it, then gives the keepers
## back their view as it turns on the camp; any key ends it sooner. The death does not
## stop anything: it watches it go down and holds until StoryRock's last look at the
## clearing sky takes over. Neither plays headless.

const BAR := 0.115
const PALE := Color(0.92, 0.94, 0.96)

var main: Node
var kraken: Node3D
var story: Node
var dying := false
var _t := 0.0
var _cam: Camera3D
var _was_cam: Camera3D
var _bars: Array[ColorRect] = []
var _flash: ColorRect
var _line: Label
var _flashes: Array = []
var _cues: Array = []
var _flash_a := 0.0
var _shown_a := 0.0
var _lit := false
var _done := false
var _paused_here := false
var _kraken_mode := Node.PROCESS_MODE_INHERIT
var _director_mode := Node.PROCESS_MODE_INHERIT
var _hud_was := true
var _from := Vector3.ZERO
var _rng := RandomNumberGenerator.new()

static func rise(p_main: Node, p_kraken: Node3D) -> KrakenCine:
	return _make(p_main, p_kraken, null, false)

static func death(p_main: Node, p_kraken: Node3D, p_story: Node) -> KrakenCine:
	return _make(p_main, p_kraken, p_story, true)

static func _make(p_main: Node, p_kraken: Node3D, p_story: Node, p_dying: bool) -> KrakenCine:
	if DisplayServer.get_name() == "headless" or p_main == null or not is_instance_valid(p_kraken) or Net.online():
		return null
	var c := KrakenCine.new()
	c.main = p_main
	c.kraken = p_kraken
	c.story = p_story
	c.dying = p_dying
	p_main.add_child(c)
	return c

func _ready() -> void:
	layer = 35
	add_to_group("hush")
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 1944
	_build()
	_was_cam = get_viewport().get_camera_3d()
	var director = main.get("director")
	if director != null:
		_director_mode = director.process_mode
		director.process_mode = Node.PROCESS_MODE_DISABLED
		var ov = director.get("_overlay")
		if ov is CanvasItem:
			ov.visible = false
	var hud = main.get("hud")
	if hud != null:
		_hud_was = hud.visible
		hud.visible = false
	# Where the camera stands: off the south shore, as low over the water as a man in a
	# boat, a little to one side, the land it is coming for between it and the lens.
	# (The shore itself is all huts and wire: there is no clear sight of it from there.)
	var kp := kraken.global_position
	var at := Vector2(kp.x, kp.z) + (Vector2(-9.0, 33.0) if not dying else Vector2(-5.5, 25.0))
	_from = Vector3(at.x, maxf(Terrain.height_at(at.x, at.y), Terrain.SEA_LEVEL) + 1.5, at.y)
	_cam = Camera3D.new()
	_cam.fov = 40.0
	_cam.far = 320.0
	main.add_child(_cam)
	_cam.process_mode = Node.PROCESS_MODE_ALWAYS
	_cam.current = true
	if dying:
		_flashes = [[0.05, 1.0], [0.3, 0.6], [3.4, 0.5]]
		_cues = [[0.3, "thunder", -4.0], [3.7, "thunder", -10.0], [6.4, "sting_rise", -6.0]]
	else:
		# The world holds its breath; the kraken does not.
		_kraken_mode = kraken.process_mode
		kraken.process_mode = Node.PROCESS_MODE_ALWAYS
		if not get_tree().paused:
			get_tree().paused = true
			_paused_here = true
		_flashes = [[1.7, 1.0], [1.95, 0.7], [4.5, 0.9], [4.7, 0.5]]
		_cues = [[0.2, "sting_deep", -2.0], [2.0, "thunder", -3.0], [4.8, "thunder", -5.0]]
		_line.text = "\"It came up on the ninth night, the size of the holm.\""
		if kraken.has_signal("phase_changed"):
			kraken.connect("phase_changed", _on_phase)
	_frame(0.0)

func _build() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_flash = ColorRect.new()
	_flash.color = Color(0.86, 0.92, 1.0, 0.0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_flash)
	for i in 2:
		var b := ColorRect.new()
		b.color = Color(0.0, 0.0, 0.0, 1.0)
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(b)
		_bars.append(b)
	_line = Label.new()
	_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var f := Fonts.logbook()
	if f != null:
		_line.add_theme_font_override("font", f)
	_line.add_theme_color_override("font_color", PALE)
	root.add_child(_line)

func _on_phase(p: String) -> void:
	# It has turned on the camp: hold on the roar a moment, then back to the keepers.
	if p != "rise" and not _done:
		_t = maxf(_t, 99.0)
		get_tree().create_timer(1.1, true, false, true).timeout.connect(_end)

func _input(event: InputEvent) -> void:
	if _done or dying or _t < 0.6 or not event.is_pressed() or event is InputEventMouseMotion or event is InputEventJoypadMotion:
		return
	if event is InputEventKey and event.echo:
		return
	get_viewport().set_input_as_handled()
	_end()

func _process(delta: float) -> void:
	if _done:
		return
	if not is_instance_valid(kraken):
		_end()
		return
	_t += delta
	_frame(delta)
	if dying:
		# StoryRock's last look takes over when it is ready; if it never does, let go.
		if story != null and story.get("_cine") != null:
			_hand_over()
		elif _t > 18.0:
			_end()
	elif _t > 9.5 and _t < 99.0:
		_end()

func _frame(delta: float) -> void:
	var size := Vector2(get_viewport().get_visible_rect().size)
	var u := size.y / 900.0
	var t := _t if _t < 99.0 else 7.0
	# The bars close in.
	var bar := BAR * size.y * smoothstep(0.0, 0.6, _t)
	_bars[0].position = Vector2.ZERO
	_bars[0].size = Vector2(size.x, bar)
	_bars[1].position = Vector2(0.0, size.y - bar)
	_bars[1].size = Vector2(size.x, bar)
	_flash.position = Vector2.ZERO
	_flash.size = size
	# Lightning: it lights the sky and the thing itself, and only a little of it is in the eye.
	# (Reduced flashing, in Settings: a soft swell of it.)
	var calm := Settings.calm_lights
	_flash_a = maxf(0.0, _flash_a - delta * (1.6 if calm else 3.4))
	while not _flashes.is_empty() and t >= float(_flashes[0][0]):
		_flash_a = float(_flashes.pop_front()[1]) * (0.35 if calm else 1.0)
	_shown_a = move_toward(_shown_a, _flash_a, delta * 1.4) if calm else _flash_a
	_flash.color.a = _shown_a * 0.10
	_light_it(_shown_a)
	while not _cues.is_empty() and t >= float(_cues[0][0]):
		var c: Array = _cues.pop_front()
		Audio.sfx(String(c[1]), Vector3.INF, float(c[2]), 0.02)
	# The diary's line, in the lower bar.
	_line.add_theme_font_size_override("font_size", maxi(8, roundi(24.0 * u)))
	_line.size = _line.get_minimum_size()
	_line.position = Vector2((size.x - _line.size.x) * 0.5, size.y - bar * 0.5 - _line.size.y * 0.5)
	var n := clampi(int((t - 1.0) * 30.0), 0, _line.text.length())
	_line.visible_characters = -1 if n >= _line.text.length() else n
	# The camera: a slow push toward it, looking up as it comes up (or down after it as
	# it goes), the ground trembling under the tripod.
	if _cam == null or not is_instance_valid(_cam):
		return
	var kp := kraken.global_position
	var body = kraken.get("body")
	var risen := float(body.get("risen")) if body != null and body.get("risen") != null else (0.0 if dying else 1.0)
	var k := smoothstep(0.0, 1.0, clampf(t / 8.0, 0.0, 1.0))
	var toward := (Vector3(kp.x, _from.y, kp.z) - _from).normalized()
	var tremble := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), 0.0) * (0.03 + 0.05 * _flash_a)
	_cam.global_position = _from + toward * 4.5 * k + tremble
	var look_y := lerpf(1.5, 8.5, smoothstep(0.35, 1.0, risen)) if not dying else lerpf(2.0, 9.0, smoothstep(0.0, 1.0, risen))
	_cam.look_at(Vector3(kp.x, kp.y + look_y, kp.z), Vector3.UP)
	_cam.fov = lerpf(46.0, 40.0, k)

# The sky's own light on it, from over the camera's shoulder.
func _light_it(k: float) -> void:
	var air = main.get("atmosphere") if is_instance_valid(main) else null
	var w = air.get("weather") if air != null else null
	if w == null or not is_instance_valid(kraken) or (k <= 0.0 and not _lit):
		return
	_lit = k > 0.0
	var on := kraken.global_position + Vector3(0.0, 5.0, 0.0)
	w.flash_on(k, on + (_from - on).normalized() * 30.0 + Vector3(-14.0, 26.0, 0.0), on)

# Back to the keepers.
func _end() -> void:
	if _done:
		return
	_done = true
	_restore()
	if _cam != null and is_instance_valid(_cam):
		_cam.queue_free()
	if _was_cam != null and is_instance_valid(_was_cam):
		_was_cam.current = true
	var director = main.get("director") if is_instance_valid(main) else null
	if director != null:
		director.process_mode = _director_mode
	var hud = main.get("hud") if is_instance_valid(main) else null
	if hud != null:
		hud.visible = _hud_was
	_close()

# The last look at the sky is StoryRock's: leave its camera and its bare screen be.
func _hand_over() -> void:
	if _done:
		return
	_done = true
	_restore()
	if _cam != null and is_instance_valid(_cam):
		_cam.queue_free()
	_close()

func _restore() -> void:
	_light_it(0.0)
	if is_instance_valid(kraken) and not dying:
		kraken.process_mode = _kraken_mode
	if _paused_here and get_tree() != null:
		get_tree().paused = false
		_paused_here = false

func _close() -> void:
	var tw := create_tween().set_parallel(true)
	for b in _bars:
		tw.tween_property(b, "size:y", 0.0, 0.5)
	tw.tween_property(_bars[1], "position:y", float(get_viewport().get_visible_rect().size.y), 0.5)
	tw.tween_property(_line, "modulate:a", 0.0, 0.3)
	tw.tween_property(_flash, "color:a", 0.0, 0.3)
	tw.chain().tween_callback(queue_free)

func _exit_tree() -> void:
	if not _done:
		_restore()
