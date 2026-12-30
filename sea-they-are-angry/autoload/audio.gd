extends Node
## Sound for the whole game. Every effect and ambience is synthesised in code, so the game
## has sound with no audio files: once for a build, which has them with it (Baked), and in
## the project itself at the first start (then cached in user://).
## Drop a real recording at res://audio/<key>.ogg and it is used instead.
##
## Audio.sfx("swing", position)   one-shot; positional when a position is given
## Audio.loop("wind", true, -12)  start or stop an ambient loop

const RATE := 16000
const CACHE_DIR := "user://audio_cache_v6"
const POOL_3D := 28
const POOL_2D := 8

var _streams := {}
var _pool3d: Array[AudioStreamPlayer3D] = []
var _pool2d: Array[AudioStreamPlayer] = []
var _loops := {}
var _next3d := 0
var _next2d := 0
var _rng := RandomNumberGenerator.new()

# key: [synth function, loops?]
const SOUNDS := {
	"revolver": ["_s_revolver", false],
	"sten": ["_s_sten", false],
	"harpoon": ["_s_harpoon", false],
	"pickup": ["_s_pickup", false],
	"level_up": ["_s_level_up", false],
	"place": ["_s_place", false],
	"wave_horn": ["_s_wave_horn", false],
	"shriek": ["_s_shriek", false],
	"light_hum": ["_s_light_hum", true],
	"step": ["_s_step", false],
	"swing": ["_s_swing", false],
	"hit": ["_s_hit", false],
	"thunk": ["_s_thunk", false],
	"burst": ["_s_burst", false],
	"splash": ["_s_splash", false],
	"sea_boil": ["_s_sea_boil", true],
	"groan": ["_s_groan", false],
	"sizzle": ["_s_sizzle", false],
	"crackle": ["_s_crackle", false],
	"burn_hiss": ["_s_burn_hiss", false],
	"pop": ["_s_pop", false],
	"gather": ["_s_gather", false],
	"repair": ["_s_repair", false],
	"refuel": ["_s_refuel", false],
	"ignite": ["_s_ignite", false],
	"gutter": ["_s_gutter", false],
	"dark": ["_s_dark", false],
	"foghorn": ["_s_foghorn", false],
	"foghorn_short": ["_s_foghorn_short", false],
	"night_sting": ["_s_night_sting", false],
	"hurt": ["_s_hurt", false],
	"ui_move": ["_s_ui_move", false],
	"ui_accept": ["_s_ui_accept", false],
	"bell": ["_s_bell", false],
	"creak": ["_s_creak", false],
	"whisper": ["_s_whisper", false],
	"thunder": ["_s_thunder", false],
	"hammer": ["_s_hammer", false],
	"boards_break": ["_s_boards_break", false],
	"drum_clang": ["_s_drum_clang", false],
	"squid_click": ["_s_squid_click", false],
	"squid_squeal": ["_s_squid_squeal", false],
	"squid_ink": ["_s_squid_ink", false],
	"crab_scuttle": ["_s_crab_scuttle", false],
	"crab_windup": ["_s_crab_windup", false],
	"crab_slam": ["_s_crab_slam", false],
	"eel_announce": ["_s_eel_announce", false],
	"eel_surge": ["_s_eel_surge", false],
	"eel_coil": ["_s_eel_coil", false],
	"eel_hiss": ["_s_eel_hiss", false],
	"wind": ["_s_wind", true],
	"waves": ["_s_waves", true],
	"drone": ["_s_drone", true],
	"rain": ["_s_rain", true],
	"gust": ["_s_gust", false],
	"wave_crash": ["_s_wave_crash", false],
	"flare_shot": ["_s_flare_shot", false],
	"trap_snap": ["_s_trap_snap", false],
	"post_snap": ["_s_post_snap", false],
	"generator": ["_s_generator", true],
	"searchlight": ["_s_searchlight", false],
	"camp_bell": ["_s_camp_bell", false],
	"ship_bell": ["_s_ship_bell", false],
	"shotgun": ["_s_shotgun", false],
	"bow": ["_s_bow", false],
	"arrow_hit": ["_s_arrow_hit", false],
	"flamer": ["_s_flamer", true],
	"glass": ["_s_glass", false],
	"gull_call": ["_s_gull_call", false],
	"gull_laugh": ["_s_gull_laugh", false],
	"gull_alarm": ["_s_gull_alarm", false],
	"oar": ["_s_oar", false],
	"turbine": ["_s_turbine", true],
	"knock": ["_s_knock", false],
	"radio": ["_s_radio", false],
	"radio_voice": ["_s_radio_voice", false],
	"fog_roll": ["_s_fog_roll", false],
	"kirk_bell": ["_s_kirk_bell", false],
	"lamp_on": ["_s_lamp_on", false],
	"lamp_off": ["_s_lamp_off", false],
	"door_rattle": ["_s_door_rattle", false],
	"heartbeat": ["_s_heartbeat", false],
	"kraken_rise": ["_s_kraken_rise", false],
	"kraken_roar": ["_s_kraken_roar", false],
	"kraken_slam": ["_s_kraken_slam", false],
	"kraken_blind": ["_s_kraken_blind", false],
	"kraken_sever": ["_s_kraken_sever", false],
	"kraken_die": ["_s_kraken_die", false],
	"page_turn": ["_s_page_turn", false],
	"pencil": ["_s_pencil", false],
	"boat_horn": ["_s_boat_horn", false],
	"murmur_low1": ["_s_murmur_low1", false],
	"murmur_high1": ["_s_murmur_high1", false],
	"murmur_low2": ["_s_murmur_low2", false],
	"murmur_high2": ["_s_murmur_high2", false],
	"murmur_low3": ["_s_murmur_low3", false],
	"murmur_high3": ["_s_murmur_high3", false],
	"murmur_low4": ["_s_murmur_low4", false],
	"murmur_high4": ["_s_murmur_high4", false],
	"scream": ["_s_scream", false],
	# The cut scenes (scenes/ui/story_pages.gd, horde_intro.gd, horde_end.gd).
	"clock_tick": ["_s_clock_tick", true],
	"type_key": ["_s_type_key", false],
	"sting_deep": ["_s_sting_deep", false],
	"sting_rise": ["_s_sting_rise", false],
	"door_slam": ["_s_door_slam", false],
	"tally": ["_s_tally", false],
	# What lives here (scenes/world/wildlife.gd) and the place itself (ambience.gd).
	"gannet": ["_s_gannet", false],
	"puffin": ["_s_puffin", false],
	"seal": ["_s_seal", false],
	"porpoise_blow": ["_s_porpoise_blow", false],
	"whale_blow": ["_s_whale_blow", false],
	"fish_jump": ["_s_fish_jump", false],
	"wings": ["_s_wings", false],
	"curlew": ["_s_curlew", false],
	"oystercatcher": ["_s_oystercatcher", false],
	"lap": ["_s_lap", true],
	"halyard": ["_s_halyard", false],
	"rope_creak": ["_s_rope_creak", false],
	"far_moan": ["_s_far_moan", false],
	# Fishing (scenes/fishing/).
	"cast": ["_s_cast", false],
	"reel": ["_s_reel", false],
	"drag": ["_s_drag", false],
	"plop": ["_s_plop", false],
	"line_snap": ["_s_line_snap", false],
	"fish_flap": ["_s_fish_flap", false],
	# Finds (scenes/finds/): one taken, one close by, a set of six complete.
	"find": ["_s_find", false],
	# An achievement: the same bell-metal, two notes of it, and quiet.
	"earned": ["_s_earned", false],
	"find_near": ["_s_find_near", false],
	"find_set": ["_s_find_set", false],
	# Under the ground (HiddenRoom): a hinge nobody's oiled, and water finding its way in.
	"door_creak": ["_s_door_creak", false],
	"drip": ["_s_drip", false],
	"chant": ["_s_chant", true],
	# The video recorder, when the picture's off a tape (scenes/ui/tape_sound.gd).
	"tape_hiss": ["_s_tape_hiss", true],
	"tape_buzz": ["_s_tape_buzz", true],
	"tape_in": ["_s_tape_in", false],
	"tape_key": ["_s_tape_key", false],
}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 7
	_ensure_buses()
	_build_all()
	for i in POOL_3D:
		var p := AudioStreamPlayer3D.new()
		p.bus = "SFX"
		p.unit_size = 22.0
		p.max_distance = 90.0
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(p)
		_pool3d.append(p)
	for i in POOL_2D:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_pool2d.append(p)
	Cycle.phase_changed.connect(_on_phase)
	Events.lamp_state_changed.connect(_on_lamp_state)
	Events.run_ended.connect(_on_run_ended)

func _ensure_buses() -> void:
	# (All of it goes out by way of "Tape", which does nothing to it unless there's one in:
	# scenes/ui/tape_sound.gd. A bus can only send to one that's before it.)
	for bus in ["Tape", "Music", "SFX", "Ambience"]:
		if AudioServer.get_bus_index(bus) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, bus)
			AudioServer.set_bus_send(i, "Master" if bus == "Tape" else "Tape")
			if bus == "Ambience":
				_add_underground.call_deferred()
	# The score and a loud night together must not clip: a limiter on everything.
	var master := AudioServer.get_bus_index("Master")
	for i in AudioServer.get_bus_effect_count(master):
		if AudioServer.get_bus_effect(master, i) is AudioEffectHardLimiter:
			return
	var lim := AudioEffectHardLimiter.new()
	lim.ceiling_db = -0.5
	AudioServer.add_bus_effect(master, lim)

# ---- playback ----

## Made on each machine and not sent, but near at hand: not the weather's.
const CLOSE_BY := ["drip", "find", "find_near", "find_set", "earned", "tape_key"]

## In a place under the ground (HiddenRoom): the sea and the wind come through the rock,
## and what's done in there rings.
var underground := false:
	set(v):
		if v == underground:
			return
		underground = v
		for bus: String in ["Ambience", "SFX"]:
			var b := AudioServer.get_bus_index(bus)
			for i in AudioServer.get_bus_effect_count(b):
				var e := AudioServer.get_bus_effect(b, i)
				if e.resource_name == "underground":
					AudioServer.set_bus_effect_enabled(b, i, v)

func _add_underground() -> void:
	var low := AudioEffectLowPassFilter.new()
	low.cutoff_hz = 380.0
	var down := AudioEffectAmplify.new()
	down.volume_db = -8.0
	var ring := AudioEffectReverb.new()
	ring.room_size = 0.42
	ring.damping = 0.55
	ring.wet = 0.24
	ring.dry = 0.95
	ring.hipass = 0.1
	for pair: Array in [["Ambience", low], ["Ambience", down], ["SFX", ring]]:
		var b := AudioServer.get_bus_index(pair[0])
		var e: AudioEffect = pair[1]
		e.resource_name = "underground"
		AudioServer.add_bus_effect(b, e)
		AudioServer.set_bus_effect_enabled(b, AudioServer.get_bus_effect_count(b) - 1, false)

## The sea and the weather's own sounds: every machine makes its own, so they aren't
## sent over the network.
func ambient_sfx(key: String, at: Vector3 = Vector3.INF, volume_db: float = 0.0, pitch_jitter: float = 0.08) -> void:
	_ambient = true
	sfx(key, at, volume_db, pitch_jitter)
	_ambient = false

## A scrap of someone's voice with no words in it, for a conversation (TalkStrip).
func murmur(low: bool, pitch: float, at: Vector3) -> void:
	var key := "murmur_%s%d" % ["low" if low else "high", 1 + _rng.randi() % 4]
	_ambient = true
	_murmur_pitch = pitch
	sfx(key, at, -7.0, 0.05)
	_murmur_pitch = 1.0
	_ambient = false

var _murmur_pitch := 1.0
var _ambient := false
## The place's own sounds whoever sends them: on the "Sea, weather, wildlife" slider.
const OF_THE_PLACE := ["gust", "thunder", "fog_roll"]

## Nothing's to be heard, or sent to the others: a place is being gone through before it's
## opened (Rehearsal).
var hush := false

func sfx(key: String, at: Vector3 = Vector3.INF, volume_db: float = 0.0, pitch_jitter: float = 0.08) -> void:
	if hush:
		return
	# On a LAN client, the game's sounds come from the host (Net.sfx_gate).
	if not _ambient and not Net.sfx_gate(key, at, volume_db, pitch_jitter):
		return
	var stream: AudioStream = _streams.get(key)
	if stream == null:
		return
	var pitch := (1.0 + _rng.randf_range(-pitch_jitter, pitch_jitter)) * _murmur_pitch
	var bus := "Ambience" if (_ambient and not key.begins_with("murmur") and not CLOSE_BY.has(key)) or OF_THE_PLACE.has(key) else "SFX"
	if at == Vector3.INF or not is_inside_tree():
		var p := _pool2d[_next2d]
		_next2d = (_next2d + 1) % POOL_2D
		p.stream = stream
		p.bus = bus
		p.volume_db = volume_db
		p.pitch_scale = pitch
		p.play()
		return
	var p3 := _pool3d[_next3d]
	_next3d = (_next3d + 1) % POOL_3D
	p3.stream = stream
	p3.bus = bus
	p3.volume_db = volume_db
	p3.pitch_scale = pitch
	p3.global_position = at
	p3.play()

## A sound's stream, for something that plays it on its own player (a looping engine).
func stream(key: String) -> AudioStream:
	return _streams.get(key)

func loop(key: String, on: bool, volume_db: float = -10.0, fade: float = 2.0) -> void:
	var stream: AudioStream = _streams.get(key)
	if stream == null:
		return
	var p: AudioStreamPlayer = _loops.get(key)
	if p == null:
		p = AudioStreamPlayer.new()
		# (The chant is in the room with whoever hears it: it rings, it isn't muffled.)
		p.bus = "Music" if key == "drone" else ("SFX" if key == "chant" else "Ambience")
		p.stream = stream
		p.volume_db = -60.0
		add_child(p)
		_loops[key] = p
	var tw := create_tween()
	if on:
		if not p.playing:
			p.volume_db = -60.0
			p.play()
		tw.tween_property(p, "volume_db", volume_db, fade)
	else:
		tw.tween_property(p, "volume_db", -60.0, fade)
		tw.tween_callback(p.stop)

## Every loop that's going, let die away.
func quiet(fade: float = 2.0) -> void:
	for key: String in _loops:
		loop(key, false, -60.0, fade)

## The sea and the wind in fair weather: a bed under the score, not over it.
const WAVES := -14.0
const WIND_CALM := -19.0
const WIND_STORM := -6.0

func start_ambience() -> void:
	loop("wind", true, WIND_CALM, 3.0)
	loop("waves", true, WAVES, 3.0)
	loop("rain", true, -60.0, 0.1)

## How far the wind and the sea are turned down (dB, 0 or less): the hush when the fog
## comes (scenes/world/ambience.gd).
var ambient_duck := 0.0:
	set(v):
		if is_equal_approx(v, ambient_duck):
			return
		ambient_duck = v
		var p: AudioStreamPlayer = _loops.get("waves")
		if p != null and p.playing:
			p.volume_db = WAVES + v

## Set a running loop's volume straight away (the weather drives rain and wind this way).
func loop_volume(key: String, volume_db: float) -> void:
	var p: AudioStreamPlayer = _loops.get(key)
	if p != null and p.playing:
		p.volume_db = volume_db + (ambient_duck if key == "wind" else 0.0)

# ---- reactions to the game ----

func _on_phase(p: int) -> void:
	match p:
		Cycle.Phase.DUSK:
			# Two long blasts: fog is coming in. The day's music ebbs away under them.
			horn([3.0, 3.0], -3.0)
			if Run.active:
				music("", 8.0)
		Cycle.Phase.NIGHT:
			sfx("night_sting", Vector3.INF, -6.0, 0.0)
			if Run.active:
				music("finale" if Rescue.is_last_night() else ("harbour_night" if Run.chapter == 2 else "night"), 4.0)
		Cycle.Phase.DAWN, Cycle.Phase.DAY:
			if Run.active and _music_key != "chapter_end" and _music_key != "ending":
				music("harbour_day" if Run.chapter == 2 else "day", 8.0)

