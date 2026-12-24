class_name Sculptor
extends RefCounted
## Casts and paints the lead. Every figure is one rigid mesh: these are toy soldiers, so they
## don't have joints, they get picked up and put down.
##
## Figures stand on the origin facing +Z, about 1.6 units tall on a hex one unit across.

enum { ENAMEL, MAIL, PLATE, CLOTH, LEATHER, WOOD, FACE, BEARD, FLOCK, HIDE, HAIR, QUILT, DARK, LEAD }

const RED := {"rim": Color(1.5, 0.3, 0.24), "main": Color(0.78, 0.15, 0.13), "dark": Color(0.5, 0.08, 0.09), "trim": Color(0.95, 0.76, 0.34), "hose": [Color(0.86, 0.78, 0.6), Color(0.45, 0.3, 0.2), Color(0.62, 0.16, 0.14)]}
const BLUE := {"rim": Color(0.35, 0.62, 1.6), "main": Color(0.2, 0.33, 0.7), "dark": Color(0.12, 0.18, 0.45), "trim": Color(0.92, 0.92, 0.88), "hose": [Color(0.75, 0.76, 0.78), Color(0.3, 0.3, 0.36), Color(0.2, 0.3, 0.58)]}
const STEEL := Color(0.8, 0.84, 0.92)
const IRON := Color(0.42, 0.42, 0.47)
const SKIN := Color(0.9, 0.68, 0.53)
const OAK := Color(0.62, 0.43, 0.25)
const HIDES := [Color(0.5, 0.3, 0.17), Color(0.33, 0.21, 0.14), Color(0.8, 0.77, 0.72), Color(0.24, 0.21, 0.21), Color(0.65, 0.46, 0.28)]
const HAIRS := [Color(0.35, 0.22, 0.12), Color(0.72, 0.52, 0.26), Color(0.18, 0.13, 0.1), Color(0.55, 0.28, 0.12)]
const HERALDRY := {"Sir Gaston": 7, "Sir Roland": 0, "Sir Clugney": 9, "Sir Conrad": 13, "Sir Richard": 7, "Sir Gilbert": 1,
	"Sir Alain": 2, "Sir Gunter": 3, "Sir Jacques": 8, "Sir James": 5, "Sir John": 12, "Sir Peter": 4, "Sir Piers": 6, "Sir Roger": 11, "Sir Thomas": 10, "Sir William": 15}
const HEATER := [Vector2(-0.2, 0.22), Vector2(0.2, 0.22), Vector2(0.2, 0), Vector2(0.12, -0.17), Vector2(0, -0.28), Vector2(-0.12, -0.17), Vector2(-0.2, 0)]

static var _material: ShaderMaterial
static var _ghost: ShaderMaterial
static var _cache := {}

var k: MeshKit
var pal: Dictionary
var side_index := 0
var pick := 0       # a number from the figure's name, so Ben always has the same hair


static func material() -> ShaderMaterial:
	if not _material:
		_material = ShaderMaterial.new()
		_material.shader = load("res://shaders/ps1.gdshader")
		_material.set_shader_parameter("tex", load("res://textures/paint.png"))
		_material.set_shader_parameter("warp", 0.0)
		_material.set_shader_parameter("tint", Color(1.12, 1.12, 1.12))
	return _material


static func ghost_material() -> ShaderMaterial:
	if not _ghost:
		_ghost = material().duplicate()
		_ghost.set_shader_parameter("ghost", true)
	return _ghost


## `what` is a figure type, or "horse" for one that has lost its rider.
static func cast(what: String, name: String, side: String, mounted := false, ladder := false) -> ArrayMesh:
	var key := "%s|%s|%s|%s|%s" % [what, name, side, mounted, ladder]
	if not _cache.has(key):
		_cache[key] = Sculptor.new()._sculpt(what, name, side, mounted, ladder)
	return _cache[key]


func _sculpt(what: String, name: String, side: String, mounted: bool, ladder: bool) -> ArrayMesh:
	k = MeshKit.new(8)
	pal = RED if side == "red" else BLUE
	side_index = 0 if side == "red" else 1
	pick = absi(name.hash())
	var shield: int = HERALDRY.get(name, pick % 16)
	if mounted:
		_base(0.74)
		k.transform = Transform3D(Basis.IDENTITY, Vector3(0, 0.12, -0.04))
		_horse(what == "knight", shield)
		_rider(what == "knight", shield)
		return k.mesh()
	match what:
		"horse":
			_base(0.7)
			k.transform = Transform3D(Basis.IDENTITY, Vector3(0, 0.12, 0))
			_horse(false, shield, true)
		"dog":
			_base(0.5)
			_dog()
		"ram": _ram()
		"bombard": _bombard()
		"trebuchet": _trebuchet()
		_:
			_base(0.52)
			k.transform = Transform3D(Basis.IDENTITY, Vector3(0, 0.12, 0))
			_foot(what, shield)
			if ladder:
				_carried_ladder()
	return k.mesh()


# ---------------------------------------------------------------- shared parts

## A slotted base, its rim painted in the side's colour and its top flocked.
func _base(r: float) -> void:
	k.tube(Vector3(0, -0.04, 0), Vector3(0, 0.11, 0), r * 1.12, r * 1.0, 8, pal.rim, ENAMEL, 0.9, false)
	k.tube(Vector3(0, 0.08, 0), Vector3(0, 0.12, 0), r * 0.97, r * 0.84, 8, Color(0.62, 0.52, 0.32), FLOCK, 0.8)


func _limb(a: Vector3, b: Vector3, r0: float, r1: float, col: Color, cell: int) -> void:
	k.tube(a, b, r0, r1, 5, col, cell, 0.8, false)


