class_name BoatKit
extends RefCounted
## How the game's working boats are built (the Mary Ann, Kirkhaven's inshore boats): a
## carvel hull lofted from stations, with sheer, a raked stem, a cruiser stern or a
## transom, keel and rudder, a rubbing strake, bulwarks with their stanchions and a
## capping rail, and a planked deck; and the deck gear that goes on one (wheelhouse,
## funnel, mast and derrick, winch, hatch, bitts, fenders, lights). All of it is drawn
## into a HarbourProps.Batch, so a boat is one mesh for each material.
##
## A boat is built in her own frame: bow to +X, +Y up, +Z to starboard. (Set the batch's
## `xf` to stand her another way.) Looks only: whatever she is to walk on or bump into is
## her owner's business.

const TILE := 1.4
const DECK_TILE := 1.35
## How thick the bulwark is, under a capping rail a finger's breadth wider each side.
const BULWARK := 0.055
const TIMBER := Color(0.3, 0.26, 0.22)
const TYRE := Color(0.045, 0.045, 0.045)
const ROPE := Color(0.62, 0.52, 0.34)

static var _mats := {}

## Painted planking, tinted by the vertices, laid by the mesh's UVs.
static func hull_mat() -> StandardMaterial3D:
	if not _mats.has("hull"):
		var m := Look.textured("hullpaint", Color(1.1, 1.1, 1.1), 1.0, 0.62, 1.0)
		m.uv1_triplanar = false
		m.uv1_scale = Vector3.ONE
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.metallic_specular = 0.35
		_mats["hull"] = m
	return _mats["hull"]

## Deck planking run fore and aft: scrubbed pine gone grey, damp enough to take a light.
static func deck_mat() -> StandardMaterial3D:
	if not _mats.has("deck"):
		var m := Look.textured("planks", Color(2.4, 2.4, 2.4), 1.0, 0.5, 1.1)
		m.uv1_triplanar = false
		m.uv1_scale = Vector3.ONE
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.metallic_specular = 0.6
		_mats["deck"] = m
	return _mats["deck"]

## Lit cabin glass: the windows of a wheelhouse with the lamp burning inside.
static func cabin_glass(energy: float = 1.3) -> StandardMaterial3D:
	var m := Look.glow_mat(Color(0.95, 0.75, 0.45), energy)
	m.emission = Color(1.0, 0.8, 0.5)
	m.roughness = 0.3
	return m

## The materials a boat's batch wants: pass to Batch.build (add your own to it).
static func mats() -> Dictionary:
	return {"planking": hull_mat(), "deck": deck_mat()}

## The same planking with the sea washing over it: pools that catch the lamps.
static func wet_deck_mat() -> ShaderMaterial:
	if not _mats.has("wet"):
		var dry := deck_mat()
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/wet_deck.gdshader")
		m.set_shader_parameter("planks", dry.albedo_texture)
		m.set_shader_parameter("planks_n", dry.normal_texture)
		m.set_shader_parameter("planks_orh", dry.roughness_texture)
		_mats["wet"] = m
	return _mats["wet"]

# ---- the hull ----

