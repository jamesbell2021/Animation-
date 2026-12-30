class_name Player
extends CharacterBody3D

const SPEED := Balance.KEEPER_SPEED
const SPRINT := Balance.KEEPER_SPRINT
const SPRINT_MAX := Balance.KEEPER_SPRINT_MAX
const SPRINT_COOLDOWN := Balance.KEEPER_SPRINT_COOLDOWN
const ATTACK_RANGE := 2.5
const ATTACK_DMG := 20
const ATTACK_ARC_DEG := 60.0
## The boathook's three blows, one after another if the key's pressed again in time: a slash
## from the right, the backhand that answers it, and one brought down over their heads. They're
## struck with the whole body (keeper_clips.py), and each does what it does when the head of the
## hook gets there ("hit" in the clip's facts), not when the key goes down.
##   hurts   how hard, in ATTACK_DMGs        shoves  how far it sends them (hit_push)
##   again   how long till the next (s)      arc     how far round it goes, each side
##   reach   how far out (m)
##   step    how fast they step into it (m/s, fading with PUSH_DECAY), further each time, after
##           what they've driven back. The clips' feet are made to it: change both together.
const BLOWS := [
	{"clip": "swing", "hurts": 1.0, "again": 0.55, "shoves": 1.0, "arc": ATTACK_ARC_DEG, "reach": ATTACK_RANGE, "step": 2.2},
	{"clip": "swing2", "hurts": 1.0, "again": 0.55, "shoves": 1.0, "arc": ATTACK_ARC_DEG, "reach": ATTACK_RANGE, "step": 3.0},
	{"clip": "swing3", "hurts": 1.4, "again": 0.85, "shoves": 2.0, "arc": 45.0, "reach": ATTACK_RANGE + 0.3, "step": 3.4},
]
## How long after the next could have come it still follows on (s); and how long before that
## the key can be pressed and not be lost.
const FOLLOWS_ON := 0.45
const EARLY := 0.25
## (For a stand-in with no clips.)
const HIT_AFTER := 0.12
## The step forward into a kick (m/s, fading with PUSH_DECAY: about a quarter of a metre).
const LUNGE := 2.2
const SWING_TIME := 0.2
## The chest kick: the nearest few in front go limp and fly (a crab only rocks back).
const KICK_RANGE := 2.4
const KICK_ARC_DEG := 45.0
const KICK_CD := 1.0
const KICK_DMG := 12
const KICK_MOST := 2
## How the boot sends one off (m/s, over the square root of its mass): along, and up.
const KICK_THROW := 8.0
const KICK_LIFT := 4.0
const INTERACT_RANGE := 2.2
# The boathook and interactions only reach things on roughly the keeper's own level,
# so nothing is struck or repaired through the crag's walls.
const REACH_HEIGHT := 1.5
const OPERATE_RANGE := 3.8
# Working the lamp: the keeper walks up to the door and goes in; leaving, steps back out.
const DOOR_STEP := 2.5
const DOOR_IN := 1.4
const DOOR_OUT := 3.1
const DOOR_WALK_SPEED := 3.2
# Repairs are a few hammer blows; refuelling is a pour from the oil can.
const STRIKE_TIME := 0.34
const STRIKES := 3
const POUR_TIME := 0.9
# Knocked flat (the Eel's surge) and shoved (the Crab's slam).
const PUSH_DECAY := 10.0
const FALL_SPEED := -5.0
## A jump: up a step of rock or a bank on the beach (not over a fence or up a cliff).
const JUMP_SPEED := Balance.KEEPER_JUMP_SPEED
const GRAVITY := Balance.KEEPER_GRAVITY
## Walking into a fence this long climbs over it.
const VAULT_AFTER := 0.25
const VAULT_TIME := 0.6
## How fast one goes over something with no way round it (m/s).
const SCRAMBLE := 2.4
const VAULT_LIFT := 1.5
const BODY_COLOR := Color(0.85, 0.65, 0.2)
# Knocked down by a hard hit: how hard (per point of damage) and for how long.
# How a blow lands, by its damage: below FLINCH_BELOW a flinch; up to FLOOR_FROM a
# stagger back (a step to catch the weight, a moment out of control); from FLOOR_FROM
# the blow shows for REACT_TIME and then the keeper goes down as a ragdoll.
const FLINCH_BELOW := 12
const FLOOR_FROM := 25
const REACT_TIME := 0.16
# The boathook thrown like a harpoon at a Smotherer on the tower, from this close.
const THROW_RANGE := 10.0
const THROW_CD := 1.0
const HIT_IMPULSE := 3.0
const HIT_DOWN_TIME := 0.7
# What the keeper's body weighs as a ragdoll (CharacterRig.body_weight), to turn a shove
# (m/s) into an impulse.
const RAG_MASS := 41.5
const BASE_HP := Balance.KEEPER_HP
# The flare gun: two shots, reloaded at the cottage.
const FLARES_MAX := Balance.KEEPER_FLARES_MAX
const FLARE_RANGE := 14.0
const FLARE_PAD_DIST := 10.0
const REVIVE_RANGE := 1.5
const REVIVE_HP := Balance.REVIVE_HEALTH
const DAWN_HP := Balance.DAWN_HEALTH
const LANTERN_COLOR := Color(1.0, 0.68, 0.32)
# The keeper GLBs are 2.05 m tall; scaled so the keeper stands about 1.75 m.
const MODEL_SCALE := 0.85
const TURN_SPEED := 12.0
const AIM_FACE_TIME := 0.45
const STRIDE := 2.4
const LEG_SWING := 0.65
const ARM_SWING := 0.5
const STEP_EVERY := 0.42
# Hunger and warmth (0 to 100). Hunger drains all the time (faster sprinting); warmth
# drains outdoors at night, faster in rain and a storm, and comes back by day, by a
# fire or a lit stove, or up in the lamp room.
const HUNGER_RATE := Balance.HUNGER_RATE
const COLD_NIGHT := Balance.COLD_NIGHT_RATE
const WEATHER_COLD := [1.0, 1.6, 2.2]
const SUN_WARM := 0.25
const SHELTER_WARM := 0.6
## Below this a keeper is hungry (slower) or cold (slower, and slow to swing).
const LOW_NEED := 25.0
## Starving or freezing: a point of health lost this often.
const NEED_HURT_EVERY := 2.5

var idx := 0
## Played by the computer (a helper keeper), not a person: gets no view of its own.
## Its KeeperAI steers it through ai_move and ai_held instead of the input actions.
var ai := false
var ai_move := Vector2.ZERO
var ai_held := {}
## A helper's one-off presses this frame (the attack that draws a bow or fires a barrel),
## and the point it aims its arrows at; KeeperAI sets them.
var ai_just := {}
var ai_point := Vector3.INF
## 100 fed, 0 starving; 100 warm, 0 freezing.
var hunger := 100.0
var warmth := 100.0
var _need_hurt_t := 0.0
var _need_warned := {}
var downed := false
var revive_progress := 0.0
var hp := 100
var max_hp := 100
var camera: Camera3D
var lamp: Lamp
var operating := false
## Up a guard tower, working its searchlight (null when not).
var manning: Searchlight = null

var _aim := Vector3(0.0, 0.0, -1.0)
var _attack_cd := 0.0
var _sprint_t := 0.0
var _sprint_cd := 0.0
var _swing_t := 0.0
var _hook_pivot: Node3D
var _target: Node = null
## The rigged keeper (art/characters): animated in code, ragdolls when knocked down.
var rig: CharacterRig
# Seconds left lying as a ragdoll before getting up (downed keepers wait for a revive).
var _rag_t := 0.0
var _last_safe := Vector3.ZERO
var _walk_phase := 0.0
var _move_amount := 0.0
var _aim_face_t := 0.0
var _step_t := 0.0
var _breath := 0.0
var facing := 0.0
var _pose: Node3D
var _lantern_light: OmniLight3D
var _lantern_power := 1.5
var _hand_light: OmniLight3D
var _lantern_glass: StandardMaterial3D
var _lantern_globe: StandardMaterial3D
## How they hold what they carry (null for a stand-in without a rig).
var _carry: Carry
## How near the nearest creature is (m, INF: none by).
var _near := INF
var _ring: MeshInstance3D
var _tag: Label3D
var _flicker := 0.0
# Climbing a ladder: carried from one end to the other, no control meanwhile.
var _climb_from := Vector3.ZERO
var _climb_to := Vector3.ZERO
var _climb_t := -1.0
var _climb_len := 1.0
# Where the mouse cursor meets the ground or the sea, while working the lamp.
var _lamp_point := Vector3.INF
# Walking in or out of the lighthouse door, or busy with a tool: no control meanwhile.
var _scripted := false
var _inside := false
var _walking_in := false
var _walk_tween: Tween
var _hook_holder: Node3D
var _hammer: Node3D
var _can: Node3D
var _job_tool := ""
var _job_t := 0.0
var _job_len := 0.0
var _job_target: Node
var _job_strikes := 0
var _prone_t := 0.0
var _push := Vector3.ZERO
# What the finished job calls on its target: "interact", or "use_dirty" at the lighthouse.
var _job_action := "interact"
## In a menu (the cottage, a trap slot): stands still, takes no other input.
var in_menu := false
## How they're being walked while they are (the last step or two to the wheel: EscapeHelm).
var led := Vector3.ZERO
# Holding interact over a downed mate this frame (kneels over them).
var _reviving := false
## The boathook is in hand (false while it lies where it was thrown).
var has_hook := true
## What else they fight with, from the shed (the longbow, shotgun, flamer, petrol bombs).
var arsenal: Arsenal
## What a blow from this keeper is, for the dawn tally ("hook", "arrow", "shot", ...).
var hit_kind := "hook"
## How hard the blow being dealt shoves (Enemy.take_damage): 1 a boathook blow, more for
## a full-draw arrow or a point-blank barrel; the weapon sets it for the blow, then puts it back.
var hit_push := 1.0
## LAN, on the host: this keeper's person plays on another machine; its controls come
## over the network (Net.input_for).
var remote := false
## LAN, on a client: every keeper is a puppet, going where the host says (net_apply).
var puppet := false
## A puppet's prompt, as the host has it.
var net_prompt := ""
## LAN: the name of the person playing this keeper (shown over it).
var net_name := ""
## Gone aboard the relief boat (the end of the chapter).
var boarded := false
## In the rowing boat (RowingBoat), at seat `ride_seat` (0 at the oars). While it's
## set the boat carries the keeper and nothing else is done.
var riding: Node3D = null
var ride_seat := 0
var _ride_t := 0.0
var _ride_from := Vector3.ZERO
var _ride_out := false
var _ride_to := Vector3.ZERO
var _ride_layers := false
var _ride_mask := Vector2i.ZERO
var _net: Array = []
var _net_shot := -1
# Reeling from a blow: slid back over the stagger clip's slide, no control meanwhile.
var _stagger_t := 0.0
var _stagger_len := 0.45
var _stagger_dir := Vector3.ZERO
var _stagger_travel := 0.5

func _ready() -> void:
	add_to_group("player")
	collision_layer = 2
	collision_mask = 1 | 4 | 8
	# Faceted ground: let the keeper step over small rises. Terrain.walkable keeps them off cliffs.
	floor_max_angle = deg_to_rad(60.0)
	# (Or it takes a crease in the ground for a wall, and there they stick.)
	floor_block_on_wall = false
	_pose = Node3D.new()
	_pose.name = "Pose"
	add_child(_pose)
	_hook_pivot = Node3D.new()
	_hook_holder = Node3D.new()
	_hook_pivot.add_child(_hook_holder)
	_build_tools()
	rig = CharacterRig.create(Players.MODELS[idx % Players.MODELS.size()])
	if rig != null:
		_pose.add_child(rig)
		# Moonlight along their edge (shaders/rim.gdshader), so they stand off dark ground.
		if rig.material != null:
			var rim := ShaderMaterial.new()
			rim.shader = load("res://shaders/rim.gdshader")
			rim.set_shader_parameter("energy", 0.35)
			rig.material.next_pass = rim
		# Tools are held in the right hand, pointing forward.
		rig.attach_aligned("hand.R", _hook_pivot, Vector3(0.0, -0.05, -0.02))
		rig.got_up.connect(_on_got_up)
	else:
		_hook_pivot.position = Vector3(0.4, 0.9, 0.0)
		_pose.add_child(_hook_pivot)
		Geo.cyl(_pose, 0.35, 1.2, BODY_COLOR, Vector3(0.0, 0.6, 0.0))
		Geo.cyl(_pose, 0.22, 0.32, Color(0.9, 0.75, 0.62), Vector3(0.0, 1.38, 0.0))
		Geo.cyl(_pose, 0.25, 0.1, Color(0.15, 0.18, 0.3), Vector3(0.0, 1.57, 0.0))
	_build_lantern()
	_build_marker()
	Cycle.phase_changed.connect(_on_phase_changed)
	_set_lantern(Cycle.phase == Cycle.Phase.DUSK or Cycle.phase == Cycle.Phase.NIGHT)
	if not _build_hook():
		Geo.box(_hook_holder, Vector3(0.06, 0.06, 1.6), Color(0.18, 0.15, 0.12), Vector3(0.0, 0.0, -0.6))
		Geo.box(_hook_holder, Vector3(0.06, 0.25, 0.06), Color(0.3, 0.3, 0.32), Vector3(0.0, -0.1, -1.4))
	# (Rounded underfoot. A drum's flat end stuck fast now and then where two slopes of the
	# ground met, with nothing in the way: a keeper stood walking on the spot.)
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.6
	var cs := CollisionShape3D.new()
	cs.shape = cap
	cs.position = Vector3(0.0, 0.8, 0.0)
	add_child(cs)
	arsenal = Arsenal.new(self)
	add_child(arsenal)

