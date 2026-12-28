class_name FishingDay
extends "res://scenes/harbour/harbour.gd"
## An evening's fishing off the end of the pier at Kirkhaven, in the August before the
## harbour light was put on a clock. The town's behind you, Peter Main's mending nets on a
## fish box, the sun goes round and down, and there's nothing to do but fish.
##
## And then the gulls go, all at once, and the fog comes in, and something takes the line
## that isn't a fish. (It lets go when the light comes round. Peter could have told you.)

const SCENE := "res://scenes/fishing/fishing.tscn"
## How long the evening is, in seconds.
const LENGTH := 330.0
const STAND := HarbourMap.ROD_AT
const BOX := Vector2(1.55, 30.05)
const PETER := Vector2(2.75, 30.35)
## When the birds go (of the evening, 0 to 1); how long it then waits for a line in the
## water before it comes anyway.
const GONE := 0.86
const PATIENT := 34.0
## Out past the float, and how near they come.
const EYES := Vector2(25.0, 13.5)
## How far out over the water the light's shaft is drawn.
const SHAFT := 46.0

## Whose evening off it is: they take it in turns.
static var who := 1
## (Tests shorten it.)
static var length := LENGTH

## When the light is on: pitch and yaw of the sun, its colour and strength; the sky low
## down and high up; the light with no direction, and its strength; the two fogs; how
## much the far air glows.
const SKY := [
	[0.00, -36.0, -8.0, Color(1.0, 0.93, 0.80), 1.35, Color(0.60, 0.67, 0.72), Color(0.38, 0.46, 0.55), Color(0.62, 0.68, 0.76), 0.55, 0.0013, 0.0035],
	[0.40, -22.0, -26.0, Color(1.0, 0.87, 0.66), 1.45, Color(0.70, 0.69, 0.66), Color(0.36, 0.44, 0.55), Color(0.62, 0.65, 0.73), 0.52, 0.0014, 0.0040],
	[0.66, -10.0, -38.0, Color(1.0, 0.72, 0.46), 1.60, Color(0.80, 0.64, 0.50), Color(0.32, 0.38, 0.52), Color(0.58, 0.57, 0.66), 0.52, 0.0017, 0.0052],
	[0.80, -4.5, -45.0, Color(1.0, 0.55, 0.34), 1.25, Color(0.66, 0.43, 0.36), Color(0.22, 0.25, 0.40), Color(0.46, 0.48, 0.63), 0.52, 0.0024, 0.0080],
	[0.90, -4.0, -48.0, Color(0.78, 0.60, 0.70), 0.62, Color(0.26, 0.25, 0.33), Color(0.10, 0.13, 0.23), Color(0.38, 0.45, 0.63), 0.86, 0.0036, 0.0150],
	[1.00, -26.0, -70.0, Color(0.54, 0.69, 1.0), 0.55, Color(0.09, 0.13, 0.19), Color(0.03, 0.05, 0.10), Color(0.28, 0.39, 0.60), 1.05, 0.0050, 0.0180],
]

const PETER_SAYS := {
	"start": ["There's fish in it yet, if you're quiet.", "You again. There's room.", "Tide's right. That's about all you can ask of it."],
	"early": ["Let it take it. It's not a race."],
	"late": ["You were looking at the gulls."],
	"snap": ["When it wants to run, let it run.", "That's my good line, that."],
	"slack": ["It feels the slack before you do."],
	"seal": ["Seals. I've no sympathy. I've tried."],
	"back": ["That'll be back, and it'll be twice the size.", "Aye. Let it grow."],
	"boil": ["There. They're up. Get in among them."],
	"big": ["Would you look at the size of that.", "I've been on boats smaller than that."],
	"conger": ["Watch its mouth. I've a finger that never healed."],
	"skate": ["I'm not carrying that up the road."],
	"boot": ["What size is it?"],
	"late_on": ["Best of it now. It's the light going that brings them in."],
	"gone": ["That's the gulls away.", ],
	"one_more": ["One more, then, and we'll go in."],
	"no_fish": ["That's no fish."],
	"let_go": ["Let go of it. Let GO of it!"],
	"after": ["Come in off the edge, now. Come on."],
}

