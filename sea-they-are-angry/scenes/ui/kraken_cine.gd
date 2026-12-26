class_name KrakenCine
extends CanvasLayer
## The kraken's two set pieces, staged the way a creature feature stages its monster: a few
## shots, cut on the lightning, and what's in them held back till the last.
##
##   KrakenCine.rise(main, kraken)          as it comes up off the holm: the searchlights on
##       empty water; its back, from out at sea, coming up between you and the camp's lights;
##       through the wire; and then to its face, and it opens its eyes
##   KrakenCine.death(main, kraken, story)  as it goes down by the light: the tower and the
##       beam in its eyes; then from behind it, till there's only the tower left standing
##
## StoryRock calls each once. The rise holds the world still (the tree is paused, as it
## is for the diary's pages; only the kraken and the weather move) for the six seconds
## it takes to come up, with the diary's own line under it, then gives the keepers
## back their view as it turns on the camp; any key ends it sooner. The death does not
## stop anything: it watches it go down and holds until StoryRock's last look at the
## clearing sky takes over. Neither plays headless.

const BAR := 0.115
const PALE := Color(0.92, 0.94, 0.96)
## When they cut to the next shot (s): on a flash.
const RISE_CUT := 1.7
const RISE_CUT2 := 4.4
const RISE_CUT3 := 5.7
## The camp's lamps, behind the lens when it's face to face: enough to see it by. They light
## nothing but the kraken (on a render layer of its own for as long as this lasts).
const ITS_LAYER := 1 << 10
const LAMPLIGHT := 5.0
## How long it's held on the roar once it has turned on the camp (seconds): its arms stay
## clear of the lens that long and more.
const HOLD := 2.0
const DEATH_CUT := 3.5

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
var _glow: OmniLight3D
# It has turned on the camp: a moment more, and back to the keepers.
var _going := false
## It's dying where it should be, at the light.
var _by_light := false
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
	names(main, false)
	var kp := kraken.global_position
	_by_light = dying and Vector2(kp.x, kp.z).distance_to(Kraken.LIGHT_AT) < 7.0
	# (If it dies somewhere else, one long shot from the south of it, as low over the water as
	# a man in a boat.)
	var at := Vector2(kp.x, kp.z) + Vector2(-5.5, 25.0)
	_from = Vector3(at.x, maxf(Terrain.height_at(at.x, at.y), Terrain.SEA_LEVEL) + 1.5, at.y)
	_cam = Camera3D.new()
	_cam.fov = 40.0
	_cam.far = 600.0
	# (No rings round anybody's feet.)
	_cam.cull_mask &= ~CharacterRig.marks_bit(0)
	main.add_child(_cam)
	_cam.process_mode = Node.PROCESS_MODE_ALWAYS
	_cam.current = true
	if dying:
		_flashes = [[0.05, 1.0], [0.3, 0.6], [DEATH_CUT - 0.05, 1.0], [DEATH_CUT + 0.2, 0.5]]
		_cues = [[0.3, "thunder", -4.0], [DEATH_CUT + 0.3, "thunder", -6.0], [6.4, "sting_rise", -6.0]]
		var lamp = _lamp()
		if lamp != null:
			lamp.mode = Lamp.Mode.FOCUSED
			lamp._apply_mode()
	else:
		# The world holds its breath; the kraken does not.
		_kraken_mode = kraken.process_mode
		kraken.process_mode = Node.PROCESS_MODE_ALWAYS
		if not get_tree().paused:
			get_tree().paused = true
			_paused_here = true
		_flashes = [[RISE_CUT - 0.05, 1.0], [RISE_CUT + 0.25, 0.7], [RISE_CUT2 - 0.05, 0.6], [RISE_CUT3 - 0.05, 1.0], [RISE_CUT3 + 0.2, 0.5]]
		_cues = [[0.2, "sting_deep", -2.0], [RISE_CUT + 0.2, "thunder", -3.0], [RISE_CUT3 + 0.1, "thunder", -4.0]]
		kraken.body.open_eyes(RISE_CUT3 + 0.05, 0.4)
		_glow = OmniLight3D.new()
		_glow.light_color = Color(1.0, 0.8, 0.55)
		_glow.omni_range = 18.0
		_glow.light_energy = 0.0
		_glow.light_cull_mask = ITS_LAYER
		_glow.process_mode = Node.PROCESS_MODE_ALWAYS
		main.add_child(_glow)
		_glow.global_position = kp + Vector3(-10.8, 4.2, -1.6)
		_its_layer(true)
		_line.text = "\"It came up on the ninth night, the size of the holm.\"   November 1944"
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
	if p != "rise" and not _done and not _going:
		_going = true
		get_tree().create_timer(HOLD, true, false, true).timeout.connect(_end)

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
	elif _t > 9.5 and not _going:
		_end()

