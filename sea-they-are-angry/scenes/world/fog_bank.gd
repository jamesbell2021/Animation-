class_name FogBank
extends Node3D
## The fog itself. A bank that glows from within rolls in across the water at dusk and
## lies just off the shore all night. Before each landing a tongue of it pushes up that
## beach, and what comes out of the sea comes out of it, dark against its glow. Lights
## hold it off: the lamp, lit windows, the camp while its lights burn (and, in the
## harbour, every street lamp that's relit). Atmosphere owns one and drives it with the
## phase; the spawner's landings call tongue().
##
## It's drawn twice over. Near by it's the air itself (shaders/sea_fog.gdshader, `body`):
## the lamps, the lantern and the lighthouse's beam light it up, whatever stands in them cuts
## its shape out of it, and there's mist of it along the ground. Beyond where the air's worked
## out, and from high above, it's three stacked sheets (shaders/fog_bank.gdshader).

const LAYERS := [0.35, 1.0, 2.1]
## Its sheets are drawn in turn, lowest first, and before everything else that's
## see-through (a sheet's sorting_offset: as if it were this far behind where it is, and
## Atmosphere's sheets of mist half as far). Flames, smoke and spray are nearer than the
## bank is, and it was being ruled across them in white lines.
const BEHIND := 4000.0
## (To the horizon: from down by the water you'd see where they stop.)
const SIZE := 1800.0
## How far off the shore the bank lies by phase (day, dusk, night, dawn), in metres.
const GAPS := [70.0, 16.0, 7.0, 40.0]
const DENSITY := [0.0, 0.75, 0.95, 0.35]
## How thick the mist lies along the ground in each phase.
const MIST := [0.0, 0.55, 1.0, 0.7]
const TONGUE_TIME := 14.0
const TONGUE_REACH := 10.0
const MAX_TONGUES := 4
const MAX_HOLES := 16

var density := 0.0
var mist := 0.0
## The thin haze over the whole of the place (main.gd's "vfog"), thickest down by the sea and
## gone by the time it's over the roofs: the hills and the sky behind them fade alike.
var haze := 0.0
## How much more of the mist there is to see for a camera that looks straight down (it only
## looks through a metre of it): Hold the Town's.
var from_above := 0.0
## The bank by itself, `share` of what it is (Hold the Town draws it off between waves).
var share := 1.0
## The Escape: how far she's come (the billows go by her).
var scroll := Vector2.ZERO
var gap := 70.0
var flood := 0.0
## The islands the bank lies round: [centre x, z, half x, half z, yaw] each.
var isles: Array = []
var _mats: Array[ShaderMaterial] = []
var _sheets: Array[MeshInstance3D] = []
## The fog as the air itself, over the whole of the place.
var body: FogVolume
var _body_mat: ShaderMaterial
var _gone := Vector2.ZERO
var _blown: Array = []       # [Vector3 (x, z, how wide), float (how long ago)]
var _tongues: Array = []     # [Vector3 at, float age]
var _tween: Tween
var _open := PackedFloat32Array()
## The first of the flood's sheets among the children (none until add_flood_layers).
var _flood_from := 9999

func _ready() -> void:
	name = "FogBank"
	_here = self
	# (What holds it off may move while the rest is held: the kraken, coming up.)
	process_mode = Node.PROCESS_MODE_ALWAYS
	if isles.is_empty():
		isles = [
			[0.0, 0.0, Terrain.COAST + 1.5, Terrain.COAST + 1.5, 0.0],
			[Terrain.HOLM_C.x, Terrain.HOLM_C.y, Terrain.HOLM_HALF.x + 1.0, Terrain.HOLM_HALF.y + 1.0, 0.0],
			[Terrain.ISLET_C.x, Terrain.ISLET_C.y, Terrain.ISLET_HALF.x, Terrain.ISLET_HALF.y, deg_to_rad(Terrain.ISLET_YAW)],
		]
	for i in LAYERS.size():
		_add_sheet(Terrain.SEA_LEVEL + float(LAYERS[i]), float(i) / float(LAYERS.size() - 1))
	_build_body()
	_push_isles()
	_push()

# One volume of fog the size of the world.
func _build_body() -> void:
	_body_mat = ShaderMaterial.new()
	_body_mat.shader = load("res://shaders/sea_fog.gdshader")
	var n := FastNoiseLite.new()
	n.seed = 31
	n.frequency = 0.07
	n.fractal_octaves = 3
	var billows := NoiseTexture3D.new()
	billows.width = 48
	billows.height = 32
	billows.depth = 48
	billows.seamless = true
	billows.noise = n
	_body_mat.set_shader_parameter("billows", billows)
	_body_mat.set_shader_parameter("sea", Terrain.SEA_LEVEL)
	# What the mist lies on.
	var r: Rect2 = HarbourMap.GRID if Terrain.chapter == 2 else ROCKS
	if Terrain.chapter != 3:
		var low: Image = Baked.take("fog_ground_%d" % Terrain.chapter, _ground_picture.bind(r))
		_body_mat.set_shader_parameter("ground", ImageTexture.create_from_image(low))
	_body_mat.set_shader_parameter("ground_rect", Vector4(r.position.x, r.position.y, r.size.x, r.size.y))
	body = FogVolume.new()
	body.name = "Body"
	body.shape = RenderingServer.FOG_VOLUME_SHAPE_WORLD
	body.material = _body_mat
	body.visible = false
	add_child(body)

