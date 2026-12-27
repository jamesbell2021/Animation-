class_name SeaFinds
extends Node
## What can be found on the crossing (the Escape): three small things adrift in the
## Mary Ann's way, each going by once, and the Guiding Star. Something adrift is hooked
## aboard if she passes close to it, or by whoever's at the rail on that side ([E]).
## There's word of each a few seconds before.

## Where on the crossing (0 to 1) the three go by, clear of the times things come over the
## side all round, and where the Guiding Star comes up.
const AT := [0.15, 0.62, 0.71]
const STAR_AT := 0.345
## How far out across the channel they lie (m).
const NEAR := 3.9
const FAR := 5.8
## Hooked aboard by itself when her side passes this near (m), and from the rail this far.
const HOOKED := 1.5
const REACH := 1.6

var escape: Node
var star: GhostBoat
var adrift: Array = []
var _next := 0
var _which: Array = []

func _ready() -> void:
	name = "SeaFinds"
	for id: String in Finds.ids_at("sea"):
		if id != "star_sea" and not Finds.has(id):
			_which.append(id)
	_which.shuffle()
	# (With one or two left, they may be at any of the three places.)
	while _which.size() < AT.size():
		_which.insert(randi() % (_which.size() + 1), "")

func step(delta: float, k: float) -> void:
	var travelled: float = escape.get("travelled")
	var ahead: float = float(escape.get("SPAWN_AHEAD")) / float(escape.get("distance"))
	if _next < AT.size() and k + ahead >= AT[_next]:
		if String(_which[_next]) != "":
			_set_adrift(_which[_next], travelled + float(escape.get("SPAWN_AHEAD")))
		_next += 1
	for d: Dictionary in adrift.duplicate():
		_drift(d, delta)
	if star == null and k >= STAR_AT and k < STAR_AT + 0.1:
		star = GhostBoat.new()
		star.escape = escape
		(escape.get("world") as Node3D).add_child(star)
	if star != null and is_instance_valid(star):
		star.step(delta)
		if star.done:
			star.queue_free()
			star = null

## While the Guiding Star's by, nothing else comes at them.
func hush() -> bool:
	return star != null and is_instance_valid(star) and star.hush()

## Where across the channel whoever's steering for them should go (NAN: nowhere special):
## they hold on beside the Guiding Star, and with somebody leaning out at the rail on the
## side something's on, they put her in close to it.
func helm_wants() -> float:
	var channel: float = escape.get("CHANNEL")
	if star != null and is_instance_valid(star) and star.alongside():
		return -(channel - 0.35) if _leaning(-1.0) else float(escape.get("lateral"))
	for d: Dictionary in adrift:
		var x: float = float(d["x"]) - float(escape.get("travelled"))
		var z: float = float(d["z"]) - float(escape.get("lateral"))
		if x > -3.0 and x < 24.0 and _leaning(signf(z)):
			return clampf(float(d["z"]) - signf(z) * (EscapeMap.HALF_BEAM + 0.9), -channel, channel)
	return NAN

# Somebody playing at the rail on that side.
func _leaning(side: float) -> bool:
	for p in get_tree().get_nodes_in_group("player"):
		if p is Node3D and p.get("ai") != true and p.get("downed") != true and p.global_position.z * side > 0.8:
			return true
	return false

## Where the sea's own light is stirred, for the sea's shader (escape_sea.gdshader): x and z
## as the boat sees them, how wide, how much.
func fires() -> PackedVector4Array:
	var out := PackedVector4Array()
	for d: Dictionary in adrift:
		if out.size() < 2:
			out.append(Vector4(float(d["x"]) - float(escape.get("travelled")), float(d["z"]) - float(escape.get("lateral")), 2.6, 1.0))
	while out.size() < 2:
		out.append(Vector4.ZERO)
	return out

func _set_adrift(id: String, x: float) -> void:
	# Clear water about it.
	for r: Dictionary in escape.get("rocks"):
		x = maxf(x, float(r["x"]) + 7.0) if absf(float(r["x"]) - x) < 7.0 else x
	escape.set("_next_hazard", maxf(float(escape.get("_next_hazard")), x + 11.0))
	var z := randf_range(NEAR, FAR) * (1.0 if randf() < 0.5 else -1.0)
	var n := Node3D.new()
	n.position = Vector3(x, Terrain.SEA_LEVEL, z)
	(escape.get("world") as Node3D).add_child(n)
	var f := Find.lay(n, id, Vector3(0.0, 0.02, 0.0), randf() * TAU)
	if f == null:
		n.queue_free()
		return
	f.reach = REACH
	# What it's come this far on: bits of somebody's boat, net floats, and the sea's own
	# light where they stir it.
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	_wreckage(n, rng)
	var l := OmniLight3D.new()
	l.light_color = Color(0.45, 1.0, 0.88)
	l.light_energy = 1.1
	l.light_specular = 0.0
	l.omni_range = 3.4
	l.shadow_enabled = false
	l.position = Vector3(0.0, 0.8, 0.0)
	n.add_child(l)
	adrift.append({"id": id, "x": x, "z": z, "node": n, "find": f, "told": false, "t": rng.randf() * 6.0})

