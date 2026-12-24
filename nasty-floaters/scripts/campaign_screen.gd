class_name CampaignScreen
extends Control
## The campaign's home port: pick a mission, spend your gold on the ship, choose the difficulty.
## The second page lists custom missions (JSON files made by students) and explains what's wrong
## with any that don't work yet.

signal sail(path: String, with_story: bool)
signal read_story(path: String)
signal closed

const GOLD := Color("ffd23f")

var custom := false
var selected := 0

var _ui: MenuKit
var _files: Array[String] = []
var _loaded: Array = []          # what Mission.load_file said about each file
var _body: HBoxContainer


## Folders searched for custom missions: beside the game, and in the player's own data folder.
static func custom_dirs() -> Array[String]:
	return [OS.get_executable_path().get_base_dir().path_join("missions"), ProjectSettings.globalize_path("user://missions")]


static func custom_files() -> Array[String]:
	var out: Array[String] = []
	for d in custom_dirs():
		if DirAccess.dir_exists_absolute(d):
			for f in DirAccess.get_files_at(d):
				if f.to_lower().ends_with(".json"):
					out.append(d.path_join(f))
	return out


func _ready() -> void:
	_ui = MenuKit.new()
	_ui.backdrop(self)
	_refresh()


func _process(_delta: float) -> void:
	size = get_viewport_rect().size
	_ui.animate()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		closed.emit()


func open_at(path: String) -> void:
	custom = not path.begins_with("res://")
	_list_files()
	selected = maxi(0, _files.find(path))
	_refresh()


func _list_files() -> void:
	_files = custom_files() if custom else Profile.mission_files()
	_loaded = []
	for f in _files:
		_loaded.append(Mission.load_file(f))
	selected = clampi(selected, 0, maxi(0, _files.size() - 1))


func _refresh() -> void:
	_list_files()
	if _body:
		_body.queue_free()
	_body = HBoxContainer.new()
	_body.set_anchors_preset(Control.PRESET_FULL_RECT)
	_body.offset_left = 60
	_body.offset_right = -60
	_body.offset_top = 30
	_body.offset_bottom = -30
	_body.add_theme_constant_override("separation", 50)
	if Touch.on:
		var cut := Touch.insets(size)
		_body.offset_left = 20 + cut.x
		_body.offset_right = -20 - cut.y
		_body.offset_top = 14
		_body.offset_bottom = -12
		_body.add_theme_constant_override("separation", 24)
	add_child(_body)

	# --- Left: the missions ---
	var left := _column(620 if not Touch.on else 390)
	left.add_child(_ui.label("CUSTOM MISSIONS" if custom else "THE CAMPAIGN", 38, GOLD))
	var total := 0
	for f in _files:
		total += Profile.star_count(Profile.id_of(f))
	left.add_child(_ui.label("Made by you, or by someone sitting near you." if custom else "Four monsters, one very big hat.    Stars: %d / %d" % [total, _files.size() * 3], 17, Color("e8d8b0")))
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(list)
	left.add_child(scroll)
	for i in _files.size():
		list.add_child(_mission_row(i))
	if _files.is_empty():
		list.add_child(_ui.para("No custom missions yet.\n\nPress \"Open missions folder\" below. It has an example mission and a guide. Copy the example, change it in any text editor, then press \"Look again\".", 18))
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	left.add_child(foot)
	foot.add_child(_ui.button("Back" if Touch.on else "Back (ESC)", func(): closed.emit()))
	if not Touch.on:     # Android keeps an app's folders to itself, so there's nowhere to put them
		foot.add_child(_ui.button("The campaign" if custom else "Custom missions", func():
			custom = not custom
			selected = 0
			_refresh()))
	if custom:
		foot.add_child(_ui.button("Look again", _refresh))
		foot.add_child(_ui.button("Open missions folder", _open_folder))

	# --- Right: the chosen mission, then the shipyard ---
	var right := _column(0)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if Touch.on:
		# Too tall for a phone: make it scroll, and give thumbs a gap to scroll with.
		var roll := ScrollContainer.new()
		roll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		roll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		right.reparent(roll)
		_body.add_child(roll)
	if not _files.is_empty():
		_mission_details(right)
	if not custom:
		_shipyard(right)


func _column(width: int) -> VBoxContainer:
	var c := VBoxContainer.new()
	c.custom_minimum_size = Vector2(width, 0)
	c.add_theme_constant_override("separation", 10)
	_body.add_child(c)
	return c


func _playable(i: int) -> bool:
	return _loaded[i].errors.is_empty() and (custom or Profile.is_open(i, _files))


func _mission_row(i: int) -> Button:
	var open := custom or Profile.is_open(i, _files)
	var title: String = str(_loaded[i].spec.get("title", _files[i].get_file()))
	if title == "":
		title = _files[i].get_file()
	var text := "%d.  %s" % [i + 1, title] if open else "%d.  ? ? ?" % (i + 1)
	if not _loaded[i].errors.is_empty():
		text += "     (needs fixing)"
	var b := _ui.button(text, func():
		selected = i
		_refresh())
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.disabled = not open
	b.custom_minimum_size = Vector2(0, 56)
	if i == selected:
		b.add_theme_color_override("font_color", GOLD)
	if not custom and open:
		var got: Array = Profile.stars.get(Profile.id_of(_files[i]), [false, false, false])
		b.draw.connect(func():
			for s in 3:
				MenuKit.star(b, Vector2(b.size.x - 108 + s * 36, b.size.y * 0.5), 14.0, got[s]))
	return b


