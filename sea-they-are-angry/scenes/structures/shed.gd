class_name Shed
extends Structure
## The oil and tool store beside the cottage. Creatures that raid the homestead batter it.
## Inside, the workbench: the old keeper's double-barrelled shotgun on the wall and his
## box of cartridges, a weed burner to rig as a flamer, tins of rat poison, and what's
## needed to make a longbow and arrows from driftwood and fill petrol bombs with bio.

const FLAMER_COST := Balance.COST_FLAMER
const BOW_COST := Balance.COST_BOW
const ARROWS_COST := Balance.COST_ARROWS
const ARROWS_MADE := Balance.ARROWS_MADE
const BOMBS_COST := Balance.COST_BOMBS
const BOMBS_MADE := Balance.BOMBS_MADE

const WIDTH := 3.2
const DEPTH := 2.6
const WALL_H := 2.3
const WALL_T := 0.2
const DOOR_X := 0.25
const DOOR_W := 0.95
const STONE := Color(0.44, 0.43, 0.40)

var _wall_mat: StandardMaterial3D
var _roof: Node3D
var _low_wall: MeshInstance3D
var _door: Node3D
## The room inside (Interior), and what's in it that comes and goes.
var interior: Interior
var _gun: Node3D
var _burner: Node3D
var _look_t := 0.0

func _init() -> void:
	id = "shed"
	max_hp = 120

func _build() -> void:
	# A rubble-built store with a slate roof and a boarded door, standing open.
	interior = Interior.new()
	add_child(interior)
	var up := interior.upper
	_wall_mat = MeshKit.own("stone")
	# (The plain walls give the room its size and its collision; what's seen is drawn below.)
	for w in interior.walls(self, self, WIDTH, DEPTH, WALL_H, 0.0, WALL_T, _wall_mat, DOOR_X, DOOR_W, 1.7):
		w.free()
	_stonework(up)
	_roof = Node3D.new()
	_roof.position = Vector3(0.0, WALL_H + 0.3, 0.0)
	_roof.rotation.x = deg_to_rad(-12.0)
	up.add_child(_roof)
	_slates()
	_door = Node3D.new()
	_door.position = Vector3(DOOR_X + DOOR_W * 0.5 - 0.05, 0.8, -DEPTH * 0.5 + WALL_T + 0.4)
	_door.rotation.y = deg_to_rad(80.0)
	up.add_child(_door)
	var d := MeshKit.new()
	var dw := DOOR_W - 0.05
	for k in 5:
		d.bevelled("beam", Vector3(dw / 5.0 - 0.008, 1.6 - 0.02 * float(k % 2), 0.035), Vector3(-dw * 0.5 + dw / 5.0 * (float(k) + 0.5), 0.0, 0.0), Color(0.24, 0.31, 0.29).darkened(0.08 * float((k * 3) % 3)), Basis.IDENTITY, 0.006)
	for y: float in [-0.55, 0.55]:
		d.bevelled("beam", Vector3(dw - 0.06, 0.12, 0.03), Vector3(0.0, y, 0.03), Color(0.2, 0.26, 0.24), Basis.IDENTITY, 0.006)
		d.box("iron", Vector3(0.5, 0.045, 0.01), Vector3(0.17, y, -0.022), Color(0.13, 0.1, 0.09))
	d.timber("beam", Vector3(-0.36, -0.5, 0.03), Vector3(0.36, 0.5, 0.03), 0.1, 0.025, Color(0.2, 0.26, 0.24), Vector3.BACK)
	d.torus("iron", 0.045, 0.009, Vector3(-0.36, 0.0, -0.035), Color(0.13, 0.1, 0.09), Basis(Vector3.RIGHT, PI * 0.5), 8, 4)
	d.finish(_door)
	var out := MeshKit.new()
	# Outside: the oil drum by the door, nets and floats on pegs, a coil, a pair of oars.
	_oil_drum(out, Vector3(-1.2, 0.0, -DEPTH * 0.5 - 0.4))
	var wx := WIDTH * 0.5
	out.timber("beam", Vector3(wx + 0.03, 1.72, -0.85), Vector3(wx + 0.03, 1.72, 0.75), 0.09, 0.03, Color(0.4, 0.33, 0.25), Vector3.RIGHT)
	for k in 4:
		out.rod("beam", Vector3(wx, 1.7, -0.75 + 0.45 * float(k)), Vector3(wx + 0.16, 1.75, -0.75 + 0.45 * float(k)), 0.016, Color(0.45, 0.37, 0.28), 6)
	for k in 5:
		var hz := -0.76 + 0.02 * float(k)
		out.hang("rope", Vector3(wx + 0.06 + 0.02 * float(k), 1.72, hz), Vector3(wx + 0.06 + 0.02 * float(k), 1.72, hz + 0.45), 0.5 + 0.05 * float(k), 0.016, Color(0.2, 0.29, 0.29).lightened(0.05 * float(k % 2)), 8, 4)
	for k in 4:
		out.torus("rope", 0.2 - 0.008 * float(k), 0.015, Vector3(wx + 0.07 + 0.02 * float(k), 1.52, 0.17), Props.CORD.darkened(0.06 * float(k % 2)), Basis(Vector3.BACK, PI * 0.5), 14, 5)
	for k in 3:
		var fc: Color = [Color(0.78, 0.33, 0.14), Color(0.82, 0.78, 0.66), Color(0.24, 0.38, 0.45)][k]
		var fp := Vector3(wx + 0.13, 1.42 - 0.16 * float(k), 0.6 + 0.05 * float(k % 2))
		out.ball("paint", Vector3(0.085, 0.095, 0.085), fp, fc, 10, 6)
		out.rod("rope", fp, Vector3(wx + 0.12, 1.75, 0.6), 0.007, Props.CORD, 4)
	for k in 2:
		var oz := -0.5 + 0.28 * float(k)
		out.rod("beam", Vector3(-wx - 0.42 - 0.06 * float(k), -0.02, oz), Vector3(-wx - 0.05, 1.95, oz + 0.12), 0.026, Color(0.55, 0.46, 0.34), 7)
		out.timber("beam", Vector3(-wx - 0.44 - 0.06 * float(k), -0.05, oz), Vector3(-wx - 0.33 - 0.05 * float(k), 0.55, oz + 0.035), 0.15, 0.022, Color(0.5, 0.56, 0.55), Vector3.RIGHT)
	out.finish(self)
	_furnish()

