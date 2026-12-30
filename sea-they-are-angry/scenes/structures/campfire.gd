class_name Campfire
extends Node3D
## A fire pit by the cottage door. Smoulders by day, burns up at dusk. A keeper can
## throw on a bit of driftwood and warm through: a quick heal without going inside.

const HEAL := 30
const COST := {"driftwood": 1}
const FIRE := Color(1.0, 0.55, 0.2)
## Its flames: where each stands, how wide and how tall (m).
const FLAMES := [[Vector2(0.0, 0.0), Vector2(0.78, 1.05)], [Vector2(0.20, 0.10), Vector2(0.55, 0.72)], [Vector2(-0.19, 0.08), Vector2(0.52, 0.66)], [Vector2(0.02, -0.18), Vector2(0.56, 0.78)]]

var _flames: Array[MeshInstance3D] = []
var _light: OmniLight3D
var _t := 0.0
var _lit := false
var _roar_t := 0.0

## Warmth a second it gives a keeper close by: burning up at night, smouldering by day.
const HEAT_LIT := 3.0
const HEAT_LOW := 1.0
const HEAT_RADIUS := 3.2

func _ready() -> void:
	add_to_group("interactable")
	add_to_group("heat")
	for i in 8:
		var a := TAU * float(i) / 8.0
		Look.rock(self, 1400 + i, Vector3(0.3, 0.22, 0.26), Vector3(sin(a) * 0.62, 0.05, cos(a) * 0.62), Look.STONE, 0.1)
	var char_mat := Look.flat_mat(Color(0.12, 0.09, 0.07), 1.0)
	for i in 3:
		var log_mesh := Geo.cyl(self, 0.07, 0.9, Color.WHITE, Vector3(0.0, 0.12, 0.0))
		log_mesh.material_override = char_mat
		log_mesh.rotation = Vector3(deg_to_rad(80.0), TAU * float(i) / 3.0, 0.0)
	var ash := Geo.cyl(self, 0.45, 0.04, Color.WHITE, Vector3(0.0, 0.02, 0.0))
	ash.material_override = Look.flat_mat(Color(0.3, 0.28, 0.27), 1.0)
	Bake.fold(self)
	for i in FLAMES.size():
		var at: Vector2 = FLAMES[i][0]
		var size: Vector2 = FLAMES[i][1]
		_flames.append(PixelFire.sprite(self, Vector3(at.x, 0.08 + PixelFire.FOOT * size.y, at.y), size, 13.7 * float(i)))
	_light = OmniLight3D.new()
	_light.light_color = FIRE
	_light.omni_range = 5.5
	_light.position.y = 0.6
	_light.light_volumetric_fog_energy = 1.2
	Shades.may(_light, 1.3, 0.2)
	add_child(_light)
	FX.chimney_smoke.call_deferred(self, global_position + Vector3(0.0, 0.8, 0.0))
	Cycle.phase_changed.connect(_on_phase_changed)
	_set_lit(Cycle.phase == Cycle.Phase.DUSK or Cycle.phase == Cycle.Phase.NIGHT)

func _on_phase_changed(p: int) -> void:
	_set_lit(p == Cycle.Phase.DUSK or p == Cycle.Phase.NIGHT)

func _set_lit(v: bool) -> void:
	_lit = v

func _process(delta: float) -> void:
	_t += delta
	_roar_t = maxf(0.0, _roar_t - delta)
	var size := (1.0 if _lit else 0.4) + _roar_t * 0.45
	for i in _flames.size():
		var n := 0.88 + 0.12 * sin(_t * (6.0 + float(i) * 2.3)) * sin(_t * 4.3 + float(i))
		PixelFire.stand(_flames[i], n * size)
	_light.light_energy = (2.0 if _lit else 0.5) * (0.85 + 0.15 * sin(_t * 17.0) * sin(_t * 7.1)) + _roar_t
	# (The flames lean about, and every shadow round the fire with them.)
	_light.position = Vector3(0.09 * sin(_t * 5.1) * sin(_t * 2.3), 0.62 + 0.06 * sin(_t * 7.7), 0.09 * sin(_t * 4.3 + 1.0) * sin(_t * 2.9))

func heat_at(p: Vector3) -> float:
	if Geo.flat_dist(p, global_position) > HEAT_RADIUS or absf(p.y - global_position.y) > 1.5:
		return 0.0
	return HEAT_LIT if _lit else HEAT_LOW

func interact_prompt() -> String:
	return "[E] Throw on driftwood and warm up (+%d health)" % HEAL

func interact(player: Node) -> bool:
	if not (player is Player):
		return false
	if player.hp >= player.max_hp:
		Events.message.emit("You're warm enough.")
		return false
	if not Stock.spend(COST):
		Events.message.emit("Need " + Stock.cost_str(COST))
		return false
	player.heal(HEAL)
	_roar_t = 1.5
	FX.sparks(get_parent(), global_position + Vector3(0.0, 0.5, 0.0))
	Audio.sfx("ignite", global_position, -4.0, 0.1)
	Events.message.emit("Warmed through  (%d / %d)" % [player.hp, player.max_hp])
	return true