var fishing: Fishing
## "fishing"; "dusk" (the birds are away); "haul" (it has the line); "after"; "won" (the
## card's up).
var phase := "fishing"
## How much of the evening's gone, 0 to 1.
var clock := 0.0
## It has the line, or it looked and there was no line in: seconds since.
var haul_t := -1.0
var let_go_by := ""

var _body: Node3D
var _rig: CharacterRig
var _peter: Node3D
var _peter_rig: CharacterRig
var _lap: Node3D
var _peter_up := 0.0
var _peter_look := 0.0
var _peter_next := 0.0
var _said := {}
var _dusk_t := 0.0
var _fish_n := 0
var _sky_step := 0
var _lamp_t := 0.0
var _lit_n := 0
var _beam := 0.0
var _eyes: Array[MeshInstance3D] = []
var _eyes_at := Vector3.ZERO
var _eyes_open := 0.0
var _arm_mat: ShaderMaterial
var _arm_up := 0.0
var _foot_t := 0.0
var _after_t := 0.0
var _step := 0
var _time := 0.0

func in_play() -> bool:
	return phase != "won"

## Off to the pier.
static func start(tree: SceneTree) -> void:
	Run.chapter = 2
	Terrain.chapter = 2
	who = (who + 1) % Players.MODELS.size()
	tree.change_scene_to_file(SCENE)

func _ready() -> void:
	Run.chapter = 2
	Terrain.chapter = 2
	Run.active = false
	Run.prizes = Finds.prizes()
	HarbourMap.start_over()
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
	generator.running = false
	for lamp in lamps:
		lamp.on = false
	Weather.forced = Weather.Kind.CLEAR
	atmosphere = Atmosphere.new()
	atmosphere.env = _env
	atmosphere.sky_mat = _sky_mat
	atmosphere.sea_mat = _sea_mat
	add_child(atmosphere)
	atmosphere.fog.isles = HarbourMap.FOG_ISLES
	atmosphere.fog._push_isles()
	_apply_lighting(Cycle.Phase.DAY, 0.0)
	atmosphere.apply(Cycle.Phase.DAY, 0.0)
	_env.glow_intensity = 0.55
	wildlife = Wildlife.new()
	wildlife.hold = 1
	wildlife.boils = false
	add_child(wildlife)
	wildlife.settle()
	_build_ambience(true)
	_build_people()
	fishing = Fishing.new()
	add_child(fishing)
	var b := Vector3(BOX.x, Terrain.height_at(BOX.x, BOX.y), BOX.y)
	fishing.begin(_body, _rig, PI, b)
	fishing.wildlife = wildlife
	fishing.angler.lost.connect(_on_lost)
	fishing.angler.landed.connect(_on_landed)
	fishing.angler.returned.connect(func(_w: Dictionary) -> void: _says("back"))
	var pause := PauseScript.new()
	pause.fast_game = self
	add_child(pause)
	Audio.start_ambience()
	Audio.loop("waves", true, -15.0)
	Audio.music("harbour_day", 5.0)
	_light_day()
	get_tree().create_timer(2.6, false).timeout.connect(func() -> void:
		if is_inside_tree() and phase == "fishing":
			_says("start"))
	Loading.done(self)

func _build_rod() -> void:
	pass

## What may yet come of an evening, for when the place is gone through (Rehearsal).
func rehearsal(r: Rehearsal) -> Array[Callable]:
	var sea := _body.global_position + Vector3(0.0, 0.0, 9.0)
	sea.y = Terrain.SEA_LEVEL
	r.after = fishing.angler._undress
	return [
		func() -> void:
			FX.ripple(r.stage, sea)
			FX.ambient_plunge(r.stage, sea)
			FX.plunge(r.stage, sea),
		func() -> void:
			var b := Boil.new()
			r.stage.add_child(b)
			b.up(sea, 1.0),
		func() -> void:
			for id: String in FishData.ORDER:
				if FishData.is_fish(id):
					fishing.angler._wear(id)
					break,
		func() -> void:
			var had := get_child_count()
			_open_eyes()
			for n in get_children().slice(had):
				n.reparent(r.stage)
			_eyes.clear(),
	]

