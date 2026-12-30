class_name Fighter
extends CharacterBody3D
## A keeper in the fast game. Twin-stick: they run one way and face (and fire) another,
## the trigger held down fires for as long as it's held, the boathook sweeps the ground
## clear round them, and a roll takes them through a gap unharmed.
##
## Its controls are a dictionary (HordeInput.read) set each frame by the game: from this
## machine's keyboard or pad, or sent by another machine. On a LAN each person's own
## keeper is moved on their own machine (no waiting on the host to walk), and the host
## decides what its shots hit.

signal died(f: Fighter)
signal hurt(f: Fighter, amount: int)

const SPEED := 6.3
const ACCEL := 60.0
## How much room a keeper takes up, and how fast (m/s) a crowd can press them back.
const GIRTH := 0.34
const PRESSED := 3.6
const ROLL_TIME := 0.42
const ROLL_SPEED := 13.5
const ROLL_CD := 0.85
## Unhurt for this long after a blow, so a crowd can't empty a keeper in a blink.
const MERCY := 0.45
## How long a blow shows on them (s).
const HURT_SHOWS := 0.28
const BASE_HP := 100
const MODEL_SCALE := 0.85
const GUN_AT := Vector3(0.17, 1.12, -0.34)
## How each long gun's held: where its grip is, how far round the body stands to it (rad),
## how far back along it from its fore-end the other hand may take hold (m), and how far
## that hand's fingers close (rad: more round a thin one). A shotgun and a Sten go to the
## shoulder, the butt in the hollow of it; the two heavy ones are fired from the hip, the
## butt under the arm.
const LONG_GUNS := {
	"shotgun": [Vector3(0.10, 1.20, -0.30), -0.62, 0.07, 1.6],
	"sten": [Vector3(0.08, 1.13, -0.30), -0.70, 0.0, 1.65],
	"harpoon": [Vector3(0.15, 1.00, -0.12), -0.80, 0.02, 1.5],
	"flamer": [Vector3(0.17, 0.96, -0.16), -0.55, 0.16, 2.1],
}
## The same from the eye, in first person.
const EYE_GUN := Vector3(0.13, -0.17, -0.42)
const EYE_LONG := Vector3(0.12, -0.19, -0.24)
const REVIVE_TIME := 2.5
const REVIVE_RANGE := 1.9
const TWIST_MAX := 1.75
## No faster than this and swinging the boathook, a keeper on another machine is only stepping
## into the blow (m/s).
const STEPS := 2.2

## Which keeper (0 Callum, 1 Hamish, 2 Mairi, 3 Ewan), and the seat on this machine that
## plays it (-1: someone on another machine, or no one).
var slot := 0
var seat := -1
## Moved here (by this machine's controls). False: shown where the host or its owner says.
var local := true
var game: Node
var field: HordeField
var ctl := HordeInput.blank()

var hp := BASE_HP
var max_hp := BASE_HP
var down := false
var revive := 0.0
var aim := Vector3(0.0, 0.0, -1.0)
var point := Vector3.INF
var gun := "revolver"
## The found gun (besides the revolver) and what's left in it.
var found := ""
var ammo := 0
var bombs := 1
var firing := false
var rolling := 0.0
var flame_acc := 0.0
## Perks picked (HordePerks): name -> how many.
var perks := {}
var kills := 0
var building := false

var rig: CharacterRig
var _pose: Node3D
var _gun_pivot: Node3D
var _guns := {}
var _hook: Node3D
## The flamer's gas, on their back while they've the flamer.
var _pack: Node3D
var _fire_t := 0.0
var _sweep_cd := 0.0
## How long the boathook's still out for; the blow it's being swung in (HordeArms.BLOWS), and
## until that lands.
var _sweep_t := 0.0
var _blow := {}
var _land := 0.0
## How long the next still follows on from the last; and a press that came a little early.
var _follows := 0.0
var _early := 0.0
var _trail: HookTrail
var _roll_cd := 0.0
var _roll_dir := Vector3.ZERO
var _mercy := 0.0
var _legs := 0.0
## How fast they're really getting on (m/s), and where they stood on the last tick.
var _gets_on := 0.0
var _stood := Vector3.ZERO
var _kick := 0.0
var _kick_to := 0.0
var _push := Vector3.ZERO
## The step into a blow (m/s).
var _step := Vector3.ZERO
var _ring: MeshInstance3D
var _tag: Label3D
var _flame: GPUParticles3D
var _jet: MeshInstance3D
var _flame_light: OmniLight3D
var _flame_sound: AudioStreamPlayer3D
var _step_t := 0.0
var _hurt_t := 0.0
var _hurt_mat: ShaderMaterial
var _hurt_shown := false
var _throw_cd := 0.0
var _net_pos := Vector3.ZERO
var _fire_seq := 0
var _seen_seq := 0
var _sweep_seq := 0
var _seen_sweep := 0
var _kick_seq := 0
var _seen_kick := 0
var _kick_cd := 0.0
var _kick_t := 0.0
## Until the boot lands.
var _boot := 0.0
var _chest_rest := Vector3.INF
var _gun_follow := Vector3.ZERO
var _side_on := 0.0
var _slid := 0.0

