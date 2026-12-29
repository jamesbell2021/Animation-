class_name View
extends Node2D
## Draws the world and plays its effects. Runs on every machine, host included.
##
## It knows nothing about the rules: it is fed snapshots (where things are) and events (what just
## happened). Clients draw slightly in the past (C.INTERP_DELAY) and interpolate between
## snapshots, so ships glide smoothly even though updates arrive only 30 times a second.

signal feed(text: String, color: Color)
signal banner(text: String, color: Color, big: bool)
signal shake(amount: float)
signal round_changed(state: int, round_t: float, results: Dictionary)
signal respawned(life: int)
signal coins(at: Vector2, amount: int)     # you picked up gold: fly it to the counter

# Snapshot field indexes (see Sim.snapshot)
const S_X := 0
const S_Y := 1
const S_ROT := 2
const S_HP := 3
const S_MAXHP := 4
const S_SPEED := 5
const S_FLAGS := 6
const S_POWER := 7
const S_POWER_T := 8
const S_DOCKED := 9
const S_RL := 10
const S_RR := 11
const S_SINK := 12
const S_MINES := 13
const S_GOLD := 14
const S_LIFE := 15
const S_CARGO_FROM := 16
const S_RESPAWN := 17

const FONT := preload("res://fonts/DotGothic16-Regular.ttf")
const WATER_SHADER := preload("res://shaders/water.gdshader")


class VShip:
	var id := 0
	var name := ""
	var team := 0
	var bot := false
	var f: Array = []          # latest interpolated snapshot fields
	var pos := Vector2.ZERO
	var rot := 0.0
	var has_data := false
	var flash_t := 0.0
	var roll := 0.0
	var roll_v := 0.0
	var wake_t := 0.0
	var smoke_t := 0.0
	var stats: Array = []      # from Sim.stats(): [id, gold, spent, kills, deaths, deliveries, up0..3, bounty, clean]

	func flag(bit: int) -> bool:
		return f.size() > S_FLAGS and (int(f[S_FLAGS]) & bit) != 0

	func alive() -> bool:
		return flag(Sim.FLAG_ALIVE)

	## A player's ship whose captain has dropped out: a bot is minding it.
	func away() -> bool:
		return not bot and flag(Sim.FLAG_BOT)

	func worth() -> int:
		return (stats[1] + stats[2]) if stats.size() > 2 else 0

	func is_boss() -> bool:
		return flag(Sim.FLAG_BOSS)

	func special_on() -> bool:
		return flag(Sim.FLAG_SPECIAL)

	## Team Battle side: 0 red, 1 blue, -1 none.
	func side() -> int:
		if not flag(Sim.FLAG_SIDE_SET):
			return -1
		return 1 if flag(Sim.FLAG_SIDE_BLUE) else 0


class Fx:
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var z := 0.0
	var vz := 0.0
	var grav := 0.0
	var drag := 0.0
	var life := 1.0
	var max_life := 1.0
	var color := Color.WHITE
	var size := 1.0
	var grow := 0.0
	var kind := 0              # 0 pixel, 1 ring, 2 puff, 3 plank
	var on_water := false


var map := WorldMap.new()
var ships := {}                # id -> VShip
var balls := {}
var pickups := {}
var mines := {}
var my_id := -1
var local := false             # true on the host: no interpolation delay
var render_t := 0.0
var state := C.Round.WARMUP
var round_t := 0.0
var results := {}
var cam_rect := Rect2(0, 0, 1600, 900)
var cam_zoom := 2.0
var mode := C.Mode.PLUNDER
var score_a := 0               # Team Battle: red sinks. Kraken: fleet lives left
var score_b := 0               # Team Battle: blue sinks. Kraken: ships dragged under

var _snaps: Array = []
var _slams: Array = []         # incoming tentacle slams: {pos, hit_t, owner, from}
var _boats := {}               # Mary Celeste skeleton boats: id -> {pos, target}, steered locally
var _breaches: Array = []      # Megalodon leaps: {id, from, to, start, land, landed}
var weather := C.Weather.CLEAR
var campaign := false          # a mission: enemies are ringed in red, friends in blue
var hit_gold := 0.0            # what the host pays per point of damage (nothing before 2.2)
var my_hits := 0               # how many times this player has hurt someone
var _gloom := 0.0              # fades the fog or storm in and out
var _bolt := -10.0             # when lightning last struck
var _next_bolt := 0.0
var _fog: ColorRect
var _rain: Array = []          # storm raindrops in screen space: [pos, speed]
var festive := false           # Christmas mode (decided on each PC; purely cosmetic)
var _trees: Array = []         # festive Christmas trees: {pos, base}
var _snow: Array = []          # festive snowflakes in screen space: [pos, speed, size, phase]
var _last_cam := Vector2.ZERO

var _pending: Array = []
var _fx: Array[Fx] = []
var _texts: Array = []         # {pos, text, color, t, life, size}
var _islands: Array = []       # {tex, pos}
var _wade := {}                # boss id -> how deep (in slices) a wading monster is sunk in the sea
var _ports: Array = []
var _offset := 0.0
var _have_offset := false
var _water: Node2D
var _water_mat: ShaderMaterial
var _overlay: Node2D
var _rng := RandomNumberGenerator.new()


## Would my cannonballs hurt this ship? (Used by the phone's auto-fire.)
func is_enemy(v: VShip) -> bool:
	var mine := me()
	if mine == null or v.id == mine.id or not v.has_data or not v.alive():
		return false
	if campaign:
		return v.side() == 1
	if C.is_boss_mode(mode):
		return v.is_boss() != mine.is_boss()
	return mode != C.Mode.TEAMS or v.side() != mine.side()


func setup(seed_value: int, me: int, is_local: bool) -> void:
	map.generate(seed_value)
	my_id = me
	local = is_local
	_rng.seed = seed_value
	festive = Festive.is_on()
	if StackArt.festive != festive:
		StackArt.festive = festive
		StackArt._ship_cache.clear()
	var world := StackArt.bake_world(map.islands, festive)
	for i in map.islands.size():
		var isl = map.islands[i]
		var art: Dictionary = world.islands[i]
		_islands.append({"tex": art.tex, "pos": isl.pos + art.offset, "y": isl.pos.y})
		if festive:
			_trees.append({"pos": isl.pos + Vector2(0, 2), "base": 5.0, "size": clampf(isl.r / 60.0, 0.9, 1.5)})
	_ports.append_array(world.ports)
	if festive:
		# A big tree in each port town, between the quay and the houses.
		for i in map.docks.size():
			var d: Vector2 = map.docks[i]
			var inland := Vector2(-1, 0) if d.x < C.MAP_W * 0.5 else Vector2(1, 0)
			_trees.append({"pos": d + inland * 150.0 + Vector2(0, -70), "base": 6.0, "size": 1.9})
		for i in 260:
			_snow.append([Vector2(_rng.randf() * 1920.0, _rng.randf() * 1080.0), _rng.randf_range(25.0, 70.0), 1.0 + float(_rng.randi() % 3), _rng.randf() * TAU])
	_water = Node2D.new()
	_water.z_index = -10
	_water_mat = ShaderMaterial.new()
	_water_mat.shader = WATER_SHADER
	_water.material = _water_mat
	_water.draw.connect(func(): _water.draw_rect(cam_rect.grow(64), Color.WHITE))
	add_child(_water)
	var sky := CanvasLayer.new()
	sky.layer = 1
	add_child(sky)
	_fog = ColorRect.new()
	_fog.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fog.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fog.visible = false
	var fog_mat := ShaderMaterial.new()
	fog_mat.shader = preload("res://shaders/fog.gdshader")
	_fog.material = fog_mat
	sky.add_child(_fog)
	for i in 170:
		_rain.append([Vector2(_rng.randf() * 1920.0, _rng.randf() * 1080.0), _rng.randf_range(620.0, 900.0)])
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	_overlay = Node2D.new()
	_overlay.draw.connect(_draw_overlay)
	layer.add_child(_overlay)


func apply_welcome(w: Dictionary) -> void:
	for r in w.roster:
		_add_ship(r[0], r[1], r[2], r[3])
	for p in w.pickups:
		pickups[p[0]] = {"type": p[1], "pos": Vector2(p[2], p[3]), "amount": p[4], "born": -10.0}
	for m in w.mines:
		mines[m[0]] = {"pos": Vector2(m[1], m[2]), "owner": m[3], "born": -10.0}
	state = w.state
	round_t = w.round_t
	results = w.get("results", {})
	mode = w.get("mode", C.Mode.PLUNDER)
	weather = w.get("weather", C.Weather.CLEAR)
	hit_gold = w.get("hit_gold", 0.0)


func _add_ship(id: int, ship_name: String, team: int, is_bot: bool) -> void:
	var v := VShip.new()
	v.id = id
	v.name = ship_name
	v.team = team
	v.bot = is_bot
	ships[id] = v


func me() -> VShip:
	return ships.get(my_id)


func team_color(team: int) -> Color:
	return C.TEAM_COLORS[team % C.TEAM_COLORS.size()]


## The sail colour a ship shows: its own in free-for-all, red or blue in Team Battle.
func look_team(v: VShip) -> int:
	if mode == C.Mode.TEAMS and not campaign and v.side() >= 0 and state != C.Round.WARMUP:
		# TEAM_COLORS[0] is red, [1] is blue and [5] is the orange used for colour-blind players
		return 5 if v.side() == 0 and Settings.colorblind else v.side()
	return v.team


func boss_kind() -> int:
	return C.boss_kind(mode)


## Is hurting other ships worth gold in this battle?
func hits_pay() -> bool:
	return hit_gold > 0.0 and not campaign and not C.is_boss_mode(mode)


## Which port a ship's cargo is for. Salvage (from == -2) sells at either, so the nearer one.
func cargo_port(v: VShip) -> int:
	var from: int = v.f[S_CARGO_FROM]
	return 1 - from if from >= 0 else (0 if v.pos.distance_to(map.docks[0]) < v.pos.distance_to(map.docks[1]) else 1)


## ...and what it'll fetch. Every run without being sunk pays a little more.
func cargo_pay(v: VShip) -> int:
	var clean: int = v.stats[11] if v.stats.size() > 11 and int(v.f[S_CARGO_FROM]) >= 0 else 0
	return C.DELIVERY_PAY + C.CLEAN_RUN_BONUS * mini(clean, 5)


## The Kraken hides underwater; the other bosses stay visible during their specials.
func boss_hidden(v: VShip) -> bool:
	return v.is_boss() and v.special_on() and boss_kind() == C.Boss.KRAKEN


func ship_color(v: VShip) -> Color:
	if v.is_boss():
		return C.BOSS_COLORS[boss_kind()]
	if campaign and v.side() == 1:
		return C.side_color(0)     # the enemy's black sails would be unreadable as text
	return team_color(look_team(v))


## Can this PC's player make out something at a point? Fog hides what's far away.
func in_sight(p: Vector2) -> bool:
	if weather != C.Weather.FOG:
		return true
	var m := me()
	return m == null or not m.has_data or m.is_boss() or p.distance_to(m.pos) < C.FOG_SIGHT


func in_sight_ship(v: VShip) -> bool:
	return in_sight(v.pos) or (campaign and v.side() == 0)


func boss() -> VShip:
	for v in ships.values():
		if v.has_data and v.is_boss():
			return v
	return null


# =============================================================================================
# Feeding the view
# =============================================================================================

