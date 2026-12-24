class_name StackArt
extends RefCounted
## All the game's art, made in code from little voxel models: no image files to manage.
##
## SPRITE STACKING: a model is cut into horizontal slices (one per voxel layer). To draw it, every
## slice is drawn rotated to the ship's heading, each one nudged a pixel further up the screen.
## The stack reads as a chunky 3D object seen from above at an angle, and it can turn smoothly
## to any heading without drawing 8 or 16 separate rotation frames by hand.
##
## Moving things (ships, crates, kegs) keep their slices in an atlas: one row, one cell per layer.
## Things that never rotate (islands, ports) are baked down into a single picture once.

# --- Ship model --------------------------------------------------------------------------------
const SHIP_CW := 40      # slice cell size; the model points along +x
const SHIP_CH := 20
const SHIP_LAYERS := 28
# --- Pickup / keg models -----------------------------------------------------------------------
const SMALL_C := 12
const SMALL_LAYERS := 10
# --- Baked scenery -----------------------------------------------------------------------------
const ISLAND_ZMAX := 22
const PORT_ZMAX := 34
const PORT_W := 240
const PORT_H := 420

static var _ship_cache := {}
## Festive mode: cargo crates become wrapped presents. Set once by the view at startup.
static var festive := false
static var _small_cache := {}


# =============================================================================================
# Ships
# =============================================================================================

## Slices for one ship look. cargo = crates on deck; white = a flat white silhouette (hit flash).
static func ship_atlas(team: int, cargo: bool, white := false) -> ImageTexture:
	var key := "%d_%s_%s_%s" % [team if not white else -1, cargo, white, festive]
	if _ship_cache.has(key):
		return _ship_cache[key]
	var col: Color = C.TEAM_COLORS[team % C.TEAM_COLORS.size()]
	var img := Image.create(SHIP_CW * SHIP_LAYERS, SHIP_CH, false, Image.FORMAT_RGBA8)
	for z in SHIP_LAYERS:
		for y in range(-SHIP_CH / 2, SHIP_CH / 2):
			for x in range(-SHIP_CW / 2, SHIP_CW / 2):
				var c := _ship_voxel(x, y, z, col, cargo)
				if c.a > 0.0:
					img.set_pixel(z * SHIP_CW + x + SHIP_CW / 2, y + SHIP_CH / 2, Color.WHITE if white else c)
	var tex := ImageTexture.create_from_image(img)
	_ship_cache[key] = tex
	return tex


## Half-width of the hull at length position x on layer z (negative = no hull there).
static func _hull_hw(x: float, z: int) -> float:
	var zc := mini(z, 6)
	var w: float = [1.6, 2.6, 3.6, 4.4, 5.0, 5.5, 5.6][zc]
	var bow := 13.0 - (6 - zc) * 0.7      # lower layers are shorter: the hull curves under
	var stern := -13.0 + (6 - zc) * 0.45
	if x > bow or x < stern:
		return -1.0
	if x > 2.0:
		var k := (x - 2.0) / (bow - 2.0)
		return w * (1.0 - pow(k, 1.7))
	if x < -8.0:
		var k := (-8.0 - x) / (-8.0 - stern)
		return w * (1.0 - 0.35 * k * k)
	return w


static func _in_hull(x: int, y: int, z: int) -> bool:
	return absf(y + 0.5) < _hull_hw(x, z)


static func _hull_edge(x: int, y: int, z: int) -> bool:
	return _in_hull(x, y, z) and not (_in_hull(x + 1, y, z) and _in_hull(x - 1, y, z) and _in_hull(x, y + 1, z) and _in_hull(x, y - 1, z))


static func _ship_voxel(x: int, y: int, z: int, team: Color, cargo: bool) -> Color:
	var dy := absf(y + 0.5)   # distance from the centre line (the hull is 2n pixels wide)
	var clear := Color(0, 0, 0, 0)
	# --- Hull and deck ---
	if z <= 6 and _in_hull(x, y, z):
		var edge := _hull_edge(x, y, z)
		match z:
			0, 1:
				return C.HULL_DARK
			2:
				return C.HULL_DARK if edge else C.HULL
			3:
				return C.HULL if edge else C.HULL_LIGHT
			4:
				return C.HULL_LIGHT if edge else C.HULL
			5:
				return team.darkened(0.25) if edge else C.HULL   # the coloured wale stripe
			6:
				if edge:
					return C.HULL_DARK
				return C.DECK_LINE if posmod(y, 3) == 0 else C.DECK
	# Rail around the deck.
	if z == 7 and _hull_edge(x, y, 6):
		return C.HULL_LIGHT
	# --- Stern cabin ---
	if x >= -13 and x <= -8 and dy < 4.6 and _in_hull(x, y, 6):
		if z >= 7 and z <= 9:
			if z == 8 and x == -13 and (y == -3 or y == 2):
				return Color("ffd27a")   # lit stern windows
			return C.HULL if (x == -13 or x == -8 or dy > 3.6) else C.HULL_LIGHT
		if z == 10:
			return Color("4a2620") if (x == -13 or x == -8 or dy > 3.6) else Color("6a3428")
	# --- Cargo crates ---
	if cargo and z >= 7:
		for b in [[-6, -2, -4, -1, 9], [-6, -2, 0, 3, 8], [5, 8, -2, 1, 9]]:
			if x >= b[0] and x <= b[1] and y >= b[2] and y <= b[3] and z <= b[4]:
				var e: bool = x == b[0] or x == b[1] or y == b[2] or y == b[3] or z == b[4]
				if festive:
					# Presents: red, green or blue paper with a gold ribbon across the middle.
					var mx: int = (b[0] + b[1]) / 2
					var my: int = (b[2] + b[3]) / 2
					if x == mx or y == my:
						return Color("ffd23f")
					var paper: Color = [Color("d42a2a"), Color("2a9a3a"), Color("3a6ad4")][posmod(b[0] + b[2], 3)]
					return paper.darkened(0.3) if e else paper
				return Color("7a4f25") if e else Color("c89552")
	# --- Bowsprit ---
	if dy < 1.0 and ((z == 6 and x >= 12 and x <= 14) or (z == 7 and x >= 14 and x <= 17)):
		return C.HULL_DARK
	# --- Main mast and sail ---
	if (x == 0 or x == 1) and dy < 1.0 and z >= 7 and z <= 26:
		return C.MAST
	if (z == 10 or z == 23) and (x == 2 or x == 3) and dy < 7.5 - (1.0 if z == 23 else 0.0):
		return C.MAST   # the yards the sail hangs from
	if z >= 11 and z <= 22:
		var half := 7.0 - (z - 11) * 0.09
		if dy < half:
			var bulge := 3 + int(round(1.8 * (1.0 - pow(dy / 7.0, 2.0))))
			if x == bulge or (x == bulge - 1 and dy < half - 1.5):
				if z == 16 or z == 17:
					return team
				if dy > half - 1.0 or z == 11 or z == 22:
					return C.SAIL_SHADE
				return C.SAIL
	# --- Jib (the triangular foresail) ---
	if dy < 1.0 and x >= 6 and x <= 15 and z >= 8:
		var top := 8 + int((15 - x) * 1.35)
		if z <= mini(top, 20):
			return C.SAIL_SHADE if z == top or x == 15 else C.SAIL
	# --- Mizzen mast and sail (behind the main mast, above the cabin) ---
	if x == -10 and dy < 1.0 and z >= 11 and z <= 21:
		return C.MAST
	if z >= 13 and z <= 19:
		var mh := 4.6
		if dy < mh:
			var mb := -9 + int(round(1.2 * (1.0 - pow(dy / 4.6, 2.0))))
			if x == mb:
				if z == 16:
					return team
				return C.SAIL_SHADE if dy > mh - 1.0 or z == 13 or z == 19 else C.SAIL
	# --- Flag, streaming aft from the masthead ---
	if (z == 25 or z == 26) and dy < 1.0 and x <= -1 and x >= -6:
		return team if (x + z) % 5 != 0 else team.darkened(0.2)
	return clear


