class_name Interior
extends Node3D
## A building a keeper can walk into: its room, and the cutaway that shows it.
##
## Everything above knee height (the roof, the upper walls, windows and door) hangs
## under `upper`. Playing alone, when your keeper steps inside, `upper` fades away so
## the camera looks down into the room, and comes back as they leave. If the house stands
## between the camera and its door, it goes as they come up to the door: the keeper is seen
## going in, and not as a shape on the slates. With more than one person playing the roofs
## stay on, and each keeper shows through whatever hides them (Player.set_outline).
##
## `walls()` builds a room's walls in those two bands with a doorway, and the collision
## boxes round it, so keepers walk in at the door and nowhere else.

## How fast the cutaway goes and comes back, per second.
const FADE := 1.8
## Only when obviously inside: this far in from the walls (not just in the doorway)...
const DEEP := 0.45
## ...for this long (not just passing through). Once lifted, the roof stays off until
## the keeper is out of the room altogether.
const SETTLE := 0.1
## Walls are cut at this height when you're inside.
const LOW := 0.7
## Somebody this near a doorway on the outside, and no further to either side, is at it.
const AT_DOOR := 1.4
const ASIDE := 0.85

var upper := Node3D.new()
## The room, in this node's space: half its width (x) and depth (z), and its height.
var half := Vector2(1.0, 1.0)
var height := 2.5
## Its doorways: [the middle of each, on the floor; the way in], in this node's space.
var doors: Array = []
var fade := 0.0
var _in_t := 0.0
var _open := false
## What stands in the room is drawn only from this near, or when it's been opened up to
## look down into: from outside, there's a door and a pane or two to see it through.
const SEEN_FROM := 16.0
var _things: Array[GeometryInstance3D] = []

## Everything under `what` stands in this room.
func hold(what: Node) -> void:
	for g: GeometryInstance3D in what.find_children("*", "GeometryInstance3D", true, false):
		g.visibility_range_end = SEEN_FROM
		_things.append(g)

## How much of the sky's light gets indoors. The room's own ambient light is given by a probe
## (which draws nothing: it has a box, and a colour for what's inside it), so the lamps and
## the fire have a dim room to light, and the outside of the walls is as bright as ever.
const INDOORS := 0.5
var _air: Array[ReflectionProbe] = []
var _air_t := 0.0

## The space inside a box `size` at `where` is indoors. Boxes may overlap; they should end
## within the thickness of the walls and the roof.
func shade(where: Transform3D, size: Vector3) -> void:
	var p := ReflectionProbe.new()
	p.interior = true
	p.intensity = 0.0
	p.cull_mask = 0
	p.enable_shadows = false
	p.update_mode = ReflectionProbe.UPDATE_ONCE
	p.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	p.size = size
	p.transform = where
	add_child(p)
	_air.append(p)
	# And no fog gets in.
	if _no_fog == null:
		_no_fog = FogMaterial.new()
		_no_fog.density = -8.0
		_no_fog.edge_fade = 0.02
	var clear := FogVolume.new()
	clear.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	clear.size = size
	clear.transform = where
	clear.material = _no_fog
	add_child(clear)

static var _no_fog: FogMaterial

## The room's lamps throw shadows (and stay inside the walls) for anybody near enough to see:
## a lamp that's only for the look of it, a fire in the hearth, from a graphics setting up.
const SHADOWS_FROM := 22.0
var _shown_at := -1
var _lamps: Array[Light3D] = []

func lit_by(lamp: Light3D, quality: int = 0) -> void:
	_lamps.append(lamp)
	lamp.set_meta(&"from_quality", quality)

func _daylight() -> void:
	var cam := get_viewport().get_camera_3d()
	var near := cam != null and cam.global_position.distance_squared_to(global_position) < SHADOWS_FROM * SHADOWS_FROM
	for l in _lamps:
		if is_instance_valid(l):
			l.shadow_enabled = near and Settings.quality >= int(l.get_meta(&"from_quality", 0))
	if _shown_at != Settings.quality:
		_shown_at = Settings.quality
		# (A lamp in here draws whatever throws a shadow six times over: only the furniture
		# does, and the cups and the blankets with it where there's a computer for it.)
		for g in _things:
			if is_instance_valid(g):
				if not g.has_meta(&"casts"):
					g.set_meta(&"casts", g.cast_shadow)
				var casts: int = g.get_meta(&"casts")
				g.cast_shadow = casts if _shown_at >= 2 or g.name == &"Beam" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var env := get_world_3d().environment
	if env == null:
		return
	for p in _air:
		p.ambient_color = env.ambient_light_color
		p.ambient_color_energy = env.ambient_light_energy * INDOORS

func _init() -> void:
	name = "Interior"
	upper.name = "Upper"
	add_child(upper)
	add_to_group("interiors")