func _legs(col: Color, cell: int, stride := 0.08) -> void:
	var boot := Color(0.3, 0.2, 0.14)
	for s: float in [-1.0, 1.0]:
		var foot := Vector3(s * 0.13, 0, s * stride)
		_limb(foot + Vector3(0, 0.05, 0), Vector3(s * 0.1, 0.52, 0), 0.075, 0.11, col, cell)
		k.box(foot + Vector3(0, 0.04, 0.05), Vector3(0.13, 0.09, 0.26), boot if cell != MAIL else STEEL.darkened(0.2), LEATHER if cell != MAIL else PLATE, 0.8)


## Tunic or surcoat: a skirt, a chest and a belt.
func _trunk(col: Color, cell: int, skirt := 0.34, broad := 1.0) -> void:
	k.tube(Vector3(0, 0.62 - skirt, 0), Vector3(0, 0.64, 0), 0.25, 0.18, 6, col, cell, 0.62, false, 0.8)
	k.tube(Vector3(0, 0.62, 0), Vector3(0, 1.02, 0), 0.18, 0.24 * broad, 6, col, cell, 0.8, true, 0.72)
	k.tube(Vector3(0, 0.61, 0), Vector3(0, 0.68, 0), 0.2, 0.2, 6, Color(0.32, 0.2, 0.12), LEATHER, 0.8, false, 0.82)


func _head(face_cell: int, at := Vector3(0, 1.2, 0.01)) -> void:
	k.tube(at - Vector3(0, 0.2, 0), at - Vector3(0, 0.08, 0), 0.08, 0.08, 5, SKIN, ENAMEL, 0.7, false)
	# A block of a head with the face on the front, like every hero of the day.
	var w := 0.125
	var c: Array[Vector3] = [at + Vector3(-w, -0.14, w), at + Vector3(-w * 1.05, 0.13, w), at + Vector3(w * 1.05, 0.13, w), at + Vector3(w, -0.14, w)]
	k.quad(c[0], c[1], c[2], c[3], Color.WHITE, face_cell)
	var back := Vector3(0, 0, -w * 2)
	k.quad(c[3], c[2], c[2] + back, c[3] + back, SKIN.darkened(0.12), ENAMEL)
	k.quad(c[1] + back, c[1], c[0], c[0] + back, SKIN.darkened(0.12), ENAMEL)
	k.quad(c[0] + back, c[1] + back, c[1], c[0], SKIN.darkened(0.12), ENAMEL)
	k.quad(c[3] + back, c[2] + back, c[1] + back, c[0] + back, HAIRS[pick % 4], HAIR)
	k.quad(c[0] + back, c[0], c[3], c[3] + back, SKIN.darkened(0.4), ENAMEL)


## Shoulder, elbow and hand. Returns nothing: the pose is the hand position you pass in.
func _arm(s: float, hand: Vector3, col: Color, cell: int, glove := SKIN, bend := Vector3(0, -0.06, -0.08)) -> void:
	var shoulder := Vector3(s * 0.24, 0.98, 0)
	var elbow := (shoulder + hand) * 0.5 + bend + Vector3(s * 0.06, 0, 0)
	k.ball(shoulder, 0.1, col, cell, Vector3.ONE, 5, 0.85)
	_limb(shoulder, elbow, 0.085, 0.07, col, cell)
	_limb(elbow, hand, 0.07, 0.05, col, cell)
	k.box(hand, Vector3(0.11, 0.11, 0.11), glove, ENAMEL)


## A straight weapon through a hand: grip point, direction, and distances back and forward.
func _shaft(grip: Vector3, dir: Vector3, back: float, forward: float, r := 0.028, col := OAK) -> Transform3D:
	dir = dir.normalized()
	k.tube(grip - dir * back, grip + dir * forward, r, r, 4, col, WOOD, 0.9)
	var f := MeshKit.frame(dir)
	return Transform3D(f, grip + dir * forward)


func _sword(hand: Vector3, dir: Vector3, length := 0.72) -> void:
	dir = dir.normalized()
	var f := MeshKit.frame(dir)
	k.tube(hand - dir * 0.12, hand + dir * 0.08, 0.03, 0.03, 4, Color(0.35, 0.2, 0.12), LEATHER)
	k.ball(hand - dir * 0.14, 0.045, pal.trim, ENAMEL, Vector3.ONE, 4)
	k.box(hand + dir * 0.09, Vector3(0.24, 0.045, 0.05), pal.trim, ENAMEL, 1.0, f)
	k.plate(PackedVector2Array([Vector2(-0.045, 0), Vector2(0.045, 0), Vector2(0.035, length - 0.12), Vector2(0, length), Vector2(-0.035, length - 0.12)]),
		0.025, Transform3D(f, hand + dir * 0.1), STEEL.lightened(0.3), PLATE, PLATE, STEEL)


func _shield(at: Vector3, turn: float, charge: int, size := 1.0, lean := 0.0) -> void:
	var b := Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, lean)
	var pts := PackedVector2Array()
	for p: Vector2 in HEATER:
		pts.append(p * size * 1.15)
	k.plate(pts, 0.05, Transform3D(b, at), Color.WHITE, 16 + side_index * 16 + charge, WOOD, OAK.darkened(0.25))


func _round_shield(at: Vector3, turn: float, r: float) -> void:
	var pts := PackedVector2Array()
	for i in 8:
		pts.append(Vector2.from_angle(TAU * (i + 0.5) / 8) * r)
	var t := Transform3D(Basis(Vector3.UP, turn), at)
	k.plate(pts, 0.04, t, Color.WHITE, 16 + side_index * 16 + [0, 4, 14, 5][pick % 4], WOOD, OAK.darkened(0.25))
	k.ball(t * Vector3(0, 0, 0.03), r * 0.3, STEEL, PLATE, Vector3(1, 1, 0.7), 5)


# ---------------------------------------------------------------- hats

