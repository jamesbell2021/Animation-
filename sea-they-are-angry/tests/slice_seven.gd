extends SceneTree
## When losing the seven ends it: in the story, before the last night it does; on the last
## night the town was always going to fall, and the keepers go to the boat with nobody.
## And the way from the fast game's own ending to the crossing, with the keepers alone.
##   godot --headless --path . --script res://tests/slice_seven.gd

var fails := 0
var _ended := ""

func check(c: bool, w: String) -> void:
	print(("PASS  " if c else "FAIL  ") + w)
	if not c:
		fails += 1

func _init() -> void:
	_go.call_deferred()

# (Both kinds of frame: the town's business is done on drawn ones, and on a busy machine
# several physics steps go by in one of those.)
func _wait(frames: int) -> void:
	for i in frames:
		await physics_frame
		await process_frame

func _go() -> void:
	if FileAccess.file_exists("user://run.json"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://run.json"))
	var pl = root.get_node("Players")
	var run = root.get_node("Run")
	var stock = root.get_node("Stock")
	var cyc = root.get_node("Cycle")
	var events = root.get_node("Events")
	pl.wanted = 1
	pl.helpers = true
	run.enter_harbour = true
	change_scene_to_file("res://scenes/harbour.tscn")
	for i in 900:
		if current_scene != null and current_scene.get("player") != null and current_scene.player != null:
			break
		await process_frame
	await _wait(5)
	var main = current_scene
	cyc.running = false
	main.spawner.process_mode = Node.PROCESS_MODE_DISABLED
	events.run_ended.connect(func(reason: String, _n: int) -> void: _ended = reason)
	for v in main.villagers:
		v.go_inside()
	# The last night first (an ended run can't be gone on with).
	run.night = Rescue.night()
	cyc._enter(cyc.Phase.NIGHT)
	cyc.running = false
	for v in main.villagers:
		v.take()
	await _wait(6)
	check(run.villagers.is_empty() and run.lost.size() == 7, "all seven are gone")
	check(run.active and _ended == "" and main._evac == 2 and main.boat.waiting, "on the last night it isn't the end: the Mary Ann waits for the keepers")
	# Any night before it.
	main._evac = 0
	run.night = 1
	run.villagers = ["main"]
	for v in main.villagers:
		if v.id == "main":
			v.place(main._home_of(v), "about")
			v.take()
	check(not run.active and _ended.contains("last of the seven"), "before it, losing the last of them ends the run")

	# From the fast game's ending to the crossing.
	paused = false
	load("res://scenes/ui/horde_intro.gd").seen = true
	pl.wanted = 1
	change_scene_to_file("res://scenes/horde/horde.tscn")
	for i in 900:
		await process_frame
		if current_scene != null and current_scene != main and current_scene.get("swarm") != null and current_scene.is_node_ready():
			break
	await _wait(5)
	var g = current_scene
	g.to_crossing()
	for i in 1500:
		await process_frame
		if current_scene != null and is_instance_valid(current_scene) and current_scene.get("helm") != null:
			break
	await _wait(60)
	var e = current_scene
	check(e != null and e.get("helm") != null and Terrain.chapter == 3 and run.active, "from the fast game's end the crossing begins")
	check(e.villagers.is_empty() and e.players.size() >= 1, "with the keepers alone aboard (%d)" % e.players.size())
	print("ALL PASS" if fails == 0 else "FAILED: %d" % fails)
	Terrain.chapter = 1
	quit(1 if fails > 0 else 0)
