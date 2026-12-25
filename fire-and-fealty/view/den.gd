class_name Den
extends RefCounted
## The room the table stands in: somebody's front room, one evening in June 1986, with the big light off.
##
## One unit is about two centimetres. Everything is built against one of the four walls, in that wall's own terms: x runs
## to the right as you face it, y up from the carpet, and z out into the room.

## What is on textures/room.webp, in order: tools/make_room.py paints it.
enum { WALLPAPER, PINE, CARPET, ARTEX, VENEER, BRUSHED, TELLY, RECORDER, HIFI, SPEAKER, BOOKS, BOXES,
	TAPES, RECORDS, SUNSET, METAL, SPACE, KEYBOARD, CABINET, ARCADE, CORD, DUSK, CURTAINS, SHADE,
	CUBE, MAGAZINE, CASSETTE, STEREO, COLA, CRISPS, DARTBOARD, TELEPHONE, CALENDAR, SLEEVE, PLASTIC, CORKBOARD }

const SHEET := "res://textures/room.webp"
const GLOOM := Color(0.17, 0.14, 0.165)
const HALF := 126.0       # from the middle of the room to each wall: further than the camera ever backs off, and then a sideboard
const FLOOR := -37.0
const TALL := 118.0
const DADO := 46.0        # how high the pine goes
const WHOLE := Rect2(0, 0, 1, 1)

## The lamps: where, what colour, and how far off they are half as bright. The middle of the table is the origin.
const LAMPS := [
	[Vector3(0, 52, 0), Color(0.92, 0.76, 0.56), 74.0],          # over the table
	[Vector3(-104, 34, -102), Color(1.35, 0.8, 0.38), 46.0],     # the standard lamp in the corner
	[Vector3(-7, 10, -86), Color(0.42, 0.62, 0.95), 36.0],       # the telly
	[Vector3(82, 14, -84), Color(1.0, 0.25, 0.85), 30.0],        # the arcade machine
	[Vector3(-116, 30, 0), Color(0.6, 0.36, 0.7), 44.0],         # the last of the daylight
	[Vector3(-104, 6, -82), Color(1.2, 0.2, 0.1), 13.0],         # the lava lamp
	[Vector3(104, 24, 112), Color(1.0, 0.68, 0.36), 34.0],       # the hall, through the crack of the door
	[Vector3(20, 40, 60), Color(0.5, 0.36, 0.28), 60.0],         # what comes back off the ceiling
]

var _k := MeshKit.new()     # what the lamps fall on
var _g := MeshKit.new()     # what shines by itself
var _table: Vector2         # half the size of the table top


## `table`: half the size of the table top. The room is built round the origin, with the table top at y = 0.
static func build(table: Vector2) -> Node3D:
	var den := Den.new()
	den._table = table
	den._shell()
	den._north()
	den._east()
	den._south()
	den._west()
	var paint := ShaderMaterial.new()
	paint.shader = load("res://shaders/room.gdshader")
	MeshKit.dress(paint, SHEET, 6)
	var at := PackedColorArray()
	var hues := PackedColorArray()
	for l: Array in LAMPS:
		at.append(Color(l[0].x, l[0].y, l[0].z, l[2]))
		hues.append(l[1])
	paint.set_shader_parameter("lamps", at)
	paint.set_shader_parameter("hues", hues)
	paint.set_shader_parameter("gloom", GLOOM)
	paint.set_shader_parameter("table_half", table)
	paint.set_shader_parameter("room", Vector2(HALF, -FLOOR))
	var lamplit := paint.duplicate()
	lamplit.set_shader_parameter("glow", 1.0)
	var out := Node3D.new()
	out.name = "Den"
	for pair: Array in [[den._k, paint], [den._g, lamplit]]:
		var m := MeshInstance3D.new()
		m.mesh = pair[0].mesh()
		m.material_override = pair[1]
		out.add_child(m)
	return out


# ---------------------------------------------------------------- ways of building

## Faces one of the walls: 0 the far one, then clockwise seen from above.
func _face(wall: int) -> void:
	var turn := Basis(Vector3.UP, -PI / 2 * wall)
	_k.transform = Transform3D(turn, turn * Vector3(0, 0, -HALF) + Vector3(0, FLOOR, 0))
	_g.transform = _k.transform


## A box from corner to corner. `size`: how much of the room one square of its surface covers.
func _case(a: Vector3, b: Vector3, col: Color, cell: int, size := 44.0, edge := 0.4, k := _k) -> void:
	k.block((a + b) * 0.5, b - a, col, cell, Basis.IDENTITY, edge, size, 1, 0.0, 0, 1.0)