# The walls, in the two bands Interior cuts them in: rubble with dressed corners, a margin
# round the door and a shuttered window, and the wallhead built up to meet the roof.
func _stonework(up: Node3D) -> void:
	var low := MeshKit.new()
	var high := MeshKit.new()
	var hx := WIDTH * 0.5
	var hz := DEPTH * 0.5
	var dl := DOOR_X - DOOR_W * 0.5
	var dr := DOOR_X + DOOR_W * 0.5
	var runs := [
		[0.0, hz - WALL_T * 0.5, WIDTH, WALL_T], [-hx + WALL_T * 0.5, 0.0, WALL_T, DEPTH], [hx - WALL_T * 0.5, 0.0, WALL_T, DEPTH],
		[(-hx + dl) * 0.5, -hz + WALL_T * 0.5, dl + hx, WALL_T], [(dr + hx) * 0.5, -hz + WALL_T * 0.5, hx - dr, WALL_T],
	]
	for r: Array in runs:
		low.box("stone", Vector3(r[2], Interior.LOW + 0.3, r[3]), Vector3(r[0], (Interior.LOW - 0.3) * 0.5, r[1]))
		high.box("stone", Vector3(r[2], WALL_H - Interior.LOW, r[3]), Vector3(r[0], (WALL_H + Interior.LOW) * 0.5, r[1]))
	high.box("stone", Vector3(DOOR_W, WALL_H - 1.7, WALL_T), Vector3(DOOR_X, (WALL_H + 1.7) * 0.5, -hz + WALL_T * 0.5))
	# Up to the roof's slope: the back wall higher, the sides raked.
	high.box("stone", Vector3(WIDTH, 0.26, WALL_T), Vector3(0.0, WALL_H + 0.12, hz - WALL_T * 0.5))
	for sx: float in [-1.0, 1.0]:
		var x0 := sx * hx
		var x1 := sx * (hx - WALL_T)
		var f := func(x: float) -> PackedVector3Array: return PackedVector3Array([Vector3(x, WALL_H - 0.02, -hz), Vector3(x, WALL_H - 0.02, hz), Vector3(x, WALL_H + 0.5, hz)])
		high.poly("stone", f.call(x0), Color.WHITE, Vector3(sx, 0.0, 0.0))
		high.poly("stone", f.call(x1), Color.WHITE, Vector3(-sx, 0.0, 0.0))
	var dressed := Color(0.47, 0.46, 0.43)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			for i in 9:
				var y := -0.08 + 0.27 * float(i)
				var k := low if y < Interior.LOW - 0.1 else high
				var long := 0.42 if i % 2 == 0 else 0.25
				var c := dressed.darkened(0.06 * float((i * 5 + int(sx)) % 3))
				k.bevelled("dressed", Vector3(long, 0.25, 0.62 - long + 0.05), Vector3(sx * (hx + 0.025 - long * 0.5), y, sz * (hz + 0.025 - (0.67 - long) * 0.5)), c, Basis.IDENTITY, 0.012)
	for sx: float in [-1.0, 1.0]:
		var x := DOOR_X + sx * (DOOR_W * 0.5 + 0.07)
		for i in 5:
			var y := 0.17 + 0.34 * float(i)
			(low if y < Interior.LOW - 0.1 else high).bevelled("dressed", Vector3(0.15, 0.32, WALL_T + 0.06), Vector3(x, y, -hz + WALL_T * 0.5), dressed.darkened(0.05 * float((i * 3) % 3)), Basis.IDENTITY, 0.012)
	high.bevelled("dressed", Vector3(DOOR_W + 0.44, 0.2, WALL_T + 0.08), Vector3(DOOR_X, 1.79, -hz + WALL_T * 0.5), dressed.lightened(0.05), Basis.IDENTITY, 0.015)
	low.bevelled("dressed", Vector3(DOOR_W + 0.3, 0.14, 0.42), Vector3(DOOR_X, 0.0, -hz - 0.1), dressed.darkened(0.12), Basis.IDENTITY, 0.02)
	# A small window at the back, its shutters to.
	for k in 2:
		high.bevelled("dressed", Vector3(0.12, 0.62, 0.1), Vector3(-0.36 + 0.72 * float(k), 1.4, hz + 0.03), dressed, Basis.IDENTITY, 0.01)
		high.bevelled("dressed", Vector3(0.96, 0.13, 0.12 + 0.08 * float(1 - k)), Vector3(0.0, 1.05 + 0.72 * float(k), hz + 0.035 + 0.03 * float(1 - k)), dressed.lightened(0.04), Basis.IDENTITY, 0.012)
		for j in 3:
			high.bevelled("beam", Vector3(0.095, 0.56, 0.03), Vector3(-0.25 + 0.1 * float(j) + 0.3 * float(k), 1.41, hz + 0.02), Color(0.24, 0.31, 0.29).darkened(0.07 * float(j % 2)), Basis.IDENTITY, 0.006)
	# A footing the walls stand on, let into the ground.
	for r: Array in runs:
		low.bevelled("dressed", Vector3(float(r[2]) + 0.14, 0.3, float(r[3]) + 0.14), Vector3(r[0], -0.1, r[1]), dressed.darkened(0.28), Basis.IDENTITY, 0.03)
	_low_wall = low.finish(self, {"stone": _wall_mat})["stone"]
	high.finish(up, {"stone": _wall_mat})

