class_name HordeLoot
extends Node3D
## What the dead leave and the sea brings: sea-glass (the crew's experience), scrap to
## build with, a flask for health, petrol bombs, and crates with a gun in them. Anything
## near a keeper flies to hand.

signal taken(kind: String, value: int, by: Fighter)

const MAGNET := 3.4
const TAKE := 0.9
const LIFE := 40.0
const MOST := 260
const GLASS := ["seaglass_a", "seaglass_b", "seaglass_c"]
## How long one's in the air as it's dropped (s).
const HOP := 0.55
## They lie there bigger than life, to be seen from overhead; in the hand they're life size.
const IN_HAND := 0.55
const COLORS := {"xp": Color(0.35, 0.95, 0.85), "scrap": Color(0.95, 0.75, 0.35), "health": Color(0.95, 0.3, 0.3), "bomb": Color(1.0, 0.5, 0.15), "crate": Color(0.9, 0.9, 1.0)}

var field: HordeField
var fighters: Array = []
var items: Array = []
var _next_id := 1

func _ready() -> void:
	name = "HordeLoot"

# How one lies there: the thing turned to show its best side to the sky, and how far its
# middle is off the ground.
func _look(kind: String, gun: String, id: int) -> Array:
	var rim: Color = COLORS.get(kind, Color.WHITE)
	match kind:
		"xp":
			# Flat on the ground, a little tipped, one of three.
			var glass := LootLook.piece(GLASS[id % GLASS.size()], 1.9)
			glass.basis = Basis.from_euler(Vector3(0.0, 0.0, PI * 0.5 + 0.25 * sin(float(id)))) * glass.basis
			return [glass, 0.05]
		"scrap":
			return [LootLook.piece("scrap", 1.3, rim), 0.10]
		"health":
			# On its side, so the tartan shows.
			var flask := LootLook.piece("flask", 1.7, rim)
			flask.basis = Basis.from_euler(Vector3(0.0, 0.0, 1.32)) * flask.basis
			flask.position = -(flask.basis * LootLook.mark("flask", "Middle"))
			return [flask, 0.12]
		"bomb":
			var bottle := LootLook.piece("res://art/props/tools/petrolbomb.glb", 1.7, rim)
			bottle.basis = Basis.from_euler(Vector3(0.0, 0.0, 1.2)) * bottle.basis
			return [bottle, 0.12]
	# A crate, its gun lying on the straw.
	var crate := LootLook.piece("crate", 1.0, rim * 0.6)
	if gun != "":
		var g := HordeArms.model(gun)
		g.basis = Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.BACK, PI * 0.5) * g.basis
		var box := Held.room(g)
		g.position = LootLook.mark("crate", "Gun") + Vector3(0.0, 0.04, 0.0) - g.basis * box.get_center()
		crate.add_child(g)
	return [crate, 0.0]

