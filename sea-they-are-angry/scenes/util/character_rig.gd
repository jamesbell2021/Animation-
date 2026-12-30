class_name CharacterRig
extends Node3D
## A rigged character from art/characters (built by art/source/characters/build_characters.py).
## It plays the clips baked into its GLB (art/source/characters/animate.py): the owner says
## how fast it is moving (locomote), what it is busy with (activity: hammering, climbing)
## and fires one-off actions (shot: a swing, a flinch, getting up). Small code layers go
## on top (layer: a claw raised for a slam). It can turn into a ragdoll: on a hard hit or
## a fall the bones go over to physics, and it gets back up with a get-up clip that
## starts from where the body lies.
##
## Poses are given as rotations about the model's own axes, so a script can say "swing
## the right thigh forward" without knowing how each bone is rolled. Model space: +Y up,
## the character faces +Z here (this node turns it round to face -Z, the game's forward),
## its left is +X.

signal got_up

## How far outside its bones a body's looked for when it's worked out what there is to draw
## (m). The engine goes by where the bones are, a ragdoll's too: with the eight metres this
## was, everybody in the place was drawn six times over for every lamp that throws a shadow.
const SPARE := 0.3

const DIR := "res://art/characters/%s.glb"
const GET_UP_TIME := 0.55
## How long the limp body takes to blend into the first frames of a get-up clip.
const RAG_TO_CLIP := 0.3
const LOCO := ["walk", "run", "sprint"]
## How much faster than its own pace a walk is still a walk.
const WALK_ON := 1.45
const TURNS := ["turn_l", "turn_r"]
const UPPER_SHOTS := ["swing", "swing2", "swing3", "fire", "flare", "hit", "strike", "throw"]
const FULL_SHOTS := ["getup_back", "getup_front", "lunge", "stagger_back", "stagger_fwd", "slam", "roll", "kick", "claw", "die_back", "die_front", "emerge"]
const GET_UPS := ["getup_back", "getup_front"]
# The rig's own space against the model's (the model is turned round to face -Z).
const TURN := Quaternion(Vector3.UP, PI)
const NOT_ACTIVITIES := ["idle", "walk", "run", "sprint", "turn_l", "turn_r", "run_back", "strafe_l", "strafe_r", "aim"]
const UPPER_BONES := ["spine", "chest", "neck", "head", "upper_arm", "forearm", "hand", "fingers", "thumb"]
# Turning on the spot: below this (rad/s) it just stands; by TURN_FULL it steps round.
const TURN_FROM := 0.5
const TURN_FULL := 1.6
# A body without stepping clips (the Crab, the Squid) shuffles round on its walk, as if
# walking this many metres for every radian it turns.
const TURN_SCUTTLE := 0.3
# Blends in and out of actions follow this curve (slow in, slow out), not a straight line.
static var _ease_curve: Curve
var skeleton: Skeleton3D
var mesh: MeshInstance3D
var material: StandardMaterial3D
## What it's made of when it goes limp (Limp): its parts, what a unit of weight is, how
## thick they are beside a keeper's, and the fastest it may be sent.
var physics := Limp.HUMANOID
var mass := 2.5
var max_speed := Limp.MAX_SPEED
var thickness := 1.0
var _rest := {}
var _rest_global := {}
var _limp: Limp
var _getting_up := false
var _ragdoll := false
## Named points from the model's build (eyes, mouth), in this rig's space.
var markers := {}
## The clips in the model and what animate.py says about them (loop, length, period, speed).
var clips := {}
var tree: AnimationTree
var _loco: Array[String] = []
# Each of those clips' own speed (m/s), and how long its cycle is.
var _loco_speed := PackedFloat32Array()
var _loco_period := PackedFloat32Array()
var _clip_rate := 1.0
var _activities: Array[String] = []
var _speed := 0.0
## Play the walk and run backwards (backing away from what the keeper faces).
var reverse := false
## Which way the body is moving against the way it faces: (0, 1) forward, (0, -1)
## backing away, (1, 0) to its right. Used when the model has run_back and the strafes
## (the fast game's keepers face where they aim, whichever way they run).
var move_dir := Vector2(0.0, 1.0)
var _dir2d := false
var _shown_dir := Vector2(0.0, 1.0)
var _blend := 0.0
var _move := 0.0
var _busy := 0.0
var _busy_want := 0.0
var _turns := false
var _turn_side := ""
var _turn_w := 0.0
var _turn_rate := 0.0
var _turn_last := INF
var _activity := ""
var _act_speed := 1.0
# The one the tree's on, whether or not it shows.
var _picked := ""
var _layers := {}
# A ragdoll waiting on a reaction: the blow shows first, then the body goes.
var _rag_wait := -1.0
var _rising: Tween
var _rag_impulse := Vector3.ZERO
var _rag_bone := "chest"
# Leaning into turns and speed changes, and the head turning to look.
var _last_pos := Vector3.INF
var _last_yaw := 0.0
var _vel := Vector3.ZERO
var _accel := Vector3.ZERO
var _yaw_rate := 0.0
var _lean := Vector2.ZERO
var _look_at := Vector3.INF
var _look := Vector2.ZERO
var _look_weight := 0.0

## Which model it is ("callum_keeper"), and the one it has changed into, if it has
## (Outfits.wear: "gansey_callum_keeper").
var model := ""
var worn := ""

## Load a character by name; null when the model is missing (callers keep their fallback).
static func create(model: String) -> CharacterRig:
	var path := DIR % model
	if not ResourceLoader.exists(path):
		return null
	var scene := load(path) as PackedScene
	if scene == null:
		return null
	var inst := scene.instantiate() as Node3D
	if inst == null or inst.find_children("*", "Skeleton3D", true, false).is_empty():
		if inst:
			inst.free()
		return null
	var rig := CharacterRig.new()
	rig.model = model
	inst.rotation.y = PI
	rig.add_child(inst)
	rig._setup(inst)
	var apath := path.get_basename() + ".anims.json"
	if FileAccess.file_exists(apath):
		var meta = JSON.parse_string(FileAccess.get_file_as_string(apath))
		if meta is Dictionary and meta.get("clips") is Dictionary:
			rig._setup_clips(inst, meta["clips"])
	var mpath := path.get_basename() + ".json"
	if FileAccess.file_exists(mpath):
		var data = JSON.parse_string(FileAccess.get_file_as_string(mpath))
		if data is Dictionary:
			for k in data:
				var a: Array = data[k]
				rig.markers[k] = Vector3(a[0], a[1], a[2])
	return rig

func _setup(inst: Node3D) -> void:
	var skels := inst.find_children("*", "Skeleton3D", true, false)
	if skels.is_empty():
		return
	skeleton = skels[0]
	for m in inst.find_children("*", "MeshInstance3D", true, false):
		mesh = m
		var src: Material = m.get_active_material(0)
		if src is StandardMaterial3D:
			material = src.duplicate()
		else:
			material = StandardMaterial3D.new()
		# How wet or dry it is, unless its own texture says so part by part.
		material.roughness = 1.0 if material.roughness_texture != null else 0.88
		m.material_override = material
		m.extra_cull_margin = SPARE
	for i in skeleton.get_bone_count():
		var bn := skeleton.get_bone_name(i)
		_rest[bn] = skeleton.get_bone_rest(i).basis.get_rotation_quaternion()
		_rest_global[bn] = skeleton.get_bone_global_rest(i).basis.get_rotation_quaternion()
	if mesh != null:
		_shadow = ShadowBody.give(mesh, model)
	_setup_sway()

# What it throws its shadow with (ShadowBody), if not its own mesh.
var _shadow: MeshInstance3D

## The body's been changed for another model's (Outfits): it throws that one's shadow now.
func throw_as(whose: String) -> void:
	if _shadow == null:
		return
	var shape := ShadowBody.of(whose, mesh.mesh)
	if shape != null:
		_shadow.mesh = shape
		_shadow.skin = mesh.skin

# ---- clips ----

func _setup_clips(inst: Node3D, info: Dictionary) -> void:
	var players := inst.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		return
	var player: AnimationPlayer = players[0]
	if not player.has_animation_library(""):
		return
	var lib := player.get_animation_library("")
	player.active = false
	for n in info:
		if lib.has_animation(n):
			clips[n] = info[n]
			var a := lib.get_animation(n)
			a.loop_mode = Animation.LOOP_LINEAR if info[n].get("loop", false) else Animation.LOOP_NONE
	if clips.is_empty():
		return
	_clip_rate = made_at(lib, clips)
	for n in LOCO:
		if clips.has(n):
			_loco.append(n)
			_loco_speed.append(maxf(0.05, float(clips[n].get("speed", 1.0))))
			_loco_period.append(maxf(0.1, float(clips[n].get("period", 1.0))))
	for n in clips:
		if n not in NOT_ACTIVITIES and n not in UPPER_SHOTS and n not in FULL_SHOTS:
			_activities.append(n)
	_turns = clips.has("turn_l") and clips.has("turn_r")
	tree = AnimationTree.new()
	tree.name = "Clips"
	inst.add_child(tree)
	tree.add_animation_library("", lib)
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	tree.tree_root = _build_tree(lib)
	tree.active = true

## How much faster than they're written a model's clips must be run to go as they were made
## to (`info`: what animate.py says of them): they were made at thirty frames a second and
## written out at twenty-four, and everybody's feet slid.
static func made_at(lib: AnimationLibrary, info: Dictionary) -> float:
	for n: String in info:
		var made := float(info[n].get("length", 0.0))
		if made >= 0.8 and lib.has_animation(n):
			return lib.get_animation(n).length / made
	return 1.0

