class_name MenuKit
extends RefCounted
## The bits every menu screen shares: the rolling sea behind it, labels, buttons and stars.

var _water: ShaderMaterial


func backdrop(on: Control, dim := 0.45) -> void:
	on.size = on.get_viewport_rect().size
	var bg := ColorRect.new()
	bg.color = C.WATER
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_water = ShaderMaterial.new()
	_water.shader = preload("res://shaders/water.gdshader")
	bg.material = _water
	on.add_child(bg)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.06, 0.09, dim)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	on.add_child(shade)


func animate() -> void:
	_water.set_shader_parameter("time_s", Time.get_ticks_msec() / 1000.0)


func label(text: String, size: int, col := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("outline_size", 4)
	return l


## A label that wraps on to as many lines as it needs.
func para(text: String, size: int, col := Color.WHITE) -> Label:
	var l := label(text, size, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 48)
	b.add_theme_font_size_override("font_size", 19)
	b.pressed.connect(func(): Sfx.play("blip"))
	b.pressed.connect(cb)
	return b


func spacer(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


static func star(on: CanvasItem, at: Vector2, r: float, lit: bool) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		pts.append(at + Vector2.from_angle(-PI * 0.5 + i * PI / 5.0) * (r if i % 2 == 0 else r * 0.45))
	on.draw_colored_polygon(pts, Color("ffd23f") if lit else Color(0, 0, 0, 0.45))
	pts.append(pts[0])
	on.draw_polyline(pts, Color("7a5a10") if lit else Color(1, 1, 1, 0.35), 2.0)
