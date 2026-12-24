class_name HordeEnd
extends Control
## How Hold the Town ends, played over the town itself rather than said in a box.
##
## Held: the camera lets go of the keepers and climbs to look down the street to the
## pier as first light comes up, the fog thins, the kirk bell rings and the street lamps
## go off for the day; the log's hand writes the tally in the corner.
## Lost: the camera goes to the kirk. If the doors gave they come down; the street
## lamps go out one after another from the quay up, the fog closes in, and last the
## candles in the kirk windows.
##
## HordeHud.finish(won) calls HordeEnd.play(game, hud_root, won) and keeps what it
## returns as its end card (so the HUD's blocking() is as before). The words and the
## buttons (Again, Title) are always there; the staging is left out headless, and the
## camera work when two share a screen (its cameras are the game's own).

const GOLD := Color(1.0, 0.8, 0.45)
const PALE := Color(0.92, 0.94, 0.96)
const DIM := Color(0.70, 0.75, 0.80)
const ASH := Color(0.80, 0.78, 0.76)
const COUNTS := ["no", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "all twelve"]
## When the buttons come (a key before then brings everything at once).
const BUTTONS_AT := 7.0
const DIM_SHADER := """
shader_type canvas_item;
// Dusk in the corner the words stand in, and nothing over the rest of the picture.
uniform float a = 0.0;
void fragment() {
	vec2 d = (UV - vec2(0.0, 1.0)) / vec2(0.95, 1.0);
	float k = exp(-dot(d, d) * 1.7);
	COLOR = vec4(0.01, 0.015, 0.03, clamp(k * 1.25 + 0.1, 0.0, 0.93) * a);
}
"""

var game: Node
var won := false
var _t := 0.0
var _dim_mat: ShaderMaterial
var _head: Label
var _lines: Array[Label] = []
var _line_at: Array[float] = []
var _typed: Array[int] = []
var _tally: Label
var _tally_from := 0.0
var _kills := 0
var _row: HBoxContainer
var _note: Label
var _first: Button
var _shown := false
var _cam: Camera3D
var _cam_from := Transform3D.IDENTITY
var _cam_to := Transform3D.IDENTITY
var _cam_time := 7.0
var _cues: Array = []
var _lamps: Array = []
var _lamp_from := 1.0
var _lamp_every := 0.4
var _lamps_out := 0
var _planks: Array = []
var _fall_at := -1.0
var _stage := false

## Build the ending under the HUD's `root` and start it. Null if it could not be made
## (the HUD then falls back on its plain card).
static func play(g: Node, root: Control, p_won: bool) -> Control:
	if g == null or root == null:
		return null
	var e := HordeEnd.new()
	e.game = g
	e.won = p_won
	root.add_child(e)
	return e

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	_stage = DisplayServer.get_name() != "headless"
	_build()
	# The rest of the HUD bows out.
	var tw := create_tween().set_parallel(true)
	for c in get_parent().get_children():
		if c != self and c is CanvasItem:
			tw.tween_property(c, "modulate:a", 0.0, 0.8)
			tw.tween_callback(c.hide).set_delay(0.85)
	if _stage:
		_set_stage()
	else:
		_t = BUTTONS_AT
	_frame(0.0)

# ---- the words ----

