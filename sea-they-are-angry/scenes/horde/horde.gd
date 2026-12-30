class_name HordeGame
extends "res://scenes/harbour/harbour.gd"
## Hold the Town: the fast game. Kirkhaven at night, the sea coming up over the quay in
## waves, each bigger than the last, and seven people to keep out of its hands
## (HordeFolk: they run for the kirk at the horn, and are carried off to the water).
##
## They come up out of the sea and nowhere else, where it boils: over the quay's wall and up
## the slips, in ranks, at one of two paces. The tide (the game as it's meant to be): a great
## many of them, slowly, shoulder to shoulder, and they don't stop. The frenzy: fewer, as
## fast as they can run.
##
## It is a twin-stick horde fight: run, aim, hold the trigger, sweep the boathook, roll.
## The dead leave sea-glass (the crew's levels: each level every keeper picks one of
## three knacks) and scrap (barricades, spikes, petrol drums, tar, arc lamps, which the
## horde tears down). Crates wash up with better guns. Between waves the tide slackens
## for a few breaths: build, mend, pick the fallen up. The run ends when the
## last of the seven is taken or every keeper is down. On the last night the town falls
## whatever is done: when the last of them is gone the keepers run down the pier to the
## Mary Ann and get away (and go on, if they like, to the story's crossing).
##
## One or two people on this machine (two: the screen split down the middle), or up to
## four on machines of their own (HordeNet). The town is harbour.gd's, built as it is
## for the story; everything that moves is in scenes/horde.

const SCENE := "res://scenes/horde/horde.tscn"
const START := [Vector2(-1.5, 2.2), Vector2(1.5, 2.2), Vector2(-3.5, 1.2), Vector2(3.5, 1.2)]
const WAVES := 12
const FIRST_BREATH := 7.0
const BREATH := 18.0
## How long the kirk doors last on the last night, struck or not; and the longest that
## night can go before the sea has everyone.
const LAST_DOORS := 100.0
const LAST_NIGHT := 280.0
## The pier at the Mary Ann's plank: every keeper on their feet within this of it is away.
const BOARD_RANGE := 4.5
const KIRK_HP := 700.0
const MOST_ALIVE := 150
## The crew's level n needs this much sea-glass.
const XP_BASE := 10
const XP_STEP := 7
## In the tide there are this many times as many of them (on the first night, and from the
## seventh on), each leaves so much less, and everybody goes at a walk or a trot: how fast
## the seven run, and a keeper.
const TIDE := [1.8, 2.1]
const FOLK_PACE := 0.68
const KEEPER_PACE := 0.84
## The sea boils for so long before they break it (tide, frenzy), the next row comes up so
## long after the one before, and none come up nearer a keeper than this.
const BOIL_FIRST := [1.7, 0.9]
const ROW_EVERY := [1.8, 1.0]
const CLEAR_OF := 4.5
## From how near by a keeper's view turns to it, and for how long.
const BOIL_SEEN := 17.0
## Half as wide as this (m), and no wider, at the foot of the quay's wall.
const WALL_BOIL := 1.35
const BOIL_LOOK := 2.6
## The tide comes in surges, a mass of them on one part of the shore and then another: the
## next so long after the last (twice that while most of the last are still standing), or as
## soon as this little of it's left. (On the last night they don't stop: so many, so often.)
const SURGE_EVERY := 14.0
const SURGE_STANDS := 0.7
const SURGE_SPENT := 0.3
const LAST_RANK := 17
const LAST_EVERY := 3.0
## The last few of a wave, with no more to come, hurry.
const STRAGGLERS := 6
const HURRY := 1.5
const PICK_TIME := 14.0
const START_SCRAP := 8
const CRATE_EVERY := 55
const FLASK_CHANCE := 0.035
const BOMB_CHANCE := 0.02

## How many play on this machine (1 or 2), set by the title before the scene loads.
static var local_players := 1
## The frenzy, not the tide: set by the title, or a LAN's host, before the scene loads.
static var frenzy := false
## Skip the waves' pauses and start at once (tests).
static var quick := false

var field: HordeField
var swarm: Swarm
var build: HordeBuild
var loot: HordeLoot
var fx: HordeFx
var light: HordeLight
var gore: HordeGore
var cam: HordeCam
var fighters: Array[Fighter] = []
## The keepers played on this machine, by seat.
var seats: Array[Fighter] = []
var hordehud: Node
## Conversations with the seven (HordeTalk).
var talk: HordeTalk

var wave := 0
## "breath" (between waves), "wave", "flee" (the town lost, to the boat), "won" (away), "lost".
var phase := "breath"
var phase_t := FIRST_BREATH
var _wait_t := 0.0
var kirk_hp := KIRK_HP
var folk: HordeFolk
## Why it was lost: "folk" or "keepers".
var lost_to := ""
var last_t := 0.0
var _hunted := false
var _door_shown := -1
var scrap := START_SCRAP
var xp := 0
var level := 1
var score := 0
var combo := 0
var combo_t := 0.0
var best_combo := 0
## The keepers something has touched this wave, by slot.
var _marked := {}
var time := 0.0
## Each seat's knacks to choose from (empty: nothing to choose), and how long is left.
var picks: Array = []
var picks_owed: Array = []
var pick_t: Array = []
var _plan: Array = []
## On their way up: [{kind, x, where (HordeField.Reach), raider, hp, t: seconds till they do}].
var _coming: Array = []
var _spawn_t := 0.0
var _spawn_every := 0.3
## How many come up together (tide).
var _surge := 12
var _kills_to_crate := CRATE_EVERY
var _rng := RandomNumberGenerator.new()
var _build_kind: Array = []
var _build_turn: Array = []
var _ghosts: Array = []
var _ghost_kind: Array = []
var _was_fire: Array = []
var _lamp_t := 0.0
var _solids_done := false
var _frames := 0
var _bank := 0.0
## How long before a wave the birds know of it.
const HUSH := 4.0
var _music: AudioStreamPlayer
## Something else at the controls (a bot: tools/horde_bot.gd): called with (game, fighter)
## for each seat in place of reading the keyboard or pad.
var pilot: Callable
var opening: HordeIntro

