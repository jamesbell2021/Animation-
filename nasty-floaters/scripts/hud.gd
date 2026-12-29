class_name Hud
extends Control
## Everything drawn on top of the world in screen space: health, gold, reloads, the shop,
## kill feed, banners, minimap, scoreboard and the end-of-round podium.

const FONT := preload("res://fonts/DotGothic16-Regular.ttf")
const PANEL := Color(0.04, 0.08, 0.1, 0.78)
const EDGE := Color(0.85, 0.72, 0.45, 0.9)
const GOLD := Color("ffd23f")
const SHOP_W := 600.0

var view: View
var game: Node                 # Game: is_host, spectator, sail target, bots, ip list
var show_scores := false
var shop_rects: Array[Rect2] = []
var minimap_rect := Rect2()

var _feed: Array = []          # {text, color, t}
var _banners: Array = []       # {text, color, t, big}
var results_t := 0.0           # how long the results have been up
var _radio: Array = []         # what the first mate has to say, oldest first
var _radio_t := 0.0
var _coins: Array = []         # gold flying to the counter: [from, seconds until it leaves, age]
var _gold_pop := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func add_feed(text: String, color: Color) -> void:
	_feed.push_front({"text": text, "color": color, "t": 0.0})
	if _feed.size() > 7:
		_feed.pop_back()


func show_banner(text: String, color: Color, big: bool) -> void:
	_banners.push_front({"text": text, "color": color, "t": 0.0, "big": big})
	if _banners.size() > 3:
		_banners.pop_back()


## The first mate speaks up. Lines wait their turn.
func radio(text: String) -> void:
	_radio.append(text)


func is_talking() -> bool:
	return not _radio.is_empty()


func fly_coins(from: Vector2, amount: int) -> void:
	for i in clampi(amount / 10, 1, 14):
		_coins.append([to_sheet(from) + Vector2(randf_range(-26, 26), randf_range(-26, 26)), i * 0.05, 0.0])


## Bigger text: the whole HUD is laid out on a smaller sheet, then drawn scaled up.
## Phones use a much smaller sheet (600 high), so it can be read at arm's length.
func scale_now() -> float:
	if not Touch.on:
		return Settings.text_scale()
	var vp := get_viewport_rect().size
	return minf(vp.y / 600.0, vp.x / 1060.0) * [1.0, 1.06, 1.12][Settings.text_size]


## Where the sheet's top left corner is: clear of a phone's camera hole.
func origin() -> Vector2:
	return Vector2(Touch.insets(get_viewport_rect().size).x, 0.0) if Touch.on else Vector2.ZERO


func sheet() -> Vector2:
	var vp := get_viewport_rect().size
	if Touch.on:
		var cut := Touch.insets(vp)
		vp.x -= cut.x + cut.y
	return vp / scale_now()


func to_sheet(p: Vector2) -> Vector2:
	return (p - origin()) / scale_now()


## The big end-of-round tables need more room than a phone's sheet has, so they're drawn on a
## larger one. Returns its size.
func _table_sheet() -> Vector2:
	if not Touch.on:
		return sheet()
	var vp := sheet() * scale_now()
	var k := minf(vp.y / 720.0, vp.x / 1030.0)
	draw_set_transform(origin(), 0.0, Vector2(k, k))
	return vp / k - Vector2(0, 40)     # the buttons go along the bottom


func _process(delta: float) -> void:
	size = get_viewport_rect().size
	results_t += delta
	_gold_pop = maxf(0.0, _gold_pop - delta * 4.0)
	for c in _coins:
		c[1] -= delta
		if c[1] <= 0.0:
			c[2] += delta
			if c[2] >= 0.55:
				_gold_pop = 1.0
	_coins = _coins.filter(func(c): return c[2] < 0.55)
	if not _radio.is_empty() and not game.paused:
		if _radio_t == 0.0:
			Sfx.play("blip", null, 0.6, 0.3)
		_radio_t += delta
		if _radio_t > 2.6 + _radio[0].length() * 0.045:
			_radio.pop_front()
			_radio_t = 0.0
	for f in _feed:
		f.t += delta
	while not _feed.is_empty() and _feed[-1].t > 8.0:
		_feed.pop_back()
	for b in _banners:
		b.t += delta
	while not _banners.is_empty() and _banners[-1].t > 3.2:
		_banners.pop_back()
	queue_redraw()


# --- Text helpers ------------------------------------------------------------------------------

func _txt(p: Vector2, s: String, size := 16, col := Color.WHITE, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	draw_string_outline(FONT, p, s, align, width, size, 5, Color(0, 0, 0, 0.85 * col.a))
	draw_string(FONT, p, s, align, width, size, col)


func _txt_c(center_x: float, y: float, s: String, size := 16, col := Color.WHITE) -> void:
	var w := FONT.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	_txt(Vector2(center_x - w * 0.5, y), s, size, col)


func _panel(r: Rect2) -> void:
	draw_rect(r, PANEL)
	draw_rect(r, EDGE, false, 2.0)


func _bar(r: Rect2, frac: float, col: Color, segments := 0) -> void:
	draw_rect(r.grow(1), Color(0, 0, 0, 0.8))
	draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(frac, 0.0, 1.0), r.size.y)), col)
	for i in range(1, segments):
		var x := r.position.x + r.size.x * i / segments
		draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), Color(0, 0, 0, 0.6), 1.0)


# =============================================================================================

