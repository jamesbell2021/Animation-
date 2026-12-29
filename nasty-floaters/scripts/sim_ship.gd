class_name SimShip
extends RefCounted
## One ship as the host simulates it. Plain data; Sim owns all the rules.

var id := 0
var peer := 0             # network peer id; 0 for bots, and for captains who have dropped out
var name := ""
var team := 0
var bot: BotBrain = null  # who's steering, if it isn't a person

var human := false        # a person's ship, even while a bot is minding it
var who := ""             # which person (see Net.player_hello), so we know them when they come back
var gone_t := 0.0         # when they dropped out
var missed := false       # everyone has been told they're away

var pos := Vector2.ZERO
var rot := 0.0
var speed := 0.0
var hp := 100.0
var alive := true
var life := 0             # bumps on every respawn so stale client input is ignored
var respawn_t := 0.0
var sink_t := 0.0
var shield_t := 0.0
var power := -1
var power_t := 0.0
var mines := 0
var burn_t := 0.0
var burn_by := -1
var burn_tick := 0.0
var reload: Array[float] = [0.0, 0.0]
var ram_cd := 0.0
var volley := -1          # the last broadside to hit us, and how much it has done so far
var volley_dmg := 0.0
var cargo := false
var cargo_from := -1      # port index it was loaded at; -2 = salvage (deliver to either port)
var docked := -1
var harbor := -1

# Game modes
var side := -1            # Team Battle: 0 red, 1 blue. Boss modes: 0 fleet, 1 boss. -1 = none
var boss := false        # the Kraken, Mary Celeste, Scorchasaur or Megalodon (Sim.boss_kind says which)
var special_t := 0.0      # a boss's SPACE ability running: dive, phantom or charge
var cd_space := 0.0
var cd_q := 0.0
var cd_e := 0.0
var breath_t := 0.0       # Scorchasaur: flame breath time left
var breath_tick := 0.0
var breach_t := 0.0       # Megalodon: time left in the air during a breach
var breach_from := Vector2.ZERO
var breach_to := Vector2.ZERO
var damage_dealt := 0.0   # to the Kraken (for the awards)

var slow_t := 0.0         # sails torn by chain shot

# Campaign ships (left alone in ordinary games)
var ammo := -1            # special shot always loaded: C.Pick.CHAIN, GRAPE or FIRE
var hp_mult := 1.0
var spd_mult := 1.0
var guns := -1            # cannons a side, or -1 to go by the upgrade level

# For the battle report
var shots := 0
var hits := 0
var dmg_out := 0.0
var dmg_in := 0.0

# Economy and stats
var gold := 0
var spent := 0
var up: Array[int] = [0, 0, 0, 0]
var kills := 0
var deaths := 0
var deliveries := 0
var streak := 0
var clean_runs := 0
var last_hit_by := -1
var last_hit_time := -100.0

# Latest input (from the network, the local keyboard, or a bot brain)
var in_sail := 0          # 0..3: furled, a third, two thirds, full sail
var in_rudder := 0.0      # -1..1
var in_fire: Array[int] = [0, 0]   # absolute press counters, so a lost packet never loses a shot
var in_mine := 0
var done_fire: Array[int] = [0, 0]
var done_mine := 0


func max_hp() -> float:
	return C.max_hp(up[C.Up.HULL]) * hp_mult


func top_speed() -> float:
	var s := C.max_speed(up[C.Up.SAILS]) * spd_mult
	if slow_t > 0.0:
		s *= C.CHAIN_SLOW
	if cargo:
		s *= C.CARGO_SPEED_MULT
	if power == C.Pick.SPEED:
		s *= 1.5
	return s


func cannons() -> int:
	return guns if guns >= 0 else C.cannons(up[C.Up.CANNONS])


func worth() -> int:
	return gold + spent


func bow() -> Vector2:
	return pos + Vector2.from_angle(rot) * C.SHIP_HALF_LEN


func stern() -> Vector2:
	return pos - Vector2.from_angle(rot) * C.SHIP_HALF_LEN


func reset_round_stats() -> void:
	gold = 0
	spent = 0
	up = [0, 0, 0, 0]
	kills = 0
	deaths = 0
	deliveries = 0
	streak = 0
	clean_runs = 0
	cargo = false
	cargo_from = -1
	power = -1
	power_t = 0.0
	mines = 0
	damage_dealt = 0.0
	slow_t = 0.0
	shots = 0
	hits = 0
	dmg_out = 0.0
	dmg_in = 0.0
