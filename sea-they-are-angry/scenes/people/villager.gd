class_name Villager
extends Node3D
## One of Kirkhaven's seven, on their feet in the world: by day about their own door, at
## night shut in somewhere safe, and, when they have to cross open ground in the dark,
## prey. Anything from the sea that gets within reach of one out of doors takes them.
## Used in the town (walking the streets by HarbourMap's paths) and on the rock (in the
## camp, where they keep to the huts).

signal taken(v: Villager)
signal arrived(v: Villager)

const WALK := 2.5
const RUN := 3.0
## How near a creature has to come, and for how long, to take someone.
const TAKE_RANGE := 1.35
const TAKE_TIME := 0.45
const ARRIVE := 0.5

var id := ""
## "about" (standing by their door), "walking", "inside" (hidden, safe), "aboard", "lost".
var state := "about"
var rig: CharacterRig
var _way: Array[Vector3] = []
var _speed := WALK
var _then := ""
var _near_t := 0.0
var _label: Label3D
var _yaw := 0.0
## Standing with the keepers on the last night: in the open, but nothing's prey.
var fighting := false
## In a huddle with the rest of them (sitting on the Escape's deck, standing round the tower on
## the last night): no name over them, they'd be a heap.
var huddled := false:
	set(on):
		huddled = on
		if _label != null:
			_label.visible = not on
## What a keeper has told them to do (TalkWords.ORDERS): "follow" keeps them at `leader`'s
## shoulder until they're told otherwise; anything else they go and do.
var order := ""
var leader: Node3D
## The conversation they're in, if any: they stand and face whoever it's with.
var talking: TalkStrip
var _talker: Node3D
## What they look out at when they've nothing else to do (a place in the world; INF leaves
## them as they were put). A keeper who comes by, they look round at.
var outlook := Vector3.INF
var _by: Node3D
var _by_t := 0.0
var _looking := false
const NOTICE := 6.5
const TURN_TO := 2.8
var _follow_t := 0.0
var _help_t := 0.0
# Round the lamp posts and the crates (Skirt), while it gets them anywhere.
var _skirt: Skirt
var _nearest := INF
var _no_nearer := 0.0
const BOXED_IN := 3.0
## A pace or so off the keeper they're with, and how far behind before they hurry.
const HEEL := 1.9
const HURRY_FROM := 5.0
const CATCH_UP := 4.6

func _init(p_id: String = "") -> void:
	id = p_id

func _ready() -> void:
	add_to_group("villagers")
	# On the story's rock one of them may have asked for something (RockDays): a keeper
	# at their side sees it, and [E] hands it over.
	add_to_group("interactable")
	var w := Villagers.who(id)
	rig = Outfits.person(id)
	if rig != null:
		add_child(rig)
		Outfits.dress(rig, id)
		see_to_hands()
		rig.empty = true
	# The name is small: who they are shows in what they wear.
	_label = Label3D.new()
	_label.text = String(w.get("name", id))
	_label.font_size = 30
	# The same size on the screen from overhead or beside them.
	_label.fixed_size = true
	_label.pixel_size = 0.00043
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.modulate = Outfits.label_colour(id)
	_label.outline_modulate = Color(0.0, 0.0, 0.0, 0.7)
	_label.position = Vector3(0.0, 2.15, 0.0)
	var f := Fonts.title()
	if f != null:
		_label.font = f
	add_child(_label)

func display_name() -> String:
	return Villagers.name_of(id)

## What they've got with them. Mr Baird's bible went over the side on the way out to the
## rock: his hands are empty there until somebody brings it to him.
func see_to_hands() -> void:
	if id == "baird":
		Outfits.carrying(rig, _days() == null or Villagers.favoured(id))

func _days() -> Node:
	return get_tree().get_first_node_in_group("rock_days") if is_inside_tree() else null

## Where this is, if it's somewhere they can be talked to (see Talk).
func place_now() -> Node:
	return get_tree().get_first_node_in_group("talk_place") if is_inside_tree() else null

func can_talk() -> bool:
	return visible and talking == null and (state == "about" or state == "walking") and place_now() != null and place_now().talk_open()

# Only a person has anything to say to them: the helpers get on with it.
func prompt_for(keeper: Node) -> String:
	return "" if bool(keeper.get("ai")) else interact_prompt()

func interact_prompt() -> String:
	var d := _days()
	var ask: String = d.villager_prompt(id) if d != null and visible and state == "about" else ""
	if ask.begins_with("[E]"):
		return ask
	if not can_talk():
		return ask
	var line := "[E] Talk to %s" % display_name()
	return line if ask == "" else "%s   (%s)" % [line, ask]

func interact(keeper: Node) -> bool:
	var d := _days()
	if d != null and visible and state == "about" and d.villager_interact(id, keeper):
		return true
	return can_talk() and talk_to(keeper) != null

