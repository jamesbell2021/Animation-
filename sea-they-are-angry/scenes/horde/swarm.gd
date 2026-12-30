class_name Swarm
extends Node3D
## The horde. Every creature in the fast game is a Mob (a small record and a body to
## show it), and this one node moves them all: there is no physics body, script or
## animation tree per creature, which is what lets a hundred and fifty of them be on
## screen at once.
##
## They come out of the sea and nowhere else: up the quay's wall hand over hand and over its
## lip, or wading up the slips and the strand (come_ashore). Each follows HordeField's flow
## toward the nearest keeper (or, a raider, the kirk door), and takes up room: they press,
## they don't pass through one another, a wall, a post or anything built. What's built in
## their way they tear at. Weapons ask the swarm what a shot hits (ray, cone, radius) and
## call hurt().
##
## A blow is felt: it rocks them on their feet, drives them back and stops them coming on; a
## hard one, or enough of them together, staggers them, and a hard enough one takes them off
## their feet. Off their feet, and dead, their own bones go limp (Limp).
##
## They go at one of two paces (`frenzy`): a slow tide of them, or as fast as they can run.
##
## On a LAN the host runs this and sends the creatures out 15 times a second (snap);
## the other machines only show them (apply_snap), easing each to where the host has it.

signal killed(mob: Mob, by: int)
signal burst(at: Vector3, radius: float)

## What each kind is. march and speed: m/s, in the slow tide and in the frenzy; reach m (how
## near it must be to claw); wreck: its blows against built things, x; weight: how little a
## shove moves it; radius: how fat a target; girth: the room it takes up; front: how far its
## claws are ahead of it; tall: metres; climb: m/s up a wall, and haul: seconds over the top,
## in the slow tide; xp and scrap: what it leaves; models: which bodies it may wear (the
## first that is in the game).
const KINDS := {
	"drowned": {"models": ["drowned", "drowned_b", "drowned_c", "smotherer"], "scale": 1.0, "fallback_scale": 0.82, "hp": 24, "march": 1.55, "speed": 4.3, "dmg": 8, "reach": 1.25, "radius": 0.42,
		"girth": 0.42, "front": 0.75, "tall": 1.55, "climb": 0.95, "haul": 1.7,
		"wreck": 1.0, "weight": 1.0, "xp": 1, "scrap": 0.07, "ichor": Color(0.62, 0.61, 0.20)},
	"bloated": {"models": ["bloated"], "scale": 1.0, "hp": 95, "march": 1.0, "speed": 1.9, "dmg": 0, "reach": 1.5, "radius": 0.7,
		"girth": 0.68, "front": 0.8, "tall": 1.45, "climb": 0.75, "haul": 2.2,
		"wreck": 1.0, "weight": 2.5, "xp": 3, "scrap": 0.3, "bursts": true, "ichor": Color(0.86, 0.79, 0.24)},
	"squid": {"models": ["squid"], "scale": 1.0, "hp": 34, "march": 2.5, "speed": 6.4, "dmg": 7, "reach": 1.3, "radius": 0.5,
		"girth": 0.85, "front": 1.35, "tall": 0.8, "climb": 1.5, "haul": 0.9,
		"wreck": 0.5, "weight": 0.8, "xp": 2, "scrap": 0.12, "ichor": Color(0.2, 0.1, 0.34)},
	"smotherer": {"models": ["smotherer"], "scale": 1.0, "hp": 75, "march": 1.75, "speed": 3.5, "dmg": 13, "reach": 1.5, "radius": 0.5,
		"girth": 0.52, "front": 0.9, "tall": 1.75, "climb": 1.15, "haul": 1.5,
		"wreck": 1.0, "weight": 1.3, "xp": 4, "scrap": 0.2, "leaps": true, "ichor": Color(0.82, 0.86, 0.72)},
	"crab": {"models": ["crab"], "scale": 1.0, "hp": 420, "march": 1.25, "speed": 2.5, "dmg": 24, "reach": 1.9, "radius": 1.1,
		"girth": 1.3, "front": 1.5, "tall": 1.45, "climb": 1.0, "haul": 1.6,
		"wreck": 5.0, "weight": 6.0, "xp": 10, "scrap": 1.0, "ichor": Color(0.85, 0.5, 0.12)},
}
## A claw: the wind-up before it lands (the keeper's chance to be elsewhere), and after; in
## the slow tide they take this much longer about it, and it hurts as much more.
const WINDUP := 0.3
const RECOVER := 0.4
const HEAVY_HAND := 1.4
## How long a body lies before it's gone, how many may lie about at once, and how long the
## going takes.
const CORPSE_TIME := 7.0
const CORPSES := 26
const FADE_TIME := 1.1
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
## What a blow does (`push`: 1 a bullet's nudge, 4 both barrels of the shotgun, 6 a blast),
## against what it weighs. How far it drives them back (m/s for each 1 of push, dying away)
## and how fast at the most; how hard it rocks them on their feet; how long it stops them;
## how much of it together makes them stagger, and for how long.
const SHOVE := 2.3
const SHOVE_MOST := 5.0
const KNOCK_DECAY := 8.0
const ROCK := 3.6
const ROCK_MOST := 0.5
const REEL := 0.3
const REEL_MOST := 0.42
const STAGGER_AT := 2.3
const STAGGER_TIME := 0.65
## A push this hard takes a light one off its feet; how fast it leaves the ground (m/s along
## and up) and how fast it comes down again.
const FLOORED_BY := 3.5
const THROW_SPEED := 4.6
const THROW_UP := 2.6
const THROW_FALL := 14.0
## The chest kick: how hard it sends them (m/s along and up), what it does to them, and
## how long they lie where they land (what's only been thrown is up sooner).
const KICK_SPEED := 12.5
const KICK_UP := 5.2
const KICK_FALL := 17.0
const KICK_DMG := 18
const KICK_LAND_DMG := 14
const KICK_DOWN_TIME := 1.3
const THROW_DOWN_TIME := 0.7
const BOWL_DMG := 8
## No more than this many limp at once (the rest fall as their clip has it), and what of the
## ones not made like a man goes limp.
const MOST_LIMP := 14
const PARTS := {"crab": preload("res://scenes/enemies/crab.gd").PHYS, "squid": preload("res://scenes/enemies/squid.gd").PHYS}
## How long a limp body takes to be its own again as it gets up.
const TO_CLIP := 0.32
const HASH := 1.8
const MAX_FX_PER_SEC := 22.0
const SNAP_HZ := 15.0
const EYE := Color(0.55, 1.0, 0.75)

var field: HordeField
## Whether they run (the frenzy) or come on slowly, all together (the tide).
var frenzy := false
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
## How fast they all go, times their own pace; and the stragglers, when there's nothing more
## to come and only a few of them left (HordeGame).
var game_pace := 1.0
var hurry := 1.0

var _by_id := {}
var _next_id := 1
var _tick := 0
var _hash := {}
var _big: Array[Mob] = []
var _models := {}
var _fx_budget := 0.0
var _field_t := 0.0
var _limps := 0

func _ready() -> void:
	name = "Swarm"
	mark_hidden(1.0)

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

# The clips made for one of the man-shaped ones that all of them can use: how they climb, and
# how they haul themselves up. (Their skeletons are the same but for size: the hips go by the
# length of the leg.)
const LENT := {"climb": "smotherer", "emerge": "drowned", "burn": "drowned"}

func _lend(model: String, player: AnimationPlayer, skeleton: Skeleton3D) -> void:
	if skeleton.find_bone("hips") < 0:
		return
	var lib := player.get_animation_library("")
	for clip: String in LENT:
		var from: String = LENT[clip]
		var theirs := _model(from)
		var mine: Dictionary = _model(model)["clips"]
		if model == from or theirs.is_empty():
			continue
		if not mine.has(clip):
			mine[clip] = (theirs["clips"] as Dictionary).get(clip, {})
		# (The library is kept from one game to the next.)
		if player.has_animation(clip):
			continue
		var inst := (theirs["scene"] as PackedScene).instantiate()
		var sk: Skeleton3D = inst.find_children("*", "Skeleton3D", true, false)[0]
		var pl: AnimationPlayer = inst.find_children("*", "AnimationPlayer", true, false)[0]
		var a := pl.get_animation(clip).duplicate(true) as Animation
		var root := player.get_node(player.root_node)
		var size := skeleton.get_bone_global_rest(skeleton.find_bone("hips")).origin.y / sk.get_bone_global_rest(sk.find_bone("hips")).origin.y
		for t in range(a.get_track_count() - 1, -1, -1):
			var bone := a.track_get_path(t).get_concatenated_subnames()
			if skeleton.find_bone(bone) < 0:
				a.remove_track(t)
				continue
			a.track_set_path(t, NodePath("%s:%s" % [root.get_path_to(skeleton), bone]))
			if a.track_get_type(t) == Animation.TYPE_POSITION_3D:
				for k in a.track_get_key_count(t):
					a.track_set_key_value(t, k, (a.track_get_key_value(t, k) as Vector3) * size)
		lib.add_animation(clip, a)
		inst.free()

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
	var skels := inst.find_children("*", "Skeleton3D", true, false)
	if not skels.is_empty():
		m.skel = skels[0]
	var players := inst.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		m.anim = players[0]
		# (Run from _animate.)
		m.anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		if not info.has("looped"):
			# (The library is the model's, not this one body's: once is enough.)
			info["looped"] = true
			if m.skel != null:
				_lend(model, m.anim, m.skel)
			for n in m.clips:
				if m.anim.has_animation(n):
					m.anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR if m.clips[n].get("loop", false) else Animation.LOOP_NONE
			_twin(m.anim)
			info["rate"] = CharacterRig.made_at(m.anim.get_animation_library(""), m.clips)
		m.clip_rate = float(info["rate"])
	# Eyes that glow: two beads on the head (or the body, for those without one).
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

## How strongly what's behind a house shows through it, as a red shape (0 to 1). Not at all
## once it's over: the last look goes by above the roofs, and there's nobody left to warn.
static func mark_hidden(k: float) -> void:
	_hidden_mat().set_shader_parameter("color", Color(0.95, 0.25, 0.2, 0.5 * k))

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

## The clips that are played again on top of themselves (a blow, and another before it's over
## the first). Each has a twin to go over to: a player can't blend a clip into itself, and
## stopped and started afresh they twitched from pose to pose.
const TWICE := ["hit", "burn", "stagger_back", "stagger_fwd", "claw", "strike", "lunge", "slam"]
const TWIN := "~"

func _twin(player: AnimationPlayer) -> void:
	var lib := player.get_animation_library("")
	for clip: String in TWICE:
		if lib.has_animation(clip) and not lib.has_animation(clip + TWIN):
			lib.add_animation(clip + TWIN, lib.get_animation(clip).duplicate())

# Play a clip, at so many times the speed it was made to go.
func _play(m: Mob, clip: String, speed: float = 1.0, blend: float = 0.15, again: bool = false) -> bool:
	if m.anim == null or not m.anim.has_animation(clip):
		return false
	if m.limp != null and m.rise <= 0.0:
		# Limp: no clip has hold of it. (The light set the fallen ones writhing where nobody saw,
		# and the moment one lay still it was on its feet again, metres off, to do it.)
		return false
	m.anim.speed_scale = speed * m.clip_rate
	if m.clip == clip and m.anim.is_playing() and not again:
		return true
	var which := clip
	if m.anim.assigned_animation == clip:
		if m.anim.has_animation(clip + TWIN):
			which = clip + TWIN
		else:
			m.anim.stop(true)
	# The last one hasn't taken over yet (shot, shot again, and caught in the light, all in a
	# few frames). A player gives a third one whatever the first two let go of: its arms flew
	# up in a single frame. It goes over from the pose it's in.
	# (On a wall, always: its clips are all but stopped as it's shot back down, and a player's
	# blend stops with them.)
	var ours := m.fades > 0.0 or m.from_left > 0.0 or m.state == Mob.EMERGE and m.wall and m.clip != ""
	m.clip = clip
	# (A player's blends run at its own speed.)
	m.fades = blend * absf(m.anim.speed_scale)
	m.from_left = 0.0
	if ours and blend > 0.0 and m.skel != null and m.carry < 0:
		m.from.clear()
		for i in m.skel.get_bone_count():
			m.from.append(m.skel.get_bone_pose_rotation(i))
		m.from_hips = m.skel.get_bone_pose_position(0)
		m.from_time = blend
		m.from_left = blend
		m.fades = 0.0
	m.anim.play(which, m.fades)
	return true

