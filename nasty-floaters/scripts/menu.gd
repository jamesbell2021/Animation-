class_name Menu
extends Control
## Title screen: pick a name and a colour, then host or join. Games on the LAN appear by
## themselves (UDP beacons); typing the host's IP works when a network blocks broadcasts.

signal host_requested(player_name: String, team: int, spectate: bool, bots: int, minutes: int, mode: int, boss_ai: bool, skill: int, weather: int, solo: bool)
signal campaign_requested(player_name: String, team: int)
signal options_requested
signal join_requested(ip: String, player_name: String, team: int)

const FONT := preload("res://fonts/DotGothic16-Regular.ttf")
const SETTINGS := "user://settings.cfg"

var _name: LineEdit
var _ip: LineEdit
var _bots: SpinBox
var _minutes: OptionButton
var _mode: OptionButton
var _boss_pick: OptionButton
var _skill: OptionButton
var _weather: OptionButton
var _mode_help: Label
var _screen_btn: Button
var _hosts: ItemList
var _status: Label
var _team := 0
var _swatches: Array[Button] = []
var _preview: Control
var _t := 0.0


func _ready() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	_team = cfg.get_value("player", "team", randi() % C.TEAM_COLORS.size())

	_backdrop()
	_make_fields(cfg)
	var root := HBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 80
	root.offset_top = 210
	root.offset_right = -80
	root.offset_bottom = -40
	root.add_theme_constant_override("separation", 60)
	add_child(root)

	# --- Left column: who you are, hosting ---
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(560, 0)
	left.add_theme_constant_override("separation", 10)
	root.add_child(left)
	left.add_child(_label("Your pirate name", 18))
	left.add_child(_name)
	left.add_child(_label("Sail colour", 18))
	left.add_child(_swatch_grid(Vector2(44, 34)))
	left.add_child(_spacer(4))
	left.add_child(_label("SET UP A BATTLE", 18, Color("ffd23f")))
	var opts := HBoxContainer.new()
	opts.add_theme_constant_override("separation", 12)
	left.add_child(opts)
	opts.add_child(_label("Bots", 16))
	opts.add_child(_bots)
	opts.add_child(_label("   Round", 16))
	opts.add_child(_minutes)
	var mrow := HBoxContainer.new()
	mrow.add_theme_constant_override("separation", 12)
	left.add_child(mrow)
	mrow.add_child(_label("Mode", 16))
	mrow.add_child(_mode)
	mrow.add_child(_boss_pick)
	var wrow := HBoxContainer.new()
	wrow.add_theme_constant_override("separation", 12)
	left.add_child(wrow)
	wrow.add_child(_label("Weather", 16))
	wrow.add_child(_weather)
	wrow.add_child(_label("   Bot skill", 16))
	wrow.add_child(_skill)
	left.add_child(_mode_help)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	left.add_child(hb)
	hb.add_child(_button("Host and play", func(): _host(false)))
	hb.add_child(_button("Host on projector (watch only)", func(): _host(true)))
	var toggles := HBoxContainer.new()
	toggles.add_theme_constant_override("separation", 12)
	left.add_child(toggles)
	var music_btn := _button("Music: on" if Music.enabled else "Music: off", func(): pass)
	music_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	music_btn.pressed.connect(func(): music_btn.text = "Music: on" if Music.toggle() else "Music: off")
	toggles.add_child(music_btn)
	_screen_btn = _button("", func(): Screen.toggle())
	_screen_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_screen_btn.tooltip_text = "F11 or Alt+Enter also switches, any time"
	toggles.add_child(_screen_btn)
	var rumble_btn := _button("Rumble: on" if Haptics.is_enabled() else "Rumble: off", func(): pass)
	rumble_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rumble_btn.tooltip_text = "Controller vibration when you fire, get hit or something explodes nearby"
	rumble_btn.pressed.connect(func(): rumble_btn.text = "Rumble: on" if Haptics.toggle() else "Rumble: off")
	toggles.add_child(rumble_btn)
	var fest_btn := _button(Festive.label(), func(): pass)
	fest_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fest_btn.tooltip_text = "Christmas decorations, snow and a festive tune. Auto = on from 1 December to 6 January"
	fest_btn.pressed.connect(func():
		Festive.cycle()
		fest_btn.text = Festive.label()
		StackArt.festive = Festive.is_on()
		StackArt._ship_cache.clear()
		Music.refresh_festive())
	toggles.add_child(fest_btn)
	left.add_child(_label("Bots fill empty places and leave when real players join. Max %d ships." % C.MAX_SHIPS, 14, Color(1, 1, 1, 0.6)))

	# --- Right column: joining ---
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 10)
	root.add_child(right)
	right.add_child(_label("PLAY ON YOUR OWN", 18, Color("ffd23f")))
	var solo := HBoxContainer.new()
	solo.add_theme_constant_override("separation", 12)
	right.add_child(solo)
	var stars := 0
	for id in Profile.stars:
		stars += Profile.star_count(id)
	var camp := _button("Campaign: the story" + ("   (%d stars)" % stars if stars > 0 else ""), func():
		_save()
		campaign_requested.emit(_name.text.strip_edges(), _team))
	camp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	camp.custom_minimum_size = Vector2(0, 60)
	camp.add_theme_font_size_override("font_size", 24)
	camp.add_theme_color_override("font_color", Color("ffd23f"))
	solo.add_child(camp)
	var alone := _button("Battle the bots", func(): _host(false, true))
	alone.tooltip_text = "Uses the battle set up on the left, without the network"
	solo.add_child(alone)
	right.add_child(_spacer(8))
	right.add_child(_label("JOIN A GAME ON THIS NETWORK", 18, Color("ffd23f")))
	_hosts.custom_minimum_size = Vector2(0, 150)
	_hosts.add_theme_font_size_override("font_size", 18)
	_hosts.item_activated.connect(func(i): _join(_hosts.get_item_metadata(i)))
	right.add_child(_hosts)
	right.add_child(_button("Join selected game", func():
		var sel := _hosts.get_selected_items()
		if not sel.is_empty():
			_join(_hosts.get_item_metadata(sel[0]))))
	right.add_child(_spacer(8))
	right.add_child(_label("...or type the IP shown on the host's screen", 16))
	var jb := HBoxContainer.new()
	jb.add_theme_constant_override("separation", 12)
	right.add_child(jb)
	_ip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ip.add_theme_font_size_override("font_size", 20)
	jb.add_child(_ip)
	jb.add_child(_button("Join", func(): _join(_ip.text)))
	right.add_child(_button("Options: keys, text size, colour-blind colours", func():
		_save()
		options_requested.emit()))
	right.add_child(_status)

	Net.start_discovery()
	Net.hosts_changed.connect(_refresh_hosts)
	_refresh_hosts()


