class_name Generator
extends Structure
## The camp's diesel generator, in its brick house. From dusk to dawn it powers the
## four towers' searchlights and the huts' lights, burning diesel as it goes, faster the
## more it has running. Keepers keep it filled from the jerrycans that wash up on the
## holm's beaches (the oil can, with diesel in the store). Run dry, the camp goes dark.

const FUEL_MAX := 100.0
## Fuel one jerrycan of diesel puts in.
const CAN_UNITS := 35.0
## Fuel a second just running; whatever it powers adds its own draw (set_draw).
const IDLE_DRAW := 0.03
## Research: a governor makes it burn this much of what it did.
const GOVERNOR := 0.67
## Below this the lights it powers flicker and dim.
const LOW := 15.0
const HOUSE := Vector3(2.6, 2.3, 3.2)
const BRICK := Color(0.42, 0.24, 0.18)

var fuel := FUEL_MAX
## Whose generator it is, for what it says ("camp", or "harbour").
var owner_name := "camp"
var running := false
var _draw := {}
var _sound: AudioStreamPlayer3D
var _exhaust: GPUParticles3D
var _warned := false
var _flick := 0.0

func _init() -> void:
	id = "generator"
	max_hp = 120

func _ready() -> void:
	fuel = Run.camp_fuel
	super._ready()
	add_to_group("camp")
	_sound = AudioStreamPlayer3D.new()
	_sound.stream = Audio.stream("generator")
	_sound.bus = "SFX"
	_sound.unit_size = 6.0
	_sound.max_distance = 45.0
	_sound.volume_db = -8.0
	_sound.position = Vector3(0.0, 1.0, 0.0)
	add_child(_sound)
	Cycle.phase_changed.connect(_on_phase)
	_update_running()