func _ready() -> void:
	Run.chapter = 2
	Terrain.chapter = 2
	Run.active = false
	Run.prizes = Finds.prizes()
	HarbourMap.start_over()
	_rng.randomize()
	Loading.begin(self)
	_build_environment()
	_build_harbour_ground()
	_build_harbour_sea()
	var l := HarbourMap.LIGHT_AT
	lighthouse = Lighthouse.new()
	lighthouse.position = Vector3(l.x, Terrain.height_at(l.x, l.y), l.y)
	add_child(lighthouse)
	_build_generator()
	_build_town()
	_build_lamps()
	_build_kirk()
	_build_dressing()
	Loading.at(0.8)
	generator.running = true
	for lamp in lamps:
		lamp.on = true
	Weather.forced = Weather.Kind.CLEAR
	atmosphere = Atmosphere.new()
	atmosphere.env = _env
	atmosphere.sky_mat = _sky_mat
	atmosphere.sea_mat = _sea_mat
	add_child(atmosphere)
	atmosphere.fog.isles = HarbourMap.FOG_ISLES
	atmosphere.fog._push_isles()
	_apply_lighting(Cycle.Phase.NIGHT, 0.0)
	atmosphere.apply(Cycle.Phase.NIGHT, 0.0)
	# A fight wants to be seen: a brighter night than the story's, and thinner air.
	# Cold and blue where the lamps don't reach, warm where they do: the concept sheet's
	# night.
	_env.ambient_light_color = Color(0.24, 0.36, 0.60)
	_env.ambient_light_energy *= 1.8
	_sun.light_color = Color(0.56, 0.70, 1.0)
	_sun.light_energy *= 1.9
	# A hundred creatures and more all throw a shadow, in every band of the moon's shadow
	# map: two bands, no longer than the street, look the same from here as the story's four.
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun.directional_shadow_split_1 = 0.32
	_sun.set_meta("reach", 48.0)
	Settings.apply_graphics()
	_env.tonemap_exposure = 1.0
	_env.tonemap_white = 6.0
	_env.glow_intensity = 0.55
	_env.glow_hdr_threshold = 1.2
	_env.volumetric_fog_density *= 0.3
	_env.fog_density *= 0.4
	_env.adjustment_saturation = 0.95
	atmosphere._bank_mat.density *= 0.6
	atmosphere._mist_mat.density *= 0.25
	atmosphere._vignette.set_shader_parameter("strength", 0.22)
	atmosphere._set_sheets(0.0)

	# The sea's own creatures come back between the waves and are gone before the next.
	wildlife = Wildlife.new()
	wildlife.hold = 0
	add_child(wildlife)
	_build_ambience(true)
	_bank = atmosphere._bank_mat.density

	FindPlaces.hold(self)
	HarbourMap.look_about(self)
	field = HordeField.new()
	fx = HordeFx.new()
	fx.field = field
	add_child(fx)
	swarm = Swarm.new()
	swarm.field = field
	swarm.frenzy = frenzy
	swarm.kirk = self
	swarm.hulls = _boats
	var kc := HordeField.centre(field.kirk_cell.x, field.kirk_cell.y)
	swarm.kirk_point = Vector3(kc.x, field.height(kc.x, kc.y), kc.y)
	add_child(swarm)
	swarm.killed.connect(_on_killed)
	gore = HordeGore.new()
	gore.field = field
	add_child(gore)
	swarm.killed.connect(_mess)
	swarm.burst.connect(_on_burst)
	build = HordeBuild.new()
	build.field = field
	build.swarm = swarm
	build.game = self
	add_child(build)
	loot = HordeLoot.new()
	loot.field = field
	add_child(loot)
	loot.taken.connect(_on_taken)
	light = HordeLight.new()
	light.game = self
	light.swarm = swarm
	light.lamp_at = lighthouse.global_position + Vector3(0.0, 8.6, 0.0)
	add_child(light)
	swarm.killed.connect(light.on_mob_killed)
	folk = HordeFolk.new()
	folk.game = self
	folk.field = field
	folk.swarm = swarm
	folk.pace = 1.0 if frenzy else FOLK_PACE
	add_child(folk)
	swarm.folk = folk
	field.flood_kirk()
	field.flood_sea()
	field.flood_quay()
	folk.grabbed.connect(_on_grabbed)
	folk.dropped.connect(_on_dropped)
	folk.drowned.connect(_on_drowned)
	talk = HordeTalk.new()
	talk.game = self
	add_child(talk)
	_spawn_fighters()
	cam = HordeCam.new()
	add_child(cam)
	cam.setup(seats.size())
	cam.targets = seats
	for i in seats.size():
		cam.snap_to(i, seats[i].global_position)
	swarm.cams = cam.cams
	var hud_script = load("res://scenes/horde/horde_hud.gd")
	if hud_script != null:
		hordehud = hud_script.new()
		hordehud.game = self
		add_child(hordehud)
	var pause := PauseScript.new()
	pause.fast_game = self
	add_child(pause)
	Audio.start_ambience()
	Audio.loop("waves", true, -16.0)
	if quick:
		phase_t = 0.5
	# CUTSCENE: the opening (scenes/ui/horde_intro.gd). It skips itself for tests, LAN and Again.
	opening = HordeIntro.play(self)
	# (Where it'll be on the first frame: the town's gone through before there is one.)
	cam._process(0.0)
	Loading.done(self)

## What may yet come, for when it's gone through (Rehearsal).
func rehearsal(r: Rehearsal) -> Array[Callable]:
	return HordeRehearsal.acts(self, r)

# ---- who's playing ----

func _spawn_fighters() -> void:
	var n := clampi(local_players, 1, 2)
	var total := n
	if HordeNet.online():
		n = 1
		total = HordeNet.places()
	HordeInput.configure(n)
	swarm.puppet = HordeNet.is_client()
	for i in total:
		var f := Fighter.new()
		f.slot = i
		f.game = self
		f.field = field
		var s: Vector2 = START[i % START.size()]
		f.local = i == HordeNet.my_slot if HordeNet.online() else true
		f.seat = i if not HordeNet.online() else (0 if f.local else -1)
		add_child(f)
		f.global_position = Vector3(s.x, field.height(s.x, s.y), s.y)
		f._net_pos = f.global_position
		if Run.has_prize("bottle"):
			f.bombs += Finds.BOMBS
		f.died.connect(_on_fighter_down)
		f.hurt.connect(func(who: Fighter, _n: int) -> void: _marked[who.slot] = true)
		fighters.append(f)
		if HordeNet.online():
			f.set_tag(HordeNet.name_of(i))
			if f.local:
				seats.append(f)
		else:
			seats.append(f)
	swarm.fighters = fighters
	loot.fighters = fighters
	Net.lobby_changed.connect(_who_is_here)
	_who_is_here()
	for i in seats.size():
		picks.append([])
		picks_owed.append(0)
		pick_t.append(0.0)
		_build_kind.append(0)
		_build_turn.append(false)
		_ghosts.append(null)
		_ghost_kind.append("")
		_was_fire.append(false)