## Android's Back button. Returns false if there's nothing to go back to.
func go_back() -> bool:
	return false


func _backdrop() -> void:
	size = get_viewport_rect().size
	var bg := ColorRect.new()
	bg.color = C.WATER
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	var water := ShaderMaterial.new()
	water.shader = preload("res://shaders/water.gdshader")
	bg.material = water
	add_child(bg)
	_preview = Control.new()
	_preview.set_anchors_preset(Control.PRESET_FULL_RECT)
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview.draw.connect(_draw_preview)
	add_child(_preview)


## Everything that can be filled in, set to what was chosen last time. PhoneMenu lays the same
## fields out differently.
func _make_fields(cfg: ConfigFile) -> void:
	_name = LineEdit.new()
	_name.max_length = 16
	_name.text = cfg.get_value("player", "name", C.BOT_NAMES[randi() % C.BOT_NAMES.size()])
	_name.add_theme_font_size_override("font_size", 22)
	_bots = SpinBox.new()
	_bots.min_value = 0
	_bots.max_value = C.MAX_SHIPS - 1
	_bots.value = cfg.get_value("host", "bots", 5)
	_minutes = OptionButton.new()
	for m in C.ROUND_LENGTHS:
		_minutes.add_item("%d minutes" % m)
	_minutes.select(cfg.get_value("host", "minutes_idx", 1))
	_mode = OptionButton.new()
	for m in C.MODE_NAMES:
		_mode.add_item(m)
	_mode.select(clampi(cfg.get_value("host", "mode", 0), 0, C.MODE_NAMES.size() - 1))
	_boss_pick = OptionButton.new()
	_boss_pick.add_item("Boss: computer")
	_boss_pick.add_item("Boss: random player")
	_boss_pick.select(cfg.get_value("host", "kraken_idx", 0))
	_weather = OptionButton.new()
	for w in C.WEATHER_NAMES:
		_weather.add_item(w)
	_weather.select(clampi(cfg.get_value("host", "weather", 0), 0, 3))
	_skill = OptionButton.new()
	for k in C.SKILL_NAMES:
		_skill.add_item(k)
	_skill.select(clampi(cfg.get_value("host", "skill", C.Skill.NORMAL), 0, 2))
	_mode_help = _label("", 14, Color(1, 1, 1, 0.7))
	_mode.item_selected.connect(func(_i): _update_mode_help())
	_update_mode_help()
	_hosts = ItemList.new()
	_ip = LineEdit.new()
	_ip.placeholder_text = "e.g. 192.168.1.20"
	_ip.text = cfg.get_value("join", "ip", "")
	_ip.text_submitted.connect(func(t): _join(t))
	_status = _label("", 17, Color("ffb0a0"))
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _swatch_grid(cell: Vector2) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 10
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	for i in C.TEAM_COLORS.size():
		var b := Button.new()
		b.custom_minimum_size = cell
		b.tooltip_text = C.TEAM_COLOR_NAMES[i]
		var sb := StyleBoxFlat.new()
		sb.bg_color = C.TEAM_COLORS[i]
		sb.set_border_width_all(3)
		sb.border_color = Color(0, 0, 0, 0.4)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", sb)
		b.add_theme_stylebox_override("pressed", sb)
		b.pressed.connect(_pick_team.bind(i))
		grid.add_child(b)
		_swatches.append(b)
	_pick_team(_team)
	return grid


