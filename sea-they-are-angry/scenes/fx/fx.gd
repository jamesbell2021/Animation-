class_name FX
extends RefCounted
## Particle effects, built in code: soft puffs, and drops, threads and sparks each drawn
## along the way it flies. One-shot effects free themselves when they finish.

static var _drop_mesh: Mesh
static var _puff_mesh: Mesh
static var _chunk_mesh: Mesh
static var _sliver_mesh: Mesh
## Water and spit fly as threads, laid along the way they're thrown.
static var _thread_mesh: Mesh

static func _meshes() -> void:
	if _drop_mesh != null:
		return
	var d := SphereMesh.new()
	d.radius = 0.06
	d.height = 0.12
	d.radial_segments = 5
	d.rings = 3
	_drop_mesh = d
	var p := SphereMesh.new()
	p.radius = 0.35
	p.height = 0.7
	p.radial_segments = 6
	p.rings = 3
	_puff_mesh = p
	var th := SphereMesh.new()
	th.radius = 0.009
	th.height = 0.17
	th.radial_segments = 6
	th.rings = 3
	_thread_mesh = th
	_chunk_mesh = lump(0.62)
	# A sliver of wood: long, thin and pointed.
	var sl := PrismMesh.new()
	sl.size = Vector3(0.030, 0.19, 0.012)
	sl.left_to_right = 0.3
	_sliver_mesh = sl

static var _cards := {}

## A card for something flying: a drop or a string of slime, a thread of water
## (shaders/flying_wet.gdshader), a spark or an ember (flying_spark). `thick` and `longer`:
## half its width and its length close to (m); `far_off`: its half width for each metre
## away, so it can still be seen from overhead. Its particles must be laid along the way
## they go (particle_flag_align_y).
static func flying(kind: String, thick: float, longer: float, far_off: float) -> QuadMesh:
	var key := "%s %.4f %.3f %.5f" % [kind, thick, longer, far_off]
	if not _cards.has(key):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/flying_spark.gdshader" if kind == "spark" else "res://shaders/flying_wet.gdshader")
		m.set_shader_parameter("thick", thick)
		m.set_shader_parameter("longer", longer)
		m.set_shader_parameter("far_off", far_off)
		if kind != "spark":
			m.set_shader_parameter("murk", 0.0 if kind == "water" else 1.0)
		var q := QuadMesh.new()
		q.size = Vector2.ONE
		q.material = m
		_cards[key] = q
	return _cards[key]

## A lump of something torn off: no two sides of it alike. Its material is scrap().
static func lump(size: float) -> ArrayMesh:
	var ball := SphereMesh.new()
	ball.radius = 0.11 * size
	ball.height = 0.2 * size
	ball.radial_segments = 11
	ball.rings = 6
	var a := ball.get_mesh_arrays()
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var noise := FastNoiseLite.new()
	noise.seed = 23
	noise.frequency = 9.0 / size
	for i in v.size():
		var p := v[i]
		var k := 1.0 + 0.75 * noise.get_noise_3dv(p)
		v[i] = Vector3(p.x * 1.35 * k, maxf(p.y, -0.05 * size) * 0.7 * k, p.z * k)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in v.size():
		st.set_smooth_group(0)
		st.add_vertex(v[i])
	for i: int in a[Mesh.ARRAY_INDEX]:
		st.add_index(i)
	st.generate_normals()
	return st.commit()

static var _scrap_mat: ShaderMaterial

## Torn scraps, in the air and on the ground (shaders/gob.gdshader).
static func scrap() -> ShaderMaterial:
	if _scrap_mat == null:
		_scrap_mat = ShaderMaterial.new()
		_scrap_mat.shader = load("res://shaders/gob.gdshader")
	return _scrap_mat

static var _gone_t: CurveTexture

## The size of something solid in the air: it can't fade, so it goes to nothing at the last.
static func gone() -> CurveTexture:
	if _gone_t == null:
		var c := Curve.new()
		c.add_point(Vector2(0.0, 1.0))
		c.add_point(Vector2(0.74, 1.0))
		c.add_point(Vector2(1.0, 0.0))
		_gone_t = CurveTexture.new()
		_gone_t.curve = c
	return _gone_t

static var _soft_mesh: QuadMesh
static var _soft_tex: ImageTexture

## A soft, ragged puff for smoke: a camera-facing quad with a noisy radial falloff, so
## puffs blend into a plume instead of reading as balls.
static func soft_puff() -> QuadMesh:
	if _soft_mesh != null:
		return _soft_mesh
	var n := 96
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = 11
	noise.frequency = 0.026
	noise.fractal_octaves = 4
	var warp := FastNoiseLite.new()
	warp.seed = 5
	warp.frequency = 0.022
	for y in n:
		for x in n:
			# Wisps, not a disc and not cotton wool: the edge is pushed about by a second
			# noise and fades a long way out, and it's thicker and thinner in broad folds.
			var px := float(x) + warp.get_noise_2d(x, y) * 26.0
			var py := float(y) + warp.get_noise_2d(y + 71.0, x) * 26.0
			var d := Vector2(px - n * 0.5 + 0.5, py - n * 0.5 + 0.5).length() / (n * 0.5)
			var out := Vector2(x - n * 0.5 + 0.5, y - n * 0.5 + 0.5).length() / (n * 0.5)
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a * (3.0 - 2.0 * a)
			a *= clampf(0.5 + 0.95 * noise.get_noise_2d(px, py), 0.06, 1.0)
			# (Nothing at the card's own edge, wherever the noise has pushed it.)
			a *= clampf((1.0 - out) * 5.0, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf(a * 1.25, 0.0, 1.0)))
	img.generate_mipmaps()
	_soft_tex = ImageTexture.create_from_image(img)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _soft_tex
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	# (Or every puff is the one size, whatever it's given, and never grows.)
	m.billboard_keep_scale = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	m.roughness = 1.0
	m.disable_receive_shadows = true
	# It thins out where it meets the ground, not cut by it.
	m.proximity_fade_enabled = true
	m.proximity_fade_distance = 0.5
	_soft_mesh = QuadMesh.new()
	_soft_mesh.size = Vector2(0.9, 0.9)
	_soft_mesh.material = m
	return _soft_mesh

