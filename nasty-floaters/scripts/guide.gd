class_name Guide
extends RefCounted
## The first mate shows new players the ropes: one tip at a time, and only when it's useful. Once
## you've done what a tip says it's ticked off for good (in settings.cfg), so nobody's told twice.
##
## To add a tip: put its words in TIPS, then say when it's useful and how to tell it's been done.

const SAY_FOR := 9.0      # seconds a tip stays up...
const REST := 14.0        # ...and how long until it's said again, if it still hasn't been done
const GAP := 1.5          # a pause for breath between tips
const NEARLY := 600.0     # this close to the port, start talking about how to stop

## Most urgent first. Words in {curly brackets} are filled in by _fill.
const TIPS := {
	"repair": {
		"phone": "She's badly hurt! Make for a port: nobody can harm us there. Stop by the pier and we'll mend her for free.",
		"pc": "She's badly hurt! Make for a port: nobody can harm us there. Stop by the pier and we'll mend her for free.",
	},
	"fire": {
		"phone": "Enemy alongside! Turn side-on to them, then hold the gun button on their side.{hits_pay}",
		"pc": "Enemy alongside! Turn side-on to them. {fire_port} fires the left guns, {fire_starboard} the right.{hits_pay}",
	},
	"dock": {
		"phone": "Nearly there! Sail into the small ring by the pier, then tap SLOWER until she stops.",
		"pc": "Nearly there! Sail into the small ring by the pier, then press {sail_down} until she stops.",
	},
	"buy": {
		"phone": "We can afford an upgrade, Captain! Tap one of these.",
		"pc": "We can afford an upgrade, Captain! Press 1 to 4, or click one.",
	},
	"sail": {
		"phone": "Left thumb on the screen: push where you want to go.",
		"pc": "Press {sail_up} to raise the sail. {steer_left} and {steer_right} steer.",
	},
	"deliver": {
		"phone": "The hold's full of cargo. Follow the arrow to {port} and we'll sell it for {pay} gold!",
		"pc": "The hold's full of cargo. Follow the arrow to {port} and we'll sell it for {pay} gold!",
	},
}
const IN_MISSIONS := ["fire", "sail"]     # the campaign's first mate explains the rest

static var on := true

var text := ""            # what the first mate is saying now ("" for nothing)
var text_t := 0.0         # how long he's been saying it
var tip := ""             # which tip that is

var _game: Game
var _todo: Array = []     # tips this player hasn't done yet
var _rest := {}           # tip -> seconds before it can be said again
var _gap := GAP
var _been_to_sea := false


static func load_saved() -> void:
	var cfg := ConfigFile.new()
	cfg.load(Settings.file)
	on = cfg.get_value("guide", "on", true)


## Turning tips on starts them again from the beginning, for the next person to pick up the phone.
static func toggle() -> void:
	on = not on
	Settings.save_value("guide", "on", on)
	if on:
		Settings.save_value("guide", "done", [])


func _init(game: Game) -> void:
	_game = game
	var cfg := ConfigFile.new()
	cfg.load(Settings.file)
	var done: Array = cfg.get_value("guide", "done", [])
	for id in TIPS:
		if not done.has(id):
			_todo.append(id)


## Called every frame for the player on this machine.
func update(delta: float) -> void:
	var me := _game.view.me()
	var state: int = _game.view.state
	if not on or _todo.is_empty() or me == null or not me.has_data or not me.alive() or me.is_boss() or state == C.Round.COUNTDOWN or state == C.Round.ENDED:
		_say("")
		return
	if int(me.f[View.S_DOCKED]) < 0:
		_been_to_sea = true
	for id in _todo.duplicate():
		if _done(id, me):
			_tick_off(id)
	# In the campaign, his orders come before his advice.
	if _game.hud.is_talking():
		_say("")
		return
	for id in _rest:
		_rest[id] -= delta
	var next := _next_tip(me)
	if tip == "":
		_gap -= delta
		if _gap <= 0.0:
			_say(next)
		return
	text_t += delta
	if next != "" and TIPS.keys().find(next) < TIPS.keys().find(tip) and text_t > 1.0:
		_say(next)        # something more urgent has come up
	elif text_t > SAY_FOR or (text_t > 4.0 and not _useful(tip, me)):
		_rest[tip] = REST
		_say("")