func _build() -> void:
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = DIM_SHADER
	_dim_mat = ShaderMaterial.new()
	_dim_mat.shader = sh
	dim.material = _dim_mat
	add_child(dim)
	var doors: bool = float(game.kirk_hp) <= 0.0
	_head = _label(Fonts.title(), GOLD if won else ASH)
	_head.text = "Kirkhaven held" if won else ("The kirk doors gave" if doors else "The keepers fell")
	_kills = int(game.swarm.kills) if game.swarm != null else 0
	var mins := int(game.time) / 60
	var clock := "%d:%02d" % [mins, int(game.time) % 60]
	var texts: Array[String] = []
	if won:
		texts.append("First light. The tide took them back.")
	elif doors:
		texts.append("The lamps went out one after another.")
	else:
		texts.append("Nobody was left to keep the doors.")
	texts.append("")  # the tally's line
	if won:
		texts.append("%s waves  ·  %s  ·  best run of %d  ·  score %d" % [_cap(COUNTS[clampi(int(game.wave), 0, 12)]), clock, int(game.best_combo), int(game.score)])
	else:
		texts.append("Wave %d of %d  ·  %s  ·  best run of %d  ·  score %d" % [int(game.wave), HordeGame.WAVES, clock, int(game.best_combo), int(game.score)])
	if game.fighters.size() > 1:
		var parts: Array[String] = []
		for f in game.fighters:
			parts.append("%s %d" % [HordeNet.name_of(f.slot) if HordeNet.online() else Players.NAMES[f.slot % 4], f.kills])
		texts.append("   ".join(parts))
	var at := 2.6
	for i in texts.size():
		var l := _label(Fonts.logbook(), PALE if i < 2 else DIM)
		l.text = texts[i]
		_lines.append(l)
		_line_at.append(at)
		_typed.append(0)
		if i == 1:
			_tally = l
			_tally_from = at
			at += 1.7
		else:
			at += 0.35 + float(texts[i].length()) / 34.0
	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", 34)
	_row.modulate.a = 0.0
	add_child(_row)
	if not HordeNet.is_client():
		_first = _button("Again", game.again)
	var title_b := _button("Title", game.to_title)
	if _first == null:
		_first = title_b
		_note = _label(Fonts.logbook(), DIM)
		_note.text = "The host can start another."
		_note.modulate.a = 0.0

func _cap(t: String) -> String:
	return t.substr(0, 1).to_upper() + t.substr(1)

func _label(font: Font, color: Color) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if font != null:
		l.add_theme_font_override("font", font)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	l.add_theme_constant_override("outline_size", 8)
	add_child(l)
	return l

func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.flat = true
	Fonts.use_title(b)
	b.add_theme_color_override("font_color", PALE)
	b.add_theme_color_override("font_focus_color", GOLD)
	b.add_theme_color_override("font_hover_color", GOLD)
	b.disabled = true
	b.pressed.connect(func() -> void:
		Audio.sfx("ui_accept", Vector3.INF, -2.0, 0.0)
		cb.call())
	_row.add_child(b)
	return b

# ---- the staging ----

func _set_stage() -> void:
	var lamps = game.get("lamps")
	if lamps is Array:
		for l in lamps:
			if l != null and "on" in l:
				_lamps.append(l)
	var kirk = game.get("kirk")
	var door := Vector3(0.0, 4.5, -25.0)
	if kirk != null and kirk.has_method("door_point"):
		door = kirk.door_point() - Vector3(0.0, 0.0, 1.2)
	var gc: Camera3D = null
	if game.cam != null and game.seats.size() < 2 and not game.cam.cams.is_empty():
		gc = game.cam.cams[0]
	if won:
		Audio.music("chapter_end", 2.0)
		_cues = [[1.0, "kirk_bell", -6.0], [2.7, "kirk_bell", -7.0], [3.6, "gull_call", -14.0], [4.4, "kirk_bell", -8.0], [6.2, "gull_laugh", -16.0]]
		# West to east, off for the day.
		_lamps.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.x < b.global_position.x)
		_lamp_from = 4.2
		_lamp_every = 0.3
		_dawn()
		_cam_to = Transform3D(Basis.IDENTITY, Vector3(-7.0, 15.0, -19.0)).looking_at(Vector3(0.0, 3.0, 20.0), Vector3.UP)
		_cam_time = 8.0
	else:
		Audio.music("game_over", 2.0)
		_cues = [[1.4, "fog_roll", -6.0], [3.2, "whisper", -10.0], [5.6, "sting_deep", -5.0]]
		# From the quay up to the kirk: nearest the sea first.
		_lamps.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.z > b.global_position.z)
		_lamp_from = 1.0
		_lamp_every = 0.42
		if float(game.kirk_hp) <= 0.0 and kirk != null:
			var planks = kirk.get("_planks")
			if planks is Array:
				_planks = planks
				_fall_at = 0.5
		_night_closes(kirk)
		_cam_to = Transform3D(Basis.IDENTITY, door + Vector3(2.6, 5.2, 9.5)).looking_at(door + Vector3(0.0, 1.2, 0.0), Vector3.UP)
		_cam_time = 6.5
	if gc != null:
		_cam = Camera3D.new()
		_cam.far = 240.0
		_cam.fov = gc.fov
		game.add_child(_cam)
		_cam_from = gc.global_transform
		_cam.global_transform = _cam_from
		_cam.current = true

