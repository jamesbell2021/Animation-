class_name Playback
extends Node
## Acts out what the rules say has happened: dice first, then lead. The rules have already
## finished by the time this starts, so nothing here can change a result, and hurrying it
## (or skipping it) is always safe.

signal dice_wanted(roll: Dictionary, secs: float)
signal dice_done
signal acting(kind: String)
signal banner(text: String, side: String)

const ARROW := {"shortbow": 17.0, "crossbow": 26.0, "handgun": 60.0}

var table: Table
var rig: CameraRig
var tray: DiceTray
var hurry := false
var now := ""              # the kind of event being shown

var _arrow: ArrayMesh
var _stone: ArrayMesh


func secs(t: float) -> float:
	return t / maxf(0.2, Settings.read("pace")) / (6.0 if hurry else 1.0)


func pause(t: float) -> void:
	await get_tree().create_timer(maxf(0.01, secs(t))).timeout


func play(events: Array[Dictionary]) -> void:
	hurry = false
	for e in events:
		now = e.k
		acting.emit(e.k)
		await _act(e)
	now = ""
	table.sync()


func _figure(id: int) -> LeadFigure:
	return table.figures[id]


func _watch(points: Array) -> void:
	if not Settings.read("follow"):
		return
	var mid := Vector3.ZERO
	var hidden := false
	var span := 0.0
	for p: Vector3 in points:
		mid += p / points.size()
		span = maxf(span, p.distance_to(points[0]))
		hidden = hidden or not rig.sees(p + Vector3(0, 0.8, 0))
	if hidden or rig.distance > 28.0:
		rig.look(mid, 24.0)
		# Someone leaning in close has to step back to see both ends of a long shot.
		rig.distance = maxf(rig.distance, minf(span * 1.5 + 5.0, 32.0))
		await pause(0.35)


func _look_in(h: int) -> void:
	var i := table.building_at(h)
	if i >= 0:
		table.open_buildings[i] = true


func _act(e: Dictionary) -> void:
	match e.k:
		"roll": await _roll(e)
		"turn":
			banner.emit("Turn %d: %s" % [e.turn, e.side.capitalize()], e.side)
			Sound.play("turn")
			await pause(0.5)
		"move": await _move(e)
		"place": _figure(e.id).position = table.at(e.hex)
		"shot": await _shot(e)
		"clash": await _clash(e)
		"ignite":
			table.set_alight(e.hex)
			table.effects.smoke(table.at(e.hex) + Vector3(0, 0.8, 0), 5, Vector3(0, 1, 0), 0.6, true)
			Sound.play("ignite")
			await _watch([table.at(e.hex)])
			await pause(0.25)
		"burntout":
			table.burn_out(e.hex)
			table.effects.smoke(table.at(e.hex) + Vector3(0, 0.5, 0), 6, Vector3(0, 0.8, 0), 0.7, true)
			Sound.play("crumble", 0.5)
			await pause(0.12)
		"unhorse": await _unhorse(e)
		"stun":
			var f := _figure(e.id)
			f.set_stunned(true)
			table.effects.dizzy.append(f)
			Sound.play("stun")
			await pause(0.35)
		"recover":
			var f := _figure(e.id)
			f.set_stunned(false)
			table.effects.dizzy.erase(f)
			Sound.play("putdown", 0.6)
			await pause(0.2)
		"wound":
			var f := _figure(e.id)
			table.effects.blood(f.position + Vector3(0, 0.9, 0))
			f.set_wounded(true)
			Sound.play("wound")
			await f.rattle(secs(0.4))
		"kill": await _kill(e)
		"escape":
			Sound.play("cheer", 0.7)
			await _figure(e.id).lift_off(secs(0.7))
		"ladder":
			await _watch([table.at(e.hex)])
			Sound.play("wood")
			await table.raise_ladder(e.hex, e.edge, secs(0.5))
			Sound.play("knock")
			table.effects.thud(table.at(e.hex) + Vector3(0, 0.4, 0))
		"ladderfall":
			await table.drop_ladder(e.hex, e.edge, secs(0.55))
			Sound.play("wood")
			table.effects.thud(table.at(e.hex), Color(0.6, 0.5, 0.4), 8)
		"wallhit": await _wall_hit(e)
		"breach": await _breach(e)
		"batter":
			await _watch([table.at(e.from)])
			Sound.play("ram")
			await _figure(e.id).jab(table.at(e.to), 0.55, secs(0.6))
		"bombard": await _bombard(e)
		"stone": await _stone_throw(e)
		"horn":
			Sound.play("horn")
			banner.emit("The assault begins!", "red")
			table.sync()
			await pause(1.4)
		"end":
			await pause(0.5)


