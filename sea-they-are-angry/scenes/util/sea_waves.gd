class_name SeaWaves
extends RefCounted
## The sea's height in code: what waves.gdshaderinc does on the graphics card, so that
## boats, buoys, floating birds and seals ride the very waves that are drawn. Change one,
## change both.
##
## Weather keeps the clocks (they stand still when the game is paused, and run on faster
## in a storm without ever jumping).

const SURF_PERIOD := 5.6
## [direction, crest to crest (m), height calm, height a full storm adds, where it starts]
const TRAINS := [
	[Vector2(0.990, 0.141), 27.0, 0.022, 0.42, 0.0],
	[Vector2(0.899, 0.438), 14.0, 0.052, 0.20, 1.3],
	[Vector2(0.990, -0.136), 8.6, 0.036, 0.11, 4.1],
	[Vector2(0.597, 0.802), 5.1, 0.022, 0.055, 2.2],
	[Vector2(0.846, -0.533), 3.3, 0.013, 0.026, 5.6],
]

## The sea's clock and the wind's (seconds): the shaders' sea_t and wind_t.
static var sea_t := 0.0
static var wind_t := 0.0

# Where the shores are: [rect, picture of the distance off], up to three of them.
static var _maps: Array = []
## The sea's own material in the place just built.
static var _mat: ShaderMaterial
## How much sea gets into this place, and how far down z the open sea starts.
static var _shelter := 1.0
static var _open_from := Vector2(1e5, 1e5 + 1.0)

static func tick(delta: float, storm: float) -> void:
	sea_t += delta * (1.0 + storm * 0.12)
	wind_t += delta * (1.0 + storm * 1.1)
	RenderingServer.global_shader_parameter_set("sea_t", sea_t)
	RenderingServer.global_shader_parameter_set("wind_t", wind_t)

## Tell it the shores of the place just built, up to three of [rect, height of the ground
## (a call)], and give the sea's material the same.
static func set_place(mat: ShaderMaterial, shores: Array, shelter: float = 1.0, open_from: Vector2 = Vector2(1e5, 1e5 + 1.0)) -> void:
	_maps = []
	_mat = mat
	_shelter = shelter
	_open_from = open_from
	RenderingServer.global_shader_parameter_set("sea_shelter", Vector3(shelter, open_from.x, open_from.y))
	mat.set_shader_parameter("ripple_tex", Look.mipped("res://art/textures/sea_ripples.png"))
	mat.set_shader_parameter("foam_tex", Look.mipped("res://art/textures/sea_foam.png"))
	for i in 3:
		var r := Rect2(9000.0, 9000.0, 1.0, 1.0)
		var img: Image
		if i < shores.size():
			r = shores[i][0]
			img = Baked.take("shore_%d_%d" % [Terrain.chapter, i], Terrain.shore_picture.bind(r, shores[i][1]))
			_maps.append([r, img])
		else:
			img = Image.create(2, 2, false, Image.FORMAT_RF)
		mat.set_shader_parameter("shore_%d" % i, ImageTexture.create_from_image(img))
		mat.set_shader_parameter("shore_rect_%d" % i, Vector4(r.position.x, r.position.y, r.size.x, r.size.y))

## Give something that lies on the sea by a shore the sea's own pictures of it, so that it
## goes up and down with the surf (shaders/shore.gdshaderinc).
static func lend_shores(to: ShaderMaterial) -> void:
	if _mat == null:
		return
	for i in 3:
		for what: String in ["shore_%d" % i, "shore_rect_%d" % i]:
			to.set_shader_parameter(what, _mat.get_shader_parameter(what))

## Tell the sea's material of the rocks standing in the water clear of the shore, each a
## Vector3 (x, z, how far out it reaches), inside `rect`: it breaks white round them.
static func stand_rocks(mat: ShaderMaterial, rect: Rect2, rocks: Array[Vector3]) -> void:
	const CELLS := 4.0      # to the metre
	const FAR := 4.0
	var img := Image.create(int(rect.size.x * CELLS), int(rect.size.y * CELLS), false, Image.FORMAT_RF)
	img.fill(Color(FAR, 0.0, 0.0))
	for r in rocks:
		var c := (Vector2(r.x, r.y) - rect.position) * CELLS
		var n := int(ceilf((r.z + FAR) * CELLS))
		for j in range(maxi(0, int(c.y) - n), mini(img.get_height(), int(c.y) + n + 1)):
			for i in range(maxi(0, int(c.x) - n), mini(img.get_width(), int(c.x) + n + 1)):
				var d := (Vector2(float(i) + 0.5, float(j) + 0.5) - c).length() / CELLS - r.z
				if d < img.get_pixel(i, j).r:
					img.set_pixel(i, j, Color(d, 0.0, 0.0))
	mat.set_shader_parameter("rocks", ImageTexture.create_from_image(img))
	mat.set_shader_parameter("rocks_rect", Vector4(rect.position.x, rect.position.y, rect.size.x, rect.size.y))

