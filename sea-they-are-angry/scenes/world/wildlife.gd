class_name Wildlife
extends Node3D
## What lives round the rock and the harbour, and makes them seem like places: seabirds
## (GullFlocks), shoals under the surface and a fish jumping clear of it, seals hauled out
## and bottling, porpoises going by, a whale far off once in a while, moon jellies, and
## crabs on the shingle. None of it can be hurt and none of it does any harm.
##
## It knows about the fog before you do. When the fog comes in the birds go up all at
## once and are gone, the seals slide off the rocks, the fish go down, and there is
## nothing but the sea to hear; when it lifts they come back. Every machine on the LAN has
## its own (like the weather).

const SEA := Terrain.SEA_LEVEL
const SHOALS := [["mackerel", 70, 0.42, 1.25, 1.9], ["saithe", 30, 0.55, 0.85, 1.6], ["herring", 90, 0.28, 1.15, 1.7]]
const JELLIES := 16
const CRABS := 14
const JUMP_EVERY := Vector2(5.0, 16.0)
const POD_EVERY := Vector2(28.0, 70.0)
const WHALE_EVERY := Vector2(70.0, 200.0)
const BOIL_EVERY := Vector2(45.0, 110.0)
const BOIL_FOR := Vector2(9.0, 16.0)

## 1: here whatever the hour; 0: gone; -1: by the clock and the wind (GullFlocks.wanted).
var hold := -1
var here := false
var birds: GullFlocks
var shoals: Array[Shoal] = []
var seals: Array[Seal] = []
## Open water near the shore, and further off (Vector2s); beds for seals: [place, yaw];
## shingle for crabs.
var waters: Array = []
var offing: Array = []
var beds: Array = []
var shingle: Array = []
## Where the pod and the whale go by: a middle, how far off it, and between which bearings.
var lane_c := Vector2.ZERO
var lane_r := 27.0
var whale_r := 44.0
var lane_arc := Vector2(0.0, TAU)

## Fish coming up to feed off the shore now and then (the fishing has its own).
var boils := true

var _boil: Boil
var _boil_t := 22.0
var _dive_t := 0.0
var _jump: MeshInstance3D
var _jump_v := Vector3.ZERO
var _jump_t := 4.0
var _pod: Array[MeshInstance3D] = []
var _pod_t := 14.0
var _pod_k := -1.0
var _pod_way: Array = []
var _pod_blew: Array = []
var _whale: MeshInstance3D
var _whale_t := 40.0
var _whale_k := -1.0
var _whale_way: Array = []
var _whale_blew := false
var _jellies: MultiMesh
var _jelly_at: Array = []
var _jelly_here := 0.0
var _crabs: MultiMesh
var _crab_at: Array = []
var _crab_mmi: MultiMeshInstance3D
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	name = "Wildlife"
	_rng.randomize()
	if Terrain.chapter == 2:
		_harbour()
	else:
		_rock()
	for row: Array in SHOALS:
		var s := Shoal.new()
		s.kind = row[0]
		s.count = row[1]
		s.length = row[2]
		s.pace = row[3]
		s.width = row[4]
		s.waters = waters
		s.here = false
		add_child(s)
		shoals.append(s)
	for i in beds.size() + 3:
		var s := Seal.new()
		s.waters = waters if i % 2 == 0 else offing
		if i < beds.size():
			s.bed = beds[i][0]
			s.bed_yaw = beds[i][1]
		s.here = false
		add_child(s)
		seals.append(s)
	_build_jump()
	_build_pod()
	_build_jellies()
	_build_crabs()

# ---- where things are ----

func _deep(x: float, z: float, by: float = 0.9) -> bool:
	return Terrain.height_at(x, z) < SEA - by

# Rings of open water a little off a shore, going out from a middle.
func _ring_waters(c: Vector2, from: float, to: float, off: float, out: Array) -> void:
	for i in 40:
		var a := TAU * float(i) / 40.0
		var d := Vector2(sin(a), cos(a))
		var r := from
		while r < to and not _deep(c.x + d.x * r, c.y + d.y * r):
			r += 0.5
		if r >= to:
			continue
		var p := c + d * (r + off)
		if _deep(p.x, p.y) and _deep(p.x + 1.4, p.y) and _deep(p.x - 1.4, p.y) and _deep(p.x, p.y + 1.4) and _deep(p.x, p.y - 1.4):
			out.append(p)