static var _thick_mesh: QuadMesh

## A puff of something thick, for smoke off a fire and dust off a blast: billows, lit as
## the lumps they are (shaders/smoke.gdshader).
static func thick_puff() -> QuadMesh:
	if _thick_mesh == null:
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/smoke.gdshader")
		m.set_shader_parameter("puffs", Look.mipped("res://art/textures/smoke.png"))
		_thick_mesh = QuadMesh.new()
		_thick_mesh.size = Vector2(1.3, 1.3)
		_thick_mesh.material = m
	return _thick_mesh

## How far the view is from being an overhead one (0: overhead, 1: along the ground):
## thick smoke clears sooner when you're looking down through it.
static func seen_along(k: float) -> void:
	(thick_puff().material as ShaderMaterial).set_shader_parameter("overhead", 1.0 - k)

## Smoke that goes on: the emitter, of soft puffs or (`thick`) of billows, with the puffs'
## own material. It comes and goes gently at either end of a puff's life, and turns.
static func smoke(parent: Node, at: Vector3, color: Color, amount: int, lifetime: float, dir: Vector3, spread: float,
		speed_min: float, speed_max: float, lift: float, scale_min: float, scale_max: float, thick: bool = false) -> GPUParticles3D:
	var p := emitter(parent, at, thick_puff() if thick else soft_puff(), color, amount, lifetime, dir, spread, speed_min, speed_max, -lift, scale_min, scale_max, false, true)
	if p:
		p.material_override = null
		if thick:
			p.set_instance_shader_parameter("clears", 0.2)
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# (The kraken's coming holds the world still. The sea goes on, and so does smoke.)
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		var pm := p.process_material as ParticleProcessMaterial
		pm.angle_min = -180.0
		pm.angle_max = 180.0
		pm.angular_velocity_min = -16.0
		pm.angular_velocity_max = 16.0
		# (A burst's drag would stop it dead a yard up.)
		pm.damping_min = 0.0
		pm.damping_max = 0.06
		var g := Gradient.new()
		g.set_color(0, Color(color.r, color.g, color.b, 0.0))
		g.set_color(1, Color(color.r, color.g, color.b, 0.0))
		g.add_point(0.08, color)
		g.add_point(0.45, Color(color.r, color.g, color.b, color.a * 0.62))
		var t := GradientTexture1D.new()
		t.gradient = g
		pm.color_ramp = t
	return p

static func _puff_mesh_ref() -> Mesh:
	_meshes()
	return _puff_mesh

static func _mat(emissive: float = 0.0, unshaded: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.4
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if emissive > 0.0:
		m.emission_enabled = true
		m.emission = Color(1.0, 0.6, 0.25)
		m.emission_energy_multiplier = emissive
	return m

static func _fade(c: Color) -> GradientTexture1D:
	var g := Gradient.new()
	g.set_color(0, c)
	g.set_color(1, Color(c.r, c.g, c.b, 0.0))
	var t := GradientTexture1D.new()
	t.gradient = g
	return t

static func _shrink() -> CurveTexture:
	var c := Curve.new()
	c.add_point(Vector2(0.0, 1.0))
	c.add_point(Vector2(1.0, 0.2))
	var t := CurveTexture.new()
	t.curve = c
	return t

static func _grow() -> CurveTexture:
	var c := Curve.new()
	c.add_point(Vector2(0.0, 0.4))
	c.add_point(Vector2(1.0, 1.4))
	var t := CurveTexture.new()
	t.curve = c
	return t

## Set while the weather throws its own spray about: every machine makes its own, so it
## isn't sent over the network (see Net.fx_gate).
static var ambient := false

## The group of what moves past instead of standing still (the Escape's world).
const SCROLLS := "scrolls"

## Builds a particle emitter. one_shot emitters free themselves when done. (`at` is in the
## world's frame, as it is for every effect here, whatever the parent.)
static func emitter(parent: Node, at: Vector3, mesh: Mesh, color: Color, amount: int, lifetime: float,
		dir: Vector3, spread: float, speed_min: float, speed_max: float, gravity: float,
		scale_min: float, scale_max: float, one_shot: bool = true, grow: bool = false,
		emissive: float = 0.0, box: Vector3 = Vector3.ZERO) -> GPUParticles3D:
	if parent == null or not parent.is_inside_tree():
		return null
	_meshes()
	var pm := ParticleProcessMaterial.new()
	pm.direction = dir
	pm.spread = spread
	pm.initial_velocity_min = speed_min
	pm.initial_velocity_max = speed_max
	pm.gravity = Vector3(0.0, -gravity, 0.0)
	pm.scale_min = scale_min
	pm.scale_max = scale_max
	pm.color_ramp = _fade(color)
	pm.scale_curve = _grow() if grow else _shrink()
	pm.angular_velocity_min = -180.0
	pm.angular_velocity_max = 180.0
	pm.damping_min = 0.5
	pm.damping_max = 1.5
	if box != Vector3.ZERO:
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = box
	var p := GPUParticles3D.new()
	p.process_material = pm
	p.draw_pass_1 = mesh
	if mesh == _puff_mesh and emissive <= 0.0:
		# (A puff is a ragged, soft one: a ball shows for what it is.)
		p.draw_pass_1 = soft_puff()
	elif mesh == _drop_mesh or mesh == _thread_mesh:
		if emissive > 0.0:
			p.draw_pass_1 = flying("spark", 0.0045, 0.17, 0.0010)
			p.set_instance_shader_parameter("heat", emissive)
		elif mesh == _drop_mesh:
			p.draw_pass_1 = flying("slime", 0.009, 0.16, 0.0014)
		else:
			# (Thick stuff is thrown solid, water isn't.)
			p.draw_pass_1 = flying("slime" if color.a > 0.9 else "water", 0.0045, 0.11, 0.0006)
		pm.particle_flag_align_y = true
		pm.angular_velocity_min = 0.0
		pm.angular_velocity_max = 0.0
	elif mesh == _chunk_mesh:
		p.material_override = scrap()
		pm.scale_curve = gone()
	else:
		p.material_override = _mat(emissive, emissive > 0.0)
	p.amount = amount
	p.lifetime = lifetime
	p.one_shot = one_shot
	p.explosiveness = 0.92 if one_shot else 0.0
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-6, -3, -6), Vector3(12, 12, 12))
	# Out in the Escape it's the sea that goes past the boat: what's thrown up goes with it.
	p.local_coords = one_shot and parent.is_in_group(SCROLLS)
	parent.add_child(p)
	p.global_position = at
	if one_shot:
		p.finished.connect(p.queue_free)
	p.emitting = true
	return p