## Drop something on the ground. `value`: how much (sea-glass, scrap, health); for a
## crate, `gun` names what's in it.
func drop(kind: String, at: Vector3, value: int = 1, gun: String = "", id: int = 0) -> void:
	if items.size() >= MOST:
		# Fold it into the nearest of its kind sooner than let the ground fill up.
		for it: Dictionary in items:
			if it["kind"] == kind and kind != "crate":
				it["value"] = int(it["value"]) + value
				return
	var num := id if id > 0 else _next_id
	var look := _look(kind, gun, num)
	var mi := Node3D.new()
	mi.add_child(look[0])
	if kind != "crate":
		(look[0] as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var p := Vector3(at.x + randf_range(-0.6, 0.6), 0.0, at.z + randf_range(-0.6, 0.6))
	if field != null:
		if not field.is_open(p.x, p.z):
			p = Vector3(at.x, 0.0, at.z)
			if not field.is_open(p.x, p.z):
				var c := field.nearest_open(Vector2(at.x, at.z))
				var q := HordeField.centre(c.x, c.y)
				p = Vector3(q.x, 0.0, q.y)
		p.y = field.height(p.x, p.z)
	mi.global_position = p + Vector3(0.0, look[1], 0.0)
	mi.rotation.y = randf() * TAU if kind != "crate" else randf_range(-0.5, 0.5)
	if kind == "crate":
		var l := OmniLight3D.new()
		l.light_color = Color(0.8, 0.9, 1.0)
		l.light_energy = 2.5
		l.omni_range = 5.0
		l.position.y = 1.2
		mi.add_child(l)
		var tag := Label3D.new()
		tag.text = String(HordeArms.GUNS[gun]["name"]) if gun != "" else "Crate"
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.no_depth_test = true
		tag.fixed_size = true
		tag.pixel_size = 0.00075
		tag.font_size = 26
		tag.outline_size = 8
		tag.position.y = 1.0
		mi.add_child(tag)
	items.append({"id": num, "kind": kind, "node": mi, "pos": p, "value": value, "gun": gun, "t": LIFE if kind != "crate" else 90.0, "to": null,
		"rest": look[1], "hop": 0.0 if kind != "crate" else 1.0, "from": Vector3(at.x, p.y + 0.9, at.z), "lift": 0.0})
	_next_id += 1

func clear() -> void:
	for it: Dictionary in items:
		(it["node"] as Node).queue_free()
	items.clear()

func _physics_process(delta: float) -> void:
	for it: Dictionary in items.duplicate():
		it["t"] = float(it["t"]) - delta
		var node: Node3D = it["node"]
		var pos: Vector3 = it["pos"]
		var f: Fighter = it["to"]
		if f == null or not is_instance_valid(f) or f.down:
			it["to"] = null
			f = null
			for x in fighters:
				if is_instance_valid(x) and not x.down and Geo.flat_dist(x.global_position, pos) < (MAGNET * x.mod("magnet") if it["kind"] != "crate" else 1.4):
					if it["kind"] == "health" and x.hp >= x.max_hp:
						continue
					it["to"] = x
					f = x
					break
		if f != null:
			var to := f.global_position - pos
			to.y = 0.0
			var d := to.length()
			if d < TAKE:
				taken.emit(String(it["kind"]) if it["kind"] != "crate" else "crate:" + String(it["gun"]), int(it["value"]), f)
				node.queue_free()
				items.erase(it)
				continue
			pos += to / d * minf(d, (9.0 + 14.0 / maxf(d, 0.5)) * delta)
			it["pos"] = pos
		elif float(it["t"]) <= 0.0:
			node.queue_free()
			items.erase(it)
			continue
		_move(it, node, pos, f, delta)
		# Blink before it goes.
		node.visible = float(it["t"]) > 5.0 or fmod(float(it["t"]), 0.4) > 0.15

# It bursts out of whoever dropped it, bounces once and lies where it falls; and when
# there's a hand near enough it comes up off the ground, turning, and into it.
func _move(it: Dictionary, node: Node3D, pos: Vector3, to: Fighter, delta: float) -> void:
	var rest := pos + Vector3(0.0, it["rest"], 0.0)
	if to != null and it["kind"] != "crate":
		it["hop"] = 1.0
		it["lift"] = minf(1.0, float(it["lift"]) + delta * 5.0)
		node.rotate_y(delta * 11.0)
	elif float(it["lift"]) > 0.0:
		it["lift"] = maxf(0.0, float(it["lift"]) - delta * 4.0)
	var hop: float = it["hop"]
	if hop < 1.0:
		hop = minf(1.0, hop + delta / HOP)
		it["hop"] = hop
		node.rotate_y(delta * 9.0 * (1.0 - hop))
		# Up and over, then a small bounce.
		var over := minf(hop / 0.7, 1.0)
		rest = (it["from"] as Vector3).lerp(rest, over) + Vector3(0.0, 2.4 * over * (1.0 - over), 0.0)
		if hop > 0.7:
			var b := (hop - 0.7) / 0.3
			rest.y += 0.6 * b * (1.0 - b)
	if it["kind"] != "crate":
		node.scale = Vector3.ONE * lerpf(1.0, IN_HAND, float(it["lift"]))
	node.global_position = rest + Vector3(0.0, 0.75 * float(it["lift"]), 0.0)
