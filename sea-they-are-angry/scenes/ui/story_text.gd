class_name StoryText
extends RefCounted
## The words of the keeper's log (docs/STORY.md, "The keeper's log"), as pages for
## StoryPages: each a drawing from art/story (tools/make_story_stills.gd makes them) and
## a line or two in the head keeper's hand. A page is
## {"image": path or "", "text": String, "date": String}; the date is a small heading,
## and is left out where the entry has none.

const ART := "res://art/story/%s.png"
const SEVEN := 7
const COUNTS := ["none", "one", "two", "three", "four", "five", "six", "seven"]

## A time counted from an entry's last letter (StoryPages.AFTER_WORDS): W + 0.3 is a
## third of a second after the words are down.
const W := 100.0

## How each page is played (StoryPages reads it as the page's "dir"): what moves in the
## drawing and what is heard under it. All of it optional.
##   view   [x, y, scale, x, y, scale]: the slow move across the drawing, from and to
##          (the middle of what shows, and how much of the drawing's width shows)
##   rain   0 to 1 · storm: rain on the window, as shadow on the page, 0 to 1
##   fog    [from, to, seconds, (from when)] · fog_dir: the way it travels
##   dark   [from when, seconds, how deep]: the dark coming over from the west
##   wash   [from when, seconds, the horizon]: the sky washed blue from the west
##   beam   {"at", "len", "from"}: the light going round; with "to", held on one thing
##   sway   degrees: the drawing rides, as a boat does · writhe: what lives in it stirs
##   flash  [[when, how bright]]: lightning · jolt [[when, how hard]]: the drawing starts
##   beds   {loop: dB}: what plays under the page · cues [[when, sound, dB]]: what
##          sounds once ("-loop" as the sound stops that bed dead)
##   lamp   the oil lamp's height (1 as usual) · sweep: a beam passes over the page
const DIRECTION := {
	"intro_1": {"view": [0.5, 0.5, 1.0, 0.56, 0.44, 0.8],
		"beds": {"clock_tick": -13.0, "wind": -27.0}, "cues": [[1.2, "gull_call", -20.0]]},
	"intro_2": {"view": [0.58, 0.5, 0.86, 0.44, 0.56, 0.86],
		"beds": {"waves": -20.0, "wind": -28.0}, "cues": [[0.9, "gull_laugh", -17.0], [6.5, "gull_call", -20.0]]},
	"intro_3": {"view": [0.5, 0.52, 1.0, 0.5, 0.44, 0.84], "fog": [0.0, 0.36, 9.0, 3.4], "fog_dir": Vector2(-1.0, 0.0),
		"beds": {"clock_tick": -13.0, "wind": -19.0},
		"cues": [[3.1, "-clock_tick"], [6.2, "foghorn", -14.0], [6.8, "fog_roll", -6.0]]},
	"intro_4": {"view": [0.5, 0.5, 1.0, 0.44, 0.56, 0.66], "fog": [0.5, 0.08, 3.0, 2.2], "fog_dir": Vector2(-1.0, 0.0), "writhe": 0.8, "lamp": 0.5,
		"beds": {"wind": -22.0, "drone": -20.0},
		"cues": [[0.4, "heartbeat", -6.0], [1.8, "heartbeat", -5.0], [W + 0.15, "sting_deep", -3.0], [W + 0.9, "whisper", -10.0]],
		"flash": [[W + 0.2, 1.0], [W + 0.5, 0.6]], "jolt": [[W + 0.2, 1.0]]},
	"intro_5": {"view": [0.5, 0.5, 1.0, 0.46, 0.56, 0.8], "dark": [1.6, 6.5, 1.0],
		"beds": {"wind": -17.0},
		"cues": [[1.7, "lamp_off", -9.0], [2.9, "lamp_off", -10.0], [4.1, "lamp_off", -11.0], [5.3, "lamp_off", -12.0], [6.2, "kirk_bell", -12.0], [W + 0.2, "door_slam", -3.0]],
		"jolt": [[W + 0.25, 0.5]]},
	"intro_6": {"view": [0.5, 0.62, 0.8, 0.56, 0.42, 0.96],
		"beds": {"waves": -19.0, "wind": -26.0}, "cues": [[1.4, "gull_call", -18.0], [W + 0.2, "sting_rise", -8.0]]},
	"crossing_1": {"view": [0.5, 0.5, 1.0, 0.44, 0.56, 0.8], "rain": 0.85, "storm": 1.0, "fog": [0.05, 0.3, 9.0, 1.0], "fog_dir": Vector2(1.0, 0.0), "writhe": 0.6,
		"beds": {"rain": -13.0, "wind": -13.0},
		"flash": [[2.6, 1.0], [2.85, 0.7]], "jolt": [[2.6, 0.5]], "cues": [[2.9, "thunder", -5.0], [W + 0.2, "sting_deep", -6.0]]},
	"crossing_2": {"view": [0.42, 0.5, 0.88, 0.54, 0.56, 0.88], "rain": 0.6, "storm": 0.8, "sway": 0.35,
		"beds": {"rain": -15.0, "waves": -15.0}, "cues": [[1.6, "boat_horn", -9.0], [7.5, "thunder", -14.0]], "flash": [[7.2, 0.5]]},
	"crossing_3": {"view": [0.56, 0.54, 0.94, 0.46, 0.5, 0.78], "sway": 1.3, "rain": 0.3, "fog": [0.3, 0.12, 8.0], "fog_dir": Vector2(-1.0, 0.0),
		"beam": {"at": Vector2(0.46, 0.5), "len": 0.7, "from": 3.0},
		"beds": {"waves": -9.0, "wind": -15.0}, "cues": [[2.2, "wave_crash", -10.0], [8.4, "splash", -10.0], [8.9, "groan", -12.0], [11.5, "wave_crash", -12.0]], "jolt": [[8.5, 0.5]]},
	"crossing_4": {"view": [0.5, 0.5, 1.0, 0.48, 0.42, 0.82],
		"beam": {"at": Vector2(0.46, 0.27), "len": 0.8, "from": 2.4},
		"beds": {"waves": -15.0, "wind": -24.0, "light_hum": -26.0}, "cues": [[1.5, "gull_call", -18.0], [W + 0.2, "sting_rise", -9.0]]},
	"diary_1": {"view": [0.5, 0.56, 1.0, 0.5, 0.44, 0.8], "rain": 0.7, "storm": 1.0, "writhe": 1.6, "lamp": 0.7,
		"beds": {"rain": -15.0, "wind": -12.0},
		"flash": [[1.3, 1.0], [1.5, 0.6], [W + 0.3, 0.9]], "jolt": [[1.3, 0.7], [W + 0.3, 1.0]],
		"cues": [[0.7, "kraken_rise", -7.0], [1.6, "thunder", -5.0], [W + 0.3, "sting_deep", -4.0], [W + 0.7, "kraken_roar", -10.0]]},
	"diary_2": {"view": [0.5, 0.5, 1.0, 0.6, 0.56, 0.74], "writhe": 1.0, "lamp": 0.7,
		"beam": {"at": Vector2(0.28, 0.27), "to": Vector2(0.76, 0.71), "from": 2.6},
		"beds": {"wind": -16.0, "light_hum": -17.0}, "cues": [[2.6, "ignite", -8.0], [3.4, "kraken_blind", -8.0], [W + 0.3, "sting_rise", -10.0]],
		"flash": [[2.65, 0.5]], "jolt": [[3.4, 0.6]]},
	"dusk_1": {"view": [0.5, 0.5, 1.0, 0.5, 0.58, 0.8], "dark": [2.5, 12.0, 0.75], "lamp": 0.8,
		"beds": {"wind": -15.0, "waves": -15.0}, "cues": [[W + 0.6, "heartbeat", -4.0], [W + 2.0, "heartbeat", -3.0], [W + 3.4, "heartbeat", -2.0]]},
	"after_1": {"view": [0.5, 0.52, 0.82, 0.5, 0.5, 1.0], "fog": [0.8, 0.0, 8.0, 1.5], "fog_dir": Vector2(1.0, 0.0),
		"beds": {"waves": -17.0, "wind": -27.0}, "cues": [[1.5, "fog_roll", -10.0], [7.0, "gull_call", -17.0]]},
	"after_2": {"view": [0.5, 0.58, 0.86, 0.5, 0.46, 1.0], "wash": [2.2, 7.0, 0.77],
		"beds": {"waves": -18.0}, "cues": [[2.2, "sting_rise", -5.0], [5.0, "gull_call", -16.0], [7.5, "gull_laugh", -18.0]]},
	"after_3": {"view": [0.5, 0.42, 0.9, 0.5, 0.56, 0.84],
		"beds": {"waves": -21.0, "wind": -28.0}, "cues": [[1.2, "knock", -10.0], [9.0, "gull_call", -19.0]]},
	"": {"lamp": 0.35, "sweep": true, "beds": {"waves": -22.0}, "cues": [[W, "sting_rise", -5.0]]},
}

