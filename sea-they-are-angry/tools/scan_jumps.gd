extends SceneTree
# Plays a stretch of the game by itself and says every time a part of a body is somewhere else
# from one frame to the next: a jump no body could make, which is there for a sixtieth of a
# second and is seen without being noticed. Nothing's drawn, so it goes at any speed.
#
#   MODE=hold W=7 SECS=50 SEED=3 godot --headless --fixed-fps 60 --path . --script res://tools/scan_jumps.gd
#
# MODE    hold (Hold the Town), town, rock or escape
# W       the wave (hold) or the night (town, rock) to start on
# SECS    how long to play for; SEED: another fight (no two runs are quite alike, even so)
# FRENZY  1: Hold the Town at its fast pace
# LIM     how far a head or hips may go in a frame over what they did either side of it (m)
# SHAKE   how far each way counts as trembling (m; 0.015)
# TELL    print the frames either side of the first so many of them
# ONLY    look for these kinds and no others (JUMP, FLICKER, WRUNG, DITHER, TREMBLE)
# WHO     watch these and no others (Player, Bloated, crab, villager ...)
#
# JUMP     n x  most far (when, where, #which)  who part: doing this -> doing that
# FLICKER  the same, but it went back again on the next frame
# WRUNG    a joint turned further than TURN degrees (45) in one frame, wherever its end is
# DITHER   it's off and stopped again, over and over: its pace changed by more than 2.5 m/s from
#          one frame to the next 8 times or more inside a second (how often it did)
# TREMBLE  a part of it goes to and fro: back the way it came 6 times or more in half a second,
#          a centimetre and a half or more each way (how often it did)
const POINTS := {"head": "head", "hand.R": "hand", "hand.L": "left hand", "forearm.L": "elbow", "forearm.R": "elbow", "shin.L": "knee", "shin.R": "knee", "foot.L": "foot", "foot.R": "foot", "hips": "hips", "mantle": "mantle", "body": "body", "claw.R": "claw"}
## The parts that a blow or a kick doesn't fling about on purpose.
const STEADY := ["head", "hips", "mantle", "body"]
const JOINTS := ["hips", "spine", "chest", "neck", "head", "upper_arm.L", "upper_arm.R", "forearm.L", "forearm.R", "hand.L", "hand.R", "thigh.L", "thigh.R", "shin.L", "shin.R", "foot.L", "foot.R", "leg0.L", "leg0.R", "leg1.L", "leg1.R", "leg2.L", "leg2.R", "claw_arm.L", "claw_arm.R"]
const DITHERS := 2.5
const TREMBLES := 0.015
const STATES := ["EMERGE", "CHASE", "WINDUP", "RECOVER", "SWELL", "STAGGER", "FLYING", "DOWN", "DYING"]

var t := 0.0
var _n := 0
var _bodies := {}    # a skeleton's id -> what's known of it
var _found := {}     # "JUMP drowned head: a -> b" -> [how often, most, when, where, which]
var _told := 0

func _env(key: String, otherwise: String) -> String:
	var v := OS.get_environment(key)
	return v if v != "" else otherwise

func _init() -> void:
	_go.call_deferred()