# ---------------------------------------------------------------- dice

func _roll(e: Dictionary) -> void:
	var t := secs(0.85)
	dice_wanted.emit(e, t)
	Sound.play("shake")
	tray.roll(e.value, t)
	await tray.landed
	Sound.play("good" if e.good else "bad", 0.7)
	dice_done.emit()
	await pause(0.75)


# ---------------------------------------------------------------- moving

func _move(e: Dictionary) -> void:
	var f := _figure(e.id)
	var path: PackedInt32Array = e.path
	var points := PackedVector3Array()
	for h in path:
		points.append(table.at(h))
		_look_in(h)
	await _watch([points[0], points[-1]])
	var skid: bool = e.get("retreat", false)
	if not skid:
		Sound.play("pickup")
	var horse := table.battle.units[e.id].mounted
	await f.carry(points, secs(0.2 if horse else (0.26 if not skid else 0.22)), func() -> void:
		Sound.play("putdown", 0.7)
		table.effects.thud(f.position, Color(0.6, 0.54, 0.4), 4), skid)


# ---------------------------------------------------------------- shooting

func _shot(e: Dictionary) -> void:
	var f := _figure(e.id)
	var from: Vector3 = f.position + Vector3(0, 1.1, 0)
	var to: Vector3 = table.at(e.to) + Vector3(0, 0.95, 0)
	_look_in(e.from)
	_look_in(e.to)
	await _watch([from, to])
	f.face(to)
	if e.weapon == "handgun":
		var dir := (to - from).normalized()
		Sound.play("misfire" if e.get("misfire", false) else "gun")
		table.effects.smoke(from + dir * 0.7, 9, dir * 2.0, 0.45)
		table.effects.add(from + dir * 0.7, Vector3.ZERO, 0.12, 1.0, Effects.SPARK, Color.WHITE, 3.0)
		rig.shake(0.35)
		if e.get("misfire", false):
			await f.rattle(secs(0.5))
			return
		f.jab(f.position * 2.0 - to, 0.12, secs(0.3))
		await pause(0.1)
	else:
		Sound.play("bow" if e.weapon == "shortbow" else "crossbow")
		f.jab(to, 0.12, secs(0.3))
		var flying := _missile(_arrow_mesh())
		var flat_shot: bool = e.weapon == "crossbow"
		if not e.hit and not e.get("flame", false):
			to += Vector3(randf_range(-0.8, 0.8), -0.9, randf_range(-0.8, 0.8))
		var t := secs(from.distance_to(to) / ARROW[e.weapon] + 0.08)
		await _fly(flying, from, to, 0.35 if flat_shot else 0.17 * from.distance_to(to), t, e.get("flame", false))
		flying.queue_free()
	if e.get("flame", false):
		return
	Sound.play("thud" if e.hit else "miss")
	if e.hit:
		table.effects.clash(to)
	else:
		table.effects.thud(Vector3(to.x, to.y - 0.9, to.z), Color(0.6, 0.55, 0.42), 4)
		if e.has("target"):
			_figure(e.target).rattle(secs(0.25))
	await pause(0.12)


func _missile(m: ArrayMesh, paint := Sculptor.material()) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = paint
	table.add_child(mi)
	return mi


