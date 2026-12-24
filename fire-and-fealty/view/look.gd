class_name Look
extends RefCounted
## The interface's one style sheet: chunky bronze-framed oak panels, pixel lettering, black-letter
## headings. Everything on screen is built from these few functions.

const INK := Color(0.93, 0.87, 0.74)
const DIM := Color(0.68, 0.6, 0.48)
const GOLD := Color(1.0, 0.82, 0.4)
const RED := Color(1.0, 0.42, 0.34)
const BLUE := Color(0.5, 0.68, 1.0)
const BODY := 22
const SMALL := 19

static var _theme: Theme
static var _headline: Font


static func side(s: String) -> Color:
	return RED if s == "red" else (BLUE if s == "blue" else GOLD)


static func headline() -> Font:
	if not _headline:
		_headline = load("res://fonts/jacquard-24.woff2")
	return _headline


## Textures are drawn at whole multiples of their real size, so a pixel stays a square.
static func _frame(path: String, times: int, corner: int, pad: Vector2) -> StyleBoxTexture:
	var img: Image = load(path).get_image()
	img.resize(img.get_width() * times, img.get_height() * times, Image.INTERPOLATE_NEAREST)
	var b := StyleBoxTexture.new()
	b.texture = ImageTexture.create_from_image(img)
	b.set_texture_margin_all(corner * times)
	b.content_margin_left = pad.x
	b.content_margin_right = pad.x
	b.content_margin_top = pad.y
	b.content_margin_bottom = pad.y
	return b


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = load("res://fonts/jersey-15.woff2")
	t.default_font_size = BODY
	var plain := _frame("res://textures/panel.png", 2, 8, Vector2(18, 9))
	var lit := _frame("res://textures/panel_lit.png", 2, 8, Vector2(18, 9))
	var down := lit.duplicate() as StyleBoxTexture
	down.modulate_color = Color(0.75, 0.68, 0.6)
	var off := plain.duplicate() as StyleBoxTexture
	off.modulate_color = Color(0.7, 0.7, 0.7, 0.75)
	for kind: String in ["Button", "OptionButton"]:
		t.set_stylebox("normal", kind, plain)
		t.set_stylebox("hover", kind, lit)
		t.set_stylebox("pressed", kind, down)
		t.set_stylebox("disabled", kind, off)
		t.set_stylebox("focus", kind, _focus())
		t.set_color("font_color", kind, INK)
		t.set_color("font_hover_color", kind, GOLD)
		t.set_color("font_focus_color", kind, GOLD)
		t.set_color("font_pressed_color", kind, GOLD)
		t.set_color("font_hover_pressed_color", kind, GOLD)
		t.set_color("font_disabled_color", kind, Color(DIM, 0.6))
	t.set_stylebox("panel", "PanelContainer", _frame("res://textures/panel.png", 3, 8, Vector2(22, 18)))
	t.set_stylebox("panel", "Page", _frame("res://textures/parchment.png", 2, 4, Vector2(26, 20)))
	t.set_type_variation("Page", "PanelContainer")
	t.set_color("font_color", "Label", INK)
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.8))
	t.set_constant("shadow_offset_x", "Label", 2)
	t.set_constant("shadow_offset_y", "Label", 2)
	t.set_color("default_color", "RichTextLabel", INK)
	for f: String in ["normal_font", "bold_font", "italics_font", "mono_font"]:
		t.set_font(f, "RichTextLabel", t.default_font)
	for f: String in ["normal_font_size", "bold_font_size", "italics_font_size", "mono_font_size"]:
		t.set_font_size(f, "RichTextLabel", SMALL)
	t.set_constant("separation", "VBoxContainer", 8)
	t.set_constant("separation", "HBoxContainer", 10)
	var rail := StyleBoxFlat.new()
	rail.bg_color = Color(0.1, 0.07, 0.06)
	rail.border_color = Color(0.55, 0.4, 0.2)
	rail.set_border_width_all(2)
	rail.set_content_margin_all(5)
	var grip := StyleBoxFlat.new()
	grip.bg_color = Color(0.75, 0.55, 0.28)
	for kind: String in ["HSlider"]:
		t.set_stylebox("slider", kind, rail)
		t.set_stylebox("grabber_area", kind, grip)
		t.set_stylebox("grabber_area_highlight", kind, grip)
		t.set_stylebox("focus", kind, _focus())
	var knob := Image.create(14, 26, false, Image.FORMAT_RGBA8)
	knob.fill(Color(0.95, 0.78, 0.42))
	knob.fill_rect(Rect2i(3, 3, 8, 20), Color(0.62, 0.42, 0.2))
	for i: String in ["grabber", "grabber_highlight", "grabber_disabled"]:
		t.set_icon(i, "HSlider", ImageTexture.create_from_image(knob))
	for kind: String in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", kind, rail)
		for g: String in ["grabber", "grabber_highlight", "grabber_pressed"]:
			t.set_stylebox(g, kind, grip)
	_theme = t
	return t


static func _focus() -> StyleBox:
	var b := StyleBoxFlat.new()
	b.draw_center = false
	b.border_color = GOLD
	b.set_border_width_all(3)
	b.set_expand_margin_all(2)
	return b


# ---------------------------------------------------------------- parts

static func label(text: String, px := BODY, col := INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func title(text: String, px := 48, col := GOLD) -> Label:
	var l := label(text, px, col)
	l.add_theme_font_override("font", headline())
	l.add_theme_constant_override("shadow_offset_x", 3)
	l.add_theme_constant_override("shadow_offset_y", 3)
	return l


static func button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(func() -> void:
		Sound.play("click")
		action.call())
	b.mouse_entered.connect(func() -> void: Sound.play("tick", 0.4))
	return b


static func rich(text: String, width := 0.0) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.text = text
	r.custom_minimum_size.x = width
	r.mouse_filter = Control.MOUSE_FILTER_PASS
	return r


static func spacer(px := 0.0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(px, px)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if px == 0:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return c


static func column(parts: Array) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for p: Control in parts:
		v.add_child(p)
	return v


static func line(parts: Array) -> HBoxContainer:
	var v := HBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for p: Control in parts:
		v.add_child(p)
	return v
