extends CanvasLayer
## The end of the story: played over the rock under a clear sky, after the keeper's last
## log pages, to the Skye Boat Song. Nothing stands in a box and the sky is never
## covered: first the line the story has been heading for, alone; then the game's name
## and what was saved; then the credits rolling up the screen (the keepers, Kirkhaven's
## seven by name with the lost struck through in pencil, who made it and with what);
## and the name and the promise again, to stay. The way back to the title is at the
## foot of the screen from the first few seconds.

signal back_to_title

const GOLD := Color(1.0, 0.78, 0.42)
const PALE := Color(0.9, 0.92, 0.95)
const DIM := Color(0.72, 0.76, 0.8)
const COUNT := ["None", "One", "Two", "Three", "Four", "Five", "Six", "All seven"]

## Nights on the rock, creatures sent back there, the sea's mood, and how many of
## Kirkhaven's seven lived to see the sky clear.
var nights := 0
var kills := 0
var sea := ""
var saved := 0
## The run's dawn ratings (NightRating.total_line), and anything the finish unlocked.
var rating := ""
var unlocked := ""

## When each part comes (seconds), and how fast the credits climb (a screen 900 high).
const PROMISE_AT := 2.0
const NAME_AT := 9.0
const ROLL_AT := 20.0
const ROLL_SPEED := 44.0
const ROLL_SCALE := 1.3

var _t := 0.0
var _shade: ColorRect
var _promise: Label
var _title: Label
var _facts: Array[Label] = []
var _roll: Control
var _rows: Array = []
var _roll_h := 0.0
var _button: Button
var _gull_in := 5.0
var _settled := false

func _ready() -> void:
	add_to_group("hush")
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	_shade = ColorRect.new()
	_shade.color = Color(0.01, 0.02, 0.04, 0.0)
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shade)
	_promise = _label(self, "A light kept is a promise.", PALE, Fonts.serif())
	_title = _label(self, "Sea They Are Angry", GOLD, Fonts.title())
	var people := "%s of Kirkhaven's seven saw the sky clear." % COUNT[clampi(saved, 0, 7)]
	if saved == 0:
		people = "None of Kirkhaven's seven saw the sky clear. The keepers did."
	_facts.append(_label(self, people, PALE, Fonts.logbook()))
	_facts.append(_label(self, "%d night%s on the rock, on an %s. %d of them sent back to the sea, and one that will not come again." % [nights, "" if nights == 1 else "s", sea.to_lower(), kills], DIM, Fonts.logbook()))
	if rating != "":
		_facts.append(_label(self, rating, GOLD, Fonts.logbook()))
	if unlocked != "":
		_facts.append(_label(self, unlocked, GOLD, Fonts.logbook()))
	_roll = Control.new()
	_roll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_roll)
	_write_roll()
	_button = Button.new()
	_button.text = "Back to the title"
	_button.flat = true
	Fonts.use_title(_button)
	_button.add_theme_color_override("font_color", DIM)
	_button.add_theme_color_override("font_focus_color", GOLD)
	_button.add_theme_color_override("font_hover_color", GOLD)
	_button.modulate.a = 0.0
	_button.pressed.connect(func() -> void:
		Audio.sfx("ui_accept", Vector3.INF, -2.0, 0.0)
		back_to_title.emit())
	_button.add_theme_color_override("font_disabled_color", DIM)
	add_child(_button)
	# (Not before it can be seen: a key too many on the last page would be the end of the end.)
	LateButtons.hold(self, [_button], _button, 4.5)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# The credits' air: the Skye Boat Song (traditional).
	Audio.music("credits", 2.5)
	_frame()

# The credits, top to bottom: [text, size, colour, gap above, struck through].
func _write_roll() -> void:
	var lines: Array = []
	lines.append(["The keepers", 30, GOLD, 0.0, false])
	lines.append(["Callum  ·  Hamish  ·  Mairi  ·  Ewan", 26, PALE, 10.0, false])
	lines.append(["Dod Wiseman, skipper of the Mary Ann", 22, DIM, 8.0, false])
	lines.append(["Kirkhaven's seven", 30, GOLD, 70.0, false])
	for row: Dictionary in Villagers.ROSTER:
		var full := String(row["full"])
		var lost := not Villagers.alive(String(row["id"]))
		lines.append(["%s, %s" % [full.left(1).to_upper() + full.substr(1), row["trade"]], 26, DIM if lost else PALE, 10.0, lost])
	lines.append(["Sea They Are Angry", 40, GOLD, 110.0, false])
	lines.append(["a 3BL_Indie game", 24, PALE, 8.0, false])
	lines.append(["made by James, Aaron, Connor and Bonnie", 24, PALE, 8.0, false])
	lines.append(["Type", 26, GOLD, 70.0, false])
	lines.append(["IM FELL English by Igino Marini (SIL OFL 1.1)", 22, PALE, 8.0, false])
	lines.append(["Special Elite by Astigmatic (Apache 2.0)", 22, PALE, 6.0, false])
	lines.append(["Sound", 26, GOLD, 60.0, false])
	lines.append(["The music and most of the sounds are made in code.", 22, PALE, 8.0, false])
	lines.append(["The sea, the gulls, the bells and others are public-domain and CC0 recordings.", 22, PALE, 6.0, false])
	lines.append(["\"The Skye Boat Song\", a traditional air", 22, PALE, 6.0, false])
	lines.append(["Stone, slate and cloth", 26, GOLD, 60.0, false])
	lines.append(["Surfaces made from ambientCG's (CC0), and cloth from Poly Haven's scans (CC0)", 22, PALE, 8.0, false])
	lines.append(["Movement", 26, GOLD, 60.0, false])
	lines.append(["Some of it is adapted, with changes, from the Open Motion Project", 22, PALE, 8.0, false])
	lines.append(["by ACCAD/The Ohio State University (CC BY 3.0, creativecommons.org/licenses/by/3.0).", 22, PALE, 6.0, false])
	lines.append(["Made with Godot Engine", 22, DIM, 60.0, false])
	lines.append(["Thank you for keeping the light.", 30, PALE, 120.0, false])
	var y := 0.0
	for ln: Array in lines:
		y += float(ln[3])
		var l := _label(_roll, String(ln[0]), ln[2], Fonts.title() if int(ln[1]) >= 30 or String(ln[0]) in ["Type", "Sound", "Stone, slate and cloth", "Movement"] else Fonts.logbook())
		var strike: ColorRect = null
		if ln[4]:
			# Struck through in pencil: lost to the sea.
			strike = ColorRect.new()
			strike.color = Color(0.86, 0.84, 0.80, 0.8)
			strike.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_roll.add_child(strike)
		_rows.append({"label": l, "size": int(ln[1]), "y": y, "strike": strike})
		y += float(ln[1]) * 1.5
	_roll_h = y * ROLL_SCALE

