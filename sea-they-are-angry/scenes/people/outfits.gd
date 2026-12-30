class_name Outfits
extends RefCounted
## What the people of Kirkhaven look like, so that nobody takes one of them for a keeper.
## Each has a body of their own (art/characters/folk_<id>.glb: person()), clothes and all.
## Where one's missing they borrow a keeper's model (Villagers.ROSTER, "model") and dress()
## makes it a townsperson's in three ways:
## - it repaints a copy of the model's texture part by part (the coat, the trousers, the
##   hair), keeping the shading that was baked into it;
## - it takes away the parts that are the keeper's own (the hat, a beard, the tools);
## - it adds a few plain shapes on the bones (a cap, a skirt, a book).
## The keepers' own meshes, textures and materials are never touched.

## Side of a repainted texture, in texels (the keepers' own are 1024).
const RES := 512
## How far past a triangle's edge its paint runs, in texels, so the seams don't show.
const BLEED := 2.5

## The parts a keeper's model is told apart into. A look paints or hides them by name.
## "coat" is whatever they wear on top, "trim" what is sewn or worn on its chest (pockets,
## the jumper in a coat's opening, a life jacket), "hem" what is sewn on at the hips,
## "kit" what hangs from the belt or a strap, "forearms" bare arms below a short sleeve.
## The order is the keepers' build's too (build_keepers.py PARTS): keep them the same.
const PARTS := ["", "skin", "forearms", "eyes", "brows", "hair", "bun", "braid", "beard", "hat",
	"collar", "trim", "hem", "buttons", "cuffs", "belt", "buckle", "kit", "tails", "boots", "soles",
	"coat", "trousers"]

const BLACK := Color(0.07, 0.07, 0.08)
const WHITE := Color(0.93, 0.93, 0.9)
const NAVY := Color(0.09, 0.12, 0.26)
const BRASS := Color(0.85, 0.66, 0.22)
const SEA_GREEN := Color(0.3, 0.47, 0.42)

