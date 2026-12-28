extends Control
## The demo's last page (autoload/demo.gd): what was on the screen when the time ran out,
## stopped and gone dark, what the full game has, and the way out. There's no way back in.

const GOLD := Color(1.0, 0.78, 0.42)
const PALE := Color(0.9, 0.92, 0.95)
## The page comes up over this long, and its buttons only work after it, once nothing's been
## pressed for a moment: whoever was in the thick of it when the time ran out still is.
const RISE := 1.6
const STILL := 0.7
const HAS := [
	["Hold the Town", "All twelve waves of it: alone, two on one screen, or up to four on a network."],
	["The Story", "Kirkhaven, the crossing, the old rock, and what waits off it."],
	["An Evening's Fishing", "Off the end of the pier, the summer before."],
]

var buttons: Array[Button] = []
var _t := 0.0
var _still := 0.0
var _dark: ColorRect
var _page: Control

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Audio.quiet()
	Audio.music("title", 2.0)
	var under := ColorRect.new()
	under.color = Loading.DARK
	_fill(under, self)
	if Demo.picture() != null:
		var pic := TextureRect.new()
		pic.texture = Demo.picture()
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		_fill(pic, self)
	_dark = ColorRect.new()
	_dark.color = Color(0.01, 0.015, 0.03, 0.0)
	_fill(_dark, self)
	var middle := CenterContainer.new()
	_fill(middle, self)
	_page = middle
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(760, 0)
	box.add_theme_constant_override("separation", 4)
	middle.add_child(box)
	Fonts.use_title(_label(box, "That's the demo.", 68, GOLD))
	Fonts.use_serif(_label(box, "The full game goes on from here.", 25, PALE))
	_gap(box, 20)
	for h: Array in HAS:
		Fonts.use_title(_label(box, h[0], 29, GOLD))
		_label(box, h[1], 18, PALE)
		_gap(box, 8)
	_gap(box, 6)
	_label(box, "What's in your logbook is kept for it, on this computer.", 18, PALE)
	_gap(box, 12)
	Fonts.use_serif(_label(box, "Search for Sea They Are Angry on itch.io.", 25, PALE))
	_gap(box, 14)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 48)
	box.add_child(row)
	_button(row, "Get the full game", func() -> void: OS.shell_open(Demo.PAGE))
	_button(row, Strings.t("title.quit"), func() -> void: get_tree().quit())
	_show(0.0)

func _input(ev: InputEvent) -> void:
	if ev.is_pressed() and not ev.is_echo():
		_still = 0.0

func _process(delta: float) -> void:
	if buttons[0].disabled:
		_show(minf(delta, 0.1))

func _show(d: float) -> void:
	_t += d
	_still += d
	_dark.color.a = 0.78 * smoothstep(0.0, RISE * 0.7, _t)
	_page.modulate.a = smoothstep(RISE * 0.35, RISE, _t)
	if _t >= RISE and _still >= STILL:
		for b in buttons:
			b.disabled = false
			b.focus_mode = Control.FOCUS_ALL
		buttons[0].grab_focus()

func _fill(c: Control, parent: Node) -> void:
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(c)

func _gap(parent: Node, tall: float) -> void:
	var g := Control.new()
	g.custom_minimum_size = Vector2(0, tall)
	parent.add_child(g)

func _label(parent: Node, text: String, px: int, colour: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", colour)
	l.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	l.add_theme_constant_override("outline_size", 6)
	parent.add_child(l)
	return l

func _button(parent: Node, text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.flat = true
	b.disabled = true
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 34)
	Fonts.use_title(b)
	b.add_theme_color_override("font_color", PALE)
	b.add_theme_color_override("font_disabled_color", PALE)
	b.add_theme_color_override("font_focus_color", GOLD)
	b.add_theme_color_override("font_hover_color", GOLD)
	b.pressed.connect(func() -> void:
		Audio.sfx("ui_accept", Vector3.INF, -2.0, 0.0)
		cb.call())
	parent.add_child(b)
	buttons.append(b)
