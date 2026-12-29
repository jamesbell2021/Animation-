class_name Game
extends Node2D
## One play session. Wires together: the Sim (host only), the View, the HUD, the camera,
## local input and the network.

signal quit_to_menu(reason: String)
signal mission_over(choice: String)      # "retry", "continue" (after a win) or "port"

var is_host := false
var spectator := false
var sim: Sim
var view: View
var hud: Hud
var camera: Camera2D
var pad: TouchPad           # on-screen controls, on phones only
var guide: Guide            # tips for beginners
var my_id := -1
var solo := false            # no network: the game can be paused
var mission: Mission = null
var mission_id := ""         # a campaign mission's save name; "" for custom missions
var payout: Array = []       # the gold lines on the mission results screen
var paused := false
var autopilot := false       # testing: the computer sails your ship
var ip_list: Array[String] = []

# Local controls (also read by the HUD)
var sail := 0
var follow_id := -1
var overview := false

var _life := -1
var _fire := [0, 0]
var _hold_t := [0.0, 0.0]
var _mine := 0
var _input_t := 0.0
var _snap_t := 0.0
var _stats_t := 0.0
var _shake := 0.0
var _zoom := 2.0
var _minutes_idx := 1
var _esc_t := 0.0
var _rng := RandomNumberGenerator.new()
var _napped := false         # this phone has just been asleep
## Headless testing: drive this player with random inputs.
var random_input := false

# Host: keeping an eye on the players (see Sim.first_mate)
const QUIET := 3.0           # seconds without a word before a bot takes the helm...
const MISSED := 6.0          # ...and before everyone's told
var _quiet := {}             # peer -> seconds since we last heard from them
var _knocking: Array = []    # people whose ship still seems to have a captain: {peer, name, team, who, t}


func _build(seed_value: int, local: bool) -> void:
	view = View.new()
	add_child(view)
	view.setup(seed_value, my_id, local)
	camera = Camera2D.new()
	camera.zoom = Vector2(_zoom, _zoom)
	add_child(camera)
	camera.make_current()
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	hud = Hud.new()
	hud.view = view
	hud.game = self
	layer.add_child(hud)
	if Touch.on:
		pad = TouchPad.new()
		pad.hud = hud
		pad.game = self
		layer.add_child(pad)
	if not spectator:
		guide = Guide.new(self)
	view.feed.connect(hud.add_feed)
	view.banner.connect(hud.show_banner)
	view.coins.connect(func(at, n): hud.fly_coins(view.get_global_transform_with_canvas() * at, n))
	view.shake.connect(_on_shake)
	view.round_changed.connect(_on_round_changed)
	view.respawned.connect(func(_l): sail = 0)
	ip_list = Net.local_ips()
	Music.set_mode(true)


# =============================================================================================
# Starting
# =============================================================================================

func start_host(player_name: String, team: int, spectate: bool, bots: int, minutes: int, seed_value: int, mode := C.Mode.PLUNDER, boss_by_ai := true, skill := C.Skill.NORMAL, weather := C.Weather.CLEAR) -> void:
	is_host = true
	spectator = spectate
	sim = Sim.new()
	sim.round_minutes = minutes
	sim.mode = mode
	sim.boss_ai = boss_by_ai
	sim.bot_skill = skill
	sim.weather_pick = weather
	_minutes_idx = maxi(0, C.ROUND_LENGTHS.find(minutes))
	sim.setup(seed_value)
	if not spectate:
		var s := sim.add_ship(player_name, team, 1, false)
		my_id = s.id
	for i in bots:
		sim.add_bot()
	_build(seed_value, true)
	view.apply_welcome(sim.welcome_state())
	sim.take_events()   # the welcome state already contains everything those events described
	Net.player_hello.connect(_on_hello)
	Net.player_left.connect(_on_left)
	Net.player_input.connect(_on_remote_input)
	Net.player_buy.connect(_on_remote_buy)
	if spectate:
		_zoom = 1.5


