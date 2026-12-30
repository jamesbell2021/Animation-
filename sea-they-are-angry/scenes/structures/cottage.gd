class_name Cottage
extends Structure
## The keepers' cottage: whitewashed stone, slate roof, chimney, windows that
## glow from dusk to dawn. Inside: eat, load flares, mix dirty fuel, buy upgrades.

const WIDTH := 4.2
const DEPTH := 3.0
const WALL_H := 2.0
const WALL := Color(0.84, 0.82, 0.76)
const STONE := Color(0.42, 0.41, 0.38)
const SLATE := Color(0.20, 0.22, 0.25)
# The whitewash's tint over the harl texture (already near white).
const HARL := Color(1.0, 1.0, 0.97)
const WINDOW_DARK := Color(0.10, 0.12, 0.15)
const WINDOW_LIT := Color(1.0, 0.72, 0.38)
const MEAL := Balance.COST_MEAL
const MEAL_MAX_HP := Balance.MEAL_MAX_HEALTH_GAIN
const FLARE_COST := Balance.COST_FLARE
const MIX_COST := Balance.COST_MIX_FUEL
const MIX_YIELD := Balance.MIX_FUEL_YIELD
## Gull eggs from Gull Rock, boiled: this many make a meal for the store.
const EGGS_MEAL := Balance.COST_EGGS_MEAL
## Kelp broth: a thin meal for the store from the kelp the beds don't need. Dear next to
## the garden (a kelp there grows a meal by dawn), so it's for a full store of kelp.
const BROTH := Balance.COST_BROTH

var _wall_mat: StandardMaterial3D
var _window_mat: StandardMaterial3D
var _door: Node3D
var _lamp: OmniLight3D
var _chimney_top := Vector3.ZERO
const WINDOW_GLOW := 2.6
const LAMP_ENERGY := 1.6
var _lit := false
var _fire_t := 0.0
var _flicker := 1.0
var _smoke_fx: GPUParticles3D
var _slabs: Array[MeshInstance3D] = []
## The room inside (Interior: the cutaway, the walls with their doorway).
var interior: Interior
var _fire_light: OmniLight3D
var _room_light: OmniLight3D
var _day_light: OmniLight3D
## What's in the room: what stands on its floor, and what goes with the roof (Interior).
var _things: Node3D
var _above: Node3D
# The panes from inside: the sky at this time of day.
var _pane_mat: StandardMaterial3D
var _flame_mat: StandardMaterial3D
const PANES := [[Color(0.66, 0.76, 0.84), 0.9], [Color(0.30, 0.36, 0.50), 0.45], [Color(0.035, 0.05, 0.08), 0.12], [Color(0.55, 0.52, 0.52), 0.55]]
const WALL_T := 0.22
const DOOR_X := -0.3
const DOOR_W := 1.0
var _ridge_y := 0.0

func _init() -> void:
	id = "cottage"
	max_hp = 150

