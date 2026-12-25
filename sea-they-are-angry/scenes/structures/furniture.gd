class_name Furniture
extends RefCounted
## What stands in the rooms a keeper can walk into (the cottage, the shed), drawn with
## MeshKit a piece at a time. Each is drawn standing at its own origin with its front to
## -Z, and `at` puts it in its place. What's above Interior.LOW goes in `up`, which lifts
## away with the roof. Nothing here is solid: the room that uses it says what is.
##
## Three surfaces are the caller's to give (they glow, or don't): "coals", "lamp", "dial".

const OAK := Color(0.40, 0.29, 0.19)
const PINE := Color(0.63, 0.50, 0.35)
const BLACKED := Color(0.085, 0.085, 0.09)
const STEEL := Color(0.55, 0.55, 0.56)
const BRASS := Color(0.78, 0.60, 0.28)
const ENAMEL := Color(0.86, 0.86, 0.82)
const BLUE := Color(0.17, 0.26, 0.42)
const CORD := Color(0.60, 0.52, 0.38)

static func at(x: float, z: float, turn: float = 0.0, y: float = 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, turn), Vector3(x, y, z))

static func _h(a: int, b: int = 0) -> float:
	return fposmod(sin(float(a) * 12.9898 + float(b) * 78.233) * 43758.5453, 1.0)

# ---- the room itself ----

## Floorboards over `w` by `d`, laid along X in rows, each row in two or three lengths.
static func planks(k: MeshKit, w: float, d: float, y: float, col: Color, rows: int = 16) -> void:
	var deep := d / float(rows)
	for i in rows:
		var x := -w * 0.5
		var j := 0
		while x < w * 0.5 - 0.01:
			var l := minf(0.9 + 1.7 * _h(i, j + 3), w * 0.5 - x)
			if w * 0.5 - (x + l) < 0.4:
				l = w * 0.5 - x
			k.bevelled("beam", Vector3(l - 0.004, 0.03, deep - 0.005), Vector3(x + l * 0.5, y - 0.015 - 0.003 * _h(i, j), -d * 0.5 + deep * (float(i) + 0.5)), col.darkened(0.22 * _h(i, j + 9)), Basis.IDENTITY, 0.004)
			for e: float in [x + 0.04, x + l - 0.04]:
				for s: float in [-0.25, 0.25]:
					k.box("iron", Vector3(0.008, 0.002, 0.008), Vector3(e, y + 0.0005, -d * 0.5 + deep * (float(i) + 0.5 + s)), Color(0.1, 0.09, 0.08))
			x += l
			j += 1

## A floor of flagstones, no two the same size.
static func flags(k: MeshKit, w: float, d: float, y: float, col: Color) -> void:
	var z := -d * 0.5
	var i := 0
	while z < d * 0.5 - 0.01:
		var deep := minf(0.42 + 0.2 * _h(i, 1), d * 0.5 - z)
		if d * 0.5 - (z + deep) < 0.2:
			deep = d * 0.5 - z
		var x := -w * 0.5
		var j := 0
		while x < w * 0.5 - 0.01:
			var l := minf(0.4 + 0.45 * _h(i, j + 5), w * 0.5 - x)
			if w * 0.5 - (x + l) < 0.25:
				l = w * 0.5 - x
			k.bevelled("dressed", Vector3(l - 0.012, 0.05, deep - 0.012), Vector3(x + l * 0.5, y - 0.025 - 0.006 * _h(i, j + 2), z + deep * 0.5), col.darkened(0.2 * _h(i * 3, j)), Basis(Vector3.RIGHT, 0.006 * (_h(j, i) - 0.5)), 0.01)
			x += l
			j += 1
		z += deep
		i += 1

## Matchboarding from `a` to `b` along a wall, `h` high, standing off it towards `into`,
## with a skirting and a rail along the top.
static func panelling(k: MeshKit, a: Vector3, b: Vector3, h: float, col: Color, into: Vector3) -> void:
	var along := (b - a).normalized()
	var long := a.distance_to(b)
	var turn := Basis(along, Vector3.UP, along.cross(Vector3.UP))
	var n := maxi(1, roundi(long / 0.115))
	var w := long / float(n)
	for i in n:
		k.bevelled("beam", Vector3(w - 0.003, h, 0.014), a + along * w * (float(i) + 0.5) + Vector3.UP * h * 0.5 + into * 0.007, col.darkened(0.09 * _h(i, int(long * 10.0))), turn, 0.004)
	k.bevelled("beam", Vector3(long, 0.11, 0.026), (a + b) * 0.5 + Vector3.UP * 0.055 + into * 0.013, col.darkened(0.18), turn, 0.006)
	k.bevelled("beam", Vector3(long, 0.035, 0.04), (a + b) * 0.5 + Vector3.UP * (h + 0.012) + into * 0.02, col.lightened(0.05), turn, 0.01)

## The walls plastered, from `y0` up to `y1`, between `a` and `b`, standing just off the
## stone towards `into`.
static func plaster(k: MeshKit, a: Vector2, b: Vector2, y0: float, y1: float, col: Color, into: Vector2) -> void:
	var c := (a + b) * 0.5 + into * 0.004
	var size := Vector3(maxf(absf(b.x - a.x), 0.012), y1 - y0, maxf(absf(b.y - a.y), 0.012))
	k.box("limewash", size, Vector3(c.x, (y0 + y1) * 0.5, c.y), col)

## A small sash window seen from inside: its frame, bars and sill, a curtain drawn to
## either side. The panes are "pane": the caller's.
static func window(k: MeshKit, where: Transform3D, w: float, h: float, cloth: Color) -> void:
	k.xf = where * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -0.016))
	var white := Color(0.80, 0.78, 0.70)
	k.box("pane", Vector3(w, h, 0.01), Vector3(0.0, 0.0, 0.0))
	for sx: float in [-1.0, 1.0]:
		k.bevelled("beam", Vector3(0.055, h + 0.11, 0.05), Vector3(sx * (w * 0.5 + 0.02), 0.0, -0.02), white, Basis.IDENTITY, 0.008)
	k.bevelled("beam", Vector3(w + 0.1, 0.055, 0.05), Vector3(0.0, h * 0.5 + 0.02, -0.02), white, Basis.IDENTITY, 0.008)
	k.bevelled("beam", Vector3(w + 0.22, 0.035, 0.15), Vector3(0.0, -h * 0.5 - 0.02, -0.06), white, Basis.IDENTITY, 0.01)
	k.bevelled("beam", Vector3(0.028, h, 0.026), Vector3(0.0, 0.0, -0.015), white, Basis.IDENTITY, 0.006)
	k.bevelled("beam", Vector3(w, 0.034, 0.034), Vector3(0.0, 0.0, -0.018), white, Basis.IDENTITY, 0.006)
	k.rod("brass", Vector3(-w * 0.5 - 0.16, h * 0.5 + 0.09, -0.07), Vector3(w * 0.5 + 0.16, h * 0.5 + 0.09, -0.07), 0.008, BRASS, 7)
	for sx: float in [-1.0, 1.0]:
		k.ball("brass", Vector3(0.017, 0.017, 0.017), Vector3(sx * (w * 0.5 + 0.17), h * 0.5 + 0.09, -0.07), BRASS, 8, 5)
		curtain(k, Vector3(sx * (w * 0.5 + 0.14), h * 0.5 + 0.095, -0.07), Vector3(sx * (w * 0.5 - 0.09), h * 0.5 + 0.095, -0.07), h + 0.2, 0.55, cloth, 4)
	k.xf = Transform3D.IDENTITY

## A curtain from `a` to `b` along its rail, `drop` long, held in to `tied` of its width
## two thirds of the way down (1 hangs straight).
static func curtain(k: MeshKit, a: Vector3, b: Vector3, drop: float, tied: float, col: Color, folds: int = 5) -> void:
	var along := b - a
	var out := along.normalized().cross(Vector3.UP)
	var n := folds * 6
	for face: float in [1.0, -1.0]:
		var rows: Array[PackedVector3Array] = []
		var cols: Array[PackedColorArray] = []
		for r in 9:
			var v := 1.0 - float(r) / 8.0
			var pinch := lerpf(1.0, tied, exp(-pow((v - 0.66) / 0.2, 2.0)))
			var row := PackedVector3Array()
			var tint := PackedColorArray()
			for i in n + 1:
				var u := float(i) / float(n)
				if face < 0.0:
					u = 1.0 - u
				var wave := sin(u * TAU * float(folds))
				var deep := (0.016 + 0.012 * v) * (1.0 + 0.5 * (1.0 - pinch))
				row.append(a + along * (u * pinch) - Vector3.UP * drop * v + out * (wave * deep + 0.002 * face))
				tint.append(col.darkened(0.16 - 0.16 * wave))
			rows.append(row)
			cols.append(tint)
		k.skin("cloth", rows, cols)

# ---- the fire ----

