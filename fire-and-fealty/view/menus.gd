class_name Menus
extends Control
## Everything that isn't the battle: title, choosing a battle, options, the playsheet, pause and
## the result. One page is open at a time, and closing it goes back to the one it came from.

signal preview(scenario: String)
signal start(scenario: String, players: Dictionary)
signal resume_saved
signal closed
signal restart
signal quit_to_title
signal toggle_log

const PLAYERS := [["You are Red, the computer is Blue", {"red": "human", "blue": "computer"}], ["You are Blue, the computer is Red", {"red": "computer", "blue": "human"}],
	["Two players at one table", {"red": "human", "blue": "human"}], ["Watch the computer play itself", {"red": "computer", "blue": "computer"}]]
const PLACES := {"village": "The village", "forest": "The forest", "crossroads": "The crossroads", "castle": "Blackthorn Castle"}

var page := ""
var in_battle := false
var has_save := false
var version := ""

var _shade := ColorRect.new()
var _open: Control
var _tall := false                     # a phone held upright: panels stack instead of standing side by side
var _chosen := "tax"
var _players := 0
var _result := {}


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)
	_shade.set_anchors_preset(PRESET_FULL_RECT)
	_shade.mouse_filter = MOUSE_FILTER_STOP
	add_child(_shade)
	_shade.visible = false
	resized.connect(func() -> void:
		if (size.y > size.x) != _tall:
			_tall = size.y > size.x
			show_page(page))


func show_page(name: String) -> void:
	if _open:
		_open.queue_free()
		_open = null
	page = name
	_shade.visible = name != ""
	_shade.color = Color(0.03, 0.02, 0.03, 0.62 if name in ["playsheet", "options", "pause", "result", "credits"] else 0.0)
	match name:
		"title": _open = _title()
		"battles": _open = _battles()
		"options": _open = _options()
		"playsheet": _open = _playsheet()
		"pause": _open = _pause()
		"result": _open = _result_page()
		"credits": _open = _credits()
		_: return
	add_child(_open)
	_focus_first.call_deferred(_open)


func back() -> void:
	match page:
		"battles", "credits": show_page("title")
		"options", "playsheet": show_page("pause" if in_battle and page == "options" else ("" if in_battle else "title"))
		"pause": show_page("")
		"title", "result": return
	if page == "":
		closed.emit()


func _focus_first(from: Control) -> void:
	if not is_instance_valid(from) or not from.is_inside_tree() or Input.get_connected_joypads().is_empty():
		return
	for c in from.find_children("*", "Button", true, false):
		if c.visible and c.focus_mode == FOCUS_ALL and not c.disabled:
			c.grab_focus()
			return


## Centred, but never taller than the window: long pages scroll.
func _middle(inner: Control, width: float) -> Control:
	var c := CenterContainer.new()
	c.set_anchors_preset(PRESET_FULL_RECT)
	c.mouse_filter = MOUSE_FILTER_IGNORE
	inner.custom_minimum_size.x = minf(width, size.x - 40)
	c.add_child(inner)
	return c


# ---------------------------------------------------------------- title

