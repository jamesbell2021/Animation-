class_name Feeler
extends Node3D
## The thin end of something long, lying out of a pool where no one's been: it feels
## about, slowly, until somebody comes near, and then it isn't there. It never does
## anything else, and nothing says what it was. It comes back when it's been left alone.
##
## A tube along a line of points, bent afresh each frame while anyone's there to see it.

const RINGS := 26
const SIDES := 9
const LENGTH := 3.1
const THICK := 0.105
const BACK := Color(0.27, 0.30, 0.29)
const BELLY := Color(0.80, 0.70, 0.60)
## Somebody this near (m) and it's off.
const SHY := 1.7
const GONE_TIME := 0.42
const COME_TIME := 5.0
const AWAY := 24.0

## The way it lies: from the pool's edge out over the floor, in its own frame.
var out := 1.0
var _t := 0.0
var _away_t := 0.0
var _mesh := ArrayMesh.new()
var _mi: MeshInstance3D
var _mat: StandardMaterial3D

func _ready() -> void:
	_mat = StandardMaterial3D.new()
	_mat.vertex_color_use_as_albedo = true
	_mat.vertex_color_is_srgb = true
	_mat.roughness = 0.22
	_mat.metallic_specular = 0.7
	_mat.rim_enabled = true
	_mat.rim = 0.5
	_mi = MeshInstance3D.new()
	_mi.mesh = _mesh
	_mi.material_override = _mat
	_mi.custom_aabb = AABB(Vector3(-4, -2, -4), Vector3(8, 4, 8))
	_mi.layers = HiddenRoom.LAYER
	add_child(_mi)

func _process(delta: float) -> void:
	var near := INF
	for p in get_tree().get_nodes_in_group("player"):
		if p is Node3D and HiddenRoom.holding(p.global_position) != null:
			near = minf(near, _gap(p.global_position))
	_mi.visible = near < 40.0 and out > 0.0
	if near > 40.0:
		out = 1.0
		return
	_t += delta
	if _away_t > 0.0:
		_away_t -= delta
		out = maxf(0.0, out - delta / GONE_TIME)
		if near < SHY * 1.8:
			_away_t = maxf(_away_t, AWAY * 0.5)
		return _draw()
	if near < SHY and out > 0.2:
		_away_t = AWAY
		Audio.ambient_sfx("fish_flap", global_position, 2.0, 0.12)
		Audio.ambient_sfx("plop", global_position, 5.0, 0.1)
		_ripple()
		return _draw()
	out = minf(1.0, out + delta / COME_TIME)
	_draw()

# Rings going out over the pool, where it went.
func _ripple() -> void:
	for i in 3:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(0.45, 0.60, 0.60, 0.0)
		var t := TorusMesh.new()
		t.inner_radius = 0.94
		t.outer_radius = 1.0
		t.rings = 28
		t.ring_segments = 4
		var mi := MeshInstance3D.new()
		mi.mesh = t
		mi.material_override = m
		mi.layers = HiddenRoom.LAYER
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(-0.75, HiddenRoom.POOL_Y + 0.01, 0.0)
		mi.scale = Vector3(0.05, 0.05, 0.05)
		add_child(mi)
		var tw := create_tween()
		tw.tween_interval(0.18 * float(i) + 0.12)
		tw.tween_property(m, "albedo_color:a", 0.34 - 0.08 * float(i), 0.1)
		tw.parallel().tween_property(mi, "scale", Vector3(0.85, 0.05, 0.85), 1.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tw.parallel().tween_property(m, "albedo_color:a", 0.0, 1.3).set_delay(0.12)
		tw.tween_callback(mi.queue_free)

func _gap(p: Vector3) -> float:
	var l := to_local(p)
	var d := INF
	for i in 5:
		var q := _at(float(i) / 4.0)
		d = minf(d, Vector2(q.x - l.x, q.z - l.z).length())
	return d

# Its line, `u` 0 at the pool to 1 at the tip.
func _at(u: float) -> Vector3:
	var s := u * LENGTH
	var y := 0.16 + 0.16 * sin(minf(s * 2.4, PI))
	if s < 0.5:
		y = lerpf(-0.55, y, smoothstep(0.0, 0.5, s))
	else:
		y = maxf(THICK * (1.0 - 0.8 * u), y - 0.15 * (s - 0.5))
	# Swaying, more toward the end of it, and the tip curling up off the floor to feel.
	var tip := smoothstep(0.62, 1.0, u)
	var side := 0.30 * sin(s * 1.9 + _t * 0.55) * smoothstep(0.1, 1.0, u) + 0.16 * tip * sin(_t * 1.7)
	return Vector3(s * 0.86 - 0.22 * tip, y + tip * (0.20 + 0.13 * sin(_t * 1.2)), side)

func _draw() -> void:
	if not _mi.visible:
		return
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var ix := PackedInt32Array()
	# Going back, it runs down its own line into the water.
	var off := (1.0 - out) * 1.15
	var prev_side := Vector3.BACK
	for r in RINGS + 1:
		var u := float(r) / float(RINGS)
		var a := u - off
		var p := _at(a) if a >= 0.0 else _at(0.0) + Vector3(-0.1, 1.0, 0.0).normalized() * a * LENGTH
		var q := _at(a + 0.02) if a >= 0.0 else _at(0.0)
		var fwd := (q - p).normalized() if q.distance_to(p) > 0.0001 else Vector3.RIGHT
		var side := (prev_side - fwd * prev_side.dot(fwd)).normalized()
		prev_side = side
		var up := side.cross(fwd).normalized()
		if up.y < 0.0:
			up = -up
		var rad := lerpf(THICK, 0.012, pow(u, 1.25)) * (1.0 + 0.05 * sin(u * 70.0))
		for k in SIDES + 1:
			var ang := TAU * float(k) / float(SIDES)
			var d := side * cos(ang) + up * sin(ang)
			v.append(p + d * rad)
			n.append(d)
			var low := smoothstep(0.1, -0.55, sin(ang))
			var spot := 0.75 + 0.35 * sin(u * 41.0 + ang * 3.0) * sin(u * 17.0 - ang * 2.0)
			# Suckers: pale rings along the belly, in two rows.
			var suck := low * (0.55 + 0.45 * absf(sin(u * 62.0 + (0.0 if cos(ang) > 0.0 else 1.5))))
			c.append((BACK * spot).lerp(BELLY, suck))
	for r in RINGS:
		for k in SIDES:
			var a0 := r * (SIDES + 1) + k
			var b0 := a0 + SIDES + 1
			ix.append_array([a0, a0 + 1, b0, a0 + 1, b0 + 1, b0])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_INDEX] = ix
	_mesh.clear_surfaces()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