## Draw a hull into `b`. `o` (all optional but the first four):
##   aft, fore      x of her stern and of her stemhead
##   half           half her beam
##   deck           the deck's height (flat: it is walked on)
##   wl, keel       the waterline's height and the keel's (under her origin)
##   sheer, sheer_bow, sheer_stern   the rail's height amidships and at each end
##   bow_from, bow_pow   where she begins to narrow forward, and how bluff she is
##   stern_from     where she begins to round in aft
##   transom        0 for a cruiser stern, else the transom's share of her beam
##   rake           how far the stem leans forward for each metre it rises
##   bottom, boot, topside, strake, rail, rub, inside, deck_tint   her paint (rail: the
##                  capping rail; rub: the rubbing strake, the rail's colour if not given)
## Returns what was built, for her gear to be set by: see half_at() and sheer_at().
static func hull(b: HarbourProps.Batch, o: Dictionary) -> Dictionary:
	var aft: float = o["aft"]
	var fore: float = o["fore"]
	var half: float = o["half"]
	var deck: float = o["deck"]
	var wl: float = o.get("wl", 0.25)
	var keel: float = o.get("keel", -0.5)
	var sheer: float = o.get("sheer", deck + 0.45)
	var sheer_bow: float = o.get("sheer_bow", sheer + 0.5)
	var sheer_stern: float = o.get("sheer_stern", sheer + 0.15)
	var bow_from: float = o.get("bow_from", lerpf(aft, fore, 0.62))
	var bow_pow: float = o.get("bow_pow", 2.6)
	var stern_from: float = o.get("stern_from", lerpf(aft, fore, 0.14))
	var transom: float = o.get("transom", 0.0)
	var rake: float = o.get("rake", 0.22)
	var bottom: Color = o.get("bottom", Color(0.4, 0.12, 0.09))
	var boot: Color = o.get("boot", Color(0.85, 0.83, 0.76))
	var topside: Color = o.get("topside", Color(0.1, 0.1, 0.11))
	var strake: Color = o.get("strake", Color(0.84, 0.82, 0.74))
	var rail: Color = o.get("rail", strake)
	var rub: Color = o.get("rub", rail)
	var inside: Color = o.get("inside", Color(0.5, 0.52, 0.5))
	var deck_tint: Color = o.get("deck_tint", Color(0.5, 0.47, 0.41))
	var n: int = o.get("stations", 22)
	var mid := (aft + fore) * 0.5
	var weed := bottom.lerp(Color(0.16, 0.2, 0.1), 0.6)
	var bands := [bottom.darkened(0.25), weed, boot, topside, strake, topside]
	var xs := PackedFloat32Array()
	var deck_half := PackedFloat32Array()
	var sheers := PackedFloat32Array()
	var rail_half := PackedFloat32Array()
	var rows: Array[PackedVector3Array] = []
	var girth: Array[PackedFloat32Array] = []
	var inner: Array[Vector3] = []
	for i in n + 1:
		var t := float(i) / float(n)
		var x := lerpf(aft, fore, 0.5 - 0.5 * cos(PI * t))
		# Her breadth at the rail here, her sheer, her keel, how full her section is.
		var bw := half
		var fw := 0.0
		var aw := 0.0
		if x > bow_from:
			fw = (x - bow_from) / (fore - bow_from)
			bw = half * (1.0 - pow(fw, bow_pow))
		elif x < stern_from:
			aw = (stern_from - x) / (stern_from - aft)
			bw = half * (sqrt(maxf(0.0, 1.0 - aw * aw)) if transom <= 0.0 else 1.0 - (1.0 - transom) * aw * aw)
		var f := maxf(0.0, (x - mid) / (fore - mid))
		var g := maxf(0.0, (mid - x) / (mid - aft))
		var s := sheer + (sheer_bow - sheer) * f * f + (sheer_stern - sheer) * g * g
		var k := keel + (wl + 0.2 - keel) * pow(clampf((x - (fore - (fore - aft) * 0.2)) / ((fore - aft) * 0.2), 0.0, 1.0), 2.2)
		k += ((wl - 0.04 if transom <= 0.0 else wl - 0.2) - keel) * aw * aw
		var full := lerpf(0.62, 1.7, pow(fw, 1.5)) + 0.6 * aw * aw
		var levels := [k, k + (wl - k) * 0.5, wl - 0.03, wl + 0.07, deck - 0.17, deck + 0.02, s]
		var row := PackedVector3Array()
		var gr := PackedFloat32Array()
		var prev := Vector3.ZERO
		for j in levels.size():
			var y := clampf(float(levels[j]), k, s)
			var q := (y - k) / maxf(s - k, 0.001)
			var w := bw * pow(sin(minf(1.0, q / 0.5) * PI * 0.5), full)
			# The stem rakes forward as it rises; a cruiser stern tucks under.
			var lean := rake * (y - wl) * fw * fw - (0.3 if transom <= 0.0 else 0.12) * (y - s) * aw * aw
			var p := Vector3(x + lean, y, w)
			row.append(p)
			gr.append(0.0 if j == 0 else gr[j - 1] + p.distance_to(prev))
			prev = p
		rows.append(row)
		girth.append(gr)
		xs.append(row[6].x)
		sheers.append(s)
		rail_half.append(row[6].z)
		# Where the deck meets her side: inside the planking and the bulwark.
		var q_deck := (deck - k) / maxf(s - k, 0.001)
		var at_deck := bw * pow(sin(minf(1.0, q_deck / 0.5) * PI * 0.5), full)
		var dx := x + rake * (deck - wl) * fw * fw - (0.3 if transom <= 0.0 else 0.12) * (deck - s) * aw * aw
		inner.append(Vector3(dx, deck, maxf(0.0, at_deck - 0.09)))
		deck_half.append(inner[i].z)
	var port := Vector3(1.0, 1.0, -1.0)
	for i in n:
		for j in 6:
			var a := rows[i][j]
			var c := rows[i + 1][j]
			var d := rows[i + 1][j + 1]
			var e := rows[i][j + 1]
			if a.distance_squared_to(e) < 0.000001 and c.distance_squared_to(d) < 0.000001:
				continue
			var col: Color = bands[j]
			var top0 := girth[i][6]
			var top1 := girth[i + 1][6]
			var uv := PackedVector2Array([Vector2(a.x / TILE, (top0 - girth[i][j]) / TILE), Vector2(c.x / TILE, (top1 - girth[i + 1][j]) / TILE),
				Vector2(d.x / TILE, (top1 - girth[i + 1][j + 1]) / TILE), Vector2(e.x / TILE, (top0 - girth[i][j + 1]) / TILE)])
			b.quad("planking", a, c, d, e, col, uv)
			b.quad("planking", c * port, a * port, e * port, d * port, col, PackedVector2Array([uv[1], uv[0], uv[3], uv[2]]))
		# The rubbing strake: a half-round of oak along her side at the deck's level.
		var r0 := rows[i][5] + Vector3(0.0, -0.06, 0.0)
		var r1 := rows[i + 1][5] + Vector3(0.0, -0.06, 0.0)
		var out := Vector3(0.0, 0.0, 0.045)
		var up := Vector3(0.0, 0.085, 0.0)
		for sd: Vector3 in [Vector3.ONE, port]:
			var pts := [r0 * sd, r1 * sd, (r1 + out) * sd, (r0 + out) * sd, (r1 + out + up) * sd, (r0 + out + up) * sd, (r1 + up) * sd, (r0 + up) * sd]
			var flip := sd.z < 0.0
			_q(b, "paint", pts[3], pts[2], pts[4], pts[5], rub.darkened(0.12), flip)
			_q(b, "paint", pts[5], pts[4], pts[6], pts[7], rub.darkened(0.02), flip)
			_q(b, "paint", pts[0], pts[1], pts[2], pts[3], rub.darkened(0.4), flip)
		# The deck, the bulwark's inner face, and the capping rail.
		var d0 := inner[i]
		var d1 := inner[i + 1]
		b.quad("deck", d0, d1, d1 * port, d0 * port, deck_tint, PackedVector2Array([Vector2(d0.z / DECK_TILE, d0.x / DECK_TILE), Vector2(d1.z / DECK_TILE, d1.x / DECK_TILE),
			Vector2(-d1.z / DECK_TILE, d1.x / DECK_TILE), Vector2(-d0.z / DECK_TILE, d0.x / DECK_TILE)]))
		var g0 := rows[i][6] - Vector3(0.0, 0.0, minf(BULWARK, rows[i][6].z))
		var g1 := rows[i + 1][6] - Vector3(0.0, 0.0, minf(BULWARK, rows[i + 1][6].z))
		var cap := Vector3(0.0, 0.045, 0.0)
		var lip := Vector3(0.0, 0.0, 0.02)
		for sd: Vector3 in [Vector3.ONE, port]:
			var flip := sd.z < 0.0
			_q(b, "paint", d1 * sd, d0 * sd, g0 * sd, g1 * sd, inside, flip)
			var ci0 := (g0 - Vector3(0.0, 0.0, minf(0.015, g0.z))) * sd
			var ci1 := (g1 - Vector3(0.0, 0.0, minf(0.015, g1.z))) * sd
			var co0 := (rows[i][6] + lip) * sd
			var co1 := (rows[i + 1][6] + lip) * sd
			_q(b, "paint", co0 + cap, co1 + cap, ci1 + cap, ci0 + cap, rail, flip)
			_q(b, "paint", co0, co1, co1 + cap, co0 + cap, rail.darkened(0.15), flip)
			_q(b, "paint", ci1, ci0, ci0 + cap, ci1 + cap, rail.darkened(0.2), flip)
	# Bulwark stanchions, inboard: the frames' heads standing up through the deck.
	var x_at := aft + 0.35
	while x_at < fore - 0.5:
		var h := sheer_at({"xs": xs, "sheer": sheers}, x_at) - deck
		var w := half_at({"xs": xs, "deck_half": deck_half}, x_at)
		if h > 0.15 and w > 0.25:
			for sz: float in [-1.0, 1.0]:
				b.box("paint", Vector3(0.07, h - 0.02, 0.06), Vector3(x_at, deck + h * 0.5, sz * (w - 0.025)), inside.darkened(0.12))
		x_at += 0.52
	# The transom, or nothing (a cruiser stern closes on itself).
	if transom > 0.0:
		var pts := PackedVector3Array()
		for j in range(6, -1, -1):
			pts.append(rows[0][j])
		for j in range(1, 7):
			pts.append(rows[0][j] * port)
		b.poly("planking", pts, topside, Vector3.LEFT)
		b.box("paint", Vector3(0.05, 0.05, rows[0][6].z * 2.0 + 0.08), Vector3(rows[0][6].x - 0.01, rows[0][6].y + 0.022, 0.0), rail)
	# Keel, stem and sternpost, and the rudder hung on it.
	b.box("paint", Vector3((fore - aft) * 0.74, 0.16, 0.1), Vector3(mid - (fore - aft) * 0.04, keel - 0.05, 0.0), bottom.darkened(0.35))
	for j in 6:
		b.rod("paint", rows[n][j] + Vector3(0.03, 0.0, 0.0), rows[n][j + 1] + Vector3(0.03, 0.0, 0.0), 0.055, bottom.darkened(0.3) if j < 2 else TIMBER, 5)
	b.rod("paint", rows[n][6] + Vector3(0.03, 0.0, 0.0), rows[n][6] + Vector3(0.06, 0.2, 0.0), 0.06, TIMBER, 5)
	var heel := rows[0][0]
	b.box("paint", Vector3(0.42, wl - keel + 0.25, 0.05), Vector3(heel.x + (0.05 if transom <= 0.0 else -0.2), (wl + keel) * 0.5 + 0.1, 0.0), bottom.darkened(0.3))
	return {"xs": xs, "deck_half": deck_half, "sheer": sheers, "rail_half": rail_half, "deck": deck, "wl": wl, "aft": aft, "fore": fore, "rows": rows}

