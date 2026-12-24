class_name PopupBook
extends Control
## Story scenes told by a children's pop-up book. The cover opens, pages curl over the spine, and
## paper cut-outs unfold off the page, then sway, bob and snap while the words are written.
##
## A scene is a list of pages from a mission file ("cutscene" or "ending"):
##   {"text": "Once upon a tide...", "sky": "day",
##    "props": [{"art": "ship", "x": 0.6, "row": 2, "size": 1.0, "move": "bob"}]}
## x runs 0 (left) to 1 (right) across both pages; row 0 is the back of the book, 3 the front.
##
## Everything is drawn with polygons. Each art function draws its shape once in white with a fat
## outline (the paper edge left by the scissors) and once in colour on top.

signal finished

const FONT := preload("res://fonts/DotGothic16-Regular.ttf")
const SKIES := {
	"day": [Color("8fd0e8"), Color("d8f0ec")],
	"sunset": [Color("e8875a"), Color("fbd99a")],
	"night": [Color("1c2450"), Color("4a5a94")],
	"storm": [Color("3a4356"), Color("76839a")],
	"fog": [Color("9fb0b4"), Color("d5dedd")],
	"fire": [Color("7a2320"), Color("ee8a3c")],
}
const PAPER := Color("f6ecd2")
const INK := Color("3a2a1c")

# The book lying open on the table, in a 1600 x 900 space that is scaled to fit the window.
const CX := 800.0
const TOP := 292.0
const BOTTOM := 706.0
const HALF_TOP := 545.0
const HALF_BOTTOM := 665.0

const FOLD_TIME := 0.35
const TURN_TIME := 0.75
const POP_TIME := 0.55
const LETTERS_PER_SEC := 42.0

var title := ""
var auto := false              # turns its own pages (for filming)
var pages: Array = []

var _page := -1                # -1 is the closed cover
var _phase := "cover"          # cover, fold, turn, pop
var _pt := 0.0                 # seconds into the phase
var _t := 0.0
var _letters := 0.0
var _popped := {}              # which cut-outs have made their pop sound
var _pass := 0                 # 0 = white paper edge, 1 = colours
var _shade := 0.0              # how folded (so how dark) the cut-out being drawn is
var _base := Transform2D.IDENTITY
var _now := Transform2D.IDENTITY   # the transform of the cut-out being drawn


func _ready() -> void:
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	if Touch.on:
		var skip := MenuKit.new().button("Skip", func(): finished.emit())
		skip.position = Vector2(size.x - Touch.insets(size).y - 110, 14)
		skip.size = Vector2(96, 48)
		add_child(skip)


func _process(delta: float) -> void:
	size = get_viewport_rect().size
	_t += delta
	_pt += delta
	match _phase:
		"cover":
			if _pt > 1.3:
				_begin("turn")
		"fold":
			if _pt >= FOLD_TIME:
				_begin("turn")
		"turn":
			if _pt >= TURN_TIME:
				_page += 1
				_letters = 0.0
				_popped.clear()
				_begin("pop")
		"pop":
			var before := int(_letters)
			_letters += delta * LETTERS_PER_SEC if _pt > 0.5 else 0.0
			if int(_letters) / 4 != before / 4 and _letters < _text().length():
				Sfx.play("quill", null, 0.35, 0.25)
			if auto and _letters > _text().length() + LETTERS_PER_SEC * 1.6:
				advance()
	queue_redraw()


func _begin(phase: String) -> void:
	_phase = phase
	_pt = 0.0
	if phase == "turn":
		Sfx.play("page", null, 0.9)


func _text() -> String:
	return pages[_page].text if _page >= 0 and _page < pages.size() else ""


func _unhandled_input(event: InputEvent) -> void:
	var skip: bool = event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE
	var next: bool = event.is_action_pressed("ui_accept") or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT)
	if skip:
		get_viewport().set_input_as_handled()
		finished.emit()
	elif next:
		get_viewport().set_input_as_handled()
		advance()


## Mouse clicks land on the Control itself, not in _unhandled_input.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		advance()


## First press finishes the writing; the next turns the page.
func advance() -> void:
	if _phase == "cover":
		_begin("turn")
	elif _phase == "pop":
		if _letters < _text().length():
			_letters = _text().length()
		elif _page + 1 >= pages.size():
			finished.emit()
		else:
			_begin("fold")


# =============================================================================================
# The book
# =============================================================================================

func _draw() -> void:
	var k := minf(size.x / 1600.0, size.y / 900.0)
	_base = Transform2D(0.0, Vector2(k, k), 0.0, (size - Vector2(1600, 900) * k) * 0.5)
	draw_rect(Rect2(Vector2.ZERO, size), Color("3b2415"))
	_reset()
	_draw_table()
	if _phase == "cover":
		_draw_cover(0.0)
		return
	var opening := _phase == "turn" and _page < 0
	var turn := clampf(_pt / TURN_TIME, 0.0, 1.0) if _phase == "turn" else 0.0
	var straight := _base
	if opening:
		# The closed book sits in the middle; slide it across as it opens, so the spine ends up there.
		_base = _base * Transform2D(0.0, Vector2(-HALF_BOTTOM * 0.5 * (1.0 - ease(turn, -1.8)), 0))
		_reset()
	_draw_pages(opening, turn)
	if opening:
		_draw_cover(turn)
		_base = straight
		_reset()
		return
	# How far up the scene stands: folding away, or springing up one piece at a time.
	if _phase != "turn":
		_draw_scene(pages[_page], _phase == "fold")
	else:
		_draw_leaf(turn)
	_draw_caption()


func _reset() -> void:
	draw_set_transform_matrix(_base)


func _draw_table() -> void:
	for i in 9:
		var y := -60.0 + i * 122.0
		draw_rect(Rect2(-400, y, 2400, 118), Color("5a3a22").lerp(Color("4c301b"), float(i * 7 % 5) / 4.0))
		for j in 5:
			var w := 220.0 + (i * 97 + j * 53) % 260
			draw_line(Vector2(-300 + j * 460 + (i * 131) % 300, y + 24 + j * 19), Vector2(-300 + j * 460 + (i * 131) % 300 + w, y + 25 + j * 19), Color(0, 0, 0, 0.12), 2.0)
	# Candlelight pooling on the wood.
	for r in 7:
		draw_circle(Vector2(CX, 430), 980.0 - r * 110.0, Color(1.0, 0.78, 0.42, 0.028 + 0.004 * sin(_t * 3.0 + r)))


