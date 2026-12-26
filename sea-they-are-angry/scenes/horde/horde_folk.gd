class_name HordeFolk
extends Node3D
## The seven of Kirkhaven in the fast game: who the fight is for.
##
## Between waves they are out in the streets, and each does the crew a good turn while
## they live (DEEDS). At the horn they run for the kirk. The horde wants them: whatever
## gets hold of one throws them over its shoulder and makes for the sea with them,
## slower than it came. Kill it, kick it or knock it off its feet and they drop, and run
## again. In the water they are gone for good. The kirk keeps them safe for as long as
## its doors stand; with the doors down they are dragged out one at a time.
##
## Every one of them lost before the last night, and the run is over. On the last night
## the town falls: when the last is gone the keepers run for the boat (HordeGame).

signal grabbed(i: int)
signal dropped(i: int)
signal drowned(i: int)

const OUT := 0
const RUNNING := 1
const INSIDE := 2
const CARRIED := 3
const LOST := 4

## Slower than the Drowned at a run: left alone with one behind them, they're caught.
const RUN := 3.5
const STROLL := 4.2
## How far apart they keep (m), from each other and from a keeper going by.
const ELBOWS := 0.8
## Let go, they can't be seized again for this long.
const GRACE := 2.0
const GRAB := 1.35
## The ones with arms to carry with.
const TAKERS := ["drowned", "smotherer", "crab"]
## What each does for the crew in the slack water, while they live.
const DEEDS := {
	"baird": "bars the doors", "rennie": "+4 scrap", "coull": "tends the light", "duthie": "hot soup: +25",
	"buchan": "dressings: +25", "geddes": "a petrol bomb each", "main": "mends the works",
}

class Folk extends RefCounted:
	var id := ""
	var title := ""
	var state := OUT
	var pos := Vector3.ZERO
	var yaw := 0.0
	var spot := Vector3.ZERO
	var by := -1
	var grace := 0.0
	var did := true
	var out_t := 0.0
	## Seconds more they dawdle after the horn.
	var dawdle := 0.0
	var say_t := 0.0
	var cry_t := 0.0
	var moving := 0.0
	var seen := Vector3.ZERO
	var rig: CharacterRig
	var tag: Label3D
	## The keeper they've been told to stay with (Fighter.slot), or -1.
	var lead := -1
	var way: Array = []
	var way_t := 0.0
	## Whoever they're talking to (HordeTalk), while they are.
	var facing: Node3D

var game: Node
var field: HordeField
var swarm: Swarm
var all: Array[Folk] = []
## How fast they all go, times RUN and STROLL (in the tide nobody goes as fast).
var pace := 1.0
var _t := 0.0

func _ready() -> void:
	name = "HordeFolk"
	for w: Dictionary in Villagers.ROSTER:
		var v := Folk.new()
		v.id = String(w["id"])
		v.title = String(w["name"])
		var h: Vector2 = w["home"]
		# To begin with they're at their own doors, but nobody's at the far ends of the town.
		v.pos = _spot(Vector2(h.x * 0.72, h.y))
		v.seen = v.pos
		v.spot = v.pos
		v.yaw = randf() * TAU
		v.rig = Outfits.person(v.id)
		if v.rig != null:
			add_child(v.rig)
			Outfits.dress(v.rig, v.id)
			v.rig.empty = true
		v.tag = Label3D.new()
		v.tag.font_size = 34
		v.tag.fixed_size = true
		v.tag.pixel_size = 0.00046
		v.tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		v.tag.no_depth_test = true
		v.tag.outline_modulate = Color(0.0, 0.0, 0.0, 0.8)
		if Fonts.title() != null:
			v.tag.font = Fonts.title()
		add_child(v.tag)
		all.append(v)

func _spot(p: Vector2) -> Vector3:
	var c := HordeField.centre(field.nearest_open(p).x, field.nearest_open(p).y)
	return Vector3(c.x, field.height(c.x, c.y), c.y)

# ---- counting ----

func living() -> int:
	return all.size() - count(LOST)

func count(state: int) -> int:
	var n := 0
	for v in all:
		if v.state == state:
			n += 1
	return n

func lost_ids() -> Array:
	var out: Array = []
	for v in all:
		if v.state == LOST:
			out.append(v.id)
	return out

## Where the ones who can be seized are.
func out_points() -> Array:
	var out: Array = []
	for v in all:
		if v.state <= RUNNING:
			out.append(v.pos)
	return out