## Whether a point is inside any building's room.
static func anywhere(tree: SceneTree, p: Vector3) -> bool:
	for r in tree.get_nodes_in_group("interiors"):
		if (r as Interior).contains(p):
			return true
	return false

## The room a point is in, if it's in one.
static func holding(tree: SceneTree, p: Vector3) -> Interior:
	for r in tree.get_nodes_in_group("interiors"):
		if (r as Interior).contains(p):
			return r
	return null

## Whether this screen cuts buildings away (one person playing on it, not on the LAN).
static func cutaway_mode() -> bool:
	return CameraDirector.free_on and not CameraDirector.looking and not Net.online()

func contains(p: Vector3, margin: float = 0.0) -> bool:
	var l := to_local(p)
	return absf(l.x) < half.x - margin and absf(l.z) < half.y - margin and l.y > -1.0 and l.y < height

## The house that's opened up for the one person playing, if there is one.
static func opened(tree: SceneTree) -> Interior:
	for r in tree.get_nodes_in_group("interiors"):
		if (r as Interior)._open:
			return r
	return null

## Whether `p` is at a doorway with the house between it and the camera. `going`: how
## they're moving, if they have to be on their way in (not just passing by).
func _behind_door(p: Vector3, going: Vector3 = Vector3.INF) -> bool:
	var l := to_local(p)
	var cam := get_viewport().get_camera_3d()
	if cam == null or doors.is_empty() or l.y < -1.0 or l.y > height:
		return false
	var c := to_local(cam.global_position) - l
	var over := Vector2(c.x, c.z).normalized()
	for d: Array in doors:
		var off := l - (d[0] as Vector3)
		var in_ := Vector2((d[1] as Vector3).x, (d[1] as Vector3).z)
		var along := Vector2(off.x, off.z).dot(in_)
		if along < -AT_DOOR or along > 1.0 or absf(Vector2(off.x, off.z).cross(in_)) > ASIDE or over.dot(in_) < 0.35:
			continue
		if going == Vector3.INF or along > -0.2:
			return true
		var v := global_basis.inverse() * going
		if Vector2(v.x, v.z).dot(in_) > 0.8:
			return true
	return false

func _process(delta: float) -> void:
	_air_t -= delta
	if _air_t <= 0.0 and not _air.is_empty():
		_air_t = 0.2
		_daylight()
	var who := CameraDirector.person
	var here := cutaway_mode() and who != null and is_instance_valid(who)
	var moving: Vector3 = (who as CharacterBody3D).velocity if here and who is CharacterBody3D else Vector3.ZERO
	if here and (contains(who.global_position, DEEP) or _behind_door(who.global_position, moving)):
		_in_t += delta
	else:
		_in_t = 0.0
	if _in_t >= SETTLE:
		_open = true
	elif not here or not (contains(who.global_position) or _behind_door(who.global_position)):
		_open = false
	var want := 1.0 if _open else 0.0
	# (Exactly there: turned round halfway, it can come back to a hair off nothing, and left at
	# that it still had its dots on, and wasn't there at all from close to.)
	if fade == want:
		return
	fade = move_toward(fade, want, delta * FADE)
	apply()

# ---- the roof coming off ----

## It goes through a screen of fine dots that thins out from the top of the house down. (All
## of it see-through at once, one wall showed through another, a house of glass; and the
## chimney's smoke was left standing on nothing.)
##
## The dots are each material's own fade with distance, worked by hand: `_far` is how far
## from the camera it's all there, and it's thinned to nothing over THIN metres short of it.
const THIN := 4.5
## What's drawn above, with what it wore: [mesh, surface (-1: its override), its own
## material, the same with the dots]. Gathered afresh each time, for a wall may have been
## given another since.
var _coats: Array = []
var _dotted := {}
# [what throws a shadow, how]: the roof's shadow goes before it does, unnoticed under it.
var _shades: Array = []
var _shaded := true
## What goes with the roof though it hangs from something else: smoke out of the chimney.
var _over: Array = []

func takes(what: GeometryInstance3D) -> void:
	_over = _over.filter(func(g: Variant) -> bool: return is_instance_valid(g))
	_over.append(what)
	what.set_instance_shader_parameter("gone", fade)

