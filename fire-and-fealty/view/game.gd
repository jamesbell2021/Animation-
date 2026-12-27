class_name Game
extends Control
## Runs a battle: takes the player's clicks to the rules, hands what happened to Playback, and
## gives the computer its turn. The 3D picture is drawn small in its own viewport and blown up
## on this control by screen.gdshader; the interface is drawn over it at full sharpness.

enum { TITLE, READY, BUSY, OVER }

const SAVE := "user://battle.json"
# How many of the window's pixels one of the picture's may cover, side to side, when the game chooses for itself. A half
# makes the steadiest picture of all: four of its pixels to each of the window's. Past one, screen.gdshader blends the
# picture up to size, so a slow machine gets a slightly softer game and never a blocky one.
const PIXELS := [0.5, 1.0, 1.25, 1.5, 2.0, 2.5, 3.0]
const FEWEST_LINES := 470.0      # any fewer and the figures lose their faces, which is worse than losing some speed
const EASE := 0.72               # how much less to draw each time the machine can't keep up: one step along PIXELS
const HINTS := ["Short bows: pick up an archer, then choose a target.", "Crossbows, guns and engines: pick a figure, then a target.",
	"Movement: pick up a figure, then choose where to put it down.", "Short bows again: archers get a second shot.", "Hand to hand: pick a figure, then the neighbour to attack."]

var view := SubViewport.new()
var rig := CameraRig.new()
var table := Table.new()
var playback := Playback.new()
var hud := Hud.new()
var menus := Menus.new()

var battle: Battle
var captain: Captain
var players := {"red": "human", "blue": "computer"}
var state := TITLE

var selected: Unit
var choice := ""                 # what the figure in hand is about to do
var targets := {}                # hex -> what the rules would do there
var hover := -1                  # hex under the pointer
var hover_unit: Unit

var _screen := ColorRect.new()
var _actors: Array[Unit] = []
var _pointer := Vector2(-1, -1)
var _drag := 0                   # 1 sliding, 2 walking round the table
var _drag_far := 0.0
var _touches := {}
var _by_touch := false
var _armed := -1                 # hex tapped once and waiting to be confirmed
var _pad := false
var _pad_at := Vector2.ZERO
var _title_battle: Battle
var _laying := false
var _picture := Vector2(640, 360)   # how much of the 3D view the window shows, in its own pixels
var _pixel := 1.0                # which of PIXELS is in use
# The most pixels the picture may have. A slow machine is allowed fewer: see _watch_speed.
var _allowance := 1.6e6 if OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios") else 8.4e6
var _watched := 0.0
var _frames := 0
var _late := 0
var _run := 0                    # goes up when a battle is abandoned, so old coroutines stop


func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	theme = Look.theme()
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.055, 0.04, 0.045)
	view.add_child(env)
	view.add_child(rig)
	view.add_child(table)
	_screen.set_anchors_preset(PRESET_FULL_RECT)
	_screen.mouse_filter = MOUSE_FILTER_IGNORE
	var paint := ShaderMaterial.new()
	paint.shader = load("res://shaders/screen.gdshader")
	paint.set_shader_parameter("view", view.get_texture())
	paint.set_shader_parameter("view_smooth", view.get_texture())
	_screen.material = paint
	add_child(_screen)
	add_child(hud)
	add_child(menus)
	playback.table = table
	playback.rig = rig
	playback.tray = hud.tray
	add_child(playback)
	hud.project = _to_screen
	menus.version = "version " + str(ProjectSettings.get_setting("application/config/version"))
	_wire()
	Settings.changed.connect(_apply_settings)
	resized.connect(_apply_settings)
	_apply_settings()
	hud.visible = false
	if not _start_from_command_line():
		go_to_title()


