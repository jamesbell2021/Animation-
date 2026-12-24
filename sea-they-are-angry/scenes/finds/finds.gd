class_name Finds
extends RefCounted
## What the sea left: twenty-four things to find, four sets of six, one of each set in
## every place the game goes. They're kept with the profile, across runs and in both
## games; the logbook (scenes/ui/logbook.gd) shows them. The facts in the words are
## docs/STORY.md's: anything changed here must still agree with it.
##
## Where each lies, and the hidden places some are in, is FindPlaces'; what each looks
## like is FindModels'. A Find is one of them lying in the world.

const SETS := {
	"star": {"name": "Off the Guiding Star",
		"about": "Dougie Duthie's boat. Blue, with a white line. Lost on the third of November, 1971, and one boy saved off her.",
		"prize": "Dougie's gansey", "note": "Navy wool, for the keepers people play. Put it on in Settings."},
	"carved": {"name": "What Giuseppe carved",
		"about": "An Italian, held on the holm from 1940 until the May of 1945. He grew cabbages, he hung a bell on the gate, and he carved.",
		"prize": "Giuseppe's way with wire", "note": "Fences, wire and barricades stand a quarter more, in both games."},
	"kept": {"name": "The keepers before",
		"about": "There was a light on this coast long before there was a Board, and somebody sitting up beside it.",
		"prize": "Never once dry", "note": "The lamp burns a tenth less oil, and in Hold the Town the harbour light fills a fifth faster."},
	"bottle": {"name": "Letters in bottles",
		"about": "Somebody wrote one every time it came. Nobody had ever read the one before.",
		"prize": "Forewarned", "note": "Every run begins with petrol bombs in hand: two in the store, or two more each in Hold the Town."},
}
const SET_ORDER := ["star", "carved", "kept", "bottle"]

const PLACES := {
	"town": "Kirkhaven",
	"sea": "The crossing",
	"rock": "The rock",
	"camp": "The holm",
	"gull": "Gull Rock",
	"hold": "Hold the Town",
}
const PLACE_ORDER := ["town", "sea", "rock", "camp", "gull", "hold"]

## All twenty-four gives something more (the keepers' lanterns).
const EVERYTHING := {"name": "A light kept", "note": "The keepers' lanterns burn brighter and reach half as far again."}

