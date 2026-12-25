class_name Weather
extends Node3D
## The storm. One level, `storm` (0 calm to 1 full gale), drives everything: the
## global "storm" shader value (grass leaning and thrashing, the sea heaving, rain in
## the lamp beam), driving rain, rain streaks on the screen, gusts, breakers on the
## cliffs, the rain and wind sounds, and lightning. It builds at dusk and peaks at
## night. Lightning flashes out at sea, now and then strikes the lighthouse's own rod,
## and in some flashes the sea all round the island is full of pale drowned figures
## standing in the swell, gone when the light goes.
##
## Each night's weather is rolled at dusk: a clear moonlit night, squalls, or a storm.
## The first night is always clear, and the angrier the sea, the likelier a storm.

enum Kind { CLEAR, SQUALL, STORM }
const KIND_NAMES := ["Clear", "Squalls", "Storm"]
# Storm level per phase (day, dusk, night, dawn) for each kind of night.
const KIND_LEVELS := [
	[0.12, 0.06, 0.08, 0.15],
	[0.12, 0.35, 0.6, 0.3],
	[0.12, 0.6, 0.9, 0.35],
]
const SQUALL_CHANCE := 0.35
const STORM_CHANCE := 0.2
const STORM_PER_ANGER := 0.04
const STORM_CHANCE_MAX := 0.6
const RAMP := 12.0
const RAIN_AMOUNT := 5000
const RAIN_BOX := Vector3(34.0, 1.0, 30.0)
const RAIN_HEIGHT := 26.0
const RAIN_FROM := 0.35
const WATCHER_BODIES := ["drowned", "drowned_b", "drowned_c"]
# How many of each.
const WATCHERS := 22
const WATCHER_CHANCE := 0.4
const ROD_CHANCE := 0.16

var storm := 0.0
## The wind over the island right now (m/s, horizontal): a breeze on a calm night, a
## gale in a storm, gusting. Smoke and anything else that drifts reads it.
static var wind_now := Vector3(0.7, 0.0, 0.18)
## How stormy it is right now, 0 to 1 (the gulls and the rowing boat read it).
static var storm_now := 0.0
const WIND_DIR := Vector3(0.96, 0.0, 0.26)
var vignette: ShaderMaterial
var _wind_t := 0.0
var _target := 0.0
var _rain: GPUParticles3D
var _rain_pm: ParticleProcessMaterial
var _flash_layer: CanvasLayer
var _flash: ColorRect
var _lightning: DirectionalLight3D
var _watchers: Node3D
var _still: Array[StillBody] = []
var _still_t := 0.0
var _bodies: Array[String] = []
var _strike_t := 20.0
var _gust_t := 6.0
var _gust := 0.0
var _crash_t := 2.0
var _audio_t := 0.0

func _ready() -> void:
	_build_rain()
	_build_flash()
	_build_lightning()
	_apply_storm()

## Tonight's weather. Rolled once per night from the run's weather seed, so a
## reloaded save gets the same night. Off the title screen it is always a storm.
## Set to a Kind to have that weather whatever the night (the fast game: always clear).
static var forced := -1

static func tonight() -> int:
	if forced >= 0:
		return forced
	if not Run.active:
		return Kind.STORM
	if Run.weather_for != Run.night:
		Run.weather_for = Run.night
		Run.weather_kind = roll(Run.weather_seed, Run.night, Anger.value)
	return Run.weather_kind

static func roll(seed_value: int, night: int, anger: int) -> int:
	if night <= 1:
		return Kind.CLEAR
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, night])
	var r := rng.randf()
	var storm_p := clampf(STORM_CHANCE + STORM_PER_ANGER * float(anger), STORM_CHANCE, STORM_CHANCE_MAX)
	if r < storm_p:
		return Kind.STORM
	if r < storm_p + SQUALL_CHANCE:
		return Kind.SQUALL
	return Kind.CLEAR

static func tonight_name() -> String:
	return KIND_NAMES[tonight()]

## Ease the storm toward the level for a phase and tonight's weather.
func apply(p: int, duration: float = RAMP) -> void:
	_target = KIND_LEVELS[tonight()][p]
	if duration <= 0.0:
		storm = _target
		_apply_storm()
	if p == Cycle.Phase.NIGHT:
		_strike_t = randf_range(4.0, 9.0)

# ---- building ----