## Whether this machine decides what happens (alone, or the LAN's host).
func authority() -> bool:
	return not HordeNet.is_client()

func crew() -> int:
	return maxi(1, fighters.filter(func(f: Fighter) -> bool: return not f.gone).size())

# Somebody's machine has left the game, and their keeper goes from the town with it. (Left
# standing there, it fired at nothing for the rest of the game, and on the last night the boat
# waited for it.) Every machine sees it in the lobby's list for itself.
func _who_is_here() -> void:
	if not HordeNet.online():
		return
	for f in fighters:
		if f.gone or HordeNet.here(f.slot):
			continue
		f.leave_town()
		if hordehud != null and not over():
			hordehud.alert("%s has left the game" % HordeNet.name_of(f.slot), true)
	if authority() and not over() and alive_fighters() == 0:
		lost_to = "keepers"
		_finish(false)

func alive_fighters() -> int:
	var n := 0
	for f in fighters:
		if not f.down:
			n += 1
	return n

## Pressed in by the horde: something's at the keeper's elbow.
func crowded(f: Fighter) -> bool:
	return swarm.nearest(f.global_position, 1.0) != null

func say(f: Fighter, text: String) -> void:
	if hordehud != null and f != null and f.seat >= 0:
		hordehud.toast(f.seat, text)

## A line under the seven's heads: what's happening to them. Small, and out of the way.
func alert(text: String, bad: bool = true) -> void:
	if hordehud != null:
		hordehud.alert(text, bad)
	if HordeNet.is_host():
		HordeNet.send_event("alert", [text, bad])

func announce(text: String, sub: String = "") -> void:
	if hordehud != null:
		hordehud.banner(text, sub)
	if HordeNet.is_host():
		HordeNet.send_event("banner", [text, sub])

# ---- the frame ----

func _unhandled_input(ev: InputEvent) -> void:
	HordeInput.note(ev)

func _process(delta: float) -> void:
	# Keep the town's lamps fed (their generator would run dry).
	_lamp_t -= delta
	if _lamp_t <= 0.0:
		_lamp_t = 5.0
		generator.fuel = Generator.FUEL_MAX
		generator.running = true

func _physics_process(delta: float) -> void:
	_frames += 1
	if not _solids_done and _frames >= 3:
		_solids_done = true
		_close_solids()
	_read_controls()
	var hold := false
	for i in seats.size():
		if cam.looking(i) and not HordeInput.on_pad(i):
			hold = true
	cam.capture(hold and phase != "won" and phase != "lost" and not picking() and not Net.menu_up)
	if over():
		return
	time += delta
	_show_doors()
	if authority():
		_run_waves(delta)
		_revive(delta)
		combo_t -= delta
		if combo_t <= 0.0:
			combo = 0
	_build_mode(delta)
	_pick_step(delta)

# The quay's furniture (creels, benches, the phone box, boats) stands on the props'
# layer: close the grid where it does, so the horde goes round it as the keepers must.
func _close_solids() -> void:
	var space := get_world_3d().direct_space_state
	var shape := SphereShape3D.new()
	shape.radius = 0.42
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = 4
	for j in HordeField.H:
		for i in HordeField.W:
			var k := j * HordeField.W + i
			if field.open[k] == 0:
				continue
			var c := HordeField.centre(i, j)
			q.transform = Transform3D(Basis.IDENTITY, Vector3(c.x, field.height(c.x, c.y) + 0.6, c.y))
			if not space.intersect_shape(q, 1).is_empty():
				field.open[k] = 0
	# Never the kirk's own cell or where the keepers start.
	field.open[field.kirk_cell.y * HordeField.W + field.kirk_cell.x] = 1
	# What's cut off by them is no way to anywhere: nothing's to come ashore there and be
	# penned in, with the wave never over.
	field.survey()
	field.flood_kirk()
	for k in field.open.size():
		if field.to_kirk[k] >= HordeField.FAR:
			field.open[k] = 0
	var fresh: Array[Vector2i] = []
	for e in field.edges:
		if field.open[e.y * HordeField.W + e.x] == 1:
			fresh.append(e)
	field.edges = fresh
	field.survey()
	field.flood_sea()
	field.flood_quay()

func _read_controls() -> void:
	for i in seats.size():
		var f := seats[i]
		var mouse := cam.mouse_ground(i, f.global_position.y + 1.0) if not HordeInput.on_pad(i) else Vector3.INF
		var c := HordeInput.read(i, f.global_position, mouse) if not Net.menu_up else HordeInput.blank()
		if c["view"]:
			say(f, cam.toggle(i))
		if cam.looking(i):
			# From behind the shoulder or their own eyes: the view is the aim, and "up" is away from the camera.
			var trigger: bool = Input.is_action_pressed(HordeInput.act(1 if i == 0 and HordeInput.on_pad(0) and seats.size() == 1 else i, "fire"))
			cam.turn(i, c["stick"], get_physics_process_delta_time())
			var fwd := cam.forward(i)
			var mv: Vector2 = c["move"]
			var world := fwd * -mv.y + Vector3(-fwd.z, 0.0, fwd.x) * mv.x
			c["move"] = Vector2(world.x, world.z)
			c["aim"] = fwd
			c["point"] = f.global_position + fwd * cam.reach(i)
			if HordeInput.on_pad(i):
				c["fire"] = trigger
		if pilot.is_valid():
			c = pilot.call(self, f)
		if over() or Net.menu_up or (hordehud != null and hordehud.blocking(i)):
			var pick: int = c["pick"]
			c = HordeInput.blank()
			c["pick"] = pick
		elif talk != null:
			talk.step(i, f, c, get_physics_process_delta_time())
		f.ctl = c

# ---- the waves ----

## What a wave brings: [[kind, count], ...].
# How many times the frenzy's number, on the nth night (or for the nth level).
func _many(n: int) -> float:
	return 1.0 if frenzy else lerpf(TIDE[0], TIDE[1], clampf(float(n - 1) / 6.0, 0.0, 1.0))

