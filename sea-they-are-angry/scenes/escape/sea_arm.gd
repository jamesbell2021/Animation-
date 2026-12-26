class_name SeaArm
extends Enemy
## A great arm out of the sea in the Mary Ann's way (the Escape, docs/ESCAPE.md). It lies
## under the water ahead, a swirl on the surface that follows her across the channel;
## near enough, it rears up out of the sea beside her course, hangs there swaying, and
## comes down across the place she will be. Steer out from under it, or put enough into
## it while it is up (arrows, the shotgun, a petrol bomb) and it goes back under.
##
## It belongs to the world that goes past her (the Escape's `world` node): its position is
## where it rose, in the world's frame. The Escape asks it where it will land
## (`impact_point`) and is told when it does (`landed`).

signal landed(arm: SeaArm, at: Vector3)

## Through the water this far ahead of her (m, her frame) it rears up, and this long
## before it reaches her it comes down.
const RISE_AT := 24.5
## The sea boils where it will come up: from this far short of there, and so big a patch.
const BOIL_FROM := 6.5
const BOIL := Vector2(2.7, 2.3)
const RISE_TIME := 1.1
const SLAP_TIME := 0.5
const LIE_TIME := 0.9
const SINK_TIME := 1.4
## Where it rises: this far ahead of where it will land, and off to one side.
const BASE_AHEAD := 1.2
const BASE_SIDE := 4.4
## Where along her it comes down (x, from her middle): on the fore deck, clear of the seven
## and the wheelhouse, over the rail.
const LANDS_AT := 4.3
## How thick it is at the water (its radius): her hull shoves it aside, never through it.
const GIRTH := 0.95
## Its height when reared, and its tube.
const HEIGHT := 7.5
const RINGS := 56
const SIDES := 20
const THICK := 0.95
const TIP := 0.07
const SKIN := Color(0.16, 0.2, 0.22)
const BELLY := Color(0.72, 0.68, 0.58)
const GLOW := Color(0.35, 1.0, 0.9)

## How wide the blow is where it lands (m).
var radius := 2.2
## The Escape: tells it how far across the boat is now (world z), and how far she has
## come (so it knows how far ahead it is).
var escape: Node
## Where it will land, in the world's frame (y at the sea).
var aim := Vector3.ZERO
var side := 1.0
var _inst: MeshInstance3D
var _mat: ShaderMaterial
var _swirl: MeshInstance3D
var _swirl_mat: ShaderMaterial
var _glow: OmniLight3D
var _tip := Vector3.ZERO
var _sway := 0.0
var _rise := 0.0
var _bubble_t := 0.0
var _boil: Churn
var _slap_from := Vector3.ZERO
# Down across her (and holding on): where its root was, from her, as it took hold.
var _aboard := false
var _grip := Vector3.ZERO
var _let_go := Vector3.ZERO

func _init() -> void:
	max_hp = 60
	hp = 60
	speed = 0.0
	mass = 9.0
	reach = 0.0

func _ready() -> void:
	super._ready()
	collision_layer = 0
	collision_mask = 0
	change_state(&"Lurk")

# No coming ashore: it begins under the water.
func _enter_Emerge() -> void:
	pass

func _build() -> void:
	# One arm modelled once for them all; the shader bends it (sea_arm.gdshader).
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://shaders/sea_arm.gdshader")
	_mat.set_shader_parameter("thick", THICK)
	_mat.set_shader_parameter("tip", TIP)
	_mat.set_shader_parameter("glow_color", GLOW)
	_inst = MeshInstance3D.new()
	_inst.mesh = _arm_mesh()
	_inst.material_override = _mat
	_inst.custom_aabb = AABB(Vector3(-14.0, -6.0, -14.0), Vector3(28.0, 18.0, 28.0))
	_inst.visible = false
	# No shadow from the moon: a long black band across the water read as the arm itself.
	_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_inst)
	# Its own cold glow on the water about it: it is seen coming in the dark.
	_glow = OmniLight3D.new()
	_glow.light_color = GLOW
	Look.shine(_glow, 0.0)
	_glow.omni_range = 7.0
	# (Off smooth water it was a white-hot blot.)
	_glow.light_specular = 0.08
	_glow.shadow_enabled = false
	add_child(_glow)
	# The whirlpool where it will come down, as wide as the blow.
	_swirl_mat = ShaderMaterial.new()
	_swirl_mat.shader = preload("res://shaders/swirl.gdshader")
	_swirl_mat.set_shader_parameter("foam_tex", preload("res://art/textures/sea_foam.png"))
	# Over the fog and everything else: the place it will come down must show.
	_swirl_mat.render_priority = 10
	_swirl = MeshInstance3D.new()
	var card := PlaneMesh.new()
	card.size = Vector2(2.0, 2.0)
	_swirl.mesh = card
	_swirl.material_override = _swirl_mat
	_swirl.top_level = true
	_swirl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_swirl)

