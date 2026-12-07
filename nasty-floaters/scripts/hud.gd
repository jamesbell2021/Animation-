class_name Hud
extends Control
## Everything drawn on top of the world in screen space: health, gold, reloads, the shop,
## kill feed, banners, minimap, scoreboard and the end-of-round podium.

const FONT := preload("res://fonts/DotGothic16-Regular.ttf")
const PANEL := Color(0.04, 0.08, 0.1, 0.78)
const EDGE := Color(0.85, 0.72, 0.45, 0.9)
const GOLD := Color("ffd23f")

var view: View
var game: Node                 # Game: is_host, spectator, sail target, bots, ip list
var show_scores := false
var shop_rects: Array[Rect2] = []
var minimap_rect := Rect2()

var _feed: Array = []          # {text, color, t}
var _banners: Array = []       # {text, color, t, big}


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


func _process(delta: float) -> void:
	size = get_viewport_rect().size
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
	var sz := size
	var me := view.me()
	shop_rects.clear()
	_draw_round_header(sz)
	_draw_feed(sz)
	_draw_leaders(sz)
	_draw_minimap(sz)
	if me and me.has_data:
		if me.is_boss():
			_draw_boss_panel(me)
		else:
			_draw_ship_panel(me)
		_draw_pointer(me, sz)
		if me.alive() and int(me.f[View.S_DOCKED]) >= 0:
			_draw_shop(me, sz)
		if not me.alive() and not me.is_boss():
			_txt_c(sz.x * 0.5, sz.y * 0.5 + 70, "Respawning in %d..." % ceili(me.f[View.S_RESPAWN]), 26, Color("e8d8b0"))
			if C.is_boss_mode(view.mode) and view.state == C.Round.PLAYING:
				_txt_c(sz.x * 0.5, sz.y * 0.5 + 100, "The fleet has %d ships left" % view.score_a, 18, Color("ff9a8a"))
	elif game.spectator:
		var follow: View.VShip = view.ships.get(game.follow_id)
		_txt(Vector2(20, 40), "PROJECTOR VIEW" + (("  -  following %s" % follow.name) if follow and not game.overview else ""), 20, Color("e8d8b0"))
		_txt(Vector2(20, 64), "[SPACE] next ship   [M] whole map   [TAB] scores   [N] music   [F11] fullscreen", 15, Color(1, 1, 1, 0.7))
	if game.is_host and view.state == C.Round.WARMUP:
		_draw_host_panel(sz)
	elif view.state == C.Round.WARMUP and not game.is_host:
		_txt_c(sz.x * 0.5, 84, "Warm-up: practise sailing. No damage until the host starts the round.", 17, Color(0.85, 1.0, 0.9))
	if me and view.state == C.Round.WARMUP:
		_draw_controls_help(sz)
	_draw_banners(sz)
	if view.state == C.Round.ENDED:
		_draw_results(sz)
	elif show_scores:
		_draw_scoreboard(sz)