func _exit_tree() -> void:
	Net.stop_discovery()


func status(text: String) -> void:
	if _status:
		_status.text = text


func _label(text: String, size: int, col := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("outline_size", 4)
	return l


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 48)
	b.add_theme_font_size_override("font_size", 19)
	b.pressed.connect(cb)
	b.pressed.connect(func(): Sfx.play("blip"))
	return b


func _spacer(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


func _pick_team(i: int) -> void:
	_team = i
	for k in _swatches.size():
		var sb: StyleBoxFlat = _swatches[k].get_theme_stylebox("normal")
		sb.border_color = Color.WHITE if k == i else Color(0, 0, 0, 0.4)


func _refresh_hosts() -> void:
	_hosts.clear()
	for ip in Net.hosts:
		var h: Dictionary = Net.hosts[ip]
		var i := _hosts.add_item("%s's game   (%s)   %s" % [h.name, h.info, ip])
		_hosts.set_item_metadata(i, ip)
	if Net.hosts.is_empty():
		var i := _hosts.add_item("Looking for games...")
		_hosts.set_item_disabled(i, true)
		_hosts.set_item_metadata(i, "")


func _update_mode_help() -> void:
	_mode_help.text = C.MODE_HELP[_mode.selected]
	_boss_pick.visible = C.is_boss_mode(_mode.selected)


func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)     # keep everything else that's saved in there
	cfg.set_value("host", "skill", _skill.selected)
	cfg.set_value("host", "weather", _weather.selected)
	cfg.set_value("player", "name", _name.text.strip_edges())
	cfg.set_value("player", "team", _team)
	cfg.set_value("host", "bots", int(_bots.value))
	cfg.set_value("host", "minutes_idx", _minutes.selected)
	cfg.set_value("host", "mode", _mode.selected)
	cfg.set_value("host", "kraken_idx", _boss_pick.selected)
	cfg.set_value("join", "ip", _ip.text.strip_edges())
	cfg.save(SETTINGS)


func _host(spectate: bool, solo := false) -> void:
	_save()
	host_requested.emit(_name.text.strip_edges(), _team, spectate, int(_bots.value), C.ROUND_LENGTHS[maxi(0, _minutes.selected)],
		maxi(0, _mode.selected), _boss_pick.selected != 1, _skill.selected, _weather.selected, solo)


func _join(ip: String) -> void:
	if ip.strip_edges() == "":
		status("Pick a game from the list or type the host's IP.")
		return
	_save()
	join_requested.emit(ip.strip_edges(), _name.text.strip_edges(), _team)


func _process(delta: float) -> void:
	_t += delta
	size = get_viewport_rect().size   # the menu's parent isn't a Control, so size it by hand
	(get_child(0).material as ShaderMaterial).set_shader_parameter("time_s", _t)
	_preview.queue_redraw()
	if _screen_btn == null:
		return
	# Kept in step every frame, as F11 can change it too.
	_screen_btn.text = "Screen: fullscreen  (F11)" if Screen.is_fullscreen() else "Screen: window  (F11)"