func wave_plan(n: int) -> Array:
	var crew_k := 1.0 + 0.65 * float(crew() - 1)
	var total := (12.0 + 7.0 * float(n) + 0.45 * float(n * n)) * crew_k * _many(n)
	var plan := {}
	var squid := 0.0 if n < 2 else 0.14
	var bloated := 0.0 if n < 3 else 0.1
	var smother := 0.0 if n < 5 else 0.08
	plan["squid"] = roundi(total * squid)
	plan["bloated"] = roundi(total * bloated)
	plan["smotherer"] = roundi(total * smother)
	plan["crab"] = 0 if n < 4 else int(float(n) / 4.0 * crew_k + 0.5)
	if n % 4 == 0:
		# A heavy wave: the big ones come up together.
		plan["crab"] = int(plan["crab"]) + 1 + int(float(n) / 6.0)
		total *= 1.15
	if n == WAVES:
		total *= 1.4
		plan["crab"] = int(plan["crab"]) + 2
	plan["drowned"] = maxi(6, roundi(total) - int(plan["squid"]) - int(plan["bloated"]) - int(plan["smotherer"]))
	var out: Array = []
	for k: String in ["drowned", "squid", "bloated", "smotherer", "crab"]:
		if int(plan[k]) > 0:
			out.append([k, int(plan[k])])
	return out

func _run_waves(delta: float) -> void:
	# (On a network, the first of them doesn't come until everybody's in the town.)
	var who := HordeNet.waiting_for() if wave == 0 and phase == "breath" else ""
	if who != "":
		_wait_t -= delta
		if _wait_t <= 0.0:
			_wait_t = 2.5
			alert("Waiting for %s" % who, false)
		return
	phase_t -= delta
	if phase == "flee":
		_flee()
	if wave >= WAVES:
		_last_night(delta)
		return
	if phase == "breath":
		if phase_t < HUSH and wildlife.hold == 1:
			# The birds know first: up they all go, and it's quiet.
			wildlife.hold = 0
			_fog_to(1.0, HUSH)
		if phase_t <= 0.0:
			_begin_wave()
		return
	# The wave: bring them up in ranks along the front.
	if not swarm.strays.is_empty():
		_plan.append_array(swarm.strays)
		swarm.strays.clear()
		_spawn_t = minf(_spawn_t, 2.0)
	var left := swarm.alive + _coming.size()
	_spawn_t -= delta if frenzy or float(left) < float(_surge) * SURGE_STANDS else delta * 0.5
	if not frenzy and left < int(float(_surge) * SURGE_SPENT):
		_spawn_t = minf(_spawn_t, 1.0)
	if _spawn_t <= 0.0 and not _plan.is_empty() and swarm.alive + _coming.size() < MOST_ALIVE:
		_spawn_t = _spawn_every
		_send_rank()
	_bring_up(delta)
	swarm.hurry = HURRY if not frenzy and _plan.is_empty() and _coming.is_empty() and swarm.alive <= STRAGGLERS else 1.0
	if _plan.is_empty() and _coming.is_empty() and swarm.alive <= 0:
		_end_wave()

func _begin_wave() -> void:
	wave += 1
	phase = "wave"
	_plan = []
	var total := 0
	for row: Array in wave_plan(wave):
		for i in int(row[1]):
			_plan.append(String(row[0]))
		total += int(row[1])
	_plan.shuffle()
	if frenzy:
		var length := clampf(20.0 + 2.5 * float(wave), 20.0, 50.0)
		_spawn_every = clampf(length / (float(total) / 5.0), 0.35, 4.0)
	elif wave >= WAVES:
		_surge = LAST_RANK
		_spawn_every = LAST_EVERY
	else:
		_surge = ceili(float(total) / float(2 + wave / 3))
		_spawn_every = SURGE_EVERY
	_spawn_t = 0.3
	phase_t = 0.0
	folk.call_in(2 + wave / 3)
	_fog_to(1.0, 3.0)
	_hunted = false
	last_t = 0.0
	_marked = {}
	if wave == WAVES:
		Achievements.earn("LAST_NIGHT")
		if folk.living() == folk.all.size():
			Achievements.earn("NOBODY_TAKEN")
	Audio.sfx("wave_horn", Vector3.INF, -2.0, 0.0)
	Audio.music("finale", 1.0)
	announce("Wave %d" % wave if wave < WAVES else "The last night", _wave_line(wave))
	if HordeNet.is_host():
		HordeNet.send_event("sfx", ["wave_horn"])

func _wave_line(n: int) -> String:
	if n == WAVES:
		return "Everything the sea has. The town will not stand."
	if n % 4 == 0:
		return "Something heavy drags itself up."
	return ["Get the seven to the kirk.", "Faster ones among them.", "The swollen ones: don't let them close.", "Hold the wynds.", "Pale things, climbing.", "More of them.", "The fog's on the pier.", "Hold.", "Hold.", "Hold.", "Hold."][clampi(n - 1, 0, 10)]

# So many of them together: abreast along one part of the front, where the sea boils first, row
# behind row, and whatever there's no room for there, along the next.
func _send_rank() -> void:
	if field.fronts.is_empty():
		return
	# As often as not they come up nearest whoever's still out of doors.
	var out := folk.out_points()
	# (The first ashore always do, once the first night's taught the way of it.)
	var hunting := not out.is_empty() and ((wave >= 2 and not _hunted) or _rng.randf() < 0.5)
	var share := 0.5 if wave >= WAVES else 0.16 + 0.015 * float(wave)
	if hunting:
		share = 0.3 if _hunted else 0.6
		_hunted = true
	# Who it's for: one of the seven, or a keeper (from any side of them).
	var who := Vector3.INF
	if hunting:
		who = out[_rng.randi() % out.size()]
	else:
		var up := fighters.filter(func(f: Fighter) -> bool: return not f.down)
		if not up.is_empty():
			who = (up[_rng.randi() % up.size()] as Fighter).global_position
	var order := range(field.fronts.size())
	var far := {}
	for i: int in order:
		var from := (field.fronts[i][0] as HordeField.Reach).from
		var to := (field.fronts[i][-1] as HordeField.Reach).to
		far[i] = (0.0 if who == Vector3.INF else absf(who.x - clampf(who.x, from, to))) + _rng.randf() * (5.0 if hunting else (26.0 if frenzy else 16.0))
	order.sort_custom(func(a: int, b: int) -> bool: return far[a] < far[b])
	var n := mini(_plan.size(), _rng.randi_range(4, 7) if frenzy else _surge)
	var kinds: Array = []
	for i in n:
		kinds.append(_plan.pop_back())
	for i: int in order:
		if kinds.is_empty():
			return
		kinds = _rank_on(i, kinds, share, 0.0, 2 if frenzy else 3)
	# (Nowhere's clear of the keepers: they'll come with the next.)
	_plan.append_array(kinds)