## A black kitchen range 0.95 wide: the fire behind its bars, an ash door, an oven, two
## rings on top, a brass rail with a cloth over it, and its flue going up to `flue`.
static func cooker(k: MeshKit, up: MeshKit, where: Transform3D, flue: float) -> void:
	k.xf = where
	up.xf = where
	var c := BLACKED
	k.bevelled("iron", Vector3(0.95, 0.07, 0.5), Vector3(0.0, 0.035, 0.02), c.darkened(0.3), Basis.IDENTITY, 0.008)
	for x: float in [-0.455, -0.02, 0.455]:
		k.bevelled("iron", Vector3(0.045, 0.6, 0.5), Vector3(x, 0.37, 0.0), c, Basis.IDENTITY, 0.008)
	k.box("iron", Vector3(0.92, 0.6, 0.03), Vector3(0.0, 0.37, 0.235), c.darkened(0.5))
	# The fire: coals in the box, bars across it, the ash door under.
	k.box("iron", Vector3(0.4, 0.02, 0.44), Vector3(-0.24, 0.29, 0.0), c.darkened(0.6))
	for i in 16:
		var p := Vector3(-0.39 + 0.30 * _h(i, 2), 0.32 + 0.10 * _h(i, 4) * (0.4 + 0.6 * _h(i, 7)), -0.19 + 0.3 * _h(i, 5))
		var r := 0.03 + 0.025 * _h(i, 3)
		k.ball("coals" if _h(i, 11) > 0.25 else "paint", Vector3(r, r * 0.75, r * 0.9), p, Color.WHITE if _h(i, 11) > 0.25 else Color(0.04, 0.035, 0.035), 6, 4)
	k.bevelled("iron", Vector3(0.40, 0.14, 0.035), Vector3(-0.24, 0.6, -0.235), c, Basis.IDENTITY, 0.008)
	for i in 5:
		var y := 0.315 + 0.052 * float(i)
		k.rod("iron", Vector3(-0.43, y, -0.245), Vector3(-0.05, y, -0.245), 0.009, c.lightened(0.05), 6)
	for x: float in [-0.43, -0.24, -0.05]:
		k.rod("iron", Vector3(x, 0.29, -0.25), Vector3(x, 0.54, -0.25), 0.011, c.lightened(0.05), 6)
	k.bevelled("iron", Vector3(0.36, 0.17, 0.03), Vector3(-0.24, 0.175, -0.245), c.lightened(0.02), Basis.IDENTITY, 0.01)
	for i in 4:
		k.box("iron", Vector3(0.03, 0.07, 0.004), Vector3(-0.31 + 0.047 * float(i), 0.175, -0.262), Color(0.01, 0.01, 0.01))
	k.ball("brass", Vector3(0.016, 0.016, 0.016), Vector3(-0.1, 0.175, -0.275), BRASS, 8, 5)
	# The oven: a panelled door on strap hinges, its latch, the maker's plate.
	k.bevelled("iron", Vector3(0.40, 0.50, 0.035), Vector3(0.22, 0.36, -0.245), c.lightened(0.02), Basis.IDENTITY, 0.012)
	k.bevelled("iron", Vector3(0.29, 0.36, 0.014), Vector3(0.21, 0.36, -0.267), c.lightened(0.04), Basis.IDENTITY, 0.006)
	for y: float in [0.22, 0.5]:
		k.bevelled("iron", Vector3(0.15, 0.026, 0.012), Vector3(0.35, y, -0.27), c.lightened(0.07), Basis.IDENTITY, 0.004)
		k.rod("iron", Vector3(0.425, y - 0.03, -0.262), Vector3(0.425, y + 0.03, -0.262), 0.012, c.lightened(0.07), 8)
	k.rod("wire", Vector3(0.05, 0.36, -0.285), Vector3(0.05, 0.27, -0.29), 0.009, STEEL, 7)
	k.ball("brass", Vector3(0.017, 0.017, 0.017), Vector3(0.05, 0.255, -0.29), BRASS, 8, 5)
	k.cyl("brass", 0.045, 0.045, 0.006, Vector3(0.21, 0.42, -0.276), BRASS.darkened(0.15), 16, Basis(Vector3.RIGHT, PI * 0.5).scaled(Vector3(1.0, 1.0, 0.55)))
	# The top, its rings and its rail.
	k.bevelled("iron", Vector3(1.02, 0.04, 0.58), Vector3(0.0, 0.69, -0.01), c.lightened(0.03), Basis.IDENTITY, 0.012)
	for x: float in [-0.24, 0.23]:
		k.cyl("iron", 0.125, 0.125, 0.008, Vector3(x, 0.713, -0.05), c.lightened(0.07), 20)
		k.torus("iron", 0.075, 0.003, Vector3(x, 0.718, -0.05), c.darkened(0.6), Basis.IDENTITY, 18, 4)
	k.rod("brass", Vector3(-0.49, 0.66, -0.34), Vector3(0.49, 0.66, -0.34), 0.011, BRASS, 8)
	for x: float in [-0.44, 0.44]:
		k.rod("brass", Vector3(x, 0.67, -0.27), Vector3(x, 0.66, -0.34), 0.009, BRASS, 6)
		k.ball("brass", Vector3(0.018, 0.018, 0.018), Vector3(signf(x) * 0.5, 0.66, -0.34), BRASS, 8, 5)
	towel(k, Vector3(0.23, 0.672, -0.34), 0.24, 0.27, Color(0.80, 0.78, 0.70), Color(0.55, 0.20, 0.17))
	# The flue, a collar at its foot.
	k.cyl("iron", 0.10, 0.085, 0.05, Vector3(0.0, 0.735, 0.14), c.lightened(0.05), 14)
	up.cyl("iron", 0.075, 0.075, flue - 0.72, Vector3(0.0, (flue + 0.72) * 0.5, 0.14), c.lightened(0.02), 14)
	up.cyl("iron", 0.083, 0.083, 0.03, Vector3(0.0, lerpf(0.72, flue, 0.55), 0.14), c.lightened(0.06), 14)
	k.xf = Transform3D.IDENTITY
	up.xf = Transform3D.IDENTITY

## A cloth over a rail, hanging `drop` in front and half that behind.
static func towel(k: MeshKit, over: Vector3, w: float, drop: float, col: Color, stripe: Color) -> void:
	var line: Array[Vector2] = [Vector2(0.022, -drop * 0.5), Vector2(0.02, -drop * 0.22), Vector2(0.014, -0.02), Vector2(0.0, 0.004), Vector2(-0.014, -0.02), Vector2(-0.021, -drop * 0.3), Vector2(-0.024, -drop * 0.62), Vector2(-0.024, -drop * 0.8), Vector2(-0.026, -drop)]
	for face: float in [1.0, -1.0]:
		var rows: Array[PackedVector3Array] = []
		var cols: Array[PackedColorArray] = []
		for i in line.size():
			var row := PackedVector3Array()
			var tint := PackedColorArray()
			for j in 10:
				var u := float(j) / 9.0
				if face > 0.0:
					u = 1.0 - u
				var sway := 0.006 * sin(u * 11.0) * clampf(-line[i].y / drop, 0.0, 1.0)
				row.append(over + Vector3((u - 0.5) * w * (1.0 - 0.06 * clampf(-line[i].y / drop, 0.0, 1.0)), line[i].y, line[i].x + sway + 0.0015 * face * signf(line[i].x)))
				tint.append((stripe if i >= line.size() - 3 and i < line.size() - 1 else col).darkened(0.08 + 0.08 * sin(u * 11.0)))
			rows.append(row)
			cols.append(tint)
		k.skin("cloth", rows, cols)

static func kettle(k: MeshKit, where: Transform3D, col: Color) -> void:
	k.xf = where
	k.turned("paint", Vector3.ZERO, [[0.0, 0.0], [0.105, 0.0], [0.118, 0.022], [0.115, 0.07], [0.09, 0.115], [0.055, 0.135], [0.052, 0.142], [0.035, 0.152], [0.0, 0.155]], col, 18)
	k.ball("iron", Vector3(0.013, 0.013, 0.013), Vector3(0.0, 0.166, 0.0), BLACKED, 8, 5)
	k.rod("paint", Vector3(0.09, 0.045, 0.0), Vector3(0.155, 0.1, 0.0), 0.024, col, 9, 0.015)
	k.rod("paint", Vector3(0.155, 0.1, 0.0), Vector3(0.185, 0.14, 0.0), 0.015, col, 9, 0.011)
	var prev := Vector3(-0.085, 0.12, 0.0)
	for i in range(1, 9):
		var a := PI * (1.0 - float(i) / 8.0)
		var p := Vector3(cos(a) * 0.085, 0.12 + sin(a) * 0.115, 0.0)
		k.rod("beam" if i > 2 and i < 7 else "iron", prev, p, 0.010 if i > 2 and i < 7 else 0.006, OAK if i > 2 and i < 7 else BLACKED, 7)
		prev = p
	k.xf = Transform3D.IDENTITY

## A pan with its lid on and a handle out to one side.
static func pan(k: MeshKit, where: Transform3D, r: float, h: float, col: Color) -> void:
	k.xf = where
	k.turned("paint", Vector3.ZERO, [[0.0, 0.0], [r * 0.94, 0.0], [r, 0.012], [r, h], [r + 0.006, h], [r + 0.006, h + 0.008], [r * 0.5, h + 0.022], [0.0, h + 0.026]], col, 20)
	k.ball("paint", Vector3(0.017, 0.013, 0.017), Vector3(0.0, h + 0.036, 0.0), BLACKED, 8, 5)
	k.timber("paint", Vector3(r - 0.01, h * 0.78, 0.0), Vector3(r + 0.17, h * 0.92, 0.0), 0.024, 0.01, BLACKED, Vector3.UP, 0.003)
	k.xf = Transform3D.IDENTITY

## A scuttle of coal with its shovel, and a poker and tongs leaning by it.
static func coal(k: MeshKit, where: Transform3D) -> void:
	k.xf = where
	k.turned("paint", Vector3.ZERO, [[0.0, 0.0], [0.10, 0.0], [0.105, 0.02], [0.15, 0.24], [0.156, 0.24], [0.156, 0.248], [0.144, 0.248], [0.13, 0.16], [0.0, 0.16]], Color(0.13, 0.15, 0.14), 16)
	for i in 14:
		var a := TAU * _h(i, 1)
		var d := 0.11 * sqrt(_h(i, 2))
		k.cushion("paint", Vector3.ONE * (0.05 + 0.035 * _h(i, 3)), Vector3(cos(a) * d, 0.19 + 0.05 * (1.0 - d / 0.11), sin(a) * d), Color(0.05, 0.05, 0.055).lightened(0.05 * _h(i, 4)), Basis(Vector3(_h(i, 5), 1.0, _h(i, 6)).normalized(), 5.0 * _h(i, 7)), 0.35, 6, 4)
	var prev := Vector3(-0.15, 0.24, 0.0)
	for i in range(1, 8):
		var a := PI * (1.0 - float(i) / 7.0)
		var p := Vector3(cos(a) * 0.15, 0.24 + sin(a) * 0.15, 0.03 * sin(a))
		k.rod("iron", prev, p, 0.006, BLACKED, 6)
		prev = p
	k.rod("iron", Vector3(0.05, 0.2, -0.05), Vector3(0.12, 0.46, -0.14), 0.008, BLACKED.lightened(0.06), 6)
	k.ball("brass", Vector3(0.014, 0.014, 0.014), Vector3(0.122, 0.47, -0.143), BRASS, 8, 5)
	k.xf = Transform3D.IDENTITY