func _draw_round_header(sz: Vector2) -> void:
	var cx := sz.x * 0.5
	if view.state != C.Round.WARMUP:
		_draw_mode_status(sz)
	match view.state:
		C.Round.WARMUP:
			_txt_c(cx, 36, "WARM-UP", 26, Color(0.7, 1.0, 0.85))
			if not game.is_host:
				_txt_c(cx, 62, "Next round: " + C.MODE_SHORT[view.mode], 17, GOLD)
		C.Round.COUNTDOWN:
			var n := ceili(view.round_t)
			_txt_c(cx, sz.y * 0.42, str(n) if n > 0 else "FIRE!", 110, Color("ffd23f"))
			_txt_c(cx, 36, "Get ready...", 24)
		C.Round.PLAYING:
			var t := maxi(0, int(view.round_t))
			var col := Color.WHITE if t > 30 else (Color("ff5a4a") if t % 2 == 0 else Color.WHITE)
			_txt_c(cx, 40, "%d:%02d" % [t / 60, t % 60], 34, col)
		C.Round.ENDED:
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
	_txt(r.position + Vector2(62, 82), str(f[View.S_GOLD]), 24, GOLD)
	if me.stats.size() > 2:
		_txt(r.position + Vector2(170, 80), "worth %d" % me.worth(), 14, Color(1, 1, 1, 0.6))
	# Sails: three little sail icons.
	_txt(r.position + Vector2(12, 112), "SAIL", 14, Color(1, 1, 1, 0.7))
	for i in 3:
		var on: bool = i < game.sail
		var p := r.position + Vector2(62 + i * 22, 96)
		draw_rect(Rect2(p, Vector2(16, 18)), C.SAIL if on else Color(1, 1, 1, 0.12))
		if on:
			draw_rect(Rect2(p + Vector2(0, 7), Vector2(16, 3)), col)
	_txt(r.position + Vector2(132, 112), "W/S", 13, Color(1, 1, 1, 0.5))
	# Reloads.
	_txt(r.position + Vector2(12, 142), "Q", 15, Color(1, 1, 1, 0.8))
	_bar(Rect2(r.position + Vector2(30, 131), Vector2(110, 10)), f[View.S_RL], Color("ffb02e") if f[View.S_RL] < 1.0 else Color("ffe08a"))
	_bar(Rect2(r.position + Vector2(160, 131), Vector2(110, 10)), f[View.S_RR], Color("ffb02e") if f[View.S_RR] < 1.0 else Color("ffe08a"))
	_txt(r.position + Vector2(278, 142), "E", 15, Color(1, 1, 1, 0.8))
	_txt(r.position + Vector2(12, 164), "port guns", 12, Color(1, 1, 1, 0.45))
	_txt(r.position + Vector2(160, 164), "starboard guns", 12, Color(1, 1, 1, 0.45))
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
		_txt(Vector2(22, y), "POWDER KEGS x%d  [SPACE] to drop" % f[View.S_MINES], 16, Color("ff8a7a"))
		y += 24
	if me.flag(Sim.FLAG_HARBOR) and int(f[View.S_DOCKED]) < 0 and me.alive():
		_txt(Vector2(22, y), "Safe harbour: slow down inside the ring to dock", 15, Color(0.7, 1.0, 0.85))


## Team scores or the boss's health, under the clock.
func _draw_mode_status(sz: Vector2) -> void:
	var cx := sz.x * 0.5
	match view.mode:
		C.Mode.TEAMS:
			var w := 150.0
			for side in 2:
				var x := cx - 40 - w if side == 0 else cx + 40
				var r := Rect2(x, 52, w, 34)
				draw_rect(r, Color(C.SIDE_COLORS[side], 0.35))
				draw_rect(r, C.SIDE_COLORS[side], false, 2.0)
				var score := view.score_a if side == 0 else view.score_b
				_txt_c(r.get_center().x, 79, str(score), 26, Color.WHITE)
				_txt_c(r.get_center().x, 104, C.SIDE_NAMES[side], 13, C.SIDE_COLORS[side].lightened(0.3))
			var me := view.me()
			if me and me.side() >= 0:
				_txt_c(cx, 130, "You sail for the %s" % C.SIDE_NAMES[me.side()], 14, C.SIDE_COLORS[me.side()].lightened(0.3))
		C.Mode.KRAKEN, C.Mode.GHOST, C.Mode.MONSTER:
			var bk := view.boss_kind()
			var bcol: Color = C.BOSS_COLORS[bk]
			var bname: String = C.BOSS_NAMES[bk].to_upper()
			var k := view.boss()
			var w := 520.0
			var r := Rect2(cx - w * 0.5, 58, w, 16)
			var frac := 0.0
			if k:
				frac = k.f[View.S_HP] / maxf(1.0, k.f[View.S_MAXHP])
			_bar(r, frac, bcol, 10)
			var nm := bname if k == null or k.name in C.BOSS_NAMES else "%s  (%s)" % [bname, k.name]
			if k and k.special_on():
				nm += ["  -  dived!", "  -  PHANTOM!", "  -  CHARGING!", "  -  FRENZY!"][bk]
			_txt_c(cx, 98, nm, 16, bcol)
			# Fleet lives as little ship pips.
			var lives := view.score_a
			var shown := mini(lives, 40)
			var px := cx - shown * 5.0
			for i in shown:
				draw_rect(Rect2(px + i * 10, 108, 7, 9), C.SAIL)
				draw_rect(Rect2(px + i * 10, 114, 7, 3), C.HULL)
			_txt_c(cx, 136, "Fleet ships left: %d" % lives, 14, Color(1, 1, 1, 0.75))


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
		["Q", C.BOSS_ABILITIES[bk][0], f[View.S_RL]],
		["E", C.BOSS_ABILITIES[bk][1], f[View.S_RR]],
		["SPACE", C.BOSS_ABILITIES[bk][2], f[View.S_MINES] / 100.0],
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
	_txt(Vector2(22, y2), tips[bk], 15, Color(1, 1, 1, 0.7))
	if me.special_on():
		var sp := ["UNDERWATER: fast and untouchable", "PHANTOM: see-through, untouchable, sails through rock", "CHARGING: ram them!", "FRENZY: faster, bite more, every bite heals you"]
		_txt(Vector2(22, y2 + 24), sp[bk], 16, Color("9ad8ff"))