# =============================================================================================
# Pickups and powder kegs (small spinning stacks)
# =============================================================================================

## kind: a C.Pick value, or -1 for a live powder keg (a floating mine).
static func small_atlas(kind: int) -> ImageTexture:
	if _small_cache.has(kind):
		return _small_cache[kind]
	var img := Image.create(SMALL_C * SMALL_LAYERS, SMALL_C, false, Image.FORMAT_RGBA8)
	for z in SMALL_LAYERS:
		for y in range(-SMALL_C / 2, SMALL_C / 2):
			for x in range(-SMALL_C / 2, SMALL_C / 2):
				var c := _small_voxel(kind, x, y, z)
				if c.a > 0.0:
					img.set_pixel(z * SMALL_C + x + SMALL_C / 2, y + SMALL_C / 2, c)
	var tex := ImageTexture.create_from_image(img)
	_small_cache[kind] = tex
	return tex


static func _small_voxel(kind: int, x: int, y: int, z: int) -> Color:
	var clear := Color(0, 0, 0, 0)
	var fx := x + 0.5
	var fy := y + 0.5
	var r := sqrt(fx * fx + fy * fy)
	if kind == -1 or kind == C.Pick.MINES:
		# A barrel: hoops, a band, a lid with a fuse.
		if z > 7:
			return Color("e8e0c0") if (kind == -1 and z == 8 and x == 0 and y == 0) else clear
		if r < 4.2 - (0.6 if z == 0 or z == 7 else 0.0):
			if z == 7:
				return Color("4a3020") if r > 3.0 else Color("6b4428")
			if z == 2 or z == 5:
				return Color("2a2a2a")
			if z == 3 or z == 4:
				return Color("c42a2a") if kind == -1 else Color("101010")
			return C.HULL if r > 3.2 else C.HULL_LIGHT
		return clear
	if kind == C.Pick.COIN:
		var rad := [4.6, 3.8, 2.9, 1.9, 0.9]
		if z < rad.size() and r < rad[z]:
			if (x + y + z) % 4 == 0:
				return Color("fff3a0")
			return Color("ffd23f") if r < rad[z] - 1.0 else Color("c99a18")
		return clear
	if kind == C.Pick.CHEST:
		# A long, dark chest with gold straps and a domed lid.
		if x < -6 or x >= 6 or z > 7 or absf(fy) > (4.0 if z < 5 else 4.0 - (z - 4) * 0.9):
			return clear
		if x == -4 or x == 3 or z == 4 or (absi(x) < 2 and z == 3):
			return Color("ffd23f") if z != 4 else Color("d8952a")
		return Color("7a3f1c") if z < 5 else Color("93522a")
	# Crates: wood with a coloured band and a symbol on the lid.
	var half := 4 if kind != C.Pick.CARGO else 5
	var top := 6 if kind != C.Pick.CARGO else 7
	if x < -half or x >= half or y < -half or y >= half or z > top:
		return clear
	var edge := x == -half or x == half - 1 or y == -half or y == half - 1
	var band: Color = C.PICK_COLORS[kind]
	if kind == C.Pick.CARGO:
		if z == 3 or (z == top and (x == 0 or y == 0)):
			return Color("5a3a1a")   # rope
		return Color("7a4f25") if edge or z == top and (x == -half or y == -half) else Color("c89552")
	if z == 3 or z == 4:
		return band if not edge or z == 3 else band.darkened(0.3)
	if z == top:
		if (x == 0 or x == -1) and absi(y) < 3 or (y == 0 or y == -1) and absi(x) < 3:
			return band.lightened(0.2)
		return Color("7a4f25") if edge else Color("a87547")
	return Color("6b4428") if edge else Color("8c5a33")


# =============================================================================================
# Baked scenery (heightmap columns)
# =============================================================================================
# A heightmap is drawn as one column per pixel: the column's top colour at its height, and its
# side colour below that, back to front so nearer columns cover farther ones.

