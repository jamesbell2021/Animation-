extends Node
## Achievements: what a crew has done, across both games, the fishing and everything
## lying about. Each has an id Steam can use as it stands, and they're kept with the
## profile on this computer.
##
##   Achievements.earn("KIRK_BELL")      it's been done
##   Achievements.count("kicks")         one more of something; the ones with a "stat"
##                                       come when there have been enough
##
## Both are called by the machine that decides what happens (this one alone, or a LAN's
## host): it tells the others, and every machine keeps its own. What's done by the helpers
## the computer runs isn't counted where it's a keeper's own hand that matters (a kick, a
## throw); a night held, or how many are dead, is the crew's.
##
## An earned one is a small note in the corner (AchievementNote), and a page of the
## logbook has all of them. docs/ACHIEVEMENTS.md has the table for Steam's own page.

signal earned(id: String)

const GROUPS := {
	"town": "Kirkhaven",
	"sea": "The crossing",
	"rock": "The rock",
	"hold": "Hold the Town",
	"fight": "With whatever's to hand",
	"found": "What's lying about",
	"fish": "Off the pier",
}

## In the logbook's order. "stat" and "need": how many of what. "hidden": not said until
## it's done. "icon": AchievementIcon's.
const ALL := [
	{"id": "FIRST_NIGHT", "group": "town", "icon": "light", "name": "The first of them", "text": "Hold Kirkhaven through a night."},
	{"id": "EVERY_LAMP", "group": "town", "icon": "streetlamp", "name": "Lit end to end", "text": "Have every street lamp in Kirkhaven burning at once."},
	{"id": "KIRK_BELL", "group": "town", "icon": "bell", "name": "Ring it in the dark", "text": "Splice the kirk's bell rope, and ring it at night."},
	{"id": "ALL_TOLD", "group": "town", "icon": "talk", "name": "All the time in the world", "text": "Hear all seven of them out, to the end of what they have to tell.", "stat": "told", "need": 7},
	{"id": "AWAY", "group": "town", "icon": "boat", "name": "Let go fore and aft", "text": "Get away from Kirkhaven on the Mary Ann."},
	{"id": "ALL_ABOARD", "group": "town", "icon": "seven", "name": "All seven", "text": "Bring every one of them away from Kirkhaven."},

	{"id": "CROSSING", "group": "sea", "icon": "wheel", "name": "Into the light", "text": "Bring the Mary Ann to the rock."},
	{"id": "SOUND_HULL", "group": "sea", "icon": "anchor", "name": "Hardly a mark on her", "text": "Bring her in with three quarters of her hull left."},
	{"id": "NOT_THIS_BOAT", "group": "sea", "icon": "lifebelt", "name": "Not on this boat", "text": "Knock fifty of them off the Mary Ann, back into the sea.", "stat": "knocked", "need": 50},

	{"id": "ROCK_NIGHT", "group": "rock", "icon": "tower", "name": "Keeper of the rock", "text": "Hold the rock through a night."},
	{"id": "NOTHING_TO_REPORT", "group": "rock", "icon": "stars", "name": "Nothing to report", "text": "On the rock, hold a night with the light never out, nobody lost, and nothing through."},
	{"id": "OFF_THE_TOWER", "group": "rock", "icon": "hook", "name": "Come down out of that", "text": "Bring something off the tower with a thrown boathook."},
	{"id": "EEL", "group": "rock", "icon": "eel", "name": "It does have an end", "text": "Make the eel let go of the lighthouse."},
	{"id": "EGGS", "group": "rock", "icon": "eggs", "name": "They'll not forget it", "text": "Take the gulls' eggs on Gull Rock."},
	{"id": "TEN_NIGHTS", "group": "rock", "icon": "moon", "name": "A steady hand", "text": "Keep a light through ten nights, here or in the town.", "stat": "nights", "need": 10},
	{"id": "KRAKEN", "group": "rock", "icon": "eye", "name": "The sea goes quiet", "text": "Kill what comes up on the last night.", "hidden": true},
	{"id": "ALL_HOME", "group": "rock", "icon": "lantern", "name": "A light kept is a promise", "text": "End the story with all seven still alive."},
	{"id": "RAGING", "group": "rock", "icon": "wave", "name": "Thirty years of this", "text": "End the story on a raging sea."},

	{"id": "WAVE_4", "group": "hold", "icon": "tally4", "name": "They keep coming", "text": "Hold four waves in Hold the Town."},
	{"id": "WAVE_8", "group": "hold", "icon": "tally8", "name": "And coming", "text": "Hold eight waves."},
	{"id": "LAST_NIGHT", "group": "hold", "icon": "clock", "name": "The last night", "text": "Still be standing when the last night comes."},
	{"id": "NOBODY_TAKEN", "group": "hold", "icon": "kirk", "name": "Nobody taken", "text": "Come to the last night with all seven in the kirk."},
	{"id": "LAST_BOAT", "group": "hold", "icon": "horn", "name": "Nothing left to hold", "text": "Get down the pier to the Mary Ann when the town falls."},
	{"id": "PUT_DOWN", "group": "hold", "icon": "hand", "name": "Put them down", "text": "Free ten people from whatever's carrying them off.", "stat": "freed", "need": 10},
	{"id": "CORN_IN_A_PAN", "group": "hold", "icon": "burst", "name": "Like corn in a pan", "text": "Burst twenty of them with one turn at the harbour light."},
	{"id": "DONT_STOP", "group": "hold", "icon": "bolt", "name": "Don't stop", "text": "Kill fifty of them without a break."},
	{"id": "NOT_A_MARK", "group": "hold", "icon": "hat", "name": "Not a mark", "text": "Hold a wave, from the fourth on, and never be touched."},
	{"id": "OLD_HANDS", "group": "hold", "icon": "glass", "name": "Old hands", "text": "Bring the crew to level twelve."},
	{"id": "BESIDE_YOU", "group": "hold", "icon": "two", "name": "Somebody beside you", "text": "Hold a wave with somebody playing beside you."},

	{"id": "THE_BOOT", "group": "fight", "icon": "boot", "name": "The boot", "text": "Kick a hundred of them.", "stat": "kicks", "need": 100},
	{"id": "WHERE_YOU_CAME_FROM", "group": "fight", "icon": "splash", "name": "Back where you came from", "text": "Kick twenty-five of them into the sea.", "stat": "sunk", "need": 25},
	{"id": "SKITTLES", "group": "fight", "icon": "pins", "name": "Skittles", "text": "In Hold the Town, knock over five with one you've kicked."},
	{"id": "LIGHT_WORK", "group": "fight", "icon": "beam", "name": "Light work", "text": "Burn two hundred and fifty of them with a light.", "stat": "burned", "need": 250},
	{"id": "MIND_YOUR_STEP", "group": "fight", "icon": "spikes", "name": "Mind your step", "text": "Kill fifty with what you've built or set.", "stat": "trapped", "need": 50},
	{"id": "WARM_FOR_THE_TIME", "group": "fight", "icon": "bottlefire", "name": "Warm for the time of year", "text": "Set fire to a hundred of them, and leave them to it.", "stat": "fired", "need": 100},
	{"id": "A_THOUSAND", "group": "fight", "icon": "skull", "name": "A thousand of them", "text": "Kill a thousand.", "stat": "kills", "need": 1000},
	{"id": "FIVE_THOUSAND", "group": "fight", "icon": "skulls", "name": "There can't be many left", "text": "Kill five thousand.", "stat": "kills", "need": 5000},

	{"id": "FIRST_FIND", "group": "found", "icon": "bottle", "name": "What's this?", "text": "Find something the sea left."},
	{"id": "FULL_SET", "group": "found", "icon": "six", "name": "A full set", "text": "Find all six of a set."},
	{"id": "ALL_FOUND", "group": "found", "icon": "book", "name": "Nobody had read the one before", "text": "Find all twenty-four.", "stat": "finds", "need": 24},
	{"id": "BOARDED_UP", "group": "found", "icon": "door", "name": "Boarded up for a reason", "text": "Get into somewhere hidden."},
	{"id": "EVERY_DOOR", "group": "found", "icon": "key", "name": "No door left shut", "text": "Find every hidden place there is.", "stat": "places", "need": 5},

	{"id": "FOR_THE_PAN", "group": "fish", "icon": "fish", "name": "Something for the pan", "text": "Land a fish."},
	{"id": "FISH_SUPPER", "group": "fish", "icon": "fishes", "name": "Fish supper", "text": "Land ten in one evening on the pier."},
	{"id": "THIS_BIG", "group": "fish", "icon": "bigfish", "name": "It was this big", "text": "Land one of ten kilos or more."},
	{"id": "GO_ON_THEN", "group": "fish", "icon": "fishback", "name": "Go on, then", "text": "Put ten of them back.", "stat": "returned", "need": 10},
	{"id": "WHOLE_COAST", "group": "fish", "icon": "fishhook", "name": "The whole coast", "text": "Land all thirteen kinds.", "stat": "kinds", "need": 13},
	{"id": "NO_FISH", "group": "fish", "icon": "arm", "name": "That's no fish", "text": "Stay out on the pier until the fog comes in.", "hidden": true},
]

