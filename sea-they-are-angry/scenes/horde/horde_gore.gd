class_name HordeGore
extends Node3D
## The mess. Everything a creature leaves when it's killed in the fast game: a spray of
## slime and meat thrown the way the blow went, a stain on the stones that stays, bits
## of it lying about, and, when it's blown apart (a shotgun at arm's length, a harpoon,
## a blast, the light), nothing left standing at all. Also the big bangs: a fireball,
## a ring, a column of smoke, a scorch.
##
## All of it is pooled or drawn in batches (a few dozen particle emitters used in turn,
## three multimeshes for stains, streaks and litter), so a wave of a hundred dying costs
## no more to draw than one.

const SPRAYS := 28
const BLASTS := 6
const STAINS := 520
const LITTER := 700
const SMOKES := 8

var field: HordeField
var _sprays: Array[GPUParticles3D] = []
var _chunks: Array[GPUParticles3D] = []
var _mists: Array[GPUParticles3D] = []
var _gouts: Array[GPUParticles3D] = []
var _next := 0
var _stains: MultiMesh
var _stain_n := 0
var _slime: ShaderMaterial
## The slime's clock: a pool spreads, and dries, from when it was laid.
var _now := 0.0
## Deaths' worth of slime in the air now.
var _up := 0.0
var _litter: MultiMesh
var _litter_n := 0
var _fireballs: Array = []
var _fire_n := 0
var _smokes: Array[GPUParticles3D] = []
var _smoke_n := 0
var _debris: Array[GPUParticles3D] = []
var _billows: Array[GPUParticles3D] = []
var _streaks: Array[GPUParticles3D] = []
var _skirts: Array[GPUParticles3D] = []
var _lights: Array[OmniLight3D] = []
var _light_t := PackedFloat32Array()
## Slime on the glass: [seat rect-less] blobs the HUD draws (HordeHud reads and ages them).
var lens: Array = []
## The most of it at once.
const LENS := 10
## How dark it lies on the stones (the lamps' shine on it does the rest).
const STAIN_DARK := 0.30
## Thrown as wide as this (degrees), it goes every way.
const ALL_ROUND := 80.0
## How many deaths' worth of it can hang in the air together before the next ones throw up
## less, and how long one's worth is up there (s). (A whole rank burst at once was a hedge
## of it across the quay, with the ones still coming hidden behind.) What's on the ground
## and on the stones isn't cut: that's the mess.
const IN_AIR := 2.0
const AIR_TIME := 0.55

