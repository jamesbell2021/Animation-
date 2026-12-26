class_name KegStore
extends Node3D
## The keg store at the back of The Creel, where the view from overhead can't see it:
## boarded up, with a lamp left burning inside and its light coming through the boards
## and over the setts, which is what gives it away. Any blow breaks it in: the boathook, a
## boot, a shot, a bomb (HordeArms and HordeBuild go round the group "boarded"). Behind:
## the gun from under the bar, the last of the brandy, and one of the finds.
##
## Its own +Z is out from the pub's back wall. Whoever's in charge (alone, or the LAN's
## host) counts the blows; the others are told what's left of it (`set_left`).

const HP := 66.0
## Half its opening's width, and how far out from the wall the boards are.
const HALF := 0.82
const FRONT := 1.0
const TALL := 1.62
const BOARDS := 5
const OLD := Color(0.62, 0.56, 0.48)
const WHAT := "shotgun"
const LAMP := 22.0

var game: Node
var left := HP
var open := false
var find: Find
var _boards: Array = []
var _loose: Array = []
var _shake := 0.0
var _t := 0.0
var _lamp: SpotLight3D
var _glow: OmniLight3D

func _ready() -> void:
	name = "KegStore"
	add_to_group("boarded")
	_build()
	_nail_up()
	_light()
	find = Find.lay(self, "bottle_hold", Vector3(0.47, 0.93, 0.60), 0.5)
	if find != null:
		find.by_touch = true
		find.shut = true

func _build() -> void:
	var k := MeshKit.new()
	var stone := Color(0.60, 0.60, 0.60)
	# Two cheeks of rubble, lower at the front, and the slab it stands on.
	for s: float in [-1.0, 1.0]:
		var x := s * (HALF + 0.17)
		for i in 5:
			var z := 0.10 + 0.20 * float(i)
			k.bevelled("stone", Vector3(0.34, 2.30 - 0.42 * z, 0.205), Vector3(x + 0.01 * float(i % 2), (2.30 - 0.42 * z) * 0.5 - 0.18, z), stone.darkened(0.05 * float((i * 3) % 4)), Basis.IDENTITY, 0.02)
	k.bevelled("dressed", Vector3(HALF * 2.0 + 0.7, 0.30, 1.16), Vector3(0.0, 0.05, 0.56), Color(0.62, 0.61, 0.58), Basis.IDENTITY, 0.02)
	k.bevelled("dressed", Vector3(HALF * 2.0 + 0.62, 0.22, 0.26), Vector3(0.0, TALL + 0.29, 0.93), Color(0.72, 0.71, 0.68), Basis.IDENTITY, 0.025)
	# Its roof: rafters, sarking, and slates in four courses, one slipped.
	var pitch := Basis(Vector3.RIGHT, 0.40)
	k.box("boards", Vector3(HALF * 2.0 + 0.72, 0.04, 1.30), Vector3(0.0, 2.17, 0.54), OLD.darkened(0.45), pitch)
	for r in 4:
		var n := 8 if r % 2 == 0 else 9
		for i in n:
			var w := (HALF * 2.0 + 0.78) / 8.0
			var x := (float(i) - float(n - 1) * 0.5) * w
			var at := Vector3(clampf(x, -HALF - 0.36, HALF + 0.36), 0.045 + 0.012 * float(i % 2), 0.52 - 0.31 * float(r))
			var turn := Basis(Vector3.UP, 0.03 * sin(float(i * 7 + r * 5)))
			if r == 1 and i == 6:
				turn = Basis(Vector3.UP, 0.5)
				at.z += 0.16
			k.bevelled("slate", Vector3(w - 0.012, 0.018, 0.42), Vector3(0.0, 2.17, 0.54) + pitch * at, Color(0.95, 0.95, 1.0).darkened(0.07 * float((i * 5 + r * 3) % 4)), pitch * turn * Basis(Vector3.RIGHT, -0.05), 0.004)
	# What's kept in it: kegs, one with a tap in it and one to stand a bottle on, and a
	# shelf with the good stuff.
	FindPlaces._cask(k, Transform3D(Basis(Vector3.UP, 0.4), Vector3(0.47, 0.56, 0.52)), 0.27, 0.72, 3)
	FindPlaces._cask(k, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(-0.42, 0.50, 0.42)), 0.29, 0.70, 5)
	FindPlaces._cask(k, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(-0.44, 1.06, 0.38)), 0.27, 0.66, 9)
	k.rod("brass", Vector3(-0.42, 0.40, 0.77), Vector3(-0.42, 0.40, 0.87), 0.018, Color(1.0, 0.86, 0.5), 8)
	k.rod("brass", Vector3(-0.42, 0.40, 0.85), Vector3(-0.42, 0.46, 0.85), 0.012, Color(1.0, 0.86, 0.5), 8)
	k.timber("boards", Vector3(-0.80, 1.45, 0.16), Vector3(0.80, 1.45, 0.16), 0.24, 0.035, OLD.darkened(0.2))
	for i in 7:
		var c: Color = [Color(0.12, 0.22, 0.13), Color(0.24, 0.13, 0.05), Color(0.32, 0.34, 0.30)][i % 3]
		var x := -0.62 + 0.21 * float(i)
		k.cyl("glass", 0.040, 0.042, 0.17, Vector3(x, 1.555, 0.17), c, 10)
		k.cyl("glass", 0.016, 0.036, 0.05, Vector3(x, 1.665, 0.17), c, 10)
		k.cyl("glass", 0.015, 0.015, 0.06, Vector3(x, 1.715, 0.17), c, 8)
	k.finish(self)
	# The dark behind it all.
	FindPlaces._void(self, Vector3(0.0, 1.0, 0.03), Vector3(0.0, 0.0, 1.0), HALF * 2.0, 1.9)
	var b := StaticBody3D.new()
	b.collision_layer = 1
	b.collision_mask = 0
	add_child(b)
	Geo.box_shape(b, Vector3(HALF * 2.0 + 0.7, 2.2, 0.95), Vector3(0.0, 1.1, 0.48))
	# Its slates, for the view from behind a keeper.
	Geo.box_shape(Geo.overhead(self), Vector3(HALF * 2.0 + 0.9, 0.75, 1.25), Vector3(0.0, 2.38, 0.58))