const SIDE_TERRAIN := 0
const SIDE_WALL := 1
const SIDE_LIGHTHOUSE := 2
const SIDE_WOOD := 3


static func _side_color(kind: int, z: int, x: int, base: Color) -> Color:
	match kind:
		SIDE_TERRAIN:
			return Color("b5965a") if z <= 1 else Color("3d6e2f").lerp(Color("2f5a26"), float(z % 2) * 0.4)
		SIDE_WALL:
			if z == 3 and x % 4 == 1:
				return Color("2b3a55")   # windows
			return base
		SIDE_LIGHTHOUSE:
			return Color("e0e0e0") if (z / 4) % 2 == 0 else Color("c43030")
		SIDE_WOOD:
			return C.HULL_DARK if z < 2 else C.HULL
	return base


static func _raster(img: Image, w: int, h: int, zmax: int, hm: PackedInt32Array, tops: PackedColorArray, sides: PackedInt32Array, side_base: PackedColorArray) -> void:
	for y in h:
		for x in w:
			var i := y * w + x
			var ch := hm[i]
			if ch <= 0:
				continue
			var row := y + zmax - ch
			if row >= 0 and row < img.get_height():
				img.set_pixel(x, row, tops[i])
			for z in range(ch - 1, -1, -1):
				var r := y + zmax - z
				if r >= 0 and r < img.get_height():
					img.set_pixel(x, r, _side_color(sides[i], z, x, side_base[i]))