func _anim(n: String) -> AnimationNodeAnimation:
	var a := AnimationNodeAnimation.new()
	a.animation = StringName(n)
	return a

static func ease_curve() -> Curve:
	if _ease_curve == null:
		_ease_curve = Curve.new()
		_ease_curve.add_point(Vector2.ZERO, 0.0, 0.0)
		_ease_curve.add_point(Vector2.ONE, 0.0, 0.0)
	return _ease_curve

static func _smooth(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)

func _picker(names: Array, xfade: float) -> AnimationNodeTransition:
	var t := AnimationNodeTransition.new()
	t.xfade_time = xfade
	t.xfade_curve = ease_curve()
	t.allow_transition_to_self = true
	for n in names:
		t.add_input(n)
	return t

func _build_tree(lib: AnimationLibrary) -> AnimationNodeBlendTree:
	var bt := AnimationNodeBlendTree.new()
	var still := "idle" if clips.has("idle") else (_loco[0] if not _loco.is_empty() else String(clips.keys()[0]))
	bt.add_node(&"idle", _anim(still))
	var top := &"idle"
	if not _loco.is_empty():
		# Walk, run and sprint are one-second cycles in step, blended by speed and played
		# at the rate that keeps the feet planted.
		var bs := AnimationNodeBlendSpace1D.new()
		bs.sync = true
		bs.min_space = 0.0
		bs.max_space = maxf(1.0, float(_loco.size() - 1))
		for i in _loco.size():
			bs.add_blend_point(_anim(_loco[i]), float(i))
		_dir2d = clips.has("run_back") and clips.has("strafe_l") and clips.has("strafe_r")
		if _dir2d:
			# Forward is the walk-run-sprint blend; back and sideways have a clip each, all
			# in step, blended by the way the body moves.
			var d := AnimationNodeBlendSpace2D.new()
			d.sync = true
			d.min_space = Vector2(-1.0, -1.0)
			d.max_space = Vector2(1.0, 1.0)
			d.add_blend_point(bs, Vector2(0.0, 1.0))
			d.add_blend_point(_anim("run_back"), Vector2(0.0, -1.0))
			d.add_blend_point(_anim("strafe_l"), Vector2(-1.0, 0.0))
			d.add_blend_point(_anim("strafe_r"), Vector2(1.0, 0.0))
			bt.add_node(&"loco", d)
		else:
			bt.add_node(&"loco", bs)
		bt.add_node(&"loco_ts", AnimationNodeTimeScale.new())
		bt.connect_node(&"loco_ts", 0, &"loco")
		var stand := &"idle"
		if _turns:
			# Standing still, or stepping round on the spot.
			bt.add_node(&"turn_pick", _picker(TURNS, 0.2))
			for n in TURNS:
				bt.add_node(StringName("t_" + n), _anim(n))
			bt.connect_node(&"turn_pick", 0, &"t_turn_l")
			bt.connect_node(&"turn_pick", 1, &"t_turn_r")
			bt.add_node(&"turn_ts", AnimationNodeTimeScale.new())
			bt.connect_node(&"turn_ts", 0, &"turn_pick")
			bt.add_node(&"turning", AnimationNodeBlend2.new())
			bt.connect_node(&"turning", 0, &"idle")
			bt.connect_node(&"turning", 1, &"turn_ts")
			stand = &"turning"
		var mv := AnimationNodeBlend2.new()
		mv.sync = true
		bt.add_node(&"move", mv)
		bt.connect_node(&"move", 0, stand)
		bt.connect_node(&"move", 1, &"loco_ts")
		top = &"move"
	if not _activities.is_empty():
		var act := _picker(_activities, 0.25)
		for i in _activities.size():
			bt.add_node(StringName("a_" + _activities[i]), _anim(_activities[i]))
		bt.add_node(&"act", act)
		for i in _activities.size():
			bt.connect_node(&"act", i, StringName("a_" + _activities[i]))
		bt.add_node(&"act_ts", AnimationNodeTimeScale.new())
		bt.connect_node(&"act_ts", 0, &"act")
		bt.add_node(&"busy", AnimationNodeBlend2.new())
		bt.connect_node(&"busy", 0, top)
		bt.connect_node(&"busy", 1, &"act_ts")
		top = &"busy"
	var upper := UPPER_SHOTS.filter(func(n): return clips.has(n))
	if not upper.is_empty():
		var os := AnimationNodeOneShot.new()
		os.fadein_time = 0.08
		os.fadeout_time = LETS_GO["upper"]
		os.fadein_curve = ease_curve()
		os.fadeout_curve = ease_curve()
		os.filter_enabled = true
		var probe := lib.get_animation(StringName(upper[0]))
		for i in probe.get_track_count():
			var path := probe.track_get_path(i)
			var bone := String(path.get_concatenated_subnames()).split(".")[0]
			if bone in UPPER_BONES:
				os.set_filter_path(path, true)
		bt.add_node(&"upper", os)
		bt.add_node(&"upper_pick", _picker(upper, 0.0))
		for i in upper.size():
			bt.add_node(StringName("u_" + upper[i]), _anim(upper[i]))
			bt.connect_node(&"upper_pick", i, StringName("u_" + upper[i]))
		bt.connect_node(&"upper", 0, top)
		bt.connect_node(&"upper", 1, &"upper_pick")
		top = &"upper"
	var full := FULL_SHOTS.filter(func(n): return clips.has(n))
	if not full.is_empty():
		var os := AnimationNodeOneShot.new()
		os.fadein_time = 0.0
		os.fadeout_time = LETS_GO["full"]
		os.fadein_curve = ease_curve()
		os.fadeout_curve = ease_curve()
		bt.add_node(&"full", os)
		bt.add_node(&"full_pick", _picker(full, 0.0))
		for i in full.size():
			bt.add_node(StringName("f_" + full[i]), _anim(full[i]))
			bt.connect_node(&"full_pick", i, StringName("f_" + full[i]))
		bt.connect_node(&"full", 0, top)
		bt.connect_node(&"full", 1, &"full_pick")
		top = &"full"
	bt.connect_node(&"output", 0, top)
	return bt

## Whether the model can run backwards and sideways (move_dir is then used).
func strafes() -> bool:
	return _dir2d

func has_clips() -> bool:
	return tree != null

func has_clip(n: String) -> bool:
	return clips.has(n)

## Seconds a clip lasts at normal speed.
func clip_length(n: String) -> float:
	return float(clips.get(n, {}).get("length", 0.0))

## When a clip's blow lands (seconds in), from animate.py: half way if it doesn't say.
func hit_time(n: String) -> float:
	return float(clips.get(n, {}).get("hit", clip_length(n) * 0.5))

## How fast the character is moving over the ground (m/s): picks and paces the walk,
## run or sprint so the feet keep their grip.
func locomote(speed: float) -> void:
	_speed = maxf(0.0, speed)

## A held, looping or one-time action that takes over the body (hammering, pouring,
## climbing, a creature swelling to burst). "" goes back to moving about.
func activity(n: String, speed: float = 1.0) -> void:
	_act_speed = speed
	if n == "" or not _activities.has(n):
		_busy_want = 0.0
		_activity = ""
		return
	_busy_want = 1.0
	if n != _activity:
		_activity = n
		# (Down a ladder and straight back up it: the climb's still letting go of them, and
		# goes on from there. Begun again, their legs were somewhere else in a frame.)
		if n != _picked or _busy <= 0.0 or tree.get_animation(n).loop_mode == Animation.LOOP_NONE:
			_picked = n
			tree.set("parameters/act/transition_request", n)

func current_activity() -> String:
	return _activity

func activity_speed() -> float:
	return _act_speed

## Play a one-off clip over whatever else is going on: arm actions on the upper body,
## get-ups and lunges on the whole body.
## The last one-off clip played, and how many so far (LAN: the host sends these so the
## same clip plays on the other machines).
var shot_seq := 0
var last_shot := ""

func shot(n: String) -> void:
	if tree == null or not clips.has(n):
		return
	shot_seq += 1
	last_shot = n
	if n in told:
		return
	var which := "upper" if n in UPPER_SHOTS else "full"
	var os := (tree.tree_root as AnimationNodeBlendTree).get_node(StringName(which)) as AnimationNodeOneShot
	if which == "full":
		# A get-up takes over from the ragdoll in its own time; anything else eases in
		# from what the body was doing (a kick, quickly).
		os.fadein_time = 0.0 if n in GET_UPS else (0.05 if n == "kick" else 0.12)
	# (No longer going than there's left of it: the tree has a short one part gone the moment
	# it's all the way in, and the body jumped.)
	os.fadeout_time = clampf(tree.get_animation(n).length - os.fadein_time - 0.01, 0.02, float(LETS_GO[which]))
	if which == "upper":
		_strike(n)
	else:
		_blow = ""
	_over = 0.0
	if _shot_on and not n in GET_UPS and not _ragdoll and _clips_had.size() == skeleton.get_bone_count():
		_over = GOES_OVER
		_over_ways = Turns.new()
		_over_from = _clips_had
		_over_hips = _clips_hips
	_shot_on = true
	tree.set("parameters/%s_pick/transition_request" % which, n)
	tree.set("parameters/%s/request" % which, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)

# ---- a blow with the whole body ----

