extends SceneTree
## Headless test: stands every paper cut-out up in every sky, folds it and lets it move for a
## while. Broken shapes make Godot print "Invalid polygon data", which the build looks for.
##   godot --headless --path . -s tools/book_check.gd

func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	var book = load("res://scripts/popup_book.gd").new()
	var arts: Array = load("res://scripts/mission.gd").ARTS
	var skies: Array = load("res://scripts/mission.gd").SKIES
	for i in arts.size():
		book.pages.append({"text": arts[i], "sky": skies[i % skies.size()], "props": [
			{"art": arts[i], "x": 0.3, "row": 1, "move": "bob"}, {"art": arts[i], "x": 0.7, "row": 2, "size": 1.8, "flip": true}]})
	root.add_child(book)
	for i in arts.size():
		print("cut-out: ", arts[i])
		book._page = i
		for step in 90:
			book._phase = "pop" if step < 80 else "fold"
			book._pt = step * 0.05 if step < 80 else (step - 80) * 0.034
			book._t = step * 0.173
			await process_frame
	print("PASS")
	quit()