# Part of the way from the pose it was in to its clip's.
func _go_over(m: Mob) -> void:
	var k := 1.0 - m.from_left / m.from_time
	for i in m.from.size():
		m.skel.set_bone_pose_rotation(i, m.from[i].slerp(m.skel.get_bone_pose_rotation(i), k))
	m.skel.set_bone_pose_position(0, m.from_hips.lerp(m.skel.get_bone_pose_position(0), k))

# How long a clip lasts, as it was made.
func _length(m: Mob, clip: String) -> float:
	return float(m.clips.get(clip, {}).get("length", 1.0))

# ---- coming and going ----

func _new(kind: String, raider: bool, hp_mult: float) -> Mob:
	var m := Mob.new()
	m.kind = kind
	m.id = _next_id
	_next_id += 1
	_fit(m)
	m.max_hp = maxi(1, roundi(float(KINDS[kind]["hp"]) * hp_mult))
	m.hp = m.max_hp
	# (Little between them in the tide: they come on together.)
	m.speed *= randf_range(0.9, 1.12) if frenzy else randf_range(0.94, 1.07)
	m.raider = raider
	m.taker = kind in HordeFolk.TAKERS
	return m

func _fit(m: Mob) -> void:
	var cfg: Dictionary = KINDS[m.kind]
	m.speed = float(cfg["speed" if frenzy else "march"])
	m.radius = float(cfg["radius"])
	m.girth = float(cfg["girth"])

## Put one down on the ground, on its feet and facing the fight. (For a test, or a picture:
## in the game they come ashore.) `raider`: it goes for the kirk.
func spawn(kind: String, at: Vector3, raider: bool = false, hp_mult: float = 1.0) -> Mob:
	var m := _new(kind, raider, hp_mult)
	m.pos = Vector3(at.x, field.height(at.x, at.z), at.z)
	var prey := _nearest_fighter(m.pos)
	var to := prey.global_position - m.pos if prey != null else Vector3(0.0, 0.0, -1.0)
	m.yaw = atan2(-to.x, -to.z)
	m.state = Mob.CHASE
	_add(m)
	return m

## Bring one up out of the sea at `x` along this stretch of the shore: up the wall and over
## the lip, or wading up the slope there.
func come_ashore(kind: String, x: float, where: HordeField.Reach, raider: bool = false, hp_mult: float = 1.0) -> Mob:
	var m := _new(kind, raider, hp_mult)
	m.land = Vector3(x, field.height(x, where.top), where.top)
	m.wall = where.wall
	m.pos = m.land
	m.yaw = 0.0
	m.state = Mob.EMERGE
	_time_rise(m)
	_add(m)
	return m

func _add(m: Mob) -> void:
	_make_body(m)
	mobs.append(m)
	_by_id[m.id] = m
	alive += 1
	if m.state == Mob.EMERGE:
		_rise(m, 0.0)
	else:
		_play(m, "idle", randf_range(0.8, 1.1), 0.0)
		if m.anim != null and m.anim.is_playing():
			m.anim.seek(randf() * m.anim.current_animation_length, true)
	_place(m, 0.0)

func clear() -> void:
	for m in mobs:
		_let_go(m)
		_stiffen(m, false)
		if is_instance_valid(m.body):
			m.body.queue_free()
	mobs.clear()
	_by_id.clear()
	alive = 0

func _remove(m: Mob) -> void:
	_stiffen(m, false)
	if is_instance_valid(m.body):
		m.body.queue_free()
	_by_id.erase(m.id)
	mobs.erase(m)

# ---- coming ashore ----

## Up a wall: how far below the lip its middle has got to be before it starts to haul itself
## over (the arms are over by then), and how far in it stands up. Up a slope: how fast it
## wades, times its pace on land.
const HANG := -0.5
const OVER := 0.9
const WADE := 0.66
## The frenzy's come up this much faster.
const SCRAMBLE := 2.0
## The hips of a man-shaped one as it climbs (its own space), how far its middle is off the
## wall, how high it can reach, and how long it takes to go from climbing to hauling.
const CLIMB_HIPS := Vector3(0.0, 0.85, 0.08)
const CLIMB_OFF := 0.3
const CLIMB_REACH := 2.0
const TO_HAUL := 0.24
## The hauling-up clip (seconds, as it was made): where it has its arms over, and where it has
## its knees under it. By then its legs have to be in over the lip: how far in it is (m), how
## far through it all, and when it's where it will stand.
const HAUL_FROM := 0.24
const KNEES := 0.56
const KNEES_IN := 0.72
const KNEES_AT := 0.50
const STANDS_AT := 0.86

# How long it will be about it.
func _time_rise(m: Mob) -> void:
	var cfg: Dictionary = KINDS[m.kind]
	if m.wall:
		m.rise_t = _climb_time(m, cfg) + _haul_time(cfg)
	else:
		m.rise_from = goes_under(m.kind, m.land.x, m.land.z)
		m.rise_t = (m.rise_from - m.land.z) / maxf(0.3, m.speed * WADE)

func _haul_time(cfg: Dictionary) -> float:
	return float(cfg["haul"]) / (SCRAMBLE if frenzy else 1.0)

func _climb_speed(cfg: Dictionary) -> float:
	return float(cfg["climb"]) * (SCRAMBLE if frenzy else 1.0)

func _climbs_upright(m: Mob) -> bool:
	return m.clips.has("climb") or not PARTS.has(m.kind)

# How far below where it starts to haul itself over it is when the last of it is under water.
func _climb_deep(m: Mob, cfg: Dictionary) -> float:
	var over := HordeField.LIP.y - Terrain.SEA_LEVEL
	return over + HANG + ((CLIMB_REACH - 1.2) if _climbs_upright(m) else float(cfg["front"])) + 0.2

func _climb_time(m: Mob, cfg: Dictionary) -> float:
	return _climb_deep(m, cfg) / _climb_speed(cfg)

## Where off a slope they break the surface at `x` (z).
func surfaces(where: HordeField.Reach, x: float) -> float:
	var z := where.top
	while z < 33.0 and field.height(x, z) > Terrain.SEA_LEVEL - 1.35:
		z += 0.25
	return z

## How far out off a slope the head of one of this kind goes under (z), at `x`, for one that
## stands at `top` when it's up: where it starts from.
func goes_under(kind: String, x: float, top: float) -> float:
	var deep := Terrain.SEA_LEVEL - float(KINDS[kind]["tall"]) - 0.2
	var z := top
	while z < 33.0 and field.height(x, z) > deep:
		z += 0.25
	return z

# One step up out of the sea.
func _rise(m: Mob, delta: float) -> void:
	var cfg: Dictionary = KINDS[m.kind]
	var was := m.out
	if m.slip > 0.0:
		# Knocked back down: it slides, and gets its grip again.
		var by := minf(maxf(m.slip * (1.0 - exp(-delta * SLIPS)), minf(m.slip, delta * 0.05)), SLIDES * delta / _path(m, cfg))
		m.slip -= by
		m.rise = maxf(0.0, m.rise - by)
	elif not m.held:
		m.rise = minf(1.0, m.rise + delta / maxf(0.1, m.rise_t))
	if m.wall:
		_climb(m, cfg)
	else:
		m.pos = Vector3(m.land.x, 0.0, lerpf(m.rise_from, m.land.z, m.rise))
		m.pos.y = field.height(m.pos.x, m.pos.z)
		m.out = m.pos.y + float(cfg["tall"]) - Terrain.SEA_LEVEL
		m.moving = m.speed * WADE
		m.yaw = lerp_angle(m.yaw, 0.0, 1.0 - exp(-delta * 4.0))
		_gait(m)
	if was < 0.15 and m.out >= 0.15:
		_fx_splash(Vector3(m.pos.x, Terrain.SEA_LEVEL, m.pos.z + (0.4 if m.wall else 0.0)))

## How fast one comes round to what it's striking at (radians a second; a crab, half that).
const FACES := 14.0

## How quickly one that's knocked back down as it comes ashore goes: the share of the way left,
## a second, and no more than this (m/s).
const SLIPS := 11.0
const SLIDES := 3.6

# How far it is (metres) all the way up, at the pace it's going just where it is.
func _path(m: Mob, cfg: Dictionary) -> float:
	if not m.wall:
		return maxf(1.0, m.rise_from - m.land.z)
	var haul := _haul_time(cfg)
	var u := (m.rise * m.rise_t - (m.rise_t - haul)) / haul
	if u <= 0.0:
		return m.rise_t * _climb_speed(cfg)
	# (Going back over the edge it swings about it, and its feet go furthest.)
	var here := _over_edge(u)
	var back := _over_edge(maxf(0.0, u - 0.03))
	return m.rise_t / haul * maxf(2.2, (absf(here.x - back.x) + 0.6 * absf(here.y - back.y)) / 0.03)

## So much room (metres) between one on the wall and the next below it.
const LADDER := 1.5

# Nobody climbs up through whoever's above: they hang on till there's room.
func _queue_up() -> void:
	if _tick % 3 != 0:
		return
	var on: Array[Mob] = []
	for m in mobs:
		if m.state == Mob.EMERGE and m.wall:
			on.append(m)
	for m in on:
		m.held = false
		var h := _how_high(m)
		if h >= 0.0:
			# (Its chest's over the edge: it comes the rest of the way. Held there, it hung on
			# the slant with nothing under it.)
			continue
		for o in on:
			if o == m or absf(o.land.x - m.land.x) > (m.girth + o.girth) * 0.85:
				continue
			var gap := _how_high(o) - h
			if gap < LADDER and (gap > 0.0 or (gap == 0.0 and o.id < m.id)):
				m.held = true
				break
		if not m.held and h < 0.0 and h > -0.35:
			# About to haul itself over: not on top of somebody.
			for o: Mob in _near(m.land):
				if o.state != Mob.EMERGE and o.state < Mob.FLYING and Geo.flat_dist(o.pos, m.land) < (m.girth + o.girth) * 0.75:
					m.held = true
					break

# How far up the wall it is, measured from where it starts to haul itself over (metres).
func _how_high(m: Mob) -> float:
	var cfg: Dictionary = KINDS[m.kind]
	var haul := _haul_time(cfg)
	var t := m.rise * m.rise_t - (m.rise_t - haul)
	return t * _climb_speed(cfg) if t < 0.0 else t / haul * 2.2

# So far into hauling itself over (0 to 1): how far its middle is past the edge, and how it's
# tipped, going over it about that.
func _over_edge(u: float) -> Vector2:
	var c := 0.0
	if u < KNEES_AT:
		var k := maxf(u, 0.0) / KNEES_AT
		c = lerpf(HANG, KNEES_IN, k * lerpf(k, 2.0 - k, k))
	else:
		c = lerpf(KNEES_IN, OVER, smoothstep(0.0, 1.0, (u - KNEES_AT) / (STANDS_AT - KNEES_AT)))
	return Vector2(c, PI * 0.5 * (1.0 - smoothstep(-0.32, 0.46, c)))

