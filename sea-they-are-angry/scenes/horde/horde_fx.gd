class_name HordeFx
extends Node3D
## The fast game's own effects, pooled so a hundred a second cost nothing to make:
## bullet streaks, muzzle flashes (a card and a light), the boathook's swept arc, and
## rings on the ground (a blast, a place to build).

const TRACERS := 64
const FLASHES := 6

var _tracers: Array[MeshInstance3D] = []
var _tracer_t := PackedFloat32Array()
var _tracer_len := PackedFloat32Array()
var _next_tracer := 0
var _flashes: Array[OmniLight3D] = []
var _cards: Array[MeshInstance3D] = []
var _flash_t := PackedFloat32Array()
var _next_flash := 0
## Fire standing out of the muzzle for an instant (the fire shader's jet, laid down the aim).
var _tongues: Array = []
var _next_tongue := 0
## Where a shot strikes stone: streaks of spark thrown back off it, and a puff of dust.
var _sparks: Array[GPUParticles3D] = []
var _dust: Array[GPUParticles3D] = []
var _next_spark := 0
## Gun smoke, drifting off the muzzle.
var _reek: Array[GPUParticles3D] = []
var _next_reek := 0
## Spent brass: thrown out, bounced, and left lying.
const BRASS := 140
var _brass: MultiMesh
var _brass_at: Array = []
var _next_brass := 0
var field: HordeField
var _arcs: Array = []
var _rings: Array = []
static var _shock: ShaderMaterial
static var _swing: ShaderMaterial
static var _fan: ArrayMesh
static var _noise: NoiseTexture2D
static var _card: QuadMesh

func _ready() -> void:
	name = "HordeFx"
	_build_more()
	var box := BoxMesh.new()
	box.size = Vector3(0.05, 0.05, 1.0)
	_tracer_t.resize(TRACERS)
	_tracer_len.resize(TRACERS)
	for i in TRACERS:
		var mi := MeshInstance3D.new()
		mi.mesh = box
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.disable_fog = true   # (added over what has had the fog already)
		mat.albedo_color = Color(1.0, 0.9, 0.6)
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_tracers.append(mi)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.6, 0.6)
	_flash_t.resize(FLASHES)
	for i in FLASHES:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.78, 0.42)
		l.omni_range = 6.5
		Look.shine(l, 0.0)
		add_child(l)
		_flashes.append(l)
		var c := MeshInstance3D.new()
		c.mesh = quad
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.disable_fog = true   # (added over what has had the fog already)
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.albedo_texture = _star()
		mat.albedo_color = Color(1.0, 0.85, 0.55)
		c.material_override = mat
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c.visible = false
		add_child(c)
		_cards.append(c)

func _exit_tree() -> void:
	for t: Array in _tongues:
		if is_instance_valid(t[0]):
			(t[0] as Node).queue_free()

func _build_more() -> void:
	for i in 6:
		_tongues.append([PixelFire.jet(self), 0.0, 0.0])
	for i in 10:
		_sparks.append(_burst(FX.flying("spark", 0.0035, 0.2, 0.0005), 11, 0.3, 9.0, true, Color(1.0, 0.6, 0.22, 0.95), 3.5))
		_dust.append(_burst(FX.soft_puff(), 5, 0.7, -0.3, false, Color(0.46, 0.44, 0.4, 0.4), 0.0))
	for i in 8:
		_reek.append(_burst(FX.soft_puff(), 3, 1.1, -0.5, false, Color(0.40, 0.41, 0.45, 0.17), 0.0))
	_brass = MultiMesh.new()
	_brass.transform_format = MultiMesh.TRANSFORM_3D
	_brass.use_colors = true
	var c := CylinderMesh.new()
	c.top_radius = 0.016
	c.bottom_radius = 0.016
	c.height = 0.06
	c.radial_segments = 6
	c.rings = 0
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.metallic = 0.8
	m.roughness = 0.3
	c.material = m
	_brass.mesh = c
	_brass.instance_count = BRASS
	for i in BRASS:
		_brass.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3.ZERO))
		_brass_at.append(null)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _brass
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(-70, -6, -70), Vector3(140, 24, 140))
	add_child(mmi)

