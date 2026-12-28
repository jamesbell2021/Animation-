extends Node
## The demo: eight minutes of play in all, over as many sittings as it takes, and then it locks.
##
## It's on only in the build made for it: the "Windows Demo" export preset gives that one a
## feature of its own ("demo"). In the full game, and in the editor, none of this does anything.
##
## Only play is counted, in real time. Each place says whether somebody's playing in it
## (in_play(), in main.gd, and Hold the Town's and the fishing's own), and nothing counts while
## the game's paused, a page of the log is up or a place is loading. What's been used is kept
## in user://demo.json, so stopping and starting again gives none of it back. When it's gone the
## place is left for scenes/ui/demo_end.tscn, and from then on the game starts there (boot.gd).
## To have the eight minutes again while testing, delete demo.json.

const ALLOWED := 8 * 60.0
const PATH := "user://demo.json"
## What was on the screen when it ran out.
const PICTURE := "user://demo.jpg"
const END := "res://scenes/ui/demo_end.tscn"
## What the last page's button opens: the full game's page on itch.io, once its address is
## here; until then, a search there for its name.
const PAGE := "https://itch.io/search?q=Sea+They+Are+Angry"
## What's only in the full game: the title shows these, and they don't open.
const SHUT := ["network", "fishing", "rock"]
## It says how much is left when there's this much (seconds), and counts the last few out.
const WARN := [120.0, 60.0]
const COUNT := 10.0
## What's been used is written down this often, in seconds of play, and whenever play stops.
const EVERY := 5.0
const NOTE_FOR := 5.0
const GOLD := Color(1.0, 0.8, 0.45)

var on := false
## (The tests have a clock of their own.)
var clock: Callable = Time.get_ticks_msec
var _picture: Texture2D
var _used := 0.0
var _unwritten := 0.0
var _last := 0
var _playing := false
## The place that's been told how much is left.
var _told := 0
var _note: Label
var _note_t := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	# (Or to look at it without building it: godot --path . -- --demo)
	if OS.has_feature("demo") or (OS.is_debug_build() and OS.get_cmdline_user_args().has("--demo")):
		switch_on()

func switch_on() -> void:
	on = true
	_used = _written()
	_unwritten = 0.0
	_last = clock.call()
	get_window().title = "%s (Demo)" % ProjectSettings.get_setting("application/config/name")
	set_process(true)

## Seconds of play left.
func left() -> float:
	return maxf(0.0, ALLOWED - _used)

## Has it all been used?
func over() -> bool:
	return on and left() <= 0.0

## Is this one of the things only the full game has?
func shuts(what: String) -> bool:
	return on and SHUT.has(what)

## For the title and the pause menu.
func line() -> String:
	return "The demo: %s of play%s." % [_words(left()), " in all" if _used <= 0.0 else " left"]

func _words(s: float) -> String:
	var m := ceili(s / 60.0)
	return "less than a minute" if s < 59.0 else ("a minute" if m == 1 else "%d minutes" % m)

## Is somebody playing, this moment?
func playing() -> bool:
	var tree := get_tree()
	var here := tree.current_scene
	return here != null and here.has_method("in_play") and here.in_play() \
		and not tree.paused and not Loading.up() and tree.get_first_node_in_group("hush") == null

func _process(_delta: float) -> void:
	var now: int = clock.call()
	# (No more than a second for any one frame: a computer that stops to think isn't play.)
	var d := clampf(float(now - _last) / 1000.0, 0.0, 1.0)
	_last = now
	if _note != null and _note.visible:
		_note_t -= d
		_note.modulate.a = clampf(_note_t, 0.0, 1.0)
		_note.visible = _note_t > 0.0
	var was := _playing
	_playing = playing()
	if not _playing:
		if was:
			_write()
		return
	var here := get_tree().current_scene.get_instance_id()
	if _told != here:
		_told = here
		_say(line())
	_count(d)

func _count(d: float) -> void:
	var before := left()
	_used += d
	_unwritten += d
	var now := left()
	if _unwritten >= EVERY or now <= 0.0:
		_write()
	if now <= 0.0:
		_lock()
		return
	for w: float in WARN:
		if before > w and now <= w:
			_say("The demo: %s left." % _words(w))
	if now <= COUNT:
		# (Gone by the last of it, so as not to be in the picture that's left.)
		_say("The demo ends in %d" % ceili(now) if now > 0.2 else "")

func _say(text: String) -> void:
	if _note == null:
		var over_all := CanvasLayer.new()
		over_all.layer = 30
		add_child(over_all)
		_note = Label.new()
		_note.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		_note.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_note.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_note.offset_right = -22.0
		_note.offset_bottom = -16.0
		_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_note.add_theme_font_size_override("font_size", 20)
		_note.add_theme_color_override("font_color", GOLD)
		_note.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
		_note.add_theme_constant_override("outline_size", 6)
		over_all.add_child(_note)
	_note.text = text
	_note_t = NOTE_FOR
	_note.modulate.a = 1.0
	_note.visible = text != ""

# ---- the end of it ----

func _lock() -> void:
	_take_picture()
	if _note != null:
		_note.visible = false
	Net.leave()
	HordeNet.leave()
	Cycle.stop()
	Run.active = false
	Run.chapter = 1
	Terrain.chapter = 1
	get_tree().paused = false
	get_tree().change_scene_to_file(END)

func _take_picture() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var im := get_viewport().get_texture().get_image()
	if im == null or im.is_empty():
		return
	_picture = ImageTexture.create_from_image(im)
	im.convert(Image.FORMAT_RGB8)
	im.save_jpg(PICTURE, 0.85)

## The last thing that was on the screen, for the last page to lie over: now, or whenever the
## demo was last played.
func picture() -> Texture2D:
	if _picture == null and FileAccess.file_exists(PICTURE):
		var im := Image.load_from_file(PICTURE)
		if im != null and not im.is_empty():
			_picture = ImageTexture.create_from_image(im)
	return _picture

# ---- what's been used, kept ----

func _written() -> float:
	if not FileAccess.file_exists(PATH):
		return 0.0
	var d = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	return maxf(0.0, float(d.get("used", 0.0))) if d is Dictionary else 0.0

func _write() -> void:
	if _unwritten <= 0.0:
		return
	# Added to what's there: the game might be open twice.
	_used = maxf(_used, _written() + _unwritten)
	_unwritten = 0.0
	var f := FileAccess.open(PATH + ".new", FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"used": _used}))
	f.close()
	DirAccess.rename_absolute(PATH + ".new", PATH)

func _exit_tree() -> void:
	if on:
		_write()