func _build() -> void:
	add_to_group("heat")
	add_to_group("fog_lights")
	interior = Interior.new()
	add_child(interior)
	var up := interior.upper
	# Whitewashed harl over rubble walls, a rubble footing and chimney, a slate roof.
	_wall_mat = Look.textured("harl", HARL, 1.2, 0.95, 0.8)
	var stone := Look.textured("rubble", Color.WHITE, 1.4, 0.9, 1.2)
	# The walls, hollow, with the door on the side facing the lighthouse (local -Z).
	interior.walls(self, self, WIDTH, DEPTH, WALL_H + 0.2, 0.0, WALL_T, _wall_mat, DOOR_X, DOOR_W, 1.7)
	# A rubble footing round the outside, a step at the door.
	for f in [[Vector3(WIDTH + 0.2, 0.35, 0.1), Vector3(0.0, 0.1, DEPTH * 0.5 + 0.05)],
			[Vector3(0.1, 0.35, DEPTH + 0.2), Vector3(-WIDTH * 0.5 - 0.05, 0.1, 0.0)],
			[Vector3(0.1, 0.35, DEPTH + 0.2), Vector3(WIDTH * 0.5 + 0.05, 0.1, 0.0)],
			[Vector3(DOOR_X - DOOR_W * 0.5 + WIDTH * 0.5 + 0.1, 0.35, 0.1), Vector3((-WIDTH * 0.5 - 0.1 + DOOR_X - DOOR_W * 0.5) * 0.5, 0.1, -DEPTH * 0.5 - 0.05)],
			[Vector3(WIDTH * 0.5 + 0.1 - DOOR_X - DOOR_W * 0.5, 0.35, 0.1), Vector3((WIDTH * 0.5 + 0.1 + DOOR_X + DOOR_W * 0.5) * 0.5, 0.1, -DEPTH * 0.5 - 0.05)]]:
		var foot := Geo.box(self, f[0], STONE, f[1])
		foot.material_override = stone
	var step := Geo.box(self, Vector3(DOOR_W + 0.2, 0.08, 0.4), STONE, Vector3(DOOR_X, 0.03, -DEPTH * 0.5 - 0.2))
	step.material_override = stone
	# Pitched slate roof from two tilted slabs, with stone gable ends under it.
	var pitch := deg_to_rad(38.0)
	var half := DEPTH * 0.5 + 0.25
	var slab_len := half / cos(pitch)
	var ridge_y := WALL_H + 0.2 + half * tan(pitch)
	for side in [-1.0, 1.0]:
		var slab := Geo.box(up, Vector3(WIDTH + 0.4, 0.14, slab_len + 0.05), SLATE, Vector3(0.0, (WALL_H + 0.2 + ridge_y) * 0.5, side * half * 0.5))
		# Courses of slates along the eaves, each lip facing down the slope: the texture
		# is turned round on the far side.
		var slate := Look.textured("slate", Color.WHITE, 1.0, 0.74, 1.0)
		slate.uv1_scale.z *= side
		slab.material_override = slate
		slab.rotation.x = side * pitch
		_slabs.append(slab)
	_ridge_y = ridge_y
	Geo.roof_shape(Geo.overhead(self), Vector2(WIDTH * 0.5 + 0.2, half + 0.1), WALL_H + 0.15, ridge_y + 0.1)
	for side in [-1.0, 1.0]:
		var gable := MeshInstance3D.new()
		var prism := PrismMesh.new()
		prism.size = Vector3(DEPTH, ridge_y - WALL_H - 0.2, 0.2)
		gable.mesh = prism
		gable.material_override = _wall_mat
		gable.position = Vector3(side * (WIDTH * 0.5 - 0.1), (WALL_H + 0.2 + ridge_y) * 0.5, 0.0)
		gable.rotation.y = PI * 0.5
		up.add_child(gable)
	# Chimney on one gable end.
	var chimney := Geo.box(up, Vector3(0.55, 1.1, 0.55), STONE, Vector3(WIDTH * 0.5 - 0.35, ridge_y + 0.15, 0.0))
	chimney.material_override = stone
	var cope := Geo.box(up, Vector3(0.62, 0.1, 0.62), Color(0.3, 0.29, 0.27), Vector3(WIDTH * 0.5 - 0.35, ridge_y + 0.72, 0.0))
	cope.material_override = Look.textured("rubble", Color(0.7, 0.7, 0.7), 0.8)
	# A ridge of slate along the top, where the two pitches meet.
	var ridge := Geo.box(up, Vector3(WIDTH + 0.42, 0.12, 0.26), SLATE, Vector3(0.0, ridge_y + 0.03, 0.0))
	ridge.material_override = Look.textured("slate", Color(0.8, 0.8, 0.85), 0.5, 0.74)
	_chimney_top = Vector3(WIDTH * 0.5 - 0.35, ridge_y + 0.85, 0.0)
	# The door, standing open into the room: five boards ledged and braced, painted blue.
	_door = Node3D.new()
	_door.position = Vector3(DOOR_X - DOOR_W * 0.5 + 0.05, 0.86, -DEPTH * 0.5 + WALL_T + 0.42)
	_door.rotation.y = deg_to_rad(-80.0)
	up.add_child(_door)
	var d := MeshKit.new()
	var dw := DOOR_W - 0.05
	var blue := Color(0.20, 0.30, 0.38)
	for i in 5:
		d.bevelled("beam", Vector3(dw / 5.0 - 0.004, 1.64, 0.036), Vector3(-dw * 0.5 + dw * (float(i) + 0.5) / 5.0, 0.0, 0.0), blue.darkened(0.05 * float((i * 3) % 4)), Basis.IDENTITY, 0.007)
	for y: float in [-0.58, 0.0, 0.58]:
		d.bevelled("beam", Vector3(dw - 0.05, 0.12, 0.028), Vector3(0.0, y, 0.031), blue.darkened(0.08), Basis.IDENTITY, 0.007)
	for y: float in [-0.58, 0.58]:
		d.box("iron", Vector3(0.52, 0.045, 0.008), Vector3(-0.2, y, -0.022), Color(0.10, 0.10, 0.10))
	d.timber("beam", Vector3(-0.37, -0.52, 0.031), Vector3(0.37, -0.06, 0.031), 0.1, 0.024, blue.darkened(0.08), Vector3.BACK, 0.006)
	d.timber("beam", Vector3(-0.37, 0.06, 0.031), Vector3(0.37, 0.52, 0.031), 0.1, 0.024, blue.darkened(0.08), Vector3.BACK, 0.006)
	d.torus("brass", 0.035, 0.007, Vector3(0.38, 0.02, -0.035), Furniture.BRASS, Basis(Vector3.RIGHT, PI * 0.5), 14, 5)
	d.bevelled("iron", Vector3(0.16, 0.03, 0.016), Vector3(0.36, 0.1, 0.055), Color(0.10, 0.10, 0.10), Basis.IDENTITY, 0.004)
	d.finish(_door)
	_window_mat = Look.glow_mat(WINDOW_DARK, 0.0)
	HarbourProps.furnish(_window_mat)
	_pane_mat = Look.glow_mat(Color.WHITE, 0.5)
	for wx in [-1.45, 0.95]:
		var w := Geo.box(up, Vector3(0.6, 0.55, 0.08), WINDOW_DARK, Vector3(wx, 1.45, -DEPTH * 0.5 - 0.03))
		w.material_override = _window_mat
	var back := Geo.box(up, Vector3(0.6, 0.55, 0.08), WINDOW_DARK, Vector3(0.6, 1.45, DEPTH * 0.5 + 0.03))
	back.material_override = _window_mat
	# Dressed stone where a keeper's eye falls (looks only, one mesh for each material):
	# margins round the windows and the door, quoins up the corners, a course under
	# the eaves, pots on the chimney.
	var trim := HarbourProps.Batch.new()
	var dressed := Color(0.7, 0.67, 0.61)
	for spot: Vector3 in [Vector3(-1.45, 1.45, -1.0), Vector3(0.95, 1.45, -1.0), Vector3(0.6, 1.45, 1.0), Vector3(DOOR_X, 0.9, -1.0)]:
		var is_door := spot.y < 1.0
		var w := DOOR_W + 0.02 if is_door else 0.6
		var h := 1.8 if is_door else 0.55
		var z := spot.z * (DEPTH * 0.5 + 0.07)
		for sx: float in [-1.0, 1.0]:
			trim.box("dressed", Vector3(0.12, h, 0.14), Vector3(spot.x + sx * (w * 0.5 + 0.06), spot.y, z), dressed)
		trim.box("dressed", Vector3(w + 0.32, 0.16, 0.16), Vector3(spot.x, spot.y + h * 0.5 + 0.08, z), dressed.lightened(0.04))
		if not is_door:
			trim.box("dressed", Vector3(w + 0.3, 0.07, 0.24), Vector3(spot.x, spot.y - h * 0.5 - 0.035, spot.z * (DEPTH * 0.5 + 0.1)), dressed.darkened(0.06))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			for i in 6:
				var long := 0.4 if i % 2 == 0 else 0.24
				var y := 0.32 + 0.28 * float(i)
				var c := dressed.darkened(0.05 * float(i % 3))
				trim.box("dressed", Vector3(long, 0.26, 0.035), Vector3(sx * (WIDTH * 0.5 - long * 0.5 + 0.03), y, sz * (DEPTH * 0.5 + 0.017)), c)
				trim.box("dressed", Vector3(0.035, 0.26, 0.64 - long), Vector3(sx * (WIDTH * 0.5 + 0.017), y, sz * (DEPTH * 0.5 - (0.64 - long) * 0.5)), c)
	for sz: float in [-1.0, 1.0]:
		trim.box("dressed", Vector3(WIDTH + 0.08, 0.12, 0.07), Vector3(0.0, WALL_H - 0.06, sz * (DEPTH * 0.5 + 0.035)), dressed)
	for pz: float in [-0.13, 0.13]:
		trim.cyl("paint", 0.1, 0.08, 0.3, Vector3(WIDTH * 0.5 - 0.35, ridge_y + 0.92, pz), Color(0.6, 0.34, 0.22), 8)
	trim.build(up)
	# Four-pane sash windows: painted glazing bars and a sill over each glowing pane.
	var bars := Look.wood(Color(0.82, 0.8, 0.74), 0.4)
	for spot in [Vector3(-1.45, 1.45, -DEPTH * 0.5 - 0.075), Vector3(0.95, 1.45, -DEPTH * 0.5 - 0.075), Vector3(0.6, 1.45, DEPTH * 0.5 + 0.075)]:
		for piece in [[Vector3(0.66, 0.05, 0.03), Vector3(0.0, 0.0, 0.0)], [Vector3(0.05, 0.6, 0.03), Vector3(0.0, 0.0, 0.0)],
				[Vector3(0.68, 0.05, 0.04), Vector3(0.0, 0.3, 0.0)], [Vector3(0.05, 0.6, 0.04), Vector3(-0.32, 0.0, 0.0)],
				[Vector3(0.05, 0.6, 0.04), Vector3(0.32, 0.0, 0.0)]]:
			var bar := Geo.box(up, piece[0], Color.WHITE, spot + piece[1])
			bar.material_override = bars
		var sill := Geo.box(up, Vector3(0.74, 0.06, 0.16), Color.WHITE, spot + Vector3(0.0, -0.31, signf(spot.z) * 0.05))
		sill.material_override = Look.stone(Color(0.5, 0.49, 0.46), 0.6)
	_furnish()
	# The still parts folded together: the walls that darken and the slopes that slip stay.
	Bake.fold(self, Bake.wearing(self, _wall_mat) + [_things])
	Bake.fold(up, Bake.wearing(up, _wall_mat) + _slabs + [_above, _door])
	_lamp = OmniLight3D.new()
	_lamp.light_color = WINDOW_LIT
	_lamp.omni_range = 4.5
	_lamp.light_energy = 0.0
	_lamp.position = Vector3(0.0, 1.4, -DEPTH * 0.5 - 0.8)
	add_child(_lamp)
	_lamp.add_to_group("flicker_lights")
	Cycle.phase_changed.connect(_on_phase_changed)
	_on_phase_changed(Cycle.phase)
	_start_smoke.call_deferred()