## A single-player mission: no network, one round, straight into the countdown.
func start_mission(spec: Dictionary, id: String, player_name: String, team: int) -> void:
	is_host = true
	solo = true
	mission_id = id
	sim = Sim.new()
	sim.mode = Mission.mode_for(spec)
	sim.weather_pick = Mission.weather_for(spec)
	sim.bot_skill = Profile.difficulty
	sim.setup(int(Mission._num(spec, "map_seed", 1)))
	sim._rng.randomize()     # the same map every time, but not the same fight
	mission = Mission.new(spec, Profile.difficulty)
	var me := sim.add_ship(player_name, 2 if team == 9 else team, 1, false)   # black sails are the enemy's
	my_id = me.id
	mission.player_id = my_id
	if id != "":
		mission.fit_out(Profile.up, Profile.ammo)
	else:
		mission.fit_out([0, 0, 0, 0], -1)
	sim.mission = mission
	sim.start_countdown()
	if autopilot:
		me.bot = BotBrain.new(randi(), C.Skill.NORMAL)
		me.bot.orders = "auto"
	_build(sim.map.map_seed, true)
	view.campaign = true
	view.apply_welcome(sim.welcome_state())
	sim.take_events()
	_on_round_changed(C.Round.COUNTDOWN, C.COUNTDOWN_TIME, {})


func start_client(you_id: int, state: Dictionary) -> void:
	is_host = false
	my_id = you_id
	_build(state.seed, false)
	view.apply_welcome(state)
	Net.got_snapshot.connect(view.push_snapshot)
	Net.got_events.connect(view.push_events)
	Net.got_stats.connect(view.push_stats)
	Net.woke.connect(func(): _napped = true)


## We dropped out, and the host has let us back in.
func back_in(you_id: int, state: Dictionary) -> void:
	my_id = you_id
	_life = -1
	_fire = [0, 0]
	_mine = 0
	sail = 0
	view.catch_up(you_id, state)
	hud.show_banner("You're back at the helm!", Color("9fffb0"), false)


func _exit_tree() -> void:
	Haptics.stop()
	for sig in [Net.player_hello, Net.player_left, Net.player_input, Net.player_buy, Net.got_snapshot, Net.got_events, Net.got_stats, Net.woke]:
		for c in sig.get_connections():
			if c.callable.get_object() == self or c.callable.get_object() == view:
				sig.disconnect(c.callable)


# =============================================================================================
# Host: network callbacks
# =============================================================================================

func _on_hello(peer: int, player_name: String, team: int, who: String) -> void:
	if sim.ship_for_peer(peer) == null:
		_knocking.append({"peer": peer, "name": player_name, "team": team, "who": who, "t": 0.0})
		_answer_door(0.0)


## Lets people in. Someone who dropped out gets their old ship back. If that ship still seems to have
## a captain, wait a moment: either the old connection goes quiet, or it's two different people.
func _answer_door(delta: float) -> void:
	for k in _knocking.duplicate():
		k.t += delta
		var old := sim.ship_of(k.who)
		var quiet: float = INF if old == null or old.peer == 0 else _quiet.get(old.peer, 0.0)
		# Versions before 2.2 only give a name, and two people can share one. So be surer it's them.
		var has_id: bool = not k.who.begins_with("/")
		if old and quiet > (2.0 if has_id else 8.0):
			_knocking.erase(k)
			_hand_back(old, k.peer)
		elif old == null or (k.t > 3.0 if has_id else quiet < 2.0):
			_knocking.erase(k)
			_let_in(k)


func _let_in(k: Dictionary) -> void:
	if sim.human_count() >= C.MAX_SHIPS:
		Net.reject(k.peer, "This game is full (%d ships)." % C.MAX_SHIPS)
		return
	var s := sim.add_ship(k.name, k.team, k.peer, false)
	if s == null:
		Net.reject(k.peer, "This game is full.")
		return
	s.who = k.who
	_quiet[k.peer] = 0.0
	_flush_events()   # everyone else hears about the new ship first...
	Net.welcome(k.peer, s.id, sim.welcome_state())   # ...then the newcomer gets the whole world