func _build_people() -> void:
	_body = Node3D.new()
	_body.name = "Keeper"
	add_child(_body)
	_body.global_position = Vector3(STAND.x, Terrain.height_at(STAND.x, STAND.y), STAND.y)
	_body.rotation.y = PI
	var model: String = Players.MODELS[who % Players.MODELS.size()]
	_rig = CharacterRig.create(model)
	if _rig != null:
		_rig.scale = Vector3.ONE * Player.MODEL_SCALE
		Outfits.wear_choice(_rig, model)
		_body.add_child(_rig)
	# Peter Main, on a fish box with his back half to the sea.
	_peter = Node3D.new()
	_peter.name = "Peter"
	add_child(_peter)
	_peter.global_position = Vector3(PETER.x, Terrain.height_at(PETER.x, PETER.y), PETER.y)
	_peter.rotation.y = PI * 0.5 + 0.35
	var seat := HarbourProps.fish_boxes(2, 11)
	_peter.add_child(seat)
	seat.position = Vector3(0.0, 0.0, 0.12)
	_peter_rig = Outfits.person("main")
	if _peter_rig != null:
		_peter_rig.scale = Vector3.ONE * Player.MODEL_SCALE
		_peter.add_child(_peter_rig)
		Outfits.dress(_peter_rig, "main")
		_peter_rig.empty = true
	# The net he's at: a heap of it on the stones, and a fold over his knees.
	var net := HarbourProps.net_heap(21)
	_peter.add_child(net)
	net.scale = Vector3(0.66, 0.40, 0.55)
	net.position = Vector3(0.05, 0.0, -0.82)
	_lap = HarbourProps.net_heap(34)
	_peter.add_child(_lap)
	_lap.scale = Vector3(0.27, 0.22, 0.30)
	_lap.position = Vector3(0.0, 0.46, -0.30)

func _unhandled_input(_event: InputEvent) -> void:
	pass

# (PauseScript asks these of whatever game it's put in.)
func picking() -> bool:
	return false

func to_title() -> void:
	get_tree().paused = false
	fishing.grab_mouse(false)
	Weather.forced = -1
	Run.chapter = 1
	Terrain.chapter = 1
	get_tree().change_scene_to_file(MAIN_SCENE)

func again() -> void:
	start(get_tree())

# ---- the evening ----

func _process(delta: float) -> void:
	_time += delta
	_bob += delta
	for i in _boats.size():
		var b: Node3D = _boats[i]
		b.position.y = SeaWaves.y(b.position) - 0.25
		b.rotation.z = sin(_bob * 0.7 + float(i) * 2.3) * 0.03 + SeaWaves.height(b.position.x + 1.0, b.position.z) * 0.12
	_light_day()
	fishing.hud.clock = clock

func _physics_process(delta: float) -> void:
	_sit_peter(delta)
	match phase:
		"fishing":
			clock = minf(GONE, clock + delta / length)
			_hour()
			if clock >= GONE:
				_birds_go()
		"dusk":
			_dusk_t += delta
			clock = minf(0.95, clock + delta / length)
			_wait_for_it()
		"haul":
			clock = minf(1.0, clock + delta * 0.012)
			_haul(delta)
		"after":
			clock = minf(1.0, clock + delta * 0.012)
			_after(delta)
	fishing.angler.late = smoothstep(0.35, 0.9, clock)

# What happens as it gets later: the sky's clouds colour, the town puts its lamps on.
func _hour() -> void:
	if _sky_step == 0 and clock > 0.46:
		_sky_step = 1
		_apply_sky(Cycle.Phase.DUSK, length * 0.18, false)
	if _sky_step == 1 and clock > 0.62:
		_sky_step = 2
		_says("late_on")
	if clock > 0.76:
		generator.fuel = Generator.FUEL_MAX
		generator.running = true
		_lamp_t -= get_physics_process_delta_time()
		if _lamp_t <= 0.0 and _lit_n < lamps.size():
			_lamp_t = 0.9
			lamps[_lit_n].on = true
			_lit_n += 1

