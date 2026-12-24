extends Node
## Every sound the table makes. Callers name what happened; this decides which player, how loud and how often.
## The files in audio/ are made by tools/make_audio.py.

const VOICES := 14
const REPEAT_MSEC := 45                # the same sound twice within this is one louder sound, not two
const FADE := 0.9
const TUNED := ["good", "bad", "turn", "horn", "victory", "defeat", "cheer"]   # these keep their pitch
const TUNES := {"title": "title", "village": "village", "forest": "forest", "crossroads": "crossroads", "castle": "castle"}
const OVER_TUNE := {"horn": 3.0, "cannon": 1.2, "crumble": 1.8, "stonehit": 0.8}   # the band drops back for these

var tune := ""

var _streams := {}
var _voices: Array[AudioStreamPlayer] = []
var _last := {}                        # sound -> when it last started
var _band: AudioStreamPlayer
var _flames: AudioStreamPlayer
var _fires := 0.0                      # how much is burning near where we're looking, 0..1
var _fade: Tween
var _duck: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for bus: String in ["Music", "Sfx"]:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
	for i in VOICES:
		_voices.append(_player("Sfx"))
	_flames = _player("Sfx")
	_band = _player("Music")
	Settings.changed.connect(_levels)
	_levels()
	_warm_up()


## Loads everything short now, so that the first cannon shot doesn't hitch.
func _warm_up() -> void:
	for f in DirAccess.get_files_at("res://audio"):
		# An exported game lists the .import files only.
		if f.ends_with(".import") and not f.begins_with("music_"):
			var sound := f.get_slice(".", 0)
			var s := _stream(sound, sound == "flames")
			if OS.has_feature("web"):
				AudioServer.register_stream_as_sample(s)


func play(sound: String, volume := 1.0) -> void:
	var now := Time.get_ticks_msec()
	if now - int(_last.get(sound, -1000)) < REPEAT_MSEC or Settings.values.sfx <= 0.0:
		return
	var stream := _stream(sound)
	if stream == null:
		return
	_last[sound] = now
	var p := _free_voice()
	p.stream = stream
	p.volume_db = linear_to_db(clampf(volume, 0.01, 1.0))
	# Nothing real sounds exactly the same twice.
	p.pitch_scale = 1.0 if sound in TUNED else randf_range(0.93, 1.07)
	p.play()
	if sound in OVER_TUNE:
		_drop_back(OVER_TUNE[sound])


## Changes the tune, or stops it for "". Asking for the one that's playing does nothing.
func music(which: String) -> void:
	if which == tune:
		return
	tune = which
	if _fade:
		_fade.kill()
	_fade = create_tween()
	if _band.playing:
		_fade.tween_property(_band, "volume_db", -40.0, FADE)
	_fade.tween_callback(_strike_up)


## 0 for nothing alight in view, 1 for a street of it.
func fires(amount: float) -> void:
	_fires = move_toward(_fires, clampf(amount, 0.0, 1.0), get_process_delta_time() * 1.2)
	if _fires > 0.01 and Settings.values.sfx > 0.0:
		if not _flames.playing:
			_flames.stream = _stream("flames", true)
			_flames.play()
		_flames.volume_db = linear_to_db(_fires * 0.8)
	elif _flames.playing:
		_flames.stop()


func _strike_up() -> void:
	_band.stop()
	if tune == "" or Settings.values.music <= 0.0:
		return
	_band.stream = _stream("music_" + TUNES.get(tune, "crossroads"), true)
	_band.volume_db = -3.0
	_band.play()


func _drop_back(secs: float) -> void:
	if not _band.playing or (_fade and _fade.is_running()):
		return
	if _duck:
		_duck.kill()
	_duck = create_tween()
	_duck.tween_property(_band, "volume_db", -13.0, 0.08)
	_duck.tween_interval(secs)
	_duck.tween_property(_band, "volume_db", -3.0, 0.8)


func _levels() -> void:
	for pair: Array in [["Music", Settings.values.music], ["Sfx", Settings.values.sfx]]:
		var bus := AudioServer.get_bus_index(pair[0])
		# Squared, so that the middle of the slider sounds like the middle.
		AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(0.0001, pow(pair[1], 2.0))))
	if Settings.values.music <= 0.0:
		_band.stop()
	elif not _band.playing and tune != "" and not (_fade and _fade.is_running()):
		_strike_up()


func _free_voice() -> AudioStreamPlayer:
	var oldest := _voices[0]
	for p in _voices:
		if not p.playing:
			return p
		if p.get_playback_position() > oldest.get_playback_position():
			oldest = p
	return oldest


func _stream(file: String, loops := false) -> AudioStream:
	if not _streams.has(file):
		var path := "res://audio/%s.ogg" % file
		if not ResourceLoader.exists(path):
			push_error("There is no sound called " + file)
			_streams[file] = null
			return null
		var s: AudioStreamOggVorbis = load(path)
		s.loop = loops
		_streams[file] = s
	return _streams[file]


func _player(bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p