func _build() -> void:
	# A squat concrete engine house, board-marked, stained under its sills, with a brick
	# plinth, a corrugated roof on purlins, a riveted iron door on strap hinges, a louvred
	# vent and its exhaust up through the roof in a rain collar.
	var k := MeshKit.new()
	var hx := HOUSE.x * 0.5
	var hz := HOUSE.z * 0.5
	k.box("concrete", HOUSE, Vector3(0.0, HOUSE.y * 0.5, 0.0))
	k.bevelled("brick", Vector3(HOUSE.x + 0.12, 0.42, HOUSE.z + 0.12), Vector3(0.0, 0.05, 0.0), Color(0.6, 0.7, 0.72), Basis.IDENTITY, 0.02)
	k.bevelled("concrete", Vector3(HOUSE.x + 0.1, 0.14, HOUSE.z + 0.1), Vector3(0.0, HOUSE.y - 0.09, 0.0), Color(0.85, 0.85, 0.83), Basis.IDENTITY, 0.02)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			k.bevelled("concrete", Vector3(0.26, HOUSE.y - 0.1, 0.26), Vector3(sx * (hx - 0.09), HOUSE.y * 0.5, sz * (hz - 0.09)), Color(0.92, 0.92, 0.9), Basis.IDENTITY, 0.02)
	# The roof: sheets on edge purlins, tipped a little to shed the rain.
	var tilt := Basis(Vector3.RIGHT, 0.06)
	for j in 4:
		k.bevelled("beam", Vector3(HOUSE.x + 0.2, 0.09, 0.08), Vector3(0.0, HOUSE.y + 0.03, 0.0) + tilt * Vector3(0.0, 0.0, -hz + 0.1 + (HOUSE.z - 0.2) * float(j) / 3.0), Color(0.38, 0.34, 0.29))
	_sheets(k, Transform3D(tilt, Vector3(0.0, HOUSE.y + 0.09, 0.0)), HOUSE.x + 0.36, HOUSE.z + 0.36)
	# The door, on the side the path comes to.
	var dx := -hx - 0.03
	k.bevelled("concrete", Vector3(0.16, 0.16, 1.4), Vector3(dx - 0.02, 1.95, 0.0), Color(0.9, 0.9, 0.88))
	for sz: float in [-1.0, 1.0]:
		k.bevelled("rust", Vector3(0.08, 1.84, 0.07), Vector3(dx, 0.92, sz * 0.54), Color(0.55, 0.5, 0.5))
		for y: float in [0.45, 1.4]:
			k.box("rust", Vector3(0.025, 0.07, 0.4), Vector3(dx - 0.045, y, sz * 0.28), Color(0.5, 0.45, 0.45))
	k.bevelled("rust", Vector3(0.05, 1.8, 0.98), Vector3(dx - 0.005, 0.92, 0.0), Color(0.75, 0.85, 0.72))
	k.box("paint", Vector3(0.06, 1.76, 0.014), Vector3(dx - 0.008, 0.92, 0.0), Color(0.03, 0.02, 0.02))
	for r in 7:
		for sz: float in [-0.44, -0.06, 0.06, 0.44]:
			k.ball("rust", Vector3(0.016, 0.016, 0.016), Vector3(dx - 0.03, 0.14 + 0.26 * float(r), sz), Color(0.7, 0.6, 0.55), 5, 3)
	k.rod("iron", Vector3(dx - 0.07, 0.85, 0.14), Vector3(dx - 0.07, 1.1, 0.14), 0.014, Color(0.18, 0.16, 0.15), 6)
	k.bevelled("concrete", Vector3(0.5, 0.12, 1.4), Vector3(dx - 0.24, 0.02, 0.0), Color(0.8, 0.8, 0.78), Basis.IDENTITY, 0.02)
	# A yellow board: danger, and the volts.
	k.bevelled("paint", Vector3(0.015, 0.2, 0.28), Vector3(-hx - 0.012, 1.55, 0.95), Color(0.75, 0.62, 0.12), Basis.IDENTITY, 0.004)
	k.poly("paint", PackedVector3Array([Vector3(-hx - 0.022, 1.49, 0.88), Vector3(-hx - 0.022, 1.49, 1.02), Vector3(-hx - 0.022, 1.62, 0.95)]), Color(0.07, 0.06, 0.05), Vector3.LEFT)
	# Louvres on the far side, and one each end.
	_louvres(k, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(hx + 0.02, 1.65, 0.4)), 0.95, 0.5)
	_louvres(k, Transform3D(Basis.IDENTITY, Vector3(0.1, 1.65, hz + 0.02)), 0.8, 0.45)
	_louvres(k, Transform3D(Basis(Vector3.UP, PI), Vector3(0.1, 1.65, -hz - 0.02)), 0.8, 0.45)
	# Its fuel pipe, a filler and a gauge by the door; conduit up to an insulator.
	k.rod("rust", Vector3(-hx - 0.06, 0.1, -1.0), Vector3(-hx - 0.06, 1.0, -1.0), 0.03, Color(0.7, 0.6, 0.55), 8)
	k.cyl("iron", 0.06, 0.06, 0.05, Vector3(-hx - 0.06, 1.02, -1.0), Color(0.5, 0.13, 0.1), 10)
	k.torus("iron", 0.07, 0.012, Vector3(-hx - 0.12, 0.7, -1.0), Color(0.5, 0.13, 0.1), Basis(Vector3.BACK, PI * 0.5), 10, 4)
	k.rod("iron", Vector3(-hx - 0.04, 0.9, 1.35), Vector3(-hx - 0.04, HOUSE.y + 0.35, 1.35), 0.02, Color(0.2, 0.2, 0.2), 6)
	k.cyl("paint", 0.05, 0.035, 0.12, Vector3(-hx - 0.04, HOUSE.y + 0.4, 1.35), Color(0.75, 0.72, 0.64), 8)
	# The exhaust.
	k.cyl("rust", 0.12, 0.12, 1.2, Vector3(0.6, HOUSE.y + 0.6, -0.8), Color(0.75, 0.68, 0.64), 14)
	k.cyl("iron", 0.24, 0.13, 0.12, Vector3(0.6, HOUSE.y + 0.16, -0.8), Color(0.22, 0.21, 0.2), 14)
	k.cyl("iron", 0.135, 0.135, 0.05, Vector3(0.6, HOUSE.y + 1.17, -0.8), Color(0.08, 0.07, 0.07), 14)
	k.finish(self)
	Geo.box_shape(self, HOUSE, Vector3(0.0, HOUSE.y * 0.5, 0.0))

