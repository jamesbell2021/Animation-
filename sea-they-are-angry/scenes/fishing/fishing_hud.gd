class_name FishingHud
extends CanvasLayer
## What's on the screen while somebody's fishing, and it isn't much: how hard the line's
## being pulled (only while something's pulling it), what's been kept, the baits, how much
## of the day's left, a line of help for the first few fish, and the fish itself on a card
## at the side when it's in their hands.

const GOLD := FindCard.GOLD
const PALE := FindCard.PALE
const DIM := FindCard.DIM
const GOOD := Color(0.50, 0.80, 0.62)
const TIGHT := Color(1.0, 0.72, 0.30)
const BAD := Color(1.0, 0.30, 0.20)
const CARD := 384.0
## The line's strain at the right-hand end of the gauge (it breaks over 1).
const TOP := 1.25
## Prompts go once this many have been landed.
const LEARNT := 3

var fishing: Fishing
## How much of the day's gone (0 to 1), or less than nothing for no clock.
var clock := -1.0
## In the story: what the card says it's worth.
var worth: Callable
## Said at the foot of the screen in place of the usual help, if there's anything; and
## no help at all, nor baits (the end of the evening).
var order := ""
var quiet := false

var _ink: Control
var _prompt: Label
var _under: Label
var _note: Label
var _who: Label
var _speech: Label
var _tally: Label
var _tally2: Label
var _dist: Label
var _baits: VBoxContainer
var _bait_rows: Array[Label] = []
var _bait_note: Label
var _bait_nudge := 0.0
var _bang: Label
var _card: PanelContainer
var _end: PanelContainer
var _gauge := 0.0
var _note_t := 0.0
var _speech_t := 0.0
var _t := 0.0
var _casts := 0
var _was := 0
var _boil_told := 0
var _tension := 0.0

func _init() -> void:
	name = "FishingHud"
	layer = 12

func _ready() -> void:
	_ink = Control.new()
	_ink.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ink.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ink.draw.connect(_draw_ink)
	add_child(_ink)
	_prompt = _label(self, "", 23, PALE)
	_under = _label(self, "", 17, DIM)
	_note = _label(self, "", 24, GOLD)
	Fonts.use_title(_note)
	_who = _label(self, "", 16, GOLD)
	_speech = _label(self, "", 22, PALE)
	_dist = _label(self, "", 19, PALE)
	_bang = _label(self, "!", 54, GOLD)
	Fonts.use_title(_bang)
	_tally = _label(self, "", 24, PALE)
	Fonts.use_title(_tally)
	_tally2 = _label(self, "", 16, DIM)
	_tally.position = Vector2(26.0, 20.0)
	_tally2.position = Vector2(27.0, 54.0)
	_baits = VBoxContainer.new()
	_baits.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_baits.add_theme_constant_override("separation", 1)
	add_child(_baits)
	_bait_note = _label(_baits, "", 15, DIM)
	_bait_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bait_note.custom_minimum_size.x = 250.0
	for i in FishData.BAITS.size():
		_bait_rows.append(_label(_baits, "", 18, DIM))
	fishing.angler.said.connect(func(text: String) -> void:
		if text != "":
			tell(text))
	fishing.angler.landed.connect(_show_card)
	fishing.angler.kept.connect(func(_w: Dictionary) -> void: _drop_card())
	fishing.angler.returned.connect(func(_w: Dictionary) -> void: _drop_card())
	fishing.angler.lost.connect(_on_lost)
	_process(0.0)

