# Decisions

Judgement calls made where the spec was open, contradictory, or would not work as written. Newest phases append below.

## Vertical slice

### Geometry and camera
- **Camera framing.** From (0, 22, 18) a 45° vertical field of view cannot hold the whole 14 m island: the front rim needs about 45.2°. The camera keeps its position but uses FOV 47 and looks at (0, 0, 3.8) instead of the origin. Measured at 1600×900, every point of the rim and the lighthouse top are inside the frustum.
- **Fence ring.** Eight sections of 4 m on a 9 m ring leave 2.9 m holes, which contradicts "fences form a closed ring". Each section now spans its chord of the ring minus a 1.0 m gap (about 5.9 m long). The narrowest gap between fence ends measures 0.92 m: a keeper (0.70 m wide) can squeeze through, a Bloated (1.0 m) cannot. This keeps the ring closed to enemies without trapping the player inside it.
- **Fence orientation.** Positions use (sin a, 0, cos a) so `rotation.y = a` makes local +X the ring tangent. A test checks the tangent is perpendicular to the radius.
- **Lighthouse lamp housing.** The red band and dark cap surround the spot light at y 8.6, so both have shadow casting turned off. Otherwise the shadow-casting spot light would be blocked by its own housing.
- **Enemy collision height.** The Bloated collision cylinder sits at y 0.9 instead of 0.85, so its bottom is 5 cm above the body origin and never catches the rim of the island when it walks up out of the sea.
- **Keeper stays on the rock.** The keeper is clamped to a 13.5 m radius so nobody walks off the island and falls forever. This rule was otherwise planned for Phase D.

### Interaction
- **Interact distance uses the structure surface.** Structures expose `surface_distance(point)`. The lighthouse subtracts its 1.6 m radius; fences measure to the nearest point of the segment. This replaces "subtract 1.5 for Fence", which fails on a 5.9 m fence. The Bloated burst uses the same measure. Without it a Bloated that stops 3.5 m from the lighthouse centre would never be within its 3 m burst radius.
- **Lighthouse E action when damaged and the lamp needs fuel.** Strictly following the spec, a damaged lighthouse only offers repair, so a guttering lamp could not be refuelled without driftwood and scrap. Now E repairs when the repair is affordable or refuelling is impossible; otherwise it refuels. The prompt always ends with "[R] Operate lamp".
- **Repairing the lighthouse re-lights a guttering lamp** when it has fuel, by calling the lamp's recover check. Without this a destroyed-then-repaired lighthouse would stay guttering.
- **Dusk with a destroyed lighthouse or an empty tank** starts the lamp in GUTTERING rather than BURNING.
- **Attacking is disabled while operating the lamp**, since operating locks the keeper in place.

### Enemies and spawning
- **Light slow timing.** The lamp runs before the enemies in the tree. Each enemy uses `speed_mult` and only then resets it to 1.0, so the lamp's per-frame `in_light()` call always lands. Resetting at the start of the frame, as written in the spec, would erase the slow every frame.
- **Knockback** is stored as its own vector, added to velocity after the state sets it, and decays at 8 m/s². The states overwrite velocity each frame, so a one-off `velocity +=` would vanish immediately.
- **Retreat ignores collisions** (mask 0) so creatures inside the fence ring can walk back out at dawn. Past the shoreline they sink as they go and are freed beyond 20 m.
- **Spawn stagger without `await`.** The 0.3 s gaps between individuals are counted down in the spawner's `_process`. An `await` on a timer would resume on a freed spawner if New Run reloads the scene mid-group, which prints an error.
- **Spawn points** sit at 30°, 90°, 150° and so on around the 17 m ring, so none spawns exactly in front of the camera.
- **Integer divisions** in the night table use `floori(x / 2.0)` to avoid integer-division warnings.