func push_snapshot(snap: Dictionary) -> void:
	if local:
		_snaps = [snap]
		render_t = snap.t
		return
	var now := Time.get_ticks_usec() / 1000000.0
	var sample: float = snap.t - now
	# Track the lowest-latency packet: a late packet means the network was slow, not the clock. But if
	# it's far out, the host's game stopped for a while (a phone was locked), so go by the new time.
	if not _have_offset or sample > _offset or sample < _offset - 0.5:
		_offset = sample
		_have_offset = true
	else:
		_offset = lerpf(_offset, sample, 0.01)
	_snaps.append(snap)
	while _snaps.size() > 40:
		_snaps.pop_front()


func push_events(events: Array) -> void:
	_pending.append_array(events)


## Back after dropping out: forget everything but the map, and go by what the host says now.
func catch_up(me_id: int, w: Dictionary) -> void:
	my_id = me_id
	for d: Dictionary in [ships, balls, pickups, mines, _boats, _wade]:
		d.clear()
	for a: Array in [_snaps, _slams, _breaches, _pending, _texts, _fx]:
		a.clear()
	_have_offset = false
	apply_welcome(w)


func push_stats(stats: Array) -> void:
	for st in stats:
		var v: VShip = ships.get(st[0])
		if v:
			v.stats = st


# =============================================================================================
# Per frame
# =============================================================================================

func _process(delta: float) -> void:
	if not local and _have_offset:
		render_t = Time.get_ticks_usec() / 1000000.0 + _offset - C.INTERP_DELAY
	# Events wait until the (delayed) clock reaches them, so effects line up with the motion.
	while not _pending.is_empty() and (local or _pending[0][1] <= render_t):
		_apply_event(_pending.pop_front())
	_interpolate()
	_update_ships_fx(delta)
	_update_fx(delta)
	_update_snow(delta)
	_update_weather(delta)
	_water_mat.set_shader_parameter("time_s", Time.get_ticks_msec() / 1000.0)
	_water.queue_redraw()
	queue_redraw()
	_overlay.queue_redraw()


func _interpolate() -> void:
	if not _snaps.is_empty():
		weather = _snaps[-1].get("weather", C.Weather.CLEAR)
	if _snaps.is_empty():
		return
	var a: Dictionary = _snaps[0]
	var b: Dictionary = _snaps[0]
	for i in _snaps.size():
		if _snaps[i].t <= render_t:
			a = _snaps[i]
			b = _snaps[mini(i + 1, _snaps.size() - 1)]
	# Drop snapshots we have moved past (keep one to interpolate from).
	while _snaps.size() > 2 and _snaps[1].t <= render_t:
		_snaps.pop_front()
	var span: float = b.t - a.t
	var k := clampf((render_t - a.t) / span, 0.0, 1.0) if span > 0.0001 else 1.0
	var latest: Dictionary = b if k > 0.5 else a
	state = latest.state
	round_t = latest.round_t
	mode = latest.get("mode", mode)
	score_a = latest.get("score_a", 0)
	score_b = latest.get("score_b", 0)
	for id in ships:
		var v: VShip = ships[id]
		if not b.ships.has(id):
			v.has_data = a.ships.has(id)
			if v.has_data:
				v.f = a.ships[id]
				v.pos = Vector2(v.f[S_X], v.f[S_Y])
				v.rot = v.f[S_ROT]
			continue
		var fb: Array = b.ships[id]
		var fa: Array = a.ships.get(id, fb)
		var pa := Vector2(fa[S_X], fa[S_Y])
		var pb := Vector2(fb[S_X], fb[S_Y])
		if pa.distance_squared_to(pb) > 150.0 * 150.0:
			pa = pb   # teleported (respawn): don't slide across the map
		v.pos = pa.lerp(pb, k)
		v.rot = lerp_angle(fa[S_ROT], fb[S_ROT], k)
		v.f = (fb if k > 0.5 else fa).duplicate()
		v.f[S_SINK] = lerpf(fa[S_SINK], fb[S_SINK], k)
		v.has_data = true


# =============================================================================================
# Events -> effects
# =============================================================================================

