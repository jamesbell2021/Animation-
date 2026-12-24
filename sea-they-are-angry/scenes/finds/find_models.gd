class_name FindModels
extends RefCounted
## What each of the finds (Finds) looks like: built in code, life-size, standing on the
## ground at its origin. The same model lies in the world (Find), turns on the card
## (FindCard) and is drawn for the logbook's pages.

const OAK := Color(0.50, 0.37, 0.24)
const PINE := Color(0.66, 0.52, 0.34)
const LIME := Color(0.72, 0.60, 0.43)
const SHIP_OAK := Color(0.33, 0.25, 0.18)
const GREY := Color(0.42, 0.40, 0.36)
const BRASS := Color(0.78, 0.60, 0.30)
const GREEN_BRASS := Color(0.42, 0.55, 0.45)
const COPPER := Color(0.78, 0.44, 0.28)
const STAR_BLUE := Color(0.10, 0.22, 0.42)
const PAPER := Color(0.86, 0.80, 0.66)
const CORK := Color(0.62, 0.46, 0.30)

## How much bigger than life each stands in the world, so it can be made out from the
## usual camera: the small ones most.
const BIG := {
	"star_town": 1.0, "star_sea": 1.3, "star_rock": 1.1, "star_camp": 1.5, "star_gull": 1.5, "star_hold": 3.4,
	"carved_town": 2.6, "carved_sea": 2.4, "carved_rock": 2.0, "carved_camp": 2.0, "carved_gull": 1.5, "carved_hold": 2.6,
	"kept_town": 1.5, "kept_sea": 1.8, "kept_rock": 2.0, "kept_camp": 3.6, "kept_gull": 1.9, "kept_hold": 2.4,
}
const BOTTLE_BIG := 1.9

static func big(id: String) -> float:
	return float(BIG.get(id, BOTTLE_BIG))

static var _mats := {}

static func _own_mats() -> Dictionary:
	if _mats.is_empty():
		var brass := StandardMaterial3D.new()
		brass.vertex_color_use_as_albedo = true
		brass.vertex_color_is_srgb = true
		brass.metallic = 0.72
		brass.roughness = 0.38
		_mats["brass"] = brass
		var glass := StandardMaterial3D.new()
		glass.vertex_color_use_as_albedo = true
		glass.vertex_color_is_srgb = true
		glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glass.cull_mode = BaseMaterial3D.CULL_DISABLED
		glass.roughness = 0.06
		glass.metallic_specular = 0.8
		glass.rim_enabled = true
		glass.rim = 0.6
		glass.rim_tint = 0.4
		_mats["glass"] = glass
		var wood := (MeshKit.surface("beam") as StandardMaterial3D).duplicate() as StandardMaterial3D
		wood.roughness = 0.7
		wood.metallic_specular = 0.45
		_mats["whittled"] = wood
		var oil := StandardMaterial3D.new()
		oil.vertex_color_use_as_albedo = true
		oil.vertex_color_is_srgb = true
		oil.roughness = 0.3
		oil.metallic_specular = 0.6
		oil.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats["oilskin"] = oil
		var wax := StandardMaterial3D.new()
		wax.vertex_color_use_as_albedo = true
		wax.vertex_color_is_srgb = true
		wax.roughness = 0.42
		wax.subsurf_scatter_enabled = false
		_mats["wax"] = wax
	return _mats

## The model of a find, at life size.
static func build(id: String) -> Node3D:
	var root := Node3D.new()
	root.name = id.to_pascal_case()
	var k := MeshKit.new()
	match id:
		"star_town": _fish_box(root, k)
		"star_sea": _bell(root, k)
		"star_rock": _name_board(root, k)
		"star_camp": _spoke(k)
		"star_gull": _masthead_lamp(k)
		"star_hold": _tin(root, k)
		"carved_town": _toy_boat(root, k)
		"carved_sea": _seal(k)
		"carved_rock": _gull(k)
		"carved_camp": _kraken(k)
		"carved_gull": _whale(k)
		"carved_hold": _hare(root, k)
		"kept_town": _clock(root, k)
		"kept_sea": _hat(k)
		"kept_rock": _measure(k)
		"kept_camp": _knight(k)
		"kept_gull": _stone_lamp(k)
		"kept_hold": _scissors(k)
		"bottle_town": _bottle(k, "ale", Color(0.42, 0.62, 0.55, 0.42), Color(0.55, 0.14, 0.10))
		"bottle_sea": _bottle(k, "naval", Color(0.10, 0.22, 0.12, 0.72), Color(0.12, 0.10, 0.09))
		"bottle_rock": _bottle(k, "amber", Color(0.48, 0.26, 0.08, 0.58), Color(0.70, 0.62, 0.42))
		"bottle_camp": _bottle(k, "chemist", Color(0.70, 0.80, 0.84, 0.34), Color(0.60, 0.60, 0.58))
		"bottle_gull": _bottle(k, "onion", Color(0.16, 0.24, 0.09, 0.70), Color(0.46, 0.12, 0.09))
		"bottle_hold": _bottle(k, "whisky", Color(0.80, 0.86, 0.86, 0.26), Color(0.0, 0.0, 0.0, 0.0))
	k.finish(root, _own_mats())
	return root

# ---- shapes ----

static func _h(i: int, j: int = 0) -> float:
	return RockKit._h(i, j, 91)

# Something turned on a lathe: `prof` is [radius, height] pairs from the foot up.
static func _turn(k: MeshKit, key: String, prof: Array, col: Color, segs: int = 24, shade: Callable = Callable()) -> void:
	var along := 0.0
	for i in prof.size() - 1:
		var r0 := float(prof[i][0])
		var y0 := float(prof[i][1])
		var r1 := float(prof[i + 1][0])
		var y1 := float(prof[i + 1][1])
		var l := Vector2(r1 - r0, y1 - y0).length()
		if l < 0.00001:
			continue
		# (Smoothed with its neighbours, unless there's an edge there.)
		var nn := _prof_n(prof, i)
		var na := nn
		var nb := nn
		if i > 0 and nn.dot(_prof_n(prof, i - 1)) > 0.6:
			na = (nn + _prof_n(prof, i - 1)).normalized()
		if i < prof.size() - 2 and nn.dot(_prof_n(prof, i + 1)) > 0.6:
			nb = (nn + _prof_n(prof, i + 1)).normalized()
		for s in segs:
			var a0 := TAU * float(s) / float(segs)
			var a1 := TAU * float(s + 1) / float(segs)
			var d0 := Vector3(cos(a0), 0.0, sin(a0))
			var d1 := Vector3(cos(a1), 0.0, sin(a1))
			var cols: Array = [col, col, col, col]
			if shade.is_valid():
				cols = [shade.call(col, a1, y0), shade.call(col, a0, y0), shade.call(col, a0, y1), shade.call(col, a1, y1)]
			var g := maxf(r0, r1)
			_quad4(k, key, [d1 * r0 + Vector3(0, y0, 0), d0 * r0 + Vector3(0, y0, 0), d0 * r1 + Vector3(0, y1, 0), d1 * r1 + Vector3(0, y1, 0)],
				[Vector3(d1.x * na.x, na.y, d1.z * na.x), Vector3(d0.x * na.x, na.y, d0.z * na.x), Vector3(d0.x * nb.x, nb.y, d0.z * nb.x), Vector3(d1.x * nb.x, nb.y, d1.z * nb.x)], cols,
				[Vector2(a1 * g, along), Vector2(a0 * g, along), Vector2(a0 * g, along + l), Vector2(a1 * g, along + l)])
		along += l

# A face with a colour, as well as a normal, at each corner (anticlockwise from outside).
static func _quad4(k: MeshKit, key: String, p: Array, n: Array, cols: Array, uvs: Array = [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]) -> void:
	var t := ((p[1] as Vector3) - (p[0] as Vector3)).normalized()
	if t.length() < 0.5:
		t = ((p[2] as Vector3) - (p[3] as Vector3)).normalized()
	t *= -1.0 if (uvs[1] as Vector2).x < (uvs[0] as Vector2).x else 1.0
	var st: SurfaceTool = k._tool(key)
	for i: int in [0, 2, 1, 0, 3, 2]:
		k._corner(st, p[i], n[i], t, uvs[i], cols[i])

static func _prof_n(prof: Array, i: int) -> Vector2:
	var d := Vector2(float(prof[i + 1][0]) - float(prof[i][0]), float(prof[i + 1][1]) - float(prof[i][1])).normalized()
	return Vector2(d.y, -d.x)

# Something whittled: rings of [centre, half its width, half its height] along a line,
# cut in flats, each knife stroke a little its own colour.
static func _loft(k: MeshKit, key: String, rings: Array, col: Color, segs: int = 9, up: Vector3 = Vector3.UP, seed_value: int = 0, rough: float = 0.09) -> void:
	var pts: Array = []
	var lens: Array = [0.0]
	for i in rings.size():
		var c: Vector3 = rings[i][0]
		var fwd: Vector3
		if i == 0:
			fwd = (rings[1][0] as Vector3) - c
		elif i == rings.size() - 1:
			fwd = c - (rings[i - 1][0] as Vector3)
		else:
			fwd = (rings[i + 1][0] as Vector3) - (rings[i - 1][0] as Vector3)
		if i > 0:
			lens.append(float(lens[-1]) + c.distance_to(rings[i - 1][0]))
		fwd = fwd.normalized()
		var side := fwd.cross(up)
		if side.length() < 0.05:
			side = fwd.cross(Vector3.RIGHT)
		side = side.normalized()
		var over := side.cross(fwd).normalized()
		var row := PackedVector3Array()
		for s in segs:
			var a := TAU * (float(s) + 0.5 * float(i % 2) * 0.35) / float(segs)
			var j := 1.0 + rough * (_h(i * 31 + seed_value, s) - 0.5)
			row.append(c + side * cos(a) * float(rings[i][1]) * j + over * sin(a) * float(rings[i][2]) * j)
		pts.append(row)
	for i in rings.size() - 1:
		for s in segs:
			var t := (s + 1) % segs
			var c := col.darkened(0.10 * _h(i * 7 + seed_value, s + 40)).lightened(0.05 * _h(i * 3 + seed_value, s + 80))
			var g := 0.05
			k.quad(key, pts[i][s], pts[i][t], pts[i + 1][t], pts[i + 1][s], c,
				PackedVector2Array([Vector2(float(s) * g, lens[i]), Vector2(float(s + 1) * g, lens[i]), Vector2(float(s + 1) * g, lens[i + 1]), Vector2(float(s) * g, lens[i + 1])]))
	for e in [0, rings.size() - 1]:
		var mid := Vector3.ZERO
		for p in pts[e]:
			mid += p
		mid /= float(segs)
		for s in segs:
			var t := (s + 1) % segs
			if e == 0:
				k.tri(key, mid, pts[e][t], pts[e][s], col.darkened(0.12))
			else:
				k.tri(key, mid, pts[e][s], pts[e][t], col.darkened(0.12))