func is_vulnerable() -> bool:
	return state == &"Rise" or state == &"Rear"

## Where it will land, in the boat's frame (the scene's).
func impact_point() -> Vector3:
	var w := get_parent() as Node3D
	return w.to_global(aim) if w != null else aim

# The water at a place (effects want it in the world's frame, not the sea's own).
func _on_sea(at: Vector3) -> Vector3:
	return Vector3(at.x, Terrain.SEA_LEVEL, at.z)

## Whether it can be seen to be coming: reared up, or rising.
func showing() -> bool:
	return state == &"Rise" or state == &"Rear" or state == &"Slap"

func light_probe_points() -> Array:
	return [global_position + Vector3(0.0, 1.0, 0.0)]

func _physics_process(delta: float) -> void:
	state_t += delta
	_afflictions(delta)
	if not is_inside_tree() or is_queued_for_deletion():
		return
	burning = maxf(0.0, burning - delta)
	var tick := "_tick_" + String(state)
	if has_method(tick):
		call(tick, delta)
	if not is_inside_tree() or is_queued_for_deletion():
		return
	if state == &"Lie" and _aboard:
		# It has hold of her, and is dragged along.
		global_position = _grip
	elif state != &"Lurk":
		var into := EscapeMap.into_hull(global_position, GIRTH)
		if into > 0.0:
			global_position.z += _hand() * minf(into, 6.0 * delta)
	_sway += delta
	_draw()

# ---- its states ----

func _place_at_aim() -> void:
	# Where it rises: ahead of the place it lands, out to one side.
	position = aim + Vector3(BASE_AHEAD, 1.2, side * BASE_SIDE)

func _tick_Lurk(delta: float) -> void:
	# Under the water ahead, keeping across from her.
	if escape != null:
		aim.z = float(escape.call("aim_lateral", self))
	_place_at_aim()
	_bubble_t -= delta
	if _bubble_t <= 0.0:
		_bubble_t = randf_range(0.4, 0.9)
		FX.splash(get_parent(), _on_sea(impact_point()) + Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)), 0.3)
	if _boil == null and impact_point().x <= RISE_AT + BOIL_FROM:
		_boil = FX.churn(get_parent(), global_position, 0.0, BOIL, BOIL_FROM / 4.5 + RISE_TIME)
	if is_instance_valid(_boil):
		_boil.global_position = _on_sea(global_position)
	if impact_point().x <= RISE_AT:
		change_state(&"Rise")

func _enter_Rise() -> void:
	_inst.visible = true
	# On the side there's less room on, so that the way out from under it is the other way.
	if escape != null and absf(aim.z) > 1.0 and side != signf(aim.z):
		side = signf(aim.z)
		_place_at_aim()
		if is_instance_valid(_boil):
			_boil.global_position = _on_sea(global_position)
	var at := global_position
	FX.splash(get_parent(), _on_sea(at), 2.4)
	Audio.sfx("wave_crash", at, 2.0, 0.1)
	Audio.sfx("groan", at, 0.0, 0.2)

func _tick_Rise(_delta: float) -> void:
	_rise = clampf(state_t / RISE_TIME, 0.0, 1.0)
	if state_t >= RISE_TIME:
		change_state(&"Rear")

func _tick_Rear(_delta: float) -> void:
	_rise = 1.0
	var speed_now: float = float(escape.get("speed")) if escape != null else 4.5
	# Down in time to meet her fore deck as she comes level.
	if impact_point().x <= speed_now * SLAP_TIME + LANDS_AT:
		change_state(&"Slap")

