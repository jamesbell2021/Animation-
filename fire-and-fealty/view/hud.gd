class_name Hud
extends Control
## What the player reads while playing: whose turn and step it is, the figure in hand, the odds
## over each target, the dice, and the buttons. It asks for things by signal and decides nothing.

signal end_step
signal next_figure
signal undo
signal toggle_flame
signal raise_ladder
signal push_ladder
signal cycle_roofs
signal open_menu
signal open_playsheet
signal fit_view

const STEPS := ["Short bows", "Crossbows, guns, engines", "Movement", "Short bows again", "Hand to hand"]
const TYPE_NAMES := {"knight": "Knight", "squire": "Squire", "sergeant": "Sergeant", "halberdier": "Halberdier", "billman": "Billman", "spearman": "Spearman",
	"crossbowman": "Crossbowman", "shortbowman": "Archer", "gunner": "Hand gunner", "peasant": "Peasant", "dog": "War dog", "ram": "Battering ram", "bombard": "Bombard", "trebuchet": "Trebuchet"}
const WEAPON_NAMES := {"shortbow": "Short bow", "crossbow": "Crossbow", "handgun": "Hand cannon"}

var tray := DiceTray.new()
var project: Callable                 # world point -> screen point, or Vector2.INF
var labels: Array[Dictionary] = []    # {at: Vector3, text, col}

var _tall := false
var _top: PanelContainer
var _turn: Label
var _side: Label
var _step: Label
var _pips: Control
var _phase := 0
var _phase_side := "red"
var _card: PanelContainer
var _card_text: RichTextLabel
var _card_name: Label
var _model := MeshInstance3D.new()
var _turntable := SubViewport.new()
var _portrait: TextureRect
var _tray_pic: TextureRect
var _shown := -1
var _buttons := {}
var _bar: VBoxContainer
var _hint: Label
var _hint_box: PanelContainer
var _dice: PanelContainer
var _dice_title: Label
var _dice_result: Label
var _dice_odds: Label
var _column: Control
var _roll := {}
var _roll_done := false
var _log: PanelContainer
var _log_text: RichTextLabel
var _banner: Label
var _marks: Control


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)


func _ready() -> void:
	_marks = Control.new()
	_marks.set_anchors_preset(PRESET_FULL_RECT)
	_marks.mouse_filter = MOUSE_FILTER_IGNORE
	_marks.draw.connect(_draw_marks)
	add_child(_marks)
	_build_top()
	_build_card()
	_build_actions()
	_build_hint()
	_build_dice()
	_build_log()
	_banner = Look.title("", 96)
	_banner.set_anchors_and_offsets_preset(PRESET_CENTER_TOP)
	_banner.grow_horizontal = GROW_DIRECTION_BOTH
	_banner.offset_top = 150
	_banner.modulate.a = 0
	add_child(_banner)


## In a tall window the hint moves up out of the buttons' way, and the panels below make room for it.
func _arrange() -> void:
	var tall := size.y > size.x
	if tall == _tall:
		return
	_tall = tall
	for c: Control in [_hint_box, _dice, _log]:
		remove_child(c)
	if tall:
		_pin(_hint_box, PRESET_CENTER_TOP, 0, 158)
	else:
		_pin(_hint_box, PRESET_CENTER_BOTTOM, 60, -14)
	_pin(_dice, PRESET_TOP_RIGHT, -12, 210 if tall else 70)
	_pin(_log, PRESET_TOP_LEFT, 12, 210 if tall else 158)


func _pin(c: Control, preset: LayoutPreset, x: float, y: float) -> void:
	c.set_anchors_preset(preset)
	c.grow_horizontal = GROW_DIRECTION_BEGIN if preset in [PRESET_TOP_RIGHT, PRESET_BOTTOM_RIGHT] else (GROW_DIRECTION_BOTH if preset in [PRESET_CENTER_BOTTOM, PRESET_CENTER_TOP] else GROW_DIRECTION_END)
	c.grow_vertical = GROW_DIRECTION_BEGIN if preset in [PRESET_BOTTOM_LEFT, PRESET_BOTTOM_RIGHT, PRESET_CENTER_BOTTOM] else GROW_DIRECTION_END
	c.set_meta("pin", Vector2(x, y))
	add_child(c)
	_shrink(c)


## Take a panel back to the size its contents need, still hanging from the same corner.
func _shrink(c: Control) -> void:
	var at: Vector2 = c.get_meta("pin")
	c.offset_left = at.x
	c.offset_right = at.x
	c.offset_top = at.y
	c.offset_bottom = at.y