# ---- named effects ----

# A one-shot burst of threads.
static func _threads(parent: Node, at: Vector3, color: Color, amount: int, lifetime: float, dir: Vector3, spread: float,
		speed_min: float, speed_max: float, gravity: float, scale_min: float, scale_max: float) -> void:
	_meshes()
	var p := emitter(parent, at, _thread_mesh, color, amount, lifetime, dir, spread, speed_min * 0.6, speed_max, gravity, scale_min, scale_max)
	if p:
		# Out of a patch of it, some of it after the rest: not all from the one point at once.
		var pm := p.process_material as ParticleProcessMaterial
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = 0.045 * speed_max
		p.explosiveness = 0.8

# A one-shot breath of mist, soft-edged.
static func _mist(parent: Node, at: Vector3, color: Color, amount: int, lifetime: float, spread: float, speed_min: float, speed_max: float,
		gravity: float, scale_min: float, scale_max: float) -> void:
	var p := emitter(parent, at, soft_puff(), color, amount, lifetime, Vector3.UP, spread, speed_min, speed_max, gravity, scale_min, scale_max, true, true)
	if p:
		p.material_override = null

## A number floating up off what was hit and fading (Settings can turn them off).
static func damage_number(parent: Node, at: Vector3, amount: int, color: Color = Color(1.0, 0.95, 0.8)) -> void:
	if parent == null or not parent.is_inside_tree() or not Settings.damage_numbers or amount <= 0:
		return
	var l := Label3D.new()
	l.text = str(amount)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = true
	l.pixel_size = 0.00044
	l.font_size = 56
	l.outline_size = 12
	l.modulate = color
	l.outline_modulate = Color(0.0, 0.0, 0.0, 0.85)
	var f := Fonts.title()
	if f != null:
		l.font = f
	parent.add_child(l)
	l.global_position = at
	var tw := l.create_tween().set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y + 1.1, 0.6)
	tw.tween_property(l, "modulate:a", 0.0, 0.35).set_delay(0.25)
	tw.chain().tween_callback(l.queue_free)

## Water bursting up as something breaks the surface.
static func splash(parent: Node, at: Vector3, size: float = 1.0) -> void:
	if not ambient and not Net.fx_gate("splash", [at, size]):
		return
	_meshes()
	_threads(parent, at, Color(0.52, 0.62, 0.67, 0.6), maxi(4, int(60 * size)), 0.9, Vector3.UP, 30.0, 2.2 * size, 5.2 * size, 9.0, 0.6, 1.5)
	_mist(parent, at, Color(0.55, 0.63, 0.67, 0.26), 7, 1.0, 70.0, 0.5 * size, 1.6 * size, 0.6, 0.9 * size, 1.7 * size)

## A ring spreading on the water where something touched it. (Each machine makes its own.)
static func ripple(parent: Node, at: Vector3, size: float = 1.0) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	if _ring_tex == null:
		var n := 128
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				var r := (Vector2(x, y) + Vector2(0.5, 0.5)).distance_to(Vector2(n, n) * 0.5) / (float(n) * 0.5)
				var a := exp(-pow((r - 0.86) / 0.05, 2.0)) + 0.55 * exp(-pow((r - 0.62) / 0.045, 2.0)) + 0.25 * exp(-pow((r - 0.4) / 0.04, 2.0))
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf(a, 0.0, 1.0)))
		_ring_tex = ImageTexture.create_from_image(img)
	_on_water(parent, at, _ring_tex, Color(0.78, 0.87, 0.9, 0.5), 0.25 * size, 3.4 * size, 2.2)

# A sheet lying on the water and riding its waves, spreading from one width to another as
# it fades.
static func _on_water(parent: Node, at: Vector3, tex: Texture2D, tint: Color, from: float, to: float, seconds: float) -> void:
	var q := PlaneMesh.new()
	q.size = Vector2.ONE
	q.subdivide_width = 6
	q.subdivide_depth = 6
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/on_water.gdshader")
	m.render_priority = 2
	m.set_shader_parameter("tex", tex)
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("sea_y", at.y)
	m.set_shader_parameter("calm", SeaWaves.calm_at(at.x, at.z))
	var sheet := MeshInstance3D.new()
	sheet.mesh = q
	sheet.material_override = m
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sheet.custom_aabb = AABB(Vector3(-0.5, -1.5, -0.5), Vector3(1.0, 3.0, 1.0))
	parent.add_child(sheet)
	sheet.global_position = at
	sheet.rotation.y = randf() * TAU
	sheet.scale = Vector3(from, 1.0, from)
	var tw := sheet.create_tween().set_parallel(true)
	tw.tween_property(sheet, "scale", Vector3(to, 1.0, to), seconds).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_method(func(a: float) -> void: m.set_shader_parameter("tint", Color(tint.r, tint.g, tint.b, a)), tint.a, 0.0, seconds).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(sheet.queue_free)

static var _ring_tex: ImageTexture

## The sea's own splashes (a fish, a seal, a gannet): seen on each machine, sent to none.
static func ambient_plunge(parent: Node, at: Vector3, size: float = 1.0) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	_meshes()
	_threads(parent, at, Color(0.7, 0.8, 0.85, 0.75), maxi(6, int(70.0 * size)), 0.9, Vector3.UP, 26.0, 2.6 * sqrt(size), 6.4 * sqrt(size), 9.8, 0.5, 0.6 + 1.2 * size)
	_mist(parent, at, Color(0.82, 0.9, 0.94, 0.45), maxi(2, int(8.0 * size)), 1.0, 50.0, 0.5 * size, 2.0 * size, 0.5, 0.8 * size, 1.6 * size)
	ripple(parent, at, 1.2 * size)