func _draw() -> void:
	if view == null:
		return
	var sz := sheet()
	draw_set_transform(origin(), 0.0, Vector2.ONE * scale_now())
	var me := view.me()
	shop_rects.clear()
	_draw_round_header(sz)
	_draw_feed(sz)
	if game.mission == null and not Touch.on:
		_draw_leaders(sz)
	_draw_minimap(sz)
	if me and me.has_data:
		if Touch.on:
			_draw_touch_panel(me)
		elif me.is_boss():
			_draw_boss_panel(me)
		else:
			_draw_ship_panel(me)
		_draw_pointer(me, sz)
		# (On a PC the controls are shown there until the round starts, and the shop's shut anyway.)
		if me.alive() and int(me.f[View.S_DOCKED]) >= 0 and game.mission == null and (Touch.on or view.state != C.Round.WARMUP):
			_draw_shop(me, sz)
		if not me.alive() and not me.is_boss():
			if game.mission == null or game.mission.lives > 0:
				_txt_c(sz.x * 0.5, sz.y * 0.5 + 70, "Respawning in %d..." % ceili(me.f[View.S_RESPAWN]), 26, Color("e8d8b0"))
			if game.mission == null and C.is_boss_mode(view.mode) and view.state == C.Round.PLAYING:
				_txt_c(sz.x * 0.5, sz.y * 0.5 + 100, "The fleet has %d ships left" % view.score_a, 18, Color("ff9a8a"))
	elif game.spectator:
		var follow: View.VShip = view.ships.get(game.follow_id)
		_txt(Vector2(20, 40), "PROJECTOR VIEW" + (("  -  following %s" % follow.name) if follow and not game.overview else ""), 20, Color("e8d8b0"))
		if not Touch.on:
			_txt(Vector2(20, 64), "[SPACE] next ship   [M] whole map   [TAB] scores   [N] music   [F11] fullscreen", 15, Color(1, 1, 1, 0.7))
	if game.is_host and view.state == C.Round.WARMUP:
		if Touch.on:
			_draw_touch_host(sz)
		else:
			_draw_host_panel(sz)
	elif view.state == C.Round.WARMUP and not game.is_host:
		_txt_c(sz.x * 0.5, 84, "Practise sailing until the host starts." if Touch.on else "Warm-up: practise sailing. No damage until the host starts the round.", 17, Color(0.85, 1.0, 0.9))
	if me and view.state == C.Round.WARMUP and not Touch.on:
		_draw_controls_help(sz)
	_draw_wind(sz)
	_draw_radio(sz)
	_draw_coins()
	_draw_banners(sz)
	if Touch.show_fps:
		_txt(Vector2(sz.x * 0.5 - 200, 26), "%d fps" % Engine.get_frames_per_second(), 14, Color("9fffb0"))
	if game.paused:
		if not Touch.on:
			_draw_pause(sz)
	elif view.state == C.Round.ENDED and game.mission:
		_draw_mission_results(_table_sheet())
	elif view.state == C.Round.ENDED:
		if show_scores:
			_draw_report(_table_sheet())
		else:
			_draw_results(_table_sheet())
	elif show_scores:
		_draw_scoreboard(_table_sheet())
	if Net.silence > 2.0 or Net.rejoining:
		_draw_lost_touch(sz)