# Corrugated sheets lying in `at` (their ridges down its Z), lapped two and two.
static func _sheets(k: MeshKit, at: Transform3D, w: float, run: float) -> void:
	var n := int(ceil(w / 0.66))
	var sw := w / float(n)
	for i in n:
		var tone := Color.WHITE.darkened(0.12 * float((i * 5) % 3))
		var y := 0.012 * float(i % 2)
		var ridges := 6
		for j in ridges:
			# Real corrugations: each a rise and a fall.
			var x0 := -w * 0.5 + sw * (float(i) + float(j) / float(ridges)) - (0.03 if j == 0 else 0.0)
			var x1 := -w * 0.5 + sw * (float(i) + float(j + 1) / float(ridges)) + (0.03 if j == ridges - 1 else 0.0)
			var xm := (x0 + x1) * 0.5
			var p := func(x: float, yy: float, z: float) -> Vector3: return at * Vector3(x, yy + y, z)
			var hz := run * 0.5
			for half: Array in [[x0, 0.0, xm, 0.03], [xm, 0.03, x1, 0.0]]:
				var uv := PackedVector2Array([Vector2(half[0], run), Vector2(half[2], run), Vector2(half[2], 0.0), Vector2(half[0], 0.0)])
				k.quad("tin", p.call(half[0], half[1], hz), p.call(half[2], half[3], hz), p.call(half[2], half[3], -hz), p.call(half[0], half[1], -hz), tone, uv)
				k.quad("tin", p.call(half[2], half[3], hz), p.call(half[0], half[1], hz), p.call(half[0], half[1], -hz), p.call(half[2], half[3], -hz), tone.darkened(0.4), PackedVector2Array([uv[1], uv[0], uv[3], uv[2]]))

# A framed vent of sloping iron slats, facing its own +Z.
static func _louvres(k: MeshKit, at: Transform3D, w: float, h: float) -> void:
	var was := k.xf
	k.xf = was * at
	var c := Color(0.62, 0.56, 0.52)
	k.box("paint", Vector3(w, h, 0.02), Vector3.ZERO, Color(0.025, 0.02, 0.02))
	for s: float in [-1.0, 1.0]:
		k.bevelled("rust", Vector3(0.05, h + 0.1, 0.07), Vector3(s * w * 0.5, 0.0, 0.02), c)
		k.bevelled("rust", Vector3(w + 0.1, 0.05, 0.07), Vector3(0.0, s * h * 0.5, 0.02), c)
	var n := int(h / 0.075)
	for i in n:
		k.box("rust", Vector3(w - 0.04, 0.012, 0.08), Vector3(0.0, -h * 0.5 + h * (float(i) + 0.5) / float(n), 0.03), c.darkened(0.1), Basis(Vector3.RIGHT, 0.7))
	k.xf = was

func display_name() -> String:
	return "the generator"

func smoke_point() -> Vector3:
	return Vector3(0.6, HOUSE.y + 1.2, -0.8)

# To its walls, not its middle: creatures reach it, and keepers mend it, from outside.
func surface_distance(p: Vector3) -> float:
	var local := to_local(p)
	var dx := maxf(0.0, absf(local.x) - HOUSE.x * 0.5)
	var dz := maxf(0.0, absf(local.z) - HOUSE.z * 0.5)
	return Vector2(dx, dz).length()

func repair_cost() -> Dictionary:
	return scrap_or_wood()

## Wrecked to running in two mends.
func repair_amount() -> int:
	return Balance.MEND_GENERATOR

## Something it powers, drawing this much fuel a second (0 stops the draw).
func set_draw(who: Object, per_s: float) -> void:
	if per_s <= 0.0:
		_draw.erase(who)
	else:
		_draw[who] = per_s