# First light over the town (the town's own dawn, asked for by name: it is built elsewhere).
func _dawn() -> void:
	if game.has_method("_apply_lighting"):
		game.call("_apply_lighting", Cycle.Phase.DAWN, 7.0)
	var atmosphere = game.get("atmosphere")
	if atmosphere != null and atmosphere.has_method("apply"):
		atmosphere.apply(Cycle.Phase.DAWN, 7.0)
	var env = game.get("_env")
	if env is Environment:
		var tw := create_tween().set_parallel(true)
		tw.tween_property(env, "fog_density", env.fog_density * 0.25, 7.0).set_delay(7.1)
		tw.tween_property(env, "volumetric_fog_density", env.volumetric_fog_density * 0.25, 7.0).set_delay(7.1)

# The fog shuts down on the town, and the kirk's candles go.
func _night_closes(kirk) -> void:
	var env = game.get("_env")
	if env is Environment:
		var tw := create_tween().set_parallel(true)
		tw.tween_property(env, "fog_density", maxf(env.fog_density * 5.0, 0.03), 7.0)
		tw.tween_property(env, "volumetric_fog_density", maxf(env.volumetric_fog_density * 4.0, 0.04), 7.0)
		tw.tween_property(env, "ambient_light_energy", env.ambient_light_energy * 0.45, 7.0)
	if kirk != null and kirk.has_method("set_glow"):
		get_tree().create_timer(5.6).timeout.connect(func() -> void:
			if is_instance_valid(kirk):
				kirk.set_glow(0.0, 1.6))

# The doors down: each plank let go, to fall inward and lie where it lands.
func _fell_doors() -> void:
	Audio.sfx("door_slam", Vector3.INF, -2.0, 0.08)
	Audio.sfx("glass", Vector3.INF, -14.0, 0.1)
	var rng := RandomNumberGenerator.new()
	rng.seed = 44
	for plank in _planks:
		if not is_instance_valid(plank):
			continue
		var p: Node3D = plank
		var tw := create_tween().set_parallel(true)
		var d := rng.randf_range(0.0, 0.25)
		var lie := p.position + Vector3(rng.randf_range(-0.3, 0.3), -p.position.y + 0.12, -rng.randf_range(0.9, 1.7))
		tw.tween_property(p, "position", lie, 0.55).set_delay(d).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_property(p, "rotation", Vector3(-PI * 0.5 + rng.randf_range(-0.1, 0.1), rng.randf_range(-0.5, 0.5), rng.randf_range(-0.2, 0.2)), 0.55).set_delay(d).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

# ---- the frame ----

func _process(delta: float) -> void:
	_t += delta
	_frame(delta)