func _wire() -> void:
	playback.dice_wanted.connect(func(r: Dictionary, _t: float) -> void: hud.show_roll(r))
	playback.dice_done.connect(hud.roll_landed)
	playback.banner.connect(hud.show_banner)
	hud.end_step.connect(end_step)
	hud.next_figure.connect(next_figure)
	hud.undo.connect(take_back)
	hud.toggle_flame.connect(toggle_flame)
	hud.raise_ladder.connect(use_ladder)
	hud.push_ladder.connect(use_ladder)
	hud.cycle_roofs.connect(cycle_roofs)
	hud.fit_view.connect(rig.fit)
	hud.open_menu.connect(menus.show_page.bind("pause"))
	hud.open_playsheet.connect(menus.show_page.bind("playsheet"))
	menus.preview.connect(_preview)
	menus.start.connect(start_battle)
	menus.resume_saved.connect(carry_on)
	menus.restart.connect(func() -> void: start_battle(battle.scenario_id, players))
	menus.quit_to_title.connect(go_to_title)
	menus.toggle_log.connect(func() -> void: hud.toggle_log(battle))


## For tests and trailers: --battle=siege --seed=4 --players=cc
func _start_from_command_line() -> bool:
	var want := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			want[a.get_slice("=", 0).substr(2)] = a.get_slice("=", 1)
	if not GameData.scenarios.has(want.get("battle", "")):
		return false
	var who: String = want.get("players", "hc")
	start_battle(want.battle, {"red": "human" if who[0] == "h" else "computer", "blue": "human" if who[1] == "h" else "computer"}, int(want.get("seed", "0")))
	return true


## The smallest pixels that keep the picture within `most` of them.
func _finest(glass: Vector2, most: float) -> float:
	var best: float = PIXELS[0]
	for p: float in PIXELS:
		if p > 1.0 and minf(glass.x, glass.y) / p < FEWEST_LINES:
			break
		best = p
		if glass.x * glass.y / (p * p) <= most:
			break
	return best


## The picture as it is after the machine has been too slow for it this many times. For the tests.
func ease_off(times: int) -> void:
	_allowance = float(get_window().size.x * get_window().size.y) * pow(EASE, times)
	_apply_settings()


func _apply_settings() -> void:
	# Every pixel of the picture covers a whole number of the window's, the same number for all of them. If some
	# were two wide and some three, fine patterns would crawl whenever the camera moved. So the setting is the
	# fewest lines wanted, counted along the short side, and the window decides exactly how many there are.
	var glass := Vector2(get_window().size).max(Vector2(64, 64))
	var short := minf(glass.x, glass.y)
	var lines: int = Settings.read("lines")
	_pixel = maxf(1.0, floorf(short / lines)) if lines > 0 else _finest(glass, 1.5e7 if lines == Settings.FINEST else _allowance)
	_picture = glass / _pixel
	view.size = Vector2i(_picture.ceil())
	rig.viewport_aspect = _picture.x / _picture.y
	var smooth: bool = Settings.read("smooth")
	RenderingServer.global_shader_parameter_set("smooth_picture", smooth)
	RenderingServer.global_shader_parameter_set("calm", maxf(0.0, -log(_pixel) / log(2.0) * 0.9))
	# At twice the size as well: leave it out there and swords and wall tops sparkle eight times as much (tests/flicker).
	view.msaa_3d = Viewport.MSAA_4X if smooth else Viewport.MSAA_DISABLED
	hud.sharpen(smooth)
	# Without the wobble, corners land on a grid far finer than a pixel.
	RenderingServer.global_shader_parameter_set("snap_res", Vector2(view.size) * (1.0 if Settings.read("wobble") else 256.0))
	var paint: ShaderMaterial = _screen.material
	paint.set_shader_parameter("res", _picture)
	paint.set_shader_parameter("finer", _pixel < 1.0)
	# Lines the player asked for by number are left as hard squares: that is the look they are after.
	paint.set_shader_parameter("soft", lines <= 0 and _pixel > 1.0)
	paint.set_shader_parameter("dither", 1.0 if Settings.read("dither") else 0.0)
	paint.set_shader_parameter("scanlines", 1.0 if Settings.read("scanlines") else 0.0)
	paint.set_shader_parameter("tv_lines", glass.y / (_pixel if _pixel >= 2.0 else maxf(2.0, floorf(short / 240.0))))
	for m: ShaderMaterial in [BoardBuilder.material(), BoardBuilder.ghost_material(), BoardBuilder.water_material()]:
		m.set_shader_parameter("warp", 0.75 if Settings.read("warp") else 0.0)
	# On a phone everything on screen has to be bigger to be read and pressed, and a tall window
	# would otherwise shrink the lot to fit its width.
	var window := get_window()
	var factor := 1.0
	if window.size.y > window.size.x:
		factor = clampf(1.7 * window.size.y / window.size.x / 2.0, 1.0, 1.75)
	elif DisplayServer.is_touchscreen_available() and window.size.y < 900 * DisplayServer.screen_get_scale():
		factor = 1.25
	if not is_equal_approx(window.content_scale_factor, factor):
		window.content_scale_factor = factor