## A breath blown out of the sea: a porpoise's puff or a whale's column.
static func blow(parent: Node, at: Vector3, size: float = 1.0) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	_meshes()
	_mist(parent, at, Color(0.80, 0.87, 0.9, 0.22), int(8.0 + 18.0 * size), 0.9 + 1.4 * size, 10.0, 1.8 * size + 0.6, 4.6 * size + 1.2, 0.6, 0.35 * size + 0.08, 1.1 * size + 0.12)

## Something the size of a man going into the sea: a crown of water, the column that jumps
## up out of the middle of it a moment after, spray, and the foam it leaves spreading.
static func plunge(parent: Node, at: Vector3) -> void:
	if not ambient and not Net.fx_gate("plunge", [at]):
		return
	_meshes()
	_threads(parent, at, Color(0.7, 0.8, 0.85, 0.8), 110, 1.1, Vector3.UP, 42.0, 2.5, 6.5, 9.8, 0.8, 2.0)
	_mist(parent, at, Color(0.82, 0.9, 0.94, 0.6), 12, 1.3, 65.0, 0.8, 2.6, 0.5, 1.2, 2.4)
	soft_puff()
	_on_water(parent, Vector3(at.x, Terrain.SEA_LEVEL, at.z), _soft_tex, Color(0.8, 0.88, 0.9, 0.85), 1.2, 4.8, 2.6)
	_sheet(parent, at, 1.0, 8)
	if parent.is_inside_tree():
		# (The place may have been left by then.)
		var where: WeakRef = weakref(parent)
		parent.get_tree().create_timer(0.16).timeout.connect(func() -> void:
			var still := where.get_ref() as Node
			if still != null and still.is_inside_tree():
				_threads(still, at, Color(0.78, 0.87, 0.9, 0.85), 70, 1.0, Vector3.UP, 9.0, 4.5, 8.0, 9.8, 0.8, 2.2))

## The sea on the boil for so many seconds, where something's about to come up out of it: a
## patch so long and so wide (`half`: half of each, m), its length lying along `yaw` (Churn).
## `wall`: it's at the foot of one, and spouts up over the top of it.
static func churn(parent: Node, at: Vector3, yaw: float, half: Vector2, seconds: float, wall: bool = false) -> Churn:
	if not ambient and not Net.fx_gate("churn", [at, yaw, half, seconds]):
		return null
	if parent == null or not parent.is_inside_tree():
		return null
	var c := Churn.new()
	c.wall = wall
	c.half = half
	c.left = seconds
	c.position = Vector3(at.x, Terrain.SEA_LEVEL, at.z)
	if parent is Node3D:
		c.position = (parent as Node3D).global_transform.affine_inverse() * c.position
	c.rotation.y = yaw
	parent.add_child(c)
	return c

## Something huge coming down flat on the sea: it stands up in a wall all round it, a column
## goes up out of the middle, and it falls back as rain on water gone white. (`size` 1: the
## great arm, SeaArm; `from`: where the rest of it lies back to.)
static func smash(parent: Node, at: Vector3, size: float = 1.0, from: Vector3 = Vector3.INF) -> void:
	if not ambient and not Net.fx_gate("smash", [at, size, from]):
		return
	if parent == null or not parent.is_inside_tree():
		return
	_meshes()
	_threads(parent, at, Color(0.72, 0.82, 0.88, 0.85), int(190.0 * size), 1.7, Vector3.UP, 46.0, 4.0 * size, 10.5 * size, 9.8, 1.4, 3.6)
	_mist(parent, at + Vector3(0.0, 0.6, 0.0), Color(0.62, 0.70, 0.76, 0.42), 20, 2.1, 65.0, 1.4 * size, 4.4 * size, 1.1, 2.0 * size, 4.2 * size)
	for k in 6:
		var a := TAU * (float(k) + randf_range(-0.25, 0.25)) / 6.0
		var out := Vector3(cos(a), 0.0, sin(a))
		_sheet(parent, at + out * 1.1 * size, 2.1 * size, 4, out * 0.8)
	if from != Vector3.INF:
		var back := Vector3(from.x - at.x, 0.0, from.z - at.z)
		var side := Vector3(-back.z, 0.0, back.x).normalized()
		for k in 6:
			var s := -1.0 if k % 2 == 0 else 1.0
			_sheet(parent, at + back * (0.32 + 0.26 * float(k / 2)) + side * s * 0.8 * size, 1.5 * size, 3, side * s * 0.7)
	soft_puff()
	_on_water(parent, Vector3(at.x, Terrain.SEA_LEVEL, at.z), _soft_tex, Color(0.8, 0.88, 0.9, 0.9), 2.4 * size, 9.0 * size, 3.4)
	ripple(parent, Vector3(at.x, Terrain.SEA_LEVEL, at.z), 2.4 * size)
	var where: WeakRef = weakref(parent)
	parent.get_tree().create_timer(0.13).timeout.connect(func() -> void:
		var still := where.get_ref() as Node
		if still != null and still.is_inside_tree():
			# (What was under it then has gone by since, where the sea goes past.)
			_threads(still, at, Color(0.78, 0.87, 0.9, 0.9), int(150.0 * size), 1.9, Vector3.UP, 11.0, 8.0 * size, 13.5 * size, 9.8, 1.4, 3.4))

## What's in them, as it lies on the ground.
const BILE := Color(0.47, 0.46, 0.25)
## How many pools of slime lie about at once in the story, and for how long each does (s).
const POOLS := 28
const POOL_LASTS := 70.0
static var _pools: Array[Decal] = []
static var _wet: ImageTexture

