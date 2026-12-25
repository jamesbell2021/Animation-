extends SceneTree
## Saves every achievement's badge as Steam wants it: 256 x 256, one as it is when it's
## earned and one as it is before (docs/ACHIEVEMENTS.md). It draws them, so it needs a
## display (xvfb-run will do):
##   godot --path . --script res://tools/achievement_icons.gd [-- <folder>]
## Into build/steam/achievements unless told: KIRK_BELL.png and KIRK_BELL_locked.png.

const SIDE := 256

func _init() -> void:
	_go.call_deferred()

func _go() -> void:
	var to := "res://build/steam/achievements"
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			to = a
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(to))
	var all: Array = root.get_node("Achievements").ALL
	# Drawn at twice the size and brought down, so the edges are clean.
	var view := SubViewport.new()
	view.size = Vector2i(SIDE, SIDE) * 2
	view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var n := 0
	for a: Dictionary in all:
		for got: bool in [true, false]:
			var badge = load("res://scenes/ui/achievement_icon.gd").make(String(a["icon"]), float(SIDE) * 2.0, got)
			view.add_child(badge)
			for i in 2:
				await process_frame
			await RenderingServer.frame_post_draw
			var img := view.get_texture().get_image()
			img.resize(SIDE, SIDE, Image.INTERPOLATE_LANCZOS)
			if img.save_png("%s/%s%s.png" % [to, a["id"], "" if got else "_locked"]) == OK:
				n += 1
			view.remove_child(badge)
			badge.free()
	print("%d badges in %s" % [n, to])
	quit(0 if n == all.size() * 2 else 1)