func _build_rain() -> void:
	_rain_pm = ParticleProcessMaterial.new()
	_rain_pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_rain_pm.emission_box_extents = RAIN_BOX
	_rain_pm.direction = Vector3(0.22, -1.0, 0.06).normalized()
	_rain_pm.spread = 2.0
	_rain_pm.initial_velocity_min = 24.0
	_rain_pm.initial_velocity_max = 30.0
	_rain_pm.gravity = Vector3(0.0, -12.0, 0.0)
	_rain_pm.particle_flag_align_y = true
	var drop := BoxMesh.new()
	drop.size = Vector3(0.022, 0.75, 0.022)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.72, 0.78, 0.88, 0.32)
	# (A drop right by the lens is a bar across the picture.)
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = 3.0
	mat.distance_fade_max_distance = 11.0
	drop.material = mat
	_rain = GPUParticles3D.new()
	_rain.name = "Rain"
	_rain.process_material = _rain_pm
	_rain.draw_pass_1 = drop
	_rain.amount = RAIN_AMOUNT
	_rain.lifetime = 1.3
	_rain.preprocess = 1.3
	_rain.local_coords = false
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain.visibility_aabb = AABB(Vector3(-40, -40, -40), Vector3(80, 80, 80))
	_rain.position = Vector3(0.0, RAIN_HEIGHT, 2.0)
	_rain.amount_ratio = 0.0
	add_child(_rain)

func _build_flash() -> void:
	_flash_layer = CanvasLayer.new()
	_flash_layer.layer = 6
	add_child(_flash_layer)
	_flash = ColorRect.new()
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(0.8, 0.86, 1.0, 0.0)
	_flash_layer.add_child(_flash)

func _build_lightning() -> void:
	_lightning = DirectionalLight3D.new()
	_lightning.light_cull_mask = 0xFFFFFFFF & ~HiddenRoom.LAYER
	_lightning.light_color = Color(0.75, 0.82, 1.0)
	_lightning.light_energy = 0.0
	_lightning.rotation_degrees = Vector3(-35.0, -140.0, 0.0)
	_lightning.shadow_enabled = true
	_lightning.visible = false
	add_child(_lightning)

# The drowned, standing in the sea round the island: pale, hunched, eyes lit.
# Only shown while lightning is in the sky.
# Those standing in the sea: the drowned themselves, each held still in a pose of its own.
# (Got ready the first time it looks like storm, and a bit at a time, so nothing waits on
# it: the models fetched on another thread, then one begun every so often, each bent into
# its pose on another thread too.)
func _ready_watchers(delta: float) -> void:
	_still_t -= delta
	if _still_t > 0.0:
		return
	_still_t = 0.35
	if _bodies.is_empty():
		for m: String in WATCHER_BODIES:
			_bodies.append(StillBody.path(m))
			ResourceLoader.load_threaded_request(_bodies[-1])
		return
	if _still.size() < _bodies.size():
		var path := _bodies[_still.size()]
		if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_LOADED:
			_still.append(StillBody.begin(WATCHER_BODIES[_still.size()], ResourceLoader.load_threaded_get(path), "idle", 0.35 + 0.6 * float(_still.size())))
		return
	for b in _still:
		if not b.done():
			return
	_watchers = Node3D.new()
	_watchers.visible = false
	add_child(_watchers)
	var eye := SphereMesh.new()
	eye.radius = 0.034
	eye.height = 0.068
	eye.radial_segments = 6
	eye.rings = 3
	var glow := Look.eye_mat(Color(0.8, 1.0, 0.4), 8.0)
	for b in _still:
		var crowd := _multimesh(b.take(), null)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for k in ["eye.L", "eye.R"]:
			if b.marks.has(k):
				st.append_from(eye, 0, Transform3D(Basis(), b.marks[k]))
		crowd.add_child(_multimesh(st.commit(), glow))
		_watchers.add_child(crowd)
	_still.clear()

func _exit_tree() -> void:
	for b in _still:
		b.finish()
	_still.clear()

func _multimesh(mesh: Mesh, mat: Material) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = WATCHERS
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi

