class_name Arsenal
extends Node3D
## What a keeper fights with besides the boathook, all of it from the garden shed's
## workbench (Shed): a longbow of driftwood, the old keeper's double-barrelled shotgun
## (one gun, few cartridges), the weed burner rigged as a flamer (one, burning bio from
## its tank), and petrol bombs of bio in bottles. The keeper switches between what they
## carry (Tab or the mouse wheel, 1 to 5, the pad's d-pad); the attack button works
## whichever is in hand. Rat poison from the shed goes on the trap cairns (TrapSlot).

const ORDER := ["hook", "bow", "shotgun", "flamer", "bombs"]
const NAMES := {"hook": "Boathook", "bow": "Longbow", "shotgun": "Shotgun", "flamer": "Flamer", "bombs": "Petrol bombs"}

# The longbow: hold to draw, let go to loose. A full draw hits hard and flies flat.
const DRAW_TIME := 0.8
const MIN_DRAW := 0.2
const ARROW_DMG_MIN := 12
const ARROW_DMG_MAX := 40
const DRAW_SLOW := 0.5
## How hard an arrow shoves (Player.hit_push), from a weak draw to a full one.
const ARROW_PUSH_MIN := 0.4
const ARROW_PUSH_MAX := 2.6
# The shotgun: a cone of shot from each barrel, brutal close in. Two barrels, then the
# keeper breaks it open and loads two more from the store.
const PELLETS := 9
const SPREAD_DEG := 24.0
const SHOT_RANGE := 11.0
const PELLET_DMG := 7
const PELLET_WIDTH := 0.55
const CLOSE := 3.5
const CLOSE_MULT := 1.6
const BARREL_CD := 0.3
const RELOAD_TIME := 1.6
## How hard a barrel shoves what it hits (Player.hit_push), scaled by the share of the
## pellets that found it: point-blank (within CLOSE) and from further off.
const SHOT_PUSH_CLOSE := 3.0
const SHOT_PUSH_FAR := 1.9
# The flamer: a roaring tongue of burning bio. Whatever's in it stops and burns, and
# burns on after; a tank lasts about six seconds, and refills from the store's bio.
const FLAME_RANGE := 5.5
const FLAME_HALF_DEG := 17.0
const FLAME_DPS := 34.0
const FLAME_USE := 16.0
const FLAME_AFTERBURN := 2.5
const FLAME_SLOW := 0.6
const TANK := 100.0
const REFILL_TIME := 1.5
const REFILL_COST := {"bio": 1}
# Petrol bombs: thrown where the keeper aims, a pool of fire where they smash.
const BOMB_RANGE := 12.0
const BOMB_CD := 0.8
const MUZZLE_UP := 1.25
const WOOD := Color(0.42, 0.3, 0.18)

var keeper: Player
var weapon := "hook"
## How far the bow is drawn, 0 to 1 (-1: not drawing).
var draw := -1.0
var _cd := 0.0
var _reload_t := 0.0
var _refill_t := 0.0
var _flaming := false
var _burn_acc := {}
var _models := {}
var _tank: Node3D
var _quiver: Node3D
## The arrow on the string.
var _nocked: Node3D
var _flame: GPUParticles3D
## The flamer's jet of fire (PixelFire), and how far out it reaches (0 to 1).
var _jet: MeshInstance3D
var _jet_reach := 0.0
var _flame_light: OmniLight3D
var _flame_sound: AudioStreamPlayer3D
# Whether the keeper handed this frame to the arsenal: if not (busy, knocked down, in a
# menu, gone in), the bow is let down and the flame goes out.
var _ticked := false

func _init(p_keeper: Player = null) -> void:
	keeper = p_keeper

func _ready() -> void:
	_build_models()
	refresh()

## Whether this keeper has a weapon in hand to use (the boathook always).
func available(w: String) -> bool:
	match w:
		"hook":
			return true
		"bombs":
			return _ammo("bombs") > 0
		_:
			return carries(w)

func carries(w: String) -> bool:
	return keeper != null and keeper.idx < Run.arms.size() and Run.arms[keeper.idx].has(w)

## Who has one of the shed's single weapons ("shotgun", "flamer"), or -1 if it's in the shed.
static func holder(w: String) -> int:
	for i in Run.arms.size():
		if Run.arms[i].has(w):
			return i
	return -1

