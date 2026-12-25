class_name AchievementNote
extends CanvasLayer
## An achievement just earned: a small note that slides up in the bottom right corner,
## stays about four seconds and goes. The game doesn't stop for it, it's never over the
## middle of the screen, and it waits while something's being told (the log's pages, the
## last night's set pieces: anything in the group "hush"). It belongs to Achievements,
## not to a scene, so one earned as a scene ends is still seen.

const WIDTH := 318.0
const BADGE := 50.0
const STAY := 4.2
const MARGIN := 14.0

## What's up at the moment, and what's waiting (tests look).
var id := ""
var waiting: Array[String] = []
var _box: PanelContainer
var _t := 0.0

func _init() -> void:
	name = "AchievementNote"
	layer = 24
	process_mode = Node.PROCESS_MODE_ALWAYS

func add(p_id: String) -> void:
	waiting.append(p_id)

func _process(delta: float) -> void:
	var hush := get_tree().get_first_node_in_group("hush") != null
	if _box != null:
		if hush:
			# Something's being told: it'll come again after.
			if _t < STAY * 0.7:
				waiting.push_front(id)
			_box.queue_free()
			_box = null
			id = ""
			return
		_t += delta
		var up := clampf(_t / 0.35, 0.0, 1.0)
		var away := clampf((_t - STAY) / 0.45, 0.0, 1.0)
		up = 1.0 - pow(1.0 - up, 3.0)
		var screen := get_viewport().get_visible_rect().size
		var h := _box.size.y
		_box.position = Vector2(screen.x - WIDTH - MARGIN, screen.y - (h + MARGIN) * up + (h + MARGIN) * away * away)
		_box.modulate.a = up * (1.0 - away)
		if away >= 1.0:
			_box.queue_free()
			_box = null
			id = ""
		return
	if waiting.is_empty() or hush:
		return
	_show(waiting.pop_front())

func _show(p_id: String) -> void:
	id = p_id
	_t = 0.0
	var a := Achievements.info(id)
	_box = PanelContainer.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.custom_minimum_size.x = WIDTH
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.03, 0.045, 0.06, 0.82)
	st.border_color = Color(AchievementIcon.BRASS, 0.55)
	st.border_width_bottom = 2
	st.set_corner_radius_all(4)
	st.content_margin_left = 8.0
	st.content_margin_right = 12.0
	st.content_margin_top = 7.0
	st.content_margin_bottom = 7.0
	_box.add_theme_stylebox_override("panel", st)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	_box.add_child(row)
	var badge := AchievementIcon.make(String(a["icon"]), BADGE)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(badge)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 0)
	row.add_child(col)
	var wide := WIDTH - BADGE - 32.0
	Fonts.use_title(_label(col, String(a["name"]), 20, AchievementIcon.LIGHT, wide))
	_label(col, String(a["text"]), 13, Color(0.80, 0.84, 0.88), wide)
	add_child(_box)
	_box.reset_size()
	_box.modulate.a = 0.0
	Audio.ambient_sfx("earned", Vector3.INF, -6.0, 0.0)

func _label(parent: Node, text: String, size: int, c: Color, wide: float) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	l.add_theme_constant_override("line_spacing", 0)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = wide
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l