func _on_lamp_state(s: int) -> void:
	match s:
		Lamp.State.BURNING:
			sfx("ignite", Vector3.INF, -6.0, 0.02)
		Lamp.State.GUTTERING:
			sfx("gutter", Vector3.INF, -4.0, 0.02)
		Lamp.State.DARK:
			sfx("dark", Vector3.INF, -2.0, 0.0)

func _on_run_ended(_reason: String, _night: int) -> void:
	loop("drone", false, -14.0, 3.0)
	# Only a lost light ends a run this way (the chapter's end has its own music, main.gd).
	music("game_over", 1.0)

# ---- building the sounds ----

## Every sound that's made and not recorded, by name: sixteen bits a step.
func made_sounds() -> Dictionary:
	DirAccess.make_dir_recursive_absolute(CACHE_DIR)
	var out := {}
	for key in SOUNDS:
		if ResourceLoader.exists("res://audio/%s.ogg" % key):
			continue
		var cache := "%s/%s.pcm" % [CACHE_DIR, key]
		if FileAccess.file_exists(cache):
			out[key] = FileAccess.get_file_as_bytes(cache)
			continue
		out[key] = _to_pcm(call(SOUNDS[key][0]))
		var f := FileAccess.open(cache, FileAccess.WRITE)
		if f:
			f.store_buffer(out[key])
	return out

func _build_all() -> void:
	var made: Dictionary = Baked.take("sounds", made_sounds)
	for key in SOUNDS:
		var file := "res://audio/%s.ogg" % key
		if ResourceLoader.exists(file):
			# A recording in place of the made sound (docs/SOUND_CREDITS.md).
			var rec = load(file)
			if rec is AudioStreamOggVorbis:
				(rec as AudioStreamOggVorbis).loop = bool(SOUNDS[key][1])
			_streams[key] = rec
			continue
		var data: PackedByteArray = made[key]
		var wav := AudioStreamWAV.new()
		wav.format = AudioStreamWAV.FORMAT_16_BITS
		wav.mix_rate = RATE
		wav.stereo = false
		wav.data = data
		if SOUNDS[key][1]:
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = data.size() / 2
		_streams[key] = wav

func _to_pcm(buf: PackedFloat32Array) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(buf.size() * 2)
	for i in buf.size():
		out.encode_s16(i * 2, int(clampf(buf[i], -1.0, 1.0) * 32000.0))
	return out

func _n(seconds: float) -> int:
	return int(seconds * RATE)

func _noise(n: int, seed_value: int) -> PackedFloat32Array:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	var b := PackedFloat32Array()
	b.resize(n)
	for i in n:
		b[i] = r.randf_range(-1.0, 1.0)
	return b

# One-pole low-pass; cutoff in Hz.
func _lowpass(b: PackedFloat32Array, cutoff: float) -> PackedFloat32Array:
	var a := 1.0 - exp(-TAU * cutoff / RATE)
	var y := 0.0
	for i in b.size():
		y += a * (b[i] - y)
		b[i] = y
	return b

func _highpass(b: PackedFloat32Array, cutoff: float) -> PackedFloat32Array:
	var a := 1.0 - exp(-TAU * cutoff / RATE)
	var y := 0.0
	for i in b.size():
		y += a * (b[i] - y)
		b[i] = b[i] - y
	return b

func _gain(b: PackedFloat32Array, g: float) -> PackedFloat32Array:
	for i in b.size():
		b[i] *= g
	return b

# Attack/decay envelope.
func _env(b: PackedFloat32Array, attack: float, decay_rate: float) -> PackedFloat32Array:
	var na := maxf(1.0, attack * RATE)
	for i in b.size():
		var t := float(i)
		var e := minf(1.0, t / na) * exp(-maxf(0.0, t - na) / RATE * decay_rate)
		b[i] *= e
	return b

func _tone(n: int, f0: float, f1: float, shape: int = 0) -> PackedFloat32Array:
	# shape 0 sine, 1 soft saw, 2 square-ish
	var b := PackedFloat32Array()
	b.resize(n)
	var ph := 0.0
	for i in n:
		var f := lerpf(f0, f1, float(i) / float(n))
		ph += TAU * f / RATE
		var v := sin(ph)
		if shape == 1:
			v = sin(ph) * 0.6 + sin(ph * 2.0) * 0.25 + sin(ph * 3.0) * 0.12 + sin(ph * 4.0) * 0.06
		elif shape == 2:
			v = clampf(sin(ph) * 3.0, -1.0, 1.0) * 0.7
		b[i] = v
	return b

func _mix(a: PackedFloat32Array, b: PackedFloat32Array, gb: float = 1.0, offset: int = 0) -> PackedFloat32Array:
	for i in b.size():
		var j := i + offset
		if j >= a.size():
			break
		a[j] += b[i] * gb
	return a

# Crossfade the tail into the head so the buffer loops without a click.
func _seamless(b: PackedFloat32Array, fade_s: float) -> PackedFloat32Array:
	var f := _n(fade_s)
	var n := b.size() - f
	var out := b.slice(0, n)
	for i in f:
		var k := float(i) / float(f)
		out[i] = b[i] * k + b[n + i] * (1.0 - k)
	return out

# ---- the sounds ----

func _s_step() -> PackedFloat32Array:
	var b := _lowpass(_noise(_n(0.1), 11), 900.0)
	return _gain(_env(b, 0.004, 45.0), 1.6)

func _s_swing() -> PackedFloat32Array:
	var n := _n(0.32)
	var b := _noise(n, 12)
	# Band sweep: a whoosh that rises then falls.
	var y := 0.0
	for i in n:
		var t := float(i) / float(n)
		var cut := 300.0 + 2200.0 * sin(t * PI)
		var a := 1.0 - exp(-TAU * cut / RATE)
		y += a * (b[i] - y)
		b[i] = y * sin(t * PI) * 1.4
	return _highpass(b, 150.0)

func _s_hit() -> PackedFloat32Array:
	var b := _env(_tone(_n(0.22), 120.0, 55.0), 0.002, 22.0)
	var click := _env(_lowpass(_noise(_n(0.05), 13), 2500.0), 0.001, 80.0)
	return _gain(_mix(b, click, 0.8), 0.9)

# A blow landing in flesh, played under "hit": a short, meaty thump (a low knock that
# drops in pitch, a dull body of muffled noise, a soft wet slap on top).
func _s_thunk() -> PackedFloat32Array:
	var n := _n(0.2)
	var knock := _env(_tone(n, 95.0, 42.0), 0.0015, 26.0)
	var body := _env(_lowpass(_noise(n, 17), 380.0), 0.001, 30.0)
	_mix(knock, _gain(body, 2.2), 1.0)
	var slap := _env(_highpass(_lowpass(_noise(_n(0.04), 18), 1800.0), 300.0), 0.0005, 110.0)
	_mix(knock, slap, 0.5)
	return _gain(knock, 0.85)

func _s_burst() -> PackedFloat32Array:
	var n := _n(0.8)
	var b := _env(_lowpass(_noise(n, 14), 700.0), 0.01, 6.0)
	_gain(b, 2.2)
	var thump := _env(_tone(n, 90.0, 35.0), 0.005, 9.0)
	_mix(b, thump, 0.9)
	# Wet gurgle: amplitude wobble.
	for i in n:
		b[i] *= 0.7 + 0.3 * sin(float(i) / RATE * TAU * 23.0)
	return b

func _s_splash() -> PackedFloat32Array:
	var b := _env(_highpass(_lowpass(_noise(_n(0.6), 15), 3500.0), 300.0), 0.01, 7.0)
	return _gain(b, 1.3)

# The sea on the boil where something's coming up (Churn): a rumble a long way down, froth
# seething on top of it, and bubbles breaking, big and small, each a note that runs up as it
# goes.
func _s_sea_boil() -> PackedFloat32Array:
	var n := _n(3.4)
	var b := _gain(_lowpass(_noise(n, 211), 130.0), 2.6)
	for i in n:
		b[i] *= 0.75 + 0.25 * sin(float(i) / RATE * TAU * 0.62) + 0.12 * sin(float(i) / RATE * TAU * 5.3)
	var seethe := _highpass(_lowpass(_noise(n, 212), 3800.0), 900.0)
	for i in n:
		seethe[i] *= 0.6 + 0.4 * sin(float(i) / RATE * TAU * 1.7 + 2.0 * sin(float(i) / RATE * TAU * 0.43))
	_mix(b, seethe, 0.26)
	var r := RandomNumberGenerator.new()
	r.seed = 213
	for k in 120:
		var at := r.randi() % (n - _n(0.2))
		var deep := pow(r.randf(), 1.6)
		var long := _n(lerpf(0.13, 0.03, deep))
		var f := lerpf(110.0, 900.0, deep) * r.randf_range(0.8, 1.25)
		var loud := lerpf(0.55, 0.16, deep) * r.randf_range(0.4, 1.0)
		var ph := 0.0
		for i in long:
			var t := float(i) / float(long)
			ph += TAU * f * (0.75 + 0.9 * t * t) / RATE
			b[at + i] += sin(ph) * loud * minf(1.0, t * 9.0) * (1.0 - t) * (1.0 - t)
	return _seamless(_gain(b, 0.75), 0.4)

func _s_groan() -> PackedFloat32Array:
	var n := _n(1.1)
	var b := PackedFloat32Array()
	b.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / float(n)
		var f := 70.0 + 18.0 * sin(t * TAU * 1.5) - t * 15.0
		ph += TAU * f / RATE
		# Throaty: a few harmonics with a vowel-ish wobble.
		var v := sin(ph) * 0.5 + sin(ph * 2.0) * 0.3 * (0.6 + 0.4 * sin(t * 9.0)) + sin(ph * 3.0) * 0.18
		b[i] = v * sin(t * PI)
	var breath := _lowpass(_noise(n, 16), 500.0)
	return _gain(_mix(b, breath, 0.25), 0.8)

# Flesh frying in the beam: a bright hiss full of tiny spits, swelling and fading so
# overlapping copies blend into one long sizzle.
func _s_sizzle() -> PackedFloat32Array:
	var n := _n(1.0)
	var b := _highpass(_lowpass(_noise(n, 17), 7000.0), 2200.0)
	var r := RandomNumberGenerator.new()
	r.seed = 171
	var spits := PackedFloat32Array()
	spits.resize(n)
	# Dense little spits: tiny decaying clicks, ~90 a second, at random strengths.
	for k in 90:
		var at := r.randi_range(0, n - 200)
		var amp := r.randf_range(0.3, 1.0)
		for j in 120:
			spits[at + j] += r.randf_range(-1.0, 1.0) * amp * exp(-float(j) / 18.0)
	_highpass(spits, 1800.0)
	for i in n:
		var t := float(i) / float(n)
		var flutter := 0.55 + 0.45 * absf(sin(t * 43.0) * sin(t * 17.0 + 1.0))
		b[i] = (b[i] * 0.55 * flutter + spits[i] * 0.8) * sin(t * PI)
	return _gain(b, 1.5)

# A fat crackle: something bursting in the heat. A hard click, a spit of noise and a
# small thump under it.
func _s_crackle() -> PackedFloat32Array:
	var n := _n(0.16)
	var click := _env(_highpass(_noise(n, 31), 1500.0), 0.0005, 70.0)
	var body := _env(_lowpass(_noise(n, 32), 2500.0), 0.001, 40.0)
	var thump := _env(_tone(n, 180.0, 70.0), 0.001, 45.0)
	_mix(click, body, 0.7)
	_mix(click, thump, 0.6)
	return _gain(click, 1.4)

# Steam venting as it dies: a long hiss that climbs in pitch and fades.
func _s_burn_hiss() -> PackedFloat32Array:
	var n := _n(1.5)
	var src := _noise(n, 33)
	var b := PackedFloat32Array()
	b.resize(n)
	var lp := 0.0
	var hp := 0.0
	for i in n:
		var t := float(i) / float(n)
		var cut := lerpf(1200.0, 7000.0, t * t * (3.0 - 2.0 * t))
		var a := 1.0 - exp(-TAU * cut / RATE)
		lp += a * (src[i] - lp)
		hp += 0.08 * (lp - hp)
		var e := minf(1.0, t / 0.04) * (1.0 - smoothstep(0.55, 1.0, t))
		b[i] = (lp - hp) * e * (0.8 + 0.2 * sin(t * 140.0))
	return _gain(b, 0.85)

# The wet pop when it bursts: a sharp crack, a bubble dropping in pitch, a low thump
# and a splatter after.
func _s_pop() -> PackedFloat32Array:
	var n := _n(0.6)
	var crack := _env(_highpass(_noise(n, 34), 900.0), 0.0005, 55.0)
	var bubble := _env(_tone(n, 700.0, 140.0), 0.002, 14.0)
	var thump := _env(_tone(n, 95.0, 40.0), 0.002, 10.0)
	var splat := _env(_lowpass(_noise(n, 35), 1800.0), 0.03, 7.0)
	_mix(crack, bubble, 0.9)
	_mix(crack, thump, 1.1)
	_mix(crack, splat, 0.6, _n(0.03))
	return _gain(crack, 1.3)

func _s_gather() -> PackedFloat32Array:
	var a := _env(_tone(_n(0.45), 660.0, 660.0), 0.005, 9.0)
	var b := _env(_tone(_n(0.3), 990.0, 990.0), 0.005, 10.0)
	return _gain(_mix(a, b, 0.7, _n(0.09)), 0.35)

func _s_repair() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(_n(0.4))
	for k in 2:
		var knock := _env(_tone(_n(0.12), 220.0, 160.0), 0.001, 35.0)
		_mix(knock, _env(_lowpass(_noise(_n(0.05), 18 + k), 3000.0), 0.001, 90.0), 0.6)
		_mix(out, knock, 0.8, _n(0.17) * k)
	return out

func _s_refuel() -> PackedFloat32Array:
	var n := _n(0.7)
	var b := PackedFloat32Array()
	b.resize(n)
	for k in 5:
		var bub := _env(_tone(_n(0.1), 300.0 + 80.0 * k, 600.0 + 90.0 * k), 0.003, 30.0)
		_mix(b, bub, 0.35, _n(0.11) * k)
	return b

func _s_ignite() -> PackedFloat32Array:
	var n := _n(1.0)
	var whoomp := _env(_lowpass(_noise(n, 19), 600.0), 0.05, 3.5)
	_gain(whoomp, 2.0)
	var rise := _env(_tone(n, 80.0, 160.0, 1), 0.08, 3.0)
	return _mix(whoomp, rise, 0.4)

func _s_gutter() -> PackedFloat32Array:
	var n := _n(0.9)
	var b := _lowpass(_noise(n, 20), 900.0)
	for i in n:
		var t := float(i) / RATE
		b[i] *= 1.6 * (0.4 + 0.6 * float(int(t * 14.0) % 2)) * (1.0 - t / 0.9)
	return b

func _s_dark() -> PackedFloat32Array:
	var n := _n(2.4)
	var b := _env(_tone(n, 70.0, 30.0, 1), 0.01, 1.4)
	return _mix(b, _env(_lowpass(_noise(n, 21), 300.0), 0.01, 1.2), 0.8)

func _s_foghorn() -> PackedFloat32Array:
	var n := _n(3.2)
	var b := PackedFloat32Array()
	b.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := 98.0 + 1.2 * sin(t * TAU * 5.0)
		ph += TAU * f / RATE
		var v := sin(ph) * 0.55 + sin(ph * 2.0) * 0.3 + sin(ph * 3.0) * 0.16 + sin(ph * 5.0) * 0.05
		var env := smoothstep(0.0, 0.35, t) * (1.0 - smoothstep(2.4, 3.2, t))
		b[i] = v * env * 0.8
	return _lowpass(b, 1200.0)

