class_name Camp
extends Node3D
## The old wartime camp on the holm, empty since 1945: a compound fenced with barbed
## wire on cranked posts, a guard tower with a searchlight at each corner, two Nissen
## huts (living quarters, and the mess where the research is done), the generator
## house, vegetable beds and a greenhouse, and the gate facing the rope bridge.
## The generator powers the searchlights and the huts' lights at night; keepers climb
## a tower's ladder to take its light (docs/DECISIONS.md, "The camp's power").
## Creatures come up the holm's beaches for it: the wire, the generator, the huts and the
## greenhouse can all be wrecked, and what's wrecked stops working until it's mended.

const FENCE_H := 2.3
const POST_EVERY := 2.6
const WIRES := 6
const GATE_W := 2.6
const TOWER_LEG := 1.05
const TOWER_DECK := 4.0
const HUT_R := 2.3
const HUT_LEN := 7.5
const WIRE := Color(0.32, 0.3, 0.28)

var searchlights: Array[Searchlight] = []
var generator: Generator
## The wind turbine on the knoll outside the wire, and the strings of lights it runs.
var turbine: WindTurbine
var lights_level := 0.0
var _bulbs: MultiMeshInstance3D
var _bulb_mat: StandardMaterial3D
var _string_lights: Array[OmniLight3D] = []
var _blink_t := 0.0
var _flick_t := 0.0
var _hut_lights: Array[OmniLight3D] = []
var _hut_windows: Array[StandardMaterial3D] = []
var towers: Array[Node3D] = []
var huts: Array[Node3D] = []
var greenhouse: Node3D
var beds: Array[Node3D] = []
var plots: Array[CampPlot] = []
var stove: HutStove
var mess: MessTable
var desk: ResearchDesk
## The camp's buildings by id ("quarters", "mess", "greenhouse"), as creatures see them.
var buildings := {}
var wire: Array[CampWire] = []
## The wire's posts: they can be snapped off (the kraken's arms), and a bay of wire comes
## down with each.
var posts: PostRow

## The camp's still parts, gathered while it's built and hung as one mesh for each kind
## of surface (`_thin`: wire and cable, too fine to cast a shadow worth drawing).
var _k := MeshKit.new()
var _thin := MeshKit.new()

const GREY_WOOD := Color(0.42, 0.39, 0.34)
const POST_WOOD := Color(0.36, 0.33, 0.29)
const DARK_IRON := Color(0.13, 0.13, 0.13)
const CAST := Color(0.8, 0.8, 0.77)
const OLIVE := Color(0.62, 0.72, 0.55)
const CREAM := Color(0.72, 0.68, 0.56)

func _ready() -> void:
	name = "Camp"
	add_to_group("camp_root")
	add_to_group("fog_lights")
	# Weathered boards, silvered rough-sawn posts, olive corrugated iron gone to rust,
	# tarred felt, red brick, board-marked concrete, sacking: the 1940s, after five years
	# of North Sea weather and nobody since.
	var c := Terrain.CAMP_C
	var h := Terrain.CAMP_HALF
	var corners := [Vector2(c.x - h.x, c.y - h.y), Vector2(c.x + h.x, c.y - h.y), Vector2(c.x + h.x, c.y + h.y), Vector2(c.x - h.x, c.y + h.y)]
	posts = _post_row()
	add_child(posts)
	for i in 4:
		_fence_side(corners[i], corners[(i + 1) % 4], i == 3)
	posts.done()
	generator = Generator.new()
	generator.position = _ground(Vector2(c.x + 8.6, c.y + 0.6))
	add_child(generator)
	for p in corners:
		_tower(p)
	_hut(Vector2(c.x - 4.6, c.y - 5.0), "Quarters")
	_hut(Vector2(c.x + 4.4, c.y - 5.0), "Mess")
	# The quarters' stove and the mess table, worked from in front of each hut.
	stove = HutStove.new()
	stove.position = _ground(Vector2(c.x - 4.6, c.y - 2.6))
	stove.pipe_top = huts[0].to_global(Vector3(HUT_LEN * 0.25, HUT_R + 0.85, HUT_PIPE_Z))
	stove.room = huts[0].get_node("Interior")
	add_child(stove)
	mess = MessTable.new()
	mess.position = _ground(Vector2(c.x + 4.4, c.y - 2.6))
	add_child(mess)
	desk = ResearchDesk.new()
	desk.position = _ground(Vector2(c.x + 6.4, c.y - 2.6))
	add_child(desk)
	for i in 3:
		_bed(Vector2(c.x - 5.0, c.y + 2.6 + float(i) * 2.0))
	_greenhouse(Vector2(c.x + 4.6, c.y + 4.9))
	_gate()
	_dress()
	turbine = WindTurbine.new()
	turbine.position = _ground(TURBINE_AT)
	add_child(turbine)
	turbine.struck.connect(_on_turbine_struck)
	_string_lights_round(corners)
	_k.finish(self)
	_thin.finish(self, {}, false)
	for part: Node3D in [stove, mess, desk]:
		Bake.fold(part)
	# What's in a building works only while it stands.
	stove.building = buildings["quarters"]
	mess.building = buildings["mess"]
	desk.building = buildings["mess"]
	plots[3].building = buildings["greenhouse"]

func _ground(p: Vector2) -> Vector3:
	return Vector3(p.x, Terrain.height_at(p.x, p.y), p.y)

# ---- the wire ----

# Where the posts of one side stand, in metres along it: one run of them, or two with the
# gate between.
func _post_runs(length: float, gate: bool) -> Array:
	var n := int(ceil(length / POST_EVERY))
	var runs: Array = []
	for ends: Vector2 in ([Vector2(0.0, (length - GATE_W) * 0.5), Vector2((length + GATE_W) * 0.5, length)] if gate else [Vector2(0.0, length)]):
		var at: Array[float] = [ends.x]
		for i in range(1, n):
			var s := length * float(i) / float(n)
			if s > ends.x + 0.4 and s < ends.y - 0.4:
				at.append(s)
		at.append(ends.y)
		runs.append(at)
	return runs

# One side of the compound: concrete posts with cranked tops (they lean out), six strands
# of barbed wire between them, and a solid body keepers can't pass. The west side leaves
# the gate. Every post stands on its own ground and the wire goes from post to post.
func _fence_side(from: Vector2, to: Vector2, gate: bool) -> void:
	var d := to - from
	var length := d.length()
	var dir := d / length
	var out := Vector2(dir.y, -dir.x)    # away from the compound's centre
	if out.dot(from - Terrain.CAMP_C) < 0.0:
		out = -out
	for at: Array[float] in _post_runs(length, gate):
		var s0 := at[0]
		var s1: float = at.back()
		var ids: Array[int] = []
		for i in at.size():
			var p := from + dir * at[i]
			ids.append(_fence_post(p, out))
			# Struts hold the end posts against the pull of the wire.
			if i == 0 or i == at.size() - 1:
				var along := dir if i == 0 else -dir
				var q := p + along * 1.15
				_k.timber("concrete", _ground(q) - Vector3(0.0, 0.15, 0.0), _ground(p) + Vector3(0.0, 1.55, 0.0), 0.09, 0.09, CAST.darkened(0.12), Vector3(out.x, 0.0, out.y), 0.012)
		# Strung in three heights, bay by bay: each can part on its own.
		var lines: Array = []
		for w in WIRES + 2:
			var lean := Vector3.ZERO
			var y := 0.25 + float(w) * (FENCE_H - 0.4) / float(WIRES - 1)
			if w >= WIRES:
				# The cranked tops carry two more strands, out over the ditch.
				lean = Vector3(out.x, 0.0, out.y) * (0.22 + 0.2 * float(w - WIRES))
				y = FENCE_H + 0.15 + 0.2 * float(w - WIRES)
			for i in at.size() - 1:
				if w % 3 == 0:
					if w == 0:
						lines.append([])
					lines[i].append(MeshKit.new())
				var line: MeshKit = lines[i].back()
				var pa := _ground(from + dir * at[i]) + Vector3(0.0, y, 0.0) + lean
				var pb := _ground(from + dir * at[i + 1]) + Vector3(0.0, y, 0.0) + lean
				var sag := 0.025 + 0.05 * absf(sin(float(i * 5 + w * 3)))
				line.hang("wire", pa, pb, sag, 0.008, WIRE, 4, 3)
				line.barbs("wire", pa, pb, sag, 0.19, WIRE.lightened(0.12))
		# Its body and health: creatures tear at it, keepers mend it.
		var a: Vector2 = from + dir * s0
		var b: Vector2 = from + dir * s1
		var run := CampWire.new((b - a).length(), FENCE_H)
		for bay: Array in lines:
			var hung: Array[Node3D] = []
			for line: MeshKit in bay:
				hung.append(line.finish(self, {}, false)["wire"])
			run.bays.append(hung)
		run.posts = posts
		run.post_ids = ids
		run.position = _ground((a + b) * 0.5)
		run.rotation.y = -atan2(dir.y, dir.x)
		add_child(run)
		wire.append(run)

func _fence_post(p: Vector2, out: Vector2) -> int:
	return posts.add(_ground(p), Vector3(out.x, 0.0, out.y), Basis(Vector3.UP, 0.05 * sin(p.x * 2.3 + p.y)) * Basis(Vector3.RIGHT, 0.02 * sin(p.x * 3.1 + p.y * 1.7)))

# A concrete post with a cranked top, staples where each strand is tied, damp and moss at
# its foot; and what's left when it's snapped: a jagged stump with its rods bent over.
func _post_row() -> PostRow:
	var elbow := Vector3(0.0, FENCE_H - 0.02, 0.0)
	var o := Vector3.BACK
	var tone := CAST.darkened(0.08)
	var k := MeshKit.new()
	k.timber("concrete", Vector3(0.0, -0.25, 0.0), elbow, 0.13, 0.13, tone, o, 0.018)
	k.timber("concrete", elbow - o * 0.02 - Vector3(0.0, 0.05, 0.0), elbow + o * 0.47 + Vector3(0.0, 0.42, 0.0), 0.1, 0.1, tone.darkened(0.05), o, 0.015)
	k.bevelled("concrete", Vector3(0.36, 0.14, 0.36), Vector3.ZERO, Color(0.5, 0.52, 0.42), Basis(Vector3.UP, 0.4), 0.03)
	for w in WIRES:
		k.box("concrete", Vector3(0.03, 0.03, 0.03), o * 0.06 + Vector3(0.0, 0.25 + float(w) * (FENCE_H - 0.4) / float(WIRES - 1), 0.0), WIRE.darkened(0.2))
	var s := MeshKit.new()
	s.timber("concrete", Vector3(0.0, -0.25, 0.0), Vector3(0.0, 0.34, 0.0), 0.13, 0.13, tone, o, 0.018)
	s.bevelled("concrete", Vector3(0.1, 0.16, 0.07), Vector3(0.015, 0.38, -0.02), tone.lightened(0.1), Basis(Vector3(1.0, 0.3, 0.6).normalized(), 0.5), 0.02)
	s.bevelled("concrete", Vector3(0.36, 0.14, 0.36), Vector3.ZERO, Color(0.5, 0.52, 0.42), Basis(Vector3.UP, 0.4), 0.03)
	for q: Vector2 in [Vector2(0.03, 0.03), Vector2(-0.03, 0.03), Vector2(0.03, -0.03)]:
		s.rod("concrete", Vector3(q.x, 0.3, q.y), Vector3(q.x * 2.4 + 0.05, 0.56, q.y * 2.0 - 0.06), 0.008, Color(0.35, 0.22, 0.15), 4)
	return PostRow.new(k, s, "concrete", FENCE_H, 0.09)

