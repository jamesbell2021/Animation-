class_name GameData
extends RefCounted
## Every table, map, figure and scenario, loaded once from res://data.
## Adding a figure, board or scenario means editing JSON, never the rules.

static var maps: Dictionary
static var scenarios: Dictionary
static var tables: Dictionary
## "type:name" -> figure definition. Names repeat between types, so the type is part of the key.
static var figures: Dictionary


static func _static_init() -> void:
	maps = _load_json("res://data/maps.json")
	scenarios = _load_json("res://data/scenarios.json")
	tables = _load_json("res://data/tables.json")
	var roster := _load_json("res://data/roster.json")
	for group: String in roster:
		for def: Dictionary in roster[group]:
			figures[def.type + ":" + def.name] = def


static func _load_json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert(parsed is Dictionary, "Could not read " + path)
	return _whole_numbers(parsed)


## JSON has one number type and Godot reads it as float. The rules divide and index
## with these values, so whole numbers become ints here, once.
static func _whole_numbers(v: Variant) -> Variant:
	if v is Dictionary:
		for k: Variant in v:
			v[k] = _whole_numbers(v[k])
	elif v is Array:
		for i in v.size():
			v[i] = _whole_numbers(v[i])
	elif v is float and v == floorf(v):
		return int(v)
	return v
