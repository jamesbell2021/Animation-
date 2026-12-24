extends Node
## Autoload "Sfx": retro sound effects synthesised at startup (no audio files).
## Positional sounds are just quieter the further they are from the camera: cheap and readable.

const RATE := 22050
const VOICES := 24

var listener := Vector2.ZERO
var hear_radius := 900.0
var master := 0.8

var _streams := {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _rng := RandomNumberGenerator.new()
## Per-sound loudness and how far away it can be heard (cannons carry right across the bay).
const GAIN := {"cannon": 2.0, "boom": 1.6, "roar": 1.4}
const REACH := {"cannon": 1500.0, "boom": 1300.0, "thunder": 99999.0, "roar": 1500.0}


func _ready() -> void:
	_rng.seed = 1234
	# Cannon: a sharp crack, a deep chest-thump and a long rolling rumble with an echo off the
	# water, soft-clipped (tanh) so it sounds as loud as possible without distorting harshly.
	_streams["cannon"] = _make(1.3, func(t: float, _i: int) -> float:
		var crack := _noise() * exp(-t * 38.0) * 1.4
		var thump := sin(t * TAU * (62.0 - t * 40.0)) * exp(-t * 5.0) * 1.3
		var body := _lp_noise(0.18) * exp(-t * 4.5) * 1.1
		var rumble := _lp_noise(0.05) * exp(-t * 2.2) * 0.9 * minf(1.0, t * 12.0)
		var te := t - 0.16
		var echo := (_lp_noise(0.12) * exp(-te * 6.0) * 0.45) if te > 0.0 else 0.0
		return tanh((crack + thump + body + rumble + echo) * 1.6))
	_streams["splash"] = _make(0.5, func(t, i): return _lp_noise(0.25) * exp(-t * 6.0) * (1.0 - exp(-t * 60.0)) * 0.7)
	_streams["hit"] = _make(0.3, func(t, i): return (_noise() * 0.6 + _sq(t, 90.0 - t * 150.0) * 0.5) * exp(-t * 14.0))
	_streams["thud"] = _make(0.2, func(t, i): return sin(t * TAU * 60.0) * exp(-t * 20.0))
	_streams["boom"] = _make(1.1, func(t, i): return (_lp_noise(0.15) * 1.2 + sin(t * TAU * (55.0 - t * 30.0)) * 0.7) * exp(-t * 3.5))
	_streams["coin"] = _make(0.22, func(t, i): return _sq(t, 988.0 if t < 0.07 else 1319.0) * 0.35 * exp(-t * 8.0))
	_streams["power"] = _make(0.45, func(t, i): return _sq(t, [523.0, 659.0, 784.0, 1047.0][mini(int(t / 0.09), 3)]) * 0.3 * exp(-t * 3.0))
	_streams["bell"] = _make(1.2, func(t, i): return (sin(t * TAU * 880.0) + 0.5 * sin(t * TAU * 1320.0 * 1.01) + 0.25 * sin(t * TAU * 2200.0)) * 0.35 * exp(-t * 3.0))
	_streams["sink"] = _make(1.4, func(t, i): return (_lp_noise(0.08) * 0.8 + sin(t * TAU * (220.0 - t * 140.0 + sin(t * 40.0) * 20.0)) * 0.25) * exp(-t * 1.8))
	_streams["upgrade"] = _make(0.5, func(t, i): return _sq(t, [392.0, 523.0, 659.0, 784.0, 1047.0][mini(int(t / 0.07), 4)]) * 0.3 * exp(-t * 2.5))
	_streams["blip"] = _make(0.06, func(t, i): return _sq(t, 660.0) * 0.25)
	_streams["count"] = _make(0.25, func(t, i): return _sq(t, 440.0) * 0.3 * exp(-t * 6.0))
	_streams["go"] = _make(0.6, func(t, i): return _sq(t, 880.0) * 0.3 * exp(-t * 3.0))
	_streams["fanfare"] = _make(1.6, func(t, i): return _sq(t, [523.0, 523.0, 659.0, 784.0, 659.0, 784.0, 1047.0, 1047.0][mini(int(t / 0.18), 7)]) * 0.28 * (1.0 - t / 1.6))
	_streams["shield"] = _make(0.3, func(t, i): return sin(t * TAU * (300.0 + t * 1200.0)) * 0.3 * exp(-t * 5.0))
	# The Kraken: a low growl with a wobble, and a deep watery whoosh for waves and dives.
	_streams["roar"] = _make(1.6, func(t, i): return (_sq(t, 48.0 + sin(t * 23.0) * 9.0 - t * 10.0) * 0.35 + _lp_noise(0.1) * 0.6) * minf(1.0, t * 8.0) * exp(-t * 1.6))
	_streams["whoosh"] = _make(1.2, func(t, i): return _lp_noise(0.04 + 0.2 * exp(-t * 3.0)) * 1.3 * minf(1.0, t * 10.0) * exp(-t * 2.4))
	# The Megalodon's jaws: a wet crunch with a deep snap.
	_streams["chomp"] = _make(0.4, func(t: float, _i: int) -> float:
		var snap := sin(t * TAU * (140.0 - t * 200.0)) * exp(-t * 16.0)
		var crunch := _noise() * exp(-t * 22.0) * (0.6 + 0.4 * sin(t * TAU * 35.0))
		return tanh((snap * 1.2 + crunch * 1.1) * 1.4) * 0.9)
	# The pop-up book: a page swishing over, card springing up, a quill scratching.
	_streams["page"] = _make(0.55, func(t: float, _i: int) -> float: return _lp_noise(0.25 + 0.5 * t) * 0.5 * sin(minf(1.0, t / 0.5) * PI) + _noise() * 0.1 * exp(-absf(t - 0.42) * 40.0))
	_streams["pop"] = _make(0.13, func(t: float, _i: int) -> float: return sin(t * TAU * (260.0 + t * 2600.0)) * exp(-t * 26.0) * 0.6 + _noise() * exp(-t * 120.0) * 0.3)
	_streams["quill"] = _make(0.05, func(t: float, _i: int) -> float: return _noise() * exp(-t * 90.0) * 0.4)
	# Storms: thunder rolls in slowly and takes its time leaving.
	_streams["thunder"] = _make(2.6, func(t: float, _i: int) -> float: return tanh(_lp_noise(0.05) * (1.0 + 0.6 * sin(t * 9.0)) * minf(1.0, t * 6.0) * exp(-t * 1.3) * 2.2))
	# Festive: sleigh bells, used in place of the coin sound in Christmas mode.
	_streams["jingle"] = _make(0.45, func(t: float, _i: int) -> float:
		var shake := 0.0
		for h in 4:
			var th := t - h * 0.06
			if th > 0.0:
				shake += (sin(th * TAU * 2637.0) + 0.6 * sin(th * TAU * 3951.0) + _noise() * 0.5) * exp(-th * 22.0)
		return shake * 0.18)
	# A limiter on the master bus lets the cannons be loud without the mix clipping when
	# twenty ships fire at once.
	if AudioServer.get_bus_effect_count(0) == 0:
		var lim := AudioEffectHardLimiter.new()
		lim.ceiling_db = -0.5
		lim.pre_gain_db = 2.0
		AudioServer.add_bus_effect(0, lim)
	for v in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)


