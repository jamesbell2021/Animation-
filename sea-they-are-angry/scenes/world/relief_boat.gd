class_name ReliefBoat
extends Node3D
## The relief boat that ends Chapter One (Rescue): the Mary Ann, a little Kirkhaven
## motor drifter in black and red lead, smoke from her funnel. She steams in from the
## south-east at dawn, lies off the east beach with a plank run out to the shingle, waits
## while the keepers come aboard ([E] at the plank; the helpers make their own way), then
## turns for the mainland and the next chapter.

signal arrived
signal departed

const NAME := "MARY ANN"
const LEN := 7.6
const BEAM := 2.5
const ARRIVE_TIME := 14.0
const DEPART_TIME := 14.0
## How far off the waterline she lies, and the plank's reach.
const STANDOFF := 3.6
const BOARD_RANGE := 1.8
const HULL := Color(0.09, 0.09, 0.1)
const RED_LEAD := Color(0.45, 0.13, 0.09)

## Where the keepers come aboard: the plank's end on the beach.
var shore := Vector3.ZERO
## Where she lies, off the beach.
var mooring := Vector3.ZERO
var waiting := false
var aboard: Array = []
var _t := 0.0
var _plank: Node3D
var _smoke: GPUParticles3D
var _wake_t := 0.0
var _moving := false
var _heading := 0.0
## Built for the Escape (scenes/escape/): a narrower wheelhouse with the funnel through
## its roof, and the fore deck clear of the fish boxes and the hatch, so there is room to
## fight round it. Set before she is added to the tree.
var escape_fit := false

func _ready() -> void:
	_build()
	_plank.visible = false

## How the air goes by her (m/s, in her own frame): it takes her smoke, and lays it over.
## For where it's the sea that moves (the Escape); under way anywhere else she leaves her
## smoke behind her.
func air(by: Vector3) -> void:
	if _smoke == null:
		return
	var pm := _smoke.process_material as ParticleProcessMaterial
	var v := by * 0.3 + Vector3(0.0, 2.3, 0.0)
	pm.direction = v.normalized()
	pm.initial_velocity_min = v.length() * 0.9
	pm.initial_velocity_max = v.length() * 1.1
	pm.gravity = by * 0.75 + Vector3(0.0, -0.25, 0.0)

## Where she'll lie for this beach (Terrain.BEACHES index): the waterline, and off it.
static func berth(beach: int) -> Array:
	var shore_at := Terrain.beach_point(beach, 0.0)
	for k in 60:
		var p := Terrain.beach_point(beach, float(k) / 60.0)
		if p.y > Terrain.SEA_LEVEL + 0.08:
			shore_at = p
			break
	var up := Terrain.beach_point(beach, 1.0) - Terrain.beach_point(beach, 0.0)
	up.y = 0.0
	up = up.normalized()
	var moor := shore_at - up * STANDOFF
	moor.y = Terrain.SEA_LEVEL
	return [shore_at, moor]

