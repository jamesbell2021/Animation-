class_name Ghost
extends RefCounted
## A keeper showing through whatever hides them, as if it was smoked glass just there: a
## coat laid over all of them (material_overlay), in two passes
## (shaders/keeper_ghost.gdshaderinc), a shadow with the colour that's theirs along its
## edges. It comes and goes over a moment.

## How fast it comes and goes, per second.
const FADE := 5.0
const NIGHT := 0.78
## In the fast game you have to find yourself at a glance.
const FAST := 1.35

var color := Color.WHITE
## How light it is about them: by day it's to be seen against sunlit slates, by night
## against dark ones. (Below 0: by the story's clock.)
var light := -1.0
var level := 0.0
var _coat: ShaderMaterial
var _tint: ShaderMaterial

func _init(p_color: Color, p_light: float = -1.0) -> void:
	color = p_color
	light = p_light
	_coat = ShaderMaterial.new()
	_coat.shader = load("res://shaders/keeper_shape.gdshader")
	_tint = ShaderMaterial.new()
	_tint.shader = load("res://shaders/keeper_outline.gdshader")
	_tint.set_shader_parameter("tint", color)
	# After everything else that's see-through, so that the fog doesn't lie over them.
	_coat.render_priority = 20
	_tint.render_priority = 21
	_coat.next_pass = _tint

## Put it over everything they're made of and hold, or take it off.
func wear(rig: Node3D, on: bool) -> void:
	if on:
		tell("light", light if light >= 0.0 else [1.05, 0.85, NIGHT, 0.9][Cycle.phase])
	for m: MeshInstance3D in rig.find_children("*", "MeshInstance3D", true, false):
		m.material_overlay = _coat if on else null

## A step toward being there (or not). Says whether there's anything left of it to see.
func step(there: bool, delta: float) -> bool:
	level = move_toward(level, 1.0 if there else 0.0, delta * FADE)
	tell("level", level)
	return there or level > 0.0

## Tell both its passes: where they stand, how their limbs lie (Held.mask).
func tell(what: StringName, value: Variant) -> void:
	_coat.set_shader_parameter(what, value)
	_tint.set_shader_parameter(what, value)
