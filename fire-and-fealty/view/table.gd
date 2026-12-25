class_name Table
extends Node3D
## Everything standing on the war-table. It draws a Battle and answers questions about where
## things are; it decides nothing. `sync()` makes it match the rules exactly, and Playback moves
## it from one state to the next.

signal laid(fraction: float)

enum Roofs { AUTO, OFF, ON }

const LIFT := 3.4
const RED_INK := Color(0.93, 0.24, 0.17)
const BLUE_INK := Color(0.36, 0.55, 1.0)
const GOLD := Color(1.0, 0.8, 0.32)

var battle: Battle
var builder: BoardBuilder
var figures := {}                      # unit id -> LeadFigure
var effects := Effects.new()
var focus := Vector3.ZERO              # where the camera is looking: its fires light the scene
var roofs_mode := Roofs.AUTO
var open_buildings := {}               # building index -> true while something wants to see in

var _blocks := {}                      # block -> MeshInstance3D
var _water: MeshInstance3D
var _woods: Array[MultiMeshInstance3D] = []
var _ghost_trees := {}                 # hex -> MeshInstance3D
var _roofs: Array[MeshInstance3D] = []
var _roof_lift := PackedFloat32Array()
var _fallen := {}                      # key -> MeshInstance3D
var _ladders := {}                     # edge id -> Node3D
var _marks := MeshInstance3D.new()
var _aims := MeshInstance3D.new()
var _bounds := MeshInstance3D.new()
var _scenery: Node3D
var _room: Node3D
var _building_up := 0


func _init() -> void:
	add_child(effects)
	for m: MeshInstance3D in [_bounds, _marks, _aims]:
		var paint := ShaderMaterial.new()
		paint.shader = load("res://shaders/overlay.gdshader")
		m.material_override = paint
		add_child(m)
	_aims.material_override.set_shader_parameter("pulse", 0.45)


func size() -> Vector2:
	return Vector2((battle.board.cols - 1) * 1.5, battle.board.rows * Board.SQ3)


func at(h: int) -> Vector3:
	return BoardBuilder.flat(battle.board.centre(h), BoardBuilder.stand(battle, h))


# ---------------------------------------------------------------- laying the table

## Builds the board a block at a time over several frames, so a browser never seems to hang.
func lay(b: Battle) -> void:
	_building_up += 1
	var job := _building_up
	battle = b
	builder = BoardBuilder.new(b)
	effects.clear()
	open_buildings.clear()
	mark([])
	aim([])
	if _scenery:
		_scenery.queue_free()
	_scenery = Node3D.new()
	add_child(_scenery)
	_blocks.clear()
	_woods.clear()
	_ghost_trees.clear()
	_roofs.clear()
	_fallen.clear()
	_ladders.clear()
	for f: LeadFigure in figures.values():
		f.queue_free()
	figures.clear()
	if not _room:
		_room = Room.build(size())
		add_child(_room)
	var blocks := builder.blocks()
	var steps := float(blocks.size() + b.board.buildings.size() + b.units.size())
	var done := 0.0
	var clock := Time.get_ticks_msec()
	for at_block: Vector2i in blocks:
		_blocks[at_block] = _stand(builder.ground_mesh(blocks[at_block]), BoardBuilder.material())
		done += 1
		if Time.get_ticks_msec() - clock > 14:
			laid.emit(done / steps)
			await get_tree().process_frame
			if job != _building_up:
				return
			clock = Time.get_ticks_msec()
	_water = _stand(builder.water_mesh(), BoardBuilder.water_material())
	for i in b.board.buildings.size():
		_roofs.append(_stand(builder.roof_mesh(i), BoardBuilder.material()))
		done += 1
	_roof_lift.resize(_roofs.size())
	_roof_lift.fill(0.0)
	for i in 6:
		var mm := MultiMeshInstance3D.new()
		mm.multimesh = MultiMesh.new()
		mm.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		mm.multimesh.mesh = BoardBuilder.tree_mesh(i)
		mm.material_override = BoardBuilder.material()
		_woods.append(mm)
		_scenery.add_child(mm)
	for u in b.units:
		var f := LeadFigure.new()
		f.dress(u)
		figures[u.id] = f
		_scenery.add_child(f)
		f.position = at(u.hex)
		f.rotation.y = _facing(u)
		done += 1
		if Time.get_ticks_msec() - clock > 14:
			laid.emit(done / steps)
			await get_tree().process_frame
			if job != _building_up:
				return
			clock = Time.get_ticks_msec()
	sync()
	Miniature.expect(b.units)
	laid.emit(1.0)