func _apply_event(ev: Array) -> void:
	var t: int = ev[0]
	match t:
		Sim.Ev.SHOT:
			var v: VShip = ships.get(ev[2])
			for bd in ev[4]:
				balls[bd[0]] = {"o": Vector2(bd[1], bd[2]), "v": Vector2(bd[3], bd[4]), "t0": ev[1], "flight": bd[5], "kind": bd[6], "delay": bd[7]}
				var spooky: bool = bd[6] == C.Shot.GHOST
				var o := Vector2(bd[1], bd[2])
				var dir := Vector2(bd[3], bd[4]).normalized()
				for i in 4:
					_puff(o + dir * _rng.randf_range(2, 8), dir * _rng.randf_range(10, 40), Color(0.6, 1.0, 0.75, 0.8) if spooky else Color(0.92, 0.92, 0.88, 0.9), 3.0, 0.9, 6.0)
				_pixel(o + dir * 4.0, dir * 60.0, C.BOSS_COLORS[C.Boss.GHOST] if spooky else Color("ffe08a"), 0.12, 2.0, 2.0)
			if v:
				v.roll_v += (5.0 if ev[3] == 0 else -5.0)
				Sfx.play("cannon", v.pos)
				if v.id == my_id:
					Sfx.play("boom", v.pos, 0.45, 0.15)   # extra low-end punch for your own guns
					shake.emit(4.0)
		Sim.Ev.BALL_END:
			balls.erase(ev[2])
			var p := Vector2(ev[3], ev[4])
			match int(ev[5]):
				Sim.BallEnd.SPLASH:
					_splash(p, 1.0)
					Sfx.play("splash", p, 0.5)
				Sim.BallEnd.SHIP:
					for i in 7:
						_pixel(p, Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(20, 70), [C.HULL, C.HULL_LIGHT, C.DECK][i % 3], _rng.randf_range(0.5, 1.0), 2.0, 6.0, _rng.randf_range(30, 70))
					_puff(p, Vector2(0, -10), Color(0.35, 0.33, 0.3, 0.8), 4.0, 1.0, 8.0)
					Sfx.play("hit", p)
				Sim.BallEnd.LAND:
					for i in 5:
						_pixel(p, Vector2.from_angle(_rng.randf() * TAU) * 30.0, Color("d4b673"), 0.5, 2.0, 4.0, 40.0)
					Sfx.play("thud", p, 0.6)
		Sim.Ev.PICK_ADD:
			pickups[ev[2]] = {"type": ev[3], "pos": Vector2(ev[4], ev[5]), "amount": ev[6], "born": render_t}
			_splash(Vector2(ev[4], ev[5]), 0.5)
		Sim.Ev.PICK_DEL:
			var pk: Dictionary = pickups.get(ev[2], {})
			pickups.erase(ev[2])
			if not pk.is_empty() and ev[3] >= 0:
				for i in 10:
					_pixel(pk.pos, Vector2.from_angle(i * TAU / 10.0) * 50.0, C.PICK_COLORS[pk.type], 0.5, 2.0, 4.0, 20.0)
		Sim.Ev.MINE_ADD:
			mines[ev[2]] = {"pos": Vector2(ev[3], ev[4]), "owner": ev[5], "born": render_t}
			_splash(Vector2(ev[3], ev[4]), 0.4)
		Sim.Ev.MINE_DEL:
			mines.erase(ev[2])
			if ev[3]:
				_explosion(Vector2(ev[4], ev[5]))
		Sim.Ev.SINK:
			var v: VShip = ships.get(ev[2])
			if v:
				_splash(v.pos, 2.5)
				for i in 8:
					var f := Fx.new()
					f.kind = 3
					f.on_water = true
					f.pos = v.pos + Vector2(_rng.randf_range(-14, 14), _rng.randf_range(-6, 6))
					f.vel = Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(5, 25)
					f.drag = 0.8
					f.life = _rng.randf_range(5.0, 8.0)
					f.max_life = f.life
					f.size = _rng.randf_range(3, 6)
					f.grow = _rng.randf() * TAU   # plank angle
					f.color = [C.HULL, C.HULL_LIGHT, C.DECK][i % 3]
					_fx.append(f)
				Sfx.play("sink", v.pos)
				if v.is_boss():
					Sfx.play("roar", v.pos, 1.0, 0.0)
					for i in 4:
						_ring(v.pos, Color(C.FOAM, 0.9), 10.0, 60.0 + i * 30.0, 0.8 + i * 0.3)
					for i in 30:
						_pixel(v.pos, Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(20, 90), _boss_palette()[i % 3], _rng.randf_range(0.6, 1.3), 3.0, 6.0, _rng.randf_range(40, 130))
					shake.emit(14.0)
				var killer: VShip = ships.get(ev[3])
				if v.id == my_id and v.is_boss():
					banner.emit("%s is defeated!" % C.BOSS_NAMES[boss_kind()], Color("ff5a4a"), true)
				elif v.id == my_id:
					shake.emit(8.0)
					banner.emit("SUNK by %s!" % killer.name if killer else "SUNK!", Color("ff5a4a"), true)
				elif ev[3] == my_id and v.is_boss():
					banner.emit("You finished off %s!  +%d gold" % [C.BOSS_NAMES[boss_kind()].replace("The ", "the "), ev[4]], Color("ffd23f"), true)
				elif ev[3] == my_id:
					banner.emit("You sank %s!  +%d gold" % [v.name, ev[4]], Color("ffd23f"), not campaign)
					Sfx.play("coin")
					coins.emit(v.pos, ev[4])
		Sim.Ev.RESPAWN:
			var v: VShip = ships.get(ev[2])
			if v:
				v.roll = 0.0
				v.roll_v = 0.0
			if ev[2] == my_id:
				respawned.emit(ev[3])
		Sim.Ev.HIT:
			var v: VShip = ships.get(ev[2])
			if v:
				v.flash_t = 0.12
				v.roll_v += _rng.randf_range(-3.0, 3.0)
				_text(v.pos + Vector2(_rng.randf_range(-8, 8), -30), "-%d" % ev[3], Color("ff6a5a") if v.id == my_id else Color.WHITE, 0.9, 14)
				if ev[4] == my_id and v.id != my_id:
					my_hits += 1
					if hits_pay():
						coins.emit(v.pos, int(ev[3] * hit_gold))
				if v.id == my_id:
					shake.emit(2.0 + ev[3] * 0.15)
		Sim.Ev.FEED:
			feed.emit(ev[2], team_color(ev[3]))
		Sim.Ev.BANNER:
			if ev[2] == -1 or ev[2] == my_id:
				banner.emit(ev[3], team_color(ev[4]), false)
		Sim.Ev.DELIVER:
			var v: VShip = ships.get(ev[2])
			if v and ev[3] > 0:
				for i in 16:
					_pixel(v.pos + Vector2(0, -12), Vector2(_rng.randf_range(-40, 40), _rng.randf_range(-20, 10)), Color("ffd23f"), 1.0, 2.0, 2.0, _rng.randf_range(60, 110))
				_text(v.pos + Vector2(0, -40), "+%d" % ev[3], Color("ffd23f"), 1.4, 18)
				Sfx.play("bell", v.pos)
				feed.emit("%s delivered cargo  +%d" % [v.name, ev[3]], team_color(v.team))
				if v.id == my_id:
					banner.emit("Cargo delivered!  +%d gold" % ev[3], Color("ffd23f"), true)
		Sim.Ev.LOAD:
			if ev[2] == my_id:
				banner.emit("Cargo loaded. Sail it to %s!" % WorldMap.PORT_NAMES[ev[3]], Color("e8d8b0"), false)
				Sfx.play("blip")
		Sim.Ev.UPGRADE:
			var v: VShip = ships.get(ev[2])
			if v:
				for i in 12:
					_pixel(v.pos, Vector2(_rng.randf_range(-30, 30), 0), Color("9fffb0"), 0.8, 2.0, 0.0, _rng.randf_range(40, 90))
				if v.id == my_id:
					banner.emit("%s upgraded to level %d" % [C.UP_NAMES[ev[3]], ev[4]], Color("9fffb0"), false)
					Sfx.play("upgrade")
		Sim.Ev.POWER:
			var v: VShip = ships.get(ev[2])
			if v:
				var kind: int = ev[3]
				if kind == C.Pick.COIN or kind == C.Pick.CHEST:
					_text(v.pos + Vector2(0, -34), "+%d" % ev[4], Color("ffd23f"), 1.0, 14)
					Sfx.play("coin", v.pos)
					if v.id == my_id:
						coins.emit(v.pos, ev[4])
						if kind == C.Pick.CHEST:
							Sfx.play("bell", v.pos, 0.6)
				else:
					_text(v.pos + Vector2(0, -34), C.PICK_NAMES[kind], C.PICK_COLORS[kind] if kind != C.Pick.MINES else Color("dddddd"), 1.2, 14)
					Sfx.play("power", v.pos)
				if v.id == my_id and kind == C.Pick.CARGO:
					banner.emit("Salvaged cargo! Deliver it to either port", Color("e8d8b0"), false)
		Sim.Ev.ROUND:
			state = ev[2]
			round_t = ev[3]
			if ev.size() > 4:
				results = ev[4]
			match state:
				C.Round.COUNTDOWN:
					balls.clear()
					_slams.clear()
					_boats.clear()
					_breaches.clear()
				C.Round.PLAYING:
					Sfx.play("go")
				C.Round.ENDED:
					Sfx.play("fanfare" if results.get("won", true) else "bell")
			round_changed.emit(state, round_t, results)
		Sim.Ev.SHIP_ADD:
			if not ships.has(ev[2]):
				_add_ship(ev[2], ev[3], ev[4], ev[5])
		Sim.Ev.SHIP_DEL:
			ships.erase(ev[2])
		Sim.Ev.DEFLECT:
			var v: VShip = ships.get(ev[2])
			if v and v.flag(Sim.FLAG_SHIELD):
				_ring(v.pos, Color(0.75, 0.6, 1.0, 0.8), 14.0, 24.0, 0.3)
				Sfx.play("shield", v.pos, 0.5)
		Sim.Ev.KRAKEN_SLAM:
			var v: VShip = ships.get(ev[2])
			_slams.append({"pos": Vector2(ev[3], ev[4]), "hit_t": ev[5], "start": ev[1], "owner": ev[2], "landed": false})
			if v:
				Sfx.play("whoosh", v.pos, 0.6)
		Sim.Ev.KRAKEN_WAVE:
			var p := Vector2(ev[3], ev[4])
			for i in 3:
				_ring(p, Color(C.FOAM, 0.95 - i * 0.2), 20.0, C.KRAKEN_WAVE_RADIUS + i * 12.0, 0.6 + i * 0.2)
			for i in 40:
				var a := i * TAU / 40.0
				_pixel(p + Vector2.from_angle(a) * 24.0, Vector2.from_angle(a) * _rng.randf_range(120, 190), C.FOAM, 0.6, 2.0, 8.0, _rng.randf_range(30, 70))
			Sfx.play("whoosh", p)
			Sfx.play("roar", p, 0.7)
			_shake_near(p, 9.0)
		Sim.Ev.KRAKEN_DIVE:
			var p := Vector2(ev[4], ev[5])
			if ev[3]:
				_splash(p, 3.0)
				_ring(p, Color(C.FOAM, 0.8), 10.0, 50.0, 0.8)
				Sfx.play("whoosh", p, 0.8)
			else:
				_splash(p, 4.0)
				_ring(p, Color(1, 1, 1, 0.9), 10.0, C.KRAKEN_SURFACE_RADIUS, 0.4)
				_ring(p, Color(C.FOAM, 0.8), 10.0, C.KRAKEN_SURFACE_RADIUS * 1.5, 0.9)
				Sfx.play("roar", p)
				Sfx.play("splash", p)
				_shake_near(p, 10.0)
		Sim.Ev.BOSS_SPECIAL:
			var p := Vector2(ev[4], ev[5])
			if boss_kind() == C.Boss.SHARK:
				if ev[3]:
					# Blood frenzy: a roar and a red ring.
					_ring(p, Color(1.0, 0.2, 0.2, 0.8), 10.0, 80.0, 0.6)
					Sfx.play("roar", p, 1.0, 0.15)
					_shake_near(p, 5.0)
			elif boss_kind() == C.Boss.GHOST:
				# Phantom: a burst of green mist as it fades out (or back in).
				for i in 24:
					_puff(p + Vector2(_rng.randf_range(-36, 36), _rng.randf_range(-14, 14)), Vector2(_rng.randf_range(-15, 15), -10), Color(0.55, 1.0, 0.7, 0.45), 5.0, 1.4, 10.0)
				_ring(p, Color(C.BOSS_COLORS[C.Boss.GHOST], 0.7), 10.0, 70.0, 0.7)
				Sfx.play("whoosh", p, 0.9, 0.2)
			elif ev[3]:
				# Charge: a roar and a spray of water as it lunges.
				_splash(p, 3.0)
				Sfx.play("roar", p, 1.0, 0.1)
				_shake_near(p, 6.0)
		Sim.Ev.GHOST_BOAT:
			_boats[ev[2]] = {"pos": Vector2(ev[3], ev[4]), "target": ev[5]}
			_splash(Vector2(ev[3], ev[4]), 1.2)
			Sfx.play("splash", Vector2(ev[3], ev[4]), 0.7)
		Sim.Ev.GHOST_BOAT_END:
			var p := Vector2(ev[3], ev[4])
			_boats.erase(ev[2])
			if int(ev[5]) >= 0:
				# Boarders swarm over the rail: bones fly, the victim is slowed right down.
				for i in 12:
					_pixel(p, Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(20, 60), [Color("e8e4d0"), Color("b8b4a0"), C.HULL][i % 3], _rng.randf_range(0.5, 1.0), 2.0, 6.0, _rng.randf_range(30, 70))
				Sfx.play("hit", p)
				Sfx.play("thud", p, 0.8)
				if int(ev[5]) == my_id:
					banner.emit("Skeletons boarded you!", C.BOSS_COLORS[C.Boss.GHOST], false)
			else:
				for i in 6:
					_puff(p, Vector2(_rng.randf_range(-8, 8), -6), Color(0.55, 1.0, 0.7, 0.4), 3.0, 0.9, 6.0)
		Sim.Ev.MONSTER_BREATH:
			var v: VShip = ships.get(ev[2])
			if v:
				Sfx.play("roar", v.pos, 1.0, 0.05)
				Sfx.play("whoosh", v.pos, 1.0, 0.1)
		Sim.Ev.SHARK_BITE:
			var p := Vector2(ev[3], ev[4])
			var hits: int = ev[5]
			_ring(p, Color(1, 1, 1, 0.8), 4.0, C.SHARK_BITE_RANGE * 0.6, 0.18)
			for i in 10:
				_pixel(p, Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(20, 70), C.FOAM, 0.4, 2.0, 6.0, _rng.randf_range(20, 50))
			if hits > 0:
				for i in 10 + hits * 6:
					_pixel(p, Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(15, 60), [Color("c41e1e"), Color("8a0e0e"), C.HULL][i % 3], _rng.randf_range(0.4, 0.9), 2.0, 5.0, _rng.randf_range(20, 60))
				var f := Fx.new()   # a red stain spreading on the water
				f.kind = 1
				f.on_water = true
				f.pos = p
				f.size = 4.0
				f.grow = 30.0
				f.life = 1.2
				f.max_life = 1.2
				f.color = Color(0.7, 0.05, 0.05, 0.7)
				_fx.append(f)
			Sfx.play("chomp", p)
			_shake_near(p, 4.0 + hits * 3.0)
		Sim.Ev.SHARK_BREACH:
			var from := Vector2(ev[3], ev[4])
			_breaches.append({"id": ev[2], "from": from, "to": Vector2(ev[5], ev[6]), "start": ev[1], "land": ev[7], "landed": false})
			_splash(from, 3.0)
			_ring(from, Color(C.FOAM, 0.8), 10.0, 50.0, 0.6)
			Sfx.play("whoosh", from, 1.0)
			Sfx.play("splash", from)
		Sim.Ev.MONSTER_STOMP:
			var p := Vector2(ev[3], ev[4])
			for i in 3:
				_ring(p, Color(1, 1, 1, 0.9 - i * 0.25), 16.0, C.MONSTER_STOMP_RADIUS + i * 10.0, 0.45 + i * 0.2)
			for i in 30:
				var a := i * TAU / 30.0
				_pixel(p + Vector2.from_angle(a) * 20.0, Vector2.from_angle(a) * _rng.randf_range(100, 170), C.FOAM, 0.55, 2.0, 8.0, _rng.randf_range(40, 90))
			Sfx.play("boom", p, 1.0)
			Sfx.play("thud", p)
			_shake_near(p, 12.0)


# =============================================================================================
# Effects
# =============================================================================================

func _boss_palette() -> Array:
	match boss_kind():
		C.Boss.GHOST:
			return [StackArt.GHOST_WOOD, StackArt.GHOST_WOOD_LIGHT, C.BOSS_COLORS[C.Boss.GHOST]]
		C.Boss.MONSTER:
			return [StackArt.MONSTER_SKIN, StackArt.MONSTER_PLATE, StackArt.MONSTER_SKIN_LIGHT]
		C.Boss.SHARK:
			return [StackArt.SHARK_SKIN, StackArt.SHARK_BELLY, Color("c41e1e")]
	return [StackArt.KRAKEN_SKIN, StackArt.KRAKEN_SKIN_LIGHT, C.FOAM]


func _pixel(p: Vector2, vel: Vector2, col: Color, life: float, size := 2.0, grav := 0.0, vz := 0.0) -> void:
	var f := Fx.new()
	f.pos = p
	f.vel = vel
	f.vz = vz
	f.grav = grav * 20.0
	f.life = life
	f.max_life = life
	f.color = col
	f.size = size
	f.drag = 1.5
	_fx.append(f)


func _puff(p: Vector2, vel: Vector2, col: Color, size: float, life: float, grow: float) -> void:
	var f := Fx.new()
	f.kind = 2
	f.pos = p
	f.vel = vel
	f.z = 4.0
	f.vz = 6.0
	f.life = life
	f.max_life = life
	f.color = col
	f.size = size
	f.grow = grow
	f.drag = 2.0
	_fx.append(f)


func _ring(p: Vector2, col: Color, r0: float, r1: float, life: float) -> void:
	var f := Fx.new()
	f.kind = 1
	f.on_water = true
	f.pos = p
	f.size = r0
	f.grow = (r1 - r0) / life
	f.life = life
	f.max_life = life
	f.color = col
	_fx.append(f)


func _splash(p: Vector2, scale: float) -> void:
	_ring(p, Color(C.FOAM, 0.9), 2.0, 10.0 * scale + 4.0, 0.6)
	for i in int(6 * scale) + 2:
		_pixel(p, Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(5, 25) * scale, C.FOAM, _rng.randf_range(0.4, 0.8), 2.0, 9.0, _rng.randf_range(40, 80) * sqrt(scale))


