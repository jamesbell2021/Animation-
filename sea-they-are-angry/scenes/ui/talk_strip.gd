class_name TalkStrip
extends CanvasLayer
## A conversation with one of the seven (Talk), in a small strip at the foot of the
## screen: their name, the line they're saying, and under it what the keeper can say.
## The game goes on behind it. Whoever opened it passes it the keeper's presses:
## confirm() (E: on to the next line, or say what's lit), move() and pick() (the number
## keys). Walking off, being hit or having nothing left to say closes it.

signal closed

const WIDTH := 760.0
const MARGIN := 18.0
## How far above the bottom of the screen it stands (over the weapon bar).
const FOOT := 112.0
const GOLD := Color(1.0, 0.8, 0.46)
const PALE := Color(0.93, 0.95, 0.97)
const DIM := Color(0.72, 0.77, 0.82)
## Letters a second as they speak, and how long a finished line waits before the next.
const SPEECH := 46.0
const DWELL := 1.1
const DWELL_LETTER := 0.030
## Without an answer it's over after this long.
const PATIENCE := 24.0

static var open_now: Array = []

var talk: Talk
var keeper: Node
## What to press, shown at the right of the name ("[F]" for a keyboard, "(A)" for a pad).
var confirm_key := "[E]"
var numbers := true
## Their voice (Audio "murmur_low"/"murmur_high") and its pitch.
var speaker: Node3D

var _lines: Array = []
var _shown := 0.0
var _wait := 0.0
var _idle := 0.0
var _lit := 0
var _choices: Array = []
var _murmur_t := 0.0
var _going := false
var _box: PanelContainer
var _name: Label
var _line: Label
var _row: HFlowContainer
var _more: Label

static func open(parent: Node, p_talk: Talk, p_keeper: Node, p_speaker: Node3D) -> TalkStrip:
	var s := TalkStrip.new()
	s.talk = p_talk
	s.keeper = p_keeper
	s.speaker = p_speaker
	parent.add_child(s)
	s._say(p_talk.greeting())
	return s

## How much of the foot of the screen the open strips take up (the HUD's lines go above).
static func height() -> float:
	var h := 0.0
	for s in open_now:
		if is_instance_valid(s) and s._box != null:
			h += s._box.size.y + 8.0
	return h

func _ready() -> void:
	layer = 12
	open_now = open_now.filter(func(s) -> bool: return is_instance_valid(s) and s.is_inside_tree())
	open_now.append(self)
	_box = PanelContainer.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.03, 0.045, 0.06, 0.74)
	st.border_color = Color(Outfits.label_colour(talk.id), 0.8)
	st.border_width_left = 3
	st.set_corner_radius_all(3)
	st.content_margin_left = MARGIN
	st.content_margin_right = MARGIN
	st.content_margin_top = 9.0
	st.content_margin_bottom = 10.0
	_box.add_theme_stylebox_override("panel", st)
	_box.anchor_left = 0.5
	_box.anchor_right = 0.5
	_box.anchor_top = 1.0
	_box.anchor_bottom = 1.0
	_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_box.custom_minimum_size.x = WIDTH
	_box.offset_left = -WIDTH * 0.5
	_box.offset_right = WIDTH * 0.5
	add_child(_box)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 4)
	_box.add_child(col)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(head)
	_name = _label(head, 19, Color(Outfits.label_colour(talk.id), 1.0))
	Fonts.use_title(_name)
	_name.text = Villagers.name_of(talk.id)
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_more = _label(head, 15, DIM)
	_line = _label(col, 21, PALE)
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line.custom_minimum_size.x = WIDTH - MARGIN * 2.0
	_row = HFlowContainer.new()
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_theme_constant_override("h_separation", 20)
	_row.add_theme_constant_override("v_separation", 3)
	col.add_child(_row)
	_box.modulate.a = 0.0
	create_tween().tween_property(_box, "modulate:a", 1.0, 0.18)
	_place()

## One of several sharing the screen: under that keeper's own view, and narrower.
func beside(i: int, n: int) -> void:
	var x := (float(i) + 0.5) / float(n)
	_apart = true
	var w := 600.0
	_box.anchor_left = x
	_box.anchor_right = x
	_box.custom_minimum_size.x = w
	_box.offset_left = -w * 0.5
	_box.offset_right = w * 0.5
	_line.custom_minimum_size.x = w - MARGIN * 2.0