func _gate() -> void:
	# Two leaves of timber and wire on strap hinges, swung right back against the fence on
	# the inside and left there: clear of whoever's coming through, and solid.
	var g := Terrain.camp_gate()
	for sgn: float in [-1.0, 1.0]:
		var hinge := _ground(Vector2(g.x + 0.12, g.y + sgn * GATE_W * 0.5))
		var at := Transform3D(Basis(Vector3.UP, sgn * -2.92), hinge)
		_k.xf = at
		_thin.xf = at
		var w := GATE_W * 0.5 - 0.04
		var leaf := Geo.solid(self, Vector3(0.12, 2.1, w), Vector3.ZERO)
		leaf.name = "GateLeaf"
		leaf.transform = at * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.05, -sgn * w * 0.5))
		var z := func(t: float) -> float: return -sgn * (0.06 + (w - 0.06) * t)
		for t: float in [0.0, 1.0]:
			_k.timber("beam", Vector3(0.0, 0.08 + 0.02 * t, z.call(t)), Vector3(0.0, 2.02 - 0.03 * t, z.call(t)), 0.1, 0.08, GREY_WOOD, Vector3.RIGHT)
		for y: float in [0.16, 1.05, 1.92]:
			_k.timber("beam", Vector3(0.0, y, z.call(0.0)), Vector3(0.0, y - 0.03, z.call(1.0)), 0.09, 0.06, GREY_WOOD.darkened(0.08), Vector3.RIGHT)
		_k.timber("beam", Vector3(0.05, 0.2, z.call(0.02)), Vector3(0.05, 1.86, z.call(0.98)), 0.08, 0.035, GREY_WOOD.darkened(0.16), Vector3.RIGHT)
		for y: float in [0.16, 1.92]:
			_k.box("rust", Vector3(0.02, 0.05, 0.5), Vector3(0.05, y, z.call(0.18)), Color(0.6, 0.5, 0.45))
		for i in 9:
			var y := 0.28 + 0.19 * float(i)
			if i == 4:
				continue
			_thin.hang("wire", Vector3(0.0, y, z.call(0.0)), Vector3(0.0, y - 0.03, z.call(1.0)), 0.02, 0.007, WIRE, 3, 3)
			_thin.barbs("wire", Vector3(0.0, y, z.call(0.0)), Vector3(0.0, y - 0.03, z.call(1.0)), 0.02, 0.17, WIRE.lightened(0.12))
	_k.xf = Transform3D.IDENTITY
	_thin.xf = Transform3D.IDENTITY

# ---- dressing: what makes it a camp ----

## The flag, so it can stream and flap in the wind.
var _flag_holder: Node3D
var _flag_t := 0.0

func _dress() -> void:
	var c := Terrain.CAMP_C
	# Concrete paths: from the gate across the parade ground to the generator, and spurs
	# to the huts' fronts and the greenhouse door.
	_path(Vector2(c.x - 11.0, c.y), Vector2(c.x + 7.2, c.y), 1.5)
	_path(Vector2(c.x - 4.6, c.y), Vector2(c.x - 4.6, c.y - 2.7), 1.2)
	_path(Vector2(c.x + 4.4, c.y), Vector2(c.x + 4.4, c.y - 2.7), 1.2)
	_path(Vector2(c.x + 4.6, c.y), Vector2(c.x + 4.6, c.y + 3.0), 1.2)
	# Duckboards along the beds, laid against the mud.
	for i in 3:
		var at := _ground(Vector2(c.x - 1.0, c.y + 2.6 + float(i) * 2.0))
		for sx: float in [-0.17, 0.17]:
			_k.timber("beam", at + Vector3(sx, 0.02, -0.4), at + Vector3(sx, 0.02, 0.4), 0.06, 0.05, GREY_WOOD.darkened(0.25))
		for k in 6:
			_k.bevelled("beam", Vector3(0.5, 0.025, 0.1), at + Vector3(0.01 * float(k % 2), 0.06, -0.34 + float(k) * 0.135), GREY_WOOD.darkened(0.07 * float((k * 5 + i) % 3)), Basis(Vector3.UP, 0.03 * sin(float(k * 4 + i))), 0.006)
	_flagpole(_ground(Vector2(c.x - 1.6, c.y - 1.4)))
	_sign(_ground(Vector2(c.x - 12.3, c.y - 2.2)))
	# (Against the wire, with room to get by it to the tower.)
	_water_tank(_ground(Vector2(c.x + 10.2, c.y - 5.6)))
	for i in 5:
		var a := float(i) * 1.3
		_drum(_ground(Vector2(c.x + 9.2 + cos(a) * 0.55 * float(i % 3), c.y + 4.0 + sin(a) * 0.6 * float(i % 3))), i)
	_sandbags(Vector2(c.x + 10.25, c.y - 0.9), Vector2(c.x + 10.25, c.y + 2.1))
	_sandbags(Vector2(c.x + 7.2, c.y + 2.45), Vector2(c.x + 10.1, c.y + 2.45))
	_coal_bunker(_ground(Vector2(c.x - 9.9, c.y + 4.3)))
	_washing_line(_ground(Vector2(c.x - 9.7, c.y - 6.6)), _ground(Vector2(c.x - 9.7, c.y - 3.4)))

func _process_flag(delta: float) -> void:
	if _flag_holder == null:
		return
	_flag_t += delta * (0.6 + Weather.wind_now.length() * 0.5)
	# It streams down the wind, swinging a little; the waves along it are the shader's.
	var w := Weather.wind_now
	_flag_holder.rotation.y = atan2(-w.z, w.x) + sin(_flag_t * 0.9) * 0.16 + sin(_flag_t * 2.3) * 0.05

# A path of concrete bays cast one after another, each settled its own way, its edges
# broken and a dark joint between.
func _path(a: Vector2, b: Vector2, width: float) -> void:
	var d := b - a
	var n := maxi(1, int(d.length() / 1.6))
	var ext := width * 0.15
	var l := (d.length() + ext * 2.0) / float(n)
	var turn := Basis(Vector3.UP, -atan2(d.y, d.x))
	var dir := d.normalized()
	for i in n:
		var p := a - dir * ext + dir * l * (float(i) + 0.5)
		var h := sin(float(i) * 12.9 + a.x * 3.7 + a.y)
		var tone := Color(0.86, 0.86, 0.83).darkened(0.1 + 0.09 * h)
		var tilt := turn * Basis(Vector3.RIGHT, 0.006 * h) * Basis(Vector3.BACK, 0.005 * sin(float(i) * 7.1))
		var at := _ground(p) + Vector3(0.0, 0.01 + 0.004 * h, 0.0)
		if i % 4 == 2:
			# Cracked across: two pieces, one sunk.
			var w0 := l * (0.42 + 0.12 * h)
			_k.bevelled("concrete", Vector3(w0 - 0.02, 0.09, width), at + turn * Vector3(-(l - w0) * 0.5, 0.0, 0.0), tone, tilt * Basis(Vector3.UP, 0.02), 0.018)
			_k.bevelled("concrete", Vector3(l - w0 - 0.03, 0.09, width - 0.04), at + turn * Vector3(w0 * 0.5, -0.008, 0.0), tone.darkened(0.08), tilt * Basis(Vector3.UP, -0.03), 0.018)
		else:
			_k.bevelled("concrete", Vector3(l - 0.03, 0.09, width - 0.05 * absf(h)), at, tone, tilt, 0.018)

# A flagpole on the parade ground, its old ensign faded and torn.
func _flagpole(at: Vector3) -> void:
	_k.cyl("paint", 0.055, 0.035, 6.5, at + Vector3(0.0, 3.25, 0.0), Color(0.72, 0.70, 0.65), 12)
	_k.ball("paint", Vector3(0.08, 0.07, 0.08), at + Vector3(0.0, 6.55, 0.0), Color(0.6, 0.5, 0.25), 12, 7)
	_k.bevelled("concrete", Vector3(0.74, 0.3, 0.74), at + Vector3(0.0, 0.08, 0.0), CAST, Basis.IDENTITY, 0.03)
	_k.bevelled("concrete", Vector3(0.42, 0.16, 0.42), at + Vector3(0.0, 0.3, 0.0), CAST.lightened(0.05), Basis.IDENTITY, 0.03)
	for y: float in [0.42, 0.95]:
		_k.cyl("iron", 0.075, 0.075, 0.06, at + Vector3(0.0, y, 0.0), DARK_IRON, 10)
	_k.box("iron", Vector3(0.03, 0.16, 0.03), at + Vector3(0.0, 1.2, 0.07), DARK_IRON)
	_thin.rod("rope", at + Vector3(0.03, 1.2, 0.08), at + Vector3(0.045, 6.4, 0.0), 0.006, Color(0.62, 0.58, 0.48), 3)
	_thin.rod("rope", at + Vector3(-0.03, 1.2, 0.08), at + Vector3(-0.045, 6.4, 0.0), 0.006, Color(0.62, 0.58, 0.48), 3)
	var holder := Node3D.new()
	add_child(holder)
	holder.position = at + Vector3(0.0, 6.0, 0.0)
	var f := MeshKit.new()
	f.give = func(p: Vector3) -> float: return (p.x - 0.05) * 0.7
	var red := Color(0.47, 0.2, 0.18)
	var blue := Color(0.19, 0.22, 0.33)
	var pale := Color(0.62, 0.6, 0.54)
	var nx := 18
	var ny := 10
	var pt := func(i: int, j: int) -> Vector3:
		var u := float(i) / float(nx)
		var v := float(j) / float(ny)
		return Vector3(0.05 + 1.42 * u, -0.02 - 0.78 * v - 0.1 * u * u, 0.11 * u * sin(u * 8.0 + v * 1.2))
	for i in nx:
		for j in ny:
			# Frayed at the fly, a hole or two.
			if i > nx - 2 - int(1.6 + 1.6 * sin(float(j) * 2.3)) or (i == 11 and j == 6) or (i == 12 and j == 7):
				continue
			var col := red
			if i < 8 and j < 5:
				var ci := float(i) - 3.5
				var cj := float(j) - 2.0
				col = red.lightened(0.1) if absf(ci) < 0.6 or cj == 0.0 else (pale if absf(absf(ci) - absf(cj) * 1.7) < 0.7 else blue)
			col = col.darkened(0.06 * absf(sin(float(i * 3 + j * 5))))
			var a: Vector3 = pt.call(i, j)
			var b: Vector3 = pt.call(i + 1, j)
			var c: Vector3 = pt.call(i + 1, j + 1)
			var e: Vector3 = pt.call(i, j + 1)
			f.quad("flag", a, e, c, b, col)
			f.quad("flag", a, b, c, e, col)
	f.finish(holder)
	_flag_holder = holder

# The board at the gate: the camp's name, painted, and the warning under it.
func _sign(at: Vector3) -> void:
	for i in 4:
		_k.bevelled("beam", Vector3(0.045, 0.22, 1.9 - 0.02 * float(i % 2)), at + Vector3(0.0, 1.215 + 0.225 * float(i), 0.0), Color(0.68, 0.66, 0.59).darkened(0.05 * float((i * 5) % 3)), Basis.IDENTITY, 0.008)
	for sz: float in [-0.8, 0.8]:
		_k.timber("beam", at + Vector3(0.06, -0.2, sz), at + Vector3(0.06, 2.1, sz), 0.1, 0.09, POST_WOOD, Vector3.RIGHT)
		_k.box("rust", Vector3(0.012, 0.03, 0.03), at + Vector3(-0.027, 1.32, sz), Color(0.5, 0.4, 0.35))
		_k.box("rust", Vector3(0.012, 0.03, 0.03), at + Vector3(-0.027, 1.78, sz), Color(0.5, 0.4, 0.35))
	_k.bevelled("beam", Vector3(0.16, 0.04, 2.0), at + Vector3(0.02, 2.13, 0.0), POST_WOOD.darkened(0.1), Basis(Vector3.BACK, 0.12), 0.008)
	var text := Label3D.new()
	text.text = "No. 7 CAMP\nAUTHORISED PERSONS ONLY"
	text.font_size = 46
	text.pixel_size = 0.004
	text.modulate = Color(0.12, 0.1, 0.08)
	text.outline_size = 0
	text.double_sided = false
	text.position = at + Vector3(-0.04, 1.58, 0.0)
	text.rotation.y = -PI * 0.5
	add_child(text)

