extends SceneTree
## The fishing (scenes/fishing): what takes which bait and where, casting, striking too
## soon and too late, breaking the line and going slack on it, playing a fish in and
## keeping it or putting it back, the records, the seal, the shoal at the top, real
## buttons, and the evening's end three ways (it lets go when the light comes round; the
## line's cut; there was no line in). Stepped by hand, so an evening takes a second.
##   godot --headless --path . --script res://tests/slice_fishing.gd

const DT := 1.0 / 60.0

var fails := 0
var FD
var A
var D
var day
var f
var a
var lost := []
var got := []
var kept := []
var put_back := []

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func _init() -> void:
	_go.call_deferred()

# So many seconds go by, or till something's so. Nothing's drawn and nobody waits.
func _on(seconds: float, until := Callable()) -> bool:
	for i in int(seconds * 60.0):
		if until.is_valid() and until.call():
			return true
		f._physics_process(DT)
		day._physics_process(DT)
		day._process(DT)
	return until.is_valid() and until.call()

func _hands(c: Dictionary) -> void:
	f.pilot = func() -> Dictionary:
		var o := {"fire": false, "hit": false, "back": false, "lean": 0.0, "turn": 0.0}
		o.merge(c, true)
		return o

# Somebody who knows what they're doing.
func _good() -> void:
	f.pilot = func() -> Dictionary:
		var o := {"fire": false, "hit": false, "back": false, "lean": 0.0, "turn": 0.0}
		match a.state:
			A.READY:
				o["fire"] = a._st > 0.3
				o["hit"] = o["fire"]
			A.DRAW:
				o["fire"] = a.power < 0.6
			A.BITE:
				o["hit"] = a._st > 0.3
			A.FIGHT:
				o["fire"] = a.tension < 0.85 and a._mode != "run"
				o["lean"] = -float(a.side)
			A.SHOW:
				o["hit"] = a._st > 1.0
		return o

func _cast(power: float) -> void:
	a._go(A.READY)
	_hands({"fire": true, "hit": true})
	_on(3.0, func() -> bool: return a.power >= power and a.state == A.DRAW)
	_hands({})
	_on(4.0, func() -> bool: return a.state == A.WAIT)

func _open(who: int = 1):
	D.who = who
	change_scene_to_file("res://scenes/fishing/fishing.tscn")
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.get("fishing") != null and current_scene.fishing.angler != null:
			break
	day = current_scene
	f = day.fishing
	a = f.angler
	a.rng.seed = 5
	f._boil_t = 9999.0
	lost = []
	got = []
	kept = []
	put_back = []
	a.lost.connect(func(w: String) -> void: lost.append(w))
	a.landed.connect(func(w: Dictionary) -> void: got.append(w.duplicate()))
	a.kept.connect(func(w: Dictionary) -> void: kept.append(w.duplicate()))
	a.returned.connect(func(w: Dictionary) -> void: put_back.append(w.duplicate()))
	_hands({})

func _go() -> void:
	var sp := root.get_node_or_null("StudioSplash")
	if sp != null:
		sp.queue_free()
	FD = load("res://scenes/fishing/fish_data.gd")
	A = load("res://scenes/fishing/angler.gd")
	D = load("res://scenes/fishing/fishing_day.gd")
	var save = root.get_node("SaveSys")
	var p: Dictionary = save.load_profile()
	p.erase("fish")
	p.erase("fish_day")
	save._save_profile(p)
	_the_sea()
	await _open()
	check(day.phase == "fishing" and f.cam.is_current() and day._rig != null and day._peter_rig != null, "an evening on the pier opens, with somebody to fish it and Peter Main for company")
	_casting()
	_biting()
	_playing()
	_catching()
	_seal_and_shoal()
	await _buttons()
	await _pad()
	await _ends()
	print("ALL PASS" if fails == 0 else "FAILED %d" % fails)
	quit(1 if fails > 0 else 0)

# ---- what's in it ----

func _tally(bait: int, off: float, late: float, boil: bool) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = 11
	var n := {}
	for i in 1500:
		var id: String = FD.pick(bait, off, late, boil, r)
		n[id] = int(n.get(id, 0)) + 1
	return n