# The room: a range at the chimney end with the fire in it, a table and chairs, the log open
# on it by the lamp, a box bed, a dresser of plates with the wireless, a rag rug, oilskins
# on their pegs, and the slates boarded in overhead (Furniture draws it all).
func _furnish() -> void:
	var ix := WIDTH * 0.5 - WALL_T
	var iz := DEPTH * 0.5 - WALL_T
	var f := 0.04
	var k := MeshKit.new()
	var hi := MeshKit.new()
	Furniture.planks(k, ix * 2.0, iz * 2.0, f, Color(0.47, 0.36, 0.26), 15)
	# Boarded to the height of a chair's back, bar the door, the bed and the range.
	var green := Color(0.40, 0.47, 0.41)
	for run: Array in [
			[Vector3(-ix + 0.95, f, iz), Vector3(ix, f, iz), Vector3.FORWARD],
			[Vector3(-ix, f, -iz), Vector3(-ix, f, iz - 1.9), Vector3.RIGHT],
			[Vector3(-ix, f, -iz), Vector3(DOOR_X - DOOR_W * 0.5, f, -iz), Vector3.BACK],
			[Vector3(DOOR_X + DOOR_W * 0.5, f, -iz), Vector3(ix, f, -iz), Vector3.BACK],
			[Vector3(ix, f, -iz), Vector3(ix, f, -0.7), Vector3.LEFT], [Vector3(ix, f, 0.7), Vector3(ix, f, iz), Vector3.LEFT]]:
		Furniture.panelling(k, run[0], run[1], 0.62, green, run[2])
	# Plaster above that, limewashed, and up into the gables.
	var lime := Color(0.80, 0.77, 0.69)
	var y0 := Interior.LOW - 0.02
	var y1 := WALL_H + 0.2
	var dl := DOOR_X - DOOR_W * 0.5
	var dr := DOOR_X + DOOR_W * 0.5
	Furniture.plaster(hi, Vector2(-ix, iz), Vector2(ix, iz), y0, y1, lime, Vector2(0.0, -1.0))
	Furniture.plaster(hi, Vector2(-ix, -iz), Vector2(dl, -iz), y0, y1, lime, Vector2(0.0, 1.0))
	Furniture.plaster(hi, Vector2(dr, -iz), Vector2(ix, -iz), y0, y1, lime, Vector2(0.0, 1.0))
	Furniture.plaster(hi, Vector2(dl, -iz), Vector2(dr, -iz), 1.7, y1, lime, Vector2(0.0, 1.0))
	for s: float in [-1.0, 1.0]:
		Furniture.plaster(hi, Vector2(s * ix, -iz), Vector2(s * ix, iz), y0, y1, lime, Vector2(-s, 0.0))
		var gx := s * (ix - 0.010)
		hi.poly("limewash", PackedVector3Array([Vector3(gx, y1, -iz), Vector3(gx, y1, iz), Vector3(gx, y1 + 0.32, iz), Vector3(gx, _ridge_y - 0.06, 0.0), Vector3(gx, y1 + 0.32, -iz)]), lime, Vector3(-s, 0.0, 0.0))
		# The wall plate the rafters stand on, closing the eaves.
		hi.bevelled("beam", Vector3(ix * 2.0, 0.32, 0.05), Vector3(0.0, y1 + 0.14, s * (iz + 0.015)), Color(0.32, 0.24, 0.17), Basis.IDENTITY, 0.008)
	# Indoors: up to the wallhead, and under each slope of the roof.
	interior.shade(Transform3D(Basis.IDENTITY, Vector3(0.0, y1 * 0.5, 0.0)), Vector3(WIDTH - WALL_T, y1 + 0.4, DEPTH - WALL_T))
	for slab in _slabs:
		var s := signf(slab.position.z)
		var eaves := (DEPTH * 0.5 - WALL_T * 0.5 - absf(slab.position.z)) / cos(slab.rotation.x)
		var top := absf(slab.position.z) / cos(slab.rotation.x)
		interior.shade(slab.transform * Transform3D(Basis.IDENTITY, Vector3(0.0, -0.57, s * (eaves - top) * 0.5)), Vector3(WIDTH - 0.2, 1.1, eaves + top))
	# The range between its jambs, the breast over it, the mantelpiece.
	var hearth := Color(0.52, 0.50, 0.46)
	for s: float in [-1.0, 1.0]:
		for i in 5:
			var c := hearth.darkened(0.07 * float((i * 3 + int(s)) % 3))
			(k if i < 3 else hi).bevelled("dressed", Vector3(0.36, 0.235, 0.17), Vector3(ix - 0.18, f + 0.12 + 0.24 * float(i), s * 0.61), c, Basis.IDENTITY, 0.012)
	hi.bevelled("dressed", Vector3(0.40, 0.20, 1.44), Vector3(ix - 0.19, 1.34, 0.0), hearth.lightened(0.04), Basis.IDENTITY, 0.018)
	hi.bevelled("limewash", Vector3(0.34, 1.62, 1.38), Vector3(ix - 0.17, 2.24, 0.0), lime.darkened(0.04), Basis.IDENTITY, 0.03)
	hi.box("brick", Vector3(0.02, 0.55, 1.06), Vector3(ix - 0.005, 0.97, 0.0), Color(0.24, 0.21, 0.2))
	k.bevelled("dressed", Vector3(0.52, 0.045, 1.3), Vector3(ix - 0.78, f + 0.005, 0.0), hearth.darkened(0.12), Basis.IDENTITY, 0.01)
	var range_at := Furniture.at(ix - 0.27, 0.0, PI * 0.5, f)
	Furniture.cooker(k, hi, range_at, 1.26)
	Furniture.kettle(k, range_at * Furniture.at(-0.24, -0.05, 0.7, 0.717), Color(0.13, 0.24, 0.22))
	Furniture.pan(k, range_at * Furniture.at(0.23, -0.05, 2.4, 0.717), 0.1, 0.11, Color(0.80, 0.80, 0.76))
	Furniture.mantel(hi, Furniture.at(ix - 0.47, 0.0, PI * 0.5, 1.50), 1.4, Furniture.OAK)
	Furniture.picture(hi, Furniture.at(ix - 0.343, 0.0, PI * 0.5, 1.98), 0.32, 0.23, false)
	Furniture.coal(k, Furniture.at(ix - 0.28, -0.94, 0.6, f))
	# The furniture is solid: nobody walks through the range, the table, the bed or the dresser.
	Geo.solid(self, Vector3(0.55, 1.0, 1.4), Vector3(ix - 0.28, 0.5, 0.0))
	# The table: the lamp, the log open at today, tea, a loaf.
	var tx := 0.25
	var tz := 0.2
	Geo.solid(self, Vector3(1.85, 0.9, 0.7), Vector3(tx, 0.45, tz))
	Furniture.table(k, Furniture.at(tx, tz, 0.0, f), 1.0, 0.7, 0.735, Furniture.PINE)
	Furniture.chair(k, Furniture.at(tx - 0.72, tz + 0.02, -PI * 0.5 + 0.12, f), Furniture.OAK)
	Furniture.chair(k, Furniture.at(tx + 0.74, tz + 0.12, PI * 0.5 - 0.45, f), Furniture.OAK.darkened(0.12))
	var on := f + 0.736
	Furniture.oil_lamp(k, Furniture.at(tx + 0.2, tz - 0.1, 0.4, on))
	Furniture.logbook(k, Furniture.at(tx - 0.24, tz + 0.0, PI * 0.5 + 0.1, on))
	Furniture.mug(k, Furniture.at(tx - 0.13, tz - 0.25, 0.8, on), Furniture.ENAMEL)
	Furniture.loaf(k, Furniture.at(tx + 0.26, tz + 0.2, 0.25, on))
	# The bed, the dresser.
	Furniture.box_bed(k, hi, Furniture.at(-ix + 0.475, iz - 0.95, -PI * 0.5, f), 1.9, 0.95, 1.80, Color(0.36, 0.25, 0.17), Color(0.25, 0.31, 0.38))
	Geo.solid(self, Vector3(0.95, 0.65, 1.9), Vector3(-ix + 0.48, 0.32, iz - 0.97))
	Furniture.dresser(k, hi, Furniture.at(1.41, iz - 0.205, 0.0, f), 0.92, Color(0.45, 0.33, 0.22))
	Geo.solid(self, Vector3(0.94, 1.6, 0.4), Vector3(1.41, 0.8, iz - 0.2))
	Furniture.wireless(k, Furniture.at(1.24, iz - 0.31, 0.12, f + 0.866))
	Furniture.jug(k, Furniture.at(1.7, iz - 0.30, 0.9, f + 0.866), Color(0.30, 0.40, 0.46))
	Furniture.rug(k, Furniture.at(0.62, -0.68, 0.08, f), 1.15, 0.66)
	# On the walls: panes to see the weather by, a chart, oilskins by the door.
	var calico := Color(0.62, 0.36, 0.28)
	Furniture.window(hi, Furniture.at(1.12, -iz, PI, 1.45), 0.52, 0.52, calico)
	Furniture.window(hi, Furniture.at(-1.42, -iz, PI, 1.45), 0.5, 0.52, calico)
	Furniture.window(hi, Furniture.at(0.5, iz, 0.0, 1.45), 0.56, 0.52, calico)
	Furniture.picture(hi, Furniture.at(-0.42, iz, 0.0, 1.5), 0.50, 0.38, true)
	Furniture.coat(hi, Furniture.at(0.44, -iz, PI, 1.66), Color(0.80, 0.60, 0.13), 0.98, Color(0.74, 0.55, 0.11))
	Furniture.boots(k, Furniture.at(0.45, -iz + 0.14, PI, f), Color(0.10, 0.11, 0.10))
	Furniture.coat(hi, Furniture.at(-ix, -0.92, -PI * 0.5, 1.62), Color(0.13, 0.16, 0.22), 0.82)
	# Overhead: two ties across, onions and herbs on them.
	for x: float in [-0.62, 0.72]:
		hi.bevelled("beam", Vector3(0.11, 0.14, iz * 2.0), Vector3(x, 2.17, 0.0), Color(0.32, 0.24, 0.17), Basis.IDENTITY, 0.014)
	Furniture.onions(hi, Vector3(0.72, 2.1, -1.02), 11)
	Furniture.herbs(hi, Vector3(-0.62, 2.1, 1.0), Color(0.42, 0.45, 0.28))
	Furniture.herbs(hi, Vector3(-0.62, 2.1, 0.78), Color(0.46, 0.38, 0.48))
	_flame_mat = Look.glow_mat(Color(1.0, 0.8, 0.5), 1.5)
	var mats := {"coals": Look.glow_mat(Color(1.0, 0.36, 0.10), 3.2), "lamp": _flame_mat, "dial": Look.glow_mat(Color(1.0, 0.72, 0.35), 0.8), "pane": _pane_mat}
	_things = Node3D.new()
	_things.name = "Inside"
	add_child(_things)
	k.finish(_things, mats)
	_above = Node3D.new()
	_above.name = "InsideAbove"
	interior.upper.add_child(_above)
	hi.finish(_above, mats)
	# The slates boarded in from below, on their rafters: these go with the slopes when they slip.
	for slab in _slabs:
		var deep: float = (slab.mesh as BoxMesh).size.z if slab.mesh is BoxMesh else 2.2
		var r := MeshKit.new()
		for i in 14:
			r.bevelled("beam", Vector3(ix * 2.0, 0.016, deep * 0.82 / 14.0 - 0.003), Vector3(0.0, -0.085, -deep * 0.41 + deep * 0.82 * (float(i) + 0.5) / 14.0), Color(0.50, 0.41, 0.31).darkened(0.16 * fposmod(float(i) * 0.37, 1.0)), Basis.IDENTITY, 0.003)
		for i in 6:
			r.bevelled("beam", Vector3(0.07, 0.09, deep * 0.82), Vector3(-ix + 0.3 + (ix * 2.0 - 0.6) * float(i) / 5.0, -0.135, 0.0), Color(0.34, 0.26, 0.18), Basis.IDENTITY, 0.01)
		r.finish(slab)
		interior.hold(slab)
	interior.hold(_things)
	interior.hold(_above)
	_fire_light = OmniLight3D.new()
	_fire_light.light_color = Color(1.0, 0.55, 0.25)
	_fire_light.omni_range = 3.2
	_fire_light.light_energy = 0.8
	_fire_light.position = Vector3(ix - 0.85, 0.5, 0.2)
	add_child(_fire_light)
	interior.lit_by(_fire_light, 1)
	_fire_light.add_to_group("flicker_lights")
	_room_light = OmniLight3D.new()
	_room_light.light_color = Color(1.0, 0.78, 0.5)
	_room_light.omni_range = 4.2
	_room_light.omni_attenuation = 1.7
	_room_light.light_energy = 0.0
	_room_light.position = Vector3(tx + 0.2, 1.28, tz - 0.1)
	add_child(_room_light)
	interior.lit_by(_room_light)
	_room_light.add_to_group("flicker_lights")
	# What daylight the panes let in.
	_day_light = OmniLight3D.new()
	_day_light.light_color = Color(0.78, 0.88, 1.0)
	_day_light.omni_range = 3.2
	_day_light.light_energy = 0.0
	_day_light.position = Vector3(0.75, 1.5, -iz + 0.75)
	add_child(_day_light)