# Five boards across the front, no two nailed up by the same hand, and what Morag Duthie
# thought about it, in chalk.
func _nail_up() -> void:
	for i in BOARDS:
		var n := Node3D.new()
		var y := 0.36 + 0.30 * float(i)
		var lean: float = [0.05, -0.09, 0.02, 0.12, -0.05][i]
		n.position = Vector3(0.0, y, FRONT + 0.03 + 0.012 * float(i % 2))
		n.rotation.z = lean
		add_child(n)
		var k := MeshKit.new()
		var over := HALF + 0.22 + 0.05 * float((i * 3) % 4)
		k.timber("boards", Vector3(-over, 0.0, 0.0), Vector3(over, 0.0, 0.0), 0.185, 0.032, OLD.darkened(0.07 * float((i * 2) % 3)), Vector3.BACK)
		for s: float in [-1.0, 1.0]:
			for q: float in [-0.04, 0.045]:
				k.cyl("iron", 0.012, 0.014, 0.014, Vector3(s * (HALF + 0.12), q, 0.022), Color(0.30, 0.22, 0.18), 6, Basis(Vector3.RIGHT, PI * 0.5))
		k.finish(n)
		if i == 2:
			var words := HarbourProps.lettering("SHUT. THIS MEANS YOU, SANDY", 1.42, 0.095, Color(0.90, 0.90, 0.86), false)
			words.position = Vector3(0.0, 0.0, 0.022)
			n.add_child(words)
		_boards.append(n)

func _light() -> void:
	_glow = OmniLight3D.new()
	_glow.light_color = Color(1.0, 0.66, 0.32)
	_glow.light_energy = 1.7
	_glow.omni_range = 2.4
	_glow.shadow_enabled = false
	_glow.position = Vector3(0.05, 1.20, 0.55)
	add_child(_glow)
	# Through the gaps in the boards and out over the setts.
	_lamp = SpotLight3D.new()
	_lamp.light_color = Color(1.0, 0.70, 0.36)
	_lamp.light_energy = LAMP
	_lamp.spot_range = 12.0
	_lamp.spot_angle = 48.0
	_lamp.spot_attenuation = 0.6
	_lamp.shadow_enabled = true
	_lamp.shadow_blur = 0.6
	_lamp.light_volumetric_fog_energy = 2.5
	_lamp.position = Vector3(0.08, 1.32, 0.30)
	# (Nearly level: the stripes have to reach past the roof to be seen from overhead.)
	_lamp.rotation = Vector3(-0.14, PI, 0.0)
	add_child(_lamp)
	# The lamp itself, on a nail.
	var k := MeshKit.new()
	k.cyl("iron", 0.055, 0.065, 0.05, Vector3(0.08, 1.60, 0.42), Color(0.25, 0.22, 0.2), 10)
	k.cyl("iron", 0.03, 0.055, 0.05, Vector3(0.08, 1.80, 0.42), Color(0.25, 0.22, 0.2), 10)
	for i in 4:
		var a := TAU * float(i) / 4.0 + 0.4
		k.rod("iron", Vector3(0.08 + cos(a) * 0.05, 1.62, 0.42 + sin(a) * 0.05), Vector3(0.08 + cos(a) * 0.05, 1.78, 0.42 + sin(a) * 0.05), 0.005, Color(0.25, 0.22, 0.2), 5)
	k.finish(self, {}, false)
	var flame := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.028
	sm.height = 0.10
	flame.mesh = sm
	var hot := StandardMaterial3D.new()
	hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hot.albedo_color = Color(1.0, 0.80, 0.45) * 3.0
	flame.material_override = hot
	flame.position = Vector3(0.08, 1.70, 0.42)
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flame)

