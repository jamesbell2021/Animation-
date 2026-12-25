extends Control
## The keepers' logbook, from the title and the pause menu: what's been found and done,
## kept across runs. Its first page is what the sea left (Finds): four sets of six, a
## column for each place, the ones still to be found only shapes with a hint; the next is
## the fish (FishData), and the last is what's been done (Achievements). Tabs turn from
## one to another. Back or Esc closes it.

signal closed

const GOLD := Color(1.0, 0.78, 0.42)
const PALE := Color(0.9, 0.92, 0.95)
const DIM := Color(0.72, 0.77, 0.82)
const FAINT := Color(0.52, 0.57, 0.63)
const CELL := Vector2(120, 122)
const GAP := 8

var page := 0
var _tabs: HBoxContainer
var _title: Label
var _tally: Label
var _body: MarginContainer
var _back: Button
var _cells := {}
var _pic: FindPicture
var _side: VBoxContainer
var _picked := ""

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.03, 0.06, 0.97)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 70.0
	box.offset_right = -70.0
	box.offset_top = 34.0
	box.offset_bottom = -26.0
	box.add_theme_constant_override("separation", 8)
	add_child(box)
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 22)
	box.add_child(_tabs)
	var all := pages()
	for i in all.size():
		var b := _button(_tabs, String(all[i][0]), show_page.bind(i), 22)
		b.focus_entered.connect(show_page.bind(i))
	_tabs.visible = all.size() > 1
	var head := HBoxContainer.new()
	box.add_child(head)
	_title = _label(head, "", 40, GOLD)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Fonts.use_title(_title)
	_tally = _label(head, "", 20, DIM)
	_tally.size_flags_vertical = Control.SIZE_SHRINK_END
	_body = MarginContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_body)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 30)
	box.add_child(foot)
	_back = _button(foot, "Back", _close, 28)
	page = -1
	show_page(0)
	_grab.call_deferred()

## The pages: [tab, heading, what builds it].
func pages() -> Array:
	return [
		["What the sea left", "What the sea left", _build_finds],
		["What came up the wall", "What came up the wall", _build_fish],
		["What's been done", "What's been done", _build_done],
	]

func show_page(i: int) -> void:
	if i == page:
		return
	page = i
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	_tally.text = ""
	var p: Array = pages()[i]
	_title.text = String(p[1])
	(p[2] as Callable).call()
	for j in _tabs.get_child_count():
		(_tabs.get_child(j) as Button).add_theme_color_override("font_color", GOLD if j == page else PALE)

func _grab() -> void:
	if page == 0 and _cells.has(_picked):
		(_cells[_picked]["button"] as Button).grab_focus()
	else:
		_back.grab_focus()

# ---- what the sea left ----

func _build_finds() -> void:
	_cells = {}
	_tally.text = "%d of %d" % [Finds.count(), Finds.total()]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 40)
	_body.add_child(row)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.x = CELL.x * 6.0 + float(GAP) * 5.0 + 14.0
	scroll.follow_focus = true
	row.add_child(scroll)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 5)
	scroll.add_child(left)
	# The places, over their columns.
	var heads := HBoxContainer.new()
	heads.add_theme_constant_override("separation", GAP)
	left.add_child(heads)
	for p: String in Finds.PLACE_ORDER:
		var l := _label(heads, String(Finds.PLACES[p]), 14, FAINT)
		l.custom_minimum_size.x = CELL.x
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for s: String in Finds.SET_ORDER:
		var info: Dictionary = Finds.SETS[s]
		var done := Finds.prize(s)
		var bar := HBoxContainer.new()
		bar.add_theme_constant_override("separation", 12)
		left.add_child(bar)
		Fonts.use_title(_label(bar, String(info["name"]), 20, GOLD if done else PALE))
		bar.add_child(FindCard.pips(s))
		var prize := _label(bar, ("%s" if done else "All six: %s") % String(info["prize"]), 14, GOLD if done else FAINT)
		prize.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		prize.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		prize.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", GAP)
		left.add_child(line)
		for id: String in Finds.ids_in(s):
			line.add_child(_cell(id))
	# The one picked out, at the right.
	_side = VBoxContainer.new()
	_side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_side.add_theme_constant_override("separation", 8)
	row.add_child(_side)
	_picked = ""
	var first := "star_town"
	for id: String in Finds.ALL:
		if Finds.has(id):
			first = id
			break
	for id: String in Finds.ALL:
		if Finds.fresh(id):
			first = id
			break
	pick(first)
	_draw_stills(page)

