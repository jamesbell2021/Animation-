# Art

## Characters (rigged, in the game)

Every character is built through one Blender script, `source/characters/build_characters.py`, and loaded by `scenes/util/character_rig.gd`. The builders are beside it: `build_keepers.py` (the four keepers, and each of them in the gansey), `build_townsfolk.py` (the seven of Kirkhaven and Dod Wiseman), `build_creatures.py` (what comes out of the sea), and what they use, `keeper_heads.py`, `dead_flesh.py` and `sculpt.py`.

```
blender -b -P art/source/characters/build_characters.py -- art/characters            # all of them
blender -b -P art/source/characters/build_characters.py -- art/characters crab folk_main # just these
blender -b -P art/source/characters/build_characters.py -- /tmp/out callum_keeper --preview  # with renders
blender -b -P art/source/characters/build_characters.py -- /tmp/out callum_keeper --look /tmp/out/callum  # the pieces, before any baking: quick
```

Blender 4.2 LTS. The people take the longest: their fine models are baked down. After rebuilding, re-import in Godot (`godot --headless --editor --quit --path sea-they-are-angry`), and for a keeper fit the straps again (below).

| File | What it is | Rig |
|---|---|---|
| characters/callum_keeper.glb | Callum MacLeod, principal keeper, in his sixties: navy peacoat over a cream cable-knit jumper, navy knit cap, grey beard, brass keys, green wellingtons | humanoid |
| characters/hamish_keeper.glb | Hamish Fraser, engineer, a big square man of forty: olive wax jacket, belt with a hammer, khaki trousers, steel-toe boots, red hair and beard | humanoid |
| characters/mairi_keeper.glb | Mairi Campbell, gardener and runner: green checked shirt, canvas satchel, auburn braid, green wellingtons | humanoid |
| characters/ewan_keeper.glb | Ewan Reid, the young one: navy smock with its hood down, orange life-jacket, dark wellingtons | humanoid |
| characters/gansey_*_keeper.glb | Each of the four in the old gansey (a find in the harbour): the same skeleton, no clips of its own; `Outfits.dress` puts its mesh on the keeper's rig | humanoid |
| characters/folk_baird.glb, folk_rennie, folk_coull, folk_buchan, folk_geddes, folk_main, folk_duthie | The seven of Kirkhaven (`docs/STORY.md`), each told from the rest from overhead by one or two big shapes of colour | humanoid |
| characters/folk_wiseman.glb | Dod Wiseman, who skippers the Mary Ann | humanoid |
| characters/bloated.glb | The Bloated Dead: a drowned man swollen with seawater, a torn oilskin on one shoulder, barnacles, wrack | humanoid |
| characters/smotherer.glb | The Smotherer: tall, all bone, long black-fingered arms, a mane of wrack to its waist | humanoid |
| characters/drowned.glb | The Drowned, the horde's rank and file: a torn navy gansey, one sea boot | humanoid |
| characters/drowned_b.glb | The Drowned in a sou'wester and a long oilskin coat in strips (same skeleton and clips) | humanoid |
| characters/drowned_c.glb | The Drowned bare to the waist, ribs showing, a trawl net and wrack on him (same skeleton and clips) | humanoid |
| characters/crab.glb | The Armoured Crab: a toothed, grooved carapace, a harpoon rusted into it, one crusher claw | body, 6 two-part legs, 2 claws |
| characters/squid.glb | The Wall-Crawling Squid | mantle, 6 three-part arms |
| characters/kraken/kraken.glb (and its four pictures) | The Kraken: its head, eyelids, beak and one arm, which the game sweeps along a curve eight times over (`scenes/enemies/kraken_body.gd`). Made by `art/source/characters/build_kraken.py`, about ten minutes | none: the arms bend in a shader |
| characters/eel_head.glb | The Constrictor Eel's head (its body is drawn on the graphics card, below) | none |
| characters/*.json | Points the game needs (eyes, mouth), in the game's model space | |
| characters/*.anims.json | The clips in each GLB: length, loop, and for walks the real period and speed; where a get-up starts | |

What they all share:

- **Joints first.** A skeleton is a set of named points worked out from a few proportions; the body is modelled round them and the bones placed at them, so the two always fit.
- **Coordinates:** Z up, facing -Y, left is +X (bones named `.L`). Godot sees +Y up, facing +Z; `CharacterRig` turns the model round to face -Z.

### The people

`build_keepers.py` builds the keepers in the clothes of `docs/concept/keepers_reference_sheet.png`, as real cloth on real people. (The first two makings of them were faceted, then rounded; both read as toys close to.)

- **Clothes are cut as cloth.** Each garment is a sheet or a tube round the body, with its folds laid on one by one along lines (`sculpt.Fold`): where an elbow or a knee bends, from the armpits, over a belt, stacked on a boot. Coats are open at the front and the hem, with a thickness, an inside and a turned edge; lapels and collars are sheets that roll.
- **Heads and hands are solid forms** sculpted as one distance field (`keeper_heads.py`, `sculpt.py`) from the landmarks of a real head: eyeballs behind lids, a nose, lips, ears, the jaw, the cords of the neck. What makes each person themselves is a row of numbers in `LOOKS` (how wide the jaw, how deep the eyes, how lined). Hair and beards are overlapping locks combed over the skull.
- **Fine first, then cut down.** Every piece is made fine, then reduced to its share of triangles. The fine one is kept: its colour, its shading and its relief (knit, rib, seams, creases) are baked from it into the reduced mesh's colour texture and normal map. One mesh, one material.
- **Pieces.** Each is one mesh of separate pieces (coat, sleeves, trousers, boots, hands with fingers and a thumb, head, hair, kit) on the shared humanoid skeleton. Weights come from the joints, so nothing needs to be watertight, and a hand can close round a rifle without its edge drawing out.
- **Parts.** UV2 carries each triangle's part (`PARTS`, the same list as `scenes/people/outfits.gd`): that is how an outfit repaints or takes off a coat, a collar, a satchel.
- **Sway bones.** Cloth and hair that should swing hang on extra bones called `sway.*` (`sway()`, `skirt_bones`): coat skirts, Hamish's hammer, Mairi's braid (a chain of three) and satchel, Ewan's hood and strap ends. Each is parented to the body bone it hangs from and lies along the cloth, tail to the free end; the cloth is weighted to it with a falloff from the attached edge. No clip keys them (`unkey_sway` takes them out of the exported clips): the game swings them.
- **The ganseys** are the same people with the coat off and the jumper on: the herringbone and the initials are in the relief.
- **The town's folk** (`build_townsfolk.py`) are made with the same tools on the same skeleton, with the keepers' clips and open hands. Up to eight are on the screen at once, so each is lighter, with more of its texture given to the face: it's what people stop to talk to.
- **Budgets** (the build prints `TRIS`): a keeper about 16,000 triangles and 2048² textures; a villager about 12,000 and 1024².

### The creatures: sculpted, then painted

`build_creatures.py` builds them, with `dead_flesh.py` for the forms and the look of what the sea has had. (They were faceted once, like the first keepers; beside people in real clothes they read as toys.)

- **One solid form.** Each is modelled as a distance field on its skeleton's joints: ribs, shoulder blades, shins, a skull with the jaw fallen open, hands with nails; a shell with its grooves and teeth; an arm with its suckers. What's left of the clothes stands on the body as a skin of its own, folded and torn off ragged (`Wear`). It is meshed fine, then cut down to its share of triangles.
- **What hangs loose** (rags, coat tails, hair, wrack) is separate sheets (`rag`, `frond`, `locks`) on bones called `sway.*`, which the game swings as damped pendulums; no clip keys them. The three Drowned carry the same eleven, so they are still one skeleton.
- **Paint** (`dead_flesh.py`): skin with its veins, blotches and puckers, flesh where the skin has slipped, sodden wool and oilskin, weed, barnacle, shell. All of it is baked from the fine model into a colour picture, a normal map and a roughness picture (how wet each part is).
- **Weights** are solved on a plain version of the body (`solve`), and each point of the finished one takes them from the nearest place on it; the head goes whole and the hands finger by finger. Arms must hang clear of the sides (`room` in `build_bloated`), or a sheet of skin follows an arm when it lifts. If a form runs out of its box the build says `CLIPPED`.
- **Skeletons, bone names, clips and markers** are the ones the game has always used: a new body fits them.
- **The Eel's body** isn't in the GLB: `shaders/eel_body.gdshader` draws it round a line of points that `scenes/enemies/eel.gd` moves, in a skin made by `source/textures/build_eel_skin.py`.
- **Budgets** (the build prints `TRIS`): each Drowned 6,000 to 7,500 triangles, the Bloated, the Smotherer and the crab about 10,000, the squid 6,300, the Eel's head 4,300. Pictures are 1024² for the Drowned, 1536² for the big ones. A creature takes three to ten minutes to build; `--look` shows it in under one.

## Animation

`source/characters/animate.py` authors every clip in code and the build bakes them into the GLBs, solved on each character's own skeleton. It is a port of Forged in Formation's crouch solver: every frame is solved and keyed, and feet and planted hands are placed by two-bone IK, so contacts don't slide.

- Distances are in leg lengths, so steps fit each body.
- Walk, run and sprint are one-second cycles in step; their real period and speed go in the `.anims.json`.
- The keepers' clips are in `keeper_clips.py`. Besides the above they have `run_back`, `strafe_l` and `strafe_r` (cycles in step with the run, for moving one way while facing another), `aim` and `fire` (a long gun held and its kick, upper body), `swing`, `swing2` and `swing3` (forehand, backhand, overhead finisher, each with its `hit` time), `roll` (a dodge roll), `kick` (a front kick to the chest, with its `hit` time) and `die_back` and `die_front` (collapses that end lying still).
- Humanoids have finger and thumb bones. Each clip says how tightly each hand closes (`grip=` in `humanoid_set`; the default for keepers is round the boathook and the lantern's bail).
- The creatures also have, by the same names on every one of them: `run` (a fast gait whose `speed` in the `.anims.json` is the ground it really covers), `claw` (a 0.5 s attack, the blow at `hit` 0.25 s), and `die_back` and `die_front` (0.8 s collapses that end lying still, for deaths without physics; humanoids write where the `hips` end up). The Drowned add `emerge` (1.2 s, from lying to standing; `hips` is where it starts).
- `turn_l` and `turn_r` step round on the spot; their `rate` (degrees a second) goes in the `.anims.json`. Blows that land partway through a clip (`strike`, the Squid's `lunge`) write their `hit` time there too, so the game deals the damage when the clip's blow lands.
- `CharacterRig` plays the clips through an AnimationTree:
  - `locomote(speed)` picks and paces the walk, run or sprint. Standing and turning, it steps round at the rate the body turns.
  - `activity(name)` holds a looped or one-time action.
  - `shot(name)` plays a one-off: upper body for swings and flinches, the whole body for get-ups and lunges.
  - `layer(bone, euler)` adds code on top.
  - Every blend between clips eases in and out (`CharacterRig.ease_curve()`).
  - A ragdoll gets up with `getup_plan()` and `get_up(time, clip)`.
- The build prints any clip where a limb can't reach its target ("overreaches"). A few centimetres is fine.

To change a clip, edit its pose function in `animate.py` and rebuild the character.

## Surface textures

Stone, slate, roughcast, timber, iron and ground are real ones. `source/textures/build_scans.py` (Python with numpy, Pillow and scipy) makes them from [ambientCG](https://ambientcg.com)'s surfaces, which are CC0: about half of those are scans of the real thing, the rest worked up from photographs or drawn to match them. The sources are 600 MB and not in the repository; `--fetch` gets them.

```
python3 art/source/textures/build_scans.py --fetch SCANS
python3 art/source/textures/build_scans.py SCANS                    (all of them)
python3 art/source/textures/build_scans.py SCANS art/textures/scans slate harl   (only these)
python3 tools/pack_textures.py                                      (after the first import of a new kind)
```

Each kind is three pictures in `textures/scans/`:

- `<kind>_albedo.jpg`: its colour. The average is a number in the script (`WAS`), so a wall keeps the colour the game gives it whatever photograph is under it.
- `<kind>_normal.jpg`: its relief (OpenGL style, as Godot expects).
- `<kind>_orh.jpg`: red is how much sky gets into it (metals: where they're bare; setts: how firmly each is set), green how rough it is, blue how high it stands.

| Surface | What it is | Metres per tile |
|---|---|---|
| setts | granite setts, single stones cut out of three photographs of streets and laid eight hundred to a tile | 4.8 |
| flags, blocks | worn flagstones; the pier's deck and kerbs: faces of real rock cut to courses | 3.6, 3 |
| ashlar, dressed, granite | the quay's face; sills, steps and copings; the quay's coping | 2, 1.4, 1.2 |
| rubble, limewash | rubble in lime mortar, bare and whitewashed | about 2 |
| harl | whitewashed roughcast | 2.4 to 3.2 |
| slate, pantile, corrugated | roofs: twelve courses of eight; eight courses of ten; eight waves | 2.3, 2.6, 1.7 |
| brick, concrete, rust, tarfelt, hessian | the camp, 1940s | 0.5 to 1.5 |
| planks, timber, hullpaint | weathered boards (up the picture), rough-sawn timber (the grain across), a painted hull | 1.1 to 1.6 |
| grass, dirt, shingle, rock | the islands' ground | 2, 2, 1.5, 4 |

`tools/pack_textures.py` writes how they're to be imported: compressed the way a graphics card keeps them, with their smaller copies made already. Those `.import` files are the only ones in the repository.

## Cloth

What people wear is real too: seven scans of cloth and leather from [Poly Haven](https://polyhaven.com) (CC0), and three that are worked out: knitting, looped stitch by stitch, and two sheets of creases, from a sheet of cloth let ruck up (one soft, one stiff).

```
python3 art/source/textures/build_cloth.py --fetch SCANS
python3 art/source/textures/build_cloth.py SCANS                                (textures/cloth/fabrics.jpg)
blender -b -P art/source/characters/cloth_parts.py -- PARTS <model>             (what each part of a model is painted as; a minute, or several for a creature)
python3 art/source/characters/cloth_masks.py PARTS art/textures/cloth <model>   (its map, and its line in wide.json)
python3 tools/pack_textures.py                                                  (after the first import of a new one)
```

`fabrics.jpg` is ten pictures in one, five across and two down: wool, twill, canvas, linen, knitting, tweed, oilskin, leather, soft creases, sharp creases. Red and green are the slope, blue is how light. A model's map says what each part of it is made of, which way its cloth runs, how worn it is and how near a hem (the top of `cloth_masks.py` has it in full, and the list of which paint is which cloth). **Run the last two again whenever a model's built again.** How each cloth looks (how deep its weave is, how it fades, how rough, how fuzzy) is a row of numbers at the top of `shaders/cloth.gdshaderinc`.

`source/textures/build_textures.py` still draws the two finishes of what's held in the hand (wood grain and gunmetal).

How the game uses them:
- **The ground:** `shaders/terrain.gdshader` blends grass, dirt, shingle and rock by weights stored in the terrain mesh (`Terrain.layers_at`); where two meet, whatever stands higher shows. The colour comes from the painted vertex colours, and the detail and relief from the pictures. Rock is laid on from three sides so the cliffs don't smear. A layer that isn't there isn't read.
- **The quay's coping:** `QuayWorks.Stones` builds each stone (rounded edges, a hollow top, a corner gone here and there); the granite is wet when the town is (`shaders/wet_stone.gdshader`).
- **Slime:** `source/textures/build_slime.py` makes `textures/slime.png`, a sheet of eight shapes (pools, smears, spatter) with their thickness in the alpha, so `shaders/slime.gdshader` can spread a pool, light it and dry it. Hold the Town's stains and its tar trap.
- **Smoke:** `source/textures/build_smoke.py` makes `textures/smoke.png`, four billowing puffs with the way they face, their folds and their thickness, so `shaders/smoke.gdshader` can light them as lumps and thin them to rags. `FX.thick_puff()`: chimneys, burning buildings, a blast's smoke and dust. `FX.soft_puff()` is still what thin mist and gun smoke are made of.
- **Buildings and props:** `Look.textured(kind, tint, tile)` projects a surface from three sides in the object's own space, so boxes and cylinders built in code need no UVs. `Look.wood()` and `Look.stone()` wrap it for a painted colour.
- **The wet:** `Look.soak(0 to 1)` says how wet everything out of doors is (damp by day, soaked by night). The streets, the ground and the decks have it from the global `wet`; walls, roofs, timber and iron get smoother and shine (`Look.KEEPS` says how much each does).

## What's held in the hand

The guns, the boathook, the lantern and the rest are modelled in code in Blender 4.2, on a
small kit of parts (`source/props/kit.py`: lathes, tubes, bent pipes, lofted stocks, and a
table of finishes such as walnut, blued steel, brass and webbing).

```bash
B="blender -b -P"
$B art/source/props/build_guns.py  -- art/props/guns           # revolver, shotgun, Sten, harpoon gun, flamer
$B art/source/props/build_tools.py -- art/props/tools          # boathook, lantern, gas bottle, bomb, hammer, can, arrow, quiver
$B art/source/props/build_straps.py -- art/props/tools/worn art/characters/*_keeper.glb   # every keeper's straps, ganseys and all
$B art/source/props/render_gun_icons.py -- art/props/guns art/ui/guns                          # the HUD's icons
```

- They're life size, point along Blender's -Y, and carry their wear in vertex colours: worn
  edges, darker corners. `Look.held_mat()` lays wood grain or brushed metal over that.
- Empties mark where hands and other things go: `Grip`, `Fore`, `Tip`, `Hose`, `Back`.
  `Held.prop()` stands the grip on the origin and keeps the rest as markers.
- **Straps are fitted to each keeper.** `build_straps.py` lays the gas pack's straps and the
  quiver's on that keeper's own clothes, and on the gansey's. **Run it again for a keeper
  whose model changes**, or the straps will float or sink.
- Where each thing is held is in `scenes/player/carry.gd` (the story) and in
  `Fighter.LONG_GUNS` (Hold the Town). The thing is put in place first and the hands go to it.

## What's picked up, and the lifebelt

Same kit, same finishes.

```bash
$B art/source/props/build_loot.py    -- art/props/loot      # sea-glass, scrap, flask, gun crate, glands, jars, driftwood, kelp
$B art/source/props/build_harbour.py -- art/props/harbour   # the lifebelt on its post
$B art/source/props/build_defences.py -- art/props/defences # what's built in Hold the Town: a barricade in three courses, spikes, a petrol drum (whole and burst), an arc lamp, a broken board; and the diesel drum in the camp and the shed
```

- `LootLook.piece("flask", 1.7, rim)` gives one, with its finishes on and a rim of light in its
  colour. Each kind's mesh is loaded once and shared.
- The names `seaglass`, `sac` and `glow` in the kit's table of finishes get a shader each
  (`Look.GLOWS`): frosted glass, a wet skin with light under it, and what's in the jars.
- The crate's `Gun` empty is where the gun lies on the straw.
- `Look.twinkle()` is the small flash that marks something to pick up in the story.

## Older drop-ins

- `characters/all_four_keepers.glb`: the original four keepers in a lineup, from before the Blender rebuild. Not used by the game.
- `environment/island_environment.glb`: a whole-island blockout (31 × 22 m) from early on, not used; the game's island is built in code by `scenes/util/terrain.gd`.
- `source/setup_blender_scene.py`, `source/stylized_character_material.py`, `source/ISLAND_README.txt`: notes and scripts from the first art drop.
