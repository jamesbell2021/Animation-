class_name HordeTalk
extends Node
## A word with the seven in Hold the Town (Talk, TalkStrip). In the slack water T (the
## pad's d-pad up) beside one of them opens the strip: a bit of their story, how things
## stand, and where to be when the horn goes. With the horn gone there's no time for
## that: the same key is a shout, and whoever's dawdling near enough to hear it runs.
## Every machine shows its own conversations; what they're told to do goes to the host.

const REACH := 3.2
const LEAVE := 4.0
const SHOUT := 10.0
const SHOUT_EVERY := 1.2

var game: Node
## Per seat: the strip that's open, or null.
var strips: Array = []
var _shout_t: Array = []

func _ready() -> void:
	name = "HordeTalk"
	Run.heard = {}
	for i in 4:
		strips.append(null)
		_shout_t.append(0.0)

func strip(seat: int) -> TalkStrip:
	var s: Variant = strips[seat]
	return s if s != null and is_instance_valid(s) and s.is_open() else null

## Which of them a keeper could talk to now (its number, or -1).
func near(f: Fighter) -> int:
	if not talk_open() or f.down or f.building:
		return -1
	var best := -1
	var best_d := REACH
	for i in game.folk.all.size():
		var v: HordeFolk.Folk = game.folk.all[i]
		var d := Geo.flat_dist(v.pos, f.global_position)
		if v.state == HordeFolk.OUT and d < best_d:
			best = i
			best_d = d
	return best

## A seat's controls, on their way to its keeper: takes the ones the conversation uses.
func step(seat: int, f: Fighter, c: Dictionary, delta: float) -> void:
	_shout_t[seat] = maxf(0.0, _shout_t[seat] - delta)
	var s := strip(seat)
	if s == null:
		if not c["talk"]:
			return
		var i := near(f)
		if i >= 0:
			_open(seat, f, i)
		elif game.phase == "wave" and _shout_t[seat] <= 0.0:
			_shout_t[seat] = SHOUT_EVERY
			_shout(f)
		return
	var i := _index(s.talk.id)
	var v: HordeFolk.Folk = game.folk.all[i]
	if not talk_open() or v.state != HordeFolk.OUT and not s.talk.over or f.down or c["fire"] or c["sweep"] or c["build"] or Geo.flat_dist(v.pos, f.global_position) > LEAVE:
		s.shut()
		return
	v.facing = f
	if c["next"]:
		s.move(1)
	elif c["prev"]:
		s.move(-1)
	if int(c["pick"]) > 0 and s.numbers:
		s.pick(int(c["pick"]))
	if c["talk"]:
		s.confirm()
	# E and Q move along the choices here: not the light, nor a boot.
	for a: String in ["next", "prev", "light", "kick"]:
		c[a] = false
	c["pick"] = 0

func _index(id: String) -> int:
	for i in game.folk.all.size():
		if game.folk.all[i].id == id:
			return i
	return 0

func _open(seat: int, f: Fighter, i: int) -> void:
	var v: HordeFolk.Folk = game.folk.all[i]
	var s := TalkStrip.open(self, Talk.new(v.id, f, self), f, v.rig)
	var pad := HordeInput.on_pad(seat)
	s.confirm_key = "(d-pad up)" if pad else "[T]"
	s.numbers = not pad
	if game.seats.size() > 1:
		s.beside(seat, game.seats.size())
	strips[seat] = s
	v.facing = f
	s.closed.connect(func() -> void:
		v.facing = null
		if v.rig != null:
			v.rig.look_at_point(Vector3.INF, 0.0))

func _shout(f: Fighter) -> void:
	Audio.murmur(true, 1.25, f.global_position + Vector3(0.0, 1.6, 0.0))
	if game.authority():
		if game.folk.shout(f.global_position, SHOUT) > 0:
			game.say(f, "Run!")
	else:
		HordeNet.send_folk(-1, "shout")

# ---- the place (Talk) ----

func talk_open() -> bool:
	return game.phase == "breath" and game.wave > 0 and not game.picking()

func talk_hurried(_id: String) -> bool:
	return false

## A part of a story for every couple of waves held; the last part belongs to the rock.
func talk_stage() -> int:
	return clampi(1 + game.wave / 2, 1, 3)

func talk_finds() -> Array:
	return ["hold"]

func talk_last() -> bool:
	return false

func talk_lost() -> Array:
	return game.folk.lost_ids()

func talk_orders(id: String) -> Array:
	var v: HordeFolk.Folk = game.folk.all[_index(id)]
	return ["kirk", "stay" if v.lead >= 0 else "follow"] if v.state == HordeFolk.OUT else []

func talk_order(id: String, order: String, keeper: Node) -> void:
	var i := _index(id)
	if game.authority():
		game.folk.order(i, order, (keeper as Fighter).slot)
	else:
		HordeNet.send_folk(i, order)

func talk_patch(_id: String, _keeper: Node) -> int:
	return 0

func talk_do_patch(_keeper: Node) -> void:
	pass

func talk_news(id: String) -> String:
	var hurt: bool = game.fighters.any(func(f) -> bool: return f.hp < f.max_hp * 0.6)
	var key: String = {"baird": "wave_kirk", "rennie": "wave_build", "coull": "wave_light", "duthie": "wave_soup",
		"buchan": "wave_hurt" if hurt else "well", "geddes": "wave_near", "main": "wave_kick"}.get(id, "")
	return TalkWords.NEWS.get(key, "")