func _stand(m: ArrayMesh, paint: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = paint
	_scenery.add_child(mi)
	return mi


## Towards the middle of the enemy's line.
func _facing(u: Unit) -> float:
	var sum := Vector2.ZERO
	var n := 0
	for e in battle.units:
		if e.side != u.side and e.hex >= 0:
			sum += battle.board.centre(e.hex)
			n += 1
	var d := sum / maxi(n, 1) - battle.board.centre(u.hex)
	return atan2(d.x, d.y)


# ---------------------------------------------------------------- matching the rules

## Put everything exactly where the rules say it is.
func sync() -> void:
	for u in battle.units:
		var f: LeadFigure = figures[u.id]
		f.visible = u.alive
		if u.alive:
			f.busy = false
			f.dress(u)
			f.position = at(u.hex)
	effects.dizzy.assign(battle.units.filter(func(u: Unit) -> bool: return u.alive and u.stunned).map(func(u: Unit) -> LeadFigure: return figures[u.id]))
	var alight := {}
	for x in battle.fires:
		alight[x.hex] = _flames(x.hex)
	effects.fires = alight
	_plant_trees()
	_lay_fallen()
	_raise_ladders()
	_draw_bounds()


func _flames(h: int) -> Array[Vector3]:
	var c := at(h)
	var lift := BoardBuilder.ROOM_WALL + 0.45 if battle.ground[h] == Board.I else (0.35 if battle.ground[h] == Board.T else 0.0)
	var out: Array[Vector3] = [c + Vector3(-0.42, lift, 0.1), c + Vector3(0.4, lift, 0.28), c + Vector3(0.08, lift + 0.12, -0.36)]
	return out


func set_alight(h: int) -> void:
	effects.fires[h] = _flames(h)


func burn_out(h: int) -> void:
	effects.fires.erase(h)
	recarve([h])
	_plant_trees()
	if battle.board.building_of.has(h):
		var i: int = battle.board.building_of[h]
		_roofs[i].mesh = builder.roof_mesh(i)


## Rebuild the blocks of board that these hexes and their neighbours are part of.
func recarve(hexes: Array) -> void:
	var stale := {}
	for h: int in hexes:
		stale[builder.block_of(h)] = true
		for k in 6:
			var n := battle.board.nb[h * 6 + k]
			if n >= 0 and battle.board.grid[n] != Board.X:
				stale[builder.block_of(n)] = true
	var blocks := builder.blocks()
	for b: Vector2i in stale:
		_blocks[b].mesh = builder.ground_mesh(blocks[b])


func _plant_trees() -> void:
	var rows: Array[Array] = [[], [], [], [], [], []]
	var ghosts := {}
	for h in battle.board.hexes:
		if battle.ground[h] != Board.T:
			continue
		var t := Transform3D(Basis(Vector3.UP, int(BoardBuilder.rnd(h) * 6) * PI / 3), at(h))
		var kind := int(BoardBuilder.rnd(h + 77) * 6)
		if battle.occupant[h] >= 0:
			ghosts[h] = true
			if not _ghost_trees.has(h):
				var g := _stand(BoardBuilder.tree_mesh(kind), BoardBuilder.ghost_material())
				g.transform = t
				_ghost_trees[h] = g
		else:
			rows[kind].append(t)
	for h: int in _ghost_trees.keys():
		if not ghosts.has(h):
			_ghost_trees[h].queue_free()
			_ghost_trees.erase(h)
	for i in 6:
		var mm := _woods[i].multimesh
		mm.instance_count = rows[i].size()
		for j in rows[i].size():
			mm.set_instance_transform(j, rows[i][j])


# ---------------------------------------------------------------- the fallen

func _lay_fallen() -> void:
	var count := {}
	var wanted := {}
	for i in battle.dead.size():
		var d: Dictionary = battle.dead[i]
		if d.get("alive", false):
			continue            # a loose horse is taken off the table
		var n: int = count.get(d.hex, 0)
		count[d.hex] = n + 1
		wanted[i] = true
		if not _fallen.has(i):
			_fallen[i] = _cast_fallen(d)
		_fallen[i].transform = _resting(d, n)
	for i: int in _fallen.keys():
		if not wanted.has(i):
			_fallen[i].queue_free()
			_fallen.erase(i)


func _cast_fallen(d: Dictionary) -> MeshInstance3D:
	var what: String = "horse" if d.get("horse", false) else ("dog" if d.get("dog", false) else d.get("type", "peasant"))
	var m := Miniature.new()
	var hurt: bool = what != "horse" and battle.units.any(func(u: Unit) -> bool: return u.id == d.get("id", -1) and u.wounded)
	m.cast(what, d.get("name", ""), d.side, false, false, hurt)
	m.set_tint(Color(0.74, 0.7, 0.7))
	_scenery.add_child(m)
	return m


## Lying on its side near the rim of its hex, out of the way of whoever stands there next.
func _resting(d: Dictionary, n: int) -> Transform3D:
	var a := n * 2.4 + BoardBuilder.rnd(d.hex) * TAU
	var out := Vector3(cos(a), 0, sin(a))
	var c := at(d.hex)
	if d.get("wreck", false):
		return Transform3D(Basis(out.cross(Vector3.UP), 0.35) * Basis(Vector3.UP, a), c + Vector3(0, -0.1, 0))
	var along := out.cross(Vector3.UP).rotated(Vector3.UP, 0.4)
	var s := 0.62 if d.get("horse", false) else 0.82
	var y := (along + Vector3(0, -0.2, 0)).normalized()
	var x := out
	var b := Basis(x, y, x.cross(y).normalized())
	return Transform3D(b.scaled(Vector3.ONE * s), c + out * 0.42 - along * 0.6 + Vector3(0, 0.44 * s, 0))


## Called while a death is being shown: the toppled figure slides to its resting place.
func fall(match_id: int, horse_of: String, from: Transform3D, secs: float) -> void:
	var count := {}
	for i in battle.dead.size():
		var d: Dictionary = battle.dead[i]
		if d.get("alive", false):
			continue
		var n: int = count.get(d.hex, 0)
		count[d.hex] = n + 1
		if _fallen.has(i):
			continue
		if d.get("id", -1) == match_id or (horse_of != "" and d.get("horse", false) and d.name == horse_of):
			var m := _cast_fallen(d)
			_fallen[i] = m
			m.transform = from
			create_tween().tween_property(m, "transform", _resting(d, n), secs).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
			return


# ---------------------------------------------------------------- ladders

func _raise_ladders() -> void:
	var wanted := {}
	for l in battle.ladders:
		wanted[l.edge] = true
		if not _ladders.has(l.edge):
			_ladders[l.edge] = _lean_ladder(l.hex, l.k)
	for e: int in _ladders.keys():
		if not wanted.has(e):
			_ladders[e].queue_free()
			_ladders.erase(e)


func _lean_ladder(h: int, k: int) -> Node3D:
	var kit := MeshKit.new()
	var tall := BoardBuilder.RAMPART + 0.55
	for s: float in [-1.0, 1.0]:
		kit.tube(Vector3(s * 0.17, 0, 0), Vector3(s * 0.17, tall, 0), 0.04, 0.035, 4, Color(1.3, 1.15, 0.9), BoardBuilder.PLANKS)
	for i in 8:
		var y := 0.15 + i * tall / 8.5
		kit.tube(Vector3(-0.17, y, 0), Vector3(0.17, y, 0), 0.026, 0.026, 4, Color(1.1, 0.95, 0.75), BoardBuilder.PLANKS, 0.9, false)
	var out := Node3D.new()
	var m := MeshInstance3D.new()
	m.mesh = kit.mesh()
	m.material_override = BoardBuilder.material()
	out.add_child(m)
	_scenery.add_child(out)
	var foot := battle.board.centre(h)
	var dir := (battle.board.centre(battle.board.nb[h * 6 + k]) - foot).normalized()
	out.position = BoardBuilder.flat(foot + dir * 0.42)
	out.rotation.y = atan2(dir.x, dir.y)
	m.rotation.x = 0.26
	return out


func raise_ladder(h: int, k: int, secs: float) -> void:
	var e := battle.board.edge_id(h, k)
	if _ladders.has(e):
		return
	var l := _lean_ladder(h, k)
	_ladders[e] = l
	var m: Node3D = l.get_child(0)
	m.rotation.x = -1.4
	await create_tween().tween_property(m, "rotation:x", 0.26, secs).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD).finished


