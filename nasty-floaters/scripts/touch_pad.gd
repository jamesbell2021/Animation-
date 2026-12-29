class_name TouchPad
extends Control
## The on-screen controls for phones and tablets.
##
## Left thumb: a stick that appears wherever you touch. Push it the way you want to go and the
## ship turns to face that way. Right thumb: the guns, sails and powder kegs. Hold a gun button
## to keep firing. Every finger is followed separately, so you can steer and shoot at once.
##
## All positions are on the HUD's "sheet" (see Hud.sheet), so buttons line up with the HUD.

const FONT := preload("res://fonts/DotGothic16-Regular.ttf")
const GOLD := Color("ffd23f")
const STICK_R := 62.0
const DEAD := 0.22

var hud: Hud
var game: Game
var leaving := false          # "leave the game?" is showing (games on a network can't pause)
var setup_open := false       # the host's battle settings are showing

var _stick_finger := -1
var _stick_at := Vector2.ZERO
var _stick := Vector2.ZERO    # -1..1
var _held := {}               # finger -> button name
var _buttons := {}            # name -> {"r": Rect2, "text", "style"}
var _hint_t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	size = get_viewport_rect().size
	_hint_t += delta
	_layout()
	for finger in _held.keys():
		if not _buttons.has(_held[finger]):
			_held.erase(finger)      # the button went away under the finger
	if not _can_steer():
		_drop_stick()
	queue_redraw()


# --- What the game reads -----------------------------------------------------------------------

func steering() -> bool:
	return _stick_finger >= 0 and _stick.length() > DEAD


## Turn towards where the stick points, easing off as the ship comes round.
func rudder(heading: float) -> float:
	return clampf(angle_difference(heading, _stick.angle()) * 2.2, -1.0, 1.0)


func holding(button: String) -> bool:
	return button in _held.values()


# --- Which buttons are showing -----------------------------------------------------------------

func _ship() -> View.VShip:
	var me := game.view.me()
	return me if me and me.has_data else null


func _ended() -> bool:
	return game.view.state == C.Round.ENDED


func _can_steer() -> bool:
	return _ship() != null and not game.paused and not leaving and not _ended() and not hud.show_scores


func _layout() -> void:
	_buttons.clear()
	var sz := hud.sheet()
	var cx := sz.x * 0.5
	if game.paused or leaving:
		var rows := [["resume", "Carry on"]]
		if game.mission and game.paused:
			rows.append(["again", "Start again"])
		rows.append(["leave", "Leave the game"])
		for i in rows.size():
			_add(rows[i][0], Rect2(cx - 150, sz.y * 0.5 - 40 + i * 76, 300, 62), rows[i][1])
		return
	if _ended():
		_end_buttons(sz)
		return
	_add("menu", Rect2(sz.x - 274, 14, 48, 48), "", "menu")
	_add("scores", Rect2(sz.x - 330, 14, 48, 48), "", "scores")
	if hud.show_scores:
		return
	if game.spectator:
		_add("next", Rect2(sz.x - 170, sz.y - 70, 154, 54), "Next ship")
		_add("map", Rect2(sz.x - 340, sz.y - 70, 154, 54), "Whole map")
	var warmup: bool = game.view.state == C.Round.WARMUP
	if warmup and game.is_host:
		_add("start", Rect2(cx - 232, 118, 226, 54), "START", "gold")
		_add("setup", Rect2(cx + 6, 118, 226, 54), "Done" if setup_open else "Change the battle")
		if setup_open:
			_setup_buttons(cx)
			return
	var me := _ship()
	if me == null:
		return
	if int(me.f[View.S_DOCKED]) >= 0 and game.mission == null and not me.is_boss():
		for i in hud.shop_rects.size():
			_add("buy%d" % i, hud.shop_rects[i], "", "none")
	else:
		_round("fire_starboard", Vector2(sz.x - 70, sz.y - 76), 54)
		_round("fire_port", Vector2(sz.x - 190, sz.y - 76), 54)
		if me.is_boss() or int(me.f[View.S_MINES]) > 0:
			_round("keg", Vector2(sz.x - 292, sz.y - 58), 38)
	_round("sail_up", Vector2(sz.x - 60, sz.y - 184), 36)
	_round("sail_down", Vector2(sz.x - 148, sz.y - 184), 36)