func _ready() -> void:
	name = "HordeGore"
	# Slime comes out in gobs that tear as they go, with drops flung clear of them; meat as
	# torn lumps.
	var drop := FX.flying("slime", 0.0065, 0.045, 0.0008)
	var chunk := FX.lump(0.62)
	var puff := FX.soft_puff()
	for i in SPRAYS:
		# (A dozen, and quick to be gone. Thirty of them hanging about where each one stood,
		# and eight shot down together were a hedge.)
		var spray := _emitter(drop, 12, 0.7, 15.0, 0.5, 1.9, false)
		var flung := spray.process_material as ParticleProcessMaterial
		flung.particle_flag_align_y = true
		flung.angular_velocity_min = 0.0
		flung.angular_velocity_max = 0.0
		# (From all over the hole in it: from one point they stand out like a tuft of grass.)
		flung.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		flung.emission_sphere_radius = 0.16
		spray.material_override = null
		_sprays.append(spray)
		var sheet := _emitter(FX.slime_gob(), 4, 0.6, 9.0, 0.6, 1.05, true)
		FX.gob_flight(sheet.process_material as ParticleProcessMaterial, 0.10)
		sheet.explosiveness = 1.0
		sheet.material_override = null
		_gouts.append(sheet)
		_chunks.append(_emitter(chunk, 12, 1.2, 14.0, 0.4, 1.25, false))
		_mists.append(_emitter(puff, 7, 0.8, -0.4, 0.7, 1.6, true))
	for i in BLASTS:
		_debris.append(_emitter(chunk, 46, 1.5, 13.0, 0.4, 1.5, false))
		# The fireball: rolling billows of the fire shader, burning down to smoke.
		var bq := QuadMesh.new()
		bq.size = Vector2.ONE
		var bl := _emitter(bq, 20, 0.95, -2.5, 1.8, 3.4, true)
		bl.material_override = PixelFire.material(2)
		var bpm := bl.process_material as ParticleProcessMaterial
		bpm.scale_curve = FX._grow()
		bpm.damping_min = 5.0
		bpm.damping_max = 9.0
		bpm.angular_velocity_min = 0.0
		bpm.angular_velocity_max = 0.0
		_billows.append(bl)
		# Burning scraps thrown out in arcs.
		var st := _emitter(FX.flying("spark", 0.006, 0.5, 0.0009), 46, 0.9, 11.0, 0.5, 1.2, false)
		(st.process_material as ParticleProcessMaterial).particle_flag_align_y = true
		(st.process_material as ParticleProcessMaterial).angular_velocity_min = 0.0
		(st.process_material as ParticleProcessMaterial).angular_velocity_max = 0.0
		st.material_override = null
		st.set_instance_shader_parameter("heat", 6.0)
		_streaks.append(st)
		_skirts.append(_skirt())
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.6, 0.25)
		l.omni_range = 16.0
		Look.shine(l, 0.0)
		add_child(l)
		_lights.append(l)
		var ball := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 1.0
		s.height = 2.0
		s.radial_segments = 24
		s.rings = 12
		ball.mesh = s
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/flash_ball.gdshader")
		ball.material_override = mat
		ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ball.visible = false
		add_child(ball)
		_fireballs.append([ball, 0.0, 1.0, Color.WHITE])
	_light_t.resize(BLASTS)
	for i in SMOKES:
		# Thick and black, rolling up off it and spreading: lit, so the fire under it and the
		# lamps show in it.
		var sm := _emitter(FX.thick_puff(), 38, 3.6, -1.1, 1.7, 3.2, true)
		sm.material_override = null
		sm.explosiveness = 0.74
		var spm := sm.process_material as ParticleProcessMaterial
		spm.scale_curve = _swell()
		spm.angular_velocity_min = -28.0
		spm.angular_velocity_max = 28.0
		spm.angle_min = -180.0
		spm.angle_max = 180.0
		spm.damping_min = 1.4
		spm.damping_max = 2.4
		spm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		spm.emission_sphere_radius = 0.7
		spm.color_ramp = _smoulder()
		_smokes.append(sm)
	_build_stains()
	_build_litter()

func _emitter(mesh: Mesh, amount: int, life: float, gravity: float, s0: float, s1: float, soft: bool) -> GPUParticles3D:
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.UP
	pm.spread = 55.0
	pm.initial_velocity_min = 2.0
	pm.initial_velocity_max = 6.5
	pm.gravity = Vector3(0.0, -gravity, 0.0)
	pm.scale_min = s0
	pm.scale_max = s1
	pm.angular_velocity_min = -400.0
	pm.angular_velocity_max = 400.0
	pm.damping_min = 0.4
	pm.damping_max = 1.4
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 1))
	ramp.add_point(0.75, Color(1, 1, 1, 0.9 if not soft else 0.35))
	ramp.set_color(ramp.get_point_count() - 1, Color(1, 1, 1, 0))
	var rt := GradientTexture1D.new()
	rt.gradient = ramp
	pm.color_ramp = rt
	var p := GPUParticles3D.new()
	p.process_material = pm
	p.draw_pass_1 = mesh
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if soft:
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_texture = FX._soft_tex
	else:
		# (Solid, so it can't fade: it goes to nothing in its last quarter.)
		pm.scale_curve = FX.gone()
	p.material_override = mat if soft else FX.scrap()
	p.amount = amount
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 0.95
	p.emitting = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-9, -3, -9), Vector3(18, 16, 18))
	add_child(p)
	return p

