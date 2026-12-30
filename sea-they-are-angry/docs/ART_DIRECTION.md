# Art direction

The chosen look began as the one in `docs/concept/keepers_reference_sheet.png`: heavy coats, chunky boots, worn paint and cloth, lit by a cold blue night with a warm lighthouse beam. The project owner picked this over the earlier blockout style ("this style is way better").

Since December 2026 it is **mid-poly and realistic**: the sheet's people, clothes and light, but with real cloth, real faces, textured stone and wet streets rather than facets ("remodel them to be more realistic like the original concept art", "more mid poly, better textured and atmospheric"). Cel shading was considered and turned down: don't bring it back.

![Keeper reference sheet](concept/keepers_reference_sheet.png)

## Target: a Valheim-style island

| Grey box | Day | Night, wide beam |
|---|---|---|
| ![grey box](screenshots/greybox_day.png) | ![day](screenshots/day.png) | ![night](screenshots/night.png) |

| Night, focused beam | Callum and a Bloated up close |
|---|---|
| ![focused](screenshots/night_focused.png) | ![close-up](screenshots/keeper_closeup.png) |

| Title screen | Three keepers by day |
|---|---|
| ![title](screenshots/title.png) | ![co-op day](screenshots/coop_day.png) |

| Three keepers at night with lanterns | Burst, splash and palisade up close |
|---|---|
| ![co-op night](screenshots/coop_night_lanterns.png) | ![effects](screenshots/effects_closeup.png) |

| Night: fog walls round the rock | Dusk: the fog rolling in |
|---|---|
| ![night fog](screenshots/night_fog.png) | ![dusk fog](screenshots/dusk_fog.png) |

| The homestead by day | The homestead at night |
|---|---|
| ![homestead](screenshots/homestead_day.png) | ![homestead at night](screenshots/homestead_night.png) |

The crag and its ledge path (Bad North layout; the shots above are of the earlier, smaller island):

| The island by day | Night: the focused beam on the east beach |
|---|---|
| ![crag day](screenshots/crag_day.png) | ![crag night](screenshots/crag_night.png) |

| A Bloated climbing the ledge; the keepers' ladder on the right |
|---|
| ![ledge](screenshots/crag_ledge.png) |

The creatures and the hammer:

| The Eel coiled round the tower, its head in the focused beam | The Eel's surge up the east beach |
|---|---|
| ![eel](screenshots/creature_eel.png) | ![eel surge](screenshots/creature_eel_surge.png) |

| The Crab winding up at the cottage | A Squid on the crag's edge | Mending a fence |
|---|---|---|
| ![crab](screenshots/creature_crab.png) | ![squid](screenshots/creature_squid.png) | ![hammer](screenshots/keeper_hammer.png) |

| Smotherers: one climbing, one wrapped over the lantern |
|---|
| ![smotherer](screenshots/creature_smotherer.png) |

| Night storm: rain, breakers, glowing eyes | A lightning flash shows the watchers in the surf |
|---|---|
| ![storm](screenshots/storm_night.png) | ![flash](screenshots/storm_flash.png) |

| The four keepers | Their faces |
|---|---|
| ![keepers](screenshots/characters_keepers.jpg) | ![heads](screenshots/characters_heads.jpg) |

