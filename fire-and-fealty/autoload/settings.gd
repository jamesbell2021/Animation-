extends Node
## The player's preferences, kept in user://settings.cfg. Anything that cares listens to `changed`.

signal changed

const PATH := "user://settings.cfg"
const FINEST := -1   # drawn twice the size of the window and shrunk to fit, however slow that is
const HEIGHTS := [180, 240, 360, 540, 720, 0, FINEST]   # at least this many lines of picture; 0 is the finest the machine can keep up with
const EDITION := 3                              # goes up when saved picture settings should be forgotten
## The picture settings, as a steady modern picture and as the console really drew it.
const MODERN := {"lines": 0, "smooth": true, "dither": false, "warp": false, "wobble": false}
const CONSOLE := {"lines": 240, "smooth": false, "dither": true, "warp": true, "wobble": true}
const DEFAULTS := {
	"lines": 0, "smooth": true, "dither": false, "warp": false, "wobble": false, "scanlines": false,
	"music": 0.6, "sfx": 0.8,
	"pace": 1.0,            # how fast figures are moved and dice are rolled
	"follow": true,         # the camera goes to where things are happening
	"auto_end": true,       # skip steps in which nobody can do anything
}

var values := DEFAULTS.duplicate()


func _ready() -> void:
	var f := ConfigFile.new()
	if f.load(PATH) == OK:
		for k: String in DEFAULTS:
			# These used to start as the console had them, which twinkled whenever the camera turned.
			if k in MODERN and f.get_value("settings", "edition", 1) < EDITION:
				continue
			var v: Variant = f.get_value("settings", k, DEFAULTS[k])
			if typeof(v) == typeof(DEFAULTS[k]):
				values[k] = v


func read(key: String) -> Variant:
	return values[key]


func write(key: String, value: Variant) -> void:
	if values[key] != value:
		write_all({key: value})


func write_all(some: Dictionary) -> void:
	values.merge(some, true)
	changed.emit()
	var f := ConfigFile.new()
	for k: String in values:
		f.set_value("settings", k, values[k])
	f.set_value("settings", "edition", EDITION)
	f.save(PATH)
