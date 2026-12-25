extends SceneTree
## Talking to the seven: the words are all there, a conversation runs by the keys, the
## orders are carried out in the town and in the camp, their stories open a day at a time
## and are kept with the run, and it closes when it should.
## Run: godot --headless --path . --script res://tests/slice_talk.gd

var fails := 0
var passes := 0

func check(ok: bool, what: String) -> void:
	if ok:
		passes += 1
		print("PASS  ", what)
	else:
		fails += 1
		print("FAIL  ", what)

func _until(f: Callable, frames: int) -> bool:
	for i in frames:
		if f.call():
			return true
		await physics_frame
	return f.call()

func _init() -> void:
	_go.call_deferred()

func _open(path: String) -> Node:
	change_scene_to_file(path)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == path and current_scene.get("wildlife") != null:
			for k in 20:
				await physics_frame
			return current_scene
	return null

func _press(a: String) -> void:
	Input.action_press(a)
	await physics_frame
	await physics_frame
	Input.action_release(a)
	await physics_frame

# Hear them out: E until there's something to say (or it's over).
func _listen(strip) -> void:
	for i in 40:
		if not is_instance_valid(strip) or not strip.is_open() or not strip.choices().is_empty():
			return
		strip.confirm()
		await physics_frame

func _pick(strip, key: String) -> bool:
	var c: Array = strip.choices()
	for i in c.size():
		if c[i][0] == key:
			strip.pick(i + 1)
			return true
	return false