func _quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, col: Color) -> void:
	draw_primitive(PackedVector2Array([a, b, c, d]), PackedColorArray([col, col, col, col]), PackedVector2Array())


func _draw_pages(opening: bool, turn: float) -> void:
	# Cover boards and the stack of pages underneath.
	var left_too := not opening
	draw_colored_polygon(PackedVector2Array([Vector2(CX - 8, TOP - 14), Vector2(CX + HALF_TOP + 22, TOP - 14), Vector2(CX + HALF_BOTTOM + 34, BOTTOM + 40), Vector2(CX - 8, BOTTOM + 40)]), Color(0, 0, 0, 0.35))
	for s in ([-1.0, 1.0] if left_too else [1.0]):
		_quad(Vector2(CX, TOP - 14), Vector2(CX + s * (HALF_TOP + 18), TOP - 14), Vector2(CX + s * (HALF_BOTTOM + 26), BOTTOM + 28), Vector2(CX, BOTTOM + 28), Color("8c2f2a"))
		for i in 5:
			var o := (4 - i) * 3.0
			_quad(Vector2(CX, TOP), Vector2(CX + s * (HALF_TOP + o), TOP), Vector2(CX + s * (HALF_BOTTOM + o), BOTTOM + o), Vector2(CX, BOTTOM + o), PAPER.darkened(0.05 + 0.05 * (i % 2)))
		_quad(Vector2(CX, TOP), Vector2(CX + s * HALF_TOP, TOP), Vector2(CX + s * HALF_BOTTOM, BOTTOM), Vector2(CX, BOTTOM), PAPER)
		# The page curving down into the spine.
		for i in 10:
			var w := 12.0 + i * 10.0
			_quad(Vector2(CX, TOP), Vector2(CX + s * w, TOP), Vector2(CX + s * w * 1.2, BOTTOM), Vector2(CX, BOTTOM), Color(0.35, 0.22, 0.1, 0.028))
		# Paper fibres.
		for i in 40:
			var u := fposmod(i * 0.6180339, 1.0)
			var v := fposmod(i * 0.3819 + 0.13, 1.0)
			var y := lerpf(TOP + 8, BOTTOM - 8, v)
			var hw := lerpf(HALF_TOP, HALF_BOTTOM, v)
			draw_line(Vector2(CX + s * u * hw * 0.97, y), Vector2(CX + s * u * hw * 0.97 + 9, y + (i % 3) - 1), Color(0.5, 0.36, 0.2, 0.13), 1.5)


## A leaf (or the cover) swinging over the spine, curling as it goes. turn: 0 right, 1 left.
func _leaf_strips(turn: float, hw_top: float, hw_bottom: float, curl: float, front: Color, back: Color) -> void:
	var th := ease(turn, -1.8) * PI
	var n := 14
	var x := 0.0
	var z := 0.0
	for i in n:
		var u := float(i) / n
		var a := clampf(th - curl * sin(turn * PI) * (u - 0.25), 0.0, PI)
		var nx := x + cos(a) / n
		var nz := z + sin(a) / n
		var light := 0.55 + 0.45 * absf(cos(a * 0.9 - 0.25))
		var col := (front if a < PI * 0.5 else back) * Color(light, light, light, 1.0)
		_quad(Vector2(CX + x * hw_top, TOP - z * 330.0), Vector2(CX + nx * hw_top, TOP - nz * 330.0),
			Vector2(CX + nx * hw_bottom, BOTTOM - nz * 420.0), Vector2(CX + x * hw_bottom, BOTTOM - z * 420.0), col)
		x = nx
		z = nz


func _draw_leaf(turn: float) -> void:
	# Its shadow sweeps across the page ahead of it.
	var x := cos(ease(turn, -1.8) * PI)
	_quad(Vector2(CX, TOP), Vector2(CX + x * HALF_TOP * 1.0, TOP), Vector2(CX + x * HALF_BOTTOM, BOTTOM), Vector2(CX, BOTTOM), Color(0, 0, 0, 0.14))
	_leaf_strips(turn, HALF_TOP, HALF_BOTTOM, 1.5, PAPER, PAPER.darkened(0.04))


func _draw_cover(turn: float) -> void:
	if _phase == "cover":
		var drop := (1.0 - _back(clampf(_pt / 0.5, 0.0, 1.0))) * -520.0   # the book lands on the table
		draw_set_transform_matrix(_base * Transform2D(0.0, Vector2(-HALF_BOTTOM * 0.5, drop)))
		_quad(Vector2(CX - 4, TOP + 6), Vector2(CX + HALF_TOP + 34, TOP + 6), Vector2(CX + HALF_BOTTOM + 46, BOTTOM + 52), Vector2(CX - 4, BOTTOM + 52), Color(0, 0, 0, 0.35))
		_quad(Vector2(CX, TOP), Vector2(CX + HALF_TOP + 14, TOP), Vector2(CX + HALF_BOTTOM + 20, BOTTOM + 34), Vector2(CX, BOTTOM + 34), PAPER.darkened(0.12))
		_quad(Vector2(CX, TOP - 14), Vector2(CX + HALF_TOP + 18, TOP - 14), Vector2(CX + HALF_BOTTOM + 26, BOTTOM + 12), Vector2(CX, BOTTOM + 12), Color("a53a32"))
		_quad(Vector2(CX, TOP - 14), Vector2(CX + 44, TOP - 14), Vector2(CX + 52, BOTTOM + 12), Vector2(CX, BOTTOM + 12), Color("7c2722"))
		var gold := Color("f0c75a")
		for g in [70.0, 80.0]:
			draw_polyline(PackedVector2Array([Vector2(CX + g, TOP + g * 0.3), Vector2(CX + HALF_TOP - g * 0.5 + 26, TOP + g * 0.3), Vector2(CX + HALF_BOTTOM - g * 0.5 + 26, BOTTOM - g * 0.45 + 12), Vector2(CX + g + 6, BOTTOM - g * 0.45 + 12), Vector2(CX + g, TOP + g * 0.3)]), gold, 3.0)
		_centre("NASTY FLOATERS", CX + 330, 410, 60, gold)
		_centre("a pop-up tale of", CX + 334, 462, 24, gold.lightened(0.2))
		_fit(title, CX + 338, 530, 52, 480.0, Color("fff3cf"))
		_reset()
		# An anchor stamped in gold.
		draw_set_transform_matrix(_base * Transform2D(0.0, Vector2(CX + 342 - HALF_BOTTOM * 0.5, 622 + drop)))
		draw_arc(Vector2(0, -34), 9, 0, TAU, 16, gold, 5.0)
		draw_line(Vector2(0, -25), Vector2(0, 34), gold, 6.0)
		draw_line(Vector2(-18, -12), Vector2(18, -12), gold, 6.0)
		draw_arc(Vector2(0, 4), 30, 0.15, PI - 0.15, 20, gold, 6.0)
		_reset()
	else:
		_leaf_strips(turn, HALF_TOP + 18, HALF_BOTTOM + 26, 0.0, Color("a53a32"), Color("d9b98a"))