## Nothing's arriving from the host. Say so, or a frozen sea just looks broken.
func _draw_lost_touch(sz: Vector2) -> void:
	var title := "Getting back to your ship" if Net.rejoining else "Waiting for the host"
	var note := "Your first mate is looking after her." if Net.rejoining else "Their phone may be asleep. The battle carries on when they're back."
	draw_set_transform(origin(), 0.0, Vector2.ONE * scale_now())     # the tables above use a different sheet
	var r := Rect2(sz.x * 0.5 - 300, sz.y * 0.36 - 46, 600, 92)
	draw_rect(r, Color(0.03, 0.06, 0.08, 0.9))
	_panel(r)
	var w := FONT.get_string_size(title + "...", HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x
	_txt(Vector2(sz.x * 0.5 - w * 0.5, r.position.y + 42), title + ".".repeat(Time.get_ticks_msec() / 500 % 4), 28, GOLD)
	_txt_c(sz.x * 0.5, r.position.y + 72, note, 16)


## The phone's ship panel. Sails, reloads and kegs are on the buttons, so this is just the rest.
func _draw_touch_panel(me: View.VShip) -> void:
	var f := me.f
	var hp: float = f[View.S_HP]
	var mhp: float = f[View.S_MAXHP]
	var boss := me.is_boss()
	var r := Rect2(12, 12, 250, 74)
	_panel(r)
	var col: Color = C.BOSS_COLORS[view.boss_kind()] if boss else view.ship_color(me)
	draw_rect(Rect2(r.position + Vector2(10, 11), Vector2(12, 12)), col)
	_txt(r.position + Vector2(28, 23), "YOU ARE THE BOSS" if boss else me.name.left(15), 16)
	_bar(Rect2(r.position + Vector2(10, 32), Vector2(190, 13)), hp / maxf(mhp, 1.0), col if boss else (Color("5fd35f") if hp > mhp * 0.4 else Color("ff4b3b")), int(mhp / 25.0) if not boss else 10)
	_txt(r.position + Vector2(207, 44), "%d" % ceili(hp), 15)
	if not boss:
		draw_circle(r.position + Vector2(17, 60), 6.5, GOLD)
		_txt(r.position + Vector2(29, 66), str(f[View.S_GOLD]), 19 + int(_gold_pop * 5.0), GOLD)
	for i in 3:
		draw_rect(Rect2(r.position + Vector2(172 + i * 23, 52), Vector2(17, 15)), C.SAIL if i < game.sail else Color(1, 1, 1, 0.13))
	_txt(r.position + Vector2(130, 65), "SAIL", 13, Color(1, 1, 1, 0.7))
	var y := r.end.y + 22
	var power: int = f[View.S_POWER]
	if me.flag(Sim.FLAG_CARGO):
		var from: int = f[View.S_CARGO_FROM]
		_txt(Vector2(14, y), "Cargo for " + ("either port" if from == -2 else WorldMap.PORT_NAMES[1 - from]), 15, Color("e8c890"))
		y += 21
	if boss:
		if me.special_on():
			_txt(Vector2(14, y), ["UNDERWATER!", "PHANTOM!", "CHARGING!", "FRENZY!"][view.boss_kind()], 16, Color("9ad8ff"))
	elif power >= 0:
		_txt(Vector2(14, y), C.PICK_NAMES[power], 15, C.PICK_COLORS[power])
		_bar(Rect2(Vector2(150, y - 10), Vector2(100, 7)), f[View.S_POWER_T] / C.POWER_TIME.get(power, 10.0), C.PICK_COLORS[power])
		y += 21
	elif game.mission and game.mission.ship_ammo >= 0:
		_txt(Vector2(14, y), "Loaded: " + C.PICK_NAMES[game.mission.ship_ammo], 15, C.PICK_COLORS[game.mission.ship_ammo])
		y += 21
	if me.flag(Sim.FLAG_SLOWED):
		_txt(Vector2(14, y), "Your sails are torn!", 15, C.PICK_COLORS[C.Pick.CHAIN])
		y += 21
	if me.flag(Sim.FLAG_HARBOR) and int(f[View.S_DOCKED]) < 0 and me.alive():
		_txt(Vector2(14, y), "Harbour: slow down " + ("for repairs" if game.mission else "to dock"), 15, Color(0.7, 1.0, 0.85))


func _draw_touch_host(sz: Vector2) -> void:
	var cx := sz.x * 0.5
	var line := "Playing on your own"
	if not game.solo:
		var ips: Array = game.ip_list
		line = "Everyone else: join \"%s\"" % Net.host_name if not ips.is_empty() else "No Wi-Fi! Join a Wi-Fi network or turn on your hotspot."
		if not ips.is_empty():
			_txt_c(cx, 84, "or type  %s" % ips[0], 15, Color(1, 1, 1, 0.75))
	_txt_c(cx, 62, line, 17, GOLD)
	_txt_c(cx, 106, "%d of %d ships.  %s" % [view.ships.size(), C.MAX_SHIPS, C.MODE_SHORT[view.mode]], 15)


func _draw_round_header(sz: Vector2) -> void:
	var cx := sz.x * 0.5
	if view.state != C.Round.WARMUP and not (Touch.on and view.state == C.Round.ENDED):
		_draw_mode_status(sz)
	match view.state:
		C.Round.WARMUP:
			_txt_c(cx, 36, "WARM-UP", 26, Color(0.7, 1.0, 0.85))
			if not game.is_host:
				_txt_c(cx, 60, "Next round: " + C.MODE_SHORT[view.mode], 17, GOLD)
		C.Round.COUNTDOWN:
			var n := ceili(view.round_t)
			_txt_c(cx, sz.y * 0.42, str(n) if n > 0 else "FIRE!", 110, Color("ffd23f"))
			_txt_c(cx, 36, "Get ready...", 24)
		C.Round.PLAYING:
			var t := maxi(0, int(view.round_t))
			var col := Color.WHITE if t > 30 else (Color("ff5a4a") if t % 2 == 0 else Color.WHITE)
			_txt_c(cx, 40, "%d:%02d" % [t / 60, t % 60], 34, col)
		C.Round.ENDED:
			if game.mission == null:
				_txt_c(cx, 40, "ROUND OVER", 30, GOLD)


func _draw_ship_panel(me: View.VShip) -> void:
	var r := Rect2(16, 16, 330, 172)
	_panel(r)
	var col := view.ship_color(me)
	draw_rect(Rect2(r.position + Vector2(12, 12), Vector2(14, 14)), col)
	_txt(r.position + Vector2(34, 26), me.name, 18, Color.WHITE)
	var f := me.f
	var hp: float = f[View.S_HP]
	var mhp: float = f[View.S_MAXHP]
	_txt(r.position + Vector2(12, 52), "HULL", 14, Color(1, 1, 1, 0.7))
	_bar(Rect2(r.position + Vector2(62, 40), Vector2(200, 12)), hp / maxf(mhp, 1.0), Color("5fd35f") if hp > mhp * 0.4 else Color("ff4b3b"), int(mhp / 25.0))
	_txt(r.position + Vector2(270, 52), "%d" % ceili(hp), 14)
	_txt(r.position + Vector2(12, 80), "GOLD", 14, Color(1, 1, 1, 0.7))
	_txt(r.position + Vector2(62, 82), str(f[View.S_GOLD]), 24 + int(_gold_pop * 6.0), GOLD)
	if me.stats.size() > 2 and game.mission == null:
		_txt(r.position + Vector2(170, 80), "worth %d" % me.worth(), 14, Color(1, 1, 1, 0.6))
	# Sails: three little sail icons.
	_txt(r.position + Vector2(12, 112), "SAIL", 14, Color(1, 1, 1, 0.7))
	for i in 3:
		var on: bool = i < game.sail
		var p := r.position + Vector2(62 + i * 22, 96)
		draw_rect(Rect2(p, Vector2(16, 18)), C.SAIL if on else Color(1, 1, 1, 0.12))
		if on:
			draw_rect(Rect2(p + Vector2(0, 7), Vector2(16, 3)), col)
	_txt(r.position + Vector2(132, 112), "%s / %s" % [Settings.key_name("sail_up"), Settings.key_name("sail_down")], 13, Color(1, 1, 1, 0.5))
	# Reloads.
	var kl := Settings.key_name("fire_port").left(4)
	var kr := Settings.key_name("fire_starboard").left(5)
	_txt(r.position + Vector2(12, 142), kl, 15, Color(1, 1, 1, 0.8))
	var kx := 20.0 + kl.length() * 9.0
	_bar(Rect2(r.position + Vector2(kx, 131), Vector2(140 - kx, 10)), f[View.S_RL], Color("ffb02e") if f[View.S_RL] < 1.0 else Color("ffe08a"))
	_bar(Rect2(r.position + Vector2(160, 131), Vector2(110, 10)), f[View.S_RR], Color("ffb02e") if f[View.S_RR] < 1.0 else Color("ffe08a"))
	_txt(r.position + Vector2(278, 142), kr, 15, Color(1, 1, 1, 0.8))
	_txt(r.position + Vector2(12, 164), "left (port) guns", 12, Color(1, 1, 1, 0.45))
	_txt(r.position + Vector2(160, 164), "right (starboard) guns", 12, Color(1, 1, 1, 0.45))
	# Status line under the panel: cargo, powerup, kegs.
	var y := r.end.y + 26
	if me.flag(Sim.FLAG_CARGO):
		var from: int = f[View.S_CARGO_FROM]
		var dest: String = "either port" if from == -2 else WorldMap.PORT_NAMES[1 - from]
		var clean: int = me.stats[11] if me.stats.size() > 11 else 0
		_txt(Vector2(22, y), "CARGO aboard: deliver to %s%s" % [dest, ("  (clean run x%d)" % clean) if clean > 0 else ""], 16, Color("e8c890"))
		y += 24
	var power: int = f[View.S_POWER]
	if power >= 0:
		_txt(Vector2(22, y), C.PICK_NAMES[power].to_upper(), 16, C.PICK_COLORS[power])
		_bar(Rect2(Vector2(170, y - 11), Vector2(120, 8)), f[View.S_POWER_T] / C.POWER_TIME.get(power, 10.0), C.PICK_COLORS[power])
		y += 24
	if f[View.S_MINES] > 0:
		_txt(Vector2(22, y), "POWDER KEGS x%d  [%s] to drop" % [f[View.S_MINES], Settings.key_name("drop_mine")], 16, Color("ff8a7a"))
		y += 24
	if me.flag(Sim.FLAG_SLOWED):
		_txt(Vector2(22, y), "CHAIN SHOT! Your sails are torn", 16, C.PICK_COLORS[C.Pick.CHAIN])
		y += 24
	if game.mission and game.mission.ship_ammo >= 0 and power < 0:
		_txt(Vector2(22, y), "Loaded: " + C.PICK_NAMES[game.mission.ship_ammo], 15, C.PICK_COLORS[game.mission.ship_ammo])
		y += 24
	if me.flag(Sim.FLAG_HARBOR) and int(f[View.S_DOCKED]) < 0 and me.alive():
		_txt(Vector2(22, y), "Safe harbour: slow down inside the ring " + ("for repairs" if game.mission else "to dock"), 15, Color(0.7, 1.0, 0.85))


## Team scores or the boss's health, under the clock.
func _draw_mode_status(sz: Vector2) -> void:
	var cx := sz.x * 0.5
	if game.mission:
		_draw_mission_status(sz)
		return
	match view.mode:
		C.Mode.TEAMS:
			var w := 150.0
			for side in 2:
				var x := cx - 40 - w if side == 0 else cx + 40
				var r := Rect2(x, 52, w, 34)
				draw_rect(r, Color(C.side_color(side), 0.35))
				draw_rect(r, C.side_color(side), false, 2.0)
				var score := view.score_a if side == 0 else view.score_b
				_txt_c(r.get_center().x, 79, str(score), 26, Color.WHITE)
				_txt_c(r.get_center().x, 104, C.side_text(C.SIDE_NAMES[side]), 13, C.side_color(side).lightened(0.3))
			var me := view.me()
			if me and me.side() >= 0:
				_txt_c(cx, 130, "You sail for the %s" % C.side_text(C.SIDE_NAMES[me.side()]), 14, C.side_color(me.side()).lightened(0.3))
		_ when C.is_boss_mode(view.mode):
			_draw_boss_bar(sz, 58.0)
			# Fleet lives as little ship pips.
			var lives := view.score_a
			var shown := mini(lives, 40)
			var px := cx - shown * 5.0
			for i in shown:
				draw_rect(Rect2(px + i * 10, 108, 7, 9), C.SAIL)
				draw_rect(Rect2(px + i * 10, 114, 7, 3), C.HULL)
			_txt_c(cx, 136, "Fleet ships left: %d" % lives, 14, Color(1, 1, 1, 0.75))


func _draw_boss_bar(sz: Vector2, y: float) -> void:
	var cx := sz.x * 0.5
	var bk := view.boss_kind()
	var bcol: Color = C.BOSS_COLORS[bk]
	var bname: String = C.BOSS_NAMES[bk].to_upper()
	var k := view.boss()
	var w := minf(520.0, sz.x - (740.0 if not Touch.on else 690.0))
	var frac := 0.0
	if k:
		frac = k.f[View.S_HP] / maxf(1.0, k.f[View.S_MAXHP])
	_bar(Rect2(cx - w * 0.5, y, w, 16), frac, bcol, 10)
	var nm := bname if k == null or k.name in C.BOSS_NAMES else "%s  (%s)" % [bname, k.name]
	if k and k.special_on():
		nm += ["  -  dived!", "  -  PHANTOM!", "  -  CHARGING!", "  -  FRENZY!"][bk]
	_txt_c(cx, y + 40, nm, 16, bcol)


## Campaign: the goal, how it's going, and how many ships you have left.
func _draw_mission_status(sz: Vector2) -> void:
	var m: Mission = game.mission
	var cx := sz.x * 0.5
	var y := 66.0
	if view.state == C.Round.ENDED:
		return
	_txt_c(cx, y, Mission.goal_text(m.spec), 17, GOLD)
	y += 24
	if C.is_boss_mode(view.mode):
		_draw_boss_bar(sz, y - 8)
		y += 56
	var progress := m.progress()
	if progress != "":
		_txt_c(cx, y, progress, 17)
		y += 24
	if m.goal_type() == "defend":
		var w := 260.0
		_bar(Rect2(cx - w * 0.5, y - 6, w, 12), m.port_hp / C.PORT_HP, Color("5fd35f") if m.port_hp > C.PORT_HP * 0.35 else Color("ff4b3b"), 5)
		_txt_c(cx, y + 24, WorldMap.PORT_NAMES[0], 14, Color(1, 1, 1, 0.8))
		y += 46
	var x := cx - m.lives * 11.0
	for i in m.lives:
		draw_rect(Rect2(x + i * 22, y - 10, 16, 9), C.SAIL)
		draw_rect(Rect2(x + i * 22, y, 16, 5), C.HULL_LIGHT)


## A gust sock at the top: which way the storm is about to shove you, and how hard.
func _draw_wind(sz: Vector2) -> void:
	if view.weather != C.Weather.STORM or view.state != C.Round.PLAYING:
		return
	var at := Vector2(sz.x - 340, sz.y - 84) if not Touch.on else Vector2(sz.x - 278, 104)
	var w := C.wind(view.render_t)
	var dir := w.normalized()
	var k := w.length() / C.STORM_WIND
	draw_circle(at, 30.0, PANEL)
	draw_arc(at, 30.0, 0.0, TAU, 32, EDGE, 2.0)
	var tip := at + dir * (8.0 + 18.0 * k)
	draw_line(at - dir * 14.0, tip, Color.WHITE, 3.0)
	draw_colored_polygon(PackedVector2Array([tip + dir * 7.0, tip + dir.orthogonal() * 7.0, tip - dir.orthogonal() * 7.0]), Color("ff9a1e") if k > 0.7 else Color.WHITE)
	_txt_c(at.x, at.y + 50, "WIND", 13, Color(1, 1, 1, 0.8))


## The first mate: orders in the campaign, and tips for beginners anywhere (see Guide).
func _draw_radio(sz: Vector2) -> void:
	var text: String = game.guide.text if game.guide else ""
	var since: float = game.guide.text_t if game.guide else 0.0
	if is_talking():
		text = _radio[0]
		since = _radio_t
	if text == "" or view.state == C.Round.ENDED:
		return
	var w := minf(640.0, sz.x - 400.0 if not Touch.on else sz.x - 570.0)
	if not shop_rects.is_empty():
		w = minf(w, SHOP_W)     # any wider and it'd cover the pointer
	var lines := _wrapped(text, 17, w - 100.0)
	var h := maxf(74.0, 34.0 + lines.size() * 22.0)
	var slide := (1.0 - minf(1.0, since * 5.0)) * 40.0
	var r := Rect2(24 if not Touch.on else 222, sz.y - h - 24 + slide, w, h)
	if not shop_rects.is_empty():
		r.position = Vector2(shop_rects[0].position.x - 14, sz.y - 200 - h + slide)     # above the shop
	elif view.state == C.Round.WARMUP and not Touch.on:
		r.position.y -= 108.0     # above the controls
	_panel(r)
	# The first mate: a small face under a big bandana.
	var f := r.position + Vector2(38, h * 0.5)
	var talk := 2.0 + 2.5 * absf(sin(since * 13.0)) if since < text.length() * 0.03 else 1.5
	draw_circle(f, 21.0, Color("8a5a3c"))
	draw_rect(Rect2(f + Vector2(-21, -20), Vector2(42, 13)), Color("c8423a"))
	for i in 3:
		draw_circle(f + Vector2(-12 + i * 12, -14), 2.0, Color.WHITE)
	draw_circle(f + Vector2(-7, 0), 2.6, Color.BLACK)
	draw_circle(f + Vector2(7, 0), 2.6, Color.BLACK)
	draw_rect(Rect2(f + Vector2(-6, 9), Vector2(12, talk)), Color("3a1a14"))
	draw_circle(f + Vector2(21, 6), 3.0, GOLD)
	_txt(r.position + Vector2(76, 21), "FIRST MATE", 13, GOLD)
	var left := int(since * 60.0)
	for i in lines.size():
		_txt(r.position + Vector2(76, 43 + i * 22), lines[i].left(maxi(0, left)), 17)
		left -= lines[i].length()


func _wrapped(text: String, fs: int, width: float) -> Array:
	var out := []
	var line := ""
	for word in text.split(" "):
		var trial := word if line == "" else line + " " + word
		if line != "" and FONT.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
			out.append(line)
			line = word
		else:
			line = trial
	out.append(line)
	return out


func _draw_coins() -> void:
	for c in _coins:
		if c[1] > 0.0:
			continue
		var k: float = c[2] / 0.55
		var p: Vector2 = c[0].lerp(Vector2(90, 90), k * k) - Vector2(0, sin(k * PI) * 60.0)
		draw_circle(p, 6.0, Color("a87a10"))
		draw_circle(p, 4.5, GOLD)


func _draw_pause(sz: Vector2) -> void:
	draw_rect(Rect2(Vector2.ZERO, sz), Color(0, 0, 0, 0.55))
	var c := sz * 0.5
	_txt_c(c.x, c.y - 60, "PAUSED", 54, GOLD)
	_txt_c(c.x, c.y, "[ESC]  carry on", 22)
	if game.mission:
		_txt_c(c.x, c.y + 34, "[R]  start the mission again", 22)
	_txt_c(c.x, c.y + (68 if game.mission else 34), "[BACKSPACE]  leave", 22)


func _draw_mission_results(sz: Vector2) -> void:
	var res := view.results
	var won: bool = res.get("won", false)
	var c := sz * 0.5
	draw_rect(Rect2(Vector2.ZERO, sz), Color(0, 0, 0, 0.35))
	var r := Rect2(c.x - 390, c.y - 270, 780, 540)
	draw_rect(r, Color(0.03, 0.06, 0.08, 0.93))
	_panel(r)
	_txt_c(c.x, r.position.y + 64, "MISSION COMPLETE!" if won else "MISSION FAILED", 48, GOLD if won else Color("ff6a5a"))
	var stars: Array = res.get("stars", [false, false, false])
	var y := r.position.y + 100
	if won:
		var why := ["You won", "No ship lost", "Within %s" % CampaignScreen._clock(res.par)]
		for i in 3:
			var x := c.x + (i - 1) * 200.0
			var pop := clampf((results_t - 0.4 - i * 0.4) * 4.0, 0.0, 1.0)     # they land one at a time
			MenuKit.star(self, Vector2(x, y + 40), 34.0, false)
			if stars[i] and pop > 0.0:
				MenuKit.star(self, Vector2(x, y + 40), 34.0 * (1.0 + (1.0 - pop) * 1.6), true)
			_txt_c(x, y + 98, why[i], 15, Color.WHITE if stars[i] else Color(1, 1, 1, 0.45))
	else:
		_txt_c(c.x, y + 34, res.get("why", ""), 24)
		_txt_c(c.x, y + 72, _advice(), 16, Color("e8d8b0"))
	y += 150
	# Your battle report, and what you were paid.
	var mine := []
	for row in res.get("report", []):
		if row[0] == view.my_id:
			mine = row
	if not mine.is_empty():
		var rows := [["Time", CampaignScreen._clock(res.time)], ["Ships sunk", str(mine[7])], ["Shots fired", str(mine[3])],
			["Accuracy", _accuracy(mine)], ["Damage dealt", str(mine[5])], ["Damage taken", str(mine[6])]]
		for i in rows.size():
			_txt(Vector2(r.position.x + 50, y + i * 30), rows[i][0], 18, Color(1, 1, 1, 0.7))
			_txt(Vector2(r.position.x + 220, y + i * 30), rows[i][1], 18)
	var total := 0
	var shown := clampf((results_t - 1.6) / 1.2, 0.0, 1.0)
	for i in game.payout.size():
		var line: Array = game.payout[i]
		total += line[1]
		_txt(Vector2(c.x + 40, y + i * 30), line[0], 18, Color(1, 1, 1, 0.7))
		_txt(Vector2(c.x + 270, y + i * 30), "+%d" % line[1], 18, GOLD)
	if not game.payout.is_empty():
		_txt(Vector2(c.x + 40, y + 130), "Gold:  %d" % (Profile.gold - total + int(total * shown)), 28, GOLD)
	var keys := "[ENTER] continue      [R] play it again" if won else "[ENTER] try again      [ESC] back to port, to improve your ship"
	if results_t > 1.0 and not Touch.on:
		_txt_c(c.x, r.end.y - 22, keys, 18, GOLD)


## One useful suggestion after a loss, based on what went wrong.
func _advice() -> String:
	var m: Mission = game.mission
	if m.goal_type() == "defend" and m.port_hp <= 0.0:
		return "Meet the raiders early, before they line up on the port."
	if m.goal_type() == "escort" and m.lives > 0:
		return "Stay close to the merchants. Sink whoever is shooting at them first."
	if m.lives <= 0:
		return "Head home to repair before you're in trouble, and spend your gold on a stronger hull."
	return "Faster sails or more cannons would help. Spend your gold in the shipyard."


static func _accuracy(row: Array) -> String:
	return "%d%%" % int(100.0 * row[4] / row[3]) if row[3] > 0 else "-"


## Everyone's numbers for the round, to talk over (or screenshot) afterwards.
func _draw_report(sz: Vector2) -> void:
	var rows: Array = view.results.get("report", [])
	var step := minf(27.0, (sz.y - 150.0) / maxf(1.0, rows.size()))
	var h := 104.0 + rows.size() * step
	var w := 1010.0
	var r := Rect2(sz.x * 0.5 - w * 0.5, maxf(8.0, sz.y * 0.5 - h * 0.5), w, h)
	draw_rect(r, Color(0.03, 0.06, 0.08, 0.95))
	_panel(r)
	_txt_c(sz.x * 0.5, r.position.y + 34, "BATTLE REPORT", 26, GOLD)
	var heads := [["Pirate", 46], ["Shots", 270], ["Hits", 350], ["Accuracy", 420], ["Dealt", 520], ["Taken", 600], ["Sinks", 685], ["Sunk", 760], ["Trades", 830], ["Worth", 920]]
	for c in heads:
		_txt(r.position + Vector2(c[1], 64), c[0], 15, Color(1, 1, 1, 0.6))
	for i in rows.size():
		var d: Array = rows[i]
		var y := r.position.y + 90 + i * step
		var col := GOLD if d[0] == view.my_id else Color.WHITE
		draw_rect(Rect2(r.position.x + 22, y - 13, 14, 14), view.team_color(d[2]))
		_txt(Vector2(r.position.x + 46, y), d[1], 16, col)
		var vals := [str(d[3]), str(d[4]), _accuracy(d), str(d[5]), str(d[6]), str(d[7]), str(d[8]), str(d[9]), str(d[10])]
		for k in vals.size():
			_txt(Vector2(r.position.x + heads[k + 1][1], y), vals[k], 16, col)


## The boss player's panel: health and the three abilities.
func _draw_boss_panel(me: View.VShip) -> void:
	var bk := view.boss_kind()
	var bcol: Color = C.BOSS_COLORS[bk]
	var r := Rect2(16, 16, 360, 172)
	_panel(r)
	draw_rect(Rect2(r.position + Vector2(12, 12), Vector2(14, 14)), bcol)
	_txt(r.position + Vector2(34, 26), "YOU ARE %s" % C.BOSS_NAMES[bk].to_upper(), 18, bcol)
	var f := me.f
	var hp: float = f[View.S_HP]
	var mhp: float = f[View.S_MAXHP]
	_txt(r.position + Vector2(12, 52), "BODY", 14, Color(1, 1, 1, 0.7))
	_bar(Rect2(r.position + Vector2(62, 40), Vector2(200, 12)), hp / maxf(mhp, 1.0), bcol, 10)
	_txt(r.position + Vector2(270, 52), "%d" % ceili(hp), 14)
	var abilities := [
		[Settings.key_name("fire_port"), C.BOSS_ABILITIES[bk][0], f[View.S_RL]],
		[Settings.key_name("fire_starboard"), C.BOSS_ABILITIES[bk][1], f[View.S_RR]],
		[Settings.key_name("drop_mine"), C.BOSS_ABILITIES[bk][2], f[View.S_MINES] / 100.0],
	]
	for i in abilities.size():
		var y := r.position.y + 76 + i * 30
		var ready: bool = abilities[i][2] >= 0.999
		_txt(Vector2(r.position.x + 12, y + 10), abilities[i][0], 15, GOLD if ready else Color(1, 1, 1, 0.5))
		_txt(Vector2(r.position.x + 80, y + 10), abilities[i][1], 15, Color.WHITE if ready else Color(1, 1, 1, 0.5))
		_bar(Rect2(r.position.x + 236, y, 100, 10), abilities[i][2], bcol if ready else bcol.darkened(0.6))
	var y2 := r.end.y + 26
	var tips := ["W/S swim   A/D turn   Drag the whole fleet under!",
		"W/S sail   A/D turn (slowly!)   Turn side-on to fire",
		"W/S wade   A/D turn   You can walk over islands!",
		"W/S swim   A/D turn   Bite the wounded: they bleed!"]
	var tip: String = tips[bk].replace("W/S", "%s/%s" % [Settings.key_name("sail_up"), Settings.key_name("sail_down")]).replace("A/D", "%s/%s" % [Settings.key_name("steer_left"), Settings.key_name("steer_right")])
	_txt(Vector2(22, y2), tip, 15, Color(1, 1, 1, 0.7))
	if me.special_on():
		var sp := ["UNDERWATER: fast and untouchable", "PHANTOM: see-through, untouchable, sails through rock", "CHARGING: ram them!", "FRENZY: faster, bite more, every bite heals you"]
		_txt(Vector2(22, y2 + 24), sp[bk], 16, Color("9ad8ff"))


## An arrow at the screen edge pointing to where you should go next.
func _draw_pointer(me: View.VShip, sz: Vector2) -> void:
	# In port, point the way out as soon as there's cargo aboard.
	if not me.alive() or (int(me.f[View.S_DOCKED]) >= 0 and (game.mission or not me.flag(Sim.FLAG_CARGO))):
		return
	var target: Vector2
	var label := ""
	var reward := ""
	var col := Color("ffd23f")
	var k := view.boss()
	if me.is_boss():
		return
	if game.mission:
		var to: Dictionary = game.mission.pointer(me.pos) if view.state == C.Round.PLAYING else {}
		if to.is_empty():
			return
		target = to.pos
		label = to.label
		col = to.color
	elif k != null and k.alive() and not view.boss_hidden(k) and view.state == C.Round.PLAYING and not me.flag(Sim.FLAG_CARGO):
		target = k.pos
		label = "BOSS"
		col = C.BOSS_COLORS[view.boss_kind()]
	elif me.flag(Sim.FLAG_CARGO):
		var idx := view.cargo_port(me)
		target = view.map.docks[idx]
		label = WorldMap.PORT_NAMES[idx]
		if view.state == C.Round.PLAYING:
			reward = "   +%d gold" % view.cargo_pay(me)
	else:
		var idx := 0 if me.pos.distance_to(view.map.docks[0]) < me.pos.distance_to(view.map.docks[1]) else 1
		target = view.map.docks[idx]
		label = "Load cargo"
		col = Color(1, 1, 1, 0.6)
	if view.cam_rect.has_point(target):
		return
	var xf := view.get_global_transform_with_canvas()
	var centre := sz * 0.5
	var dir := (to_sheet(xf * target) - centre).normalized()
	var edge := _edge_point(centre, dir, sz, 70.0)
	if Touch.on and edge.x > sz.x - 330.0 and edge.y > sz.y - 235.0:
		edge.y = sz.y - 240.0     # above the thumb buttons
	var a := dir.angle()
	var pts := PackedVector2Array([edge + Vector2.from_angle(a) * 16, edge + Vector2.from_angle(a + 2.5) * 12, edge + Vector2.from_angle(a - 2.5) * 12])
	draw_colored_polygon(pts, col)
	var dist := int(me.pos.distance_to(target) / 10.0)
	var text := "%s %dm%s" % [label, dist, reward]
	var room := FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x * 0.5 + 18.0     # clear of the arrow
	_txt_c(edge.x - dir.x * room, edge.y - dir.y * 34 + 6, text, 14, col)


func _edge_point(c: Vector2, dir: Vector2, sz: Vector2, margin: float) -> Vector2:
	var hx := sz.x * 0.5 - margin
	var hy := sz.y * 0.5 - margin
	var k := minf(hx / maxf(absf(dir.x), 0.0001), hy / maxf(absf(dir.y), 0.0001))
	return c + dir * k


func _draw_shop(me: View.VShip, sz: Vector2) -> void:
	var docked: int = me.f[View.S_DOCKED]
	var w := SHOP_W
	var cx := sz.x * 0.5 if Touch.on else minf(sz.x * 0.5, sz.x - 310.0 - w * 0.5)     # make room for the minimap when the text is big
	var r := Rect2(cx - w * 0.5, sz.y - 190, w, 150)
	_panel(r)
	_txt_c(cx, r.position.y + 26, "%s SHIPWRIGHT  (%s)" % [WorldMap.PORT_NAMES[docked].to_upper(), "tap to buy" if Touch.on else "press 1-4 or click"], 17, Color("e8d8b0"))
	var gold: int = me.f[View.S_GOLD]
	var levels := [0, 0, 0, 0]
	if me.stats.size() > 9:
		levels = [me.stats[6], me.stats[7], me.stats[8], me.stats[9]]
	for i in 4:
		var cr := Rect2(r.position + Vector2(14 + i * 146, 40), Vector2(134, 98))
		shop_rects.append(cr)
		var lv: int = levels[i]
		var maxed := lv >= C.UPGRADE_MAX
		var cost: int = 0 if maxed else C.UPGRADE_COST[lv]
		var can := not maxed and gold >= cost and view.state == C.Round.PLAYING
		draw_rect(cr, Color(1, 1, 1, 0.08) if can else Color(0, 0, 0, 0.3))
		draw_rect(cr, GOLD if can else Color(1, 1, 1, 0.2), false, 2.0)
		_txt(cr.position + Vector2(8, 22), C.UP_NAMES[i] if Touch.on else "%d  %s" % [i + 1, C.UP_NAMES[i]], 17, Color.WHITE if can else Color(1, 1, 1, 0.5))
		for k in C.UPGRADE_MAX:
			draw_rect(Rect2(cr.position + Vector2(10 + k * 18, 32), Vector2(14, 8)), Color("9fffb0") if k < lv else Color(1, 1, 1, 0.15))
		_txt(cr.position + Vector2(8, 64), C.UP_DESC[i], 12, Color(1, 1, 1, 0.6))
		_txt(cr.position + Vector2(8, 88), "MAX" if maxed else "%d gold" % cost, 16, GOLD if can else Color(1, 1, 1, 0.4))
	if view.state != C.Round.PLAYING:
		_txt_c(cx, r.end.y + 22, "The shop opens when the round starts", 14, Color(1, 1, 1, 0.6))


func shop_hit(p: Vector2) -> int:
	for i in shop_rects.size():
		if shop_rects[i].has_point(to_sheet(p)):
			return i
	return -1


func _draw_feed(sz: Vector2) -> void:
	var y := 30.0 if not Touch.on else 154.0     # on phones the minimap is up here
	for f in _feed.slice(0, 3) if Touch.on else _feed:
		var a := clampf((8.0 - f.t) / 1.0, 0.0, 1.0)
		var w := FONT.get_string_size(f.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		_txt(Vector2(sz.x - w - 20, y), f.text, 15, Color(f.color.lightened(0.2), a))
		y += 22


func _sorted_ships() -> Array:
	var list := view.ships.values()
	list.sort_custom(func(a, b): return a.worth() > b.worth())
	return list


func _draw_leaders(sz: Vector2) -> void:
	var list := _sorted_ships()
	var hunters := C.is_boss_mode(view.mode) and view.state != C.Round.WARMUP
	if hunters:
		list = list.filter(func(v): return not v.is_boss())
		list.sort_custom(func(a, b): return _dmg(a) > _dmg(b))
	var y := 200.0
	_txt(Vector2(sz.x - 220, y), "TOP BOSS HUNTERS" if hunters else "RICHEST PIRATES", 14, Color(1, 1, 1, 0.55))
	y += 22
	for i in mini(5, list.size()):
		var v: View.VShip = list[i]
		var col := view.ship_color(v)
		draw_rect(Rect2(sz.x - 220, y - 11, 10, 10), col)
		var nm: String = v.name
		_txt(Vector2(sz.x - 204, y), "%d. %s" % [i + 1, nm.left(13)], 15, Color.WHITE if v.id != view.my_id else GOLD)
		_txt(Vector2(sz.x - 64, y), str(_dmg(v) if hunters else v.worth()), 15, Color("ff9ab0") if hunters else GOLD)
		y += 20
	var my_rank := list.find(view.me())
	if my_rank >= 5:
		_txt(Vector2(sz.x - 204, y + 4), "%d. You" % (my_rank + 1), 15, GOLD)


static func _dmg(v: View.VShip) -> int:
	return v.stats[12] if v.stats.size() > 12 else 0


func _draw_minimap(sz: Vector2) -> void:
	var w := 280.0 if not Touch.on else 204.0
	var h := w * C.MAP_H / C.MAP_W
	var r := Rect2(sz.x - w - 16, sz.y - h - 16, w, h) if not Touch.on else Rect2(sz.x - w - 12, 12, w, h)
	minimap_rect = r
	draw_rect(r, Color(0.03, 0.2, 0.24, 0.85))
	draw_rect(r, EDGE, false, 2.0)
	var k := w / C.MAP_W
	for isl in view.map.islands:
		draw_circle(r.position + isl.pos * k, maxf(2.0, isl.r * k), Color("c9b070"))
	for i in view.map.docks.size():
		var d := r.position + view.map.docks[i] * k
		draw_rect(Rect2(d - Vector2(4, 4), Vector2(8, 8)), Color("b0452f") if i == 0 else Color("4a6fb0"))
		draw_arc(d, C.HARBOR_RADIUS * k, 0.0, TAU, 16, Color(0.6, 1.0, 0.8, 0.3), 1.0)
	for pk in view.pickups.values():
		if pk.type == C.Pick.CHEST:
			draw_rect(Rect2(r.position + pk.pos * k - Vector2(3, 3), Vector2(6, 6)), GOLD)
		elif pk.type == C.Pick.CARGO:
			draw_rect(Rect2(r.position + pk.pos * k - Vector2(1.5, 1.5), Vector2(3, 3)), Color("e8c890"))
	var t := Time.get_ticks_msec() / 1000.0
	for v in view.ships.values():
		if not v.has_data or not v.alive() or not view.in_sight_ship(v):
			continue
		var p: Vector2 = r.position + v.pos * k
		if v.is_boss():
			var pulse := 5.0 + 1.5 * sin(t * 6.0)
			draw_circle(p, pulse, Color(C.BOSS_COLORS[view.boss_kind()], 0.35 if v.special_on() else 1.0))
			draw_arc(p, pulse + 2.0, 0.0, TAU, 16, Color(1, 1, 1, 0.6), 1.0)
			continue
		if v.flag(Sim.FLAG_WANTED):
			view._draw_skull(p - Vector2(5, 5), 2.0, self)
			continue
		if v.id == view.my_id:
			var s := 4.0 if int(t * 4.0) % 2 == 0 else 3.0
			draw_rect(Rect2(p - Vector2(s, s), Vector2(s * 2, s * 2)), Color.WHITE)
		else:
			draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), view.ship_color(v))
	# The camera's view.
	var cr := Rect2(r.position + view.cam_rect.position * k, view.cam_rect.size * k).intersection(r)
	draw_rect(cr, Color(1, 1, 1, 0.35), false, 1.0)