# ---- table and chairs, and what's on them ----

static func table(k: MeshKit, where: Transform3D, w: float, d: float, h: float, col: Color) -> void:
	k.xf = where
	var n := 5
	for i in n:
		k.bevelled("beam", Vector3(w, 0.03, d / float(n) - 0.002), Vector3(0.0, h - 0.015, -d * 0.5 + d * (float(i) + 0.5) / float(n)), col.lightened(0.12).darkened(0.13 * _h(i, 21)), Basis.IDENTITY, 0.006)
	for s: float in [-1.0, 1.0]:
		k.bevelled("beam", Vector3(w - 0.16, 0.1, 0.022), Vector3(0.0, h - 0.08, s * (d * 0.5 - 0.07)), col.darkened(0.1), Basis.IDENTITY, 0.005)
		k.bevelled("beam", Vector3(0.022, 0.1, d - 0.16), Vector3(s * (w * 0.5 - 0.07), h - 0.08, 0.0), col.darkened(0.1), Basis.IDENTITY, 0.005)
		for t: float in [-1.0, 1.0]:
			var x := s * (w * 0.5 - 0.075)
			var z := t * (d * 0.5 - 0.075)
			k.bevelled("beam", Vector3(0.062, 0.15, 0.062), Vector3(x, h - 0.105, z), col.darkened(0.08), Basis.IDENTITY, 0.008)
			k.turned("beam", Vector3(x, 0.0, z), [[0.0, 0.0], [0.022, 0.0], [0.026, 0.03], [0.019, 0.07], [0.021, 0.12], [0.031, h - 0.32], [0.031, h - 0.26], [0.024, h - 0.24], [0.034, h - 0.215], [0.026, h - 0.19], [0.03, h - 0.18]], col.darkened(0.08), 10)
	k.xf = Transform3D.IDENTITY

## A stick-backed kitchen chair.
static func chair(k: MeshKit, where: Transform3D, col: Color) -> void:
	k.xf = where
	k.cushion("beam", Vector3(0.42, 0.045, 0.40), Vector3(0.0, 0.44, 0.0), col, Basis.IDENTITY, 0.28, 20, 6)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			k.rod("beam", Vector3(sx * 0.19, 0.0, sz * 0.18), Vector3(sx * 0.14, 0.43, sz * 0.13), 0.013, col.darkened(0.08), 8, 0.019)
		k.rod("beam", Vector3(sx * 0.17, 0.17, -0.16), Vector3(sx * 0.17, 0.17, 0.16), 0.010, col.darkened(0.12), 6)
		k.rod("beam", Vector3(sx * 0.16, 0.45, 0.155), Vector3(sx * 0.19, 0.90, 0.235), 0.015, col.darkened(0.05), 8, 0.012)
	k.rod("beam", Vector3(-0.17, 0.2, 0.0), Vector3(0.17, 0.2, 0.0), 0.010, col.darkened(0.12), 6)
	for i in 5:
		var x := -0.105 + 0.0525 * float(i)
		k.rod("beam", Vector3(x, 0.45, 0.17 + 0.012 * (1.0 - absf(x) * 8.0)), Vector3(x * 1.12, 0.88, 0.25 + 0.012 * (1.0 - absf(x) * 8.0)), 0.007, col.darkened(0.1 * _h(i, 31)), 6)
	var prev := Vector3(-0.215, 0.885, 0.232)
	for i in range(1, 7):
		var u := float(i) / 6.0
		var p := Vector3(-0.215 + 0.43 * u, 0.885 + 0.03 * sin(PI * u), 0.232 + 0.03 * sin(PI * u))
		k.timber("beam", prev, p, 0.075, 0.018, col, Vector3.BACK, 0.004)
		prev = p
	k.xf = Transform3D.IDENTITY

## An oil lamp: brass font, a clear chimney over the flame ("lamp").
static func oil_lamp(k: MeshKit, where: Transform3D) -> void:
	k.xf = where
	k.turned("brass", Vector3.ZERO, [[0.0, 0.0], [0.07, 0.0], [0.075, 0.012], [0.035, 0.03], [0.02, 0.05], [0.022, 0.075], [0.055, 0.092], [0.066, 0.12], [0.055, 0.145], [0.028, 0.155], [0.028, 0.18], [0.034, 0.185], [0.034, 0.195], [0.0, 0.195]], BRASS, 18)
	k.rod("brass", Vector3(0.025, 0.17, 0.0), Vector3(0.055, 0.17, 0.0), 0.003, BRASS, 5)
	k.cyl("brass", 0.012, 0.012, 0.004, Vector3(0.057, 0.17, 0.0), BRASS, 10, Basis(Vector3.BACK, PI * 0.5))
	k.turned("lamp", Vector3(0.0, 0.195, 0.0), [[0.028, 0.0], [0.043, 0.045], [0.038, 0.085], [0.027, 0.12], [0.024, 0.2]], Color.WHITE, 16)
	k.xf = Transform3D.IDENTITY

static func mug(k: MeshKit, where: Transform3D, col: Color, tea: bool = true) -> void:
	k.xf = where
	k.turned("paint", Vector3.ZERO, [[0.0, 0.0], [0.035, 0.0], [0.039, 0.006], [0.039, 0.08], [0.036, 0.08], [0.035, 0.01], [0.0, 0.01]], col, 14)
	k.torus("paint", 0.0385, 0.0022, Vector3(0.0, 0.08, 0.0), BLUE, Basis.IDENTITY, 14, 4)
	k.torus("paint", 0.024, 0.0045, Vector3(0.045, 0.043, 0.0), col, Basis(Vector3.RIGHT, PI * 0.5), 12, 5)
	if tea:
		k.cyl("paint", 0.036, 0.036, 0.002, Vector3(0.0, 0.062, 0.0), Color(0.20, 0.10, 0.05), 14)
	k.xf = Transform3D.IDENTITY

## A plate, banded in blue. `where` may stand it on edge.
static func plate(k: MeshKit, where: Transform3D, r: float = 0.1) -> void:
	k.xf = where * Transform3D(Basis.from_scale(Vector3(r / 0.1, 1.0, r / 0.1)), Vector3.ZERO)
	k.turned("paint", Vector3.ZERO, [[0.0, 0.0], [0.055, 0.0], [0.062, 0.005], [0.1, 0.014], [0.1, 0.017], [0.06, 0.009], [0.0, 0.007]], ENAMEL, 20)
	k.turned("paint", Vector3(0.0, 0.0008, 0.0), [[0.094, 0.0157], [0.082, 0.0131]], BLUE, 20)
	k.xf = Transform3D.IDENTITY

## The log, open at today, a pencil in the fold.
static func logbook(k: MeshKit, where: Transform3D) -> void:
	k.xf = where
	var paper := Color(0.84, 0.79, 0.66)
	k.bevelled("cloth", Vector3(0.42, 0.012, 0.29), Vector3(0.0, 0.006, 0.0), Color(0.18, 0.11, 0.09), Basis.IDENTITY, 0.004)
	for s: float in [-1.0, 1.0]:
		var rows: Array[PackedVector3Array] = []
		var cols: Array[PackedColorArray] = []
		for r in 2:
			var row := PackedVector3Array()
			var tint := PackedColorArray()
			for i in 9:
				var u := float(i) / 8.0 if s > 0.0 else 1.0 - float(i) / 8.0
				row.append(Vector3(s * (0.004 + 0.192 * u), 0.013 + 0.022 * pow(sin(PI * minf(u * 1.35 + 0.05, 1.0)), 0.8) * (1.0 - 0.6 * u), 0.135 - 0.27 * float(r)))
				tint.append(paper.darkened(0.22 * pow(1.0 - u, 3.0)))
			rows.append(row)
			cols.append(tint)
		k.skin("cloth", rows, cols)
		k.box("cloth", Vector3(0.19, 0.012, 0.268), Vector3(s * 0.1, 0.012, 0.0), paper.darkened(0.12))
		for i in (13 if s < 0.0 else 8):
			var l := 0.12 + 0.045 * _h(i, 3 if s < 0.0 else 4)
			k.box("cloth", Vector3(l, 0.0006, 0.0022), Vector3(s * 0.1 + (l - 0.165) * 0.5, 0.0288, 0.112 - 0.017 * float(i)), Color(0.20, 0.20, 0.26), Basis(Vector3.BACK, -s * 0.055))
	k.rod("paint", Vector3(0.05, 0.034, -0.03), Vector3(0.17, 0.031, -0.075), 0.0038, Color(0.66, 0.26, 0.16), 6)
	k.xf = Transform3D.IDENTITY

## A loaf on its board, the heel cut from it, and the knife.
static func loaf(k: MeshKit, where: Transform3D) -> void:
	k.xf = where
	k.bevelled("beam", Vector3(0.32, 0.02, 0.2), Vector3(0.0, 0.01, 0.0), PINE, Basis.IDENTITY, 0.006)
	k.cushion("cloth", Vector3(0.19, 0.12, 0.12), Vector3(-0.045, 0.075, 0.0), Color(0.52, 0.31, 0.14), Basis.IDENTITY, 0.55, 14, 7)
	k.cyl("cloth", 0.05, 0.05, 0.012, Vector3(0.075, 0.028, 0.02), Color(0.80, 0.68, 0.48), 14, Basis(Vector3.UP, 0.3))
	k.timber("wire", Vector3(0.05, 0.024, -0.075), Vector3(0.2, 0.024, -0.055), 0.022, 0.003, STEEL, Vector3.UP, 0.0)
	k.timber("beam", Vector3(-0.04, 0.026, -0.086), Vector3(0.055, 0.026, -0.074), 0.02, 0.014, OAK.darkened(0.4), Vector3.UP, 0.004)
	k.xf = Transform3D.IDENTITY