## The three islands and the water between them.
const ROCKS := Rect2(-32.0, -56.0, 112.0, 88.0)
const GROUND_STEP := 2.0

# How high the ground is, all over `r`, a dot to every two metres.
static func _ground_picture(r: Rect2) -> Image:
	var img := Image.create(int(r.size.x / GROUND_STEP), int(r.size.y / GROUND_STEP), false, Image.FORMAT_RH)
	for j in img.get_height():
		for i in img.get_width():
			var h := Terrain.height_at(r.position.x + (float(i) + 0.5) * GROUND_STEP, r.position.y + (float(j) + 0.5) * GROUND_STEP)
			img.set_pixel(i, j, Color(maxf(h, Terrain.SEA_LEVEL), 0.0, 0.0))
	return img

func _add_sheet(y: float, layer_k: float) -> void:
	var sheet := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(SIZE, SIZE)
	sheet.mesh = pm
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/fog_bank.gdshader")
	m.set_shader_parameter("layer", layer_k)
	sheet.material_override = m
	sheet.position = Vector3(20.0, y, -6.0)
	sheet.sorting_offset = -BEHIND + 100.0 * _mats.size()
	sheet.visible = false
	add_child(sheet)
	_sheets.append(sheet)
	_mats.append(m)

## Higher sheets for when the bank comes over the land (Kirkhaven's last night): at these
## heights, drawn only while `flood` is up. The sea's sheets lie below a quay.
func add_flood_layers(heights: Array) -> void:
	_flood_from = _mats.size()
	for i in heights.size():
		_add_sheet(float(heights[i]), lerpf(0.25, 1.0, float(i) / float(maxi(heights.size() - 1, 1))))
	_push_isles()
	_push()

func _push_isles() -> void:
	var v: Array[Vector4] = []
	var yaws: Array[float] = []
	for i in 3:
		if i < isles.size():
			var a: Array = isles[i]
			v.append(Vector4(a[0], a[1], a[2], a[3]))
			yaws.append(float(a[4]))
		else:
			v.append(Vector4(9999.0, 9999.0, 1.0, 1.0))
			yaws.append(0.0)
	for m: ShaderMaterial in _mats + [_body_mat]:
		if m != null:
			m.set_shader_parameter("isles", v)
			m.set_shader_parameter("isle_yaw", yaws)

## Ease the bank to a phase's place: `p` a Cycle.Phase, `thick` scales it (weather).
## `low` does the mist along the ground.
func apply(p: int, duration: float, thick: float = 1.0, low: float = 1.0) -> void:
	var want_gap: float = GAPS[p]
	var want_d: float = float(DENSITY[p]) * thick
	var want_mist: float = float(MIST[p]) * low
	if _tween != null and _tween.is_valid():
		_tween.kill()
	if duration <= 0.0:
		gap = want_gap
		density = want_d
		mist = want_mist
		_push()
		return
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(self, "gap", want_gap, duration).set_trans(Tween.TRANS_SINE)
	_tween.tween_property(self, "density", want_d, duration * 0.6)
	_tween.tween_property(self, "mist", want_mist, duration)

## A tongue of fog up the shore at `at` (a landing about to happen).
func tongue(at: Vector3) -> void:
	_tongues.append([at, 0.0])
	while _tongues.size() > MAX_TONGUES:
		_tongues.pop_front()

func _tongue_radius(age: float) -> float:
	# Out over a few seconds, held, then drawn back.
	var k := age / TONGUE_TIME
	return TONGUE_REACH * smoothstep(0.0, 0.25, k) * (1.0 - smoothstep(0.7, 1.0, k))

## Something's gone off at `at`: the fog's blown off it, `wide` metres round, and rolls in again.
static func blast(at: Vector3, wide: float) -> void:
	if is_instance_valid(_here):
		_here.blow(at, wide)

## The fog of the place that's open.
static var _here: FogBank

func blow(at: Vector3, wide: float) -> void:
	_blown.append([Vector3(at.x, at.z, wide), 0.0])
	if _blown.size() > 3:
		_blown.pop_front()

const BLOWN_OUT := 0.18
const BLOWN_BACK := 3.2

# How far across it is, this long after.
func _blown_wide(b: Array) -> float:
	var t: float = b[1]
	return (b[0] as Vector3).z * smoothstep(0.0, BLOWN_OUT, t) * (1.0 - smoothstep(0.5, BLOWN_BACK, t))

