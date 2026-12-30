extends Node3D
## Builds the whole island in code and wires the run together.

const SpawnerScript := preload("res://scenes/systems/spawner.gd")
const HudScript := preload("res://scenes/ui/hud.gd")
const TitleScript := preload("res://scenes/ui/title.gd")
const PauseScript := preload("res://scenes/ui/pause.gd")
## Turns of the island a second on the title: once round in eighty seconds.
const TITLE_ORBIT_SPEED := 0.0125
# Where each keeper appears when a run starts: the crag top, round the lighthouse door.
const SPAWNS := [Vector3(-1.6, 0.0, 2.7), Vector3(-2.9, 0.0, 0.8), Vector3(0.4, 0.0, 3.2)]

# Fences close the chokepoints: the head of each beach gully, and the ledge path
# at its foot and halfway up. Each leaves a gap a keeper fits through but a Bloated doesn't.
const FENCE_GAP := 0.9
const BEACH_FENCE_T := 0.9
const LEDGE_FENCES := [0.08, 0.58]
# Creatures land offshore of each beach, either side of its centre line.
const LANDING_OFFSET := 1.8
const CAMERA_POS := Vector3(0.0, 41.0, 27.0)
const CAMERA_TARGET := Vector3(0.0, 3.0, 1.0)
const CAMERA_FOV := 45.0
const LIGHT_TWEEN := 2.0
## How near a landing's fog must come to a light to make it dip.
const ASHORE_REACH := 22.0
const GRASS_TUFTS := 9500
const HOLM_GRASS_TUFTS := 5000
const JETTY_LATERAL := 4.2
const ISLET_GRASS_TUFTS := 450
const NESTS := 6
# Keepers' ladders down the east-south-east face, from the top to the ledge and the ledge
# to the meadow: above the upper ledge fence, so they land on the defended side of it,
# and clear of the lighthouse door so the lamp and refuel prompts win there.
const LADDER_ANGLE := 66.0

# Scavenge washes up on the beaches: [beach index, t up the beach, lateral offset, kind, amount].
const SCAVENGE := [
	[0, 0.55, 2.0, "driftwood", 2],
	[0, 0.62, -2.0, "scrap", 2],
	[1, 0.55, 2.0, "driftwood", 2],
	[1, 0.62, -2.0, "bio", 1],
	[2, 0.55, -2.0, "driftwood", 2],
	[2, 0.62, 2.0, "bio", 1],
	# Kelp for the garden (mending it, and digging into the beds), by the tideline.
	[2, 0.46, 0.0, "seaweed", 2],
	[0, 0.4, -1.6, "seaweed", 1],
]
# On the holm's beaches: jerrycans of diesel for the camp's generator, and a little more.
# [holm beach index, t up the beach, lateral offset, kind, amount].
const HOLM_SCAVENGE := [
	[0, 0.62, 1.6, "diesel", 1],
	[1, 0.6, -1.4, "diesel", 1],
	[0, 0.5, -1.8, "driftwood", 1],
	[1, 0.52, 1.8, "scrap", 1],
]
# A third keeper finds a little more on the south beach.
const SCAVENGE_CROWD := [1, 0.46, -0.6, "driftwood", 1]
# Trap cairns up the middle of each beach, short of the fence (a Bloated burst there
# can't reach it), then on the ledge and at its foot as defences are upgraded.
const TRAP_BEACH_T := 0.6
# The holm's defence posts: up each of its beaches, outside the camp gate, and where the
# bridge comes onto the holm.
const HOLM_POST_BEACH_T := 0.86
# Where the internees' papers turn up, about the camp (from its centre): a tin under a
# hut's step, in the greenhouse, at a tower's foot, in the long grass by the wire.
const NOTE_SPOTS := [
	Vector2(-1.2, -3.1), Vector2(6.0, 4.0), Vector2(-9.4, 6.9), Vector2(1.5, 7.2),
	Vector2(9.3, -6.8), Vector2(-8.0, -6.6), Vector2(-2.0, 3.6), Vector2(3.4, -1.0),
]
# Papers lying about at once, at most: one more turns up each dawn.
const NOTES_LYING := 2
const TRAP_LEDGE_S := 0.3
# An oil drum washes up at dawn after every third night, from the second on.
const OIL_EVERY := 3
const OIL_FIRST := 2
# The fire pit, out front of the cottage between it and the shed.
const CAMPFIRE_AT := [-22.0, 10.4]

# How each kind of night shifts dusk and night: ambient and moon energy, fog.
const WEATHER_LIGHT := [
	{"amb": 1.12, "sun": 1.35, "fog": 0.55, "bg": Color(0.022, 0.044, 0.084), "moon": Color(0.58, 0.72, 1.0)},
	{"amb": 1.12, "sun": 1.25, "fog": 0.7, "bg": Color(0.022, 0.036, 0.058), "moon": Color(0.56, 0.69, 0.95)},
	{"amb": 1.1, "sun": 1.1, "fog": 0.6, "bg": Color(0.021, 0.032, 0.049), "moon": Color(0.55, 0.67, 0.92)},
]

# Per phase: background, ambient colour and energy, sun colour and energy, distance fog
# density, and how thick the haze is (FogBank.haze). The night's dark, so that what's lit
# is lit by something and throws its shadow into it.
var _lighting := [
	{"bg": Color(0.60, 0.67, 0.72), "amb": Color(0.62, 0.68, 0.76), "amb_e": 0.55, "sun": Color(1.0, 0.92, 0.78), "sun_e": 1.3, "fog": 0.0013, "vfog": 0.0035},
	{"bg": Color(0.34, 0.31, 0.38), "amb": Color(0.44, 0.46, 0.64), "amb_e": 0.66, "sun": Color(1.0, 0.66, 0.44), "sun_e": 1.15, "fog": 0.005, "vfog": 0.019},
	{"bg": Color(0.018, 0.034, 0.060), "amb": Color(0.19, 0.29, 0.43), "amb_e": 0.80, "sun": Color(0.50, 0.66, 1.0), "sun_e": 0.85, "fog": 0.006, "vfog": 0.018},
	{"bg": Color(0.52, 0.50, 0.55), "amb": Color(0.60, 0.55, 0.60), "amb_e": 0.42, "sun": Color(1.0, 0.74, 0.58), "sun_e": 0.95, "fog": 0.004, "vfog": 0.013},
]

var lighthouse: Lighthouse
var camp: Camp
var bridge: RopeBridge
var player: Player
var players: Array[Player] = []
var title: CanvasLayer
var _title_cam: Camera3D
var _title_t := 0.0
var _gutter_horn_t := 0.0
var _warned_low := false
# This night's tally for the dawn report.
var _tally := {}
## The same counts for the whole run (since it was started or continued), for the end.
var run_tally := {}
const HORN_GUTTER_EVERY := 7.0
const FIRST_DAY_TIP_TIME := 14.0
# How long a page of the internees' notes stays up to be read.
const LORE_TIME := 12.0
var camera: Camera3D
## Frames the keepers' islands and splits the screen when they're apart.
var director: CameraDirector
var spawner: Node
var hud: CanvasLayer
var _env: Environment
var _sky_mat: ProceduralSkyMaterial
var _sea_mat: ShaderMaterial
var atmosphere: Atmosphere
## The night's small uncanny things: the wireless, the knock, lights dipping (NightEvents).
var events: NightEvents
## Act Two as the story tells it: the survivors, the diary, the kraken (when Run.story).
var story: StoryRock
## The story's rock days: each day's event, the special nights, the seven's requests.
var days: RockDays
var _sun: DirectionalLight3D
## The seals, the fish and all the rest of what lives round the rock.
var wildlife: Wildlife
var ambience: Ambience
## Gull Rock's boat, and the gulls.
var rowing_boat: RowingBoat
var gulls: GullFlocks
var _enemies: Node3D
var _tween: Tween

func _ready() -> void:
	# This scene is the rock (Chapter One); Kirkhaven's (harbour.gd) builds its own.
	Run.chapter = 1
	Terrain.chapter = 1
	KeeperNav.reset()
	# (For the title it's only looked at; and nobody else on the network is kept waiting.)
	Loading.begin(self, Net.online() or Run.carry.is_empty() and not Run.quick_start)
	_build_environment()
	_build_ground()
	Loading.at(0.17)
	_build_sea()
	Loading.at(0.2)
	lighthouse = Lighthouse.new()
	lighthouse.position = Vector3(0.0, Terrain.height_at(0.0, 0.0), 0.0)
	add_child(lighthouse)
	_build_homestead()
	Loading.at(0.42)
	_build_holm()
	Loading.at(0.7)
	_build_islet()
	SeaWaves.stand_rocks(_sea_mat, Rect2(-40.0, -60.0, 130.0, 100.0), _standing)
	_build_fences()
	_build_ladders()
	FindPlaces.rock(self)
	FindPlaces.camp(self, camp)
	Loading.at(0.9)
	_build_scavenge()
	_build_wildlife()
	_build_trap_slots()
	_build_campfire()
	_build_camera()
	_enemies = Node3D.new()
	_enemies.name = "Enemies"
	add_child(_enemies)
	_build_spawner()
	atmosphere = Atmosphere.new()
	atmosphere.env = _env
	atmosphere.sky_mat = _sky_mat
	atmosphere.sea_mat = _sea_mat
	add_child(atmosphere)
	events = NightEvents.new()
	add_child(events)
	hud = HudScript.new()
	hud.lighthouse = lighthouse
	hud.lamp = lighthouse.lamp
	hud.camp = camp
	add_child(hud)
	add_child(PauseScript.new())
	# Debug builds only (never an exported release): F10 and the testing keys.
	if OS.is_debug_build():
		var dbg := preload("res://scenes/ui/debug_overlay.gd").new()
		dbg.main = self
		add_child(dbg)

	Cycle.phase_changed.connect(_on_phase_changed)
	Events.run_ended.connect(_on_run_ended)
	# Bound methods, not lambdas: Events outlives this scene, and only methods disconnect themselves when it's freed.
	Events.enemy_killed.connect(_on_enemy_killed)
	Events.structure_destroyed.connect(_on_structure_destroyed)
	Events.lore.connect(_on_lore)
	Audio.start_ambience()

	# A LAN game starts when the host says (Net.start_game), even headless.
	if Net.online():
		if Net.started:
			Net.scene_ready(self)
		else:
			_show_title()
	# Tests and CI run headless and start straight away; so does New Run from game over.
	elif not Run.carry.is_empty():
		# Off the Mary Ann from Kirkhaven: Act Two begins (or begins again).
		Run.quick_start = false
		begin_run(false, Players.wanted)
	elif OS.get_cmdline_user_args().has("--escape") and not _escape_asked:
		# For testing: straight to the Escape (godot --path . -- --escape [calm|angry|raging]).
		_escape_asked = true
		var args := OS.get_cmdline_user_args()
		for i in 3:
			if args.has(["calm", "angry", "raging"][i]):
				Run.next_difficulty = i
		Run.carry = {}
		Run.escape_carry = {}
		go_escape.call_deferred(Players.wanted, false)
	elif DisplayServer.get_name() == "headless" or Run.quick_start:
		Run.quick_start = false
		begin_run(true, Players.wanted)
	elif OS.get_cmdline_user_args().has("--hold") and not _hold_asked:
		# Straight into Hold the Town (godot --path . -- --hold [two] [frenzy]).
		_hold_asked = true
		HordeGame.frenzy = OS.get_cmdline_user_args().has("frenzy")
		HordeGame.start.call_deferred(get_tree(), 2 if OS.get_cmdline_user_args().has("two") else 1)
	else:
		_show_title()
	Loading.done(self)