func _the_sea() -> void:
	var whole := true
	for id: String in FD.ORDER:
		var one: Dictionary = FD.ALL[id]
		whole = whole and ResourceLoader.exists("res://art/wildlife/%s.glb" % one["model"]) and String(one["text"]).length() > 20 and (one["bait"] as Array).size() == 3 and (one["off"] as Array).size() == 3
	check(FD.ORDER.size() == 13 and FD.ALL.size() == 13 and whole, "thirteen kinds, each with a model, a taste in bait and something said about it")
	var feathers := _tally(0, 20.0, 0.0, false)
	var worm := _tally(1, 24.0, 0.0, false)
	var strip := _tally(2, 8.0, 1.0, false)
	check(int(feathers.get("mackerel", 0)) > 500 and int(feathers.get("plaice", 0)) == 0, "feathers bring mackerel and never a plaice")
	check(int(worm.get("cod", 0)) > 300 and int(worm.get("haddock", 0)) > 200, "lugworm, cast well out, brings cod and haddock")
	check(int(strip.get("conger", 0)) > 40 and int(_tally(2, 26.0, 1.0, false).get("conger", 0)) == 0, "the conger's in the wall under your feet, and nowhere else")
	var at_top := _tally(1, 16.0, 0.0, true)
	var up := 0
	for id: String in ["mackerel", "herring", "saithe", "pollack", "trout"]:
		up += int(at_top.get(id, 0))
	check(int(at_top.get("mackerel", 0)) > 450 and up > 1350 and int(at_top.get("boot", 0)) == 0, "whatever the bait, it's mackerel and their like in a shoal that's feeding, and no boots")
	var all := {}
	for b in 3:
		for off: float in [7.0, 15.0, 28.0]:
			all.merge(_tally(b, off, 0.8, false))
	check(all.size() == 16, "everything there is can be caught (%d of 16)" % all.size())
	var small := 0
	var most := 0.0
	var r := RandomNumberGenerator.new()
	r.seed = 3
	for i in 400:
		var kg: float = FD.weigh("cod", 0.0, r)
		small += 1 if kg < 5.0 else 0
		most = maxf(most, kg)
	check(small > 230 and most > 11.0 and most <= 14.0, "most cod are small, and now and then one isn't (%.1f kg)" % most)
	check(FD.weight_text(0.64) == "640 g" and FD.weight_text(3.21) == "3.2 kg" and FD.weight_text(0.997) == "1.0 kg", "weights read as they're said")

# ---- in and out of the water ----

func _casting() -> void:
	_cast(0.1)
	var near: float = a.out
	_cast(0.95)
	check(a.state == A.WAIT and near < 11.0 and a.out > 25.0, "a tap goes in under the wall and a long draw right out (%.0f m, %.0f m)" % [near, a.out])
	f.bait_to(1)
	check(a.bait == 0, "no changing the bait with the line in the water")
	# Wound all the way back in.
	a._bite_t = 999.0
	_hands({"fire": true})
	check(_on(30.0, func() -> bool: return a.state == A.READY), "it winds back in")
	_hands({})
	_on(0.2)
	f.bait_to(1)
	check(a.bait == 1, "and then another bait goes on")
	f.bait_to(2)
	f.bait_to(3)
	check(a.bait == 0, "round to the first again")

func _biting() -> void:
	# Struck at a nibble.
	_cast(0.4)
	a._nibbles = 2
	a._bite_t = 0.01
	_on(1.0, func() -> bool: return a._nib_t > 0.0)
	_hands({"fire": true, "hit": true})
	_on(0.05)
	_hands({})
	check(lost == ["early"] and a.state == A.WAIT and "Too soon" in _words(), "striking at a nibble scares it off, and it says so")
	# Slept through it.
	a._nibbles = 0
	a._bite_t = 0.01
	check(_on(1.0, func() -> bool: return a.state == A.BITE), "the float goes under")
	check("now!" in _words(), "and the screen says to strike")
	_on(3.0, func() -> bool: return a.state == A.WAIT)
	check(lost == ["early", "late"] and a.state == A.WAIT, "left too long, it's had the bait and gone")
	# Struck.
	a._bite_t = 0.01
	a._nibbles = 0
	_on(1.0, func() -> bool: return a.state == A.BITE)
	_hands({"hit": true})
	_on(0.05)
	_hands({})
	check(a.state == A.FIGHT and not a.what.is_empty(), "struck in time, it's on")