static func _q(b: HarbourProps.Batch, key: String, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, col: Color, flip: bool) -> void:
	if flip:
		b.quad(key, p1, p0, p3, p2, col)
	else:
		b.quad(key, p0, p1, p2, p3, col)

static func _lerp_at(xs: PackedFloat32Array, vals: PackedFloat32Array, x: float) -> float:
	if x <= xs[0]:
		return vals[0]
	for i in xs.size() - 1:
		if x <= xs[i + 1]:
			return lerpf(vals[i], vals[i + 1], (x - xs[i]) / maxf(xs[i + 1] - xs[i], 0.0001))
	return vals[vals.size() - 1]

## The deck's half breadth (inside the bulwark) at x along a hull() built boat.
static func half_at(info: Dictionary, x: float) -> float:
	return _lerp_at(info["xs"], info["deck_half"], x)

## The rail's height at x.
static func sheer_at(info: Dictionary, x: float) -> float:
	return _lerp_at(info["xs"], info["sheer"], x)

## The rail's half breadth (her outer face at the rail) at x.
static func rail_at(info: Dictionary, x: float) -> float:
	return _lerp_at(info["xs"], info["rail_half"], x)

# ---- deck gear ----

## A wheelhouse standing on the deck at `at` (the middle of its foot): `size` is its
## length (x), height and width (z). Boarded and painted, a window in each side for
## every `pane` of length and across its fore end, a door aft, a roof with a handrail.
## Its glass is drawn under `glass_key`.
static func wheelhouse(b: HarbourProps.Batch, at: Vector3, size: Vector3, paint: Color, trim: Color, roof: Color, glass_key: String = "cabin_glass", door_side: float = 1.0) -> void:
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	b.box("planking", size, at + Vector3(0.0, size.y * 0.5, 0.0), paint)
	# A coaming at its foot and corner posts.
	b.box("paint", Vector3(size.x + 0.06, 0.12, size.z + 0.06), at + Vector3(0.0, 0.06, 0.0), trim.darkened(0.2))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			b.box("paint", Vector3(0.07, size.y, 0.07), at + Vector3(sx * hx, size.y * 0.5, sz * hz), trim)
	# The roof: cambered (three strakes), oversailing, with a grab rail down each side.
	b.box("paint", Vector3(size.x + 0.3, 0.05, size.z + 0.26), at + Vector3(0.05, size.y + 0.025, 0.0), roof)
	b.box("paint", Vector3(size.x + 0.2, 0.05, size.z * 0.66), at + Vector3(0.05, size.y + 0.07, 0.0), roof.lightened(0.04))
	b.box("paint", Vector3(size.x + 0.34, 0.035, size.z + 0.3), at + Vector3(0.05, size.y - 0.01, 0.0), trim)
	for sz: float in [-1.0, 1.0]:
		var ry := size.y + 0.17
		b.rod("iron", at + Vector3(-hx + 0.15, ry, sz * (hz - 0.02)), at + Vector3(hx - 0.1, ry, sz * (hz - 0.02)), 0.014, Color(0.7, 0.68, 0.6), 4)
		for k in 3:
			var rx := lerpf(-hx + 0.15, hx - 0.1, float(k) / 2.0)
			b.rod("iron", at + Vector3(rx, size.y + 0.05, sz * (hz - 0.02)), at + Vector3(rx, ry, sz * (hz - 0.02)), 0.012, Color(0.7, 0.68, 0.6), 4)
	# Windows: a frame standing proud, the glass set back in it, a drip rail over.
	var sill := size.y * 0.52
	var wh := size.y * 0.3
	var panes := maxi(1, roundi(size.x / 0.8))
	for sz: float in [-1.0, 1.0]:
		for k in panes:
			var wx := lerpf(-hx, hx, (float(k) + 0.5) / float(panes))
			var ww := size.x / float(panes) - 0.24
			_window(b, at + Vector3(wx, sill + wh * 0.5, sz * hz), Vector3(ww, wh, 0.0), Vector3(0.0, 0.0, sz), trim, glass_key)
	var fpanes := maxi(1, roundi(size.z / 0.6))
	for k in fpanes:
		var wz := lerpf(-hz, hz, (float(k) + 0.5) / float(fpanes))
		_window(b, at + Vector3(hx, sill + wh * 0.5, wz), Vector3(size.z / float(fpanes) - 0.2, wh, 0.0), Vector3(1.0, 0.0, 0.0), trim, glass_key)
	if door_side == 0.0:
		return
	# The door, aft, off to one side: boarded, a round light in it, a brass handle.
	var dz := door_side * minf(hz - 0.36, 0.2)
	var dw := minf(0.6, size.z - 0.2)
	b.box("paint", Vector3(0.05, size.y - 0.2, dw + 0.1), at + Vector3(-hx - 0.01, (size.y - 0.2) * 0.5 + 0.1, dz), trim)
	b.box("planking", Vector3(0.05, size.y - 0.3, dw), at + Vector3(-hx - 0.03, (size.y - 0.3) * 0.5 + 0.12, dz), paint.darkened(0.3).lerp(Color(0.36, 0.25, 0.16), 0.7))
	b.cyl("iron", 0.12, 0.12, 0.03, at + Vector3(-hx - 0.06, size.y * 0.68, dz), Color(0.7, 0.56, 0.24), 10, Basis(Vector3.BACK, PI * 0.5))
	b.cyl(glass_key, 0.085, 0.085, 0.034, at + Vector3(-hx - 0.062, size.y * 0.68, dz), Color.WHITE, 10, Basis(Vector3.BACK, PI * 0.5))
	b.ball("iron", Vector3(0.03, 0.03, 0.03), at + Vector3(-hx - 0.08, size.y * 0.45, dz + door_side * (dw * 0.5 - 0.08)), Color(0.75, 0.6, 0.25), 6, 4)

