extends Node
## Plays the real game from a script of steps and takes pictures, for checking by eye.
##   godot --path . res://tests/drive.tscn -- --no-splash --out=DIR --battle=tax --do="wait 2,shot a,next,shot b"
## Steps: until KIND SECS [DIST] | finish | wait SECS | shot NAME | next | end | act N (Nth target) | key NAME | page NAME | hover COL ROW | cam YAW PITCH DIST | auto SECS

var game: Game
var out := "/tmp"
var steps := PackedStringArray()


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		if a.begins_with("--do="):
			steps = a.substr(5).split(",")
	Settings.values.lines = 720   # as sharp as an ordinary window, but never coarser because this machine is slow
	game = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	for s in steps:
		await _do(s.strip_edges().split(" "))
	get_tree().quit()


func _settle() -> void:
	var tries := 0
	while game.state == Game.BUSY and tries < 1800:
		await get_tree().process_frame
		tries += 1


## Dice and marches are slow to film: leave them out.
func _only_after(kind: String) -> void:
	game.battle.events = game.battle.events.filter(func(e: Dictionary) -> bool: return e.k != "roll" or kind == "roll")


func _play_on() -> void:
	game.playback.play(game.battle.events)


func _do(w: PackedStringArray) -> void:
	match w[0]:
		"wait": await get_tree().create_timer(float(w[1])).timeout
		"settle": await _settle()
		"shot":
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, w[1]])
			print("shot ", w[1], " picture ", game.view.size, " fps ", Engine.get_frames_per_second(), " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " triangles ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
		"next": game.next_figure()
		"end":
			game.end_step()
			await _settle()
		"act":
			var hexes: Array = game.targets.keys()
			hexes.sort()
			if hexes:
				game.act_on(hexes[int(w[1]) % hexes.size()])
		"aim":
			var hexes: Array = game.targets.keys()
			hexes.sort()
			if hexes:
				game._hover(hexes[int(w[1]) % hexes.size()])
		"page": game.menus.show_page(w[1] if w.size() > 1 else "")
		"hover": game._hover(game.battle.board.hex(int(w[1]), int(w[2])))
		"cam":
			game.rig.yaw = float(w[1])
			game.rig.pitch = float(w[2])
			game.rig.distance = float(w[3])
		"look": game.rig.look(game.table.at(game.battle.board.hex(int(w[1]), int(w[2]))))
		# Wait until this many hexes are burning, then look at the middle of them from DISTANCE.
		"fires":
			var clock := Time.get_ticks_msec()
			while game.table.effects.fires.size() < int(w[1]) and Time.get_ticks_msec() - clock < 40000:
				await get_tree().process_frame
			Settings.values.follow = false
			var middle := Vector3.ZERO
			for h: int in game.table.effects.fires:
				middle += game.table.at(h) / game.table.effects.fires.size()
			game.rig.look(middle)
			game.rig.distance = float(w[2])
			game.rig.snap()
		# Nothing but the table, for pictures.
		"bare":
			game.hud.visible = false
			game.menus.visible = false
			game.table.mark([])
		"finish":
			Settings.values.pace = 60.0
			while game.state != Game.OVER:
				await get_tree().process_frame
		"pace": Settings.values.pace = float(w[1])
		"call": game.call(w[1])
		"lines":
			Settings.values.lines = int(w[1])
			game._apply_settings()
		"ease":   # the picture a slow machine ends up with
			Settings.values.lines = 0
			game.ease_off(int(w[1]))
		"scanlines":
			Settings.values.scanlines = true
			game._apply_settings()
		# Pass for a phone.
		"touch":
			Input.emulate_touch_from_mouse = true
			game._apply_settings()
		# The picture as the console drew it, without touching the player's own settings file.
		"console":
			Settings.values.merge(Settings.CONSOLE, true)
			game._apply_settings()
		# Let the computer play on unseen until this happens, then act it out and take a picture SECS in.
		"until":
			var tries := 0
			var before := {}
			while tries < 4000 and not game.battle.over:
				tries += 1
				game.battle.events = []
				if game.battle.phase != Battle.MOVE or w[1] in ["ladder", "move"]:
					before = game.battle.to_dict()
				game.captain.act()
				if game.battle.events.any(func(e: Dictionary) -> bool: return e.k == w[1]):
					break
			if before.is_empty():
				return
			_only_after(w[1])
			# Lay the table as it was just before, then let the real thing play out on it.
			var now := game.battle
			game.table.battle = Battle.from_dict(before)
			game.table.builder.b = game.table.battle
			for i in game.table._fallen.values():
				i.queue_free()
			game.table._fallen.clear()
			game.table.sync()
			game.table.recarve(Array(now.board.hexes))
			game.table.battle = now
			game.table.builder.b = now
			game.drop()
			game.state = Game.BUSY
			game._actors.clear()
			game._refresh()
			game.hud.show_state(game.battle, true)
			if w.size() > 3:
				for e in game.battle.events:
					for key: String in ["from", "hex", "to"]:
						if e.has(key):
							game.rig.look(game.table.at(e[key]))
							game.rig.distance = float(w[3])
							game.rig.snap()
			_play_on.call_deferred()
			while await game.playback.acting != w[1]:
				pass
			await get_tree().create_timer(float(w[2])).timeout
			await _do(PackedStringArray(["shot", "%s_%s" % [w[1], w[2]]]))
			while game.playback.now != "":
				await get_tree().process_frame
			await _do(PackedStringArray(["shot", "%s_after" % w[1]]))
		# Take a picture the moment the next event of this kind starts, SECS into it.
		"when":
			# Everything before it goes by at top speed.
			var pace: float = Settings.values.pace
			Settings.values.pace = 60.0
			var clock := Time.get_ticks_msec()
			var kind := ""
			while kind != w[1] and Time.get_ticks_msec() - clock < 40000 and game.state != Game.OVER:
				kind = await game.playback.acting
			Settings.values.pace = pace
			if kind == w[1]:
				await get_tree().create_timer(float(w[2])).timeout
				await _do(PackedStringArray(["shot", "%s_%s" % [w[1], w[2]]]))
		_: push_error("unknown step " + w[0])