## Something alive standing in the sea, for it to break white round (the kraken): its middle,
## the way it's turned (radians), how far out its side is in 24 directions (from its back
## round by its left), where each arm comes up through the water (x, z, how thick; up to 8),
## and how much of it there is (0: none, it isn't there).
static func stand_beast(at: Vector2, yaw: float, sides: PackedFloat32Array, arms: PackedVector3Array, white: float) -> void:
	if _mat == null:
		return
	_mat.set_shader_parameter("beast_white", white)
	if white <= 0.0:
		return
	_mat.set_shader_parameter("beast_at", Vector4(at.x, at.y, cos(yaw), sin(yaw)))
	_mat.set_shader_parameter("beast_round", sides)
	_mat.set_shader_parameter("beast_arms", arms)

static func shelter_at(p: Vector2) -> float:
	return lerpf(_shelter, 1.0, smoothstep(_open_from.x, _open_from.y, p.y))

## Metres out from the nearest shore: negative ashore.
static func shore_dist(p: Vector2) -> float:
	var d := 900.0
	for m: Array in _maps:
		var r: Rect2 = m[0]
		var img: Image = m[1]
		var uv := (p - r.position) / r.size
		var out := Vector2(maxf(maxf(-uv.x, uv.x - 1.0), 0.0), maxf(maxf(-uv.y, uv.y - 1.0), 0.0)) * r.size
		var i := clampi(int(uv.x * float(img.get_width())), 0, img.get_width() - 1)
		var j := clampi(int(uv.y * float(img.get_height())), 0, img.get_height() - 1)
		d = minf(d, img.get_pixel(i, j).r + out.length())
	return d

static func _hash(x: float, y: float) -> float:
	x = fposmod(x * 123.34, 1.0)
	y = fposmod(y * 456.21, 1.0)
	var d := x * (x + 45.32) + y * (y + 45.32)
	return fposmod((x + d) * (y + d), 1.0)

static func _noise(p: Vector2) -> float:
	var i := p.floor()
	var f := p - i
	f = f * f * (Vector2(3.0, 3.0) - 2.0 * f)
	return lerpf(lerpf(_hash(i.x, i.y), _hash(i.x + 1.0, i.y), f.x), lerpf(_hash(i.x, i.y + 1.0), _hash(i.x + 1.0, i.y + 1.0), f.x), f.y)

## How far the sea stands above its level at (x, z).
static func height(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var st := clampf(Weather.storm_now, 0.0, 1.2)
	var h := 0.0
	for t: Array in TRAINS:
		var k := TAU / float(t[1])
		h += sin(k * (t[0] as Vector2).dot(p) - sqrt(9.8 * k) * sea_t + float(t[4])) * (float(t[2]) + float(t[3]) * st)
	h *= 0.62 + 0.76 * _noise(p * 0.028 - Vector2(0.96, 0.26) * sea_t * 0.045)
	var off := shore_dist(p)
	var sh := shelter_at(p)
	h *= _calm(off, sh)
	if off < 9.0:
		var ph := surf_phase(p, off)
		var stand := (1.0 - smoothstep(1.9, 8.5, off)) * smoothstep(0.1, 1.5, off)
		h += pow(0.5 + 0.5 * sin(ph), 3.2) * stand * surf_size(ph) * surf_run(p) * (0.17 + 0.52 * minf(st, 1.0)) * sh * sh
	return h

static func _calm(off: float, sh: float) -> float:
	return (smoothstep(-0.5, 6.0, off) * 0.88 + 0.12) * lerpf(1.0, sh, 0.7)

## How much of the open sea's swell is felt at (x, z), 0 to 1.
static func calm_at(x: float, z: float) -> float:
	var p := Vector2(x, z)
	return _calm(shore_dist(p), shelter_at(p))

## The sea's surface (world y) at a place.
static func y(at: Vector3) -> float:
	return Terrain.SEA_LEVEL + height(at.x, at.z)

## The way up for something `reach` metres across afloat at (x, z).
static func up(x: float, z: float, reach: float = 0.8) -> Vector3:
	var sx := (height(x + reach, z) - height(x - reach, z)) / (2.0 * reach)
	var sz := (height(x, z + reach) - height(x, z - reach)) / (2.0 * reach)
	return Vector3(-sx, 1.0, -sz).normalized()

static func surf_phase(p: Vector2, sd: float) -> float:
	return sea_t * TAU / SURF_PERIOD + 3.3 * sqrt(maxf(sd, 0.0) + 0.5) + _noise(p * 0.11) * 5.0 + _noise(p * 0.031 + Vector2(7.0, 7.0)) * 9.0 + _noise(p * 0.42 + Vector2(3.0, 3.0)) * 1.3

## Since the last wave broke there (0 to 1), and how big it was (0.45 to 1.2).
static func surf_age(phase: float) -> float:
	return fposmod((phase - PI * 0.5) / TAU, 1.0)

static func surf_size(phase: float) -> float:
	var n := floorf((phase - PI * 0.5) / TAU)
	return 0.45 + 0.75 * _hash(n * 0.37, n * 0.11 + 3.1)

## How it differs along the shore (0.45 to 1.25).
static func surf_run(p: Vector2) -> float:
	return 0.45 + 0.8 * _noise(p * 0.17 + Vector2(sea_t * 0.03, 3.0))
