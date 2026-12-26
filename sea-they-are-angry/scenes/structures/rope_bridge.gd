class_name RopeBridge
extends Node3D
## The rope bridge to the holm, after Carrick-a-Rede's: wooden slats laid on two deck
## ropes, a handrope each side tied off to posts on the clifftops, hanging in a sag over
## the gully of sea. It moves like the real one: every footfall bounces it, a keeper's
## weight sinks it where they stand, and the walking and the wind set it swinging from
## side to side, the deck tipping as it goes.
##
## The deck's collision is one surface, rebuilt each physics step as the bridge moves
## (now and then, when there's no keeper by it), with the rope sides as walls and a ramp into the ground at each end, so there is no
## seam to catch a foot on. Keepers on it are carried sideways as it swings.

const SEGMENTS := 24
## How far the middle hangs below the ends (m).
const SAG := 0.6
const WIDTH := 1.0
const RAIL_H := 1.0
const SLATS := 3
## The swing from side to side, then the first two ways it bounces up and down:
## natural frequency (Hz) and how quickly each dies away (damping ratio).
const SWAY_HZ := 0.5
const BOUNCE_HZ := [1.25, 2.3]
const SWAY_DAMP := 0.06
const BOUNCE_DAMP := 0.12
## A footfall's kick to the bounce and to the sway. A walker's weight goes onto each
## foot in turn, but never evenly: the sway takes an uneven push from each step, so a
## keeper crossing sets it swinging further and further, like the real one.
const STEP_BOUNCE := 0.45
const STEP_SWAY := 0.22
const STEP_EVERY := 0.4
## How far the deck sinks under one keeper's weight, where they stand.
const WEIGHT_SAG := 0.14
## How hard the wind across the gully pushes the sway.
const WIND_PUSH := 0.05
const MAX_SWAY := 0.45
const MAX_BOUNCE := 0.18
const ROPE := Color(0.5, 0.42, 0.3)
## How far back onto each clifftop the deck's ramp starts (m).
const RAMP := 1.4

var a := Vector3.ZERO
var b := Vector3.ZERO
var _along := Vector3.FORWARD
var _side := Vector3.RIGHT
var _sway := 0.0
var _sway_v := 0.0
var _bounce := [0.0, 0.0]
var _bounce_v := [0.0, 0.0]
var _load := PackedFloat32Array()
var _seg_len := 1.0
var _slats: MultiMesh
var _cords: MultiMesh
var _shape: ConcavePolygonShape3D
var _ramp := [Vector3.ZERO, Vector3.ZERO]
# Each joint of the deck, and which way is sideways and up there with the deck tipped:
# worked out once a step (_place_all).
var _joints := PackedVector3Array()
var _across := PackedVector3Array()
var _over := PackedVector3Array()
# How each slat lies in its own length of the deck.
var _slat_in: Array[Transform3D] = []
# With no keeper by it, the collision is only rebuilt one step in this many.
const REST := 8
var _step := 0
var _steps := {}           # keeper -> [time to next footfall, left foot next]

func _init(from: Vector3, to: Vector3) -> void:
	a = from
	b = to
	name = "RopeBridge"

