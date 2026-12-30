class_name TapeSound
extends Node
## What's to be heard off the tape (Tape is what's to be seen): the recorder taking it in,
## and then everything there is with the top gone off it and the bottom thinned, as a
## television's one small speaker had it, nearly all from the middle, and hiss under it. A
## worn one has less of everything but the hiss, and wavers. Where the tracking goes, the
## sound goes with it: it dips and drags, and the picture buzzes through.
##
## It's all done to one bus, "Tape", that whatever the game plays goes out by (Audio). The
## hiss and the machine's own noises don't: they aren't on the tape.

const BUS := &"Tape"

# [a good one, a worn one]
## Not much above this, nor below this (Hz).
const TOP := [6000.0, 3600.0]
const FOOT := [50.0, 110.0]
## How much is left of the difference between the left and the right. (Not none: you can
## still hear which side they're coming from.)
const WIDE := [0.65, 0.4]
## How far it drags and hurries (ms), slowly, and in a shiver.
const WOW := [0.22, 1.4]
const FLUTTER := [0.012, 0.05]
const HISS := [-26.0, -22.0]
const BUZZ := [-7.0, -3.0]
## The recorder taking a tape in, and one of its keys.
const MACHINE := -2.0
const KEY := -3.0
## How long after it's put in the heads have hold of it, and there's something to hear (s).
const TAKES := 1.25
## What was lost with the top, the bottom and the sides, made up (dB).
const LIFT := [1.0, 2.5]
## So little that there's nothing to hear.
const NONE := -70.0

var worn := false

var _low := AudioEffectLowPassFilter.new()
var _high := AudioEffectHighPassFilter.new()
var _wow := AudioEffectChorus.new()
var _flutter := AudioEffectChorus.new()
var _wide := AudioEffectStereoEnhance.new()
var _dip := AudioEffectAmplify.new()
var _hiss: AudioStreamPlayer
var _buzz: AudioStreamPlayer
var _machine: AudioStreamPlayer
var _going_in := false
var _wait := 0.0
var _paused := false
var _t := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# (The top goes gradually, from well below; the bottom only where it stops.)
	_low.db = AudioEffectFilter.FILTER_12DB
	_low.resonance = 0.5
	_high.db = AudioEffectFilter.FILTER_6DB
	_high.resonance = 0.7
	for c: AudioEffectChorus in [_wow, _flutter]:
		# One voice and nothing of what went in: it isn't a chorus, only a tape that's now a
		# little early and now a little late.
		c.voice_count = 1
		c.dry = 0.0
		c.wet = 1.0
		c.set_voice_level_db(0, 0.0)
		c.set_voice_pan(0, 0.0)
		c.set_voice_cutoff_hz(0, 16000.0)
	_wow.set_voice_delay_ms(0, 8.0)
	_flutter.set_voice_delay_ms(0, 2.0)
	_flutter.set_voice_rate_hz(0, 7.3)
	var b := AudioServer.get_bus_index(BUS)
	for e: AudioEffect in [_high, _wow, _flutter, _low, _wide, _dip]:
		AudioServer.add_bus_effect(b, e)
	_hiss = _player("tape_hiss")
	_buzz = _player("tape_buzz")
	_machine = _player("tape_in")
	# (The studio's name has a chord of its own that doesn't go by the game's buses.)
	var name_up := get_tree().root.get_node_or_null("StudioSplash")
	if name_up != null:
		for p: AudioStreamPlayer in name_up.find_children("*", "AudioStreamPlayer", true, false):
			p.bus = BUS

func _exit_tree() -> void:
	var b := AudioServer.get_bus_index(BUS)
	for i in range(AudioServer.get_bus_effect_count(b) - 1, -1, -1):
		AudioServer.remove_bus_effect(b, i)

func _player(key: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = Audio.stream(key)
	p.bus = &"Master"
	p.volume_db = NONE
	add_child(p)
	return p

## The tape's put in, or changed for another.
func begin() -> void:
	var k := int(worn)
	_high.cutoff_hz = FOOT[k]
	_wide.pan_pullout = WIDE[k]
	_wow.set_voice_depth_ms(0, WOW[k])
	_flutter.set_voice_depth_ms(0, FLUTTER[k])
	# (With the first of the picture, not before there is one.)
	_going_in = true

## Along with the picture: how far it has to go till it's steady (1 to 0), how badly the
## tracking's gone (0 to 1), and whether it's paused.
func step(dt: float, settle: float, gone: float, paused: bool) -> void:
	_t += dt
	var k := int(worn)
	if _going_in:
		_going_in = false
		_wait = TAKES
		_paused = paused
		_play("tape_in", MACHINE)
		if not _hiss.playing:
			_hiss.play()
	elif paused != _paused:
		_paused = paused
		_play("tape_key", KEY)
	_low.cutoff_hz = lerpf(TOP[k], 450.0, clampf(settle, 0.0, 1.0)) * lerpf(1.0, 0.5, gone)
	_dip.volume_db = float(LIFT[k]) - 7.0 * settle - gone * randf_range(1.0, 8.0)
	# (Never the same twice: it hurries and drags in its own time.)
	_wow.set_voice_rate_hz(0, lerpf(0.6 + 0.22 * sin(_t * 0.41) + 0.12 * sin(_t * 1.13), 2.1, gone))
	# (No hiss off a tape that isn't going round.)
	_wait = maxf(_wait - dt, 0.0)
	var hiss := NONE if paused or _wait > 0.0 else float(HISS[k]) + 5.0 * maxf(gone, settle * 0.6)
	_hiss.volume_db = move_toward(_hiss.volume_db, hiss, dt * (300.0 if paused else 150.0))
	if gone > 0.02:
		_buzz.volume_db = float(BUZZ[k]) + linear_to_db(gone)
		if not _buzz.playing:
			_buzz.play(randf() * 0.9)
	elif _buzz.playing:
		_buzz.stop()

# The recorder itself, in the room with you: as loud as the rest of what's done.
func _play(key: String, db: float) -> void:
	_machine.stream = Audio.stream(key)
	_machine.volume_db = db + linear_to_db(maxf(float(Settings.volumes["SFX"]), 0.001))
	_machine.play()