# ---------------------------------------------------------------- title

func go_to_title() -> void:
	_run += 1
	state = TITLE
	battle = null
	captain = null
	hud.visible = false
	hud.labels = []
	drop()
	menus.in_battle = false
	menus.has_save = FileAccess.file_exists(SAVE)
	menus.show_page("title")
	Sound.music("title")
	_preview("siege")


## The board behind the menu, set out and waiting.
func _preview(id: String) -> void:
	if _title_battle and _title_battle.scenario_id == id and table.battle == _title_battle:
		return
	_title_battle = Battle.new(id, 7).deploy()
	table.roofs_mode = Table.Roofs.AUTO
	rig.fit()
	await table.lay(_title_battle)


# ---------------------------------------------------------------- starting and stopping

func start_battle(id: String, who: Dictionary, seed_value := 0) -> void:
	_begin(Battle.new(id, seed_value if seed_value else randi()).deploy(), who)


func carry_on() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	var b: Battle = null
	if data is Dictionary and data.has("battle"):
		b = Battle.from_dict(GameData._whole_numbers(data.battle))
	if not b:
		DirAccess.remove_absolute(SAVE)
		menus.has_save = false
		menus.show_page("title")
		return
	_begin(b, data.players)


func _begin(b: Battle, who: Dictionary) -> void:
	_run += 1
	var run := _run
	battle = b
	captain = Captain.new(b)
	players = who
	state = BUSY
	menus.in_battle = true
	menus.show_page("")
	drop()
	hud.visible = false
	hud.show_actions(false)
	hud.hint("")
	Sound.music(b.board.id)
	Sound.play("setup")
	rig.fit()
	rig.distance *= 1.25
	rig.snap()
	rig.distance /= 1.25
	await table.lay(b)
	if run != _run:
		return
	b.events.clear()
	hud.visible = true
	hud.show_state(b, players[b.side] == "computer")
	hud.show_banner(b.scenario.title, "")
	await get_tree().create_timer(1.1).timeout
	if run == _run:
		rig.lean_in(_muster("red" if players.red == "human" or players.blue == "computer" else "blue"))
		_next()


## The middle of one side's figures.
func _muster(who: String) -> Vector3:
	var sum := Vector3.ZERO
	var n := 0
	for u in battle.units:
		if u.side == who and u.alive:
			sum += table.at(u.hex)
			n += 1
	return (sum / maxi(n, 1)).lerp(Vector3(18.7, 0, 13), 0.3)


func save() -> void:
	if not battle:
		return
	if battle.over:
		DirAccess.remove_absolute(SAVE)
		return
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"battle": battle.to_dict(), "players": players}))


# ---------------------------------------------------------------- the turn

func is_human() -> bool:
	return battle != null and players[battle.side] == "human"


## Show what just happened, then find out who does something next.
func _after() -> void:
	var run := _run
	drop()
	state = BUSY
	_actors.clear()
	_refresh()
	hud.show_state(battle, not is_human())
	var happened := battle.events
	battle.events = []
	await playback.play(happened)
	if run != _run:
		return
	hud.clear_dice()
	table.open_buildings.clear()
	save()
	_next()


func _next() -> void:
	if battle.over:
		_finish()
		return
	hud.show_state(battle, not is_human())
	if not is_human():
		_computer_turn()
		return
	if battle.phase == Battle.RECOVER or (Settings.read("auto_end") and not battle.step_has_options()):
		battle.next_phase()
		_after()
		return
	state = READY
	_find_actors()
	_refresh()


