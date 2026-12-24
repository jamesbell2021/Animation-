class_name Unit
extends RefCounted
## One lead figure and everything that can be true of it.

const SAVED := ["id", "side", "type", "name", "mounted", "hex", "alive", "escaped", "ladder",
	"fire_arrows", "wounded", "stunned", "mp", "fired", "fired2", "attacked",
	"fought_last_turn", "fought_this_turn", "loaded_turn"]
const ENGINES := ["ram", "bombard", "trebuchet"]

var id: int
var side: String
var type: String
var name: String
var weapon := ""
var engine := false
var def: Dictionary
var mounted := false
var hex := -1
var alive := true
var escaped := false
var ladder := false
var fire_arrows := 0
var wounded := false
var stunned := false
var mp := 0
var fired := false
var fired2 := false
var attacked := false
var fought_last_turn := false
var fought_this_turn := false
var loaded_turn := 0


func setup(figure: String) -> Unit:
	def = GameData.figures[figure]
	type = def.type
	name = def.name
	weapon = def.get("weapon", "")
	engine = type in ENGINES
	return self


func attack() -> int:
	var s: Dictionary = def.mounted if mounted else def.foot
	return s.wa if wounded else s.a


func defence() -> int:
	var s: Dictionary = def.mounted if mounted else def.foot
	return s.wd if wounded else s.d


func move() -> int:
	if mounted:
		return 12 if wounded else def.mounted.m
	return def.foot.wm if wounded else def.foot.m


func to_dict() -> Dictionary:
	var d := {}
	for k: String in SAVED:
		d[k] = get(k)
	return d


static func from_dict(d: Dictionary) -> Unit:
	var u := Unit.new().setup(d.type + ":" + d.name)
	for k: String in SAVED:
		if d.has(k):
			u.set(k, d[k])
	return u