## Loads a Z-up, vertex-coloured GLB from art/ and stands it upright. Returns null if
## the file is missing or not imported yet, so the primitive fallback is used.
static func load_art(path: String) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var scene := load(path) as PackedScene
	if scene == null:
		return null
	var node := scene.instantiate() as Node3D
	if node == null:
		return null
	var mat := Look.vertex_mat(0.9)
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			n.material_override = mat
		stack.append_array(n.get_children())
	return node

func _build_hook() -> bool:
	var h := Held.tool("boathook")
	if h == null:
		return false
	_hook_holder.add_child(h)
	return true

# A claw hammer for repairs and an oil can for the lamp, carried in place of the boathook:
# drawn a little larger than life so they read from the camera.
func _build_tools() -> void:
	_hammer = Held.tool("hammer", 1.35)
	if _hammer == null:
		_hammer = Node3D.new()
		Geo.box(_hammer, Vector3(0.05, 0.3, 0.6), Color(0.45, 0.33, 0.2), Vector3(0.0, 0.0, -0.3))
	_hook_pivot.add_child(_hammer)
	_hammer.visible = false
	_can = Held.tool("can", 1.15)
	if _can == null:
		_can = Node3D.new()
		Geo.box(_can, Vector3(0.2, 0.4, 0.3), Color(0.55, 0.16, 0.12), Vector3(0.0, -0.3, -0.1))
	_hook_pivot.add_child(_can)
	_can.visible = false

# A paraffin hurricane lamp: lights the keeper's way at night, from the left hand or,
# when that's wanted, from the belt (Carry).
func _build_lantern() -> void:
	var lantern := Node3D.new()
	lantern.name = "Lantern"
	var bail: Pendulum = null
	if rig != null:
		# Hanging by its bail from the left fist, free to swing.
		bail = Pendulum.new()
		bail.name = "Bail"
		bail.follow = self
		rig.attach_aligned("hand.L", bail, Vector3(0.0, -0.075, 0.0))
		bail.hang.add_child(lantern)
	else:
		_pose.add_child(lantern)
		lantern.position = Vector3(-0.42, 0.95, -0.1)
	_lantern_glass = Look.glow_mat(Color(0.25, 0.2, 0.15), 0.0)
	var lamp := Held.tool("lantern", 1.1)
	if lamp != null:
		lantern.add_child(lamp)
		Held.as_lamp(lamp)
		var flame := Held.part(lamp, "flame")
		if not flame.is_empty():
			(flame[0] as MeshInstance3D).set_surface_override_material(flame[1], _lantern_glass)
		var globe := Held.part(lamp, "glass")
		if not globe.is_empty():
			_lantern_globe = ((globe[0] as MeshInstance3D).get_surface_override_material(globe[1]) as StandardMaterial3D).duplicate()
			(globe[0] as MeshInstance3D).set_surface_override_material(globe[1], _lantern_globe)
	_lantern_light = OmniLight3D.new()
	var own_arms := CharacterRig.arms_bit(0) | CharacterRig.arms_bit(1)
	_lantern_light.light_cull_mask = 0xFFFFFFFF & ~(HarbourProps.ROOF_LAYER | Held.LAMP | own_arms)
	_lantern_light.light_color = LANTERN_COLOR
	_lantern_light.omni_range = 6.5
	_lantern_light.position = LANTERN_AT
	# (All twenty-four finds: a light kept.)
	if Finds.everything():
		_lantern_light.omni_range *= Finds.LANTERN_FAR
		_lantern_power *= Finds.LANTERN_BRIGHT
	_lantern_light.omni_attenuation = 1.4
	_lantern_light.light_volumetric_fog_energy = 0.6
	# (Low and close: everything near them throws a long shadow, and it swings.)
	Shades.may(_lantern_light, 2.5, 0.05, 0.62)
	lantern.add_child(_lantern_light)
	# Through their own eyes, the hand it hangs from and the sleeve are a span from the flame,
	# and would burn out white: they've this, which falls off more as an eye would have it.
	_hand_light = OmniLight3D.new()
	_hand_light.light_cull_mask = own_arms
	_hand_light.light_color = LANTERN_COLOR
	_hand_light.light_energy = 1.5
	_hand_light.light_specular = 0.2
	_hand_light.light_volumetric_fog_energy = 0.0
	_hand_light.omni_range = 1.5
	_hand_light.omni_attenuation = 0.5
	_hand_light.position = LANTERN_AT
	_hand_light.visible = false
	lantern.add_child(_hand_light)
	if bail != null:
		_carry = Carry.new(self)
		add_child(_carry)
		_carry.lantern(bail)

const LANTERN_AT := Vector3(0.0, -0.25, 0.0)

func _burn_lantern() -> void:
	_lantern_light.light_energy = _lantern_power * (1.0 + 0.08 * sin(_flicker * 11.0) * sin(_flicker * 7.3))
	_hand_light.visible = rig != null and rig._own
	Shades.off_the_hip(_lantern_light, (_lantern_light.get_parent() as Node3D).to_global(LANTERN_AT), global_position)

func _set_lantern(lit: bool) -> void:
	_lantern_light.visible = lit
	_hand_light.visible = false
	_lantern_glass.albedo_color = LANTERN_COLOR if lit else Color(0.25, 0.2, 0.15)
	_lantern_glass.emission = LANTERN_COLOR
	_lantern_glass.emission_energy_multiplier = Held.FLAME if lit else 0.0
	if _lantern_globe != null:
		Held.light_glass(_lantern_globe, lit)

func _on_phase_changed(p: int) -> void:
	_set_lantern(p == Cycle.Phase.DUSK or p == Cycle.Phase.NIGHT)
	# Morning: the lamp is out, so the keeper comes down and out to start the day.
	if p == Cycle.Phase.DAWN and _inside:
		_toggle_operate()
	if p == Cycle.Phase.DAWN and downed:
		revive(DAWN_HP)

# Coloured ring and name tag, shown when more than one keeper is playing.
func _build_marker() -> void:
	var col: Color = Players.color_of(idx)
	_ring = Look.ring(col, 0.46)
	# (For the view from overhead: down on the ground nobody needs one.)
	_ring.layers = CharacterRig.marks_bit(0)
	add_child(_ring)
	_tag = Label3D.new()
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.no_depth_test = true
	_tag.fixed_size = true
	_tag.pixel_size = 0.00075
	_tag.font_size = 26
	var tag_font := Fonts.title()
	if tag_font:
		_tag.font = tag_font
	_tag.outline_size = 8
	_tag.modulate = col
	_tag.position.y = 2.25
	add_child(_tag)
	var multi := Players.count() > 1 or Players.wanted > 1
	# (Alone with the computer's keepers, a ring says which is you; a name would be in the way.)
	_ring.visible = multi or Players.helpers
	_tag.visible = multi

# ---- hunger and warmth ----

func _needs(delta: float) -> void:
	hunger = maxf(0.0, hunger - HUNGER_RATE * (1.5 if _sprint_t > 0.0 else 1.0) * Difficulty.needs() * delta)
	var heat := 0.0
	for h in get_tree().get_nodes_in_group("heat"):
		heat = maxf(heat, h.heat_at(global_position))
	var night := Cycle.phase == Cycle.Phase.DUSK or Cycle.phase == Cycle.Phase.NIGHT
	if _inside:
		warmth += SHELTER_WARM * delta
	elif heat > 0.0:
		warmth += heat * delta
	elif night:
		warmth -= COLD_NIGHT * float(WEATHER_COLD[Weather.tonight()]) * Difficulty.needs() * delta
	else:
		warmth += SUN_WARM * delta
	warmth = clampf(warmth, 0.0, 100.0)
	_warn_need("hungry", hunger, "%s is hungry: eat at the cottage, or in the camp's mess." % keeper_name())
	_warn_need("cold", warmth, "%s is cold: warm up by a fire or the camp's stove." % keeper_name())
	if hunger <= 0.0 or warmth <= 0.0:
		_need_hurt_t += delta
		if _need_hurt_t >= NEED_HURT_EVERY:
			_need_hurt_t = 0.0
			if hp > 1:
				hp -= 1
			else:
				take_damage(1)
	else:
		_need_hurt_t = 0.0

# What to press, or why not: for whoever's at the controls. (A helper taking the lamp used
# to put its own instructions on your screen.)
func _tell(text: String) -> void:
	if not ai:
		Events.message.emit(text)

func _warn_need(key: String, v: float, text: String) -> void:
	if v < LOW_NEED and not _need_warned.get(key, false):
		_need_warned[key] = true
		if not ai or v <= 0.0:
			Events.message.emit(text)
	elif v > LOW_NEED + 15.0:
		_need_warned[key] = false

## How fast hunger and cold let a keeper move.
func need_speed() -> float:
	return (0.85 if hunger < LOW_NEED else 1.0) * (0.9 if warmth < LOW_NEED else 1.0)

## A meal: fed again.
func eat_meal() -> void:
	hunger = 100.0
	Events.did.emit("eat", self)

func keeper_name() -> String:
	return Players.NAMES[idx % Players.NAMES.size()]

func _act(a: String) -> String:
	return Players.action(idx, a)

# An action pressed this frame, or held: from the keeper's own controls, or for a
# helper keeper, from its KeeperAI (which calls the one-off actions directly).
## The conversation this keeper is in (Villager.talk_to), if any.
var talking: TalkStrip
## Walk this far off and it's over.
const TALK_REACH := 3.4

func begin_talk(s: TalkStrip) -> void:
	talking = s
	s.confirm_key = Settings.keys_in(_keys("[E]"), idx)
	s.numbers = idx == 0 and not InputSetup.pad_active

# In a conversation: E goes on or says what's lit, the wheel or the d-pad moves along,
# the number keys say one straight off. Everything else still works, and hitting
# something, being hit or walking away ends it.
func _talk_step() -> void:
	if not is_instance_valid(talking) or not talking.is_open():
		talking = null
		return
	var them := talking.speaker
	if them == null or not is_instance_valid(them) or Geo.flat_dist(them.global_position, global_position) > TALK_REACH or downed or _just("attack") or _just("operate") or _just("kick"):
		talking.shut()
		talking = null
		return
	if velocity.length() < 0.3 and not operating:
		var d := them.global_position - global_position
		facing = lerp_angle(facing, atan2(-d.x, -d.z), 0.15)
		rotation.y = facing
	if _just("weapon_next"):
		talking.move(1)
	elif _just("weapon_prev"):
		talking.move(-1)
	if idx == 0 and not remote:
		for i in 5:
			var a := "weapon_%d" % (i + 1)
			if InputMap.has_action(a) and Input.is_action_just_pressed(a):
				talking.pick(i + 1)
	if _just("interact"):
		talking.confirm()

# ---- at a rod (FishingSpot) ----

## Where they're fishing from, while they are: held to the edge, the rod in their hands,
## and whatever they had in them put by.
var angling: FishingSpot

func take_rod(spot: FishingSpot) -> void:
	leave_light()
	_stop_operating()
	angling = spot
	velocity = Vector3.ZERO
	_target = null
	_swing_t = 0.0
	if arsenal != null:
		arsenal.cease()
		arsenal.refresh()
	if rig != null:
		rig.activity("")

func leave_rod() -> void:
	angling = null
	velocity = Vector3.ZERO
	facing = rotation.y
	if arsenal != null:
		arsenal.refresh()

# Something's got hold of them: the rod goes down, whatever's on it.
func _drop_rod() -> void:
	if angling != null:
		angling.put_down()

func _just(a: String) -> bool:
	if remote:
		return Net.just(idx, a)
	if ai:
		return bool(ai_just.get(a, false))
	if Net.menu_up or a == "attack" and _hud_took_click():
		return false
	return Input.is_action_just_pressed(_act(a))

func _held(a: String) -> bool:
	if remote:
		return Net.held(idx, a)
	if not ai and (Net.menu_up or a == "attack" and _hud_took_click()):
		return false
	return bool(ai_held.get(a, false)) if ai else Input.is_action_pressed(_act(a))

# Keeper one's left click went to the HUD (a panel folded): not a swing.
func _hud_took_click() -> bool:
	return idx == 0 and InputSetup.hud_click

func aim_yaw() -> float:
	return atan2(-_aim.x, -_aim.z)

func aim_dir() -> Vector3:
	return _aim

## The way the keeper's body faces, flat.
func facing_dir() -> Vector3:
	return Vector3(-sin(facing), 0.0, -cos(facing))

# ---- jumping, and climbing over fences ----

var _vy := 0.0
var _vault_k := -1.0
var _vault_from := Vector3.ZERO
var _vault_to := Vector3.ZERO
var _vault_push := 0.0
var _vault_mask := 0
var _vault_time := VAULT_TIME
var _air_layered := false

# Up while a jump carries the keeper, then falling; standing, nothing.
func _fall(delta: float) -> float:
	if is_on_floor() and _vy <= 0.0:
		_vy = 0.0
	else:
		_vy = maxf(_vy - GRAVITY * delta, FALL_SPEED)
	return _vy