# ---- the bed ----

const PATCHES := [Color(0.42, 0.16, 0.14), Color(0.20, 0.27, 0.36), Color(0.62, 0.56, 0.44), Color(0.27, 0.32, 0.24), Color(0.52, 0.38, 0.20), Color(0.34, 0.21, 0.27), Color(0.55, 0.53, 0.50)]

## A box bed `l` long (X) and `d` deep: a panelled front, a tester with a curtain drawn
## back to its foot, a striped mattress, a patchwork quilt, a pillow at its +X end.
static func box_bed(k: MeshKit, up: MeshKit, where: Transform3D, l: float, d: float, high: float, col: Color, cloth: Color) -> void:
	k.xf = where
	up.xf = where
	var hl := l * 0.5
	var hd := d * 0.5
	k.bevelled("beam", Vector3(l, 0.40, 0.03), Vector3(0.0, 0.22, -hd + 0.02), col, Basis.IDENTITY, 0.006)
	k.bevelled("beam", Vector3(l, 0.05, 0.06), Vector3(0.0, 0.435, -hd + 0.02), col.lightened(0.06), Basis.IDENTITY, 0.014)
	k.bevelled("beam", Vector3(l, 0.07, 0.045), Vector3(0.0, 0.035, -hd + 0.015), col.darkened(0.15), Basis.IDENTITY, 0.008)
	for i in 3:
		var x := (float(i) - 1.0) * (l - 0.2) / 3.0
		k.bevelled("beam", Vector3((l - 0.2) / 3.0 - 0.09, 0.24, 0.018), Vector3(x, 0.235, -hd), col.lightened(0.04), Basis.IDENTITY, 0.012)
	for s: float in [-1.0, 1.0]:
		k.bevelled("beam", Vector3(0.035, 0.68, d), Vector3(s * (hl - 0.018), 0.34, 0.0), col.darkened(0.06), Basis.IDENTITY, 0.008)
		k.bevelled("beam", Vector3(0.075, 0.7, 0.075), Vector3(s * (hl - 0.037), 0.35, -hd + 0.03), col, Basis.IDENTITY, 0.012)
		up.bevelled("beam", Vector3(0.062, high - 0.7, 0.062), Vector3(s * (hl - 0.037), (high + 0.7) * 0.5, -hd + 0.03), col, Basis.IDENTITY, 0.012)
	up.bevelled("beam", Vector3(l + 0.04, 0.12, 0.05), Vector3(0.0, high - 0.02, -hd + 0.03), col, Basis.IDENTITY, 0.012)
	up.bevelled("beam", Vector3(l + 0.1, 0.035, 0.1), Vector3(0.0, high + 0.055, -hd + 0.03), col.lightened(0.06), Basis.IDENTITY, 0.012)
	for i in 6:
		up.bevelled("beam", Vector3(l / 6.0 - 0.004, 0.02, d - 0.06), Vector3(-hl + l * (float(i) + 0.5) / 6.0, high + 0.03, 0.03), col.darkened(0.1 + 0.1 * _h(i, 8)), Basis.IDENTITY, 0.004)
	# The mattress and the sheet turned back over the quilt.
	k.cushion("cloth", Vector3(l - 0.09, 0.19, d - 0.08), Vector3(0.0, 0.455, 0.01), Color(0.62, 0.60, 0.54), Basis.IDENTITY, 0.18, 24, 6)
	for i in 2:
		k.cushion("cloth", Vector3(0.36, 0.14, 0.62), Vector3(hl - 0.27 - 0.03 * float(i), 0.59 + 0.075 * float(i), 0.02 + 0.03 * float(i)), Color(0.80, 0.77, 0.69).darkened(0.08 * float(i)), Basis(Vector3.BACK, -0.10 - 0.18 * float(i)) * Basis(Vector3.UP, 0.06 * float(i)), 0.42, 18, 7)
	_quilt(k, -hl + 0.05, hl - 0.52, hd)
	var fold: Array[PackedVector3Array] = []
	var tint: Array[PackedColorArray] = []
	for r in 4:
		var row := PackedVector3Array()
		var cs := PackedColorArray()
		for i in 15:
			var z := lerpf(hd - 0.05, -hd + 0.0, float(i) / 14.0)
			var y := 0.578 + 0.006 * sin(z * 14.0)
			if i > 12:
				y -= 0.035 * float(i - 12)
			row.append(Vector3(hl - 0.60 + [0.0, 0.03, 0.12, 0.16][r], y + [0.0, 0.018, 0.014, -0.012][r], z))
			cs.append(Color(0.82, 0.80, 0.73).darkened(0.05 * float(r % 2)))
		fold.append(row)
		tint.append(cs)
	fold.reverse()
	tint.reverse()
	k.skin("cloth", fold, tint)
	# The curtain, drawn to the foot and tied.
	curtain(up, Vector3(-hl + 0.42, high - 0.08, -hd - 0.02), Vector3(-hl + 0.06, high - 0.08, -hd - 0.02), high - 0.62, 0.5, cloth, 5)
	up.torus("cloth", 0.06, 0.012, Vector3(-hl + 0.33, 0.62 + (high - 0.7) * 0.34, -hd - 0.02), cloth.lightened(0.15), Basis.IDENTITY.scaled(Vector3(1.5, 1.0, 0.7)), 14, 5)
	k.xf = Transform3D.IDENTITY
	up.xf = Transform3D.IDENTITY

# Patches sewn together, each puffed up a little between its seams, over the bed from
# `x0` to `x1` and down its front.
static func _quilt(k: MeshKit, x0: float, x1: float, hd: float) -> void:
	var nx := 8
	var nz := 7
	var path := func(v: float) -> Vector2:
		# (z, y): up from the hanging hem, over the bed's edge and back to the wall.
		if v < 0.2:
			return Vector2(-hd - 0.028, lerpf(0.33, 0.52, v / 0.2))
		if v < 0.3:
			var a := (v - 0.2) / 0.1 * PI * 0.5
			return Vector2(-hd - 0.028 + 0.05 * (1.0 - cos(a)), 0.52 + 0.045 * sin(a))
		return Vector2(lerpf(-hd + 0.022, hd - 0.05, (v - 0.3) / 0.7), 0.567)
	for i in nx:
		for j in nz:
			var col: Color = PATCHES[int(_h(i * 5 + 1, j * 3 + 2) * 6.99)]
			var rows: Array[PackedVector3Array] = []
			var cols: Array[PackedColorArray] = []
			for b in 5:
				var row := PackedVector3Array()
				var tint := PackedColorArray()
				for a in 5:
					var u := (float(i) + float(a) / 4.0) / float(nx)
					var v := (float(j) + float(b) / 4.0) / float(nz)
					var p: Vector2 = path.call(v)
					var q: Vector2 = path.call(minf(v + 0.01, 1.0))
					var out := Vector2(-(q.y - p.y), q.x - p.x).normalized()
					var puff := sin(PI * float(a) / 4.0) * sin(PI * float(b) / 4.0)
					var x := lerpf(x1, x0, u)
					var lie := 0.013 * sin(x * 7.0 + v * 9.0) * sin(x * 3.1 - v * 5.0) * smoothstep(0.25, 0.45, v)
					var hang := 0.014 * sin(x * 21.0) * (1.0 - smoothstep(0.0, 0.26, v))
					p += out * (puff * 0.011 + lie + hang)
					row.append(Vector3(x, p.y, p.x))
					tint.append(col.darkened(0.22 * (1.0 - puff)))
				rows.append(row)
				cols.append(tint)
			k.skin("cloth", rows, cols)

# ---- the dresser ----