## The --escape argument is read once a launch (later visits to the title are the title).
static var _escape_asked := false
static var _hold_asked := false

## Is somebody playing here? (Demo counts it: not the title, nor what comes after the end.)
func in_play() -> bool:
	return Run.active and title == null

func _show_title() -> void:
	Run.active = false
	hud.visible = false
	Audio.music("title", 2.0)
	_apply_lighting(Cycle.Phase.DUSK, 0.0)
	atmosphere.apply(Cycle.Phase.NIGHT, 0.0)
	_title_cam = Camera3D.new()
	_title_cam.fov = 50.0
	add_child(_title_cam)
	_title_cam.current = true
	lighthouse.lamp.showcase = true
	lighthouse.lamp._set_state(Lamp.State.BURNING)
	title = TitleScript.new()
	title.start_requested.connect(begin_run)
	title.story_requested.connect(start_story)
	title.rock_requested.connect(start_on_rock)
	add_child(title)
	add_child(Fit.new())

## A LAN game, begun on every machine together (Net.start_game): `humans` keepers, one
## per machine in the lobby's order, and helpers make up the rest. The host's run is the
## one that counts; a client's catches up from the host's state.
func begin_lan(cfg: Dictionary) -> void:
	begin_run(bool(cfg.get("cont", false)) and Net.is_host(), int(cfg.get("humans", 1)))
	var names: Array = cfg.get("names", [])
	for i in mini(names.size(), players.size()):
		players[i].net_name = String(names[i])

## LAN: a client has gone; its keeper is the computer's now (the light's or the camp's,
## whichever has nobody).
func keeper_left(slot: int) -> void:
	if slot < 0 or slot >= players.size():
		return
	var p: Player = players[slot]
	if not is_instance_valid(p) or p.ai:
		return
	p.remote = false
	p.ai = true
	p.in_menu = false
	var camp_kept := false
	for k in players:
		if is_instance_valid(k) and k != p and k.ai and k.get_node_or_null("KeeperAI") != null and k.get_node("KeeperAI").role == "camp":
			camp_kept = true
	var brain := KeeperAI.new(p, "light" if camp_kept else "camp")
	brain.name = "KeeperAI"
	p.add_child(brain)

## Start (or continue) a run with n keepers.
## Playing alone, a word on the camera a moment after the run starts (on a pad, the pad's).
func _camera_hint() -> void:
	await create_tween().tween_interval(1.0).finished
	if not CameraDirector.free_on or not Run.active:
		return
	var k := func(a: String) -> String: return Settings.key_name(a)
	if InputSetup.pad_active:
		Events.message.emit("Camera: press a stick in to turn it, d-pad up and down to zoom")
	else:
		Events.message.emit("Camera: middle mouse drag or %s %s to turn it · wheel or %s %s to zoom · %s back to the usual view · %s third and first person" % [k.call("cam_left"), k.call("cam_right"), k.call("cam_zoom_in"), k.call("cam_zoom_out"), k.call("cam_reset"), k.call("cam_view")])

## A new run of the story: the keeper's log first, then Kirkhaven (Act One).
func start_story(n: int) -> void:
	if DisplayServer.get_name() == "headless":
		go_harbour(n, false)
		return
	if title != null:
		title.visible = false
	var book := StoryPages.open(self, StoryText.intro(), "")
	book.finished.connect(go_harbour.bind(n, false))

## The story, begun on the rock: the town is taken as read, all seven saved.
func start_on_rock(n: int) -> void:
	Run.story_next = true
	begin_run(false, n)

## To Kirkhaven, the story's first act: its own scene (scenes/harbour/harbour.gd).
func go_harbour(n: int, continue_save: bool) -> void:
	Net.leave()
	Players.wanted = clampi(n, 1, Players.MAX)
	Run.active = false
	Run.enter_harbour = true
	Run.harbour_continue = continue_save
	get_tree().change_scene_to_file("res://scenes/harbour.tscn")

## To the Escape, the crossing between the acts (scenes/escape/escape.gd): its own scene.
## `continue_save` begins it again from the save's carry; otherwise it uses Run.carry, or,
## begun on its own (the --escape argument), the town's kit and all seven.
func go_escape(n: int, continue_save: bool) -> void:
	Net.leave()
	Players.wanted = clampi(n, 1, Players.MAX)
	Run.active = false
	Run.enter_escape = true
	Run.escape_continue = continue_save
	get_tree().change_scene_to_file("res://scenes/escape.tscn")

# What came over from Kirkhaven on the Mary Ann: who lived, what was in the store, what
# the keepers were carrying.
func _unpack_carry() -> void:
	var c := Run.carry
	Run.story = true
	Run.villagers = (c.get("villagers", []) as Array).duplicate()
	Run.lost = (c.get("lost", []) as Array).duplicate()
	Run.heard = {}
	for k in c.get("heard", {}):
		Run.heard[String(k)] = int(c["heard"][k])
	var stock: Dictionary = c.get("stock", {})
	for k in stock:
		Stock.set_amount(k, maxi(Stock.get_amount(k), int(stock[k])))
	var arms: Array = c.get("arms", [])
	for i in mini(arms.size(), Run.arms.size()):
		Run.arms[i] = (arms[i] as Array).duplicate()

func begin_run(continue_save: bool, n: int) -> void:
	# A saved run in Kirkhaven continues there; one saved on the crossing begins the
	# Escape again with what came off the pier.
	if continue_save and title != null and not Net.online():
		var chapter := int(SaveSys.load_run().get("chapter", 1))
		if chapter == 2:
			go_harbour(n, true)
			return
		if chapter == 3:
			go_escape(n, true)
			return
	if not players.is_empty():
		# (Begun already, as it is by itself with no screen: a second lot of keepers would
		# stand in the first one's boots.)
		return
	# From the title the rock's there already, but only what's seen from the title has been
	# gone through (Loading).
	var line := title != null and not Net.online() and Loading.new_to(self)
	if line:
		Loading.begin(self)
		Loading.at(1.0)
	if title != null:
		title.queue_free()
		title = null
	if _title_cam != null:
		_title_cam.queue_free()
		_title_cam = null
	camera.current = true
	lighthouse.lamp.showcase = false
	lighthouse.lamp._set_state(Lamp.State.OFF)
	if Net.online():
		# One keeper on each machine, on its own screen: no split screen to set up.
		Players.wanted = clampi(n, 1, Players.MAX)
		Players.devices = [Players.KEYBOARD_MOUSE]
		Players.nodes.clear()
		InputSetup.set_pad(true)
	else:
		Players.configure(n)
	var total := Players.MAX if Players.helpers else Players.wanted
	for i in total:
		var p := Player.new()
		p.idx = i
		p.ai = i >= Players.wanted
		p.remote = Net.is_host() and i > 0 and not p.ai
		p.puppet = Net.is_client()
		var at: Vector3 = SPAWNS[i % SPAWNS.size()]
		# The last helper keeps the camp, and starts there; any other keeps the light.
		var role := "camp" if i == total - 1 else "light"
		if p.ai and role == "camp":
			at = Vector3(Terrain.CAMP_C.x, 0.0, Terrain.CAMP_C.y)
		p.position = at + Vector3(0.0, Terrain.height_at_v(at) + 0.2, 0.0)
		p.camera = camera
		p.lamp = lighthouse.lamp
		Players.nodes.append(p)
		players.append(p)
		add_child(p)
		if p.ai and not p.puppet:
			var brain := KeeperAI.new(p, role)
			brain.name = "KeeperAI"
			p.add_child(brain)
	player = players[clampi(Net.my_slot, 0, players.size() - 1)] if Net.is_client() else players[0]
	if director == null:
		director = CameraDirector.new()
		director.main_camera = camera
		add_child(director)
	# On LAN each machine's screen follows its own keeper only.
	director.players = [player] if Net.online() else players
	hud.markers.director = director
	hud.player = player
	hud.players = players
	hud.run_tally = run_tally
	hud.visible = true
	var d := SaveSys.load_run() if continue_save and not Net.is_client() else {}
	var from_town := not Run.carry.is_empty()
	if not d.is_empty():
		Run.start_loaded(d)
	else:
		if from_town:
			# As hard a sea as the story was begun on, whatever the title says by now.
			Run.next_difficulty = clampi(int(Run.carry.get("difficulty", Run.next_difficulty)), 0, 2)
		Run.start_new()
		if from_town:
			Run.rock_carry = Run.carry.duplicate(true)
			_unpack_carry()
		elif Run.story_next:
			Run.story = true
			Run.villagers = Villagers.all_ids()
	Run.story_next = false
	Run.carry = {}
	if Run.story and not Net.online():
		story = StoryRock.new()
		story.main = self
		add_child(story)
		# Days and nights that differ, and the seven's requests (local play only).
		days = RockDays.new()
		days.main = self
		add_child(days)
		spawner.night_kind = RockDays.night_kind
	else:
		Run.story = false
	_dress_keepers()
	lighthouse.lamp.fuel = Run.lamp_fuel
	for p in players:
		p.max_hp = Player.BASE_HP + int(Run.max_hp_bonus[p.idx])
		p.hp = p.max_hp
		p.hunger = float(Run.hunger[p.idx])
		p.warmth = float(Run.warmth[p.idx])
	Upgrades.apply(get_tree())
	if Players.wanted >= 3:
		_add_scavenge(SCAVENGE_CROWD)
	for i in NOTES_LYING:
		_place_notes()
	if d.is_empty() and Run.story:
		var who := "The seven of Kirkhaven are" if Villagers.count() == 7 else ("%d of Kirkhaven's people are" % Villagers.count() if Villagers.count() > 1 else ("One of Kirkhaven's people is" if Villagers.count() == 1 else "Nobody from Kirkhaven is"))
		# One line, not a card over the middle of the screen: the jobs list shows them round.
		Events.message.emit("The rock. %s in the old camp over the bridge. Nobody is coming: keep the light, and arm." % who)
		# Kept from here if the game is left before the first dawn.
		SaveSys.save_run()
	elif d.is_empty():
		Events.message.emit("The first day. Keep the light burning until the relief boat comes: %d nights. The jobs are on the right." % Rescue.night())
	_apply_lighting(Cycle.Phase.DAY, 0.0)
	atmosphere.apply(Cycle.Phase.DAY, 0.0)
	Cycle.start(Cycle.Phase.DAY)
	_camera_hint.call_deferred()
	jobs = Jobs.new()
	jobs.players = players
	add_child(jobs)
	if Net.online():
		Net.game_started(self)
	if line:
		Loading.done(self)

## What may yet come, on the rock and in the town and on the crossing, for when they're gone
## through (Rehearsal): the sea's creatures, the water they come up out of, and what's thrown
## about when they're fought.
func rehearsal(r: Rehearsal) -> Array[Callable]:
	var at := player.global_position + Vector3(0.0, 0.0, 1.5) if player != null else Vector3(0.0, 6.0, 0.0)
	var sea := Vector3(at.x, Terrain.SEA_LEVEL, at.z)
	var out := r.creatures(at)
	out.append(func() -> void: FX.churn(r.stage, sea, 0.0, Vector2(3.0, 2.0), 1.0))
	out.append_array(r.effects(at, sea))
	if Run.chapter == 1:
		# The rock's last night.
		out.append(func() -> void: r.put(KrakenBody.new(), sea))
	return out

func _process(delta: float) -> void:
	if _title_cam != null:
		_title_t += delta * TITLE_ORBIT_SPEED
		var a := _title_t * TAU + 0.6
		_title_cam.look_at_from_position(Vector3(sin(a) * 38.0, 15.0, cos(a) * 38.0), Vector3(-3.0, 6.0, 0.0), Vector3.UP)
	_rescue_step(delta)
	_cine_step(delta)
	_rate_step(delta)
	if Run.active and not _rescue and not Net.is_client() and Input.is_action_just_pressed("skip"):
		Cycle.skip()
	_alarms(delta)