## True while it's running: the camp has light.
func has_power() -> bool:
	return running

## How bright what it powers burns: full, or flickering as it runs low on fuel.
func power_level() -> float:
	if not running:
		return 0.0
	if fuel >= LOW:
		return 1.0
	return clampf(0.55 + 0.3 * sin(_flick * 23.0) * sin(_flick * 7.0) + randf_range(-0.15, 0.15), 0.2, 1.0)

func draw_total() -> float:
	var total := IDLE_DRAW
	for k in _draw.keys():
		if is_instance_valid(k):
			total += float(_draw[k])
	if Research.has("governor"):
		total *= GOVERNOR
	return total

func _on_phase(_p: int) -> void:
	_warned = false
	_update_running()

func _night() -> bool:
	return Cycle.phase == Cycle.Phase.DUSK or Cycle.phase == Cycle.Phase.NIGHT

func _update_running() -> void:
	if Net.is_client() and Net.playing():
		return
	_set_running(Run.active and _night() and fuel > 0.0 and not is_destroyed())

## A LAN client: running and fuel as the host has them.
func net_apply(f: float, run: bool) -> void:
	fuel = f
	_set_running(run)

func _set_running(want: bool) -> void:
	if want == running:
		return
	running = want
	if not is_inside_tree():
		return
	if running:
		_sound.play()
		Audio.sfx("ignite", global_position, -10.0, 0.05)
		if _exhaust == null:
			_exhaust = FX.smoke(self, to_global(Vector3(0.6, HOUSE.y + 1.25, -0.8)), Color(0.17, 0.17, 0.18, 0.75),
				24, 2.6, Vector3(0.1, 1.0, 0.05).normalized(), 9.0, 0.9, 1.5, 0.12, 0.3, 0.62, true)
	else:
		_sound.stop()
		_draw.clear()
		if _exhaust != null:
			_exhaust.queue_free()
			_exhaust = null

func _physics_process(delta: float) -> void:
	_flick += delta
	if Net.is_client() and Net.playing():
		return
	if not running:
		if Run.active and _night() and fuel > 0.0 and not is_destroyed():
			_update_running()
		return
	fuel = maxf(0.0, fuel - draw_total() * delta)
	Run.camp_fuel = fuel
	if fuel < LOW and not _warned:
		_warned = true
		Events.message.emit("The %s's generator is running low on diesel." % owner_name)
	if fuel <= 0.0:
		Events.message.emit("The generator has run dry: the %s is dark." % owner_name)
		_update_running()
	elif is_destroyed():
		_update_running()

func _can_fill() -> bool:
	return Stock.get_amount("diesel") > 0 and fuel <= FUEL_MAX - CAN_UNITS * 0.5

func work_kind() -> String:
	if is_damaged() and Stock.can_afford(repair_cost()):
		return "hammer"
	if not is_destroyed() and _can_fill():
		return "can"
	return ""

func interact_prompt() -> String:
	if is_damaged():
		return super.interact_prompt()
	if _can_fill():
		return "[E] Fill the generator: 1 diesel  (%d%%)" % roundi(fuel)
	return ""

func interact(player: Node) -> bool:
	if is_damaged() and (Stock.can_afford(repair_cost()) or not _can_fill()):
		return super.interact(player)
	if _can_fill() and Stock.spend({"diesel": 1}):
		fuel = minf(FUEL_MAX, fuel + CAN_UNITS)
		Run.camp_fuel = fuel
		Events.did.emit("generator", player)
		Audio.sfx("refuel", global_position, -2.0)
		Events.message.emit("Generator filled  (%d%%)" % roundi(fuel))
		_update_running()
		return true
	return false

## Fill it straight from the store (a helper at day's end, tests).
func top_up() -> bool:
	if _can_fill() and Stock.spend({"diesel": 1}):
		fuel = minf(FUEL_MAX, fuel + CAN_UNITS)
		Run.camp_fuel = fuel
		_update_running()
		return true
	return false
