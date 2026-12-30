class_name Fit
extends Node
## How good a picture this computer can draw and still be quick, found out the first time the
## game's started on it. Everybody used to begin with everything on, and on a laptop with no
## graphics card of its own the game crawled until they found the Settings.
##
## It begins with a guess from the kind of card (guess()). Then, under the studio's name and
## in the first moments of the title, it times the card at the title's own view of the rock,
## goes on to the best settings that ought to come in under ENOUGH, times those, and so on
## until it knows (judged()): two or three goes, a second or two. What it finds is kept, and
## it's not looked for again unless the window's made another size, or a new version of the
## game has a good deal more to draw (LOOK). Whoever changes the graphics in Settings has
## chosen for themselves, and is left alone.
##
## It belongs to the title (main.gd), and does nothing while there's nothing to find out.
## Only in the built game. To see it in the project: godot --path . -- --fit

## Which look of the game's it was found out for. (1: up to 2.2.5. 2: scanned surfaces, shadows
## from the lamps and fog with a body to it.) Put it up by one when there's a good deal more to
## draw than there was, or less, and everybody's is found again.
const LOOK := 2
## From the least to the most: the quality and the size of the picture, as Settings has them,
## and about how much there is to do, High at full size being 1. (No two cards are alike in
## that, which is why each one's timed.)
const RUNGS := [[0, 0, 0.35], [0, 1, 0.43], [0, 2, 0.5], [0, 3, 0.57], [0, 4, 0.73], [1, 4, 0.82], [2, 4, 1.0]]
## Thousandths of a second for the title's view. Sixty frames a second leave 16.7 for each,
## and a fight with ninety of them on the quay takes up to half as long again as the title.
const ENOUGH := 11.0
## Near enough to ENOUGH, once it's been timed.
const SLACK := 1.15
## Frames let go by after a change; and how many are timed: so many at least, and then as many
## as come in half a second, but no more than that.
const SETTLE := 6
const TIMED := Vector2i(8, 40)

var _timing := false
var _rung := 0
## The most that's been timed and is quick enough, and the least that has and isn't.
var _fits := -1
var _too_much := RUNGS.size()
var _wait := 0
var _times: Array[float] = []
var _took := 0.0
var _view := RID()
var _vsync := DisplayServer.VSYNC_ENABLED

## Is there anything to find out? (`by` is Settings.graphics_by.)
static func wanted(by: int) -> bool:
	return by == 0 and Loading.shows() and (OS.has_feature("template") or OS.get_cmdline_user_args().has("--fit"))

## Where to begin with this kind of card (RenderingDevice.DeviceType).
static func guess(kind: int) -> int:
	match kind:
		RenderingDevice.DEVICE_TYPE_CPU:
			return 0
		RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU:
			return 2
	return RUNGS.size() - 1

## This rung took so long. The one to time next; or -1 when it's known, and it's best().
func judged(ms: float) -> int:
	if ms <= ENOUGH * SLACK:
		_fits = maxi(_fits, _rung)
	else:
		_too_much = mini(_too_much, _rung)
	# The most that should come in under ENOUGH, going by this one.
	var to := 0
	for k in RUNGS.size():
		if ms * float(RUNGS[k][2]) / float(RUNGS[_rung][2]) <= ENOUGH:
			to = k
	to = mini(to, _too_much - 1)
	return to if to > _fits else -1

func best() -> int:
	return maxi(_fits, 0)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_view = get_viewport().get_viewport_rid()

func _begin() -> void:
	_timing = true
	_fits = -1
	_too_much = RUNGS.size()
	_times.clear()
	_took = 0.0
	_wait = SETTLE * 2
	_rung = RUNGS.size() - 1
	for k in RUNGS.size():
		if RUNGS[k][0] == Settings.quality and RUNGS[k][1] == Settings.scale_idx:
			_rung = k
	RenderingServer.viewport_set_measure_render_time(_view, true)
	# As fast as it will go meanwhile: a card that's waiting for the screen slows itself down
	# to save power, and takes as long over a little as over a lot.
	_vsync = DisplayServer.window_get_vsync_mode()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)

func _end() -> void:
	if _timing:
		_timing = false
		RenderingServer.viewport_set_measure_render_time(_view, false)
		DisplayServer.window_set_vsync_mode(_vsync)

func _exit_tree() -> void:
	_end()

func _process(delta: float) -> void:
	if not wanted(Settings.graphics_by):
		_end()
		return
	if not _timing:
		_begin()
	if _wait > 0:
		_wait -= 1
		return
	# (Not every driver can say how long the card took. Then it's how long the frame did.)
	var ms := RenderingServer.viewport_get_measured_render_time_gpu(_view)
	_times.append(ms if ms > 0.0 else delta * 1000.0)
	_took += delta
	if _times.size() < TIMED.x or (_times.size() < TIMED.y and _took < 0.5):
		return
	# The middle one: a frame that something else got in the way of doesn't count.
	_times.sort()
	ms = _times[_times.size() / 2]
	var to := judged(ms)
	print("Graphics: %s at %d%% takes %.1f ms" % [Settings.QUALITY[RUNGS[_rung][0]], roundi(Settings.SCALES[RUNGS[_rung][1]] * 100.0), ms])
	_take(to if to >= 0 else best())
	if to < 0:
		Settings.graphics_by = Settings.By.GAME
		Settings.save()
		_end()
	Settings.changed.emit()

func _take(rung: int) -> void:
	_times.clear()
	_took = 0.0
	_wait = SETTLE
	if rung == _rung:
		return
	_rung = rung
	Settings.quality = RUNGS[rung][0]
	Settings.scale_idx = RUNGS[rung][1]
	Settings.apply_graphics()