## Stop and talk (the strip at the foot of the screen).
func talk_to(keeper: Node) -> TalkStrip:
	var place := place_now()
	if place == null:
		return null
	_talker = keeper as Node3D
	talking = TalkStrip.open(place, Talk.new(id, keeper, place), keeper, self)
	talking.closed.connect(_on_talked)
	# (The strip has their name on it.)
	_label.visible = false
	if keeper.has_method("begin_talk"):
		keeper.begin_talk(talking)
	return talking

func _on_talked() -> void:
	talking = null
	_label.visible = not huddled

## Do as they're told (from Talk, by way of the place).
func follow(who: Node3D) -> void:
	order = "follow"
	leader = who
	state = "about"
	_way = []

## Off whatever they were told before.
func no_orders() -> void:
	order = ""
	leader = null

func stay() -> void:
	no_orders()
	order = "stay"
	state = "about"
	_way = []

## One of them close enough to lend a hand to a keeper's work, or null.
static func helping(keeper: Node3D) -> Villager:
	for v in keeper.get_tree().get_nodes_in_group("villagers"):
		if v is Villager and v.order == "follow" and v.leader == keeper and v.visible and Geo.flat_dist(v.global_position, keeper.global_position) < 3.6:
			return v
	return null

## A word while they hold the other end (now and then).
func help_word() -> void:
	if _help_t > 0.0:
		return
	_help_t = 40.0
	Events.message.emit("%s: \"%s\"" % [display_name(), TalkWords.HELPING.get(id, "")])

## Out of doors where something could reach them.
func exposed() -> bool:
	return visible and (state == "about" or state == "walking")

## Go somewhere on foot; `then` is the state on getting there ("about", "inside", "aboard").
func walk_to(target: Vector3, then: String = "about", hurry: bool = false) -> void:
	if state == "lost" or state == "aboard":
		return
	no_orders()
	visible = true
	state = "walking"
	_then = then
	_speed = RUN if hurry else WALK
	if Terrain.chapter == 2:
		_way = HarbourMap.path(global_position, target, false)
	else:
		_way = _route(target)
		_way.pop_back()
	_way.append(target)

## Put them somewhere at once.
func place(at: Vector3, p_state: String = "about") -> void:
	global_position = Vector3(at.x, Terrain.height_at(at.x, at.z), at.z)
	_way = []
	no_orders()
	state = p_state
	visible = p_state == "about" or p_state == "walking"
	_set_prey(false)

## Shut in, out of sight.
func go_inside() -> void:
	if state == "lost":
		return
	no_orders()
	if talking != null:
		talking.shut()
	state = "inside"
	visible = false
	_way = []
	_set_prey(false)

## Something from the sea has them.
func take() -> void:
	if state == "lost" or state == "aboard":
		return
	state = "lost"
	if talking != null:
		talking.shut()
	no_orders()
	_way = []
	_set_prey(false)
	Villagers.lose(id)
	if is_inside_tree():
		Audio.sfx("scream", global_position + Vector3(0.0, 1.2, 0.0), 2.0, 0.1)
		if visible:
			FX.splash(get_parent(), global_position + Vector3(0.0, 0.3, 0.0), 0.5)
	visible = false
	taken.emit(self)

func _set_prey(on: bool) -> void:
	if on and not is_in_group("prey"):
		add_to_group("prey")
	elif not on and is_in_group("prey"):
		remove_from_group("prey")

func _dark() -> bool:
	return Cycle.phase == Cycle.Phase.DUSK or Cycle.phase == Cycle.Phase.NIGHT

## The way they're going (x, z; m/s), for whoever has to get by them (Elbows).
var going := Vector2.ZERO
## How fast they move to let somebody by, at the most (m/s).
const ASIDE := 2.4

## How much of the way they give: hardly any while they're talking, or fighting.
func gives_way() -> float:
	return 0.15 if talking != null or fighting else 1.0

# A step out of the way of whoever they've come up against, if there's ground to step on:
# how fast they went.
func _give_way(delta: float) -> float:
	var by := Elbows.push(self, Elbows.MAN, gives_way(), Elbows.PEOPLE)
	if by.length() < 0.02:
		return 0.0
	var step := (by * minf(1.0, delta * 9.0)).limit_length(ASIDE * delta)
	var p := global_position + step
	var h := Terrain.height_at(p.x, p.z)
	if not Terrain.walkable(p.x, p.z) or absf(h - global_position.y) > 0.3:
		return 0.0
	var chest := global_position + Vector3(0.0, 1.0, 0.0)
	var q := PhysicsRayQueryParameters3D.create(chest, chest + by.normalized() * 0.4, 4)
	if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
		return 0.0
	global_position = Vector3(p.x, h, p.z)
	return step.length() / delta