# One body on one frame. `how`: what it's doing, in a few words.
func _look(sk: Skeleton3D, who: String, how: String, slack: float, at: Vector3, id: int = -1, mind: String = "") -> void:
	if not (who in _env("WHO", who).split(",")):
		return
	var key := sk.get_instance_id()
	if not _bodies.has(key):
		var parts := {}
		for b: String in POINTS:
			if sk.find_bone(b) >= 0:
				var a := BoneAttachment3D.new()
				a.bone_name = b
				sk.add_child(a)
				parts[b] = a
		var joints := {}
		for b: String in JOINTS:
			if sk.find_bone(b) >= 0:
				joints[b] = sk.find_bone(b)
		_bodies[key] = {"parts": parts, "joints": joints, "at": {}, "turn": {}, "how": [], "n": -9, "say": 0, "stood": [], "off": [], "fro": {}}
		return
	var s: Dictionary = _bodies[key]
	if int(s["n"]) == _n:
		# (A boarder's one of the enemies as well.)
		return
	if int(s["n"]) != _n - 1:
		# (Not watched on the last frame: begin again.)
		s["at"] = {}
		s["turn"] = {}
		s["stood"] = []
		s["how"] = [how, how, how]
	s["n"] = _n
	# Its pace, from one frame to the next.
	var stood: Array = s["stood"]
	_push(stood, at, 3)
	if stood.size() == 3:
		var pace: Vector3 = (stood[2] - stood[1]) - (stood[1] - stood[0])
		if Vector2(pace.x, pace.z).length() * 60.0 > DITHERS:
			_often(s, s, "off", 60, 8, "DITHER", "%s: %s" % [who, how], at, id)
	_push(s["how"], how)
	var doing := "%s -> %s" % [s["how"][1], s["how"][2]] if s["how"].size() == 4 else how
	var lim := float(_env("LIM", "0.12")) * slack
	var line := ""
	for b: String in s["parts"]:
		var ps: Array = s["at"].get(b, [])
		s["at"][b] = ps
		_push(ps, (s["parts"][b] as Node3D).global_position)
		line += " %s %.3v" % [b, ps[-1]]
		if ps.size() < 4:
			continue
		var before: Vector3 = ps[1] - ps[0]
		var now: Vector3 = ps[2] - ps[1]
		var after: Vector3 = ps[3] - ps[2]
		if now.dot(after) < 0.0 and minf(now.length(), after.length()) > float(_env("SHAKE", str(TREMBLES))):
			_often(s, s["fro"], b, 30, 6, "TREMBLE", "%s %s: %s" % [who, POINTS[b], how], at, id)
		var most := lim * (1.0 if b in STEADY else 1.5)
		if minf(now.length(), after.length()) > lim * 1.5 and (ps[3] - ps[1]).length() < 0.35 * minf(now.length(), after.length()):
			_note(s, "FLICKER", "%s %s: %s" % [who, POINTS[b], doing], now.length(), at, id)
		elif (now - (before + after) * 0.5).length() > most and now.length() > 2.2 * maxf(before.length(), after.length()):
			_note(s, "JUMP", "%s %s: %s" % [who, POINTS[b], doing], now.length(), at, id)
	if how.contains("limp"):
		s["turn"] = {}
	else:
		for b: String in s["joints"]:
			var qs: Array = s["turn"].get(b, [])
			s["turn"][b] = qs
			_push(qs, sk.get_bone_pose_rotation(s["joints"][b]))
			if qs.size() < 4:
				continue
			var by := rad_to_deg((qs[1] as Quaternion).angle_to(qs[2]))
			if by > float(_env("TURN", "45")) and by > 2.0 * rad_to_deg(maxf((qs[0] as Quaternion).angle_to(qs[1]), (qs[2] as Quaternion).angle_to(qs[3]))):
				_note(s, "WRUNG", "%s %s: %s" % [who, b.get_basename(), doing], by, at, id)
	if _env("TELL", "") != "":
		line = "t %.3f #%d %s [%s] %s%s" % [t, id, who, how, mind, line]
		if int(s["say"]) == 5:
			print("--")
			for l: String in s.get("lines", []):
				print("    ", l)
		if int(s["say"]) > 0:
			s["say"] = int(s["say"]) - 1
			print("  + ", line)
		var lines: Array = s.get("lines", [])
		s["lines"] = lines
		_push(lines, line, 5)

func _push(to: Array, what: Variant, most: int = 4) -> void:
	to.append(what)
	if to.size() > most:
		to.pop_front()

# Something that's nothing once: it's how often in so many frames.
func _often(s: Dictionary, of: Dictionary, key: String, frames: int, times: int, kind: String, what: String, at: Vector3, id: int) -> void:
	var whens: Array = of.get(key, [])
	of[key] = whens
	whens.append(_n)
	while whens[0] < _n - frames:
		whens.pop_front()
	if whens.size() >= times:
		_note(s, kind, what, float(whens.size()), at, id)

