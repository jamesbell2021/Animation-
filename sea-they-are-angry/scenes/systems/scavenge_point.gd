class_name ScavengePoint
extends Node3D

const COLORS := {
	"driftwood": Color(0.5, 0.38, 0.22),
	"scrap": Color(0.55, 0.35, 0.25),
	"bio": Color(0.3, 0.9, 0.9),
	"seaweed": Color(0.2, 0.5, 0.3),
	"oil": Color(0.45, 0.2, 0.12),
}

var kind := "driftwood"
var amount := 1
var available := true
## Washed up once (an oil drum): gone for good when gathered.
var once := false
## Lamp fuel somebody's put up in jars, not found on the shore.
var bottled := false
var _mesh: Node3D

func _init(p_kind: String = "driftwood", p_amount: int = 1) -> void:
	kind = p_kind
	amount = p_amount

func _ready() -> void:
	add_to_group("interactable")
	_mesh = Node3D.new()
	add_child(_mesh)
	match kind:
		"driftwood":
			_build_driftwood()
		"scrap":
			_build_scrap()
		"bio":
			_build_bio()
		"diesel":
			_build_diesel()
		"notes":
			_build_notes()
		"shells":
			_build_shells()
		"arrows":
			_build_arrows()
		"seaweed":
			_build_seaweed()
		"oil":
			_build_oil()
		_:
			Geo.box(_mesh, Vector3(0.9, 0.35, 0.6), COLORS.get(kind, Color.GRAY), Vector3(0.0, 0.175, 0.0))
	Bake.fold(_mesh)
	rotation.y = randf() * TAU
	Cycle.phase_changed.connect(_on_phase_changed)