# A curve tapering from r0 to r1.
static func _tube(k: MeshKit, key: String, pts: Array, r0: float, r1: float, col: Color, segs: int = 7, seed_value: int = 0, rough: float = 0.09) -> void:
	var rings := []
	for i in pts.size():
		var r := lerpf(r0, r1, float(i) / float(pts.size() - 1))
		rings.append([pts[i], r, r])
	_loft(k, key, rings, col, segs, Vector3(0.13, 0.9, 0.31).normalized(), seed_value, rough)

static func _words(root: Node3D, text: String, w: float, h: float, col: Color, at: Vector3, turn: Basis = Basis.IDENTITY, serif: bool = true) -> void:
	var l := HarbourProps.lettering(text, w, h, col, serif)
	l.transform = Transform3D(turn * l.basis, at)
	l.shaded = true
	root.add_child(l)

# The same, cut round something turned: a letter at a time.
static func _words_round(root: Node3D, text: String, h: float, col: Color, y: float, r: float, lean: float) -> void:
	var wide := []
	var all := 0.0
	for ch in text:
		var w := h * (0.42 if ch == " " else HarbourProps.lettering_aspect(ch) + 0.12)
		wide.append(w)
		all += w
	var at := -all * 0.5
	for i in text.length():
		var a := (at + float(wide[i]) * 0.5) / r
		at += float(wide[i])
		if text[i] != " ":
			_words(root, text[i], h * 2.0, h, col, Vector3(sin(a) * r, y, cos(a) * r), Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, -lean))

# ---- off the Guiding Star ----

static func _fish_box(root: Node3D, k: MeshKit) -> void:
	# The wrong way up: three boards on top (its bottom), the sides, rope at each end.
	var wood := Color(0.47, 0.45, 0.40)
	for i in 3:
		k.bevelled("boards", Vector3(0.80, 0.022, 0.148), Vector3(0.004 * float(i - 1), 0.236 + 0.002 * _h(i), -0.156 + 0.156 * float(i)), wood.darkened(0.08 * _h(i, 3)), Basis(Vector3.UP, 0.006 * (_h(i, 5) - 0.5)), 0.006)
	for sz: float in [-1.0, 1.0]:
		for j in 2:
			k.bevelled("boards", Vector3(0.78, 0.104, 0.02), Vector3(0.0, 0.055 + 0.112 * float(j), sz * 0.226), wood.darkened(0.05 + 0.1 * _h(j, 11 + int(sz))), Basis(Vector3.BACK, 0.008 * (_h(j, 12) - 0.5)), 0.005)
	for sx: float in [-1.0, 1.0]:
		k.bevelled("boards", Vector3(0.03, 0.222, 0.43), Vector3(sx * 0.382, 0.115, 0.0), wood.darkened(0.12), Basis.IDENTITY, 0.006, Vector3.BACK)
		k.hang("rope", Vector3(sx * 0.40, 0.15, -0.09), Vector3(sx * 0.40, 0.15, 0.09), 0.055, 0.011, Color(0.55, 0.48, 0.34), 6, 6)
		for sz: float in [-1.0, 1.0]:
			k.ball("rope", Vector3(0.018, 0.018, 0.018), Vector3(sx * 0.402, 0.15, sz * 0.09), Color(0.5, 0.43, 0.3), 6, 4)
	# Where he held on: worn pale, all along the one side.
	for i in 9:
		k.bevelled("boards", Vector3(0.022, 0.03, 0.012), Vector3(-0.30 + 0.07 * float(i) + 0.012 * _h(i, 21), 0.232, 0.232), Color(0.78, 0.70, 0.55), Basis(Vector3.BACK, 0.3 * (_h(i, 22) - 0.5)), 0.004)
	_words(root, "K 214", 0.30, 0.10, Color(0.80, 0.80, 0.76), Vector3(0.0, 0.112, 0.2385), Basis.IDENTITY, false)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			k.bevelled("rust", Vector3(0.05, 0.2, 0.004), Vector3(sx * 0.36, 0.115, sz * 0.238), Color(0.42, 0.32, 0.26), Basis.IDENTITY, 0.0)

static func _bell(root: Node3D, k: MeshKit) -> void:
	var shade := func(c: Color, a: float, y: float) -> Color:
		return c.lerp(GREEN_BRASS, clampf(0.55 * sin(a * 3.0 + y * 20.0) + 0.15 + 0.5 * (1.0 - y / 0.3), 0.0, 0.8))
	_turn(k, "brass", [[0.0, 0.035], [0.085, 0.04], [0.112, 0.0], [0.142, 0.0], [0.147, 0.008], [0.131, 0.035], [0.112, 0.08], [0.099, 0.14], [0.09, 0.195], [0.078, 0.222], [0.046, 0.238], [0.03, 0.246], [0.024, 0.27], [0.034, 0.282], [0.024, 0.294], [0.0, 0.296]], BRASS, 30, shade)
	for y: float in [0.058, 0.15, 0.158]:
		var r := lerpf(0.123, 0.096, clampf((y - 0.05) / 0.11, 0.0, 1.0))
		k.torus("brass", r, 0.003, Vector3(0.0, y, 0.0), BRASS.darkened(0.2), Basis.IDENTITY, 30, 5)
	# Its clapper, and the lanyard somebody plaited.
	k.rod("iron", Vector3(0.0, 0.2, 0.0), Vector3(0.028, 0.0, 0.01), 0.008, Color(0.2, 0.17, 0.15), 6)
	k.ball("iron", Vector3(0.022, 0.024, 0.022), Vector3(0.03, -0.008, 0.011), Color(0.2, 0.17, 0.15), 10, 7)
	_tube(k, "rope", [Vector3(0.033, -0.03, 0.012), Vector3(0.05, -0.075, 0.03), Vector3(0.08, -0.105, 0.075), Vector3(0.13, -0.112, 0.12), Vector3(0.18, -0.108, 0.13)], 0.011, 0.009, Color(0.52, 0.47, 0.35), 7)
	k.torus("iron", 0.03, 0.007, Vector3(0.0, 0.325, 0.0), Color(0.24, 0.2, 0.18), Basis(Vector3.RIGHT, PI * 0.5), 16, 6)
	_words_round(root, "GUIDING STAR", 0.0165, Color(0.15, 0.12, 0.08), 0.118, 0.1055, 0.22)
	_words_round(root, "1958", 0.0150, Color(0.15, 0.12, 0.08), 0.090, 0.1115, 0.26)

static func _name_board(root: Node3D, k: MeshKit) -> void:
	var tip := Basis(Vector3.RIGHT, -0.62)
	var at := Vector3(0.0, 0.10, 0.0)
	k.xf = Transform3D(tip, at)
	k.bevelled("boards", Vector3(1.42, 0.225, 0.036), Vector3.ZERO, STAR_BLUE.lightened(0.05), Basis.IDENTITY, 0.01, Vector3.RIGHT)
	# Broken off short at the one end.
	for i in 5:
		k.bevelled("boards", Vector3(0.06 + 0.05 * _h(i, 60), 0.042, 0.03), Vector3(0.73 + 0.02 * _h(i, 61), -0.088 + 0.044 * float(i), 0.0), Color(0.55, 0.47, 0.36), Basis(Vector3.BACK, 0.12 * (_h(i, 62) - 0.5)), 0.004, Vector3.RIGHT)
	var white := Color(0.82, 0.82, 0.78)
	for s: float in [-1.0, 1.0]:
		k.bevelled("paint", Vector3(1.38, 0.009, 0.004), Vector3(0.0, s * 0.094, 0.0185), white, Basis.IDENTITY, 0.0)
	k.bevelled("paint", Vector3(0.009, 0.188, 0.004), Vector3(-0.69, 0.0, 0.0185), white, Basis.IDENTITY, 0.0)
	for sx: float in [-0.64, 0.64]:
		k.cyl("brass", 0.011, 0.011, 0.012, Vector3(sx, 0.0, 0.02), GREEN_BRASS, 8, Basis(Vector3.RIGHT, PI * 0.5))
	k.xf = Transform3D.IDENTITY
	_words(root, "GUIDING STAR", 1.16, 0.135, white, at + tip * Vector3(0.0, 0.0, 0.0215), tip)
	# Weed grown on it.
	for i in 22:
		var x := -0.70 + 1.38 * (float(i) + _h(i, 70)) / 22.0
		var top := at + tip * Vector3(x, -0.112 + 0.04 * _h(i, 71), 0.021)
		var long := 0.05 + 0.11 * _h(i, 74)
		var drift := 0.09 * (_h(i, 73) - 0.5)
		_loft(k, "oilskin", [[top, 0.006, 0.0016], [top + Vector3(drift * 0.3, -0.022, 0.018), 0.0120, 0.0016], [top + Vector3(drift * 0.7, -0.048, 0.022 + long * 0.45), 0.0135, 0.0016], [top + Vector3(drift, -0.056 + 0.012 * _h(i, 76), 0.022 + long), 0.004, 0.0012]], RockKit.WEED.lightened(0.10 * _h(i, 75)).lerp(Color(0.30, 0.24, 0.08), 0.4 * _h(i, 77)), 6, Vector3(0.05, 0.6, 0.8).normalized(), i, 0.3)
	for i in 14:
		k.ball("paint", Vector3(0.012, 0.009, 0.012) * (0.6 + 0.8 * _h(i, 81)), at + tip * Vector3(0.30 + 0.38 * _h(i, 82), -0.09 + 0.10 * _h(i, 83), 0.02), RockKit.BARNACLE, 6, 3)