# The roof, in its own frame (it slips and tips as the shed's battered): slates in courses,
# each lapped over the one below, on rafters whose feet show under the eaves.
func _slates() -> void:
	var k := MeshKit.new()
	var w := WIDTH + 0.36
	var run := DEPTH + 0.46
	k.bevelled("beam", Vector3(w - 0.04, 0.05, run - 0.06), Vector3(0.0, -0.03, 0.0), Color(0.36, 0.29, 0.22), Basis.IDENTITY, 0.0, Vector3.RIGHT)
	var courses := 11
	for i in courses:
		var z0 := -run * 0.5 + run * float(i) / float(courses)
		var n := 13
		for j in n:
			var x0 := -w * 0.5 + w * (float(j) + (0.5 if i % 2 == 1 else 0.0)) / float(n)
			var sw := minf(w / float(n), w * 0.5 - x0)
			if sw < 0.03:
				continue
			var h := float((i * 7 + j * 13) % 5)
			if i % 2 == 1 and j == 0:
				k.bevelled("dressed", Vector3(w / float(n) * 0.5 - 0.006, 0.02, 0.36), Vector3(x0 - w / float(n) * 0.25, 0.022, z0 + 0.15), Color(0.20, 0.22, 0.26), Basis(Vector3.RIGHT, -0.05), 0.005)
			k.bevelled("dressed", Vector3(sw - 0.006, 0.02, 0.36), Vector3(x0 + sw * 0.5, 0.022 + 0.002 * h, z0 + 0.15 + 0.004 * (h - 2.0)), Color(0.26, 0.28, 0.32).lightened(0.035 * h).lerp(Color(0.3, 0.29, 0.2), 0.25 if h == 3.0 and i < 4 else 0.0), Basis(Vector3.RIGHT, -0.05) * Basis(Vector3.UP, 0.006 * (h - 2.0)), 0.005)
	# Head flashing, barge boards, rafter feet.
	k.bevelled("iron", Vector3(w, 0.025, 0.2), Vector3(0.0, 0.055, run * 0.5 - 0.05), Color(0.34, 0.35, 0.37), Basis(Vector3.RIGHT, 0.06), 0.006)
	for sx: float in [-1.0, 1.0]:
		k.bevelled("beam", Vector3(0.035, 0.14, run), Vector3(sx * (w * 0.5 + 0.005), -0.03, 0.0), Color(0.3, 0.36, 0.34), Basis.IDENTITY, 0.008)
	for j in 7:
		k.bevelled("beam", Vector3(0.07, 0.1, run - 0.04), Vector3(-WIDTH * 0.45 + WIDTH * 0.9 * float(j) / 6.0, -0.1, 0.0), Color(0.34, 0.28, 0.21), Basis.IDENTITY, 0.008)
	k.finish(_roof)