func _cell(id: String) -> Button:
	var b := _plain_cell(CELL, Finds.has(id))
	var t := TextureRect.new()
	t.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 3)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(t)
	var dot := Control.new()
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.position = Vector2(CELL.x - 11.0, 11.0)
	dot.draw.connect(func() -> void: dot.draw_circle(Vector2.ZERO, 4.0, GOLD))
	dot.visible = Finds.fresh(id)
	b.add_child(dot)
	b.focus_entered.connect(pick.bind(id))
	b.mouse_entered.connect(pick.bind(id))
	b.pressed.connect(pick.bind(id))
	_cells[id] = {"button": b, "still": t, "dot": dot}
	return b

# The little pictures, one after another (each is drawn once and kept: FindPicture).
func _draw_stills(on: int) -> void:
	for id: String in Finds.ALL:
		if page != on or not is_inside_tree() or not _cells.has(id):
			return
		var cell: Dictionary = _cells[id]
		var tex: Texture2D = await FindPicture.still(self, id, Finds.has(id), 150)
		if not is_instance_valid(self) or not is_instance_valid(cell["still"]):
			return
		(cell["still"] as TextureRect).texture = tex

## Show one of them large, with all that's written about it (or its hint).
func pick(id: String) -> void:
	if id == _picked:
		return
	_picked = id
	for c in _side.get_children():
		_side.remove_child(c)
		c.queue_free()
	var known := Finds.has(id)
	var a := Finds.about(id)
	_pic = FindPicture.new(290)
	_pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_side.add_child(_pic)
	_pic.display(id, known)
	var n := _label(_side, String(a["name"]) if known else "Not found yet", 32, GOLD if known else DIM)
	Fonts.use_title(n)
	_label(_side, "%s  ·  %s" % [Finds.SETS[Finds.set_of(id)]["name"], Finds.PLACES[Finds.place_of(id)]], 15, FAINT)
	var t := _label(_side, String(a["text"]) if known else String(a["hint"]), 18 if known else 19, PALE if known else DIM)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var info: Dictionary = Finds.SETS[Finds.set_of(id)]
	var gap := Control.new()
	gap.custom_minimum_size.y = 4.0
	_side.add_child(gap)
	var about := _label(_side, String(info["about"]), 15, FAINT)
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var prize := _label(_side, "%s: %s" % [info["prize"], info["note"]], 15, GOLD if Finds.prize(Finds.set_of(id)) else FAINT)
	prize.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if Finds.everything():
		var all := _label(_side, "%s: %s" % [Finds.EVERYTHING["name"], Finds.EVERYTHING["note"]], 15, GOLD)
		all.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if Finds.fresh(id):
		Finds.look_at(id)
		(_cells[id]["dot"] as Control).visible = false

# ---- what came up the wall ----

const FISH_CELL := Vector2(218, 132)

func _build_fish() -> void:
	_cells = {}
	var best := FishData.best_day()
	_tally.text = "%d of %d kinds" % [FishData.kinds(), FishData.ORDER.size()] + ("  ·  best evening %s" % FishData.weight_text(best) if best > 0.0 else "")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 40)
	_body.add_child(row)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.x = FISH_CELL.x * 4.0 + float(GAP) * 3.0 + 14.0
	scroll.follow_focus = true
	row.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", GAP)
	grid.add_theme_constant_override("v_separation", GAP)
	scroll.add_child(grid)
	for id: String in FishData.ORDER:
		grid.add_child(_fish_cell(id))
	_side = VBoxContainer.new()
	_side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_side.add_theme_constant_override("separation", 8)
	row.add_child(_side)
	_picked = ""
	var first: String = FishData.ORDER[0]
	for id: String in FishData.ORDER:
		if FishData.landed(id) > 0:
			first = id
			break
	pick_fish(first)
	_draw_fish_stills(page)

