extends SceneTree
# Lost, and "Try again": the same act of the story over again, on the same sea, with whoever
# and whatever came into it. And the rock's as hard a sea as the story was begun on, however
# often the game's been shut and gone back to on the way there. And the cards it ends on are
# read before a key does anything: whoever loses in the middle of a jump is still pressing it.
# Run: godot --headless --path . --script res://tests/slice_again.gd  (overwrites user://run.json)

const CAME := {"stock": {"driftwood": 9, "bombs": 5}, "arms": [["bow", "shotgun"], ["bow"], ["bow"]],
	"villagers": ["baird", "geddes", "main"], "lost": ["coull"], "heard": {}, "difficulty": 2}

var fails := 0
var Run: Node
var Stk: Node
var Sv: Node

func check(c: bool, w: String) -> void:
	print(("PASS  " if c else "FAIL  ") + w)
	if not c:
		fails += 1

func _init() -> void:
	_go.call_deferred()

# The next scene after the one with this number (0: any), with somebody to play in it.
func _next(old: int) -> bool:
	for i in 3600:
		var s := current_scene
		if s != null and s.get_instance_id() != old and s.is_node_ready() and s.get("player") != null and Run.active:
			for j in 10:
				await physics_frame
			return true
		await physics_frame
	return false

func _space() -> void:
	for on in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = KEY_SPACE
		ev.keycode = KEY_SPACE
		ev.pressed = on
		Input.parse_input_event(ev)
		for i in 3:
			await process_frame

func _until(cond: Callable, seconds: float) -> bool:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < seconds * 1000.0:
		if cond.call():
			return true
		await process_frame
	return cond.call()

# Lost, with a finger on the jump; then the card's button, by the same key.
func _lose_and_try_again() -> bool:
	var old := current_scene
	Run.end_run("The lamp went dark.")
	for i in 3:
		await _space()
	if current_scene != old:
		check(false, "the card's still there after a jump")
		return false
	if not await _until(func() -> bool: return root.gui_get_focus_owner() == old.hud._over_btn and not old.hud._over_btn.disabled, 6.0):
		check(false, "the card's buttons work once it's been read")
		return false
	var was := old.get_instance_id()
	await _space()
	return await _next(was)

func _same_rock(who: Array, what: String) -> void:
	check(Run.story and Run.chapter == 1 and current_scene.story != null and current_scene.days != null, "%s: it's the story still, with its diary and its kraken to come" % what)
	check(Run.villagers == who, "with the same people in the camp: %s" % ", ".join(Run.villagers))
	check(Run.night == 1 and Run.difficulty == 2, "from the first night, on the same raging sea (night %d, sea %d)" % [Run.night, Run.difficulty])

func _go() -> void:
	Run = root.get_node("Run")
	Stk = root.get_node("Stock")
	Sv = root.get_node("SaveSys")
	Sv.clear_run()
	# Off the crossing, in a story begun on a raging sea and gone back to since: the title's
	# back at what it always says.
	Run.next_difficulty = 1
	Run.carry = CAME.duplicate(true)
	change_scene_to_file("res://scenes/main.tscn")
	check(await _next(0), "ashore on the rock")
	_same_rock(CAME["villagers"], "off the crossing")
	check(Stk.get_amount("driftwood") >= 9 and Stk.get_amount("bombs") == 5 and Run.arms[0].has("shotgun"), "and what came off the pier")

	Stk.set_amount("bombs", 0)
	check(await _lose_and_try_again(), "lost on the rock in the middle of a jump, and tried again when the card had been read")
	_same_rock(CAME["villagers"], "again")
	check(Run.lost == ["coull"] and Stk.get_amount("bombs") == 5 and Run.arms[0].has("shotgun"), "and what came ashore the first time")
	check(not Run.quick_start and Run.carry.is_empty(), "nothing's left over to start another game with")

	# Shut, and gone back to another day; with one of them lost since.
	Run.villagers = ["baird", "main"]
	Run.lost = ["coull", "geddes"]
	Run.advance_night(0)
	var saved: Dictionary = Sv.load_run()
	check(int(saved.get("night", 0)) == 2 and (saved.get("carry", {}) as Dictionary).get("villagers", []) == CAME["villagers"], "the save has what came ashore in it")
	var old := current_scene.get_instance_id()
	Run.rock_carry = {}
	Run.next_difficulty = 0
	Run.active = false
	reload_current_scene()
	check(await _next(old) and Run.night == 2 and Run.difficulty == 2 and Run.villagers == ["baird", "main"], "gone back to another day: as it was left")
	check(await _lose_and_try_again(), "and lost")
	_same_rock(CAME["villagers"], "tried again")

	# Begun on the rock, from the title's page: the seven of them, and so they are again.
	old = current_scene.get_instance_id()
	Sv.clear_run()
	Run.active = false
	Run.next_difficulty = 2
	Run.story_next = true
	reload_current_scene()
	check(await _next(old), "the story begun on the rock")
	var seven: Array = Run.villagers.duplicate()
	check(seven.size() == 7, "all seven of them")
	check(await _lose_and_try_again(), "lost, and tried again")
	_same_rock(seven, "again")

	# And won. The last page of the log's turned by any key, and the credits come after it.
	var rock := current_scene
	old = rock.get_instance_id()
	rock.story._on_kraken_dead()
	check(await _until(func() -> bool: return rock.get_node_or_null("StoryEnd") != null, 60.0), "the kraken's dead, and the story's told out")
	for i in 3:
		await _space()
	check(current_scene == rock and rock.get_node_or_null("StoryEnd") != null, "a page turned once too often doesn't skip the end of it")
	var back: Button = rock.get_node("StoryEnd")._button
	check(await _until(func() -> bool: return not back.disabled and root.gui_get_focus_owner() == back, 12.0) and back.modulate.a > 0.5, "the way back works when it can be seen")
	await _space()
	check(await _until(func() -> bool: return current_scene != null and current_scene.get_instance_id() != old and current_scene.is_node_ready(), 60.0), "and leads back")

	# The town, begun on a calm sea and gone back to.
	Run.end_run("Over.")
	Run.start_new()
	Run.chapter = 2
	Run.story = true
	Run.difficulty = 0
	Sv.save_run()
	Run.active = false
	Run.next_difficulty = 1
	old = current_scene.get_instance_id()
	current_scene.go_harbour(1, true)
	check(await _next(old) and Run.chapter == 2 and Run.difficulty == 0, "the town, gone back to on its calm sea")
	check(await _lose_and_try_again() and Run.chapter == 2 and Run.story, "lost, and tried again: the town")
	check(Run.difficulty == 0, "on the same calm sea (%d)" % Run.difficulty)
	Sv.clear_run()
	print("RESULT: %s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)
