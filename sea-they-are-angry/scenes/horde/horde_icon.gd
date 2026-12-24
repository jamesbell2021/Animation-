class_name HordeIcon
extends Control
## The fast game's small drawn signs, in place of words: scrap, a petrol bomb, the
## harbour light, the kirk door, sea-glass, a flask. Drawn in lines and flat shapes at
## whatever size the control is, so they stay sharp on any screen.

var kind := "scrap"
var tint := Color.WHITE

static func make(what: String, size_px: float, colour: Color) -> HordeIcon:
	var i := HordeIcon.new()
	i.kind = what
	i.tint = colour
	i.custom_minimum_size = Vector2(size_px, size_px)
	i.size = Vector2(size_px, size_px)
	i.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return i

func set_tint(c: Color) -> void:
	if c != tint:
		tint = c
		queue_redraw()

func _p(pts: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q: Array in pts:
		out.append(Vector2(float(q[0]), float(q[1])) * size.x)
	return out

func _shape(pts: Array, c: Color) -> void:
	var poly := _p(pts)
	draw_colored_polygon(poly, c)
	var ring := poly.duplicate()
	ring.append(poly[0])
	draw_polyline(ring, Color(0.0, 0.0, 0.0, 0.8), maxf(1.0, size.x * 0.05), true)

func _draw() -> void:
	var w := size.x
	var dark := tint.darkened(0.35)
	match kind:
		"scrap":
			# A bent plate and a bolt.
			_shape([[0.08, 0.62], [0.55, 0.36], [0.94, 0.5], [0.88, 0.72], [0.52, 0.6], [0.16, 0.84]], tint)
			_shape([[0.3, 0.14], [0.46, 0.08], [0.58, 0.2], [0.52, 0.36], [0.35, 0.4], [0.24, 0.28]], dark)
			draw_circle(Vector2(0.41, 0.24) * w, w * 0.06, Color(0.0, 0.0, 0.0, 0.7))
		"bomb":
			# A bottle with a lit rag.
			_shape([[0.3, 0.46], [0.42, 0.38], [0.42, 0.26], [0.58, 0.26], [0.58, 0.38], [0.7, 0.46], [0.7, 0.94], [0.3, 0.94]], tint)
			_shape([[0.5, 0.26], [0.4, 0.14], [0.52, 0.0], [0.56, 0.1], [0.66, 0.12]], Color(1.0, 0.78, 0.3))
		"light":
			# The lantern and its beam.
			draw_colored_polygon(_p([[0.42, 0.34], [1.0, 0.08], [1.0, 0.62]]), Color(tint.r, tint.g, tint.b, tint.a * 0.45))
			_shape([[0.14, 0.24], [0.28, 0.12], [0.42, 0.24]], dark)
			_shape([[0.17, 0.26], [0.39, 0.26], [0.39, 0.46], [0.17, 0.46]], tint)
			_shape([[0.18, 0.48], [0.38, 0.48], [0.46, 0.96], [0.1, 0.96]], dark)
		"door":
			# The kirk's arched doors.
			_shape([[0.18, 0.96], [0.18, 0.42], [0.28, 0.2], [0.5, 0.06], [0.72, 0.2], [0.82, 0.42], [0.82, 0.96]], tint)
			draw_line(Vector2(0.5, 0.08) * w, Vector2(0.5, 0.95) * w, Color(0.0, 0.0, 0.0, 0.75), maxf(1.0, w * 0.05))
			for y: float in [0.42, 0.72]:
				draw_line(Vector2(0.24, y) * w, Vector2(0.76, y) * w, Color(0.0, 0.0, 0.0, 0.55), maxf(1.0, w * 0.045))
		"head":
			# One of the seven: head and shoulders.
			_shape([[0.08, 0.98], [0.14, 0.7], [0.34, 0.58], [0.66, 0.58], [0.86, 0.7], [0.92, 0.98]], tint)
			draw_circle(Vector2(0.5, 0.33) * w, w * 0.27, Color(0.0, 0.0, 0.0, 0.8))
			draw_circle(Vector2(0.5, 0.33) * w, w * 0.22, tint)
		"glass":
			_shape([[0.5, 0.06], [0.86, 0.4], [0.62, 0.94], [0.3, 0.88], [0.14, 0.42]], tint)
			draw_line(Vector2(0.42, 0.24) * w, Vector2(0.3, 0.5) * w, Color(1.0, 1.0, 1.0, 0.7), maxf(1.0, w * 0.06))
