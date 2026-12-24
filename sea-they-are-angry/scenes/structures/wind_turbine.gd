class_name WindTurbine
extends Structure
## The camp's wind turbine: an early-1980s Danish-style machine put up on the holm's
## north-west knoll, outside the wire, long after the camp's war. Three white blades on
## an upwind rotor, a cream glass-fibre nacelle that turns to face the wind, a galvanised
## lattice tower, and a control cabinet at its foot, from which the cable runs on poles
## to the compound. It powers the strings of lights round the wire (Camp).
##
## Creatures raiding the holm go for it. Every blow makes the lights blink; badly
## damaged it smokes and the lights flicker; wrecked, a blade hangs broken, the rotor
## stops, and the compound goes dark until it's mended (scrap, at the cabinet).

## Something hit it: the lights blink (on the LAN too: it comes with the host's health).
signal struck

const TOWER_H := 9.0
const BASE := 0.95
const TOP := 0.28
const SECTIONS := 5
const HUB_H := TOWER_H + 0.55
const BLADE := 3.6
## How fast the rotor turns (rad/s) with the wind (m/s): barely creeping in a calm,
## turning steadily in the day's breeze, racing in a gale.
const SPIN_CREEP := 0.2
const SPIN_MAX := 6.5
const WIND_FROM := 0.5
const WIND_FULL := 5.0
## The rotor's inertia: it picks up in a gust faster than it runs down.
const SPIN_UP := 1.5
const SPIN_DOWN := 0.5
## The yaw drive turns the head round to follow the wind this fast (rad/s).
const YAW_RATE := 0.25
const STEEL := Color(0.62, 0.64, 0.64)
const CREAM := Color(0.90, 0.88, 0.80)
const BLADE_WHITE := Color(0.95, 0.95, 0.93)
const CABINET := Color(0.42, 0.47, 0.42)

var rotor: Node3D
var nacelle: Node3D
var spin := 0.0
var _blades: Array[Node3D] = []
var _sound: AudioStreamPlayer3D
var _last_hp := -1
var _wobble := 0.0

func _init() -> void:
	id = "turbine"
	max_hp = 160

func _ready() -> void:
	super._ready()
	add_to_group("camp")
	_last_hp = hp
	health_changed.connect(_on_health)
	_sound = AudioStreamPlayer3D.new()
	_sound.stream = Audio.stream("turbine")
	_sound.bus = "SFX"
	_sound.unit_size = 8.0
	_sound.max_distance = 50.0
	_sound.volume_db = -12.0
	_sound.position = Vector3(0.0, HUB_H, 0.0)
	add_child(_sound)
	_sound.play()
	# Face the wind, and already turning, from the start.
	nacelle.rotation.y = _into_wind()
	spin = spin_for(Weather.wind_now.length())

func display_name() -> String:
	return "the wind turbine"

func repair_cost() -> Dictionary:
	return scrap_or_wood()

## Wrecked to turning in two mends.
func repair_amount() -> int:
	return Balance.MEND_TURBINE

func smoke_point() -> Vector3:
	return Vector3(0.0, HUB_H + 0.2, 0.4)

## Generating: standing, so the lights have power.
func generating() -> bool:
	return not is_destroyed()

func _on_health(new_hp: int, _max: int) -> void:
	if _last_hp >= 0 and new_hp < _last_hp:
		struck.emit()
	_last_hp = new_hp

func _on_damaged() -> void:
	if is_inside_tree():
		FX.sparks(get_parent(), global_position + Vector3(0.0, 1.0, 0.0))
		Audio.sfx("hit", global_position, -4.0, 0.15)
		Audio.sfx("crackle", global_position + Vector3(0.0, 1.0, 0.0), -6.0, 0.2)

# To the tower's legs, where creatures tear at it and keepers mend it at the cabinet.
func surface_distance(p: Vector3) -> float:
	var local := to_local(p)
	var dx := maxf(0.0, absf(local.x) - BASE)
	var dz := maxf(0.0, absf(local.z) - BASE)
	return Vector2(dx, dz).length()

# The way the rotor should face: into the wind (it's an upwind machine).
static func _into_wind() -> float:
	var w := Weather.wind_now
	if Vector2(w.x, w.z).length() < 0.05:
		w = Weather.WIND_DIR
	return atan2(w.x, w.z)

## The rotor's speed for a wind of `w` m/s.
static func spin_for(w: float) -> float:
	return SPIN_CREEP + clampf((w - WIND_FROM) / (WIND_FULL - WIND_FROM), 0.0, 1.0) * (SPIN_MAX - SPIN_CREEP)

