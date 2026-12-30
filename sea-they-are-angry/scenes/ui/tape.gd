class_name Tape
extends CanvasLayer
## The game off a video tape: a film hired for the night in 1985 and watched on the telly
## with the lights out. Settings lays it over everything there is, menus and all (Settings.tape),
## and takes it away. This is the picture, and TapeSound's what comes with it. Nothing
## underneath is any different, and what's pointed at is where it looks to be (so the glass
## isn't curved).
##
## Now and then the tracking goes (never with flashing turned down). It pulls itself together
## as it starts and wherever one scene's cut to the next, and says PLAY, or PAUSE, in the
## corner as the recorder did.

## Above everything, the studio's name included (that's on 128).
const OVER := 200
## Pictures a second: the noise is a new one for each.
const RATE := 25.0
## How long it takes to steady (s), and how long the word stays up.
const SETTLES := 1.1
const SAYS := 3.5
## Between one spell of bad tracking and the next (s), on a good tape and on a worn one.
const SPELLS := [Vector2(18.0, 45.0), Vector2(6.0, 15.0)]

## One that's been hired out every week for years.
var worn := false

var _mat: ShaderMaterial
var _word: Word
var _sound: TapeSound
var _t := 0.0
var _last := 0
var _settle := 1.0
var _says := SAYS
var _paused := false
var _scene := 0
var _next := 12.0
var _spell := 0.0
var _long := 1.0
var _from := 0.0
var _to := 1.0
var _bad := 0.0

func _ready() -> void:
	layer = OVER
	process_mode = Node.PROCESS_MODE_ALWAYS
	# (Drawn first, so that it's on the tape's side of the glass.)
	_word = Word.new()
	_word.set_anchors_preset(Control.PRESET_FULL_RECT)
	_word.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_word)
	var glass := ColorRect.new()
	glass.set_anchors_preset(Control.PRESET_FULL_RECT)
	glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/tape.gdshader")
	glass.material = _mat
	add_child(glass)
	_sound = TapeSound.new()
	add_child(_sound)
	_last = Time.get_ticks_msec()

## The tape's put in, or changed for another.
func begin() -> void:
	_settle = 1.0
	_says = SAYS
	_next = randf_range(SPELLS[int(worn)].x, SPELLS[int(worn)].y) * 0.5
	_bad = 0.0
	_sound.worn = worn
	_sound.begin()

func _process(_delta: float) -> void:
	# (Its own time: the game's stops when it's paused, and drags when a blow lands.)
	var now := Time.get_ticks_msec()
	var dt := minf(float(now - _last) * 0.001, 0.1)
	_last = now
	_t += dt
	var calm: bool = Settings.calm_lights
	var here := get_tree().current_scene
	if here != null and here.get_instance_id() != _scene:
		if _scene != 0:
			_settle = maxf(_settle, 0.7)
			_says = SAYS
		_scene = here.get_instance_id()
	if _held() != _paused:
		_paused = _held()
		_settle = maxf(_settle, 0.25)
		_says = SAYS
	_settle = move_toward(_settle, 0.0, dt / SETTLES)
	_says = maxf(_says - dt, 0.0)
	_word.say("PAUSE" if _paused else ("PLAY" if _says > 0.0 else ""))
	_sound.step(dt, _settle, _track(dt, calm), _paused)
	_mat.set_shader_parameter("worn", 1.0 if worn else 0.0)
	_mat.set_shader_parameter("beat", int(_t * (RATE if not calm else 8.0)))
	_mat.set_shader_parameter("clock", fmod(_t, 1000.0))
	_mat.set_shader_parameter("settle", _settle if not calm else 0.0)
	_mat.set_shader_parameter("still", 1.0 if _paused else 0.0)

# Whether it's been paused by who's watching. (The game's also stopped behind a few things
# that go on by themselves, and a film isn't paused for those: the kraken coming up, the
# pages of a diary, a place being gone through before it's opened.)
func _held() -> bool:
	return get_tree().paused and not Audio.hush and get_tree().get_first_node_in_group("hush") == null

# A spell of bad tracking: a band of snow that goes up the picture, or down it. How bad it
# is, for the sound.
func _track(dt: float, calm: bool) -> float:
	if _spell <= 0.0:
		_next -= dt
		if _next <= 0.0 and not _paused:
			_long = randf_range(1.2, 2.6)
			_spell = _long
			_from = 1.1 if randf() < 0.6 else -0.1
			_to = randf_range(0.35, 0.9) if randf() < 0.5 else 1.0 - _from
			_bad = randf_range(0.7, 1.0) if worn else randf_range(0.35, 0.65)
			_next = randf_range(SPELLS[int(worn)].x, SPELLS[int(worn)].y)
	else:
		_spell -= dt
	var k := clampf(1.0 - _spell / _long, 0.0, 1.0)
	var how := _bad * smoothstep(0.0, 0.12, k) * (1.0 - smoothstep(0.8, 1.0, k)) if _spell > 0.0 else 0.0
	if calm:
		how = 0.0
	_mat.set_shader_parameter("track", Vector2(lerpf(_from, _to, k), how))
	return how


## The recorder's own letters, seven dots high; down at the right, the one corner where
## nothing of the game's is written.
class Word:
	extends Control
	const DOT := 5.0
	const FROM_RIGHT := 96.0
	const FROM_FOOT := 122.0
	const DOTS := {
		"P": ["1111.", "1...1", "1...1", "1111.", "1....", "1....", "1...."],
		"L": ["1....", "1....", "1....", "1....", "1....", "1....", "11111"],
		"A": [".111.", "1...1", "1...1", "11111", "1...1", "1...1", "1...1"],
		"Y": ["1...1", "1...1", ".1.1.", "..1..", "..1..", "..1..", "..1.."],
		"U": ["1...1", "1...1", "1...1", "1...1", "1...1", "1...1", ".111."],
		"S": [".1111", "1....", "1....", ".111.", "....1", "....1", "1111."],
		"E": ["11111", "1....", "1....", "1111.", "1....", "1....", "11111"],
		">": ["1....", "111..", "1111.", "11111", "1111.", "111..", "1...."],
		"=": ["11.11", "11.11", "11.11", "11.11", "11.11", "11.11", "11.11"],
	}
	const SIGNS := {"PLAY": ">", "PAUSE": "="}
	const LIT := Color(0.93, 0.96, 0.93)
	var _said := ""

	func say(what: String) -> void:
		if what == _said:
			return
		_said = what
		queue_redraw()

	func _draw() -> void:
		if _said.is_empty():
			return
		var letters: String = _said + " " + String(SIGNS[_said])
		var left := size.x - FROM_RIGHT - float(letters.length()) * 6.0 * DOT
		var top := size.y - FROM_FOOT - 7.0 * DOT
		for shade in [true, false]:
			for i in letters.length():
				var rows: Array = DOTS.get(letters[i], [])
				for r in rows.size():
					for c in 5:
						if (rows[r] as String)[c] != "1":
							continue
						var at := Vector2(left + float(i * 6 + c) * DOT, top + float(r) * DOT)
						# (Black round it, so it reads on snow.)
						if shade:
							draw_rect(Rect2(at - Vector2(DOT, DOT) * 0.5, Vector2(DOT, DOT) * 2.0), Color(0.0, 0.0, 0.0, 0.75))
						else:
							draw_rect(Rect2(at, Vector2(DOT, DOT)), LIT)