func _frame(_delta: float) -> void:
	var size := Vector2(get_viewport().get_visible_rect().size)
	var u := size.y / 900.0
	_dim_mat.set_shader_parameter("a", smoothstep(0.6, 2.6, _t))
	# The words, bottom left: the head, then the log's lines under it.
	var left := 96.0 * u
	var y := size.y - (150.0 + 40.0 * float(_lines.size())) * u - 96.0 * u
	_head.add_theme_font_size_override("font_size", maxi(12, roundi(84.0 * u)))
	_head.size = _head.get_minimum_size()
	_head.position = Vector2(left, y + (1.0 - smoothstep(1.2, 2.4, _t)) * 14.0 * u)
	_head.modulate.a = smoothstep(1.2, 2.4, _t)
	y += _head.size.y + 6.0 * u
	for i in _lines.size():
		var l := _lines[i]
		l.add_theme_font_size_override("font_size", maxi(8, roundi((27.0 if i < 2 else 22.0) * u)))
		var since := _t - _line_at[i]
		if l == _tally:
			# The count, run up as it is told off.
			var k := clampf(since / 1.4, 0.0, 1.0)
			var n := roundi(float(_kills) * (1.0 - pow(1.0 - k, 2.0)))
			l.text = "%d sent back to the sea." % n
			l.visible_characters = -1 if since >= 0.0 else 0
			if since >= 0.0 and n != _typed[i]:
				_typed[i] = n
				if Engine.get_process_frames() % 3 == 0 and _stage:
					Audio.sfx("tally", Vector3.INF, -14.0, 0.15)
		else:
			var n := clampi(int(since * 34.0), 0, l.text.length())
			if n > _typed[i]:
				_typed[i] = n
				if n % 2 == 1 and _stage:
					Audio.sfx("type_key", Vector3.INF, -19.0, 0.1)
			l.visible_characters = -1 if n >= l.text.length() else n
		l.size = l.get_minimum_size()
		l.position = Vector2(left + 4.0 * u, y)
		y += 40.0 * u if i < 2 else 34.0 * u
	# The buttons.
	for b: Button in _row.get_children():
		b.add_theme_font_size_override("font_size", maxi(10, roundi(34.0 * u)))
	_row.size = _row.get_minimum_size()
	_row.position = Vector2(left - 8.0 * u, y + 14.0 * u)
	if _note != null:
		_note.add_theme_font_size_override("font_size", maxi(8, roundi(18.0 * u)))
		_note.position = Vector2(left + 4.0 * u, _row.position.y + _row.size.y + 4.0 * u)
	if not _shown and _t >= BUTTONS_AT:
		_shown = true
		for b: Button in _row.get_children():
			b.disabled = false
		var tw := create_tween()
		tw.tween_property(_row, "modulate:a", 1.0, 0.6)
		if _note != null:
			tw.parallel().tween_property(_note, "modulate:a", 1.0, 0.6)
		_first.grab_focus.call_deferred()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not _stage:
		return
	while not _cues.is_empty() and _t >= float(_cues[0][0]):
		var c: Array = _cues.pop_front()
		Audio.sfx(String(c[1]), Vector3.INF, float(c[2]), 0.03)
	if _lamps_out < _lamps.size() and _t >= _lamp_from + _lamp_every * float(_lamps_out):
		var l = _lamps[_lamps_out]
		_lamps_out += 1
		if is_instance_valid(l) and l.on:
			l.on = false
			Audio.sfx("lamp_off", Vector3.INF, -16.0 if won else -9.0, 0.06)
	if _fall_at >= 0.0 and _t >= _fall_at:
		_fall_at = -1.0
		_fell_doors()
	if _cam != null and is_instance_valid(_cam):
		var k := smoothstep(0.0, 1.0, clampf((_t - 0.3) / _cam_time, 0.0, 1.0))
		var q := _cam_from.basis.get_rotation_quaternion().slerp(_cam_to.basis.get_rotation_quaternion(), k)
		_cam.global_transform = Transform3D(Basis(q), _cam_from.origin.lerp(_cam_to.origin, k))

# A key before the buttons have come brings the rest at once.
func _input(event: InputEvent) -> void:
	if _shown or _t < 0.8 or not event.is_pressed() or event is InputEventMouseMotion or event is InputEventJoypadMotion:
		return
	if event is InputEventKey and event.echo:
		return
	_t = maxf(_t, BUTTONS_AT)
	get_viewport().set_input_as_handled()
