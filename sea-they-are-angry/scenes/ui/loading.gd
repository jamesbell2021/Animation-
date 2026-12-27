class_name Loading
## What's on the screen while the rock is built: a thin line filling up, and one word.
##
## A place is built all at once, in its _ready, and until that's done nothing else is drawn
## and the window answers nobody. The rock takes some seconds: on Windows the window went a
## plain grey for as long as that, and after five seconds Windows says "Not Responding". So
## the building stops for a moment between its parts (at()), to draw how far it has got and
## let the window answer. Then the place is drawn for the first time, a bit more of it at a
## time (done()): that's when the graphics card is told how to draw each thing in it, and it
## takes as long again.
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
## Over the studio's logo (layer 128) and everything else.
const LAYER := 1000
## How much of the line is for the building; the rest is for the first drawing of it. (A
## place that's been drawn before is all building.)
const BUILT := 0.5
## How many goes that's drawn in.
const GOES := 5

static var _window: Window
static var _canvas := RID()
static var _item := RID()
static var _font: Font
static var _word := ""
static var _share := BUILT
## The places drawn already since the game was started: the card has been told about those.
static var _drawn := {}

## Is there a window to draw in? (Not in the tests, and it has no place in a film.)
static func shows() -> bool:
	return DisplayServer.get_name() != "headless" and not OS.has_feature("movie")

static func begin(place: Node, word: String = "Loading") -> void:
	if not shows():
		return
	_share = 1.0 if _drawn.has(place.scene_file_path) else BUILT
	_window = place.get_tree().root
	if RenderingServer.frame_post_draw.is_connected(_gone):
		# One place straight after another: the same line goes on.
		RenderingServer.frame_post_draw.disconnect(_gone)
		RenderingServer.viewport_set_disable_3d(_window.get_viewport_rid(), true)
	if _canvas.is_valid():
		return
	_font = Fonts.logbook()
	_word = word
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
	var room := _window.get_visible_rect().size
	RenderingServer.canvas_item_clear(_item)
	RenderingServer.canvas_item_add_rect(_item, Rect2(-room, room * 3.0), DARK)
	var from := Vector2((room.x - WIDE) * 0.5, room.y * 0.5)
	RenderingServer.canvas_item_add_rect(_item, Rect2(from, Vector2(WIDE, THICK)), LINE)
	RenderingServer.canvas_item_add_rect(_item, Rect2(from, Vector2(WIDE * clampf(done, 0.0, 1.0), THICK)), LIT)
	_font.draw_string(_item, from + Vector2(0.0, 34.0), _word, HORIZONTAL_ALIGNMENT_CENTER, WIDE, SIZE, WORD)
	RenderingServer.force_draw()

## All built, and the camera's where it's to be: draw it, under the line: the sky and the
## air first, then from the nearest things out to the farthest, as many more of them each
## time. The line goes with the next frame, which is the game's own.
static func done(place: Node) -> void:
	if not _canvas.is_valid():
		return
	# (As the place has it: with the screen split, the window's own view draws nothing.)
	RenderingServer.viewport_set_disable_3d(_window.get_viewport_rid(), _window.disable_3d)
	if not _drawn.has(place.scene_file_path):
		_drawn[place.scene_file_path] = true
		_draw_first(place)
	RenderingServer.frame_post_draw.connect(_gone, CONNECT_ONE_SHOT)

static func _draw_first(place: Node) -> void:
	# The camera, or both of them with the screen split.
	var eyes: Array[Camera3D] = []
	var fars: Array[float] = []
	var sizes: Array[float] = []
	for c: Camera3D in place.find_children("*", "Camera3D", true, false):
		if c.current:
			eyes.append(c)
			fars.append(c.far)
			# (Small: nobody sees these, and it's the same things to be told at any size.)
			sizes.append(c.get_viewport().scaling_3d_scale)
			c.get_viewport().scaling_3d_scale = 0.25
	if eyes.is_empty():
		return
	# (The drawing is only told where things are at the end of a frame, or if asked to be.)
	place.propagate_call("force_update_transform", [], true)
	var away := PackedFloat32Array()
	for n: Node3D in place.find_children("*", "GeometryInstance3D", true, false):
		away.append(eyes[0].global_position.distance_to(n.global_position))
	away.sort()
	away.append(INF)
	for k in GOES + 1:
		var reach := away[(away.size() - 1) * k / GOES] if k > 0 else 0.0
		for i in eyes.size():
			eyes[i].far = clampf(reach, eyes[i].near + 1.0, fars[i])
		_show(lerpf(BUILT, 0.96, float(k) / float(GOES)))
	for i in eyes.size():
		eyes[i].far = fars[i]
		eyes[i].get_viewport().scaling_3d_scale = sizes[i]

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