# A window on a wall whose way out is `out` (an axis): `size` is its width and height.
static func _window(b: HarbourProps.Batch, at: Vector3, size: Vector3, out: Vector3, trim: Color, glass_key: String) -> void:
	var along := Vector3(absf(out.z), 0.0, absf(out.x))
	var w := size.x
	var h := size.y
	var thick := Vector3(absf(out.x), 0.0, absf(out.z))
	b.box(glass_key, along * w + Vector3(0.0, h, 0.0) + thick * 0.02, at + out * 0.012)
	for s: float in [-1.0, 1.0]:
		b.box("paint", along * (w + 0.1) + Vector3(0.0, 0.05, 0.0) + thick * 0.05, at + Vector3(0.0, s * (h * 0.5 + 0.025), 0.0) + out * 0.025, trim)
		b.box("paint", along * 0.05 + Vector3(0.0, h, 0.0) + thick * 0.05, at + along * s * (w * 0.5 + 0.025) + out * 0.025, trim)
	b.box("paint", along * (w + 0.16) + Vector3(0.0, 0.025, 0.0) + thick * 0.09, at + Vector3(0.0, h * 0.5 + 0.06, 0.0) + out * 0.045, trim.darkened(0.2))

## A funnel: black (or `col`) with a band, a rim at the top, standing on a base ring.
static func funnel(b: HarbourProps.Batch, foot: Vector3, height: float, radius: float, col: Color, band: Color) -> void:
	b.cyl("iron", radius * 1.25, radius * 1.15, 0.1, foot + Vector3(0.0, 0.05, 0.0), col.lightened(0.05), 12)
	b.cyl("iron", radius, radius * 0.92, height, foot + Vector3(0.0, height * 0.5, 0.0), col, 12, Basis(Vector3.BACK, -0.06))
	var top := foot + Basis(Vector3.BACK, -0.06) * Vector3(0.0, height, 0.0)
	b.cyl("iron", radius * 0.96, radius * 0.94, height * 0.16, foot + Basis(Vector3.BACK, -0.06) * Vector3(0.0, height * 0.72, 0.0), band, 12, Basis(Vector3.BACK, -0.06))
	b.cyl("iron", radius * 1.0, radius * 1.0, 0.05, top, col.lightened(0.08), 12, Basis(Vector3.BACK, -0.06))
	b.cyl("paint", radius * 0.82, radius * 0.82, 0.01, top + Vector3(0.0, 0.03, 0.0), Color(0.01, 0.01, 0.01), 12, Basis(Vector3.BACK, -0.06))
	# A steam whistle and its pipe up the fore side.
	b.rod("iron", foot + Vector3(radius + 0.03, 0.1, 0.0), foot + Vector3(radius - 0.02, height * 0.8, 0.0), 0.015, Color(0.7, 0.56, 0.24), 4)