# How it hangs on the wall and comes over the lip, so far into it: hand over hand till its
# arms are over, then on its belly across the edge, its legs swinging up after it, and up.
func _climb(m: Mob, cfg: Dictionary) -> void:
	var lip := HordeField.LIP
	var haul := _haul_time(cfg)
	var t := m.rise * m.rise_t
	var up := m.rise_t - haul
	var speed := _climb_speed(cfg)
	# (Held up, it paws at the stones.)
	var going := speed * (0.35 if m.held else 1.0)
	var upright := _climbs_upright(m)
	var pitch := PI * 0.5
	var root := Vector3.ZERO
	var hips := CLIMB_HIPS
	var stood := lip.y + HANG - 1.2
	if upright and m.skel != null and m.clip in ["climb", "emerge"] and (m.clip == "climb") != (t < up) and is_instance_valid(m.body) and was_shown(m):
		# From hanging there to hauling itself over, or knocked back off the edge: its hips go
		# straight from where they're seen to be to where the other has them.
		var shown := m.skel.get_bone_pose_position(0)
		m.slid = 1.0
		m.slid_pitch = m.body.rotation.x
		m.slid_hips = Vector3(-shown.x, shown.y, -shown.z)
		m.slid_from = m.body.position + Basis(Vector3.RIGHT, m.slid_pitch) * m.slid_hips
		m.anim_t = 0.0
	if t < up:
		var under := (up - t) * speed
		if upright:
			_play(m, "climb", going / maxf(0.2, float(m.clips["climb"].get("rise", 0.9))) if m.clips.has("climb") else 1.0, TO_HAUL)
			root = Vector3(m.land.x, stood - under, lip.x + CLIMB_OFF)
			pitch = 0.0
			m.out = root.y + CLIMB_REACH - 0.25 - Terrain.SEA_LEVEL
		else:
			_play(m, "walk", going / maxf(0.2, float(m.clips.get("walk", {}).get("speed", 1.0))) / maxf(0.2, float(m.clips.get("walk", {}).get("period", 1.0))), 0.15)
			root = Vector3(m.land.x, lip.y + HANG - under, lip.x)
			m.out = root.y + float(cfg["front"]) - Terrain.SEA_LEVEL
	else:
		var u := clampf((t - up) / haul, 0.0, 1.0)
		var over := _over_edge(u)
		var c := over.x
		pitch = over.y
		root = Vector3(m.land.x, lip.y + c * sin(pitch), lip.x - c * cos(pitch))
		m.out = 1.5
		if upright and m.anim != null and m.anim.has_animation("emerge"):
			# (It's a while getting its knees up, and then it stands.)
			var clip_t := lerpf(HAUL_FROM, KNEES, u / KNEES_AT) if u < KNEES_AT else lerpf(KNEES, _length(m, "emerge"), (u - KNEES_AT) / (1.0 - KNEES_AT))
			var rate := ((KNEES - HAUL_FROM) / KNEES_AT if u < KNEES_AT else (_length(m, "emerge") - KNEES) / (1.0 - KNEES_AT)) / haul
			if m.clip != "emerge":
				_play(m, "emerge", rate, TO_HAUL)
				m.anim.seek(clip_t * m.clip_rate, false)
			elif not m.anim.is_playing():
				m.anim.play("emerge")
				m.anim.seek(minf(clip_t, _length(m, "emerge") - 0.01) * m.clip_rate, false)
			# (Its limbs keep step with the way it's come: shot back down a bit, it had finished
			# getting up, and stood there on the slant till the rest of it was over.)
			var late := clip_t * m.clip_rate - m.anim.current_animation_position
			m.anim.speed_scale = (rate + clampf(late * 8.0, -1.5 * rate, rate)) * m.clip_rate
			if m.slid > 0.0:
				hips = _hips_in(m, "emerge", m.anim.current_animation_position)
		elif not upright:
			_play(m, "walk", 1.6, 0.15)
	if m.slid > 0.0:
		m.slid = maxf(0.0, m.slid - get_physics_process_delta_time() / TO_HAUL)
		var to := root + Basis(Vector3.RIGHT, pitch) * hips
		pitch = lerpf(pitch, m.slid_pitch, m.slid)
		hips = hips.lerp(m.slid_hips, m.slid)
		root = to.lerp(m.slid_from, m.slid) - Basis(Vector3.RIGHT, pitch) * hips
	m.pos = Vector3(root.x, clampf(root.y, Terrain.SEA_LEVEL - 3.0, m.land.y), root.z)
	if is_instance_valid(m.body):
		m.body.transform = Transform3D(Basis(Vector3.RIGHT, pitch).scaled(Vector3.ONE * _size(m)), root)

# Whether it has been on the wall already (its body's where the wall has it).
func was_shown(m: Mob) -> bool:
	return m.rise > 0.0 and m.body.position != Vector3.ZERO

# Where a clip has its hips at a moment (the body's own space).
func _hips_in(m: Mob, clip: String, at: float) -> Vector3:
	var a := m.anim.get_animation(clip)
	for t in a.get_track_count():
		if a.track_get_type(t) == Animation.TYPE_POSITION_3D and a.track_get_path(t).get_concatenated_subnames() == "hips":
			var p := a.position_track_interpolate(t, clampf(at, 0.0, a.length))
			return Vector3(-p.x, p.y, -p.z)
	return CLIMB_HIPS

# The scale it's shown at.
func _size(m: Mob) -> float:
	return m.size0 if m.size0 > 0.0 else m.body.scale.x

# Enough of it out of the water to be hit.
func _shows(m: Mob) -> bool:
	return m.state != Mob.EMERGE or m.out > 0.35 * float(KINDS[m.kind]["tall"])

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
	_share_doors(delta)
	# (What they all want to know, asked once.)
	_out = folk.out_points() if folk != null else []
	_may_take = folk != null and folk.may_take()
	_broken = folk != null and kirk != null and kirk.kirk_hp <= 0.0
	_inside = folk != null and folk.count(HordeFolk.INSIDE) > 0
	_watch()
	_queue_up()
	# A copy: a burst can kill others while we walk the list.
	for m: Mob in mobs.duplicate():
		m.step_t += delta
		# (Walking along where nobody's looking: a third as often, a third of them at a time.)
		if m.seen == 0 and m.state == Mob.CHASE and m.reel <= 0.0 and (m.id + _tick) % 3 != 0:
			continue
		var dt := m.step_t
		m.step_t = 0.0
		_step(m, dt)
		if is_instance_valid(m.body):
			_place(m, dt)
	_clear_the_dead()
	_animate(delta)

## The cameras it's all seen by (HordeCam's); a film's own is found.
var cams: Array[Camera3D] = []

var _out: Array = []
var _may_take := false
var _broken := false
var _inside := false
var _views: Array = []

# Who's in anybody's view: a third of them asked each tick.
func _watch() -> void:
	_views.clear()
	var seen: Array = cams.duplicate()
	var now := get_viewport().get_camera_3d() if is_inside_tree() else null
	if now != null and not now in seen:
		seen.append(now)
	for c: Camera3D in seen:
		if is_instance_valid(c) and c.is_inside_tree():
			# (As wide as its corners, and a bit.)
			_views.append([c.global_position, -c.global_basis.z, cos(minf(deg_to_rad(c.fov) * 1.08 + 0.2, 1.5))])
	for m in mobs:
		if (m.id + _tick) % 3 != 1:
			continue
		m.seen = 0
		for v: Array in _views:
			var to: Vector3 = m.pos - v[0]
			var d := to.length()
			if d < 5.0 or to.dot(v[1]) > d * float(v[2]):
				m.seen = 1 if d < 26.0 else maxi(m.seen, 2)
				if m.seen == 1:
					break

# Their clips are run from here, not each by itself: every tick for the ones near enough to
# be looked at, one tick in two further off, one in four where nobody's looking.
func _animate(delta: float) -> void:
	for m in mobs:
		if m.anim == null or not m.anim.is_playing():
			continue
		m.anim_t += delta
		# (Going over the edge, its body's moved to keep its hips where they are: every tick.)
		if (m.id + _tick) % (4 if m.seen == 0 else (1 if m.slid > 0.0 else m.seen)) == 0:
			m.anim.advance(m.anim_t)
			m.fades = maxf(0.0, m.fades - m.anim_t * absf(m.anim.speed_scale))
			if m.from_left > 0.0:
				m.from_left -= m.anim_t
				if m.from_left > 0.0:
					_go_over(m)
			var has := m.carry >= 0 or (puppet and _carrying(m))
			if has or m.holds > 0.0:
				m.holds = move_toward(m.holds, 1.0 if has else 0.0, m.anim_t / HordeFolk.HOIST)
				if m.kind != "crab" and m.state < Mob.FLYING:
					_hold(m, smoothstep(0.0, 1.0, m.holds))
			m.anim_t = 0.0

# One of the seven over its right shoulder: its neck bent out of their way, and that arm up
# round the backs of their legs. (Over the top of whatever its clip has it do; `k` of the way
# there, as it hoists them up.)
func _hold(m: Mob, k: float) -> void:
	var sk := m.skel
	if sk == null:
		return
	var arm := sk.find_bone("upper_arm.R")
	var fore := sk.find_bone("forearm.R")
	var hand := sk.find_bone("hand.R")
	if arm < 0 or fore < 0 or hand < 0:
		return
	var b := m.body.global_basis.orthonormalized()
	var fwd := -b.z
	_twist(sk, sk.find_bone("chest"), Quaternion(fwd, -0.12 * k))
	_twist(sk, sk.find_bone("neck"), Quaternion(fwd, -0.42 * k))
	var at := sk.global_transform
	var s := at * sk.get_bone_global_pose(arm).origin
	var e := at * sk.get_bone_global_pose(fore).origin
	var h := at * sk.get_bone_global_pose(hand).origin
	var long := s.distance_to(e) + e.distance_to(h)
	var to := h.lerp(s + (fwd * 0.62 + Vector3.DOWN * 0.30 + b.x * 0.16) * long, k)
	# (Its elbow down and out.)
	var elbow := _elbow(s, to, s.distance_to(e), e.distance_to(h), (e - s).normalized().lerp(Vector3.DOWN + b.x * 0.7, k))
	_twist(sk, arm, Quaternion((e - s).normalized(), (elbow - s).normalized()))
	at = sk.global_transform
	e = at * sk.get_bone_global_pose(fore).origin
	h = at * sk.get_bone_global_pose(hand).origin
	_twist(sk, fore, Quaternion((h - e).normalized(), (to - e).normalized()))

# Where the elbow of an arm of two such lengths comes, reaching from one point to another.
static func _elbow(from: Vector3, to: Vector3, a: float, b: float, out: Vector3) -> Vector3:
	var d := clampf(from.distance_to(to), absf(a - b) + 0.01, a + b - 0.005)
	var along := (to - from).normalized()
	var side := (out - along * out.dot(along)).normalized()
	var x := (a * a - b * b + d * d) / (2.0 * d)
	return from + along * x + side * sqrt(maxf(0.0, a * a - x * x))

# Turn a bone about its own root, by a turn in the world's axes.
static func _twist(sk: Skeleton3D, bone: int, by: Quaternion) -> void:
	if bone < 0:
		return
	var up := sk.get_bone_parent(bone)
	var world := sk.global_basis.orthonormalized()
	var over := world * (sk.get_bone_global_pose(up).basis.orthonormalized() if up >= 0 else Basis.IDENTITY)
	var now := world * sk.get_bone_global_pose(bone).basis.orthonormalized()
	sk.set_bone_pose_rotation(bone, (over.inverse() * Basis(by) * now).get_rotation_quaternion())

## The top of its right shoulder.
func shoulder(m: Mob) -> Vector3:
	var arm := m.skel.find_bone("upper_arm.R") if m.skel != null and is_instance_valid(m.body) else -1
	if arm < 0:
		return m.pos + Vector3(0.0, 1.35, 0.0)
	return m.skel.global_transform * m.skel.get_bone_global_pose(arm).origin

# So many bodies may lie about: past that the oldest go.
func _clear_the_dead() -> void:
	if _tick % 20 != 0:
		return
	var lying := 0
	for i in range(mobs.size() - 1, -1, -1):
		var m := mobs[i]
		if m.state != Mob.DYING:
			continue
		lying += 1
		if lying > CORPSES:
			m.t = minf(m.t, FADE_TIME)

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

## How often each of the ways through the town is wanted again (seconds).
const FIELD_EVERY := {&"to_keepers": 0.32, &"to_big": 0.7, &"to_folk": 0.45, &"to_kirk": 1.0, &"to_sea": 1.0}
## Anything broader than this goes by the wide ways (Mob.girth).
const BULKY := 0.6

var _asked := {}
var _bulky := 0

# One field at a time, worked out beside the game (HordeField.ask).
func _refresh_fields(delta: float) -> void:
	field.take()
	_field_t -= delta
	if _field_t > 0.0 or field.busy():
		return
	_field_t = 0.13
	# The one that's most overdue, of those there's anybody to go by.
	var out: Array = folk.out_points() if folk != null else []
	var due := &"to_keepers"
	var most := 0.0
	for which: StringName in FIELD_EVERY:
		if which == &"to_sea" and (folk == null or folk.count(HordeFolk.CARRIED) == 0) or which == &"to_folk" and out.is_empty() or which == &"to_big" and _bulky == 0:
			continue
		var late := float(_tick - int(_asked.get(which, -600))) / 60.0 / float(FIELD_EVERY[which])
		if late > most:
			most = late
			due = which
	_asked[due] = _tick
	match due:
		&"to_kirk":
			field.ask(due, field.kirk_cells())
		&"to_sea":
			field.ask(due, field.sea_cells())
		&"to_folk":
			field.ask(due, field.cells_near(out))
		_:
			var pts: Array = []
			for f in fighters:
				if is_instance_valid(f) and not f.down:
					pts.append(f.global_position)
			field.ask(due, field.cells_near(pts) if not pts.is_empty() else field.kirk_cells(), due == &"to_big")