# The water tank on its stand by the generator house: riveted plates, rusted at the
# seams, a ladder of rungs, a downpipe and its tap.
func _water_tank(at: Vector3) -> void:
	for sx: float in [-0.55, 0.55]:
		for sz: float in [-0.55, 0.55]:
			_k.timber("beam", at + Vector3(sx * 1.12, -0.1, sz * 1.12), at + Vector3(sx, 1.6, sz), 0.14, 0.14, POST_WOOD, Vector3.RIGHT, 0.015)
			_k.bevelled("concrete", Vector3(0.32, 0.2, 0.32), at + Vector3(sx * 1.12, 0.0, sz * 1.12), CAST, Basis.IDENTITY, 0.03)
	for i in 4:
		var t := Basis(Vector3.UP, PI * 0.5 * float(i))
		_k.timber("beam", at + t * Vector3(-0.6, 0.35, 0.62), at + t * Vector3(0.56, 1.4, 0.58), 0.09, 0.05, GREY_WOOD, t * Vector3.BACK)
		_k.timber("beam", at + t * Vector3(-0.7, 1.55, 0.6), at + t * Vector3(0.7, 1.55, 0.6), 0.12, 0.08, POST_WOOD, t * Vector3.BACK)
		# The plates: flanges round each and a stay across.
		for x: float in [-0.73, 0.0, 0.73]:
			_k.bevelled("rust", Vector3(0.05, 1.08, 0.04), at + t * Vector3(x, 2.15, 0.755), Color(0.72, 0.68, 0.64), t, 0.008)
		for y: float in [1.64, 2.15, 2.66]:
			_k.bevelled("rust", Vector3(1.5, 0.05, 0.04), at + t * Vector3(0.0, y, 0.755), Color(0.72, 0.68, 0.64), t, 0.008)
		for x: float in [-0.64, -0.36, -0.09, 0.09, 0.36, 0.64]:
			for y: float in [1.70, 2.09, 2.21, 2.60]:
				_k.box("rust", Vector3(0.022, 0.022, 0.022), at + t * Vector3(x, y, 0.757), Color(0.6, 0.55, 0.5), t)
	_k.box("rust", Vector3(1.48, 1.08, 1.48), at + Vector3(0.0, 2.15, 0.0), Color(0.88, 0.94, 0.86))
	_k.bevelled("rust", Vector3(1.58, 0.05, 1.58), at + Vector3(0.0, 2.72, 0.0), Color(0.8, 0.8, 0.76), Basis.IDENTITY, 0.012)
	_k.bevelled("rust", Vector3(0.5, 0.04, 0.5), at + Vector3(0.35, 2.765, -0.3), Color(0.7, 0.68, 0.64), Basis(Vector3.UP, 0.1), 0.01)
	_k.rod("rust", at + Vector3(0.7, 1.7, 0.0), at + Vector3(0.7, 0.55, 0.0), 0.035, Color(0.7, 0.62, 0.58), 8)
	_k.rod("rust", at + Vector3(0.7, 0.57, 0.0), at + Vector3(0.88, 0.57, 0.0), 0.03, Color(0.7, 0.62, 0.58), 8)
	_k.rod("iron", at + Vector3(0.88, 0.58, 0.0), at + Vector3(0.88, 0.46, 0.0), 0.02, Color(0.45, 0.36, 0.16), 6)
	_k.rod("iron", at + Vector3(0.84, 0.64, -0.05), at + Vector3(0.84, 0.64, 0.05), 0.01, Color(0.45, 0.14, 0.1), 5)
	var body := StaticBody3D.new()
	# Solid to keepers only: creatures (which don't collide with layer 1) go by.
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	Geo.box_shape(body, Vector3(1.4, 2.8, 1.4), at + Vector3(0.0, 1.4, 0.0))

# A drum of the generator's diesel, standing or on its side.
func _drum(at: Vector3, i: int) -> void:
	const K := 0.93
	var d := LootLook.piece("res://art/props/defences/drum_diesel.glb", K)
	add_child(d)
	var b := Basis(Vector3.UP, 0.4 + float(i) * 1.9)
	if i == 3:
		b = Basis(Vector3.UP, 0.5) * Basis(Vector3.BACK, PI * 0.5)
		at += Vector3(0.0, 0.31 * K, 0.0) - b * Vector3(0.0, 0.46 * K, 0.0)
	d.transform = Transform3D(b.scaled(Vector3.ONE * K), at)
	var body := StaticBody3D.new()
	# Solid to keepers only: creatures (which don't collide with layer 1) go by.
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	body.transform = Transform3D(b, at)
	Geo.cyl_shape(body, 0.3 * K, 0.88 * K, Vector3(0.0, 0.46 * K, 0.0))

# A low wall of sandbags: the blast wall round the generator house.
func _sandbags(a: Vector2, b: Vector2) -> void:
	var d := b - a
	var n := maxi(2, int(d.length() / 0.55))
	for row in 4:
		for i in n - (row % 2):
			var u := (float(i) + 0.5 + 0.5 * float(row % 2)) / float(n)
			var h := sin(float(i * 7 + row * 3))
			if row == 3 and h > 0.3:
				continue
			var p := _ground(a + d * u)
			var turn := Basis(Vector3.UP, -atan2(d.y, d.x) + 0.08 * h) * Basis(Vector3.BACK, 0.04 * sin(float(i * 3 + row)))
			_k.sack(Vector3(0.62, 0.23, 0.42), p + Vector3(0.0, 0.1 + 0.195 * float(row), 0.0), Color(0.78, 0.76, 0.68).darkened(0.12 + 0.1 * h), turn)
	# One burst, its sand run out.
	var spill := _ground(a + d * 0.8) + Vector3(d.y, 0.0, -d.x).normalized() * 0.42
	_k.sack(Vector3(0.6, 0.12, 0.42), spill + Vector3(0.0, 0.05, 0.0), Color(0.66, 0.64, 0.56), Basis(Vector3.UP, 0.9))
	_k.ball("soil", Vector3(0.36, 0.09, 0.28), spill + Vector3(0.25, 0.0, 0.1), Color(1.0, 0.92, 0.74), 10, 5)
	var body := StaticBody3D.new()
	# Solid to keepers only: creatures (which don't collide with layer 1) go by.
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	var cs := Geo.box_shape(body, Vector3(d.length(), 0.8, 0.4), _ground((a + b) * 0.5) + Vector3(0.0, 0.4, 0.0))
	cs.rotation.y = -atan2(d.y, d.x)

# The quarters' coal bunker: three concrete walls, a slope of coal and a shovel.
func _coal_bunker(at: Vector3) -> void:
	for k in 3:
		var turn := Basis(Vector3.UP, float(k) * PI * 0.5)
		_k.bevelled("concrete", Vector3(1.22, 0.85, 0.12), at + turn * Vector3(0.0, 0.28, 0.55), CAST.darkened(0.06 * float(k)), turn, 0.02)
	_k.ball("paint", Vector3(0.5, 0.42, 0.55), at + Vector3(0.05, 0.05, 0.05), Color(0.03, 0.03, 0.033), 14, 8)
	for i in 70:
		var a := float(i) * 2.4
		var r := sqrt(float(i) / 70.0)
		var q := Vector3(cos(a) * r * 0.62 - 0.08, 0.0, sin(a) * r * 0.47)
		if q.z > 0.47 or q.x > 0.47:
			continue
		var y := 0.44 * sqrt(maxf(0.0, 1.0 - r * r)) + 0.03
		var sz := 0.06 + 0.05 * absf(sin(float(i) * 5.3))
		_k.bevelled("iron", Vector3(sz * 1.3, sz, sz * 1.1), at + q + Vector3(0.05, y, 0.0), Color(0.045, 0.045, 0.05).lightened(0.05 * absf(sin(float(i)))), Basis(Vector3(sin(a * 3.0), 0.4, cos(a)).normalized(), a), sz * 0.22)
	# The shovel, stuck in the heap.
	var foot := at + Vector3(-0.35, 0.32, -0.2)
	var hand := foot + Vector3(-0.25, 0.85, -0.12)
	_k.rod("beam", foot, hand, 0.018, Color(0.5, 0.4, 0.28), 7)
	_k.rod("beam", hand - Vector3(0.0, 0.0, 0.06), hand + Vector3(0.0, 0.0, 0.06), 0.016, Color(0.5, 0.4, 0.28), 6)
	_k.timber("rust", foot + Vector3(0.09, -0.27, 0.04), foot, 0.2, 0.015, Color(0.6, 0.6, 0.6), Vector3.RIGHT, 0.004)
	var body := StaticBody3D.new()
	# Solid to keepers only: creatures (which don't collide with layer 1) go by.
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	Geo.box_shape(body, Vector3(1.3, 0.7, 1.3), at + Vector3(0.0, 0.35, 0.0))

# A washing line from the quarters' end to a post, a shirt and a blanket left on it.
func _washing_line(a: Vector3, b: Vector3) -> void:
	for p in [a, b]:
		_k.timber("beam", p - Vector3(0.0, 0.2, 0.0), p + Vector3(0.0, 1.95, 0.0), 0.09, 0.09, POST_WOOD, Vector3.RIGHT)
		_k.timber("beam", p + Vector3(-0.3, 1.82, 0.0), p + Vector3(0.3, 1.82, 0.0), 0.06, 0.06, POST_WOOD)
	var up := Vector3(0.0, 1.85, 0.0)
	_thin.hang("rope", a + up, b + up, 0.12, 0.007, Color(0.6, 0.58, 0.5), 8, 3)
	var cloth := [Color(0.55, 0.55, 0.5), Color(0.32, 0.3, 0.38), Color(0.6, 0.52, 0.42)]
	var along := (b - a).normalized()
	for i in 3:
		var t := 0.25 + 0.25 * float(i)
		var p := a.lerp(b, t) + up - Vector3(0.0, 0.12 * 4.0 * t * (1.0 - t), 0.0)
		Props.hung(_k, p, along, along.cross(Vector3.UP), 0.62 - 0.08 * float(i), 0.72, cloth[i], i * 5 + 2, i == 0)

# ---- guard towers ----