## The nearest who can be seized (its number, or -1).
func nearest_out(at: Vector3, reach: float) -> int:
	var best := -1
	var best_d := reach
	for i in all.size():
		var v := all[i]
		if v.state > RUNNING or v.grace > 0.0:
			continue
		var d := Geo.flat_dist(v.pos, at)
		if d < best_d:
			best_d = d
			best = i
	return best

## Which of them this one's carrying off (-1: nobody).
func carried_by(id: int) -> int:
	for i in all.size():
		if all[i].state == CARRIED and all[i].by == id:
			return i
	return -1

## Whether the horde may take one more just now (`most`: how many at once).
func may_take() -> bool:
	return count(CARRIED) < game.most_carried()

# ---- what happens to them ----

## The horn: to the kirk. Most run at once; `late` of them don't (a door to lock, a cat
## to find), and those are the ones the keepers have to stand over.
func call_in(late: int = 0) -> void:
	var out: Array = []
	for v in all:
		v.dawdle = 0.0
		if v.state == OUT:
			out.append(v)
	out.shuffle()
	# Those told to stay by a keeper have their coats on: they're never the late ones.
	out.sort_custom(func(a, b) -> bool: return a.lead < 0 and b.lead >= 0)
	for i in out.size():
		var v: Folk = out[i]
		v.state = RUNNING
		if i < late and v.lead < 0:
			v.dawdle = randf_range(6.0, 13.0)

## Told something by a keeper (HordeTalk): to the kirk now, with them, or to wait there.
func order(i: int, what: String, slot: int) -> void:
	if i < 0 or i >= all.size() or all[i].state != OUT:
		return
	var v := all[i]
	v.lead = slot if what == "follow" else -1
	v.way = []
	match what:
		"stay":
			v.spot = v.pos
		"kirk":
			# Their good turn first, wherever they've got to.
			if not v.did:
				v.did = true
				v.say_t = 3.5
				game.deed(v.id)
			v.state = RUNNING
			v.dawdle = 0.0

## A shout from a keeper: whoever's dawdling within earshot runs. How many did.
func shout(at: Vector3, reach: float) -> int:
	var n := 0
	for v in all:
		if v.state == RUNNING and v.dawdle > 0.3 and Geo.flat_dist(v.pos, at) < reach:
			v.dawdle = 0.0
			n += 1
	return n

## Slack water: out they come, each to a place in the middle of the town.
func let_out() -> void:
	for i in all.size():
		var v := all[i]
		if v.state == LOST or v.state == CARRIED:
			continue
		var a := float(i) / float(all.size())
		v.spot = _spot(Vector2(lerpf(-11.0, 11.0, a), -0.4 if i % 2 == 0 else 2.6))
		if v.state == INSIDE:
			v.pos = swarm.kirk_point
			v.seen = v.pos
		v.state = OUT
		v.lead = -1
		v.did = false
		v.out_t = 0.0

func grab(i: int, m: Mob) -> void:
	var v := all[i]
	v.state = CARRIED
	v.by = m.id
	v.pos = m.pos
	m.carry = i
	_cry(v)
	grabbed.emit(i)

## Dragged out from behind broken doors.
func grab_inside(m: Mob) -> bool:
	for i in all.size():
		if all[i].state == INSIDE:
			grab(i, m)
			return true
	return false

func drop(i: int, at: Vector3) -> void:
	var v := all[i]
	if v.state != CARRIED:
		return
	v.state = RUNNING
	v.by = -1
	v.grace = GRACE
	var c := HordeField.centre(field.nearest_open(Vector2(at.x, at.z)).x, field.nearest_open(Vector2(at.x, at.z)).y)
	v.pos = at if field.is_open(at.x, at.z) else Vector3(c.x, 0.0, c.y)
	v.pos.y = field.height(v.pos.x, v.pos.z)
	dropped.emit(i)

## Into the sea with them.
func drown(i: int) -> void:
	var v := all[i]
	if v.state == LOST:
		return
	_gone(v)
	drowned.emit(i)

func _gone(v: Folk) -> void:
	v.state = LOST
	v.by = -1
	_cry(v)
	FX.splash(get_parent(), Vector3(v.pos.x, Terrain.SEA_LEVEL, v.pos.z), 1.4)

func _cry(v: Folk) -> void:
	v.cry_t = randf_range(1.8, 2.8)
	Audio.sfx("scream", v.pos + Vector3(0.0, 1.2, 0.0), 0.0, 0.12)