func _label(parent: Node, text: String, size: int, c: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

# ---- words ----

func fire_name() -> String:
	return "RT" if HordeInput.on_pad(0) else "the left mouse button"

func back_name() -> String:
	return "B" if HordeInput.on_pad(0) else "Right click"

func hit_name() -> String:
	return "RT" if HordeInput.on_pad(0) else "Click"

func stop_name() -> String:
	return "B" if HordeInput.on_pad(0) else Settings.key_name("interact")

## A line of news over the prompts, for a few seconds.
func tell(text: String, seconds: float = 3.2) -> void:
	_note.text = text
	_note_t = seconds

## Somebody by the water says something.
func speak(who: String, text: String, colour: Color = GOLD) -> void:
	_who.text = who
	_who.add_theme_color_override("font_color", colour)
	_speech.text = text
	_speech_t = 2.4 + 0.055 * float(text.length())

func speaking() -> bool:
	return _speech_t > 0.0

func nudge_bait() -> void:
	_bait_nudge = 1.2

func _on_lost(why: String) -> void:
	var words := {
		"early": "Too soon. It dropped it.",
		"late": "Too late. It's had the bait and gone.",
		"snap": "The line's broken." + ("  Let go when it runs." if fishing.landed_n < LEARNT else ""),
		"spool": "It took all the line there was.",
		"slack": "It got a slack line, and threw the hook." + ("  Wind in when it rests." if fishing.landed_n < LEARNT else ""),
		"seal": "The seal's got it.",
	}
	if words.has(why):
		tell(String(words[why]), 3.8)

## Everything on the screen, in words (tests).
func words() -> String:
	var out: Array[String] = []
	for l in find_children("*", "Label", true, false):
		if (l as Label).is_visible_in_tree() and (l as Label).text != "" and (l as Label).modulate.a > 0.1:
			out.append((l as Label).text)
	return "\n".join(out)

# What to do next, and a line under it.
func _help() -> Array:
	var a := fishing.angler
	var green := fishing.landed_n < LEARNT
	if order != "" or quiet:
		return [order, ""]
	var done := "%s puts the rod down." % stop_name() if fishing.may_stop else ""
	match a.state:
		Angler.READY:
			if green and _casts < 4:
				return ["Hold %s to draw back, and let go to cast" % fire_name(), ("The stick turns you.  The d-pad changes the bait.  " if HordeInput.on_pad(0) else "The mouse, or A and D, turns you.  1, 2 and 3 change the bait.  V is their own eyes.  ") + done]
			return ["", done]
		Angler.WAIT:
			if a._nib_t > 0.0:
				return ["Something's at it.  Wait..." if green else "", ""]
			if green:
				if a.bait == 0:
					return ["Wait for the float to go under", "Or hold %s to wind in slowly: they'll chase feathers" % fire_name()]
				return ["Let it lie, and wait for the float to go under", ""]
		Angler.BITE:
			return ["%s now!" % hit_name() if fishing.landed_n < LEARNT + 2 else "", ""]
		Angler.FIGHT:
			if fishing.landed_n < LEARNT:
				if a._mode == "run":
					var way := ("the left stick" if HordeInput.on_pad(0) else ("A" if a.side > 0 else "D"))
					return ["It's running.  Let it take line", "Lean the other way to tire it: %s" % way]
				return ["Hold %s to wind it in" % fire_name(), "Keep the line in the green"]
	return ["", ""]

func _process(delta: float) -> void:
	_t += delta
	var a := fishing.angler
	var w := Vector2(get_viewport().get_visible_rect().size)
	if a.state != _was:
		if a.state == Angler.FLY:
			_casts += 1
		_was = a.state
	var over := _end != null
	var bare: bool = Settings.hud_mode == 2
	# The foot of the screen.
	var help := _help()
	_prompt.text = "" if over else String(help[0])
	_under.text = "" if over else String(help[1])
	_prompt.add_theme_color_override("font_color", GOLD if a.state == Angler.BITE else PALE)
	var low := w.y - 92.0
	if a.state == Angler.FIGHT or a.state == Angler.HAUL:
		low = w.y - 208.0
	_centre(_prompt, w.x * 0.5, low)
	_centre(_under, w.x * 0.5, low + 33.0)
	_note_t = maxf(0.0, _note_t - delta)
	_note.modulate.a = clampf(_note_t * 2.0, 0.0, 1.0)
	_centre(_note, w.x * 0.5, low - 42.0)
	_speech_t = maxf(0.0, _speech_t - delta)
	_speech.modulate.a = clampf(_speech_t * 2.0, 0.0, 1.0)
	_who.modulate.a = _speech.modulate.a
	_centre(_who, w.x * 0.5, low - 104.0)
	_centre(_speech, w.x * 0.5, low - 84.0)
	# What's been kept.
	var n := fishing.caught.size()
	_tally.visible = not bare and not over
	_tally2.visible = _tally.visible
	_tally.text = "" if n == 0 else ("%d fish    %s" % [n, FishData.weight_text(fishing.weight)])
	var best := fishing.heaviest()
	_tally2.text = "" if best.is_empty() else "Best:  %s,  %s" % [String(FishData.ALL[best["id"]]["name"]).to_lower(), FishData.weight_text(float(best["kg"]))]
	# The baits.
	_bait_nudge = maxf(0.0, _bait_nudge - delta)
	var idle: bool = a.state in [Angler.READY, Angler.DRAW]
	_baits.visible = not bare and not over and not quiet and not a.busy()
	_baits.modulate.a = 1.0 if idle else 0.45
	for i in _bait_rows.size():
		var on := i == a.bait
		_bait_rows[i].text = ("" if HordeInput.on_pad(0) else "%d   " % (i + 1)) + String(FishData.BAITS[i])
		_bait_rows[i].add_theme_color_override("font_color", GOLD if on else DIM)
	_bait_note.text = ("Wind in first" if _bait_nudge > 0.0 else (String(FishData.BAIT_NOTES[a.bait]) if idle and fishing.landed_n < LEARNT + 3 else ""))
	_bait_note.add_theme_color_override("font_color", GOLD if _bait_nudge > 0.0 else DIM)
	_baits.reset_size()
	_baits.position = Vector2(26.0, w.y - 24.0 - _baits.get_combined_minimum_size().y)
	# The gauge.
	var want := 1.0 if a.state in [Angler.FIGHT, Angler.HAUL] and not over else 0.0
	_gauge = move_toward(_gauge, want, delta * 5.0)
	_tension = lerpf(_tension, a.tension, 1.0 - exp(-delta * 14.0))
	_dist.visible = _gauge > 0.05 or a.state == Angler.DRAW
	_dist.modulate.a = 1.0 if a.state == Angler.DRAW else _gauge
	_dist.add_theme_color_override("font_color", GOLD if a.state == Angler.DRAW else PALE)
	_dist.add_theme_font_size_override("font_size", 26 if a.state == Angler.DRAW else 19)
	if a.state == Angler.DRAW:
		_dist.text = "%d m" % roundi(a.out_to())
		var at := a._landing()
		var cam := get_viewport().get_camera_3d()
		if cam != null and not cam.is_position_behind(at):
			_centre(_dist, cam.unproject_position(at).x, cam.unproject_position(at).y - 54.0)
	else:
		_dist.text = "%d m" % roundi(a.out)
		_centre(_dist, w.x * 0.5, w.y - 74.0)
	# Over the float when it's gone.
	_bang.visible = a.state == Angler.BITE
	if _bang.visible:
		var cam := get_viewport().get_camera_3d()
		if cam != null and not cam.is_position_behind(a.float_point()):
			var p := cam.unproject_position(a.float_point())
			_centre(_bang, p.x, p.y - 96.0 - 6.0 * absf(sin(_t * 11.0)))
	if fishing.boiling() and _boil_told < 2 and not a.busy():
		if _boil_told == 0 or fishing._boil.left > 12.0:
			_boil_told += 1
			tell("Fish at the top!  Cast in among them.", 4.5)
	_ink.queue_redraw()

func _centre(l: Label, x: float, y: float) -> void:
	l.reset_size()
	l.position = Vector2(x - l.size.x * 0.5, y)

# ---- what's drawn ----

func _draw_ink() -> void:
	var a := fishing.angler
	var w := _ink.size
	if _gauge > 0.01:
		var g := _gauge
		var c := Vector2(w.x * 0.5, w.y - 34.0)
		var r := 132.0
		var a0 := PI * 1.16
		var a1 := PI * 1.84
		_ink.draw_arc(c, r, a0 - 0.02, a1 + 0.02, 60, Color(0.02, 0.03, 0.04, 0.55 * g), 20.0, true)
		for z: Array in [[0.0, 0.075, DIM], [0.075, 0.84, GOOD], [0.84, 1.0, TIGHT], [1.0, TOP, BAD]]:
			_ink.draw_arc(c, r, lerpf(a0, a1, float(z[0]) / TOP), lerpf(a0, a1, float(z[1]) / TOP), 24, Color(z[2] as Color, 0.42 * g), 10.0, true)
		var at := lerpf(a0, a1, clampf(_tension / TOP, 0.0, 1.0))
		var hot := GOOD if _tension < 0.84 else (TIGHT if _tension < 1.0 else BAD)
		if _tension < 0.075:
			hot = PALE
		_ink.draw_arc(c, r, a0, at, 40, Color(hot, 0.95 * g), 10.0, true)
		var d := Vector2(cos(at), sin(at))
		_ink.draw_line(c + d * (r - 15.0), c + d * (r + 15.0), Color(1, 1, 1, g), 3.0, true)
		# How near it is to breaking.
		if a.strain > 0.02:
			var beat := 0.7 + 0.3 * sin(_t * 26.0)
			_ink.draw_arc(c, r + 17.0, a0, lerpf(a0, a1, a.strain), 40, Color(BAD, g * beat), 5.0, true)
		# What's left in it.
		if a.state == Angler.FIGHT:
			_ink.draw_arc(c, r - 17.0, a0 + 0.06, a1 - 0.06, 40, Color(0.02, 0.03, 0.04, 0.45 * g), 5.0, true)
			if a.wind > 0.01:
				_ink.draw_arc(c, r - 17.0, a0 + 0.06, lerpf(a0 + 0.06, a1 - 0.06, a.wind), 40, Color(0.62, 0.80, 0.95, 0.85 * g), 4.0, true)
		# Which way to lean.
		if a.state == Angler.FIGHT and a.side != 0 and a._mode == "run":
			var s := -float(a.side)
			for i in 3:
				var p := c + Vector2(s * (r + 36.0 + 17.0 * float(i)), -46.0)
				var k := 0.35 + 0.65 * clampf(sin(_t * 7.0 - float(i) * 0.9), 0.0, 1.0)
				var pts := PackedVector2Array([p + Vector2(0.0, -13.0), p + Vector2(s * 11.0, 0.0), p + Vector2(0.0, 13.0)])
				_ink.draw_polyline(pts, Color(0, 0, 0, 0.6 * g), 7.0, true)
				_ink.draw_polyline(pts, Color(GOLD, k * g), 4.0, true)
	# The day.
	if clock >= 0.0 and _end == null and Settings.hud_mode != 2:
		var c := Vector2(w.x - 84.0, 72.0)
		var r := 44.0
		_ink.draw_line(c - Vector2(r + 12.0, 0.0), c + Vector2(r + 12.0, 0.0), Color(0, 0, 0, 0.5), 4.0, true)
		_ink.draw_arc(c, r, PI, TAU, 32, Color(0, 0, 0, 0.4), 4.0, true)
		_ink.draw_arc(c, r, PI, TAU, 32, Color(PALE, 0.35), 1.5, true)
		_ink.draw_line(c - Vector2(r + 12.0, 0.0), c + Vector2(r + 12.0, 0.0), Color(PALE, 0.65), 1.5, true)
		var k := lerpf(PI * 1.38, TAU + 0.12, clampf(clock, 0.0, 1.0))
		var at := c + Vector2(cos(k), sin(k)) * r
		var sun := Color(1.0, 0.92, 0.66).lerp(Color(1.0, 0.36, 0.16), smoothstep(0.45, 0.9, clock))
		if at.y < c.y + 5.0:
			_ink.draw_circle(at, 13.0, Color(sun, 0.25))
			_ink.draw_circle(at, 7.5, sun)

# ---- the fish, in their hands ----

func _show_card(what: Dictionary) -> void:
	_drop_card(true)
	var id := String(what["id"])
	var a := FishData.about(id)
	_card = _panel(CARD)
	add_child(_card)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 4)
	_card.add_child(col)
	Fonts.use_title(_label(col, String(a["name"]), 30, GOLD))
	if FishData.is_fish(id):
		var line := "%s,  %d cm" % [FishData.weight_text(float(what["kg"])), roundi(float(what["long"]) * 100.0)]
		_label(col, line, 22, PALE)
		var rec := String(what.get("rec", ""))
		if rec == "new":
			_label(col, "The first you've had.  %d of %d kinds." % [FishData.kinds(), FishData.ORDER.size()], 17, GOOD)
		elif rec == "best":
			_label(col, "The best you've had of them", 17, GOOD)
		else:
			_label(col, "Your best is %s" % FishData.weight_text(FishData.best(id)), 16, DIM)
	var t := _label(col, String(a["text"]), 17, PALE)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.custom_minimum_size.x = CARD - 32.0
	if bool(what.get("seal", false)):
		_label(col, "And the seal went without.", 16, DIM)
	if worth.is_valid() and String(worth.call(what)) != "":
		_label(col, String(worth.call(what)), 17, GOOD)
	var gap := Control.new()
	gap.custom_minimum_size.y = 4.0
	col.add_child(gap)
	_label(col, "%s:  %s" % [hit_name(), "keep it" if FishData.is_fish(id) else "put it by"], 17, PALE)
	_label(col, "%s:  put it back" % back_name(), 17, DIM)
	if fishing.landed_n < LEARNT + 1:
		_label(col, "(Put one back, and the next comes sooner.)", 15, DIM)
	_card.reset_size()
	var w := Vector2(get_viewport().get_visible_rect().size)
	_card.position = Vector2(w.x * 0.045, w.y * 0.5 - _card.get_combined_minimum_size().y * 0.5 + 30.0)
	var home := _card.position.x
	_card.position.x -= 30.0
	_card.modulate.a = 0.0
	var tw := _card.create_tween()
	tw.tween_property(_card, "modulate:a", 1.0, 0.25)
	tw.parallel().tween_property(_card, "position:x", home, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	if String(what.get("rec", "")) in ["new", "best"]:
		Audio.ambient_sfx("find", Vector3.INF, -2.0, 0.0)

func _drop_card(at_once: bool = false) -> void:
	if _card == null:
		return
	var c := _card
	_card = null
	if at_once:
		c.queue_free()
		return
	var tw := c.create_tween()
	tw.tween_property(c, "modulate:a", 0.0, 0.2)
	tw.tween_callback(c.queue_free)

func _panel(wide: float) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.03, 0.045, 0.06, 0.78)
	st.border_color = Color(GOLD, 0.8)
	st.border_width_left = 3
	st.set_corner_radius_all(3)
	st.content_margin_left = 14.0
	st.content_margin_right = 16.0
	st.content_margin_top = 10.0
	st.content_margin_bottom = 12.0
	p.add_theme_stylebox_override("panel", st)
	p.custom_minimum_size.x = wide
	return p

