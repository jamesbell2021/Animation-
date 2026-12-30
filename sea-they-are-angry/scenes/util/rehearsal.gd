class_name Rehearsal
extends RefCounted
## A place gone through once behind the loading line, before anybody's let into it
## (Loading.done).
##
## The first time a thing is drawn, the graphics card has to be told how to draw it, and the
## picture stands still until it has been: a blink on a good computer, seconds on a poor one,
## and worst of all in the first game ever played on it. Left to itself that comes in the
## middle of things: at the first creature, the first shot, the first street lamp round the
## corner. So all of it is drawn here first, a little each frame, with the line filling up:
##
##   - what's in the place, hidden or not, from high over the middle of it, one of each kind
##     of thing;
##   - what may yet come: the place's own rehearsal(), if it has one, says what (a list of
##     acts, each of which puts something there);
##   - the rest of what's in the place, and then the place as it is, looked at in the other
##     ways there are (the place's `looks`);
##   - and then the game's own first frame.
##
## The title is only a look at the rock: for that it's what's there and to be seen, and no
## more (a glance). The rest comes when the rock's played.
##
## The place is held still meanwhile, none of it makes a sound, and nothing it does counts:
## it's as it was when it's let go.

## When a frame takes this much longer than the quickest has (ms), the next does half as
## much; when it takes less than this, twice as much. So a card that's been told it all
## before is through it in a few dozen frames, about a second.
const LONG := 1000.0
const SHORT := 200.0
## But no more than so many new kinds of thing in one frame, or so many acts.
const KINDS := 8
const ACTS := 4
## Nobody waits longer than this for it (ms). What there wasn't time for comes when it
## comes, and the next time the place is opened it gets that much further.
static var longest := 60000

## Where the acts put what they've to show: it goes when they're over.
var stage: Node3D
## The acts for when the place is as it is again: one at a time, and last.
var looks: Array[Callable] = []
## The place's own clearing up after its acts, done however far they got.
var after: Callable

## It went through all of it. (Not if the place was left, or there wasn't time.)
var through := false
## The last of the engine's frames that it got to.
var beat := 0

var _place: Node
var _on := false
var _was_paused := false
## What runs through a pause, and how: [node, its own process mode].
var _held: Array = []
## [the place's own camera, the one that's looked through instead, how big its picture is].
var _eyes: Array = []
var _things: Array[VisualInstance3D] = []
var _come: Array[Node] = []
var _least := INF
var _many := 1
var _until := 0
var _line: Callable
var _lamp: OmniLight3D
var _all := 1.0
var _done := 0.0
## What the acts' things were made of, kept to the end of the sitting. (What's made in code
## is told to the card again if the last of it's been thrown away.)
static var _kept := {}

## Go through it all, or give it a glance, telling `line` how far it's got (0 to 1).
func run(place: Node, glance: bool, line: Callable) -> void:
	_place = place
	_line = line
	_until = Time.get_ticks_msec() + longest
	_hold()
	stage = Node3D.new()
	stage.name = "Rehearsal"
	place.add_child(stage)
	for n: VisualInstance3D in place.find_children("*", "VisualInstance3D", true, false):
		if not glance or n.is_visible_in_tree():
			_things.append(n)
	var acts: Array[Callable] = []
	if place.has_method("rehearsal") and not glance:
		acts = place.rehearsal(self)
	var kinds := _by_kind()
	_all = float(kinds + (acts.size() + looks.size()) * 4 + 1)
	_stand_back()
	# The sky and the air by themselves, and the lights.
	_only_lights()
	if not await _drawn():
		return
	# (In the order it'd be missed in, if there isn't time for it all.)
	if not await _one_by_one(0, kinds, KINDS):
		return
	if not await _one_by_one_of(acts):
		return
	if not await _one_by_one(kinds, _things.size(), _things.size()):
		return
	if not looks.is_empty() and not _late():
		as_it_is()
		if not await _one_by_one_of(looks):
			return
	through = not _late()
	stop()

# What there is, from one to another of them. (Each of them once: it's quicker without the
# last lot.)
func _one_by_one(from: int, to: int, most: int) -> bool:
	_many = 1
	_least = INF
	var i := from
	while i < to and not _late():
		var t := Time.get_ticks_usec()
		var up := mini(_many, to - i)
		for k in up:
			_show(_things[i + k])
		if from == 0:
			_done += float(up)
			_line.call(_done / _all)
		if not await _drawn():
			return false
		_pace(t, most)
		for k in up:
			_hide(_things[i + k])
		i += up
	return true