func _fish_cell(id: String) -> Button:
	var n := FishData.landed(id)
	var b := _plain_cell(FISH_CELL, n > 0)
	var t := TextureRect.new()
	t.position = Vector2(5.0, 4.0)
	t.size = Vector2(FISH_CELL.x - 10.0, 84.0)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(t)
	var name_l := _label(b, String(FishData.ALL[id]["name"]) if n > 0 else "?", 19, PALE if n > 0 else FAINT)
	Fonts.use_title(name_l)
	name_l.position = Vector2(11.0, 86.0)
	if n > 0:
		var w := _label(b, FishData.weight_text(FishData.best(id)), 14, GOLD)
		w.position = Vector2(12.0, 110.0)
		var c := _label(b, "%d landed" % n, 14, FAINT)
		c.position = Vector2(FISH_CELL.x - 90.0, 110.0)
		c.size.x = 78.0
		c.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for on: Signal in [b.focus_entered, b.mouse_entered, b.pressed]:
		on.connect(pick_fish.bind(id))
	_cells[id] = {"button": b, "still": t}
	return b

func _draw_fish_stills(on: int) -> void:
	for id: String in FishData.ORDER:
		if page != on or not is_inside_tree() or not _cells.has(id):
			return
		var cell: Dictionary = _cells[id]
		var tex: Texture2D = await FishPicture.still(self, id, FishData.landed(id) > 0, 260)
		if not is_instance_valid(self) or not is_instance_valid(cell["still"]):
			return
		(cell["still"] as TextureRect).texture = tex

## One of the fish large, and what's said of it; or where it might be had.
func pick_fish(id: String) -> void:
	if id == _picked:
		return
	_picked = id
	for c in _side.get_children():
		_side.remove_child(c)
		c.queue_free()
	var n := FishData.landed(id)
	var a: Dictionary = FishData.ALL[id]
	var pic := FishPicture.new(440)
	pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_side.add_child(pic)
	pic.display(id, n > 0)
	Fonts.use_title(_label(_side, String(a["name"]) if n > 0 else "Not landed yet", 32, GOLD if n > 0 else DIM))
	if n > 0:
		var kg := FishData.best(id)
		_label(_side, "Best:  %s,  %d cm   ·   %d landed" % [FishData.weight_text(kg), roundi(FishData.length(id, kg) * 100.0), n], 17, PALE)
		_words(_side, String(a["text"]), 19, PALE)
		_words(_side, String(a["hint"]), 15, FAINT)
	else:
		_words(_side, String(a["hint"]), 19, DIM)

# ---- what's been done ----

const DONE_CELL := Vector2(474, 88)
const MONTHS := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

func _build_done() -> void:
	_cells = {}
	_tally.text = "%d of %d" % [Achievements.tally(), Achievements.ALL.size()]
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	_body.add_child(scroll)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 7)
	scroll.add_child(col)
	for g: String in Achievements.GROUPS:
		var bar := HBoxContainer.new()
		bar.add_theme_constant_override("separation", 14)
		col.add_child(bar)
		var grid := GridContainer.new()
		grid.columns = 3
		grid.add_theme_constant_override("h_separation", GAP)
		grid.add_theme_constant_override("v_separation", GAP)
		col.add_child(grid)
		var of := 0
		for a: Dictionary in Achievements.ALL:
			if a["group"] == g:
				of += 1
				grid.add_child(_done_cell(a))
		var n := Achievements.tally(g)
		Fonts.use_title(_label(bar, String(Achievements.GROUPS[g]), 23, GOLD if n == of else PALE))
		var t := _label(bar, "%d of %d" % [n, of], 14, GOLD if n == of else FAINT)
		t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var gap := Control.new()
		gap.custom_minimum_size.y = 6.0
		col.add_child(gap)