# Everything lying about near the water's level (driftwood, boulders, a jetty's posts), so
# that no seal is put down inside it. Gathered once.
var _clutter: Array[AABB] = []

func _clear_ground(p: Vector3) -> bool:
	if _clutter.is_empty():
		for m: MeshInstance3D in get_parent().find_children("*", "MeshInstance3D", true, false):
			# (Hidden or not: driftwood that hasn't come ashore yet will.)
			if m.mesh == null:
				continue
			var b := m.global_transform * m.get_aabb()
			if maxf(b.size.x, b.size.z) < 7.0 and b.end.y > SEA and b.position.y < SEA + 1.6:
				_clutter.append(b)
		_clutter.append(AABB(Vector3(0.0, -900.0, 0.0), Vector3.ZERO))
	var lying := AABB(p + Vector3(-0.75, 0.10, -0.75), Vector3(1.5, 0.6, 1.5))
	for b in _clutter:
		if b.intersects(lying):
			return false
	return true

func _bed_near(points: Array) -> void:
	# The place among these nearest the water's edge, but out of it.
	var best := INF
	var at := Vector3.INF
	for p: Vector3 in points:
		# Just up from the water, and flat enough to lie on.
		var k := absf(p.y - (SEA + 0.35)) + 1.2 * maxf(0.0, Terrain.slope_at(p.x, p.z) - 0.25)
		if k < best and p.y > SEA + 0.12 and _clear_ground(p):
			best = k
			at = p
	if best < 0.45:
		for b: Array in beds:
			if (b[0] as Vector3).distance_to(at) < 1.5:
				return
		beds.append([at, _rng.randf() * TAU])

func _rock() -> void:
	_ring_waters(Vector2.ZERO, 11.0, 24.0, 3.0, waters)
	_ring_waters(Vector2.ZERO, 11.0, 24.0, 9.0, offing)
	_ring_waters(Terrain.ISLET_C, 3.0, 16.0, 2.4, waters)
	for b in Terrain.HOLM_BEACHES.size():
		for lat: float in [-4.6, 4.2]:
			_bed_near(range(24).map(func(i: int) -> Vector3: return Terrain.holm_beach_point(b, float(i) / 24.0, lat)))
		for i in 6:
			var p := Terrain.holm_beach_point(b, 0.3 + 0.08 * float(i), _rng.randf_range(-3.0, 3.0))
			shingle.append(p)
	_bed_near(range(24).map(func(i: int) -> Vector3: return Terrain.islet_slip_point(float(i) / 24.0, 1.5)))
	for b in Terrain.BEACHES.size():
		_bed_near(range(120).map(func(i: int) -> Vector3: return Terrain.beach_point(b, float(i % 24) / 24.0, [2.4, -2.4, 3.4, -3.4, 0.6][i / 24])))
		for i in 5:
			shingle.append(Terrain.beach_point(b, 0.25 + 0.1 * float(i), _rng.randf_range(-1.8, 1.8)))
	lane_c = Vector2(4.0, -4.0)