## There's one way up to the kirk and it's two abreast: so many may be up at the doors at once,
## while they stand and when they're down. "Up there" is this near (HordeField's cost); the
## rest go for the keepers instead, for so long (seconds).
const AT_DOORS := 6
const AT_OPEN_DOORS := 3
const UP_THERE := 118
const TURNED_AWAY := 14.0

var _up := {}
var _up_t := 0.0

# Whose turn it is at the kirk's doors: the ones up there already, then the nearest.
func _share_doors(delta: float) -> void:
	_up_t -= delta
	if _up_t > 0.0 or kirk == null:
		return
	_up_t = 0.35
	var most := AT_DOORS if kirk.kirk_hp > 0.0 else AT_OPEN_DOORS
	var near: Array = []
	for m in mobs:
		if not m.raider or m.carry >= 0 or m.state == Mob.EMERGE or m.state >= Mob.FLYING or m.away_t > 0.0:
			continue
		var c := field.cost_at(field.to_kirk, m.pos.x, m.pos.z)
		if c < UP_THERE + 60:
			near.append([c - (100 if _up.has(m.id) else 0), m])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	_up.clear()
	for i in near.size():
		var m: Mob = near[i][1]
		if i < most:
			_up[m.id] = true
		elif int(near[i][0]) < UP_THERE + 20:
			m.away_t = TURNED_AWAY

func _let_up(m: Mob) -> bool:
	return m.away_t <= 0.0 and (_up.has(m.id) or field.cost_at(field.to_kirk, m.pos.x, m.pos.z) > UP_THERE)

func _rehash() -> void:
	_hash.clear()
	_big.clear()
	_bulky = 0
	for m in mobs:
		if m.state >= Mob.DYING:
			continue
		if m.girth > BULKY:
			_bulky += 1
		if m.girth > 1.0:
			_big.append(m)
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
	m.shock = move_toward(m.shock, 0.0, delta * 1.5)
	m.reel = maxf(0.0, m.reel - delta)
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
	if m.state != Mob.CHASE:
		# (Up out of the sea it comes on without a stop; after anything else it starts from standing.)
		m.goes = clampf(m.moving / maxf(m.speed, 0.1), 0.0, 1.0) if m.state == Mob.EMERGE else 0.0
	match m.state:
		Mob.EMERGE:
			_rise(m, delta)
			if m.rise >= 1.0:
				m.state = Mob.CHASE
				m.pos = m.land
		Mob.CHASE:
			_chase(m, cfg, delta)
		Mob.WINDUP:
			m.t -= delta
			m.yaw = rotate_toward(m.yaw, m.face, (CRAB_TURN if m.kind == "crab" else FACES) * delta)
			_knock(m, delta)
			_give_way(m, delta)
			if m.t <= 0.0:
				_land_blow(m, cfg)
				m.state = Mob.RECOVER
				m.t = RECOVER * _slowly()
		Mob.RECOVER:
			m.t -= delta
			if m.anim != null and not m.anim.is_playing():
				# (The blow's done: it sways where it stands. It had stood stock still.)
				_play(m, "idle", 1.0, 0.15)
			_knock(m, delta)
			_give_way(m, delta)
			if m.t <= 0.0:
				m.state = Mob.CHASE
		Mob.SWELL:
			m.t -= delta
			if m.t <= 0.0:
				_die(m, Vector3.ZERO, -1)
		Mob.STAGGER:
			m.t -= delta
			if m.reel_to != INF:
				m.yaw = rotate_toward(m.yaw, m.reel_to, _reel_turn(m) * delta)
			_knock(m, delta)
			_give_way(m, delta)
			if m.t <= 0.0:
				m.reel_to = INF
				m.state = Mob.CHASE
		Mob.FLYING:
			_fly(m, delta)
		Mob.DOWN:
			_lie(m, delta)
		Mob.DYING:
			_lie_dead(m, delta)

# How much longer everything takes them in the tide.
func _slowly() -> float:
	return 1.0 if frenzy else HEAVY_HAND

func _knock(m: Mob, delta: float) -> void:
	if m.knock.length_squared() < 0.01:
		return
	_move(m, m.knock * delta, true)
	m.knock = m.knock.move_toward(Vector3.ZERO, KNOCK_DECAY * delta)

# Pushed aside by whoever's pressing against it, whatever else it's doing.
func _give_way(m: Mob, delta: float) -> void:
	if (m.id + _tick) % 3 == 0:
		_press(m, null, INF)
	if m.sep != Vector3.ZERO:
		_move(m, m.sep * minf(1.0, delta * 20.0))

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
	if KINDS[m.kind].get("leaps", false):
		return true
	# Not through what's built, unless already standing in it (built round them).
	var b := field.built_at(x, z)
	return b == null or b == field.built_at(m.pos.x, m.pos.z)

## What stands about `at`, a keeper, and is pressing on them: which way out of it (metres).
func press_on(at: Vector3, girth: float) -> Vector3:
	var push := Vector3.ZERO
	for m: Mob in _near(at):
		if m.state >= Mob.FLYING or m.state == Mob.EMERGE and not _shows(m):
			continue
		push += _apart(at, m.pos, m.id, girth + m.girth * 0.85)
	return push

# How far to go to be clear of what stands at `o`, and which way.
func _apart(at: Vector3, o: Vector3, odd: int, gap: float) -> Vector3:
	var x := at.x - o.x
	var z := at.z - o.z
	var d2 := x * x + z * z
	if d2 >= gap * gap:
		return Vector3.ZERO
	var d := sqrt(d2)
	if d < 0.02:
		var a := float(odd) * 2.4
		return Vector3(cos(a), 0.0, sin(a)) * gap * 0.5
	return Vector3(x / d, 0.0, z / d) * (gap - d)

const KEEPER_GIRTH := Fighter.GIRTH

# What's pressing on it: the others, the walls and the posts, and a keeper it's up against.
func _press(m: Mob, prey: Node3D, prey_d: float) -> void:
	var push := Vector3.ZERO
	var ahead := 0.0
	var behind := 0.0
	var w := float(KINDS[m.kind]["weight"])
	for o: Mob in _near(m.pos):
		# (Nor what's still hanging on the wall below: it's waiting for them to get out of its way.)
		if o == m or o.state == Mob.FLYING or (o.state == Mob.EMERGE and o.wall and _how_high(o) < 0.0):
			continue
		var gap := m.girth + o.girth
		if o.state == Mob.DOWN:
			gap *= 0.7
		var by := _apart(m.pos, o.pos, o.id, gap)
		if by != Vector3.ZERO:
			# (The heavier gives way less; what's coming up over the lip, not at all; and
			# everything makes room for one with somebody over its shoulder.)
			var ow := float(KINDS[o.kind]["weight"])
			var share := 1.0 if o.state == Mob.EMERGE else ow / (w + ow)
			if m.carry >= 0:
				share *= 0.35 if m.jam < 1.2 else 0.0
			elif o.carry >= 0:
				share = 1.0
			push += by * share
			var along := by.dot(m.want)
			if along < 0.0:
				# (Two making for the one gap from either side of it: whichever has the less far
				# to go doesn't wait for the other, or they'd stand there face to face.)
				if o.state != Mob.CHASE or o.left < m.left or o.left == m.left and o.id < m.id or o.want.dot(m.want) > 0.5:
					ahead = maxf(ahead, -along)
			else:
				behind += along * share
	m.ahead = ahead
	if ahead > 0.0:
		# (Squeezed between the one in front and the ones behind, it's the one in front it minds.)
		push -= m.want * behind
	if m.girth > 1.0:
		for o: Mob in _big:
			if o != m and o.state != Mob.FLYING:
				push += _apart(m.pos, o.pos, o.id, m.girth + o.girth) * 0.25
	if m.girth > 0.5:
		var clear := field.squeeze(m.pos, m.girth * 0.85)
		if clear != Vector3.ZERO:
			# (To the middle of a narrow way, never back out of it.)
			clear -= m.want * minf(0.0, clear.dot(m.want))
			push += clear
	if m.carry < 0:
		for p: Vector3 in _out:
			push += _apart(m.pos, p, m.id, m.girth + 0.25)
	if prey != null and prey_d < m.girth + KEEPER_GIRTH and prey_d > 0.01:
		var away := m.pos - prey.global_position
		away.y = 0.0
		push += away / prey_d * (m.girth + KEEPER_GIRTH - prey_d)
	# (Half of it this time and half the next: shoved from both sides by turns, it stays put.)
	m.sep = m.sep.lerp((push * 0.6).limit_length(0.22), 0.5)

func _cell(p: Vector3) -> int:
	var c := HordeField.cell_of(p.x, p.z)
	return c.y * HordeField.W + c.x

# What it's after, and which way that is.
func _think(m: Mob, cfg: Dictionary) -> void:
	m.prey = _nearest_fighter(m.pos)
	var prey := m.prey
	var prey_d := Geo.flat_dist(m.pos, prey.global_position) if prey != null else INF
	m.victim = folk.nearest_out(m.pos, INF if m.raider else HordeFolk.GRAB + 1.5) if m.taker and _may_take else -1
	# (With the doors down it's only for those with arms to carry folk off.)
	m.for_kirk = m.raider and prey_d > 3.0 and m.victim < 0 and (not _broken or (m.taker and _inside)) and (kirk == null or _let_up(m))
	var want := Vector3.ZERO
	if m.victim >= 0:
		var at: Vector3 = folk.all[m.victim].pos
		if Geo.flat_dist(at, m.pos) < 6.0 and _clear(m.pos, at):
			want = at - m.pos
			want.y = 0.0
			m.left = int(want.length() * 10.0)
			want = want.normalized()
		else:
			want = field.downhill(field.to_folk, m.pos.x, m.pos.z)
			m.left = field.cost_at(field.to_folk, m.pos.x, m.pos.z)
	elif not m.for_kirk and prey != null and prey_d < STRAIGHT and _clear(m.pos, prey.global_position):
		want = prey.global_position - m.pos
		want.y = 0.0
		want = want.normalized()
		m.left = int(prey_d * 10.0)
	else:
		var way := field.to_kirk
		if not m.for_kirk and prey != null:
			way = field.to_big if m.girth > BULKY and not field.to_big.is_empty() else field.to_keepers
		want = field.downhill(way, m.pos.x, m.pos.z)
		m.left = field.cost_at(way, m.pos.x, m.pos.z)
	# (Turned to it, not snapped round: the way goes from square to square.)
	m.want = want if m.want == Vector3.ZERO or want == Vector3.ZERO else m.want.lerp(want, 0.45).normalized()
	_press(m, prey, prey_d)
	_look_ahead(m, cfg)

## One that's got nowhere for so long (s), out of everybody's sight and this far from any
## keeper (m), has lost its way: the sea has it back, to send up again somewhere else
## (`strays`: what they were; HordeMain puts them in with the next to come).
const LOST_AFTER := 24.0
const LOST_FROM := 13.0
var strays: Array[String] = []

func _lost(m: Mob, delta: float) -> bool:
	if m.carry >= 0 or absf(m.pos.x - m.rest_at.x) + absf(m.pos.z - m.rest_at.z) > 1.2:
		m.rest_at = m.pos
		m.rest_t = 0.0
		return false
	m.rest_t += delta
	if m.rest_t < LOST_AFTER or m.seen > 0 or Geo.flat_dist(m.pos, kirk_point) < 14.0 and m.for_kirk:
		return false
	for f in fighters:
		if is_instance_valid(f) and not f.gone and Geo.flat_dist(f.global_position, m.pos) < LOST_FROM:
			return false
	strays.append(m.kind)
	alive -= 1
	_remove(m)
	return true