# Walking into a fence (and on into it) for a moment: climb over to the far side, if
# there's ground there to land on. Creatures can't; keepers have hands.
func _check_vault(delta: float, wish: Vector3) -> void:
	var fence: Fence = null
	var normal := Vector3.ZERO
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		if c.get_collider() is Fence:
			fence = c.get_collider()
			normal = c.get_normal()
			break
	var flat := wish
	if fence == null or fence.is_destroyed() or flat.length() < 0.5 or flat.normalized().dot(-Vector3(normal.x, 0.0, normal.z).normalized()) < 0.5:
		_vault_push = 0.0
		return
	_vault_push += delta
	if _vault_push < VAULT_AFTER:
		return
	_vault_push = 0.0
	var local := fence.to_local(global_position)
	var to := fence.to_global(Vector3(clampf(local.x, -fence.length * 0.5 + 0.3, fence.length * 0.5 - 0.3), 0.0, -signf(local.z) * 0.85))
	if not Terrain.walkable(to.x, to.z):
		return
	to.y = Terrain.height_at(to.x, to.z) + 0.05
	_vault_from = global_position
	_vault_to = to
	_vault_k = 0.0
	_vault_time = VAULT_TIME
	_vault_mask = collision_mask
	collision_mask = 0
	_vy = 0.0
	facing = atan2(-(to.x - global_position.x), -(to.z - global_position.z))
	rotation.y = facing
	Audio.sfx("step", global_position, -2.0, 0.15)

## Up and over whatever's between them and `to` (a helper with no way round it).
func scramble(to: Vector3) -> void:
	_vault_from = global_position
	_vault_to = to
	_vault_k = 0.0
	_vault_time = maxf(VAULT_TIME, Geo.flat_dist(global_position, to) / SCRAMBLE)
	_vault_mask = collision_mask
	collision_mask = 0
	_vy = 0.0
	facing = atan2(-(to.x - global_position.x), -(to.z - global_position.z))
	rotation.y = facing

func _vaulting(delta: float) -> void:
	_vault_k = minf(1.0, _vault_k + delta / _vault_time)
	var k := smoothstep(0.0, 1.0, _vault_k)
	global_position = _vault_from.lerp(_vault_to, k) + Vector3(0.0, sin(PI * _vault_k) * VAULT_LIFT, 0.0)
	velocity = Vector3.ZERO
	_air_pose(delta, true)
	_animate(delta)
	if _vault_k >= 1.0:
		_vault_k = -1.0
		collision_mask = _vault_mask

# Struck in the middle of it: that's the end of it. (They'd got up from where they were
# knocked to, and were back at the fence to finish it.)
func _end_vault() -> void:
	if _vault_k >= 0.0:
		_vault_k = -1.0
		collision_mask = _vault_mask

func is_vaulting() -> bool:
	return _vault_k >= 0.0

# Off the ground (a jump, a fence): knees up, as quickly as knees go, and down again as they
# land. (A step off a kerb or the foot of a ladder is no jump.)
const KNEES := 10.0
const NO_JUMP := 0.1
var _knees := 0.0
var _off_ground := 0.0

func _air_pose(delta: float, force: bool = false) -> void:
	if not _clips():
		return
	_off_ground = 0.0 if is_on_floor() else _off_ground + delta
	var up := force or (_off_ground > 0.0 and _vy > -1.0 and (_vy > 0.0 or _off_ground > NO_JUMP))
	_knees = move_toward(_knees, 1.0 if up else 0.0, delta * KNEES)
	if _knees > 0.0:
		var k := smoothstep(0.0, 1.0, _knees)
		rig.layer("thigh.L", Vector3(-0.9 * k, 0.0, 0.0))
		rig.layer("thigh.R", Vector3(-0.5 * k, 0.0, 0.0))
		rig.layer("shin.L", Vector3(1.2 * k, 0.0, 0.0))
		rig.layer("shin.R", Vector3(0.8 * k, 0.0, 0.0))
		_air_layered = true
	elif _air_layered and not _ride_layers:
		_knees_down()

func _knees_down() -> void:
	_knees = 0.0
	_air_layered = false
	for b in ["thigh.L", "thigh.R", "shin.L", "shin.R"]:
		rig.layer(b, Vector3.ZERO)

## A person's keeper shows as an outline in their colour through whatever hides them (the
## lighthouse, a tower, a hut's roof). Alone, inside a building, the roof is cut away instead.
## It is on only while something really stands between a camera and the keeper (a ray to
## their chest or head is blocked, or they are under a roof): the shader alone cannot tell
## a wall from the keeper's own body, and from the high camera it lit their boot tops,
## belt and shoulders in their colour (Callum's is gold) out in the open.
var _ghost: Ghost
var _outlined := false
const OUTLINE_CHECK := 0.1
const OUTLINE_LINGER := 0.3
## What can hide a keeper: the ground and the world's buildings (layer 1) and the town's
## solid props (HarbourProps.SOLID_LAYER). Keepers, creatures and ragdolls are not walls.
const HIDE_MASK := 1 | 4
var _outline_t := 0.0
var _seen_for := 0.0
var _blocked := false

## Inside a building's room: weapons put by, no room to swing.
var indoors := false
var _indoors_t := 0.0
## Under the ground (HiddenRoom): the lantern's lit whatever the hour.
var _below := false

func _process(delta: float) -> void:
	# (Turned since their own frame, by a helper's mind or on the way in at a door: the body's
	# still where it was.)
	if not is_nan(_body_yaw) and not (rig != null and rig.is_ragdoll()):
		_set_body()
	# A person's keeper shows through whatever hides them. Alone, the room's roof comes off
	# while they're inside it (Interior): it shows through what's left of that, and no more.
	var want := Run.active and not ai and visible \
		and not (CameraDirector.looking and CameraDirector.person == self) and not _below and angling == null
	if want:
		_outline_t -= delta
		if _outline_t <= 0.0:
			_outline_t = OUTLINE_CHECK
			var room := Interior.opened(get_tree()) if CameraDirector.person == self and Interior.cutaway_mode() else null
			if room != null and room.fade > 0.3:
				_blocked = false
			elif indoors or _hidden_from_view():
				_blocked = true
				_seen_for = 0.0
			else:
				_seen_for += OUTLINE_CHECK
				if _seen_for >= OUTLINE_LINGER:
					_blocked = false
		want = _blocked
	else:
		_blocked = false
	if want and not _outlined:
		set_outline(true)
	if _outlined and not _ghost.step(want, delta):
		set_outline(false)
	_indoors_t -= delta
	if _indoors_t <= 0.0:
		_indoors_t = 0.15
		var below := HiddenRoom.holding(global_position) != null
		if below != _below:
			_below = below
			_set_lantern(below or Cycle.phase == Cycle.Phase.DUSK or Cycle.phase == Cycle.Phase.NIGHT)
		var now := below or Interior.anywhere(get_tree(), global_position)
		if now != indoors:
			indoors = now
			if arsenal != null:
				if indoors:
					arsenal.cease()
				arsenal.refresh()

## Is something between a camera that shows this keeper and their chest or head?
func _hidden_from_view() -> bool:
	if not is_inside_tree():
		return false
	var space := get_world_3d().direct_space_state
	var cams: Array = Feel._cams.duplicate()
	if cams.is_empty() and get_viewport().get_camera_3d() != null:
		cams.append(get_viewport().get_camera_3d())
	for cam in cams:
		if not is_instance_valid(cam) or not (cam as Camera3D).is_inside_tree():
			continue
		var from := (cam as Camera3D).global_position
		for h: float in [1.0, 1.5]:
			var q := PhysicsRayQueryParameters3D.create(from, global_position + Vector3(0.0, h, 0.0), HIDE_MASK, [get_rid()])
			if not space.intersect_ray(q).is_empty():
				return true
	return false

func set_outline(on: bool) -> void:
	_outlined = on
	if rig == null:
		return
	if on and _ghost == null:
		_ghost = Ghost.new(Players.color_of(idx))
	if on and _carry != null:
		# (Now, not next frame: it still thinks they stand where it was last put on.)
		_carry.mask()
	if _ghost != null:
		_ghost.wear(rig, on)

func outlined() -> bool:
	return _outlined

## A keeper who's hit flashes red for a moment (not with reduced flashing).
static var _hurt_mat: ShaderMaterial
var _hurt_t := 0.0

func _flash_hurt() -> void:
	if Settings.calm_lights or rig == null:
		return
	if _hurt_mat == null:
		_hurt_mat = ShaderMaterial.new()
		_hurt_mat.shader = load("res://shaders/struck.gdshader")
		_hurt_mat.set_shader_parameter("color", Color(1.0, 0.15, 0.1))
		_hurt_mat.set_shader_parameter("strength", 0.55)
	var first := _hurt_t <= 0.0
	_hurt_t = 0.12
	if not first:
		return
	for m in rig.find_children("*", "MeshInstance3D", true, false):
		(m as MeshInstance3D).material_overlay = _hurt_mat
	while _hurt_t > 0.0 and is_inside_tree():
		await get_tree().process_frame
		_hurt_t -= get_process_delta_time() / maxf(Engine.time_scale, 0.04)
	for m in rig.find_children("*", "MeshInstance3D", true, false):
		(m as MeshInstance3D).material_overlay = null
	if _outlined and _ghost != null:
		_ghost.wear(rig, true)

func _physics_process(delta: float) -> void:
	_live(delta)
	_come_about(delta)

func _live(delta: float) -> void:
	if puppet:
		_puppet_step(delta)
		return
	if not Run.active:
		return
	if _air_layered and not _ride_layers and rig.is_ragdoll():
		# (Knocked flat in the middle of a jump: they don't get up with their knees in the air.)
		_knees_down()
	if remote:
		Net.input_frame(idx)
	_update_tag()
	if not downed:
		if Run.chapter != 2:
			_needs(delta)
	_flicker += delta
	if _lantern_light.visible:
		_burn_lantern()
	if _boot_t > 0.0:
		_boot_t -= delta
		if _boot_t <= 0.0 and riding == null and not downed and _stagger_t <= 0.0:
			_boot_in()
	_follow_through(delta)
	if riding != null:
		_ride_step(delta)
		return
	if downed:
		if rig != null and rig.is_ragdoll():
			_follow_ragdoll()
			# (Down in the water, they'd to be got up from the quay above it, by nobody's side.)
			_in_the_sea(delta)
			return
		velocity = Vector3(0.0, 0.0 if is_on_floor() else FALL_SPEED, 0.0)
		move_and_slide()
		return
	if rig != null and rig.is_ragdoll():
		_ragdolled(delta)
		return
	if _stagger_t > 0.0:
		_staggering(delta)
		return
	if _climb_t >= 0.0:
		_climbing(delta)
		return
	if _vault_k >= 0.0:
		_vaulting(delta)
		return
	if _prone_t > 0.0:
		_lying(delta)
		return
	if angling != null:
		facing = rotation.y
		return
	if in_menu:
		velocity = led
		_animate(delta)
		return
	if _scripted:
		if _job_tool != "":
			_work(delta)
		_animate(delta)
		return
	_attack_cd = maxf(0.0, _attack_cd - delta)
	_aim_face_t = maxf(0.0, _aim_face_t - delta)
	_update_aim()
	_update_swing(delta)
	if _just("operate"):
		if manning != null:
			leave_light()
		else:
			_toggle_operate()
	if manning != null:
		_on_light()
		return
	if _inside:
		# Up in the lamp room: aim and switch the beam; nothing else reaches in here.
		if operating and _just("beam_mode") and lamp:
			lamp.toggle_mode()
		return
	if operating:
		velocity.x = 0.0
		velocity.z = 0.0
		if _just("beam_mode") and lamp:
			lamp.toggle_mode()
	else:
		_move(delta)
		_switch_weapon()
		if indoors:
			if _just("attack") and not ai:
				Events.message.emit("No room to swing in here.")
		elif arsenal.in_hand():
			arsenal.tick(delta, _just("attack"), _held("attack"))
		elif _wants_blow(delta) and _attack_cd <= 0.0:
			_attack()
		_kick_cd = maxf(0.0, _kick_cd - delta)
		if _just("kick") and _kick_cd <= 0.0 and not indoors:
			_kick()
		if _just("flare"):
			_fire_flare()
		if _just("use_dirty"):
			_pour_dirty()
		# On a pad A is both use and jump: it jumps only with nothing to hand to use.
		var pad_a := _just("interact") and _just("jump")
		if _just("jump") and is_on_floor() and riding == null and not (pad_a and (talking != null or _find_interactable() != null)):
			_vy = JUMP_SPEED
			Audio.sfx("step", global_position, -4.0, 0.15)
	velocity.y = _fall(delta)
	velocity.x += _push.x
	velocity.z += _push.z
	_shoved = Vector3(_push.x, 0.0, _push.z)
	_push = _push.move_toward(Vector3.ZERO, PUSH_DECAY * delta)
	var before := global_position
	var wish := Vector3(velocity.x, 0.0, velocity.z)
	move_and_slide()
	if not _step_up(before, wish, delta):
		_prise_loose(before, wish)
	_clamp_to_island(before)
	# (How much of that they got: held at the edge of a ledge, it's nothing.)
	var got := 1.0
	var tried := Vector3(velocity.x, 0.0, velocity.z)
	if tried.length() > 0.1:
		got = clampf((global_position - before).dot(tried) / (tried.length_squared() * delta), 0.0, 1.0)
	_check_vault(delta, wish)
	_update_facing(delta)
	_animate(delta, got)
	_air_pose(delta)
	var mate := _downed_mate()
	_reviving = mate != null and _held("interact")
	if _reviving:
		var to: Vector3 = mate.global_position - global_position
		if Vector2(to.x, to.z).length() > 0.05:
			facing = atan2(-to.x, -to.z)
			rotation.y = facing
		mate.revive_progress += delta / float(Upgrades.pick("garden", Upgrades.REVIVE_TIME))
		if mate.revive_progress >= 1.0:
			mate.revive(REVIVE_HP)
		return
	if talking != null:
		_target = null
		_talk_step()
		return
	_target = _find_interactable()
	if _just("interact") and _target != null:
		var tool: String = _target.work_kind() if _target.has_method("work_kind") else ""
		if tool != "":
			_start_job(tool, _target)
		else:
			_target.interact(self)