# As many of these as there's room for on this front, in no more than so many rows; what's
# left over.
func _rank_on(front: int, kinds: Array, share: float, wait: float, rows: int = 2) -> Array:
	var girths: Array = []
	for k: String in kinds:
		girths.append(float(Swarm.KINDS[k]["girth"]))
	var clear_of: Array = []
	for f in fighters:
		if not f.down:
			clear_of.append(Vector2(f.global_position.x, f.global_position.z))
	var places := field.abreast(front, girths, clear_of, CLEAR_OF, _rng)
	var pace := 1 if frenzy else 0
	var hp_mult := 1.0 + 0.07 * float(wave - 1) + 0.12 * float(crew() - 1)
	var left: Array = []
	var spans := {}
	# How far off each slope they are, from where one starts to where another's out (z).
	var off := {}
	for i in kinds.size():
		if i >= places.size() or int(places[i][2]) >= rows:
			left.append(kinds[i])
			continue
		var kind: String = kinds[i]
		var x: float = places[i][0]
		var where: HordeField.Reach = places[i][1]
		var g: float = girths[i]
		_coming.append({"kind": kind, "x": x, "where": where, "raider": kind != "squid" and kind != "crab" and _rng.randf() < share, "hp": hp_mult,
			"t": wait + BOIL_FIRST[pace] + float(places[i][2]) * ROW_EVERY[pace] + _rng.randf() * 0.5})
		# (A wall's all one, and boils from end to end; a slip's as wide as it is.)
		var here: HordeField.Reach = field.fronts[front][0] if where.wall else where
		var span: Vector3 = spans.get(here, Vector3(x - g, x + g, 0.0))
		spans[here] = Vector3(minf(span.x, x - g), maxf(span.y, x + g), maxf(span.z, float(places[i][2])))
		if not where.wall:
			var starts := swarm.goes_under(kind, x, where.top)
			var breaks := swarm.surfaces(where, x)
			var was: Vector2 = off.get(here, Vector2(INF, -INF))
			off[here] = Vector2(minf(was.x, minf(starts, breaks)), maxf(was.y, maxf(starts, breaks)))
	for where: HordeField.Reach in spans:
		var span: Vector3 = spans[where]
		_boil_at(where, span.x, span.y, off.get(where, Vector2.ZERO), wait + BOIL_FIRST[pace] + span.z * ROW_EVERY[pace] + (2.4 if pace == 0 else 1.2))
	return left

# The sea off this stretch of the shore, coming to the boil. (`off`: how far out they are, off
# a slope. The shore turns out to sea at the end of one, and the tall ones start the deepest.)
func _boil_at(where: HordeField.Reach, from: float, to: float, off: Vector2, seconds: float) -> void:
	var z := HordeField.LIP.x + 1.25 if where.wall else (off.x + off.y) * 0.5
	var deep := WALL_BOIL if where.wall else maxf(2.2, (off.y - off.x) * 0.5 + 0.8)
	boil(Vector3((from + to) * 0.5, Terrain.SEA_LEVEL, z), Vector2((to - from) * 0.5 + (0.2 if where.wall else 0.9), deep), seconds)

## It boils here for so long, on every machine.
func boil(at: Vector3, half: Vector2, seconds: float) -> void:
	FX.churn(self, at, 0.0, half, seconds, half.y < WALL_BOIL + 0.1)
	if HordeNet.is_host():
		HordeNet.send_event("boil", [at, half, seconds])
	# Whoever's near, with nothing on their hands, looks round at it.
	for i in seats.size():
		var f: Fighter = seats[i]
		if not is_instance_valid(f) or f.down or cam == null or cam.looking(i):
			continue
		var to := Vector3(clampf(f.global_position.x, at.x - half.x, at.x + half.x), 0.0, at.z) - f.global_position
		to.y = 0.0
		if to.length() < BOIL_SEEN and swarm.nearest(f.global_position, 8.0) == null:
			cam.glance(i, to, minf(to.length(), 4.0), BOIL_LOOK)

# The ones whose time it is: up.
func _bring_up(delta: float) -> void:
	for i in range(_coming.size() - 1, -1, -1):
		var c: Dictionary = _coming[i]
		c["t"] = float(c["t"]) - delta
		if float(c["t"]) <= 0.0:
			_coming.remove_at(i)
			swarm.come_ashore(c["kind"], c["x"], c["where"], c["raider"], c["hp"])

func _end_wave() -> void:
	phase = "breath"
	phase_t = BREATH if not quick else 1.0
	score += 100 * wave + 50 * folk.living()
	_wave_held()
	folk.let_out()
	# It draws off, and what lives here comes back for a minute.
	_fog_to(0.25, 4.0)
	wildlife.hold = 1
	for f in fighters:
		if f.down and not f.gone:
			f.get_up(0.5)
		else:
			f.heal(15)
	Audio.music("harbour_night", 2.5)
	announce("Slack water", "All seven safe" if folk.living() == 7 else "%d of the seven left" % folk.living())
	_wash_up_crate()

# What holding it was worth remembering for (Achievements).
func _wave_held() -> void:
	if wave >= 4:
		Achievements.earn("WAVE_4")
	if wave >= 8:
		Achievements.earn("WAVE_8")
	if crew() >= 2:
		Achievements.earn("BESIDE_YOU")
	if wave >= 4:
		for f in fighters:
			if not f.down and not _marked.has(f.slot):
				Achievements.earn("NOT_A_MARK", f.slot)

# The bank off the quay, thinned to `share` of itself.
func _fog_to(share: float, seconds: float) -> void:
	create_tween().tween_property(atmosphere._bank_mat, "density", _bank * share, seconds)

func _wash_up_crate() -> void:
	var slip: Array = HarbourMap.LANDINGS[_rng.randi() % 2]
	var top: Vector2 = slip[2]
	var gun: String = HordeArms.ORDER[_rng.randi() % HordeArms.ORDER.size()]
	_drop("crate", Vector3(top.x + _rng.randf_range(-1.5, 1.5), 0.0, top.y - 2.0), 1, gun)

func _drop(kind: String, at: Vector3, value: int = 1, gun: String = "") -> void:
	loot.drop(kind, at, value, gun)
	if HordeNet.is_host():
		HordeNet.send_event("drop", [kind, at, value, gun])

func _revive(delta: float) -> void:
	for f in fighters:
		if not f.down or f.gone:
			continue
		var helped := false
		for o in fighters:
			if o != f and not o.down and Geo.flat_dist(o.global_position, f.global_position) < Fighter.REVIVE_RANGE:
				helped = true
		f.revive = clampf(f.revive + (delta if helped else -delta * 0.5) / Fighter.REVIVE_TIME, 0.0, 1.0)
		if f.revive >= 1.0:
			f.get_up(0.4)

