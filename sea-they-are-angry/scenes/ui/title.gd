extends CanvasLayer
## Start menu over the island at dusk. Keyboard, mouse and gamepad navigable.

signal start_requested(continue_save: bool, players: int)
## A new run of the story, from the night the lights went out.
signal story_requested(players: int)
## The story begun on the rock (the town taken as read).
signal rock_requested(players: int)

const GOLD := Color(1.0, 0.78, 0.42)
const PALE := Color(0.9, 0.92, 0.95)

const SHADE_SHADER := """
shader_type canvas_item;
void fragment() {
	float left = 1.0 - smoothstep(0.16, 0.62, UV.x + (UV.y - 0.5) * 0.06);
	float foot = smoothstep(0.72, 1.0, UV.y) * 0.45;
	float head = (1.0 - smoothstep(0.0, 0.18, UV.y)) * 0.25;
	COLOR = vec4(0.015, 0.025, 0.05, clamp(left * 0.74 + foot + head, 0.0, 0.9));
}
"""

var _keepers := 1
var _keepers_btn: Button
var _sea_btn: Button
var _sea_note: Label
var _device_label: Label
var _first: Button
var _hint: Label
var _main_box: VBoxContainer
var _story_box: VBoxContainer
var _story_first: Button
var _fast_btn: Button
var _pace_btn: Button
var _logbook_btn: Button
var _fast_note: Label
var _fast_players := 1