# A timber tower at a corner of the wire: four braced legs, a railed platform with a
# hipped roof, a ladder up the inside, and a searchlight on a yoke.
func _tower(corner: Vector2) -> void:
	var t := Node3D.new()
	t.name = "Tower"
	add_child(t)
	var g := _ground(corner)
	t.position = g
	# Face the compound's middle.
	var inward := Terrain.CAMP_C - corner
	t.rotation.y = atan2(-inward.x, -inward.y)
	var L := TOWER_LEG
	var body := StaticBody3D.new()
	body.collision_layer = 4
	body.collision_mask = 0
	t.add_child(body)
	Geo.thin(body)
	_k.xf = t.transform
	var half := L * 1.3
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			# Splayed legs on concrete feet, a strap and bolts at each.
			_k.timber("beam", Vector3(sx * (L + 0.1), -0.3, sz * (L + 0.1)), Vector3(sx * (L - 0.1), TOWER_DECK - 0.1, sz * (L - 0.1)), 0.2, 0.2, POST_WOOD, Vector3.BACK, 0.02)
			_k.bevelled("concrete", Vector3(0.42, 0.34, 0.42), Vector3(sx * (L + 0.09), -0.02, sz * (L + 0.09)), CAST, Basis.IDENTITY, 0.04)
			_k.box("rust", Vector3(0.225, 0.3, 0.05), Vector3(sx * (L + 0.08), 0.28, sz * (L + 0.08)), Color(0.55, 0.5, 0.48))
			Geo.box_shape(body, Vector3(0.24, 2.0, 0.24), Vector3(sx * L, 1.0, sz * L))
	# Cross braces on each face, two tiers with a rail between, bolted where they cross.
	for face in 4:
		var turn := Basis(Vector3.UP, float(face) * PI * 0.5)
		for tier in 2:
			if face == 2 and tier == 0:
				continue    # the ladder's side is left clear below
			var y0 := 0.35 + float(tier) * 1.75
			var y1 := y0 + 1.6
			for k in 2:
				var s := -1.0 if k == 0 else 1.0
				_k.timber("beam", turn * Vector3(-s * (L + 0.05), y0, L + 0.09 + 0.05 * float(k)), turn * Vector3(s * (L - 0.02), y1, L + 0.03 + 0.05 * float(k)), 0.11, 0.045, GREY_WOOD.darkened(0.12 * float(k)), turn * Vector3.BACK)
			_k.cyl("rust", 0.022, 0.022, 0.05, turn * Vector3(0.0, (y0 + y1) * 0.5, L + 0.15), Color(0.5, 0.42, 0.38), 6, turn * Basis(Vector3.RIGHT, PI * 0.5))
		_k.timber("beam", turn * Vector3(-L - 0.1, 2.02, L + 0.1), turn * Vector3(L + 0.1, 2.02, L + 0.1), 0.13, 0.06, POST_WOOD, turn * Vector3.BACK)
		# The bearers the deck sits on, their ends run past.
		_k.timber("beam", turn * Vector3(-half - 0.08, TOWER_DECK - 0.2, L - 0.02), turn * Vector3(half + 0.08, TOWER_DECK - 0.2, L - 0.02), 0.16 if face % 2 == 0 else 0.11, 0.1, POST_WOOD.darkened(0.1), turn * Vector3.BACK)
	for i in 5:
		var x := -L + 2.0 * L * float(i) / 4.0
		_k.timber("beam", Vector3(x, TOWER_DECK - 0.09, -half), Vector3(x, TOWER_DECK - 0.09, half), 0.07, 0.12, POST_WOOD.darkened(0.15))
	var planks := 13
	for i in planks:
		var z := -half + half * 2.0 * (float(i) + 0.5) / float(planks)
		_k.bevelled("boards", Vector3(half * 2.0 + 0.05 * sin(float(i * 5)), 0.05, half * 2.0 / float(planks) - 0.012), Vector3(0.0, TOWER_DECK + 0.055, z), GREY_WOOD.lightened(0.06).darkened(0.08 * float((i * 7) % 3)), Basis.IDENTITY, 0.007)
	# Keepers stand on the platform: a floor, and rails all round but for the ladder's gap.
	var top := StaticBody3D.new()
	top.collision_layer = 1
	top.collision_mask = 0
	t.add_child(top)
	Geo.box_shape(top, Vector3(L * 2.6, 0.16, L * 2.6), Vector3(0.0, TOWER_DECK, 0.0))
	for face in 4:
		var yaw := float(face) * PI * 0.5
		var out := Vector3(sin(yaw), 0.0, cos(yaw)) * L * 1.27
		if face == 2:
			# The ladder side: a rail either side of the gap it comes up through.
			for sx in [-1.0, 1.0]:
				_parapet(Transform3D(Basis(Vector3.UP, yaw), out + Vector3(sx * L * 0.88, TOWER_DECK + 0.08, 0.0)), L * 0.85, face)
				var cs := Geo.box_shape(top, Vector3(L * 0.85, 1.2, 0.1), out + Vector3(sx * L * 0.88, TOWER_DECK + 0.6, 0.0))
				cs.rotation.y = yaw
			continue
		_parapet(Transform3D(Basis(Vector3.UP, yaw), out + Vector3(0.0, TOWER_DECK + 0.08, 0.0)), L * 2.6, face)
		var rcs := Geo.box_shape(top, Vector3(L * 2.6, 1.2, 0.1), out + Vector3(0.0, TOWER_DECK + 0.6, 0.0))
		rcs.rotation.y = yaw
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_k.timber("beam", Vector3(sx * L * 1.2, TOWER_DECK, sz * L * 1.2), Vector3(sx * L * 1.2, TOWER_DECK + 1.95, sz * L * 1.2), 0.11, 0.11, POST_WOOD, Vector3.BACK, 0.012)
			_k.timber("beam", Vector3(sx * L * 1.2, TOWER_DECK + 1.45, sz * L * 1.2), Vector3(sx * L * 0.8, TOWER_DECK + 1.86, sz * L * 1.2), 0.07, 0.06, POST_WOOD, Vector3.BACK)
	_tower_roof(L * 1.56, TOWER_DECK + 1.86, 0.92)
	Geo.box_shape(Geo.overhead(t), Vector3(L * 3.2, 0.3, L * 3.2), Vector3(0.0, TOWER_DECK + 2.02, 0.0))
	_k.xf = Transform3D.IDENTITY
	# The ladder up the inward side: a keepers' ladder like the crag's.
	var ladder := Ladder.new(t.to_global(Vector3(0.0, TOWER_DECK + 0.1, -L + 0.45)), t.to_global(Vector3(0.0, 0.0, -L - 1.0)),
		t.to_global(Vector3(0.0, TOWER_DECK, -L - 0.2)), t.to_global(Vector3(0.0, 0.0, -L - 0.55)))
	add_child(ladder)
	# Its top end sits at the hatch in the rail, a step from where a keeper climbs off,
	# so arriving at the top the searchlight is the nearer thing to hand.
	for e in ladder.get_children():
		if e is LadderEnd and e.to.y < ladder.top.y - 1.0:
			e.global_position = t.to_global(Vector3(0.0, TOWER_DECK + 0.1, -L * 1.15))
	KeeperNav.add_ladder(ladder.top, ladder.bottom, ladder.takes(false), ladder.takes(true))
	# The searchlight on its yoke at the platform's outer corner, looking out from the wire.
	var sl := Searchlight.new()
	sl.name = "Searchlight"
	sl.generator = generator
	sl.position = Vector3(0.0, TOWER_DECK + 0.8, L * 0.55)
	t.add_child(sl)
	var outward := corner - Terrain.CAMP_C
	sl.home_yaw = atan2(-outward.x, -outward.y)
	towers.append(t)
	searchlights.append(sl)

# A run of the platform's parapet: weatherboards nailed to studs under a handrail, one
# board sprung.
func _parapet(at: Transform3D, w: float, salt: int) -> void:
	var was := _k.xf
	_k.xf = was * at
	var n := maxi(1, int(w / 0.9))
	for i in n + 1:
		_k.bevelled("beam", Vector3(0.07, 0.92, 0.06), Vector3(-w * 0.5 + 0.04 + (w - 0.08) * float(i) / float(n), 0.46, -0.03), POST_WOOD, Basis.IDENTITY, 0.008)
	for j in 4:
		var h := sin(float(j * 5 + salt * 7))
		_k.bevelled("boards", Vector3(w + 0.03 * h, 0.205, 0.028), Vector3(0.0, 0.12 + 0.212 * float(j), 0.02), GREY_WOOD.darkened(0.12 + 0.12 * h), Basis(Vector3.BACK, 0.012 * h if w > 1.5 else 0.0) * Basis(Vector3.RIGHT, 0.06), 0.006)
	_k.bevelled("beam", Vector3(w + 0.1, 0.05, 0.13), Vector3(0.0, 0.93, 0.0), GREY_WOOD.lightened(0.08), Basis.IDENTITY, 0.012)
	_k.xf = was

# The hipped roof: felt in strips on four slopes, battens over the laps and hips, boards
# showing underneath.
func _tower_roof(half: float, y0: float, h: float) -> void:
	var top := Vector3(0.0, y0 + h, 0.0)
	for f in 4:
		var t := Basis(Vector3.UP, float(f) * PI * 0.5)
		var a := t * Vector3(-half, y0, half)
		var b := t * Vector3(half, y0, half)
		for k in 3:
			var u0 := float(k) / 3.0
			var u1 := float(k + 1) / 3.0
			var lift := t * Vector3(0.0, 0.012, 0.005) * float(2 - k)
			var a0 := a.lerp(top, u0 - (0.05 if k > 0 else 0.0)) + lift * 1.5 + Vector3(0.0, 0.012 * float(k), 0.0)
			var b0 := b.lerp(top, u0 - (0.05 if k > 0 else 0.0)) + lift * 1.5 + Vector3(0.0, 0.012 * float(k), 0.0)
			var a1 := a.lerp(top, u1)
			var b1 := b.lerp(top, u1)
			var wd := (b0 - a0).length()
			var wu := (b1 - a1).length()
			_k.quad("felt", a0, b0, b1, a1, Color(0.9, 0.9, 0.86).darkened(0.1 * float((k + f) % 3)), PackedVector2Array([Vector2(-wd * 0.5, 0.6), Vector2(wd * 0.5, 0.6), Vector2(wu * 0.5, 0.0), Vector2(-wu * 0.5, 0.0)]))
		_k.quad("boards", b - Vector3(0.0, 0.03, 0.0), a - Vector3(0.0, 0.03, 0.0), top - Vector3(0.0, 0.05, 0.0), top - Vector3(0.0, 0.05, 0.0), GREY_WOOD.darkened(0.45))
		_k.timber("beam", a, b, 0.1, 0.05, GREY_WOOD.darkened(0.1), t * Vector3.BACK)
		_k.timber("beam", a + Vector3(0.0, 0.03, 0.0), top + Vector3(0.0, 0.03, 0.0), 0.08, 0.03, GREY_WOOD.darkened(0.2), Vector3.UP)
		for s: float in [-0.5, 0.0, 0.5]:
			var foot := t * Vector3(half * s, y0 + 0.03, half)
			var head := foot.lerp(top + t * Vector3(half * s, 0.0, 0.0), 1.0 - absf(s) - (0.08 if s == 0.0 else 0.0)) if s != 0.0 else foot.lerp(top, 0.92)
			_k.timber("beam", foot, head + Vector3(0.0, 0.02, 0.0), 0.045, 0.02, GREY_WOOD.darkened(0.25), Vector3.UP, 0.0)
	_k.cyl("beam", 0.06, 0.02, 0.22, top + Vector3(0.0, 0.08, 0.0), POST_WOOD, 8)

# ---- buildings ----

