extends SceneTree
# Three machines in a network game, leaving it one after another, and what the others see:
# run tests/run_leave.sh (it starts all three). `-- hold|story host|second|third`.
#
# The second player leaves in the middle of it, the way the pause menu does. The host starts
# another game with whoever's left. Then the host leaves, too: from Hold the Town by the
# menu, from the story by closing the window.

const TITLE := "res://scenes/main.tscn"

var fails := 0
var role := ""
## The second player's name.
var second := ""

func check(c: bool, w: String) -> void:
	print(("PASS  %s: " if c else "FAIL  %s: ") % role + w)
	if not c:
		fails += 1

func _init() -> void:
	_go.call_deferred()

func _wait(frames: int) -> void:
	for i in frames:
		await physics_frame

func _until(cond: Callable, frames: int = 3600) -> bool:
	for i in frames:
		if cond.call():
			return true
		await physics_frame
	return cond.call()

func _go() -> void:
	var args := OS.get_cmdline_user_args()
	role = args[1]
	var splash := root.get_node_or_null("StudioSplash")
	if splash != null:
		splash.queue_free()
	var Net = root.get_node("Net")
	await _wait(20)
	Net.fast = args[0] == "hold"
	if role == "host":
		check(Net.host("Isla") == "", "hosting")
	else:
		await _wait(60)
		check(Net.join("127.0.0.1", "Rory" if role == "second" else "Fraser") == "", "joining")
	if args[0] == "story":
		change_scene_to_file(TITLE)
	check(await _until(func() -> bool: return Net.lobby.size() == 3), "three in the lobby")
	# (Whichever of them was first to get through is the second player.)
	role = ["host", "second", "third"][Net.my_slot]
	second = Net.lobby[1]["name"]
	if role == "host":
		await _wait(20)
		Net.start_game(false)
	if args[0] == "hold":
		await _hold()
	else:
		await _story()
	print("ALL PASS" if fails == 0 else "FAILED %d" % fails)
	quit(1 if fails > 0 else 0)

# The one who's still there when the host goes: back at the title, told why.
func _host_goes() -> void:
	var Net = root.get_node("Net")
	check(await _until(func() -> bool: return not Net.online(), 900), "the host leaves, and they hear of it at once")
	check(await _until(func() -> bool: return current_scene != null and current_scene.scene_file_path == TITLE, 1800), "back to the title, not to a game by themselves")
	check(Net.last_error == "The host has left the game.", "which says why")
	check(not Net.fast and not Net.started and Net.lobby.is_empty(), "and it's all over with")

# ---- Hold the Town ----

# The town, once it's ready (not the one with this id).
func _town(not_this: int = 0) -> Node:
	await _until(func() -> bool: return current_scene != null and current_scene.get_instance_id() != not_this and current_scene.get("swarm") != null and current_scene.is_node_ready(), 7200)
	return current_scene

func _firing(_game: Node, _f: Node) -> Dictionary:
	var c: Dictionary = load("res://scenes/horde/horde_input.gd").blank()
	c["fire"] = true
	return c