func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	# Dusk gathered on the left so the menu reads over the scene: it thins away toward
	# the island with no edge to it (it was a slab), and the foot of the screen darkens.
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = SHADE_SHADER
	var shade_mat := ShaderMaterial.new()
	shade_mat.shader = sh
	shade.material = shade_mat
	root.add_child(shade)
	var box := VBoxContainer.new()
	box.position = Vector2(90, 70)
	box.custom_minimum_size = Vector2(470, 0)
	box.add_theme_constant_override("separation", 3)
	root.add_child(box)
	var title := _label(box, Strings.t("title.name"), 74, GOLD)
	Fonts.use_title(title)
	title.add_theme_constant_override("line_spacing", -22)
	var sub := _label(box, Strings.t("title.tagline"), 26, PALE)
	Fonts.use_serif(sub)
	if Demo.on:
		_label(box, Demo.line(), 17, GOLD)
	# (Why they're back here, if it wasn't their own doing: the host has left the game.)
	if Net.last_error != "":
		_label(box, Net.last_error, 20, Color(1.0, 0.55, 0.45))
		Net.last_error = ""
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 14)
	box.add_child(gap)
	# The fast game first; the story (and everything it needs choosing) behind one button.
	_first = _button(box, "Hold the Town", _on_fast)
	_first.tooltip_text = "Kirkhaven at night, and the sea coming up over the quay in waves."
	# (How many, and how fast they come: the same line's, so smaller.)
	HordeGame.frenzy = Settings.horde_frenzy
	_fast_btn = _button(box, "", _cycle_fast, 23)
	_fast_btn.gui_input.connect(_on_fast_input)
	_pace_btn = _button(box, "", _cycle_pace, 23)
	_pace_btn.gui_input.connect(_on_pace_input)
	var net := _button(box, "Play on a network", _on_fast_lan)
	net.tooltip_text = "Up to four, each on a machine of their own."
	_shut(net, "network")
	_button(box, "The Story", func() -> void: _page(true))
	var pier := _button(box, "An Evening's Fishing", _on_fishing)
	pier.tooltip_text = "The end of the pier at Kirkhaven, the summer before. No guns. Mostly."
	_shut(pier, "fishing")
	_logbook_btn = _button(box, "", _on_logbook)
	_logbook_btn.tooltip_text = "What you've found and done, kept across every game."
	_update_logbook()
	# The rest of it small, on one line.
	var gap2 := Control.new()
	gap2.custom_minimum_size = Vector2(0, 6)
	box.add_child(gap2)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	box.add_child(row)
	for r: Array in [["title.how", _on_how], ["title.settings", _on_settings], ["title.credits", _on_credits], ["title.quit", _on_quit]]:
		_button(row, Strings.t(r[0]), r[1], 21)
	_fast_note = _label(box, "", 16, Color(0.75, 0.8, 0.85))
	_fast_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_main_box = box
	# The title comes up out of the dusk, then the menu a line at a time.
	if DisplayServer.get_name() != "headless":
		var rise := create_tween().set_parallel(true)
		var kids := box.get_children()
		for i in kids.size():
			var c := kids[i] as CanvasItem
			if c == null:
				continue
			c.modulate.a = 0.0
			rise.tween_property(c, "modulate:a", 1.0, 1.4 if i < 2 else 0.5).set_delay(0.5 * float(i) if i < 2 else 1.3 + 0.09 * float(i))
	# The story's page.
	box = VBoxContainer.new()
	box.position = Vector2(90, 70)
	box.custom_minimum_size = Vector2(470, 0)
	box.add_theme_constant_override("separation", 3)
	box.visible = false
	root.add_child(box)
	_story_box = box
	var st := _label(box, "The Story", 58, GOLD)
	Fonts.use_title(st)
	var ss := _label(box, "Kirkhaven, the crossing, the rock and what waits off it. The slower game.", 18, PALE)
	ss.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var save := SaveSys.load_run()
	if not save.is_empty():
		var ch := int(save.get("chapter", 1))
		var key := "title.continue_harbour" if ch == 2 else ("title.continue_escape" if ch == 3 else "title.continue")
		_story_first = _button(box, Strings.t(key, [] if ch == 3 else [int(save.get("night", 1))]), _on_continue)
	var new_btn := _button(box, Strings.t("title.new_run"), _on_new)
	if _story_first == null:
		_story_first = new_btn
	var rock_btn := _button(box, Strings.t("title.rock"), func() -> void: rock_requested.emit(_keepers))
	rock_btn.tooltip_text = Strings.t("title.rock_note")
	_shut(rock_btn, "rock")
	_keepers_btn = _button(box, "", _cycle_keepers)
	_keepers_btn.gui_input.connect(_on_keepers_input)
	_sea_btn = _button(box, "", _cycle_sea)
	_sea_btn.gui_input.connect(_on_sea_input)
	_sea_note = _label(box, "", 16, Color(0.75, 0.8, 0.85))
	_shut(_button(box, Strings.t("title.lan"), _on_lan), "network")
	_button(box, "Back", func() -> void: _page(false))
	_device_label = _label(box, "", 16, Color(0.75, 0.8, 0.85))
	_device_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# The record on one line, to leave the menu room on a small screen.
	var record: Array[String] = []
	var best := SaveSys.load_best()
	if best > 0:
		record.append("Best: night %d." % best)
	if SaveSys.chapter_done(1):
		var seas: int = int(SaveSys.load_profile().get("chapters", {}).get("1", 0))
		record.append("The story finished (%s)." % Difficulty.NAMES[clampi(seas, 0, 2)].to_lower())
	elif SaveSys.chapter_done(2):
		record.append("Kirkhaven left behind. The rock is next.")
	if not record.is_empty():
		_label(box, "  ".join(record), 18, GOLD)
	# What finishing the story on a harder sea has unlocked (SaveSys.UNLOCKS): one small line.
	var unlocks: Array = SaveSys.unlocked_names()
	if not unlocks.is_empty():
		_label(box, "Unlocked: %s (in Settings)." % ", ".join(unlocks), 15, Color(0.8, 0.84, 0.9, 0.85))
	_hint = _label(root, "", 15, Color(0.8, 0.84, 0.9, 0.8))
	var hint := _hint
	_update_hint()
	var ver := _label(root, "v%s%s" % [ProjectSettings.get_setting("application/config/version", ""), " demo" if Demo.on else ""], 14, Color(0.8, 0.84, 0.9, 0.6))
	ver.anchor_left = 1.0
	ver.anchor_right = 1.0
	ver.anchor_top = 1.0
	ver.anchor_bottom = 1.0
	ver.offset_left = -130.0 if Demo.on else -90.0
	ver.offset_top = -36.0
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_left = 90.0
	hint.offset_top = -36.0
	_update_keepers()
	_update_sea()
	_update_fast()
	_first.grab_focus.call_deferred()

# The story's page, or the front one.
func _page(story: bool) -> void:
	_main_box.visible = not story
	_story_box.visible = story
	_update_hint()
	(_story_first if story else _first).grab_focus()