func _process(delta: float) -> void:
	_t += delta
	# The gulls are back.
	_gull_in -= delta
	if _gull_in <= 0.0:
		_gull_in = randf_range(7.0, 13.0)
		Audio.sfx("gull_call" if randf() < 0.7 else "gull_laugh", Vector3.INF, -20.0, 0.1)
	_frame()

## Everything in its place and as far along as it has got, for the screen there is.
func _frame() -> void:
	var size := Vector2(get_viewport().get_visible_rect().size)
	var u := size.y / 900.0
	var roll_len := (900.0 + _roll_h) / ROLL_SPEED
	var after := _t - ROLL_AT - roll_len
	_shade.color.a = 0.2 * smoothstep(0.0, 4.0, _t)
	# The promise: alone first, and at the last under the name.
	var first := smoothstep(PROMISE_AT, PROMISE_AT + 2.2, _t) * (1.0 - smoothstep(NAME_AT - 2.0, NAME_AT - 0.6, _t))
	var last := smoothstep(1.5, 4.0, after)
	_size(_promise, (46.0 if after < 0.0 else 34.0) * u)
	_promise.modulate.a = maxf(first, last)
	_promise.position = Vector2((size.x - _promise.size.x) * 0.5, (size.y * 0.40 if after < 0.0 else size.y * 0.47) - _promise.size.y * 0.5)
	# The name, and what was saved.
	var name_a := smoothstep(NAME_AT, NAME_AT + 2.0, _t) * (1.0 - smoothstep(ROLL_AT - 2.0, ROLL_AT - 0.5, _t))
	_size(_title, 92.0 * u)
	_title.modulate.a = maxf(name_a, smoothstep(0.0, 2.5, after))
	_title.position = Vector2((size.x - _title.size.x) * 0.5, size.y * 0.33 - _title.size.y * 0.5)
	var y := _title.position.y + _title.size.y + 22.0 * u
	for i in _facts.size():
		var f := _facts[i]
		_size(f, (24.0 if i == 0 else 20.0) * u)
		var since := _t - NAME_AT - 2.0 - 1.6 * float(i)
		var n := clampi(int(since * 38.0), 0, f.text.length())
		f.visible_characters = -1 if n >= f.text.length() else n
		f.modulate.a = 1.0 - smoothstep(ROLL_AT - 2.0, ROLL_AT - 0.5, _t)
		f.position = Vector2((size.x - f.size.x) * 0.5, y)
		y += f.size.y + 8.0 * u
	# The roll.
	var climbed := (_t - ROLL_AT) * ROLL_SPEED
	_roll.position = Vector2(0.0, (900.0 - climbed) * u)
	_roll.visible = _t >= ROLL_AT and after < 0.5
	if _roll.visible:
		for row: Dictionary in _rows:
			var l: Label = row["label"]
			_size(l, float(row["size"]) * ROLL_SCALE * u)
			l.position = Vector2((size.x - l.size.x) * 0.5, float(row["y"]) * ROLL_SCALE * u)
			# Each line comes up out of the foot of the screen and goes into its head.
			var at := (l.position.y + _roll.position.y) / size.y
			l.modulate.a = smoothstep(0.98, 0.86, at) * smoothstep(0.04, 0.16, at)
			var strike: ColorRect = row["strike"]
			if strike != null:
				strike.size = Vector2(l.size.x + 16.0 * u, maxf(2.0 * u, 1.0))
				strike.position = l.position + Vector2(-8.0 * u, l.size.y * 0.52)
				strike.rotation = -0.012
				strike.modulate.a = l.modulate.a
	# The way back.
	_button.add_theme_font_size_override("font_size", maxi(10, roundi(24.0 * u)))
	_button.size = _button.get_minimum_size()
	_button.position = Vector2((size.x - _button.size.x) * 0.5, size.y - _button.size.y - 22.0 * u)
	_button.modulate.a = smoothstep(3.0, 5.0, _t) * (0.75 if after < 0.0 else 1.0)
	if after > 0.0 and not _settled:
		_settled = true
		_button.add_theme_color_override("font_color", PALE)

func _size(l: Label, px: float) -> void:
	l.add_theme_font_size_override("font_size", maxi(8, roundi(px)))
	l.size = l.get_minimum_size()

func _label(parent: Node, text: String, color: Color, font: Font) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if font != null:
		l.add_theme_font_override("font", font)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	l.add_theme_constant_override("outline_size", 5)
	parent.add_child(l)
	return l