## A picture on something's front.
func _front(x0: float, y0: float, x1: float, y1: float, z: float, cell: int, k := _k, col := Color.WHITE) -> void:
	k.quad(Vector3(x0, y0, z), Vector3(x0, y1, z), Vector3(x1, y1, z), Vector3(x1, y0, z), col, cell, col, WHOLE)


## Something flat hung on the wall, in a frame or as thick as card.
func _hang(x: float, y: float, w: float, h: float, cell: int, thick := 0.5, col := Color(0.9, 0.88, 0.84)) -> void:
	_case(Vector3(x - w * 0.5, y, 0), Vector3(x + w * 0.5, y + h, thick), col, PLASTIC, 40.0, 0.1)
	_front(x - w * 0.5 + 0.2, y + 0.2, x + w * 0.5 - 0.2, y + h - 0.2, thick + 0.08, cell)


# ---------------------------------------------------------------- walls, floor and ceiling

func _shell() -> void:
	var n := 18
	var s := HALF * 2 / n
	for i in n:
		for j in n:
			var a := Vector3(-HALF + i * s, 0, -HALF + j * s)
			for floor_: bool in [true, false]:
				var y := Vector3(0, FLOOR if floor_ else FLOOR + TALL, 0)
				var q: Array[Vector3] = [a + y, a + y + Vector3(s, 0, 0), a + y + Vector3(s, 0, s), a + y + Vector3(0, 0, s)]
				if not floor_:
					q.reverse()
				_k.sprawl(q, Color(1.25, 1.2, 1.15) if floor_ else Color(0.8, 0.78, 0.76), CARPET if floor_ else ARTEX, 62.0 if floor_ else 50.0)
	for wall in 4:
		_face(wall)
		for i in n:
			var x0 := -HALF + i * s
			for band: Array in [[0.0, DADO * 0.5, PINE, 26.0], [DADO * 0.5, DADO, PINE, 26.0], [DADO, 80.0, WALLPAPER, 54.0], [80.0, TALL, WALLPAPER, 54.0]]:
				_k.panel(Vector3(x0, band[0], 0), Vector3(x0, band[1], 0), Vector3(x0 + s, band[1], 0), Vector3(x0 + s, band[0], 0), Color(1.1, 1.08, 1.05), band[2], Color(1.1, 1.08, 1.05), Vector2(x0, -band[1]) / band[3], band[3])
		var hair := 0.07 * wall      # so that no two of them meet level in a corner
		_case(Vector3(-HALF + 0.4 + hair, 0.1 - hair, -0.6 - hair), Vector3(HALF - 0.4 - hair, 4.4 + hair, 1.0 + hair), Color(1.0, 0.95, 0.9), VENEER)
		_case(Vector3(-HALF + 0.4 + hair, DADO + hair, -0.8 - hair), Vector3(HALF - 0.4 - hair, DADO + 2.6 + hair, 1.6 + hair), Color(1.25, 1.15, 1.0), VENEER, 44.0, 0.6)
	# The table's legs.
	_k.transform = Transform3D.IDENTITY
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var at := Vector3(x * (_table.x - 3), FLOOR, z * (_table.y - 3))
			_case(at - Vector3(1.8, 0, 1.8), at + Vector3(1.8, 36, 1.8), Color.WHITE, VENEER)


# ---------------------------------------------------------------- the telly wall

