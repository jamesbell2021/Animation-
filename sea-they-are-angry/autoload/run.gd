extends Node

var active := false
var night := 1
## Kept on past the relief boat (Rescue): no boat comes, the nights go on.
var endless := false
## The first days' jobs done (Jobs.LIST ids).
var jobs: Array = []
## Hidden places opened and what was put by in them taken (HiddenRoom, Cache): keys.
var secrets: Array = []
## How hard the sea is (Difficulty.Level): kept with the run. A new run takes the one
## chosen on the title screen (`next_difficulty`).
var difficulty := 1
var next_difficulty := 1
var lamp_fuel := 100.0
## Diesel in the camp's generator (Generator.fuel), 0 to 100.
var camp_fuel := 60.0
## The camp's three outdoor beds and the greenhouse: 0 bare, 1 planted, 2 ready (CampPlot).
var camp_crops := [0, 0, 0, 0]
## Each keeper's hunger and warmth, 0 to 100 (100 fed and warm), by keeper index.
var hunger := [100.0, 100.0, 100.0]
var warmth := [100.0, 100.0, 100.0]
## Research done (Research.PROJECTS ids), and the one being worked out tonight.
var research: Array = []
var researching := ""
## How many of the internees' pages have been found (which one turns up next).
var notes_found := 0
## Upgrade levels bought at the cottage, 1 to 3 (see Upgrades).
var upgrades := {"lighthouse": 1, "defences": 1, "garden": 1}
## Extra max health each keeper has eaten their way to, by keeper index.
var max_hp_bonus := [0, 0, 0]
## Each garden plot: 0 bare, 1 planted (ripens at dawn), 2 ready to lift.
var crops := [0, 0, 0, 0, 0]
## Flares in each keeper's gun.
var flares := [2, 2, 2]
## What each keeper carries besides the boathook ("bow", "shotgun", "flamer"; see Arsenal).
## There's one shotgun and one weed burner: whoever isn't carrying them, they're in the shed.
var arms := [[], [], []]
## The weed burner rigged as a flamer yet, and what's in its tank (0 to 100).
var flamer_rigged := false
var flamer_fuel := 0.0
## Cartridges in the shotgun's two barrels.
var barrels := 2
## Seeds each night's weather roll (see Weather.tonight), so a reload keeps it.
var weather_seed := 0
var weather_for := 0
var weather_kind := 0
# Set before reloading the scene to skip the title screen (New Run from game over).
var quick_start := false
## Which chapter is being played: 1 the rock, 2 Kirkhaven harbour, 3 the Escape (the
## crossing between them, scenes/escape/).
var chapter := 1
## Set by whoever sends the game to the harbour scene: begin there (true to continue a
## saved run). Cleared once the harbour has read it.
var enter_harbour := false
var harbour_continue := false
## Chapter Two: which street lamps are switched in, and whether the kirk bell is mended.
var lamps_on: Array = []
var bell_mended := false
var bell_rung_night := 0
## The story (docs/STORY.md): the town falls, then the rock, then the kraken. False for
## the rock played alone with the relief boat at the end (LAN games and the old tests).
var story := false
## Who of Kirkhaven's seven still lives (Villagers ids), and who was lost (ids, in order).
var villagers: Array = []
## What the seven have told the keepers (Talk): parts of each one's story heard, by id.
var heard := {}
## The night each keeper was last seen to by the nurse, by keeper index.
var patched := {}
var lost: Array = []
## Set by the town as the Mary Ann sails: the rock begins a run with this carried over
## ({"stock": ..., "arms": ...}). Cleared once read.
var carry := {}
## The Escape (the crossing from Kirkhaven to the rock): set by whoever sends the game to
## its scene (true to continue it from the save), cleared once it has read them. Its
## carry is what came off the pier ({"stock", "arms", "villagers", "lost",
## "difficulty"}), kept here while it is played so a try again starts it the same way.
var enter_escape := false
var escape_continue := false
var escape_carry := {}
## What came ashore on the rock, kept (and saved) so that a try again begins the rock the
## same way. {} when the story was begun there.
var rock_carry := {}
## Set by the title for a run that starts on the rock but is still the story.
var story_next := false
## The diary's last pages have been read (the rock, in the story).
var diary_read := false
## The seven's requests on the rock (RockDays): whose are done (each one's reward holds
## for the rest of the run), and who has been asked so far, in order.
var favours: Array = []
var asked: Array = []
## The dawn ratings (NightRating): stars won on the nights held, and how many were rated.
var stars := 0
var star_nights := 0
## The Hard Light modifier (unlocked on a raging sea; SaveSys.choice): the lamp burns
## oil a quarter faster, and a night the light never went out earns a fourth star.
var hard_light := false

## The sets of finds (Finds.SETS) whose prizes this run plays with: whoever's in charge of
## it has all six of. On the LAN the host's come with the word to begin.
var prizes: Array = []

func has_prize(set_id: String) -> bool:
	return prizes.has(set_id)

## What a fence, the wire or a barricade can take, with Giuseppe's way of doing it.
func sturdy(n: int) -> int:
	return roundi(float(n) * Finds.STURDY) if has_prize("carved") else n

func _take_prizes() -> void:
	if not Net.is_client():
		prizes = Finds.prizes()

