class_name HordeBuild
extends Node3D
## What the keepers build in the fast game, and what the horde does about it.
##
## Scrap (from the dead, shared by the crew) buys pieces set down on the one-metre grid:
##   barricade: fish boxes and timber across three cells. The horde must break it or go
##     round (HordeField counts it as a long detour, not a wall).
##   spikes: a bed of gaffs and nails, two cells square. Tears and slows what crosses,
##     and wears out with use.
##   barrel: a drum of petrol. Goes up when it's broken or shot: a blast and a pool of fire.
##   tar: a spill three cells square. Slows what wades it; fire sets it burning.
##   lamp: an arc lamp on a post. Its light scalds and slows what stands under it.
## Anything built can be torn down by the horde, and mended for a scrap.

signal changed

const PIECES := {
	"barricade": {"name": "Barricade", "cost": 3, "hp": 170, "size": Vector2i(3, 1), "blocks": true, "key": "1"},
	"spikes": {"name": "Spikes", "cost": 3, "hp": 90, "size": Vector2i(2, 2), "blocks": false, "dps": 26.0, "key": "2"},
	"barrel": {"name": "Petrol drum", "cost": 4, "hp": 30, "size": Vector2i(1, 1), "blocks": true, "key": "3"},
	"tar": {"name": "Tar spill", "cost": 2, "hp": 0, "size": Vector2i(3, 3), "blocks": false, "life": 45.0, "key": "4"},
	"lamp": {"name": "Arc lamp", "cost": 6, "hp": 90, "size": Vector2i(1, 1), "blocks": true, "dps": 9.0, "radius": 4.6, "key": "5"},
}
const ORDER := ["barricade", "spikes", "barrel", "tar", "lamp"]
const REACH := 4.5
const MEND_COST := 1
const MEND_PART := 0.5
const BLAST_RADIUS := 4.2
const BLAST_DMG := 130
const BLAST_KEEPER := 30
const FIRE_TIME := 5.0
const FIRE_DPS := 22.0
const TAR_SLOW := 0.5

var field: HordeField
var swarm: Swarm
var game: Node
var built: Array[Built] = []
var fires: Array = []
var _tick := 0.0
var _next_id := 1

class Built extends RefCounted:
	var id := 0
	var kind := ""
	var hp := 0.0
	var max_hp := 0.0
	var cells: Array = []
	var at := Vector3.ZERO
	var turned := false
	var node: Node3D
	var owner_build: HordeBuild
	var life := 0.0
	var burning := 0.0
	var by := -1
	func take_hit(amount: float) -> void:
		owner_build.damage(self, amount)

func _ready() -> void:
	name = "HordeBuild"

## The cells a piece would take, centred on a point, turned or not.
func cells_for(kind: String, at: Vector3, turned: bool) -> Array:
	var size: Vector2i = PIECES[kind]["size"]
	if turned:
		size = Vector2i(size.y, size.x)
	var c := HordeField.cell_of(at.x - float(size.x - 1) * 0.5, at.z - float(size.y - 1) * 0.5)
	var out: Array = []
	for j in size.y:
		for i in size.x:
			out.append(Vector2i(c.x + i, c.y + j))
	return out

func centre_of(cells: Array) -> Vector3:
	var sum := Vector2.ZERO
	for c: Vector2i in cells:
		sum += HordeField.centre(c.x, c.y)
	sum /= float(cells.size())
	return Vector3(sum.x, field.height(sum.x, sum.y), sum.y)

## Why a piece can't go there ("" if it can).
func why_not(kind: String, cells: Array, scrap: int, cost_mult: float) -> String:
	if scrap < cost(kind, cost_mult):
		return "Not enough scrap"
	for c: Vector2i in cells:
		if c.x < 0 or c.y < 0 or c.x >= HordeField.W or c.y >= HordeField.H or field.open[c.y * HordeField.W + c.x] == 0:
			return "No room there"
		var p := HordeField.centre(c.x, c.y)
		if _at_cell(c) != null:
			return "Something's built there"
		if PIECES[kind]["blocks"]:
			for f in get_tree().get_nodes_in_group("fighters"):
				if Geo.flat_dist(f.global_position, Vector3(p.x, 0.0, p.y)) < 0.8:
					return "Someone's standing there"
		if Geo.flat_dist(Vector3(p.x, 0.0, p.y), swarm.kirk_point) < 2.0:
			return "Not across the kirk door"
	return ""