func _draw_host_panel(sz: Vector2) -> void:
	var ips: Array = game.ip_list
	var lines := [
		"SOLO BATTLE    Change anything you like, then start" if game.solo else "YOU ARE THE HOST    Players join with IP:  %s" % (", ".join(ips) if not ips.is_empty() else "(no network found)"),
		"Ships: %d / %d   (bots: %d)      [+] / [-] add or remove bots" % [view.ships.size(), C.MAX_SHIPS, game.bot_count()],
		"Mode: %s   [G] to change%s" % [C.MODE_SHORT[view.mode],
			("      Boss: %s  [K]" % ("computer" if game.boss_ai() else "random player")) if C.is_boss_mode(view.mode) else ""],
		C.MODE_HELP[view.mode],
		"Weather: %s  [V]        Bots: %s  [B]" % [C.WEATHER_NAMES[game.sim.weather_pick], C.SKILL_NAMES[game.sim.bot_skill]],
		"Round length: %d min  [R] to change      Press [ENTER] to START THE ROUND" % game.round_minutes(),
	]
	var r := Rect2(sz.x * 0.5 - 440, 96 if sz.x > 1570 else 236, 880, 170)
	_panel(r)
	for i in lines.size():
		_txt_c(sz.x * 0.5, r.position.y + 26 + i * 26, lines[i], 16, GOLD if i == 5 else (Color("ff9ab0") if i == 2 else (Color(1, 1, 1, 0.65) if i == 3 else Color.WHITE)))