## The most urgent tip that would help right now, or "".
func _next_tip(me: View.VShip) -> String:
	for id in _todo:
		if (_game.mission == null or id in IN_MISSIONS) and _rest.get(id, 0.0) <= 0.0 and _useful(id, me):
			return id
	return ""


func _say(id: String) -> void:
	if tip != "" and id == "":
		_gap = GAP
	tip = id
	text = _fill(TIPS[id]["phone" if Touch.on else "pc"]) if id != "" else ""
	text_t = 0.0


func _tick_off(id: String) -> void:
	_todo.erase(id)
	if tip == id:
		_say("")
		Sfx.play("power", null, 0.5)      # that's it!
	Settings.save_value("guide", "done", TIPS.keys().filter(func(t): return not _todo.has(t)))


## Is this the moment for it?
func _useful(id: String, me: View.VShip) -> bool:
	var live: bool = _game.view.state == C.Round.PLAYING
	var speed: float = me.f[View.S_SPEED]
	match id:
		"repair": return live and _health(me) < 0.4 and not me.flag(Sim.FLAG_HARBOR)
		"fire": return live and not me.flag(Sim.FLAG_HARBOR) and _enemy_near(me)
		"dock": return live and me.flag(Sim.FLAG_CARGO) and not _docked(me) and speed > 5.0 and _trip(me) < NEARLY
		"buy": return live and _docked(me) and _can_afford(me)
		"sail": return speed < 5.0
		"deliver": return live and not C.is_boss_mode(_game.view.mode) and me.flag(Sim.FLAG_CARGO) and not _docked(me) and _trip(me) > NEARLY
	return false


## Have they got the hang of it?
func _done(id: String, me: View.VShip) -> bool:
	match id:
		"repair": return _docked(me) and _been_to_sea and _health(me) < 0.9
		"fire": return _game.view.my_hits > 0
		"dock": return _docked(me) and _been_to_sea
		"buy": return me.stats.size() > 9 and int(me.stats[6]) + int(me.stats[7]) + int(me.stats[8]) + int(me.stats[9]) > 0 and _game.mission == null
		"sail": return float(me.f[View.S_SPEED]) > 40.0
		"deliver": return me.stats.size() > 5 and int(me.stats[5]) > 0
	return false


# --- What's going on -----------------------------------------------------------------------------

func _health(me: View.VShip) -> float:
	return float(me.f[View.S_HP]) / maxf(1.0, me.f[View.S_MAXHP])


func _docked(me: View.VShip) -> bool:
	return int(me.f[View.S_DOCKED]) >= 0


## How far there is still to go with this cargo.
func _trip(me: View.VShip) -> float:
	return me.pos.distance_to(_game.view.map.docks[_game.view.cargo_port(me)])


func _can_afford(me: View.VShip) -> bool:
	for i in 4:
		var level: int = me.stats[6 + i] if me.stats.size() > 9 else 0
		if level < C.UPGRADE_MAX and int(me.f[View.S_GOLD]) >= C.UPGRADE_COST[level]:
			return true
	return false


func _enemy_near(me: View.VShip) -> bool:
	for v: View.VShip in _game.view.ships.values():
		if _game.view.is_enemy(v) and _game.view.in_sight_ship(v) and not v.flag(Sim.FLAG_HARBOR) and v.pos.distance_to(me.pos) < 230.0:
			return true
	return false


func _fill(words: String) -> String:
	var me := _game.view.me()
	var with := {"port": WorldMap.PORT_NAMES[_game.view.cargo_port(me)], "pay": _game.view.cargo_pay(me),
		"hits_pay": " Every hit pays!" if _game.view.hits_pay() else ""}
	for action in Settings.ACTIONS:
		with[action] = Settings.key_name(action)
	return words.format(with)