func _ready() -> void:
	add_to_group("fighters")
	collision_layer = 2
	collision_mask = 4
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	Geo.cyl_shape(self, 0.35, 1.6, Vector3(0.0, 0.8, 0.0))
	_pose = Node3D.new()
	add_child(_pose)
	rig = CharacterRig.create(Players.MODELS[slot % Players.MODELS.size()])
	if rig != null:
		rig.scale = Vector3.ONE * MODEL_SCALE
		if local:
			Outfits.wear_choice(rig, Players.MODELS[slot % Players.MODELS.size()])
		# Moonlight along their edge, so they stand off a dark street.
		if rig.material != null:
			var rim := ShaderMaterial.new()
			rim.shader = load("res://shaders/rim.gdshader")
			rim.set_shader_parameter("energy", 0.36)
			rig.material.next_pass = rim
		_pose.add_child(rig)
	else:
		Geo.cyl(_pose, 0.35, 1.6, Players.color_of(slot), Vector3(0.0, 0.8, 0.0))
	_gun_pivot = Node3D.new()
	add_child(_gun_pivot)
	for g: String in HordeArms.GUNS:
		var m := HordeArms.model(g)
		m.position = GUN_AT
		m.visible = false
		_gun_pivot.add_child(m)
		_guns[g] = m
	_build_hook()
	if rig != null:
		_pack = GasPack.wear(rig, _guns["flamer"], _pose)
		_pack.visible = false
	_build_marks()
	_build_flame()
	_net_pos = global_position

# The boathook, in the right fist: out only while it's swung, and the clips swing it. (As long
# as it is in the world, whatever size they're shown at.)
func _build_hook() -> void:
	_hook = Node3D.new()
	_hook.visible = false
	var h := Held.tool("boathook")
	if h != null:
		_hook.add_child(h)
	else:
		Geo.box(_hook, Vector3(0.06, 0.06, 2.2), Color(0.3, 0.22, 0.14), Vector3(0.0, 0.0, -0.46))
	if rig != null and rig.skeleton != null:
		_hook.scale = Vector3.ONE / MODEL_SCALE
		rig.attach_aligned("hand.R", _hook, Vector3(0.0, -0.05, -0.02))
	else:
		_hook.position = Vector3(0.3, 0.95, -0.3)
		_gun_pivot.add_child(_hook)
	_trail = HookTrail.on(self)

## How long till the blow they're at lands (s).
func lands_in() -> float:
	return _land

## Where the boathook's head is, and which way its shaft goes back from there.
func hook_head() -> Vector3:
	return _hook.global_position - hook_back() * Carry.HOOK_HEAD

func hook_back() -> Vector3:
	return _hook.global_basis.z.normalized()

# A ring in the keeper's colour under their feet, with a point on it where they're aiming,
# and their name over their head.
func _build_marks() -> void:
	_ring = Look.ring(Players.color_of(slot), 0.54, true)
	add_child(_ring)
	_tag = Label3D.new()
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.no_depth_test = true
	_tag.fixed_size = true
	_tag.pixel_size = 0.0008
	_tag.font_size = 30
	_tag.outline_size = 8
	_tag.modulate = Players.color_of(slot)
	_tag.position.y = 2.15
	_tag.text = Players.NAMES[slot % Players.NAMES.size()]
	add_child(_tag)
	# (Left out of their own view from the ground: EyeView.mask.)
	if local and seat >= 0:
		_ring.layers = CharacterRig.marks_bit(seat)
		_tag.layers = CharacterRig.marks_bit(seat)
	# Light enough all round that the keeper and what's at their feet read at night.
	_lantern = OmniLight3D.new()
	_lantern.light_color = Color(1.0, 0.9, 0.76)
	_lantern.light_specular = 0.12
	_lantern.position = Vector3(0.0, 1.9, 0.0)
	_lantern.light_cull_mask = 0xFFFFFFFF & ~HarbourProps.ROOF_LAYER
	add_child(_lantern)
	_build_lamp()

var _lantern: OmniLight3D
var _lamp: OmniLight3D
var _burn := 0.0

# The lantern itself, lit, swinging at the belt. It hangs low, so whatever comes at them
# throws its shadow a long way behind it, up the walls.
func _build_lamp() -> void:
	if rig == null:
		return
	var bail := Pendulum.new()
	bail.name = "Bail"
	bail.follow = _pose
	bail.turn = PI * 0.5
	rig.attach_at("hips", bail, Carry.BELT)
	var lamp := Held.lantern(1.1)
	bail.hang.add_child(lamp)
	_lamp = OmniLight3D.new()
	_lamp.light_color = Player.LANTERN_COLOR
	_lamp.light_cull_mask = 0xFFFFFFFF & ~(HarbourProps.ROOF_LAYER | Held.LAMP)
	_lamp.light_specular = 0.25
	_lamp.omni_attenuation = 1.2
	_lamp.light_volumetric_fog_energy = 0.8
	_lamp.position = Player.LANTERN_AT
	Shades.may(_lamp, 2.5, 0.05, 0.8)
	lamp.add_child(_lamp)

# It carries further in the closes and the back street, where the moon doesn't come.
func _light_the_way(delta: float) -> void:
	var k := HordeCam.among(global_position)
	_lantern.light_energy = lerpf(0.8, 2.4, k)
	_lantern.omni_range = lerpf(6.5, 11.0, k)
	_lantern.position.y = lerpf(1.9, 2.6, k)
	if _lamp != null:
		_burn += delta
		_lamp.light_energy = lerpf(1.8, 3.2, k) * (1.0 + 0.08 * sin(_burn * 11.0) * sin(_burn * 7.3))
		_lamp.omni_range = lerpf(8.0, 11.0, k)
		Shades.off_the_hip(_lamp, (_lamp.get_parent() as Node3D).to_global(Player.LANTERN_AT), global_position)