func _light_day() -> void:
	var i := 0
	while i < SKY.size() - 2 and float(SKY[i + 1][0]) <= clock:
		i += 1
	var a: Array = SKY[i]
	var b: Array = SKY[i + 1]
	var k := smoothstep(0.0, 1.0, clampf((clock - float(a[0])) / (float(b[0]) - float(a[0])), 0.0, 1.0))
	_sun.rotation_degrees = Vector3(lerpf(a[1], b[1], k), lerpf(a[2], b[2], k), 0.0)
	_sun.light_color = (a[3] as Color).lerp(b[3], k)
	_sun.light_energy = lerpf(a[4], b[4], k)
	# (It's in our eyes the whole evening: not much of it off the water, or it burns a hole
	# in the picture.)
	_sun.light_specular = 0.16
	_sun.light_volumetric_fog_energy = 0.45
	_env.glow_hdr_luminance_cap = lerpf(1.5, 10.0, smoothstep(0.88, 0.97, clock))
	_sky_mat.sun_angle_max = lerpf(7.0, 2.2, smoothstep(0.3, 0.7, clock))
	_sky_mat.sun_curve = 0.30
	var low: Color = (a[5] as Color).lerp(b[5], k)
	_sky_mat.sky_horizon_color = low
	_sky_mat.sky_top_color = (a[6] as Color).lerp(b[6], k)
	_sky_mat.ground_horizon_color = low.darkened(0.2)
	_sky_mat.ground_bottom_color = low.darkened(0.7)
	_env.background_color = low
	_env.fog_light_color = low
	_env.ambient_light_color = (a[7] as Color).lerp(b[7], k)
	_env.ambient_light_energy = lerpf(a[8], b[8], k)
	_env.fog_density = lerpf(a[9], b[9], k)
	_env.volumetric_fog_density = lerpf(a[10], b[10], k)
	_env.volumetric_fog_emission = low * 0.14

func _birds_go() -> void:
	phase = "dusk"
	_dusk_t = 0.0
	wildlife.hold = 0
	fishing.angler.dead = true
	Audio.ambient_sfx("gull_alarm", _body.global_position + Vector3(-6.0, 6.0, 10.0), 4.0, 0.1)
	Audio.ambient_sfx("wings", _body.global_position + Vector3(4.0, 4.0, 3.0), 2.0, 0.1)
	Audio.music("", 6.0)
	atmosphere.apply(Cycle.Phase.DUSK, 11.0)
	_apply_sky(Cycle.Phase.NIGHT, 40.0, false)
	Audio.sfx("fog_roll", Vector3.INF, -8.0, 0.0)

func _wait_for_it() -> void:
	var a := fishing.angler
	if _dusk_t > 2.6:
		_says("gone")
	if a.busy():
		_dusk_t = minf(_dusk_t, 12.0)
		return
	if _dusk_t > 11.0 and a.state != Angler.WAIT and not _said.has("no_fish"):
		_says("one_more")
	if a.state == Angler.WAIT and _dusk_t > 9.0 and a._st > 3.4:
		_take_it(true)
	elif _dusk_t > PATIENT:
		_take_it(false)

func _take_it(line: bool) -> void:
	phase = "haul"
	fishing.hud.quiet = true
	haul_t = 0.0
	_step = 0
	if line:
		fishing.angler.haul()
	Audio.sfx("sting_deep", Vector3.INF, 0.0, 0.0)

