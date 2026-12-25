extends CanvasLayer
## The kraken's strength across the top of the screen, with the name of the stage the
## fight's in over it (the camp, the crossing, the light: one of three). Kraken makes one
## of these; it fades out when the kraken dies, and keeps out of the way when the HUD is
## off or hidden.

const GOLD := Color(1.0, 0.85, 0.55)
const PALE := Color(0.82, 0.86, 0.80)
const BLIND := Color(0.95, 0.95, 0.85)
const WIDTH := 460.0

var kraken: Node
var _root: Control
var _stage: Label
var _bar: ProgressBar
var _note: Label
var _shown := 0.0

func _ready() -> void:
	layer = 4
	_root = VBoxContainer.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_root.position = Vector2(-WIDTH * 0.5, 14.0)
	_root.custom_minimum_size = Vector2(WIDTH, 0.0)
	_root.add_theme_constant_override("separation", 3)
	_root.modulate.a = 0.0
	add_child(_root)
	_stage = _line(17)
	_root.add_child(_stage)
	_bar = ProgressBar.new()
	_bar.min_value = 0.0
	_bar.max_value = 1.0
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(WIDTH, 12.0)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.0, 0.0, 0.0, 0.6)
	bg.border_color = Color(1.0, 0.85, 0.6, 0.25)
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(3)
	var fill := StyleBoxFlat.new()
	fill.bg_color = PALE
	fill.set_corner_radius_all(3)
	_bar.add_theme_stylebox_override("background", bg)
	_bar.add_theme_stylebox_override("fill", fill)
	_root.add_child(_bar)
	_note = _line(17)
	_root.add_child(_note)

func _line(size: int) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", GOLD)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 4)
	return l

func _process(delta: float) -> void:
	if kraken == null or not is_instance_valid(kraken):
		return
	var alive: bool = kraken.phase != "dying" and kraken.phase != "dead" and kraken.stage > 0
	var scene := get_tree().current_scene
	var hud = scene.get("hud") if scene != null else null
	var hidden := Settings.hud_mode >= 2 or (hud is CanvasItem and not (hud as CanvasItem).visible) \
		or (hud is CanvasLayer and not (hud as CanvasLayer).visible)
	_shown = move_toward(_shown, 1.0 if alive and not hidden else 0.0, delta * 1.5)
	_root.modulate.a = _shown
	_root.position.x = get_viewport().get_visible_rect().size.x * 0.5 - WIDTH * 0.5
	_root.position.y = 14.0
	if _shown <= 0.0:
		return
	var st: int = kraken.stage
	_stage.text = "%s   %s" % [["", "I", "II", "III"][st], kraken.STAGE_NAMES[st]]
	_bar.value = kraken.health_ratio()
	var t := float(Time.get_ticks_msec()) * 0.001
	if kraken.is_rearing():
		Fonts.fill(_bar, PALE.lerp(Color(1.0, 0.5, 0.35), 0.5 + 0.5 * sin(t * 9.0)))
		_note.text = "It rears up: everything at it!"
	elif kraken.is_blind():
		Fonts.fill(_bar, BLIND)
		_note.text = "Blind: hit it!"
	elif kraken.gripping():
		Fonts.fill(_bar, PALE)
		_note.text = "An arm up the tower: blind it!"
	else:
		Fonts.fill(_bar, PALE)
		_note.text = ""