# ---------------------------------------------------------------- building it

func _build_top() -> void:
	_turn = Look.label("", Look.SMALL, Look.DIM)
	_side = Look.title("", 40)
	_step = Look.label("", Look.BODY)
	_pips = Control.new()
	_pips.custom_minimum_size = Vector2(150, 18)
	_pips.mouse_filter = MOUSE_FILTER_IGNORE
	_pips.draw.connect(func() -> void:
		for i in 5:
			var c := Vector2(9 + i * 30, 9)
			var r := 9.0 if i == _phase else 6.0
			var pts := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)])
			_pips.draw_colored_polygon(pts, Look.side(_phase_side) if i == _phase else (Color(0.55, 0.42, 0.24) if i < _phase else Color(0.22, 0.16, 0.13)))
			if i < 4:
				_pips.draw_line(c + Vector2(r + 2, 0), c + Vector2(20, 0), Color(0.45, 0.34, 0.2), 2))
	_top = PanelContainer.new()
	var head := Look.line([_side, Look.spacer(6), _turn])
	_turn.size_flags_vertical = SIZE_SHRINK_CENTER
	var v := Look.column([head, _pips, _step])
	v.add_theme_constant_override("separation", 3)
	_top.add_child(v)
	_top.mouse_filter = MOUSE_FILTER_STOP
	_pin(_top, PRESET_TOP_LEFT, 12, 12)
	var tools := Look.line([
		_tool("Fit", "Show the whole board (F)", fit_view),
		_tool("Roofs: auto", "Roofs: off where someone is inside, all off, or all on (R)", cycle_roofs, "roofs"),
		_tool("Rules", "Playsheet: the rules and the results tables (P)", open_playsheet),
		_tool("Menu", "Menu (Esc)", open_menu)])
	_pin(tools, PRESET_TOP_RIGHT, -12, 12)


func _tool(text: String, tip: String, s: Signal, key := "") -> Button:
	var b := Look.button(text, func() -> void: s.emit())
	b.tooltip_text = tip
	b.focus_mode = FOCUS_NONE
	if key != "":
		_buttons[key] = b
	return b


## The figure in the corner and the die are drawn in little pictures of their own, which follow the big one: sharp and
## smooth, or small and blown up.
func sharpen(smooth: bool) -> void:
	_turntable.size = Vector2i(336, 336) if smooth else Vector2i(84, 84)
	tray.size = Vector2i(640, 440) if smooth else Vector2i(200, 138)
	for v: SubViewport in [_turntable, tray]:
		v.msaa_3d = Viewport.MSAA_4X if smooth else Viewport.MSAA_DISABLED
	for pic in [_portrait, _tray_pic]:
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if smooth else CanvasItem.TEXTURE_FILTER_NEAREST


func _build_card() -> void:
	_turntable.own_world_3d = true
	_turntable.transparent_bg = true
	_turntable.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_turntable)
	_model.material_override = Sculptor.material()
	_turntable.add_child(_model)
	var cam := Camera3D.new()
	cam.fov = 30
	cam.position = Vector3(0, 1.6, 4.3)
	cam.rotation.x = -0.19
	_turntable.add_child(cam)
	var pic := TextureRect.new()
	pic.texture = _turntable.get_texture()
	pic.custom_minimum_size = Vector2(168, 168)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait = pic
	pic.mouse_filter = MOUSE_FILTER_IGNORE
	_card_name = Look.title("", 34)
	_card_text = Look.rich("", 236)
	_card = PanelContainer.new()
	var words := Look.column([_card_name, _card_text])
	words.add_theme_constant_override("separation", 2)
	_card.add_child(Look.line([pic, words]))
	_pin(_card, PRESET_BOTTOM_LEFT, 12, -12)
	_card.visible = false


func _build_actions() -> void:
	_bar = Look.column([])
	_bar.alignment = BoxContainer.ALIGNMENT_END
	for x: Array in [["flame", "Fire arrow", "Shoot to set light to thatch, trees or scrub (G)", toggle_flame],
			["raise", "Raise ladder", "Stand a scaling ladder against the wall (L)", raise_ladder],
			["push", "Push ladder down", "Heave an enemy ladder off the wall (L)", push_ladder],
			["undo", "Take back move", "Take back the last move (U)", undo],
			["next", "Next figure", "Pick up the next figure that can act (Tab)", next_figure],
			["end", "End step", "Finish this step (Enter)", end_step]]:
		_bar.add_child(_tool(x[1], x[2], x[3], x[0]))
	_buttons.end.add_theme_font_size_override("font_size", 30)
	_pin(_bar, PRESET_BOTTOM_RIGHT, -12, -12)


