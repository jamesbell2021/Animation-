class_name Swarm
extends Node3D
## The horde. Every creature in the fast game is a Mob (a small record and a body to
## show it), and this one node moves them all: there is no physics body, script or
## animation tree per creature, which is what lets a hundred and fifty of them be on
## screen at once.
##
## Each follows HordeField's flow toward the nearest keeper (or, a raider, the kirk
## door), jostles its neighbours apart, claws what it reaches, and tears at anything
## built across its way. Weapons ask the swarm what a shot hits (ray, cone, radius) and
## call hurt().
##
## On a LAN the host runs this and sends the creatures out 15 times a second (snap);
## the other machines only show them (apply_snap), easing each to where the host has it.

signal killed(mob: Mob, by: int)
signal burst(at: Vector3, radius: float)

## What each kind is. speed m/s, reach m (how near it must be to claw), wreck: its blows
## against built things, x; weight: how little a shove moves it; xp and scrap: what it
## leaves; models: which bodies it may wear (the first that is in the game).
const KINDS := {
	"drowned": {"models": ["drowned", "drowned_b", "drowned_c", "smotherer"], "scale": 1.0, "fallback_scale": 0.82, "hp": 24, "speed": 4.3, "dmg": 8, "reach": 1.25, "radius": 0.42,
		"wreck": 1.0, "weight": 1.0, "xp": 1, "scrap": 0.07, "gait": "run", "ichor": Color(0.5, 0.7, 0.16)},
	"bloated": {"models": ["bloated"], "scale": 1.0, "hp": 95, "speed": 1.9, "dmg": 0, "reach": 1.5, "radius": 0.7,
		"wreck": 1.0, "weight": 2.5, "xp": 3, "scrap": 0.3, "gait": "walk", "bursts": true, "ichor": Color(0.78, 0.82, 0.18)},
	"squid": {"models": ["squid"], "scale": 1.0, "hp": 34, "speed": 6.4, "dmg": 7, "reach": 1.3, "radius": 0.5,
		"wreck": 0.5, "weight": 0.8, "xp": 2, "scrap": 0.12, "gait": "run", "ichor": Color(0.2, 0.1, 0.34)},
	"smotherer": {"models": ["smotherer"], "scale": 1.0, "hp": 75, "speed": 3.5, "dmg": 13, "reach": 1.5, "radius": 0.5,
		"wreck": 1.0, "weight": 1.3, "xp": 4, "scrap": 0.2, "gait": "run", "leaps": true, "ichor": Color(0.82, 0.86, 0.72)},
	"crab": {"models": ["crab"], "scale": 1.0, "hp": 420, "speed": 2.5, "dmg": 24, "reach": 1.9, "radius": 1.1,
		"wreck": 5.0, "weight": 6.0, "xp": 10, "scrap": 1.0, "gait": "run", "ichor": Color(0.85, 0.5, 0.12)},
}
const EMERGE_TIME := 1.1
const EMERGE_DEPTH := 1.7
## A claw: the wind-up before it lands (the keeper's chance to be elsewhere), and after.
const WINDUP := 0.3
const RECOVER := 0.4
const CORPSE_TIME := 2.2
const FADE_TIME := 0.9
## The Bloated: how long it swells beside its prey, and what the burst does.
const SWELL_TIME := 0.8
## The middle of each kind's body and how big it is (its own space), where it's lit from
## inside as it swells: a person's, unless it's here.
const CORES := {
	"bloated": Vector4(0.0, 0.84, 0.08, 0.42),
	"crab": Vector4(0.0, 0.62, 0.0, 0.85),
	"squid": Vector4(0.0, 0.34, -0.2, 0.52),
}
const BURST_RADIUS := 3.4
const BURST_KEEPER := 26
const BURST_MOB := 70
const BURST_BUILT := 60
## The chest kick: how hard it sends them (m/s along and up), what it does to them, and
## how long they lie where they land.
const KICK_SPEED := 11.5
const KICK_UP := 8.0
const KICK_FALL := 19.0
## The parts of a body the boot moves first.
const TRUNK := ["hips", "spine", "chest"]
const KICK_DMG := 18
const KICK_LAND_DMG := 14
const KICK_DOWN_TIME := 1.3
const BOWL_DMG := 8
const RAG_MODELS := ["drowned", "drowned_b", "drowned_c", "bloated", "smotherer"]
const KNOCK_DECAY := 9.0
const HASH := 1.6
const MAX_FX_PER_SEC := 22.0
const SNAP_HZ := 15.0
const EYE := Color(0.55, 1.0, 0.75)

var field: HordeField
## The keepers (Fighter), and the kirk's door (anything with take_hit(amount)).
var fighters: Array = []
var kirk: Object
var kirk_point := Vector3.ZERO
## The boats lying in the basins: what's kicked at one hits its side.
var hulls: Array = []
## The seven (HordeFolk), or null.
var folk: HordeFolk
## A villager over the shoulder slows it to this much of its pace.
const CARRY_PACE := 0.62
## True on a LAN client: the creatures are the host's, shown here.
var puppet := false
## What the next blow is, when it isn't out of a keeper's own hands ("trap", "fire"): set
## just before hurt(), which takes it.
var by_what := ""
var mobs: Array[Mob] = []
var alive := 0
var kills := 0

var _by_id := {}
var _next_id := 1
var _tick := 0
var _hash := {}
var _models := {}
var _fx_budget := 0.0
var _field_t := 0.0
var _field_turn := 0

func _ready() -> void:
	name = "Swarm"

# ---- bodies ----

# A model's scene, its one shared material and what its clips are, loaded once.
func _model(model: String) -> Dictionary:
	if _models.has(model):
		return _models[model]
	var info := {}
	var path := CharacterRig.DIR % model
	if ResourceLoader.exists(path):
		var scene := load(path) as PackedScene
		if scene != null:
			info["scene"] = scene
			var clips := {}
			var apath := path.get_basename() + ".anims.json"
			if FileAccess.file_exists(apath):
				var meta = JSON.parse_string(FileAccess.get_file_as_string(apath))
				if meta is Dictionary and meta.get("clips") is Dictionary:
					clips = meta["clips"]
			info["clips"] = clips
			var marks := {}
			var mpath := path.get_basename() + ".json"
			if FileAccess.file_exists(mpath):
				var data = JSON.parse_string(FileAccess.get_file_as_string(mpath))
				if data is Dictionary:
					for k in data:
						marks[k] = Vector3(data[k][0], data[k][1], data[k][2])
			info["marks"] = marks
	_models[model] = info
	return info