func _explosion(p: Vector2) -> void:
	_ring(p, Color(1, 0.9, 0.6, 0.9), 4.0, C.MINE_BLAST_RADIUS, 0.35)
	_ring(p, Color(C.FOAM, 0.8), 2.0, C.MINE_BLAST_RADIUS * 0.7, 0.8)
	for i in 22:
		var c: Color = [Color("fff4a0"), Color("ffb02e"), Color("ff5a1e"), Color("6b4428")][i % 4]
		_pixel(p, Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(20, 110), c, _rng.randf_range(0.4, 1.0), 3.0, 6.0, _rng.randf_range(30, 120))
	for i in 6:
		_puff(p + Vector2(_rng.randf_range(-10, 10), _rng.randf_range(-6, 6)), Vector2(0, -6), Color(0.25, 0.23, 0.22, 0.85), 6.0, 1.6, 10.0)
	Sfx.play("boom", p)
	var d := p.distance_to(Sfx.listener)
	if d < 500.0:
		shake.emit(7.0 * (1.0 - d / 500.0))


func _shake_near(p: Vector2, amount: float) -> void:
	var d := p.distance_to(Sfx.listener)
	if d < 600.0:
		shake.emit(amount * (1.0 - d / 600.0))


func _text(p: Vector2, s: String, col: Color, life: float, size: int) -> void:
	_texts.append({"pos": p, "text": s, "color": col, "t": 0.0, "life": life, "size": size})


func _update_ships_fx(delta: float) -> void:
	for v in ships.values():
		if not v.has_data:
			continue
		v.flash_t = maxf(0.0, v.flash_t - delta)
		# A springy roll: kicked by broadsides and hits, settles by itself.
		v.roll_v += (-v.roll * 30.0 - v.roll_v * 5.0) * delta
		v.roll += v.roll_v * delta
		if not v.alive():
			if _rng.randf() < 0.3 and v.f[S_SINK] < 3.5:
				_pixel(v.pos + Vector2(_rng.randf_range(-12, 12), _rng.randf_range(-5, 5)), Vector2.ZERO, C.FOAM, 0.6, 2.0, -1.0, 10.0)
			continue
		if not cam_rect.grow(120).has_point(v.pos):
			continue
		if v.is_boss():
			match boss_kind():
				C.Boss.GHOST: _ghost_fx(v)
				C.Boss.MONSTER: _monster_fx(v)
				C.Boss.SHARK: _shark_fx(v)
				_: _kraken_fx(v)
			continue
		var spd: float = v.f[S_SPEED]
		var fwd := Vector2.from_angle(v.rot)
		var side := Vector2(-fwd.y, fwd.x)
		v.wake_t -= delta
		if spd > 8.0 and v.wake_t <= 0.0:
			v.wake_t = 0.05
			for s in [-1.0, 1.0]:
				var f := Fx.new()
				f.on_water = true
				f.pos = v.pos - fwd * 13.0 + side * s * 3.0
				f.vel = side * s * 6.0 - fwd * 4.0
				f.life = 0.6 + spd / 120.0
				f.max_life = f.life
				f.color = Color(C.FOAM, 0.75)
				f.size = 2.0
				_fx.append(f)
			if spd > 60.0:
				var f := Fx.new()
				f.on_water = true
				f.pos = v.pos + fwd * 14.0 + side * _rng.randf_range(-3, 3)
				f.vel = side * _rng.randf_range(-20, 20)
				f.life = 0.35
				f.max_life = 0.35
				f.color = Color(1, 1, 1, 0.8)
				f.size = 2.0
				_fx.append(f)
		v.smoke_t -= delta
		var hp_frac: float = v.f[S_HP] / maxf(1.0, v.f[S_MAXHP])
		if v.smoke_t <= 0.0 and (hp_frac < 0.4 or v.flag(Sim.FLAG_BURNING)):
			v.smoke_t = 0.12 if v.flag(Sim.FLAG_BURNING) else 0.25
			var p: Vector2 = v.pos + fwd * _rng.randf_range(-8, 8)
			if v.flag(Sim.FLAG_BURNING):
				_pixel(p + Vector2(0, -8), Vector2(_rng.randf_range(-6, 6), 0), [Color("ffd23f"), Color("ff7a1e"), Color("ff3b1e")][_rng.randi() % 3], 0.5, 2.0, -2.0, 30.0)
			_puff(p + Vector2(0, -10), Vector2(_rng.randf_range(-4, 4), -8), Color(0.2, 0.2, 0.2, 0.55), 3.0, 1.2, 5.0)


func _kraken_fx(v: VShip) -> void:
	var spd: float = v.f[S_SPEED]
	if v.special_on():
		# Only bubbles give it away.
		if _rng.randf() < 0.5:
			var f := Fx.new()
			f.kind = 1
			f.on_water = true
			f.pos = v.pos + Vector2(_rng.randf_range(-14, 14), _rng.randf_range(-10, 10))
			f.size = 1.0
			f.grow = 6.0
			f.life = 0.7
			f.max_life = 0.7
			f.color = Color(C.FOAM, 0.8)
			_fx.append(f)
		return
	# A foamy churn all round the body, stronger when it moves.
	if _rng.randf() < 0.35 + spd / 150.0:
		var a := _rng.randf() * TAU
		var f := Fx.new()
		f.on_water = true
		f.pos = v.pos + Vector2(cos(a) * 30.0, sin(a) * 22.0)
		f.vel = Vector2.from_angle(a) * 8.0 - Vector2.from_angle(v.rot) * spd * 0.3
		f.life = 0.8
		f.max_life = 0.8
		f.color = Color(C.FOAM, 0.7)
		f.size = 2.0
		_fx.append(f)


func _ghost_fx(v: VShip) -> void:
	var spd: float = v.f[S_SPEED]
	var fwd := Vector2.from_angle(v.rot)
	# A cold green mist always drifts off the hull; a pale wake when it moves.
	if _rng.randf() < 0.4:
		_puff(v.pos + fwd * _rng.randf_range(-34, 30) + Vector2(_rng.randf_range(-10, 10), 0), Vector2(_rng.randf_range(-6, 6), -4), Color(0.55, 1.0, 0.7, 0.18 if not v.special_on() else 0.35), 4.0, 1.6, 8.0)
	if spd > 10.0 and _rng.randf() < 0.6:
		var side := Vector2(-fwd.y, fwd.x)
		for sgn in [-1.0, 1.0]:
			var f := Fx.new()
			f.on_water = true
			f.pos = v.pos - fwd * 30.0 + side * sgn * 8.0
			f.vel = side * sgn * 10.0 - fwd * 6.0
			f.life = 1.0
			f.max_life = 1.0
			f.color = Color(0.7, 1.0, 0.8, 0.6)
			f.size = 2.0
			_fx.append(f)


func _monster_fx(v: VShip) -> void:
	var spd: float = v.f[S_SPEED]
	var fwd := Vector2.from_angle(v.rot)
	var on_land := map.is_land(v.pos)
	# Churned water (or dust on an island) round its legs, more when it charges.
	if _rng.randf() < 0.3 + spd / 120.0:
		var a := _rng.randf() * TAU
		if on_land:
			_puff(v.pos + Vector2(cos(a) * 18.0, sin(a) * 12.0), -fwd * 10.0, Color(0.85, 0.75, 0.5, 0.5), 3.0, 0.8, 6.0)
		else:
			var f := Fx.new()
			f.on_water = true
			f.pos = v.pos + Vector2(cos(a) * 22.0, sin(a) * 15.0)
			f.vel = Vector2.from_angle(a) * 8.0 - fwd * spd * 0.3
			f.life = 0.8
			f.max_life = 0.8
			f.color = Color(C.FOAM, 0.7)
			f.size = 2.0
			_fx.append(f)
		# Each stomp through the shallows kicks up a splash, plus a bow wave when it's moving fast.
		if spd > 10.0 and _rng.randf() < 0.09 + spd / 900.0:
			_splash(v.pos + fwd * _rng.randf_range(-14.0, 16.0) + Vector2(-fwd.y, fwd.x) * _rng.randf_range(-14.0, 14.0), 0.7)
		if spd > 40.0 and _rng.randf() < 0.5:
			var side := Vector2(-fwd.y, fwd.x)
			for sgn in [-1.0, 1.0]:
				_pixel(v.pos + fwd * 26.0 + side * sgn * 6.0, side * sgn * 22.0 - fwd * 10.0, Color(C.FOAM, 0.85), 0.6, 2.0, 5.0, 25.0)
	if v.special_on() and _rng.randf() < 0.8:
		_pixel(v.pos - fwd * 20.0 + Vector2(_rng.randf_range(-10, 10), 0), -fwd * 40.0, C.FOAM, 0.5, 2.0, 6.0, 40.0)
	# Embers from the back plates.
	if _rng.randf() < 0.15:
		_pixel(v.pos + fwd * _rng.randf_range(-12, 10) - Vector2(0, 26), Vector2(_rng.randf_range(-6, 6), 0), StackArt.MONSTER_PLATE_HOT, 0.6, 1.0, -1.0, 20.0)
	# Fire breath: a jet of flame particles out of the jaws, the same cone the sim hurts.
	if v.flag(Sim.FLAG_BURNING):
		var mouth: Vector2 = v.pos + fwd * 36.0
		for i in 6:
			var a := v.rot + _rng.randf_range(-C.MONSTER_BREATH_ANGLE, C.MONSTER_BREATH_ANGLE) * 0.9
			var sp := _rng.randf_range(260.0, 360.0)
			var f := Fx.new()
			f.kind = 2
			f.pos = mouth
			f.z = 27.0
			f.vz = -36.0
			f.vel = Vector2.from_angle(a) * sp
			f.drag = 1.2
			f.life = C.MONSTER_BREATH_RANGE / sp * 1.25
			f.max_life = f.life
			f.size = 2.0
			f.grow = 9.0
			f.color = [Color("fff4a0"), Color("ffd23f"), Color("ff8a2a"), Color("ff4a1e")][_rng.randi() % 4]
			_fx.append(f)
		if _rng.randf() < 0.3:
			_puff(mouth + fwd * _rng.randf_range(60, 160), Vector2(0, -12), Color(0.2, 0.18, 0.16, 0.5), 5.0, 1.2, 10.0)


func _shark_fx(v: VShip) -> void:
	if v.flag(Sim.FLAG_BURNING):
		return   # in the air
	var spd: float = v.f[S_SPEED]
	var fwd := Vector2.from_angle(v.rot)
	var side := Vector2(-fwd.y, fwd.x)
	# A V-shaped bow wave off the snout and foam where the dorsal fin cuts the surface.
	if spd > 10.0 and _rng.randf() < 0.7:
		for sgn in [-1.0, 1.0]:
			var f := Fx.new()
			f.on_water = true
			f.pos = v.pos + fwd * 30.0 + side * sgn * 4.0
			f.vel = side * sgn * (14.0 + spd * 0.15) - fwd * 8.0
			f.life = 0.9
			f.max_life = 0.9
			f.color = Color(C.FOAM, 0.75)
			f.size = 2.0
			_fx.append(f)
	if v.special_on() and _rng.randf() < 0.5:
		# Frenzy: a trail of blood in the water.
		var f := Fx.new()
		f.kind = 1
		f.on_water = true
		f.pos = v.pos - fwd * 24.0 + side * _rng.randf_range(-6, 6)
		f.size = 2.0
		f.grow = 8.0
		f.life = 1.4
		f.max_life = 1.4
		f.color = Color(0.75, 0.08, 0.08, 0.6)
		_fx.append(f)