## Each find, by "<set>_<place>": what it's called, what you do with it (the prompt's
## words), a line for the card, the rest for the logbook, and the hint shown until it's
## found.
const ALL := {
	# ---- off the Guiding Star ----
	"star_town": {"name": "The fish box", "take": "Look at the fish box",
		"card": "K 214, stencilled on the end. Peter Main came eleven miles home on this.",
		"text": "K 214, stencilled on the end, and marks all down one side where a boy of sixteen held on. They found him eleven miles out. He's had it behind the net loft ever since, the wrong way up, and he sits on it to mend. He's never told anybody what it is.",
		"hint": "Where the nets are mended, round the side."},
	"star_sea": {"name": "Her bell", "take": "Take her bell",
		"card": "It was ringing. There was nobody aboard to ring it.",
		"text": "GUIDING STAR, 1958. She went down in four hundred feet of water, and there she was, sixteen years after, lying on the top of it with her bell going. Something had brought her up to show us, the way a cat does. When it saw we had the bell, it took her back down.",
		"hint": "Listen for a bell in the fog, and steer for it."},
	"star_rock": {"name": "Her name-board", "take": "Pull the board out of the weed",
		"card": "GUIDING STAR, white on blue. It came ashore under the one light that ever did her any good.",
		"text": "White letters on blue, and the screws still in it. It's come ashore under the one light that ever did her any good. Eleven miles off, just a flicker, and whatever had hold of her let go. If the lamp had been a second sooner round. I've done that sum before. Every keeper has.",
		"hint": "In the weed at the water's edge, on the side that faces nobody."},
	"star_camp": {"name": "A spoke of her wheel", "take": "Pick up the spoke",
		"card": "Worn thin in the one place, where a thumb went.",
		"text": "Ash, and worn thin in the one place where a man's thumb went, night after night. Dougie Duthie steered with his left hand so he could smoke with the other. He'd told Morag he'd given it up.",
		"hint": "On the shore outside the wire, at the far end."},
	"star_gull": {"name": "Her masthead lamp", "take": "Take the lamp",
		"card": "The wick's been turned right up. Somebody wanted to be seen.",
		"text": "Brass, gone green, and the glass not even cracked. The wick's been turned right up, as far as it goes. The gulls had it in among their nests. It's polished on the one side, where they've been sitting on it.",
		"hint": "In among the nests."},
	"star_hold": {"name": "Dougie's tobacco tin", "take": "Take the tin",
		"card": "D. DUTHIE, scratched on the lid with a nail. Half full.",
		"text": "D. DUTHIE, scratched on the lid with a nail. He'd sworn to Morag he'd given it up, so he kept it out of the house, behind a loose stone on the pier. It's been there since the third of November, 1971. It's half full. He was coming back for it.",
		"hint": "A loose stone, on the pier."},
	# ---- what Giuseppe carved ----
	"carved_town": {"name": "A boat out of a bed leg", "take": "Look at the toy boat",
		"card": "For the bread boy. Tuesdays and Fridays.",
		"text": "Eight inches long, out of the leg of an army bed. Tam Geddes was fourteen, and he took the bread out to the camp on Tuesdays and Fridays. He sailed this in the harbour every summer until he was too old to be seen doing it. Under the keel, very small: PER TAM, 1940.",
		"hint": "The harbour master was a boy once. Look behind his office."},
	"carved_sea": {"name": "The seal", "take": "Hook it aboard",
		"card": "It floats. It floats on its back, the way they do.",
		"text": "It floats, and it floats on its back, the way they do when they're full. He must have put it in the water himself, off the end of the wire. Under one flipper there's one word cut: VAI. It's the Italian for go.",
		"hint": "Something small, floating, and not swimming."},
	"carved_rock": {"name": "The gull", "take": "Look at the carved gull",
		"card": "For the keeper of the rock, Christmas 1942. They never met.",
		"text": "For the keeper of the rock, Christmas 1942. They never met. Giuseppe had only watched the light go round, every night for two years, and he said it was like having a neighbour. One wing's been broken and mended with lamp putty, very neatly.",
		"hint": "Up beside the light, on the side away from the door."},
	"carved_camp": {"name": "The one he never showed", "take": "Take it down off the ledge",
		"card": "All arms, and two round eyes. He never showed it to anybody.",
		"text": "All arms, and two round eyes with nothing in them. He carved it in the last week of November 1944, and he left it down here with the boat they never got to use. There's a candle burnt out in front of it. You'd think he was praying to it. I think he was keeping it where he could see it.",
		"hint": "Under the holm. The quarters' floor sounds hollow."},
	"carved_gull": {"name": "The whale", "take": "Look at the whale",
		"card": "Out of a ship's plank, with the bolt hole left for its eye.",
		"text": "Out of a ship's plank, with the bolt hole left for its eye. In the June of 1943 they let six of them row out here for eggs, with one guard, who was sick the whole way. Giuseppe left this behind on purpose. He said a whale ought to have a view.",
		"hint": "Looking out to sea, from the far end."},
	"carved_hold": {"name": "The hare", "take": "Take the hare",
		"card": "The kirk's sale of work, 1943. Sixpence, and never sold.",
		"text": "Ears back, ready to go. The camp sent a box of carvings over for the kirk's sale of work in 1943, and this is the one that never sold. Sixpence. There were no hares on the holm. There was nothing on the holm that could run away. I think he missed them.",
		"hint": "Behind the kirk, where the bairns used to leave things."},
	# ---- the keepers before ----
	"kept_town": {"name": "The ten-pence cam", "take": "Look at the Board's clock",
		"card": "Off the Board's clock. This is what put the light out.",
		"text": "The size of a ten-pence piece, off the Board's clock. A bit of salt got in behind it, on a Tuesday. That's all it was. Sandy Coull says any one of us would have seen it, and wiped it with a thumb. I've kept it. I'm going to post it to them.",
		"hint": "On the pier, at the back of the light that went out."},
	"kept_sea": {"name": "An oilskin hat", "take": "Hook it aboard",
		"card": "Every keeper knows the story. Nobody ever told it with the hat in it.",
		"text": "There's a light out west where the relief boat found the lamp trimmed, the clock stopped, and three men gone. December 1900. Two of them had taken their oilskins. Every keeper knows the story. Nobody ever told it with the hat in it.",
		"hint": "A yellow thing, in the water. Pass it close."},
	"kept_rock": {"name": "The oil measure", "take": "Take the measure",
		"card": "One pint, copper. Every drop the light ever burned went through this.",
		"text": "One pint, copper, dented at the lip. Every drop the light ever burned came up that crag in a cask and went through this, and every pint was written down. Underneath, where nobody would think to look, somebody's scratched three words. NEVER ONCE DRY.",
		"hint": "There's an old door in the back of the crag. Turn the camera."},
	"kept_camp": {"name": "The white knight", "take": "Pick up the chess piece",
		"card": "Bread and candle wax. A game played by lamp, a move a night.",
		"text": "Bread and candle wax, gone as hard as stone. Herr Brandt played the keeper of the rock at chess all through the winter of 1942, a move a night, by lamp: his from the hut window, the keeper's from the gallery. It was against every rule there was, on both sides. When they went home it was Brandt's move.",
		"hint": "On the holm, where they ate."},
	"kept_gull": {"name": "The hermit's lamp", "take": "Take the stone lamp",
		"card": "A stone with a hollow in it. The hollow's still black.",
		"text": "A beach stone with a hollow ground out of it, for fish oil and a twist of moss. The hollow's still black. Somebody sat out here by himself, twelve hundred years ago, and kept this lit for whoever was on the water. Nobody paid him. Nobody asked him to. And we thought we were the first.",
		"hint": "Somebody lived on Gull Rock once. In at the low door."},
	"kept_hold": {"name": "The wick scissors", "take": "Take the scissors",
		"card": "Brass. They hung on the same nail for a hundred and twenty-eight years.",
		"text": "Brass, with a wee box on the one blade to catch the burnt end. They hung on the same nail in the harbour light from 1859 until the week the clock went in. The laddie with the clipboard took the nail out. He said there was nothing left for it to hold.",
		"hint": "Out at the harbour light."},
	# ---- letters in bottles ----
	"bottle_town": {"name": "The letter of 1858", "take": "Take the bottle",
		"card": "\"It took the dark ones. We stood on the quay and watched which ones it took.\"",
		"text": "\"To the town, whoever is in it. Forty sail were out, and some had a lamp at the masthead and some were saving the oil. It took the dark ones. We stood on the quay and watched which ones it took. So I say it plainly. Build a light on the pier, and sit up with it, and never mind the cost. Janet Duthie, Kirkhaven, November 1858.\"",
		"hint": "At the end of the strand, somebody's boarded up a hole in the rock."},
	"bottle_sea": {"name": "The letter of 1815", "take": "Hook it aboard",
		"card": "\"We fired until the guns were hot, and it minded them no more than rain.\"",
		"text": "\"His Majesty's sloop Merganser, 11th November 1815. We fired until the guns were hot, and it minded them no more than rain. It is the stern lantern it cannot bear. The master's mate has lashed himself beside it to keep it burning. If she is not come home, that is what became of her, and his name was Thomas Pirie.\"",
		"hint": "A glint on the water. It won't wait for you."},
	"bottle_rock": {"name": "The letter of 1901", "take": "Take the bottle",
		"card": "\"We do not mean to put this in the log. They would only send a doctor.\"",
		"text": "\"Rock station, 16th November 1901. It came at the change of the watch. We put the whole of the light on it, and it stopped in the water like a beast at a gate. The clockwork would not hold the lens still, so my wife and I have turned it by hand, nineteen hours. We do not mean to put this in the log. They would only send a doctor. A. Main, principal keeper.\"",
		"hint": "Down the ladder, in a crack by the path."},
	"bottle_camp": {"name": "The letter of 1944", "take": "Take the bottle",
		"card": "\"I am an engineer. I do not believe in this, and I have checked it twice.\"",
		"text": "\"To the next. It was the size of the island. It took forty-five of us, and the wire, and the huts. The boy who brings the bread has copied me the dates off the stones in the town. 1901, 1858, 1815, 1772. Every forty-three years. I am an engineer. I do not believe in this, and I have checked it twice. It will be 1987. Please be ready. Please keep the lamp. K. Brandt, November 1944.\"",
		"hint": "Up a tower, where he could see the light."},
	"bottle_gull": {"name": "The letter of 1772", "take": "Take the bottle",
		"card": "\"I took it for an island. It would not come by the fire.\"",
		"text": "\"To any that finds this. My brother and I were put out on this rock for the birds. On the ninth night of fog it rose. I took it for an island. We had the fire lit to dry the feathers, and it would not come by the fire. That is all I know. Keep a fire. Wm. Rennie, November 1772.\"",
		"hint": "Pushed into a crack, out of the wind."},
	"bottle_hold": {"name": "An empty bottle", "take": "Take the bottle",
		"card": "Clean, with a good cork, and a sheet of The Creel's paper. Nothing written on it.",
		"text": "Clean, with a good new cork, and a sheet of paper rolled up in it with THE CREEL, KIRKHAVEN at the top and nothing underneath. Somebody was going to write something. Maybe they were waiting to hear what the others had said.",
		"hint": "Behind the boards at the back of The Creel. They won't stand up to a boathook."},
}

