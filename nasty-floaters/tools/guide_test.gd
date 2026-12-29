extends SceneTree
## Headless test of the tips for beginners: plays somebody's very first trip and checks the first
## mate says the right thing at the right moment, once, and then keeps quiet.
##   godot --headless --path . -s tools/guide_test.gd [-- --touch]

var _ok := true
var _main: Node


func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	var settings = load("res://scripts/settings.gd")
	settings.file = "user://test_guide%s.cfg" % ("_touch" if "--touch" in OS.get_cmdline_user_args() else "")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(settings.file))
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	await _wait(0.2)
	_main._on_host_requested("Newbie", 4, false, 3, 8, 0, true, 1, 0, true)
	var g = _main.game
	g.sim.round_t = 0.01
	var me = g.sim.ships[g.my_id]
	var foe = null
	for s in g.sim.ships.values():
		if s != me:
			foe = s
			s.bot = null      # they stay where they're put
	await _wait(0.3)
	for s in g.sim.ships.values():
		if s != me:
			s.pos = Vector2(1500 + s.id * 60, 1700)

	var to: int = g.view.cargo_port(g.view.me())     # rounds start at either port
	check("in port: how to set off", await _says(g, "sail"))
	check("  with the right controls for a %s" % ("phone" if g.pad else "PC"), ("thumb" if g.pad else settings.key_name("sail_up")) in g.guide.text)
	g.sail = 3
	check("under way: where the money is", await _says(g, "deliver"))
	check("  naming the port and the pay", load("res://scripts/world_map.gd").PORT_NAMES[to] in g.guide.text and "120" in g.guide.text)
	var dock: Vector2 = g.sim.map.docks[to]
	var from := (Vector2(1600, 900) - dock).normalized()
	me.pos = dock + from * 560.0
	me.rot = (-from).angle()
	check("nearly there: how to stop, straight away", await _says(g, "dock", 2.0))
	me.pos = dock + from * 60.0
	me.speed = 0.0
	g.sail = 0
	check("sold: time to go shopping", await _says(g, "buy"))
	check("  with the money from the delivery", me.gold == 120)
	g._buy(0)
	await _wait(1.2)
	check("  and he stops once we've bought something", g.guide.tip != "buy" and me.up[0] == 1)

	me.pos = Vector2(1900, 960)
	me.rot = 0.0
	foe.pos = me.pos + Vector2(0, 110)
	foe.rot = 0.0
	foe.shield_t = 0.0
	check("an enemy alongside: how to fight", await _says(g, "fire"))
	check("  and that it pays", "pays" in g.guide.text)
	me.shield_t = 0.0
	g._fire[1] += 1
	await _wait(2.0)
	check("  until we've hit something", foe.dmg_in > 0.0 and g.guide.tip != "fire")
	check("  (and it did pay)", me.gold == 20 + int(foe.dmg_in * C.HIT_GOLD))
	foe.pos = Vector2(1500, 1700)
	me.hp = 25.0
	check("badly hurt: where to get mended", await _says(g, "repair"))
	me.pos = dock + from * 60.0
	me.speed = 0.0
	await _wait(1.5)
	check("that's everything", g.guide._todo.is_empty() and g.guide.text == "")
	var guide_script = load("res://scripts/guide.gd")
	check("he doesn't start again next time", guide_script.new(g)._todo.is_empty())
	guide_script.toggle()
	guide_script.toggle()
	check("unless the tips are switched off and on", guide_script.on and guide_script.new(g)._todo.size() == guide_script.TIPS.size())

	# The campaign has its own first lessons, so there he only explains the controls.
	_main._mission_path = "res://missions/1_first_blood.json"
	_main._start_mission(load("res://scripts/mission.gd").load_file(_main._mission_path).spec)
	g = _main.game
	g.sim.round_t = 0.01
	check("campaign: how to set off", await _says(g, "sail"))
	me = g.sim.ships[g.my_id]
	g.sail = 3
	me.hp = 20.0
	await _wait(3.0)
	check("campaign: nothing about repairs", g.guide._next_tip(g.view.me()) in ["", "fire"])

	print("PASS" if _ok else "FAIL")
	quit(0 if _ok else 1)


## Wait for a tip to come up.
func _says(g, tip: String, most := 9.0) -> bool:
	for i in int(most * 30.0):
		if g.guide.tip == tip:
			return true
		await _wait(1.0 / 30.0)
	print("  he said \"%s\" (%s) instead" % [g.guide.text, g.guide.tip])
	return false


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func check(what: String, good: bool) -> void:
	print("  ok  " if good else "FAILED: ", what)
	_ok = _ok and good