func _north() -> void:
	_face(0)
	_sideboard(-72, 50, 30, 26)
	_front(-70, 5, -34, 26, 26.12, TAPES)
	_front(24, 5, 48, 26, 26.12, RECORDS)
	for x: float in [-31.0, -4.0]:
		_case(Vector3(x, 5, 24), Vector3(x + 25, 27, 26.6), Color(1.15, 1.05, 0.95), VENEER, 40.0)
		_case(Vector3(x + 11, 19, 26), Vector3(x + 14, 20.2, 28), Color(1.0, 0.86, 0.5), BRUSHED)
	_telly(-26, 30, 42, 31)
	# The recorder, with two tapes on it, and the puzzle nobody has finished.
	_case(Vector3(-60, 30, 5), Vector3(-32, 38, 25), Color(0.28, 0.28, 0.3), PLASTIC)
	_front(-60, 30.2, -32, 37.8, 25.1, RECORDER, _g, Color(0.75, 0.75, 0.75))
	_case(Vector3(-57, 38, 10), Vector3(-45, 40.4, 20), Color(0.2, 0.2, 0.22), PLASTIC)
	_case(Vector3(-56, 40.4, 11), Vector3(-44, 42.8, 21), Color(0.75, 0.2, 0.18), PLASTIC)
	_k.block(Vector3(-37, 41, 15), Vector3(6, 6, 6), Color(0.2, 0.2, 0.2), PLASTIC, Basis(Vector3.UP, 0.6), 0.2, 6.0)
	_cube(Vector3(-37, 41, 15), 6.0, 0.6)
	# The home computer, pulled out in front of the telly, and the tape recorder it loads from.
	_wedge(-24, 30, 26, 10)
	_case(Vector3(4, 30, 21), Vector3(13, 32.4, 30), Color(0.22, 0.22, 0.24), PLASTIC)
	_k.quad(Vector3(4.4, 32.5, 29.6), Vector3(4.4, 32.5, 21.4), Vector3(12.6, 32.5, 21.4), Vector3(12.6, 32.5, 29.6), Color.WHITE, CASSETTE, Color.WHITE, WHOLE)
	_case(Vector3(15.5, 30, 22), Vector3(20.5, 32, 28), Color(0.15, 0.15, 0.16), PLASTIC)
	_k.tube(Vector3(18, 32, 25), Vector3(18.7, 38, 25.4), 0.5, 0.45, 8, Color(0.16, 0.16, 0.17), PLASTIC)
	_k.ball(Vector3(18.8, 38.6, 25.4), 1.3, Color(1.1, 0.12, 0.1), PLASTIC, Vector3.ONE, 10, 0.7, 6)
	# Hi-fi: a stack, a turntable, and two speakers as big as a child.
	_case(Vector3(23, 30, 4), Vector3(47, 54, 24), Color(0.3, 0.3, 0.32), PLASTIC)
	_front(23.2, 30.2, 46.8, 53.8, 24.1, HIFI, _g, Color(0.8, 0.8, 0.8))
	_case(Vector3(22.4, 54, 3), Vector3(47.6, 57.6, 24.6), Color(1.0, 0.95, 0.9), VENEER)
	_k.column(Vector3(34, 57.6, 13.6), 0.7, 8.6, 8.6, 20, Color(0.16, 0.16, 0.17), PLASTIC, Color(0.2, 0.2, 0.22), 30.0, true)
	_k.column(Vector3(34, 58.3, 13.6), 0.1, 2.8, 2.8, 14, Color(1, 0.4, 0.3), PLASTIC, Color(1.1, 0.45, 0.3), 30.0, true)
	_k.tube(Vector3(44.5, 59, 7), Vector3(38.6, 59, 18), 0.35, 0.3, 6, Color(1.2, 1.2, 1.25), BRUSHED)
	for x: float in [-91.0, 55.0]:
		_case(Vector3(x, 0, 3), Vector3(x + 17, 38, 21), Color(0.95, 0.9, 0.86), VENEER, 36.0)
		_front(x + 0.8, 0.8, x + 16.2, 37.2, 21.1, SPEAKER)
	_hang(-52, 53, 34, 34, SUNSET)
	_hang(68, 52, 34, 34, METAL)
	_arcade_machine(90)
	_standard_lamp(Vector3(-104, 0, 24))


func _sideboard(x0: float, x1: float, tall: float, deep: float) -> void:
	_case(Vector3(x0, 3, 0.6), Vector3(x1, tall - 1, deep), Color(1.05, 0.98, 0.92), VENEER)
	_case(Vector3(x0 - 1, tall - 2, 1), Vector3(x1 + 1, tall, deep + 1), Color(1.25, 1.15, 1.05), VENEER)
	for x: float in [x0 + 4, x1 - 4]:
		_case(Vector3(x - 1.4, -0.4, deep - 5), Vector3(x + 1.4, 4, deep - 2), Color(0.6, 0.55, 0.5), VENEER)


