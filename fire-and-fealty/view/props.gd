class_name Props
extends RefCounted
## The paint on the small things: dice, missiles, wound beads, and the paint pots at the edge of the table.
## The figures are painted by Miniature.

## Squares of textures/paint.png, in order.
enum { ENAMEL, MAIL, PLATE, CLOTH, LEATHER, WOOD, FACE, BEARD, FLOCK, HIDE, HAIR, QUILT, DARK, LEAD }

static var _material: ShaderMaterial


static func material() -> ShaderMaterial:
	if not _material:
		_material = ShaderMaterial.new()
		_material.shader = load("res://shaders/ps1.gdshader")
		MeshKit.dress(_material, "res://textures/paint.png", 8)
		_material.set_shader_parameter("tint", Color(1.12, 1.12, 1.12))
	return _material