static func cost(kind: String, mult: float) -> int:
	return maxi(1, roundi(float(PIECES[kind]["cost"]) * mult))

func _at_cell(c: Vector2i) -> Built:
	for b in built:
		if b.cells.has(c):
			return b
	return null

## Set a piece down (the host, or alone). Returns it.
func place(kind: String, cells: Array, turned: bool, by: int, hp_mult: float = 1.0, id: int = 0) -> Built:
	var b := Built.new()
	b.id = id if id > 0 else _next_id
	_next_id = maxi(_next_id, b.id) + 1
	b.kind = kind
	b.cells = cells
	b.turned = turned
	b.by = by
	b.owner_build = self
	b.max_hp = float(PIECES[kind]["hp"]) * hp_mult
	b.hp = b.max_hp
	b.life = float(PIECES[kind].get("life", 0.0))
	b.at = centre_of(cells)
	b.node = _model(kind, turned)
	add_child(b.node)
	b.node.global_position = b.at
	built.append(b)
	if PIECES[kind]["blocks"]:
		field.set_built(cells, b, 1.0)
	Audio.sfx("place", b.at, -2.0, 0.1)
	# Dropped into place.
	b.node.scale = Vector3(1.0, 0.2, 1.0)
	var tw := b.node.create_tween()
	tw.tween_property(b.node, "scale", Vector3.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	changed.emit()
	return b

func damage(b: Built, amount: float) -> void:
	if not built.has(b) or b.max_hp <= 0.0:
		return
	if game != null and not game.authority():
		return
	b.hp -= amount
	if b.hp <= 0.0:
		destroy(b)
		return
	_wobble(b)
	if PIECES[b.kind]["blocks"]:
		field.set_built(b.cells, b, b.hp / b.max_hp)
	changed.emit()

func _wobble(b: Built) -> void:
	if not is_instance_valid(b.node):
		return
	var tw := b.node.create_tween()
	tw.tween_property(b.node, "rotation:z", randf_range(-0.07, 0.07), 0.05)
	tw.tween_property(b.node, "rotation:z", 0.0, 0.12)
	if swarm._fx_ok():
		FX.splinters(get_parent(), b.at + Vector3(0.0, 0.7, 0.0))

func destroy(b: Built) -> void:
	if not built.has(b):
		return
	built.erase(b)
	field.set_built(b.cells, null, 0.0)
	if is_instance_valid(b.node):
		b.node.queue_free()
	if b.kind == "barrel":
		blast(b.at, b.by, BLAST_RADIUS, BLAST_DMG, "trap")
	else:
		FX.splinters(get_parent(), b.at + Vector3(0.0, 0.6, 0.0))
		Audio.sfx("thunk", b.at, 0.0, 0.15)
	changed.emit()

## A petrol drum (or a bomb) going up.
func blast(at: Vector3, by: int, radius: float = BLAST_RADIUS, dmg: int = BLAST_DMG, how: String = "fire") -> void:
	Audio.sfx("shotgun", at, 4.0, 0.2)
	Audio.sfx("ignite", at, 2.0, 0.1)
	Feel.shake(0.6, at)
	if game != null:
		game.fx.ring(at, radius, Color(1.0, 0.6, 0.25))
		game.fx.ring(at, radius * 1.7, Color(1.0, 0.85, 0.6, 0.5), 0.5)
		game.gore.blast(at, radius)
		Feel.hitstop(0.05)
	light_fire(at, radius * 0.7, FIRE_TIME, by)
	if game != null and not game.authority():
		return
	for m: Mob in swarm.in_radius(at, radius):
		var d := Geo.flat_dist(m.pos, at)
		swarm.by_what = how
		swarm.hurt(m, roundi(dmg * (1.0 - 0.5 * d / radius)), m.pos - at, by, 6.0, true)
		swarm.set_alight(m, 3.0, by)
	for f in get_tree().get_nodes_in_group("fighters"):
		if Geo.flat_dist(f.global_position, at) < radius * 0.75:
			f.take_hit(BLAST_KEEPER, at)
	for w in get_tree().get_nodes_in_group("boarded"):
		if Geo.flat_dist(w.global_position, at) < radius + 1.2:
			w.hurt(dmg * 2.0)
	# Other drums go up with it; tar takes light.
	for b: Built in built.duplicate():
		if Geo.flat_dist(b.at, at) < radius + 1.0:
			if b.kind == "barrel":
				get_tree().create_timer(0.18).timeout.connect(destroy.bind(b))
			elif b.kind == "tar":
				ignite(b, by)
			else:
				damage(b, 40.0)

func ignite(b: Built, by: int) -> void:
	if b.kind != "tar" or b.burning > 0.0:
		return
	b.burning = FIRE_TIME + 2.0
	b.by = by
	b.life = minf(b.life, b.burning) if b.life > 0.0 else b.burning
	light_fire(b.at, 1.9, b.burning, by)

## A pool of fire on the ground for a while.
func light_fire(at: Vector3, radius: float, seconds: float, by: int) -> void:
	var n := Node3D.new()
	add_child(n)
	n.global_position = at
	var rng := RandomNumberGenerator.new()
	rng.seed = int(at.x * 31.0 + at.z * 17.0)
	for i in maxi(3, int(radius * 3.0)):
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * radius
		PixelFire.sprite(n, Vector3(cos(a) * r, 0.5, sin(a) * r), Vector2(0.9, 1.5) * rng.randf_range(0.7, 1.3), rng.randf() * 10.0)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.55, 0.2)
	l.light_energy = 3.0
	l.omni_range = radius * 2.6
	l.position.y = 1.0
	n.add_child(l)
	fires.append({"node": n, "at": at, "r": radius, "t": seconds, "by": by})