func _on_phase_changed(p: int) -> void:
	_set_windows(p == Cycle.Phase.DUSK or p == Cycle.Phase.NIGHT)
	_set_panes(p)

# The sky in the panes, and the light that comes in at them.
func _set_panes(p: int) -> void:
	var sky: Array = PANES[p]
	_pane_mat.albedo_color = (sky[0] as Color).darkened(0.5)
	_pane_mat.emission = sky[0]
	_pane_mat.emission_energy_multiplier = sky[1]
	Look.shine(_day_light, float([0.55, 0.2, 0.0, 0.35][p]))
	_flame_mat.albedo_color = Color(0.75, 0.72, 0.64) if p == Cycle.Phase.DAY else Color(1.0, 0.8, 0.5)
	_flame_mat.emission_energy_multiplier = float([0.12, 1.8, 2.6, 1.2][p])

func _set_windows(lit: bool) -> void:
	_lit = lit
	_window_mat.albedo_color = WINDOW_LIT if lit else WINDOW_DARK
	_window_mat.emission = WINDOW_LIT
	_window_mat.emission_energy_multiplier = WINDOW_GLOW if lit else 0.0
	Look.shine(_lamp, LAMP_ENERGY if lit else 0.0)
	if _room_light:
		Look.shine(_room_light, 0.8 if lit else 0.0)