static func compass(p: Vector3) -> String:
	# The camera looks north (-Z), so +Z is south and +X is east.
	var names := ["north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west"]
	var a := fposmod(atan2(p.x, -p.z), TAU)
	return names[int(round(a / (TAU / 8.0))) % 8]

# ---- the relief boat: the end of Chapter One (Rescue) ----

const BOAT_BEACH := 0
## The boat waits this long for everyone; then any helper still ashore is taken off.
const BOAT_WAIT := 150.0
var boat: ReliefBoat
var jobs: Jobs
var _rescue := false
var _boat_wait := 0.0
var _total_kills := 0
var _cine: Camera3D

func _begin_rescue() -> void:
	_rescue = true
	# The dawn holds while the boat comes in: no more days, no more nights.
	Cycle.running = false
	var b := ReliefBoat.berth(BOAT_BEACH)
	_boat_in(b[0], b[1])
	Net.relay_rescue("arrive", [b[0], b[1]])
	hud.report("The relief boat!", [
		"The %s is coming in to the %s beach." % [ReliefBoat.NAME.capitalize(), compass(Terrain.beach_point(BOAT_BEACH, 0.5))],
		"Everyone down to the shingle and aboard: [E] at her plank.",
	], 16.0)

func _boat_in(shore: Vector3, mooring: Vector3) -> void:
	boat = ReliefBoat.new()
	boat.add_to_group("relief_boat")
	add_child(boat)
	boat.arrive(shore, mooring)

func _rescue_step(delta: float) -> void:
	if boat == null or not boat.waiting or Net.is_client():
		return
	_boat_wait += delta
	var all := true
	for p in players:
		if is_instance_valid(p) and not p.boarded:
			if _boat_wait > BOAT_WAIT and p.ai:
				boat.take_aboard(p)
			else:
				all = false
	if all:
		_sail()

func _sail() -> void:
	Audio.music("chapter_end", 3.0)
	boat.depart()
	boat.departed.connect(_chapter_end)
	Net.relay_rescue("depart", [])
	_follow_boat()

# The camera lets go of the keepers and watches the boat away.
func _follow_boat() -> void:
	director.let_go()
	_cine = Camera3D.new()
	_cine.fov = 46.0
	add_child(_cine)
	_cine.global_position = boat.global_position + Vector3(-14.0, 9.0, -6.0)
	_cine.current = true

func _cine_step(delta: float) -> void:
	if _cine == null or boat == null:
		return
	var want := boat.global_position + Vector3(-12.0, 7.0, -10.0)
	_cine.global_position = _cine.global_position.lerp(want, 1.0 - exp(-delta * 0.6))
	_cine.look_at(boat.global_position + Vector3(0.0, 1.5, 0.0), Vector3.UP)

func _chapter_end() -> void:
	if not Net.is_client():
		Net.relay_rescue("end", [])
	SaveSys.finish_chapter(1)
	var card := preload("res://scenes/ui/chapter_end.gd").new()
	card.nights = Rescue.night()
	card.kills = _total_kills
	card.sea = Difficulty.name()
	card.rating = NightRating.total_line()
	card.host_decides = Net.is_client()
	card.back_to_title.connect(_after_chapter.bind(false))
	card.stay_on.connect(_after_chapter.bind(true))
	add_child(card)
	Run.active = false

func _after_chapter(stay: bool) -> void:
	if stay:
		# The same run, kept on: no boat will come again.
		var d := SaveSys.load_run()
		d["endless"] = true
		SaveSys.write_run(d)
		if Net.is_host() and Net.started:
			Net.restart(true)
			return
		Run.quick_start = true
		Run.active = false
		get_tree().reload_current_scene()
		return
	SaveSys.clear_run()
	Run.active = false
	Net.leave()
	get_tree().reload_current_scene()

## A LAN client: the host's boat, mirrored here.
func net_rescue(kind: String, args: Array) -> void:
	match kind:
		"arrive":
			_rescue = true
			_boat_in(args[0], args[1])
		"depart":
			if boat != null:
				boat.depart()
				_follow_boat()
		"end":
			_chapter_end()

func _on_enemy_killed(e: Node) -> void:
	_total_kills += 1
	var how = e.get("last_hit")
	_count(String(how) if how else "hook")

func _on_structure_destroyed(s: Node) -> void:
	if s is Structure and s.is_in_group("camp"):
		_count("camp_lost")
		if s.id == "wire":
			hud.warn("The camp's wire is down!")
		elif s.id == "turbine":
			hud.warn("The wind turbine is wrecked: the lights round the camp are out!")
		else:
			var nm: String = s.display_name()
			hud.warn("%s is wrecked!" % (nm.left(1).to_upper() + nm.substr(1)))
			if camp.fallen():
				hud.warn("The camp has fallen: no power, no warmth, no food from it till it's mended.")
	elif s is Fence:
		_count("fence")
	elif s is Structure and Enemy.HOME_IDS.has(s.id):
		_count("home")

func _count(key: String, n: int = 1) -> void:
	_tally[key] = int(_tally.get(key, 0)) + n
	run_tally[key] = int(run_tally.get(key, 0)) + n

func _on_wave_incoming(points: Array, count: int) -> void:
	_count("ashore", count)
	# The fog comes up the beach ahead of them.
	if atmosphere != null and atmosphere.fog != null:
		for pt in points:
			atmosphere.fog.tongue(pt)
	# The lights dip as it comes ashore (the nearest beach is 20 m from the cottage).
	if events != null:
		for pt in points:
			events.fog_ashore(pt, ASHORE_REACH)

# One foghorn blast per landing, and a warning naming what and where.
func _on_group_warning(kind: String, points: Array, raid: bool) -> void:
	Audio.horn([1.0] if points.size() == 1 else [1.0, 1.0], -5.0)
	var what: String = SpawnerScript.WARNINGS.get(kind, "Something stirs in the water")
	var where: Array[String] = []
	for p in points:
		where.append(compass(p))
	var text := "%s — %s." % [what, " and ".join(where)]
	if raid:
		text += "  They're making for the cottage!"
	hud.warn(text)

# Something coming up the holm's beaches for the camp. With the alarm bell (research) the
# camp's bell rings and says which beach; without it, only a keeper on the holm notices.
func _on_holm_warning(kind: String, points: Array) -> void:
	_count("camp_raid")
	var beach := compass(points[0] - Vector3(Terrain.HOLM_C.x, 0.0, Terrain.HOLM_C.y))
	if Research.has("bell") or (Run.story and Villagers.alive("baird")):
		Audio.sfx("camp_bell", camp.generator.global_position, 2.0, 0.0)
		hud.warn("The camp's bell! Something's coming up the holm's %s beach, for the camp." % beach)
		return
	for k in players:
		if is_instance_valid(k) and not k.ai and Terrain.holm_side(k.global_position.x, k.global_position.z):
			hud.warn("Out on the holm, something's coming ashore on the %s side." % beach)
			return

# Four short blasts: the light is smothered.
func _on_smothered(on: bool) -> void:
	if on and Run.active:
		_count("smother")
		Audio.horn([1.0, 1.0, 1.0, 1.0], -1.0)
		hud.warn("The light is smothered! Throw your boathook at it from the crag top!")

func _unhandled_input(event: InputEvent) -> void:
	# Debug builds: F9 brings the Eel now.
	if OS.is_debug_build() and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F9 and Run.active:
		spawner.force_eel()

# Foghorn alarms: a guttering lamp blasts every few seconds; a failing lighthouse warns once a night.
func _alarms(delta: float) -> void:
	if not Run.active or Net.is_client():
		return
	var lamp := lighthouse.lamp
	if lamp.state == Lamp.State.GUTTERING:
		_gutter_horn_t -= delta
		if _gutter_horn_t <= 0.0:
			_gutter_horn_t = HORN_GUTTER_EVERY
			Audio.horn([1.0, 1.0, 1.0], -2.0)
			hud.warn("The lamp is guttering! Refuel it!")
	else:
		_gutter_horn_t = 0.0
	if lighthouse.health_ratio() < 0.3 and not _warned_low and lighthouse.hp > 0:
		_warned_low = true
		Audio.horn([1.0, 3.0], -2.0)
		hud.warn("The lighthouse is failing!")

# ---- world ----

func _build_environment() -> void:
	_env = Environment.new()
	_sky_mat = ProceduralSkyMaterial.new()
	_sky_mat.sun_angle_max = 20.0
	_sky_mat.sky_curve = 0.12
	# Past the end of the far sea there's a sliver of what's under the sky, all along the
	# horizon. It has to be the sky's own colour, or it's a black line drawn round the
	# night: so it darkens slowly, a long way down.
	_sky_mat.ground_curve = 0.35
	# Stars, the moon and cloud are painted over the gradient (art/source/textures/
	# build_sky.py); _apply_lighting brings them up and down with the day.
	_sky_cover = [_load_tex(SKY_DAY), _load_tex(SKY_DAY), _load_tex(SKY_NIGHT), _load_tex(SKY_DAY)]
	_storm_cover = _load_tex(SKY_STORM)
	_sky_mat.sky_cover = _sky_cover[0]
	_sky_mat.sky_cover_modulate = Color(0, 0, 0)
	var sky := Sky.new()
	sky.sky_material = _sky_mat
	_env.sky = sky
	_env.background_mode = Environment.BG_SKY
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_env.ssr_enabled = true
	_env.ssr_max_steps = 48
	_env.ssr_fade_in = 0.2
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	Settings.expose(_env, 0.95)
	_env.glow_enabled = true
	_env.glow_intensity = 0.8
	_env.glow_bloom = 0.06
	_env.glow_hdr_threshold = 1.0
	_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	_env.ssao_enabled = true
	_env.ssao_radius = 1.2
	_env.ssao_intensity = 1.8
	_env.fog_enabled = true
	# Fog thins the sky, but never hides the stars the way it hides a far shore.
	_env.fog_sky_affect = 0.45
	_env.volumetric_fog_sky_affect = 1.0
	_env.volumetric_fog_enabled = true
	# (What there is of it, and where, is FogBank's body. With none at all of its own the sky's
	# light wouldn't get into that.)
	_env.volumetric_fog_density = 0.0004
	_env.volumetric_fog_ambient_inject = 0.6
	_env.volumetric_fog_albedo = Color(0.9, 0.92, 0.95)
	_env.volumetric_fog_emission_energy = 1.0
	_env.volumetric_fog_anisotropy = 0.45
	_env.volumetric_fog_length = 64.0
	_env.adjustment_enabled = true
	_env.adjustment_saturation = 1.0
	_env.adjustment_contrast = 1.08
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-42.0, 35.0, 0.0)
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 80.0
	# (Not down in the hidden rooms.)
	_sun.light_cull_mask = 0xFFFFFFFF & ~HiddenRoom.LAYER
	add_child(_sun)
	add_child(Shades.new())
	Settings.use_world(_env, _sun)

func _load_tex(path: String) -> Texture2D:
	return load(path) as Texture2D if ResourceLoader.exists(path) else null

