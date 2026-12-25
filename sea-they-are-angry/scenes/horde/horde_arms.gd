class_name HordeArms
extends RefCounted
## What the keepers fight with in the fast game, and what a pull of the trigger does.
##
## Everyone carries the revolver, which never runs dry, and the boathook, which sweeps
## the ground clear round them. The rest are found in crates the sea leaves: each comes
## with so much ammunition and is thrown down when it's spent.
##
##   rate: shots a second; dmg: each bullet or pellet; pellets and spread (degrees);
##   reach (m); pierce: how many creatures one bullet goes through; push: the shove;
##   width: how fat the shot is (m); ammo: what a crate holds (0: never runs out)

const GUNS := {
	"revolver": {"name": "Webley revolver", "rate": 5.5, "dmg": 15, "pellets": 1, "spread": 2.5, "reach": 22.0, "pierce": 1, "push": 1.2, "width": 0.3, "ammo": 0,
		"sound": "revolver", "db": -3.0, "kick": 0.05, "shake": 0.05, "tracer": Color(1.0, 0.86, 0.55)},
	"shotgun": {"name": "Shotgun", "rate": 1.7, "dmg": 11, "pellets": 9, "spread": 30.0, "reach": 12.0, "pierce": 2, "push": 4.0, "width": 0.35, "ammo": 36,
		"sound": "shotgun", "db": 3.0, "kick": 0.16, "shake": 0.22, "flash": 1.9, "brass": 2, "tracer": Color(1.0, 0.8, 0.5)},
	"sten": {"name": "Sten gun", "rate": 13.0, "dmg": 10, "pellets": 1, "spread": 7.0, "reach": 19.0, "pierce": 1, "push": 0.8, "width": 0.3, "ammo": 260,
		"sound": "sten", "db": -4.0, "kick": 0.04, "shake": 0.04, "flash": 0.9, "brass": 1, "tracer": Color(1.0, 0.9, 0.6)},
	"harpoon": {"name": "Harpoon gun", "rate": 1.25, "dmg": 110, "pellets": 1, "spread": 0.0, "reach": 28.0, "pierce": 12, "push": 5.0, "width": 0.55, "ammo": 24,
		"sound": "harpoon", "db": 0.0, "kick": 0.2, "shake": 0.18, "flash": 0.7, "tracer": Color(0.75, 0.9, 1.0)},
	"flamer": {"name": "Flamer", "rate": 0.0, "dps": 70.0, "reach": 7.0, "half": 17.0, "burn": 3.0, "ammo": 100, "use": 9.0, "sound": "flamer"},
}
const ORDER := ["shotgun", "sten", "harpoon", "flamer"]

## The boathook's sweep: everything within reach in this arc, thrown back.
const SWEEP_REACH := 3.0
const SWEEP_ARC := 85.0
const SWEEP_DMG := 28
const SWEEP_PUSH := 6.5
const SWEEP_CD := 0.55
const SWEEP_TIME := 0.2
## A petrol bomb: thrown this far at most, a pool of fire this wide for this long.
const BOMB_REACH := 13.0
const BOMB_RADIUS := 3.2
const BOMB_DMG := 45
const BOMB_BURN := 4.0
const BOMB_FLIGHT := 0.45