# ---- the end of it ----

## The evening's over: what came of it, in a few lines at the side, and what now.
func end_card(title: String, lines: Array, buttons: Array) -> void:
	_drop_card(true)
	_end = _panel(430.0)
	_end.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_end)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	_end.add_child(col)
	Fonts.use_title(_label(col, title, 32, GOLD))
	for l: Array in lines:
		var t := _label(col, String(l[0]), int(l[1]), l[2])
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.custom_minimum_size.x = 400.0
	var gap := Control.new()
	gap.custom_minimum_size.y = 8.0
	col.add_child(gap)
	var first_b: Button = null
	for b: Array in buttons:
		var btn := Button.new()
		btn.text = String(b[0])
		btn.add_theme_font_size_override("font_size", 21)
		btn.custom_minimum_size.y = 42.0
		btn.pressed.connect(func() -> void:
			Audio.sfx("ui_accept", Vector3.INF, -2.0, 0.0)
			(b[1] as Callable).call())
		btn.focus_entered.connect(func() -> void: Audio.sfx("ui_move", Vector3.INF, -8.0, 0.0))
		col.add_child(btn)
		if first_b == null:
			first_b = btn
	_end.reset_size()
	var w := Vector2(get_viewport().get_visible_rect().size)
	_end.position = Vector2(w.x - 430.0 - 56.0, w.y * 0.5 - _end.get_combined_minimum_size().y * 0.5)
	_end.modulate.a = 0.0
	_end.create_tween().tween_property(_end, "modulate:a", 1.0, 0.8)
	if first_b != null:
		first_b.grab_focus.call_deferred()