static func _page(id: String, text: String, date: String = "") -> Dictionary:
	return {"image": (ART % id) if id != "" else "", "text": text, "date": date, "dir": DIRECTION.get(id, {})}

## Before Act One: how Kirkhaven's light went out.
static func intro() -> Array:
	return [
		_page("intro_1", "The Board has put the harbour light on a clock. Thirty years I have kept a lamp, and a tin box with a dial is to do it for nothing.", "Kirkhaven, October 1987."),
		_page("intro_2", "They paid the three of us off on the Monday. We took rooms over The Creel and waited on the Mary Ann to carry our kit out to the rock one last time."),
		_page("intro_3", "Tuesday night the clock stuck. The harbour light never lit. Nobody noticed until the fog came in, and it came in against the wind."),
		_page("intro_4", "There was something in it."),
		_page("intro_5", "The street lamps went one after another, west to east. Mr Baird got who he could into the kirk and barred the doors."),
		_page("intro_6", "We know what a light is for. Wednesday, first light. We are going to put Kirkhaven's back."),
	]

## Between the acts: `saved` of the seven reached the boat; `lost` is the names of the rest.
## All four pages, as the log has them (the game shows them either side of the Escape:
## crossing_before as the Mary Ann leaves the pier, crossing_after as she comes in).
static func crossing(saved: int, lost: Array) -> Array:
	return crossing_before(saved, lost) + crossing_after([])