func start_new() -> void:
	_take_prizes()
	night = 1
	story = false
	rock_carry = {}
	diary_read = false
	favours = []
	asked = []
	stars = 0
	star_nights = 0
	hard_light = SaveSys.unlocked("hard_light") and bool(SaveSys.choice("hard_light", false))
	villagers = []
	lost = []
	heard = {}
	patched = {}
	lamps_on = []
	bell_mended = false
	bell_rung_night = 0
	endless = false
	jobs = []
	secrets = []
	difficulty = next_difficulty
	lamp_fuel = 100.0
	camp_fuel = 60.0
	camp_crops = [0, 0, 0, 0]
	hunger = [100.0, 100.0, 100.0]
	warmth = [100.0, 100.0, 100.0]
	research = []
	researching = ""
	notes_found = 0
	upgrades = {"lighthouse": 1, "defences": 1, "garden": 1}
	max_hp_bonus = [0, 0, 0]
	crops = [0, 0, 0, 0, 0]
	flares = [2, 2, 2]
	arms = [[], [], []]
	flamer_rigged = false
	flamer_fuel = 0.0
	barrels = 2
	weather_seed = randi()
	weather_for = 0
	Anger.reset()
	Stock.reset()
	Stock.set_amount("shells", Difficulty.SHELLS[Difficulty.level()])
	Stock.set_amount("poison", Difficulty.POISON[Difficulty.level()])
	if has_prize("bottle"):
		Stock.set_amount("bombs", Finds.BOMBS)
	active = true

func start_loaded(d: Dictionary) -> void:
	_take_prizes()
	night = int(d.get("night", 1))
	lamps_on = []
	for l in d.get("lamps_on", []):
		lamps_on.append(int(l))
	bell_mended = bool(d.get("bell_mended", false))
	bell_rung_night = 0
	story = bool(d.get("story", false))
	rock_carry = d["carry"] if d.get("carry") is Dictionary else {}
	diary_read = bool(d.get("diary_read", false))
	favours = []
	for v in d.get("favours", []):
		favours.append(String(v))
	asked = []
	for v in d.get("asked", []):
		asked.append(String(v))
	stars = int(d.get("stars", 0))
	star_nights = int(d.get("star_nights", 0))
	hard_light = bool(d.get("hard_light", false))
	villagers = []
	for v in d.get("villagers", []):
		villagers.append(String(v))
	lost = []
	for v in d.get("lost", []):
		lost.append(String(v))
	heard = {}
	for k in d.get("heard", {}):
		heard[String(k)] = int(d["heard"][k])
	patched = {}
	difficulty = clampi(int(d.get("difficulty", 1)), 0, 2)
	endless = bool(d.get("endless", false))
	jobs = []
	for j in d.get("jobs", []):
		jobs.append(String(j))
	secrets = []
	for k in d.get("secrets", []):
		secrets.append(String(k))
	lamp_fuel = float(d.get("fuel", 100.0))
	camp_fuel = float(d.get("camp_fuel", 60.0))
	camp_crops = [0, 0, 0, 0]
	var cc: Array = d.get("camp_crops", [])
	for i in mini(cc.size(), 4):
		camp_crops[i] = clampi(int(cc[i]), 0, 2)
	hunger = _three(d.get("hunger", []))
	warmth = _three(d.get("warmth", []))
	research = []
	for r in d.get("research", []):
		research.append(String(r))
	researching = String(d.get("researching", ""))
	notes_found = int(d.get("notes_found", 0))
	var up: Dictionary = d.get("upgrades", {})
	upgrades = {"lighthouse": int(up.get("lighthouse", 1)), "defences": int(up.get("defences", 1)), "garden": int(up.get("garden", 1))}
	var bonus: Array = d.get("max_hp_bonus", [0, 0, 0])
	max_hp_bonus = [int(bonus[0]) if bonus.size() > 0 else 0, int(bonus[1]) if bonus.size() > 1 else 0, int(bonus[2]) if bonus.size() > 2 else 0]
	var c: Array = d.get("crops", [])
	crops = [0, 0, 0, 0, 0]
	for i in mini(c.size(), crops.size()):
		crops[i] = clampi(int(c[i]), 0, 2)
	var fl: Array = d.get("flares", [2, 2, 2])
	flares = [2, 2, 2]
	for i in mini(fl.size(), 3):
		flares[i] = clampi(int(fl[i]), 0, 2)
	arms = [[], [], []]
	var ar: Array = d.get("arms", [])
	for i in mini(ar.size(), 3):
		for w in ar[i]:
			arms[i].append(String(w))
	flamer_rigged = bool(d.get("flamer_rigged", false))
	flamer_fuel = clampf(float(d.get("flamer_fuel", 0.0)), 0.0, 100.0)
	barrels = clampi(int(d.get("barrels", 2)), 0, 2)
	weather_seed = int(d.get("weather_seed", randi()))
	weather_for = 0
	Anger.set_value(int(d.get("anger", 0)))
	Stock.set_all(d.get("stock", {}))
	active = true

static func _three(a: Array) -> Array:
	var out := [100.0, 100.0, 100.0]
	for i in mini(a.size(), 3):
		out[i] = clampf(float(a[i]), 0.0, 100.0)
	return out

func advance_night(structures_damaged: int) -> void:
	Anger.on_dawn(structures_damaged)
	Events.night_held.emit(night)
	night += 1
	SaveSys.save_run()

func end_run(reason: String) -> void:
	if not active:
		return
	active = false
	SaveSys.save_best(night)
	SaveSys.clear_run()
	Events.run_ended.emit(reason, night)