## Slime left lying where something was killed, about `size` metres across: it spreads,
## lies there wet, and soaks away in the end. (The story's. The fast game lays its own by
## the hundred: HordeGore.stain.)
static func pool(parent: Node, at: Vector3, color: Color, size: float) -> void:
	if not ambient and not Net.fx_gate("pool", [at, color, size]):
		return
	_pool(parent, at, color, size)

static func _pool(parent: Node, at: Vector3, color: Color, size: float) -> void:
	if parent == null or not parent.is_inside_tree() or Terrain.chapter == 3:
		return
	# (Not in the sea, and not on anything built up off the ground.)
	var y := Terrain.height_at(at.x, at.z)
	if y < Terrain.SEA_LEVEL + 0.05 or absf(at.y - y) > 2.0:
		return
	for i in range(_pools.size() - 1, -1, -1):
		if not is_instance_valid(_pools[i]):
			_pools.remove_at(i)
	if _pools.size() >= POOLS:
		(_pools.pop_front() as Decal).queue_free()
	if _wet == null:
		var img := Image.create(4, 4, false, Image.FORMAT_RGB8)
		img.fill(Color(1.0, 0.10, 0.0))
		_wet = ImageTexture.create_from_image(img)
	var d := Decal.new()
	var k := randi() % 3
	d.texture_albedo = load("res://art/textures/slime_pool_%d.png" % k)
	d.texture_normal = load("res://art/textures/slime_pool_%d_n.png" % k)
	d.texture_orm = _wet
	d.modulate = color
	d.normal_fade = 0.45
	d.upper_fade = 0.05
	d.lower_fade = 0.05
	d.distance_fade_enabled = true
	d.distance_fade_begin = 48.0
	d.distance_fade_length = 14.0
	d.cull_mask = 0xFFFFF & ~Enemy.LAYER
	parent.add_child(d)
	_pools.append(d)
	# Flat to the ground there, and hardly up off it: people walk through it, not wear it.
	var e := size * 0.35
	var up := Vector3(Terrain.height_at(at.x - e, at.z) - Terrain.height_at(at.x + e, at.z), 2.0 * e,
		Terrain.height_at(at.x, at.z - e) - Terrain.height_at(at.x, at.z + e)).normalized()
	var a := randf() * TAU
	var x := Vector3(cos(a), 0.0, sin(a))
	x = (x - up * x.dot(up)).normalized()
	d.global_transform = Transform3D(Basis(x, up, x.cross(up)), Vector3(at.x, y, at.z) - up * 0.28)
	# (The shape's own middle is two thirds of its card.)
	var full := Vector3(size * 1.45, 0.8, size * 1.45 * randf_range(0.8, 1.1))
	d.size = Vector3(full.x * 0.35, full.y, full.z * 0.35)
	var tw := d.create_tween()
	tw.tween_property(d, "size", full, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	# (Bright when it's new, and soon sunk in and dull.)
	tw.tween_property(d, "modulate", Color(color.r * 0.58, color.g * 0.55, color.b * 0.52, color.a), 12.0)
	tw.tween_interval(POOL_LASTS - 12.0)
	tw.tween_property(d, "modulate:a", 0.0, 9.0)
	tw.tween_callback(d.queue_free)

## The Bloated bursting: green-yellow gore, a sickly mist, and a flash; and in the story
## what's left of it on the ground (`mess`).
static func burst(parent: Node, at: Vector3, mess: bool = true) -> void:
	if not ambient and not Net.fx_gate("burst", [at]):
		return
	Feel.shake(0.45, at)
	_meshes()
	emitter(parent, at, _chunk_mesh, Color(0.40, 0.38, 0.20, 1.0), 34, 1.1, Vector3.UP, 75.0, 3.0, 7.5, 12.0, 0.5, 1.5)
	_threads(parent, at, Color(0.45, 0.44, 0.17, 0.95), 26, 0.9, Vector3.UP, 85.0, 3.4, 7.5, 9.0, 0.8, 2.0)
	_gush(parent, at, Vector3.UP, Color(0.40, 0.40, 0.15), 1.4, 9, 88.0)
	_mist(parent, at, Color(0.39, 0.40, 0.20, 0.42), 9, 1.5, 90.0, 0.8, 2.2, -0.3, 1.3, 2.6)
	var flash := OmniLight3D.new()
	# (Pale, and not much of it: a green lamp made greens of what's thrown.)
	flash.light_color = Color(0.96, 0.92, 0.66)
	flash.light_energy = 0.7
	flash.omni_range = 7.0
	parent.add_child(flash)
	flash.global_position = at + Vector3(0.0, 0.5, 0.0)
	var tw := flash.create_tween()
	tw.tween_property(flash, "light_energy", 0.0, 0.45)
	tw.tween_callback(flash.queue_free)
	if mess:
		_pool(parent, at, BILE, 2.5)

## Spray of droplets when something is struck.
static func spray(parent: Node, at: Vector3, dir: Vector3, color: Color) -> void:
	if not ambient and not Net.fx_gate("spray", [at, dir, color]):
		return
	_meshes()
	_threads(parent, at, Color(color.r, color.g, color.b, 0.95), 16, 0.55, (dir + Vector3.UP * 0.6).normalized(), 35.0, 2.0, 4.0, 9.0, 0.5, 1.1)

## Blood out of something the size of a house: thick ropes and gobbets of it, big enough to
## see from the lamp room.
static func gout(parent: Node, at: Vector3, dir: Vector3, color: Color) -> void:
	_meshes()
	for k in 2:
		var p := emitter(parent, at, _thread_mesh, Color(color.r, color.g, color.b, 0.97), 22 if k == 0 else 40, 1.1, dir, 34.0 + 14.0 * float(k), 2.0, 8.5 + 2.0 * float(k), 9.0, 0.45, 1.6)
		if p:
			p.draw_pass_1 = flying("slime", 0.06, 0.44, 0.0022) if k == 0 else flying("slime", 0.028, 0.24, 0.0012)
			p.explosiveness = 0.86

## Where a blow lands: a quick pale spark-burst and a spit of droplets thrown on along
## the blow (`dir`), bigger for a heavy one. Drawn on the machine that dealt the blow only
## (the host on a LAN; the clients see the spray that goes with it).
static func impact(parent: Node, at: Vector3, dir: Vector3, color: Color, heavy: bool = false) -> void:
	if parent == null or not parent.is_inside_tree() or (Net.playing() and not Net.is_host()):
		return
	_meshes()
	var d := Vector3(dir.x, 0.0, dir.z)
	d = (d.normalized() + Vector3.UP * 0.35).normalized() if d.length() > 0.01 else Vector3.UP
	var k := 1.6 if heavy else 1.0
	emitter(parent, at, _drop_mesh, Color(1.0, 0.96, 0.82, 1.0), int(10 * k), 0.22, d, 55.0, 4.0 * k, 7.0 * k, 3.0, 0.25, 0.5, true, false, 3.0)
	emitter(parent, at, _drop_mesh, Color(color.r, color.g, color.b, 0.95), int(8 * k), 0.5, d, 25.0, 3.0 * k, 5.5 * k, 9.0, 0.5, 1.0)

## A puff of steam and embers from a creature being burned by the focused beam.
static func steam(parent: Node, at: Vector3, thin: bool = false) -> void:
	if not ambient and not Net.fx_gate("steam", [at]):
		return
	_meshes()
	_soft_burst(parent, at, Color(0.24, 0.225, 0.20, 0.34) if thin else Color(0.88, 0.85, 0.8, 0.55), 4, 1.4, 20.0, 0.8, 1.5, 0.4, 0.7, 1.2)
	if thin:
		# (It comes thick and fast, out in the light: a scrap or two, or they run together
		# into one white blot over its head.)
		if randf() < 0.6:
			emitter(parent, at, _drop_mesh, Color(1.0, 0.46, 0.12, 1.0), 2, 0.9, Vector3.UP, 60.0, 1.2, 3.4, -0.5, 0.4, 0.8, true, false, 1.6)
		return
	emitter(parent, at, _drop_mesh, Color(1.0, 0.6, 0.2, 1.0), 4, 0.8, Vector3.UP, 40.0, 1.0, 2.5, -0.5, 0.4, 0.8, true, false, 3.0)

## A few glowing embers spat out of something burning.
static func embers(parent: Node, at: Vector3) -> void:
	if not ambient and not Net.fx_gate("embers", [at]):
		return
	_meshes()
	emitter(parent, at, _drop_mesh, Color(1.0, 0.55, 0.15, 1.0), 6, 0.7, Vector3.UP, 60.0, 1.5, 3.5, 6.0, 0.25, 0.5, true, false, 5.0)

## The cloud of steam as a burnt creature dies: a big soft billow and a spray of embers.
## `thin`: less of it and greyer, where many go up at once and it mustn't hide them.
static func steam_burst(parent: Node, at: Vector3, thin: bool = false) -> void:
	if not ambient and not Net.fx_gate("steam_burst", [at]):
		return
	_meshes()
	if thin:
		_soft_burst(parent, at, Color(0.26, 0.25, 0.235, 0.42), 6, 1.3, 50.0, 1.4, 3.6, 1.4, 0.8, 1.7)
	else:
		_soft_burst(parent, at, Color(0.9, 0.88, 0.84, 0.75), 16, 2.2, 60.0, 1.0, 3.0, 0.6, 1.4, 2.6)
	emitter(parent, at, _drop_mesh, Color(1.0, 0.6, 0.2, 1.0), 24, 1.0, Vector3.UP, 80.0, 2.0, 5.0, 6.0, 0.3, 0.7, true, false, 5.0)

static func _soft_burst(parent: Node, at: Vector3, color: Color, amount: int, lifetime: float, spread: float,
		vmin: float, vmax: float, lift: float, smin: float, smax: float) -> void:
	var p := emitter(parent, at, soft_puff(), color, amount, lifetime, Vector3.UP, spread, vmin, vmax, -lift, smin, smax, true, true)
	if p:
		p.material_override = null
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static var _smoulder: GradientTexture1D
static var _swells_t: CurveTexture

# Smoke spreading as it goes up.
static func _swells() -> CurveTexture:
	if _swells_t == null:
		var c := Curve.new()
		c.max_value = 3.0
		c.add_point(Vector2(0.0, 0.5))
		c.add_point(Vector2(0.25, 1.1))
		c.add_point(Vector2(1.0, 2.7))
		_swells_t = CurveTexture.new()
		_swells_t.curve = c
	return _swells_t

## Something going up in flames: billows of fire that burn down to black smoke, burning
## scraps thrown out in arcs, and the light of it all round. `size`: its radius (m). (Each
## machine makes its own, as it does the bottle that did it.)
static func fireball(parent: Node, at: Vector3, size: float = 2.2) -> void:
	_meshes()
	var fire := emitter(parent, at + Vector3(0.0, 0.3, 0.0), PixelFire.quad(2), Color.WHITE, 18, 0.9, Vector3.UP, 85.0, size * 0.9, size * 2.4, -2.5, size * 0.55, size * 1.05, true, true)
	if fire == null:
		return
	fire.material_override = null
	var pm := fire.process_material as ParticleProcessMaterial
	pm.angular_velocity_min = 0.0
	pm.angular_velocity_max = 0.0
	pm.damping_min = 3.0
	pm.damping_max = 6.0
	# The smoke comes up out of it, lit red underneath to begin with.
	# (A great many, run together: a few big ones were lumps hanging in the sky.)
	var dark := emitter(parent, at + Vector3(0.0, 0.8, 0.0), thick_puff(), Color.WHITE, 60, 3.4, Vector3.UP, 20.0, 1.0, 3.6, -0.7, size * 0.30, size * 0.50, true, true)
	dark.material_override = null
	dark.explosiveness = 0.55
	dark.set_instance_shader_parameter("wisp", 0.72)
	pm = dark.process_material as ParticleProcessMaterial
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.angular_velocity_min = -28.0
	pm.angular_velocity_max = 28.0
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = size * 0.3
	pm.scale_curve = _swells()
	if _smoulder == null:
		var g := Gradient.new()
		g.set_color(0, Color(0.32, 0.15, 0.06, 0.0))
		g.set_color(1, Color(0.10, 0.095, 0.09, 0.0))
		g.add_point(0.08, Color(0.26, 0.13, 0.06, 0.45))
		g.add_point(0.26, Color(0.10, 0.09, 0.08, 0.50))
		g.add_point(0.60, Color(0.10, 0.095, 0.09, 0.24))
		_smoulder = GradientTexture1D.new()
		_smoulder.gradient = g
	pm.color_ramp = _smoulder
	emitter(parent, at + Vector3(0.0, 0.4, 0.0), _drop_mesh, Color(1.0, 0.6, 0.2, 1.0), 34, 1.0, Vector3.UP, 72.0, size * 1.6, size * 4.4, 10.0, 0.4, 1.0, true, false, 6.0)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.6, 0.25)
	l.omni_range = size * 5.0
	parent.add_child(l)
	l.global_position = at + Vector3(0.0, 1.4, 0.0)
	Look.shine(l, 6.0)
	Shades.flash(l)
	FogBank.blast(at, size * 1.6)
	var tw := l.create_tween()
	tw.tween_method(func(e: float) -> void: Look.shine(l, e), 6.0, 0.0, 0.6)
	tw.tween_callback(l.queue_free)