## Mend whatever's built nearest a keeper. True if something was mended.
func mend_near(at: Vector3) -> Built:
	var best: Built = null
	var best_d := 3.0
	for b in built:
		if b.max_hp <= 0.0 or b.hp >= b.max_hp:
			continue
		var d := Geo.flat_dist(b.at, at)
		if d < best_d:
			best_d = d
			best = b
	return best

func mend(b: Built) -> void:
	b.hp = minf(b.max_hp, b.hp + b.max_hp * MEND_PART)
	if PIECES[b.kind]["blocks"]:
		field.set_built(b.cells, b, b.hp / b.max_hp)
	Audio.sfx("hammer", b.at, -3.0, 0.1)
	changed.emit()

func clear() -> void:
	for b: Built in built.duplicate():
		field.set_built(b.cells, null, 0.0)
		if is_instance_valid(b.node):
			b.node.queue_free()
	built.clear()
	for f: Dictionary in fires:
		(f["node"] as Node).queue_free()
	fires.clear()

func _physics_process(delta: float) -> void:
	for f: Dictionary in fires.duplicate():
		f["t"] = float(f["t"]) - delta
		if float(f["t"]) <= 0.0:
			(f["node"] as Node).queue_free()
			fires.erase(f)
	for b: Built in built.duplicate():
		if b.life > 0.0:
			b.life -= delta
			if b.life <= 0.0:
				destroy(b)
	_tick -= delta
	if _tick > 0.0 or swarm == null or (game != null and not game.authority()):
		return
	_tick = 0.2
	for f: Dictionary in fires:
		for m: Mob in swarm.in_radius(f["at"], float(f["r"])):
			swarm.by_what = "fire"
			swarm.hurt(m, roundi(FIRE_DPS * 0.2), Vector3.ZERO, int(f["by"]), 0.0, true)
			swarm.set_alight(m, 2.0, int(f["by"]))
		for b: Built in built:
			if b.kind == "tar" and b.burning <= 0.0 and Geo.flat_dist(b.at, f["at"]) < float(f["r"]) + 1.6:
				ignite(b, int(f["by"]))
	for b: Built in built.duplicate():
		match b.kind:
			"spikes":
				var got := swarm.in_radius(b.at, 1.0)
				for m: Mob in got:
					swarm.by_what = "trap"
					swarm.hurt(m, roundi(float(PIECES["spikes"]["dps"]) * 0.2), Vector3.ZERO, b.by, 0.0, true)
					swarm.slow(m, 0.4)
				if not got.is_empty():
					damage(b, 0.5 * float(got.size()))
			"tar":
				for m: Mob in swarm.in_radius(b.at, 1.6):
					swarm.slow(m, 0.5)
					if m.burning > 0.0:
						ignite(b, m.burn_by)
			"lamp":
				for m: Mob in swarm.in_radius(b.at, float(PIECES["lamp"]["radius"])):
					swarm.by_what = "trap"
					swarm.hurt(m, roundi(float(PIECES["lamp"]["dps"]) * 0.2), Vector3.ZERO, b.by, 0.0, true)
					swarm.slow(m, 0.4)

