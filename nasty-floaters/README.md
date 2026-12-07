# Nasty Floaters

A retro pirate battle for up to **20 players on a school LAN**, built in **Godot 4.3**.
Every ship, island, port, crate and powder keg is a **stacked sprite** (voxel slices drawn one
on top of another), which gives a chunky 3D look from a top-down camera. All the art and sound
is generated in code, so there are no asset files apart from the pixel font.

**The loop:** dock at a port, load cargo, and sail it across the map to the other port for gold.
You can also hunt the traders, sink rivals and scoop up what they spill. Spend your gold on
upgrades at either port. When the timer runs out, the pirate **worth** the most (gold plus
upgrades bought) wins.

![Combat](docs/combat.png)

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
   (5/8/10/15 minutes; **R** cycles the length).
5. At the end there's a podium and awards (*Scourge of the Seas*, *Merchant Prince*,
   *Shipwright*, *Fish Food*). The host presses **ENTER** to go back to warm-up.

**Bots** fill empty places (choose how many on the menu; **+ / -** in warm-up). A real player
joining a full game always bumps a bot. Bots are useful for testing alone or for small groups.

**Network:** UDP port **47480** (game) and **47481** (LAN discovery). On Windows, allow the game
through the firewall for *Private networks* the first time it runs. All PCs need the same build.
Bandwidth is roughly 16 KB/s per student, which is fine on any LAN.

## Controls

| | Keyboard / mouse | Gamepad |
|---|---|---|
| Sail up / down (3 levels) | W / S | A / B |
| Steer | A / D | Left stick |
| Fire port (left) guns | Q or left click | LB |
| Fire starboard (right) guns | E or right click | RB |
| Drop powder keg | SPACE | X |
| Buy upgrade (docked) | 1–4 or click | |
| Scores | TAB (hold) | Back |
| Zoom | Mouse wheel | |
| Leave | ESC twice | |

## Rules at a glance

- **Trade:** cargo loads automatically when you dock (slow down inside the ring). Delivering it
  to the *other* port pays 120 gold, plus 20 for each clean run (deliveries without being sunk,
  up to +100). A full hold makes you 12% slower, and the crates are visible on deck.
- **Plunder:** sinking a ship pays 60 gold plus its **bounty**. You get +40 bounty for each sink
  in a row, and the richest pirate carries +100. A bounty of 100 or more shows a skull flag on
  everyone's minimap. Sunk ships drop 25% of their gold as coins, their cargo as a salvage crate
  (deliverable to either port), and sometimes a powerup.
- **Harbours are safe:** no damage and no firing inside the ring. Docked ships repair.
- **Crates** in mid-sea: repair, double shot, fire shot (burns), fair wind (+50% speed), ghost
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
  game.gd        wires sim + view + HUD + camera + input together
  menu.gd        title screen, colour picker, host/join
  sfx.gd         autoload: retro sounds synthesised at startup
shaders/water.gdshader   pixel-art sea in world space
tools/sim_test.gd        headless balance test: a full round of 20 bots in about 15 s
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

### Testing

```bash
godot --headless --path . -s tools/sim_test.gd                     # balance test, prints PASS/FAIL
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
2. **A new powerup:** e.g. *Chain shot*, which slows the ship it hits. Add it to `C.Pick`, give it
   a colour, handle it in `Sim._collect()` and `_update_balls()`, and add a crate band colour.
3. **A new ship part:** add a crow's nest or a second deck to `StackArt._ship_voxel()`. It's a
   good intro to thinking in voxel slices.
4. **Weather:** a wind direction that speeds up ships sailing downwind (`Sim._update_ship()`),
   shown by drifting wave dashes in `water.gdshader`.
5. **Kraken event:** every few minutes a tentacle zone appears mid-map and damages ships inside.
   This means a new event type, a new effect, and a banner.
6. **Team mode:** red ports vs blue ports, with deliveries counting for the team.

## Credits

Code and generated art: made for the classroom with Claude Code.
Font: [DotGothic16](https://fonts.google.com/specimen/DotGothic16) by Fontworks, under the
SIL Open Font License (`fonts/OFL.txt`).