func _great_helm(at: Vector3, crest := true) -> void:
	k.tube(at + Vector3(0, -0.17, 0), at + Vector3(0, 0.12, 0), 0.17, 0.185, 8, STEEL, PLATE, 0.75, false)
	k.tube(at + Vector3(0, 0.12, 0), at + Vector3(0, 0.19, 0), 0.185, 0.12, 8, STEEL.lightened(0.15), PLATE, 1.0)
	k.box(at + Vector3(0, 0.02, 0.165), Vector3(0.24, 0.035, 0.05), Color.WHITE, DARK)
	k.box(at + Vector3(0, -0.02, 0.17), Vector3(0.035, 0.28, 0.05), pal.trim, ENAMEL)
	k.box(at + Vector3(0, 0.055, 0.165), Vector3(0.28, 0.03, 0.05), pal.trim, ENAMEL)
	if crest:
		k.plate(PackedVector2Array([Vector2(-0.16, 0), Vector2(0.12, 0), Vector2(0.17, 0.13), Vector2(0.04, 0.22), Vector2(-0.1, 0.18), Vector2(-0.24, 0.06)]),
			0.06, Transform3D(Basis(Vector3.UP, -PI / 2), at + Vector3(0, 0.17, 0)), pal.main, CLOTH, CLOTH, pal.trim)


func _bascinet(at: Vector3) -> void:
	k.tube(at + Vector3(0, -0.02, -0.02), at + Vector3(0, 0.14, -0.02), 0.17, 0.14, 7, STEEL, PLATE, 0.8, false)
	k.tube(at + Vector3(0, 0.14, -0.02), at + Vector3(0, 0.27, -0.05), 0.14, 0.01, 7, STEEL.lightened(0.1), PLATE, 1.0, false)
	k.tube(at + Vector3(0, -0.22, 0), at + Vector3(0, -0.06, -0.02), 0.2, 0.155, 7, STEEL.darkened(0.15), MAIL, 0.8, false)


func _kettle_hat(at: Vector3) -> void:
	k.tube(at + Vector3(0, 0.06, 0), at + Vector3(0, 0.11, 0), 0.27, 0.16, 8, STEEL, PLATE, 0.7)
	k.tube(at + Vector3(0, 0.1, 0), at + Vector3(0, 0.22, 0), 0.165, 0.09, 8, STEEL.lightened(0.1), PLATE, 0.9)


func _pot(at: Vector3) -> void:
	k.tube(at + Vector3(0, 0.03, 0), at + Vector3(0, 0.12, 0), 0.165, 0.15, 7, IRON.lightened(0.25), PLATE, 0.8, false)
	k.tube(at + Vector3(0, 0.12, 0), at + Vector3(0, 0.2, 0), 0.15, 0.05, 7, IRON.lightened(0.35), PLATE, 1.0)


func _hood(at: Vector3, col: Color) -> void:
	k.tube(at + Vector3(0, 0.02, -0.04), at + Vector3(0, 0.15, -0.04), 0.175, 0.14, 7, col, CLOTH, 0.85)
	k.tube(at + Vector3(0, 0.11, -0.1), at + Vector3(0, 0.02, -0.34), 0.09, 0.02, 5, col, CLOTH, 0.9, false)
	k.tube(at + Vector3(0, -0.24, 0), at + Vector3(0, -0.08, -0.02), 0.25, 0.15, 7, col, CLOTH, 0.75, false)


func _straw_hat(at: Vector3) -> void:
	var straw := Color(0.92, 0.76, 0.4)
	k.tube(at + Vector3(0, 0.08, 0), at + Vector3(0, 0.12, 0), 0.31, 0.17, 8, straw, HAIR, 0.75)
	k.tube(at + Vector3(0, 0.11, 0), at + Vector3(0, 0.23, 0), 0.15, 0.1, 7, straw.lightened(0.1), HAIR, 0.9)


# ---------------------------------------------------------------- figures on foot