static func _spoke(k: MeshKit) -> void:
	# Lying propped, its handle up.
	k.xf = Transform3D(Basis(Vector3.UP, 0.4) * Basis(Vector3.BACK, -1.12), Vector3(-0.26, 0.035, 0.0))
	_turn(k, "whittled", [[0.0, 0.0], [0.021, 0.004], [0.024, 0.03], [0.018, 0.045], [0.026, 0.07], [0.026, 0.17], [0.021, 0.2]], OAK.darkened(0.15), 14)
	k.bevelled("whittled", Vector3(0.062, 0.075, 0.045), Vector3(0.0, 0.235, 0.0), OAK.darkened(0.25), Basis.IDENTITY, 0.008)
	k.bevelled("brass", Vector3(0.064, 0.014, 0.047), Vector3(0.0, 0.235, 0.0), GREEN_BRASS, Basis.IDENTITY, 0.002)
	_turn(k, "whittled", [[0.019, 0.27], [0.024, 0.285], [0.017, 0.30], [0.020, 0.34], [0.027, 0.39], [0.0285, 0.42], [0.0215, 0.455], [0.0275, 0.49], [0.026, 0.52], [0.012, 0.537], [0.0, 0.54]], PINE.darkened(0.05), 14,
		func(c: Color, _a: float, y: float) -> Color: return c.lightened(0.22) if y > 0.43 and y < 0.475 else c)
	k.xf = Transform3D.IDENTITY

static func _masthead_lamp(k: MeshKit) -> void:
	var shade := func(c: Color, a: float, y: float) -> Color:
		return c.lerp(GREEN_BRASS, clampf(0.5 + 0.5 * sin(a * 2.0 + y * 31.0), 0.1, 0.9))
	_turn(k, "brass", [[0.0, 0.0], [0.088, 0.0], [0.092, 0.01], [0.092, 0.034], [0.078, 0.046], [0.074, 0.05]], BRASS, 24, shade)
	# The lens: ribbed glass, thickest at its waist.
	var lens := [[0.066, 0.05]]
	for i in 9:
		var y := 0.052 + 0.0155 * float(i)
		var b := 0.071 + 0.009 * sin(PI * (float(i) + 0.5) / 9.0)
		lens.append([b, y + 0.004])
		lens.append([b - 0.006, y + 0.0125])
	lens.append([0.066, 0.195])
	_turn(k, "glass", lens, Color(0.75, 0.86, 0.84, 0.42), 24)
	# The burner in it, wick up.
	_turn(k, "brass", [[0.03, 0.05], [0.03, 0.075], [0.014, 0.085], [0.012, 0.1], [0.0, 0.1]], BRASS.darkened(0.2), 12)
	k.bevelled("cloth", Vector3(0.018, 0.035, 0.005), Vector3(0.0, 0.112, 0.0), Color(0.09, 0.08, 0.07), Basis.IDENTITY, 0.0)
	_turn(k, "brass", [[0.074, 0.195], [0.09, 0.2], [0.092, 0.216], [0.08, 0.226], [0.062, 0.24], [0.056, 0.262], [0.064, 0.268], [0.05, 0.29], [0.03, 0.302], [0.0, 0.306]], BRASS, 24, shade)
	for i in 6:
		var a := TAU * float(i) / 6.0
		k.rod("brass", Vector3(cos(a) * 0.09, 0.03, sin(a) * 0.09), Vector3(cos(a) * 0.09, 0.21, sin(a) * 0.09), 0.0036, GREEN_BRASS, 6)
	k.torus("brass", 0.0895, 0.0032, Vector3(0.0, 0.122, 0.0), GREEN_BRASS, Basis.IDENTITY, 24, 5)
	var bail := []
	for i in 13:
		var a := PI * float(i) / 12.0
		bail.append(Vector3(cos(a) * 0.098, 0.215 + sin(a) * 0.17, 0.0))
	_tube(k, "iron", bail, 0.0045, 0.0045, Color(0.28, 0.2, 0.16), 6, 3, 0.0)

static func _tin(root: Node3D, k: MeshKit) -> void:
	var paint := Color(0.13, 0.22, 0.15)
	var gold := Color(0.70, 0.54, 0.24)
	k.bevelled("paint", Vector3(0.112, 0.022, 0.078), Vector3(0.0, 0.011, 0.0), paint, Basis.IDENTITY, 0.007)
	for s: float in [-1.0, 1.0]:
		k.bevelled("brass", Vector3(0.099, 0.0016, 0.0008), Vector3(0.0, 0.0165, s * 0.0390), gold, Basis.IDENTITY, 0.0)
		k.bevelled("brass", Vector3(0.0008, 0.0016, 0.065), Vector3(s * 0.0560, 0.0165, 0.0), gold, Basis.IDENTITY, 0.0)
	k.bevelled("soil", Vector3(0.10, 0.008, 0.066), Vector3(0.0, 0.0205, 0.0), Color(0.30, 0.17, 0.08), Basis.IDENTITY, 0.0)
	for i in 60:
		var p := Vector3(-0.045 + 0.09 * _h(i, 90), 0.0250 + 0.002 * _h(i, 94), -0.028 + 0.056 * _h(i, 91))
		var d := Vector3(cos(float(i) * 2.4), 0.25 * (_h(i, 92) - 0.3), sin(float(i) * 2.4)) * (0.006 + 0.007 * _h(i, 95))
		k.rod("cloth", p - d, p + d, 0.0010, Color(0.36, 0.21, 0.10).darkened(0.45 * _h(i, 93)), 4)
	# The lid, back on its hinge.
	var lid := Transform3D(Basis(Vector3.RIGHT, -1.15), Vector3(0.0, 0.024, -0.038))
	k.xf = lid
	k.bevelled("paint", Vector3(0.114, 0.008, 0.08), Vector3(0.0, 0.0, -0.04), paint.lightened(0.04), Basis.IDENTITY, 0.003)
	k.bevelled("iron", Vector3(0.104, 0.001, 0.070), Vector3(0.0, 0.0042, -0.04), Color(0.52, 0.52, 0.48), Basis.IDENTITY, 0.0)
	for i in 9:
		k.bevelled("rust", Vector3(0.010 + 0.02 * _h(i, 95), 0.0012, 0.006 + 0.014 * _h(i, 96)), Vector3(-0.045 + 0.09 * _h(i, 97), 0.0046, -0.074 + 0.066 * _h(i, 98)), Color(0.40, 0.24, 0.16), Basis(Vector3.UP, _h(i, 99) * 3.0), 0.0)
	k.xf = Transform3D.IDENTITY
	# (Scratched inside the lid with a hook, as a man marks a thing that'll be borrowed.)
	_words(root, "D. DUTHIE", 0.080, 0.014, Color(0.10, 0.09, 0.08), lid * Vector3(0.0, 0.0056, -0.04), lid.basis * Basis(Vector3.RIGHT, -PI * 0.5), false)

# ---- what Giuseppe carved ----

