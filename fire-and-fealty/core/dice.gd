class_name Dice
extends RefCounted
## A small seeded generator (mulberry32) owned by the battle. Keeping it in the
## battle's state means a save resumes with the same luck, a bug report replays
## exactly, and the tests can compare us with the original game roll for roll.

var state := 1


func _init(seed_value := 1) -> void:
	state = seed_value & 0xffffffff


func unit() -> float:
	state = (state + 0x6D2B79F5) & 0xffffffff
	var t := ((state ^ (state >> 15)) * (1 | state)) & 0xffffffff
	t = (((t + (((t ^ (t >> 7)) * (61 | t)) & 0xffffffff)) & 0xffffffff) ^ t) & 0xffffffff
	return float((t ^ (t >> 14)) & 0xffffffff) / 4294967296.0


func d10() -> int:
	return 1 + int(floorf(unit() * 10.0))


func pick(n: int) -> int:
	return int(floorf(unit() * float(n)))