func _foot(what: String, shield: int) -> void:
	var at := Vector3(0, 1.2, 0)
	var hose: Color = pal.hose[pick % 3]
	var r := Vector3(-1, 1, 1)  # the figure's right hand is on -X, since it faces +Z
	match what:
		"knight":
			_legs(STEEL.darkened(0.1), MAIL, 0.12)
			_trunk(Color.WHITE, 16 + side_index * 16 + shield, 0.38, 1.08)
			_head(BEARD)
			_great_helm(at)
			_arm(-1, Vector3(0.4, 1.12, 0.16) * r, STEEL, MAIL, STEEL)
			_arm(1, Vector3(0.32, 0.8, 0.24), STEEL, MAIL, STEEL)
			_sword(Vector3(0.4, 1.12, 0.16) * r, Vector3(-0.15, 1, -0.25), 0.8)
			_shield(Vector3(0.34, 0.8, 0.32), 0.35, shield, 1.05)
			k.sheet(Vector3(0.2, 0.2, -0.3), Vector3(0.17, 1.02, -0.17), Vector3(-0.17, 1.02, -0.17), Vector3(-0.2, 0.2, -0.3), pal.dark, CLOTH, pal.main)
		"squire":
			_legs(STEEL.darkened(0.15), MAIL)
			_trunk(pal.main, CLOTH, 0.26, 1.02)
			k.box(Vector3(0, 0.84, 0.165), Vector3(0.2, 0.24, 0.02), Color.WHITE, 16 + side_index * 16 + shield)
			_head(FACE)
			_bascinet(at)
			_arm(-1, Vector3(0.42, 0.78, 0.26) * r, STEEL, MAIL, Color(0.4, 0.26, 0.16))
			_arm(1, Vector3(0.32, 0.82, 0.22), STEEL, MAIL)
			_sword(Vector3(0.42, 0.78, 0.26) * r, Vector3(-0.1, 0.75, 0.6), 0.72)
			_shield(Vector3(0.34, 0.82, 0.3), 0.3, shield, 0.85)
		"sergeant":
			_legs(hose, CLOTH)
			_trunk(pal.main, QUILT, 0.3, 1.08)
			k.sheet(Vector3(-0.21, 0.72, 0.17), Vector3(-0.21, 0.82, 0.17), Vector3(0.21, 1.0, 0.19), Vector3(0.21, 0.9, 0.19), pal.trim, CLOTH)
			_head(BEARD)
			_kettle_hat(at)
			_arm(-1, Vector3(0.36, 1.3, 0.2) * r, pal.main, QUILT, SKIN, Vector3(0, -0.05, 0))
			_arm(1, Vector3(0.32, 0.82, 0.24), pal.main, QUILT)
			_sword(Vector3(0.36, 1.3, 0.2) * r, Vector3(0.1, 0.8, 0.55), 0.66)
			_round_shield(Vector3(0.34, 0.82, 0.32), 0.3, 0.2)
		"halberdier":
			_legs(hose, CLOTH)
			_trunk(pal.main, QUILT, 0.22)
			k.tube(Vector3(0, 0.66, 0), Vector3(0, 1.0, 0), 0.2, 0.26, 6, STEEL.darkened(0.05), PLATE, 0.8, true, 0.76)
			_head(FACE if pick % 2 else BEARD)
			_pot(at)
			_arm(-1, Vector3(0.3, 0.98, 0.26) * r, pal.main, QUILT)
			_arm(1, Vector3(-0.12, 0.62, 0.28), pal.main, QUILT)
			var tip := _shaft(Vector3(-0.3, 0.98, 0.28), Vector3(-0.06, 1, 0), 0.95, 0.95)
			var blade := Transform3D(Basis(Vector3.UP, -0.5), tip.origin)
			k.plate(PackedVector2Array([Vector2(0.02, -0.02), Vector2(0.22, 0.07), Vector2(0.27, -0.13), Vector2(0.2, -0.33), Vector2(0.02, -0.26)]), 0.03, blade, STEEL, PLATE, PLATE, STEEL.lightened(0.3))
			k.plate(PackedVector2Array([Vector2(-0.02, -0.06), Vector2(-0.02, -0.2), Vector2(-0.18, -0.16)]), 0.03, blade, STEEL, PLATE)
			k.tube(tip.origin, tip.origin + Vector3(0, 0.26, 0), 0.04, 0.002, 4, STEEL.lightened(0.2), PLATE, 1.0, false)
		"billman":
			_legs(hose, CLOTH, 0.14)
			_trunk(pal.main, CLOTH, 0.28)
			_head(BEARD if pick % 2 else FACE)
			_pot(at)
			_arm(-1, Vector3(0.28, 0.82, 0.24) * r, pal.main, CLOTH)
			_arm(1, Vector3(0.2, 0.98, 0.38), pal.main, CLOTH)
			var tip := _shaft(Vector3(-0.28, 0.82, 0.24), Vector3(0.48, 0.32, 0.3), 0.7, 1.05)
			k.plate(PackedVector2Array([Vector2(-0.035, -0.12), Vector2(0.07, -0.1), Vector2(0.08, 0.1), Vector2(0.2, 0.2), Vector2(0.19, 0.3), Vector2(0.03, 0.24), Vector2(-0.02, 0.42), Vector2(-0.06, 0.15)]),
				0.035, tip, STEEL, PLATE, PLATE, STEEL.lightened(0.3))
		"spearman":
			_legs(hose, CLOTH, 0.12)
			_trunk(pal.main, CLOTH, 0.3)
			_head(FACE if pick % 3 else BEARD)
			_pot(at)
			_arm(-1, Vector3(0.36, 0.88, 0.2) * r, pal.main, CLOTH)
			_arm(1, Vector3(0.28, 0.8, 0.24), pal.main, CLOTH)
			var tip := _shaft(Vector3(-0.36, 0.88, 0.2), Vector3(0.05, 0.95, 0.4), 0.82, 1.05)
			var f := tip.basis.y
			k.tube(tip.origin - f * 0.02, tip.origin + f * 0.1, 0.03, 0.075, 4, STEEL, PLATE, 0.9, false, 0.5)
			k.tube(tip.origin + f * 0.1, tip.origin + f * 0.32, 0.075, 0.002, 4, STEEL.lightened(0.2), PLATE, 1.0, false, 0.5)
			_round_shield(Vector3(0.3, 0.78, 0.33), 0.25, 0.27)
		"crossbowman":
			_legs(hose, CLOTH, 0.12)
			_trunk(pal.main, QUILT, 0.26)
			_head(FACE if pick % 2 else BEARD)
			if pick % 2:
				_hood(at, pal.dark)
			else:
				_kettle_hat(at)
			_arm(-1, Vector3(0.14, 1.0, 0.28) * r, pal.main, QUILT, SKIN, Vector3(0, -0.12, -0.05))
			_arm(1, Vector3(0.02, 0.98, 0.5), pal.main, QUILT, SKIN, Vector3(0, -0.12, 0))
			var y := 1.05
			k.box(Vector3(-0.08, y, 0.42), Vector3(0.07, 0.08, 0.72), OAK, WOOD)
			for s: float in [-1.0, 1.0]:
				_limb(Vector3(-0.08, y, 0.74), Vector3(-0.08 + s * 0.3, y, 0.6), 0.04, 0.025, IRON, PLATE)
				_limb(Vector3(-0.08 + s * 0.3, y, 0.6), Vector3(-0.08, y + 0.04, 0.36), 0.012, 0.012, Color(0.9, 0.86, 0.7), ENAMEL)
			_limb(Vector3(-0.08, y + 0.05, 0.36), Vector3(-0.08, y + 0.05, 0.86), 0.015, 0.012, Color(0.9, 0.8, 0.6), ENAMEL)
			k.box(Vector3(0.2, 0.56, -0.08), Vector3(0.12, 0.2, 0.14), Color(0.42, 0.26, 0.15), LEATHER, 0.8)
		"shortbowman":
			_legs(hose, CLOTH, 0.12)
			_trunk(Color(0.36, 0.42, 0.2) if pick % 3 == 0 else pal.main, CLOTH, 0.3)
			_head(FACE if pick % 2 else BEARD)
			_hood(at, pal.main if pick % 3 == 0 else pal.dark)
			_arm(1, Vector3(0.2, 1.06, 0.58), pal.main, CLOTH, SKIN, Vector3(0.04, 0, 0))
			_arm(-1, Vector3(0.14, 1.08, 0.16) * r, pal.main, CLOTH, SKIN, Vector3(-0.16, 0.02, -0.1))
			var grip := Vector3(0.2, 1.06, 0.6)
			var nock := Vector3(-0.1, 1.1, 0.2)
			for s: float in [-1.0, 1.0]:
				var mid := grip + Vector3(0, s * 0.34, -0.03)
				var horn := grip + Vector3(-0.05, s * 0.62, -0.2)
				_limb(grip, mid, 0.032, 0.028, OAK.lightened(0.1), WOOD)
				_limb(mid, horn, 0.028, 0.015, OAK.lightened(0.1), WOOD)
				_limb(horn, nock, 0.01, 0.01, Color(0.92, 0.9, 0.8), ENAMEL)
			_limb(nock, grip + Vector3(0.04, 0.02, 0.18), 0.013, 0.013, Color(0.9, 0.8, 0.6), ENAMEL)
			k.tube(Vector3(-0.12, 0.62, -0.24), Vector3(0.14, 1.12, -0.26), 0.07, 0.085, 5, Color(0.45, 0.28, 0.16), LEATHER)
			k.box(Vector3(0.17, 1.19, -0.265), Vector3(0.11, 0.1, 0.11), Color(0.95, 0.93, 0.86), HAIR, 1.2)
		"gunner":
			_legs(hose, CLOTH, 0.14)
			_trunk(pal.main, QUILT, 0.26)
			_head(BEARD)
			_kettle_hat(at)
			_arm(-1, Vector3(0.24, 0.84, 0.12) * r, pal.main, QUILT)
			_arm(1, Vector3(0.0, 0.92, 0.42), pal.main, QUILT)
			var dir := Vector3(0.12, 0.2, 1).normalized()
			var butt := Vector3(-0.28, 0.76, -0.4)
			k.tube(butt, butt + dir * 0.95, 0.035, 0.035, 4, OAK, WOOD)
			k.tube(butt + dir * 0.85, butt + dir * 1.4, 0.075, 0.085, 6, IRON, PLATE, 0.8)
			k.tube(butt + dir * 1.38, butt + dir * 1.41, 0.05, 0.05, 6, Color.WHITE, DARK)
			k.box(Vector3(0.2, 0.6, -0.1), Vector3(0.14, 0.14, 0.14), Color(0.3, 0.2, 0.12), LEATHER, 0.7)
		_:
			var smock: Color = [Color(0.72, 0.6, 0.42), Color(0.55, 0.5, 0.36), Color(0.62, 0.45, 0.32)][pick % 3]
			_legs(Color(0.5, 0.4, 0.28), CLOTH, 0.1)
			_trunk(smock, CLOTH, 0.32, 0.94)
			# A band of the side's colour, so nobody hits their own neighbours.
			k.tube(Vector3(0, 0.6, 0), Vector3(0, 0.7, 0), 0.205, 0.21, 6, pal.main, CLOTH, 0.9, false, 0.84)
			_head(BEARD if pick % 2 else FACE)
			if pick % 3 == 2:
				_hood(at, pal.main)
			else:
				_straw_hat(at)
			_arm(-1, Vector3(0.32, 0.95, 0.22) * r, smock, CLOTH)
			_arm(1, Vector3(-0.05, 0.7, 0.3), smock, CLOTH)
			var tip := _shaft(Vector3(-0.32, 0.95, 0.24), Vector3(-0.2, 1, 0.12), 0.85, 0.6)
			var up := tip.basis.y
			if pick % 2:
				k.tube(tip.origin - Vector3(0.14, 0, 0), tip.origin + Vector3(0.14, 0, 0), 0.02, 0.02, 4, IRON, PLATE)
				for x: float in [-0.13, 0.0, 0.13]:
					k.tube(tip.origin + Vector3(x, 0, 0), tip.origin + Vector3(x, 0, 0) + up * 0.3, 0.02, 0.004, 4, IRON.lightened(0.2), PLATE, 1.0, false)
			else:
				k.plate(PackedVector2Array([Vector2(-0.03, 0.05), Vector2(0.18, 0.1), Vector2(0.42, 0.0), Vector2(0.56, -0.16), Vector2(0.38, -0.08), Vector2(0.16, -0.02), Vector2(-0.03, -0.04)]),
					0.025, Transform3D(Basis(Vector3.UP, -0.6), tip.origin), STEEL, PLATE, PLATE, STEEL.lightened(0.2))