func _process(delta: float) -> void:
	if rotor == null:
		return
	# The yaw drive: steadily round to face the wind as it veers and backs.
	if not is_destroyed():
		nacelle.rotation.y = rotate_toward(nacelle.rotation.y, _into_wind(), YAW_RATE * delta)
	var want := 0.0
	if not is_destroyed():
		want = spin_for(Weather.wind_now.length())
		if health_ratio() < 0.5:
			want *= 0.7
	spin = move_toward(spin, want, delta * (SPIN_UP if want > spin else SPIN_DOWN))
	rotor.rotate_object_local(Vector3.FORWARD, spin * delta)
	# A damaged rotor runs out of true.
	_wobble += delta * spin
	nacelle.rotation.z = sin(_wobble * 1.0) * 0.03 if health_ratio() < 0.5 and not is_destroyed() else 0.0
	if _sound != null:
		_sound.pitch_scale = clampf(spin / 3.0, 0.4, 1.6)
		_sound.volume_db = -12.0 if spin > 0.2 else -80.0

func _refresh() -> void:
	if _blades.size() < 3:
		return
	var wrecked := is_destroyed()
	# Wrecked: one blade gone, another hanging off its root, the nacelle knocked askew.
	_blades[1].visible = not wrecked
	_blades[2].rotation.x = 0.9 if wrecked else 0.0
	nacelle.rotation.x = -0.12 if wrecked else 0.0