func _oil_drum(k: MeshKit, at: Vector3) -> void:
	var c := Color(0.2, 0.25, 0.25)
	k.cyl("iron", 0.27, 0.27, 0.8, at + Vector3(0.0, 0.4, 0.0), c, 16)
	for y: float in [0.02, 0.28, 0.53, 0.79]:
		k.torus("iron", 0.272, 0.014, at + Vector3(0.0, y, 0.0), c.darkened(0.2) if y > 0.1 and y < 0.7 else Color(0.36, 0.2, 0.12), Basis.IDENTITY, 16, 5)
	k.cyl("iron", 0.03, 0.03, 0.03, at + Vector3(0.14, 0.81, 0.05), Color(0.36, 0.2, 0.12), 8)
	k.box("rust", Vector3(0.18, 0.24, 0.005), at + Vector3(0.02, 0.42, -0.27), Color(0.8, 0.7, 0.62))

# The workbench along the back wall with a vice, the shotgun lying on it while it's in
# the shed, tins of rat poison and a sheaf of arrows; the weed burner in the corner;
# shelves of tins and a drum of oil.
func _furnish() -> void:
	var wood := Look.wood(Color(0.45, 0.33, 0.22))
	var iron := Look.flat_mat(Color(0.14, 0.14, 0.15), 0.45)
	var ix := WIDTH * 0.5 - WALL_T
	var iz := DEPTH * 0.5 - WALL_T
	var boards := Geo.box(self, Vector3(WIDTH - WALL_T * 2.0, 0.03, DEPTH - WALL_T * 2.0), Color.WHITE, Vector3(0.0, 0.015, 0.0))
	boards.material_override = Look.textured("planks", Color(0.42, 0.36, 0.3), 0.8)
	Geo.solid(self, Vector3(1.6, 0.9, 0.55), Vector3(-0.1, 0.45, iz - 0.28))
	var bench := Geo.box(self, Vector3(1.6, 0.07, 0.55), Color.WHITE, Vector3(-0.1, 0.85, iz - 0.28))
	bench.material_override = wood
	for lx in [-0.8, 0.6]:
		var leg := Geo.box(self, Vector3(0.08, 0.82, 0.45), Color.WHITE, Vector3(lx, 0.41, iz - 0.28))
		leg.material_override = wood
	var vice := Geo.box(self, Vector3(0.16, 0.14, 0.18), Color.WHITE, Vector3(0.55, 0.96, iz - 0.12))
	vice.material_override = iron
	# The shotgun on the bench: two barrels and a stock.
	_gun = Node3D.new()
	_gun.position = Vector3(-0.2, 0.91, iz - 0.3)
	_gun.rotation.y = 0.15
	add_child(_gun)
	var barrels := Geo.box(_gun, Vector3(0.75, 0.05, 0.08), Color.WHITE, Vector3(0.2, 0.0, 0.0))
	barrels.material_override = Look.flat_mat(Color(0.12, 0.12, 0.13), 0.3)
	var stock := Geo.box(_gun, Vector3(0.4, 0.07, 0.07), Color.WHITE, Vector3(-0.35, -0.01, 0.0))
	stock.material_override = Look.wood(Color(0.4, 0.22, 0.12))
	for i in 3:
		var tin := Geo.cyl(self, 0.07, 0.14, Color.WHITE, Vector3(-0.75 + float(i) * 0.16, 0.96, iz - 0.42))
		tin.material_override = Look.flat_mat(Color(0.75, 0.68, 0.2) if i != 1 else Color(0.5, 0.15, 0.12), 0.4)
	for i in 5:
		var arrow := Geo.box(self, Vector3(0.7, 0.015, 0.015), Color.WHITE, Vector3(0.1, 0.9, iz - 0.5 + float(i) * 0.02))
		arrow.material_override = wood
	# The weed burner in the corner by the door: a tank and its lance.
	_burner = Node3D.new()
	_burner.position = Vector3(ix - 0.25, 0.0, -iz + 0.3)
	add_child(_burner)
	var tank := Geo.cyl(_burner, 0.16, 0.6, Color.WHITE, Vector3(0.0, 0.3, 0.0))
	tank.material_override = Look.flat_mat(Color(0.55, 0.12, 0.1), 0.5)
	var lance := Geo.box(_burner, Vector3(0.04, 1.0, 0.04), Color.WHITE, Vector3(-0.12, 0.6, 0.1))
	lance.rotation.z = 0.25
	lance.material_override = iron
	# Shelves on the end wall, tins and a coil of rope on them; a drum of oil.
	for k in 2:
		var shelf := Geo.box(self, Vector3(0.3, 0.04, 1.1), Color.WHITE, Vector3(-ix + 0.15, 0.3 + float(k) * 0.32, 0.0))
		shelf.material_override = wood
		for i in 3:
			var t := Geo.cyl(self, 0.06, 0.12, Color.WHITE, Vector3(-ix + 0.15, 0.38 + float(k) * 0.32, -0.35 + float(i) * 0.3))
			t.material_override = Look.flat_mat([Color(0.3, 0.42, 0.55), Color(0.62, 0.6, 0.55), Color(0.45, 0.5, 0.3)][(i + k) % 3], 0.5)
	var drum := Geo.cyl(self, 0.24, 0.7, Color.WHITE, Vector3(ix - 0.3, 0.35, iz - 0.3))
	drum.material_override = Look.flat_mat(Color(0.22, 0.32, 0.22), 0.5)
	Bake.fold(self, [_gun, _burner, _low_wall])
	_show_kit()