func _build_hint() -> void:
	_hint = Look.label("", Look.BODY)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_box = PanelContainer.new()
	_hint_box.add_theme_stylebox_override("panel", Look.theme().get_stylebox("normal", "Button"))
	_hint_box.mouse_filter = MOUSE_FILTER_IGNORE
	_hint_box.add_child(_hint)
	_pin(_hint_box, PRESET_CENTER_BOTTOM, 60, -14)
	resized.connect(_arrange)


func _build_dice() -> void:
	add_child(tray)
	var pic := TextureRect.new()
	pic.texture = tray.get_texture()
	pic.custom_minimum_size = Vector2(320, 220)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tray_pic = pic
	pic.mouse_filter = MOUSE_FILTER_IGNORE
	_dice_title = Look.label("", Look.BODY)
	_dice_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dice_title.custom_minimum_size.x = 320
	_dice_odds = Look.label("", Look.SMALL, Look.DIM)
	_dice_result = Look.label("", 26)
	_dice_result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dice_result.custom_minimum_size = Vector2(320, 62)
	_column = Control.new()
	_column.custom_minimum_size = Vector2(320, 50)
	_column.mouse_filter = MOUSE_FILTER_IGNORE
	_column.draw.connect(_draw_column)
	_dice = PanelContainer.new()
	_dice.mouse_filter = MOUSE_FILTER_IGNORE
	var v := Look.column([_dice_title, pic, _dice_odds, _column, _dice_result])
	v.add_theme_constant_override("separation", 4)
	_dice.add_child(v)
	_pin(_dice, PRESET_TOP_RIGHT, -12, 70)
	_dice.visible = false


func _build_log() -> void:
	_log_text = Look.rich("", 330)
	_log_text.fit_content = false
	_log_text.scroll_active = true
	_log_text.scroll_following = true
	_log_text.custom_minimum_size.y = 260
	_log = PanelContainer.new()
	_log.add_child(_log_text)
	_pin(_log, PRESET_TOP_LEFT, 12, 158)
	_log.visible = false


# ---------------------------------------------------------------- telling it things

func show_state(b: Battle, computer: bool) -> void:
	_phase = mini(b.phase, 4)
	_phase_side = b.side
	_side.text = b.side.capitalize()
	_side.add_theme_color_override("font_color", Look.side(b.side))
	_shrink(_top)
	_turn.text = "Turn %d of %d" % [b.turn, b.scenario.limit]
	_step.text = STEPS[_phase] + ("  (computer)" if computer else "")
	_pips.queue_redraw()
	show_log(b)


func show_log(b: Battle) -> void:
	if not _log.visible:
		return
	var out := PackedStringArray()
	for l: Dictionary in b.log_lines.slice(-40):
		var col: Color = {"red": Look.RED, "blue": Look.BLUE, "turn": Look.GOLD}.get(l.side, Look.INK)
		out.append("[color=#%s]%s[/color]" % [col.to_html(false), l.text])
	_log_text.text = "\n".join(out)


func toggle_log(b: Battle) -> void:
	_log.visible = not _log.visible
	show_log(b)


func hint(text: String) -> void:
	_hint.text = text
	_hint_box.visible = text != ""
	_shrink(_hint_box)


func offer(name: String, on: bool, text := "") -> void:
	var b: Button = _buttons[name]
	b.visible = on
	if text != "":
		b.text = text
	if name != "roofs":
		_shrink(_bar)


func show_actions(on: bool) -> void:
	_bar.visible = on


