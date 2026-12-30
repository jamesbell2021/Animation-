class_name HordeWreck
extends Node3D
## What's left when something the keepers built comes apart: boards that fly, clatter down
## and lie in the street until there are too many of them, and the shell of a petrol drum,
## sent up by its own blast. Only to be looked at: nothing trips on any of it.

const BOARDS := 120
const SHELLS := 5
## How long a drum's shell lies there (s), and how long it takes to be gone.
const SHELL_LIES := 9.0
const SHELL_GOES := 1.4
const FALL := 15.0

var field: HordeField
var _boards: MultiMesh
var _next := 0
## Boards in the air: [which, place, turn, speed, spin axis, spin (rad/s), size].
var _flying: Array = []
## Shells: [node, speed, spin axis, spin, time since it came to rest (-1: in the air), its flames].
var _shells: Array = []
static var _scorched: StandardMaterial3D

func _ready() -> void:
	name = "HordeWreck"
	var one := LootLook.piece(HordeBuild.MODELS % "plank")
	_boards = MultiMesh.new()
	_boards.transform_format = MultiMesh.TRANSFORM_3D
	_boards.mesh = one.mesh
	_boards.instance_count = BOARDS
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _boards
	mmi.material_override = one.get_surface_override_material(0)
	mmi.custom_aabb = AABB(Vector3(-70, -6, -70), Vector3(140, 24, 140))
	add_child(mmi)
	one.free()
	clear()

func clear() -> void:
	_flying.clear()
	for i in BOARDS:
		_hide(i)
	_boards.visible_instance_count = 0
	for s: Array in _shells:
		(s[0] as Node).queue_free()
	_shells.clear()

func _hide(i: int) -> void:
	_boards.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3.ZERO))

## Something of timber gives way all at once: its boards, splinters from all along it, and the
## dust out of its joints. (`struck`: how hard and which way it was hit, m/s; they go that way.)
func give_way(at: Vector3, half: Vector3, n: int, struck: Vector3) -> void:
	boards(at, half, n, struck)
	var ends := [-0.62, 0.0, 0.62] if half.length() > 1.2 else [0.0]
	for k: float in ends:
		FX.splinters(get_parent(), at + half * k + Vector3(0.0, 0.6, 0.0))
		FX.dust(get_parent(), at + half * k + struck * 0.06 + Vector3(0.0, 0.35, 0.0), 0.8 + 0.08 * struck.length())

## `n` boards out of something broken at `at`, `half` its half length (along what it lay).
func boards(at: Vector3, half: Vector3, n: int, struck: Vector3 = Vector3.ZERO) -> void:
	for i in n:
		var side := Vector3(-half.z, 0.0, half.x).normalized() if half.length_squared() > 0.01 else Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU)
		var which := _next
		_next = (_next + 1) % BOARDS
		_boards.visible_instance_count = maxi(_boards.visible_instance_count, which + 1)
		for f: Array in _flying.duplicate():
			if f[0] == which:
				_flying.erase(f)
		var axis := Vector3(randf_range(-1.0, 1.0), randf_range(-0.4, 0.4), randf_range(-1.0, 1.0)).normalized()
		_flying.append([which, at + half * randf_range(-0.9, 0.9) + Vector3(0.0, randf_range(0.25, 1.1), 0.0),
			Basis(Vector3.UP, randf() * TAU) * Basis(Vector3.RIGHT, randf_range(-0.6, 0.6)),
			(side * randf_range(-3.0, 3.0) if struck == Vector3.ZERO else struck * randf_range(0.35, 1.3) + side * randf_range(-1.0, 1.0)) + half * randf_range(-0.7, 0.7) + Vector3(0.0, randf_range(2.4, 5.2), 0.0),
			axis, randf_range(5.0, 13.0), randf_range(0.8, 1.45)])

