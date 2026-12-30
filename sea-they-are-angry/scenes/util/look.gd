class_name Look
extends RefCounted
## Shared helpers for the painted low-poly look: vertex-colour materials,
## faceted rocks, and a few palette constants.

const WOOD := Color(0.36, 0.27, 0.18)
const WOOD_PALE := Color(0.58, 0.53, 0.45)
const STONE := Color(0.44, 0.44, 0.42)
const MOSS := Color(0.30, 0.38, 0.18)
const RUST := Color(0.48, 0.26, 0.15)

static func vertex_mat(roughness: float = 0.92) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	# Vertex colours (ours and the GLBs') are authored in sRGB.
	m.vertex_color_is_srgb = true
	m.roughness = roughness
	return m

const TEX := "res://art/textures/%s_%s.png"
## The game's surfaces, real stone, slate, timber, iron and ground
## (art/source/textures/build_scans.py), three pictures to each: "albedo", "normal" and
## "orh": red is how much sky gets into it (metals: where they're bare), green how rough
## it is, blue how high it stands.
const SCAN := "res://art/textures/scans/%s_%s.jpg"
## How many times as much of a wall there is in one of those as in a tile of the painted
## picture it took over from, which is what the game's `tile`s are given in.
const SPREAD := {"harl": 2.0, "rubble": 1.5, "slate": 2.0, "pantile": 2.0, "brick": 1.3, "planks": 1.8}
## The green's average: what a surface's roughness is worked out against.
const ROUGH := 0.85
const BARE := ["corrugated", "rust"]
## How much of its roughness each keeps in the wet: slates and iron shine, sacking doesn't.
const KEEPS := {
	"slate": 0.62, "pantile": 0.5, "corrugated": 0.5, "tarfelt": 0.45, "rust": 0.7, "ashlar": 0.5, "dressed": 0.55, "granite": 0.5,
	"rubble": 0.62, "brick": 0.62, "concrete": 0.55, "harl": 0.7, "planks": 0.66, "timber": 0.68, "hullpaint": 0.6, "rock": 0.45, "dirt": 0.7,
}

