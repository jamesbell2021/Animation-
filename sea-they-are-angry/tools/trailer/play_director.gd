extends "res://tools/trailer/hold_director.gd"
## Records the game being played: the gameplay video, the itch page's pictures and GIFs,
## and the tall promo for phones (README.md here). The trailer's own shots
## (trailer_director.gd), Hold the Town's (hold_director.gd), and here the story and the
## fishing evening as they're played: s_... and f_... go through the game's own cameras
## with its HUD showing. The arguments are trailer_director.gd's. Record the tall ones
## (t_...) at 720x1280.

const MORE_SCENES := {"fishing": "res://scenes/fishing/fishing.tscn"}
const MORE := {
	"s_talk": {"scene": "harbour", "len": 9.0, "warm": 60, "draw": 14, "play": true},
	"s_town": {"scene": "harbour", "len": 8.0, "warm": 60, "draw": 14, "play": true},
	"s_boat": {"scene": "escape", "len": 9.0, "warm": 60, "draw": 14, "play": true},
	"s_room": {"scene": "rock", "len": 6.0, "warm": 60, "draw": 14, "play": true},
	"s_lamp": {"scene": "rock", "len": 7.0, "warm": 60, "draw": 14, "play": true},
	"s_camp": {"scene": "rock", "len": 7.0, "warm": 60, "draw": 14, "play": true},
	"s_kraken": {"scene": "rock", "len": 9.0, "warm": 60, "draw": 14, "play": true},
	"f_cast": {"scene": "fishing", "len": 7.0, "warm": 40, "draw": 14, "play": true},
	"f_fight": {"scene": "fishing", "len": 7.0, "warm": 40, "draw": 14, "play": true},
	"f_land": {"scene": "fishing", "len": 5.0, "warm": 40, "draw": 14, "play": true},
	"eel": {"scene": "rock", "len": 6.4, "warm": 40, "draw": 20},
	"t_eel": {"scene": "rock", "len": 6.0, "warm": 40, "draw": 20},
	"t_arm": {"scene": "escape", "len": 4.0, "warm": 30, "draw": 20},
	"back": {"scene": "rock", "len": 3.8, "warm": 30, "draw": 20},
	"eyes": {"scene": "rock", "len": 2.9, "warm": 180, "draw": 45},
	"t_eyes": {"scene": "rock", "len": 2.9, "warm": 180, "draw": 45},
	"t_rise": {"scene": "rock", "len": 4.6, "warm": 30, "draw": 20},
	"t_blind": {"scene": "rock", "len": 4.4, "warm": 30, "draw": 20},
}

func shots() -> Dictionary:
	if _all.is_empty():
		super.shots()
		_all.merge(MORE)
	return _all

func scenes() -> Dictionary:
	var d := super.scenes()
	d.merge(MORE_SCENES)
	return d

func fishing() -> bool:
	return String(take()["scene"]) == "fishing"

func _up(cs: Node) -> bool:
	if not fishing():
		return super._up(cs)
	if cs == null or cs.get("fishing") == null or cs.fishing.get("angler") == null:
		return false
	main = cs
	return true

func _common() -> void:
	if holding() or not playing():
		super._common()
		return
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Music"), true)
	root.get_node("Settings").damage_numbers = false
	# The slimmer of the game's two layouts: more of the game in the picture. (Not saved.)
	root.get_node("Settings").hud_mode = 1
	load("res://scenes/world/camera_director.gd")._told = true
	if fishing():
		main.fishing.pilot = func() -> Dictionary: return _rod
		# (He's said good evening.)
		main._said["start"] = 9
		return
	cyc.running = false
	for k in ["events", "jobs", "spawner"]:
		if main.get(k) != null:
			main.get(k).process_mode = Node.PROCESS_MODE_DISABLED
	# Nobody's mouse is over the picture: where they aim is the shot's to say.
	player.camera = null