func _build_flame() -> void:
	_jet = PixelFire.jet(self)
	_flame = PixelFire.billows(self)
	_flame_light = OmniLight3D.new()
	_flame_light.light_color = Color(1.0, 0.55, 0.2)
	_flame_light.omni_range = 8.0
	_flame_light.visible = false
	add_child(_flame_light)
	_flame_sound = AudioStreamPlayer3D.new()
	_flame_sound.stream = Audio.stream("flamer")
	_flame_sound.bus = "SFX"
	_flame_sound.unit_size = 9.0
	add_child(_flame_sound)

## The view of whoever's looking out of this keeper's eyes on this machine (null while
## nobody is: HordeCam).
var eyes: EyeView = null
var _bring := 0.0
var _stride_t := 0.0
var _kick_up := false
var _sight := Vector2.ZERO

## How far the head is down in a roll (0 to 1).
func tuck() -> float:
	return sin(clampf(rolling / ROLL_TIME, 0.0, 1.0) * PI) if rolling > 0.0 else 0.0

## How far the shot drops for each metre it goes, as it's drawn: down (or up) the way
## they're looking in first person. What it hits is worked out on the flat either way.
func drop() -> float:
	return clampf(tan(eyes.pitch), -0.25, 1.5) if eyes != null else 0.0

func set_tag(text: String) -> void:
	_tag.text = text

## Whoever played them has left the game (a network's), and so have they. They count as down
## to whatever asks, but there's nobody to be got up, waited for or walked round.
var gone := false

func leave_town() -> void:
	gone = true
	down = true
	hp = 0
	firing = false
	_stop_flame()
	if is_instance_valid(_fallen):
		_fallen.done()
	_fallen = null
	visible = false
	remove_from_group("fighters")
	process_mode = Node.PROCESS_MODE_DISABLED

## A perk's multiplier (or, for "pierce", the extra count).
func mod(key: String) -> float:
	return HordePerks.value(perks, key)

func muzzle() -> Vector3:
	var m: Node3D = _guns.get(gun)
	if m != null and m.is_inside_tree():
		return (m.get_node("Tip") as Node3D).global_position
	return global_position + Vector3(0.0, 1.2, 0.0) + aim * 0.8

## Where its shots are reckoned from: the muzzle, as it will be when the gun has come round to
## the aim (_swing_gun).
func shoots_from() -> Vector3:
	var turn := wrapf(atan2(-aim.x, -aim.z) - _gun_yaw, -PI, PI) if _gun_yaw != INF else 0.0
	return global_position + (muzzle() - global_position).rotated(Vector3.UP, turn)

func kick(amount: float) -> void:
	_kick_to = minf(0.3, _kick_to + amount)

func can_act() -> bool:
	return not down and rolling <= 0.0

# ---- the frame ----

func _physics_process(delta: float) -> void:
	_mercy = maxf(0.0, _mercy - delta)
	_hurt_t = maxf(0.0, _hurt_t - delta)
	_sweep_cd = maxf(0.0, _sweep_cd - delta)
	_sweep_t = maxf(0.0, _sweep_t - delta)
	_follows = maxf(0.0, _follows - delta)
	_roll_cd = maxf(0.0, _roll_cd - delta)
	_kick_cd = maxf(0.0, _kick_cd - delta)
	_kick_t = maxf(0.0, _kick_t - delta)
	_throw_cd = maxf(0.0, _throw_cd - delta)
	# (Back as fast as a gun goes, not from one frame to the next, and forward again slower.)
	_kick_to = move_toward(_kick_to, 0.0, delta * 1.6)
	_kick = move_toward(_kick, _kick_to, delta * 4.8)
	if down:
		_boot = 0.0
		_gets_on = 0.0
		_stood = global_position
		_stop_flame()
		_show(delta, 0.0)
		return
	if local:
		_control(delta)
	else:
		_follow(delta)
	_fight(delta)
	# (Its feet go as fast as it's getting anywhere: up against a wall, or at the edge of the
	# quay, it ran on the spot.)
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var going := flat.length()
	if local and going > 0.01:
		going = clampf((global_position - _stood).dot(flat / going) / maxf(delta, 0.0001), 0.0, going)
	elif not local and _sweep_t > 0.0 and going < STEPS:
		# (Stepping into a blow, by the look of it: the blow's own legs see to that.)
		going = 0.0
	_stood = global_position
	_gets_on = lerpf(_gets_on, going, 1.0 - exp(-delta * 14.0)) if local else going
	_show(delta, _gets_on)

func _control(delta: float) -> void:
	var a: Vector3 = ctl["aim"]
	if a.length_squared() > 0.01:
		aim = a
	point = ctl["point"]
	var mv: Vector2 = ctl["move"]
	var wish := Vector3(mv.x, 0.0, mv.y).limit_length(1.0)
	if rolling > 0.0:
		rolling -= delta
		velocity = _roll_dir * ROLL_SPEED * pace() * (0.55 + 0.45 * clampf(rolling / ROLL_TIME, 0.0, 1.0))
	else:
		if ctl["roll"] and _roll_cd <= 0.0 and not building:
			_start_roll(wish if wish.length() > 0.2 else aim)
		var spd := SPEED * pace() * mod("speed") * (0.6 if firing and gun == "flamer" else 1.0)
		if game != null and game.crowded(self):
			spd *= 0.72
		velocity = velocity.move_toward(wish * spd, ACCEL * delta)
	var step := _step
	velocity += _push + step
	_push = _push.move_toward(Vector3.ZERO, 30.0 * delta)
	_step = _step.move_toward(Vector3.ZERO, HordeArms.STEP_DECAY * MODEL_SCALE * delta)
	var before := global_position
	move_and_slide()
	velocity -= _push + step
	# They take up room: shoulder through a crowd of them, or roll.
	if game != null and rolling <= 0.0:
		global_position += (game.swarm.press_on(global_position, GIRTH) * 0.5).limit_length(PRESSED * delta)
	_keep_on_ground(before)