func _computer_turn() -> void:
	var run := _run
	state = BUSY
	_actors.clear()
	_refresh()
	while run == _run and not battle.over and not is_human():
		# Think a few milliseconds at a time so the table keeps moving.
		while not captain.act(9000):
			await get_tree().process_frame
			if run != _run:
				return
		hud.show_state(battle, not is_human())
		hud.hint(_hint())
		if not battle.events.is_empty():
			var happened := battle.events
			battle.events = []
			await playback.play(happened)
			if run != _run:
				return
			hud.clear_dice()
			table.open_buildings.clear()
			await playback.pause(0.12)
	if run != _run:
		return
	save()
	_next()


func _finish() -> void:
	state = OVER
	save()
	drop()
	_refresh()
	hud.show_actions(false)
	hud.hint("")
	Sound.music("")
	# A trumpet for the winner, unless the winner is the computer and the loser is sitting here.
	var beaten: bool = players.values().has("human") and players.get(battle.winner, "") == "computer"
	Sound.play("victory" if battle.winner and not beaten else "defeat")
	rig.fit()
	if battle.winner:
		table.effects.confetti(Vector3(18, 6, 13), Look.side(battle.winner))
	var run := _run
	await get_tree().create_timer(2.0).timeout
	if run == _run and menus.page == "":
		menus.show_result(battle, players)


# ---------------------------------------------------------------- choosing

func _find_actors() -> void:
	_actors.clear()
	for u in battle.units:
		if _has_choice(u):
			_actors.append(u)


func _has_choice(u: Unit) -> bool:
	match battle.can_act(u):
		"move", "batter":
			return true
		"fire":
			return not battle.engine_targets(u).is_empty() if u.engine else not battle.fire_targets(u).is_empty() or not battle.flame_targets(u).is_empty()
		"melee":
			return battle.can_push(u) or not battle.melee_targets(u).is_empty()
	return false


func pick_up(u: Unit, flame := false) -> void:
	drop()
	selected = u
	table.figures[u.id].set_held(true)
	Sound.play("pickup")
	choice = battle.can_act(u)
	var list: Array[Dictionary] = []
	match choice:
		"move":
			targets = battle.reachable(u)
		"fire":
			if u.engine:
				list = battle.engine_targets(u)
				choice = "engine"
			else:
				list = battle.fire_targets(u)
				if flame or list.is_empty():
					list = battle.flame_targets(u)
					choice = "flame"
		"melee":
			list = battle.melee_targets(u)
		"batter":
			list = battle.batter_targets(u)
	for t in list:
		targets[t.hex] = t
	_open_roofs()
	_refresh()


func drop() -> void:
	if selected and table.figures.has(selected.id):
		table.figures[selected.id].set_held(false)
	selected = null
	choice = ""
	targets = {}
	_armed = -1
	_open_roofs()


func _open_roofs() -> void:
	if not table.battle or state == BUSY:
		return
	table.open_buildings.clear()
	var look_in: Array = [hover]
	if selected:
		look_in.append(selected.hex)
		if choice != "flame":
			look_in.append_array(targets.keys())
	for h: int in look_in:
		var i := table.building_at(h)
		if i >= 0:
			table.open_buildings[i] = true


func act_on(h: int) -> void:
	if state != READY or not targets.has(h):
		return
	var u := selected
	var t: Dictionary = targets[h]
	match choice:
		"move": battle.move_unit(u, t)
		"fire": battle.fire_at(u, t)
		"flame": battle.loose_flame(u, t)
		"engine": battle.fire_engine(u, t)
		"melee": battle.fight(u, t)
		"batter": battle.batter(u, t)
	_after()


func end_step() -> void:
	if state == READY:
		battle.next_phase()
		_after()


func next_figure() -> void:
	if state != READY or _actors.is_empty():
		return
	var i := _actors.find(selected)
	var u := _actors[(i + 1) % _actors.size()]
	pick_up(u)
	if not rig.sees(table.at(u.hex)):
		rig.look(table.at(u.hex))
	_pad_at = battle.board.centre(u.hex)


func take_back() -> void:
	if state != READY or not battle.can_undo():
		return
	var u := battle.undo_move()
	battle.events.clear()
	drop()
	table.sync()
	Sound.play("putdown")
	save()
	_find_actors()
	pick_up(u)


