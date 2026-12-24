class_name HordePerks
extends RefCounted
## What a keeper may take when the crew gains a level: one of three, drawn from these.
## Each can be taken several times and stacks by multiplying (or, the counted ones, by
## adding). "mods" is what it changes: Fighter.mod(key) reads the product.
##
##   dmg, rate, speed, push, hook (the boathook's damage), sweep (its reach), sweep_cd,
##   roll_cd, ammo (what a crate holds), armour (damage taken), magnet (how far loot
##   comes to hand), cost (what building costs), built (how much what's built can take):
##   multipliers. pierce: creatures more each bullet passes through. hp: health added.

const PERKS := {
	"hard_hitter": {"name": "Heavy loads", "text": "+20% damage", "mods": {"dmg": 1.2}},
	"quick_hands": {"name": "Quick hands", "text": "+15% rate of fire", "mods": {"rate": 1.15}},
	"sea_legs": {"name": "Sea legs", "text": "+8% speed on foot", "mods": {"speed": 1.08}},
	"old_hand": {"name": "Old hand with the hook", "text": "Boathook +50% damage, +15% reach", "mods": {"hook": 1.5, "sweep": 1.15}},
	"quick_sweep": {"name": "Long practice", "text": "Boathook ready 25% sooner", "mods": {"sweep_cd": 0.75}},
	"deep_pockets": {"name": "Deep pockets", "text": "Found guns hold 40% more", "mods": {"ammo": 1.4}},
	"thick_gansey": {"name": "Thick gansey", "text": "+25 health, 10% less harm", "mods": {"armour": 0.9, "hp": 25.0}},
	"steel_shot": {"name": "Steel shot", "text": "Bullets pass through one more", "mods": {"pierce": 1.0}},
	"light_feet": {"name": "Light feet", "text": "Roll again 25% sooner", "mods": {"roll_cd": 0.75}},
	"heavy_shove": {"name": "Weight behind it", "text": "Everything shoves 35% harder", "mods": {"push": 1.35}},
	"beachcomber": {"name": "Beachcomber", "text": "Loot comes to hand from 60% further", "mods": {"magnet": 1.6}},
	"joiner": {"name": "Joiner", "text": "Building costs a fifth less and stands a third longer", "mods": {"cost": 0.8, "built": 1.33}},
}
const ADDED := ["pierce", "hp"]

static func value(perks: Dictionary, key: String) -> float:
	var added := key in ADDED
	var v := 0.0 if added else 1.0
	for p: String in perks:
		var mods: Dictionary = PERKS[p]["mods"]
		if mods.has(key):
			if added:
				v += float(mods[key]) * float(perks[p])
			else:
				v *= pow(float(mods[key]), float(perks[p]))
	return v

## Three to choose from (fewer only if there aren't three).
static func draw(rng: RandomNumberGenerator, n: int = 3) -> Array:
	var keys := PERKS.keys()
	var out: Array = []
	while out.size() < n and not keys.is_empty():
		var i := rng.randi() % keys.size()
		out.append(keys[i])
		keys.remove_at(i)
	return out

static func take(f: Fighter, key: String) -> void:
	f.perks[key] = int(f.perks.get(key, 0)) + 1
	var mods: Dictionary = PERKS[key]["mods"]
	if mods.has("hp"):
		f.max_hp += int(mods["hp"])
		f.heal(int(mods["hp"]))
