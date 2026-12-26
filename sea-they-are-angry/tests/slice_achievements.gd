extends SceneTree
## Achievements: the list is whole (an id Steam will take, a name, words, a badge that's
## drawn); earning and counting, and that they're kept; what an older profile can show was
## done; a LAN's client hearing of them from its host, and one keeper's own going only to
## the machine they play on; the note in the corner waiting its turn; the logbook's page.
## Then Hold the Town for real: what a kick, a drum, spikes, petrol, the harbour light and
## a wave held each count for.
##   godot --headless --path . --script res://tests/slice_achievements.gd [-- kept|hold]

var fails := 0
var A
var _aim := Vector3(1.0, 0.0, 0.0)

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func _init() -> void:
	_go.call_deferred()

func _wait(frames: int) -> void:
	for i in frames:
		await physics_frame

func _until(cond: Callable, frames: int) -> bool:
	for i in frames:
		if cond.call():
			return true
		await physics_frame
	return cond.call()

func _go() -> void:
	var splash := root.get_node_or_null("StudioSplash")
	if splash != null:
		splash.queue_free()
	A = root.get_node("Achievements")
	var part := ""
	for a in OS.get_cmdline_user_args():
		if a in ["kept", "hold"]:
			part = a
	if part != "hold":
		await _kept()
	if part != "kept":
		await _hold()
	A.forget()
	print("ALL PASS" if fails == 0 else "FAILED %d" % fails)
	quit(1 if fails > 0 else 0)

func _profile() -> Dictionary:
	return root.get_node("SaveSys").load_profile()