## The sixth letter, once the other five have been read: the one the keepers write.
const LAST_LETTER := {"name": "The letter of 1987",
	"card": "\"To whoever keeps the light in 2030.\"",
	"text": "\"To whoever keeps the light in 2030. It will come up in the fog, the size of the holm. It can't abide the light in its eyes. That has been known since 1772 and written down five times, and not one of us had read the others. So here are all six, in the one bottle. You'll be told there's no need for anybody to sit up. There is. Put the kettle on, and sit up. A light kept is a promise.\""}

## What comes with each, by the way: a little of something for the store.
const WITH := {"star": ["scrap", 1], "carved": ["driftwood", 2], "kept": ["bio", 2], "bottle": ["arrows", 3]}

# ---- what's been found ----

static var _got: Array = []
static var _seen: Array = []
static var _loaded := false

static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	_got = []
	_seen = []
	var d: Dictionary = SaveSys.load_profile()
	for id in d.get("finds", []):
		if ALL.has(String(id)) and not _got.has(String(id)):
			_got.append(String(id))
	for id in d.get("finds_seen", []):
		_seen.append(String(id))

static func _keep() -> void:
	var d: Dictionary = SaveSys.load_profile()
	d["finds"] = _got.duplicate()
	d["finds_seen"] = _seen.duplicate()
	SaveSys._save_profile(d)