## The seven looks, by Villagers id. Each is made for the model that person has in the
## roster; a part the model hasn't got is passed over.
## "paint": part -> its new colour, or [colour, shade]: how much of the part's painted
## light and dark to keep (1 all of it; less for pale cloth, or to rub out the shadow a
## hat or a beard left on the skin). "hide": parts taken off. "label": the name's tint.
## "props": shapes on bones, each [bone, shape, where, size, turn, colour] and, if wanted,
## a stretch along each axis: `where` is from the bone, in metres, with -Z forward and +X
## the person's right; `turn` in degrees.
##   "box": size is its width, height and depth. "ball": its three diameters.
##   "cyl": its bottom radius, height and top radius. "ring": its radius, thickness
##   and how deep it is against how wide (1 = round).
## "skirt": a skirt or coat tails that move with the legs: from and to (heights from the
## hips), wide (radius at the waist and at the hem), deep (front to back against side to
## side), colour, and "apron" for a white front.
## "cloak": the same, hung from the chest, over the "arc" of degrees round the back.
const LOOKS := {
	# The minister: a long black coat, a white band at the throat, a bare grey head.
	"baird": {
		"label": Color(0.86, 0.86, 0.9),
		"paint": {"coat": BLACK, "tails": BLACK, "cuffs": BLACK, "buttons": Color(0.16, 0.16, 0.17),
			"trousers": Color(0.09, 0.09, 0.1), "hair": Color(0.45, 0.45, 0.46), "brows": Color(0.45, 0.45, 0.46),
			"hem": BLACK, "skin": [Color(0.8, 0.6, 0.5), 0.6]},
		"hide": ["collar", "trim", "belt", "buckle"],
		"skirt": {"from": 0.0, "to": -0.42, "wide": Vector2(0.2, 0.25), "deep": 0.82, "colour": Color(0.14, 0.14, 0.15)},
		"props": [
			["neck", "cyl", Vector3(0.0, 0.1, 0.008), Vector3(0.064, 0.04, 0.06), Vector3.ZERO, WHITE],
			["hand.L", "box", Vector3(0.0, -0.1, -0.02), Vector3(0.034, 0.2, 0.15), Vector3.ZERO, Color(0.78, 0.64, 0.3)],
			["hand.L", "box", Vector3(0.022, -0.1, -0.017), Vector3(0.01, 0.215, 0.165), Vector3.ZERO, Color(0.05, 0.05, 0.06)],
			["hand.L", "box", Vector3(-0.022, -0.1, -0.017), Vector3(0.01, 0.215, 0.165), Vector3.ZERO, Color(0.05, 0.05, 0.06)],
			["hand.L", "box", Vector3(0.0, -0.1, 0.06), Vector3(0.05, 0.215, 0.012), Vector3.ZERO, Color(0.05, 0.05, 0.06)],
		],
	},
	# The chandler: a brown shop coat to the knee, a sea-green headscarf
	# (not the rust red it might have been: Mairi's own hair is auburn).
	"rennie": {
		"label": Color(0.9, 0.8, 0.62),
		"paint": {"coat": [Color(0.46, 0.3, 0.16), 0.6], "tails": Color(0.46, 0.3, 0.16), "trim": Color(0.4, 0.26, 0.14), "collar": Color(0.4, 0.26, 0.14),
			"cuffs": Color(0.4, 0.26, 0.14), "buttons": Color(0.2, 0.13, 0.07),
			"trousers": Color(0.2, 0.2, 0.23), "boots": Color(0.1, 0.09, 0.08), "hair": Color(0.3, 0.2, 0.12), "brows": Color(0.3, 0.2, 0.12)},
		"hide": ["braid", "kit", "hem"],
		"skirt": {"from": 0.02, "to": -0.4, "wide": Vector2(0.195, 0.25), "deep": 0.82, "colour": Color(0.46, 0.3, 0.16)},
		"props": [
			["head", "ball", Vector3(0.0, 0.088, 0.03), Vector3(0.185, 0.22, 0.2), Vector3.ZERO, SEA_GREEN],
			["head", "ball", Vector3(0.0, 0.0, 0.092), Vector3(0.13, 0.12, 0.06), Vector3(25.0, 0.0, 0.0), SEA_GREEN],
		],
	},
	# The engineer: a faded blue boiler suit, white ice-plant boots, a sandy beard.
	"coull": {
		"label": Color(0.62, 0.76, 1.0),
		"paint": {"coat": Color(0.15, 0.21, 0.34), "trousers": Color(0.15, 0.21, 0.34), "trim": Color(0.13, 0.18, 0.3),
			"cuffs": Color(0.13, 0.18, 0.3), "collar": Color(0.13, 0.18, 0.3), "hem": Color(0.13, 0.18, 0.3),
			"boots": Color(0.86, 0.86, 0.8), "beard": Color(0.74, 0.4, 0.14), "hair": Color(0.58, 0.31, 0.12), "brows": Color(0.6, 0.33, 0.12)},
		"hide": ["kit"],
		"props": [
			["head", "ball", Vector3(0.0, 0.158, 0.004), Vector3(0.205, 0.08, 0.25), Vector3(-7.0, 0.0, 0.0), Color(0.1, 0.1, 0.11)],
			["head", "box", Vector3(0.0, 0.136, -0.122), Vector3(0.14, 0.012, 0.08), Vector3(-12.0, 0.0, 0.0), Color(0.08, 0.08, 0.09)],
			["hips", "box", Vector3(0.17, -0.13, 0.07), Vector3(0.08, 0.2, 0.035), Vector3(0.0, 0.0, 6.0), Color(0.8, 0.16, 0.1)],
			["hips", "box", Vector3(-0.185, -0.12, -0.05), Vector3(0.022, 0.24, 0.035), Vector3.ZERO, Color(0.62, 0.64, 0.68)],
			["hips", "box", Vector3(-0.185, -0.25, -0.05), Vector3(0.024, 0.05, 0.07), Vector3.ZERO, Color(0.62, 0.64, 0.68)],
		],
	},
	# The publican: a wine-red jumper and skirt, a broad white apron, dark hair up.
	"duthie": {
		"label": Color(0.98, 0.78, 0.8),
		"paint": {"coat": Color(0.45, 0.1, 0.16), "tails": Color(0.45, 0.1, 0.16), "trim": Color(0.45, 0.1, 0.16), "collar": WHITE, "cuffs": WHITE,
			"trousers": Color(0.14, 0.13, 0.14), "boots": Color(0.08, 0.08, 0.08),
			"hair": Color(0.13, 0.1, 0.09), "bun": Color(0.13, 0.1, 0.09), "brows": Color(0.13, 0.1, 0.09)},
		"hide": ["braid", "hem", "kit"],
		"skirt": {"from": 0.02, "to": -0.46, "wide": Vector2(0.19, 0.29), "deep": 0.85, "colour": Color(0.36, 0.08, 0.13), "apron": WHITE},
		"props": [
			["head", "ball", Vector3(0.0, 0.1, 0.1), Vector3(0.09, 0.085, 0.085), Vector3.ZERO, Color(0.13, 0.1, 0.09)],
			["chest", "box", Vector3(0.0, -0.02, -0.125), Vector3(0.2, 0.24, 0.03), Vector3(4.0, 0.0, 0.0), WHITE],
			["hips", "box", Vector3(0.0, 0.01, 0.16), Vector3(0.18, 0.06, 0.03), Vector3.ZERO, WHITE],
			["hips", "box", Vector3(0.0, -0.08, 0.175), Vector3(0.07, 0.15, 0.02), Vector3(-8.0, 0.0, 0.0), WHITE],
		],
	},
	# The district nurse: a navy cape over a pale blue dress, a small white cap.
	"buchan": {
		"label": Color(0.75, 0.88, 1.0),
		"paint": {"coat": [Color(0.46, 0.57, 0.68), 0.5], "tails": Color(0.46, 0.57, 0.68), "trim": Color(0.46, 0.57, 0.68), "collar": WHITE, "cuffs": WHITE,
			"trousers": Color(0.13, 0.13, 0.16), "boots": Color(0.08, 0.08, 0.08),
			"hair": Color(0.68, 0.66, 0.62), "bun": Color(0.68, 0.66, 0.62), "brows": Color(0.5, 0.48, 0.45)},
		"hide": ["braid", "hem", "kit"],
		"skirt": {"from": 0.02, "to": -0.44, "wide": Vector2(0.19, 0.27), "deep": 0.85, "colour": Color(0.46, 0.57, 0.68)},
		"cloak": {"from": 0.2, "to": -0.5, "wide": Vector2(0.17, 0.27), "deep": 0.78, "arc": Vector2(196.0, 344.0), "back": 0.03, "colour": NAVY},
		"props": [
			["neck", "cyl", Vector3(0.0, 0.055, 0.012), Vector3(0.098, 0.05, 0.074), Vector3.ZERO, NAVY],
			["head", "cyl", Vector3(0.0, 0.19, 0.01), Vector3(0.078, 0.048, 0.07), Vector3(-8.0, 0.0, 0.0), WHITE],
		],
	},
	# The harbour master: a navy uniform coat with brass buttons, a white-topped cap.
	"geddes": {
		"label": Color(0.7, 0.76, 1.0),
		"paint": {"coat": NAVY, "tails": NAVY, "hem": NAVY, "cuffs": NAVY,
			"trousers": Color(0.07, 0.08, 0.13), "hair": Color(0.5, 0.5, 0.5), "beard": Color(0.6, 0.6, 0.58), "brows": Color(0.4, 0.4, 0.4)},
		"hide": ["trim", "belt", "buckle", "collar"],
		"props": [
			["head", "cyl", Vector3(0.0, 0.158, 0.0), Vector3(0.093, 0.044, 0.095), Vector3(-5.0, 0.0, 0.0), Color(0.06, 0.07, 0.12)],
			["head", "cyl", Vector3(0.0, 0.197, 0.004), Vector3(0.097, 0.04, 0.128), Vector3(-5.0, 0.0, 0.0), WHITE],
			["head", "box", Vector3(0.0, 0.14, -0.118), Vector3(0.15, 0.012, 0.08), Vector3(-14.0, 0.0, 0.0), Color(0.04, 0.04, 0.05)],
			["head", "box", Vector3(0.0, 0.163, -0.097), Vector3(0.036, 0.03, 0.012), Vector3.ZERO, BRASS],
			["chest", "box", Vector3(0.04, 0.05, -0.142), Vector3(0.024, 0.024, 0.014), Vector3.ZERO, BRASS],
			["chest", "box", Vector3(-0.04, 0.05, -0.142), Vector3(0.024, 0.024, 0.014), Vector3.ZERO, BRASS],
			["chest", "box", Vector3(0.04, -0.05, -0.14), Vector3(0.024, 0.024, 0.014), Vector3.ZERO, BRASS],
			["chest", "box", Vector3(-0.04, -0.05, -0.14), Vector3(0.024, 0.024, 0.014), Vector3.ZERO, BRASS],
			["neck", "cyl", Vector3(0.0, 0.085, 0.008), Vector3(0.066, 0.05, 0.062), Vector3.ZERO, WHITE],
		],
	},
	# The net-mender: a cream Aran jumper, a dark flat cap, a white beard, twine in a coil.
	"main": {
		"label": Color(1.0, 0.95, 0.8),
		"paint": {"coat": [Color(0.87, 0.82, 0.68), 0.7], "trim": Color(0.87, 0.82, 0.68), "hem": Color(0.82, 0.77, 0.63), "cuffs": Color(0.82, 0.77, 0.63), "collar": Color(0.82, 0.77, 0.63),
			"trousers": Color(0.24, 0.2, 0.17), "beard": Color(0.84, 0.84, 0.82), "hair": Color(0.66, 0.66, 0.65), "brows": Color(0.7, 0.7, 0.68)},
		"hide": ["hat", "kit", "buttons"],
		"props": [
			["head", "ball", Vector3(0.0, 0.158, 0.004), Vector3(0.205, 0.08, 0.25), Vector3(-7.0, 0.0, 0.0), Color(0.14, 0.14, 0.16)],
			["head", "box", Vector3(0.0, 0.136, -0.12), Vector3(0.14, 0.012, 0.08), Vector3(-12.0, 0.0, 0.0), Color(0.12, 0.12, 0.14)],
			["chest", "ring", Vector3(0.02, -0.02, 0.0), Vector3(0.22, 0.04, 0.74), Vector3(0.0, 0.0, -52.0), Color(0.62, 0.48, 0.27)],
			["chest", "ring", Vector3(0.04, -0.04, 0.0), Vector3(0.235, 0.03, 0.74), Vector3(0.0, 0.0, -45.0), Color(0.45, 0.33, 0.17)],
		],
	},
	# Dod Wiseman, the Mary Ann's skipper (not one of the seven: the Escape's helmsman):
	# yellow oilskins and a sou'wester over a navy gansey, a grey beard. He borrows
	# Hamish's model ("model", as the seven have theirs in Villagers.ROSTER).
	"wiseman": {
		"model": 1,
		"label": Color(1.0, 0.9, 0.5),
		"paint": {"coat": [Color(0.86, 0.66, 0.12), 0.75], "tails": Color(0.86, 0.66, 0.12), "trim": Color(0.8, 0.6, 0.1), "cuffs": Color(0.8, 0.6, 0.1),
			"hem": Color(0.8, 0.6, 0.1), "buttons": Color(0.3, 0.22, 0.05), "collar": NAVY, "trousers": [Color(0.84, 0.64, 0.12), 0.7], "boots": Color(0.08, 0.08, 0.09), "hat": Color(0.86, 0.66, 0.12),
			"beard": Color(0.62, 0.62, 0.6), "hair": Color(0.55, 0.55, 0.54), "brows": Color(0.5, 0.5, 0.5)},
		"hide": ["kit"],
		"props": [
			["head", "ball", Vector3(0.0, 0.128, 0.012), Vector3(0.2, 0.17, 0.245), Vector3.ZERO, Color(0.86, 0.66, 0.12)],
			["head", "cyl", Vector3(0.0, 0.118, 0.03), Vector3(0.16, 0.014, 0.125), Vector3(-14.0, 0.0, 0.0), Color(0.8, 0.6, 0.1), Vector3(1.0, 1.0, 1.25)],
		],
	},
}