## How high a breaching Megalodon is (0 when it's in the sea), from the leap's event timing.
func _breach_lift(v: VShip) -> float:
	for b in _breaches:
		if b.id == v.id and render_t >= b.start and render_t <= b.land:
			var k: float = (render_t - b.start) / maxf(0.05, b.land - b.start)
			return sin(k * PI) * 70.0
	return 0.0


func _update_fx(delta: float) -> void:
	var i := 0
	while i < _fx.size():
		var f := _fx[i]
		f.life -= delta
		if f.life <= 0.0:
			_fx[i] = _fx[_fx.size() - 1]
			_fx.pop_back()
			continue
		f.pos += f.vel * delta
		f.vel *= maxf(0.0, 1.0 - f.drag * delta)
		if f.kind == 1:
			f.size += f.grow * delta
		elif f.kind == 2:
			f.size += f.grow * delta / f.max_life * 0.5
			f.z += f.vz * delta
		elif not f.on_water:
			f.vz -= f.grav * delta
			f.z += f.vz * delta
			if f.z < 0.0 and f.grav > 0.0:
				f.life = 0.0   # hit the water
		i += 1
	for id in _boats:
		var b: Dictionary = _boats[id]
		var tv: VShip = ships.get(b.target)
		if tv != null and tv.has_data:
			var to: Vector2 = tv.pos - b.pos
			b.pos += to.normalized() * minf(C.GHOST_BOAT_SPEED * delta, to.length())
			b["rot"] = to.angle()
		if _rng.randf() < 0.3:
			var f := Fx.new()
			f.on_water = true
			f.pos = b.pos
			f.life = 0.7
			f.max_life = 0.7
			f.color = Color(0.7, 1.0, 0.8, 0.6)
			f.size = 2.0
			_fx.append(f)
	var bi := 0
	while bi < _breaches.size():
		var b: Dictionary = _breaches[bi]
		if not b.landed and render_t >= b.land:
			b.landed = true
			_splash(b.to, 5.0)
			for ri in 3:
				_ring(b.to, Color(1, 1, 1, 0.9 - ri * 0.25), 12.0, C.SHARK_BREACH_RADIUS + ri * 12.0, 0.4 + ri * 0.2)
			Sfx.play("boom", b.to, 0.9)
			Sfx.play("splash", b.to)
			_shake_near(b.to, 11.0)
		if render_t > b.land + 0.5 or render_t < b.start - 1.0:
			_breaches.remove_at(bi)
		else:
			bi += 1
	var si := 0
	while si < _slams.size():
		var sl: Dictionary = _slams[si]
		if not sl.landed and render_t >= sl.hit_t:
			sl.landed = true
			_splash(sl.pos, 3.0)
			_ring(sl.pos, Color(1, 1, 1, 0.9), 6.0, C.KRAKEN_SLAM_RADIUS, 0.3)
			Sfx.play("boom", sl.pos, 0.8)
			_shake_near(sl.pos, 8.0)
		if render_t > sl.hit_t + 0.6 or render_t < sl.start - 1.0:
			_slams.remove_at(si)
		else:
			si += 1
	var j := 0
	while j < _texts.size():
		_texts[j].t += delta
		if _texts[j].t >= _texts[j].life:
			_texts.remove_at(j)
		else:
			j += 1


# =============================================================================================
# Drawing
# =============================================================================================

func _draw() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	var view := cam_rect.grow(160)
	# --- Water layer: harbour markings, wakes, rings, shadows ---
	var my := me()
	for i in map.docks.size():
		var d := map.docks[i]
		var pulse := 0.5 + 0.5 * sin(t * 3.0)
		var dest: bool = my != null and my.flag(Sim.FLAG_CARGO) and (my.f[S_CARGO_FROM] == -2 or my.f[S_CARGO_FROM] != i)
		var ring_col := Color(1.0, 0.85, 0.3, 0.35 + 0.4 * pulse) if dest else Color(1, 1, 1, 0.18 + 0.1 * pulse)
		_dashed_circle(d, C.DOCK_RADIUS, ring_col, 28, t * 0.3)
		_dashed_circle(d, C.HARBOR_RADIUS, Color(0.6, 1.0, 0.8, 0.12), 48, -t * 0.1)
	for f in _fx:
		if f.on_water:
			var a := f.life / f.max_life
			var c := f.color
			c.a *= a
			match f.kind:
				1:
					draw_arc(f.pos, f.size, 0.0, TAU, 24, c, 1.0)
				3:
					draw_set_transform(f.pos, f.grow, Vector2.ONE)
					draw_rect(Rect2(-f.size * 0.5, -1, f.size, 2), Color(f.color, minf(1.0, a * 2.0)))
					draw_set_transform_matrix(Transform2D.IDENTITY)
				_:
					draw_rect(Rect2(f.pos.floor(), Vector2(f.size, f.size * 0.5)), c)
	# Tentacle slam warnings: a red target that fills in until the tentacle lands.
	for sl in _slams:
		if sl.landed:
			continue
		var span: float = maxf(0.05, sl.hit_t - sl.start)
		var k := clampf((render_t - sl.start) / span, 0.0, 1.0)
		var blink := 0.6 + 0.4 * sin(t * 30.0)
		draw_circle(sl.pos, C.KRAKEN_SLAM_RADIUS * k, Color(1.0, 0.15, 0.1, 0.18))
		draw_arc(sl.pos, C.KRAKEN_SLAM_RADIUS, 0.0, TAU, 32, Color(1.0, 0.25, 0.15, blink), 1.5)
	# Megalodon landing spots: a red target that fills in until it crashes down.
	for b in _breaches:
		if b.landed:
			continue
		var bk := clampf((render_t - b.start) / maxf(0.05, b.land - b.start), 0.0, 1.0)
		var blink := 0.6 + 0.4 * sin(t * 30.0)
		draw_circle(b.to, C.SHARK_BREACH_RADIUS * bk, Color(1.0, 0.15, 0.1, 0.15))
		draw_arc(b.to, C.SHARK_BREACH_RADIUS, 0.0, TAU, 40, Color(1.0, 0.25, 0.15, blink), 1.5)
	# Team Battle: a coloured ring under every ship, so friend and foe read at a glance.
	if (mode == C.Mode.TEAMS or campaign) and state != C.Round.WARMUP:
		for v in ships.values():
			if v.has_data and v.alive() and v.side() >= 0 and not v.is_boss() and view.has_point(v.pos):
				var side: int = v.side() if not campaign else 1 - v.side()
				draw_arc(v.pos, 17.0, 0.0, TAU, 24, Color(C.side_color(side), 0.7 if campaign else 0.55), 1.5)
	# Ship shadows on the water.
	for v in ships.values():
		if v.has_data and v.alive() and view.has_point(v.pos):
			if v.is_boss():
				match boss_kind():
					C.Boss.GHOST:
						if not v.special_on():
							_draw_stack_layer(StackArt.ghost_atlas(), StackArt.GHOST_CW, StackArt.GHOST_CH, 6, v.pos + Vector2(4, 4), v.rot, Color(0, 0, 0, 0.3))
					C.Boss.MONSTER:
						# In the sea its legs are under water, so there's no ground to cast a shadow on.
						if map.is_land(v.pos):
							draw_set_transform(v.pos + Vector2(4, 4), v.rot, Vector2(1.8, 1.1))
							draw_circle(Vector2.ZERO, 18.0, Color(0, 0, 0, 0.3))
					C.Boss.SHARK:
						# Its body under the surface, darker the deeper.
						var air := _breach_lift(v)
						var ss := 1.0 - air / 140.0
						draw_set_transform(v.pos + Vector2(3, 3), v.rot, Vector2(2.6 * ss, 0.9 * ss))
						draw_circle(Vector2.ZERO, 14.0, Color(0.02, 0.08, 0.12, 0.45 * ss))
					_:
						var sh := 0.5 if v.special_on() else 0.3
						draw_set_transform(v.pos + Vector2(3, 4), v.rot, Vector2(1.0, 0.75))
						draw_circle(Vector2.ZERO, 30.0, Color(0, 0, 0, sh * 0.6))
						draw_circle(Vector2.ZERO, 22.0, Color(0.05, 0.0, 0.05, sh))
				draw_set_transform_matrix(Transform2D.IDENTITY)
				continue
			_draw_stack_layer(StackArt.ship_atlas(look_team(v), v.flag(Sim.FLAG_CARGO)), StackArt.SHIP_CW, StackArt.SHIP_CH, 3, v.pos + Vector2(3, 3), v.rot, Color(0, 0, 0, 0.28))
	draw_set_transform_matrix(Transform2D.IDENTITY)
	# Ball shadows.
	for b in balls.values():
		var age: float = render_t - b.t0 - b.delay
		if age >= 0.0:
			draw_circle(b.o + b.v * age, 1.5, Color(0, 0, 0, 0.3))

	# --- Ports always underneath (they sit at the map edges) ---
	for p in _ports:
		draw_texture(p.tex, p.pos)

	# --- Everything with height, sorted back to front ---
	# Island ground is flat, so it goes under everything (the Scorchasaur wades across islands and
	# must not be sorted behind one); only trees, ships and the like are depth-sorted.
	for isl in _islands:
		draw_texture(isl.tex, isl.pos)
	var items := []
	for id in pickups:
		var pk: Dictionary = pickups[id]
		if view.has_point(pk.pos):
			items.append([pk.pos.y, 1, id])
	for id in mines:
		var m: Dictionary = mines[id]
		if view.has_point(m.pos):
			items.append([m.pos.y, 2, id])
	for v in ships.values():
		if v.has_data and view.has_point(v.pos) and (v.alive() or v.f[S_SINK] < 4.0):
			if v.alive() and boss_hidden(v):
				continue
			items.append([v.pos.y, 3, v])
	for id in _boats:
		if view.has_point(_boats[id].pos):
			items.append([_boats[id].pos.y, 4, id])
	for tr in _trees:
		if view.grow(60).has_point(tr.pos):
			items.append([tr.pos.y + 1.0, 5, tr])
	items.sort_custom(func(a, b): return a[0] < b[0])
	for it in items:
		match it[1]:
			0:
				draw_texture(it[2].tex, it[2].pos)
			1:
				_draw_pickup(it[2], t)
			2:
				_draw_mine(it[2], t)
			3:
				if it[2].is_boss():
					match boss_kind():
						C.Boss.GHOST: _draw_ghost(it[2], t)
						C.Boss.MONSTER: _draw_monster(it[2], t)
						C.Boss.SHARK: _draw_shark(it[2], t)
						_: _draw_kraken(it[2], t)
				else:
					_draw_ship(it[2], t)
			4:
				_draw_boat(it[2], t)
			5:
				_draw_tree(it[2], t)

	# --- Slamming tentacles arc out of the sea onto their target ---
	for sl in _slams:
		var kv: VShip = ships.get(sl.owner)
		if kv == null or not kv.has_data:
			continue
		_draw_slam(kv, sl, t)

	# --- In the air: cannonballs and particles ---
	for b in balls.values():
		var age: float = render_t - b.t0 - b.delay
		if age < 0.0:
			continue
		var k := clampf(age / b.flight, 0.0, 1.0)
		var h := 64.0 * k * (1.0 - k) * 0.35 + 6.0 * (1.0 - k)
		var p: Vector2 = b.o + b.v * age - Vector2(0, h)
		if b.kind == C.Shot.GHOST:
			draw_circle(p, 3.0, Color(0.55, 1.0, 0.7, 0.3))
			draw_circle(p, 1.9, C.BOSS_COLORS[C.Boss.GHOST])
			draw_rect(Rect2(p.floor() - Vector2(1, 1), Vector2(1, 1)), Color.WHITE)
		elif b.kind == C.Shot.CHAIN:
			# Two small balls whirling on a chain.
			var arm := Vector2.from_angle(render_t * 22.0 + b.o.x) * 4.0
			draw_line(p - arm, p + arm, Color("9aa3ad"), 1.0)
			draw_circle(p - arm, 1.6, Color("151515"))
			draw_circle(p + arm, 1.6, Color("151515"))
		elif b.kind == C.Shot.GRAPE:
			draw_rect(Rect2(p.floor(), Vector2(2, 2)), Color("151515"))
		elif b.kind == C.Shot.FIRE:
			draw_circle(p, 2.2, Color("ff7a1e"))
			draw_rect(Rect2(p.floor() - Vector2(1, 1), Vector2(2, 2)), Color("ffe08a"))
			if _rng.randf() < 0.5:
				_pixel(p + Vector2(0, h), Vector2.ZERO, Color("ff5a1e"), 0.25, 2.0, 0.0, h)
		else:
			draw_circle(p, 1.8, Color("151515"))
			draw_rect(Rect2(p.floor() - Vector2(1, 1), Vector2(1, 1)), Color("8a8a8a"))
	for f in _fx:
		if f.on_water:
			continue
		var a := f.life / f.max_life
		var c := f.color
		if f.kind == 2:
			c.a *= a
			draw_circle(f.pos - Vector2(0, f.z), f.size, c)
		else:
			c.a *= minf(1.0, a * 2.0)
			draw_rect(Rect2((f.pos - Vector2(0, f.z)).floor(), Vector2(f.size, f.size)), c)
	# Lighthouse lamps.
	for p in _ports:
		var glow := 0.5 + 0.5 * sin(t * 2.0)
		draw_circle(p.lamp, 6.0 + glow * 3.0, Color(1.0, 0.9, 0.5, 0.15 + glow * 0.15))
		draw_rect(Rect2(p.lamp - Vector2(2, 2), Vector2(4, 3)), Color(1.0, 0.95, 0.6))


