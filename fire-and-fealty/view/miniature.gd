class_name Miniature
extends MeshInstance3D
## One painted casting. Give it a figure and it finds the sculpt, mixes that figure's paints and puts them on.
##
## The sculpts (figures/*.glb) are shared by everyone in the same pose. What tells Ben from Otto is the paint: each
## Miniature has its own material, with the side's colours, his hair and hose, and a knight's arms poured in.

## How many poses there are of each type. A name always gets the same one.
const POSES := {
	"knight": 2, "squire": 2, "sergeant": 2, "halberdier": 3, "billman": 3, "spearman": 3, "crossbowman": 3, "shortbowman": 2,
	"gunner": 1, "peasant": 6, "dog": 2}
## People who were sculpted as themselves.
const LIKENESS := {
	"Peg Powder": "gunner_2", "Farmer": "peasant_1", "Baker": "peasant_2", "Gam": "peasant_3", "Smith": "peasant_4",
	"Cedric": "peasant_5", "Wulf": "peasant_5", "Carpenter": "peasant_6", "Radult": "peasant_6", "Salter": "peasant_2"}
const HURT_LIKENESS := {"Peg Powder": "gunner_wp", "Gam": "peasant_wg"}
const ENGINES := ["ram", "bombard", "trebuchet", "horse"]

const HERALDRY := {
	"Sir Gaston": 7, "Sir Roland": 0, "Sir Clugney": 9, "Sir Conrad": 13, "Sir Richard": 14, "Sir Gilbert": 1,
	"Sir Alain": 2, "Sir Gunter": 3, "Sir Jacques": 8, "Sir James": 5, "Sir John": 12, "Sir Peter": 4, "Sir Piers": 6,
	"Sir Roger": 11, "Sir Thomas": 10, "Sir William": 15}

# The paint rack. Alpha is how metallic a paint is.
const SKINS := [Color(0.86, 0.6, 0.44, 0), Color(0.9, 0.66, 0.5, 0), Color(0.78, 0.52, 0.36, 0), Color(0.56, 0.35, 0.23, 0)]
const HAIRS := [Color(0.35, 0.2, 0.1, 0), Color(0.7, 0.48, 0.2, 0), Color(0.14, 0.1, 0.09, 0), Color(0.5, 0.22, 0.08, 0), Color(0.62, 0.6, 0.57, 0)]
const HOSE := [Color(0.78, 0.68, 0.46, 0), Color(0.36, 0.24, 0.16, 0), Color(0.32, 0.33, 0.36, 0), Color(0.6, 0.55, 0.45, 0)]
const SMOCKS := [Color(0.55, 0.45, 0.28, 0), Color(0.62, 0.57, 0.46, 0), Color(0.44, 0.36, 0.27, 0), Color(0.5, 0.5, 0.42, 0)]
const HIDES := [Color(0.45, 0.25, 0.13, 0), Color(0.33, 0.21, 0.13, 0), Color(0.72, 0.68, 0.62, 0), Color(0.25, 0.225, 0.22, 0), Color(0.6, 0.4, 0.21, 0)]
const MANES := [Color(0.12, 0.09, 0.08, 0), Color(0.1, 0.08, 0.07, 0), Color(0.85, 0.82, 0.76, 0), Color(0.09, 0.08, 0.08, 0), Color(0.86, 0.76, 0.55, 0)]
const SIDES := {
	"red": {"main": Color(0.74, 0.1, 0.08, 0), "dark": Color(0.42, 0.05, 0.07, 0), "trim": Color(0.93, 0.7, 0.22, 0), "rim": Color(0.8, 0.12, 0.1, 0)},
	"blue": {"main": Color(0.13, 0.25, 0.62, 0), "dark": Color(0.09, 0.13, 0.36, 0), "trim": Color(0.86, 0.87, 0.84, 0), "rim": Color(0.14, 0.3, 0.78, 0)}}

static var _sculpts := {}
static var _charges: Texture2DArray
static var _numbers := {}      # "type:name" -> place in the roster
static var _to_unpack: Array[String] = []

var sculpt := ""

var _paint := ShaderMaterial.new()
var _ladder: MeshInstance3D
var _is := []


func _init() -> void:
	_paint.shader = load("res://shaders/miniature.gdshader")
	material_override = _paint
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func become(u: Unit) -> void:
	cast(u.type, u.name, u.side, u.mounted, u.ladder, u.wounded)


## `what` is a figure type, or "horse" for one that has lost its rider.
func cast(what: String, who: String, side: String, mounted := false, ladder := false, wounded := false) -> void:
	var now := [what, who, side, mounted, ladder, wounded]
	if now == _is:
		return
	_is = now
	wear(pose_of(what, who, mounted, wounded), what, who, side)
	_shoulder(ladder and not mounted, wounded)


## One particular sculpt, painted for this figure.
func wear(pose: String, what: String, who: String, side: String) -> void:
	sculpt = pose
	mesh = _unpack(pose)
	_dip(_paint, pose)
	_paint.set_shader_parameter("pots", _mix(what, who, side))
	_paint.set_shader_parameter("charges", _heraldry())
	_paint.set_shader_parameter("charge", HERALDRY.get(who, absi(who.hash()) % 16))


func set_glow(g: float) -> void:
	_paint.set_shader_parameter("glow", g)


