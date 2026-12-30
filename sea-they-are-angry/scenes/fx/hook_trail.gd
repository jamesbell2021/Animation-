class_name HookTrail
extends MeshInstance3D
## The air the head of a boathook goes through: a pale streak behind it while it's going fast,
## gone in a moment. Whoever has the hook says where its head is each frame of a blow (follow);
## it stays in the world where it was made while they go on.

## How long any of it lasts (s); how fast the head must be going for it to show at all, and to
## show as much as it does (m/s).
const LASTS := 0.12
const FROM := 5.0
const FULL := 14.0
## How far back down the shaft from the point it reaches (m).
const WIDE := 0.5
const COLOR := Color(0.80, 0.87, 0.90, 0.34)
## Between one frame's place and the next it's drawn round in so many.
const STEPS := 5

var _seen: Array = []   # [point, down the shaft, how old, how strong], the newest first
var _since := 0.0
var _im: ImmediateMesh

static var _mat: StandardMaterial3D

func _init() -> void:
	name = "HookTrail"
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# After whoever's holding it has been put in their place for the frame.
	process_priority = 900
	_im = ImmediateMesh.new()
	mesh = _im
	visible = false
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat.vertex_color_use_as_albedo = true
		_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	material_override = _mat

## One for `who`, there from the start, so that it's gone through with the rest of the place
## behind the loading line (Rehearsal) and the first blow isn't what the card has to be told of
## it. None where nothing's drawn.
static func on(who: Node3D) -> HookTrail:
	if DisplayServer.get_name() == "headless":
		return null
	var t := HookTrail.new()
	who.add_child(t)
	return t

# (A bit of a streak in it already, though it's hidden: something to be gone through.)
func _ready() -> void:
	for x in 2:
		_seen.append([Vector3(x, 1.0, 0.0), Vector3(x, 1.0, WIDE), 0.0, 1.0])
	_draw_it()
	_seen.clear()
	visible = false

## Where the point of it is now, and which way the shaft goes back from there. `on` while it's
## a blow.
func follow(point: Vector3, back: Vector3, on: bool) -> void:
	if not on and _seen.is_empty():
		return
	var k := 0.0
	if on and not _seen.is_empty() and _since > 0.0:
		k = smoothstep(FROM, FULL, point.distance_to(_seen[0][0]) / _since)
	_since = 0.0
	if not on and float(_seen[0][3]) <= 0.0:
		return
	_seen.push_front([point, point + back * WIDE, 0.0, k])

func _process(delta: float) -> void:
	_since += delta
	if _seen.is_empty():
		return
	for s: Array in _seen:
		s[2] = float(s[2]) + delta
	while not _seen.is_empty() and float(_seen.back()[2]) > LASTS:
		_seen.pop_back()
	_draw_it()

func _draw_it() -> void:
	_im.clear_surfaces()
	visible = false
	var n := _seen.size()
	if n < 2 or not _seen.any(func(s: Array) -> bool: return float(s[3]) > 0.01):
		return
	global_transform = Transform3D.IDENTITY
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in n - 1:
		var a: Array = _seen[i]
		var b: Array = _seen[i + 1]
		var before: Array = _seen[maxi(0, i - 1)]
		var after: Array = _seen[mini(n - 1, i + 2)]
		for j in STEPS + (1 if i == n - 2 else 0):
			var t := float(j) / float(STEPS)
			var left := 1.0 - clampf(lerpf(a[2], b[2], t) / LASTS, 0.0, 1.0)
			var c := COLOR
			c.a *= lerpf(a[3], b[3], t) * left * left
			var end: Vector3 = (a[0] as Vector3).cubic_interpolate(b[0], before[0], after[0], t)
			var root_: Vector3 = (a[1] as Vector3).cubic_interpolate(b[1], before[1], after[1], t)
			_im.surface_set_color(c)
			_im.surface_add_vertex(end)
			_im.surface_set_color(Color(c, 0.0))
			_im.surface_add_vertex(root_)
	_im.surface_end()
	visible = true
