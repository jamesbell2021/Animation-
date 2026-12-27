extends SceneTree
## The picture on the window from the moment it opens until the game's scripts are in
## (project.godot, boot_splash/image): the loading line with nothing on it yet, drawn by
## Loading itself, so that the line starts to fill where the picture has it. Run it again
## if scenes/ui/loading.gd is changed. It needs a window:
##   xvfb-run -a -s "-screen 0 1600x900x24" godot --path . --resolution 1600x900 --script res://tools/make_loading_picture.gd

const TO := "res://art/ui/loading.png"

func _init() -> void:
	_go.call_deferred()

func _go() -> void:
	for i in 4:
		await process_frame
	load("res://scenes/ui/loading.gd").begin(root)
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	if img.get_size() != Vector2i(1600, 900):
		printerr("the window is %s, not 1600x900" % img.get_size())
		quit(1)
		return
	img.save_png(TO)
	print("wrote ", TO)
	quit(0)