func _hand_back(s: SimShip, peer: int) -> void:
	var old_peer := s.peer
	s.missed = true      # so everyone hears they're back
	sim.captain_back(s, peer)
	_quiet[peer] = 0.0
	if old_peer > 1:
		_quiet.erase(old_peer)
		Net.drop(old_peer)
	_flush_events()
	Net.welcome(peer, s.id, sim.welcome_state())


func _on_left(peer: int) -> void:
	_quiet.erase(peer)
	_knocking = _knocking.filter(func(k): return k.peer != peer)
	var s := sim.ship_for_peer(peer)
	if s == null:
		return
	if sim.round_state == C.Round.WARMUP:
		sim.remove_ship(s.id)      # nothing to come back to yet
	else:
		sim.captain_gone(s)


func _on_remote_input(peer: int, life: int, sail_lv: int, rudder: float, fl: int, fr: int, mine: int) -> void:
	_quiet[peer] = 0.0
	var s := sim.ship_for_peer(peer)
	if s:
		if s.bot:
			sim.captain_back(s, peer, [fl, fr], mine)
		sim.set_input(s.id, life, sail_lv, rudder, fl, fr, mine)


## Has anyone gone quiet? Their phone is probably locked. A bot looks after the ship until they're back.
func _check_captains(delta: float) -> void:
	for s in sim.ships.values():
		if s.peer > 1:
			_quiet[s.peer] = _quiet.get(s.peer, 0.0) + delta
			if _quiet[s.peer] > QUIET:
				sim.first_mate(s)
			if _quiet[s.peer] > MISSED:
				sim.announce_gone(s)
	_answer_door(delta)


func _on_remote_buy(peer: int, kind: int) -> void:
	var s := sim.ship_for_peer(peer)
	if s:
		sim.buy(s.id, kind)


func bot_count() -> int:
	return sim.ships.size() - sim.human_count() if sim else 0


func boss_ai() -> bool:
	return sim.boss_ai if sim else true


func round_minutes() -> int:
	return C.ROUND_LENGTHS[_minutes_idx]


func _flush_events() -> void:
	var events := sim.take_events()
	if events.is_empty():
		return
	view.push_events(events)
	Net.broadcast_events(events)


# =============================================================================================
# The loop
# =============================================================================================

func _physics_process(delta: float) -> void:
	if is_host:
		_read_local_input(delta)
		if paused:
			return
		if my_id >= 0 and not autopilot:
			sim.set_input(my_id, _life, sail, _rudder(), _fire[0], _fire[1], _mine)
		if not solo:
			_check_captains(delta)
		sim.tick(delta)
		_flush_events()
		if mission:
			for line in mission.take_radio():
				hud.radio(line)
		var snap := sim.snapshot()
		view.push_snapshot(snap)
		_snap_t -= delta
		if _snap_t <= 0.0:
			_snap_t += 1.0 / C.SNAP_RATE
			Net.broadcast_snapshot(snap)
		_stats_t -= delta
		if _stats_t <= 0.0:
			_stats_t = 0.5
			var st := sim.stats()
			view.push_stats(st)
			Net.broadcast_stats(st)
			Net.host_info = "%d/%d ships, %s, %s" % [sim.ships.size(), C.MAX_SHIPS, C.MODE_SHORT[sim.mode].to_lower(), ["warm-up", "starting", "round on", "round over"][sim.round_state]]
	else:
		_read_local_input(delta)
		_input_t -= delta
		if _input_t <= 0.0:
			# If the host has gone quiet, don't fill its letterbox.
			_input_t += 1.0 / C.INPUT_RATE if Net.silence < 1.5 else 0.5
			Net.send_input(_life, sail, _rudder(), _fire[0], _fire[1], _mine)