func _carried_ladder() -> void:
	var dir := Vector3(0.12, 0.35, -1).normalized()
	var across := Vector3(0, 1, 0.35).normalized() * 0.13
	var mid := Vector3(0.3, 1.12, -0.12)
	for s: float in [-1.0, 1.0]:
		k.tube(mid - dir * 0.75 + across * s, mid + dir * 0.75 + across * s, 0.026, 0.026, 4, OAK.lightened(0.15), WOOD)
	for i in 6:
		var p := mid + dir * (i * 0.26 - 0.65)
		k.tube(p - across, p + across, 0.018, 0.018, 4, OAK, WOOD, 0.9, false)


# ---------------------------------------------------------------- horses and riders

func _horse(barded: bool, shield: int, loose := false) -> void:
	var hide: Color = HIDES[pick % 5]
	var mane := hide.darkened(0.45) if hide.v > 0.4 else Color(0.12, 0.1, 0.1)
	k.tube(Vector3(0, 0.76, -0.42), Vector3(0, 0.76, 0.34), 0.24, 0.23, 7, hide, HIDE, 0.95, false, 1.0)
	k.ball(Vector3(0, 0.77, -0.42), 0.25, hide, HIDE, Vector3(1, 1, 0.8), 6, 0.7)
	k.ball(Vector3(0, 0.78, 0.34), 0.24, hide, HIDE, Vector3(1, 1.05, 0.85), 6, 0.7)
	var legs := [[Vector3(-0.13, 0.7, 0.36), Vector3(-0.13, 0.42, 0.5), Vector3(-0.13, 0.16, 0.38)], [Vector3(0.13, 0.7, 0.34), Vector3(0.13, 0.36, 0.34), Vector3(0.13, 0.03, 0.34)],
		[Vector3(-0.14, 0.7, -0.46), Vector3(-0.14, 0.38, -0.54), Vector3(-0.14, 0.03, -0.48)], [Vector3(0.14, 0.7, -0.44), Vector3(0.14, 0.38, -0.42), Vector3(0.14, 0.03, -0.36)]]
	if loose:
		legs[0][2] = Vector3(-0.13, 0.03, 0.36)
		legs[0][1] = Vector3(-0.13, 0.38, 0.37)
	for l: Array in legs:
		_limb(l[1], l[0], 0.06, 0.1, hide, HIDE)
		_limb(l[2], l[1], 0.045, 0.06, hide.darkened(0.15), HIDE)
		k.box(l[2] + Vector3(0, 0, 0.02), Vector3(0.11, 0.08, 0.13), Color(0.2, 0.16, 0.14), ENAMEL, 0.8)
	var poll := Vector3(0, 1.3, 0.66) if not loose else Vector3(0, 1.12, 0.78)
	k.tube(Vector3(0, 0.84, 0.36), poll, 0.19, 0.11, 6, hide, HIDE, 0.85, false, 1.0)
	var nose := poll + Vector3(0, -0.24, 0.26)
	k.tube(poll + Vector3(0, 0.04, -0.03), nose, 0.125, 0.075, 6, hide, HIDE, 1.0)
	k.box(nose, Vector3(0.12, 0.11, 0.08), hide.darkened(0.35), ENAMEL)
	for s: float in [-1.0, 1.0]:
		k.tube(poll + Vector3(s * 0.06, 0.08, -0.05), poll + Vector3(s * 0.08, 0.22, -0.05), 0.035, 0.002, 4, hide, HIDE, 1.0, false)
		k.box(poll + Vector3(s * 0.098, -0.03, 0.07), Vector3(0.02, 0.04, 0.04), Color.WHITE, DARK)
	k.plate(PackedVector2Array([Vector2(-0.3, 0.0), Vector2(0.02, 0.44), Vector2(0.1, 0.42), Vector2(-0.12, 0.08), Vector2(-0.24, -0.06)]), 0.07,
		Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(0, 0.95, 0.62) if not loose else Vector3(0, 0.82, 0.72)), mane, HAIR)
	k.tube(Vector3(0, 0.92, -0.6), Vector3(0, 0.62, -0.8), 0.05, 0.08, 5, mane, HAIR, 1.0, false)
	k.tube(Vector3(0, 0.62, -0.8), Vector3(0, 0.26, -0.78), 0.08, 0.01, 5, mane, HAIR, 0.8, false)
	if barded:
		_caparison(shield)
	else:
		k.box(Vector3(0, 0.99, -0.06), Vector3(0.42, 0.07, 0.4), pal.main, CLOTH, 0.9)
		for s: float in [-1.0, 1.0]:
			k.quad(Vector3(s * 0.26, 0.68, 0.13 * s), Vector3(s * 0.22, 0.98, 0.13 * s), Vector3(s * 0.22, 0.98, -0.25 * s), Vector3(s * 0.26, 0.68, -0.25 * s), pal.dark, CLOTH, pal.main)
	k.box(Vector3(0, 1.03, -0.08), Vector3(0.28, 0.1, 0.34), Color(0.4, 0.24, 0.14), LEATHER, 0.8)
	if not loose:
		for s: float in [-1.0, 1.0]:
			_limb(nose + Vector3(s * 0.07, 0.04, -0.04), Vector3(s * 0.1, 1.2, 0.14), 0.014, 0.014, pal.trim, ENAMEL)


