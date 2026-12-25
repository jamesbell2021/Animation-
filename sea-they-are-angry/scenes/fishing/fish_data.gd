class_name FishData
extends RefCounted
## What's in the sea off Kirkhaven: thirteen fish, what each will take and how far out it
## lies, how big it grows, how it fights, and what the keepers have to say about it; and
## three things that aren't fish. The best of each is kept with the profile and shown in
## the logbook (scenes/ui/logbook.gd). Angler does the fishing.

## model: art/wildlife/<model>.glb. kg: the smallest and largest it comes (most are
## nearer the small end). long: metres for a cubed kilogram's worth, so weight gives
## length. bait: how it likes feathers, lugworm and a strip of fish. off: how likely it is
## close in under the wall, in the middle, and as far as you can cast. pull: how hard
## (0 to 1). wind: how long it lasts. run: how long it goes in one go (seconds). shake:
## how much it jerks. leap: whether it comes out of the water. win: how long you have to
## strike once it's taken the float down. hint: what the logbook says before it's landed.
const ALL := {
	"mackerel": {"name": "Mackerel", "model": "mackerel", "kg": Vector2(0.2, 1.4), "long": 0.475,
		"bait": [10.0, 0.6, 4.0], "off": [0.5, 1.0, 0.9], "pull": 0.34, "wind": 4.0, "run": 0.8, "shake": 0.5, "leap": 0.35, "win": 1.0,
		"text": "It's never out of the sea an hour before it's in a pan. That's the law.",
		"hint": "The first thing anybody catches. Feathers, wound in slowly."},
	"herring": {"name": "Herring", "model": "herring", "kg": Vector2(0.12, 0.5), "long": 0.48,
		"bait": [4.5, 0.0, 0.4], "off": [0.3, 1.0, 0.8], "pull": 0.22, "wind": 2.6, "run": 0.5, "shake": 0.4, "leap": 0.2, "win": 0.9,
		"text": "The silver darling. This town was built on them, and then one year they never came.",
		"hint": "Small and silver, out in the middle water. Feathers."},
	"saithe": {"name": "Saithe", "model": "saithe", "kg": Vector2(0.4, 9.0), "long": 0.474,
		"bait": [5.0, 0.8, 3.5], "off": [1.0, 0.9, 0.5], "pull": 0.55, "wind": 7.0, "run": 1.6, "shake": 0.35, "leap": 0.1, "win": 1.0,
		"text": "It's coley if you're selling it. It's for the cat if you're buying.",
		"hint": "Round the feet of the pier in any weather. Feathers."},
	"pollack": {"name": "Pollack", "model": "pollack", "kg": Vector2(0.5, 7.5), "long": 0.464,
		"bait": [5.0, 0.6, 4.0], "off": [1.0, 0.8, 0.3], "pull": 0.62, "wind": 6.5, "run": 1.9, "shake": 0.3, "leap": 0.12, "win": 0.95,
		"text": "It goes straight down for the kelp the second it feels the hook. So would you.",
		"hint": "Close in, by the kelp. Feathers, or a strip of mackerel. It'll dive for it."},
	"cod": {"name": "Cod", "model": "cod", "kg": Vector2(0.8, 14.0), "long": 0.464,
		"bait": [0.8, 7.0, 5.0], "off": [0.25, 0.7, 1.0], "pull": 0.56, "wind": 10.0, "run": 1.4, "shake": 0.7, "leap": 0.0, "win": 1.15,
		"text": "There were more of these, once. Ask anybody. They'll show you with their hands.",
		"hint": "Far out and well down, and more of them as the light goes. Lugworm."},
	"haddock": {"name": "Haddock", "model": "haddock", "kg": Vector2(0.4, 3.6), "long": 0.471,
		"bait": [0.4, 6.0, 3.0], "off": [0.1, 0.6, 1.0], "pull": 0.42, "wind": 5.0, "run": 0.9, "shake": 0.6, "leap": 0.0, "win": 0.9,
		"text": "The thumbprint on its side is the Devil's, or it's St Peter's. It depends who you ask.",
		"hint": "Off the bottom, and a good cast out. Lugworm."},
	"plaice": {"name": "Plaice", "model": "plaice", "kg": Vector2(0.3, 2.8), "long": 0.449,
		"bait": [0.0, 6.0, 1.6], "off": [0.5, 1.0, 0.5], "pull": 0.40, "wind": 4.5, "run": 0.7, "shake": 0.8, "leap": 0.0, "win": 1.2,
		"text": "Both its eyes are on the one side. It's looked at the sky its whole life, and never once been up.",
		"hint": "Flat on the sand, halfway out. Lugworm, and leave it lie."},
	"wrasse": {"name": "Ballan wrasse", "model": "wrasse", "kg": Vector2(0.4, 3.2), "long": 0.397,
		"bait": [0.3, 6.0, 0.6], "off": [1.0, 0.15, 0.0], "pull": 0.60, "wind": 5.0, "run": 1.1, "shake": 0.5, "leap": 0.0, "win": 0.75,
		"text": "They live in the pier wall. You'll have been walking over the top of that one for years.",
		"hint": "In the weed on the pier wall. Lugworm, and hardly a cast at all."},
	"dogfish": {"name": "Dogfish", "model": "dogfish", "kg": Vector2(0.5, 1.9), "long": 0.678,
		"bait": [0.0, 2.6, 5.0], "off": [0.2, 1.0, 0.9], "pull": 0.36, "wind": 6.0, "run": 0.6, "shake": 0.9, "leap": 0.0, "win": 1.3,
		"text": "A wee shark. It's as rough as a doormat, and about as good to eat.",
		"hint": "It'll take anything with a smell to it. Mackerel strip."},
	"ling": {"name": "Ling", "model": "ling", "kg": Vector2(2.0, 19.0), "long": 0.577,
		"bait": [0.0, 0.5, 3.0], "off": [0.0, 0.2, 1.0], "pull": 0.72, "wind": 14.0, "run": 1.8, "shake": 0.5, "leap": 0.0, "win": 1.1,
		"text": "It sulked the whole way in. Salt it and hang it in the loft, and it'll do you till Easter.",
		"hint": "Long, and a long way out. A strip of mackerel, late on."},
	"conger": {"name": "Conger eel", "model": "conger", "kg": Vector2(3.0, 28.0), "long": 0.70,
		"bait": [0.0, 0.0, 3.0], "off": [1.0, 0.1, 0.0], "pull": 0.88, "wind": 16.0, "run": 1.5, "shake": 1.0, "leap": 0.0, "win": 1.0,
		"text": "It's been in the wall under your feet this whole time. Mind your fingers. I mean it.",
		"hint": "There's something living in the wall under your feet. A strip of mackerel, let straight down, at the end of the day."},
	"skate": {"name": "Skate", "model": "skate", "kg": Vector2(5.0, 46.0), "long": 0.486,
		"bait": [0.0, 0.0, 1.9], "off": [0.0, 0.25, 1.0], "pull": 0.94, "wind": 20.0, "run": 2.4, "shake": 0.15, "leap": 0.0, "win": 1.3,
		"text": "It's like winding in a barn door, with the barn still on it.",
		"hint": "As far out as you can throw it, and as big as a door. Mackerel strip, and mind your line."},
	"trout": {"name": "Sea trout", "model": "trout", "kg": Vector2(0.5, 5.5), "long": 0.458,
		"bait": [1.0, 0.3, 0.2], "off": [1.0, 0.7, 0.1], "pull": 0.66, "wind": 7.5, "run": 1.7, "shake": 0.5, "leap": 0.9, "win": 0.7,
		"text": "It's the laird's, strictly speaking. I never saw you.",
		"hint": "You're not meant to have one. Close in, near the top, on feathers. Be quick."},
}
const ORDER := ["mackerel", "herring", "haddock", "plaice", "wrasse", "dogfish", "saithe", "pollack", "trout", "cod", "ling", "conger", "skate"]