func _dashed_circle(c: Vector2, r: float, col: Color, segments: int, phase: float) -> void:
	for i in segments:
		var a0 := phase + i * TAU / segments
		draw_arc(c, r, a0, a0 + TAU / segments * 0.5, 4, col, 1.0)


func _draw_stack_layer(atlas: Texture2D, cw: int, ch: int, layer: int, pos: Vector2, rot: float, mod: Color) -> void:
	draw_set_transform(pos, rot, Vector2.ONE)
	draw_texture_rect_region(atlas, Rect2(-cw * 0.5, -ch * 0.5, cw, ch), Rect2(layer * cw, 0, cw, ch), mod)


## The sprite stack: each slice drawn rotated, one pixel higher than the last. Each slice is drawn
## twice, half a pixel apart, so at 2x zoom there are no gaps between layers.
func _draw_ship(v: VShip, t: float) -> void:
	var cargo := v.flag(Sim.FLAG_CARGO)
	var atlas := StackArt.ship_atlas(look_team(v), cargo, v.flash_t > 0.0)
	var side := Vector2.from_angle(v.rot + PI * 0.5)
	var sway := sin(t * 1.6 + v.id) * 0.035 + v.roll * 0.05
	var bob := sin(t * 2.1 + v.id * 1.3) * 0.7
	var sink: float = v.f[S_SINK] if not v.alive() else 0.0
	var drop := sink * 7.0                 # layers that have slipped under
	var tilt := sink * 0.15 * (1.0 if v.id % 2 == 0 else -1.0)
	var mod := Color.WHITE
	if v.flag(Sim.FLAG_SHIELD) and int(t * 10.0) % 2 == 0:
		mod.a = 0.55
	var first := int(drop)
	for i in range(first, StackArt.SHIP_LAYERS):
		var h := float(i) - drop
		for half in [0.0, 0.5]:
			var p: Vector2 = v.pos + Vector2(0, -(h + half) + bob) + side * sway * (h + half)
			_draw_stack_layer(atlas, StackArt.SHIP_CW, StackArt.SHIP_CH, i, p, v.rot + tilt * (h / 28.0), mod)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	if not v.alive():
		return
	if festive:
		_draw_ship_lights(v, t, bob, side, sway)
		_draw_santa_hat(v.pos + Vector2(0, -27.5 + bob) + side * sway * 27.5, 1.0, t, v.id)
	if v.flag(Sim.FLAG_SHIELD):
		var pulse := 0.5 + 0.5 * sin(t * 8.0)
		draw_arc(v.pos + Vector2(0, -8), 22.0, 0.0, TAU, 32, Color(0.75, 0.6, 1.0, 0.25 + 0.3 * pulse), 1.0)
	if v.flag(Sim.FLAG_SLOWED):
		# Chain shot wrapped round the masts, and shreds of sail coming away.
		for i in 7:
			var a := i * TAU / 7.0 + t * 1.5
			draw_rect(Rect2((v.pos + Vector2(cos(a) * 11.0, -17.0 + sin(a) * 4.0 + bob)).floor(), Vector2(2, 2)), Color("cfd8e2") if i % 2 == 0 else Color("76828e"))
		if _rng.randf() < 0.12:
			_pixel(v.pos + Vector2(_rng.randf_range(-9, 9), -18), Vector2(_rng.randf_range(-16, 16), 6), C.SAIL, 0.8, 2.0, 0.6, 10.0)
	var power: int = v.f[S_POWER]
	if power == C.Pick.SPEED and _rng.randf() < 0.4:
		_pixel(v.pos + Vector2(_rng.randf_range(-10, 10), -_rng.randf_range(10, 26)), -Vector2.from_angle(v.rot) * 50.0, Color(1, 1, 1, 0.7), 0.3, 1.0)


## The Kraken: eight writhing tentacles under a stacked mantle. Tentacles are chains of
## circles whose sideways wiggle travels from root to tip (a sine wave with a phase per segment).
func _draw_kraken(v: VShip, t: float) -> void:
	var sink: float = v.f[S_SINK] if not v.alive() else 0.0
	var drop := sink * 8.0
	var spd: float = v.f[S_SPEED]
	var white := v.flash_t > 0.0
	var skin := Color.WHITE if white else StackArt.KRAKEN_SKIN
	var skin_l := Color.WHITE if white else StackArt.KRAKEN_SKIN_LIGHT
	var skin_d := Color.WHITE if white else StackArt.KRAKEN_SKIN_DARK
	# Tentacles: the four at the back trail behind when it swims.
	if sink < 1.5:
		for i in 8:
			var base_a := v.rot + (i + 0.5) * TAU / 8.0
			var trail := clampf(spd / C.BOSS_SPEED[0], 0.0, 1.0)
			var back := absf(angle_difference(base_a, v.rot + PI)) < PI * 0.5
			var p := v.pos + Vector2.from_angle(base_a) * 12.0
			var dir := base_a
			if back:
				dir = lerp_angle(base_a, v.rot + PI, trail * 0.6)
			for seg in 11:
				var k := seg / 10.0
				var wig := sin(t * 4.0 - seg * 0.7 + i * 1.7) * (0.25 + k * 0.5)
				var a := dir + wig
				p += Vector2.from_angle(a) * 3.6
				var lift := sin(k * PI) * 5.0 + maxf(0.0, sin(t * 2.0 + i)) * k * 6.0 - drop
				if lift < -2.0:
					continue
				var r := lerpf(4.2, 1.2, k)
				var at := p - Vector2(0, lift)
				draw_circle(at + Vector2(0, 1), r, skin_d)
				draw_circle(at, r, skin if seg % 3 != 1 else skin_l)
				if seg % 2 == 0 and r > 2.0:
					draw_rect(Rect2((at + Vector2(0, r * 0.4)).floor(), Vector2(1, 1)), Color("f2c4cc"))
	# The mantle stack.
	var atlas := StackArt.kraken_atlas(white)
	var bob := sin(t * 1.3 + v.id) * 1.2
	var breathe := 1.0 + sin(t * 2.2) * 0.03
	var first := int(drop)
	for i in range(first, StackArt.KRAKEN_LAYERS):
		var h := float(i) - drop
		for half in [0.0, 0.5]:
			draw_set_transform(v.pos + Vector2(0, -(h + half) + bob), v.rot, Vector2(breathe, breathe))
			draw_texture_rect_region(atlas, Rect2(-StackArt.KRAKEN_C * 0.5, -StackArt.KRAKEN_C * 0.5, StackArt.KRAKEN_C, StackArt.KRAKEN_C),
				Rect2(i * StackArt.KRAKEN_C, 0, StackArt.KRAKEN_C, StackArt.KRAKEN_C))
	draw_set_transform_matrix(Transform2D.IDENTITY)
	if festive and v.alive():
		_draw_santa_hat(v.pos + Vector2.from_angle(v.rot) * -8.0 * breathe + Vector2(0, -StackArt.KRAKEN_LAYERS + bob), 1.8, t, v.id)


## The Mary Celeste: a big stacked galleon with a slow, heavy roll. In phantom form it turns
## see-through and flickers.
func _draw_ghost(v: VShip, t: float) -> void:
	var sink: float = v.f[S_SINK] if not v.alive() else 0.0
	var drop := sink * 10.0
	var white := v.flash_t > 0.0
	var atlas := StackArt.ghost_atlas(white)
	var side := Vector2.from_angle(v.rot + PI * 0.5)
	var sway := sin(t * 0.9 + v.id) * 0.025 + v.roll * 0.02
	var bob := sin(t * 1.2) * 1.0
	var mod := Color(1, 1, 1, 0.92 + 0.08 * sin(t * 7.0))
	if v.special_on():
		mod = Color(0.6, 1.0, 0.75, 0.22 + 0.12 * sin(t * 20.0))
	var first := int(drop)
	for i in range(first, StackArt.GHOST_LAYERS):
		var h := float(i) - drop
		for half in [0.0, 0.5]:
			var p: Vector2 = v.pos + Vector2(0, -(h + half) + bob) + side * sway * (h + half)
			_draw_stack_layer(atlas, StackArt.GHOST_CW, StackArt.GHOST_CH, i, p, v.rot + sink * 0.1 * (h / 40.0), mod)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	if festive and v.alive():
		_draw_santa_hat(v.pos + Vector2.from_angle(v.rot) * -7.0 + Vector2(0, -38.5 + bob) + side * sway * 38.5, 1.4, t, v.id, mod.a)
	# Lantern glows.
	if v.alive():
		var fwd := Vector2.from_angle(v.rot)
		for off in [27.0, -31.0]:
			var lp: Vector2 = v.pos + fwd * off - Vector2(0, 16 - bob)
			draw_circle(lp, 5.0 + sin(t * 5.0 + off) * 1.5, Color(0.55, 1.0, 0.7, 0.18 * mod.a))