# What the sky's cover (cloud by day; stars, moon and cloud by night, or one low roof of
# torn cloud if it's blowing) is multiplied by in each phase.
const SKY_DAY := "res://art/textures/sky_day.png"
const SKY_NIGHT := "res://art/textures/sky_night.png"
const SKY_STORM := "res://art/textures/sky_storm.png"
const SKY_COVER := [Color(1.0, 1.0, 1.0), Color(0.95, 0.62, 0.5), Color(1.0, 1.0, 1.0), Color(0.95, 0.78, 0.72)]
# The light along the horizon in the night sky's picture, and in the storm's, on average.
# What's under the sky there has to match (_apply_lighting): a sliver of it shows past the
# end of the far sea.
const NIGHT_HAZE := Color(0.041, 0.048, 0.058)
const SKY_STORM_COVER := Color(1.2, 1.2, 1.2)
const STORM_HAZE := Color(0.027, 0.031, 0.036)
var _sky_cover: Array = []
var _storm_cover: Texture2D
var _sky_tween: Tween

# Bring the sky's cover to phase p's: straight over if its picture is the same one,
# else down to nothing, the picture changed, and up again.
func _apply_sky(p: int, duration: float, overcast: bool) -> void:
	if _sky_cover.is_empty():
		return
	var to: Color = SKY_STORM_COVER if overcast else SKY_COVER[p]
	var tex: Texture2D = _storm_cover if overcast else _sky_cover[p]
	if _sky_tween and _sky_tween.is_valid():
		_sky_tween.kill()
	if duration <= 0.0:
		_sky_mat.sky_cover = tex
		_sky_mat.sky_cover_modulate = to
		return
	_sky_tween = create_tween()
	if _sky_mat.sky_cover != tex:
		_sky_tween.tween_property(_sky_mat, "sky_cover_modulate", Color(0, 0, 0), duration * 0.5)
		_sky_tween.tween_callback(func() -> void: _sky_mat.sky_cover = tex)
		_sky_tween.tween_property(_sky_mat, "sky_cover_modulate", to, duration * 0.5)
	else:
		_sky_tween.tween_property(_sky_mat, "sky_cover_modulate", to, duration)

func _build_ground() -> void:
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	ground.collision_layer = 1
	ground.collision_mask = 0
	add_child(ground)
	var mesh := Terrain.build_mesh()
	Terrain.lay(ground, "rock", mesh, Terrain.GRID_HALF * 2.0, Look.crag_mat())
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	ground.add_child(cs)
	# The holm's ground, a second mesh beside the first.
	var holm_mesh := Terrain.build_holm_mesh()
	Terrain.lay(ground, "holm", holm_mesh, Terrain.HOLM_GRID_X.y - Terrain.HOLM_GRID_X.x, Look.crag_mat())
	var hcs := CollisionShape3D.new()
	hcs.shape = holm_mesh.create_trimesh_shape()
	ground.add_child(hcs)
	# Gull Rock's, out to the north-east.
	var islet_mesh := Terrain.build_islet_mesh()
	Terrain.lay(ground, "islet", islet_mesh, Terrain.ISLET_GRID.size.x, Look.crag_mat())
	var ics := CollisionShape3D.new()
	ics.shape = islet_mesh.create_trimesh_shape()
	ground.add_child(ics)
	_build_rocks()
	_lips.append_array(RockDress.edge(Terrain.HOLM_C, Terrain.holm_edge_dist, 0.8))
	_lips.append_array(RockDress.edge(Terrain.ISLET_C, Terrain.islet_edge_dist, 0.6, 16.0))
	add_child(RockDress.seam())
	_build_grass()
	Props.flowers(self, 240)
	# The gear lying about the place, drawn into one mesh for each kind of surface.
	var gear := MeshKit.new()
	var thin := MeshKit.new()
	Props.ledge_rope(self, 0.12, 0.97, 16)
	# The landing: a jetty off the east beach, with pots stacked on the shingle.
	var east := float(Terrain.BEACHES[0])
	Props.jetty(self, gear, thin, _shore_point(0, JETTY_LATERAL), deg_to_rad(east))
	Props.lobster_pot(gear, Terrain.beach_point(0, 0.66, JETTY_LATERAL - 0.6) + Vector3(0.0, -0.05, 0.0), 0.4)
	Props.lobster_pot(gear, Terrain.beach_point(0, 0.7, JETTY_LATERAL + 0.5) + Vector3(0.0, -0.05, 0.0), 1.3)
	var shed: Vector3 = _on_pad(Terrain.PADS[2][0], Terrain.PADS[2][1])
	Props.crate(gear, _on_pad(shed.x + 2.3, shed.z - 0.4), 0.3)
	Props.crate(gear, _on_pad(shed.x + 2.7, shed.z + 0.4), 1.1, 0.45)
	Props.barrel(gear, _on_pad(shed.x - 2.3, shed.z - 0.5))
	Props.barrel(gear, _on_pad(shed.x - 2.7, shed.z + 0.2), Color(0.18, 0.2, 0.22))
	var firm := StaticBody3D.new()
	# Solid to keepers only: creatures (which don't collide with layer 1) go by.
	firm.collision_layer = 1
	firm.collision_mask = 0
	add_child(firm)
	for row: Array in [[2.3, -0.4, 0.3, 0.55], [2.7, 0.4, 0.26, 0.45], [-2.3, -0.5, 0.29, 0.8], [-2.7, 0.2, 0.29, 0.8]]:
		Geo.cyl_shape(firm, row[2], row[3], _on_pad(shed.x + float(row[0]), shed.z + float(row[1])) + Vector3(0.0, float(row[3]) * 0.5, 0.0))
	_build_rod()
	var cottage: Vector3 = _on_pad(Terrain.PADS[0][0], Terrain.PADS[0][1])
	Props.washing_line(gear, _on_pad(cottage.x + 3.2, cottage.z + 0.6), _on_pad(cottage.x + 2.4, cottage.z + 2.4))
	gear.finish(_holder("Gear"))
	thin.finish(_holder("Cordage"), {}, false)

## Which way out from the lighthouse the rod stands (degrees round from south toward the
## east), on the edge below the garden, with nothing but sea in front of it.
const ROD_BEARING := 33.0

func _build_rod() -> void:
	var out := Vector3(sin(deg_to_rad(ROD_BEARING)), 0.0, cos(deg_to_rad(ROD_BEARING)))
	var r := 12.0
	while Terrain.walkable(out.x * (r + 0.05), out.z * (r + 0.05)):
		r += 0.05
	var spot := FishingSpot.new("off the edge", true)
	var at := out * (r - 0.12)
	spot.position = Vector3(at.x, Terrain.height_at(at.x, at.z), at.z)
	spot.rotation.y = atan2(-out.x, -out.z)
	add_child(spot)

func _holder(holder_name: String) -> Node3D:
	var n := Node3D.new()
	n.name = holder_name
	add_child(n)
	return n

# Where the sea meets beach i's shingle, offset sideways.
func _shore_point(i: int, lateral: float) -> Vector3:
	var t := 0.0
	while t < 1.0 and Terrain.beach_point(i, t, lateral).y < Terrain.SEA_LEVEL + 0.4:
		t += 0.01
	return Terrain.beach_point(i, t, lateral)

func _build_rocks() -> void:
	# All of it one mesh (RockKit); the turf over its edges another.
	var kit := RockKit.new()
	var turf := RockKit.new()
	var coast := RockDress.edge(Vector2.ZERO, func(x: float, z: float) -> float: return Vector2(x, z).length() - Terrain.coast_radius(Terrain.compass_deg(x, z)), 0.8)
	RockDress.cliffs(kit, coast.filter(func(e: Array) -> bool: return coast.find(e) % 2 == 0), Terrain.CLIFF_WIDTH, CRAG_ROCK, CRAG_ROCK_DARK, 3100)
	RockDress.lip(turf, coast, Terrain.GRASS_A, 3900)
	_lips.append_array(coast)
	RockDress.crag(kit, turf, CRAG_ROCK, CRAG_ROCK_DARK)
	# Crags along the foot of the cliffs and round the crag, a few boulders on the meadow, and sea stacks in the swell.
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var placed := 0
	for i in 160:
		if placed >= 70:
			break
		var a := rng.randf() * 360.0
		var r := Terrain.coast_radius(a) + rng.randf_range(0.6, 2.6)
		var p := Terrain.at_angle(a, r)
		if Terrain.beach_weight(p.x, p.z) > 0.05:
			continue
		var s := rng.randf_range(0.7, 1.7)
		p.y -= s * 0.25
		if placed % 2 == 0:
			_stone(kit, 40 + i * 7, Vector3(s * 1.4, s * 1.3, s * 1.2), p, CRAG_ROCK_DARK, 0.45)
		placed += 1
	# Fallen rock at the crag's foot, clear of the track. (Not in anybody's way, but in the way
	# of the view from behind them.)
	var fallen := Geo.overhead(self)
	for i in 14:
		var a := Terrain.LEDGE_START + Terrain.LEDGE_SWEEP * 0.15 + rng.randf() * Terrain.LEDGE_SWEEP * 0.95
		var s_at := Terrain.ledge_s(sin(deg_to_rad(a)), cos(deg_to_rad(a)))
		if s_at < 0.0:
			s_at = 1.0
		var r := Terrain.ledge_radius(s_at) + Terrain.LEDGE_HALF + Terrain.CRAG_BLEND + rng.randf_range(0.1, 0.5)
		if r > Terrain.RING_R - 1.0:
			continue
		var p := Terrain.at_angle(a, r)
		var s := rng.randf_range(0.5, 1.0)
		_stone(kit, 700 + i * 11, Vector3(s * 1.2, s, s * 1.1), p - Vector3(0.0, s * 0.2, 0.0), Color(0.36, 0.35, 0.33), 0.6)
		var ball := CollisionShape3D.new()
		ball.shape = SphereShape3D.new()
		(ball.shape as SphereShape3D).radius = s * 0.58
		ball.position = p - Vector3(0.0, s * 0.2, 0.0)
		fallen.add_child(ball)
	var boulders := [Terrain.at_angle(60.0, 12.6), Terrain.at_angle(140.0, 12.2), Terrain.at_angle(220.0, 12.4), Terrain.at_angle(300.0, 12.8)]
	for i in boulders.size():
		var p: Vector3 = boulders[i]
		p.y -= 0.1
		_stone(kit, 500 + i * 13, Vector3(0.9, 0.6, 0.8), p, Look.STONE, 0.8)
	# (Where, how wide and how high: the taller ones to the north, out of the way of the view.)
	for a: Array in [[-25.0, -13.0, 2.9, 3.6], [30.5, -19.5, 3.3, 6.4], [-10.0, -27.0, 3.0, 5.2], [15.0, -24.0, 2.5, 3.1], [-26.5, 9.0, 3.1, 5.6], [25.0, 12.5, 2.3, 3.4], [-16.0, 22.0, 2.8, 2.6]]:
		var i := _stack_tops.size()
		_stack_tops.append(_stack(kit, 900 + i * 17, Vector3(a[2], a[3], float(a[2]) * 0.8), Vector2(a[0], a[1]), Color(0.33, 0.32, 0.30), float(i) * 0.9))
	kit.build(self, "Crags")
	turf.build(self, "Turf", RockDress.turf_mat())

const CRAG_ROCK := Color(0.40, 0.385, 0.355)
const CRAG_ROCK_DARK := Color(0.27, 0.265, 0.255)

# A stone in `kit`, turned by its seed.
func _stone(kit: RockKit, seed_value: int, size: Vector3, pos: Vector3, base: Color, moss: float) -> void:
	if pos.y + size.y * 0.4 > Terrain.SEA_LEVEL + 0.1 and Terrain.height_at(pos.x, pos.z) < Terrain.SEA_LEVEL - 0.25:
		_standing.append(Vector3(pos.x, pos.z, minf(size.x, size.z) * 0.42))
	kit.stone(Transform3D(Basis(Vector3.UP, float(seed_value % 360) * 0.0174533), pos), seed_value, size, base, moss, Terrain.SEA_LEVEL)