func _end_buttons(sz: Vector2) -> void:
	if hud.results_t < 1.0:
		return    # so a thumb still on the guns can't skip the results
	var names := []
	if game.mission:
		names = [["continue", "Continue"], ["again", "Play again"]] if game.view.results.get("won", false) else [["again", "Try again"], ["leave", "Back to port"]]
	else:
		if game.is_host:
			names.append(["replay", "Play again"])
		names.append(["scores", "Results" if hud.show_scores else "Battle report"])
		names.append(["leave_ask", "Leave"])
	var w := 200.0
	var x := sz.x * 0.5 - (names.size() * (w + 14) - 14) * 0.5
	for i in names.size():
		_add(names[i][0], Rect2(x + i * (w + 14), sz.y - 60, w, 50), names[i][1], "gold" if i == 0 else "")


func _setup_buttons(cx: float) -> void:
	var sim: Sim = game.sim
	var rows := [["mode", "Game: " + C.MODE_SHORT[sim.mode]], ["weather", "Weather: " + C.WEATHER_NAMES[sim.weather_pick]],
		["skill", "Bots: " + C.SKILL_NAMES[sim.bot_skill]], ["minutes", "Round: %d minutes" % game.round_minutes()],
		["fewer", "Fewer bots"], ["more", "More bots  (%d now)" % game.bot_count()]]
	if C.is_boss_mode(sim.mode):
		rows.append(["boss", "Boss: " + ("computer" if sim.boss_ai else "random player")])
	for i in rows.size():
		_add(rows[i][0], Rect2(cx - 292 + (i % 2) * 296, 184 + (i / 2) * 62, 288, 54), rows[i][1])


func _add(id: String, r: Rect2, text := "", style := "") -> void:
	_buttons[id] = {"r": r, "text": text, "style": style, "round": false}


func _round(id: String, at: Vector2, radius: float) -> void:
	_buttons[id] = {"r": Rect2(at - Vector2(radius, radius), Vector2(radius, radius) * 2.0), "text": "", "style": "", "round": true}


func _button_at(p: Vector2) -> String:
	var best := ""
	var best_d := INF
	for id in _buttons:
		var b: Dictionary = _buttons[id]
		var c: Vector2 = b.r.get_center()
		# Thumbs are wide: a near miss still counts, and the closest button wins.
		var hit: bool = p.distance_to(c) < b.r.size.x * 0.5 + 12.0 if b.round else b.r.grow(5.0).has_point(p)
		if hit and p.distance_to(c) < best_d:
			best = id
			best_d = p.distance_to(c)
	return best


# --- Fingers -----------------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var p := hud.to_sheet(event.position)
		if event.pressed:
			var id := _button_at(p)
			if id != "":
				_held[event.index] = id
				_press(id)
			elif hud.show_scores and not _ended():
				hud.show_scores = false
			elif _can_steer() and _stick_finger < 0 and p.x < hud.sheet().x * 0.45 and p.y > 120.0:
				_stick_finger = event.index
				_stick_at = p
				_stick = Vector2.ZERO
		else:
			_held.erase(event.index)
			if event.index == _stick_finger:
				_drop_stick()
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		if event.index == _stick_finger:
			var was := steering()
			var off := hud.to_sheet(event.position) - _stick_at
			if off.length() > STICK_R:
				_stick_at += off - off.limit_length(STICK_R)     # the stick follows a thumb that strays
				off = off.limit_length(STICK_R)
			_stick = off / STICK_R
			if steering() and not was:
				game.set_off()
		get_viewport().set_input_as_handled()


func _drop_stick() -> void:
	_stick_finger = -1
	_stick = Vector2.ZERO


## Forget every finger: the phone was locked, or a call came in.
func release_all() -> void:
	_held.clear()
	_drop_stick()