func _place_watchers() -> void:
	var town := Terrain.chapter == 2
	for crowd: MultiMeshInstance3D in _watchers.get_children():
		for i in WATCHERS:
			var p := Vector3.ZERO
			for tries in 10:
				if town:
					p = Vector3(randf_range(-34.0, 42.0), 0.0, randf_range(15.0, 48.0))
				else:
					p = Vector3(0.0, 0.0, randf_range(18.5, 32.0)).rotated(Vector3.UP, randf() * TAU)
				# (Not on land, nor in the boats tied up along the pier.)
				if Terrain.height_at(p.x, p.z) < Terrain.SEA_LEVEL - 0.7 and not (town and absf(p.x) < 9.0 and p.z < 34.0):
					break
			# Every one of them facing the light, or the town.
			var from := p - Vector3(p.x * 0.4 if town else 0.0, 0.0, 0.0)
			var big := randf_range(1.3, 1.7)
			p.y = Terrain.SEA_LEVEL + SeaWaves.height(p.x, p.z) - big * randf_range(0.42, 0.85)
			var xf := Transform3D(Basis(Vector3.UP, atan2(from.x, from.z) + randf_range(-0.12, 0.12)).scaled(Vector3.ONE * big), p)
			crowd.multimesh.set_instance_transform(i, xf)
			(crowd.get_child(0) as MultiMeshInstance3D).multimesh.set_instance_transform(i, xf)

# ---- running ----

func _process(delta: float) -> void:
	storm = move_toward(storm, _target, delta / RAMP)
	storm_now = storm
	# (Between strikes it isn't there at all: at no strength it would still have the whole
	# place's shadows drawn for it every frame, and take half the sun's shadow map.)
	_lightning.visible = _lightning.light_energy > 0.001
	_gust = maxf(0.0, _gust - delta * 0.6)
	# The wind never quite settles: it freshens and eases over half a minute or so, and
	# veers and backs a few tens of degrees either side of its quarter over minutes.
	_wind_t += delta
	SeaWaves.tick(delta, clampf(storm + _gust * 0.35, 0.0, 1.2))
	var veer := sin(_wind_t * 0.031) * 0.38 + sin(_wind_t * 0.0127 + 1.3) * 0.22
	var breathe := 1.0 + 0.35 * sin(_wind_t * 0.23) * (0.6 + 0.4 * sin(_wind_t * 0.071 + 0.5))
	wind_now = WIND_DIR.rotated(Vector3.UP, veer) * ((0.7 + storm * 5.0) * breathe + _gust * 3.5)
	_apply_storm()
	if _watchers == null and maxf(storm, _target) > 0.3 and DisplayServer.get_name() != "headless":
		_ready_watchers(delta)
	if storm < 0.05:
		return
	_breakers(delta)
	_gusts(delta)
	_lightning_tick(delta)

func _apply_storm() -> void:
	RenderingServer.global_shader_parameter_set("storm", clampf(storm + _gust * 0.35, 0.0, 1.2))
	var rain := smoothstep(RAIN_FROM, 1.0, storm)
	if _rain:
		_rain.amount_ratio = rain
		_rain.emitting = rain > 0.01
		_rain_pm.direction = Vector3(0.22 + _gust * 0.5, -1.0, 0.06).normalized()
	if vignette:
		vignette.set_shader_parameter("rain", 0.0 if Audio.underground else rain)
	_audio_t -= get_process_delta_time()
	if _audio_t <= 0.0:
		_audio_t = 0.25
		Audio.loop_volume("rain", lerpf(-60.0, -8.0, rain))
		Audio.loop_volume("wind", lerpf(Audio.WIND_CALM, Audio.WIND_STORM, clampf(storm + _gust * 0.4, 0.0, 1.0)))

# Waves breaking on the cliffs and running up the beaches: at places picked all round the
# shore, each in its own time with the surf that's drawn there (SeaWaves.surf_phase), and
# as big as that wave was.
const BREAKS := 26
var _breaks: Array = []