# The shotgun on the bench while it's in the shed; the burner while it's here.
func _show_kit() -> void:
	if _gun:
		_gun.visible = Arsenal.holder("shotgun") < 0
	if _burner:
		_burner.visible = Arsenal.holder("flamer") < 0

func _process(delta: float) -> void:
	_look_t -= delta
	if _look_t <= 0.0:
		_look_t = 0.5
		_show_kit()

func _refresh() -> void:
	if _wall_mat == null:
		return
	var hurt := 1.0 - health_ratio()
	var lift := 1.2 * (0.6 + 0.4 * health_ratio())
	_wall_mat.albedo_color = Color(lift * 0.98, lift, lift * 1.0)
	_roof.rotation = Vector3(deg_to_rad(-12.0) - hurt * 0.2, 0.0, hurt * 0.25)
	_roof.position.y = WALL_H + 0.3 - hurt * 0.3
	# The door hangs off one hinge, then off both.
	_door.rotation.z = hurt * 0.6

# ---- the workbench ----

# Badly damaged and the means to mend it: the hammer first. Otherwise, the workbench.
func _wants_repair() -> bool:
	return is_destroyed() or (is_damaged() and Stock.can_afford(repair_cost()))

func interact_prompt() -> String:
	if _wants_repair():
		return super.interact_prompt()
	return "[E] The workbench: shotgun, flamer, longbow, petrol bombs"