func _telly(x: float, y: float, w: float, h: float) -> void:
	_case(Vector3(x, y, 3), Vector3(x + w, y + h, 21), Color(1.1, 1.0, 0.92), VENEER, 40.0, 0.8)
	_case(Vector3(x + 1.2, y + 1.2, 20), Vector3(x + w - 1.2, y + h - 1.2, 21.8), Color(0.15, 0.14, 0.15), PLASTIC)
	# The glass bulges.
	var sx := x + 3.0
	var sw := w - 13.0
	var n := 5
	for i in n:
		for j in n:
			var at := func(u: float, v: float) -> Vector3: return Vector3(sx + sw * u, y + 3.2 + (h - 6.4) * v, 22.0 + 1.5 * (1.0 - pow(u * 2 - 1, 2)) * (1.0 - pow(v * 2 - 1, 2)))
			var a := Vector2(i, j) / n
			var b := Vector2(i + 1, j + 1) / n
			_g.quad(at.call(a.x, a.y), at.call(a.x, b.y), at.call(b.x, b.y), at.call(b.x, a.y), Color(1.5, 1.5, 1.5), TELLY, Color(1.5, 1.5, 1.5), Rect2(a.x, 1.0 - b.y, 1.0 / n, 1.0 / n))
	for i in 2:
		_k.column_out(Vector3(x + w - 5.4, y + h - 7.0 - i * 7.0, 21.8), 1.6, 2.4, 14, Color(0.9, 0.9, 0.95), BRUSHED)
	for i in 5:
		_case(Vector3(x + w - 8.4, y + 4 + i * 2.0, 21.8), Vector3(x + w - 2.6, y + 5.1 + i * 2.0, 22.3), Color(0.5, 0.5, 0.54), BRUSHED, 40.0, 0.1)
	# Rabbit's ears.
	var ears := Vector3(x + w * 0.5, y + h, 11)
	_k.column(ears, 1.6, 3.4, 2.2, 12, Color(0.18, 0.18, 0.2), PLASTIC, Color(0.24, 0.24, 0.26), 30.0, true)
	for s: float in [-1.0, 1.0]:
		_k.tube(ears + Vector3(s, 1.2, 0), ears + Vector3(s * 13, 24, -2), 0.34, 0.26, 6, Color(1.3, 1.3, 1.35), BRUSHED)


## A home computer: a wedge with the keys on its slope.
func _wedge(x: float, y: float, w: float, d: float) -> void:
	var z := 23.0
	var p: Array[Vector3] = [Vector3(x, y, z + d), Vector3(x, y + 1.2, z + d), Vector3(x, y + 3.4, z), Vector3(x, y, z)]
	var r := Vector3(w, 0, 0)
	var beige := Color(0.95, 0.88, 0.74)
	_k.quad(p[1], p[2], p[2] + r, p[1] + r, Color.WHITE, KEYBOARD, Color.WHITE, WHOLE)
	_k.quad(p[0], p[1], p[1] + r, p[0] + r, beige * 0.8, PLASTIC)
	_k.quad(p[3], p[2], p[1], p[0], beige * 0.7, PLASTIC)
	_k.quad(p[0] + r, p[1] + r, p[2] + r, p[3] + r, beige * 0.7, PLASTIC)


func _cube(at: Vector3, s: float, turn: float) -> void:
	var b := Basis(Vector3.UP, turn)
	var h := s * 0.5 + 0.06
	var e := s * 0.48
	for i in 4:
		var f := b * Basis(Vector3.UP, i * PI / 2)
		_k.quad(at + f * Vector3(-e, -e, h), at + f * Vector3(-e, e, h), at + f * Vector3(e, e, h), at + f * Vector3(e, -e, h), Color.WHITE, CUBE, Color.WHITE, [WHOLE, Rect2(0, 0, 0.667, 1), Rect2(0.333, 0, 0.667, 1), WHOLE][i])
	_k.quad(at + b * Vector3(-e, h, e), at + b * Vector3(-e, h, -e), at + b * Vector3(e, h, -e), at + b * Vector3(e, h, e), Color.WHITE, CUBE, Color.WHITE, WHOLE)