## The knight's horse wears his arms down to the fetlocks.
func _caparison(shield: int) -> void:
	var arms := 16 + side_index * 16 + shield
	for s: float in [-1.0, 1.0]:
		var hem := 0.26
		var rear: Array[Vector3] = [Vector3(s * 0.34, hem, -0.08), Vector3(s * 0.25, 0.98, -0.1), Vector3(s * 0.23, 0.98, -0.6), Vector3(s * 0.32, hem, -0.68)]
		var fore: Array[Vector3] = [Vector3(s * 0.33, hem, 0.56), Vector3(s * 0.24, 0.98, 0.42), Vector3(s * 0.25, 0.98, -0.1), Vector3(s * 0.34, hem, -0.08)]
		for p: Array[Vector3] in [rear, fore]:
			if s > 0:
				k.sheet(p[0], p[1], p[2], p[3], Color(0.85, 0.85, 0.85), arms, Color.WHITE)
			else:
				k.sheet(p[3], p[2], p[1], p[0], Color(0.85, 0.85, 0.85), arms, Color.WHITE)
		k.sheet(Vector3(s * 0.24, 0.7, 0.4), Vector3(s * 0.12, 1.32, 0.56), Vector3(s * 0.1, 1.2, 0.76), Vector3(s * 0.18, 0.74, 0.62), pal.dark, CLOTH, pal.main)
	k.sheet(Vector3(-0.33, 0.26, 0.56), Vector3(-0.24, 0.98, 0.42), Vector3(0.24, 0.98, 0.42), Vector3(0.33, 0.26, 0.56), pal.dark, CLOTH, pal.main)
	k.sheet(Vector3(0.32, 0.26, -0.68), Vector3(0.23, 0.98, -0.6), Vector3(-0.23, 0.98, -0.6), Vector3(-0.32, 0.26, -0.68), pal.dark, CLOTH, pal.main)
	k.quad(Vector3(-0.24, 0.99, 0.42), Vector3(-0.23, 0.99, -0.6), Vector3(0.23, 0.99, -0.6), Vector3(0.24, 0.99, 0.42), pal.main, CLOTH)