# A Nissen hut: a half-cylinder of corrugated iron, brick ends with a door and windows.
# You can walk in at either end: playing alone, the shell lifts away to show the room
# (Interior), the quarters' bunks and stove or the mess's long table and counter.
func _hut(at: Vector2, label: String) -> void:
	var hut := Node3D.new()
	hut.name = label
	add_child(hut)
	hut.position = _ground(at)
	var room := Interior.new()
	hut.add_child(room)
	var up := room.upper
	room.half = Vector2(HUT_LEN * 0.5 - 0.2, HUT_R - 0.35)
	room.height = HUT_R + 1.5
	for sx: float in [-1.0, 1.0]:
		room.doors.append([Vector3(sx * HUT_LEN * 0.5, 0.0, 0.0), Vector3(-sx, 0.0, 0.0)])
	var lo := MeshKit.new()
	var hi := MeshKit.new()
	_hut_shell(lo, hi)
	# Its concrete base, a lip showing all round; inside, the floor.
	lo.bevelled("concrete", Vector3(HUT_LEN + 0.5, 0.36, HUT_R * 2.0 + 0.4), Vector3(0.0, -0.16, 0.0), CAST, Basis.IDENTITY, 0.03)
	for sx: float in [-1.0, 1.0]:
		_hut_end(lo, hi, sx)
		# A concrete step to the door with a scraper by it, and a little lean-to porch.
		lo.bevelled("concrete", Vector3(0.5, 0.2, 1.3), Vector3(sx * (HUT_LEN * 0.5 + 0.3), 0.08, 0.0), CAST.darkened(0.08), Basis.IDENTITY, 0.025)
		var win_mat := Look.glow_mat(Color(0.12, 0.13, 0.14), 0.0)
		HarbourProps.furnish(win_mat)
		_hut_windows.append(win_mat)
		for sz: float in [-1.0, 1.0]:
			Geo.box(up, Vector3(0.02, 0.6, 0.55), Color.WHITE, Vector3(sx * (HUT_LEN * 0.5 - 0.03), 1.25, sz * 1.15)).material_override = win_mat
		# Electric light inside, thrown out through the end windows.
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(1.0, 0.86, 0.6)
		lamp.omni_range = 5.5
		lamp.light_energy = 0.0
		lamp.position = Vector3(sx * (HUT_LEN * 0.5 + 0.6), 1.4, 0.0)
		lamp.visible = false
		hut.add_child(lamp)
		_hut_lights.append(lamp)
	# A stovepipe through the roof: a flashing, a clamp, a cowl, two wire stays.
	var pz := HUT_PIPE_Z
	var px := HUT_LEN * 0.25
	hi.cyl("iron", 0.09, 0.09, 1.0, Vector3(px, HUT_R + 0.3, pz), DARK_IRON, 14)
	# (The flashing lies on the curve of the roof: level, its near edge came through the ceiling.)
	var lean := asin(pz / HUT_R)
	hi.cyl("rust", 0.22, 0.135, 0.1, Vector3(px, 0.0, 0.0) + Vector3(0.0, cos(lean), sin(lean)) * (HUT_R + 0.055), Color(0.5, 0.45, 0.42), 14, Basis(Vector3.RIGHT, lean))
	hi.cyl("rust", 0.105, 0.105, 0.05, Vector3(px, HUT_R + 0.45, pz), Color(0.55, 0.48, 0.44), 14)
	hi.cyl("iron", 0.17, 0.02, 0.12, Vector3(px, HUT_R + 0.88, pz), DARK_IRON.lightened(0.03), 14)
	for a: float in [0.6, 2.6]:
		hi.rod("wire", Vector3(px, HUT_R + 0.45, pz), Vector3(px + cos(a) * 0.9, HUT_R - 0.02, pz - 0.75), 0.006, WIRE, 3)
	# Bulbs down the middle of the room.
	var inner := OmniLight3D.new()
	inner.light_color = Color(1.0, 0.86, 0.62)
	inner.omni_range = 6.0
	inner.light_energy = 0.0
	inner.position = Vector3(0.0, 2.1, 0.0)
	inner.visible = false
	hut.add_child(inner)
	room.lit_by(inner)
	_hut_inner.append(inner)
	if label == "Quarters":
		_furnish_quarters(hut, lo)
	else:
		_furnish_mess(hut, lo)
	lo.finish(hut)
	hi.finish(up)
	# Its body and health, beside it (so it can sag without the body scaling): hollow,
	# a door at each end.
	var b := CampBuilding.new(label.to_lower(), HUT_HP, Vector3(HUT_LEN, HUT_R * 1.2, HUT_R * 1.9))
	var side_z := HUT_R - 0.35
	b.hollow = [
		[Vector3(HUT_LEN, 2.6, 0.3), Vector3(0.0, 1.3, side_z)],
		[Vector3(HUT_LEN, 2.6, 0.3), Vector3(0.0, 1.3, -side_z)],
	]
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			b.hollow.append([Vector3(0.25, 2.6, side_z - 0.5), Vector3(sx * (HUT_LEN * 0.5 - 0.08), 1.3, sz * (0.5 + (side_z - 0.5) * 0.5))])
	b.visual = hut
	b.position = hut.position
	add_child(b)
	# The shell overhead: looked at over a keeper's shoulder, the view stays under it with
	# them, and goes round it from outside.
	var shell := Geo.overhead(b)
	for i in 10:
		var a := PI * (float(i) + 0.5) / 10.0
		Geo.box_shape(shell, Vector3(HUT_LEN, 0.12, HUT_R * 0.34), Vector3(0.0, sin(a), cos(a)) * (HUT_R + 0.04)).rotation.x = PI * 0.5 - a
	for sx: float in [-1.0, 1.0]:
		Geo.box_shape(shell, Vector3(0.25, 0.75, 1.1), Vector3(sx * (HUT_LEN * 0.5 - 0.08), 2.2, 0.0))
		Geo.box_shape(shell, Vector3(0.8, 0.12, 1.65), Vector3(sx * (HUT_LEN * 0.5 + 0.34), 2.3, 0.0))
	buildings[b.id] = b
	huts.append(hut)

const HUT_PIPE_Z := 0.9
var _hut_inner: Array[OmniLight3D] = []

# The shell: corrugated sheets bent over in three laps and five bays, bolted at the laps,
# olive paint gone at the feet and the seams. Below LOW it stays when the rest lifts away.
func _hut_shell(lo: MeshKit, hi: MeshKit) -> void:
	var bays := 6
	var parts := 24
	var half := HUT_LEN * 0.5
	var cut := asin(Interior.LOW / HUT_R)
	var angles: Array[float] = []
	for i in parts + 1:
		angles.append(PI * float(i) / float(parts))
	# (The nearest rings of the arc are moved to where the shell is cut.)
	for i in angles.size():
		if absf(angles[i] - cut) < 0.07:
			angles[i] = cut
		elif absf(PI - angles[i] - cut) < 0.07:
			angles[i] = PI - cut
	for b in bays:
		var x0 := -half + HUT_LEN * float(b) / float(bays) - (0.05 if b > 0 else 0.03)
		var x1 := -half + HUT_LEN * float(b + 1) / float(bays) + (0.03 if b == bays - 1 else 0.0)
		for i in parts:
			var t0 := angles[i]
			var t1 := angles[i + 1]
			var mid := (t0 + t1) * 0.5
			var kit := lo if sin(mid) * HUT_R < Interior.LOW else hi
			# The crown sheet laps over the side ones, every other bay over its neighbour.
			var r := HUT_R + (0.014 if b % 2 == 0 else 0.0) + (0.02 if mid > PI * 0.3 and mid < PI * 0.7 else 0.0)
			var h := sin(float(b * 17 + (0 if mid < PI * 0.3 else (1 if mid < PI * 0.7 else 2)) * 29))
			var shade := func(a: float) -> Color:
				var damp := 1.0 - smoothstep(0.0, 0.55, minf(a, PI - a))
				return OLIVE.darkened(0.16 + 0.1 * h).lerp(Color(0.62, 0.42, 0.3), 0.55 * damp + 0.12 * maxf(0.0, h))
			var c0: Color = shade.call(t0)
			var c1: Color = shade.call(t1)
			var n0 := Vector3(0.0, sin(t0), cos(t0))
			var n1 := Vector3(0.0, sin(t1), cos(t1))
			var uv := PackedVector2Array([Vector2(x0, -t0 * HUT_R), Vector2(x1, -t0 * HUT_R), Vector2(x1, -t1 * HUT_R), Vector2(x0, -t1 * HUT_R)])
			var col := c0.lerp(c1, 0.5)
			kit.smooth_quad("tin", Vector3(x0, 0, 0) + n0 * r, Vector3(x1, 0, 0) + n0 * r, Vector3(x1, 0, 0) + n1 * r, Vector3(x0, 0, 0) + n1 * r, n0, n0, n1, n1, col, uv)
			# Inside, matchboard lining painted cream over green.
			var ri := HUT_R - 0.05
			var lining := Color(0.27, 0.33, 0.27) if sin(mid) * HUT_R < 1.0 else CREAM
			kit.quad("boards", Vector3(x1, 0, 0) + n0 * ri, Vector3(x0, 0, 0) + n0 * ri, Vector3(x0, 0, 0) + n1 * ri, Vector3(x1, 0, 0) + n1 * ri, lining, PackedVector2Array([Vector2(t0 * ri, x1), Vector2(t0 * ri, x0), Vector2(t1 * ri, x0), Vector2(t1 * ri, x1)]))
		if b > 0:
			# The seam: a strap over the lap, bolts along it.
			for i in range(1, parts):
				var a := angles[i]
				var n := Vector3(0.0, sin(a), cos(a))
				(lo if sin(a) * HUT_R < Interior.LOW else hi).bevelled("rust", Vector3(0.03, 0.03, 0.03), Vector3(x0 + 0.03, 0.0, 0.0) + n * (HUT_R + 0.04), Color(0.45, 0.4, 0.36), Basis(Vector3.RIGHT, -a), 0.007)
	# Rims at both ends, and a timber plate along each foot.
	for sx: float in [-1.0, 1.0]:
		for i in parts:
			var n0 := Vector3(0.0, sin(angles[i]), cos(angles[i]))
			var n1 := Vector3(0.0, sin(angles[i + 1]), cos(angles[i + 1]))
			var kit := lo if (n0.y + n1.y) * 0.5 * HUT_R < Interior.LOW else hi
			var x := Vector3(sx * (half + 0.03), 0.0, 0.0)
			kit.timber("rust", x + n0 * HUT_R, x + n1 * HUT_R, 0.09, 0.05, Color(0.5, 0.48, 0.42), Vector3.RIGHT, 0.0)
	for sz: float in [-1.0, 1.0]:
		lo.bevelled("beam", Vector3(HUT_LEN, 0.12, 0.1), Vector3(0.0, 0.07, sz * (HUT_R + 0.03)), POST_WOOD.darkened(0.1), Basis.IDENTITY, 0.015)

# A brick end, its doorway and two windows let through it with proper reveals.
func _hut_end(lo: MeshKit, hi: MeshKit, sx: float) -> void:
	var x := sx * (HUT_LEN * 0.5 - 0.05)
	var r := HUT_R - 0.04
	var h := func(z: float) -> float: return sqrt(maxf(0.0, r * r - z * z))
	var zs: Array[float] = [-r, -2.18, -2.0, -1.72, -1.425, -1.15, -0.875, -0.5, -0.25, 0.0, 0.25, 0.5, 0.875, 1.15, 1.425, 1.72, 2.0, 2.18, r]
	var brick := Color(0.62, 0.72, 0.74)
	var outside := Vector3(sx, 0.0, 0.0)
	for i in zs.size() - 1:
		var z0 := zs[i]
		var z1 := zs[i + 1]
		var m := absf((z0 + z1) * 0.5)
		var bands: Array = [[0.0, 9.0]]
		if m < 0.5:
			bands = [[2.0, 9.0]]
		elif m > 0.875 and m < 1.425:
			bands = [[0.0, 0.95], [1.55, 9.0]]
		for band: Array in bands:
			for cutting: Array in [[0.0, Interior.LOW, lo], [Interior.LOW, 9.0, hi]]:
				var y0 := maxf(float(band[0]), float(cutting[0]))
				var y1 := minf(float(band[1]), float(cutting[1]))
				var a0 := minf(y1, h.call(z0))
				var a1 := minf(y1, h.call(z1))
				var kit: MeshKit = cutting[2]
				if maxf(a0, a1) <= y0:
					continue
				for side: float in [1.0, -1.0]:
					var px := x + outside.x * side * 0.08
					var poly := PackedVector3Array([Vector3(px, minf(y0, a0), z0), Vector3(px, minf(y0, a1), z1), Vector3(px, a1, z1), Vector3(px, a0, z0)])
					var uv := PackedVector2Array([Vector2(z0, -poly[0].y), Vector2(z1, -poly[1].y), Vector2(z1, -a1), Vector2(z0, -a0)])
					var key := "brick" if side > 0.0 else "paint"
					var col := brick.darkened(0.25 * (1.0 - smoothstep(0.0, 0.5, y0 + 0.25))) if side > 0.0 else CREAM
					if outside.x * side < 0.0:
						kit.quad(key, poly[0], poly[1], poly[2], poly[3], col, uv)
					else:
						kit.quad(key, poly[1], poly[0], poly[3], poly[2], col, PackedVector2Array([uv[1], uv[0], uv[3], uv[2]]))
	# The reveals: concrete lintels, sills and jambs round each opening.
	hi.bevelled("concrete", Vector3(0.24, 0.17, 1.36), Vector3(x + sx * 0.01, 2.07, 0.0), CAST, Basis.IDENTITY, 0.015)
	for sz: float in [-1.0, 1.0]:
		lo.box("beam", Vector3(0.17, Interior.LOW, 0.06), Vector3(x, Interior.LOW * 0.5, sz * 0.48), Color(0.3, 0.36, 0.3))
		hi.box("beam", Vector3(0.17, 2.0 - Interior.LOW, 0.06), Vector3(x, 1.0 + Interior.LOW * 0.5, sz * 0.48), Color(0.3, 0.36, 0.3))
		var wz := sz * 1.15
		hi.bevelled("concrete", Vector3(0.28, 0.08, 0.7), Vector3(x + sx * 0.03, 0.92, wz), CAST, Basis(Vector3.BACK, -sx * 0.08), 0.012)
		hi.bevelled("concrete", Vector3(0.2, 0.13, 0.74), Vector3(x + sx * 0.005, 1.61, wz), CAST.darkened(0.05), Basis.IDENTITY, 0.012)
		var paint := Color(0.5, 0.55, 0.47)
		for s: float in [-1.0, 1.0]:
			hi.bevelled("beam", Vector3(0.12, 0.6, 0.05), Vector3(x + sx * 0.01, 1.25, wz + s * 0.25), paint, Basis.IDENTITY, 0.006)
			hi.bevelled("beam", Vector3(0.1, 0.05, 0.55), Vector3(x + sx * 0.01, 1.25 + s * 0.275, wz), paint, Basis.IDENTITY, 0.006)
		hi.box("beam", Vector3(0.05, 0.55, 0.028), Vector3(x + sx * 0.035, 1.25, wz), paint)
		hi.box("beam", Vector3(0.05, 0.028, 0.5), Vector3(x + sx * 0.035, 1.32, wz), paint)
	# The door, ledged and braced, standing open against the inside of the end.
	var was := hi.xf
	hi.xf = was * Transform3D(Basis(Vector3.UP, PI * 0.5 - sx * 0.25), Vector3(sx * (HUT_LEN * 0.5 - 0.6), 0.95, 0.52))
	for i in 6:
		hi.bevelled("beam", Vector3(0.152, 1.9, 0.035), Vector3(-0.395 + 0.158 * float(i), 0.0, 0.0), Color(0.3, 0.37, 0.3).darkened(0.07 * float((i * 5) % 3)), Basis.IDENTITY, 0.006)
	for y: float in [-0.7, 0.05, 0.75]:
		for s: float in [-1.0, 1.0]:
			hi.bevelled("beam", Vector3(0.9, 0.12, 0.022), Vector3(0.0, y, s * 0.027), Color(0.26, 0.32, 0.26), Basis.IDENTITY, 0.005)
	hi.ball("iron", Vector3(0.03, 0.03, 0.03), Vector3(0.38, -0.05, 0.05), Color(0.4, 0.32, 0.16), 8, 5)
	hi.xf = was
	# The porch: a tin sheet on two brackets, and an enamel lamp under it.
	var tilt := Basis(Vector3.BACK, -sx * 0.18)
	var pc := Vector3(sx * (HUT_LEN * 0.5 + 0.34), 2.28, 0.0)
	hi.bevelled("tin", Vector3(0.75, 0.03, 1.6), pc, OLIVE.darkened(0.3), tilt, 0.0, Vector3.RIGHT)
	for s: float in [-1.0, 1.0]:
		hi.timber("beam", Vector3(sx * (HUT_LEN * 0.5 + 0.04), 1.78, s * 0.62), pc + tilt * Vector3(sx * 0.3, -0.05, s * 0.62), 0.05, 0.06, GREY_WOOD, Vector3.BACK)
		hi.timber("beam", pc + tilt * Vector3(-0.32, -0.04, s * 0.62), pc + tilt * Vector3(0.34, -0.04, s * 0.62), 0.05, 0.05, GREY_WOOD, Vector3.UP)

