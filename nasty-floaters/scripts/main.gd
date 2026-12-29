extends Node
## Switches between the menu and a game, sets up controls, and handles command-line options
## used for testing:
##   --host [--bots=N] [--spectate] [--autostart[=SECONDS]] [--minutes=M] [--mode=0..4] [--humanboss]
##   --join=IP [--randominput]
##   --solo [--bots=N]   a battle against bots with no network
##   --mission=N or --mission=FILE.json  [--story] [--autopilot]   --campaign[=custom]   --options
##   --text=0..2  --colorblind  --report (opens the scores, or the battle report at the end)
##   --weather=clear|fog|storm|random  --skill=0..2
##   --touch  the phone version, on a PC (the mouse is a finger)
##   --name=NAME  --quit-after=SECONDS  --log  --shot=FILE.png --shot-at=S[,S...]
##   --fullscreen / --windowed  --festive / --nofestive  --notips  --nohud (clean screenshots)  --overview (projector host starts on the whole map)  --zoom=Z

var menu: Menu
var game: Game
var screen: Control          # the campaign, options or pop-up book, whichever is showing
var _mission_path := ""
var _me := ["Tester", 0]     # name and colour from the menu
var _args := {}
var _log_t := 0.0
var _quit_after := -1.0
var _pending_join := false
var _shot_t := 0.0


func _ready() -> void:
	_args = _parse_args()
	Touch.setup(_args)
	_setup_input()
	Settings.load_all()
	Profile.load_all()
	Guide.load_saved()
	if _args.has("notips"):
		Guide.on = false
	Screen.apply_saved(_args)
	if _args.has("text"):
		Settings.text_size = clampi(int(_args.text), 0, 2)
	if _args.has("colorblind"):
		Settings.colorblind = true
	if _args.has("festive"):
		Festive.force(true)
	elif _args.has("nofestive"):
		Festive.force(false)
	Music.refresh_festive()
	_quit_after = float(_args.get("quit-after", "-1"))
	Net.welcomed.connect(_on_welcomed)
	Net.rejected.connect(_on_rejected)
	Net.host_lost.connect(_on_rejected)
	if _args.has("mission"):
		var m: String = _args.mission
		if m.is_valid_int():
			m = Profile.mission_files()[clampi(int(m) - 1, 0, Profile.mission_files().size() - 1)]
		_sail(m, _args.has("story"))
	elif _args.has("campaign"):
		if _args.campaign == "custom":
			_mission_path = CampaignScreen.custom_files()[0] if not CampaignScreen.custom_files().is_empty() else "none"
		_show_campaign()
	elif _args.has("options"):
		_show_options()
	elif _args.has("host") or _args.has("solo"):
		var err := Net.host(_args.get("name", "Host")) if _args.has("host") else ""
		if err != "":
			push_error(err)
			get_tree().quit(1)
			return
		_start_host(_args.get("name", "Host"), 0, _args.has("spectate"), int(_args.get("bots", "0")), int(_args.get("minutes", "8")),
			int(_args.get("mode", "0")), not _args.has("humanboss"), int(_args.get("skill", "1")),
			maxi(0, ["clear", "fog", "storm", "random"].find(_args.get("weather", "clear"))))
		game.solo = _args.has("solo")
		game.random_input = _args.has("randominput")
		if _args.has("autostart"):
			# --autostart starts now; --autostart=S waits S seconds so test clients can join first.
			var wait := float(_args.autostart) if _args.autostart != "1" else 0.0
			if wait <= 0.0:
				game.sim.start_countdown()
			else:
				get_tree().create_timer(wait).timeout.connect(func():
					if game and game.sim:
						game.sim.start_countdown())
	elif _args.has("join"):
		_pending_join = true
		Net.join(_args.join, _args.get("name", "Tester"), int(_args.get("team", "-1")))
	else:
		_show_menu("")


## F11 or Alt+Enter: fullscreen on/off, on the menu or in a game.
func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_F11 or (event.physical_keycode == KEY_ENTER and event.alt_pressed):
			Screen.toggle()
			get_viewport().set_input_as_handled()


func _parse_args() -> Dictionary:
	var out := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			out[kv[0]] = kv[1] if kv.size() > 1 else "1"
	return out


func _process(delta: float) -> void:
	if _args.has("shot"):
		# --shot-at takes one time or several ("10,20,30"); several shots get -1, -2... names.
		var times: PackedStringArray = str(_args.get("shot-at", "8")).split(",")
		_shot_t += delta
		for i in times.size():
			var at := float(times[i])
			if _shot_t >= at and _shot_t - delta < at:
				var path: String = _args.shot
				if times.size() > 1:
					path = path.get_basename() + "-%d.png" % (i + 1)
				get_viewport().get_texture().get_image().save_png(path)
				print("saved ", path)
	if _quit_after > 0.0:
		_quit_after -= delta
		if _quit_after <= 0.0:
			_log_state("final")
			get_tree().quit()
	if _args.has("log"):
		_log_t -= delta
		if _log_t <= 0.0:
			_log_t = 5.0
			_log_state("tick")