func _ready() -> void:
	add_to_group("bridge")
	var flat := Vector3(b.x - a.x, 0.0, b.z - a.z)
	_along = flat.normalized()
	_side = _along.cross(Vector3.UP).normalized()
	_load.resize(SEGMENTS + 1)
	_joints.resize(SEGMENTS + 1)
	_across.resize(SEGMENTS + 1)
	_over.resize(SEGMENTS + 1)
	_seg_len = _chord() / float(SEGMENTS)
	for i in SEGMENTS:
		for k in SLATS:
			var off := (float(k) + 0.5) / float(SLATS) * _seg_len - _seg_len * 0.5
			var turn := Basis(Vector3.UP, (float((i * 7 + k * 3) % 5) - 2.0) * 0.02).scaled(Vector3(WIDTH + 0.08 * float((i + k) % 2), 1.0, 1.0))
			_slat_in.append(Transform3D(turn, Vector3(0.0, -0.025, off)))
	var deck_body := StaticBody3D.new()
	deck_body.name = "Deck"
	deck_body.collision_layer = 1
	deck_body.collision_mask = 0
	add_child(deck_body)
	_shape = ConcavePolygonShape3D.new()
	_shape.backface_collision = true
	var cs := CollisionShape3D.new()
	cs.shape = _shape
	deck_body.add_child(cs)
	# Where each end's ramp starts, back on the clifftop, a little below the grass.
	for e in 2:
		var end: Vector3 = a if e == 0 else b
		var back: Vector3 = -_along if e == 0 else _along
		var r: Vector3 = end + back * RAMP
		r.y = minf(Terrain.height_at(r.x, r.z), end.y) - 0.12
		_ramp[e] = r
	# The slats are one multimesh and every length of rope another: they're all set where
	# the bridge hangs each step (_place_all).
	var plank := MeshKit.new()
	plank.bevelled("beam", Vector3(1.0, 0.05, _seg_len / float(SLATS) * 0.82), Vector3.ZERO, Color.WHITE, Basis.IDENTITY, 0.012)
	for sx: float in [-0.44, 0.44]:
		plank.torus("beam", 0.055, 0.014, Vector3(sx, -0.02, 0.0), Color(0.75, 0.62, 0.42), Basis(Vector3.BACK, PI * 0.5), 8, 4)
	_slats = _many(plank, SEGMENTS * SLATS, "Slats", true)
	for i in SEGMENTS * SLATS:
		_slats.set_instance_color(i, Color(0.52, 0.42, 0.30).darkened(0.1 * float((i * 7) % 4)).lerp(Color(0.48, 0.47, 0.43), 0.35 * float((i * 5) % 3) * 0.5))
	var cord := MeshKit.new()
	cord.cyl("rope", 0.022, 0.022, 1.0, Vector3.ZERO, ROPE, 7, Basis.IDENTITY, 0.0, TAU, false)
	_cords = _many(cord, SEGMENTS * 4 + (SEGMENTS + 1) * 2, "Ropes", false)
	for i in _cords.instance_count:
		_cords.set_instance_color(i, Color.WHITE if i < SEGMENTS * 4 else Color(0.82, 0.82, 0.8))
	_build_posts()
	_build_ends()
	_place_all()
	_update_shape()

# `n` of whatever's drawn in `k` (one surface), each to be put where it goes.
func _many(k: MeshKit, n: int, named: String, shadows: bool) -> MultiMesh:
	var hold := Node3D.new()
	var mi: MeshInstance3D = k.finish(hold).values()[0]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mi.mesh
	mm.instance_count = n
	var mmi := MultiMeshInstance3D.new()
	mmi.name = named
	mmi.multimesh = mm
	mmi.material_override = mi.material_override
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	hold.free()
	return mm

