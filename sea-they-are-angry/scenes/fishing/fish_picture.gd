class_name FishPicture
extends SubViewportContainer
## A fish on its side in a little light of its own (the finds' light: FindPicture.stage),
## finning slowly: in the logbook. One never landed is only its shape.

const TALL := 0.46

var id := ""
var _sv: SubViewport
var _hold: Node3D
var _fish: MeshInstance3D
var _t := 0.0

func _init(wide: int = 300) -> void:
	stretch = true
	custom_minimum_size = Vector2(wide, roundf(float(wide) * TALL))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sv = SubViewport.new()
	_sv.own_world_3d = true
	_sv.transparent_bg = true
	_sv.msaa_3d = Viewport.MSAA_4X
	_sv.size = Vector2i(custom_minimum_size)
	_sv.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_sv)
	FindPicture.stage(_sv)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.size = 1.12
	cam.near = 0.05
	cam.far = 6.0
	cam.position = Vector3(0.0, 0.42, 2.0)
	_sv.add_child(cam)
	cam.look_at_from_position(cam.position, Vector3.ZERO, Vector3.UP)
	_hold = Node3D.new()
	_sv.add_child(_hold)

## Put one in it. `known` false: its shape only.
func display(p_id: String, known: bool = true) -> void:
	id = p_id
	if _fish != null:
		_fish.queue_free()
		_fish = null
	if not FishData.ALL.has(id):
		return
	var model := String(FishData.ALL[id]["model"])
	_fish = MeshInstance3D.new()
	_fish.mesh = Gull.parts_of(model)["fish"]
	var flat := id in ["plaice", "skate"]
	# Its flank to us, its nose to the left; the flat ones tipped up to show their backs.
	_fish.basis = Basis(Vector3.RIGHT, 1.05 if flat else 0.0) * Basis(Vector3.UP, PI * 0.5)
	if known:
		var m := Shoal.skin(model)
		m.set_shader_parameter("alone", true)
		m.set_shader_parameter("under", 0.0)
		_fish.material_override = m
	else:
		var dark := StandardMaterial3D.new()
		dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dark.albedo_color = Color(0.15, 0.185, 0.235)
		_fish.material_override = dark
	_hold.add_child(_fish)
	var b := _fish.mesh.get_aabb()
	_fish.position = -(_fish.basis * b.get_center())
	# (They're modelled a metre long; the skate's wings are wider than that.)
	var wide := (Transform3D(_fish.basis, Vector3.ZERO) * b).size
	_hold.scale = Vector3.ONE * minf(1.0 / maxf(wide.x, 0.1), 0.46 / maxf(wide.y, 0.1))
	_pose()

func _pose() -> void:
	if _fish != null and _fish.material_override is ShaderMaterial:
		(_fish.material_override as ShaderMaterial).set_shader_parameter("lone", Vector4(_t * 5.0, 0.35, 0.08, 1.0))

func _process(delta: float) -> void:
	if visible and _fish != null:
		_t += delta
		_hold.rotation.y = 0.22 * sin(_t * 0.6)
		_pose()

static var _stills := {}

## A still of one, for the page: drawn once, kept. Await it. Null where nothing's drawn.
static func still(host: Node, p_id: String, known: bool, wide: int = 200) -> Texture2D:
	var key := "%s%d%d" % [p_id, wide, int(known)]
	if _stills.has(key):
		return _stills[key]
	if DisplayServer.get_name() == "headless":
		return null
	var p := FishPicture.new(wide)
	p.position = Vector2(-4000.0, -4000.0)
	host.add_child(p)
	p.display(p_id, known)
	p.set_process(false)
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