## A dresser `w` wide: drawers and doors below, racks of plates and mugs above.
static func dresser(k: MeshKit, up: MeshKit, where: Transform3D, w: float, col: Color) -> void:
	k.xf = where
	up.xf = where
	k.box("beam", Vector3(w - 0.08, 0.08, 0.34), Vector3(0.0, 0.04, 0.02), col.darkened(0.5))
	k.bevelled("beam", Vector3(w - 0.02, 0.76, 0.36), Vector3(0.0, 0.45, 0.015), col.darkened(0.1), Basis.IDENTITY, 0.008)
	var hw := (w - 0.02) * 0.25
	for s: float in [-1.0, 1.0]:
		k.bevelled("beam", Vector3(hw * 2.0 - 0.05, 0.13, 0.022), Vector3(s * hw, 0.735, -0.172), col.lightened(0.05), Basis.IDENTITY, 0.008)
		k.ball("brass", Vector3(0.015, 0.015, 0.018), Vector3(s * hw, 0.735, -0.197), BRASS, 8, 5)
		k.bevelled("beam", Vector3(hw * 2.0 - 0.05, 0.50, 0.018), Vector3(s * hw, 0.38, -0.171), col, Basis.IDENTITY, 0.006)
		k.bevelled("beam", Vector3(hw * 2.0 - 0.17, 0.37, 0.016), Vector3(s * hw, 0.38, -0.183), col.lightened(0.05), Basis.IDENTITY, 0.012)
		k.ball("brass", Vector3(0.013, 0.013, 0.016), Vector3(s * 0.045, 0.40, -0.197), BRASS, 8, 5)
	k.bevelled("beam", Vector3(w + 0.03, 0.035, 0.42), Vector3(0.0, 0.848, -0.005), col.lightened(0.1), Basis.IDENTITY, 0.01)
	# The rack.
	var top := 1.72
	for s: float in [-1.0, 1.0]:
		up.bevelled("beam", Vector3(0.028, top - 0.86, 0.17), Vector3(s * (w * 0.5 - 0.02), (top + 0.86) * 0.5, 0.115), col, Basis.IDENTITY, 0.006)
	for i in 7:
		up.bevelled("beam", Vector3((w - 0.06) / 7.0 - 0.002, top - 0.86, 0.012), Vector3(-(w - 0.06) * 0.5 + (w - 0.06) * (float(i) + 0.5) / 7.0, (top + 0.86) * 0.5, 0.194), Color(0.36, 0.43, 0.41).darkened(0.08 * _h(i, 13)), Basis.IDENTITY, 0.003)
	for y: float in [1.12, 1.43]:
		up.bevelled("beam", Vector3(w - 0.05, 0.02, 0.17), Vector3(0.0, y, 0.115), col.lightened(0.04), Basis.IDENTITY, 0.005)
		up.rod("beam", Vector3(-w * 0.5 + 0.03, y + 0.07, 0.05), Vector3(w * 0.5 - 0.03, y + 0.07, 0.05), 0.006, col.lightened(0.08), 6)
	up.bevelled("beam", Vector3(w + 0.05, 0.05, 0.23), Vector3(0.0, top + 0.01, 0.09), col.lightened(0.08), Basis.IDENTITY, 0.016)
	k.xf = Transform3D.IDENTITY
	up.xf = Transform3D.IDENTITY
	for row in 2:
		for i in 4:
			var x := -w * 0.5 + 0.13 + (w - 0.26) * float(i) / 3.0
			plate(up, where * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5 + 0.2), Vector3(x, 1.232 + 0.31 * float(row), 0.128)), 0.098 - 0.012 * float(row))
	for i in 5:
		var x := -w * 0.5 + 0.12 + (w - 0.24) * float(i) / 4.0
		mug(up, where * Transform3D(Basis(Vector3.UP, 0.5) * Basis(Vector3.BACK, 1.45), Vector3(x, 1.065, 0.07)), ENAMEL if i % 2 == 0 else Color(0.45, 0.55, 0.60), false)

## The wireless: a walnut case, cloth over its speaker, a dial with a light in it ("dial").
static func wireless(k: MeshKit, where: Transform3D) -> void:
	k.xf = where
	k.cushion("beam", Vector3(0.36, 0.25, 0.17), Vector3(0.0, 0.13, 0.0), Color(0.36, 0.22, 0.13), Basis.IDENTITY, 0.16, 20, 8)
	k.bevelled("beam", Vector3(0.32, 0.018, 0.15), Vector3(0.0, 0.009, 0.0), OAK.darkened(0.4), Basis.IDENTITY, 0.004)
	k.bevelled("sack", Vector3(0.15, 0.17, 0.012), Vector3(-0.075, 0.135, -0.082), Color(0.66, 0.56, 0.38), Basis.IDENTITY, 0.004)
	for i in 4:
		k.bevelled("beam", Vector3(0.15, 0.008, 0.01), Vector3(-0.075, 0.08 + 0.037 * float(i), -0.09), Color(0.30, 0.18, 0.11), Basis.IDENTITY, 0.002)
	k.bevelled("brass", Vector3(0.135, 0.075, 0.01), Vector3(0.09, 0.172, -0.082), BRASS.darkened(0.1), Basis.IDENTITY, 0.004)
	k.box("dial", Vector3(0.118, 0.056, 0.004), Vector3(0.09, 0.172, -0.0885))
	k.box("paint", Vector3(0.0025, 0.05, 0.002), Vector3(0.072, 0.172, -0.0915), Color(0.6, 0.1, 0.08))
	for x: float in [0.045, 0.09, 0.135]:
		k.cyl("paint", 0.014, 0.011, 0.02, Vector3(x, 0.085, -0.092), Color(0.12, 0.08, 0.06), 12, Basis(Vector3.RIGHT, -PI * 0.5))
	k.xf = Transform3D.IDENTITY

## A jug of sea pinks.
static func jug(k: MeshKit, where: Transform3D, col: Color) -> void:
	k.xf = where
	k.turned("paint", Vector3.ZERO, [[0.0, 0.0], [0.045, 0.0], [0.06, 0.03], [0.062, 0.07], [0.042, 0.12], [0.04, 0.15], [0.048, 0.17], [0.044, 0.17], [0.036, 0.15], [0.0, 0.14]], col, 16)
	k.torus("paint", 0.042, 0.006, Vector3(0.06, 0.105, 0.0), col, Basis(Vector3.RIGHT, PI * 0.5), 12, 5)
	for i in 9:
		var a := TAU * _h(i, 41)
		var lean := 0.02 + 0.06 * _h(i, 42)
		var head := Vector3(cos(a) * lean, 0.25 + 0.06 * _h(i, 43), sin(a) * lean)
		k.rod("paint", Vector3(cos(a) * 0.015, 0.14, sin(a) * 0.015), head, 0.0018, Color(0.25, 0.36, 0.18), 4)
		k.ball("cloth", Vector3(0.016, 0.012, 0.016), head, Color(0.80, 0.45, 0.58).darkened(0.25 * _h(i, 44)), 7, 4)
	k.xf = Transform3D.IDENTITY

# ---- the mantelpiece ----

## A mantel shelf `w` wide on two brackets, and what a mantelpiece has: a clock, a pair of
## candlesticks, a caddy, and a china dog at each end.
static func mantel(up: MeshKit, where: Transform3D, w: float, col: Color) -> void:
	up.xf = where
	up.bevelled("beam", Vector3(w, 0.045, 0.24), Vector3(0.0, -0.022, -0.02), col, Basis.IDENTITY, 0.012)
	up.bevelled("beam", Vector3(w - 0.08, 0.03, 0.19), Vector3(0.0, -0.058, 0.0), col.darkened(0.15), Basis.IDENTITY, 0.01)
	for s: float in [-1.0, 1.0]:
		var c := s * (w * 0.5 - 0.13)
		# A wally dug, sitting, looking in at the room.
		var china := Color(0.86, 0.85, 0.80)
		up.ball("paint", Vector3(0.036, 0.055, 0.032), Vector3(c, 0.055, 0.0), china, 12, 7)
		up.ball("paint", Vector3(0.028, 0.028, 0.026), Vector3(c - s * 0.006, 0.122, -0.012), china, 10, 6)
		up.ball("paint", Vector3(0.012, 0.011, 0.014), Vector3(c - s * 0.012, 0.115, -0.036), china.darkened(0.04), 8, 5)
		for e: float in [-1.0, 1.0]:
			up.ball("paint", Vector3(0.010, 0.022, 0.014), Vector3(c - s * 0.006 + e * 0.027, 0.115, -0.008), Color(0.50, 0.24, 0.12), 8, 5)
			up.ball("paint", Vector3(0.014, 0.022, 0.014), Vector3(c + e * 0.018, 0.022, -0.026), china, 8, 5)
			up.ball("paint", Vector3(0.0035, 0.0035, 0.0035), Vector3(c - s * 0.010 + e * 0.011, 0.128, -0.036), Color(0.05, 0.04, 0.04), 6, 4)
		up.torus("brass", 0.024, 0.0025, Vector3(c - s * 0.003, 0.097, -0.006), BRASS, Basis(Vector3.RIGHT, 0.2), 12, 4)
		# A candle in a brass stick.
		var d := s * (w * 0.5 - 0.33)
		up.turned("brass", Vector3(d, 0.0, 0.0), [[0.0, 0.0], [0.036, 0.0], [0.038, 0.008], [0.014, 0.018], [0.009, 0.05], [0.014, 0.07], [0.009, 0.09], [0.018, 0.105], [0.0, 0.106]], BRASS, 12)
		up.cyl("paint", 0.010, 0.010, 0.07 + 0.03 * s, Vector3(d, 0.14 + 0.015 * s, 0.0), Color(0.88, 0.85, 0.74), 8)
	up.bevelled("paint", Vector3(0.09, 0.11, 0.07), Vector3(0.115, 0.055, 0.005), Color(0.42, 0.13, 0.11), Basis(Vector3.UP, 0.25), 0.008)
	up.bevelled("paint", Vector3(0.094, 0.02, 0.074), Vector3(0.115, 0.118, 0.005), BRASS.darkened(0.2), Basis(Vector3.UP, 0.25), 0.006)
	# The clock: ten past four, as it's always been.
	var case := OAK.darkened(0.25)
	up.bevelled("beam", Vector3(0.20, 0.03, 0.10), Vector3(-0.06, 0.015, 0.0), case, Basis.IDENTITY, 0.006)
	up.cyl("beam", 0.085, 0.085, 0.085, Vector3(-0.06, 0.115, 0.0), case, 22, Basis(Vector3.RIGHT, PI * 0.5))
	up.bevelled("beam", Vector3(0.17, 0.085, 0.085), Vector3(-0.06, 0.07, 0.0), case, Basis.IDENTITY, 0.004)
	up.cyl("paint", 0.066, 0.066, 0.004, Vector3(-0.06, 0.115, -0.044), Color(0.86, 0.83, 0.72), 22, Basis(Vector3.RIGHT, PI * 0.5))
	up.torus("brass", 0.068, 0.005, Vector3(-0.06, 0.115, -0.045), BRASS, Basis(Vector3.RIGHT, PI * 0.5), 22, 5)
	for i in 12:
		var a := TAU * float(i) / 12.0
		up.box("paint", Vector3(0.0035, 0.012 if i % 3 == 0 else 0.007, 0.001), Vector3(-0.06 + sin(a) * 0.054, 0.115 + cos(a) * 0.054, -0.0468), Color(0.1, 0.09, 0.08), Basis(Vector3.BACK, -a))
	for hand: Array in [[2.18, 0.030, 0.005], [1.05, 0.046, 0.003]]:
		var dir := Vector3(sin(hand[0]), cos(hand[0]), 0.0)
		up.rod("paint", Vector3(-0.06, 0.115, -0.0475), Vector3(-0.06, 0.115, -0.0475) - Vector3(dir.x, -dir.y, 0.0) * float(hand[1]), float(hand[2]) * 0.5, Color(0.08, 0.07, 0.07), 5)
	up.xf = Transform3D.IDENTITY