func _on_fighter_down(f: Fighter) -> void:
	# (On a network by the name they go by, as over their head: nobody there knows them by the keeper's.)
	announce("%s is down" % (HordeNet.name_of(f.slot) if HordeNet.online() else Players.NAMES[f.slot % 4]), "Stand over them to get them up" if crew() > 1 else "")
	if authority() and alive_fighters() == 0:
		lost_to = "keepers"
		_finish(false)

## The kirk doors, struck (Swarm calls this).
func take_hit(amount: float) -> void:
	if over() or not authority():
		return
	var was := kirk_hp
	kirk_hp = maxf(0.0, kirk_hp - amount)
	if kirk_hp <= 0.0 and was > 0.0:
		announce("The kirk doors are down!", "Stop them dragging the seven out")

# The kirk's own boards show how its doors stand.
func _show_doors() -> void:
	var step := ceili(kirk_hp / KIRK_HP * 12.0)
	if step == _door_shown:
		return
	if _door_shown > 0 and step == 0:
		Audio.sfx("door_slam", swarm.kirk_point, 4.0, 0.05)
	_door_shown = step
	kirk.hp = roundi(float(kirk.max_hp) * float(step) / 12.0)
	kirk._refresh()

# ---- the seven ----

## How many the horde may be carrying at once.
func most_carried() -> int:
	return 1 + wave / 4 if wave < WAVES else 3 + int(last_t / 18.0)

func _on_grabbed(i: int) -> void:
	alert("They have %s! Kill it, or kick it." % folk.all[i].title)

func _on_dropped(i: int) -> void:
	score += 150
	Achievements.count("freed")
	alert("%s is free" % folk.all[i].title, false)

func _on_drowned(i: int) -> void:
	var left := folk.living()
	Audio.sfx("dark", Vector3.INF, -4.0, 0.0)
	if left > 0:
		alert("The sea has %s. %s" % [folk.all[i].title, "One left." if left == 1 else "%d left." % left])
		return
	if wave >= WAVES:
		_begin_flight()
	else:
		lost_to = "folk"
		_finish(false)

## A villager's good turn to the crew in the slack water (HordeFolk.DEEDS).
func deed(id: String) -> void:
	if wave < 1:
		return
	match id:
		"baird":
			kirk_hp = minf(KIRK_HP, kirk_hp + 150.0)
		"rennie":
			scrap += 4
		"coull":
			light.charge = minf(1.0, light.charge + 0.3)
		"duthie", "buchan":
			for f in fighters:
				f.heal(25)
		"geddes":
			for f in fighters:
				f.bombs = mini(5, f.bombs + 1)
		"main":
			for b in build.built:
				if b.max_hp > 0.0 and b.hp < b.max_hp:
					build.mend(b)

# The last night has no end but one. They keep coming, the doors go whatever's done, and
# the town falls; what the keepers fight for is time.
func _last_night(delta: float) -> void:
	last_t += delta
	if _plan.size() < 8:
		for row: Array in wave_plan(7):
			for i in int(row[1]):
				_plan.append(String(row[0]))
		_plan.shuffle()
	_spawn_t -= delta
	if _spawn_t <= 0.0 and swarm.alive + _coming.size() < mini(MOST_ALIVE, 70 + int(last_t * 0.4)):
		_spawn_t = maxf(0.7, _spawn_every)
		_send_rank()
	_bring_up(delta)
	if phase != "wave":
		return
	take_hit(KIRK_HP / LAST_DOORS * delta)
	# Later, nothing slows them.
	swarm.game_pace = 1.0 + clampf((last_t - 120.0) / 100.0, 0.0, 0.6)
	if last_t > LAST_NIGHT:
		for i in folk.all.size():
			folk.drown(i)

# The town is lost: the Mary Ann's horn, and the keepers run for her.
func _begin_flight() -> void:
	if phase == "flee":
		return
	phase = "flee"
	boat.open_plank()
	Audio.sfx("boat_horn", boat.global_position, 8.0, 0.0)
	if HordeNet.is_host():
		HordeNet.send_event("sfx", ["boat_horn"])
	announce("The town is lost", "The Mary Ann's horn: down the pier to the boat!")

func _flee() -> void:
	var up := 0
	var there := 0
	for f in fighters:
		if f.down:
			continue
		up += 1
		if Geo.flat_dist(f.global_position, board_point()) < BOARD_RANGE:
			there += 1
	if up > 0 and there == up:
		_finish(true)

func board_point() -> Vector3:
	return _ground(BOARD_AT.x, BOARD_AT.y)

## On, from the pier, to the story's crossing: the keepers alone, and nobody saved.
func to_crossing() -> void:
	get_tree().paused = false
	var c: Dictionary = load("res://scenes/escape/escape.gd").default_carry()
	c["villagers"] = []
	c["lost"] = Villagers.all_ids()
	Run.carry = c
	Run.escape_carry = {}
	Players.wanted = clampi(seats.size(), 1, Players.MAX)
	_to_escape()

func over() -> bool:
	return phase == "won" or phase == "lost"

## (The fast game has no Run. Its opening isn't play, nor is the card at the end.)
func in_play() -> bool:
	return not over() and (not is_instance_valid(opening) or opening.is_queued_for_deletion() or opening._done)

func _finish(won: bool) -> void:
	if over():
		return
	phase = "won" if won else "lost"
	for f in fighters:
		f.firing = false
		f.ctl = HordeInput.blank()
	if won:
		Achievements.earn("LAST_BOAT")
		score += 1000
		Audio.sfx("bell", Vector3.INF, 0.0, 0.0)
	else:
		Audio.sfx("dark", Vector3.INF, 0.0, 0.0)
	if hordehud != null:
		hordehud.finish(won)
	if HordeNet.is_host():
		HordeNet.send_event("finish", [won, lost_to])

# ---- the mess ----

func _mess(m: Mob, _by: int) -> void:
	var cfg: Dictionary = Swarm.KINDS[m.kind]
	if cfg.get("bursts", false) or m.sunk:
		return
	gore.death(m.pos, m.death_dir, m.radius, cfg["ichor"], m.blown, light.near(m.pos))
	if m.kind == "crab":
		# The big ones go up like a burst main.
		gore.slime_burst(m.pos, 2.6, cfg["ichor"])
		fx.ring(m.pos, 4.0, Color(1.0, 0.7, 0.4))
		Feel.shake(0.5, m.pos)
		Feel.hitstop(0.06)
	if m.blown:
		_splash_lens(m.pos, 3.5, 1, cfg["ichor"])

func _on_burst(at: Vector3, r: float) -> void:
	fx.ring(at, r, Color(0.7, 1.0, 0.4))
	gore.slime_burst(at, r, Color(0.64, 0.62, 0.24))
	_splash_lens(at, 8.0, 5, Color(0.64, 0.62, 0.24))