func _draw_controls_help(sz: Vector2) -> void:
	var lines := [
		"%s / %s   raise / lower sail      %s / %s   steer" % [Settings.key_name("sail_up"), Settings.key_name("sail_down"), Settings.key_name("steer_left"), Settings.key_name("steer_right")],
		"%s / left click   fire LEFT (port) guns     %s / right click   fire RIGHT (starboard) guns" % [Settings.key_name("fire_port"), Settings.key_name("fire_starboard")],
		"%s  drop powder keg      1-4  buy upgrades when docked      %s  scores      N  music      F11  fullscreen" % [Settings.key_name("drop_mine"), Settings.key_name("scores")],
		"Earn gold: carry cargo port to port, sink rivals, scoop up floating loot",
	]
	var y := sz.y - 24.0 - lines.size() * 22.0
	for i in lines.size():
		_txt(Vector2(24, y + i * 22), lines[i], 15, Color(1, 1, 1, 0.75) if i < 3 else Color("e8c890"))


func _draw_banners(sz: Vector2) -> void:
	var y := sz.y * 0.28
	for b in _banners:
		var t: float = b.t
		var scale := 1.0 + maxf(0.0, 0.25 - t) * 2.0   # punch in
		var a := clampf((3.2 - t) / 0.5, 0.0, 1.0)
		var base := 34 if b.big else 22
		var wide := FONT.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, base).x
		var fs := int(base * minf(1.0, (sz.x - 40.0) / wide) * scale)     # long ones shrink to fit
		_txt_c(sz.x * 0.5, y, b.text, fs, Color(b.color, a))
		y += fs + 12


