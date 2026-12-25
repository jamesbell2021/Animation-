class_name AchievementIcon
extends Control
## An achievement's badge: a dark roundel with a brass rim and a plain shape in it, drawn
## in code at whatever size the control is, so the same badge serves the note in the
## corner, the logbook's page and Steam's own (tools/achievement_icons.gd saves them all
## at 256 pixels). One not yet earned is the same badge with the brass and the light gone
## out of it.

const BRASS := Color(0.93, 0.72, 0.38)
const LIGHT := Color(1.0, 0.86, 0.56)
const BONE := Color(0.93, 0.92, 0.86)
const GROUND := Color(0.055, 0.085, 0.115)
const GROUND_LIT := Color(0.10, 0.155, 0.20)

var kind := "bell"
var got := true
## Not to be told yet (AchievementIcon draws only a question).
var unknown := false

var _a := BONE
var _b := BRASS
var _g := LIGHT

static func make(what: String, size_px: float, earned: bool = true, hidden: bool = false) -> AchievementIcon:
	var i := AchievementIcon.new()
	i.kind = what
	i.got = earned
	i.unknown = hidden
	i.custom_minimum_size = Vector2(size_px, size_px)
	i.size = Vector2(size_px, size_px)
	i.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return i

# ---- drawing, in parts of the badge's width ----

func _pts(xy: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, xy.size() - 1, 2):
		out.append(Vector2(float(xy[i]), float(xy[i + 1])) * size.x)
	return out

func _fill(xy: Array, c: Color) -> void:
	draw_colored_polygon(_pts(xy), c)
	# (A polygon's edge isn't smoothed: a hair-line of itself round it is.)
	var ring := _pts(xy)
	ring.append(ring[0])
	draw_polyline(ring, c, maxf(1.0, size.x * 0.008), true)

func _line(xy: Array, c: Color, w: float) -> void:
	var p := _pts(xy)
	draw_polyline(p, c, maxf(1.0, w * size.x), true)
	# Round ends and joints.
	for q in p:
		draw_circle(q, maxf(0.5, w * size.x * 0.5), c)

func _dot(x: float, y: float, r: float, c: Color) -> void:
	draw_circle(Vector2(x, y) * size.x, r * size.x, c)
	draw_arc(Vector2(x, y) * size.x, r * size.x, 0.0, TAU, 40, c, maxf(1.0, size.x * 0.006), true)

func _arc(x: float, y: float, r: float, from: float, to: float, c: Color, w: float) -> void:
	draw_arc(Vector2(x, y) * size.x, r * size.x, deg_to_rad(from), deg_to_rad(to), 48, c, maxf(1.0, w * size.x), true)

func _oval(x: float, y: float, rx: float, ry: float, c: Color, turn: float = 0.0) -> void:
	var xy: Array = []
	for i in 28:
		var a := TAU * float(i) / 28.0
		var p := Vector2(cos(a) * rx, sin(a) * ry).rotated(turn)
		xy.append(x + p.x)
		xy.append(y + p.y)
	_fill(xy, c)

func _star(x: float, y: float, r: float, c: Color, points: int = 5, inner: float = 0.42) -> void:
	var xy: Array = []
	for i in points * 2:
		var a := -PI * 0.5 + PI * float(i) / float(points)
		var k := r if i % 2 == 0 else r * inner
		xy.append(x + cos(a) * k)
		xy.append(y + sin(a) * k)
	_fill(xy, c)

func _head(x: float, y: float, s: float, c: Color) -> void:
	_dot(x, y, 0.058 * s, c)
	_fill([x - 0.10 * s, y + 0.19 * s, x - 0.085 * s, y + 0.11 * s, x - 0.04 * s, y + 0.075 * s, x + 0.04 * s, y + 0.075 * s, x + 0.085 * s, y + 0.11 * s, x + 0.10 * s, y + 0.19 * s], c)

