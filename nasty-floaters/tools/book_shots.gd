extends SceneTree
## Saves a picture of every page of the story, to check the artwork (needs a window):
##   godot --path . --resolution 1600x900 -s tools/book_shots.gd -- --out=FOLDER [--only=3]

func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	var out := "."
	var only := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		if a.begins_with("--only="):
			only = int(a.substr(7))
	var Book = load("res://scripts/popup_book.gd")
	var files: Array = Array(DirAccess.get_files_at("res://missions/"))
	files.sort()
	for f in files:
		if only > 0 and not f.begins_with(str(only)):
			continue
		var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://missions/" + f))
		for part in ["cutscene", "ending"]:
			if not spec.has(part):
				continue
			var b = Book.new()
			b.title = spec.title
			b.pages = spec[part]
			root.add_child(b)
			for i in spec[part].size():
				b._page = i
				b._phase = "pop"
				b._pt = 3.0
				b._t = 3.4 + i
				b._letters = 999.0
				await process_frame
				await process_frame
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("%s/%s_%s_%d.png" % [out, f.get_basename(), part, i + 1])
			b.free()
	quit()