## How fast everything goes in the pace that's being played (HordeGame.frenzy).
func pace() -> float:
	return 1.0 if game == null or game.frenzy else HordeGame.KEEPER_PACE

func _start_roll(dir: Vector3) -> void:
	rolling = ROLL_TIME
	_roll_cd = ROLL_CD * mod("roll_cd")
	_roll_dir = dir.normalized()
	_mercy = maxf(_mercy, ROLL_TIME + 0.08)
	Audio.sfx("step", global_position, -2.0, 0.2)
	if rig != null and rig.has_clip("roll"):
		rig.shot("roll")

# Stay on ground a keeper can stand on: not off the quay, not into the sea.
func _keep_on_ground(before: Vector3) -> void:
	if field == null:
		return
	var p := global_position
	if not field.is_open(p.x, p.z) and field.is_open(before.x, before.z):
		if field.is_open(p.x, before.z):
			p.z = before.z
		elif field.is_open(before.x, p.z):
			p.x = before.x
		else:
			p.x = before.x
			p.z = before.z
	p.y = field.height(p.x, p.z)
	global_position = p

# Another machine's keeper: eased to where it was last said to be.
func _follow(delta: float) -> void:
	var to := _net_pos - global_position
	velocity = Vector3(to.x, 0.0, to.z) * 12.0
	global_position = global_position.lerp(_net_pos, 1.0 - exp(-delta * 14.0))
	if rolling > 0.0:
		rolling -= delta

func _fight(delta: float) -> void:
	var real: bool = game != null and game.authority()
	var mine := local
	_fire_t = maxf(0.0, _fire_t - delta)
	if mine:
		# (At the trigger, the boathook's put up the moment its blow has landed.)
		firing = bool(ctl["fire"]) and can_act() and not building and _land <= 0.0
		# (Building, the same key turns the piece.)
		if ctl["swap"] and found != "" and not building:
			gun = "revolver" if gun != "revolver" else found
			Audio.sfx("creak", global_position, -10.0, 0.2)
		_early = Player.EARLY if ctl["sweep"] else maxf(0.0, _early - delta)
		if _early > 0.0 and _sweep_cd <= 0.0 and can_act() and not building:
			_early = 0.0
			_sweep_seq = _next_blow()
		if ctl["kick"] and _kick_cd <= 0.0 and can_act() and not building:
			_kick_seq += 1
		if ctl["throw"] and bombs > 0 and _throw_cd <= 0.0 and can_act() and game != null:
			_throw_cd = 0.6
			var to := point if point != Vector3.INF else global_position + aim * 9.0
			game.throw_bomb(self, to)
	# The sweep: counted, so it's seen once on every machine.
	if _sweep_seq != _seen_sweep:
		_seen_sweep = _sweep_seq
		_begin_blow(HordeArms.BLOWS[posmod(_sweep_seq - 1, HordeArms.BLOWS.size())])
	if _land > 0.0:
		_land -= delta
		if rolling > 0.0:
			_land = 0.0
		elif _land <= delta * 0.5:
			_land = 0.0
			HordeArms.sweep(self, game, real, _blow)
	if _sweep_t > 0.0 and _land <= 0.0 and (firing or rolling > 0.0 or (rig != null and rig.struck())):
		_sweep_t = 0.0
	if _sweep_t <= 0.0 and rig != null:
		rig.leave_blow()
	# The kick, counted like the sweep.
	if _kick_seq != _seen_kick:
		_seen_kick = _kick_seq
		_kick_cd = HordeArms.KICK_CD
		_kick_t = HordeArms.KICK_TIME
		_push += aim * 5.0
		_boot = HordeArms.KICK_LAND
		Audio.sfx("swing", global_position, 1.0, 0.2)
		if rig != null and rig.has_clip("kick"):
			rig.shot("kick")
	if _boot > 0.0:
		_boot -= delta
		if _boot <= 0.0:
			HordeArms.kick(self, game, real)
	if gun == "flamer":
		_flamer(delta, real)
		return
	_stop_flame()
	if not firing or game == null:
		return
	var g: Dictionary = HordeArms.GUNS[gun]
	while _fire_t <= 0.0:
		_fire_t += 1.0 / (float(g["rate"]) * mod("rate"))
		HordeArms.fire(self, game, real)
		_fire_seq += 1
		if (real or mine) and gun != "revolver":
			ammo -= 1
			if ammo <= 0:
				_spent()
				break

# The count of the next sweep: on to the next of the three if it's soon enough after the last,
# or round to the first again. (Which of them it is goes by the count, so that every machine
# strikes the same one.)
func _next_blow() -> int:
	return _sweep_seq + (1 if _follows > 0.0 else HordeArms.BLOWS.size() - posmod(_sweep_seq - 1, HordeArms.BLOWS.size()))