func _go() -> void:
	var splash := root.get_node_or_null("StudioSplash")
	if splash != null:
		splash.queue_free()
	var W = load("res://scenes/people/talk_words.gd")
	var V = load("res://scenes/people/villagers.gd")
	var T = load("res://scenes/people/talk.gd")
	var Map = load("res://scenes/harbour/harbour_map.gd")
	var run := root.get_node("Run")
	var cycle := root.get_node("Cycle")
	var audio := root.get_node("Audio")

	# ---- the words ----
	var whole := true
	var longest := ""
	for id: String in V.all_ids():
		whole = whole and W.FIRST.has(id) and (W.AGAIN[id] as Array).size() == 3 and W.LAST.has(id) and String(W.MOURN[id]).count("%s") == 1 and W.HELPING.has(id)
		for o: String in W.ORDERS:
			whole = whole and W.REPLIES[id].has(o)
		whole = whole and (W.STORY[id] as Array).size() == 4
		for part: Dictionary in W.STORY[id]:
			whole = whole and part.has("ask") and (part["say"] as Array).size() >= 1 and (part.has("or") or not part.has("needs"))
			for l: String in part["say"]:
				if l.length() > longest.length():
					longest = l
	check(whole, "every one of the seven has a greeting, four parts to tell, and an answer to every order")
	check(longest.length() < 190, "and no line too long for the strip (%d letters)" % longest.length())
	check(audio._streams.has("murmur_low1") and audio._streams.has("murmur_high4"), "and a voice")

	# ---- the town ----
	run.enter_harbour = true
	var h = await _open("res://scenes/harbour.tscn")
	cycle.running = false
	check(await _until(func(): return run.active and h.player != null, 300), "Kirkhaven, by day")
	var p = h.player
	var out := 0
	for v in h.villagers:
		out += 1 if -v.rig.global_basis.z.z > 0.6 else 0
	check(out >= h.villagers.size() - 1, "they stand looking out from their doors, not at them (%d of %d)" % [out, h.villagers.size()])
	for k in h.players:
		if k != p:
			k.ai = false
			k.set_physics_process(false)
	var coull = h._villager("coull")
	p.global_position = coull.global_position + Vector3(1.0, 0.1, 0.4)
	check(await _until(func(): return p.interact_prompt().contains("Talk to Sandy Coull"), 60), "beside him: " + p.interact_prompt())
	await _press("interact")
	check(p.talking != null and coull.talking == p.talking, "[E] and they're talking")
	var strip = p.talking
	check(strip.line() == W.FIRST["coull"], "he says who he is")
	check(p.interact_prompt() == "", "no prompt in the way of it")
	check(strip._box.size.y < 130.0 and strip._box.size.x < 800.0, "in a small strip (%d by %d)" % [strip._box.size.x, strip._box.size.y])
	await _press("interact")
	check(not strip.speaking() and strip.choices().is_empty(), "[E] again: the rest of the line at once")
	await _press("interact")
	check(strip.choices().size() >= 3 and strip.choices()[0][1] == W.STORY["coull"][0]["ask"], "then what there is to say: %s" % [strip.choices().map(func(c): return c[1])])
	var weapon: String = p.arsenal.weapon
	await _press("weapon_1")
	check(strip.line() == W.STORY["coull"][0]["say"][0] and int(run.heard["coull"]) == 1, "1: he begins his story")
	check(p.arsenal.weapon == weapon, "and the number keys leave the weapons alone")
	await _listen(strip)
	check(not strip.choices().any(func(c): return c[0] == "story"), "the next part keeps for tomorrow")
	h.generator.fuel = 10.0
	check(_pick(strip, "news") and strip.line() == W.NEWS["gen_low"], "how things stand: " + strip.line())
	await _listen(strip)
	strip.move(1)
	check(strip._lit == 1, "the wheel and the d-pad move along")

	# With them.
	check(_pick(strip, "follow") and strip.line() == W.REPLIES["coull"]["follow"], "come with me: " + strip.line())
	await _listen(strip)
	check(await _until(func(): return p.talking == null and coull.order == "follow", 60), "and it closes")
	var from: Vector3 = coull.global_position
	p.global_position = Vector3(from.x + 14.0, p.global_position.y, from.z + 1.0)
	Engine.time_scale = 4.0
	check(await _until(func(): return coull.global_position.distance_to(p.global_position) < 2.6, 900), "he comes along the quay (%.1f m)" % coull.global_position.distance_to(from))
	Engine.time_scale = 1.0
	var Vill = load("res://scenes/people/villager.gd")
	check(Vill.helping(p) == coull, "and holds the other end for a job")
	p._start_job("hammer", h.kirk)
	p._work(0.1)
	check(absf(p._job_t - 0.1 * p.work_speed() * p.HAND) < 0.001, "which goes half as fast again")
	p._end_job(false)

	# Walk away from a talk.
	coull.talk_to(p)
	strip = p.talking
	p.global_position += Vector3(6.0, 0.0, 0.0)
	await physics_frame
	await physics_frame
	# (It fades and is gone in a quarter of a second, which on a busy machine may be now.)
	check(p.talking == null and (not is_instance_valid(strip) or not strip.is_open()), "walk away and it's over")
	p.global_position -= Vector3(6.0, 0.0, 0.0)
	coull.talk_to(p)
	p.take_damage(5, p.global_position + Vector3.RIGHT)
	check(p.talking == null or not p.talking.is_open(), "so is being hit")
	await _until(func(): return coull.talking == null and p.talking == null and p.rig != null and not p.rig.is_ragdoll(), 200)

	# Over the shoulder, the view comes round so that neither of them hides the other.
	var Director = load("res://scenes/world/camera_director.gd")
	for k in h.players:
		k.ai = k != p
	coull.place(h._home_of(coull), "about")
	p.global_position = coull.global_position + Vector3(1.6, 0.1, 0.0)
	p.velocity = Vector3.ZERO
	check(await _until(func(): return coull._by == p and (-coull.rig.global_basis.z).dot((p.global_position - coull.global_position).normalized()) > 0.8, 200), "somebody right beside him, he turns to")
	h.director.set_view(1)
	await _until(func(): return Director.looking and Director.eye.blend >= 1.0, 240)
	coull.talk_to(p)
	for i in 100:
		await physics_frame
	var cam: Camera3D = h.director.main_camera
	var wide: float = root.get_visible_rect().size.x
	var me_at: float = cam.unproject_position(p.global_position + Vector3(0.0, 1.5, 0.0)).x / wide
	var him_at: float = cam.unproject_position(coull.global_position + Vector3(0.0, 1.5, 0.0)).x / wide
	check(Director.eye.with == coull and me_at > 0.05 and him_at < 0.95 and absf(him_at - me_at) > 0.12, "over the shoulder, the two of them side by side (%.2f and %.2f across)" % [me_at, him_at])
	if p.talking != null:
		p.talking.shut()
	await _until(func(): return coull.talking == null and p.talking == null, 60)
	h.director.set_view(0)
	await _until(func(): return Director.eye.blend <= 0.0 and Director.eye.with == null, 240)
	check(not Director.looking, "and back overhead")
	for k in h.players:
		k.ai = false

	# To the kirk, and home.
	coull.talk_to(p)
	await _listen(p.talking)
	check(_pick(p.talking, "kirk"), "to the kirk")
	Engine.time_scale = 6.0
	check(await _until(func(): return coull.state == "inside", 2500), "and he goes in at the kirk door")
	Engine.time_scale = 1.0
	check(h._villager("baird").talk_to(p) != null, "the minister next")
	p.global_position = h._villager("baird").global_position + Vector3(1.0, 0.1, 0.0)
	await _until(func(): return p.talking == null, 60)
	run.night = 3
	run.heard["baird"] = 1
	var talk = T.new("baird", p, h)
	check(talk.greeting() != [W.FIRST["baird"]], "he knows us now")
	check(talk.say("story") == W.STORY["baird"][1]["say"] and talk.say("story") == W.STORY["baird"][2]["say"] and talk.say("story") == [], "by the third day, three parts of it, and the last waits for the rock")

	# The nurse.
	p.hp = 20
	run.patched = {}
	talk = T.new("buchan", p, h)
	talk.greeting()
	check(talk.choices().any(func(c): return c[0] == "patch"), "hurt, the nurse can be asked")
	talk.say("patch")
	check(p.hp == 20 + V.PATCH, "and sees to it (%d)" % p.hp)
	p.hp = 20
	check(T.new("buchan", p, h).say("patch") == [W.PATCH_DONE] and p.hp == 20, "once a day")

	# When one is gone the others speak of it, once.
	h._villager("main").take()
	talk = T.new("duthie", p, h)
	check(talk.greeting()[0].contains("Peter Main"), "one lost: " + String(W.MOURN["duthie"]) % "Peter Main")
	check(not T.new("duthie", p, h).greeting()[0].contains("Peter Main"), "said once")
	run.heard["duthie"] = 3
	var rockish := _Rockish.new()
	rockish.lost = run.lost
	check(T.new("duthie", p, rockish).say("story") == W.STORY["duthie"][3]["or"], "and her story ends another way without him")

	# The last night: bring them down yourself.
	var isla = h._villager("rennie")
	run.night = 3
	h._begin_evacuation()
	isla.place(Vector3(2.0, 0.0, 6.0), "about")
	check(h.talk_orders("rennie") == ["boat", "follow"], "at the horn: to the boat, or with me")
	h.talk_order("rennie", "follow", p)
	p.hp = p.max_hp
	p.global_position = h._ground(h.BOARD_AT.x, h.BOARD_AT.y) + Vector3(0.0, 0.2, -1.0)
	Engine.time_scale = 5.0
	check(await _until(func(): return isla.state == "aboard" or isla.state == "lost", 1500) and isla.state == "aboard", "she's brought to the boat and goes aboard")
	Engine.time_scale = 1.0

	# It's kept with the run.
	var snap: Dictionary = root.get_node("SaveSys").snapshot()
	check(int(snap["heard"]["baird"]) == 3, "what's been heard is saved")
	run.start_loaded(JSON.parse_string(JSON.stringify(snap)))
	check(run.heard["baird"] is int and run.heard["baird"] == 3, "and read back")

	# ---- the camp ----
	cycle.stop()
	run.active = false
	run.enter_harbour = false
	run.carry = {"stock": {}, "arms": [], "villagers": ["baird", "rennie", "coull", "duthie", "geddes"], "lost": ["main", "buchan"], "heard": {"geddes": 3.0, "geddes:met": 2.0, "geddes:lost": 2.0}, "difficulty": 1}
	var g = await _open("res://scenes/main.tscn")
	cycle.running = false
	check(await _until(func(): return g.story != null and g.player != null and g.story.people.size() > 0, 300), "the rock, by day")
	p = g.player
	for k in g.players:
		if k != p:
			k.set_physics_process(false)
	var tam = g.story._person("geddes")
	var said: Array = []
	root.get_node("Events").villager_heard_out.connect(func(id): said.append(id))
	run.heard["geddes"] = 3
	talk = T.new("geddes", p, g.story)
	check(talk.say("story") == W.STORY["geddes"][3]["say"] and said == ["geddes"] and T.heard_out() == 1, "on the rock he finishes it")
	p.global_position = tam.global_position + Vector3(0.9, 0.2, 0.4)
	check(await _until(func(): return p.interact_prompt().contains("Tam Geddes"), 90), "in the camp: " + p.interact_prompt())
	g.story.talk_order("geddes", "follow", p)
	var gate: Vector3 = g.camp.generator.global_position
	p.global_position = Vector3(gate.x - 1.6, gate.y + 0.2, gate.z + 1.6)
	Engine.time_scale = 4.0
	check(await _until(func(): return tam.global_position.distance_to(p.global_position) < 2.8, 900), "he comes across the camp")
	p.global_position = Vector3(0.0, 20.0, 8.0)
	check(await _until(func(): return tam.order != "follow", 200), "but not over the bridge")
	g.story.talk_order("geddes", "hut", p)
	check(await _until(func(): return tam.state == "inside", 900), "and indoors when he's told")
	Engine.time_scale = 1.0
	# ---- Hold the Town ----
	cycle.stop()
	run.active = false
	load("res://scenes/ui/horde_intro.gd").seen = true
	var o = await _open("res://scenes/horde/horde.tscn")
	check(o != null and o.talk != null, "Hold the Town")
	o._plan = []
	o.wave = 2
	o._end_wave()
	o.phase_t = 60.0
	var f = o.seats[0]
	var rennie = o.folk.all[1]
	Engine.time_scale = 4.0
	check(await _until(func(): return rennie.did, 900), "Isla Rennie does her good turn")
	Engine.time_scale = 1.0
	f.global_position = rennie.pos + Vector3(1.4, 0.0, 0.0)
	check(o.talk.near(f) == 1, "beside her")
	rennie.say_t = 0.0
	await physics_frame
	await physics_frame
	check(rennie.tag.text.contains("[T]"), "her name says how: " + rennie.tag.text)
	var c: Dictionary = load("res://scenes/horde/horde_input.gd").blank()
	c["talk"] = true
	o.talk.step(0, f, c, 0.016)
	strip = o.talk.strip(0)
	check(strip != null and strip.line() == W.FIRST["rennie"], "T: they're talking")
	await _listen(strip)
	check(strip.choices().any(func(q): return q[0] == "story") and strip.choices().any(func(q): return q[0] == "follow"), "a story, how things stand, and where to be")
	check(_pick(strip, "follow") and rennie.lead == f.slot, "stay by me")
	await _listen(strip)
	await _until(func(): return o.talk.strip(0) == null, 60)
	var was: Vector3 = rennie.pos
	f.global_position = o.folk._spot(Vector2(was.x + 9.0, was.z))
	Engine.time_scale = 3.0
	check(await _until(func(): return rennie.pos.distance_to(f.global_position) < 3.0, 600), "and she does (%.1f m)" % rennie.pos.distance_to(was))
	Engine.time_scale = 1.0
	o.folk.order(4, "kirk", 0)
	check(o.folk.all[4].state == o.folk.RUNNING, "another sent up to the kirk before the horn")
	o.folk.call_in(5)
	check(rennie.state == o.folk.RUNNING and rennie.dawdle == 0.0, "the horn: whoever's with you runs at once")
	var slow: Array = o.folk.all.filter(func(q): return q.dawdle > 0.0)
	check(slow.size() == 5, "others don't (%d)" % slow.size())
	o.phase = "wave"
	var at: Vector3 = slow[0].pos
	f.global_position = at + Vector3(1.0, 0.0, 0.0)
	c = load("res://scenes/horde/horde_input.gd").blank()
	c["talk"] = true
	o.talk.step(0, f, c, 0.016)
	check(slow[0].dawdle == 0.0 and o.talk.strip(0) == null, "T in a wave is a shout: they run")
	var bytes: PackedByteArray = o.folk.snap()
	check(bytes[0] & 0x0F == o.folk.all[0].state, "and the LAN's snapshot still reads")
	print("talk: %d ok, %d failed" % [passes, fails])
	quit(1 if fails > 0 else 0)

class _Rockish extends RefCounted:
	var lost: Array = []
	func talk_stage() -> int: return 4
	func talk_lost() -> Array: return lost
	func talk_hurried(_id) -> bool: return false
	func talk_last() -> bool: return false
	func talk_orders(_id) -> Array: return []
	func talk_patch(_id, _k) -> int: return 0
	func talk_news(_id) -> String: return ""