func _fish(x: float, y: float, long: float, c: Color, turn: float = 0.0) -> void:
	var body := [0.50, 0.0, 0.38, -0.105, 0.16, -0.165, -0.08, -0.14, -0.30, -0.045, -0.50, -0.17, -0.45, 0.0, -0.50, 0.17, -0.30, 0.045, -0.08, 0.14, 0.16, 0.165, 0.38, 0.105]
	var xy: Array = []
	for i in range(0, body.size(), 2):
		var p := (Vector2(float(body[i]), float(body[i + 1])) * long).rotated(turn)
		xy.append(x + p.x)
		xy.append(y + p.y)
	_fill(xy, c)
	var fin := [Vector2(0.18, -0.15), Vector2(0.02, -0.27), Vector2(-0.12, -0.13)]
	var f: Array = []
	for q: Vector2 in fin:
		var p := (q * long).rotated(turn)
		f.append(x + p.x)
		f.append(y + p.y)
	_fill(f, c)
	var eye := (Vector2(0.35, -0.03) * long).rotated(turn)
	_dot(x + eye.x, y + eye.y, 0.034 * long, GROUND)

func _skull(x: float, y: float, s: float, c: Color) -> void:
	_dot(x, y, 0.20 * s, c)
	_fill([x - 0.12 * s, y + 0.12 * s, x + 0.12 * s, y + 0.12 * s, x + 0.10 * s, y + 0.29 * s, x - 0.10 * s, y + 0.29 * s], c)
	_oval(x - 0.082 * s, y + 0.02 * s, 0.055 * s, 0.065 * s, GROUND)
	_oval(x + 0.082 * s, y + 0.02 * s, 0.055 * s, 0.065 * s, GROUND)
	_fill([x, y + 0.075 * s, x + 0.028 * s, y + 0.135 * s, x - 0.028 * s, y + 0.135 * s], GROUND)
	for k: float in [-0.04, 0.0, 0.04]:
		_line([x + k * s, y + 0.20 * s, x + k * s, y + 0.275 * s], GROUND, 0.014 * s)

func _pin(x: float, y: float, turn: float, c: Color) -> void:
	var o := Vector2(x, y)
	var shape := [-0.045, 0.20, -0.065, 0.06, -0.03, -0.06, -0.045, -0.13, 0.0, -0.18, 0.045, -0.13, 0.03, -0.06, 0.065, 0.06, 0.045, 0.20]
	var xy: Array = []
	for i in range(0, shape.size(), 2):
		var p := o + Vector2(float(shape[i]), float(shape[i + 1])).rotated(turn)
		xy.append(p.x)
		xy.append(p.y)
	_fill(xy, c)

func _swell(y: float, c: Color, w: float = 0.035, from: float = 0.20, to: float = 0.80) -> void:
	var xy: Array = []
	for i in 25:
		var u := float(i) / 24.0
		xy.append(lerpf(from, to, u))
		xy.append(y + sin(u * TAU * 2.5) * 0.017)
	_line(xy, c, w)

func _draw() -> void:
	var w := size.x
	var mid := Vector2(0.5, 0.5) * w
	var rim := BRASS if got else Color(0.40, 0.45, 0.50)
	_a = BONE if got else Color(0.46, 0.51, 0.56)
	_b = BRASS if got else Color(0.33, 0.37, 0.42)
	_g = LIGHT if got else Color(0.40, 0.44, 0.48)
	draw_circle(mid, w * 0.485, rim)
	draw_arc(mid, w * 0.485, 0.0, TAU, 96, rim, maxf(1.0, w * 0.008), true)
	draw_circle(mid, w * 0.445, GROUND)
	# A little light in the middle of it.
	if got:
		for i in 5:
			draw_circle(mid + Vector2(0.0, -0.03) * w, w * (0.40 - 0.07 * float(i)), Color(GROUND_LIT, 0.22))
	draw_arc(mid, w * 0.445, 0.0, TAU, 96, GROUND.darkened(0.4), maxf(1.0, w * 0.014), true)
	if unknown and not got:
		for x: float in [0.35, 0.5, 0.65]:
			_dot(x, 0.5, 0.036, _a)
		return
	_glyph()