func _begin_blow(blow: Dictionary) -> void:
	_blow = blow
	_sweep_cd = float(blow["again"]) * mod("sweep_cd")
	_follows = _sweep_cd + Player.FOLLOWS_ON
	# (Out till the next could come, and a moment more: it isn't put up between the two.)
	_sweep_t = _sweep_cd + 0.05
	_land = Player.HIT_AFTER
	if rig != null and rig.has_clip(blow["clip"]):
		rig.shot(blow["clip"])
		_land = rig.hit_time(blow["clip"])
	# A step into it, unless they're backing away.
	if velocity.dot(aim) > -0.5:
		_step = aim * float(blow["step"]) * MODEL_SCALE
	Audio.sfx("swing", global_position, 2.0 if float(blow["hurts"]) > 1.0 else 0.0, 0.12)
	if game != null and float(blow["arc"]) > 70.0:
		game.fx.arc(self, HordeArms.SWEEP_REACH * mod("sweep"), float(blow["arc"]), blow["clip"] == "swing")

func _spent() -> void:
	if local and game != null:
		game.say(self, "%s empty" % HordeArms.GUNS[found]["name"])
	found = ""
	ammo = 0
	gun = "revolver"
	Audio.sfx("trap_snap", global_position, -8.0, 0.1)

func give_gun(kind: String) -> void:
	found = kind
	gun = kind
	ammo = int(HordeArms.GUNS[kind]["ammo"] * mod("ammo"))

func _flamer(delta: float, real: bool) -> void:
	if not firing or ammo <= 0:
		_stop_flame()
		return
	if not _flame.emitting:
		_flame.emitting = true
		_flame_light.visible = true
		_flame_sound.play()
		Audio.sfx("ignite", global_position, -2.0, 0.1)
	var g: Dictionary = HordeArms.GUNS["flamer"]
	flame_acc_use(delta * float(g["use"]))
	HordeArms.flame(self, game, real, delta)
	var from := muzzle()
	var reach: float = game.swarm.shot_reach(from, aim, float(g["reach"])) if game != null else float(g["reach"])
	_flame.global_position = from + aim * 0.3
	_flame.global_transform.basis = Basis.looking_at(aim, Vector3.UP)
	_flame_light.global_position = from + aim * 2.5 + Vector3(0.0, 0.5, 0.0)
	_flame_light.light_energy = 4.0 + randf_range(-0.8, 0.8)
	_jet.visible = true
	PixelFire.aim_jet(_jet, from, aim, reach, 1.9)
	(_jet.material_override as ShaderMaterial).set_shader_parameter("reach", 1.0)

var _fuel_acc := 0.0

func flame_acc_use(amount: float) -> void:
	_fuel_acc += amount
	var n := int(_fuel_acc)
	if n > 0:
		_fuel_acc -= float(n)
		ammo -= n
		if ammo <= 0:
			_stop_flame()
			_spent()

func _stop_flame() -> void:
	if _flame != null and _flame.emitting:
		_flame.emitting = false
		_flame_light.visible = false
		_flame_sound.stop()
	if _jet != null:
		_jet.visible = false

# ---- being hit ----

## Red for a moment when they're hit, dying away: all of them from overhead, only their
## edges from the ground (shaders/struck.gdshader, as in the story).
func _show_hurt() -> void:
	var k := clampf(_hurt_t / HURT_SHOWS, 0.0, 1.0) if not Settings.calm_lights else 0.0
	if k > 0.0:
		if _hurt_mat == null:
			_hurt_mat = ShaderMaterial.new()
			_hurt_mat.shader = load("res://shaders/struck.gdshader")
			_hurt_mat.set_shader_parameter("color", Color(1.0, 0.13, 0.08))
		_hurt_mat.set_shader_parameter("strength", 0.85 * k)
	if (k > 0.0) == _hurt_shown:
		return
	_hurt_shown = k > 0.0
	_overlay()

# What's drawn over their skin: a blow, or their outline through a wall.
func _overlay() -> void:
	if _outlined and not _hurt_shown:
		_ghost.wear(rig, true)
		return
	for m in rig.find_children("*", "MeshInstance3D", true, false):
		(m as MeshInstance3D).material_overlay = _hurt_mat if _hurt_shown else null

func take_hit(amount: int, from: Vector3) -> void:
	if down or _mercy > 0.0 or (game != null and not game.authority()):
		return
	_apply_hit(amount, from)

func _apply_hit(amount: int, from: Vector3) -> void:
	amount = maxi(1, roundi(float(amount) * mod("armour")))
	hp = maxi(0, hp - amount)
	_mercy = MERCY
	_hurt_t = HURT_SHOWS
	var away := global_position - from
	away.y = 0.0
	if away.length() > 0.05:
		_push += away.normalized() * 7.0
	Audio.sfx("hurt", global_position, -2.0, 0.1)
	if rig != null:
		rig.shot("hit")
	if local:
		Feel.shake(0.3)
	hurt.emit(self, amount)
	if hp <= 0:
		go_down()

func go_down() -> void:
	if down:
		return
	down = true
	hp = 0
	revive = 0.0
	firing = false
	rolling = 0.0
	collision_layer = 0
	_drop_gun()
	if rig != null:
		rig.ragdoll((Vector3(0.0, 1.0, 0.0) + (_push * 0.7).limit_length(5.0)) * rig.body_weight(), "chest")
	died.emit(self)

## The gun that was in their hands, while it lies where it fell.
var _fallen: Dropped

# It goes flying with them, and lies there till somebody has them up again.
func _drop_gun() -> void:
	var gm: Node3D = _guns[gun]
	_hook.visible = false
	if rig == null or not gm.is_visible_in_tree():
		_gun_pivot.visible = false
		return
	var was := gm.global_transform
	was.origin -= ((_push * 0.7).limit_length(3.0) + Vector3(0.0, 1.6, 0.0)) * 0.1
	was.basis = was.basis.rotated(_pose.global_basis.x.normalized(), 0.22)
	_fallen = Dropped.let_go(gm, self, rig.ragdoll_centre, was, 0.1)