## Some blows are struck with the legs too: a step into it, the weight going across, the hips
## round ahead of the shoulders ("legs" in the clip's facts). Standing, the hips and legs are
## the clip's; on the move the legs go on running and only the trunk and arms strike, turned
## as far round as they'd have been.
const LEGS := ["hips", "thigh.L", "shin.L", "foot.L", "thigh.R", "shin.R", "foot.R"]
## How fast the legs go over from one to the other (parts of the way, a second); and how long
## after a blow somebody running off is let go of it (s).
const PLANTS := 7.0
const OFF_AGAIN := 0.16
var _blow := ""
var _blow_t := 0.0
var _blow_ends := 0.0
var _planted := 0.0
var _leg_bones: Array[int] = []
var _leg_ways: Turns

# A blow's begun: if it's one for the legs too, see to them.
func _strike(n: String) -> void:
	_blow = n if bool(clips[n].get("legs", false)) else ""
	if _blow == "":
		return
	_blow_t = 0.0
	_blow_ends = clip_length(n)
	if _shot_on:
		return
	_planted = 1.0 - _smooth(_move)

## How far into a blow that takes the whole body they are (s), or less than nothing.
func striking() -> float:
	return _blow_t if _blow != "" else -1.0

## It's done, and they're only coming back from it: what's in their hands can go back to how
## it's carried.
func struck() -> bool:
	return _blow != "" and _blow_t > _blow_ends - LETS_GO["upper"] - 0.05

## The head of what they're striking with is on its way round, or has only just got there.
func strikes_now() -> bool:
	return _blow != "" and absf(_blow_t - hit_time(_blow)) < 0.12