## The Scorchasaur: a stacked reptile that wades with a heavy, rocking stride.
func _draw_monster(v: VShip, t: float) -> void:
	var sink: float = v.f[S_SINK] if not v.alive() else 0.0
	var drop := sink * 9.0
	var spd: float = v.f[S_SPEED]
	var white := v.flash_t > 0.0
	var hot := v.flag(Sim.FLAG_BURNING) or v.special_on() or int(t * 2.0) % 4 == 0
	var atlas := StackArt.monster_atlas(white, hot)
	StackArt.monster_atlas(false, not hot)   # bake both glow states up front, not mid-fight
	var stride := clampf(spd / C.BOSS_SPEED[2], 0.0, 1.5)
	var bob := -absf(sin(t * 6.0)) * 2.0 * stride + sin(t * 1.4) * 0.6
	var rock := sin(t * 6.0) * 0.06 * stride    # side-to-side waddle
	var side := Vector2.from_angle(v.rot + PI * 0.5)
	# Wading: the legs sink below the surface (eased, so it dips in and climbs out at the shore).
	var wade: float = move_toward(_wade.get(v.id, 0.0), 0.0 if map.is_land(v.pos) else WADE_DEPTH, get_process_delta_time() * 12.0)
	_wade[v.id] = wade
	var wet := wade / WADE_DEPTH
	_water_ring(v, t, wet, false)
	var first := int(drop + wade)
	for i in range(first, StackArt.MONSTER_LAYERS):
		var h := float(i) - drop - wade
		for half in [0.0, 0.5]:
			var p: Vector2 = v.pos + Vector2(0, -(h + half) + bob) + side * rock * (h + half) * 0.5
			_draw_stack_layer(atlas, StackArt.MONSTER_C, StackArt.MONSTER_C, i, p, v.rot, Color.WHITE)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	_water_ring(v, t, wet, true)
	if festive and v.alive():
		var head_h := 31.0 * StackArt.MONSTER_SCALE - wade
		_draw_santa_hat(v.pos + Vector2.from_angle(v.rot) * 22.0 * StackArt.MONSTER_SCALE + Vector2(0, -head_h + bob) + side * rock * head_h * 0.5, 1.6, t, v.id)
	if v.flag(Sim.FLAG_BURNING):
		var mouth: Vector2 = v.pos + Vector2.from_angle(v.rot) * 36.0 - Vector2(0, 27.0 - wade)
		draw_circle(mouth, 7.0 + sin(t * 40.0) * 2.0, Color(1.0, 0.8, 0.3, 0.5))


const WADE_DEPTH := 6.5

## Foam round a wading monster's waist: the far half is drawn under the body, the near half over its
## legs, so the water seems to lap against them.
func _water_ring(v: VShip, t: float, wet: float, front: bool) -> void:
	if wet <= 0.02:
		return
	var spd: float = v.f[S_SPEED]
	var wob := 1.0 + sin(t * 5.0) * 0.04
	draw_set_transform(v.pos + Vector2(0, 2), 0.0, Vector2(1.0, 0.62))
	var a0 := 0.0 if front else PI
	for k in 2:
		var r := (27.0 + float(k) * 5.0) * wob
		draw_arc(Vector2.ZERO, r, a0, a0 + PI, 20, Color(C.FOAM, (0.65 - float(k) * 0.3) * wet), 2.0 - float(k) * 0.5)
	if front and spd > 12.0:
		draw_arc(Vector2.ZERO, 31.0 * wob, a0 + 0.3, a0 + PI - 0.3, 16, Color(C.FOAM, 0.35 * wet), 1.0)
	draw_set_transform_matrix(Transform2D.IDENTITY)


## The Megalodon cruises half-submerged (the bottom slices are under the water line) with its
## tail swishing. In a breach it leaps clear of the water along an arc.
func _draw_shark(v: VShip, t: float) -> void:
	var sink: float = v.f[S_SINK] if not v.alive() else 0.0
	var drop := sink * 8.0
	var spd: float = v.f[S_SPEED]
	var white := v.flash_t > 0.0
	var atlas := StackArt.shark_atlas(white, v.special_on())
	var air := _breach_lift(v)
	var swim := clampf(spd / C.BOSS_SPEED[3], 0.3, 1.6)
	var wag := sin(t * 7.0 * swim) * 0.07 * swim if air <= 0.0 else 0.0
	var waterline := 3 if air <= 0.0 else 0
	var bob := sin(t * 1.5) * 0.8
	var first := maxi(int(drop), waterline)
	for i in range(first, StackArt.SHARK_LAYERS):
		var h := float(i) - drop - waterline + air
		for half in [0.0, 0.5]:
			_draw_stack_layer(atlas, StackArt.SHARK_CW, StackArt.SHARK_CH, i, v.pos + Vector2(0, -(h + half) + bob), v.rot + wag * (1.0 - float(i) / StackArt.SHARK_LAYERS), Color.WHITE)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	if festive and v.alive():
		_draw_santa_hat(v.pos + Vector2.from_angle(v.rot) * 20.0 + Vector2(0, -12.0 - air + bob), 1.4, t, v.id)


## A rowing boat crammed with skeletons, homing on its victim.
func _draw_boat(id: int, t: float) -> void:
	var b: Dictionary = _boats[id]
	var rot: float = b.get("rot", 0.0)
	draw_set_transform(b.pos + Vector2(0, sin(t * 6.0 + id) * 0.8), rot, Vector2.ONE)
	draw_rect(Rect2(-8, -3.5, 16, 7), StackArt.GHOST_WOOD_DARK)
	draw_rect(Rect2(-7, -2.5, 14, 5), StackArt.GHOST_WOOD)
	# Oars flicking back and forth.
	var o := sin(t * 10.0 + id) * 3.0
	for sx in [-1.0, 1.0]:
		draw_line(Vector2(o, sx * 3.0), Vector2(o - 2.0, sx * 8.0), Color("2e2a24"), 1.0)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	# The crew: little skulls bobbing in a row.
	var fwd := Vector2.from_angle(rot)
	for k in 3:
		var sp: Vector2 = b.pos + fwd * (k - 1) * 4.5 - Vector2(0, 4.0 + absf(sin(t * 8.0 + k + id)) * 1.5)
		draw_rect(Rect2(sp.floor() - Vector2(1, 1), Vector2(3, 3)), Color("e8e4d0"))
		draw_rect(Rect2(sp.floor() + Vector2(-1, 0), Vector2(1, 1)), Color("1a1a1a"))
	draw_circle(b.pos - Vector2(0, 4), 9.0, Color(0.55, 1.0, 0.7, 0.12))


# --- Festive decorations ------------------------------------------------------------------------

const LIGHT_COLORS := [Color("ff3b3b"), Color("ffd23f"), Color("3bff6a"), Color("3bb4ff"), Color("ff6ad8")]


## A Santa hat: a red cone flopping to one side, a white fur band and a bobbing pompom.
func _draw_santa_hat(p: Vector2, k: float, t: float, seed_i: int, alpha := 1.0) -> void:
	var flop := sin(t * 2.0 + seed_i) * 1.2
	var tip := p + Vector2(4.0 + flop, -7.0) * k
	var red := Color(0.85, 0.12, 0.12, alpha)
	draw_colored_polygon(PackedVector2Array([p + Vector2(-3.5, 0) * k, p + Vector2(3.5, 0) * k, tip]), red)
	draw_colored_polygon(PackedVector2Array([p + Vector2(0.5, -1) * k, p + Vector2(3.5, 0) * k, tip]), Color(0.6, 0.06, 0.08, alpha))
	draw_rect(Rect2(p + Vector2(-4.0, -0.5) * k, Vector2(8.0, 2.2) * k), Color(1, 1, 1, alpha))
	draw_circle(tip, 1.6 * k, Color(1, 1, 1, alpha))


## Fairy lights round the ship's rail, chasing in a loop.
func _draw_ship_lights(v: VShip, t: float, bob: float, side: Vector2, sway: float) -> void:
	var h := 7.5
	var lift := Vector2(0, -h + bob) + side * sway * h
	var i := 0
	for sgn in [-1.0, 1.0]:
		for x in range(-11, 13, 3):
			var hw := StackArt._hull_hw(float(x), 6)
			if hw <= 0.0:
				continue
			var local := Vector2(x, sgn * (hw - 0.5))
			var p: Vector2 = v.pos + local.rotated(v.rot) + lift
			var on := int(t * 6.0 - i * 0.5) % 3 != 0
			var c: Color = LIGHT_COLORS[(i + int(t * 2.0)) % LIGHT_COLORS.size()]
			if on:
				draw_circle(p, 2.0, Color(c, 0.25))
				draw_rect(Rect2(p.floor(), Vector2(1, 1)), c)
			else:
				draw_rect(Rect2(p.floor(), Vector2(1, 1)), c.darkened(0.6))
			i += 1


## A Christmas tree as a sprite stack drawn on the fly: tiers of green discs that shrink as they
## rise, dusted with snow, hung with twinkling baubles, and a star on top.
func _draw_tree(tr: Dictionary, t: float) -> void:
	var k: float = tr.size
	var base: Vector2 = tr.pos - Vector2(0, tr.base)
	var height := int(30 * k)
	draw_set_transform(base + Vector2(3, 2), 0.0, Vector2(1.0, 0.6))
	draw_circle(Vector2.ZERO, 9.0 * k, Color(0, 0, 0, 0.25))
	draw_set_transform_matrix(Transform2D.IDENTITY)
	for h in int(4 * k):
		draw_circle(base - Vector2(0, h), 1.8 * k, Color("5a3a1a"))
	var tiers := 3
	var trunk := int(4 * k)
	var tier_h := float(height - trunk) / tiers
	var rims := []   # [centre, radius, tier] of each tier's broad bottom layer
	for h in range(trunk, height):
		var u := float(h - trunk)
		var tier := mini(int(u / tier_h), tiers - 1)
		var in_tier := (u - tier * tier_h) / tier_h          # 0 at the bottom of a tier, 1 at its top
		var r := (1.0 - in_tier * 0.85) * (11.0 - tier * 2.8) * k + 0.8
		var c := Color("1e6b34") if h % 2 == 0 else Color("2a8a44")
		for half in [0.0, 0.5]:
			draw_circle(base - Vector2(0, h + half), r, c)
		if h == trunk + int(tier * tier_h) + 1:
			rims.append([base - Vector2(0, h), r, tier])
	# Second pass, so nothing above covers them: snow on each tier's ledge, then the baubles.
	for rim in rims:
		var cpos: Vector2 = rim[0]
		var r: float = rim[1]
		draw_arc(cpos, r - 0.8, PI * 0.9, TAU + PI * 0.1, 16, Color("eef4ff"), 1.6)
		draw_arc(cpos, r - 0.6, 0.15, PI - 0.15, 12, Color("124a22"), 1.0)
		for b in 5:
			var a := 0.3 + b * (PI - 0.6) / 4.0
			var bp: Vector2 = cpos + Vector2(cos(a) * r * 0.85, sin(a) * r * 0.5 - 1.0)
			var lit := int(t * 3.0 + b + rim[2] * 2) % 4 != 0
			var bc: Color = LIGHT_COLORS[(b + rim[2]) % LIGHT_COLORS.size()]
			if lit:
				draw_circle(bp, 3.4 * k, Color(bc, 0.22))
			draw_circle(bp, 1.5 * k, bc if lit else bc.darkened(0.5))
	# The star.
	var top: Vector2 = base - Vector2(0, height + 3.0 * k)
	var pts := PackedVector2Array()
	for j in 10:
		var rr := (4.0 if j % 2 == 0 else 1.8) * k
		pts.append(top + Vector2.from_angle(-PI * 0.5 + j * PI / 5.0) * rr)
	var glow := 0.5 + 0.5 * sin(t * 3.0 + tr.pos.x)
	draw_circle(top, 7.0 * k, Color(1.0, 0.9, 0.4, 0.15 + 0.15 * glow))
	draw_colored_polygon(pts, Color("ffe04a"))