func _kept() -> void:
	var save = root.get_node("SaveSys")
	var net = root.get_node("Net")
	var events = root.get_node("Events")
	A.forget()
	# The list.
	var ids := {}
	var bad: Array = []
	var badges: String = FileAccess.get_file_as_string("res://scenes/ui/achievement_icon.gd")
	var allowed := RegEx.create_from_string("^[A-Z][A-Z0-9_]{2,60}$")
	for a: Dictionary in A.ALL:
		var id := String(a["id"])
		if ids.has(id) or allowed.search(id) == null or not A.GROUPS.has(a["group"]) or String(a["name"]) == "" or not String(a["text"]).ends_with(".") \
				or not badges.contains('\t\t"%s":\n' % a["icon"]) or a.has("stat") != a.has("need"):
			bad.append(id)
		ids[id] = true
	check(bad.is_empty() and ids.size() == 48, "forty-eight of them, each with an id, a name, its words and a badge %s" % str(bad))
	# Every id the game earns is one of them.
	var called := _ids_in("res://scenes") + _ids_in("res://autoload")
	var unknown := called.filter(func(x) -> bool: return not ids.has(x))
	check(called.size() > 30 and unknown.is_empty(), "and the game only ever earns those (%d places) %s" % [called.size(), str(unknown)])
	var never: Array = []
	for a: Dictionary in A.ALL:
		if not a.has("stat") and not called.has(a["id"]):
			never.append(a["id"])
	check(never.is_empty(), "and there's none it never earns %s" % str(never))
	# Earning, and keeping.
	var heard: Array = []
	var on := func(id: String) -> void: heard.append(id)
	A.earned.connect(on)
	A.earn("KIRK_BELL")
	A.earn("KIRK_BELL")
	check(heard == ["KIRK_BELL"] and A.has("KIRK_BELL") and A.tally("town") == 1, "earned once, and only once")
	check((_profile().get("achievements", {}) as Dictionary).has("KIRK_BELL"), "and kept with the profile there and then")
	A.count("kicks", 99)
	check(not A.has("THE_BOOT") and A.progress("THE_BOOT") == [99, 100], "ninety-nine kicks: %s" % str(A.progress("THE_BOOT")))
	A.count("kicks")
	check(A.has("THE_BOOT") and heard.back() == "THE_BOOT", "and the hundredth earns it")
	A.count("kills", 7)
	A._keep()
	A.reload()
	check(A.so_far("kills") == 7 and A.has("THE_BOOT") and A.when("KIRK_BELL") > 1600000000, "the count and the day are there again when it's read back")
	A.count("kills", 0)
	A.count("kills", -5)
	check(A.so_far("kills") == 7, "nothing takes from a count")
	# From the story's own events.
	var run = root.get_node("Run")
	run.chapter = 2
	events.night_held.emit(1)
	run.chapter = 1
	events.night_held.emit(1)
	check(A.has("FIRST_NIGHT") and A.has("ROCK_NIGHT") and A.so_far("nights") == 2, "a night held, in the town and on the rock")
	var told0: int = A.so_far("told")
	for who in ["rennie", "coull", "rennie"]:
		events.villager_heard_out.emit(who)
	check(A.so_far("told") == told0 + 2, "each of the seven is only heard out once")
	for key in ["smugglers", "smugglers_chest", "oilstore", "tunnel", "cell_feathers"]:
		events.secret_found.emit(key)
	check(A.has("BOARDED_UP") and A.progress("EVERY_DOOR") == [4, 5] and not A.has("EVERY_DOOR"), "a hidden place is one of five (what's in it isn't) %s" % str(A.progress("EVERY_DOOR")))
	events.secret_found.emit("keg_store")
	check(A.has("EVERY_DOOR"), "and the fifth is all of them")
	A.fish_landed({"id": "boot", "kg": 11.0})
	check(not A.has("FOR_THE_PAN"), "an old boot isn't a fish")
	A.fish_landed({"id": "cod", "kg": 10.4})
	check(A.has("FOR_THE_PAN") and A.has("THIS_BIG"), "a ten-kilo cod is")
	# An older profile: what it shows was done is there, and nothing's said of it.
	var keep := _profile()
	heard.clear()
	var old := {"chapters": {"1": 2, "2": 1}, "best_stars": 11, "unlocks": ["coat", "hard_light"], "finds": ["star_town", "star_rock", "star_camp", "star_gull", "star_sea", "star_hold", "bottle_town"], "fish": {"skate": {"n": 1, "best": 14.0}}}
	old["finds"] = []
	var F = load("res://scenes/finds/finds.gd")
	old["finds"] = F.ids_in("star") + [F.ids_in("bottle")[0]]
	save._save_profile(old)
	A.reload()
	check(A.has("AWAY") and A.has("KRAKEN") and A.has("RAGING") and A.has("FULL_SET") and A.has("THIS_BIG") and not A.has("ALL_FOUND") and A.so_far("finds") == 7, "what an older profile shows was done is there already")
	check(heard.is_empty(), "with no note for any of it %s" % str(heard))
	save._save_profile(keep)
	A.reload()
	# On a LAN: the host says, a client only listens.
	A.forget()
	heard.clear()
	net.mode = net.Mode.CLIENT
	net.my_slot = 2
	A.earn("EEL")
	A.count("kills", 50)
	check(not A.has("EEL") and A.so_far("kills") == 0, "a LAN client doesn't decide for itself")
	A.heard(["earn", "EEL", -1])
	A.heard(["earn", "NOT_A_MARK", 1])
	A.heard(["count", {"kills": 30, "kicks": 2}])
	check(A.has("EEL") and not A.has("NOT_A_MARK") and A.so_far("kills") == 30 and A.so_far("kicks") == 2, "it hears from the host, and somebody else's own isn't theirs")
	A.heard(["earn", "NOT_A_MARK", 2])
	A.heard(["earn", "NO_SUCH_THING", -1])
	A.heard([])
	check(A.has("NOT_A_MARK") and not A.has("NO_SUCH_THING"), "their own is")
	net.mode = net.Mode.OFFLINE
	net.my_slot = 0
	A.heard(["earn", "KRAKEN", -1])
	check(not A.has("KRAKEN"), "and with nobody hosting, nothing's heard")
	A.earned.disconnect(on)
	# The note.
	A.forget()
	var note = A._note
	if note != null:
		note.waiting.clear()
		note._t = 99.0
	await _wait(3)
	var hush := Node.new()
	hush.add_to_group("hush")
	root.add_child(hush)
	A.earn("EGGS")
	A.earn("CROSSING")
	note = A._note
	for i in 10:
		await process_frame
	check(note != null and note.id == "" and note.waiting == ["EGGS", "CROSSING"], "the note waits while something's being told")
	hush.free()
	for i in 4:
		await process_frame
	check(note.id == "EGGS" and note._box != null and note.waiting == ["CROSSING"], "then the first is shown")
	note._process(1.0)
	var screen: Vector2 = note.get_viewport().get_visible_rect().size
	var r: Rect2 = note._box.get_rect()
	check(r.end.x <= screen.x - 10.0 and r.end.y <= screen.y - 10.0 and r.position.x > screen.x * 0.72 and r.size.y < 100.0, "small, in the bottom right corner (%s)" % str(r))
	check(not paused, "and nothing stops for it")
	note._process(note.STAY)
	note._process(1.0)
	for i in 3:
		await process_frame
	check(note.id == "CROSSING" and note.waiting.is_empty(), "the next comes when it's gone")
	note._process(20.0)
	var settings = root.get_node("Settings")
	settings.achievement_notes = false
	A.earn("EEL")
	check(A.has("EEL") and note.waiting.is_empty(), "with the notes turned off it's kept, and nothing's shown")
	settings.achievement_notes = true
	# The logbook's page.
	A.count("kicks", 40)
	var book = load("res://scenes/ui/logbook.gd").new()
	root.add_child(book)
	await process_frame
	book.show_page(2)
	await process_frame
	check(book._cells.size() == A.ALL.size() and book._tally.text == "3 of 48", "the logbook has a page of them (%s)" % book._tally.text)
	var words := _words_in(book)
	check(words.contains("40 of 100") and not words.contains("The sea goes quiet") and words.contains("Not to be told yet"), "how far along the counted ones are, and what's not to be told")
	A.earn("KRAKEN")
	book.show_page(0)
	book.show_page(2)
	check(_words_in(book).contains("The sea goes quiet"), "until it's done")
	book.free()