# What is known of each keeper's model, by model name (found once).
static var _bases := {}
# The repainted textures and the meshes with parts taken off, by villager id.
static var _textures := {}
static var _meshes := {}
static var _prop_meshes := {}
static var _cloth: StandardMaterial3D
static var _cloth_open: StandardMaterial3D

const OWN := "folk_"

## A villager (or Dod Wiseman) by id: their own body, or a keeper's to be dressed as them.
## Put it in the tree, then call dress().
static func person(id: String) -> CharacterRig:
	if ResourceLoader.exists(CharacterRig.DIR % (OWN + id)):
		var own := CharacterRig.create(OWN + id)
		if own != null:
			return own
	var look: Dictionary = LOOKS.get(id, {})
	return CharacterRig.create(Players.MODELS[int(look.get("model", Villagers.who(id).get("model", 0))) % Players.MODELS.size()])

## Give a villager's rig the look that goes with their id. The rig must be in the tree.
## (One with a body of its own came dressed.)
static func dress(rig: CharacterRig, id: String) -> void:
	if rig == null or rig.mesh == null or rig.skeleton == null or not LOOKS.has(id) or rig.model.begins_with(OWN):
		return
	var look: Dictionary = LOOKS[id]
	var model: String = Players.MODELS[int(look.get("model", Villagers.who(id).get("model", 0))) % Players.MODELS.size()]
	var key := id + "/" + model
	var base := _base(model, rig)
	if not base.is_empty():
		if not _textures.has(key):
			_textures[key] = _repaint(base, look.get("paint", {}))
			_meshes[key] = _cut(base, look.get("hide", []))
		var tex: Texture2D = _textures[key]
		if tex != null and rig.material != null:
			# A material of this villager's own: the keepers' is left as it was.
			var mat := rig.material.duplicate() as StandardMaterial3D
			mat.albedo_texture = tex
			rig.material = mat
			rig.mesh.material_override = mat
		var cut: ArrayMesh = _meshes[key]
		if cut != null:
			rig.mesh.mesh = cut
	_add_skirt(rig, key, look.get("skirt", {}))
	_add_cloak(rig, key, look.get("cloak", {}))
	_add_props(rig, key, look.get("props", []))