static func _toy_boat(root: Node3D, k: MeshKit) -> void:
	# On its beam ends a little, on its keel.
	var col := LIME
	var st := []
	for i in 9:
		var t := float(i) / 8.0
		var w := 0.026 * pow(sin(PI * clampf(0.16 + 0.84 * t, 0.0, 1.0)), 0.55) if t < 0.99 else 0.002
		var sheer := 0.008 * pow(absf(t - 0.35) * 1.6, 2.0)
		st.append([Vector3(-0.105 + 0.21 * t, 0.030 + sheer, 0.0), w, 0.0, 0.034 - 0.010 * absf(t - 0.4)])
	for i in st.size() - 1:
		var a: Array = st[i]
		var b: Array = st[i + 1]
		for s: float in [-1.0, 1.0]:
			var a_top: Vector3 = (a[0] as Vector3) + Vector3(0.0, 0.0, s * float(a[1]))
			var b_top: Vector3 = (b[0] as Vector3) + Vector3(0.0, 0.0, s * float(b[1]))
			var a_mid: Vector3 = (a[0] as Vector3) + Vector3(0.0, -float(a[3]) * 0.55, s * float(a[1]) * 0.82)
			var b_mid: Vector3 = (b[0] as Vector3) + Vector3(0.0, -float(b[3]) * 0.55, s * float(b[1]) * 0.82)
			var a_low: Vector3 = (a[0] as Vector3) + Vector3(0.0, -float(a[3]), 0.0)
			var b_low: Vector3 = (b[0] as Vector3) + Vector3(0.0, -float(b[3]), 0.0)
			var uv := PackedVector2Array([Vector2(0.0, a_top.x), Vector2(0.0, b_top.x), Vector2(0.03, b_top.x), Vector2(0.03, a_top.x)])
			for f: Array in [[a_mid, b_mid, b_top, a_top, 0.0], [a_low, b_low, b_mid, a_mid, 0.14]]:
				var c := col.darkened(float(f[4]) + 0.08 * _h(i, int(s) + 4))
				if s > 0.0:
					k.quad("whittled", f[0], f[1], f[2], f[3], c, uv)
				else:
					k.quad("whittled", f[1], f[0], f[3], f[2], c, uv)
		k.quad("whittled", (a[0] as Vector3) + Vector3(0, 0, float(a[1])), (b[0] as Vector3) + Vector3(0, 0, float(b[1])), (b[0] as Vector3) - Vector3(0, 0, float(b[1])), (a[0] as Vector3) - Vector3(0, 0, float(a[1])), col.lightened(0.06),
			PackedVector2Array([Vector2(0.0, float(i) * 0.026), Vector2(0.0, float(i + 1) * 0.026), Vector2(0.05, float(i + 1) * 0.026), Vector2(0.05, float(i) * 0.026)]))
	var first: Array = st[0]
	var f0: Vector3 = first[0]
	k.quad("whittled", f0 + Vector3(0, 0, -float(first[1])), f0 + Vector3(0, -float(first[3]), 0.0), f0 + Vector3(0, -float(first[3]), 0.0), f0 + Vector3(0, 0, float(first[1])), col.darkened(0.1))
	k.tri("whittled", f0 + Vector3(0, -float(first[3]), 0.0), f0 + Vector3(0, 0, float(first[1])), f0 + Vector3(0, 0, -float(first[1])), col.darkened(0.1))
	k.tri("whittled", f0 + Vector3(0, -float(first[3]), 0.0), f0 + Vector3(0, 0, -float(first[1])), f0 + Vector3(0, 0, float(first[1])), col.darkened(0.1))
	# A wheelhouse, a mast out of a pencil, a sail out of a shirt tail.
	k.bevelled("whittled", Vector3(0.036, 0.026, 0.026), Vector3(-0.055, 0.046, 0.0), col.darkened(0.05), Basis.IDENTITY, 0.003)
	k.bevelled("whittled", Vector3(0.042, 0.005, 0.032), Vector3(-0.055, 0.061, 0.0), col.darkened(0.16), Basis.IDENTITY, 0.001)
	k.rod("paint", Vector3(0.018, 0.028, 0.0), Vector3(0.018, 0.17, 0.0), 0.0034, Color(0.50, 0.12, 0.10), 6, 0.0026)
	k.rod("paint", Vector3(0.018, 0.050, 0.0), Vector3(-0.062, 0.071, 0.010), 0.002, PINE, 5)
	var sail := func(u: float, v: float) -> Vector3:
		var a := Vector3(0.016, 0.053 + 0.11 * v, 0.0)
		var b := Vector3(-0.060, 0.074, 0.010).lerp(Vector3(0.012, 0.164, 0.0), v)
		return a.lerp(b, u) + Vector3(0.0, 0.0, 0.014 * sin(PI * u) * (1.0 - v))
	for i in 5:
		for j in 5:
			var u0 := float(i) / 5.0
			var v0 := float(j) / 5.0
			for flip in 2:
				var q := [sail.call(u0, v0), sail.call(u0 + 0.2, v0), sail.call(u0 + 0.2, v0 + 0.2), sail.call(u0, v0 + 0.2)]
				if flip == 1:
					q = [q[1], q[0], q[3], q[2]]
				k.quad("cloth", q[0], q[1], q[2], q[3], Color(0.72, 0.68, 0.58).darkened(0.05 * float((i + j) % 2)))
	for z: float in [-0.022, 0.022]:
		k.rod("rope", Vector3(0.018, 0.165, 0.0), Vector3(0.03, 0.032, z), 0.0007, Color(0.5, 0.45, 0.36), 3)
	k.rod("rope", Vector3(0.018, 0.165, 0.0), Vector3(0.10, 0.040, 0.0), 0.0007, Color(0.5, 0.45, 0.36), 3)
	# A cradle of two pegs, so that it stands.
	for x: float in [-0.045, 0.045]:
		for z: float in [-1.0, 1.0]:
			k.rod("whittled", Vector3(x, 0.0, z * 0.024), Vector3(x, 0.022, z * 0.012), 0.004, OAK, 5)
	_words(root, "PER TAM", 0.045, 0.008, Color(0.24, 0.15, 0.08), Vector3(0.0, 0.0225, 0.0245), Basis(Vector3.RIGHT, 0.24))

static func _seal(k: MeshKit) -> void:
	# On its back in the water, its chin on its chest.
	var c := PINE.darkened(0.12)
	_loft(k, "whittled", [[Vector3(-0.175, 0.020, 0.0), 0.012, 0.008], [Vector3(-0.145, 0.022, 0.0), 0.022, 0.016], [Vector3(-0.09, 0.034, 0.0), 0.038, 0.030], [Vector3(-0.02, 0.043, 0.0), 0.050, 0.041], [Vector3(0.045, 0.045, 0.0), 0.048, 0.042], [Vector3(0.09, 0.050, 0.0), 0.036, 0.034], [Vector3(0.118, 0.062, 0.0), 0.031, 0.030], [Vector3(0.145, 0.071, 0.0), 0.030, 0.029], [Vector3(0.170, 0.076, 0.0), 0.019, 0.017], [Vector3(0.180, 0.078, 0.0), 0.008, 0.008]], c, 10, Vector3.UP, 5, 0.07)
	for s: float in [-1.0, 1.0]:
		# Flippers folded on its belly, and its tail's two.
		_loft(k, "whittled", [[Vector3(0.058, 0.066, s * 0.040), 0.013, 0.007], [Vector3(0.030, 0.086, s * 0.030), 0.017, 0.006], [Vector3(-0.002, 0.092, s * 0.016), 0.012, 0.004]], c.darkened(0.08), 7, Vector3.UP, 8, 0.05)
		_loft(k, "whittled", [[Vector3(-0.168, 0.020, s * 0.004), 0.008, 0.006], [Vector3(-0.200, 0.026, s * 0.018), 0.018, 0.005], [Vector3(-0.232, 0.034, s * 0.032), 0.017, 0.003]], c.darkened(0.08), 7, Vector3.UP, 9, 0.05)
		k.ball("paint", Vector3(0.0042, 0.0042, 0.0042), Vector3(0.151, 0.0915, s * 0.0185), Color(0.05, 0.04, 0.03), 7, 5)
		for i in 3:
			k.rod("paint", Vector3(0.174, 0.082, s * 0.008), Vector3(0.186, 0.084 + 0.004 * float(i), s * (0.020 + 0.004 * float(i))), 0.0006, Color(0.3, 0.22, 0.14), 3)
	k.ball("paint", Vector3(0.004, 0.004, 0.005), Vector3(0.181, 0.083, 0.0), Color(0.05, 0.04, 0.03), 7, 5)

static func _gull(k: MeshKit) -> void:
	var c := LIME.lightened(0.04)
	k.bevelled("whittled", Vector3(0.09, 0.018, 0.06), Vector3(0.0, 0.009, 0.0), OAK.darkened(0.2), Basis.IDENTITY, 0.004)
	k.rod("iron", Vector3(0.0, 0.015, 0.0), Vector3(0.0, 0.10, 0.0), 0.0025, Color(0.2, 0.18, 0.17), 5)
	_loft(k, "whittled", [[Vector3(-0.095, 0.118, 0.0), 0.016, 0.004], [Vector3(-0.07, 0.115, 0.0), 0.014, 0.008], [Vector3(-0.03, 0.112, 0.0), 0.020, 0.018], [Vector3(0.02, 0.113, 0.0), 0.022, 0.021], [Vector3(0.05, 0.119, 0.0), 0.015, 0.016], [Vector3(0.068, 0.127, 0.0), 0.014, 0.014], [Vector3(0.082, 0.128, 0.0), 0.009, 0.009], [Vector3(0.086, 0.127, 0.0), 0.004, 0.005], [Vector3(0.108, 0.122, 0.0), 0.002, 0.002]], c, 9, Vector3.UP, 12, 0.07)
	for s: float in [-1.0, 1.0]:
		# Up from the shoulder and out: thin, cut from the one piece.
		var pts := [[Vector3(0.018, 0.124, s * 0.012), 0.032], [Vector3(0.022, 0.150, s * 0.055), 0.030], [Vector3(0.014, 0.166, s * 0.105), 0.024], [Vector3(-0.004, 0.166, s * 0.155), 0.017], [Vector3(-0.030, 0.158, s * 0.200), 0.006]]
		for i in pts.size() - 1:
			var a: Vector3 = pts[i][0]
			var b: Vector3 = pts[i + 1][0]
			var wa := Vector3(float(pts[i][1]), 0.0, 0.0)
			var wb := Vector3(float(pts[i + 1][1]), 0.0, 0.0)
			var th := Vector3(0.0, 0.0028, 0.0)
			var mended: bool = s > 0.0 and i == 1
			var cc: Color = Color(0.80, 0.78, 0.72) if mended else c.darkened(0.03 * float(i))
			var tail_a := a - wa
			var tail_b := b - wb
			var top := [a + wa + th, b + wb + th, tail_b + th, tail_a + th]
			var low := [a + wa - th, b + wb - th, tail_b - th, tail_a - th]
			if mended:
				for q in 4:
					top[q] += Vector3(0.0, 0.0012, 0.0)
					low[q] -= Vector3(0.0, 0.0012, 0.0)
			var uv := PackedVector2Array([Vector2(0.0, float(i) * 0.05), Vector2(0.0, float(i + 1) * 0.05), Vector2(0.06, float(i + 1) * 0.05), Vector2(0.06, float(i) * 0.05)])
			var key := "wax" if mended else "whittled"
			if s > 0.0:
				k.quad(key, top[3], top[2], top[1], top[0], cc, uv)
				k.quad(key, low[0], low[1], low[2], low[3], cc.darkened(0.12), uv)
				k.quad(key, low[1], low[0], top[0], top[1], cc, uv)
				k.quad(key, low[3], low[2], top[2], top[3], cc, uv)
			else:
				k.quad(key, top[0], top[1], top[2], top[3], cc, uv)
				k.quad(key, low[3], low[2], low[1], low[0], cc.darkened(0.12), uv)
				k.quad(key, low[0], low[1], top[1], top[0], cc, uv)
				k.quad(key, low[2], low[3], top[3], top[2], cc, uv)
		k.ball("paint", Vector3(0.0022, 0.0022, 0.0022), Vector3(0.076, 0.1315, s * 0.0115), Color(0.05, 0.04, 0.03), 6, 4)

