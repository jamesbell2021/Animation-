class_name FindPicture
extends SubViewportContainer
## A find (FindModels) in a little light of its own, turning: on the card and in the
## logbook. One not found yet is only its shape, black against the page.

const FOV := 26.0
const SPIN := 0.55
const LOOK_DOWN := 0.38

var id := ""
var turning := true
var _sv: SubViewport
var _cam: Camera3D
var _spin: Node3D
var _t := 0.0

func _init(px: int = 220) -> void:
	stretch = true
	custom_minimum_size = Vector2(px, px)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sv = SubViewport.new()
	_sv.own_world_3d = true
	_sv.transparent_bg = true
	_sv.msaa_3d = Viewport.MSAA_4X
	_sv.size = Vector2i(px, px)
	_sv.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_sv)
	stage(_sv)
	_cam = Camera3D.new()
	_cam.fov = FOV
	_sv.add_child(_cam)
	_spin = Node3D.new()
	_sv.add_child(_spin)

## The light they're seen by: a lamp to the left, cold sky behind.
static func stage(into: Node) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.48, 0.60)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.20, 0.26, 0.36)
	sm.sky_horizon_color = Color(0.75, 0.62, 0.45)
	sm.ground_bottom_color = Color(0.05, 0.05, 0.06)
	sm.ground_horizon_color = Color(0.40, 0.30, 0.20)
	sky.sky_material = sm
	env.sky = sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	var we := WorldEnvironment.new()
	we.environment = env
	into.add_child(we)
	var lamp := DirectionalLight3D.new()
	lamp.light_color = Color(1.0, 0.84, 0.60)
	lamp.light_energy = 1.9
	lamp.rotation = Vector3(-0.72, -0.85, 0.0)
	lamp.shadow_enabled = true
	lamp.directional_shadow_max_distance = 6.0
	lamp.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	into.add_child(lamp)
	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.55, 0.70, 1.0)
	rim.light_energy = 0.9
	rim.rotation = Vector3(-0.35, 2.5, 0.0)
	into.add_child(rim)

## Put a find in it. `known` false: its shape only.
func display(p_id: String, known: bool = true) -> void:
	id = p_id
	for c in _spin.get_children():
		_spin.remove_child(c)
		c.queue_free()
	if id == "":
		return
	var m := FindModels.build(id)
	_spin.add_child(m)
	if not known:
		_blacken(m)
	_frame(_cam, m)
	_t = -0.5
	_spin.rotation.y = _t

func _process(delta: float) -> void:
	if turning and visible and id != "":
		_t += delta * SPIN
		_spin.rotation.y = _t

static func _blacken(m: Node3D) -> void:
	var dark := StandardMaterial3D.new()
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.albedo_color = Color(0.15, 0.185, 0.235)
	for g in m.find_children("*", "GeometryInstance3D", true, false):
		if g is Label3D:
			(g as Label3D).visible = false
		else:
			(g as GeometryInstance3D).material_override = dark

## The box a model fills, in its own space.
static func bounds(m: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for g in m.find_children("*", "MeshInstance3D", true, false):
		var mi := g as MeshInstance3D
		if mi.mesh == null:
			continue
		var b: AABB = _to(m, mi) * mi.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box

static func _to(root: Node3D, n: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var at: Node = n
	while at != root and at is Node3D:
		xf = (at as Node3D).transform * xf
		at = at.get_parent()
	return xf

# The camera back far enough for the whole of it as it turns, the middle of it in the
# middle.
static func _frame(cam: Camera3D, m: Node3D) -> void:
	var b := bounds(m)
	var mid := b.get_center()
	m.position = -Vector3(mid.x, 0.0, mid.z)
	var r := maxf(Vector2(b.size.x, b.size.z).length() * 0.5, 0.01)
	r = maxf(Vector2(r * 0.94, b.size.y * 0.5).length(), 0.01)
	var d := r / sin(deg_to_rad(FOV * 0.5)) * 0.97
	cam.near = maxf(d - r * 2.5, d * 0.05)
	cam.far = d + r * 4.0
	cam.position = Vector3(0.0, mid.y, 0.0) + Vector3(0.0, sin(LOOK_DOWN), cos(LOOK_DOWN)) * d
	cam.look_at_from_position(cam.position, Vector3(0.0, mid.y, 0.0), Vector3.UP)

# ---- stills ----

static var _stills := {}

## A still of one, for the logbook's page: drawn once, kept. Await it. Null where
## nothing's drawn (headless).
static func still(host: Node, p_id: String, known: bool, px: int = 150) -> Texture2D:
	var key := "%s%d%d" % [p_id, px, int(known)]
	if _stills.has(key):
		return _stills[key]
	if DisplayServer.get_name() == "headless":
		return null
	var p := FindPicture.new(px)
	p.turning = false
	p.position = Vector2(-4000.0, -4000.0)
	host.add_child(p)
	p.display(p_id, known)
	p._spin.rotation.y = -0.55
	p._sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	await host.get_tree().process_frame
	await RenderingServer.frame_post_draw
	if not is_instance_valid(p):
		return null
	var img := p._sv.get_texture().get_image()
	p.queue_free()
	if img == null:
		return null
	var tex := ImageTexture.create_from_image(img)
	_stills[key] = tex
	return tex