# A body's whole mesh, and the same without what's carried, by model.
static var _whole := {}
static var _bare := {}

## What one of them carries as part of their own body (Mr Baird's bible): there, or not.
static func carrying(rig: CharacterRig, yes: bool) -> void:
	if rig == null or rig.mesh == null or not rig.model.begins_with(OWN):
		return
	if not _whole.has(rig.model):
		_whole[rig.model] = rig.mesh.mesh
		var arrays := (rig.mesh.mesh as ArrayMesh).surface_get_arrays(0)
		var uv2: Variant = arrays[Mesh.ARRAY_TEX_UV2]
		if uv2 is PackedVector2Array:
			_bare[rig.model] = _cut({"arrays": arrays, "tri_part": _tell_parts(uv2, arrays[Mesh.ARRAY_INDEX])}, ["kit"])
	var want: Mesh = _whole[rig.model] if yes or _bare.get(rig.model) == null else _bare[rig.model]
	if rig.mesh.mesh != want:
		rig.mesh.mesh = want

## What a keeper somebody's playing can put on over what they came in (Settings), as a look
## of its own on whichever model they are. "knit": the parts with a pattern worked in them.
const WORN := {
	# Dougie Duthie's: navy wool, close knitted, no buttons to catch in a net.
	"gansey": {
		"paint": {"coat": [Color(0.13, 0.20, 0.44), 0.75], "trim": [Color(0.13, 0.20, 0.44), 0.75], "tails": [Color(0.12, 0.18, 0.40), 0.75],
			"hem": [Color(0.11, 0.17, 0.38), 0.75], "cuffs": [Color(0.11, 0.17, 0.38), 0.75], "collar": [Color(0.11, 0.17, 0.38), 0.75]},
		"hide": ["buttons"],
		"knit": ["coat", "trim", "tails", "hem", "cuffs", "collar"],
	},
}

