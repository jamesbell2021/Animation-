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

## The boathook: everything within reach and in front of them, thrown back.
const SWEEP_REACH := 3.0
const SWEEP_DMG := 28
const SWEEP_PUSH := 6.5
## Three blows, one after another if the key's pressed again in time (Player.FOLLOWS_ON): swept
## round from the right, back again from the left, and brought down over their heads. Each does
## what it does when the head of the hook gets there ("hit" in the clip's facts).
##   hurts   how hard, in SWEEP_DMGs         shoves  how far it sends them, in SWEEP_PUSHes
##   again   how long till the next (s)      arc     how far round it goes, each side (degrees)
##   step    how fast they step into it (m/s, dying away at STEP_DECAY): what the clips' feet
##           are made to, for somebody full size (Player.BLOWS)
const BLOWS := [
	{"clip": "swing", "hurts": 1.0, "shoves": 1.0, "again": 0.55, "arc": 85.0, "step": 2.2},
	{"clip": "swing2", "hurts": 1.0, "shoves": 1.0, "again": 0.55, "arc": 85.0, "step": 3.0},
	{"clip": "swing3", "hurts": 1.4, "shoves": 1.6, "again": 0.75, "arc": 60.0, "step": 3.4},
]
const STEP_DECAY := 10.0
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
	var at_from := f.shoots_from()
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
		var reach := swarm.shot_reach(at_from, d, float(g["reach"]))
		var got := swarm.ray(at_from, d, reach, float(g["width"]), int(g["pierce"]) + int(f.mod("pierce")))
		var end := reach
		for h: Array in got:
			var m: Mob = h[0]
			hits[m] = int(hits.get(m, 0)) + roundi(float(g["dmg"]) * f.mod("dmg"))
			dirs[m] = d
			end = float(h[1])
		if got.size() < int(g["pierce"]) + int(f.mod("pierce")):
			end = reach
		var to := at_from + d * end
		to.y = maxf(to.y - f.drop() * end, f.global_position.y + 0.15)
		game.fx.tracer(from, to, g["tracer"], 0.09 if pellets == 1 else 0.05)
		if end >= reach and reach < float(g["reach"]) - 0.5 and struck < 3:
			struck += 1
			game.fx.strike(to, d)
		if real and end >= reach:
			for b in f.get_tree().get_nodes_in_group("boarded"):
				if b.in_line(at_from, d, reach + 1.2):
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

## The head of the boathook getting there, for one of its blows (BLOWS).
static func sweep(f: Fighter, game: Node, real: bool, blow: Dictionary = BLOWS[0]) -> void:
	if float(blow["hurts"]) > 1.0:
		# Brought down on the cobbles in front of them.
		var at := f.global_position + f.aim * 1.9
		game.fx.ring(at, 1.7, Color(0.62, 0.72, 0.76))
	if not real:
		return
	var swarm: Swarm = game.swarm
	var reach: float = SWEEP_REACH * f.mod("sweep")
	var dmg: float = SWEEP_DMG * float(blow["hurts"]) * f.mod("dmg") * f.mod("hook")
	var hit := 0
	if _boards(f, reach * 0.75, minf(60.0, float(blow["arc"])), dmg):
		hit += 1
	for m: Mob in swarm.in_cone(f.global_position, f.aim, reach, float(blow["arc"])):
		var d := m.pos - f.global_position
		swarm.hurt(m, roundi(dmg), d, f.slot, SWEEP_PUSH * float(blow["shoves"]) * f.mod("push"))
		hit += 1
	if hit > 0:
		var heavy := float(blow["hurts"]) > 1.0
		Audio.sfx("hit", f.global_position, 1.0 if heavy else -1.0, 0.1)
		if f.local:
			Feel.shake((0.2 if heavy else 0.12) + 0.03 * minf(hit, 6.0))
			Feel.hitstop(0.06 if heavy else 0.035)

## The chest kick: the nearest few in front, off their feet and away.
const KICK_REACH := 2.4
const KICK_ARC := 40.0
const KICK_MOST := 3
## What a boot does to boards.
const KICK_BOARDS := 40.0
const KICK_CD := 0.9
const KICK_TIME := 0.28
## How long after the key the leg is out and the boot lands.
const KICK_LAND := 0.09

## The boot landing.
static func kick(f: Fighter, game: Node, real: bool) -> void:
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
	var n := Held.prop(GUN_DIR % kind, GUN_SCALE)
	if n == null:
		return _boxes(kind, Node3D.new())
	if not n.has_node("Tip"):
		var t := Node3D.new()
		t.name = "Tip"
		t.position = Vector3(0.0, 0.03, -0.4)
		n.add_child(t)
	return n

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
