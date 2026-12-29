extends SceneTree
## Headless test of two fairness rules:
##   - a captain who drops out (a locked phone, a closed app, bad Wi-Fi) gets the same ship back
##   - a boss is matched to the size of the fleet, and a full class faces all of it
## tools/dropout_test.sh tests the first one again, with real copies of the game on a network.
##   godot --headless --path . -s tools/crew_test.gd

const DT := 1.0 / 60.0

var _ok := true


func _init() -> void:
	_names()
	_free_for_all()
	_team_battle()
	_full_house()
	_bosses()
	print("PASS" if _ok else "FAIL")
	quit(0 if _ok else 1)


## Players are recognised by an id on the end of their name, which older versions trim off.
func _names() -> void:
	var net = load("res://scripts/net.gd")
	for player in ["Dee", "Señor Sock", "x"]:
		var signed: String = net.sign_name(player, "0f3a99c1")
		check("%s's id survives the trip" % player, net.read_name(signed) == [player, "0f3a99c1"])
		check("an older version just sees \"%s\"" % player, signed.strip_edges() == player)
	check("a player on an older version has no id", net.read_name("Dee") == ["Dee", ""])


func _free_for_all() -> void:
	var sim := _round(C.Mode.PLUNDER, ["Ann", "Ben"], 4)
	var ann := sim.ship_of("id/Ann")
	ann.pos = Vector2(1600, 700)
	ann.gold = 500
	ann.up[0] = 1
	sim.captain_gone(ann)
	check("a dropped captain keeps their ship", sim.ships.has(ann.id) and ann.human and sim.human_count() == 1)
	check("nobody else can steer it", sim.ship_for_peer(0) == null and sim.ship_for_peer(2) == null)
	_run(sim, 60.0)
	check("the first mate takes her into port", ann.docked >= 0)
	check("and doesn't spend a coin", ann.gold >= 500 and ann.up[0] == 1 and ann.up[1] + ann.up[2] + ann.up[3] == 0)
	_run(sim, 20.0)
	check("where she waits", ann.docked >= 0 and ann.speed < 5.0)
	var gold := ann.gold
	var shots := ann.shots
	check("the host knows them when they come back", sim.ship_of("id/Ann") == ann)
	sim.captain_back(ann, 7)
	sim.set_input(ann.id, ann.life, 0, 0.0, 0, 0, 0)
	_run(sim, 1.0)
	check("same ship, same gold", sim.ship_for_peer(7) == ann and ann.bot == null and ann.gold == gold)
	check("and the guns don't go off by themselves", ann.shots == shots)
	sim.captain_gone(ann)
	sim.round_t = 0.01
	_run(sim, 1.0)
	check("they're still in the results", str(sim.results.report).contains("Ann"))
	sim.back_to_warmup()
	check("the ship's given up once the round is over", sim.ship_of("id/Ann") == null and sim.ship_of("id/Ben") != null)


## The rest of the team still needs the ship, so here the first mate fights on.
func _team_battle() -> void:
	var sim := _round(C.Mode.TEAMS, ["Ann", "Ben"], 6)
	var ann := sim.ship_of("id/Ann")
	sim.captain_gone(ann)
	_run(sim, 90.0)
	check("in a team battle the first mate fights on", ann.shots > 0)


func _full_house() -> void:
	var people := []
	for i in 18:
		people.append("P%d" % i)
	var sim := _round(C.Mode.PLUNDER, people, 2)
	sim.captain_gone(sim.ship_of("id/P3"))
	_run(sim, 1.0)
	sim.captain_gone(sim.ship_of("id/P5"))
	sim.add_ship("New1", 0, 101, false)
	sim.add_ship("New2", 0, 102, false)
	check("newcomers take the bots' places first", sim.ship_of("id/P3") != null and sim.ship_of("id/P5") != null)
	sim.add_ship("New3", 0, 103, false)
	check("then the place of whoever has been gone longest", sim.ship_of("id/P3") == null and sim.ship_of("id/P5") != null)
	sim.add_ship("New4", 0, 104, false)
	check("but never a ship with a captain aboard", sim.add_ship("New5", 0, 105, false) == null and sim.ships.size() == C.MAX_SHIPS)


func _bosses() -> void:
	for mode in [C.Mode.KRAKEN, C.Mode.GHOST, C.Mode.MONSTER, C.Mode.SHARK]:
		var kind := C.boss_kind(mode)
		var hp := {}
		var bite := {}
		for fleet in [3, 8, C.MAX_SHIPS - 1]:
			var sim := _round(mode, [], fleet)
			var boss: SimShip = sim.ships[sim.boss_id]
			var prey: SimShip = sim.ships.values().filter(func(s): return not s.boss)[0]
			hp[fleet] = boss.hp
			prey.shield_t = 0.0
			prey.harbor = -1
			prey.hp = 100.0
			sim.damage(prey, 20.0, boss.id, false)
			bite[fleet] = 100.0 - prey.hp
		check("%s: a full class faces all of it (%d hp, a 20-point hit does %.0f)" % [C.BOSS_NAMES[kind], hp[C.MAX_SHIPS - 1], bite[C.MAX_SHIPS - 1]],
			is_equal_approx(hp[C.MAX_SHIPS - 1], C.BOSS_BASE_HP[kind] + C.BOSS_HP_PER_PIRATE[kind] * (C.MAX_SHIPS - 1)) and is_equal_approx(bite[C.MAX_SHIPS - 1], 20.0))
		check("  and it's gentler on 3 ships (%d hp, %.0f) than on 8 (%d hp, %.0f)" % [hp[3], bite[3], hp[8], bite[8]],
			hp[3] < hp[8] and hp[8] < hp[C.MAX_SHIPS - 1] and bite[3] < bite[8] and bite[8] < 20.0)


## A round that has just started, with these people and some bots.
func _round(mode: int, people: Array, bots: int) -> Sim:
	var sim := Sim.new()
	sim.setup(5)
	sim.mode = mode
	for i in people.size():
		var s := sim.add_ship(people[i], i % 8, i + 2, false)
		s.who = "id/%s" % people[i]
	for i in bots:
		sim.add_bot()
	sim.start_countdown()
	while sim.round_state != C.Round.PLAYING:
		sim.tick(DT)
	return sim


func _run(sim: Sim, seconds: float) -> void:
	for i in int(seconds / DT):
		sim.tick(DT)
	sim.take_events()


func check(what: String, good: bool) -> void:
	print("  ok  " if good else "FAILED: ", what)
	_ok = _ok and good
