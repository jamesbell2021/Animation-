extends CanvasLayer
## Pause menu: Esc or Start. Freezes the game tree; this layer keeps running.

var _panel: Control
var _resume: Button
var _note: Label
var _demo: Label

func _ready() -> void:
	layer = 25
	process_mode = Node.PROCESS_MODE_ALWAYS
	_panel = Control.new()
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.visible = false
	add_child(_panel)
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.02, 0.03, 0.05, 0.6)
	_panel.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	center.add_child(box)
	var title := Label.new()
	title.text = Strings.t("pause.title")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 56)
	Fonts.use_title(title)
	title.add_theme_color_override("font_color", Color(1.0, 0.78, 0.42))
	box.add_child(title)
	_resume = _button(box, Strings.t("pause.resume"), toggle)
	_button(box, Strings.t("title.logbook"), _open_logbook)
	_button(box, Strings.t("title.how"), _open_how)
	_button(box, Strings.t("title.settings"), _open_settings)
	_button(box, Strings.t("pause.quit"), _quit_to_title)
	_note = Label.new()
	_note.text = Strings.t("pause.note")
	_note.add_theme_font_size_override("font_size", 16)
	_note.add_theme_color_override("font_color", Color(0.75, 0.8, 0.85))
	box.add_child(_note)
	if Demo.on:
		_demo = _note.duplicate()
		_demo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_demo.add_theme_color_override("font_color", Demo.GOLD)
		box.add_child(_demo)

func _button(parent: Node, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.flat = true
	b.add_theme_font_size_override("font_size", 32)
	Fonts.use_title(b)
	b.add_theme_color_override("font_focus_color", Color(1.0, 0.78, 0.42))
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.78, 0.42))
	b.pressed.connect(func() -> void:
		Audio.sfx("ui_accept", Vector3.INF, -2.0, 0.0)
		cb.call())
	parent.add_child(b)
	return b

var _back := false
## Set by the fast game (HordeGame): it has no Run of its own, and leaves by its own door.
var fast_game: Node

func _unhandled_input(ev: InputEvent) -> void:
	if fast_game != null and (fast_game.picking() or fast_game.phase == "won" or fast_game.phase == "lost"):
		return
	if ev.is_action_pressed("pause") and (Run.active or fast_game != null):
		toggle()
		get_viewport().set_input_as_handled()
	elif ev is InputEventJoypadButton and ev.button_index == JOY_BUTTON_B:
		# B goes back to the game, once it's let go: pressed, it would be a B in the game too.
		if ev.pressed:
			_back = _panel.visible
		elif _back:
			_back = false
			if _panel.visible:
				toggle()

func _process(_delta: float) -> void:
	# (Settings and the rest open over it, with its own panel put away.)
	Net.menu_up = Net.started and (_panel.visible or get_child_count() > 1)
	if Net.menu_up and _over():
		_put_away()

func _over() -> bool:
	return fast_game.phase in ["won", "lost"] if fast_game != null else not Run.active

## On a network it can all end while somebody's in here, and the card that says so is
## underneath.
func _put_away() -> void:
	for page in get_children():
		if page != _panel:
			page._close()
	_panel.visible = false
	Net.menu_up = false

func _exit_tree() -> void:
	Net.menu_up = false

func toggle() -> void:
	# Only the story has days, and it's the host's machine that keeps it.
	_note.visible = fast_game == null and not Net.is_client()
	# On the LAN the night goes on for everyone else: the menu shows, nothing stops.
	if Net.started:
		_panel.visible = not _panel.visible
		if _panel.visible:
			_resume.grab_focus()
		return
	var paused := not get_tree().paused
	get_tree().paused = paused
	if paused:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_panel.visible = paused
	if _demo != null:
		_demo.text = Demo.line()
	if paused:
		_resume.grab_focus()

func _open_settings() -> void:
	var menu := preload("res://scenes/ui/settings_menu.gd").new()
	_panel.visible = false
	add_child(menu)
	menu.closed.connect(func() -> void:
		_panel.visible = true
		_resume.grab_focus())

func _open_logbook() -> void:
	var book := preload("res://scenes/ui/logbook.gd").new()
	_panel.visible = false
	add_child(book)
	book.closed.connect(func() -> void:
		_panel.visible = true
		_resume.grab_focus())

func _open_how() -> void:
	var page := preload("res://scenes/ui/how_to_play.gd").new()
	_panel.visible = false
	add_child(page)
	page.closed.connect(func() -> void:
		_panel.visible = true
		_resume.grab_focus())

func _quit_to_title() -> void:
	if fast_game != null:
		fast_game.to_title()
		return
	get_tree().paused = false
	Net.leave()
	Run.active = false
	Cycle.stop()
	get_tree().reload_current_scene()
