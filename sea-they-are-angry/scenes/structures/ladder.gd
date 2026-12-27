class_name Ladder
extends Node3D
## A keepers' ladder down a crag wall. Creatures can't climb it: it isn't in their
## routes. Two ends, each an interactable; using one carries the keeper to the other.

const RUNG_EVERY := 0.32
const WOOD := Color(0.42, 0.31, 0.2)
## How fast a keeper goes up one, and down it (metres a second), and how long it takes to
## get on and off (s).
const UP := 2.1
const DOWN := 2.7
const ON_AND_OFF := 0.4

var top: Vector3
var bottom: Vector3
var wall_top: Vector3
var wall_foot: Vector3

func _init(p_top: Vector3, p_bottom: Vector3, p_wall_top: Vector3, p_wall_foot: Vector3) -> void:
	top = p_top
	bottom = p_bottom
	wall_top = p_wall_top
	wall_foot = p_wall_foot

func _ready() -> void:
	_build()
	_end(top, bottom, "[E] Climb down", takes(false))
	_end(bottom, top, "[E] Climb up", takes(true))

## How long it takes to climb, up or down (s).
func takes(up: bool) -> float:
	return ON_AND_OFF + absf(top.y - bottom.y) / (UP if up else DOWN)

func _end(at: Vector3, to: Vector3, prompt: String, time: float) -> void:
	var e := LadderEnd.new()
	e.prompt = prompt
	e.to = to
	e.time = time
	add_child(e)
	e.global_position = at

# Two peeled poles, their heads carried up past the edge for a hand to hold, rungs let
# through them, an iron staple into the rock at the top and a sole plate at the foot.
func _build() -> void:
	var k := MeshKit.new()
	k.xf = global_transform.affine_inverse()
	var dir := wall_foot - wall_top
	var length := dir.length()
	var down := dir / length
	var side := dir.cross(Vector3.UP).normalized()
	var off := side.cross(down).normalized()      # square off the wall
	if off.y < 0.0:
		off = -off
	# Stood off the wall far enough for a boot on a rung.
	var top_at := wall_top + off * 0.1
	var foot_at := wall_foot + off * 0.1
	for s: float in [-1.0, 1.0]:
		var tone := WOOD.lightened(0.04 if s > 0.0 else 0.0)
		k.rod("beam", foot_at + side * s * 0.29 + down * 0.25, top_at + side * s * 0.27 - down * 0.6, 0.045, tone, 8, 0.036)
		k.cyl("beam", 0.036, 0.01, 0.03, top_at + side * s * 0.27 - down * 0.61, tone.lightened(0.2), 8, Basis(side, -down, side.cross(-down)))
		# The staple: from the pole back into the edge.
		for t: float in [0.02, 0.6]:
			var p := top_at.lerp(foot_at, t) + side * s * 0.28
			k.rod("iron", p, p - off * 0.3, 0.013, Color(0.24, 0.17, 0.13), 5)
			k.torus("iron", 0.05, 0.011, p, Color(0.24, 0.17, 0.13), Basis(side, -down, side.cross(-down)), 8, 4)
	var rungs := int(length / RUNG_EVERY)
	for i in rungs:
		var p := top_at.lerp(foot_at, (float(i) + 0.5) / float(rungs))
		k.rod("beam", p - side * 0.35, p + side * 0.35, 0.021, WOOD.lightened(0.14 - 0.05 * float((i * 5) % 3)), 6)
	k.finish(self)