func _s_foghorn_short() -> PackedFloat32Array:
	var n := _n(1.3)
	var b := PackedFloat32Array()
	b.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := 104.0 + 1.0 * sin(t * TAU * 6.0)
		ph += TAU * f / RATE
		var v := sin(ph) * 0.55 + sin(ph * 2.0) * 0.3 + sin(ph * 3.0) * 0.16 + sin(ph * 5.0) * 0.05
		b[i] = v * smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.9, 1.3, t)) * 0.8
	return _lowpass(b, 1200.0)

## Play a horn pattern: e.g. [2.6, 0.0] is one long blast, [1.0, 1.0, 1.0] three short.
func horn(pattern: Array, volume_db: float = -4.0) -> void:
	if Net.playing():
		if Net.is_host():
			Net.relay_horn(pattern, volume_db)
		elif not Net.replaying:
			return
	var delay := 0.0
	for length in pattern:
		var key := "foghorn" if float(length) > 2.0 else "foghorn_short"
		if delay <= 0.0:
			sfx(key, Vector3.INF, volume_db, 0.0)
		else:
			get_tree().create_timer(delay).timeout.connect(func() -> void: sfx(key, Vector3.INF, volume_db, 0.0))
		delay += (3.4 if key == "foghorn" else 1.5)

func _s_night_sting() -> PackedFloat32Array:
	var n := _n(2.8)
	var a := _tone(n, 55.0, 52.0, 1)
	var c := _tone(n, 82.4, 77.0, 1)
	_mix(a, c, 0.7)
	for i in n:
		var t := float(i) / RATE
		a[i] *= smoothstep(0.0, 1.0, t) * (1.0 - smoothstep(1.8, 2.8, t)) * 0.6
	return a

func _s_hurt() -> PackedFloat32Array:
	var b := _env(_tone(_n(0.3), 160.0, 80.0, 1), 0.003, 12.0)
	return _mix(b, _env(_lowpass(_noise(_n(0.15), 22), 1500.0), 0.002, 30.0), 0.6)

func _s_ui_move() -> PackedFloat32Array:
	return _gain(_env(_tone(_n(0.06), 880.0, 880.0), 0.002, 60.0), 0.25)

func _s_ui_accept() -> PackedFloat32Array:
	var a := _env(_tone(_n(0.2), 523.0, 523.0), 0.003, 18.0)
	return _gain(_mix(a, _env(_tone(_n(0.18), 784.0, 784.0), 0.003, 18.0), 0.8, _n(0.06)), 0.3)

func _s_bell() -> PackedFloat32Array:
	# A bell buoy: inharmonic partials with a long ring, slightly detuned.
	var n := _n(3.5)
	var b := PackedFloat32Array()
	b.resize(n)
	for p in [[220.0, 1.0, 1.2], [440.5, 0.5, 1.6], [583.0, 0.45, 2.0], [748.0, 0.3, 2.6], [1043.0, 0.18, 3.4]]:
		var t := _env(_tone(n, p[0], p[0] * 0.998), 0.002, p[2])
		_mix(b, t, p[1])
	return _gain(_lowpass(b, 2400.0), 0.35)

func _s_creak() -> PackedFloat32Array:
	# Timber under strain: a slow, wavering resonance driven by rough pulses.
	var n := _n(1.4)
	var b := PackedFloat32Array()
	b.resize(n)
	var ph := 0.0
	var r := RandomNumberGenerator.new()
	r.seed = 33
	for i in n:
		var t := float(i) / float(n)
		var f := 140.0 + 90.0 * sin(t * PI * 1.3) + r.randf_range(-12.0, 12.0)
		ph += TAU * f / RATE
		var pulse := 1.0 if fmod(ph, TAU) < 0.6 else 0.0
		b[i] = pulse * sin(t * PI)
	return _gain(_lowpass(_highpass(b, 120.0), 1400.0), 0.9)

func _s_whisper() -> PackedFloat32Array:
	# Breathy, half-heard: band-limited noise in syllable-like swells.
	var n := _n(2.2)
	var b := _highpass(_lowpass(_noise(n, 34), 3200.0), 900.0)
	for i in n:
		var t := float(i) / RATE
		var syll := pow(maxf(0.0, sin(t * TAU * 2.6 + sin(t * 3.0))), 2.0)
		b[i] *= syll * sin(t / 2.2 * PI) * 1.6
	return b

func _s_thunder() -> PackedFloat32Array:
	var n := _n(4.0)
	var b := _lowpass(_noise(n, 35), 180.0)
	var r := _lowpass(_noise(n, 36), 3.0)
	for i in n:
		var t := float(i) / RATE
		b[i] *= 7.0 * (smoothstep(0.0, 0.15, t) * exp(-t * 0.9)) * (0.6 + r[i] * 10.0)
	return b

func _s_wind() -> PackedFloat32Array:
	var n := _n(7.0)
	var b := _lowpass(_noise(n, 23), 420.0)
	var r := _lowpass(_noise(n, 24), 1.2)
	for i in n:
		var t := float(i) / RATE
		var gust := 0.55 + 0.45 * sin(t * TAU / 7.0 * 2.0 + 0.6) * sin(t * TAU / 7.0 * 3.0)
		b[i] *= 3.2 * gust * (1.0 + r[i] * 8.0)
	return _seamless(b, 1.0)

func _s_waves() -> PackedFloat32Array:
	var n := _n(9.0)
	var b := _lowpass(_noise(n, 25), 650.0)
	for i in n:
		var t := float(i) / RATE
		# Two overlapping swells per loop: rush in, hiss out.
		var s1 := pow(maxf(0.0, sin(t * TAU / 9.0 * 2.0)), 2.0)
		var s2 := pow(maxf(0.0, sin(t * TAU / 9.0 * 3.0 + 1.3)), 3.0) * 0.6
		b[i] *= 2.6 * (0.18 + s1 + s2)
	return _seamless(b, 1.0)

func _s_drone() -> PackedFloat32Array:
	var n := _n(9.0)
	var a := _tone(n, 49.0, 49.0, 1)
	_mix(a, _tone(n, 49.7, 49.7, 1), 0.8)
	_mix(a, _tone(n, 73.6, 73.6), 0.35)
	for i in n:
		var t := float(i) / RATE
		a[i] *= 0.35 * (0.7 + 0.3 * sin(t * TAU / 9.0))
	return _seamless(a, 1.5)

# The camp's diesel generator: a slow single cylinder firing about seven times a second,
# each a thump with a rattle of tappets, over a low hum.
func _s_generator() -> PackedFloat32Array:
	var n := _n(4.0)
	var out := _gain(_tone(n, 50.0, 50.0, 1), 0.12)
	var beat := 1.0 / 7.0
	var t := 0.0
	var k := 0
	while t < 4.0 - beat:
		var at := _n(t)
		var seg := _n(beat)
		var thump := _env(_lowpass(_noise(seg, 500 + k), 160.0), 0.002, 22.0)
		_mix(thump, _env(_tone(seg, 62.0, 44.0), 0.002, 26.0), 0.9)
		_mix(out, _gain(thump, 0.75 + 0.1 * float(k % 3)), 1.0, at)
		var tick := _env(_highpass(_noise(_n(0.03), 900 + k), 2500.0), 0.0005, 160.0)
		_mix(out, _gain(tick, 0.12), 1.0, at + _n(beat * 0.45))
		t += beat
		k += 1
	return _seamless(_gain(out, 1.2), 0.3)

# ---- the shed's weapons ----

# A twelve-bore going off: a hard crack, a deep boom rolling off over the water.
func _s_shotgun() -> PackedFloat32Array:
	var n := _n(1.6)
	var crack := _env(_highpass(_noise(n, 911), 900.0), 0.0005, 38.0)
	var boom := _env(_lowpass(_noise(n, 912), 260.0), 0.001, 5.5)
	_mix(boom, _env(_tone(n, 90.0, 38.0), 0.001, 7.0), 0.9)
	_mix(boom, crack, 0.9)
	# The echo off the cliffs.
	var echo := _env(_lowpass(_noise(_n(1.0), 913), 500.0), 0.02, 6.0)
	_mix(boom, echo, 0.25, _n(0.42))
	return _gain(boom, 1.3)

# ---- the fast game's guns and chimes ----

# A service revolver: a flat, hard bark with a short tail.
func _s_revolver() -> PackedFloat32Array:
	var n := _n(0.5)
	var crack := _env(_highpass(_noise(n, 941), 1400.0), 0.0004, 55.0)
	var body := _env(_lowpass(_noise(n, 942), 620.0), 0.0006, 16.0)
	_mix(body, _env(_tone(n, 190.0, 70.0), 0.0005, 22.0), 0.8)
	_mix(body, crack, 1.0)
	_mix(body, _env(_lowpass(_noise(_n(0.3), 943), 800.0), 0.02, 12.0), 0.15, _n(0.12))
	return _gain(body, 1.25)

# A Sten: one dry, rattling round (played fast).
func _s_sten() -> PackedFloat32Array:
	var n := _n(0.22)
	var crack := _env(_highpass(_noise(n, 951), 1900.0), 0.0003, 75.0)
	var body := _env(_lowpass(_noise(n, 952), 900.0), 0.0005, 34.0)
	_mix(body, _env(_tone(n, 240.0, 120.0, 1), 0.0004, 40.0), 0.5)
	_mix(body, crack, 0.9)
	return _gain(body, 1.1)

# A harpoon gun: a heavy thump of compressed air and the line singing out.
func _s_harpoon() -> PackedFloat32Array:
	var n := _n(0.8)
	var thump := _env(_tone(n, 110.0, 42.0), 0.001, 11.0)
	_mix(thump, _env(_lowpass(_noise(n, 961), 420.0), 0.001, 13.0), 0.9)
	_mix(thump, _env(_highpass(_noise(n, 962), 3000.0), 0.02, 9.0), 0.3)
	_mix(thump, _env(_tone(_n(0.5), 900.0, 420.0, 1), 0.01, 9.0), 0.12, _n(0.05))
	return _gain(thump, 1.3)

# Something picked up: two quick glassy notes.
func _s_pickup() -> PackedFloat32Array:
	var n := _n(0.22)
	var a := _env(_tone(n, 1320.0, 1320.0), 0.002, 22.0)
	_mix(a, _env(_tone(_n(0.16), 1980.0, 1980.0), 0.002, 24.0), 0.8, _n(0.05))
	return _gain(a, 0.5)

# A level gained: three rising bell notes.
func _s_level_up() -> PackedFloat32Array:
	var n := _n(1.1)
	var out := _env(_tone(n, 660.0, 660.0), 0.004, 5.0)
	_mix(out, _env(_tone(_n(0.9), 880.0, 880.0), 0.004, 5.0), 0.9, _n(0.11))
	_mix(out, _env(_tone(_n(0.8), 1320.0, 1320.0), 0.004, 4.0), 0.9, _n(0.22))
	_mix(out, _env(_tone(_n(0.8), 2640.0, 2640.0), 0.004, 6.0), 0.25, _n(0.22))
	return _gain(out, 0.55)

# Something built: timber dropped into place and a mallet's knock.
func _s_place() -> PackedFloat32Array:
	var n := _n(0.35)
	var knock := _env(_tone(n, 210.0, 120.0), 0.0006, 26.0)
	_mix(knock, _env(_lowpass(_noise(n, 971), 1200.0), 0.0006, 30.0), 0.8)
	_mix(knock, _env(_tone(_n(0.2), 320.0, 200.0), 0.0006, 30.0), 0.6, _n(0.12))
	return _gain(knock, 1.1)

# The next wave: a low horn out of the fog, rising.
func _s_wave_horn() -> PackedFloat32Array:
	var n := _n(1.8)
	var horn := _tone(n, 82.0, 98.0, 1)
	_mix(horn, _tone(n, 123.0, 147.0, 1), 0.5)
	horn = _lowpass(horn, 700.0)
	for i in n:
		var t := float(i) / float(n)
		horn[i] *= minf(t * 6.0, 1.0) * minf((1.0 - t) * 4.0, 1.0)
	return _gain(horn, 0.8)

# A thing from the sea caught in the light: a torn, falling shriek with a wet rattle in it.
func _s_shriek() -> PackedFloat32Array:
	var n := _n(0.7)
	var cry := _tone(n, 1250.0, 430.0, 1)
	_mix(cry, _tone(n, 1870.0, 610.0, 2), 0.45)
	_mix(cry, _tone(n, 930.0, 300.0, 1), 0.5)
	var rasp := _highpass(_noise(n, 981), 1500.0)
	for i in n:
		var t := float(i) / RATE
		# A fast flutter in the throat, and a break in the voice half way.
		var flutter := 0.6 + 0.4 * sin(TAU * 31.0 * t)
		var crack := 1.0 - 0.6 * smoothstep(0.28, 0.32, t) * (1.0 - smoothstep(0.34, 0.4, t))
		cry[i] = (cry[i] * flutter * crack + rasp[i] * 0.35) * minf(t * 60.0, 1.0)
	cry = _env(cry, 0.004, 4.5)
	return _gain(_lowpass(cry, 4200.0), 0.8)

# The harbour light at full burn: an arc lamp's hum and hiss, looping.
func _s_light_hum() -> PackedFloat32Array:
	var n := _n(2.0)
	var hum := _tone(n, 100.0, 100.0, 1)
	_mix(hum, _tone(n, 200.0, 200.0, 2), 0.35)
	_mix(hum, _tone(n, 300.0, 300.0), 0.2)
	_mix(hum, _gain(_highpass(_noise(n, 991), 3500.0), 0.18))
	for i in n:
		hum[i] *= 0.8 + 0.2 * sin(TAU * 7.0 * float(i) / RATE)
	return _gain(_seamless(hum, 0.2), 0.5)

# A longbow loosed: the string's deep thrum and the arrow's hiss away.
func _s_bow() -> PackedFloat32Array:
	var n := _n(0.5)
	var thrum := _env(_tone(n, 120.0, 95.0, 1), 0.001, 16.0)
	var hiss := _env(_highpass(_noise(n, 920), 2500.0), 0.01, 14.0)
	_mix(thrum, hiss, 0.35)
	return _gain(thrum, 1.1)

# An arrow striking home: a wet thock.
func _s_arrow_hit() -> PackedFloat32Array:
	var n := _n(0.25)
	var thock := _env(_tone(n, 260.0, 140.0), 0.0005, 30.0)
	_mix(thock, _env(_lowpass(_noise(n, 921), 900.0), 0.0005, 35.0), 0.7)
	return thock

# The flamer roaring: a loop of torn, rushing fire with a low throb under it.
func _s_flamer() -> PackedFloat32Array:
	var n := _n(3.0)
	var roar := _gain(_lowpass(_noise(n, 930), 700.0), 0.9)
	_mix(roar, _gain(_highpass(_noise(n, 931), 2200.0), 0.12))
	var throb := _tone(n, 46.0, 46.0, 1)
	for i in n:
		roar[i] *= 0.8 + 0.2 * sin(float(i) / RATE * TAU * 7.0) * sin(float(i) / RATE * TAU * 2.3)
	_mix(roar, throb, 0.15)
	return _seamless(roar, 0.3)

# A bottle smashing.
func _s_glass() -> PackedFloat32Array:
	var n := _n(0.6)
	var out := _env(_highpass(_noise(n, 940), 3000.0), 0.0005, 12.0)
	for k in 6:
		var f := 2600.0 + 900.0 * float(k)
		_mix(out, _env(_tone(_n(0.3), f, f * 0.97), 0.0005, 25.0 + 4.0 * k), 0.12, _n(0.015 * k))
	return _gain(out, 0.9)