## Splinters off a fence or building being battered.
static func splinters(parent: Node, at: Vector3) -> void:
	if not ambient and not Net.fx_gate("splinters", [at]):
		return
	_meshes()
	var p := emitter(parent, at, _sliver_mesh, Color(0.42, 0.31, 0.19, 1.0), 18, 0.8, Vector3.UP, 60.0, 2.0, 4.6, 10.0, 0.5, 1.5)
	if p:
		var pm := p.process_material as ParticleProcessMaterial
		pm.particle_flag_align_y = true
		pm.angular_velocity_min = 0.0
		pm.angular_velocity_max = 0.0

## Dry dust driven out all round something that has come apart, low, and hanging a moment.
## (The fast game's, where every machine makes its own.)
static func dust(parent: Node, at: Vector3, size: float = 1.0) -> void:
	_soft_burst(parent, at, Color(0.40, 0.36, 0.30, 0.5), 9, 1.6, 78.0, 0.7 * size, 2.5 * size, 0.25, 0.8 * size, 1.9 * size)

## Sparks when the lamp is lit.
static func sparks(parent: Node, at: Vector3) -> void:
	if not ambient and not Net.fx_gate("sparks", [at]):
		return
	_meshes()
	emitter(parent, at, _drop_mesh, Color(1.0, 0.75, 0.3, 1.0), 30, 1.0, Vector3.UP, 70.0, 1.5, 4.0, 4.0, 0.3, 0.7, true, false, 4.0)