func _fly(m: Node3D, from: Vector3, to: Vector3, arc: float, t: float, alight := false) -> void:
	var tw := create_tween()
	var where := func(x: float) -> Vector3: return from.lerp(to, x) + Vector3(0, 4.0 * arc * x * (1.0 - x), 0)
	tw.tween_method(func(x: float) -> void:
		m.position = where.call(x)
		var ahead: Vector3 = where.call(minf(1.0, x + 0.02)) - where.call(maxf(0.0, x - 0.02))
		if ahead.length() > 0.001 and absf(ahead.normalized().y) < 0.99:
			m.look_at(m.global_position + ahead, Vector3.UP)
		if alight:
			table.effects.add(m.position, Vector3(0, 0.6, 0), 0.4, 0.4, Effects.FLAME, Color.WHITE, -0.5, 0.0, 4, 0.0, true), 0.0, 1.0, maxf(t, 0.03))
	await tw.finished


# ---------------------------------------------------------------- blows and what comes of them

func _clash(e: Dictionary) -> void:
	var a := _figure(e.id)
	var b := _figure(e.target)
	_look_in(e.from)
	_look_in(e.to)
	await _watch([a.position, b.position])
	b.face(a.position)
	a.jab(b.position, 0.42, secs(0.5))
	await pause(0.24)
	Sound.play("bite" if table.battle.units[e.id].type == "dog" else "clash")
	table.effects.clash((a.position + b.position) * 0.5 + Vector3(0, 1.0, 0))
	rig.shake(0.25)
	b.rattle(secs(0.3))
	await pause(0.35)


func _unhorse(e: Dictionary) -> void:
	var u := table.battle.units[e.id]
	var f := _figure(e.id)
	Sound.play("horse")
	var horse := LeadFigure.new()
	table.add_child(horse)
	horse.busy = true
	horse.transform = f.transform
	horse.wear(Sculptor.cast("horse", u.name, u.side))
	f.wear(Sculptor.cast(u.type, u.name, u.side, false))
	table.effects.dust(f.position, 3, 0.6)
	if e.dead:
		await horse.topple(f.position + f.basis.z, secs(0.5), func() -> void: Sound.play("fall"))
		table.fall(-1, u.name, horse.body_transform(), secs(0.25))
		horse.queue_free()
	else:
		# Nobody chases a loose horse: it goes back in the box.
		await horse.lift_off(secs(0.6))
		horse.queue_free()


func _kill(e: Dictionary) -> void:
	var f := _figure(e.id)
	var u := table.battle.units[e.id]
	Sound.play("death" if u.type != "dog" else "yelp")
	table.effects.blood(f.position + Vector3(0, 0.9, 0))
	table.effects.dizzy.erase(f)
	if u.engine:
		table.effects.debris(f.position + Vector3(0, 0.6, 0), Color(0.6, 0.42, 0.25), 18)
	await f.topple(f.position + f.basis.z, secs(0.45), func() -> void:
		Sound.play("fall")
		table.effects.thud(f.position, Color(0.6, 0.54, 0.4), 8))
	table.fall(e.id, "", f.body_transform(), secs(0.3))
	f.visible = false
	await pause(0.3)


# ---------------------------------------------------------------- walls and engines

func _edge_point(h: int, k: int) -> Vector3:
	var c := table.battle.board.centre(h) + (Board.corner(k) + Board.corner(k + 1)) * 0.5
	return BoardBuilder.flat(c, 0.7)


func _wall_hit(e: Dictionary) -> void:
	var p := _edge_point(e.hex, e.edge)
	Sound.play("stonehit")
	table.effects.debris(p, Color(0.62, 0.6, 0.56), 14)
	table.effects.dust(p, 5)
	table.recarve([e.hex])
	rig.shake(0.5)
	await pause(0.45)