func _unhandled_input(ev: InputEvent) -> void:
	if _story_box != null and _story_box.visible and ev.is_action_pressed("ui_cancel"):
		_page(false)
		get_viewport().set_input_as_handled()

# ---- the fast game ----

func _on_fast() -> void:
	HordeNet.leave()
	HordeGame.start(get_tree(), _fast_players)

func _cycle_fast() -> void:
	_fast_players = _fast_players % 2 + 1
	_update_fast()

func _on_fast_input(ev: InputEvent) -> void:
	if ev.is_action_pressed("ui_left") or ev.is_action_pressed("ui_right"):
		_cycle_fast()
		_fast_btn.accept_event()

func _cycle_pace() -> void:
	HordeGame.set_pace(not HordeGame.frenzy)
	_update_fast()

func _on_pace_input(ev: InputEvent) -> void:
	if ev.is_action_pressed("ui_left") or ev.is_action_pressed("ui_right"):
		_cycle_pace()
		_pace_btn.accept_event()

func _update_fast() -> void:
	_fast_btn.text = "◀ %s ▶" % ["One player", "Two players, split screen"][_fast_players - 1]
	var pace: Array = HordeGame.PACES[int(HordeGame.frenzy)]
	_pace_btn.text = "◀ %s ▶" % pace[0]
	_pace_btn.tooltip_text = pace[1]
	HordeInput.configure(_fast_players)
	var lines: Array[String] = []
	for i in _fast_players:
		lines.append("%s: %s" % [Players.NAMES[i], HordeInput.label(i)])
	if _fast_players == 1 and not Input.get_connected_joypads().is_empty():
		lines[0] += ", or the gamepad"
	_fast_note.text = "\n".join(lines)

func _on_fishing() -> void:
	HordeNet.leave()
	FishingDay.start(get_tree())

func _on_fast_lan() -> void:
	var lan := preload("res://scenes/ui/lan_lobby.gd").new()
	lan.fast = true
	add_child(lan)
	_aside(true)
	lan.closed.connect(func() -> void:
		_aside(false)
		_update_fast()
		_first.grab_focus())

# The menu out of the way of a page laid over it.
func _aside(away: bool) -> void:
	var alpha := 0.0 if away else 1.0
	_main_box.modulate.a = alpha
	_story_box.modulate.a = alpha
	_hint.modulate.a = alpha

func _label(parent: Node, text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 6)
	parent.add_child(l)
	return l

func _button(parent: Node, text: String, cb: Callable, size: int = 29) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.flat = true
	b.add_theme_font_size_override("font_size", size)
	Fonts.use_title(b)
	b.add_theme_color_override("font_color", PALE)
	b.add_theme_color_override("font_focus_color", GOLD)
	b.add_theme_color_override("font_hover_color", GOLD)
	b.focus_entered.connect(func() -> void: Audio.sfx("ui_move", Vector3.INF, -4.0, 0.0))
	b.pressed.connect(func() -> void:
		Audio.sfx("ui_accept", Vector3.INF, -2.0, 0.0)
		cb.call())
	parent.add_child(b)
	return b

# In the demo, what only the full game has is there to be seen, and doesn't open (Demo.SHUT).
func _shut(b: Button, what: String) -> void:
	if not Demo.shuts(what):
		return
	b.text += "  ·  in the full game"
	b.disabled = true
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_color_override("font_disabled_color", Color(PALE, 0.42))
	b.add_theme_font_size_override("font_size", 23)

func _cycle_keepers() -> void:
	_keepers = _keepers % Players.MAX + 1
	_update_keepers()

func _on_keepers_input(ev: InputEvent) -> void:
	if ev.is_action_pressed("ui_left"):
		_keepers = maxi(1, _keepers - 1)
		_update_keepers()
		_keepers_btn.accept_event()
	elif ev.is_action_pressed("ui_right"):
		_keepers = mini(Players.MAX, _keepers + 1)
		_update_keepers()
		_keepers_btn.accept_event()

func _update_keepers() -> void:
	# Spelled out: IM Fell's old-style "1" reads as a capital I.
	_keepers_btn.text = "Keepers:  ◀ %s ▶" % ["One", "Two", "Three"][_keepers - 1]
	Players.configure(_keepers)
	var lines: Array[String] = []
	for i in _keepers:
		lines.append("P%d %s (%s) — %s" % [i + 1, Players.NAMES[i], Players.PERK_SHORT[i], Players.device_label(i)])
	_device_label.text = "\n".join(lines)

