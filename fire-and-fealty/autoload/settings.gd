extends Node
## The player's preferences, kept in user://settings.cfg. Anything that cares listens to `changed`.

signal changed

const PATH := "user://settings.cfg"
const HEIGHTS := [180, 240, 360, 540, 0]   # at least this many lines of picture; 0 is the window's own
const EDITION := 2                         # goes up when a saved picture setting should be forgotten
const DEFAULTS := {
	"lines": 360, "dither": true, "scanlines": false, "warp": true, "wobble": true,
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
			# 270 lines, the old default, didn't fit a 720-line window evenly, which made the picture shimmer.
			if k == "lines" and f.get_value("settings", "edition", 1) < EDITION:
				continue
			var v: Variant = f.get_value("settings", k, DEFAULTS[k])
			if typeof(v) == typeof(DEFAULTS[k]):
				values[k] = v


func read(key: String) -> Variant:
	return values[key]


func write(key: String, value: Variant) -> void:
	if values[key] == value:
		return
	values[key] = value
	changed.emit()
	var f := ConfigFile.new()
	for k: String in values:
		f.set_value("settings", k, values[k])
	f.set_value("settings", "edition", EDITION)
	f.save(PATH)