## What else comes up. (Not kept in the logbook, but counted.)
const JUNK := {
	"boot": {"name": "A boot", "kg": Vector2(1.1, 1.3), "text": "It's a left. Somebody's been hopping about since the spring."},
	"crab": {"name": "A shore crab", "kg": Vector2(0.1, 0.25), "text": "He was never on the hook. He just wouldn't let go."},
	"weed": {"name": "Kelp", "kg": Vector2(0.8, 3.0), "text": "It put up a better fight than the mackerel."},
}
const JUNK_CHANCE := 0.07

const BAITS := ["Feathers", "Lugworm", "Mackerel strip"]
const BAIT_NOTES := [
	"for what hunts near the top. Wind it in slowly and they'll chase it",
	"for what feeds off the bottom. Leave it lie",
	"for the big ones. They take their time",
]

static func about(id: String) -> Dictionary:
	return ALL[id] if ALL.has(id) else JUNK.get(id, {})

static func is_fish(id: String) -> bool:
	return ALL.has(id)

## What takes it, with this bait on, `off` metres out, `late` in the day (0 to 1).
## `boil`: cast in among fish feeding at the top.
static func pick(bait: int, off: float, late: float = 0.0, boil: bool = false, rng: RandomNumberGenerator = null) -> String:
	var r := rng if rng != null else RandomNumberGenerator.new()
	if rng == null:
		r.randomize()
	if not boil and r.randf() < JUNK_CHANCE:
		return JUNK.keys()[r.randi() % JUNK.size()]
	var near := 1.0 - smoothstep(9.0, 14.0, off)
	var far := smoothstep(18.0, 24.0, off)
	var mid := maxf(0.0, 1.0 - near - far)
	var odds := {}
	var sum := 0.0
	for id: String in ALL:
		var f: Dictionary = ALL[id]
		var w: float = float(f["bait"][bait]) * (near * float(f["off"][0]) + mid * float(f["off"][1]) + far * float(f["off"][2]))
		# The eels come out of the wall, and the cod come in, as the light goes.
		if id in ["conger", "ling", "cod", "skate"]:
			w *= 0.75 + 1.1 * late
		if boil:
			w = w * 0.05 + (float(f["bait"][0]) if id in ["mackerel", "herring", "saithe", "pollack", "trout"] else 0.0)
		odds[id] = w
		sum += w
	var at := r.randf() * sum
	for id: String in odds:
		at -= float(odds[id])
		if at <= 0.0:
			return id
	return "mackerel"