func _first_model(cfg: Dictionary, pick: int) -> String:
	var have: Array = []
	for m: String in cfg["models"]:
		if not _model(m).is_empty():
			have.append(m)
	if have.is_empty():
		return ""
	# The stand-in (the last listed) only when none of the kind's own are in the game.
	if have.size() > 1 and cfg.has("fallback_scale"):
		have.pop_back()
	return have[pick % have.size()]

func _rel(from: Node3D, to: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n: Node = to
	while n != null and n != from:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t

func _make_body(m: Mob) -> void:
	var cfg: Dictionary = KINDS[m.kind]
	var model := _first_model(cfg, m.id)
	var body := Node3D.new()
	add_child(body)
	m.body = body
	if model == "":
		var stand := Geo.cyl(body, float(cfg["radius"]), 1.5, Color(0.3, 0.4, 0.35), Vector3(0.0, 0.75, 0.0))
		m.mesh = stand
		return
	var info := _model(model)
	var inst := (info["scene"] as PackedScene).instantiate() as Node3D
	inst.rotation.y = PI
	var s := float(cfg["scale"])
	if cfg.has("fallback_scale") and model == String((cfg["models"] as Array).back()):
		s = float(cfg["fallback_scale"])
	body.scale = Vector3.ONE * s
	body.set_meta("model", model)
	body.add_child(inst)
	m.clips = info["clips"]
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		m.mesh = mi
		if not info.has("mat"):
			var mat := ShaderMaterial.new()
			mat.shader = load("res://shaders/mob.gdshader")
			var src: Material = mi.get_active_material(0)
			if src is BaseMaterial3D:
				var own := src as BaseMaterial3D
				mat.set_shader_parameter("albedo_tex", own.albedo_texture)
				if own.normal_texture != null:
					mat.set_shader_parameter("normal_tex", own.normal_texture)
				if own.roughness_texture != null:
					mat.set_shader_parameter("rough_tex", own.roughness_texture)
					mat.set_shader_parameter("rough_most", 1.0)
			mat.set_shader_parameter("core", CORES.get(model, Vector4(0.0, 1.0, 0.02, 0.36)))
			if model == "crab":
				mat.set_shader_parameter("lift", 1.8)
			info["mat"] = mat
		mi.material_override = info["mat"]
		mi.material_overlay = _hidden_mat()
		mi.extra_cull_margin = 2.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var players := inst.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		m.anim = players[0]
		if not info.has("looped"):
			info["looped"] = true
			for n in m.clips:
				if m.anim.has_animation(n):
					m.anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR if m.clips[n].get("loop", false) else Animation.LOOP_NONE
	# Eyes that glow: two beads on the head (or the body, for those without one).
	var skels := inst.find_children("*", "Skeleton3D", true, false)
	var marks: Dictionary = info["marks"]
	if not skels.is_empty() and marks.has("eye.L"):
		var sk: Skeleton3D = skels[0]
		var bone := sk.find_bone("head")
		if bone < 0:
			bone = 0
		var ba := BoneAttachment3D.new()
		ba.bone_name = sk.get_bone_name(bone)
		sk.add_child(ba)
		var to_bone := (_rel(body, sk) * sk.get_bone_global_rest(bone)).affine_inverse()
		for key: String in ["eye.L", "eye.R"]:
			var e := MeshInstance3D.new()
			e.mesh = _eye_mesh()
			e.material_override = _eye_mat()
			e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# Marks are in the rig's space at the model's own size.
			e.position = to_bone * (marks[key] as Vector3)
			e.scale = Vector3.ONE * (1.0 if m.kind != "crab" else 2.0)
			ba.add_child(e)
			m.eyes.append(e)

static var _eye_m: SphereMesh
static var _eye_mt: ShaderMaterial

static var _hidden_mt: ShaderMaterial

static func _hidden_mat() -> ShaderMaterial:
	if _hidden_mt == null:
		_hidden_mt = ShaderMaterial.new()
		_hidden_mt.shader = load("res://shaders/mob_hidden.gdshader")
		_hidden_mt.set_shader_parameter("sea_level", Terrain.SEA_LEVEL)
	return _hidden_mt

static func _eye_mesh() -> SphereMesh:
	if _eye_m == null:
		_eye_m = SphereMesh.new()
		_eye_m.radius = 0.035
		_eye_m.height = 0.07
		_eye_m.radial_segments = 10
		_eye_m.rings = 5
	return _eye_m

static func _eye_mat() -> ShaderMaterial:
	if _eye_mt == null:
		_eye_mt = ShaderMaterial.new()
		_eye_mt.shader = load("res://shaders/mob_eye.gdshader")
		_eye_mt.set_shader_parameter("color", EYE)
	return _eye_mt

func _play(m: Mob, clip: String, speed: float = 1.0, blend: float = 0.15) -> bool:
	if m.anim == null or not m.anim.has_animation(clip):
		return false
	if m.clip == clip and m.anim.is_playing():
		m.anim.speed_scale = speed
		return true
	m.clip = clip
	m.anim.play(clip, blend, speed)
	return true

# ---- coming and going ----

## Bring one up out of the sea at a point on the grid. `raider`: it goes for the kirk.
func spawn(kind: String, at: Vector3, raider: bool = false, hp_mult: float = 1.0) -> Mob:
	var m := Mob.new()
	m.kind = kind
	m.id = _next_id
	_next_id += 1
	var cfg: Dictionary = KINDS[kind]
	m.max_hp = maxi(1, roundi(float(cfg["hp"]) * hp_mult))
	m.hp = m.max_hp
	m.speed = float(cfg["speed"]) * randf_range(0.9, 1.12)
	m.radius = float(cfg["radius"])
	m.raider = raider
	m.pos = Vector3(at.x, field.height(at.x, at.z), at.z)
	m.yaw = randf() * TAU
	m.state = Mob.EMERGE
	m.t = EMERGE_TIME
	_add(m)
	_fx_splash(m.pos)
	return m

func _add(m: Mob) -> void:
	_make_body(m)
	mobs.append(m)
	_by_id[m.id] = m
	alive += 1
	if not _play(m, "emerge", 1.0, 0.0):
		_play(m, "idle")
	_place(m, 0.0)

func clear() -> void:
	for m in mobs:
		_let_go(m)
		if m.rag != null and is_instance_valid(m.rag):
			m.rag.queue_free()
		if is_instance_valid(m.body):
			m.body.queue_free()
	mobs.clear()
	_by_id.clear()
	alive = 0

func _remove(m: Mob) -> void:
	if m.rag != null and is_instance_valid(m.rag):
		m.rag.queue_free()
	if is_instance_valid(m.body):
		m.body.queue_free()
	_by_id.erase(m.id)
	mobs.erase(m)

# ---- the frame ----

func _physics_process(delta: float) -> void:
	_fx_budget = minf(MAX_FX_PER_SEC, _fx_budget + MAX_FX_PER_SEC * delta)
	if puppet:
		_show_puppets(delta)
		return
	if field == null:
		return
	_tick += 1
	_voices(delta)
	_refresh_fields(delta)
	_rehash()
	# A copy: a burst can kill others while we walk the list.
	for m: Mob in mobs.duplicate():
		_step(m, delta)
		if is_instance_valid(m.body):
			_place(m, delta)

var _groan_t := 1.0

# A horde is heard before it's seen: groans and clicks from somewhere in it, more the
# more of them there are.
func _voices(delta: float) -> void:
	_groan_t -= delta
	if _groan_t > 0.0 or mobs.is_empty():
		return
	_groan_t = randf_range(0.5, 1.3) * clampf(30.0 / float(maxi(alive, 6)), 0.35, 2.5)
	var m: Mob = mobs[randi() % mobs.size()]
	if m.state >= Mob.DYING:
		return
	Audio.sfx("squid_click" if m.kind == "squid" else ("crab_scuttle" if m.kind == "crab" else "groan"), m.pos, -9.0, 0.35)

# One field at a time, worked out beside the game (HordeField.ask).
func _refresh_fields(delta: float) -> void:
	field.take()
	_field_t -= delta
	if _field_t > 0.0 or field.busy():
		return
	_field_t = 0.16
	_field_turn += 1
	var lane := _field_turn % 6
	if lane == 0:
		field.ask(&"to_kirk", field.kirk_cells())
	elif lane == 3 and folk != null and folk.count(HordeFolk.CARRIED) > 0:
		field.ask(&"to_sea", field.sea_cells())
	elif (lane == 2 or lane == 5) and folk != null and not folk.out_points().is_empty():
		field.ask(&"to_folk", field.cells_near(folk.out_points()))
	else:
		var pts: Array = []
		for f in fighters:
			if is_instance_valid(f) and not f.down:
				pts.append(f.global_position)
		field.ask(&"to_keepers", field.cells_near(pts) if not pts.is_empty() else field.kirk_cells())

func _rehash() -> void:
	_hash.clear()
	for m in mobs:
		if m.state >= Mob.DYING:
			continue
		var k := int(floor(m.pos.x / HASH)) * 4096 + int(floor(m.pos.z / HASH))
		if _hash.has(k):
			(_hash[k] as Array).append(m)
		else:
			_hash[k] = [m]

func _near(p: Vector3) -> Array:
	var out: Array = []
	var ci := int(floor(p.x / HASH))
	var cj := int(floor(p.z / HASH))
	for di in range(-1, 2):
		for dj in range(-1, 2):
			var k := (ci + di) * 4096 + cj + dj
			if _hash.has(k):
				out.append_array(_hash[k])
	return out

func _nearest_fighter(p: Vector3) -> Node3D:
	var best: Node3D = null
	var best_d := INF
	for f in fighters:
		if not is_instance_valid(f) or f.down:
			continue
		var d := Geo.flat_dist(p, f.global_position)
		if d < best_d:
			best_d = d
			best = f
	return best

## The night's about to stand still (somebody's choosing): nobody's left lit by a blow.
func unlit() -> void:
	for m in mobs:
		if m.shown_flash > 0.0 and m.mesh != null and is_instance_valid(m.mesh):
			m.flash = 0.0
			m.shown_flash = 0.0
			m.mesh.set_instance_shader_parameter("flash", 0.0)

func _step(m: Mob, delta: float) -> void:
	var cfg: Dictionary = KINDS[m.kind]
	m.flash = maxf(0.0, m.flash - delta * 7.0)
	if m.burning > 0.0:
		m.burning -= delta
		m.burn_acc += delta * 9.0
		if m.burn_acc >= 1.0 and m.state < Mob.DYING:
			var n := int(m.burn_acc)
			m.burn_acc -= float(n)
			by_what = "fire"
			hurt(m, n, Vector3.ZERO, m.burn_by, 0.0, true)
			if m.state >= Mob.DYING:
				return
	m.slow_t = maxf(0.0, m.slow_t - delta)
	match m.state:
		Mob.EMERGE:
			m.t -= delta
			if m.t <= 0.0:
				m.state = Mob.CHASE
		Mob.CHASE:
			_chase(m, cfg, delta)
		Mob.WINDUP:
			m.t -= delta
			_knock(m, delta)
			if m.t <= 0.0:
				_land_blow(m, cfg)
				m.state = Mob.RECOVER
				m.t = RECOVER
		Mob.RECOVER:
			m.t -= delta
			_knock(m, delta)
			if m.t <= 0.0:
				m.state = Mob.CHASE
		Mob.SWELL:
			m.t -= delta
			if m.t <= 0.0:
				_die(m, Vector3.ZERO, -1)
		Mob.STAGGER:
			m.t -= delta
			_knock(m, delta)
			if m.t <= 0.0:
				m.state = Mob.CHASE
		Mob.FLYING:
			_fly(m, delta)
		Mob.DOWN:
			m.t -= delta
			if m.t <= 0.0:
				m.state = Mob.CHASE
				if is_instance_valid(m.body):
					m.body.rotation.x = 0.0
				if not _play(m, "getup_back", 2.2, 0.1):
					_play(m, "idle")
		Mob.DYING:
			m.t -= delta
			_knock(m, delta)
			if m.t <= FADE_TIME:
				m.fade = clampf(1.0 - m.t / FADE_TIME, 0.0, 1.0)
			if m.t <= 0.0:
				_remove(m)

func _knock(m: Mob, delta: float) -> void:
	if m.knock.length_squared() < 0.01:
		return
	_move(m, m.knock * delta, true)
	m.knock = m.knock.move_toward(Vector3.ZERO, KNOCK_DECAY * delta)

# Move by `d` if the ground's there; slide along what isn't. True if it moved at all.
func _move(m: Mob, d: Vector3, shoved: bool = false) -> bool:
	var nx := m.pos.x + d.x
	var nz := m.pos.z + d.z
	var moved := false
	if _can_stand(m, nx, nz, shoved):
		m.pos.x = nx
		m.pos.z = nz
		moved = true
	elif _can_stand(m, nx, m.pos.z, shoved):
		m.pos.x = nx
		moved = true
	elif _can_stand(m, m.pos.x, nz, shoved):
		m.pos.z = nz
		moved = true
	m.pos.y = field.height(m.pos.x, m.pos.z)
	return moved

func _can_stand(m: Mob, x: float, z: float, shoved: bool) -> bool:
	if not field.is_open(x, z):
		# (Put down in the middle of something, it may walk out of it.)
		return not shoved and not field.is_open(m.pos.x, m.pos.z)
	if shoved or KINDS[m.kind].get("leaps", false):
		return true
	# Not through what's built, unless already standing in it (built round them).
	var b := field.built_at(x, z)
	return b == null or b == field.built_at(m.pos.x, m.pos.z)

func _chase(m: Mob, cfg: Dictionary, delta: float) -> void:
	_knock(m, delta)
	m.attack_cd = maxf(0.0, m.attack_cd - delta)
	var prey := _nearest_fighter(m.pos)
	var prey_d := Geo.flat_dist(m.pos, prey.global_position) if prey != null else INF
	if m.carry >= 0:
		_carry(m, cfg, delta)
		return
	# One of the seven within its grasp, and arms to carry them with.
	var taker: bool = folk != null and m.kind in HordeFolk.TAKERS
	var victim := -1
	if taker and folk.may_take():
		victim = folk.nearest_out(m.pos, INF if m.raider else HordeFolk.GRAB + 1.5)
		if victim >= 0 and Geo.flat_dist(folk.all[victim].pos, m.pos) < HordeFolk.GRAB:
			folk.grab(victim, m)
			return
	var broken: bool = folk != null and kirk != null and kirk.kirk_hp <= 0.0
	# (With the doors down it's only for those with arms to carry folk off.)
	var for_kirk := m.raider and prey_d > 3.0 and victim < 0 and (not broken or (taker and folk.count(HordeFolk.INSIDE) > 0))
	# Think every third tick (in turns): which way, and what's in the way.
	if (m.id + _tick) % 3 == 0:
		var want := Vector3.ZERO
		if victim >= 0:
			var at: Vector3 = folk.all[victim].pos
			if Geo.flat_dist(at, m.pos) < 6.0 and _clear(m.pos, at):
				want = at - m.pos
				want.y = 0.0
				want = want.normalized()
			else:
				want = field.downhill(field.to_folk, m.pos.x, m.pos.z)
		elif not for_kirk and prey != null and prey_d < 6.0 and _clear(m.pos, prey.global_position):
			want = prey.global_position - m.pos
			want.y = 0.0
			want = want.normalized()
		else:
			want = field.downhill(field.to_kirk if for_kirk or prey == null else field.to_keepers, m.pos.x, m.pos.z)
		# Keep clear of the others.
		var push := Vector3.ZERO
		for o: Mob in _near(m.pos):
			if o == m:
				continue
			var away := m.pos - o.pos
			away.y = 0.0
			var d := away.length()
			var gap := m.radius + o.radius
			if d < gap and d > 0.001:
				push += away / d * (gap - d) / gap
		m.want = (want + push * 1.6).limit_length(1.0)
		m.sep = push
	# The kirk door.
	if for_kirk or prey == null:
		if kirk != null and Geo.flat_dist(m.pos, kirk_point) < float(cfg["reach"]) + 1.2:
			if broken:
				# Nothing between it and them.
				if taker and folk.may_take():
					folk.grab_inside(m)
				m.moving = 0.0
				return
			_begin_blow(m, cfg, kirk_point, null)
			return
	# A keeper within reach.
	if prey != null and prey_d < float(cfg["reach"]) + 0.35 and m.attack_cd <= 0.0:
		if cfg.get("bursts", false):
			m.state = Mob.SWELL
			m.t = SWELL_TIME
			if not _play(m, "bloat"):
				_play(m, "idle")
			Audio.sfx("groan", m.pos, -4.0, 0.2)
			return
		_begin_blow(m, cfg, prey.global_position, prey)
		return
	_advance(m, cfg, delta, 1.0)

# Off with one of the seven, to the nearest water.
func _carry(m: Mob, cfg: Dictionary, delta: float) -> void:
	if field.cost_at(field.to_sea, m.pos.x, m.pos.z) <= 0:
		var i := m.carry
		m.carry = -1
		folk.drown(i)
		_fx_splash(m.pos)
		# It goes under with them.
		alive -= 1
		_remove(m)
		return
	if (m.id + _tick) % 3 == 0:
		m.want = field.downhill(field.to_sea, m.pos.x, m.pos.z)
	_advance(m, cfg, delta, CARRY_PACE * game_pace)

var game_pace := 1.0

## Let go of whoever it has.
func _let_go(m: Mob) -> void:
	if m.carry >= 0:
		var i := m.carry
		m.carry = -1
		folk.drop(i, m.pos)

func _advance(m: Mob, cfg: Dictionary, delta: float, pace: float) -> void:
	var slow := (0.45 if m.slow_t > 0.0 else 1.0) * pace
	var step := m.want * m.speed * slow * delta
	if step.length_squared() > 0.000001:
		# Something built in the way: tear at it.
		var ahead := m.pos + m.want.normalized() * (m.radius + 0.55)
		var b := field.built_at(ahead.x, ahead.z)
		if b != null and not cfg.get("leaps", false) and b != field.built_at(m.pos.x, m.pos.z):
			if m.attack_cd <= 0.0:
				_begin_blow(m, cfg, ahead, b)
			m.moving = 0.0
			return
		var moved := _move(m, step)
		m.moving = m.speed * slow if moved else 0.0
		var face := atan2(-m.want.x, -m.want.z)
		m.yaw = lerp_angle(m.yaw, face, 1.0 - exp(-delta * 9.0))
	else:
		m.moving = 0.0

# A straight line over open ground between two points (sampled each metre).
func _clear(a: Vector3, b: Vector3) -> bool:
	var d := b - a
	d.y = 0.0
	var n := int(d.length())
	for i in range(1, n + 1):
		var p := a + d * (float(i) / float(n + 1))
		if not field.is_open(p.x, p.z) or field.built_at(p.x, p.z) != null:
			return false
	return true

func _begin_blow(m: Mob, cfg: Dictionary, at: Vector3, what: Object) -> void:
	m.state = Mob.WINDUP
	m.t = WINDUP
	m.target = what
	m.target_at = at
	m.moving = 0.0
	var to := at - m.pos
	m.yaw = atan2(-to.x, -to.z)
	var clip := "claw" if m.clips.has("claw") else ("strike" if m.clips.has("strike") else ("lunge" if m.clips.has("lunge") else "slam"))
	var hit := float(m.clips.get(clip, {}).get("hit", WINDUP))
	_play(m, clip, maxf(0.6, hit / WINDUP), 0.06)

func _land_blow(m: Mob, cfg: Dictionary) -> void:
	m.attack_cd = 0.25
	var what := m.target
	m.target = null
	if what == null:
		# The kirk door.
		if kirk != null and Geo.flat_dist(m.pos, kirk_point) < float(cfg["reach"]) + 1.6:
			kirk.take_hit(maxi(2, int(cfg["dmg"])) * float(cfg["wreck"]))
			Audio.sfx("thunk", kirk_point, -6.0, 0.2)
		return
	if not is_instance_valid(what):
		return
	if what is Fighter:
		var f := what as Fighter
		if not f.down and Geo.flat_dist(m.pos, f.global_position) < float(cfg["reach"]) + 0.7:
			f.take_hit(int(cfg["dmg"]), m.pos)
		return
	if what.has_method("take_hit"):
		what.take_hit(float(cfg["dmg"] if int(cfg["dmg"]) > 0 else 10) * float(cfg["wreck"]))

# ---- being hit ----

## How brightly a blow that took this share of its health lights it.
static func lit_by(share: float) -> float:
	return clampf(0.25 + 3.0 * share, 0.25, 1.0)

## A blow on a creature: `dir` the way it's thrown (flat), `by` the keeper's slot (-1:
## no one's), `push` how hard it's shoved (1 a bullet's nudge; 5 a boathook's sweep).
func hurt(m: Mob, dmg: int, dir: Vector3, by: int = -1, push: float = 1.0, quiet: bool = false) -> void:
	var how := by_what
	by_what = ""
	if m.state >= Mob.DYING or m.state == Mob.EMERGE and m.t > EMERGE_TIME * 0.6:
		return
	var cfg: Dictionary = KINDS[m.kind]
	m.hp -= dmg
	# As hard as the blow was to it: a Sten's bullets kept a crab lit from end to end. (And
	# not at all for what burns it, many times a second.)
	if not quiet:
		m.flash = maxf(m.flash, lit_by(float(dmg) / float(maxi(1, m.max_hp))))
	m.last_by = by
	m.how = how
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() > 0.0001 and m.state < Mob.FLYING:
		m.knock += flat.normalized() * push * 2.2 / float(cfg["weight"])
	if not quiet:
		_fx_hit(m, flat, cfg)
	if m.hp <= 0:
		# More than enough to kill it twice, or a blow that throws: blown apart.
		m.blown = dmg >= int(float(m.max_hp) * 0.85) or push >= 3.9
		_die(m, flat, by)
		return
	# A hard shove staggers: a swell or a claw is broken off.
	if push >= 3.0 and float(cfg["weight"]) < 5.0 and m.state != Mob.EMERGE and m.state < Mob.FLYING:
		_let_go(m)
		m.state = Mob.STAGGER
		m.t = 0.35
		if not _play(m, "stagger_back", 1.6, 0.05):
			_play(m, "hit", 1.0, 0.05)
	elif m.state == Mob.CHASE and m.clips.has("hit") and not quiet and randf() < 0.35:
		pass

# ---- the chest kick ----

## A boot in the chest: it leaves the ground. The ones built like a man go limp and
## fly as ragdolls; the rest tumble. Over the quay's edge is the sea, and that's the end
## of it; on the stones it lies winded and gets up again. Too heavy to lift (a crab), it
## only rocks back. True if it flew.
func kick(m: Mob, dir: Vector3, by: int, power: float = 1.0) -> bool:
	if m.state >= Mob.FLYING or m.state == Mob.EMERGE:
		return false
	var cfg: Dictionary = KINDS[m.kind]
	var flat := Vector3(dir.x, 0.0, dir.z).normalized()
	if float(cfg["weight"]) >= 5.0:
		hurt(m, KICK_DMG, flat, by, 6.0)
		return false
	_let_go(m)
	m.last_by = by
	m.how = ""
	m.hp = maxi(1, m.hp - KICK_DMG)
	m.flash = 1.0
	m.state = Mob.FLYING
	m.t = 3.2
	m.fly_t = 0.0
	m.moving = 0.0
	m.bowled = {}
	m.last_open = m.pos
	m.touched = false
	m.slaps = 0
	m.arc = m.pos + Vector3(0.0, 0.9, 0.0)
	var w := float(cfg["weight"])
	var speed := KICK_SPEED * power / sqrt(w)
	m.fly = flat * speed
	m.fly_y = KICK_UP * power / sqrt(w)
	m.yaw = atan2(flat.x, flat.z)
	Audio.sfx("thunk", m.pos, 2.0, 0.15)
	Audio.sfx("shriek", m.pos, -3.0, 0.3)
	_fx_hit(m, flat, cfg)
	var model := ""
	if m.body != null and m.body.has_meta("model"):
		model = String(m.body.get_meta("model"))
	if model in RAG_MODELS:
		var rig := CharacterRig.create(model)
		if rig != null:
			add_child(rig)
			rig.global_transform = m.body.global_transform
			rig.mass = 2.5 * w
			rig.max_speed = 30.0
			m.body.visible = false
			m.rag = rig
			# It folds round the boot, the trunk going first and the limbs left behind it,
			# then turns over as it flies: feet over head from a square one, askew mostly.
			m.spin = Vector3.UP.cross(flat) * randf_range(2.2, 6.5) + flat * randf_range(-2.5, 2.5) + Vector3.UP * randf_range(-2.0, 2.0)
			rig.ragdoll(Vector3.ZERO, "chest")
			var go := m.fly + Vector3(0.0, m.fly_y, 0.0)
			for bone: String in rig._bodies:
				var pb := rig._bodies[bone] as PhysicalBone3D
				pb.linear_velocity = go * (1.0 if bone in TRUNK else 0.45)
				pb.angular_velocity = m.spin * 0.5 + Vector3(randf_range(-3.0, 3.0), randf_range(-3.0, 3.0), randf_range(-3.0, 3.0))
	if m.rag == null:
		_play(m, "stagger_back", 1.0, 0.05)
	return true

func _fly(m: Mob, delta: float) -> void:
	m.t -= delta
	m.fly_t += delta
	var sea := Terrain.SEA_LEVEL
	if m.rag != null and is_instance_valid(m.rag):
		# It flies the arc the boot gave it: every part is drawn along with it, limp about
		# that (left to the physics alone, the same kick went four metres or twenty-seven).
		var c := m.rag.ragdoll_centre()
		if not m.touched:
			m.fly_y -= KICK_FALL * delta
			var step := Vector3(m.fly.x, m.fly_y, m.fly.z) * delta
			var to := m.arc + step
			var open_there := field.is_open(to.x, to.z)
			var floor_y := field.height(to.x, to.z) if open_there else Terrain.height_at(to.x, to.z)
			if not open_there and floor_y > sea + 0.3 and HarbourMap._blocked(to.x, to.z):
				# Into a wall: it slaps against it and drops.
				m.fly = -m.fly * 0.2
				to = m.arc
				Audio.sfx("thunk", c, 0.0, 0.2)
			if m.slaps < 2 and _in_hull(to):
				# Into a boat's side with a crunch, and down between it and the wall.
				m.slaps += 1
				m.fly = -m.fly.normalized() * 3.0
				m.fly_y = clampf(m.fly_y, -1.0, 1.6)
				to = m.arc
				Audio.sfx("thunk", c, 4.0, 0.15)
				Audio.sfx("creak", c, -4.0, 0.2)
				FX.splinters(get_parent(), c)
				Feel.shake(0.25, c)
			m.arc = to
			var v := Vector3(m.fly.x, m.fly_y, m.fly.z) + (m.arc - c) * 9.0
			# (The arms, legs and head trail for a moment, then come round with the rest.)
			var trail := lerpf(0.05, 0.3, clampf(m.fly_t / 0.3, 0.0, 1.0))
			for bone: String in m.rag._bodies:
				var pb := m.rag._bodies[bone] as PhysicalBone3D
				var hold := 0.55 if bone in TRUNK else trail
				pb.linear_velocity = pb.linear_velocity.lerp(v + m.spin.cross(pb.global_position - c), hold)
				pb.angular_velocity = pb.angular_velocity.lerp(m.spin, hold * 0.4)
			if open_there:
				m.last_open = Vector3(to.x, floor_y, to.z)
			if m.arc.y < sea - 0.2:
				_sink(m, m.arc)
				return
			if m.fly_y < 0.0 and m.arc.y <= floor_y + 0.3 and floor_y >= sea - 0.2:
				# Down: it skids a little and lies.
				m.touched = true
				m.fly_t = 0.0
				Audio.sfx("thunk", m.arc, -1.0, 0.2)
				for b in m.rag._bodies.values():
					(b as PhysicalBone3D).linear_velocity *= 0.35
			m.pos = Vector3(m.arc.x, m.last_open.y, m.arc.z)
			_bowl(m, m.arc)
			return
		for b in m.rag._bodies.values():
			var pb := b as PhysicalBone3D
			pb.linear_velocity = Vector3(pb.linear_velocity.x * 0.9, pb.linear_velocity.y, pb.linear_velocity.z * 0.9).limit_length(5.0)
		if m.fly_t > 0.55 or m.t <= 0.0:
			_land(m)
		return
	# No bones to go limp: a tumble through the air.
	m.fly_y -= 22.0 * delta
	m.pos.x += m.fly.x * delta
	m.pos.z += m.fly.z * delta
	m.pos.y += m.fly_y * delta
	var open := field.is_open(m.pos.x, m.pos.z)
	var ground := field.height(m.pos.x, m.pos.z) if open else Terrain.height_at(m.pos.x, m.pos.z)
	if open:
		m.last_open = Vector3(m.pos.x, ground, m.pos.z)
	if is_instance_valid(m.body):
		m.body.rotation.x += delta * 9.0
	_bowl(m, m.pos)
	if m.pos.y < sea - 0.25 and ground < sea:
		_sink(m, m.pos)
	elif m.pos.y <= ground and m.fly_y < 0.0:
		if open:
			m.pos.y = ground
			_land(m)
		elif ground >= sea:
			# Into a wall or onto a roof: back down where it last had ground under it.
			m.pos = m.last_open
			_land(m)

func _in_hull(p: Vector3) -> bool:
	for h: Node3D in hulls:
		var q := h.to_local(p)
		var along := absf(q.z) / (HarbourProps.BOAT_LEN * 0.5)
		if q.y < 1.35 and along < 1.0 and absf(q.x) < HarbourProps.BOAT_BEAM * 0.5 * (1.0 - pow(along, 2.5)) + 0.2:
			return true
	return false

# What it flies through goes over like skittles.
func _bowl(m: Mob, at: Vector3) -> void:
	if at.y - field.height(at.x, at.z) > 1.8:
		return
	for o: Mob in _near(at):
		if o == m or o.state >= Mob.FLYING or m.bowled.has(o) or Geo.flat_dist(o.pos, at) > 0.9 + o.radius:
			continue
		m.bowled[o] = true
		if m.bowled.size() == 5 and m.last_by >= 0:
			Achievements.earn("SKITTLES")
		hurt(o, BOWL_DMG, m.fly, m.last_by, 3.5)

func _drop_rag(m: Mob) -> void:
	if m.rag != null and is_instance_valid(m.rag):
		m.rag.queue_free()
	m.rag = null
	if is_instance_valid(m.body):
		m.body.visible = true

func _land(m: Mob) -> void:
	var face := m.rag.ragdoll_facing() if m.rag != null and is_instance_valid(m.rag) else m.fly
	_drop_rag(m)
	if not field.is_open(m.pos.x, m.pos.z):
		m.pos = m.last_open
	m.pos.y = field.height(m.pos.x, m.pos.z)
	m.yaw = atan2(-face.x, -face.z)
	m.knock = Vector3.ZERO
	Audio.sfx("thunk", m.pos, -3.0, 0.2)
	m.hp -= KICK_LAND_DMG
	if m.hp <= 0:
		m.state = Mob.CHASE
		_die(m, m.fly, m.last_by)
		return
	m.state = Mob.DOWN
	m.t = KICK_DOWN_TIME
	# Flat on its back till it gets its wind.
	if is_instance_valid(m.body):
		m.body.rotation.x = -PI * 0.47
	_play(m, "idle")
	_place(m, 0.0)

# Over the edge and under: a splash, and that's all.
func _sink(m: Mob, at: Vector3) -> void:
	_drop_rag(m)
	FX.plunge(get_parent(), Vector3(at.x, Terrain.SEA_LEVEL, at.z))
	Audio.sfx("splash", at, 3.0, 0.2)
	m.sunk = true
	m.how = ""
	m.state = Mob.DYING
	m.hp = 0
	m.pos = m.last_open
	alive -= 1
	kills += 1
	killed.emit(m, m.last_by)
	_remove(m)

func set_alight(m: Mob, seconds: float, by: int) -> void:
	m.burning = maxf(m.burning, seconds)
	m.burn_by = by

func slow(m: Mob, seconds: float) -> void:
	m.slow_t = maxf(m.slow_t, seconds)

func _die(m: Mob, dir: Vector3, by: int) -> void:
	_let_go(m)
	var cfg: Dictionary = KINDS[m.kind]
	if m.rag != null:
		_drop_rag(m)
		if not field.is_open(m.pos.x, m.pos.z):
			m.pos = m.last_open
	m.state = Mob.DYING
	m.t = CORPSE_TIME
	m.hp = 0
	alive -= 1
	kills += 1
	m.moving = 0.0
	if cfg.get("bursts", false):
		_burst(m, by)
		m.t = 0.0
		killed.emit(m, by)
		_remove(m)
		return
	# Thrown back from the blow.
	if dir.length_squared() > 0.0001:
		m.knock += dir.normalized() * 3.5 / float(cfg["weight"])
		m.yaw = atan2(dir.x, dir.z)
	if not (_play(m, "die_back", 1.0, 0.05) or _play(m, "stagger_back", 1.4, 0.05)):
		pass
	m.toppling = not m.clips.has("die_back")
	m.death_dir = dir
	if m.blown:
		# Nothing left to fall over.
		m.t = 0.08
		m.fade = 1.0
		Audio.sfx("burst", m.pos, -9.0, 0.35)
	Audio.sfx("pop" if m.kind == "squid" or m.blown else "hit", m.pos, -6.0, 0.3)
	# They don't go quietly.
	if randf() < 0.4:
		Audio.sfx("shriek", m.pos, -7.0, 0.4)
	killed.emit(m, by)

func _burst(m: Mob, by: int) -> void:
	var at := m.pos + Vector3(0.0, 0.8, 0.0)
	FX.burst(get_parent(), at)
	Audio.sfx("burst", m.pos, 2.0, 0.1)
	m.blown = true
	burst.emit(m.pos, BURST_RADIUS)
	for f in fighters:
		if is_instance_valid(f) and not f.down and Geo.flat_dist(f.global_position, m.pos) < BURST_RADIUS:
			f.take_hit(BURST_KEEPER, m.pos)
	for o: Mob in mobs.duplicate():
		if o == m or o.state >= Mob.DYING:
			continue
		var d := Geo.flat_dist(o.pos, m.pos)
		if d < BURST_RADIUS:
			hurt(o, roundi(BURST_MOB * (1.0 - 0.5 * d / BURST_RADIUS)), o.pos - m.pos, by, 4.0, true)
	var seen := {}
	for dx in range(-3, 4):
		for dz in range(-3, 4):
			var b := field.built_at(m.pos.x + float(dx), m.pos.z + float(dz))
			if b != null and not seen.has(b) and b.has_method("take_hit"):
				seen[b] = true
				b.take_hit(float(BURST_BUILT))

# ---- what a weapon hits ----

func _live(m: Mob) -> bool:
	return m.state < Mob.DYING and not (m.state == Mob.EMERGE and m.t > EMERGE_TIME * 0.6)

## How far a shot from `from` along `dir` goes before a wall stops it (up to `reach`).
func shot_reach(from: Vector3, dir: Vector3, reach: float) -> float:
	var t := 1.0
	while t < reach:
		var p := from + dir * t
		if HordeField.RECT.has_point(Vector2(p.x, p.z)) and HarbourMap._blocked(p.x, p.z):
			return t
		t += 0.75
	return reach

## The creatures a shot passes through, nearest first: [[mob, distance], ...].
func ray(from: Vector3, dir: Vector3, reach: float, width: float, most: int) -> Array:
	var hits: Array = []
	for m in mobs:
		if not _live(m):
			continue
		var to := m.pos - from
		to.y = 0.0
		var t := to.dot(dir)
		if t < -0.3 or t > reach + m.radius:
			continue
		if (to - dir * t).length() <= width + m.radius:
			hits.append([m, maxf(t, 0.0)])
	hits.sort_custom(func(a: Array, b: Array) -> bool: return a[1] < b[1])
	if hits.size() > most:
		hits.resize(most)
	return hits

func in_radius(at: Vector3, r: float) -> Array:
	var out: Array = []
	for m in mobs:
		if _live(m) and Geo.flat_dist(m.pos, at) <= r + m.radius:
			out.append(m)
	return out

func in_cone(from: Vector3, dir: Vector3, reach: float, half_deg: float) -> Array:
	var out: Array = []
	var c := cos(deg_to_rad(half_deg))
	for m in mobs:
		if not _live(m):
			continue
		var to := m.pos - from
		to.y = 0.0
		var d := to.length()
		if d > reach + m.radius:
			continue
		if d < 0.9 or (to / d).dot(dir) >= c:
			out.append(m)
	return out

func nearest(at: Vector3, reach: float) -> Mob:
	var best: Mob = null
	var best_d := reach
	for m in mobs:
		if not _live(m):
			continue
		var d := Geo.flat_dist(m.pos, at)
		if d < best_d:
			best_d = d
			best = m
	return best

# ---- showing them ----

func _place(m: Mob, delta: float) -> void:
	var y := m.pos.y
	if m.state == Mob.EMERGE:
		var k := clampf(m.t / EMERGE_TIME, 0.0, 1.0)
		y -= EMERGE_DEPTH * k * k
	if m.state == Mob.DOWN:
		y += 0.25
	m.body.position = Vector3(m.pos.x, y, m.pos.z)
	m.body.rotation.y = m.yaw
	if m.state == Mob.FLYING and m.rag != null:
		return
	if m.state == Mob.DYING and m.toppling:
		m.body.rotation.x = move_toward(m.body.rotation.x, PI * 0.47, delta * 7.0)
	if m.swell > 0.0:
		# Cooking in the light: it shakes, and swells before it goes.
		if m.size0 <= 0.0:
			m.size0 = m.body.scale.x
		m.body.scale = Vector3.ONE * m.size0 * (1.0 + 0.24 * m.swell * m.swell)
		m.body.position += Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * (0.015 + 0.04 * m.swell)
		m.swell = maxf(0.0, m.swell - delta * 2.0)
		if m.swell <= 0.0:
			m.body.scale = Vector3.ONE * m.size0
	if m.state == Mob.SWELL:
		var s := 1.0 + 0.35 * (1.0 - m.t / SWELL_TIME)
		m.body.scale = Vector3.ONE * s
	if m.state == Mob.CHASE:
		_gait(m)
	if m.mesh != null:
		if m.flash != m.shown_flash:
			m.shown_flash = m.flash
			m.mesh.set_instance_shader_parameter("flash", m.flash)
		m.heat = move_toward(m.heat, 1.0 if m.burning > 0.0 else 0.0, delta * (1.8 if m.burning > 0.0 else 0.7))
		if absf(m.heat - m.shown_heat) > 0.04 or (m.heat != m.shown_heat and (m.heat == 0.0 or m.heat == 1.0)):
			m.shown_heat = m.heat
			m.mesh.set_instance_shader_parameter("burn", m.heat)
		var tight := 1.0 - m.t / SWELL_TIME if m.state == Mob.SWELL else m.swell
		if absf(tight - m.shown_swell) > 0.03 or (tight != m.shown_swell and (tight <= 0.0 or tight >= 1.0)):
			m.shown_swell = tight
			m.mesh.set_instance_shader_parameter("swell", tight)
		if m.fade != m.shown_fade:
			m.shown_fade = m.fade
			m.mesh.set_instance_shader_parameter("fade", m.fade)
			# (Its eyes go out before the head they're in has gone.)
			for e: MeshInstance3D in m.eyes:
				e.visible = m.fade < 0.3

func _gait(m: Mob) -> void:
	if m.moving < 0.2:
		_play(m, "idle", 1.0, 0.25)
		return
	var cfg: Dictionary = KINDS[m.kind]
	var clip := String(cfg["gait"])
	if not m.clips.has(clip):
		clip = "walk"
	var natural := maxf(0.2, float(m.clips.get(clip, {}).get("speed", m.speed)))
	var s := m.body.scale.x
	_play(m, clip, clampf(m.moving / (natural * s), 0.5, 3.2), 0.2)

# ---- effects, kept within a budget ----

func _fx_ok(cost: float = 1.0) -> bool:
	if _fx_budget < cost:
		return false
	_fx_budget -= cost
	return true

func _fx_hit(m: Mob, dir: Vector3, cfg: Dictionary) -> void:
	if _fx_ok():
		FX.impact(get_parent(), m.pos + Vector3(0.0, 1.0 * m.body.scale.x, 0.0), dir, cfg["ichor"])

func _fx_splash(at: Vector3) -> void:
	if _fx_ok(2.0):
		FX.splash(get_parent(), at + Vector3(0.0, 0.1, 0.0), 0.55)
		Audio.sfx("splash", at, -12.0, 0.3)

# ---- the LAN: the host's creatures, sent and shown ----

## Every creature in 9 bytes: id (2), x and z in centimetres (2 + 2), heading (1),
## state (1), kind and flags (1).
func snap() -> PackedByteArray:
	var kinds := KINDS.keys()
	var out := PackedByteArray()
	out.resize(mobs.size() * 9)
	var o := 0
	for m in mobs:
		out.encode_u16(o, m.id & 0xFFFF)
		out.encode_s16(o + 2, clampi(roundi(m.pos.x * 100.0), -32767, 32767))
		out.encode_s16(o + 4, clampi(roundi(m.pos.z * 100.0), -32767, 32767))
		out.encode_u8(o + 6, int(fposmod(m.yaw, TAU) / TAU * 255.0))
		out.encode_u8(o + 7, m.state | (0x20 if m.blown else 0) | (0x40 if m.burning > 0.0 else 0) | (0x80 if m.moving > 0.2 else 0))
		out.encode_u8(o + 8, kinds.find(m.kind) | (clampi(int(8.0 * float(m.hp) / float(m.max_hp)), 0, 7) << 4))
		o += 9
	return out

func apply_snap(data: PackedByteArray) -> void:
	var kinds := KINDS.keys()
	var seen := {}
	var o := 0
	while o + 9 <= data.size():
		var id := data.decode_u16(o)
		var x := float(data.decode_s16(o + 2)) / 100.0
		var z := float(data.decode_s16(o + 4)) / 100.0
		var yaw := float(data.decode_u8(o + 6)) / 255.0 * TAU
		var st := data.decode_u8(o + 7)
		var kb := data.decode_u8(o + 8)
		o += 9
		seen[id] = true
		var m: Mob = _by_id.get(id)
		if m == null:
			m = Mob.new()
			m.id = id
			m.kind = kinds[kb & 0x0F]
			m.radius = float(KINDS[m.kind]["radius"])
			m.speed = float(KINDS[m.kind]["speed"])
			m.pos = Vector3(x, field.height(x, z), z)
			m.yaw = yaw
			m.state = st & 0x0F
			m.t = EMERGE_TIME if m.state == Mob.EMERGE else 0.0
			_add(m)
		m.net_pos = Vector3(x, field.height(x, z), z)
		m.net_yaw = yaw
		var state := st & 0x0F
		m.burning = 1.0 if st & 0x40 else 0.0
		m.moving = m.speed if st & 0x80 else 0.0
		m.blown = st & 0x20 != 0
		var hp8 := kb >> 4
		if hp8 < m.net_hp:
			m.flash = maxf(m.flash, lit_by(float(m.net_hp - hp8) / 15.0))
		m.net_hp = hp8
		if state != m.state:
			_puppet_state(m, state)
	for m: Mob in mobs.duplicate():
		if not seen.has(m.id) and m.state < Mob.DYING:
			# Gone without a word (a Bloated's burst): the host's effects cover it.
			alive -= 1
			_remove(m)

func _puppet_state(m: Mob, state: int) -> void:
	var was := m.state
	m.state = state
	match state:
		Mob.WINDUP:
			var clip := "claw" if m.clips.has("claw") else ("strike" if m.clips.has("strike") else ("lunge" if m.clips.has("lunge") else "slam"))
			_play(m, clip, 1.5, 0.06)
		Mob.SWELL:
			m.t = SWELL_TIME
			_play(m, "bloat")
		Mob.STAGGER:
			_play(m, "stagger_back", 1.6, 0.05)
		Mob.DYING:
			if was < Mob.DYING:
				alive -= 1
				kills += 1
			m.t = CORPSE_TIME
			m.toppling = not m.clips.has("die_back")
			_play(m, "die_back", 1.0, 0.05)
			var from := _nearest_fighter(m.pos)
			m.death_dir = (m.pos - from.global_position) if from != null else Vector3.ZERO
			m.death_dir.y = 0.0
			if m.blown:
				m.t = 0.08
				m.fade = 1.0
			killed.emit(m, -1)

func _show_puppets(delta: float) -> void:
	for m: Mob in mobs.duplicate():
		m.flash = maxf(0.0, m.flash - delta * 7.0)
		m.pos = m.pos.lerp(m.net_pos, 1.0 - exp(-delta * 14.0))
		m.yaw = lerp_angle(m.yaw, m.net_yaw, 1.0 - exp(-delta * 12.0))
		if m.state == Mob.EMERGE or m.state == Mob.SWELL:
			m.t = maxf(0.0, m.t - delta)
		if m.state == Mob.DYING:
			m.t -= delta
			if m.t <= FADE_TIME:
				m.fade = clampf(1.0 - m.t / FADE_TIME, 0.0, 1.0)
			if m.t <= 0.0:
				_remove(m)
				continue
		_place(m, delta)