## Enough of it: back to how they were, from wherever they've got to in it.
func leave_blow() -> void:
	if _blow == "":
		return
	var os := (tree.tree_root as AnimationNodeBlendTree).get_node(&"upper") as AnimationNodeOneShot
	if _blow_t < _blow_ends - os.fadeout_time:
		tree.set("parameters/upper/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)
		_blow_ends = _blow_t + os.fadeout_time

func _legs_strike(delta: float) -> void:
	_blow_t += delta
	if _blow_t >= _blow_ends or not shot_playing("upper"):
		_blow = ""
		return
	if _leg_bones.is_empty():
		for b: String in LEGS:
			_leg_bones.append(skeleton.find_bone(b))
		_leg_ways = Turns.new()
	_planted = move_toward(_planted, 1.0 if _move < 0.35 else 0.0, delta * PLANTS)
	# In and out with the rest of it (as the tree has it).
	var os := (tree.tree_root as AnimationNodeBlendTree).get_node(&"upper") as AnimationNodeOneShot
	var on := _smooth(_blow_t / os.fadein_time) * _smooth((_blow_ends - _blow_t) / os.fadeout_time)
	if _planted < 0.5 and _blow_t > hit_time(_blow) + OFF_AGAIN:
		# Off at a run: they don't stay twisted round after it.
		leave_blow()
	var a := tree.get_animation(_blow)
	var at := _blow_t * _clip_rate
	var k := on * _smooth(_planted)
	var hips := _leg_bones[0]
	var was := skeleton.get_bone_pose_rotation(hips)
	var want := was
	for i in LEGS.size():
		var path := _track(LEGS[i])
		var q := a.rotation_track_interpolate(a.find_track(path, Animation.TYPE_ROTATION_3D), at)
		var b := _leg_bones[i]
		if i == 0:
			want = _leg_ways.between(b, was, q, on)
			skeleton.set_bone_pose_position(b, skeleton.get_bone_pose_position(b).lerp(a.position_track_interpolate(a.find_track(path, Animation.TYPE_POSITION_3D), at), k))
			skeleton.set_bone_pose_rotation(b, _leg_ways.between(b + 1000, was, q, k))
		else:
			skeleton.set_bone_pose_rotation(b, _leg_ways.between(b, skeleton.get_bone_pose_rotation(b), q, k))
	# What the hips haven't turned, the back does.
	var spine := skeleton.find_bone("spine")
	skeleton.set_bone_pose_rotation(spine, skeleton.get_bone_pose_rotation(hips).inverse() * want * skeleton.get_bone_pose_rotation(spine))

func _track(bone: String) -> NodePath:
	if _track_root == "":
		var a := tree.get_animation(_blow)
		_track_root = String(a.track_get_path(0).get_concatenated_names())
	return NodePath(_track_root + ":" + bone)

var _track_root := ""

## Shots that are only told of (shot_seq, last_shot) and not played: whoever put the thing in
## these hands shows them (a gun's recoil: Carry). The clip for a gun brings the shoulders and
## both arms round to a rifleman's stance and away again, all in a quarter of a second.
var told: Array[String] = []

## How long a shot takes to let go of the body (s).
const LETS_GO := {"upper": 0.25, "full": 0.3}
## One that comes while the last still has some hold of the body: how long it takes to go over
## to it from what's shown (s). (The tree starts to fade again from nothing, so the arms were
## back at their sides for one frame, and up again.)
const GOES_OVER := 0.09
var _shot_on := false
var _over := 0.0
var _over_from: Array[Quaternion] = []
var _over_ways: Turns
var _over_hips := Vector3.ZERO
var _clips_had: Array[Quaternion] = []
var _clips_hips := Vector3.ZERO

# What the clips have the body in, kept while there's a shot on it; and the going over.
func _shots(delta: float) -> void:
	var n := skeleton.get_bone_count()
	var hips := skeleton.find_bone("hips")
	if _over > 0.0:
		_over = maxf(0.0, _over - delta)
		var k := _smooth(_over / GOES_OVER)
		for i in n:
			skeleton.set_bone_pose_rotation(i, _over_ways.between(i, skeleton.get_bone_pose_rotation(i), _over_from[i], k))
		if hips >= 0:
			skeleton.set_bone_pose_position(hips, skeleton.get_bone_pose_position(hips).lerp(_over_hips, k))
	_shot_on = shot_playing("upper") or shot_playing("full")
	var had: Array[Quaternion] = []
	if _shot_on:
		had.resize(n)
		for i in n:
			had[i] = skeleton.get_bone_pose_rotation(i)
		if hips >= 0:
			_clips_hips = skeleton.get_bone_pose_position(hips)
	_clips_had = had

func shot_playing(which: String = "upper") -> bool:
	return tree != null and tree.get("parameters/%s/active" % which) == true

## A turn (model axes, like pose()) added on top of whatever the clips put a bone in;
## Vector3.ZERO clears it.
func layer(bone: String, euler: Vector3) -> void:
	if euler == Vector3.ZERO:
		_layers.erase(bone)
	elif _rest.has(bone):
		_layers[bone] = euler

## So much more, on top of the turn it has been given.
func more(bone: String, euler: Vector3) -> void:
	layer(bone, (_layers.get(bone, Vector3.ZERO) as Vector3) + euler)

func _model_q(bone: String, euler: Vector3) -> Quaternion:
	var g: Quaternion = _rest_global[bone]
	var q_model := Quaternion(Vector3.FORWARD, -euler.z) * Quaternion(Vector3.UP, euler.y) * Quaternion(Vector3.RIGHT, euler.x)
	return g.inverse() * q_model * g

func _run_clips(delta: float) -> void:
	var s := global_basis.get_scale().x
	_track_turn(delta)
	var v := _speed / maxf(s, 0.01)
	if not _turns:
		v = maxf(v, absf(_turn_rate) * TURN_SCUTTLE)
	var want_blend := 0.0
	var rate := 1.0
	var move := 0.0
	if not _loco.is_empty():
		var sp := _loco_speed
		var per := _loco_period
		move = clampf(v / (sp[0] * 0.5), 0.0, 1.0)
		if v <= sp[0] * WALK_ON or _loco.size() == 1:
			# (A walk quickens before it's a run: half of each has no stride of its own, and
			# the feet slid.)
			want_blend = 0.0
			rate = maxf(v / sp[0], 0.45) / per[0]
		else:
			var i := 0
			while i < _loco.size() - 2 and v > sp[i + 1]:
				i += 1
			var from := sp[i] * WALK_ON if i == 0 else sp[i]
			var f := clampf((v - from) / maxf((sp[i + 1] - from) * (0.6 if i == 0 else 1.0), 0.01), 0.0, 1.0)
			if v > sp[sp.size() - 1]:
				i = sp.size() - 2
				f = 1.0
			want_blend = float(i) + f
			var natural := lerpf(sp[i], sp[i + 1], f)
			rate = (v / natural) / lerpf(per[i], per[i + 1], f)
		_blend = move_toward(_blend, want_blend, delta * 3.0)
		_move = move_toward(_move, move, delta * 4.0)
		if _dir2d:
			var md := move_dir.limit_length(1.0)
			if md.length() < 0.05:
				md = Vector2(0.0, 1.0)
			_shown_dir = _shown_dir.lerp(md, 1.0 - exp(-delta * 10.0))
			tree.set("parameters/loco/blend_position", _shown_dir)
			tree.set("parameters/loco/0/blend_position", _blend)
			# Each way has its own stride: pace the cycle by the mix of them.
			var wf := maxf(_shown_dir.y, 0.0)
			var wb := maxf(-_shown_dir.y, 0.0)
			var ws := absf(_shown_dir.x)
			var tot := maxf(wf + wb + ws, 0.001)
			var rb := (v / maxf(0.2, float(clips["run_back"].get("speed", 3.0)))) / maxf(0.1, float(clips["run_back"].get("period", 1.0)))
			var rs := (v / maxf(0.2, float(clips["strafe_l"].get("speed", 2.5)))) / maxf(0.1, float(clips["strafe_l"].get("period", 1.0)))
			rate = clampf((wf * rate + wb * rb + ws * rs) / tot, 0.0, 2.6)
		else:
			tree.set("parameters/loco/blend_position", _blend)
		tree.set("parameters/loco_ts/scale", -rate if reverse else rate)
		tree.set("parameters/move/blend_amount", _smooth(_move))
		_run_turns(delta)
	if not _activities.is_empty():
		_busy = move_toward(_busy, _busy_want, delta * 4.0)
		tree.set("parameters/busy/blend_amount", _smooth(_busy))
		tree.set("parameters/act_ts/scale", _act_speed)
	tree.advance(delta * _clip_rate)
	if _blow != "":
		_legs_strike(delta)
	if _shot_on:
		_shots(delta)
	for bone in _layers:
		var i := skeleton.find_bone(bone)
		skeleton.set_bone_pose_rotation(i, skeleton.get_bone_pose_rotation(i) * _model_q(bone, _layers[bone]))
	if empty:
		_let_hang()
	_alive(delta)
	_run_reach(delta)
	_run_sway(delta)

## Nothing in the right hand (a villager): the clips all carry a boathook there, the arm
## out in front, so it's let down to hang as the left one does.
var empty := false
const HANG := {"upper_arm.R": Vector3(0.03, 0.0, 0.0), "forearm.R": Vector3(0.45, 0.0, 0.0)}

func _let_hang() -> void:
	# (Not at some job that wants the hand.)
	var k := 1.0 - _smooth(_busy)
	if k <= 0.0 or shot_playing("upper") or shot_playing("full"):
		return
	for bone: String in HANG:
		var i := skeleton.find_bone(bone)
		if i >= 0:
			skeleton.set_bone_pose_rotation(i, skeleton.get_bone_pose_rotation(i) * _model_q(bone, (HANG[bone] as Vector3) * k))

# ---- cloth and hair that swing ----

## Any bone named "sway.<something>" is cloth, hair or weed (a coat's skirt, a braid, a
## hood, a rag): the model leaves it at rest in every clip and this swings it, a damped
## pendulum hung from its parent, so it trails behind a run, swings out on a turn and
## settles when the body stops. Chains (a sway bone under a sway bone) work: parents
## are done first.
const SWAY_GRAVITY := 9.0
const SWAY_STIFF := 14.0
const SWAY_DAMP := 5.0
const SWAY_MAX := 1.15

var _sway: Array = []

func _setup_sway() -> void:
	_sway.clear()
	if skeleton == null:
		return
	for i in skeleton.get_bone_count():
		var n := skeleton.get_bone_name(i)
		if not n.begins_with("sway."):
			continue
		# How long it is: to its first child if it has one, else a hand's length.
		var length := 0.16
		for c in skeleton.get_bone_children(i):
			length = maxf(0.04, skeleton.get_bone_rest(c).origin.length())
			break
		_sway.append({"bone": i, "len": length, "tip": Vector3.INF, "vel": Vector3.ZERO})

func _run_sway(delta: float, limp: bool = false) -> void:
	if _sway.is_empty() or _ragdoll != limp or delta <= 0.0:
		return
	var xf := skeleton.global_transform
	var scale := xf.basis.get_scale().x
	# (A limp body's hair and rags lie on the ground it lies on, not through it.)
	var floor_y := _limp.lowest() - 0.04 if limp and _limp != null else -INF
	for s: Dictionary in _sway:
		var i: int = s["bone"]
		var parent := skeleton.get_bone_parent(i)
		var par: Transform3D = skeleton.get_bone_global_pose(parent) if parent >= 0 else Transform3D.IDENTITY
		var rest_local := skeleton.get_bone_rest(i)
		# Where it would hang with no swing: as the clip leaves it under its parent.
		var rest_g: Transform3D = par * rest_local
		var origin: Vector3 = xf * rest_g.origin
		var rest_dir: Vector3 = (xf.basis * rest_g.basis.y).normalized()
		var length: float = float(s["len"]) * scale
		var target := origin + rest_dir * length
		var tip: Vector3 = s["tip"]
		if tip == Vector3.INF or tip.distance_to(target) > length * 6.0:
			# First frame, or the body was moved a long way at once: hang still.
			tip = target
			s["vel"] = Vector3.ZERO
		var vel: Vector3 = s["vel"]
		# A spring to where it would hang, the weight of it, and the air.
		vel += (target - tip) * SWAY_STIFF * delta
		vel += Vector3.DOWN * SWAY_GRAVITY * delta * 0.25
		vel *= maxf(0.0, 1.0 - SWAY_DAMP * delta)
		tip += vel * delta * 6.0
		if tip.y < floor_y:
			tip.y = floor_y
			vel *= 0.6
		# It is as long as it is, and swings only so far from rest.
		var dir := (tip - origin).normalized() if tip.distance_to(origin) > 0.0001 else rest_dir
		var ang := rest_dir.angle_to(dir)
		if ang > SWAY_MAX:
			var axis := rest_dir.cross(dir)
			if axis.length() > 0.0001:
				dir = rest_dir.rotated(axis.normalized(), SWAY_MAX)
				vel *= 0.5
		tip = origin + dir * length
		s["tip"] = tip
		s["vel"] = vel
		# Turn the bone from its rest heading to the swung one, in the skeleton's space.
		var inv := xf.basis.orthonormalized().inverse()
		var from_l: Vector3 = (inv * rest_dir).normalized()
		var to_l: Vector3 = (inv * dir).normalized()
		if from_l.distance_to(to_l) < 0.0001:
			skeleton.set_bone_pose_rotation(i, rest_local.basis.get_rotation_quaternion())
			continue
		var turn := Quaternion(from_l, to_l)
		var g: Quaternion = turn * rest_g.basis.get_rotation_quaternion()
		skeleton.set_bone_pose_rotation(i, par.basis.get_rotation_quaternion().inverse() * g)

# ---- hands on things ----

var _reach := {}
## A shoulder comes this far after a hand that's reaching for something past its arm (m).
const SHOULDER_GIVE := 0.05
var _given := {}

## Put a hand (side "L" or "R") on a point in the world: the shoulder's arm bones are
## turned (two-bone IK, over the clips and layers) so the wrist meets it, the elbow
## bending toward `elbow` (a direction in the world). `weight` eases it in over the
## pose underneath. Call it every frame; reach_free lets go.
func reach(side: String, point: Vector3, elbow: Vector3 = Vector3.DOWN, weight: float = 1.0) -> void:
	_reach[side] = [point, elbow, weight]

## Close a hand (side "L" or "R") on something: the middle of the palm is brought to
## `point`, the hand laid along `along` (wrist to knuckles) with the palm facing
## `palm` (both directions in the world), and the fingers curled by `curl` radians.
## The arm follows (as reach). Call it every frame; reach_free lets go.
func hold(side: String, point: Vector3, along: Vector3, palm: Vector3, elbow: Vector3 = Vector3.DOWN, curl: float = 1.2, weight: float = 1.0) -> void:
	_reach[side] = [point, elbow, weight, along, palm, curl]

## Close a hand's fingers round what the clips have in it, wherever the arm goes (`curl` 0
## leaves them to the clips). Stays until it's changed; a hold has its own.
func grip(side: String, curl: float) -> void:
	if curl <= 0.0:
		_grips.erase(side)
	else:
		_grips[side] = curl

## Called each frame once the body's in its pose and before the hands reach: the place to
## put what's held where the body is now, and to say where the hands go (Carry).
var placing := Callable()
var _grips := {}

func reach_free(side: String = "") -> void:
	if side == "":
		_reach.clear()
	else:
		_reach.erase(side)

func reaching() -> bool:
	return not _reach.is_empty()

## How far a hand goes from its shoulder, in the world: the arm, and what the shoulder
## gives.
func arm_reach(side: String) -> float:
	var u := skeleton.get_bone_global_rest(skeleton.find_bone("upper_arm." + side)).origin
	var f := skeleton.get_bone_global_rest(skeleton.find_bone("forearm." + side)).origin
	var h := skeleton.get_bone_global_rest(skeleton.find_bone("hand." + side)).origin
	return (u.distance_to(f) + f.distance_to(h) - 0.012 + SHOULDER_GIVE) * skeleton.global_basis.get_scale().x

func _run_reach(delta: float) -> void:
	# (Struck, and not gone limp yet, their hands are still their own.)
	var limp := _ragdoll and _rag_wait < 0.0
	# The shoulders back where they belong, whichever reached last time.
	if not limp:
		for side: String in _given:
			var i := skeleton.find_bone("upper_arm." + side)
			skeleton.set_bone_pose_position(i, skeleton.get_bone_rest(i).origin)
		_given.clear()
	if placing.is_valid():
		placing.call(delta)
	if limp:
		_eased.clear()
		return
	for side: String in _grips:
		_close(side, _grips[side], 1.0)
	_reaches += 1
	_reach_dt = delta
	for side in _reach:
		var r: Array = _reach[side]
		if r.size() > 3:
			_hold_hand(String(side), r[0], r[1], float(r[2]), r[3], r[4], float(r[5]))
		else:
			_ik_arm(String(side), r[0], r[1], float(r[2]))
	if not _reach.is_empty() and _eased.size() < 2:
		# (Both, whichever has something to hold: the other may be wanted next.)
		for side: String in ["L", "R"]:
			if not _eased.has(side):
				_eased[side] = {"n": 0, "w": 0.0}
	for side: String in _eased:
		_ease_arm(side, _eased[side], delta)

## A hand that's wanted somewhere else all at once (on a pole where there was a gun, or let go
## of one) goes there, in about this long (s), where it was simply there the next frame. All at
## once is this far off the way it was going (m, in a sixtieth of a second).
const HAND_GOES := 0.07
## And one with half a turn of the arm to go: a bow let down, and a boathook picked up.
const HAND_GOES_FAR := 0.15
const HAND_JUMPS := 0.09
## Or turned this far round where it is (radians, in as long): from a gun's grip to a pole's.
const HAND_TURNS := 0.9
const ARM := ["upper_arm.", "forearm.", "hand."]
var _eased := {}

func _ease_arm(side: String, a: Dictionary, delta: float) -> void:
	if not a.has("bones"):
		a["bones"] = ARM.map(func(b: String) -> int: return skeleton.find_bone(b + side))
	var bones: Array = a["bones"]
	if bones.has(-1):
		return
	var p := skeleton.get_bone_global_pose(int(bones[2])).origin
	var wants: Array = bones.map(func(b: int) -> Quaternion: return skeleton.get_bone_pose_rotation(b))
	var n: int = a["n"]
	if n >= 1:
		# (Two in as many frames, now and then: the bow let go of, and the boathook in its place.
		# Which way it was going isn't known yet, so it's a plainer jump that tells.)
		var going: Vector3 = 2.0 * (a["p1"] as Vector3) - (a["p2"] as Vector3)
		var slow := maxf(1.0, delta * 60.0) * (1.0 if n >= 2 else 1.5)
		var turned := 0.0
		for i in 3:
			turned = maxf(turned, (wants[i] as Quaternion).angle_to(a["wanted"][i]))
		# (A blow's as quick as that, and it's the clip's own: nothing to smooth.)
		if _blow == "" and (p.distance_to(going) > HAND_JUMPS * slow * slow or turned > HAND_TURNS * slow):
			a["from"] = a["shown"]
			a["w"] = 1.0
			a["ways"] = Turns.new()
			var far := 0.0
			for i in 3:
				far = maxf(far, (a["shown"][i] as Quaternion).angle_to(wants[i]))
			a["goes"] = lerpf(HAND_GOES, HAND_GOES_FAR, clampf((far - 0.9) / 1.6, 0.0, 1.0))
			n = 0
	a["p2"] = a.get("p1", p) if n > 0 else p
	a["p1"] = p
	a["n"] = n + 1
	a["wanted"] = wants
	var w: float = a["w"]
	if w > 0.0:
		w = maxf(0.0, w - delta / float(a["goes"]))
		a["w"] = w
		var k := _smooth(w)
		for i in 3:
			var b := int(bones[i])
			skeleton.set_bone_pose_rotation(b, (a["ways"] as Turns).between(i, skeleton.get_bone_pose_rotation(b), a["from"][i], k))
	a["shown"] = bones.map(func(b: int) -> Quaternion: return skeleton.get_bone_pose_rotation(b))

# The hand's own frame at rest, in the skeleton's space: [along (wrist to knuckles), palm
# normal, how long the palm is].
func _hand_rest(side: String) -> Array:
	var hb := skeleton.find_bone("hand." + side)
	var fb := skeleton.find_bone("fingers." + side)
	var h := skeleton.get_bone_global_rest(hb).origin
	var f := skeleton.get_bone_global_rest(fb).origin if fb >= 0 else h + Vector3.DOWN * 0.08
	var along := (f - h).normalized()
	# Arms at the sides: the palm faces the thigh. Arms out (a T): it faces the ground.
	var inward := Vector3(-signf(h.x), 0.0, 0.0) if absf(along.y) > 0.6 else Vector3.DOWN
	var palm := (inward - along * inward.dot(along)).normalized()
	return [along, palm, (f - h).length()]

func _hold_hand(side: String, world_pt: Vector3, elbow_world: Vector3, weight: float, along_w: Vector3, palm_w: Vector3, curl: float) -> void:
	var hb := skeleton.find_bone("hand." + side)
	var fo := skeleton.find_bone("forearm." + side)
	if hb < 0 or fo < 0 or weight <= 0.0:
		return
	var rest := _hand_rest(side)
	var s := skeleton.global_basis.get_scale().x
	var along := along_w.normalized()
	var palm := (palm_w - along * palm_w.dot(along)).normalized()
	# The wrist stands behind the middle of the palm, and off the thing by the hand's depth.
	var wrist := world_pt - along * float(rest[2]) * s * 0.6 - palm * 0.028 * s
	_ik_arm(side, wrist, elbow_world, weight)
	# Turn the hand: its rest frame onto the one asked for.
	var to_skel := skeleton.global_transform.basis.orthonormalized().inverse()
	var a_t: Vector3 = (to_skel * along).normalized()
	var p_t: Vector3 = (to_skel * palm).normalized()
	var a_r: Vector3 = rest[0]
	var p_r: Vector3 = rest[1]
	var b_r := Basis(a_r, p_r, a_r.cross(p_r))
	var b_t := Basis(a_t, p_t, a_t.cross(p_t))
	var turn := (b_t * b_r.inverse()).get_rotation_quaternion()
	var g_h: Quaternion = turn * (_rest_global[skeleton.get_bone_name(hb)] as Quaternion)
	var par: Quaternion = skeleton.get_bone_global_pose(fo).basis.get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(hb, skeleton.get_bone_pose_rotation(hb).slerp(par.inverse() * g_h, weight))
	_close(side, curl, weight)

# Close the fingers round something (about the knuckles' own hinge), the thumb less.
func _close(side: String, curl: float, weight: float) -> void:
	var rest := _hand_rest(side)
	var hinge := (rest[0] as Vector3).cross(rest[1] as Vector3).normalized()
	for part: Array in [["fingers." + side, curl], ["thumb." + side, curl * 0.45]]:
		var bi := skeleton.find_bone(String(part[0]))
		if bi < 0:
			continue
		var g: Quaternion = _rest_global[String(part[0])]
		var axis: Vector3 = (g.inverse() * hinge).normalized()
		var q: Quaternion = (_rest[String(part[0])] as Quaternion) * Quaternion(axis, float(part[1]))
		skeleton.set_bone_pose_rotation(bi, skeleton.get_bone_pose_rotation(bi).slerp(q, weight))

func _ik_arm(side: String, world_pt: Vector3, elbow_world: Vector3, weight: float) -> void:
	var ub := skeleton.find_bone("upper_arm." + side)
	var fb := skeleton.find_bone("forearm." + side)
	var hb := skeleton.find_bone("hand." + side)
	if ub < 0 or fb < 0 or hb < 0 or weight <= 0.0:
		return
	var to_skel := skeleton.global_transform.affine_inverse()
	var target: Vector3 = to_skel * world_pt
	var pole: Vector3 = to_skel.basis * elbow_world
	var rest_u := skeleton.get_bone_global_rest(ub)
	var rest_f := skeleton.get_bone_global_rest(fb)
	var rest_h := skeleton.get_bone_global_rest(hb)
	var a := rest_u.origin.distance_to(rest_f.origin)
	var b := rest_f.origin.distance_to(rest_h.origin)
	var shoulder := skeleton.get_bone_global_pose(ub).origin
	var to_t := target - shoulder
	var over := to_t.length() - (a + b - 0.012)
	if over > 0.0 and weight > 0.0:
		var give := to_t.normalized() * minf(over, SHOULDER_GIVE) * weight
		var sp := skeleton.get_bone_parent(ub)
		var turned := skeleton.get_bone_global_pose(sp).basis if sp >= 0 else Basis.IDENTITY
		skeleton.set_bone_pose_position(ub, skeleton.get_bone_pose_position(ub) + turned.inverse() * give)
		_given[side] = true
		shoulder += give
		to_t = target - shoulder
	var d := clampf(to_t.length(), absf(a - b) + 0.02, a + b - 0.01)
	var dir := to_t.normalized()
	var x := (d * d + a * a - b * b) / (2.0 * d)
	var h := sqrt(maxf(a * a - x * x, 0.0))
	var perp := pole.normalized()
	perp -= dir * perp.dot(dir)
	# (Reaching straight at where its elbow should be, or straight away from it, there's
	# nothing to say which way that goes, and it went over from one side to the other in a
	# frame. It stays by where it was.)
	var elb: Array = _elbows.get(side, [])
	if perp.length() < ELBOW_SURE and not elb.is_empty() and int(elb[1]) >= _reaches - 1:
		var kept: Vector3 = elb[0]
		perp += (kept - dir * kept.dot(dir)) * (ELBOW_SURE - perp.length())
	if perp.length() < 0.01:
		perp = dir.cross(Vector3.RIGHT)
	perp = perp.normalized()
	if not elb.is_empty() and int(elb[1]) >= _reaches - 1:
		# (And round to the other side no quicker than an elbow goes.)
		var kept: Vector3 = elb[0]
		kept -= dir * kept.dot(dir)
		if kept.length() > 0.05:
			kept = kept.normalized()
			var turn := kept.signed_angle_to(perp, dir)
			var most := ELBOW_GOES * _reach_dt
			if absf(turn) > most:
				perp = kept.rotated(dir, signf(turn) * most)
	_elbows[side] = [perp, _reaches]
	var elbow := shoulder + dir * x + perp * h
	var wrist := shoulder + dir * d
	# Upper arm: from where it points at rest to the elbow.
	var up_dir := (elbow - shoulder).normalized()
	var rest_up_dir := (rest_f.origin - rest_u.origin).normalized()
	var rest_q_u: Quaternion = _rest_global[skeleton.get_bone_name(ub)]
	var g_u: Quaternion = _rolled("upper." + side, up_dir, Quaternion(rest_up_dir, up_dir) * rest_q_u, rest_q_u.inverse() * rest_up_dir, ub)
	var p_u := skeleton.get_bone_parent(ub)
	var par_u: Quaternion = skeleton.get_bone_global_pose(p_u).basis.get_rotation_quaternion() if p_u >= 0 else Quaternion.IDENTITY
	var local_u: Quaternion = par_u.inverse() * g_u
	skeleton.set_bone_pose_rotation(ub, skeleton.get_bone_pose_rotation(ub).slerp(local_u, weight))
	# Forearm: from the elbow to the wrist, under the upper arm as it now stands.
	var fo_dir := (wrist - elbow).normalized()
	var rest_fo_dir := (rest_h.origin - rest_f.origin).normalized()
	var rest_q_f: Quaternion = _rest_global[skeleton.get_bone_name(fb)]
	var g_f: Quaternion = _rolled(side, fo_dir, Quaternion(rest_fo_dir, fo_dir) * rest_q_f, rest_q_f.inverse() * rest_fo_dir, fb)
	var par_f: Quaternion = skeleton.get_bone_global_pose(ub).basis.get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(fb, skeleton.get_bone_pose_rotation(fb).slerp(par_f.inverse() * g_f, weight))

## How quickly a forearm comes round about its own length (the share of what's left, a
## second).
const ROLLS := 10.0
## How far to one side of the way the arm's reaching its elbow has to be wanted for that to
## settle it (the sine of the angle).
const ELBOW_SURE := 0.4
## And how fast it comes round (radians a second).
const ELBOW_GOES := 20.0
var _elbows := {}
var _rolls := {}
var _reaches := 0
var _reach_dt := 0.0

# Part of an arm pointing this way (`dir`), as `q` has it, its roll eased from the frame before.
# (Bent right up it's half a turn from how it hangs, and there a few degrees of recoil sent
# the sleeve sixty degrees round and back with every shot. The hand doesn't mind: it's turned
# to what it holds afterwards.) `along`: which way the bone lies in its own frame.
func _rolled(side: String, dir: Vector3, q: Quaternion, along: Vector3, bone: int) -> Quaternion:
	var r: Array = _rolls.get(side, [])
	var was: Quaternion = r[0] if not r.is_empty() and int(r[1]) == _reaches - 1 else skeleton.get_bone_global_pose(bone).basis.get_rotation_quaternion()
	var pointed := (was * along).normalized()
	if pointed.dot(dir) > -0.9:
		var left := q * (Quaternion(pointed, dir) * was).inverse()
		var a := wrapf(left.get_angle() * (1.0 if left.get_axis().dot(dir) >= 0.0 else -1.0), -PI, PI)
		if absf(a) > 0.001:
			q = (Quaternion(dir, -a * exp(-ROLLS * _reach_dt)) * q).normalized()
	_rolls[side] = [q, _reaches]
	return q

# How fast the character is turning (rad/s, + to its left), smoothed.
func _track_turn(delta: float) -> void:
	var yaw := global_rotation.y
	if _turn_last != INF and delta > 0.0 and not _ragdoll:
		_turn_rate = lerpf(_turn_rate, angle_difference(_turn_last, yaw) / delta, minf(1.0, delta * 10.0))
	else:
		_turn_rate = 0.0
	_turn_last = yaw

# Standing and turning: step round on the spot, at the rate the body turns, so the feet
# keep their grip instead of skating round.
func _run_turns(delta: float) -> void:
	if not _turns:
		return
	var r := absf(_turn_rate)
	var want := clampf((r - TURN_FROM) / (TURN_FULL - TURN_FROM), 0.0, 1.0) * (1.0 - clampf(_move * 2.0, 0.0, 1.0))
	if _busy_want > 0.0:
		want = 0.0
	_turn_w = move_toward(_turn_w, want, delta * (6.0 if want > _turn_w else 3.0))
	if want > 0.0:
		var side := "turn_l" if _turn_rate > 0.0 else "turn_r"
		if side != _turn_side:
			_turn_side = side
			tree.set("parameters/turn_pick/transition_request", side)
		var natural := deg_to_rad(float(clips[side].get("rate", 90.0)))
		tree.set("parameters/turn_ts/scale", clampf(r / natural, 0.6, 2.5))
	tree.set("parameters/turning/blend_amount", _smooth(_turn_w))

## Turn the head toward a point in the world (weight 0 lets it go); the neck takes some.
func look_at_point(p: Vector3, weight: float = 1.0) -> void:
	_look_at = p
	_look_weight = weight if p != Vector3.INF else 0.0

# A turn given in the rig's own space, added to a bone after the clips.
func _add_rig_turn(bone: String, q_rig: Quaternion) -> void:
	var i := skeleton.find_bone(bone)
	if i < 0:
		return
	var q_model := TURN * q_rig * TURN.inverse()
	var g: Quaternion = _rest_global[bone]
	skeleton.set_bone_pose_rotation(i, skeleton.get_bone_pose_rotation(i) * (g.inverse() * q_model * g))

# What makes a body read as alive between the clips: leaning into speeding up, slowing
# down and turning (the spine and chest), and the head turning to look at things.
func _alive(delta: float) -> void:
	if not _rest.has("spine") or _ragdoll:
		_last_pos = Vector3.INF
		return
	var pos := global_position
	var yaw := global_rotation.y
	if _last_pos != Vector3.INF and delta > 0.0:
		var v := (pos - _last_pos) / delta
		v.y = 0.0
		var acc := (v - _vel) / delta
		_vel = _vel.lerp(v, minf(1.0, delta * 12.0))
		_accel = _accel.lerp(acc, minf(1.0, delta * 6.0))
		_yaw_rate = lerpf(_yaw_rate, angle_difference(_last_yaw, yaw) / delta, minf(1.0, delta * 8.0))
	_last_pos = pos
	_last_yaw = yaw
	var fwd := -global_basis.z.normalized()
	var speed := _vel.length()
	# Forward lean on speeding up, back on pulling up; banked into turns.
	var want := Vector2(clampf(fwd.dot(_accel) * 0.022, -0.2, 0.2), clampf(_yaw_rate * speed * 0.035, -0.22, 0.22))
	_lean = _lean.lerp(want, minf(1.0, delta * 7.0))
	if absf(_lean.x) > 0.002 or absf(_lean.y) > 0.002:
		var q := Quaternion(Vector3.FORWARD, -_lean.y * 0.5) * Quaternion(Vector3.RIGHT, -_lean.x * 0.5)
		_add_rig_turn("spine", q)
		_add_rig_turn("chest", q)
	# The head looks where it is told, within what a neck can do.
	var want_look := Vector2.ZERO
	if _look_at != Vector3.INF and _look_weight > 0.0 and _rest.has("head"):
		var local := global_transform.affine_inverse() * _look_at
		var eye_h := 1.5
		var yaw_to := atan2(-local.x, -local.z)
		var flat := Vector2(local.x, local.z).length()
		var pitch_to := atan2(local.y - eye_h, maxf(flat, 0.3))
		if absf(yaw_to) < deg_to_rad(110.0):
			want_look = Vector2(clampf(yaw_to, -1.2, 1.2), clampf(pitch_to, -0.6, 0.5)) * _look_weight
	_look = _look.lerp(want_look, minf(1.0, delta * 5.0))
	if _look.length() > 0.002:
		_add_rig_turn("neck", Quaternion(Vector3.UP, _look.x * 0.4) * Quaternion(Vector3.RIGHT, _look.y * 0.4))
		_add_rig_turn("head", Quaternion(Vector3.UP, _look.x * 0.6) * Quaternion(Vector3.RIGHT, _look.y * 0.6))

func has_bone(bone: String) -> bool:
	return _rest.has(bone)

## Rotate a bone from its rest pose by Euler angles about the model's X, Y and Z axes
## (applied X, then Y, then Z). Zero puts it back to rest.
func pose(bone: String, euler: Vector3) -> void:
	if not _rest.has(bone):
		return
	var g: Quaternion = _rest_global[bone]
	var q_model := Quaternion(Vector3.FORWARD, -euler.z) * Quaternion(Vector3.UP, euler.y) * Quaternion(Vector3.RIGHT, euler.x)
	var q_local := g.inverse() * q_model * g
	skeleton.set_bone_pose_rotation(skeleton.find_bone(bone), _rest[bone] * q_local)

## Move a bone from its rest position by an offset in model space (bobbing hips).
func shift(bone: String, offset: Vector3) -> void:
	var i := skeleton.find_bone(bone)
	if i < 0:
		return
	var parent := skeleton.get_bone_parent(i)
	var local := offset
	if parent >= 0:
		local = skeleton.get_bone_global_rest(parent).basis.inverse() * offset
	skeleton.set_bone_pose_position(i, skeleton.get_bone_rest(i).origin + local)

func reset_pose() -> void:
	for i in skeleton.get_bone_count():
		skeleton.set_bone_pose_rotation(i, skeleton.get_bone_rest(i).basis.get_rotation_quaternion())
		skeleton.set_bone_pose_position(i, skeleton.get_bone_rest(i).origin)

## Hold a node in a bone's frame (tools in hands, a lantern, glowing eyes on the head).
func attach(bone: String, node: Node3D) -> BoneAttachment3D:
	var ba := BoneAttachment3D.new()
	ba.bone_name = bone
	skeleton.add_child(ba)
	ba.add_child(node)
	return ba

## Hold a node at a bone with its axes lined up with this rig's own at rest, so a tool
## built pointing forward (-Z) is held pointing forward. `offset` is in rig space.
func attach_aligned(bone: String, node: Node3D, offset: Vector3 = Vector3.ZERO) -> BoneAttachment3D:
	var i := skeleton.find_bone(bone)
	var ba := attach(bone, Node3D.new())
	var holder: Node3D = ba.get_child(0)
	var to_skel := global_transform.affine_inverse() * skeleton.global_transform
	var bone_rig := to_skel * skeleton.get_bone_global_rest(i)
	holder.transform = bone_rig.affine_inverse() * Transform3D(Basis(), bone_rig.origin + offset)
	holder.add_child(node)
	return ba

## Hold a node at a point given in this rig's space (a marker), following a bone.
func attach_at(bone: String, node: Node3D, rig_point: Vector3) -> BoneAttachment3D:
	var i := skeleton.find_bone(bone)
	var to_skel := global_transform.affine_inverse() * skeleton.global_transform
	var bone_rig := to_skel * skeleton.get_bone_global_rest(i)
	return attach_aligned(bone, node, rig_point - bone_rig.origin)

# ---- through their own eyes ----

## The parts a person sees of their own keeper in first person.
const OWN_PARTS := ["upper_arm", "forearm", "hand", "fingers", "thumb", "thigh", "shin", "foot"]
var _arms: Array[MeshInstance3D] = []
var _own := false

## The render layers first person uses, for each of the two seats a screen can have: the
## keeper's whole body (left out of their own view), the arms and legs on their own (only
## in their own view), and the ring and name that go with them (EyeView.mask).
static func body_bit(seat: int) -> int:
	return 1 << (12 + clampi(seat, 0, 1))

static func arms_bit(seat: int) -> int:
	return 1 << (14 + clampi(seat, 0, 1))

static func marks_bit(seat: int) -> int:
	return 1 << (16 + clampi(seat, 0, 1))

## First person on or off: whoever's looking out of this keeper's eyes sees only their
## arms and legs, and what's in their hands; everyone else still sees all of them.
func own_view(on: bool, seat: int = 0) -> void:
	if on == _own or skeleton == null:
		return
	_own = on
	if on and _arms.is_empty():
		for m in find_children("*", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D
			if mi.skin == null or mi.mesh == null or mi == _shadow:
				continue
			var cut := _own_parts(mi)
			if cut == null:
				continue
			var arms := MeshInstance3D.new()
			arms.name = "OwnArms"
			arms.mesh = cut
			arms.skin = mi.skin
			arms.material_override = mi.material_override
			arms.extra_cull_margin = SPARE
			arms.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.get_parent().add_child(arms)
			arms.transform = mi.transform
			arms.skeleton = mi.skeleton
			_arms.append(arms)
	for a in _arms:
		a.visible = on
		a.layers = arms_bit(seat)
	for g in find_children("*", "GeometryInstance3D", true, false):
		if g in _arms:
			continue
		# What's in the hands is theirs to see.
		var held := false
		var up: Node = g
		while up != self and up != null:
			if up is BoneAttachment3D:
				held = (up as BoneAttachment3D).bone_name.begins_with("hand")
				break
			up = up.get_parent()
		if not held:
			(g as GeometryInstance3D).layers = body_bit(seat) if on else int(g.get_meta("layer", 1))

# Seen from a hand's breadth away, the facets of a sleeve and a knuckle are rounded off:
# each corner's normal is shared with the faces round it that aren't at a sharp angle.
static func _soft_normals(verts: PackedVector3Array, normals: PackedVector3Array, idx: PackedInt32Array) -> PackedVector3Array:
	var round_it := {}
	var used := {}
	for i in idx:
		if used.has(i):
			continue
		used[i] = true
		var key := Vector3i((verts[i] * 4000.0).round())
		if not round_it.has(key):
			round_it[key] = PackedVector3Array()
		round_it[key].append(normals[i])
	var out := normals.duplicate()
	for i: int in used:
		var n := normals[i]
		var sum := Vector3.ZERO
		for o: Vector3 in round_it[Vector3i((verts[i] * 4000.0).round())]:
			if o.dot(n) > 0.2:
				sum += o
		if sum.length() > 0.01:
			out[i] = sum.normalized()
	return out

# The arms and legs cut out of a skinned mesh: the triangles that hang on their bones.
func _own_parts(mi: MeshInstance3D) -> ArrayMesh:
	var mine := {}
	for i in mi.skin.get_bind_count():
		var bone := String(mi.skin.get_bind_name(i))
		if bone == "" and mi.skin.get_bind_bone(i) >= 0:
			bone = skeleton.get_bone_name(mi.skin.get_bind_bone(i))
		for part: String in OWN_PARTS:
			if bone.begins_with(part):
				mine[i] = true
	var out := ArrayMesh.new()
	for s in mi.mesh.get_surface_count():
		var arrays := mi.mesh.surface_get_arrays(s)
		if arrays[Mesh.ARRAY_BONES] == null or arrays[Mesh.ARRAY_INDEX] == null:
			continue
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var n := (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		var per := bones.size() / maxi(n, 1)
		var keep := PackedByteArray()
		keep.resize(n)
		for v in n:
			var w := 0.0
			for j in per:
				if mine.has(bones[v * per + j]):
					w += weights[v * per + j]
			keep[v] = 1 if w > 0.5 else 0
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var left := PackedInt32Array()
		for t in idx.size() / 3:
			if keep[idx[t * 3]] + keep[idx[t * 3 + 1]] + keep[idx[t * 3 + 2]] == 3:
				left.append_array([idx[t * 3], idx[t * 3 + 1], idx[t * 3 + 2]])
		if left.is_empty():
			continue
		arrays[Mesh.ARRAY_INDEX] = left
		arrays[Mesh.ARRAY_NORMAL] = _soft_normals(arrays[Mesh.ARRAY_VERTEX], arrays[Mesh.ARRAY_NORMAL], left)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if per == 8 else 0)
	return out if out.get_surface_count() > 0 else null

## How fast the ragdoll's hips are moving (settled when small).
func ragdoll_speed() -> float:
	return _limp.parts[0].linear_velocity.length() if _limp != null and not _limp.parts.is_empty() else 0.0

func _physics_process(delta: float) -> void:
	if _rag_wait >= 0.0:
		_rag_wait -= delta
		if _rag_wait < 0.0:
			_go_limp(_rag_impulse, _rag_bone)
	if tree != null:
		_run_clips(delta)
	if _ragdoll and _limp != null:
		_limp.step(delta)

## Where a bone is in the world right now (follows the ragdoll too).
func bone_position(bone: String) -> Vector3:
	if _ragdoll and _limp != null and _limp.bodies.has(bone):
		return (_limp.bodies[bone] as Node3D).global_position
	var i := skeleton.find_bone(bone)
	if i < 0:
		return global_position
	return skeleton.global_transform * skeleton.get_bone_global_pose(i).origin

## How much lighter than it's painted it is altogether: a dark thing that has to be seen in
## the dark.
var lift := 1.0

## Multiply the texture by a colour (white = as painted); emission for glows and burns.
func tint(c: Color, glow: Color = Color.BLACK, energy: float = 0.0) -> void:
	if material == null:
		return
	material.albedo_color = Color(c.r * lift, c.g * lift, c.b * lift, c.a)
	material.emission_enabled = energy > 0.0
	material.emission = glow
	material.emission_energy_multiplier = energy

## What burnt skin is drawn with, for each skin (it has that one's bumps).
static var _charred := {}
var _char: ShaderMaterial
var _burnt := 0.0
var _swelled := 0.0

## How burnt it is (0 to 1): charred in patches, with the fire showing in the cracks.
func burn(k: float) -> void:
	if mesh == null or (k <= 0.0 and _burnt <= 0.0):
		return
	if absf(k - _burnt) > 0.015 or k <= 0.0 or k >= 1.0:
		_burnt = k
		mesh.set_instance_shader_parameter("burn", k)
	_show_state()

## How near it is to bursting (0 to 1): its skin tight and lit up from inside, veined.
## `core` is the middle of its body and how big that is.
func swell(k: float, core: Vector4 = Vector4(0.0, 0.9, 0.0, 0.4)) -> void:
	if mesh == null or (k <= 0.0 and _swelled <= 0.0):
		return
	if _swelled <= 0.0:
		mesh.set_instance_shader_parameter("core", core)
	if absf(k - _swelled) > 0.015 or k <= 0.0 or k >= 1.0:
		_swelled = k
		mesh.set_instance_shader_parameter("swell", k)
	_show_state()

func _show_state() -> void:
	if _char == null:
		var bumps: Texture2D = material.normal_texture if material != null else null
		if not _charred.has(bumps):
			var m := ShaderMaterial.new()
			m.shader = load("res://shaders/charred.gdshader")
			m.set_shader_parameter("bumps", bumps)
			_charred[bumps] = m
		_char = _charred[bumps]
	# (Another overlay, the flash of a blow, has its moment first.)
	if mesh.material_overlay == null or mesh.material_overlay == _char:
		mesh.material_overlay = charred()

## What shows over its skin, or null if it's neither burnt nor swelling.
func charred() -> Material:
	return _char if (_burnt > 0.0 or _swelled > 0.0) and not _melting else null

## The horde's skin (mob.gdshader), which can be eaten away, for each skin of the story's.
static var _melts := {}
var _melting := false

## How long a dead one's eyes take to go out, and whether they're lit so long after it died:
## they gutter first.
const EYES_OUT := 0.75
static func eyes_lit(t: float) -> bool:
	return t < 0.34 or (t > 0.42 and t < 0.52) or (t > 0.62 and t < 0.66)

## Dead and going (0 to 1): it's eaten away in patches till there's nothing left of it.
func melt(k: float) -> void:
	if mesh == null or material == null:
		return
	if not _melting:
		_melting = true
		var skin := material.albedo_texture
		if not _melts.has(skin):
			var m := ShaderMaterial.new()
			m.shader = load("res://shaders/mob.gdshader")
			m.set_shader_parameter("albedo_tex", skin)
			if material.normal_texture != null:
				m.set_shader_parameter("normal_tex", material.normal_texture)
			if material.roughness_texture != null:
				m.set_shader_parameter("rough_tex", material.roughness_texture)
			m.set_shader_parameter("rough_most", material.roughness)
			# (As it has looked all along: none of the horde's outline of cold light.)
			m.set_shader_parameter("lift", 1.0)
			m.set_shader_parameter("rim_energy", 0.0)
			_melts[skin] = m
		mesh.material_override = _melts[skin]
		mesh.material_overlay = null
		mesh.set_instance_shader_parameter("tint", material.albedo_color)
	mesh.set_instance_shader_parameter("fade", clampf(k, 0.0, 1.0))

# ---- ragdoll ----

func is_ragdoll() -> bool:
	return _ragdoll

## All the weight gone out of it: not still reeling from the blow, nor on the way up.
func is_limp() -> bool:
	return _ragdoll and _rag_wait < 0.0 and not _getting_up

func is_getting_up() -> bool:
	return _getting_up

## Go limp. The impulse (kg·m/s) is applied at `at_bone`, e.g. a blow on the chest.
## With `react` seconds, the blow shows first (play a stagger before calling) and the
## body goes limp after, carrying the impulse.
func ragdoll(impulse: Vector3 = Vector3.ZERO, at_bone: String = "chest", react: float = 0.0) -> void:
	if skeleton == null:
		return
	if _rag_wait >= 0.0:
		_rag_impulse += impulse
		return
	if _ragdoll and not _getting_up:
		if _limp != null:
			_limp.push(impulse, at_bone)
		return
	if react > 0.0 and not _ragdoll and tree != null:
		_rag_wait = react
		_rag_impulse = impulse
		_rag_bone = at_bone
		_ragdoll = true
		return
	_go_limp(impulse, at_bone)

func _go_limp(impulse: Vector3, at_bone: String) -> void:
	if _getting_up:
		# Struck down again on the way up: limp from just where it's got to. (The getting up
		# went on: one killed at it stood up dead.)
		if _rising != null:
			_rising.kill()
		if _limp != null:
			_limp.freeze()
			_limp = null
	_getting_up = false
	if _limp == null:
		_limp = Limp.new()
		if _falls_clear:
			_limp.touches = 0
		_limp.physics = physics
		_limp.mass = mass
		_limp.thickness = thickness
		_limp.build(skeleton)
		_limp.after = func() -> void: _run_sway(get_process_delta_time(), true)
	_limp.max_speed = max_speed
	_ragdoll = true
	# It goes on the way it was going.
	_limp.start(_vel.limit_length(4.0))
	_limp.push(impulse, at_bone)
	# Sent flying, its arms and legs trail after it.
	_limp.fling(impulse, clampf((impulse.length() / maxf(body_weight(), 0.1) - 2.5) / 4.0, 0.0, 1.0))
	if _rag_spin != Vector3.ZERO:
		_limp.tumble(_rag_spin)
		_rag_spin = Vector3.ZERO

## Limp, and in the water: it goes the way the water does (m/s; `hold` how much of it, 0 to 1).
func sweep_off(v: Vector3, hold: float) -> void:
	if is_limp() and _limp != null:
		_limp.steer(v, hold)

## Limp, and thrown up somewhere else by the sea, going this way.
func wash_up(at: Vector3, v: Vector3) -> void:
	if is_limp() and _limp != null:
		_limp.carry_to(at, v)

## Limp, nothing stops it: off the side of a boat and into the sea. (Its arms had been over
## her rail: they caught on it, and it hung there and shook.)
func fall_clear() -> void:
	_falls_clear = true
	if _limp != null:
		_limp.touch(0)

var _falls_clear := false

## What it weighs when it's limp: a blow of this much (kg·m/s) for every metre a second it's
## to be sent off at.
func body_weight() -> float:
	if _weighs <= 0.0:
		for bn: String in _rest:
			var part := bn.split(".")[0]
			if physics.has(part):
				_weighs += float(Limp.WEIGHTS.get(part, Limp.WEIGHT_ELSE))
	return _weighs * mass

var _weighs := 0.0
var _rag_spin := Vector3.ZERO

## Turn it over as it goes (rad/s): now if it's limp, or as soon as it is.
func tumble(spin: Vector3) -> void:
	if _ragdoll and _limp != null and _rag_wait < 0.0 and not _getting_up:
		_limp.tumble(spin)
	else:
		_rag_spin = spin

## Where the ragdoll's hips have come to rest, in the world.
func ragdoll_centre() -> Vector3:
	# (A squid or a crab has no hips: its body, then.)
	if _ragdoll and _limp != null and not _limp.bodies.has("hips") and not _limp.parts.is_empty():
		return _limp.parts[0].global_position
	return bone_position("hips")

# How far from the nearest part of it, lying there, a place is (flat).
func _off_limbs(p: Vector3) -> float:
	var best := INF
	for part: Node3D in _limp.parts:
		var at := part.global_position
		if absf(p.y - at.y) < 1.4:
			best = minf(best, Vector2(p.x - at.x, p.z - at.z).length_squared())
	return sqrt(best)

## How to get clear of it, lying there, from `p`: the shortest way (flat) to a place that's
## `clear` of every part of it. ZERO for one that's clear of it already.
func ragdoll_clear(p: Vector3, clear: float) -> Vector3:
	if not _ragdoll or _limp == null or _off_limbs(p) >= clear:
		return Vector3.ZERO
	for step in range(1, 9):
		for a in 12:
			var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * float(a) / 12.0) * 0.25 * float(step)
			if _off_limbs(p + way) >= clear:
				return way
	return Vector3.ZERO

## The ground under the ragdoll's hips (a ray down; the island has several levels), or
## INF over the sea.
func ragdoll_ground() -> Vector3:
	var c := ragdoll_centre()
	var q := PhysicsRayQueryParameters3D.create(c + Vector3(0.0, 0.4, 0.0), c + Vector3(0.0, -4.0, 0.0), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit["position"] if hit else Vector3.INF

## `at` on the ground that's under it: where they stand up isn't always as high as where
## they lay. (Down off the edge of the yard they lay on the slope, stood up on the yard, and
## were in it to the shins till their first step.)
func stood_on(at: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(at + Vector3(0.0, 0.7, 0.0), at + Vector3(0.0, -1.2, 0.0), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return Vector3(at.x, (hit["position"] as Vector3).y, at.z) if hit else at

## Which way the ragdoll is lying, head from hips, flattened: for facing on getting up.
func ragdoll_facing() -> Vector3:
	var d := bone_position("head") - bone_position("hips")
	if skeleton.find_bone("hips") < 0:
		# (All body: the way it's not facing.)
		d = _body_facing() * -1.0
	d.y = 0.0
	return d.normalized() if d.length() > 0.01 else Vector3.FORWARD

# Which way the body of one that's all body faces.
func _body_facing() -> Vector3:
	var ahead := global_basis * Vector3.FORWARD
	if not _ragdoll or _limp == null or _limp.parts.is_empty():
		return ahead
	var pb: PhysicalBone3D = _limp.parts[0]
	var rest := skeleton.get_bone_global_rest(skeleton.find_bone(pb.bone_name)).basis
	return (pb.global_basis * rest.inverse()).orthonormalized() * (skeleton.global_basis.orthonormalized().inverse() * ahead.normalized())

## Lying face up (on its back) or face down, from which way the chest faces.
func ragdoll_face_up() -> bool:
	return _limp == null or _limp.face_up()

## How to get up from where the ragdoll lies, with a get-up clip: which clip (off its
## back or its front), which way to face, and where to stand the owner so the clip's
## first frame lies where the body does. Empty when there's no clip for it.
func getup_plan() -> Dictionary:
	return _limp.rising(clips, global_basis.get_scale().x) if _ragdoll and _limp != null else {}

## Blend from the ragdoll back into the animated pose. Move the owner to
## ragdoll_centre() first: the limp body stays put in the world while it blends.
## With a get-up clip (from getup_plan(); place the owner as it says first) the body
## blends into the clip's first frames and gets up with it.
func get_up(time: float = GET_UP_TIME, clip: String = "") -> void:
	if not _ragdoll or _getting_up:
		return
	if _rag_wait >= 0.0:
		# Told to get up before it ever went limp (dawn, a Bloated swelling): it never fell.
		_rag_wait = -1.0
		_ragdoll = false
		got_up.emit.call_deferred()
		return
	_getting_up = true
	_limp.moved()
	var tw := create_tween()
	_rising = tw
	if clip != "" and clips.has(clip) and tree != null:
		shot(clip)
		tw.tween_property(_limp, "up", 1.0, RAG_TO_CLIP).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.tween_interval(maxf(0.0, clip_length(clip) - RAG_TO_CLIP - 0.2))
	else:
		tw.tween_property(_limp, "up", 1.0, time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(_stood)

func _stood() -> void:
	if not _getting_up:
		return
	_rag_wait = -1.0
	_getting_up = false
	_ragdoll = false
	_free_bodies()
	got_up.emit()

## Stay down for good (a corpse): physics keeps running until the owner is freed.
func stay_down() -> void:
	_getting_up = false

func _free_bodies() -> void:
	if _limp != null:
		_limp.free_parts()
		_limp = null