## A mast stepped at `foot`, `height` tall, with a crosstree, a light at the truck,
## shrouds to the rails (`spread` out each side) and, with `boom` over 0, a derrick
## topped up at an angle from a gooseneck, its fall hanging.
static func mast(b: HarbourProps.Batch, foot: Vector3, height: float, spread: float, boom: float = 0.0, boom_aft: bool = true, rail_y: float = 0.5) -> void:
	var spar := Color(0.56, 0.44, 0.3)
	var truck := foot + Vector3(0.0, height, 0.0)
	b.cyl("paint", 0.1, 0.09, 0.22, foot + Vector3(0.0, 0.11, 0.0), Color(0.2, 0.2, 0.21), 8)
	b.rod("paint", foot, truck, 0.065, spar, 8, 0.04)
	b.rod("paint", foot + Vector3(0.0, height * 0.78, -0.4), foot + Vector3(0.0, height * 0.78, 0.4), 0.022, spar, 4)
	b.ball("paint", Vector3(0.06, 0.06, 0.06), truck + Vector3(0.0, 0.05, 0.0), Color(0.85, 0.85, 0.8), 6, 4)
	for sz: float in [-1.0, 1.0]:
		b.rod("iron", foot + Vector3(0.0, height * 0.86, 0.0), foot + Vector3(-0.35, rail_y, sz * spread), 0.009, HarbourProps.IRON, 3)
		b.rod("iron", foot + Vector3(0.0, height * 0.86, 0.0), foot + Vector3(0.3, rail_y, sz * spread), 0.009, HarbourProps.IRON, 3)
	if boom > 0.0:
		var way := -1.0 if boom_aft else 1.0
		var neck := foot + Vector3(way * 0.08, 0.75, 0.0)
		var end := neck + Vector3(way * boom * 0.9, boom * 0.42, 0.0)
		b.rod("paint", neck, end, 0.045, spar, 6, 0.03)
		b.rod("iron", end, foot + Vector3(0.0, height * 0.8, 0.0), 0.008, HarbourProps.IRON, 3)
		b.rod("iron", end, end + Vector3(0.0, -boom * 0.3, 0.0), 0.008, HarbourProps.IRON, 3)
		b.box("iron", Vector3(0.06, 0.1, 0.05), end + Vector3(0.0, -boom * 0.3 - 0.05, 0.0), HarbourProps.IRON.lerp(Look.RUST, 0.4))