# The camp's alarm bell on the gate wire, swung hard: four clangs, each a struck iron
# bell's out-of-tune partials ringing on under the next.
func _s_ship_bell() -> PackedFloat32Array:
	# One stroke of a small bronze bell with the sea in it: a hard, sour strike and a long
	# hum under it that beats.
	var n := _n(5.0)
	var b := PackedFloat32Array()
	b.resize(n)
	for p in [[331.0, 0.75, 0.75], [332.6, 0.55, 0.8], [662.0, 0.9, 1.3], [787.0, 0.6, 1.7], [991.0, 0.45, 2.4], [1324.0, 0.5, 3.0], [1779.0, 0.22, 4.6], [2650.0, 0.14, 7.5]]:
		_mix(b, _env(_tone(n, float(p[0]), float(p[0]) * 0.9995), 0.001, float(p[2])), float(p[1]))
	_mix(b, _env(_highpass(_noise(_n(0.03), 611), 2200.0), 0.0004, 160.0), 0.55)
	return _gain(_lowpass(b, 4200.0), 0.21)

func _s_camp_bell() -> PackedFloat32Array:
	var n := _n(2.6)
	var out := PackedFloat32Array()
	out.resize(n)
	var partials := [[1.0, 1.0, 3.0], [2.02, 0.55, 4.5], [2.74, 0.4, 6.0], [3.81, 0.25, 8.0], [5.4, 0.14, 11.0]]
	for k in 4:
		var at := _n(0.36 * float(k))
		var seg := _n(1.4)
		var hit := _env(_highpass(_noise(_n(0.02), 300 + k), 2000.0), 0.0005, 200.0)
		var ring := PackedFloat32Array()
		ring.resize(seg)
		for pt in partials:
			_mix(ring, _env(_tone(seg, 640.0 * float(pt[0]), 638.0 * float(pt[0])), 0.001, float(pt[2])), float(pt[1]))
		_mix(ring, hit, 0.5)
		_mix(out, _gain(ring, 0.8 if k % 2 == 0 else 0.65), 1.0, at)
	return _gain(out, 0.55)

# A searchlight's arc striking: a buzzing clunk as the shutter opens.
func _s_searchlight() -> PackedFloat32Array:
	var n := _n(0.5)
	var clunk := _env(_tone(n, 140.0, 90.0), 0.001, 18.0)
	var buzz := _env(_tone(n, 100.0, 100.0, 1), 0.01, 6.0)
	_mix(clunk, _gain(buzz, 0.4))
	_mix(clunk, _env(_highpass(_noise(n, 77), 1800.0), 0.001, 40.0), 0.3)
	return clunk

# ---- tools and creatures ----

# A nail driven home: a hard knock on wood with a short iron ring.
func _s_hammer() -> PackedFloat32Array:
	var n := _n(0.28)
	var ring := _env(_tone(n, 1450.0, 1380.0), 0.001, 30.0)
	_mix(ring, _env(_tone(n, 2950.0, 2900.0), 0.001, 45.0), 0.4)
	var thud := _env(_tone(n, 190.0, 120.0), 0.001, 28.0)
	var click := _env(_highpass(_noise(n, 31), 1500.0), 0.0005, 120.0)
	_mix(thud, ring, 0.35)
	_mix(thud, click, 0.9)
	return _gain(thud, 1.1)

# Boards giving way: a run of sharp cracks, the knock of the wood under each, and
# splinters pattering down after.
func _s_boards_break() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(_n(0.95))
	var r := RandomNumberGenerator.new()
	r.seed = 4410
	var cracks := [[0.0, 1.0], [0.035, 0.7], [0.085, 0.85], [0.16, 0.5], [0.235, 0.35]]
	for k in cracks.size():
		var at := _n(float(cracks[k][0]))
		var g := float(cracks[k][1])
		_mix(out, _env(_highpass(_noise(_n(0.09), 4420 + k), 900.0 + 260.0 * float(k)), 0.0004, 62.0), g, at)
		var f := r.randf_range(170.0, 330.0)
		_mix(out, _env(_tone(_n(0.16), f, f * 0.82), 0.0008, 34.0), g * 0.75, at)
		_mix(out, _env(_tone(_n(0.10), f * 2.7, f * 2.5), 0.0006, 52.0), g * 0.3, at)
	_mix(out, _env(_tone(_n(0.3), 92.0, 48.0), 0.001, 16.0), 0.7)
	for k in 16:
		var at := _n(0.24 + 0.62 * float(k) / 16.0 + r.randf_range(0.0, 0.03))
		_mix(out, _env(_highpass(_noise(_n(0.02), 4440 + k), 2200.0), 0.0004, 210.0), r.randf_range(0.08, 0.24) * (1.0 - float(k) / 20.0), at)
	return _gain(out, 0.85)

# An empty drum coming down on stone: a hard strike and the hollow steel ringing out of
# tune with itself, and again as it bounces.
func _s_drum_clang() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(_n(1.7))
	for hit: Array in [[0.0, 1.0], [0.31, 0.45], [0.47, 0.22]]:
		var at := _n(float(hit[0]))
		var g := float(hit[1])
		_mix(out, _env(_highpass(_noise(_n(0.05), 4460), 1200.0), 0.0004, 95.0), g * 0.6, at)
		for p: Array in [[84.0, 0.8, 9.0], [147.0, 0.7, 6.0], [231.0, 0.55, 5.0], [368.0, 0.42, 5.5], [517.0, 0.34, 7.0], [746.0, 0.24, 8.0], [1123.0, 0.15, 11.0], [1688.0, 0.08, 16.0]]:
			_mix(out, _env(_tone(_n(1.1), float(p[0]), float(p[0]) * 0.996), 0.0008, float(p[2])), g * float(p[1]), at)
	return _gain(out, 0.42)

func _s_squid_click() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(_n(0.35))
	for k in 5:
		var c := _env(_highpass(_noise(_n(0.03), 40 + k), 1800.0), 0.0005, 160.0)
		_mix(out, c, 0.9, _n(0.06) * k + _n(0.01) * (k % 2))
	return out

func _s_squid_squeal() -> PackedFloat32Array:
	var n := _n(0.45)
	var b := PackedFloat32Array()
	b.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / float(n)
		var f := lerpf(1100.0, 2300.0, t) + 90.0 * sin(t * TAU * 14.0)
		ph += TAU * f / RATE
		b[i] = (sin(ph) * 0.6 + sin(ph * 2.0) * 0.2) * sin(t * PI)
	return _gain(_mix(b, _highpass(_noise(n, 41), 3000.0), 0.08), 0.5)

func _s_squid_ink() -> PackedFloat32Array:
	var n := _n(0.7)
	var b := _env(_lowpass(_noise(n, 42), 500.0), 0.02, 5.0)
	for i in n:
		b[i] *= 0.6 + 0.4 * sin(float(i) / RATE * TAU * 17.0)
	return _gain(b, 2.0)

func _s_crab_scuttle() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(_n(0.5))
	for k in 8:
		var c := _env(_lowpass(_noise(_n(0.03), 50 + k), 2200.0), 0.0005, 120.0)
		_mix(out, c, 0.7, _n(0.055) * k + _n(0.008) * (k % 3))
	return out

# The claw going up: a grinding, rising strain.
func _s_crab_windup() -> PackedFloat32Array:
	var n := _n(1.4)
	var b := _tone(n, 55.0, 120.0, 1)
	var grit := _lowpass(_noise(n, 51), 900.0)
	for i in n:
		var t := float(i) / float(n)
		b[i] = (b[i] * 0.6 + grit[i] * 0.5 * (0.5 + 0.5 * absf(sin(t * 40.0)))) * smoothstep(0.0, 0.2, t) * (1.0 - smoothstep(0.92, 1.0, t))
	return _gain(b, 0.8)

func _s_crab_slam() -> PackedFloat32Array:
	var n := _n(0.9)
	var b := _env(_lowpass(_noise(n, 52), 400.0), 0.002, 7.0)
	_gain(b, 2.4)
	_mix(b, _env(_tone(n, 75.0, 28.0), 0.002, 6.0), 1.0)
	_mix(b, _env(_highpass(_noise(_n(0.08), 53), 1200.0), 0.0005, 70.0), 0.8)
	return b

# Something huge moving under the water: a swelling low rumble with bubbles.
func _s_eel_announce() -> PackedFloat32Array:
	var n := _n(3.0)
	var b := _lowpass(_noise(n, 60), 140.0)
	for i in n:
		var t := float(i) / float(n)
		b[i] *= 3.5 * sin(t * PI)
	for k in 9:
		var bub := _env(_tone(_n(0.12), 180.0 + 40.0 * k, 420.0 + 50.0 * k), 0.003, 25.0)
		_mix(b, bub, 0.18, _n(0.3) * k)
	return b

func _s_eel_surge() -> PackedFloat32Array:
	var n := _n(2.2)
	var b := _noise(n, 61)
	var y := 0.0
	for i in n:
		var t := float(i) / float(n)
		var cut := 300.0 + 2500.0 * t
		var a := 1.0 - exp(-TAU * cut / RATE)
		y += a * (b[i] - y)
		b[i] = y * smoothstep(0.0, 0.3, t) * (1.0 - smoothstep(0.75, 1.0, t)) * 1.6
	return _mix(b, _env(_tone(n, 60.0, 40.0), 0.2, 1.5), 0.6)

# Coils tightening on stone: a wet, straining creak.
func _s_eel_coil() -> PackedFloat32Array:
	var n := _n(1.4)
	var b := PackedFloat32Array()
	b.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / float(n)
		var f := 140.0 + 40.0 * sin(t * TAU * 3.0)
		ph += TAU * f / RATE
		b[i] = (sin(ph) * 0.5 + sin(ph * 3.1) * 0.3) * (0.4 + 0.6 * absf(sin(t * 23.0))) * sin(t * PI)
	return _gain(_mix(b, _lowpass(_noise(n, 62), 800.0), 0.3), 0.8)

func _s_eel_hiss() -> PackedFloat32Array:
	var b := _env(_highpass(_noise(_n(0.8), 63), 1800.0), 0.05, 4.0)
	return _gain(b, 0.9)

# ---- the storm ----

# Heavy rain: a hiss of fine noise with a patter of drops through it. Loops.
func _s_rain() -> PackedFloat32Array:
	var n := _n(4.0)
	var b := _highpass(_lowpass(_noise(n, 70), 5200.0), 700.0)
	_gain(b, 0.55)
	var r := RandomNumberGenerator.new()
	r.seed = 71
	for k in 260:
		var drop := _env(_highpass(_noise(_n(0.02), 72 + k), 2200.0), 0.0005, 180.0)
		_mix(b, drop, r.randf_range(0.15, 0.5), r.randi_range(0, n - _n(0.03)))
	return _seamless(b, 0.4)

# A gust: wind rising to a howl and falling away.
func _s_gust() -> PackedFloat32Array:
	var n := _n(2.4)
	var b := _noise(n, 73)
	var y := 0.0
	for i in n:
		var t := float(i) / float(n)
		var cut := 250.0 + 900.0 * sin(t * PI)
		var a := 1.0 - exp(-TAU * cut / RATE)
		y += a * (b[i] - y)
		b[i] = y * sin(t * PI) * 2.4
	var howl := _tone(n, 180.0, 260.0)
	for i in n:
		var t := float(i) / float(n)
		howl[i] *= sin(t * PI) * 0.12 * (0.6 + 0.4 * sin(t * 37.0))
	return _mix(b, howl)

# A wave smashing into rock: a deep boom, then the hiss of water falling back.
func _s_wave_crash() -> PackedFloat32Array:
	var n := _n(2.0)
	var boom := _env(_lowpass(_noise(n, 74), 260.0), 0.02, 3.0)
	_gain(boom, 3.0)
	_mix(boom, _env(_tone(n, 55.0, 32.0), 0.01, 4.0), 0.8)
	var hiss := _env(_highpass(_lowpass(_noise(n, 75), 4500.0), 600.0), 0.25, 2.2)
	return _mix(boom, hiss, 0.9, _n(0.08))


# A flare gun: a hollow pop, then the hiss of the flare climbing away.
func _s_flare_shot() -> PackedFloat32Array:
	var n := _n(0.9)
	var pop := _env(_tone(_n(0.12), 220.0, 90.0), 0.001, 30.0)
	_mix(pop, _env(_lowpass(_noise(_n(0.08), 41), 2000.0), 0.001, 60.0), 1.0)
	var hiss := _highpass(_noise(n, 42), 1800.0)
	for i in n:
		var t := float(i) / float(n)
		hiss[i] *= smoothstep(0.0, 0.08, t) * (1.0 - t) * (0.7 + 0.3 * sin(t * 90.0))
	var out := _gain(hiss, 0.45)
	_mix(out, pop, 1.2)
	return out

# A trap going off: a wooden clack and an iron rattle.
func _s_trap_snap() -> PackedFloat32Array:
	var n := _n(0.4)
	var clack := _env(_tone(n, 330.0, 180.0), 0.001, 40.0)
	_mix(clack, _env(_highpass(_noise(n, 43), 1200.0), 0.0005, 70.0), 0.9)
	for k in 3:
		var link := _env(_tone(_n(0.1), 2300.0 + 400.0 * k, 2200.0 + 400.0 * k), 0.001, 50.0)
		_mix(clack, link, 0.25, _n(0.05) * (k + 1))
	return _gain(clack, 1.0)

# ---- the gulls and the boat ----

# One gull note: a nasal, harmonic-rich voice whose pitch rises then falls (or the other
# way), roughened with a little breath. `f` is where it peaks.
func _gull_note(seconds: float, f0: float, f: float, f1: float, rough: float, seed_value: int) -> PackedFloat32Array:
	var n := _n(seconds)
	var b := PackedFloat32Array()
	b.resize(n)
	var ph := 0.0
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	var wob := 0.0
	for i in n:
		var t := float(i) / float(n)
		var fr := lerpf(f0, f, smoothstep(0.0, 0.35, t)) if t < 0.35 else lerpf(f, f1, smoothstep(0.35, 1.0, t))
		wob = lerpf(wob, r.randf_range(-1.0, 1.0), 0.02)
		ph += TAU * fr * (1.0 + wob * rough * 0.03) / RATE
		# A buzzy, reedy wave: strong low harmonics, a nasal third and fifth.
		var v := sin(ph) * 0.55 + sin(ph * 2.0) * 0.45 + sin(ph * 3.0) * 0.38 + sin(ph * 4.0) * 0.16 + sin(ph * 5.0) * 0.22 + sin(ph * 6.0) * 0.08
		var env := smoothstep(0.0, 0.08, t) * (1.0 - smoothstep(0.7, 1.0, t))
		b[i] = v * env
	var breath := _env(_highpass(_noise(n, seed_value + 3), 1800.0), 0.02, 6.0)
	_mix(b, breath, 0.05 * rough)
	return _lowpass(_highpass(b, 450.0), 5200.0)

# A herring gull's mew, the long "kee-ow" with a couple of shorter ones after.
func _s_gull_call() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(_n(1.3))
	_mix(out, _gull_note(0.42, 900.0, 1450.0, 760.0, 1.0, 801), 0.55)
	_mix(out, _gull_note(0.24, 1000.0, 1350.0, 900.0, 1.0, 802), 0.42, _n(0.55))
	_mix(out, _gull_note(0.22, 980.0, 1300.0, 880.0, 1.0, 803), 0.35, _n(0.86))
	return _gain(out, 0.75)

# The laughing long call: head thrown back, a run of short "ha" notes falling away.
func _s_gull_laugh() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(_n(1.9))
	_mix(out, _gull_note(0.38, 820.0, 1400.0, 1100.0, 1.0, 811), 0.5)
	for k in 7:
		var f := 1250.0 - float(k) * 45.0
		_mix(out, _gull_note(0.12, f * 0.85, f, f * 0.78, 1.4, 820 + k), 0.4 - 0.025 * k, _n(0.45 + 0.17 * float(k)))
	return _gain(out, 0.75)