func _words() -> String:
	f.hud._process(DT)
	return f.hud.words()

func _hook(id: String, kg: float, off: float) -> void:
	a._go(A.READY)
	a.out = off
	a._float_at = a._under(off, 0.0, 0.0)
	a.hook(id, kg)
	a.seal_t = -1.0

func _playing() -> void:
	lost = []
	# Everything they've got, against a big skate running.
	_hook("skate", 30.0, 20.0)
	_hands({"fire": true})
	check(_on(8.0, func() -> bool: return not lost.is_empty()) and lost == ["snap"], "winding against a big fish breaks the line")
	check(a.state == A.READY, "and there's nothing for it but another cast")
	# Nothing at all, with a tired one: it shakes the hook.
	lost = []
	_hook("herring", 0.2, 12.0)
	a.wind = 0.0
	a._mode = "rest"
	a._mode_t = 60.0
	_hands({"lean": 0.0})
	check(_on(12.0, func() -> bool: return not lost.is_empty()) and lost == ["slack"], "a slack line lets it off the hook")
	# Left to run, a big ling takes the lot.
	lost = []
	_hook("ling", 19.0, 40.0)
	a._mode_t = 30.0
	check(_on(20.0, func() -> bool: return not lost.is_empty()) and lost == ["spool"], "let run for ever, it takes all the line there is")
	# Leaning against the run tires it sooner.
	var left := []
	for lean: float in [0.0, 1.0]:
		_hook("cod", 6.0, 22.0)
		a._mode = "run"
		a._mode_t = 3.0
		a.side = 1
		a._brg = 0.0
		_hands({"lean": -lean})
		_on(2.0)
		left.append(a.wind)
	check(left[1] < left[0] - 0.02, "leaning the other way tires it sooner (%.2f, %.2f left)" % [left[0], left[1]])

func _catching() -> void:
	lost = []
	got = []
	_good()
	_hook("mackerel", 0.6, 14.0)
	check(_on(40.0, func() -> bool: return a.state == A.SHOW) and got.size() == 1, "a mackerel, played properly, comes up the wall")
	check(String(got[0].get("rec", "")) == "new" and FD.landed("mackerel") == 1 and absf(FD.best("mackerel") - 0.6) < 0.001, "it's the first, and it's in the logbook")
	var w := _words()
	check("Mackerel" in w and "600 g" in w and "1 of 13" in w and "keep it" in w, "the card says what it is, what it weighs and what to do with it")
	_on(3.0, func() -> bool: return a.state == A.READY)
	check(kept.size() == 1 and f.caught.size() == 1 and absf(f.weight - 0.6) < 0.001 and f._in_box.size() == 1, "kept, it goes in the box")
	# A better one, and it goes back.
	_hook("mackerel", 1.1, 10.0)
	_on(60.0, func() -> bool: return a.state == A.SHOW)
	check(String(got[1].get("rec", "")) == "best" and absf(FD.best("mackerel") - 1.1) < 0.001 and FD.landed("mackerel") == 2, "a better one goes down as the best")
	_hands({"back": true})
	_on(3.0, func() -> bool: return a.state == A.READY)
	check(put_back.size() == 1 and f.caught.size() == 1 and f.let_back == 1 and a.luck > 0.3, "put back, it isn't counted, and there's luck in it")
	# The big ones are for both hands and don't fit in the box.
	_good()
	var clean := 0
	for one: Array in [["cod", 7.0], ["conger", 12.0], ["skate", 18.0]]:
		for tries in 4:
			_hook(one[0], one[1], 12.0)
			if _on(150.0, func() -> bool: return a.state in [A.SHOW, A.READY]) and a.state == A.SHOW:
				clean += 1
				_on(4.0, func() -> bool: return a.state == A.READY)
				break
	check(clean == 3 and f.caught.size() == 4, "cod, conger and skate can all be landed by somebody who lets them run (%d of 3)" % clean)
	check(FD.kinds() == 4 and String(f.heaviest()["id"]) == "skate", "four kinds now, and the skate's the heaviest")
	# A boot.
	_hook("boot", 1.2, 9.0)
	_on(40.0, func() -> bool: return a.state == A.SHOW)
	check("A boot" in _words() and FD.kinds() == 4, "a boot's a boot, and isn't one of the thirteen")
	_on(3.0, func() -> bool: return a.state == A.READY)
	check(f.caught.size() == 4, "and doesn't count as a fish")

