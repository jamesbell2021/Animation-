# Nasty Floaters

A retro pirate battle for up to **20 players on a school LAN**, built in **Godot 4.3**.
Every ship, island, port, crate and powder keg is a **stacked sprite** (voxel slices drawn one
on top of another), which gives a chunky 3D look from a top-down camera. All the art and sound
is generated in code, so there are no asset files apart from the pixel font.

It also has a **single-player campaign**: eight missions, with the story told by a children's
pop-up book. Students can **make their own missions** in a text file.

![The pop-up book](docs/popup_book.png)

**The loop:** dock at a port, load cargo, and sail it across the map to the other port for gold.
You can also hunt the traders, sink rivals and scoop up what they spill: every hit pays. Spend
your gold on upgrades at either port. When the timer runs out, the pirate **worth** the most (gold plus
upgrades bought) wins.

![Combat](docs/combat.png)

## The campaign

*Campaign: the story* on the menu. No network needed.

| # | Mission | Goal |
|---|---|---|
| 1 | First Blood | Sink three raiders |
| 2 | Plunder Run | Collect ten treasure chests before time runs out |
| 3 | Harbour Defence | Beat three waves before Port Grub falls |
| 4 | The Convoy | Get two of three merchants through the fog |
| 5 | The Kraken | Boss, with three friendly ships |
| 6 | Ghost Fleet | Sink the drowned crew in a storm while the Mary Celeste hunts you |
| 7 | The Scorchasaur | Boss, with two friendly ships |
| 8 | The Megalodon | Final boss, alone |

- Each mission has three stars: win, don't lose a ship, and beat the target time.
- Gold buys upgrades and special shot in the shipyard between missions. You keep half your
  plunder when you lose, so you can always get stronger and try again.
- Easy, Normal or Hard can be changed at any time.
- **ESC** pauses. From there, **R** restarts and **BACKSPACE** leaves.
- Progress is saved on each PC, in `user://campaign.cfg`.

**Battle the bots** on the menu plays any of the modes below on your own.

### Make your own missions

*Campaign > Custom missions > Open missions folder* gives you an example and a guide
(`custom_missions/MISSION_GUIDE.txt`). A mission is one JSON file: ships, waves, weather, goal,
messages and even its own pop-up book story. If something is wrong, the game says what to fix in
plain English, and it spots missions that can't be won. **ESC** then **R** reloads the file, so
students can edit and retry without closing the game.

![The campaign screen](docs/campaign.png)

## Phones and tablets

The Android app plays everything: Wi-Fi battles, the campaign and bots. Phones and PCs can be in
the same battle, and **a phone can host**, so a class can play with no PC at all.

![The phone version](docs/phone.png)

- **Left thumb:** push the way you want to sail, and the ship turns that way.
- **Right thumb:** hold a gun button to keep firing. The little ship on each button is turned the
  way yours is, with the shots leaving the side that button fires. SLOWER and FASTER set the sails.
- *Options* has **auto-fire**, vibration, text size, colour-blind colours, beginner tips and an fps
  counter.
- **Locked phones don't end the game.** See *If someone drops out*, below.
- Many school networks stop phones from seeing each other. If the game isn't in the list, use
  one phone's hotspot (most allow up to 10 phones) or a spare router. No internet is needed.
- Custom missions are for PCs only.

To try the phone version on a PC: `godot --path . -- --touch` (the mouse is one finger).

**Building the app:** the *Android* export preset needs the Android SDK and a signing key. Android
only installs an update signed with the same key as before, so the key is kept private and is not
in this repository. Set `GODOT_ANDROID_KEYSTORE_RELEASE_PATH`, `_USER` and `_PASSWORD`, and raise
`version/code` for every release. CI builds a throwaway copy and plays it on an emulated phone
(`tools/android_smoke.sh`).

## Weather

The host picks it on the menu (or presses **V** in warm-up).

- **Fog:** you can only see ships near you. So can the bots.
- **Storm:** gusts push ships off course. The dial by the minimap shows the wind. Harbours are
  sheltered. Lightning is a slow, soft glow rather than a flash.

## Accessibility

*Options* on the menu:

