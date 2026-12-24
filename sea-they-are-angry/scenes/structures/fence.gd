class_name Fence
extends Structure

const WOOD := Color(0.40, 0.30, 0.20)
# Upgraded fences are tarred black and bound with iron.
const TARRED := Color(0.17, 0.14, 0.12)
const ROT := Color(0.2, 0.15, 0.1)
const HEIGHT := 1.4
const THICKNESS := 0.3

var length := 4.0
var _meshes: Array[MeshInstance3D] = []
var _mat: StandardMaterial3D
var _shape: CollisionShape3D
var _posts: Array[MeshInstance3D] = []
var _post_lean: Array[Vector3] = []
var _stumps: Array[MeshInstance3D] = []
var _braces: Array[MeshInstance3D] = []
var _top_rail: Node3D
var _low_rail: Node3D
var _wood := WOOD
var _smash_at := 0
var _bands: Array[MeshInstance3D] = []

# Stakes are quick to drive back in: one driftwood mends half a fence, so a day's
# beachcombing can stand most of the line back up.
const MEND := Balance.MEND_FENCE

func repair_amount() -> int:
	return MEND

func _init(p_length: float = 4.0) -> void:
	length = p_length
	id = "fence"
	max_hp = 100

# A stake `h` out of the ground, cut to a point, its foot well down in it: `dy` is the
# ground's height there. It turns about its foot, as a driven stake does.
func _stake(x: float, h: float, dy: float, tone: Color, broken: bool = false) -> MeshInstance3D:
	var k := MeshKit.new()
	k.rod("beam", Vector3(0.0, -0.4, 0.0), Vector3(0.0, h * 0.55, 0.0), 0.108, tone, 9, 0.1)
	k.rod("beam", Vector3(0.0, h * 0.55, 0.0), Vector3(0.012, h, 0.0), 0.1, tone, 9, 0.088)
	if broken:
		# Snapped off: a splintered head.
		for i in 5:
			var a := TAU * float(i) / 5.0
			var r := Vector3(cos(a), 0.0, sin(a)) * 0.05
			k.rod("beam", Vector3(0.012, h - 0.02, 0.0) + r, Vector3(0.012, h + 0.05 + 0.05 * float((i * 3) % 4), 0.0) + r * 1.2, 0.035, tone.lightened(0.2), 4, 0.004)
	else:
		k.cyl("beam", 0.088, 0.008, 0.24, Vector3(0.012, h + 0.12, 0.0), tone.lightened(0.16), 9)
	var mi: MeshInstance3D = k.finish(self, {"beam": _mat})["beam"]
	mi.position = Vector3(x, dy, 0.0)
	return mi

# A rail run from post to post, each length lapped over the last: it follows the ground, so
# on a slope it meets every post at the same height. Drawn thin and, for an upgraded fence,
# thick.
func _rail(xs: Array[float], dys: Array[float], y: float, z: float) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	for thick: float in [1.0, 1.5]:
		var k := MeshKit.new()
		for i in xs.size() - 1:
			var way := Vector3(xs[i + 1] - xs[i], dys[i + 1] - dys[i], 0.0).normalized()
			var lap := z + 0.022 * float(i % 2)
			k.timber("beam", Vector3(xs[i], y + dys[i], lap) - way * 0.14, Vector3(xs[i + 1], y + dys[i + 1], lap) + way * 0.14,
				0.13 * thick, 0.05 * thick, Color(0.92, 0.9, 0.86).darkened(0.1 * float((i * 5 + int(y * 10.0)) % 3)), Vector3.BACK, 0.014)
			for e: float in [xs[i], xs[i + 1]]:
				k.cyl("iron", 0.013, 0.013, 0.014, Vector3(e, y + dys[i if e == xs[i] else i + 1], lap + signf(z) * 0.028 * thick), Color(0.25, 0.2, 0.17), 6, Basis(Vector3.RIGHT, PI * 0.5))
		k.finish(_named(root, "Thin" if thick == 1.0 else "Thick"), {"beam": _mat})
	(root.get_node("Thick") as Node3D).visible = false
	return root

func _named(parent: Node3D, n: String) -> Node3D:
	var h := Node3D.new()
	h.name = n
	parent.add_child(h)
	return h