static func _kraken(k: MeshKit) -> void:
	var c := SHIP_OAK.lightened(0.10)
	# The head: a great dome leaning back, and two round eyes with nothing in them.
	_loft(k, "whittled", [[Vector3(0.030, 0.010, 0.0), 0.050, 0.040], [Vector3(0.028, 0.032, 0.0), 0.052, 0.043], [Vector3(0.020, 0.062, 0.0), 0.054, 0.046], [Vector3(0.008, 0.097, 0.0), 0.066, 0.057], [Vector3(-0.010, 0.137, 0.0), 0.076, 0.067], [Vector3(-0.031, 0.175, 0.0), 0.072, 0.064], [Vector3(-0.050, 0.207, 0.0), 0.053, 0.048], [Vector3(-0.062, 0.225, 0.0), 0.027, 0.025], [Vector3(-0.066, 0.231, 0.0), 0.006, 0.006]], c, 14, Vector3.RIGHT, 21, 0.06)
	for s: float in [-1.0, 1.0]:
		var at := Vector3(0.053, 0.074, s * 0.037)
		var face := Vector3(0.76, 0.20, s * 0.62).normalized()
		var x := face.cross(Vector3.UP).normalized()
		var b := Basis(x, face, x.cross(face))
		k.torus("whittled", 0.0180, 0.0070, at + face * 0.007, c.lightened(0.16), b, 18, 7)
		k.cyl("paint", 0.0168, 0.0168, 0.010, at + face * 0.001, Color(0.02, 0.017, 0.015), 18, b)
	# Eight arms, out and round and up at the ends.
	for i in 8:
		var a := TAU * (float(i) + 0.5) / 8.0 + 0.10 * (_h(i, 130) - 0.5)
		var out := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3(-out.z, 0.0, out.x) * (1.0 if i % 2 == 0 else -1.0)
		var reach := 0.135 + 0.055 * _h(i, 131)
		var curl := 0.020 + 0.010 * _h(i, 132)
		var pts := []
		for j in 8:
			var t := float(j) / 7.0
			pts.append(out * (0.034 + reach * t) + side * 0.034 * sin(t * PI * 1.25) + Vector3(0.012, 0.026 + 0.024 * sin(t * PI) * (0.4 + _h(i, 133)) - 0.014 * t, 0.0))
		var tip: Vector3 = pts[-1]
		var along := ((pts[-1] as Vector3) - (pts[-2] as Vector3)).normalized()
		along.y = 0.0
		along = along.normalized()
		for j in range(1, 10):
			var th := float(j) / 9.0 * TAU * 0.92
			var r := curl * (1.0 - 0.55 * float(j) / 9.0)
			pts.append(tip + along * sin(th) * r + Vector3.UP * (curl - cos(th) * r))
		_tube(k, "whittled", pts, 0.0205, 0.0034, c.darkened(0.10 * _h(i, 134)), 8, 30 + i, 0.07)
		# Suckers, drilled one after another with something hot.
		for j in 7:
			var p: Vector3 = (pts[j] as Vector3).lerp(pts[j + 1], 0.5)
			k.ball("paint", Vector3(0.0036, 0.0036, 0.0036) * (1.0 - 0.07 * float(j)), p + side * (0.0176 - 0.0016 * float(j)), Color(0.07, 0.045, 0.03), 6, 4)

static func _whale(k: MeshKit) -> void:
	var c := SHIP_OAK.lightened(0.04)
	_loft(k, "whittled", [[Vector3(-0.30, 0.080, 0.0), 0.010, 0.012], [Vector3(-0.25, 0.076, 0.0), 0.020, 0.022], [Vector3(-0.17, 0.074, 0.0), 0.036, 0.042], [Vector3(-0.06, 0.080, 0.0), 0.056, 0.066], [Vector3(0.06, 0.084, 0.0), 0.064, 0.078], [Vector3(0.16, 0.084, 0.0), 0.060, 0.078], [Vector3(0.235, 0.086, 0.0), 0.050, 0.072], [Vector3(0.272, 0.088, 0.0), 0.034, 0.056], [Vector3(0.282, 0.088, 0.0), 0.018, 0.034]], c, 11, Vector3.UP, 41, 0.06)
	# His jaw, cut under.
	_loft(k, "whittled", [[Vector3(0.10, 0.012, 0.0), 0.012, 0.007], [Vector3(0.18, 0.010, 0.0), 0.014, 0.008], [Vector3(0.245, 0.017, 0.0), 0.008, 0.006]], c.lightened(0.08), 7, Vector3.UP, 43, 0.04)
	for s: float in [-1.0, 1.0]:
		_loft(k, "whittled", [[Vector3(-0.285, 0.082, s * 0.004), 0.018, 0.010], [Vector3(-0.325, 0.100, s * 0.050), 0.028, 0.008], [Vector3(-0.350, 0.118, s * 0.105), 0.012, 0.004]], c.darkened(0.05), 7, Vector3.UP, 44, 0.05)
		_loft(k, "whittled", [[Vector3(0.085, 0.040, s * 0.052), 0.022, 0.009], [Vector3(0.055, 0.022, s * 0.088), 0.024, 0.008], [Vector3(0.028, 0.012, s * 0.112), 0.010, 0.004]], c.darkened(0.05), 7, Vector3.UP, 45, 0.05)
		# The bolt hole, right through, rust still round it.
		k.torus("rust", 0.0105, 0.0035, Vector3(0.166, 0.064, s * 0.0605), Color(0.48, 0.27, 0.17), Basis(Vector3.RIGHT, PI * 0.5), 14, 6)
		k.cyl("paint", 0.010, 0.010, 0.006, Vector3(0.166, 0.064, s * 0.0595), Color(0.02, 0.017, 0.015), 14, Basis(Vector3.RIGHT, PI * 0.5))
	k.ball("paint", Vector3(0.006, 0.003, 0.004), Vector3(0.236, 0.157, 0.008), Color(0.05, 0.035, 0.025), 7, 4)

static func _hare(root: Node3D, k: MeshKit) -> void:
	var c := LIME.darkened(0.06)
	# Down in its form, ears back along it: one piece from rump to nose.
	_loft(k, "whittled", [[Vector3(-0.110, 0.034, 0.0), 0.008, 0.010], [Vector3(-0.101, 0.038, 0.0), 0.023, 0.025], [Vector3(-0.080, 0.046, 0.0), 0.034, 0.041], [Vector3(-0.047, 0.053, 0.0), 0.040, 0.049], [Vector3(-0.010, 0.050, 0.0), 0.037, 0.045], [Vector3(0.024, 0.045, 0.0), 0.030, 0.038], [Vector3(0.046, 0.052, 0.0), 0.023, 0.031], [Vector3(0.060, 0.065, 0.0), 0.0190, 0.0235], [Vector3(0.074, 0.074, 0.0), 0.0195, 0.0205], [Vector3(0.090, 0.073, 0.0), 0.0165, 0.0175], [Vector3(0.105, 0.067, 0.0), 0.0110, 0.0125], [Vector3(0.115, 0.063, 0.0), 0.0060, 0.0075], [Vector3(0.118, 0.062, 0.0), 0.0020, 0.0030]], c, 12, Vector3.UP, 51, 0.05)
	for s: float in [-1.0, 1.0]:
		# Ears, haunch, feet, eye.
		_loft(k, "whittled", [[Vector3(0.074, 0.088, s * 0.006), 0.0050, 0.0045], [Vector3(0.050, 0.099, s * 0.011), 0.0095, 0.0042], [Vector3(0.014, 0.107, s * 0.0155), 0.0108, 0.0038], [Vector3(-0.018, 0.109, s * 0.0165), 0.0080, 0.0030], [Vector3(-0.036, 0.107, s * 0.0165), 0.0015, 0.0015]], c.darkened(0.05), 8, Vector3.UP, 53, 0.04)
		k.ball("whittled", Vector3(0.036, 0.031, 0.013), Vector3(-0.056, 0.036, s * 0.0335), c.darkened(0.04), 11, 7)
		_loft(k, "whittled", [[Vector3(-0.074, 0.007, s * 0.036), 0.0040, 0.0040], [Vector3(-0.060, 0.008, s * 0.037), 0.0095, 0.0075], [Vector3(-0.025, 0.007, s * 0.038), 0.0085, 0.0062], [Vector3(-0.004, 0.005, s * 0.038), 0.0040, 0.0038]], c.darkened(0.08), 8, Vector3.UP, 54, 0.05)
		_loft(k, "whittled", [[Vector3(0.036, 0.024, s * 0.016), 0.0090, 0.0110], [Vector3(0.054, 0.011, s * 0.0175), 0.0080, 0.0085], [Vector3(0.078, 0.006, s * 0.0175), 0.0065, 0.0052], [Vector3(0.090, 0.004, s * 0.0175), 0.0030, 0.0030]], c.darkened(0.06), 8, Vector3.UP, 55, 0.04)
		k.ball("paint", Vector3(0.0038, 0.0038, 0.0030), Vector3(0.0845, 0.0795, s * 0.0163), Color(0.04, 0.03, 0.02), 8, 5)
	k.ball("cloth", Vector3(0.013, 0.012, 0.012), Vector3(-0.112, 0.044, 0.0), Color(0.78, 0.70, 0.56), 8, 5)
	# The price, on a bit of string.
	k.torus("rope", 0.0275, 0.0011, Vector3(0.0490, 0.0560, 0.0), Color(0.6, 0.55, 0.42), Basis(Vector3.BACK, -0.95), 18, 4)
	k.rod("rope", Vector3(0.040, 0.052, 0.0265), Vector3(0.030, 0.046, 0.0420), 0.0009, Color(0.6, 0.55, 0.42), 3)
	k.bevelled("cloth", Vector3(0.034, 0.0012, 0.022), Vector3(0.028, 0.037, 0.0475), Color(0.82, 0.77, 0.64), Basis(Vector3.RIGHT, 1.25), 0.0)
	_words(root, "6d", 0.017, 0.013, Color(0.14, 0.11, 0.24), Vector3(0.028, 0.0374, 0.0484), Basis(Vector3.RIGHT, 1.25 - PI * 0.5))

