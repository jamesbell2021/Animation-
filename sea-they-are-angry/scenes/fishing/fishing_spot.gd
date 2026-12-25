class_name FishingSpot
extends Node3D
## A rod left standing where there's fish to be had: at the end of the pier in Kirkhaven,
## and by the garden on the rock. By day, with one person playing on this machine, [E]
## takes it up and the keeper fishes (Fishing) until they've had enough: what they keep
## goes in the store as food. The day goes on while they're at it, at half its pace. The
## light going, [E] again, or anything laying a hand on them puts it down.
##
## The node stands where the keeper will, facing out to sea.

## A sea rougher than this (Weather.storm_now), and there's no fishing.
const ROUGH := 0.32
## How fast the day goes with a line in the water.
const PACE := 0.5
## Once it's dusk, how long a line that's still out is left out.
const LAST := 2.4

## Where it is, in the prompt: "off the pier".
var where := "off the pier"
## Something to stand the rod against, where there isn't a wall.
var stake := false
var fishing: Fishing
var keeper: Player
## What this sitting's put in the store.
var food := 0

var _rod: Node3D
var _box: Node3D
var _hud_was := true
var _dusk_t := 0.0
## The names over people's heads and the like, out of the picture meanwhile: [label, layers].
var _labels: Array = []

func _init(p_where: String = "off the pier", p_stake: bool = false) -> void:
	where = p_where
	stake = p_stake

func _ready() -> void:
	add_to_group("interactable")
	_box = Fishing.fish_box()
	add_child(_box)
	# (Back from the edge on the rock, where the turf hangs over it.)
	_box.position = _down(Vector3(-1.15, 0.0, 1.05 if stake else 0.19))
	_box.rotation.y = 0.22
	_build_rod()

func _exit_tree() -> void:
	if fishing != null:
		_let_go()

# A place by the rod, set on the ground there.
func _down(at: Vector3) -> Vector3:
	var p := global_transform * at
	return Vector3(at.x, Terrain.height_at(p.x, p.z) - global_position.y, at.z)

# ---- taking it up ----

## Whether there's fishing to be had at all just now (not here, or not by this keeper).
func open_to(p: Node) -> bool:
	return fishing == null and Run.active and Cycle.phase == Cycle.Phase.DAY and Players.wanted == 1 \
		and not Net.online() and p is Player and not (p as Player).ai and not (p as Player).downed

func interact_prompt() -> String:
	return ""

func prompt_for(p: Node) -> String:
	if not open_to(p):
		return ""
	if Weather.storm_now > ROUGH:
		return "Too rough to fish %s today" % where
	return "[E] Fish %s" % where

func interact(p: Node) -> bool:
	if not open_to(p) or Weather.storm_now > ROUGH:
		return false
	keeper = p as Player
	food = 0
	_dusk_t = 0.0
	keeper.take_rod(self)
	var main := get_tree().current_scene
	fishing = Fishing.new()
	fishing.may_stop = true
	get_parent().add_child(fishing)
	fishing.global_transform = Transform3D.IDENTITY
	fishing.wildlife = main.get("wildlife")
	fishing.begin(keeper, keeper.rig, global_rotation.y, Vector3.INF, _box)
	fishing.hud.worth = worth_text
	fishing.stopped.connect(put_down)
	fishing.boxed.connect(_on_boxed)
	CameraDirector.step_aside(true)
	var hud = main.get("hud")
	if hud != null:
		_hud_was = hud.visible
		hud.visible = false
	_labels = []
	for l: Label3D in main.find_children("*", "Label3D", true, false):
		_labels.append([l, l.layers])
		l.layers = CharacterRig.marks_bit(0)
	Cycle.pace = PACE
	_rod.visible = false
	Run.heard["rod_here" if Run.chapter == 1 else "rod"] = 1
	Events.did.emit("fish", keeper)
	return true