func _start_smoke() -> void:
	_smoke_fx = FX.chimney_smoke(get_parent(), to_global(_chimney_top))
	if _smoke_fx:
		interior.takes(_smoke_fx)
		# A warm plume carries: little drag, so it climbs a few metres before it thins.
		var pm := _smoke_fx.process_material as ParticleProcessMaterial
		pm.damping_min = 0.05
		pm.damping_max = 0.25
		pm.initial_velocity_min = 0.4
		pm.initial_velocity_max = 0.7
		# Big soft puffs, overlapping into one plume rather than a string of beads.
		pm.scale_min = 0.9
		pm.scale_max = 1.7
		_smoke_fx.amount = 48
		_smoke_fx.lifetime = 5.0

# The fire inside and its smoke: the windows' glow and the light they throw flicker like
# an open fire with an oil lamp; the smoke thickens once the fire's built up at night and
# goes where the wind takes it: a lazy plume on a still night, torn flat in a gale.
func _process(delta: float) -> void:
	_fire_t += delta
	if _lit and _window_mat:
		var f := 0.82 + 0.1 * sin(_fire_t * 7.3) * sin(_fire_t * 2.9 + 1.0) + 0.06 * sin(_fire_t * 17.0) + randf_range(-0.05, 0.05)
		_flicker = lerpf(_flicker, f, minf(1.0, delta * 14.0))
		_window_mat.emission_energy_multiplier = WINDOW_GLOW * _flicker
		_window_mat.emission = WINDOW_LIT.lerp(Color(1.0, 0.55, 0.22), 0.5 - 0.5 * sin(_fire_t * 3.1))
		_lamp.light_energy = LAMP_ENERGY * _flicker
	if _fire_light:
		_fire_light.light_energy = (0.9 if not is_destroyed() else 0.0) * (0.85 + 0.15 * sin(_fire_t * 9.0) * sin(_fire_t * 3.7))
	if _smoke_fx == null or not is_instance_valid(_smoke_fx):
		return
	var pm := _smoke_fx.process_material as ParticleProcessMaterial
	var w := Weather.wind_now
	var strength := w.length()
	# Drift with the wind (as a steady push), rising less the harder it blows.
	pm.gravity = Vector3(w.x * 0.45, lerpf(0.45, 0.05, clampf(strength / 5.0, 0.0, 1.0)), w.z * 0.45)
	pm.direction = (Vector3(0.0, 1.0, 0.0) + w * 0.12).normalized()
	_smoke_fx.amount_ratio = 1.0 if _lit else 0.4
	_smoke_fx.speed_scale = 1.0 + clampf(strength / 6.0, 0.0, 0.4)