func _chase(m: Mob, cfg: Dictionary, delta: float) -> void:
	if _lost(m, delta):
		return
	_knock(m, delta)
	m.attack_cd = maxf(0.0, m.attack_cd - delta)
	m.away_t = maxf(0.0, m.away_t - delta)
	if m.carry >= 0:
		_carry(m, cfg, delta)
		return
	# (Every third tick, in turns.)
	if (m.id + _tick) % 3 == 0:
		_think(m, cfg)
	var prey := m.prey as Fighter if is_instance_valid(m.prey) else null
	if prey != null and prey.down:
		prey = null
	var prey_d := Geo.flat_dist(m.pos, prey.global_position) if prey != null else INF
	# One of the seven within its grasp.
	if m.victim >= 0 and m.reel <= 0.0 and Geo.flat_dist(folk.all[m.victim].pos, m.pos) < HordeFolk.GRAB:
		if folk.can_be_taken(m.victim) and folk.may_take():
			folk.grab(m.victim, m)
			return
	# The kirk door.
	var waited := m.waits
	m.waits = false
	if m.for_kirk or prey == null:
		if kirk != null and Geo.flat_dist(m.pos, kirk_point) < float(cfg["reach"]) + (2.0 if waited else 1.2):
			if _broken:
				# Nothing between it and them.
				if m.taker and _inside and folk.may_take():
					folk.grab_inside(m)
					m.moving = 0.0
				else:
					_wait(m, cfg, delta)
				return
			if m.reel <= 0.0:
				_begin_blow(m, cfg, kirk_point, null)
			return
	# A keeper within reach.
	if prey != null and prey_d < float(cfg["reach"]) + 0.35 and m.attack_cd <= 0.0 and m.reel <= 0.0:
		if cfg.get("bursts", false):
			m.state = Mob.SWELL
			m.t = SWELL_TIME * _slowly()
			if not _play(m, "bloat", _length(m, "bloat") / m.t):
				_play(m, "idle")
			Audio.sfx("groan", m.pos, -4.0, 0.2)
			return
		_begin_blow(m, cfg, prey.global_position, prey)
		return
	_advance(m, cfg, delta, game_pace * hurry)

# At the kirk's broken doors till it's its turn: off to one side, since whatever's bringing one
# of them out comes this way, and there it stands, facing them. (It slid there without moving
# its feet, and at the edge of the place it was off again and back by turns.)
func _wait(m: Mob, cfg: Dictionary, delta: float) -> void:
	var aside := m.pos.x - kirk_point.x
	m.waits = true
	if absf(aside) < (2.0 if m.goes > 0.0 else 1.5):
		m.want = Vector3(signf(aside) if aside != 0.0 else (1.0 if m.id % 2 == 0 else -1.0), 0.0, 0.0)
	else:
		m.want = Vector3.ZERO
		m.yaw = lerp_angle(m.yaw, atan2(aside, m.pos.z - kirk_point.z), 1.0 - exp(-delta * 4.0))
	m.bar = null
	_advance(m, cfg, delta, 0.6 * game_pace)

## How near a keeper with nothing between is gone straight for.
const STRAIGHT := 9.0
## This far into the one in front of it (Mob.ahead, m), it all but stops.
const PULLS_UP := 0.2

# Off with one of the seven, to the nearest water.
func _carry(m: Mob, cfg: Dictionary, delta: float) -> void:
	if field.cost_at(field.to_sea, m.pos.x, m.pos.z) <= 0:
		_over_the_edge(m)
		return
	if (m.id + _tick) % 3 == 0:
		var want := field.downhill(field.to_sea, m.pos.x, m.pos.z)
		m.want = want if m.want == Vector3.ZERO else m.want.lerp(want, 0.45).normalized()
		_press(m, null, INF)
		_look_ahead(m, cfg)
	_advance(m, cfg, delta, CARRY_PACE * game_pace)
	# (Held up in a narrow place by the ones on their way in: in the end it shoulders past.)
	m.jam = m.jam + delta if m.moving < 0.2 and m.reel <= 0.0 else maxf(0.0, m.jam - delta)

# In with them: off the quay in a step, or on down the slope till the water's over it.
func _over_the_edge(m: Mob) -> void:
	m.state = Mob.FLYING
	m.last_open = m.pos
	m.t = 6.0
	m.limp_t = 0.0
	m.fly_t = 0.0
	m.fly = Vector3(m.want.x * 0.4, 0.0, 1.0).normalized() * 2.4
	m.fly_y = 2.2
	m.yaw = atan2(-m.fly.x, -m.fly.z)
	m.kicked = false

## Let go of whoever it has.
func _let_go(m: Mob) -> void:
	if m.carry >= 0:
		var i := m.carry
		m.carry = -1
		folk.drop(i, m.pos if field.is_open(m.pos.x, m.pos.z) else m.last_open)
		if m.state == Mob.FLYING:
			# Off the quay with them already: on it goes without them, the way it was going.
			# (It went back to wherever it was last thrown from. The light caught one as it
			# leapt, and it was in the middle of the town.)
			m.arc = m.pos + Vector3(0.0, 0.5 * float(KINDS[m.kind]["tall"]), 0.0)
			m.touched = false
			m.slaps = 0

# What's built in its way: ahead of its claws, and to either side of what they'd take.
func _look_ahead(m: Mob, cfg: Dictionary) -> void:
	m.bar = null
	if field._built_on <= 0 or m.want == Vector3.ZERO or cfg.get("leaps", false):
		return
	var dir := m.want
	var side := Vector3(-dir.z, 0.0, dir.x) * m.girth * 0.75
	var own := field.built_at(m.pos.x, m.pos.z)
	var reach := maxf(m.radius + 0.35, float(cfg["front"]))
	var near := 0.5
	while near < reach + 0.5:
		var at := m.pos + dir * minf(near, reach)
		for p: Vector3 in [at, at + side, at - side]:
			var b := field.built_at(p.x, p.z)
			if b != null and b != own:
				m.bar = b
				m.bar_at = p
				return
		near += 0.5

## How quickly it's stopped by a blow, or by whoever's in front of it, and how quickly it gets
## going again (shares of its pace a second). (At once, it was: a crab with a Sten going at it
## was at a run and stood still by turns, eight times a second.)
const PULLED_UP := 14.0
const GETS_GOING := 9.0

func _advance(m: Mob, cfg: Dictionary, delta: float, pace: float) -> void:
	var was := m.pos
	var goes := 0.0
	var step := m.sep * minf(1.0, delta * 20.0)
	if m.reel <= 0.0 and m.want != Vector3.ZERO:
		# Something built in the way: tear at it.
		if m.bar != null and is_instance_valid(m.bar):
			if m.attack_cd <= 0.0:
				_begin_blow(m, cfg, m.bar_at, m.bar)
		else:
			# (It pulls up short of whoever's in front of it.)
			goes = (0.45 if m.slow_t > 0.0 else 1.0) * pace * clampf(1.0 - m.ahead / PULLS_UP, 0.1, 1.0)
	m.goes = move_toward(m.goes, goes, delta * (GETS_GOING if goes > m.goes else PULLED_UP))
	step += m.want * m.speed * m.goes * delta
	if step.length_squared() > 0.0000001:
		_move(m, step)
	# How fast it's really going, the way it means to: held up by the ones in front it
	# shuffles, and it doesn't walk on the spot.
	var going := maxf(0.0, (m.pos - was).dot(m.want)) / maxf(delta, 0.0001)
	m.moving = lerpf(m.moving, going, 1.0 - exp(-delta * 9.0))
	if m.want != Vector3.ZERO and m.reel <= 0.0:
		m.yaw = lerp_angle(m.yaw, atan2(-m.want.x, -m.want.z), 1.0 - exp(-delta * (8.0 if frenzy else 4.5)))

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

func _begin_blow(m: Mob, _cfg: Dictionary, at: Vector3, what: Object) -> void:
	m.state = Mob.WINDUP
	m.t = WINDUP * _slowly()
	m.rest_t = 0.0
	m.target = what
	m.target_at = at
	m.moving = 0.0
	var to := at - m.pos
	m.face = atan2(-to.x, -to.z)
	_play_blow(m)

func _play_blow(m: Mob) -> void:
	var clip := "claw" if m.clips.has("claw") else ("strike" if m.clips.has("strike") else ("lunge" if m.clips.has("lunge") else "slam"))
	var hit := float(m.clips.get(clip, {}).get("hit", WINDUP))
	_play(m, clip, clampf(hit / (WINDUP * _slowly()), 0.5, 2.5), 0.06, true)

func _land_blow(m: Mob, cfg: Dictionary) -> void:
	m.attack_cd = 0.25
	var what := m.target
	m.target = null
	var dmg := float(cfg["dmg"]) * _slowly()
	if what == null:
		# The kirk door.
		if kirk != null and Geo.flat_dist(m.pos, kirk_point) < float(cfg["reach"]) + 1.6:
			kirk.take_hit(maxf(2.0, dmg) * float(cfg["wreck"]))
			Audio.sfx("thunk", kirk_point, -6.0, 0.2)
		return
	if not is_instance_valid(what):
		return
	if what is Fighter:
		var f := what as Fighter
		if not f.down and Geo.flat_dist(m.pos, f.global_position) < float(cfg["reach"]) + 0.7:
			f.take_hit(roundi(dmg), m.pos)
		return
	if what.has_method("take_hit"):
		if what is HordeBuild.Built:
			var way: Vector3 = what.at - m.pos
			way.y = 0.0
			what.struck = way.normalized() * (1.0 + 0.7 * float(cfg["wreck"]))
		what.take_hit((dmg if dmg > 0.0 else 10.0 * _slowly()) * float(cfg["wreck"]))

# ---- being hit ----

## How brightly a blow that took this share of its health lights it.
static func lit_by(share: float) -> float:
	return clampf(0.25 + 3.0 * share, 0.25, 1.0)

## A blow on a creature: `dir` the way it's thrown (flat), `by` the keeper's slot (-1:
## no one's), `push` how hard it's shoved (1 a bullet's nudge; 6 a boathook's sweep, or a
## drum going up).
func hurt(m: Mob, dmg: int, dir: Vector3, by: int = -1, push: float = 1.0, quiet: bool = false) -> void:
	var how := by_what
	by_what = ""
	if m.state >= Mob.DYING or not _shows(m):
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
	if flat.length_squared() > 0.0001:
		flat = flat.normalized()
	else:
		push = 0.0
	if not quiet:
		_fx_hit(m, flat, cfg)
	if m.hp <= 0:
		# Far more than enough to kill it, or a drum going up beside it, and it may be blown
		# apart: mostly it's thrown.
		var over := float(dmg) / float(maxi(1, m.max_hp))
		m.blown = randf() < (0.5 if push >= 5.9 and quiet else (0.3 if over >= 2.2 else 0.0))
		_die(m, flat, by, push)
		return
	if push > 0.3:
		_jolt(m, flat, push, float(cfg["weight"]))

# What a blow that doesn't kill it does: rocks it, drives it back, stops it, staggers it,
# takes it off its feet.
func _jolt(m: Mob, flat: Vector3, push: float, w: float) -> void:
	_rock(m, flat, push, w)
	if m.limp != null:
		# Down already: it's kicked along the ground.
		m.limp.push(flat * m.limp.weight() * minf(push * 0.7, 3.0) / w)
		return
	if m.state == Mob.EMERGE:
		if m.wall and (push >= 3.0 or push / w >= 2.0):
			# Off the wall and back where it came from.
			_throw(m, Vector3(flat.x * 0.6, 0.0, 1.0).normalized(), 2.4, 1.0)
		else:
			m.slip = minf(m.slip + 0.05 * push / w, m.rise * 0.4)
		return
	if m.state >= Mob.FLYING:
		return
	m.knock = (m.knock + flat * push * SHOVE / w).limit_length(SHOVE_MOST)
	m.reel = maxf(m.reel, clampf(REEL * push / w, 0.0, REEL_MOST))
	m.shock += push / sqrt(w)
	if push >= FLOORED_BY and w < 2.0 and _limps < MOST_LIMP:
		_let_go(m)
		_throw(m, flat, THROW_SPEED * clampf(push / 4.0, 0.9, 1.5) / sqrt(w), THROW_UP / sqrt(w))
	elif m.shock >= STAGGER_AT and m.state != Mob.SWELL:
		# (Not again at once: it has set itself.)
		m.shock = -1.2 * sqrt(w)
		_let_go(m)
		m.state = Mob.STAGGER
		m.t = STAGGER_TIME
		m.knock = (m.knock + flat * 3.4 / sqrt(w)).limit_length(SHOVE_MOST)
		# It reels back from the blow, coming round to it; or, struck from behind, it's pitched
		# on forward.
		m.pitched = _from_behind(m, flat)
		m.reel_to = atan2(-flat.x, -flat.z) if m.pitched else atan2(flat.x, flat.z)
		_play_stagger(m)
	elif (m.state == Mob.CHASE or m.state == Mob.RECOVER) and m.reel > 0.1:
		if _from_behind(m, flat):
			_play(m, "stagger_fwd", 1.5, 0.07, true)
		else:
			_play(m, "hit", 1.1, 0.07, true)

