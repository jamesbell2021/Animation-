extends SceneTree
## Headless test: fires each kind of shot at a target on purpose and checks what it does, then
## checks that the storm pushes ships and that harbours shelter them.
##   godot --headless --path . -s tools/weapon_test.gd

var _ok := true


func _init() -> void:
	var plain := _duel(-1, 80.0)
	var chain := _duel(C.Pick.CHAIN, 80.0)
	var grape := _duel(C.Pick.GRAPE, 80.0)
	var fire := _duel(C.Pick.FIRE, 80.0)
	var grape_far := _duel(C.Pick.GRAPE, 200.0)
	var plain_far := _duel(-1, 200.0)
	print("damage at 80:  round %.1f  chain %.1f  grape %.1f  fire %.1f     at 200:  round %.1f  grape %.1f" % [
		plain.damage, chain.damage, grape.damage, fire.damage, plain_far.damage, grape_far.damage])
	check("round shot hits", plain.damage > 0.0 and plain_far.damage > 0.0)
	check("chain shot slows", chain.slow > 0.0 and plain.slow == 0.0)
	check("chain shot is weaker", chain.damage < plain.damage and chain.damage > 0.0)
	check("a slowed ship is slower", chain.top_speed < plain.top_speed * 0.6)
	check("grapeshot fires three per cannon", grape.shots == plain.shots * C.GRAPE_PELLETS)
	check("grapeshot is best up close", grape.damage > plain.damage)
	check("grapeshot can't reach far", grape_far.damage == 0.0)
	check("fire shot burns", fire.damage > plain.damage)
	check("shots and hits are counted", plain.shots == C.BASE_CANNONS and plain.hits > 0 and plain.hits <= plain.shots)

	# Weather
	check("a storm pushes ships", _drift(C.Weather.STORM, false) > 20.0)
	check("clear skies don't", _drift(C.Weather.CLEAR, false) < 1.0)
	check("harbours shelter ships", _drift(C.Weather.STORM, true) < 1.0)
	var top := 0.0
	for i in 2000:
		top = maxf(top, C.wind(i * 0.1).length())
	check("the wind is never stronger than a ship can fight", top <= C.STORM_WIND and top < C.max_speed(0) * 0.6)
	print("PASS" if _ok else "FAIL")
	quit(0 if _ok else 1)


func _arena(weather: int) -> Sim:
	var sim := Sim.new()
	sim.setup(1)
	sim.map.islands.clear()
	sim.weather_pick = weather
	sim.add_ship("A", 0, 1, false)
	sim.add_ship("B", 1, 2, false)
	sim.start_countdown()
	while sim.round_state != C.Round.PLAYING:
		sim.tick(1.0 / 60.0)
	for id in sim.mines.keys():
		sim.mines.erase(id)
	sim.pickups.clear()
	for s in sim.ships.values():
		s.shield_t = 0.0
		s.speed = 0.0
		s.rot = 0.0
	return sim


## A fires one broadside at B, which is sitting still off its side.
func _duel(ammo: int, dist: float) -> Dictionary:
	var sim := _arena(C.Weather.CLEAR)
	var a: SimShip = sim.ships.values()[0]
	var b: SimShip = sim.ships.values()[1]
	a.pos = Vector2(1600, 700)
	b.pos = a.pos + C.side_dir(0.0, 1) * dist
	a.ammo = ammo
	sim.set_input(a.id, a.life, 0, 0.0, 0, a.in_fire[1] + 1, a.in_mine)
	var out := {"slow": 0.0, "top_speed": b.top_speed()}
	for i in 60 * 6:
		sim.tick(1.0 / 60.0)
		out.slow = maxf(out.slow, b.slow_t)
		out.top_speed = minf(out.top_speed, b.top_speed())
	out.damage = b.dmg_in
	out.shots = a.shots
	out.hits = a.hits
	return out


func _drift(weather: int, in_harbour: bool) -> float:
	var sim := _arena(weather)
	var a: SimShip = sim.ships.values()[0]
	sim.ships.values()[1].pos = Vector2(1600, 300)
	a.pos = sim.map.docks[0] + Vector2(60, 0) if in_harbour else Vector2(1600, 900)
	var from := a.pos
	var far := 0.0
	for i in 60 * 8:
		sim.tick(1.0 / 60.0)
		far = maxf(far, a.pos.distance_to(from))
	return far


func check(what: String, good: bool) -> void:
	if not good:
		_ok = false
		print("FAILED: ", what)
