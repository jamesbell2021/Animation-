class_name Talk
extends RefCounted
## A conversation between a keeper and one of the seven: what can be said, what is said
## back, and what they do about it. TalkStrip shows it; TalkWords has the words.
##
## Where it happens is the `place`: the town (harbour.gd), the camp (StoryRock) or Hold
## the Town (HordeGame). A place answers
##   talk_orders(id) -> Array of TalkWords.ORDERS keys they can be given now
##   talk_order(id, order, keeper)      do it
##   talk_stage() -> int                how many of their story's parts are open (1 to 4)
##   talk_news(id) -> String            what they know of how things stand ("" for nothing)
##   talk_hurried(id) -> bool           no time for more than a word
##   talk_patch(id, keeper) -> int      0: nothing to see to, 1: can, 2: has already today
##   talk_do_patch(keeper)              the nurse sees to them
##   talk_last() -> bool                the last day before the last night
##   talk_lost() -> Array               the ids of those lost so far, in order
##   talk_finds() -> Array              the places (Finds.PLACES) they might have noticed things in
## Run.heard keeps what has been said: how many parts of each one's story (id), that
## they've met ("id:met"), and how many of the lost they've spoken of ("id:lost").

var id := ""
var keeper: Node
var place: Object
## The conversation is over once the lines being said are done.
var over := false
## Which order they were last given in this conversation.
var ordered := ""
var _greeted := 0

func _init(p_id: String, p_keeper: Node, p_place: Object) -> void:
	id = p_id
	keeper = p_keeper
	place = p_place

func hurried() -> bool:
	return place.talk_hurried(id)

static func _heard(k: String) -> int:
	return int(Run.heard.get(k, 0))

## What they say first.
func greeting() -> Array:
	if hurried():
		return [TalkWords.HURRIED[(id.length() + Run.night + randi()) % TalkWords.HURRIED.size()]]
	var gone: Array = (place.talk_lost() as Array).filter(func(v) -> bool: return String(v) != id)
	var met := _heard(id + ":met")
	Run.heard[id + ":met"] = met + 1
	if gone.size() > _heard(id + ":lost"):
		Run.heard[id + ":lost"] = gone.size()
		return [String(TalkWords.MOURN[id]) % Villagers.name_of(String(gone[-1]))]
	if met == 0:
		return [TalkWords.FIRST[id]]
	if place.talk_last():
		return [TalkWords.LAST[id]]
	var again: Array = TalkWords.AGAIN[id]
	return [again[met % again.size()]]

## The next part of their story if it's open, or {}.
func _next_part() -> Dictionary:
	var parts: Array = TalkWords.STORY[id]
	var n := _heard(id)
	return parts[n] if n < mini(parts.size(), place.talk_stage()) else {}

## What the keeper can say now: [[key, text], ...], four at the most.
func choices() -> Array:
	var out: Array = []
	if over:
		return out
	if not hurried():
		var part := _next_part()
		if not part.is_empty():
			out.append(["story", String(part["ask"])])
		if place.talk_patch(id, keeper) > 0 and not _patch_asked:
			out.append(["patch", TalkWords.PATCH_ASK])
		if place.talk_news(id) != "" and not _news_given:
			out.append(["news", TalkWords.NEWS_ASK])
		# (Not on top of a story and the news: never more to choose from than that.)
		if out.size() < 2 and not _odd_told and _odd() != "":
			out.append(["odd", TalkWords.ODD_ASK])
	for o: String in place.talk_orders(id):
		if out.size() < 5:
			out.append([o, TalkWords.ORDERS[o]])
	return out

var _news_given := false
var _patch_asked := false
var _odd_told := false

# Something they've noticed that nobody's found yet, if they've noticed anything.
func _odd() -> String:
	if not place.has_method("talk_finds"):
		return ""
	for p: String in place.talk_finds():
		for f: String in Finds.missing_at(p):
			if (TalkWords.ODD.get(f, {}) as Dictionary).has(id):
				return String(TalkWords.ODD[f][id])
	return ""

## The keeper says it: what they answer, a line at a time.
func say(key: String) -> Array:
	match key:
		"story":
			var part := _next_part()
			if part.is_empty():
				return []
			Run.heard[id] = _heard(id) + 1
			var needs := String(part.get("needs", ""))
			var lines: Array = part["say"] if needs == "" or not (place.talk_lost() as Array).has(needs) else part["or"]
			if _heard(id) >= (TalkWords.STORY[id] as Array).size():
				Events.villager_heard_out.emit(id)
			return lines
		"odd":
			_odd_told = true
			var what := _odd()
			return [what] if what != "" else []
		"news":
			_news_given = true
			return [place.talk_news(id)]
		"patch":
			_patch_asked = true
			if place.talk_patch(id, keeper) == 2:
				return [TalkWords.PATCH_DONE]
			place.talk_do_patch(keeper)
			return [TalkWords.PATCH_SAY]
	if TalkWords.ORDERS.has(key) and (place.talk_orders(id) as Array).has(key):
		ordered = key
		over = true
		place.talk_order(id, key, keeper)
		return [TalkWords.REPLIES[id][key]]
	return []

## How many of the seven a run's keepers have heard all of.
static func heard_out() -> int:
	var n := 0
	for v: String in TalkWords.STORY:
		if _heard(v) >= (TalkWords.STORY[v] as Array).size():
			n += 1
	return n
