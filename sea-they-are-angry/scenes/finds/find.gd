class_name Find
extends Node3D
## One of the finds (Finds), lying where somebody left it. It catches the light now and
## then once a keeper's about, and rings, hardly at all, when one comes close: enough to
## send a curious person round the back of something. [E] takes it. In the fast game,
## where nobody has a key to spare, walking onto it does.

## Its glint shows from this far (m), and it rings from this near.
const SEE := 17.0
const HEAR := 6.0
const TOUCH := 1.35
const GOLD := Color(1.0, 0.86, 0.55)

var id := ""
var by_touch := false
## Out of reach until this says otherwise (behind boards not broken yet).
var shut := false
var taken := false
## How much further than most things it can be taken from (over a boat's rail).
var reach := 0.0
var _model: Node3D
var _glint: MeshInstance3D
var _t := randf() * 5.0
var _rung := false
var _look_t := 0.0
var _near := INF

## Lay one down, turned `yaw`. Nothing if whoever's playing has it already (on the LAN
## they're all laid, for whoever hasn't).
static func lay(parent: Node3D, p_id: String, at: Vector3, yaw: float = 0.0, tilt: Basis = Basis.IDENTITY) -> Find:
	if Finds.has(p_id) and not Net.started:
		return null
	var f := Find.new()
	f.id = p_id
	f.position = at
	f.basis = Basis(Vector3.UP, yaw) * tilt
	parent.add_child(f)
	return f

func _ready() -> void:
	name = "Find_" + id
	add_to_group("finds")
	add_to_group("interactable")
	_model = FindModels.build(id)
	_model.scale = Vector3.ONE * FindModels.big(id)
	add_child(_model)
	var b := FindPicture.bounds(_model)
	_glint = Look.sparkle(self, Vector3(0.0, b.size.y * _model.scale.y * 0.7, 0.0), GOLD, 0.7)
	_glint.visible = false

func surface_distance(p: Vector3) -> float:
	return maxf(0.0, Geo.flat_dist(p, global_position) - reach)

func interact_prompt() -> String:
	return "" if taken or shut or by_touch else "[E] %s" % String(Finds.ALL[id]["take"])

func interact(player: Node) -> void:
	take(player)

func take(by: Node) -> void:
	if taken or shut:
		return
	taken = true
	Finds.take(id, by)

## Taken (Finds.got, on every machine): it's in somebody's pocket.
func gone() -> void:
	taken = true
	remove_from_group("interactable")
	remove_from_group("finds")
	_glint.visible = false
	if DisplayServer.get_name() == "headless":
		queue_free()
		return
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_model, "position:y", _model.position.y + 0.7, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(_model, "scale", _model.scale * 0.05, 0.35).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	tw.chain().tween_callback(queue_free)

func _process(delta: float) -> void:
	if taken:
		return
	_t += delta
	_look_t -= delta
	if _look_t <= 0.0:
		_look_t = 0.2
		_near = _nearest()
		if _near < HEAR and not _rung and not shut:
			_rung = true
			Audio.ambient_sfx("find_near", global_position, 2.0, 0.02)
		elif _near > HEAR * 2.5:
			_rung = false
		if by_touch and not shut:
			_touch()
	var seen := clampf(inverse_lerp(SEE, SEE * 0.55, _near), 0.0, 1.0)
	_glint.visible = seen > 0.01 and not shut
	if _glint.visible:
		# A slow turn of the light over it, and a glance off an edge every few seconds.
		var flash := pow(maxf(0.0, sin(_t * 1.15)), 14.0) + 0.6 * pow(maxf(0.0, sin(_t * 0.73 + 2.0)), 22.0)
		_glint.scale = Vector3.ONE * (0.18 + 1.0 * flash) * seen

# The nearest keeper anybody's playing.
func _nearest() -> float:
	var d := INF
	for p in _people():
		var v: Vector3 = p.global_position - global_position
		if absf(v.y) < 6.0:
			d = minf(d, Vector2(v.x, v.z).length())
	return d

func _people() -> Array:
	return people(get_tree())

## Every keeper somebody's playing, in either game.
static func people(tree: SceneTree) -> Array:
	return (tree.get_nodes_in_group("player") + tree.get_nodes_in_group("fighters")).filter(func(p) -> bool: return p is Node3D and p.get("ai") != true)

func _touch() -> void:
	if Net.is_client() or HordeNet.is_client():
		return
	for p in _people():
		if p.get("down") != true and Geo.flat_dist(p.global_position, global_position) < TOUCH and absf(p.global_position.y - global_position.y) < 1.6:
			take(p)
			return
