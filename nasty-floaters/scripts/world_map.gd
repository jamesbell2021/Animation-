class_name WorldMap
extends RefCounted
## The sea's layout: two ports at the far ends and islands in between. Built from a seed the host
## shares, so every machine generates the same map and only the seed crosses the network.

const PORT_NAMES := ["Port Grub", "Scurvy Cove"]
## Each port's land is a big circle centred just off the map edge.
const PORT_LAND_RADIUS := 150.0
const PORT_LAND_OFFSET := -40.0

var map_seed := 0
## Each island: {"pos": Vector2, "r": float, "seed": int}
var islands: Array[Dictionary] = []
## Dock points (where ships load and unload), index 0 = west, 1 = east.
var docks: Array[Vector2] = []
var port_land: Array[Vector2] = []


func generate(seed_value: int) -> void:
	map_seed = seed_value
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var mid := C.MAP_H * 0.5
	docks = [Vector2(175, mid), Vector2(C.MAP_W - 175, mid)]
	port_land = [Vector2(PORT_LAND_OFFSET, mid), Vector2(C.MAP_W - PORT_LAND_OFFSET, mid)]
	islands.clear()
	var tries := 0
	while islands.size() < C.ISLAND_COUNT and tries < 2000:
		tries += 1
		var r := rng.randf_range(42.0, 112.0)
		var p := Vector2(rng.randf_range(480.0, C.MAP_W - 480.0), rng.randf_range(150.0, C.MAP_H - 150.0))
		var ok := true
		for isl in islands:
			# Leave a channel wide enough for two ships to pass between any two islands.
			if p.distance_to(isl.pos) < r + isl.r + 130.0:
				ok = false
				break
		# Keep a clear lane straight between the ports' mouths so the first trade run is readable,
		# but only near the ports; the middle of the map is where the islands make it interesting.
		for d in docks:
			if p.distance_to(d) < r + C.HARBOR_RADIUS + 160.0:
				ok = false
		if ok:
			islands.append({"pos": p, "r": r, "seed": rng.randi()})


## Pushes a circle out of any land it overlaps. Returns the correction (zero if no contact).
func push_out(p: Vector2, radius: float) -> Vector2:
	var total := Vector2.ZERO
	for isl in islands:
		total += _push_circle(p + total, radius, isl.pos, isl.r * 0.9)
	for lp in port_land:
		total += _push_circle(p + total, radius, lp, PORT_LAND_RADIUS)
	return total


func is_land(p: Vector2) -> bool:
	for isl in islands:
		if p.distance_squared_to(isl.pos) < pow(isl.r * 0.9, 2):
			return true
	for lp in port_land:
		if p.distance_squared_to(lp) < PORT_LAND_RADIUS * PORT_LAND_RADIUS:
			return true
	return false


## Land circles near a point, for bot steering: Array of [centre, radius].
func land_circles() -> Array:
	var out := []
	for isl in islands:
		out.append([isl.pos, isl.r * 0.9])
	for lp in port_land:
		out.append([lp, PORT_LAND_RADIUS])
	return out


func harbor_of(p: Vector2) -> int:
	for i in docks.size():
		if p.distance_to(docks[i]) < C.HARBOR_RADIUS:
			return i
	return -1


## A random spot of open water away from both harbours (for crates and powder kegs).
func random_open_water(rng: RandomNumberGenerator, middle_bias := 0.6) -> Vector2:
	for i in 60:
		var x: float
		if rng.randf() < middle_bias:
			x = rng.randf_range(C.MAP_W * 0.3, C.MAP_W * 0.7)
		else:
			x = rng.randf_range(400.0, C.MAP_W - 400.0)
		var p := Vector2(x, rng.randf_range(80.0, C.MAP_H - 80.0))
		if not is_land(p) and push_out(p, 30.0) == Vector2.ZERO and harbor_of(p) == -1:
			return p
	return Vector2(C.MAP_W * 0.5, 80.0)


func spawn_point(port: int, slot: int) -> Dictionary:
	# Fan the ships out in an arc around the dock, bows facing the open sea.
	var out_dir := 0.0 if port == 0 else PI
	var a := out_dir + (float(slot % 7) - 3.0) * 0.32
	var dist := 45.0 + float(slot / 7) * 34.0
	return {"pos": docks[port] + Vector2.from_angle(a) * dist, "rot": a}


static func _push_circle(p: Vector2, r: float, c: Vector2, cr: float) -> Vector2:
	var d := p - c
	var min_d := r + cr
	var len_sq := d.length_squared()
	if len_sq >= min_d * min_d:
		return Vector2.ZERO
	var l := sqrt(len_sq)
	if l < 0.001:
		return Vector2(min_d, 0)
	return d / l * (min_d - l)