static func wear(rig: CharacterRig, what: String, model: String) -> void:
	if rig == null or rig.mesh == null or rig.material == null or not WORN.has(what):
		return
	if _change(rig, what + "_" + model):
		return
	var look: Dictionary = WORN[what]
	var key := "worn_" + what + "/" + model
	var base := _base(model, rig)
	if base.is_empty():
		return
	if not _textures.has(key):
		_textures[key] = _repaint(base, look.get("paint", {}), look.get("knit", []))
		_meshes[key] = _cut(base, look.get("hide", []))
	var next := rig.material.next_pass
	var mat := rig.material.duplicate() as StandardMaterial3D
	mat.albedo_texture = _textures[key]
	mat.next_pass = next
	rig.material = mat
	rig.mesh.material_override = mat
	if _meshes[key] != null:
		rig.mesh.mesh = _meshes[key]

# Into a body made with it on (art/characters/gansey_<keeper>.glb: the same bones), if
# there is one.
static func _change(rig: CharacterRig, to: String) -> bool:
	if not ResourceLoader.exists(CharacterRig.DIR % to):
		return false
	var scene := load(CharacterRig.DIR % to) as PackedScene
	var inst: Node = scene.instantiate() if scene != null else null
	if inst == null:
		return false
	var found := inst.find_children("*", "MeshInstance3D", true, false)
	var skels := inst.find_children("*", "Skeleton3D", true, false)
	var ok := not found.is_empty() and not skels.is_empty() and (skels[0] as Skeleton3D).get_bone_count() == rig.skeleton.get_bone_count()
	if ok:
		var from := found[0] as MeshInstance3D
		var src := from.get_active_material(0) as StandardMaterial3D
		rig.mesh.mesh = from.mesh
		rig.mesh.skin = from.skin
		rig.throw_as(to)
		if src != null:
			var mat := src.duplicate() as StandardMaterial3D
			mat.roughness = rig.material.roughness
			mat.next_pass = rig.material.next_pass
			rig.material = mat
			rig.mesh.material_override = mat
		rig.worn = to
	inst.free()
	return ok

## The coats somebody can choose between, by the number kept with the profile ("coat"):
## the Board's blue, the oilskin a hard sea earns, and Dougie Duthie's gansey.
const COATS := ["The Board's blue", "Oilskin", "Dougie's gansey"]
const OILSKIN := Color(1.12, 1.0, 0.62)

static func coats() -> Array:
	var out := [0]
	if SaveSys.unlocked("coat"):
		out.append(1)
	if Finds.prize("star"):
		out.append(2)
	return out

## Put on whichever they've chosen (if it's still theirs to wear).
static func wear_choice(rig: CharacterRig, model: String) -> void:
	var c := int(SaveSys.choice("coat", 0))
	if rig == null or not coats().has(c):
		return
	if c == 1:
		rig.tint(OILSKIN)
	elif c == 2:
		wear(rig, "gansey", model)

## The tint for a villager's name: a pale shade of what they wear.
static func label_colour(id: String) -> Color:
	var c: Color = (LOOKS.get(id, {}) as Dictionary).get("label", Color(0.95, 0.9, 0.75))
	return Color(c.r, c.g, c.b, 0.85)

# ---- telling a keeper's model apart ----

