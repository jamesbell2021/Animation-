class_name C
## Every tuning number lives here, so balancing the game means editing one file.
## (Good place for students to start modding: change a value, host, play, discuss.)

const GAME_NAME := "Nasty Floaters"
const VERSION := "1.3.1"

# --- Network -----------------------------------------------------------------------------------
const PORT := 47480
const DISCOVERY_PORT := 47481
const MAGIC := "NASTYFLOATERS4"  # bump whenever the network messages change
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
enum Mode { PLUNDER, TEAMS, KRAKEN, GHOST, MONSTER, SHARK }
const MODE_NAMES := ["Plunder (free-for-all)", "Team Battle", "Boss: the Kraken", "Boss: the Mary Celeste", "Boss: the Scorchasaur", "Boss: the Megalodon"]
const MODE_SHORT := ["PLUNDER", "TEAM BATTLE", "BATTLE THE KRAKEN", "BATTLE THE MARY CELESTE", "BATTLE THE SCORCHASAUR", "BATTLE THE MEGALODON"]
const MODE_HELP := [
	"Every pirate for themselves. Richest pirate wins.",
	"Red fleet vs Blue fleet. No friendly fire. Most sinks wins.",
	"Everyone against the Kraken. Sink it before the fleet runs out of ships!",
	"Everyone against a cursed ghost galleon and its skeleton crew!",
	"Everyone against a giant fire-breathing sea monster!",
	"Everyone against a prehistoric giant shark. It smells blood!",
]
const SIDE_NAMES := ["Red Raiders", "Blue Barnacles"]
const SIDE_COLORS := [Color("ff4a4a"), Color("4a8cff")]

# --- Bosses ------------------------------------------------------------------------------------
# A boss is one huge ship-like creature against the whole fleet, played by the computer or by a
# random player. Every boss uses the same three buttons: Q, E and SPACE.
enum Boss { KRAKEN, GHOST, MONSTER, SHARK }
const BOSS_NAMES := ["The Kraken", "The Mary Celeste", "The Scorchasaur", "The Megalodon"]
const BOSS_COLORS := [Color("ff9ab0"), Color("8dffb4"), Color("ffa84a"), Color("9fc4e8")]
const BOSS_ABILITIES := [
	["Tentacle slam", "Tidal wave", "Dive"],
	["Cursed broadside", "Skeleton boarders", "Phantom"],
	["Fire breath", "Stomp", "Charge"],
	["Chomp", "Breach", "Blood frenzy"],
]
const BOSS_COOLDOWNS := [[1.8, 6.0, 10.0], [3.2, 8.0, 14.0], [4.5, 6.0, 8.0], [2.6, 7.0, 12.0]]   # Q, E, SPACE
const BOSS_RADIUS := [26.0, 30.0, 26.0, 24.0]         # body hitbox
const BOSS_SPEED := [92.0, 84.0, 80.0, 104.0]
const BOSS_TURN := [2.4, 1.1, 2.0, 1.9]
const BOSS_BASE_HP := [380.0, 380.0, 380.0, 380.0]
const BOSS_HP_PER_PIRATE := [75.0, 40.0, 62.0, 61.0]
const BOSS_TOUCH_DAMAGE := 8.0
const BOSS_REGEN := 5.0              # HP per second when it hasn't been hit for a while
const BOSS_GOLD_PER_DAMAGE := 0.5
const BOSS_SLAYER_PAY := 250
const FLEET_LIVES_PER_PIRATE := 2

# The Kraken: grabs and drowns
const KRAKEN_DIVE_SPEED := 1.7       # speed multiplier underwater
const KRAKEN_SLAM_DAMAGE := 34.0
const KRAKEN_SLAM_RADIUS := 42.0
const KRAKEN_SLAM_REACH := 62.0      # how far ahead the tentacle lands
const KRAKEN_SLAM_WINDUP := 0.45     # warning ring before it lands: time to dodge
const KRAKEN_WAVE_DAMAGE := 18.0
const KRAKEN_WAVE_RADIUS := 120.0
const KRAKEN_DIVE_TIME := 3.0
const KRAKEN_SURFACE_DAMAGE := 22.0
const KRAKEN_SURFACE_RADIUS := 60.0

# The Mary Celeste: a ghost galleon that sails like a ship (it needs speed to turn)
const GHOST_GUNS := 7                # cannons each side, both sides at once
const GHOST_BALL_DAMAGE := 10.0
const GHOST_BOATS := 3               # skeleton boarding boats per launch
const GHOST_BOAT_SPEED := 125.0
const GHOST_BOAT_LIFE := 7.0
const GHOST_BOAT_DAMAGE := 24.0
const GHOST_PHANTOM_TIME := 3.0      # see-through, untouchable and faster
const GHOST_PHANTOM_SPEED := 1.6

# The Scorchasaur: wades through the shallows and over islands
const MONSTER_LAND_SPEED := 0.55     # speed multiplier while walking over an island
const MONSTER_BREATH_TIME := 1.4
const MONSTER_BREATH_RANGE := 170.0
const MONSTER_BREATH_ANGLE := 0.45   # half-width of the flame cone, radians
const MONSTER_BREATH_DAMAGE := 3.5   # per 0.15 s tick, and it sets ships on fire
const MONSTER_STOMP_DAMAGE := 16.0
const MONSTER_STOMP_RADIUS := 135.0
const MONSTER_CHARGE_TIME := 1.1
const MONSTER_CHARGE_SPEED := 250.0
const MONSTER_CHARGE_DAMAGE := 24.0

# The Megalodon: a prehistoric giant shark. Fast, can't leave the water (except by leaping).
const SHARK_BITE_RANGE := 66.0       # how far in front the jaws reach
const SHARK_BITE_ANGLE := 0.6        # half-width of the bite, radians
const SHARK_BITE_DAMAGE := 24.0
const SHARK_BLOOD_BONUS := 1.35      # "smells blood": bites on ships under 40% health hurt more
const SHARK_BREACH_DIST := 210.0     # how far a breach leaps
const SHARK_BREACH_TIME := 0.9       # in the air: untouchable, and it can clear an island
const SHARK_BREACH_DAMAGE := 22.0
const SHARK_BREACH_RADIUS := 95.0
const SHARK_FRENZY_TIME := 4.0
const SHARK_FRENZY_SPEED := 1.45     # speed and turning multiplier in a frenzy
const SHARK_FRENZY_BITE_RATE := 2.0  # the bite recharges this many times faster in a frenzy
const SHARK_FRENZY_HEAL := 0.4       # heals this share of bite damage in a frenzy


static func is_boss_mode(mode: int) -> bool:
	return mode >= Mode.KRAKEN


static func boss_kind(mode: int) -> int:
	return clampi(mode - Mode.KRAKEN, 0, Boss.SHARK)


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