func _frame(delta: float) -> void:
	var size := Vector2(get_viewport().get_visible_rect().size)
	var u := size.y / 900.0
	var t := _t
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
	var tremble := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), 0.0) * (0.02 + 0.05 * _flash_a)
	var at: Vector3
	var on: Vector3
	var lens: float
	if dying and _by_light:
		_hold_lamp(delta, kp)
		if t < DEATH_CUT:
			# The tower, the beam in its eyes, and all its arms going.
			var k := t / 4.6
			at = Vector3(-5.0, 13.5, 19.0).lerp(Vector3(-2.0, 12.6, 15.5), k)
			on = Vector3(7.0, 10.6, 0.0).lerp(Vector3(9.0, 10.0, -1.0), k)
			lens = 45.0
		else:
			# From behind it, over the sound: it goes down, and the light's left standing.
			var k := smoothstep(0.0, 1.0, clampf((t - DEATH_CUT) / 7.0, 0.0, 1.0))
			at = Vector3(34.5, 5.4, -6.4).lerp(Vector3(32.0, 5.0, -5.4), k)
			on = Vector3(14.0, 5.6, -2.0).lerp(Vector3(12.0, 6.4, -1.6), k)
			lens = lerpf(50.0, 46.0, k)
	elif dying:
		var k := smoothstep(0.0, 1.0, clampf(t / 8.0, 0.0, 1.0))
		at = _from + (Vector3(kp.x, _from.y, kp.z) - _from).normalized() * 4.5 * k
		on = kp + Vector3(0.0, lerpf(2.0, 9.0, smoothstep(0.0, 1.0, risen)), 0.0)
		lens = lerpf(46.0, 40.0, k)
	elif t < RISE_CUT:
		# Under the guard tower, down by the water: its light out over nothing.
		_turn_lights(delta, kp + Vector3(3.0 * sin(t * 1.4 - 1.6), 0.0, 4.0 - 2.0 * t), 2.5)
		var k := t / RISE_CUT
		at = kp + Vector3(-6.8, 1.5, 18.6).lerp(Vector3(-7.0, 1.4, 17.6), k)
		on = kp + Vector3(-1.4, 4.9, 0.0)
		lens = 48.0
	else:
		_turn_lights(delta, kp + Vector3(0.0, lerpf(0.0, 4.6, smoothstep(0.1, 0.9, risen)), 0.0), 5.0)
		if t < RISE_CUT2:
			# From out at sea: the holm and all its lights, and its back coming up between.
			var k := (t - RISE_CUT) / (RISE_CUT2 - RISE_CUT)
			at = kp + Vector3(16.6, 4.7, 8.6).lerp(Vector3(14.8, 4.4, 7.7), k)
			on = kp + Vector3(-5.8, 3.6, -0.9).lerp(Vector3(-5.2, 4.2, -0.7), k)
			lens = 48.0
		elif t < RISE_CUT3:
			# From inside the wire, under the camp's lamps.
			var k := (t - RISE_CUT2) / (RISE_CUT3 - RISE_CUT2)
			at = kp + Vector3(-12.0, 3.0, 4.85).lerp(Vector3(-11.7, 2.95, 4.7), k)
			on = kp + Vector3(0.0, 4.35, 0.0)
			lens = 50.0
		else:
			# And from as near as its arms leave room for: it's looking at you.
			var k := clampf((t - RISE_CUT3) / 2.4, 0.0, 1.0)
			at = kp + Vector3(-8.8, 3.05, -1.0).lerp(Vector3(-8.3, 3.0, -0.8), k)
			on = kp + Vector3(0.0, lerpf(4.8, 5.3, k), 0.0)
			lens = lerpf(57.0, 52.0, k)
			_glow.light_energy = LAMPLIGHT
	_cam.global_position = at + tremble
	_cam.look_at(on, Vector3.UP)
	_cam.fov = lens

func _lamp() -> Lamp:
	var tower = main.get("lighthouse") if is_instance_valid(main) else null
	var lamp = tower.get("lamp") if tower != null else null
	return lamp if lamp is Lamp and lamp.is_lit() and not lamp.is_smothered() else null

# The searchlights near enough to reach it, turned out over the water: on nothing, and then
# on what comes up through it.
func _turn_lights(delta: float, on: Vector3, sharp: float) -> void:
	for sl: Searchlight in get_tree().get_nodes_in_group("searchlights"):
		if sl.global_position.distance_to(on) < Searchlight.MAX_RANGE - 6.0:
			sl.look_to(on, delta, sharp)

func _its_layer(on: bool) -> void:
	for m: MeshInstance3D in kraken.find_children("*", "MeshInstance3D", true, false):
		m.layers = m.layers | ITS_LAYER if on else m.layers & ~ITS_LAYER

# If the lamp's burning it's held on it to the end: in its eyes, and then on the water
# where it was. (Nobody else is turning it: the run's over the moment it starts to die.)
func _hold_lamp(delta: float, kp: Vector3) -> void:
	var lamp := _lamp()
	if lamp == null:
		return
	var eyes: Array = kraken.body.eye_points()
	var to := kp
	if not eyes.is_empty():
		to = Vector3.ZERO
		for e: Vector3 in eyes:
			to += e / float(eyes.size())
	to.y = maxf(to.y, Terrain.SEA_LEVEL)
	var d := to - lamp.global_position
	var k := 1.0 - exp(-7.0 * delta)
	lamp.yaw = lerp_angle(lamp.yaw, atan2(-d.x, -d.z), k)
	lamp.set_tilt(lerpf(lamp.tilt_deg, -rad_to_deg(atan2(-d.y, Vector2(d.x, d.z).length())), k))
	lamp._pivot.rotation.y = lamp.yaw

## The names over people's heads: off for a set piece (and on again).
static func names(p_main: Node, on: bool) -> void:
	for l: Label3D in p_main.find_children("*", "Label3D", true, false):
		# (Not what's painted on a wall.)
		if not l.no_depth_test:
			continue
		if on and l.has_meta("layers_was"):
			l.layers = l.get_meta("layers_was")
			l.remove_meta("layers_was")
		elif not on and not l.has_meta("layers_was"):
			l.set_meta("layers_was", l.layers)
			l.layers = 0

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
	if is_instance_valid(main):
		names(main, true)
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

# The last look at the sky is StoryRock's: leave its camera and its bare screen be (and
# nobody's name over their head).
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
	if _glow != null and is_instance_valid(_glow):
		_glow.queue_free()
		if is_instance_valid(kraken):
			_its_layer(false)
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