| The seven of Kirkhaven, and Dod Wiseman | Their faces | The old gansey, on each of the four |
|---|---|---|
| ![folk](screenshots/characters_folk.jpg) | ![folk's heads](screenshots/characters_folk_heads.jpg) | ![ganseys](screenshots/characters_ganseys.jpg) |

| A keeper, the three Drowned of the horde, the Smotherer and the Bloated | The Crab and the Squid | Heads, and the Eel's |
|---|---|---|
| ![the dead](screenshots/characters_dead.jpg) | ![crab and squid](screenshots/characters_crab_squid.jpg) | ![heads](screenshots/characters_dead_heads.jpg) |

The creatures were sculpted anew for v2.2.0, to stand beside people in real clothes: skin over ribs and wasted muscle, faces with the jaw hanging, wool and oilskin that's wet and torn, weed for hair, a crab with barnacles and one great claw, a squid whose skin creeps with colour. Each is a fine sculpt baked down to a mid-poly body on the skeleton it had before, with a colour, a normal and a roughness picture (`art/README.md`, "The creatures: sculpted, then painted"). Each still has to be told from overhead, at night, by one or two big shapes: the Bloated's belly, the Smotherer's long hands and mane of wrack, the Crab's claw, the yellow oilskins among the bare backs. Cloth, hair and weed hang on `sway.*` bones for the game to swing. The other creature pictures on this page (`creature_*.png`, `anim_creatures.png`, the story and weather shots) show earlier models.

| In the game: over a keeper's shoulder | Through their eyes | The Eel, come for the lamp |
|---|---|---|
| ![over the shoulder](../itch/screenshots/02_over_the_shoulder.jpg) | ![through their eyes](../itch/screenshots/04_through_their_eyes.jpg) | ![eel](../itch/screenshots/05_the_eel.jpg) |

| Knocked flat and back up: walk, swing, knocked, down, getting up, up |
|---|
| ![ragdoll](screenshots/ragdoll_keeper.png) |

| Walk, run and sprint (one row each), played by the game's rig: feet planted, heel to toe |
|---|
| ![gaits](screenshots/anim_walk_run_sprint.png) |

| The Bloated's shamble, the Smotherer's creep, the Crab's tripod walk, the Squid's crawl |
|---|
| ![creature gaits](screenshots/anim_creatures.png) |

| Getting up for real: from the ragdoll into the clip, onto the elbows, sit, rock forward, stand |
|---|
| ![get up](screenshots/anim_getup.png) |

| Clear, squalls and storm: each night's weather is rolled at dusk |
|---|
| ![weather](screenshots/weather_nights.png) |

| The homestead: potato beds, campfire, a trap on the ledge | The lighthouse at upgrade level 3 |
|---|---|
| ![homestead](screenshots/eco_homestead.png) | ![upgraded](screenshots/eco_lighthouse.png) |

| The cottage menu | A flare burning on the north beach |
|---|---|
| ![menu](screenshots/eco_menu.png) | ![flare](screenshots/eco_flare.png) |

Regenerate with `tools/screenshot.gd`.

The owner's brief is "a Valheim look". In practice that means simple, faceted low-poly shapes with flat colour, carried by modern, moody lighting. It is the lighting and atmosphere that make Valheim read as beautiful, not texture detail. The checklist the game now follows:

| Valheim trait | How this game does it |
|---|---|
| Chunky faceted terrain | `scenes/util/terrain.gd`: a meadow on sheer cliffs, shingle beaches, the lighthouse on a crag with a ledge path winding up it; a jittered grid, flat-shaded, one painted colour per triangle |
| A lived-in homestead | Whitewashed cottage with slate roof and glowing windows, a stone store shed, a drystone-walled garden, gravel paths |
| Dense grass swaying in the wind | `shaders/grass.gdshader`: 4,200 vertex-coloured tufts in a MultiMesh, gusting wind, up-facing normals so the field shades softly |
| Living water | `shaders/sea.gdshader`: layered swells, shallow-to-deep colour, a breathing foam line at the shore, sparse whitecaps |
| Volumetric fog and god rays | One body of volumetric fog over the whole map (`shaders/sea_fog.gdshader`): a bank on the sea, mist over the ground, a haze that thins with height. Every lamp shines in it and most throw shadows into it (`Shades`); the lighthouse's also has a soft additive beam mesh (`shaders/beam.gdshader`) |
| Warm light against cold dark | Night is moonlit blue; the lantern glazing, the beam and the bio clusters are the warm and cyan accents |
| Filmic grade | ACES tonemapping, screen-blend bloom, SSAO, slight contrast lift |
| Rugged props | Faceted rocks with moss on top (`Look.rock`), sea stacks, bleached driftwood, rusty scrap, weathered leaning fence posts |

Weather and real character models are in (see DECISIONS). Still to do for the full look: foliage variety (heather, thrift, kelp on the shingle) and a sky that shows at the horizon.

### The keepers and the town's folk

The four keepers have been made three times: faceted to the sheet, then rounded off, and now (`art/source/characters/build_keepers.py`) as people in real clothes. The outfits are still the sheet's: Callum's peacoat, knit cap and keys; Hamish's wax jacket, belt and hammer; Mairi's checked shirt, satchel and braid; Ewan's smock and orange life-jacket. What changed is how they're made: each garment is cut as cloth with its folds where cloth folds, the heads are sculpted from the landmarks of a real one, and the knit, the seams and the creases are baked from a fine model into a normal map. Coat skirts, the hammer, the braid, the satchel and the hood hang on `sway.*` bones that the game swings.

The seven of Kirkhaven and Dod Wiseman are people of their own, no longer keepers in other colours (`build_townsfolk.py`). From overhead each is told from the rest by one or two big shapes of colour; from a shoulder's height, by a face.

What they're held to:

- **Nothing sticks through.** A coat doesn't show the jumper through it, hands don't draw out into blades round a rifle, straps lie on the clothes they cross. Look at everybody front, back and close to after any change, standing, running and aiming.
- **Hands hold.** Fingers close round the grip and the fore-end, with the thumb over.
- **Smooth edges.** A silhouette has no corners in it at the distance a player stands in third person.

## Seen from a keeper's shoulder (the environment pass of December 2026)

The camera can now come down from overhead to third person, so the world has to hold up at eye level: wall tops, eaves, the undersides of things, the horizon and the sky. The rules that pass set:

| Kirkhaven's quay, before | After |
|---|---|
| ![before](screenshots/env_quay_before.png) | ![after](screenshots/env_quay_after.png) |

| A slip, before | After |
|---|---|
| ![before](screenshots/env_slip_before.png) | ![after](screenshots/env_slip_after.png) |

| The front, before | After |
|---|---|
| ![before](screenshots/env_front_before.png) | ![after](screenshots/env_front_after.png) |

| The back street | The kirk |
|---|---|
| ![back street](screenshots/env_back_after.png) | ![kirk](screenshots/env_kirk_after.png) |

| A Kirkhaven boat, before | After |
|---|---|
| ![before](screenshots/env_boat_before.png) | ![after](screenshots/env_boat_after.png) |

| The Mary Ann in the Escape, before | After |
|---|---|
| ![before](screenshots/env_maryann_before.png) | ![after](screenshots/env_maryann_after.png) |

- **Walls stand out past the ground, and a coping covers the join.** The terrain is a 0.45 m grid: it cannot draw a quay's edge. `QuayWorks` (`scenes/harbour/quay_works.gd`) builds the quay face, the pier's sides and a cheek wall down each side of each slip as one mesh, 0.75 m out from the ground's own edge with a slight batter, in coursed ashlar laid by UVs (level courses), dark and weedy in the tide's reach. The coping is separate chamfered stones, each its own length and tone. Nothing here changes where anyone can walk.
- **Every opening has a reveal.** A window or door is never a card stuck on a wall: raised margins (painted, or dressed stone) stand 7 cm proud, and the sash or the door sits back between them on a stone sill or step. Corners get quoins, the wallhead a course under the eaves. The kirk's lancets and doorway have dressed surrounds with depth.
- **Surfaces** (`art/source/textures/build_scans.py`): real stone, slate, roughcast, timber and iron, each with its own roughness and relief, kept to the colours the town was given. Rubble laid by a mason (not crazy paving), harl without sparkle, slates that lie nearly true (tipped any more, a roof in the sun is a patchwork of glare), terracotta that isn't orange. By night they're wet: slates, setts and iron shine under a lamp, harl and timber hardly do.
- **Night light.** A street lamp is a soft pool that fades into the dark (long range, gentle falloff), never a white burn under the post. In the fast game the houses' windows are lit, and a lit pane shows a room (blind, curtains, a lamp), not a white card.
- **The sky and the far distance** (`art/source/textures/build_sky.py`, `scenes/world/backdrop.gd`): stars, the Milky Way, a moon where the night's light comes from, and low moonlit cloud by night; broken cloud by day. The sea runs to the horizon; hills stand behind Kirkhaven and headlands hold its bay; from the rock the mainland is a low line to the north. Fog thins the sky but does not blank it.
- **Boats** (`scenes/util/boat_kit.gd`): a lofted carvel hull with sheer, a raked stem, a cruiser stern (the Mary Ann) or a transom (the inshore boats), keel and rudder, a rubbing strake, bulwarks with stanchions and a capping rail, a deck planked fore and aft; a boarded wheelhouse with framed windows, a funnel or an exhaust stack, mast and derrick, bitts, tyre fenders on lanyards, sidelight boards, name and number on the bow. Black over red lead with a white strake for the Mary Ann; the others in their own colours. A boat is one mesh for each material.

### The rock, the camp and the Escape

| The holm from the bridge, before | After |
|---|---|
| ![before](screenshots/env_rock_bridge_before.png) | ![after](screenshots/env_rock_bridge_after.png) |

| The shed, before | After |
|---|---|
| ![before](screenshots/env_rock_shed_before.png) | ![after](screenshots/env_rock_shed_after.png) |

| The camp, before | After |
|---|---|
| ![before](screenshots/env_rock_holm_before.png) | ![after](screenshots/env_rock_holm_after.png) |

| The crossing, before | After |
|---|---|
| ![before](screenshots/env_escape_side_before.png) | ![after](screenshots/env_escape_side_after.png) |

| Under way in a heavy sea | An arm |
|---|---|
| ![under way](screenshots/env_escape_underway_after.png) | ![arm](screenshots/env_escape_arm_after.png) |

- **The ground is never moved; rock is stood against it.** `RockKit` (`scenes/util/rock_kit.gd`) makes bedded, jointed stones; `RockDress` (`scenes/world/rock_dress.gd`) sets them along the crag, the shore and the holm's cliffs, with turf that breaks over the edge in tongues. None of it collides. Rock is dark and wet up to the tide's reach, weed below that, a crust of barnacles between.
- **Build with `MeshKit`, then fold with `Bake`.** `MeshKit` (`scenes/util/mesh_kit.gd`) draws bevelled timber, plate, rope, wire and sacking into one mesh for each material. `Bake.fold` (`scenes/util/bake.gd`) merges the still parts of a thing that's already built; pass it whatever moves, fades, lights up or is broken, and it leaves those alone. This took the rock's overhead view from about 4,850 draw calls to about 1,370.
- **The Escape's sea** (`shaders/escape_sea.gdshader`) is told what's in it: the Mary Ann, the nearest rocks (`reefs`) and where an arm will land (`slicks`). It breaks white on the first two and lies flat over the last, so the warning ring always shows.
- **Skerries** are tilted beds, a long back and a broken edge, not boulders.
- **The arm** is one mesh bent by its shader (`shaders/sea_arm.gdshader`): wet slate skin with rust blotches, a pale belly, two rows of suckers that glow.
- **Glow on skin is the skin's own pattern** (emission multiplied by its texture), never a flat wash.

## The holm and the old camp

The holm should read as a real North Sea islet beside the lighthouse's crag, and its camp as a Second World War internment camp that's been left to the weather for forty years.

- **The rock:** red-brown sandstone in steps and beds (darker bands), lichen on the tops of the outcrops, black-brown wrack on the wave-cut shelf, heather on the turf knolls. A ragged shore with coves where the two beaches are, skerries off the points and a single sea stack. Nothing smooth or symmetrical.
- **The camp's materials** (`art/source/textures/build_scans.py`): corrugated iron in faded army green, rusting through in patches; red brick, sooty in places; concrete in shuttered courses with moss and lichen; black roofing felt; rust; silvered timber; and hessian sandbags. Everything faded and stained, nothing painted fresh.
- **The props tell the story:** the flag still flying, the "No. 7 CAMP / AUTHORISED PERSONS ONLY" sign, a washing line, oil drums, a coal bunker, a water tank, duckboards over the mud. Keep any new props in that register: utilitarian, wartime, weathered.
- **Light:** the huts' small windows glow warm when the generator runs; the searchlights are the cold white against it.

## Fire

- **The flamer, burning creatures and petrol fires are real-looking fire** (since 10 November 2026; before that, chunky pixel fire): soft turbulent tongues, white-yellow only at the core, orange to deep red at the tips, a wisp of smoke, glowing without piling into white. It is meant to stand out as the hottest, angriest thing on screen.

## The wind turbine

- **An early-1980s Danish-style machine**, the kind put up on islands then: three white glass-fibre blades on an upwind rotor with a spinner, a cream nacelle with a thin red stripe, and a galvanised four-legged lattice tower with a ladder. A green-grey control cabinet stands at its foot, with a yellow warning plate. It's newer than the camp, and should look it: clean metal and glass fibre against the old corrugated iron and concrete.
- **The lights it runs:** plain warm-white bulbs on black cable, strung and sagging from post to post inside the wire. The cable reaches them on two timber poles. They're homely, not festive.

## Gull Rock and its gulls

- **The rock:** grey whinstone, not the holm's red sandstone: a different rock for a different islet. Ledged cliffs where the gulls stand, white guano streaked down from the ledges, orange Xanthoria lichen on the tops (it grows where birds perch), black wrack at the waterline. Rich green turf on top, the kind a colony manures, with cushions of pink thrift.
- **The gulls:** herring gulls, as the North Sea has them: white head and body, pale grey back and wings, black wingtips with white spots, a yellow bill with a red spot, pink legs. Standing, they face into the wind with their black primaries crossed over the tail. Soaring, their wings make a shallow M.
- **The boat:** a Northern Isles yoal, double-ended and clinker-built (lapped planks show), painted off-white with a teal top strake and a red rubbing strake, bare timber inside.

## The four keepers

| Keeper | Role | Read at a glance | Signature prop |
|---|---|---|---|
| Callum MacLeod | Lamp keeper | Navy peacoat, grey beard, knit cap | Brass key |
| Hamish Fraser | Engineer | Olive wax jacket, red beard, steel-toe boots | Hammer |
| Mairi Campbell | Gardener and runner | Green checked shirt, auburn braid, canvas satchel, green wellingtons | Satchel |
| Ewan Reid | Frontline | Navy smock, orange life-jacket, fisherman's jumper | Boathook |

The four map naturally onto player slots P1 to P4, and their roles echo the systems they lean on: the lamp, repairs, the garden, and the boathook. The design rules out classes, so these stay cosmetic unless that decision changes.

Tagline from the sheet: **Four souls. One island. No escape.**

## Prompt template for more concept sheets

> A concept art character reference sheet featuring a full-body turnaround (front, side, back views) of a rugged [Profession/Role, e.g., Mountain Ranger / Lighthouse Keeper] in a stylized low-poly video game aesthetic. Faceted geometric clothing folds, hand-painted painterly textures, chunky boots, and heavy outerwear. Detailed close-ups of equipment props like [Prop 1] and [Prop 2]. Cinematic dramatic lighting, concept art style for an Unreal Engine adventure game, blue-grey atmospheric background with scale grid.

Use the same template for the creatures (Bloated Dead, Wall-Crawling Squid, Armoured Crab, Giant Constrictor Eel) so they sit in the same world as the keepers.

| Textured and smooth-shaded: the island by day |
|---|
| ![island](screenshots/textures_island.png) |

| Close up: the cottage, its slate roof and rubble chimney, a cliff, the shingle, the lighthouse plinth, the shed |
|---|
| ![close](screenshots/textures_close.png) |

| Split screen: one keeper on the lighthouse island, one in the camp | The rope bridge over the gully | The camp at dusk, its warden on her rounds |
|---|---|---|
| ![split](screenshots/holm_split.png) | ![bridge](screenshots/holm_bridge.png) | ![camp](screenshots/holm_camp_dusk.png) |

| The camp at night: searchlights sweeping, the huts lit, the warden up a tower |
|---|
| ![camp at night](screenshots/camp_night.png) |

## The cut scenes

The keeper's log, Hold the Town's opening and ending, the kraken's two set pieces, the
end credits and the title were reworked on 2026-12-24: see [CUTSCENES.md](CUTSCENES.md).
The rule they keep: pencil on the log's ruled paper is how the story is told, nothing
in a cut scene stands still or silent, and nothing is said in a box.

## The tape

Settings, "Picture": the whole game as it would have come off a hired video tape in 1985, on a television in a dark room. It's `shaders/tape.gdshader`, over everything, and nothing underneath is made any different for it: so whatever's drawn has to read clean first. If it's changed, look at a night street with a red thing in it (the telephone box: the colour should run to its right), the Settings notes (they have to be readable) and a pause (PAUSE, and a bar of noise by the foot). It should still look like the game, only remembered. The sound goes with it (`scenes/ui/tape_sound.gd`): duller, narrower, hissing, and never quieter.
