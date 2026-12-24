extends SceneTree
## Finds faces that lie in exactly the same place: the graphics card then picks one or the other afresh for every
## pixel of every frame, and the patch flickers.
##   godot --headless --path . -s tests/layers_test.gd -- [siege] [--where]

const NEAR := 0.004      # closer than this counts as the same place
const SMALL := 0.006    # an overlap smaller than this is a few pixels at the very closest

var _bad := 0
var _where := false


func _init() -> void:
	var args := Array(OS.get_cmdline_user_args())
	_where = args.has("--where")
	var ids: Array = args.filter(func(a: String) -> bool: return not a.begins_with("--"))
	var all := ids.is_empty()
	if all:
		ids = GameData.scenarios.keys()
	for id: String in ids:
		var b := Battle.new(id, 4).deploy()
		var made := BoardBuilder.new(b)
		_check(id + " board", made.ground_mesh())
		for i in b.board.buildings.size():
			_check("%s roof %d" % [id, i], made.roof_mesh(i))
		for u in b.units:
			_check("figure " + u.name, Sculptor.cast(u.type, u.name, u.side, u.mounted, false))
	if all:
		for i in 6:
			_check("trees %d" % i, BoardBuilder.tree_mesh(i))
		for m in Room.build(Vector2(36, 28)).get_children():
			_check("room", m.mesh)
	print("PASS" if _bad == 0 else "FAIL: %d overlapping faces" % _bad)
	quit(mini(_bad, 1))


func _check(what: String, m: ArrayMesh) -> void:
	if m.get_surface_count() == 0:
		return
	var v: PackedVector3Array = m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	# Faces go into drawers by plane and place, and each is compared with what is already there.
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
		var flat := PackedVector2Array()
		for j in 3:
			flat.append(Vector2(v[i + j].dot(x), v[i + j].dot(y)))
		if Geometry2D.is_polygon_clockwise(flat):
			flat.reverse()
		var d := n.dot(v[i])
		var box := Rect2(flat[0], Vector2.ZERO).expand(flat[1]).expand(flat[2])
		var me := [n, d, flat, box, v[i], x, y]
		var tone := Vector3i((n * 40.0).round())
		var seen := {}
		for gx in range(floori(box.position.x), floori(box.end.x) + 1):
			for gy in range(floori(box.position.y), floori(box.end.y) + 1):
				for gd in [floori(d * 20.0), floori(d * 20.0 + 0.5) + 100000]:
					var key := [tone, gx, gy, gd]
					for other: Array in drawers.get(key, []):
						if seen.has(other[4]) or absf(d - other[1]) > NEAR or n.dot(other[0]) < 0.9999 or not box.intersects(other[3]):
							continue
						for cut: PackedVector2Array in Geometry2D.intersect_polygons(flat, other[2]):
							var a := 0.0
							for q in cut.size():
								a += cut[q].cross(cut[(q + 1) % cut.size()]) * 0.5
							if absf(a) > SMALL:
								seen[other[4]] = true
								found += 1
								area += absf(a)
								var spot := "facing (%.1f %.1f %.1f) at (%.2f %.2f %.2f)" % [n.x, n.y, n.z, v[i].x, v[i].y, v[i].z]
								spots[spot] = spots.get(spot, 0.0) + absf(a)
					if not drawers.has(key):
						drawers[key] = []
					drawers[key].append(me)
	if found:
		_bad += found
		print("BAD  %s: %d overlaps, %.2f square units" % [what, found, area])
		if _where:
			var keys := spots.keys()
			keys.sort_custom(func(a: String, b: String) -> bool: return spots[a] > spots[b])
			for s: String in keys.slice(0, 8):
				print("       %.3f  %s" % [spots[s], s])