## The hidden places, one in each game's part but the crossing (HiddenRoom, KegStore).
const PLACES := ["smugglers", "oilstore", "tunnel", "cell_feathers", "keg_store"]

## What's earned: when, by id. How many of each thing. Which of the seven have been heard
## out, and which hidden places found.
var _got := {}
var _n := {}
var _told: Array = []
var _been: Array = []
var _by_id := {}
var _dirty := false
var _save_t := 0.0
## A host's counts, gathered up and sent a couple of times a second at most.
var _to_send := {}
var _send_t := 0.0
var _note: AchievementNote

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a: Dictionary in ALL:
		_by_id[a["id"]] = a
	reload()
	Events.enemy_killed.connect(_on_enemy_killed)
	Events.night_held.connect(_on_night_held)
	Events.did.connect(_on_did)
	Events.villager_heard_out.connect(_on_heard_out)
	Events.find_shown.connect(func(_id: String, _first: bool) -> void: _finds(SaveSys.load_profile()))
	Events.secret_found.connect(_on_secret)

## Read what's kept (and, for a profile older than this, what it can show was done).
func reload() -> void:
	var d := SaveSys.load_profile()
	_got = (d.get("achievements", {}) as Dictionary).duplicate()
	_n = (d.get("counts", {}) as Dictionary).duplicate()
	_told = (d.get("told", []) as Array).duplicate()
	_been = (d.get("been", []) as Array).duplicate()
	_dirty = false
	_catch_up(d)