func _breach(e: Dictionary) -> void:
	table.recarve([e.hex, table.battle.board.nb[e.hex * 6 + e.edge]])
	var p := _edge_point(e.hex, e.edge)
	if e.quiet:
		table.effects.dust(p, 3)
		return
	await _watch([p])
	Sound.play("crumble")
	table.effects.debris(p, Color(0.66, 0.63, 0.58), 40, 5.0)
	table.effects.dust(p, 16, 1.3)
	rig.shake(1.0)
	await pause(0.9)


func _bombard(e: Dictionary) -> void:
	var f := _figure(e.id)
	var to: Vector3 = table.at(e.to) + Vector3(0, 0.6, 0)
	await _watch([f.position, to])
	f.face(to)
	var dir := (to - f.position).normalized()
	var mouth: Vector3 = f.position + dir * 1.0 + Vector3(0, 0.75, 0)
	Sound.play("misfire" if e.get("misfire", false) else "cannon")
	table.effects.smoke(mouth, 16, dir * 3.0, 0.7)
	table.effects.add(mouth, Vector3.ZERO, 0.16, 1.8, Effects.SPARK, Color.WHITE, 5.0)
	rig.shake(0.8)
	if e.get("misfire", false):
		await f.rattle(secs(0.6))
		return
	f.jab(f.position * 2.0 - to, 0.3, secs(0.6))
	if not e.hit:
		to += Vector3(randf_range(-1.5, 1.5), 0.6, randf_range(-1.5, 1.5)) + dir * 2.0
	var ball := _missile(_stone_mesh())
	ball.scale = Vector3.ONE * 0.8
	await _fly(ball, mouth, to, 0.3, secs(mouth.distance_to(to) / 30.0))
	ball.queue_free()
	if not e.hit:
		Sound.play("miss")
		table.effects.dust(to - Vector3(0, 0.8, 0), 4)
	await pause(0.1)


func _stone_throw(e: Dictionary) -> void:
	var f := _figure(e.id)
	var to: Vector3 = table.at(e.to) + Vector3(0, 0.3, 0)
	await _watch([f.position, to])
	f.face(to)
	Sound.play("creak")
	await f.jab(to, 0.18, secs(0.5))
	Sound.play("whoosh")
	var from: Vector3 = f.position + Vector3(0, 2.6, 0)
	var stone := _missile(_stone_mesh())
	await _fly(stone, from, to, 0.3 * from.distance_to(to), secs(1.1))
	stone.queue_free()
	Sound.play("stonehit")
	table.effects.debris(to, Color(0.55, 0.48, 0.38), 12)
	table.effects.dust(to, 6)
	rig.shake(0.5)
	await pause(0.2)


func _arrow_mesh() -> ArrayMesh:
	if not _arrow:
		var k := MeshKit.new(8)
		k.tube(Vector3(0, 0, 0.35), Vector3(0, 0, -0.35), 0.025, 0.025, 4, Color(1.2, 1.0, 0.7), Sculptor.WOOD)
		k.tube(Vector3(0, 0, -0.35), Vector3(0, 0, -0.5), 0.06, 0.004, 4, Color(1, 1, 1.1), Sculptor.PLATE)
		k.sheet(Vector3(-0.09, 0, 0.42), Vector3(-0.09, 0, 0.2), Vector3(0.09, 0, 0.2), Vector3(0.09, 0, 0.42), Color.WHITE, Sculptor.ENAMEL)
		k.sheet(Vector3(0, -0.09, 0.42), Vector3(0, -0.09, 0.2), Vector3(0, 0.09, 0.2), Vector3(0, 0.09, 0.42), Color.WHITE, Sculptor.ENAMEL)
		_arrow = k.mesh()
	return _arrow


func _stone_mesh() -> ArrayMesh:
	if not _stone:
		var k := MeshKit.new(8)
		k.ball(Vector3.ZERO, 0.26, Color(0.8, 0.78, 0.74), Sculptor.LEAD, Vector3.ONE, 6)
		_stone = k.mesh()
	return _stone