func _title() -> Control:
	var logo := Look.title("Fire & Fealty", 96 if _tall else 144, Color(1.0, 0.74, 0.3))
	logo.add_theme_constant_override("shadow_offset_x", 6)
	logo.add_theme_constant_override("shadow_offset_y", 6)
	logo.add_theme_color_override("font_shadow_color", Color(0.35, 0.05, 0.03))
	var under := Look.label("A battle in painted lead, for one or two", 26, Look.INK)
	for l: Label in [logo, under]:
		l.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.02, 0.9))
		l.add_theme_constant_override("outline_size", 10)
	var list := Look.column([])
	if has_save:
		list.add_child(Look.button("Carry on with your battle", func() -> void: resume_saved.emit()))
	list.add_child(Look.button("New battle", show_page.bind("battles")))
	list.add_child(Look.button("How to play", show_page.bind("playsheet")))
	list.add_child(Look.button("Options", show_page.bind("options")))
	list.add_child(Look.button("Credits", show_page.bind("credits")))
	if not OS.has_feature("web"):
		list.add_child(Look.button("Quit", func() -> void: get_tree().quit()))
	list.custom_minimum_size.x = 330
	var v := Look.column([logo, under, Look.spacer(18), list])
	list.size_flags_horizontal = SIZE_SHRINK_BEGIN
	v.set_anchors_and_offsets_preset(PRESET_CENTER_LEFT)
	v.grow_vertical = GROW_DIRECTION_BOTH
	v.offset_left = 50 if _tall else 70
	# In a corner, so anybody can say which version they are looking at.
	var which := Look.label(version.capitalize(), 22, Look.INK)
	which.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.02, 0.9))
	which.add_theme_constant_override("outline_size", 8)
	which.set_anchors_and_offsets_preset(PRESET_BOTTOM_LEFT, PRESET_MODE_MINSIZE, 16)
	which.grow_vertical = GROW_DIRECTION_BEGIN
	var all := Control.new()
	all.set_anchors_preset(PRESET_FULL_RECT)
	all.mouse_filter = MOUSE_FILTER_IGNORE
	all.add_child(v)
	all.add_child(which)
	return all


# ---------------------------------------------------------------- choosing a battle

func _battles() -> Control:
	var list := Look.column([Look.title("Choose a battle", 44)])
	list.add_theme_constant_override("separation", 5)
	var group := ButtonGroup.new()
	for id: String in GameData.scenarios:
		var b := Look.button(GameData.scenarios[id].title, func() -> void:
			_chosen = id
			preview.emit(id)
			_describe())
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = id == _chosen
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.x = 300
		list.add_child(b)
	list.add_child(Look.spacer(4))
	list.add_child(Look.button("Back", back))
	var left := PanelContainer.new()
	left.add_child(list)
	var right := PanelContainer.new()
	right.name = "Details"
	if _tall:
		left.set_anchors_and_offsets_preset(PRESET_CENTER_TOP)
		left.offset_top = 20
		right.set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM)
		right.grow_vertical = GROW_DIRECTION_BEGIN
		right.offset_bottom = -20
		right.offset_top = -20
		for p: Control in [left, right]:
			p.grow_horizontal = GROW_DIRECTION_BOTH
	else:
		left.set_anchors_and_offsets_preset(PRESET_CENTER_LEFT)
		left.offset_left = 20
		right.set_anchors_and_offsets_preset(PRESET_CENTER_RIGHT)
		right.grow_horizontal = GROW_DIRECTION_BEGIN
		right.offset_right = -20
		right.offset_left = -20
		for p: Control in [left, right]:
			p.grow_vertical = GROW_DIRECTION_BOTH
	var root := Control.new()
	root.set_anchors_preset(PRESET_FULL_RECT)
	root.mouse_filter = MOUSE_FILTER_IGNORE
	root.add_child(left)
	root.add_child(right)
	_open = root
	_describe()
	preview.emit(_chosen)
	return root


func _describe() -> void:
	var box: PanelContainer = _open.get_node("Details")
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
	var s: Dictionary = GameData.scenarios[_chosen]
	var v := Look.column([Look.title(s.title, 40), Look.label("%s, %d turns" % [PLACES[s.map], s.limit], Look.SMALL, Look.DIM), Look.rich(s.text, 400)])
	for who: String in ["red", "blue"]:
		var kinds := {}
		for u: String in s[who].units:
			var t := u.get_slice(":", 0)
			kinds[t] = kinds.get(t, 0) + 1
		var parts := PackedStringArray()
		for t: String in kinds:
			parts.append("%d %s" % [kinds[t], Hud.TYPE_NAMES[t].to_lower() + ("s" if kinds[t] > 1 and not Hud.TYPE_NAMES[t].ends_with("man") else "")])
		var text := ", ".join(parts)
		for t: String in ["billman", "spearman", "crossbowman"]:
			if kinds.get(t, 0) > 1:
				text = text.replace(" " + t, " " + t.replace("man", "men"))
		v.add_child(Look.rich("[color=#%s]%s, %d figures:[/color] %s" % [Look.side(who).to_html(false), who.capitalize(), s[who].units.size(), text], 400))
	var pick := Look.button("", func() -> void:
		_players = (_players + 1) % PLAYERS.size()
		_describe())
	pick.text = "< %s >" % PLAYERS[_players][0]
	v.add_child(pick)
	var go := Look.button("Set up the table", func() -> void: start.emit(_chosen, PLAYERS[_players][1]))
	go.add_theme_font_size_override("font_size", 32)
	v.add_child(go)
	box.add_child(v)
	box.reset_size()