func _harbour() -> void:
	# The basins between the slips and the pier, the water off the pier head, and the
	# strand at the east end where the seals lie.
	for x: float in [-10.5, -9.0, -5.0, 5.0, 9.5, 11.0, -21.5, -24.0, 21.0, 23.0]:
		for z: float in [8.6, 10.5, 16.5, 19.0]:
			if _deep(x, z) and _deep(x + 0.9, z) and _deep(x - 0.9, z):
				waters.append(Vector2(x, z))
	for x: float in [-26.0, -18.0, -11.0, 10.0, 17.0, 24.0, 32.0]:
		for z: float in [24.0, 28.0]:
			if _deep(x, z):
				offing.append(Vector2(x, z))
	for from: float in [27.4, 30.2, 33.0, 35.4]:
		_bed_near(range(96).map(func(i: int) -> Vector3:
			var x := from + 0.6 * float(i / 24)
			var z := 6.0 + 0.5 * float(i % 24)
			return Vector3(x, Terrain.height_at(x, z), z)))
	for i in 14:
		var x := _rng.randf_range(27.5, 36.5)
		var z := _rng.randf_range(6.0, 10.5)
		shingle.append(Vector3(x, Terrain.height_at(x, z), z))
	lane_c = Vector2(0.0, 2.0)
	lane_r = 34.0
	whale_r = 52.0
	lane_arc = Vector2(-0.9, 0.9)
	birds = GullFlocks.new()
	birds.middle = Vector3(0.0, 0.0, 8.0)
	birds.away = 46.0
	birds.haste = 1.4
	birds.fishing = offing
	birds.path = func(i: int, t: float) -> Vector3:
		return Vector3(sin(t * (0.9 + 0.2 * float(i)) + float(i) * 2.1) * 24.0, 11.0 + 2.5 * sin(t * 2.1 + float(i)), 9.0 + 11.0 * cos(t * 1.2 + float(i)))
	birds.roster = [
		["loafer", "gull", 15, 0, Vector3(0.0, 11.0, 4.0)],
		["flock", "gull", 12, 0, Vector3.ZERO],
		["loafer", "shag", 4, 4, Vector3(0.0, 6.0, 20.0)],
		["diver", "gannet", 3, -1, Vector3(4.0, 14.0, 27.0)],
	]
	add_child(birds)
	# On the lamps, along the roof ridges, on the pier's bollards.
	for l: Array in HarbourMap.LAMPS:
		var g := Terrain.height_at(float(l[0]), float(l[1]))
		birds.add_perch(Vector3(float(l[0]), g + StreetLamp.HEIGHT + 0.12, float(l[1])), PI, 0)
	for h in get_tree().get_nodes_in_group("houses"):
		for k: float in [-0.36, -0.1, 0.22, 0.4]:
			if _rng.randf() < 0.75:
				birds.add_perch(h.to_global(Vector3(float(h.size.x) * k, h._ridge + 0.03, 0.0)), PI + _rng.randf_range(-0.5, 0.5), 0)
	for z: float in [21.0, 25.0, 29.0]:
		for s: float in [-1.0, 1.0]:
			birds.add_perch(Vector3(s * (HarbourMap.PIER_HEAD_HALF - 0.55), HarbourMap.QUAY_H + 0.42, z), PI * 0.5 * -s, 4)

# ---- coming and going ----

func _process(delta: float) -> void:
	var want := GullFlocks.wanted() if hold < 0 else hold == 1
	if want != here:
		here = want
		for s in shoals:
			s.here = here
		for s in seals:
			s.here = here
	if birds != null:
		birds.hold = hold
	_run_jump(delta)
	_run_boil(delta)
	_run_pod(delta)
	_run_whale(delta)
	_run_jellies(delta)
	_run_crabs(delta)

## Everything here already, and settled (a scene that opens on it).
func settle() -> void:
	here = true
	for s in shoals:
		s.here = true
		s.shown = 1.0
	for s in seals:
		s.here = true
		s.visible = true
		if s.bed != Vector3.INF:
			s._lie()
	_jelly_here = 1.0
	if birds != null:
		birds.settle_all()

## A bang, a splash, a body going in: the fish near it scatter.
func startle(at: Vector3) -> void:
	for s in shoals:
		if s.centre.distance_to(Vector2(at.x, at.z)) < 7.0:
			s.startle(at)

# ---- fish feeding at the top ----

func _run_boil(delta: float) -> void:
	if not here or not boils:
		if _boil != null:
			_boil.down()
		return
	if _boil != null and _boil.going():
		_dive_t -= delta
		if _dive_t <= 0.0:
			_dive_t = _rng.randf_range(0.8, 2.0)
			dive_at(_boil.global_position)
		return
	_boil_t -= delta
	if _boil_t > 0.0 or offing.is_empty():
		return
	_boil_t = _rng.randf_range(BOIL_EVERY.x, BOIL_EVERY.y)
	var p: Vector2 = offing[_rng.randi() % offing.size()]
	if _boil == null:
		_boil = Boil.new()
		add_child(_boil)
	_boil.up(Vector3(p.x, SEA, p.y), _rng.randf_range(BOIL_FOR.x, BOIL_FOR.y))
	Audio.ambient_sfx("gull_alarm", Vector3(p.x, 4.0, p.y), -8.0, 0.1)