## A weight for one: most are small, and now and then one isn't. `luck` leans it up.
static func weigh(id: String, luck: float = 0.0, rng: RandomNumberGenerator = null) -> float:
	var r := rng if rng != null else RandomNumberGenerator.new()
	if rng == null:
		r.randomize()
	var k: Vector2 = about(id)["kg"]
	var x := pow(r.randf(), maxf(1.1, 2.7 - 1.6 * luck))
	return k.x + (k.y - k.x) * x

static func length(id: String, kg: float) -> float:
	return float(ALL[id]["long"]) * pow(kg, 1.0 / 3.0) if ALL.has(id) else 0.3

## How it's said: "640 g", "3.2 kg".
static func weight_text(kg: float) -> String:
	return "%d g" % (roundi(kg * 100.0) * 10) if kg < 0.995 else "%.1f kg" % kg

# ---- the best of them ----

static func records() -> Dictionary:
	return SaveSys.load_profile().get("fish", {})

static func best(id: String) -> float:
	return float((records().get(id, {}) as Dictionary).get("best", 0.0))

static func landed(id: String) -> int:
	return int((records().get(id, {}) as Dictionary).get("n", 0))

## How many of the thirteen have ever been landed.
static func kinds() -> int:
	var n := 0
	var all := records()
	for id: String in ALL:
		if int((all.get(id, {}) as Dictionary).get("n", 0)) > 0:
			n += 1
	return n

## Landed one: keep it if it's the best. Returns "new" (the first of its kind), "best",
## or "".
static func record(id: String, kg: float) -> String:
	if not ALL.has(id):
		return ""
	var d: Dictionary = SaveSys.load_profile()
	var all: Dictionary = d.get("fish", {})
	var was: Dictionary = all.get(id, {})
	var out := ""
	if int(was.get("n", 0)) == 0:
		out = "new"
	elif kg > float(was.get("best", 0.0)) + 0.0001:
		out = "best"
	all[id] = {"n": int(was.get("n", 0)) + 1, "best": maxf(float(was.get("best", 0.0)), snappedf(kg, 0.001))}
	d["fish"] = all
	SaveSys._save_profile(d)
	return out

## The best day's weight on the pier. Returns whether this one was.
static func record_day(kg: float) -> bool:
	var d: Dictionary = SaveSys.load_profile()
	if kg <= float(d.get("fish_day", 0.0)) + 0.0001:
		return false
	d["fish_day"] = snappedf(kg, 0.001)
	SaveSys._save_profile(d)
	return true

static func best_day() -> float:
	return float(SaveSys.load_profile().get("fish_day", 0.0))