func _arcade_machine(x: float) -> void:
	var w := 30.0
	# Its side, as seen from the right: a slab with a waist.
	var shape: Array[Vector2] = [Vector2(2, 0), Vector2(2, 92), Vector2(27, 92), Vector2(29, 80), Vector2(20, 76), Vector2(17, 52), Vector2(33, 45), Vector2(33, 40), Vector2(28, 36), Vector2(28, 0)]
	for side: float in [0.0, 1.0]:
		var flat := PackedVector2Array(shape)
		var idx := Geometry2D.triangulate_polygon(flat)
		var out := Vector3.RIGHT if side else Vector3.LEFT
		for i in range(0, idx.size(), 3):
			var q: Array[Vector3] = []
			for j in 3:
				q.append(Vector3(x + w * side, flat[idx[i + j]].y, flat[idx[i + j]].x))
			if (q[2] - q[0]).cross(q[1] - q[0]).dot(out) < 0:
				q.reverse()
			for p in q:
				_k.vert(p, out, Color(1.5, 1.5, 1.5), CABINET, Vector2(p.z / 34.0 if side < 0.5 else 1.0 - p.z / 34.0, 1.0 - p.y / 92.0))
	var black := Color(0.13, 0.12, 0.14)
	for i in range(1, shape.size() - 1):
		var a := shape[i]
		var b := shape[i + 1]
		if i == 4:      # the glass
			_k.quad(Vector3(x, b.y, b.x), Vector3(x, a.y, a.x), Vector3(x + w, a.y, a.x), Vector3(x + w, b.y, b.x), black, PLASTIC)
			_g.quad(Vector3(x + 3, b.y + 2, b.x + 0.5), Vector3(x + 3, a.y - 2, a.x + 0.1), Vector3(x + w - 3, a.y - 2, a.x + 0.1), Vector3(x + w - 3, b.y + 2, b.x + 0.5), Color(1.5, 1.5, 1.5), ARCADE, Color(1.5, 1.5, 1.5), WHOLE)
		elif i == 2:    # the name, lit from behind
			_g.quad(Vector3(x, b.y, b.x), Vector3(x, a.y, a.x), Vector3(x + w, a.y, a.x), Vector3(x + w, b.y, b.x), Color(1.6, 1.6, 1.6), CABINET, Color(1.6, 1.6, 1.6), Rect2(0, 0.06, 1, 0.3))
		else:
			_k.quad(Vector3(x, b.y, b.x), Vector3(x, a.y, a.x), Vector3(x + w, a.y, a.x), Vector3(x + w, b.y, b.x), black, PLASTIC)
	for i in 4:
		var at := Vector3(x + 7 + i * 5, 49.4, 24.5) if i else Vector3(x + 5, 50, 23)
		_k.tube(at, at + Vector3(0, 1.4 if i else 4.0, 0), 1.0 if i else 0.4, 1.0 if i else 0.4, 10, [Color(1, 1, 1), Color(1.3, 0.2, 0.15), Color(1.2, 1.0, 0.2), Color(0.2, 0.5, 1.3)][i], PLASTIC)
	_k.ball(Vector3(x + 5, 54.6, 23), 1.3, Color(1.3, 0.15, 0.12), PLASTIC, Vector3.ONE, 10, 0.7, 6)
	for i in 2:
		_g.quad(Vector3(x + 8 + i * 8, 24, 28.2), Vector3(x + 8 + i * 8, 29, 28.2), Vector3(x + 13 + i * 8, 29, 28.2), Vector3(x + 13 + i * 8, 24, 28.2), Color(1.5, 0.35, 0.15), PLASTIC)


func _standard_lamp(at: Vector3) -> void:
	_k.column(at, 1.6, 8.0, 7.0, 18, Color(0.9, 0.7, 0.4), BRUSHED, Color(1.1, 0.86, 0.5), 30.0, true)
	_k.column(at + Vector3(0, 1.6, 0), 60, 0.9, 0.8, 10, Color(1.0, 0.95, 0.9), VENEER, Color(1.1, 1.0, 0.95), 20.0)
	_g.column(at + Vector3(0, 56, 0), 22, 14.0, 8.0, 22, Color(1.35, 1.35, 1.35), SHADE, Color(1.5, 1.5, 1.5), 22.0, false, 2.0)
	# The inside of the shade, for looking up into.
	for i in 22:
		var a := i * TAU / 22
		var b := (i + 1) * TAU / 22
		var p := func(t: float, r: float, y: float) -> Vector3: return at + Vector3(cos(t) * r, y, sin(t) * r)
		_g.quad(p.call(b, 13.9, 56), p.call(b, 7.9, 78), p.call(a, 7.9, 78), p.call(a, 13.9, 56), Color(1.7, 1.5, 1.2), PLASTIC)


# ---------------------------------------------------------------- the sofa wall