func _quiet() -> void:
	if holding() or not playing():
		super._quiet()
		if tall() and not holding():
			# The kraken's coming has bars and a line of its own, made for a wide picture.
			for n in root.find_children("*", "KrakenCine", true, false):
				n.visible = false
		return
	if fishing():
		# (A press lasts a frame, and the game has to have had that frame.)
		if frame > _hit_at:
			_rod["hit"] = false
		return
	main.hud.visible = true
	if main.hud.get("_report_t") != null:
		main.hud._report_t = minf(main.hud._report_t, 0.0)
		main.hud._report_label.visible = false
		main.hud._report_card.visible = false
	# What F would do here is for whoever's playing.
	if main.hud.get("_prompt_label") is Label:
		main.hud._prompt_label.modulate.a = 0.0
	# (Setting the hour puts its news up; the take's begun after that.)
	if frame - _ready_at < settling() and main.hud.get("_warn_t") != null:
		main.hud._warn_t = 0.0
		main.hud._warn_label.visible = false
		main.hud._msg_t = 0.0
		main.hud._msg_label.modulate.a = 0.0

# ---- the story's keeper, played ----

## Which way to go, over the ground, whatever way the camera's turned.
func go(dir: Vector3) -> void:
	var yaw: float = load("res://scenes/world/camera_director.gd").yaw
	var v := dir.rotated(Vector3.UP, -yaw)
	_axis("move_right", "move_left", v.x)
	_axis("move_down", "move_up", v.z)

func go_to(p: Vector3, stop: float = 0.3) -> bool:
	var d := p - player.global_position
	d.y = 0.0
	var there := d.length() < stop
	go(Vector3.ZERO if there else d.normalized())
	return there

## The game's own view: overhead 0, over the shoulder 1, from their eyes 2.
func view(v: int, toward: Vector3 = Vector3.INF) -> void:
	main.director.set_view(v)
	if toward != Vector3.INF:
		main.director._run_view(0.0)
		look_to(toward, 1.0)

## The view turned as a mouse would turn it, to look at a point.
func look_to(p: Vector3, quick: float = 0.12) -> void:
	var eye = load("res://scenes/world/camera_director.gd").eye
	var d := p - player.global_position
	eye.yaw = lerp_angle(eye.yaw, atan2(-d.x, -d.z), quick)

func nearest_foe(reach: float = 40.0) -> Enemy:
	var best: Enemy = null
	var least := reach
	for e in get_nodes_in_group("enemies"):
		if not (e is Enemy) or e.hp <= 0:
			continue
		var d := Geo.flat_dist(e.global_position, player.global_position)
		if d < least:
			least = d
			best = e
	return best

## At whatever's nearest: the gun while it's off, the boathook and the boot close to.
func fight(t: float, gun: bool) -> void:
	var e := nearest_foe()
	if e == null:
		go(Vector3.ZERO)
		return
	var d := e.global_position - player.global_position
	d.y = 0.0
	var far := d.length()
	var looking: bool = load("res://scenes/world/camera_director.gd").looking
	if looking:
		look_to(e.global_position)
	else:
		aim(player, e.global_position)
	player._aim_face_t = 0.4
	if far > 2.6:
		go(d.normalized() * (0.0 if gun and far < 5.0 else 1.0))
	elif far < 1.3:
		go(-d.normalized() * 0.6)
	else:
		go(Vector3.ZERO)
	if t < 0.0:
		return
	var next: float = _a.get("next", 0.4)
	if t < next:
		return
	if gun and far < 6.5:
		player.rotation.y = atan2(-d.x, -d.z)
		player.arsenal.fire_shot(d.normalized())
		_a["next"] = t + 1.1
	elif not gun and far < 2.1:
		player.facing = atan2(-d.x, -d.z)
		swing(player, e.global_position)
		_a["next"] = t + 0.62

# One of the seven, asked something.
func _setup_s_talk() -> void:
	phase(DUSK)
	street_lamps(range(11))
	windows([0, 2, 3, 4, 5, 6, 9, 10, 12, 13, 15])
	for i in [1, 2]:
		away(i)
	var v = main._villager("duthie")
	v.place(ground(-6.0, 3.4))
	v.no_orders()
	_a["v"] = v
	stand(0, ground(-2.4, 3.6), v.global_position)
	view(1, v.global_position)