## One trigger pull's worth for keeper `f`: the shot is drawn on every machine, and
## hurts only where `real` (alone, or the host of a LAN game).
static func fire(f: Fighter, game: Node, real: bool) -> void:
	var g: Dictionary = GUNS[f.gun]
	var from := f.muzzle()
	var aim := f.aim
	var pellets := int(g["pellets"])
	var spread := deg_to_rad(float(g["spread"]))
	var swarm: Swarm = game.swarm
	var hits := {}
	var dirs := {}
	var wood := {}
	var struck := 0
	for i in pellets:
		var a := 0.0
		if pellets > 1:
			a = -spread * 0.5 + spread * (float(i) + randf_range(0.15, 0.85)) / float(pellets)
		elif spread > 0.0:
			a = randf_range(-spread, spread) * 0.5
		var d := aim.rotated(Vector3.UP, a)
		var reach := swarm.shot_reach(from, d, float(g["reach"]))
		var got := swarm.ray(from, d, reach, float(g["width"]), int(g["pierce"]) + int(f.mod("pierce")))
		var end := reach
		for h: Array in got:
			var m: Mob = h[0]
			hits[m] = int(hits.get(m, 0)) + roundi(float(g["dmg"]) * f.mod("dmg"))
			dirs[m] = d
			end = float(h[1])
		if got.size() < int(g["pierce"]) + int(f.mod("pierce")):
			end = reach
		var to := from + d * end
		to.y = maxf(to.y - f.drop() * end, f.global_position.y + 0.15)
		game.fx.tracer(from, to, g["tracer"], 0.09 if pellets == 1 else 0.05)
		if end >= reach and reach < float(g["reach"]) - 0.5 and struck < 3:
			struck += 1
			game.fx.strike(to, d)
		if real and end >= reach:
			for b in f.get_tree().get_nodes_in_group("boarded"):
				if b.in_line(from, d, reach + 1.2):
					wood[b] = float(wood.get(b, 0.0)) + float(g["dmg"]) * f.mod("dmg")
	if real:
		for m: Mob in hits:
			swarm.hurt(m, hits[m], dirs[m], f.slot, float(g["push"]) * f.mod("push"))
		for b in wood:
			b.hurt(wood[b])
	game.fx.flash(from, aim, float(g.get("flash", 1.0)))
	if g.has("brass"):
		var side := aim.cross(Vector3.UP).normalized()
		var at := f.global_position + Vector3(0.0, 1.25, 0.0) + aim * 0.35
		game.fx.eject(at if f.eyes == null else from - aim * 0.35 + side * 0.12, side, int(g["brass"]) == 2, 1.0 if f.eyes == null else 0.4)
	Audio.sfx(String(g["sound"]), from, float(g["db"]), 0.07)
	f.kick(float(g["kick"]))
	if f.local:
		Feel.shake(float(g["shake"]))

## The flamer, while the trigger's held: burns what's in its cone, and sets it alight.
static func flame(f: Fighter, game: Node, real: bool, delta: float) -> void:
	if not real:
		return
	var g: Dictionary = GUNS["flamer"]
	var swarm: Swarm = game.swarm
	var reach := swarm.shot_reach(f.muzzle(), f.aim, float(g["reach"]))
	f.flame_acc += float(g["dps"]) * f.mod("dmg") * delta
	var n := int(f.flame_acc)
	if n <= 0:
		return
	f.flame_acc -= float(n)
	for m: Mob in swarm.in_cone(f.global_position, f.aim, reach, float(g["half"])):
		swarm.by_what = "fire"
		swarm.hurt(m, n, f.aim, f.slot, 0.15, true)
		swarm.set_alight(m, float(g["burn"]), f.slot)
	_boards(f, float(g["reach"]) * 0.6, float(g["half"]), float(n) * 0.6)

# Whatever's boarded up in the way of a blow (KegStore).
static func _boards(f: Fighter, reach: float, half_deg: float, dmg: float) -> bool:
	var hit := false
	for b in f.get_tree().get_nodes_in_group("boarded"):
		if b.in_reach(f.global_position, f.aim, reach, half_deg):
			b.hurt(dmg)
			hit = true
	return hit

## The boathook's sweep.
static func sweep(f: Fighter, game: Node, real: bool) -> void:
	Audio.sfx("swing", f.global_position, 0.0, 0.12)
	game.fx.arc(f.global_position + Vector3(0.0, 0.9, 0.0), f.aim, SWEEP_REACH * f.mod("sweep"), SWEEP_ARC)
	if not real:
		return
	var swarm: Swarm = game.swarm
	var hit := 0
	if _boards(f, SWEEP_REACH * f.mod("sweep") * 0.75, 60.0, SWEEP_DMG * f.mod("dmg") * f.mod("hook")):
		hit += 1
	for m: Mob in swarm.in_cone(f.global_position, f.aim, SWEEP_REACH * f.mod("sweep"), SWEEP_ARC):
		var d := m.pos - f.global_position
		swarm.hurt(m, roundi(SWEEP_DMG * f.mod("dmg") * f.mod("hook")), d, f.slot, SWEEP_PUSH * f.mod("push"))
		hit += 1
	if hit > 0:
		Audio.sfx("hit", f.global_position, -1.0, 0.1)
		if f.local:
			Feel.shake(0.12 + 0.03 * minf(hit, 6.0))
			Feel.hitstop(0.035)

## The chest kick: the nearest few in front, off their feet and away.
const KICK_REACH := 2.4
const KICK_ARC := 40.0
const KICK_MOST := 3
## What a boot does to boards.
const KICK_BOARDS := 40.0
const KICK_CD := 0.9
const KICK_TIME := 0.28