func _refresh() -> void:
	if _wall_mat:
		_wall_mat.albedo_color = Color(0.38, 0.35, 0.32).lerp(HARL, health_ratio())
	# The roof sags and slips as the cottage is battered.
	var hurt := 1.0 - health_ratio()
	for i in _slabs.size():
		_slabs[i].rotation.z = hurt * (0.22 if i == 0 else -0.14)
		_slabs[i].position.y = (WALL_H + 0.2 + _ridge_y) * 0.5 - hurt * 0.35

func smoke_point() -> Vector3:
	return Vector3(-0.6, _ridge_y, 0.2)

## By the cottage door the fire inside warms a keeper (while the cottage stands).
const HEAT := 2.0
const HEAT_RADIUS := 4.5

func heat_at(p: Vector3) -> float:
	if is_destroyed() or Geo.flat_dist(p, global_position) > HEAT_RADIUS or absf(p.y - global_position.y) > 1.5:
		return 0.0
	return HEAT

func display_name() -> String:
	return "cottage"

func surface_distance(p: Vector3) -> float:
	var local := to_local(p)
	var dx := maxf(0.0, absf(local.x) - WIDTH * 0.5)
	var dz := maxf(0.0, absf(local.z) - DEPTH * 0.5)
	return Vector2(dx, dz).length()