## A boat's funnel: a dark stream that hangs together as it goes, thinning and widening.
static func funnel_smoke(parent: Node, at: Vector3) -> GPUParticles3D:
	_meshes()
	var p := smoke(parent, at, Color(0.17, 0.17, 0.18, 0.40), 110, 3.4, Vector3(-0.15, 1.0, 0.0).normalized(), 6.0, 1.3, 1.7, 0.0, 1.35, 1.95, true)
	if p:
		# (Run together: a puff at a time it was lumps of coal hanging in the sky.)
		p.set_instance_shader_parameter("wisp", 0.9)
		var c := Curve.new()
		c.max_value = 3.0
		c.add_point(Vector2(0.0, 0.40))
		c.add_point(Vector2(0.22, 1.0))
		c.add_point(Vector2(1.0, 2.6))
		var t := CurveTexture.new()
		t.curve = c
		var pm := p.process_material as ParticleProcessMaterial
		pm.scale_curve = t
		pm.gravity = Weather.WIND_DIR * 0.4
		p.preprocess = 3.4
		p.visibility_aabb = AABB(Vector3(-24, -3, -10), Vector3(34, 16, 20))
	return p

## Continuous chimney smoke: one thin stream, widening and leaning over as it goes.
static func chimney_smoke(parent: Node, at: Vector3) -> GPUParticles3D:
	return _stream(smoke(parent, at, Color(0.50, 0.50, 0.52, 0.50), 46, 6.5, Vector3(0.12, 1.0, 0.04).normalized(), 5.0, 0.62, 0.86, 0.05, 0.60, 0.95, true), 0.16)

## A diesel's exhaust: darker, quick out of the pipe and soon torn away.
static func exhaust(parent: Node, at: Vector3) -> GPUParticles3D:
	return _stream(smoke(parent, at, Color(0.42, 0.42, 0.45, 0.95), 48, 2.8, Vector3(0.12, 1.0, 0.04).normalized(), 7.0, 1.2, 1.7, 0.0, 0.42, 0.62, true), 0.55)

static func _stream(p: GPUParticles3D, wind: float) -> GPUParticles3D:
	if p:
		p.set_instance_shader_parameter("wisp", 1.0)
		# Off down the wind as it rises, and already going when it's first seen.
		var pm := p.process_material as ParticleProcessMaterial
		pm.gravity = Weather.WIND_DIR * wind + Vector3(0.0, 0.03, 0.0)
		var c := Curve.new()
		c.max_value = 3.0
		c.add_point(Vector2(0.0, 0.34))
		c.add_point(Vector2(0.35, 1.0))
		c.add_point(Vector2(1.0, 2.3))
		var t := CurveTexture.new()
		t.curve = c
		pm.scale_curve = t
		p.preprocess = p.lifetime
	return p

## Spray thrown up where swell hits the rocks.
static func sea_spray(parent: Node, at: Vector3) -> void:
	_sheet(parent, at, 0.7, 5)
	_threads(parent, at, Color(0.85, 0.92, 0.95, 0.8), 34, 1.0, Vector3.UP, 34.0, 1.8, 4.2, 8.0, 0.5, 1.3)