func work_kind() -> String:
	return super.work_kind() if _wants_repair() else ""

func interact(player: Node) -> bool:
	if _wants_repair():
		return super.interact(player)
	if not (player is Player):
		return false
	ChoiceMenu.open(player, "The shed", menu_rows.bind(player))
	return true

func menu_rows(p: Player) -> Array:
	var rows := []
	var arms: Arsenal = p.arsenal
	var nobody := func() -> void: pass
	# The shotgun on its pegs.
	var gun_with := Arsenal.holder("shotgun")
	if gun_with == p.idx:
		rows.append({"text": "Hang the shotgun back on the wall", "do": arms.take_away.bind("shotgun")})
	elif gun_with >= 0 and _helper(gun_with) != null:
		rows.append({"text": "Take the shotgun back from %s" % Players.NAMES[gun_with % Players.NAMES.size()], "do": take_back.bind(gun_with, p)})
	elif gun_with >= 0:
		rows.append({"text": "The shotgun: %s has it" % Players.NAMES[gun_with % Players.NAMES.size()], "enabled": false, "do": nobody})
	else:
		rows.append({"text": "Take the double-barrelled shotgun off the wall (%d cartridges in the box)" % Stock.get_amount("shells"), "do": arms.give.bind("shotgun")})
	# The weed burner.
	var flamer_with := Arsenal.holder("flamer")
	if not Run.flamer_rigged:
		rows.append({"text": "Rig a flamer from the weed burner (%s): burns bio, nice and deadly" % Stock.cost_str(FLAMER_COST),
			"enabled": Stock.can_afford(FLAMER_COST), "do": rig_flamer.bind(p)})
	elif flamer_with == p.idx:
		if Run.flamer_fuel < Arsenal.TANK - 10.0:
			rows.append({"text": "Fill the flamer's tank (%s)   %d%%" % [Stock.cost_str(Arsenal.REFILL_COST), roundi(Run.flamer_fuel)],
				"enabled": Stock.can_afford(Arsenal.REFILL_COST), "do": fill_flamer})
		rows.append({"text": "Leave the flamer in the shed", "do": arms.take_away.bind("flamer")})
	elif flamer_with >= 0:
		rows.append({"text": "The flamer: %s has it" % Players.NAMES[flamer_with % Players.NAMES.size()], "enabled": false, "do": nobody})
	else:
		rows.append({"text": "Take the flamer (tank %d%%)" % roundi(Run.flamer_fuel), "do": arms.give.bind("flamer")})
	# A longbow of one's own, and arrows for everyone's.
	if not arms.carries("bow"):
		rows.append({"text": "Make a longbow (%s): driftwood stave, kelp-cord string" % Stock.cost_str(BOW_COST),
			"enabled": Stock.can_afford(BOW_COST), "do": make_bow.bind(p)})
	else:
		# One's own made: one for a helper keeper too, who'll shoot what comes near it.
		for k in Players.nodes:
			if is_instance_valid(k) and k.ai and k.arsenal != null and not k.arsenal.carries("bow"):
				rows.append({"text": "Make a longbow for %s (%s)" % [k.keeper_name(), Stock.cost_str(BOW_COST)],
					"enabled": Stock.can_afford(BOW_COST), "do": make_bow_for.bind(k)})
	rows.append({"text": "Whittle %d arrows (%s)   %d in store" % [ARROWS_MADE, Stock.cost_str(ARROWS_COST), Stock.get_amount("arrows")],
		"enabled": Stock.can_afford(ARROWS_COST), "do": make.bind(ARROWS_COST, "arrows", ARROWS_MADE)})
	rows.append({"text": "Fill %d petrol bombs (%s: bio in a bottle, a kelp rag)   %d in store" % [BOMBS_MADE, Stock.cost_str(BOMBS_COST), Stock.get_amount("bombs")],
		"enabled": Stock.can_afford(BOMBS_COST), "do": make.bind(BOMBS_COST, "bombs", BOMBS_MADE)})
	rows.append({"text": "Rat poison: %d tins (set it as bait at a trap cairn)" % Stock.get_amount("poison"), "enabled": false, "do": nobody})
	return rows