# The quarters: iron bunks along both sides, their blankets left as they were thrown
# back, lockers, the stove under its pipe.
func _furnish_quarters(hut: Node3D, k: MeshKit) -> void:
	var iron := Color(0.2, 0.24, 0.22)
	_hut_floor(k)
	for sz: float in [-1.0, 1.0]:
		for bx: float in [-2.4, -0.3]:
			var z: float = sz * (HUT_R - 0.85)
			for tier in 2:
				var y := 0.4 + float(tier) * 0.85
				# (The upper bunk is set in, clear of the curve of the wall.)
				z = sz * (HUT_R - 0.85 - 0.17 * float(tier))
				for s: float in [-1.0, 1.0]:
					k.rod("iron", Vector3(bx - 0.93, y, z + s * 0.38), Vector3(bx + 0.93, y, z + s * 0.38), 0.022, iron, 6)
					k.rod("iron", Vector3(bx + s * 0.93, y, z - 0.38), Vector3(bx + s * 0.93, y, z + 0.38), 0.022, iron, 6)
					k.rod("iron", Vector3(bx + s * 0.93, y + 0.2, z - 0.36), Vector3(bx + s * 0.93, y + 0.2, z + 0.36), 0.014, iron, 5)
				k.bevelled("cloth", Vector3(1.82, 0.12, 0.74), Vector3(bx, y + 0.08, z), Color(0.55, 0.52, 0.45), Basis.IDENTITY, 0.035)
				k.bevelled("cloth", Vector3(1.25, 0.07, 0.8), Vector3(bx + 0.27, y + 0.13, z), Color(0.32, 0.31, 0.25), Basis(Vector3.UP, 0.02 * sz), 0.03)
				k.bevelled("cloth", Vector3(0.1, 0.075, 0.8), Vector3(bx - 0.3, y + 0.14, z), Color(0.44, 0.42, 0.34), Basis(Vector3.UP, 0.02 * sz), 0.03)
				k.ball("cloth", Vector3(0.17, 0.07, 0.29), Vector3(bx - 0.68, y + 0.18, z), Color(0.66, 0.63, 0.56), 12, 6)
			z = sz * (HUT_R - 0.85)
			Geo.solid(hut, Vector3(1.9, 1.6, 0.8), Vector3(bx, 0.8, z))
			for px: float in [-0.93, 0.93]:
				for pz: float in [-0.38, 0.38]:
					k.rod("iron", Vector3(bx + px, 0.04, z + pz), Vector3(bx + px, 1.48, z + pz - sz * 0.17), 0.025, iron, 7)
	for i in 3:
		var at := Vector3(1.6 + float(i) * 0.55, 0.62, -(HUT_R - 0.65))
		Geo.solid(hut, Vector3(0.5, 1.6, 0.45), Vector3(1.6 + float(i) * 0.55, 0.8, -(HUT_R - 0.65)))
		k.bevelled("iron", Vector3(0.52, 1.16, 0.45), at, Color(0.3, 0.37, 0.31), Basis.IDENTITY, 0.012)
		k.bevelled("iron", Vector3(0.46, 1.08, 0.02), at + Vector3(0.0, 0.0, 0.23), Color(0.34, 0.41, 0.35), Basis(Vector3.UP, 0.0), 0.006)
		for j in 3:
			k.box("iron", Vector3(0.2, 0.012, 0.01), at + Vector3(0.0, 0.36 + 0.04 * float(j), 0.243), Color(0.08, 0.1, 0.08))
		k.box("iron", Vector3(0.025, 0.1, 0.03), at + Vector3(0.17, 0.0, 0.25), Color(0.55, 0.55, 0.5))
	# The pot-bellied stove.
	var sx := HUT_LEN * 0.25
	Geo.solid(hut, Vector3(0.6, 0.9, 0.6), Vector3(sx, 0.45, HUT_PIPE_Z))
	var black := Color(0.07, 0.07, 0.075)
	k.bevelled("brick", Vector3(0.9, 0.08, 0.9), Vector3(sx, 0.07, HUT_PIPE_Z), Color(0.8, 0.75, 0.7), Basis.IDENTITY, 0.012)
	k.cyl("iron", 0.2, 0.3, 0.3, Vector3(sx, 0.36, HUT_PIPE_Z), black, 16)
	k.cyl("iron", 0.3, 0.2, 0.3, Vector3(sx, 0.66, HUT_PIPE_Z), black, 16)
	k.torus("iron", 0.3, 0.02, Vector3(sx, 0.51, HUT_PIPE_Z), black.lightened(0.08), Basis.IDENTITY, 16, 5)
	k.cyl("iron", 0.25, 0.25, 0.04, Vector3(sx, 0.83, HUT_PIPE_Z), black.lightened(0.05), 16)
	k.cyl("iron", 0.08, 0.08, 1.4, Vector3(sx, 1.525, HUT_PIPE_Z), black.lightened(0.04), 12)
	for i in 3:
		var a := TAU * float(i) / 3.0
		k.rod("iron", Vector3(sx + cos(a) * 0.16, 0.24, HUT_PIPE_Z + sin(a) * 0.16), Vector3(sx + cos(a) * 0.24, 0.1, HUT_PIPE_Z + sin(a) * 0.24), 0.025, black, 6)
	var glow := Geo.box(hut, Vector3(0.18, 0.12, 0.04), Color.WHITE, Vector3(sx, 0.4, HUT_PIPE_Z - 0.27))
	glow.material_override = Look.glow_mat(Color(1.0, 0.45, 0.15), 2.5)
	# A chair drawn up to it.
	var seat := Vector3(sx + 0.2, 0.46, -0.3)
	var wood := Color(0.42, 0.31, 0.2)
	k.bevelled("beam", Vector3(0.44, 0.04, 0.42), seat, wood, Basis.IDENTITY, 0.012)
	for px: float in [-0.19, 0.19]:
		k.timber("beam", seat + Vector3(px, -0.44, 0.17), seat + Vector3(px, 0.0, 0.17), 0.045, 0.045, wood, Vector3.BACK)
		k.timber("beam", seat + Vector3(px, -0.44, -0.19), seat + Vector3(px, 0.48, -0.23), 0.045, 0.04, wood, Vector3.BACK)
	for y: float in [0.22, 0.4]:
		k.bevelled("beam", Vector3(0.4, 0.08, 0.02), seat + Vector3(0.0, y, -0.215), wood.lightened(0.05), Basis.IDENTITY, 0.006)

func _hut_floor(k: MeshKit) -> void:
	var w := (HUT_R - 0.18) * 2.0
	for i in 21:
		k.box("boards", Vector3(HUT_LEN - 0.2, 0.03, w / 21.0 - 0.008), Vector3(0.0, 0.032, -w * 0.5 + w * (float(i) + 0.5) / 21.0), Color(0.44, 0.36, 0.27).darkened(0.1 * float((i * 7) % 3)))