## A hand winch or capstan: an iron barrel on cheeks with a warping drum and a handle.
static func winch(b: HarbourProps.Batch, at: Vector3) -> void:
	var iron := HarbourProps.IRON.lerp(Look.RUST, 0.35)
	var green := Color(0.14, 0.26, 0.2)
	b.box("iron", Vector3(0.5, 0.05, 0.7), at + Vector3(0.0, 0.025, 0.0), iron)
	for sz: float in [-1.0, 1.0]:
		b.box("iron", Vector3(0.3, 0.42, 0.04), at + Vector3(0.0, 0.24, sz * 0.26), green)
		b.cyl("iron", 0.13, 0.1, 0.12, at + Vector3(0.0, 0.3, sz * 0.36), iron, 8, Basis(Vector3.RIGHT, sz * PI * 0.5))
	b.cyl("iron", 0.12, 0.12, 0.48, at + Vector3(0.0, 0.3, 0.0), Color(0.5, 0.42, 0.28), 10, Basis(Vector3.RIGHT, PI * 0.5))
	b.cyl("iron", 0.2, 0.2, 0.03, at + Vector3(0.0, 0.3, 0.2), green.lightened(0.1), 12, Basis(Vector3.RIGHT, PI * 0.5))
	b.rod("iron", at + Vector3(0.0, 0.3, -0.42), at + Vector3(0.12, 0.52, -0.44), 0.014, iron, 4)