# ---- the frame ----

func _physics_process(delta: float) -> void:
	_t += delta
	for v in all:
		v.say_t = maxf(0.0, v.say_t - delta)
		if not swarm.puppet:
			_step(v, delta)
		_show(v, delta)

func _step(v: Folk, delta: float) -> void:
	v.grace = maxf(0.0, v.grace - delta)
	v.moving = 0.0
	if v.state == OUT and v.did:
		# Standing about: out of the way of whoever's coming through.
		var aside := _elbows(v)
		if aside.length() > 0.02:
			var p := v.pos + aside.limit_length(1.6 * delta)
			if field.is_open(p.x, p.z):
				v.pos = Vector3(p.x, field.height(p.x, p.z), p.z)
				if v.lead < 0:
					v.spot = v.pos
	match v.state:
		OUT:
			if v.facing != null and is_instance_valid(v.facing):
				if v.did:
					return
			elif v.lead >= 0 and v.did:
				_heel(v, delta)
				return
			var to := v.spot - v.pos
			to.y = 0.0
			v.out_t += delta
			# Near enough will do, if something stands in the way of the exact place.
			if to.length() > 0.6 and v.out_t > 11.0 / _stroll():
				v.spot = _by_themselves(v)
				v.out_t = 0.0
			elif to.length() > 0.6:
				var dir := to.normalized()
				# Down from the kirk by the wynds, then straight across to their place.
				if not swarm._clear(v.pos, v.spot):
					dir = field.downhill(field.to_quay, v.pos.x, v.pos.z)
				_walk(v, dir, STROLL * _stroll(), delta)
			elif not v.did:
				v.did = true
				v.say_t = 3.5
				game.deed(v.id)
		RUNNING:
			if Geo.flat_dist(v.pos, swarm.kirk_point) < 1.6:
				v.state = INSIDE
				return
			# Something close by sends anyone running.
			if v.dawdle > 0.0:
				v.dawdle -= delta
				# (After a moment rooted to the spot.)
				if v.dawdle > 0.7 and swarm.nearest(v.pos, 3.5) != null:
					v.dawdle = 0.7
				return
			v.dawdle = 0.0
			_walk(v, field.downhill(field.to_kirk, v.pos.x, v.pos.z), RUN * pace, delta)
		CARRIED:
			var m: Mob = swarm._by_id.get(v.by)
			if m == null or m.carry < 0:
				drop(all.find(v), v.pos)
				return
			v.pos = m.pos
			v.yaw = m.yaw

# (Out into the slack water they go with a will, whatever the pace of the rest.)
func _stroll() -> float:
	return lerpf(pace, 1.0, 0.6)

# The nearest place to where this one's got to with nobody else's in it.
func _by_themselves(v: Folk) -> Vector3:
	for r in 6:
		for k in maxi(1, r * 6):
			var a := float(k) / float(maxi(1, r * 6)) * TAU
			var p := v.pos + Vector3(cos(a), 0.0, sin(a)) * float(r) * 0.6
			if not field.is_open(p.x, p.z):
				continue
			var free := true
			for o in all:
				if o != v and o.state <= RUNNING and minf(Geo.flat_dist(o.spot, p), Geo.flat_dist(o.pos, p)) < 1.0:
					free = false
			if free:
				return Vector3(p.x, field.height(p.x, p.z), p.z)
	return v.pos

# How far to step, and which way, to keep off the others' toes and out of a keeper's road.
func _elbows(v: Folk) -> Vector3:
	var out := Vector3.ZERO
	for o in all:
		if o != v and o.state <= RUNNING:
			out += _off(v, o.pos)
	for f in game.fighters:
		if not f.down:
			out += _off(v, f.global_position)
	return out

func _off(v: Folk, from: Vector3) -> Vector3:
	var x := v.pos.x - from.x
	var z := v.pos.z - from.z
	var d2 := x * x + z * z
	if d2 >= ELBOWS * ELBOWS:
		return Vector3.ZERO
	var d := sqrt(d2)
	if d < 0.03:
		var a := float(all.find(v)) * 2.4
		return Vector3(cos(a), 0.0, sin(a)) * ELBOWS
	return Vector3(x / d, 0.0, z / d) * (ELBOWS - d)