func _press(id: String) -> void:
	match id:
		"fire_port", "fire_starboard": return     # the game reads these with holding()
		"sail_up": game.change_sail(1)
		"sail_down": game.change_sail(-1)
		"keg": game.drop_keg()
		"menu":
			if game.solo:
				game.pause()
			else:
				leaving = true
		"resume":
			leaving = false
			game.paused = false
		"leave_ask": leaving = true
		"leave": game.leave()
		"again": game.mission_over.emit("retry")
		"continue": game.mission_over.emit("continue")
		"scores": hud.show_scores = not hud.show_scores
		"next": game._next_follow()
		"map": game.overview = not game.overview
		"setup": setup_open = not setup_open
		"start", "replay":
			setup_open = false
			hud.show_scores = false
			game._host_key(KEY_ENTER)
		"mode": game._host_key(KEY_G)
		"weather": game._host_key(KEY_V)
		"skill": game._host_key(KEY_B)
		"minutes": game._host_key(KEY_R)
		"boss": game._host_key(KEY_K)
		"more": game._host_key(KEY_EQUAL)
		"fewer": game._host_key(KEY_MINUS)
		_:
			if id.begins_with("buy"):
				game._buy(int(id.right(1)))
				return
	Sfx.play("blip", null, 0.35)


# --- Drawing -----------------------------------------------------------------------------------

func _draw() -> void:
	if hud == null or game.view == null:
		return
	draw_set_transform(hud.origin(), 0.0, Vector2.ONE * hud.scale_now())
	var sz := hud.sheet()
	if game.paused or leaving:
		draw_rect(Rect2(Vector2(-300, 0), sz + Vector2(600, 0)), Color(0, 0, 0, 0.6))
		_text(Vector2(sz.x * 0.5, sz.y * 0.5 - 86), "PAUSED" if game.paused else "Leave this game?", 44, GOLD)
		if leaving and game.is_host:
			_text(Vector2(sz.x * 0.5, sz.y * 0.5 - 56), "You're the host, so it ends for everyone.", 17, Color("ffb0a0"))
	for id in _buttons:
		_draw_button(id, _buttons[id])
	if _can_steer():
		_draw_stick(sz)


func _draw_button(id: String, b: Dictionary) -> void:
	var down: bool = id in _held.values()
	var r: Rect2 = b.r
	var c := r.get_center()
	if b.style == "none":
		return
	if not b.round:
		draw_rect(r, Color(0.5, 0.36, 0.1, 0.95) if b.style == "gold" else Color(0.06, 0.13, 0.16, 0.9))
		if down:
			draw_rect(r, Color(1, 1, 1, 0.25))
		draw_rect(r, Color(0.85, 0.72, 0.45, 0.9), false, 2.0)
		match b.style:
			"menu":
				for i in 3:
					draw_rect(Rect2(c + Vector2(-13, -11 + i * 9), Vector2(26, 4)), Color.WHITE)
			"scores":
				for i in 3:
					var h: float = [16.0, 24.0, 11.0][i]
					draw_rect(Rect2(c + Vector2(-14 + i * 10, 12 - h), Vector2(8, h)), GOLD if i == 1 else Color.WHITE)
			_:
				_text(c + Vector2(0, 7), b.text, 20, GOLD if b.style == "gold" else Color.WHITE)
		return
	var rad := r.size.x * 0.5
	draw_circle(c, rad, Color(0.04, 0.1, 0.13, 0.75 if down else 0.5))
	draw_arc(c, rad, 0.0, TAU, 40, Color(1, 1, 1, 0.9 if down else 0.45), 2.5)
	var me := _ship()
	if me == null:
		return
	match id:
		"fire_port", "fire_starboard":
			var side := 0 if id == "fire_port" else 1
			var load: float = me.f[View.S_RL if side == 0 else View.S_RR]
			draw_arc(c, rad - 6.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(load, 0.0, 1.0), 40, Color("ffe08a") if load >= 1.0 else Color("ff9a1e"), 6.0)
			if me.is_boss():
				_words(c, C.BOSS_ABILITIES[game.view.boss_kind()][side])
			else:
				_draw_gun_side(c, me.rot, side, load >= 1.0)
		"keg":
			if me.is_boss():
				var k: float = me.f[View.S_MINES] / 100.0
				draw_arc(c, rad - 5.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(k, 0.0, 1.0), 32, Color("9ad8ff"), 5.0)
				_words(c, C.BOSS_ABILITIES[game.view.boss_kind()][2], 13)
			else:
				draw_circle(c, 15.0, Color("5a3418"))
				draw_rect(Rect2(c + Vector2(-15, -3), Vector2(30, 5)), Color("2b2b2b"))
				draw_line(c + Vector2(0, -15), c + Vector2(6, -23), Color("ff5a3a"), 3.0)
				_text(c + Vector2(21, 30), "x%d" % me.f[View.S_MINES], 17, Color("ffb0a0"))
		"sail_up", "sail_down":
			var d := -1.0 if id == "sail_up" else 1.0
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, 15 * d - 6), c + Vector2(-15, -5 * d - 6), c + Vector2(15, -5 * d - 6)]), Color("f4e8cc"))
			_text(c + Vector2(0, 26), "FASTER" if d < 0.0 else "SLOWER", 13, Color(1, 1, 1, 0.85))