# The mess: a long table and benches, the serving counter at one end, a desk of papers.
func _furnish_mess(hut: Node3D, k: MeshKit) -> void:
	var wood := Color(0.47, 0.35, 0.23)
	_hut_floor(k)
	# The table with its benches, the counter and the desk are solid.
	Geo.solid(hut, Vector3(4.0, 0.9, 1.8), Vector3(-0.8, 0.45, 0.0))
	for i in 5:
		k.bevelled("beam", Vector3(4.0, 0.045, 0.172), Vector3(-0.8, 0.77, -0.35 + 0.175 * float(i)), wood.darkened(0.07 * float((i * 5) % 3)), Basis.IDENTITY, 0.006)
	for lx: float in [-2.6, -0.8, 1.0]:
		k.bevelled("beam", Vector3(0.08, 0.07, 0.8), Vector3(lx, 0.71, 0.0), wood.darkened(0.15), Basis.IDENTITY, 0.008)
		for s: float in [-1.0, 1.0]:
			k.timber("beam", Vector3(lx, 0.04, s * 0.34), Vector3(lx, 0.7, -s * 0.24), 0.08, 0.05, wood.darkened(0.12), Vector3.RIGHT)
	for sz: float in [-1.0, 1.0]:
		k.bevelled("beam", Vector3(4.0, 0.05, 0.3), Vector3(-0.8, 0.45, sz * 0.75), wood, Basis.IDENTITY, 0.012)
		for lx: float in [-2.6, 1.0]:
			k.bevelled("beam", Vector3(0.06, 0.4, 0.25), Vector3(lx, 0.23, sz * 0.75), wood.darkened(0.15), Basis.IDENTITY, 0.008)
	for i in 6:
		var at := Vector3(-2.4 + float(i) * 0.65, 0.84, 0.25 * (1.0 if i % 2 == 0 else -1.0))
		k.cyl("paint", 0.042, 0.048, 0.1, at, Color(0.86, 0.86, 0.82), 12)
		k.cyl("paint", 0.04, 0.04, 0.004, at + Vector3(0.0, 0.05, 0.0), Color(0.16, 0.1, 0.06), 12)
		k.torus("paint", 0.03, 0.007, at + Vector3(0.055, 0.0, 0.0), Color(0.86, 0.86, 0.82), Basis(Vector3.RIGHT, PI * 0.5), 8, 4)
	# The serving counter across the far end, a big pot on it.
	var cx := HUT_LEN * 0.5 - 0.75
	Geo.solid(hut, Vector3(0.6, 1.0, 2.4), Vector3(cx, 0.5, 0.0))
	for i in 12:
		k.bevelled("beam", Vector3(0.52, 0.9, 0.192), Vector3(cx, 0.47, -1.1 + 0.2 * float(i)), Color(0.3, 0.38, 0.32).darkened(0.05 * float(i % 3)), Basis.IDENTITY, 0.008)
	k.bevelled("beam", Vector3(0.66, 0.05, 2.46), Vector3(cx, 0.95, 0.0), wood.lightened(0.05), Basis.IDENTITY, 0.012)
	var steel := Color(0.5, 0.5, 0.52)
	k.cyl("iron", 0.22, 0.22, 0.28, Vector3(cx, 1.12, 0.5), steel, 18)
	k.cyl("iron", 0.23, 0.16, 0.04, Vector3(cx, 1.28, 0.5), steel.lightened(0.08), 18)
	k.ball("iron", Vector3(0.03, 0.03, 0.03), Vector3(cx, 1.32, 0.5), DARK_IRON, 8, 5)
	for i in 7:
		k.cyl("paint", 0.08, 0.13, 0.025, Vector3(cx, 0.99 + 0.014 * float(i), -0.4), Color(0.8, 0.8, 0.75), 14)
	# A desk of papers and a lamp: the internees' notes.
	var dz := -(HUT_R - 0.75)
	Geo.solid(hut, Vector3(1.0, 0.9, 0.6), Vector3(2.0, 0.45, dz))
	k.bevelled("beam", Vector3(1.04, 0.05, 0.62), Vector3(2.0, 0.76, dz), wood, Basis.IDENTITY, 0.012)
	k.bevelled("beam", Vector3(0.94, 0.12, 0.5), Vector3(2.0, 0.68, dz), wood.darkened(0.12), Basis.IDENTITY, 0.008)
	for lx: float in [-0.45, 0.45]:
		for lz: float in [-0.24, 0.24]:
			k.bevelled("beam", Vector3(0.055, 0.7, 0.055), Vector3(2.0 + lx, 0.38, dz + lz), wood.darkened(0.12), Basis.IDENTITY, 0.008)
	for i in 4:
		k.box("paint", Vector3(0.21, 0.004, 0.3), Vector3(1.75 + float(i) * 0.14, 0.788 + float(i) * 0.004, dz + 0.03), Color(0.86, 0.82, 0.7), Basis(Vector3.UP, float(i) * 0.3 - 0.4))
	var desk_lamp := Geo.cyl(hut, 0.07, 0.12, Color.WHITE, Vector3(2.35, 0.86, -(HUT_R - 0.7)))
	desk_lamp.material_override = Look.glow_mat(Color(1.0, 0.8, 0.5), 1.2)

## Each hut's lights draw this much from the generator.
const HUT_DRAW := 0.015
const HUT_HP := 220
const GREENHOUSE_HP := 150

func _process(delta: float) -> void:
	_process_flag(delta)
	_process_lights(delta)
	# The huts are lit while the generator runs, flickering as it runs dry; a wrecked
	# hut stays dark.
	var level := generator.power_level() if generator != null else 0.0
	var lit := 0
	for h in huts.size():
		var b: CampBuilding = buildings.get(huts[h].name.to_lower())
		var on := level if b == null or not b.is_destroyed() else 0.0
		if on > 0.0:
			lit += 1
		# Two lights and two window panes to a hut, one at each end.
		for k in 2:
			var i := h * 2 + k
			if i < _hut_lights.size():
				_hut_lights[i].visible = on > 0.0
				_hut_lights[i].light_energy = 1.3 * on
			if k == 0 and h < _hut_inner.size():
				_hut_inner[h].visible = on > 0.0
				_hut_inner[h].light_energy = 1.4 * on
			if i < _hut_windows.size():
				_hut_windows[i].emission_energy_multiplier = 2.2 * on
				_hut_windows[i].albedo_color = Color(1.0, 0.85, 0.55) if on > 0.0 else Color(0.12, 0.13, 0.14)
	if generator != null:
		generator.set_draw(self, HUT_DRAW * float(lit) if level > 0.0 else 0.0)

## What creatures make for on the holm: the generator, the wind turbine and the
## buildings still standing.
func targets() -> Array[Structure]:
	var out: Array[Structure] = _keeps()
	# With the camp fallen there's nothing left worth the raid: they go back to the light.
	if turbine != null and not turbine.is_destroyed() and not out.is_empty():
		out.append(turbine)
	return out

func _keeps() -> Array[Structure]:
	var out: Array[Structure] = []
	if generator != null and not generator.is_destroyed():
		out.append(generator)
	for b in buildings.values():
		if not b.is_destroyed():
			out.append(b)
	return out

## The camp has fallen: its generator and every building wrecked (the turbine only
## lights the wire, so it doesn't count).
func fallen() -> bool:
	return _keeps().is_empty()

## The runs of wire torn down.
func wire_down() -> int:
	var n := 0
	for w in wire:
		if w.is_destroyed():
			n += 1
	return n

# A vegetable bed: ridged earth in rows, edged with boards, a few plants coming up.
func _bed(at: Vector2) -> void:
	var b := Node3D.new()
	b.name = "Bed"
	add_child(b)
	b.position = _ground(at)
	_k.xf = b.transform
	_k.box("soil", Vector3(7.0, 0.12, 1.5), Vector3(0.0, 0.03, 0.0), Color(0.44, 0.42, 0.38))
	# Three ridges, hoed up by hand: rounded, and never the same height twice.
	var lift := func(x: float, r: int) -> float: return 0.19 + 0.022 * sin(x * 2.7 + float(r) * 2.0) + 0.012 * sin(x * 9.1 + float(r))
	for r in 3:
		var z0 := -0.45 + float(r) * 0.45
		var n := 22
		for i in n:
			var x0 := -3.3 + 6.6 * float(i) / float(n)
			var x1 := -3.3 + 6.6 * float(i + 1) / float(n)
			var ring := [[-0.21, 0.0], [-0.1, 0.75], [0.0, 1.0], [0.1, 0.75], [0.21, 0.0]]
			for j in 4:
				var p := func(x: float, e: Array) -> Vector3: return Vector3(x, 0.07 + (float(lift.call(x, r)) - 0.07) * float(e[1]), z0 + float(e[0]) + 0.015 * sin(x * 5.0 + float(r)))
				_k.quad("soil", p.call(x0, ring[j]), p.call(x0, ring[j + 1]), p.call(x1, ring[j + 1]), p.call(x1, ring[j]), Color(0.6, 0.57, 0.52).darkened(0.3 if j == 0 or j == 3 else 0.0),
					PackedVector2Array([Vector2(x0, 0.13 * float(j)), Vector2(x0, 0.13 * float(j + 1)), Vector2(x1, 0.13 * float(j + 1)), Vector2(x1, 0.13 * float(j))]))
	for sz: float in [-1.0, 1.0]:
		for i in 3:
			_k.bevelled("beam", Vector3(2.36, 0.2, 0.05), Vector3(-2.37 + 2.37 * float(i), 0.08, sz * 0.78), GREY_WOOD.darkened(0.08 * float((i + 1) % 3)), Basis(Vector3.BACK, 0.008 * sin(float(i * 3) + sz)), 0.01)
		for i in 4:
			_k.bevelled("beam", Vector3(0.06, 0.3, 0.06), Vector3(-3.5 + 2.35 * float(i), 0.08, sz * 0.83), POST_WOOD, Basis.IDENTITY, 0.01)
	for sx: float in [-1.0, 1.0]:
		_k.bevelled("beam", Vector3(0.05, 0.2, 1.56), Vector3(sx * 3.54, 0.08, 0.0), GREY_WOOD.darkened(0.1), Basis.IDENTITY, 0.01)
	_k.xf = Transform3D.IDENTITY
	var plot := CampPlot.new()
	plot.index = beds.size()
	b.add_child(plot)
	plots.append(plot)
	beds.append(b)

# A glasshouse: a timber frame and glazing bars, panes you can see through, a pitched roof.
func _greenhouse(at: Vector2) -> void:
	var gh := Node3D.new()
	gh.name = "Greenhouse"
	add_child(gh)
	gh.position = _ground(at)
	var W := 6.0
	var D := 3.6
	var H := 2.0
	var k := MeshKit.new()
	k.box("brick", Vector3(W, 0.6, D), Vector3(0.0, 0.12, 0.0), Color(0.62, 0.72, 0.74))
	for sz: float in [-1.0, 1.0]:
		k.bevelled("concrete", Vector3(W + 0.12, 0.07, 0.2), Vector3(0.0, 0.44, sz * D * 0.5), CAST, Basis.IDENTITY, 0.015)
	for sx: float in [-1.0, 1.0]:
		k.bevelled("concrete", Vector3(0.2, 0.07, D + 0.12), Vector3(sx * W * 0.5, 0.44, 0.0), CAST, Basis.IDENTITY, 0.015)
	var glass := StandardMaterial3D.new()
	# (Grimy: clean, its whole roof was one white sheet in the moonlight.)
	glass.albedo_color = Color(0.42, 0.52, 0.48, 0.2)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.16
	glass.metallic_specular = 0.55
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	var frame := Color(0.76, 0.76, 0.7)
	var g := MeshKit.new()
	for e: Array in [[Vector3(0, 0, -1), D, W], [Vector3(0, 0, 1), D, W], [Vector3(-1, 0, 0), W, D], [Vector3(1, 0, 0), W, D]]:
		var n: Vector3 = e[0]
		var side := Vector3.UP.cross(n) * (float(e[2]) * 0.5 - 0.02)
		var mid := n * (float(e[1]) * 0.5 - 0.02) + Vector3(0.0, 0.45, 0.0)
		g.quad("glass", mid - side, mid + side, mid + side + Vector3(0.0, H - 0.45, 0.0), mid - side + Vector3(0.0, H - 0.45, 0.0))
		if n.x != 0.0:
			g.tri("glass", mid - side + Vector3(0.0, H - 0.45, 0.0), mid + side + Vector3(0.0, H - 0.45, 0.0), mid + Vector3(0.0, H + 0.36, 0.0))
	var panes: MeshInstance3D = g.finish(gh, {"glass": glass}, false)["glass"]
	var roof: Array[Node3D] = []
	for sz in [-1.0, 1.0]:
		var slope := Geo.box(gh, Vector3(W, 0.03, D * 0.58), Color.WHITE, Vector3(0.0, H + 0.42, sz * D * 0.25))
		slope.rotation.x = sz * 0.55
		slope.material_override = glass
		roof.append(slope)
	# The frame: stout posts and rafters at each bay, thin glazing bars between, a wall
	# plate, a ridge with its iron cresting, gables, and the door in the near side.
	var eave := H - 0.02
	var peak := H + 0.86
	var run := D * 0.5
	for i in 13:
		var x := -W * 0.5 + float(i) * W / 12.0
		var stout := i % 2 == 0
		var w := 0.06 if stout else 0.025
		for sz: float in [-1.0, 1.0]:
			k.bevelled("beam", Vector3(w, eave - 0.45, w), Vector3(x, 0.45 + (eave - 0.45) * 0.5, sz * run), frame, Basis.IDENTITY, 0.008 if stout else 0.0)
			k.timber("beam", Vector3(x, eave, sz * (run + 0.03)), Vector3(x, peak, 0.0), w, w * 0.9, frame.darkened(0.04), Vector3.UP, 0.008 if stout else 0.0)
	for sz: float in [-1.0, 1.0]:
		k.bevelled("beam", Vector3(W + 0.08, 0.08, 0.08), Vector3(0.0, eave, sz * run), frame, Basis.IDENTITY, 0.012)
		k.box("beam", Vector3(W, 0.03, 0.035), Vector3(0.0, 1.25, sz * run), frame.darkened(0.06))
		k.bevelled("rust", Vector3(W + 0.1, 0.04, 0.09), Vector3(0.0, eave - 0.05, sz * (run + 0.09)), Color(0.55, 0.52, 0.48), Basis.IDENTITY, 0.008)
	k.bevelled("beam", Vector3(W + 0.08, 0.1, 0.08), Vector3(0.0, peak + 0.01, 0.0), frame, Basis.IDENTITY, 0.012)
	for i in 21:
		k.cyl("iron", 0.012, 0.002, 0.12, Vector3(-W * 0.5 + W * float(i) / 20.0, peak + 0.11, 0.0), Color(0.3, 0.32, 0.3), 5)
	for sx: float in [-1.0, 1.0]:
		var x := sx * W * 0.5
		k.bevelled("beam", Vector3(0.07, 0.08, D), Vector3(x, eave, 0.0), frame, Basis.IDENTITY, 0.012)
		for i in 5:
			var z := -run + D * float(i + 1) / 6.0
			var top := lerpf(peak, eave, absf(z) / run)
			k.box("beam", Vector3(0.03, top - 0.45, 0.03), Vector3(x, 0.45 + (top - 0.45) * 0.5, z), frame.darkened(0.04))
	# The door, a cinder step before it, and boards over a pane that went in the war.
	k.bevelled("beam", Vector3(0.07, 1.6, 0.05), Vector3(-0.42, 1.25, -run - 0.02), frame.lightened(0.05), Basis.IDENTITY, 0.01)
	k.bevelled("beam", Vector3(0.07, 1.6, 0.05), Vector3(0.42, 1.25, -run - 0.02), frame.lightened(0.05), Basis.IDENTITY, 0.01)
	for y: float in [0.52, 1.2, 1.95]:
		k.bevelled("beam", Vector3(0.84, 0.09, 0.05), Vector3(0.0, y, -run - 0.025), frame.lightened(0.05), Basis.IDENTITY, 0.01)
	k.box("iron", Vector3(0.03, 0.1, 0.03), Vector3(0.36, 1.22, -run - 0.06), DARK_IRON)
	k.bevelled("concrete", Vector3(1.1, 0.16, 0.4), Vector3(0.0, 0.04, -run - 0.22), CAST.darkened(0.1), Basis.IDENTITY, 0.02)
	for i in 3:
		k.bevelled("beam", Vector3(0.94, 0.15, 0.02), Vector3(2.0, 0.65 + 0.17 * float(i), run + 0.03), GREY_WOOD.darkened(0.08 * float(i)), Basis(Vector3.BACK, 0.03 * float(i - 1)), 0.005)
	var body := CampBuilding.new("greenhouse", GREENHOUSE_HP, Vector3(W, H + 0.8, D))
	body.visual = gh
	body.position = gh.position
	body.breakable.append(panes)
	body.breakable.append_array(roof)
	add_child(body)
	buildings["greenhouse"] = body
	greenhouse = gh
	# Its staging inside, worked from the doorway on the side facing the parade ground.
	for sz: float in [-1.0, 1.0]:
		for i in 4:
			k.bevelled("beam", Vector3(W - 0.5, 0.035, 0.17), Vector3(0.0, 0.52, sz * (0.42 + 0.19 * float(i))), GREY_WOOD.darkened(0.07 * float((i * 5) % 3)), Basis.IDENTITY, 0.006)
	k.box("soil", Vector3(W - 0.3, 0.02, D - 0.3), Vector3(0.0, 0.43, 0.0), Color(0.6, 0.57, 0.52))
	for i in 8:
		var px := -2.5 + 0.68 * float(i)
		var pz := 1.28 if i % 3 != 0 else -1.28
		k.cyl("paint", 0.055, 0.075, 0.13, Vector3(px, 0.6, pz), Color(0.6, 0.3, 0.19), 12)
		k.cyl("soil", 0.066, 0.066, 0.01, Vector3(px, 0.66, pz), Color(0.5, 0.4, 0.3), 12)
	k.finish(gh)
	var plot := CampPlot.new()
	plot.index = 3
	plot.under_glass = true
	plot.length = W - 1.2
	plot.position = Vector3(0.0, 0.0, -D * 0.5 - 0.05)
	plot.plants_offset = Vector3(0.0, 0.3, D * 0.5)
	gh.add_child(plot)
	plots.append(plot)