func toggle_flame() -> void:
	if state == READY and selected and choice in ["fire", "flame"] and not battle.flame_targets(selected).is_empty():
		pick_up(selected, choice == "fire")


func use_ladder() -> void:
	if state != READY or not selected:
		return
	if battle.can_raise(selected):
		battle.raise_ladder(selected)
	elif battle.can_push(selected):
		battle.push_ladder(selected)
	else:
		return
	_after()


func cycle_roofs() -> void:
	table.roofs_mode = ((table.roofs_mode + 1) % 3) as Table.Roofs
	hud.offer("roofs", true, ["Roofs: auto", "Roofs: off", "Roofs: on"][table.roofs_mode])


# ---------------------------------------------------------------- showing the choices

## Redraw every marker, label, button and hint from what is selected and pointed at.
func _refresh() -> void:
	if not battle:
		return
	var ready_now := state == READY
	var marks := []
	var aims := []
	var labels: Array[Dictionary] = []
	if ready_now:
		for u in _actors:
			if u != selected:
				marks.append({"hex": u.hex, "rim": Color(Table.GOLD, 0.9), "width": 0.1, "grow": 0.95})
	if selected:
		marks.append({"hex": selected.hex, "rim": Color.WHITE, "fill": Color(1, 1, 1, 0.3), "grow": 0.95, "width": 0.12})
		for h: int in targets:
			if choice == "move":
				marks.append({"hex": h, "fill": Color(0.55, 0.95, 0.45, 0.34), "rim": Color(0.7, 1, 0.55, 0.5), "width": 0.05})
			else:
				var col := Color(1, 0.55, 0.12) if choice == "flame" else Color(1, 0.2, 0.14)
				# A battlefield full of thatch would drown in labels, so fire shows only its hexes.
				aims.append({"hex": h, "fill": Color(col, 0.34), "rim": Color(col, 0.9)})
				if choice != "flame" and (choice != "engine" or targets.size() < 14 or targets[h].get("occupant")):
					labels.append({"at": _label_spot(h), "text": targets[h].label, "col": Look.GOLD})
	if hover >= 0 and (ready_now or state == OVER):
		if targets.has(hover):
			var t: Dictionary = targets[hover]
			if choice == "move":
				marks.append_array(table.path_dots(t.path, Color.WHITE))
				aims.append({"hex": hover, "fill": Color(1, 1, 1, 0.5), "rim": Color.WHITE})
				labels.append({"at": table.at(hover) + Vector3(0, 0.6, 0), "text": "%d of %d" % [t.cost, selected.mp], "col": Look.INK})
			else:
				aims.append({"hex": hover, "rim": Color.WHITE, "width": 0.16, "grow": 1.0})
				if labels.all(func(l: Dictionary) -> bool: return l.at != _label_spot(hover)):
					labels.append({"at": _label_spot(hover), "text": t.label, "col": Look.GOLD})
		else:
			marks.append({"hex": hover, "rim": Color(1, 1, 1, 0.45), "width": 0.06})
	table.mark(marks)
	table.aim(aims)
	hud.labels = labels
	hud.show_figure(hover_unit if hover_unit else selected, battle)
	hud.show_actions(ready_now)
	if ready_now:
		hud.offer("flame", selected != null and choice in ["fire", "flame"] and not battle.flame_targets(selected).is_empty(), "Shoot at a figure" if choice == "flame" else "Fire arrow (%d)" % (selected.fire_arrows if selected else 0))
		hud.offer("raise", selected != null and battle.can_raise(selected))
		hud.offer("push", selected != null and battle.can_push(selected))
		hud.offer("undo", battle.can_undo())
		hud.offer("next", not _actors.is_empty())
	hud.hint(_hint())


func _label_spot(h: int) -> Vector3:
	var u := battle.unit_at(h)
	return table.at(h) + Vector3(0, 2.1 if u and not u.mounted else (2.8 if u else 0.7), 0)


