extends Node
## Autoload "Music". The menu plays "Legends of Iron and Gold" (audio/menu_theme.mp3).
## Matches play a chiptune sea shanty, composed below as data and synthesised in code. The tune is "What Shall We Do with the Drunken Sailor?", a traditional
## sea shanty, so it's public domain.
##
## Four voices like an old sound chip: square-wave lead, triangle bass, and noise drums.
## tools/render_music.gd renders it to audio/shanty.wav, which is what the game plays.
## Quieter in a match than on the menu, and a little faster in a round's last 30 seconds.

const RATE := 22050
const BPM := 150.0
const SETTINGS := "user://settings.cfg"
const MENU_VOL := 0.55
const GAME_VOL := 0.3

## Notes are [midi note, length in 16ths]; -1 is a rest.
const VERSE := [
	[69, 4], [69, 2], [69, 2], [69, 4], [69, 2], [69, 2], [69, 4], [62, 4], [65, 4], [69, 4],
	[67, 4], [67, 2], [67, 2], [67, 4], [67, 2], [67, 2], [67, 4], [60, 4], [64, 4], [67, 4],
	[69, 4], [69, 2], [69, 2], [69, 4], [69, 2], [69, 2], [69, 4], [71, 4], [72, 4], [74, 4],
	[72, 4], [69, 4], [67, 4], [64, 4], [62, 8], [62, 8],
]
const CHORUS := [
	[69, 8], [69, 8], [69, 4], [62, 4], [65, 4], [69, 4],
	[67, 8], [67, 8], [67, 4], [60, 4], [64, 4], [67, 4],
	[69, 8], [69, 8], [69, 4], [71, 4], [72, 4], [74, 4],
	[72, 4], [69, 4], [67, 4], [64, 4], [62, 8], [62, 8],
]
## One chord per 2-bar line (32 sixteenths): bass root and fifth.
const CHORDS := [[50, 57], [48, 55], [50, 57], [48, 50]]

var enabled := true

var _menu: AudioStreamPlayer       # "Legends of Iron and Gold" (audio/menu_theme.mp3)
var _game: AudioStreamPlayer       # the chiptune shanty (audio/shanty.wav)
var _in_game := false
var _target_pitch := 1.0
## Packed arrays are copied when passed to functions, so the mix lives in a member.
var _buf := PackedFloat32Array()


func _ready() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	enabled = cfg.get_value("audio", "music", true)
	_menu = _make_player()
	_game = _make_player()
	if DisplayServer.get_name() == "headless":
		return
	var theme: AudioStreamMP3 = load("res://audio/menu_theme.mp3")
	if theme:
		theme.loop = true
		_menu.stream = theme
		_menu.play()
	# Synthesising the shanty takes minutes in GDScript, so it's rendered once by
	# tools/render_music.gd and shipped as audio/shanty.wav. Change the notes above, re-run the
	# tool, and the game plays the new version.
	var shanty: AudioStreamWAV = load("res://audio/shanty.wav")
	if shanty:
		shanty.loop_mode = AudioStreamWAV.LOOP_FORWARD
		shanty.loop_begin = 0
		shanty.loop_end = int(shanty.get_length() * shanty.mix_rate)
		_game.stream = shanty


func _make_player() -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.volume_db = -80.0
	add_child(p)
	return p


## Menu theme on the title screen, the shanty in a match (they crossfade).
func set_mode(in_game: bool) -> void:
	_in_game = in_game
	_target_pitch = 1.0
	if in_game and _game.stream and not _game.playing:
		_game.play()
	if not in_game and _menu.stream and not _menu.playing:
		_menu.play()


## The last 30 seconds of a round: speed the shanty up a touch.
func set_intense(on: bool) -> void:
	_target_pitch = 1.12 if on else 1.0


func toggle() -> bool:
	enabled = not enabled
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	cfg.set_value("audio", "music", enabled)
	cfg.save(SETTINGS)
	return enabled


func _process(delta: float) -> void:
	_fade(_menu, MENU_VOL if enabled and not _in_game else 0.0, delta)
	_fade(_game, GAME_VOL if enabled and _in_game else 0.0, delta)
	_game.pitch_scale = move_toward(_game.pitch_scale, _target_pitch, delta * 0.2)


func _fade(p: AudioStreamPlayer, target: float, delta: float) -> void:
	if p.stream == null:
		return
	var cur := move_toward(db_to_linear(p.volume_db), target, delta * 0.7)
	p.volume_db = linear_to_db(maxf(cur, 0.0001))
	# Stop a track once it has faded out, and restart the menu theme from the top next time.
	if cur <= 0.0001 and p.playing and target == 0.0 and enabled:
		p.stop()