## Something in a frame on the wall, `w` by `h`: a chart of the rock, or a photograph.
static func picture(up: MeshKit, where: Transform3D, w: float, h: float, chart: bool) -> void:
	up.xf = where * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -0.012))
	var wood := OAK.darkened(0.3)
	for s: float in [-1.0, 1.0]:
		up.bevelled("beam", Vector3(0.028, h + 0.056, 0.022), Vector3(s * (w * 0.5 + 0.014), 0.0, -0.011), wood, Basis.IDENTITY, 0.006)
		up.bevelled("beam", Vector3(w, 0.028, 0.022), Vector3(0.0, s * (h * 0.5 + 0.014), -0.011), wood, Basis.IDENTITY, 0.006)
	if chart:
		up.box("paint", Vector3(w, h, 0.006), Vector3(0.0, 0.0, -0.004), Color(0.70, 0.72, 0.64))
		for e: Array in [[Vector2(-0.05, 0.02), 0.075, Color(0.78, 0.70, 0.50)], [Vector2(0.10, -0.01), 0.06, Color(0.78, 0.70, 0.50)], [Vector2(0.06, 0.10), 0.024, Color(0.78, 0.70, 0.50)]]:
			var c: Vector2 = e[0]
			for ring in 3:
				var r: float = float(e[1]) + 0.016 * float(2 - ring)
				var last := Vector3.ZERO
				for i in 25:
					var a := TAU * float(i) / 24.0
					var rr := r * (1.0 + 0.14 * sin(a * 3.0 + c.x * 40.0) + 0.07 * sin(a * 7.0 + float(ring)))
					var p := Vector3(c.x + cos(a) * rr, c.y + sin(a) * rr * 0.8, -0.0078 - 0.0004 * float(ring))
					if i > 0:
						if ring == 2:
							up.tri("paint", Vector3(c.x, c.y, p.z), p, last, e[2])
						else:
							up.timber("paint", last, p, 0.0016, 0.0004, Color(0.36, 0.46, 0.50), Vector3.BACK, 0.0)
					last = p
		for i in 4:
			up.box("paint", Vector3(w - 0.03, 0.0012, 0.0006), Vector3(0.0, -h * 0.5 + h * (float(i) + 0.5) / 4.0, -0.0074), Color(0.55, 0.58, 0.54))
			up.box("paint", Vector3(0.0012, h - 0.03, 0.0006), Vector3(-w * 0.5 + w * (float(i) + 0.5) / 4.0, 0.0, -0.0074), Color(0.55, 0.58, 0.54))
	else:
		up.box("paint", Vector3(w, h, 0.006), Vector3(0.0, 0.0, -0.004), Color(0.80, 0.77, 0.68))
		up.box("paint", Vector3(w - 0.05, h - 0.06, 0.004), Vector3(0.0, 0.0, -0.0065), Color(0.42, 0.38, 0.32))
		up.box("paint", Vector3(w - 0.05, (h - 0.06) * 0.38, 0.004), Vector3(0.0, -(h - 0.06) * 0.31, -0.0072), Color(0.24, 0.21, 0.18))
		# Three keepers in a row, squinting at the sun.
		for i in 3:
			var x := (float(i) - 1.0) * w * 0.2
			up.box("paint", Vector3(w * 0.12, h * 0.34, 0.002), Vector3(x, -h * 0.13, -0.0098), Color(0.13, 0.11, 0.10))
			up.cyl("paint", w * 0.042, w * 0.042, 0.002, Vector3(x, h * 0.085 + h * 0.02 * float(i % 2), -0.0098), Color(0.66, 0.58, 0.48), 10, Basis(Vector3.RIGHT, PI * 0.5))
			up.box("paint", Vector3(w * 0.1, h * 0.03, 0.002), Vector3(x, h * 0.115 + h * 0.02 * float(i % 2), -0.0102), Color(0.11, 0.09, 0.09))
	up.xf = Transform3D.IDENTITY

# ---- clothes ----

## An oilskin (or a jersey) hanging from a peg at the origin against the wall behind it.
static func coat(up: MeshKit, where: Transform3D, col: Color, long: float, hat: Color = Color.TRANSPARENT) -> void:
	up.xf = where
	up.rod("beam", Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.02, -0.09), 0.011, PINE, 7)
	up.ball("beam", Vector3(0.017, 0.017, 0.017), Vector3(0.0, 0.021, -0.092), PINE, 8, 5)
	# [down, half its width, half its depth, how deep its folds are]
	var shape := [[0.02, 0.028, 0.026, 0.0], [0.055, 0.075, 0.042, 0.04], [0.11, 0.135, 0.055, 0.10], [0.2, 0.165, 0.062, 0.14], [0.45, 0.178, 0.07, 0.20], [0.75, 0.195, 0.078, 0.26], [1.0, 0.212, 0.085, 0.30]]
	var rows: Array[PackedVector3Array] = []
	var cols: Array[PackedColorArray] = []
	for r in range(shape.size() - 1, -1, -1):
		var s: Array = shape[r]
		var row := PackedVector3Array()
		var tint := PackedColorArray()
		for i in 30:
			var a := -TAU * float(i) / 30.0
			var wave := cos(a * 7.0 + 0.6) * float(s[3])
			var p := Vector3(cos(a) * float(s[1]) * (1.0 + wave * 0.35), -float(s[0]) * long, sin(a) * float(s[2]) * (1.0 + wave) - 0.075)
			p.z = minf(p.z, -0.004)
			row.append(p)
			tint.append(col.darkened(clampf(0.16 - wave * 0.9, 0.0, 0.42)))
		rows.append(row)
		cols.append(tint)
	up.skin("oilskin", rows, cols, true)
	# Its sleeves, hanging slack, and the placket with its buttons.
	for s: float in [-1.0, 1.0]:
		var line := [[Vector3(s * 0.115, -0.085 * long, -0.075), 0.052], [Vector3(s * 0.175, -0.2 * long, -0.08), 0.054], [Vector3(s * 0.205, -0.42 * long, -0.088), 0.046], [Vector3(s * 0.2, -0.62 * long, -0.10), 0.043], [Vector3(s * 0.195, -0.70 * long, -0.105), 0.045]]
		var arm: Array[PackedVector3Array] = []
		var shade: Array[PackedColorArray] = []
		for r in range(line.size() - 1, -1, -1):
			var row := PackedVector3Array()
			var tint := PackedColorArray()
			for i in 12:
				var a := -TAU * float(i) / 12.0
				var rr: float = float(line[r][1]) * (1.0 + 0.10 * cos(a * 3.0 + float(r) * 1.4))
				row.append((line[r][0] as Vector3) + Vector3(cos(a) * rr * 0.8, 0.0, sin(a) * rr))
				tint.append(col.darkened(0.10 + 0.12 * cos(a * 3.0 + float(r) * 1.4 + PI)))
			arm.append(row)
			shade.append(tint)
		up.skin("oilskin", arm, shade, true)
	for i in 4:
		up.cyl("brass", 0.008, 0.008, 0.005, Vector3(0.012, -(0.2 + 0.16 * float(i)) * long, -0.158 - 0.006 * float(i)), BRASS.darkened(0.2), 8, Basis(Vector3.RIGHT, PI * 0.5))
	if hat.a > 0.0:
		up.turned("oilskin", Vector3(0.0, 0.0, -0.10), [[0.17, -0.035], [0.105, 0.0], [0.10, 0.04], [0.075, 0.085], [0.0, 0.105]], hat, 18, Basis(Vector3.RIGHT, 0.35))
	up.xf = Transform3D.IDENTITY

## A pair of sea boots, one of them leaning.
static func boots(k: MeshKit, where: Transform3D, col: Color) -> void:
	for s: float in [-1.0, 1.0]:
		k.xf = where * Transform3D(Basis(Vector3.UP, s * 0.16), Vector3(s * 0.075, 0.0, 0.0))
		k.turned("oilskin", Vector3(0.0, 0.03, 0.0), [[0.045, 0.0], [0.05, 0.05], [0.046, 0.12], [0.056, 0.26], [0.059, 0.31], [0.062, 0.31], [0.062, 0.325], [0.055, 0.325], [0.05, 0.2], [0.0, 0.18]], col, 14, Basis(Vector3.RIGHT, 0.03) if s < 0.0 else Basis(Vector3(0.6, 0.0, 1.0).normalized(), 0.09))
		k.cushion("oilskin", Vector3(0.098, 0.10, 0.25), Vector3(0.0, 0.055, -0.065), col, Basis.IDENTITY, 0.7, 14, 7)
		k.cushion("paint", Vector3(0.104, 0.026, 0.265), Vector3(0.0, 0.014, -0.065), Color(0.30, 0.22, 0.15), Basis.IDENTITY, 0.5, 14, 4)
	k.xf = Transform3D.IDENTITY

## A plaited rag rug, `w` by `d`.
static func rug(k: MeshKit, where: Transform3D, w: float, d: float) -> void:
	k.xf = where
	var bands := 7
	for b in bands:
		var col: Color = PATCHES[(b * 3 + 1) % 7]
		var rows: Array[PackedVector3Array] = []
		var cols: Array[PackedColorArray] = []
		for r in 4:
			var u := (float(bands - b) - float(r) / 3.0) / float(bands)
			var row := PackedVector3Array()
			var tint := PackedColorArray()
			for i in 40:
				var a := -TAU * float(i) / 40.0
				var twist := 0.5 + 0.5 * sin(float(i) * PI * 0.5 + float(r))
				row.append(Vector3(signf(cos(a)) * pow(absf(cos(a)), 0.8) * w * 0.5 * u, 0.004 + 0.011 * sin(PI * float(r) / 3.0) + 0.003 * twist * sin(PI * float(r) / 3.0), sin(a) * d * 0.5 * u))
				tint.append(col.darkened(0.3 * twist))
			rows.append(row)
			cols.append(tint)
		k.skin("cloth", rows, cols, true)
	k.xf = Transform3D.IDENTITY