# Everything dress() needs to know about a model: its mesh arrays, which part each
# triangle and each texel belongs to, and how bright each part is painted.
static func _base(model: String, rig: CharacterRig) -> Dictionary:
	if _bases.has(model):
		return _bases[model]
	var out := {}
	_bases[model] = out
	var mesh := rig.mesh.mesh as ArrayMesh
	if mesh == null or mesh.get_surface_count() != 1 or rig.material == null or rig.material.albedo_texture == null:
		return out
	var img := rig.material.albedo_texture.get_image()
	if img == null or img.is_empty():
		return out
	if img.is_compressed() and img.decompress() != OK:
		return out
	img.clear_mipmaps()
	img.convert(Image.FORMAT_RGB8)
	while img.get_width() >= RES * 2 and img.get_height() >= RES * 2:
		img.shrink_x2()
	if img.get_width() != RES or img.get_height() != RES:
		img.resize(RES, RES, Image.INTERPOLATE_BILINEAR)
	var arrays := mesh.surface_get_arrays(0)
	if arrays.size() <= Mesh.ARRAY_INDEX:
		return out
	for need: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS, Mesh.ARRAY_INDEX]:
		if arrays[need] == null:
			return out
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var uv2: Variant = arrays[Mesh.ARRAY_TEX_UV2]
	if not (uv2 is PackedVector2Array) or (uv2 as PackedVector2Array).size() != verts.size():
		return out
	var tri_part := _tell_parts(uv2, idx)
	# How bright each part is painted, to keep its shading under a new colour.
	var total := PackedFloat32Array()
	var count := PackedInt32Array()
	total.resize(PARTS.size())
	count.resize(PARTS.size())
	for t in tri_part.size():
		var c := _sample(img, (uvs[idx[t * 3]] + uvs[idx[t * 3 + 1]] + uvs[idx[t * 3 + 2]]) / 3.0)
		total[tri_part[t]] += c.v * 255.0
		count[tri_part[t]] += 1
	var bright := PackedFloat32Array()
	bright.resize(PARTS.size())
	for p in PARTS.size():
		bright[p] = maxf(4.0, total[p] / float(count[p])) if count[p] > 0 else 0.0
	out["arrays"] = arrays
	out["tri_part"] = tri_part
	out["bright"] = bright
	out["pixels"] = img.get_data()
	out["map"] = _raster(uvs, idx, tri_part)
	return out

static func _sample(img: Image, uv: Vector2) -> Color:
	return img.get_pixel(clampi(int(uv.x * RES), 0, RES - 1), clampi(int(uv.y * RES), 0, RES - 1))

# The part (an index into PARTS) of every triangle. The keepers' build writes it into the
# mesh's second UV channel (art/source/characters/build_keepers.py, join_pieces): every
# vertex of a piece carries (part + 0.5) / 32 in UV2.x.
static func _tell_parts(uv2: PackedVector2Array, idx: PackedInt32Array) -> PackedByteArray:
	var tri_part := PackedByteArray()
	tri_part.resize(idx.size() / 3)
	for t in tri_part.size():
		tri_part[t] = clampi(int(uv2[idx[t * 3]].x * 32.0), 0, PARTS.size() - 1)
	return tri_part

# Which part each texel of the texture belongs to: every triangle drawn into a map by
# its texture coordinates, a little past its edges.
static func _raster(uvs: PackedVector2Array, idx: PackedInt32Array, tri_part: PackedByteArray) -> PackedByteArray:
	var map := PackedByteArray()
	map.resize(RES * RES)
	var sure := PackedByteArray()
	sure.resize(RES * RES)
	for t in tri_part.size():
		var part := tri_part[t]
		if part == 0:
			continue
		var a := uvs[idx[t * 3]] * RES
		var b := uvs[idx[t * 3 + 1]] * RES
		var c := uvs[idx[t * 3 + 2]] * RES
		var area := (b - a).cross(c - a)
		if absf(area) < 0.0001:
			continue
		if area < 0.0:
			var swap := b
			b = c
			c = swap
		var ab := (b - a) / maxf((b - a).length(), 0.0001)
		var bc := (c - b) / maxf((c - b).length(), 0.0001)
		var ca := (a - c) / maxf((a - c).length(), 0.0001)
		var x0 := maxi(0, floori(minf(a.x, minf(b.x, c.x)) - BLEED))
		var x1 := mini(RES - 1, ceili(maxf(a.x, maxf(b.x, c.x)) + BLEED))
		var y0 := maxi(0, floori(minf(a.y, minf(b.y, c.y)) - BLEED))
		var y1 := mini(RES - 1, ceili(maxf(a.y, maxf(b.y, c.y)) + BLEED))
		for y in range(y0, y1 + 1):
			var py := y + 0.5
			for x in range(x0, x1 + 1):
				var px := x + 0.5
				# Distances inside each edge, in texels.
				var d0 := ab.x * (py - a.y) - ab.y * (px - a.x)
				if d0 < -BLEED:
					continue
				var d1 := bc.x * (py - b.y) - bc.y * (px - b.x)
				if d1 < -BLEED:
					continue
				var d2 := ca.x * (py - c.y) - ca.y * (px - c.x)
				if d2 < -BLEED:
					continue
				var k := y * RES + x
				if d0 >= 0.0 and d1 >= 0.0 and d2 >= 0.0:
					map[k] = part
					sure[k] = 1
				elif sure[k] == 0:
					map[k] = part
	return map

# ---- the three ways of dressing ----