func set_tint(c: Color) -> void:
	_paint.set_shader_parameter("tint", c)


# ---------------------------------------------------------------- choosing a sculpt

static func pose_of(what: String, who: String, mounted := false, wounded := false) -> String:
	if what in ENGINES:
		return what + "_1"
	if mounted:
		return "mounted_%s_%s" % [what, "w" if wounded else "1"]
	if wounded:
		return HURT_LIKENESS.get(who, what + "_w")
	return LIKENESS.get(who, "%s_%d" % [what, 1 + _number(what, who) % POSES[what]])


## Roster order rather than a hash, so men who stand together in a scenario are seldom in the same pose.
static func _number(what: String, who: String) -> int:
	if _numbers.is_empty():
		var count := {}
		for key: String in GameData.figures:
			var type: String = GameData.figures[key].type
			_numbers[key] = count.get(type, 0)
			count[type] = _numbers[key] + 1
	return _numbers.get(what + ":" + who, absi(who.hash()))


# ---------------------------------------------------------------- out of the box

## Line up every sculpt these figures could need before the battle is over: whole, wounded and unhorsed. Unpacked one
## to a frame by unpack_next(), so nobody's first wound makes the game hitch.
static func expect(units: Array) -> void:
	_to_unpack.clear()
	for u: Unit in units:
		var wanted := [pose_of(u.type, u.name, false, u.wounded)]
		if not u.engine:
			wanted.append(pose_of(u.type, u.name, false, true))
		if u.mounted:
			wanted.append_array([pose_of(u.type, u.name, true, true), "horse_1"])
		for w: String in wanted:
			if not _sculpts.has(w) and w not in _to_unpack:
				_to_unpack.append(w)


static func unpack_next() -> void:
	if not _to_unpack.is_empty():
		_unpack(_to_unpack.pop_back())


static func _unpack(what: String) -> Mesh:
	if not _sculpts.has(what):
		var scene: Node = load("res://figures/%s.glb" % what).instantiate()
		var m: Mesh = (scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		scene.free()
		_sculpts[what] = {
			"mesh": m, "tone": load("res://figures/%s_tone.webp" % what),
			"mask": load("res://figures/%s_mask.png" % what), "form": load("res://figures/%s_form.webp" % what)}
	return _sculpts[what].mesh


static func _dip(paint: ShaderMaterial, what: String) -> void:
	for sheet: String in ["tone", "mask", "form"]:
		paint.set_shader_parameter(sheet, _sculpts[what][sheet])


## A scaling ladder is a casting of its own, glued to the shoulder of whoever carries it.
func _shoulder(on: bool, wounded: bool) -> void:
	if on and not _ladder:
		_ladder = MeshInstance3D.new()
		_ladder.mesh = _unpack("ladder_1")
		_ladder.material_override = _paint.duplicate()
		_ladder.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_dip(_ladder.material_override, "ladder_1")
		add_child(_ladder)
	if _ladder:
		_ladder.visible = on
		_ladder.position.y = -0.3 if wounded else 0.0


# ---------------------------------------------------------------- paint

## In the order of POTS in tools/miniatures/kit.py.
static func _mix(what: String, who: String, side: String) -> PackedColorArray:
	var pick := absi(who.hash())
	var c: Dictionary = SIDES[side]
	var skin: Color = SKINS[pick / 7 % SKINS.size()]
	return PackedColorArray([
		skin,
		skin.lerp(Color(0.6, 0.12, 0.1, 0), 0.45),
		HAIRS[pick % HAIRS.size()],
		c.main, c.dark, c.trim,
		HOSE[pick / 3 % HOSE.size()],
		Color(0.4, 0.23, 0.11, 0),                      # leather
		Color(0.22, 0.14, 0.1, 0),                      # boots
		Color(0.5, 0.32, 0.17, 0),                      # wood
		Color(0.72, 0.75, 0.8, 1),                      # steel
		Color(0.36, 0.36, 0.39, 1),                     # iron
		Color(0.88, 0.64, 0.26, 1),                     # brass
		Color(0.83, 0.78, 0.66, 0),                     # linen
		Color(0.42, 0.29, 0.17, 0),                     # earth
		c.rim,
		Color(0.36, 0.48, 0.14, 0),                     # grass
		Color(0.95, 0.93, 0.88, 0),                     # white
		Color(0.06, 0.05, 0.05, 0),                     # black
		Color(0.5, 0.49, 0.46, 0),                      # stone
		HIDES[pick % HIDES.size()] if what != "ram" else Color(0.42, 0.3, 0.2, 0),
		MANES[pick % MANES.size()],
		Color(0.85, 0.66, 0.28, 0),                     # straw
		SMOCKS[pick / 5 % SMOCKS.size()],
		Color.WHITE])                                   # arms: the shader paints those itself


static func _heraldry() -> Texture2DArray:
	if not _charges:
		var all: Image = load("res://figures/charges.png").get_image()
		var size := all.get_width() / 4
		var layers: Array[Image] = []
		for i in 16:
			var one := all.get_region(Rect2i(i % 4 * size, i / 4 * size, size, size))
			one.generate_mipmaps()
			layers.append(one)
		_charges = Texture2DArray.new()
		_charges.create_from_images(layers)
	return _charges