func _physics_process(delta: float) -> void:
	if state == "lost" or state == "aboard" or state == "inside":
		return
	var was := global_position
	_set_prey(exposed() and _dark() and Run.active and not fighting)
	_help_t = maxf(0.0, _help_t - delta)
	if Engine.get_physics_frames() % 60 == 0:
		see_to_hands()
		# From overhead, all their names; on the ground among them, only who's near and in sight.
		_label.no_depth_test = not CameraDirector.looking
		_label.visibility_range_end = 18.0 if CameraDirector.looking else 0.0
	var moving := 0.0
	if talking != null and _talker != null and is_instance_valid(_talker):
		var at := _talker.global_position - global_position
		if Vector2(at.x, at.z).length() > 0.1:
			_yaw = lerp_angle(_yaw, atan2(-at.x, -at.z), 1.0 - exp(-delta * 6.0))
	elif order == "follow":
		moving = _heel(delta)
	elif state == "walking":
		while not _way.is_empty() and Geo.flat_dist(global_position, _way[0]) < ARRIVE:
			_way.pop_front()
		if _way.is_empty():
			_arrive()
		else:
			var to := _round(_way[0], delta)
			var p := global_position + to * _speed * delta
			global_position = Vector3(p.x, Terrain.height_at(p.x, p.z), p.z)
			# The rig faces its own -Z (as the keepers' do): turned the other way, they walked backwards.
			_yaw = lerp_angle(_yaw, atan2(-to.x, -to.z), 1.0 - exp(-delta * 8.0))
			moving = _speed
	else:
		_stand(delta)
	if visible and is_inside_tree():
		moving = maxf(moving, _give_way(delta))
	going = Vector2(global_position.x - was.x, global_position.z - was.z) / maxf(delta, 0.001)
	if rig != null:
		rig.rotation.y = _yaw
		rig.locomote(moving)
		_gesture(delta)
	if not is_in_group("prey"):
		_near_t = 0.0
		return
	# Within a creature's reach for a moment too long, and they're gone.
	var near := false
	for e in get_tree().get_nodes_in_group("enemies"):
		var st = e.get("state")
		if st == &"Emerge" or st == &"Retreat" or st == &"Ragdoll" or not (e is Node3D):
			continue
		if Geo.flat_dist(e.global_position, global_position) < TAKE_RANGE and absf(e.global_position.y - global_position.y) < 2.0:
			near = true
			break
	_near_t = _near_t + delta if near else maxf(0.0, _near_t - delta)
	if _near_t >= TAKE_TIME:
		take()

# Nothing to do: they stand looking out, and turn to a keeper who comes right up.
func _stand(delta: float) -> void:
	_by_t -= delta
	if _by_t <= 0.0:
		_by_t = randf_range(0.25, 0.45)
		_by = null
		var least := NOTICE
		for k in get_tree().get_nodes_in_group("player"):
			var d := Geo.flat_dist(k.global_position, global_position) if k is Node3D and k.visible else INF
			if d < least and absf(k.global_position.y - global_position.y) < 2.5:
				least = d
				_by = k
	var to := Vector3.ZERO
	if _by != null and is_instance_valid(_by) and not fighting and Geo.flat_dist(_by.global_position, global_position) < TURN_TO:
		to = _by.global_position - global_position
	elif outlook != Vector3.INF and order == "":
		to = outlook - global_position
	if Vector2(to.x, to.z).length() > 0.3:
		_yaw = lerp_angle(_yaw, atan2(-to.x, -to.z), 1.0 - exp(-delta * 2.6))

# At a keeper's heel: by the streets' own ways round, and straight across the last of it.
func _heel(delta: float) -> float:
	if leader == null or not is_instance_valid(leader):
		stay()
		return 0.0
	var place := place_now()
	if place != null and place.has_method("talk_may_go") and not place.talk_may_go(leader.global_position):
		# Out of the camp: that's as far as they go.
		if Geo.flat_dist(global_position, leader.global_position) > 6.0:
			stay()
			Events.message.emit("%s: \"%s\"" % [display_name(), TalkWords.NO_FURTHER])
			return 0.0
		return 0.0
	# (Gone in at a hidden door, they're waited for outside it.)
	var by := HiddenRoom.on_the_map(leader.global_position)
	var gap := Geo.flat_dist(global_position, by)
	state = "about" if gap < HEEL + 0.3 else "walking"
	if gap < HEEL:
		_way = []
		var at := by - global_position
		_yaw = lerp_angle(_yaw, atan2(-at.x, -at.z), 1.0 - exp(-delta * 3.0))
		return 0.0
	_follow_t -= delta
	if _follow_t <= 0.0:
		_follow_t = 0.4
		_way = _route(by)
	while _way.size() > 1 and Geo.flat_dist(global_position, _way[0]) < ARRIVE + 0.2:
		_way.pop_front()
	if _way.is_empty():
		return 0.0
	if Geo.flat_dist(_way[0], global_position) < 0.05:
		return 0.0
	var to := _round(_way[0], delta)
	var speed := CATCH_UP if gap > HURRY_FROM else minf(RUN, 1.2 + gap * 0.7)
	var p := global_position + to * speed * delta
	global_position = Vector3(p.x, Terrain.height_at(p.x, p.z), p.z)
	_yaw = lerp_angle(_yaw, atan2(-to.x, -to.z), 1.0 - exp(-delta * 8.0))
	return speed

