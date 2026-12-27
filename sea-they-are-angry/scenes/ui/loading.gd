class_name Loading
## What's on the screen while the rock is built: a thin line filling up, and one word.
##
## A place is built all at once, in its _ready, and until that's done nothing else is drawn
## and the window answers nobody. The rock takes some seconds: on Windows the window went a
## plain grey for as long as that, and after five seconds Windows says "Not Responding". So
## the building stops for a moment between its parts (at()), to draw how far it has got and
## let the window answer. Then, the first time it's opened, the place is gone through behind
## the line (done(), Rehearsal): that's when the graphics card is told how to draw each thing
## in it, and it takes as long again.
##
## The line is drawn by the RenderingServer, with no nodes: what a node has to draw is only
## drawn on the next frame, and that's after all of it.
##
## What the window shows before this can be, from the moment it opens, is a picture of the
## same thing (art/ui/loading.png, made by tools/make_loading_picture.gd).

## The window's colour before anything is drawn on it, and the studio's logo's (project.godot).
const DARK := Color(0.02, 0.02, 0.03)
const LINE := Color(0.95, 0.93, 0.9, 0.16)
const LIT := Color(1.0, 0.72, 0.34)
const WORD := Color(0.62, 0.6, 0.58)
const WIDE := 300.0
const THICK := 2.0
const SIZE := 20
const SMALL := 17
## The rehearsal's a second or so on a card that has seen it all before. When it's been as
## long as this (ms), it hasn't, and the line says so.
const LONG := 3000
## Over the studio's logo (layer 128) and everything else.
const LAYER := 1000
## How much of the line is for the building; the rest is for the rehearsal. (A place that's
## been gone through before is all building.)
const BUILT := 0.5

static var _window: Window
static var _canvas := RID()
static var _item := RID()
static var _font: Font
static var _share := BUILT
static var _glance := false
## The places gone through already since the game was started: the card has been told about
## those.
static var _drawn := {}
static var _now: Rehearsal
static var _since := 0

## Is there a window to draw in? (Not in the tests, and it has no place in a film.)
static func shows() -> bool:
	return DisplayServer.get_name() != "headless" and not OS.has_feature("movie")

## Is the line up? (Whatever's behind it isn't being played yet.)
static func up() -> bool:
	return _canvas.is_valid()

## Has this place still to be gone through?
static func new_to(place: Node) -> bool:
	return shows() and not _drawn.has(_as_seen(place, false))

## (With `glance`, it's only to be looked at: Rehearsal.)
static func begin(place: Node, glance: bool = false) -> void:
	if not shows():
		return
	if _now != null:
		# The last one was left before it had been gone through.
		_now.stop()
		_now = null
		_since = 0
	_glance = glance
	_share = BUILT if new_to(place) and not _drawn.has(_as_seen(place, _glance)) else 1.0
	_window = place.get_tree().root
	if _canvas.is_valid():
		# One place straight after another: the same line goes on.
		if RenderingServer.frame_post_draw.is_connected(_gone):
			RenderingServer.frame_post_draw.disconnect(_gone)
		RenderingServer.viewport_set_disable_3d(_window.get_viewport_rid(), true)
		return
	_font = Fonts.logbook()
	_canvas = RenderingServer.canvas_create()
	_item = RenderingServer.canvas_item_create()
	RenderingServer.canvas_item_set_parent(_item, _canvas)
	var view := _window.get_viewport_rid()
	RenderingServer.viewport_attach_canvas(view, _canvas)
	RenderingServer.viewport_set_canvas_stacking(view, _canvas, LAYER, 0)
	# Nothing of a half-built place: it would all have to be got ready to be drawn. And
	# nobody in it is told of a key or a click.
	RenderingServer.viewport_set_disable_3d(view, true)
	_window.gui_disable_input = true
	_window.close_requested.connect(_closed)
	at(0.0)

## So much of it is built, from 0 to 1.
static func at(built: float) -> void:
	if _canvas.is_valid():
		_show(built * _share)

static func _show(done: float) -> void:
	# (Not force_process_and_drop_events(), which is for this, says the manual: on Windows
	# it drops the closing of the window too, and the window goes and the game doesn't.)
	DisplayServer.process_events()
	if not RenderingServer.render_loop_enabled:
		return
	_draw(done)
	RenderingServer.force_draw()

static func _draw(done: float) -> void:
	var room := _window.get_visible_rect().size
	RenderingServer.canvas_item_clear(_item)
	RenderingServer.canvas_item_add_rect(_item, Rect2(-room, room * 3.0), DARK)
	var from := Vector2((room.x - WIDE) * 0.5, room.y * 0.5)
	RenderingServer.canvas_item_add_rect(_item, Rect2(from, Vector2(WIDE, THICK)), LINE)
	RenderingServer.canvas_item_add_rect(_item, Rect2(from, Vector2(WIDE * clampf(done, 0.0, 1.0), THICK)), LIT)
	_font.draw_string(_item, from + Vector2(0.0, 34.0), "Loading", HORIZONTAL_ALIGNMENT_CENTER, WIDE, SIZE, WORD)
	if _since > 0 and Time.get_ticks_msec() - _since > LONG:
		_font.draw_string(_item, from + Vector2(-WIDE, 64.0), "The first time takes longer.", HORIZONTAL_ALIGNMENT_CENTER, WIDE * 3.0, SMALL, WORD)

## All built, and the camera's where it's to be. The line goes with the next frame, which is
## the game's own; the first time, when the place has been gone through.
##
## (That's in the engine's own frames, after the building. What's made in code is only given
## its shaders at the end of one: drawn from in the middle of the building it was all to be
## done again at the first real frame.)
static func done(place: Node) -> void:
	if not _canvas.is_valid():
		return
	# (As the place has it: with the screen split, the window's own view draws nothing.)
	RenderingServer.viewport_set_disable_3d(_window.get_viewport_rid(), _window.disable_3d)
	var what := _as_seen(place, _glance)
	if new_to(place) and not _drawn.has(what):
		var now := Rehearsal.new()
		_now = now
		_since = Time.get_ticks_msec()
		now.run(place, _glance, _gone_through)
		while now.going_on():
			await RenderingServer.frame_post_draw
			# (If it ever got stuck, nobody would be let in.)
			if Engine.get_frames_drawn() > now.beat + 4:
				now.stop()
		if _now != now:
			return
		_now = null
		_since = 0
		if now.through:
			_drawn[what] = true
	RenderingServer.frame_post_draw.connect(_gone, CONNECT_ONE_SHOT)

# (Each quality of graphics has its own way of drawing all of it.)
static func _as_seen(place: Node, glance: bool) -> String:
	return "%s, %s%s" % [place.scene_file_path, Settings.QUALITY[Settings.quality], " at a glance" if glance else ""]

static func _gone_through(share: float) -> void:
	_draw(lerpf(BUILT, 1.0, share))

# The window's been closed: the game ends with this frame, so no more's drawn, and it's soon.
static func _closed() -> void:
	RenderingServer.render_loop_enabled = false

static func _gone() -> void:
	_window.gui_disable_input = false
	_window.close_requested.disconnect(_closed)
	RenderingServer.viewport_remove_canvas(_window.get_viewport_rid(), _canvas)
	RenderingServer.free_rid(_item)
	RenderingServer.free_rid(_canvas)
	_canvas = RID()
	_item = RID()