# How hard the sea is, for a new run (a continued one keeps its own).
func _cycle_sea() -> void:
	Run.next_difficulty = (Run.next_difficulty + 1) % Difficulty.NAMES.size()
	_update_sea()

func _on_sea_input(ev: InputEvent) -> void:
	if ev.is_action_pressed("ui_left"):
		Run.next_difficulty = maxi(0, Run.next_difficulty - 1)
		_update_sea()
		_sea_btn.accept_event()
	elif ev.is_action_pressed("ui_right"):
		Run.next_difficulty = mini(Difficulty.NAMES.size() - 1, Run.next_difficulty + 1)
		_update_sea()
		_sea_btn.accept_event()

func _update_sea() -> void:
	_sea_btn.text = "◀ %s ▶" % Difficulty.NAMES[Run.next_difficulty]
	_sea_note.text = Difficulty.BLURBS[Run.next_difficulty].capitalize().left(1) + Difficulty.BLURBS[Run.next_difficulty].substr(1)

func _on_continue() -> void:
	start_requested.emit(true, _keepers)

func _on_new() -> void:
	SaveSys.clear_run()
	story_requested.emit(_keepers)

func _on_lan() -> void:
	var lan := preload("res://scenes/ui/lan_lobby.gd").new()
	add_child(lan)
	_aside(true)
	lan.closed.connect(func() -> void:
		_aside(false)
		_story_first.grab_focus())

func _on_logbook() -> void:
	var book := preload("res://scenes/ui/logbook.gd").new()
	add_child(book)
	book.closed.connect(func() -> void:
		_update_logbook()
		_first.grab_focus())

func _update_logbook() -> void:
	var fresh := Finds.fresh_count()
	_logbook_btn.text = Strings.t("title.logbook_new", [fresh]) if fresh > 0 else Strings.t("title.logbook")

func _on_how() -> void:
	var page := preload("res://scenes/ui/how_to_play.gd").new()
	add_child(page)
	page.closed.connect(func() -> void: _first.grab_focus())

func _on_settings() -> void:
	var menu := preload("res://scenes/ui/settings_menu.gd").new()
	add_child(menu)
	menu.closed.connect(func() -> void:
		_update_hint()
		_first.grab_focus())

# The keys named as they are now set (Settings).
func _update_hint() -> void:
	if _main_box != null and _main_box.visible:
		_hint.text = "Hold the Town:  WASD move · mouse aim · hold left button to fire · right button boathook · Space roll · B build · F bomb · Tab gun · Esc pause"
		return
	var k := func(a: String) -> String: return Settings.key_name(a)
	_hint.text = "%s%s%s%s move · mouse aim · %s attack · %s or 1-5 weapon · %s use · %s lamp · %s beam · middle mouse or %s %s turn the camera, wheel zoom · Esc pause" % [
		k.call("move_up"), k.call("move_left"), k.call("move_down"), k.call("move_right"),
		Settings._short(k.call("attack")), k.call("weapon_next"), k.call("interact"), k.call("operate"), k.call("beam_mode"), k.call("cam_left"), k.call("cam_right")]

func _on_credits() -> void:
	var c := preload("res://studio/credits.gd").open(self, "Sea They Are Angry", [
		"Fonts: IM FELL English by Igino Marini (SIL OFL 1.1) · Special Elite by Astigmatic (Apache 2.0)",
		"Music and most sounds synthesised in code",
		"The sea, the wind, the gulls, the bells and other sounds: public-domain and CC0 recordings (Wikimedia Commons, OpenGameArt)",
		"The credits' air is \"The Skye Boat Song\" (traditional)",
		"The stone, slate, timber and iron are made from ambientCG's surfaces (CC0), and the cloth from Poly Haven's scans (CC0)",
		"Some of the movement is adapted, with changes, from the Open Motion Project by ACCAD/The Ohio State University (CC BY 3.0, creativecommons.org/licenses/by/3.0)",
	], Fonts.title())
	c.add_to_group("hush")
	c.closed.connect(func() -> void: _first.grab_focus())

func _on_quit() -> void:
	get_tree().quit()