func drop_ladder(h: int, k: int, secs: float) -> void:
	var e := battle.board.edge_id(h, k)
	if not _ladders.has(e):
		return
	var l: Node3D = _ladders[e]
	_ladders.erase(e)
	await create_tween().tween_property(l.get_child(0), "rotation:x", -1.55, secs).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD).finished
	l.queue_free()


# ---------------------------------------------------------------- roofs

func building_at(h: int) -> int:
	return battle.board.building_of.get(h, -1) if battle else -1


func _tend_roofs(delta: float) -> void:
	if not battle or _roofs.size() != battle.board.buildings.size():
		return
	effects.chimneys.clear()
	for i in _roofs.size():
		var used := false
		for h: int in battle.board.buildings[i].hexes:
			used = used or battle.occupant[h] >= 0
		# A roof comes off when somebody goes in, as it would on any table.
		var off := roofs_mode == Roofs.OFF or open_buildings.has(i) or (roofs_mode == Roofs.AUTO and used)
		_roof_lift[i] = move_toward(_roof_lift[i], 1.0 if off else 0.0, delta * 3.2)
		var r := _roofs[i]
		r.visible = _roof_lift[i] < 1.0
		r.position.y = ease(_roof_lift[i], 1.8) * LIFT
		r.material_override = BoardBuilder.ghost_material() if _roof_lift[i] > 0.4 else BoardBuilder.material()
		var kind: Dictionary = battle.board.buildings[i].kind
		if kind.has("chimney") and not off and builder.standing(i):
			effects.chimneys.append(at(battle.board.hex(kind.chimney[0], kind.chimney[1])) + Vector3(0.3, 2.6, 0.1))