func _direct_s_talk(t: float) -> void:
	var v = _a["v"]
	# (Once they're talking, the view's the game's own.)
	if not _done.has("say"):
		look_to(v.global_position + Vector3(0.0, 0.0, -0.5), 0.05)
	if t < 0.0:
		return
	if not _done.has("say"):
		if go_to(v.global_position + Vector3(1.5, 0.0, 0.2), 0.35):
			go(Vector3.ZERO)
			at(0.0, t, "say")
			v.talk_to(player)
			_a["said"] = t
		return
	var strip = player.talking
	if strip == null or not is_instance_valid(strip):
		return
	var since: float = t - float(_a["said"])
	if strip.choices().is_empty():
		if since > 1.6 and not _done.has("asked") and frame % 4 == 0:
			strip.confirm()
		return
	# (Long enough to read what might be said.)
	if not _a.has("list_at"):
		_a["list_at"] = t
	if t > float(_a["list_at"]) + 2.2 and at(0.0, t, "asked"):
		strip.pick(1)

# The town at night, held with the boathook and the shotgun.
func _setup_s_town() -> void:
	town_night(0.24, [1, 2, 3, 4, 5, 6])
	run.arms[0] = ["bow", "shotgun"]
	run.barrels = 2
	root.get_node("Stock").set_amount("shells", 24)
	player.arsenal.select("shotgun")
	stand(0, ground(6.0, 3.0), Vector3(13.0, 0.0, 3.6))
	stand(1, ground(4.0, 1.4), Vector3(13.0, 0.0, 3.0))
	stand(2, ground(7.6, 0.9), Vector3(13.0, 0.0, 3.0))
	view(1, Vector3(14.0, 0.0, 4.0))
	for spot in [[Bloated, 11.6, 3.6], [Squid, 13.0, 1.9], [Smotherer, 13.6, 4.2], [Bloated, 14.6, 2.6], [Squid, 14.6, 5.2], [Bloated, 15.0, 7.0], [Smotherer, 16.2, 3.4], [Bloated, 15.6, 9.5], [Bloated, 16.8, 2.2]]:
		ashore(spot[0], ground(spot[1], spot[2]), Vector3(6.0, 0.0, 3.0))
	# (And the rest of them, out of the water at the foot of the slip.)
	landing(["B", "M", "B"], HarbourMap.landing_point(1, 0.0, 0.0), -3.4)
func _direct_s_town(t: float) -> void:
	# (Both barrels while there's room; the butt end of the boathook's for what gets by.)
	var e := nearest_foe()
	fight(t, e != null and Geo.flat_dist(e.global_position, player.global_position) > 1.8)

# The Mary Ann, steered between the rocks with something rising off her bow.
func _setup_s_boat() -> void:
	main._board_t = 2.0
	main._first_board = false
	main._first_hit = false
	main._next_hazard = 1.0e9
	main._surge = 99
	main.travelled = main.distance * 0.3
	main.speed = main.SPEED
	main.lateral = 0.0
	main.helm.take(player)
	var kinds := ["drowned", "drowned", "bloated", "drowned"]
	var slots := [3, 8, 12, 5]
	for i in 4:
		var b: Boarder = main.spawn_boarder(kinds[i], slots[i])
		b.state_t = 3.0 - 0.9 * float(i)
	var x: float = main.travelled + settle() * main.SPEED
	main.spawn_rock(x + 24.0, 1.4, 1.6)
	main.spawn_rock(x + 27.0, 3.4, 1.2)
	main.spawn_rock(x + 40.0, -4.6, 1.5)
	_a["arm_at"] = x + 33.0
func _direct_s_boat(t: float) -> void:
	if at(0.6, t, "arm"):
		var arm: SeaArm = main._spawn_arm(_a["arm_at"])
		arm.side = 1.0
	# (The wheel: up and down the picture.)
	var want := -1.0 if t > 0.4 and t < 2.4 else (0.8 if t > 5.0 and t < 6.6 else 0.0)
	_axis("move_down", "move_up", want)