# The clifftops' edges, for the grass that hangs over them.
var _lips: Array = []
func _stack(kit: RockKit, seed_value: int, size: Vector3, at: Vector2, base: Color, turn: float) -> Vector3:
	_standing.append(Vector3(at.x, at.y, (size.x + size.z) * 0.25))
	return kit.stack(Vector3(at.x, Terrain.SEA_LEVEL, at.y), seed_value, size, base, turn)

# The tops of the sea stacks, for the birds.
var _stack_tops := PackedVector3Array()
# The rocks that stand in the water clear of the land (x, z, how far out they reach): the
# sea breaks round them.
var _standing: Array[Vector3] = []

func _build_grass() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = Look.grass_tuft_mesh()
	var tufts: PackedFloat32Array = Baked.take("grass", _plant_grass)
	mm.instance_count = tufts.size() / 12
	mm.buffer = tufts
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/grass.gdshader")
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)

# Where every tuft goes, and which way it's turned (Geo.many).
func _plant_grass() -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1890
	var xforms: Array[Transform3D] = []
	for i in GRASS_TUFTS:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf_range(3.6 * 3.6, 15.5 * 15.5))
		var p := Vector3(sin(a) * r, 0.0, cos(a) * r)
		if not Terrain.is_grassy(p.x, p.z):
			continue
		p.y = Terrain.height_at_v(p)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.7, 1.35))
		xforms.append(Transform3D(b, p))
	# The holm's grazing, round the outside of the wire.
	for i in HOLM_GRASS_TUFTS:
		var p := Vector3(Terrain.HOLM_C.x + rng.randf_range(-1.0, 1.0) * Terrain.HOLM_HALF.x, 0.0,
			Terrain.HOLM_C.y + rng.randf_range(-1.0, 1.0) * Terrain.HOLM_HALF.y)
		if not Terrain.is_grassy(p.x, p.z):
			continue
		p.y = Terrain.height_at_v(p)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.6, 1.2))
		xforms.append(Transform3D(b, p))
	# Gull Rock's turf, thick where the colony feeds it.
	for i in ISLET_GRASS_TUFTS:
		var q := Vector2(rng.randf_range(-1.0, 1.0) * Terrain.ISLET_HALF.x, rng.randf_range(-1.0, 1.0) * Terrain.ISLET_HALF.y)
		var p := Terrain.islet_world(q)
		if not Terrain.is_grassy(p.x, p.z):
			continue
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.7, 1.3))
		xforms.append(Transform3D(b, p))
	# Long grass hanging over the clifftops, leaning out where the turf breaks (RockDress).
	for e: Array in _lips:
		var p: Vector2 = e[0]
		var n: Vector2 = e[1]
		if not RockDress._clear(p):
			continue
		for k in 3:
			var at := p + n * rng.randf_range(-0.35, 0.22) + Vector2(-n.y, n.x) * rng.randf_range(-0.5, 0.5)
			var y := Terrain.height_at(at.x, at.y)
			if y < Terrain.SEA_LEVEL + 1.0:
				continue
			var lean := Basis(Vector3(n.y, 0.0, -n.x), rng.randf_range(0.25, 0.8))
			xforms.append(Transform3D(lean * Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.5, 0.9)), Vector3(at.x, y - 0.02, at.y)))
	return Geo.many(xforms)

func _on_pad(x: float, z: float) -> Vector3:
	return Vector3(x, Terrain.height_at(x, z), z)

func _face_inward(n: Node3D) -> void:
	# Local +Z points away from the lighthouse, so doors on local -Z face it.
	n.rotation.y = atan2(n.position.x, n.position.z)

func _build_homestead() -> void:
	var cottage := Cottage.new()
	cottage.position = _on_pad(Terrain.PADS[0][0], Terrain.PADS[0][1])
	_face_inward(cottage)
	add_child(cottage)
	var garden := Garden.new()
	garden.position = _on_pad(Terrain.PADS[1][0], Terrain.PADS[1][1])
	_face_inward(garden)
	add_child(garden)
	_build_shed(_on_pad(Terrain.PADS[2][0], Terrain.PADS[2][1]))

# ---- Gull Rock ----

# The islet: rocks round it and on it, thrift in the turf, the gulls' nests, the iron
# ring and post at the slip's foot, the rowing boat that runs out to it from the jetty,
# and the gulls themselves.
func _build_islet() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	var kit := RockKit.new()
	var turf := RockKit.new()
	var coast := RockDress.edge(Terrain.ISLET_C, Terrain.islet_edge_dist, 0.75, 16.0)
	RockDress.cliffs(kit, coast.filter(func(e: Array) -> bool: return coast.find(e) % 2 == 0), Terrain.ISLET_CLIFF, Terrain.WHIN, Terrain.WHIN_DARK, 4400)
	RockDress.lip(turf, coast, Terrain.COLONY_TURF, 4800)
	# Skerries and fallen blocks at the cliffs' foot, and boulders on the top.
	var placed := 0
	for i in 160:
		if placed >= 26:
			break
		var a := rng.randf() * TAU
		var dir := Vector2(sin(a), cos(a))
		var p := Terrain.ISLET_C
		for k in 100:
			p = Terrain.ISLET_C + dir * float(k) * 0.2
			if Terrain.islet_edge_dist(p.x, p.y) > rng.randf_range(0.8, 2.6):
				break
		if Terrain.islet_slip_weight(p.x, p.y) > 0.05 or Geo.flat_dist(Vector3(p.x, 0, p.y), Terrain.islet_slip_point(0.3)) < 4.0:
			continue
		var sz := rng.randf_range(0.6, 1.5)
		var at := Vector3(p.x, maxf(Terrain.height_at(p.x, p.y), Terrain.SEA_LEVEL - 0.3) - sz * 0.3, p.y)
		if placed % 2 == 0:
			_stone(kit, 1500 + i * 7, Vector3(sz * 1.3, sz * 1.1, sz * 1.2), at, Terrain.WHIN, 0.25)
		placed += 1
	for sk in [Vector2(-9.5, -3.0), Vector2(9.0, 4.0), Vector2(-6.0, 6.5)]:
		var w := Terrain.islet_world(sk)
		w.y = Terrain.SEA_LEVEL - 0.5
		_stone(kit, 1900 + int(sk.x * 10.0), Vector3(1.8, 2.4, 1.6), w, Terrain.WHIN_DARK, 0.2)
	var tops: Array[Vector3] = []
	for i in 40:
		if tops.size() >= 6:
			break
		var q := Vector2(rng.randf_range(-0.8, 0.8) * Terrain.ISLET_HALF.x, rng.randf_range(-0.7, 0.7) * Terrain.ISLET_HALF.y)
		var w := Terrain.islet_world(q)
		if Terrain.islet_outcrop(w.x, w.z) < 0.4 or Terrain.islet_edge_dist(w.x, w.z) > -1.0:
			continue
		var sz := rng.randf_range(0.5, 0.9)
		_stone(kit, 1700 + i * 5, Vector3(sz * 1.2, sz * 0.8, sz), w - Vector3(0.0, sz * 0.15, 0.0), Terrain.WHIN, 0.15)
		tops.append(w + Vector3(0.0, sz * 0.55, 0.0))
	kit.build(self, "IsletCrags")
	turf.build(self, "IsletTurf", RockDress.turf_mat())
	_islet_thrift(rng)
	# The nests, spread over the top and the upper ledges, clear of the slip.
	var nests: Array[Vector3] = []
	for i in 300:
		if nests.size() >= NESTS:
			break
		var q := Vector2(rng.randf_range(-0.9, 0.9) * Terrain.ISLET_HALF.x, rng.randf_range(-0.85, 0.85) * Terrain.ISLET_HALF.y)
		var w := Terrain.islet_world(q)
		if Terrain.islet_edge_dist(w.x, w.z) > -0.5 or Terrain.slope_at(w.x, w.z) > 0.5 or not Terrain.walkable(w.x, w.z):
			continue
		if Geo.flat_dist(w, Terrain.islet_slip_point(1.0)) < 2.6 or Terrain.islet_slip_weight(w.x, w.z) > 0.05:
			continue
		var crowded := false
		for o in nests:
			crowded = crowded or Geo.flat_dist(o, w) < 2.4
		if crowded:
			continue
		nests.append(w)
		var n := GullNest.new()
		n.seed_value = 600 + i
		n.position = w
		n.rotation.y = rng.randf() * TAU
		add_child(n)
	# The slip's foot: an iron ring in a stone post, the boat's line made fast to it.
	var foot := _islet_foot()
	var iron := MeshKit.new()
	iron.bevelled("dressed", Vector3(0.26, 0.9, 0.24), foot + Vector3(1.2, 0.12, 0.0), Color(0.5, 0.5, 0.48), Basis(Vector3.UP, 0.3) * Basis(Vector3.RIGHT, 0.05), 0.04)
	iron.torus("iron", 0.085, 0.014, foot + Vector3(1.2, 0.42, 0.15), Color(0.32, 0.18, 0.12), Basis(Vector3.RIGHT, PI * 0.5), 14, 6)
	iron.rod("iron", foot + Vector3(1.2, 0.5, 0.08), foot + Vector3(1.2, 0.5, 0.17), 0.022, Color(0.32, 0.18, 0.12))
	iron.finish(_holder("SlipPost"))
	_build_rowing_boat(foot)
	# The gulls, and everywhere they stand.
	FindPlaces.gull(self, nests)
	gulls = GullFlocks.new()
	add_child(gulls)
	var into_wind := atan2(Weather.WIND_DIR.x, Weather.WIND_DIR.z)
	for w in nests:
		gulls.add_perch(w + Vector3(0.45, 0.0, 0.2), into_wind, 2)
	for w in tops:
		gulls.add_perch(w, into_wind, 2)
	var perched := 0
	for i in 400:
		if perched >= 18:
			break
		var a := rng.randf() * TAU
		var dir := Vector2(sin(a), cos(a))
		var r := 0.0
		var p := Terrain.ISLET_C
		while r < 12.0 and Terrain.islet_edge_dist(p.x, p.y) < -0.35:
			r += 0.15
			p = Terrain.ISLET_C + dir * r
		# The clifftop's edge, or a ledge a step down.
		p += dir * rng.randf_range(0.0, 0.9)
		var h := Terrain.height_at(p.x, p.y)
		if h < Terrain.SEA_LEVEL + 0.6 or Terrain.islet_slip_weight(p.x, p.y) > 0.05:
			continue
		gulls.add_perch(Vector3(p.x, h, p.y), into_wind, 2)
		perched += 1
	for b in Terrain.BEACHES.size():
		for lat: float in [-1.6, 1.4]:
			gulls.add_perch(Terrain.beach_point(b, 0.42, lat), into_wind, 0)
	for b in Terrain.HOLM_BEACHES.size():
		gulls.add_perch(Terrain.holm_beach_point(b, 0.45, 1.0), into_wind, 1)
	# Puffins on Gull Rock's turf, shags along its foot with their wings out.
	for i in 300:
		var a := rng.randf() * TAU
		var p := Terrain.ISLET_C + Vector2(sin(a), cos(a)) * rng.randf_range(0.5, 9.0)
		var h := Terrain.height_at(p.x, p.y)
		var edge := Terrain.islet_edge_dist(p.x, p.y)
		if Terrain.islet_slip_weight(p.x, p.y) > 0.05:
			continue
		if _count_perches(3) < 14 and edge < -0.6 and edge > -2.4 and h > Terrain.ISLET_HEIGHT - 0.6:
			gulls.add_perch(Vector3(p.x, h, p.y), rng.randf() * TAU, 3)
		elif _count_perches(4) < 8 and h > Terrain.SEA_LEVEL + 0.12 and h < Terrain.SEA_LEVEL + 0.7:
			gulls.add_perch(Vector3(p.x, h, p.y), into_wind, 4)
	# And on the sea stacks: a shag with its wings out, a gull beside it.
	for w in _stack_tops:
		gulls.add_perch(w, into_wind, 4)
		gulls.add_perch(w + Vector3(0.45, -0.06, 0.25), into_wind, 2)