## What's overhead sees fish at the top here, and one of them goes in after it.
func dive_at(at: Vector3) -> void:
	if birds == null:
		return
	for g: Gull in birds.birds:
		if g.role == "diver" and g.mode == Gull.Mode.FLY and g.task == "orbit" and _rng.randf() < 0.5:
			g.plunge(Vector3(at.x + _rng.randf_range(-1.8, 1.8), SEA, at.z + _rng.randf_range(-1.8, 1.8)))
			g.timer = 9.0
			return

# ---- a fish jumping ----

func _build_jump() -> void:
	_jump = MeshInstance3D.new()
	_jump.mesh = Gull.parts_of("mackerel")["fish"]
	var m := Shoal.skin("mackerel")
	m.set_shader_parameter("alone", true)
	m.set_shader_parameter("under", 0.0)
	_jump.material_override = m
	_jump.scale = Vector3.ONE * 0.5
	_jump.visible = false
	add_child(_jump)

func _run_jump(delta: float) -> void:
	if _jump.visible:
		_jump_v.y -= 9.8 * delta
		_jump.global_position += _jump_v * delta
		var flat := Vector2(_jump_v.x, _jump_v.z).length()
		_jump.rotation = Vector3(atan2(_jump_v.y, flat), atan2(-_jump_v.x, -_jump_v.z), _jump.rotation.z + delta * 2.0)
		(_jump.material_override as ShaderMaterial).set_shader_parameter("lone", Vector4(Time.get_ticks_msec() * 0.03, 1.6, 0.15, 1.0))
		if _jump.global_position.y < SEA - 0.1:
			_jump.visible = false
			_touch(_jump.global_position, 0.35)
		return
	_jump_t -= delta
	if _jump_t > 0.0 or not here:
		return
	_jump_t = randf_range(JUMP_EVERY.x, JUMP_EVERY.y)
	var s: Shoal = shoals[randi() % shoals.size()]
	var a := randf() * TAU
	_jump.global_position = Vector3(s.centre.x, SEA, s.centre.y)
	_jump_v = Vector3(sin(a) * 1.3, randf_range(2.7, 3.7), cos(a) * 1.3)
	_jump.rotation.z = 0.0
	_jump.visible = true
	_touch(_jump.global_position, 0.25)

func _touch(at: Vector3, size: float) -> void:
	at.y = SEA
	FX.ambient_plunge(get_parent(), at, size * 0.45)
	Audio.ambient_sfx("fish_jump", at, -9.0, 0.2)

# ---- the porpoises, and the whale ----

func _build_pod() -> void:
	for i in 3:
		var p := MeshInstance3D.new()
		p.mesh = Gull.parts_of("porpoise")["body"]
		p.scale = Vector3.ONE * [1.0, 0.92, 0.7][i]
		p.visible = false
		add_child(p)
		_pod.append(p)
		_pod_blew.append(false)
	_whale = MeshInstance3D.new()
	_whale.mesh = Gull.parts_of("minke")["body"]
	_whale.visible = false
	add_child(_whale)
	var mat := _pod[0].mesh.surface_get_material(0) as BaseMaterial3D
	mat.roughness = 0.2
	(_whale.mesh.surface_get_material(0) as BaseMaterial3D).roughness = 0.25

# A straight course over open water, `span` metres long, passing between `near` and
# `far` metres off: [where it starts, which way it goes], or [] if there isn't one.
func _course(span: float, near: float, far: float) -> Array:
	for i in 60:
		var a := randf_range(lane_arc.x, lane_arc.y)
		var out := Vector2(sin(a), cos(a))
		var dir := Vector2(out.y, -out.x).rotated(randf_range(-0.35, 0.35)) * (1.0 if randf() < 0.5 else -1.0)
		var from := lane_c + out * randf_range(near, far) - dir * span * 0.5
		var ok := true
		for k in 13:
			var p := from + dir * span * float(k) / 12.0
			ok = ok and _deep(p.x, p.y, 1.4)
		if ok:
			return [from, dir]
	return []

# One roll: up over the top of it and down, a back and a fin and gone. `k` 0 to 1.
# `rise` is how deep it lies between rolls, `top` how deep its middle is at the height of one.
func _roll(m: MeshInstance3D, at: Vector2, yaw: float, k: float, rise: float, top: float, length: float) -> void:
	var up := sin(k * PI)
	m.visible = k > 0.0 and k < 1.0 and _deep(at.x, at.y, 1.2)
	m.global_position = Vector3(at.x, lerpf(SEA - rise, SEA - top, up), at.y)
	m.rotation = Vector3(cos(k * PI) * minf(0.6, rise / length * 1.9), yaw, 0.0)

