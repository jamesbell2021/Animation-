extends CanvasLayer
## The fast game's screen furniture, kept small: the wave and the kirk doors along the
## top, each keeper's health and gun in a corner of their own view, the crew's level as
## a hair-thin bar across the very top. Things that need saying are said in passing
## (a line that fades), never in a box, except the three knacks at a level and the end.

const GOLD := Color(1.0, 0.8, 0.45)
const PALE := Color(0.9, 0.93, 0.96)
const DIM := Color(0.62, 0.68, 0.74)
const RED := Color(0.95, 0.3, 0.26)
const FROTH := Color(0.74, 0.92, 0.88)

var game: HordeGame

var _root: Control
var _top: Label
var _kirk_bar: ProgressBar
var _kirk_label: Label
var _xp: ProgressBar
var _level: Label
var _scrap: Label
var _combo: Label
var _banner: Label
var _banner_sub: Label
var _banner_dark: TextureRect
var _banner_t := 0.0
var _hint: Label
var _light_bar: ProgressBar
var _light_label: Label
var _seat: Array = []
var _kirk_icon: HordeIcon
var _light_icon: HordeIcon
var _guns := {}
## The seven: a head each under the kirk's bar, and arrows to whoever is being carried off.
var _pips: Array = []
var _arrows: Control
var _end: Control
var _kirk_seen := 0.0
var _kirk_flash := 0.0

func _ready() -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	# A soft dark along the top, for the wave and the seven to be read against: the sky and
	# the slates are dark enough, the shops' white signs aren't.
	_root.add_child(_dusk(118.0, 0.62))
	_xp = _bar(Color(0.35, 0.95, 0.85), Color(0.0, 0.0, 0.0, 0.35))
	_xp.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_xp.custom_minimum_size.y = 5.0
	_xp.offset_bottom = 5.0
	_root.add_child(_xp)
	_top = _label(24, PALE)
	_top.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_top.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_top.position.y = 12.0
	_root.add_child(_top)
	_kirk_bar = _bar(Color(0.85, 0.72, 0.45), Color(0.0, 0.0, 0.0, 0.5))
	_kirk_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_kirk_bar.custom_minimum_size = Vector2(300.0, 8.0)
	_kirk_bar.size = Vector2(300.0, 8.0)
	_kirk_bar.position = Vector2(-150.0, 46.0)
	_root.add_child(_kirk_bar)
	_kirk_label = _label(19, DIM)
	_kirk_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_kirk_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_kirk_label.position.y = 86.0
	_root.add_child(_kirk_label)
	_kirk_icon = HordeIcon.make("door", 24.0, Color(0.85, 0.72, 0.45))
	_kirk_icon.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_kirk_icon.position = Vector2(-182.0, 37.0)
	_root.add_child(_kirk_icon)
	for i in game.folk.all.size():
		var pip := HordeIcon.make("head", 22.0, PALE)
		pip.set_anchors_preset(Control.PRESET_CENTER_TOP)
		pip.position = Vector2(-88.0 + 25.5 * float(i), 60.0)
		_root.add_child(pip)
		_pips.append(pip)
	_light_bar = _bar(Color(1.0, 0.86, 0.55), Color(0.0, 0.0, 0.0, 0.5))
	_light_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_light_bar.custom_minimum_size = Vector2(260.0, 10.0)
	_light_bar.size = Vector2(260.0, 10.0)
	_light_bar.position = Vector2(-130.0, -52.0)
	_root.add_child(_light_bar)
	_light_icon = HordeIcon.make("light", 34.0, GOLD)
	_light_icon.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_root.add_child(_light_icon)
	_light_label = _label(16, DIM)
	_light_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_light_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_light_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_light_label.position.y = -56.0
	_root.add_child(_light_label)
	_level = _label(16, Color(0.5, 0.95, 0.88))
	_level.position = Vector2(36.0, 11.0)
	_root.add_child(_level)
	var glass_icon := HordeIcon.make("glass", 20.0, Color(0.35, 0.95, 0.85))
	glass_icon.position = Vector2(12.0, 11.0)
	_root.add_child(glass_icon)
	_scrap = _label(20, GOLD)
	_scrap.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_scrap.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_scrap.position = Vector2(-42.0, 9.0)
	var scrap_icon := HordeIcon.make("scrap", 24.0, GOLD)
	scrap_icon.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	scrap_icon.position = Vector2(-38.0, 10.0)
	_root.add_child(scrap_icon)
	_scrap.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_root.add_child(_scrap)
	_combo = _label(30, GOLD)
	_combo.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_combo.position = Vector2(190.0, 28.0)
	_root.add_child(_combo)
	# (High up, clear of the fight, and no bigger than it needs to be. A breath of dark behind
	# it, for a white wall's no place to read off.)
	_banner_dark = _shade(Vector2(820.0, 190.0), 0.62)
	_banner_dark.set_anchors_preset(Control.PRESET_CENTER)
	_banner_dark.position = Vector2(-410.0, -329.0)
	_banner_dark.modulate.a = 0.0
	_root.add_child(_banner_dark)
	_banner = _label(40, PALE)
	_banner.set_anchors_preset(Control.PRESET_CENTER)
	_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner.position.y = -272.0
	_banner.modulate.a = 0.0
	_root.add_child(_banner)
	_banner_sub = _label(20, GOLD)
	_banner_sub.set_anchors_preset(Control.PRESET_CENTER)
	_banner_sub.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner_sub.position.y = -222.0
	_banner_sub.modulate.a = 0.0
	_root.add_child(_banner_sub)
	_hint = _label(17, DIM)
	_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint.offset_top = -92.0
	_hint.offset_bottom = -92.0
	_root.add_child(_hint)
	for i in game.seats.size():
		_seat.append(_build_seat(i))
	# Slime on the glass (HordeGore.lens), under everything else.
	var glass := Control.new()
	glass.set_anchors_preset(Control.PRESET_FULL_RECT)
	glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in HordeGore.LENS:
		var blot := ColorRect.new()
		blot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		blot.visible = false
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/lens_slime.gdshader")
		mat.set_shader_parameter("sheet", load("res://art/textures/lens_splats.png"))
		mat.set_shader_parameter("noise", HordeFx.noise())
		blot.material = mat
		glass.add_child(blot)
	_root.add_child(glass)
	_root.move_child(glass, 0)
	_glass = glass
	_arrows = Control.new()
	_arrows.set_anchors_preset(Control.PRESET_FULL_RECT)
	_arrows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrows.draw.connect(_draw_arrows)
	_root.add_child(_arrows)