func _mission_details(col: VBoxContainer) -> void:
	var info: Dictionary = _loaded[selected]
	var m: Dictionary = info.spec
	col.add_child(_ui.label(str(m.get("title", _files[selected].get_file())).to_upper(), 30, Color.WHITE))
	if not info.errors.is_empty():
		col.add_child(_ui.label("This mission can't be played yet:", 18, Color("ffb0a0")))
		for e in info.errors.slice(0, 6):
			col.add_child(_ui.para("-  " + e, 17, Color("ffd8d0")))
		if info.errors.size() > 6:
			col.add_child(_ui.label("...and %d more." % (info.errors.size() - 6), 17, Color("ffd8d0")))
		return
	if m.get("story", "") != "":
		col.add_child(_ui.para(m.story, 18, Color("e8d8b0")))
	col.add_child(_ui.label("Goal:  " + Mission.goal_text(m), 20, GOLD))
	var probe := Mission.new(m, Profile.difficulty)
	var facts := "Time limit %s      Ships %d" % [_clock(probe.time_limit), probe.lives]
	var weather := Mission.weather_for(m)
	if weather != C.Weather.CLEAR:
		facts += "      " + C.WEATHER_NAMES[weather]
	if not custom:
		facts += "      Reward %d gold" % int(Mission._num(m, "reward", 0) * C.DIFF_REWARD[Profile.difficulty])
	col.add_child(_ui.label(facts, 16))
	col.add_child(_ui.label("Stars:  win   -   don't lose a ship   -   finish within %s" % _clock(probe.par_time()), 15, Color(1, 1, 1, 0.7)))
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 10)
	row.add_theme_constant_override("v_separation", 8)
	col.add_child(row)
	var has_story: bool = m.has("cutscene") and not m.cutscene.is_empty()
	var go := _ui.button("SET SAIL", func(): sail.emit(_files[selected], true))
	go.custom_minimum_size = Vector2(230, 58)
	go.add_theme_font_size_override("font_size", 26)
	go.add_theme_color_override("font_color", GOLD)
	go.disabled = not _playable(selected)
	row.add_child(go)
	if has_story:
		row.add_child(_ui.button("Skip the story", func(): sail.emit(_files[selected], false)))
		row.add_child(_ui.button("Just read the story", func(): read_story.emit(_files[selected])))
	var diff := _ui.button("Difficulty: " + C.DIFF_NAMES[Profile.difficulty], func():
		Profile.difficulty = (Profile.difficulty + 1) % 3
		Profile.save()
		_refresh())
	row.add_child(diff)
	go.grab_focus.call_deferred()


func _shipyard(col: VBoxContainer) -> void:
	col.add_child(_ui.spacer(6))
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 24)
	col.add_child(head)
	head.add_child(_ui.label("SHIPYARD", 24, Color("e8d8b0")))
	head.add_child(_ui.label("%d gold" % Profile.gold, 24, GOLD))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	col.add_child(grid)
	for i in 4:
		var lv: int = Profile.up[i]
		var maxed := lv >= C.UPGRADE_MAX
		var b := _shop_button(C.UP_NAMES[i], C.UP_DESC[i], "MAX" if maxed else "%d gold" % C.UPGRADE_COST[lv],
			not maxed and Profile.gold >= C.UPGRADE_COST[lv], func(): return Profile.buy_upgrade(i))
		b.draw.connect(func():
			for k in C.UPGRADE_MAX:
				b.draw_rect(Rect2(b.size.x - 82 + k * 22, 14, 17, 10), Color("9fffb0") if k < lv else Color(1, 1, 1, 0.18)))
		grid.add_child(b)
	var about := {C.Pick.CHAIN: "Slows ships and monsters", C.Pick.GRAPE: "Short range, lots of balls", C.Pick.FIRE: "Sets ships alight"}
	for kind in C.LOCKER:
		var owned: bool = kind in Profile.lockers
		var status := ("LOADED" if Profile.ammo == kind else "Owned: press to load") if owned else "%d gold" % C.LOCKER[kind]
		grid.add_child(_shop_button(C.PICK_NAMES[kind], about[kind], status, owned or Profile.gold >= C.LOCKER[kind], func(): return Profile.use_locker(kind)))
	var fresh := _ui.button("Start the campaign again", func(): pass)
	fresh.custom_minimum_size = Vector2(0, 40)
	fresh.pressed.connect(func():
		if fresh.has_meta("sure"):
			Profile.reset()
			selected = 0
			_refresh()
		else:
			fresh.set_meta("sure", true)
			fresh.text = "Lose all your gold and stars?  Press again")
	grid.add_child(fresh)


func _shop_button(title: String, what: String, price: String, can: bool, buy: Callable) -> Button:
	var b := _ui.button("%s\n%s\n%s" % [title, what, price], func(): pass)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", 16)
	b.custom_minimum_size = Vector2(0, 78)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.disabled = not can
	b.mouse_filter = Control.MOUSE_FILTER_PASS     # so a thumb on a button can still scroll
	b.pressed.connect(func():
		if buy.call():
			Sfx.play("upgrade")
			_refresh())
	return b


## Opens the player's missions folder, putting the example and the guide in it the first time.
func _open_folder() -> void:
	var dir := ProjectSettings.globalize_path("user://missions")
	DirAccess.make_dir_recursive_absolute(dir)
	for f in ["example_mission.json", "MISSION_GUIDE.txt"]:
		var to := dir.path_join(f)
		if not FileAccess.file_exists(to):
			var out := FileAccess.open(to, FileAccess.WRITE)
			if out:
				out.store_string(FileAccess.get_file_as_string("res://custom_missions/" + f))
	OS.shell_open(dir)
	_refresh()


static func _clock(seconds: float) -> String:
	return "%d:%02d" % [int(seconds) / 60, int(seconds) % 60]