## In from the south-east to her berth.
func arrive(p_shore: Vector3, p_mooring: Vector3) -> void:
	shore = p_shore
	mooring = p_mooring
	var from := mooring + Vector3(26.0, 0.0, 46.0)
	global_position = from
	_face(mooring - from)
	_moving = true
	var tw := create_tween()
	tw.tween_property(self, "global_position", mooring, ARRIVE_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	# Round she comes at the end, broadside to the beach, the plank run out.
	var side := shore - mooring
	tw.parallel().tween_method(_turn_to.bind(_heading, atan2(-side.x, -side.z)), 0.0, 1.0, ARRIVE_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(_on_arrived)
	Audio.sfx("foghorn", global_position, 2.0, 0.0)

## Lying at a berth already (Kirkhaven's pier), plank in, nobody boarding yet.
func lie_at(p_shore: Vector3, p_mooring: Vector3) -> void:
	shore = p_shore
	mooring = p_mooring
	global_position = mooring
	var side := shore - mooring
	_heading = atan2(-side.x, -side.z)
	rotation.y = _heading

## Run the plank out: keepers can go aboard.
func open_plank() -> void:
	if waiting:
		return
	_on_arrived()

func _on_arrived() -> void:
	_moving = false
	waiting = true
	_plank.visible = true
	_lay_plank()
	add_to_group("interactable")
	arrived.emit()
	Audio.sfx("foghorn_short", global_position, 0.0, 0.0)

func _turn_to(k: float, a: float, b: float) -> void:
	_heading = lerp_angle(a, b, k)
	rotation.y = _heading

# Bow (her local +X) along d.
func _face(d: Vector3) -> void:
	_heading = atan2(-d.z, d.x)
	rotation.y = _heading

## A keeper steps aboard.
func take_aboard(k: Node) -> void:
	if aboard.has(k):
		return
	aboard.append(k)
	k.board(self)
	Audio.sfx("creak", shore, -2.0, 0.1)
	Events.message.emit("%s is aboard the %s." % [k.keeper_name(), NAME.capitalize()])

## Away to the mainland, everyone aboard.
func depart() -> void:
	waiting = false
	remove_from_group("interactable")
	_plank.visible = false
	_moving = true
	var to := mooring + Vector3(10.0, 0.0, 70.0)
	var tw := create_tween()
	tw.tween_method(_turn_to.bind(_heading, atan2(-(to - mooring).z, (to - mooring).x)), 0.0, 1.0, 3.0)
	tw.tween_property(self, "global_position", to, DEPART_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void: departed.emit())
	Audio.sfx("foghorn", global_position, 2.0, 0.0)

# ---- a keeper at the plank ----

func surface_distance(p: Vector3) -> float:
	return Geo.flat_dist(p, shore) if waiting else INF

func interact_prompt() -> String:
	return "[E] Go aboard the %s" % NAME.capitalize() if waiting else ""

func interact(player: Node) -> bool:
	if not waiting or not player.has_method("board"):
		return false
	take_aboard(player)
	return true

func _process(delta: float) -> void:
	_t += delta
	# Riding the swell: a slow roll and pitch, more in a sea.
	var sea := 1.0 + Weather.wind_now.length() * 0.15
	var at := global_position
	rotation.x = sin(_t * 0.9) * 0.02 * sea
	rotation.z = sin(_t * 0.7 + 1.3) * 0.03 * sea + (SeaWaves.height(at.x + 1.5, at.z) - SeaWaves.height(at.x - 1.5, at.z)) * 0.2
	# (She's long: the short waves pass under her.)
	position.y = Terrain.SEA_LEVEL + SeaWaves.height(at.x, at.z) * 0.6 - 0.25
	if _moving:
		_wake_t -= delta
		if _wake_t <= 0.0:
			_wake_t = 0.25
			var stern := global_transform * Vector3(-LEN * 0.5, 0.0, 0.0)
			FX.splash(get_parent(), Vector3(stern.x, Terrain.SEA_LEVEL, stern.z), 0.35)
	if _plank.visible:
		_lay_plank()

# The plank from her rail to the shingle.
func _lay_plank() -> void:
	var a := global_transform * Vector3(0.0, 1.0, -BEAM * 0.5)
	var b := shore + Vector3(0.0, 0.1, 0.0)
	_plank.global_position = (a + b) * 0.5
	_plank.look_at(b, Vector3.UP)
	_plank.scale = Vector3(1.0, 1.0, a.distance_to(b))

# ---- her looks: along local +X bow to stern -X, port -Z ----

func _build() -> void:
	# One mesh for each material (BoatKit, HarbourProps.Batch): a carvel hull with a
	# cruiser stern, black over red lead with a white strake and rail; then her gear.
	var b := HarbourProps.Batch.new()
	var deck_y := 1.01
	var white := Color(0.82, 0.8, 0.74)
	var info := BoatKit.hull(b, {"aft": -4.4, "fore": 4.3, "half": BEAM * 0.5, "deck": deck_y, "wl": 0.25, "keel": -0.5,
		"sheer": 1.46, "sheer_bow": 1.98, "sheer_stern": 1.62, "bow_from": 1.7, "bow_pow": 3.0, "stern_from": -3.15, "rake": 0.2,
		"bottom": RED_LEAD, "boot": white, "topside": HULL, "strake": white, "rail": Color(0.33, 0.2, 0.12), "rub": white, "inside": Color(0.36, 0.42, 0.44),
		"deck_tint": Color(0.52, 0.48, 0.41), "stations": 26})
	# The wheelhouse aft of midships, her lamp burning inside.
	var hw := 1.0 if escape_fit else 1.7
	BoatKit.wheelhouse(b, Vector3(-0.9, deck_y, 0.0), Vector3(1.8, 1.4, hw), Color(0.8, 0.78, 0.7), Color(0.3, 0.2, 0.13), HULL.lightened(0.06), "cabin_glass", 0.0 if escape_fit else 1.0)
	# The funnel: black with a red band. Through the wheelhouse roof for the Escape,
	# else on the engine casing abaft it.
	var fx := -1.3 if escape_fit else -2.1
	var top := 3.4 if escape_fit else 2.9
	if escape_fit:
		BoatKit.funnel(b, Vector3(fx, deck_y + 1.48, 0.0), top - deck_y - 1.48, 0.26, HULL, RED_LEAD)
	else:
		b.box("planking", Vector3(0.9, 0.55, 1.1), Vector3(fx - 0.05, deck_y + 0.275, 0.0), Color(0.8, 0.78, 0.7))
		b.box("paint", Vector3(1.0, 0.04, 1.2), Vector3(fx - 0.05, deck_y + 0.57, 0.0), Color(0.3, 0.2, 0.13))
		BoatKit.funnel(b, Vector3(fx, deck_y + 0.59, 0.0), top - deck_y - 0.59, 0.27, HULL, RED_LEAD)
	# The mast forward with her derrick, and her lights.
	BoatKit.mast(b, Vector3(1.8, deck_y, 0.0), 4.15, BoatKit.half_at(info, 1.8), 0.0 if escape_fit else 1.7, false, BoatKit.sheer_at(info, 1.8) - deck_y)
	b.rod("iron", Vector3(1.8, deck_y + 4.0, 0.0), Vector3(4.6, BoatKit.sheer_at(info, 4.3) + 0.12, 0.0), 0.01, HarbourProps.IRON, 3)
	b.rod("iron", Vector3(1.8, deck_y + 4.0, 0.0), Vector3(-0.2, deck_y + 1.5, 0.0), 0.01, HarbourProps.IRON, 3)
	for sz: float in [-1.0, 1.0]:
		BoatKit.sidelight(b, Vector3(-0.25, deck_y + 1.2, sz * (hw * 0.5 + 0.08)), sz)
		BoatKit.lifebelt(b, Vector3(-0.9, deck_y + 0.42, sz * hw * 0.5), sz)
		for fender_x: float in [-2.6, -0.9, 0.8, 2.3]:
			BoatKit.fender(b, Vector3(fender_x, deck_y - 0.2, sz * BoatKit.rail_at(info, fender_x)), sz, BoatKit.sheer_at(info, fender_x))
		BoatKit.bitts(b, Vector3(-3.75, deck_y, sz * 0.55), false)
	BoatKit.bitts(b, Vector3(3.5, deck_y, 0.0))
	# An anchor catted on the bow, its chain down through the rail.
	b.rod("iron", Vector3(3.7, deck_y + 0.06, 0.3), Vector3(3.2, deck_y + 0.06, 0.3), 0.03, HarbourProps.IRON.lerp(Look.RUST, 0.4), 5)
	b.rod("iron", Vector3(3.25, deck_y + 0.06, 0.08), Vector3(3.25, deck_y + 0.06, 0.52), 0.025, HarbourProps.IRON.lerp(Look.RUST, 0.4), 5)
	b.rod("iron", Vector3(3.68, deck_y + 0.06, 0.12), Vector3(3.68, deck_y + 0.06, 0.48), 0.02, HarbourProps.IRON.lerp(Look.RUST, 0.4), 4)
	b.torus("paint", 0.26, 0.05, Vector3(2.3 if escape_fit else 2.1, deck_y + 0.05, -0.55), BoatKit.ROPE, Basis.IDENTITY, 10, 5)
	if not escape_fit:
		# Fish boxes stacked forward, a hatch, a winch for the trawl warps.
		var rng := RandomNumberGenerator.new()
		rng.seed = 47
		BoatKit.boxes(b, Vector3(1.15, deck_y, 0.5), 3, rng)
		BoatKit.boxes(b, Vector3(1.2, deck_y, -0.45), 1, rng)
		BoatKit.hatch(b, Vector3(0.45, deck_y, 0.0), Vector3(0.8, 0.2, 0.9))
		BoatKit.winch(b, Vector3(2.75, deck_y, 0.0))
	var mats := {"cabin_glass": BoatKit.cabin_glass(1.2)}
	if escape_fit:
		mats["deck"] = BoatKit.wet_deck_mat()
	b.build(self, mats)
	var masthead := OmniLight3D.new()
	masthead.light_color = Color(1.0, 0.95, 0.8)
	masthead.light_energy = 1.4
	masthead.omni_range = 6.0
	masthead.position = Vector3(1.8, 5.1, 0.0)
	add_child(masthead)
	Look.glint(self, Vector3(1.8, 5.2, 0.0), Color(1.0, 0.95, 0.8), 0.35)
	Look.glint(self, Vector3(-0.2, deck_y + 1.2, -hw * 0.5 - 0.14), Color(1.0, 0.15, 0.1), 0.25)
	Look.glint(self, Vector3(-0.2, deck_y + 1.2, hw * 0.5 + 0.14), Color(0.15, 1.0, 0.3), 0.25)
	# Her name on each bow, a letter at a time so that it follows the curve of her side,
	# and her number on the quarter, where the side's flat.
	for sz: float in [-1.0, 1.0]:
		var paint := Color(0.9, 0.88, 0.8)
		var x := 2.05 if sz > 0.0 else 3.85
		for ch in NAME:
			var w := 0.12 if ch == " " else (0.27 if ch == "M" else 0.23)
			var mid := x + sz * w * 0.5
			x += sz * w
			if ch == " ":
				continue
			_on_side(info, HarbourProps.lettering(ch, 0.6, 0.27, paint, false), mid, sz, deck_y + 0.3)
		_on_side(info, HarbourProps.lettering("KVN 47", 1.2, 0.2, paint, false), -2.75, sz, deck_y + 0.26)
	var label := Label3D.new()
	label.text = NAME + "\nKIRKHAVEN"
	label.font_size = 40
	label.pixel_size = 0.004
	label.modulate = Color(0.85, 0.8, 0.6)
	label.outline_size = 0
	label.shaded = true
	label.position = Vector3(-4.43, 1.3, 0.0)
	label.rotation.y = -PI * 0.5
	add_child(label)
	_smoke = FX.funnel_smoke(self, to_global(Vector3(fx, top + 0.1, 0.0)))
	# The plank (laid when she's in).
	_plank = Node3D.new()
	add_child(_plank)
	var board := Geo.box(_plank, Vector3(0.5, 0.06, 1.0), Color.WHITE, Vector3.ZERO)
	board.material_override = Look.wood(Color(0.45, 0.4, 0.32), 0.6)

# Paint a piece of lettering on her side at x, `y` up at its middle, lying to her planking.
func _on_side(info: Dictionary, l: Label3D, x: float, sz: float, y: float) -> void:
	var side := func(at: float) -> Vector3: return Vector3(at, y + 0.12 * maxf(0.0, at - 2.0), sz * _planking(info, at, y))
	var p: Vector3 = side.call(x)
	var along: Vector3 = ((side.call(x + 0.1) as Vector3) - (side.call(x - 0.1) as Vector3)).normalized() * sz
	var out := along.cross(Vector3.UP).normalized()
	l.transform = Transform3D(Basis(along, out.cross(along), out), p + out * 0.02)
	add_child(l)

# How far out her planking is at a place on her side: between the deck's edge and the rail.
func _planking(info: Dictionary, x: float, y: float) -> float:
	var rows: Array = info["rows"]
	for i in rows.size() - 1:
		var a: PackedVector3Array = rows[i]
		var b: PackedVector3Array = rows[i + 1]
		if x <= b[6].x:
			var w := PackedFloat32Array()
			for r: PackedVector3Array in [a, b]:
				w.append(lerpf(r[5].z, r[6].z, clampf((y - r[5].y) / maxf(r[6].y - r[5].y, 0.01), 0.0, 1.0)))
			return lerpf(w[0], w[1], clampf((x - a[6].x) / maxf(b[6].x - a[6].x, 0.001), 0.0, 1.0))
	return BEAM * 0.5