func _log_state(tag: String) -> void:
	if game == null:
		print("[%s] no game (net mode %d)" % [tag, Net.mode])
		return
	var v := game.view
	var alive := 0
	for s in v.ships.values():
		if s.has_data and s.alive():
			alive += 1
	var line := "[%s] %s ships=%d alive=%d pickups=%d mines=%d balls=%d state=%d fps=%d" % [
		tag, "HOST" if game.is_host else "CLIENT", v.ships.size(), alive, v.pickups.size(), v.mines.size(), v.balls.size(), v.state, Engine.get_frames_per_second()]
	if game.is_host:
		var gold := 0
		var kills := 0
		var dels := 0
		var captains := 0      # people at the helm of their own ship right now
		for s in game.sim.ships.values():
			gold += s.worth()
			kills += s.kills
			dels += s.deliveries
			captains += 1 if s.peer > 0 and s.bot == null else 0
		line += " peers=%d captains=%d worth=%d sinks=%d deliveries=%d t=%.1f" % [multiplayer.get_peers().size(), captains, gold, kills, dels, game.sim.time]
	else:
		var me := v.me()
		line += " me=%d has_data=%s" % [v.my_id, me != null and me.has_data]
		if me and me.has_data:
			line += " pos=(%d,%d) hp=%d" % [me.pos.x, me.pos.y, me.f[View.S_HP]]
	print(line)


# =============================================================================================

func _show_menu(message: String) -> void:
	if _args.has("log") and message != "":
		print("back to menu: ", message)
	if game:
		game.queue_free()
		game = null
	_close_screen()
	Net.leave()
	Music.set_mode(false)
	_menu_size(true)
	menu = PhoneMenu.new() if Touch.on else Menu.new()
	add_child(menu)
	menu.status(message)
	menu.host_requested.connect(_on_host_requested)
	menu.join_requested.connect(_on_join_requested)
	menu.campaign_requested.connect(func(player_name, team):
		_me = [player_name, team]
		_show_campaign())
	menu.options_requested.connect(_show_options)


## Phones: menus are drawn bigger, but the game itself shows as much sea as it does on a PC.
func _menu_size(on: bool) -> void:
	if Touch.on:
		get_window().content_scale_factor = Touch.MENU_SCALE if on else 1.0


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:      # Android's Back button or swipe
		if game:
			game.go_back()
		elif screen:
			if screen is PopupBook:
				screen.finished.emit()
			else:
				screen.closed.emit()
		elif menu and not menu.go_back():
			get_tree().quit()


# --- Single player -----------------------------------------------------------------------------

func _close_screen() -> void:
	if screen:
		screen.queue_free()
		screen = null


## Clears whatever is up (menu, game or screen) and shows one full-window screen.
func _open(s: Control) -> void:
	_close_screen()
	if menu:
		menu.queue_free()
		menu = null
	if game:
		game.queue_free()
		game = null
	screen = s
	_menu_size(s != null)
	if s:
		add_child(s)


func _show_options() -> void:
	var o := OptionsScreen.new()
	o.closed.connect(_show_menu.bind(""))
	_open(o)


func _show_campaign() -> void:
	Music.set_mode(false)
	var c := CampaignScreen.new()
	_open(c)
	if _mission_path != "":
		c.open_at(_mission_path)
	c.closed.connect(_show_menu.bind(""))
	c.sail.connect(_sail)
	c.read_story.connect(func(path):
		_mission_path = path
		var m: Dictionary = Mission.load_file(path).spec
		_read(m, "cutscene", func():
			if m.has("ending") and Profile.star_count(Profile.id_of(path)) > 0:
				_read(m, "ending", _show_campaign)
			else:
				_show_campaign()))


## Opens the pop-up book at a mission's cutscene or ending, then carries on.
func _read(m: Dictionary, part: String, then: Callable) -> void:
	var pages: Array = m.get(part, [])
	if pages.is_empty():
		then.call()
		return
	Music.set_mode(false)
	var book := PopupBook.new()
	book.title = m.title
	book.pages = pages
	book.auto = _args.has("autopilot")
	book.finished.connect(then, CONNECT_ONE_SHOT)
	_open(book)


## The file is read again every time, so a student can edit a mission and press R to try it.
func _sail(path: String, with_story: bool) -> void:
	_mission_path = path
	var loaded := Mission.load_file(path)
	if not loaded.errors.is_empty():
		_show_campaign()     # which lists what's wrong with it
		return
	if with_story:
		_read(loaded.spec, "cutscene", _start_mission.bind(loaded.spec))
	else:
		_start_mission(loaded.spec)


func _start_mission(spec: Dictionary) -> void:
	var g := Game.new()
	g.autopilot = _args.has("autopilot")
	_open(null)
	game = g
	add_child(game)
	game.quit_to_menu.connect(_show_menu)
	game.mission_over.connect(_on_mission_over.bind(spec))
	game.start_mission(spec, Profile.id_of(_mission_path) if _mission_path.begins_with("res://") else "", _me[0], _me[1])
	_apply_view_args()