func _glyph() -> void:
	match kind:
		"light":
			_fill([0.47, 0.345, 0.15, 0.24, 0.15, 0.46], Color(_g, 0.42))
			_fill([0.53, 0.345, 0.85, 0.24, 0.85, 0.46], Color(_g, 0.42))
			_fill([0.435, 0.42, 0.565, 0.42, 0.615, 0.75, 0.385, 0.75], _a)
			_fill([0.45, 0.295, 0.55, 0.295, 0.55, 0.40, 0.45, 0.40], _g)
			_fill([0.42, 0.295, 0.5, 0.215, 0.58, 0.295], _a)
			_line([0.27, 0.765, 0.73, 0.765], _b, 0.045)
		"tower":
			_fill([0.18, 0.80, 0.30, 0.695, 0.70, 0.695, 0.82, 0.80], _b)
			_fill([0.43, 0.355, 0.57, 0.355, 0.63, 0.70, 0.37, 0.70], _a)
			_fill([0.418, 0.42, 0.582, 0.42, 0.594, 0.50, 0.406, 0.50], _b)
			_fill([0.392, 0.58, 0.608, 0.58, 0.622, 0.655, 0.378, 0.655], _b)
			_fill([0.45, 0.255, 0.55, 0.255, 0.55, 0.335, 0.45, 0.335], _g)
			_line([0.405, 0.345, 0.595, 0.345], _a, 0.025)
			_fill([0.43, 0.25, 0.5, 0.175, 0.57, 0.25], _a)
		"streetlamp":
			_fill([0.50, 0.36, 0.72, 0.36, 0.84, 0.765, 0.36, 0.765], Color(_g, 0.36))
			_line([0.36, 0.775, 0.36, 0.33, 0.40, 0.255, 0.50, 0.235, 0.61, 0.27], _a, 0.042)
			_fill([0.49, 0.355, 0.54, 0.275, 0.68, 0.275, 0.73, 0.355], _a)
			_line([0.51, 0.366, 0.71, 0.366], _g, 0.03)
			_line([0.28, 0.785, 0.44, 0.785], _a, 0.045)
		"bell":
			_arc(0.5, 0.225, 0.042, 0.0, 360.0, _b, 0.026)
			_fill([0.5, 0.265, 0.575, 0.285, 0.625, 0.345, 0.65, 0.46, 0.665, 0.57, 0.735, 0.67, 0.265, 0.67, 0.335, 0.57, 0.35, 0.46, 0.375, 0.345, 0.425, 0.285], _a)
			_line([0.29, 0.672, 0.71, 0.672], _b, 0.03)
			_dot(0.5, 0.735, 0.045, _b)
		"talk":
			_fill([0.23, 0.33, 0.28, 0.27, 0.72, 0.27, 0.77, 0.33, 0.77, 0.54, 0.72, 0.60, 0.48, 0.60, 0.345, 0.745, 0.365, 0.60, 0.28, 0.60, 0.23, 0.54], _a)
			for x: float in [0.375, 0.5, 0.625]:
				_dot(x, 0.435, 0.036, GROUND)
		"boat":
			_line([0.585, 0.54, 0.585, 0.235], _a, 0.025)
			_line([0.585, 0.25, 0.785, 0.525], _b, 0.016)
			_line([0.585, 0.25, 0.40, 0.39], _b, 0.016)
			_fill([0.335, 0.39, 0.505, 0.39, 0.505, 0.565, 0.335, 0.565], _a)
			_fill([0.375, 0.425, 0.465, 0.425, 0.465, 0.49, 0.375, 0.49], _g if got else GROUND)
			_fill([0.18, 0.56, 0.82, 0.515, 0.715, 0.69, 0.27, 0.69], _a)
			_line([0.235, 0.615, 0.755, 0.585], _b, 0.02)
			_swell(0.755, _b, 0.03)
		"seven":
			for x: float in [0.32, 0.5, 0.68]:
				_head(x, 0.32, 0.88, _a)
			for x: float in [0.23, 0.41, 0.59, 0.77]:
				_head(x, 0.545, 0.88, _g)
		"wheel":
			for i in 8:
				var d := Vector2.from_angle(TAU * float(i) / 8.0)
				_line([0.5 + d.x * 0.06, 0.5 + d.y * 0.06, 0.5 + d.x * 0.305, 0.5 + d.y * 0.305], _a, 0.034)
			_arc(0.5, 0.5, 0.195, 0.0, 360.0, _b, 0.052)
			_dot(0.5, 0.5, 0.068, _a)
			_dot(0.5, 0.5, 0.026, GROUND)
		"anchor":
			_arc(0.5, 0.255, 0.045, 0.0, 360.0, _b, 0.03)
			_line([0.5, 0.31, 0.5, 0.74], _a, 0.05)
			_line([0.365, 0.385, 0.635, 0.385], _a, 0.042)
			_arc(0.5, 0.505, 0.232, 12.0, 168.0, _a, 0.05)
			_fill([0.20, 0.60, 0.24, 0.475, 0.335, 0.565], _a)
			_fill([0.80, 0.60, 0.76, 0.475, 0.665, 0.565], _a)
		"lifebelt":
			_arc(0.5, 0.5, 0.205, 0.0, 360.0, _a, 0.115)
			for i in 4:
				_arc(0.5, 0.5, 0.205, 45.0 + 90.0 * float(i) - 13.0, 45.0 + 90.0 * float(i) + 13.0, _b, 0.118)
			_arc(0.5, 0.5, 0.292, 0.0, 360.0, _b, 0.013)
		"stars":
			_star(0.5, 0.375, 0.155, _g)
			_star(0.32, 0.605, 0.115, _a)
			_star(0.68, 0.605, 0.115, _a)
		"hook":
			_line([0.265, 0.775, 0.60, 0.385], _b, 0.045)
			_fill([0.585, 0.42, 0.625, 0.33, 0.755, 0.205, 0.665, 0.375], _a)
			_line([0.615, 0.375, 0.685, 0.43, 0.745, 0.42, 0.775, 0.365, 0.755, 0.315], _a, 0.036)
			_line([0.335, 0.765, 0.44, 0.80], _g, 0.02)
			_line([0.235, 0.655, 0.215, 0.57], _g, 0.02)
		"eel":
			var xy: Array = []
			for i in 30:
				var u := float(i) / 29.0
				xy.append(0.21 + u * 0.50)
				xy.append(0.52 + sin(u * TAU * 1.5 + 0.4) * 0.155 * (0.75 + 0.25 * u))
			for i in range(0, 58, 2):
				var u := float(i) / 58.0
				_line([xy[i], xy[i + 1], xy[i + 2], xy[i + 3]] if i + 3 < xy.size() else [xy[i], xy[i + 1], xy[i], xy[i + 1]], _a, 0.025 + 0.065 * u)
			_oval(0.735, 0.40, 0.085, 0.056, _a, -0.45)
			_dot(0.755, 0.375, 0.016, GROUND)
			_swell(0.755, _b, 0.03)
		"eggs":
			_oval(0.375, 0.475, 0.075, 0.105, _a, -0.22)
			_oval(0.625, 0.475, 0.075, 0.105, _a, 0.22)
			_oval(0.5, 0.445, 0.083, 0.12, _g)
			for q: Array in [[0.475, 0.39], [0.525, 0.43], [0.49, 0.475], [0.36, 0.44], [0.635, 0.45]]:
				_dot(float(q[0]), float(q[1]), 0.011, GROUND)
			_fill([0.215, 0.535, 0.785, 0.535, 0.695, 0.70, 0.305, 0.70], _b)
			for k in 5:
				var x := 0.27 + 0.105 * float(k)
				_line([x, 0.555, x + 0.055, 0.68], GROUND, 0.013)
				_line([x + 0.06, 0.555, x, 0.68], GROUND, 0.013)
		"moon":
			var xy: Array = []
			for i in 25:
				var a := deg_to_rad(-62.0 - 236.0 * float(i) / 24.0)
				xy.append(0.47 + cos(a) * 0.245)
				xy.append(0.50 + sin(a) * 0.245)
			for i in 21:
				var a := deg_to_rad(68.0 + 224.0 * float(i) / 20.0)
				xy.append(0.585 + cos(a) * 0.185 * 1.0)
				xy.append(0.50 + sin(a) * 0.205)
			_fill(xy, _g)
			_star(0.665, 0.385, 0.062, _a, 4, 0.3)
			_star(0.725, 0.575, 0.042, _a, 4, 0.3)
		"eye":
			var xy: Array = []
			for i in 21:
				var u := float(i) / 20.0
				xy.append(0.18 + 0.64 * u)
				xy.append(0.5 - sin(PI * u) * 0.185)
			for i in range(1, 20):
				var u := 1.0 - float(i) / 20.0
				xy.append(0.18 + 0.64 * u)
				xy.append(0.5 + sin(PI * u) * 0.165)
			_fill(xy, _a)
			_dot(0.5, 0.492, 0.145, _b)
			_dot(0.5, 0.492, 0.108, _g)
			_oval(0.5, 0.492, 0.026, 0.125, GROUND)
			_line([0.25, 0.34, 0.5, 0.245, 0.75, 0.34], _b, 0.03)
		"lantern":
			_arc(0.5, 0.335, 0.125, 190.0, 350.0, _b, 0.022)
			_fill([0.44, 0.27, 0.56, 0.27, 0.60, 0.335, 0.40, 0.335], _a)
			_oval(0.5, 0.485, 0.125, 0.15, Color(_g, 0.35))
			_line([0.40, 0.345, 0.375, 0.485, 0.40, 0.625], _a, 0.02)
			_line([0.60, 0.345, 0.625, 0.485, 0.60, 0.625], _a, 0.02)
			_fill([0.5, 0.375, 0.55, 0.485, 0.535, 0.56, 0.5, 0.585, 0.465, 0.56, 0.45, 0.485], _g)
			_fill([0.385, 0.635, 0.615, 0.635, 0.655, 0.765, 0.345, 0.765], _a)
		"wave":
			_fill([0.15, 0.715, 0.18, 0.565, 0.255, 0.42, 0.375, 0.315, 0.52, 0.275, 0.66, 0.315, 0.745, 0.42, 0.735, 0.515, 0.665, 0.56, 0.595, 0.52, 0.60, 0.465, 0.655, 0.455, 0.605, 0.41, 0.52, 0.415, 0.455, 0.475, 0.45, 0.565, 0.515, 0.645, 0.65, 0.69, 0.85, 0.70, 0.85, 0.755, 0.15, 0.755], _a)
			_line([0.245, 0.665, 0.29, 0.52, 0.385, 0.41], _b, 0.022)
			_line([0.325, 0.685, 0.355, 0.575], _b, 0.022)
			for q: Array in [[0.745, 0.60], [0.80, 0.53], [0.795, 0.40]]:
				_dot(float(q[0]), float(q[1]), 0.016, _a)
		"tally4":
			for i in 4:
				_line([0.335 + 0.11 * float(i), 0.30 + 0.012 * float(i % 2), 0.325 + 0.112 * float(i), 0.70], _a, 0.045)
		"tally8":
			for i in 4:
				_line([0.235 + 0.075 * float(i), 0.33, 0.23 + 0.076 * float(i), 0.67], _a, 0.034)
			_line([0.185, 0.615, 0.51, 0.385], _g, 0.034)
			for i in 3:
				_line([0.605 + 0.075 * float(i), 0.33, 0.60 + 0.076 * float(i), 0.67], _a, 0.034)
		"clock":
			_arc(0.5, 0.5, 0.245, 0.0, 360.0, _b, 0.045)
			for i in 12:
				var d := Vector2.from_angle(TAU * float(i) / 12.0)
				_line([0.5 + d.x * 0.185, 0.5 + d.y * 0.185, 0.5 + d.x * (0.205 if i % 3 != 0 else 0.165), 0.5 + d.y * (0.205 if i % 3 != 0 else 0.165)], _a, 0.018)
			_line([0.5, 0.5, 0.5, 0.375], _a, 0.036)
			_line([0.5, 0.5, 0.418, 0.352], _g, 0.026)
			_dot(0.5, 0.5, 0.03, _a)
		"kirk":
			_line([0.5, 0.175, 0.5, 0.26], _b, 0.018)
			_line([0.472, 0.205, 0.528, 0.205], _b, 0.018)
			_fill([0.44, 0.39, 0.44, 0.285, 0.5, 0.235, 0.56, 0.285, 0.56, 0.39], _a)
			_dot(0.5, 0.325, 0.026, GROUND)
			_fill([0.27, 0.755, 0.27, 0.515, 0.5, 0.355, 0.73, 0.515, 0.73, 0.755], _a)
			_line([0.25, 0.53, 0.5, 0.355, 0.75, 0.53], _b, 0.03)
			_fill([0.44, 0.755, 0.44, 0.615, 0.465, 0.565, 0.5, 0.54, 0.535, 0.565, 0.56, 0.615, 0.56, 0.755], GROUND)
			_fill([0.465, 0.755, 0.465, 0.625, 0.5, 0.575, 0.535, 0.625, 0.535, 0.755], _g if got else GROUND)
		"horn":
			_fill([0.20, 0.465, 0.38, 0.455, 0.505, 0.40, 0.60, 0.295, 0.60, 0.705, 0.505, 0.60, 0.38, 0.545, 0.20, 0.535], _a)
			_oval(0.60, 0.50, 0.035, 0.205, _b)
			_arc(0.60, 0.50, 0.145, -38.0, 38.0, _g, 0.028)
			_arc(0.60, 0.50, 0.225, -38.0, 38.0, _g, 0.028)
		"hand":
			_fill([0.385, 0.50, 0.635, 0.50, 0.64, 0.655, 0.585, 0.745, 0.455, 0.745, 0.395, 0.665], _a)
			for q: Array in [[0.415, 0.52, 0.375, 0.325], [0.48, 0.50, 0.465, 0.265], [0.545, 0.50, 0.555, 0.275], [0.607, 0.52, 0.635, 0.345]]:
				_line(q, _a, 0.058)
			_line([0.41, 0.66, 0.325, 0.585, 0.265, 0.505], _a, 0.056)
			_line([0.70, 0.62, 0.76, 0.56], _g, 0.02)
			_line([0.70, 0.52, 0.77, 0.47], _g, 0.02)
		"burst":
			_star(0.5, 0.5, 0.305, _g, 11, 0.62)
			_star(0.5, 0.5, 0.185, _a, 9, 0.62)
			for i in 7:
				var d := Vector2.from_angle(TAU * float(i) / 7.0 + 0.35)
				_dot(0.5 + d.x * 0.345, 0.5 + d.y * 0.345, 0.015, _b)
		"bolt":
			_fill([0.575, 0.185, 0.335, 0.54, 0.475, 0.54, 0.41, 0.815, 0.675, 0.435, 0.53, 0.435, 0.635, 0.185], _g)
		"hat":
			_fill([0.165, 0.655, 0.27, 0.565, 0.31, 0.43, 0.395, 0.325, 0.52, 0.285, 0.635, 0.325, 0.70, 0.43, 0.725, 0.555, 0.835, 0.61, 0.80, 0.655, 0.66, 0.625, 0.50, 0.615, 0.33, 0.635], _g)
			_line([0.285, 0.555, 0.43, 0.525, 0.58, 0.52, 0.72, 0.55], _b, 0.024)
			_line([0.50, 0.30, 0.485, 0.42, 0.485, 0.515], _b, 0.014)
			_line([0.36, 0.645, 0.40, 0.755], _a, 0.015)
			_line([0.63, 0.635, 0.60, 0.755], _a, 0.015)
		"glass":
			_fill([0.50, 0.225, 0.725, 0.41, 0.60, 0.765, 0.375, 0.735, 0.27, 0.43], Color(0.42, 0.90, 0.82) if got else _a)
			_fill([0.50, 0.225, 0.515, 0.48, 0.27, 0.43], Color(1.0, 1.0, 1.0, 0.30))
			_fill([0.515, 0.48, 0.725, 0.41, 0.60, 0.765], Color(0.0, 0.0, 0.0, 0.20))
			_line([0.425, 0.355, 0.355, 0.435], Color(1.0, 1.0, 1.0, 0.75), 0.02)
		"two":
			_head(0.375, 0.375, 1.75, _a)
			_head(0.635, 0.415, 1.55, _g)
		"boot":
			_fill([0.355, 0.235, 0.545, 0.235, 0.545, 0.515, 0.63, 0.555, 0.755, 0.60, 0.785, 0.675, 0.345, 0.675, 0.335, 0.60, 0.355, 0.51], _a)
			_line([0.355, 0.705, 0.785, 0.705], _b, 0.045)
			_line([0.355, 0.265, 0.545, 0.265], _b, 0.03)
			for i in 3:
				_line([0.165, 0.40 + 0.10 * float(i), 0.275, 0.40 + 0.10 * float(i)], _g, 0.02)
		"splash":
			_fill([0.215, 0.70, 0.235, 0.505, 0.335, 0.60, 0.385, 0.365, 0.475, 0.565, 0.585, 0.315, 0.62, 0.57, 0.745, 0.465, 0.785, 0.70], _a)
			_dot(0.315, 0.40, 0.024, _a)
			_dot(0.475, 0.275, 0.028, _a)
			_dot(0.70, 0.355, 0.022, _a)
			_swell(0.735, _b, 0.034)
		"pins":
			_pin(0.40, 0.50, 0.0, _a)
			_pin(0.565, 0.485, 0.55, _a)
			_pin(0.275, 0.56, -1.1, _a)
			_dot(0.735, 0.655, 0.07, _b)
			_line([0.20, 0.755, 0.80, 0.755], _b, 0.022)
		"beam":
			_fill([0.335, 0.47, 0.845, 0.275, 0.845, 0.715, 0.335, 0.53], Color(_g, 0.55))
			_fill([0.335, 0.485, 0.845, 0.415, 0.845, 0.58, 0.335, 0.515], Color(_g, 0.75))
			_fill([0.18, 0.405, 0.265, 0.335, 0.35, 0.405], _a)
			_fill([0.195, 0.415, 0.335, 0.415, 0.335, 0.585, 0.195, 0.585], _g)
			_line([0.175, 0.60, 0.355, 0.60], _a, 0.034)
			_line([0.265, 0.415, 0.265, 0.585], _b, 0.016)
		"spikes":
			for i in 4:
				var x := 0.235 + 0.135 * float(i)
				_fill([x, 0.665, x + 0.055 + 0.03 * float(i % 2), 0.285 + 0.055 * float(i % 2), x + 0.125, 0.665], _a)
			_fill([0.19, 0.665, 0.81, 0.665, 0.77, 0.755, 0.23, 0.755], _b)
		"bottlefire":
			_fill([0.375, 0.49, 0.445, 0.43, 0.445, 0.37, 0.555, 0.37, 0.555, 0.43, 0.625, 0.49, 0.625, 0.785, 0.375, 0.785], _a)
			_fill([0.405, 0.60, 0.595, 0.60, 0.595, 0.755, 0.405, 0.755], _b)
			_fill([0.50, 0.375, 0.415, 0.295, 0.445, 0.195, 0.495, 0.245, 0.525, 0.145, 0.60, 0.245, 0.585, 0.32], _g)
		"skull":
			_skull(0.5, 0.435, 1.2, _a)
		"skulls":
			_skull(0.31, 0.375, 0.66, _b)
			_skull(0.69, 0.375, 0.66, _b)
			_skull(0.5, 0.475, 0.98, _a)
		"bottle":
			_line([0.735, 0.265, 0.665, 0.335], _b, 0.066)
			_fill([0.665, 0.285, 0.715, 0.335, 0.625, 0.425, 0.63, 0.515, 0.395, 0.755, 0.245, 0.605, 0.485, 0.37, 0.575, 0.375], Color(0.56, 0.82, 0.74) if got else _a)
			_line([0.335, 0.655, 0.545, 0.445], _a if got else GROUND, 0.085)
			_line([0.335, 0.655, 0.545, 0.445], _b, 0.014)
		"six":
			for i in 6:
				var d := Vector2.from_angle(TAU * float(i) / 6.0 - PI * 0.5) * 0.215
				_fill([0.5 + d.x, 0.5 + d.y - 0.088, 0.5 + d.x + 0.072, 0.5 + d.y, 0.5 + d.x, 0.5 + d.y + 0.088, 0.5 + d.x - 0.072, 0.5 + d.y], _g if i % 2 == 0 else _a)
			_dot(0.5, 0.5, 0.038, _b)
		"book":
			_fill([0.28, 0.225, 0.70, 0.225, 0.72, 0.25, 0.72, 0.765, 0.28, 0.765], _b)
			_fill([0.33, 0.265, 0.685, 0.265, 0.685, 0.725, 0.33, 0.725], _a)
			_line([0.305, 0.245, 0.305, 0.745], GROUND, 0.018)
			for i in 5:
				_line([0.385, 0.36 + 0.07 * float(i), 0.63 if i != 4 else 0.52, 0.36 + 0.07 * float(i)], GROUND, 0.016)
		"door":
			_fill([0.325, 0.775, 0.325, 0.275, 0.675, 0.275, 0.675, 0.775], _b)
			for x: float in [0.41, 0.5, 0.59]:
				_line([x, 0.295, x, 0.765], GROUND, 0.012)
			_line([0.255, 0.355, 0.745, 0.455], _a, 0.066)
			_line([0.255, 0.665, 0.745, 0.555], _a, 0.066)
			for q: Array in [[0.29, 0.362], [0.71, 0.448], [0.29, 0.657], [0.71, 0.563]]:
				_dot(float(q[0]), float(q[1]), 0.012, GROUND)
		"key":
			_arc(0.345, 0.395, 0.105, 0.0, 360.0, _g, 0.058)
			_line([0.425, 0.475, 0.72, 0.77], _g, 0.05)
			_line([0.625, 0.675, 0.69, 0.61], _g, 0.046)
			_line([0.70, 0.75, 0.765, 0.685], _g, 0.046)
		"fish":
			_fish(0.5, 0.485, 0.62, _a)
			_swell(0.71, _b, 0.03, 0.28, 0.72)
		"fishes":
			_fish(0.49, 0.32, 0.42, _a)
			_fish(0.54, 0.49, 0.42, _g)
			_fish(0.47, 0.66, 0.42, _a)
		"bigfish":
			_fish(0.5, 0.425, 0.70, _a)
			_line([0.205, 0.68, 0.795, 0.68], _b, 0.02)
			_line([0.265, 0.635, 0.205, 0.68, 0.265, 0.725], _b, 0.024)
			_line([0.735, 0.635, 0.795, 0.68, 0.735, 0.725], _b, 0.024)
		"fishback":
			_fish(0.50, 0.415, 0.48, _a, 0.95)
			_swell(0.705, _b, 0.034)
			_line([0.245, 0.30, 0.245, 0.50], _g, 0.026)
			_line([0.19, 0.445, 0.245, 0.51, 0.30, 0.445], _g, 0.026)
			_line([0.755, 0.30, 0.755, 0.50], _g, 0.026)
			_line([0.70, 0.445, 0.755, 0.51, 0.81, 0.445], _g, 0.026)
		"fishhook":
			_arc(0.575, 0.255, 0.04, 0.0, 360.0, _b, 0.024)
			_line([0.575, 0.30, 0.575, 0.585], _a, 0.042)
			_arc(0.465, 0.59, 0.11, 0.0, 180.0, _a, 0.042)
			_line([0.355, 0.59, 0.355, 0.51], _a, 0.036)
			_fill([0.33, 0.55, 0.355, 0.435, 0.43, 0.555], _a)
		"arm":
			# Up out of the water, over, and round on itself: a heading that turns faster
			# and faster, in steps that get shorter.
			var at := Vector2(0.335, 0.775)
			var xy: Array = [at]
			for i in 46:
				var u := float(i) / 45.0
				at += Vector2.from_angle(deg_to_rad(-104.0 + 60.0 * u + 440.0 * pow(u, 3.0))) * lerpf(0.0295, 0.0085, u)
				xy.append(at)
			for i in xy.size() - 1:
				var u := float(i) / float(xy.size() - 1)
				var p: Vector2 = xy[i]
				var q: Vector2 = xy[i + 1]
				_line([p.x, p.y, q.x, q.y], _a, lerpf(0.145, 0.026, pow(u, 0.8)))
			# Its suckers, down the inside of the curl.
			for i in range(2, 38, 4):
				var u := float(i) / float(xy.size() - 1)
				var p: Vector2 = xy[i]
				var d: Vector2 = ((xy[i + 1] as Vector2) - p).normalized().orthogonal()
				p -= d * lerpf(0.145, 0.026, pow(u, 0.8)) * 0.27
				_dot(p.x, p.y, lerpf(0.022, 0.007, u), _b)
			_swell(0.765, _b, 0.034)