# Last of all that's on the shore, so the seals can see what's lying there already.
func _build_wildlife() -> void:
	wildlife = Wildlife.new()
	add_child(wildlife)
	wildlife.birds = gulls
	gulls.fishing = wildlife.offing
	ambience = Ambience.new()
	ambience.wildlife = wildlife
	ambience.boats = [rowing_boat]
	add_child(ambience)

func _count_perches(kind: int) -> int:
	return gulls.perches.filter(func(p: Array) -> bool: return int(p[2]) == kind).size()

func _islet_foot() -> Vector3:
	var t := 0.0
	while t < 1.0 and Terrain.islet_slip_point(t).y < Terrain.SEA_LEVEL + 0.1:
		t += 0.01
	return Terrain.islet_slip_point(t)

# Thrift: cushions of sea pink all over the top.
func _islet_thrift(rng: RandomNumberGenerator) -> void:
	# (The stream of random numbers is kept as it was: the nests are placed after this.)
	var k := RockKit.new()
	for i in 120:
		var q := Vector2(rng.randf_range(-1.0, 1.0) * Terrain.ISLET_HALF.x, rng.randf_range(-1.0, 1.0) * Terrain.ISLET_HALF.y)
		var w := Terrain.islet_world(q)
		if Terrain.islet_edge_dist(w.x, w.z) > 0.6 or w.y < Terrain.SEA_LEVEL + 0.8 or Terrain.islet_slip_weight(w.x, w.z) > 0.1:
			continue
		var heads := PackedVector3Array()
		var size := rng.randf_range(0.7, 1.4)
		for n in 5:
			var a := rng.randf() * TAU
			heads.append(Vector3(sin(a), rng.randf(), cos(a)))
		k.thrift(w, size, heads, i)
	var mi := k.build(self, "Thrift", MeshKit.soft("leaf"))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# The boat at the east beach's jetty, with its line out to Gull Rock.
func _build_rowing_boat(islet_foot: Vector3) -> void:
	var east := deg_to_rad(float(Terrain.BEACHES[0]))
	var start := _shore_point(0, JETTY_LATERAL)
	var jetty := Transform3D(Basis(Vector3.UP, east), start + Vector3(0.0, -0.05, 0.0))
	var main_at := jetty * Vector3(1.55, 0.0, 2.7)
	main_at.y = Terrain.SEA_LEVEL
	var main_moor := Transform3D(Basis(Vector3.UP, east + 0.08), main_at)
	var outward := Vector3(sin(east), 0.0, cos(east))
	var slip := deg_to_rad(Terrain.ISLET_LANDING)
	var slip_out := Vector3(sin(slip), 0.0, cos(slip))
	var across := Vector3(cos(slip), 0.0, -sin(slip))
	var islet_at := islet_foot + slip_out * 2.3 + across * 1.3
	islet_at.y = Terrain.SEA_LEVEL
	var islet_moor := Transform3D(Basis(Vector3.UP, slip), islet_at)
	rowing_boat = RowingBoat.new()
	rowing_boat.name = "RowingBoat"
	rowing_boat.sea_mat = _sea_mat
	add_child(rowing_boat)
	var via := [main_at + outward * 3.5 + Vector3(0.0, 0.0, -1.5), Vector3(25.5, Terrain.SEA_LEVEL, -12.0), Vector3(25.0, Terrain.SEA_LEVEL, -21.5), islet_at + slip_out * 4.5]
	# Where keepers take the boat: on the shingle just up from the jetty's foot, on flat ground.
	var board_at := start
	var t := 0.0
	while t < 0.6:
		var c := Terrain.beach_point(0, t, JETTY_LATERAL - 0.9)
		if c.y > Terrain.SEA_LEVEL + 0.25 and Terrain.walkable(c.x, c.z) and Terrain.slope_at(c.x, c.z) < 0.6:
			board_at = c
			break
		t += 0.01
	rowing_boat.setup(main_moor, board_at, islet_moor, islet_foot, via)
	# The running line: made fast to the jetty's end post and to the ring on the rock.
	_line(jetty * Vector3(0.6, 0.25, 3.8), jetty * Vector3(0.75, 0.0, 5.2) + Vector3(0.0, Terrain.SEA_LEVEL - start.y - 0.1, 0.0))
	_line(islet_foot + Vector3(1.2, 0.5, 0.0), islet_foot + slip_out * 3.0 + Vector3(0.0, Terrain.SEA_LEVEL - islet_foot.y - 0.05, 0.0))

# A rope hanging slack from a to b, where it goes under the water.
func _line(a: Vector3, b: Vector3) -> void:
	var k := MeshKit.new()
	k.hang("rope", a, b, 0.18, 0.012, Color(0.44, 0.37, 0.25), 8, 5)
	k.finish(_holder("Line"), {}, false)

# The holm: the camp on it, the rope bridge across to it, rocks along its shore.
func _build_holm() -> void:
	camp = Camp.new()
	add_child(camp)
	var ends := Terrain.bridge_ends()
	bridge = RopeBridge.new(ends[0], ends[1])
	add_child(bridge)
	var rng := RandomNumberGenerator.new()
	rng.seed = 312
	var kit := RockKit.new()
	var turf := RockKit.new()
	var coast := RockDress.edge(Terrain.HOLM_C, Terrain.holm_edge_dist, 0.95)
	RockDress.cliffs(kit, coast.filter(func(e: Array) -> bool: return coast.find(e) % 2 == 0), Terrain.HOLM_CLIFF, HOLM_ROCK, HOLM_ROCK.darkened(0.35), 6100)
	RockDress.lip(turf, coast, Terrain.GRASS_B, 6900)
	var placed := 0
	for i in 200:
		if placed >= 26:
			break
		var a := rng.randf() * TAU
		var dir := Vector2(sin(a), cos(a))
		# March out from the middle to just past the clifftop.
		var p := Terrain.HOLM_C
		for k in 120:
			p = Terrain.HOLM_C + dir * float(k) * 0.25
			if Terrain.holm_edge_dist(p.x, p.y) > rng.randf_range(0.6, 2.4):
				break
		if Terrain.holm_beach_weight(p.x, p.y) > 0.05 or Terrain.bridge_coords(p.x, p.y).y < 2.5 and Terrain.bridge_coords(p.x, p.y).x < 1.1:
			continue
		var s := rng.randf_range(0.6, 1.5)
		var at := Vector3(p.x, Terrain.height_at(p.x, p.y) - s * 0.25, p.y)
		_stone(kit, 1300 + i * 7, Vector3(s * 1.4, s * 1.1, s * 1.2), at, HOLM_ROCK, 0.3)
		placed += 1
	_build_holm_rocks(rng, kit)
	# Rocks in the gully under the bridge, the sea breaking over them.
	var e0: Vector3 = ends[0]
	var e1: Vector3 = ends[1]
	for i in 5:
		var u := 0.2 + float(i) * 0.15
		var q := e0.lerp(e1, u) + Vector3(rng.randf_range(-3.0, 3.0), 0.0, rng.randf_range(-3.0, 3.0))
		q.y = Terrain.SEA_LEVEL - 0.7
		_stone(kit, 1700 + i * 13, Vector3(1.8, 1.6, 1.5) * rng.randf_range(0.7, 1.2), q, Color(0.27, 0.27, 0.27), 0.4)
	kit.build(self, "HolmCrags")
	turf.build(self, "HolmTurf", RockDress.turf_mat())

const HOLM_ROCK := Color(0.40, 0.30, 0.25)

# Skerries off the holm, a sea stack off its north-east point, and boulders on its knolls.
func _build_holm_rocks(rng: RandomNumberGenerator, kit: RockKit) -> void:
	var c := Terrain.HOLM_C
	var placed := 0
	for i in 400:
		if placed >= 9:
			break
		var a := rng.randf() * TAU
		var dir := Vector2(sin(a), cos(a))
		var want := rng.randf_range(5.0, 12.0)
		var p := c
		for k in 160:
			p = c + dir * float(k) * 0.25
			if Terrain.holm_edge_dist(p.x, p.y) > want:
				break
		if _near_landing(p) or Terrain.height_at(p.x, p.y) > Terrain.SEA_LEVEL - 0.6 or p.x < 34.0:
			continue
		for r in rng.randi_range(2, 4):
			var s := rng.randf_range(1.0, 2.4)
			var off := Vector3(rng.randf_range(-1.8, 1.8), 0.0, rng.randf_range(-1.8, 1.8))
			var at := Vector3(p.x, Terrain.SEA_LEVEL - s * 0.45, p.y) + off
			_stone(kit, 2100 + i * 11 + r, Vector3(s * 1.5, s, s * 1.3), at, HOLM_ROCK.darkened(0.15), 0.15)
		placed += 1
	# The stack: a pillar of the same beds, cut off by the sea.
	var sa := deg_to_rad(215.0)
	var sp := c + Vector2(sin(sa), cos(sa)) * 6.0
	for k in 160:
		sp = c + Vector2(sin(sa), cos(sa)) * float(k) * 0.25
		if Terrain.holm_edge_dist(sp.x, sp.y) > 7.0:
			break
	_stack_tops.append(_stack(kit, 2517, Vector3(2.9, 6.0, 2.4), sp, HOLM_ROCK, 0.5))
	# Boulders where the rock breaks through the turf.
	var b := 0
	for i in 600:
		if b >= 22:
			break
		var p := c + Vector2(rng.randf_range(-20.0, 20.0), rng.randf_range(-18.0, 18.0))
		if Terrain.holm_outcrop(p.x, p.y) < 0.5 or Terrain.holm_edge_dist(p.x, p.y) > -1.0:
			continue
		var s := rng.randf_range(0.35, 0.9)
		_stone(kit, 2600 + i, Vector3(s * 1.3, s * 0.8, s), Vector3(p.x, Terrain.height_at(p.x, p.y) - s * 0.2, p.y), HOLM_ROCK, 0.4)
		b += 1

# Near where creatures land on the holm, or the bridge's gully: kept clear of rocks.
func _near_landing(p: Vector2) -> bool:
	for i in Terrain.HOLM_BEACHES.size():
		for t in [0.0, 0.3]:
			var q := Terrain.holm_beach_point(i, t)
			if p.distance_to(Vector2(q.x, q.z)) < 6.0:
				return true
	var bc := Terrain.bridge_coords(p.x, p.y)
	return bc.x > -0.2 and bc.x < 1.2 and absf(bc.y) < 5.0

func _build_shed(at: Vector3) -> void:
	var shed := Shed.new()
	shed.position = at
	_face_inward(shed)
	add_child(shed)

func _build_sea() -> void:
	var sea := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	# Wide enough for both islands, with open sea all round.
	plane.size = Vector2(230.0, 170.0)
	plane.subdivide_width = 240
	plane.subdivide_depth = 180
	sea.mesh = plane
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/sea.gdshader")
	sea.material_override = mat
	# The three shores, baked from the ground itself: the rock's, the holm's and Gull Rock's.
	SeaWaves.set_place(mat, [
		[Rect2(-24.0, -24.0, 48.0, 48.0), Terrain._main_height],
		[Terrain.SHORE_RECT, Terrain._holm_height],
		[Terrain.ISLET_SHORE_RECT, Terrain._islet_height],
	])
	_sea_mat = mat
	sea.position = Vector3(24.0, Terrain.SEA_LEVEL, 0.0)
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sea)
	# The sea beyond, out to the horizon; the mainland a low line to the north, and a
	# skerry or two between (looks only).
	Backdrop.far_sea(self, Vector3(24.0, 0.0, 0.0), mat)
	Backdrop.far_coast(self, Vector3(10.0, Terrain.SEA_LEVEL, -210.0), 0.08, 520.0, 20.0, 3)
	Backdrop.far_coast(self, Vector3(-190.0, Terrain.SEA_LEVEL, -120.0), 1.1, 260.0, 12.0, 7)
	Backdrop.far_coast(self, Vector3(150.0, Terrain.SEA_LEVEL, 130.0), -0.6, 60.0, 5.0, 11)