# ---- the keepers before ----

static func _clock(root: Node3D, k: MeshKit) -> void:
	# The Board's tin box on its back plate, its door hanging, and the works out of it.
	var tin := Color(0.45, 0.50, 0.50)
	k.xf = Transform3D(Basis(Vector3.RIGHT, -0.22), Vector3(0.0, 0.012, -0.02))
	k.bevelled("iron", Vector3(0.26, 0.32, 0.012), Vector3(0.0, 0.16, -0.055), tin.darkened(0.2), Basis.IDENTITY, 0.002)
	for s: float in [-1.0, 1.0]:
		k.bevelled("iron", Vector3(0.008, 0.32, 0.11), Vector3(s * 0.126, 0.16, 0.0), tin, Basis.IDENTITY, 0.002)
		k.bevelled("iron", Vector3(0.26, 0.008, 0.11), Vector3(0.0, 0.16 + s * 0.156, 0.0), tin, Basis.IDENTITY, 0.002)
	# The dial, and its two hands stopped.
	k.cyl("paint", 0.088, 0.088, 0.006, Vector3(0.0, 0.205, 0.012), Color(0.86, 0.84, 0.76), 32, Basis(Vector3.RIGHT, PI * 0.5))
	k.torus("brass", 0.089, 0.005, Vector3(0.0, 0.205, 0.015), BRASS, Basis(Vector3.RIGHT, PI * 0.5), 32, 6)
	for i in 12:
		var a := TAU * float(i) / 12.0
		var d := Vector3(sin(a), cos(a), 0.0)
		k.bevelled("paint", Vector3(0.004, 0.014 if i % 3 == 0 else 0.008, 0.002), Vector3(0.0, 0.205, 0.0165) + d * 0.074, Color(0.08, 0.08, 0.09), Basis(Vector3.BACK, -a), 0.0)
	for hand: Array in [[2.45, 0.040, 0.007], [-1.30, 0.062, 0.0045]]:
		var d := Vector3(sin(float(hand[0])), cos(float(hand[0])), 0.0)
		k.bevelled("paint", Vector3(float(hand[2]), float(hand[1]), 0.002), Vector3(0.0, 0.205, 0.0185) + d * float(hand[1]) * 0.42, Color(0.05, 0.05, 0.06), Basis(Vector3.BACK, -float(hand[0])), 0.0)
	# Wheels under it, green with salt.
	for g: Array in [[-0.055, 0.062, 0.036, 14], [0.030, 0.056, 0.028, 12], [0.078, 0.078, 0.022, 10]]:
		var gp := Vector3(float(g[0]), float(g[1]), 0.0)
		k.cyl("brass", float(g[2]), float(g[2]), 0.006, gp, BRASS.lerp(GREEN_BRASS, 0.5), 20, Basis(Vector3.RIGHT, PI * 0.5))
		for i in int(g[3]):
			var a := TAU * float(i) / float(g[3])
			k.bevelled("brass", Vector3(0.006, 0.007, 0.006), gp + Vector3(cos(a), sin(a), 0.0) * (float(g[2]) + 0.002), BRASS.lerp(GREEN_BRASS, 0.5), Basis(Vector3.BACK, a + PI * 0.5), 0.0)
		k.cyl("iron", 0.005, 0.005, 0.02, gp, Color(0.2, 0.2, 0.2), 8, Basis(Vector3.RIGHT, PI * 0.5))
	# The door, by one hinge.
	k.bevelled("iron", Vector3(0.24, 0.30, 0.006), Vector3(-0.215, 0.135, 0.105), tin.lightened(0.05), Basis(Vector3.BACK, 0.13) * Basis(Vector3.UP, 1.15), 0.002)
	for i in 9:
		k.ball("paint", Vector3(0.012, 0.004, 0.010) * (0.5 + _h(i, 150)), Vector3(-0.10 + 0.20 * _h(i, 151), 0.012, -0.01 + 0.05 * _h(i, 152)), Color(0.84, 0.86, 0.86), 7, 4)
	k.xf = Transform3D.IDENTITY
	# The cam itself, out in front of the box on a bit of cloth: a wee snail of brass.
	var at := Vector3(0.055, 0.010, 0.125)
	k.bevelled("cloth", Vector3(0.15, 0.004, 0.12), at - Vector3(0.0, 0.007, 0.0), Color(0.34, 0.16, 0.15), Basis(Vector3.UP, 0.3), 0.0)
	var n := 28
	var prev := Vector3.ZERO
	for i in n + 1:
		var a := TAU * float(i) / float(n)
		var r := 0.024 + 0.017 * float(i) / float(n)
		var p := Vector3(cos(a) * r, 0.0, sin(a) * r)
		if i > 0:
			var up := Vector3(0.0, 0.0045, 0.0)
			k.tri("brass", at + up, at + p + up, at + prev + up, BRASS.lightened(0.12))
			k.quad("brass", at + p - up, at + prev - up, at + prev + up, at + p + up, BRASS)
		prev = p
	var e0 := Vector3(0.024, 0.0, 0.0)
	var e1 := Vector3(0.041, 0.0, 0.0)
	k.quad("brass", at + e0 - Vector3(0, 0.0045, 0), at + e1 - Vector3(0, 0.0045, 0), at + e1 + Vector3(0, 0.0045, 0), at + e0 + Vector3(0, 0.0045, 0), BRASS)
	k.cyl("iron", 0.007, 0.007, 0.0105, at, Color(0.06, 0.06, 0.06), 10)
	_words(root, "NORTHERN COAST LIGHTS BOARD", 0.19, 0.012, Color(0.82, 0.82, 0.78), Transform3D(Basis(Vector3.RIGHT, -0.22), Vector3(0.0, 0.012, -0.02)) * Vector3(0.0, 0.306, 0.0585), Basis(Vector3.RIGHT, -0.22), false)

static func _hat(k: MeshKit) -> void:
	# A sou'wester: a soft crown in six gores, the brim turned up in front and long down
	# the back, stitched round and round, oiled till it cracks.
	var c := Color(0.74, 0.52, 0.09)
	var n := 36
	var rings := 15
	var rim := 7                       # the ring where crown meets brim
	var tip := Transform3D(Basis(Vector3.BACK, -0.20), Vector3(0.0, 0.058, 0.0))
	var pt := func(i: int, a: float) -> Vector3:
		var back := 0.5 - 0.5 * cos(a)     # 0 in front (a = 0), 1 at the back
		var gore := absf(sin(a * 3.0))
		if i <= rim:
			var u := float(i) / float(rim)
			var r := 0.100 * pow(sin(u * PI * 0.5), 0.92) * (0.955 + 0.045 * pow(gore, 0.5))
			var y := 0.112 * pow(cos(u * PI * 0.5), 0.85)
			# (Somebody's thumb went into it, and it stayed.)
			var dent := exp(-pow((a - 1.1) / 0.55, 2.0)) * exp(-pow((u - 0.55) / 0.26, 2.0))
			return Vector3(cos(a) * (r - 0.018 * dent) * 1.14, y - 0.010 * dent, sin(a) * (r - 0.018 * dent))
		var v := float(i - rim) / float(rings - 1 - rim)
		var wide := lerpf(0.048, 0.150, pow(back, 1.4))
		var r2 := 0.100 + wide * v * lerpf(1.0, 0.86, back)
		var drop := lerpf(-0.030, 0.088, pow(back, 0.8)) * pow(v, 1.15) + 0.007 * v * sin(a * 4.0 + 0.7)
		return Vector3(cos(a) * r2 * 1.14, -drop, sin(a) * r2)
	for i in rings - 1:
		for s in n:
			var a0 := TAU * float(s) / float(n)
			var a1 := TAU * float(s + 1) / float(n)
			var p := [pt.call(i + 1, a1), pt.call(i + 1, a0), pt.call(i, a0), pt.call(i, a1)]
			var nn := []
			for e: Array in [[i + 1, a1], [i + 1, a0], [i, a0], [i, a1]]:
				# (Its slope there: across the ring and down it. The edge where the crown
				# stops and the brim starts stays an edge.)
				var lo := int(e[0])
				var ia := maxi(lo - 1, rim if i >= rim else 0)
				var ib := mini(lo + 1, rim if i < rim else rings - 1)
				var da: Vector3 = (pt.call(lo, float(e[1]) + 0.06) as Vector3) - (pt.call(lo, float(e[1]) - 0.06) as Vector3)
				var di: Vector3 = (pt.call(ib, float(e[1])) as Vector3) - (pt.call(ia, float(e[1])) as Vector3)
				var no := da.cross(di)
				if no.length() < 0.0000001:
					no = Vector3.UP
				nn.append((tip.basis * (no if no.y > 0.0 or i >= rim else no)).normalized() * (1.0 if no.dot(Vector3.UP) >= -0.0001 or i < rim else -1.0))
			var cols := []
			for e: Array in [[i + 1, s + 1], [i + 1, s], [i, s], [i, s + 1]]:
				var ei := int(e[0])
				var es := int(e[1]) % n
				var cc := c.darkened(0.06 * _h(ei, es + 160))
				if ei > rim and (ei - rim) % 2 == 1:
					cc = cc.darkened(0.10)
				if ei < rim and es % 6 == 0:
					cc = cc.darkened(0.20)
				cols.append(cc.lerp(Color(0.24, 0.18, 0.07), 0.34 * clampf(1.0 - float(ei) / 3.0, 0.0, 1.0) + 0.5 * maxf(0.0, _h(ei / 2, es / 3 + 170) - 0.62)))
			_quad4(k, "oilskin", [tip * (p[0] as Vector3), tip * (p[1] as Vector3), tip * (p[2] as Vector3), tip * (p[3] as Vector3)], nn, cols)
	k.ball("oilskin", Vector3(0.008, 0.005, 0.008), tip * Vector3(0.0, 0.113, 0.0), c.darkened(0.35), 8, 4)
	# Its strings, and one ear flap down.
	for s: float in [-1.0, 1.0]:
		_tube(k, "cloth", [tip * Vector3(0.02, -0.006, s * 0.096), Vector3(0.05, 0.010, s * 0.125), Vector3(0.10, 0.004, s * 0.150), Vector3(0.155, 0.003, s * 0.118), Vector3(0.185, 0.003, s * 0.085)], 0.0035, 0.003, Color(0.60, 0.55, 0.42), 5, 61, 0.0)

