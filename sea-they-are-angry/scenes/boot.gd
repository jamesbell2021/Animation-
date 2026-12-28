extends Node
## The first scene, and an empty one. It lets one frame go by, so that the window is up at
## its own size and answering, and then it puts up the loading line and opens the rock.
##
## So the rock is built in the middle of one of the game's frames, not before the first of
## them. On Windows that matters: when the window is dragged by its title bar Godot carries
## on with the game's frames from inside the dragging, unless it's in the middle of one
## already, and the rock can't be played while it's half built.

const ROCK := "res://scenes/main.tscn"

func _ready() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if Demo.over():
		# (The demo, and all of it's been played.)
		get_tree().change_scene_to_file(Demo.END)
		return
	Loading.begin(self)
	get_tree().change_scene_to_file(ROCK)