## Leaving Kirkhaven: the town lost, and who got aboard.
static func crossing_before(saved: int, lost: Array) -> Array:
	return [
		_page("crossing_1", "We could not hold it. The third night it came over the quay and up the wynds."),
		_page("crossing_2", brought_down(saved, lost)),
	]

## Coming in to the rock after the Escape: `lost_on_way` is the names of any of the seven
## taken off her deck on the crossing.
static func crossing_after(lost_on_way: Array) -> Array:
	var head := "Dod Wiseman put her head to the north-east. There is one light on this coast the Board's engineers have not reached."
	var sea := "They came up out of the water after us all the way up the coast."
	if lost_on_way.is_empty():
		sea += " We kept them off her."
	else:
		sea += " They took %s over the side." % _names(lost_on_way)
	return [
		_page("crossing_3", head + " " + sea),
		_page("crossing_4", "The rock. The old camp on the holm will shelter them. The lamp wants oil and a hand to light it, and it has both."),
	]

## The crossing's second entry: how many were brought to the boat, and who was not.
static func brought_down(saved: int, lost: Array) -> String:
	var n := clampi(saved, 0, SEVEN)
	if n >= SEVEN:
		return "We got all seven of them down to the Mary Ann."
	if n <= 0:
		return "We got none of them down to the Mary Ann. God forgive us."
	var text := "We got %s of the seven down to the Mary Ann." % COUNTS[n]
	if not lost.is_empty():
		text += " We lost %s." % _names(lost)
	return text

# "A", "A and B", "A, B and C".
static func _names(names: Array) -> String:
	var list: Array[String] = []
	for nm in names:
		list.append(String(nm))
	if list.size() == 1:
		return list[0]
	var last: String = list.pop_back()
	return "%s and %s" % [", ".join(list), last]

## On the rock, when the last pages of the internees' diary are found.
static func diary() -> Array:
	return [
		_page("diary_1", "It came up on the ninth night, the size of the holm. It took the wire and the huts.", "From the internees' diary, November 1944."),
		_page("diary_2", "The lamp was all that stopped it. It cannot abide the light in its eyes."),
	]

## The last dusk, before the kraken.
static func last_dusk() -> Array:
	return [
		_page("dusk_1", "Tonight. Everything we have is on the shingle or in our hands."),
	]

## After. The last page is the words alone.
static func after() -> Array:
	return [
		_page("after_1", "It went down at first light, and the fog went with it."),
		_page("after_2", "The sky cleared from the west. I had forgotten the colour."),
		_page("after_3", "The Board's man came out in the spring with his tin box. We showed him this log. He took the box back with him."),
		_page("", "A light kept is a promise."),
	]
