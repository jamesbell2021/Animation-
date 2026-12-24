class_name Cache
extends Node3D
## Something put by in a hidden place: opened once a run, for what's in it. `what` is
## what the store gets; `lid` (if there is one) swings up.

var key := ""
var words := "[E] Open it"
var what := {}
var says := ""
var lid: Node3D
var lid_turn := Vector3(-1.75, 0.0, 0.0)
var sound := "door_creak"

func _ready() -> void:
	add_to_group("interactable")
	add_to_group("secrets")
	if Run.secrets.has(key) and lid != null:
		lid.rotation = lid_turn

func interact_prompt() -> String:
	return "" if Run.secrets.has(key) else words

func interact(player: Node) -> void:
	if Run.secrets.has(key) or bool(player.get("ai")):
		return
	HiddenRoom.open_secret(key)
	var got: Array[String] = []
	for k: String in what:
		Stock.add(k, int(what[k]))
		got.append("%d %s" % [what[k], Stock.word(k)])
	Audio.sfx(sound, global_position, 0.0, 0.05)
	Audio.sfx("gather", global_position, 0.0, 0.05)
	Events.message.emit("%s  (+%s)" % [says, ", ".join(got)] if says != "" else "+%s" % ", ".join(got))

func on_secret(k: String) -> void:
	if k == key and lid != null:
		create_tween().tween_property(lid, "rotation", lid_turn, 0.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