# In at the cottage door, and the roof comes off it.
func _setup_s_room() -> void:
	rock_night(0.0)
	for i in [1, 2]:
		away(i)
	var cot: Cottage = null
	for s in get_nodes_in_group("structures"):
		if s is Cottage:
			cot = s
	_a["cot"] = cot
	var out := cot.to_global(Vector3(Cottage.DOOR_X, 0.0, -Cottage.DEPTH * 0.5 - 2.3))
	stand(0, ground(out.x, out.z, 0.2), cot.global_position)
	# (Turned about, as Q and E turn it, to look at the door and its lit windows.)
	var director = load("res://scenes/world/camera_director.gd")
	director.yaw = deg_to_rad(172.0)
	main.director.yaw_target = director.yaw
	main.director.zoom_target = 0.32
	main.director.zoom = 0.32
func _direct_s_room(t: float) -> void:
	var cot: Cottage = _a["cot"]
	if t < 0.2:
		return
	if not _done.has("door"):
		if go_to(cot.to_global(Vector3(Cottage.DOOR_X, 0.0, -Cottage.DEPTH * 0.5 - 0.6)), 0.25):
			at(0.0, t, "door")
	elif not _done.has("in"):
		if go_to(cot.to_global(Vector3(Cottage.DOOR_X, 0.0, -0.35)), 0.25):
			at(0.0, t, "in")
	else:
		go_to(cot.to_global(Vector3(0.9, 0.0, -0.6)), 0.3)
		main.director.zoom_target = 0.24

# On the lamp: the beam brought down on what's coming up the beach.
func _setup_s_lamp() -> void:
	rock_night(0.6)
	stand(0, Vector3(-1.6, Terrain.height_at(-1.6, 2.7) + 0.1, 2.7), Terrain.beach_point(0, 0.3))
	player._toggle_operate()
	main.director.zoom_target = 0.58
	main.director.zoom = 0.58
	var list: Array = []
	for spot in [[0.44, -0.6], [0.38, 1.0], [0.32, -1.6], [0.28, 0.4], [0.50, 1.9]]:
		list.append(ashore(Bloated if list.size() % 3 != 2 else Squid, Terrain.beach_point(0, float(spot[0]), float(spot[1])), Vector3.ZERO))
	_a["list"] = list
	# (And more of them on their way up, where the sea's boiling.)
	landing(["B", "S", "B", "M"], Terrain.beach_point(0, 0.0), -3.0, list)
func _direct_s_lamp(t: float) -> void:
	var lamp: Lamp = main.lighthouse.lamp
	var first: Enemy = null
	for b in _a["list"]:
		if is_instance_valid(b) and b.hp > 0 and first == null:
			first = b
	var tp: Vector3 = first.global_position if first != null else Terrain.beach_point(0, 0.25)
	aim(player, tp + Vector3(0.0, 0.0, -14.0) * (1.0 - smoothstep(0.0, 1.6, t)))
	if at(-0.6, t, "focus") and lamp.mode == Lamp.Mode.WIDE:
		lamp.toggle_mode()

# The camp, raided: the searchlights, the wire, the flamer.
func _setup_s_camp() -> void:
	rock_night(0.4)
	run.arms[0] = ["bow", "shotgun"]
	root.get_node("Stock").set_amount("shells", 24)
	player.arsenal.select("shotgun")
	# (The seven keep to their huts: they'd walk between the camera and the keeper.)
	for v in get_nodes_in_group("villagers"):
		v.visible = false
		v.process_mode = Node.PROCESS_MODE_DISABLED
		v.global_position.x += 30.0
	# (Out between the wire and the water, on the side they land: the camp's lights along one
	# side, the beach they come up on the other, and more of them in the sea behind.)
	var to := Vector3(45.0, 0.0, -9.6)
	stand(0, ground(54.6, -8.2, 0.2), to)
	stand(1, ground(54.2, -10.4, 0.2), to)
	stand(2, ground(55.4, -6.6, 0.2), to)
	view(1, to)
	for spot in [[Bloated, 50.4, -9.4], [Squid, 49.6, -7.2], [Bloated, 48.8, -11.0], [Smotherer, 48.0, -8.6], [Bloated, 46.8, -10.2], [Bloated, 46.0, -7.4], [Smotherer, 45.6, -12.0], [Bloated, 44.4, -9.2], [Bloated, 45.0, -11.0]]:
		var e := ashore(spot[0], ground(spot[1], spot[2], 0.2), ground(56.0, -8.4))
		e.hp = int(float(e.hp) * 1.6)
	landing(["S", "B", "S", "B"], Terrain.holm_beach_point(1, 0.0), -2.0)