# Face where the keeper walks; face the cursor while swinging or working the lamp.
## Whether the person playing them is looking out of their eyes (CameraDirector).
func own_eyes() -> bool:
	return CameraDirector.through and CameraDirector.person == self

## The most a body turns in a second (radians). The game turns a keeper at once, to strike or
## shoot or set to a job, or go in at a door; nobody's body can, and it was round from one
## frame to the next. Theirs comes about in a moment, and what's in their hands with it.
const COMES_ABOUT := 17.0
## How soon it's up to that (radians a second, a second), and how it settles (the share of
## what's left, a second). It gets going and it stops, as a body does: they change their mind
## for a sixtieth of a second and it hardly tells, where it threw them round and back.
const GETS_ROUND := 300.0
const SETTLES := 18.0
## Which way the body's turned, as it's seen; how fast it's turning; and which way they faced.
var _body_yaw := NAN
var _body_turn := 0.0
var _faced_yaw := 0.0

func _come_about(delta: float) -> void:
	if _pose == null or (rig != null and rig.is_ragdoll()):
		return
	if is_nan(_body_yaw) or own_eyes() or angling != null:
		_body_yaw = rotation.y
		_body_turn = 0.0
	else:
		var off := wrapf(_faced_yaw - _body_yaw, -PI, PI)
		var goes := wrapf(rotation.y - _faced_yaw, -PI, PI) / maxf(delta, 0.0001)
		_body_turn = move_toward(_body_turn, clampf(goes + off * SETTLES, -COMES_ABOUT, COMES_ABOUT), delta * GETS_ROUND)
		_body_yaw = wrapf(_body_yaw + _body_turn * delta, -PI, PI)
	_faced_yaw = rotation.y
	if _lag != Vector3.ZERO:
		_lag *= exp(-delta * STEPS)
		if _lag.length() < 0.002:
			_lag = Vector3.ZERO
			_pose.position = Vector3.ZERO
	_set_body()

func _set_body() -> void:
	if _pose != null and not is_nan(_body_yaw):
		_pose.rotation.y = wrapf(_body_yaw - rotation.y, -PI, PI)
		if _lag != Vector3.ZERO:
			_pose.position = global_basis.inverse() * _lag

# Up off the ground where they lay: they're facing just as they are.
func _faced() -> void:
	_body_yaw = rotation.y
	_body_turn = 0.0
	_faced_yaw = rotation.y
	if _pose != null:
		_pose.rotation.y = 0.0

## Where the body stands, turned as it's seen to be: what they hold goes by this.
func body_stands() -> Transform3D:
	var b := global_basis.orthonormalized()
	return Transform3D(b * Basis(Vector3.UP, _pose.rotation.y) if _pose != null else b, global_position + _lag)

func _update_facing(delta: float) -> void:
	var flat := Vector2(velocity.x, velocity.z)
	var want := facing
	if operating or _aim_face_t > 0.0:
		want = aim_yaw()
	elif flat.length() > 0.3:
		want = atan2(-flat.x, -flat.y)
	if own_eyes():
		facing = aim_yaw()
		rotation.y = facing
		return
	facing = lerp_angle(facing, want, 1.0 - exp(-delta * TURN_SPEED))
	rotation.y = facing

## How much of the way they're trying to go they're getting, 0 to 1 (eased).
var _gets_on := 1.0

## The way they're walking: no faster than they're getting on, so that nobody runs on the spot
## held at the edge of a ledge, and not counting the step a blow takes them, which the blow's
## own legs see to.
func _walking() -> Vector3:
	var going := velocity * _gets_on
	if rig == null or rig.striking() < 0.0 or _shoved == Vector3.ZERO:
		return going
	var v := going - _shoved
	return v if v.length() < going.length() else going

func _animate(delta: float, got := 1.0) -> void:
	_gets_on = lerpf(_gets_on, got, 1.0 - exp(-delta * 14.0))
	var going := _walking()
	var speed := Vector2(going.x, going.z).length()
	_move_amount = move_toward(_move_amount, clampf(speed / SPEED, 0.0, 1.4), delta * 6.0)
	_walk_phase += delta * speed * STRIDE
	_breath += delta
	var swing := sin(_walk_phase) * _move_amount
	var arm := -swing * ARM_SWING
	if _swing_t > 0.0:
		# Raise the hook arm and chop down through the swing.
		var k := 1.0 - _swing_t / SWING_TIME
		arm = lerpf(-1.9, 0.4, k)
	if _job_tool == "hammer":
		# Lift slowly, then bring the hammer down hard.
		var ph := fmod(_job_t, STRIKE_TIME) / STRIKE_TIME
		arm = lerpf(0.2, -1.6, ph / 0.65) if ph < 0.65 else lerpf(-1.6, 0.35, (ph - 0.65) / 0.35)
	elif _job_tool == "can":
		arm = -1.0
	if _job_tool == "can" and not _clips():
		_hook_pivot.rotation.z = lerpf(0.0, 1.1, smoothstep(0.0, 0.3, _job_t / maxf(_job_len, 0.01)))
	else:
		_hook_pivot.rotation.z = 0.0
	if _clips():
		_drive_clips(speed)
	elif rig != null:
		_pose_rig(swing, arm)
	else:
		_hook_pivot.rotation.x = -arm * 0.6
	if speed > 0.5 and is_on_floor():
		_step_t -= delta
		if _step_t <= 0.0:
			_step_t = STEP_EVERY * SPEED / maxf(speed, 1.0)
			Audio.sfx("step", global_position)
	else:
		_step_t = 0.0

func _clips() -> bool:
	return rig != null and rig.has_clips()

# The keeper's clips: walking, running and sprinting by speed; the tool work, the ladder
# and kneeling over a mate as held actions.
func _drive_clips(speed: float) -> void:
	_look_about()
	if _stagger_t > 0.0:
		rig.activity("")
		rig.locomote(0.0)
		return
	if _climb_t >= 0.0:
		_climb_clips(velocity)
		return
	if _job_tool == "hammer":
		rig.activity("hammer", rig.clip_length("hammer") / STRIKE_TIME * work_speed())
	elif _job_tool == "can":
		rig.activity("pour", rig.clip_length("pour") / POUR_TIME * work_speed())
	elif _reviving:
		rig.activity("revive")
	else:
		rig.activity("")
	if own_eyes() and rig.strafes():
		# (Their feet, if they look down: the way they're going, not always forward.)
		var v := Vector3(velocity.x, 0.0, velocity.z)
		var f := facing_dir()
		rig.move_dir = Vector2(v.dot(Vector3(-f.z, 0.0, f.x)), v.dot(f)).normalized() if v.length() > 0.5 else Vector2(0.0, 1.0)
	elif rig.strafes():
		rig.move_dir = Vector2(0.0, 1.0)
	rig.locomote(speed)

const LOOK_RANGE := 7.0

# The keeper's head turns to the nearest creature close by, or to where they aim.
func _look_about() -> void:
	var best: Node3D = null
	var best_d := LOOK_RANGE
	_near = INF
	for e in get_tree().get_nodes_in_group("enemies"):
		if e is Node3D and e.visible:
			var d := global_position.distance_to(e.global_position)
			_near = minf(_near, d)
			if d < best_d:
				best = e
				best_d = d
	if best != null:
		rig.look_at_point(best.global_position + Vector3(0.0, 1.0, 0.0), 1.0)
	elif operating or _aim_face_t > 0.0 or _climb_t >= 0.0 or _job_tool != "":
		rig.look_at_point(Vector3.INF, 0.0)
	else:
		rig.look_at_point(global_position + _aim * 5.0 + Vector3(0.0, 1.3, 0.0), 0.6)

# The walk cycle, the hook arm and breathing, on the keeper's bones. Model axes:
# -X swings a limb forward, +X bends a knee back, Y turns, Z leans sideways.
func _pose_rig(swing: float, arm: float) -> void:
	if rig.is_ragdoll():
		return
	rig.pose("thigh.L", Vector3(-swing * LEG_SWING, 0.0, 0.0))
	rig.pose("thigh.R", Vector3(swing * LEG_SWING, 0.0, 0.0))
	rig.pose("shin.L", Vector3(maxf(0.0, swing) * 1.1 * _move_amount + 0.04, 0.0, 0.0))
	rig.pose("shin.R", Vector3(maxf(0.0, -swing) * 1.1 * _move_amount + 0.04, 0.0, 0.0))
	rig.pose("foot.L", Vector3(-maxf(0.0, -swing) * 0.4, 0.0, 0.0))
	rig.pose("foot.R", Vector3(-maxf(0.0, swing) * 0.4, 0.0, 0.0))
	# The lantern arm stays a little forward so the light swings ahead.
	rig.pose("upper_arm.L", Vector3(swing * ARM_SWING * 0.5 - 0.25, 0.0, -0.08))
	rig.pose("forearm.L", Vector3(-0.35, 0.0, 0.0))
	var chopping := _swing_t > 0.0 or _job_tool != ""
	rig.pose("upper_arm.R", Vector3(arm, 0.0, 0.1 if chopping else 0.06))
	rig.pose("forearm.R", Vector3(-0.5 if chopping else -0.25, 0.0, 0.0))
	var twist := swing * 0.12 + (0.25 * (1.0 - _swing_t / SWING_TIME) if _swing_t > 0.0 else 0.0)
	rig.pose("spine", Vector3(0.04 * _move_amount, twist * 0.5, 0.0))
	rig.pose("chest", Vector3(sin(_breath * 2.0) * 0.02, twist * 0.5, 0.0))
	rig.shift("hips", Vector3(0.0, absf(sin(_walk_phase)) * 0.05 * _move_amount + sin(_breath * 2.0) * 0.006, 0.0))

func _update_aim() -> void:
	if remote:
		var inp := Net.input_for(idx)
		var a: Vector3 = inp.get("aim", _aim)
		if a.length() > 0.1:
			_aim = Vector3(a.x, 0.0, a.z).normalized()
		_lamp_point = inp.get("point", Vector3.INF) if operating or manning != null else Vector3.INF
		return
	if ai:
		# A helper looks where it walks unless its brain has turned it to a target.
		var v := Vector2(velocity.x, velocity.z)
		if v.length() > 0.3 and _aim_face_t <= 0.0:
			_aim = Vector3(v.x, 0.0, v.y).normalized()
		return
	if idx > 0 or Players.devices.size() > idx and Players.devices[idx] != Players.KEYBOARD_MOUSE:
		# Gamepad: right stick aims; otherwise aim where the keeper is walking.
		if InputMap.has_action(_act("aim_left")):
			var stick := Input.get_vector(_act("aim_left"), _act("aim_right"), _act("aim_up"), _act("aim_down"))
			if stick.length() > 0.35:
				_aim = Vector3(stick.x, 0.0, stick.y).normalized()
				_aim_face_t = maxf(_aim_face_t, 0.15)
				return
		var flat := Vector2(velocity.x, velocity.z)
		if flat.length() > 0.3:
			_aim = Vector3(flat.x, 0.0, flat.y).normalized()
		return
	_lamp_point = Vector3.INF
	if CameraDirector.looking and CameraDirector.person == self:
		# From the ground, where they look is where they aim.
		_aim = CameraDirector.eye.forward()
		return
	if InputSetup.pad_active:
		# Keeper one on a pad (playing alone, or on the LAN): the right stick aims.
		var pad := InputSetup.pad_stick()
		if pad.length() > 0.35:
			_aim = InputSetup.on_ground(pad).normalized()
			_aim_face_t = maxf(_aim_face_t, 0.15)
			return
		var walk := Vector2(velocity.x, velocity.z)
		if walk.length() > 0.3:
			_aim = Vector3(walk.x, 0.0, walk.y).normalized()
		return
	if camera == null:
		return
	var mp := get_viewport().get_mouse_position()
	var from := camera.project_ray_origin(mp)
	var dir := camera.project_ray_normal(mp)
	if absf(dir.y) < 0.0001:
		return
	if operating or manning != null:
		_lamp_point = _ground_hit(from, dir)
	var t := (global_position.y - from.y) / dir.y
	if t <= 0.0:
		return
	var d := from + dir * t - global_position
	d.y = 0.0
	if d.length() > 0.05:
		_aim = d.normalized()

## The point the beam should light: under the mouse when one is aiming, otherwise INF.
func lamp_target() -> Vector3:
	return _lamp_point

# March the cursor ray down to the island or the sea. From the crag top the beaches are
# far below the keeper, so a plane at the keeper's height would swing the beam well off.
static func _ground_hit(from: Vector3, dir: Vector3) -> Vector3:
	if dir.y >= 0.0:
		return Vector3.INF
	var t := maxf(0.0, (Terrain.CRAG_TOP + 1.0 - from.y) / dir.y)
	var t_end := (Terrain.SEA_LEVEL - from.y) / dir.y
	var prev := t
	while t <= t_end:
		var p := from + dir * t
		if p.y <= maxf(Terrain.height_at(p.x, p.z), Terrain.SEA_LEVEL):
			# Refine between the last point above ground and this one.
			for i in 6:
				var mid := (prev + t) * 0.5
				var q := from + dir * mid
				if q.y <= maxf(Terrain.height_at(q.x, q.z), Terrain.SEA_LEVEL):
					t = mid
				else:
					prev = mid
			return from + dir * t
		prev = t
		t += 0.5
	return from + dir * t_end