var _glass: Control

# Each splat on the glass is a square of its own, drawn long enough for its drip.
func _show_lens() -> void:
	var lens: Array = game.gore.lens if game != null and game.gore != null else []
	for i in _glass.get_child_count():
		var blot := _glass.get_child(i) as ColorRect
		blot.visible = i < lens.size()
		if not blot.visible:
			continue
		var b: Dictionary = lens[i]
		var c: Color = b["colour"]
		var old := float(b["life"]) - float(b["t"])
		var wide := float(b["size"]) * _glass.size.y
		var run := float(b["run"]) * (1.0 - exp(-old * 0.8))
		var tall := 1.05 + run
		blot.size = Vector2(wide, wide * tall)
		blot.position = (b["at"] as Vector2) * _glass.size - Vector2(wide, wide) * 0.5
		var mat := blot.material as ShaderMaterial
		mat.set_shader_parameter("stain", Vector3(c.r, c.g, c.b))
		mat.set_shader_parameter("tile", Vector2(float(int(b["seed"]) % 2), float((int(b["seed"]) / 2) % 2)))
		mat.set_shader_parameter("own", float(b["seed"]))
		mat.set_shader_parameter("tall", tall)
		mat.set_shader_parameter("run", run)
		# It slaps on, and thins away at the end.
		mat.set_shader_parameter("left", clampf(float(b["t"]) / 1.1, 0.0, 1.0) * clampf(old / 0.05 + 0.4, 0.0, 1.0))

# How each of the seven stands: in the kirk (gold), out in it (white), carried off (red,
# blinking), gone (dark).
func _show_folk() -> void:
	var blink := fmod(game.time, 0.4) < 0.22
	for i in _pips.size():
		var c := PALE
		match game.folk.all[i].state:
			HordeFolk.INSIDE:
				c = Color(0.85, 0.72, 0.45)
			HordeFolk.CARRIED:
				c = RED if blink else PALE
			HordeFolk.LOST:
				c = Color(0.16, 0.17, 0.19, 0.75)
		(_pips[i] as HordeIcon).set_tint(c)

