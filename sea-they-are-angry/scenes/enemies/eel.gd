class_name Eel
extends Enemy
## The Giant Constrictor Eel: a scripted encounter, not a walker.
## Announce: the water churns off a beach. Surge: it rushes up over the beach, the cliffs
## and the crag straight at the lighthouse, smashing fences in its line and knocking
## keepers flat. Coil: it wraps the tower and squeezes, crushing the lighthouse, with its
## head reared out over the ledge, where the focused beam can reach it. Burn the head
## long enough and it lets go early; hold out and it slides back into the sea anyway,
## angrier. Boathook blows on the coils barely tell.
##
## It goes everywhere along one line (_way): up from the sea, in against the foot of the
## tower, round and up it, and out along its own neck. The head runs along that and the rest
## of it follows where the head went.

const SEGMENTS := 18
# The body is one smooth skin through the segment points and the head, of this many rings
# (shaders/eel_body.gdshader draws it: nothing of it is built again from frame to frame).
const TUBE_RINGS := 176
const TUBE_SIDES := 16
# Of the segments, the ones from the tower out to the head, and the metres of neck that are
# part of the head's own model.
const NECK := 5
const NECK_END := 1.0
# How far round the tower the head is ahead of the last coil, in radians.
const NECK_ANGLE := 1.15
const ANNOUNCE_TIME := 8.0
## How big a patch of the sea boils over it till it comes (half its length and width, m).
const BOIL := Vector2(3.9, 3.2)
const SURGE_TIME := 3.0
const COIL_TIME := 20.0
const COIL_TIME_SOLO := 25.0
const RELEASE_TIME := 4.0
# From the end of its rush until it's wound right round the tower, and when in that the
# crushing starts.
const WIND_TIME := 4.0
const GRIP_AT := 1.5
const BEAM_HP := Balance.EEL_HP
const BEAM_DPS := 12.0
const MELEE_MULT := 0.25
# Arrows, shot and fire from the shed's weapons bite deeper than the boathook, but the
# beam is still what brings it down.
const RANGED_MULT := 0.5
const CRUSH_DPS := 5.0
const SURGE_REACH := 1.2
const PRONE_TIME := 1.5
const COIL_TURNS := 2.5
const COIL_RISE := 5.6
# The lowest coil, above the plinth (which stands 0.7 m and is wider than the tower).
const COIL_FROM := 1.2
# How far up the line from the sea (0) to the lighthouse (1) its rush takes the head.
const RUSH_TO := 0.82
# The head rears out over the ledge, inside the focused beam's reach.
const HEAD_RADIUS := 6.6
const HEAD_HEIGHT := 3.6
const HEAD_SPIN := 0.5
const BODY := Color(0.18, 0.24, 0.22)
const BELLY := Color(0.42, 0.45, 0.32)
const EYE := Color(1.0, 0.9, 0.3)
const BURN := Color(1.0, 0.5, 0.25)

## Where it comes from: an offshore point, set by the spawner.
var origin := Vector3.ZERO
var released_early := false

# Control points along the body, head end last. Placed by each phase; the skin is drawn
# through them.
var _segs: Array[Node3D] = []
var _tube: MeshInstance3D
var _head: Node3D
var _head_mat: StandardMaterial3D
var _head_textured := false
var _body_mat: ShaderMaterial
var _churn: Array[MeshInstance3D] = []
# The line it goes along, how far along it each point is, how far along the head is, and
# how far behind the head each segment comes.
var _way := PackedVector3Array()
var _far := PackedFloat32Array()
var _line_n := 0
var _at := 0.0
var _at_from := 0.0
var _gaps := PackedFloat32Array()
var _crush_acc := 0.0
var _burn_acc := 0.0
var _burn_t := 0.0
var _spin := 0.0
var _coil_len := COIL_TIME
var _sound_t := 0.0
var _hit_struct := {}
var _hit_players := {}

func _init() -> void:
	max_hp = BEAM_HP
	hp = BEAM_HP
	mass = 50.0
	speed = 0.0

func _ready() -> void:
	max_hp = roundi(BEAM_HP * (1.0 + Balance.HP_PER_EXTRA_PERSON * float(Players.humans() - 1)))
	_coil_len = COIL_TIME_SOLO if Players.humans() <= 1 else COIL_TIME
	super._ready()
	collision_layer = 0
	collision_mask = 0
	add_to_group("eel")