# Alarm: hard, quick "kek-kek-kek".
func _s_gull_alarm() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(_n(0.9))
	for k in 4:
		_mix(out, _gull_note(0.11, 1300.0, 1650.0, 1150.0, 2.0, 840 + k), 0.55, _n(0.2 * float(k)))
	return _gain(out, 0.8)

# An oar's stroke: the blade's chunk and swirl in the water, and the loom knocking in
# the thole pins.
func _s_oar() -> PackedFloat32Array:
	var n := _n(0.8)
	var water := _env(_lowpass(_highpass(_noise(n, 860), 250.0), 1800.0), 0.03, 4.5)
	var knock := _env(_tone(_n(0.12), 210.0, 160.0, 1), 0.001, 40.0)
	_mix(water, knock, 0.35)
	return _gain(water, 1.1)

# The wind turbine: each blade swishing past the tower (three to a turn), over the
# gearbox's whine. Looped; its pitch follows the rotor's speed.
func _s_turbine() -> PackedFloat32Array:
	var n := _n(2.4)
	var out := PackedFloat32Array()
	out.resize(n)
	for k in 6:
		var swish := _env(_lowpass(_highpass(_noise(_n(0.5), 900 + k), 300.0), 1400.0), 0.18, 7.0)
		_mix(out, swish, 0.32, _n(0.4 * float(k)))
	var hum := _tone(n, 96.0, 96.0, 1)
	_mix(out, hum, 0.05)
	return _seamless(out, 0.2)

# ---- the uncanny (NightEvents, and the harbour) ----

# Three slow, heavy knocks on a thick door: each a low thud of the fist, the plank's
# woody ring and the door shifting in its frame.
func _s_knock() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(_n(2.4))
	for k in 3:
		var seg := _n(0.6)
		var thud := _env(_tone(seg, 112.0 - 3.0 * float(k), 72.0), 0.002, 14.0)
		_mix(thud, _env(_tone(seg, 232.0, 208.0), 0.001, 26.0), 0.75)
		_mix(thud, _env(_tone(seg, 415.0, 396.0), 0.001, 44.0), 0.4)
		_mix(thud, _env(_tone(seg, 655.0, 640.0), 0.001, 70.0), 0.2)
		_mix(thud, _env(_lowpass(_noise(_n(0.06), 950 + k), 1400.0), 0.0005, 70.0), 0.8)
		_mix(thud, _env(_lowpass(_noise(_n(0.3), 960 + k), 320.0), 0.02, 14.0), 1.2, _n(0.03))
		_mix(out, thud, 1.0 - 0.07 * float(k), _n(0.08 + 0.78 * float(k)))
	return _gain(out, 0.4)

# The wireless between stations: static that swells and fades, crackling, with a faint
# tuning whistle sliding down through it.
func _s_radio() -> PackedFloat32Array:
	var n := _n(1.6)
	var b := _highpass(_lowpass(_noise(n, 970), 4200.0), 500.0)
	var drift := _lowpass(_noise(n, 971), 5.0)
	var whistle := _tone(n, 2900.0, 640.0)
	for i in n:
		var t := float(i) / float(n)
		var fading := clampf(0.75 + drift[i] * 12.0, 0.3, 1.2)
		var w := whistle[i] * 0.2 * pow(sin(t * PI), 2.0) * (0.65 + 0.35 * sin(t * 57.0))
		b[i] = (b[i] * 0.7 * fading + w) * pow(sin(t * PI), 0.6)
	var r := RandomNumberGenerator.new()
	r.seed = 972
	for k in 12:
		var crack := _env(_highpass(_noise(_n(0.012), 973 + k), 1500.0), 0.0003, 260.0)
		_mix(b, crack, r.randf_range(0.2, 0.55), r.randi_range(_n(0.1), n - _n(0.15)))
	return _gain(b, 0.8)

# A transmission coming through: somebody speaking, too muffled to make out. A buzz like
# a voice's, shaped by two wandering formants into syllables and phrases, on a narrow
# band, under light static.
func _s_radio_voice() -> PackedFloat32Array:
	var n := _n(2.0)
	var voice := PackedFloat32Array()
	voice.resize(n)
	var r := RandomNumberGenerator.new()
	r.seed = 983
	var ph := 0.0
	# Two resonators (the mouth's first two formants), each [y1, y2].
	var f := [[0.0, 0.0], [0.0, 0.0]]
	var want := [450.0, 1300.0]
	var now := [450.0, 1300.0]
	var last_syll := -1
	var stress := 1.0
	var loud := 1.0
	for i in n:
		var t := float(i) / RATE
		# About four syllables a second, unevenly, in two phrases with a breath between.
		var beat := t * 4.1 + 0.35 * sin(t * 2.3)
		var syll := int(beat)
		if syll != last_syll:
			last_syll = syll
			want = [r.randf_range(300.0, 720.0), r.randf_range(950.0, 1900.0)]
			# Some words are leaned on, and now and then there's a gap between two.
			stress = 0.0 if r.randf() < 0.1 else r.randf_range(0.6, 1.0)
		var open := pow(sin(fposmod(beat, 1.0) * PI), 1.1) * stress
		var phrase := smoothstep(0.03, 0.15, t) * (1.0 - smoothstep(0.82, 0.9, t)) + smoothstep(1.02, 1.1, t) * (1.0 - smoothstep(1.8, 1.95, t))
		# The pitch falls away over each phrase, as a sentence does.
		var pitch := 118.0 - 16.0 * fposmod(t, 1.0) + 5.0 * sin(t * 31.0)
		ph += TAU * pitch / RATE
		var buzz := (1.0 if fposmod(ph, TAU) < 0.9 else 0.0) - 0.143
		var v := 0.0
		for k in 2:
			now[k] = lerpf(float(now[k]), float(want[k]), 0.004)
			var rad := exp(-PI * (110.0 + 60.0 * float(k)) / RATE)
			var y: float = buzz + 2.0 * rad * cos(TAU * float(now[k]) / RATE) * float(f[k][0]) - rad * rad * float(f[k][1])
			f[k][1] = f[k][0]
			f[k][0] = y
			v += y * (1.0 if k == 0 else 0.6)
		# Evened out, as a voice is (the formants ring louder at some pitches than others).
		loud = maxf(maxf(absf(v), 1.0), loud * 0.9994)
		voice[i] = v / loud * open * phrase
	# A small speaker's band, and the static it comes through.
	_highpass(_lowpass(voice, 1900.0), 320.0)
	var peak := 0.0001
	for i in n:
		peak = maxf(peak, absf(voice[i]))
	_gain(voice, 0.66 / peak)
	var hiss := _highpass(_lowpass(_noise(n, 981), 3800.0), 700.0)
	for i in n:
		var t := float(i) / float(n)
		voice[i] += hiss[i] * 0.16 * sin(t * PI)
	return voice

# A tongue of fog coming up a beach: a long, soft breath, low, with a faint shimmer in
# it like a wet finger on glass.
func _s_fog_roll() -> PackedFloat32Array:
	var n := _n(3.0)
	var src := _noise(n, 985)
	var b := PackedFloat32Array()
	b.resize(n)
	var y := 0.0
	var y2 := 0.0
	var ph := 0.0
	for i in n:
		var t := float(i) / float(n)
		var cut := 140.0 + 330.0 * pow(sin(t * PI), 2.0)
		var a := 1.0 - exp(-TAU * cut / RATE)
		y += a * (src[i] - y)
		y2 += a * (y - y2)
		ph += TAU * 1318.0 / RATE
		var shimmer := (sin(ph) + sin(ph * 1.004) * 0.8 + sin(ph * 1.498) * 0.4) * (0.6 + 0.4 * sin(t * 19.0))
		b[i] = y2 * 5.5 * pow(sin(t * PI), 1.4) + shimmer * 0.05 * smoothstep(0.15, 0.6, t) * (1.0 - smoothstep(0.7, 1.0, t))
	return _gain(_highpass(b, 90.0), 0.33)

# The kirk's bell, tolled once: a great bronze bell's hum, strike note, minor third and
# the partials above, each a beating pair, with a long tail.
func _s_kirk_bell() -> PackedFloat32Array:
	var n := _n(4.8)
	var b := PackedFloat32Array()
	b.resize(n)
	var strike := 131.0
	# [ratio to the strike note, level, decay]
	for p in [[0.5, 0.6, 0.35], [1.0, 1.0, 0.5], [1.19, 0.7, 0.7], [1.5, 0.35, 1.0], [2.0, 0.8, 0.9],
			[2.51, 0.4, 2.2], [3.01, 0.4, 2.8], [4.02, 0.3, 3.6], [5.33, 0.2, 5.0]]:
		var hz: float = strike * float(p[0])
		var ring := _tone(n, hz, hz * 0.999)
		# Its twin, a shade sharp: no bell is quite round, and the pair beat slowly.
		var beat := 0.3 + 0.17 * float(p[0])
		_mix(ring, _tone(n, hz + beat, hz + beat), 0.35)
		_mix(b, _env(ring, 0.004, float(p[2])), float(p[1]))
	# The clapper: a dull iron thump.
	_mix(b, _env(_lowpass(_noise(_n(0.12), 990), 700.0), 0.001, 40.0), 1.0)
	var tail := _n(0.6)
	for i in tail:
		b[n - tail + i] *= 1.0 - float(i) / float(tail)
	return _gain(_lowpass(b, 1800.0), 0.15)

# A street lamp coming on: the relay's clunk, then the sodium tube striking, its buzz
# climbing and steadying to a faint hum.
func _s_lamp_on() -> PackedFloat32Array:
	var n := _n(1.5)
	var b := PackedFloat32Array()
	b.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		if t < 0.09:
			continue
		var u := t - 0.09
		# The tube catches in fits, then holds.
		var catching := 1.0 if u > 0.42 else (1.0 if fmod(u * 13.0 + 3.0 * u * u, 1.0) < 0.35 + u * 1.5 else 0.15)
		ph += TAU * lerpf(96.0, 100.0, smoothstep(0.0, 0.5, u)) / RATE
		var bright := smoothstep(0.0, 0.55, u) * (1.0 - 0.7 * smoothstep(0.6, 1.1, u))
		var v := sin(ph) * 0.5 + sin(ph * 2.0) * 0.3 + (sin(ph * 3.0) * 0.3 + sin(ph * 5.0) * 0.22 + sin(ph * 7.0) * 0.14) * bright
		var level := smoothstep(0.0, 0.5, u) * (1.0 - 0.72 * smoothstep(0.6, 1.1, u)) * (1.0 - smoothstep(1.25, 1.41, u))
		b[i] = v * level * catching * 0.5
	var clunk := _env(_tone(_n(0.2), 150.0, 85.0), 0.001, 26.0)
	_mix(clunk, _env(_highpass(_noise(_n(0.04), 992), 1600.0), 0.0005, 120.0), 0.6)
	_mix(b, clunk, 0.55)
	return _lowpass(b, 3000.0)

# A lamp failing: a spit of arcing, the buzz sagging, and the relay dropping out.
func _s_lamp_off() -> PackedFloat32Array:
	var n := _n(0.6)
	var b := _highpass(_noise(n, 994), 1400.0)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		ph += TAU * lerpf(100.0, 62.0, smoothstep(0.0, 0.4, t)) / RATE
		var arc := 1.0 if sin(ph) > 0.2 else 0.1
		var fizz := b[i] * 0.7 * arc * exp(-t * 9.0) * (1.0 if fmod(t * 31.0, 1.0) < 0.7 else 0.3)
		var buzz := (sin(ph) * 0.5 + sin(ph * 3.0) * 0.25 + sin(ph * 5.0) * 0.12) * 0.4 * exp(-t * 7.0)
		b[i] = (fizz + buzz) * minf(1.0, t / 0.004)
	var click := _env(_highpass(_noise(_n(0.03), 995), 1800.0), 0.0005, 150.0)
	_mix(click, _env(_tone(_n(0.12), 170.0, 95.0), 0.001, 32.0), 0.4)
	_mix(b, click, 0.8, _n(0.4))
	return _gain(b, 0.8)

# A door tried from outside: the handle worked up and down and the latch shaken in its
# keep, the door bumping in the frame.
func _s_door_rattle() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(_n(1.0))
	var r := RandomNumberGenerator.new()
	r.seed = 996
	var at := 0.02
	var k := 0
	while at < 0.84:
		var hz := r.randf_range(1500.0, 2700.0)
		var clack := _env(_tone(_n(0.09), hz, hz * 0.98), 0.0005, 60.0)
		_mix(clack, _env(_tone(_n(0.09), hz * 1.52, hz * 1.5), 0.0005, 85.0), 0.5)
		_mix(clack, _env(_highpass(_noise(_n(0.03), 997 + k), 1200.0), 0.0005, 140.0), 1.6)
		_mix(clack, _env(_tone(_n(0.12), 190.0, 140.0), 0.001, 38.0), 0.6)
		_mix(out, clack, r.randf_range(0.3, 0.6), _n(at))
		at += r.randf_range(0.05, 0.13) if k % 3 != 2 else r.randf_range(0.12, 0.2)
		k += 1
	return _gain(out, 0.48)

# A heart heard from inside: lub-dub, soft and low.
func _s_heartbeat() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(_n(0.9))
	for k in 2:
		var seg := _n(0.4)
		var hz := 54.0 if k == 0 else 64.0
		var thump := _env(_tone(seg, hz, hz * 0.62), 0.012, 15.0 if k == 0 else 19.0)
		_mix(thump, _env(_tone(seg, hz * 2.0, hz * 1.3), 0.012, 24.0), 0.7)
		_mix(thump, _env(_lowpass(_noise(seg, 998 + k), 140.0), 0.01, 22.0), 1.5)
		_mix(out, thump, 1.0 if k == 0 else 0.72, _n(0.04 + 0.33 * float(k)))
	return _gain(out, 0.5)

# The kraken coming up: a vast groan climbing out of the deep, with tons of water
# pouring off it.
func _s_kraken_rise() -> PackedFloat32Array:
	var n := _n(5.0)
	var b := PackedFloat32Array()
	b.resize(n)
	var wander := _lowpass(_noise(n, 2001), 4.0)
	var ph := 0.0
	for i in n:
		var t := float(i) / float(n)
		var f := lerpf(27.0, 66.0, t * t) * (1.0 + wander[i] * 1.2)
		ph += TAU * f / RATE
		# Throaty: the upper harmonics carry it where the fundamental is too low to hear.
		var v := sin(ph) * 0.5 + sin(ph * 2.0) * 0.34 * (0.6 + 0.4 * sin(t * 31.0)) + sin(ph * 3.0) * 0.24 + sin(ph * 5.0) * 0.1
		b[i] = v * smoothstep(0.0, 0.4, t) * (1.0 - smoothstep(0.86, 1.0, t)) * 0.8
	# The water coming off it: a rush that swells as it clears the surface, then falls away.
	var water := _highpass(_lowpass(_noise(n, 2002), 2600.0), 250.0)
	var rush := _lowpass(_noise(n, 2003), 6.0)
	var deep := _lowpass(_noise(n, 2004), 110.0)
	for i in n:
		var t := float(i) / float(n)
		water[i] *= smoothstep(0.12, 0.6, t) * (1.0 - smoothstep(0.78, 1.0, t)) * (0.7 + rush[i] * 9.0)
		deep[i] *= 3.2 * sin(t * PI)
	_mix(b, water, 0.6)
	return _mix(b, deep, 0.6)