func _build() -> void:
	_mat = MeshKit.own("beam")
	var tones := [Color(1.0, 0.97, 0.92), Color(1.0, 1.0, 1.0), Color(0.8, 0.76, 0.7)]
	var posts := int(floor(length / 0.9)) + 1
	var step := length / float(posts - 1)
	var xs: Array[float] = []
	var dys: Array[float] = []
	for i in posts:
		var x := -length * 0.5 + step * float(i)
		var g := to_global(Vector3(x, 0.0, 0.0))
		xs.append(x)
		dys.append(Terrain.height_at(g.x, g.z) - global_position.y)
	var stumps := MeshInstance3D.new()
	stumps.visible = false
	add_child(stumps)
	_stumps.append(stumps)
	var lash := MeshKit.new()
	for i in posts:
		var h := 1.15 + 0.22 * float((i * 5) % 4) / 3.0
		var post := _stake(xs[i], h, dys[i], tones[(i * 7) % 3])
		var lean := Vector3(0.05 * float((i * 7) % 3 - 1), 0.0, 0.06 * float((i * 3) % 3 - 1))
		post.rotation = lean
		_posts.append(post)
		_post_lean.append(lean)
		_meshes.append(post)
		for ry: float in [0.45, 0.95]:
			for t in 3:
				lash.torus("rope", 0.118, 0.014, Vector3(xs[i] + (0.0 if t < 2 else 0.01), ry + dys[i] - 0.03 + 0.03 * float(t), 0.02), Color(0.55, 0.47, 0.30).darkened(0.08 * float(t)),
					Basis(Vector3.RIGHT, 0.35 - 0.35 * float(t)), 9, 4)
		var stump := _stake(xs[i], 0.2 + 0.12 * float((i * 3) % 3), dys[i], tones[(i + 1) % 3], true)
		stump.rotation = Vector3(0.25 * float((i % 3) - 1), 0.0, 0.3)
		stump.reparent(stumps, false)
	var tied: MeshInstance3D = lash.finish(self)["rope"]
	_meshes.append(tied)
	_low_rail = _rail(xs, dys, 0.45, 0.115)
	_top_rail = _rail(xs, dys, 0.95, 0.115)
	# Cross braces on alternate bays.
	var br := MeshKit.new()
	for i in range(0, posts - 1, 2):
		br.timber("beam", Vector3(xs[i], 0.36 + dys[i], -0.115), Vector3(xs[i + 1], 1.02 + dys[i + 1], -0.115), 0.09, 0.045, Color(0.8, 0.78, 0.74), Vector3.BACK, 0.01)
	var brace: MeshInstance3D = br.finish(self, {"beam": _mat})["beam"]
	_braces.append(brace)
	_meshes.append(brace)
	_shape = Geo.box_shape(self, Vector3(length, HEIGHT, THICKNESS), Vector3(0.0, HEIGHT * 0.5, 0.0))
	# Iron straps round each post, shown from defences level 3.
	for post in _posts:
		var ir := MeshKit.new()
		for y: float in [0.24, 0.7]:
			ir.cyl("iron", 0.113, 0.111, 0.06, Vector3(0.004, y, 0.0), Color(0.2, 0.19, 0.19), 9, Basis.IDENTITY, 0.0, TAU, false)
			ir.box("iron", Vector3(0.03, 0.05, 0.03), Vector3(0.0, y, -0.118), Color(0.2, 0.19, 0.19))
		var band: MeshInstance3D = ir.finish(post)["iron"]
		band.visible = false
		_bands.append(band)

## Defences level 1 to 3: tarred, thicker rails at 2, iron-strapped posts at 3.
func set_level(l: int) -> void:
	_wood = WOOD if l <= 1 else TARRED
	for rail: Node3D in [_low_rail, _top_rail]:
		(rail.get_node("Thin") as Node3D).visible = l <= 1
		(rail.get_node("Thick") as Node3D).visible = l > 1
	for b in _bands:
		b.visible = l >= 3
	_refresh()

func _refresh() -> void:
	if _mat == null:
		return
	var r := health_ratio()
	_mat.albedo_color = ROT.lerp(_wood, r) * 2.6
	var standing := hp > 0
	for m in _meshes:
		m.visible = standing
	_low_rail.visible = standing
	_top_rail.visible = standing
	for st in _stumps:
		st.visible = not standing
	if standing:
		# Damage shows: braces snap first, then the top rail, and the stakes lean.
		for b in _braces:
			b.visible = r > 0.66
		_top_rail.visible = r > 0.4
		var sag := (1.0 - r) * 0.35
		for i in _posts.size():
			_posts[i].rotation = _post_lean[i] + Vector3(sag * (1.0 if i % 2 == 0 else -0.6), 0.0, sag * 0.5)
	_shape.set_deferred("disabled", not standing)

## Hit by something that doesn't stop for it (a kraken's arm, going `way`): the stakes are
## snapped off and thrown, and it's down.
func smash(way: Vector3) -> void:
	if hp <= 0 or Time.get_ticks_msec() < _smash_at:
		return
	_smash_at = Time.get_ticks_msec() + 3000
	for i in _posts.size():
		if i % 2 == 0 or _posts.size() < 5:
			var piece := MeshInstance3D.new()
			piece.mesh = _posts[i].mesh
			piece.material_override = _mat
			PostRow.fling(get_parent(), _posts[i].global_transform, piece, Vector3(0.2, 1.1, 0.2), way)
		FX.splinters(get_parent(), _posts[i].global_position + Vector3(0.0, 0.6, 0.0))
	Audio.sfx("post_snap", global_position, 2.0, 0.15)
	if not Net.is_client():
		take_damage(hp)

func stakes() -> Array[MeshInstance3D]:
	return _posts

func display_name() -> String:
	return "fence"

# Distance to the fence segment rather than its centre, so a long fence is reachable along its length.
func surface_distance(p: Vector3) -> float:
	var local := to_local(p)
	var dx := maxf(0.0, absf(local.x) - length * 0.5)
	var dz := maxf(0.0, absf(local.z) - THICKNESS * 0.5)
	return Vector2(dx, dz).length()