# ---------------------------------------------------------------- markers

## Hexes to shade: [{hex, fill, rim, grow}]
func mark(list: Array) -> void:
	_marks.mesh = _hexes(list, 0.0)


## The same, but these pulse: what the pointer is on, and what can be struck.
func aim(list: Array) -> void:
	_aims.mesh = _hexes(list, 0.02)


func _hexes(list: Array, lift: float) -> ArrayMesh:
	var v := PackedVector3Array()
	var c := PackedColorArray()
	for x: Dictionary in list:
		var p := at(x.hex) + Vector3(0, 0.055 + lift, 0)
		var r: float = x.get("grow", 0.88)
		for i in 6:
			var a := BoardBuilder.flat(Board.corner(i))
			var b := BoardBuilder.flat(Board.corner(i + 1))
			if x.has("fill"):
				v.append_array([p, p + a * r, p + b * r])
				c.append_array([Color(x.fill, x.fill.a * 0.4), x.fill, x.fill])
			if x.has("rim"):
				var w: float = x.get("width", 0.09)
				v.append_array([p + a * r, p + a * (r - w), p + b * r, p + b * r, p + a * (r - w), p + b * (r - w)])
				for j in 6:
					c.append(x.rim)
	return _coloured(v, c)


## Dots along the way a figure would go.
func path_dots(path: PackedInt32Array, col: Color) -> Array:
	var out := []
	for i in range(1, path.size() - 1):
		out.append({"hex": path[i], "fill": Color(col, 0.85), "grow": 0.22})
	return out


static func _coloured(v: PackedVector3Array, c: PackedColorArray) -> ArrayMesh:
	var m := ArrayMesh.new()
	if v.is_empty():
		return m
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_COLOR] = c
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