## An arrow at the screen edge pointing to where you should go next.
func _draw_pointer(me: View.VShip, sz: Vector2) -> void:
	if not me.alive() or int(me.f[View.S_DOCKED]) >= 0:
		return
	var target: Vector2
	var label := ""
	var col := Color("ffd23f")
	var k := view.boss()
	if me.is_boss():
		return
	if k != null and k.alive() and not view.boss_hidden(k) and view.state == C.Round.PLAYING and not me.flag(Sim.FLAG_CARGO):
		target = k.pos
		label = "BOSS"
		col = C.BOSS_COLORS[view.boss_kind()]
	elif me.flag(Sim.FLAG_CARGO):
		var from: int = me.f[View.S_CARGO_FROM]
		var idx := 1 - from if from >= 0 else (0 if me.pos.distance_to(view.map.docks[0]) < me.pos.distance_to(view.map.docks[1]) else 1)
		target = view.map.docks[idx]
		label = WorldMap.PORT_NAMES[idx]
	else:
		var idx := 0 if me.pos.distance_to(view.map.docks[0]) < me.pos.distance_to(view.map.docks[1]) else 1
		target = view.map.docks[idx]
		label = "Load cargo"
		col = Color(1, 1, 1, 0.6)
	if view.cam_rect.has_point(target):
		return
	var xf := view.get_global_transform_with_canvas()
	var centre := sz * 0.5
	var dir := (xf * target - centre).normalized()
	var edge := _edge_point(centre, dir, sz, 70.0)
	var a := dir.angle()
	var pts := PackedVector2Array([edge + Vector2.from_angle(a) * 16, edge + Vector2.from_angle(a + 2.5) * 12, edge + Vector2.from_angle(a - 2.5) * 12])
	draw_colored_polygon(pts, col)
	var dist := int(me.pos.distance_to(target) / 10.0)
	_txt_c(edge.x - dir.x * 70, edge.y - dir.y * 34 + 6, "%s %dm" % [label, dist], 14, col)


func _edge_point(c: Vector2, dir: Vector2, sz: Vector2, margin: float) -> Vector2:
	var hx := sz.x * 0.5 - margin
	var hy := sz.y * 0.5 - margin
	var k := minf(hx / maxf(absf(dir.x), 0.0001), hy / maxf(absf(dir.y), 0.0001))
	return c + dir * k


