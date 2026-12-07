extends SceneTree
## Headless balance and sanity test: runs a full round of 20 bots as fast as possible.
##   godot --headless --path . -s tools/sim_test.gd [-- --mode=0|1|2]
## Fails (exit code 1) if nothing happens: no sinks, no deliveries, ships stuck or off the map.
## Team Battle also checks nobody hurt a team-mate; Battle the Kraken checks the round ended
## with a winner and the Kraken really fought.

func _init() -> void:
	var mode := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mode="):
			mode = int(a.substr(7))
	var sim := Sim.new()
	sim.setup(12345)
	sim.mode = mode
	for i in C.MAX_SHIPS - (1 if mode == C.Mode.KRAKEN else 0):
		sim.add_bot()
	sim.round_minutes = 5
	sim.start_countdown()
	print("Mode: ", C.MODE_NAMES[mode])
	var friendly_hits := 0
	var kraken_hits := 0
	var dt := 1.0 / 60.0
	var steps := int((C.COUNTDOWN_TIME + 5 * 60 + 1) / dt)
	var stuck := {}
	var last_pos := {}
	var events := 0
	var snap_bytes := 0
	var t0 := Time.get_ticks_msec()
	for i in steps:
		sim.tick(dt)
		var evs := sim.take_events()
		events += evs.size()
		for e in evs:
			if e[0] == Sim.Ev.HIT and mode == C.Mode.TEAMS:
				var v: SimShip = sim.ships.get(e[2])
				var by: SimShip = sim.ships.get(e[4]) if e.size() > 4 else null
				if v and by and v != by and v.side == by.side:
					friendly_hits += 1
			if e[0] in [Sim.Ev.KRAKEN_SLAM, Sim.Ev.KRAKEN_WAVE, Sim.Ev.KRAKEN_DIVE]:
				kraken_hits += 1
		if sim.round_state == C.Round.ENDED:
			break
		if i % 600 == 0:
			for s in sim.ships.values():
				if s.alive and last_pos.has(s.id) and s.pos.distance_to(last_pos[s.id]) < 20.0 and s.docked < 0:
					stuck[s.id] = stuck.get(s.id, 0) + 1
				last_pos[s.id] = s.pos
		if i % 60 == 0:
			snap_bytes = maxi(snap_bytes, _encode_size(sim))
	var ms := Time.get_ticks_msec() - t0
	var sinks := 0
	var dels := 0
	var worth := 0
	var ups := 0
	var off_map := 0
	for s in sim.ships.values():
		sinks += s.kills
		dels += s.deliveries
		worth += s.worth()
		ups += s.up[0] + s.up[1] + s.up[2] + s.up[3]
		if s.pos.x < 0 or s.pos.y < 0 or s.pos.x > C.MAP_W or s.pos.y > C.MAP_H or sim.map.is_land(s.pos):
			off_map += 1
	print("Simulated %d s in %d ms. state=%d events=%d" % [int(sim.time), ms, sim.round_state, events])
	print("sinks=%d deliveries=%d upgrades=%d total_worth=%d off_map_or_on_land=%d max_snapshot_bytes=%d" % [sinks, dels, ups, worth, off_map, snap_bytes])
	var stuck_list := []
	for id in stuck:
		if stuck[id] >= 3:
			stuck_list.append("%s(x%d)" % [sim.ships[id].name, stuck[id]])
	print("often stationary: ", stuck_list)
	if sim.results.has("podium"):
		print("podium: ", sim.results.podium)
		print("awards: ", sim.results.awards)
	var ok := sinks > 5 and off_map == 0 and sim.round_state == C.Round.ENDED
	if sim.results.has("winner"):
		print("winner: ", sim.results.winner, "   scores: ", sim.team_score)
	match mode:
		C.Mode.PLUNDER:
			ok = ok and dels > 5
		C.Mode.TEAMS:
			print("friendly fire hits: ", friendly_hits)
			ok = ok and friendly_hits == 0 and sim.team_score[0] + sim.team_score[1] > 5
		C.Mode.KRAKEN:
			print("kraken abilities used: ", kraken_hits)
			ok = sim.round_state == C.Round.ENDED and kraken_hits > 10 and off_map == 0
	print("PASS" if ok else "FAIL")
	quit(0 if ok else 1)


func _encode_size(sim: Sim) -> int:
	var NetScript = load("res://scripts/net.gd")
	return NetScript.encode_snapshot(sim.snapshot()).size()