# ---- inside: the keepers' menu ----

# Badly damaged and the means to mend it: the hammer comes first. Otherwise, go in.
func _wants_repair() -> bool:
	return is_destroyed() or (is_damaged() and Stock.can_afford(repair_cost()))

func interact_prompt() -> String:
	if _wants_repair():
		return super.interact_prompt()
	return "[E] The cottage: eat, flares, dirty fuel, upgrades"

func work_kind() -> String:
	return super.work_kind() if _wants_repair() else ""

func interact(player: Node) -> bool:
	if _wants_repair():
		return super.interact(player)
	if not (player is Player):
		return false
	ChoiceMenu.open(player, "The cottage", menu_rows.bind(player))
	return true

## The menu's rows for this keeper (see ChoiceMenu).
func menu_rows(p: Player) -> Array:
	var rows := []
	var cap: int = Upgrades.pick("garden", Upgrades.MAXHP_CAP)
	var bonus: int = Run.max_hp_bonus[p.idx]
	var gain := mini(MEAL_MAX_HP, cap - bonus)
	var meal := "Eat a meal (1 food): fed, and full health"
	if gain > 0:
		meal += ", +%d max health" % gain
	rows.append({"text": meal, "enabled": Stock.can_afford(MEAL) and (p.hp < p.max_hp or gain > 0 or p.hunger < 90.0), "do": eat.bind(p)})
	if Stock.get_amount("eggs") > 0:
		rows.append({"text": "Boil gull eggs (%s): a meal into the store   %d eggs" % [Stock.cost_str(EGGS_MEAL), Stock.get_amount("eggs")],
			"enabled": Stock.can_afford(EGGS_MEAL), "do": boil_eggs})
	rows.append({"text": "Boil a kelp broth (%s): a thin meal into the store   %d kelp" % [Stock.cost_str(BROTH), Stock.get_amount("seaweed")],
		"enabled": Stock.can_afford(BROTH), "do": kelp_broth})
	rows.append({"text": "Load a flare (%s)   %d / %d" % [Stock.cost_str(FLARE_COST), p.flares(), Player.FLARES_MAX],
		"enabled": p.flares() < Player.FLARES_MAX and Stock.can_afford(FLARE_COST), "do": load_flare.bind(p)})
	rows.append({"text": "Mix dirty fuel (1 oil, 1 driftwood: %d cans)" % MIX_YIELD, "enabled": Stock.can_afford(MIX_COST), "do": mix_fuel})
	for path in Upgrades.PATHS:
		var cost := Upgrades.next_cost(path)
		if cost.is_empty():
			rows.append({"text": "%s: fully upgraded" % Upgrades.TITLES[path], "enabled": false, "do": func() -> void: pass})
		else:
			rows.append({"text": "Upgrade %s to %d (%s): %s" % [Upgrades.TITLES[path], Upgrades.level(path) + 1, Stock.cost_str(cost), Upgrades.next_blurb(path)],
				"enabled": Stock.can_afford(cost), "do": Upgrades.buy.bind(path, get_tree())})
	return rows