func _pick_breaks() -> void:
	for i in BREAKS:
		var p := Vector3.ZERO
		var out := Vector3.ZERO
		if Terrain.chapter == 2:
			# Kirkhaven: along the quay's wall, the pier's sides and its head.
			var k := i % 3
			if k == 0:
				p = Vector3(randf_range(HarbourMap.WEST, HarbourMap.STRAND_X), 0.0, HarbourMap.QUAY_Z + 0.75)
				out = Vector3.BACK
			elif k == 1:
				p = Vector3(randf_range(-1.0, 1.0) * HarbourMap.PIER_HEAD_HALF, 0.0, HarbourMap.PIER_END + 0.45)
				out = Vector3.BACK
			else:
				var s := 1.0 if i % 2 == 0 else -1.0
				p = Vector3(s * (HarbourMap.PIER_HEAD_HALF + 0.45), 0.0, randf_range(HarbourMap.PIER_HEAD_FROM + 1.0, HarbourMap.PIER_END - 0.5))
				out = Vector3(s, 0.0, 0.0)
		else:
			var a := (float(i) + randf()) / float(BREAKS) * TAU
			var c := Vector2.ZERO if i % 3 != 2 else Terrain.HOLM_C
			out = Vector3(sin(a), 0.0, cos(a))
			# In from the open sea to the first of the shore.
			var r := 34.0
			while r > 8.0 and SeaWaves.shore_dist(c + Vector2(out.x, out.z) * r) > 0.35:
				r -= 0.25
			p = Vector3(c.x + out.x * r, 0.0, c.y + out.z * r)
		p.y = Terrain.SEA_LEVEL
		# Where the rock stands up out of the sea it's thrown up it; on a beach it only runs.
		var in_ := p - out * 1.1
		var steep := Terrain.chapter == 2 or Terrain.height_at(in_.x, in_.z) > Terrain.SEA_LEVEL + 0.55
		_breaks.append([p, out, steep, SeaWaves.surf_age(SeaWaves.surf_phase(Vector2(p.x, p.z), 0.0))])

func _breakers(delta: float) -> void:
	if _breaks.is_empty():
		_pick_breaks()
	for b: Array in _breaks:
		var at: Vector3 = b[0]
		var ph := SeaWaves.surf_phase(Vector2(at.x, at.z), 0.0)
		var age := SeaWaves.surf_age(ph)
		var broke := age < float(b[3]) - 0.5
		b[3] = age
		if not broke or not bool(b[2]):
			continue
		var big := SeaWaves.surf_size(ph) * SeaWaves.shelter_at(Vector2(at.x, at.z))
		if big * (0.75 + storm) < 0.62:
			continue
		if storm < 0.3:
			FX.sea_spray(get_parent(), at)
		else:
			FX.breaker(get_parent(), at, big * (0.45 + storm * 1.15), b[1])
	_crash_t -= delta
	if _crash_t <= 0.0 and storm > 0.4:
		_crash_t = randf_range(1.5, 3.5)
		var a2 := randf() * TAU
		Audio.ambient_sfx("wave_crash", Vector3(sin(a2) * 17.0, 0.0, cos(a2) * 17.0), -8.0 + storm * 4.0, 0.15)

func _gusts(delta: float) -> void:
	_gust_t -= delta
	if _gust_t <= 0.0 and storm > 0.3:
		_gust_t = randf_range(5.0, 12.0) * lerpf(1.5, 0.8, storm)
		_gust = 1.0
		Audio.sfx("gust", Vector3.INF, -10.0 + storm * 6.0, 0.15)

func _lightning_tick(delta: float) -> void:
	if storm < 0.45:
		return
	_strike_t -= delta
	if _strike_t <= 0.0:
		_strike_t = randf_range(5.0, 12.0) * lerpf(2.2, 1.0, storm)
		strike()

