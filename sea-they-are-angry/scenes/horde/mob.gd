class_name Mob
extends RefCounted
## One creature of the horde: what Swarm keeps about it. Not a node: Swarm moves them all
## in one loop and each has only a body (its model) in the scene.

## States, in order: anything from DYING on is no longer in the fight.
## Coming up out of the sea: up the quay's wall and over its lip, or wading up a slip.
const EMERGE := 0
const CHASE := 1
const WINDUP := 2
const RECOVER := 3
const SWELL := 4
const STAGGER := 5
## Off its feet and in the air, limp; then lying where it came down.
const FLYING := 6
const DOWN := 7
const DYING := 8

var id := 0
var kind := "drowned"
var state := CHASE
## Seconds left in the state.
var t := 0.0
var pos := Vector3.ZERO
var yaw := 0.0
var hp := 1
var max_hp := 1
## How fast it goes with nothing in its way.
var speed := 3.0
## How fat a target it is, and how much room it takes up among the others.
var radius := 0.4
var girth := 0.42
## Goes for the kirk door, not the keepers (unless one is close).
var raider := false
## Which of the seven it has over its shoulder (HordeFolk.all), or -1.
var carry := -1
## What it's after, thought out every third tick: the nearest keeper, one of the seven (as
## `carry`), or the kirk's doors. Whether it has arms to carry anybody off with.
var prey: Node3D
var victim := -1
var for_kirk := false
var taker := false
## Which way it wants to go, and what the others (and the walls) push it aside by: thought
## out every third tick. How fast it's really going.
var want := Vector3.ZERO
var sep := Vector3.ZERO
## How far it's into the space of whoever's in front of it (m). How far it has still to go to
## what it's after (tenths of a metre, round the corners): who gives way to whom.
var ahead := 0.0
var left := 0
## Where it last got to, and how long since it got anywhere else (s).
var rest_at := Vector3.ZERO
var rest_t := 0.0
var moving := 0.0
## Turned away from the kirk (no room at the doors): seconds before it tries again. And, with
## one of the seven over its shoulder, how long it has been held up.
var away_t := 0.0
var jam := 0.0
## What's built in its way, and where it meets it.
var bar: Object
var bar_at := Vector3.ZERO
## Coming ashore: where it will stand, how far it has got (0 to 1), how long it takes, up a
## wall or up a slope; and how much of it is out of the water (metres).
var land := Vector3.ZERO
var rise := 0.0
var rise_t := 1.0
var rise_from := 0.0
var wall := false
## Hanging on under another that's still on its way over the top.
var held := false
var out := 0.0
## Shoved by a blow: a speed that dies away. Rocked by it: how far it leans (radians, the way
## its head has gone) and how fast. Stopped by it: seconds before it comes on again. How much
## it has taken lately, against what it weighs.
var knock := Vector3.ZERO
var lean := Vector2.ZERO
var lean_v := Vector2.ZERO
var reel := 0.0
var shock := 0.0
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
## How it died: thrown which way, how hard, and whether there was anything left of it.
var death_dir := Vector3.ZERO
var death_push := 0.0
var blown := false
## Gone into the sea, with a splash and nothing else.
var sunk := false
## Its own bones gone limp (thrown, or dead), or null: and since when.
var limp: Limp
var limp_t := 0.0
## How long since it was killed, till the light's gone out of its eyes.
var eyes_t := 0.0
## Thrown: the arc it goes by, what's left of its speed, and how high and how long.
var fly := Vector3.ZERO
var fly_y := 0.0
var fly_t := 0.0
var arc := Vector3.ZERO
var touched := false
## A chest kick, not a shot: it bowls the others over, and lands harder.
var kicked := false
var bowled := {}
var last_open := Vector3.ZERO

var body: Node3D
var mesh: MeshInstance3D
var skel: Skeleton3D
var anim: AnimationPlayer
var clips := {}
## How much faster than they're written its clips are run (CharacterRig.made_at).
var clip_rate := 1.0
var clip := ""
## How closely it's being watched: 1 from near by, 2 from far off, 0 by nobody. And how long
## since it was last moved on, and its clip (Swarm: the unwatched take their turns).
var seen := 1
var step_t := 0.0
var anim_t := 0.0
var shown_flash := 0.0
var shown_fade := 0.0
## A LAN client: where the host last had it, how high off the ground, and how far ashore.
var net_pos := Vector3.ZERO
var net_yaw := 0.0
var net_hp := 8
var net_more := 0