## Falling snow over the whole screen. Flakes drift against the camera's movement, so they feel
## like they're in the world rather than stuck to the glass.
## Fog rolls in as a shader with a clear patch around your ship. A storm dims the sea, throws
## rain across it and rumbles. Lightning is a slow, soft glow, never a strobe.
func _update_weather(delta: float) -> void:
	_gloom = move_toward(_gloom, 0.0 if weather == C.Weather.CLEAR else 1.0, delta * 0.6)
	var m := me()
	_fog.visible = weather == C.Weather.FOG and _gloom > 0.0
	if _fog.visible:
		var xf := get_global_transform_with_canvas()
		var mat: ShaderMaterial = _fog.material
		var sees := m != null and m.has_data and not m.is_boss()
		mat.set_shader_parameter("screen", _fog.size)
		mat.set_shader_parameter("centre", xf * (m.pos if sees else cam_rect.get_center()))
		mat.set_shader_parameter("radius", C.FOG_SIGHT * xf.get_scale().x if sees else 9999.0)
		mat.set_shader_parameter("base", 0.0 if sees else 0.35)   # the projector sees through a light haze
		mat.set_shader_parameter("drift", cam_rect.position * xf.get_scale().x)
		mat.set_shader_parameter("amount", _gloom)
		mat.set_shader_parameter("time_s", Time.get_ticks_msec() / 1000.0)
	if weather == C.Weather.STORM:
		var now := Time.get_ticks_msec() / 1000.0
		if _next_bolt == 0.0:
			_next_bolt = now + 4.0
		elif now > _next_bolt:
			_bolt = now
			_next_bolt = now + _rng.randf_range(8.0, 16.0)
			get_tree().create_timer(_rng.randf_range(0.5, 1.6)).timeout.connect(func(): Sfx.play("thunder", null, 0.8, 0.2))
		var blow := C.wind(render_t)
		var vp := get_viewport_rect().size
		for r in _rain:
			r[0] += Vector2(blow.x * 9.0, r[1]) * delta
			r[0] = Vector2(fposmod(r[0].x, vp.x), fposmod(r[0].y, vp.y))


func _draw_storm() -> void:
	var vp := get_viewport_rect().size
	_overlay.draw_rect(Rect2(Vector2.ZERO, vp), Color(0.03, 0.07, 0.16, 0.34 * _gloom))
	var lean := Vector2(C.wind(render_t).x * 0.4, 22.0)
	for r in _rain:
		_overlay.draw_line(r[0], r[0] + lean, Color(0.8, 0.9, 1.0, 0.3 * _gloom), 1.5)
	var since := Time.get_ticks_msec() / 1000.0 - _bolt
	if since < 0.8:
		_overlay.draw_rect(Rect2(Vector2.ZERO, vp), Color(0.85, 0.9, 1.0, 0.22 * sin(since / 0.8 * PI)))


func _update_snow(delta: float) -> void:
	if not festive:
		return
	var cam := cam_rect.get_center()
	var moved := (cam - _last_cam) * cam_zoom * 0.6
	_last_cam = cam
	if moved.length() > 400.0:
		moved = Vector2.ZERO   # a camera jump (respawn): don't smear the snow
	var vp := get_viewport_rect().size
	for f in _snow:
		f[3] += delta
		f[0] += Vector2(sin(f[3] * 1.3) * 12.0, f[1]) * delta - moved
		f[0].x = fposmod(f[0].x, vp.x)
		f[0].y = fposmod(f[0].y, vp.y)


func _draw_snow() -> void:
	for f in _snow:
		var a: float = 0.55 + 0.15 * f[2]
		_overlay.draw_rect(Rect2(f[0].floor(), Vector2(f[2], f[2])), Color(1, 1, 1, a))


func _draw_slam(kv: VShip, sl: Dictionary, t: float) -> void:
	var span: float = maxf(0.05, sl.hit_t - sl.start)
	var k: float = (render_t - sl.start) / span
	if k < 0.0:
		return
	# Rises (0..1), then lies on the water a moment and sinks back (1..2).
	var reach := clampf(k, 0.0, 1.0)
	var fade := clampf(1.0 - (render_t - sl.hit_t) / 0.6, 0.0, 1.0) if k > 1.0 else 1.0
	var from: Vector2 = kv.pos
	var to: Vector2 = sl.pos
	var col := Color(StackArt.KRAKEN_SKIN, fade)
	var col_l := Color(StackArt.KRAKEN_SKIN_LIGHT, fade)
	var n := 16
	for seg in n:
		var u := float(seg) / (n - 1)
		if u > reach:
			break
		var ground := from.lerp(to, u)
		# Before landing the arm arches high; once it lands it lies flat.
		var lift_k := 1.0 - smoothstep(0.7, 1.0, k)   # high arch while winding up, slaps down at the end
		var arch := maxf(sin(u * PI) * 46.0 * lift_k, sin(u * PI) * 6.0)
		var r := lerpf(6.0, 2.5, u)
		var at := ground - Vector2(0, arch + 4.0)
		draw_circle(at + Vector2(0, 1.5), r, Color(StackArt.KRAKEN_SKIN_DARK, fade))
		draw_circle(at, r, col if seg % 3 else col_l)


func _draw_pickup(id: int, t: float) -> void:
	var pk: Dictionary = pickups[id]
	var atlas := StackArt.small_atlas(pk.type)
	var age: float = render_t - pk.born
	var pop := clampf(age * 3.0, 0.0, 1.0)   # rises out of the water when spawned
	var bob := sin(t * 3.0 + id) * 1.2
	var rot := t * 1.4 + id
	var col: Color = C.PICK_COLORS[pk.type]
	var pulse := 0.5 + 0.5 * sin(t * 5.0 + id)
	draw_arc(pk.pos, 9.0 + pulse * 2.0, 0.0, TAU, 20, Color(col, 0.25 + 0.25 * pulse), 1.0)
	var layers := StackArt.SMALL_LAYERS
	for i in layers:
		var h := (float(i) - 2.0) * pop
		if h < -1.0:
			continue
		_draw_stack_layer(atlas, StackArt.SMALL_C, StackArt.SMALL_C, i, pk.pos + Vector2(0, -h + bob), rot, Color.WHITE)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	if pk.type == C.Pick.COIN and int(t * 6.0 + id) % 5 == 0:
		draw_rect(Rect2(pk.pos + Vector2(_rng.randi_range(-4, 3), -6 + bob), Vector2(1, 1)), Color.WHITE)


func _draw_mine(id: int, t: float) -> void:
	var m: Dictionary = mines[id]
	var atlas := StackArt.small_atlas(-1)
	var bob := sin(t * 2.4 + id * 0.7) * 1.0
	var rot := sin(t * 0.5 + id) * 0.6
	for i in StackArt.SMALL_LAYERS:
		_draw_stack_layer(atlas, StackArt.SMALL_C, StackArt.SMALL_C, i, m.pos + Vector2(0, -(i - 2) + bob), rot, Color.WHITE)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	# The fuse spark: blinks faster on kegs players dropped.
	var rate := 8.0 if m.owner >= 0 else 3.0
	if int(t * rate + id) % 2 == 0:
		draw_rect(Rect2(m.pos + Vector2(-1, -9 + bob), Vector2(2, 2)), Color("ff3b2e"))
		draw_circle(m.pos + Vector2(0, -8 + bob), 4.0, Color(1, 0.3, 0.2, 0.25))


# --- Screen-space overlay: names, health bars, popup numbers (crisp text at any zoom) ---------

func _draw_overlay() -> void:
	if weather == C.Weather.STORM:
		_draw_storm()
	if festive:
		_draw_snow()
	var xf := get_global_transform_with_canvas()
	for v in ships.values():
		if not v.has_data or not v.alive() or not cam_rect.grow(40).has_point(v.pos):
			continue
		if boss_hidden(v) or not in_sight_ship(v):
			continue
		var sp: Vector2 = xf * (v.pos + Vector2(0, -36 if not v.is_boss() else -56))
		var col := ship_color(v)
		if campaign and v.side() == 0:
			col = Color.WHITE if v.id == my_id else Color("9ccbff")     # friends in blue, whatever their sails
		var label: String = v.name if not v.is_boss() or v.name in C.BOSS_NAMES else "%s (%s)" % [v.name, C.BOSS_NAMES[boss_kind()].trim_prefix("The ").to_upper()]
		if v.away() and v.id != my_id:
			label += " (away)"
		var wanted: bool = v.flag(Sim.FLAG_WANTED)
		var fs := int(15 * Settings.text_scale())
		var w := FONT.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		_overlay.draw_string_outline(FONT, sp + Vector2(-w * 0.5, 0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.8))
		_overlay.draw_string(FONT, sp + Vector2(-w * 0.5, 0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col.lightened(0.15) if col.get_luminance() < 0.25 else col)
		if wanted:
			_draw_skull(sp + Vector2(-w * 0.5 - 18, -12), 2.0)
		# Health bar.
		var frac := clampf(v.f[S_HP] / maxf(1.0, v.f[S_MAXHP]), 0.0, 1.0)
		var bw := 44.0 if not v.is_boss() else 90.0
		var bp: Vector2 = sp + Vector2(-bw * 0.5, 5)
		_overlay.draw_rect(Rect2(bp - Vector2(1, 1), Vector2(bw + 2, 6)), Color(0, 0, 0, 0.7))
		var hc := Color("5fd35f") if frac > 0.5 else (Color("f2d13a") if frac > 0.25 else Color("ff4b3b"))
		_overlay.draw_rect(Rect2(bp, Vector2(bw * frac, 4)), hc)
		if v.flag(Sim.FLAG_CARGO):
			_overlay.draw_rect(Rect2(bp + Vector2(bw + 4, -2), Vector2(7, 7)), Color("c89552"))
			_overlay.draw_rect(Rect2(bp + Vector2(bw + 4, -2), Vector2(7, 7)), Color("5a3a1a"), false, 1.0)
	for tx in _texts:
		var k: float = tx.t / tx.life
		var p: Vector2 = xf * (tx.pos + Vector2(0, -k * 20.0))
		var c: Color = tx.color
		c.a = 1.0 - k * k
		var w := FONT.get_string_size(tx.text, HORIZONTAL_ALIGNMENT_LEFT, -1, tx.size).x
		_overlay.draw_string_outline(FONT, p - Vector2(w * 0.5, 0), tx.text, HORIZONTAL_ALIGNMENT_LEFT, -1, tx.size, 4, Color(0, 0, 0, c.a * 0.8))
		_overlay.draw_string(FONT, p - Vector2(w * 0.5, 0), tx.text, HORIZONTAL_ALIGNMENT_LEFT, -1, tx.size, c)


## A tiny pixel skull for wanted pirates, drawn from a bitmap.
func _draw_skull(at: Vector2, px: float, target: CanvasItem = null) -> void:
	var ci := target if target else _overlay
	var rows := ["01110", "11111", "10101", "11111", "01010"]
	for y in rows.size():
		for x in 5:
			if rows[y][x] == "1":
				ci.draw_rect(Rect2(at + Vector2(x, y) * px, Vector2(px, px)), Color("f4f0e0"))
			elif y == 2 or y == 4:
				ci.draw_rect(Rect2(at + Vector2(x, y) * px, Vector2(px, px)), Color("c42a2a"))