func _enter_Slap() -> void:
	_slap_from = _tip
	Audio.sfx("swing", global_position + Vector3(0.0, 3.0, 0.0), 6.0, 0.1)

func _tick_Slap(_delta: float) -> void:
	if state_t >= SLAP_TIME:
		_aboard = _across()
		_grip = global_position
		# (Where the blow falls: on her, however far off she was when it was meant.)
		var p := _rests() if _aboard else impact_point()
		# Down across her, it's the sea at her side that goes up: the deck has to show.
		var wet := Vector3(p.x, 0.0, _hand() * (EscapeMap.HALF_BEAM + 0.9)) if _aboard else p
		FX.smash(get_parent(), _on_sea(wet), 0.75 if _aboard else 1.0, _on_sea(global_position))
		Audio.sfx("wave_crash", p, 6.0, 0.05)
		landed.emit(self, p)
		change_state(&"Lie")

func _tick_Lie(_delta: float) -> void:
	if state_t >= LIE_TIME:
		change_state(&"Sink")

func _enter_Sink() -> void:
	remove_from_group("enemies")
	_let_go = _tip

func _tick_Sink(_delta: float) -> void:
	_rise = 1.0 - clampf(state_t / SINK_TIME, 0.0, 1.0)
	if state_t >= SINK_TIME:
		queue_free()

func _enter_Recoil() -> void:
	remove_from_group("enemies")
	Audio.sfx("groan", global_position, 4.0, 0.2)
	FX.splash(get_parent(), _on_sea(global_position), 1.8)

func _tick_Recoil(_delta: float) -> void:
	_rise = 1.0 - clampf(state_t / 0.9, 0.0, 1.0)
	if state_t >= 0.9:
		queue_free()

## Driven back under before it comes down: no blow.
func _die() -> void:
	if state == &"Recoil":
		return
	Events.enemy_killed.emit(self)
	Events.message.emit("It goes back under!")
	change_state(&"Recoil")

# ---- how it looks ----

# Which side of her its root is on.
func _hand() -> float:
	return signf(global_position.z) if absf(global_position.z) > 0.2 else side

# Whether it comes down across her: she's in under the blow, or between it and its root.
func _across() -> bool:
	var p := impact_point()
	return EscapeMap.hull_gap(p) < radius or (EscapeMap.hull_gap(Vector3(p.x, 0.0, 0.0)) <= 0.0 and signf(p.z) != _hand())

# Where the end of it comes to rest (in the scene's frame, hers): on her fore deck, over the
# near rail and short of the stay; or on the water, and then clear of her.
func _rests() -> Vector3:
	var p := impact_point()
	if _aboard if state == &"Lie" or state == &"Sink" else _across():
		return Vector3(clampf(p.x, LANDS_AT - 0.3, LANDS_AT + 0.6), EscapeMap.DECK_Y + 0.18, _hand() * 0.5)
	var into := EscapeMap.into_hull(p, 0.7)
	return Vector3(p.x, Terrain.SEA_LEVEL - 0.1, p.z + signf(p.z) * into)