## Onions on their string, and a bunch of something drying, from a beam.
static func onions(up: MeshKit, from: Vector3, n: int) -> void:
	up.rod("rope", from, from - Vector3(0.0, 0.08 + 0.05 * float(n) * 0.5, 0.0), 0.006, CORD, 5)
	for i in n:
		var a := float(i) * 2.4
		var y := -0.10 - 0.032 * float(i)
		var r := 0.028 + 0.008 * _h(i, 51)
		var c := from + Vector3(cos(a) * 0.03, y, sin(a) * 0.03)
		var skin := Color(0.72, 0.46, 0.20).darkened(0.25 * _h(i, 52))
		up.ball("oilskin", Vector3(r, r * 0.88, r), c, skin, 12, 8)
		up.rod("cloth", c + Vector3(0.0, r * 0.7, 0.0), c + Vector3(-cos(a) * 0.02, r * 1.7, -sin(a) * 0.02), r * 0.3, skin.lightened(0.15), 6, 0.003)

static func herbs(up: MeshKit, from: Vector3, col: Color) -> void:
	up.rod("rope", from, from - Vector3(0.0, 0.07, 0.0), 0.004, CORD, 4)
	for i in 16:
		var a := TAU * _h(i, 61)
		var r := 0.055 * sqrt(_h(i, 62))
		var tip := from + Vector3(cos(a) * r, -0.24 - 0.09 * _h(i, 63), sin(a) * r)
		up.rod("paint", from - Vector3(0.0, 0.07, 0.0), tip, 0.0025, col.darkened(0.2), 4)
		up.ball("cloth", Vector3(0.012, 0.03, 0.012), tip, col.darkened(0.25 * _h(i, 64)), 5, 4)

# ---- the shed ----

## A joiner's bench `w` long: thick planks on braced legs, a shelf under, its vice at +X.
static func bench(k: MeshKit, where: Transform3D, w: float, d: float, h: float, col: Color) -> void:
	k.xf = where
	for i in 3:
		k.bevelled("beam", Vector3(w - 0.02 * _h(i, 71), 0.06, d / 3.0 - 0.004), Vector3(0.0, h - 0.03 - 0.002 * float(i % 2), -d * 0.5 + d * (float(i) + 0.5) / 3.0), col.darkened(0.16 * _h(i, 72)), Basis.IDENTITY, 0.012)
	k.bevelled("beam", Vector3(w - 0.12, 0.14, 0.035), Vector3(0.0, h - 0.13, -d * 0.5 + 0.045), col.darkened(0.12), Basis.IDENTITY, 0.008)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			k.bevelled("beam", Vector3(0.09, h - 0.06, 0.09), Vector3(sx * (w * 0.5 - 0.1), (h - 0.06) * 0.5, sz * (d * 0.5 - 0.075)), col.darkened(0.15), Basis.IDENTITY, 0.01)
		k.bevelled("beam", Vector3(0.05, 0.08, d - 0.12), Vector3(sx * (w * 0.5 - 0.1), 0.2, 0.0), col.darkened(0.2), Basis.IDENTITY, 0.008)
	for i in 3:
		k.bevelled("beam", Vector3(w - 0.12, 0.022, d / 3.0 - 0.02), Vector3(0.0, 0.25, -d * 0.5 + d * (float(i) + 0.5) / 3.0), col.darkened(0.2 + 0.12 * _h(i, 73)), Basis.IDENTITY, 0.005)
	# What planing leaves.
	for i in 14:
		k.torus("paint", 0.010 + 0.008 * _h(i, 74), 0.0016, Vector3((_h(i, 75) - 0.35) * w * 0.7, h + 0.004, (_h(i, 76) - 0.75) * d * 0.5), PINE.lightened(0.15), Basis(Vector3(_h(i, 77), 0.2, _h(i, 78)).normalized(), 1.4), 8, 3)
	k.xf = Transform3D.IDENTITY

static func vice(k: MeshKit, where: Transform3D) -> void:
	k.xf = where
	var c := Color(0.16, 0.22, 0.24)
	k.bevelled("iron", Vector3(0.15, 0.03, 0.15), Vector3(0.0, 0.015, 0.0), c, Basis.IDENTITY, 0.008)
	k.cyl("iron", 0.045, 0.035, 0.05, Vector3(0.0, 0.05, 0.0), c, 14)
	k.bevelled("iron", Vector3(0.12, 0.09, 0.065), Vector3(0.0, 0.12, 0.02), c, Basis.IDENTITY, 0.014)
	k.bevelled("iron", Vector3(0.12, 0.085, 0.05), Vector3(0.0, 0.122, -0.085), c, Basis.IDENTITY, 0.014)
	for z: float in [-0.056, -0.017]:
		k.bevelled("wire", Vector3(0.13, 0.026, 0.014), Vector3(0.0, 0.155, z), STEEL, Basis.IDENTITY, 0.003)
	k.bevelled("iron", Vector3(0.045, 0.045, 0.16), Vector3(0.0, 0.09, -0.04), c.darkened(0.2), Basis.IDENTITY, 0.006)
	k.rod("wire", Vector3(0.0, 0.09, -0.11), Vector3(0.0, 0.09, -0.17), 0.014, STEEL, 10)
	k.rod("wire", Vector3(-0.09, 0.075, -0.158), Vector3(0.07, 0.105, -0.158), 0.006, STEEL, 7)
	for e: Vector3 in [Vector3(-0.09, 0.075, -0.158), Vector3(0.07, 0.105, -0.158)]:
		k.ball("wire", Vector3(0.010, 0.010, 0.010), e, STEEL, 8, 5)
	k.xf = Transform3D.IDENTITY

## A tin with a lid, standing on the origin; with a label if `label` isn't clear.
static func tin(k: MeshKit, where: Transform3D, r: float, h: float, col: Color, label: Color = Color.TRANSPARENT, handle: bool = false) -> void:
	k.xf = where
	k.turned("tinware", Vector3.ZERO, [[0.0, 0.0], [r, 0.0], [r + 0.002, 0.004], [r, 0.008], [r, h - 0.01], [r + 0.003, h - 0.006], [r + 0.003, h], [r * 0.9, h], [r * 0.88, h - 0.005], [0.0, h - 0.005]], col, 18)
	if label.a > 0.0:
		k.turned("paint", Vector3.ZERO, [[r + 0.0008, h * 0.22], [r + 0.0008, h * 0.78]], label, 18)
	if handle:
		var prev := Vector3(-r - 0.002, h * 0.85, 0.0)
		for i in range(1, 8):
			var a := PI * (1.0 - float(i) / 7.0)
			var p := Vector3(cos(a) * (r + 0.002), h * 0.85 - sin(a) * r * 0.5, -sin(a) * r * 1.02)
			k.rod("wire", prev, p, 0.0018, STEEL, 4)
			prev = p
	k.xf = Transform3D.IDENTITY

## A tin of the old keeper's rat poison: yellow, a black band, a skull on it.
static func poison(k: MeshKit, where: Transform3D) -> void:
	tin(k, where, 0.055, 0.13, Color(0.70, 0.58, 0.16), Color(0.09, 0.08, 0.07))
	k.xf = where
	var bone := Color(0.86, 0.83, 0.72)
	k.ball("paint", Vector3(0.016, 0.015, 0.004), Vector3(0.0, 0.071, -0.0555), bone, 10, 6)
	k.bevelled("paint", Vector3(0.016, 0.011, 0.004), Vector3(0.0, 0.055, -0.056), bone, Basis.IDENTITY, 0.002)
	for s: float in [-1.0, 1.0]:
		k.ball("paint", Vector3(0.0042, 0.0045, 0.002), Vector3(s * 0.0065, 0.071, -0.0592), Color(0.05, 0.04, 0.04), 6, 4)
		k.timber("paint", Vector3(-0.022, 0.044 + s * 0.006, -0.0555), Vector3(0.022, 0.044 - s * 0.006, -0.0555), 0.005, 0.003, bone, Vector3.BACK, 0.0)
	k.xf = Transform3D.IDENTITY

## A jar of nails (or screws): glass over what's in it.
static func jar(k: MeshKit, where: Transform3D, fill: Color) -> void:
	k.xf = where
	k.turned("paint", Vector3.ZERO, [[0.0, 0.002], [0.032, 0.002], [0.034, 0.05], [0.02, 0.058], [0.0, 0.06]], fill, 12)
	k.turned("jarglass", Vector3.ZERO, [[0.0, 0.0], [0.036, 0.0], [0.038, 0.006], [0.038, 0.085], [0.028, 0.1]], Color(0.75, 0.82, 0.78, 0.30), 14)
	k.turned("tinware", Vector3.ZERO, [[0.031, 0.098], [0.031, 0.116], [0.0, 0.117]], Color(0.50, 0.42, 0.24), 14)
	k.xf = Transform3D.IDENTITY

## An oil can with a long spout.
static func oil_can(k: MeshKit, where: Transform3D, col: Color) -> void:
	k.xf = where
	k.turned("tinware", Vector3.ZERO, [[0.0, 0.0], [0.05, 0.0], [0.052, 0.006], [0.05, 0.045], [0.02, 0.085], [0.009, 0.095], [0.007, 0.13], [0.003, 0.215], [0.0, 0.215]], col, 14)
	k.torus("tinware", 0.026, 0.004, Vector3(0.052, 0.055, 0.0), col, Basis(Vector3.RIGHT, PI * 0.5), 12, 5)
	k.xf = Transform3D.IDENTITY

