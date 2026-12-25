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
## Kicked: in the air (a ragdoll, or tumbling), then lying where it came down.
const FLYING := 6
const DOWN := 7
const DYING := 8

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
## Which of the seven it has over its shoulder (HordeFolk.all), or -1.
var carry := -1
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
## What the last blow was, when it wasn't out of a keeper's own hands: "trap", "fire".
var how := ""
## How far cooked it looks (0 to 1), how near to bursting in the light, and its size before it swelled.
var heat := 0.0
var shown_heat := 0.0
var shown_swell := 0.0
var swell := 0.0
var size0 := 0.0
var cook := 0.0
## How it turns over in the air when it's kicked (rad/s, about this axis).
var spin := Vector3.ZERO
## Boats it has slammed into on its way over the quay.
var slaps := 0
var burning := 0.0
var burn_acc := 0.0
var burn_by := -1
var slow_t := 0.0
var flash := 0.0
var fade := 0.0
var toppling := false
## Its eyes' beads of light.
var eyes: Array[MeshInstance3D] = []
## How it died: thrown which way, and whether there was anything left of it.
var death_dir := Vector3.ZERO
var blown := false
## Kicked into the sea: gone, with a splash and nothing else.
var sunk := false
## While it flies: its ragdoll (the ones with a man's bones), or its speed (the rest).
var rag: CharacterRig
var fly := Vector3.ZERO
var fly_y := 0.0
var fly_t := 0.0
## Where the kick's arc has it, and whether it has come down yet.
var arc := Vector3.ZERO
var touched := false
var bowled := {}
var last_open := Vector3.ZERO

var body: Node3D
var mesh: MeshInstance3D
var anim: AnimationPlayer
var clips := {}
var clip := ""
var shown_flash := 0.0
var shown_fade := 0.0
## A LAN client: where the host last had it.
var net_pos := Vector3.ZERO
var net_yaw := 0.0
var net_hp := 8