func _haul(delta: float) -> void:
	haul_t += delta
	var a := fishing.angler
	var at := a.stand()
	var out := lerpf(EYES.x, EYES.y, smoothstep(3.0, 9.0, haul_t))
	_eyes_at = at + a._dir(a._brg * 0.4) * out
	_eyes_at.y = Terrain.SEA_LEVEL
	if _step == 0 and haul_t > 1.5:
		_step = 1
		_says("no_fish")
		_peter_up = maxf(_peter_up, 0.01)
	elif _step == 1 and haul_t > 3.0:
		_step = 2
		_open_eyes()
		Audio.sfx("heartbeat", Vector3.INF, 2.0, 0.0)
		Audio.sfx("kraken_rise", _eyes_at, -5.0, 0.0)
		Feel.shake(0.3)
	elif _step == 2 and haul_t > 4.3:
		_step = 3
		_says("let_go")
		fishing.hud.order = "%s to cut the line" % ("B" if HordeInput.on_pad(0) else "Right click") if a.state == Angler.HAUL else ""
	elif _step == 3 and haul_t > 5.6:
		# Somebody's lit the lamp. It starts over the town, and comes round.
		_step = 4
		_beam = PI + 2.3
		var lamp := lighthouse.lamp
		lamp.fuel = Lamp.FUEL_MAX
		lamp.showcase = true
		lamp.operator = self
		lamp.yaw = _beam
		lamp.set_tilt(-23.0)
		lamp.mode = Lamp.Mode.FOCUSED
		lamp._apply_mode()
		lamp._set_state(Lamp.State.BURNING)
		# Seen from under it: a long thin shaft, right out over the water.
		lamp._light.spot_angle = 12.0
		lamp._light.spot_range = 85.0
		lamp._light.spot_attenuation = 0.35
		lamp._light.light_volumetric_fog_energy = 4.0
		Look.beam_shape(lamp._cone, 0.05, SHAFT * tan(deg_to_rad(6.5)), SHAFT)
		lamp._cone.position = Vector3(0.0, 0.0, -SHAFT * 0.5)
		Audio.sfx("lamp_on", lighthouse.global_position + Vector3(0.0, 8.0, 0.0), 6.0, 0.0)
	if _step >= 4:
		_beam -= delta * lerpf(0.36, 1.05, smoothstep(0.25, 0.9, absf(angle_difference(_beam, _yaw_to(_eyes_at)))))
		if _step == 4 and absf(angle_difference(_beam, _yaw_to(_eyes_at))) < 0.16:
			_step = 5
			_blinded()
	if _eyes_open < 1.0 and _step >= 2 and _step < 5:
		_eyes_open = move_toward(_eyes_open, 1.0, delta * 1.1)
	_arm_up = move_toward(_arm_up, 1.0 if _step >= 2 and _step < 5 else 0.0, delta * 0.34)
	_draw_it()

func _yaw_to(p: Vector3) -> float:
	var d := p - lighthouse.global_position
	return atan2(-d.x, -d.z)

# (Lamp asks this of whoever has its handle.)
func aim_yaw() -> float:
	return _beam

func _blinded() -> void:
	var a := fishing.angler
	let_go_by = "light"
	if a.state == Angler.HAUL:
		a.let_go("light")
	elif a.hauled() > 0.0:
		let_go_by = "cut"
	else:
		let_go_by = "none"
	fishing.hud.order = ""
	Audio.sfx("kraken_blind", _eyes_at, -2.0, 0.0)
	Audio.sfx("wave_crash", _eyes_at, 2.0, 0.0)
	Feel.shake(0.7)
	Feel.rumble(0.6, 1.0, 0.7)
	for i in 5:
		var p := _eyes_at + Vector3(randf_range(-4.0, 4.0), 0.0, randf_range(-2.5, 2.5))
		FX.plunge(self, p)
	phase = "after"
	_after_t = 0.0

func _after(delta: float) -> void:
	_after_t += delta
	_beam -= delta * 0.36
	_eyes_open = move_toward(_eyes_open, 0.0, delta * 3.2)
	_arm_up = move_toward(_arm_up, 0.0, delta * 0.8)
	_draw_it()
	if _after_t > 2.4 and _step == 5:
		_step = 6
		fishing.hud.tell("It let go when the light came round." if let_go_by != "cut" else "It was still looking at you when the light came round.", 5.0)
	elif _after_t > 5.4 and _step == 6:
		_step = 7
		_says("after")
		Audio.music("title", 6.0)
	elif _after_t > 8.6 and _step == 7:
		_step = 8
		_finish()

