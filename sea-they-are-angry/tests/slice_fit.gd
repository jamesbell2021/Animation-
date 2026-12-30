extends SceneTree
## The first time on a computer (scenes/util/fit.gd): whatever the graphics card, the game
## finds the best it can draw quickly, in a few goes; and it leaves alone what a player has
## chosen, in a settings file of any age.
##   godot --headless --path . --script res://tests/slice_fit.gd

var fails := 0

func check(c: bool, w: String) -> void:
	print(("PASS  " if c else "FAIL  ") + w)
	if not c:
		fails += 1

func _init() -> void:
	_go.call_deferred()

# How a card that takes so long over each rung comes out: the rung it's given, and in how
# many goes. No two frames take quite the same.
func _found(script: GDScript, takes: Array, from: int) -> Vector2i:
	var f: Node = script.new()
	f._rung = from
	var goes := 0
	var to := from
	while to >= 0 and goes < 20:
		goes += 1
		f._rung = to
		to = f.judged(takes[to] * randf_range(0.95, 1.05))
	var out := Vector2i(f.best(), goes)
	f.free()
	return out

func _reread(St: Node, lines: String) -> void:
	St.quality = 2
	St.scale_idx = 4
	St.graphics_by = 0
	if lines == "":
		DirAccess.remove_absolute(ProjectSettings.globalize_path(St.PATH))
	else:
		FileAccess.open(St.PATH, FileAccess.WRITE).store_string(lines)
	St._load()

func _go() -> void:
	seed(7)
	var script: GDScript = load("res://scenes/util/fit.gd")
	var St: Node = root.get_node("Settings")
	var n: int = script.RUNGS.size()
	var limit: float = script.ENOUGH * script.SLACK * 1.06

	# ---- finding it ----
	var slow := 0
	var short := 0
	var goes := 0
	var all_goes := 0
	var cards := 0
	for i in 4000:
		# From a card that does everything in a thousandth of a second to one that takes a
		# third of a second over the least, and none of them quite as Fit supposes.
		var speed := pow(10.0, randf_range(0.0, 3.0))
		var takes := []
		var last := 0.0
		for r: Array in script.RUNGS:
			last = maxf(last * 1.02, speed * float(r[2]) * randf_range(0.8, 1.25))
			takes.append(last)
		var could := 0
		for k in n:
			if takes[k] <= script.ENOUGH * 0.95:
				could = k
		for kind in [0, 1, 2, 4]:
			var got := _found(script, takes, script.guess(kind))
			cards += 1
			goes = maxi(goes, got.y)
			all_goes += got.y
			slow += int(got.x > 0 and takes[got.x] > limit)
			short += int(got.x < could - 2)
	check(slow == 0, "%d cards of every speed, and none is given more than it can do quickly" % cards)
	check(short < cards / 100, "or much less than it could (%d were)" % short)
	check(goes <= 5 and all_goes < cards * 2.5, "in %.1f goes, and %d at the most" % [float(all_goes) / float(cards), goes])
	var even: Array = script.RUNGS.map(func(r: Array) -> float: return float(r[2]))
	check(_found(script, even.map(func(c: float) -> float: return c * 6.0), script.guess(2)) == Vector2i(n - 1, 1), "a good card: everything on, in one go")
	check(_found(script, even.map(func(c: float) -> float: return c * 6.0), script.guess(1)).x == n - 1, "a good one that's part of the processor isn't kept down")
	check(_found(script, even.map(func(c: float) -> float: return c * 900.0), script.guess(4)) == Vector2i(0, 1), "no card at all: the least, in one go")
	var up := true
	for k in range(1, n):
		up = up and even[k] > even[k - 1]
	check(up and script.guess(4) < script.guess(1) and script.guess(1) < script.guess(2), "the rungs go up")

	# ---- whose choice ----
	_reread(St, "")
	check(St.graphics_by == St.By.NOBODY, "the first time, nobody has chosen")
	check(not script.wanted(St.graphics_by), "(there's nothing to look for with no window)")
	_reread(St, "[display]\nquality=2\nscale=4\n")
	check(St.graphics_by == St.By.NOBODY, "nor in an older game's file that has them as they came")
	_reread(St, "[display]\nquality=0\nscale=4\n")
	check(St.graphics_by == St.By.PLAYER and St.quality == 0, "somebody who'd turned them down in it chose")
	St.graphics_by = St.By.GAME
	St.quality = 1
	St.save()
	_reread(St, FileAccess.get_file_as_string(St.PATH))
	check(St.graphics_by == St.By.GAME and St.quality == 1, "what the game found is kept")
	St.resized()
	check(St.graphics_by == St.By.NOBODY, "and looked for again in a window of another size")
	_reread(St, "[display]\nquality=2\nscale=4\ngraphics_by=1\n")
	check(St.graphics_by == St.By.NOBODY, "and when what it found was for the game as it used to look")
	_reread(St, "[display]\nquality=1\nscale=4\ngraphics_by=2\n")
	check(St.graphics_by == St.By.PLAYER and St.quality == 1, "but a player's own choice stands")
	St.graphics_by = St.By.GAME
	var menu: Control = load("res://scenes/ui/settings_menu.gd").new()
	root.add_child(menu)
	await process_frame
	St.quality = 0
	St.changed.emit()
	var row: Button = null
	for b: Button in menu.find_children("*", "Button", true, false):
		if b.text.begins_with("Graphics"):
			row = b
	check(row != null and row.text.contains("Low"), "the Settings follow what's found while they're open")
	row.pressed.emit()
	check(St.graphics_by == St.By.PLAYER and row.text.contains("Medium"), "changed there, it's the player's choice")
	St.resized()
	check(St.graphics_by == St.By.PLAYER, "and it stays so, whatever the window")
	menu.queue_free()
	print("ALL PASS" if fails == 0 else "FAILED: %d" % fails)
	quit(1 if fails > 0 else 0)
