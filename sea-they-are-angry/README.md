# Sea They Are Angry

**Version 2.3.1: darker, wetter, and out of the fog** ([v2.3.1](docs/RELEASE_NOTES_v2.3.1.md): the sound comes off the VHS tape as well as the picture; [v2.3.0](docs/RELEASE_NOTES_v2.3.0.md): every surface is made from a scan of a real one and shines in the wet, everybody's clothes are made of cloth, lamps and fires and gunfire throw shadows, the fog's a thing you're in, the boathook is three blows with the whole body behind them, and all of it can be had off a VHS tape; [v2.2.5](docs/RELEASE_NOTES_v2.2.5.md): a network game leaves your own story alone, "Try again" on the rock is still the story, the pause menu works on a network, and somebody can leave without spoiling it for the rest; [v2.2.4](docs/RELEASE_NOTES_v2.2.4.md): it opens sooner, and suits itself to the computer: "Loading" and a line that fills, from the moment the window opens, and graphics settings the computer can hold, found by the game the first time; [v2.2.3](docs/RELEASE_NOTES_v2.2.3.md): it starts on Windows, which 2.2.0 to 2.2.2 didn't; [v2.2.2](docs/RELEASE_NOTES_v2.2.2.md): nothing jumps: the game plays itself and measures every head, hand and knee on every frame, and what went further than a body can has been put right, with the view over the shoulder, the fire, the fog and the sea; [v2.2.1](docs/RELEASE_NOTES_v2.2.1.md): slower, thicker, and out of the sea: Hold the Town's horde advances at a walk, shoulder to shoulder, with the old pace kept as "the frenzy"; the sea boils where they come up; guns knock them back; nothing walks through anything; [v2.2.0](docs/RELEASE_NOTES_v2.2.0.md): all eight creatures sculpted anew, a harbour light that runs through a crowd, a clearer screen; [v2.1.0](docs/RELEASE_NOTES_v2.1.0.md): Hold the Town is about its seven people, everybody modelled again, first and third person, storms, fishing, twenty-four things to find, achievements; [v2.0.4](docs/RELEASE_NOTES_v2.0.4.md): smoother creatures in hanging cloth; [v2.0.3](docs/RELEASE_NOTES_v2.0.3.md): proper guns, smoother keepers, cloth that swings; [v2.0.2](docs/RELEASE_NOTES_v2.0.2.md): the town rebuilt, boats, cut scenes; [v2.0.1](docs/RELEASE_NOTES_v2.0.1.md): new creatures, heavier keepers, the kick everywhere). A horde fight is the first thing on the title: twin-stick keepers, up to 150 creatures, guns, the boathook's sweep, the harbour light to hold, barricades the horde tears down, two players split-screen or four on a network. See [docs/RELEASE_NOTES_v2.0.0.md](docs/RELEASE_NOTES_v2.0.0.md), [docs/HOLD_THE_TOWN.md](docs/HOLD_THE_TOWN.md) and [docs/MULTIPLAYER.md](docs/MULTIPLAYER.md). The story (below) is behind "The Story" on the title; its notes are [v1.3.3](docs/RELEASE_NOTES_v1.3.3.md) and earlier in `docs/`.

| Hold the Town | It doesn't care for the light | The last night |
|---|---|---|
| ![a crowd on the quay](itch/screenshots/01_hold_the_town.jpg) | ![the eel round the lighthouse](itch/screenshots/05_the_eel.jpg) | ![the kraken over the camp](itch/screenshots/10_the_storm.jpg) |

There's more in [itch/](itch/README.md): sixteen pictures, a trailer, two minutes of play, a promo for a phone and eleven GIFs, all made from the game by [tools/trailer/](tools/trailer/README.md).

**The story.** A lighthouse keeper on a tiny North Sea rock, late 1980s. By day you gather driftwood, scrap, kelp and bioluminescent matter from the shoreline, mend the fences, plant the garden, set traps and refuel the lamp. At dusk the fog and the storm roll in. At night things walk up out of the water toward the light. The lamp's beam slows them; your boathook does the rest. If the lamp goes dark, the run is over. Hold it until the relief boat comes (10 nights on the normal sea, 8 on a calm one, 12 on a raging one) and the keepers sail away: the end of Chapter One. Or stay on the rock for endless nights.

Across a rope bridge from the lighthouse lies the holm, a low islet of sandstone shelves and turf with an old wartime camp on it: fenced with barbed wire, a guard tower and searchlight at each corner, Nissen huts, vegetable beds and a greenhouse. Out past them to the north-east is Gull Rock, a little stack of rock where the gulls nest; the keepers row out to it from the east beach's jetty to take their eggs. There are always three keepers: any that people don't play are helpers run by the computer, one keeping the light and one the camp. Losing the lighthouse ends the run. Losing the camp doesn't, but it makes everything harder: from night 2 some of each night's creatures land on the holm instead and tear through the wire at the generator, the huts and the greenhouse, and whatever's wrecked stops working until it's mended.

**The story** has two acts and an ending ([docs/STORY.md](docs/STORY.md)). **Act One is Kirkhaven**, a fishing town whose harbour light was put on a clock; the clock stuck, and the fog came in with something in it. Three keepers paid off that week feed the harbour's generator, switch the street lamps in, work the harbour light, and try to keep seven named townspeople alive. The fog cannot lie in a burning lamp's light, so the lamps are what the creatures come for. The town cannot be held: on the third night the *Mary Ann* sounds her horn and whoever is left has to be brought down through the streets to the boat ([docs/KIRKHAVEN.md](docs/KIRKHAVEN.md)). **Act Two is the rock** described above, with the survivors sheltering in the old camp and nobody coming to take anyone off: the days are for arming, because the camp's diary says what is coming. **On the last night the kraken rises**, wrecks the camp, and comes for the lighthouse. The focused beam held in its eyes blinds it while everyone hits it with everything; when it dies the fog goes out and the sky clears. LAN games are the rock alone, with the relief boat's ending.

The story is told between acts in pages of a keeper's log: pencil drawings made from the game's own scenes by a sketch shader. The nights are made in the spirit of John Carpenter's *The Fog*: the bank that glows, shapes against it, a synthesiser score, a voice on the wireless, a knock at the door. None of the film's story, words or music is used.

The island, the town, buildings and effects are built in code. The characters are rigged models built by a Blender script. Sound is synthesised at start-up.

## How to run

1. Install [Godot 4.3](https://godotengine.org/download/archive/4.3-stable/) (standard build, not .NET).
2. Either open Godot, choose **Import**, pick `sea-they-are-angry/project.godot` and press **F5**,
3. or run the launcher: `./play.sh ~/Godot_v4.3-stable_linux.x86_64` on Linux, `play.bat C:\path\to\Godot_v4.3-stable_win64.exe` on Windows.

On a fresh clone, launching with `godot --path` alone fails with "Could not find type Lighthouse" and similar errors. Godot builds its list of script classes in the git-ignored `.godot/` folder the first time the editor opens the project. The same error appears after a `git pull` that adds new scripts, because the list is then out of date. The launchers re-import automatically whenever anything changed; by hand it is `godot --headless --editor --quit --path sea-they-are-angry`.

Balance playtest: a bot plays several nights and prints what happened, with `--` then the number of nights, `bot`, `eco` (the bot also plants, eats, buys upgrades and sets traps) or `idle`, and 1 to 3 keepers. Your own save and best night are backed up and put back.

```
godot --headless --path sea-they-are-angry --script res://tools/playtest.gd -- 6 bot 1
godot --headless --path sea-they-are-angry --script res://tools/playtest_harbour.gd -- angry
godot --headless --path sea-they-are-angry --script res://tools/playtest_kraken.gd -- angry 5
```

The second has the computer's keepers hold Kirkhaven (Act One) and bring its people away; the third runs the last night against the kraken with that many survivors.

Gameplay reel: `tools/reel/make_reel.sh` records 16 captioned shots of the main gameplay with Godot's Movie Maker and joins them into one MP4 (needs ffmpeg, and `xvfb-run` with no display; set `GODOT=` to the binary). It takes about an hour, since every frame is fully rendered.

Builds: `godot --headless --path sea-they-are-angry --export-release "Linux" build/linux/SeaTheyAreAngry.x86_64` or `--export-release "Windows" build/windows/SeaTheyAreAngry.exe`. Each needs Godot 4.3's export template for that platform installed; the `.pck` goes next to the program.

Headless load check (no window):

```
godot --headless --quit --path sea-they-are-angry
```

On Windows use the console binary, for example `Godot_v4.3-stable_win64_console.exe --headless --quit --path sea-they-are-angry`.

## Controls

Or Play on the LAN: one keeper to a machine, each on a screen of its own (host from the title screen, and the others join; the host's game shows up on the LAN by itself). Choose 1 to 3 keepers and how hard the sea is on the title screen, then New Run (or Continue). A calm sea is easy: fewer creatures, gentler blows, and ammunition never runs out. A raging sea is hard.

| Action | P1: keyboard + mouse | P2: arrow keys (if no free gamepad) | Gamepad (P2, P3) |
|---|---|---|---|
| Move | W A S D | Arrow keys | Left stick |
| Aim | Mouse | Facing direction | Right stick |
| Attack with what's in hand: swing, shoot, burn, throw (hold to draw the bow or keep the flamer going) | Left mouse | Ctrl | X or right trigger |
| Change what's in hand: boathook, longbow, shotgun, flamer, petrol bombs | Tab or 1 to 5 (the wheel too, with two on one screen) | [ ] | D-pad left / right |
| Use: gather, repair, refuel, climb a ladder, revive (hold) | F | M | A |
| Work the lamp (walk in at the door) / leave it | R (within 3.8 m of the lighthouse) | / | Y |
| Take a camp searchlight (up a tower) / let it go | F (R also lets go) | M | A |
| Switch beam: wide slows, focused burns | B | . | B |
| Fire a flare (lobbed to the cursor) | Right mouse | ; | Left trigger |
| Pour dirty fuel (at the lighthouse) | G | ' | Left shoulder |
| Sprint | Shift | , | Right shoulder |
| Jump (up a bank or rock); walking on into a fence climbs over it | Space | Enter (numpad) | A, when there's nothing to use |
| The camera, playing alone: turn / zoom / back to the usual view | Q E or middle mouse drag (all the way round) / wheel or = - / X | | A stick pressed in / d-pad up and down |
| The view, playing alone: overhead / third person / first person | V | | |
| Skip the rest of the day or dawn | Enter | | |
| Pause | Esc | | Start |

Playing alone, or on the LAN, a gamepad works for keeper one too, with the layout in the gamepad column; the right stick aims until the mouse moves again. In local co-op the pads belong to keepers two and three.

**Settings** (title screen, or the pause menu): the volume, music and sounds; full screen or a window and its size; the graphics (Low, Medium or High, and a render scale below 100% for slower machines); the brightness; the picture, clean or as it would have come off a VHS tape hired from the video shop (or a worn-out one), and the sound with it; the interface size; the comfort options (screen shake Off, Low or Full, the pause on a heavy blow, damage numbers, reduced flashing, an easier-to-tell-apart keeper palette, and an optional local play log); and keeper one's keys, which can be changed to any key or mouse button (two controls can't share one: they swap). They're kept in `user://settings.cfg`. The game's hints name the keys as they're set, or the pad's buttons when someone's on one.

The camera frames whichever island you're on and follows you across the bridge. When the people playing are on different islands, the screen splits (Baldur's Gate style) along a line square to the way between them, and joins up again when they come back together. Helper keepers get no view of their own.

Keepers face the way they walk and turn to their aim to swing. Each carries a paraffin lantern that lights at dusk. A keeper who falls goes down; a teammate holds Use beside them for 3 seconds to revive them, and everyone gets up at dawn. The run ends when the lamp goes dark or every keeper is down. Only one keeper can work the lamp at a time.

## What is in the slice

- **What lives there:** gulls, gannets, puffins and shags, shoals under the surface, seals hauled out on the rocks, porpoises going by, crabs on the shingle. When the fog comes in they go, all at once, and there's nothing but the sea to hear.
- **Talking to the seven:** stop by any of Kirkhaven's people (Use) to hear what they know, tell them where to go, and get their stories out of them a piece at a time (`scenes/people/talk.gd`).
- **Things to find:** twenty-four small things lie about the game's six places, four to a place, and there's somewhere hidden in each. A full set of six is worth something in every run after. The logbook (title and pause menu) keeps them (`scenes/finds/`).
- **Fishing:** An Evening's Fishing, on the title, is five minutes off the end of the pier in the last good summer: thirteen kinds of fish, and something at the end that isn't one. In the story there's a rod to pick up in the town and on the rock, and what you keep goes in the store ([docs/FISHING.md](docs/FISHING.md)).
- **Achievements:** forty-eight, over both games. A small note in the corner when you earn one, and a page of them in the logbook ([docs/ACHIEVEMENTS.md](docs/ACHIEVEMENTS.md)).
- The island, after Bad North: a meadow ringed by cliffs, three beaches where the sea comes ashore, and the lighthouse on a crag in the middle. The only way up is a ledge path that winds round the crag. Day/dusk/night/dawn lighting with fog.
- The holm to the east, over an 18 m rope bridge that sags, bounces under footsteps and swings in the wind (after Carrick-a-Rede). Its shore is ragged, with coves at its two beaches, stepped sandstone cliffs and a wave-cut shelf at their foot, skerries, a sea stack and boulders; turf knolls and bare outcrops on top. The camp is dressed as a Second World War internment camp left to the weather: corrugated-iron Nissen huts on concrete bases, felted tower roofs, a brick and concrete generator house, rust, sandbags, duckboards, a water tank, oil drums, a coal bunker, a washing line, a flag that flies in the wind and a No. 7 Camp sign. A camera that follows the keepers between the islands, and a split screen when people are apart.
- Hunger and warmth: keepers get hungry, and cold outdoors at night (worse in rain and storms). Eat at the cottage or the camp's mess; warm up by the campfire, the cottage door or the quarters' stove (a driftwood lights it). The camp's three beds and greenhouse grow kale, cabbages, tomatoes and beans from seed; a storm can flatten the beds, never the greenhouse.
- The camp's power: a diesel generator runs the four searchlights and the huts' lights from dusk to dawn, burning faster the more it runs; jerrycans of diesel wash up on the holm's beaches. Climb a tower's ladder and take its searchlight (F): aim it, B for a focused beam that burns. Left alone, the lights sweep the ground outside the wire.
- Research at the camp: tins of the internees' papers turn up about the camp, a page of their 1940s diary at a time. At the desk in front of the mess, a page and some of the store work out a project overnight: searchlights that track on their own, silvered reflectors, a governor for the generator, cold frames, tinning, and three new defences for the cairns (barbed wire that slows and cuts, tripwire flares, sandbag walls that creatures must batter down). The holm has four defence posts of its own.
- Raids on the camp: groups land on the holm's two beaches and tear through the wire (scrap mends it). They go for the generator, the quarters (their stove), the mess (meals and the research desk) and the greenhouse (its crop); wrecked, each stops working until mended with driftwood and scrap. With the generator and all three wrecked, the camp has fallen. The alarm bell (research) rings when they land and says where; without it, nobody on the main island hears them come.
- The shed's workbench (`scenes/structures/shed.gd`, `scenes/player/arsenal.gd`):
  - **Shotgun:** the old keeper's double-barrelled shotgun is on the wall, with only a box of 10 cartridges. A tin of 3 washes up every third dawn.
  - **Flamer:** rig the weed burner as one (2 scrap). It burns bio from its tank, and whatever's in the stream stops, writhes and burns on after.
  - **Longbow:** make one of driftwood and kelp cord, and whittle arrows (driftwood and scrap). Hold to draw, let go to loose.
  - **Petrol bombs:** fill them with bio and a kelp rag. They smash into a pool of fire.
  - **Rat poison:** bait from the shed's tins at a trap cairn sickens what eats it.

  Tab or the mouse wheel changes what's in hand (1 to 5 picks it; [ and ] or the d-pad for the other keepers).
- Helper keepers (`scenes/player/keeper_ai.gd`) fill the places people don't take, so there are always three. The lighthouse's helper gathers and mends by day and works the lamp at night (or holds the ledge if someone else has it); the camp's warden does its rounds by day and walks the wire at night. Both fight what comes close, revive downed keepers, and walk the keepers' map (`KeeperNav`: the ledge, the ladders, the bridge, the camp). The creatures still scale with the number of people playing.
  - **Their weapons:** the lighthouse's helper takes the shotgun off the shed wall when nobody has it and fires it at whatever comes close (a person can take it back at the workbench). Once a person has a longbow, the workbench can make one for a helper too, who shoots at what's past the boathook's reach. Helpers leave the flamer and the petrol bombs alone.
- **Music** (`audio/music_*.ogg`, made by `art/source/music/build_music.py`):
  - **What plays when:** the title's slow air; a gentle day piece; a tense night piece; a driving reel on the last night; a piece for sailing home; a falling phrase when the light is lost.
  - **How it changes:** it crossfades with the day and night, and its level is the Music slider in Settings.
- **How to Play** (title and pause menu): the keys as set, the gamepad layout, and a page each on the day, the night, the camp and Gull Rock, and playing together.
- **The HUD:**
  - **The sea's mood:** a line says how angry the sea is.
  - **Danger:** the screen's edge pulses red while the lamp is guttering or the lighthouse is badly hurt.
- **Salvage:** creatures leave bio, scrap or kelp where they fall (a beaten crab its shell's scrap, the Eel a haul at the lighthouse's foot). It's picked up by walking over it, and the sea takes back what's left at dusk.
- **Debug builds:** F10 shows the numbers behind a run. F5 skips a phase, F6 fuels the lamp, F7 stocks the store, F8 hits the lighthouse, F9 brings the Eel, and F11 angers the sea. None of it is in an exported release.
- **The wind turbine** (`scenes/structures/wind_turbine.gd`): an early-1980s Danish-style machine on a lattice tower on the holm's north-west knoll, its three blades turning into the wind. It runs strings of lights round the inside of the camp's wire, on from dusk to dawn.
  - **Attacks:** creatures raiding the holm go for it. Every blow makes the lights blink, and badly damaged it smokes and they flicker.
  - **Wrecked:** a blade hangs off and the compound goes dark until someone mends it with scrap at its cabinet.
  - **Why the lights matter:** creatures inside the lit wire move slower.
- **Gull Rock** (`scenes/world/rowing_boat.gd`, `gull_nest.gd`, `gull.gd`, `gull_flocks.gd`): a small islet of grey whinstone off the north-east, with ledged cliffs, a turf knoll, thrift, orange lichen and guano. Reaching it:
  - **The rowing boat:** a clinker-built yoal kept at the east beach's jetty. Press E at the jetty's foot and that keeper rows out, with anyone else who presses E in the next moment aboard too. It lands them at the rock's slip about 12 seconds later; E there rows back.
  - **When:** out by day only, and not when the sea's rough. Back at any time.
  - **The hauling line:** the boat runs on one, so from either end E hauls it across to you.
- **Gull eggs:** six nests on the rock, fresh eggs each dawn. Take them (F) into the store, and the cottage boils 3 into a meal. The colony doesn't like it: they go up and mob you (no harm done).
- **The gulls:** herring gulls everywhere by day. A colony on Gull Rock, loafers on the beaches, and flocks wheeling over the islands, calling. They put up when a keeper walks close, fly off out to sea at dusk, stay away at night and in a storm, and come back at dawn.
- **Chapter One's end** (`scenes/systems/rescue.gd`, `scenes/world/relief_boat.gd`): the HUD counts down the nights to the relief boat. The last night the sea sends more than ever. At that dawn the *Mary Ann* steams in to a beach (the message names it) and waits; everyone goes down to the shingle and aboard (E at her plank; helpers make their own way), and she takes them off. A card ends the chapter and points to Chapter Two, The Harbour: back to the title, or stay on the rock for endless nights. Mending the camp's wireless (research) calls her two nights sooner.
- **The first days' jobs** (`scenes/systems/jobs.gd`): a list down the right of the screen on the first three days that teaches the rock as you go (gather, mend, eat, cross the bridge, fill the generator, take a weapon, sow, work the lamp), each ticked off when a person's keeper does it. Kept with the save.
- Characters modelled, rigged, textured and animated in Blender by scripts (`art/source/characters/build_characters.py`, `animate.py`): IK-solved walks, runs and sprints with planted feet, tool work, ladder climbs and creature gaits. Hard hits knock keepers and creatures down as ragdolls, and they get back up with real get-up animations from where they fall.
- Keeper movement, mouse aim, boathook attack. A blow aimed outward on the ledge knocks a creature over the edge. Keepers have their own ladders down the crag.
- The lamp: fuel, wide and focused beams (the focused one reaches the beaches), auto-sweep when nobody operates it, Burning to Guttering to Dark.
- Eight scavenge points on the main island's beaches and four on the holm's that refill at dawn (a ninth on the main island with three keepers), five fences at the chokepoints (beach heads and the ledge), repair, refuel.
- The keepers' economy:
  - **Garden:** dig kelp into the potato beds by day; they are ready at dawn.
  - **Cottage:** go in to eat (full heal and more max health), load flares, mix oil into dirty fuel, and buy upgrades for the lighthouse, the defences and the garden.
  - **Traps:** spike boards, kelp nets and chain plates on cairns up the beaches and the ledge.
  - **Oil:** a drum washes up every third night.
  - **Flare gun:** two shots that burn red where they land.
  - **Campfire:** warms a keeper back up by the cottage.
- Random weather each night: a clear moonlit night, rain squalls, or a storm that builds through dusk to a gale. The angrier the sea, the likelier a storm. In a storm: driving rain, thrashing grass, breakers crashing on the beaches, lightning and thunder, and pale shapes standing in the surf that only the flashes show. Every creature's eyes glow in the dark.
- Five creatures:
  - **The Bloated Dead** land on a beach and walk the long way up to the light, batter fences, swell and burst. Some groups raid the homestead instead.
  - **The Wall-Crawling Squid** climbs straight up cliffs and the crag at the keepers, lunges, and hides the others in ink.
  - **The Armoured Crab** comes to wreck the cottage, shed or garden; its shell turns blows from the front.
  - **The Giant Constrictor Eel** surges up and coils round the lighthouse until the focused beam burns its head.
  - **The Smotherer** climbs the lighthouse and wraps itself over the lantern, smothering the beam. The light can't burn it: throw your boathook up at it from the crag top to knock it off, then go and pick the hook up.
- Work the lamp from inside the lighthouse: the keeper walks in at the door and out again. Repairs are done with a hammer; refuelling with an oil can. The cottage, shed and garden take damage and need mending too.
- Foghorn warnings name where they land, the water churns before they surface, and a keeper's log at dawn sums up the night.
- A spawner driven by a per-night table and the hidden Sea Anger value.
- HUD, dawn autosave and resume, game-over screen with New Run.
- 3BL_Indie studio splash at launch and a Credits screen on the title menu (`studio/`, shared with the other 3BL_Indie games; see [CREDITS.md](CREDITS.md)).

Design choices the spec left open are recorded in [docs/DECISIONS.md](docs/DECISIONS.md).

## Next milestone

The game is whole. What it needs now is people playing it: see [HANDOFF.md](HANDOFF.md) for what only a person can judge, and [docs/prompts/04_after_v0.2_roadmap.md](docs/prompts/04_after_v0.2_roadmap.md) for what could come after.

## For the next session

Start with [HANDOFF.md](HANDOFF.md). To play it with an eye for what needs work, use [docs/PLAYTEST_CHECKLIST.md](docs/PLAYTEST_CHECKLIST.md). The phase plans are in [docs/prompts/](docs/prompts/), the first real models are in [art/](art/README.md), and the chosen visual style is in [docs/ART_DIRECTION.md](docs/ART_DIRECTION.md).