# Which way to go for `at`: straight there, or round whatever's between.
func _round(at: Vector3, delta: float) -> Vector3:
	var to := at - global_position
	to.y = 0.0
	var far := to.length()
	if far < 0.001:
		return Vector3.ZERO
	to /= far
	if _skirt == null:
		_skirt = Skirt.new()
	if absf(far - _nearest) > 3.0 or far < _nearest - 0.05:
		# (Nearer, or somewhere new.)
		_nearest = far
		_no_nearer = 0.0
	else:
		_no_nearer += delta
	if _no_nearer > BOXED_IN:
		# No way round it: straight on, for a bit.
		if _no_nearer > BOXED_IN * 1.5:
			_no_nearer = 0.0
			_nearest = INF
			_skirt.forget()
		return to
	var way := _skirt.round(get_world_3d(), global_position, Vector2(to.x, to.z), far - (0.4 if _way.size() <= 1 else 0.0), delta)
	return Vector3(way.x, 0.0, way.y)

func _route(to: Vector3) -> Array[Vector3]:
	var way: Array[Vector3] = []
	if Geo.flat_dist(global_position, to) > 3.0:
		if Terrain.chapter == 2:
			way = HarbourMap.path(global_position, to, false)
		elif Terrain.in_camp(to.x, to.z) and Terrain.in_camp(global_position.x, global_position.z):
			if _skirt == null:
				_skirt = Skirt.new()
			for s: Dictionary in KeeperNav.route(global_position, to, func(a: Vector3, b: Vector3): return _skirt.open(get_world_3d(), a, b)):
				way.append(s["p"])
			way.pop_back()
	way.append(to)
	return way

# Talking, they look at you and their hands move; standing with you, they watch the way you go.
func _gesture(delta: float) -> void:
	_talk_k = move_toward(_talk_k, 1.0 if talking != null else 0.0, delta * 3.0)
	if _talk_k <= 0.0:
		if _hands:
			_hands = false
			for b in ["upper_arm.R", "forearm.R", "upper_arm.L", "forearm.L", "head"]:
				rig.layer(b, Vector3.ZERO)
			rig.look_at_point(Vector3.INF, 0.0)
		# The head goes round to whoever's near before the feet do.
		var see := state == "about" and order != "follow" and _by != null and is_instance_valid(_by) and not fighting
		if see:
			rig.look_at_point(_by.global_position + Vector3(0.0, 1.5, 0.0), 0.85)
		elif _looking:
			rig.look_at_point(Vector3.INF, 0.0)
		_looking = see
		return
	_hands = true
	_talk_t += delta
	var going := 1.0 if talking != null and talking.speaking() else 0.25
	_talk_go = lerpf(_talk_go, going, 1.0 - exp(-delta * 5.0))
	var k := _talk_k * _talk_go
	hands(rig, _talk_t, k)
	if _talker != null and is_instance_valid(_talker):
		rig.look_at_point(_talker.global_position + Vector3(0.0, 1.55, 0.0), _talk_k)

## The hands and the head of somebody talking, `k` of the way into it.
static func hands(r: CharacterRig, t: float, k: float) -> void:
	var a := sin(t * 2.3) * 0.5 + sin(t * 3.9 + 1.0) * 0.5
	var b := sin(t * 1.7 + 2.0)
	r.layer("upper_arm.R", Vector3(-0.24 - a * 0.14, 0.0, -0.10) * k)
	r.layer("forearm.R", Vector3(-0.80 - a * 0.38, 0.0, 0.0) * k)
	r.layer("upper_arm.L", Vector3(-0.10 - b * 0.08, 0.0, 0.06) * k)
	r.layer("forearm.L", Vector3(-0.42 - b * 0.24, 0.0, 0.0) * k)
	r.layer("head", Vector3(sin(t * 4.3) * 0.05, sin(t * 1.1) * 0.07, sin(t * 1.9) * 0.05) * k)

var _talk_k := 0.0
var _talk_t := 0.0
var _talk_go := 0.0
var _hands := false

func _arrive() -> void:
	match _then:
		"inside":
			go_inside()
		"aboard":
			state = "aboard"
			visible = false
			_set_prey(false)
		_:
			state = "about"
	arrived.emit(self)