# The kraken's roar: an enormous low bellow, a rank of reeds sounding together like a
# great organ, rasping in its throat. The biggest sound there is.
func _s_kraken_roar() -> PackedFloat32Array:
	var n := _n(3.5)
	var b := PackedFloat32Array()
	b.resize(n)
	var grit := _lowpass(_noise(n, 2011), 60.0)
	var breath := _highpass(_lowpass(_noise(n, 2012), 1800.0), 300.0)
	var sub := _lowpass(_noise(n, 2013), 90.0)
	var ph := 0.0
	var fifth := 0.0
	for i in n:
		var t := float(i) / RATE
		var k := t / 3.5
		var f := 52.0 + 16.0 * sin(k * PI) - 14.0 * k * k + grit[i] * 30.0
		ph += TAU * f / RATE
		fifth += TAU * f * 1.498 / RATE
		var v := sin(ph) * 0.5 + sin(ph * 2.0) * 0.38 + sin(ph * 3.0) * 0.3 + sin(ph * 4.0) * 0.2 + sin(ph * 5.0) * 0.16 \
			+ sin(ph * 7.0) * 0.1 + sin(fifth) * 0.25 + sin(fifth * 2.0) * 0.14
		# The rasp: its throat flapping, some thirty times a second and never evenly.
		var rasp := 0.5 + 0.5 * pow(absf(sin(t * TAU * 14.0 + grit[i] * 8.0)), 0.6)
		var env := smoothstep(0.0, 0.25, t) * (1.0 - smoothstep(2.6, 3.5, t))
		# Driven hard, so it is flat-topped and harsh.
		b[i] = (clampf(v * rasp * 1.6, -1.0, 1.0) * 0.8 + breath[i] * rasp * 0.5 + sub[i] * 2.4) * env
	_lowpass(b, 2800.0)
	# As loud as a sound can be without breaking up: pressed against the ceiling.
	for i in n:
		b[i] = tanh(b[i] * 1.3) * 0.97
	return b

# An arm coming down: a heavy wet impact, and timber or stone cracking under it.
func _s_kraken_slam() -> PackedFloat32Array:
	var n := _n(1.2)
	var b := _env(_tone(n, 85.0, 26.0), 0.003, 5.0)
	_mix(b, _gain(_env(_lowpass(_noise(n, 2021), 320.0), 0.004, 6.0), 2.6), 1.0)
	# Wet: the slap of water and flesh.
	_mix(b, _env(_highpass(_lowpass(_noise(_n(0.5), 2022), 3200.0), 400.0), 0.004, 9.0), 0.7)
	# What was under it giving way: a few sharp breaks, close together.
	for k in 4:
		var crack := _env(_highpass(_noise(_n(0.05), 2023 + k), 1500.0), 0.0005, 90.0)
		_mix(crack, _env(_tone(_n(0.05), 900.0 - 150.0 * float(k), 300.0), 0.0005, 70.0), 0.6)
		_mix(b, crack, 0.75 - 0.12 * float(k), _n(0.012 + 0.045 * float(k) + 0.02 * float(k % 2)))
	return _gain(b, 0.9)

# The light in its eyes: a shriek of pain, high over a low moan.
func _s_kraken_blind() -> PackedFloat32Array:
	var n := _n(2.0)
	var b := PackedFloat32Array()
	b.resize(n)
	var rough := _lowpass(_noise(n, 2031), 90.0)
	var hiss := _highpass(_noise(n, 2032), 2500.0)
	var ph := 0.0
	var low := 0.0
	for i in n:
		var t := float(i) / float(n)
		# The shriek leaps up, wavers, and falls away.
		var f := lerpf(700.0, 1650.0, smoothstep(0.0, 0.12, t)) - 620.0 * smoothstep(0.35, 1.0, t) + 70.0 * sin(t * TAU * 13.0) + rough[i] * 900.0
		ph += TAU * f / RATE
		var cry := smoothstep(0.0, 0.05, t) * (1.0 - smoothstep(0.55, 0.95, t))
		var hi := (sin(ph) * 0.55 + sin(ph * 2.0) * 0.25 + sin(ph * 3.0) * 0.12 + hiss[i] * 0.12) * cry
		# The moan under it goes on after the shriek has gone.
		var fl := 74.0 - 22.0 * t + 5.0 * sin(t * TAU * 3.0)
		low += TAU * fl / RATE
		var lo := (sin(low) * 0.5 + sin(low * 2.0) * 0.3 + sin(low * 3.0) * 0.2) * sin(t * PI)
		b[i] = hi * 0.5 + lo * 0.6
	return b

# An arm cut through: a wet tearing, a snap, and what is left slopping back.
func _s_kraken_sever() -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(_n(1.0))
	var r := RandomNumberGenerator.new()
	r.seed = 2041
	# The tear: a run of wet rips.
	var at := 0.0
	while at < 0.32:
		var rip := _env(_lowpass(_noise(_n(0.03), r.randi()), r.randf_range(1200.0, 3000.0)), 0.0005, 110.0)
		_mix(b, rip, r.randf_range(0.5, 1.0), _n(at))
		at += r.randf_range(0.008, 0.03)
	var snap := _env(_tone(_n(0.25), 240.0, 60.0), 0.001, 22.0)
	_mix(snap, _env(_highpass(_noise(_n(0.08), 2042), 1000.0), 0.0005, 60.0), 1.0)
	_mix(b, snap, 1.0, _n(0.33))
	var slop := _env(_lowpass(_noise(_n(0.6), 2043), 700.0), 0.01, 7.0)
	for i in slop.size():
		slop[i] *= 0.6 + 0.4 * sin(float(i) / RATE * TAU * 21.0)
	_mix(b, slop, 1.6, _n(0.34))
	return _gain(b, 0.9)

# The kraken dying: a long falling moan that breaks up, and the sea closing over it.
func _s_kraken_die() -> PackedFloat32Array:
	var n := _n(6.0)
	var b := PackedFloat32Array()
	b.resize(n)
	var rough := _lowpass(_noise(n, 2051), 40.0)
	var gate := _lowpass(_noise(n, 2052), 9.0)
	var ph := 0.0
	var y := 0.0
	for i in n:
		var t := float(i) / float(n)
		var f := lerpf(96.0, 30.0, pow(t, 0.7)) + 6.0 * sin(t * TAU * 7.0) * (1.0 - t) + rough[i] * 40.0 * t
		ph += TAU * f / RATE
		var v := sin(ph) * 0.55 + sin(ph * 2.0) * 0.32 * (0.6 + 0.4 * sin(t * 37.0)) + sin(ph * 3.0) * 0.2 + sin(ph * 4.0) * 0.1
		# Breaking up: its voice cuts in and out, more and more toward the end.
		var broken := lerpf(1.0, clampf(0.5 + gate[i] * 30.0, 0.0, 1.0), smoothstep(0.35, 0.8, t))
		v *= broken * smoothstep(0.0, 0.06, t) * (1.0 - smoothstep(0.7, 1.0, t)) * 0.85
		# Going under: the water takes the top off the sound as it sinks.
		var a := 1.0 - exp(-TAU * lerpf(1800.0, 140.0, smoothstep(0.4, 0.95, t)) / RATE)
		y += a * (v - y)
		b[i] = y
	var sea := _lowpass(_noise(n, 2053), 300.0)
	for i in n:
		var t := float(i) / float(n)
		sea[i] *= 2.2 * smoothstep(0.45, 0.8, t) * (1.0 - smoothstep(0.88, 1.0, t))
	_mix(b, sea, 0.6)
	# The last of its air coming up.
	for k in 14:
		var bubble := _env(_tone(_n(0.11), 150.0 + 35.0 * float(k), 360.0 + 45.0 * float(k)), 0.003, 26.0)
		_mix(b, bubble, 0.16, _n(3.4 + 0.17 * float(k) + 0.05 * float(k % 3)))
	return b

# A page of the log turned: the sheet lifting, a flick at its corner, and it settling.
func _s_page_turn() -> PackedFloat32Array:
	var n := _n(0.5)
	var b := _noise(n, 2061)
	var flutter := _lowpass(_noise(n, 2062), 45.0)
	var y := 0.0
	for i in n:
		var t := float(i) / float(n)
		var a := 1.0 - exp(-TAU * (1500.0 + 3500.0 * sin(t * PI)) / RATE)
		y += a * (b[i] - y)
		b[i] = y * sin(pow(t, 0.7) * PI) * (0.55 + flutter[i] * 6.0) * 0.5
	_highpass(b, 900.0)
	_mix(b, _env(_highpass(_noise(_n(0.02), 2063), 2500.0), 0.0005, 180.0), 0.35, _n(0.06))
	return _mix(b, _env(_highpass(_lowpass(_noise(_n(0.06), 2064), 3000.0), 600.0), 0.002, 60.0), 0.4, _n(0.4))

# A pencil on paper: four strokes, each a dry grainy scratch, quickest in its middle.
func _s_pencil() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(_n(1.2))
	var starts := [0.03, 0.3, 0.52, 0.86]
	var lengths := [0.2, 0.15, 0.26, 0.22]
	for k in 4:
		var n := _n(lengths[k])
		var s := _noise(n, 2071 + k)
		var grain := _lowpass(_noise(n, 2081 + k), 220.0)
		var y := 0.0
		for i in n:
			var t := float(i) / float(n)
			var a := 1.0 - exp(-TAU * (2200.0 + 2600.0 * sin(t * PI)) / RATE)
			y += a * (s[i] - y)
			s[i] = y * sin(t * PI) * (0.45 + absf(grain[i]) * 5.0)
		_highpass(s, 1400.0)
		_mix(out, s, 0.5 if k % 2 == 0 else 0.4, _n(starts[k]))
		# The point touching down.
		_mix(out, _env(_tone(_n(0.02), 900.0, 500.0), 0.0005, 150.0), 0.12, _n(starts[k]))
	return out

# The Mary Ann's horn: a small boat's reed horn, one flat nasal note (higher and
# thinner than the foghorn).
func _s_boat_horn() -> PackedFloat32Array:
	var n := _n(1.6)
	var b := PackedFloat32Array()
	b.resize(n)
	var air := _lowpass(_noise(n, 2091), 1500.0)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		# It speaks a shade flat, comes up to its note, and sags as the air goes.
		var f := 233.0 * (1.0 - 0.02 * exp(-t * 18.0)) - 3.0 * smoothstep(1.2, 1.6, t)
		ph += TAU * f / RATE
		var v := sin(ph) * 0.45 + sin(ph * 2.0) * 0.18 + sin(ph * 3.0) * 0.3 + sin(ph * 4.0) * 0.08 + sin(ph * 5.0) * 0.16 + sin(ph * 7.0) * 0.07
		var env := smoothstep(0.0, 0.05, t) * (1.0 - smoothstep(1.35, 1.6, t))
		b[i] = (v * (0.94 + 0.06 * sin(t * TAU * 27.0)) * 0.62 + air[i] * 0.12) * env
	return _lowpass(b, 2400.0)

# Someone taken in the fog: a cry a long way off, cut short, and the rock giving it
# back once.
func _s_scream() -> PackedFloat32Array:
	var n := _n(0.6)
	var cry := PackedFloat32Array()
	cry.resize(n)
	var shake := _lowpass(_noise(n, 2101), 30.0)
	var ph := 0.0
	for i in n:
		var t := float(i) / float(n)
		var f := lerpf(430.0, 640.0, smoothstep(0.0, 0.3, t)) + 40.0 * t + shake[i] * 260.0
		ph += TAU * f / RATE
		# An open vowel. It does not die away: it stops.
		var v := sin(ph) * 0.5 + sin(ph * 2.0) * 0.34 + sin(ph * 3.0) * 0.26 + sin(ph * 4.0) * 0.08
		cry[i] = v * smoothstep(0.0, 0.08, t) * (1.0 - smoothstep(0.985, 1.0, t))
	# Far off: thin and dull.
	_highpass(_lowpass(cry, 1700.0), 300.0)
	var out := PackedFloat32Array()
	out.resize(_n(0.9))
	_mix(out, cry, 0.3)
	_mix(out, cry, 0.09, _n(0.14))
	return _mix(out, cry, 0.04, _n(0.27))

# ---- music ----

# ---- the cut scenes ----

# A mantel clock on the keepers' room wall: tick, tock, two seconds of it, the tock a
# shade lower, each a small wooden click with the case ringing after it.
func _s_clock_tick() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(_n(2.0))
	for k in 2:
		var f := 2100.0 if k == 0 else 1700.0
		var click := _env(_highpass(_noise(_n(0.03), 2101 + k), 1800.0), 0.0003, 190.0)
		_mix(click, _env(_tone(_n(0.12), f, f * 0.97), 0.0005, 60.0), 0.5)
		_mix(click, _env(_tone(_n(0.2), 310.0 if k == 0 else 262.0, 300.0 if k == 0 else 255.0), 0.001, 30.0), 0.35)
		_mix(out, click, 0.45, _n(0.02 + 1.0 * float(k)))
	return out

# One key of the keeper's typewriter: the slug on the platen and the lever falling back.
func _s_type_key() -> PackedFloat32Array:
	var n := _n(0.11)
	var b := _env(_highpass(_lowpass(_noise(n, 2111), 5200.0), 900.0), 0.0004, 85.0)
	_mix(b, _env(_tone(_n(0.05), 240.0, 150.0), 0.0005, 80.0), 0.7)
	_mix(b, _env(_highpass(_noise(_n(0.03), 2112), 2600.0), 0.0005, 140.0), 0.35, _n(0.045))
	return _gain(b, 0.6)

# What a page says when the worst of it is told: a struck low string, a sub under it,
# and a cold breath of air over the top that takes four seconds to go.
func _s_sting_deep() -> PackedFloat32Array:
	var n := _n(4.6)
	var out := _tone(n, 41.2, 38.9, 1)
	_mix(out, _tone(n, 61.7, 58.3, 1), 0.6)
	_mix(out, _tone(n, 43.6, 43.0), 0.5)
	var air := _highpass(_lowpass(_noise(n, 2121), 900.0), 300.0)
	for i in n:
		var t := float(i) / RATE
		var e := minf(1.0, t / 0.012) * exp(-t * 0.75)
		out[i] = out[i] * e * 0.55 + air[i] * smoothstep(0.0, 0.9, t) * exp(-t * 0.9) * 0.5
	_mix(out, _env(_tone(_n(0.5), 70.0, 30.0), 0.002, 9.0), 0.9)
	_mix(out, _env(_lowpass(_noise(_n(0.2), 2122), 500.0), 0.001, 30.0), 0.6)
	return _gain(out, 0.75)

# And when it turns: three notes of an open fifth and the octave coming up out of
# nothing, soft as a harmonium, with a little air in them.
func _s_sting_rise() -> PackedFloat32Array:
	var n := _n(5.0)
	var out := PackedFloat32Array()
	out.resize(n)
	var notes := [146.8, 220.0, 293.7, 440.0]
	for k in notes.size():
		var f: float = notes[k]
		var v := _tone(n, f, f, 1)
		_mix(v, _tone(n, f * 1.003, f * 1.003), 0.5)
		var from := 0.35 * float(k)
		for i in n:
			var t := float(i) / RATE
			v[i] *= smoothstep(from, from + 1.2, t) * (1.0 - smoothstep(3.2, 5.0, t))
		_mix(out, v, 0.22 - 0.03 * float(k))
	var air := _highpass(_lowpass(_noise(n, 2131), 2400.0), 1200.0)
	for i in n:
		var t := float(i) / RATE
		out[i] += air[i] * smoothstep(0.0, 2.0, t) * (1.0 - smoothstep(2.5, 5.0, t)) * 0.05
	return out

