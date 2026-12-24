class_name FindCard
extends CanvasLayer
## What's just been found (Finds), on a small card at the right of the screen for a few
## seconds: the thing turning, its name, a line about it, and how many of its set are in.
## The game goes on. The rest of what's written about it is in the logbook.

const WIDTH := 372.0
const PX := 104
const STAY := 6.5
const LETTER := 0.030
const GOLD := Color(1.0, 0.8, 0.46)
const PALE := Color(0.93, 0.95, 0.97)
const DIM := Color(0.72, 0.77, 0.82)
## How far above the foot of the screen its own foot stands.
const FOOT := 176.0

static var now: FindCard

var id := ""
var _box: PanelContainer
var _queue: Array = []
var _busy := false

## Show one. `first`: this person hadn't found it before.
static func show_for(p_id: String, first: bool) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.current_scene == null:
		return
	if now == null or not is_instance_valid(now) or not now.is_inside_tree():
		now = FindCard.new()
		tree.current_scene.add_child(now)
	now._add(p_id, first)

func _init() -> void:
	name = "FindCard"
	layer = 13

func _exit_tree() -> void:
	if now == self:
		now = null

## What it says at the moment (tests).
func words() -> String:
	var out: Array[String] = []
	if _box != null and is_instance_valid(_box):
		for l in _box.find_children("*", "Label", true, false):
			out.append((l as Label).text)
	return "\n".join(out)

func _add(p_id: String, first: bool) -> void:
	_queue.append([p_id, first])
	var s := Finds.set_of(p_id)
	if first and Finds.count_in(s) == Finds.PLACE_ORDER.size():
		_queue.append(["set:" + s, true])
	if first and Finds.everything():
		_queue.append(["all", true])
	if not _busy:
		_next()

func _next() -> void:
	if _queue.is_empty():
		_busy = false
		return
	_busy = true
	var q: Array = _queue.pop_front()
	id = String(q[0])
	var stay := _set_out(id, bool(q[1]))
	_box.modulate.a = 0.0
	_box.position.x += 26.0
	var home := _box.position.x - 26.0
	var tw := create_tween()
	tw.tween_property(_box, "modulate:a", 1.0, 0.25)
	tw.parallel().tween_property(_box, "position:x", home, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_interval(stay if _queue.is_empty() else minf(stay, 4.5))
	tw.tween_property(_box, "modulate:a", 0.0, 0.4)
	tw.tween_callback(func() -> void:
		if is_instance_valid(_box):
			_box.queue_free()
			_box = null
		_next())

func _set_out(what: String, first: bool) -> float:
	_box = PanelContainer.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.03, 0.045, 0.06, 0.74)
	st.border_color = Color(GOLD, 0.8)
	st.border_width_left = 3
	st.set_corner_radius_all(3)
	st.content_margin_left = 10.0
	st.content_margin_right = 14.0
	st.content_margin_top = 8.0
	st.content_margin_bottom = 9.0
	_box.add_theme_stylebox_override("panel", st)
	add_child(_box)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	_box.add_child(row)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 3)
	var line := ""
	if what.begins_with("set:") or what == "all":
		var prize: Dictionary = Finds.EVERYTHING if what == "all" else {"name": Finds.SETS[what.substr(4)]["prize"], "note": Finds.SETS[what.substr(4)]["note"]}
		row.add_child(col)
		_label(col, "All twenty-four found" if what == "all" else "All six:  %s" % String(Finds.SETS[what.substr(4)]["name"]), 15, DIM)
		Fonts.use_title(_label(col, String(prize["name"]), 23, GOLD))
		line = String(prize["note"])
		_label(col, line, 16, PALE, WIDTH - 28.0)
		Audio.ambient_sfx("find_set", Vector3.INF, 0.0, 0.0)
	else:
		var a := Finds.about(what)
		var pic := FindPicture.new(PX)
		pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(pic)
		pic.display(what)
		row.add_child(col)
		var wide := WIDTH - float(PX) - 38.0
		Fonts.use_title(_label(col, String(a["name"]), 21, GOLD, wide))
		line = String(a["card"])
		_label(col, line, 15, PALE, wide)
		var foot := HBoxContainer.new()
		foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		foot.add_theme_constant_override("separation", 10)
		col.add_child(foot)
		foot.add_child(pips(Finds.set_of(what)))
		_label(foot, "%d of %d" % [Finds.count(), Finds.total()] if first else "In your logbook already", 14, DIM)
		Audio.ambient_sfx("find", Vector3.INF, 0.0, 0.0)
	_box.custom_minimum_size.x = WIDTH
	_box.reset_size()
	var screen := get_viewport().get_visible_rect().size
	_box.position = Vector2(screen.x - WIDTH - 16.0, screen.y - FOOT - _box.get_combined_minimum_size().y)
	return STAY + LETTER * float(line.length())

func _label(parent: Node, text: String, size: int, c: Color, wide: float = 0.0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 3)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wide > 0.0:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = wide
	parent.add_child(l)
	return l

## Six small marks for a set, filled for each one found.
static func pips(set_id: String, r: float = 4.0) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var n := Finds.PLACE_ORDER.size()
	c.custom_minimum_size = Vector2(float(n) * r * 3.2, r * 3.0)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.draw.connect(func() -> void:
		var ids := Finds.ids_in(set_id)
		for i in n:
			var at := Vector2(r + 1.0 + float(i) * r * 3.2, c.size.y * 0.5)
			if Finds.has(ids[i]):
				c.draw_circle(at, r, GOLD)
			else:
				c.draw_arc(at, r - 0.5, 0.0, TAU, 14, Color(DIM, 0.7), 1.2, true))
	return c
