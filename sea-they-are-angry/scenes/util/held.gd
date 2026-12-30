class_name Held
extends RefCounted
## What's made to be held (art/props/guns and art/props/tools, built in Blender by
## art/source/props), ready for a hand: its finishes on, its grip at the origin and
## pointing along -Z, with a marker for each of its marks that the game looks for:
## "Fore" (where the other hand goes), "Tip" (its muzzle or its point), "Hose" (where the
## gas goes in or out), "Back" (where what's strapped on rests).

const TOOLS := "res://art/props/tools/%s.glb"
## The straps of what's worn on the back, fitted to each keeper's own clothes
## (build_straps.py), and the height of the point on their middle line they're made from.
const WORN := "res://art/props/tools/worn/%s_%s.glb"
const WORN_AT := Vector3(0.0, 1.20, 0.0)

## A tool by name (boathook, lantern, gasbottle, petrolbomb, hammer, can, arrow, quiver),
## `size` times life. Null if its model isn't there.
static func tool(kind: String, size: float = 1.0) -> Node3D:
	return prop(TOOLS % kind, size)

static func prop(path: String, size: float = 1.0) -> Node3D:
	var scene := load(path) as PackedScene if ResourceLoader.exists(path) else null
	if scene == null:
		return null
	var n := Node3D.new()
	var inst := Look.held(scene.instantiate() as Node3D)
	# The model points along +Z as it comes in: turn it round, then stand its grip on
	# the origin.
	var turned := Node3D.new()
	turned.rotation.y = PI
	turned.scale = Vector3.ONE * size
	n.add_child(turned)
	turned.add_child(inst)
	var marks := {}
	for key: String in ["Grip", "Fore", "Tip", "Hose", "Back"]:
		# Blender numbers repeated names (Fore.001): go by how the name begins.
		for c in inst.find_children("*", "Node3D", true, false):
			if String(c.name).begins_with(key):
				marks[key] = _rel(turned, c as Node3D).origin
				break
	var grip: Vector3 = marks.get("Grip", Vector3.ZERO)
	inst.position -= grip
	for key: String in ["Fore", "Tip", "Hose", "Back"]:
		if marks.has(key):
			var p := Node3D.new()
			p.name = key
			# In the holder's own space (turned and scaled).
			p.position = turned.transform * ((marks[key] as Vector3) - grip)
			n.add_child(p)
	n.set_meta("two_handed", marks.has("Fore"))
	return n

## Something for the back ("gasbottle" on its "pack" straps, "quiver" on its own), hung on
## this rig's chest with the straps cut to the clothes it's wearing. Null if it's not made.
static func wear(rig: CharacterRig, kind: String, straps: String) -> Node3D:
	var thing := tool(kind)
	if thing == null:
		return null
	var n := Node3D.new()
	n.name = kind.capitalize().replace(" ", "")
	# (Something made to go over what they've changed into, if they have.)
	var over := WORN % [rig.worn, straps]
	var on := prop(over if rig.worn != "" and ResourceLoader.exists(over) else WORN % [rig.model.get_basename(), straps])
	var back := Vector3(0.0, 0.0, 0.135)
	if on != null:
		n.add_child(on)
		if on.has_node("Back"):
			back = (on.get_node("Back") as Node3D).position
	n.add_child(thing)
	thing.position = back
	thing.name = "Thing"
	rig.attach_at("chest", n, WORN_AT)
	return n

## Elbow to fingertips, knee to toe: the bones at each end, and how much further it goes.
const LIMBS := [["forearm", "hand", 0.16], ["shin", "foot", 0.08]]

## Tell a keeper's outline (Ghost) where they stand, how their
## arms and legs lie and what's in their hands, so that their own near side, a hand swung
## out as they run, or a gun held out in front of them, isn't taken for a wall that hides
## them.
static func mask(ghost: Ghost, thing: Node3D, feet: Vector3, rig: CharacterRig) -> void:
	ghost.tell("body_at", feet)
	var from := PackedVector3Array()
	var to := PackedVector3Array()
	for part: Array in LIMBS:
		for side: String in ["L", "R"]:
			var a := rig.bone_position(part[0] + "." + side)
			var b := rig.bone_position(part[1] + "." + side)
			from.append(a)
			to.append(b + (b - a).normalized() * float(part[2]))
	ghost.tell("limb_from", from)
	ghost.tell("limb_to", to)
	if thing == null or not thing.is_visible_in_tree():
		ghost.tell("held_low", Vector3.ONE)
		ghost.tell("held_high", -Vector3.ONE)
		return
	if not thing.has_meta("room"):
		thing.set_meta("room", room(thing))
	# (The fists round it as well.)
	var box := (thing.get_meta("room") as AABB).grow(0.09)
	ghost.tell("held_from_world", Projection(thing.global_transform.affine_inverse()))
	ghost.tell("held_low", box.position)
	ghost.tell("held_high", box.end)

## The room something takes up, in its own space.
static func room(thing: Node3D) -> AABB:
	var all := AABB()
	for m in thing.find_children("*", "MeshInstance3D", true, false):
		var b := _rel(thing, m as Node3D) * (m as MeshInstance3D).get_aabb()
		all = b if all.size == Vector3.ZERO else all.merge(b)
	return all

## What a lantern's made of is on a render layer of its own, which every camera sees and its
## own light leaves alone: the glass and the frame are an inch or two from the flame, and
## would burn out white. What they glow with is in the glass and the flame themselves.
const LAMP := 1 << 11

## A lantern's meshes as they should be: on that layer, and throwing no shadow.
static func as_lamp(lamp: Node3D) -> void:
	for m: MeshInstance3D in lamp.find_children("*", "MeshInstance3D", true, false):
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.layers = LAMP
		m.set_meta("layer", LAMP)

## How brightly the flame burns, and what colour the globe goes round it.
const FLAME := 10.0
const AMBER := Color(1.0, 0.40, 0.07)

## A lantern's globe with the flame in it, or clear and empty by day.
static func light_glass(glass: StandardMaterial3D, lit: bool) -> void:
	glass.emission_enabled = lit
	glass.emission = AMBER
	glass.emission_energy_multiplier = 1.4
	glass.albedo_color = Color(0.35, 0.20, 0.08, 0.34) if lit else Color(0.85, 0.95, 0.95, 0.16)

## The hurricane lantern, burning: the flame, and the glass that takes its light.
static func lantern(size: float = 1.0) -> Node3D:
	var lamp := tool("lantern", size)
	if lamp == null:
		return Node3D.new()
	as_lamp(lamp)
	var flame := part(lamp, "flame")
	if not flame.is_empty():
		(flame[0] as MeshInstance3D).set_surface_override_material(flame[1], Look.glow_mat(Player.LANTERN_COLOR, FLAME))
	var globe := part(lamp, "glass")
	if not globe.is_empty():
		var glass: StandardMaterial3D = ((globe[0] as MeshInstance3D).get_surface_override_material(globe[1]) as StandardMaterial3D).duplicate()
		light_glass(glass, true)
		(globe[0] as MeshInstance3D).set_surface_override_material(globe[1], glass)
	return lamp

## A tool's mesh whose material has this name (a lantern's glass, its flame), or null.
static func part(node: Node3D, stuff: String) -> Array:
	for m in node.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i)
			if mat != null and mat.resource_name == stuff:
				return [mi, i]
	return []

static func _rel(from: Node3D, to: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var node: Node = to
	while node != null and node != from:
		if node is Node3D:
			t = (node as Node3D).transform * t
		node = node.get_parent()
	return t