## A wave breaking against the cliff foot: torn sheets of white water thrown up it, drops
## flung out of them, spume drifting off down the wind and the foam it leaves. `out`: the
## way off the rock.
static func breaker(parent: Node, at: Vector3, size: float = 1.0, out: Vector3 = Vector3.ZERO) -> void:
	_sheet(parent, at, size, int(6 + 7 * size), out)
	_threads(parent, at + Vector3(0.0, 0.2, 0.0), Color(0.88, 0.93, 0.96, 0.85), int(60 * size), 1.3, (Vector3.UP * 1.6 + out).normalized(), 30.0, 2.6 * size + 1.0, 6.8 * size + 1.0, 9.0, 0.6, 1.9)
	var p := emitter(parent, at + Vector3(0.0, 0.5, 0.0), soft_puff(), Color(0.86, 0.9, 0.93, 0.20), int(4 + 5 * size), 1.9, (Vector3.UP + Weather.WIND_DIR * 0.8).normalized(), 34.0, 0.8, 2.4 * size + 0.4, 0.5, 0.9 * size, 2.1 * size, true, true)
	if p:
		p.material_override = null
	soft_puff()
	if size > 0.5:
		_on_water(parent, Vector3(at.x, Terrain.SEA_LEVEL, at.z) + out * 0.6 * size, _soft_tex, Color(0.84, 0.9, 0.91, 0.7), 1.0 * size, 3.6 * size, 2.8)

static var _sheet_mesh: QuadMesh
static var _sheet_grow: CurveTexture

# Water torn up off the sea: a few gouts of it, each one of the four in the picture
# (shaders/white_water.gdshader), going up whole, tearing into strings and falling back.
static func _sheet(parent: Node, at: Vector3, size: float, amount: int, out: Vector3 = Vector3.ZERO) -> void:
	var p := emitter(parent, at, white_sheet(), Color(0.88, 0.93, 0.95, 0.85), amount, 0.95 + 0.25 * size, (Vector3.UP * 2.0 + out).normalized(), 20.0,
		1.6 * size + 0.8, 4.6 * size + 0.8, 9.0, 0.55 * size, 1.25 * size, true, true, 0.0, Vector3(0.35, 0.05, 0.35) * size)
	if p == null:
		return
	p.material_override = null
	var pm := p.process_material as ParticleProcessMaterial
	pm.angular_velocity_min = -25.0
	pm.angular_velocity_max = 25.0
	pm.angle_min = -16.0
	pm.angle_max = 16.0
	pm.scale_curve = sheet_grow()

## A gout of white water torn up off the sea.
static func white_sheet() -> QuadMesh:
	if _sheet_mesh == null:
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/white_water.gdshader")
		m.set_shader_parameter("bursts", Look.mipped("res://art/textures/whitewater.png"))
		m.set_shader_parameter("noise", HordeFx.noise())
		_sheet_mesh = QuadMesh.new()
		_sheet_mesh.size = Vector2(1.25, 1.5)
		_sheet_mesh.material = m
	return _sheet_mesh

static var _slime_mesh: QuadMesh

## A gob of slime, one of four, that opens into holes and strings as it goes
## (shaders/gush.gdshader). Its particles fly as gob_flight() says.
static func slime_gob() -> QuadMesh:
	if _slime_mesh == null:
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/gush.gdshader")
		m.set_shader_parameter("gouts", Look.mipped("res://art/textures/gush.png"))
		_slime_mesh = QuadMesh.new()
		_slime_mesh.size = Vector2.ONE
		_slime_mesh.material = m
	return _slime_mesh

## How gobs of slime go: laid along the way they're thrown, out of a wound `wide` across,
## held back by the air, stretching.
static func gob_flight(pm: ParticleProcessMaterial, wide: float) -> void:
	pm.particle_flag_align_y = true
	pm.angular_velocity_min = 0.0
	pm.angular_velocity_max = 0.0
	pm.damping_min = 2.0
	pm.damping_max = 5.0
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = wide
	pm.scale_curve = sheet_grow()
	# (Which of the four each one is: the shader reads it.)
	pm.anim_offset_min = 0.0
	pm.anim_offset_max = 1.0

## Slime out of something that's been laid open: `amount` gobs of it, about `size` metres
## long, the way the blow went.
static func gush(parent: Node, at: Vector3, dir: Vector3, color: Color, size: float, amount: int = 3, spread: float = 32.0) -> void:
	if not ambient and not Net.fx_gate("gush", [at, dir, color, size, amount, spread]):
		return
	_gush(parent, at, dir, color, size, amount, spread)

static var _gobs_up := 0.0
static var _gobs_when := 0
## Gobs in the air together before the next lot's cut down (HordeGore.IN_AIR, for the story:
## one of the Bloated going up is nine of them).
const GOBS_UP := 12.0

static func _gush(parent: Node, at: Vector3, dir: Vector3, color: Color, size: float, amount: int, spread: float) -> void:
	var way := dir.normalized() if dir.length() > 0.01 else Vector3.UP
	var now := Engine.get_physics_frames()
	_gobs_up = _gobs_up * exp(-float(maxi(0, now - _gobs_when)) / (0.55 * float(Engine.physics_ticks_per_second))) + float(amount)
	_gobs_when = now
	amount = maxi(1, roundi(float(amount) * pow(minf(1.0, GOBS_UP / _gobs_up), 1.3)))
	var p := emitter(parent, at, slime_gob(), Color(color.r, color.g, color.b, 0.95), amount, 0.6, way, spread,
		1.6 * sqrt(size), 5.2 * sqrt(size), 9.0, 0.55 * size, size, true, true)
	if p == null:
		return
	p.material_override = null
	p.explosiveness = 1.0
	gob_flight(p.process_material, 0.1 * size)

static func sheet_grow() -> CurveTexture:
	if _sheet_grow == null:
		# (Up all at once: it's thrown.)
		var c := Curve.new()
		c.max_value = 1.4
		c.add_point(Vector2(0.0, 0.42), 0.0, 5.0)
		c.add_point(Vector2(0.22, 0.95), 1.4, 1.4)
		c.add_point(Vector2(1.0, 1.35))
		_sheet_grow = CurveTexture.new()
		_sheet_grow.curve = c
	return _sheet_grow
