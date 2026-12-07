class_name C
## Every tuning number lives here, so balancing the game means editing one file.
## (Good place for students to start modding: change a value, host, play, discuss.)

const GAME_NAME := "Nasty Floaters"
const VERSION := "1.1"

# --- Network -----------------------------------------------------------------------------------
const PORT := 47480
const DISCOVERY_PORT := 47481
const MAGIC := "NASTYFLOATERS2"  # bump whenever the network messages change
const MAX_SHIPS := 20
const SNAP_RATE := 30.0          # host -> clients world snapshots per second
const INPUT_RATE := 30.0         # client -> host input packets per second
const INTERP_DELAY := 0.075      # clients render this far in the past so they can interpolate

# --- World -------------------------------------------------------------------------------------
const MAP_W := 3200.0
const MAP_H := 1800.0
const ISLAND_COUNT := 13
const HARBOR_RADIUS := 200.0     # safe zone: no damage, no firing
const DOCK_RADIUS := 95.0        # slow down inside this to dock (load/deliver, repair, shop)
const DOCK_MAX_SPEED := 40.0

# --- Ships -------------------------------------------------------------------------------------
const BASE_SPEED := 105.0
const SPEED_PER_LV := 16.0
const ACCEL := 42.0
const DECEL := 70.0
const TURN_RATE := 1.75          # radians per second at full steerage
const SHIP_HALF_LEN := 13.0      # hit capsule: a segment from stern to bow...
const SHIP_RADIUS := 7.0         # ...with this radius
const BASE_HP := 100.0
const HP_PER_LV := 35.0
const BASE_CANNONS := 3
const BASE_RELOAD := 2.6
const RELOAD_PER_LV := 0.45
const BALL_SPEED := 330.0
const BALL_FLIGHT := 0.85        # seconds in the air; range ~ BALL_SPEED * BALL_FLIGHT
const BALL_DAMAGE := 9.0
const BALL_SPREAD := 0.06
const FIRE_BURN_TIME := 4.0
const BURN_DPS := 4.0
const RAM_DAMAGE := 6.0
const RESPAWN_TIME := 4.0
const SPAWN_SHIELD := 3.0
const DOCK_REPAIR_PER_SEC := 30.0
const CARGO_SPEED_MULT := 0.88   # a full hold is slower: the trader's risk

# --- Economy -----------------------------------------------------------------------------------
const DELIVERY_PAY := 120
const CLEAN_RUN_BONUS := 20      # extra per delivery in a row without being sunk (max 5 stacks)
const KILL_PAY := 60
const STREAK_BOUNTY := 40        # each sink in a row puts this much extra on your head
const LEADER_BOUNTY := 100       # the richest pirate is always worth more
const WANTED_AT := 100           # bounty that earns the skull flag
const LOOT_DROP_FRACTION := 0.25 # share of gold a sunk ship spills into the sea
const LATE_JOIN_GOLD := 100
const UPGRADE_COST := [100, 200, 350]
const UPGRADE_MAX := 3

enum Up { HULL, CANNONS, RELOAD, SAILS }
const UP_NAMES := ["Hull", "Cannons", "Reload", "Sails"]
const UP_DESC := ["+35 max HP", "+1 cannon a side", "faster reload", "faster ship"]

# --- Pickups and floaters ----------------------------------------------------------------------
enum Pick { COIN, CARGO, REPAIR, TRIPLE, FIRE, SPEED, SHIELD, MINES }
const PICK_NAMES := ["Gold", "Salvaged cargo", "Repair kit", "Double shot", "Fire shot", "Fair wind", "Ghost hull", "Powder kegs"]
const PICK_COLORS := [Color("ffd23f"), Color("c08a4a"), Color("5fd35f"), Color("ff9a2e"), Color("ff4b2b"), Color("e8f6ff"), Color("b07cff"), Color("2b2b2b")]
const POWER_TIME := {Pick.TRIPLE: 15.0, Pick.FIRE: 15.0, Pick.SPEED: 10.0, Pick.SHIELD: 8.0}
const REPAIR_AMOUNT := 50.0
const MINES_PER_PICKUP := 3
const MAX_SEA_CRATES := 10
const CRATE_SPAWN_EVERY := 5.0
const MAX_SEA_MINES := 14
const MINE_SPAWN_EVERY := 7.0
const MINE_DAMAGE := 32.0
const MINE_BLAST_RADIUS := 46.0
const MINE_ARM_TIME := 1.0
const PICKUP_RADIUS := 18.0
const COIN_LIFETIME := 45.0