# The kirk doors shut and the bar dropped into its irons: a heavy oak boom that rings
# in the nave, then the iron.
func _s_door_slam() -> PackedFloat32Array:
	var n := _n(2.4)
	var out := PackedFloat32Array()
	out.resize(n)
	_mix(out, _env(_tone(_n(1.2), 78.0, 46.0), 0.002, 5.0), 1.0)
	_mix(out, _env(_tone(_n(0.7), 131.0, 117.0), 0.001, 9.0), 0.5)
	_mix(out, _env(_lowpass(_noise(_n(0.25), 2141), 1100.0), 0.0005, 26.0), 0.9)
	# The nave answering.
	var room := _lowpass(_noise(_n(2.0), 2142), 420.0)
	for i in room.size():
		var t := float(i) / RATE
		room[i] *= smoothstep(0.0, 0.08, t) * exp(-t * 2.6)
	_mix(out, room, 0.5, _n(0.03))
	# The bar.
	var at := _n(0.62)
	_mix(out, _env(_tone(_n(0.5), 96.0, 80.0), 0.001, 12.0), 0.7, at)
	_mix(out, _env(_tone(_n(0.4), 1180.0, 1160.0), 0.0005, 22.0), 0.12, at)
	_mix(out, _env(_tone(_n(0.3), 1730.0, 1710.0), 0.0005, 30.0), 0.07, at)
	_mix(out, _env(_highpass(_noise(_n(0.05), 2143), 1500.0), 0.0005, 110.0), 0.4, at)
	return _gain(out, 0.6)

# A stroke of the pencil on the tally: one short dry scratch.
func _s_tally() -> PackedFloat32Array:
	var n := _n(0.16)
	var s := _noise(n, 2151)
	var grain := _lowpass(_noise(n, 2152), 240.0)
	var y := 0.0
	for i in n:
		var t := float(i) / float(n)
		var a := 1.0 - exp(-TAU * (2000.0 + 3000.0 * sin(t * PI)) / RATE)
		y += a * (s[i] - y)
		s[i] = y * sin(t * PI) * (0.45 + absf(grain[i]) * 5.0)
	_highpass(s, 1400.0)
	return _gain(_mix(s, _env(_tone(_n(0.02), 900.0, 500.0), 0.0005, 150.0), 0.2), 0.6)

# ---- the video recorder ----

# What's on a tape before there's anything on it: hiss, never quite even, and the mains.
# (Taken round twice, so that the end runs on into the beginning with no join to hear.)
func _s_tape_hiss() -> PackedFloat32Array:
	var n := _n(6.0)
	var once := _noise(n, 3001)
	var twice := once.duplicate()
	twice.append_array(once)
	var b := _highpass(twice, 1400.0).slice(n)
	for i in n:
		var t := TAU * float(i) / float(n)
		b[i] *= 1.0 + 0.10 * sin(t * 2.0 + 0.7) + 0.08 * sin(t * 5.0 + 2.1)
	_mix(b, _tone(n, 50.0, 50.0), 0.035)
	_mix(b, _tone(n, 100.0, 100.0), 0.03)
	_mix(b, _tone(n, 150.0, 150.0), 0.02)
	return _gain(b, 0.55)

# The tracking gone: what the heads make of the picture comes through with the sound,
# fifty times a second.
func _s_tape_buzz() -> PackedFloat32Array:
	var n := _n(1.2)
	var b := _noise(n, 3003)
	var turn := _n(1.0) / 50
	for i in n:
		var at := float(i % turn) / float(turn)
		b[i] = exp(-at * 24.0) * (0.8 + 0.5 * b[i]) - exp(-fposmod(at - 0.5, 1.0) * 40.0) * 0.4
	return _gain(_seamless(_highpass(_lowpass(b, 3600.0), 220.0), 0.2), 0.8)

# Something dropping home inside a plastic box: a thud, the box's own two notes, the click
# of the catch, and the lid after it.
func _clunk(seed_value: int, deep: float) -> PackedFloat32Array:
	var n := _n(0.3)
	var b := _env(_tone(n, deep, deep * 0.6), 0.001, 24.0)
	_mix(b, _env(_tone(n, 465.0, 430.0), 0.0006, 42.0), 0.45)
	_mix(b, _env(_tone(n, 1180.0, 1120.0), 0.0004, 70.0), 0.32)
	_mix(b, _env(_lowpass(_noise(n, seed_value), 2200.0), 0.0006, 44.0), 1.3)
	_mix(b, _env(_highpass(_noise(_n(0.03), seed_value + 1), 2200.0), 0.0003, 160.0), 0.4)
	_mix(b, _env(_highpass(_noise(_n(0.03), seed_value + 2), 1500.0), 0.0003, 170.0), 0.4, _n(0.055))
	return b

# A cassette going in: pushed, taken off you, let down with a clunk, and the motor running
# up till the heads have hold of it.
func _s_tape_in() -> PackedFloat32Array:
	var n := _n(1.9)
	var b := PackedFloat32Array()
	b.resize(n)
	_mix(b, _env(_highpass(_lowpass(_noise(_n(0.2), 3010), 2600.0), 450.0), 0.03, 20.0), 0.7)
	_mix(b, _clunk(3011, 118.0), 0.8, _n(0.28))
	var run := _n(1.0)
	var motor := _tone(run, 62.0, 138.0, 1)
	_mix(motor, _tone(run, 430.0, 1020.0), 0.22)
	_mix(motor, _tone(run, 645.0, 1530.0), 0.10)
	_mix(motor, _lowpass(_noise(run, 3012), 1300.0), 1.1)
	for i in run:
		var k := float(i) / float(run)
		# (A beat in it: the reel's a little out of true.)
		motor[i] *= smoothstep(0.0, 0.2, k) * (1.0 - smoothstep(0.75, 1.0, k)) * (0.85 + 0.15 * sin(TAU * 13.0 * k))
	_mix(b, motor, 0.26, _n(0.42))
	_mix(b, _clunk(3014, 165.0), 0.6, _n(1.3))
	return _gain(b, 0.5)

# One of its keys: pause, or off it again.
func _s_tape_key() -> PackedFloat32Array:
	return _gain(_clunk(3020, 150.0), 0.42)

## The score (audio/music_*.ogg, made by art/source/music/build_music.py): the piece's
## level, and whether it loops.
## (Raised at v1.1.1: the score measured 5 to 9 dB under the sea and wind, and could not
## be heard. The days stay under the nights, but both now stand clear of the weather.)
const MUSIC := {
	"title": [-1.0, true], "day": [-6.0, true], "night": [-2.5, true], "finale": [-1.0, true],
	"chapter_end": [-2.0, false], "game_over": [-2.0, false],
	"harbour_day": [-6.0, true], "harbour_night": [-2.5, true], "ending": [-2.0, false],
	"credits": [-2.0, false],
}
## A piece fades in from here, not from silence: a fade in decibels spends most of its
## time below hearing.
const MUSIC_FROM := -28.0

var _music: Array[AudioStreamPlayer] = []
var _music_on := 0
var _music_key := ""

## Crossfade to a piece over `fade` seconds ("" for silence). Asking for what's already
## playing does nothing.
func music(key: String, fade: float = 3.0) -> void:
	if key == _music_key:
		return
	_music_key = key
	if _music.is_empty():
		for i in 2:
			var p := AudioStreamPlayer.new()
			p.bus = "Music"
			p.process_mode = Node.PROCESS_MODE_ALWAYS
			add_child(p)
			_music.append(p)
	var old := _music[_music_on]
	if old.playing:
		var tw := create_tween()
		tw.tween_property(old, "volume_db", -60.0, fade)
		tw.tween_callback(old.stop)
	if key == "" or not MUSIC.has(key):
		return
	var path := "res://audio/music_%s.ogg" % key
	if not ResourceLoader.exists(path):
		return
	var stream = load(path)
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = bool(MUSIC[key][1])
	_music_on = 1 - _music_on
	var p := _music[_music_on]
	p.stream = stream
	p.volume_db = MUSIC_FROM
	p.play()
	var t2 := create_tween()
	t2.tween_property(p, "volume_db", float(MUSIC[key][0]), maxf(fade, 0.05))

## What's playing ("" for nothing).
func music_now() -> String:
	return _music_key

# ---- what lives here ----

# A voice through a throat: a buzzing source (a run of harmonics) with two resonances
# riding on it. `f` and `loud` are curves of [time 0..1, value].
func _voice(seconds: float, f: Array, loud: Array, f1: float, f2: float, rough: float, seed_value: int) -> PackedFloat32Array:
	var n := _n(seconds)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	var flutter := 0.0
	for i in n:
		var t := float(i) / float(n)
		flutter = flutter * 0.996 + r.randf_range(-1.0, 1.0) * 0.004
		var hz := _curve(f, t) * (1.0 + flutter * rough)
		ph += TAU * hz / RATE
		var v := 0.0
		for h in range(1, 13):
			var at := hz * float(h)
			if at > RATE * 0.45:
				break
			# How near this harmonic is to either resonance.
			var g := exp(-pow((at - f1) / (f1 * 0.28), 2.0)) + 0.7 * exp(-pow((at - f2) / (f2 * 0.2), 2.0)) + 0.06 / float(h)
			v += sin(ph * float(h)) * g
		v += r.randf_range(-1.0, 1.0) * 0.10 * rough
		out[i] = v * _curve(loud, t) * 0.4
	return out

static func _curve(points: Array, t: float) -> float:
	for k in range(1, points.size()):
		if t <= float(points[k][0]):
			var a: Array = points[k - 1]
			var b: Array = points[k]
			return lerpf(float(a[1]), float(b[1]), smoothstep(0.0, 1.0, (t - float(a[0])) / maxf(0.0001, float(b[0]) - float(a[0]))))
	return float(points[-1][1])

# Two or three syllables of somebody talking in the next room: each an open vowel with
# its own two resonances, run together, and the top taken off.
func _murmurs(hz: float, seed_value: int) -> PackedFloat32Array:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	var out := PackedFloat32Array()
	out.resize(_n(0.62))
	var at := 0.0
	var wide := 1.16 if hz > 150.0 else 1.0
	for k in 3:
		var v: Array = [[620.0, 1180.0], [430.0, 1850.0], [480.0, 900.0], [330.0, 760.0], [560.0, 1600.0]][r.randi() % 5]
		var dur := r.randf_range(0.11, 0.19)
		var f := hz * r.randf_range(0.93, 1.12) * (1.0 - 0.05 * float(k))
		var b := _voice(dur, [[0.0, f * 0.96], [0.35, f * 1.05], [1.0, f * 0.9]], [[0.0, 0.0], [0.22, 1.0], [0.65, 0.8], [1.0, 0.0]], float(v[0]) * wide, float(v[1]) * wide, 0.7, seed_value * 7 + k)
		_mix(out, b, r.randf_range(0.7, 1.0), _n(at))
		at += dur * r.randf_range(0.86, 1.15)
	return _gain(_lowpass(out, 1900.0), 0.9)

func _s_murmur_low1() -> PackedFloat32Array:
	return _murmurs(112.0, 1301)

func _s_murmur_high1() -> PackedFloat32Array:
	return _murmurs(196.0, 1311)

func _s_murmur_low2() -> PackedFloat32Array:
	return _murmurs(118.0, 1302)

func _s_murmur_high2() -> PackedFloat32Array:
	return _murmurs(205.0, 1312)

func _s_murmur_low3() -> PackedFloat32Array:
	return _murmurs(106.0, 1303)

func _s_murmur_high3() -> PackedFloat32Array:
	return _murmurs(188.0, 1313)

func _s_murmur_low4() -> PackedFloat32Array:
	return _murmurs(122.0, 1304)

func _s_murmur_high4() -> PackedFloat32Array:
	return _murmurs(212.0, 1314)

# Something heard from a long way off: the top gone, and the cliffs giving it back.
func _far(b: PackedFloat32Array, cutoff: float, wet: float) -> PackedFloat32Array:
	var dry := _lowpass(b, cutoff)
	var out := PackedFloat32Array()
	out.resize(b.size() + _n(1.1))
	_mix(out, dry, 1.0)
	for e: Array in [[0.11, 0.5], [0.19, 0.38], [0.31, 0.28], [0.47, 0.2], [0.68, 0.13], [0.93, 0.08]]:
		_mix(out, _lowpass(dry, cutoff * 0.6), wet * float(e[1]), _n(float(e[0])))
	return out

# Gannets: a hard rolling "urrah, urrah".
func _s_gannet() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(_n(1.3))
	for k in 3:
		_mix(out, _voice(0.3, [[0.0, 330.0], [0.4, 420.0], [1.0, 300.0]], [[0.0, 0.0], [0.15, 1.0], [0.7, 0.8], [1.0, 0.0]], 1150.0, 2300.0, 5.0, 1200 + k), 0.9 - 0.15 * float(k), _n(0.38 * float(k)))
	return _far(out, 3200.0, 0.4)

# A puffin in its burrow: a low, creaky, put-upon "aaarrr".
func _s_puffin() -> PackedFloat32Array:
	var b := _voice(1.5, [[0.0, 96.0], [0.3, 124.0], [0.65, 112.0], [1.0, 82.0]], [[0.0, 0.0], [0.1, 0.8], [0.35, 1.0], [0.5, 0.45], [0.65, 0.9], [1.0, 0.0]], 480.0, 1150.0, 3.0, 1210)
	return _gain(_lowpass(b, 2400.0), 0.6)

# Grey seals singing: a long hollow note that climbs and slides away.
func _s_seal() -> PackedFloat32Array:
	var b := _voice(3.0, [[0.0, 165.0], [0.25, 285.0], [0.5, 330.0], [0.75, 270.0], [1.0, 175.0]], [[0.0, 0.0], [0.18, 0.7], [0.5, 1.0], [0.8, 0.6], [1.0, 0.0]], 420.0, 860.0, 1.6, 1220)
	return _gain(_far(b, 1500.0, 0.8), 1.1)

# A porpoise's breath: a short hard puff.
func _s_porpoise_blow() -> PackedFloat32Array:
	var b := _env(_lowpass(_highpass(_noise(_n(0.45), 1230), 500.0), 3000.0), 0.015, 11.0)
	_mix(b, _env(_lowpass(_noise(_n(0.4), 1231), 900.0), 0.05, 9.0), 0.4, _n(0.12))
	return _gain(b, 1.3)

# A whale's: a great slow gust, and the breath drawn back in after it.
func _s_whale_blow() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(_n(2.6))
	_mix(out, _env(_lowpass(_highpass(_noise(_n(1.5), 1240), 160.0), 1500.0), 0.05, 3.2), 1.6)
	_mix(out, _env(_lowpass(_noise(_n(1.2), 1241), 260.0), 0.08, 3.0), 1.6)
	_mix(out, _env(_highpass(_lowpass(_noise(_n(0.9), 1242), 1100.0), 420.0), 0.4, 4.0), 0.5, _n(1.35))
	return _far(out, 1700.0, 0.5)

# A bubble closing: the falling-in "bloop" that makes a splash a splash.
func _bubble(f0: float, f1: float, seconds: float) -> PackedFloat32Array:
	return _env(_tone(_n(seconds), f0, f1), 0.004, 5.0 / seconds)

func _s_fish_jump() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(_n(0.7))
	_mix(out, _env(_highpass(_lowpass(_noise(_n(0.35), 1250), 5200.0), 900.0), 0.004, 16.0), 0.9)
	_mix(out, _bubble(420.0, 900.0, 0.09), 0.45, _n(0.05))
	_mix(out, _bubble(650.0, 1300.0, 0.06), 0.3, _n(0.13))
	_mix(out, _env(_highpass(_lowpass(_noise(_n(0.4), 1251), 3000.0), 700.0), 0.03, 10.0), 0.35, _n(0.16))
	return out

# A flock getting up: a clatter of wingbeats, each its own pace, thinning out.
func _s_wings() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(_n(2.2))
	var r := RandomNumberGenerator.new()
	r.seed = 1260
	for bird in 9:
		var t := r.randf_range(0.0, 0.5)
		var beat := r.randf_range(0.085, 0.13)
		var g := r.randf_range(0.3, 0.7)
		while t < 2.0 and g > 0.03:
			_mix(out, _env(_lowpass(_highpass(_noise(_n(0.07), 1300 + bird), 300.0), r.randf_range(1400.0, 2600.0)), 0.012, 42.0), g, _n(t))
			t += beat * r.randf_range(0.94, 1.08)
			g *= 0.9
	return _gain(out, 1.5)