func _build_fences() -> void:
	# Across the head of each beach gully. Local +X becomes (cos a, 0, -sin a): across the beach.
	var neck := Terrain.beach_half_width(BEACH_FENCE_T)
	for i in Terrain.BEACHES.size():
		var f := Fence.new(neck * 2.0 - FENCE_GAP)
		f.position = Terrain.beach_point(i, BEACH_FENCE_T, FENCE_GAP * 0.5)
		f.rotation.y = deg_to_rad(float(Terrain.BEACHES[i]))
		add_child(f)
	# Across the ledge, gap on the inside against the crag wall.
	for s in LEDGE_FENCES:
		var a := deg_to_rad(Terrain.LEDGE_START + float(s) * Terrain.LEDGE_SWEEP)
		var r := Terrain.ledge_radius(float(s)) + FENCE_GAP * 0.5
		var f := Fence.new(Terrain.LEDGE_HALF * 2.0 - FENCE_GAP)
		f.position = Vector3(sin(a) * r, Terrain.ledge_height(float(s)), cos(a) * r)
		# Local +X along the radius.
		f.rotation.y = a - PI * 0.5
		add_child(f)

func _build_ladders() -> void:
	var a := LADDER_ANGLE
	var s := Terrain.ledge_s(sin(deg_to_rad(a)), cos(deg_to_rad(a)))
	var rho := Terrain.ledge_radius(s)
	var ledge := Terrain.ledge_height(s)
	var inner := rho - Terrain.LEDGE_HALF
	var outer := rho + Terrain.LEDGE_HALF
	var blend := Terrain.CRAG_BLEND
	var upper := Ladder.new(Terrain.at_angle(a, inner - blend - 0.5), Terrain.at_angle(a, inner + 0.4),
		_at(a, inner - blend, Terrain.CRAG_TOP + 0.05), _at(a, inner + 0.1, ledge))
	add_child(upper)
	KeeperNav.add_ladder(upper.top, upper.bottom, upper.takes(false), upper.takes(true))
	var lower := Ladder.new(Terrain.at_angle(a, outer - 0.4), Terrain.at_angle(a, outer + blend + 0.6),
		_at(a, outer - 0.05, ledge + 0.05), _at(a, outer + blend + 0.1, Terrain.PLATEAU_HEIGHT))
	add_child(lower)
	KeeperNav.add_ladder(lower.top, lower.bottom, lower.takes(false), lower.takes(true))

func _at(a_deg: float, r: float, y: float) -> Vector3:
	return Vector3(sin(deg_to_rad(a_deg)) * r, y, cos(deg_to_rad(a_deg)) * r)

func _build_scavenge() -> void:
	for s in SCAVENGE:
		_add_scavenge(s)
	for s in HOLM_SCAVENGE:
		var sp := ScavengePoint.new(String(s[3]), int(s[4]))
		sp.position = Terrain.holm_beach_point(int(s[0]), float(s[1]), float(s[2]))
		add_child(sp)

func _add_scavenge(s: Array) -> void:
	var sp := ScavengePoint.new(String(s[3]), int(s[4]))
	sp.position = Terrain.beach_point(int(s[0]), float(s[1]), float(s[2]))
	add_child(sp)

func _build_trap_slots() -> void:
	var spots: Array[Vector3] = []
	for i in Terrain.BEACHES.size():
		spots.append(Terrain.beach_point(i, TRAP_BEACH_T, 0.0))
	spots.append(Terrain.ledge_point(TRAP_LEDGE_S))
	spots.append(Terrain.at_angle(Terrain.LEDGE_START - Nav.ENTRY_BEFORE, Terrain.LEDGE_R0))
	for i in spots.size():
		var slot := TrapSlot.new()
		slot.index = i
		slot.position = spots[i]
		if i < Terrain.BEACHES.size():
			slot.path_dir = _flat_dir(Terrain.beach_point(i, TRAP_BEACH_T + 0.1, 0.0) - spots[i])
		add_child(slot)
	# The holm's own posts, open from the start.
	var e := Terrain.bridge_ends()
	var gate := Terrain.camp_gate()
	var holm_posts: Array = [
		[Terrain.holm_beach_point(0, HOLM_POST_BEACH_T), _flat_dir(Terrain.holm_beach_point(0, HOLM_POST_BEACH_T + 0.1) - Terrain.holm_beach_point(0, HOLM_POST_BEACH_T))],
		[Terrain.holm_beach_point(1, HOLM_POST_BEACH_T), _flat_dir(Terrain.holm_beach_point(1, HOLM_POST_BEACH_T + 0.1) - Terrain.holm_beach_point(1, HOLM_POST_BEACH_T))],
		[Vector3(gate.x - 2.2, 0.0, gate.y), Vector3.ZERO],
		[e[1] + _flat_dir(Vector3(gate.x, 0.0, gate.y) - e[1]) * 2.0, Vector3.ZERO],
	]
	for i in holm_posts.size():
		var slot := TrapSlot.new()
		slot.index = 10 + i
		slot.holm = true
		var at: Vector3 = holm_posts[i][0]
		slot.position = Vector3(at.x, Terrain.height_at(at.x, at.z), at.z)
		slot.path_dir = holm_posts[i][1]
		add_child(slot)

static func _flat_dir(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z).normalized()

# A tin of the internees' papers, at one of the spots about the camp nothing lies at yet.
func _place_notes() -> void:
	var lying := []
	for n in get_tree().get_nodes_in_group("interactable"):
		if n is ScavengePoint and n.kind == "notes" and not n.is_queued_for_deletion():
			lying.append(Vector2(n.global_position.x, n.global_position.z))
	if lying.size() >= NOTES_LYING:
		return
	var free := []
	for o in NOTE_SPOTS:
		var p: Vector2 = Terrain.CAMP_C + o
		var taken := false
		for q in lying:
			if p.distance_to(q) < 1.0:
				taken = true
		if not taken:
			free.append(p)
	if free.is_empty():
		return
	var at: Vector2 = free[(Run.notes_found * 3 + lying.size()) % free.size()]
	var sp := ScavengePoint.new("notes", 1)
	sp.once = true
	sp.position = Vector3(at.x, Terrain.height_at(at.x, at.y), at.y)
	add_child(sp)

func _on_lore(text: String) -> void:
	hud.page("A page of the internees' notes", text, LORE_TIME)

func _build_campfire() -> void:
	var fire := Campfire.new()
	fire.position = Terrain.at_angle(CAMPFIRE_AT[0], CAMPFIRE_AT[1])
	add_child(fire)

func _build_camera() -> void:
	camera = Camera3D.new()
	camera.fov = CAMERA_FOV
	add_child(camera)
	camera.position = CAMERA_POS
	camera.look_at(CAMERA_TARGET, Vector3.UP)
	camera.current = true

func _build_spawner() -> void:
	spawner = SpawnerScript.new()
	spawner.name = "Spawner"
	var pts: Array[Vector3] = []
	for i in Terrain.BEACHES.size():
		for side in [-1.0, 1.0]:
			pts.append(Terrain.beach_point(i, 0.0, side * LANDING_OFFSET))
	spawner.points = pts
	var hp: Array[Vector3] = []
	for i in Terrain.HOLM_BEACHES.size():
		for side in [-1.0, 1.0]:
			hp.append(Terrain.holm_beach_point(i, 0.0, side * LANDING_OFFSET * 0.6))
	spawner.holm_points = hp
	spawner.enemies_root = _enemies
	spawner.lighthouse = lighthouse
	add_child(spawner)
	spawner.wave_incoming.connect(_on_wave_incoming)
	spawner.group_warning.connect(_on_group_warning)
	spawner.holm_warning.connect(_on_holm_warning)
	lighthouse.lamp.smothered_changed.connect(_on_smothered)

# ---- cycle ----

## This place's fog.
func fog_here() -> FogBank:
	return atmosphere.fog if atmosphere != null else null

func _apply_lighting(p: int, duration: float) -> void:
	var cfg: Dictionary = _lighting[p].duplicate()
	if Run.active and (p == Cycle.Phase.DUSK or p == Cycle.Phase.NIGHT):
		var w: Dictionary = WEATHER_LIGHT[Weather.tonight()]
		cfg["amb_e"] = float(cfg["amb_e"]) * float(w["amb"])
		cfg["sun_e"] = float(cfg["sun_e"]) * float(w["sun"])
		cfg["fog"] = float(cfg["fog"]) * float(w["fog"])
		cfg["vfog"] = float(cfg["vfog"]) * float(w["fog"])
		if p == Cycle.Phase.NIGHT and w["bg"] != Color(0.0, 0.0, 0.0):
			cfg["bg"] = w["bg"]
		# A clear night is moonlit: silver light that throws real shadows. (The others have
		# some of it too, through the cloud: without it they were all one navy blue.)
		if p == Cycle.Phase.NIGHT and w.has("moon"):
			cfg["sun"] = w["moon"]
	# Everything out of doors: damp by day, soaked by night (Look.soak).
	var wet: float = [0.35, 0.7, 1.0, 0.8][p]
	var day: float = [1.0, 0.45, 0.0, 0.6][p]
	RenderingServer.global_shader_parameter_set("smoke_lit", [0.62, 0.48, 0.22, 0.52][p])
	var overcast := p == Cycle.Phase.NIGHT and Run.active and Weather.tonight() != Weather.Kind.CLEAR
	_apply_sky(p, duration, overcast)
	if _tween and _tween.is_valid():
		_tween.kill()
	var bg: Color = cfg["bg"]
	# (By day the cloud's gone before it's down to the horizon, so that's the haze's colour.)
	var under := bg
	if p == Cycle.Phase.NIGHT:
		under = (bg.srgb_to_linear() + (STORM_HAZE if overcast else NIGHT_HAZE)).linear_to_srgb()
	var targets := [
		[_sky_mat, "sky_top_color", bg.darkened(0.35)],
		[_sky_mat, "sky_horizon_color", bg],
		[_sky_mat, "ground_horizon_color", under],
		[_sky_mat, "ground_bottom_color", bg.darkened(0.7)],
		[_sky_mat, "sun_angle_max", 20.0 if p == Cycle.Phase.DAY else 8.0],
		[_env, "background_color", cfg["bg"]],
		[_env, "fog_light_color", cfg["bg"]],
		[_env, "ambient_light_color", cfg["amb"]],
		[_env, "ambient_light_energy", cfg["amb_e"]],
		# The sun's glint off the sea is hundreds of times brighter than white, and the glow
		# made a hole in the picture of it: by day only so much of it counts. (By night the
		# lamps and the fires want all of theirs.)
		[_env, "glow_hdr_luminance_cap", 1.8 if p == Cycle.Phase.DAY else (3.0 if p != Cycle.Phase.NIGHT else 12.0)],
		[_sun, "light_color", cfg["sun"]],
		[_sun, "light_energy", cfg["sun_e"]],
		[_env, "fog_density", cfg["fog"]],
	]
	if fog_here() != null:
		targets.append([fog_here(), "haze", cfg["vfog"]])
	if duration <= 0.0:
		for t in targets:
			t[0].set(t[1], t[2])
		Look.soak(wet)
		Look.daylight(day)
		return
	_tween = create_tween().set_parallel(true)
	_tween.tween_method(Look.soak, Look.soaked(), wet, duration)
	_tween.tween_method(Look.daylight, Look.day, day, duration)
	for t in targets:
		_tween.tween_property(t[0], t[1], t[2], duration)