# The dust and wet a blast drives out along the stones, all round, low.
func _skirt() -> GPUParticles3D:
	var p := _emitter(FX.thick_puff(), 30, 1.25, -0.25, 0.8, 1.5, true)
	p.material_override = null
	var pm := p.process_material as ParticleProcessMaterial
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_height = 0.1
	pm.emission_ring_radius = 1.0
	pm.emission_ring_inner_radius = 0.6
	pm.direction = Vector3.UP
	pm.spread = 8.0
	pm.initial_velocity_min = 0.1
	pm.initial_velocity_max = 0.9
	pm.radial_velocity_min = 7.0
	pm.radial_velocity_max = 11.5
	var slow := Curve.new()
	slow.add_point(Vector2(0.0, 1.0))
	slow.add_point(Vector2(0.18, 0.42))
	slow.add_point(Vector2(0.5, 0.10))
	slow.add_point(Vector2(1.0, 0.02))
	var ct := CurveTexture.new()
	ct.curve = slow
	pm.radial_velocity_curve = ct
	pm.scale_curve = _swell()
	pm.angular_velocity_min = -30.0
	pm.angular_velocity_max = 30.0
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.color = Color(0.36, 0.34, 0.32, 0.62)
	pm.color_ramp = _smoulder()
	return p

# Big at once, and still growing as it goes.
func _swell() -> CurveTexture:
	var c := Curve.new()
	c.add_point(Vector2(0.0, 0.35))
	c.add_point(Vector2(0.12, 0.85))
	c.add_point(Vector2(1.0, 1.5))
	var t := CurveTexture.new()
	t.curve = c
	return t

# Thick at once, thinning slowly, then gone.
func _smoulder() -> GradientTexture1D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.0))
	g.set_color(1, Color(1, 1, 1, 0.0))
	g.add_point(0.06, Color(1, 1, 1, 1.0))
	g.add_point(0.45, Color(1, 1, 1, 0.72))
	var t := GradientTexture1D.new()
	t.gradient = g
	return t

func _fire(p: GPUParticles3D, at: Vector3, dir: Vector3, color: Color, speed: float, spread: float, slowest: float = 0.35) -> void:
	var pm := p.process_material as ParticleProcessMaterial
	pm.direction = dir
	pm.spread = spread
	pm.flatness = 0.0
	if spread >= ALL_ROUND:
		# Out every way and not much up: from overhead it opens like a splash, where what
		# goes up only stands there and grows, like a bush.
		var a := randf() * TAU
		pm.direction = Vector3(cos(a), 0.0, sin(a))
		pm.spread = 180.0
		pm.flatness = 0.68
	pm.initial_velocity_min = speed * slowest
	pm.initial_velocity_max = speed
	pm.color = color
	p.global_position = at
	p.restart()
	p.emitting = true

# ---- a death ----

# How much of what it might throw up the next one does (1: all of it).
func _share(worth: float = 1.0) -> float:
	_up += worth
	return clampf(pow(IN_AIR / maxf(_up, IN_AIR), 1.3), 0.12, 1.0)

## A creature killed at `at`, thrown along `dir` (flat; zero if by nothing in
## particular). `size` its girth in metres, `colour` what's in it, `blown`: nothing left,
## `cooked`: by the light, and most of it went off as steam.
func death(at: Vector3, dir: Vector3, size: float, colour: Color, blown: bool, cooked: bool = false) -> void:
	var i := _next
	_next = (_next + 1) % SPRAYS
	var share := _share() * (0.45 if cooked else 1.0)
	_sprays[i].amount_ratio = share
	_gouts[i].amount_ratio = share
	_mists[i].amount_ratio = maxf(share, 0.3)
	_chunks[i].amount_ratio = maxf(share, 0.35)
	var up := Vector3.UP * 0.9
	var d := (dir.normalized() * 1.2 + up).normalized() if dir.length_squared() > 0.001 else Vector3.UP
	var chest := at + Vector3(0.0, 1.0 * size / 0.42 * 0.6 + 0.4, 0.0)
	var k := 1.7 if blown else 1.0
	_fire(_sprays[i], chest, d, colour, 7.5 * k, 42.0 if not blown else 80.0, 0.4)
	# (Along the blow, more than up: out of the far side of them.)
	_gush(i, chest, dir.normalized() + Vector3.UP * 0.35, colour, size / 0.42 * (1.35 if blown else 1.0), 26.0 if not blown else 80.0)
	_fire(_mists[i], chest, d, Color(colour.r * 0.3, colour.g * 0.3, colour.b * 0.3, 0.45), 2.4 * k, 70.0)
	if blown or size > 0.6:
		_fire(_chunks[i], chest, d, colour.darkened(0.35), 8.5 * k, 60.0 if not blown else 85.0)
	# What's left on the stones: a pool where it fell, a streak thrown on from it, spots.
	stain(at, colour, size * (5.0 if blown else 3.4))
	if dir.length_squared() > 0.001:
		var n := dir.normalized()
		streak(at + n * size * 1.6, n, colour, size * (4.5 if blown else 2.6))
	spatter(at + dir.normalized() * size, colour, size * (9.0 if blown else 5.5))
	for s in (4 if blown else 1):
		var a := randf() * TAU
		var r := randf_range(0.6, 2.4 if blown else 1.4) * maxf(size / 0.42, 1.0)
		stain(at + Vector3(cos(a) * r, 0.0, sin(a) * r), colour, randf_range(0.5, 1.2))
	litter(at, dir, colour, (10 if blown else 3) + int(size * 4.0), 2.6 if blown else 1.2)

