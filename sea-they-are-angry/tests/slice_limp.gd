extends SceneTree
## A body gone limp stays a body: every kind of creature, a keeper and a villager, knocked
## down from all round and as hard as the game does it, never comes apart at the joints, never
## whirls, is thrown the way the blow went and lies still at the end.
## godot --headless --fixed-fps 60 --path . --script res://tests/slice_limp.gd

const KINDS := {
	"drowned": [2.5, 1.0], "bloated": [4.0, 1.5], "smotherer": [2.0, 0.7], "crab": [8.0, 1.0], "squid": [0.8, 1.0],
	"callum_keeper": [2.5, 1.0], "folk_baird": [2.5, 1.0],
}
const EACH := 8
## The most a joint may come apart (m), how long any part may go on whirling (s), and how fast
## anything may still be moving after three seconds (m/s).
const APART := 0.10
const WHIRL := 9.5
const WHIRL_FOR := 1.2
const STILL := 0.6

var fails := 0

func check(ok: bool, what: String) -> void:
	print("%s %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		fails += 1

func _init() -> void:
	_go.call_deferred()

func _bone(pb: PhysicalBone3D) -> Transform3D:
	return pb.global_transform * pb.body_offset.affine_inverse()

# The worst gap between where a part's joint is and where what it hangs on has it.
func _apart(limp: RefCounted, sk: Skeleton3D) -> float:
	var worst := 0.0
	for j in limp._joints:
		var i := sk.find_bone(j.part.bone_name)
		var local := Transform3D.IDENTITY
		while i >= 0 and sk.get_bone_name(i) != j.on.bone_name:
			local = sk.get_bone_rest(i) * local
			i = sk.get_bone_parent(i)
		worst = maxf(worst, (_bone(j.on) * local.origin).distance_to(_bone(j.part).origin))
	return worst

func _go() -> void:
	seed(7)
	var world := Node3D.new()
	root.add_child(world)
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(300, 2, 300)
	cs.shape = box
	cs.position.y = -1.0
	ground.add_child(cs)
	world.add_child(ground)
	var rig_class: GDScript = load("res://scenes/util/character_rig.gd")
	var phys := {"crab": load("res://scenes/enemies/crab.gd").PHYS, "squid": load("res://scenes/enemies/squid.gd").PHYS}
	var all: Array = []
	var row := 0
	for kind: String in KINDS:
		for k in EACH:
			var rig: Node3D = rig_class.create(kind)
			if rig == null:
				continue
			world.add_child(rig)
			if phys.has(kind):
				rig.physics = phys[kind]
			rig.mass = KINDS[kind][0]
			rig.thickness = KINDS[kind][1]
			rig.position = Vector3(float(k) * 16.0 - 60.0, 0.0, float(row) * 16.0 - 50.0)
			rig.rotation.y = float(k) * 1.7
			rig.locomote([0.0, 1.5, 3.5][k % 3])
			all.append({"kind": kind, "rig": rig, "from": rig.position, "apart": 0.0, "whirl": 0, "was": {}, "k": k, "way": Vector3.ZERO})
		row += 1
	for i in 15:
		await physics_frame
	for a in all:
		var turn := float(a["k"]) * TAU / float(EACH) + 0.3
		a["way"] = Vector3(cos(turn), 0.0, sin(turn))
		var fast: float = [3.0, 5.0, 7.5][int(a["k"]) % 3]
		a["rig"].shot("stagger_back")
		a["rig"].ragdoll((a["way"] + Vector3.UP * 0.35) * fast * a["rig"].body_weight(), "chest", 0.1)
		a["rig"].stay_down()
	for i in 190:
		await physics_frame
		for a in all:
			var limp: RefCounted = a["rig"]._limp
			if limp == null:
				continue
			a["apart"] = maxf(a["apart"], _apart(limp, a["rig"].skeleton))
			# (How far each part has really turned since the last tick.)
			var most := 0.0
			var was: Dictionary = a["was"]
			for pb: PhysicalBone3D in limp.parts:
				var q := pb.global_basis.get_rotation_quaternion()
				if was.has(pb):
					most = maxf(most, q.angle_to(was[pb]) * 60.0)
				was[pb] = q
			if most > WHIRL:
				a["whirl"] += 1
	for kind: String in KINDS:
		var apart := 0.0
		var whirl := 0
		var least := INF
		var off := 0.0
		var going := 0.0
		var sunk := 0.0
		var n := 0
		for a in all:
			if a["kind"] != kind:
				continue
			n += 1
			apart = maxf(apart, a["apart"])
			whirl = maxi(whirl, a["whirl"])
			var limp: RefCounted = a["rig"]._limp
			var went: Vector3 = limp.middle() - a["from"]
			went.y = 0.0
			least = minf(least, went.length())
			off = maxf(off, rad_to_deg(went.angle_to(a["way"])))
			going = maxf(going, limp.going().length())
			sunk = minf(sunk, limp.lowest())
		print("%s, %d of them" % [kind, n])
		check(n == EACH, "the model's there")
		check(apart < APART, "no joint comes apart (%.0f cm at worst)" % (apart * 100.0))
		check(float(whirl) / 60.0 < WHIRL_FOR, "nothing whirls for long (%.1f s at worst)" % (float(whirl) / 60.0))
		check(least > 0.8 and off < 40.0, "each is thrown the way the blow went (%.1f m at least, %.0f degrees off at most)" % [least, off])
		check(going < STILL and sunk > -0.15, "and lies still on the ground after three seconds (%.2f m/s)" % going)
	# A blow to one that's down moves it again; and it gets back up when it's told to.
	var last: Node3D = all[0]["rig"]
	var at: Vector3 = last._limp.middle()
	last.ragdoll(Vector3(5.0, 2.0, 0.0) * last.body_weight(), "chest")
	for i in 60:
		await physics_frame
	check(last._limp.middle().distance_to(at) > 0.8, "a blow moves one that's lying down (%.1f m)" % last._limp.middle().distance_to(at))
	last.get_up(0.3)
	for i in 40:
		await physics_frame
	check(not last.is_ragdoll() and last._limp == null, "and it gets up again")
	print("ALL PASS" if fails == 0 else "FAILED %d" % fails)
	quit(1 if fails > 0 else 0)