# A pair of stout posts at each end, the handropes tied off to them.
func _build_posts() -> void:
	var k := MeshKit.new()
	k.xf = global_transform.affine_inverse()
	for end in [a, b]:
		var back: Vector3 = -_along if end == a else _along
		for sx in [-1.0, 1.0]:
			var p: Vector3 = end + back * 0.35 + _side * sx * (WIDTH * 0.5 + 0.12)
			p.y = Terrain.height_at(p.x, p.z)
			var body := StaticBody3D.new()
			body.collision_layer = 4
			body.collision_mask = 0
			add_child(body)
			Geo.thin(body)
			Geo.box_shape(body, Vector3(0.18, RAIL_H + 0.5, 0.18), p + Vector3(0.0, (RAIL_H + 0.5) * 0.5, 0.0))
			# A squared baulk set deep, leaning back against the pull, its head weathered.
			var tone := Color(0.40, 0.33, 0.25).darkened(0.08 * float(sx > 0.0))
			var head := p + Vector3(0.0, RAIL_H + 0.42, 0.0) + back * 0.06
			k.timber("beam", p - Vector3(0.0, 0.5, 0.0), head, 0.17, 0.17, tone, back, 0.022)
			k.cyl("beam", 0.1, 0.03, 0.05, head + Vector3(0.0, 0.02, 0.0), tone.lightened(0.15), 4, Basis(Vector3.UP, atan2(back.x, back.z) + PI * 0.25))
			# The handrope's turns round it, and the deck rope's lower down.
			var hand := _rope_at(0.0 if end == a else 1.0, sx * (WIDTH * 0.5 + 0.06), RAIL_H)
			var deck := _rope_at(0.0 if end == a else 1.0, sx * WIDTH * 0.5, -0.06)
			for t in 4:
				k.torus("rope", 0.115, 0.02, Vector3(p.x, hand.y - 0.05 + 0.036 * float(t), p.z) + back * 0.05, ROPE.darkened(0.06 * float(t % 2)), Basis(Vector3.RIGHT, 0.05 * float(t - 1)), 8, 5)
			k.rod("rope", hand, Vector3(p.x, hand.y, p.z) - back * 0.06, 0.022, ROPE, 7)
			k.rod("rope", deck, Vector3(p.x, maxf(deck.y, p.y + 0.06), p.z), 0.024, ROPE, 7)
			# Back stay: from the post's head to an iron pin driven in the rock behind.
			var pin: Vector3 = p + back * 1.05 + _side * sx * 0.35
			pin.y = Terrain.height_at(pin.x, pin.z)
			k.rod("iron", pin - Vector3(0.0, 0.2, 0.0) - back * 0.05, pin + Vector3(0.0, 0.16, 0.0) + back * 0.05, 0.024, Color(0.26, 0.17, 0.12), 6)
			k.torus("iron", 0.04, 0.012, pin + Vector3(0.0, 0.17, 0.0) + back * 0.05, Color(0.26, 0.17, 0.12), Basis(_side, PI * 0.5), 8, 4)
			k.hang("rope", Vector3(p.x, hand.y + 0.03, p.z) + back * 0.12, pin + Vector3(0.0, 0.13, 0.0), 0.04, 0.02, ROPE, 5, 6)
	k.finish(self)

# Where the deck comes ashore: a sill the deck ropes run over, and boards down the ramp a
# keeper walks off by, their far edge let into the turf.
func _build_ends() -> void:
	var k := MeshKit.new()
	k.xf = global_transform.affine_inverse()
	var face := Basis(_side, Vector3.UP, _side.cross(Vector3.UP))
	for e in 2:
		var end: Vector3 = a if e == 0 else b
		var back: Vector3 = -_along if e == 0 else _along
		var lip := _rope_at(float(e), 0.0, 0.0)
		k.bevelled("beam", Vector3(WIDTH + 0.5, 0.2, 0.22), lip + back * 0.04 - Vector3(0.0, 0.14, 0.0), Color(0.34, 0.27, 0.2), face, 0.025)
		var r: Vector3 = _ramp[e]
		var n := 6
		for i in n:
			var t := (float(i) + 0.5) / float(n) * 0.78
			var p := lip.lerp(r, t)
			p.y -= 0.03
			var z := (r - lip).normalized()
			var x := Vector3.UP.cross(z).normalized()
			k.bevelled("beam", Vector3(WIDTH + 0.1 * float((i * 5) % 3 - 1), 0.05, RAMP * 0.78 / float(n) * 0.86), p, Color(0.50, 0.41, 0.31).darkened(0.09 * float((i * 5) % 4)), Basis(x, z.cross(x), z) * Basis(Vector3.UP, 0.02 * float((i * 3) % 3 - 1)), 0.012)
	k.finish(self)

func _chord() -> float:
	return a.distance_to(b)

## Where the deck is at u (0 at the main island's end, 1 at the holm's), `lateral`
## metres to the side, as it hangs and moves right now.
func deck_point(u: float, lateral: float = 0.0) -> Vector3:
	u = clampf(u, 0.0, 1.0)
	var y := lerpf(a.y, b.y, u) - SAG * 4.0 * u * (1.0 - u)
	y += float(_bounce[0]) * sin(PI * u) + float(_bounce[1]) * sin(TAU * u) - _load_at(u)
	var sway := _sway * sin(PI * u)
	var p := a.lerp(b, u)
	p.y = y
	# It swings like a hammock: out to the side and a little up, tipping the deck.
	return p + _side * (sway + lateral * cos(_roll(u))) + Vector3.UP * (absf(sway) * 0.25 + lateral * sin(_roll(u)))