static func _measure(k: MeshKit) -> void:
	var shade := func(c: Color, a: float, y: float) -> Color:
		return c.lerp(Color(0.24, 0.40, 0.34), clampf(0.42 * sin(a * 2.0 + 1.0) * sin(y * 60.0) + 0.10, 0.0, 0.5)).darkened(0.12 * absf(sin(a * 5.0 + y * 25.0)))
	_turn(k, "brass", [[0.0, 0.0], [0.058, 0.0], [0.061, 0.004], [0.061, 0.012], [0.057, 0.016], [0.060, 0.05], [0.055, 0.085], [0.043, 0.112], [0.039, 0.125], [0.043, 0.140], [0.050, 0.150], [0.047, 0.151], [0.040, 0.140], [0.036, 0.125], [0.040, 0.112], [0.052, 0.085], [0.056, 0.05], [0.0, 0.03]], COPPER, 28, shade)
	for y: float in [0.020, 0.096, 0.147]:
		k.torus("brass", [0.060, 0.050, 0.050][[0.020, 0.096, 0.147].find(y)], 0.0022, Vector3(0.0, y, 0.0), COPPER.darkened(0.2), Basis.IDENTITY, 28, 5)
	# The lip, dented, and the handle, riveted.
	for i in 6:
		var a0 := -0.55 + 1.1 * float(i) / 6.0
		var a1 := -0.55 + 1.1 * float(i + 1) / 6.0
		var f := func(a: float) -> float: return 1.0 - absf(a) / 0.55
		var p0 := Vector3(cos(a0) * 0.048, 0.146, sin(a0) * 0.048)
		var p1 := Vector3(cos(a1) * 0.048, 0.146, sin(a1) * 0.048)
		var q0 := Vector3(cos(a0) * (0.050 + 0.026 * float(f.call(a0))), 0.150 + 0.012 * float(f.call(a0)), sin(a0) * (0.050 - 0.006 * float(f.call(a0))))
		var q1 := Vector3(cos(a1) * (0.050 + 0.026 * float(f.call(a1))), 0.150 + 0.012 * float(f.call(a1)), sin(a1) * (0.050 - 0.006 * float(f.call(a1))))
		k.quad("brass", p1, p0, q0, q1, COPPER)
		k.quad("brass", p0, p1, q1, q0, COPPER.darkened(0.3))
	_tube(k, "brass", [Vector3(-0.046, 0.142, 0.0), Vector3(-0.075, 0.148, 0.0), Vector3(-0.098, 0.128, 0.0), Vector3(-0.100, 0.094, 0.0), Vector3(-0.084, 0.060, 0.0), Vector3(-0.058, 0.044, 0.0)], 0.0065, 0.0055, COPPER.darkened(0.08), 8, 71, 0.0)
	for y: float in [0.142, 0.044]:
		k.ball("brass", Vector3(0.006, 0.006, 0.006), Vector3(-0.050 if y > 0.1 else -0.061, y, 0.0), COPPER.lightened(0.15), 8, 5)

static func _knight(k: MeshKit) -> void:
	var c := Color(0.80, 0.72, 0.56)
	_turn(k, "wax", [[0.0, 0.0], [0.0185, 0.0], [0.0195, 0.003], [0.0185, 0.008], [0.0145, 0.011], [0.0150, 0.014], [0.0120, 0.017], [0.0105, 0.022], [0.0, 0.022]], c, 20,
		func(cc: Color, a: float, _y: float) -> Color: return cc.darkened(0.10 * _h(int(a * 9.0), 170)))
	_loft(k, "wax", [[Vector3(-0.002, 0.020, 0.0), 0.0078, 0.0115], [Vector3(-0.0035, 0.030, 0.0), 0.0072, 0.0110], [Vector3(-0.0030, 0.040, 0.0), 0.0064, 0.0100], [Vector3(0.0010, 0.049, 0.0), 0.0058, 0.0085], [Vector3(0.0050, 0.0545, 0.0), 0.0052, 0.0060], [Vector3(0.0065, 0.0570, 0.0), 0.0030, 0.0030]], c, 10, Vector3.RIGHT, 81, 0.05)
	# The face, forward and down; the ears; a mane marked with a thumbnail.
	_loft(k, "wax", [[Vector3(0.0010, 0.0510, 0.0), 0.0056, 0.0066], [Vector3(0.0085, 0.0478, 0.0), 0.0052, 0.0058], [Vector3(0.0155, 0.0425, 0.0), 0.0040, 0.0044], [Vector3(0.0195, 0.0390, 0.0), 0.0036, 0.0036], [Vector3(0.0210, 0.0376, 0.0), 0.0018, 0.0018]], c.lightened(0.03), 9, Vector3.UP, 82, 0.05)
	for s: float in [-1.0, 1.0]:
		_loft(k, "wax", [[Vector3(0.0015, 0.0545, s * 0.0030), 0.0018, 0.0018], [Vector3(0.0000, 0.0640, s * 0.0042), 0.0004, 0.0004]], c, 5, Vector3.RIGHT, 83, 0.0)
		k.ball("paint", Vector3(0.0009, 0.0009, 0.0009), Vector3(0.0085, 0.0510, s * 0.0050), Color(0.16, 0.10, 0.06), 6, 4)
		k.ball("paint", Vector3(0.0007, 0.0007, 0.0006), Vector3(0.0196, 0.0405, s * 0.0024), Color(0.16, 0.10, 0.06), 5, 4)
	for i in 8:
		var t := float(i) / 7.0
		k.bevelled("wax", Vector3(0.0050, 0.0062, 0.0046), Vector3(lerpf(-0.0006, -0.0124, sin(t * PI * 0.62)), lerpf(0.0575, 0.0270, t), 0.0), c.darkened(0.06 + 0.10 * float(i % 2)), Basis(Vector3.BACK, 0.85 - 1.05 * t), 0.0010)

static func _stone_lamp(k: MeshKit) -> void:
	# A beach stone, ground out, soot in the hollow, a cross pecked on its side.
	var c := Color(0.42, 0.41, 0.39)
	var n := 22
	var prof := [[0.062, 0.0], [0.098, 0.012], [0.118, 0.040], [0.114, 0.068], [0.098, 0.086], [0.080, 0.088], [0.068, 0.076], [0.048, 0.054], [0.0, 0.048]]
	var pt := func(i: int, s: int) -> Vector3:
		var a := TAU * float(s % n) / float(n)
		var r: float = float(prof[i][0]) * (1.0 + 0.10 * sin(a * 2.0 + 0.6) + 0.05 * sin(a * 3.0) + 0.03 * (_h(i, (s % n) + 190) - 0.5))
		return Vector3(cos(a) * r * 1.12, float(prof[i][1]) + 0.004 * sin(a * 3.0 + float(i)), sin(a) * r * 0.94)
	for i in prof.size() - 1:
		for s in n:
			var p := [pt.call(i, s + 1), pt.call(i, s), pt.call(i + 1, s), pt.call(i + 1, s + 1)]
			var soot := clampf((float(i) - 4.2) / 2.0, 0.0, 1.0)
			var cc := c.darkened(0.16 * _h(i, s + 210)).lerp(Color(0.035, 0.032, 0.030), soot)
			if i <= 1:
				cc = cc.darkened(0.18)
			k.quad("stone", p[0], p[1], p[2], p[3], cc, PackedVector2Array([Vector2(float(s + 1) * 0.05, float(i) * 0.06), Vector2(float(s) * 0.05, float(i) * 0.06), Vector2(float(s) * 0.05, float(i + 1) * 0.06), Vector2(float(s + 1) * 0.05, float(i + 1) * 0.06)]))
	# Moss for a wick, burnt at the end.
	_tube(k, "cloth", [Vector3(-0.01, 0.052, 0.012), Vector3(0.018, 0.066, 0.02), Vector3(0.060, 0.086, 0.030), Vector3(0.092, 0.094, 0.036)], 0.009, 0.006, Color(0.20, 0.22, 0.10), 6, 91, 0.3)
	k.ball("cloth", Vector3(0.009, 0.007, 0.008), Vector3(0.095, 0.094, 0.037), Color(0.05, 0.045, 0.04), 7, 4)
	for b: Array in [[Vector3(0.0, 0.052, 0.0), Vector3(0.009, 0.044, 0.004)], [Vector3(0.0, 0.058, 0.0), Vector3(0.032, 0.009, 0.004)]]:
		k.bevelled("stone", b[1], (b[0] as Vector3) + Vector3(0.0, 0.0, 0.0994 - 0.12 * ((b[0] as Vector3).y - 0.052)), Color(0.74, 0.72, 0.67), Basis(Vector3.RIGHT, -0.12), 0.001)