func eat(p: Player) -> void:
	if not Stock.spend(MEAL):
		return
	var cap: int = Upgrades.pick("garden", Upgrades.MAXHP_CAP)
	Run.max_hp_bonus[p.idx] = mini(cap, int(Run.max_hp_bonus[p.idx]) + MEAL_MAX_HP)
	p.max_hp = Player.BASE_HP + int(Run.max_hp_bonus[p.idx])
	p.hp = p.max_hp
	p.eat_meal()
	Audio.sfx("gather", global_position, 0.0, 0.0)
	Events.message.emit("A hot meal: %s is at full strength  (%d)" % [p.keeper_name(), p.max_hp])

func boil_eggs() -> void:
	if Stock.spend(EGGS_MEAL):
		Stock.add("food", 1)
		Audio.sfx("refuel", global_position, -8.0, 0.1)
		Events.message.emit("Gull eggs on to boil: +1 food in the store.")

func kelp_broth() -> void:
	if Stock.spend(BROTH):
		Stock.add("food", 1)
		Audio.sfx("refuel", global_position, -8.0, 0.1)
		Events.message.emit("Kelp broth on the stove: +1 food in the store.")

func load_flare(p: Player) -> void:
	if p.flares() < Player.FLARES_MAX and Stock.spend(FLARE_COST):
		Run.flares[p.idx] = p.flares() + 1
		Audio.sfx("repair", global_position, -6.0, 0.1)

func mix_fuel() -> void:
	if Stock.spend(MIX_COST):
		Stock.add("dirty_fuel", MIX_YIELD)
		Audio.sfx("refuel", global_position, -2.0, 0.1)
		Events.message.emit("+%d dirty fuel: pour it in at the lighthouse [F]" % MIX_YIELD)

## Its lit windows and fire hold the fog off the doorstep (FogBank).
func fog_hole() -> Vector3:
	return Vector3(global_position.x, global_position.z, 0.0 if is_destroyed() else 6.0)