# At a keeper's heel.
func _heel(v: Folk, delta: float) -> void:
	var f: Fighter = game.fighters[v.lead] if v.lead < game.fighters.size() else null
	if f == null or f.down:
		v.lead = -1
		v.spot = v.pos
		return
	var gap := Geo.flat_dist(v.pos, f.global_position)
	if gap < 2.0:
		return
	v.way_t -= delta
	if v.way_t <= 0.0:
		v.way_t = 0.4
		v.way = HarbourMap.path(v.pos, f.global_position, false) if gap > 4.0 else []
		v.way.append(f.global_position)
	while v.way.size() > 1 and Geo.flat_dist(v.pos, v.way[0]) < 0.8:
		v.way.pop_front()
	var to: Vector3 = v.way[0] - v.pos
	to.y = 0.0
	if to.length() > 0.05:
		_walk(v, to.normalized(), 5.4 if gap > 5.0 else 3.4, delta)

func _walk(v: Folk, dir: Vector3, speed: float, delta: float) -> void:
	if dir == Vector3.ZERO:
		return
	var p := v.pos + (dir + _elbows(v) * 1.8).normalized() * speed * delta
	if not field.is_open(p.x, p.z):
		# Along whatever's in the way; and square on to it, by the grid's own way round.
		if absf(dir.x) > 0.2 and field.is_open(p.x, v.pos.z):
			p.z = v.pos.z
		elif absf(dir.z) > 0.2 and field.is_open(v.pos.x, p.z):
			p.x = v.pos.x
		else:
			var c := HordeField.cell_of(v.pos.x, v.pos.z)
			var mid := HordeField.centre(c.x, c.y)
			p = v.pos.move_toward(Vector3(mid.x, v.pos.y, mid.y), speed * delta)
	v.pos = Vector3(p.x, field.height(p.x, p.z), p.z)
	v.yaw = lerp_angle(v.yaw, atan2(-dir.x, -dir.z), 1.0 - exp(-delta * 10.0))
	v.moving = speed

func _show(v: Folk, delta: float) -> void:
	var on := v.state != INSIDE and v.state != LOST
	v.tag.visible = on and not game.over()
	if v.rig == null:
		return
	v.rig.visible = on
	if not on:
		return
	if v.state == CARRIED:
		_show_carried(v, delta)
		return
	if v.facing != null:
		if is_instance_valid(v.facing) and v.state == OUT:
			var at := v.facing.global_position - v.pos
			v.yaw = lerp_angle(v.yaw, atan2(-at.x, -at.z), 1.0 - exp(-delta * 7.0))
			v.rig.look_at_point(v.facing.global_position + Vector3(0.0, 1.55, 0.0), 1.0)
	v.seen = v.seen.lerp(v.pos, 1.0 - exp(-delta * 16.0)) if v.seen.distance_to(v.pos) < 4.0 else v.pos
	v.rig.global_transform = Transform3D(Basis(Vector3.UP, v.yaw), v.seen)
	v.rig.locomote(v.moving)
	for b in ["thigh.L", "thigh.R", "shin.L", "shin.R", "spine", "upper_arm.L", "upper_arm.R", "forearm.L", "forearm.R", "head"]:
		v.rig.layer(b, Vector3.ZERO)
	if v.facing != null and v.state == OUT and v.moving <= 0.0:
		Villager.hands(v.rig, _t, 0.8)
	if v.state == RUNNING and v.moving > 0.0:
		# Arms up and running for their lives.
		v.rig.layer("upper_arm.L", Vector3(-0.5, 0.0, 0.35))
		v.rig.layer("upper_arm.R", Vector3(-0.5, 0.0, -0.35))
	v.tag.position = v.seen + Vector3(0.0, 2.0, 0.0)
	v.tag.text = "%s: %s" % [v.title, DEEDS.get(v.id, "")] if v.say_t > 0.0 else v.title
	if v.facing == null and v.say_t <= 0.0:
		for i in game.seats.size():
			if game.talk != null and game.talk.near(game.seats[i]) >= 0 and all[game.talk.near(game.seats[i])] == v:
				v.tag.text = "%s  %s" % [v.title, "(d-pad up)" if HordeInput.on_pad(i) else "[T]"]
	v.tag.modulate = Color(0.6, 1.0, 0.75) if v.say_t > 0.0 else Outfits.label_colour(v.id)

## How far up a body it's folded over the shoulder (metres from its heels).
const WAIST := 1.07