# =============================================================================================
# Synthesis (used by tools/render_music.gd)
# =============================================================================================

## Synthesises the whole song. Public so tools/render_music.gd can save it to a .wav.
func build_stream() -> AudioStreamWAV:
	var sixteenth := 60.0 / BPM / 4.0
	var sections := [[VERSE, 0], [CHORUS, 0], [VERSE, 12], [CHORUS, 0]]   # [notes, transpose]
	var total_16ths := 0
	for sec in sections:
		for n in sec[0]:
			total_16ths += n[1]
	var count := int(total_16ths * sixteenth * RATE)
	_buf.resize(count)
	var pos := 0   # position in 16ths
	for si in sections.size():
		var notes: Array = sections[si][0]
		var shift: int = sections[si][1]
		var start := pos
		# Lead: square wave, thinner (12.5% duty) with vibrato for the octave-up verse.
		for n in notes:
			if n[0] >= 0:
				var duty := 0.125 if shift > 0 else 0.5
				_square(pos * sixteenth, n[1] * sixteenth * 0.88, _hz(n[0] + shift), 0.16 if shift == 0 else 0.13, duty, shift > 0)
			pos += n[1]
		# Bass and drums for this section, one 2-bar line per chord.
		var line_len := 32
		for line in 4:
			var chord: Array = CHORDS[line]
			for beat in 8:
				var b16 := start + line * line_len + beat * 4
				var root: int = chord[0] if beat % 2 == 0 else chord[1]
				if line == 3 and beat >= 4:
					root = 50 if beat % 2 == 0 else 57   # the last line resolves to D
				_triangle(b16 * sixteenth, 3.2 * sixteenth, _hz(root - 12), 0.22)
				if beat % 2 == 0:
					_kick(b16 * sixteenth)
				else:
					_snare(b16 * sixteenth)
				_hat((b16 + 2) * sixteenth)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		data.encode_s16(i * 2, int(clampf(_buf[i], -1.0, 1.0) * 30000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.data = data
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_begin = 0
	s.loop_end = count
	_buf = PackedFloat32Array()
	return s


static func _hz(midi: int) -> float:
	return 440.0 * pow(2.0, (midi - 69) / 12.0)


static func _env(t: float, length: float) -> float:
	# Quick attack, gentle decay, short release so repeated notes stay separate.
	return minf(1.0, t / 0.006) * (1.0 - 0.35 * t / length) * clampf((length - t) / 0.02, 0.0, 1.0)


func _square(at: float, length: float, freq: float, vol: float, duty: float, vibrato: bool) -> void:
	var i0 := int(at * RATE)
	var n := int(length * RATE)
	var phase := 0.0
	for k in n:
		var i := i0 + k
		if i >= _buf.size():
			return
		var t := float(k) / RATE
		var f := freq * (1.0 + (0.006 * sin(t * TAU * 5.5) if vibrato and t > 0.12 else 0.0))
		phase = fmod(phase + f / RATE, 1.0)
		_buf[i] += (vol if phase < duty else -vol) * _env(t, length)


func _triangle(at: float, length: float, freq: float, vol: float) -> void:
	var i0 := int(at * RATE)
	var n := int(length * RATE)
	for k in n:
		var i := i0 + k
		if i >= _buf.size():
			return
		var t := float(k) / RATE
		var ph := fmod(t * freq, 1.0)
		_buf[i] += (4.0 * absf(ph - 0.5) - 1.0) * vol * _env(t, length)


func _kick(at: float) -> void:
	var i0 := int(at * RATE)
	var phase := 0.0
	for k in int(0.12 * RATE):
		var i := i0 + k
		if i >= _buf.size():
			return
		var t := float(k) / RATE
		phase += (110.0 - 600.0 * t) / RATE
		_buf[i] += sin(phase * TAU) * 0.3 * exp(-t * 28.0)


func _snare(at: float) -> void:
	var i0 := int(at * RATE)
	var seed := 12345
	for k in int(0.1 * RATE):
		var i := i0 + k
		if i >= _buf.size():
			return
		seed = (seed * 1103515245 + 12345) & 0x7fffffff
		var t := float(k) / RATE
		_buf[i] += (float(seed) / 0x7fffffff * 2.0 - 1.0) * 0.12 * exp(-t * 30.0)


func _hat(at: float) -> void:
	var i0 := int(at * RATE)
	var seed := 999
	for k in int(0.03 * RATE):
		var i := i0 + k
		if i >= _buf.size():
			return
		seed = (seed * 1103515245 + 12345) & 0x7fffffff
		var t := float(k) / RATE
		_buf[i] += (float(seed) / 0x7fffffff * 2.0 - 1.0) * 0.05 * exp(-t * 90.0)