# Slime on the glass for anyone playing here who stood close enough, and whose view is down
# there with them. (From overhead it was twenty metres from the nearest of it, and read as
# something lying on the street.)
func _splash_lens(at: Vector3, within: float, n: int, colour: Color) -> void:
	for f in seats:
		if not f.down and cam.looking(f.seat) and Geo.flat_dist(f.global_position, at) < within and (n > 1 or randf() < 0.35):
			gore.on_lens(n, colour, f.seat if cam.split() else -1)

# ---- kills, loot, levels ----

func _on_killed(m: Mob, by: int) -> void:
	if not authority():
		return
	var cfg: Dictionary = Swarm.KINDS[m.kind]
	combo += 1
	combo_t = 2.5
	best_combo = maxi(best_combo, combo)
	Achievements.count("kills")
	if m.sunk and by >= 0:
		Achievements.count("sunk")
	if m.how == "trap":
		Achievements.count("trapped")
	elif m.how == "fire" and not light.holds(m):
		Achievements.count("fired")
	if combo == 50:
		Achievements.earn("DONT_STOP")
	score += int(cfg["xp"]) * 10 * (1 + combo / 10)
	if by >= 0 and by < fighters.size():
		fighters[by].kills += 1
	light.on_kill(crew())
	_drop("xp", m.pos, int(cfg["xp"]))
	# (More of them in the tide, and each leaves the less.)
	var k := 1.0 / _many(wave)
	if m.kind == "crab":
		_drop("scrap", m.pos, 4)
	elif _rng.randf() < float(cfg["scrap"]) * k:
		_drop("scrap", m.pos, 1)
	if _rng.randf() < FLASK_CHANCE * k:
		_drop("health", m.pos, 25)
	elif _rng.randf() < BOMB_CHANCE * k:
		_drop("bomb", m.pos, 1)
	_kills_to_crate -= 1
	if _kills_to_crate <= 0 or m.kind == "crab":
		if _kills_to_crate <= 0:
			_kills_to_crate = roundi(float(CRATE_EVERY + 10 * crew()) / k)
		_drop("crate", m.pos, 1, HordeArms.ORDER[_rng.randi() % HordeArms.ORDER.size()])

func _on_taken(kind: String, value: int, f: Fighter) -> void:
	if not authority():
		return
	Audio.sfx("pickup", f.global_position, -9.0 if kind == "xp" else -3.0, 0.15)
	if kind == "xp":
		add_xp(value)
	elif kind == "scrap":
		scrap += value
	elif kind == "health":
		f.heal(value)
		say(f, "+%d health" % value)
	elif kind == "bomb":
		f.bombs += value
		say(f, "Petrol bomb")
	elif kind.begins_with("crate:"):
		var gun := kind.substr(6)
		f.give_gun(gun)
		say(f, String(HordeArms.GUNS[gun]["name"]))
		Audio.sfx("creak", f.global_position, 0.0, 0.1)
		if HordeNet.is_host():
			HordeNet.send_event("gun", [f.slot, gun])

func xp_needed() -> int:
	return roundi(float(XP_BASE + XP_STEP * (level - 1) + int(0.6 * float((level - 1) * (level - 1)))) * _many(level))

func add_xp(n: int) -> void:
	xp += n
	while xp >= xp_needed():
		xp -= xp_needed()
		level += 1
		if level == 12:
			Achievements.earn("OLD_HANDS")
		Audio.sfx("level_up", Vector3.INF, -4.0, 0.0)
		for i in seats.size():
			picks_owed[i] = int(picks_owed[i]) + 1
		if HordeNet.is_host():
			HordeNet.send_event("level", [level])

## A level came from the host (a LAN client).
func level_from_host(n: int) -> void:
	level = n
	Audio.sfx("level_up", Vector3.INF, -4.0, 0.0)
	for i in seats.size():
		picks_owed[i] = int(picks_owed[i]) + 1

## A seat is choosing a knack (and, alone, the fight is stopped for it).
func picking() -> bool:
	for p: Array in picks:
		if not p.is_empty():
			return true
	return false

func _solo() -> bool:
	return seats.size() == 1 and not HordeNet.online()

func _pick_step(delta: float) -> void:
	for i in seats.size():
		if (picks[i] as Array).is_empty():
			if int(picks_owed[i]) > 0 and not seats[i].down and phase != "won" and phase != "lost":
				picks_owed[i] = int(picks_owed[i]) - 1
				picks[i] = HordePerks.draw(_rng)
				pick_t[i] = PICK_TIME
				if hordehud != null:
					hordehud.show_picks(i, picks[i])
				# Alone, the fight waits while they choose; with others it doesn't.
				if _solo() and not quick:
					swarm.unlit()
					get_tree().paused = true
			continue
		pick_t[i] = float(pick_t[i]) - delta
		if float(pick_t[i]) <= 0.0 or quick:
			choose(i, 1 + _rng.randi() % (picks[i] as Array).size())

## A seat takes one of its three (the HUD calls this: a key, a button or a click).
func choose(seat: int, n: int) -> void:
	if seat >= picks.size() or n < 1 or n > (picks[seat] as Array).size():
		return
	var key: String = picks[seat][n - 1]
	picks[seat] = []
	take_perk(seats[seat], key)
	if hordehud != null:
		hordehud.show_picks(seat, [])
	get_tree().paused = false

func take_perk(f: Fighter, key: String) -> void:
	if HordeNet.is_client():
		HordeNet.send_perk(key)
	HordePerks.take(f, key)
	say(f, String(HordePerks.PERKS[key]["name"]))
	Audio.sfx("ui_accept", Vector3.INF, -6.0, 0.0)

# ---- building ----

func build_kind(seat: int) -> String:
	return HordeBuild.ORDER[int(_build_kind[seat])]