func _physics_process(delta: float) -> void:
	if fishing == null:
		return
	if not is_instance_valid(keeper) or not Run.active or keeper.downed or Net.online():
		put_down()
		return
	# Up to the edge.
	var to := Vector3(global_position.x, keeper.global_position.y, global_position.z)
	keeper.global_position = keeper.global_position.move_toward(to, delta * 3.2)
	var day := Cycle.phase == Cycle.Phase.DAY
	fishing.hud.clock = Cycle.progress() * 0.86 if day else 1.0
	fishing.angler.late = clampf(Cycle.progress() * 0.8, 0.0, 1.0) if day else 1.0
	if day:
		return
	# The light's going: nothing more will bite, and whatever's on is the last of it.
	if _dusk_t == 0.0:
		fishing.angler.dead = true
		fishing.hud.quiet = true
		fishing.hud.tell("The light's going.", 3.5)
	_dusk_t += delta
	if Cycle.phase == Cycle.Phase.NIGHT or (_dusk_t > LAST and not fishing.angler.busy()):
		put_down()

# ---- putting it down ----

## Enough. What's been caught is in the store already.
func put_down() -> void:
	if fishing == null:
		return
	var n := fishing.caught.size()
	var hurt := is_instance_valid(keeper) and (keeper.downed or keeper.hp <= 0)
	_let_go()
	if n > 0 and not hurt and Run.active:
		Events.message.emit("%d fish.  +%d food in the store." % [n, food])

func _let_go() -> void:
	var f := fishing
	fishing = null
	if is_instance_valid(f):
		f.queue_free()
	for c in _box.get_children():
		if c.has_meta("fish"):
			c.queue_free()
	for l: Array in _labels:
		if is_instance_valid(l[0]):
			(l[0] as Label3D).layers = int(l[1])
	_labels = []
	_rod.visible = true
	Cycle.pace = 1.0
	CameraDirector.step_aside(false)
	if is_instance_valid(keeper):
		keeper.leave_rod()
	keeper = null
	var main := get_tree().current_scene if is_inside_tree() else null
	if main == null:
		return
	var cam = main.get("camera")
	if cam is Camera3D and is_instance_valid(cam) and (cam as Camera3D).is_inside_tree():
		(cam as Camera3D).make_current()
	var hud = main.get("hud")
	if hud != null and is_instance_valid(hud):
		hud.visible = _hud_was

# ---- the catch ----

## What's put in the store for one: [kind, how many], or [].
static func worth(what: Dictionary) -> Array:
	var kg := float(what.get("kg", 0.0))
	match String(what["id"]):
		"weed":
			return ["seaweed", 1]
		"crab":
			return ["food", 1]
		"boot":
			return []
	return ["food", 1 if kg < 1.5 else (2 if kg < 5.0 else (3 if kg < 12.0 else 5))]

func worth_text(what: Dictionary) -> String:
	var w := worth(what)
	return "" if w.is_empty() else "+%d %s for the store" % [int(w[1]), Stock.word(String(w[0]))]

func _on_boxed(what: Dictionary) -> void:
	var w := worth(what)
	if w.is_empty():
		return
	Stock.add(String(w[0]), int(w[1]))
	if String(w[0]) == "food":
		food += int(w[1])

# ---- what's seen of it ----