## The figure in the player's hand or under the pointer.
func show_figure(u: Unit, b: Battle) -> void:
	_card.visible = u != null
	if not u:
		_shown = -1
		return
	if _shown != u.id:
		_shown = u.id
	_model.mesh = Sculptor.cast(u.type, u.name, u.side, u.mounted, u.ladder)
	_model.scale = Vector3.ONE * (0.8 if u.mounted or u.engine else 1.05)
	_card_name.text = u.name
	_card_name.add_theme_color_override("font_color", Look.side(u.side))
	var t: String = TYPE_NAMES[u.type]
	if u.mounted:
		t = "Mounted " + t.to_lower()
	var lines := PackedStringArray([t])
	if not u.engine:
		lines.append("Attack [color=#ffd166]%d[/color]  Defence [color=#ffd166]%d[/color]" % [u.attack(), u.defence()])
	if u.side == b.side and b.phase <= Battle.MOVE:
		lines.append("Movement [color=#ffd166]%d[/color] of %d" % [u.mp, u.move()])
	else:
		lines.append("Movement [color=#ffd166]%d[/color]" % u.move())
	if WEAPON_NAMES.has(u.weapon):
		var w: String = WEAPON_NAMES[u.weapon]
		if u.fire_arrows > 0:
			w += ", %d fire arrows" % u.fire_arrows
		if u.loaded_turn > b.turn:
			w += " (loading until turn %d)" % u.loaded_turn
		lines.append(w)
	elif u.engine and u.loaded_turn > b.turn:
		lines.append("Loading until turn %d" % u.loaded_turn)
	if u.ladder:
		lines.append("Carries a scaling ladder")
	var state := PackedStringArray()
	if u.wounded:
		state.append("wounded")
	if u.stunned:
		state.append("stunned")
	if not state.is_empty():
		lines.append("[color=#ff6b57]%s[/color]" % " and ".join(state).capitalize())
	_card_text.text = "\n".join(lines)
	_shrink(_card)


func show_banner(text: String, who: String) -> void:
	_banner.text = text
	_banner.add_theme_color_override("font_color", Look.side(who))
	_banner.offset_left = 0
	_banner.offset_right = 0
	var tw := create_tween()
	tw.tween_property(_banner, "modulate:a", 1.0, 0.15)
	tw.tween_interval(0.9)
	tw.tween_property(_banner, "modulate:a", 0.0, 0.4)


# ---------------------------------------------------------------- dice

func show_roll(r: Dictionary) -> void:
	_roll = r
	_roll_done = false
	_dice_title.text = r.title
	_dice_title.add_theme_color_override("font_color", Look.side(r.side))
	_dice_odds.text = ("Odds of %s, so column %s:" % [r.odds, r.odds]) if r.table != "" else "Needs %s" % r.odds
	_dice_result.text = ""
	_column.visible = r.table != ""
	_column.queue_redraw()
	_dice.visible = true
	_dice.modulate.a = 1.0
	_shrink(_dice)


func roll_landed() -> void:
	_roll_done = true
	_dice_result.text = "%d: %s" % [_roll.value, _roll.outcome]
	_dice_result.add_theme_color_override("font_color", Look.GOLD if _roll.good else Look.DIM)
	_column.queue_redraw()


func clear_dice() -> void:
	if _dice.visible:
		var tw := create_tween()
		tw.tween_interval(0.5)
		tw.tween_property(_dice, "modulate:a", 0.0, 0.25)
		tw.tween_callback(func() -> void:
			if _dice.modulate.a <= 0.01:
				_dice.visible = false
				tray.rest())


## The column of the results table being rolled on: all ten faces and what each would do.
func _draw_column() -> void:
	if _roll.is_empty() or _roll.table == "":
		return
	var rows: Array = GameData.tables[_roll.table]
	var font := get_theme_default_font()
	for i in 10:
		var res: String = rows[i][_roll.col - 1]
		var box := Rect2(i * 32, 0, 30, 48)
		var hit: bool = _roll_done and i + 1 == _roll.value
		_column.draw_rect(box, Look.GOLD if hit else Color(0.13, 0.09, 0.08))
		_column.draw_rect(box, Color(0.5, 0.37, 0.2), false, 2)
		var ink := Color(0.12, 0.07, 0.04) if hit else Look.DIM
		_column.draw_string(font, box.position + Vector2(0, 17), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, 30, 16, ink)
		_column.draw_string(font, box.position + Vector2(0, 40), "-" if res == "." else res, HORIZONTAL_ALIGNMENT_CENTER, 30, 24, Color(0.12, 0.07, 0.04) if hit else (Look.INK if res != "." else Color(Look.DIM, 0.5)))


# ---------------------------------------------------------------- labels standing on the board

func _process(delta: float) -> void:
	_model.rotation.y += delta * 0.8
	_marks.queue_redraw()


func _draw_marks() -> void:
	if not project.is_valid():
		return
	var font := get_theme_default_font()
	for l in labels:
		var p: Vector2 = project.call(l.at)
		if p == Vector2.INF:
			continue
		var w := font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x + 12
		var box := Rect2((p - Vector2(w * 0.5, 13)).round(), Vector2(w, 26).round())
		_marks.draw_rect(box, Color(0.07, 0.04, 0.04, 0.88))
		_marks.draw_rect(box, l.col, false, 2)
		_marks.draw_string(font, box.position + Vector2(6, 20), l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, l.col)