## The shotgun or the flamer from a helper who has it, for a person who asked for it by
## its number. True if it changed hands.
func take_from_helper(w: String) -> bool:
	if keeper == null or keeper.ai or not (w in ["shotgun", "flamer"]):
		return false
	var h := holder(w)
	if h < 0 or h == keeper.idx:
		return false
	var other := keeper.keeper_at(h)
	if other == null or not other.ai or other.arsenal == null:
		return false
	other.arsenal.take_away(w)
	if not carries(w):
		Run.arms[keeper.idx].append(w)
	Events.message.emit("%s hands you the %s." % [Players.NAMES[h % Players.NAMES.size()], w])
	return true

func give(w: String) -> void:
	if not carries(w):
		Run.arms[keeper.idx].append(w)
	select(w)

func take_away(w: String) -> void:
	Run.arms[keeper.idx].erase(w)
	if weapon == w:
		select("hook")
	else:
		refresh()

func select(w: String) -> void:
	if not available(w):
		return
	if w != weapon:
		_stop_flame()
		draw = -1.0
		_reload_t = 0.0
		_refill_t = 0.0
		weapon = w
		Audio.sfx("creak", keeper.global_position, -12.0, 0.2)
	refresh()

## Why a weapon can't be taken up now, for a person who pressed its number.
func why_not(w: String) -> String:
	match w:
		"bow":
			return "No longbow yet: make one at the shed's workbench."
		"shotgun":
			var h := holder("shotgun")
			return "The shotgun's on the shed wall: take it from the workbench." if h < 0 else "Someone else has the shotgun."
		"flamer":
			return "No flamer yet: rig the weed burner at the shed's workbench." if not Run.flamer_rigged else "Someone else has the flamer."
		"bombs":
			return "No petrol bombs: make them at the shed's workbench."
	return ""

## The next (or previous) thing the keeper carries.
func cycle(step: int) -> void:
	var i := ORDER.find(weapon)
	for k in ORDER.size():
		i = posmod(i + step, ORDER.size())
		if available(ORDER[i]):
			select(ORDER[i])
			return

## Whether the attack button is this arsenal's to handle (anything but the boathook).
func in_hand() -> bool:
	return weapon != "hook"

## How fast the keeper can move with it: slower drawing the bow or with the flamer going.
func move_mult() -> float:
	if draw >= 0.0:
		return DRAW_SLOW
	if _flaming:
		return FLAME_SLOW
	return 1.0

func busy() -> bool:
	return draw >= 0.0 or _flaming

## Each frame the keeper is free to fight: `pressed` this frame, `held` down.
func tick(delta: float, pressed: bool, held: bool) -> void:
	_ticked = true
	if not available(weapon):
		select("hook")
		return
	_cd = maxf(0.0, _cd - delta)
	match weapon:
		"bow":
			_bow(delta, pressed, held)
			_pose_bow()
		"shotgun":
			_shotgun(delta, pressed)
		"flamer":
			_flamer(delta, held)
		"bombs":
			if pressed and _cd <= 0.0:
				_throw_bomb()

# ---- the longbow's shape ----

## The stave's length (tip to tip, before BOW_SCALE), how far its tips stand back from the
## grip when strung, and how far a full draw brings the string back.
const BOW_LENGTH := 1.5
const BOW_BEND := 0.15
const BOW_DRAW := 0.5
const BOW_SCALE := 1.15
var _bow_string: Array[MeshInstance3D] = []
var _bow_drawn := -1.0

## A point on the stave's middle line, t from -1 (lower tip) to 1 (upper tip). The grip
## is at the hand (the origin); the limbs curve back toward the keeper (+Z).
static func _bow_at(t: float) -> Vector3:
	return Vector3(0.0, t * BOW_LENGTH * 0.5, BOW_BEND * t * t)