func apply() -> void:
	if _coats.is_empty() and _shades.is_empty():
		_dress()
	var k := fade
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		var reach := Vector3(half.x, height * 0.5, half.y).length() + 0.8
		var far := cam.global_position.distance_to(to_global(Vector3(0.0, height * 0.5, 0.0))) - reach + k * (reach * 2.0 + THIN)
		for m: BaseMaterial3D in _dotted.values():
			m.distance_fade_max_distance = far
			m.distance_fade_min_distance = maxf(0.0, far - THIN)
	if (k < 0.15) != _shaded:
		_shaded = k < 0.15
		for s: Array in _shades:
			if is_instance_valid(s[0]):
				(s[0] as GeometryInstance3D).cast_shadow = s[1] if _shaded else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	upper.visible = fade < 0.99
	for g: Variant in _over:
		if is_instance_valid(g):
			(g as GeometryInstance3D).set_instance_shader_parameter("gone", k)
	for g in _things:
		if is_instance_valid(g):
			g.visibility_range_end = 0.0 if fade > 0.0 else SEEN_FROM
	if fade <= 0.0:
		_undress()

func _dress() -> void:
	for g: GeometryInstance3D in upper.find_children("*", "GeometryInstance3D", true, false):
		if g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			_shades.append([g, g.cast_shadow])
		var mi := g as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		if mi.material_override != null:
			if mi.material_override is BaseMaterial3D:
				_coats.append([mi, -1, mi.material_override])
				mi.material_override = _dots(mi.material_override)
			continue
		for i in mi.mesh.get_surface_count():
			var m := mi.get_active_material(i) as BaseMaterial3D
			if m != null:
				_coats.append([mi, i, mi.get_surface_override_material(i)])
				mi.set_surface_override_material(i, _dots(m))

func _undress() -> void:
	for c: Array in _coats:
		if not is_instance_valid(c[0]):
			continue
		if int(c[1]) < 0:
			(c[0] as MeshInstance3D).material_override = c[2]
		else:
			(c[0] as MeshInstance3D).set_surface_override_material(int(c[1]), c[2])
	_coats.clear()
	_shades.clear()
	_dotted.clear()

func _dots(m: BaseMaterial3D) -> BaseMaterial3D:
	if not _dotted.has(m):
		var d := m.duplicate() as BaseMaterial3D
		d.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
		_dotted[m] = d
	return _dotted[m]

## Walls round a room `w` wide (x) and `d` deep (z), from `y0` up to `y0 + h`, `t` thick,
## with a doorway `door_w` wide and `door_h` high centred at `door_x` on the -Z side.
## Each wall goes in two bands: up to LOW in `lower` (it stays), the rest in `upper`.
## Collision boxes, full height, go on `body`. Returns the wall meshes.
func walls(body: CollisionObject3D, lower: Node3D, w: float, d: float, h: float, y0: float, t: float,
		mat: Material, door_x: float, door_w: float, door_h: float) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	# [centre x, centre z, size x, size z] for each run of wall.
	var runs := [
		[0.0, d * 0.5 - t * 0.5, w, t],
		[-w * 0.5 + t * 0.5, 0.0, t, d],
		[w * 0.5 - t * 0.5, 0.0, t, d],
	]
	var left := -w * 0.5
	var right := w * 0.5
	var dl := door_x - door_w * 0.5
	var dr := door_x + door_w * 0.5
	if dl - left > 0.01:
		runs.append([(left + dl) * 0.5, -d * 0.5 + t * 0.5, dl - left, t])
	if right - dr > 0.01:
		runs.append([(dr + right) * 0.5, -d * 0.5 + t * 0.5, right - dr, t])
	var low := minf(LOW, h)
	for r in runs:
		var sx: float = r[2]
		var sz: float = r[3]
		var at := Vector3(r[0], 0.0, r[1])
		var a := Geo.box(lower, Vector3(sx, low, sz), Color.WHITE, at + Vector3(0.0, y0 + low * 0.5, 0.0))
		a.material_override = mat
		out.append(a)
		var b := Geo.box(upper, Vector3(sx, h - low, sz), Color.WHITE, at + Vector3(0.0, y0 + low + (h - low) * 0.5, 0.0))
		b.material_override = mat
		out.append(b)
		Geo.box_shape(body, Vector3(sx, h, sz), at + Vector3(0.0, y0 + h * 0.5, 0.0))
	# Looked at over a keeper's shoulder, the view stays under the roof with them.
	var above := Geo.overhead(body)
	Geo.box_shape(above, Vector3(w, 0.12, d), Vector3(0.0, y0 + h + 0.08, 0.0))
	# Over the door.
	if h > door_h:
		var lintel := Geo.box(upper, Vector3(door_w, h - door_h, t), Color.WHITE, Vector3(door_x, y0 + door_h + (h - door_h) * 0.5, -d * 0.5 + t * 0.5))
		lintel.material_override = mat
		out.append(lintel)
		Geo.box_shape(above, Vector3(door_w, h - door_h, t), lintel.position)
	half = Vector2(w * 0.5 - t, d * 0.5 - t)
	height = y0 + h + 1.5
	doors = [[Vector3(door_x, y0, -d * 0.5), Vector3(0.0, 0.0, 1.0)]]
	return out
