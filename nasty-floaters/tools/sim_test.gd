extends SceneTree
## Headless balance and sanity test: runs a full round of 20 bots as fast as possible.
##   godot --headless --path . -s tools/sim_test.gd [-- --mode=0..5 --weather=1 --skill=0..2]
## Fails (exit code 1) if nothing happens: no sinks, no deliveries, a ship stuck or off the map.
## Team Battle also checks nobody hurt a team-mate; Battle the Kraken checks the round ended
## with a winner and the Kraken really fought.

func _init() -> void:
	var mode := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mode="):
			mode = int(a.substr(7))
	var sim := Sim.new()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--weather="):
			sim.weather_pick = int(a.substr(10))
		elif a.begins_with("--skill="):
			sim.bot_skill = int(a.substr(8))
	sim.setup(12345)
	sim.mode = mode
	for i in C.MAX_SHIPS - (1 if C.is_boss_mode(mode) else 0):
		sim.add_bot()
	sim.round_minutes = 5
	sim.start_countdown()
	print("Mode: ", C.MODE_NAMES[mode])
	var friendly_hits := 0
	var kraken_hits := 0
	var shot_kinds := [0, 0, 0, 0, 0]
	var slowed := 0
	var dt := 1.0 / 60.0
	var steps := int((C.COUNTDOWN_TIME + 5 * 60 + 1) / dt)
	var stuck := {}
	var last_pos := {}
	var still := {}          # ship -> [where, for how long it's been trying to leave]
	var worst_still := 0.0
	var worst_name := ""
	var events := 0
	var snap_bytes := 0
	var t0 := Time.get_ticks_msec()
	for i in steps:
		sim.tick(dt)
		var evs := sim.take_events()
		events += evs.size()
		for e in evs:
			if e[0] == Sim.Ev.SHOT and not e[4].is_empty():
				shot_kinds[e[4][0][6]] += 1
			if e[0] == Sim.Ev.HIT and mode == C.Mode.TEAMS:
				var v: SimShip = sim.ships.get(e[2])
				var by: SimShip = sim.ships.get(e[4]) if e.size() > 4 else null
				if v and by and v != by and v.side == by.side:
					friendly_hits += 1
			if e[0] in [Sim.Ev.KRAKEN_SLAM, Sim.Ev.KRAKEN_WAVE, Sim.Ev.KRAKEN_DIVE, Sim.Ev.BOSS_SPECIAL,
					Sim.Ev.GHOST_BOAT, Sim.Ev.MONSTER_BREATH, Sim.Ev.MONSTER_STOMP, Sim.Ev.SHARK_BITE, Sim.Ev.SHARK_BREACH]:
				kraken_hits += 1
			elif e[0] == Sim.Ev.SHOT and e[2] == sim.boss_id:
				kraken_hits += 1   # the Mary Celeste's broadsides
		if sim.round_state == C.Round.ENDED:
			break
		for s in sim.ships.values():
			var from: Array = still.get(s.id, [Vector2.INF, 0.0])
			if not s.alive or s.boss or s.docked >= 0 or s.in_sail == 0:
				still.erase(s.id)
			elif s.pos.distance_to(from[0]) > 40.0:
				still[s.id] = [s.pos, 0.0]
			else:
				from[1] += dt
				if from[1] > worst_still:
					worst_still = from[1]
					worst_name = "%s at (%d, %d)" % [s.name, s.pos.x, s.pos.y]
		if i % 600 == 0:
			for s in sim.ships.values():
				if s.alive and last_pos.has(s.id) and s.pos.distance_to(last_pos[s.id]) < 20.0 and s.docked < 0:
					stuck[s.id] = stuck.get(s.id, 0) + 1
				last_pos[s.id] = s.pos
		if i % 60 == 0:
			for s in sim.ships.values():
				if s.slow_t > 0.0:
					slowed += 1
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
		var on_land: bool = sim.map.is_land(s.pos) and not (s.boss and sim.boss_kind == C.Boss.MONSTER)
		if s.pos.x < 0 or s.pos.y < 0 or s.pos.x > C.MAP_W or s.pos.y > C.MAP_H or on_land:
			off_map += 1
	print("Simulated %d s in %d ms. state=%d events=%d" % [int(sim.time), ms, sim.round_state, events])
	print("sinks=%d deliveries=%d upgrades=%d total_worth=%d off_map_or_on_land=%d max_snapshot_bytes=%d" % [sinks, dels, ups, worth, off_map, snap_bytes])
	var stuck_list := []
	for id in stuck:
		if stuck[id] >= 3:
			stuck_list.append("%s(x%d)" % [sim.ships[id].name, stuck[id]])
	print("often stationary: ", stuck_list)
	print("longest a ship under sail went nowhere: %.0f s (%s)" % [worst_still, worst_name])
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
		_:
			var fleet_dmg := 0.0
			for s2 in sim.ships.values():
				fleet_dmg += s2.damage_dealt
			var bs: SimShip = sim.ships.get(sim.boss_id)
			print("boss abilities used: ", kraken_hits, "   fleet damage to boss: ", int(fleet_dmg),
				"   boss hp: ", int(bs.hp) if bs else -1, "/", int(bs.get_meta("max_hp", 0)) if bs else -1)
			ok = sim.round_state == C.Round.ENDED and kraken_hits > 10 and off_map == 0
			if str(sim.results.get("winner", "")) == "":
				print("no winner text at the end of a boss round")
				ok = false
	if worst_still > 20.0:
		print("a ship was stuck")
		ok = false
	# Which special shots get used is luck (weapon_test.gd checks what each one does).
	print("shots by kind (round, fire, ghost, chain, grape): ", shot_kinds, "   times slowed: ", slowed)
	if sim.round_state == C.Round.ENDED:
		for r in sim.results.report:
			if r[4] > r[3] or (r[3] > 0 and r[4] == 0 and r[5] > 200):
				print("battle report doesn't add up: ", r)
				ok = false
		if sim.results.report.size() < 19:
			ok = false
	print("PASS" if ok else "FAIL")
	quit(0 if ok else 1)


func _encode_size(sim: Sim) -> int:
	var NetScript = load("res://scripts/net.gd")
	return NetScript.encode_snapshot(sim.snapshot()).size()