## The stave from t0 to t1, `proud` standing out from its surface (the grip's binding):
## an oval section, deep at the grip and tapering to the tips.
static func _bow_tube(t0: float, t1: float, proud: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := maxi(2, roundi((t1 - t0) * 18.0))
	var sides := 10
	for i in segs + 1:
		var t := lerpf(t0, t1, float(i) / float(segs))
		var c := _bow_at(t)
		var along := Vector3(0.0, BOW_LENGTH * 0.5, 2.0 * BOW_BEND * t).normalized()
		var across := Vector3.RIGHT
		var deep := across.cross(along).normalized()
		var k := pow(1.0 - absf(t), 0.8)
		var w := lerpf(0.008, 0.016, k) + proud
		var d := lerpf(0.0065, 0.019, k) + proud
		for j in sides + 1:
			var a := TAU * float(j) / float(sides)
			st.set_uv(Vector2(float(j) / float(sides), t))
			st.add_vertex(c + across * cos(a) * w + deep * sin(a) * d)
	for i in segs:
		for j in sides:
			var a := i * (sides + 1) + j
			var b := a + sides + 1
			st.add_index(a)
			st.add_index(b)
			st.add_index(a + 1)
			st.add_index(a + 1)
			st.add_index(b)
			st.add_index(b + 1)
	st.generate_normals()
	return st.commit()

## The string from tip to tip, pulled back toward the keeper as far as the bow is drawn.
func _pose_bow() -> void:
	if _bow_string.size() < 2:
		return
	var k := clampf(draw, 0.0, 1.0)
	if is_equal_approx(k, _bow_drawn):
		return
	_bow_drawn = k
	var top := _bow_at(0.97)
	var bottom := _bow_at(-0.97)
	var nock := _nock_at(k)
	_line(_bow_string[0], bottom, nock)
	_line(_bow_string[1], nock, top)
	if _nocked != null:
		_nocked.position = nock + Vector3(-0.006, 0.0, 0.0)

# Where the string's middle is, in the bow's own frame, drawn this far.
static func _nock_at(k: float) -> Vector3:
	return Vector3(0.0, 0.0, BOW_BEND + 0.01 + BOW_DRAW * k)

## Where the string's middle is in the world, as it's drawn now (or drawn this far).
func string_at(k: float = -1.0) -> Vector3:
	return (_models["bow"] as Node3D).global_transform * _nock_at(clampf(draw, 0.0, 1.0) if k < 0.0 else k)

## An arrow on the string: while they draw, and while they're ready to and have one.
func nocked() -> bool:
	return weapon == "bow" and (draw >= 0.0 or (_cd <= 0.0 and _ammo("arrows") > 0))

static func _line(mi: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var d := b - a
	var y := d.normalized()
	var x := y.cross(Vector3.BACK)
	if x.length() < 0.01:
		x = Vector3.RIGHT
	x = x.normalized()
	var z := x.cross(y)
	mi.transform = Transform3D(Basis(x, y * d.length(), z), (a + b) * 0.5)

## Stop anything going on (knocked down, gone in, a job).
func cease() -> void:
	draw = -1.0
	_pose_bow()
	_stop_flame()

func _face() -> void:
	keeper._aim_face_t = Player.AIM_FACE_TIME
	keeper.facing = keeper.aim_yaw()
	keeper.rotation.y = keeper.facing

func _muzzle() -> Vector3:
	return keeper.global_position + Vector3(0.0, MUZZLE_UP, 0.0) + keeper.aim_dir() * 0.7

## The muzzle or nozzle of what's in hand, by weapon ("shotgun", "flamer"): a marker on
## its model, so flame and flash come out of the thing itself wherever the hands hold it.
var _tips := {}

## A flat shape with thickness: `outline` is its side view as (z, y) points in order, `thick`
## its width across x, with the edges of its faces softened by the shading.
static func _slab(outline: Array, thick: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := outline.size()
	var h := thick * 0.5
	for side: float in [-1.0, 1.0]:
		for i in range(1, n - 1):
			var tri := [outline[0], outline[i], outline[i + 1]]
			if side > 0.0:
				tri.reverse()
			for q: Vector2 in tri:
				st.add_vertex(Vector3(side * h, q.y, q.x))
	for i in n:
		var a: Vector2 = outline[i]
		var b: Vector2 = outline[(i + 1) % n]
		var p := [Vector3(-h, a.y, a.x), Vector3(h, a.y, a.x), Vector3(h, b.y, b.x), Vector3(-h, b.y, b.x)]
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(p[k])
	st.generate_normals()
	return st.commit()

static func _tip(model: Node3D, at: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = at
	model.add_child(n)
	return n

## Where the flash, smoke and flame are drawn from: the weapon's own tip while it shows
## (what is hit is still worked out from _muzzle()).
func _muzzle_seen() -> Vector3:
	var t: Node3D = _tips.get(weapon)
	if t != null and is_instance_valid(t) and t.is_visible_in_tree():
		# (Fired off to one side of them, it's going to be there before the body's come
		# round to it.)
		var at := t.global_position - keeper.global_position
		var out := Vector2(at.x, at.z)
		var aim := keeper.aim_dir()
		if out.length() < 0.15 or absf(out.angle_to(Vector2(aim.x, aim.z))) < 0.9:
			return t.global_position
	return _muzzle()

## Hurt a creature as this keeper's weapon of this kind (for the dawn tally), shoving it
## with `push` (Player.hit_push: 1 a boathook blow's worth; left out, an arrow's comes
## from how hard it was drawn, which its damage says, and anything else's is 1).
static func strike(e: Node, dmg: int, dir: Vector3, by: Node, kind: String, push: float = -1.0) -> void:
	if push < 0.0:
		push = arrow_push(dmg) if kind == "arrow" else 1.0
	if by != null and is_instance_valid(by) and by is Player:
		by.hit_kind = kind
		by.hit_push = push
		e.take_damage(dmg, dir, by)
		by.hit_kind = "hook"
		by.hit_push = 1.0
	else:
		e.last_hit = kind
		e.take_damage(dmg, dir, null)

## An arrow's shove from its damage: a full draw drives what it hits back, a weak one
## barely nudges it.
static func arrow_push(dmg: int) -> float:
	var power := clampf(float(dmg - ARROW_DMG_MIN) / float(ARROW_DMG_MAX - ARROW_DMG_MIN), 0.0, 1.0)
	return lerpf(ARROW_PUSH_MIN, ARROW_PUSH_MAX, power * power)

static func _live(e: Node) -> bool:
	return e is Enemy and e.hp > 0 and e.state != &"Emerge" and e.state != &"Retreat"

# ---- the longbow ----

func _bow(delta: float, pressed: bool, held: bool) -> void:
	if draw < 0.0:
		if pressed and _cd <= 0.0:
			if _ammo("arrows") <= 0:
				Events.message.emit("No arrows: whittle some at the shed (driftwood and scrap).")
				_cd = 0.5
				return
			draw = 0.0
			Audio.sfx("creak", keeper.global_position, -6.0, 0.2)
		return
	_face()
	if held:
		# Hamish draws faster (Players.PERKS).
		draw = minf(1.0, draw + delta * Players.perk(keeper.idx, "draw") / DRAW_TIME)
		return
	# Let go: loose, if it was drawn far enough to fly.
	var power := draw
	draw = -1.0
	if power < MIN_DRAW or not _use("arrows"):
		return
	_cd = 0.25
	var a := Arrow.new()
	a.shooter = keeper
	a.from = _muzzle()
	# Aimed at the body of whatever's on the ground under the aim, so a keeper up on the
	# crag can shoot down onto a beach.
	var target := keeper.flare_point() + Vector3(0.0, 0.9, 0.0)
	a.dir = (target - a.from).normalized() if target.distance_to(a.from) > 1.0 else keeper.aim_dir()
	a.damage = roundi(lerpf(ARROW_DMG_MIN, ARROW_DMG_MAX, power))
	a.speed = lerpf(18.0, Arrow.SPEED, power)
	keeper.get_parent().add_child(a)
	Audio.sfx("bow", keeper.global_position, -2.0, 0.1)
	if keeper._clips():
		keeper.rig.shot("fire")

# ---- the shotgun ----

func _shotgun(delta: float, pressed: bool) -> void:
	if _reload_t > 0.0:
		_reload_t -= delta
		if _reload_t <= 0.0:
			var n := mini(2 - Run.barrels, _ammo("shells"))
			if not Difficulty.free_ammo():
				Stock.spend({"shells": n})
			Run.barrels += n
			Audio.sfx("hammer", keeper.global_position, -8.0, 0.1)
		return
	if not pressed or _cd > 0.0:
		return
	if Run.barrels <= 0:
		if _ammo("shells") > 0:
			_reload_t = RELOAD_TIME
			Audio.sfx("creak", keeper.global_position, -4.0, 0.1)
		else:
			Audio.sfx("trap_snap", keeper.global_position, -14.0, 0.1)
			Events.message.emit("Click. No cartridges left.")
			_cd = 0.5
		return
	_face()
	if not Difficulty.free_ammo():
		Run.barrels -= 1
	_cd = BARREL_CD
	fire_shot(keeper.aim_dir())
	if Run.barrels == 0 and Stock.get_amount("shells") > 0:
		_reload_t = RELOAD_TIME + BARREL_CD

## One barrel, along this way: each pellet strikes the first creature in its line.
func fire_shot(aim: Vector3) -> void:
	var from := _muzzle()
	var hits := {}
	var near := {}
	# Hamish's gun throws an extra pellet in a tighter cone (Players.PERKS).
	var pellets := pellet_count()
	var spread := spread_deg()
	for i in pellets:
		var a := deg_to_rad(-spread * 0.5 + spread * (float(i) + randf_range(0.1, 0.9)) / float(pellets))
		var d := aim.rotated(Vector3.UP, a)
		var best: Node = null
		var best_t := SHOT_RANGE
		for e in get_tree().get_nodes_in_group("enemies"):
			if not _live(e) or absf(e.global_position.y + 1.0 - from.y) > 2.2:
				continue
			var to: Vector3 = e.global_position - from
			to.y = 0.0
			var t := to.dot(d)
			if t <= 0.0 or t >= best_t:
				continue
			if (to - d * t).length() <= PELLET_WIDTH:
				best = e
				best_t = t
		if best != null:
			var dmg := float(PELLET_DMG) * (CLOSE_MULT if best_t < CLOSE else 1.0)
			hits[best] = float(hits.get(best, 0.0)) + dmg
			if best_t < CLOSE:
				near[best] = int(near.get(best, 0)) + 1
	for e in hits:
		var dir: Vector3 = e.global_position - keeper.global_position
		dir.y = 0.0
		var share := clampf(hits[e] / (float(PELLET_DMG) * float(pellets)), 0.0, 1.0)
		var push := (SHOT_PUSH_CLOSE if int(near.get(e, 0)) > 0 else SHOT_PUSH_FAR) * clampf(share * 1.6, 0.25, 1.0)
		strike(e, roundi(hits[e]), dir.normalized(), keeper, "shot", push)
	Audio.sfx("shotgun", from, 5.0, 0.06)
	if not keeper.ai:
		Feel.shake(0.2)
	var seen := _muzzle_seen()
	FX.sparks(keeper.get_parent(), seen)
	FX.emitter(keeper.get_parent(), seen, FX._puff_mesh_ref(), Color(0.75, 0.72, 0.68, 0.45), 8, 0.9, aim, 25.0, 1.5, 3.5, -0.3, 0.4, 0.9, true, true)
	var flash := OmniLight3D.new()
	flash.light_color = Color(1.0, 0.8, 0.45)
	flash.light_energy = 8.0
	# (It lights the street. The wet stones at their feet don't throw it back: that was a hole
	# burnt white in the picture, brighter than the flash.)
	flash.light_specular = 0.03
	flash.omni_range = 9.0
	keeper.get_parent().add_child(flash)
	flash.global_position = seen
	Shades.flash(flash)
	var tw := flash.create_tween()
	tw.tween_property(flash, "light_energy", 0.0, 0.12)
	tw.tween_callback(flash.queue_free)
	# Kicked back a step, not off their feet (a shove would ragdoll them every shot).
	keeper.recoil(-aim * 1.5)
	if keeper._clips():
		keeper.rig.shot("fire")

## Pellets in a barrel, and the cone they spread over, for the keeper holding the gun.
func pellet_count() -> int:
	return PELLETS + int(Players.perk(keeper.idx, "pellets")) if keeper != null else PELLETS

func spread_deg() -> float:
	return SPREAD_DEG * Players.perk(keeper.idx, "spread") if keeper != null else SPREAD_DEG

# ---- the flamer ----

func _flamer(delta: float, held: bool) -> void:
	if _refill_t > 0.0:
		_refill_t -= delta
		if _refill_t <= 0.0:
			Run.flamer_fuel = TANK
			Audio.sfx("refuel", keeper.global_position, -4.0, 0.1)
		return
	if not held:
		_stop_flame()
		return
	if Run.flamer_fuel <= 0.0:
		_stop_flame()
		if Difficulty.free_ammo() or Stock.spend(REFILL_COST):
			_refill_t = REFILL_TIME
			Events.message.emit("%s pours a bio into the flamer's tank." % keeper.keeper_name())
		elif _cd <= 0.0:
			Events.message.emit("The flamer's tank is dry, and no bio in the store.")
			_cd = 1.0
		return
	_face()
	if not _flaming:
		_flaming = true
		_flame.emitting = true
		_flame_light.visible = true
		_flame_sound.play()
		Audio.sfx("ignite", keeper.global_position, -2.0, 0.1)
	if not Difficulty.free_ammo():
		Run.flamer_fuel = maxf(0.0, Run.flamer_fuel - FLAME_USE * delta)
	_flame_light.light_energy = 3.5 + randf_range(-0.8, 0.8)
	flame_tick(delta, keeper.aim_dir())

## The stream's work for one frame, along this way.
func flame_tick(delta: float, aim: Vector3) -> void:
	var from := _muzzle()
	var half := deg_to_rad(FLAME_HALF_DEG)
	for e in get_tree().get_nodes_in_group("enemies"):
		if not _live(e) or absf(e.global_position.y + 1.0 - from.y) > 2.2:
			continue
		var to: Vector3 = e.global_position - from
		to.y = 0.0
		var d := to.length()
		if d > FLAME_RANGE or (d > 0.6 and aim.angle_to(to / d) > half):
			continue
		e.burn_tick(delta)
		e.set_alight(FLAME_AFTERBURN)
		var acc: float = float(_burn_acc.get(e, 0.0)) + FLAME_DPS * delta
		if acc >= 1.0:
			var n := int(acc)
			acc -= float(n)
			strike(e, n, Vector3.ZERO, null, "flame")
		_burn_acc[e] = acc
	for k in _burn_acc.keys():
		if not is_instance_valid(k):
			_burn_acc.erase(k)

## A puppet's flamer, going or not as the host has it.
func show_flame(on: bool) -> void:
	if on == _flaming:
		return
	if on:
		_flaming = true
		_flame.emitting = true
		_flame_light.visible = true
		_flame_sound.play()
	else:
		_stop_flame()

func _stop_flame() -> void:
	if not _flaming:
		return
	_flaming = false
	if _flame != null:
		_flame.emitting = false
	if _flame_light != null:
		_flame_light.visible = false
	if _flame_sound != null:
		_flame_sound.stop()

func _physics_process(delta: float) -> void:
	if not _ticked and not keeper.puppet:
		cease()
	_ticked = false
	if weapon == "bow" and _nocked != null:
		_nocked.visible = nocked() and (draw >= 0.0 or keeper._carry == null or keeper._carry.up > 0.5)
		if keeper.puppet:
			_pose_bow()
	# The stream comes from the wand's nozzle and goes where the keeper aims.
	if _flame != null and keeper != null:
		_flame.global_position = _muzzle_seen()
		var pm := _flame.process_material as ParticleProcessMaterial
		pm.direction = _jet_dir()
		_flame_light.global_position = _muzzle() + keeper.aim_dir() * 2.0
	_tend_jet(delta)

# The way the stream goes: where the keeper aims, dipping or lifting to reach about chest
# height over the ground where it ends, so it hits what's down a slope.
func _jet_dir() -> Vector3:
	var from := _muzzle()
	var flat := keeper.aim_dir()
	flat.y = 0.0
	flat = flat.normalized() if flat.length() > 0.01 else Vector3.FORWARD
	var end := from + flat * FLAME_RANGE
	var ground := maxf(Terrain.height_at(end.x, end.z), Terrain.SEA_LEVEL)
	var drop := clampf((ground + 1.0 - from.y) / FLAME_RANGE, -0.35, 0.12)
	return (flat + Vector3(0.0, drop, 0.0)).normalized()

# The jet shoots out when lit, roars and flickers in length while it's held, and dies
# back when it's let go.
func _tend_jet(delta: float) -> void:
	if _jet == null or keeper == null:
		return
	_jet_reach = move_toward(_jet_reach, 1.0 if _flaming else 0.0, delta * (7.0 if _flaming else 5.0))
	_jet.visible = _jet_reach > 0.01
	if not _jet.visible:
		return
	var roar := 1.0 + sin(Time.get_ticks_msec() * 0.031) * 0.05 + randf_range(-0.04, 0.04)
	var length := FLAME_RANGE * 1.05 * _jet_reach * roar
	var dir := _jet_dir()
	PixelFire.aim_jet(_jet, _muzzle_seen() - dir.normalized() * 0.03, dir, length, 1.9 * maxf(_jet_reach, 0.3))
	(_jet.material_override as ShaderMaterial).set_shader_parameter("reach", 1.0)

# ---- petrol bombs ----

func _throw_bomb() -> void:
	if not _use("bombs"):
		return
	_cd = BOMB_CD
	var to := _bomb_point()
	var d := to - keeper.global_position
	d.y = 0.0
	if d.length() > BOMB_RANGE:
		to = keeper.global_position + d.normalized() * BOMB_RANGE
		to.y = maxf(Terrain.height_at(to.x, to.z), Terrain.SEA_LEVEL)
	if d.length() > 0.05:
		keeper._aim = d.normalized()
	_face()
	var b := PetrolBomb.new()
	b.thrower = keeper
	b.from = keeper.global_position + Vector3(0.0, 1.6, 0.0) + keeper.aim_dir() * 0.3
	b.to = to
	keeper.get_parent().add_child(b)
	Audio.sfx("swing", keeper.global_position, -2.0, 0.1)
	if keeper._clips() and keeper.rig.has_clip("throw"):
		keeper.rig.shot("throw")
	if _ammo("bombs") <= 0:
		select("hook")

## Where a bomb should land: under the mouse; on a pad (no cursor), at the nearest
## creature within 25° of the aim and in range, or ahead along the aim.
func _bomb_point() -> Vector3:
	if keeper.remote:
		# A keeper on another machine: its mouse's point, sent over.
		return keeper.flare_point()
	if keeper.camera != null and keeper.idx == 0 and (Players.devices.size() <= keeper.idx or Players.devices[keeper.idx] == Players.KEYBOARD_MOUSE):
		return keeper.flare_point()
	var best: Node3D = null
	var best_d := BOMB_RANGE
	for e in get_tree().get_nodes_in_group("enemies"):
		if not _live(e) or KrakenPart.put_by(e):
			continue
		var to: Vector3 = e.global_position - keeper.global_position
		to.y = 0.0
		var d := to.length()
		if d < best_d and d > 1.5 and rad_to_deg(keeper.aim_dir().angle_to(to / d)) < 25.0:
			best = e
			best_d = d
	return best.global_position if best != null else keeper.flare_point()

# ---- what's in hand ----

## Show what's in hand (and the flamer's tank on the back while it's carried).
func refresh() -> void:
	if keeper == null or _models.is_empty():
		return
	# Hands busy with a tool, or with the oars (or sitting in the boat): nothing in hand.
	var working: bool = keeper._job_tool != "" or keeper.riding != null or keeper._ride_layers
	# Indoors the weapons are put by (no boathook through the shed's wall), and at a rod.
	var stowed: bool = working or keeper.indoors or keeper.angling != null
	for w in _models:
		_models[w].visible = w == weapon and not stowed
	keeper._hook_holder.visible = weapon == "hook" and keeper.has_hook and not stowed
	_tank.visible = carries("flamer") and not keeper.indoors
	if _quiver != null:
		_quiver.visible = carries("bow") and not _tank.visible

## What's in store of this ammunition: on a calm sea, never short.
func _ammo(kind: String) -> int:
	return 999 if Difficulty.free_ammo() else Stock.get_amount(kind)

func _use(kind: String) -> bool:
	return Difficulty.free_ammo() or Stock.spend({kind: 1})

func hud_text() -> String:
	if Difficulty.free_ammo() and weapon != "hook":
		return "%s · ∞" % NAMES[weapon]
	match weapon:
		"bow":
			if draw >= 0.0:
				return "Longbow drawn %d%% · %d arrows" % [roundi(draw * 100.0), Stock.get_amount("arrows")]
			return "Longbow · %d arrows" % Stock.get_amount("arrows")
		"shotgun":
			if _reload_t > 0.0:
				return "Shotgun: reloading · %d cartridges" % Stock.get_amount("shells")
			return "Shotgun %s · %d cartridges" % ["●".repeat(Run.barrels) + "○".repeat(2 - Run.barrels), Stock.get_amount("shells")]
		"flamer":
			if _refill_t > 0.0:
				return "Flamer: filling"
			return "Flamer %d%% · bio %d" % [roundi(Run.flamer_fuel), Stock.get_amount("bio")]
		"bombs":
			return "Petrol bombs %d" % Stock.get_amount("bombs")
	return "Boathook"

func _build_models() -> void:
	var pivot: Node3D = keeper._hook_pivot
	var wood := Look.wood(WOOD, 0.6)
	# A longbow: one driftwood stave, thick at the grip and tapering to horn tips, bent in
	# a shallow arc, with a leather-bound grip in the hand and a kelp-cord string that
	# comes back to the keeper as they draw (_pose_bow).
	var bow := Node3D.new()
	bow.scale = Vector3.ONE * BOW_SCALE
	pivot.add_child(bow)
	var stave := MeshInstance3D.new()
	stave.mesh = _bow_tube(-1.0, 1.0, 0.0)
	stave.material_override = wood
	bow.add_child(stave)
	var grip := MeshInstance3D.new()
	grip.mesh = _bow_tube(-0.09, 0.09, 0.006)
	grip.material_override = Look.flat_mat(Color(0.2, 0.12, 0.07), 0.85)
	bow.add_child(grip)
	var horn := Look.flat_mat(Color(0.82, 0.76, 0.6), 0.5)
	for t: float in [-1.0, 1.0]:
		var tip := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.bottom_radius = 0.011
		cone.top_radius = 0.004
		cone.height = 0.06
		cone.radial_segments = 8
		tip.mesh = cone
		tip.material_override = horn
		tip.position = _bow_at(t * 0.985)
		tip.rotation.x = 0.0 if t > 0.0 else PI
		bow.add_child(tip)
	var cord := Look.flat_mat(Color(0.55, 0.5, 0.36), 0.9)
	for i in 2:
		var half := MeshInstance3D.new()
		var line := CylinderMesh.new()
		line.top_radius = 0.0035
		line.bottom_radius = 0.0035
		line.height = 1.0
		line.radial_segments = 5
		half.mesh = line
		half.material_override = cord
		bow.add_child(half)
		_bow_string.append(half)
	_models["bow"] = bow
	_pose_bow()
	# An arrow for the string, shown while they draw and while they're ready to.
	_nocked = Held.tool("arrow", 1.08 / BOW_SCALE)
	if _nocked != null:
		bow.add_child(_nocked)
		_nocked.visible = false
	# The shotgun and the flamer's lance are the fast game's models (art/props/guns, built
	# by art/source/props/build_guns.py), as big against the keeper as they are there.
	for kind: String in ["shotgun", "flamer"]:
		var held := HordeArms.model(kind)
		held.scale = Vector3.ONE * Carry.GUN_SIZE
		pivot.add_child(held)
		_tips[kind] = held.get_node("Tip")
		_models[kind] = held
	# A petrol bomb: a bottle of bio with a rag in the neck, lit.
	var bottle := Held.tool("petrolbomb")
	if bottle == null:
		bottle = Node3D.new()
		Geo.cyl(bottle, 0.045, 0.2, Color(0.3, 0.55, 0.3), Vector3.ZERO)
	bottle.scale = Vector3.ONE * Carry.BOTTLE_SIZE
	pivot.add_child(bottle)
	Look.glint(bottle, Vector3(0.0, 0.18, 0.0), Color(1.0, 0.55, 0.2), 0.12)
	_models["bombs"] = bottle
	# On their back: the weed burner's gas bottle and its hose, or the quiver.
	if keeper.rig != null:
		_tank = GasPack.wear(keeper.rig, _models["flamer"], keeper)
		_quiver = Held.wear(keeper.rig, "quiver", "quiver")
	else:
		_tank = Node3D.new()
		keeper._pose.add_child(_tank)
	# The flame: a roaring jet of pixel fire with billows rolling off it, its light,
	# its roar.
	_jet = PixelFire.jet(self)
	_flame = PixelFire.billows(self)
	_flame_light = OmniLight3D.new()
	_flame_light.light_color = Color(1.0, 0.55, 0.2)
	_flame_light.omni_range = 7.0
	_flame_light.visible = false
	Shades.may(_flame_light, 1.5, 0.3)
	add_child(_flame_light)
	_flame_sound = AudioStreamPlayer3D.new()
	_flame_sound.stream = Audio.stream("flamer")
	_flame_sound.bus = "SFX"
	_flame_sound.volume_db = -2.0
	_flame_sound.unit_size = 8.0
	add_child(_flame_sound)