func _words_in(n: Node) -> String:
	var out := ""
	for c in n.find_children("*", "Label", true, false):
		out += (c as Label).text + "\n"
	return out

# Every id that's earned by name anywhere under a folder.
func _ids_in(dir: String) -> Array:
	var out: Array = []
	var rx := RegEx.create_from_string("_?earn\\(\"([A-Z0-9_]+)\"")
	var either := RegEx.create_from_string("earn\\(\"([A-Z0-9_]+)\" if [^\\n]* else \"([A-Z0-9_]+)\"")
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			var t := FileAccess.get_file_as_string(dir + "/" + f)
			for m in rx.search_all(t):
				out.append(m.get_string(1))
			for m in either.search_all(t):
				out.append(m.get_string(2))
	for d in DirAccess.get_directories_at(dir):
		out += _ids_in(dir + "/" + d)
	return out

# ---- Hold the Town ----

func _pilot(_g: Node, f: Node) -> Dictionary:
	var c: Dictionary = load("res://scenes/horde/horde_input.gd").blank()
	c["aim"] = _aim
	c["point"] = f.global_position + _aim * 6.0
	return c

# One of them, standing where it's put.
func _mob(g: Node, at: Vector3, hp: int = 0):
	var m = g.swarm.spawn("drowned", at)
	m.state = 1
	m.speed = 0.0
	if hp > 0:
		m.hp = hp
		m.max_hp = maxi(m.max_hp, hp)
	return m