# Over its right shoulder: folded at the waist, head down its back, kicking and beating on it.
func _show_carried(v: Folk, delta: float) -> void:
	var m: Mob = swarm._by_id.get(v.by)
	if m != null:
		v.pos = m.pos
		v.yaw = m.yaw
	v.seen = v.pos
	var fwd := Vector3(-sin(v.yaw), 0.0, -cos(v.yaw))
	var side := Vector3(-fwd.z, 0.0, fwd.x)
	var k := sin(_t * 13.0 + float(v.by))
	# Their own up runs back over the shoulder and down behind it, and they face its back.
	# (A crab holds them flatter, across its shell.)
	var flat := m != null and m.kind == "crab"
	var up := (-fwd * 0.96 + Vector3.UP * 0.1 if flat else -fwd * 0.60 + Vector3.DOWN * (0.76 + 0.05 * k)).normalized()
	var face := (Vector3.DOWN - up * Vector3.DOWN.dot(up)).normalized()
	var basis := Basis(up.cross(-face).normalized(), up, -face)
	var over := v.pos + Vector3(0.0, 1.25, 0.0) + side * 0.18 - fwd * 0.16
	if not flat:
		over = (swarm.shoulder(m) if m != null else v.pos + Vector3(0.0, 1.4, 0.0) + side * 0.2) + side * 0.10 + Vector3(0.0, 0.14, 0.0)
	v.rig.global_transform = Transform3D(basis, over - up * (0.98 if flat else WAIST))
	v.rig.locomote(0.0)
	# (Hips and shoulders bend forward the minus way, knees back the plus.)
	var hip := -1.0 if flat else -2.05
	# (Held round the knees, it's their shins that kick.)
	var kick := 0.38 if flat else 0.10
	v.rig.layer("thigh.L", Vector3(hip + k * kick, 0.0, -0.08 if flat else 0.04))
	v.rig.layer("thigh.R", Vector3(hip - k * kick, 0.0, 0.08 if flat else -0.04))
	v.rig.layer("shin.L", Vector3(0.62 - k * 0.50, 0.0, 0.0))
	v.rig.layer("shin.R", Vector3(0.62 + k * 0.50, 0.0, 0.0))
	v.rig.layer("spine", Vector3(0.35, 0.0, 0.0))
	v.rig.layer("upper_arm.L", Vector3(-1.9 + k * 0.55, 0.0, 0.35))
	v.rig.layer("upper_arm.R", Vector3(-1.9 - k * 0.55, 0.0, -0.35))
	v.rig.layer("head", Vector3(-0.35, 0.3 * sin(_t * 5.0), 0.0))
	v.tag.position = v.pos + Vector3(0.0, 2.5, 0.0)
	v.tag.text = v.title + "!"
	v.tag.modulate = Color(1.0, 0.35, 0.25) if fmod(_t, 0.4) < 0.25 else Color(1.0, 0.85, 0.6)
	v.cry_t -= delta
	if v.cry_t <= 0.0:
		_cry(v)

# ---- the LAN ----

func snap() -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(all.size() * 8)
	var o := 0
	for v in all:
		out.encode_u8(o, v.state | (0x10 if v.moving > 0.0 else 0) | (0x20 if v.say_t > 0.0 else 0) | (0x40 if v.lead >= 0 else 0))
		out.encode_s16(o + 1, clampi(roundi(v.pos.x * 100.0), -32767, 32767))
		out.encode_s16(o + 3, clampi(roundi(v.pos.z * 100.0), -32767, 32767))
		out.encode_u8(o + 5, int(fposmod(v.yaw, TAU) / TAU * 255.0))
		out.encode_u16(o + 6, v.by & 0xFFFF)
		o += 8
	return out

func apply_snap(data: PackedByteArray) -> void:
	for i in mini(all.size(), data.size() / 8):
		var v := all[i]
		var o := i * 8
		var b := data.decode_u8(o)
		var state := b & 0x0F
		var x := float(data.decode_s16(o + 1)) / 100.0
		var z := float(data.decode_s16(o + 3)) / 100.0
		v.pos = Vector3(x, field.height(x, z), z)
		v.yaw = float(data.decode_u8(o + 5)) / 255.0 * TAU
		v.by = data.decode_u16(o + 6)
		v.moving = RUN if b & 0x10 else 0.0
		v.lead = 0 if b & 0x40 else -1
		if b & 0x20 and v.say_t <= 0.0:
			v.say_t = 0.3
		if state != v.state:
			if state == LOST:
				_gone(v)
			elif state == CARRIED:
				_cry(v)
			v.state = state