## Left and right guns are easy to mix up when you're sailing down the screen. So each button has
## a little ship, turned the way yours is, with the shots leaving the side that button fires.
func _draw_gun_side(c: Vector2, rot: float, side: int, ready: bool) -> void:
	var out := Vector2.from_angle(rot + (-PI * 0.5 if side == 0 else PI * 0.5))
	var ahead := Vector2.from_angle(rot)
	var mid := c - out * 13.0
	var hull := PackedVector2Array([mid + ahead * 25.0, mid + ahead * 9.0 + out * 9.0, mid - ahead * 20.0 + out * 8.0,
		mid - ahead * 20.0 - out * 8.0, mid + ahead * 9.0 - out * 9.0])
	draw_colored_polygon(hull, Color("9a6a40"))
	draw_line(mid + ahead * 4.0 - out * 11.0, mid + ahead * 4.0 + out * 11.0, Color("f4e8cc"), 5.0)
	var col := Color("ffe08a") if ready else Color(1, 1, 1, 0.35)
	for i in 3:
		var from := mid + ahead * (i * 11.0 - 13.0) + out * 15.0
		draw_line(from, from + out * 10.0, col, 3.0)
		draw_circle(from + out * 16.0, 3.5, col)


func _draw_stick(sz: Vector2) -> void:
	if _stick_finger >= 0:
		draw_circle(_stick_at, STICK_R, Color(0.04, 0.1, 0.13, 0.4))
		draw_arc(_stick_at, STICK_R, 0.0, TAU, 48, Color(1, 1, 1, 0.45), 2.5)
		draw_circle(_stick_at + _stick * STICK_R, 26.0, Color(1, 1, 1, 0.65))
		return
	# Resting: a faint stick to show where the thumb goes. The first mate explains it (see Guide), so
	# there's only a hint here if he's been told to keep quiet.
	var at := Vector2(104, sz.y - 104)
	draw_arc(at, STICK_R, 0.0, TAU, 48, Color(1, 1, 1, 0.22), 2.5)
	draw_circle(at, 24.0, Color(1, 1, 1, 0.16))
	if not Guide.on and (game.view.state == C.Round.WARMUP or _hint_t < 14.0):
		_text(at + Vector2(0, -STICK_R - 12), "Push the way you want to sail", 14, Color(1, 1, 1, 0.85), 12.0)


func _words(c: Vector2, s: String, fs := 15) -> void:
	var words := s.to_upper().split(" ")
	for i in words.size():
		_text(c + Vector2(0, 5 + (i - (words.size() - 1) * 0.5) * (fs + 2)), words[i], fs, Color.WHITE)


## Centred on `at`, but never starting further left than `min_x`.
func _text(at: Vector2, s: String, fs: int, col: Color, min_x := -INF) -> void:
	var w := FONT.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var p := Vector2(maxf(at.x - w * 0.5, min_x), at.y)
	draw_string_outline(FONT, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(0, 0, 0, 0.8 * col.a))
	draw_string(FONT, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