static func _wreckage(n: Node3D, rng: RandomNumberGenerator) -> void:
	var k := MeshKit.new()
	var blue := Color(0.20, 0.30, 0.42)
	var bare := Color(0.60, 0.50, 0.38)
	for i in 4:
		var z := -0.36 + 0.24 * float(i)
		var a := rng.randf_range(-0.85, -0.55)
		var b := rng.randf_range(0.50, 0.90)
		k.timber("boards", Vector3(a, -0.035, z), Vector3(b, -0.03, z + rng.randf_range(-0.03, 0.03)), 0.215, 0.045, blue.lerp(bare, rng.randf_range(0.0, 0.55)))
		# Where it broke.
		for j in 3:
			k.timber("boards", Vector3(b - 0.05, -0.035, z - 0.07 + 0.07 * float(j)), Vector3(b + rng.randf_range(0.06, 0.22), -0.03, z - 0.07 + 0.07 * float(j)), 0.05, 0.03, bare)
	for x: float in [-0.40, 0.34]:
		k.timber("beam", Vector3(x, -0.09, -0.50), Vector3(x + 0.05, -0.09, 0.50), 0.09, 0.06, bare.darkened(0.3))
	# Cork floats on a scrap of the net's head rope, trailing.
	var prev := Vector3(-0.75, 0.0, 0.30)
	for i in 7:
		var a := 2.6 + 0.26 * float(i) + rng.randf_range(-0.1, 0.1)
		var at := Vector3(cos(a) * 1.0 - 0.15, 0.0, sin(a) * 1.05 + 0.25 * float(i % 2))
		k.rod("rope", prev, at, 0.012, Color(0.42, 0.36, 0.24), 6)
		k.cyl("cloth", 0.075, 0.075, 0.09, at, Color(0.62, 0.33, 0.13).darkened(0.25 * rng.randf()), 12, Basis(Vector3.UP, a) * Basis(Vector3.BACK, PI * 0.5))
		prev = at
	# A little weed.
	for i in 9:
		var a := rng.randf() * TAU
		var from := Vector3(cos(a) * 0.55, 0.0, sin(a) * 0.45)
		var bend := from * 1.35 + Vector3(rng.randf_range(-0.12, 0.12), 0.0, rng.randf_range(-0.12, 0.12))
		var tip := bend * 1.3 + Vector3(rng.randf_range(-0.2, 0.2), -0.02, rng.randf_range(-0.2, 0.2))
		var col := Color(0.25, 0.20, 0.07).lerp(Color(0.13, 0.20, 0.08), rng.randf())
		k.timber("cloth", from, bend, 0.06, 0.008, col, Vector3.UP, 0.0)
		k.timber("cloth", bend, tip, 0.04, 0.008, col, Vector3.UP, 0.0)
	k.finish(n)

func _drift(d: Dictionary, delta: float) -> void:
	var n: Node3D = d["node"]
	var f = d["find"]
	var x: float = float(d["x"]) - float(escape.get("travelled"))
	var z: float = float(d["z"]) - float(escape.get("lateral"))
	d["t"] = float(d["t"]) + delta
	var h: float = escape.call("sea_height", x, z)
	var hx: float = escape.call("sea_height", x + 0.5, z)
	var hz: float = escape.call("sea_height", x, z + 0.5)
	n.position.y = Terrain.SEA_LEVEL + h + 0.05
	n.basis = Basis(Vector3.BACK, clampf((hx - h) * 1.6, -0.6, 0.6)) * Basis(Vector3.RIGHT, clampf((h - hz) * 1.6, -0.6, 0.6)) * Basis(Vector3.UP, 0.25 * sin(float(d["t"]) * 0.7))
	var there: bool = is_instance_valid(f) and not f.taken
	if there and not bool(d["told"]) and x < 27.0:
		d["told"] = true
		Events.message.emit("Something in the water, to %s." % ("starboard" if z > 0.0 else "port"))
		Audio.ambient_sfx("find_near", Vector3(minf(x, 14.0), Terrain.SEA_LEVEL, z), 3.0, 0.02)
	if there and x < EscapeMap.BOW_X and x > EscapeMap.STERN_X and EscapeMap.hull_gap(Vector3(x, 0.0, z)) < HOOKED:
		# Close by her side: a boathook over the rail, and it's aboard.
		f.take(_nearest_to(n.global_position))
	if x < -24.0 or not there and float(d["x"]) - float(escape.get("travelled")) < -8.0:
		adrift.erase(d)
		n.queue_free()

func _nearest_to(at: Vector3) -> Node:
	var best: Node = null
	var d := INF
	for p in get_tree().get_nodes_in_group("player"):
		if p is Node3D and p.get("ai") != true and Geo.flat_dist(p.global_position, at) < d:
			d = Geo.flat_dist(p.global_position, at)
			best = p
	return best