func _hold() -> void:
	var Net = root.get_node("Net")
	var HNet = root.get_node("HordeNet")
	var g: Node = await _town()
	check(g.fighters.size() == 3 and g.crew() == 3 and g.seats.size() == 1 and g.seats[0].slot == Net.my_slot, "three keepers in the town, one of them this machine's")
	if role == "host":
		# (No wave: it's not about the creatures.)
		g.phase_t = 9999.0
	if role == "second":
		g.pilot = _firing
		await _until(func() -> bool: return g.swarm.puppet and g.fighters[0].hp > 0)
		await _wait(120)
		g.to_title()
		check(await _until(func() -> bool: return current_scene != null and current_scene.scene_file_path == TITLE, 1800) and not Net.online(), "leaves for the title")
		check(Net.last_error == "", "which they needn't be told")
		return
	var them: Node = g.fighters[1]
	check(await _until(func() -> bool: return them.firing), "the second's firing")
	var stood: Vector3 = them.global_position
	check(await _until(func() -> bool: return Net.lobby.size() == 2), "and leaves in the middle of it")
	await _wait(20)
	check(not them.visible and not them.firing and not them.is_in_group("fighters"), "their keeper goes from the town, gun and all")
	check(g.crew() == 2 and g.alive_fighters() == 2 and not g.over(), "which goes on for two")
	check(g.hordehud._kirk_label.text == second + " has left the game", "the screen says who it was")
	if role == "host":
		check(g.swarm._nearest_fighter(stood) != them, "nothing comes for them where they stood")
		them.revive = 0.99
		g.fighters[0].global_position = stood
		await _wait(60)
		check(them.down, "nobody gets them up")
		g._end_wave()
		g.phase_t = 9999.0
		await _wait(20)
		check(them.down and not them.visible, "nor does the wave's end")
		check(await _until(func() -> bool: return g.fighters[2].firing), "the third's still here")
	else:
		check(await _until(func() -> bool: return _apart(g.fighters[0], stood) < 0.6), "the host's keeper walks here as there")
		g.pilot = _firing
	# Another, with whoever's left.
	var was := g.get_instance_id()
	if role == "host":
		await _wait(20)
		g.again()
	g = await _town(was)
	if role == "host":
		g.phase_t = 9999.0
	check(g.fighters.size() == 2 and g.crew() == 2, "another game: two keepers")
	check(g.seats.size() == 1 and g.seats[0].slot == Net.my_slot and Net.my_slot == (0 if role == "host" else 1), "and one of them's this machine's")
	if role == "host":
		check(await _until(func() -> bool: return HNet.waiting_for() == "" and g.fighters[1].firing), "the other's the third player's")
		g.fighters[1].go_down()
		check(g.hordehud._banner.text == String(Net.lobby[1]["name"]) + " is down", "knocked down, they're called what they call themselves (%s)" % g.hordehud._banner.text)
		await _wait(60)
		g.to_title()
		await _wait(60)
	else:
		g.pilot = _firing
		check(await _until(func() -> bool: return g.hordehud._banner.text == String(Net.lobby[1]["name"]) + " is down"), "knocked down: it says so here by the same name")
		await _host_goes()

func _apart(f: Node3D, p: Vector3) -> float:
	return Vector2(f.global_position.x - p.x, f.global_position.z - p.z).length()

# ---- the story ----

# The rock, once everybody's playing on it.
func _rock(not_this: int = 0) -> Node:
	var Net = root.get_node("Net")
	await _until(func() -> bool: return current_scene != null and current_scene.get_instance_id() != not_this and Net.playing() and current_scene.players.size() == 3, 7200)
	return current_scene

func _story() -> void:
	var Net = root.get_node("Net")
	var m: Node = await _rock()
	check(m.player == m.players[Net.my_slot], "three keepers on the rock, one of them this machine's")
	root.get_node("Cycle").running = false
	if role == "second":
		await _wait(120)
		Net.leave()
		return
	check(await _until(func() -> bool: return Net.lobby.size() == 2), "the second leaves")
	if role == "host":
		check(m.players[1].ai and not m.players[2].ai, "the computer has their keeper, and only theirs")
		check(await _until(func() -> bool: return Net.held(2, "sprint")), "the third's still here")
	else:
		Input.action_press("sprint")
	# Another, with whoever's left.
	var was := m.get_instance_id()
	if role == "host":
		await _wait(20)
		Net.restart()
	m = await _rock(was)
	Input.action_release("sprint")
	check(m.player == m.players[0 if role == "host" else 1], "another game: this machine's keeper is the %s" % ("first" if role == "host" else "second"))
	if role == "host":
		check(m.players[1].remote and not m.players[1].ai and m.players[2].ai, "the second's the other player's, and the third the computer's")
		check(await _until(func() -> bool: return Net.held(1, "sprint")), "who has hold of them")
	else:
		await _wait(60)
		Input.action_press("sprint")
		await _host_goes()