func _run_pod(delta: float) -> void:
	if _pod_k < 0.0:
		_pod_t -= delta
		if _pod_t <= 0.0 and here:
			_pod_t = randf_range(POD_EVERY.x, POD_EVERY.y)
			_pod_k = 0.0
			_pod_way = _course(56.0, lane_r * 0.8, lane_r * 1.5)
			if _pod_way.is_empty():
				_pod_k = -1.0
		return
	_pod_k += delta
	if _pod_k > 21.0:
		_pod_k = -1.0
		for p in _pod:
			p.visible = false
		return
	for i in _pod.size():
		# Each rolls in its own time, a little behind and to the side of the first.
		var t := _pod_k - 0.55 * float(i)
		var dir: Vector2 = _pod_way[1]
		var at: Vector2 = _pod_way[0] + dir * (t * 2.6 - 0.9 * float(i)) + dir.orthogonal() * 1.3 * float(i % 2)
		var cycle := fposmod(t, 2.9)
		var k := cycle / 1.15 if t > 0.0 and t < 20.0 and (here or cycle < 1.15) else 0.0
		_roll(_pod[i], at, atan2(-dir.x, -dir.y), minf(k, 1.0), 0.62, 0.05, 1.7)
		if k > 0.25 and k < 1.0 and not _pod_blew[i]:
			_pod_blew[i] = true
			if _pod[i].visible:
				var p := Vector3(at.x, SEA + 0.3, at.y)
				FX.blow(get_parent(), p, 0.12)
				FX.ripple(get_parent(), p, 1.5)
				Audio.ambient_sfx("porpoise_blow", p, -3.0, 0.15)
		elif k <= 0.0 or k >= 1.0:
			_pod_blew[i] = false

func _run_whale(delta: float) -> void:
	if _whale_k < 0.0:
		_whale_t -= delta
		if _whale_t <= 0.0 and here:
			_whale_t = randf_range(WHALE_EVERY.x, WHALE_EVERY.y)
			_whale_k = 0.0
			_whale_way = _course(50.0, whale_r * 0.85, whale_r * 1.5)
			if _whale_way.is_empty():
				_whale_k = -1.0
		return
	_whale_k += delta
	# Three long rolls, a breath at the top of each, the last one steeper.
	if _whale_k > 24.0:
		_whale_k = -1.0
		_whale.visible = false
		return
	var cycle := fposmod(_whale_k, 8.0)
	var k := cycle / 4.2
	var dir: Vector2 = _whale_way[1]
	var at: Vector2 = _whale_way[0] + dir * _whale_k * 1.9
	_roll(_whale, at, atan2(-dir.x, -dir.y), minf(k, 1.0), 1.9, 0.45, 8.5)
	if k > 0.16 and k < 1.0 and not _whale_blew:
		_whale_blew = true
		if _whale.visible:
			var p := Vector3(at.x, SEA + 0.5, at.y) + Vector3(dir.x, 0.0, dir.y) * 2.4
			FX.blow(get_parent(), p, 1.0)
			Audio.ambient_sfx("whale_blow", p, 4.0, 0.08)
	elif k >= 1.0:
		_whale_blew = false

# ---- moon jellies ----

func _build_jellies() -> void:
	_jellies = MultiMesh.new()
	_jellies.transform_format = MultiMesh.TRANSFORM_3D
	_jellies.use_custom_data = true
	var mesh: Mesh = Gull.parts_of("jelly")["body"]
	_jellies.mesh = mesh
	_jellies.instance_count = JELLIES
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/jelly.gdshader")
	mat.set_shader_parameter("albedo_tex", (mesh.surface_get_material(0) as BaseMaterial3D).albedo_texture)
	mat.set_shader_parameter("sea_y", SEA)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _jellies
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(-90, -6, -90), Vector3(180, 12, 180))
	add_child(mmi)
	# In twos and threes, where the tide has left them.
	var c := Vector2.ZERO
	for i in JELLIES:
		if i % 4 == 0 and not waters.is_empty():
			c = waters[_rng.randi() % waters.size()]
		_jelly_at.append([c + Vector2(_rng.randf_range(-1.6, 1.6), _rng.randf_range(-1.6, 1.6)), _rng.randf() * TAU, _rng.randf_range(0.24, 0.5)])