## A hatch: a coaming with a tarpaulin battened over its boards.
static func hatch(b: HarbourProps.Batch, at: Vector3, size: Vector3) -> void:
	b.box("paint", size, at + Vector3(0.0, size.y * 0.5, 0.0), Color(0.3, 0.26, 0.22))
	b.box("paint", Vector3(size.x - 0.06, 0.05, size.z - 0.06), at + Vector3(0.0, size.y + 0.02, 0.0), Color(0.17, 0.2, 0.17))
	for sx: float in [-1.0, 1.0]:
		b.box("paint", Vector3(0.05, 0.03, size.z + 0.04), at + Vector3(sx * size.x * 0.32, size.y + 0.055, 0.0), Color(0.42, 0.36, 0.28))
	for sz: float in [-1.0, 1.0]:
		b.box("iron", Vector3(size.x * 0.5, 0.02, 0.03), at + Vector3(0.0, size.y * 0.7, sz * (size.z * 0.5 + 0.012)), HarbourProps.IRON.lerp(Look.RUST, 0.5))

## Mooring bitts: a pair of posts with a cross pin, and a turn of rope on them.
static func bitts(b: HarbourProps.Batch, at: Vector3, athwart: bool = true) -> void:
	var off := Vector3(0.0, 0.0, 0.13) if athwart else Vector3(0.13, 0.0, 0.0)
	for s: float in [-1.0, 1.0]:
		b.cyl("paint", 0.05, 0.045, 0.34, at + off * s + Vector3(0.0, 0.17, 0.0), TIMBER.lightened(0.1), 6)
	b.rod("iron", at - off * 1.7 + Vector3(0.0, 0.24, 0.0), at + off * 1.7 + Vector3(0.0, 0.24, 0.0), 0.016, HarbourProps.IRON, 4)
	b.torus("paint", 0.085, 0.022, at + off + Vector3(0.0, 0.1, 0.0), ROPE, Basis.IDENTITY, 8, 4)