func _hold() -> void:
	A.forget()
	load("res://scenes/ui/horde_intro.gd").seen = true
	var game_script = load("res://scenes/horde/horde.gd")
	game_script.local_players = 1
	game_script.quick = false
	change_scene_to_file("res://scenes/horde/horde.tscn")
	var g: Node = null
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.get("swarm") != null and current_scene.swarm != null:
			g = current_scene
			break
	check(g != null, "Hold the Town loads")
	if g == null:
		return
	g.pilot = _pilot
	await _wait(6)
	g.phase = "breath"
	g.phase_t = 9999.0
	var f = g.fighters[0]
	var arms = load("res://scenes/horde/horde_arms.gd")
	var field = g.field
	f.global_position = Vector3(-10.0, field.height(-10.0, 2.2), 2.2)
	await _wait(3)
	# Shot: a kill, and no more than that.
	var m = _mob(g, f.global_position + Vector3(4.0, 0.0, 0.0))
	g.swarm.hurt(m, 999, _aim, 0)
	check(A.so_far("kills") == 1 and A.so_far("fired") == 0 and A.so_far("trapped") == 0, "one shot is a kill, and nothing else")
	# Kicked into its friends.
	g.swarm.clear()
	m = _mob(g, f.global_position + Vector3(1.3, 0.0, 0.0), 500)
	for i in 7:
		_mob(g, f.global_position + Vector3(2.4 + 0.45 * float(i), 0.0, 0.25 * float(i % 3 - 1)), 500)
	arms.kick(f, g, true)
	check(A.so_far("kicks") >= 1, "a kick's counted (%d)" % A.so_far("kicks"))
	var fell: bool = await _until(func() -> bool: return A.has("SKITTLES"), 200)
	check(fell, "and five over with one of them is skittles")
	# Into the sea.
	g.swarm.clear()
	var edge := Vector3(-8.0, 0.0, 5.0)
	f.global_position = Vector3(edge.x, field.height(edge.x, edge.z), edge.z - 1.4)
	_aim = Vector3(0.0, 0.0, 1.0)
	await _wait(4)
	m = _mob(g, edge, 500)
	g.swarm.set_alight(m, 0.4, 0)
	await _wait(12)
	arms.kick(f, g, true)
	await _until(func() -> bool: return m.sunk or m.state == 7, 500)
	check(m.sunk and A.so_far("sunk") == 1 and A.so_far("fired") == 0, "one kicked off the quay went back where it came from (%d)" % A.so_far("sunk"))
	_aim = Vector3(1.0, 0.0, 0.0)
	f.global_position = Vector3(-1.5, field.height(-1.5, 2.2), 2.2)
	# What's been built, and what's been set alight.
	g.swarm.clear()
	g.scrap = 60
	var build = g.build
	# (Where there's nothing standing on the quay already.)
	var at := Vector3(-14.0, 0.0, 2.0)
	while at.x > -24.0 and (build.why_not("spikes", build.cells_for("spikes", at, false), 60, 1.0) != "" or build.why_not("barrel", build.cells_for("barrel", at, false), 60, 1.0) != ""):
		at.x -= 1.0
	check(g.place(f, "spikes", build.cells_for("spikes", at, false), false), "spikes set down (at %.0f, %.0f)" % [at.x, at.z])
	m = _mob(g, build.built[0].at, 6)
	await _until(func() -> bool: return m.state >= 8, 200)
	check(A.so_far("trapped") == 1, "spikes: a trap (%d)" % A.so_far("trapped"))
	build.clear()
	g.swarm.clear()
	check(g.place(f, "barrel", build.cells_for("barrel", at, false), false), "and a drum")
	for i in 3:
		_mob(g, at + Vector3(cos(float(i) * 2.1), 0.0, sin(float(i) * 2.1)) * 1.6)
	build.damage(build.built[0], 999.0)
	check(A.so_far("trapped") >= 3, "a drum: a trap (%d)" % A.so_far("trapped"))
	build.clear()
	g.swarm.clear()
	var fired0: int = A.so_far("fired")
	m = _mob(g, at, 8)
	build.blast(at, 0, arms.BOMB_RADIUS, 60)
	check(A.so_far("fired") == fired0 + 1, "a petrol bomb: fire")
	m = _mob(g, at + Vector3(9.0, 0.0, 0.0), 5)
	g.swarm.set_alight(m, 6.0, 0)
	await _until(func() -> bool: return m.state >= 8, 400)
	check(A.so_far("fired") == fired0 + 2, "and one left to burn")
	build.clear()
	# The harbour light.
	g.swarm.clear()
	var light = g.light
	light.charge = 1.0
	var burned0: int = A.so_far("burned")
	fired0 = A.so_far("fired")
	for i in 6:
		_mob(g, f.global_position + Vector3(6.0 + cos(float(i)) * 1.5, 0.0, sin(float(i)) * 1.5))
	f.point = f.global_position + Vector3(6.0, 0.0, 0.0)
	f.ctl["point"] = f.point
	light.take(f)
	await _until(func() -> bool: return A.so_far("burned") >= burned0 + 6, 200)
	check(A.so_far("burned") == burned0 + 6 and A.so_far("fired") == fired0, "the light's six are the light's (%d burned, %d fired)" % [A.so_far("burned") - burned0, A.so_far("fired") - fired0])
	check(not A.has("CORN_IN_A_PAN"), "six isn't twenty")
	light.pops = 19
	light.left = 3.0
	light._pop(_mob(g, light.point), true)
	check(A.has("CORN_IN_A_PAN"), "twenty is")
	light.left = 0.0
	# Without a break.
	g.swarm.clear()
	g.combo = 48
	g.combo_t = 9.0
	for i in 2:
		m = _mob(g, f.global_position + Vector3(5.0 + float(i), 0.0, 0.0))
		g.swarm.hurt(m, 999, _aim, 0)
	check(A.has("DONT_STOP") and g.combo == 50, "fifty without a break")
	# Put down.
	var folk = g.folk
	folk.all[2].state = folk.CARRIED
	folk.drop(2, f.global_position)
	check(A.so_far("freed") == 1, "one of the seven put down is counted")
	# Waves.
	g.wave = 3
	g._begin_wave()
	f.hp = f.max_hp
	f._mercy = 0.0
	f.take_hit(5, f.global_position + Vector3(1.0, 0.0, 0.0))
	g._end_wave()
	check(A.has("WAVE_4") and not A.has("WAVE_8") and not A.has("NOT_A_MARK") and not A.has("BESIDE_YOU"), "the fourth wave held, with a mark on them")
	g._begin_wave()
	g._end_wave()
	check(A.has("NOT_A_MARK"), "the fifth without one")
	g.wave = 7
	g._begin_wave()
	g._end_wave()
	check(A.has("WAVE_8"), "the eighth")
	g.level = 11
	g.add_xp(g.xp_needed())
	check(A.has("OLD_HANDS") and g.level == 12, "level twelve")
	g.wave = g.WAVES - 1
	for v in folk.all:
		v.state = 2
	g._begin_wave()
	check(A.has("LAST_NIGHT") and A.has("NOBODY_TAKEN"), "the last night comes, and all seven are there to see it")
	g._finish(true)
	check(A.has("LAST_BOAT"), "and away on the Mary Ann")
