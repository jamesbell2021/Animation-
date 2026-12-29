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
	if Touch.on:
		_phone_options()
		return
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_body.add_child(row)
	var size_btn := _ui.button("Text in the game: " + Settings.TEXT_NAMES[Settings.text_size], func():
		Settings.cycle_text()
		_refresh())
	size_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(size_btn)
	var cb := _ui.button("Colour-blind colours: " + ("on" if Settings.colorblind else "off"), func():
		Settings.toggle_colorblind()
		_refresh())
	cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(cb)
	var tips := _ui.button("Beginner tips: " + ("on" if Guide.on else "off"), func():
		Guide.toggle()
		_refresh())
	tips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(tips)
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


## No keys to change on a phone, but everything from the PC's menu needs a home.
func _phone_options() -> void:
	_body.offset_left = 120
	_body.offset_right = -120
	_body.offset_top = 20
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 12)
	_body.add_child(grid)
	var on_off := func(on: bool) -> String: return "on" if on else "off"
	var rows := [
		["Text in the game: " + Settings.TEXT_NAMES[Settings.text_size], Settings.cycle_text],
		["Colour-blind colours: " + on_off.call(Settings.colorblind), Settings.toggle_colorblind],
		["Auto-fire: " + on_off.call(Touch.auto_fire), Touch.toggle_auto_fire],
		["Vibration: " + on_off.call(Haptics.is_enabled()), Haptics.toggle],
		["Music: " + on_off.call(Music.enabled), Music.toggle],
		[Festive.label(), func():
			Festive.cycle()
			StackArt.festive = Festive.is_on()
			StackArt._ship_cache.clear()
			Music.refresh_festive()],
		["Beginner tips: " + on_off.call(Guide.on), Guide.toggle],
		["Show speed (fps): " + on_off.call(Touch.show_fps), Touch.toggle_fps],
	]
	for r in rows:
		var act: Callable = r[1]
		var b := _ui.button(r[0], func():
			act.call()
			_refresh())
		b.custom_minimum_size = Vector2(0, 62)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(b)
	_body.add_child(_ui.para("Auto-fire shoots by itself when an enemy is lined up with your guns. You still steer, and you can fire by hand too.", 17, Color(1, 1, 1, 0.8)))
	var done := _ui.button("Done", func(): closed.emit())
	done.custom_minimum_size = Vector2(0, 62)
	_body.add_child(done)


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