func _centre(s: String, x: float, y: float, fs: int, col: Color) -> void:
	draw_string(FONT, Vector2(x - FONT.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * 0.5, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _fit(s: String, x: float, y: float, fs: int, w: float, col: Color) -> void:
	while fs > 18 and FONT.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > w:
		fs -= 2
	_centre(s, x, y, fs, col)


## The words, written along a strip of paper at the foot of the book.
func _draw_caption() -> void:
	var r := Rect2(170, 752, 1260, 124)
	draw_rect(Rect2(r.position + Vector2(5, 7), r.size), Color(0, 0, 0, 0.35))
	draw_rect(r, PAPER)
	draw_rect(r.grow(-7), Color("b08a55"), false, 2.0)
	var fs := 27
	var text := _text()
	var lines := _wrap(text, fs, r.size.x - 70)
	if lines.size() > 3:
		fs = 22
		lines = _wrap(text, fs, r.size.x - 70)
	var left := int(_letters) if _phase == "pop" else (text.length() if _phase == "fold" else 0)
	var lh := fs + 7.0
	var y := r.get_center().y - lines.size() * lh * 0.5 + fs * 0.86
	for l in lines:
		var w := FONT.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(FONT, Vector2(CX - w * 0.5, y), l.left(maxi(0, left)), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, INK)
		left -= l.length() + 1
		y += lh
	if _phase == "pop" and _letters >= text.length() and int(_t * 2.0) % 2 == 0:
		draw_colored_polygon(PackedVector2Array([Vector2(1398, 848), Vector2(1398, 864), Vector2(1412, 856)]), Color("a53a32"))
	var hint := "[SPACE] or click: next      [ESC] skip      page %d of %d" % [maxi(1, _page + 1), pages.size()]
	if Touch.on:
		hint = "Tap to turn the page      %d of %d" % [maxi(1, _page + 1), pages.size()]
	_centre(hint, CX, 895, 15, Color(1, 0.95, 0.85, 0.6))


func _wrap(text: String, fs: int, width: float) -> Array:
	var out := []
	var line := ""
	for word in text.split(" "):
		var trial := word if line == "" else line + " " + word
		if line != "" and FONT.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
			out.append(line)
			line = word
		else:
			line = trial
	out.append(line)
	return out


# =============================================================================================
# Standing the scene up
# =============================================================================================

## Overshoots, then settles: the springy unfold of a paper pop-up.
static func _back(x: float) -> float:
	var c := 1.9
	return 1.0 + (c + 1.0) * pow(x - 1.0, 3.0) + c * pow(x - 1.0, 2.0)


func _up(delay: float, folding: bool, key: int) -> float:
	if folding:
		return clampf(1.0 - _pt / FOLD_TIME, 0.0, 1.0)
	var x := clampf((_pt - delay) / POP_TIME, 0.0, 1.0)
	if x > 0.0 and not _popped.has(key):
		_popped[key] = true
		Sfx.play("pop", null, 0.7, 0.2)
	return _back(x)


func _draw_scene(page: Dictionary, folding: bool) -> void:
	var sway := sin(_t * 0.7) * 1.0     # the reader's head moving a little: nearer rows shift more
	_draw_backdrop(page.get("sky", "day"), _up(0.0, folding, -1), sway)
	_draw_sea(page.get("sky", "day"), _up(0.05, folding, -2))
	var props: Array = page.get("props", []).duplicate()
	var order := range(props.size())
	order.sort_custom(func(a, b): return float(props[a].get("row", 1)) < float(props[b].get("row", 1)))
	var n := 0
	for i in order:
		var pr: Dictionary = props[i]
		var row := clampf(float(pr.get("row", 1)), 0.0, 3.0)
		var up := _up(0.18 + n * 0.13, folding, i)
		n += 1
		if up <= 0.02:
			continue
		var by := lerpf(TOP + 52, BOTTOM - 26, row / 3.0)
		var hw := lerpf(HALF_TOP, HALF_BOTTOM, (by - TOP) / (BOTTOM - TOP)) * 0.93
		var x := CX + (clampf(float(pr.get("x", 0.5)), 0.0, 1.0) * 2.0 - 1.0) * hw + sway * (row - 1.0) * 5.0
		var sc := float(pr.get("size", 1.0)) * lerpf(0.82, 1.12, row / 3.0)
		var rot := 0.0
		var lift := 0.0
		var ph: float = i * 1.7
		match pr.get("move", "bob" if pr.art in ["ship", "enemy_ship", "ghost_ship", "merchant", "rowboat"] else "sway"):
			"bob":
				lift = sin(_t * 2.0 + ph) * 5.0
				rot = sin(_t * 1.6 + ph) * 0.045
			"sway": rot = sin(_t * 1.3 + ph) * 0.03
			"shake": rot = sin(_t * 17.0 + ph) * 0.02
			"slide": x += sin(_t * 0.9 + ph) * 46.0
			"rise": lift = -maxf(0.0, 1.0 - _pt * 0.55) * 60.0 + sin(_t * 1.8 + ph) * 4.0
		if pr.art in ["sun", "moon", "cloud", "storm_cloud"]:
			# Hung on paper strings from the top of the backdrop.
			_reset()     # the last cut-out left its own transform behind
			var hang := 205.0 * up
			var at := Vector2(x, TOP - hang + sin(_t * 1.1 + ph) * 3.0)
			draw_line(Vector2(x, TOP - 262.0 * up), at, Color(1, 1, 1, 0.5), 2.0)
			_cutout(pr.art, at, Vector2(sc, sc * clampf(up, 0.0, 1.0)), rot * 1.6, pr.get("flip", false), up, ph)
			continue
		# A soft shadow, thrown forward on to the page.
		draw_set_transform_matrix(_base * Transform2D(0.0, Vector2(sc, sc * 0.2), 0.0, Vector2(x + 12, by + 3)))
		draw_circle(Vector2.ZERO, 88.0, Color(0.2, 0.12, 0.05, 0.2 * clampf(up, 0.0, 1.0)))
		_cutout(pr.art, Vector2(x, by - lift), Vector2(sc, sc * up), rot, pr.get("flip", false), up, ph)
	_reset()


## The backdrop is one card creased down the middle, hinged on the spine like the real thing.
func _draw_backdrop(sky: String, up: float, sway: float) -> void:
	var cols: Array = SKIES[sky]
	var h := 268.0 * up
	var spine := Vector2(CX, TOP + 14)
	for s in [-1.0, 1.0]:
		var edge := Vector2(CX + s * 520.0, TOP + 44)
		var tilt := Vector2(s * 16.0 * up + sway * 3.0, 0)
		var top_c := spine - Vector2(0, h) + Vector2(sway * 3.0, 0)
		var top_e := edge - Vector2(0, h) + tilt
		var dark := 0.0 if s < 0 else 0.07     # the right half turns away from the candle
		dark += (1.0 - clampf(up, 0.0, 1.0)) * 0.5
		_quad(spine + Vector2(0, -h - 8), top_e + Vector2(s * 9, -8), edge + Vector2(s * 9, 3), spine + Vector2(0, 3), Color.WHITE.darkened(dark * 0.6))
		draw_primitive(PackedVector2Array([top_c, top_e, edge, spine]),
			PackedColorArray([cols[0].darkened(dark), cols[0].darkened(dark), cols[1].darkened(dark), cols[1].darkened(dark)]), PackedVector2Array())
		if sky in ["night", "storm"] and up > 0.6:
			for i in 14:
				var u := fposmod(sin(i * 12.99 + s) * 437.58, 1.0)
				var v := fposmod(sin(i * 78.23 + s * 3.0) * 437.58, 1.0) * 0.8 + 0.1
				var p := top_c.lerp(top_e, u).lerp(spine.lerp(edge, u), v)
				if sky == "night":
					draw_circle(p, 2.0 + 1.2 * sin(_t * 3.0 + i * 2.0), Color("fff0b0"))
				else:
					draw_line(p, p + Vector2(-5, 17), Color(1, 1, 1, 0.35), 2.0)
	if sky == "storm" and fmod(_t, 6.0) < 0.6:
		var glow := 0.28 * sin(fmod(_t, 6.0) / 0.6 * PI)   # a soft glow, not a strobe: safer for photosensitive players
		_quad(spine - Vector2(0, h), Vector2(CX + 536, TOP + 44 - h), Vector2(CX + 520, TOP + 44), spine, Color(1, 1, 1, glow))
		_quad(spine - Vector2(0, h), Vector2(CX - 536, TOP + 44 - h), Vector2(CX - 520, TOP + 44), spine, Color(1, 1, 1, glow))


## Rows of paper waves on sliding tabs, each going the opposite way to its neighbour.
func _draw_sea(sky: String, up: float) -> void:
	var tint: Color = {"night": Color("2f5f86"), "storm": Color("3e6474"), "fire": Color("7a5a56"), "fog": Color("7fa3a6"), "sunset": Color("4a8a96")}.get(sky, Color("3aa0b4"))
	# A wash of watercolour on the pages themselves.
	var wash := Color(tint, 0.3 * clampf(up, 0.0, 1.0))
	for s in [-1.0, 1.0]:
		_quad(Vector2(CX, TOP + 30), Vector2(CX + s * (HALF_TOP - 12), TOP + 46), Vector2(CX + s * (HALF_BOTTOM - 22), BOTTOM - 8), Vector2(CX, BOTTOM - 8), wash)
	for r in 4:
		var y := lerpf(TOP + 66, BOTTOM - 4, r / 3.0)
		var hw := lerpf(HALF_TOP, HALF_BOTTOM, (y - TOP) / (BOTTOM - TOP)) - 26.0
		var slide := sin(_t * 1.2 + r * PI) * 13.0
		var pts := PackedVector2Array()
		var n := 26
		var h := (19.0 + r * 3.0) * clampf(up, 0.0, 1.15)
		for i in n * 3 + 1:
			var u := float(i) / (n * 3)
			var x := CX - hw + u * hw * 2.0
			pts.append(Vector2(x, y - h * (0.55 + 0.45 * absf(sin((x + slide) * 0.0615)))))
		if h > 2.0:
			var col := tint.lightened(0.2 - r * 0.07)
			for i in pts.size() - 1:
				_quad(pts[i], pts[i + 1], Vector2(pts[i + 1].x, y + 7), Vector2(pts[i].x, y + 7), col)
			draw_polyline(pts, Color(1, 1, 1, 0.85), 3.0)


func _cutout(art: String, at: Vector2, sc: Vector2, rot: float, flip: bool, up: float, ph: float) -> void:
	_shade = (1.0 - clampf(up, 0.0, 1.0)) * 0.55
	var x := Transform2D(rot, Vector2(-sc.x if flip else sc.x, maxf(sc.y, 0.001)), 0.0, at)
	_now = _base * x
	draw_set_transform_matrix(_now)
	for p in 2:
		_pass = p
		call("_art_" + art, _t + ph)


# --- Cutting tools -----------------------------------------------------------------------------

func _poly(pts: Array, col: Color) -> void:
	var v := PackedVector2Array()
	for i in range(0, pts.size(), 2):
		v.append(Vector2(pts[i], pts[i + 1]))
	if _pass == 0:
		v.append(v[0])
		var edge := Color.WHITE.darkened(_shade)
		draw_polyline(v, edge, 11.0)
		for p in v:
			draw_circle(p, 5.5, edge)
	else:
		draw_colored_polygon(v, col.darkened(_shade))


func _dot(x: float, y: float, r: float, col: Color) -> void:
	if _pass == 0:
		draw_circle(Vector2(x, y), r + 5.5, Color.WHITE.darkened(_shade))
	else:
		draw_circle(Vector2(x, y), r, col.darkened(_shade))


func _stick(a: Vector2, b: Vector2, w: float, col: Color) -> void:
	if _pass == 0:
		draw_line(a, b, Color.WHITE.darkened(_shade), w + 9.0)
	else:
		draw_line(a, b, col.darkened(_shade), w)


## Details that are printed on, not cut out: no white edge.
func _ink_poly(pts: Array, col: Color) -> void:
	if _pass == 1:
		_poly(pts, col)


func _ink_dot(x: float, y: float, r: float, col: Color) -> void:
	if _pass == 1:
		_dot(x, y, r, col)


func _ink_line(a: Vector2, b: Vector2, w: float, col: Color) -> void:
	if _pass == 1:
		draw_line(a, b, col.darkened(_shade), w)


# =============================================================================================
# The cut-outs. Base at (0, 0), standing up towards -y, roughly 200 wide.
# =============================================================================================

func _boat(hull: Color, trim: Color, sail: Color, flag: Color, t: float) -> void:
	_stick(Vector2(-28, -40), Vector2(-28, -168), 7, Color("5a3a22"))
	_stick(Vector2(36, -40), Vector2(36, -146), 7, Color("5a3a22"))
	var puff := 6.0 + sin(t * 2.3) * 4.0
	_poly([-66, -152, 6, -152, 10 + puff, -112, 4, -66, -70, -66, -60 + puff, -110], sail)
	_poly([12, -132, 70, -132, 74 + puff, -100, 68, -64, 8, -64, 18 + puff, -98], sail)
	_ink_poly([-61 + puff * 0.8, -121, 9 + puff * 0.8, -121, 10 + puff, -103, -60 + puff, -103], flag)
	_ink_poly([17 + puff * 0.8, -108, 73 + puff * 0.8, -108, 74 + puff, -92, 18 + puff, -92], flag)
	var f := sin(t * 7.0) * 4.0
	_poly([-28, -190, 6, -186 + f, 4, -174 + f, -28, -170], flag)
	_poly([-98, -62, -70, -50, 72, -50, 106, -66, 84, -14, 66, 4, -66, 4, -84, -14], hull)
	_ink_poly([-93, -47, 98, -47, 94, -36, -89, -36], trim)
	for i in 5:
		_ink_dot(-54 + i * 28, -22, 5.5, Color("2a1a10"))


func _art_ship(t: float) -> void:
	_boat(Color("8c5a33"), Color("e8b84a"), Color("f5e6c4"), Color("d8433a"), t)


func _art_enemy_ship(t: float) -> void:
	_boat(Color("463a3a"), Color("8a2c2c"), Color("8f8a88"), Color("1d1a1c"), t)
	_ink_dot(-24, -112, 10, Color("f2eee0"))
	_ink_dot(-28, -113, 2.6, Color("1d1a1c"))
	_ink_dot(-20, -113, 2.6, Color("1d1a1c"))


func _art_merchant(t: float) -> void:
	_boat(Color("a8703c"), Color("4f9a58"), Color("fbf3dc"), Color("4f9a58"), t)
	_poly([-60, -72, -34, -72, -34, -50, -60, -50], Color("c89552"))
	_poly([46, -68, 68, -68, 68, -50, 46, -50], Color("c89552"))


func _art_ghost_ship(t: float) -> void:
	var glow := Color("8dffb4")
	if _pass == 1:
		draw_circle(Vector2(0, -90), 128.0, Color(0.5, 1.0, 0.7, 0.10 + 0.05 * sin(t * 2.5)))
	_boat(Color("3f5a52"), glow, Color("a9d6bd"), Color("4d7a68"), t)
	for x in [-46.0, -8.0, 42.0]:
		_ink_poly([x, -66, x + 9, -66, x + 4, -80], Color("dfe9df"))
	_ink_dot(94, -72, 8, glow)
	_ink_dot(-92, -70, 8, glow)


func _art_rowboat(t: float) -> void:
	var o := sin(t * 3.0) * 13.0
	_stick(Vector2(-6, -40), Vector2(-46 + o, 2), 6, Color("6b4428"))
	draw_set_transform_matrix(_now.translated_local(Vector2(4, -26)).scaled_local(Vector2(0.62, 0.62)))
	_art_captain(t)
	draw_set_transform_matrix(_now)
	_poly([-80, -42, 82, -42, 60, 2, -58, 2], Color("a8703c"))
	_ink_poly([-77, -36, 79, -36, 76, -29, -73, -29], Color("6b4428"))


func _art_captain(t: float) -> void:
	var wave := sin(t * 4.0) * 0.35
	var coat := Color("2f5a9a")
	var skin := Color("c98a5e")
	_stick(Vector2(34, -84), Vector2(34, -84) + Vector2.from_angle(-1.0 + wave) * 48.0, 15, coat)
	var hand := Vector2(34, -84) + Vector2.from_angle(-1.0 + wave) * 54.0
	_dot(hand.x, hand.y, 9, skin)
	_poly([-36, -98, 36, -98, 48, 0, -48, 0], coat)
	_ink_poly([-8, -98, 8, -98, 12, 0, -12, 0], Color("f5e6c4"))
	for i in 3:
		_ink_dot(-19, -78 + i * 24, 4, Color("f0c75a"))
		_ink_dot(19, -78 + i * 24, 4, Color("f0c75a"))
	_dot(0, -124, 31, skin)
	_ink_poly([-18, -104, 18, -104, 10, -88, -10, -88], Color("7a4a2c"))   # a scarf up to the chin
	_ink_dot(12, -128, 4, Color("20140c"))
	_ink_poly([-20, -136, -3, -136, -3, -121, -20, -121], Color("20140c"))   # eyepatch
	_ink_line(Vector2(-30, -140), Vector2(30, -134), 3, Color("20140c"))
	_ink_line(Vector2(2, -111), Vector2(16, -114), 3, Color("8a4a34"))
	# A very big hat.
	_poly([-70, -142, 70, -142, 50, -164, 30, -200, 0, -186, -30, -200, -50, -164], Color("2a1f2c"))
	_ink_poly([-61, -146, 61, -146, 54, -154, -54, -154], Color("f0c75a"))
	_ink_dot(0, -171, 9, Color("f2eee0"))
	_ink_dot(-3, -172, 2.2, Color("2a1f2c"))
	_ink_dot(3, -172, 2.2, Color("2a1f2c"))


func _art_port(t: float) -> void:
	_poly([-160, 0, -146, -28, 150, -28, 164, 0], Color("d8bd82"))
	var walls := [Color("e8c9a0"), Color("d98f6a"), Color("9cc0c4"), Color("ecd9b0")]
	var xs := [-138, -76, -10, 50]
	var hs := [70, 104, 82, 62]
	for i in 4:
		var x: float = xs[i]
		var h: float = hs[i]
		_poly([x, -26, x, -26 - h, x + 54, -26 - h, x + 54, -26], walls[i])
		_poly([x - 7, -26 - h, x + 27, -62 - h, x + 61, -26 - h], Color("a9443a") if i % 2 == 0 else Color("6a4a3a"))
		_ink_poly([x + 10, -12 - h * 0.7, x + 22, -12 - h * 0.7, x + 22, -28 - h * 0.7, x + 10, -28 - h * 0.7], Color("ffe08a"))
		_ink_poly([x + 32, -12 - h * 0.7, x + 44, -12 - h * 0.7, x + 44, -28 - h * 0.7, x + 32, -28 - h * 0.7], Color("ffe08a"))
	_poly([116, -26, 122, -146, 146, -146, 152, -26], Color("f2eee0"))
	_ink_poly([118.5, -76, 149.5, -76, 148, -104, 120, -104], Color("c8423a"))
	_poly([114, -146, 134, -174, 154, -146], Color("c8423a"))
	_ink_dot(134, -152, 7 + sin(t * 3.0) * 2.0, Color("ffe04a"))


func _palm(x: float, y: float, h: float, t: float, burnt := false) -> void:
	var top := Vector2(x + 12 + sin(t * 1.4 + x) * 4.0, y - h)
	_stick(Vector2(x, y), top, 9, Color("8a5f38"))
	for i in 5:
		var a := -PI * 0.5 + (i - 2) * 0.72 + sin(t * 1.6 + i) * 0.05
		var tip := top + Vector2.from_angle(a) * 44.0 + Vector2(0, absf(i - 2) * 10.0)
		var wide := (tip - top).normalized().orthogonal() * 6.5
		var mid := top.lerp(tip, 0.5) - Vector2(0, 6)
		_poly([top.x, top.y, mid.x + wide.x, mid.y + wide.y, tip.x, tip.y, mid.x - wide.x, mid.y - wide.y], Color("5a3a22") if burnt else (Color("3f9a4c") if i % 2 == 0 else Color("358442")))


func _art_island(t: float) -> void:
	_poly([-120, 0, -92, -24, -30, -40, 40, -36, 96, -22, 122, 0], Color("ecd08e"))
	_ink_poly([-74, -20, -26, -40, 38, -36, 74, -20, 20, -14, -40, -12], Color("67b05a"))
	_palm(-30, -30, 92, t)
	_palm(34, -28, 68, t + 1.0)


func _flame(x: float, y: float, h: float, t: float) -> void:
	var f := h * (1.0 + 0.16 * sin(t * 13.0 + x))
	var s := sin(t * 9.0 + x) * 5.0
	_poly([x - h * 0.3, y, x - h * 0.36, y - f * 0.42, x - h * 0.12 + s, y - f * 0.62, x + s, y - f, x + h * 0.2, y - f * 0.55, x + h * 0.34, y - f * 0.38, x + h * 0.28, y], Color("f2702a"))
	_ink_poly([x - h * 0.16, y, x - h * 0.17, y - f * 0.3, x + s * 0.6, y - f * 0.62, x + h * 0.17, y - f * 0.28, x + h * 0.14, y], Color("ffd34a"))


func _art_burning_island(t: float) -> void:
	_poly([-120, 0, -92, -24, -30, -40, 40, -36, 96, -22, 122, 0], Color("9a7a58"))
	_ink_poly([-74, -20, -26, -40, 38, -36, 74, -20, 20, -14, -40, -12], Color("5a4a3a"))
	_palm(-30, -30, 88, t, true)
	_flame(-20, -112, 58, t)
	_flame(-74, -20, 46, t + 1.0)
	_flame(44, -28, 78, t + 2.0)
	_flame(80, -18, 40, t + 3.0)


func _art_kraken(t: float) -> void:
	var skin := Color("b03a5c")
	var pale := Color("e88aa0")
	for i in 8:
		var s := -1.0 if i < 4 else 1.0
		var k := i % 4
		var p := Vector2(s * (30 + k * 20), 0)
		var a := -PI * 0.5 + s * (0.12 + k * 0.36)
		for seg in 9:
			var bend := s * (0.17 - k * 0.02) * (1.0 + 0.6 * sin(t * 2.2 + seg * 0.5 + i * 1.3))
			var q := p + Vector2.from_angle(a) * (18.0 - k * 1.5)
			var w := lerpf(23.0, 6.0, seg / 8.0)
			_stick(p, q, w, skin)
			_dot(q.x, q.y, w * 0.5, skin)
			if seg % 2 == 0:
				_ink_dot(p.x + s * w * 0.1, p.y - 4, w * 0.2, pale)
			p = q
			a += bend
	_poly([-64, 0, -72, -50, -66, -104, -38, -148, 0, -162, 38, -148, 66, -104, 72, -50, 64, 0], skin)
	for m in [[-34, -120, 8], [22, -134, 6], [40, -106, 7], [-10, -138, 5]]:
		_ink_dot(m[0], m[1], m[2], Color("8e2a48"))
	var blink := 0.12 if fmod(t, 3.7) < 0.14 else 1.0
	for s in [-1.0, 1.0]:
		_dot(s * 27, -70, 18, Color("fff3c0"))
		_ink_poly([s * 27 - 6, -70 - 14 * blink, s * 27 + 6, -70 - 14 * blink, s * 27 + 6, -70 + 14 * blink, s * 27 - 6, -70 + 14 * blink], Color("20101a"))
	_ink_poly([-58, -98, -12, -84, -14, -76, -58, -86], Color("8e2a48"))
	_ink_poly([58, -98, 12, -84, 14, -76, 58, -86], Color("8e2a48"))
	_ink_poly([-22, -34, 22, -34, 12, -16, 0, -10, -12, -16], Color("43121f"))


func _art_dinosaur(t: float) -> void:
	var skin := Color("4f8a3f")
	var dark := Color("37682f")
	var hot := Color("f0a02a")
	_poly([-60, -40, -108, -34, -160, -58 + sin(t * 2.0) * 9.0, -112, -12, -56, 0], skin)
	for i in 7:
		var x := -74.0 + i * 19.0
		var y := -58.0 - sin(i / 6.0 * PI * 0.8) * 68.0
		_poly([x - 12, y + 14, x + 2, y - 26, x + 15, y + 6], hot if int(t * 3.0 + i) % 4 != 0 else Color("ffd34a"))
	_poly([-72, 0, -78, -46, -52, -92, -10, -120, 26, -124, 48, -96, 52, -46, 40, 0], skin)
	_ink_poly([18, -100, 44, -92, 48, -46, 36, -6, 10, -6, 18, -52], Color("cfd68a"))
	_poly([34, -72, 62, -66 + sin(t * 5.0) * 5.0, 66, -56, 36, -58], dark)
	var jaw := 7.0 + 7.0 * absf(sin(t * 2.4))
	var roar := jaw > 11.0
	if roar:
		_flame_sideways(122, -139 + jaw * 0.5, 100, t)
	_poly([42, -128, 118, -134 + jaw, 114, -122 + jaw, 58, -110 + jaw * 0.6, 34, -112], dark)
	_poly([8, -118, 14, -164, 42, -184, 84, -178, 122, -158, 122, -142, 60, -138, 40, -112], skin)
	for i in 5:
		_ink_poly([70 + i * 11, -141, 80 + i * 11, -142, 75 + i * 11, -131], Color.WHITE)
	_poly([28, -176, 22, -204, 44, -182], Color("f2e6c0"))
	_dot(62, -164, 9, Color("fff3c0"))
	_ink_dot(65, -164, 4.5, Color("20140c"))
	_ink_line(Vector2(50, -178), Vector2(74, -170), 5, dark)
	_poly([-52, 6, -56, -30, -22, -30, -16, 6], dark)
	_poly([10, 6, 8, -26, 38, -26, 44, 6], dark)


func _flame_sideways(x: float, y: float, w: float, t: float) -> void:
	var f := w * (1.0 + 0.12 * sin(t * 17.0))
	var s := sin(t * 21.0) * 7.0
	_poly([x, y - 7, x + f * 0.35, y - 24 + s, x + f * 0.6, y - 18, x + f, y - 30 + s, x + f * 0.86, y - 4, x + f * 1.08, y + 14 - s, x + f * 0.6, y + 16, x + f * 0.3, y + 20, x, y + 6], Color("f2702a"))
	_ink_poly([x + 4, y - 3, x + f * 0.4, y - 11, x + f * 0.74, y - 3 + s * 0.4, x + f * 0.4, y + 9, x + 4, y + 3], Color("ffd34a"))


func _art_shark(t: float) -> void:
	# Bursting up out of the page, jaws snapping.
	var jaw := 0.3 + 0.7 * absf(sin(t * 2.1))
	var skin := Color("5f7f98")
	_poly([-66, 0, -74, -60, -62, -118, -26, -170 - jaw * 14, 22, -196 - jaw * 22, 46, -186 - jaw * 24, 30, -142 - jaw * 8, 34, -110, 62, -98 + jaw * 14, 74, -84 + jaw * 18, 70, -66, 74, 0], skin)
	_ink_poly([18, 0, 30, -56, 44, -92 + jaw * 12, 62, -90 + jaw * 14, 70, -80 + jaw * 14, 68, -60, 72, 0], Color("eef2ee"))
	_ink_poly([34, -178 - jaw * 23, 26, -142 - jaw * 7, 28, -108, 62, -98 + jaw * 14, 46, -122, 42, -148 - jaw * 10], Color("8a2030"))
	for i in 4:
		var u := i / 4.0
		var a := Vector2(40, -176 - jaw * 22).lerp(Vector2(27, -132 - jaw * 4), u)
		_ink_poly([a.x, a.y, a.x + 13, a.y + 9, a.x - 3, a.y + 13], Color.WHITE)
		var b := Vector2(32, -108).lerp(Vector2(60, -97 + jaw * 14), u)
		_ink_poly([b.x, b.y, b.x + 8, b.y - 14, b.x + 11, b.y + 3], Color.WHITE)
	_dot(-8, -146, 8, Color("20140c"))
	_ink_dot(-6, -148, 2.6, Color.WHITE)
	for i in 3:
		_ink_line(Vector2(-34 + i * 13, -92), Vector2(-30 + i * 13, -60), 4, Color("46617a"))
	_poly([-62, -96, -122, -112 + sin(t * 3.0) * 5.0, -70, -48], Color("4d6b84"))
	_poly([26, -44, 98, -20 + sin(t * 3.0) * 6.0, 32, -14], Color("4d6b84"))
	_splash_paper(t)


func _splash_paper(t: float) -> void:
	for i in 7:
		var x := -96.0 + i * 32.0
		var h := 22.0 + 12.0 * absf(sin(t * 3.0 + i * 1.9))
		_poly([x - 17, 6, x - 5, -h, x + 4, -h * 0.55, x + 17, 6], Color("bfe6e6"))


func _art_fin(t: float) -> void:
	_poly([-46, 0, -20, -52, 24, -84, 16, -40, 32, 0], Color("5f7f98"))
	_ink_line(Vector2(-22, -10), Vector2(4, -56), 4, Color("46617a"))
	_poly([-66, 6, -44, -8 - sin(t * 3.0) * 3.0, -14, 2, 14, -8 + sin(t * 3.0) * 3.0, 58, 6], Color("bfe6e6"))


func _art_chest(t: float) -> void:
	var open := 26.0 + 5.0 * sin(t * 1.7)
	_poly([-62, -58, -56, -58 - open - 26, 54, -58 - open - 26, 60, -58], Color("7a4a26"))
	for i in 9:
		_dot(-46 + i * 11.5, -62 - absf(sin(i * 2.1)) * 13.0, 9, Color("ffd23f"))
	_poly([-64, -58, 64, -58, 58, 0, -58, 0], Color("9a6234"))
	for x in [-44, 34]:
		_ink_poly([x, -58, x + 12, -58, x + 12, 0, x, 0], Color("e0ac3c"))
	_ink_poly([-11, -50, 11, -50, 11, -26, -11, -26], Color("e0ac3c"))
	_ink_dot(0, -40, 4, Color("3a2410"))
	var g := int(t * 2.0) % 4
	var at: Array = [[-30, -84], [26, -92], [4, -78], [44, -74]][g]
	for a in 4:
		_ink_line(Vector2(at[0], at[1]), Vector2(at[0], at[1]) + Vector2.from_angle(a * PI * 0.5) * 14.0, 3, Color.WHITE)


func _art_map(t: float) -> void:
	_poly([-120, 0, -112, -160, -60, -170, 0, -160, 60, -172, 116, -160, 122, 0, 62, -10, 0, 0, -62, -10], Color("ecd49a"))
	for x in [-60, 0, 60]:
		_ink_line(Vector2(x, -166), Vector2(x, -6), 2, Color(0.45, 0.3, 0.14, 0.4))
	_ink_dot(-84, -46, 15, Color("8fb868"))
	_ink_dot(-70, -40, 11, Color("8fb868"))
	_ink_dot(40, -88, 17, Color("8fb868"))
	_ink_dot(8, -40, 10, Color("8fb868"))
	# One monster in each corner.
	_ink_dot(-84, -132, 13, Color("b03a5c"))
	for i in 5:
		_ink_line(Vector2(-84, -128), Vector2(-104 + i * 10, -108 + (i % 2) * 5), 4, Color("b03a5c"))
	_ink_poly([72, -120, 96, -120, 100, -110, 68, -110], Color("4d7a68"))
	_ink_poly([80, -122, 98, -124, 84, -148], Color("4d7a68"))
	_ink_poly([76, -26, 108, -26, 104, -52, 92, -38, 82, -46], Color("4f8a3f"))
	_ink_poly([-34, -100, -8, -100, -14, -126], Color("5f7f98"))
	var n := int(t * 4.0) % 9
	for i in n:
		var p := Vector2(-84, -58).bezier_interpolate(Vector2(-50, -130), Vector2(20, -20), Vector2(82, -74), i / 8.0)
		_ink_dot(p.x, p.y, 3.5, Color("a53a32"))
	_ink_line(Vector2(74, -82), Vector2(90, -66), 6, Color("a53a32"))
	_ink_line(Vector2(90, -82), Vector2(74, -66), 6, Color("a53a32"))


func _art_sun(t: float) -> void:
	for i in 12:
		var a := i * TAU / 12.0 + t * 0.25
		var p := Vector2.from_angle(a)
		var q := Vector2(-p.y, p.x) * 8.0
		_poly([p.x * 36 + q.x, p.y * 36 + q.y, p.x * 60, p.y * 60, p.x * 36 - q.x, p.y * 36 - q.y], Color("ffb83a"))
	_dot(0, 0, 36, Color("ffd34a"))
	_ink_dot(-12, -5, 4, Color("8a4a1c"))
	_ink_dot(12, -5, 4, Color("8a4a1c"))
	if _pass == 1:
		draw_arc(Vector2(0, 3), 15, 0.4, PI - 0.4, 12, Color("8a4a1c"), 4.0)


func _art_moon(_t: float) -> void:
	var pts := []
	for i in 17:
		var a := -2.0 + i * 4.0 / 16.0
		pts.append_array([-cos(a) * 42.0, sin(a) * 42.0])
	for i in range(16, -1, -1):
		var a := -2.0 + i * 4.0 / 16.0
		pts.append_array([-cos(a) * 26.0 + 14.0, sin(a) * 36.0])
	_poly(pts, Color("fbe9a8"))


func _puffs(col: Color) -> void:
	for p in [[-52, 0, 26], [-20, -16, 34], [22, -14, 36], [56, 2, 25], [0, 6, 30]]:
		_dot(p[0], p[1], p[2], col)


func _art_cloud(_t: float) -> void:
	_puffs(Color("eef6f8"))


func _art_storm_cloud(t: float) -> void:
	if fmod(t, 2.9) < 0.5:
		_poly([4, 16, 26, 16, 14, 46, 32, 46, -8, 100, 2, 58, -14, 58], Color("ffe04a"))
	_puffs(Color("6b7488"))


func _art_fog_bank(t: float) -> void:
	for i in 7:
		_dot(-132 + i * 44 + sin(t * 0.9 + i) * 9.0, -26 - (i % 3) * 13, 36, Color("dfe8e8") if i % 2 == 0 else Color("cbd8d9"))


func _art_skeleton(t: float) -> void:
	var bone := Color("f2eee0")
	var w := sin(t * 5.0) * 0.3
	for s in [-1.0, 1.0]:
		_stick(Vector2(s * 11, -44), Vector2(s * 17, 0), 8, bone)
		var e := Vector2(s * 24, -88) + Vector2.from_angle(-PI * 0.5 + s * (0.8 + w)) * 30.0
		_stick(Vector2(s * 20, -88), e, 7, bone)
		_dot(e.x, e.y, 7, bone)
	_stick(Vector2(0, -96), Vector2(0, -42), 9, bone)
	for i in 3:
		_stick(Vector2(-20 + i * 3, -88 + i * 14), Vector2(20 - i * 3, -88 + i * 14), 6, bone)
	_dot(0, -122, 25, bone)
	_poly([-13, -106, 13, -106, 11, -90 + absf(w) * 12.0, -11, -90 + absf(w) * 12.0], bone)
	_ink_dot(-9, -124, 7, Color("20140c"))
	_ink_dot(9, -124, 7, Color("20140c"))
	_ink_poly([-3, -110, 3, -110, 0, -117], Color("20140c"))
	_poly([-27, -132, 27, -132, 22, -152, -20, -154], Color("a53a32"))


func _art_crown(t: float) -> void:
	_poly([-62, 0, -72, -66, -36, -36, 0, -86, 36, -36, 72, -66, 62, 0], Color("ffd23f"))
	_ink_poly([-61, -4, 61, -4, 63, -18, -63, -18], Color("d8952a"))
	for p in [[-72, -68], [0, -88], [72, -68]]:
		_dot(p[0], p[1], 8 + sin(t * 3.0 + p[0]) * 1.5, Color("d8433a"))


func _art_teacup(t: float) -> void:
	if _pass == 1:
		for i in 3:
			var p := PackedVector2Array()
			for j in 9:
				p.append(Vector2(-20 + i * 20 + sin(t * 2.0 + j * 0.8 + i) * 5.0, -72 - j * 6))
			draw_polyline(p, Color(1, 1, 1, 0.55), 5.0)
	_poly([50, -52, 76, -54, 78, -26, 44, -18, 46, -28, 66, -32, 66, -44, 50, -42], Color("f2f6f6"))
	_poly([-54, -64, 54, -64, 44, -14, 24, 0, -24, 0, -44, -14], Color("f2f6f6"))
	_ink_poly([-51, -48, 51, -48, 49, -36, -49, -36], Color("3a7aa8"))
	_ink_poly([-50, -63, 50, -63, 48, -57, -48, -57], Color("a8643a"))


func _art_waves(t: float) -> void:
	var pts := [-150, 6]
	for i in 31:
		var x := -150.0 + i * 10.0
		pts.append_array([x, -26 - 26.0 * absf(sin(i * 0.52 + t))])
	pts.append_array([150, 6])
	_poly(pts, Color("3aa0b4"))