func _finish() -> void:
	phase = "won"
	clock = 1.0
	Achievements.earn("NO_FISH")
	fishing.still = true
	fishing.grab_mouse(false)
	var f := fishing
	var best_yet := FishData.record_day(f.weight)
	var lines: Array = []
	if f.caught.is_empty():
		lines.append(["Not a fish, and nobody you could tell about it.", 20, FishingHud.PALE])
	else:
		lines.append(["%d fish,  %s" % [f.caught.size(), FishData.weight_text(f.weight)], 25, FishingHud.PALE])
		var h := f.heaviest()
		lines.append(["The best of them:  %s,  %s" % [String(FishData.ALL[h["id"]]["name"]).to_lower(), FishData.weight_text(float(h["kg"]))], 18, FishingHud.PALE])
		if best_yet:
			lines.append(["Your best evening yet", 18, FishingHud.GOOD])
		else:
			lines.append(["Your best evening is %s" % FishData.weight_text(FishData.best_day()), 17, FishingHud.DIM])
	lines.append(["%d of %d kinds landed.  They're all in the logbook." % [FishData.kinds(), FishData.ORDER.size()], 17, FishingHud.DIM])
	lines.append(["Peter Main walked up the pier with you, and left his nets where they were.", 17, FishingHud.DIM])
	f.hud.end_card("August, 1987", lines, [["Another evening", again], ["Back to the title", to_title]])

# ---- what has the line ----

func _open_eyes() -> void:
	if not _eyes.is_empty():
		return
	for i in 2:
		var q := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(6.6, 6.6)
		q.mesh = pm
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/eyes_below.gdshader")
		m.render_priority = 6
		m.set_shader_parameter("seed", float(i) * 13.0)
		m.set_shader_parameter("open", 0.0)
		q.material_override = m
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(q)
		_eyes.append(q)
	_arm_mat = ShaderMaterial.new()
	_arm_mat.shader = load("res://shaders/sea_arm.gdshader")
	_arm_mat.set_shader_parameter("thick", 0.78)
	_arm_mat.set_shader_parameter("tip", 0.06)
	_arm_mat.set_shader_parameter("glow_color", SeaArm.GLOW)
	_arm_mat.set_shader_parameter("glow", 0.5)
	var arm := MeshInstance3D.new()
	arm.mesh = SeaArm._arm_mesh()
	arm.material_override = _arm_mat
	arm.custom_aabb = AABB(Vector3(-40.0, -12.0, -40.0), Vector3(80.0, 40.0, 80.0))
	arm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arm.layers = Enemy.LAYER
	add_child(arm)

func _draw_it() -> void:
	if _eyes.is_empty():
		return
	var out := (_eyes_at - _body.global_position) * Vector3(1.0, 0.0, 1.0)
	var across := out.normalized().cross(Vector3.UP)
	for i in _eyes.size():
		var p := _eyes_at + across * (3.9 if i == 0 else -3.9) + across * 0.5 * sin(_time * 0.6)
		_eyes[i].global_position = Vector3(p.x, Terrain.SEA_LEVEL + 0.62, p.z)
		var m := _eyes[i].material_override as ShaderMaterial
		m.set_shader_parameter("open", _eyes_open)
		m.set_shader_parameter("seen", _eyes_open)
	# One arm, up out of the water to their left, and leaning in over the pier: part way
	# across the view, so that its hook shows.
	var k := smoothstep(0.0, 1.0, _arm_up)
	var foot := _eyes_at - across * 7.5 - out.normalized() * 1.5
	var s := _time * 0.8
	var sink := (1.0 - k) * -9.5
	var toward := (_body.global_position - foot) * Vector3(1.0, 0.0, 1.0)
	var lean := (toward.normalized() * 0.55 + across * 0.85).normalized()
	var pts := [foot + Vector3(0.0, -4.0 + sink, 0.0), foot + Vector3(0.0, 6.2 + sink, 0.0) - lean * 1.6,
		foot + lean * (2.4 + 0.6 * sin(s)) + Vector3(0.0, 8.2 + sink, 0.0), foot + lean * (5.4 + 0.8 * sin(s + 0.6)) + Vector3(0.0, 4.4 + 0.5 * cos(s) + sink, 0.0)]
	for j in 4:
		_arm_mat.set_shader_parameter("p%d" % j, pts[j])
	_arm_mat.set_shader_parameter("toward", lean)
	# The sea working round the foot of it.
	if k > 0.15 and _time > _foot_t:
		_foot_t = _time + 0.55
		FX.ripple(self, Vector3(foot.x, Terrain.SEA_LEVEL, foot.z), 1.5)