func _seal_and_shoal() -> void:
	lost = []
	_hands({})
	_hook("pollack", 2.0, 20.0)
	a.seal_t = 0.5
	a._mode = "rest"
	a._mode_t = 5.0
	check(_on(2.0, func() -> bool: return not lost.is_empty()) and lost == ["seal"], "dawdle, and the seal has it")
	f.boil_now(16.0, 0.0, 12.0)
	check(f.boiling() and _on(0.1) == false and a.boil.size() == 1, "fish come up to feed")
	a.bait = 0
	a._go(A.READY)
	_cast((16.0 - A.CAST.x) / (A.CAST.y - A.CAST.x))
	check(a.in_boil(), "a cast can land in among them")
	check(_on(3.0, func() -> bool: return a.state == A.BITE) and String(a._coming) in ["mackerel", "herring", "saithe", "pollack", "trout"], "and something has it straight away (%s)" % a._coming)
	f._boil.down()
	_on(2.5, func() -> bool: return a.state == A.WAIT)

# The keys themselves: the left button or Space to cast, D to turn, V to look out of
# their eyes, 2 for the lugworm.
func _buttons() -> void:
	a._undress()
	a._go(A.READY)
	f.pilot = Callable()
	for i in 20:
		await physics_frame
	var act: String = load("res://scenes/horde/horde_input.gd").act(0, "roll")
	Input.action_press(act)
	for i in 30:
		await physics_frame
	check(a.state == A.DRAW and a.power > 0.2, "Space held draws the rod back")
	Input.action_release(act)
	for i in 6:
		await physics_frame
	check(a.state == A.FLY, "and let go, it's cast")
	a._go(A.READY)
	var was: float = a.turn
	var right: String = load("res://scenes/horde/horde_input.gd").act(0, "right")
	Input.action_press(right)
	for i in 20:
		await physics_frame
	Input.action_release(right)
	check(a.turn > was + 0.1, "D turns them to the right")
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_2
	ev.keycode = KEY_2
	ev.pressed = true
	Input.parse_input_event(ev)
	for i in 6:
		await physics_frame
	check(a.bait == 1, "2 puts lugworm on")
	var up := ev.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
	var v: String = load("res://scenes/horde/horde_input.gd").act(0, "view")
	Input.action_press(v)
	for i in 4:
		await physics_frame
	Input.action_release(v)
	check(f.first, "V looks out of their own eyes")
	for i in 4:
		await physics_frame
	_hands({})

