class_name OptionsScreen
extends Control
## Text size, colour-blind colours and which key does what.

signal closed

var _ui: MenuKit
var _body: VBoxContainer
var _waiting := ""      # the action whose new key we're waiting for
var _note := ""


func _ready() -> void:
	_ui = MenuKit.new()
	_ui.backdrop(self)
	_refresh()


func _process(_delta: float) -> void:
	size = get_viewport_rect().size
	_ui.animate()


func _refresh() -> void:
	if _body:
		_body.queue_free()
	_body = VBoxContainer.new()
	_body.set_anchors_preset(Control.PRESET_FULL_RECT)
	_body.offset_left = 380
	_body.offset_right = -380
	_body.offset_top = 40
	_body.offset_bottom = -30
	_body.add_theme_constant_override("separation", 9)
	add_child(_body)
	_body.add_child(_ui.label("OPTIONS", 38, Color("ffd23f")))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_body.add_child(row)
	var size_btn := _ui.button("Text in the game: " + Settings.TEXT_NAMES[Settings.text_size], func():
		Settings.cycle_text()
		_refresh())
	size_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(size_btn)
	var cb := _ui.button("Colour-blind team colours: " + ("on" if Settings.colorblind else "off"), func():
		Settings.toggle_colorblind()
		_refresh())
	cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(cb)
	_body.add_child(_ui.para("Colour-blind colours change the red team to orange. The choices here only affect this PC.", 15, Color(1, 1, 1, 0.7)))
	_body.add_child(_ui.label("KEYS   (press one to change it)", 22, Color("e8d8b0")))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 8)
	_body.add_child(grid)
	for a in Settings.ACTIONS:
		var text: String = "Press a key...   (ESC to cancel)" if a == _waiting else "%s:   %s" % [Settings.ACTIONS[a][0], Settings.key_name(a)]
		var b := _ui.button(text, func():
			_waiting = a
			_note = ""
			_refresh())
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if a == _waiting:
			b.add_theme_color_override("font_color", Color("ffd23f"))
		grid.add_child(b)
	_body.add_child(_ui.para(_note if _note != "" else "If another action already uses the key, the two swap. The mouse and controller always work too: click to fire, or use the left stick, A and B, and the triggers.", 15,
		Color("ffb0a0") if _note != "" else Color(1, 1, 1, 0.7)))
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	_body.add_child(foot)
	foot.add_child(_ui.button("Done", func(): closed.emit()))
	foot.add_child(_ui.button("Put the keys back to normal", func():
		Settings.reset_keys()
		_waiting = ""
		_refresh()))


## _input, not _unhandled_input: the new key has to be caught before a button uses it.
func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if _waiting != "":
		get_viewport().set_input_as_handled()
		_note = "" if event.physical_keycode == KEY_ESCAPE else Settings.bind(_waiting, event.physical_keycode)
		_waiting = ""
		_refresh()
	elif event.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		closed.emit()
