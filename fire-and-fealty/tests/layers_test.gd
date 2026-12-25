extends SceneTree
## Finds faces that lie in exactly the same place: the graphics card then picks one or the other afresh for every
## pixel of every frame, and the patch flickers.
##   godot --headless --path . -s tests/layers_test.gd -- [siege] [--where]

const NEAR := 0.004      # closer than this counts as the same place...
const FAR := 0.05        # ...or this, out in the room, where the graphics card can no longer tell things so finely apart
const DRAWER := 1.5
const SMALL := 0.006    # an overlap smaller than this is a few pixels at the very closest

var _bad := 0
var _where := false


func _init() -> void:
	var args := Array(OS.get_cmdline_user_args())
	_where = args.has("--where")
	var ids: Array = args.filter(func(a: String) -> bool: return not a.begins_with("--"))
	var all := ids.is_empty() and not args.has("--room")
	if all:
		ids = GameData.scenarios.keys()
	for id: String in ids:
		var b := Battle.new(id, 4).deploy()
		var made := BoardBuilder.new(b)
		_check(id + " board", made.ground_mesh())
		for i in b.board.buildings.size():
			_check("%s roof %d" % [id, i], made.roof_mesh(i))
		Wreck.through(b)
		_check(id + " after a hard battle", made.ground_mesh())
	if all or args.has("--room"):
		for i in 6:
			_check("trees %d" % i, BoardBuilder.tree_mesh(i))
		var room := Room.build(Vector2(36, 28))
		for m: MeshInstance3D in room.find_children("*", "MeshInstance3D", true, false):
			_check("room, %s %d" % [m.get_parent().name, m.get_index()], m.mesh, FAR if m.get_parent().name == &"Den" else NEAR)
		room.free()
	print("PASS" if _bad == 0 else "FAIL: %d overlapping faces" % _bad)
	quit(mini(_bad, 1))


func _check(what: String, m: ArrayMesh, near := NEAR) -> void:
	if m.get_surface_count() == 0:
		return
	var v: PackedVector3Array = m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var paint: PackedVector2Array = m.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
	# Faces go into drawers by the way they look and where they are, and each is compared with what is already there.
	var drawers := {}
	var found := 0
	var area := 0.0
	var spots := {}
	for i in range(0, v.size(), 3):
		var n := (v[i + 2] - v[i]).cross(v[i + 1] - v[i])
		if n.length() < 0.0002:
			continue
		n = n.normalized()
		var x := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
		var y := n.cross(x)
		var flat := _flatten(v, i, x, y)
		var d := n.dot(v[i])
		var box := AABB(v[i], Vector3.ZERO).expand(v[i + 1]).expand(v[i + 2]).grow(near)
		var look := Vector3i((n * 8.0).round())
		var from := Vector3i((box.position / DRAWER).floor())
		var to := Vector3i((box.end / DRAWER).floor())
		var seen := {}
		for gx in range(from.x, to.x + 1):
			for gy in range(from.y, to.y + 1):
				for gz in range(from.z, to.z + 1):
					var key := [look, gx, gy, gz]
					for other: Array in drawers.get(key, []):
						if seen.has(other[2]) or n.dot(other[0]) < 0.9999 or not box.intersects(other[3]):
							continue
						for cut: PackedVector2Array in Geometry2D.intersect_polygons(flat, _flatten(v, other[2], x, y)):
							var a := 0.0
							var mid := Vector2.ZERO
							for q in cut.size():
								a += cut[q].cross(cut[(q + 1) % cut.size()]) * 0.5
								mid += cut[q] / cut.size()
							# How far apart they are just there: hewn faces are not quite true to one another.
							if absf(a) > SMALL and absf((x * mid.x + y * mid.y + n * d).dot(other[0]) - other[1]) < near:
								seen[other[2]] = true
								found += 1
								area += absf(a)
								var spot := "facing (%.1f %.1f %.1f) at (%.2f %.2f %.2f), surface %d on %d" % [n.x, n.y, n.z, v[i].x, v[i].y, v[i].z, paint[i].x, paint[other[2]].x]
								spots[spot] = spots.get(spot, 0.0) + absf(a)
					if not drawers.has(key):
						drawers[key] = []
					drawers[key].append([n, d, i, box])
	if found:
		_bad += found
		print("BAD  %s: %d overlaps, %.2f square units" % [what, found, area])
		if _where:
			var keys := spots.keys()
			keys.sort_custom(func(a: String, b: String) -> bool: return spots[a] > spots[b])
			for s: String in keys.slice(0, 8):
				print("       %.3f  %s" % [spots[s], s])


func _flatten(v: PackedVector3Array, i: int, x: Vector3, y: Vector3) -> PackedVector2Array:
	var out := PackedVector2Array()
	for j in 3:
		out.append(Vector2(v[i + j].dot(x), v[i + j].dot(y)))
	if Geometry2D.is_polygon_clockwise(out):
		out.reverse()
	return out