# ---------------------------------------------------------------- options

func _options() -> Control:
	var v := Look.column([])
	v.add_child(_picture_style())
	v.add_child(_choice("Sharpness", "lines", Settings.HEIGHTS, func(x: int) -> String: return "%d lines" % x if x > 0 else ("always the finest" if x < 0 else "automatic")))
	v.add_child(_switch("Smooth edges and textures", "smooth"))
	v.add_child(_switch("Fifteen-bit colour with dither", "dither"))
	v.add_child(_switch("Swimming textures", "warp"))
	v.add_child(_switch("Wobbling models", "wobble"))
	v.add_child(_switch("Television scan lines", "scanlines"))
	v.add_child(_slider("Music", "music", 0.0, 1.0))
	v.add_child(_slider("Sounds", "sfx", 0.0, 1.0))
	v.add_child(_slider("Speed of play", "pace", 0.5, 3.0))
	v.add_child(_switch("Camera follows the action", "follow"))
	v.add_child(_switch("Skip steps nobody can use", "auto_end"))
	v.size_flags_horizontal = SIZE_EXPAND_FILL
	var rows := ScrollContainer.new()
	rows.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rows.add_child(v)
	# As tall as the list, unless that would push Done off the bottom of a phone held sideways.
	v.minimum_size_changed.connect(func() -> void: rows.custom_minimum_size.y = minf(v.get_combined_minimum_size().y, size.y - 170))
	var p := PanelContainer.new()
	p.add_child(Look.column([Look.title("Options", 48), rows, Look.spacer(6), Look.button("Done", back)]))
	return _middle(p, 560)


## Sets the next five rows at once. Somebody who has picked their own mixture is told so.
func _picture_style() -> Control:
	var is_now := func(style: Dictionary) -> bool: return style.keys().all(func(k: String) -> bool: return Settings.read(k) == style[k])
	var console: bool = is_now.call(Settings.CONSOLE)
	var b := Button.new()
	b.text = "1997 console" if console else ("sharp and steady" if is_now.call(Settings.MODERN) else "your own")
	b.pressed.connect(func() -> void:
		Sound.play("click")
		Settings.write_all(Settings.MODERN if console else Settings.CONSOLE)
		show_page("options"))
	return _row("Picture", b)


func _row(text: String, c: Control) -> Control:
	c.custom_minimum_size.x = 260
	return Look.line([Look.label(text), Look.spacer(), c])


func _choice(text: String, key: String, all: Array, name_of: Callable) -> Control:
	var b := Button.new()
	b.text = name_of.call(Settings.read(key))
	b.pressed.connect(func() -> void:
		Sound.play("click")
		Settings.write(key, all[(all.find(Settings.read(key)) + 1) % all.size()])
		b.text = name_of.call(Settings.read(key)))
	return _row(text, b)


func _switch(text: String, key: String) -> Control:
	return _choice(text, key, [true, false], func(x: bool) -> String: return "on" if x else "off")


func _slider(text: String, key: String, low: float, high: float) -> Control:
	var s := HSlider.new()
	s.min_value = low
	s.max_value = high
	s.step = 0.05
	s.value = Settings.read(key)
	s.size_flags_vertical = SIZE_SHRINK_CENTER
	s.value_changed.connect(func(x: float) -> void: Settings.write(key, x))
	s.drag_ended.connect(func(_c: bool) -> void: Sound.play("putdown"))
	return _row(text, s)


# ---------------------------------------------------------------- the playsheet