func _roll(u: float) -> float:
	return -_sway * 0.9 * sin(PI * u)

func _load_at(u: float) -> float:
	var f := u * float(SEGMENTS)
	var i := clampi(int(f), 0, SEGMENTS - 1)
	return lerpf(_load[i], _load[i + 1], f - float(i))

func _physics_process(delta: float) -> void:
	if delta <= 0.0:
		return
	var target := PackedFloat32Array()
	target.resize(SEGMENTS + 1)
	# Who is on it: their weight sinks it, their footfalls bounce and sway it.
	var near := false
	for k in get_tree().get_nodes_in_group("player"):
		var n := k as Node3D
		if n == null:
			continue
		var c := Terrain.bridge_coords(n.global_position.x, n.global_position.z)
		near = near or (c.x > -0.3 and c.x < 1.3 and c.y < 4.0)
		if c.x < 0.0 or c.x > 1.0 or c.y > WIDTH or absf(n.global_position.y - deck_point(c.x).y) > 1.2:
			_steps.erase(n)
			continue
		for i in SEGMENTS + 1:
			var d := (float(i) / float(SEGMENTS) - c.x) / 0.12
			target[i] += WEIGHT_SAG * exp(-d * d) * sin(PI * clampf(c.x, 0.0, 1.0)) * 1.4
		var v := Vector2(n.get("velocity").x, n.get("velocity").z).length() if n.get("velocity") != null else 0.0
		var st: Array = _steps.get(n, [0.0, true])
		if v > 0.6:
			st[0] = float(st[0]) - delta * v / 3.5
			if float(st[0]) <= 0.0:
				st[0] = STEP_EVERY
				st[1] = not bool(st[1])
				_footfall(c.x, 1.0 if bool(st[1]) else -1.0, v)
		_steps[n] = st
	for i in SEGMENTS + 1:
		_load[i] = lerpf(_load[i], target[i], minf(1.0, delta * 5.0))
	var before := {}
	for n in _steps.keys():
		if is_instance_valid(n):
			var c := Terrain.bridge_coords(n.global_position.x, n.global_position.z)
			before[n] = deck_point(c.x)
	# The wind across the gully leans on it, gusting.
	var wind: Vector3 = Weather.wind_now
	var push := wind.dot(_side) * WIND_PUSH
	_sway_v += (-pow(TAU * SWAY_HZ, 2.0) * _sway - 2.0 * SWAY_DAMP * TAU * SWAY_HZ * _sway_v + push) * delta
	_sway = clampf(_sway + _sway_v * delta, -MAX_SWAY, MAX_SWAY)
	for m in 2:
		var w := TAU * float(BOUNCE_HZ[m])
		_bounce_v[m] = float(_bounce_v[m]) + (-w * w * float(_bounce[m]) - 2.0 * BOUNCE_DAMP * w * float(_bounce_v[m])) * delta
		_bounce[m] = clampf(float(_bounce[m]) + float(_bounce_v[m]) * delta, -MAX_BOUNCE, MAX_BOUNCE)
	_place_all()
	_step += 1
	if near or _step % REST == 0:
		_update_shape()
	# Carry whoever is on it sideways with the deck as it swings.
	for n in before.keys():
		var c := Terrain.bridge_coords(n.global_position.x, n.global_position.z)
		var moved: Vector3 = deck_point(c.x) - before[n]
		n.global_position += Vector3(moved.x, 0.0, moved.z)

func _footfall(u: float, foot: float, speed: float) -> void:
	var k := clampf(speed / 4.5, 0.4, 1.5)
	_bounce_v[0] = float(_bounce_v[0]) - STEP_BOUNCE * k * sin(PI * u)
	_bounce_v[1] = float(_bounce_v[1]) - STEP_BOUNCE * 0.6 * k * sin(TAU * u)
	_sway_v += STEP_SWAY * k * (foot * 0.4 + randf_range(-1.0, 1.0)) * sin(PI * u)
	if randf() < 0.35:
		Audio.sfx("creak", deck_point(u), -14.0, 0.25)

## How far it is swinging (m at the middle): for tests and for keepers to feel it.
func sway() -> float:
	return _sway