- change any key
- large or extra large text in the game
- colour-blind team colours (red becomes orange)
- beginner tips: the first mate talks new players through their first trip, one tip at a time.
  Each tip goes away for good once you've done what it says. To start them again for the next
  person, switch them off and on.

They're remembered on each PC and don't affect anyone else.

## Game modes

The host picks the mode on the menu (or presses **G** in warm-up).

| Mode | Who wins | Notes |
|---|---|---|
| **Plunder** (free-for-all) | The pirate worth the most when time runs out | The original game: trade, plunder, scavenge |
| **Team Battle** | The side with more sinks: *Red Raiders* vs *Blue Barnacles* | Teams are shuffled and evened out each round. Sails turn red or blue, and each team respawns at its own port. No friendly fire: allies' cannonballs sail straight through you. Trading still earns gold for upgrades |
| **Battle the Kraken** | The fleet if the Kraken dies; the Kraken if the fleet runs out of ships or time runs out | One huge sea monster against everyone. The host chooses whether **the computer** or **a random player** is the boss (**K** in warm-up) |
| **Battle the Mary Celeste** | As above | A huge death galleon with an undead crew |
| **Battle the Scorchasaur** | As above | A fire-breathing sea monster that can wade over islands |
| **Battle the Megalodon** | As above | A prehistoric giant shark that smells blood |

![Battle the Kraken](docs/kraken.png)

**Bosses match the size of the fleet.** Every boss has more health the more pirates there are, and
with fewer than 14 it also hits more softly and heals more slowly, so three friends get a fair
fight too. From 14 ships up you face all of it.

**The Kraken** has a big health bar (380, plus 75 for each pirate) and slowly heals if nobody hits
it for 4 seconds. It can't enter harbours. The fleet shares
2 lives per pirate + 3, and each ship the Kraken drags under costs one. A Kraken player uses
the normal keys:

| Key | Ability |
|---|---|
| W/S, A/D | Swim (it turns on the spot) |
| Q | **Tentacle slam**: a red target appears ahead, and 0.45 s later a tentacle smashes down (34 damage). Dodge it! |
| E | **Tidal wave**: hurts and shoves every ship nearby (6 s cooldown) |
| SPACE | **Dive**: 3 s underwater, fast and untouchable, then bursts up and damages everything around it |

![The Mary Celeste](docs/mary_celeste.png)

**The Mary Celeste** is a huge, slow-turning galleon, so the trick is to stay off its beam:

| Key | Ability |
|---|---|
| W/S, A/D | Sail (it turns slowly and must be moving to turn) |
| Q | **Cursed broadside**: 7 guns fire from *both* sides at once, with ghostly green shot |
| E | **Skeleton boarders**: three rowing boats full of skeletons chase the nearest ships. Each one that reaches you does 24 damage and stops you dead. Outrun them, or reach a harbour |
| SPACE | **Phantom**: 3 s see-through, untouchable and faster, and it sails straight through islands |

![The Scorchasaur](docs/scorchasaur.png)

**The Scorchasaur** is an original monster (a big, horned reptile with glowing back plates):

| Key | Ability |
|---|---|
| W/S, A/D | Wade. It can walk over islands (slowly), so hiding behind one won't save you |
| Q | **Fire breath**: a cone of flame in front for 1.4 s. Sets ships alight and sets off powder kegs |
| E | **Stomp**: a shockwave that hurts and shoves everything around it |
| SPACE | **Charge**: a fast lunge that rams ships aside (30 damage). It can still be hit while charging |

![The Megalodon](docs/megalodon.png)

**The Megalodon** is the fastest boss, a huge prehistoric shark that cruises half-submerged
with its fin cutting the water. It can't go on land, except by leaping over it:

| Key | Ability |
|---|---|
| W/S, A/D | Swim (fast, and it turns on the spot) |
| Q | **Chomp**: bites everything in its jaws (24 damage). It *smells blood*: ships under 40% health take half as much again |
| E | **Breach**: leaps 210 px ahead, untouchable in the air (it can clear an island), and crashes down on the red target, hurting and shoving everything there |
| SPACE | **Blood frenzy**: 4 s faster and twistier, the bite recharges twice as fast, and every bite heals it |

Fleet tip: keep your hull repaired, because wounded ships attract it. When the red ring appears,
it's about to land there.