## How fast one that's reeling comes round to the blow (radians a second): it turned about
## from one frame to the next.
const REEL_TURN := 11.0
## The crab's as broad as a cart: at a man's pace its claw went half a metre in a frame.
const CRAB_TURN := 3.0
const CRAB_ROCKS := 3.5

func _reel_turn(m: Mob) -> float:
	return CRAB_TURN if m.kind == "crab" else REEL_TURN

# Whether a blow going this way took it from behind (and it has a way to show it).
func _from_behind(m: Mob, flat: Vector3) -> bool:
	return -sin(m.yaw) * flat.x - cos(m.yaw) * flat.z > 0.2 and m.clips.has("stagger_fwd")

func _play_stagger(m: Mob) -> void:
	var clip := "stagger_fwd" if m.pitched else "stagger_back"
	# (A crab's claw has a long way to come back.)
	if not _play(m, clip, _length(m, clip) / STAGGER_TIME, 0.16 if m.kind == "crab" else 0.08, true):
		_play(m, "hit", 1.0, 0.08, true)

# Rocked on its feet: its head goes the way the blow went and comes back.
func _rock(m: Mob, flat: Vector3, push: float, w: float) -> void:
	m.lean_v += Vector2(flat.x, flat.z) * minf(ROCK * push / sqrt(w), CRAB_ROCKS if m.kind == "crab" else 9.0)

# ---- off its feet ----

# Its own bones go limp, as it stands, and carry on this way (m/s).
func _slacken(m: Mob, going: Vector3) -> bool:
	if m.limp != null:
		return true
	if _limps >= MOST_LIMP:
		_settle_one()
	if m.skel == null or _limps >= MOST_LIMP or not is_inside_tree():
		return false
	if m.anim != null:
		m.anim.pause()
	m.lean = Vector2.ZERO
	m.lean_v = Vector2.ZERO
	var l := Limp.new()
	if PARTS.has(m.kind):
		l.physics = PARTS[m.kind]
	l.thickness = _size(m) * (1.35 if m.kind == "bloated" else 1.0)
	l.max_speed = 16.0
	l.build(m.skel)
	l.start(going)
	m.limp = l
	m.limp_t = 0.0
	# (From here on it's its bones that go: _place leaves the rest of it where it stood.)
	m.rise = 0.0
	m.slip = 0.0
	m.reel_to = INF
	_limps += 1
	# (It goes a long way from where the model stands.)
	m.mesh.extra_cull_margin = 16.0
	return true

# Room for another limp one: the one that's been dead the longest lies as it lies.
func _settle_one() -> void:
	var oldest: Mob = null
	for m in mobs:
		if m.state == Mob.DYING and m.limp != null and m.limp_t > 0.6 and (oldest == null or m.limp_t > oldest.limp_t):
			oldest = m
	if oldest != null:
		_stiffen(oldest, true)

# Its bones its own again: at once, or lying as it lies (`as_it_is`).
func _stiffen(m: Mob, as_it_is: bool) -> void:
	if m.limp == null:
		return
	if as_it_is:
		if m.anim != null:
			m.anim.pause()
		m.limp.freeze()
	else:
		m.limp.free_parts()
	m.limp = null
	_limps -= 1

# Thrown through the air: its middle goes by the arc, so that the same blow sends it the
# same way every time, and the rest of it goes limp about that.
func _throw(m: Mob, flat: Vector3, speed: float, up: float, over: float = 1.0) -> void:
	m.state = Mob.FLYING
	m.t = 3.2
	m.fly_t = 0.0
	m.moving = 0.0
	m.bowled = {}
	m.last_open = m.pos if field.is_open(m.pos.x, m.pos.z) or m.land == Vector3.ZERO else m.land
	m.touched = false
	m.kicked = false
	m.slaps = 0
	m.knock = Vector3.ZERO
	m.arc = m.pos + Vector3(0.0, 0.5 * float(KINDS[m.kind]["tall"]), 0.0)
	m.fly = flat * speed
	m.fly_y = up
	if _slacken(m, m.fly * 0.7 + Vector3(0.0, up, 0.0)):
		m.arc = m.limp.middle()
		m.limp.flying = true
		m.limp.fling(flat, clampf(speed / 7.0, 0.5, 1.0))
		# Over on its back as it goes, and a little round.
		m.limp.tumble(Vector3.UP.cross(flat) * randf_range(0.9, 2.0) * over + Vector3.UP * randf_range(-0.7, 0.7) + flat * randf_range(-0.6, 0.6))
	else:
		_play(m, "stagger_back", 1.0, 0.05, true)

## A boot in the chest: it leaves the ground. Over the quay's edge is the sea, and that's the
## end of it; on the stones it lies winded and gets up again. Too heavy to lift (a crab), it
## only rocks back. True if it flew.
func kick(m: Mob, dir: Vector3, by: int, power: float = 1.0) -> bool:
	if m.state >= Mob.FLYING or not _shows(m):
		return false
	var cfg: Dictionary = KINDS[m.kind]
	var w := float(cfg["weight"])
	var flat := Vector3(dir.x, 0.0, dir.z).normalized()
	if w >= 5.0:
		hurt(m, KICK_DMG, flat, by, 6.0)
		return false
	_let_go(m)
	m.last_by = by
	m.how = ""
	m.hp = maxi(1, m.hp - KICK_DMG)
	m.flash = 0.8
	Audio.sfx("thunk", m.pos, 2.0, 0.15)
	Audio.sfx("shriek", m.pos, -3.0, 0.3)
	_fx_hit(m, flat, cfg)
	if m.state == Mob.EMERGE and m.wall:
		flat = Vector3(flat.x * 0.5, 0.0, 1.0).normalized()
	_throw(m, flat, KICK_SPEED * power / sqrt(w), KICK_UP * power / sqrt(w), 1.6)
	m.kicked = true
	return true

func _fly(m: Mob, delta: float) -> void:
	m.t -= delta
	m.fly_t += delta
	if m.carry >= 0:
		_plunge_with(m, delta)
		return
	var sea := Terrain.SEA_LEVEL
	if m.limp != null:
		m.limp.step(delta)
		m.limp_t += delta
	var c := m.limp.middle() if m.limp != null else m.arc
	if not m.touched:
		m.fly_y -= (KICK_FALL if m.kicked else THROW_FALL) * delta
		var to := m.arc + Vector3(m.fly.x, m.fly_y, m.fly.z) * delta
		var open_there := field.is_open(to.x, to.z)
		var floor_y := field.height(to.x, to.z) if open_there else Terrain.height_at(to.x, to.z)
		if not open_there and floor_y > sea + 0.3 and HarbourMap._blocked(to.x, to.z):
			# Into a wall: it slaps against it and drops.
			m.fly = -m.fly * 0.2
			to = m.arc
			Audio.sfx("thunk", c, 0.0, 0.2)
		var boat: Node3D = _boat_at(to) if m.slaps < 6 else null
		if boat != null:
			_off_boat(m, boat, c)
			to = m.arc
		m.arc = to
		if open_there:
			m.last_open = Vector3(to.x, floor_y, to.z)
		if m.limp != null:
			# Its middle kept to the arc; the rest of it swings about that as it will.
			var v := Vector3(m.fly.x, m.fly_y, m.fly.z) + (m.arc - c) * 9.0
			m.limp.steer(v, 0.6)
		if m.arc.y < sea - 0.2 or c.y < sea - 0.3:
			_sink(m, m.arc)
			return
		m.pos = Vector3(m.arc.x, m.last_open.y, m.arc.z)
		if m.kicked:
			_bowl(m, m.arc)
		if m.fly_y < 0.0 and m.arc.y <= floor_y + (0.3 if m.limp != null else 0.1) and floor_y >= sea - 0.2:
			# Down: it slides a little and lies.
			m.touched = true
			m.fly_t = 0.0
			Audio.sfx("thunk", m.arc, -1.0 if m.kicked else -5.0, 0.2)
			if m.limp != null:
				m.limp.flying = false
				m.limp.steer(m.limp.going() * Vector3(0.45, 0.2, 0.45))
		return
	if c.y < sea - 0.3:
		_sink(m, c)
		return
	if m.fly_t > 0.35 or m.limp == null or m.t <= 0.0:
		_land(m, c)

# How high a body lies on a boat, in her own frame: over her rail, and on her wheelhouse.
const ON_DECK := 1.35
const ON_HOUSE := 2.75
# How long one that's come down on her is in the air again, on its way over her rail (s).
const HOP_OFF := 0.40

# The boat this point's inside, if it is, or none.
func _boat_at(p: Vector3) -> Node3D:
	for h: Node3D in hulls:
		var q := h.to_local(p)
		if q.y < _boat_top(q):
			return h
	return null

# How high she stands there, in her own frame (she lies along z, bow to -z).
func _boat_top(q: Vector3) -> float:
	var along := absf(q.z) / (HarbourProps.BOAT_LEN * 0.5)
	if along >= 1.0 or absf(q.x) > HarbourProps.BOAT_BEAM * 0.5 * (1.0 - pow(along, 2.5)) + 0.2:
		return -INF
	return ON_HOUSE if absf(q.x) < 0.95 and absf(q.z + HarbourProps.BOAT_LEN * 0.17) < 1.0 else ON_DECK

# Into a boat. Against her side, or her wheelhouse's, it's thrown back with a crunch and
# goes down beside her; come down on top of her it thumps, and bounces over her rail. It
# never goes through her.
func _off_boat(m: Mob, boat: Node3D, c: Vector3) -> void:
	m.slaps += 1
	var was := boat.to_local(m.arc)
	var on := boat.global_basis.inverse() * m.fly
	if _boat_top(was) > -INF:
		# (Over the nearer rail; from right amidships, whichever way it was going.)
		var side := signf(was.x) if absf(was.x) > 0.25 else (signf(on.x) if on.x != 0.0 else 1.0)
		var clear := HarbourProps.BOAT_BEAM * 0.5 + 0.55 - absf(was.x) if signf(was.x) == side else HarbourProps.BOAT_BEAM * 0.5 + 0.55 + absf(was.x)
		m.fly = boat.global_basis * Vector3(side * clear / HOP_OFF, 0.0, on.z * 0.25)
		m.fly_y = 0.5 * (KICK_FALL if m.kicked else THROW_FALL) * HOP_OFF
	else:
		m.fly = -m.fly.normalized() * 3.0
		m.fly_y = clampf(m.fly_y, -1.0, 1.6)
	Audio.sfx("thunk", c, 4.0, 0.15)
	Audio.sfx("creak", c, -4.0, 0.2)
	if m.slaps <= 2:
		FX.splinters(get_parent(), c)
		Feel.shake(0.25, c)

# What it flies through goes over like skittles.
func _bowl(m: Mob, at: Vector3) -> void:
	if at.y - field.height(at.x, at.z) > 1.8:
		return
	for o: Mob in _near(at):
		if o == m or o.state >= Mob.FLYING or m.bowled.has(o) or not _shows(o) or Geo.flat_dist(o.pos, at) > 0.9 + o.radius:
			continue
		m.bowled[o] = true
		if m.bowled.size() == 5 and m.last_by >= 0:
			Achievements.earn("SKITTLES")
		hurt(o, BOWL_DMG, m.fly + (o.pos - at) * 2.0, m.last_by, 3.6)

func _land(m: Mob, c: Vector3) -> void:
	m.pos = Vector3(c.x, 0.0, c.z)
	if not field.is_open(m.pos.x, m.pos.z):
		m.pos = m.last_open
	m.pos.y = field.height(m.pos.x, m.pos.z)
	if m.kicked:
		m.hp -= KICK_LAND_DMG
		if m.hp <= 0:
			_die(m, m.fly.normalized(), m.last_by, 0.0)
			return
	m.state = Mob.DOWN
	m.rise = 0.0
	m.t = KICK_DOWN_TIME if m.kicked else THROW_DOWN_TIME * _slowly()
	if m.limp == null:
		# (Too many limp already: it only fell back a step.)
		m.body.rotation.x = 0.0
		m.state = Mob.CHASE