func _draw_arrows() -> void:
	if game == null or game.folk == null or _end != null:
		return
	var marks: Array = []
	for v in game.folk.all:
		if v.state == HordeFolk.CARRIED:
			marks.append([v.pos + Vector3(0.0, 1.4, 0.0), RED, v.title])
	if _door_t > 0.0 and game.phase == "wave" and game.folk.count(HordeFolk.INSIDE) > 0:
		marks.append([game.swarm.kirk_point + Vector3(0.0, 1.6, 0.0), GOLD, "The kirk"])
	if game.phase == "flee":
		marks.append([game.board_point() + Vector3(0.0, 1.0, 0.0), GOLD, "The Mary Ann"])
	for at: Vector3 in _boiling():
		marks.append([at, FROTH, "The sea boils"])
	var f := ThemeDB.fallback_font if Fonts.logbook() == null else Fonts.logbook()
	var pulse := 0.75 + 0.25 * sin(Time.get_ticks_msec() / 90.0)
	for i in game.seats.size():
		for d: Dictionary in lay_marks(i, marks, f):
			var col: Color = d["col"]
			_arrow(d["at"], d["way"], d["size"], Color(col.r, col.g, col.b, pulse))
			if d["text"] != "":
				_arrows.draw_string_outline(f, d["words"], d["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 6, Color(0.0, 0.0, 0.0, 0.85))
				_arrows.draw_string(f, d["words"], d["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, col)

# Where they're about to come up: one place for each stretch of the shore.
func _boiling() -> Array:
	var out: Array = []
	for c: Churn in get_tree().get_nodes_in_group("churn"):
		if c.left <= 0.0:
			continue
		var at := c.global_position
		var with := -1
		for i in out.size():
			if Geo.flat_dist(out[i], at) < 14.0:
				with = i
		if with < 0:
			out.append(at)
		else:
			out[with] = (out[with] as Vector3).lerp(at, 0.5)
	return out

## Where each mark ([place, colour, words]) goes on a seat's part of the screen: an arrow at its
## edge with the words beside it, or for one that's in sight a mark standing over it (not for
## the sea: that's plain to see). No words are laid on top of others: two of the same thing side
## by side are one arrow, or one line for the both of them, and different ones move apart.
func lay_marks(seat: int, marks: Array, f: Font) -> Array:
	var out: Array = []
	var r: Rect2 = game.cam.rect(seat)
	var mid := r.get_center()
	var cam: Camera3D = game.cam.cams[seat]
	# (Clear of the lines that say which key does what, while they're there.)
	var foot := 96.0 if _hint.text == "" else 152.0
	if (game.seats[seat] as Fighter).building:
		foot = 186.0
	var inner := r.grow_individual(-46.0, -112.0, -46.0, -foot)
	for m: Array in marks:
		var at: Vector3 = m[0]
		var p: Vector2 = game.cam.to_screen(seat, at)
		if cam.is_position_behind(at):
			p = mid + (mid - p).normalized() * r.size.length()
		if m[1] == FROTH and r.has_point(p):
			continue
		if inner.has_point(p):
			var bob := Vector2(0.0, -46.0 - 5.0 * sin(Time.get_ticks_msec() / 120.0))
			out.append({"at": p + bob, "way": Vector2.DOWN, "size": 13.0, "col": m[1], "text": "", "edge": false})
			continue
		var dir := (p - mid).normalized()
		var k := INF
		if absf(dir.x) > 0.001:
			k = minf(k, inner.size.x * 0.5 / absf(dir.x))
		if absf(dir.y) > 0.001:
			k = minf(k, inner.size.y * 0.5 / absf(dir.y))
		var e := inner.get_center() + dir * k
		var text: String = m[2]
		var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		# (On the inner side of the arrow: beside it at the sides, over or under it at top and bottom.)
		var t := e - dir * 34.0 + Vector2(-w * 0.5, 6.0)
		if absf(dir.x) * inner.size.y > absf(dir.y) * inner.size.x:
			t = Vector2(e.x + 28.0 if dir.x < 0.0 else e.x - 28.0 - w, e.y + 6.0)
		t.x = clampf(t.x, r.position.x + 8.0, r.end.x - w - 8.0)
		var box := Rect2(t.x - 4.0, t.y - 17.0, w + 8.0, 23.0)
		var there := out.filter(func(o: Dictionary) -> bool: return o["edge"])
		var same := there.filter(func(o: Dictionary) -> bool: return o["says"] == m[2])
		if same.any(func(o: Dictionary) -> bool: return e.distance_to(o["at"]) < 46.0):
			continue
		if same.any(func(o: Dictionary) -> bool: return o["text"] != "" and box.intersects(o["box"])):
			text = ""
		for n in 6:
			if text == "" or not _covers(box, there):
				break
			box.position.y += -23.0 if e.y > mid.y else 23.0
		out.append({"at": e, "way": dir, "size": 20.0, "col": m[1], "text": text, "edge": true, "says": m[2],
			"words": box.position + Vector2(4.0, 17.0), "box": box})
	return out

static func _covers(box: Rect2, others: Array) -> bool:
	for o: Dictionary in others:
		if o["text"] != "" and box.intersects(o["box"]):
			return true
	return false

func _arrow(at: Vector2, dir: Vector2, s: float, c: Color) -> void:
	var n := Vector2(-dir.y, dir.x)
	var pts := PackedVector2Array([at + dir * s, at - dir * s * 0.5 + n * s * 0.75, at - dir * s * 0.5 - n * s * 0.75])
	var back := PackedVector2Array([at + dir * s * 1.35, at - dir * s * 0.72 + n * s * 1.08, at - dir * s * 0.72 - n * s * 1.08])
	_arrows.draw_colored_polygon(back, Color(0.0, 0.0, 0.0, 0.7 * c.a))
	_arrows.draw_colored_polygon(pts, c)

# A soft patch of dark, thinning out to nothing all round.
func _shade(size: Vector2, dark: float) -> TextureRect:
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.35, 0.7, 1.0])
	ramp.colors = PackedColorArray([Color(0.01, 0.02, 0.04, dark), Color(0.01, 0.02, 0.04, dark * 0.78), Color(0.01, 0.02, 0.04, dark * 0.25), Color(0.01, 0.02, 0.04, 0.0)])
	var tex := GradientTexture2D.new()
	tex.gradient = ramp
	tex.width = 128
	tex.height = 64
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	var t := TextureRect.new()
	t.texture = tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.size = size
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t

func _dusk(height: float, dark: float) -> TextureRect:
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	ramp.colors = PackedColorArray([Color(0.01, 0.02, 0.04, dark), Color(0.01, 0.02, 0.04, dark * 0.62), Color(0.01, 0.02, 0.04, 0.0)])
	var tex := GradientTexture2D.new()
	tex.gradient = ramp
	tex.width = 4
	tex.height = 64
	tex.fill_from = Vector2(0.0, 0.0)
	tex.fill_to = Vector2(0.0, 1.0)
	var t := TextureRect.new()
	t.texture = tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.set_anchors_preset(Control.PRESET_TOP_WIDE)
	t.offset_bottom = height
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t

func _label(size: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _bar(fill: Color, back: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.max_value = 1.0
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var f := StyleBoxFlat.new()
	f.bg_color = fill
	var g := StyleBoxFlat.new()
	g.bg_color = back
	b.add_theme_stylebox_override("fill", f)
	b.add_theme_stylebox_override("background", g)
	return b

func _picture(size_px: Vector2, at: Vector2) -> TextureRect:
	var t := TextureRect.new()
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.size = size_px
	t.position = at
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t

# A gun's silhouette (art/ui/guns, rendered from its model).
func _gun_picture(kind: String) -> Texture2D:
	if not _guns.has(kind):
		var path := "res://art/ui/guns/%s.png" % kind
		_guns[kind] = load(path) if ResourceLoader.exists(path) else null
	return _guns[kind]

func _build_seat(i: int) -> Dictionary:
	var f: Fighter = game.seats[i]
	var d := {}
	var box := Control.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(box)
	d["box"] = box
	var name_l := _label(18, Players.color_of(f.slot))
	name_l.text = HordeNet.name_of(f.slot) if HordeNet.online() else Players.NAMES[f.slot % 4]
	name_l.position = Vector2(14.0, -76.0)
	box.add_child(name_l)
	var hp := _bar(RED, Color(0.0, 0.0, 0.0, 0.55))
	hp.custom_minimum_size = Vector2(230.0, 12.0)
	hp.size = Vector2(230.0, 12.0)
	hp.position = Vector2(14.0, -50.0)
	box.add_child(hp)
	d["hp"] = hp
	# What's in hand: its own shape, and what's left in it. The other gun, small and dim
	# behind it; petrol bombs as bottles.
	var gun := _label(24, PALE)
	gun.position = Vector2(134.0, -36.0)
	box.add_child(gun)
	d["gun"] = gun
	var pic := _picture(Vector2(114.0, 38.0), Vector2(12.0, -40.0))
	box.add_child(pic)
	d["pic"] = pic
	var other := _picture(Vector2(66.0, 22.0), Vector2(200.0, -30.0))
	other.modulate = Color(1.0, 1.0, 1.0, 0.45)
	box.add_child(other)
	d["other"] = other
	var bombs: Array = []
	for n in 5:
		var bi := HordeIcon.make("bomb", 22.0, Color(0.62, 0.8, 0.6))
		bi.position = Vector2(252.0 + 18.0 * float(n), -58.0)
		box.add_child(bi)
		bombs.append(bi)
	d["bombs"] = bombs
	# Third person: a small mark where the shot will go.
	var dot := Control.new()
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.draw.connect(func() -> void:
		dot.draw_arc(Vector2.ZERO, 9.0, 0.0, TAU, 24, Color(0.0, 0.0, 0.0, 0.5), 3.5, true)
		dot.draw_arc(Vector2.ZERO, 9.0, 0.0, TAU, 24, Color(1.0, 0.95, 0.85, 0.9), 1.6, true)
		dot.draw_circle(Vector2.ZERO, 1.8, Color(1.0, 0.95, 0.85)))
	dot.visible = false
	_root.add_child(dot)
	d["dot"] = dot
	var toast := _label(20, GOLD)
	toast.position = Vector2(14.0, -108.0)
	toast.modulate.a = 0.0
	box.add_child(toast)
	d["toast"] = toast
	d["toast_t"] = 0.0
	var down := _label(26, RED)
	down.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(down)
	d["down"] = down
	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 10)
	cards.visible = false
	box.add_child(cards)
	d["cards"] = cards
	var build := _label(17, PALE)
	box.add_child(build)
	d["build"] = build
	return d

# ---- things said in passing ----

func banner(text: String, sub: String = "") -> void:
	_banner.text = text
	_banner_sub.text = sub
	_banner_t = 2.6

var _alert_t := 0.0
## Seconds more the kirk is pointed to, after a blow on its doors.
var _door_t := 0.0
var _alert_bad := true

func alert(text: String, bad: bool) -> void:
	_kirk_label.text = text
	_alert_bad = bad
	_alert_t = 3.0

func toast(seat: int, text: String) -> void:
	if seat < _seat.size():
		(_seat[seat]["toast"] as Label).text = text
		_seat[seat]["toast_t"] = 2.0

## Whether a seat's controls are taken up by the screen (the end's buttons).
func blocking(_seat_i: int) -> bool:
	return _end != null

# ---- the knacks ----

func show_picks(seat: int, keys: Array) -> void:
	var cards: HBoxContainer = _seat[seat]["cards"]
	for c in cards.get_children():
		c.queue_free()
	cards.visible = not keys.is_empty()
	var pad := HordeInput.on_pad(seat)
	for i in keys.size():
		var p: Dictionary = HordePerks.PERKS[keys[i]]
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(210.0, 74.0)
		b.text = "%s   %s\n%s" % [["X", "Y", "B"][i] if pad else str(i + 1), p["name"], p["text"]]
		b.add_theme_font_size_override("font_size", 15)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.05, 0.08, 0.1, 0.86)
		sb.border_color = Color(0.35, 0.95, 0.85, 0.9)
		sb.set_border_width_all(1)
		sb.set_content_margin_all(8)
		b.add_theme_stylebox_override("normal", sb)
		var hov := sb.duplicate() as StyleBoxFlat
		hov.bg_color = Color(0.1, 0.18, 0.2, 0.92)
		b.add_theme_stylebox_override("hover", hov)
		b.add_theme_stylebox_override("pressed", hov)
		b.pressed.connect(game.choose.bind(seat, i + 1))
		cards.add_child(b)

# ---- the end ----

func finish(won: bool) -> void:
	if _end != null:
		return
	# CUTSCENE: the ending is staged by scenes/ui/horde_end.gd; the plain card below is the fallback.
	_end = HordeEnd.play(game, _root, won)
	if _end != null:
		return
	_end = Control.new()
	_end.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_end)
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.01, 0.02, 0.03, 0.55)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_end.add_child(shade)
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_CENTER)
	col.grow_horizontal = Control.GROW_DIRECTION_BOTH
	col.grow_vertical = Control.GROW_DIRECTION_BOTH
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 10)
	_end.add_child(col)
	var head := _label(58, GOLD if won else RED)
	head.text = "Away" if won else ("The last of the seven" if game.lost_to == "folk" else "The keepers fell")
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(head)
	var sub := _label(22, PALE)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var mins := int(game.time) / 60
	sub.text = "Wave %d of %d  ·  %d killed  ·  best run of %d  ·  %d:%02d  ·  score %d" % [game.wave, HordeGame.WAVES, game.swarm.kills, game.best_combo, mins, int(game.time) % 60, game.score]
	col.add_child(sub)
	var each := _label(18, DIM)
	each.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var parts: Array = []
	for f in game.fighters:
		parts.append("%s %d" % [HordeNet.name_of(f.slot) if HordeNet.online() else Players.NAMES[f.slot % 4], f.kills])
	each.text = "   ".join(parts)
	col.add_child(each)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	col.add_child(row)
	var first: Button = null
	if not HordeNet.is_client():
		first = _end_button(row, "Again", game.again)
	var t := _end_button(row, "Title", game.to_title)
	if first == null:
		first = t
		var wait := _label(16, DIM)
		wait.text = "The host can start another."
		wait.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(wait)
	first.grab_focus.call_deferred()