func _process(delta: float) -> void:
	var me := view.me()
	# Track our ship's life number: on a respawn the sails are furled again.
	if me and me.has_data:
		var life: int = me.f[View.S_LIFE]
		if life != _life:
			_life = life
			sail = 0
		if _napped and Net.silence < 0.5:
			_napped = false
			if int(me.f[View.S_DOCKED]) >= 0:
				sail = 0      # the first mate brought her into port: don't shoot straight out again
	if guide and not paused and not autopilot and not random_input:
		guide.update(delta)
	_update_camera(delta)
	_esc_t = maxf(0.0, _esc_t - delta)
	Music.set_intense(view.state == C.Round.PLAYING and view.round_t < 30.0)


func _on_shake(amount: float) -> void:
	_shake = maxf(_shake, amount)
	if not spectator:
		Haptics.from_shake(amount)


func _rudder() -> float:
	if random_input:
		return sin(Time.get_ticks_msec() / 1000.0 * 0.7 + my_id)
	if pad and pad.steering() and view.me():
		return pad.rudder(view.me().rot)
	return Input.get_axis("steer_left", "steer_right")


func change_sail(by: int) -> void:
	sail = clampi(sail + by, 0, 3)
	Sfx.play("blip", null, 0.35 + by * 0.05)


func drop_keg() -> void:
	_mine += 1


## Phones: pushing the stick while stopped also hoists some sail, or nothing would happen.
func set_off() -> void:
	var me := view.me()
	if me and me.has_data and sail == 0 and absf(me.f[View.S_SPEED]) < 8.0:
		sail = 2


func pause() -> void:
	paused = true
	Haptics.stop()


func leave() -> void:
	if solo:
		_leave_solo()
	else:
		quit_to_menu.emit("")


## Android's Back button and swipe.
func go_back() -> void:
	if mission and view.state == C.Round.ENDED:
		_mission_key(KEY_ESCAPE)
	elif hud.show_scores:
		hud.show_scores = false
	elif paused:
		paused = false
	elif solo:
		pause()
	elif pad:
		pad.leaving = not pad.leaving


## Auto-fire: is an enemy off this side, and close enough to hit?
func _lined_up(side: int) -> bool:
	var me := view.me()
	if me == null or not me.has_data or me.is_boss() or float(me.f[View.S_RL if side == 0 else View.S_RR]) < 1.0:
		return false
	var out := me.rot + (-PI * 0.5 if side == 0 else PI * 0.5)
	for v in view.ships.values():
		if view.is_enemy(v) and view.in_sight_ship(v) and not (v.is_boss() and view.boss_hidden(v)):
			var to: Vector2 = v.pos - me.pos
			if to.length() < C.BALL_SPEED * C.BALL_FLIGHT * 0.85 and absf(angle_difference(out, to.angle())) < 0.22:
				return true
	return false


func _notification(what: int) -> void:
	# A call came in or the phone was locked. On a network the battle goes on without you.
	if what == NOTIFICATION_APPLICATION_PAUSED or (what == NOTIFICATION_APPLICATION_FOCUS_OUT and Touch.on):
		if pad:
			pad.release_all()
		if solo and view and view.state != C.Round.ENDED:
			pause()


