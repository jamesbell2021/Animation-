class_name CampWire
extends Structure
## A run of the camp's barbed-wire fence between two posts (or a post and the gate):
## Camp strings the wire; this is its body and its health. Creatures that come up the
## holm's beaches at it have to tear through, which holds them under the searchlights.
## Torn down, the gap stands open until a keeper mends it with scrap.

const THICK := 0.25

var length := 4.0
var height := 2.3
## The strands Camp strung for this run: for each bay between two posts, low, middle and
## top. They go as it's torn, and a bay goes with the posts at its ends.
var bays: Array = []
const HP := 120
## The posts it hangs on: the camp's row, and which of them are this run's, in order.
var posts: PostRow
var post_ids: Array[int] = []
var _shapes: Array[CollisionShape3D] = []
var _wait_for_host := 0

func _init(p_length: float = 4.0, p_height: float = 2.3) -> void:
	length = p_length
	height = p_height
	id = "wire"
	max_hp = HP

func _ready() -> void:
	super._ready()
	add_to_group("camp")
	add_to_group("camp_wire")
	add_to_group("barricades")

func _build() -> void:
	# A body for each bay, so a gap where a post's gone is a gap.
	var n := maxi(1, bays.size())
	var w := length / float(n)
	for i in n:
		_shapes.append(Geo.box_shape(self, Vector3(w, height, THICK), Vector3(-length * 0.5 + w * (float(i) + 0.5), height * 0.5, 0.0)))
	if posts != null:
		posts.snapped.connect(_on_post_snapped)

func _refresh() -> void:
	if _shapes.is_empty():
		return
	var standing := hp > 0
	var r := health_ratio()
	_stand_up(r)
	for i in _shapes.size():
		var up := standing and not _bay_down(i)
		_shapes[i].set_deferred("disabled", not up)
		if i >= bays.size():
			continue
		for g in bays[i].size():
			# Strands part one height at a time as it's torn, the lowest last.
			bays[i][g].visible = up and (r > 0.55 or g < int(ceil(bays[i].size() * r / 0.55)))

func _bay_down(i: int) -> bool:
	if posts == null or i + 1 >= post_ids.size():
		return false
	return posts.is_broken(post_ids[i]) or posts.is_broken(post_ids[i + 1])

# Mending it stands its posts back up, as many as its health says.
func _stand_up(r: float) -> void:
	if posts == null or Time.get_ticks_msec() < _wait_for_host:
		return
	var gone := post_ids.filter(func(i: int) -> bool: return posts.is_broken(i))
	var most := int(ceil((1.0 - r) * float(post_ids.size())))
	while gone.size() > most:
		posts.mend(gone.pop_front())

func _on_post_snapped(i: int) -> void:
	if not post_ids.has(i):
		return
	if not Net.is_client() and hp > 0:
		# Each post is its share of the run.
		take_damage(maxi(1, ceili(float(max_hp) / float(post_ids.size()))))
	else:
		# On a client the wire's health is the host's to say, and it's a moment coming: the
		# post isn't to stand up again meanwhile.
		if Net.is_client():
			_wait_for_host = Time.get_ticks_msec() + 1500
		_refresh()

func _on_damaged() -> void:
	if is_inside_tree():
		FX.sparks(get_parent(), global_position + Vector3(0.0, 1.0, 0.0))
		Audio.sfx("hit", global_position, -8.0, 0.2)

func smoke_point() -> Vector3:
	return Vector3.INF

func repair_cost() -> Dictionary:
	return scrap_or_wood()

func repair_amount() -> int:
	return Balance.MEND_CAMP_WIRE

func display_name() -> String:
	return "the wire"

func surface_distance(p: Vector3) -> float:
	var local := to_local(p)
	var dx := maxf(0.0, absf(local.x) - length * 0.5)
	var dz := maxf(0.0, absf(local.z) - THICK * 0.5)
	return Vector2(dx, dz).length()

## Where a keeper stands to mend it: just inside the wire.
func work_point() -> Vector3:
	var c := Terrain.CAMP_C
	var inward := Vector3(c.x - global_position.x, 0.0, c.y - global_position.z)
	var n := global_transform.basis.z
	n.y = 0.0
	n = n.normalized()
	if n.dot(inward) < 0.0:
		n = -n
	return global_position + n * 0.9