## A coil of rope, lying or (turned) hung up.
static func coil(k: MeshKit, where: Transform3D, r: float, col: Color, turns: int = 5) -> void:
	k.xf = where
	for i in turns:
		k.torus("rope", r - 0.007 * float(i % 3), 0.011, Vector3(0.004 * float(i % 2), 0.012 + 0.017 * float(i), 0.003 * float(i % 3)), col.darkened(0.12 * float(i % 2)), Basis.IDENTITY, 20, 6)
	k.xf = Transform3D.IDENTITY

## The board of tools over the bench, `w` by `h`: every one in its painted outline.
static func tool_board(up: MeshKit, where: Transform3D, w: float, h: float) -> void:
	up.xf = where
	var n := 6
	for i in n:
		up.bevelled("beam", Vector3(w, h / float(n) - 0.003, 0.018), Vector3(0.0, -h * 0.5 + h * (float(i) + 0.5) / float(n), -0.009), Color(0.33, 0.37, 0.34).darkened(0.12 * _h(i, 81)), Basis.IDENTITY, 0.003)
	var wood := Color(0.52, 0.37, 0.22)
	var z := -0.03
	# The saw.
	var hx := -w * 0.5 + 0.12
	up.poly("wire", PackedVector3Array([Vector3(hx + 0.06, 0.02, z), Vector3(hx + 0.52, 0.075, z), Vector3(hx + 0.52, 0.115, z), Vector3(hx + 0.06, 0.15, z)]), STEEL, Vector3.FORWARD)
	for i in 17:
		up.tri("wire", Vector3(hx + 0.08 + 0.026 * float(i), 0.0225 + 0.0031 * float(i), z), Vector3(hx + 0.106 + 0.026 * float(i), 0.0256 + 0.0031 * float(i), z), Vector3(hx + 0.093 + 0.026 * float(i), 0.012 + 0.0031 * float(i), z), STEEL.darkened(0.2))
	up.torus("beam", 0.042, 0.016, Vector3(hx + 0.03, 0.082, z), wood, Basis(Vector3.RIGHT, PI * 0.5).scaled(Vector3(0.8, 1.25, 1.0)), 14, 6)
	# Hammer, mallet, chisels, spanners, a brace.
	up.rod("beam", Vector3(0.06, -0.14, z), Vector3(0.06, 0.12, z), 0.012, wood, 8, 0.010)
	up.cyl("iron", 0.014, 0.014, 0.075, Vector3(0.05, 0.135, z), Color(0.2, 0.2, 0.21), 10, Basis(Vector3.BACK, PI * 0.5))
	up.timber("iron", Vector3(0.075, 0.137, z), Vector3(0.118, 0.115, z), 0.02, 0.008, Color(0.2, 0.2, 0.21), Vector3.BACK, 0.002)
	up.rod("beam", Vector3(0.2, -0.16, z), Vector3(0.2, 0.08, z), 0.012, wood.lightened(0.05), 8)
	up.bevelled("beam", Vector3(0.13, 0.075, 0.05), Vector3(0.2, 0.105, z - 0.01), wood.lightened(0.1), Basis.IDENTITY, 0.01)
	for i in 4:
		var x := 0.32 + 0.045 * float(i)
		up.rod("beam", Vector3(x, 0.03, z), Vector3(x, 0.13, z), 0.011, Color(0.62, 0.24, 0.13) if i % 2 == 0 else wood, 8, 0.013)
		up.bevelled("wire", Vector3(0.010 + 0.004 * float(i), 0.13, 0.004), Vector3(x, -0.035, z), STEEL, Basis.IDENTITY, 0.001)
	for i in 3:
		var x := -0.42 + 0.075 * float(i)
		var l := 0.16 - 0.03 * float(i)
		up.timber("wire", Vector3(x, -0.02, z), Vector3(x, -0.02 - l, z), 0.013, 0.006, STEEL.darkened(0.25), Vector3.BACK, 0.002)
		for e: float in [0.0, -l]:
			up.torus("wire", 0.013, 0.005, Vector3(x, -0.02 + e, z), STEEL.darkened(0.25), Basis(Vector3.RIGHT, PI * 0.5), 10, 5)
	var by := -0.11
	up.rod("wire", Vector3(-0.16, by + 0.07, z), Vector3(-0.12, by + 0.07, z), 0.005, STEEL, 6)
	up.rod("wire", Vector3(-0.12, by + 0.07, z), Vector3(-0.12, by + 0.015, z), 0.005, STEEL, 6)
	up.rod("beam", Vector3(-0.12, by + 0.015, z), Vector3(-0.05, by + 0.015, z), 0.012, wood, 8)
	up.rod("wire", Vector3(-0.05, by + 0.015, z), Vector3(-0.05, by + 0.07, z), 0.005, STEEL, 6)
	up.rod("wire", Vector3(-0.05, by + 0.07, z), Vector3(0.0, by + 0.07, z), 0.006, STEEL, 6)
	up.ball("beam", Vector3(0.018, 0.022, 0.022), Vector3(-0.17, by + 0.07, z), wood, 10, 6)
	up.xf = Transform3D.IDENTITY

## A shelf `w` long on two iron brackets, against the wall behind it.
static func shelf(k: MeshKit, where: Transform3D, w: float, d: float, col: Color) -> void:
	k.xf = where
	k.bevelled("beam", Vector3(w, 0.028, d), Vector3(0.0, -0.014, -d * 0.5), col, Basis.IDENTITY, 0.006)
	for s: float in [-1.0, 1.0]:
		var x := s * (w * 0.5 - 0.12)
		k.bevelled("iron", Vector3(0.022, 0.008, d - 0.04), Vector3(x, -0.032, -d * 0.5 + 0.015), BLACKED, Basis.IDENTITY, 0.001)
		k.bevelled("iron", Vector3(0.022, 0.16, 0.008), Vector3(x, -0.115, -0.005), BLACKED, Basis.IDENTITY, 0.001)
		k.timber("iron", Vector3(x, -0.17, -0.01), Vector3(x, -0.036, -d + 0.07), 0.012, 0.008, BLACKED, Vector3.RIGHT, 0.001)
	k.xf = Transform3D.IDENTITY

## The old keeper's box of cartridges, its lid off.
static func cartridges(k: MeshKit, where: Transform3D) -> void:
	k.xf = where
	var card := Color(0.52, 0.16, 0.12)
	for s: float in [-1.0, 1.0]:
		k.box("cloth", Vector3(0.13, 0.055, 0.003), Vector3(0.0, 0.028, s * 0.032), card)
		k.box("cloth", Vector3(0.003, 0.055, 0.064), Vector3(s * 0.064, 0.028, 0.0), card)
	k.box("cloth", Vector3(0.13, 0.003, 0.064), Vector3(0.0, 0.002, 0.0), card.darkened(0.3))
	for i in 5:
		for j in 2:
			if i == 4 and j == 1:
				continue
			var p := Vector3(-0.05 + 0.025 * float(i), 0.0, -0.013 + 0.026 * float(j))
			k.cyl("paint", 0.0105, 0.0105, 0.05, p + Vector3(0.0, 0.028, 0.0), Color(0.62, 0.13, 0.10), 9)
			k.cyl("brass", 0.0115, 0.0115, 0.012, p + Vector3(0.0, 0.056, 0.0), BRASS, 9)
	for p: Vector3 in [Vector3(0.11, 0.0105, -0.03), Vector3(0.135, 0.0105, 0.02)]:
		k.rod("paint", p, p + Vector3(0.045, 0.0, 0.02), 0.0105, Color(0.62, 0.13, 0.10), 9)
		k.rod("brass", p - Vector3(0.011, 0.0, 0.005), p, 0.0115, BRASS, 9)
	k.xf = Transform3D.IDENTITY

## Arrows in a jar on the bench, feathers up.
static func arrows(k: MeshKit, where: Transform3D, n: int) -> void:
	tin(k, where, 0.05, 0.14, Color(0.45, 0.46, 0.44))
	k.xf = where
	for i in n:
		var a := TAU * float(i) / float(n)
		var foot := Vector3(cos(a) * 0.015, 0.02, sin(a) * 0.015)
		var head := Vector3(cos(a) * 0.075, 0.70, sin(a) * 0.075)
		k.rod("beam", foot, head, 0.0045, PINE, 5)
		var dir := (head - foot).normalized()
		for f in 3:
			var out := dir.cross(Vector3(cos(float(f) * 2.094 + a), 0.0, sin(float(f) * 2.094 + a))).normalized()
			var p := head - dir * 0.03
			for q: float in [1.0, -1.0]:
				k.poly("cloth", PackedVector3Array([p, p - dir * 0.10, p - dir * 0.09 + out * 0.017, p - dir * 0.01 + out * 0.015]), Color(0.80, 0.78, 0.72) if f > 0 else Color(0.55, 0.18, 0.14), dir.cross(out) * q)
	k.xf = Transform3D.IDENTITY

## A shallow crate of odds and ends to go under a bench.
static func crate(k: MeshKit, where: Transform3D, w: float, d: float, h: float, col: Color) -> void:
	k.xf = where
	for s: float in [-1.0, 1.0]:
		for i in 2:
			k.bevelled("beam", Vector3(w, h * 0.5 - 0.008, 0.014), Vector3(0.0, h * (0.25 + 0.5 * float(i)), s * (d * 0.5 - 0.007)), col.darkened(0.12 * _h(i, int(s) + 91)), Basis.IDENTITY, 0.003)
			k.bevelled("beam", Vector3(0.014, h * 0.5 - 0.008, d - 0.03), Vector3(s * (w * 0.5 - 0.007), h * (0.25 + 0.5 * float(i)), 0.0), col.darkened(0.1 + 0.12 * _h(i, int(s) + 95)), Basis.IDENTITY, 0.003)
	k.box("beam", Vector3(w - 0.02, 0.012, d - 0.02), Vector3(0.0, 0.008, 0.0), col.darkened(0.3))
	k.xf = Transform3D.IDENTITY
