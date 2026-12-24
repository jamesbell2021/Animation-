class_name Mob
extends RefCounted
## One creature of the horde: what Swarm keeps about it. Not a node: Swarm moves them all
## in one loop and each has only a body (its model) in the scene.

## States, in order: anything from DYING on is no longer in the fight.
const EMERGE := 0
const CHASE := 1
const WINDUP := 2
const RECOVER := 3
const SWELL := 4
const STAGGER := 5
const DYING := 6

var id := 0
var kind := "drowned"
var state := EMERGE
## Seconds left in the state.
var t := 0.0
var pos := Vector3.ZERO
var yaw := 0.0
var hp := 1
var max_hp := 1
var speed := 3.0
var radius := 0.4
## Goes for the kirk door, not the keepers (unless one is close).
var raider := false
## Which way it wants to go (thought out every third tick), and how fast it's moving.
var want := Vector3.ZERO
var sep := Vector3.ZERO
var moving := 0.0
## Thrown by a blow: a speed that dies away.
var knock := Vector3.ZERO
var attack_cd := 0.0
var target: Object
var target_at := Vector3.ZERO
var last_by := -1
var burning := 0.0
var burn_acc := 0.0
var burn_by := -1
var slow_t := 0.0
var flash := 0.0
var fade := 0.0
var toppling := false
## How it died: thrown which way, and whether there was anything left of it.
var death_dir := Vector3.ZERO
var blown := false

var body: Node3D
var mesh: MeshInstance3D
var anim: AnimationPlayer
var clips := {}
var clip := ""
var shown_flash := 0.0
var shown_burn := 0.0
var shown_fade := 0.0
## A LAN client: where the host last had it.
var net_pos := Vector3.ZERO
var net_yaw := 0.0
var net_hp := 8
