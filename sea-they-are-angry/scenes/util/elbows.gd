class_name Elbows
extends RefCounted
## Elbow room, in the story: nobody stands in the same place as somebody else, nor walks
## through them. Each asks as it moves how far it's into whoever is round it, and gives way:
## all of it to one who's busy or being played, and its share to one that gives way too.
## People make room for people, and creatures for creatures. (Between the two there are
## blows; and Hold the Town's horde has its own: Swarm.)

## How big round somebody is.
const MAN := 0.33
## They keep to their right in passing, so that two who meet head on don't stop there.
const RIGHT := 0.35
## No further up or down from each other than this, to be in each other's way.
const LEVEL := 1.2

enum { PEOPLE, CREATURES }

# Who's where, drawn up once a physics frame: [id, place, how big round, how much of the way
# it gives (0 to 1), which, going (x, z)].
static var _drawn := -1
static var _all: Array[Array] = []

static func _look(tree: SceneTree) -> void:
	var now := Engine.get_physics_frames()
	if now == _drawn:
		return
	_drawn = now
	_all.clear()
	for k in tree.get_nodes_in_group("player"):
		var p := k as Player
		if p == null or not p.is_visible_in_tree() or p.downed or p.riding != null or p.is_climbing():
			continue
		var stays := not p.ai or p.operating or p.manning != null or p.in_menu
		_all.append([p.get_instance_id(), p.global_position, MAN, 0.0 if stays else 1.0, PEOPLE, Vector2(p.velocity.x, p.velocity.z)])
	for n in tree.get_nodes_in_group("villagers"):
		var v := n as Villager
		if v == null or not v.visible or not (v.state == "about" or v.state == "walking"):
			continue
		_all.append([v.get_instance_id(), v.global_position, MAN, v.gives_way(), PEOPLE, v.going])
	for n in tree.get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or not e.visible or not e.takes_room():
			continue
		_all.append([e.get_instance_id(), e.global_position, e.room(), e.gives_way(), CREATURES, Vector2(e.velocity.x, e.velocity.z)])

## How far `me` is to move to be out of the rest of its sort (m, on the flat): `broad`, how
## big round it is; `gives`, how much of the way it gives.
static func push(me: Node3D, broad: float, gives: float, sort: int) -> Vector3:
	if Terrain.chapter == 3 or gives <= 0.0:
		# (Aboard the Mary Ann everybody has their place.)
		return Vector3.ZERO
	_look(me.get_tree())
	var p := me.global_position
	var id := me.get_instance_id()
	var out := Vector2.ZERO
	for w: Array in _all:
		if w[4] != sort or w[0] == id:
			continue
		var q: Vector3 = w[1]
		var need: float = broad + w[2]
		var by := Vector2(p.x - q.x, p.z - q.z)
		if absf(by.x) >= need or absf(by.y) >= need or absf(p.y - q.y) > LEVEL:
			continue
		var d := by.length()
		if d >= need:
			continue
		var theirs: float = w[3]
		# (One right on top of the other: opposite ways, whichever they are.)
		var way := by / d if d > 0.02 else Vector2.from_angle(float((id ^ int(w[0])) % 628) * 0.01) * (1.0 if id > int(w[0]) else -1.0)
		out += way.rotated(-RIGHT) * (need - d) * gives / (gives + theirs)
	return Vector3(out.x, 0.0, out.y)

## Somebody else stands at `spot`, nearer it than `me` is: it's theirs, and beside it will do.
static func taken(me: Node3D, spot: Vector3) -> bool:
	_look(me.get_tree())
	var id := me.get_instance_id()
	var mine := Geo.flat_dist(me.global_position, spot)
	for w: Array in _all:
		if w[4] == PEOPLE and w[0] != id and absf((w[1] as Vector3).y - spot.y) < LEVEL:
			var d := Geo.flat_dist(w[1], spot)
			if d < 0.6 and (d < mine or (d == mine and id > int(w[0]))):
				return true
	return false

## Whoever is in the way of `me`, going `way` (standing, or coming the other way), the nearest
## of them: [where they are, how big round], or nothing. Not one of the creatures unless
## `any`: those it goes wider of.
static func in_the_way(me: Node3D, way: Vector2, ahead: float, aside: float, any: bool = false) -> Array:
	_look(me.get_tree())
	var p := me.global_position
	var id := me.get_instance_id()
	var best := []
	var least := ahead
	for w: Array in _all:
		if (w[4] != PEOPLE and not any) or w[0] == id:
			continue
		var q: Vector3 = w[1]
		var to := Vector2(q.x - p.x, q.z - p.z)
		var more: float = maxf(0.0, w[2] - MAN)
		var on := to.dot(way) - more
		if on < 0.1 - more or on > least or absf(way.cross(to)) > aside + more or absf(q.y - p.y) > LEVEL:
			continue
		# (One going the same way isn't.)
		if (w[5] as Vector2).dot(way) > 0.8:
			continue
		least = on
		best = [q, w[2]]
	return best