## Plays a sound. at = world position (null for a non-positional UI sound).
func play(sound: String, at: Variant = null, volume := 1.0, pitch_jitter := 0.08) -> void:
	if not _streams.has(sound) or DisplayServer.get_name() == "headless":
		return
	if sound == "coin" and Festive.is_on():
		sound = "jingle"
	var vol: float = volume * master * GAIN.get(sound, 1.0)
	if at is Vector2:
		var d: float = (at as Vector2).distance_to(listener)
		var reach: float = REACH.get(sound, hear_radius)
		if d > reach:
			return
		var k := 1.0 - d / reach
		vol *= k * k * 0.6 + k * 0.4   # loud up close, still audible in the distance
	if vol < 0.02:
		return
	var p := _players[_next]
	_next = (_next + 1) % VOICES
	p.stream = _streams[sound]
	p.volume_db = linear_to_db(vol)
	p.pitch_scale = 1.0 + _rng.randf_range(-pitch_jitter, pitch_jitter)
	p.play()


# --- Synthesis helpers -------------------------------------------------------------------------

var _lp := 0.0


func _make(seconds: float, gen: Callable) -> AudioStreamWAV:
	var count := int(seconds * RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	_lp = 0.0
	for i in count:
		var t := float(i) / RATE
		var v: float = clampf(gen.call(t, i), -1.0, 1.0)
		# Short fade-out so nothing clicks at the end.
		v *= clampf((count - i) / (RATE * 0.01), 0.0, 1.0)
		data.encode_s16(i * 2, int(v * 32000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.data = data
	return s


func _noise() -> float:
	return _rng.randf_range(-1.0, 1.0)


func _lp_noise(k: float) -> float:
	_lp += (_noise() - _lp) * k
	return _lp * 2.0


func _sq(t: float, f: float) -> float:
	return 1.0 if fmod(t * f, 1.0) < 0.5 else -1.0