# Lying where it fell, till it has its wind; then up, off its back or its face.
func _lie(m: Mob, delta: float) -> void:
	m.t -= delta
	if m.limp != null:
		m.limp.step(delta)
		m.limp_t += delta
		if m.rise <= 0.0:
			var c := m.limp.middle()
			if c.y < Terrain.SEA_LEVEL - 0.3:
				_sink(m, c)
				return
			if field.is_open(c.x, c.z):
				m.pos = Vector3(c.x, field.height(c.x, c.z), c.z)
		elif m.rise < 1.0:
			# (Its bones its own again, a little at a time.)
			m.rise = minf(1.0, m.rise + delta / TO_CLIP)
			m.limp.up = smoothstep(0.0, 1.0, m.rise)
			if m.rise >= 1.0:
				_stiffen(m, false)
	if m.t > 0.0:
		return
	if m.rise <= 0.0:
		_get_up(m)
	else:
		_stiffen(m, false)
		m.state = Mob.CHASE

func _get_up(m: Mob) -> void:
	m.rise = 0.01
	var plan := m.limp.rising(m.clips, _size(m)) if m.limp != null else {}
	if plan.is_empty():
		# No clip for it: it gathers itself, facing how it lies.
		if m.limp != null:
			var f := m.limp.faces()
			m.yaw = atan2(-f.x, -f.z)
		m.t = TO_CLIP + 0.15
		_play(m, "idle", 1.0, 0.0, true)
	else:
		var root: Vector3 = plan["root"]
		var d: Vector3 = plan["facing"]
		m.pos = Vector3(root.x, 0.0, root.z)
		m.yaw = atan2(-d.x, -d.z)
		var rate := 1.0 if not frenzy else 1.7
		_play(m, plan["clip"], rate, 0.0, true)
		m.t = _length(m, plan["clip"]) / rate - 0.1
	if not field.is_open(m.pos.x, m.pos.z):
		var o := field.nearest_open(Vector2(m.pos.x, m.pos.z))
		var p := HordeField.centre(o.x, o.y)
		m.pos = Vector3(p.x, 0.0, p.y)
	m.pos.y = field.height(m.pos.x, m.pos.z)
	m.want = Vector3.ZERO
	m.trod = m.pos.y
	m.step = 0.0
	_place(m, 0.0)
	if m.limp != null:
		m.limp.moved()

# Over the edge and under: a splash, and that's all.
func _sink(m: Mob, at: Vector3) -> void:
	_stiffen(m, false)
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

# Off the quay with one of the seven: out, down, and under with them.
func _plunge_with(m: Mob, delta: float) -> void:
	if field.reach_at(m.pos.x, m.pos.z) == null or field.reach_at(m.pos.x, m.pos.z).wall:
		m.fly_y -= 13.0 * delta
	else:
		# Down the slope, wading.
		m.fly = Vector3(0.0, 0.0, 1.0) * m.speed * CARRY_PACE
		m.fly_y = 0.0
	m.pos.x += m.fly.x * delta
	m.pos.z += m.fly.z * delta
	var ground := Terrain.height_at(m.pos.x, m.pos.z)
	m.pos.y = maxf(ground, m.pos.y + m.fly_y * delta) if m.fly_y != 0.0 else ground
	m.moving = Vector2(m.fly.x, m.fly.z).length()
	if m.pos.y < Terrain.SEA_LEVEL - (0.5 if m.fly_y != 0.0 else 0.9) or m.t <= 0.0:
		var i := m.carry
		m.carry = -1
		FX.plunge(get_parent(), Vector3(m.pos.x, Terrain.SEA_LEVEL, m.pos.z))
		Audio.sfx("splash", m.pos, 3.0, 0.2)
		folk.drown(i)
		# It goes under with them.
		alive -= 1
		_remove(m)

func set_alight(m: Mob, seconds: float, by: int) -> void:
	m.burning = maxf(m.burning, seconds)
	m.burn_by = by

func slow(m: Mob, seconds: float) -> void:
	m.slow_t = maxf(m.slow_t, seconds)

# ---- dying ----

func _die(m: Mob, dir: Vector3, by: int, push: float = 1.0) -> void:
	var was := m.state
	var at := m.pos
	# (On its way off the quay on its own two feet, with one of the seven.)
	var leaps := was == Mob.FLYING and m.limp == null
	if was == Mob.FLYING and not field.is_open(m.pos.x, m.pos.z):
		m.pos = m.last_open
	_let_go(m)
	var cfg: Dictionary = KINDS[m.kind]
	m.state = Mob.DYING
	m.t = CORPSE_TIME * randf_range(0.8, 1.2)
	m.hp = 0
	alive -= 1
	kills += 1
	m.moving = 0.0
	m.death_dir = dir
	m.death_push = push
	if cfg.get("bursts", false):
		_burst(m, by)
		m.t = 0.0
		killed.emit(m, by)
		_remove(m)
		return
	# (Told before it falls: what the light has done for goes up in steam, and there's
	# nothing to fall.)
	if was == Mob.EMERGE:
		m.pos = m.land
	killed.emit(m, by)
	if was == Mob.EMERGE or leaps:
		m.pos = at
	_fall(m, dir, push, was == Mob.EMERGE and m.wall or leaps and m.fly_y != 0.0)
	Audio.sfx("pop" if m.kind == "squid" or m.blown else "hit", m.pos, -6.0, 0.3)
	# They don't go quietly.
	if randf() < 0.4:
		Audio.sfx("shriek", m.pos, -7.0, 0.4)

# The body: thrown from the blow, its bones gone limp; or over on its back, as its clip has
# it, when enough of them are limp already.
func _fall(m: Mob, dir: Vector3, push: float, off_wall: bool = false) -> void:
	if m.blown:
		# Nothing left to fall over.
		_stiffen(m, false)
		m.t = minf(m.t, 0.08)
		m.fade = 1.0
		Audio.sfx("burst", m.pos, -9.0, 0.35)
		return
	var w := float(KINDS[m.kind]["weight"])
	var go := Vector3.ZERO
	if off_wall:
		go = Vector3(dir.x * 0.6, 0.35, 1.0) * 2.2
	elif dir != Vector3.ZERO and push > 0.0:
		go = (dir * clampf(1.5 + push * 0.9, 1.5, 7.0) + Vector3(0.0, clampf(0.7 + push * 0.42, 0.7, 3.4), 0.0)) / sqrt(w)
	if m.limp != null and m.rise > 0.0:
		# Half up again: it goes limp from just where it's got to. (It was half limp still, with
		# its getting up still running: shot at that moment, it got up dead.)
		_stiffen(m, true)
		m.rise = 0.0
	if m.limp != null:
		# In the air or on the ground already.
		m.limp.push(go * m.limp.weight() * 0.6)
		return
	if go == Vector3.ZERO:
		# Nothing struck it (fire, the light, a spike in the foot): its own way carries it on,
		# and over on its face. It went straight down, as if the quay had swallowed it.
		var on := Vector3(-sin(m.yaw), 0.0, -cos(m.yaw))
		if _slacken(m, on * randf_range(1.2, 1.9) / sqrt(w)):
			if m.limp.physics == Limp.HUMANOID:
				m.limp.tumble(Vector3.UP.cross(on) * randf_range(1.0, 1.7) + Vector3.UP * randf_range(-0.5, 0.5))
			return
	elif _slacken(m, go * 0.55):
		m.limp.push(go * m.limp.weight() * 0.45)
		if push >= 3.0:
			m.limp.fling(dir, clampf(push / 6.0, 0.4, 1.0))
			m.limp.tumble(Vector3.UP.cross(dir) * randf_range(0.8, 1.8))
		return
	if off_wall:
		# Off it, backwards, and into the water.
		m.drops = true
		m.fly = go
		m.fly_y = go.y
		return
	m.reel_to = m.yaw
	var front := false
	if dir != Vector3.ZERO:
		m.knock += dir * (1.8 + push * 0.7) / w
		front = -sin(m.yaw) * dir.x - cos(m.yaw) * dir.z > 0.2 and m.clips.has("die_front")
		m.reel_to = atan2(-dir.x, -dir.z) if front else atan2(dir.x, dir.z)
	if not _play(m, "die_front" if front else "die_back", 1.0, 0.1, true):
		_play(m, "stagger_back", 1.4, 0.1, true)
	m.toppling = not m.clips.has("die_back")

# Dead: it comes to rest, lies there a while, and goes to slime.
func _lie_dead(m: Mob, delta: float) -> void:
	m.t -= delta
	if m.limp != null:
		m.limp.step(delta)
		m.limp_t += delta
		var c := m.limp.middle()
		if c.y < Terrain.SEA_LEVEL - 0.3:
			FX.plunge(get_parent(), Vector3(c.x, Terrain.SEA_LEVEL, c.z))
			Audio.sfx("splash", c, 1.0, 0.2)
			_remove(m)
			return
		if m.limp.settled() or m.limp_t > 3.0:
			_stiffen(m, true)
	elif m.drops:
		_drop_off_wall(m, delta)
		return
	else:
		if m.limp_t <= 0.0 and not m.blown:
			m.yaw = rotate_toward(m.yaw, m.reel_to, _reel_turn(m) * delta)
		_knock(m, delta)
	if m.t <= FADE_TIME:
		m.fade = clampf(1.0 - m.t / FADE_TIME, m.fade, 1.0)
	if m.t <= 0.0:
		_remove(m)

# Killed on its way up the wall, with too many limp already: it peels off it and goes under.
func _drop_off_wall(m: Mob, delta: float) -> void:
	m.fly_y -= THROW_FALL * delta
	m.pos += Vector3(m.fly.x, m.fly_y, m.fly.z) * delta
	if is_instance_valid(m.body):
		m.body.global_position += Vector3(m.fly.x, m.fly_y, m.fly.z) * delta
		m.body.rotate_object_local(Vector3.RIGHT, 2.4 * delta)
	if m.pos.y < Terrain.SEA_LEVEL - 0.9 or m.t <= 0.0:
		FX.plunge(get_parent(), Vector3(m.pos.x, Terrain.SEA_LEVEL, m.pos.z))
		Audio.sfx("splash", m.pos, 1.0, 0.2)
		_remove(m)

func _burst(m: Mob, by: int) -> void:
	var at := m.pos + Vector3(0.0, 0.8, 0.0)
	FX.burst(get_parent(), at, false)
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
	return m.state < Mob.DYING and (m.state != Mob.EMERGE or _shows(m))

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

## How quickly one that's been rocked on its feet comes back, and how much it sways about it.
const SPRING := 13.0
const SPRING_DAMP := 0.5
## How fast one fills in the light once it's done for (of itself, a second); and how quickly
## one's up a kerb, or down it (the share of the way left, a second).
const FILLS := 5.0
const STEPS := 15.0