# The gobs of it, so many times the size of what comes out of a drowned man.
func _gush(i: int, at: Vector3, dir: Vector3, colour: Color, big: float, spread: float) -> void:
	var pm := _gouts[i].process_material as ParticleProcessMaterial
	var k := clampf(sqrt(big), 0.8, 2.2)
	pm.scale_min = 0.5 * k
	pm.scale_max = 0.95 * k
	_fire(_gouts[i], at, dir.normalized(), colour, 5.2 * k, spread, 0.3)

## A burst of slime with no body to it (a Bloated going up).
func slime_burst(at: Vector3, radius: float, colour: Color) -> void:
	var share := _share(2.0)
	for n in 3:
		var i := _next
		_next = (_next + 1) % SPRAYS
		_sprays[i].amount_ratio = share
		_gouts[i].amount_ratio = share
		_mists[i].amount_ratio = maxf(share, 0.4)
		_chunks[i].amount_ratio = maxf(share, 0.4)
		_fire(_sprays[i], at + Vector3(0.0, 0.9, 0.0), Vector3.UP, colour, 11.0, 85.0, 0.4)
		_gush(i, at + Vector3(0.0, 0.8, 0.0), Vector3.UP, colour, radius * 1.3, 88.0)
		_fire(_chunks[i], at + Vector3(0.0, 0.9, 0.0), Vector3.UP, colour.darkened(0.3), 10.0, 85.0)
		_fire(_mists[i], at + Vector3(0.0, 1.2, 0.0), Vector3.UP, Color(colour.r * 0.33, colour.g * 0.33, colour.b * 0.33, 0.5), 4.0, 90.0)
	stain(at, colour, radius * 1.9)
	for s in 14:
		var a := TAU * float(s) / 14.0 + randf_range(-0.2, 0.2)
		var r := radius * randf_range(0.5, 1.25)
		var p := at + Vector3(cos(a) * r, 0.0, sin(a) * r)
		if s % 2 == 0:
			stain(p, colour, randf_range(0.6, 1.5))
		streak(p, Vector3(cos(a), 0.0, sin(a)), colour, randf_range(1.2, 2.6))
	spatter(at, colour, radius * 3.2)
	litter(at, Vector3.ZERO, colour, 22, radius)

# ---- a blast ----