# A curlew over the shore: slow rising notes, then the long bubbling trill.
func _s_curlew() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(_n(4.4))
	var t := 0.0
	for k in 3:
		_mix(out, _whistle(0.55, 1050.0 + 60.0 * float(k), 1850.0 + 90.0 * float(k), 0.35), 0.5, _n(t))
		t += 0.68
	for k in 16:
		var f := 1750.0 + 260.0 * sin(float(k) / 15.0 * PI)
		_mix(out, _whistle(0.105, f, f * 1.22, 0.5), 0.42 * (1.0 - float(k) / 22.0), _n(t))
		t += 0.118
	return _far(out, 3400.0, 0.55)

# One whistled note, sliding from f0 to f1.
func _whistle(seconds: float, f0: float, f1: float, bend: float) -> PackedFloat32Array:
	var n := _n(seconds)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / float(n)
		ph += TAU * lerpf(f0, f1, pow(t, 1.0 + bend)) / RATE
		out[i] = (sin(ph) + 0.16 * sin(ph * 2.0)) * sin(PI * t)
	return out

# Oystercatchers: quick piping "kleep, kleep, kleep-kleep-kleep".
func _s_oystercatcher() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(_n(1.9))
	var at := [0.0, 0.28, 0.54, 0.72, 0.88, 1.03, 1.17, 1.3]
	for k in at.size():
		_mix(out, _whistle(0.12, 2500.0 + 80.0 * float(k % 2), 3350.0, -0.4), 0.42 - 0.03 * float(k), _n(at[k]))
	return _far(out, 5200.0, 0.4)

# ---- the place ----

# Water at the foot of a wall: slaps, gulps and trickles, never two the same.
func _s_lap() -> PackedFloat32Array:
	var n := _n(12.0)
	var out := _gain(_lowpass(_noise(n, 1400), 420.0), 0.10)
	var r := RandomNumberGenerator.new()
	r.seed = 1401
	var t := 0.2
	var k := 0
	while t < 10.6:
		var g := r.randf_range(0.35, 1.0)
		_mix(out, _env(_highpass(_lowpass(_noise(_n(0.5), 1410 + k), r.randf_range(900.0, 2200.0)), 180.0), r.randf_range(0.03, 0.09), 9.0), 0.55 * g, _n(t))
		for b in r.randi_range(1, 4):
			var f := r.randf_range(260.0, 760.0)
			_mix(out, _bubble(f, f * r.randf_range(1.4, 2.0), r.randf_range(0.05, 0.12)), 0.16 * g, _n(t + r.randf_range(0.04, 0.45)))
		t += r.randf_range(0.45, 1.35)
		k += 1
	return _seamless(out, 0.8)

# A slack halyard on a mast in the wind: tink, tink-tink.
func _s_halyard() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(_n(2.6))
	var r := RandomNumberGenerator.new()
	r.seed = 1500
	for t: float in [0.0, 0.42, 0.58, 1.1, 1.62, 1.75]:
		var g := r.randf_range(0.35, 1.0)
		var f := 1480.0 * r.randf_range(0.985, 1.015)
		for h: Array in [[1.0, 1.0, 9.0], [2.76, 0.5, 14.0], [5.4, 0.22, 24.0]]:
			_mix(out, _env(_tone(_n(0.5), f * float(h[0]), f * float(h[0])), 0.001, float(h[2])), 0.2 * g * float(h[1]), _n(t))
		_mix(out, _env(_highpass(_noise(_n(0.03), 1501), 2500.0), 0.001, 120.0), 0.25 * g, _n(t))
	return _far(out, 5200.0, 0.25)

# A boat easing on her ropes: wet rope and old timber, a run of tiny catches.
func _s_rope_creak() -> PackedFloat32Array:
	var n := _n(1.7)
	var out := PackedFloat32Array()
	out.resize(n)
	var r := RandomNumberGenerator.new()
	r.seed = 1510
	var t := 0.05
	while t < 1.45:
		var p := t / 1.5
		var g := sin(PI * p)
		var f := lerpf(230.0, 330.0, p)
		_mix(out, _env(_tone(_n(0.05), f, f * 0.9, 1), 0.001, 70.0), 0.30 * g, _n(t))
		_mix(out, _env(_tone(_n(0.04), f * 3.1, f * 2.9), 0.001, 95.0), 0.14 * g, _n(t))
		t += lerpf(0.034, 0.012, sin(PI * p)) * r.randf_range(0.85, 1.2)
	return _gain(_lowpass(out, 2600.0), 1.1)

# Far out in the fog, something that isn't a ship.
func _s_far_moan() -> PackedFloat32Array:
	var b := _voice(4.6, [[0.0, 44.0], [0.3, 62.0], [0.55, 57.0], [0.8, 71.0], [1.0, 40.0]], [[0.0, 0.0], [0.25, 0.8], [0.6, 1.0], [1.0, 0.0]], 170.0, 390.0, 2.6, 1520)
	return _gain(_far(b, 620.0, 1.0), 0.8)

# ---- fishing ----

# The rod's swish and the reel's spool running out after it.
func _s_cast() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(_n(1.5))
	var n := _n(0.34)
	var w := _highpass(_noise(n, 1600), 700.0)
	var held := 0.0
	for i in n:
		var t := float(i) / float(n)
		held += (w[i] - held) * (0.10 + 0.5 * sin(PI * t))
		w[i] = held * pow(sin(PI * t), 2.0)
	_mix(out, w, 1.0)
	var run := _highpass(_lowpass(_noise(_n(1.1), 1601), 5200.0), 1700.0)
	for i in run.size():
		var t := float(i) / RATE
		run[i] *= (1.0 - t / 1.1) * (0.5 + 0.5 * sin(TAU * t * lerpf(85.0, 40.0, t / 1.1))) * minf(1.0, t * 14.0)
	_mix(out, run, 0.34, _n(0.24))
	return out

# One turn of the handle: the pawl ticking over the gear.
func _s_reel() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(_n(0.34))
	for k in 7:
		_mix(out, _env(_highpass(_noise(_n(0.02), 1610 + k % 3), 2200.0), 0.001, 190.0), 0.42, _n(0.045 * float(k)))
		_mix(out, _env(_tone(_n(0.03), 2350.0, 2200.0), 0.001, 150.0), 0.14, _n(0.045 * float(k)))
	return out

# Line torn off the reel: the ratchet screaming.
func _s_drag() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(_n(0.62))
	var t := 0.0
	var k := 0
	while t < 0.56:
		_mix(out, _env(_highpass(_noise(_n(0.012), 1620 + k % 5), 1800.0), 0.0008, 260.0), 0.5, _n(t))
		_mix(out, _env(_tone(_n(0.015), 2900.0, 2700.0, 1), 0.0008, 240.0), 0.16, _n(t))
		t += 0.0115
		k += 1
	return out

# The lead going in.
func _s_plop() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(_n(0.5))
	_mix(out, _env(_highpass(_lowpass(_noise(_n(0.12), 1630), 4200.0), 800.0), 0.002, 34.0), 0.5)
	_mix(out, _bubble(300.0, 820.0, 0.13), 0.7, _n(0.03))
	_mix(out, _bubble(520.0, 1100.0, 0.07), 0.3, _n(0.16))
	return out

# A stout post broken off: a crack like a shot, the fibres going, the length of it
# thumping down after.
func _s_post_snap() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(_n(0.9))
	_mix(out, _env(_noise(_n(0.06), 2101), 0.0004, 70.0), 1.0)
	_mix(out, _env(_tone(_n(0.16), 240.0, 95.0), 0.001, 26.0), 0.9)
	for k in 5:
		_mix(out, _env(_highpass(_noise(_n(0.04), 2110 + k), 900.0), 0.0004, 110.0), 0.5 - 0.07 * float(k), _n(0.03 + 0.028 * float(k) + 0.01 * float((k * 3) % 4)))
	_mix(out, _env(_tone(_n(0.3), 105.0, 58.0), 0.002, 14.0), 0.7, _n(0.42))
	_mix(out, _env(_lowpass(_noise(_n(0.2), 2120), 700.0), 0.002, 22.0), 0.4, _n(0.42))
	return _gain(out, 1.0)

# A little musical box, wound down long ago: three notes, each a hair flat, over a low
# one that holds.
func _chimes(notes: Array, every: float, ring: float, seed_value: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(_n(every * float(notes.size()) + ring))
	for k in notes.size():
		var f: float = notes[k]
		var at := _n(every * float(k) + 0.012 * float((k * 7 + seed_value) % 3))
		_mix(out, _env(_tone(_n(ring), f, f * 0.9985), 0.002, 3.2), 0.34, at)
		_mix(out, _env(_tone(_n(ring), f * 2.004, f * 2.0), 0.001, 5.5), 0.13, at)
		_mix(out, _env(_tone(_n(ring * 0.5), f * 5.43, f * 5.42), 0.0008, 13.0), 0.07, at)
		_mix(out, _env(_highpass(_noise(_n(0.012), 2200 + seed_value + k), 3000.0), 0.0004, 240.0), 0.05, at)
	return out

func _s_find() -> PackedFloat32Array:
	var b := _chimes([587.3, 698.5, 880.0], 0.17, 1.9, 1)
	return _mix(b, _env(_tone(_n(2.2), 146.8, 146.4), 0.03, 1.7), 0.22)

func _s_earned() -> PackedFloat32Array:
	var b := _chimes([440.0, 659.3], 0.13, 1.6, 4)
	return _mix(b, _env(_tone(_n(1.6), 110.0, 109.7), 0.02, 2.2), 0.20)

func _s_find_near() -> PackedFloat32Array:
	# Hardly there: a wet finger on the rim of a glass.
	var n := _n(1.6)
	var b := PackedFloat32Array()
	b.resize(n)
	for p: Array in [[1174.7, 0.20, 4.6], [1760.0, 0.10, 5.3], [2349.3, 0.05, 6.1]]:
		var t := _tone(n, p[0], float(p[0]) * 1.001)
		for i in n:
			var u := float(i) / float(n)
			t[i] *= pow(sin(PI * u), 1.6) * (0.75 + 0.25 * sin(TAU * float(p[2]) * float(i) / RATE))
		_mix(b, t, p[1])
	return b

func _s_find_set() -> PackedFloat32Array:
	var b := _chimes([293.7, 440.0, 587.3, 698.5, 880.0, 1174.7], 0.15, 2.8, 2)
	_mix(b, _env(_tone(_n(3.2), 73.4, 73.2), 0.04, 1.1), 0.30)
	return _mix(b, _env(_tone(_n(3.0), 146.8, 146.4), 0.03, 1.3), 0.24, _n(0.45))

# A hinge that's rusted: it sticks and lets go, sticks and lets go, faster as it gives,
# and the door knocks home.
func _s_door_creak() -> PackedFloat32Array:
	var n := _n(1.25)
	var b := PackedFloat32Array()
	b.resize(_n(1.55))
	var ph := 0.0
	var r := RandomNumberGenerator.new()
	r.seed = 2301
	var wob := _lowpass(_noise(n, 2302), 9.0)
	var y1 := 0.0
	var y2 := 0.0
	for i in n:
		var t := float(i) / float(n)
		var f := 38.0 + 74.0 * t + 420.0 * wob[i] * (0.3 + 0.7 * t)
		ph += maxf(f, 14.0) / RATE
		var kick := 0.0
		if ph >= 1.0:
			ph -= 1.0
			kick = r.randf_range(0.6, 1.0)
		# (Each let-go rings the hinge: a pole at the pitch it squeals at.)
		var w := TAU * (760.0 + 520.0 * t + 1500.0 * wob[i]) / RATE
		var y := kick + 2.0 * 0.985 * cos(w) * y1 - 0.985 * 0.985 * y2
		y2 = y1
		y1 = y
		b[i] = y * 0.10 * sin(pow(t, 0.8) * PI)
	_mix(b, _env(_lowpass(_noise(_n(0.25), 2303), 420.0), 0.002, 22.0), 0.9, _n(1.16))
	return _mix(b, _env(_tone(_n(0.25), 92.0, 60.0), 0.002, 18.0), 0.7, _n(1.16))

# Three men singing low in a stone room: a held note with a fifth over it, and one voice
# going up two steps and down again, over and over. It joins its own end.
func _s_chant() -> PackedFloat32Array:
	var n := _n(12.0)
	var b := PackedFloat32Array()
	b.resize(n)
	var steps := [98.0, 98.0, 110.0, 116.5, 110.0, 98.0]
	var ph := [0.0, 0.0, 0.0, 0.0]
	var f := 98.0
	var dur := float(n) / float(RATE)
	for i in n:
		var t := float(i) / float(RATE)
		var s := t / dur * float(steps.size())
		f = lerpf(f, steps[int(s) % steps.size()], 0.00035)
		var breath := 0.55 + 0.45 * sin(PI * fposmod(s, 1.0))
		var wob := 1.0 + 0.004 * sin(TAU * 4.0 * t)
		var y := 0.0
		for v in 4:
			var hz: float = [98.0, 98.5, 147.0, f][v] * wob
			hz = roundf(hz * dur) / dur if v < 3 else hz
			ph[v] = fposmod(ph[v] + hz / float(RATE), 1.0)
			var a: float = ph[v] * TAU
			# "O": strong low partials, a hump near 500 Hz.
			y += (sin(a) + 0.62 * sin(2.0 * a) + 0.45 * sin(3.0 * a) + 0.42 * sin(4.0 * a) + 0.28 * sin(5.0 * a) + 0.10 * sin(6.0 * a)) * ([0.30, 0.24, 0.20, 0.34 * breath][v] as float)
		b[i] = y * 0.16
	# The ends run into each other.
	var m := _n(0.6)
	for i in m:
		var u := float(i) / float(m)
		b[i] = b[i] * u + b[n - m + i] * (1.0 - u)
	b.resize(n - m)
	return _lowpass(b, 1100.0)

func _s_drip() -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(_n(0.7))
	_mix(b, _env(_tone(_n(0.07), 760.0, 1750.0), 0.001, 48.0), 0.5)
	_mix(b, _env(_tone(_n(0.09), 1250.0, 2350.0), 0.001, 60.0), 0.22, _n(0.018))
	_mix(b, _env(_tone(_n(0.06), 700.0, 1600.0), 0.001, 50.0), 0.12, _n(0.21))
	return _mix(b, _env(_tone(_n(0.06), 690.0, 1500.0), 0.001, 55.0), 0.05, _n(0.43))

func _s_line_snap() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(_n(0.7))
	_mix(out, _env(_highpass(_noise(_n(0.05), 1640), 1500.0), 0.0005, 90.0), 1.0)
	_mix(out, _env(_tone(_n(0.5), 620.0, 190.0), 0.001, 9.0), 0.4)
	_mix(out, _env(_tone(_n(0.4), 1240.0, 420.0), 0.001, 14.0), 0.18)
	return out

# A fish on the stones: wet slaps, quicker and quicker, then slower.
func _s_fish_flap() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(_n(1.2))
	var at := [0.0, 0.15, 0.26, 0.35, 0.45, 0.60, 0.84]
	for k in at.size():
		_mix(out, _env(_lowpass(_highpass(_noise(_n(0.09), 1650 + k), 160.0), 1900.0), 0.002, 42.0), 0.8 - 0.07 * float(k), _n(at[k]))
		_mix(out, _env(_tone(_n(0.05), 170.0, 95.0), 0.001, 55.0), 0.4, _n(at[k]))
	return _gain(out, 1.2)