# What may come. (An act has more in it than one thing: it counts for four of them.)
func _one_by_one_of(acts: Array[Callable]) -> bool:
	_many = 1
	_least = INF
	var i := 0
	while i < acts.size() and not _late():
		var t := Time.get_ticks_usec()
		var up := mini(_many, acts.size() - i) if acts != looks else 1
		for k in up:
			_act(acts[i + k])
		i += up
		_done += 4.0 * float(up)
		_line.call(_done / _all)
		if not await _drawn():
			return false
		_pace(t, ACTS)
	return true

## Give the place back as it was. (Also when it's been left half way.) What matters most
## comes first: whatever went wrong, the game would go on.
func stop() -> void:
	if not _on:
		return
	_on = false
	var tree := Engine.get_main_loop() as SceneTree
	tree.paused = _was_paused
	Audio.hush = false
	Feel.trauma = 0.0
	for h: Array in _held:
		if is_instance_valid(h[0]):
			(h[0] as Node).process_mode = h[1]
	for e: Array in _eyes:
		if is_instance_valid(e[1]):
			(e[1] as Camera3D).get_viewport().scaling_3d_scale = e[2]
			(e[1] as Camera3D).queue_free()
	for n in _come:
		if is_instance_valid(n):
			_keep(n)
	if is_instance_valid(_place) and _place.is_inside_tree() and after.is_valid():
		after.call()
	# (What's come and isn't on the stage, or gone with that, is the place's to keep.)
	for n in _come:
		if is_instance_valid(n) and n is VisualInstance3D:
			_things.append(n)
	if is_instance_valid(stage):
		stage.queue_free()
	as_it_is()

## For the acts: the place itself again, as it is and as its own camera has it.
func as_it_is() -> void:
	for n in _things:
		if is_instance_valid(n) and n.is_inside_tree() and not n.is_queued_for_deletion():
			_put_back(n)
	for e: Array in _eyes:
		if is_instance_valid(e[0]) and (e[0] as Camera3D).is_inside_tree():
			(e[0] as Camera3D).current = true

## For the acts: something put on the stage.
func put(n: Node3D, at: Vector3) -> void:
	stage.add_child(n)
	n.global_position = at

## For the acts: the sea's creatures, as the story has them (Enemy).
func creatures(at: Vector3) -> Array[Callable]:
	var out: Array[Callable] = []
	for model: String in ["drowned", "drowned_b", "drowned_c", "bloated", "smotherer", "crab", "squid", "eel_head"]:
		out.append(func() -> void:
			var c := CharacterRig.create(model)
			if c != null:
				put(c, at))
	return out

## For the acts: what's thrown up anywhere in the game (FX), on the ground at `at` and on the
## water at `sea`.
func effects(at: Vector3, sea: Vector3) -> Array[Callable]:
	var stuff := Color(0.40, 0.42, 0.18)
	return [
		func() -> void:
			FX.splash(stage, sea)
			FX.plunge(stage, sea),
		func() -> void:
			FX.breaker(stage, sea)
			FX.blow(stage, sea),
		func() -> void:
			FX.burst(stage, at)
			FX.spray(stage, at, Vector3.BACK, stuff)
			FX.impact(stage, at, Vector3.BACK, stuff),
		func() -> void:
			FX.steam(stage, at)
			FX.steam(stage, at, true)
			FX.steam_burst(stage, at),
		func() -> void:
			FX.sparks(stage, at)
			FX.embers(stage, at)
			FX.fireball(stage, at),
		func() -> void:
			FX.splinters(stage, at)
			FX.dust(stage, at)
			FX.damage_number(stage, at, 1),
	]

## Is it still at it?
func going_on() -> bool:
	return _on

# (Twice, where lamps have soft shadows: a thing near one that has is drawn another way.)
func _drawn() -> bool:
	for wide: float in ([0.0, 0.1] if Shades.soft else [0.0]):
		if is_instance_valid(_lamp):
			_lamp.light_size = wide
		beat = Engine.get_frames_drawn()
		await RenderingServer.frame_post_draw
		if not _on:
			return false
		if not is_instance_valid(_place) or not _place.is_inside_tree():
			stop()
			return false
	return true

func _late() -> bool:
	return Time.get_ticks_msec() > _until

