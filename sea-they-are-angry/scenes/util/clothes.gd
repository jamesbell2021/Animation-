class_name Clothes
## What people have on, as cloth: every keeper, villager and man-shaped creature is drawn with
## shaders/person.gdshader (the horde's crowd with mob.gdshader), and this finds what goes in
## it: the model's own colours and folds, which cloth each part of it is, and the cloths.
##
## The maps (<model>.png) and how big each model's texture is (wide.json) are made by
## art/source/characters/cloth_masks.py; the cloths by art/source/textures/build_cloth.py.

const MAP := "res://art/textures/cloth/%s.png"
const WIDE := "res://art/textures/cloth/wide.json"
const STUFFS := "res://art/textures/cloth/fabrics.jpg"

# Kept once they're loaded: somebody's always dressed.
static var _wide := {}
static var _stuffs: TextureLayered

## What `model` is drawn with, from the material it came in.
static func of(model: String, came_in: Material) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/person.gdshader")
	var own := came_in as BaseMaterial3D
	if own != null:
		m.set_shader_parameter("albedo_tex", own.albedo_texture)
		if own.normal_texture != null:
			m.set_shader_parameter("normal_tex", own.normal_texture)
		# How wet or dry it is, unless its own texture says so part by part.
		if own.roughness_texture != null:
			m.set_shader_parameter("rough_tex", own.roughness_texture)
			m.set_shader_parameter("rough_own", 1.0)
			m.set_shader_parameter("rough_most", 1.0)
	lay_on(m, model)
	return m

## Puts the cloth of `model`'s clothes on a material (person.gdshader's or mob.gdshader's).
## False if nothing's known of them: it's drawn as it's painted.
static func lay_on(m: ShaderMaterial, model: String) -> bool:
	if _wide.is_empty():
		var read: Variant = JSON.parse_string(FileAccess.get_file_as_string(WIDE)) if FileAccess.file_exists(WIDE) else null
		_wide = read if read is Dictionary else {"": 0.0}
	var map := MAP % model
	if not _wide.has(model) or not ResourceLoader.exists(map) or not ResourceLoader.exists(STUFFS):
		return false
	if _stuffs == null:
		_stuffs = load(STUFFS)
	var tex := load(map) as Texture2D
	m.set_shader_parameter("fabrics", _stuffs)
	m.set_shader_parameter("cloth_tex", tex)
	m.set_shader_parameter("worn_tex", tex)
	m.set_shader_parameter("cloth_wide", float(_wide[model]))
	return true

## The picture somebody's colours are in, and the one with their folds.
static func paint(m: ShaderMaterial) -> Texture2D:
	return m.get_shader_parameter("albedo_tex") as Texture2D if m != null else null

static func folds(m: ShaderMaterial) -> Texture2D:
	return m.get_shader_parameter("normal_tex") as Texture2D if m != null else null
