class_name InkCloud
extends Node3D
## A Squid's ink: a dark cloud that hides every creature inside it, unless the beam is on
## them. It's blown out low and thick, rolls over the ground for as long as it lasts, and
## leaves the stone black under it a little longer.

const RADIUS := 4.0
const LIFE := 5.0
const COLOR := Color(0.020, 0.036, 0.050, 0.94)
## How long before it stops hiding anything the last of it is let out (s).
const THIN := 1.5

var _t := 0.0
var _roll: GPUParticles3D
var _stain: ShaderMaterial

func _ready() -> void:
	# (Whoever makes it puts it in its place just after.)
	_blow.call_deferred()

func _blow() -> void:
	if not is_inside_tree():
		return
	var at := global_position + Vector3(0.0, 0.45, 0.0)
	# Out of it, all round, at once.
	var out := FX.smoke(get_parent(), at, COLOR, 16, 1.3, Vector3.UP, 86.0, 3.2, 6.4, -0.6, 1.3, 2.3, true)
	if out != null:
		out.one_shot = true
		out.explosiveness = 0.94
		out.finished.connect(out.queue_free)
		out.set_instance_shader_parameter("clears", 0.0)
		var om := out.process_material as ParticleProcessMaterial
		om.damping_min = 3.0
		om.damping_max = 5.0
	# And then the bank of it, turning over.
	_roll = FX.smoke(self, at, COLOR, 30, 2.3, Vector3.UP, 90.0, 0.1, 0.7, 0.05, 2.0, 3.4, true)
	if _roll != null:
		_roll.set_instance_shader_parameter("clears", 0.0)
		var pm := _roll.process_material as ParticleProcessMaterial
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = RADIUS * 0.62
		pm.emission_shape_scale = Vector3(1.0, 0.16, 1.0)
	# Wet on the stone.
	var q := QuadMesh.new()
	q.size = Vector2(5.4, 5.4)
	q.orientation = PlaneMesh.FACE_Y
	var mi := MeshInstance3D.new()
	mi.mesh = q
	_stain = Look.spill(Color(COLOR.r, COLOR.g, COLOR.b, 0.0))
	mi.material_override = _stain
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var g := global_position
	var x := Vector3(1.6, Terrain.height_at(g.x + 0.8, g.z) - Terrain.height_at(g.x - 0.8, g.z), 0.0).normalized()
	var z := Vector3(0.0, Terrain.height_at(g.x, g.z + 0.8) - Terrain.height_at(g.x, g.z - 0.8), 1.6).normalized()
	var up := z.cross(x).normalized()
	mi.global_transform = Transform3D(Basis(x, up, x.cross(up).normalized()).rotated(up, randf() * TAU), Vector3(g.x, Terrain.height_at(g.x, g.z), g.z) + up * 0.035)

func _physics_process(delta: float) -> void:
	_t += delta
	if _t < LIFE:
		for e in get_tree().get_nodes_in_group("enemies"):
			if e is Enemy and Geo.flat_dist(e.global_position, global_position) < RADIUS:
				e.inked = maxf(e.inked, 0.15)
	if _roll != null and _t > LIFE - THIN:
		_roll.emitting = false
	if _stain != null:
		_stain.set_shader_parameter("tint", Color(COLOR.r, COLOR.g, COLOR.b, 0.92 * smoothstep(0.1, 0.5, _t) * (1.0 - smoothstep(LIFE, LIFE + 2.4, _t))))
	if _t >= LIFE + 2.4:
		queue_free()