### Presentation
- **Focused beam burns the Bloated (design change, owner's call).** The original spec said the focused beam does nothing extra to a Bloated. After playtesting, the owner chose: the wide beam slows (×0.6), the focused beam burns for 10 hp per second and does not slow. A full focus kills a Bloated in 6 s, and the kill still ends in a burst where it stands. A burning Bloated glows orange. Phase A should move `BEAM_DPS` into `Balance`, and the lighthouse upgrade's focused-damage multiplier (×1 / 1.5 / 2) should apply to it.
- **The beam hits what it visibly lights (owner's call).** The spec's sweep was a flat 2D test, so the focused beam burned creatures right beside the lighthouse where no light could be seen. The lamp now tests its real 3D cone against three points on each creature (feet, waist and head at 0.3, 1.0 and 1.8 m), and the lamp tilts 30° down instead of 22°. The wide beam reaches creatures from 3.2 m to 18.8 m out; the focused beam from 8.2 m to 16.6 m. Intended play: burn them in the shallows and along the fence line, finish them with the boathook near the lighthouse. A Bloated walking in through the focused band takes about 48 damage before it reaches a fence. Creatures can override `light_probe_points()`; Phase B's Eel should return just its head, which covers plan item B4.
- **Lit Bloated reaction.** Playtest feedback: "the light doesn't seem to do anything to the enemy". The 40% slow worked but had no visible cue. A Bloated in the wide beam now eases to a pale yellow and squats (scale 1.12 × 0.84 × 1.12) while lit, fading back over about a sixth of a second. No balance numbers changed.
- Bio scavenge boxes use an unshaded material so they read as glowing at night.
- The Bloated flashes pale for 0.1 s when hit. During Bloat it also gains emission as it brightens.
- The keeper has a dark knit-cap disc on top of the head, a nod to the concept art.

### Verification notes
- `godot --headless --quit` reports no script errors. The headless dummy renderer prints `Parameter "m" is null` from `mesh_get_surface_count` once per primitive mesh that has a `material_override`. Every `Geo` helper creates one. A five-line script with one `BoxMesh` and a material override reproduces it, so it is an engine quirk of the dummy renderer and does not appear with a real renderer. `Geo` is spec-verbatim, so it was left alone.
- With nobody defending, night 1 ends with the lighthouse at 0 hp: seven Bloated bursts at 40 each exceed its 200 hp. That matches the intent that the keeper must fight, but it is worth watching in playtests.

## Visual pass: Valheim-style look (owner's request)

- **Primitives rule relaxed early.** Plan 2 says all geometry stays primitives until Phase F. The owner asked for the game to "look decent" now, with a Valheim look, so this pass adds generated meshes (terrain, rocks, grass tufts) and three shaders, and loads Callum's model and the boathook from `art/`. Each model falls back to the old primitives if its file is missing or not imported. Phase F's loader should absorb `Player.load_art()`.
- **Terrain.** `Terrain.height_at(x, z)` is the single source for the island's shape: a gently bumped plateau, a flat 2.8 m gravel yard around the lighthouse, and a shingle beach that runs from 11.6 m out down under the sea. Ground collision is a trimesh of the same mesh.
- **Creatures follow the terrain height instead of colliding with the ground.** Their collision mask drops the ground layer (now 2 | 4). Without that, a creature walking up the beach slope would snag on the trimesh. They rise out of the water, walk up the beach and sink as they retreat.
- **The keeper's walking limit moved from 13.5 m to 12.9 m**, so the keeper stays above the waterline at 13.2 m.
- **Lighting.** Every phase now sets ambient colour, sun colour and volumetric fog as well as the old values. Night ambient and moonlight were raised (0.34 and 0.5) so the island stays readable away from the beam.
- **The lamp beam** combines spot-light scattering in the volumetric fog (energy 0.45) with a soft additive cone mesh (intensity 0.09) and an omni glow at the lantern. Stronger settings washed half the island out in haze.
- **The lighthouse** is now a striped Scottish light: stone plinth, door, tapered tower with two red bands, gallery and railing, glazed lantern room that glows with the lamp, red dome. Collision is unchanged.
- **The keeper model** is `art/characters/callum_keeper.glb`, rotated from Z-up, scaled to about 1.75 m, and given a vertex-colour material. The boathook GLB replaces the primitive hook.
- **Vertex colours are sRGB.** Both the GLB keepers and the colours written in code are sRGB values, so `Look.vertex_mat()` sets `vertex_color_is_srgb` and the grass shader converts with a 2.2 power. Without it Callum's navy coat rendered pale blue and the whole island looked bleached.
- **The Bloated has wet skin** (roughness 0.32) and a darker drowned grey-green, so it reads against the grass and catches the beam.

## Raised rocky island, cottage, shed and garden (owner's request)

- **The island is a rock now, not a disc.** The plateau sits 1.8 m above the old ground level, with the lighthouse on a 0.5 m gravel knoll. Rocky, mossy slopes fall from a wandering cliff line about 9.8 m out to a shelf under the sea. Slope colour comes from each facet's steepness, so steep faces read as rock. Crags of loose rock are scattered round the cliffs.
- **The slopes stay climbable**, peaking around 40°. The keeper's `floor_max_angle` is 60° so the keeper can scramble down to the scavenge points, which moved out to 12.3 m near the waterline. Creatures follow the height function, so they climb out of the sea on any side.
- **Camera.** The lighthouse top is now 12.5 m up, so the camera moved to (0, 26, 19), aimed at (0, 2, 4), keeping FOV 47. A search over positions found this the closest view that still holds the whole shoreline and the lantern on screen.
- **Beam reach barely changes.** The lamp sits on the knoll 0.5 m above the plateau, so the focused band starts at about 8.7 m from the lighthouse on the plateau, still inside the fence line.
- **Homestead positions differ from plan 2's.** Plan 2 puts the cottage at (−6, 0, 5) and the garden at (5, 0, −5), but at those spots their footprints cross the fence ring. They sit on flattened pads inside the ring instead: the cottage at (−4.8, 2.9), the garden at (5.0, −2.9), and a store shed at (−5.4, −2.8). Each faces the lighthouse, and gravel paths join them. The pads live in `Terrain.PADS`, so the ground, grass and buildings agree.
- **The cottage** (`scenes/structures/cottage.gd`) is a whitewashed stone croft with a slate roof, a chimney and windows that light up from dusk to dawn. It has 150 hp and repairs for 1 driftwood. Its menu is still Phase C.
- **The garden** (`scenes/structures/garden.gd`) is a drystone wall round three tilled plots, with a water butt at the gate. It has 100 hp and repairs for 1 driftwood and 1 seaweed. It has no collision, so keepers and creatures walk over it. Planting is still Phase C, and `plots` is exposed for it.
- **Creatures only attack fences.** A creature blocked by any other static body (cottage, shed) side-steps along the wall for 0.8 s and then heads for its target again. This keeps the plan's rule that the cottage cannot be targeted, and gives Phase B's Crab its "sidestep 90° for 0.8 s" behaviour for free.

## Co-op, animation, sound, menus, effects (owner's requests)

- **Three-player local co-op was pulled forward from Phase D.** `autoload/players.gd` assigns devices: P1 keyboard and mouse with the original action names; P2 the first gamepad, or the arrow-key side of the keyboard (Ctrl, Shift, /, ., ,) if none is free; P3 the next gamepad. P2 and P3 get their own `p1_*` and `p2_*` actions. Phase A's `Players` autoload should extend this one; its 4-player join-by-button-press is not built yet.
- **Downed and revive, simplified from Phase D.** A keeper at 0 hp goes down (tilted, no collision) when others are still up. A teammate holding Use within 1.5 m revives them over 3 s at 40% hp; dawn revives everyone at 50%. Solo keeps the old rule (falling ends the run), so Phase D's solo self-revive and bleed-out are still to do.
- **Co-op scaling** multiplies each spawn group by 1 + 0.5 per extra keeper, rounded up. **One lamp operator** at a time.
- **Keeper models per player:** Callum, Hamish, Mairi (Ewan for a fourth later). Each gets a coloured ring and a name tag only in co-op.
- **Animation is procedural.** The GLBs have no rig, so `Player._rig()` re-parents each limb's parts under a pivot at the hip or shoulder and swings them. The walk cycle follows ground speed, the right arm chops with the boathook, and the body bobs and breathes. Real rigged models with the Phase F clip names can replace this later.
- **Facing:** keepers face their walking direction, turning to their aim for 0.45 s when they swing, and while they work the lamp. The mouse still aims the beam and the swing.
- **Paraffin lanterns:** each keeper carries a lantern in the left hand (it swings with the arm) with a warm 6.5 m light, lit from dusk to dawn.
- **Sound is synthesised** in `autoload/audio.gd` and cached as raw PCM in `user://audio_cache_v2`. A real file at `res://audio/<key>.ogg` replaces any sound. Cold synthesis takes under a second. Buses `Music` and `SFX` are created if missing.
- **Title and pause menus were pulled forward from Phase E.** The title sits over the island at dusk with an orbiting camera and the lamp sweeping for show (`Lamp.showcase`: no fuel use, no effect on creatures). Headless runs and New Run from the game-over screen (`Run.quick_start`) skip the title, so tests start straight into a run.
- **Particle effects** live in `scenes/fx/fx.gd`: chunky low-poly droplets, puffs and splinters with GPU particles, freed when done.
- **Fences** are now sharpened driftwood palisades with lashed rails and cross-braces. Damage shows in stages: the braces snap below 66%, the top rail goes below 40%, and the stakes lean further as hp falls. A destroyed section leaves stumps.
- **Creatures only take hit spray from boathook hits**, not from the beam's burn ticks, which have their own steam.
- **Set dressing:** a procedural sky that follows the phase, screen-space reflections on the sea, a rippled water surface, flower clumps, a jetty and rowboat at the landing, lobster pots, crates, barrels, a washing line, and gulls by day.
- **Tests wait for the scene** to exist instead of a fixed five physics steps. After a slow first frame, Godot can run several physics steps before the scene swap. `tests/slice_coop.gd` covers co-op.

## Fog, dread and foghorn warnings (owner's requests)

- **`scenes/world/atmosphere.gd` owns the mood.** Twelve ellipsoid fog banks circle the island over the sea and drift slowly round it. A low mist volume and drifting mist puffs cover the rock at night. All of it rolls in over 15 s at dusk and thins over 8 s at dawn. The fog has a faint grey-blue emission, so it reads as pale walls of mist by moonlight instead of only darkening the scene.
- **The grade drains at night:** saturation falls to 0.68 and contrast rises to 1.16. A vignette with faint film grain (CanvasLayer 5, under the HUD) closes in from 0.18 by day to 0.6 at night.
- **Night sounds:** a bell buoy out at sea (with a red light) tolls every 7 to 14 s, and creaks, whispers and distant moans come from random directions out in the dark every 9 to 20 s. Distant lightning flashes every 25 to 50 s, with thunder 1 to 2.5 s later. The flash is a separate directional light, so it never fights the phase lighting tween.
- **Bioluminescence:** at night the sea shows small, sparse, slowly pulsing cyan specks. The first version was too large and bright and read as confetti.
- **The foghorn is the alarm system.** Two long blasts at dusk, and one short blast for each spawn group, with a centred warning naming the compass direction (north is up-screen). Three short blasts every 7 s while the lamp is guttering, and a short-long blast once a night when the lighthouse drops below 30%. `Spawner.wave_incoming(point, count)` drives the wave warnings.
- **The title screen opens in the night fog,** with the dusk lighting.

## Typography (owner's request)

- **Two typefaces instead of Godot's default sans.** IM FELL English (SC for titles, Roman for the tagline) for the title, menus, warnings, game-over heading and name tags: an old-print serif that suits a haunted lighthouse. Special Elite, a typewriter face, is the project-wide default (`gui/theme/custom_font`), so the HUD reads like the keeper's logbook. Licences and credits are in `fonts/`.
- **IM Fell's old-style "1" looks like a capital I**, so numbers stay in the typewriter face (the night counter) or are spelled out (the keeper count on the title).

## Studio splash and credits (owner's request)

- **3BL_Indie splash on every game.** `studio/splash.gd` is the first autoload in Sea They Are Angry, Neon Mega Tank and Connor Bell's Wonderland. It covers the screen from the first frame, so the island being built underneath is hidden, then fades the logo in and out over about three seconds. Any key, click, tap or button skips it. Its timeline waits for the game to settle and steps at most 0.1 s per frame, so a long first frame can't skip it. Headless runs (the tests) and `--no-splash` leave it out. The capture tools free it.
- **Credits screen.** `studio/credits.gd` opens from the title menu's Credits button. It names the studio and the team (James, Aaron, Connor, Bonnie), the font licences, and Godot. Each game passes its own title, extra lines and font. Both files are identical in every game; change them everywhere together.

## The crag, the ledge and the beaches (owner's request: "look at Bad North")

- **The owner's notes:** the lighthouse should sit higher on a rock, the island should be a bit bigger, and creatures got past the light too quickly. They should be slow and have to come up a path.
- **Layout (`scenes/util/terrain.gd`):** a meadow about 15 m in radius, ringed by sheer cliffs about 66° steep. Three shingle beaches (east, north, west) are the only ways ashore. In the middle is a crag 4.6 m above the meadow with the lighthouse on top. The only way up for creatures is a ledge path, 2.6 m wide, that winds 300° round the crag from its foot in the north. The homestead sits on the south meadow, toward the camera, where creatures don't walk.
- **Creatures follow a waypoint graph (`scenes/util/nav.gd`):** up their beach, round the worn track at the crag's foot, then up the ledge. They still don't collide with the ground, so the graph is what keeps them off the cliffs. From the north beach the way up is 56 m, about a minute's walk. At dawn they walk back down the way they came and out by the nearest beach.
- **The Bloated is slower:** 1.15 m/s, down from 1.6.
- **Keepers stay on walkable ground.** `Terrain.walkable` refuses moves into the sea or onto ground steeper than about 48°. A keeper slides along a cliff edge rather than walking off it. The boathook and Use only reach things within 1.5 m of the keeper's own height, so nothing is struck or repaired through the crag's walls.
- **The lamp reaches the beaches.** The light sits 4.6 m higher, so the beam is tipped down 38° (was 30°). Ranges are now 26 m wide and 29 m focused (were 20 and 18). The focused beam lands on the beaches and the water just off them. The wide beam covers the meadow and the ledge. Creatures near the top are below the beam, so close in it's the boathook.
- **Fences close the chokepoints:** one across the head of each beach gully, and two across the ledge (at its foot and halfway up). That makes five fences, down from eight. Each leaves a 0.9 m gap on one side: a keeper fits through it, a Bloated doesn't.
- **Shove them off the ledge.** A boathook blow aimed outward on the ledge throws a creature over the edge. It falls, takes 14 damage per metre fallen past the first 1.2 m, and has to walk all the way round again. The higher up the ledge, the harder it lands.
- **Keepers' ladders (`scenes/structures/ladder.gd`)** go down the east-south-east face, top to ledge and ledge to meadow, so the lamp keeper can get down to fight fast. They aren't in the creatures' graph, so creatures never use them. They're placed clear of the lighthouse door, so Refuel and Operate win there.
- **Landings are telegraphed.** The water churns at a landing for 4 s before anything surfaces, so the keeper at the lamp has time to swing the beam round. From night 2, groups of three or more split between two beaches ("north and east"), so one beam can't cover everything.
- **Balance, from `tools/playtest.gd` runs:**
  - With the longer approach, the focused beam is on far more, so the old fuel rates emptied the lamp on night 1. Fuel burn is now 0.35/s wide and 1.0/s focused (was 0.5 and 1.5), and a bio refuel gives 40 (was 25).
  - Waves come earlier in the night so the last one still reaches the fences.
  - One driftwood now mends 50 hp of fence, because at 25 every fence was down from night 3 and never came back.
  - A bot that never leaves the lamp now holds about seven nights.
- **Feedback:**
  - The HUD says when the focused beam is on ("burns oil fast") and when the lamp is sweeping unmanned.
  - At dawn a keeper's log reports what came ashore, how each one was stopped (burned, over the edge, boathook), what it cost, and one tip for the next night.
- **Camera and mood:** the camera sits further back (0, 41, 27) to frame the bigger island. Fog densities are scaled down to match the longer view, and night ambient and moonlight are raised a little so the island still reads in the dark.
- **Mouse aim from the crag top hits what's under the cursor.** Aiming used a flat plane at the keeper's height. From 6.4 m up, a cursor over a beach turned the beam about 18° off, which is more than the focused beam's 10° half-width. While a keeper works the lamp, the cursor ray is now traced down to the ground or the sea, and the lamp turns from its own centre toward that point. Gamepads still aim by stick direction.
- **The big centred warnings were drawn off-screen.** `set_anchors_preset` only moves anchors, so "They are coming." and the foghorn landing warnings sat above the top edge. They now use `set_anchors_and_offsets_preset`.
- **First day briefing:** a new run opens with four lines on what to do: gather on the beaches, the ladders, mending and the lamp, burning, and the ledge shove.

## The other creatures, the lamp-room door, homestead raids and the hammer (owner's requests)

- **Phase B's three creatures are in**, adapted to the crag island rather than built to plan 2 word for word:
  - **Squid** (`scenes/enemies/squid.gd`): 35 hp. Dashes for 1 s at 4.5 m/s, then pauses for 0.6 s. It ignores the paths and crawls straight over everything (beaches, cliffs, the crag's walls) toward the nearest keeper outside the lighthouse, leaning into slopes as it climbs. It goes up and over fences and buildings, and with no keeper outside it goes for the lighthouse door. Its lunge has a 0.35 s tell (the dots flash), deals 10, then it backs off 3 m. Every 8 s it leaves an ink cloud (radius 4, 5 s) that hides any creature inside it unless the beam is on that creature. The wide beam slows it ×0.4; the focused beam burns 15/s, about 2.5 s to kill, with a "!" while it squeals. The plan's 0.2 s tell is too short to react to from the game camera, so it is 0.35 s.
  - **Crab** (`scenes/enemies/crab.gd`): 150 hp (+20% per extra keeper), 1.2 m/s, too heavy to shove off the ledge. It walks the paths to the nearest homestead building and slams fences on the way. Each slam has a 1.5 s wind-up (the claw rises and glows) and hits a 2.2 m, 120° arc: 30 to buildings, 25 to keepers with a hard shove. Blows from the front do half damage, with sparks and a clang; during the 1 s recovery they do double. Three hits from one keeper within 5 s make it go for that keeper for 8 s. The beam can't hurt it, but a focused beam in its eyes during the wind-up staggers it (4 s cooldown). Killing it with the boathook drops 2 scrap.
  - **Crab balance:** playtests showed one unopposed crab flattening the whole homestead in a night. So it now tears at the wreckage for 2.5 s between slams on a building, and once it has wrecked one building it drags itself back to the sea. Each crab costs at most one building unless a keeper stops it. Only once the whole homestead is down does it go for the lighthouse.
  - **Eel** (`scenes/enemies/eel.gd`): a scripted encounter.
    - **Announce, 8 s:** dark humps churn off a beach, with a long foghorn blast and "The water is moving."
    - **Surge, 3 s:** it rushes up over the beach, cliff and crag toward the lighthouse. Fences in its line are smashed and keepers in it are knocked flat for 1.5 s.
    - **Coil, 25 s solo or 20 s co-op:** it wraps the tower and crushes it at 5/s. Its head rears out over the ledge, 6.6 m from the tower and 3.6 m above the top, circling slowly. That spot is inside the focused beam's reach. The plan put the head at the tower's foot, where the tipped beam can't reach.
    - **Release:** the focused beam on the head does 12/s against 90 hp (+20% per extra keeper). Driving it off early gives Anger −1 and +3 bio, +2 scrap. Outlasting the coil gives Anger +2.
    - **Damage:** boathook blows on the coils do a quarter.
    - **Body:** one tapering tube rebuilt each frame through its control points, not a chain of spheres, which read as loose balls.
- **Schedule (`spawner.gd`):** plan 2's appendix table, with t compressed by about 0.8 for the long walk up. Rows are [t, kind, count, "opp"], and "opp" lands on a different beach from the night's first group. Night 9+ repeats night 7 with +1 per group every two nights. The Eel comes on nights 6, 9, 12… solo and 5, 8, 11… in co-op, a night earlier at Anger 6+. While it's about, other groups shrink to a quarter. Warnings name the kind ("Something skitters in the shallows", "Something heavy drags itself ashore"). F9 brings the Eel in debug builds.
- **Homestead raids:** from night 2, every second Bloated group of a night makes for the nearest of the cottage, shed and garden ("They're making for the cottage!"). It walks the paths to a stop beside the building (new nodes in `Nav`) and bursts on it.
- **Homestead buildings:** the shed is now a `Shed` structure (120 hp). Damage shows: the cottage's roof sags and slips, the shed's roof skews and its door hangs, the garden's rows are trampled. A cottage or shed below 45% smoulders. Mending any of them gives 50 per driftwood (the garden also takes kelp), like fences. A seaweed pile on the west beach supplies the kelp.
- **Repairs take a hammer.** Using a damaged building swaps the boathook for a claw hammer: three blows over about a second, each with a synthesised hammer knock and splinters. The stock is spent and the repair applied when the hammering is done. With nothing to pay with, there is no hammering, just "Need …". Refuelling at the lighthouse is a pour from an oil can instead. Keepers can't move meanwhile.
- **The lamp-room door.** R near the lighthouse takes the lamp at once, then the keeper walks up to the door and goes in. Inside they are out of sight and nothing can hurt them. R again lets go, and they step out a few paces clear of the door. Pressing R on the way in turns them round. At dawn they come out by themselves.
- **Keepers can be knocked about:** `knock_prone(t)` (the Eel's surge) and `shove(v)` (the Crab's slam).
- **Shared enemy plumbing (`enemy.gd`):**
  - `replan()` and `at_target()`: buildings are measured to their walls.
  - `stagger(t)`, `is_vulnerable()`.
  - `inked` and `lit_this_frame`: the lamp sets the flag before calling `in_light`.
  - Shove only below mass 3.
  - `Enemy.nearest_home()`.
- **Playtest bot, lamp keeper only, perfect aim:** survives eight nights.
  - Each Crab costs about a building a night.
  - The Eel is driven off on its first visit.
  - From night 6, lighthouse damage comes from Bloated that reach the top.
  - Human mouse aim will do worse than the bot on Squids.

## The Smotherer, a fifth creature (owner's request, from the roadmap's idea)

- **Why:** the roadmap's idea was a creature that threatens the lamp keeper: it climbs the lighthouse and must be knocked off by another keeper. Solo, it forces you off the lamp for a while.
- **`scenes/enemies/smotherer.gd`:** a gaunt, pale drowned thing. 50 hp, 1.4 m/s, mass 1.2, so it can be shoved off the ledge.
  - **Getting there:** it comes up a beach and the ledge like the Bloated.
  - **Climbing:** at the tower it climbs hand over hand at 1.3 m/s.
  - **Smothering:** at the top it wraps itself over the lantern. While any Smotherer is there (counted), the beam's energy is ×0.12 and its range ×0.3, so it can't reach anything worth slowing or burning. The lantern glass also cracks at 2 hp/s.
  - **Alarm:** four foghorn blasts and "The light is smothered!"
  - **HUD:** "Lamp: SMOTHERED", and the keeper in the lamp room is told to go out.
- **Beam can't burn it:** it only slows ×0.6 in either beam. A first version could be burned like the Bloated, and the playtest bot burned every one on the beaches, so it never threatened the lamp at all. It is boathook work: on the ledge, where an outward blow knocks it over the edge, or at the tower.
- **Harpooning it down** (replaced shaking the tower, which looked janky): on the tower it can't be struck, but from anywhere on the crag top within 10 m of the tower an attack throws the boathook up at it like a harpoon. The throw is a clip with the hook leaving the hand at 0.32 s, and the hook homes a little because the creature keeps climbing. A hit makes it let go of the stone and drop from where it clung as a ragdoll, and wounds it (15). Fall damage is the usual 14/m past 1.2 m, so from the lantern it dies; from low down it gets up and tries again.
  - **Then the hook has to be fetched:** it bounces off the stone and comes to rest on walkable ground just out from the tower's foot, glinting. With it gone the keeper has nothing to swing, and walking over it takes it back. At dawn it comes back on its own, so it can't be lost for good.
  - **Prompts:** in reach, "[LMB] Throw the boathook up at it!"; while it's out, "Your boathook lies by the tower: walk over it to take it back".
- **Schedule:** one on nights 4, 5 and 6, two on night 7 (and so on from 9), two together on night 8. Warning: "Something pale crawls from the sea".
- **Playtest bot:**
  - Solo: the lamp is smothered for 4–41 s a night from night 4, and each time the keeper has to go out and harpoon it down.
  - Co-op: the keeper holding the ledge kills every Smotherer on the way up, so the lamp is never smothered. That gives the second keeper a clear job.


## Storm weather and glowing eyes (owner's request: "really creepy")

- **One storm value drives everything.** `scenes/world/weather.gd` (`Weather`, created by `Atmosphere`) eases a global shader uniform `storm` (declared in `project.godot` under `[shader_globals]`) toward a level per phase: day 0.12, dusk 0.6, night 1.0, dawn 0.3, over 12 s. The grass, sea and beam shaders read it, so nothing has to be wired per material.
- **Rain:** 5,000 stretched GPU particles over the whole island, thinning out below storm 0.35. The vignette shader gets slanting streaks, and the lamp's beam shows rain falling through it, which is the cheapest way to make the beam feel wet.
- **Wind:** the grass sways harder and faster as the storm rises, with a gust band sweeping across the meadow and a lean downwind. Gust sounds come at random.
- **Sea:** storm rollers, a swell up to 6× higher offshore, darker water and wider foam. The water inside about 16 m stays calmer so the beaches still read. Breakers burst on the three beaches (`FX.breaker`), from every 1.6 s in calm weather to every 0.32 s at full storm, each with a synthesised crash.
- **Lightning:** above storm 0.45, a strike comes every 5–12 s (more often in heavier weather). A jagged bolt with a fork drops into the sea, the sky and the whole island flash white, and thunder follows after a delay. One strike in six hits the lighthouse's rod instead.
- **The watchers:** 70 pale drowned figures standing in the surf 18–30 m out, all facing the light, with pinprick eyes. They are only ever visible for half a second during a flash (40% of flashes), so they read as a glimpse rather than something to fight. They are not creatures and nothing touches them.
- **Glowing eyes:** every creature's eyes use `Look.eye_mat` (unshaded, high energy) plus `Look.glint`, a camera-facing additive halo. The halo matters: the eyes are a few pixels across from the game camera, so the glow alone vanished at distance. Colours: Bloated sickly yellow-green, Squid cyan, Crab red, Eel yellow, Smotherer pale pinpoints in black sockets.
- **Random weather each night (owner's request, after the reel showed nights too dark to read):** at dusk each night rolls one of three kinds of weather (`Weather.tonight()`):
  - **Clear:** calm and moonlit, almost no rain or wind; ambient ×1.2, moon ×1.45, half the fog, a lighter vignette.
  - **Squalls:** storm level 0.6 at night, with rain, gusts and the odd lightning strike.
  - **Storm:** the full gale, eased to 0.9 from 1.0, with ambient ×1.1 and less fog than before.

  The base night is brighter too: ambient energy 0.95 (was 0.72), moon 1.05 (was 0.85), and less fog. Night 1 is always clear. After that a storm comes 20% of the time, plus 4% per point of Anger up to 60%; squalls come 35% of the time; and the rest are clear. The roll is seeded per run (`Run.weather_seed`, saved), so a reloaded night has the same weather. The HUD names tonight's weather, and the dusk warning says what is coming. The title screen is always a storm.
- **Tuning from renders:** the first breakers were white cotton balls, so they are now a burst of spray with a few faint puffs. The whitecaps blew out to white in a lightning flash, so they are toned down at full storm. The watchers were too small to notice, so they are 1.5–2.2× scale and closer in.

## Phase C: garden, cottage, upgrades, traps, oil, flares, campfire (owner's request)

Built to plan 2's Phase C, with these departures:

- **Garden (`garden.gd`, `garden_plot.gd`):** five narrow potato beds inside the existing drystone wall; upgrades show 3, 4 or 5. Planting digs in 1 kelp (seaweed was a real island fertiliser); planted beds show kelp and shoots, and at dawn they are ready, with bushy flowering haulms. Lifting a bed gives 1 food. Any damage to the garden ruins one bed with a crop in it, and wrecking it loses them all. That covers the plan's "a burst near a plot ruins it", and the Crab too. Bed states live in `Run.crops` and are saved. A second kelp heap on the east beach (1) joins the west beach's (2), since kelp now goes on planting, mending the garden and nets.
- **Cottage menu:** a generic `ChoiceMenu` (`scenes/ui/choice_menu.gd`). The keeper who opened it stands still; the night carries on. Mouse, number keys, arrows or d-pad pick; Esc or B leaves. One menu at a time across keepers. Rows:
  - Eat (1 food): full heal and +10 max health, up to the garden level's cap (10/20/30). The bonus is per keeper in `Run.max_hp_bonus` and saved.
  - Load a flare (1 scrap).
  - Mix dirty fuel: **1 oil + 1 driftwood makes 2 cans** (plan: 1 oil + 2 driftwood makes 1). Oil comes only every third night, so one can per drum felt like too little to bother with.
  - The three upgrades, with cost and what the next level gives.
  A damaged cottage asks for the hammer first when the keeper can pay for it.
- **Upgrades (`scenes/systems/upgrades.gd`):** the plan's tables and costs as written. `Upgrades.apply()` runs at the start of a run and after each purchase, keeping health ratios. The lighthouse gains brass hoops and a brass gallery rail at level 2, then a copper dome and iron storm shutters at level 3. Plan 2 said more red bands; brass reads better against the white tower at night. Fences go tarred black with thicker rails at 2, and get iron straps at 3. `Lamp.focus_mult` and `Lamp.dps_mult` carry the focused-damage multiplier into the Bloated's, Squid's and Eel's beam burn.
- **Traps (`scenes/structures/trap_slot.gd`):** one class handles both slot and trap (no separate StaticBody or Area3D). It checks creatures within 1.1 m each physics frame and skips any it has already caught. The slots sit where the creatures actually walk on this island, not on a ring at radius 10.5 as plan 2 had it:
  - three up the middle of the beaches (t 0.6, short enough of the fence that a Bloated bursting there can't reach it);
  - one on the ledge (defences 2);
  - one at the ledge's foot (defences 3).
  Each slot is a cairn with a red rag. The trap kinds:
  - **Spike:** 3 uses, 25 × the trap multiplier; a Bloated bursts where it stands; Squid skitter over.
  - **Net:** 2 uses, a 3 s tangle for the Bloated, Squid and Smotherer; Crabs ignore it.
  - **Chain plate:** 2 uses; flips a Crab for 3 s, then 5 s of double boathook damage; others reel for 1 s.
  A Crab's slam smashes any trap in front of it. Kills count as "in traps" in the dawn log.
- **Dirty fuel:** at the lighthouse, F (or LB) pours a can with the oil-can job: +30 fuel, 30 s burning hot (light ×1.3, beam burn ×1.5), Anger +1. The HUD says "BURNING HOT on dirty fuel".
- **Oil:** a rusted drum on its side with a black slick washes up at dawn after nights 2, 5, 8…, once only, and the dawn log says on which beach. There is no cap of 1 on oil in stock.
- **Flare gun:** RMB (LT on a pad) lobs a flare in an arc to the ground under the cursor, up to 14 m, or 10 m along the aim on a pad. The plan's straight shot along the aim, at 12 m, was hard to place from this camera with the crag in the way. The first creature within 1 m of where it lands takes 40, and a Bloated bursts. It then burns red for 8 s (plan: 4 s), lighting 3.5 m around it like the wide beam: slows, cows, and shows creatures hidden by ink. Two shots per keeper, saved in `Run.flares`.
- **Campfire (`campfire.gd`):** a stone fire pit in front of the cottage, towards the shed. It burns low by day and up at dusk, and smokes. Throw on 1 driftwood for +30 health; the plan said 1 seaweed, but kelp already has three jobs.
- **Scrap:** the scrap heap gives 2 a day, not 1. In a 10-night bot playtest, 1 scrap a day bought only two upgrades in ten nights, because flares, chain plates and every upgrade but the garden all want scrap.
- **Co-op:** a third keeper adds a driftwood point on the south beach.
- **Revive time** follows the garden level (3/2.5/2 s).
- **Tests:** `tests/slice_economy.gd` covers all of the above (37 checks).

## Characters remade in Blender, with ragdolls (owner's request: "Valheim level", "ragdoll and get back up")

- **One script builds every character:** `art/source/characters/build_characters.py`, run headless in Blender 4.2 (see `art/README.md`). Nothing is hand-edited, so a character can be changed and rebuilt in minutes. The four keepers, the Bloated, the Smotherer, the Crab, the Squid and the Eel's head all come from it. The old primitives remain as a fallback in each script if a model is missing.
- **What gets it toward the Valheim look:**
  - Heads sculpted with real structure: brow ridge, deep-set heavy-lidded eyes, cheekbones, a jaw and chin, a fleshy nose.
  - Chunky beards made from a mass plus hanging clumps.
  - Proper clothes: a cable gansey, a boiler suit, a waxed jacket, an oilskin coat and sou'wester, sea boots with soles, belts, buckles and pockets.
  - Painterly baked textures: noise, cloth patterns, curvature shading and ambient occlusion.
  - Stocky proportions: big hands, broad shoulders, shorter legs.

  It is still procedural modelling, not hand sculpting: up close the forms are simpler than Valheim's. The script is where to push further (more head detail, cloth folds, a second texture pass).
- **Animation was first posed in code** (sine cycles through `CharacterRig.pose()`); it is now clips, below. Tools sit in the keeper's right hand and the lantern hangs from the left, on bone attachments.
- **Ragdolls (`CharacterRig.ragdoll()`):** on demand, the rig builds a `PhysicalBoneSimulator3D` with a capsule per bone and cone joints with swing and twist limits.
  - **Collisions:** the bodies sit on their own collision layer (32) and collide only with the ground and buildings.
  - **Speed cap:** speeds are capped at 7 m/s (and spin at 14 rad/s). Without the cap, a body that starts against the crag wall was flung 10 m into the air.
  - **Getting up:** the owner moves to where the ragdoll lies, found with a ray down because the island has several levels, and gets up with a get-up clip (see the next section). With no clip it blends back into the animated pose over 0.55 s. If the ragdoll is lying somewhere it can't stand (the sea), it snaps up on the last safe ground instead of stretching across the gap.
  - **Lifetime:** the physics bodies are freed after getting up, so idle characters cost nothing.
- **When keepers go down** (since the hit reactions, below, only big blows floor them):
  - A hit of 25 or more (a Crab's slam, a Bloated's burst) knocks them flat for about a second.
  - The Eel's surge knocks them flat for its prone time.
  - Downed keepers lie as ragdolls until revived. The revive test now keeps the reviver beside the body, since it can slide.
- **When creatures go down:**
  - A boathook hit staggers a Bloated, Smotherer or Squid; the second within 3 s floors it (the third for a Bloated). See the hit reactions, below. A blow aimed out over the ledge throws it off for real, and the fall damage (the usual 14/m) applies when it lands. Knocked into the sea, it's gone.
  - The Crab is too heavy to knock down, but a chain plate now throws it on its back as a ragdoll, wide open.
  - A harpooned Smotherer falls from the tower as a dead weight and, from the lantern, dies of the fall.
  - The dead lie as ragdolls for five seconds, then sink away. The Bloated still bursts, and the Eel is a scripted giant with no ragdoll.
- **The Eel** keeps its tube body (it has to wrap the tower) but gains a mottled texture, a pale belly, a ragged dorsal fin and a moray head modelled in Blender.
- **Eyes** are placed from points the build script writes alongside each model (`*.json`), so the glows sit in the sockets.
- **Character models go through Git LFS** (path rule for `sea-they-are-angry/art/**/*.glb`). The textures Godot extracts from them are git-ignored.

## Animation clips (owner's request: "make sure the animations are more realistic"; "take any you need from Forged in Formation")

- **What came from Forged in Formation:** the method, not files. Its own Blender scripts (`Art/Characters/build_human_anims.py` and `crouch_solver.py` in the Formnation repo) solve poses rather than ease between them by eye. Every frame is worked out in full and keyed, the legs by two-bone IK on the true hip, knee and ankle joints with an explicit knee pole, so a planted foot stays put. `art/source/characters/animate.py` ports that solver to Sea's rig.
  - Its Unreal Mannequin clips can't be reused: they are Epic's content, licensed for Unreal Engine only, and on a different skeleton.
- **The clips are baked into each character's GLB** by the same build, solved on that character's own skeleton. The squat Bloated and the long-legged Smotherer get steps that fit their legs, because distances are in leg lengths. `<name>.anims.json` beside each GLB gives each clip's length and loop, the locomotion cycles' real period and speed, how high a climb cycle rises, and where the hips lie at the start of each get-up.
- **What each character has:**
  - Keepers: idle, walk, run, sprint, swing, hammer, pour, climb, flare, hit, revive, get up from the back, get up from the front.
  - Bloated: idle, a shambling walk dragging the right leg, swelling to burst, a two-handed strike, hit, both get-ups (slower and heavier).
  - Smotherer: idle, a hunched stalking creep, the tower climb, smothering the lamp, strike, hit, both get-ups.
  - Crab: idle, a tripod walk with each leg tip planted by IK, rummaging in wreckage.
  - Squid: idle, a crawl that drags the body after alternating sets of arms, the lunge.
- **Walking that isn't skating:** walk, run and sprint are one-second cycles in step: left heel strike at 0, right at 0.5. The game blends them by speed and plays them at the rate that matches how fast the character really moves, so a foot on the ground stays put.
  - The cycles carry the detail of a real gait: heel strike and toe-off rolling over the heel and ball of the foot, the hips rising over the standing leg and swaying toward it, the pelvis turning and dropping on the swing side, the shoulders turning against it, and the head held steady.
  - Measured on Callum's walk: the knee is about 15° at heel strike, 4° at mid-stance, 38° at toe-off and 57° in the swing. The run is about 45° at mid-stance and 110° in the swing, with a flight phase.
- **How the game plays them (`CharacterRig`):**
  - **The blend:** one AnimationTree per character, advanced by hand each physics frame: idle into walk/run/sprint by `locomote(speed)`, then a held `activity()` (hammering, pouring, the ladder, kneeling to revive, a creature climbing or swelling), then an upper-body `shot()` that the legs walk under (the swing, the flare, a flinch, a creature's strike), then a full-body `shot()` (the get-ups, the Squid's lunge).
  - **Code on top:** `layer()` adds code turns over the clips: the Crab's claw cocked for a slam, the Bloated and Smotherer hunching from the beam.
  - **Timing:** the hammer clip is one blow in `STRIKE_TIME`, landing when the game plays the sound. A creature's strike is fired so it lands as the fence takes the damage, and the Squid's arms snap shut as its lunge strikes.
- **Getting up for real:** when a ragdoll gets up, `getup_plan()` works out whether it is lying face up or face down (from which way its chest faces), which way to face, and where to stand the owner so that the clip's first frame lies where the body does. The limp body blends into that first frame over 0.3 s and the clip takes it up:
  - off the back: up on the elbows, sit up with the knees drawn in, rock forward over a hand onto the feet, hands to the knees, stand;
  - off the front: a push-up, a knee under, a foot planted, stand.
  Keepers take about 1.4 s, the heavy Bloated nearer 2.3 s.
- **Checked:** every clip was rendered as frame strips in Blender and through the game's own rig in Godot, and in the reel's new "moves" shot (a swing that floors a Bloated, which gets up; a keeper floored and getting up). All seven test suites still pass.
- **Limits:** the clips are authored in code, not motion-captured or keyed by an animator. There are no hand or finger poses and no facial animation. Turning on the spot doesn't step, it slides. Climbing a ladder still moves the keeper in straight lines, with the clip on top.

## Hit reactions before ragdolls (owner's request: "people ragdoll too easy, need to show they are being hit, react and then ragdoll")

- **Keepers take a blow by its size:**
  - Under 12 damage: a flinch, an upper-body clip they keep walking under.
  - 12 to 24 (a Squid's lunge): a stagger. The body snaps away from the blow, a foot steps to catch the weight, the arms fly out, and they slide half a metre with no control for 0.45 s. The clip's planted foot is keyed against exactly that slide, so it doesn't skate. Hit from behind, they stumble forward instead.
  - 25 and up (a Crab's slam, a Bloated's burst, the Eel's surge): the stagger plays for 0.16 s and then the body goes limp, carrying the blow's momentum.
- **Creatures have poise:**
  - A boathook hit staggers a light creature back (Bloated, Smotherer, Squid). It turns to the blow, reels back in its stagger clip, and stops what it was doing for 0.55 s.
  - The blow that wears its poise down floors it: the second within 3 s, the third for a Bloated. That blow shows for 0.14 s before the ragdoll.
  - A blow aimed out over the ledge still throws it straight off.
  - The Crab only flinches in its shell: no turn, no slide.
  - Death blows react before going limp too.
- **Livelier between the clips:** `CharacterRig` adds a little on its own.
  - Bodies lean forward when they speed up, back when they pull up, and into turns.
  - Heads turn to look: a keeper at the nearest creature within 7 m (or where they aim); a creature at the nearest keeper within 8 m.
- **Runs that fit the game's speeds:** the keepers' run and sprint were re-solved to their real speeds, 4.5 and 6.5 m/s: longer strides, shorter ground contact, and a proper flight phase. Before, the game played the sprint sped up for an ordinary run.

## Textured ground and buildings (owner's request: "smooth the polys on the ground, add textures to the ground, walls and buildings, a slate roof, normal or bump maps")

- **The ground is smooth now:** one shared vertex per grid point on a finer grid (0.45 m). Normals come from the height function itself, so the meadow rolls instead of showing facets. The cliffs keep their shape but no longer read as flat-shaded polygons.
- **Ground textures:** grass, dirt, shingle and rock, each with a normal map, all generated and tileable (`art/source/textures/build_textures.py`).
  - **Blending:** the terrain shader blends them by weights the mesh carries per vertex. Rock goes where it's steep or past the cliff line, shingle on the beaches and the lighthouse yard, dirt on the tracks, the ledge path, the building pads and bare patches.
  - **Colour:** it still comes from the island's painted vertex colours. Each texture is divided by its mean colour, so it adds detail without changing the palette.
  - **Rock:** projected from all three sides, so the cliff faces aren't stretched.
  - **By the sea:** the ground is darker and glossier, as if wet.
- **The cottage:**
  - **Slate roof:** courses of slates along the eaves, lips facing down each slope, a little moss, and a slate ridge.
  - **Walls:** whitewashed roughcast ("harl"). Its tint still darkens as the cottage is damaged.
  - **Stonework and door:** a rubble footing and chimney, and a boarded door.
- **Everything else:**
  - The lighthouse is painted render over a rubble plinth.
  - The shed is rubble-built with a slate roof.
  - Timber is boards: fences, the jetty and its piles, the boat, crates, barrels and doors.
  - Loose rocks and sea stacks get rock detail over their painted colours.
- **How it works:** these materials project the texture from three sides in each object's own space (StandardMaterial3D triplanar), so the boxes and cylinders the buildings are made of need no UVs, and a tilted roof slab still has its slates running along the eaves. The normal maps give the relief: slates' lips, rubble faces, pebbles, the bedding in the cliffs.

## Slower out of the sea; the Eel's coils hug the tower (owner's requests)

- **Wading ashore:** creatures coming up a beach, below the meadow, move at half speed: slowed by the surf and the shingle, which gives the beam time to find them and burn them. It applies while they approach, not while they retreat. Rising out of the water takes 1.6 s instead of 0.8. The Eel isn't affected.
- **The Eel's coils:** they used a fixed 2.1 m radius round a tower that tapers from 1.6 m to 1.15 m on a 2.15 m plinth, so the thick lower coils sank into the stone and the thin upper ones stood off it. Each coil now follows the tower's radius at its height plus the body's thickness there (pressed in a little), and the lowest starts above the plinth.

## The cottage's fire, chimney smoke in the wind, and the Eel's coils seen through (owner's requests)

- **A fire in the cottage after dark:** from dusk the four-pane windows (glazing bars and stone sills now) glow with firelight that flickers like an open fire and an oil lamp: the glow's brightness wavers on a few beating rhythms with a little randomness, and its colour shifts between lamp-yellow and ember-orange. The light thrown out in front of the cottage flickers with it.
- **Smoke that follows the wind:** `Weather.wind_now` is the wind over the island (a breeze, up to a gale in a storm, plus gusts), the same wind the rain slants in. The chimney smoke takes its push from it every frame. On a still night it climbs a few metres in a soft, drifting plume. As the wind rises it rises less and leans further, and in a storm it's torn off flat and carried away downwind. It's thin by day and thicker once the fire's built up at night.
- **Soft smoke:** smoke is drawn with soft, ragged, camera-facing puffs now (`FX.smoke`), not shaded spheres, so it reads as a plume, not a string of beads. A badly damaged building's smoke uses them too.
- **The Eel's coils were see-through:** the body tube's triangles were wound the wrong way for Godot (counter-clockwise from outside), so the outside was culled and only the inside of the far half drew: the lighthouse showed through each coil. Rewound, with both faces of the back fin drawn.

## Burning in the beam (owner's request: "really satisfying sizzling and popping and a reaction ... they should stop moving and react ... then a nice hiss and pop")

- **They stop and writhe:** while the focused beam burns a Bloated or a Squid it can't take a step (the beam holds it still; the wide beam still only slows). It plays a burn clip: the Bloated throws its arms up over its face, wrenches its head away from the light, buckles at the knees and shudders and twists; the Squid rears up off the ground with every arm thrashing and curling. When the beam moves off, it carries on.
- **It sounds like frying:** each frame the beam burns it (`Enemy.burn_tick`):
  - a sizzle: a bright frying hiss dense with tiny spits, overlapped into one long sound;
  - a fat crackle every 0.07–0.3 s, many spitting a few glowing embers;
  - its cry: the Bloated's groan, the Squid's shriek, the Eel's hiss.
  Steam boils off it in soft puffs.
- **A hiss and a pop to finish:** burnt to death, a Bloated vents a long rising hiss of steam as it swells, then bursts with a wet pop (a crack, a bubble falling in pitch, a thump and a splatter) in a billow of steam and embers. A Squid hisses and pops the same way. All of it is synthesised in `Audio` (`sizzle`, `crackle`, `burn_hiss`, `pop`).

## Animation polish: turning on the spot, easier blends, a swinging lantern, hands that grip, wind-ups (owner's request: "animation could be better")

- **Turning on the spot:** a standing keeper, Bloated or Smotherer that turns now steps round instead of spinning on planted feet. Each has a pair of turning clips (`turn_l`, `turn_r`). In them the feet step round under the body, the inside foot first, the hips leading and the head looking into the turn. `CharacterRig` measures how fast the body turns, blends the clip in above about 30°/s, and plays it at the rate that keeps a planted foot still on the ground. The Crab and the Squid shuffle round on their walk. Creatures used to snap to a new heading in one frame; now they come round at a rate set for each: the Crab slowest, the Squid quickest. A blow that spins one round, and getting up, still turn it at once.
- **Easier in and out:** every blend between clips follows an ease-in-out curve instead of a straight line:
  - standing to walking, and into and out of activities (hammering, climbing, burning);
  - crossfades between activities;
  - one-off actions coming in over the body and fading back out.
  Fades are a little longer. Full-body actions (a stagger, a lunge) now ease in from what the body was doing; a get-up still starts at once from where the ragdoll lies.
- **The lantern on its bail:** it hangs from the keeper's left fist on a pendulum (`Pendulum`). It always hangs plumb. It swings back when the keeper sets off, forward when they stop dead, and out on a turn, and the swings die away. Its light swings with it.
- **Hands:** the humanoid skeletons have finger and thumb bones now, so hands close round what they hold. In each clip:
  - a keeper grips the boathook and the lantern's bail; the hand opens as the hook is thrown;
  - a keeper's hands are flat to push up off the ground, half open steadying the work while hammering, and tight on a ladder's rails;
  - the drowned's hands hang half-curled; they clench to club a fence and spread as a Bloated swells;
  - a Smotherer's are hooked like claws, digging into the stone and spreading wide as they reach up the tower.
- **Wind-ups:**
  - **Clubbing strike (Bloated and Smotherer):** each strike now has a readable wind-up. The arms go up, the body rears back and sinks, holds there trembling, then crashes down. The game deals the blow when the clip's arms land (the `hit` time written by `animate.py`), not half way through.
  - **Crab:** rears up at the front, settles back on braced legs and shakes harder through its 1.5 s wind-up, then slams the front of its shell down with the claw and heaves itself level.
  - **Squid:** coils before it lunges. The mantle sinks back and the front arms curl back like springs and tremble, then it throws itself forward and snaps them shut. Its tell is 0.65 s instead of 0.35, so there's time to see it coming and step back.

## The holm, the rope bridge, the split screen and the helpers (owner's request: "more than just enemy attacks ... maintaining your base and survivalism")

The owner asked for more depth: jobs on the island, research, crops and more interesting defences, and a second island beside the lighthouse with an old WW2 internment camp on it. The camp is fully fenced, with a guard tower at each corner and lights and spots that can be angled to burn the enemy. In the middle are living quarters, vegetable fields and a greenhouse. They decided:
- Keepers cross on a rope bridge like Carrick-a-Rede's, and it moves when you walk on it.
- There are always three keepers, with helpers run by the computer if fewer people play.
- Losing the lighthouse ends the run; losing the camp makes the game much harder.
- The screen splits when players go apart, Baldur's Gate style.

This is step 1 of five: the place, the crossing, the camera and the helpers. Next come the camp's searchlights and power, food, warmth and fuel, research and new defences, and creatures that go for the camp.

- **The holm:** a second island 18 m east of the main one (`Terrain.HOLM_*`). It is low (1.4 m) and flat, a rounded box about 30 by 25 m, with ragged low cliffs and two shingle beaches (east and north) for landings later.
  - **Terrain:** one height function still drives everything. `height_at` is the higher of the main island and the holm, both falling to the same sea floor.
  - **Ground mesh:** the holm's mesh is a second grid beside the first. Its border vertices aren't jittered, so the two meet exactly.
  - **Sea:** the shader's shallows and shore foam follow the holm's shoreline as well as the main island's ring.
- **The camp (grey box, `scenes/world/camp.gd`):** a 22 by 17 m compound on the flattened middle of the holm, as an abandoned 1940s camp would stand in the late 1980s:
  - barbed wire on posts with cranked tops, and a gate on the west side facing the bridge;
  - a timber guard tower at each corner, with a braced platform, a hipped tin roof, a ladder and a searchlight on a yoke (dark for now);
  - two corrugated-iron Nissen huts with brick ends: the quarters, and the mess, where research will be done;
  - a brick generator house, three vegetable beds and a glasshouse.

  Keepers can't pass the wire, the huts or the towers' legs.
- **The rope bridge (`scenes/structures/rope_bridge.gd`):** 18 m from clifftop to clifftop, sagging 0.6 m in the middle. Its parts:
  - slats on two deck ropes;
  - a handrope each side, on cords;
  - posts at each end.

  It moves:
  - every footfall kicks its bounce (two up-and-down modes) and, unevenly, its sway, so a keeper crossing sets it swinging;
  - a keeper's weight sinks it where they stand;
  - the wind across the gully leans on it;
  - the deck tips as it swings.

  Its collision is one surface, rebuilt every physics step from where the deck is: the walking surface from a ramp on one clifftop to a ramp on the other, and the rope sides as walls. One surface has no seams for a keeper's flat-bottomed cylinder to catch on (it caught on a row of separate boxes). Keepers on it are carried sideways as it swings. The bridge's ends sit just back from where each clifftop actually falls away, found by walking out along the line between the islands.
- **The camera (`scenes/world/camera_director.gd`):** each island has its own framing, the main island's exactly as before (tested).
  - **Following:** a keeper is framed by the island they're on; crossing the bridge, the view pans from one framing to the other.
  - **Splitting:** when the people playing have views more than 9 m apart, the screen splits. It is a Voronoi split, so up to three ways. The line is square to the way from one group to the other, and each side shows its own island, pulled back a little. As they separate the views slide apart from one shared view, so the split opens without a jump. Together again (under 4 m), they close back into one.
  - **Rendering:** the first view is the main camera, so P1's mouse aims through it as before. The others render into SubViewports sharing the world, laid over it by `shaders/split_screen.gdshader` with a thin dark seam. While the screen is whole nothing extra is drawn. Split, the extra views cost a full scene render each.
  - **Helpers:** helper keepers don't get a view.
- **Helper keepers (`scenes/player/keeper_ai.gd`):** with fewer than three people, the rest are run by the computer, so there are always three keepers. P1, P2 and P3 are people; helpers come after them.
  - **Labels:** helpers are named without a player number, on their tags and in the HUD.
  - **Lighthouse helper:**
    - By day it mends whatever on the main island is broken and can be paid for, refuels the lamp when it's below 70% and gathers from the beaches.
    - At dusk it climbs up and works the lamp if nobody else is on it, aiming like a person would: a new target about once a second, a few degrees off, focusing only once on target.
    - If someone else has the lamp it holds the ledge. It comes out of the lamp room when something is on the tower.
  - **Camp warden:** the last helper starts in the camp. By day it does the rounds of the beds, the greenhouse, the huts and the generator. At night it walks the wire from tower to tower; it gets real work in steps 2 and 3.
  - **Both:**
    - fight anything that comes within 7 m on their own level, backing out of a swelling Bloated's blast;
    - revive a downed keeper (holding Use beside them);
    - fetch their thrown boathook.
  - **Steering:** they move the keeper through the same movement code as a person (`Player.ai_move`, `ai_held`), not by teleporting. They walk `KeeperNav`: the creatures' graph plus the yard round the tower, its door, the two ladders (climbed as a player climbs them), the bridge and the camp.
  - **Getting stuck:** a keeper that stops getting closer to its next waypoint sidesteps, and as a last resort hops onto the waypoint.
  - **Difficulty:** creatures scale with the number of people (`Players.humans()`), not keepers, so solo plays as before, with help. With helpers about, a person who goes down solo no longer ends the run: a helper comes to revive them. Losing every keeper still ends it.
  - **Tests:** the older tests script every keeper themselves, so they turn helpers off.

## The camp's power: the generator, diesel, the searchlights, climbing the towers (step 2)

- **The generator (`scenes/structures/generator.gd`):** a Structure in the brick house, so creatures can damage it later and keepers mend it with scrap and driftwood.
  - **Running:** from dusk to dawn while it has diesel, with its own chugging engine sound (synthesised: a slow single cylinder firing about seven times a second) and exhaust smoke. It burns 0.03 fuel a second idling, plus whatever it powers:
    - each searchlight 0.1 a second wide, 0.2 focused;
    - the huts' lights 0.015 each.

    All four lights sweeping and the huts lit burn about 0.46 a second, so a full tank (100) lasts about 220 s, roughly one night.
  - **Low and dry:** below 15% the lights it powers flicker and dim and a warning comes up. Run dry, the whole camp goes dark.
  - **Saving:** its fuel is saved with the run (`Run.camp_fuel`, 60 to start).
- **Diesel:** a new resource. A jerrycan washes up on each of the holm's two beaches every dawn (with a little driftwood and scrap). One can fills the generator by 35, worked with the oil can like refuelling the lamp. Two cans a day keep about two lights burning all night, not four. Which lights to keep running, and whether to fetch the diesel or do something else, is the camp's daily trade-off.
- **The searchlights (`scenes/systems/searchlight.gd`):** an arc lamp in a drum on each tower's platform.
  - **Unmanned:** it sweeps 120° of the ground outside its corner of the wire, 13 m out, in a wide beam.
  - **Manned:** a keeper who takes it aims it where they like (the mouse's point on the ground, or along the stick) and switches it to a 6° focused beam with Q.
  - **Effect:** it uses the lighthouse lamp's 3D cone test and the creatures' own light reactions, so the wide beam slows what it catches and the focused one burns it.
  - **Feedback:** each light strikes with a buzzing clunk as the generator brings it on. Its glass glows and its beam shows in the fog.
- **Climbing a tower:** each tower has a keepers' ladder up its inward side (the crag ladders' code). The platform has a floor and rails, with a hatch where the ladder comes up.
  - **At the top:** the searchlight is the nearer thing to hand, so E takes it. E or R lets go; Q switches the beam.
  - **Climbing down:** step to the hatch and E climbs down.
  - **Knocked:** a keeper who is knocked about lets go of the light.
- **The huts:** their windows light warm yellow and throw light out of each end while the generator runs, flickering with it when it runs low.
- **The HUD:** shows the camp's generator: its fuel, whether it's running and how many lights, and diesel in store.
- **The camp warden:**
  - **By day:** keeps the generator filled. It fetches the diesel from the holm's beaches, walking a new path round the outside of the wire, and works the can at the generator. It also mends the camp, then does its rounds.
  - **From dusk:** it climbs the tower facing whatever is on the holm or the bridge (or the one over the east beach), takes its light and sweeps. When something comes within range it swings the beam onto it and focuses once it's on target. It moves to a better tower if the danger is elsewhere, and comes down at dawn. If the camp is dark with diesel in store, it gets the generator going first.
- **The holm grew** to 33 by 27 m so there's a 5 m margin round the wire: the towers stand turned to the diagonal and their legs reach 1.5 m out along it, and the path round the outside needs to clear them. A check walks every link of the keepers' map on the holm against the ground and the buildings (all clear), and no link may cross the wire.

## Hunger, warmth and the camp's crops (step 3)

- **Hunger and warmth:** every keeper, people's and helpers alike, has both, from 100 (fed, warm) down to 0. Both show beside each keeper's health on the HUD and are saved with the run.
  - **Hunger** drains 0.18 a second (half as fast again sprinting), about two days and nights from full to empty.
  - **Warmth** drains outdoors at night: 0.12 a second on a clear night, 1.6 times that in squalls, 2.2 times in a storm. It comes back by day (0.25 a second), quickly by a fire (3 a second by a lit campfire or stove, 2 by the cottage door), and slowly up in the lamp room.
  - **Below 25** a keeper is hungry (15% slower) or cold (10% slower, and swings take a quarter longer). A warning comes up for a person's keeper.
  - **At 0** they starve or freeze, losing a point of health every 2.5 s. That can down them; the needs never kill outright.
- **Eating:** a cottage meal now feeds as well as healing and building strength. It's on the menu whenever a keeper is hungry, even at full health. The camp's mess hut has a trestle table where a meal from the store feeds a keeper and heals 30, without the cottage's strength gain, so the lighthouse stays worth coming back to.
- **The quarters' stove:** a driftwood lights it for about four minutes, smoke coming out of the hut's stovepipe, and anyone standing by the hut warms through. It is the camp's way in from the cold, as the cottage's fire and the campfire are the main island's.
- **The camp's crops (`scenes/structures/camp_plot.gd`):** four plots, each saved with the run (`Run.camp_crops`). Each sown plot comes up overnight and is ready at dawn.
  - **Outdoor beds (three):** kale and cabbages, 2 food and a seed back. A storm night flattens a planted bed half the time.
  - **The greenhouse's staging:** tomatoes and beans, 3 food and a seed back, safe from the weather. It is worked from its doorway, the side facing the parade ground.
  - **Seed:** a new resource. Three packets are left in the huts at the start; every harvest gives one back.

  With the cottage's potato beds, a tended homestead and camp grow well over what three keepers eat. The pressure is finding the time to tend both islands and stay fed and warm through a long or stormy night, not a shortage.
- **Helpers look after themselves:**
  - When hungry they go and eat, in the mess on the holm or at the cottage on the main island.
  - When cold they go and warm up, the warden at the stove (lighting it if need be), the lighthouse helper at the campfire. They stay until warm through.
  - Up in the lamp room they stay warm, so the light isn't left for the cold. On a tower they're out in the weather.
  - The warden sows and lifts the camp's plots between filling the generator and fetching diesel. The lighthouse helper lifts the cottage's potatoes and digs kelp in, keeping a little back for mending.
- **The balance bot:** `tools/playtest.gd` feeds and warms its keepers by day, as a player would, so it keeps measuring the nights. In "eco" mode it pays for the meals.

## Research, the internees' notes and the new defences (step 4)

- **The internees' notes:** the camp was a 1940s internment camp, and its internees and guards left papers behind. Two tins of them lie about the camp at the start and another turns up each dawn while fewer than two are lying about (eight spots about the camp, `NOTE_SPOTS`).
  - **Reading:** picking one up gives a page of notes for the research desk and reads out the next page of the diary on screen for 12 s (`scenes/systems/lore.gd`). The eight pages tell what the camp saw, from the internees' arrival in September 1940 to their release in May 1945. Each one also hints at a project.
  - **After the diary:** later finds are loose pages of sums.
  - **Saving:** the count read is saved (`Run.notes_found`), so a continued run carries on the diary where it left off.
- **The research desk (`scenes/structures/research_desk.gd`):** a desk in front of the mess hut, papers spread on it. E opens the list of projects (`scenes/systems/research.gd`).
  - **Cost:** each project costs a page of notes and some of the store.
  - **Timing:** one is worked out at a time and is done by dawn. The dawn report says what was finished.
  - **Saving:** what's done and what's under way are saved.
  - **Why the notes gate it:** the desk is a reason to go and look round the camp by day, and research can't all be bought in the first afternoon.
- **The projects:**
  - **Clockwork tracking:** a searchlight nobody is on finds the nearest creature in its sector within 24 m, follows it and narrows to the focused beam, so it burns it. Without it an unmanned light only sweeps in the wide beam. Even so, a keeper on the light still matters: tracking takes the nearest creature, not the most dangerous one.
  - **Silvered reflectors:** the searchlights reach 5 m further and burn 1.6 times harder.
  - **Generator governor:** the generator burns a third less diesel (×0.67).
  - **Cold frames:** the camp's outdoor beds come through storms, and the greenhouse gives 5 instead of 3.
  - **Tinning:** every harvest, at the camp and the cottage, gives a food more.
  - **Barbed wire, tripwire flares and sandbag walls:** each opens a new defence at the cairns (below).
  - **Alarm bell:** in the list now and does nothing yet. Step 5 makes it ring when anything comes ashore on the holm.
- **New defences, set at the cairns like the traps:**
  - **Barbed wire** (a scrap and a driftwood): anything within 1.4 m crawls at 35% speed and loses 5 health a second. The wire wears only while something is in it and is torn away after 40 s of that. Eels are not caught, as with the other traps.
  - **Tripwire flare** (a scrap and a bio): the first creature to trip it gets a flare fired into it from the stake, aimed where it's going. The flare does its usual 40 damage and burns red.
  - **Sandbag wall** (two driftwood and a seaweed): a wall 2.6 m long and 0.9 m high goes up across the path, with 160 health.
    - **Blocking:** creatures that walk into it stop and batter it, as they do a fence (enemies treat the group `barricades` like fences).
    - **Wear:** it slumps a course at a time, and can be patched with driftwood (60 a time).
    - **When it's down:** the cairn is clear for another defence.
    - **Crabs:** a Crab's slam batters a wall like a building, rather than smashing it at a stroke as it does a trap.
- **Where walls can go:** only across a beach path, at the main island's three beach cairns and the holm's two beach posts.
  - **Elsewhere:** the ledge cairns, the gate post and the bridge-end post are on the keepers' own way, and a wall there would shut them out. A cairn knows the way along its path (`path_dir`); one with none takes no wall.
- **The holm's defence posts:** four cairns of their own, open from the start rather than with the defences upgrade:
  - **One up each of its two beaches.**
  - **One on the track outside the gate.**
  - **One where the bridge comes onto the holm.**

  These are where step 5's raids will come.
- **Tests:** `tests/slice_research.gd` (39 checks):
  - **Notes:** the notes and the diary, and the desk and its costs.
  - **Effects:** what each project does.
  - **Defences:** the posts, a creature crawling and bleeding in the wire, a tripwire's flare, and a creature stopping to batter a wall.
  - **Saving.**

  `slice_economy`'s count of the trap slots the defences upgrade opens leaves out the holm's posts.

## Creatures raid the camp (step 5)

- **Two fronts:** from night 2, every third group of Bloated, Squid or Crabs in the night's table lands on one of the holm's two beaches instead and makes for the camp. From night 5 it's every other group.
  - **Where they come from:** these groups come out of the table, so the main island sees that many fewer and the night is no bigger. Nights 2 and 3 send one group to the holm, night 4 sends two, and nights 5 to 8 send two or three.
  - **What never goes:** Smotherers and the Eel stay with the light.
  - **Co-op:** the same scaling as on the main island.
  - **Once the camp has fallen:** nothing more is sent; it all comes for the light again. Losing the camp never makes the nights easier.
- **The holm's own creature map (`Nav._build_holm`):** up each beach and straight at the nearest stretch of wire (kept clear of the corner towers), then inside to the parade ground and a stop before each building and the generator.
  - **Separate from the main island's:** raiders stay on the holm (`Enemy.camp_raid`). They never try to walk to the light across the sea, and the main island's creatures never wander onto the holm.
  - **The gate:** it's on the map, but going through the wire is shorter from both beaches, so they tear through it.
  - **Dawn:** they go back down to the holm's own beaches.
- **What they make for:** the nearest of the generator, the quarters, the mess hut and the greenhouse still standing (`Camp.targets()`). Crabs and Squid only go after keepers on their own island: a Squid on the holm won't chase a keeper across the water.
- **The wire (`scenes/structures/camp_wire.gd`):** each of the five runs of wire (three whole sides and the two either side of the gate) is a barricade with 120 health. Creatures that walk into it stop and tear at it, under the searchlights.
  - **Torn:** the strands part one by one.
  - **Down:** the gap stands open.
  - **Mending:** a scrap mends 60.
- **The buildings (`scenes/structures/camp_building.gd`):**
  - **Health:** the quarters and the mess have 220 each and the greenhouse 150. The generator keeps its 120 and is now measured to its walls, so creatures can reach it and keepers can mend it from outside.
  - **Mending:** two driftwood mend 60. Scrap is scarce and the wire wants it.
  - **Cheaper since 2026-11-01:** the bot playtests on every sea had the camp wrecked from about night 4 and never put right, with scrap at 0 every morning and kelp piling up. The owner chose cheaper camp repairs. Now a driftwood mends a hut by 70. The wire, the generator and the wind turbine each take a scrap, or a driftwood when the store has no scrap. A mend does 60 for the wire and the generator, 80 for the turbine, so either is back from wrecked in two mends. Before, the generator wanted 5 scrap and 5 driftwood, and the turbine 14 scrap.
  - **Battered:** they lean and smoke.
  - **Wrecked:** a building sinks to a ruin, and what's in it stops working until it's mended:
    - **The quarters:** the stove goes out and can't be lit.
    - **The mess:** no meals, and the research desk can't be used. A project under way waits, and isn't finished at dawn.
    - **The greenhouse:** its glass goes, what's growing in it is lost at dawn, and nothing can be sown.
    - **The generator:** no power: no searchlights, no hut lights.
  - **A wrecked hut stays dark.**
- **The camp has fallen** when the generator and all three buildings are wrecked. The HUD says so in red, the dawn report says so, and the tip says what to mend.
  - **The run goes on.** As the owner asked, only the lighthouse's destruction ends it.
  - **Why it's hard:** losing the camp loses its searchlights, its warmth, the mess and the research, and its crops. All the while, the nights stay the same size.
- **Alarm bell (research):**
  - **With it:** when a group lands on the holm, the camp's bell rings (made in code, `_s_camp_bell`: four clangs of an iron bell) and a warning says which beach.
  - **Without it:** the lighthouse's foghorn doesn't sound for the holm, and the landing is only noticed if a person's keeper is on the holm. Otherwise the first sign is the searchlights swinging, the HUD's camp line going red, or "The camp's wire is down!".
- **The HUD's camp line:** names anything wrecked, anything under half health, and how many runs of wire are down, in red, so a raid reads from the main island.
- **The warden mends the camp by day:** wire from just inside it, buildings from in front of them, after seeing to the generator. The lighthouse's helper mends only the main island's.
- **The balance bot** (`tools/playtest.gd`) now prints the camp's state each dawn.
  - **Its day:** it fetches the holm's two cans of diesel into the generator and mends the camp with what it has.
  - **By default** its keepers don't go to the holm, so the camp has only its own searchlights.
  - **A fourth argument, `helpers`,** brings in the computer's keepers, the camp's warden among them.
- **Balance, first pass:** with nobody on the holm, the camp at first fell on night 3 to two raids of three Bloated. The bursts by the huts caught both huts at once, and the bot had no scrap to mend them. So the buildings were made tougher (220 / 150) and are mended with driftwood rather than scrap. See the playtest numbers below.
- **Tests:** `tests/slice_camp_raid.gd`:
  - **Setup:** the camp's targets and wire, the holm's map (through the wire, back to sea off the holm), and which groups go for the camp.
  - **A raid:** a Bloated tearing at the wire and then bursting on the generator. A Squid and a Crab on the holm going for the camp, not a keeper over the water.
  - **Wrecking:** what stops working, and the camp falling without ending the run.
  - **Mending:** mending by hand, and the warden mending.
  - **The bell.**
- **Playtest numbers** (`playtest.gd -- 6 bot 1`, after the change):
  - **Nobody on the holm:** the camp takes its first raid on night 2 (quarters and mess at 45%, a run of wire down). It loses the generator and the greenhouse on night 3 and falls on night 6.
  - **With the warden** (`helpers`): the camp comes through nights 2 and 3 untouched. It loses the generator on night 4 and the mess on night 5, but never falls in six nights.
  - **Why it stays battered:** the bot spends its scrap before the generator's turn, so the wreck waits.
  - **The light:** neither run lost the lighthouse.

  So the camp needs someone on it, as asked. Left alone it is lost about a week in, and a warden keeps it alive but not whole.

## The shed's weapons (owner's request: "a flamer from a weed burner ... a poison trap from rat poison ... a homemade longbow from driftwood ... petrol bombs from bio fuel ... a double-barrel shotgun with limited ammo")

- **Where they come from:** the garden shed has a workbench now. E opens it, unless the shed is damaged and can be mended, when the hammer comes first, as at the cottage.
  - **One of each:** the shotgun and the weed burner are single objects. Whoever carries one has it, and anyone else sees "Callum has it". Hung back up, they're in the shed for anyone. Each keeper makes their own longbow.
  - **Where they're kept:** what each keeper carries is saved (`Run.arms`), along with the flamer's tank and the shotgun's loaded barrels.
- **What's in hand (`scenes/player/arsenal.gd`):** the boathook, longbow, shotgun, flamer or petrol bombs, changed with Tab, the mouse wheel or 1 to 5 (P1), [ and ] (P2 on the arrow keys), or the d-pad.
  - **Attack:** works whatever's in hand.
  - **The boathook:** still thrown at a climber on the tower, but only with the hook in hand.
  - **The HUD:** says what each person's keeper holds and its ammunition.
  - **Helpers:** keep to the boathook.
- **The longbow:** 3 driftwood and a kelp cord, and 5 arrows for a driftwood and a scrap.
  - **Using it:** hold attack to draw (0.8 s, walking at half speed), let go to loose. An arrow does 12 damage at a quarter draw and 40 at a full one, and flies 26 m almost flat.
  - **Aiming:** it's aimed at the body of whatever's on the ground under the aim, so it works from the crag top down onto a beach.
  - **Arrows aren't recovered,** to keep it simple.
- **The double-barrelled shotgun:** 9 pellets in a 24° cone out to 11 m, 7 damage each and 1.6 times that inside 3.5 m.
  - **Damage:** each pellet hits the first creature in its line. Two barrels at 3 m kill a Bloated outright.
  - **Reloading:** after both barrels, the keeper breaks it open and loads two from the store (1.6 s). A loud crack and boom, a muzzle flash, smoke, and a shove back.
  - **Limited ammunition, as asked:** there is no way to make cartridges.
    - **The box in the shed:** 10 at the start.
    - **Wash-ups:** a tin of 3 washes up every third dawn from the third, and the dawn report says where.
  - **Crabs** still shrug off pellets from the front, like any blow.
- **The flamer:** rigging the weed burner costs 2 scrap and comes with half a tank. Hold attack for a roaring 5.5 m stream, 17° either side.
  - **Its effect:** whatever's in it stops and writhes (the beam's burn), takes 34 damage a second, and burns on for 2.5 s after (8 a second).
  - **Fuel:** a tank lasts about six seconds. When it runs dry, the keeper pours a bio from the store into it (1.5 s), so it competes with the lamp for bio.
  - **Moving:** the keeper walks at 60% while it's going.
  - **Visible:** the gas bottle shows on the back of whoever carries it.
- **Petrol bombs:** 2 for a bio and a kelp rag. They're thrown to the mouse's point, up to 12 m. On a pad, with no cursor, they go to the nearest creature within 25° of the aim, otherwise 10 m ahead.
  - **The smash:** 20 damage and alight for 4 s within 2.2 m, then a pool of fire 2.3 m across for 7 s. Anything in the pool takes 16 a second and is alight.
  - **Into the sea:** only steam.
- **Rat poison:** 4 tins in the shed, and no more. Bait at a trap cairn costs a tin and a kelp, and does no damage on the spot. It does work on the first three creatures that eat it:
  - **Poisoned:** 14 s of poison, 3.5 a second and 30% slower, about 49 in all.
  - **Squid** skitter over it.
- **Fire and poison over time:** both live on the creatures (`Enemy.on_fire`, `Enemy.poisoned`), so any source can use them. The sea puts fire out.
- **Who gets the kill:** a keeper's blow is now tallied by what it was (`Player.hit_kind`: "shot", "arrow", "flame", "bomb", "poison"), and the dawn report lists each.
- **The Eel:** takes half damage from these weapons (the boathook does a quarter). The beam is still what brings it down.
- **Friendly fire:** none. The flamer, fire pools and shot don't hurt keepers, so co-op and the helpers aren't punished for standing near them.
- **Sounds,** all made in code: the shotgun, the bow's thrum, an arrow striking, the flamer's roaring loop, and glass smashing.
- **Tests:** `tests/slice_arms.gd` (40 checks): the workbench, switching, each weapon doing what it says, the cartridges running out, the poison, the wash-up and the save.

## Difficulty (owner's request: "difficulty modes; in easy mode there's infinite ammo")

- **Three seas,** chosen on the title screen under the keepers (◀ ▶ or click to change). A new run takes the choice; a continued run keeps its own, saved with it (`Run.difficulty`). The HUD's top line names it when it isn't the normal one.

  | | Calm sea (easy) | Angry sea (normal) | Raging sea (hard) |
  |---|---|---|---|
  | Creatures per landing | ×0.7 | as balanced | ×1.35 |
  | Damage to keepers | ×0.6 | ×1 | ×1.3 |
  | Hunger and cold | ×0.6 | ×1 | ×1.25 |
  | Ammunition | never runs out | as it is | 6 cartridges and 2 tins of rat poison to start, not 10 and 4 |

- **Infinite ammunition on a calm sea** covers everything a keeper shoots, throws or burns:
  - the shotgun's barrels never empty, so it never reloads;
  - arrows and petrol bombs are never used up, and bombs are in hand even with none made;
  - the flamer's tank never drops;
  - flares never run out.

  The weapons themselves still have to be made or taken at the shed, so the workbench still matters. Traps and the lamp's fuel are not ammunition and cost as usual.
- **Group sizes are rounded to nearest** (at least 1), not up, so the calm sea's ×0.7 actually removes a creature from small groups. This changes nothing on the normal sea: the co-op ×1.5 only ever leaves halves, which round up either way (`Spawner.group_size`).
- **The tests run on the normal sea.** `slice_arms.gd` checks the three seas' group sizes, the free ammunition, the damage, the hard sea's smaller shed and the save.

## LAN play (owner's request: "local network play so on LAN you don't need split screen")

- **One keeper to each machine, each on a screen of its own.** Up to three machines; the computer's helpers make up three keepers as ever. Title screen → Play on the LAN → Host a game, or Join a game (hosts on the LAN show up by themselves; or type the host's address). The host sees who's in the lobby and starts a new run or continues its save. The host's sea (difficulty) is the game's. Nobody can join a game under way.
- **The host runs the game (`autoload/net.gd`).** Godot's ENet, port 24686 (UDP), with a broadcast on 24687 each second while a lobby is open, so clients can find it. A client:
  - **sends** its keeper's controls 60 times a second: movement, aim, the mouse's point on the ground, and the buttons held. Presses are counted, not flagged, so a lost packet loses no press;
  - **gets snapshots** 30 times a second (unreliable, ordered): every keeper, every creature, the lamp, the searchlights, and the day's clock;
  - **gets the state** 4 times a second (reliable): the run as the save keeps it, so the store, research, crops, flares and what's carried; plus the buildings' health, the trap cairns, what's washed up, the generator and the stove;
  - **gets events** as they happen:
    - sounds and effects (unreliable, batched once a frame);
    - messages, warnings and reports;
    - flares, arrows and petrol bombs in flight;
    - creatures dying (as a corpse there too);
    - the end of the run and a new run.
- **Puppets.** On a client every keeper and creature is a puppet: it eases toward the host's position (it snaps when more than 4 to 5 m out), turns as the host has it, and plays the host's one-off clips and ragdolls (`CharacterRig.shot_seq`).
  - **Puppets can't be hurt and don't act.** The client's spawner, creatures' minds, traps, generator, alarms, saves and dawn are all off.
  - **Some look is still worked out on the client:** its lamp and searchlights light what they fall on, so creatures flinch and smoke there too, but the damage is the host's.
  - **Sound and effects:** the host's sounds and effects are sent over and played there, and the client's own copies are held back so nothing plays twice. The sea, the weather and the interface make their own on each machine.
- **Menus across machines.** A client's keeper at the cottage, the shed, a cairn or the research desk opens a menu run on the host and shown on the client. A pick goes back to the host, and the rows come back refreshed.
  - **Shared menus:** a menu open on another machine doesn't stop the host using a menu of its own.
  - **The keeper stands still** while it's open, as on one screen.
- **Leaving:**
  - **A client leaves:** its keeper carries on, run by the computer: the camp's warden if nobody keeps the camp, otherwise a lighthouse helper.
  - **The host leaves:** everyone else is put back on the title screen, which says why.
  - **Game over:** only the host can start the next run, and everyone's game reloads into it together.
- **On the LAN:**
  - **Pause:** it shows the menu but stops nothing, since the night goes on for everyone else.
  - **Skipping the day:** only the host can.
- **Ink and the thrown boathook** are sent as shots: the client draws the Squid's cloud, and a boathook that flies at the climber, drops at the tower's foot and lies there until the host says its keeper has it back. Neither does anything on the client; which creatures the ink hides already comes over with each creature.
- **Tests:** `tests/run_lan.sh` runs a host and a client as two Godot processes on this machine (`GODOT=... tests/run_lan.sh`). They step along together:
  - **Joining:** the lobby, and the keeper slots.
  - **Moving:** the client's keeper walking on both machines.
  - **What the client sees:** the host's creature, the battered fence, the store, dusk and the lamp, the message, and effects and sounds arriving.
  - **The shed's menu:** opened on the client, run on the host; the shotgun taken.
  - **Firing:** the client's shot hitting the host's Bloated.
  - **Ink and the boathook:** a Squid's cloud and the host's thrown boathook showing on the client, and the boathook going when it's picked up.
  - **The run's end:** on both machines.
  - **Afterwards:** a New Run for everyone, and the client leaving with its keeper handed to the computer.

## The holm reshaped (owner's request: "take time and care to shape the new island to be more realistic")

- **A real islet's outline, not a rounded box.** `Terrain.holm_edge_dist` warps the box with two scales of noise so the shore wanders, cuts a cove at each of the two beaches, and blends (`_smin`) round the camp so there is never sea within 5 m of the wire (`HOLM_DRY`).
- **Its height** (`Terrain._holm_height`): turf knolls on the open ground, bare sandstone outcrops, a stepped cliff, and a wave-cut shelf just above the sea at the cliff's foot. The colours follow: sandstone and its darker beds on the cliffs, lichen, wrack on the shelf, heather on the knolls; `is_grassy` keeps grass off the rock.
- **The sea knows the new shore.** The foam band used to follow a rounded box; now `Terrain.holm_shore_texture()` bakes the real waterline into a distance texture (half-metre cells) that `sea.gdshader` reads, so surf breaks where the rock actually is.
- **Rocks in the water** (`main._build_holm_rocks`): skerries off the points, a sea stack to the south-west, boulders on the shelf; never on a landing, where creatures come ashore.

## The camp textured and dressed (owner's request: "texture the camp well to match the theme")

- **A Second World War internment camp left to the North Sea weather.** New tiling textures, generated like the rest by `art/source/textures/build_textures.py` (`camp` builds just these): corrugated iron, concrete, brick, roofing felt, rust, weathered timber and hessian. `Look.camp()` makes the material.
- **The buildings:** Nissen huts in corrugated iron (laid in world space, so the ribs line up across a hut) on concrete bases with steps and porches; felted tower roofs on timber posts; the generator in a brick and concrete house with a corrugated roof, a rusted door, a vent and an exhaust.
- **The dressing** (`Camp._dress`): paths and duckboards between the huts, a flagpole whose flag flies with the wind (`Weather.wind_now`), the "No. 7 CAMP / AUTHORISED PERSONS ONLY" sign, a water tank, oil drums, sandbags, a coal bunker and a washing line.
- **The dressing is solid to everyone.** It was solid to keepers only at first, so that creatures wouldn't snag on it, and they walked through the washing line. They go round it now (`Skirt`).

## Survive until rescued: the end of Chapter One (owner's request: "a survive until rescued mechanic, then they head off in a boat and it's set up for the next chapter")

- **How long:** the boat comes at the dawn after night 8 on a calm sea, 10 on an angry one and 12 on a raging one (`Rescue.NIGHTS`). Long enough for the camp, research and raids to come into it, short enough to finish in a few evenings. The HUD's phase line counts down ("boat in 3 nights"), the dawn report says so, and dusk on the last night warns that the sea will throw everything.
- **The last night** sends 30% more in each landing (`LAST_NIGHT_SURGE`).
- **A reason to mend the wireless:** a research project ("The camp's wireless": 3 scrap, a bio, a page of notes) calls the boat two nights sooner.
- **The boat** is the *Mary Ann*, a Kirkhaven fishing boat: built in code with a hull, bulwarks, rubbing strakes, tyre fenders, a wheelhouse, funnel, mast lights and fish boxes. She steams in over 14 seconds and lies off a beach with a plank to the shore. The day doesn't advance while she waits.
- **Going aboard:** each person's keeper walks down and presses E at her plank (the prompt wins over anything else nearby); helpers drop everything and make their own way. When everyone's aboard she sails, with the camera following her out. She waits for every person; a helper that hasn't found its way down in 150 seconds is taken aboard anyway, so a stuck helper can't hold everyone up.
- **The chapter's end:** a card, "Chapter One: The Light Held", with the nights held, the sea and the creatures killed, and a few lines setting up Chapter Two, The Harbour (Kirkhaven's lights have gone out). Then **back to the title**, or **stay on the rock**: an endless run with no boat (`Run.endless`), kept with the save. The profile remembers the chapter was finished, and on which sea, and the title says so.
- **On the LAN** the boat, boarding and the card happen on every machine; only the host chooses what happens next.
- **Tests:** `slice_rescue.gd`.

## The first days' jobs (owner's request: "a first-day tutorial job list", from the list of what the game still needed)

- **A checklist, not a tutorial that stops play.** Down the right of the screen for the first three days: gather, mend, eat, cross the bridge, fill the generator, take a weapon from the shed, sow a bed, work the lamp at dusk. Each ticks off when a person's keeper does it (a helper doing it doesn't count), and the list goes once they're all done or after night 3.
- **How it knows:** the game says what a keeper did through `Events.did(what, keeper)` from the scavenge points, repairs, meals, the generator, the beds and the lamp; crossing the bridge and having a weapon are checked as they happen. The ticks are kept with the save (`Run.jobs`).
- **Keys in the list follow the settings:** the jobs name keys as `[E]`, which the HUD swaps for the key actually set, or the pad's button.
- **Tests:** `slice_jobs.gd`.

## Settings, and a pad for keeper one (from the list of what the game still needed)

- **One settings screen** from the title and the pause menu (`scenes/ui/settings_menu.gd`, kept by `autoload/settings.gd` in `user://settings.cfg`):
  - **Sound:** the master volume, the music and the sounds (the audio buses), 0 to 100%.
  - **Display:** full screen or a window, the window's size (1280×720 to 2560×1440), the graphics and the render scale.
  - **Graphics:** Low turns off ambient occlusion and water reflections, halves the sun's shadow map and makes the fog cheaper; Medium keeps the ambient occlusion; High is everything. The fog stays on at every level, since the beam in the fog is the game's look. Edges are smoothed at every level (FXAA, with debanding for the dark skies): it costs next to nothing. Multisampling stays off on purpose: with it, shaders that read the depth buffer stop working, so a keeper's outline through a wall isn't drawn. The render scale (50% to 100%) draws the world smaller and sharpens it back up with FSR, for slow machines.
  - **Keys:** each of keeper one's controls can go on any key or mouse button. Putting one on a key another uses swaps them, so nothing is ever left without a key. The number keys (the weapons) and Esc stay as they are. The wheel stays on the weapons alongside whatever key is chosen.
- **The interface scales with the window** (`canvas_items` stretch from the 1600×900 it was laid out for), so the menus fit at 1280×720 and aren't tiny at 1440p. The title's menu was tightened to fit with every line showing.
- **The game's text names the real keys.** Prompts, messages, reports and the jobs are written with the default keys in brackets (`[E] Repair`); `Settings.keys_in` swaps in the key keeper one has set, the arrow-key layout's, or a pad's button.
- **A pad for keeper one** when only one person plays on the machine: alone, or on the LAN (where every machine has one person). The same layout as keepers two and three, on any pad. The right stick aims while it's being used; moving the mouse goes back to the mouse. In local co-op the pads stay with keepers two and three.
- **Tests:** `slice_settings.gd`.

## The helpers use the shed's weapons (from the list of what the game still needed)

- **The lighthouse's helper takes the shotgun** off the wall by day when nobody has it and there are more than 2 cartridges in the box. It fires at whatever comes within 6 m. A person who wants it takes it back at the workbench ("Take the shotgun back from Hamish"), and the helper won't take it from a person.
- **Longbows for helpers** are made at the workbench for the usual 3 driftwood and a kelp, once the person has their own. A helper shoots what's past the boathook's reach (out to its 7 m fighting range), drawing to about 80% before it looses.
- **Not the flamer or the petrol bombs:** they set fire to what's near the target, the helpers' fights are close to the keepers, and the flamer drinks the bio everyone needs. They stay the people's.
- **Ammunition is the store's,** the same as anyone's: a helper with the shotgun spends the cartridges.
- **Tests:** `slice_helpers.gd`.

## A Windows build

- **An export preset for Windows** next to Linux (`export_presets.cfg`): `--export-release "Windows" build/windows/SeaTheyAreAngry.exe`, the program and its `.pck` side by side. It needs Godot 4.3's `windows_release_x86_64.exe` template installed. The program's icon and version details are left as Godot's (that needs `rcedit`).


## Gull Rock, the rowing boat, the eggs and the gulls (owner's request: "a third small island you can take a rowing boat out to, and collect gull eggs, and flocks of seagulls; they aren't there at night or during storms")

- **Gull Rock** (`Terrain.ISLET_*`, `_islet_height`): a small stack of grey whinstone about 14 by 9 m, 45 m north-east of the lighthouse, in the open sea past the channel between the main island and the holm. It sits at the top edge of the main view, so it's seen before it's visited. Its ledged cliffs stand straight out of the sea on the far side, and it has a turf knoll at its north-west end. Its colours are those of a real gull colony: rich green turf, thrift in pink cushions, orange Xanthoria lichen on the rock tops, and white guano streaking down from the ledges. A slip of flat rock runs down into the water on the side facing the lighthouse; that's the landing. Its ground is a mesh of its own beside the main island's square, and the sea's foam follows its baked shoreline as it does the holm's.
- **Out of the creatures' way:** nothing lands there, and nothing on the other islands goes for a keeper out there (`Enemy.same_island` now tells the three islands apart). Helpers never go: they don't row, and a keeper downed out there gets up at dawn like everyone else.
- **The rowing boat** (`scenes/world/rowing_boat.gd`): a clinker-built, double-ended yoal of the Northern Isles kind, made in code: lapped strakes, a teal sheer strake, a red rubbing strake, three thwarts, thole pins and two oars. It lies alongside the jetty on the east beach, where a boat used to sit as decoration.
  - **[E] at the jetty's foot** puts that keeper at the oars, facing the stern. For a moment anyone else can press [E] to climb in too, up to three. It rows itself along the channel, under the keepers' camera, the oars sweeping through a real stroke (blades buried on the drive, lifted and feathered on the recovery) and the rower leaning in and pulling back. It lands everyone at the foot of the slip, about 12 seconds later.
  - **Only by day, and not in a storm**, does it row out. Rowing back is always allowed, so nobody can be stranded. The game warns at dusk if a keeper is still out there.
  - **It runs on a line**, made fast to the jetty's end post and to an iron ring on the rock, so from either end a keeper can haul the empty boat across to them.
  - **Dry inside:** the sea is one sheet and the boat sits down in it, so the sea shader leaves out its own surface inside the hull's outline at the waterline (`boat_at`, `boat_half`). The keeper's boathook and weapons are put away while seated.
  - **Keepers in the boat** are seated by code layers on the rig (no new clips), can't be hurt, and the camera slides from the main island's framing to Gull Rock's as it crosses. Gull Rock's framing comes in closer, since it's small.
- **The eggs** (`scenes/world/gull_nest.gd`): six nests on the top, scrapes lined with dry grass. Each has 0 to 3 olive-brown, blotched eggs, laid fresh each dawn: about 8 a day. [E] takes them into the store (Gull eggs on the HUD), and the cottage boils 3 into a meal (+1 food). It's a day's errand for food that doesn't need the garden. Taking them sends the colony up to mob the keeper: wheeling, swooping and screaming. It's only a fright; they do no harm.
- **The gulls** (`scenes/world/gull.gd`, `gull_flocks.gd`): 37 herring gulls with white heads and bodies, pale grey backs, black wingtips with white mirrors, yellow bills with the red spot, and pink legs.
  - **Who they are:** a colony of 14 on Gull Rock's ledges and nests, 5 loafers on the beaches, and three flocks of 6 wheeling over the main island, the holm and the channel.
  - **Flying:** they soar with their wings in the gull's shallow M, flap when they climb or slow, and bank into their turns.
  - **Standing:** they face into the wind with their black primaries crossed over their tails, turning about, giving the long call, and stretching their wings.
  - **Keepers put them up:** a keeper who comes close sends them up calling, to circle and land again somewhere quieter.
  - **When they're about:** at dusk they fly off out to sea, and they don't come back until dawn, and only once the storm level is below the boat's limit too (`Weather.storm_now`). A stormy dawn keeps them away.
  - **Calls:** made in code, as the other sounds are: the mew, the laughing long call, the alarm. Played on three voices of their own so they never crowd out the game's sounds.
  - **On the LAN** they're cosmetic, each machine's own like the weather. The boat (in the snapshots) and the eggs (in the state) are the host's, and a client's colony mobs when the host says a nest was robbed.
- **Tests:** `slice_islet.gd`.

## The wind turbine and the lights round the camp (owner's request: "a 1980s style wind generator on the other island with the huts; lights strung around the compound; if the wind turbine gets attacked they go out")

- **The machine** (`scenes/structures/wind_turbine.gd`): an early-1980s Danish-style turbine, put up on the holm long after the camp's war.
  - **What it looks like:** three blades upwind of a 9 m galvanised lattice tower, with a cream glass-fibre nacelle.
  - **It answers the wind** (owner's request: "make sure it's animated and turns when it's windy"):
    - **Speed:** the rotor creeps in a calm, turns steadily in the day's breeze (about 7 turns a minute) and races in a gale (about 60).
    - **Gusts:** it spins up faster than it runs down, so it surges with each one.
    - **Facing:** the nacelle swings round on its yaw drive to face the wind as it veers.
  - **The wind:** it now freshens and eases over half a minute or so, and veers and backs up to about 35° either side of its quarter over a few minutes (`Weather.wind_now`). The flag, the chimney smoke and the rope bridge follow it too.
  - **Where it stands:** on the north-west knoll outside the wire, clear of the keepers' path round the outside, and in sight of the north beach where creatures come ashore. Inside the wire there wasn't room among the huts, beds and walkways, and outside is where such a machine would stand. Its cable runs on two poles to the north fence.
- **The lights:** strings of warm bulbs sagging from post to post round the inside of the wire, about 56 bulbs, with a real light at every fifth. They're on from dusk to dawn while the turbine stands; there are batteries in the cabinet, so it doesn't matter how hard the wind blows.
- **"If it gets attacked they go out":**
  - **Every blow** makes the whole string blink out for a moment.
  - **Below half health** the turbine smokes, its rotor wobbles, and the lights stutter and dip.
  - **Wrecked**, they're out. The rotor runs down and stops, one blade gone and another hanging, and the keepers are warned.
  - **Mending:** keepers mend it at the cabinet with scrap (2 a time), and the lights come back with it.
- **Why the lights matter:** creatures inside the lit wire move 15% slower (they hate the light, as everywhere in the game). That's one more reason to keep the turbine standing.
- **For raiders it's a target** like the generator and the buildings (`Camp.targets()`). Losing it doesn't count toward the camp falling, though: it only lights the wire (`Camp.fallen()` checks the generator and buildings). Once the camp has fallen, it isn't worth a raid on its own, and raids go back to the light.
- **On the LAN:** its health is the host's like any building's. Each machine works out the lights and the rotor from that, so a blow blinks the lights everywhere.
- **Tests:** `slice_turbine.gd`.

## Pixel fire (owner's request: "use that sort of fire for the flame thrower: a real pixelated roaring flame")

- **The owner's reference:** the fire in their game Rig Down, which wasn't available to this session. It's rebuilt from the description, in the old demoscene / Doom-fire way (`shaders/pixel_fire.gdshader`, `scenes/fx/pixel_fire.gd`).
- **How it looks:**
  - **Pixels:** the flame is worked out on a coarse pixel grid, about 12 by 30 blocks along the jet, with whole rows jittering sideways a frame at a time.
  - **Palette:** stepped hard from white heat through yellow, orange and red to ember red, then nothing. The edges are cut out, not faded.
  - **Movement:** its shape is torn by fast-scrolling noise, so it licks and roars.
  - **Glow:** bright enough for the glow to bloom the core without washing out the steps.
- **Three shapes from one shader:**
  - **The flamer's jet:** laid from the nozzle along the stream and turned about it to face the camera. It shoots out when lit, flickers in length while held, and dies back when let go. It angles to reach about chest height over the ground where it ends, so it hits creatures down a slope as the damage always did. Billows of the same fire roll off it (GPU particles), burning down as they go.
  - **Burning creatures:** a blaze of three standing flames while they're alight. It shows on LAN clients too (a flag in each creature's snapshot).
  - **Petrol bombs' pools:** seven standing flames over the spill, dying down with it.
- **Untouched:** the lamp's beam burn and the campfire keep their own soft look, since they're not the flamer's fire.

## Finishing the first release: v0.1.0 (owner's request: "what else do we need? do it all")

The missing pieces of plan 2 (`docs/prompts/02_first_release_phases_A-G.md`), after everything the owner asked for along the way:

- **Music** (Phase E/F's music hooks):
  - **Made like the art:** a score composed and rendered by a script (`art/source/music/build_music.py`: numpy synthesis, ffmpeg to OGG Vorbis) rather than at start-up, since music is too long to synthesise on load.
  - **The style:** North Sea folk in the modes, for a band of tin whistle, clarsach, fiddle, reed drone, string pad, bodhran, low bowed string and glass harmonics, in a stone room's reverb.
  - **The pieces:** title, day, night, finale (the last night), chapter end and game over. The four that loop do so seamlessly: the reverb tail wraps round, and the drone crossfades into itself.
  - **Playing it:** `Audio.music()` crossfades on the Music bus. Day by day; it ebbs away under the dusk foghorn; night (or the finale on the last night); day again at dawn; game over once when the light is lost; the chapter-end piece as the boat sails. The old night drone gave way to the night music.
  - **Not done:** music for the Eel (plan 2 asks for it). The night piece and the Eel's own sounds carry it.
- **The sea's mood and the danger pulse** (Phase E6):
  - **Mood:** the HUD's line under the night gives Anger in the plan's words: quiet (0 to 2), restless (3 to 5), angry (6 to 8), wants the light (9 to 10).
  - **Danger:** a red glow in from the screen's edges beats like a pulse while the lamp is guttering or dark, or the lighthouse is under 30%.
- **How to Play** (Phase E1/E2's Controls): a paged screen from the title and the pause menu. Its keys are read from Settings, so a rebinding shows. The title's menu was tightened again to fit it at 720p.
- **Salvage** (Phase A5's loot):
  - **What drops:** creatures leave salvage where they fall (`scenes/systems/salvage.gd`). A squid: bio half the time. A beaten crab: 2 scrap (it used to go straight into the store). A Smotherer: scrap sometimes. A Bloated killed rather than burst: kelp sometimes. The Eel driven off: 3 bio and 2 scrap at the lighthouse's foot (also used to go straight into the store).
  - **Picking it up:** it glints and bobs, drifts to a keeper within 2.4 m, and is picked up within 1.1 m. Anything dropped in the water washes up on the nearest firm ground. At dusk the sea takes back what's left.
  - **On the LAN:** it comes with the host's state.
- **The debug overlay** (Phase G1): F10 and the testing keys, in debug builds only (`OS.is_debug_build()`), so never in an exported release.
- **Not done from plan 2:**
  - **`Balance`:** the one-file store of every number (Phase A1). The numbers stay as named constants in each system's script, which is where every later feature put them. Gathering them now would touch every file for no player-facing change, so it waits for a balancing pass that needs it.
  - **Mid-run joining (Phase D5):** it doesn't fit the LAN lobby's model.
- **v0.1.0:** `application/config/version`, shown on the title. Release notes in `docs/RELEASE_NOTES_v0.1.0.md`, and the commit is tagged `sea-v0.1.0` (prefixed, since the repository holds other games). `export_presets.cfg` is now in git (it holds no secrets), so the Linux and Windows builds can be made from a fresh clone.
- **Tests:** `slice_music.gd`, `slice_hud.gd` (the mood, the danger pulse and the overlay), `slice_salvage.gd`.

## 2026-11-01: the HUD redone, kelp broth, players' words in prices

- **The HUD** was a wall of small text. In a rendered run the three keepers' numbers ran together across the split screen, and the jobs list ran off the right edge. The lamp's fuel bar drew no fill, so it read as empty.
  - **Top left:** a card with the day or night and its clock, then the weather, sea and boat line, the sea's mood, and bars for the lighthouse and the lamp's fuel. Under those, the lamp's state and the camp's line.
  - **Bottom left:** a card per keeper in their colour, with health, fed and warm as bars (red when low, blue when cold), their flares, and what's in their hands.
  - **Top right:** the store as coloured chips. The everyday five always show; the rest only when there's some.
  - **Right:** the jobs list in a panel that wraps inside the screen. The keys follow Settings, and show only while the jobs list is up.
  - **The night's log** sits on a dark card.
- **Kelp broth at the cottage:** 3 kelp make a meal for the store. It's dearer than the garden (one kelp grows a meal by dawn), so it's for spare kelp, and it fills the empty food store the playtests showed. A helper boils eggs or a broth when the store has no food, keeping 3 kelp back for the beds.
- **Prices say kelp and dirty fuel**, not the store's names "seaweed" and "dirty_fuel" (`Stock.word`).
- **`tools/tour.gd`:** renders a run that the computer plays, frame by frame with the HUD, for reviewing how the game looks and reads.

## 2026-11-01: how it feels: shake, hit-stop, hit flash, markers off screen

- **`Feel` (autoload):** trauma-based screen shake (the shake is trauma squared, so small knocks barely stir it) and hit-stop.
  - **What shakes:** a keeper hurt; a Bloated bursting; a crab's slam; the Eel's surge; the shotgun; a petrol bomb; lightning.
  - **Distance:** events further than 6 m from a person's keeper shake less, and those past 26 m not at all.
  - **Hit-stop:** a person's blow on a creature freezes the world for 35 to 75 ms, more for a kill.
  - **Where it's off:** hit-stop runs only in local play, since on the LAN the host's clock is everyone's. Neither runs headless, so tests stay frame-exact; `force_live` turns them on for slice_hud.
  - **Settings:** screen shake can be turned off (Display, Screen shake).
- **Hit flash:** a creature flashes pale for 0.09 s when a blow lands, through `material_overlay` on its body meshes (not its eyes, glints or fire).
- **Markers off screen (`ThreatMarkers`):** chevrons at the screen's edge point at creatures out of view, grouped by direction with a count. The Eel and the Crab get a bigger gold one. Not in a split screen, which already shows both islands.

## 2026-11-02: a free camera playing alone (Company of Heroes style)

- The owner asked for camera controls like Company of Heroes in single player: turn it, and zoom with the wheel, but not too close in.
- **When:** whenever one person plays on a screen, alone or each on their own machine on the LAN. With two or three on one screen the director keeps its fixed framings from the south, because the split screen depends on them.
- **Turning:** hold the middle mouse button and drag, or use Z and C (rebindable in Settings). X puts the camera back to the usual view. It turns all the way round. The islands were checked from every side and read well; from some angles the tower can stand in front of a keeper.
- **Zoom:** the wheel goes from 0.36 of the usual distance (about 17 m from the keeper) out to 1.3. Coming in, the view moves from the island's middle onto the keeper and tilts 10° lower.
- **Walking follows the camera:** up the screen is away from it, for the keys and for the pad's sticks (`InputSetup.on_ground`). A LAN client turns its input before sending it.
- **The wheel and weapons:** while the free camera is on, the wheel zooms and doesn't change what's in hand (`InputSetup.wheel_zooming`); Tab and 1 to 5 still do. In split-screen co-op the wheel changes weapons as before.
- **Test:** slice_camera.
- **The weapon bar (`WeaponBar`), asked for alongside:** the five weapons along the bottom of the screen, numbered for their keys (1 to 5 already picked them, but nothing on screen said so). Each has a line-drawn icon and what it has left: arrows, cartridges, the flamer's tank, petrol bombs, or "thrown" for the boathook. What's in hand is lit gold; what isn't to hand is dim. A number for something not to hand says where to get it (`Arsenal.why_not`). Shown for the person on this screen, not while rowing or aboard.

## 2026-11-02: buildings you can walk into; roofs off alone, outlines together

- The owner asked for the roofs of the cottage, the shed and the rest to come off in single player, showing inside when a keeper's in, and in multiplayer just a character outline.
- **Walking in:** the cottage, the shed and the camp's two Nissen huts are now rooms with a doorway (`Interior.walls`).
  - **Before:** each was a solid box.
  - **Walls:** they stand in two bands. Up to knee height (0.7 m) stays; above it, with the roof, windows and door, sits under `Interior.upper`.
  - **Collision:** boxes go round the walls with a gap at the door. The huts' come through `CampBuilding.hollow`; the greenhouse stays solid.
  - **Unchanged:** creatures still measure to each building's footprint, so raids are as before. The menus still work from outside, and from inside too.
- **The cutaway:** playing alone, not on the LAN (`Interior.cutaway_mode`), the upper band fades out over a quarter of a second, but only when the keeper is obviously inside: 0.45 m in from the walls for a third of a second, not standing in the doorway or passing through. It stays off until they're out of the room altogether, so it doesn't flicker near a wall (the owner asked for this).
- **The outline:** with more than one person playing (local co-op or the LAN), the roofs stay on. Each person's keeper draws in their colour through whatever hides them, roofs and the tower included. A `material_overlay` shader (`shaders/keeper_outline.gdshader`) draws only where the scene is nearer the camera than the keeper, strongest at the edge.
- **The rooms:**
  - **Cottage:** a range in the chimney breast with the fire glowing, a table and chairs with an oil lamp (lit at night), a box bed, a dresser of plates, a rag rug, oilskins and boots by the door.
  - **Shed:** grown to 2.6 × 2.2 m with 2 m walls so a keeper fits. A workbench with a vice, the shotgun lying on it while it's in the shed, rat poison and arrows; the weed burner in the corner while it's there; shelves of tins, a drum.
  - **Quarters:** two-tier iron bunks along both sides, lockers, the pot-bellied stove under the stovepipe (moved to line up with it).
  - **Mess:** a long trestle table with benches and mugs, the serving counter with a pot, a desk of papers with a lamp. Both huts have a bulb inside, lit while the generator runs.
- **Test:** slice_interior.

## 2026-11-02: the free camera, easier to find; v0.1.2

- The owner found no free camera in a Linux build. The last build had it: started from the title screen, it came on and C and the wheel worked. But three builds that day were all called v0.1.1, and the first had none. The controls were also easy to miss, and a trackpad or a pad had no way to work it. So:
  - **Version 0.1.2,** so builds can be told apart. From now on each build sent gets its own version.
  - **A hint a second into a run,** playing alone, says how to turn and zoom the camera (the pad's way on a pad). Longer messages stay up longer to be read.
  - **Zoom by keys,** = and - (rebindable), for a trackpad.
  - **On a pad,** the d-pad's up and down zoom, and pressing a stick in turns the camera.

## 2026-11-03: off the beaches, a jump, and nothing poking through the shed

- The owner got stuck on a beach with no way back up, and asked for a jump. Walking each beach showed the fence across the head of every gully stopped keepers dead. Its gap (0.9 m, at one end, against the gully's steep side) was too tight to find or get through.
  - **Climbing fences:** walk on into a fence for a quarter of a second and the keeper climbs over to the far side (0.6 s, an arc 1.5 m high, knees up), if there's ground to land on. Creatures still can't.
  - **A jump:** 0.66 m, with gravity 14. Space is jump, Shift is sprint (was Space). On a pad, A jumps when there's nothing to use. The second keyboard player's use key moves from Shift to M, since Godot 4.3 can't tell left Shift from right. Jump is rebindable and goes over the LAN.
- The owner also poked through the shed's walls, and could see the keeper's weapons through them. The shed's room was 2.2 × 1.8 m, the boathook is about 2 m, and the roof's low edge was at head height. Now:
  - **Weapons put by indoors:** inside any building's room the weapon, the boathook and the flamer's tank are put by, and an attack says there's no room to swing. They come back out of doors.
  - **A bigger shed:** 3.2 × 2.6 m with 2.3 m walls and the roof raised, on a pad widened to 2.1 m (the ground there is flat to that). The crates and barrels beside it move out.
- **Test:** slice_interior covers the beaches, the jump and the indoors.

## 2026-11-09: the leftovers: balance file, joining, comfort options, playtest tools; v0.1.4

The owner asked for everything fixable in the repo review to be done. What was done, and what was left on purpose:

- **Smoke:** chimney, stove and fire smoke are thinner, smaller and raggedier (`FX.soft_puff`): it read as white discs when the wind carried it. **Outline alone:** a person's keeper now shows through whatever hides them playing alone too (the lighthouse, a tower); inside a room the roof lifts instead.
- **Rowing:** `CharacterRig.reach` is a two-bone arm IK (over the clips and layers); the boat marks a grip on each oar and the rower's arms follow them, within 5 cm through the stroke.
- **The bridge stall** could not be reproduced (24 more walks, none stalled); noted in HANDOFF.
- **`Balance`** (`autoload/balance.gd`, a class, not a registered autoload: constants in other scripts' `const` lines can read it) holds the day's lengths, the lamp, creature hp and speed, drops, the three seas, a keeper's speed and health, mends and prices. The values are the ones the code had; `docs/BALANCING.md` lists them and the night tables. The upgrade prices, the night tables and the weather stay where they are. **Joining under way:** `Players.join`, by day or dawn, Insert or A on a pad keeper one isn't using (`InputSetup.main_pad`). **`tests/smoke.gd`:** a lone, still keeper at 20x. **`docs/ASSET_LIST.md`** is generated.
- **Comfort and access** (plan 3 phases I and J): the options listed in the v0.1.4 notes; `Settings.shake` is still readable as a bool. Rebinding stays keeper one only (plan 3 asked for every player; local co-op's keys are fixed and a pad's layout is fixed). **`Strings`** (`scenes/util/strings.gd`) carries the title, pause, game-over and settings text, not the game's long text. **`Telemetry`** and F12 (phase K), and the export scripts, `LICENSE` (the code MIT, assets reserved, 3BL_Indie, as the plan said: the owner should confirm), the third-party table in `CREDITS.md` and `docs/ITCH_PAGE.md` (phase L). Dawn dissolve (phase I) is not done: survivors already walk back into the sea.
- **Not done, deliberately:** the roadmap (`docs/prompts/04_after_v0.2_roadmap.md`): it says to wait for playtests. **Chapter Two** is a separate piece of work.


## 2026-11-10: the fog, the score, and Chapter Two; v1.0.0

The owner asked for the rest of the game, finished, "really atmospheric like the John Carpenter film The Fog". Read as three things: the nights remade in that film's spirit, Chapter Two built, and the story given an end. Nothing of the film's story, names, lines or music is used.

- (Until 2.3.0; see 2026-12-30.) **The fog bank** is three stacked sheets with one shader (`fog_bank.gdshader`), not volumetric fog: it has to read from 40 m above on every graphics setting, and volumetrics are off on Low. It keeps a set distance off each shore, a tongue comes up a beach when the spawner announces a landing there, and anything in the group "fog_lights" with `fog_hole()` clears a circle of it. The old fog volumes and mist sheets stay underneath.
- **Darker nights:** the night's ambient and moonlight came down so the bank and the lamps are what light the scene. Whether it is now too dark to play by is a question for a person; it is on the checklist.
- **The score** is new for the title, night, last night and game over (and three pieces for Chapter Two): analogue-style synthesiser pieces from `build_music.py`. The day on the rock and Chapter One's ending keep the fiddle airs: the day should feel like a different world from the night. They were made by a helper that could measure but not hear them.
- **Night events** (`night_events.gd`) are small and rare by design: one wireless line at dusk, a knock once or twice a night only when a person's keeper is alone indoors, lights dipping with the fog, one far foghorn. Each has a caption.
- **Chapter Two's idea:** the fog is where they are, and light holds the fog off. That makes the film's image (lit windows and lamps against a glowing bank) into the rule of play, and it follows from Chapter One's rule that light burns them. The job changes from keeping one light to putting a town's back.
- **It is the rock's code on a new map,** not a second game. `harbour.gd` extends `main.gd`; `Terrain` hands over to `HarbourMap` by a static `chapter`. That cost a handful of hooks in shared systems (listed in `docs/KIRKHAVEN.md`) and no changes to the creatures or the keepers. Pathfinding is an `AStarGrid2D` because a town of streets and house footprints is a grid problem; the rock's hand-laid waypoint graphs stay as they were.
- **Left out of Kirkhaven on purpose:** hunger and warmth, the garden, research, upgrades, the shed. A second economy would have needed a second tutorial; the chapter is short and about lamps. The keepers arrive armed.
- **The Eel stays out of the harbour.** Its code circles the rock; a harbour-mouth Eel is noted as a thing to add.
- **Lose conditions:** the harbour light going dark (the rock's rule, kept), every keeper down, or the kirk doors falling. A wrecked generator or a town with no lamps does not end it, but nothing then holds the fog.
- **Length:** 4, 5 or 6 nights by the sea's mood. Short beside the rock's 8 to 12; each night is busier.
- **No LAN in Kirkhaven.** The network layer mirrors the rock's particular objects (the camp's searchlights, the rowing boat). Extending it is a job of its own.
- **The ending** closes on the theme the diary set up in Chapter One ("do not let the lights go out"): the Board gives up automating the rock's lamp. "A light kept is a promise."
- **Version 1.0.0**, because the game now has a beginning, a middle and an end. It has not been played through by a person in this state.

## 2026-11-10 (later): the story turned round; villagers; the kraken; the log; v1.1.0

The owner, having seen v1.0.0: the screen is crowded; is the story backwards, should the town come first and the keepers flee to the lighthouse; the town should be about protecting villagers; the end should be a kraken that wrecks the camp and goes for the lighthouse, blinded by the lamp while everyone attacks, then clear blue sky and credits; and cut scenes as pencil sketches in a keeper's log. All of it was taken up. `docs/STORY.md` is the result.

- **The town first.** It was the weaker half as an epilogue; as a first act that is lost, it gives the rock its stakes. The relit-town ending is gone.
- **Flee with the living, not when all are dead.** The owner's first thought was that the keepers flee once every villager has died. Built instead: the town falls on the third night whatever happens, and the number brought to the boat is what matters afterwards. If all died there would be nobody to flee with and nothing gained by playing well.
- **Seven named people, not a crowd.** Each has a trade and brings something each dawn while they live, in the town and on the rock, so a loss costs something that can be felt. They borrow the keepers' models.
- **How they die.** They are safe indoors unless the door is broken (the kirk in the town, a hut on the rock). Out of doors in the dark they are "prey": creatures within 16 m turn aside for them and anything within reach for half a second takes them. No health bars: taken is taken.
- **The evacuation is the town's set piece.** It reuses what was built for the old last night (the fog over the quay) and makes the lamps matter a second way: as the lit road down to the boat.
- **The sea's reason.** The Board's clock on the harbour light. It ties the start to the last line, "a light kept is a promise", and makes keepers the people who would know what to do.
- **No relief boat in the story.** The rock's nights now count down to the kraken ("it comes in N nights"), two nights sooner than the boat would have come. The boat's ending stays for the rock played alone (LAN), so the network code and its tests are untouched.
- **The kraken is rules plus a body.** `Kraken` holds the fight; `KrakenBody` is only looks. Weapons were not changed: they all look for an `Enemy` near where they strike, so the kraken sets `KrakenPart`s about itself (seven across its head, one at the tip of each arm lying ashore) that pass hits on.
- **Blinding.** Only the lighthouse lamp, focused, within its reach, held on the eyes for about a second. Blind for 7.5 s: no slams, arms slack, damage times 2.5, and the beam itself burns it. Then it cannot be blinded for 5 s. Searchlights and the wide beam only slow it. It lies half up the east beach for the lighthouse because from further out the lamp cannot look down steeply enough to reach its eyes with the focused beam.
- **A lamp about to run dry is refuelled before the tower is mended** (below 25 %). Found by the bot runs: a damaged tower blocked refuelling and the lamp went dark mid-fight. True for players too.
- **The survivors fight on the last night.** They stand on the crag behind the tower and loose at it; each is worth damage. The bot run with none of them lost; with five it won. Saving people in the town is therefore worth something at the end.
- **The log's drawings are a shader's.** Nobody here can draw; the stills are the game's scenes through `shaders/sketch.gdshader`. They are files (`art/story/`), so an artist's drawings can replace them one for one.
- **The HUD** quietens itself and has three modes on one key, rather than relying on clicking panels, because the mouse is the player's aim and attack. Click-to-fold works when the mouse is free.
- **Not done:** LAN play for the town or the kraken; a harbour-mouth Eel; distinct models for the villagers; any of the roadmap.
- **The kraken's look (owner, same day).** The owner wondered about a stop-motion sea titan in the manner of 1980s fantasy films, saw a first pass at one, and preferred the octopus. The octopus stays; the titan was dropped and is not in the repository.
- **The credits' music (owner):** "Flower of Scotland" was asked for. It is not traditional: Roy Williamson wrote it in 1967 and it is in copyright, so it is not in the game. The credits play an arrangement of the Skye Boat Song instead (a traditional air, and a song about carrying someone over the sea to an island). One file, `audio/music_credits.ogg`, to replace if a licence is ever had.
- **The end looks up.** The keepers' camera only looks down, so a clear sky could not be seen. When the kraken dies the camera lets go and looks up at the lighthouse against the sky.

## 2026-11-10: Q and E turn the camera; the score stands clear of the sea (v1.1.1)

- **The owner expected Q and E to turn the camera** and did not find Z and C. Q and E
  now turn it (all the way round, playing alone); X still puts it back. To free them,
  Use moved from E to F, the beam from Q to B, and dirty fuel (and the kirk bell) from
  F to G. All can be changed in Settings. The game's text still writes `[E]`, `[Q]` and
  `[F]`: those are tokens for Use, the beam and dirty fuel, and `Settings.keys_in` puts
  today's keys in their place (in two passes, so one key's name is never read as
  another's token).
- **The owner heard no music.** It was playing, but measured in the game's own mix it sat
  5 to 9 dB under the sea and wind. The pieces are 5 to 6 dB louder, the fair-weather
  sea and wind 5 dB quieter (`Audio.WAVES`, `WIND_CALM`), a piece fades in from -28 dB
  and not from silence, and a limiter on the Master bus keeps a loud night from
  clipping. Measured after: the score about 4 dB over the bed by day, level with a
  busy night.
- **The title's turn** is one round in eighty seconds (it was twenty).
- **Recordings may stand in for made sounds:** `res://audio/<key>.ogg` replaces the
  synthesised sound of that key. Only CC0 or public-domain recordings, each listed in
  `docs/SOUND_CREDITS.md`.
- **Twenty recordings went in** (the sea, wind, rain, gulls, bells, horns, shotgun,
  hammer, glass, splash, step, knock, generator), each levelled against the made sound
  it replaces. The fair-weather sea and wind are set at -14 and -19 dB for them. The
  thunder recording was prepared and left out: marked public domain, but uploaded "in
  the name of" its recordist by someone else. Creatures, the kraken and fire stay made
  in code: nothing suitable was found under CC0 or the public domain.

## 2026-11-10: fire that matches the new graphics (pixel fire replaced)

- **The owner's request (2026-11-10):** "fire doesn't match new graphics". With the
  textured streets and houses and real lighting, the blocky orange-white pixel flames
  (see "Pixel fire" above) looked flat, too white and out of place. All the game's fire
  is now smooth fire: the flamer's jet and its billows, burning creatures, and the
  petrol bombs' pools.
- **How it's drawn** (`shaders/fire.gdshader`, replacing `pixel_fire.gdshader`; the
  `PixelFire` helper keeps its name and calls, so nothing else changed):
  - **Shape:** layered value noise rising through each flame warps it sideways into
    licking tongues and eats it away towards the tip, so the flame has a wide, hot foot
    and breaks into flickering tongues above. No two flames match (each has a seed).
  - **Colour by heat:** yellow-white only at the core and base, then yellow, orange and
    deep red at the tips, the cooler parts dimmer, with a thin dark smoke where the
    tongues break up. The billows burn down to smoke as they go.
  - **Glow without a white blob:** unshaded and nearly additive (it adds light, and
    covers what's behind it only a little), so overlapping flames don't pile up into
    white. The hottest parts go a little over 1.0, enough for the glow to bloom them.
    It's blended so the fog dims it with distance like everything else, and no fogged
    rectangle shows round a flame.
  - **No hard edges:** every edge of the quad fades out, and a standing flame fades where
    it meets the ground (proximity fade, from the depth buffer), so there is no line on
    the paving.
  - **Facing:** standing flames turn about the vertical to face the camera and lean back
    by half the camera's pitch, so from the high game camera they aren't squashed short
    but still stand upright on screen. They are drawn a little towards the camera, so a
    burning creature's flames lick up its front and aren't hidden in its body. The jet
    keeps lying along the stream.
- **Cost:** the same quads and particles as before (no new draw calls, particles or
  lights; a pool still has its one small flickering light): a little more noise maths
  per pixel, and one depth read.

## 2026-11-10 (later): what the owner found in v1.1.1 (v1.1.2)

- **Gold patches on the keeper** were the see-through outline (Player.set_outline): its
  shader decides "hidden" from screen depth and counted the keeper's own body as a wall.
  It is now switched on only while a ray from a camera to the keeper's chest or head is
  blocked (layers 1 and 4), or they are under a roof.
- **A helper gives way to a person** (Player.give_way): the lamp, a searchlight, the
  shotgun or the flamer. Another person keeps what they have.
- **The shotgun's recoil** used Player.shove, which knocks a keeper down: it is
  Player.recoil now, a push. Ragdoll end parts (feet, hands, shins, forearms) are heavier
  and damped, and a ragdoll whose parts spin past 150 rad/s (or move past 40 m/s) has its
  spin stopped at once (CharacterRig.BLOWUP_*); it keeps falling.
- **The longbow** is one swept tube (Arsenal._bow_tube) with a drawn string.
- **The shotgun recording** is driven into a soft clipper and limiter (+8 dB on average).


## 2026-11-11: the Escape, a level between the acts (the owner asked for it)

The owner: "a short level where you have to sail to the lighthouse island and creatures
attack your boat so you or the ai either control the boat avoiding sea creature or hit
things off the boat as they climb up. Or shoot them off with a shotgun. Call the level
the escape or something." Built as **the Escape** (`docs/ESCAPE.md`), played between
crossing pages 2 and 3 of the log, after the Mary Ann leaves Kirkhaven's pier.

- **The boat stays put; the world moves.** Keepers are `CharacterBody3D`s walking real
  collision: a moving deck would carry them only as well as Godot's moving platforms do.
  So the deck is a static body at the origin, and the world (rocks, arms, the coast, the
  rock, the sea's and the fog's patterns) goes past. Steering moves her across a channel
  by moving the world sideways. Her model rolls and yaws on top, the deck does not (a few
  centimetres of mismatch at the rail, not seen from the game's camera).
- **Chapter 3.** `Terrain.chapter` and `Run.chapter` are 3, the way Kirkhaven is 2:
  `Terrain`, `KeeperNav` and `CameraDirector` hand over to `EscapeMap`. The scene extends
  `main.gd` like the harbour's, for the HUD, pause, keepers and the game-over card.
- **The bow points to the right of the screen.** The camera only looks north, so a boat
  heading up the screen would see what's ahead foreshortened and late; across the screen
  there is a 16:9 width of warning. "Dod put her head to the north-east" still holds.
- **The wheel uses `Player.in_menu`**, and reads the keeper's own move keys and Use,
  so `player.gd` (which the owner is editing for the HUD's clicks) is not touched. Both
  up/down and left/right steer, so the arrow keys and a stick work without a second map.
- **Dod Wiseman always has the wheel when nobody else does**, not only with the helpers
  off: a helper walking to it would otherwise leave her unsteered. His skill is set lower
  than a helper's (looks 15 m ahead against 21, reacts in 1 s against 0.6, steers up to a
  metre off against 0.6).
- **The arm aims where she will be** and marks it: a red ring on the water, as wide as
  its blow, drawn over the fog. It comes down as her middle comes level. That makes it a
  steering test with warning, not a dice roll, and shooting it while it is up is the
  other answer.
- **One hit knocks a climber off**, of any kind (the owner's "hit things off the boat").
  That makes the computer's keepers very good at it, so they don't see one until it is a
  third of the way up her side, and hesitate a fifth of a second at the rail
  (`HELPER_NOTICE`, `KeeperAI.REPEL_EAGER`); a person isn't slowed. Surges three times a
  crossing put more on her sides than two keepers can reach in time.
- **The light ends it.** At 90 % of the way the rock's light reaches her and they fall
  back, as the lamp keeps them off elsewhere.
- **Foundering is a lost run, but not a lost story.** `Run.end_run` clears the save as
  for any loss; the Escape then writes its save again (chapter 3, with the carry), so
  Continue on the title begins the crossing again with what came off the pier, rather
  than sending the player back to Kirkhaven's first day.
- **The HUD is untouched** (the owner is editing it). Its light card is made invisible
  from outside, the game-over card's two lines reworded after it is shown, and the
  Escape's own card is its own `CanvasLayer`.
- **No jobs list** on the crossing (`Jobs.list()` is empty in chapter 3): the HUD would
  title it "Jobs for the first days". The opening card says what to do instead, and How
  to Play has a page.
- **No new art files or sounds.** The boat is ReliefBoat's model (`escape_fit`: a
  narrower wheelhouse and a clear fore deck); the drowned and the bloated are the
  Smotherer's and the Bloated's models; the arm is a tube built in code; the sounds are
  the existing horn, wave crash, splash, groan and creak. The log's stills are unchanged;
  page 3's words gain a sentence about the crossing.

## 2026-11-11: the boathook swings the way the keeper faces

- **The owner asked** for the boathook to swing in the direction the keeper is facing,
  not at the mouse. A person's keeper now swings the way they face (the way they last
  walked); the bow, the shotgun, the flamer, bombs, flares and the lamp still aim with
  the mouse or the stick. Helpers still swing where their brain aims them (they turn to
  it first).


## 2026-11-11: heavy hits, and each keeper's own knack

The owner asked to "make this game great"; this is the part about how a fight feels and
the keepers being different people.

- **Hit-stop by time scale, kept narrow.** `Feel.hitstop` dips `Engine.time_scale` to
  0.04 rather than pausing animations: one place, and it stops the physics, the ragdolls
  and the particles together, which is what reads. It is made safe instead: it is timed
  in real time (`Time.get_ticks_usec`), so it cannot hang on a slow frame; it puts the
  clock back to 1.0 only if the clock is still at its own 0.04 (anything else that set it
  meanwhile wins); it never stacks or extends, and none starts within 0.12 s of the last;
  and it does nothing unless the clock is at exactly 1.0, so the playtest bots and the
  tour, which run the game fast, never get one. Only a person's blows call it
  (`Enemy.take_damage` checks `not source.ai`), so helpers swinging in a busy fight don't
  make it stutter. Off headless (unless a test sets `force_live`), on a LAN and with
  Settings' hit pause off, as before.
- **The numbers.** No stop under 15 damage (a chip: a weak arrow, a stray pellet or two).
  A solid blow 0.055 s (the boathook), a heavy one 0.075 s (30 damage or more, or a push
  of 2 or more: a full-draw arrow, a point-blank barrel), a kill 0.085 s, a heavy kill
  0.11 s. The shake stays as it was (0.08, 0.16, 0.22).
- **The camera's kick** (`Feel.kick`): the view is pushed up to 0.22 m the way the blow
  travelled (0.45 of that for a blow, 0.75 for a kill, all of it for a heavy one) and
  springs back at 16 a second. It is projected through the camera's own axes, so it is
  right however the free camera is turned. It follows the shake setting: Low scales it by
  0.4, Off turns it off.
- **The flash and the thump.** The pale flash was already there (an additive overlay, so
  it doesn't fight the rig's `tint()` that burning and the Smotherer's light use); a heavy
  blow or a kill holds it 1.6 times as long (0.14 s). Reduce flashing still turns it off.
  A new sound, `thunk` (`Audio._s_thunk`: a 95 to 42 Hz knock, a muffled noise body and a
  soft slap, 0.2 s, levelled with `hit`: both peak alike and their RMS is 0.205 against
  0.215), plays under `hit` on every keeper's blow: -3 dB, 0 dB heavy, +2 dB on a kill.
- **Impact sparks** (`FX.impact`): a quick pale burst and a spit of droplets thrown on
  along the blow, 1.6 times bigger for a heavy one. Drawn on the machine that dealt the
  blow only: `net.gd` replays effects by name and isn't this change's to edit, so a LAN
  client sees the existing spray but not the sparks.
- **The shove** (`Player.hit_push`, set by the weapon for the blow and put back after):
  1 for the boathook (Callum 1.6), an arrow 0.4 to 2.6 by the square of its draw (read
  from its damage in `Arsenal.strike`, so `arrow.gd` is unchanged), a barrel 1.2, or 3.0
  if any pellet hit within 3.5 m, times the share of the pellets that found that creature
  (x1.6, between 0.25 and 1). Past 1, a creature still on its feet slides back 2.2 m/s per
  unit over 1, divided by its mass (Squid 0.8, Bloated 2, Crab 5: a full-draw arrow drives
  a Squid about a metre and a Crab a few centimetres), capped at 6 m/s. A push of 2 or
  more wears the footing down twice, so it usually floors a light creature, and the
  knock-down's impulse grows with it (up to 2x). Without a rig the old knockback is scaled
  by the push.
- **Kills fling the body.** The corpse's ragdoll impulse was straight up (20); a kill by a
  blow now sends it along the blow and up, (0.8 + 1.2 x push) along and (0.8 + 0.4 x push)
  up, times the rig's mass and 6: about 7 m/s on the chest for a boathook kill, 16 for a
  point-blank barrel, under `CharacterRig.BLOWUP_SPEED` (40), and `MAX_SPEED` (7) still
  caps every bone each step. Kills by fire, poison or a fall go up as before.
- **The swing:** a person's swing still goes the way the keeper faces; it now steps into
  the blow, 2.2 m/s fading at the keeper's push decay (about a quarter of a metre, kept on
  the island by the usual clamp).
- **Each keeper's knack** goes with the slot (`Players.PERKS`, `Players.perk(slot, key)`),
  whoever plays it, a person or a helper, because the story's keepers are people with
  their trades (docs/STORY.md) and helpers are those keepers too. Keepers run on the host,
  so the host computes every knack. Callum, the old hand: boathook x1.35 (27), shove 1.6,
  and an outward blow on the ledge needs only a dot of 0.14 (0.35 / 2.5) to put a creature
  over. Hamish, the shot: 10 pellets in 18 degrees (9 in 24), bow draw x1.25 (0.64 s).
  Mairi, the mechanic: hammer jobs and pours x1.4 quicker (`Player.work_speed`; the
  clips are sped to match), and a mend that costs more than one thing costs a driftwood
  less (`Players.mend_cost`, applied in `Structure.interact`). No mend costs more than one
  driftwood, so "one less driftwood where it costs more than one" is read as "where it
  costs more than one thing": the lighthouse then takes only the scrap and the garden only
  the kelp; a one-driftwood mend is unchanged. Ewan, the young one: x1.15 on foot (walk
  and sprint), sprint x1.4 long (4.2 s) and x0.6 rest (1.2 s), x0.65 time lying after a
  knock-down. `Players.MAX` is still 3, so Ewan's knack waits for a run he can be in; the
  title and How to Play show the knacks of the slots that can play.
- **Where they're shown:** the title's keeper lines ("P1 Callum (hits hardest with the
  hook) — Keyboard + mouse") and a line each on How to Play's Together page. Not on the
  HUD card (the HUD is being edited elsewhere).
- **Known edges:** the prompts and `work_kind()` still check the full mend cost, so Mairi
  with only a scrap can't start the lighthouse mend she could pay for; the message on
  finishing says "a driftwood saved". Tests that assert the hook's damage use slot 0
  (Callum) now hitting 27.

## 2026-11-11: the rock's days and nights differ; the seven ask; a shorter Act Two; ratings and unlocks

The owner asked to "make this game great"; this part, approved by them, is about Act Two.

- **A shorter, fuller Act Two.** The story's rock is `Rescue.STORY_NIGHTS` = 6, 7, 8 (calm, angry, raging), set outright rather than "the boat's count less two" (which was 6, 8, 10): the angry sea loses a night, the raging two. The kraken still comes on the last (`Rescue.is_last_night`), its table still surges. `StoryRock.DIARY_NIGHTS_LEFT` stays 3, so the diary is read after night 3, 4 or 5, leaving three days to arm. The rock alone (LAN, the old tests) keeps 8, 10, 12.
- **Day events and special nights only in the story** (`RockDays`, made beside `StoryRock`). The story is never played on a LAN (`Run.story` is forced false online), so all of it is local and host-side by construction, and the LAN code is untouched. The stores it puts out are ordinary `ScavengePoint`s (`once`), so a helper keeper gathers them too. Old modes (the rock alone) play as before.
- **One event a day, from a seeded pool, never twice running.** The draw is `hash([Run.weather_seed, day, ...])`, so a Continue gets the same day. Day 1 draws only from three gentle ones while the jobs list is up. A long clear day never comes before a fog night (it would contradict the sign).
- **No card at the start of the day** (the owner dislikes big pop-ups): the event, the night's sign and a request are three `Events.message` lines, 0.6 s, 5.5 s and 10 s into the day, and a small two-line note at the top centre of the screen keeps what matters (`scenes/ui/day_note.gd`; hidden with the HUD off). The HUD itself is not touched apart from the dawn report's last line and the game-over card's tally.
- **Markers are built in code:** a bobbing gold cone and a Label3D with the place's name; no new art. A wreck's keel and ribs and a cave's slabs are boxes.
- **Special nights reshape the table rather than replace it** (`Spawner.special_rows`), so the night's length, the holm raids, the anger and people scaling all still apply. The storm and fog nights set `Run.weather_for`/`weather_kind` at the day's start, before anything asks for tonight's weather. A big night every third night (so never more than two on the rock, and never the kraken's).
- **Requests are one at a time, for one day**, so an undone one never blocks the others and stays optional; a lapsed one can be asked again. Seven people on a six-night rock: a done request lets the next ask 15 s later, so all seven can be asked. Rewards that hold use `Run.favours` (saved), read where the gift is given (`Villagers.dawn_gifts`, `dusk_dressings`). Nurse Buchan's reward is dressings at dusk (+30) rather than more max health, because the cottage's meals cap `max_hp_bonus` and would take it away. Sandy Coull's is the governor research (the owner's suggestion); if it is already done, he fills the generator instead. Mr Baird's (the sea's anger -2) is hidden like the anger itself; the line says "the sea is quieter".
- **Grief** is a line in the next dawn's log from one of the living, chosen by the lost one's place in the roster, so it isn't always the same speaker.
- **The dawn rating is for every rock run**, LAN included (the host writes the dawn report and relays it): three plain measures a player can see (the light, the souls, the holding), not a hidden score. Creatures burned and killed are already the log's first line, so the stars don't repeat them. The total is saved with the run (`Run.stars`, `star_nights`) for Continue.
- **Unlocks are modest and live in the profile** (`SaveSys.UNLOCKS`, `unlocked`, `choice`/`set_choice`): angry gives the keeper's oilskin (a tint through `CharacterRig.tint` on the keepers people play, on the rock only: the town and the Escape build their keepers in their own `begin_run`), raging gives Hard Light (lamp burn x1.25 on the rock, a fourth star for a night the light never went out). Only a story finish unlocks (`finish_chapter(1)` with `Run.story`); the boat's ending does not. No starting-stores bonus, to keep it modest.
- **The story's wireless at dusk** had the relief-boat run's lines (the relief "on schedule", Kirkhaven going dark night by night, and on the last night the *Mary Ann* "off your landing at dawn"), which contradict the story on the rock. It now has its own (`NightEvents.WIRELESS_STORY`): Kirkhaven silent, the Board's engineers asking who tends the rock, the counting voice, and on the kraken's night only the sea.
- **Stars** are U+2605/U+2606; neither font has them, so they come from the system fallback, as the HUD's fold arrows (▾) already do. If they show as boxes on a machine, swap `NightRating.FULL`/`EMPTY`.

## 2026-11-11: the kraken in three stages

- **The owner asked to "make this game great"; this part, which they approved: give the kraken stages**, each where a different weapon or action shines, instead of one long fight at the lighthouse. The octopus's look is kept (`KrakenBody` only gained moves: `recoil`, `set_wound`, `rear`, and a longer lie after a slam). The rules are in `docs/DESIGN.md`, "The kraken: three stages".
- **Stage 1, the camp: fire and light drive its arms back.** One arm over the wire at a time, with a longer wind-up (1.6 s) so there is time to answer it. The flamer or a petrol bomb on an arm makes it recoil and burn; two good arrows sting it back; a searchlight held on it 0.8 s does it too. That made the camp's searchlights and generator matter: the helper up a tower already holds its light on the nearest creature, and the arms now count (`KrakenPart.light_probe_points` gives an arm's points in stage 1 only, so the lighthouse's lamp is still only for its eyes later). The camp falls in the end; what still stands is reported when it leaves ("3 of the camp's buildings still stand.") and on the last card. Not done: the survivors running from the camp, because the story already has them on the crag with the keepers from the last dusk. Its blows over the wire are for the huts: it only goes for a keeper there once nothing of the camp is in reach, and a keeper caught by one takes 20, not 32 (the computer's camp keeper was going down there in every run and lying out of reach for the rest of the night).
- **Stage 2, the crossing: cutting pays.** It comes round slowly (1.35 m/s, about 27 s), and an arm that comes down on land lies 4.5 s with a pale glowing weal (the tell, with a one-time line). Cut, it costs 300 (not 110), stalls it 3 s, slows it a fifth for the rest of the way, and the arm stays gone until the light. A slower crossing is not a longer fight: the damage shortens the light.
- **Stage 3, the light: it learns.** Blindings shorten (8 s, x0.88 each, never under 4 s). Between them it grips the tower: 13 s of sight and an arm goes up; unless it is blinded within 4 s of looking back at the lamp (the grip waits out its turned head, or it could never be stopped) it shakes the tower (14) and throws the lamp's keeper out of the lamp room. At 30% it rears its whole body out of the sea for 10 s: no blows, no blinding, every hit x2.5.
- **While its head is turned after a blinding its eyes can't be found** (`eye_points` empty). The lamp could not blind it then anyway; the change is that a helper on the lamp drops to the wide beam instead of burning focused oil at nothing. Without it the computer's keepers ran the lamp dry at the light in most runs.
- **Strength and the sea.** `BASE_HP` 5600 to 4800 (the camp and the crossing now take some of it); the sea's creature multiplier counts a third on the kraken (raging 1.12, not 1.35), because a raging sea's blows already land 1.3x on the keepers and the lamp's oil, not the kraken's strength, is what ends the computer's losses. BLIND_MULT 2.5 to 3, the beam on a blind eye 22 to 34 a second.
- **Once it is dying the night is won**: `StoryRock` turns `Run.active` off on its "dying" phase. A run was lost with the kraken at 0%, the lamp guttering out during its 7 s death.
- **KeeperAI, one small change** (`_kraken_at_light`, its own function, used in `_decide`): from the crossing on, the camp's helper goes to the light like the others, rather than patrolling a fallen camp out of reach. Stage 1 behaviour is untouched.
- **A bar across the top** (`scenes/enemies/kraken_bar.gd`, its own `CanvasLayer`; `hud.gd` untouched): the name of the stage it is in (all three, until 2.2.0: two of them were always dark letters on a dark sea), its strength, and a line while it is blind, has an arm up the tower or rears. It hides with the HUD off. The music already steps up to the finale at the last dusk; there is no further piece to step to, so each stage gets a roar and a line instead.
- **Balance** (`tools/playtest_kraken.gd`, which now prints when each stage began and how each went; the computer's three keepers, 5 of the seven, speed 5, the playtest's arsenal; game seconds from its rising): angry, 6 won and 2 lost of 8; won in 187 to 241 s (3.1 to 4.0 min), the camp about 48 s, the crossing 26 to 39 s, the light 99 to 160 s; losses were the lamp going dark with it at 24% and 31%. Raging, 4 won and 3 lost of 7 (an eighth did not finish in time on a loaded machine and was stopped); won in 150 to 215 s; losses the lamp dark with it at 12%, 13% and 14% (in one, both other keepers were down by the crossing). Before: about 2.5 min at the light. The computer's keepers never throw petrol bombs or use the flamer and rarely fire the shotgun (the store's 6 bombs and 16 cartridges come back untouched), so a person fighting with fire and cutting in the crossing should find it shorter; whether it is too easy for a person is for the owner's playtest.

## 2026-12-25: effects that hold up from the ground

The game was made to be seen from overhead; the third- and first-person views, and the new trailer's cameras, showed effects that only worked from there.

- **A lamp's beam is worked out, not modelled** (`shaders/beam.gdshader`, `Look.beam`, `Look.beam_shape`): each line of sight adds up the light it passes through inside the cone, up to whatever is solid, with drifting mist in it and lit rain in a storm. A cone of see-through walls looked right from above and like a wall from inside it. One shader does every lamp: the lighthouse, the camp's searchlights, the Escape, Hold the Town and the fishing evening. It reads the depth picture, so multisampling stays off (see the note on FXAA).
- **Slime, water and sparks are cards laid along their flight** (`flying_wet`, `flying_spark`), stretched by their speed, rather than balls; scraps are torn shapes (`gob`). `FX.flying` makes them.
- **Burning shows on the skin.** The horde comes apart in patches with ember edges (`mob.gdshader`); the story's creatures char, with the fire in the cracks, and stay scorched after (`charred.gdshader`, `CharacterRig.burn`), instead of turning flat orange.
- **Eyes shrink close to** (`glint`, `mob_eye`): from far off they are as big as they have to be to be seen, from the ground they are eyes.
- **Marks that help from overhead are left out from the ground**: the red shapes of creatures behind houses and a hidden keeper's outline go by how steeply that view's own camera looks down, so each half of a split screen is right.
- **The kraken's wound is in its skin** (`kraken_arm.gdshader`): a gash that beats, with a green glow over it, where there was a white ball. It shows, and is struck, a little in from the tip rather than at it, because the tip is no thicker than a wrist.
- **A body about to burst is lit from inside** (`swollen.gdshaderinc`, `CharacterRig.swell`): thin green skin with the veins standing out in it, brightest at the belly, beating faster as it goes; red and charred if it's the light that's doing it. The whole body used to go white.
- **A squid's ink is ink** (`InkCloud`): a low black bank that rolls while it lasts and leaves the stone wet with it, where there was a see-through ball.
- **The sun and the moon lie on the water in pieces** (`sea.gdshader`'s `light()`): a soft sheen, and in it the ripples that happen to face the light, at whatever size can be made out from there. The fishing evening's sun no longer burns a hole in the picture.
- **A beam seen from overhead leaves out what's near the lens**, so a wide one sweeping under the camera isn't a veil over everything.
- **The jobs list shows the next three**, with a count of the rest; opened by hand it shows them all. A ring on the ground says which keeper is yours when the others are the computer's.
- **The kick lands when the boot does**: the blow comes 0.09 s into the clip rather than on the key.

## 2026-12-25: people in real clothes

The owner's note on the characters was that they looked generated, that bits stuck through, and that they should be nearer the concept sheet. All sixteen were made again (`art/README.md`, "The people").

- **Realistic, and mid-poly; not cel-shaded.** The owner considered cel shading and turned it down. Cloth is cut and folded as cloth, heads come from the landmarks of a real one, and what's too fine for the triangles (knit, seams, creases) is baked into a normal map from the fine model.
- **The seven of Kirkhaven and Dod Wiseman have bodies of their own** (`folk_*.glb`), not keepers repainted. Each is told from the rest from overhead by one or two big shapes of colour, and from a shoulder's height by a face.
- **A gansey is a body, not a tint** (`gansey_*_keeper.glb`): the same person with the coat off. `Outfits.dress` puts its mesh on the keeper's rig, so it keeps their clips; the pack's straps and the quiver's are fitted to it as they are to the coat.
- **Hands go where hands go on a gun.** With arms of a real length the left hand fell short of the Sten's barrel and the harpoon gun's fore-end and closed on whatever was behind them. The keeper turns further side-on instead of the arm being stretched.

## 2026-12-25: the dead, sculpted

Beside people in real clothes the creatures looked like toys. All eight were made again (`art/README.md`, "The creatures: sculpted, then painted").

- **The same skeletons, clips and markers**, so nothing in the game had to change to load them: a new body on the old bones.
- **Wetness is a picture.** Skin, slime, wool and weed catch the light differently, so each creature has a roughness map; `mob.gdshader`, which draws the horde, uses it and the normal map too.
- **The Eel is one line it runs along.** Up the beach, round the tower and out along its neck, every part of it follows the way the head went, and it leaves the same way backwards, instead of a tube that jumped from one pose to the next. Its body is drawn in the vertex shader from nineteen points, in a skin that tiles.
- **Dark things are lifted a little in the dark.** The crab is drawn 1.7 times lighter than it's painted (`CharacterRig.lift`): true to its picture it was a black shape at night, and it is the one creature with a weak side to find.
- **The old builders are gone** from `build_characters.py`; it holds only what the three builders share.

## 2026-12-25: light on things, not over them

Filming the game showed up effects that were laid over the picture instead of happening in it.

- **Lightning lights the sky and what's under it.** The kraken's coming was lit by a grey veil across the screen. `Weather.flash_on` puts the light on the cloud and the sea and `KrakenCine` puts it on the kraken; the veil that's left is a tenth of what it was. The cut scenes keep to Reduced flashing now, as the rest did.
- **A blow lights what it hits by how hard it was to it** (`Swarm.lit_by`), with the skin still showing. Under a Sten a crab was a flat white cut-out from end to end, and stayed one all through the choice of a knack.
- **Burnt skin is plates with fire in the splits** (`burnt.gdshaderinc`, for the story's creatures and the horde alike), not bright lines along the noise.
- **Fog has no edge.** Each sheet of the bank runs 1800 m, evens out far off, and fades when it is seen edge-on, where it drew a dark ruled line along the horizon.
- **A petrol bomb in the story is a fireball** (`FX.fireball`): flame that burns down to smoke, scraps, a light that goes out. It was a burst of see-through balls.
- **A soft dark along the top of Hold the Town's screen**: the wave and the seven were lost against the shops' white signs.

## 2026-12-25: the films

- **Everything on the store page is the game, filmed by script** (`tools/trailer/README.md`): a gameplay film through the game's own cameras, a vertical one for TikTok and the like, the short trailer, the GIFs and the stills all come from the same staged shots, so they can be made again whenever the game's looks change.
- **The takes are staged; what happens in them isn't.** The fights are played by the bot that tests the balance, in waves the game would send, with a crowd brought nearer than a wave might happen to have it at that moment. Nothing is shown that a player can't do or see.
- **They end on the thumbnail come alive** (it was the page's cover too, then): its own scene, filmed at 180 frames a second and played at a sixth of the speed, with the name over it in the key art's lettering (`make_art.py` makes both).

## 2026-12-25: seen by filming it

What a player would have had to put up with, found by looking hard at the footage.

- **The harbour light in Hold the Town kills a crowd from one side to the other.** What's outside the pool but touched by a burst goes on a fuse (`HordeLight.FUSE`), a few hundredths apart, and what the light is on isn't burnt as well: with both, everything in it died on the same frame. It is the crew's best moment and it was over before it could be seen.
- **The red shape through a wall is for walls** (`mob_hidden.gdshader`): only behind something over 2.5 m tall. Creatures showed through each other and a crowd was a mass of pink.
- **A keeper's ring has a dark edge and is drawn over what lies on the ground** (`ring.gdshader`): gold on yellow slime couldn't be found. In Hold the Town it has a point on it, the way they're aiming.
- **Slime stops where the ground does** (`slime.gdshader` looks at what's under it): pools near the quay's edge ran out over the water.
- **One small pointer, not a sign** (`Look.pointer`): the Escape had an exclamation mark a metre high over every climber, and seven names on top of each other over people sitting in a huddle.
- **Tab turns the piece while building and does nothing else.** It changed the gun too.
- **The hint about folding the HUD is on the pause menu.** The wheel, the oars and the lamp count as having the mouse free, and it hung there all the way through the Escape.
- **The Windows .exe's icon, name and version are put in by `tools/brand_exe.py`**, after the export: Godot can only do it on Windows or through Wine.
- **Rain is drawn as rain** (`rain.gdshader`): a thin soft streak along each drop's fall, never thinner on the screen than a line, that shines in a street lamp's light or a gun's. It was little boxes, and one near the lens was a grey slab across the picture. The streaks on the screen itself (the vignette in `atmosphere.gd`) are soft at their edges too.
- **A hurt keeper flashes the same in both modes** (`struck.gdshader`): red all over from overhead, along the edges from the ground, dying away. In Hold the Town the coat was multiplied by red, which made a navy one black.
- **The kraken's night is always a storm** (`Weather.krakens_night()`), whatever the glass would have rolled: the lightning is half of what it looks like. The films set the kind of night as well as the rain (`phase()` in `trailer_director.gd`), so the storm's sky and light are in them: they had rain out of a starry sky.
- **Squalls and storms have a moon of their own through the cloud** (`WEATHER_LIGHT` in `main.gd`): without one the whole rock was one saturated navy. A storm's wind also thins the mist on the ground (`atmosphere.gd`); the fog bank out at sea is as thick as ever.
- **The kraken's flinch when it's hit is a dim light that dies away**, not its whole body white for a moment.
- **The Escape is a squall's night** (`escape.gd` sets the kind): it had the clear night's light with none of its stars, blue all over. The great arm's mark is a whirlpool (`swirl.gdshader`), as wide as the blow, that turns red as it comes up: from the deck the old ring was a plastic hoop.
- **The kraken and the lighthouse are kept in one picture** (`camera_director.gd`) for the last fight, whoever is where, and its skin is lit to be told from the sea it's in from that high up.
- **The rock's lamp doesn't fall off with distance** (`lamp.gd`): its strength is the same where it lands as where it leaves, wide or drawn in, and where it lands a decal lays the lens's rings on the ground. The creatures are on a render layer of their own (`Enemy.LAYER`) that the decal leaves out: they stand out against the pool instead of being bleached by it, and what smokes off them in it is thin and dark. It was dimmer than the moon where it mattered. The flatter the beam comes in the longer the pool lies, so the slab it's thrown on is as deep as the slant needs, and the pool is all of what the beam burns.
- **Effects want a place in the world's frame** (`FX`). The Escape is the one place where the world moves past instead of the boat moving: what is in the group `FX.SCROLLS` is what moves, and what's thrown up goes with it. A place in the moving sea's own frame was handed over instead, and every splash out there played well astern of the boat.
- **Big water is a picture of water** (`build_whitewater.py`, `white_water.gdshader`): gouts thrown up whole that tear into strings, then drops, as a threshold climbs through them. It takes light from any side, because spray does; it's grey by moonlight and gold by a lamp. A blow that lands across the deck throws it up at the boat's side, so the fight still shows.
- **A plume is many puffs run together** (`FX.funnel_smoke`): few and large, they were lumps hanging in the sky as soon as the boat was under way.
- **The carried are folded over a shoulder** (`HordeFolk._show_carried`): on these rigs hips and shoulders bend forward the minus way and knees back the plus. The hips had been bent backwards.
- **Slime on the glass is a lens** (`lens_slime.gdshader`): it reads the picture under it blurred and bent, loses light the way coloured glass does (the deeper, the more of it but its own colour goes), and gathers it along its lower lip. A flat tint with an edge was clip art. It takes its light from what's behind it, so it's dim in the dark.
- **A long body carries its "up" along with it** (`Eel._ups`, sent to `eel_body.gdshader`). Worked out afresh at each point from the sky, it swapped sides wherever the neck turned through the vertical, and the skin wrung itself round. On the inside of a tight bend the rings are drawn in so that they don't pass through each other. Its fin is dark and has no shine: lit like the skin it was a white rag.
- **An arm that stands in the sea makes its own froth** (`sea_arm.gdshader`, given the water's height at its foot): the line where a solid goes into the water is what gives a model away.
- **What's looked at from overhead is looked at from overhead.** The street lamps' heads were blue slabs in almost every frame of Hold the Town; from the ground nobody would have noticed.
- **Furniture isn't walls** (`HarbourMap.furniture` beside `extra_solids` and `hulls`). What stands on the quay stops whoever walks into it and the camera's ball, and the paths go round it, but a shot goes over a bench and so does whatever has been kicked. `HarbourProps.firm` makes one box for a prop from the shapes its builder left on it.
- **The horde may go anywhere a keeper can be got at from** (`HordeField`): nearer to walls than the paths of the story, and down the closes. And whatever is cut off from the kirk by what stands about is closed to it altogether (`Horde._close_solids`): it isn't a place they come ashore at, so nothing is penned in there with the wave never over. `tests/slice_solid.gd` goes over the whole town for both.
- **The moon in a puddle is an eighth of the moon** (`wet_stone.gdshader` has a `light()` of its own for it). A directional light's `light_specular` does nothing in this engine; lamps and fires are left as they were, they're what the wet street is for.
- **A conversation is framed, not cut to** (`EyeView`): the shoulder camera comes in, lower and to the side, and turns to the person until the player moves it. The seven turn their heads to whoever is near and their bodies to whoever is close (`Villager`).
- **Fog is drawn before everything else that's see-through** (`FogBank.BEHIND`, a sorting offset on its sheets and on Atmosphere's). A sheet of fog is a kilometre across and has one place in the queue, so half the time it was painted over flames and spray that stood in front of it. What's solid still comes out of it as it should: only the see-through is put in order by hand.
- **The overhead view leans over the houses** (`HordeCam.among`): the further in among them a keeper is, the steeper it looks. Cutting the roofs away was the other way to do it, and it makes a doll's house of the town.
- **A pad's A and B are given to the menus in code** (`InputSetup`): this Godot binds the d-pad and the stick to moving about in them, and nothing to pressing. `tests/slice_pad.gd` goes from the title to a game and back with a pad and nothing else.

## 2026-12-26: the kraken's coming and its end

- **It's shown late, and its face last** (`KrakenCine`; the shots are in `docs/CUTSCENES.md`). One long shot of it coming up gave everything away in its first second, from too far off to be frightening.
- **The fog draws off from it** (`Kraken.fog_hole`, in the group `fog_lights` with the lamps). It came up inside the bank and was a grey shape in grey. The bank goes on while the world is held, or there'd be no hole till after.
- **The searchlights turn on it**, on nothing at first: that is what they're there for, and they were still sweeping the grass behind it.
- **In the last shot the camp's lamps are on its face** (`KrakenCine.LAMPLIGHT`): they're just behind the lens, but far too small to reach, and with the sky's light only on its back its face was black round two bright eyes. The light touches nothing else: for those seconds it's on a render layer of its own.
- **The lamp burns on after it** (`StoryRock.LAMP_OUT`). It went out the moment the kraken died, in the dark, before the day it had been kept for.
- **No part of its skin wears another's paint.** Its picture is baked and its normal map is in the model's own space, so where the unwrapped skin lay over itself two places shared one, and wrong triangles of light sat on its brow. `unwrap()` in `build_kraken.py` finds every fold and cuts it out into a piece of its own.
- **Its weed hangs down, whichever way it holds its head** (`kraken_head.gdshader`). The second UV says how far each point stirs and how many metres of the strap hang free. Turned with the head, they stuck out like blades when it reared.
- **The web between its arms wears the arms' own hide** (`kraken_web.gdshader`) and is lifted only between them; raised at the arms as well, it came out through them. Before the face it's cut high and doesn't run out along the arms: a strap on each was all there was of it there.
- **The camp's lamps hang from the fence's posts** (`Camp._post_runs`, which puts up the fence as well). The cable had a spacing of its own, and peaked where nothing held it.
- **A script error fails the full test run** (`tests/run_all.sh`). An error ends the function it's in and nothing else, so a test that tripped over one went on without the rest of its checks and said it had passed.

## 2026-12-26: out of the sea, slowly, and solid (2.2.1)

- **Everything comes out of the sea, and the sea says so first** (`Churn`, `Terrain.deep_by`, `HordeField.edges`). In the first films they rose out of the paving. Now each part of the game puts them in water deep enough to hide them and has them wade or climb out, and the water over them boils for a second or two before. Tests hold it: `slice_arrive`, `slice_tide`, `slice_ways`.
- **The horde walks.** They come up a whole front at a time in ranks, at a walk, a rank every couple of seconds, and what frightens is that it doesn't stop. The pace Hold the Town had is a mode of its own, the frenzy (`HordeGame.frenzy`, chosen on its card and by whoever is host).
- **Nobody stands in anybody** (`Swarm._press`, `Elbows`). In a crowd each one waits for whoever is ahead, and whoever has the less far to go has right of way: with no rule for that, two who met in a close stood and looked at each other. One that's got nowhere for twenty-four seconds goes back to the sea and comes up again somewhere else, so that no wave can hang on it.
- **Joints stop where joints stop** (`Limp`). A body that came apart as it fell, with one hand hung up on something, wound itself round like a propeller.
- **A blow moves whoever it hits** (`Swarm.shove`, `Enemy._slide`), the heavier the less. The feel of a gun is in what it does to them.
- **Slime is a picture of slime** (`build_gush.py`, `gush.gdshader`), as big water is one of water: thick gobs that neck, string out and come apart as they fly, few of them and quick, thrown outward from the wound. A hundred thin drops from one point stood out of it like a tuft of grass; sheets of it hanging where a body had stood, leaf green with red lumps in, were a hedge with roses. It's the yellow of bile now, and the lumps are the brown of liver.
- **It stays where it lands, in the story too** (`FX.pool`): a decal laid to the slope, for a minute or so, and not on the sea or on the boat. A fight on the rock used to leave the stones as clean as it found them.
- **What's kicked or blasted meets the boats** (`Swarm._boat_at`, `_off_boat`): thrown back off her side, or down on her deck and over the rail. They went through her into the harbour.
- **A fire is one fire** (`PixelFire.bed`, `fire.gdshader`): fuel burning on the ground, and out of it a dozen or so standing, each with its own pace and lean and two or three tongues of its own. One cone each, all alike and flat-footed, stood about like a row of tents. It takes hold and dies down; it used to be there, and then not.
- **Only so much slime hangs in the air** (`HordeGore._share`): two deaths' worth, and the ones that die after that in the same half second throw up less and leave as much on the ground. Thirty at once made a hedge across the quay with the next rank hidden behind it. What the light kills goes off mostly as steam, pools go dull in a dozen seconds, and the glass is only slimed for a view that's down there with them.
- **Grass is blades, not cards** (`Look.grass_tuft_mesh`, `grass.gdshader`): twelve to a tuft, a finger wide, bending over. The shader widens them with distance, because the tuft they replace had been made for a camera twenty metres up and looked like a row of swords from the ground.

## 2026-12-27: nothing jumps (2.2.2)

- **The jank was a hundred small things that lasted a sixtieth of a second each.** The eye doesn't catch them one by one, so the game plays itself and measures every head, hand and knee on every frame (`tools/scan_jumps.gd`). `tests/slice_smooth.gd` holds the worst of them.
- **What's seen goes on from what's seen.** When one clip, fall or grip hands over to the next, the next starts from the pose on the screen, whatever the sums say it ought to be (`Swarm._go_over`, `CharacterRig._shots` and `_ease_arm`, `Limp.moved`). An AnimationPlayer's own blend can't be left to it: a third clip gets whatever weight the first two let go of, the blend runs at the clip's own speed (one shot back down a wall is all but stopped), and after `stop()` there isn't one.
- **A body turns at a body's pace** (`Player.COMES_ABOUT`, `Enemy.REEL_TURN`, `Swarm.FACES`). Where a keeper aims changes at once, as it must; what's drawn comes round to it.
- **Struck from behind, they pitch forward** (`stagger_fwd`). With one reaction for every blow they spun about to be knocked backwards.
- **A gun's kick is in the body** (`Carry.JOLTS`), not in a clip: the clip had hold of the free arm too, and it flapped at every shot.
- **A limb bends about one hinge right through a clip** (`Skel.limb`, used by `animate.py` and `keeper_clips.py`). Solved toward a point, a knee swaps sides the moment the leg points at it. A tool that swings past the upright is aimed `overhead`. No limb is pulled out quite straight (`soft`): letting go of the last two degrees bends a knee by forty.
- **Round what's in the way, by feel** (`Skirt`). The rock's paths go by markers set out by hand, and what has been put down since isn't on them. Whoever is walking keeps to the side they chose, and gives it up only if the other is shorter.
- **A path begins and ends at whatever markers are in plain sight** (`KeeperNav.route`), not at the nearest: the nearest to a hut's back wall is its door, and a villager went to it and back all evening. The town's map looks at what really stands in the street, lamp posts and all (`HarbourMap.look_about`).
- **A keeper has a rounded foot and takes a low step** (`Player._step_up`). Flat-footed, they stopped dead on creases in the ground too small to see, and where the bridge meets the holm.
- **Knocked flat, a keeper drops what they're holding** (`Dropped`), and has it again as they get up. A boathook in a limp fist stood straight up out of them.
- **A limp body is stopped by what's between it and where it's going, not by what a hand was already through** (`Limp._find_through`). A hand that's in a wall or over a rail as its owner goes limp was caught there, and the body hung from it and shook. What's under the hips always holds. Off the side of the boat nothing does (`CharacterRig.fall_clear`): it's going in the sea.
- **They get up where there's room, on the ground that's there** (`Enemy._room_at`, `Player._room_at`, `CharacterRig.stood_on`). A get-up clip says where they'll stand, and that could be in a wall, in a keeper or up to the shins in the slope. A creature turns solid again only when nobody is standing in it.
- **A blow ends whatever they were in the middle of** (`Player._end_vault`, `go_down`). Knocked off a fence or a ladder, they'd got up and gone back to finish climbing it.
- **The sea has a keeper for a moment, and throws them back** (`Player.UNDER`). Knocked off the edge they were stood on top of it again a frame after they went under.
- **A creature stops at a keeper, and only the keeper presses** (`Enemy._not_into_them`). Two moving bodies that press on each other shake for as long as they do it.
- **Nobody steers by one square of a grid** (`HordeField.squeeze`, `route`, `HarbourMap._straighten`). The crowd swung to and fro across the line between two squares; a villager made for a corner that was open on the story's map of the town and shut on the fast game's, and went at it and back for good. A corner is done with only when the next is in sight.
- **A helper finishes what they've begun.** They keep to the light they set out for (`KEEPS_TO`), leave it for somebody down, walk beside the one they're bringing home, and stay put once they're there (`STAYS_PUT`) but always set off for somewhere new.
- **Nobody goes at full pace on the first frame** (`Player.GETS_GOING`, `Swarm.GETS_GOING`), and their legs go as fast as they're really getting on: pressed against a wall, a keeper doesn't run on the spot.
- **The other machines are told what a creature's doing, not only where it is** (`Enemy.net_snap`: the clip and its speed). A Bloated swelled and a crab raised its claw on the host's screen alone, and there was nothing to dodge on the others'.
- **The view over the shoulder feels for room from over the middle of the keeper** (`EyeView.place`), and roofs, signs and hauled-up boats have shapes that only it feels (`Geo.OVERHEAD`). From out at the shoulder it went straight through a wall that was close on their right.
- **Whoever is behind a house is a cool, clear shape with a bright rim in their own colour.** Drawn in their own clothes they stood on the slates. The roof lifts as they come to a door that the house hides from the camera.
- **What leaves, leaves slowly.** The fog creeps back where a lamp has gone out (`FogBank.CREEPS_IN`), fires leap up and die down, smoke goes on while the world is held for the kraken. Each of them was there in one frame and gone in the next.
- **A thing in the sea has to be water first.** Where the great arm will strike is a whirlpool made of the sea's own foam, broken water is heaped foam with the dark showing through, and the arm breaks it white only where it stands up out of it. A red disc, slabs of white and a long white feather were what they were before. The glow round what's adrift on the crossing is the sea's own too (`fires` in `escape_sea.gdshader`): laid over the water as a flat ring, it was cut off in a line by every wave.
- **What's done once ends as the creature stands** (`as_it_stands` in `animate.py`). A blow, a stagger and getting up each ended in a tidy stance of its own, and the creature stood in that until its next clip: with its hands on its hips after a blow. They end in its slump now, and in the fast game it sways there (`Swarm`, RECOVER).
- **Slime on the glass is thrown there, and runs** (`make_lens_splats.py`, `lens_slime.gdshader`): gouts of it going one way, a spray of drops, a film that joins them up, and a bead or two that run down from the heaviest. Each splat was one small clean-edged lump, and from behind a keeper it was a thing hanging in the street. It's twice the size now, and softer.
- **What breaks is seen breaking** (`HordeWreck.give_way`). A barricade gives way into boards, splinters and dust that go the way it was struck (`Built.struck`). It was a wall in one frame and nine boards in the next.
- **Nothing the game writes leans on the computer's own fonts** (`Fonts.get_font`, `fonts/SeaMarks.ttf`, drawn by `tools/make_marks_font.py`). The arrows in the menus, the stars, the ticks and the endless sign aren't in either typeface, and came from whatever the machine had: nothing at all, under Wine, but empty boxes. `tests/slice_access.gd` reads every script and fails if a sign turns up that the game's own fonts haven't got.
- **The Windows build can be tried without Windows.** On Ubuntu: `apt-get install --no-install-recommends wine wine64 wine64-preloader`, make sure `/run/user/<uid>` exists, then `/usr/lib/wine/wine64 SeaTheyAreAngry.exe` with a Vulkan driver (Mesa's software one will do) and, with no screen, `xvfb-run`. It shows what a missing font, file or library would do. It says nothing about speed or a real driver, or about whether Windows will start the program at all (2.2.3, below).

## 2026-12-27: it starts on Windows (2.2.3)

- **Windows won't start a program unless each of its sections begins where the last one ends.** `tools/brand_exe.py`, which puts in our icon, name and version, wrote the new resources' length as their section's size in memory. They're shorter than Godot's (0x1aa3c bytes for 0x23410), so nine pages of nothing were left before the next section, and Windows 11 said "This app can't run on your PC". 2.2.0, 2.2.1 and 2.2.2 all went out like that. The section keeps Godot's size now, with nothing in what's left over, and outside the resources only the file's checksum differs from Godot's own program.
- **Whatever changes the program checks it by the rules Windows reads one by** (`faults()` in `tools/brand_exe.py`). It won't write one that breaks them, `--check` says the same of any .exe, `scripts/pack_itch.sh` won't make a zip of one, and `tests/windows_exe.py` spoils a sound one in seven ways to see each of them caught.
- **Running under Wine doesn't show that Windows will start it.** Wine ran all three. It's for what comes after that: fonts, files, libraries, shaders.

## 2026-12-27: it opens sooner, says so, and suits the computer (2.2.4)

- **What comes out the same every time is made once, for the build** (`Baked`, `tools/bake.gd`). The ground, the grass and flowers on it and the sea's pictures of its shores were two thirds of the time it took to build the rock, at every start; and the hundred or so sounds that aren't recordings were made one by one the first time it was started on each computer, before the window had anything to say. In the project itself they're still made each time, so a change to the sums shows at once and nothing can be out of date; `scripts/pack_itch.sh` makes them before the export, reads every one back, and won't make a download without them. `tests/slice_start.gd` holds that they come out the same twice.
- **Not on several threads.** That was the first way tried, and it crashed: in Godot 4.3 a constant array (`const X := [...]`) can't be read by two threads at once, because every reading goes through one place inside it. Work that's given to a thread has arrays of its own and touches no constant ones (`StillBody`, `HordeField.Job`).
- **A place draws its own loading line, from inside its `_ready`** (`Loading`), with the RenderingServer and no nodes: a node's drawing only comes out on the next frame, when it's all over. The window shows a picture of the same line from the moment it opens (`art/ui/loading.png`), so it's never plain grey, and never seems to have hung.
- **The window is kept answering with `DisplayServer.process_events()`.** The manual has another call for just this, `force_process_and_drop_events()`, and on Windows it drops the closing of the window too: Windows took the window away and the game went on without one, to be found in the Task Manager. While the line's up, keys and clicks go to nobody (`gui_disable_input`), and a window that's closed is drawn no more, so that the game ends soon.
- **The first scene is an empty one** (`scenes/boot.tscn`), so that the rock is built in the middle of one of the game's frames. When a window is dragged by its title bar on Windows, Godot runs the game's frames from inside the dragging, unless it's in the middle of one already.
- **A place is gone through behind the line before anyone's let into it** (`Rehearsal`). The graphics card is told how to draw each kind of thing the first time it's seen, and the picture stands still until it has been: in the first game ever played on a computer that came in the middle of the fight, at the first creature, the first shot, the first street lamp round the corner. (Here, with no card at all, Hold the Town stood still for ninety-five seconds in all that first time, twenty-three of them the moment it began and five when the sea first boiled.) So everything in the place is drawn once with the line still up, hidden or not, from high overhead, one of each kind at a time; and then what may yet come: `rehearsal()` in the place's own script makes each creature, splash, fire and barricade, for a frame or so. With that, a hundred and ninety-eight things to be told in the first fight came down to twelve, and the longest stop from twenty-three seconds to a third of one.
- **How much is drawn in a frame is found as it goes** (`Rehearsal._pace`): more when a frame's quick, less when it's slow. A card that knows it all already is through in about a second; one that doesn't keeps the line moving, and the line says that the first time takes longer.
- **Nobody waits more than a minute for it.** What there wasn't time for comes when it comes, as it used to, and the next opening gets further. What would be missed most comes first.
- **The place is left exactly as it was.** It's paused, hushed and told to nobody else on the network meanwhile; the hiding and showing is only told to the drawing, not to the things; and what the acts put there is taken away. `tests/slice_rehearsal.gd` writes down everything in the place before and after, and compares. If it ever went wrong half way, the game would be let go all the same (`Loading.done`).
- **On a network, the first wave waits for whoever's still behind the line** (`HordeNet.waiting_for`), and says who. Each machine tells the host when it's in the town. It waits a minute and a half at the most: longer than the rehearsal, and somebody whose computer has given up can't hold the others there for ever.
- **The title is only a glance**: what's there and to be seen. The rest of the rock waits for whoever plays on it, so that the very first start is no longer than it was.
- **It has to be in the engine's own frames**, one after another, with the place already built. Drawn from inside the building it had to be done all over again: a material made in code is only given its shader at the end of a frame.
- **The game finds the graphics settings that suit the computer** (`Fit`), the first time the title's up. Everybody used to begin on High at full size, and most laptops can't hold that. The kind of card is only where it begins: the ones that are part of a processor differ from each other tenfold. So it times the card at the title's own view, goes to the best that ought to come in under eleven thousandths of a second (a fight takes up to half as long again as the title, and sixty frames a second leave sixteen for each), times that, and stops when it knows; mostly two goes, half a second each. The screen's pace is let go of meanwhile: a card that's waiting for the screen slows down to save power, and takes as long over a little as over a lot.
- **What a player has chosen is theirs** (`Settings.graphics_by`). The game looks again when the window's made another size, but only at settings it found itself.
- **A shoal goes only where there's room for it all the way** (`Shoal._wet`, by the sea's own picture of how far off the shore is). It took the straight way from one bay to the next, and the fish swam through the headland between.

## 2026-12-28: a cover to stop at

- **The page's cover is a poster, not a shot of the game** (`tools/trailer/cover/`). The first one was the game's own night, near-black; on itch.io's grid it's 315 pixels wide among other dark covers, and people went past it. This one is judged at that size: one big thing (the kraken, with its eyes lit), one bright colour behind it (a sunset, against a green sea), the last word of the name as big as it will go, and a keeper in yellow with a shotgun to say how big the thing is.
- **Everything in it is the game's**: the kraken's own model and paint, the lighthouse by its own measurements, and a keeper frozen in the middle of a fight and written out. Only the arms are posed by hand, the head is raised out of the water, and its paint is brightened for daylight, which the game never has when it's about.

## 2026-12-28: a demo

- **It's a clock, not a slice**: the whole game, for eight minutes of play in all, and then it locks (`autoload/demo.gd`). What people do with their eight minutes is up to them; Hold the Town, first on the title, is in a fight inside one.
- **Only play counts**, by a real clock, so a slow computer gets as much as a fast one. Not the title, a pause, loading, an opening or the story's pages: somebody who reads everything shouldn't pay for it. Each place answers for itself (`in_play()`).
- **It says so three times and no more**: how much there is as a place opens, at two minutes and at one; then it counts out the last ten seconds. A line in the corner nothing else uses, not a box.
- **What was on the screen stays, going dark, under the last page**, there and every time it's started after. The page's button waits a moment, for whoever still has their finger on the trigger.
- **What only the full game has is on the title, and shut** (`Demo.SHUT`), so that the demo says what there is to buy without a word of selling.
- **It keeps its place in the player's own folder, the same one the full game uses**: the logbook carries over. Deleting `demo.json` gives the eight minutes back, and that's all right: anybody who'd go looking for it was never stopped by a clock.
- **One build preset and one feature** ("demo"). The full game's own files have the same script in them, asleep.

## 2026-12-28: the froth goes where they are

- **Off a slope the sea boils from where the deepest of them starts to where the first breaks the surface** (`HordeGame._boil_at`, `Swarm.goes_under`). It was a patch of one size at the middle of the stretch, and the shore turns out to sea at the end of the third slip: nearly one in three started outside it, by a hand's breadth mostly and by over a metre at the far end. Found by a test that failed one run in many; it asks about every kind on every slope now, instead of waiting for one to happen by.
- **The map of the ways waits for whoever's reading it** (`HordeField.survey`). The horde's way through the town is worked out on another thread by lists it shares with the game, and three ticks into every start those lists were made again, with the quay's furniture closed off, whether or not that thread was done. It nearly always was. When it wasn't, it read past the end of them. A list handed to another thread is handed over, not lent: whatever changes it waits first.

## 2026-12-28: a patch (2.2.5)

- **Found by playing it carelessly** and reading what it wrote: a player that walks, shoots, pauses, leaves and presses anything at random, in every place there is, alone and two to a network. Next to nothing turned up in the log; the one real fault did in how the second player's screen went after the first had left.
- **Whoever's host leaves goes to the title's scene by name** (`Net._on_server_gone`), as they do when they leave by themselves. It began the scene it was in again, which was right when there was only the rock, and in Hold the Town is another town.
- **A keeper whose player has gone is `gone`, not deleted** (`Fighter.leave_town`). The host sends the keepers in order, and the kills are kept by place, so the places stay as they are till the next game. They count as down to everything that asks, which is nearly all there is to it: nothing chases them, talks to them or drops at their feet. Only getting them up and counting the crew have to know. In the story the computer takes a keeper over; in Hold the Town there's no computer to.
- **Each machine sees who's gone in the lobby's list**, which they all have already, so it's nothing new to send.
- **The places are closed up as the next game starts, not before** (`Net.close_up`), by every machine for itself from the same list. Before that, the host made as many keepers as there were people, and somebody with place three of two had none.
- **What happens later belongs to the scene it happens in**: the kirk's candles, the horn, the people coming out are the scene's own tweens now, not the engine's timers. They stop when it's paused and go when it goes.
- **The worst of it wasn't found by playing carelessly**, but by asking of each menu and each ending what it does to somebody with something to lose. The careless player has no story of its own half played, and doesn't mind where a button takes it.
- **A network's run is saved in a file of its own** (`SaveSys.LAN_PATH`, on the host), and a client's machine neither writes nor deletes. `SaveSys.run_path()` says which file a run is kept in, and nothing else opens one by name but the Escape, which isn't played on a network. A network's run saved by 2.2.4 or before is still offered in the lobby, from the old file, as long as it isn't the story.
- **What came ashore is kept, and saved, as long as the rock's played** (`Run.rock_carry`), as the Escape keeps what came off the pier: "Try again" is the same act over again, not another game. Begun on the rock, it's all seven again. The sea goes with it, and with the crossing (`Run.next_difficulty` is set from what's carried), where it used to be whatever the title had been left at.
- **On a network the pause menu stops nothing, so the games ask whether it's up** (`Net.menu_up`) before they take the mouse or a key. Alone, stopping the game does it. And since it can all end behind it, it puts itself away then, with whatever's open over it.
- **An end card's buttons wait a second, and for the keys to go quiet** (`LateButtons`), as the demo's last page always has. The finale's waits till it can be seen.
- **"New Run" still replaces the story you had, at once.** It's what it says, there's one save, and a question every time would be one more thing in the way.

## 2026-12-30: real surfaces, shadows and fog

Asked for: "PBR materials, shadow mapping and volumetric fog effects to make it spookier".

- **Every surface has three pictures now, colour, normal and one of roughness, height and shade** (`Look.scan`, `art/source/textures/build_scans.py`), from scans and photographs that anyone may use (CREDITS.md). The wet's a number the world has (`Look.soak`): stones, slates and iron get smoother and shine, sacking doesn't. A whole roof of wet slates that happened to face the moon was a white sheet from above, so roofs shine less than slates do.
- **Stones stand up out of what they're in** (`shaders/stands.gdshaderinc`; asked for on 30 December: "make cobbles look raised"). They had a normal map from the start, and still looked like a photograph of cobbles laid on the ground: light fell on them right, but no stone ever hid the gap behind it, and their tops were as flat as slabs. So the setts were laid again with every crown worn round (`build_scans.crowned`), and each point of a street is found by going down the eye's own line through the picture of its heights until there's stone in the way. The same along each light's line gives the shade one throws on the next. It's the picture that moves and not the mesh: feet, barrels and stains stand on the crowns.
- **The joints are deeper than a mason would leave them** (45 mm between setts). At the depth they really are it's hardly to be seen from a keeper's height, and not at all from overhead.
- **It goes with distance and with the picture's quality.** By 34 m a cobble's a few points across and it's flat again; on Low it's flat everywhere, on Medium the stones stand up, on High they shade each other. In a street that fills the picture, High takes about an eighth longer to draw than flat.
- **Walls and roofs have it from the same few shared materials** (`Look.standing`: rubble, ashlar, brick, slate, pantile), projected from the side a wall faces, so nothing that's built had to change. Not what darkens as it's hurt (the cottage, the shed): those keep their own.
- **Where the setts' courses turn, at the mouth of a wynd, there's a line of long stones.** The change of direction cut stones in half along a straight line. Nobody would have seen it while they were flat.
- **Water between them gets darker as it gets deeper.** All as dark as the next, it drew a ring round every stone.
- **Not every lamp throws a shadow, because one that does has everything round it drawn six times more.** `Shades` gives them to the lamps that matter most to whoever's looking: strongest and nearest what's looked at, one, three or six by the graphics setting. They come up and die away, and a lamp keeps its own until another's a third better, so nobody sees them change hands. A gunshot or a blast has a place kept.
- **What made that affordable wasn't fewer lamps but smaller things.** The ground was one mesh with a hundred thousand corners, drawn whole for every face of every lamp near any of it: it's laid in pieces of eleven metres (`Terrain.lay`). Characters had eight metres of slack round them so as not to vanish when they fell, and so stood in every lamp's six faces at once: a body's looked for where its bones are (proved, with one moved fourteen metres off its own feet), so thirty centimetres do. The quay's kerbs went the same way (`QuayWorks.Courses`). Hold the Town with six lamps went from 11.7 million triangles a frame to 3.6.
- **In a room, only the furniture throws a shadow below High** (`Interior`): the cups and the blankets were most of what the cottage's two lamps drew.
- **A lantern burns a little out from its keeper's hip, and what they stand in the way of isn't black** (`Shades.off_the_hip`, `deep`). Right against them it lit one half of the world, and left the keeper themselves in the other.
- **The fog is one body, as big as the world, with one shader** (`shaders/sea_fog.gdshader`). Separate boxes of it had edges, and boxes that take fog away only ever took all of it. So the shader knows the ground (a picture of its height, `fog_ground_*`), the islands, the wind and what's burning, and works out how much there is anywhere: a bank on the sea, mist that lies in the hollows and pours over the quay, and a haze over all of it that thins as it goes up.
- **The haze has to thin with height, or there's no sky.** The same amount everywhere turned the hills into pale paper against it.
- **A lamp's clearing thins the fog, and doesn't stop it** (by under a half, and the most any one lamp takes, not all of them multiplied). The rule that light holds the fog off is the game's, but a lamp with no fog in front of it is only a bright dot.
- **The day's cloud stops short of the horizon** (`build_sky.py`). The far sea ends in fog the
  colour of the sky's foot, and cloud painted bright all the way down met it in a line like a
  knife's, right across the title.
- **An explosion blows a hole in it that fills again** (`FogBank.blast`), and so does whatever's coming up out of the sea.
- **The sheets stay, as its top.** Fog like this is worked out in the space before the camera and gives up some way off; from forty metres above there'd be nothing to see but the ground. From low down they fade out.
- **There's none in a room or a hidden place.** A box in every room that takes it all away is the one thing those boxes are good for.
- **The nights are darker, but not between the lamps' own light.** Darker still looked better in a picture, and from overhead nobody could see who was coming.
- **Shadows hardly lie on water.** What light there is comes up out of it. The boat had a black hole beside her.

### The picture off a tape

Asked for the same day: "an option to render the screen like old vhs tape the way most of us watched the fog in the 1980s early 90s".

- **It's over everything, menus and all** (`Tape`, layer 200), because that's what a tape was. So the smallest print has to come through it: brightness is only as soft as a good recording's was, and the Settings notes at sixteen points can still be read.
- **Brightness and colour go their own ways** (`shaders/tape.gdshader`). A recorder kept the first rather soft and the second very soft, late and low. That, and not noise, is what makes it look like VHS: reds run to the right of what's red. Then its edges sharpened up again, a ghost, noise in dashes along the line, lines that start a hair early or late, a top that leans, the torn few at the foot where one head hands over to the other, and out of a television: lines, a glow, round corners.
- **Measured in a television's 576 lines and not in pixels**, so it's the same in any window; but each line drawn is a whole number of pixels high, or they beat.
- **The glass isn't curved.** Curved glass moves what's near the edges, and the game's played with a pointer.
- **Two of them**: one for playing on, and one that's been hired out every week for years.
- **With flashing turned down** the tracking never goes, nothing tears as it starts, and the noise is slower.
- **Only the picture**, in 2.3.0. The sound's as it was. (Until 2.3.1: the next entry.)

### The sound off the tape

2.3.1. Asked whether they'd like the sound to match, "with some tape hiss and a slightly muffled tone", the owner said yes.

- **It's all done in one place.** Whatever the game plays goes out by one more bus, "Tape", that does nothing to it until there's a tape in (`TapeSound`, `scenes/ui/tape_sound.gd`). Then the top's taken off it, the bottom thinned, the two sides brought in, and it's made to drag and hurry a little. Hiss lies under it, straight to the speakers.
- **Measured, since nobody here can hear it.** The same fight, sea and night's music were recorded clean and off each tape. The good one has 10 dB less above 5 kHz, and wavers by 3 cents, which is as good as nothing. The worn one has hardly anything over 3.6 kHz and wavers by 17, slowly, which held notes show.
- **Just as loud.** What goes with the top and the bottom is made up, to within half a decibel in a fight. The shotgun was once too quiet and mustn't be so again. Recorders also turned themselves down after a bang; this one doesn't, for the same reason.
- **Left and right are still left and right.** A tape had one track for both. But where they're coming from is half of the game, so the good one keeps them 12 dB apart and the worn one 6.
- **The hiss** is 15 dB under the night's music on the good one and 12 on the worn. It's what's heard when nothing else is.
- **The recorder's in the room**: a clunk, the motor running up and a second clunk, and only then the hiss; a click for the pause, and silence, because a tape that isn't going round doesn't hiss.
- **Where the tracking goes the sound goes with it**, so not with flashing turned down.
- **PAUSE is only for a pause.** The kraken's rising, a diary's pages and the first loading all stop the game behind them, and the recorder said PAUSE over them, and drew them as a paused picture. A film doesn't pause itself.

## 2026-12-30: the boathook, struck with the whole body

- **Three blows that follow on** (`Player.BLOWS`, `HordeArms.BLOWS`): a sweep from the right, one back the other way, and one brought down over the head. Press again inside about half a second and it's the next; leave it and it's the first again. Before, it was one arm waved from side to side.
- **A blow lands when the hook's head gets there**, 0.17 to 0.21 s after the key, and the damage, the sound, the stop, the shove and the camera's nudge all come then. It used to hurt them the moment the key was pressed, with the hook still at the keeper's side. A press that's a little early is kept, so that hammering the key never loses a blow.
- **As much hurt in a minute as before.** Two like the old one a shade quicker and a third that's four tenths harder come to about the same; what's new is where the third puts them, twice as far off. Each step goes further than the last (0.24, 0.45 and 0.58 m), because each blow drives them further off: with the same step every time, the third fell short of whatever the first two had hit.
- **Along the way the keeper faces**, never the pointer. A helper's goes at what it's after.
- **Standing, the legs are the blow's; running, they go on running** and only the trunk and the arms strike (`CharacterRig._legs_strike`). What the hips would have turned is given to the back, so the hook ends up in the same place either way. A keeper who runs off is let go of it early.
- **The left hand keeps the lantern**, and swings it out for balance, so that the light's still there while they strike. It's a one-handed swing that was asked for (like Mixamo's attack with a torch, which goes in its place when the files are here: `captured.py` says how). A clip that has both hands on the pole says so ("hands").
- **The arm isn't smoothed while it strikes.** Hands are eased wherever they'd jump from one frame to the next (`_ease_arm`), and a good blow is as quick as a jump: it was taking the top off the wind-up, and holding the hook still for a frame or two just as it should have been landing.
- **Which blow it is comes from the count, not a message.** A network already tells every machine how many times each keeper has struck (`_sweep_seq`); the first blow's always on a count one past a multiple of three, so they all show the same one with nothing new sent.
- **The turn of the body is a real person's**, and the arm, the hook and the steps are ours (`art/source/characters/captured.py`, `keeper_clips.BLOWS`). No capture of somebody swinging a pole was found under a licence that lets a game be sold, so it's a boxer's three crosses from the Ohio State University's motion lab: the same hips and shoulders, in the same quarter of a second. Carnegie Mellon's library was the first choice; its site never answered, so its terms couldn't be read and nothing of it is here.
- **No capture is kept in the repository.** It's public, and what's free to use in a game isn't always free to give away as it is (Mixamo's isn't). Only the poses of our own rig are here (`moves/`), and who they come from is in `CREDITS.md`.

## 2026-12-30: walking and running like people

- **The walk, the run and the sprint are captured** (the same motion lab; `captured.Round`): the hips, the back and the legs are a real person's, and the arms are ours, because they carry a lantern and a boathook. Before, the legs never straightened and everybody went along in a crouch. A sprint's the same runner leaning into it, with longer strides and quicker ones.
- **Whatever foot's on the ground goes back at exactly the speed the clip's for.** The capture's own feet drift by a hand's breadth in a round, like anybody's fitted to someone else's legs, so each stretch on the ground is straightened out and the foot in the air makes up the difference. Measured on Callum in the game's own rig, a foot on the ground slips by 2 to 6 cm a second up to 2.2 m/s, where it was up to 68, and by 45 to 58 at a run, where it was 69 to 97.
- **They walk up to about 2.2 m/s and run from about 3.6.** The captured walk is quicker than the old one (1.6 m/s, not 0.9), so a villager or a keeper with a drawn bow walks where they used to trot.
- **Nobody runs on the spot.** A keeper held at the edge of a ledge had their legs going as fast as the key asked; now the legs go as fast as the keeper does (`Player._walking`), here and on every other machine.
- **Left as they were:** standing about, going backwards and sideways, the kick, being hit, and the drowned men's shamble. The people standing in that library are standing stock still, for measuring by (or rocking like a boat): ours already shift from foot to foot, breathe and look about. The captured run backwards is slower than anybody goes backwards here (it would want strides half as long again) and the side steps are single steps; the captured push kick would have to be played two or three times too fast; and none of the takes there is like the other two.

## 2026-12-30: clothes made of cloth

Asked for: "I think the clothes all need more texture and cloth like." They were one smooth colour each with folds modelled in, all as rough as each other, so wool, rubber and skin took the light alike.

- **Cloth's laid over the models, and nothing about them was rebuilt.** Their own pictures are 3 metres across a body in 2,048 points: a stitch is 3 of them, a thread less than one. So the weave is a picture of its own, repeated every 15 to 30 cm, and a small map for each model says which cloth is where and which way it runs.
- **The map's made from what the modelling scripts painted each part as**, not from its colour: navy's a wool coat on one and a knitted gansey on the next. `cloth_parts.py` runs the same scripts again and writes down what every triangle was before it was baked.
- **Every cloth runs down its own limb**, whichever way the texture was laid out: a sleeve's ribs go round the cuff and its creases go across, however it was cut up to fit the picture.
- **Seen from further off its threads are drawn bigger**, up to eight times for twill. A thread of real denim is a millimetre and a point of the screen is three or four of them from over the shoulder: drawn true, it's a flat colour again from anywhere but nose to nose.
- **Dark cloth's lighter than it was painted.** Navy was 1.5% white, which is velvet in a cupboard; real navy wool's two or three times that. There's no seeing what black is made of.
- **Wool has its own way with the light** (`cloth_light.gdshaderinc`): its fibres stand up off it and catch a lamp along the edge, even from behind. The horde's crowd does without, being wet through.
- **The keepers' moonlit edge goes by day, and close to.** It's there so that they stand off a dark street; by daylight it was a pale blue rind that made everything it went round look like plastic, and it lay round your own sleeve through your own eyes.
- **It costs nothing that could be measured** with twenty creatures and seven villagers on the quay (drawn in software, seen from overhead). On Low the crowd has only the shine, and people have one size of weave.