func _place_all() -> void:
	var n := SEGMENTS
	var home := global_transform.affine_inverse()
	for i in n + 1:
		var u := float(i) / float(n)
		var roll := _roll(u)
		_joints[i] = deck_point(u)
		_across[i] = _side * cos(roll) + Vector3.UP * sin(roll)
		_over[i] = Vector3.UP * cos(roll) - _side * sin(roll)
	for i in n:
		var p0 := _joints[i]
		var p1 := _joints[i + 1]
		var z := (p1 - p0).normalized()
		var x := _side.rotated(z, -_roll((float(i) + 0.5) / float(n)))
		x = (x - z * x.dot(z)).normalized()
		var at := home * Transform3D(Basis(x, z.cross(x).normalized(), z), (p0 + p1) * 0.5)
		for k in SLATS:
			_slats.set_instance_transform(i * SLATS + k, at * _slat_in[i * SLATS + k])
	# The two deck ropes, the two handropes, and the uprights between them.
	const HAND := WIDTH * 0.5 + 0.06
	for i in n + 1:
		var p := _joints[i]
		var x := _across[i]
		var y := _over[i]
		var deck_l := p - x * WIDTH * 0.5 - y * 0.06
		var deck_r := p + x * WIDTH * 0.5 - y * 0.06
		var hand_l := p - x * HAND + y * RAIL_H
		var hand_r := p + x * HAND + y * RAIL_H
		_rope_between(4 * n + i * 2, home, hand_l, deck_l)
		_rope_between(4 * n + i * 2 + 1, home, hand_r, deck_r)
		if i == n:
			break
		p = _joints[i + 1]
		x = _across[i + 1]
		y = _over[i + 1]
		_rope_between(i, home, deck_l, p - x * WIDTH * 0.5 - y * 0.06)
		_rope_between(n + i, home, deck_r, p + x * WIDTH * 0.5 - y * 0.06)
		_rope_between(2 * n + i, home, hand_l, p - x * HAND + y * RAIL_H)
		_rope_between(3 * n + i, home, hand_r, p + x * HAND + y * RAIL_H)

# The deck's collision: its walking surface from ramp to ramp, and the rope sides as
# walls a keeper can't step over (both faces collide).
func _update_shape() -> void:
	var f := PackedVector3Array()
	var hw := WIDTH * 0.5
	var rows: Array = []
	var r0: Vector3 = _ramp[0]
	var r1: Vector3 = _ramp[1]
	rows.append([r0 - _side * hw, r0 + _side * hw])
	for i in SEGMENTS + 1:
		rows.append([_joints[i] - _across[i] * hw, _joints[i] + _across[i] * hw])
	rows.append([r1 - _side * hw, r1 + _side * hw])
	for i in rows.size() - 1:
		var l0: Vector3 = rows[i][0]
		var q0: Vector3 = rows[i][1]
		var l1: Vector3 = rows[i + 1][0]
		var q1: Vector3 = rows[i + 1][1]
		f.append_array([l0, l1, q0, q0, l1, q1])
		# The sides, only over the gully (the ramps are open to the clifftop).
		if i > 0 and i < rows.size() - 2:
			for e in [[l0, l1], [q0, q1]]:
				var p0: Vector3 = e[0]
				var p1: Vector3 = e[1]
				var up := Vector3.UP * (RAIL_H + 0.2)
				f.append_array([p0, p1, p0 + up, p0 + up, p1, p1 + up])
	_shape.set_faces(f)

# A point on one of the ropes: across the deck by `lat`, `up` above it, tipped with it.
func _rope_at(u: float, lat: float, up: float) -> Vector3:
	var base := deck_point(u)
	var roll := _roll(u)
	var s := _side * cos(roll) + Vector3.UP * sin(roll)
	var n := Vector3.UP * cos(roll) - _side * sin(roll)
	return base + s * lat + n * up

func _rope_between(which: int, home: Transform3D, p0: Vector3, p1: Vector3) -> void:
	var d := p1 - p0
	var l := d.length()
	if l < 0.001:
		return
	var y := d / l
	var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
	var z := x.cross(y)
	_cords.set_instance_transform(which, home * Transform3D(Basis(x, y * l, z), (p0 + p1) * 0.5))