# Back up into the hands as they rise.
func _take_up(delta: float) -> void:
	var gm: Node3D = _guns[gun]
	if not is_instance_valid(_fallen) or _fallen.thing != gm:
		# (They've something else now.)
		if is_instance_valid(_fallen):
			_fallen.done()
		_fallen = null
		return
	var at: Vector3 = LONG_GUNS[gun][0] if LONG_GUNS.has(gun) else GUN_AT
	if _fallen.come_back(delta, _gun_pivot.global_transform * Transform3D(Basis.IDENTITY, at)):
		_fallen = null

func get_up(fraction: float = 0.5) -> void:
	if not down:
		return
	down = false
	hp = maxi(1, roundi(max_hp * fraction))
	_mercy = 2.0
	_gun_pivot.visible = true
	collision_layer = 2
	if rig != null and rig.is_ragdoll():
		rig.get_up()
	Audio.sfx("ui_accept", global_position, -4.0, 0.0)

func heal(n: int) -> void:
	if not down:
		hp = mini(max_hp, hp + n)

# ---- how it looks ----

var _ghost: Ghost
var _outline_t := 0.0
var _outlined := false
var _behind := false

# Behind a house or a wall from this machine's cameras: drawn through it, in the
# keeper's colour (the story's keeper_outline shader). Checked ten times a second.
func _see_through(delta: float) -> void:
	if rig == null or game == null or game.cam == null:
		return
	_outline_t -= delta
	if _outline_t <= 0.0:
		_outline_t = 0.1
		_behind = false
		var space := get_world_3d().direct_space_state
		for c: Camera3D in game.cam.cams:
			if not c.is_inside_tree():
				continue
			var q := PhysicsRayQueryParameters3D.create(c.global_position, global_position + Vector3(0.0, 1.2, 0.0), 4)
			if not space.intersect_ray(q).is_empty():
				_behind = true
	if _behind and not _outlined:
		_outlined = true
		if _ghost == null:
			_ghost = Ghost.new(Players.color_of(slot), Ghost.FAST)
		_overlay()
	if _outlined and not _ghost.step(_behind, delta):
		_outlined = false
		_overlay()

## How fast a gun's swung round to a new aim (radians a second), and the hands with it: about
## as quick as anybody could, where it went from one side of them to the other in a frame.
const SWINGS := 26.0
var _gun_yaw := INF

func _swing_gun(aim_yaw: float, delta: float) -> void:
	# (Through their own eyes it's fixed to the look of them.)
	_gun_yaw = aim_yaw if _gun_yaw == INF or eyes != null else rotate_toward(_gun_yaw, aim_yaw, SWINGS * delta)
	_gun_pivot.rotation.y = _gun_yaw