static func _shore(img: Image, w: int, h: int, zmax: int, depth: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	for y in h:
		for x in w:
			var d := depth[y * w + x]
			if d <= 0.0 and d > -12.0:
				var c := C.WATER_LIGHT
				c.a = 0.45 + 0.04 * d
				if d > -2.5 or (d > -5.0 and rng.randf() < 0.35):
					c = C.FOAM
					c.a = 0.85
				img.set_pixel(x, y + zmax, c)


static func _palm(img: Image, px: int, py: int, base_h: int, zmax: int, rng: RandomNumberGenerator) -> void:
	var th := rng.randi_range(9, 13)
	var lean := rng.randf_range(-0.25, 0.25)
	for z in th:
		var x := px + int(round(lean * z))
		var r := py + zmax - base_h - z
		if x >= 0 and x < img.get_width() and r >= 0:
			img.set_pixel(x, r, Color("8a6440") if z % 3 else Color("5e4128"))
	var tx := px + int(round(lean * th))
	var ty := py + zmax - base_h - th
	var leaf_dark := Color("2f6e2c")
	var leaf := Color("3f8f3a")
	var leaf_light := Color("6fbf4a")
	for a in 6:
		var ang := a * TAU / 6.0 + rng.randf_range(-0.2, 0.2)
		var dir := Vector2(cos(ang), sin(ang) * 0.6)
		for s in 6:
			var p := Vector2(tx, ty) + dir * s + Vector2(0, s * s * 0.12)   # fronds droop
			var c := leaf_light if s < 2 else (leaf if s < 4 else leaf_dark)
			_px(img, int(p.x), int(p.y), c)
			_px(img, int(p.x), int(p.y) + 1, leaf_dark)
	_px(img, tx, ty, Color("6b4a2a"))
	_px(img, tx + 1, ty + 1, Color("6b4a2a"))


static func _px(img: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, c)


## Draws every island and both ports at once, one per processor core. A cheap phone would
## otherwise freeze for long enough at the start of a match to be dropped by the host.
## Only Images are made on the threads: textures belong to the main one.
static func bake_world(islands: Array, snowy: bool) -> Dictionary:
	var out := []
	out.resize(islands.size() + 2)
	var job := WorkerThreadPool.add_group_task(func(i: int):
		var art: Dictionary = bake_island(islands[i].r, islands[i].seed) if i < islands.size() else bake_port(i > islands.size())
		if snowy:
			snowify(art.img)
		out[i] = art, out.size(), -1, true)
	WorkerThreadPool.wait_for_group_task_completion(job)
	for art in out:
		art.tex = ImageTexture.create_from_image(art.img)
		art.erase("img")
	return {"islands": out.slice(0, islands.size()), "ports": out.slice(islands.size())}


## Returns {"img": Image, "offset": Vector2} where offset is where to draw the image
## relative to the island's centre.
static func bake_island(r: float, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 0.05
	var pad := 16
	var s := int(r * 2.0) + pad * 2
	var img := Image.create(s, s + ISLAND_ZMAX, false, Image.FORMAT_RGBA8)
	var n := s * s
	var hm := PackedInt32Array(); hm.resize(n)
	var tops := PackedColorArray(); tops.resize(n)
	var sides := PackedInt32Array(); sides.resize(n)
	var base := PackedColorArray(); base.resize(n)
	var depth := PackedFloat32Array(); depth.resize(n)
	var c := Vector2(s * 0.5, s * 0.5)
	for y in s:
		for x in s:
			var d := Vector2(x + 0.5, y + 0.5) - c
			var ang := d.angle()
			var edge := r * (1.0 + 0.13 * noise.get_noise_2d(cos(ang) * 30.0, sin(ang) * 30.0))
			var dep := edge - d.length()
			var i := y * s + x
			depth[i] = dep
			if dep <= 0.0:
				continue
			var hgt := 1 + int(clampf(dep / 5.0, 0.0, 1.0))
			var top := Color("e3c886") if (x + y) % 7 else Color("d4b673")
			if dep > 9.0:
				var nn := noise.get_noise_2d(x * 3.0, y * 3.0)
				hgt = 3 + int(clampf((dep - 9.0) / 13.0 + nn * 1.5, 0.0, 3.0))
				top = Color("5fa043") if nn > 0.0 else Color("4f8f3a")
				if (x * 7 + y * 13) % 23 == 0:
					top = Color("78b850")
			hm[i] = hgt
			tops[i] = top
			sides[i] = SIDE_TERRAIN
	_shore(img, s, s, ISLAND_ZMAX, depth, rng)
	# A few boulders on the beach.
	for k in rng.randi_range(1, 3):
		var a := rng.randf() * TAU
		var p := c + Vector2.from_angle(a) * (r - 6.0)
		for y in range(int(p.y) - 2, int(p.y) + 2):
			for x in range(int(p.x) - 3, int(p.x) + 3):
				if x >= 0 and y >= 0 and x < s and y < s:
					var i := y * s + x
					hm[i] = maxi(hm[i], 3)
					tops[i] = Color("9a9aa0")
					sides[i] = SIDE_WALL
					base[i] = Color("6a6a72")
	_raster(img, s, s, ISLAND_ZMAX, hm, tops, sides, base)
	# Palm trees, back to front.
	var palms := []
	for k in int(r / 16.0):
		for t in 20:
			var p := c + Vector2(rng.randf_range(-r, r), rng.randf_range(-r, r))
			var i := int(p.y) * s + int(p.x)
			if i >= 0 and i < n and depth[i] > 14.0:
				palms.append(p)
				break
	palms.sort_custom(func(a, b): return a.y < b.y)
	for p in palms:
		_palm(img, int(p.x), int(p.y), hm[int(p.y) * s + int(p.x)], ISLAND_ZMAX, rng)
	return {"img": img, "offset": Vector2(-s * 0.5, -s * 0.5 - ISLAND_ZMAX)}


## The town's ground: grass, cobbled streets between the houses, and a stone quay
## at the foot of the pier. Every pixel varies a little so it never reads as a flat tile.
static func _town_ground(x: int, y: int, mid_y: int, dep: float, noise: FastNoiseLite) -> Color:
	var jitter := float(posmod(x * 73 + y * 151, 17)) / 17.0 - 0.5
	var quay := x > 62 and absi(y - mid_y) < 30
	var high_street := absi(x - 50) < 5 and y > 100 and y < h_limit()
	var lane := absi(y - mid_y) < 4 and x > 30
	var cross := (absi(y - 190) < 3 or absi(y - 250) < 3) and x > 4 and x < 70
	if quay or high_street or lane or cross:
		# Cobbles: rows of 4x3 stones, every other row shifted half a stone, dark mortar.
		var row := y / 3
		var sx := x + (2 if row % 2 else 0)
		if y % 3 == 0 or sx % 4 == 0:
			return Color("6f6658")
		var stone := posmod((sx / 4) * 31 + row * 17, 5)
		var base: Color = [Color("a39784"), Color("9a8e7a"), Color("ada18d"), Color("948876"), Color("b1a690")][stone]
		return base.lightened(0.04) if quay and stone == 2 else base
	# Grass with darker clumps and the odd flower.
	var nn := noise.get_noise_2d(x * 2.0, y * 2.0)
	var g := Color("5fa043") if nn > 0.0 else Color("4f8f3a")
	if nn > 0.45:
		g = Color("6db24e")
	if posmod(x * 7 + y * 13, 41) == 0:
		return Color("f2d13a") if posmod(x + y, 2) == 0 else Color("f4f0e0")
	if dep < 11.0:
		g = g.lerp(Color("c9b070"), 0.5)   # sandy edge where the grass meets the beach
	return g.lightened(jitter * 0.06)


static func h_limit() -> int:
	return PORT_H - 100


## A port town at the map edge. east = mirrored with blue roofs. Returns {"img", "pos", "lamp"}
## with pos the world position of the image's top-left and lamp the lighthouse lamp position.
static func bake_port(east: bool) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7 if east else 3
	var w := PORT_W
	var h := PORT_H
	var zmax := PORT_ZMAX
	var img := Image.create(w, h + zmax, false, Image.FORMAT_RGBA8)
	var n := w * h
	var hm := PackedInt32Array(); hm.resize(n)
	var tops := PackedColorArray(); tops.resize(n)
	var sides := PackedInt32Array(); sides.resize(n)
	var base := PackedColorArray(); base.resize(n)
	var depth := PackedFloat32Array(); depth.resize(n)
	var centre := Vector2(WorldMap.PORT_LAND_OFFSET, h * 0.5)
	var roof := Color("4a6fb0") if east else Color("b0452f")
	var roof_dark := roof.darkened(0.3)
	var noise := FastNoiseLite.new()
	noise.seed = 11 if east else 5
	noise.frequency = 0.06
	var mid_y := h / 2
	for y in h:
		for x in w:
			var i := y * w + x
			var dep := WorldMap.PORT_LAND_RADIUS - Vector2(x + 0.5, y + 0.5).distance_to(centre)
			depth[i] = dep
			if dep > 0.0:
				hm[i] = 1 if dep < 8.0 else 3
				sides[i] = SIDE_TERRAIN
				if dep < 8.0:
					tops[i] = Color("e3c886") if (x + y) % 7 else Color("d4b673")   # beach
				else:
					tops[i] = _town_ground(x, y, mid_y, dep, noise)
	# Buildings: [x, y, width, depth, height]
	var houses := [[8, 120, 18, 12, 9], [34, 134, 14, 11, 8], [6, 270, 20, 13, 10], [40, 258, 15, 13, 8],
		[58, 168, 13, 10, 7], [60, 226, 13, 11, 7], [14, 160, 16, 12, 12], [16, 214, 18, 12, 11], [78, 196, 9, 8, 5]]
	for hs in houses:
		for y in range(hs[1], hs[1] + hs[3]):
			for x in range(hs[0], hs[0] + hs[2]):
				var i := y * w + x
				if depth[i] < 4.0:
					continue
				var ridge: bool = y == hs[1] + hs[3] / 2
				hm[i] = hs[4] + (1 if ridge else 0)
				tops[i] = roof_dark if ridge or x == hs[0] or x == hs[0] + hs[2] - 1 else roof
				sides[i] = SIDE_WALL
				base[i] = Color("dccca6")
	# Lighthouse.
	var lh := Vector2(78, 112)
	for y in range(int(lh.y) - 6, int(lh.y) + 6):
		for x in range(int(lh.x) - 6, int(lh.x) + 6):
			if Vector2(x + 0.5, y + 0.5).distance_to(lh) < 5.5:
				var i := y * w + x
				hm[i] = 28
				tops[i] = Color("303030")
				sides[i] = SIDE_LIGHTHOUSE
	# The pier, out over the water to the dock.
	var mid := h / 2
	for y in range(mid - 7, mid + 7):
		for x in range(96, 168):
			var i := y * w + x
			var post: bool = (x % 10 == 0) and (y == mid - 7 or y == mid + 6)
			hm[i] = 4 if post else 2
			tops[i] = C.HULL_DARK if post else (C.DECK_LINE if x % 3 == 0 else C.DECK)
			sides[i] = SIDE_WOOD
	# Crates waiting on the quay.
	for b in [[100, mid + 9, 6, 6, 5], [107, mid + 10, 5, 5, 4], [100, mid - 16, 6, 6, 4]]:
		for y in range(b[1], b[1] + b[3]):
			for x in range(b[0], b[0] + b[2]):
				var i := y * w + x
				var e: bool = x == b[0] or x == b[0] + b[2] - 1 or y == b[1] or y == b[1] + b[3] - 1
				hm[i] = b[4]
				tops[i] = Color("7a4f25") if e else Color("c89552")
				sides[i] = SIDE_WOOD
	_shore(img, w, h, zmax, depth, rng)
	_raster(img, w, h, zmax, hm, tops, sides, base)
	for k in 5:
		var p := Vector2(rng.randf_range(10, 70), rng.randf_range(60, 360))
		var i := int(p.y) * w + int(p.x)
		if depth[i] > 12.0 and hm[i] == 3:
			_palm(img, int(p.x), int(p.y), 3, zmax, rng)
	# A tall flagpole by the pier in the port's colour.
	for z in 20:
		_px(img, 92, mid - 10 + zmax - 3 - z, C.MAST)
	for fy in 4:
		for fx in 7:
			_px(img, 93 + fx, mid - 10 + zmax - 22 + fy, roof.lightened(0.15) if (fx + fy) % 3 else roof)
	var lamp := Vector2(lh.x, lh.y - 28.0)
	if east:
		img.flip_x()
		lamp.x = w - lamp.x
	var top_left := Vector2(0.0 if not east else C.MAP_W - w, C.MAP_H * 0.5 - h * 0.5 - zmax)
	return {"img": img, "pos": top_left, "lamp": top_left + Vector2(lamp.x, lamp.y + zmax)}


# =============================================================================================
# The Kraken: a big stacked mantle (the tentacles are drawn live, so they can writhe)
# =============================================================================================
const KRAKEN_C := 48
const KRAKEN_LAYERS := 26
const KRAKEN_SKIN := Color("8e2a4a")
const KRAKEN_SKIN_LIGHT := Color("c4506a")
const KRAKEN_SKIN_DARK := Color("561a33")
static var _kraken_cache := {}


static func kraken_atlas(white := false) -> ImageTexture:
	if _kraken_cache.has(white):
		return _kraken_cache[white]
	var img := Image.create(KRAKEN_C * KRAKEN_LAYERS, KRAKEN_C, false, Image.FORMAT_RGBA8)
	var h := KRAKEN_C / 2
	for z in KRAKEN_LAYERS:
		for y in range(-h, h):
			for x in range(-h, h):
				var c := _kraken_voxel(x, y, z)
				if c.a > 0.0:
					img.set_pixel(z * KRAKEN_C + x + h, y + h, Color.WHITE if white else c)
	var tex := ImageTexture.create_from_image(img)
	_kraken_cache[white] = tex
	return tex


## A head that leans back as it rises (the mantle of an octopus), with big eyes at the front.
static func _kraken_voxel(x: int, y: int, z: int) -> Color:
	var zk := float(z) / (KRAKEN_LAYERS - 1)
	var cx := -zk * 9.0                                   # the mantle sweeps backwards
	var r := 15.5 * sqrt(maxf(0.0, 1.0 - zk * zk)) + (2.0 if z < 3 else 0.0)
	var rx := r * (1.0 + zk * 0.35)                       # and stretches into a dome
	var dx := (x + 0.5 - cx) / maxf(rx, 0.01)
	var dy := (y + 0.5) / maxf(r, 0.01)
	var d := dx * dx + dy * dy
	if d > 1.0:
		return Color(0, 0, 0, 0)
	# Eyes: big yellow balls with a black slit, bulging out of the front of the head where the
	# layers above have already swept back (so they're never hidden by the stack).
	if z >= 8 and z <= 13:
		var front := cx + rx
		for side in [-1.0, 1.0]:
			var e := Vector2(x + 0.5 - (front - 1.5), y + 0.5 - side * 6.5)
			var ez := float(z) - 10.5
			if e.length_squared() + ez * ez < 12.0:
				if absf(e.y) < 0.9 and absf(ez) < 2.0:
					return Color("111111")
				return Color("ffd23f") if ez > -1.5 else Color("c79a20")
	var edge := d > 0.82
	# Pale spots on the skin, fixed by position so every frame matches.
	var spot := posmod(x * 7 + y * 13 + z * 5, 23) == 0 or posmod(x * 11 - y * 3 + z * 7, 29) == 0
	if z <= 2:
		return KRAKEN_SKIN_DARK
	if spot and not edge:
		return KRAKEN_SKIN_LIGHT
	return KRAKEN_SKIN_DARK if edge else (KRAKEN_SKIN if z < KRAKEN_LAYERS - 4 else KRAKEN_SKIN_LIGHT.darkened(0.15))


# =============================================================================================
# The Mary Celeste: a huge death galleon, rotting green-grey wood, tattered sails, ghost lanterns
# =============================================================================================

const GHOST_CW := 80
const GHOST_CH := 40
const GHOST_LAYERS := 40
const GHOST_WOOD := Color("4a5a50")
const GHOST_WOOD_LIGHT := Color("6f8a78")
const GHOST_WOOD_DARK := Color("27322d")
const GHOST_SAIL := Color("b8c8b0")
const GHOST_SAIL_SHADE := Color("8a9c84")
const GHOST_GLOW := Color("8dffb4")
static var _ghost_cache := {}


static func ghost_atlas(white := false) -> ImageTexture:
	if _ghost_cache.has(white):
		return _ghost_cache[white]
	if white:
		_ghost_cache[true] = _whiten(ghost_atlas(false))
		return _ghost_cache[true]
	var img := Image.create(GHOST_CW * GHOST_LAYERS, GHOST_CH, false, Image.FORMAT_RGBA8)
	for z in GHOST_LAYERS:
		for y in range(-GHOST_CH / 2, GHOST_CH / 2):
			for x in range(-GHOST_CW / 2, GHOST_CW / 2):
				var c := _ghost_voxel(x, y, z)
				if c.a > 0.0:
					img.set_pixel(z * GHOST_CW + x + GHOST_CW / 2, y + GHOST_CH / 2, c)
	var tex := ImageTexture.create_from_image(img)
	_ghost_cache[false] = tex
	return tex


## A flat white copy of an atlas (the hit flash), much cheaper than re-voxelising it.
static func _whiten(tex: ImageTexture) -> ImageTexture:
	var img := tex.get_image()
	for y in img.get_height():
		for x in img.get_width():
			if img.get_pixel(x, y).a > 0.0:
				img.set_pixel(x, y, Color.WHITE)
	return ImageTexture.create_from_image(img)


## The galleon hull is the normal ship hull scaled up 2.4x, so it reads as the same family.
static func _ghost_hw(x: float, z: int) -> float:
	return _hull_hw(x / 2.4, mini(z / 2, 6)) * 2.4


static func _ghost_in(x: int, y: int, z: int) -> bool:
	return absf(y + 0.5) < _ghost_hw(x, z)


static func _ghost_voxel(x: int, y: int, z: int) -> Color:
	var dy := absf(y + 0.5)
	var clear := Color(0, 0, 0, 0)
	# Holes in the rotten hull and sails, fixed by position.
	var rot_hole := posmod(x * 13 + y * 7 + z * 3, 37) == 0
	if z <= 13 and _ghost_in(x, y, z):
		var edge := not (_ghost_in(x + 1, y, z) and _ghost_in(x - 1, y, z) and _ghost_in(x, y + 1, z) and _ghost_in(x, y - 1, z))
		if z <= 2:
			return GHOST_WOOD_DARK
		if z == 13:
			if edge:
				return GHOST_WOOD_DARK
			return GHOST_WOOD if posmod(y, 4) == 0 else GHOST_WOOD_LIGHT.darkened(0.2)
		if edge:
			# Two rows of glowing gun ports along each side.
			if (z == 7 or z == 10) and posmod(x, 7) == 0 and x > -24 and x < 22:
				return GHOST_GLOW
			if rot_hole:
				return Color("111814")
			return GHOST_WOOD_LIGHT if z % 3 == 0 else GHOST_WOOD
		return GHOST_WOOD
	# Rail.
	if z == 14 and _ghost_in(x, y, 13) and not (_ghost_in(x + 1, y, 13) and _ghost_in(x - 1, y, 13) and _ghost_in(x, y + 1, 13) and _ghost_in(x, y - 1, 13)):
		return GHOST_WOOD_LIGHT if posmod(x, 3) != 0 else clear
	# Tall stern castle with green windows.
	if x >= -30 and x <= -19 and dy < 10.0 and _ghost_in(x, y, 13):
		if z >= 14 and z <= 20:
			if z == 17 and x == -30 and posmod(y, 3) == 0:
				return GHOST_GLOW
			return GHOST_WOOD_DARK if (x == -30 or x == -19 or dy > 9.0) else GHOST_WOOD
		if z == 21:
			return GHOST_WOOD_DARK
	# Skull figurehead on the bow.
	if x >= 29 and x <= 33 and dy < 2.5 and z >= 10 and z <= 14:
		if z == 12 and x == 33 and dy < 2.0 and dy > 0.5:
			return Color("1a1a1a")   # eye sockets
		return Color("e8e4d0")
	# Bowsprit.
	if dy < 1.0 and z == 14 and x >= 30 and x <= 37:
		return GHOST_WOOD_DARK
	# Three masts with tattered square sails.
	for m in [[-8, 38], [8, 36], [-22, 30]]:
		var mx: int = m[0]
		var top: int = m[1]
		if (x == mx or x == mx + 1) and dy < 1.0 and z >= 14 and z <= top:
			return Color("2e2a24")
		if z >= 18 and z <= top - 3:
			var half := 14.0 - (z - 18) * 0.25
			var bulge := mx + 2 + int(round(3.0 * (1.0 - pow(dy / half, 2.0))))
			if dy < half and (x == bulge or (x == bulge - 1 and dy < half - 2.0)):
				# Rips: ragged gaps that change with height.
				if posmod(int(dy) * 5 + z * 3, 11) == 0 or (z > top - 8 and dy > half - 3.0 and posmod(int(dy) + z, 3) == 0):
					return clear
				if (z - 18) % 6 == 0:
					return Color("2e2a24")   # yards
				return GHOST_SAIL_SHADE if dy > half - 1.5 else GHOST_SAIL
	# Ghost lanterns at bow and stern.
	if dy < 1.0 and z >= 15 and z <= 16 and (x == 27 or x == -31):
		return GHOST_GLOW
	# A tattered black flag.
	if (z == 37 or z == 38) and dy < 1.0 and x <= -9 and x >= -16 and posmod(x * 3 + z, 4) != 0:
		return Color("141414")
	return clear


# =============================================================================================
# The Scorchasaur: an original fire-breathing sea monster. Stout reptile body, long tail,
# a horned head leaning forward, and glowing magma-orange back plates.
# =============================================================================================

const MONSTER_C := 76
const MONSTER_LAYERS := 41
const MONSTER_SCALE := 1.2   # the model is designed small and scaled up when baked
const MONSTER_SKIN := Color("3f6b3a")
const MONSTER_SKIN_LIGHT := Color("6c9a4a")
const MONSTER_SKIN_DARK := Color("223d23")
const MONSTER_BELLY := Color("c8b77a")
const MONSTER_PLATE := Color("ff8a2a")
const MONSTER_PLATE_HOT := Color("ffd23f")
static var _monster_cache := {}


static func monster_atlas(white := false, hot := false) -> ImageTexture:
	var key := "%s_%s" % [white, hot]
	if _monster_cache.has(key):
		return _monster_cache[key]
	if white:
		_monster_cache[key] = _whiten(monster_atlas(false, false))
		return _monster_cache[key]
	var img := Image.create(MONSTER_C * MONSTER_LAYERS, MONSTER_C, false, Image.FORMAT_RGBA8)
	var h := MONSTER_C / 2
	for z in MONSTER_LAYERS:
		for y in range(-h, h):
			for x in range(-h, h):
				var c := _monster_voxel(x, y, z, hot)
				if c.a > 0.0:
					img.set_pixel(z * MONSTER_C + x + h, y + h, c)
	var tex := ImageTexture.create_from_image(img)
	_monster_cache[key] = tex
	return tex


static func _ell(x: float, y: float, z: float, c: Vector3, r: Vector3) -> float:
	var d := Vector3((x - c.x) / r.x, (y - c.y) / r.y, (z - c.z) / r.z)
	return d.length_squared()


static func _monster_voxel(ix: int, iy: int, iz: int, hot: bool) -> Color:
	var fx := (ix + 0.5) / MONSTER_SCALE
	var fy := (iy + 0.5) / MONSTER_SCALE
	var fz := iz / MONSTER_SCALE
	var x := floori(fx)
	var y := floori(fy)
	var z := floori(fz)
	var dy := absf(fy)
	var clear := Color(0, 0, 0, 0)
	var spot := posmod(x * 7 + y * 11 + z * 5, 19) == 0
	# Head: horned, jaws forward, glowing eyes.
	var head := _ell(fx, fy, fz, Vector3(22, 0, 25), Vector3(8, 5.5, 4.5))
	if head < 1.0:
		if fz >= 25.5 and fz <= 28.5 and dy > 1.8 and dy < 4.6 and fx > 22.0 and fx < 26.5:
			if dy > 2.8 and dy < 3.6 and fx > 23.5 and fx < 25.0:
				return Color("1a0a00")   # pupil
			return Color("ffef6a") if not hot else Color("ffffff")
		if z <= 22 and fx > 23.0:
			return Color("ff4a1e") if hot else Color("8a1a14")   # the open mouth
		if fx > 28.0 and z == 23 and posmod(y, 2) == 0:
			return Color("f4f0e0")   # teeth
		if fz > 27.5 and fx < 23.0:
			return MONSTER_SKIN_DARK   # brow ridge
		return MONSTER_SKIN_DARK if head > 0.85 else MONSTER_SKIN_LIGHT
	# Horns sweeping back.
	if z >= 29 and z <= 32 and dy > 2.5 and dy < 4.5 and fx > 14.0 - (z - 29) * 2.0 and fx < 17.0 - (z - 29) * 2.0:
		return Color("e8dcb0")
	# Neck joining head to body.
	var nk := clampf((fx - 6.0) / 16.0, 0.0, 1.0)
	if fx > 4.0 and fx < 22.0:
		var nc := Vector2(lerpf(13.0, 22.0, nk), 0)
		var nz := lerpf(14.0, 24.0, nk)
		var nr := lerpf(8.0, 4.5, nk)
		if dy < nr and absf(fz - nz) < nr * 0.9:
			var e := dy > nr - 1.0 or absf(fz - nz) > nr * 0.9 - 1.0
			return MONSTER_SKIN_DARK if e else MONSTER_SKIN
	# Body: a big ellipsoid.
	var body := _ell(fx, fy, fz, Vector3(-2, 0, 11), Vector3(15, 11, 10))
	if body < 1.0 and fz >= 0:
		if body > 0.85:
			return MONSTER_SKIN_DARK
		if fz < 5.0:
			return MONSTER_BELLY.darkened(0.2)
		return MONSTER_SKIN_LIGHT if spot else MONSTER_SKIN
	# Tail: tapering along -x, curling slightly.
	if fx < -12.0 and fx > -31.0:
		var tk := (-12.0 - fx) / 19.0
		var tc := sin(tk * 2.4) * 3.0
		var tr := lerpf(6.5, 1.0, tk)
		var tz := lerpf(9.0, 3.0, tk)
		if absf(fy - tc) < tr and absf(fz - tz) < tr * 0.8:
			if absf(fy - tc) > tr - 1.0:
				return MONSTER_SKIN_DARK
			if z >= int(tz + tr * 0.8) - 1 and posmod(x, 3) == 0:
				return MONSTER_PLATE_HOT if hot else MONSTER_PLATE
			return MONSTER_SKIN
	# Back plates: a row of glowing triangles along the spine.
	if dy < 1.5:
		for px in [-12, -6, 0, 6, 11]:
			var base := 11.0 + 10.0 * sqrt(maxf(0.0, 1.0 - pow((px + 2.0) / 15.0, 2.0)))
			var hgt := 6.0 if px != 11 else 4.0
			var off := absf(fx - px)
			if fz >= base - 1.0 and fz < base + hgt and off < (base + hgt - fz) * 0.6:
				return MONSTER_PLATE_HOT if hot or fz > base + hgt - 2.0 else MONSTER_PLATE
	# Stubby legs, wading.
	for lp in [Vector2(6, 9), Vector2(6, -9), Vector2(-10, 9), Vector2(-10, -9)]:
		if fz < 6.0 and Vector2(fx, fy).distance_to(lp) < 3.6:
			return MONSTER_SKIN_DARK if fz < 2.0 else MONSTER_SKIN
	# Little clawed arms.
	if z >= 10 and z <= 12 and fx > 10.0 and fx < 15.0 and dy > 6.0 and dy < 8.0:
		return MONSTER_SKIN_LIGHT
	return clear



## Festive mode: snow on the grass of an island or port texture. Greens turn into snow with a
## faint blue shade that keeps the original light and dark, so the shapes still read.
static func snowify(img: Image) -> void:
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a > 0.0 and c.g > c.r + 0.04 and c.g > c.b + 0.04:
				var l := c.get_luminance()
				var snow := Color(0.82, 0.88, 0.96).lerp(Color(1, 1, 1), clampf((l - 0.25) * 2.5, 0.0, 1.0))
				# Leave a few blades poking through so it isn't a flat white disc.
				if posmod((x * 73856093) ^ (y * 19349663), 37) == 0:
					snow = c.lerp(snow, 0.4)
				img.set_pixel(x, y, Color(snow, c.a))


# =============================================================================================
# The Megalodon: a prehistoric giant shark. Long spindle body, countershaded (dark back, white
# belly), a tall dorsal fin, swept-back pectoral fins, a big tail and a mouth full of teeth.
# =============================================================================================

const SHARK_CW := 84
const SHARK_CH := 44
const SHARK_LAYERS := 26
const SHARK_SKIN := Color("5d7486")
const SHARK_SKIN_DARK := Color("3a4a58")
const SHARK_SKIN_LIGHT := Color("8aa2b4")
const SHARK_BELLY := Color("e8ecef")
static var _shark_cache := {}


static func shark_atlas(white := false, frenzy := false) -> ImageTexture:
	var key := "%s_%s" % [white, frenzy]
	if _shark_cache.has(key):
		return _shark_cache[key]
	if white:
		_shark_cache[key] = _whiten(shark_atlas(false, false))
		return _shark_cache[key]
	var img := Image.create(SHARK_CW * SHARK_LAYERS, SHARK_CH, false, Image.FORMAT_RGBA8)
	for z in SHARK_LAYERS:
		for y in range(-SHARK_CH / 2, SHARK_CH / 2):
			for x in range(-SHARK_CW / 2, SHARK_CW / 2):
				var c := _shark_voxel(x, y, z, frenzy)
				if c.a > 0.0:
					img.set_pixel(z * SHARK_CW + x + SHARK_CW / 2, y + SHARK_CH / 2, c)
	var tex := ImageTexture.create_from_image(img)
	_shark_cache[key] = tex
	return tex


## Half-width of the body at length position x (the nose points along +x).
static func _shark_w(fx: float) -> float:
	if fx > 34.0 or fx < -30.0:
		return -1.0
	if fx > 8.0:
		return 9.5 * sqrt(maxf(0.0, 1.0 - pow((fx - 8.0) / 26.5, 2.0)))   # a rounded, blunt snout
	var k := (8.0 - fx) / 38.0                                            # tapering to the tail
	return 9.5 * (1.0 - k * k * 0.85)


static func _tri(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> bool:
	var d1 := (p - b).cross(a - b)
	var d2 := (p - c).cross(b - c)
	var d3 := (p - a).cross(c - a)
	return not ((d1 < 0 or d2 < 0 or d3 < 0) and (d1 > 0 or d2 > 0 or d3 > 0))


static func _shark_voxel(x: int, y: int, z: int, frenzy: bool) -> Color:
	var fx := x + 0.5
	var dy := absf(y + 0.5)
	var clear := Color(0, 0, 0, 0)
	var w := _shark_w(fx)
	# Body: an ellipse in each cross-section, centred at z = 6.
	if w > 0.0:
		var h := w * 0.75
		var e := pow(dy / w, 2.0) + pow((z - 6.0) / maxf(h, 0.5), 2.0)
		if e < 1.0:
			# Eyes, just behind the snout on the upper sides.
			if fx > 21.0 and fx < 24.0 and z >= 7 and z <= 8 and dy > w - 2.6:
				return Color("ff2a2a") if frenzy else Color("101010")
			# The mouth: a dark gash under the snout, lined with teeth.
			if fx > 18.0 and z >= 2 and z <= 4 and dy > w - 2.0:
				if z == 3 and posmod(x, 2) == 0:
					return Color("f8f4e8")
				return Color("5a1018")
			# Gill slits.
			if fx > 10.0 and fx < 17.0 and posmod(x, 2) == 0 and z >= 4 and z <= 8 and dy > w - 1.5:
				return SHARK_SKIN_DARK
			if z <= 4:
				return SHARK_BELLY
			if e > 0.82:
				return SHARK_SKIN_DARK if z > 7 else SHARK_SKIN_LIGHT
			# Old battle scars on the back.
			if posmod(x * 5 + y * 11 + z * 3, 41) == 0:
				return SHARK_SKIN_LIGHT
			return SHARK_SKIN
	# Dorsal fin: a tall triangle leaning back.
	if dy < 1.2 and z >= 11:
		if _tri(Vector2(fx, z), Vector2(8.0, 11.0), Vector2(-6.0, 11.0), Vector2(-7.0, 24.5)):
			return SHARK_SKIN_DARK if fx > 6.0 - (z - 11) * 1.0 else SHARK_SKIN
	# Pectoral fins: swept back from just behind the gills.
	if z >= 4 and z <= 5:
		if _tri(Vector2(fx, dy), Vector2(10.0, 6.0), Vector2(1.0, 6.0), Vector2(-6.0, 20.0)):
			return SHARK_SKIN if z == 5 else SHARK_SKIN_DARK
	# Tail: a tall crescent, the top lobe bigger, on a narrow stalk.
	if dy < 1.3:
		if _tri(Vector2(fx, z), Vector2(-27.0, 7.0), Vector2(-31.0, 5.0), Vector2(-41.0, 21.0)):
			return SHARK_SKIN_DARK
		if _tri(Vector2(fx, z), Vector2(-27.0, 5.0), Vector2(-31.0, 6.0), Vector2(-37.0, 0.0)):
			return SHARK_SKIN_DARK
	# Small second dorsal fin near the tail.
	if dy < 1.0 and _tri(Vector2(fx, z), Vector2(-17.0, 9.0), Vector2(-21.0, 9.0), Vector2(-22.0, 13.0)):
		return SHARK_SKIN_DARK
	return clear