static func kick(f: Fighter, game: Node, real: bool) -> void:
	Audio.sfx("swing", f.global_position, 1.0, 0.2)
	var swarm: Swarm = game.swarm
	var got: Array = swarm.in_cone(f.global_position, f.aim, KICK_REACH, KICK_ARC)
	# With the sea behind them, the view follows them in.
	var over := f.global_position + f.aim * 5.5
	if not got.is_empty() and Terrain.height_at(over.x, over.z) < Terrain.SEA_LEVEL and not swarm.field.is_open(over.x, over.z):
		game.cam.glance(game.seats.find(f), f.aim)
	if not real:
		return
	got.sort_custom(func(a: Mob, b: Mob) -> bool: return Geo.flat_dist(a.pos, f.global_position) < Geo.flat_dist(b.pos, f.global_position))
	var n := 1 if _boards(f, KICK_REACH * 0.8, KICK_ARC, KICK_BOARDS) else 0
	for m: Mob in got:
		if n >= KICK_MOST:
			break
		var d := (m.pos - f.global_position)
		d.y = 0.0
		# Mostly the way the keeper faces, a little the way it stood.
		swarm.kick(m, (f.aim * 2.0 + d.normalized()).normalized(), f.slot, f.mod("push"))
		Achievements.count("kicks")
		n += 1
	if n > 0 and f.local:
		Feel.shake(0.3)
		Feel.hitstop(0.05)

# ---- how they look ----

## How big the guns are drawn. The keepers stand at 0.85 of life here, so this is a little
## large for them, to read from overhead, and still fits their hands.
const GUN_SCALE := 0.96
const GUN_DIR := "res://art/props/guns/%s.glb"

## A gun to hold (art/props/guns, built by art/source/props/build_guns.py): its grip at
## the origin, pointing along -Z, with "Tip" at its muzzle and, on a long gun, "Fore"
## where the other hand goes. Falls back to a few boxes if the model isn't there.
static func model(kind: String) -> Node3D:
	var n := Node3D.new()
	var path := GUN_DIR % kind
	var scene := load(path) as PackedScene if ResourceLoader.exists(path) else null
	if scene == null:
		return _boxes(kind, n)
	var inst := scene.instantiate() as Node3D
	# The model points along +Z as it comes in: turn it round, then stand its grip on
	# the origin.
	var turned := Node3D.new()
	turned.rotation.y = PI
	turned.scale = Vector3.ONE * GUN_SCALE
	n.add_child(turned)
	turned.add_child(inst)
	var marks := {}
	for key: String in ["Grip", "Fore", "Tip"]:
		# Blender numbers repeated names (Fore.001): go by how the name begins.
		for c in inst.find_children("*", "Node3D", true, false):
			if String(c.name).begins_with(key):
				marks[key] = _rel(turned, c as Node3D).origin
				break
	var grip: Vector3 = marks.get("Grip", Vector3.ZERO)
	inst.position -= grip
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for key: String in ["Tip", "Fore"]:
		if marks.has(key):
			var p := Node3D.new()
			p.name = key
			# In the holder's own space (turned and scaled).
			p.position = turned.transform * ((marks[key] as Vector3) - grip)
			if key == "Fore" and kind == "sten":
				# Round the barrel's jacket, in front of the magazine.
				p.position = Vector3(0.0, 0.0565, -0.285) * GUN_SCALE
			n.add_child(p)
	if not marks.has("Tip"):
		var t := Node3D.new()
		t.name = "Tip"
		t.position = Vector3(0.0, 0.03, -0.4)
		n.add_child(t)
	n.set_meta("two_handed", marks.has("Fore"))
	return n

static func _rel(from: Node3D, to: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var node: Node = to
	while node != null and node != from:
		if node is Node3D:
			t = (node as Node3D).transform * t
		node = node.get_parent()
	return t

static func _boxes(kind: String, n: Node3D) -> Node3D:
	var steel := Look.flat_mat(Color(0.16, 0.17, 0.2), 0.35)
	steel.metallic = 0.7
	var long := kind != "revolver"
	_part(n, Vector3(0.04, 0.05, 0.7 if long else 0.2), Vector3(0.0, 0.02, -0.3 if long else -0.1), steel)
	var t := Node3D.new()
	t.name = "Tip"
	t.position = Vector3(0.0, 0.02, -0.66 if long else -0.2)
	n.add_child(t)
	if long:
		var f := Node3D.new()
		f.name = "Fore"
		f.position = Vector3(0.0, 0.0, -0.3)
		n.add_child(f)
	n.set_meta("two_handed", long)
	return n

static func _part(parent: Node3D, size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var mi := Geo.box(parent, size, Color.WHITE, at)
	mi.material_override = mat
	return mi