## Title and a big spinning stacked-sprite ship in your colour.
func _draw_preview() -> void:
	var sz := size
	var title := "NASTY FLOATERS"
	var fs := 92
	var w := FONT.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	_preview.draw_string_outline(FONT, Vector2(sz.x * 0.5 - w * 0.5, 118), title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 14, Color("1a0e08"))
	var fest := Festive.is_on()
	if fest:
		# Snow settled on top of every letter: a white copy peeking out above the gold.
		_preview.draw_string(FONT, Vector2(sz.x * 0.5 - w * 0.5, 113), title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("f4f8ff"))
	_preview.draw_string(FONT, Vector2(sz.x * 0.5 - w * 0.5, 118), title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("ffd23f"))
	if fest:
		_draw_festive(sz, w, fs)
	var sub := "a pop-up campaign and a %d-pirate LAN battle   -   trade cargo, sink rivals, grab the loot" % C.MAX_SHIPS
	if fest:
		sub = "Merry Christmas, me hearties!   -   the festive edition"
	var sw := FONT.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	_preview.draw_string_outline(FONT, Vector2(sz.x * 0.5 - sw * 0.5, 158), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 5, Color(0, 0, 0, 0.6))
	_preview.draw_string(FONT, Vector2(sz.x * 0.5 - sw * 0.5, 158), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("e8d8b0"))
	# The version, so the class can check every PC runs the same build.
	_preview.draw_string(FONT, Vector2(16, sz.y - 14), "v" + C.VERSION, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1, 0.45))
	# The ship, stacked at 5x.
	StackArt.festive = fest
	var atlas := StackArt.ship_atlas(_team, true)
	var centre := Vector2(sz.x - 150, 178) if not Touch.on else Vector2(sz.x - 130, 128)
	var scale := 4.0 if not Touch.on else 3.0
	var rot := _t * 0.6
	for i in StackArt.SHIP_LAYERS:
		for half in [0.0, 0.5]:
			_preview.draw_set_transform(centre + Vector2(0, -(i + half) * scale + sin(_t * 2.0) * 3.0), rot, Vector2(scale, scale))
			_preview.draw_texture_rect_region(atlas, Rect2(-StackArt.SHIP_CW * 0.5, -StackArt.SHIP_CH * 0.5, StackArt.SHIP_CW, StackArt.SHIP_CH),
				Rect2(i * StackArt.SHIP_CW, 0, StackArt.SHIP_CW, StackArt.SHIP_CH))
	_preview.draw_set_transform_matrix(Transform2D.IDENTITY)



## Festive menu: snow piled on the title, falling snow and strings of lights along the top.
func _draw_festive(sz: Vector2, _title_w: float, _fs: int) -> void:
	# Fairy lights swagged across the top of the screen.
	var n := 28
	for i in n:
		var u := float(i) / (n - 1)
		var px := u * sz.x
		var py := 10.0 + absf(sin(u * PI * 4.0)) * 22.0
		var c: Color = [Color("ff3b3b"), Color("ffd23f"), Color("3bff6a"), Color("3bb4ff"), Color("ff6ad8")][i % 5]
		var lit := int(_t * 3.0 + i) % 3 != 0
		_preview.draw_circle(Vector2(px, py), 9.0, Color(c, 0.25 if lit else 0.0))
		_preview.draw_circle(Vector2(px, py), 4.0, c if lit else c.darkened(0.6))
	for i in n - 1:
		var u0 := float(i) / (n - 1)
		var u1 := float(i + 1) / (n - 1)
		_preview.draw_line(Vector2(u0 * sz.x, 10.0 + absf(sin(u0 * PI * 4.0)) * 22.0), Vector2(u1 * sz.x, 10.0 + absf(sin(u1 * PI * 4.0)) * 22.0), Color(0.1, 0.25, 0.1, 0.8), 2.0)
	# Snow, falling through everything.
	for i in 180:
		var sx := fposmod(i * 97.3 + sin(_t * 0.7 + i) * 30.0, sz.x)
		var sy := fposmod(i * 53.7 + _t * (30.0 + (i % 5) * 12.0), sz.y)
		var s := 2.0 + float(i % 3)
		_preview.draw_rect(Rect2(sx, sy, s, s), Color(1, 1, 1, 0.75))