Pirates earn gold for every point of damage they do to the boss, and 250 for the killing blow.
There's an award for the most damage (*Kraken Wrangler*, *Ghostbuster*, *Monster Tamer* or
*Shark Hunter*). They were balanced by letting bots fight them: a few ships win about half the time,
and a full fleet usually wins.

## Festive mode

![Festive mode](docs/festive.png)

From **1 December to 6 January** the game switches to its Christmas look by itself: falling
snow, snowy islands and ports, a decorated Christmas tree on every island and in both towns,
Santa hats and fairy lights on every ship (and Santa hats on the bosses), cargo wrapped as
presents, sleigh-bell coins, and a chiptune *Deck the Halls* in matches. The **Festive** button on
the menu cycles *auto / on / off* (remembered). It's purely cosmetic and decided on each PC, so
mixed settings in one game are fine.

| Projector view | End of round |
|---|---|
| ![Projector](docs/projector.png) | ![Podium](docs/podium.png) |

## Running it in class

1. Open `nasty-floaters/project.godot` in Godot 4.3 and press Play, or export it (see below)
   and copy the `.exe` to every PC.
2. **Teacher PC:** *Host on projector (watch only)* puts the whole match on the big screen and
   follows the richest pirate. Press **M** for the whole map, **SPACE** for the next ship.
   *Host and play* is the same, but you get a ship too.
3. **Students:** type a name, pick a sail colour, then pick the game from the list. If the list
   stays empty (some school networks block broadcasts), type the IP shown on the host's screen.
4. While in **warm-up**, everyone sails around and practises with no damage. When everyone's in,
   the host presses **ENTER**. There's a 3-second countdown, then the round runs
   (5/8/10/15 minutes; **R** cycles the length, **G** the game mode, **K** who plays the boss, **V** the weather, **B** how good the bots are).
5. At the end there's a podium and awards (*Scourge of the Seas*, *Merchant Prince*,
   *Shipwright*, *Fish Food*). Hold **TAB** for the
   **battle report**: everyone's shots, accuracy, damage dealt and taken. It's worth a screenshot
   for coursework. The host presses **ENTER** to go back to warm-up.

**If someone drops out** (a locked phone, a closed game, bad Wi-Fi):

- Their **first mate**, a bot, takes the helm within a few seconds. In Plunder it waits safely in
  port and doesn't spend their gold; in the other modes their side still needs the ship, so it
  fights on. The scoreboard shows them as *away*.
- When they come back they get **the same ship, gold and upgrades**. A locked phone gets back in by
  itself. If they closed the game, they join again with the same name on the same device. The ship
  is kept until the round is over.
- If it's the **host** who has gone quiet, everybody waits for them, for up to a minute, and then
  the battle carries on where it stopped.

**Bots** fill empty places (choose how many on the menu; **+ / -** in warm-up). A real player
joining a full game always bumps a bot. Bots are useful for testing alone or for small groups.

**Network:** UDP port **47480** (game) and **47481** (LAN discovery). On Windows, allow the game
through the firewall for *Private networks* the first time it runs. Version 2.2 can play with 2.0
and 2.1, but update everyone if you can: the older ones soon give up on a host whose phone is locked.
Bandwidth is roughly 16 KB/s per student, which is fine on any LAN.

## Controls

| | Keyboard / mouse | Gamepad |
|---|---|---|
| Sail up / down (3 levels) | W / S | A / B |
| Steer | A / D | Left stick |
| Fire port (left) guns | Q or left click | LB or LT |
| Fire starboard (right) guns | E or right click | RB or RT |
| Drop powder keg | SPACE | X |
| Buy upgrade (docked) | 1–4 or click | |
| Scores | TAB (hold) | Back |
| Zoom | Mouse wheel | |
| Fullscreen on/off (remembered) | F11 or Alt+Enter | |
| Leave (LAN game) / pause (on your own) | ESC twice / ESC | |

These are the starting keys. Change them in *Options*.

**Controller rumble:** a gamepad vibrates whenever the camera shakes: a short kick for your own
broadside, a thump when you're hit, a big rumble for nearby explosions and boss attacks. The
**Rumble** button on the menu turns it off (remembered).