func rig_flamer(p: Player) -> void:
	if Run.flamer_rigged or not Stock.spend(FLAMER_COST):
		return
	Run.flamer_rigged = true
	Run.flamer_fuel = Arsenal.TANK * 0.5
	Audio.sfx("hammer", global_position, -2.0, 0.1)
	Events.message.emit("The weed burner's rigged as a flamer: hold attack to burn. It drinks bio.")
	p.arsenal.give("flamer")

func fill_flamer() -> void:
	if Stock.spend(Arsenal.REFILL_COST):
		Run.flamer_fuel = Arsenal.TANK
		Audio.sfx("refuel", global_position, -2.0, 0.1)

func make_bow(p: Player) -> void:
	if p.arsenal.carries("bow") or not Stock.spend(BOW_COST):
		return
	Audio.sfx("hammer", global_position, -4.0, 0.1)
	Events.message.emit("%s has a longbow: hold attack to draw, let go to loose." % p.keeper_name())
	p.arsenal.give("bow")

func make_bow_for(k: Player) -> void:
	if k.arsenal.carries("bow") or not Stock.spend(BOW_COST):
		return
	Audio.sfx("hammer", global_position, -4.0, 0.1)
	k.arsenal.give("bow")
	k.arsenal.select("hook")
	Events.message.emit("%s has a longbow now, and will shoot what comes near (arrows from the store)." % k.keeper_name())

## A helper keeper with the shotgun (or nothing): who has it, if they're the computer's.
func _helper(idx: int) -> Player:
	if idx < 0 or idx >= Players.nodes.size():
		return null
	var k = Players.nodes[idx]
	return k if is_instance_valid(k) and k is Player and k.ai else null

func take_back(from_idx: int, p: Player) -> void:
	var k := _helper(from_idx)
	if k == null:
		return
	k.arsenal.take_away("shotgun")
	p.arsenal.give("shotgun")

func make(cost: Dictionary, kind: String, n: int) -> void:
	if Stock.spend(cost):
		Stock.add(kind, n)
		Audio.sfx("hammer", global_position, -6.0, 0.1)

func smoke_point() -> Vector3:
	return Vector3(0.0, WALL_H + 0.2, 0.0)

func display_name() -> String:
	return "shed"

func surface_distance(p: Vector3) -> float:
	var local := to_local(p)
	var dx := maxf(0.0, absf(local.x) - WIDTH * 0.5)
	var dz := maxf(0.0, absf(local.z) - DEPTH * 0.5)
	return Vector2(dx, dz).length()