# A pad's own sticks and buttons.
func _axis(axis: JoyAxis, v: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = v
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func _push(b: JoyButton) -> void:
	for down in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.button_index = b
		ev.pressed = down
		Input.parse_input_event(ev)
		for i in 3:
			await physics_frame

# The evening on a pad: the trigger casts, strikes and winds in, a stick only leans, and B
# puts it back.
func _pad() -> void:
	a._undress()
	a._go(A.READY)
	a.turn = 0.0
	f.pilot = Callable()
	_axis(JOY_AXIS_RIGHT_X, 1.0)
	for i in 20:
		await physics_frame
	check(a.state == A.READY and a.turn > 0.1, "on a pad a stick turns them, and doesn't cast (%.2f)" % a.turn)
	_axis(JOY_AXIS_RIGHT_X, 0.0)
	var was: int = a.bait
	await _push(JOY_BUTTON_DPAD_RIGHT)
	check(a.bait == (was + 1) % 3, "the d-pad changes the bait")
	check(f.hud.fire_name() == "RT" and f.hud.hit_name() == "RT" and f.hud.back_name() == "B", "and the words are for a pad")
	_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	for i in 40:
		await physics_frame
	var drawn: bool = a.state == A.DRAW and a.power > 0.3
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	for i in 6:
		await physics_frame
	check(drawn and a.state == A.FLY, "the trigger draws the rod back, and let go it's cast")
	# A whole fish, by the trigger and the stick.
	var n := got.size()
	var held := false
	var leant := 0.0
	var clock: float = day.clock
	for i in 60 * 300:
		var want := false
		var lean := 0.0
		match a.state:
			A.READY:
				want = a._st > 0.3
			A.DRAW:
				want = a.power < 0.6
			A.BITE:
				want = a._st > 0.3
			A.FIGHT:
				want = a.tension < 0.85 and a._mode != "run"
				lean = -float(a.side)
		if want != held:
			held = want
			_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0 if want else 0.0)
		if lean != leant:
			leant = lean
			_axis(JOY_AXIS_LEFT_X, lean)
		_on(DT * 1.5)
		day.clock = clock
		if got.size() > n:
			break
	check(got.size() > n, "one's struck, played and landed with it (%s)" % (got.back()["id"] if got.size() > n and got.back().has("id") else "?"))
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	_axis(JOY_AXIS_LEFT_X, 0.0)
	_on(4.0, func() -> bool: return a.state == A.SHOW and a._st > 1.0)
	var back := put_back.size()
	await _push(JOY_BUTTON_B)
	check(put_back.size() == back + 1, "and B puts it back")
	var key := InputEventKey.new()
	key.keycode = KEY_SHIFT
	key.physical_keycode = KEY_SHIFT
	Input.parse_input_event(key)
	for i in 3:
		await physics_frame
	a._undress()
	a._go(A.READY)
	_hands({})

# ---- the end of it, three ways ----

func _to_dusk() -> void:
	day.clock = 0.859
	_on(1.0, func() -> bool: return day.phase == "dusk")

func _ends() -> void:
	# With the line in the water.
	_to_dusk()
	check(day.phase == "dusk" and a.dead and day.wildlife.hold == 0, "the birds go, and nothing bites")
	a._undress()
	_cast(0.5)
	check(_on(30.0, func() -> bool: return day.phase == "haul") and a.state == A.HAUL, "something takes the line that isn't a fish")
	check(_on(12.0, func() -> bool: return day._eyes_open > 0.9) and day._eyes.size() == 2, "two eyes open out past it")
	check(_on(4.0, func() -> bool: return f.hud.order != "") and "cut the line" in _words(), "it says how to be rid of it")
	check(_on(20.0, func() -> bool: return day.phase == "after") and lost.back() == "light" and a.state == A.READY, "it lets go when the light comes round")
	check(_on(20.0, func() -> bool: return day.phase == "won"), "and that's the evening")
	check(root.get_node("Achievements").has("NO_FISH") and root.get_node("Achievements").has("FOR_THE_PAN"), "the fish and the evening are both remembered (Achievements)")
	var w := _words()
	check("August, 1987" in w and "4 fish" in w and "Another evening" in _buttons_on() and "Back to the title" in _buttons_on(), "the card says what came of it")
	check(absf(FD.best_day() - f.weight) < 0.01, "and it's the best evening yet")
	# The line cut.
	await _open(2)
	_to_dusk()
	_cast(0.5)
	_on(30.0, func() -> bool: return day.phase == "haul")
	_on(3.0)
	_hands({"back": true})
	_on(0.1)
	_hands({})
	check(lost.back() == "cut" and a.state == A.READY, "the line can be cut")
	check(_on(30.0, func() -> bool: return day.phase == "won") and day.let_go_by == "cut", "and it looks at you till the light comes round")
	check("Not a fish" in _words(), "an evening with nothing caught says so")
	# No line in at all.
	await _open(0)
	_to_dusk()
	check(_on(50.0, func() -> bool: return day.phase == "haul") and a.state != A.HAUL, "with no line in the water it comes up anyway")
	check(_on(30.0, func() -> bool: return day.phase == "won") and day.let_go_by == "none", "and goes when the light comes round")
	day.to_title()
	for i in 200:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == "res://scenes/main.tscn":
			break
	check(current_scene != null and current_scene.scene_file_path == "res://scenes/main.tscn" and root.get_node("Run").chapter == 1, "back to the title")

func _buttons_on() -> String:
	var out := ""
	for b in f.hud.find_children("*", "Button", true, false):
		out += b.text + "\n"
	return out