## A gold cord round what is being fought over, and a red one along the siege line.
func _draw_bounds() -> void:
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var want := {}
	for s: String in ["red", "blue"]:
		var g: Dictionary = battle.scenario[s].goal
		if g.has("hold"):
			for h: int in battle.board.regions[g.hold.region]:
				want[h] = true
		if g.has("exit"):
			for h in battle.board.hexes:
				if battle.board.col(h) >= g.exit.cols[0]:
					want[h] = true
	for h: int in want:
		for k in 6:
			if not want.has(battle.board.nb[h * 6 + k]):
				_cord(v, c, h, k, GOLD)
	if battle.held_back():
		var row: int = battle.scenario.holdLine.row
		for h in battle.board.hexes:
			if battle.board.row(h) == row:
				for k in 6:
					var n := battle.board.nb[h * 6 + k]
					if battle.board.grid[n] != Board.X and battle.board.row(n) < row:
						_cord(v, c, h, k, RED_INK)
	_bounds.mesh = _coloured(v, c)


func _cord(v: PackedVector3Array, c: PackedColorArray, h: int, k: int, col: Color) -> void:
	var p := at(h) + Vector3(0, 0.06, 0)
	var a := BoardBuilder.flat(Board.corner(k)) * 0.97
	var b := BoardBuilder.flat(Board.corner(k + 1)) * 0.97
	for t: float in [0.06, 0.56]:
		var s := a.lerp(b, t)
		var e := a.lerp(b, t + 0.36)
		v.append_array([p + s, p + s * 0.92, p + e, p + e, p + s * 0.92, p + e * 0.92])
		for i in 6:
			c.append(Color(col, 0.9))


# ---------------------------------------------------------------- picking

## What the pointer is on: {hex, figure}. Figures are tall, so they are tried first.
func pick(from: Vector3, dir: Vector3) -> Dictionary:
	var out := {"hex": -1, "figure": null}
	if not battle:
		return out
	var best := INF
	for u in battle.units:
		if not u.alive:
			continue
		var f: LeadFigure = figures[u.id]
		if not f.visible:
			continue
		var tall := 2.2 if u.mounted or u.engine else LeadFigure.HEIGHT
		var got := _hits(from, dir, f.position, 0.42, tall)
		if got < best:
			best = got
			out.figure = u
	# Ramparts first, since they stand above the ground.
	for y: float in [BoardBuilder.RAMPART, 0.0]:
		if dir.y >= -0.001:
			break
		var p := from + dir * ((y - from.y) / dir.y)
		var h := battle.board.at_point(Vector2(p.x, p.z))
		if h >= 0 and (battle.ground[h] == Board.P) == (y > 0):
			out.hex = h
			break
	return out


static func _hits(from: Vector3, dir: Vector3, base: Vector3, r: float, tall: float) -> float:
	var o := Vector2(from.x - base.x, from.z - base.z)
	var d := Vector2(dir.x, dir.z)
	var a := d.length_squared()
	if a < 1e-6:
		return INF
	var b := o.dot(d)
	var disc := b * b - a * (o.length_squared() - r * r)
	if disc < 0:
		return INF
	var t := (-b - sqrt(disc)) / a
	var y := from.y + dir.y * t - base.y
	if y > tall:
		# Came in over the top: does it drop in through the hat?
		t = (base.y + tall - from.y) / dir.y
		return t if (o + d * t).length() < r else INF
	return t if y >= -0.05 and t > 0 else INF


# ---------------------------------------------------------------- every frame

func _process(delta: float) -> void:
	Miniature.unpack_next()
	_tend_roofs(delta)
	# The four fires nearest to what we're looking at throw light on the models.
	var near: Array = effects.fires.keys()
	if near.size() > 4:
		near.sort_custom(func(a: int, b: int) -> bool: return at(a).distance_squared_to(focus) < at(b).distance_squared_to(focus))
	var clock := Time.get_ticks_msec() * 0.001
	var crackle := 0.0
	for i in 4:
		var v := Vector4.ZERO
		if i < near.size():
			var p := at(near[i])
			crackle += 0.45 / (1.0 + p.distance_squared_to(focus) / 120.0)
			v = Vector4(p.x, 1.5, p.z, 1.5 + 0.14 * sin(clock * 7.0 + i * 2.0) + 0.08 * sin(clock * 17.0 + i))
		RenderingServer.global_shader_parameter_set(["fire_a", "fire_b", "fire_c", "fire_d"][i], v)
	Sound.fires(crackle)
