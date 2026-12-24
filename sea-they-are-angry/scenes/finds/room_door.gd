class_name RoomDoor
extends Node3D
## One end of the way into a HiddenRoom: outside it's whatever hides it (boards over a
## hole, an iron door), inside it's the way back. What's drawn is up to whoever makes it
## (FindPlaces); this does the opening and the going through. `shut` things, over it,
## come away the first time ([E]), with a noise, and stay away for the run.

var room: HiddenRoom
var inside := false
## What it says while it's still shut, and after ("" once open: only the way in).
var shut_words := ""
var in_words := "[E] Go in"
var out_words := "[E] Back out to the light"
## The key it's opened under (Run.secrets), and what's gone once it is.
var key := ""
var cover: Node3D
var break_sound := "post_snap"
var go_sound := "door_creak"
var reach := 0.0
var _falling := false
## It sounds hollow underfoot while it's shut.
var hollow := false
var _over := false

func _ready() -> void:
	add_to_group("interactable")
	add_to_group("secrets")
	if key != "" and Run.secrets.has(key) and cover != null:
		cover.visible = false

# (A run read in after the place was built may have had it open already.)
func _process(_delta: float) -> void:
	if cover != null and cover.visible and not _falling and not is_shut():
		cover.visible = false
	if hollow and is_shut():
		var on := false
		for p in get_tree().get_nodes_in_group("player"):
			if p is Node3D and not bool(p.get("ai")) and Geo.flat_dist(p.global_position, global_position) < reach + 0.35 and absf(p.global_position.y - global_position.y) < 1.5:
				on = true
		if on and not _over:
			Audio.ambient_sfx("knock", global_position, -4.0, 0.12)
		_over = on

func is_shut() -> bool:
	return key != "" and not Run.secrets.has(key)

func surface_distance(p: Vector3) -> float:
	return maxf(0.0, Geo.flat_dist(p, global_position) - reach)

func interact_prompt() -> String:
	if inside:
		return out_words
	if Cycle.phase != Cycle.Phase.DAY:
		return ""
	return shut_words if is_shut() else in_words

func interact(player: Node) -> void:
	if room == null or bool(player.get("ai")):
		return
	if inside:
		room.go_out(player)
		Audio.sfx(go_sound, global_position, -2.0, 0.05)
		Audio.sfx(go_sound, room.out_at, -2.0, 0.05)
		return
	if Cycle.phase != Cycle.Phase.DAY:
		return
	if is_shut():
		HiddenRoom.open_secret(key)
		Audio.sfx(break_sound, global_position, 0.0, 0.05)
		FX.splinters(get_parent(), global_position + Vector3(0.0, 1.0, 0.0))
		return
	room.go_in(player)
	Audio.sfx(go_sound, global_position, -2.0, 0.05)
	Audio.sfx(go_sound, room.to_global(room.in_at), -2.0, 0.05)

## Opened (on every machine).
func on_secret(k: String) -> void:
	if k != key or cover == null or not cover.visible:
		return
	if DisplayServer.get_name() == "headless":
		cover.visible = false
		return
	# The boards drop where they were and lie there a moment before they're gone.
	_falling = true
	var tw := create_tween().set_parallel(true)
	for c in cover.get_children():
		if c is Node3D:
			tw.tween_property(c, "position:y", (c as Node3D).position.y - 0.9, 0.45).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
			tw.tween_property(c, "rotation:x", (c as Node3D).rotation.x - randf_range(0.7, 1.5), 0.45)
	tw.chain().tween_interval(0.5)
	tw.chain().tween_callback(func() -> void: cover.visible = false)
	tw.chain().tween_callback(func() -> void: _falling = false)