func _draw() -> void:
	var lurking := state == &"Lurk"
	var danger := state == &"Rear" or state == &"Rise"
	# The swirl: faint while it lurks, bright and reddening while it hangs over her.
	var sp := impact_point()
	_swirl.global_position = Vector3(sp.x, Terrain.SEA_LEVEL + 0.62, sp.z)
	var pulse := 0.5 + 0.5 * sin(_sway * (5.0 if danger else 2.5))
	var show_swirl := lurking or danger or state == &"Slap"
	_swirl.visible = show_swirl
	if show_swirl:
		_swirl_mat.set_shader_parameter("much", (0.50 + 0.15 * pulse) if lurking else (0.86 + 0.14 * pulse))
		_swirl_mat.set_shader_parameter("danger", 0.0 if lurking else 0.72 + 0.28 * pulse)
		_swirl_mat.set_shader_parameter("turned", _sway * 1.4)
		var r := radius * (0.85 + 0.1 * pulse) if not lurking else radius * 0.7
		_swirl.scale = Vector3(r, 1.0, r)
	Look.shine(_glow, 0.0 if lurking else 2.2 * _rise)
	if lurking:
		return
	# The arm: up out of the water at its root, rearing, and its end curled over like a
	# hook above the place it means to come down (it reads as rearing from above).
	var root := Vector3(0.0, -2.4, 0.0)
	var target := to_local(Vector3(sp.x, Terrain.SEA_LEVEL - 0.1, sp.z))
	var flat := Vector3(target.x, 0.0, target.z)
	# How it lies when it's down: along the water, or up over her rail and down on her deck.
	var rest := to_local(_rests())
	var over := rest.y > 0.0
	var rb := root.lerp(rest, 0.3) + Vector3(0.0, 2.2, 0.0)
	var rc := rest * 0.6 + Vector3(0.0, 1.0, 0.0)
	if over:
		var rail := to_local(Vector3(0.0, EscapeMap.rail_y(rest.x + global_position.x), 0.0)).y
		rb = root.lerp(rest, 0.12) + Vector3(0.0, 4.6, 0.0)
		rc = Vector3(rest.x * 0.6, rail + 2.3, rest.z * 0.6)
	var h := HEIGHT * _rise
	var sway := Vector3(sin(_sway * 1.7) * 0.5, sin(_sway * 2.3) * 0.3, cos(_sway * 1.3) * 0.4)
	var b := root + Vector3(0.0, h * 0.95, 0.0) - flat * 0.1
	var c := Vector3(0.0, h * 1.15 - 1.2, 0.0) + flat * 0.55 + sway
	var d := Vector3(0.0, h * 0.62 - 1.2, 0.0) + flat * 0.8 + sway * 1.4
	match state:
		&"Slap":
			var k := clampf(state_t / SLAP_TIME, 0.0, 1.0)
			k = k * k
			d = _slap_from.lerp(rest, k)
			c = c.lerp(rc + Vector3(0.0, 1.0, 0.0), k)
			b = b.lerp(rb + Vector3(0.0, 0.8, 0.0), k)
		&"Lie":
			# (It lands with a bounce in it.)
			var give := exp(-state_t * 9.0) * cos(state_t * 22.0)
			d = rest
			c = rc + Vector3(0.0, give, 0.0)
			b = rb + Vector3(0.0, 0.8 * give, 0.0)
		&"Sink":
			var k := 1.0 - _rise
			var sink := Vector3(0.0, -2.5 * k, 0.0)
			d = rest + sink
			c = rc + sink
			b = rb + sink
			if _aboard:
				# Off her again: its end drawn up and out over the rail, and then it all goes under
				# beside her as she leaves it.
				var off := smoothstep(0.0, 0.55, k)
				var clear := Vector3(-0.6, -1.4, _hand() * 1.6)
				sink = Vector3(0.0, -3.6 * smoothstep(0.42, 1.0, k), 0.0)
				d = _let_go.lerp(clear, off) + Vector3(0.0, sin(off * PI) * 2.6, 0.0) + sink
				c = rc.lerp(Vector3(0.0, 3.0, _hand() * 1.0), off) + sink
				b = rb.lerp(Vector3(0.0, 2.6, 0.0), off) + sink
	_tip = d
	_bend(root, b, c, d)

# How high the sea stands at a place in its own frame (world y).
func _water_at(p: Vector3) -> float:
	var at := to_global(p)
	return Terrain.SEA_LEVEL + (float(escape.call("sea_height", at.x, at.z)) if escape != null else 0.0)

func _bez(a: Vector3, b: Vector3, c: Vector3, d: Vector3, t: float) -> Vector3:
	var u := 1.0 - t
	return a * (u * u * u) + b * (3.0 * u * u * t) + c * (3.0 * u * t * t) + d * (t * t * t)