var _apart := false

func _exit_tree() -> void:
	open_now.erase(self)

func _label(parent: Node, size: int, c: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 3)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

# Two keepers talking at once, on one screen: one strip over the other.
func _place() -> void:
	var up := FOOT
	for s in open_now:
		if s == self:
			break
		if is_instance_valid(s) and s._box != null and not _apart:
			up += s._box.size.y + 8.0
	_box.offset_bottom = -up
	_box.offset_top = -up

# ---- what's being said ----

func _say(lines: Array) -> void:
	_lines = lines.duplicate()
	_choices = []
	_show_choices()
	_next()

func _next() -> void:
	_idle = 0.0
	if _lines.is_empty():
		if talk.over:
			shut()
			return
		_choices = talk.choices()
		_lit = 0
		_show_choices()
		if _choices.is_empty():
			shut(1.2)
		return
	_line.text = String(_lines.pop_front())
	_line.visible_characters = 0
	_shown = 0.0
	_wait = 0.0
	_murmur_t = 0.0

func speaking() -> bool:
	return _line.visible_characters >= 0 and _line.visible_characters < _line.text.length()

## Everything they can be told now: [[key, words], ...] (empty while they're talking).
func choices() -> Array:
	return _choices

func line() -> String:
	return _line.text

func _show_choices() -> void:
	for c in _row.get_children():
		_row.remove_child(c)
		c.queue_free()
	for i in _choices.size():
		var l := _label(_row, 16, GOLD if i == _lit else DIM)
		l.text = "%d  %s" % [i + 1, _choices[i][1]] if numbers else String(_choices[i][1])
	_row.visible = not _choices.is_empty()
	_more.text = "%s say it" % confirm_key if not _choices.is_empty() else confirm_key

# ---- what's pressed ----

## On: the rest of this line at once, then the next, then whatever's lit.
func confirm() -> void:
	if _going:
		return
	if speaking():
		_line.visible_characters = -1
		_wait = 0.0
	elif not _choices.is_empty():
		pick(_lit + 1)
	else:
		_next()

func move(d: int) -> void:
	if _choices.is_empty():
		return
	_idle = 0.0
	_lit = posmod(_lit + d, _choices.size())
	_show_choices()

## Say the nth thing (from 1).
func pick(n: int) -> void:
	if _going or n < 1 or n > _choices.size():
		return
	var said: Array = talk.say(String(_choices[n - 1][0]))
	_say(said)

## Close it (after a moment, if given one).
func shut(after: float = 0.0) -> void:
	if _going:
		return
	_going = true
	closed.emit()
	if not is_inside_tree():
		queue_free()
		return
	var tw := create_tween()
	tw.tween_interval(maxf(after, 0.01))
	tw.tween_property(_box, "modulate:a", 0.0, 0.25)
	tw.tween_callback(queue_free)

func is_open() -> bool:
	return not _going

# ---- the frame ----

func _process(delta: float) -> void:
	_place()
	if speaking():
		_shown += delta * SPEECH
		_line.visible_characters = mini(int(_shown), _line.text.length())
		_murmur_t -= delta
		if _murmur_t <= 0.0:
			_murmur_t = _murmur()
		return
	if _going:
		return
	if _choices.is_empty():
		_wait += delta
		if _wait > DWELL + float(_line.text.length()) * DWELL_LETTER:
			_next()
	else:
		_idle += delta
		if _idle > PATIENCE:
			shut()

# A word or two of their voice, no words in it. Returns how long until the next.
func _murmur() -> float:
	var low: bool = TalkStrip.VOICES.get(talk.id, ["low", 1.0])[0] == "low"
	var pitch: float = TalkStrip.VOICES.get(talk.id, ["low", 1.0])[1]
	var at: Vector3 = speaker.global_position + Vector3(0.0, 1.5, 0.0) if speaker != null and is_instance_valid(speaker) and speaker.is_inside_tree() else Vector3.INF
	Audio.murmur(low, pitch, at)
	return randf_range(0.34, 0.62)

## Each one's voice: low or high, and how it's pitched.
const VOICES := {
	"baird": ["low", 0.92], "coull": ["low", 1.06], "geddes": ["low", 0.84], "main": ["low", 1.2],
	"rennie": ["high", 1.05], "duthie": ["high", 0.86], "buchan": ["high", 0.96],
}