func _move(delta: float) -> void:
	var input: Vector2
	if remote:
		input = Vector2(Net.input_for(idx).get("move", Vector2.ZERO)).limit_length(1.0)
	elif ai:
		input = ai_move.limit_length(1.0)
	elif not Net.menu_up:
		input = Input.get_vector(_act("move_left"), _act("move_right"), _act("move_up"), _act("move_down"))
	# Up the screen is away from the camera, however it's turned (the computer's keepers
	# and LAN keepers come in already on the ground).
	var dir := Vector3(input.x, 0.0, input.y) if ai or remote else InputSetup.on_ground(input)
	var spd := SPEED
	if _sprint_cd > 0.0:
		_sprint_cd = maxf(0.0, _sprint_cd - delta)
	if _held("sprint") and dir != Vector3.ZERO and _sprint_cd <= 0.0:
		spd = SPRINT
		_sprint_t += delta
		# Ewan's sprint lasts longer and comes back sooner (Players.PERKS).
		if _sprint_t >= SPRINT_MAX * Players.perk(idx, "sprint_len"):
			_sprint_t = 0.0
			_sprint_cd = SPRINT_COOLDOWN * Players.perk(idx, "sprint_rest")
	else:
		_sprint_t = maxf(0.0, _sprint_t - delta)
	spd *= need_speed() * arsenal.move_mult() * Players.perk(idx, "walk")
	# (Straight on from whatever they were doing: out of a roll, or stood still.)
	var now := Engine.get_physics_frames()
	if _going_at != now - 1:
		_going = Vector2(velocity.x, velocity.z)
	_going_at = now
	_going = _going.move_toward(Vector2(dir.x, dir.z) * spd, GETS_GOING * delta)
	velocity.x = _going.x
	velocity.z = _going.y

## How soon they're up to a walk, and stood still again (m/s, a second): under a tenth of a
## second. (It was at full pace from one frame to the next, and stopped dead on another.)
const GETS_GOING := 55.0
var _going := Vector2.ZERO
var _going_at := -1

## A step this high (m) they just take. (Where the bank stands a hand's breadth over the end of
## the rope bridge it stopped them dead.)
const STEPS_UP := 0.30
## How quickly the body's seen to go up one: the share of what's left, a second.
const STEPS := 14.0
## Where the body's seen to be, from where the keeper is: a step behind.
var _lag := Vector3.ZERO

func _step_up(before: Vector3, wish: Vector3, delta: float) -> bool:
	var pace := wish.length()
	if pace < 0.5 or get_slide_collision_count() == 0:
		return false
	var way := wish / pace
	if (global_position - before).dot(way) > pace * delta * 0.3:
		return false
	var low := false
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		low = low or (c.get_normal().dot(way) < -0.2 and c.get_position().y < before.y + STEPS_UP)
	var at := global_transform
	if not low or test_move(at, Vector3.UP * STEPS_UP):
		return false
	at.origin.y += STEPS_UP
	var under := KinematicCollision3D.new()
	for far: float in [0.08, 0.16, 0.24]:
		if test_move(at, way * far):
			return false
		var there := at.translated(way * far)
		if not test_move(there, Vector3.DOWN * STEPS_UP, under) or under.get_normal().y < 0.75:
			continue
		there.origin += under.get_travel()
		if there.origin.y < global_position.y + 0.01:
			continue
		if Terrain.walkable(before.x, before.z) and not Terrain.walkable(there.origin.x, there.origin.z):
			return false
		_lag += global_position - there.origin
		global_position = there.origin
		velocity = wish
		return true
	return false

## How far the body's seen to be from where the keeper is.
func lag() -> Vector3:
	return _lag

# Now and then a keeper's foot comes to rest a hair into the ground, and the physics holds
# them there: told to walk, touching nothing but level ground, and not moving at all.
# Lifted clear of it, they walk on.
const PRISE := 0.02

func _prise_loose(before: Vector3, wish: Vector3) -> void:
	if wish.length() < 0.5 or global_position.distance_to(before) > 0.002 or get_slide_collision_count() == 0:
		return
	for i in get_slide_collision_count():
		if get_slide_collision(i).get_normal().y < 0.7:
			return
	global_position.y += PRISE
	velocity = wish
	move_and_slide()

# Keepers don't wade into the sea or step off a cliff or the ledge. If a move would,
# keep whichever half of it is safe so they slide along the edge instead of sticking.
func _clamp_to_island(before: Vector3) -> void:
	var p := global_position
	if Terrain.walkable(p.x, p.z) or not Terrain.walkable(before.x, before.z):
		return
	if Terrain.walkable(p.x, before.z):
		global_position.z = before.z
	elif Terrain.walkable(before.x, p.z):
		global_position.x = before.x
	else:
		global_position.x = before.x
		global_position.z = before.z

# Tab / a pad's d-pad change what's in hand (the mouse wheel too, unless it's zooming
# the free camera); 1 to 5 pick it outright.
func _switch_weapon() -> void:
	# The same keys choose what to say.
	if talking != null:
		return
	if idx == 0 and not remote and not ai and InputSetup.wheel_zooming():
		pass
	elif _just("weapon_next"):
		arsenal.cycle(1)
	elif _just("weapon_prev"):
		arsenal.cycle(-1)
	if (idx == 0 or remote) and not ai:
		for i in Arsenal.ORDER.size():
			var a := "weapon_%d" % (i + 1)
			if (remote and _just(a)) or (not remote and InputMap.has_action(a) and Input.is_action_just_pressed(a)):
				var w: String = Arsenal.ORDER[i]
				if not arsenal.available(w) and not remote and not arsenal.take_from_helper(w):
					Events.message.emit(arsenal.why_not(w))
				arsenal.select(w)

func _attack() -> void:
	if not has_hook:
		_attack_cd = 0.5
		_tell("Your boathook is lying by the tower: walk over it to take it back.")
		return
	var climber := _climber_in_reach()
	if climber != null:
		_throw_at(climber)
		return
	var blow: Dictionary = BLOWS[_blow]
	_attack_cd = float(blow["again"]) * (1.25 if warmth < LOW_NEED else 1.0)
	_blow_t = _attack_cd + FOLLOWS_ON
	_early = 0.0
	_swing_t = SWING_TIME
	# A person's keeper swings the way they face (the way they last walked), not at the
	# mouse; a helper still swings where its brain aims it.
	var swing_dir := _aim
	if ai:
		_aim_face_t = AIM_FACE_TIME
		facing = aim_yaw()
		rotation.y = facing
	else:
		swing_dir = facing_dir()
	_landing = blow
	_land_t = HIT_AFTER
	if _clips():
		var clip: String = blow["clip"] if rig.has_clip(blow["clip"]) else "swing"
		rig.shot(clip)
		_land_t = rig.hit_time(clip)
	_blow = (_blow + 1) % BLOWS.size()
	Audio.sfx("swing", global_position, 2.0 if float(blow["hurts"]) > 1.0 else 0.0)
	# A step into the blow.
	_push += Vector3(swing_dir.x, 0.0, swing_dir.z).normalized() * float(blow["step"])

## Which of the blows is next, and how long it stays so (s); one on its way, and how long till
## it lands; and a press of the key that came a little before its time.
var _blow := 0
var _blow_t := 0.0
var _landing := {}
var _land_t := 0.0
var _early := 0.0
# How much of the way they're going is a step into a blow, or a shove (m/s).
var _shoved := Vector3.ZERO

# The key, now or a moment ago.
func _wants_blow(delta: float) -> bool:
	_early = EARLY if _just("attack") else maxf(0.0, _early - delta)
	return _early > 0.0

func _follow_through(delta: float) -> void:
	_blow_t = maxf(0.0, _blow_t - delta)
	if _blow_t <= 0.0:
		_blow = 0
	if _landing.is_empty():
		return
	_land_t -= delta
	if _land_t > delta * 0.5:
		return
	var blow := _landing
	_landing = {}
	if riding == null and not downed and _stagger_t <= 0.0 and has_hook and not arsenal.in_hand() and not (rig != null and rig.is_ragdoll()):
		_hook_in(blow)

## The head of the hook getting there: everything in front of them within its reach.
func _hook_in(blow: Dictionary) -> void:
	var swing_dir := _aim if ai else facing_dir()
	# Callum's is the heavier hook (Players.PERKS).
	var dmg := roundi(ATTACK_DMG * float(blow["hurts"]) * Players.perk(idx, "hook_dmg"))
	hit_push = Players.perk(idx, "hook_push") * float(blow["shoves"])
	for e in get_tree().get_nodes_in_group("enemies"):
		if not (e is Node3D) or not e.has_method("take_damage"):
			continue
		var to: Vector3 = e.global_position - global_position
		if absf(to.y) > REACH_HEIGHT:
			continue
		to.y = 0.0
		var d := to.length()
		if d > float(blow["reach"]):
			continue
		var dir_to := swing_dir if d < 0.01 else to / d
		if rad_to_deg(swing_dir.angle_to(dir_to)) > float(blow["arc"]):
			continue
		e.take_damage(dmg, dir_to, self)
	hit_push = 1.0

# ---- the chest kick ----

var _kick_cd := 0.0
## How long after the key the leg is out and the boot lands; until it does, which way it
## goes, and whether it's a helper's.
const KICK_LAND := 0.09
var _boot_t := 0.0
var _boot_dir := Vector3.FORWARD
var _boot_ai := false

## A boot in the chest for the nearest creatures in front: they leave the ground as
## ragdolls and land where they land (off a ledge or a quay, in the sea, and gone).
func _kick() -> void:
	_kick_cd = KICK_CD
	var dir := _aim if ai else facing_dir()
	if _clips():
		rig.shot("kick" if rig.has_clip("kick") else "swing")
	Audio.sfx("swing", global_position, 1.0, 0.2)
	_push += Vector3(dir.x, 0.0, dir.z).normalized() * LUNGE
	_boot_t = KICK_LAND
	_boot_dir = dir
	_boot_ai = ai

# The boot landing, as the leg reaches its full stretch.
func _boot_in() -> void:
	var dir := _boot_dir
	var got: Array = []
	for e in get_tree().get_nodes_in_group("enemies"):
		if not (e is Enemy) or e.hp <= 0:
			continue
		var to: Vector3 = e.global_position - global_position
		if absf(to.y) > REACH_HEIGHT:
			continue
		to.y = 0.0
		var d := to.length()
		if d > KICK_RANGE or (d > 0.6 and rad_to_deg(dir.angle_to(to / d)) > KICK_ARC_DEG):
			continue
		got.append([d, e])
	got.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var n := 0
	for row: Array in got:
		if n >= KICK_MOST:
			break
		var e: Enemy = row[1]
		n += 1
		hit_kind = "kick"
		hit_push = 2.0
		e.booted = not _boot_ai
		e.take_damage(KICK_DMG, dir, self)
		hit_kind = "hook"
		hit_push = 1.0
		if not is_instance_valid(e) or e.hp <= 0 or e.rig == null or not e.can_ragdoll():
			continue
		e.rig.max_speed = 22.0
		e.knock_down((Vector3(dir.x, 0.0, dir.z).normalized() * KICK_THROW + Vector3(0.0, KICK_LIFT, 0.0)) / sqrt(maxf(e.mass, 0.8)), 1.8)
	if n > 0 and not _boot_ai:
		Achievements.count("kicks", n)
		Audio.sfx("thunk", global_position, 2.0, 0.15)
		Feel.shake(0.3)
		Feel.hitstop(0.05)

# ---- the boathook as a harpoon ----

## The nearest Smotherer on the tower, if the keeper is near enough the tower (on the
## crag top) to throw the boathook up at it.
func _climber_in_reach() -> Node3D:
	if lamp == null or lamp.lighthouse == null:
		return null
	var lh: Node3D = lamp.lighthouse
	if absf(lh.global_position.y - global_position.y) > REACH_HEIGHT or Geo.flat_dist(lh.global_position, global_position) > THROW_RANGE:
		return null
	var best: Node3D = null
	var best_d := INF
	for s in get_tree().get_nodes_in_group("smotherers"):
		if s.is_on_tower():
			var d := global_position.distance_to(s.global_position)
			if d < best_d:
				best = s
				best_d = d
	return best

# Wind up and hurl the boathook at it; it leaves the hand partway through the throw.
func _throw_at(target: Node3D) -> void:
	_attack_cd = THROW_CD
	var to := target.global_position - global_position
	to.y = 0.0
	if to.length() > 0.05:
		_aim = to.normalized()
		facing = aim_yaw()
		rotation.y = facing
	_aim_face_t = AIM_FACE_TIME * 2.0
	var release := 0.0
	if _clips() and rig.has_clip("throw"):
		rig.shot("throw")
		release = float(rig.clips["throw"].get("release", 0.3))
	var tw := create_tween()
	tw.tween_interval(release)
	tw.tween_callback(_let_fly.bind(target))