func _hint() -> String:
	if state == OVER:
		return "Esc for the menu" if menus.page == "" else ""
	if state != READY:
		return "" if is_human() else "The computer is playing %s. Space to hurry it." % battle.side.capitalize()
	if not selected:
		if hover_unit and hover_unit.side == battle.side and not hover_unit in _actors:
			return _why_idle(hover_unit)
		return HINTS[mini(battle.phase, 4)]
	if hover >= 0 and targets.has(hover):
		return _explain(targets[hover])
	if hover_unit and hover_unit.side != battle.side and choice in ["fire", "melee"]:
		return _why_not(hover_unit)
	if targets.is_empty():
		return "%s has nowhere to go." % selected.name if choice == "move" else "%s: use the ladder button." % selected.name
	return {"move": "Choose where to put %s down.", "fire": "Choose a target for %s.", "flame": "Choose what %s should set light to.", "melee": "Choose who %s attacks.",
		"engine": "Choose where %s aims.", "batter": "Choose what %s swings at."}[choice] % selected.name


func _explain(t: Dictionary) -> String:
	match choice:
		"move":
			return "Move here: %d of %d points." % [t.cost, selected.mp]
		"fire":
			return "%d against %d is %d-1%s. Column %d-1." % [t.strength, t.unit.defence(), t.base, ["", ", light cover takes off 1", ", medium cover takes off 2"][t.cover], t.col]
		"flame":
			return "Catches light on %d or less%s." % [t.chance, ". %s is inside" % t.occupant.name if t.occupant else ""]
		"melee":
			var s := ""
			if t.shift:
				s = ", ground %+d" % t.shift
			if t.dog:
				s += ", dog against horse +1"
			return "%d against %d is %d-1%s. Column %d-1." % [selected.attack(), t.unit.defence(), t.base, s, t.col]
		"engine":
			return "Hits on %d or less%s." % [t.chance, ". Its target is %s" % t.occupant.name if t.occupant else ""]
	return "Strikes home on 6 or less. %d hits so far of %s needed." % [t.hits, t.label.get_slice(" of ", 1)]


func _why_not(e: Unit) -> String:
	if choice == "melee":
		if battle.board.distance(selected.hex, e.hex) > 1:
			return "%s is out of reach." % e.name
		return "A wall or a drop is in the way." if battle.melee_edge(selected.hex, e.hex).is_empty() else "%s is too strong for %s to attack." % [e.name, selected.name]
	if battle.fire_strength(selected, battle.board.distance(selected.hex, e.hex)) == 0:
		return "%s is out of range." % e.name
	var why := []
	if battle.line_of_fire(selected, e.hex, why) < 0:
		return why[0].left(1).to_upper() + why[0].substr(1) + "."
	return "The shot is too weak to trouble %s." % e.name


func _why_idle(u: Unit) -> String:
	if u.stunned:
		return "%s is stunned and recovers at the end of the turn." % u.name
	if battle.turn == 1 and battle.scenario.get("surprise", "") == u.side:
		return "The garrison is still asleep this turn."
	match battle.phase:
		Battle.SHORTBOWS, Battle.SHORTBOWS_AGAIN:
			return "Only short bows shoot in this step." if u.weapon != "shortbow" else "%s has no target or has already shot." % u.name
		Battle.HEAVY_FIRE:
			if u.weapon in ["", "shortbow", "ram"]:
				return "Only crossbows, guns and engines shoot in this step."
			if u.loaded_turn > battle.turn:
				return "%s is still loading." % u.name
			return "%s fought last turn, so can't shoot." % u.name if u.fought_last_turn else "%s has no target or has already shot." % u.name
		Battle.MOVE:
			return "%s has just shot and stays put." % u.name if u.fired and u.mp > 0 else "%s has no movement left." % u.name
	return "%s has nobody to attack." % u.name if not u.attacked else "%s has already fought." % u.name


# ---------------------------------------------------------------- pointer, keys and pad

func _to_screen(p: Vector3) -> Vector2:
	if rig.camera.is_position_behind(p):
		return Vector2.INF
	return rig.camera.unproject_position(p) / _picture * size


func _point_at(p: Vector2) -> void:
	_pointer = p
	if not table.battle or state == TITLE:
		return
	var v := p / size * _picture
	var got := table.pick(rig.camera.project_ray_origin(v), rig.camera.project_ray_normal(v))
	var u: Unit = got.figure
	var h: int = got.hex
	# A figure only gets in the way of the hex behind it when it is something you might want.
	if u and (targets.has(u.hex) or (choice != "move" and not targets.has(h)) or (choice == "move" and not targets.has(h))):
		h = u.hex
	_hover(h)