func _build_mode(_delta: float) -> void:
	for i in seats.size():
		var f := seats[i]
		var c: Dictionary = f.ctl
		if c["build"] and not f.down:
			f.building = not f.building
			Audio.sfx("ui_move", Vector3.INF, -8.0, 0.0)
		if f.down or over():
			f.building = false
		if c["mend"] and not f.down:
			_try_mend(f)
		if c["light"] and not f.down and not f.building:
			if HordeNet.is_client():
				HordeNet.send_light()
			elif not light.take(f) and not light.active():
				say(f, "The light: %d%%" % int(light.charge * 100.0))
		if not f.building:
			_set_ghost(i, "")
			_was_fire[i] = bool(c["fire"])
			continue
		if c["cancel"]:
			f.building = false
			_set_ghost(i, "")
			continue
		if c["next"]:
			_build_kind[i] = (int(_build_kind[i]) + 1) % HordeBuild.ORDER.size()
		if c["prev"]:
			_build_kind[i] = posmod(int(_build_kind[i]) - 1, HordeBuild.ORDER.size())
		if c["swap"]:
			_build_turn[i] = not bool(_build_turn[i])
		var kind := build_kind(i)
		var at := f.global_position + f.aim * 2.4
		if f.point != Vector3.INF and not HordeInput.on_pad(i):
			var to := f.point - f.global_position
			to.y = 0.0
			at = f.global_position + to.limit_length(HordeBuild.REACH)
		var cells := build.cells_for(kind, at, bool(_build_turn[i]))
		var why := build.why_not(kind, cells, scrap, f.mod("cost"))
		_set_ghost(i, kind, bool(_build_turn[i]))
		var g: Node3D = _ghosts[i]
		if g != null:
			var ok := true
			for cc: Vector2i in cells:
				if cc.x < 0 or cc.y < 0 or cc.x >= HordeField.W or cc.y >= HordeField.H:
					ok = false
			if ok:
				g.global_position = build.centre_of(cells)
			(g.get_meta("mat") as StandardMaterial3D).albedo_color = Color(0.5, 1.0, 0.6, 0.5) if why == "" else Color(1.0, 0.35, 0.3, 0.5)
		var pressed := bool(c["fire"]) and not bool(_was_fire[i])
		_was_fire[i] = bool(c["fire"])
		if pressed:
			if why != "":
				say(f, why)
				Audio.sfx("trap_snap", Vector3.INF, -12.0, 0.0)
			elif HordeNet.is_client():
				HordeNet.send_build(kind, cells[0], bool(_build_turn[i]))
			else:
				place(f, kind, cells, bool(_build_turn[i]))

func place(f: Fighter, kind: String, cells: Array, turned: bool) -> bool:
	if build.why_not(kind, cells, scrap, f.mod("cost")) != "":
		return false
	scrap -= HordeBuild.cost(kind, f.mod("cost"))
	build.place(kind, cells, turned, f.slot, f.mod("built") * (Finds.STURDY if kind == "barricade" and Run.has_prize("carved") else 1.0))
	return true

func _set_ghost(seat: int, kind: String, turned: bool = false) -> void:
	var key := "%s%s" % [kind, "t" if turned else ""]
	if String(_ghost_kind[seat]) == key:
		return
	if _ghosts[seat] != null and is_instance_valid(_ghosts[seat]):
		(_ghosts[seat] as Node).queue_free()
	_ghosts[seat] = null
	_ghost_kind[seat] = key
	if kind != "":
		_ghosts[seat] = build.ghost(kind, turned)
		add_child(_ghosts[seat])

func _try_mend(f: Fighter) -> void:
	if HordeNet.is_client():
		HordeNet.send_mend()
		return
	mend_for(f)

func mend_for(f: Fighter) -> void:
	var b := build.mend_near(f.global_position)
	if b == null:
		# The kirk doors, if that's what they're standing at.
		if Geo.flat_dist(f.global_position, swarm.kirk_point) < 4.0 and kirk_hp < KIRK_HP and scrap >= HordeBuild.MEND_COST:
			scrap -= HordeBuild.MEND_COST
			kirk_hp = minf(KIRK_HP, kirk_hp + 80.0)
			Audio.sfx("hammer", f.global_position, -3.0, 0.1)
			say(f, "Kirk doors mended")
		return
	if scrap < HordeBuild.MEND_COST:
		say(f, "No scrap to mend with")
		return
	scrap -= HordeBuild.MEND_COST
	build.mend(b)

# ---- petrol bombs ----

func throw_bomb(f: Fighter, to: Vector3) -> void:
	var d := to - f.global_position
	d.y = 0.0
	to = f.global_position + d.limit_length(HordeArms.BOMB_REACH)
	to.y = field.height(to.x, to.z)
	if HordeNet.is_client():
		HordeNet.send_bomb(to)
		return
	launch_bomb(f, to)

func launch_bomb(f: Fighter, to: Vector3) -> void:
	if f.bombs <= 0:
		return
	f.bombs -= 1
	if f.rig != null:
		f.rig.shot("throw")
	show_bomb(f.global_position + Vector3(0.0, 1.6, 0.0), to, f.slot, true)
	if HordeNet.is_host():
		HordeNet.send_event("bomb", [f.global_position + Vector3(0.0, 1.6, 0.0), to, f.slot])

func show_bomb(from: Vector3, to: Vector3, by: int, real: bool) -> void:
	Audio.sfx("swing", from, -2.0, 0.1)
	var b := Held.tool("petrolbomb", 1.4)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.62, 0.28)
	glow.light_energy = 1.4
	glow.omni_range = 4.0
	b.add_child(glow)
	add_child(b)
	b.global_position = from
	var tw := create_tween()
	tw.tween_method(func(k: float) -> void:
		b.global_position = from.lerp(to, k) + Vector3(0.0, 4.0 * k * (1.0 - k) * 1.2, 0.0)
		b.rotation.x = k * 12.0, 0.0, 1.0, HordeArms.BOMB_FLIGHT)
	tw.tween_callback(func() -> void:
		b.queue_free()
		Audio.sfx("glass", to, 0.0, 0.1)
		if real or not HordeNet.online():
			build.blast(to, by, HordeArms.BOMB_RADIUS, HordeArms.BOMB_DMG)
		else:
			build.blast(to, by, HordeArms.BOMB_RADIUS, 0))

# ---- leaving ----

## The two paces, as the title and the lobby have them (a word, and what it means).
const PACES := [["The slow tide", "They come on at a walk, shoulder to shoulder, and there's no end of them."],
	["The frenzy", "Not so many, and every one of them running."]]

## Choose the pace, and remember it for the next time.
static func set_pace(fast: bool) -> void:
	frenzy = fast
	Settings.horde_frenzy = fast
	Settings.save()

static func start(tree: SceneTree, people: int) -> void:
	local_players = people
	Run.active = false
	tree.paused = false
	tree.change_scene_to_file(SCENE)

func again() -> void:
	get_tree().paused = false
	if HordeNet.online():
		HordeNet.restart()
		return
	get_tree().change_scene_to_file(SCENE)

func _exit_tree() -> void:
	Weather.forced = -1
	if field != null:
		field.finish()

func to_title() -> void:
	get_tree().paused = false
	HordeNet.leave()
	Run.chapter = 1
	Terrain.chapter = 1
	get_tree().change_scene_to_file(MAIN_SCENE)