## A real surface, projected from three sides in the object's own space, so boxes and
## cylinders built in code need no UVs. `tile` is metres per repeat; `tint` multiplies
## the colour (white leaves it as it comes). Each call makes its own material, so a
## building can tint its own (damage, lit and so on). It shines when the night's wet.
static func textured(kind: String, tint: Color = Color.WHITE, tile: float = 1.0, roughness: float = 0.9, bump: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.albedo_texture = scan(kind, "albedo")
	m.normal_enabled = true
	m.normal_texture = scan(kind, "normal")
	m.normal_scale = bump
	m.roughness = minf(roughness / ROUGH, 1.0)
	m.roughness_texture = scan(kind, "orh")
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	if BARE.has(kind):
		m.metallic = 1.0
		m.metallic_texture = m.roughness_texture
		m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.uv1_triplanar = true
	m.uv1_triplanar_sharpness = 4.0
	m.uv1_scale = Vector3.ONE / maxf(tile * float(SPREAD.get(kind, 1.0)), 0.01)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if KEEPS.has(kind):
		weathers(m, KEEPS[kind])
	return m

## One of a surface's pictures ("albedo", "normal", "orh"). They're kept the way a graphics
## card keeps them, smaller copies and all (tools/pack_textures.py): nothing to do but load.
static func scan(kind: String, what: String) -> Texture2D:
	return load(SCAN % [kind, what]) as Texture2D

# What the wet gets at: [the material (a WeakRef), how much of its roughness it keeps when
# it's soaked, how much of it it has now].
static var _rained: Array = []
static var _soaked := 0.35
static var _dry_ones := false

## This is out in the weather: it gets smoother, and shines, the wetter the night is.
static func weathers(m: StandardMaterial3D, keeps: float) -> void:
	_rained.append([weakref(m), keeps, 1.0])
	# (Once whoever's making it has had their own say in how rough it is.)
	if not _dry_ones:
		_dry_ones = true
		(func() -> void: soak(_soaked)).call_deferred()

## How wet everything is, 0 to 1. The stones, the ground and the sand have it from the
## global "wet"; walls, roofs, timber and iron are told here.
static func soak(wet: float) -> void:
	RenderingServer.global_shader_parameter_set("wet", wet)
	_soaked = wet
	_dry_ones = false
	var gone := false
	for e: Array in _rained:
		var m := (e[0] as WeakRef).get_ref() as StandardMaterial3D
		if m == null:
			gone = true
			continue
		var keep := lerpf(1.0, e[1], wet)
		if absf(keep - float(e[2])) > 0.004:
			m.roughness = m.roughness / float(e[2]) * keep
			e[2] = keep
	if gone:
		_rained = _rained.filter(func(e: Array) -> bool: return (e[0] as WeakRef).get_ref() != null)

## How wet everything is now.
static func soaked() -> float:
	return _soaked

## How far from night it is, 0 to 1: the moonlight along a keeper's edge (shaders/rim.gdshader)
## goes as it gets light.
static var day := 0.0
static func daylight(k: float) -> void:
	day = k
	RenderingServer.global_shader_parameter_set("daylight", k)

## How much stands up out of streets, walls, roofs and beaches (shaders/stands.gdshaderinc):
## 0 nothing, it's all flat; 1 the stones; 2 the stones, and the shade they throw on each
## other. Settings says, by the quality of the picture.
static var raised := 2
static func raise(how_much: int) -> void:
	raised = how_much
	RenderingServer.global_shader_parameter_set("relief", float(how_much))

## How far each surface's joints are cut back into it (m), where it's drawn standing out.
const DEEP := {"rubble": 0.034, "ashlar": 0.022, "brick": 0.014, "slate": 0.022, "pantile": 0.055, "blocks": 0.022}

## The surface `m` (one of textured()'s, of this `kind`) with its stones standing out of the
## wall: shaders/stone_wall.gdshader. For what stays as it's built; the vertices tint it.
static func standing(m: StandardMaterial3D, kind: String) -> ShaderMaterial:
	var o := ShaderMaterial.new()
	o.shader = load("res://shaders/stone_wall.gdshader")
	for what: String in ["albedo", "normal", "orh"]:
		o.set_shader_parameter(what + "_tex", scan(kind, what))
	o.set_shader_parameter("albedo_tex", m.albedo_texture)
	var c := m.albedo_color.srgb_to_linear()
	o.set_shader_parameter("tint", Vector3(c.r, c.g, c.b))
	o.set_shader_parameter("repeats", m.uv1_scale.x)
	o.set_shader_parameter("by_uv", not m.uv1_triplanar)
	var dry := m.roughness
	for e: Array in _rained:
		if (e[0] as WeakRef).get_ref() == m:
			dry /= float(e[2])
	o.set_shader_parameter("rough", dry)
	o.set_shader_parameter("keeps", float(KEEPS.get(kind, 1.0)))
	o.set_shader_parameter("bump", m.normal_scale)
	o.set_shader_parameter("shines", m.metallic_specular)
	o.set_shader_parameter("deep", float(DEEP.get(kind, 0.0)))
	return o

## One of its own like `m`, as wet as it is and out in the same weather.
static func another(m: StandardMaterial3D) -> StandardMaterial3D:
	var o := m.duplicate() as StandardMaterial3D
	for e: Array in _rained:
		if (e[0] as WeakRef).get_ref() == m:
			_rained.append([weakref(o), e[1], e[2]])
			break
	return o

static var _mipped := {}

## A texture with its mipmaps. Most of the project's pictures are imported without them
## (their import settings are not kept in the repository), and what's far off is a shimmer
## of sparks without. Made once for each texture, when it is first asked for.
static func mipped(path: String, is_normal: bool = false) -> Texture2D:
	if _mipped.has(path):
		return _mipped[path]
	var tex := load(path) as Texture2D
	if tex != null and DisplayServer.get_name() != "headless":
		var img := tex.get_image()
		if img != null and not img.has_mipmaps():
			if img.is_compressed():
				img.decompress()
			img.generate_mipmaps(is_normal)
			tex = ImageTexture.create_from_image(img)
	_mipped[path] = tex
	return tex

## One of the camp's 1940s surfaces (corrugated, concrete, brick, tarfelt, rust, timber,
## hessian), in its own colours. `world`: projected in world space, so a pattern runs the
## same way across every face (the huts' corrugations run round them).
static func camp(kind: String, tile: float = 1.0, world: bool = false, roughness: float = 0.88, metallic: float = 0.0, tint: Color = Color.WHITE) -> StandardMaterial3D:
	var m := textured(kind, tint, tile, roughness, 1.0)
	m.uv1_world_triplanar = world
	if not BARE.has(kind):
		m.metallic = metallic
	return m

## Weathered timber in a painted colour (the planks texture averages about 0.4).
static func wood(color: Color, tile: float = 0.9, roughness: float = 0.92) -> StandardMaterial3D:
	return textured("planks", color * 2.4, tile, roughness, 1.0)

## Rough stonework in a painted colour (the rubble texture averages about 0.32).
static func stone(color: Color, tile: float = 1.3, roughness: float = 0.9) -> StandardMaterial3D:
	return textured("rubble", color * 3.1, tile, roughness, 1.2)

static var _terrain_mat: ShaderMaterial
static var _crag_mat: ShaderMaterial

## The ground of the lighthouse rock, the holm and Gull Rock: the terrain's material with
## the rock drawn in beds and joints, torn turf over its edge, and the tide's dark band.
static func crag_mat() -> Material:
	if _crag_mat == null:
		var m := terrain_mat() as ShaderMaterial
		if m == null:
			return terrain_mat()
		_crag_mat = m.duplicate() as ShaderMaterial
		_crag_mat.set_shader_parameter("strata", 1.0)
	return _crag_mat

## The ground's material: shaders/terrain.gdshader with the four grounds in it.
static func terrain_mat() -> Material:
	if _terrain_mat != null:
		return _terrain_mat
	var sh := load("res://shaders/terrain.gdshader") as Shader
	if sh == null:
		return vertex_mat(0.95)
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("sea_y", Terrain.SEA_LEVEL)
	m.set_shader_parameter("washed", 1.0)
	m.set_shader_parameter("foam_tex", mipped("res://art/textures/sea_foam.png"))
	for k: String in ["grass", "dirt", "shingle", "rock"]:
		for what: String in ["albedo", "normal", "orh"]:
			m.set_shader_parameter("%s_%s" % [k, what], scan(k, what))
	_terrain_mat = m
	return m

## Faceted rocks, textured: rock detail and relief over their painted vertex colours.
static func rock_mat() -> StandardMaterial3D:
	var m := textured("rock", Color.WHITE, 1.6, 0.9, 1.2)
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	# The texture's colour averages about 0.3: lift it back to the painted colour.
	m.albedo_color = Color(2.5, 2.5, 2.5)
	return m

## The finishes of what's held in the hand (art/source/props/kit.py names them), by the
## name of the stuff: the detail laid over the colours painted on the model. The rest
## (rubber, rope, cloth) are the model's colours alone.
const GRAIN := ["walnut", "walnut_dark", "ash", "ash_dark", "bleached"]
const METAL := ["blued", "steel", "worn", "iron", "rusty", "brass", "tin", "soot", "red", "red_dark"]
const GLOWS := {
	"seaglass": ["seaglass", {"color": Color(0.30, 0.95, 0.84)}],
	"seaglass_green": ["seaglass", {"color": Color(0.32, 0.92, 0.55)}],
	"seaglass_blue": ["seaglass", {"color": Color(0.34, 0.78, 1.0)}],
	"sac": ["sac", {"color": Color(0.30, 0.95, 0.90)}],
	"glow": ["sac", {"color": Color(0.30, 0.95, 0.90), "skinned": 0.0, "glow": 1.3}],
}
static var _held := {}

## The ring round a keeper's feet, `radius` metres to its line, with a point on it (its own
## -z: turn it to where they're aiming) if `pointing`.
static func ring(color: Color, radius: float, pointing: bool = false) -> MeshInstance3D:
	var q := PlaneMesh.new()
	q.size = Vector2.ONE * 2.0 * (radius + 0.34)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/ring.gdshader")
	m.set_shader_parameter("color", color)
	m.set_shader_parameter("radius", radius)
	m.set_shader_parameter("pointing", 1.0 if pointing else 0.0)
	# After the slime, and whatever else lies about.
	m.render_priority = 3
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position.y = 0.06
	return mi

static var _point: ImageTexture

## A small pointer in the air, down at what's under it, the same size on the screen from
## anywhere: something's coming up here. White; the sprite's `modulate` colours it.
static func pointer() -> Sprite3D:
	if _point == null:
		var n := 48
		var img := Image.create(n, n, true, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				# How far inside the triangle (its apex at the bottom), in parts of the picture.
				var p := (Vector2(x, y) + Vector2(0.5, 0.5)) / float(n) - Vector2(0.5, 0.18)
				var side := (0.62 - p.y - absf(p.x) * 1.75) * 0.5
				var d := minf(p.y, side)
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, 1.0) * smoothstep(0.0, 0.03, d) + Color(0.0, 0.0, 0.0, 0.75) * (1.0 - smoothstep(0.0, 0.03, d)) * smoothstep(-0.075, -0.035, d))
		img.generate_mipmaps()
		_point = ImageTexture.create_from_image(img)
	var s := Sprite3D.new()
	s.texture = _point
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.no_depth_test = true
	s.fixed_size = true
	s.pixel_size = 0.0006
	s.shaded = false
	return s