func _hover(h: int) -> void:
	if h == hover:
		return
	hover = h
	hover_unit = battle.unit_at(h) if battle and h >= 0 else null
	_open_roofs()
	_refresh()


func _press() -> void:
	if state == BUSY:
		playback.hurry = true
		return
	if state != READY:
		return
	if targets.has(hover):
		if _by_touch and _armed != hover:
			_armed = hover      # first tap shows the odds, second tap commits
			return
		act_on(hover)
	elif hover_unit and hover_unit in _actors and hover_unit != selected:
		pick_up(hover_unit)
	else:
		if selected:
			Sound.play("putdown", 0.6)
		drop()
		_refresh()


func _unhandled_input(e: InputEvent) -> void:
	if menus.page != "":
		if e.is_action_pressed("ui_cancel"):
			menus.back()
			get_viewport().set_input_as_handled()
		return
	if e is InputEventMouse:
		if e.device == InputEvent.DEVICE_ID_EMULATION:
			return      # a finger pretending to be a mouse, for the buttons' sake
		_by_touch = false
	if e is InputEventScreenTouch or e is InputEventScreenDrag:
		_touch(e)
	elif e is InputEventMouseButton:
		_mouse_button(e)
	elif e is InputEventMouseMotion:
		_pad = false
		if _drag:
			_drag_far += e.relative.length()
			if _drag == 1 and _drag_far > 8:
				rig.pan(e.relative / size.y)
			elif _drag == 2:
				rig.orbit(e.relative / size.y * 3.0)
		_point_at(e.position)
	elif e is InputEventKey and e.pressed and not e.echo:
		_key(e)
	elif e is InputEventJoypadButton and e.pressed:
		_pad_button(e.button_index)


func _mouse_button(e: InputEventMouseButton) -> void:
	match e.button_index:
		MOUSE_BUTTON_WHEEL_UP: rig.zoom(0.88)
		MOUSE_BUTTON_WHEEL_DOWN: rig.zoom(1.0 / 0.88)
		MOUSE_BUTTON_LEFT:
			if e.pressed:
				_drag = 1
				_drag_far = 0.0
			else:
				if _drag == 1 and _drag_far <= 8:
					_point_at(e.position)
					_press()
				_drag = 0
		MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
			if e.pressed:
				_drag = 2
				_drag_far = 0.0
			else:
				if _drag == 2 and _drag_far <= 8 and e.button_index == MOUSE_BUTTON_RIGHT and selected:
					Sound.play("putdown", 0.6)
					drop()
					_refresh()
				_drag = 0


func _touch(e: InputEvent) -> void:
	_by_touch = true
	if e is InputEventScreenTouch:
		if e.pressed:
			if _touches.is_empty():
				_drag_far = 0.0
			_touches[e.index] = e.position
		else:
			if _touches.size() == 1 and _drag_far <= 14:
				_point_at(e.position)
				_press()
			_touches.erase(e.index)
	elif _touches.has(e.index):
		_drag_far += e.relative.length()
		if _touches.size() == 1:
			if _drag_far > 14:
				rig.pan(e.relative / size.y)
		else:
			var other := Vector2.ZERO
			for i: int in _touches:
				if i != e.index:
					other = _touches[i]
			var was: Vector2 = _touches[e.index] - other
			var now: Vector2 = e.position - other
			rig.zoom(clampf(was.length() / maxf(now.length(), 1.0), 0.8, 1.25))
			rig.yaw += was.angle_to(now)
			rig.pan(e.relative * 0.5 / size.y)
			_drag_far += 20
		_touches[e.index] = e.position


