class_name PhoneMenu
extends Menu
## The title screen for phones: one thing at a time, with thumb-sized buttons.
## Home -> Play together (join a game, or host one) or Battle the bots -> set up the battle.

var _home: Control
var _together: Control
var _setup: Control
var _setup_title: Label
var _go: Button
var _rows: VBoxContainer       # the games found on this Wi-Fi
var _solo := false


func _ready() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	_team = cfg.get_value("player", "team", randi() % C.TEAM_COLORS.size())
	_backdrop()
	_make_fields(cfg)
	_home = _build_home()
	_together = _build_together()
	_setup = _build_setup()
	_update_mode_help()      # again, now that the Boss row exists to be hidden
	_show(_home)
	Net.start_discovery()
	Net.hosts_changed.connect(_refresh_hosts)
	_refresh_hosts()


func go_back() -> bool:
	if _setup.visible and not _solo:
		_show(_together)
	elif not _home.visible:
		_show(_home)
	else:
		return false
	return true


func _show(page: Control) -> void:
	for p in [_home, _together, _setup]:
		p.visible = p == page
	_status.get_parent().remove_child(_status) if _status.get_parent() else null
	(page.get_node("Col") as VBoxContainer).add_child(_status)
	status("")


## A full-screen page, clear of the camera hole, with a heading and a Back button.
func _page(title: String) -> VBoxContainer:
	var holder := Control.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(holder)
	var col := VBoxContainer.new()
	col.name = "Col"
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	var cut := Touch.insets(size)
	col.offset_left = 30 + cut.x
	col.offset_right = -30 - cut.y
	col.offset_top = 16 if title != "" else 186
	col.offset_bottom = -10
	col.add_theme_constant_override("separation", 12)
	holder.add_child(col)
	if title != "":
		var head := _row(col)
		head.add_child(_big("Back", func(): go_back(), 130))
		head.add_child(_label("  " + title, 32, Color("ffd23f")))
	return col


func _row(col: Container) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 14)
	col.add_child(r)
	return r


func _big(text: String, cb: Callable, width := 0, gold := false) -> Button:
	var b := _button(text, cb)
	b.custom_minimum_size = Vector2(width, 62)
	b.add_theme_font_size_override("font_size", 24)
	if width == 0:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if gold:
		b.add_theme_color_override("font_color", Color("ffd23f"))
	return b


func _build_home() -> Control:
	var col := _page("")
	var cols := _row(col)
	cols.add_theme_constant_override("separation", 40)
	var you := VBoxContainer.new()
	you.add_theme_constant_override("separation", 10)
	cols.add_child(you)
	you.add_child(_label("Your pirate name", 19))
	_name.custom_minimum_size = Vector2(0, 56)
	_name.add_theme_font_size_override("font_size", 26)
	you.add_child(_name)
	you.add_child(_label("Sail colour", 19))
	var grid := _swatch_grid(Vector2(56, 50))
	grid.columns = 7
	you.add_child(grid)
	var play := VBoxContainer.new()
	play.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	play.add_theme_constant_override("separation", 14)
	cols.add_child(play)
	play.add_child(_big("Play together on Wi-Fi", func(): _show(_together), 0, true))
	play.add_child(_big("Campaign: the story", func():
		_save()
		campaign_requested.emit(_name.text.strip_edges(), _team), 0, true))
	play.add_child(_big("Battle the bots", _open_setup.bind(true)))
	play.add_child(_big("Options", func():
		_save()
		options_requested.emit()))
	for b in play.get_children():
		b.custom_minimum_size.y = 82
	return col.get_parent()


func _build_together() -> Control:
	var col := _page("PLAY TOGETHER")
	col.add_child(_label("Everyone needs to be on the same Wi-Fi. One person hosts, and everyone else taps their game.", 18, Color("e8d8b0")))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 10)
	scroll.add_child(_rows)
	var foot := _row(col)
	foot.add_child(_big("Host a game", _open_setup.bind(false), 260, true))
	foot.add_child(_label("   Not in the list? Type the host's number:", 17))
	_ip.placeholder_text = "192.168.1.20"
	_ip.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER_DECIMAL
	_ip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ip.add_theme_font_size_override("font_size", 24)
	foot.add_child(_ip)
	foot.add_child(_big("Join", func(): _join(_ip.text), 110))
	return col.get_parent()


func _build_setup() -> Control:
	var col := _page("SET UP THE BATTLE")
	_setup_title = col.get_child(0).get_child(1)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 12)
	col.add_child(grid)
	for f in [["Game", _mode], ["Boss", _boss_pick], ["Weather", _weather], ["Round", _minutes], ["Bot skill", _skill]]:
		var pick: OptionButton = f[1]
		pick.custom_minimum_size = Vector2(0, 56)
		pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pick.add_theme_font_size_override("font_size", 22)
		pick.get_popup().add_theme_font_size_override("font_size", 24)
		pick.get_popup().add_theme_constant_override("v_separation", 18)
		_field(grid, f[0], pick)
	# A phone keyboard is a clumsy way to pick a number, so bots get minus and plus buttons.
	var bots := HBoxContainer.new()
	bots.add_theme_constant_override("separation", 10)
	var n := _label("", 24)
	n.custom_minimum_size = Vector2(60, 0)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var step := func(by: int):
		_bots.value += by
		n.text = str(int(_bots.value))
	bots.add_child(_big("-", step.bind(-1), 80))
	bots.add_child(n)
	bots.add_child(_big("+", step.bind(1), 80))
	step.call(0)
	_field(grid, "Bots", bots)
	col.add_child(_bots)
	_bots.visible = false
	_mode_help.add_theme_font_size_override("font_size", 18)
	col.add_child(_mode_help)
	_go = _big("", func(): _host(false, _solo), 0, true)
	col.add_child(_go)
	return col.get_parent()


func _field(grid: GridContainer, text: String, field: Control) -> void:
	var r := HBoxContainer.new()
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_theme_constant_override("separation", 12)
	var l := _label(text, 20)
	l.custom_minimum_size = Vector2(96, 0)
	r.add_child(l)
	r.add_child(field)
	grid.add_child(r)


func _open_setup(solo: bool) -> void:
	_solo = solo
	_setup_title.text = "  BATTLE THE BOTS" if solo else "  HOST A GAME"
	_go.text = "START" if solo else "HOST THIS GAME"
	_show(_setup)


func _refresh_hosts() -> void:
	if _rows == null:
		return
	for c in _rows.get_children():
		c.queue_free()
	for ip in Net.hosts:
		var h: Dictionary = Net.hosts[ip]
		_rows.add_child(_big("%s's game    (%s)" % [h.name, h.info], _join.bind(ip)))
	if Net.hosts.is_empty():
		_rows.add_child(_label("Looking for games...", 22, Color(1, 1, 1, 0.7)))


## With no Boss choice to make, hide the whole row, not just the button.
func _update_mode_help() -> void:
	super()
	if _boss_pick.get_parent() is HBoxContainer:
		_boss_pick.get_parent().visible = _boss_pick.visible


## The title, but only on the front page: the others need the room.
func _draw_preview() -> void:
	if _home and _home.visible:
		super()