## Nothing's been done (tests).
func forget() -> void:
	_got = {}
	_n = {}
	_told = []
	_been = []
	_dirty = true
	_keep()

func has(id: String) -> bool:
	return _got.has(id)

## When it was earned (unix time), or 0.
func when(id: String) -> int:
	return int(_got.get(id, 0))

func info(id: String) -> Dictionary:
	return _by_id.get(id, {})

## How many are earned, in all or of a group.
func tally(group: String = "") -> int:
	var n := 0
	for a: Dictionary in ALL:
		if (group == "" or a["group"] == group) and has(a["id"]):
			n += 1
	return n

## How far along one with a number is: [so many, of so many], or [] if it hasn't one.
func progress(id: String) -> Array:
	var a := info(id)
	if not a.has("stat"):
		return []
	return [mini(so_far(String(a["stat"])), int(a["need"])), int(a["need"])]

func so_far(stat: String) -> int:
	return int(_n.get(stat, 0))

# ---- told to it ----

## Something's been done. `slot`: whose doing it was, if it was one keeper's alone (only
## the machine they play on has it); -1 for the crew's.
func earn(id: String, slot: int = -1) -> void:
	if _client():
		return
	_relay(["earn", id, slot])
	if slot < 0 or not Net.online() or slot == Net.my_slot:
		_earn(id)

## So many more of something.
func count(stat: String, n: int = 1) -> void:
	if _client() or n <= 0:
		return
	if Net.is_host() and Net.started:
		_to_send[stat] = int(_to_send.get(stat, 0)) + n
	_add(stat, n)

## A LAN client: what the host says has been done.
func heard(what: Array) -> void:
	if what.is_empty() or not _client():
		return
	if String(what[0]) == "earn" and _by_id.has(String(what[1])):
		if int(what[2]) < 0 or int(what[2]) == Net.my_slot:
			_earn(String(what[1]))
	elif String(what[0]) == "count" and what[1] is Dictionary:
		for stat in what[1]:
			_add(String(stat), int(what[1][stat]))

func _client() -> bool:
	return Net.is_client()

func _relay(what: Array) -> void:
	if HordeNet.is_host():
		HordeNet.send_event("earned", [what])
	else:
		Net.relay_earned(what)

# ---- kept here ----

func _add(stat: String, n: int) -> void:
	_reach(stat, so_far(stat) + n)

func _reach(stat: String, v: int) -> void:
	if v <= so_far(stat):
		return
	_n[stat] = v
	_dirty = true
	for a: Dictionary in ALL:
		if a.get("stat", "") == stat and v >= int(a["need"]):
			_earn(String(a["id"]))

func _earn(id: String, quietly: bool = false) -> void:
	if has(id) or not _by_id.has(id):
		return
	_got[id] = int(Time.get_unix_time_from_system())
	_dirty = true
	_keep()
	_steam(id)
	if quietly:
		return
	if Settings.achievement_notes:
		if _note == null or not is_instance_valid(_note):
			_note = AchievementNote.new()
			add_child(_note)
		_note.add(id)
	earned.emit(id)