func _place(m: Mob, delta: float) -> void:
	if m.size0 <= 0.0:
		m.size0 = m.body.scale.x
	var size := m.size0
	# How far it leans from the blow it has had.
	if m.lean != Vector2.ZERO or m.lean_v != Vector2.ZERO:
		m.lean_v += (-m.lean * SPRING * SPRING - m.lean_v * 2.0 * SPRING_DAMP * SPRING) * minf(delta, 0.03)
		m.lean = (m.lean + m.lean_v * minf(delta, 0.03)).limit_length(ROCK_MOST)
		if m.lean.length() < 0.002 and m.lean_v.length() < 0.05:
			m.lean = Vector2.ZERO
			m.lean_v = Vector2.ZERO
	var at := m.pos
	var quakes := Vector2.ZERO
	if m.swell > 0.0 or m.swelled > 0.0:
		# Cooking in the light: it shakes, and swells before it goes. (Fills, that is: it was a
		# quarter as big again from one frame to the next.)
		m.swelled = move_toward(m.swelled, m.swell, delta * FILLS)
		size *= 1.0 + 0.24 * m.swelled * m.swelled
		# (From the feet up, and they stay where they are. The whole of it was somewhere else
		# every frame, like a thing on a string.)
		m.shudder += delta
		quakes = Vector2(sin(m.shudder * 67.0 + float(m.id)), sin(m.shudder * 53.0 + float(m.id) * 2.1)) * (0.012 * minf(m.swelled * 5.0, 1.0) + 0.038 * m.swelled)
		m.swell = maxf(0.0, m.swell - delta * 2.0)
	if m.state == Mob.SWELL:
		size *= 1.0 + 0.35 * clampf(1.0 - m.t / (SWELL_TIME * _slowly()), 0.0, 1.0)
	if m.limp != null and m.rise <= 0.0 or m.state == Mob.DYING and m.limp == null and (m.limp_t > 0.0 or m.drops):
		# Limp, or lying as it fell: it's its bones that go, not where it stands.
		pass
	elif m.state == Mob.EMERGE and m.wall:
		# (Where _climb has it.)
		if m.lean != Vector2.ZERO:
			m.body.position.z += absf(m.lean.y) * 0.15
	else:
		if m.state == Mob.FLYING and m.carry < 0:
			at.y = m.arc.y - 0.5 * float(KINDS[m.kind]["tall"])
		else:
			# Up a kerb, or down off the edge of the paving: it takes the step.
			var by := m.pos.y - m.trod
			if absf(by) > 0.05 and absf(by) < 0.5:
				m.step -= by
			m.step *= exp(-delta * STEPS)
			at.y += m.step
		m.trod = m.pos.y
		var b := Basis(Vector3.UP, m.yaw)
		if m.state == Mob.DYING and m.toppling:
			m.cook = move_toward(m.cook, PI * 0.47, delta * 7.0)
			b = b * Basis(Vector3.RIGHT, m.cook)
		var lean := m.lean + quakes
		var l := lean.length()
		if l > 0.001:
			# About its feet, its head going the way of the blow.
			b = Basis(Vector3(lean.y, 0.0, -lean.x) / l, l) * b
		m.body.transform = Transform3D(b.scaled(Vector3.ONE * size), at)
	if m.state == Mob.CHASE and m.reel <= 0.0:
		_gait(m)
	elif m.state == Mob.FLYING and m.carry >= 0:
		_gait(m)
	elif m.state == Mob.DYING and m.eyes_t < CharacterRig.EYES_OUT:
		# The light goes out of its eyes: that one won't be getting up.
		m.eyes_t += delta
		var lit := CharacterRig.eyes_lit(m.eyes_t)
		for e: MeshInstance3D in m.eyes:
			e.visible = lit
	if m.mesh != null:
		if m.flash != m.shown_flash:
			m.shown_flash = m.flash
			m.mesh.set_instance_shader_parameter("flash", m.flash)
		m.heat = move_toward(m.heat, 1.0 if m.burning > 0.0 else 0.0, delta * (1.8 if m.burning > 0.0 else 0.7))
		if absf(m.heat - m.shown_heat) > 0.04 or (m.heat != m.shown_heat and (m.heat == 0.0 or m.heat == 1.0)):
			m.shown_heat = m.heat
			m.mesh.set_instance_shader_parameter("burn", m.heat)
		var tight := 1.0 - m.t / (SWELL_TIME * _slowly()) if m.state == Mob.SWELL else m.swelled
		if absf(tight - m.shown_swell) > 0.03 or (tight != m.shown_swell and (tight <= 0.0 or tight >= 1.0)):
			m.shown_swell = tight
			m.mesh.set_instance_shader_parameter("swell", tight)
		if m.fade != m.shown_fade:
			m.shown_fade = m.fade
			m.mesh.set_instance_shader_parameter("fade", m.fade)

## How much faster than its own pace a walk is still a walk.
const WALK_ON := 1.6

# Walking or running, by how fast it's really going, its feet keeping to the ground.
func _gait(m: Mob) -> void:
	if m.moving < 0.18:
		if m.clip != "idle" or m.anim == null or not m.anim.is_playing():
			_play(m, "idle", 1.0, 0.3)
		return
	var clip := "walk"
	var walk: Dictionary = m.clips.get("walk", {})
	var size := m.size0 if m.size0 > 0.0 else 1.0
	if m.moving > float(walk.get("speed", 1.0)) * size * (WALK_ON if m.clip != "run" else WALK_ON * 0.85) and m.clips.has("run"):
		clip = "run"
	var how: Dictionary = m.clips.get(clip, {})
	# (A cycle takes so long at its own pace: `period`.)
	var rate := m.moving / maxf(0.2, float(how.get("speed", 1.0)) * size) * float(how.get("length", 1.0)) / maxf(0.2, float(how.get("period", 1.0)))
	_play(m, clip, clampf(rate, 0.35, 5.0), 0.25)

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

const SNAP_BYTES := 10

## Every creature in 10 bytes: id (2), x and z in centimetres (2 + 2), heading (1), state
## and flags (1), kind and how much of it is left (1), and one more (1) that goes by the
## state: how far ashore it is, how high it's flying, whether it's getting up or was struck
## from behind, which way and how hard it was thrown as it died.
func snap() -> PackedByteArray:
	var kinds := KINDS.keys()
	var out := PackedByteArray()
	out.resize(mobs.size() * SNAP_BYTES)
	var o := 0
	for m in mobs:
		# (The dead once: each machine lays out its own.)
		if m.state == Mob.DYING and m.t < CORPSE_TIME * 0.8 - 1.0 and not m.blown:
			continue
		out.encode_u16(o, m.id & 0xFFFF)
		out.encode_s16(o + 2, clampi(roundi(m.pos.x * 100.0), -32767, 32767))
		out.encode_s16(o + 4, clampi(roundi(m.pos.z * 100.0), -32767, 32767))
		out.encode_u8(o + 6, int(fposmod(m.yaw, TAU) / TAU * 255.0))
		out.encode_u8(o + 7, m.state | (0x20 if m.blown else 0) | (0x40 if m.burning > 0.0 else 0) | (0x80 if m.moving > 0.2 else 0))
		out.encode_u8(o + 8, kinds.find(m.kind) | (clampi(int(8.0 * float(m.hp) / float(m.max_hp)), 0, 7) << 4))
		var more := 0
		match m.state:
			Mob.EMERGE:
				more = int(m.rise * 255.0)
			Mob.FLYING:
				more = clampi(int((m.arc.y + 3.0) * 20.0), 0, 255)
			Mob.DOWN:
				more = 1 if m.rise > 0.0 else 0
			Mob.STAGGER:
				more = 1 if m.pitched else 0
			Mob.DYING:
				more = (int(fposmod(atan2(m.death_dir.x, m.death_dir.z), TAU) / TAU * 16.0) & 0x0F) | (clampi(int(m.death_push * 2.0), 0, 15) << 4)
		out.encode_u8(o + 9, more)
		o += SNAP_BYTES
	out.resize(o)
	return out

func apply_snap(data: PackedByteArray) -> void:
	var kinds := KINDS.keys()
	var seen := {}
	var o := 0
	while o + SNAP_BYTES <= data.size():
		var id := data.decode_u16(o)
		var x := float(data.decode_s16(o + 2)) / 100.0
		var z := float(data.decode_s16(o + 4)) / 100.0
		var yaw := float(data.decode_u8(o + 6)) / 255.0 * TAU
		var st := data.decode_u8(o + 7)
		var kb := data.decode_u8(o + 8)
		var more := data.decode_u8(o + 9)
		o += SNAP_BYTES
		seen[id] = true
		var state := st & 0x0F
		var m: Mob = _by_id.get(id)
		if m == null:
			if state >= Mob.DYING:
				continue
			m = Mob.new()
			m.id = id
			m.kind = kinds[kb & 0x0F]
			_fit(m)
			m.pos = Vector3(x, field.height(x, z), z)
			m.yaw = yaw
			m.state = state
			if state == Mob.EMERGE:
				_meet(m, x, z, float(more) / 255.0)
			_add(m)
		m.net_pos = Vector3(x, field.height(x, z), z)
		m.net_yaw = yaw
		m.net_more = more
		m.burning = 1.0 if st & 0x40 else 0.0
		m.moving = m.speed if st & 0x80 else 0.0
		m.blown = st & 0x20 != 0
		var hp8 := kb >> 4
		if hp8 < m.net_hp:
			var share := float(m.net_hp - hp8) / 15.0
			m.flash = maxf(m.flash, lit_by(share))
			# Rocked by it, here as there (away from whoever's nearest: near enough).
			var from := _nearest_fighter(m.pos)
			if from != null and state < Mob.FLYING:
				var d := m.pos - from.global_position
				_rock(m, Vector3(d.x, 0.0, d.z).normalized(), clampf(share * 6.0, 0.6, 4.0), float(KINDS[m.kind]["weight"]))
		m.net_hp = hp8
		if state != m.state:
			_puppet_state(m, state)
	for m: Mob in mobs.duplicate():
		if not seen.has(m.id) and m.state < Mob.DYING:
			# Gone without a word (a Bloated's burst, one kicked into the sea): the host's
			# effects cover it.
			alive -= 1
			_remove(m)

# One seen for the first time, on its way up: which stretch of the shore it's on.
func _meet(m: Mob, x: float, z: float, k: float) -> void:
	var r := field.reach_at(x, z)
	m.wall = r != null and r.wall
	m.land = Vector3(x, 0.0, r.top if r != null else z)
	m.land.y = field.height(m.land.x, m.land.z)
	_time_rise(m)
	m.rise = k

func _puppet_state(m: Mob, state: int) -> void:
	var was := m.state
	m.state = state
	if was == Mob.FLYING or was == Mob.DOWN:
		if state < Mob.FLYING:
			_stiffen(m, false)
	m.rise = 0.0
	match state:
		Mob.WINDUP:
			_play_blow(m)
		Mob.SWELL:
			m.t = SWELL_TIME * _slowly()
			_play(m, "bloat", _length(m, "bloat") / m.t)
		Mob.STAGGER:
			m.t = STAGGER_TIME
			m.pitched = m.net_more == 1
			_play_stagger(m)
		Mob.FLYING:
			if m.carry < 0 and not _carrying(m):
				_slacken(m, Vector3(0.0, 1.5, 0.0))
		Mob.DOWN:
			m.t = 9.0
		Mob.DYING:
			if was < Mob.DYING:
				alive -= 1
				kills += 1
			m.t = CORPSE_TIME * randf_range(0.8, 1.2)
			var a := float(m.net_more & 0x0F) / 16.0 * TAU
			m.death_push = float(m.net_more >> 4) * 0.5
			m.death_dir = Vector3(sin(a), 0.0, cos(a)) if m.death_push > 0.0 else Vector3.ZERO
			killed.emit(m, -1)
			_fall(m, m.death_dir, m.death_push, was == Mob.EMERGE and m.wall)

# Whether the host has it down as having one of the seven.
func _carrying(m: Mob) -> bool:
	return folk != null and folk.carried_by(m.id) >= 0

func _show_puppets(delta: float) -> void:
	_tick += 1
	_rehash()
	_watch()
	for m: Mob in mobs.duplicate():
		m.flash = maxf(0.0, m.flash - delta * 7.0)
		match m.state:
			Mob.EMERGE:
				_rise(m, delta)
				# (Kept near where the host has it.)
				m.rise = clampf(lerpf(m.rise, float(m.net_more) / 255.0, delta * 3.0), 0.0, 1.0)
				if is_instance_valid(m.body):
					_place(m, delta)
				continue
			Mob.FLYING:
				_puppet_flight(m, delta)
			Mob.DOWN:
				_puppet_down(m, delta)
			Mob.DYING:
				_lie_dead(m, delta)
				if is_instance_valid(m.body) and _by_id.has(m.id):
					_place(m, delta)
				continue
		m.pos = m.pos.lerp(m.net_pos, 1.0 - exp(-delta * 14.0))
		m.yaw = lerp_angle(m.yaw, m.net_yaw, 1.0 - exp(-delta * 12.0))
		if m.state == Mob.SWELL or m.state == Mob.STAGGER:
			m.t = maxf(0.0, m.t - delta)
		_place(m, delta)
	_clear_the_dead()
	_animate(delta)

# Thrown, on the host: its middle's drawn along to where it is there.
func _puppet_flight(m: Mob, delta: float) -> void:
	m.arc = Vector3(m.net_pos.x, float(m.net_more) / 20.0 - 3.0, m.net_pos.z)
	if m.limp == null:
		return
	m.limp.step(delta)
	m.limp_t += delta
	m.limp.steer(((m.arc - m.limp.middle()) * 9.0).limit_length(15.0), 0.6)

func _puppet_down(m: Mob, delta: float) -> void:
	if m.limp == null:
		return
	m.limp.step(delta)
	m.limp_t += delta
	if m.rise <= 0.0:
		if m.net_more > 0:
			_get_up(m)
	else:
		m.rise = minf(1.0, m.rise + delta / TO_CLIP)
		m.limp.up = smoothstep(0.0, 1.0, m.rise)
		if m.rise >= 1.0:
			_stiffen(m, false)