# A pooled one-shot emitter. `along`: each piece laid along the way it flies (a streak).
func _burst(mesh: Mesh, amount: int, life: float, gravity: float, along: bool, colour: Color, glow: float) -> GPUParticles3D:
	var pm := ParticleProcessMaterial.new()
	pm.spread = 45.0
	pm.initial_velocity_min = 3.0 if along else 0.4
	pm.initial_velocity_max = 9.0 if along else 1.6
	pm.gravity = Vector3(0.0, -gravity, 0.0)
	pm.scale_min = 0.5
	pm.scale_max = 1.2
	pm.particle_flag_align_y = along
	pm.color_ramp = FX._fade(colour)
	if not along:
		pm.scale_curve = FX._grow()
		pm.angle_min = -180.0
		pm.angle_max = 180.0
		pm.damping_min = 1.0
		pm.damping_max = 2.0
	var p := GPUParticles3D.new()
	p.process_material = pm
	p.draw_pass_1 = mesh
	if glow > 0.0:
		p.set_instance_shader_parameter("heat", glow)
	p.amount = amount
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 1.0
	p.emitting = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-4, -3, -4), Vector3(8, 7, 8))
	add_child(p)
	return p

func _set_off(p: GPUParticles3D, at: Vector3, dir: Vector3) -> void:
	(p.process_material as ParticleProcessMaterial).direction = dir
	p.global_position = at
	p.restart()
	p.emitting = true

## A shot striking a wall: `dir` the way it was going.
func strike(at: Vector3, dir: Vector3) -> void:
	var back := (-dir + Vector3.UP * 0.5).normalized()
	_set_off(_sparks[_next_spark], at - dir * 0.15, back)
	_set_off(_dust[_next_spark], at - dir * 0.2, back)
	_next_spark = (_next_spark + 1) % _sparks.size()

## A spent case out of the gun's right side.
func eject(at: Vector3, right: Vector3, big: bool, size: float = 1.0) -> void:
	var i := _next_brass
	_next_brass = (_next_brass + 1) % BRASS
	_brass_at[i] = [at, right * randf_range(1.4, 2.6) + Vector3(randf_range(-0.4, 0.4), randf_range(1.6, 2.8), randf_range(-0.4, 0.4)),
		Vector3(randf_range(-14.0, 14.0), randf_range(-14.0, 14.0), randf_range(-14.0, 14.0)), Vector3.ZERO, 0, (1.5 if big else 1.0) * size]
	_brass.set_instance_color(i, Color(0.75, 0.16, 0.12) if big else Color(0.95, 0.74, 0.32))

func _run_brass(delta: float) -> void:
	for i in BRASS:
		var b = _brass_at[i]
		if b == null:
			continue
		b[1] += Vector3.DOWN * 12.0 * delta
		b[0] += b[1] * delta
		b[3] += b[2] * delta
		var floor_y: float = field.height(b[0].x, b[0].z) + 0.03 if field != null and field.is_open(b[0].x, b[0].z) else -50.0
		if b[0].y < floor_y:
			b[0].y = floor_y
			b[4] += 1
			b[1] = Vector3(b[1].x * 0.45, absf(b[1].y) * 0.35, b[1].z * 0.45)
			b[2] *= 0.5
		var rest: bool = b[4] >= 3
		var e: Vector3 = b[3] if not rest else Vector3(PI * 0.5, b[3].y, 0.0)
		_brass.set_instance_transform(i, Transform3D(Basis.from_euler(e).scaled(Vector3.ONE * float(b[5])), b[0]))
		if rest or b[0].y < -10.0:
			_brass_at[i] = null

static func _star() -> ImageTexture:
	var n := 48
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var p := (Vector2(x, y) + Vector2(0.5, 0.5)) / float(n) * 2.0 - Vector2.ONE
			var r := p.length()
			var a := atan2(p.y, p.x)
			var spikes := pow(absf(cos(a * 2.5)), 6.0)
			var v := clampf((1.0 - r) * (0.55 + 0.9 * spikes), 0.0, 1.0)
			v = v * v * 1.6
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf(v, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)