# ---- how they look ----

func _model(kind: String, turned: bool) -> Node3D:
	var n := Node3D.new()
	if turned:
		n.rotation.y = PI * 0.5
	var wood := Look.wood(Color(0.44, 0.33, 0.21), 0.7)
	var dark := Look.wood(Color(0.24, 0.18, 0.13), 0.7)
	var iron := Look.flat_mat(Color(0.25, 0.25, 0.27), 0.45)
	iron.metallic = 0.6
	match kind:
		"barricade":
			# Fish boxes stacked two high, a baulk of timber across, stakes leaning out.
			for i in 3:
				var x := float(i - 1) * 0.98
				_box(n, Vector3(0.92, 0.5, 0.7), Vector3(x, 0.25, 0.0), wood if i != 1 else dark, randf_range(-0.08, 0.08))
				_box(n, Vector3(0.8, 0.42, 0.6), Vector3(x + randf_range(-0.06, 0.06), 0.72, 0.0), dark if i != 1 else wood, randf_range(-0.2, 0.2))
			_box(n, Vector3(3.0, 0.16, 0.16), Vector3(0.0, 1.02, 0.12), dark, 0.03)
			for i in 4:
				var s := _box(n, Vector3(0.09, 1.5, 0.09), Vector3(-1.2 + float(i) * 0.8, 0.7, 0.42), wood, 0.0)
				s.rotation.x = 0.55
			var body := StaticBody3D.new()
			body.collision_layer = 4
			body.collision_mask = 0
			n.add_child(body)
			Geo.box_shape(body, Vector3(2.9, 1.6, 0.8), Vector3(0.0, 0.8, 0.0))
		"spikes":
			_box(n, Vector3(1.9, 0.08, 1.9), Vector3(0.0, 0.04, 0.0), dark, 0.0)
			for i in 5:
				for j in 5:
					var sp := MeshInstance3D.new()
					var c := CylinderMesh.new()
					c.top_radius = 0.0
					c.bottom_radius = 0.045
					c.height = 0.5
					c.radial_segments = 5
					sp.mesh = c
					sp.material_override = iron
					sp.position = Vector3(-0.76 + float(i) * 0.38, 0.3, -0.76 + float(j) * 0.38)
					sp.rotation = Vector3(randf_range(-0.25, 0.25), 0.0, randf_range(-0.25, 0.25))
					n.add_child(sp)
		"barrel":
			var drum := Geo.cyl(n, 0.36, 0.95, Color.WHITE, Vector3(0.0, 0.48, 0.0))
			drum.material_override = Look.flat_mat(Color(0.62, 0.13, 0.1), 0.5)
			for y: float in [0.2, 0.48, 0.76]:
				var hoop := Geo.cyl(n, 0.375, 0.04, Color.WHITE, Vector3(0.0, y, 0.0))
				hoop.material_override = iron
			var cap := Geo.cyl(n, 0.06, 0.06, Color.WHITE, Vector3(0.18, 0.98, 0.0))
			cap.material_override = iron
			var body := StaticBody3D.new()
			body.collision_layer = 4
			body.collision_mask = 0
			n.add_child(body)
			Geo.cyl_shape(body, 0.4, 1.0, Vector3(0.0, 0.5, 0.0))
		"tar":
			var pool := MeshInstance3D.new()
			var q := QuadMesh.new()
			q.size = Vector2(5.0, 5.0)
			q.orientation = PlaneMesh.FACE_Y
			pool.mesh = q
			# The same stuff as the slime (shaders/slime.gdshader), and black.
			var mat := ShaderMaterial.new()
			mat.shader = load("res://shaders/slime.gdshader")
			mat.set_shader_parameter("shapes", Look.mipped("res://art/textures/slime.png"))
			mat.set_shader_parameter("always", 6.0)
			mat.set_shader_parameter("tint", Color(0.17, 0.16, 0.17, 0.98))
			pool.material_override = mat
			pool.position.y = 0.05
			pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			n.add_child(pool)
		"lamp":
			var post := Geo.cyl(n, 0.07, 3.0, Color.WHITE, Vector3(0.0, 1.5, 0.0))
			post.material_override = iron
			_box(n, Vector3(0.5, 0.25, 0.5), Vector3(0.0, 0.12, 0.0), dark, 0.0)
			var head := Geo.cyl(n, 0.3, 0.22, Color.WHITE, Vector3(0.0, 3.05, 0.0), 0.12)
			head.material_override = iron
			var glow := Geo.sphere(n, 0.16, Color.WHITE, Vector3(0.0, 2.9, 0.0))
			glow.material_override = Look.glow_mat(Color(0.85, 0.95, 1.0), 6.0)
			var l := SpotLight3D.new()
			l.light_color = Color(0.85, 0.95, 1.0)
			l.light_energy = 9.0
			l.spot_range = 7.0
			l.spot_angle = 58.0
			l.position = Vector3(0.0, 2.9, 0.0)
			l.rotation.x = -PI * 0.5
			n.add_child(l)
			var body := StaticBody3D.new()
			body.collision_layer = 4
			body.collision_mask = 0
			n.add_child(body)
			Geo.cyl_shape(body, 0.3, 2.0, Vector3(0.0, 1.0, 0.0))
	return n