# A copy of the model's texture with the named parts in new colours. Each texel keeps
# its shade: how bright it was against the rest of its part.
static func _repaint(base: Dictionary, paint: Dictionary, knit: Array = []) -> ImageTexture:
	var map: PackedByteArray = base["map"]
	var bright: PackedFloat32Array = base["bright"]
	var pixels: PackedByteArray = (base["pixels"] as PackedByteArray).duplicate()
	# For each part: whether it is painted, and its new colour as so much for each step
	# of the old brightness (r, g, b) on top of so much flat.
	var on := PackedByteArray()
	var gain := PackedVector3Array()
	var flat := PackedVector3Array()
	on.resize(PARTS.size())
	gain.resize(PARTS.size())
	flat.resize(PARTS.size())
	var wool := PackedByteArray()
	wool.resize(PARTS.size())
	for part: String in knit:
		wool[PARTS.find(part)] = 1
	for part: String in paint:
		var p := PARTS.find(part)
		if p < 1 or bright[p] <= 0.0:
			continue
		var spec: Variant = paint[part]
		var c: Color = spec[0] if spec is Array else spec
		var shade: float = spec[1] if spec is Array else 1.0
		var full := Vector3(c.r, c.g, c.b) * 255.0
		on[p] = 1
		gain[p] = full * shade / bright[p]
		flat[p] = full * (1.0 - shade)
	for k in map.size():
		var p := map[k]
		if on[p] == 0:
			continue
		var o := k * 3
		var c := gain[p] * float(maxi(pixels[o], maxi(pixels[o + 1], pixels[o + 2]))) + flat[p]
		if wool[p] == 1:
			c *= _knit(k % RES, k / RES)
		pixels[o] = mini(255, int(c.x))
		pixels[o + 1] = mini(255, int(c.y))
		pixels[o + 2] = mini(255, int(c.z))
	var img := Image.create_from_data(RES, RES, false, Image.FORMAT_RGB8, pixels)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

# How light the wool is at a texel: ribs, and a net of diamonds worked over them.
static func _knit(x: int, y: int) -> float:
	var rib := 0.10 * cos(float(x) * TAU / 6.0) * (0.6 + 0.4 * cos(float(y) * TAU / 4.0))
	var a := absf(fposmod(float(x + y) / 30.0, 1.0) - 0.5) * 2.0
	var b := absf(fposmod(float(x - y) / 30.0, 1.0) - 0.5) * 2.0
	return 0.96 + rib + 0.42 * smoothstep(0.80, 0.95, maxf(a, b))

# The model's mesh without the named parts (the same vertices, fewer triangles).
static func _cut(base: Dictionary, hide: Array) -> ArrayMesh:
	var gone := PackedByteArray()
	gone.resize(PARTS.size())
	var any := false
	for part: String in hide:
		var p := PARTS.find(part)
		if p > 0:
			gone[p] = 1
			any = true
	if not any:
		return null
	var arrays: Array = (base["arrays"] as Array).duplicate()
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var tri_part: PackedByteArray = base["tri_part"]
	var kept := PackedInt32Array()
	for t in tri_part.size():
		if gone[tri_part[t]] == 0:
			kept.append(idx[t * 3])
			kept.append(idx[t * 3 + 1])
			kept.append(idx[t * 3 + 2])
	arrays[Mesh.ARRAY_INDEX] = kept
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

static func _material(open: bool) -> StandardMaterial3D:
	if _cloth == null:
		_cloth = StandardMaterial3D.new()
		_cloth.vertex_color_use_as_albedo = true
		_cloth.vertex_color_is_srgb = true
		_cloth.roughness = 0.9
		_cloth_open = _cloth.duplicate()
		_cloth_open.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _cloth_open if open else _cloth

# The shapes of a look, one mesh for each bone they hang on.
static func _add_props(rig: CharacterRig, key: String, props: Array) -> void:
	var by_bone := {}
	for p: Array in props:
		if not rig.has_bone(p[0]):
			continue
		if not by_bone.has(p[0]):
			by_bone[p[0]] = []
		by_bone[p[0]].append(p)
	for bone: String in by_bone:
		var k := key + "/" + bone
		if not _prop_meshes.has(k):
			_prop_meshes[k] = _shapes(by_bone[bone])
		var mi := MeshInstance3D.new()
		mi.name = "Outfit_" + bone.replace(".", "_")
		mi.mesh = _prop_meshes[k]
		mi.material_override = _material(false)
		rig.attach_aligned(bone, mi)

