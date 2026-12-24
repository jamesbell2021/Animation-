class_name Profile
## Your campaign: gold, ship upgrades and stars, saved in user://campaign.cfg.

const MISSION_DIR := "res://missions/"

static var file := "user://campaign.cfg"     # tests point this somewhere else
static var gold := 0
static var up: Array[int] = [0, 0, 0, 0]
static var lockers: Array = []               # special shot bought (C.Pick values)
static var ammo := -1                        # the one that's loaded
static var difficulty := C.Skill.NORMAL
static var stars := {}                       # mission id -> [won, no ship lost, under par]


static func load_all() -> void:
	var cfg := ConfigFile.new()
	cfg.load(file)
	gold = maxi(0, cfg.get_value("captain", "gold", 0))
	var saved: Array = cfg.get_value("captain", "upgrades", [0, 0, 0, 0])
	for i in 4:
		up[i] = clampi(saved[i], 0, C.UPGRADE_MAX) if i < saved.size() else 0
	lockers = cfg.get_value("captain", "lockers", [])
	ammo = cfg.get_value("captain", "ammo", -1)
	difficulty = clampi(cfg.get_value("captain", "difficulty", C.Skill.NORMAL), 0, 2)
	stars = cfg.get_value("captain", "stars", {})


static func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("captain", "gold", gold)
	cfg.set_value("captain", "upgrades", up)
	cfg.set_value("captain", "lockers", lockers)
	cfg.set_value("captain", "ammo", ammo)
	cfg.set_value("captain", "difficulty", difficulty)
	cfg.set_value("captain", "stars", stars)
	cfg.save(file)


static func reset() -> void:
	gold = 0
	up = [0, 0, 0, 0]
	lockers = []
	ammo = -1
	stars = {}
	save()


## The campaign's mission files in order. (Exported games list the same names.)
static func mission_files() -> Array[String]:
	var out: Array[String] = []
	for f in DirAccess.get_files_at(MISSION_DIR):
		if f.ends_with(".json"):
			out.append(MISSION_DIR + f)
	out.sort()
	return out


static func id_of(path: String) -> String:
	return path.get_file().get_basename()


static func star_count(id: String) -> int:
	return stars.get(id, []).count(true)


## Mission 1 is always open; each win opens the next.
static func is_open(index: int, files: Array[String]) -> bool:
	return index == 0 or star_count(id_of(files[index - 1])) > 0


static func buy_upgrade(kind: int) -> bool:
	if up[kind] >= C.UPGRADE_MAX or gold < C.UPGRADE_COST[up[kind]]:
		return false
	gold -= C.UPGRADE_COST[up[kind]]
	up[kind] += 1
	save()
	return true


## Buys a special shot locker, or loads / unloads one you already own.
static func use_locker(kind: int) -> bool:
	if not kind in lockers:
		if gold < C.LOCKER[kind]:
			return false
		gold -= C.LOCKER[kind]
		lockers.append(kind)
		ammo = kind
	else:
		ammo = -1 if ammo == kind else kind
	save()
	return true


## Pays out a finished mission. Returns the lines for the results screen: [[label, gold], ...].
## Losing still pays part of your plunder, so you can always afford to get stronger.
static func bank(id: String, reward: int, results: Dictionary) -> Array:
	var lines := []
	var before: Array = stars.get(id, [false, false, false])
	if results.won:
		lines.append(["Plunder", int(results.plunder)])
		var pay: float = reward * C.DIFF_REWARD[difficulty]
		if before[0]:
			lines.append(["Replay reward", int(pay * C.REPLAY_REWARD)])
		else:
			lines.append(["Mission reward", int(pay)])
		var fresh := 0
		var now := []
		for i in 3:
			now.append(before[i] or results.stars[i])
			if results.stars[i] and not before[i]:
				fresh += 1
		stars[id] = now
		if fresh > 0:
			lines.append(["%d new star%s" % [fresh, "" if fresh == 1 else "s"], fresh * C.STAR_GOLD])
	else:
		lines.append(["Plunder saved", int(results.plunder * C.LOSS_KEEP)])
	for l in lines:
		gold += l[1]
	save()
	return lines