func _direct_s_camp(t: float) -> void:
	# Nothing else of the camp's goes while this is on (its notice would lie over it all).
	for n in get_nodes_in_group("structures"):
		if n.hp > 0 and n.hp < n.max_hp:
			n.hp = n.max_hp
	var e := nearest_foe()
	fight(t, e != null and Geo.flat_dist(e.global_position, player.global_position) > 2.0)

# The last night: the light in its eyes.
func _setup_s_kraken() -> void:
	# (It only ever comes on the last one, with the seven standing to round the tower.)
	run.night = load("res://scenes/systems/rescue.gd").night()
	rock_night(0.85)
	main.story._stand_to()
	var kr := kraken_up(Kraken.LIGHT_AT, "light")
	kr.body.face(main.lighthouse.global_position)
	if kr._bar != null:
		kr._bar.visible = true
	kr.hp = int(float(kr.max_hp) * 0.46)
	kr._slam_t = 2.4
	kr._grip_t = 0.0
	stand(0, Vector3(-1.6, Terrain.height_at(-1.6, 2.7) + 0.1, 2.7), kr.global_position)
	player._toggle_operate()
	main.lighthouse.lamp.mode = Lamp.Mode.FOCUSED
	main.lighthouse.lamp._apply_mode()
	main.director.zoom_target = 0.86
	main.director.zoom = 0.86
func _direct_s_kraken(t: float) -> void:
	var kr: Kraken = _a["kr"]
	kr._grip_t = 0.0
	var e := eyes_mid(kr)
	aim(player, e + Vector3(0.0, 0.0, 22.0) * (1.0 - smoothstep(0.2, 2.4, t)))
	aim_lamp(e + Vector3(0.0, 0.0, 22.0) * (1.0 - smoothstep(0.2, 2.4, t)))
	if t > 2.4 and not kr.is_blind():
		kr.lit(Lamp.Mode.FOCUSED, 1.0 / fps)

# ---- the fishing evening ----

## What the angler's hands do.
var _rod := {"fire": false, "hit": false, "back": false, "lean": 0.0, "turn": 0.0}

func evening(k: float) -> void:
	main.clock = k
	main._hour()
	main.fishing._boil_t = 999.0

var _hit_at := 0

func press() -> void:
	_rod["fire"] = true
	_rod["hit"] = true
	_hit_at = frame

# A cast, out over the pier's end, and the float going under.
func _setup_f_cast() -> void:
	evening(0.42)
func _direct_f_cast(t: float) -> void:
	var a = main.fishing.angler
	if at(0.5, t, "draw"):
		press()
	if at(1.45, t, "cast"):
		_rod["fire"] = false
	if t > 2.0 and t < 4.6:
		a._bite_t = 99.0
	if at(4.6, t, "take"):
		a._coming = "cod"
		a._coming_kg = 5.2
		a._take()
	if at(5.3, t, "strike"):
		press()
	if at(5.45, t, "let it run"):
		_rod["fire"] = false

# Something heavy on: the rod bent, the line singing.
func _setup_f_fight() -> void:
	evening(0.55)
	var a = main.fishing.angler
	a.out = 16.0
	a._float_at = a._under(a.out, 0.0, 0.0)
	a.hook("cod", 7.5)
	a.seals = false
	a.seal_t = -1.0