# One mesh out of a few plain shapes, coloured by vertex.
static func _shapes(list: Array) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var idx := PackedInt32Array()
	for s: Array in list:
		var size: Vector3 = s[3]
		var turn: Vector3 = s[4]
		var turned := Basis.from_euler(Vector3(deg_to_rad(turn.x), deg_to_rad(turn.y), deg_to_rad(turn.z)))
		var prim: PrimitiveMesh
		match String(s[1]):
			"box":
				var box := BoxMesh.new()
				box.size = size
				prim = box
			"cyl":
				var cyl := CylinderMesh.new()
				cyl.bottom_radius = size.x
				cyl.height = size.y
				cyl.top_radius = size.z
				cyl.radial_segments = 14
				cyl.rings = 1
				prim = cyl
			"ring":
				var ring := TorusMesh.new()
				ring.inner_radius = size.x - size.y
				ring.outer_radius = size.x + size.y
				ring.rings = 18
				ring.ring_segments = 6
				prim = ring
				turned = turned * Basis.from_scale(Vector3(1.0, 1.0, size.z))
			_:
				var ball := SphereMesh.new()
				ball.radius = 0.5
				ball.height = 1.0
				ball.radial_segments = 14
				ball.rings = 7
				prim = ball
				turned = turned * Basis.from_scale(size)
		if s.size() > 6:
			turned = turned * Basis.from_scale(s[6])
		var a := prim.get_mesh_arrays()
		var from := verts.size()
		var turn_normals := turned.inverse().transposed()
		for v: Vector3 in a[Mesh.ARRAY_VERTEX]:
			verts.append(turned * v + (s[2] as Vector3))
			colours.append(s[5])
		for n: Vector3 in a[Mesh.ARRAY_NORMAL]:
			normals.append((turn_normals * n).normalized())
		for i: int in a[Mesh.ARRAY_INDEX]:
			idx.append(from + i)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

# A skirt (or the tails of a long coat) hung from the hips, that drapes over the legs
# (OutfitDrape); and a cloak down the back, that hangs from the shoulders.
static func _add_skirt(rig: CharacterRig, key: String, spec: Dictionary) -> void:
	if spec.is_empty() or not rig.has_bone("hips"):
		return
	if not _prop_meshes.has(key + "/skirt"):
		_prop_meshes[key + "/skirt"] = _band_mesh(spec)
	var mi := OutfitDrape.new()
	mi.name = "Outfit_skirt"
	mi.mesh = _prop_meshes[key + "/skirt"]
	rig.attach_aligned("hips", mi)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/drape.gdshader")
	mat.set_shader_parameter("top_y", float(spec["from"]))
	mat.set_shader_parameter("long", float(spec["from"]) - float(spec["to"]))
	mi.setup(rig, mat)

static func _add_cloak(rig: CharacterRig, key: String, spec: Dictionary) -> void:
	if spec.is_empty() or not rig.has_bone("chest"):
		return
	if not _prop_meshes.has(key + "/cloak"):
		_prop_meshes[key + "/cloak"] = _band_mesh(spec)
	var mi := MeshInstance3D.new()
	mi.name = "Outfit_cloak"
	mi.mesh = _prop_meshes[key + "/cloak"]
	mi.material_override = _material(true)
	rig.attach_aligned("chest", mi)

static func _band_mesh(spec: Dictionary) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var arc: Vector2 = spec.get("arc", Vector2(0.0, 360.0))
	var count := _band(st, spec, deg_to_rad(arc.x), deg_to_rad(arc.y), 0.0, 1.0, 0.0, spec.get("colour", Color.GRAY), 0)
	if spec.has("apron"):
		# The apron: the front of the skirt again, a finger's width proud of it.
		_band(st, spec, deg_to_rad(28.0), deg_to_rad(152.0), 0.05, 0.9, 0.014, spec["apron"], count)
	st.generate_normals()
	return st.commit()

# Part of a skirt: round from angle a0 to a1 (the front, -Z, is a quarter turn), down from
# t0 to t1 of its length, `proud` metres outside it, falling in folds that deepen to the
# hem. `from` is how many points are there already; gives how many there are now.
static func _band(st: SurfaceTool, spec: Dictionary, a0: float, a1: float, t0: float, t1: float, proud: float, colour: Color, from: int) -> int:
	var rows := 9
	var segs := maxi(8, int((a1 - a0) / TAU * 48.0))
	var wide: Vector2 = spec.get("wide", Vector2(0.19, 0.27))
	var deep := float(spec.get("deep", 0.85))
	for r in rows:
		var t := lerpf(t0, t1, float(r) / float(rows - 1))
		for s in segs + 1:
			var ang := lerpf(a0, a1, float(s) / float(segs))
			# Gathered in at the waist, then widening to the hem.
			var fold := sin(ang * 12.0) * 0.007 * t + sin(ang * 5.0 + 1.0) * 0.006 * t
			var radius: float = lerpf(wide.x, wide.y, t) * (0.86 if t <= 0.0 else 1.0) + proud + fold
			var shade := 1.0 + fold * 14.0 - 0.12 * t
			st.set_smooth_group(0)
			st.set_color(Color(colour.r * shade, colour.g * shade, colour.b * shade))
			st.add_vertex(Vector3(cos(ang) * radius, lerpf(float(spec["from"]), float(spec["to"]), t), -sin(ang) * radius * deep + float(spec.get("back", 0.01))))
	for r in rows - 1:
		for s in segs:
			var a := from + r * (segs + 1) + s
			var b := a + segs + 1
			for i in [a, a + 1, b, a + 1, b + 1, b]:
				st.add_index(i)
	return from + rows * (segs + 1)