## A bullet's streak from a to b, gone in `life` seconds.
func tracer(a: Vector3, b: Vector3, color: Color, life: float = 0.08) -> void:
	var d := b - a
	var l := d.length()
	if l < 0.3:
		return
	var mi := _tracers[_next_tracer]
	_tracer_t[_next_tracer] = life
	_tracer_len[_next_tracer] = life
	_next_tracer = (_next_tracer + 1) % TRACERS
	var z := d / l
	var x := z.cross(Vector3.UP).normalized()
	var y := x.cross(z)
	mi.global_transform = Transform3D(Basis(x, y, z * l), (a + b) * 0.5)
	(mi.material_override as StandardMaterial3D).albedo_color = color
	mi.visible = true

## A muzzle flash at a gun's tip.
func flash(at: Vector3, dir: Vector3, size: float = 1.0) -> void:
	var t: Array = _tongues[_next_tongue]
	_next_tongue = (_next_tongue + 1) % _tongues.size()
	t[1] = 0.06
	PixelFire.aim_jet(t[0], at - dir * 0.05, dir, 0.62 * size * randf_range(0.8, 1.2), 0.34 * size)
	((t[0] as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("brightness", 1.6)
	(t[0] as MeshInstance3D).set_instance_shader_parameter("seed", randf() * 10.0)
	(t[0] as MeshInstance3D).visible = true
	_set_off(_reek[_next_reek], at + dir * 0.3, dir)
	_next_reek = (_next_reek + 1) % _reek.size()
	var i := _next_flash
	_next_flash = (_next_flash + 1) % FLASHES
	_flash_t[i] = 0.07
	# Back from the muzzle and up: it lights the shooter and the street, and doesn't burn
	# a white hole in a wall they stand close to.
	_flashes[i].global_position = at - dir * 0.6 + Vector3(0.0, 0.5, 0.0)
	Look.shine(_flashes[i], 1.5)
	Shades.flash(_flashes[i])
	_cards[i].global_position = at + dir * 0.15
	_cards[i].scale = Vector3.ONE * randf_range(0.55, 0.85) * size
	_cards[i].visible = true

## The blur behind the boathook as `who` brings it round, `reach` metres out and this far each
## side of where they're aiming (shaders/swing_arc.gdshader). It goes with them, and with the
## hook's own head: from the left round to the right, or `from_right` the other way about.
func arc(who: Fighter, reach: float, half_deg: float, from_right: bool = false) -> void:
	if _swing == null:
		_swing = ShaderMaterial.new()
		_swing.shader = load("res://shaders/swing_arc.gdshader")
		_swing.set_shader_parameter("noise", noise())
		_swing.set_shader_parameter("half_arc", half_deg)
		_fan = _make_fan(half_deg)
	var mi := MeshInstance3D.new()
	mi.mesh = _fan
	mi.material_override = _swing
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var a := [mi, 0.0, who, Vector3(-reach if from_right else reach, 1.0, reach), 0.0]
	_arcs.append(a)
	_with_hook(a, 0.0)

# It starts when the hook does (they're winding up till then), goes round as its head goes
# round, and when that's as good as stopped what's left of it thins out (1 to 1.5).
const SWING_BEFORE := 0.07
const SWING_AFTER := 0.1
const HALF_SWING := 95.0

func _with_hook(a: Array, delta: float) -> void:
	var mi: MeshInstance3D = a[0]
	var who: Fighter = a[2]
	var size: Vector3 = a[3]
	mi.global_transform = Transform3D(Basis(Vector3.UP, atan2(who.aim.x, who.aim.z)) * Basis.from_scale(size), who.global_position + Vector3(0.0, 0.9, 0.0))
	mi.visible = who.lands_in() <= SWING_BEFORE
	if who.lands_in() <= 0.0:
		a[4] = float(a[4]) + delta
	if float(a[4]) > SWING_AFTER:
		a[1] = maxf(float(a[1]), 1.0) + delta / 0.2
	elif mi.visible:
		var to := who.hook_head() - who.global_position
		var left := rad_to_deg(who.aim.signed_angle_to(Vector3(to.x, 0.0, to.z), Vector3.UP)) * signf(size.x)
		a[1] = maxf(float(a[1]), clampf((HALF_SWING - left) / (2.0 * HALF_SWING), 0.0, 1.0))
	mi.set_instance_shader_parameter("swung", float(a[1]))

# A metre out, about +z.
static func _make_fan(half_deg: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 24
	for i in n:
		var u0 := float(i) / float(n)
		var u1 := float(i + 1) / float(n)
		for c: Vector2 in [Vector2(u0, 0.0), Vector2(u0, 1.0), Vector2(u1, 1.0), Vector2(u0, 0.0), Vector2(u1, 1.0), Vector2(u1, 0.0)]:
			var way := deg_to_rad(lerpf(-half_deg, half_deg, c.x))
			var out := lerpf(0.3, 1.0, c.y)
			st.set_uv(c)
			st.add_vertex(Vector3(sin(way) * out, 0.0, cos(way) * out))
	return st.commit()

## Soft, even noise, for what's drawn on the ground.
static func noise() -> NoiseTexture2D:
	if _noise == null:
		var n := FastNoiseLite.new()
		n.seed = 5
		n.frequency = 0.03
		_noise = NoiseTexture2D.new()
		_noise.width = 128
		_noise.height = 128
		_noise.seamless = true
		_noise.noise = n
	return _noise

## A shock spreading over the ground (a burst, a bomb): shaders/shock.gdshader.
func ring(at: Vector3, radius: float, color: Color, life: float = 0.35) -> void:
	if _shock == null:
		_shock = ShaderMaterial.new()
		_shock.shader = load("res://shaders/shock.gdshader")
		_shock.set_shader_parameter("noise", noise())
		_card = QuadMesh.new()
		_card.size = Vector2(2.0, 2.0)
		_card.orientation = PlaneMesh.FACE_Y
	var mi := MeshInstance3D.new()
	mi.mesh = _card
	mi.material_override = _shock
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = at + Vector3(0.0, 0.12, 0.0)
	mi.scale = Vector3(0.2, 1.0, 0.2)
	mi.set_instance_shader_parameter("tint", color)
	mi.set_instance_shader_parameter("seed", randf())
	_rings.append([mi, life, life, radius])

func _process(delta: float) -> void:
	_run_brass(delta)
	for t: Array in _tongues:
		if float(t[1]) > 0.0:
			t[1] = float(t[1]) - delta
			if float(t[1]) <= 0.0:
				(t[0] as MeshInstance3D).visible = false
	for i in TRACERS:
		if _tracer_t[i] > 0.0:
			_tracer_t[i] -= delta
			var mi := _tracers[i]
			if _tracer_t[i] <= 0.0:
				mi.visible = false
			else:
				(mi.material_override as StandardMaterial3D).albedo_color.a = _tracer_t[i] / _tracer_len[i]
	for i in FLASHES:
		if _flash_t[i] > 0.0:
			_flash_t[i] -= delta
			if _flash_t[i] <= 0.0:
				Look.shine(_flashes[i], 0.0)
				_cards[i].visible = false
	for a: Array in _arcs.duplicate():
		if is_instance_valid(a[2]):
			_with_hook(a, delta)
		if float(a[1]) >= 1.5 or not is_instance_valid(a[2]):
			(a[0] as Node).queue_free()
			_arcs.erase(a)
	for r: Array in _rings.duplicate():
		r[1] = float(r[1]) - delta
		var mi: MeshInstance3D = r[0]
		var k := 1.0 - clampf(float(r[1]) / float(r[2]), 0.0, 1.0)
		var s := lerpf(0.2, float(r[3]), 1.0 - (1.0 - k) * (1.0 - k))
		mi.scale = Vector3(s, 1.0, s)
		mi.set_instance_shader_parameter("age", k)
		if float(r[1]) <= 0.0:
			mi.queue_free()
			_rings.erase(r)