# The rod on its butt, leant back over the water, its float hooked in the bottom ring.
func _build_rod() -> void:
	_rod = Node3D.new()
	_rod.name = "Rod"
	add_child(_rod)
	var k := MeshKit.new()
	var butt := _down(Vector3(1.05, 0.0, 0.42)) + Vector3(0.0, 0.02, 0.0)
	var rest := butt + Vector3(0.25, 0.84, -0.54)
	var d := (rest - butt).normalized()
	if stake:
		# An iron stake with a fork to it, driven into the rock.
		k.rod("rust", rest + Vector3(0.0, -1.05, -0.02), rest + Vector3(0.0, -0.05, -0.02), 0.016, Color(0.62, 0.52, 0.46), 8)
		for s: float in [-1.0, 1.0]:
			k.rod("rust", rest + Vector3(0.0, -0.07, -0.02), rest + Vector3(s * 0.055, 0.07, -0.02), 0.011, Color(0.62, 0.52, 0.46), 6)
	# Cork, the reel seat, and the cane going away to nothing.
	k.rod("timber", butt, butt + d * 0.10, 0.019, Color(0.10, 0.10, 0.10), 9)
	k.rod("timber", butt + d * 0.10, butt + d * 0.62, 0.0165, Color(0.78, 0.60, 0.40), 9)
	k.rod("iron", butt + d * 0.40, butt + d * 0.52, 0.0185, Color(0.55, 0.56, 0.58), 9)
	var from := butt + d * 0.62
	var long := Angler.ROD - 0.62
	for i in 6:
		var a := float(i) / 6.0
		var b := float(i + 1) / 6.0
		var sag := Vector3(0.0, -0.10, 0.0)
		k.rod("wood", from + d * long * a + sag * a * a, from + d * long * b + sag * b * b, lerpf(0.0105, 0.0035, a), Color(0.42, 0.24, 0.12), 7, lerpf(0.0105, 0.0035, b))
	var side := d.cross(Vector3.UP).normalized()
	var under := side.cross(d).normalized()
	for t: float in [0.06, 0.30, 0.52, 0.72, 0.90, 1.0]:
		var at := from + d * long * t + Vector3(0.0, -0.10 * t * t, 0.0)
		k.torus("iron", lerpf(0.022, 0.007, t), 0.0022, at - under * lerpf(0.030, 0.010, t), Color(0.72, 0.72, 0.70), Basis(side, d, side.cross(d)), 10, 4)
	# The reel, under it.
	var r := butt + d * 0.46 - under * 0.062
	k.rod("iron", r - side * 0.026, r + side * 0.026, 0.046, Color(0.20, 0.22, 0.24), 14)
	k.rod("iron", r - side * 0.031, r + side * 0.031, 0.022, Color(0.72, 0.60, 0.30), 10)
	k.rod("iron", r + side * 0.030, r + side * 0.034 + d * 0.036, 0.004, Color(0.62, 0.62, 0.62), 5)
	k.rod("wood", r + side * 0.030 + d * 0.036, r + side * 0.052 + d * 0.036, 0.007, Color(0.12, 0.08, 0.06), 6)
	# The line down to the float, hitched there out of the way.
	var hitch := from + d * long * 0.06 - under * 0.03
	k.rod("rope", hitch + Vector3(0.0, 0.0, 0.0), hitch + Vector3(0.02, -0.30, 0.0), 0.0012, Color(0.85, 0.85, 0.80), 3)
	k.rod("paint", hitch + Vector3(0.02, -0.30, 0.0), hitch + Vector3(0.024, -0.37, 0.0), 0.022, Color(0.90, 0.30, 0.08), 10, 0.012)
	k.rod("paint", hitch + Vector3(0.024, -0.37, 0.0), hitch + Vector3(0.028, -0.43, 0.0), 0.022, Color(0.92, 0.90, 0.84), 10, 0.010)
	k.finish(_rod)
	# A tin bucket for bait, whichever way the rod is.
	var b := MeshKit.new()
	var at := _down(Vector3(-0.40, 0.0, 1.10 if stake else 0.62))
	b.cyl("iron", 0.135, 0.105, 0.24, at + Vector3(0.0, 0.12, 0.0), Color(0.62, 0.66, 0.68), 16)
	b.torus("iron", 0.137, 0.007, at + Vector3(0.0, 0.24, 0.0), Color(0.70, 0.73, 0.75), Basis.IDENTITY, 18, 5)
	b.cyl("timber", 0.126, 0.126, 0.012, at + Vector3(0.0, 0.238, 0.0), Color(0.20, 0.13, 0.09), 14)
	b.hang("iron", at + Vector3(-0.137, 0.235, 0.0), at + Vector3(0.137, 0.235, 0.0), 0.10, 0.004, Color(0.45, 0.46, 0.47), 8, 5)
	b.finish(self)
