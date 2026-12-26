class_name Ghost
extends RefCounted
## A keeper showing faintly through whatever hides them, as if it was smoked glass just
## there: a coat laid over their skin (material_overlay), in two passes
## (shaders/keeper_ghost.gdshaderinc). They wear what they wear, a little paler, with a
## tint of the colour that's theirs. It comes and goes over a moment.

## How fast it comes and goes, per second.
const FADE := 5.0
const TINT := 0.22
const NIGHT := 0.78
## In the fast game you have to find yourself at a glance.
const FAST := 1.35

var color := Color.WHITE
## How light it is about them: by day it's to be seen against sunlit slates, by night
## against dark ones. (Below 0: by the story's clock.)
var light := -1.0
var level := 0.0
# Texture (null: what's painted on its vertices, a gun or a boathook) -> its coat.
var _coats := {}
var _told := {}

func _init(p_color: Color, p_light: float = -1.0) -> void:
	color = p_color
	light = p_light

## Put it over everything they're made of and hold, or take it off.
func wear(rig: Node3D, on: bool) -> void:
	if on:
		tell("light", light if light >= 0.0 else [1.05, 0.85, NIGHT, 0.9][Cycle.phase])
	for m: MeshInstance3D in rig.find_children("*", "MeshInstance3D", true, false):
		m.material_overlay = _coat_for(m) if on else null

## A step toward being there (or not). Says whether there's anything left of it to see.
func step(there: bool, delta: float) -> bool:
	level = move_toward(level, 1.0 if there else 0.0, delta * FADE)
	tell("level", level)
	return there or level > 0.0

## Tell every coat, both its passes: where they stand, how their limbs lie (Held.mask).
func tell(what: StringName, value: Variant) -> void:
	_told[what] = value
	for c: ShaderMaterial in _coats.values():
		c.set_shader_parameter(what, value)
		(c.next_pass as ShaderMaterial).set_shader_parameter(what, value)

func _coat_for(m: MeshInstance3D) -> ShaderMaterial:
	var skin: Texture2D = null
	if m.mesh != null and m.mesh.get_surface_count() > 0:
		var own := m.get_active_material(0) as BaseMaterial3D
		if own != null and not own.vertex_color_use_as_albedo:
			skin = own.albedo_texture
	if not _coats.has(skin):
		var shape := ShaderMaterial.new()
		shape.shader = load("res://shaders/keeper_shape.gdshader")
		var tint := ShaderMaterial.new()
		tint.shader = load("res://shaders/keeper_outline.gdshader")
		tint.set_shader_parameter("tint", Color(color.r, color.g, color.b, TINT))
		if skin != null:
			tint.set_shader_parameter("skin", skin)
		tint.set_shader_parameter("painted", 0.0 if skin != null else 1.0)
		# After everything else that's see-through, so that the fog doesn't lie over them.
		shape.render_priority = 20
		tint.render_priority = 21
		shape.next_pass = tint
		_coats[skin] = shape
		for what: StringName in _told:
			shape.set_shader_parameter(what, _told[what])
			tint.set_shader_parameter(what, _told[what])
	return _coats[skin]