func _read_local_input(delta: float) -> void:
	if random_input:
		sail = 3
		if _rng.randf() < delta * 0.8:
			_fire[_rng.randi() % 2] += 1
		return
	if pad == null and not get_window().has_focus():
		return
	for side in 2:
		var action := "fire_port" if side == 0 else "fire_starboard"
		if Input.is_action_pressed(action) or (pad and (pad.holding(action) or (Touch.auto_fire and _lined_up(side)))):
			_hold_t[side] -= delta
			if _hold_t[side] <= 0.0:
				_hold_t[side] = 0.25   # holding the button keeps firing whenever the guns are ready
				_fire[side] += 1
		else:
			_hold_t[side] = 0.0


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("sail_up"):
		change_sail(1)
	elif event.is_action_pressed("sail_down"):
		change_sail(-1)
	elif event.is_action_pressed("drop_mine"):
		if spectator:
			_next_follow()
		else:
			drop_keg()
	elif event.is_action_pressed("scores"):
		hud.show_scores = true
	elif event.is_action_released("scores"):
		hud.show_scores = false
	elif event.is_action_pressed("zoom_in"):
		_zoom = clampf(_zoom + 0.25, 1.0, 3.0)
	elif event.is_action_pressed("zoom_out"):
		_zoom = clampf(_zoom - 0.25, 1.0, 3.0)
	elif pad == null and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var k := hud.shop_hit(event.position)
		if k >= 0:
			_buy(k)
			get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		var key: int = event.physical_keycode
		if mission and view.state == C.Round.ENDED:
			_mission_key(key)
		elif paused:
			match key:
				KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER: paused = false
				KEY_BACKSPACE: _leave_solo()
				KEY_R:
					if mission:
						mission_over.emit("retry")
		elif solo and key == KEY_ESCAPE:
			pause()
		elif key >= KEY_1 and key <= KEY_4:
			_buy(key - KEY_1)
		elif key == KEY_ESCAPE:
			if _esc_t > 0.0:
				quit_to_menu.emit("")
			else:
				_esc_t = 2.0
				hud.show_banner("Press ESC again to leave", Color.WHITE, false)
		elif key == KEY_N:
			hud.show_banner("Music on" if Music.toggle() else "Music off", Color.WHITE, false)
		elif key == KEY_M and spectator:
			overview = not overview
		elif is_host and mission == null:
			_host_key(key)


func _leave_solo() -> void:
	if mission:
		mission_over.emit("port")
	else:
		quit_to_menu.emit("")


func _mission_key(key: int) -> void:
	if hud.results_t < 1.0:
		return    # so a stray key press in the last fight can't skip the results
	match key:
		KEY_ENTER, KEY_KP_ENTER:
			mission_over.emit("continue" if view.results.get("won", false) else "retry")
		KEY_R: mission_over.emit("retry")
		KEY_ESCAPE, KEY_BACKSPACE: mission_over.emit("port")


func _host_key(key: int) -> void:
	match key:
		KEY_ENTER, KEY_KP_ENTER:
			if sim.round_state == C.Round.WARMUP:
				sim.round_minutes = round_minutes()
				sim.start_countdown()
			elif sim.round_state == C.Round.ENDED:
				sim.back_to_warmup()
		KEY_EQUAL, KEY_KP_ADD:
			if sim.round_state == C.Round.WARMUP and sim.ships.size() < C.MAX_SHIPS:
				sim.add_bot()
		KEY_MINUS, KEY_KP_SUBTRACT:
			if sim.round_state == C.Round.WARMUP:
				sim.remove_one_bot()
		KEY_R:
			if sim.round_state == C.Round.WARMUP:
				_minutes_idx = (_minutes_idx + 1) % C.ROUND_LENGTHS.size()
				sim.round_minutes = round_minutes()
		KEY_G:
			if sim.round_state == C.Round.WARMUP:
				sim.mode = (sim.mode + 1) % C.MODE_NAMES.size()
				Sfx.play("blip")
		KEY_V:
			if sim.round_state == C.Round.WARMUP:
				sim.weather_pick = (sim.weather_pick + 1) % C.WEATHER_NAMES.size()
				Sfx.play("blip")
		KEY_B:
			if sim.round_state == C.Round.WARMUP:
				set_bot_skill((sim.bot_skill + 1) % C.SKILL_NAMES.size())
				Sfx.play("blip")
		KEY_K:
			if sim.round_state == C.Round.WARMUP:
				sim.boss_ai = not sim.boss_ai
				Sfx.play("blip")


func set_bot_skill(skill: int) -> void:
	sim.bot_skill = skill
	for s in sim.ships.values():
		if s.bot:
			s.bot.skill = skill


func _buy(kind: int) -> void:
	if spectator:
		return
	if is_host:
		sim.buy(my_id, kind)
	else:
		Net.send_buy(kind)