func _rider(knight: bool, shield: int) -> void:
	var down := k.transform
	for s: float in [-1.0, 1.0]:
		_limb(Vector3(s * 0.12, 1.12, -0.06), Vector3(s * 0.32, 0.86, 0.14), 0.12, 0.09, STEEL.darkened(0.1), MAIL)
		_limb(Vector3(s * 0.32, 0.86, 0.14), Vector3(s * 0.33, 0.5, 0.08), 0.09, 0.06, STEEL.darkened(0.1), MAIL)
		k.box(Vector3(s * 0.33, 0.46, 0.14), Vector3(0.11, 0.08, 0.24), STEEL.darkened(0.25), PLATE, 0.8)
	# The same torso, head and arms as on foot, sat in the saddle.
	k.transform = down * Transform3D(Basis.IDENTITY, Vector3(0, 0.5, -0.08))
	k.tube(Vector3(0, 0.55, 0), Vector3(0, 1.02, 0), 0.2, 0.25, 6, Color.WHITE if knight else pal.main, 16 + side_index * 16 + shield if knight else CLOTH, 0.85, true, 0.74)
	k.tube(Vector3(0, 0.6, 0), Vector3(0, 0.67, 0), 0.21, 0.21, 6, Color(0.32, 0.2, 0.12), LEATHER, 0.8, false, 0.82)
	_head(FACE)
	if knight:
		_great_helm(Vector3(0, 1.2, 0))
	else:
		_bascinet(Vector3(0, 1.2, 0))
	_arm(1, Vector3(0.3, 0.78, 0.24), STEEL, MAIL, STEEL)
	_shield(Vector3(0.36, 0.78, 0.26), 0.9, shield, 0.95)
	var hand := Vector3(-0.38, 0.84, 0.2)
	_arm(-1, hand, STEEL, MAIL, STEEL)
	if knight:
		var dir := Vector3(0.02, 0.72, 0.7).normalized()
		k.tube(hand - dir * 0.4, hand + dir * 1.25, 0.05, 0.025, 5, pal.trim, WOOD, 0.95)
		k.tube(hand + dir * 0.08, hand + dir * 0.2, 0.1, 0.04, 6, STEEL, PLATE, 0.8)
		k.tube(hand + dir * 1.25, hand + dir * 1.42, 0.045, 0.002, 4, STEEL.lightened(0.2), PLATE, 1.0, false)
		var a := hand + dir * 1.18
		var b := hand + dir * 0.9
		k.sheet(b, a, a + Vector3(0, -0.06, -0.42), b + Vector3(0, -0.02, -0.3), pal.main, CLOTH, pal.trim)
	else:
		_sword(Vector3(-0.38, 0.84, 0.2), Vector3(-0.2, 1, 0.1), 0.74)


func _dog() -> void:
	var coat: Color = [Color(0.62, 0.46, 0.3), Color(0.3, 0.26, 0.24), Color(0.8, 0.74, 0.64)][pick % 3]
	k.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 1.12), Vector3(0, 0.1, 0))
	k.tube(Vector3(0, 0.44, -0.3), Vector3(0, 0.48, 0.2), 0.115, 0.16, 6, coat, HIDE, 0.9)
	for l: Vector3 in [Vector3(-0.09, 0, 0.26), Vector3(0.09, 0, 0.12), Vector3(-0.09, 0, -0.3), Vector3(0.09, 0, -0.2)]:
		_limb(l + Vector3(0, 0.02, 0), Vector3(l.x, 0.44, l.z * 0.8), 0.032, 0.065, coat, HIDE)
		k.box(l + Vector3(0, 0.03, 0.03), Vector3(0.08, 0.05, 0.11), coat.darkened(0.3), ENAMEL)
	_limb(Vector3(0, 0.5, 0.16), Vector3(0, 0.72, 0.36), 0.12, 0.095, coat, HIDE)
	k.tube(Vector3(0, 0.6, 0.23), Vector3(0, 0.65, 0.29), 0.125, 0.12, 6, pal.main, ENAMEL, 1.0, false)
	k.box(Vector3(0, 0.76, 0.4), Vector3(0.19, 0.17, 0.2), coat, HIDE, 0.85)
	k.box(Vector3(0, 0.735, 0.56), Vector3(0.1, 0.05, 0.18), coat.darkened(0.2), HIDE)
	k.box(Vector3(0, 0.67, 0.53), Vector3(0.09, 0.035, 0.14), Color(0.75, 0.25, 0.22), ENAMEL)
	for s: float in [-1.0, 1.0]:
		k.tube(Vector3(s * 0.08, 0.82, 0.36), Vector3(s * 0.13, 0.95, 0.31), 0.045, 0.004, 4, coat.darkened(0.3), HIDE, 1.0, false)
		k.box(Vector3(s * 0.055, 0.79, 0.503), Vector3(0.03, 0.03, 0.01), Color.WHITE, DARK)
	_limb(Vector3(0, 0.48, -0.3), Vector3(0, 0.72, -0.5), 0.045, 0.015, coat, HIDE)


# ---------------------------------------------------------------- engines and their crews

func _crew(at: Vector3, turn: float, hand: Vector3) -> void:
	k.transform = Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * 0.78), at)
	_legs(pal.hose[1], CLOTH)
	_trunk(pal.main, CLOTH, 0.26)
	_head(BEARD)
	_kettle_hat(Vector3(0, 1.2, 0))
	_arm(-1, Vector3(-hand.x, hand.y, hand.z), pal.main, CLOTH)
	_arm(1, hand, pal.main, CLOTH)
	k.transform = Transform3D.IDENTITY


func _wheel(at: Vector3, r: float) -> void:
	var pts := PackedVector2Array()
	for i in 8:
		pts.append(Vector2.from_angle(TAU * i / 8) * r)
	k.plate(pts, 0.09, Transform3D(Basis(Vector3.UP, PI / 2 * signf(at.x)), at), OAK.darkened(0.1), WOOD, WOOD, IRON)
	k.box(at + Vector3(signf(at.x) * 0.06, 0, 0), Vector3(0.06, 0.1, 0.1), IRON, PLATE)