func _let_fly(target: Node3D) -> void:
	if not has_hook or downed or hp <= 0 or (rig != null and rig.is_ragdoll()):
		return
	has_hook = false
	_hook_holder.visible = false
	var h := Harpoon.new()
	h.keeper = self
	h.target = target if is_instance_valid(target) else null
	var from := rig.bone_position("hand.R") if rig != null else global_position + Vector3(0.0, 1.5, 0.0)
	get_parent().add_child(h)
	h.global_position = from
	Net.relay_shot("harpoon", [idx, from, h.target.get("net_id") if h.target != null else -1])
	Audio.sfx("swing", global_position, 2.0, 0.1)

## The thrown boathook is back in hand.
func take_back_hook() -> void:
	if has_hook:
		return
	has_hook = true
	arsenal.refresh()
	Audio.sfx("gather", global_position, -2.0, 0.1)

func _climber_on_tower() -> bool:
	for s in get_tree().get_nodes_in_group("smotherers"):
		if s.is_on_tower():
			return true
	return false

## Climb from where the keeper stands to `to` over `time` seconds (ladders).
func climb(to: Vector3, time: float) -> void:
	if operating:
		_toggle_operate()
	_climb_from = global_position
	_climb_to = to
	_climb_len = time
	_climb_t = 0.0
	velocity = Vector3.ZERO
	# Face the rungs both ways: the wall is toward the top end.
	var wall := (to - global_position) if to.y > global_position.y else (global_position - to)
	if Vector2(wall.x, wall.z).length() > 0.05:
		facing = atan2(-wall.x, -wall.z)
		rotation.y = facing
	Audio.sfx("creak", global_position, -4.0, 0.1)

func is_climbing() -> bool:
	return _climb_t >= 0.0

func _climbing(delta: float) -> void:
	_climb_t = minf(_climb_len, _climb_t + delta)
	# Up the rungs and then off onto the top; or over the edge and then down them.
	var off := minf(0.55, _climb_len * 0.6)
	var lap := off * 0.45
	var kv := 0.0
	var kh := 0.0
	if _climb_to.y > _climb_from.y:
		kv = _along(_climb_t, _climb_len - lap)
		kh = _along(_climb_t - (_climb_len - off), off)
	else:
		kh = _along(_climb_t, off)
		kv = _along(_climb_t - lap, _climb_len - lap)
	var was := global_position
	global_position = Vector3(lerpf(_climb_from.x, _climb_to.x, kh), lerpf(_climb_from.y, _climb_to.y, kv), lerpf(_climb_from.z, _climb_to.z, kh))
	# (What the clip goes by, and what the other machines are told.)
	velocity = (global_position - was) / maxf(delta, 0.0001)
	_animate(delta)
	if _climb_t >= _climb_len:
		_climb_t = -1.0
		velocity = Vector3.ZERO

# How far along (0 to 1) something is that takes `long` seconds, `t` seconds in: soon up to
# its pace, and slowing just at the end.
static func _along(t: float, long: float) -> float:
	var soft := minf(0.15, long * 0.5)
	t = clampf(t, 0.0, long)
	if t < soft:
		return 0.5 * t * t / soft / (long - soft)
	if t > long - soft:
		return 1.0 - 0.5 * (long - t) * (long - t) / soft / (long - soft)
	return (t - 0.5 * soft) / (long - soft)

## Past this many times the pace the climb was made at, they take the rungs two at a time:
## limbs that kept up with every one were a blur.
const RUNGS := 2.2

# Hand over hand, up or down it as they're going; getting on and off, they step.
func _climb_clips(v: Vector3) -> void:
	if absf(v.y) < 0.3:
		rig.activity("")
		rig.locomote(Vector2(v.x, v.z).length())
		return
	var natural := float(rig.clips.get("climb", {}).get("rise", 0.6)) / maxf(rig.clip_length("climb"), 0.1)
	var rate := absf(v.y) / natural
	if rate > RUNGS:
		rate = RUNGS + (rate - RUNGS) * 0.25
	rig.locomote(0.0)
	rig.activity("climb", rate * signf(v.y))

func _update_swing(delta: float) -> void:
	if _swing_t > 0.0:
		_swing_t = maxf(0.0, _swing_t - delta)
		var k := 1.0 - _swing_t / SWING_TIME
		# With clips the swing clip carries the hook round; the old sweep is for the stand-in.
		_hook_pivot.rotation.y = 0.0 if _clips() else lerpf(deg_to_rad(70.0), deg_to_rad(-70.0), k)
	else:
		_hook_pivot.rotation.y = 0.0

func _toggle_operate() -> void:
	if lamp == null:
		return
	if operating:
		_stop_operating()
		if _inside or _walking_in:
			_come_out()
		return
	if Geo.flat_dist(global_position, lamp.lighthouse.global_position) > OPERATE_RANGE:
		_tell("Get closer to the lighthouse to operate the lamp.")
		return
	if lamp.operator != null and lamp.operator != self and is_instance_valid(lamp.operator):
		# A helper stands aside for a person; another person keeps it.
		if not ai and lamp.operator is Player and (lamp.operator as Player).ai:
			var helper := lamp.operator as Player
			helper.give_way()
			Events.message.emit("%s hands you the lamp." % Players.NAMES[helper.idx % Players.NAMES.size()])
		else:
			if not ai:
				Events.message.emit("Someone is already on the lamp.")
			return
	operating = true
	lamp.set_operator(self)
	_go_in()
	if lamp.is_lit():
		Events.did.emit("lamp", self)
	if lamp.is_lit():
		_tell("On the lamp.  Mouse aims, [Q] beam, [R] leave")
	else:
		_tell("The lamp is lit at dusk.  [R] leave")

## Take a tower's searchlight: the keeper stands at it and aims it.
func man(light: Searchlight) -> void:
	if manning != null:
		leave_light()
	if operating:
		_toggle_operate()
	manning = light
	light.set_operator(self)
	velocity = Vector3.ZERO
	_tell("On the searchlight.  Aim it, [Q] beam, [E] or [R] leave")

## A helper stands aside for a person who wants what it is working: off the lamp (and
## out of the door) or off a searchlight.
func give_way() -> void:
	if manning != null:
		leave_light()
	if operating:
		_stop_operating()
		if _inside or _walking_in:
			_come_out()

## The keeper with this slot, if they are in the game.
func keeper_at(slot: int) -> Player:
	for k in get_tree().get_nodes_in_group("player"):
		if k is Player and (k as Player).idx == slot:
			return k
	return null

func leave_light() -> void:
	if manning != null and is_instance_valid(manning) and manning.operator == self:
		manning.set_operator(null)
	manning = null

# Working a searchlight: standing still, facing the aim; Q narrows the beam, E or R lets go.
func _on_light() -> void:
	if not is_instance_valid(manning) or downed:
		leave_light()
		return
	velocity = Vector3(0.0, 0.0 if is_on_floor() else FALL_SPEED, 0.0)
	_aim_face_t = 0.2
	if _just("beam_mode"):
		manning.toggle_mode()
	var leaving := _just("interact")
	move_and_slide()
	_update_facing(get_physics_process_delta_time())
	_animate(get_physics_process_delta_time())
	if leaving:
		leave_light()

func _stop_operating() -> void:
	operating = false
	if lamp and lamp.operator == self:
		lamp.set_operator(null)

## True while the keeper is up in the lamp room: hidden, untouchable.
func is_inside() -> bool:
	return _inside

func _door_point(r: float) -> Vector3:
	var lh := lamp.lighthouse
	# The door faces +Z, toward the camera.
	return Vector3(lh.global_position.x, global_position.y, lh.global_position.z + r)

func _kill_walk() -> void:
	if _walk_tween and _walk_tween.is_valid():
		_walk_tween.kill()

func _walk_along(k: float, a: Vector3, b: Vector3) -> void:
	global_position = a.lerp(b, k)
	var d := b - a
	d.y = 0.0
	velocity = d.normalized() * DOOR_WALK_SPEED if d.length() > 0.01 else Vector3.ZERO
	if d.length() > 0.01:
		facing = atan2(-d.x, -d.z)
		rotation.y = facing
		# (This is after everything else this frame: their body's still to be held back.)
		_set_body()

# Up to the door, then through it.
func _go_in() -> void:
	_kill_walk()
	_scripted = true
	_walking_in = true
	collision_layer = 0
	collision_mask = 0
	var step := _door_point(DOOR_STEP)
	var inside := _door_point(DOOR_IN)
	_walk_tween = create_tween()
	var d := Geo.flat_dist(global_position, step)
	if d > 0.05:
		_walk_tween.tween_method(_walk_along.bind(global_position, step), 0.0, 1.0, d / DOOR_WALK_SPEED)
	_walk_tween.tween_method(_walk_along.bind(step, inside), 0.0, 1.0, (DOOR_STEP - DOOR_IN) / DOOR_WALK_SPEED)
	_walk_tween.tween_callback(_set_inside.bind(true))

func _set_inside(v: bool) -> void:
	_inside = v
	_walking_in = false
	visible = not v
	velocity = Vector3.ZERO
	if v:
		_scripted = false
		Audio.sfx("creak", global_position, -6.0, 0.1)

# Out of the door and a few steps clear of it (or, if still on the way in, turn round).
func _come_out() -> void:
	_kill_walk()
	var from := _door_point(DOOR_IN) if _inside else global_position
	if _inside:
		Audio.sfx("creak", from, -6.0, 0.1)
	_set_inside(false)
	_scripted = true
	var out := _door_point(DOOR_OUT)
	global_position = from
	_walk_tween = create_tween()
	_walk_tween.tween_method(_walk_along.bind(from, out), 0.0, 1.0, maxf(0.1, Geo.flat_dist(from, out) / DOOR_WALK_SPEED))
	_walk_tween.tween_callback(_out_of_door)

func _out_of_door() -> void:
	_scripted = false
	velocity = Vector3.ZERO
	collision_layer = 2
	collision_mask = 1 | 4 | 8

# ---- tools: hammer for repairs, oil can for the lamp ----

func _start_job(tool: String, target: Node, action: String = "interact") -> void:
	_scripted = true
	_job_action = action
	_job_tool = tool
	_job_target = target
	_job_t = 0.0
	_job_strikes = 0
	_job_len = STRIKE_TIME * STRIKES if tool == "hammer" else POUR_TIME
	velocity = Vector3.ZERO
	_hammer.visible = tool == "hammer"
	_can.visible = tool == "can"
	arsenal.cease()
	arsenal.refresh()
	var d: Vector3 = (target as Node3D).global_position - global_position
	if Vector2(d.x, d.z).length() > 0.05:
		facing = atan2(-d.x, -d.z)
		rotation.y = facing
	if tool == "can":
		Audio.sfx("refuel", global_position, -2.0)

## How fast this keeper's hammer jobs and pours go (Mairi's are quicker: Players.PERKS).
func work_speed() -> float:
	return Players.perk(idx, "work")

## With one of the seven beside them to hold the other end, hammering goes this much faster.
const HAND := 1.5

func _work(delta: float) -> void:
	var hand := Villager.helping(self) if _job_tool == "hammer" else null
	if hand != null:
		hand.help_word()
	_job_t += delta * work_speed() * (HAND if hand != null else 1.0)
	if _job_target == null or not is_instance_valid(_job_target):
		_end_job(false)
		return
	if _job_tool == "hammer":
		# Each blow lands at the bottom of the swing.
		var landed := int((_job_t + STRIKE_TIME * 0.35) / STRIKE_TIME)
		if landed > _job_strikes and _job_strikes < STRIKES:
			_job_strikes = landed
			var fwd := Vector3(-sin(facing), 0.0, -cos(facing))
			var at := global_position + fwd * 0.9 + Vector3(0.0, 0.5, 0.0)
			Audio.sfx("hammer", at, -1.0, 0.12)
			FX.splinters(get_parent(), at)
	if _job_t >= _job_len:
		_end_job(true)

func _end_job(done: bool) -> void:
	var target := _job_target
	_job_tool = ""
	_job_target = null
	_hammer.visible = false
	_can.visible = false
	arsenal.refresh()
	_hook_pivot.rotation.z = 0.0
	_scripted = false
	# The work is done: now the stock is spent and the repair or the oil goes in.
	if done and target != null and is_instance_valid(target):
		target.call(_job_action, self)

# ---- flare gun and dirty fuel ----

func flares() -> int:
	return int(Run.flares[idx]) if idx < Run.flares.size() else 0

## Where a flare would land: under the mouse, or ahead along the aim on a pad.
func flare_point() -> Vector3:
	var to := Vector3.INF
	if remote:
		to = Net.input_for(idx).get("point", Vector3.INF)
	elif ai:
		to = ai_point
	elif camera != null and idx == 0 and not InputSetup.pad_active and (Players.devices.size() <= idx or Players.devices[idx] == Players.KEYBOARD_MOUSE):
		var ray := CameraDirector.sight(camera)
		to = _ground_hit(ray[0], ray[1])
	if to == Vector3.INF:
		to = global_position + _aim * FLARE_PAD_DIST
	var d := to - global_position
	d.y = 0.0
	if d.length() > FLARE_RANGE:
		to = global_position + d.normalized() * FLARE_RANGE
	to.y = maxf(Terrain.height_at(to.x, to.z), Terrain.SEA_LEVEL)
	return to

func _fire_flare() -> void:
	var free := Difficulty.free_ammo()
	if flares() <= 0 and not free:
		_tell("No flares left: load them at the cottage (1 scrap each).")
		return
	var to := flare_point()
	if not free:
		Run.flares[idx] = flares() - 1
	var d := to - global_position
	if Vector2(d.x, d.z).length() > 0.05:
		_aim = Vector3(d.x, 0.0, d.z).normalized()
		facing = aim_yaw()
		rotation.y = facing
	_aim_face_t = AIM_FACE_TIME
	if _clips():
		rig.shot("flare")
	var f := Flare.new()
	f.from = global_position + Vector3(0.0, 1.4, 0.0) + _aim * 0.4
	f.to = to
	get_parent().add_child(f)