func _done_cell(a: Dictionary) -> Button:
	var id := String(a["id"])
	var got := Achievements.has(id)
	var secret := bool(a.get("hidden", false)) and not got
	var b := _plain_cell(DONE_CELL, got)
	var badge := AchievementIcon.make(String(a["icon"]), 66.0, got, secret)
	badge.position = Vector2(10.0, 11.0)
	b.add_child(badge)
	var wide := DONE_CELL.x - 88.0 - 14.0
	var head := _label(b, "Not to be told yet" if secret else String(a["name"]), 20, GOLD if got else DIM)
	Fonts.use_title(head)
	head.position = Vector2(88.0, 6.0)
	var t := _words(b, "You'll know when it's done." if secret else String(a["text"]), 14, PALE if got else FAINT)
	t.position = Vector2(88.0, 32.0)
	t.size = Vector2(wide, 38.0)
	t.add_theme_constant_override("line_spacing", 0)
	var far := Achievements.progress(id)
	if got:
		var on := _label(b, _day(Achievements.when(id)), 13, FAINT)
		on.position = Vector2(DONE_CELL.x - 134.0, 10.0)
		on.size.x = 120.0
		on.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	elif not far.is_empty():
		var line := ColorRect.new()
		line.color = Color(1.0, 0.85, 0.6, 0.12)
		line.position = Vector2(88.0, 76.0)
		line.size = Vector2(wide - 92.0, 3.0)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(line)
		var done := ColorRect.new()
		done.color = Color(GOLD, 0.8)
		done.position = line.position
		done.size = Vector2(line.size.x * float(far[0]) / float(far[1]), 3.0)
		done.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(done)
		var c := _label(b, "%d of %d" % far, 13, DIM)
		c.position = Vector2(DONE_CELL.x - 104.0, 69.0)
		c.size.x = 90.0
		c.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_cells[id] = {"button": b}
	return b

# "25 Dec 2026", by this computer's own clock.
func _day(unix: int) -> String:
	var d := Time.get_date_dict_from_unix_time(unix + int(Time.get_time_zone_from_system()["bias"]) * 60)
	return "%d %s %d" % [d["day"], MONTHS[int(d["month"]) - 1], d["year"]]

func _words(parent: Node, text: String, size: int, color: Color) -> Label:
	var l := _label(parent, text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

# ---- building blocks ----

# A square on a page, a little lighter if there's something in it.
func _plain_cell(size_: Vector2, known: bool) -> Button:
	var b := Button.new()
	b.custom_minimum_size = size_
	b.focus_mode = Control.FOCUS_ALL
	for st: String in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.075, 0.095, 0.125, 0.9) if known else Color(0.045, 0.058, 0.080, 0.9)
		sb.set_corner_radius_all(3)
		sb.set_border_width_all(1)
		sb.border_color = Color(GOLD, 0.9) if st == "focus" else Color(1.0, 0.85, 0.6, 0.35 if st == "hover" else 0.10)
		if st == "focus":
			sb.bg_color = Color(0, 0, 0, 0)
		b.add_theme_stylebox_override(st, sb)
	return b

func _label(parent: Node, text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l

func _button(parent: Node, text: String, cb: Callable, size: int) -> Button:
	var b := Button.new()
	b.text = text
	b.flat = true
	b.add_theme_font_size_override("font_size", size)
	Fonts.use_title(b)
	b.add_theme_color_override("font_color", PALE)
	b.add_theme_color_override("font_focus_color", GOLD)
	b.add_theme_color_override("font_hover_color", GOLD)
	b.pressed.connect(func() -> void:
		Audio.sfx("ui_accept", Vector3.INF, -2.0, 0.0)
		cb.call())
	parent.add_child(b)
	return b

func _unhandled_input(ev: InputEvent) -> void:
	if ev.is_action_pressed("ui_cancel") or ev.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_close()

func _close() -> void:
	closed.emit()
	queue_free()