func _direct_f_fight(t: float) -> void:
	var a = main.fishing.angler
	_rod["fire"] = a.tension < 0.78 and a._mode != "run"
	_rod["lean"] = -float(a.side)
	if at(3.4, t, "leap") and a.state == 5:
		a._mode = "leap"
		a._mode_t = 1.2
		a._leap = 0.0
		a._leap_h = 0.55 + 0.55 * float(a.what["long"])
		a._break_water(0.6)

# Up over the pier's edge and held for a look.
func _setup_f_land() -> void:
	evening(0.6)
	var a = main.fishing.angler
	a.out = 4.0
	a._float_at = a._under(a.out, 0.0, 0.0)
	a.hook("cod", 7.5)
	a._fish_at = a._under(3.8, 0.0, 0.2)
func _direct_f_land(t: float) -> void:
	if at(-0.4, t, "land"):
		main.fishing.angler._land()

# ---- the eel ----

# Up off the north beach and round the tower, till its head comes out over the ledge and the
# lamp is turned down on it.
func _setup_eel() -> void:
	rock_night(0.75)
	for i in 3:
		away(i)
	var from := Terrain.beach_point(1, 0.0)
	var eel = load("res://scenes/enemies/eel.gd").new()
	eel.lighthouse = main.lighthouse
	eel.origin = Vector3(from.x, Terrain.SEA_LEVEL, from.z)
	main.get_node("Enemies").add_child(eel)
	eel.hp = 9000
	_a["eel"] = eel
	aim_lamp(Vector3(-30.0, 2.0, -20.0))
func _direct_eel(t: float) -> void:
	_eel_on(t, 3.9)
	var mid: Vector3 = main.lighthouse.global_position
	var to: float = _a["eel"]._spin + 0.62
	if t < 4.0:
		_a["to"] = to
	var k := smoothstep(0.0, 6.4, t)
	var a: float = float(_a.get("to", to)) + mix(Vector3(-0.28, 0, 0), Vector3(0.10, 0, 0), k).x
	var out := Vector3(cos(a), 0.0, sin(a))
	shoot(mid + out * lerpf(14.5, 11.8, k) + Vector3(0.0, lerpf(1.9, 2.6, k), 0.0), mid + Vector3(0.0, lerpf(5.0, 4.5, k), 0.0), 56.0)

## The eel's own part: in at the tower as the shot opens, wound on by 4 s, and burnt from
## `lit` on.
func _eel_on(t: float, lit: float) -> void:
	var eel = _a["eel"]
	if at(-0.95, t, "rush"):
		eel.change_state(&"Surge")
		eel.state_t = 2.1
	if at(1.6, t, "flash"):
		weather().strike(false, false)
	var head: Vector3 = eel._head.global_position
	var off := Vector3(-14.0, 0.0, 9.0) * (1.0 - smoothstep(lit - 1.0, lit, t))
	aim_lamp(head + off)
	if t > lit:
		eel.in_light(Lamp.Mode.FOCUSED, 1.0 / fps)

# ---- the story's tall ones ----

func _setup_t_eel() -> void:
	_setup_eel()
func _direct_t_eel(t: float) -> void:
	_eel_on(t, 3.9)
	var mid: Vector3 = main.lighthouse.global_position
	if t < 4.0:
		_a["to"] = _a["eel"]._spin + 0.55
	var k := smoothstep(0.0, 6.0, t)
	var a: float = float(_a.get("to", 0.0)) + lerpf(-0.2, 0.08, k)
	shoot(mid + Vector3(cos(a), 0.0, sin(a)) * lerpf(13.5, 11.5, k) + Vector3(0.0, 2.2, 0.0), mid + Vector3(0.0, lerpf(6.6, 5.8, k), 0.0), 66.0)

# Down the length of the boat from over her stern: the arm goes up ahead, and comes down.
func _setup_t_arm() -> void:
	escape_common()
	stand(0, deck(3.0, -0.7), Vector3(12.0, 0.0, 1.0))
	stand(2, deck(1.4, 0.8), Vector3(12.0, 0.0, 2.0))
