extends SceneTree
## Headless test: plays every campaign mission by computer, several times each.
##   godot --headless --path . -s tools/mission_test.gd [-- --runs=6 --only=3 --difficulty=1 --upgrades=0..12 --file=PATH]
## Fails if a mission file has errors, never ends, can't be won, or always wins itself while the
## player does nothing at all.

var _upgrades := -1      # -1: whatever a player would have by that mission


func _init() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var runs := int(args.get("runs", "6"))
	var idle_runs := mini(runs, 6)
	_upgrades = int(args.get("upgrades", "-1"))
	var diff := int(args.get("difficulty", "1"))
	var files := Profile.mission_files()
	if args.has("file"):
		files = [args.file]
	var ok := _bad_files_are_caught()
	if files.is_empty():
		print("no mission files found")
		ok = false
	for i in files.size():
		if args.has("only") and int(args.only) != i + 1:
			continue
		var loaded := Mission.load_file(files[i])
		if not loaded.errors.is_empty():
			print(files[i], " ERRORS: ", loaded.errors)
			ok = false
			continue
		var wins := 0
		var times := []
		var whys := {}
		var losses := 0
		var plunder := 0
		for r in runs:
			var res := _play(loaded.spec, diff, i, true)
			if res.is_empty():
				print(files[i], " never ended")
				ok = false
				break
			plunder += res.plunder
			if res.won:
				wins += 1
				times.append(int(res.time))
				losses += 0 if res.stars[1] else 1
			else:
				var why: String = res.why + (" (boss at %d%%)" % res.boss_left if res.boss_left > 0 else "")
				whys[why] = whys.get(why, 0) + 1
		var idle_wins := 0
		for r in idle_runs:
			var idle := _play(loaded.spec, diff, i, false)
			if idle.is_empty():
				print(files[i], " never ended with nobody playing")
				ok = false
			elif idle.won:
				idle_wins += 1
		times.sort()
		print("%-22s won %d/%d  times %s (par %d)  lost a ship in %d wins  plunder %d  losses %s  idle wins %d/%d" % [
			Profile.id_of(files[i]), wins, runs, times, int(loaded.spec.get("par_time", 0)), losses, plunder / runs, whys, idle_wins, idle_runs])
		if wins == 0 or (idle_wins == idle_runs and diff > 0):
			ok = false
	print("PASS" if ok else "FAIL")
	quit(0 if ok else 1)


## One mission from start to finish. The ship has the upgrades a player would have by then.
func _play(spec: Dictionary, diff: int, index: int, autopilot: bool) -> Dictionary:
	var sim := Sim.new()
	sim.setup(int(spec.get("map_seed", 1)))
	sim._rng.randomize()
	sim.mode = Mission.mode_for(spec)
	sim.weather_pick = Mission.weather_for(spec)
	var me := sim.add_ship("Tester", 0, 1, false)
	var m := Mission.new(spec, diff)
	m.player_id = me.id
	sim.mission = m
	var up := [0, 0, 0, 0]
	var bought: int = _upgrades if _upgrades >= 0 else [0, 0, 1, 2, 3, 5, 6, 8][clampi(index, 0, 7)]
	for k in mini(bought, 12):
		up[[1, 0, 2, 1, 0, 2, 3, 1, 0, 2, 3, 3][k]] += 1
	m.fit_out(up, -1)
	sim.start_countdown()
	if autopilot:
		me.bot = BotBrain.new(randi(), C.Skill.NORMAL)
		me.bot.orders = "auto"
	for i in int((m.time_limit + 10.0) * 60.0):
		sim.tick(1.0 / 60.0)
		sim.take_events()
		if sim.round_state == C.Round.ENDED:
			var b: SimShip = sim.ships.get(sim.boss_id)
			sim.results["boss_left"] = int(100.0 * b.hp / b.get_meta("max_hp")) if b else 0
			return sim.results
	return {}


func _bad_files_are_caught() -> bool:
	var bad := {
		"not json": "{\"title\": \"x\" \"story\": 1}",
		"no objective": "{\"title\": \"x\"}",
		"typo": "{\"title\": \"x\", \"objectve\": {}, \"objective\": {\"type\": \"survive\"}}",
		"impossible sink": "{\"title\": \"x\", \"objective\": {\"type\": \"sink\", \"count\": 5}, \"waves\": [{\"at\": 1, \"ships\": [{\"ship\": \"sloop\", \"count\": 2}]}]}",
		"impossible escort": "{\"title\": \"x\", \"objective\": {\"type\": \"escort\", \"count\": 2}, \"allies\": [{\"ship\": \"merchant\"}]}",
		"boss missing": "{\"title\": \"x\", \"objective\": {\"type\": \"boss\"}}",
		"unknown ship": "{\"title\": \"x\", \"objective\": {\"type\": \"survive\"}, \"waves\": [{\"ships\": [{\"ship\": \"submarine\"}]}]}",
		"text number": "{\"title\": \"x\", \"time_limit\": \"60\", \"objective\": {\"type\": \"survive\"}}",
		"wrong shapes": "{\"title\": 5, \"waves\": 3, \"allies\": {}, \"messages\": [1], \"ship\": [], \"objective\": []}",
	}
	var ok := true
	for k in bad:
		if Mission.parse(bad[k]).errors.is_empty():
			print("a bad mission file got through: ", k)
			ok = false
	return ok