func _platform(r: float) -> void:
	_base(r)


func _ram() -> void:
	_platform(0.82)
	for s: float in [-1.0, 1.0]:
		for z: float in [-0.42, 0.42]:
			_wheel(Vector3(s * 0.42, 0.28, z), 0.19)
			_limb(Vector3(s * 0.36, 0.3, z), Vector3(s * 0.3, 0.95, z), 0.05, 0.05, OAK, WOOD)
		k.box(Vector3(s * 0.36, 0.36, 0), Vector3(0.09, 0.1, 1.15), OAK, WOOD)
		# Wet hides on a pitched roof, in the side's colour along the ridge.
		var a := Vector3(s * 0.5, 0.86, 0.62)
		var b := Vector3(0, 1.3, 0.62)
		var back := Vector3(0, 0, -1.24)
		if s > 0:
			k.sheet(a, b, b + back, a + back, Color(0.5, 0.36, 0.24), LEATHER, Color(0.66, 0.48, 0.32))
		else:
			k.sheet(a + back, b + back, b, a, Color(0.5, 0.36, 0.24), LEATHER, Color(0.66, 0.48, 0.32))
	k.box(Vector3(0, 1.31, 0), Vector3(0.12, 0.07, 1.28), pal.main, ENAMEL)
	for z: float in [0.4, -0.4]:
		_limb(Vector3(0, 1.28, z), Vector3(0, 0.72, z), 0.02, 0.02, Color(0.8, 0.7, 0.5), HAIR)
	k.tube(Vector3(0, 0.66, -0.72), Vector3(0, 0.66, 0.72), 0.12, 0.12, 6, OAK.darkened(0.2), WOOD)
	k.tube(Vector3(0, 0.66, 0.7), Vector3(0, 0.66, 0.92), 0.15, 0.08, 6, IRON.lightened(0.15), PLATE)


func _bombard() -> void:
	_platform(0.86)
	k.box(Vector3(0, 0.24, -0.1), Vector3(0.5, 0.18, 1.1), OAK, WOOD)
	k.box(Vector3(0, 0.36, 0.3), Vector3(0.56, 0.12, 0.16), OAK.darkened(0.2), WOOD)
	var dir := Vector3(0, 0.2, 1).normalized()
	var breech := Vector3(0, 0.42, -0.5)
	k.tube(breech, breech + dir * 0.4, 0.14, 0.15, 8, IRON, PLATE, 0.8)
	k.tube(breech + dir * 0.4, breech + dir * 1.25, 0.21, 0.2, 8, IRON.lightened(0.08), PLATE, 0.8)
	for i in 4:
		k.tube(breech + dir * (0.42 + i * 0.25), breech + dir * (0.5 + i * 0.25), 0.235, 0.235, 8, IRON.darkened(0.25), PLATE, 0.8)
	k.tube(breech + dir * 1.24, breech + dir * 1.262, 0.15, 0.15, 8, Color.WHITE, DARK)
	for p: Vector3 in [Vector3(0.44, 0.17, 0.4), Vector3(0.56, 0.17, 0.24), Vector3(0.42, 0.17, 0.2), Vector3(0.48, 0.29, 0.29)]:
		k.ball(p, 0.09, Color(0.72, 0.7, 0.66), LEAD, Vector3.ONE, 5)
	_crew(Vector3(-0.5, 0.1, -0.35), 0.7, Vector3(0.3, 1.0, 0.35))


func _trebuchet() -> void:
	_platform(0.9)
	for s: float in [-1.0, 1.0]:
		k.box(Vector3(s * 0.3, 0.16, 0), Vector3(0.12, 0.12, 1.4), OAK.darkened(0.15), WOOD)
		_limb(Vector3(s * 0.3, 0.2, 0.55), Vector3(s * 0.2, 1.5, 0), 0.055, 0.045, OAK, WOOD)
		_limb(Vector3(s * 0.3, 0.2, -0.55), Vector3(s * 0.2, 1.5, 0), 0.055, 0.045, OAK, WOOD)
		_limb(Vector3(s * 0.27, 0.62, 0.37), Vector3(s * 0.27, 0.62, -0.37), 0.035, 0.035, OAK, WOOD)
	k.box(Vector3(0, 0.16, 0.6), Vector3(0.7, 0.1, 0.1), OAK, WOOD)
	k.box(Vector3(0, 0.16, -0.6), Vector3(0.7, 0.1, 0.1), OAK, WOOD)
	k.tube(Vector3(-0.28, 1.5, 0), Vector3(0.28, 1.5, 0), 0.05, 0.05, 6, IRON, PLATE)
	# Cocked: the counterweight up at the front, the long arm down at the back.
	var arm := Vector3(0, 0.55, 0.62).normalized()
	k.tube(Vector3(0, 1.5, 0) - arm * 1.45, Vector3(0, 1.5, 0) + arm * 0.55, 0.035, 0.07, 5, OAK.lightened(0.1), WOOD)
	k.box(Vector3(0, 1.62, 0.42), Vector3(0.34, 0.4, 0.34), pal.main, WOOD, 0.85)
	k.box(Vector3(0, 1.84, 0.42), Vector3(0.3, 0.06, 0.3), Color(0.6, 0.57, 0.52), LEAD)
	var tip := Vector3(0, 1.5, 0) - arm * 1.42
	_limb(tip, Vector3(0, 0.3, -0.3), 0.018, 0.018, Color(0.85, 0.76, 0.55), HAIR)
	k.ball(Vector3(0, 0.3, -0.26), 0.12, Color(0.7, 0.68, 0.64), LEAD, Vector3.ONE, 5)
	_crew(Vector3(0.56, 0.1, -0.4), -0.6, Vector3(0.24, 0.9, 0.35))