func _on_phase_changed(p: int) -> void:
	_apply_lighting(p, LIGHT_TWEEN)
	if p == Cycle.Phase.DAWN:
		_warned_low = false
	if p == Cycle.Phase.DUSK:
		_tally = {}
		_rate_reset()
		if Run.active and Rescue.is_last_night() and not Net.is_client() and not Run.story:
			hud.warn("The last night. The relief boat comes at dawn: hold the light!")
		if Run.active and not Net.is_client():
			for k in players:
				if is_instance_valid(k) and not k.ai and Terrain.island_of(k.global_position.x, k.global_position.z) == 2:
					hud.warn("%s is still out on Gull Rock: row back before it's dark!" % k.keeper_name())
					break
	if p == Cycle.Phase.DAWN and Run.active and not Net.is_client():
		_wash_up_oil()
		_wash_up_shells()
		_researched = Research.finish() if camp.desk.usable() else ""
		_place_notes()
		_dawn_report()
		var damaged := 0
		for s in get_tree().get_nodes_in_group("structures"):
			if s is Structure and s.is_damaged():
				damaged += 1
		Run.lamp_fuel = lighthouse.lamp.fuel
		for k in players:
			if is_instance_valid(k):
				Run.hunger[k.idx] = k.hunger
				Run.warmth[k.idx] = k.warmth
		var held := Run.night
		Run.advance_night(damaged)
		# In the story nothing comes for them: the last night is the kraken's (StoryRock).
		if not Run.endless and held >= Rescue.night() and not Run.story:
			_begin_rescue()

# The keeper's log: what came, what stopped it, what it cost, and one thing to try next.
func _dawn_report() -> void:
	var t := _tally
	var g := func(k: String) -> int: return int(t.get(k, 0))
	var how: Array[String] = []
	if g.call("beam") > 0:
		how.append("%d burned" % g.call("beam"))
	if g.call("fall") > 0:
		how.append("%d over the edge" % g.call("fall"))
	if g.call("hook") > 0:
		how.append("%d to the boathook" % g.call("hook"))
	if g.call("trap") > 0:
		how.append("%d in traps" % g.call("trap"))
	if g.call("flare") > 0:
		how.append("%d to flares" % g.call("flare"))
	for k in [["shot", "shot"], ["arrow", "to arrows"], ["flame", "burned by the flamer"], ["bomb", "to petrol bombs"], ["poison", "poisoned"]]:
		if g.call(k[0]) > 0:
			how.append("%d %s" % [g.call(k[0]), k[1]])
	var lines: Array[String] = []
	lines.append("%d came ashore%s" % [g.call("ashore"), (" · " + " · ".join(how)) if not how.is_empty() else ""])
	var cost: Array[String] = []
	if g.call("reached") > 0:
		cost.append("%d reached the light" % g.call("reached"))
	if g.call("fence") > 0:
		cost.append("%d fence%s broken" % [g.call("fence"), "" if g.call("fence") == 1 else "s"])
	var hurt_home: Array[String] = []
	for s in get_tree().get_nodes_in_group("structures"):
		if s is Structure and Enemy.HOME_IDS.has(s.id) and s.is_damaged():
			hurt_home.append(s.id)
	if not hurt_home.is_empty():
		cost.append("%s damaged" % " and ".join(hurt_home))
	cost.append("lighthouse %d/%d" % [lighthouse.hp, lighthouse.max_hp])
	var camp_line := _camp_report()
	if camp_line != "":
		cost.append(camp_line)
	cost.append("fuel %d%%" % roundi(lighthouse.lamp.fuel))
	lines.append(" · ".join(cost))
	var tip := ""
	if lighthouse.lamp.fuel < 30.0:
		tip = "Fuel is low: gather bio on the beaches and refuel at the lighthouse door."
	elif g.call("reached") > 0:
		tip = "Meet climbers on the ledge: a blow aimed outward knocks them over the edge."
	elif g.call("smother") > 0:
		tip = "When something climbs the tower, burn it on the ledge, or throw your boathook up at it from the crag top. Then go and pick the hook up."
	elif camp.fallen():
		tip = "The camp has fallen. Mend the generator and the huts (driftwood and scrap) to get its light, warmth and food back."
	elif camp.wire_down() > 0:
		tip = "Mend the camp's wire with scrap before dark: whatever comes up the holm's beaches has to tear through it."
	elif g.call("fence") > 0:
		tip = "Mend broken fences with driftwood before dark."
	elif not hurt_home.is_empty():
		tip = "Take the hammer to the homestead: the cottage and shed take driftwood, the garden kelp too."
	elif _hurt_keeper() and Stock.get_amount("food") > 0:
		tip = "Eat at the cottage: a meal heals fully and toughens the keeper."
	elif Stock.get_amount("food") == 0 and Run.night <= 4:
		tip = "Dig kelp into the garden beds by day: potatoes by dawn, a meal at the cottage."
	elif g.call("beam") < g.call("ashore") / 2:
		tip = "The focused beam (Q) burns them on the beaches, long before they climb."
	if tip != "":
		lines.append("")
		lines.append(tip)
	if _oil_tonight:
		lines.append("An oil drum has washed up on the %s beach." % compass(_oil_at))
	if _shells_tonight:
		lines.append("A tin of shotgun cartridges has washed up on the %s beach." % compass(_shells_at))
	if _researched != "":
		lines.append("Worked out overnight at the camp: %s." % Research.title(_researched))
	# The relief boat: how long to hold out (Run.night is still the night just held).
	if story != null:
		lines.append_array(story.dawn_lines())
		var to_go := Rescue.night() - Run.night
		if to_go == 1:
			lines.append("Tomorrow night it comes.")
		elif to_go > 1:
			lines.append("It comes in %d nights." % to_go)
	elif not Run.endless:
		var left := Rescue.night() - Run.night
		if left == 1:
			lines.append("One more night: the relief boat comes the dawn after.")
		elif left > 1:
			lines.append("The relief boat is due in %d nights." % left)
	# How the night went, in one line with its stars (NightRating).
	lines.append(_rate_night())
	hud.report("Night %d held." % Run.night, lines)

# The camp's state for the dawn report: what's wrecked or hurt, or "" if it's all sound.
func _camp_report() -> String:
	if camp.fallen():
		return "the camp has fallen"
	var bad: Array[String] = []
	var wrecked: Array[String] = []
	for s in [camp.generator] + camp.buildings.values():
		if s.is_destroyed():
			wrecked.append(s.display_name())
		elif s.is_damaged():
			bad.append("%s %d%%" % [s.display_name(), roundi(s.health_ratio() * 100.0)])
	var out: Array[String] = []
	if not wrecked.is_empty():
		out.append("%s wrecked" % " and ".join(wrecked))
	out.append_array(bad)
	if camp.wire_down() > 0:
		out.append("%d run%s of wire down" % [camp.wire_down(), "" if camp.wire_down() == 1 else "s"])
	return "camp: " + ", ".join(out) if not out.is_empty() else ""

func _hurt_keeper() -> bool:
	for p in players:
		if is_instance_valid(p) and p.hp < p.max_hp * 0.6:
			return true
	return false

var _researched := ""
var _oil_tonight := false
var _oil_at := Vector3.ZERO

# After the second night and every third after, a drum of oil comes ashore.
func _wash_up_oil() -> void:
	_oil_tonight = Run.night >= OIL_FIRST and (Run.night - OIL_FIRST) % OIL_EVERY == 0
	if not _oil_tonight:
		return
	var beach := (Run.night / OIL_EVERY) % Terrain.BEACHES.size()
	var sp := ScavengePoint.new("oil", 1)
	sp.once = true
	sp.position = Terrain.beach_point(beach, 0.5, 0.8)
	_oil_at = sp.position
	add_child(sp)

# Every third dawn from the third, a tin of a few cartridges from some wreck: the
# shotgun's only ammunition besides the box in the shed.
const SHELLS_FIRST := 3
const SHELLS_EVERY := 3
const SHELLS_TIN := 3
var _shells_tonight := false
var _shells_at := Vector3.ZERO

func _wash_up_shells() -> void:
	_shells_tonight = Run.night >= SHELLS_FIRST and (Run.night - SHELLS_FIRST) % SHELLS_EVERY == 0
	if not _shells_tonight:
		return
	var beach := (Run.night / SHELLS_EVERY + 1) % Terrain.BEACHES.size()
	var sp := ScavengePoint.new("shells", SHELLS_TIN)
	sp.once = true
	sp.position = Terrain.beach_point(beach, 0.55, -0.9)
	_shells_at = sp.position
	add_child(sp)

## The coat chosen in Settings (Outfits.COATS), on the keepers people play here.
func _dress_keepers() -> void:
	for p in players:
		if is_instance_valid(p) and not p.ai and p.rig != null and not (Net.online() and p.idx != Net.my_slot):
			Outfits.wear_choice(p.rig, Players.MODELS[p.idx % Players.MODELS.size()])

# ---- the dawn rating (NightRating) ----

var _night_t := 0.0
var _lit_t := 0.0
var _downs := 0
var _was_down := {}
var _hp_dusk := 0
var _hp_low := 0

func _rate_reset() -> void:
	_night_t = 0.0
	_lit_t = 0.0
	_downs = 0
	_was_down = {}
	_hp_dusk = lighthouse.hp
	_hp_low = lighthouse.hp

# Through the night: how long the light burned, who went down, the tower's worst.
func _rate_step(delta: float) -> void:
	if not Run.active or Net.is_client() or Cycle.phase != Cycle.Phase.NIGHT:
		return
	_night_t += delta
	if lighthouse.lamp.state == Lamp.State.BURNING:
		_lit_t += delta
	_hp_low = mini(_hp_low, lighthouse.hp)
	for k in players:
		if not is_instance_valid(k):
			continue
		var down: bool = k.downed
		if down and not bool(_was_down.get(k.idx, false)):
			_downs += 1
		_was_down[k.idx] = down

## The night just held, measured for its rating.
func night_measures() -> Dictionary:
	var t := _tally
	return {
		"uptime": _lit_t / _night_t if _night_t > 0.0 else 1.0,
		"lost": (story._lost_tonight as Array).duplicate() if story != null else [],
		"downs": _downs,
		"reached": int(t.get("reached", 0)),
		"wrecked": int(t.get("fence", 0)) + int(t.get("home", 0)) + int(t.get("camp_lost", 0)),
		"hurt": float(maxi(0, _hp_dusk - _hp_low)) / float(maxi(1, lighthouse.max_hp)),
		"hard": Run.hard_light,
	}

# The night's line, and its stars into the run's total.
func _rate_night() -> String:
	var m := night_measures()
	if NightRating.stars(m) >= 3:
		Achievements.earn("NOTHING_TO_REPORT")
	Run.stars += NightRating.stars(m)
	Run.star_nights += 1
	return NightRating.line(m)

func _on_run_ended(_reason: String, _night: int) -> void:
	Cycle.stop()
	# The run's dawn ratings on the game-over card, under its tally.
	if Run.chapter == 1 and hud != null and hud.get("_over_tally") != null and NightRating.total_line() != "":
		hud._over_tally.text += "\n" + NightRating.total_line()
	for e in get_tree().get_nodes_in_group("enemies"):
		e.process_mode = Node.PROCESS_MODE_DISABLED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