func _pace(since: int, most: int) -> void:
	var ms := float(Time.get_ticks_usec() - since) / 1000.0
	_least = minf(_least, ms)
	if ms - _least < SHORT:
		_many = mini(_many * 2, most)
	elif ms - _least > LONG:
		_many = maxi(1, _many / 2)

# Everything stands still, what runs through a pause too: the title, the opening, the
# studio's logo over them. (They'd be half over when the line went.)
func _hold() -> void:
	_on = true
	var tree := _place.get_tree()
	var all := _place.find_children("*", "", true, false)
	all.append(_place)
	var logo := tree.root.get_node_or_null("StudioSplash")
	if logo != null:
		all.append(logo)
	for n: Node in all:
		if n.process_mode == Node.PROCESS_MODE_ALWAYS or n.process_mode == Node.PROCESS_MODE_WHEN_PAUSED:
			_held.append([n, n.process_mode])
			n.process_mode = Node.PROCESS_MODE_PAUSABLE
	_was_paused = tree.paused
	tree.paused = true
	Audio.hush = true

# From so high over the middle of the place that all of it's in sight. (With the screen
# split there are two cameras to see to.)
func _stand_back() -> void:
	var xs := PackedFloat32Array()
	var zs := PackedFloat32Array()
	for n in _things:
		if n is GeometryInstance3D:
			xs.append(n.global_position.x)
			zs.append(n.global_position.z)
	if xs.is_empty():
		return
	xs.sort()
	zs.sort()
	var m := xs.size()
	var middle := Vector3(xs[m / 2], 0.0, zs[m / 2])
	# A lamp over the lot, too faint to see. A thing's drawn into a lamp's shadows in a way of
	# its own, and lit by a lamp with soft ones in another: that's to be told as well, about
	# every kind there is. (Which of the place's own lamps have them changes: Shades.)
	_lamp = OmniLight3D.new()
	_lamp.light_energy = 0.001
	_lamp.shadow_enabled = true
	_lamp.omni_range = 500.0
	stage.add_child(_lamp)
	_lamp.global_position = middle + Vector3(0.0, 40.0, 0.0)
	var wide := maxf(maxf(xs[m * 19 / 20] - middle.x, middle.x - xs[m / 20]), maxf(zs[m * 19 / 20] - middle.z, middle.z - zs[m / 20]))
	wide = clampf(wide, 20.0, 400.0)
	for c: Camera3D in _place.find_children("*", "Camera3D", true, false):
		if not c.current:
			continue
		var v := c.get_viewport()
		var e := Camera3D.new()
		e.fov = 100.0
		e.far = maxf(c.far, wide * 4.0)
		e.environment = c.environment
		e.attributes = c.attributes
		v.add_child(e)
		e.look_at_from_position(middle + Vector3(0.0, wide, 0.01), middle, Vector3.FORWARD)
		e.current = true
		# (Small: nobody sees these, and it's the same things to be told at any size.)
		_eyes.append([c, e, v.scaling_3d_scale])
		v.scaling_3d_scale = 0.25

func _only_lights() -> void:
	for n in _things:
		if is_instance_valid(n) and n is Light3D:
			_show(n)
		else:
			_hide(n)

func _hide(n: Variant) -> void:
	if is_instance_valid(n) and not n is Light3D:
		RenderingServer.instance_set_visible((n as VisualInstance3D).get_instance(), false)

# One of each kind of thing there is to draw put before the others: how many that is. As far
# as the card's concerned a kind is what it's made of, and how its shape is written down.
# (The one nearest a lamp: a lamp's shadows are drawn in a way of their own, and there's that
# to tell about each kind too.)
func _by_kind() -> int:
	var lamps: Array[Light3D] = []
	for n in _things:
		if (n is OmniLight3D or n is SpotLight3D) and (n as Light3D).shadow_enabled:
			lamps.append(n)
	var best := {}
	for n in _things:
		var kinds := _kinds(n)
		if kinds.is_empty():
			continue
		var away := INF
		for l in lamps:
			away = minf(away, n.global_position.distance_squared_to(l.global_position))
		for k: String in kinds:
			if not best.has(k) or away < float(best[k][1]):
				best[k] = [n, away]
	var picked := {}
	for k: String in best:
		picked[best[k][0]] = true
	# (What's there to be seen before what's hidden.)
	var firsts: Array[VisualInstance3D] = []
	for seen: bool in [true, false]:
		for n: VisualInstance3D in picked:
			if n.is_visible_in_tree() == seen:
				firsts.append(n)
	firsts.append_array(_things.filter(func(n: VisualInstance3D) -> bool: return not picked.has(n)))
	_things = firsts
	return picked.size()