func _note(s: Dictionary, kind: String, what: String, far: float, at: Vector3, id: int) -> void:
	if not (kind in _env("ONLY", kind).split(",")):
		return
	var key := "%s %s" % [kind, what]
	var c: Array = _found.get(key, [0, 0.0, 0.0, Vector3.ZERO, -1])
	_found[key] = [int(c[0]) + 1, far, t, at, id] if far > float(c[1]) else [int(c[0]) + 1, c[1], c[2], c[3], c[4]]
	if _told < int(_env("TELL", "0")) and int(s["say"]) <= 0:
		_told += 1
		s["say"] = 5

# What each of them's about: where it is, how fast it's going and what it's up against; and
# for a helper what it means to do, and where.
func _minds() -> Dictionary:
	var out := {}
	if _env("TELL", "") != "":
		for group: String in ["enemies", "player"]:
			for e: Node in get_nodes_in_group(group):
				var b := e as CharacterBody3D
				if b == null:
					continue
				var hits := []
				for i in b.get_slide_collision_count():
					var c := b.get_slide_collision(i)
					var o := c.get_collider() as Node
					var s: Script = o.get_script() if o != null else null
					hits.append("%s %.2v" % [s.get_global_name() if s != null else str(o.name) if o != null else "?", c.get_normal()])
				out[b] = "at %.3v vel %.2v against %s" % [b.global_position, b.velocity, hits]
				for near: Node in get_nodes_in_group("enemies") + get_nodes_in_group("player"):
					if near != b and near is Node3D and (near as Node3D).global_position.distance_to(b.global_position) < 1.6:
						out[b] += " near %s %s %.3v" % [near.get_script().get_global_name(), str(near.get("state")), (near as Node3D).global_position]
		for m: Node in get_nodes_in_group("keeper_minds"):
			var k: Node3D = m.keeper
			out[k] = str(out.get(k, "")) + " ai %s task %s stood %s goal %.2v move %.2v stuck %.2f step %.2f way %s" % [k.ai, m._task, m._stood, m._goal, k.ai_move, m._stuck_t, m._step_t, str(m._route.slice(0, 2).map(func(r: Dictionary) -> String: return "%.2v" % r["p"] if r.has("p") else "climb"))]
	return out

# What a rig is about, in a few words.
func _doing(e: Node) -> String:
	var rig: CharacterRig = e.get("rig")
	var s := str(e.get("state")) if e.get("state") != null else ""
	if rig._activity != "":
		s += " " + rig._activity
	for where: String in ["full", "upper"]:
		if rig.shot_playing(where):
			s += " " + rig.last_shot
			break
	if rig._ragdoll:
		s += " getting up limp" if rig._getting_up else " limp"
	return s.strip_edges()

func _scan(g: Node) -> void:
	_n += 1
	if _env("MODE", "hold") != "hold":
		var minds := _minds()
		for group: String in ["enemies", "fallen", "player", "villagers", "boarders"]:
			for e: Node in get_nodes_in_group(group):
				if e is Node3D and e.get("rig") != null and (e as Node3D).is_visible_in_tree():
					var name_is: String = e.get_script().get_global_name() if e.get_script() != null else group
					_look(e.rig.skeleton, name_is if name_is != "" else group, _doing(e), 1.0, (e as Node3D).global_position, -1, minds.get(e, ""))
		return
	for m: RefCounted in g.swarm.mobs:
		# (The ones a way off are drawn every other frame, and move by twice as much.)
		if m.skel != null and m.seen == 1 and is_instance_valid(m.body) and m.body.visible and not m.blown and m.fade < 0.99:
			_look(m.skel, m.kind, "%s %s%s%s" % [STATES[m.state], m.clip, " limp" if m.limp != null else "", " carrying" if m.carry >= 0 else ""], 2.0 if m.limp != null else 1.0, m.pos, m.id,
				"" if _env("TELL", "") == "" else "at %.3v yaw %.2f sep %.3v want %.2v moving %.2f ahead %.2f jam %.2f swelled %.2f lean %.2v" % [m.pos, m.yaw, m.sep, m.want, m.moving, m.ahead, m.jam, m.swelled, m.lean])
	for f: Node in g.fighters:
		if f.rig != null:
			_look(f.rig.skeleton, "keeper", _doing(f), 1.0, f.global_position, -1,
				"" if _env("TELL", "") == "" else "at %.3v vel %.2v push %.2v stick %.2v aim %.2v legs %.2f pressed %.3v crowded %s kick %.3f" % [f.global_position, f.velocity, f._push, f.ctl["move"], f.aim, f._legs, g.swarm.press_on(f.global_position, f.GIRTH), g.crowded(f), f._kick])
	for v: RefCounted in g.folk.all:
		if v.rig != null and is_instance_valid(v.rig) and v.rig.is_visible_in_tree():
			_look(v.rig.skeleton, "villager", "%s%s" % [["OUT", "RUNNING", "INSIDE", "CARRIED", "LOST"][v.state], "" if v.lead < 0 else " led"], 1.0, v.pos, -1,
				"" if _env("TELL", "") == "" else "%s at %.3v yaw %.2f making for %.2v at %.1f elbows %.2v there %s for %.1f s" % [v.id, v.pos, v.yaw, v.spot, v.moving, g.folk._elbows(v), v.did, v.out_t])