# With the Steam singleton in the build (GodotSteam): the same ids, set up on Steam's side
# from docs/ACHIEVEMENTS.md.
func _steam(id: String) -> void:
	if Engine.has_singleton("Steam"):
		var steam := Engine.get_singleton("Steam")
		steam.call("setAchievement", id)
		steam.call("storeStats")

func _keep() -> void:
	if not _dirty:
		return
	_dirty = false
	_save_t = 0.0
	var d := SaveSys.load_profile()
	d["achievements"] = _got
	d["counts"] = _n
	d["told"] = _told
	d["been"] = _been
	SaveSys._save_profile(d)

func _process(delta: float) -> void:
	if _dirty:
		_save_t += delta
		if _save_t > 20.0:
			_keep()
	if not _to_send.is_empty():
		_send_t += delta
		if _send_t > 0.5:
			_send_t = 0.0
			_relay(["count", _to_send.duplicate()])
			_to_send.clear()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE or what == NOTIFICATION_APPLICATION_PAUSED:
		_keep()

func _exit_tree() -> void:
	_keep()

# What an older profile shows was already done: no notes for these.
func _catch_up(d: Dictionary) -> void:
	var chapters: Dictionary = d.get("chapters", {})
	if chapters.has("2"):
		_earn("AWAY", true)
		_earn("FIRST_NIGHT", true)
	if chapters.has("1") and d.has("best_stars"):
		_earn("KRAKEN", true)
		_earn("ROCK_NIGHT", true)
		if (d.get("unlocks", []) as Array).has("hard_light"):
			_earn("RAGING", true)
	_finds(d, true)
	_fish(true)

# ---- what's heard ----

func _on_night_held(_night: int) -> void:
	earn("FIRST_NIGHT" if Run.chapter == 2 else "ROCK_NIGHT")
	count("nights")

func _on_enemy_killed(e: Node) -> void:
	var how := String(e.get("last_hit") if e.get("last_hit") else "")
	if how == "reached":
		return
	count("kills")
	match how:
		"beam":
			count("burned")
		"trap", "poison":
			count("trapped")
		"flame", "bomb", "fire":
			count("fired")

## Whether it was a person's keeper, not one of the computer's helpers.
func person(keeper: Node) -> bool:
	return keeper != null and is_instance_valid(keeper) and keeper.get("ai") != true

func _on_did(what: String, keeper: Node) -> void:
	if what == "eggs" and person(keeper):
		earn("EGGS")

func _on_heard_out(id: String) -> void:
	if not _told.has(id):
		_told.append(id)
		_dirty = true
	_reach("told", _told.size())

# (Every machine hears of a find and a hidden place for itself. Finds are counted from the
# profile, not through Finds, which reads it once and keeps it.)
func _finds(d: Dictionary, quietly: bool = false) -> void:
	var got: Array = d.get("finds", [])
	var n := 0
	for s: String in Finds.SET_ORDER:
		var of := 0
		for id: String in Finds.ids_in(s):
			if got.has(id):
				of += 1
		n += of
		if of == Finds.PLACE_ORDER.size():
			_earn("FULL_SET", quietly)
	if n > so_far("finds"):
		_n["finds"] = n
		_dirty = true
	if n > 0:
		_earn("FIRST_FIND", quietly)
	if n == Finds.total():
		_earn("ALL_FOUND", quietly)

func _on_secret(key: String) -> void:
	if not PLACES.has(key) or _been.has(key):
		return
	_been.append(key)
	_dirty = true
	_earn("BOARDED_UP")
	_reach("places", _been.size())

## A fish has been landed (Fishing), or is in the record already.
func fish_landed(what: Dictionary) -> void:
	if not FishData.ALL.has(String(what.get("id", ""))):
		return
	_earn("FOR_THE_PAN")
	if float(what.get("kg", 0.0)) >= 10.0:
		_earn("THIS_BIG")
	_fish()

func _fish(quietly: bool = false) -> void:
	var n := FishData.kinds()
	if n > so_far("kinds"):
		_n["kinds"] = n
		_dirty = true
	if n > 0:
		_earn("FOR_THE_PAN", quietly)
	for id: String in FishData.ORDER:
		if FishData.best(id) >= 10.0:
			_earn("THIS_BIG", quietly)
	if n >= FishData.ORDER.size():
		_earn("WHOLE_COAST", quietly)