func _draw_shop(me: View.VShip, sz: Vector2) -> void:
	var docked: int = me.f[View.S_DOCKED]
	var w := 600.0
	var r := Rect2(sz.x * 0.5 - w * 0.5, sz.y - 190, w, 150)
	_panel(r)
	_txt_c(sz.x * 0.5, r.position.y + 26, "%s SHIPWRIGHT  (press 1-4 or click)" % WorldMap.PORT_NAMES[docked].to_upper(), 17, Color("e8d8b0"))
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
		_txt(cr.position + Vector2(8, 22), "%d  %s" % [i + 1, C.UP_NAMES[i]], 17, Color.WHITE if can else Color(1, 1, 1, 0.5))
		for k in C.UPGRADE_MAX:
			draw_rect(Rect2(cr.position + Vector2(10 + k * 18, 32), Vector2(14, 8)), Color("9fffb0") if k < lv else Color(1, 1, 1, 0.15))
		_txt(cr.position + Vector2(8, 64), C.UP_DESC[i], 12, Color(1, 1, 1, 0.6))
		_txt(cr.position + Vector2(8, 88), "MAX" if maxed else "%d gold" % cost, 16, GOLD if can else Color(1, 1, 1, 0.4))
	if view.state != C.Round.PLAYING:
		_txt_c(sz.x * 0.5, r.end.y + 22, "The shop opens when the round starts", 14, Color(1, 1, 1, 0.6))


func shop_hit(p: Vector2) -> int:
	for i in shop_rects.size():
		if shop_rects[i].has_point(p):
			return i
	return -1


func _draw_feed(sz: Vector2) -> void:
	var y := 30.0
	for f in _feed:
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
	var w := 280.0
	var h := w * C.MAP_H / C.MAP_W
	var r := Rect2(sz.x - w - 16, sz.y - h - 16, w, h)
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
		if pk.type == C.Pick.CARGO:
			draw_rect(Rect2(r.position + pk.pos * k - Vector2(1.5, 1.5), Vector2(3, 3)), Color("e8c890"))
	var t := Time.get_ticks_msec() / 1000.0
	for v in view.ships.values():
		if not v.has_data or not v.alive():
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
		"YOU ARE THE HOST    Players join with IP:  %s" % (", ".join(ips) if not ips.is_empty() else "(no network found)"),
		"Ships: %d / %d   (bots: %d)      [+] / [-] add or remove bots" % [view.ships.size(), C.MAX_SHIPS, game.bot_count()],
		"Mode: %s   [G] to change%s" % [C.MODE_SHORT[view.mode],
			("      Boss: %s  [K]" % ("computer" if game.boss_ai() else "random player")) if C.is_boss_mode(view.mode) else ""],
		C.MODE_HELP[view.mode],
		"Round length: %d min  [R] to change      Press [ENTER] to START THE ROUND" % game.round_minutes(),
	]
	var r := Rect2(sz.x * 0.5 - 440, 96, 880, 144)
	_panel(r)
	for i in lines.size():
		_txt_c(sz.x * 0.5, r.position.y + 26 + i * 26, lines[i], 16, GOLD if i == 4 else (Color("ff9ab0") if i == 2 else (Color(1, 1, 1, 0.65) if i == 3 else Color.WHITE)))


func _draw_controls_help(sz: Vector2) -> void:
	var lines := [
		"W / S   raise / lower sail      A / D   steer",
		"Q / left click   fire PORT (left) guns     E / right click   fire STARBOARD (right) guns",
		"SPACE  drop powder keg      1-4  buy upgrades when docked      TAB  scores      N  music      F11  fullscreen",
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
		var fs := int((34 if b.big else 22) * scale)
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
		var nm: String = ("%d. %s" % [i + 1, v.name]) + ("  (bot)" if v.bot else "")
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
			wcol = C.SIDE_COLORS[ws].lightened(0.3)
		elif C.is_boss_mode(res.get("mode", 0)) and ws == 1:
			wcol = C.BOSS_COLORS[C.boss_kind(res.get("mode", 0))]
		_txt_c(sz.x * 0.5, r.position.y - 24, winner, 40, wcol)
		var sc: Array = res.get("scores", [])
		if res.get("mode", 0) == C.Mode.TEAMS and sc.size() == 2:
			_txt_c(sz.x * 0.5, r.position.y - 66, "Red %d  -  %d Blue" % [sc[0], sc[1]], 22, Color.WHITE)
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
	if game.is_host:
		_txt_c(sz.x * 0.5, r.end.y - 14, "[ENTER] play again", 16, GOLD)
	else:
		_txt_c(sz.x * 0.5, r.end.y - 14, "Waiting for the host to start another round...", 15, Color(1, 1, 1, 0.6))