func _bend(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	# Its underside faces where it means to land.
	var toward := d - a
	toward.y = 0.0
	toward = toward.normalized() if toward.length() > 0.01 else Vector3.FORWARD
	_mat.set_shader_parameter("p0", a)
	_mat.set_shader_parameter("p1", b)
	_mat.set_shader_parameter("p2", c)
	_mat.set_shader_parameter("p3", d)
	_mat.set_shader_parameter("toward", toward)
	_mat.set_shader_parameter("sway", _sway)
	_mat.set_shader_parameter("glow", _rise)
	# (The sea heaps up on it: escape_sea.gdshader's height.)
	_mat.set_shader_parameter("water", Vector3(_water_at(a) + 0.16, _water_at(_bez(a, b, c, d, 0.5)), _water_at(d)))
	_glow.position = _bez(a, b, c, d, 0.7) + Vector3(0.0, 0.5, 0.0)

static var _arm: ArrayMesh

# The arm, straight, in the shader's terms: across it in radii, along it from 0 to 1. A
# round back, a flattened belly between two folds of skin, and two rows of suckers that
# grow smaller toward the tip. UV wraps the skin's pattern round it; UV2 is a step along
# (in radii) and how much a place glows.
static func _arm_mesh() -> ArrayMesh:
	if _arm != null:
		return _arm
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	var ring := PackedVector2Array()
	for k in SIDES + 1:
		var a := TAU * float(k) / float(SIDES)
		var toward := cos(a)
		var r := 1.0 - 0.14 * pow(maxf(0.0, toward), 3.0) + 0.09 * exp(-pow((absf(wrapf(a, -PI, PI)) - 0.95) / 0.2, 2.0))
		ring.append(Vector2(sin(a), cos(a)) * r)
	for i in RINGS:
		# (Closer together toward the tip, which comes to a point.)
		var t := 1.0 - pow(1.0 - float(i) / float(RINGS - 1), 1.3)
		for k in SIDES + 1:
			var a := TAU * float(k) / float(SIDES)
			var p := ring[k]
			var close := 1.0 if i < RINGS - 1 else 0.0
			v.append(Vector3(p.x * close, t, p.y * close))
			n.append(Vector3(sin(a), 0.25, cos(a)).normalized())
			c.append(SKIN.lerp(BELLY, smoothstep(0.45, 0.85, cos(a)) * 0.85))
			uv.append(Vector2(sin(a), cos(a)))
			uv2.append(Vector2.ZERO)
	for i in RINGS - 1:
		for k in SIDES:
			var a := i * (SIDES + 1) + k
			var b := a + SIDES + 1
			idx.append_array([a, b, b + 1, a, b + 1, a + 1])
	# The suckers: a rolled rim, a dark cup, spaced by their own size.
	var t := 0.12
	var row := 0
	while t < 0.955:
		var rad := lerpf(THICK, TIP, pow(t, 0.8))
		var lean := 0.4 if row % 2 == 0 else -0.4
		var out := Vector3(sin(lean), 0.0, cos(lean))
		var over := Vector3(cos(lean), 0.0, -sin(lean))
		var size := 0.27
		var from := v.size()
		# (radius, height, colour, glow) of each circle from the skin up over the rim and in.
		var prof := [[1.05, -0.12, 0.75, 0.0], [1.1, 0.3, 1.0, 0.0], [0.86, 0.46, 1.1, 0.12], [0.6, 0.3, 0.6, 0.6], [0.0, 0.1, 0.35, 1.0]]
		var tilt := [[1.0, 0.2], [0.8, 0.6], [0.0, 1.0], [-0.7, 0.7], [0.0, 1.0]]
		for j in prof.size():
			for k in 11:
				var a := TAU * float(k) / 10.0
				var d: float = float(prof[j][0]) * size
				var flat: Vector3 = over * cos(a)
				var p: Vector3 = out * (0.86 + float(prof[j][1]) * size) + flat * d
				v.append(Vector3(p.x, t, p.z))
				var nn: Vector3 = flat * float(tilt[j][0]) + Vector3.UP * sin(a) * float(tilt[j][0]) + out * float(tilt[j][1])
				n.append(nn.normalized())
				var tone: float = prof[j][2]
				c.append(Color(minf(BELLY.r * tone, 1.0), minf(BELLY.g * tone, 1.0), minf(BELLY.b * tone, 1.0)))
				uv.append(Vector2(p.x, p.z))
				uv2.append(Vector2(sin(a) * d, float(prof[j][3])))
		for j in prof.size() - 1:
			for k in 10:
				var a := from + j * 11 + k
				var b := a + 11
				idx.append_array([a, b, b + 1, a, b + 1, a + 1])
		# On by half its width: the rows are staggered. (The arm is some 11 m long.)
		t += rad * size * 1.25 / 11.0
		row += 1
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = idx
	_arm = ArrayMesh.new()
	_arm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return _arm