## An old tyre hung over her side for a fender, on a lanyard from the rail above it.
static func fender(b: HarbourProps.Batch, at: Vector3, side: float, rail_y: float) -> void:
	b.torus("paint", 0.2, 0.075, at + Vector3(0.0, 0.0, side * 0.085), TYRE, Basis(Vector3.RIGHT, PI * 0.5), 10, 5)
	b.rod("paint", at + Vector3(0.0, 0.2, side * 0.07), Vector3(at.x, rail_y, at.z - side * 0.02), 0.012, ROPE, 3)

## A lifebelt on a bulkhead whose way out is +Z or -Z (`side`).
static func lifebelt(b: HarbourProps.Batch, at: Vector3, side: float) -> void:
	b.torus("paint", 0.2, 0.055, at + Vector3(0.0, 0.0, side * 0.06), Color(0.85, 0.32, 0.12), Basis(Vector3.RIGHT, PI * 0.5), 12, 5, Color(0.9, 0.88, 0.82), 4)

## A sidelight in its screen board (red to port, green to starboard), on `glow_key`.
static func sidelight(b: HarbourProps.Batch, at: Vector3, side: float) -> void:
	var col := Color(0.1, 0.5, 0.2) if side > 0.0 else Color(0.5, 0.08, 0.06)
	b.box("paint", Vector3(0.36, 0.22, 0.02), at + Vector3(0.0, 0.0, -side * 0.06), col.darkened(0.5))
	b.box("paint", Vector3(0.36, 0.02, 0.13), at + Vector3(0.0, -0.11, 0.0), col.darkened(0.5))
	b.box("iron", Vector3(0.1, 0.14, 0.09), at + Vector3(0.02, -0.02, 0.0), Color(0.7, 0.56, 0.24))

## A rope hanging in a curve from `a` to `b2`, `sag` at its middle.
static func rope(b: HarbourProps.Batch, a: Vector3, b2: Vector3, sag: float, col: Color = ROPE, r: float = 0.016) -> void:
	var prev := a
	for i in range(1, 7):
		var t := float(i) / 6.0
		var p := a.lerp(b2, t) - Vector3(0.0, sag * 4.0 * t * (1.0 - t), 0.0)
		b.rod("paint", prev, p, r, col, 4)
		prev = p

## Fish boxes stacked at `at`.
static func boxes(b: HarbourProps.Batch, at: Vector3, n: int, rng: RandomNumberGenerator) -> void:
	var cols := [Color(0.74, 0.4, 0.18), Color(0.22, 0.36, 0.52), Color(0.76, 0.64, 0.26), Color(0.5, 0.42, 0.32)]
	for k in n:
		var c: Color = cols[rng.randi() % cols.size()]
		var p := at + Vector3(rng.randf_range(-0.03, 0.03), 0.11 + 0.21 * float(k), rng.randf_range(-0.03, 0.03))
		var turn := Basis(Vector3.UP, rng.randf_range(-0.12, 0.12))
		b.box("paint", Vector3(0.7, 0.2, 0.44), p, c, turn)
		b.box("paint", Vector3(0.62, 0.02, 0.36), p + Vector3(0.0, 0.092, 0.0), c.darkened(0.55), turn)