func _playsheet() -> Control:
	var paper := PanelContainer.new()
	paper.theme_type_variation = "Page"
	var words := RichTextLabel.new()
	words.bbcode_enabled = true
	words.custom_minimum_size = Vector2(620, 1000) if _tall else Vector2(900, 470)
	words.add_theme_color_override("default_color", Color(Playsheet.INK))
	words.add_theme_font_size_override("normal_font_size", 21)
	words.add_theme_font_size_override("bold_font_size", 21)
	words.focus_mode = FOCUS_NONE
	var tabs := HFlowContainer.new()
	tabs.add_theme_constant_override("h_separation", 4)
	tabs.add_theme_constant_override("v_separation", 4)
	var group := ButtonGroup.new()
	for name: String in Playsheet.PAGES:
		var b := Look.button(name, func() -> void:
			words.text = Playsheet.page(name)
			words.scroll_to_line(0))
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = name == Playsheet.PAGES[0]
		tabs.add_child(b)
	words.text = Playsheet.page(Playsheet.PAGES[0])
	paper.add_child(words)
	var done := Look.button("Close", back)
	return _middle(Look.column([tabs, paper, done]), 940)


# ---------------------------------------------------------------- pause, result, credits

func _pause() -> Control:
	var v := Look.column([Look.title("The battle waits", 48),
		Look.button("Carry on", back),
		Look.button("Playsheet", show_page.bind("playsheet")),
		Look.button("Options", show_page.bind("options")),
		Look.button("Show or hide the battle log", func() -> void:
			toggle_log.emit()
			back()),
		Look.button("Start this battle again", func() -> void: restart.emit()),
		Look.button("Leave the table (your battle is kept)", func() -> void: quit_to_title.emit())])
	var p := PanelContainer.new()
	p.add_child(v)
	return _middle(p, 440)


func show_result(b: Battle, players: Dictionary) -> void:
	_result = {"battle": b, "players": players}
	show_page("result")


func _result_page() -> Control:
	var b: Battle = _result.battle
	var why := ""
	for e in b.log_lines:
		if e.side == "sys" and (e.text.contains(" WINS: ") or e.text.contains("drawn")):
			why = e.text.get_slice("WINS: ", 1).replace("[/b]", "").replace("[b]", "")
	var head := Look.title("%s wins" % b.winner.capitalize() if b.winner else "A drawn battle", 84, Look.side(b.winner))
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var v := Look.column([head])
	if b.winner:
		var line := Look.label(why.left(1).to_upper() + why.substr(1), 26)
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(line)
	for who: String in ["red", "blue"]:
		var lost := PackedStringArray()
		var standing := 0
		for u in b.units:
			if u.side == who:
				if u.alive or u.escaped:
					standing += 1
				else:
					lost.append(u.name)
		v.add_child(Look.rich("[color=#%s]%s:[/color] %d still standing. %s" % [Look.side(who).to_html(false), who.capitalize(), standing,
			"Nobody lost." if lost.is_empty() else "Lost %s." % ", ".join(lost)], 600))
	v.add_child(Look.spacer(6))
	v.add_child(Look.line([Look.button("Look at the field", func() -> void: show_page("")), Look.spacer(), Look.button("Again", func() -> void: restart.emit()), Look.button("Leave the table", func() -> void: quit_to_title.emit())]))
	var p := PanelContainer.new()
	p.add_child(v)
	return _middle(p, 660)


func _credits() -> Control:
	var text := """[color=#ffd166]Fire & Fealty: Tabletop[/color]  %s
A 3BL_Indie game.

The rules are those of the original [i]Fire & Fealty[/i], which adapts [i]Cry Havoc[/i] (Standard Games, 1981). It is an independent fan remake, not an official release and not connected with the publisher.

[color=#ffd166]Lettering[/color]  Jacquard 24 and Jersey 15, by The Soft Type Project Authors. SIL Open Font License.
[color=#ffd166]Made with[/color]  Godot Engine, MIT licence.

Every figure, building, texture, sound and tune is made by the scripts in this project. No lead was harmed.""" % version
	var v := Look.column([Look.title("Credits", 48), Look.rich(text, 560), Look.spacer(4), Look.button("Back", back)])
	var p := PanelContainer.new()
	p.add_child(v)
	return _middle(p, 620)