## A petrol drum or a bomb: fireball, flash, debris, smoke that hangs, a scorch.
func blast(at: Vector3, radius: float) -> void:
	var i := _fire_n
	_fire_n = (_fire_n + 1) % BLASTS
	var fb: Array = _fireballs[i]
	fb[1] = 0.22
	fb[2] = radius * 0.55
	(fb[0] as MeshInstance3D).global_position = at + Vector3(0.0, 0.8, 0.0)
	(fb[0] as MeshInstance3D).visible = true
	_fire(_billows[i], at + Vector3(0.0, 0.6, 0.0), Vector3.UP, Color.WHITE, radius * 2.4, 85.0)
	_fire(_streaks[i], at + Vector3(0.0, 0.5, 0.0), Vector3.UP, Color(1.0, 0.55, 0.2), 14.0, 70.0)
	_skirts[i].global_position = at + Vector3(0.0, 0.25, 0.0)
	_skirts[i].restart()
	_skirts[i].emitting = true
	# Near the quay's edge the sea jumps too.
	if field != null:
		for n in 4:
			var wa := TAU * float(n) / 4.0
			var w := at + Vector3(cos(wa), 0.0, sin(wa)) * radius * 0.9
			if not field.is_open(w.x, w.z) and Terrain.height_at(w.x, w.z) < Terrain.SEA_LEVEL:
				FX.splash(get_parent(), Vector3(w.x, Terrain.SEA_LEVEL, w.z), 1.8)
	_lights[i].global_position = at + Vector3(0.0, 1.6, 0.0)
	Look.shine(_lights[i], 7.0)
	Shades.flash(_lights[i])
	FogBank.blast(at, radius * 1.5)
	_lights[i].omni_range = radius * 4.5
	_light_t[i] = 0.5
	_fire(_debris[i], at + Vector3(0.0, 0.4, 0.0), Vector3.UP, Color(0.12, 0.1, 0.09), 13.0, 75.0)
	var s := _smokes[_smoke_n]
	_smoke_n = (_smoke_n + 1) % SMOKES
	_fire(s, at + Vector3(0.0, 0.9, 0.0), Vector3.UP, Color(0.15, 0.14, 0.135, 0.95), 5.0, 34.0)
	stain(at, Color(0.02, 0.02, 0.02), radius * 1.5, 0.95)
	for n in 10:
		var a := randf() * TAU
		streak(at + Vector3(cos(a), 0.0, sin(a)) * radius * 0.5, Vector3(cos(a), 0.0, sin(a)), Color(0.03, 0.03, 0.03), radius * randf_range(0.7, 1.3))
	FX.sparks(get_parent(), at + Vector3(0.0, 0.6, 0.0))
	FX.embers(get_parent(), at + Vector3(0.0, 0.8, 0.0))

# ---- what stays ----

func _build_stains() -> void:
	_stains = MultiMesh.new()
	_stains.transform_format = MultiMesh.TRANSFORM_3D
	_stains.use_colors = true
	_stains.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	q.orientation = PlaneMesh.FACE_Y
	_slime = ShaderMaterial.new()
	_slime.shader = load("res://shaders/slime.gdshader")
	_slime.set_shader_parameter("shapes", Look.mipped("res://art/textures/slime.png"))
	_slime.render_priority = -1
	q.material = _slime
	_stains.mesh = q
	_stains.instance_count = STAINS
	for i in STAINS:
		_stains.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3.ZERO))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _stains
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(-70, -6, -70), Vector3(140, 24, 140))
	add_child(mmi)

func _ground(x: float, z: float) -> float:
	return field.height(x, z) if field != null else 0.0

# One of the sheet's shapes (0-3 a pool, 4-5 a smear, 6-7 spatter) laid on the ground.
func _lay(shape: int, b: Basis, at: Vector3, colour: Color, alpha: float) -> void:
	_stains.set_instance_transform(_stain_n, Transform3D(b, Vector3(at.x, _ground(at.x, at.z) + 0.035 + 0.00002 * float(_stain_n), at.z)))
	_stains.set_instance_color(_stain_n, Color(colour.r * STAIN_DARK, colour.g * STAIN_DARK, colour.b * STAIN_DARK, alpha))
	_stains.set_instance_custom_data(_stain_n, Color(float(shape), _now, randf(), 0.0))
	_stain_n = (_stain_n + 1) % STAINS

func stain(at: Vector3, colour: Color, size: float, alpha: float = 0.95) -> void:
	# (The shape's own middle is two thirds of its card: the drops round it need the rest.)
	var s := size * 1.45
	_lay(randi() % 4, Basis(Vector3.UP, randf() * TAU).scaled(Vector3(s, 1.0, s * randf_range(0.8, 1.2))), at, colour, alpha)

## Drops of it, flung about.
func spatter(at: Vector3, colour: Color, size: float) -> void:
	_lay(6 + randi() % 2, Basis(Vector3.UP, randf() * TAU).scaled(Vector3(size, 1.0, size)), at, colour, 0.95)

## A long smear thrown along `dir`.
func streak(at: Vector3, dir: Vector3, colour: Color, length: float) -> void:
	var z := dir.normalized()
	var x := Vector3.UP.cross(z).normalized()
	_lay(4 + randi() % 2, Basis(x * length * 0.42 * (1.0 if randf() < 0.5 else -1.0), Vector3.UP, z * length), at, colour, 0.95)