## A lightning strike: a bolt out at sea (or onto the lighthouse's rod), a flash,
## and thunder a moment later. Sometimes the flash shows what's standing in the sea.
func strike(on_rod: bool = false, show_watchers: bool = false) -> void:
	var close := on_rod or randf() < ROD_CHANCE
	var from: Vector3
	var to: Vector3
	if close:
		var lh := get_tree().get_first_node_in_group("lighthouse") as Node3D
		var top := (lh.global_position if lh else Vector3(0.0, Terrain.CRAG_TOP, 0.0)) + Vector3(0.0, 10.1, 0.0)
		to = top
		from = top + Vector3(randf_range(-6.0, 6.0), 30.0, randf_range(-8.0, -2.0))
	else:
		var a := deg_to_rad(randf_range(110.0, 250.0))
		var d := randf_range(30.0, 46.0)
		to = Vector3(sin(a) * d, Terrain.SEA_LEVEL, cos(a) * d)
		from = to + Vector3(randf_range(-8.0, 8.0), 40.0, randf_range(-6.0, 6.0))
	_bolt(from, to)
	if close:
		FX.sparks(get_parent(), to)
	_lightning.look_at_from_position(from, to, Vector3.UP)
	Feel.shake(0.3 if close else 0.1)
	var tw := create_tween()
	# Reduced flashing (Settings): one slower, softer swell of light, not a stutter.
	var calm := Settings.calm_lights
	if calm:
		tw.tween_property(_lightning, "light_energy", 1.2, 0.25)
		tw.tween_property(_lightning, "light_energy", 0.0, 0.6)
	else:
		tw.tween_property(_lightning, "light_energy", 3.0, 0.03)
		tw.tween_property(_lightning, "light_energy", 0.3, 0.07)
		tw.tween_property(_lightning, "light_energy", 2.4, 0.04)
		tw.tween_property(_lightning, "light_energy", 0.0, 0.4)
	# The cloud's lit from inside: the whole sky goes up with it, and everything wet.
	var sky: Environment = get_parent().get("env")
	if sky != null:
		var st := create_tween()
		if calm:
			st.tween_property(sky, "background_energy_multiplier", 2.4, 0.25)
			st.tween_property(sky, "background_energy_multiplier", 1.0, 0.6)
		else:
			st.tween_property(sky, "background_energy_multiplier", 9.0, 0.03)
			st.tween_property(sky, "background_energy_multiplier", 1.8, 0.07)
			st.tween_property(sky, "background_energy_multiplier", 6.5, 0.04)
			st.tween_property(sky, "background_energy_multiplier", 1.0, 0.5)
	# And a little of it in the eye, whatever's looked at.
	var ft := create_tween()
	if calm:
		ft.tween_property(_flash, "color:a", 0.03, 0.25)
		ft.tween_property(_flash, "color:a", 0.0, 0.6)
	else:
		ft.tween_property(_flash, "color:a", 0.16 if close else 0.05, 0.03)
		ft.tween_property(_flash, "color:a", 0.02, 0.07)
		ft.tween_property(_flash, "color:a", 0.11 if close else 0.03, 0.04)
		ft.tween_property(_flash, "color:a", 0.0, 0.45)
	if _watchers != null and (show_watchers or (not close and randf() < WATCHER_CHANCE)):
		_place_watchers()
		_watchers.visible = true
		var wt := create_tween()
		wt.tween_interval(0.5)
		wt.tween_callback(_watchers.hide)
	var delay := 0.15 if close else randf_range(0.8, 2.2)
	get_tree().create_timer(delay).timeout.connect(func() -> void: Audio.sfx("thunder", Vector3.INF, 2.0 if close else -3.0, 0.12))

## The light of a flash, for a scene that times its own (KrakenCine): `k` from 0 to 1, falling
## on `on` from `from`. Let go of it at 0.
func flash_on(k: float, from: Vector3, on: Vector3) -> void:
	_lightning.look_at_from_position(from, on, Vector3.UP)
	_lightning.light_energy = 3.0 * k
	var sky: Environment = get_parent().get("env")
	if sky != null:
		sky.background_energy_multiplier = 1.0 + 8.0 * k

# A jagged bolt from the cloud to the strike point, with a fork, gone in a blink.
func _bolt(from: Vector3, to: Vector3) -> void:
	var holder := Node3D.new()
	add_child(holder)
	var mat := Look.eye_mat(Color(0.8, 0.88, 1.0), 14.0)
	var pts := _jagged(from, to, 11, 2.2)
	_bolt_segments(holder, pts, mat, 0.14)
	var fork_from := pts[4]
	var fork_to := fork_from.lerp(to, 0.6) + Vector3(randf_range(-7.0, 7.0), 0.0, randf_range(-5.0, 5.0))
	_bolt_segments(holder, _jagged(fork_from, fork_to, 5, 1.4), mat, 0.07)
	var tw := create_tween()
	tw.tween_interval(0.12)
	tw.tween_callback(func() -> void: holder.visible = false)
	tw.tween_interval(0.05)
	tw.tween_callback(func() -> void: holder.visible = true)
	tw.tween_interval(0.1)
	tw.tween_callback(holder.queue_free)

func _jagged(from: Vector3, to: Vector3, n: int, wobble: float) -> Array[Vector3]:
	var pts: Array[Vector3] = [from]
	for i in range(1, n):
		var k := float(i) / float(n)
		pts.append(from.lerp(to, k) + Vector3(randf_range(-wobble, wobble), 0.0, randf_range(-wobble, wobble)))
	pts.append(to)
	return pts

func _bolt_segments(holder: Node3D, pts: Array[Vector3], mat: Material, width: float) -> void:
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var seg := MeshInstance3D.new()
		var m := BoxMesh.new()
		m.size = Vector3(width, width, a.distance_to(b))
		seg.mesh = m
		seg.material_override = mat
		seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(seg)
		seg.look_at_from_position((a + b) * 0.5, b, Vector3.UP if absf((b - a).normalized().y) < 0.99 else Vector3.RIGHT)
