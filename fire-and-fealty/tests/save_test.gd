extends SceneTree
## A battle saved to text and loaded again must carry on exactly as if it had never stopped.
##   godot --headless --path . -s tests/save_test.gd

func _initialize() -> void:
	var bad := 0
	for id: String in ["tax", "forest_fire", "siege", "assault"]:
		var scenario := "ambush" if id == "forest_fire" else id
		var a := Battle.new(scenario, 77).deploy()
		var ca := Captain.new(a)
		for i in 120:
			ca.act()
		var b := Battle.from_dict(GameData._whole_numbers(JSON.parse_string(JSON.stringify(a.to_dict()))))
		var cb := Captain.new(b)
		for i in 60:
			ca.act()
			cb.act()
		var same := JSON.stringify(a.to_dict()) == JSON.stringify(b.to_dict()) and a.ground == b.ground and a.edges == b.edges and a.bodies == b.bodies and a.occupant == b.occupant
		print("%s %s turn %d, %d dead, %d breaches, %d burnt" % ["ok  " if same else "BAD ", scenario, a.turn, a.dead.size(), a.breaches.size(), a.burnt.size()])
		bad += int(not same)
	# Taking a move back restores everything but the captain's pride.
	var c := Battle.new("pool", 5).deploy()
	c.next_phase()
	c.next_phase()
	var before := JSON.stringify(c.to_dict())
	var u: Unit = c.units[0]
	c.move_unit(u, c.reachable(u).values()[10])
	c.undo_move()
	if JSON.stringify(c.to_dict()) != before:
		print("BAD undo")
		bad += 1
	print("PASS" if bad == 0 else "FAIL")
	quit(bad)