# ---- Peter Main ----

func _says(key: String) -> void:
	if not PETER_SAYS.has(key) or fishing == null:
		return
	var lines: Array = PETER_SAYS[key]
	var n := int(_said.get(key, 0))
	if n >= lines.size() and key != "seal":
		return
	# (He isn't much of a talker.)
	var must: bool = key in ["gone", "one_more", "no_fish", "let_go", "after", "start"]
	if not must and (_time < _peter_next or phase != "fishing"):
		return
	_said[key] = n + 1
	_peter_next = _time + 9.0
	_peter_look = 4.0
	fishing.hud.speak("Peter Main", String(lines[(n + (who if key == "start" else 0)) % lines.size()]), Outfits.label_colour("main"))
	Audio.murmur(true, 1.0, _peter.global_position + Vector3(0.0, 1.2, 0.0))

func _on_lost(why: String) -> void:
	_says(why)

func _on_landed(what: Dictionary) -> void:
	_peter_look = 5.0
	var id := String(what["id"])
	if FishData.is_fish(id):
		_fish_n += 1
		if _fish_n >= 10:
			Achievements.earn("FISH_SUPPER")
	if PETER_SAYS.has(id):
		_says(id)
	elif float(what["kg"]) > 5.0:
		_says("big")

func _sit_peter(delta: float) -> void:
	if fishing.boiling():
		_says("boil")
	if _peter_rig == null:
		return
	if _peter_up > 0.0:
		_peter_up = minf(1.0, _peter_up + delta * 1.4)
	var k := 1.0 - smoothstep(0.0, 1.0, _peter_up)
	_peter_look = maxf(0.0, _peter_look - delta)
	var r := _peter_rig
	r.locomote(0.0)
	r.position = Vector3(0.0, -0.36 * k, 0.12 * k - 0.35 * (1.0 - k))
	for s: String in ["L", "R"]:
		r.layer("thigh." + s, Vector3(-1.42, 0.0, (0.14 if s == "L" else -0.14)) * k)
		r.layer("shin." + s, Vector3(1.38, 0.0, 0.0) * k)
	r.layer("spine", Vector3(0.22, 0.0, 0.0) * k)
	var b := _peter.global_transform
	var keeper := _body.global_position + Vector3(0.0, 1.4, 0.0)
	var net := b * Vector3(0.0, 0.60, -0.36)
	_lap.position = Vector3(0.0, 0.46 * k, -0.30 - 0.30 * (1.0 - k))
	var gaze := keeper if _peter_look > 0.0 else net
	if phase in ["haul", "after"]:
		gaze = _eyes_at if haul_t > 2.0 else keeper
		_peter.rotation.y = lerp_angle(_peter.rotation.y, PI + 0.25, 1.0 - exp(-delta * 2.5))
	r.look_at_point(gaze, 0.85)
	if k > 0.05:
		# The needle goes in, through, and up.
		var c := _time * 2.1
		var pull := maxf(0.0, sin(c))
		var right := b.basis.x
		var fwd := -b.basis.z
		r.hold("L", net + b.basis * Vector3(-0.09, 0.10, 0.06), (fwd + right * 0.5).normalized(), Vector3.DOWN, Vector3.DOWN - right * 0.6, 0.9, k)
		r.hold("R", net + b.basis * Vector3(0.07 + 0.10 * pull, 0.11 + 0.17 * pull, 0.04 + 0.08 * pull), (fwd - right * 0.4).normalized(), Vector3.DOWN - right * 0.3, Vector3.DOWN + right * 0.6, 1.3, k)
	else:
		r.reach_free()