func _show(delta: float, speed: float) -> void:
	_see_through(delta)
	_tag.modulate.a = 1.0
	# (Nobody needs their own name over their head when there's nobody else.)
	# (Nobody's name or ring over the last look at the town.)
	var on: bool = game == null or not game.over()
	_tag.visible = on and (down or game == null or game.fighters.size() > 1)
	_ring.visible = on and not down
	_light_the_way(delta)
	if down:
		return
	if _fallen != null:
		_take_up(delta)
	if rig != null and rig.is_ragdoll():
		return
	var aim_yaw := atan2(-aim.x, -aim.z)
	var want_legs := aim_yaw
	var back := false
	var strafes := rig != null and rig.strafes()
	if speed > 0.6 and not strafes:
		var move_yaw := atan2(-velocity.x, -velocity.z)
		var off := wrapf(move_yaw - aim_yaw, -PI, PI)
		if absf(off) > TWIST_MAX and rolling <= 0.0:
			# Backing away from what they face: the legs point the other way and step back.
			move_yaw = wrapf(move_yaw + PI, -PI, PI)
			back = true
		want_legs = move_yaw
	if rolling > 0.0:
		want_legs = atan2(-_roll_dir.x, -_roll_dir.z)
	_legs = lerp_angle(_legs, want_legs, 1.0 - exp(-delta * 16.0))
	_pose.rotation.y = _legs
	_swing_gun(aim_yaw, delta)
	_ring.rotation.y = aim_yaw
	var twist := clampf(wrapf(_gun_yaw - _legs, -PI, PI), -TWIST_MAX, TWIST_MAX) if rolling <= 0.0 else 0.0
	if rig != null:
		rig.reverse = back
		if strafes:
			# The body faces the aim; the legs run whichever way it's going (forward, back
			# or sideways clips, blended).
			var v := Vector3(velocity.x, 0.0, velocity.z)
			var fwd := Vector3(-sin(_legs), 0.0, -cos(_legs))
			var right := Vector3(-fwd.z, 0.0, fwd.x)
			rig.move_dir = Vector2(v.dot(right), v.dot(fwd)).normalized() if v.length() > 0.5 else Vector2(0.0, 1.0)
		rig.locomote(speed / MODEL_SCALE if rolling <= 0.0 else 0.0)
		# Side-on to a long gun, from the waist up, and the head turned back along it.
		var side_on: float = LONG_GUNS[gun][1] if LONG_GUNS.has(gun) and rolling <= 0.0 and _sweep_t <= 0.0 else 0.0
		_side_on = lerpf(_side_on, side_on, 1.0 - exp(-delta * 14.0))
		# (And knocked back by it as it goes off, the eyes staying on the mark.)
		for part: Array in [["spine", 0.4, 0.4], ["chest", 0.4, 0.6], ["neck", 0.2, -0.45], ["head", 0.0, -0.55]]:
			var turn: float = twist * float(part[1]) + _side_on * float(part[2])
			var jolt: float = _kick * float(Carry.JOLTS[part[0]])
			rig.layer(String(part[0]), Vector3(jolt, turn + jolt * 0.6, 0.0) if absf(turn) > 0.01 or absf(jolt) > 0.002 else Vector3.ZERO)
		if rolling > 0.0 and not rig.has_clip("roll"):
			# No roll clip in this model: tuck and tumble the whole body.
			var k := 1.0 - rolling / ROLL_TIME
			_pose.rotation.x = -TAU * k
			_pose.position.y = 0.75 * sin(k * PI) * 0.6 + 0.4 * sin(k * PI)
		else:
			_pose.rotation.x = 0.0
			_pose.position.y = 0.0
		# The kick, where the model has no clip for it: the right leg driven out from the
		# hip, the body thrown back behind it.
		if _kick_t > 0.0 and not rig.has_clip("kick"):
			var kk := sin((1.0 - _kick_t / HordeArms.KICK_TIME) * PI)
			rig.layer("thigh.R", Vector3(-1.5 * kk, 0.0, 0.0))
			rig.layer("shin.R", Vector3(0.35 * kk, 0.0, 0.0))
			rig.layer("hips", Vector3(0.3 * kk, 0.0, 0.0))
		elif eyes != null:
			# From their own eyes: high enough to see the boot go in.
			var kk := sin((1.0 - _kick_t / HordeArms.KICK_TIME) * PI) if _kick_t > 0.0 else 0.0
			rig.layer("thigh.R", Vector3(-0.55 * kk, 0.0, 0.0))
			_kick_up = true
		elif _kick_up or not rig.has_clip("kick"):
			_kick_up = false
			rig.layer("thigh.R", Vector3.ZERO)
			rig.layer("shin.R", Vector3.ZERO)
			rig.layer("hips", Vector3.ZERO)
		_show_hurt()
	# What's in hand.
	var sweeping := _sweep_t > 0.0
	var hide := rolling > 0.0
	for g: String in _guns:
		(_guns[g] as Node3D).visible = g == gun and not sweeping and not hide
	_hook.visible = sweeping and not hide
	if _pack != null:
		_pack.visible = gun == "flamer" or found == "flamer"
	if _outlined and _ghost != null:
		Held.mask(_ghost, _hook if sweeping else _guns[gun], global_position, rig)
	_leave_trail(sweeping and rig != null and rig.strikes_now())
	var gm: Node3D = _guns[gun]
	var long: bool = gm.get_meta("two_handed", false)
	# The gun goes where the chest goes: down and forward as the body leans into a run,
	# so it stays in the shoulder instead of hanging in the air where he stood.
	var follow := Vector3.ZERO
	if rig != null and rig.skeleton != null:
		var ci := rig.skeleton.find_bone("chest")
		if ci >= 0:
			if _chest_rest == Vector3.INF:
				_chest_rest = rig.to_local(rig.skeleton.global_transform * rig.skeleton.get_bone_global_rest(ci).origin)
			var now := rig.to_local(rig.bone_position("chest"))
			var d := rig.global_basis * (now - _chest_rest)
			# Into the gun's own frame (it turns with the aim).
			follow = _gun_pivot.global_basis.inverse() * d
			_gun_follow = _gun_follow.lerp(follow, 1.0 - exp(-delta * 18.0))
	gm.position = (LONG_GUNS[gun][0] if LONG_GUNS.has(gun) else GUN_AT) + _gun_follow + Vector3(0.0, 0.0, _kick)
	gm.rotation.x = _kick * 0.9
	_first_person(delta, gm, long, speed)
	if rig != null and not hide:
		if sweeping:
			# (The clip has the arms, and the right fist the boathook.)
			rig.reach_free()
		else:
			# The trigger hand closes on the grip: knuckles forward, palm to the gun. The
			# other hand cradles a long gun's fore-end from below.
			var fwd := -gm.global_basis.z.normalized() if eyes != null else -_gun_pivot.global_basis.z
			var right := _gun_pivot.global_basis.x
			var up := gm.global_basis.y.normalized() if eyes != null else Vector3.UP
			var gscale := HordeArms.GUN_SCALE
			rig.hold("R", gm.global_position + right * 0.02 * gscale, (fwd * 0.9 + up * 0.12).normalized(), -right, Vector3.DOWN + right * 0.7, 1.25)
			if long:
				var fore := _fore(gm, delta)
				# Under it, the fingers coming up round the far side. (Seen from the eye,
				# the hand goes right across.)
				var across := (fwd * 0.4 + right * 0.9 if eyes != null else fwd * 0.55 + right * 0.8).normalized()
				rig.hold("L", fore - up * 0.022 * gscale, across, up, Vector3.DOWN - right * 0.5, LONG_GUNS[gun][3] if LONG_GUNS.has(gun) else 1.4)
			else:
				rig.reach_free("L")
	elif rig != null:
		rig.reach_free()
	# Footfalls.
	if speed > 2.0 and rolling <= 0.0:
		_step_t -= delta * speed / SPEED
		if _step_t <= 0.0:
			_step_t = 0.3
			Audio.sfx("step", global_position, -16.0, 0.2)

# The air behind the head of the boathook, where it's brought down (a sweep has its own:
# HordeFx.arc).
func _leave_trail(on: bool) -> void:
	if _trail != null:
		_trail.follow(hook_head(), hook_back(), on and float(_blow.get("arc", 0.0)) <= 70.0)