## Rules at a glance

- **Trade:** cargo loads automatically when you dock (slow down inside the ring). Delivering it
  to the *other* port pays 120 gold, plus 20 for each clean run (deliveries without being sunk,
  up to +100). A full hold makes you 12% slower, and the crates are visible on deck.
- **Plunder:** every hit on another pirate pays 1 gold for every 2 points of damage. Sinking a ship
  pays 60 more, plus its **bounty**. You get +40 bounty for each sink
  in a row, and the richest pirate carries +100. A bounty of 100 or more shows a skull flag on
  everyone's minimap. Sunk ships drop 25% of their gold as coins, their cargo as a salvage crate
  (deliverable to either port), and sometimes a powerup.
- **Guns** hit 50% harder in battles of up to 8 ships, where fights are rare, and ease off to normal
  for a full 20. One broadside never takes more than 90% of a full hull. (Not in the campaign or
  against bosses.)
- **Harbours are safe:** no damage and no firing inside the ring. Docked ships repair.
- **Crates** in mid-sea: repair, double shot, fire shot (burns), chain shot (halves
  the target's speed for 4 seconds), grapeshot (short range, three small balls per gun), fair wind (+50% speed), ghost
  hull (no damage), powder kegs (drop behind you with SPACE).
- **Nasty floaters:** wild powder kegs with a red fuse. They explode on contact or when shot, and
  chain-react. Kegs that players drop blink faster.
- **Upgrades** (3 levels each, costing 100/200/350): Hull (+35 HP), Cannons (+1 a side),
  Reload (faster), Sails (faster).
- Late joiners start with 100 gold. Unclaimed coins sink after 45 s.

## How it's built (good for teaching)

```
scripts/
  const.gd       every tuning number (balance lives here)
  net.gd         autoload: ENet host/join, UDP discovery beacons, RPCs, snapshot packing
  sim.gd         the authoritative game rules (host only): ships, cannonballs, loot, rounds
  sim_ship.gd    one ship's data
  bot_brain.gd   AI captains that press the same "buttons" a player does
  world_map.gd   seeded map: islands, ports, collision helpers (identical on every PC)
  stack_art.gd   the voxel models -> sprite-stack atlases, baked islands and port towns
  view.gd        draws the world, interpolates snapshots, turns events into effects
  hud.gd         HUD, shop, minimap, scoreboard, podium
  guide.gd       the first mate's tips for beginners
  game.gd        wires sim + view + HUD + camera + input together
  mission.gd     a campaign mission: reads the JSON, sends in ships, decides who won
  popup_book.gd  the pop-up book cutscenes, drawn entirely with polygons
  campaign_screen.gd   mission list, shipyard, custom missions
  options_screen.gd    keys, text size, colour-blind colours
  profile.gd     campaign save: gold, upgrades, stars
  settings.gd    accessibility and key settings
  menu_kit.gd    buttons and labels shared by the menu screens
  touch.gd       is this a phone, and its settings
  touch_pad.gd   on-screen stick and buttons (follows every finger separately)
  phone_menu.gd  the title screen for phones
  menu.gd        title screen, colour picker, host/join
  sfx.gd         autoload: retro sounds synthesised at startup
missions/*.json          the eight campaign missions and their stories
shaders/water.gdshader   pixel-art sea in world space
shaders/fog.gdshader     fog with a clear patch around your ship
tools/sim_test.gd        headless balance test: a full round of 20 bots in about 20 s (any mode)
```

- **Host-authoritative networking.** Clients send only their inputs. Firing uses *absolute press
  counters*, so a lost packet can delay a shot but never drop it. The host simulates and sends
  **snapshots** (30/s, unreliable, ~26 bytes per ship) and **events** (reliable: shots, hits,
  sinkings, pickups...). Clients draw 75 ms in the past and interpolate, so motion is smooth.
  The host's own screen goes through the same event path, so every PC sees the same effects.
- **Sprite stacking.** `StackArt._ship_voxel()` describes a ship as a function of `(x, y, z)`.
  Each z-layer becomes one cell of an atlas, and `View._draw_ship()` draws every layer rotated to
  the heading and lifted one pixel per layer. A small sideways shift per layer fakes the ship's
  roll, which gets kicked by broadsides and hits. Islands and ports never rotate, so they're
  baked once into a single texture from a heightmap.
- **Only the seed crosses the network** for the map. Every PC generates the same islands.
- **Coming back.** Each copy of the game makes up a random id and sends it with the player's name, so
  the host knows who has returned. The id tells it nothing about the person or their device.

### Testing

```bash
godot --headless --path . -s tools/sim_test.gd                     # balance test, prints PASS/FAIL
godot --headless --path . -s tools/sim_test.gd -- --mode=2         # ...for a mode (0 Plunder, 1 Teams, 2 Kraken, 3 Mary Celeste, 4 Scorchasaur, 5 Megalodon)
godot --headless --path . -s tools/mission_test.gd                 # plays every campaign mission; add -- --only=3 for one
godot --headless --path . -s tools/weapon_test.gd                  # each kind of shot, what it earns, and the storm
godot --headless --path . -s tools/crew_test.gd                    # captains who drop out, and bosses for small fleets
godot --headless --path . -s tools/guide_test.gd                   # a beginner's first trip; add -- --touch for a phone
GODOT=godot tools/dropout_test.sh                                  # locks phones and closes apps in a real network game
godot --headless --path . -s tools/save_test.gd                    # settings, keys, gold and stars
godot --headless --path . -s tools/flow_test.gd                    # presses the keys through the campaign screens
godot --headless --path . -s tools/touch_test.gd -- --touch        # the phone version, with several fingers
godot --path . -- --mission=5 --autopilot                          # watch the computer play a mission
godot --headless --path . -- --host --bots=19 --autostart --log    # headless host
godot --headless --path . -- --join=127.0.0.1 --randominput --log  # headless client
```

`--shot=file.png --shot-at=SECONDS` saves a screenshot (needs a window), and `--quit-after=S`
exits. The networking has been tested with 19 headless clients plus a host on one machine.

### Exporting

`export_presets.cfg` has **Windows** and **Linux** presets (Project > Export, after installing the
4.3 export templates). The GitHub workflow `.github/workflows/nasty-floaters.yml` runs the
balance test and builds both on every push. Download them from the run's *Artifacts*.

## Ideas for student extensions

Each of these touches one or two systems, so they work well as assignment briefs.

1. **Balance pass:** change one number in `const.gd` (e.g. `DELIVERY_PAY`, `KILL_PAY`), run
   `tools/sim_test.gd` and a class match, then argue whether trading or plundering is now better.
2. **Design a campaign mission:** write one in JSON with its own pop-up story, then swap with a
   classmate and playtest. Watch where they get stuck, then rebalance it.
3. **A new ship part:** add a crow's nest or a second deck to `StackArt._ship_voxel()`. It's a
   good intro to thinking in voxel slices.
4. **A new paper cut-out:** draw one for the pop-up book by adding an `_art_` function to
   `popup_book.gd` and its name to `Mission.ARTS`.
5. **A new boss ability:** e.g. a Kraken *Ink cloud*, a dark patch that hides ships inside it. Add an
   event in `Sim._update_boss()`, an effect in `View._apply_event()`, and a line in
   `C.BOSS_ABILITIES`. Then rebalance with `tools/sim_test.gd -- --mode=2`.
6. **A fifth boss:** add it to `C.Mode`, `C.Boss` and the `BOSS_*` tables in `const.gd`, a
   movement function and abilities in `sim.gd`, a brain in `bot_brain.gd`, a voxel model in
   `stack_art.gd` and a draw function in `view.gd`. The four existing bosses show the pattern
   (the Megalodon was added last, so `git log` shows exactly which files a new boss touches).
7. **Capture the treasure:** a new mode where a chest spawns mid-map and teams race to bring it
   home. Add it to `C.Mode`, then follow every `match mode:` in `sim.gd`.
8. **Smarter bots:** the fleet bots circle the boss at cannon range (`BotBrain._engage()`).
   Can you make them spread out so one tidal wave can't hit them all?

## Credits

Code and generated art: made for the classroom with Claude Code.
Font: [DotGothic16](https://fonts.google.com/specimen/DotGothic16) by Fontworks, under the
SIL Open Font License (`fonts/OFL.txt`).
