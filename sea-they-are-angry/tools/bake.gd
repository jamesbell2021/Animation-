extends SceneTree
## Makes, for a build, what's the same at every start (scenes/util/baked.gd): the sounds, and
## then it opens the rock and the town and keeps what each made on the way, and what every
## body throws its shadow with (ShadowBody). Every one is read back to see that it's what was
## made. Ends in failure if any isn't, or if there's nothing to keep.
## scripts/pack_itch.sh runs it before the export and clears up after.
##   godot --headless --path . --script res://tools/bake.gd

func _init() -> void:
	_go.call_deferred()

func _go() -> void:
	var baked: GDScript = load("res://scenes/util/baked.gd")
	baked.baking = true
	baked.take("sounds", root.get_node("Audio").made_sounds)
	root.get_node("Players").wanted = 1
	for place: String in ["res://scenes/main.tscn", "res://scenes/harbour.tscn"]:
		var had: int = baked.made.size()
		root.get_node("Run").enter_harbour = place.contains("harbour")
		change_scene_to_file(place)
		for i in 600:
			await process_frame
			if current_scene != null and current_scene.scene_file_path == place and current_scene.get("wildlife") != null:
				break
		if baked.made.size() == had:
			_stop("%s made nothing to keep" % place)
			return
	load("res://scenes/util/shadow_body.gd").every()
	DirAccess.make_dir_recursive_absolute(baked.DIR)
	var bytes := 0
	for what: String in baked.made:
		var path: String = baked.DIR + what + ".res"
		var b: Resource = baked.new()
		b.it = baked.made[what]
		var err := ResourceSaver.save(b, path, ResourceSaver.FLAG_COMPRESS)
		var back := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
		if err != OK or back == null or not _same(back.it, b.it):
			_stop("%s isn't what was made (%s)" % [what, error_string(err)])
			return
		var size := FileAccess.get_file_as_bytes(path).size()
		bytes += size
		print("%-28s %6d kB" % [what, size / 1000])
	print("baked %d, %d kB" % [baked.made.size(), bytes / 1000])
	quit(0)

func _stop(why: String) -> void:
	printerr("BAKE FAILED: ", why)
	quit(1)

static func _same(a: Variant, b: Variant) -> bool:
	if typeof(a) != typeof(b):
		return false
	if a is Array:
		if a.is_empty() or a.size() != b.size():
			return false
		for i in a.size():
			if not _same(a[i], b[i]):
				return false
		return true
	if a is ArrayMesh:
		return a.get_surface_count() == b.get_surface_count() and a.surface_get_array_len(0) > 0 \
			and a.surface_get_arrays(0) == b.surface_get_arrays(0)
	if a is ConcavePolygonShape3D:
		return a.get_faces().size() > 0 and a.get_faces() == b.get_faces()
	if a is Image:
		return a.get_size() == b.get_size() and a.get_format() == b.get_format() and a.get_data() == b.get_data()
	return (a is PackedFloat32Array or a is Dictionary) and a.size() > 0 and a == b