func _build() -> void:
	# The lattice, the pads, the ladder and the cabinet are one mesh for each surface.
	var k := MeshKit.new()
	var c := STEEL
	# Concrete pads under the four legs, a flange and its bolts on each.
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var p := Vector3(sx * BASE, 0.05, sz * BASE)
			k.bevelled("concrete", Vector3(0.56, 0.36, 0.56), p, Color.WHITE, Basis.IDENTITY, 0.03)
			k.bevelled("wire", Vector3(0.26, 0.03, 0.26), p + Vector3(0.0, 0.195, 0.0), c, Basis.IDENTITY, 0.006)
			for bx: float in [-0.09, 0.09]:
				for bz: float in [-0.09, 0.09]:
					k.cyl("wire", 0.016, 0.016, 0.035, p + Vector3(bx, 0.225, bz), Color(0.4, 0.3, 0.22), 6)
	# Four angle-iron legs tapering in, cross-braced in each section with a gusset where
	# the braces meet the leg.
	var corners := func(y: float) -> Array:
		var r := lerpf(BASE, TOP, y / TOWER_H)
		return [Vector3(-r, y, -r), Vector3(r, y, -r), Vector3(r, y, r), Vector3(-r, y, r)]
	for i in 4:
		var foot: Vector3 = corners.call(0.0)[i]
		var head: Vector3 = corners.call(TOWER_H)[i]
		var ix := Vector3(-signf(foot.x), 0.0, 0.0)
		var iz := Vector3(0.0, 0.0, -signf(foot.z))
		k.timber("wire", foot + ix * 0.045 + Vector3(0.0, 0.2, 0.0), head + ix * 0.045, 0.012, 0.09, c, ix, 0.0)
		k.timber("wire", foot + iz * 0.045 + Vector3(0.0, 0.2, 0.0), head + iz * 0.045, 0.012, 0.09, c.darkened(0.08), iz, 0.0)
	for s in SECTIONS:
		var lo: Array = corners.call(TOWER_H * float(s) / float(SECTIONS))
		var hi: Array = corners.call(TOWER_H * float(s + 1) / float(SECTIONS))
		for i in 4:
			var j := (i + 1) % 4
			var up_by := Vector3(0.0, 0.24, 0.0) if s == 0 else Vector3.ZERO
			k.rod("wire", (lo[i] as Vector3) + up_by, hi[j], 0.016, c, 5)
			k.rod("wire", (lo[j] as Vector3) + up_by, hi[i], 0.016, c.darkened(0.06), 5)
			k.rod("wire", hi[i], hi[j], 0.018, c, 5)
			k.box("wire", Vector3(0.13, 0.13, 0.13), hi[i], c.darkened(0.12), Basis(Vector3.UP, PI * 0.25))
	# A ladder up one face: stiles, rungs and a safety line.
	for sx: float in [-0.18, 0.18]:
		k.rod("wire", Vector3(sx, 0.3, -BASE - 0.02), Vector3(sx, TOWER_H + 0.1, -TOP - 0.05), 0.015, c, 5)
	for r in 24:
		var y := 0.5 + float(r) * 0.36
		var z := -lerpf(BASE, TOP, y / TOWER_H) - 0.03
		k.rod("wire", Vector3(-0.18, y, z), Vector3(0.18, y, z), 0.011, c.lightened(0.08), 5)
	# The yaw platform, its toe board, and the yaw ring the head turns on.
	k.bevelled("wire", Vector3(TOP * 2.0 + 0.5, 0.06, TOP * 2.0 + 0.5), Vector3(0.0, TOWER_H + 0.03, 0.0), c, Basis.IDENTITY, 0.01)
	k.cyl("wire", 0.26, 0.22, 0.2, Vector3(0.0, TOWER_H + 0.16, 0.0), c.darkened(0.2), 16)
	_cabinet(k)
	k.finish(self)
	var steel := MeshKit.surface("wire")
	nacelle = Node3D.new()
	nacelle.position = Vector3(0.0, HUB_H, 0.0)
	add_child(nacelle)
	var glass := Look.flat_mat(CREAM, 0.45)
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.36
	cap.height = 2.0
	cap.radial_segments = 20
	cap.rings = 7
	body.mesh = cap
	body.material_override = glass
	body.rotation.x = PI * 0.5
	body.position = Vector3(0.0, 0.0, 0.25)
	body.scale = Vector3(1.0, 1.0, 0.9)
	nacelle.add_child(body)
	# Cooling louvres down the side, the maker's stripe, a hatch and its handles on top,
	# the wind vane and the cups that tell it which way to look.
	var trim := MeshKit.new()
	for sgn: float in [-1.0, 1.0]:
		trim.box("paint", Vector3(0.01, 0.2, 0.52), Vector3(sgn * 0.353, 0.05, 0.6), Color(0.12, 0.13, 0.14))
		for i in 5:
			trim.box("paint", Vector3(0.03, 0.012, 0.5), Vector3(sgn * 0.362, -0.03 + 0.04 * float(i), 0.6), CREAM.darkened(0.25), Basis(Vector3.BACK, sgn * -0.5))
		trim.box("paint", Vector3(0.012, 0.06, 1.3), Vector3(sgn * 0.357, -0.15, 0.25), Color(0.70, 0.16, 0.12))
	trim.bevelled("paint", Vector3(0.36, 0.05, 0.6), Vector3(0.0, 0.345, 0.35), CREAM.darkened(0.06), Basis.IDENTITY, 0.02)
	for z: float in [0.12, 0.58]:
		trim.rod("iron", Vector3(-0.08, 0.39, z), Vector3(0.08, 0.39, z), 0.01, STEEL, 5)
	trim.cyl("paint", 0.2, 0.33, 0.12, Vector3(0.0, -0.36, 0.0), CREAM.darkened(0.12), 14)
	trim.rod("wire", Vector3(0.0, 0.3, 1.0), Vector3(0.0, 0.72, 1.0), 0.013, STEEL, 5)
	trim.rod("wire", Vector3(-0.16, 0.6, 1.0), Vector3(0.16, 0.6, 1.0), 0.01, STEEL, 5)
	trim.box("paint", Vector3(0.008, 0.1, 0.16), Vector3(-0.16, 0.66, 1.07), Color(0.15, 0.15, 0.16))
	for i in 3:
		var a := TAU * float(i) / 3.0
		trim.rod("wire", Vector3(0.16, 0.68, 1.0), Vector3(0.16 + cos(a) * 0.08, 0.68, 1.0 + sin(a) * 0.08), 0.005, STEEL, 3)
		trim.ball("paint", Vector3(0.022, 0.022, 0.022), Vector3(0.16 + cos(a) * 0.08, 0.68, 1.0 + sin(a) * 0.08), Color(0.12, 0.12, 0.13), 6, 4)
	trim.finish(nacelle)
	# The rotor, upwind of the tower: a spinner and three blades.
	rotor = Node3D.new()
	rotor.position = Vector3(0.0, 0.0, -0.95)
	nacelle.add_child(rotor)
	var spinner := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.02
	cone.bottom_radius = 0.3
	cone.height = 0.55
	cone.radial_segments = 18
	spinner.mesh = cone
	spinner.material_override = glass
	spinner.rotation.x = -PI * 0.5
	spinner.position = Vector3(0.0, 0.0, -0.22)
	rotor.add_child(spinner)
	var blade_mesh := _blade_mesh()
	var blade_mat := Look.flat_mat(BLADE_WHITE, 0.4)
	blade_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in 3:
		var arm := Node3D.new()
		arm.rotation.z = TAU * float(i) / 3.0
		rotor.add_child(arm)
		var holder := Node3D.new()
		arm.add_child(holder)
		var bm := MeshInstance3D.new()
		bm.mesh = blade_mesh
		bm.material_override = blade_mat
		holder.add_child(bm)
		_blades.append(holder)
	Geo.box_shape(self, Vector3(BASE * 2.0, 2.0, BASE * 2.0), Vector3(0.0, 1.0, 0.0))