func _build() -> void:
	_body_mat = ShaderMaterial.new()
	_body_mat.shader = preload("res://shaders/eel_body.gdshader")
	_body_mat.set_shader_parameter("skin", Look.mipped("res://art/textures/eel_albedo.png"))
	_body_mat.set_shader_parameter("bumps", Look.mipped("res://art/textures/eel_normal.png", true))
	var belly := Look.flat_mat(BELLY, 0.4)
	for i in SEGMENTS:
		var seg := Node3D.new()
		seg.top_level = true
		add_child(seg)
		_segs.append(seg)
	_tube = MeshInstance3D.new()
	_tube.mesh = _skin_mesh()
	_tube.material_override = _body_mat
	_tube.top_level = true
	_tube.visible = false
	add_child(_tube)
	_head = Node3D.new()
	_head.top_level = true
	_head.visible = false
	add_child(_head)
	_head_mat = Look.flat_mat(BODY, 0.3)
	if _build_head_model():
		_build_churn()
		return
	# A blunt, tapering snout (narrow end forward, -Z) over a hanging jaw.
	var skull := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.22
	sm.bottom_radius = 0.6
	sm.height = 1.7
	sm.radial_segments = 8
	sm.rings = 1
	skull.mesh = sm
	skull.material_override = _head_mat
	skull.rotation.x = -PI * 0.5
	skull.scale = Vector3(1.0, 1.0, 0.75)
	skull.position = Vector3(0.0, 0.05, -0.35)
	_head.add_child(skull)
	var jaw := MeshInstance3D.new()
	var jm := CylinderMesh.new()
	jm.top_radius = 0.12
	jm.bottom_radius = 0.42
	jm.height = 1.4
	jm.radial_segments = 6
	jm.rings = 1
	jaw.mesh = jm
	jaw.material_override = belly
	jaw.rotation.x = -PI * 0.5 + 0.35
	jaw.scale = Vector3(1.0, 1.0, 0.5)
	jaw.position = Vector3(0.0, -0.32, -0.3)
	_head.add_child(jaw)
	var eye := Look.eye_mat(EYE, 12.0)
	for side in [-1.0, 1.0]:
		var e := Geo.sphere(_head, 0.12, Color.WHITE, Vector3(side * 0.38, 0.22, -0.55))
		e.material_override = eye
		Look.glint(_head, Vector3(side * 0.38, 0.22, -0.62), EYE, 0.7)
	_build_churn()

# The head from art/characters (built in Blender), with glowing eyes at its markers.
func _build_head_model() -> bool:
	var path := "res://art/characters/eel_head.glb"
	if not ResourceLoader.exists(path):
		return false
	var inst := (load(path) as PackedScene).instantiate() as Node3D
	inst.rotation.y = PI
	_head.add_child(inst)
	for m in inst.find_children("*", "MeshInstance3D", true, false):
		var src: Material = m.get_active_material(0)
		_head_mat = (src.duplicate() if src is StandardMaterial3D else StandardMaterial3D.new()) as StandardMaterial3D
		_head_mat.rim_enabled = true
		_head_mat.rim = 0.6
		_head_mat.rim_tint = 0.3
		m.material_override = _head_mat
		m.extra_cull_margin = 4.0
		_head_textured = true
	var eye := Look.eye_mat(EYE, 12.0)
	var data = JSON.parse_string(FileAccess.get_file_as_string(path.get_basename() + ".json")) if FileAccess.file_exists(path.get_basename() + ".json") else {}
	for key in ["eye.L", "eye.R"]:
		var a: Array = data.get(key, [0.3, 0.24, -0.37])
		var at := Vector3(a[0], a[1], a[2])
		var e := Geo.sphere(_head, 0.05, Color.WHITE, at)
		e.material_override = eye
		Look.glint(_head, at + Vector3(0.0, 0.0, -0.04), EYE, 0.7)
	return true