## Set a light's strength, and take it out of the scene altogether while it has none: at
## nothing it still costs as much to draw as at its brightest (its shadows above all).
static func shine(light: Light3D, energy: float) -> void:
	light.light_energy = energy
	light.visible = energy > 0.0

## Give a prop from art/props its finishes. Returns it.
static func held(node: Node3D) -> Node3D:
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var was := mi.mesh.surface_get_material(i) as BaseMaterial3D
			if was != null:
				mi.set_surface_override_material(i, held_mat(was.resource_name, was.roughness, was.metallic))
	return node

static func held_mat(stuff: String, roughness: float, metallic: float) -> Material:
	if _held.has(stuff):
		return _held[stuff]
	# What glows of itself has a shader.
	if GLOWS.has(stuff):
		var s := ShaderMaterial.new()
		s.resource_name = stuff
		s.shader = load("res://shaders/%s.gdshader" % GLOWS[stuff][0])
		for key: String in GLOWS[stuff][1]:
			s.set_shader_parameter(key, GLOWS[stuff][1][key])
		_held[stuff] = s
		return s
	var m := StandardMaterial3D.new()
	m.resource_name = stuff
	m.vertex_color_use_as_albedo = true
	m.roughness = roughness
	m.metallic = metallic
	var kind := "grain" if stuff in GRAIN else "metal" if stuff in METAL else "hessian" if stuff == "hessian" else ""
	if kind != "":
		var sacking := kind == "hessian"
		m.albedo_texture = scan(kind, "albedo") if sacking else mipped(TEX % [kind, "albedo"])
		# (The detail averages about 0.8: lift it back.)
		m.albedo_color = Color(1.16, 1.16, 1.16)
		m.normal_enabled = true
		m.normal_texture = scan(kind, "normal") if sacking else mipped(TEX % [kind, "normal"], true)
		m.normal_scale = 0.8
		if kind == "metal":
			m.roughness_texture = mipped("res://art/textures/metal_rough.png")
			m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GRAYSCALE
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if stuff == "glass":
		m.albedo_color = Color(0.85, 0.95, 0.95, 0.16)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.vertex_color_use_as_albedo = false
		m.metallic_specular = 0.9
	elif stuff == "bottle":
		m.albedo_color = Color(1.0, 1.0, 1.0, 0.62)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.metallic_specular = 0.8
	_held[stuff] = m
	return m