static func _scissors(k: MeshKit) -> void:
	# Lying a little open, up against something.
	k.xf = Transform3D(Basis(Vector3.UP, 0.5) * Basis(Vector3.RIGHT, -0.5), Vector3(0.0, 0.016, 0.0))
	var c := BRASS
	for s: float in [-1.0, 1.0]:
		var open := s * 0.16
		var b := Basis(Vector3.BACK, open)
		var y := 0.0035 * s
		# Blade, shank, bow.
		var blade := []
		for i in 6:
			var t := float(i) / 5.0
			blade.append([b * Vector3(s * 0.0030 * (1.0 - t), -0.010 + 0.090 * t, 0.0) + Vector3(0.0, 0.10, y), lerpf(0.0098, 0.0030, pow(t, 1.3)), 0.0020])
		_loft(k, "brass", blade, c, 8, Vector3.BACK, 100, 0.0)
		var pts := [Vector3(0.0, 0.10, y)]
		for i in range(1, 5):
			var t := float(i) / 4.0
			pts.append(b * Vector3(-s * 0.012 * sin(t * PI), -0.056 * t, 0.0) + Vector3(0.0, 0.10, y))
		_tube(k, "brass", pts, 0.0052, 0.0042, c, 8, 101, 0.0)
		var ring := (pts[-1] as Vector3) + b * Vector3(s * 0.004, -0.021, 0.0)
		k.torus("brass", 0.0205, 0.0042, ring, c.lightened(0.05), Basis(Vector3.RIGHT, PI * 0.5), 22, 7)
	k.cyl("brass", 0.0068, 0.0068, 0.013, Vector3(0.0, 0.10, 0.0), c.lightened(0.14), 12, Basis(Vector3.RIGHT, PI * 0.5))
	# The box on the one blade, for the burnt end of the wick; soot in it.
	var bb := Basis(Vector3.BACK, 0.16)
	var bp := bb * Vector3(0.0105, 0.048, 0.0) + Vector3(0.0, 0.10, 0.0065)
	k.bevelled("brass", Vector3(0.022, 0.034, 0.012), bp, c.darkened(0.08), bb, 0.0015)
	k.bevelled("paint", Vector3(0.017, 0.028, 0.002), bp + Vector3(0.0, 0.0, 0.0060), Color(0.05, 0.045, 0.04), bb, 0.0)
	k.xf = Transform3D.IDENTITY

# ---- letters in bottles ----

const BOTTLES := {
	# [radius, height] up the outside, then where the cork sits and how thick it is.
	"onion": {"prof": [[0.0, 0.010], [0.040, 0.0], [0.060, 0.006], [0.073, 0.030], [0.074, 0.052], [0.062, 0.080], [0.040, 0.098], [0.024, 0.112], [0.018, 0.135], [0.0155, 0.160], [0.0205, 0.163], [0.0205, 0.170], [0.0145, 0.172]], "cork": [0.172, 0.0125], "roll": [0.016, 0.058, 0.62, 0.016]},
	"naval": {"prof": [[0.0, 0.012], [0.034, 0.0], [0.042, 0.006], [0.0435, 0.03], [0.042, 0.120], [0.038, 0.136], [0.022, 0.156], [0.0165, 0.180], [0.015, 0.212], [0.0195, 0.215], [0.0195, 0.224], [0.0135, 0.226]], "cork": [0.226, 0.0118], "roll": [0.015, 0.115, 0.12, 0.012]},
	"ale": {"prof": [[0.0, 0.010], [0.030, 0.0], [0.036, 0.005], [0.037, 0.03], [0.037, 0.135], [0.033, 0.152], [0.019, 0.172], [0.0145, 0.190], [0.0142, 0.206], [0.0185, 0.209], [0.0185, 0.219], [0.0125, 0.221]], "cork": [0.221, 0.0110], "roll": [0.0145, 0.120, 0.14, 0.012]},
	"amber": {"prof": [[0.0, 0.008], [0.028, 0.0], [0.033, 0.005], [0.034, 0.02], [0.034, 0.118], [0.029, 0.134], [0.016, 0.146], [0.0135, 0.156], [0.0135, 0.176], [0.0172, 0.178], [0.0172, 0.188], [0.0118, 0.190]], "cork": [0.190, 0.0105], "roll": [0.0135, 0.105, 0.14, 0.012]},
	"chemist": {"prof": [[0.0, 0.006], [0.028, 0.0], [0.033, 0.004], [0.034, 0.012], [0.034, 0.112], [0.030, 0.124], [0.015, 0.132], [0.0125, 0.138], [0.0125, 0.150], [0.0180, 0.152], [0.0180, 0.160], [0.0115, 0.161]], "cork": [0.161, 0.0105], "roll": [0.0135, 0.100, 0.14, 0.010]},
	"whisky": {"prof": [[0.0, 0.012], [0.034, 0.0], [0.040, 0.005], [0.0405, 0.02], [0.0405, 0.150], [0.037, 0.170], [0.020, 0.196], [0.0150, 0.210], [0.0148, 0.246], [0.0175, 0.248], [0.0175, 0.262], [0.0125, 0.263]], "cork": [0.263, 0.0115], "roll": [0.0125, 0.140, 0.12, 0.012]},
}

# A bottle lying propped on its shoulder: `wax` over the cork (none if it's see-through).
static func _bottle(k: MeshKit, kind: String, glass: Color, wax: Color) -> void:
	var b: Dictionary = BOTTLES[kind]
	var prof: Array = b["prof"]
	var r := 0.0
	for p: Array in prof:
		r = maxf(r, float(p[0]))
	var h := float(prof[-1][1])
	k.xf = Transform3D(Basis(Vector3.UP, 0.5) * Basis(Vector3.BACK, -1.16), Vector3(-h * 0.42, r * 0.94, 0.0))
	# Ribs down a chemist's bottle, so that nobody drinks it in the dark.
	if kind == "chemist":
		for i in 14:
			var a := TAU * float(i) / 14.0
			k.rod("glass", Vector3(cos(a) * 0.034, 0.016, sin(a) * 0.034), Vector3(cos(a) * 0.034, 0.108, sin(a) * 0.034), 0.0022, Color(glass, 0.5), 5)
	_turn(k, "glass", prof, glass, 24)
	# (Salt and age: a bloom on the lower side, and a line where the sea stood.)
	_turn(k, "glass", [[r * 0.995, h * 0.16], [r * 1.004, h * 0.18], [r * 1.004, h * 0.30], [r * 0.995, h * 0.32]], Color(0.85, 0.87, 0.82, 0.10), 24)
	# The letter: a roll, its edge showing, a thread round it.
	var roll: Array = b["roll"]
	var lean := Basis(Vector3.BACK, float(roll[2]) * 0.5)
	var y := float(roll[3])
	var len_r := float(roll[1])
	var mid := Vector3(0.0, y + len_r * 0.5, 0.0)
	var turns := 40
	var prev := Vector3.ZERO
	for i in turns + 1:
		var t := float(i) / float(turns)
		var a := t * TAU * 1.8
		var rr := float(roll[0]) * lerpf(0.55, 1.0, t)
		var p := Vector3(cos(a) * rr, 0.0, sin(a) * rr)
		if i > 0:
			var up := Vector3(0.0, len_r * 0.5, 0.0)
			var cc := PAPER.darkened(0.10 * _h(i / 5, 240))
			k.quad("cloth", mid + lean * (p - up), mid + lean * (prev - up), mid + lean * (prev + up), mid + lean * (p + up), cc)
			k.quad("cloth", mid + lean * (prev - up), mid + lean * (p - up), mid + lean * (p + up), mid + lean * (prev + up), cc.darkened(0.15))
		prev = p
	k.torus("rope", float(roll[0]) * 1.03, 0.0012, mid, Color(0.42, 0.20, 0.16), lean, 18, 4)
	var c: Array = b["cork"]
	k.cyl("cloth", float(c[1]) * 0.94, float(c[1]), 0.022, Vector3(0.0, float(c[0]) - 0.002, 0.0), CORK, 14)
	if wax.a > 0.0:
		_turn(k, "wax", [[float(c[1]) * 1.55, float(c[0]) - 0.026], [float(c[1]) * 1.66, float(c[0]) - 0.012], [float(c[1]) * 1.52, float(c[0]) + 0.004], [float(c[1]) * 1.18, float(c[0]) + 0.012], [0.0, float(c[0]) + 0.013]], wax, 16,
			func(cc: Color, a: float, _y: float) -> Color: return cc.darkened(0.2 * _h(int(a * 5.0), 250)))
		for i in 4:
			var a := TAU * _h(i, 251)
			k.ball("wax", Vector3(0.0028, 0.010 + 0.007 * _h(i, 252), 0.0028), Vector3(cos(a) * float(c[1]) * 1.48, float(c[0]) - 0.030, sin(a) * float(c[1]) * 1.48), wax, 7, 5)
	k.xf = Transform3D.IDENTITY