func _east() -> void:
	_face(1)
	var brown := Color(1.1, 1.0, 0.95)
	for i in 3:
		var x := -46.0 + i * 30.0
		_k.block(Vector3(x + 15, 13, 25), Vector3(29.4, 11, 32), brown * 1.05, CORD, Basis.IDENTITY, 2.2, 30.0)
		_k.block(Vector3(x + 15, 29, 11), Vector3(29.4, 26, 13), brown, CORD, Basis(Vector3.RIGHT, -0.16), 3.0, 30.0)
	for x: float in [-55.0, 43.0]:
		_k.block(Vector3(x + 6, 13, 21), Vector3(12, 26, 40), brown * 0.95, CORD, Basis.IDENTITY, 3.2, 30.0)
	_case(Vector3(-54, 0, 4), Vector3(54, 7, 38), Color(0.5, 0.42, 0.38), CORD)
	for c: Array in [[-34.0, Color(1.3, 0.75, 0.2), 0.25], [30.0, Color(0.25, 0.75, 0.75), -0.3]]:
		_k.block(Vector3(c[0], 26, 22), Vector3(17, 17, 5), c[1], PLASTIC, Basis(Vector3.FORWARD, c[2]) * Basis(Vector3.RIGHT, -0.35), 2.2, 30.0)
	_hang(-34, 54, 30, 30, SPACE)
	_hang(8, 52, 42, 32, CORKBOARD, 1.0, Color(0.8, 0.55, 0.3))
	# Dartboard, in its cupboard's place, and three darts.
	_k.transform = _k.transform * Transform3D(Basis.IDENTITY, Vector3(58, 72, 0))
	var n := 24
	for i in n:
		var a := i * TAU / n
		var b := (i + 1) * TAU / n
		for q: Vector2 in [Vector2.ZERO, Vector2.from_angle(b), Vector2.from_angle(a)]:
			_k.vert(Vector3(q.x * 14, q.y * 14, 1.8), Vector3.BACK, Color(1.1, 1.1, 1.1), DARTBOARD, Vector2(0.5 + q.x * 0.49, 0.5 - q.y * 0.49))
		var pa := Vector3(cos(a), sin(a), 0) * 14
		var pb := Vector3(cos(b), sin(b), 0) * 14
		_k.quad(pb, pb + Vector3(0, 0, 1.8), pa + Vector3(0, 0, 1.8), pa, Color(0.15, 0.14, 0.14), PLASTIC)
	for d: Vector2 in [Vector2(0.6, 7.4), Vector2(2.2, 6.6), Vector2(-7, -3)]:
		_k.tube(Vector3(d.x, d.y, 1.8), Vector3(d.x, d.y - 0.4, 5.4), 0.2, 0.34, 6, Color(1.2, 1.1, 0.7), BRUSHED)
		_k.tube(Vector3(d.x, d.y - 0.4, 5.4), Vector3(d.x, d.y - 0.8, 8.2), 0.9, 0.7, 4, Color(1.2, 0.2, 0.2), PLASTIC)
	_face(1)
	_bookcase(72, 116, [BOXES, BOOKS, TAPES, BOXES], 5)
	_blaster(Vector3(94, 96.5, 9))


func _bookcase(x0: float, x1: float, shelves: Array, seed_value: int) -> void:
	var deep := 17.0
	var tall := 24.0
	_case(Vector3(x0 + 0.5, 0.2, 0.4), Vector3(x1 - 0.5, 95.5, 1.4), Color(0.7, 0.64, 0.6), VENEER)
	for x: float in [x0, x1 - 1.6]:
		_case(Vector3(x, 0, 0.2), Vector3(x + 1.6, 96, deep), Color(1.05, 1.0, 0.95), VENEER)
	for i in shelves.size() + 1:
		_case(Vector3(x0 + 1.4, i * tall - 0.8 + 0.9 * float(i == 0), 0.6), Vector3(x1 - 1.4, i * tall + 0.9 - 0.5 * float(i == shelves.size()), deep - 0.3), Color(1.2, 1.12, 1.05), VENEER)
	for i in shelves.size():
		var y := i * tall + 0.9
		var full := 0.62 + 0.3 * fposmod(seed_value * 0.37 + i * 0.29, 1.0)
		var w := (x1 - x0 - 3.2) * full
		var high := tall - 4.0
		var x := x0 + 1.6 if i % 2 else x1 - 1.6 - w
		_case(Vector3(x, y, 2), Vector3(x + w, y + high * 0.84, deep - 3.4), Color(0.4, 0.36, 0.34), PLASTIC)
		# Two squares of the picture side by side, or the books would be as wide as boxes.
		var half := w * 0.5
		for j in 2:
			_front(x + half * j, y, x + half * (j + 1), y + high * 0.9, deep - 3.2 + j * 0.5, shelves[(i + j) % shelves.size()])