## Read the profile afresh (tests, and when it's been changed under us).
static func reload() -> void:
	_loaded = false
	_load()

## Put them all back (tests).
static func forget() -> void:
	_loaded = true
	_got = []
	_seen = []
	_keep()

static func has(id: String) -> bool:
	_load()
	return _got.has(id)

static func count() -> int:
	_load()
	return _got.size()

static func total() -> int:
	return ALL.size()

static func set_of(id: String) -> String:
	return id.get_slice("_", 0)

static func place_of(id: String) -> String:
	return id.get_slice("_", 1)

static func ids_in(set_id: String) -> Array:
	var out := []
	for p: String in PLACE_ORDER:
		out.append("%s_%s" % [set_id, p])
	return out

static func ids_at(place: String) -> Array:
	var out := []
	for s: String in SET_ORDER:
		out.append("%s_%s" % [s, place])
	return out

static func count_in(set_id: String) -> int:
	var n := 0
	for id: String in ids_in(set_id):
		if has(id):
			n += 1
	return n

static func count_at(place: String) -> int:
	var n := 0
	for id: String in ids_at(place):
		if has(id):
			n += 1
	return n

## Whether a set's prize is theirs (all six of it found).
static func prize(set_id: String) -> bool:
	return count_in(set_id) == PLACE_ORDER.size()

static func everything() -> bool:
	return count() == total()

## What a find says now (the sixth letter changes once the other five have been read).
static func about(id: String) -> Dictionary:
	var a: Dictionary = (ALL[id] as Dictionary).duplicate()
	if id == "bottle_hold" and has(id) and count_in("bottle") == PLACE_ORDER.size():
		a.merge(LAST_LETTER, true)
	return a

## The sets they've all six of. A run plays with whoever's in charge of it's (Run.prizes).
static func prizes() -> Array:
	return SET_ORDER.filter(func(s: String) -> bool: return prize(s))

## What each prize does, in numbers (its words are in SETS).
const STURDY := 1.25
const THRIFT := 0.9
const QUICK := 1.2
const BOMBS := 2
const LANTERN_FAR := 1.5
const LANTERN_BRIGHT := 1.35

## This person has found it. True the first time.
static func mark(id: String) -> bool:
	_load()
	if not ALL.has(id) or _got.has(id):
		return false
	_got.append(id)
	_keep()
	return true

## Not looked at in the logbook yet.
static func fresh(id: String) -> bool:
	return has(id) and not _seen.has(id)

static func fresh_count() -> int:
	_load()
	var n := 0
	for id: String in _got:
		if not _seen.has(id):
			n += 1
	return n

static func look_at(id: String) -> void:
	if fresh(id):
		_seen.append(id)
		_keep()

# ---- one of them taken ----

## Somebody's taken a find. Whoever decides what happens (this machine alone, or the
## LAN's host) calls it once; the other machines hear of it through Net or HordeNet and
## call `got`. `by`: whoever took it.
static func take(id: String, by: Node = null) -> void:
	got(id)
	if HordeNet.is_host():
		HordeNet.send_event("find", [id])
	else:
		Net.relay_find(id)
	var w: Array = WITH[set_of(id)]
	if Run.active and place_of(id) != "hold":
		Stock.add(String(w[0]), int(w[1]))
	Events.find_taken.emit(id, by)

## Record it for the person at this machine, and show them (FindCard).
static func got(id: String) -> void:
	var first := mark(id)
	if first and prize(set_of(id)) and Run.active and not Net.started:
		# The last of its set: what it brings begins now.
		Run.prizes = prizes()
		Upgrades.apply(Engine.get_main_loop())
	for f in Engine.get_main_loop().get_nodes_in_group("finds"):
		if f.id == id:
			f.gone()
	FindCard.show_for(id, first)
	Events.find_shown.emit(id, first)

## The things still to be found somewhere, for the seven to talk about (Talk).
static func missing_at(place: String) -> Array:
	return ids_at(place).filter(func(id) -> bool: return not has(id))
