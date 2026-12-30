class_name Shades
extends Node
## Which lamps throw shadows.
##
## Any lamp, lantern, searchlight or fire out of doors may (Shades.may). But one that does has
## to have everything round it drawn again, from where it stands, so only those that matter
## most to whoever's looking do: the strongest, nearest what's being looked at, and as many as
## the graphics setting has room for (Settings.apply_graphics sets `most`). That's gone into
## again a few times a second. A lamp's shadows come up and die away over a third of a second,
## so nobody sees them change hands.
##
## What's lit for an instant (a gun going off, a drum going up) has a place kept for it:
## Shades.flash.
##
## The lamps inside a room are the room's own business (Interior.lit_by), and the lighthouse's
## and the harbour light's always throw them. The world has one of these (main.gd).

const GROUP := "shades"
## Seconds between one look at them and the next, and how fast a lamp's shadows come and go.
const EVERY := 0.2
const FADE := 3.0
## One that has them keeps them until another's so much the better: two as good as each other
## would be passing them back and forth.
const KEEPS := 1.35
## How far off what's looked at a lamp is only half as good.
const HALF := 9.0

## How many may at once, and whether the instant ones do.
static var most := 6
static var flashes := true
## Whether a flame's or a bulb's own width softens what's far off it (`wide`).
static var soft := true

static var _flash: WeakRef

var _t := 0.0
var _pictures := 1

## This light may throw shadows. `weight`: how much it matters beside others as near and as
## strong (a keeper's own lantern, right in front of them, more than any). `wide`: how big the
## flame or the bulb is, in metres: the shadows of what's far off it go softer. `deep`: how
## black they are (what's in somebody's hand is always half hidden behind whoever holds it).
static func may(light: Light3D, weight: float = 1.0, wide: float = 0.0, deep: float = 1.0) -> void:
	light.shadow_enabled = false
	light.shadow_opacity = 0.0
	light.set_meta(&"shade", weight)
	light.set_meta(&"wide", wide)
	light.set_meta(&"deep", deep)
	light.add_to_group(GROUP)

## A light that's only there for an instant. The last one to go off has the shadows.
static func flash(light: Light3D) -> void:
	if not flashes:
		light.shadow_enabled = false
		return
	var was: Light3D = _flash.get_ref() if _flash != null else null
	if was != null and was != light:
		was.shadow_enabled = false
	light.shadow_enabled = true
	_flash = weakref(light)

## How far off the middle of whoever's carrying it a lantern's light burns, at the least.
## (No further than a wall can come to them.)
const HELD_OFF := 0.34

## Someone's own lantern: its light a little out from the lantern itself, away from them.
## Right up against their hip, it lit one half of the world and left them the other.
static func off_the_hip(light: Node3D, at: Vector3, who: Vector3) -> void:
	var out := Vector2(at.x - who.x, at.z - who.z)
	var far := out.length()
	if far > 0.02 and far < HELD_OFF:
		out *= HELD_OFF / far
		at = Vector3(who.x + out.x, at.y, who.z + out.y)
	light.global_position = at

func _init() -> void:
	name = "Shades"

func _process(delta: float) -> void:
	_t -= delta
	if _t <= 0.0:
		_t = EVERY
		choose()
	for l: Light3D in get_tree().get_nodes_in_group(GROUP):
		if not l.shadow_enabled:
			continue
		var on: bool = l.get_meta(&"shaded", false)
		l.shadow_opacity = move_toward(l.shadow_opacity, float(l.get_meta(&"deep", 1.0)) if on else 0.0, delta * FADE)
		if not on and l.shadow_opacity <= 0.0:
			l.shadow_enabled = false

## Who has them now. (`at_once`: without the coming and going.)
func choose(at_once: bool = false) -> void:
	var eyes := _looked_at()
	if eyes.is_empty():
		return
	var rows: Array = []
	for l: Light3D in get_tree().get_nodes_in_group(GROUP):
		var on := l.is_visible_in_tree() and l.light_energy > 0.05
		if on:
			var k := worth(l, eyes)
			if l.get_meta(&"shaded", false):
				k *= KEEPS
			rows.append([k, l])
		else:
			# (Dark: nobody's to see it lose them.)
			l.set_meta(&"shaded", false)
			l.shadow_enabled = false
			l.shadow_opacity = 0.0
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	# (Every picture on a split screen draws them all again for itself: so fewer, though each
	# still has more than half of what one would have.)
	var room := ceili(float(most) * 2.0 / float(_pictures + 1))
	for i in rows.size():
		var l: Light3D = rows[i][1]
		var on := i < room
		l.set_meta(&"shaded", on)
		if on:
			l.shadow_enabled = true
			l.light_size = float(l.get_meta(&"wide", 0.0)) if soft else 0.0
		if at_once:
			l.shadow_enabled = on
			l.shadow_opacity = float(l.get_meta(&"deep", 1.0)) if on else 0.0

## How much a light's shadows would be to see, from what's being looked at.
static func worth(l: Light3D, eyes: Array[Vector3]) -> float:
	var at := l.global_position
	var reach := 1.0
	if l is SpotLight3D:
		# (What it's for is where it's pointing.)
		reach = (l as SpotLight3D).spot_range
		at -= l.global_basis.z.normalized() * reach * 0.4
	elif l is OmniLight3D:
		reach = (l as OmniLight3D).omni_range
	var near := INF
	for e in eyes:
		near = minf(near, e.distance_to(at))
	var strong := clampf(l.light_energy * reach / 20.0, 0.15, 2.0)
	return float(l.get_meta(&"shade", 1.0)) * strong / (1.0 + near * near / (HALF * HALF))

# What each camera's looking at: down from overhead, the ground in the middle of the picture;
# along it, a few steps on.
func _looked_at() -> Array[Vector3]:
	var out: Array[Vector3] = []
	var views: Array = [get_viewport()]
	views.append_array(get_tree().get_nodes_in_group("game_views"))
	for v: Viewport in views:
		var sub := v as SubViewport
		if v.disable_3d or (sub != null and sub.render_target_update_mode == SubViewport.UPDATE_DISABLED):
			continue
		var c := v.get_camera_3d()
		if c == null:
			continue
		var way := -c.global_basis.z
		var on := 6.0
		if way.y < -0.35:
			on = clampf((c.global_position.y - Terrain.SEA_LEVEL - 1.5) / -way.y, 3.0, 45.0)
		out.append(c.global_position + way * on)
	_pictures = maxi(out.size(), 1)
	return out