# The control cabinet at its foot on its plinth, and the cable away to the camp.
func _cabinet(k: MeshKit) -> void:
	var at := Vector3(1.4, 0.6, 0.6)
	k.bevelled("concrete", Vector3(0.86, 0.2, 0.6), at - Vector3(0.0, 0.6, 0.0), Color.WHITE, Basis.IDENTITY, 0.02)
	k.bevelled("iron", Vector3(0.7, 1.14, 0.45), at + Vector3(0.0, 0.05, 0.0), CABINET, Basis.IDENTITY, 0.018)
	k.bevelled("iron", Vector3(0.8, 0.05, 0.56), at + Vector3(0.0, 0.64, 0.01), CABINET.lightened(0.08), Basis(Vector3.RIGHT, 0.08), 0.012)
	k.bevelled("iron", Vector3(0.56, 0.94, 0.03), at + Vector3(0.0, 0.03, 0.23), CABINET.darkened(0.15), Basis.IDENTITY, 0.01)
	k.bevelled("paint", Vector3(0.2, 0.17, 0.012), at + Vector3(0.0, 0.26, 0.25), Color(0.92, 0.76, 0.1), Basis.IDENTITY, 0.003)
	k.poly("paint", PackedVector3Array([at + Vector3(-0.055, 0.2, 0.258), at + Vector3(0.055, 0.2, 0.258), at + Vector3(0.0, 0.32, 0.258)]), Color(0.06, 0.05, 0.04), Vector3.BACK)
	k.box("iron", Vector3(0.03, 0.12, 0.04), at + Vector3(0.21, 0.02, 0.26), Color(0.12, 0.12, 0.12))
	for i in 5:
		k.box("paint", Vector3(0.34, 0.012, 0.012), at + Vector3(0.0, -0.32 + 0.035 * float(i), 0.248), Color(0.1, 0.11, 0.1))
	for y: float in [-0.3, 0.36]:
		k.cyl("iron", 0.018, 0.018, 0.1, at + Vector3(-0.29, y, 0.24), Color(0.3, 0.32, 0.3), 6)
	# Conduit up the side to the cable, and armoured cable along to the tower's leg.
	k.rod("iron", at + Vector3(0.0, 0.6, 0.0), Vector3(1.4, 1.32, 0.6), 0.03, Color(0.12, 0.12, 0.12), 8)
	k.cyl("paint", 0.06, 0.04, 0.08, Vector3(1.4, 1.3, 0.6), Color(0.75, 0.72, 0.64), 10)
	k.hang("iron", at + Vector3(-0.3, -0.45, -0.1), Vector3(BASE - 0.05, 0.28, BASE - 0.05), 0.12, 0.022, Color(0.07, 0.07, 0.07), 6, 6)
	k.rod("iron", Vector3(BASE - 0.05, 0.28, BASE - 0.05), Vector3(TOP, TOWER_H, TOP) - Vector3(0.05, 0.0, 0.05), 0.02, Color(0.07, 0.07, 0.07), 5)

## Where the cable leaves the cabinet, for the poles to the camp.
func cable_point() -> Vector3:
	return to_global(Vector3(1.4, 1.3, 0.6))

# A glass-fibre blade along +y: wide near the root, tapering to the tip, a thin
# lens-shaped section that twists flatter toward the tip.
static func _blade_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stations := 14
	var rows := []
	for i in stations:
		var t := float(i) / float(stations - 1)
		var r := lerpf(0.32, BLADE, t)
		var chord := lerpf(0.42, 0.13, t) if t > 0.08 else 0.16
		var thick := chord * (0.22 if t > 0.08 else 0.9)
		var twist := lerpf(0.35, 0.05, t)
		var pts := []
		for p in [Vector2(-chord * 0.35, 0.0), Vector2(0.0, thick * 0.5), Vector2(chord * 0.65, 0.0), Vector2(0.0, -thick * 0.5)]:
			var q: Vector2 = (p as Vector2).rotated(twist)
			pts.append(Vector3(q.x, r, q.y))
		rows.append(pts)
	for i in stations - 1:
		for k in 4:
			var a: Vector3 = rows[i][k]
			var b: Vector3 = rows[i][(k + 1) % 4]
			var c: Vector3 = rows[i + 1][(k + 1) % 4]
			var d: Vector3 = rows[i + 1][k]
			for v in [a, b, c, a, c, d]:
				st.add_vertex(v)
	var tip: Array = rows[stations - 1]
	for v in [tip[0], tip[1], tip[2], tip[0], tip[2], tip[3]]:
		st.add_vertex(v)
	st.generate_normals()
	return st.commit()