## A petrol drum's shell, burnt out, thrown up from where it stood.
func shell(at: Vector3) -> void:
	if _shells.size() >= SHELLS:
		var old: Array = _shells.pop_front()
		(old[0] as Node).queue_free()
	if _scorched == null:
		_scorched = StandardMaterial3D.new()
		_scorched.vertex_color_use_as_albedo = true
		_scorched.albedo_color = Color(0.20, 0.17, 0.15)
		_scorched.roughness = 0.85
	var n := LootLook.piece(HordeBuild.MODELS % "drum_wreck")
	n.material_override = _scorched
	add_child(n)
	n.global_position = at + Vector3(0.0, 0.5, 0.0)
	n.rotation = Vector3(randf_range(-0.8, 0.8), randf() * TAU, randf_range(-0.8, 0.8))
	# Still alight inside.
	var flames: Array = []
	for i in 2:
		flames.append(PixelFire.sprite(n, Vector3(0.3 * (float(i) - 0.5), 0.55, 0.0), Vector2(0.7, 1.1), randf() * 10.0))
	var a := randf() * TAU
	_shells.append([n, Vector3(cos(a) * randf_range(0.8, 2.6), randf_range(9.0, 11.5), sin(a) * randf_range(0.8, 2.6)),
		Vector3(cos(a + 1.2), 0.2, sin(a + 1.2)).normalized(), randf_range(6.0, 10.0), -1.0, flames])

func _ground(p: Vector3) -> float:
	return field.height(p.x, p.z) if field != null else 0.0

func _process(delta: float) -> void:
	for f: Array in _flying.duplicate():
		var v: Vector3 = f[3]
		v.y -= FALL * delta
		var p: Vector3 = f[1] + v * delta
		var turn: Basis = (f[2] as Basis).rotated(f[4], float(f[5]) * delta).orthonormalized()
		var low := _ground(p) + 0.03
		if low < Terrain.SEA_LEVEL:
			# Over the quay's edge and in.
			if p.y < Terrain.SEA_LEVEL - 0.25:
				FX.splash(get_parent(), Vector3(p.x, Terrain.SEA_LEVEL, p.z), 0.35)
				_hide(f[0])
				_flying.erase(f)
				continue
		elif p.y <= low and v.y < 0.0:
			p.y = low
			if v.y < -2.2:
				v = Vector3(v.x * 0.5, -v.y * 0.26, v.z * 0.5)
				f[5] = float(f[5]) * 0.45
				if randf() < 0.3:
					Audio.sfx("thunk", p, -14.0, 0.25)
			else:
				# It lies as it fell, near enough flat.
				var along := turn.z
				turn = Basis(Vector3.UP, atan2(along.x, along.z)) * Basis.from_euler(Vector3(randf_range(-0.05, 0.05), 0.0, randf_range(-0.07, 0.07)))
				_boards.set_instance_transform(f[0], Transform3D(turn.scaled(Vector3.ONE * float(f[6])), p))
				_flying.erase(f)
				continue
		f[1] = p
		f[2] = turn
		f[3] = v
		_boards.set_instance_transform(f[0], Transform3D(turn.scaled(Vector3.ONE * float(f[6])), p))
	for s: Array in _shells.duplicate():
		var n: MeshInstance3D = s[0]
		if float(s[4]) >= 0.0:
			s[4] = float(s[4]) + delta
			var dying := clampf(float(s[4]) / 4.0, 0.0, 1.0)
			for fl: MeshInstance3D in s[5]:
				fl.scale = Vector3(0.7, 1.1, 1.0) * (1.0 - dying)
				fl.visible = dying < 0.98
			if float(s[4]) > SHELL_LIES:
				n.position.y -= delta * 0.6 / SHELL_GOES
				if float(s[4]) > SHELL_LIES + SHELL_GOES:
					n.queue_free()
					_shells.erase(s)
			continue
		var v: Vector3 = s[1]
		v.y -= FALL * delta
		n.global_position += v * delta
		n.global_basis = n.global_basis.rotated(s[2], float(s[3]) * delta).orthonormalized()
		var low := _ground(n.global_position)
		if low < Terrain.SEA_LEVEL:
			if n.global_position.y < Terrain.SEA_LEVEL - 0.3:
				FX.splash(get_parent(), Vector3(n.global_position.x, Terrain.SEA_LEVEL, n.global_position.z), 1.4)
				n.queue_free()
				_shells.erase(s)
				continue
		elif n.global_position.y <= low + 0.05 and v.y < 0.0:
			n.global_position.y = low + 0.05
			Audio.sfx("drum_clang", n.global_position, -2.0 if v.y < -4.0 else -9.0, 0.1)
			if v.y < -4.0:
				Feel.shake(0.12, n.global_position)
				v = Vector3(v.x * 0.5, -v.y * 0.3, v.z * 0.5)
				s[3] = float(s[3]) * 0.4
			else:
				v = Vector3.ZERO
				s[4] = 0.0
				n.global_position.y = low - 0.03
				n.global_basis = Basis(Vector3.UP, atan2(-n.global_basis.x.z, n.global_basis.x.x))
		s[1] = v
