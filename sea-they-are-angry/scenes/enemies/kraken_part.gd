class_name KrakenPart
extends Enemy
## A place on the kraken that the keepers' weapons can find: every weapon looks for an
## Enemy near where it strikes, so the kraken sets these about itself (several across
## the front of its head, one at the tip of each arm lying ashore) and they pass what
## hits them on. A part does nothing of its own: it does not move, fall, burn or die.

var kraken: Node
## -1 for the head, else the arm this is the tip of.
var arm := -1

func _ready() -> void:
	max_hp = 99999
	super._ready()
	collision_layer = 0
	collision_mask = 0
	state = &"Kraken"

## Where a weapon can get at it just now, or nowhere (Vector3.INF): then it's put out of the
## way, and unless a light could find it all the same (`by_light`: an arm up over the water) it
## isn't among the creatures that anything looks for. (Out of the way is deep under the
## lighthouse, and what measured on the flat took it for something at the tower's foot: a
## helper turned a searchlight down on it through the floor.)
func put(at: Vector3, by_light: bool = false) -> void:
	var here := at != Vector3.INF
	global_position = at if here else Kraken.HIDE
	here = here or by_light
	if here and not is_in_group("enemies"):
		add_to_group("enemies")
	elif not here and is_in_group("enemies"):
		remove_from_group("enemies")

## Out of the way (see `put`): nowhere to aim at.
static func put_by(e: Node3D) -> bool:
	return e.global_position.y < Kraken.HIDE.y * 0.5

func _build() -> void:
	pass

func _physics_process(_delta: float) -> void:
	pass

func _on_phase_changed(_p: int) -> void:
	pass

func on_dawn() -> void:
	pass

func can_ragdoll() -> bool:
	return false

func is_vulnerable() -> bool:
	return true

func salvage() -> Array:
	return []

func light_probe_points() -> Array:
	# Its eyes are what the lamp is for. Over the camp's wire (the fight's first stage) a
	# searchlight held on an arm drives it back, so there an arm can be lit along its length.
	if kraken == null or not is_instance_valid(kraken):
		return []
	return kraken.eye_points() if arm < 0 else kraken.arm_light_points(arm)

func in_light(mode: int, delta: float) -> void:
	if kraken == null or not is_instance_valid(kraken):
		return
	if arm < 0:
		kraken.lit(mode, delta)
	else:
		kraken.lit_arm(arm, mode, delta)

func set_alight(t: float) -> void:
	if kraken != null and is_instance_valid(kraken):
		kraken.burn(t, arm)

func poison(_t: float) -> void:
	pass

func take_damage(amount: int, from_dir: Vector3 = Vector3.ZERO, source: Node = null) -> void:
	if kraken == null or not is_instance_valid(kraken) or amount <= 0:
		return
	var kind := last_hit
	if source is Player:
		kind = source.hit_kind
	kraken.struck(arm, amount, kind, from_dir, source, global_position)