func _on_round_changed(state: int, _t: float, _results: Dictionary) -> void:
	match state:
		C.Round.ENDED when mission:
			hud.results_t = 0.0
			if mission_id != "":
				payout = Profile.bank(mission_id, int(Mission._num(mission.spec, "reward", 0)), _results)
		C.Round.COUNTDOWN when mission:
			hud.show_banner(Mission.goal_text(mission.spec), Color("ffd23f"), true)
			for i in 3:
				get_tree().create_timer(float(i)).timeout.connect(func(): Sfx.play("count"))
		C.Round.PLAYING when mission:
			pass    # the first mate takes it from here
		C.Round.COUNTDOWN:
			hud.show_banner("Round starting! Gold and upgrades reset.", Color("ffd23f"), true)
			for i in 3:
				get_tree().create_timer(float(i)).timeout.connect(func(): Sfx.play("count"))
		C.Round.PLAYING:
			var me := view.me()
			var msg: String = ["Trade, plunder, and be the richest pirate!", "Sink the other fleet! No friendly fire.",
				"All hands! Sink the Kraken!", "All hands! Send the Mary Celeste back to the deep!",
				"All hands! Bring down the Scorchasaur!", "All hands! Hunt the Megalodon! Don't bleed..."][view.mode]
			if me and me.is_boss():
				msg = "Drag every ship to the bottom!"
			if view.weather == C.Weather.FOG:
				msg += "  Fog: you can't see far."
			elif view.weather == C.Weather.STORM:
				msg += "  Storm: watch the wind!"
			if view.festive:
				msg = "Merry Christmas, ye scurvy dogs!  " + msg
			hud.show_banner(msg, Color("ffd23f"), true)


func _next_follow() -> void:
	var ids := view.ships.keys()
	if ids.is_empty():
		return
	ids.sort()
	var i := ids.find(follow_id)
	follow_id = ids[(i + 1) % ids.size()]
	overview = false


func _update_camera(delta: float) -> void:
	var vp := get_viewport().get_visible_rect().size
	var target := camera.position
	var zoom := _zoom
	var me := view.me()
	if me and me.has_data:
		target = me.pos + Vector2.from_angle(me.rot) * float(me.f[View.S_SPEED]) * 0.5
		if me.is_boss():
			zoom = minf(_zoom, 1.5)   # the monster needs to see its prey coming
	elif spectator:
		if overview:
			target = Vector2(C.MAP_W, C.MAP_H) * 0.5
			zoom = minf(vp.x / C.MAP_W, vp.y / C.MAP_H)
		else:
			var v: View.VShip = view.ships.get(follow_id)
			var kv := view.boss()
			if kv and follow_id < 0:
				v = kv   # the projector loves a monster
				follow_id = kv.id
			if v == null or not v.has_data:
				# Follow the richest pirate by default: the projector shows the hottest action.
				var best: View.VShip = null
				for s in view.ships.values():
					if s.has_data and (best == null or s.worth() > best.worth()):
						best = s
				if best:
					follow_id = best.id
					v = best
			if v and v.has_data:
				target = v.pos
	var first := camera.position == Vector2.ZERO
	camera.position = target if first else camera.position.lerp(target, 1.0 - exp(-delta * 4.0))
	var z := lerpf(camera.zoom.x, zoom, 1.0 - exp(-delta * 6.0))
	camera.zoom = Vector2(z, z)
	_shake = maxf(0.0, _shake - delta * 18.0)
	camera.offset = Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * _shake
	var half := vp / z * 0.5
	# Keep the camera inside the map (it can only see past the edges when zoomed out to fit).
	if half.x * 2.0 < C.MAP_W:
		camera.position.x = clampf(camera.position.x, half.x, C.MAP_W - half.x)
	else:
		camera.position.x = C.MAP_W * 0.5
	if half.y * 2.0 < C.MAP_H:
		camera.position.y = clampf(camera.position.y, half.y, C.MAP_H - half.y)
	else:
		camera.position.y = C.MAP_H * 0.5
	view.cam_zoom = z
	view.cam_rect = Rect2(camera.position - half, half * 2.0)
	Sfx.listener = camera.position
	Sfx.hear_radius = maxf(700.0, half.x * 1.4)
