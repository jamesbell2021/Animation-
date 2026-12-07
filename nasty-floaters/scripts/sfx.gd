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


func _ready() -> void:
	_rng.seed = 1234
	_streams["cannon"] = _make(0.55, func(t, i): return _noise() * exp(-t * 9.0) * 0.9 + sin(t * TAU * (70.0 - t * 60.0)) * exp(-t * 7.0) * 0.8)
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
	for v in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)


## Plays a sound. at = world position (null for a non-positional UI sound).
func play(sound: String, at: Variant = null, volume := 1.0, pitch_jitter := 0.08) -> void:
	if not _streams.has(sound) or DisplayServer.get_name() == "headless":
		return
	var vol := volume * master
	if at is Vector2:
		var d: float = (at as Vector2).distance_to(listener)
		if d > hear_radius:
			return
		vol *= 1.0 - d / hear_radius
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