## Something thick and wet that's been spilt and lies there (tar, oil): one of the slime's
## pools (shaders/slime.gdshader) in this colour, for a flat card or a skin over the ground.
static func spill(color: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/slime.gdshader")
	m.set_shader_parameter("shapes", mipped("res://art/textures/slime.png"))
	m.set_shader_parameter("always", 6.0)
	m.set_shader_parameter("tint", color)
	return m

static func flat_mat(color: Color, roughness: float = 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	return m

static func glow_mat(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m

## Creature eyes: unshaded and bright enough to bloom, so they glint through the dark and fog.
static func eye_mat(color: Color, energy: float = 9.0) -> StandardMaterial3D:
	var m := glow_mat(color, energy)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color.lightened(0.3)
	return m

## A creature's eye close to: a wet bead with a light behind it (shaders/mob_eye.gdshader).
static func eye_bead(color: Color, energy: float = 7.0) -> ShaderMaterial:
	var key := "%s %.1f" % [color.to_html(), energy]
	if not _glints.has(key):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/mob_eye.gdshader")
		m.set_shader_parameter("color", color)
		m.set_shader_parameter("energy", energy)
		_glints[key] = m
	return _glints[key]

static var _glints := {}

## A soft glowing point that always faces the camera (shaders/glint.gdshader): how
## creatures' eyes read at a distance and through fog. Additive, so it only adds light.
static func glint(parent: Node3D, pos: Vector3, color: Color, size: float = 0.32) -> MeshInstance3D:
	var key := color.to_html()
	if not _glints.has(key):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/glint.gdshader")
		m.set_shader_parameter("color", color)
		_glints[key] = m
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(size, size)
	q.mesh = qm
	q.material_override = _glints[key]
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	q.position = pos
	parent.add_child(q)
	return q

static var _beam_mesh: CylinderMesh

## A lamp's beam in the air (shaders/beam.gdshader), with a material of its own. It runs
## along its parent's Y, the lamp at the top: turn it, and give it its size with beam_shape.
static func beam(intensity: float, color: Color = Color(1.0, 0.78, 0.45)) -> MeshInstance3D:
	if _beam_mesh == null:
		_beam_mesh = CylinderMesh.new()
		_beam_mesh.top_radius = 1.0
		_beam_mesh.bottom_radius = 1.0
		_beam_mesh.height = 1.0
		_beam_mesh.radial_segments = 20
		_beam_mesh.rings = 1
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/beam.gdshader")
	m.set_shader_parameter("beam_color", color)
	m.set_shader_parameter("intensity", intensity)
	var mi := MeshInstance3D.new()
	mi.mesh = _beam_mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam_shape(mi, 0.2, 3.0, 10.0)
	return mi

## A beam's radius at the lamp and at its far end, and how long it is (m).
static func beam_shape(mi: MeshInstance3D, top: float, bottom: float, length: float) -> void:
	(mi.material_override as ShaderMaterial).set_shader_parameter("shape", Vector3(top, bottom, length))
	var w := maxf(top, bottom)
	mi.custom_aabb = AABB(Vector3(-w, -length * 0.5, -w), Vector3(w * 2.0, length, w * 2.0))

static var _halos := {}

## The light a lamp hangs in the damp round it (shaders/halo.gdshader): no ball, no edge.
## How strongly it burns: set_instance_shader_parameter("level", ...).
static func halo(parent: Node3D, pos: Vector3, color: Color, size: float = 2.4, power: float = 1.0) -> MeshInstance3D:
	var key := "%s %.2f" % [color.to_html(), power]
	if not _halos.has(key):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/halo.gdshader")
		m.set_shader_parameter("color", color)
		m.set_shader_parameter("power", power)
		_halos[key] = m
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(size, size)
	q.mesh = qm
	q.material_override = _halos[key]
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	q.position = pos
	parent.add_child(q)
	return q

static var _star: Texture2D

## A light catching on something small: a bright point with four thin rays, not a glow.
static func sparkle(parent: Node3D, pos: Vector3, color: Color, size: float = 0.5) -> MeshInstance3D:
	if _star == null:
		var n := 64
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				var p := Vector2(float(x) + 0.5, float(y) + 0.5) / float(n) * 2.0 - Vector2.ONE
				var l := p.length()
				var ray := maxf(exp(-absf(p.y) * 60.0) * pow(maxf(0.0, 1.0 - absf(p.x)), 2.2), exp(-absf(p.x) * 60.0) * pow(maxf(0.0, 1.0 - absf(p.y)), 2.2))
				var a := clampf(ray + exp(-l * l * 260.0) + 0.10 * pow(maxf(0.0, 1.0 - l * 2.4), 2.0), 0.0, 1.0)
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
		_star = ImageTexture.create_from_image(img)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.disable_fog = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.albedo_texture = _star
	m.albedo_color = color
	m.disable_receive_shadows = true
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(size, size)
	q.mesh = qm
	q.material_override = m
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	q.position = pos
	parent.add_child(q)
	return q

static var _twinkles := {}

## A light catching, now and then, on something to pick up (shaders/twinkle.gdshader).
static func twinkle(parent: Node3D, pos: Vector3, color: Color, size: float = 0.6) -> MeshInstance3D:
	if not _twinkles.has(color):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/twinkle.gdshader")
		m.set_shader_parameter("color", color)
		_twinkles[color] = m
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(size, size)
	q.mesh = qm
	q.material_override = _twinkles[color]
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	q.position = pos
	parent.add_child(q)
	return q

static func _hash3(p: Vector3, salt: int) -> float:
	var h := int(p.x * 997.0) * 73856093 ^ int(p.y * 991.0) * 19349663 ^ int(p.z * 983.0) * 83492791 ^ salt * 2654435
	h = (h ^ (h >> 13)) * 1274126177
	return float(h & 0xFFFF) / 65535.0

## A rock cut in beds (RockKit). Upward faces get moss when moss > 0. `tide` is the sea's
## height in the rock's own frame, for one standing in it: dark, wet and weedy below.
static func rock_mesh(seed: int, size: Vector3, base: Color = STONE, moss: float = 0.6, tide: float = INF) -> ArrayMesh:
	var k := RockKit.new()
	k.stone(Transform3D.IDENTITY, seed, size, base, moss, tide)
	return k.mesh()

static var _rock_m: StandardMaterial3D

static func _rock_shared() -> StandardMaterial3D:
	if _rock_m == null:
		_rock_m = rock_mat()
	return _rock_m

static func rock(parent: Node, seed: int, size: Vector3, pos: Vector3, base: Color = STONE, moss: float = 0.6) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = rock_mesh(seed, size, base, moss)
	mi.material_override = _rock_shared()
	mi.position = pos
	mi.rotation.y = float(seed % 360) * 0.0174533
	parent.add_child(mi)
	return mi

## One tuft of sea grass: thin blades out of one root, each bending over by its own weight,
## dark at the foot and going to straw at the tip. What's here is only each blade's middle:
## which way its edge lies is in the normal and how far out in the UV, and the shader makes
## it as wide as that close to, and wider from far off, or from above there'd be no grass.
static func grass_tuft_mesh() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 71
	var points := PackedVector3Array()
	var edges := PackedVector3Array()
	var widths := PackedVector2Array()
	var colours := PackedColorArray()
	var corners := PackedInt32Array()
	for i in 12:
		var a := 2.39996 * float(i) + rng.randf_range(-0.3, 0.3)
		var out := Vector3(cos(a), 0.0, sin(a))
		var turn := a + rng.randf_range(-0.7, 0.7)
		var edge := Vector3(-sin(turn), 0.0, cos(turn))
		var foot := out * rng.randf_range(0.01, 0.08) + Vector3(0.0, -0.04, 0.0)
		var tall := rng.randf_range(0.26, 0.6)
		var over := tall * rng.randf_range(0.12, 0.62)
		var wide := rng.randf_range(0.009, 0.014)
		var tip := Color(0.36, 0.45, 0.17).lerp(Color(0.63, 0.57, 0.33), rng.randf_range(0.0, 0.9))
		var first := points.size()
		for k: float in [0.0, 0.5, 1.0]:
			var p := foot + out * over * k * k + Vector3(0.0, tall * (k - 0.25 * k * k * over / tall), 0.0)
			var c := Color(0.15, 0.21, 0.08).lerp(tip, k)
			for side: float in ([-1.0, 1.0] if k < 1.0 else [0.0]):
				points.append(p)
				edges.append(edge)
				widths.append(Vector2(side * wide * (1.0 - 0.25 * k), 0.0))
				colours.append(c)
		corners.append_array([first, first + 1, first + 2, first + 1, first + 3, first + 2, first + 2, first + 3, first + 4])
	var parts := []
	parts.resize(Mesh.ARRAY_MAX)
	parts[Mesh.ARRAY_VERTEX] = points
	parts[Mesh.ARRAY_NORMAL] = edges
	parts[Mesh.ARRAY_TEX_UV] = widths
	parts[Mesh.ARRAY_COLOR] = colours
	parts[Mesh.ARRAY_INDEX] = corners
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parts)
	return mesh
