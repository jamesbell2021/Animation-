extends SceneTree
## The story's boathook: three blows, one after another if the key's pressed again in time,
## each landing when the head of the hook gets there and not when the key goes down; the way
## the keeper faces, wherever the mouse is; with the whole body standing, and the legs still
## running on the run.
##   godot --headless --path . --script res://tests/slice_blows.gd

var fails := 0

func check(c: bool, w: String) -> void:
	print(("PASS  " if c else "FAIL  ") + w)
	if not c:
		fails += 1

func _init() -> void:
	_go.call_deferred()

func _wait(frames: int) -> void:
	for i in frames:
		await physics_frame

func _press(p) -> void:
	Input.action_press("attack")
	await physics_frame
	Input.action_release("attack")
	p.hp = 100

# Where the head of the hook is round the keeper: degrees from the way they face, their left
# more than nothing.
func _head_way(p) -> float:
	var fist: Transform3D = p._carry._fist_now()
	var to: Vector3 = fist.origin - fist.basis.z.normalized() * Carry.HOOK_HEAD - p.global_position
	return rad_to_deg(p.facing_dir().signed_angle_to(Vector3(to.x, 0.0, to.z), Vector3.UP))

func _go() -> void:
	if FileAccess.file_exists("user://run.json"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://run.json"))
	var pl = root.get_node("Players")
	pl.wanted = 1
	pl.helpers = false
	change_scene_to_file("res://scenes/main.tscn")
	for i in 600:
		if current_scene != null and current_scene.get("player") != null and current_scene.player != null:
			break
		await process_frame
	await _wait(3)
	var main = current_scene
	check(main != null and main.player != null, "the rock loads with a keeper")
	if main == null or main.player == null:
		quit(1)
		return
	var p = main.player
	p.camera = null
	root.get_node("Cycle").running = false
	var T = load("res://scenes/util/terrain.gd")
	var b = load("res://scenes/enemies/bloated.gd").new()
	b.lighthouse = main.lighthouse
	b.position = T.beach_point(1, 0.8)
	main.get_node("Enemies").add_child(b)
	await _wait(140)
	# It stays where it's put, and takes what it's given.
	b.set_physics_process(false)
	b.hp = 1000
	var at := Vector3(3.0, T.height_at(3.0, 8.0) + 0.1, 8.0)
	var face := func() -> void:
		p.global_position = at
		p.velocity = Vector3.ZERO
		p.facing = -PI * 0.5
		p.rotation.y = p.facing
		b.global_position = at + p.facing_dir() * 1.7
	face.call()
	await _wait(30)
	face.call()

	# ---- three in a row ----
	var hard: float = Player.ATTACK_DMG * pl.perk(p.idx, "hook_dmg")
	var clips := []
	var hurts := []
	for i in 4:
		var hp: int = b.hp
		await _press(p)
		check(b.hp == hp, "blow %d: nothing yet as the key goes down" % (i + 1))
		var n := 0
		while b.hp == hp and n < 40:
			await physics_frame
			n += 1
		clips.append(p.rig.last_shot)
		hurts.append(hp - b.hp)
		check(n >= 7 and n <= 15, "it lands %.2f s after" % (float(n) / 60.0))
		check(absf(_head_way(p)) < 35.0, "with the head of the hook in front of them (%.0f degrees round)" % _head_way(p))
		b.global_position = at + p.facing_dir() * 1.7
		b._knock = Vector3.ZERO
		while p._attack_cd > 0.0:
			await physics_frame
		p.global_position = at
	check(clips == ["swing", "swing2", "swing3", "swing"], "one way, back the other, and down; and round again (%s)" % str(clips))
	check(hurts[0] == roundi(hard) and hurts[1] == roundi(hard) and hurts[2] > hurts[0] and hurts[3] == hurts[0], "and the one brought down hurts more (%s)" % str(hurts))

	# ---- the pause ----
	await _wait(int((Player.FOLLOWS_ON + 0.1) * 60.0))
	face.call()
	await _press(p)
	await _wait(2)
	check(p.rig.last_shot == "swing" and p._blow == 1, "leave it too long, and it's the first again")

	# ---- a press that comes early ----
	while p._attack_cd > Player.EARLY - 0.05:
		await physics_frame
	await _press(p)
	check(p.rig.last_shot == "swing", "the key a little before its time")
	await _wait(int(Player.EARLY * 60.0) + 2)
	check(p.rig.last_shot == "swing2", "isn't lost: the next follows on by itself")
	await _wait(80)

	# ---- the way they face ----
	face.call()
	var hp1: int = b.hp
	p._aim = -p.facing_dir()
	p._attack_cd = 0.0
	await _press(p)
	await _wait(16)
	check(b.hp < hp1, "it goes the way they face, whichever way the mouse is")
	await _wait(70)
	face.call()
	b.global_position = at - p.facing_dir() * 1.5
	hp1 = b.hp
	await _press(p)
	await _wait(16)
	check(b.hp == hp1, "and doesn't touch what's behind them")
	await _wait(70)

	# ---- struck in the middle of it ----
	face.call()
	hp1 = b.hp
	await _press(p)
	await _wait(3)
	p._stagger_t = 0.4
	await _wait(16)
	check(b.hp == hp1, "knocked back before it lands, it doesn't")
	await _wait(80)

	# ---- standing, and on the run ----
	face.call()
	b.global_position = at + Vector3(0.0, 0.0, 30.0)
	await _wait(20)
	var stood: Vector3 = p.global_position
	await _press(p)
	await _wait(10)
	check(p.rig._planted > 0.95, "standing, they strike with their legs under it")
	await _wait(20)
	var went: float = Vector2(p.global_position.x - stood.x, p.global_position.z - stood.z).length()
	check(went > 0.15 and went < 0.4, "and it takes them a step on (%.2f m)" % went)
	await _wait(60)
	Input.action_press("move_right")
	await _wait(30)
	await _press(p)
	await _wait(10)
	check(p.rig._move > 0.6 and p.rig._planted < 0.3, "running, their legs go on running")
	Input.action_release("move_right")
	await _wait(60)
	check(p.rig.striking() < 0.0, "and it's over when it's over")
	print("ALL PASS" if fails == 0 else "FAILED %d" % fails)
	quit(1 if fails > 0 else 0)