func _draw_scoreboard(sz: Vector2) -> void:
	var list := _sorted_ships()
	var w := 860.0
	var h := 90.0 + list.size() * 26.0
	var r := Rect2(sz.x * 0.5 - w * 0.5, sz.y * 0.5 - h * 0.5, w, h)
	_panel(r)
	var cols := [["Pirate", 50], ["Worth", 330], ["Gold", 420], ["Sinks", 500], ["Sunk", 580], ["Trades", 660], ["Upgrades", 750]]
	for c in cols:
		_txt(r.position + Vector2(c[1], 36), c[0], 15, Color(1, 1, 1, 0.6))
	var y := r.position.y + 66
	for i in list.size():
		var v: View.VShip = list[i]
		var st := v.stats
		draw_rect(Rect2(r.position.x + 24, y - 13, 14, 14), view.ship_color(v))
		var nm: String = ("%d. %s" % [i + 1, v.name]) + ("  (bot)" if v.bot else ("  (away)" if v.away() and v.id != view.my_id else ""))
		var c := GOLD if v.id == view.my_id else Color.WHITE
		_txt(Vector2(r.position.x + 50, y), nm, 16, c)
		if st.size() > 10:
			var vals := [st[1] + st[2], st[1], st[3], st[4], st[5], st[6] + st[7] + st[8] + st[9]]
			for k in vals.size():
				_txt(Vector2(r.position.x + cols[k + 1][1], y), str(vals[k]), 16, c)
			if st[10] >= C.WANTED_AT:
				view._draw_skull(Vector2(r.position.x + 8, y - 12), 2.0, self)
		y += 26