func _direct_t_arm(t: float) -> void:
	arm_beside(t, 14.0, 4.6)
	var k := t / 4.0
	shoot(mix(Vector3(-14.4, 3.4, 7.4), Vector3(-12.6, 3.0, 7.2), k), mix(Vector3(2.0, 3.3, 4.7), Vector3(2.0, 2.7, 4.7), k), 50.0)

# The same moment as "rise", from out at sea: its back, coming up between you and the camp.
func _setup_back() -> void:
	_setup_rise()
func _direct_back(t: float) -> void:
	_direct_rise(t)
	var kp := Vector3(Kraken.RISE_AT.x, Terrain.SEA_LEVEL, Kraken.RISE_AT.y)
	var k := t / 3.8
	shoot(kp + mix(Vector3(16.6, 4.7, 8.6), Vector3(14.6, 4.4, 7.6), k), kp + mix(Vector3(-5.8, 3.6, -0.9), Vector3(-5.2, 4.3, -0.7), k), 48.0)

# And to its face, as the game does it (KrakenCine): it opens its eyes, and turns on the camp.
# It comes up in its own six seconds, most of them before the take.
const EYES_FROM := 5.65
func _setup_eyes() -> void:
	_setup_rise()
func _direct_eyes(t: float) -> void:
	_coming(t)
	var kp := Vector3(Kraken.RISE_AT.x, Terrain.SEA_LEVEL, Kraken.RISE_AT.y)
	var k := clampf(t / 2.4, 0.0, 1.0)
	shoot(kp + Vector3(-8.8, 3.05, -1.0).lerp(Vector3(-8.3, 3.0, -0.8), k), kp + Vector3(0.0, lerpf(4.8, 5.3, k), 0.0), lerpf(57.0, 52.0, k))

# (On a phone there's room for only the one eye: a little above the middle, and the camera
# goes up after it, late, as it rears.)
func _setup_t_eyes() -> void:
	_setup_rise()
func _direct_t_eyes(t: float) -> void:
	_coming(t)
	var kp := Vector3(Kraken.RISE_AT.x, Terrain.SEA_LEVEL, Kraken.RISE_AT.y)
	var k := clampf(t / 2.4, 0.0, 1.0)
	var on := kp + Vector3(-2.65, 2.0, -2.3)
	if _a.has("kr"):
		on = (_a["kr"].body.eye_points()[1] as Vector3) + Vector3(0.0, -0.4, 0.25)
	_a["on"] = (_a.get("on", on) as Vector3).lerp(on, 1.0 - exp(-6.0 / fps))
	shoot(kp + Vector3(-9.2, 3.3, -0.2).lerp(Vector3(-8.3, 3.2, -0.6), k), _a["on"], lerpf(lerpf(42.0, 39.0, k), 62.0, smoothstep(1.3, 1.75, t)))

func _coming(t: float) -> void:
	if at(-EYES_FROM, t, "rise"):
		main.story.raise_kraken()
		_a["kr"] = main.story.kraken
		if _a["kr"]._bar != null:
			_a["kr"]._bar.visible = false

func _setup_t_rise() -> void:
	_setup_rise()
func _direct_t_rise(t: float) -> void:
	_direct_rise(t)
	# (The searchlight by the camera is turned on it too: its beam would be all there is.)
	for sl: Searchlight in main.camp.searchlights:
		sl._cone.visible = sl._cone.visible and sl.global_position.distance_to(cam.global_position) > 12.0
	var k := t / 4.6
	shoot(mix(Vector3(53.0, 6.4, 10.4), Vector3(54.6, 5.4, 9.6), k), mix(Vector3(68.5, 3.0, 3.6), Vector3(68.5, 4.6, 3.6), k), 56.0)

func _setup_t_blind() -> void:
	_setup_blind()
func _direct_t_blind(t: float) -> void:
	_direct_blind(t)
	var e := eyes_mid(_a["kr"])
	var k := t / 4.4
	shoot(mix(Vector3(5.8, 6.6, 10.2), Vector3(7.0, 6.1, 8.8), k), e + mix(Vector3(-1.4, 2.4, 0.0), Vector3(-1.0, 3.0, 0.0), k), 62.0)