func _run_jellies(delta: float) -> void:
	_jelly_here = move_toward(_jelly_here, 1.0 if here else 0.0, delta * 0.3)
	_jellies.visible_instance_count = -1 if _jelly_here > 0.01 else 0
	if _jelly_here <= 0.01:
		return
	var ms := Time.get_ticks_msec() * 0.001
	for i in _jelly_at.size():
		var j: Array = _jelly_at[i]
		var p: Vector2 = j[0]
		var ph: float = j[1]
		var at := Vector3(p.x + 0.7 * sin(ms * 0.07 + ph), SEA - 0.32 - 0.12 * sin(ms * 0.4 + ph) - (1.0 - _jelly_here) * 1.5, p.y + 0.7 * cos(ms * 0.06 + ph))
		_jellies.set_instance_transform(i, Transform3D(Basis.from_euler(Vector3(0.3 * sin(ms * 0.3 + ph), ph, 0.3 * cos(ms * 0.25 + ph))).scaled(Vector3.ONE * float(j[2])), at))
		_jellies.set_instance_custom_data(i, Color(ph, 0.0, 0.0, _jelly_here))

# ---- crabs ----

func _build_crabs() -> void:
	_crabs = MultiMesh.new()
	_crabs.transform_format = MultiMesh.TRANSFORM_3D
	_crabs.mesh = Gull.parts_of("shore_crab")["body"]
	_crabs.instance_count = CRABS
	_crab_mmi = MultiMeshInstance3D.new()
	_crab_mmi.multimesh = _crabs
	_crab_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_crab_mmi)
	for i in CRABS:
		var at: Vector3 = shingle[_rng.randi() % shingle.size()] if not shingle.is_empty() else Vector3.ZERO
		# [place, which way it faces, running which side (0 stood still), its clock, size]
		_crab_at.append([at, _rng.randf() * TAU, 0.0, _rng.randf_range(0.5, 4.0), _rng.randf_range(0.15, 0.24)])

func _run_crabs(delta: float) -> void:
	_crab_mmi.visible = _jelly_here > 0.02 and not shingle.is_empty()
	if not _crab_mmi.visible:
		return
	var people := get_tree().get_nodes_in_group("player") + get_tree().get_nodes_in_group("fighters")
	for i in _crab_at.size():
		var c: Array = _crab_at[i]
		var at: Vector3 = c[0]
		c[3] = float(c[3]) - delta
		if float(c[3]) <= 0.0:
			c[2] = 0.0 if float(c[2]) != 0.0 else (1.0 if randf() < 0.5 else -1.0)
			c[3] = randf_range(0.5, 1.3) if float(c[2]) != 0.0 else randf_range(1.5, 6.0)
			c[1] = float(c[1]) + randf_range(-0.7, 0.7)
		var quick := 0.55
		for p in people:
			if p is Node3D and Geo.flat_dist(p.global_position, at) < 2.6:
				# Off sideways, away from the boots.
				var off: Vector3 = at - p.global_position
				c[1] = atan2(off.z, -off.x) + PI * 0.5
				var side := Vector3(cos(float(c[1])), 0.0, -sin(float(c[1])))
				c[2] = 1.0 if side.dot(off) > 0.0 else -1.0
				c[3] = 0.6
				quick = 1.9
		var yaw := float(c[1])
		var step := Vector3(cos(yaw), 0.0, -sin(yaw)) * float(c[2]) * quick * delta
		var to := at + step
		var h := Terrain.height_at(to.x, to.z)
		if h > SEA + 0.9 or h < SEA - 0.5:
			c[2] = -float(c[2])
		else:
			at = Vector3(to.x, h, to.z)
			c[0] = at
		var busy := absf(float(c[2]))
		var ms := Time.get_ticks_msec() * 0.001
		var hop := 0.012 * absf(sin(ms * 26.0 + float(i))) * busy
		var z := float(c[4])
		_crabs.set_instance_transform(i, Transform3D(Basis.from_euler(Vector3(0.0, yaw + 0.06 * sin(ms * 31.0 + float(i)) * busy, 0.05 * sin(ms * 28.0) * busy)).scaled(Vector3.ONE * z * (1.0 if here else _jelly_here)), at + Vector3(0.0, hop, 0.0)))