func _on_mission_over(choice: String, spec: Dictionary) -> void:
	match choice:
		"retry":
			_sail(_mission_path, false)
		"continue":
			# A win: the ending if there is one, then home with the next mission picked out.
			var files := Profile.mission_files()
			var i := files.find(_mission_path)
			if i >= 0 and i + 1 < files.size():
				_mission_path = files[i + 1]
			_read(spec, "ending", _show_campaign)
		_:
			_show_campaign()


func _on_host_requested(player_name: String, team: int, spectate: bool, bots: int, minutes: int, mode: int, boss_ai: bool, skill: int, weather: int, solo: bool) -> void:
	var err := "" if solo else Net.host(player_name)
	if err != "":
		menu.status(err)
		return
	_start_host(player_name, team, spectate, bots, minutes, mode, boss_ai, skill, weather)
	game.solo = solo
	if solo:
		game.sim.start_countdown()


func _start_host(player_name: String, team: int, spectate: bool, bots: int, minutes: int, mode := 0, boss_ai := true, skill := C.Skill.NORMAL, weather := C.Weather.CLEAR) -> void:
	if menu:
		menu.queue_free()
		menu = null
	_menu_size(false)
	game = Game.new()
	add_child(game)
	game.quit_to_menu.connect(_show_menu)
	game.start_host(player_name, team, spectate, bots, minutes, randi(), mode, boss_ai, skill, weather)
	_apply_view_args()


func _apply_view_args() -> void:
	if _args.has("nohud"):
		game.hud.get_parent().visible = false
	if _args.has("report"):
		game.hud.show_scores = true
	if _args.has("overview"):
		game.overview = true
	if _args.has("zoom"):
		game._zoom = float(_args.zoom)


func _on_join_requested(ip: String, player_name: String, team: int) -> void:
	var err := Net.join(ip, player_name, team)
	if err != "":
		menu.status(err)
	else:
		menu.status("Connecting to %s..." % ip)


func _on_welcomed(you_id: int, state: Dictionary) -> void:
	if game:
		if game.is_host:
			return
		if game.view.map.map_seed == state.seed:
			game.back_in(you_id, state)     # we dropped out and got back in: it's the same sea
			return
		game.queue_free()                   # the host has started a different game since
		game = null
	if menu:
		menu.queue_free()
		menu = null
	_menu_size(false)
	game = Game.new()
	add_child(game)
	game.random_input = _args.has("randominput")
	game.quit_to_menu.connect(_show_menu)
	game.start_client(you_id, state)
	_apply_view_args()


func _on_rejected(reason: String) -> void:
	if _pending_join and menu == null and game == null:
		print("Rejected: ", reason)
		get_tree().quit(2)
		return
	if game:
		_show_menu(reason)
	elif menu:
		menu.status(reason)


# =============================================================================================

## The game's action keys live in Settings, as players can change them. These are the rest.
static func _setup_input() -> void:
	Settings.apply_keys()
	var binds := {
		"zoom_in": [KEY_PAGEUP],
		"zoom_out": [KEY_PAGEDOWN],
	}
	for action in binds:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.25)
		for k in binds[action]:
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(action, e)
	if not Touch.on:     # a tap also counts as a click, and tapping the map shouldn't fire the guns
		_mouse("fire_port", MOUSE_BUTTON_LEFT)
		_mouse("fire_starboard", MOUSE_BUTTON_RIGHT)
	_mouse("zoom_in", MOUSE_BUTTON_WHEEL_UP)
	_mouse("zoom_out", MOUSE_BUTTON_WHEEL_DOWN)
	# Gamepad: left stick steers, A/B sails, bumpers or triggers fire, X drops a keg.
	_pad_axis("steer_left", JOY_AXIS_LEFT_X, -1.0)
	_pad_axis("steer_right", JOY_AXIS_LEFT_X, 1.0)
	_pad_button("sail_up", JOY_BUTTON_A)
	_pad_button("sail_up", JOY_BUTTON_DPAD_UP)
	_pad_button("sail_down", JOY_BUTTON_B)
	_pad_button("sail_down", JOY_BUTTON_DPAD_DOWN)
	_pad_button("fire_port", JOY_BUTTON_LEFT_SHOULDER)
	_pad_axis("fire_port", JOY_AXIS_TRIGGER_LEFT, 1.0)
	_pad_axis("fire_starboard", JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_pad_button("fire_starboard", JOY_BUTTON_RIGHT_SHOULDER)
	_pad_button("drop_mine", JOY_BUTTON_X)
	_pad_button("scores", JOY_BUTTON_BACK)


static func _mouse(action: String, button: MouseButton) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	InputMap.action_add_event(action, e)


static func _pad_axis(action: String, axis: JoyAxis, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	InputMap.action_add_event(action, e)


static func _pad_button(action: String, button: JoyButton) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	InputMap.action_add_event(action, e)