func _build_litter() -> void:
	_litter = MultiMesh.new()
	_litter.transform_format = MultiMesh.TRANSFORM_3D
	_litter.use_colors = true
	var mesh := FX.lump(0.75)
	mesh.surface_set_material(0, FX.scrap())
	_litter.mesh = mesh
	_litter.instance_count = LITTER
	for i in LITTER:
		_litter.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3.ZERO))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _litter
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(-70, -6, -70), Vector3(140, 24, 140))
	add_child(mmi)

## Bits of it lying about where it fell, thrown on a little along `dir`.
func litter(at: Vector3, dir: Vector3, colour: Color, count: int, spread: float) -> void:
	var n := dir.normalized() if dir.length_squared() > 0.001 else Vector3.ZERO
	for i in count:
		var a := randf() * TAU
		var r := sqrt(randf()) * spread
		var p := at + Vector3(cos(a) * r, 0.0, sin(a) * r) + n * randf_range(0.0, spread * 1.4)
		if field != null and not field.is_open(p.x, p.z):
			continue
		var s := randf_range(0.6, 1.7)
		var b := Basis.from_euler(Vector3(randf_range(-0.4, 0.4), randf() * TAU, randf_range(-0.4, 0.4))).scaled(Vector3(s, s * randf_range(0.6, 1.2), s))
		_litter.set_instance_transform(_litter_n, Transform3D(b, Vector3(p.x, _ground(p.x, p.z) + 0.04, p.z)))
		var c := colour.darkened(randf_range(0.62, 0.84)) if randf() < 0.75 else Color(0.27, 0.055, 0.05)
		_litter.set_instance_color(_litter_n, c)
		_litter_n = (_litter_n + 1) % LITTER

## Slime thrown on the glass: `n` blobs of this colour, for the HUD to draw and let run
## (`half`: only on that half of the window, 0 or 1, when there are two on it).
func on_lens(n: int, colour: Color, half: int = -1) -> void:
	for i in n:
		if lens.size() >= LENS:
			lens.pop_front()
		# Round the edges of the view: the middle is for seeing the next one coming.
		var a := randf() * TAU
		var out := randf_range(0.34, 0.52)
		var life := randf_range(2.2, 3.8)
		var x := 0.5 + cos(a) * out
		if half >= 0:
			x = (clampf(x, 0.12, 0.88) + float(half)) * 0.5
		lens.append({"at": Vector2(x, clampf(0.46 + sin(a) * out, 0.02, 0.86)), "size": randf_range(0.28, 0.62) * (1.0 if half < 0 else 0.7), "t": life, "life": life, "colour": colour, "run": randf_range(0.2, 0.9), "seed": randf() * 100.0})

func clear() -> void:
	for i in STAINS:
		_stains.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3.ZERO))
	for i in LITTER:
		_litter.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3.ZERO))
	lens.clear()

func _process(delta: float) -> void:
	_now += delta
	_up *= exp(-delta / AIR_TIME)
	_slime.set_shader_parameter("now", _now)
	for fb: Array in _fireballs:
		if float(fb[1]) <= 0.0:
			continue
		fb[1] = float(fb[1]) - delta
		var ball: MeshInstance3D = fb[0]
		var k := 1.0 - clampf(float(fb[1]) / 0.22, 0.0, 1.0)
		var s := float(fb[2]) * (0.25 + 0.75 * (1.0 - (1.0 - k) * (1.0 - k)))
		ball.scale = Vector3(s, s * 0.8, s)
		(ball.material_override as ShaderMaterial).set_shader_parameter("tint", Color(1.0, lerpf(0.85, 0.3, k), lerpf(0.5, 0.05, k), (1.0 - k) * 0.9))
		if float(fb[1]) <= 0.0:
			ball.visible = false
	for i in BLASTS:
		if _light_t[i] > 0.0:
			_light_t[i] -= delta
			Look.shine(_lights[i], 7.0 * clampf(_light_t[i] / 0.5, 0.0, 1.0))
	for b: Dictionary in lens.duplicate():
		b["t"] = float(b["t"]) - delta
		# It runs down the glass.
		b["at"] = (b["at"] as Vector2) + Vector2(0.0, delta * 0.035)
		if float(b["t"]) <= 0.0:
			lens.erase(b)