# The game up and under way, nobody at the controls.
func _start(mode: String) -> Node:
	var splash := root.get_node_or_null("StudioSplash")
	if splash != null:
		splash.queue_free()
	if mode == "hold":
		load("res://scenes/ui/horde_intro.gd").seen = true
		load("res://scenes/horde/horde.gd").frenzy = _env("FRENZY", "") != ""
		change_scene_to_file("res://scenes/horde/horde.tscn")
		for i in 600:
			await process_frame
			if current_scene != null and current_scene.get("swarm") != null and current_scene.is_node_ready():
				break
		var h := current_scene
		h._rng.seed = int(_env("SEED", "1"))
		h.pilot = load("res://tools/horde_bot.gd").ctl
		h.wave = int(_env("W", "4")) - 1
		h.level = 1 + h.wave
		h.phase_t = 0.1
		return h
	var players := root.get_node("Players")
	players.wanted = 1
	players.helpers = true
	var run := root.get_node("Run")
	if mode == "town":
		run.enter_harbour = true
	elif mode == "escape":
		run.enter_escape = true
	else:
		run.story_next = true
	change_scene_to_file({"town": "res://scenes/harbour.tscn", "escape": "res://scenes/escape.tscn"}.get(mode, "res://scenes/main.tscn"))
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.is_node_ready() and (current_scene.get("player") != null or current_scene.has_method("begin_run")):
			break
	var g := current_scene
	if mode == "rock":
		g.begin_run(false, 1)
	for i in 60:
		await physics_frame
	if mode != "escape":
		run.night = int(_env("W", "3"))
		var cycle := root.get_node("Cycle")
		cycle._enter(cycle.Phase.NIGHT)
		for p: Node in get_nodes_in_group("player"):
			p.ai = true
			for w: String in ["shotgun", "bow"]:
				p.arsenal.give(w)
	return g

func _go() -> void:
	var mode := _env("MODE", "hold")
	seed(int(_env("SEED", "1")))
	var g: Node = await _start(mode)
	while t < float(_env("SECS", "60")):
		await physics_frame
		if not is_instance_valid(g) or current_scene != g:
			print("the scene changed at %.1f s" % t)
			break
		if mode == "hold":
			if g.picking():
				g.choose(0, 1)
		else:
			paused = false
		t += 1.0 / 60.0
		_scan(g)
	print("%s: %.0f s, %d bodies watched, %d kinds of jump" % [mode, t, _bodies.size(), _found.size()])
	var keys := _found.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return _found[a][1] > _found[b][1] if a.get_slice(" ", 0) == b.get_slice(" ", 0) else a < b)
	for k: String in keys:
		var c: Array = _found[k]
		var kind := k.get_slice(" ", 0)
		print("%-7s %3d x  most %s  (%.2f s, at %.0f, %.0f, #%d)  %s" % [kind, c[0], ("%.0f deg" if kind == "WRUNG" else "%.2f m" if kind in ["JUMP", "FLICKER"] else "%.0f times") % c[1], c[2], (c[3] as Vector3).x, (c[3] as Vector3).z, c[4], k.trim_prefix(kind + " ")])
	quit()