func _box(parent: Node3D, size: Vector3, at: Vector3, mat: Material, yaw: float) -> MeshInstance3D:
	var mi := Geo.box(parent, size, Color.WHITE, at)
	mi.material_override = mat
	mi.rotation.y = yaw
	return mi

## A see-through copy of a piece to show where it would go.
func ghost(kind: String, turned: bool) -> Node3D:
	var n := _model(kind, turned)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.5, 1.0, 0.6, 0.45)
	n.set_meta("mat", mat)
	for c in n.find_children("*", "MeshInstance3D", true, false):
		(c as MeshInstance3D).material_override = mat
		(c as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in n.find_children("*", "StaticBody3D", true, false):
		c.queue_free()
	for c in n.find_children("*", "Light3D", true, false):
		c.queue_free()
	return n

# ---- the LAN ----

func snap() -> Array:
	var out: Array = []
	for b in built:
		out.append([b.id, ORDER.find(b.kind), b.cells[0], b.turned, roundi(100.0 * b.hp / maxf(b.max_hp, 1.0)), b.burning > 0.0])
	return out

func apply_snap(list: Array) -> void:
	var seen := {}
	for row: Array in list:
		seen[int(row[0])] = true
		var b: Built = null
		for x in built:
			if x.id == int(row[0]):
				b = x
		if b == null:
			var kind: String = ORDER[int(row[1])]
			var size: Vector2i = PIECES[kind]["size"]
			if row[3]:
				size = Vector2i(size.y, size.x)
			var cells: Array = []
			var c0: Vector2i = row[2]
			for j in size.y:
				for i in size.x:
					cells.append(c0 + Vector2i(i, j))
			b = place(kind, cells, bool(row[3]), -1, 1.0, int(row[0]))
		b.hp = b.max_hp * float(row[4]) / 100.0
		if row[5] and b.burning <= 0.0:
			ignite(b, -1)
	for b: Built in built.duplicate():
		if not seen.has(b.id):
			destroy(b)