func _pour_dirty() -> void:
	# [F] is also the second use of whatever is to hand that has one (the kirk's bell).
	var near := _find_interactable()
	if near != null and near.has_method("alt_use"):
		near.alt_use(self)
		return
	if lamp == null or lamp.lighthouse == null:
		return
	var lh: Structure = lamp.lighthouse
	if absf(lh.global_position.y - global_position.y) > REACH_HEIGHT or lh.surface_distance(global_position) > INTERACT_RANGE:
		return
	if Stock.get_amount("dirty_fuel") <= 0:
		_tell("No dirty fuel: mix oil and driftwood at the cottage.")
		return
	Telemetry.record("dirty_fuel", {"night": Run.night, "phase": Cycle.phase_name()})
	_start_job("can", lh, "use_dirty")

func is_busy() -> bool:
	return _scripted or riding != null

# ---- knocked about ----

## Knocked flat for t seconds: can't move or act.
func knock_prone(t: float) -> void:
	leave_light()
	if _inside or downed or hp <= 0:
		return
	if rig != null:
		knock(Vector3(randf_range(-1.0, 1.0), 0.6, randf_range(-1.0, 1.0)).normalized() * 3.0 * RAG_MASS, t)
		return
	if _job_tool != "":
		_end_job(false)
	_prone_t = t * Players.perk(idx, "getup")
	_kill_walk()
	_scripted = false
	var tw := create_tween()
	tw.tween_property(_pose, "rotation:x", deg_to_rad(-80.0), 0.2)
	tw.parallel().tween_property(_pose, "position:y", 0.25, 0.2)

func _lying(delta: float) -> void:
	_prone_t -= delta
	velocity = Vector3(_push.x, 0.0 if is_on_floor() else FALL_SPEED, _push.z)
	_push = _push.move_toward(Vector3.ZERO, PUSH_DECAY * delta)
	var before := global_position
	move_and_slide()
	_clamp_to_island(before)
	if _prone_t <= 0.0:
		_prone_t = 0.0
		var tw := create_tween()
		tw.tween_property(_pose, "rotation:x", 0.0, 0.3)
		tw.parallel().tween_property(_pose, "position:y", 0.0, 0.3)

func is_prone() -> bool:
	return _prone_t > 0.0 or (rig != null and rig.is_ragdoll())

## A shove along v (m/s), fading quickly: the Crab's slam. With a rig, it bowls the
## keeper over instead.
func shove(v: Vector3) -> void:
	if _inside:
		return
	if rig != null:
		knock(Vector3(v.x, absf(v.length()) * 0.3, v.z) * RAG_MASS * 0.35, 1.0)
		return
	_push = Vector3(v.x, 0.0, v.z)

## A kick back that leaves the keeper on their feet (the shotgun's recoil). A shove
## knocks them down; this only pushes them a step.
func recoil(v: Vector3) -> void:
	if _inside:
		return
	_push += Vector3(v.x, 0.0, v.z)

## Knocked off their feet: a ragdoll for `time` seconds, then they get back up.
func knock(impulse: Vector3, time: float) -> void:
	leave_light()
	_drop_rod()
	if _inside or rig == null or hp <= 0:
		return
	if _job_tool != "":
		_end_job(false)
	_kill_walk()
	_scripted = false
	_swing_t = 0.0
	if _climb_t >= 0.0:
		return
	_end_vault()
	_stagger_t = 0.0
	# The blow shows first, then the body goes.
	var react := 0.0
	if _clips() and not rig.is_ragdoll():
		_play_stagger(impulse)
		react = REACT_TIME
	# Ewan is up sooner (Players.PERKS).
	_rag_t = maxf(_rag_t, time * Players.perk(idx, "getup") + react)
	rig.ragdoll(impulse, "chest", react)

func _play_stagger(push: Vector3) -> void:
	var fwd := Vector3(-sin(facing), 0.0, -cos(facing))
	var flat := Vector3(push.x, 0.0, push.z)
	rig.shot("stagger_fwd" if flat.length() > 0.01 and fwd.dot(flat.normalized()) > 0.3 else "stagger_back")

## Rocked by a blow but still standing: reels away from it a step, then has control back.
func stagger_from(away: Vector3) -> void:
	leave_light()
	_drop_rod()
	if not _clips() or _inside or rig.is_ragdoll() or _climb_t >= 0.0 or _vault_k >= 0.0:
		return
	if _job_tool != "":
		_end_job(false)
	_kill_walk()
	_scripted = false
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else -aim_dir()
	_play_stagger(away)
	var info: Dictionary = rig.clips.get("stagger_back", {})
	_stagger_len = float(info.get("slide", 0.45))
	_stagger_travel = float(info.get("travel", 0.5))
	_stagger_t = _stagger_len
	_stagger_dir = away

func is_staggering() -> bool:
	return _stagger_t > 0.0

# The slide that goes with the stagger clip: fast at first, easing out (the clip's feet
# are keyed against exactly this, so they stay planted).
func _staggering(delta: float) -> void:
	var u := clampf(1.0 - _stagger_t / maxf(_stagger_len, 0.01), 0.0, 1.0)
	var spd := _stagger_travel * 2.0 * (1.0 - u) / maxf(_stagger_len, 0.01)
	velocity = _stagger_dir * spd
	velocity.y = 0.0 if is_on_floor() else FALL_SPEED
	var before := global_position
	move_and_slide()
	_clamp_to_island(before)
	_stagger_t = maxf(0.0, _stagger_t - delta)
	_animate(delta)

func _ragdolled(delta: float) -> void:
	if rig.is_getting_up():
		# (Where the clip has them get up. Taken back to where they'd lain, they slid half a
		# metre along the ground on their way up.)
		velocity = Vector3.ZERO
		return
	_follow_ragdoll()
	if _in_the_sea(delta):
		return
	_rag_t -= delta
	if _rag_t <= 0.0 and not _in_the_air():
		_stand_up()

# Still on the way down (off a cliff): nobody gets up before they've landed.
func _in_the_air() -> bool:
	var g := rig.ragdoll_ground()
	return _rag_t > -2.0 and (g == Vector3.INF or rig.ragdoll_centre().y - g.y > 0.9)

## Knocked off the edge and into the sea, it has them for so long (s); then a wave throws them
## back on the last ground they lay on, and they lie there so long before they get up like
## anybody else. (They'd been stood up on it the moment they went under.)
const UNDER := 0.8
const GETS_BREATH := 0.8
var _under := 0.0

# Whether the sea has them.
func _in_the_sea(delta: float) -> bool:
	if not rig.is_limp():
		return false
	var c := rig.ragdoll_centre()
	var g := rig.ragdoll_ground()
	if c.y > Terrain.SEA_LEVEL - 0.3 and (c.y > Terrain.SEA_LEVEL + 0.15 or (g != Vector3.INF and g.y > Terrain.SEA_LEVEL)):
		_under = 0.0
		return false
	if _under <= 0.0:
		if g == Vector3.INF or g.y < Terrain.SEA_LEVEL - 0.6:
			FX.plunge(get_parent(), Vector3(c.x, Terrain.SEA_LEVEL, c.z))
		else:
			FX.splash(get_parent(), Vector3(c.x, Terrain.SEA_LEVEL, c.z), 1.3)
		Audio.sfx("splash", c, 0.0, 0.15)
	_under += delta
	if _under < UNDER:
		return true
	_under = 0.0
	var way := Vector3(_last_safe.x - c.x, 0.0, _last_safe.z - c.z).normalized()
	rig.wash_up(_last_safe + Vector3(0.0, 0.45, 0.0), way * 1.5 + Vector3(0.0, 0.6, 0.0))
	FX.splash(get_parent(), _last_safe, 1.4)
	Audio.sfx("splash", _last_safe, -3.0, 0.15)
	_rag_t = maxf(_rag_t, GETS_BREATH)
	return true

# The keeper's body goes where the ragdoll lies, so enemies and the camera follow it.
func _follow_ragdoll() -> void:
	velocity = Vector3.ZERO
	var g := rig.ragdoll_ground()
	if g != Vector3.INF and Terrain.walkable(g.x, g.z) and g.y > Terrain.SEA_LEVEL:
		global_position = g
		_last_safe = global_position

func _stand_up() -> void:
	# Blend up from where it lies; if it's lying somewhere it can't stand (down among the
	# rocks), it's back on its feet on the last safe ground.
	var far := Geo.flat_dist(rig.ragdoll_centre(), global_position) > 1.2
	var plan := {} if far else rig.getup_plan()
	if not plan.is_empty():
		# Off its back or its front with a get-up clip, standing where the clip ends.
		var d: Vector3 = plan["facing"]
		facing = atan2(-d.x, -d.z)
		rotation.y = facing
		var root: Vector3 = plan["root"]
		if Terrain.walkable(root.x, root.z):
			global_position = rig.stood_on(_room_at(root))
		_faced()
		rig.get_up(CharacterRig.GET_UP_TIME, plan["clip"])
		return
	var f := rig.ragdoll_facing()
	facing = atan2(-f.x, -f.z)
	rotation.y = facing
	_faced()
	# (From somewhere nobody can stand: over to where they can, and not there in a frame.)
	rig.get_up(CharacterRig.GET_UP_TIME)

# As near to `at` as they can stand, from where they lie: the clip's place for them may be
# the other side of a wall, or have something standing in it.
func _room_at(at: Vector3) -> Vector3:
	var way := Vector3(at.x - global_position.x, 0.0, at.z - global_position.z)
	var hit := KinematicCollision3D.new()
	if test_move(Transform3D(global_basis, global_position + Vector3(0.0, 0.15, 0.0)), way, hit):
		way = hit.get_travel()
	return global_position + Vector3(way.x, 0.0, way.z)

func _on_got_up() -> void:
	_rag_t = 0.0

func _find_interactable() -> Node:
	var best: Node = null
	var best_d := INTERACT_RANGE
	for n in get_tree().get_nodes_in_group("interactable"):
		if not (n is Node3D) or not n.has_method("interact_prompt"):
			continue
		if absf(n.global_position.y - global_position.y) > REACH_HEIGHT:
			continue
		var d := 0.0
		if n is Structure or n.has_method("surface_distance"):
			d = n.surface_distance(global_position)
		else:
			d = Geo.flat_dist(global_position, n.global_position)
		# Up a tower, the light comes before the hatch beside it; at the boat's plank,
		# going aboard comes before anything on the beach.
		if n is Searchlight:
			d -= 0.8
		elif n is ReliefBoat:
			d -= 1.5
		elif n is Villager:
			# Work to hand comes before a word with whoever's standing by it.
			d += 0.5
		if d > best_d:
			continue
		if _prompt_of(n) == "":
			continue
		best = n
		best_d = d
	return best

func interact_prompt() -> String:
	if puppet:
		return net_prompt
	if riding != null or angling != null:
		return ""
	var mate := _downed_mate()
	if mate != null:
		return _keys("[E] Hold to revive %s  (%d%%)" % [mate.keeper_name(), roundi(mate.revive_progress * 100.0)])
	if talking != null:
		return ""
	if operating:
		if _climber_on_tower():
			return _keys("Something's on the tower!  [R] Leave the lamp and harpoon it down")
		return _keys("[R] Leave the lamp   [Q] Switch beam")
	if has_hook and _climber_in_reach() != null:
		return _keys("[LMB] Throw the boathook up at it!")
	if _job_tool == "hammer":
		return "Hammering..."
	if _job_tool == "can":
		return "Pouring oil..."
	if _target != null and is_instance_valid(_target):
		return _keys(_prompt_of(_target))
	if not has_hook:
		return "Your boathook lies by the tower: walk over it to take it back"
	return ""

# What a thing offers this keeper: some (the boat's landings) depend on who's asking.
func _prompt_of(n: Node) -> String:
	return n.prompt_for(self) if n.has_method("prompt_for") else n.interact_prompt()

# Rewrite keyboard hints for keepers on a gamepad or the arrow keys.
func _keys(text: String) -> String:
	var d := Players.devices[idx] if idx < Players.devices.size() else Players.KEYBOARD_MOUSE
	if d == Players.KEYBOARD_MOUSE:
		return text
	if d == Players.KEYBOARD_ARROWS:
		return text.replace("[E]", "[Shift]").replace("[R]", "[/]").replace("[Q]", "[.]").replace("[LMB]", "[Ctrl]").replace("[F]", "[']").replace("[RMB]", "[;]")
	return text.replace("[E]", "(A)").replace("[R]", "(Y)").replace("[Q]", "(B)").replace("[LMB]", "(X)").replace("[F]", "(LB)").replace("[RMB]", "(LT)")

func _downed_mate() -> Node:
	for p in get_tree().get_nodes_in_group("player"):
		if p != self and p.downed and Geo.flat_dist(global_position, p.global_position) <= REVIVE_RANGE:
			return p
	return null

func _update_tag() -> void:
	if _tag == null or not _tag.visible:
		return
	var text := keeper_name() if ai else "P%d %s" % [idx + 1, keeper_name()]
	if net_name != "" and not ai:
		text = "%s (%s)" % [keeper_name(), net_name]
	if downed:
		text += "\nDOWN  %d%%" % roundi(revive_progress * 100.0)
	elif idx > 0 and not ai and not Net.online():
		var prompt := interact_prompt()
		if prompt != "":
			text += "\n" + prompt
	_tag.text = text