# ---- the wind turbine's lights ----

## On the knoll north-west of the wire, clear of the keepers' way round it.
const TURBINE_AT := Vector2(41.0, -10.2)
const BULB_EVERY := 1.3
const BULB_HANG := 2.15
const BULB_SAG := 0.2
## One real light to this many bulbs (the rest just glow).
const LIGHT_EVERY := 5
const BULB_WARM := Color(1.0, 0.78, 0.45)
## Creatures inside the lit wire go this much slower: they hate the light.
const LIT_SLOW := 0.85
const BLINK := 0.35

# Strings of bulbs round the inside of the wire, hung from the fence's own posts and
# sagging between them, and the power line on poles from the turbine's cabinet to the
# north fence.
func _string_lights_round(corners: Array) -> void:
	var cable := Color(0.07, 0.07, 0.07)
	var bulbs: Array[Vector3] = []
	for i in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		var length := a.distance_to(b)
		var dir := (b - a) / length
		var inward := (Terrain.CAMP_C - (a + b) * 0.5).normalized() * 0.18
		var at: Array[float] = []
		for run: Array[float] in _post_runs(length, i == 3):
			at.append_array(run)
		var hooks: Array[Vector3] = []
		for s in at:
			var post := _ground(a + dir * s) + Vector3(0.0, BULB_HANG, 0.0)
			hooks.append(post + Vector3(inward.x, 0.0, inward.y))
			_thin.rod("rope", post, hooks.back() + Vector3(0.0, 0.01, 0.0), 0.012, cable, 4)
		for k in at.size() - 1:
			_thin.hang("rope", hooks[k], hooks[k + 1], BULB_SAG, 0.011, cable, 10, 4)
			var n := maxi(1, roundi((at[k + 1] - at[k]) / BULB_EVERY))
			for j in n:
				var t := (float(j) + 0.5) / float(n)
				# (None under the corner towers.)
				if absf(lerpf(at[k], at[k + 1], t) - length * 0.5) > length * 0.5 - 1.5:
					continue
				var p := hooks[k].lerp(hooks[k + 1], t) - Vector3(0.0, BULB_SAG * 4.0 * t * (1.0 - t), 0.0)
				_thin.cyl("rope", 0.026, 0.032, 0.07, p - Vector3(0.0, 0.03, 0.0), cable, 6)
				bulbs.append(p - Vector3(0.0, 0.13, 0.0))
	# The bulbs: one multimesh, one glowing material to switch.
	_bulb_mat = StandardMaterial3D.new()
	_bulb_mat.albedo_color = Color(0.3, 0.28, 0.24)
	_bulb_mat.emission_enabled = true
	_bulb_mat.emission = BULB_WARM
	_bulb_mat.emission_energy_multiplier = 0.0
	_bulb_mat.roughness = 0.3
	var sphere := SphereMesh.new()
	sphere.radius = 0.08
	sphere.height = 0.18
	sphere.radial_segments = 8
	sphere.rings = 4
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = sphere
	mm.instance_count = bulbs.size()
	for i in bulbs.size():
		mm.set_instance_transform(i, Transform3D(Basis(), bulbs[i]))
	_bulbs = MultiMeshInstance3D.new()
	_bulbs.multimesh = mm
	_bulbs.material_override = _bulb_mat
	_bulbs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_bulbs)
	for i in range(0, bulbs.size(), LIGHT_EVERY):
		var l := OmniLight3D.new()
		l.position = bulbs[i] - Vector3(0.0, 0.1, 0.0)
		l.light_color = BULB_WARM
		l.omni_range = 7.5
		l.light_energy = 0.0
		Shades.may(l, 0.6, 0.05)
		l.visible = false
		add_child(l)
		_string_lights.append(l)
	# The power line: from the cabinet, on two poles, to the north fence.
	var start := turbine.cable_point()
	var end := _ground(Vector2(TURBINE_AT.x + 0.5, Terrain.CAMP_C.y - Terrain.CAMP_HALF.y)) + Vector3(0.0, BULB_HANG + 0.1, 0.0)
	var poles: Array[Vector3] = []
	for t in [0.4, 0.75]:
		var g := start.lerp(end, t)
		var foot := _ground(Vector2(g.x + 0.8, g.z))
		_k.cyl("beam", 0.1, 0.075, 3.7, foot + Vector3(0.0, 1.55, 0.0), POST_WOOD, 10)
		_k.bevelled("beam", Vector3(0.8, 0.1, 0.09), foot + Vector3(0.0, 3.18, 0.06), POST_WOOD.darkened(0.08), Basis.IDENTITY, 0.012)
		for sx: float in [-1.0, 1.0]:
			_k.timber("beam", foot + Vector3(sx * 0.3, 3.15, 0.08), foot + Vector3(0.0, 2.8, 0.08), 0.04, 0.03, POST_WOOD, Vector3.BACK)
		for sx: float in [-0.3, 0.0, 0.3]:
			_k.cyl("paint", 0.045, 0.03, 0.1, foot + Vector3(sx, 3.27, 0.06), Color(0.75, 0.72, 0.64), 8)
		for j in 5:
			_k.rod("rust", foot + Vector3(0.0, 1.0 + 0.35 * float(j), 0.0), foot + Vector3(0.18 * (1.0 if j % 2 == 0 else -1.0), 1.0 + 0.35 * float(j), 0.0), 0.01, Color(0.5, 0.42, 0.38), 5)
		poles.append(foot + Vector3(0.0, 3.25, 0.0))
	var pts: Array[Vector3] = [start]
	pts.append_array(poles)
	pts.append(end)
	for i in pts.size() - 1:
		var prev: Vector3 = pts[i]
		for j in range(1, 5):
			var t := float(j) / 4.0
			var cur: Vector3 = pts[i].lerp(pts[i + 1], t) - Vector3(0.0, sin(t * PI) * 0.3, 0.0)
			_thin.rod("rope", prev, cur, 0.013, cable, 4)
			prev = cur

func _on_turbine_struck() -> void:
	_blink_t = BLINK
	if lights_level > 0.1 and turbine != null:
		Audio.ambient_sfx("crackle", turbine.global_position + Vector3(0.0, 1.0, 0.0), -10.0, 0.2)

## Whether the lights round the wire should be on: from dusk to dawn, with the turbine standing.
func lights_wanted() -> bool:
	return (Cycle.phase == Cycle.Phase.DUSK or Cycle.phase == Cycle.Phase.NIGHT) and turbine != null and turbine.generating()

func _process_lights(delta: float) -> void:
	if _bulb_mat == null:
		return
	_blink_t = maxf(0.0, _blink_t - delta)
	var want := 1.0 if lights_wanted() else 0.0
	if want > 0.0:
		if _blink_t > 0.0:
			# Struck: the whole string blinks out for a moment.
			want = 0.0
		elif turbine.health_ratio() < 0.5:
			# Badly damaged: the power stutters, the bulbs dip and flicker.
			_flick_t -= delta
			if _flick_t <= 0.0:
				_flick_t = randf_range(0.05, 0.9)
			if _flick_t < 0.12:
				want = randf_range(0.1, 0.5)
	lights_level = want if want < lights_level or _blink_t > 0.0 else move_toward(lights_level, want, delta * 3.0)
	_bulb_mat.emission_energy_multiplier = 4.5 * lights_level
	_bulb_mat.albedo_color = Color(0.3, 0.28, 0.24).lerp(Color(1.0, 0.9, 0.7), lights_level)
	for l in _string_lights:
		l.visible = lights_level > 0.02
		l.light_energy = 1.5 * lights_level

func _physics_process(_delta: float) -> void:
	# The lit wire: creatures inside it slow down (they hate the light).
	if lights_level < 0.5:
		return
	for e in get_tree().get_nodes_in_group("enemies"):
		if e is Enemy and Terrain.in_camp(e.global_position.x, e.global_position.z):
			e.speed_mult *= LIT_SLOW

## The camp's lights hold the fog off the wire while they burn (FogBank).
func fog_hole() -> Vector3:
	var c := Terrain.CAMP_C
	return Vector3(c.x, c.y, 15.0 * clampf(lights_level, 0.0, 1.0))