func _process(delta: float) -> void:
	_t += delta
	var flick := 1.0 + 0.07 * sin(_t * 9.0) + 0.05 * sin(_t * 23.0 + 1.0)
	_glow.light_energy = 1.7 * flick
	_lamp.light_energy = LAMP * flick
	_shake = maxf(0.0, _shake - delta * 4.0)
	for i in _boards.size():
		var n: Node3D = _boards[i]
		if n != null:
			n.position.x = 0.022 * _shake * sin(_t * 70.0 + float(i) * 2.0)
	for l: Dictionary in _loose.duplicate():
		_fall(l, delta)

# A board on its way: up and out, turning over, and flat on the setts.
func _fall(l: Dictionary, delta: float) -> void:
	var n: Node3D = l["node"]
	var v: Vector3 = l["v"]
	v.y -= 11.0 * delta
	n.position += v * delta
	n.rotate_object_local((l["axis"] as Vector3), float(l["spin"]) * delta)
	var g := global_transform * n.position
	var floor_y := Terrain.height_at(g.x, g.z) - global_position.y + 0.03
	if n.position.y <= floor_y and v.y < 0.0:
		n.position.y = floor_y
		n.rotation = Vector3(-PI * 0.5, n.rotation.y, randf_range(-0.05, 0.05))
		if not bool(l["heard"]):
			Audio.sfx("thunk", n.global_position, -9.0, 0.3)
		_loose.erase(l)
		return
	l["v"] = v

# ---- being broken in ----

## Whether it's in the way of a swing or a boot from `from`: within `reach`, and within
## `half_deg` of the way it's going.
func in_reach(from: Vector3, dir: Vector3, reach: float, half_deg: float) -> bool:
	if open:
		return false
	var o := to_local(from)
	if o.z < FRONT * 0.5:
		return false
	var near := Vector3(clampf(o.x, -HALF, HALF), 0.0, FRONT) - Vector3(o.x, 0.0, o.z)
	var d := near.length()
	if d > reach:
		return false
	var flat := global_basis.inverse() * Vector3(dir.x, 0.0, dir.z)
	return d < 0.5 or (near / d).dot(flat.normalized()) > cos(deg_to_rad(half_deg))

## Whether a shot from `from` meets the boards within `reach`.
func in_line(from: Vector3, dir: Vector3, reach: float) -> bool:
	if open:
		return false
	var o := to_local(from)
	var d := global_basis.inverse() * dir
	if d.z > -0.05 or o.z < FRONT:
		return false
	var t := (FRONT - o.z) / d.z
	return t < reach and absf(o.x + d.x * t) < HALF + 0.2

## A blow, on the machine that counts.
func hurt(amount: float) -> void:
	if open or amount <= 0.0:
		return
	set_left(left - amount)
	if HordeNet.is_host():
		HordeNet.send_event("boards", [left])

## What's left of the boards, on every machine: some of them come away with each blow.
func set_left(n: float) -> void:
	if open:
		return
	left = n
	_shake = 1.0
	var at := global_transform * Vector3(0.0, 0.9, FRONT + 0.1)
	if n <= 0.0:
		_burst(at)
		return
	Audio.sfx("thunk", at, 1.0, 0.15)
	FX.splinters(game if game != null else get_parent(), at + Vector3(0.0, 0.2, 0.0))
	var stand := ceili(float(BOARDS) * n / HP)
	while _standing() > stand:
		_off(_top_board())

func _standing() -> int:
	return _boards.filter(func(b) -> bool: return b != null).size()

# (The middle one, with the words on it, holds longest.)
func _top_board() -> int:
	for i: int in [4, 0, 3, 1, 2]:
		if _boards[i] != null:
			return i
	return -1

func _off(i: int, hard: float = 1.0) -> void:
	if i < 0:
		return
	var n: Node3D = _boards[i]
	_boards[i] = null
	_loose.append({"node": n, "v": Vector3(randf_range(-1.3, 1.3), randf_range(1.6, 3.0), randf_range(1.0, 2.6)) * hard, "axis": Vector3(1.0, randf_range(-0.4, 0.4), 0.0).normalized(), "spin": randf_range(-7.0, 7.0), "heard": false})

func _burst(at: Vector3) -> void:
	open = true
	remove_from_group("boarded")
	for i in BOARDS:
		if _boards[i] != null:
			_off(i, 1.35)
	var where := game if game != null else get_parent()
	for x: float in [-0.5, 0.0, 0.5]:
		FX.splinters(where, at + global_basis.x * x + Vector3(0.0, 0.25, 0.0))
	Audio.sfx("post_snap", at, 6.0, 0.08)
	Audio.sfx("door_slam", at, 0.0, 0.1)
	Feel.shake(0.3, at)
	if find != null and is_instance_valid(find):
		find.shut = false
	Events.secret_found.emit("keg_store")
	if game == null or not game.authority():
		return
	# What's in it for them, tonight and every night.
	var out := global_transform * Vector3(-0.2, 0.0, FRONT + 1.2)
	game._drop("crate", out, 1, WHAT)
	for x: float in [-0.9, 0.9]:
		game._drop("bomb", global_transform * Vector3(x, 0.0, FRONT + 1.0), 1)
