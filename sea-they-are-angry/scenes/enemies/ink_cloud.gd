class_name InkCloud
extends Node3D
## A Squid's ink: a dark cloud that hides every creature inside it, unless the beam is on
## them. It's blown out low and thick, rolls over the ground for as long as it lasts, and
## leaves the stone black under it a little longer.

const RADIUS := 4.0
const LIFE := 5.0
const COLOR := Color(0.012, 0.020, 0.028, 0.98)
## How far off the ground the thick of it rolls (m).
const DEEP := 1.05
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
	var at := global_position + Vector3(0.0, DEEP, 0.0)
	# Out of it, all round, at once.
	var out := FX.smoke(get_parent(), at - Vector3(0.0, 0.4, 0.0), COLOR, 22, 1.5, Vector3.UP, 84.0, 3.4, 7.6, -0.5, 1.9, 3.0, true)
	if out != null:
		out.one_shot = true
		out.explosiveness = 0.94
		out.finished.connect(out.queue_free)
		_black(out)
		var om := out.process_material as ParticleProcessMaterial
		om.damping_min = 3.0
		om.damping_max = 5.0
	# And then the bank of it, turning over.
	_roll = FX.smoke(self, at, COLOR, 42, 2.4, Vector3.UP, 90.0, 0.1, 0.7, 0.05, 2.5, 3.9, true)
	if _roll != null:
		_black(_roll)
		var pm := _roll.process_material as ParticleProcessMaterial
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = RADIUS * 0.7
		pm.emission_shape_scale = Vector3(1.0, 0.2, 1.0)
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

# Ink's no smoke: it stays black through and through till the last of it goes.
func _black(p: GPUParticles3D) -> void:
	p.set_instance_shader_parameter("clears", 0.0)
	var g := Gradient.new()
	g.set_color(0, Color(COLOR.r, COLOR.g, COLOR.b, 0.0))
	g.set_color(1, Color(COLOR.r, COLOR.g, COLOR.b, 0.0))
	g.add_point(0.07, COLOR)
	g.add_point(0.66, COLOR)
	var t := GradientTexture1D.new()
	t.gradient = g
	(p.process_material as ParticleProcessMaterial).color_ramp = t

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