func go_down() -> void:
	leave_light()
	_drop_rod()
	_end_vault()
	# (Off the ladder, too: once they'd been got up they were back on it.)
	_climb_t = -1.0
	downed = true
	revive_progress = 0.0
	_stop_operating()
	collision_layer = 0
	if rig != null:
		_rag_t = 0.0
		rig.ragdoll((-aim_dir() * 1.3 + Vector3(0.0, 0.6, 0.0)) * RAG_MASS, "chest")
	else:
		var tw := create_tween()
		tw.tween_property(_pose, "rotation:x", deg_to_rad(-80.0), 0.35)
		tw.parallel().tween_property(_pose, "position:y", 0.25, 0.35)
	Events.message.emit("%s is down!  Hold interact beside them to revive." % keeper_name())

func revive(fraction: float) -> void:
	if not downed:
		return
	downed = false
	revive_progress = 0.0
	hp = maxi(1, roundi(max_hp * fraction))
	collision_layer = 2
	if rig != null and rig.is_ragdoll():
		_stand_up()
	else:
		var tw := create_tween()
		tw.tween_property(_pose, "rotation:x", 0.0, 0.4)
		tw.parallel().tween_property(_pose, "position:y", 0.0, 0.4)
	Audio.sfx("gather", global_position, 0.0, 0.0)
	Events.message.emit("%s is back on their feet." % keeper_name())

func take_damage(amount: int, from: Vector3 = Vector3.INF) -> void:
	if puppet or hp <= 0 or downed or not Run.active or _inside or riding != null:
		return
	amount = maxi(1, roundi(float(amount) * Difficulty.keeper_damage()))
	if talking != null and is_instance_valid(talking):
		talking.shut()
	_drop_rod()
	hp = maxi(0, hp - amount)
	var away := global_position - from if from != Vector3.INF else -aim_dir()
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else Vector3.BACK
	if amount >= FLOOR_FROM and hp > 0 and rig != null:
		knock((away + Vector3(0.0, 0.35, 0.0)) * float(amount) * HIT_IMPULSE, HIT_DOWN_TIME + float(amount) / 60.0)
	elif amount >= FLINCH_BELOW and hp > 0 and _clips():
		stagger_from(away)
	elif _clips() and not rig.is_ragdoll():
		rig.shot("hit")
	Audio.sfx("hurt", global_position)
	if not ai and not remote:
		Feel.shake(clampf(0.18 + float(amount) / 60.0, 0.18, 0.6))
	FX.damage_number(get_parent(), global_position + Vector3(0.0, 2.1, 0.0), amount, Color(1.0, 0.45, 0.4))
	_flash_hurt()
	FX.spray(get_parent(), global_position + Vector3(0.0, 1.1, 0.0), Vector3.UP, Color(0.75, 0.8, 0.82))
	if hp == 0:
		_stop_operating()
		if Players.count() <= 1:
			if rig != null:
				rig.ragdoll((-aim_dir() * 1.0 + Vector3(0.0, 0.5, 0.0)) * RAG_MASS, "chest")
			Run.end_run("The keeper has fallen.")
			return
		go_down()
		if Players.all_down():
			Run.end_run("Every keeper is down.")

## Aboard the relief boat: out of the game, stowed with her.
# ---- the rowing boat ----

## Climb into the rowing boat at a seat (RowingBoat seats its crew).
func ride(boat: Node3D, seat: int) -> void:
	leave_light()
	_stop_operating()
	arsenal.cease()
	riding = boat
	ride_seat = seat
	_ride_t = 0.0
	_ride_out = false
	_ride_from = global_position
	_ride_mask = Vector2i(collision_layer, collision_mask)
	collision_layer = 0
	collision_mask = 0
	velocity = Vector3.ZERO
	arsenal.refresh()

## Climb out onto the shore at `to`.
func dismount(to: Vector3) -> void:
	if riding == null:
		return
	_ride_out = true
	_ride_t = 0.0
	_ride_from = global_position
	_ride_to = to

func _ride_step(delta: float) -> void:
	_ride_t += delta
	var k := smoothstep(0.0, 1.0, _ride_t / RowingBoat.STEP_TIME)
	var arc := Vector3(0.0, sin(k * PI) * 0.3, 0.0)
	velocity = Vector3.ZERO
	if _ride_out:
		global_position = _ride_from.lerp(_ride_to, k) + arc
		_seated_pose(1.0 - k, -1.0)
		if k >= 1.0:
			riding = null
			_ride_out = false
			_clear_seated()
			arsenal.refresh()
			collision_layer = _ride_mask.x
			collision_mask = _ride_mask.y
			global_position = _ride_to + Vector3(0.0, 0.05, 0.0)
		return
	if not is_instance_valid(riding):
		riding = null
		_clear_seated()
		collision_layer = _ride_mask.x
		collision_mask = _ride_mask.y
		return
	var x: Transform3D = riding.seat_xform(ride_seat)
	global_position = _ride_from.lerp(x.origin, k) + arc
	facing = x.basis.get_euler().y
	rotation.y = facing
	_seated_pose(k, riding.pull() if ride_seat == 0 else -1.0)

const _SEAT_BONES := ["thigh.L", "thigh.R", "shin.L", "shin.R", "spine", "chest", "upper_arm.L", "upper_arm.R", "forearm.L", "forearm.R"]

## Sitting on a thwart, `w` of the way down; at the oars when `pull` is 0 (reached out
## at the catch) to 1 (pulled in at the finish), hands on the knees when it's negative.
func _seated_pose(w: float, pull: float) -> void:
	if not _clips():
		return
	rig.locomote(0.0)
	rig.activity("")
	_ride_layers = true
	rig.layer("thigh.L", Vector3(-1.45 * w, 0.0, -0.12 * w))
	rig.layer("thigh.R", Vector3(-1.45 * w, 0.0, 0.12 * w))
	rig.layer("shin.L", Vector3(1.35 * w, 0.0, 0.0))
	rig.layer("shin.R", Vector3(1.35 * w, 0.0, 0.0))
	if pull < 0.0:
		rig.reach_free()
		rig.layer("spine", Vector3(0.12 * w, 0.0, 0.0))
		rig.layer("chest", Vector3.ZERO)
		rig.layer("upper_arm.L", Vector3(-0.55 * w, 0.0, -0.1 * w))
		rig.layer("upper_arm.R", Vector3(-0.55 * w, 0.0, 0.1 * w))
		rig.layer("forearm.L", Vector3(-0.7 * w, 0.0, 0.0))
		rig.layer("forearm.R", Vector3(-0.7 * w, 0.0, 0.0))
		return
	var reach := 1.0 - pull
	# Lean in to the catch with straight arms, sit back and draw the elbows past the
	# ribs at the finish.
	rig.layer("spine", Vector3((0.4 * reach - 0.22 * pull) * w, 0.0, 0.0))
	rig.layer("chest", Vector3((0.15 * reach - 0.1 * pull) * w, 0.0, 0.0))
	var boat := riding if riding != null and is_instance_valid(riding) else get_tree().get_first_node_in_group("rowing_boat")
	if boat != null and boat.has_method("grips"):
		# Hands on the oars' handles: each arm reaches for the one on its side.
		var grips: Array[Vector3] = boat.grips()
		var right := global_basis.x
		var a := grips[0]
		var b := grips[1]
		if (a - global_position).dot(right) < (b - global_position).dot(right):
			rig.reach("L", a, -right * 0.7 + Vector3.DOWN, w)
			rig.reach("R", b, right * 0.7 + Vector3.DOWN, w)
		else:
			rig.reach("L", b, -right * 0.7 + Vector3.DOWN, w)
			rig.reach("R", a, right * 0.7 + Vector3.DOWN, w)
	else:
		rig.layer("upper_arm.L", Vector3(-(0.35 + 0.95 * reach) * w, 0.0, -0.25 * w))
		rig.layer("upper_arm.R", Vector3(-(0.35 + 0.95 * reach) * w, 0.0, 0.25 * w))
		rig.layer("forearm.L", Vector3(-(1.5 - 1.25 * reach) * w, 0.0, 0.0))
		rig.layer("forearm.R", Vector3(-(1.5 - 1.25 * reach) * w, 0.0, 0.0))

func _clear_seated() -> void:
	_ride_layers = false
	if not _clips():
		return
	rig.reach_free()
	for b in _SEAT_BONES:
		rig.layer(b, Vector3.ZERO)

func board(boat: Node3D) -> void:
	if boarded:
		return
	boarded = true
	leave_light()
	_drop_rod()
	_stop_operating()
	arsenal.cease()
	if downed:
		revive(DAWN_HP)
	visible = false
	collision_layer = 0
	collision_mask = 0
	global_position = boat.global_position + Vector3(0.0, 1.2, 0.0)
	set_physics_process(false)

# ---- LAN ----

## The host's word on this keeper, for the clients (see net_apply).
func net_snap() -> Array:
	var flags := 0
	if downed:
		flags |= 1
	if _inside:
		flags |= 2
	if rig != null and rig.is_ragdoll():
		flags |= 4
	if operating:
		flags |= 8
	if _climb_t >= 0.0:
		flags |= 16
	if _reviving:
		flags |= 32
	if visible:
		flags |= 64
	if has_hook:
		flags |= 128
	if riding != null and not _ride_out:
		flags |= 256 | ((ride_seat + 1) << 10)
	var light := -1
	var camp := get_tree().get_first_node_in_group("camp_root")
	if manning != null and camp != null:
		light = camp.searchlights.find(manning)
	return [global_position, facing, _walking(), hp, max_hp, hunger, warmth, flags, revive_progress,
		_job_tool, _swing_t, arsenal.weapon, arsenal._flaming, arsenal.draw,
		interact_prompt() if remote else "", rig.shot_seq if rig != null else 0, rig.last_shot if rig != null else "",
		light, _aim]

## A client: take the host's word on this keeper.
func net_apply(a: Array) -> void:
	_net = a
	hp = int(a[3])
	max_hp = int(a[4])
	hunger = float(a[5])
	warmth = float(a[6])
	var flags := int(a[7])
	var was_down := downed
	downed = flags & 1 != 0
	revive_progress = float(a[8])
	_inside = flags & 2 != 0
	visible = flags & 64 != 0
	operating = flags & 8 != 0
	_reviving = flags & 32 != 0
	var tool := String(a[9])
	var hook := flags & 128 != 0
	var weapon := String(a[11])
	if tool != _job_tool or hook != has_hook or weapon != arsenal.weapon:
		_job_tool = tool
		has_hook = hook
		arsenal.weapon = weapon
		_hammer.visible = tool == "hammer"
		_can.visible = tool == "can"
		arsenal.refresh()
	_swing_t = float(a[10])
	arsenal.show_flame(bool(a[12]))
	arsenal.draw = float(a[13])
	net_prompt = String(a[14])
	var camp := get_tree().get_first_node_in_group("camp_root")
	var light := int(a[17])
	manning = camp.searchlights[light] if camp != null and light >= 0 and light < camp.searchlights.size() else null
	if rig != null:
		var seq := int(a[15])
		if _net_shot >= 0 and seq != _net_shot and String(a[16]) != "":
			if String(a[16]).begins_with("getup"):
				# Up from where they lie here: no two machines have them fall the same.
				if rig.is_limp():
					_stand_up()
			else:
				rig.shot(String(a[16]))
		_net_shot = seq
		var rag := flags & 4 != 0
		if rag and not rig.is_ragdoll():
			rig.ragdoll(Vector3(0.0, 0.9, 0.0) * RAG_MASS, "chest")
		elif not rag and rig.is_ragdoll() and not rig.is_getting_up():
			rig.get_up(CharacterRig.GET_UP_TIME)
	if downed != was_down:
		collision_layer = 0 if downed else 2
	# Its own keeper's aim is the client's own (Net._send_input); the others', the host's.
	if self != get_tree().current_scene.get("player"):
		_aim = a[18]

# A puppet's frame: catch up with where the host has it, and look the part.
func _puppet_step(delta: float) -> void:
	_update_tag()
	_flicker += delta
	if _lantern_light.visible:
		_burn_lantern()
	if _net.is_empty():
		return
	var ragdolled := rig != null and rig.is_ragdoll()
	if ragdolled:
		if rig.is_limp():
			_follow_ragdoll()
			_in_the_sea(delta)
	else:
		var target: Vector3 = _net[0]
		var k := 1.0 - exp(-delta * Net.FOLLOW)
		global_position = target if global_position.distance_to(target) > 4.0 else global_position.lerp(target, k)
		facing = lerp_angle(facing, float(_net[1]), k)
		rotation.y = facing
	velocity = _net[2]
	_swing_t = maxf(0.0, _swing_t - delta)
	if downed or ragdolled or _inside:
		return
	if int(_net[7]) & 256 != 0:
		var seat := ((int(_net[7]) >> 10) & 3) - 1
		var boat := get_tree().get_first_node_in_group("rowing_boat")
		var was := _ride_layers
		_seated_pose(1.0, boat.pull() if seat == 0 and boat != null else -1.0)
		if not was:
			arsenal.refresh()
		return
	if _ride_layers:
		_clear_seated()
		arsenal.refresh()
	if _clips() and int(_net[7]) & 16 != 0:
		_climb_clips(velocity)
		return
	_animate(delta)

func heal(n: int) -> void:
	hp = mini(max_hp, hp + n)