# --- Game modes --------------------------------------------------------------------------------
enum Mode { PLUNDER, TEAMS, KRAKEN }
const MODE_NAMES := ["Plunder (free-for-all)", "Team Battle", "Battle the Kraken"]
const MODE_SHORT := ["PLUNDER", "TEAM BATTLE", "BATTLE THE KRAKEN"]
const MODE_HELP := [
	"Every pirate for themselves. Richest pirate wins.",
	"Red fleet vs Blue fleet. No friendly fire. Most sinks wins.",
	"Everyone against the Kraken. Sink it before the fleet runs out of ships!",
]
const SIDE_NAMES := ["Red Raiders", "Blue Barnacles"]
const SIDE_COLORS := [Color("ff4a4a"), Color("4a8cff")]

# --- The Kraken --------------------------------------------------------------------------------
const KRAKEN_BASE_HP := 400.0
const KRAKEN_HP_PER_PIRATE := 90.0
const KRAKEN_RADIUS := 26.0        # body hitbox
const KRAKEN_SPEED := 92.0
const KRAKEN_TURN := 2.4
const KRAKEN_DIVE_SPEED := 1.7     # speed multiplier underwater
const KRAKEN_SLAM_DAMAGE := 34.0
const KRAKEN_SLAM_RADIUS := 42.0
const KRAKEN_SLAM_REACH := 62.0    # how far ahead the tentacle lands
const KRAKEN_SLAM_WINDUP := 0.45   # warning ring before it lands: time to dodge
const KRAKEN_SLAM_COOLDOWN := 1.8
const KRAKEN_WAVE_DAMAGE := 18.0
const KRAKEN_WAVE_RADIUS := 120.0
const KRAKEN_WAVE_COOLDOWN := 6.0
const KRAKEN_DIVE_TIME := 3.0
const KRAKEN_DIVE_COOLDOWN := 10.0
const KRAKEN_SURFACE_DAMAGE := 22.0
const KRAKEN_SURFACE_RADIUS := 60.0
const KRAKEN_TOUCH_DAMAGE := 8.0
const KRAKEN_REGEN := 5.0          # HP per second when it hasn't been hit for a while
const KRAKEN_GOLD_PER_DAMAGE := 0.5
const KRAKEN_SLAYER_PAY := 250
const FLEET_LIVES_PER_PIRATE := 2

# --- Round -------------------------------------------------------------------------------------
enum Round { WARMUP, COUNTDOWN, PLAYING, ENDED }
const COUNTDOWN_TIME := 3.0
const ROUND_LENGTHS := [5, 8, 10, 15]   # minutes, chosen by the host

# --- Palette (matches the brown-hull, tan-sail, teal-sea look) ---------------------------------
const WATER := Color("0e5461")
const WATER_LIGHT := Color("3a8f9a")
const FOAM := Color("bfe6e6")
const HULL_DARK := Color("3d2618")
const HULL := Color("6b4428")
const HULL_LIGHT := Color("8c5a33")
const DECK := Color("a87547")
const DECK_LINE := Color("8f6038")
const SAIL := Color("d2b98f")
const SAIL_SHADE := Color("a68e6a")
const MAST := Color("4a2e1c")

const TEAM_COLORS := [
	Color("e23b3b"), Color("3b6fe2"), Color("3fc24a"), Color("f2d13a"), Color("9b4ae2"),
	Color("f28a2e"), Color("38d6d6"), Color("f26fb8"), Color("f4f4f4"), Color("222222"),
	Color("a6e23b"), Color("1d3b8f"), Color("8f1d2b"), Color("d63ad0"), Color("c9a227"),
	Color("9aa3ad"), Color("6ff2b0"), Color("ff7f6b"), Color("c3a6ff"), Color("6b7f1d"),
]
const TEAM_COLOR_NAMES := [
	"Red", "Blue", "Green", "Yellow", "Purple", "Orange", "Cyan", "Pink", "White", "Black",
	"Lime", "Navy", "Maroon", "Magenta", "Gold", "Silver", "Mint", "Coral", "Lavender", "Olive",
]

const BOT_NAMES := [
	"Captain Soggy", "Barnacle Bev", "One-Eyed Wil", "Salty Sue", "Bilge Rat Bob",
	"Mad Maggie", "Davy Bones", "Peg-Leg Pete", "Scurvy Sam", "Cutlass Kev",
	"Rusty Rita", "Gully Gus", "Kraken Kate", "Old Briny", "Polly Plank",
	"Squid Vicious", "Long John Cider", "Seaweed Steve", "Barry Cuda", "Anne Chovy",
]


static func max_hp(hull_lv: int) -> float:
	return BASE_HP + HP_PER_LV * hull_lv


static func max_speed(sail_lv: int) -> float:
	return BASE_SPEED + SPEED_PER_LV * sail_lv


static func reload_time(lv: int) -> float:
	return BASE_RELOAD - RELOAD_PER_LV * lv


static func cannons(lv: int) -> int:
	return BASE_CANNONS + lv


## Direction a broadside fires. side 0 = port (left of the bow), 1 = starboard (right).
static func side_dir(rot: float, side: int) -> Vector2:
	return Vector2.from_angle(rot - PI * 0.5 if side == 0 else rot + PI * 0.5)