func _build_churn() -> void:
	# The churn that gives it away: dark humps rolling in the swell.
	var churn_mat := Look.flat_mat(Color(0.12, 0.18, 0.18, 0.75), 0.2)
	churn_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for i in 6:
		var c := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.5 + 0.12 * float(i % 3)
		s.height = 0.6
		c.mesh = s
		c.material_override = churn_mat
		c.top_level = true
		add_child(c)
		_churn.append(c)

## The head and the top of the neck: what the beam has to find.
func light_probe_points() -> Array:
	if not _head.visible:
		return []
	return [_head.global_position, _head.global_position + Vector3(0.0, 0.5, 0.0), _segs[SEGMENTS - 2].global_position]

# The skin's rings and the fin's two edges: which part of the body each point is. The shader
# puts them where the body is.
static func _skin_mesh() -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var tan := PackedFloat32Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()
	var put := func(u: float, t: float, along: float, c: Color) -> void:
		v.append(Vector3(u, 0.0, t))
		n.append(Vector3.UP)
		tan.append_array(PackedFloat32Array([1.0, 0.0, 0.0, 1.0]))
		uv.append(Vector2(u, t))
		uv2.append(Vector2(along, 0.0))
		col.append(c)
	var alongs := PackedFloat32Array()
	for r in TUBE_RINGS:
		var t := float(r) / float(TUBE_RINGS - 1)
		# The coils' points stand further apart than the neck's.
		var f := t * float(SEGMENTS)
		var coils := float(SEGMENTS - NECK - 1)
		alongs.append((minf(f, coils) * 2.6 + maxf(0.0, f - coils) * 1.4) / 3.8)
		for k in TUBE_SIDES + 1:
			put.call(float(k) / float(TUBE_SIDES), t, alongs[r], Color(0.0, 0.0, 0.0))
	var row := TUBE_SIDES + 1
	for r in TUBE_RINGS - 1:
		for k in TUBE_SIDES:
			var a := r * row + k
			idx.append_array(PackedInt32Array([a, a + row + 1, a + row, a, a + 1, a + row + 1]))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var base := v.size()
	for r in TUBE_RINGS:
		var t := float(r) / float(TUBE_RINGS - 1)
		var torn := rng.randf_range(0.0, 0.35) if r % 5 == 0 else rng.randf_range(0.65, 1.0)
		put.call(0.25, t, alongs[r], Color(1.0, 0.0, torn))
		put.call(0.36, t, alongs[r], Color(1.0, 1.0, torn))
	for r in TUBE_RINGS - 1:
		var a := base + r * 2
		idx.append_array(PackedInt32Array([a, a + 2, a + 3, a, a + 3, a + 1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_TANGENT] = tan
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_COLOR] = col
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _draw_body() -> void:
	var pts := PackedVector3Array()
	for s in _segs:
		pts.append(s.global_position)
	pts.append(_head.global_position)
	_body_mat.set_shader_parameter("pts", pts)
	_body_mat.set_shader_parameter("ups", _ups(pts))
	var box := AABB(pts[0], Vector3.ZERO)
	for p in pts:
		box = box.expand(p)
	_tube.custom_aabb = box.grow(2.0)

# Which way its back is at each of these. It's carried along from one to the next, and only
# eased toward the sky where it runs level: straight from the sky, its skin wrung itself
# round wherever it turned through the vertical (the neck, bending back on the lamp).
func _ups(pts: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	var up := Vector3.UP
	var was := Vector3.ZERO
	for i in pts.size():
		var fwd := pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]
		fwd = fwd.normalized() if fwd.length() > 0.001 else (was if was != Vector3.ZERO else Vector3.FORWARD)
		if was != Vector3.ZERO and was.dot(fwd) > -0.98:
			up = Quaternion(was, fwd) * up
		up -= fwd * up.dot(fwd)
		var sky := Vector3.UP - fwd * fwd.y
		if up.length() < 0.05:
			up = sky if sky.length() > 0.05 else fwd.cross(Vector3.RIGHT)
		up = up.normalized()
		var level := sky.length()
		if level > 0.1:
			var by := up.signed_angle_to(sky / level, fwd)
			up = up.rotated(fwd, by * 0.6 * level * (0.5 + 0.5 * cos(by)))
		out.append(up)
		was = fwd
	return out

# ---- the line it goes along ----

# Lay the line from the sea to where the coil and the neck are for a head at _spin round the
# tower.
func _lay_way() -> void:
	_way.clear()
	for i in 61:
		_way.append(_line_point(lerpf(-0.5, RUSH_TO, float(i) / 60.0)))
	_line_n = _way.size()
	var ahead := Vector3(-origin.x, 0.0, -origin.z).normalized()
	# In past the side of the tower, and round its foot to where the tail is.
	var tail := _spin - NECK_ANGLE - COIL_TURNS * TAU
	var meet := atan2(-ahead.x, ahead.z)
	var ring := fposmod(tail - meet, TAU)
	if ring > TAU - 0.05:
		ring = 0.0
	var from := _way[-1]
	var foot := _coil_point(0.0, 0.0, tail - ring)
	for i in range(1, 11):
		_way.append(from.bezier_interpolate(from + ahead * 2.4, foot - ahead * 2.4, foot, float(i) / 10.0))
	var steps := ceili(ring / 0.25)
	for i in range(1, steps + 1):
		_way.append(_coil_point(0.0, 0.0, tail - ring + ring * float(i) / float(steps)))
	var coil_from := _way.size() - 1
	for i in range(1, 73):
		_way.append(_coil_point(float(i) / 72.0, float(i) / 72.0 * float(SEGMENTS - NECK - 1) / float(SEGMENTS)))
	var coil_to := _way.size() - 1
	var neck := _neck_curve()
	for i in range(1, 21):
		_way.append(neck[0].bezier_interpolate(neck[1], neck[2], neck[3], float(i) / 20.0))
	_way.append(_head_point())
	_far.clear()
	var far := 0.0
	for i in _way.size():
		if i > 0:
			far += _way[i].distance_to(_way[i - 1])
		_far.append(far)
	# How far behind the head each part of it is, wound on: it's as long as that all the time.
	_gaps.clear()
	var coil_n := SEGMENTS - NECK
	for i in SEGMENTS:
		var s: float
		if i < coil_n:
			s = lerpf(_far[coil_from], _far[coil_to], float(i) / float(coil_n - 1))
		else:
			s = lerpf(_far[coil_to], _far[_far.size() - 2], float(i - coil_n + 1) / float(NECK))
		_gaps.append(far - s)

func _way_at(s: float) -> Vector3:
	if s <= 0.0:
		return _way[0]
	var i := clampi(_far.bsearch(s), 1, _way.size() - 1)
	var gap := maxf(0.0001, _far[i] - _far[i - 1])
	return _way[i - 1].lerp(_way[i], clampf((s - _far[i - 1]) / gap, 0.0, 1.0))

# How far along the line the head is when its rush has got to `lead`.
func _far_at(lead: float) -> float:
	var f := clampf((lead + 0.5) / (RUSH_TO + 0.5), 0.0, 1.0) * float(_line_n - 1)
	var i := mini(int(f), _line_n - 2)
	return lerpf(_far[i], _far[i + 1], f - float(i))

# The head `s` along the line and the rest of it behind.
func _pose_along(s: float) -> void:
	_at = s
	var end := _far[-1]
	var here := _way_at(s)
	_place_head(here, here + _way_at(minf(end, s + 0.5)) - _way_at(minf(end, s + 0.5) - 1.0))
	for i in SEGMENTS:
		_segs[i].global_position = _way_at(s - _gaps[i])

func is_vulnerable() -> bool:
	return state == &"Coil"

# ---- phases ----

func _enter_Emerge() -> void:
	change_state(&"Announce")

func _enter_Announce() -> void:
	global_position = lighthouse.global_position if lighthouse else Vector3.ZERO
	Audio.sfx("eel_announce", origin, 2.0, 0.0)
	FX.churn(get_parent(), origin, atan2(origin.x, origin.z), BOIL, ANNOUNCE_TIME + 1.2)
	Audio.horn([3.0], -2.0)
	Events.message.emit("The water is moving.")

func _tick_Announce(_delta: float) -> void:
	for i in _churn.size():
		var a := float(i) * 1.05 + state_t * 0.7
		var r := 1.2 + 0.8 * sin(state_t * 1.3 + float(i))
		_churn[i].global_position = origin + Vector3(cos(a) * r, Terrain.SEA_LEVEL + 0.05 + 0.25 * sin(state_t * 3.0 + float(i) * 1.7), sin(a) * r)
	if fmod(state_t, 0.7) < get_physics_process_delta_time():
		FX.splash(get_parent(), origin + Vector3(randf_range(-1.5, 1.5), 0.0, randf_range(-1.5, 1.5)), 0.6)
	if state_t >= ANNOUNCE_TIME:
		change_state(&"Surge")

func _enter_Surge() -> void:
	for c in _churn:
		c.visible = false
	_head.visible = true
	_tube.visible = true
	_hit_struct.clear()
	_hit_players.clear()
	# It will come in against the side of the tower and go up it from there.
	_spin = atan2(origin.x, -origin.z) + COIL_TURNS * TAU + NECK_ANGLE
	_lay_way()
	Audio.sfx("eel_surge", origin, 2.0, 0.0)
	Feel.shake(0.7)
	FX.splash(get_parent(), Vector3(origin.x, Terrain.SEA_LEVEL, origin.z), 2.0)

# A point along the surge line, riding over whatever ground is there; short of 0, still out in
# the water and under it. It comes on in curves, the way a snake does.
func _line_point(k: float) -> Vector3:
	var out := Vector3(origin.x, 0.0, origin.z)
	var p := out * (1.0 - clampf(k, -1.0, 1.0))
	var long := out.length()
	var weave := 1.0 * smoothstep(0.0, 0.2, k) * (1.0 - smoothstep(RUSH_TO - 0.25, RUSH_TO - 0.04, k))
	p += out.cross(Vector3.UP).normalized() * sin(k * long * 0.62) * weave
	p.y = maxf(Terrain.height_at(p.x, p.z), Terrain.SEA_LEVEL) + 0.55
	if k < 0.0:
		p.y = Terrain.SEA_LEVEL + lerpf(0.55, -2.4, clampf(-k * long / 5.0, 0.0, 1.0))
	return p

func _tick_Surge(_delta: float) -> void:
	# Head leads; the body trails back down the line toward the sea.
	var lead := clampf(state_t / SURGE_TIME, 0.0, 1.0) * RUSH_TO
	_pose_along(_far_at(lead))
	_smash_along_line(lead)
	if state_t >= SURGE_TIME:
		change_state(&"Coil")

# Fences across its line are smashed; keepers in the way are knocked flat.
func _smash_along_line(lead: float) -> void:
	var a := Vector2(origin.x, origin.z)
	var b := Vector2(0.0, 0.0).lerp(a, 1.0 - lead)
	for s in get_tree().get_nodes_in_group("structures"):
		if s is Fence and not s.is_destroyed() and not _hit_struct.has(s):
			if Terrain._seg_dist(Vector2(s.global_position.x, s.global_position.z), a, b) < SURGE_REACH + s.length * 0.5:
				_hit_struct[s] = true
				s.take_damage(10000)
	for p in get_tree().get_nodes_in_group("player"):
		if p is Player and not _hit_players.has(p):
			if Terrain._seg_dist(Vector2(p.global_position.x, p.global_position.z), a, b) < SURGE_REACH and absf(p.global_position.y - _line_point(lead).y) < 2.5:
				_hit_players[p] = true
				p.knock_prone(PRONE_TIME)

func _place_head(at: Vector3, look: Vector3) -> void:
	_head.global_position = at
	if at.distance_to(look) > 0.01:
		_head.look_at(look, Vector3.UP)

func _enter_Coil() -> void:
	_at_from = _at
	Audio.sfx("eel_coil", global_position, 0.0, 0.05)
	Audio.sfx("eel_hiss", global_position, -2.0, 0.1)
	_sound_t = 3.0
	Events.message.emit("The Eel has the lighthouse! Burn its head with the focused beam!")

# The body's thickness at t along it (0 tail, 1 head), as the shader draws it.
func _body_radius(t: float) -> float:
	return lerpf(0.05, 0.62, smoothstep(0.0, 0.28, t)) * lerpf(1.0, 0.7, smoothstep(0.72, 0.94, t))

# A point on the coils, k 0 (the tail, low down) to 1 (where the neck leaves), t along the
# body: hugging the tapering tower at each height, the body pressed tight against the stone
# and clear of the plinth. The whole coil slides round after the head. (`round`: there instead.)
func _coil_point(k: float, t: float, round: float = INF) -> Vector3:
	var base := lighthouse.global_position if lighthouse else Vector3.ZERO
	var a := round if round != INF else _spin - NECK_ANGLE - (1.0 - k) * COIL_TURNS * TAU
	var y := COIL_FROM + k * COIL_RISE
	var tower := Lighthouse.RADIUS
	if lighthouse is Lighthouse:
		tower = lighthouse._radius_at(y)
	var r := tower + maxf(_body_radius(t), 0.2) * 0.85
	return base + Vector3(cos(a) * r, y, sin(a) * r)

func _head_point() -> Vector3:
	var at := Vector3(cos(_spin) * HEAD_RADIUS, Terrain.CRAG_TOP + HEAD_HEIGHT + 0.3 * sin(_spin * 3.0), sin(_spin) * HEAD_RADIUS)
	if _burn_t > 0.0 and state == &"Coil":
		# It can't keep still in the beam.
		at += Vector3(sin(state_t * 23.0), 0.7 * sin(state_t * 31.0), cos(state_t * 27.0)) * 0.13
	return at

# The way the neck goes from the last coil to the back of the head: a curve's four points.
func _neck_curve() -> Array[Vector3]:
	var t := float(SEGMENTS - NECK - 1) / float(SEGMENTS)
	var top := _coil_point(1.0, t)
	var ahead := Vector3(-sin(_spin), 0.0, cos(_spin))
	var back := _head_point() - ahead * NECK_END
	return [top, top + (top - _coil_point(0.985, t)).normalized() * 2.3 + Vector3.UP * 0.5, back - ahead * 2.3 + Vector3.UP * 0.9, back]

func _tick_Coil(delta: float) -> void:
	if state_t < WIND_TIME:
		# Up against the tower and round it, winding itself on.
		_pose_along(lerpf(_at_from, _far[-1], 1.0 - pow(1.0 - state_t / WIND_TIME, 1.3)))
	else:
		_at = _far[-1]
		_spin += HEAD_SPIN * delta
		# Most of the body wraps the tower; the last few segments are the neck out to the head.
		var coil_n := SEGMENTS - NECK
		for i in coil_n:
			_segs[i].global_position = _coil_point(float(i) / float(coil_n - 1), float(i) / float(SEGMENTS))
		var neck := _neck_curve()
		for j in NECK:
			_segs[coil_n + j].global_position = neck[0].bezier_interpolate(neck[1], neck[2], neck[3], float(j + 1) / float(NECK))
		var head := _head_point()
		_place_head(head, head + Vector3(-sin(_spin), 0.0, cos(_spin)))
	# Crushing the lighthouse.
	if state_t > GRIP_AT:
		_crush_acc += CRUSH_DPS * delta
	var dmg := floori(_crush_acc)
	if dmg > 0 and lighthouse is Structure:
		_crush_acc -= float(dmg)
		lighthouse.take_damage(dmg)
	_sound_t -= delta
	if _sound_t <= 0.0:
		_sound_t = randf_range(2.5, 4.0)
		Audio.sfx("eel_coil", global_position + Vector3(0.0, 3.0, 0.0), -2.0, 0.1)
	if state_t >= _coil_len + GRIP_AT:
		Anger.add(2)
		Events.message.emit("The Eel slides back into the sea. The sea is angrier.")
		change_state(&"Release")

func _enter_Release() -> void:
	# Wound on, it's come round since it got here: the line back down starts from where it is.
	if not _way.is_empty() and _at >= _far[-1]:
		_lay_way()
		_at = _far[-1]
	_at_from = _at
	Audio.sfx("eel_hiss", global_position, 0.0, 0.1)

func _tick_Release(_delta: float) -> void:
	# It all slides back off the tower the way it came, down the line and under.
	var k := clampf(state_t / RELEASE_TIME, 0.0, 1.0)
	if not _way.is_empty():
		_pose_along(lerpf(_at_from, _far_at(-0.2), pow(k, 1.6)))
	if state_t >= RELEASE_TIME:
		FX.splash(get_parent(), Vector3(origin.x, Terrain.SEA_LEVEL, origin.z), 1.6)
		queue_free()

func on_dawn() -> void:
	if state == &"Release":
		return
	if state == &"Announce":
		queue_free()
		return
	change_state(&"Release")

# ---- damage ----

func _net_extra() -> Variant:
	var segs := []
	for s in _segs:
		segs.append(s.global_position)
	return {"origin": origin, "segs": segs, "head": _head.global_transform, "tube": _tube.visible, "churn": not _churn.is_empty() and _churn[0].visible}

func _net_apply_extra(extra: Variant) -> void:
	if not (extra is Dictionary):
		return
	var segs: Array = extra.get("segs", [])
	for i in mini(segs.size(), _segs.size()):
		_segs[i].global_position = segs[i]
	_head.global_transform = extra.get("head", _head.global_transform)
	_tube.visible = bool(extra.get("tube", false))
	for c in _churn:
		c.visible = bool(extra.get("churn", false))

func in_light(mode: int, delta: float) -> void:
	if mode != Lamp.Mode.FOCUSED or state != &"Coil":
		return
	_burn_t = 0.15
	burn_tick(delta, "eel_hiss", -4.0, _head.global_position)
	_burn_acc += BEAM_DPS * Lamp.dps_mult * delta
	var dmg := floori(_burn_acc)
	if dmg > 0:
		_burn_acc -= float(dmg)
		last_hit = "beam"
		take_damage(dmg, Vector3.ZERO, null)

func take_damage(amount: int, from_dir: Vector3 = Vector3.ZERO, source: Node = null) -> void:
	if puppet or state != &"Coil" or hp <= 0:
		return
	if source is Player:
		amount = maxi(1, roundi(float(amount) * (MELEE_MULT if source.hit_kind == "hook" else RANGED_MULT)))
		last_hit = source.hit_kind
	hp -= amount
	if source != null:
		FX.spray(get_parent(), global_position + Vector3(0.0, 1.5, 0.0), from_dir, Color(0.4, 0.5, 0.35))
		Audio.sfx("hit", global_position, -2.0)
	if hp <= 0:
		hp = 0
		_die()

func _die() -> void:
	# Driven off: it lets go early, and the sea calms a little.
	released_early = true
	Achievements.earn("EEL")
	Anger.add(-1)
	# What it was carrying washes up at the lighthouse's foot.
	var foot: Vector3 = lighthouse.global_position + Vector3(0.0, 0.0, 3.2) if lighthouse != null else global_position
	for i in 3:
		Salvage.drop(get_parent(), foot + Vector3(randf_range(-1.5, 1.5), 0.0, randf_range(-0.6, 0.6)), "bio", 1)
	Salvage.drop(get_parent(), foot + Vector3(1.0, 0.0, 0.4), "scrap", 2)
	Events.message.emit("The Eel lets go!  It leaves bio and scrap at the lighthouse's foot")
	Events.enemy_killed.emit(self)
	Audio.sfx("eel_hiss", _head.global_position, 2.0, 0.05)
	change_state(&"Release")

func _physics_process(delta: float) -> void:
	state_t += delta
	if puppet:
		# A client's Eel: its body where the host has it; only the churning water is its own.
		if state == &"Announce":
			_tick_Announce(delta)
	else:
		var tick := "_tick_" + String(state)
		if has_method(tick):
			call(tick, delta)
	if not is_inside_tree() or is_queued_for_deletion():
		return
	_burn_t = maxf(0.0, _burn_t - delta)
	var c := BODY.lerp(BURN, 0.7 + 0.3 * sin(state_t * 40.0)) if _burn_t > 0.0 else BODY
	if _head_textured:
		_head_mat.albedo_color = Color.WHITE.lerp(Color(2.0, 1.1, 0.7), 0.7 + 0.3 * sin(state_t * 40.0)) if _burn_t > 0.0 else Color.WHITE
	else:
		_head_mat.albedo_color = c
	if _burn_t > 0.0 and fmod(state_t, 0.2) < delta:
		FX.steam(get_parent(), _head.global_position, true)
	if _tube.visible:
		_draw_body()
	speed_mult = 1.0
	lit_this_frame = false