func _draw_results(sz: Vector2) -> void:
	var res := view.results
	if res.is_empty():
		return
	var w := 900.0
	var r := Rect2(sz.x * 0.5 - w * 0.5, sz.y * 0.5 - 230, w, 460)
	draw_rect(r, Color(0.03, 0.06, 0.08, 0.95))
	_panel(r)
	var winner: String = res.get("winner", "")
	if winner != "":
		var ws: int = res.get("winner_side", -1)
		var wcol := GOLD
		if res.get("mode", 0) == C.Mode.TEAMS and ws >= 0:
			wcol = C.side_color(ws).lightened(0.3)
		elif C.is_boss_mode(res.get("mode", 0)) and ws == 1:
			wcol = C.BOSS_COLORS[C.boss_kind(res.get("mode", 0))]
		_txt_c(sz.x * 0.5, r.position.y - 24, C.side_text(winner), 40, wcol)
		var sc: Array = res.get("scores", [])
		if res.get("mode", 0) == C.Mode.TEAMS and sc.size() == 2:
			_txt_c(sz.x * 0.5, r.position.y - 66, "%s %d  -  %d Blue" % ["Orange" if Settings.colorblind else "Red", sc[0], sc[1]], 22, Color.WHITE)
	_txt_c(sz.x * 0.5, r.position.y + 48, "THE RICHEST PIRATES ON THE SEA", 30, GOLD)
	var podium: Array = res.get("podium", [])
	var heights := [150.0, 110.0, 80.0]
	var xs := [0.0, -220.0, 220.0]
	var medal := [Color("ffd23f"), Color("d0d6e0"), Color("d08a4a")]
	for i in podium.size():
		var p: Array = podium[i]
		var cx: float = sz.x * 0.5 + xs[i]
		var base := r.position.y + 290
		var blk := Rect2(cx - 90, base - heights[i], 180, heights[i])
		draw_rect(blk, Color(medal[i], 0.25))
		draw_rect(blk, medal[i], false, 2.0)
		_txt_c(cx, base - heights[i] + 40, ["1st", "2nd", "3rd"][i], 28, medal[i])
		draw_rect(Rect2(cx - 8, base - heights[i] - 52, 16, 16), view.team_color(p[2]))
		_txt_c(cx, base - heights[i] - 14, p[1], 20, Color.WHITE)
		_txt_c(cx, base - heights[i] + 70, "%d gold" % p[3], 18, GOLD)
	var awards: Array = res.get("awards", [])
	var y := r.position.y + 330
	for i in awards.size():
		var a: Array = awards[i]
		var col := i % 2
		var x := r.position.x + 40 + col * 430
		var yy := y + (i / 2) * 50
		_txt(Vector2(x, yy), a[0], 18, Color("e8d8b0"))
		_txt(Vector2(x, yy + 22), "%s  (%s: %d)" % [a[2], a[1], a[4]], 15, Color(1, 1, 1, 0.75))
	if Touch.on:
		if not game.is_host:
			_txt_c(sz.x * 0.5, r.end.y - 14, "Waiting for the host...", 15, Color(1, 1, 1, 0.6))
	elif game.is_host:
		_txt_c(sz.x * 0.5, r.end.y - 14, "[ENTER] play again      hold [%s] for the battle report" % Settings.key_name("scores"), 16, GOLD)
	else:
		_txt_c(sz.x * 0.5, r.end.y - 14, "Waiting for the host...      hold [%s] for the battle report" % Settings.key_name("scores"), 15, Color(1, 1, 1, 0.6))