func _kinds(n: VisualInstance3D) -> Array[String]:
	var out: Array[String] = []
	if not n is GeometryInstance3D:
		out.append(n.get_class() + (str((n as Light3D).shadow_enabled) if n is Light3D else ""))
		return out
	var g := n as GeometryInstance3D
	var mesh := _mesh_of(g)
	if mesh == null:
		out.append(n.get_class())
	else:
		for s in mesh.get_surface_count():
			var m := g.material_override
			if m == null:
				m = (g as MeshInstance3D).get_active_material(s) if g is MeshInstance3D else mesh.surface_get_material(s)
			out.append("%s %s %s" % [n.get_class(), mesh.surface_get_format(s) if mesh is ArrayMesh else mesh.get_class(), _made_of(m)])
	if g.material_overlay != null:
		out.append("over " + _made_of(g.material_overlay))
	if g is GPUParticles3D:
		out.append("fly " + _made_of((g as GPUParticles3D).process_material))
	return out

static func _mesh_of(g: GeometryInstance3D) -> Mesh:
	if g is MeshInstance3D:
		return (g as MeshInstance3D).mesh
	if g is MultiMeshInstance3D:
		return (g as MultiMeshInstance3D).multimesh.mesh if (g as MultiMeshInstance3D).multimesh != null else null
	if g is GPUParticles3D:
		return (g as GPUParticles3D).draw_pass_1
	return null

static func _made_of(m: Material) -> String:
	if m == null:
		return "-"
	var s := m as ShaderMaterial
	var own := str(s.shader.get_instance_id()) if s != null and s.shader != null else str(m.get_instance_id())
	return own if m.next_pass == null else own + ">" + _made_of(m.next_pass)

# Seen whether it's hidden or not, and however far off. (Only the drawing's told: the thing
# itself doesn't know.)
func _show(it: Variant) -> void:
	if not is_instance_valid(it) or not (it as Node).is_inside_tree():
		return
	var n := it as VisualInstance3D
	RenderingServer.instance_set_visible(n.get_instance(), true)
	var g := n as GeometryInstance3D
	if g != null and g.visibility_range_end > 0.0:
		RenderingServer.instance_geometry_set_visibility_range(n.get_instance(), 0.0, 0.0, 0.0, 0.0, RenderingServer.VISIBILITY_RANGE_FADE_DISABLED)
	var p := n as GPUParticles3D
	if p != null and not p.emitting:
		RenderingServer.particles_set_emitting(p.get_base(), true)

func _put_back(n: VisualInstance3D) -> void:
	RenderingServer.instance_set_visible(n.get_instance(), n.is_visible_in_tree())
	var g := n as GeometryInstance3D
	if g != null and g.visibility_range_end > 0.0:
		RenderingServer.instance_geometry_set_visibility_range(n.get_instance(), g.visibility_range_begin, g.visibility_range_end, g.visibility_range_begin_margin, g.visibility_range_end_margin, g.visibility_range_fade_mode as int)
	var p := n as GPUParticles3D
	if p != null and not p.emitting:
		RenderingServer.particles_restart(p.get_base())
		RenderingServer.particles_set_emitting(p.get_base(), false)

func _act(does: Callable) -> void:
	var tree := _place.get_tree()
	var was := FX.ambient
	# (Not told to the other machines: they've rehearsals of their own.)
	FX.ambient = true
	tree.node_added.connect(_note)
	does.call()
	tree.node_added.disconnect(_note)
	FX.ambient = was

func _note(n: Node) -> void:
	_come.append(n)
	if n is VisualInstance3D:
		# (When it's all there: it's told of itself from the top down.)
		_show_soon.call_deferred(n)

func _show_soon(n: VisualInstance3D) -> void:
	if _on and is_instance_valid(n):
		_show(n)

# What it's made of outlasts it.
static func _keep(n: Node) -> void:
	var g := n as GeometryInstance3D
	if g == null:
		return
	var stuff: Array = [g.material_override, g.material_overlay, _mesh_of(g)]
	if g is GPUParticles3D:
		stuff.append((g as GPUParticles3D).process_material)
	if g is MeshInstance3D:
		for s in (g as MeshInstance3D).get_surface_override_material_count():
			stuff.append((g as MeshInstance3D).get_surface_override_material(s))
	for r: Resource in stuff:
		if r != null and not _kept.has(r):
			_kept[r] = true