# Where the left hand takes hold of a long gun: its fore-end, or as far along it as the arm
# goes.
func _fore(gm: Node3D, delta: float) -> Vector3:
	var at := (gm.get_node("Fore") as Node3D).global_position
	var back := gm.global_basis.z.normalized()
	var from := rig.bone_position("upper_arm.L")
	var far := rig.arm_reach("L")
	var most: float = LONG_GUNS[gun][2] if LONG_GUNS.has(gun) else 0.0
	var want := 0.0
	while want < most and from.distance_to(at + back * (want + 0.03)) > far:
		want += 0.01
	_slid = lerpf(_slid, want, 1.0 - exp(-delta * 14.0))
	return at + back * _slid

# In first person the gun comes up beside the eye and points where they look, with a
# little weight to it: it lags a turn, rides the stride, and dips as it's changed.
func _first_person(delta: float, gm: Node3D, long: bool, speed: float) -> void:
	_bring = move_toward(_bring, 1.0 if eyes != null and rolling <= 0.0 and _sweep_t <= 0.0 else 0.0, delta * 6.0)
	if eyes == null:
		_sight = Vector2.ZERO
		return
	var now := Vector2(eyes.yaw, eyes.pitch)
	var turned := Vector2(wrapf(now.x - _sight.x, -PI, PI), now.y - _sight.y)
	_sight = now if absf(turned.x) > 1.0 else _sight + Vector2(turned.x, turned.y) * (1.0 - exp(-delta * 22.0))
	_stride_t += delta * speed * 1.7
	var k := _bring * _bring * (3.0 - 2.0 * _bring)
	var bob := clampf(speed / SPEED, 0.0, 1.0)
	var at := EYE_LONG if long else EYE_GUN
	at += Vector3(sin(_stride_t) * 0.012 * bob, -absf(cos(_stride_t)) * 0.014 * bob, _kick * 0.45)
	at += Vector3(clampf(turned.x * 0.25, -0.05, 0.05), clampf(turned.y * 0.2, -0.04, 0.04) - 0.22 * (1.0 - k), 0.0)
	var up_down := Basis(Vector3.RIGHT, -eyes.pitch)
	gm.position = gm.position.lerp(Vector3(0.0, EyeView.eye_height(rig), 0.0) + up_down * at, k)
	gm.rotation.x = lerpf(gm.rotation.x, -eyes.pitch + _kick * 0.7 - 0.5 * (1.0 - k), k)

# ---- the LAN ----

## What the other machines need to show this keeper.
func snap() -> Array:
	return [global_position, atan2(aim.x, aim.z), hp, max_hp, HordeArms.GUNS.keys().find(gun), ammo,
		(1 if firing else 0) | (2 if down else 0) | (4 if rolling > 0.0 else 0) | (8 if building else 0) | (16 if gone else 0), _sweep_seq, bombs, kills, revive, _kick_seq]

## `own`: this machine plays this keeper, so where it stands and what it does are its
## own; only what the host decides (health, down, ammunition) is taken.
func apply(a: Array, own: bool) -> void:
	if gone or int(a[6]) & 16 != 0:
		return
	var was_down := down
	hp = int(a[2])
	max_hp = int(a[3])
	var is_down := int(a[6]) & 2 != 0
	revive = float(a[10])
	kills = int(a[9])
	if is_down and not was_down:
		go_down()
	elif was_down and not is_down:
		get_up(float(hp) / float(max_hp))
		hp = int(a[2])
	if own:
		return
	_net_pos = a[0]
	var yaw := float(a[1])
	aim = Vector3(sin(yaw), 0.0, cos(yaw))
	gun = HordeArms.GUNS.keys()[clampi(int(a[4]), 0, HordeArms.GUNS.size() - 1)]
	ammo = int(a[5])
	firing = int(a[6]) & 1 != 0
	if int(a[6]) & 4 != 0 and rolling <= 0.0:
		rolling = ROLL_TIME
		_roll_dir = Vector3(velocity.x, 0.0, velocity.z).normalized() if velocity.length() > 0.5 else aim
	building = int(a[6]) & 8 != 0
	_sweep_seq = int(a[7])
	bombs = int(a[8])
	if a.size() > 11:
		_kick_seq = int(a[11])

## The host: what a keeper on another machine says of itself (it moves itself).
func apply_owner(a: Array) -> void:
	_net_pos = a[0]
	var yaw := float(a[1])
	aim = Vector3(sin(yaw), 0.0, cos(yaw))
	if a.size() > 5:
		point = a[5]
	if a.size() > 6:
		_kick_seq = int(a[6])
	var g := int(a[2])
	gun = HordeArms.GUNS.keys()[clampi(g, 0, HordeArms.GUNS.size() - 1)]
	if gun != "revolver" and gun != found:
		gun = "revolver"
	firing = int(a[3]) & 1 != 0 and not down
	if int(a[3]) & 4 != 0 and rolling <= 0.0:
		rolling = ROLL_TIME
		_mercy = maxf(_mercy, ROLL_TIME + 0.08)
		_roll_dir = aim
	building = int(a[3]) & 8 != 0
	_sweep_seq = int(a[4])

func owner_snap() -> Array:
	return [global_position, atan2(aim.x, aim.z), HordeArms.GUNS.keys().find(gun),
		(1 if firing else 0) | (4 if rolling > 0.0 else 0) | (8 if building else 0), _sweep_seq, point, _kick_seq]