func _end_button(parent: Node, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(170.0, 46.0)
	b.add_theme_font_size_override("font_size", 22)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

# ---- the frame ----

func _process(delta: float) -> void:
	if game == null or game.swarm == null:
		return
	var size := get_viewport().get_visible_rect().size
	if _glass != null:
		_show_lens()
	if game.picking() or _end != null:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# Once it's over there's no more to tell them: what was up is on its way out (HordeEnd).
	if _end != null:
		return
	_show_folk()
	_arrows.queue_redraw()
	# The top.
	if game.phase == "breath":
		_top.text = "Wave %d comes in %d" % [game.wave + 1, int(ceil(maxf(game.phase_t, 0.0)))] if game.wave > 0 else "They come in %d" % int(ceil(maxf(game.phase_t, 0.0)))
	elif game.phase == "wave":
		_top.text = "Wave %d of %d   ·   %d ashore" % [game.wave, HordeGame.WAVES, game.swarm.alive] if game.wave < HordeGame.WAVES else "The last night   ·   %d of the seven left" % game.folk.living()
	elif game.phase == "flee":
		_top.text = "To the boat!"
	else:
		_top.text = ""
	var k := game.kirk_hp / HordeGame.KIRK_HP
	_kirk_bar.value = k
	if k < _kirk_seen - 0.0005:
		_kirk_flash = 1.0
		_door_t = 2.5
	_kirk_seen = k
	_kirk_flash = maxf(0.0, _kirk_flash - delta * 1.5)
	_door_t = maxf(0.0, _door_t - delta)
	_alert_t = maxf(0.0, _alert_t - delta)
	_kirk_label.visible = _alert_t > 0.0
	_kirk_label.modulate.a = clampf(_alert_t / 0.4, 0.0, 1.0)
	Fonts.ink(_kirk_label, Color(1.0, 0.5, 0.4) if _alert_bad else Color(0.6, 1.0, 0.75))
	_kirk_icon.set_tint(Color(0.85, 0.72, 0.45).lerp(RED, maxf(_kirk_flash, 1.0 - smoothstep(0.0, 0.35, k))))
	Fonts.fill(_kirk_bar, Color(0.85, 0.72, 0.45).lerp(RED, maxf(_kirk_flash, 1.0 - smoothstep(0.0, 0.35, k))))
	_xp.value = float(game.xp) / float(maxi(1, game.xp_needed()))
	_level.text = "%d" % game.level
	_scrap.text = "%d" % game.scrap
	_combo.text = "x%d" % game.combo if game.combo >= 5 else ""
	# Two on one screen: clear of the second keeper's corner.
	_light_bar.position.y = -126.0 if game.cam.split() else -52.0
	_light_label.position.y = -130.0 if game.cam.split() else -56.0
	_light_bar.value = game.light.left / HordeLight.TIME if game.light.active() else game.light.charge
	var full: bool = game.light.ready_to_take()
	_light_icon.position = Vector2(-172.0, _light_bar.position.y - 13.0)
	_light_icon.set_tint(GOLD if full or game.light.active() else Color(0.55, 0.56, 0.58))
	_light_icon.modulate.a = 0.65 + 0.35 * sin(Time.get_ticks_msec() / 130.0) if full else 1.0
	_light_label.text = "THE LIGHT IS YOURS" if game.light.active() else ("take the light  ·  %s" % ("B" if HordeInput.on_pad(0) else "E") if full else "")
	Fonts.ink(_light_label, GOLD if full or game.light.active() else DIM)
	_light_label.modulate.a = 0.6 + 0.4 * sin(Time.get_ticks_msec() / 130.0) if full else 1.0
	_combo.modulate.a = clampf(game.combo_t / 0.6, 0.0, 1.0) if not HordeNet.is_client() else 1.0
	_banner_t = maxf(0.0, _banner_t - delta)
	var a := clampf(_banner_t / 0.5, 0.0, 1.0)
	_banner.modulate.a = a
	_banner_sub.modulate.a = a
	_banner_dark.modulate.a = a
	_hint.text = ""
	if game.wave <= 1 and game.time < 26.0:
		_hint.text = "Left stick move · right stick aim and fire · LB boathook · RB kick · A roll · Y build · LT bomb" if HordeInput.on_pad(0) and game.seats.size() == 1 \
			else ("WASD move · mouse aim · hold left button to fire · right button boathook · Q kick · Space roll · E the light · B build · F bomb · Tab gun · V view" if game.seats.size() == 1 else "")
	for i in _seat.size():
		_show_seat(i, delta, size)
		if not (game.picks[i] as Array).is_empty():
			var n := HordeInput.pick_pressed(i)
			if n > 0:
				game.choose(i, n)

func _show_seat(i: int, delta: float, _size: Vector2) -> void:
	var d: Dictionary = _seat[i]
	var f: Fighter = game.seats[i]
	var r := game.cam.rect(i)
	var box: Control = d["box"]
	box.position = Vector2(r.position.x, r.end.y)
	(d["hp"] as ProgressBar).value = float(f.hp) / float(maxi(1, f.max_hp))
	(d["pic"] as TextureRect).texture = _gun_picture(f.gun)
	(d["gun"] as Label).text = "∞" if f.gun == "revolver" else str(f.ammo)
	Fonts.ink(d["gun"], RED if f.gun != "revolver" and f.ammo <= maxi(3, int(float(HordeArms.GUNS[f.gun]["ammo"]) * 0.15)) else PALE)
	var spare := f.found if f.gun == "revolver" else "revolver"
	(d["other"] as TextureRect).visible = spare != ""
	if spare != "":
		(d["other"] as TextureRect).texture = _gun_picture(spare)
	for n in 5:
		((d["bombs"] as Array)[n] as Control).visible = n < f.bombs
	var dot: Control = d["dot"]
	dot.visible = game.cam.looking(i) and not f.down and not f.building
	if dot.visible and f.eyes != null:
		dot.position = r.get_center()
	elif dot.visible:
		dot.position = game.cam.to_screen(i, f.muzzle() + f.aim * game.cam.reach(i))
	d["toast_t"] = maxf(0.0, float(d["toast_t"]) - delta)
	(d["toast"] as Label).modulate.a = clampf(float(d["toast_t"]) / 0.4, 0.0, 1.0)
	var down: Label = d["down"]
	down.visible = f.down
	if down.visible:
		down.text = "DOWN" + ("  %d%%" % roundi(f.revive * 100.0) if f.revive > 0.0 else "")
		down.size = Vector2(r.size.x, 40.0)
		down.position = Vector2(0.0, -r.size.y * 0.5 - 90.0)
	var cards: HBoxContainer = d["cards"]
	if cards.visible:
		cards.position = Vector2((r.size.x - cards.size.x) * 0.5, -cards.size.y - 96.0)
	var build: Label = d["build"]
	build.visible = f.building
	if f.building:
		var parts: Array = []
		for kind: String in HordeBuild.ORDER:
			var p: Dictionary = HordeBuild.PIECES[kind]
			var s := "%s %d" % [p["name"], HordeBuild.cost(kind, f.mod("cost"))]
			parts.append("[ %s ]" % s if kind == game.build_kind(i) else s)
		build.text = "   ".join(parts) + ("\nRT place · X turn · d-pad choose · B done" if HordeInput.on_pad(i) else "\nleft button place · Tab turn · Q E choose · right button done")
		build.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		build.size = Vector2(r.size.x, 50.0)
		build.position = Vector2(0.0, -150.0)