func _blaster(at: Vector3) -> void:
	var silver := Color(1.05, 1.05, 1.1)
	_case(at + Vector3(-17, 0, -5), at + Vector3(17, 15, 5), silver, BRUSHED, 40.0, 1.0)
	for s: float in [-1.0, 1.0]:
		var x := at.x + s * 11.0
		_front(x - 5, at.y + 0.6, x + 5, at.y + 14.4, at.z + 5.1, SPEAKER)
	_front(at.x - 5, at.y + 1, at.x + 5, at.y + 7.6, at.z + 5.1, CASSETTE)
	_front(at.x - 5, at.y + 9, at.x + 5, at.y + 14, at.z + 5.1, HIFI, _g, Color(0.8, 0.8, 0.8))
	for s: float in [-1.0, 1.0]:
		_k.tube(at + Vector3(s * 14, 14.6, 0), at + Vector3(s * 14, 20, 0), 0.6, 0.6, 8, silver, BRUSHED)
	_k.tube(at + Vector3(-14.5, 20, 0), at + Vector3(14.5, 20, 0), 0.8, 0.8, 8, Color(0.2, 0.2, 0.22), PLASTIC)


# ---------------------------------------------------------------- the door

func _south() -> void:
	_face(2)
	var white := Color(1.0, 0.96, 0.88)
	_case(Vector3(-104, 0, 0), Vector3(-60, 90, 1.2), white, PLASTIC)
	_case(Vector3(-101, 0, 0.6), Vector3(-63, 87, 2.4), white * 0.92, PLASTIC, 44.0, 0.2)
	for x: float in [-97.0, -80.0]:
		for y: Vector2 in [Vector2(8, 36), Vector2(44, 80)]:
			_case(Vector3(x, y.x, 2.0), Vector3(x + 13, y.y, 3.3), white * 1.05, PLASTIC, 44.0, 0.8)
	_k.tube(Vector3(-67, 41, 2.4), Vector3(-67, 41, 5.6), 0.7, 0.7, 8, Color(1.3, 1.05, 0.6), BRUSHED)
	_k.ball(Vector3(-67, 41, 6.4), 1.9, Color(1.4, 1.1, 0.6), BRUSHED, Vector3(1, 1, 0.8), 12, 0.7, 7)
	_g.quad(Vector3(-103.6, 0, 1.4), Vector3(-103.6, 87, 1.4), Vector3(-101.2, 87, 1.4), Vector3(-101.2, 0, 1.4), Color(1.5, 1.2, 0.7), PLASTIC)     # the hall light
	_case(Vector3(-54, 50, 0), Vector3(-49, 56, 0.7), white, PLASTIC)
	_case(Vector3(-52.2, 52, 0.7), Vector3(-50.8, 54, 1.2), white * 1.1, PLASTIC)
	# The telephone, on the wall where the whole house could listen.
	_case(Vector3(-42, 52, 0), Vector3(-28, 72, 5), Color(0.86, 0.78, 0.62), PLASTIC, 44.0, 1.0)
	_front(-41, 53, -29, 65, 5.1, TELEPHONE)
	_k.block(Vector3(-35, 69.5, 7), Vector3(17, 3.6, 3.6), Color(0.92, 0.84, 0.68), PLASTIC, Basis.IDENTITY, 1.0, 40.0)
	for s: float in [-1.0, 1.0]:
		_k.block(Vector3(-35 + s * 6.8, 68.6, 6.4), Vector3(4.4, 4.8, 5.0), Color(0.92, 0.84, 0.68), PLASTIC, Basis.IDENTITY, 1.0, 40.0)
	var last := Vector3(-43, 67, 6)
	for i in 29:       # its curly lead
		var t := (i + 1) / 29.0
		var p := Vector3(lerpf(-43, -40, t) + cos(i * 1.6) * 0.7, 67 - 25 * sin(t * PI) - 13 * t, 5 - 3 * t + sin(i * 1.6) * 0.7)
		_k.tube(last, p, 0.34, 0.34, 5, Color(0.9, 0.82, 0.66), PLASTIC, 1.0, false)
		last = p
	_hang(-10, 54, 22, 30, CALENDAR)
	_hang(24, 52, 34, 34, SLEEVE)
	# Games that wouldn't fit on the shelves, and the beanbag.
	_case(Vector3(14, 0, 4), Vector3(38, 22, 24), Color(0.6, 0.2, 0.18), PLASTIC)
	_front(13.8, 0.2, 38.2, 22, 24.2, BOXES)
	_k.ball(Vector3(-12, 8, 30), 17, Color(1.25, 0.42, 0.14), PLASTIC, Vector3(1.05, 0.66, 1.0), 16, 0.5, 9)
	_k.ball(Vector3(-12, 17, 22), 11, Color(1.2, 0.4, 0.13), PLASTIC, Vector3(1.05, 0.9, 0.8), 14, 0.7, 8)
	_bookcase(48, 110, [RECORDS, BOOKS, BOXES, BOOKS], 9)


