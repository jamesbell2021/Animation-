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
const COLORS := {"xp": Color(0.35, 0.95, 0.85), "scrap": Color(0.95, 0.75, 0.35), "health": Color(0.95, 0.3, 0.3), "bomb": Color(1.0, 0.5, 0.15), "crate": Color(0.9, 0.9, 1.0)}

var field: HordeField
var fighters: Array = []
var items: Array = []
var _meshes := {}
var _mats := {}
var _next_id := 1
var _t := 0.0

func _ready() -> void:
	name = "HordeLoot"

func _mesh(kind: String) -> Mesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var m: Mesh
	match kind:
		"xp":
			var p := PrismMesh.new()
			p.size = Vector3(0.2, 0.26, 0.12)
			m = p
		"scrap":
			var b := BoxMesh.new()
			b.size = Vector3(0.3, 0.12, 0.22)
			m = b
		"health":
			var c := CylinderMesh.new()
			c.top_radius = 0.09
			c.bottom_radius = 0.13
			c.height = 0.36
			c.radial_segments = 8
			m = c
		"bomb":
			var c := CylinderMesh.new()
			c.top_radius = 0.04
			c.bottom_radius = 0.1
			c.height = 0.34
			c.radial_segments = 8
			m = c
		_:
			var b := BoxMesh.new()
			b.size = Vector3(0.9, 0.5, 0.6)
			m = b
	var mat := StandardMaterial3D.new()
	var col: Color = COLORS.get(kind, Color.WHITE)
	mat.albedo_color = col if kind != "crate" else Color(0.42, 0.32, 0.2)
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 2.2 if kind == "xp" else (0.25 if kind == "crate" else 0.9)
	mat.roughness = 0.4
	m.surface_set_material(0, mat)
	_meshes[kind] = m
	return m

## Drop something on the ground. `value`: how much (sea-glass, scrap, health); for a
## crate, `gun` names what's in it.
func drop(kind: String, at: Vector3, value: int = 1, gun: String = "", id: int = 0) -> void:
	if items.size() >= MOST:
		# Fold it into the nearest of its kind sooner than let the ground fill up.
		for it: Dictionary in items:
			if it["kind"] == kind and kind != "crate":
				it["value"] = int(it["value"]) + value
				return
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh(kind)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var p := Vector3(at.x + randf_range(-0.5, 0.5), 0.0, at.z + randf_range(-0.5, 0.5))
	if field != null:
		if not field.is_open(p.x, p.z):
			p = Vector3(at.x, 0.0, at.z)
		p.y = field.height(p.x, p.z)
	mi.global_position = p + Vector3(0.0, 0.35, 0.0)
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
		tag.pixel_size = 0.001
		tag.font_size = 26
		tag.outline_size = 8
		tag.position.y = 1.0
		mi.add_child(tag)
	items.append({"id": id if id > 0 else _next_id, "kind": kind, "node": mi, "pos": p, "value": value, "gun": gun, "t": LIFE if kind != "crate" else 90.0, "to": null, "phase": randf() * TAU})
	_next_id += 1

func clear() -> void:
	for it: Dictionary in items:
		(it["node"] as Node).queue_free()
	items.clear()

func _physics_process(delta: float) -> void:
	_t += delta
	for it: Dictionary in items.duplicate():
		it["t"] = float(it["t"]) - delta
		var node: MeshInstance3D = it["node"]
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
		node.global_position = Vector3(pos.x, pos.y + 0.4 + 0.12 * sin(_t * 3.0 + float(it["phase"])), pos.z)
		node.rotation.y = _t * 2.0 + float(it["phase"])
		# Blink before it goes.
		node.visible = float(it["t"]) > 5.0 or fmod(float(it["t"]), 0.4) > 0.15
