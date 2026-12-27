extends SceneTree
## The slow tide, and the frenzy (docs/HOLD_THE_TOWN.md). At the game's own pace they come on
## at a walk, in ranks, a great many of them at once, shoulder to shoulder and never in one
## another; over the quay's wall and onto it; and only so many at a time up at the kirk's
## doors. The frenzy, the other pace, has fewer of them, and they run.
##   godot --headless --path . --script res://tests/slice_tide.gd

var fails := 0

func check(c: bool, w: String) -> void:
	print(("PASS  " if c else "FAIL  ") + w)
	if not c:
		fails += 1

func _init() -> void:
	_go.call_deferred()

func _stand(_g: Node, f: Node) -> Dictionary:
	var c: Dictionary = load("res://scenes/horde/horde_input.gd").blank()
	c["aim"] = f.aim
	return c

func _load(frenzy: bool) -> Node:
	paused = false
	var script = load("res://scenes/horde/horde.gd")
	script.local_players = 1
	script.quick = false
	script.frenzy = frenzy
	change_scene_to_file("res://scenes/horde/horde.tscn")
	await process_frame
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.get("swarm") != null:
			break
	var g := current_scene
	g.pilot = _stand
	for i in 6:
		await physics_frame
	for f in g.fighters:
		f.max_hp = 1000000
		f.hp = 1000000
	return g

func _go() -> void:
	var splash := root.get_node_or_null("StudioSplash")
	if splash != null:
		splash.queue_free()
	var tide := await _wave(false)
	var fast := await _wave(true)
	check(tide["pace"] > 1.0 and tide["pace"] < 2.0, "at the game's own pace they walk (%.1f m/s)" % tide["pace"])
	check(fast["pace"] > 2.0 * float(tide["pace"]), "in the frenzy they run (%.1f m/s)" % fast["pace"])
	check(tide["most"] >= 24 and tide["plan"] > 1.7 * float(fast["plan"]), "and there are more of them at the walk (%d in the sixth wave, %d at once; %d in the frenzy)" % [tide["plan"], tide["most"], fast["plan"]])
	check(tide["abreast"] >= 5, "in ranks: %d abreast, shoulder to shoulder" % tide["abreast"])
	for r: Array in [["at the walk", tide], ["in the frenzy", fast]]:
		var d: Dictionary = r[1]
		check(d["pairs"] > 200 and float(d["into"]) < 0.01 * float(d["pairs"]), "nobody in anybody, %s (%d of %d looks at two side by side)" % [r[0], d["into"], d["pairs"]])
		check(d["climbed"] > 3 and d["off"] == "", "those who climb the wall end up on the quay, %s (%d)%s" % [r[0], d["climbed"], d["off"]])
	await _doors()
	load("res://scenes/horde/horde.gd").frenzy = false
	print("ALL PASS" if fails == 0 else "FAILED: %d" % fails)
	quit(1 if fails > 0 else 0)

# The sixth wave, for so long, with the keeper stood still in it.
func _wave(frenzy: bool) -> Dictionary:
	var g := await _load(frenzy)
	var Lip: Vector2 = HordeField.LIP
	g.wave = 5
	g.phase_t = 0.0
	g.phase = "breath"
	var out := {"pace": 0.0, "most": 0, "plan": 0, "abreast": 0, "into": 0, "pairs": 0, "climbed": 0, "off": ""}
	for row: Array in g.wave_plan(6):
		out["plan"] += int(row[1])
	var was := {}
	var over := {}
	var speeds: Array[float] = []
	for i in 1700:
		await physics_frame
		if g.picking():
			g.choose(0, 1)
		if i % 15 != 0:
			continue
		out["most"] = maxi(out["most"], g.swarm.alive)
		var up: Array = []
		for m in g.swarm.mobs:
			if m.wall and m.state == m.CHASE and not over.has(m.id):
				over[m.id] = true
				out["climbed"] += 1
				# (On the ground that's there: by the head of the strand it's already falling.)
				if m.pos.z > Lip.x + 0.3 or m.pos.y < minf(1.2, g.field.height(m.pos.x, m.pos.z) - 0.1):
					out["off"] = " %s at %v" % [m.kind, m.pos.snappedf(0.1)]
			if m.state == m.CHASE and m.moving > 0.4 and m.kind == "drowned":
				if was.has(m.id):
					speeds.append(Geo.flat_dist(m.pos, was[m.id]) / 0.25)
				was[m.id] = m.pos
			else:
				was.erase(m.id)
			if m.state >= m.CHASE and m.state < m.FLYING and m.carry < 0:
				up.append(m)
		for a in up.size():
			var row := 1
			for b in up.size():
				if a == b:
					continue
				var p = up[a]
				var q = up[b]
				if absf(p.pos.y - q.pos.y) > 0.6:
					continue
				var d := Geo.flat_dist(p.pos, q.pos)
				if b > a and d < p.girth + q.girth + 0.8:
					out["pairs"] += 1
					if d < (p.girth + q.girth) * 0.55:
						out["into"] += 1
				# (Those level with this one across the way they're going.)
				if absf(p.pos.z - q.pos.z) < 0.9 and absf(p.pos.x - q.pos.x) < 6.0:
					row += 1
			out["abreast"] = maxi(out["abreast"], row)
	# The pace of those with room to go. (On the average of them all it's luck: it depends on
	# how many were held up behind the others just then.)
	speeds.sort()
	out["pace"] = speeds[speeds.size() * 3 / 4]
	return out

# Sixteen of them after the seven, with the doors shut: how many are up there at once.
func _doors() -> void:
	var g := await _load(false)
	g.phase = "breath"
	g.phase_t = 999.0
	await physics_frame
	var swarm = g.swarm
	swarm.clear()
	g.folk.call_in(99)
	for i in 16:
		swarm.spawn("drowned", Vector3(-0.6 + 0.4 * float(i % 4), 0.0, -9.5 - 0.9 * float(i / 4)), true)
	var most := 0
	var hit := false
	var hp0: float = g.kirk_hp
	for i in 1500:
		await physics_frame
		if g.picking():
			g.choose(0, 1)
		var there := 0
		for m in swarm.mobs:
			if m.state < m.FLYING and g.field.cost_at(g.field.to_kirk, m.pos.x, m.pos.z) < 40:
				there += 1
		most = maxi(most, there)
		hit = hit or g.kirk_hp < hp0
	check(hit and most >= 3 and most <= swarm.AT_DOORS + 1, "sixteen make for the kirk, and it's %d at a time at its doors" % most)