# ---------------------------------------------------------------- the window

func _west() -> void:
	_face(3)
	var white := Color(1.05, 1.02, 0.96)
	_g.quad(Vector3(-36, 42, 0.4), Vector3(-36, 92, 0.4), Vector3(36, 92, 0.4), Vector3(36, 42, 0.4), Color(1.1, 1.1, 1.1), DUSK, Color(1.1, 1.1, 1.1), WHOLE)
	for x: float in [-37.0, -12.0, 12.0, 37.0]:
		_case(Vector3(x - 1.2, 41, -0.3), Vector3(x + 1.2, 93.4, 2.2), white, PLASTIC)
	for y: float in [41.0, 74.0, 92.0]:
		_case(Vector3(-37.8, y - 1.2, -0.6), Vector3(37.8, y + 1.2, 1.9), white, PLASTIC)
	_case(Vector3(-40, 38, -0.9), Vector3(40, 40.4, 6), white, PLASTIC)
	# Curtains, hanging in folds.
	for s: float in [-1.0, 1.0]:
		var n := 14
		for i in n:
			var at := func(j: int, y: float) -> Vector3:
				var t := float(j) / n
				return Vector3(s * lerpf(31, 58, t), y, 5.0 + 1.6 * sin(t * 26.0) * (1.0 if y < 60 else 0.7))
			var a := i if s > 0 else i + 1
			var b := i + 1 if s > 0 else i
			var q: Array = [at.call(a, 8), at.call(a, 97), at.call(b, 97), at.call(b, 8)]
			_k.quad(q[0], q[1], q[2], q[3], Color(1.1, 1.05, 1.0), CURTAINS, Color(1.1, 1.05, 1.0), Rect2((i % 4) * 0.25, 0, 0.25, 1))
	_k.tube(Vector3(-62, 98, 5), Vector3(62, 98, 5), 1.0, 1.0, 10, Color(1.3, 1.0, 0.55), BRUSHED)
	for i in 14:       # the radiator
		_case(Vector3(-31 + i * 4.5, 7, 1.6), Vector3(-31 + i * 4.5 + 4, 33, 4.6), white, PLASTIC, 44.0, 0.8)
	# A cactus on the sill, doing its best.
	_k.column(Vector3(20, 40.2, 3), 4.4, 1.9, 2.6, 12, Color(1.1, 0.5, 0.3), PLASTIC, Color(1.2, 0.55, 0.32), 30.0, true)
	_k.ball(Vector3(20, 48.6, 3), 3.2, Color(0.3, 0.6, 0.28), PLASTIC, Vector3(0.8, 1.35, 0.8), 10, 0.6, 8)
	# A nest of tables with the lava lamp on it.
	_case(Vector3(72, 21, 6), Vector3(96, 23, 30), Color(1.2, 1.1, 1.0), VENEER)
	for x: float in [73.0, 93.0]:
		for z: float in [7.0, 27.0]:
			_case(Vector3(x, 0, z), Vector3(x + 2, 21, z + 2), Color(1.0, 0.92, 0.85), VENEER)
	var lava := Vector3(84, 23, 18)
	_k.column(lava, 7, 4.4, 2.6, 16, Color(0.9, 0.9, 0.95), BRUSHED, Color(1.2, 1.2, 1.25), 30.0)
	_g.column(lava + Vector3(0, 7, 0), 15, 3.4, 1.9, 16, Color(1.5, 0.5, 0.08), PLASTIC, Color(1.2, 0.18, 0.06), 30.0)
	for b: Array in [[2.4, 9.5, 0.4], [1.9, 14.0, -0.3], [1.3, 18.4, 0.1]]:
		_g.ball(lava + Vector3(b[2], b[1], 1.2), b[0], Color(1.9, 1.0, 0.2), PLASTIC, Vector3(1, 1.2, 1), 12, 0.6, 7)
	_k.column(lava + Vector3(0, 22, 0), 4, 2.0, 1.2, 16, Color(0.9, 0.9, 0.95), BRUSHED, Color(1.2, 1.2, 1.25), 30.0, true)
	# A crate of records, front one facing out.
	_case(Vector3(-92, 0, 6), Vector3(-66, 20, 30), Color(1.0, 0.9, 0.8), VENEER, 30.0)
	_front(-91, 1, -67, 26, 30.6, SLEEVE)
	_case(Vector3(-91, 20, 8), Vector3(-67, 26, 30.4), Color(0.25, 0.2, 0.3), RECORDS, 26.0)