func _key(e: InputEventKey) -> void:
	_by_touch = false
	match e.keycode:
		KEY_TAB: next_figure()
		KEY_ENTER, KEY_KP_ENTER: end_step()
		KEY_U, KEY_BACKSPACE: take_back()
		KEY_G: toggle_flame()
		KEY_L: use_ladder()
		KEY_R: cycle_roofs()
		KEY_P: menus.show_page("playsheet")
		KEY_J: hud.toggle_log(battle)
		KEY_F: rig.fit()
		KEY_C: _eye_level()
		KEY_Q: rig.turn(-1)
		KEY_E: rig.turn(1)
		KEY_EQUAL, KEY_KP_ADD: rig.zoom(0.8)
		KEY_MINUS, KEY_KP_SUBTRACT: rig.zoom(1.25)
		KEY_SPACE: playback.hurry = true
		KEY_F11: _full_screen()
		KEY_ESCAPE:
			if selected:
				drop()
				_refresh()
			else:
				menus.show_page("pause")
		_: return
	get_viewport().set_input_as_handled()


func _pad_button(b: int) -> void:
	_pad = true
	_by_touch = false
	match b:
		JOY_BUTTON_A: _press()
		JOY_BUTTON_B:
			drop()
			_refresh()
		JOY_BUTTON_X: end_step()
		JOY_BUTTON_Y: next_figure()
		JOY_BUTTON_BACK: take_back()
		JOY_BUTTON_START: menus.show_page("pause")
		JOY_BUTTON_LEFT_SHOULDER: rig.turn(-1)
		JOY_BUTTON_RIGHT_SHOULDER: rig.turn(1)
		JOY_BUTTON_LEFT_STICK: _eye_level()
		JOY_BUTTON_RIGHT_STICK: rig.fit()
		JOY_BUTTON_DPAD_UP: toggle_flame()
		JOY_BUTTON_DPAD_DOWN: use_ladder()
		JOY_BUTTON_DPAD_LEFT: hud.toggle_log(battle)
		JOY_BUTTON_DPAD_RIGHT: cycle_roofs()


func _eye_level() -> void:
	if rig.pitch < 0.3:
		rig.fit()
	else:
		rig.eye_level(table.at(selected.hex) if selected else (table.at(hover) if hover >= 0 else rig.target))


func _full_screen() -> void:
	var w := get_window()
	w.mode = Window.MODE_WINDOWED if w.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN


## A sharp picture is no use at ten frames a second. Left to choose for itself, the game halves what it allows the
## picture whenever most frames come late. Drawing at twice the window's size is a luxury, so there it is stricter.
func _watch_speed(delta: float) -> void:
	# Longer than this isn't a slow machine, it's a window somebody has put away.
	if Settings.read("lines") != 0 or delta > 0.9:
		return
	var luxury := _pixel < 1.0
	_watched += delta
	_frames += 1
	_late += int(delta > 1.0 / (45.0 if luxury else 26.0))
	if _watched < (2.5 if luxury else 6.0):
		return
	# Most frames, not the average: one long stall while a battle is laid out says nothing about the machine.
	if _late * 2 > _frames:
		_allowance = view.size.x * view.size.y * EASE
		_apply_settings()
	_watched = 0.0
	_frames = 0
	_late = 0


func _process(delta: float) -> void:
	_watch_speed(delta)
	table.focus = rig.target
	if state == TITLE:
		rig.yaw += delta * 0.05
		if menus.page == "title" or menus.page == "battles":
			rig.pitch = lerpf(rig.pitch, 0.62, delta)
		return
	if menus.page != "":
		return
	var slide := Vector2(float(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)),
		float(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)) - float(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)))
	if slide != Vector2.ZERO:
		rig.pan(-slide * delta * 0.9)
		_point_at(_pointer)
	_read_pad(delta)


func _read_pad(delta: float) -> void:
	if Input.get_connected_joypads().is_empty():
		return
	var left := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
	var right := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	var pull := Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) - Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT)
	if right.length() > 0.25:
		rig.orbit(right * delta * 2.0)
	if absf(pull) > 0.1:
		rig.zoom(1.0 + pull * delta * 1.5)
	if left.length() > 0.25:
		_pad = true
		# A hex cursor that the camera follows, moving the way the stick points on screen.
		_pad_at += left.rotated(-rig.yaw) * delta * (5.0 + rig.distance * 0.22)
		var b := rig.bounds
		_pad_at = _pad_at.clamp(b.position, b.end - Vector2(1.5, 1.0))
		rig.look(BoardBuilder.flat(_pad_at))
	if _pad:
		_hover(battle.board.at_point(_pad_at))