## How fast it draws back from a light, and how fast it comes in again when one goes out (m
## a second). (It used to be there, all of it, in the same frame the lamp died.)
const DRAWS_OFF := 24.0
const CREEPS_IN := 5.0
## What holds it off: any node with `fog_hole() -> Vector3` (x, z, radius; radius 0 when it's
## dark) in the group "fog_lights". With `fog_open() -> float` too, it's only thinned there,
## that much (0 to 1), and thinned as well between the eye and what's in the hole.
## What it's held off by as it is now: [x, z, how far across, how open] for each thing.
var _held := {}
var _step := 0.0

func _holes() -> Array[Vector3]:
	var out: Array[Vector3] = []
	_open.clear()
	if not is_inside_tree():
		return out
	var now := {}
	for n in get_tree().get_nodes_in_group("fog_lights"):
		if not n.has_method("fog_hole"):
			continue
		var h: Vector3 = n.fog_hole()
		var id: int = n.get_instance_id()
		if _held.has(id):
			var was: float = _held[id][2]
			h.z = move_toward(was, h.z, _step * (DRAWS_OFF if h.z > was else CREEPS_IN))
		now[id] = [h.x, h.y, h.z, 2.0 + float(n.fog_open()) if n.has_method("fog_open") else 1.0]
	# (And what's gone altogether.)
	for id: int in _held:
		if not now.has(id):
			var was: Array = _held[id]
			was[2] = move_toward(float(was[2]), 0.0, _step * CREEPS_IN)
			if float(was[2]) > 0.05:
				now[id] = was
	_held = now
	var all := now.values().filter(func(h: Array) -> bool: return float(h[2]) > 0.05)
	if all.size() > MAX_HOLES:
		# (More than it's drawn with, every lamp lit and the sea boiling: where it's boiling
		# first, and then what's nearest whoever's looking.)
		var cam := get_viewport().get_camera_3d()
		var eye := Vector2(cam.global_position.x, cam.global_position.z) if cam != null else Vector2.ZERO
		var far := func(h: Array) -> float: return Vector2(h[0], h[1]).distance_to(eye) - float(h[2]) - (1000.0 if float(h[3]) > 2.0 else 0.0)
		all.sort_custom(func(a: Array, b: Array) -> bool: return far.call(a) < far.call(b))
	for b: Array in _blown:
		var at: Vector3 = b[0]
		out.append(Vector3(at.x, at.y, _blown_wide(b)))
		_open.append(2.95)
	for h: Array in all:
		out.append(Vector3(h[0], h[1], h[2]))
		_open.append(h[3])
	return out

func _process(delta: float) -> void:
	_step = delta
	if not get_tree().paused:
		for t in _tongues:
			t[1] = float(t[1]) + delta
		for b: Array in _blown:
			b[1] = float(b[1]) + delta
		while not _blown.is_empty() and float(_blown[0][1]) > BLOWN_BACK:
			_blown.pop_front()
		var wind := Weather.wind_now
		_gone += (Vector2(wind.x, wind.z).limit_length(3.0) * 0.35 + Vector2(0.3, 0.1)) * delta
	while not _tongues.is_empty() and float(_tongues[0][1]) > TONGUE_TIME:
		_tongues.pop_front()
	_push()
	_step = 0.0

func _push() -> void:
	var on := density > 0.01
	var tv: Array[Vector4] = []
	for i in MAX_TONGUES:
		if i < _tongues.size():
			var at: Vector3 = _tongues[i][0]
			tv.append(Vector4(at.x, at.z, _tongue_radius(float(_tongues[i][1])), 1.0))
		else:
			tv.append(Vector4(0.0, 0.0, 0.0, 0.0))
	var hv: Array[Vector4] = []
	var holes := _holes()
	for i in MAX_HOLES:
		if i < holes.size():
			hv.append(Vector4(holes[i].x, holes[i].y, holes[i].z, _open[i]))
		else:
			hv.append(Vector4(0.0, 0.0, 0.0, 0.0))
	for i in _sheets.size():
		_sheets[i].visible = on and (i < _flood_from or flood > 0.01)
		if _sheets[i].visible:
			_tell(_mats[i], tv, hv)
	if body != null:
		body.visible = on or mist > 0.01 or haze > 0.0
		if body.visible:
			_tell(_body_mat, tv, hv)
			var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
			var down := maxf(0.0, cam.global_basis.z.y) if cam != null else 0.0
			_body_mat.set_shader_parameter("mist", mist * (1.0 + from_above * down * down))
			_body_mat.set_shader_parameter("haze", haze)

func _tell(m: ShaderMaterial, tv: Array[Vector4], hv: Array[Vector4]) -> void:
	m.set_shader_parameter("density", density * share)
	m.set_shader_parameter("gap", gap)
	m.set_shader_parameter("flood", flood)
	m.set_shader_parameter("tongues", tv)
	m.set_shader_parameter("holes", hv)
	m.set_shader_parameter("gone", _gone)
	m.set_shader_parameter("scroll", scroll)