# A limb the sea has had for a year: crooked, tapering, worn smooth and grey, its
# branches broken off short.
func _log(k: MeshKit, length: float, radius: float, pos: Vector3, yaw: float, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var turn := Basis(Vector3.UP, yaw)
	var tint := Color(0.56, 0.5, 0.42).darkened(0.12 * rng.randf())
	var last := pos + turn * Vector3(-length * 0.5, 0.0, 0.0)
	var parts := 6
	for i in parts:
		var t := float(i + 1) / float(parts)
		var bend := Vector3(0.0, sin(t * 5.0 + float(seed_value)) * 0.025, sin(t * 3.4 + float(seed_value) * 2.0) * 0.08) * length
		var next := pos + turn * (Vector3((t - 0.5) * length, 0.0, 0.0) + bend)
		var r0 := radius * lerpf(1.0, 0.45, float(i) / float(parts)) * (1.0 + 0.12 * sin(float(i) * 2.3))
		var r1 := radius * lerpf(1.0, 0.45, t) * (1.0 + 0.12 * sin(float(i + 1) * 2.3))
		var d := (next - last).normalized()
		var across := d.cross(Vector3.UP).normalized()
		k.cyl("timber", r0, r1, last.distance_to(next) + 0.01, (last + next) * 0.5, tint, 9, Basis(across, d, across.cross(d)), 0.0, TAU, true)
		if i == 1 or i == 3:
			var a := rng.randf_range(0.2, 2.6)
			var out := (across * cos(a) + across.cross(d) * -sin(a) * signf((across.cross(d)).y) * -1.0 + d * 0.8).normalized()
			k.cyl("timber", r1 * 0.5, r1 * 0.22, radius * 2.6, next + out * radius * 1.3, tint.darkened(0.08), 6, _along(out), 0.0, TAU, true)
		last = next

static func _along(d: Vector3) -> Basis:
	var across := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
	return Basis(across, d, across.cross(d))

func _build_driftwood() -> void:
	var k := MeshKit.new()
	_log(k, 1.35, 0.12, Vector3(0.0, 0.1, 0.0), 0.0, 3)
	_log(k, 0.95, 0.085, Vector3(0.1, 0.07, 0.27), 0.5, 8)
	_log(k, 0.75, 0.075, Vector3(-0.15, 0.26, 0.08), -0.35, 5)
	k.finish(_mesh)

# A buckled hatch cover of rusted plate, a length of pipe and a chain washed up with it.
func _build_scrap() -> void:
	var k := MeshKit.new()
	var turn := Basis(Vector3.UP, 0.3) * Basis(Vector3.BACK, 0.14)
	var at := Vector3(-0.1, 0.18, 0.0)
	for f: Array in [[Vector3(0.55, 0.03, 0.45), Vector3(0.0, 0.17, 0.0)], [Vector3(0.55, 0.34, 0.03), Vector3(0.0, 0.0, 0.21)], [Vector3(0.55, 0.34, 0.03), Vector3(0.0, 0.0, -0.21)], [Vector3(0.03, 0.34, 0.45), Vector3(0.26, 0.0, 0.0)], [Vector3(0.03, 0.34, 0.45), Vector3(-0.26, 0.0, 0.0)]]:
		k.bevelled("rust", f[0], at + turn * (f[1] as Vector3), Color(0.8, 0.72, 0.68), turn, 0.01)
	for i in 8:
		k.box("rust", Vector3(0.024, 0.024, 0.024), at + turn * Vector3(-0.23 + 0.066 * float(i), 0.14, 0.23), Color(0.6, 0.5, 0.46), turn)
	k.torus("rust", 0.07, 0.014, at + turn * Vector3(0.05, 0.19, 0.0), Color(0.6, 0.5, 0.46), turn * Basis(Vector3.RIGHT, 0.5), 12, 5)
	var lean := Basis(Vector3.UP, 0.2) * Basis(Vector3.BACK, 0.17)
	k.bevelled("iron", Vector3(0.7, 0.03, 0.5), Vector3(0.28, 0.07, 0.16), Color(0.25, 0.25, 0.26), lean, 0.008)
	for x: float in [-0.25, 0.25]:
		k.bevelled("rust", Vector3(0.05, 0.05, 0.5), Vector3(0.28, 0.1, 0.16) + lean * Vector3(x, 0.0, 0.0), Color(0.62, 0.56, 0.52), lean, 0.008)
	var p0 := Vector3(-0.3, 0.09, -0.12)
	var p1 := Vector3(0.36, 0.09, -0.52)
	k.rod("rust", p0, p1, 0.065, Color(0.62, 0.58, 0.56), 12)
	k.rod("rust", p1, p1.lerp(p0, 0.08), 0.09, Color(0.55, 0.5, 0.48), 12)
	k.rod("paint", p1 + (p1 - p0) * 0.001, p1 + (p1 - p0) * 0.006, 0.05, Color(0.02, 0.02, 0.02), 10)
	for i in 9:
		var q := Vector3(0.45 - 0.05 * float(i), 0.04, 0.3 + 0.12 * sin(float(i) * 0.7))
		k.torus("rust", 0.032, 0.011, q, Color(0.5, 0.42, 0.38), Basis(Vector3.UP, float(i) * 0.7) * Basis(Vector3.RIGHT, 0.2 if i % 2 == 0 else 1.3), 8, 4)
	k.finish(_mesh)

# A heap of wet kelp: straps of weed and their stalks slumped over a rock.
func _build_seaweed() -> void:
	Look.rock(_mesh, 61, Vector3(0.6, 0.3, 0.5), Vector3(0.0, 0.05, 0.0), Look.STONE, 0.2)
	var k := MeshKit.new()
	var dark := Color(0.12, 0.14, 0.05)
	for i in 26:
		var a := float(i) * 2.4
		var h := fposmod(sin(float(i) * 12.99) * 43758.5, 1.0)
		var dir := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3(-dir.z, 0.0, dir.x)
		var w := 0.045 + 0.04 * h
		var l := 0.35 + 0.35 * h
		var col := dark.lerp(Color(0.32, 0.26, 0.08), h * 0.7)
		var prev := Vector3(0.0, 0.2 + 0.05 * h, 0.0) + dir * 0.03
		var parts := 5
		for j in parts:
			var t := float(j + 1) / float(parts)
			var next := dir * (0.03 + l * t) + side * 0.07 * sin(t * 5.0 + a) + Vector3(0.0, maxf(0.015, 0.22 + 0.05 * h - 0.3 * t * t + 0.02 * sin(t * 14.0 + a)), 0.0)
			var w0 := w * (1.0 if j > 0 else 0.4)
			var w1 := w * (1.0 - 0.75 * float(j == parts - 1))
			var q := [prev - side * w0, prev + side * w0, next + side * w1, next - side * w1]
			var c := col.lightened(0.12 * float(j % 2))
			k.quad("wet", q[0], q[1], q[2], q[3], c)
			k.quad("wet", q[1], q[0], q[3], q[2], c.darkened(0.2))
			prev = next
	for i in 5:
		var a := float(i) * 1.26 + 0.5
		k.hang("wet", Vector3(0.0, 0.24, 0.0), Vector3(cos(a) * 0.42, 0.03, sin(a) * 0.42), -0.05, 0.016, Color(0.3, 0.22, 0.08), 4, 5)
	k.finish(_mesh, {"wet": Look.vertex_mat(0.25)})

# A rusted oil drum on its side in the shingle, with a rainbow-black slick round it.
func _build_oil() -> void:
	var k := MeshKit.new()
	var lie := Basis(Vector3.BACK, PI * 0.5) * Basis(Vector3.UP, 0.4)
	var mid := Vector3(0.0, 0.25, 0.0)
	var paint := Color(0.42, 0.46, 0.5)
	k.cyl("rust", 0.29, 0.29, 0.84, mid, paint, 20, lie)
	for y: float in [-0.42, -0.14, 0.14, 0.42]:
		k.torus("rust", 0.293, 0.016, mid + lie * Vector3(0.0, y, 0.0), Color(0.62, 0.5, 0.44), lie, 20, 5)
	k.cyl("iron", 0.035, 0.035, 0.04, mid + lie * Vector3(0.17, -0.42, 0.05), Color(0.1, 0.1, 0.1), 8, lie)
	k.finish(_mesh)
	var slick := Geo.cyl(_mesh, 0.75, 0.01, Color.WHITE, Vector3(0.15, 0.02, 0.1))
	var m := Look.flat_mat(Color(0.04, 0.04, 0.05), 0.05)
	m.metallic = 0.8
	slick.material_override = m

# A dented tin of twelve-bore cartridges, a few red cases spilled from it.
func _build_shells() -> void:
	var k := MeshKit.new()
	k.bevelled("iron", Vector3(0.26, 0.1, 0.18), Vector3(0.0, 0.05, 0.0), Color(0.3, 0.35, 0.28), Basis.IDENTITY, 0.01)
	k.bevelled("iron", Vector3(0.27, 0.02, 0.19), Vector3(-0.1, 0.1, -0.05), Color(0.34, 0.39, 0.31), Basis(Vector3.BACK, 0.9), 0.006)
	k.box("paint", Vector3(0.14, 0.06, 0.004), Vector3(0.0, 0.05, 0.091), Color(0.78, 0.7, 0.45))
	for i in 5:
		var a := Vector3(0.17 + 0.045 * float(i % 3), 0.028, -0.09 + 0.05 * float(i))
		var d := Vector3(cos(float(i) * 1.3), 0.0, sin(float(i) * 1.3))
		k.rod("paint", a - d * 0.02, a + d * 0.045, 0.02, Color(0.7, 0.13, 0.1), 10)
		k.rod("iron", a - d * 0.034, a - d * 0.018, 0.021, Color(0.72, 0.56, 0.22), 10)
	k.finish(_mesh)
	Look.twinkle(_mesh, Vector3(0.0, 0.16, 0.0), Color(1.0, 0.85, 0.6))

# A rusted tin box, its lid off, a sheaf of damp pages in it.
func _build_notes() -> void:
	var k := MeshKit.new()
	for f: Array in [[Vector3(0.32, 0.02, 0.22), Vector3(0.0, 0.01, 0.0)], [Vector3(0.32, 0.12, 0.012), Vector3(0.0, 0.06, 0.11)], [Vector3(0.32, 0.12, 0.012), Vector3(0.0, 0.06, -0.11)], [Vector3(0.012, 0.12, 0.22), Vector3(0.16, 0.06, 0.0)], [Vector3(0.012, 0.12, 0.22), Vector3(-0.16, 0.06, 0.0)]]:
		k.box("rust", f[0], f[1], Color(0.78, 0.72, 0.68))
	k.bevelled("rust", Vector3(0.34, 0.03, 0.24), Vector3(-0.27, 0.09, 0.02), Color(0.78, 0.72, 0.68), Basis(Vector3.BACK, 1.0), 0.008)
	for i in 5:
		k.box("paint", Vector3(0.19, 0.004, 0.26), Vector3(0.03 * float(i - 1), 0.115 + 0.009 * float(i), 0.0), Color(0.84, 0.79, 0.64).darkened(0.06 * float(i % 2)), Basis(Vector3.UP, 0.22 * float(i - 2)) * Basis(Vector3.BACK, 0.05 * float(i - 2)))
	k.finish(_mesh)
	Look.twinkle(_mesh, Vector3(0.0, 0.2, 0.0), Color(0.95, 0.9, 0.7))

# A jerrycan of diesel washed up from somewhere, half on its side in the shingle.
func _build_diesel() -> void:
	var k := MeshKit.new()
	k.xf = Transform3D(Basis.from_euler(Vector3(0.0, 0.6, 0.35)), Vector3(0.0, 0.2, 0.0))
	var paint := Color(0.3, 0.34, 0.2)
	k.bevelled("iron", Vector3(0.17, 0.42, 0.32), Vector3.ZERO, paint, Basis.IDENTITY, 0.03)
	k.box("iron", Vector3(0.176, 0.4, 0.012), Vector3.ZERO, paint.darkened(0.3))
	for s: float in [-1.0, 1.0]:
		for t: float in [-1.0, 1.0]:
			k.timber("iron", Vector3(s * 0.087, -0.14, t * 0.1), Vector3(s * 0.087, 0.12, -t * 0.1), 0.022, 0.012, paint.lightened(0.08), Vector3(s, 0.0, 0.0), 0.004)
	for z: float in [-0.12, -0.05, 0.02]:
		k.rod("iron", Vector3(-0.045 + (z + 0.05) * 0.6, 0.25, -0.12), Vector3(-0.045 + (z + 0.05) * 0.6, 0.25, 0.03), 0.01, paint.darkened(0.15), 6)
	k.rod("iron", Vector3(0.0, 0.2, 0.1), Vector3(0.0, 0.265, 0.125), 0.035, Color(0.18, 0.18, 0.17), 10)
	k.finish(_mesh)

# What glows in the sea's creatures: a clutch of it stuck to the shingle, or, where somebody
# sells it, four sweetie jars of it in a crate.
func _build_bio() -> void:
	if bottled:
		_mesh.add_child(LootLook.piece("jars", 1.15))
		return
	_mesh.add_child(LootLook.piece("sacs", 1.15))

# Half a dozen arrows, tied.
func _build_arrows() -> void:
	for i in 6:
		var a := Held.tool("arrow")
		var turn := TAU * float(i) / 6.0
		a.position = Vector3(cos(turn) * 0.028, 0.045 + sin(turn) * 0.024, 0.32 + 0.02 * float(i % 3))
		a.rotation = Vector3(0.02 * sin(turn), 0.03 * cos(turn), turn)
		_mesh.add_child(a)
	Geo.cyl(_mesh, 0.048, 0.03, Color(0.2, 0.17, 0.13), Vector3(0.0, 0.045, 0.02)).rotation.x = PI * 0.5
	Look.twinkle(_mesh, Vector3(0.0, 0.16, 0.0), Color(1.0, 0.85, 0.6))

## A LAN client: there to gather or not, as the host has it.
func net_set_available(v: bool) -> void:
	available = v
	_mesh.visible = v

func _on_phase_changed(p: int) -> void:
	if p == Cycle.Phase.DAWN and not once:
		available = true
		_mesh.visible = true

func interact_prompt() -> String:
	if available:
		if kind == "notes":
			return "[E] Pick up the papers (notes for the research desk)"
		if kind == "shells":
			return "[E] Pick up the tin of cartridges (%d)" % amount
		if bottled:
			return "[E] Take the lamp fuel (%d)" % amount
		return "[E] Gather %s" % kind
	return ""

func interact(_player: Node) -> bool:
	if not available:
		return false
	available = false
	_mesh.visible = false
	Stock.add(kind, amount)
	Events.did.emit("gather", _player)
	Audio.sfx("gather", global_position, -2.0, 0.05)
	if kind == "notes":
		# The next page of the internees' diary, read as it's picked up.
		Events.lore.emit(Lore.page(Run.notes_found))
		Run.notes_found += 1
	Events.message.emit("+%d %s" % [amount, kind.replace("_", " ")] + ("  (mix it into dirty fuel at the cottage)" if kind == "oil" else ""))
	if once:
		queue_free()
	return true
