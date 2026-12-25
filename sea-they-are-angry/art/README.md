# Art

## Characters (rigged, in the game)

Every character is built through one Blender script, `source/characters/build_characters.py` (the four keepers' own builders are in `build_keepers.py` beside it), and loaded by `scenes/util/character_rig.gd`:

```
blender -b -P art/source/characters/build_characters.py -- art/characters            # all of them
blender -b -P art/source/characters/build_characters.py -- art/characters crab squid # just these
blender -b -P art/source/characters/build_characters.py -- /tmp/out callum_keeper --preview  # with renders
```

Blender 4.2 LTS. A full rebuild takes about two minutes on a CPU. After rebuilding, re-import in Godot (`godot --headless --editor --quit --path sea-they-are-angry`).

| File | What it is | Rig |
|---|---|---|
| characters/callum_keeper.glb | Callum MacLeod, lamp keeper: navy peacoat over a cream cable-knit jumper, navy knit cap, grey beard, brass keys, green wellingtons | humanoid |
| characters/hamish_keeper.glb | Hamish Fraser, engineer: olive wax jacket, belt with a hammer, khaki trousers, steel-toe boots, red hair and beard | humanoid |
| characters/mairi_keeper.glb | Mairi Campbell, gardener and runner: green checked shirt, canvas satchel, auburn braid, green wellingtons | humanoid |
| characters/ewan_keeper.glb | Ewan Reid, the young one: navy smock with its hood down, orange life-jacket straps, dark wellingtons | humanoid |
| characters/bloated.glb | The Bloated Dead | humanoid |
| characters/smotherer.glb | The Smotherer | humanoid |
| characters/crab.glb | The Armoured Crab | body, 6 two-part legs, 2 claws |
| characters/callum_keeper.glb | Callum MacLeod, principal keeper: navy cable gansey, red watch cap, grey beard | humanoid |
| characters/hamish_keeper.glb | Hamish Fraser, engineer: boiler suit, rolled sleeves, flat cap | humanoid |
| characters/mairi_keeper.glb | Mairi Campbell, gardener and runner: waxed jacket, auburn braid, cords, wellies | humanoid |
| characters/ewan_keeper.glb | Ewan Reid, frontline: yellow oilskin coat and sou'wester | humanoid |
| characters/bloated.glb | The Bloated Dead: a drowned man swollen with seawater, a torn oilskin on one shoulder, barnacles, wrack | humanoid |
| characters/smotherer.glb | The Smotherer: tall, all bone, long black-fingered arms, a mane of wrack to its waist | humanoid |
| characters/drowned.glb | The Drowned, the horde's rank and file: a torn navy gansey, one sea boot | humanoid |
| characters/drowned_b.glb | The Drowned in a sou'wester and a long oilskin coat in strips (same skeleton and clips) | humanoid |
| characters/drowned_c.glb | The Drowned bare to the waist, ribs showing, a trawl net and wrack on him (same skeleton and clips) | humanoid |
| characters/crab.glb | The Armoured Crab: a toothed, grooved carapace, a harpoon rusted into it, one crusher claw | body, 6 two-part legs, 2 claws |
| characters/squid.glb | The Wall-Crawling Squid | mantle, 6 three-part arms |
| characters/kraken/kraken.glb (and its four pictures) | The Kraken: its head, eyelids, beak and one arm, which the game sweeps along a curve eight times over (`scenes/enemies/kraken_body.gd`). Made by `art/source/characters/build_kraken.py`, about ten minutes | none: the arms bend in a shader |
| characters/eel_head.glb | The Constrictor Eel's head (the body is a tube drawn in code) | none |
| characters/*.json | Points the game needs (eyes, mouth), in the game's model space | |
| characters/*.anims.json | The clips in each GLB: length, loop, and for walks the real period and speed; where a get-up starts | |

How the script works (the drowned and the creatures; the keepers are below):
How the script works (the keepers; the creatures are made differently, see below):

- **Bodies** come from a joint graph through Blender's skin modifier, with a radius per joint and subdivision. The same joints place the armature's bones, so the skeleton always fits.
- **Heads** are sculpted in code from a dense sphere: the jaw narrows to a chin, with a brow ridge, sunken eye sockets, cheekbones, and (for the drowned) hollow cheeks. Noses, eyelids, ears, brows, beards (a mass plus hanging clumps), hair and hats are added on top.
- **Clothing** is painted by body region (jumper, trousers, boots, skin), with extra geometry for hems, cuffs, collars, belts, pockets, coat skirts that follow the thighs, boots and soles.
- **Weights:** bodies get automatic weights; rigid parts are bound to one bone.
- **Materials** are procedural: two-colour noise with a knit, cable, weave, rib or stripe pattern. Curvature lightens raised edges and darkens creases, the way a hand-painted texture does, and a vertical grade lightens toward the head. Each character is baked with ambient occlusion into one 1024² texture, so it draws with a single material.
- **Coordinates:** Z up, facing -Y, left is +X (bones named `.L`). Godot sees +Y up, facing +Z; `CharacterRig` turns the model round to face -Z.

### The keepers

`build_keepers.py` builds the keepers to `docs/concept/keepers_reference_sheet.png`, faceted and flat-shaded:

- **Forms, then facets.** Each garment is a sweep of cross-sections along the bones (a coat is stacked sections that know their own surface, so pockets, buttons, belts and straps are laid on it). Cloth folds are pushed in as ridged noise, then the form is cut down to several hundred triangles. Heads, boots, hair and beards are overlapping shapes fused into one skin first.
- **Pieces.** A keeper is one mesh of separate pieces (coat, sleeves, trousers, boots, hands with fingers and a thumb, head, hair, kit). Weights come from the joints (`w_torso`, `w_arm`, `w_leg`, `w_boot`), so nothing needs to be watertight.
- **Paint.** One flat colour per material, times a tone painted on (`paint_tone`): each facet its own, creases darker, raised edges and folds worn lighter, the colour patchy, and grime where it gathers (boot soles and tops, knees, cuffs, hems: `grime_of`). Ambient occlusion is baked on top. The cable knit and the checks are the only patterns.
- **Parts.** UV2 carries each triangle's part (`PARTS`, the same list as `scenes/people/outfits.gd`): that is how the villagers' outfits repaint or take off a coat, a collar, a satchel.
- **Rounded off.** Pieces are smooth-shaded, with an edge kept hard only where faces turn more than 40 degrees (`soften`): a fold, a hem, where panels meet. `DETAIL` sets how many triangles each piece keeps.
- **Wear, in the texture.** A third bake marks where the surface turns sharply; out in the open those edges are rubbed pale, down in a fold they hold the dirt, and a fine grain goes over everything.
- **Sway bones.** Cloth and hair that should swing hang on extra bones called `sway.*` (`sway()`, `skirt_bones`): coat skirts, Hamish's hammer, Mairi's braid (a chain of three) and satchel, Ewan's hood and strap ends. Each is parented to the body bone it hangs from and lies along the cloth, tail to the free end; the cloth is weighted to it with a falloff from the attached edge. No clip keys them (`unkey_sway` takes them out of the exported clips): the game swings them.
- **Size.** Built at 1.76 m and scaled per keeper; about seven and a half heads tall; about 8,000 triangles each.
### The creatures: faceted, painted from clay

The creatures follow the concept sheet (`docs/concept/keepers_reference_sheet.png`): angular planes, colour painted by hand with dark creases and worn light edges. They are built the way a low-poly sculptor works (the `lp_` helpers in `build_characters.py`):

- **Clay.** A detailed model of overlapping solid parts: a skin-modifier figure with real anatomy (`lp_figure`: collar bones, forearms and calves that swell, a heel and a ball to the foot), plus lumps, bellies, ribs cut in (`lp_shape`), hems and folds where cloth is lifted off the skin (`lp_dress`), teeth, barnacles. Each part has a painted material (`cmat`: two tones in broad blotches, mottling, flecks, worn edges, a little painted top light).
- **Low-poly.** `lp_fuse` voxel-remeshes the clay into one skin and collapses it to the triangle budget, which gives the planar, faceted look and keeps the silhouette. `lp_cut` puts edge loops through elbows and knees so they bend. Thin things a remesh would lose are modelled directly: fingers (`lp_hand`), legs and tentacles (`lp_loft`), and cloth (`lp_cloth`: a sheet with thickness that hangs free from a line on the body, rucked into folds, ending in a torn edge; `lp_frond` for wrack).
- **Shading.** `lp_soft` smooth-shades the broad surfaces (flesh, shell, cloth) and keeps a hard edge wherever faces meet at more than about 40 degrees: creases, the rims of cloth, plates, claws, teeth.
- **Sway bones.** Cloth, wrack and hair hang from bones named `sway.*` (`lp_sway`, `lp_hang`): each is parented to the body bone it hangs from (or to the sway bone above it, a chain of up to three), lies along the thing it carries with its tail at the free end, and takes the free part's weight with a smooth falloff. The game swings them as damped pendulums; no clip keys them (the build strips their channels from the GLB), so at rest they hang as modelled. The three Drowned carry the same eleven, so they are still one skeleton.
- **Paint.** `lp_bake` ray-casts the clay's colour and ambient occlusion onto the low-poly's one texture, so detail the triangles cannot hold (ribs, wrinkles, knit, grooves in a shell) is painted in. Each facet's value is then nudged a little, like brushwork.
- **Weights.** The fused skin gets automatic weights (with a by-distance fallback); direct parts follow named bones (`lp_bind`, `bind_rigid`). Skeletons, bone names and marker names are unchanged from the earlier models, so the game needs no change to load them.
- **Budgets** (the build prints `TRIS name n`): Bloated, Smotherer, Squid at or under 8,000 triangles; Crab 6,600; each Drowned 4,000. Textures are 1024² (512² for the Drowned).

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

`source/textures/build_textures.py` (plain Python with numpy and Pillow) generates every tiling surface texture into `textures/`: a colour map and a normal map each, all seamless.

```
python3 art/source/textures/build_textures.py art/textures
```

| Texture | What it is | Metres per tile |
|---|---|---|
| grass | meadow turf, clumps and blades | 2 |
| dirt | worn earth with pebbles | 2 |
| shingle | rounded beach pebbles in sand | 1.5 |
| rock | cliff rock: bedding, cracks, lichen | 4 |
| slate | roof slates in courses, lips down the slope | 1 (5 courses) |
| harl | whitewashed roughcast render | 1.2 |
| rubble | rubble stonework in lime mortar | 1.3 to 1.5 |
| planks | weathered boards | 0.6 to 0.9 |
| granite | grey and pink granite worked with a pick: the quay's coping, the anchor's plinth, the mooring rings' stones | 1.2 |

How they're made:
- Heights come from periodic noise (filtered white noise) and wrapped Voronoi cells.
- The normal maps are taken from those heights (OpenGL style, as Godot expects).
- The colour maps are painted from the same cells, so the paint and the relief agree.
- `textures/terrain.json` records the ground layers' mean colours, which the terrain shader divides by.

How the game uses them:
- **The ground:** `shaders/terrain.gdshader` blends grass, dirt, shingle and rock by weights stored in the terrain mesh (`Terrain.layers_at`). The colour comes from the painted vertex colours, and the detail and relief from the textures. Rock is projected from three sides so the cliffs don't smear.
- **The quay's coping:** `QuayWorks.Stones` builds each stone (rounded edges, a hollow top, a corner gone here and there); the granite is wet when the town is (`shaders/wet_stone.gdshader`).
- **Slime:** `source/textures/build_slime.py` makes `textures/slime.png`, a sheet of eight shapes (pools, smears, spatter) with their thickness in the alpha, so `shaders/slime.gdshader` can spread a pool, light it and dry it. Hold the Town's stains and its tar trap.
- **Smoke:** `source/textures/build_smoke.py` makes `textures/smoke.png`, four billowing puffs with the way they face, their folds and their thickness, so `shaders/smoke.gdshader` can light them as lumps and thin them to rags. `FX.thick_puff()`: chimneys, burning buildings, a blast's smoke and dust. `FX.soft_puff()` is still what thin mist and gun smoke are made of.
- **Buildings and props:** `Look.textured(kind, tint, tile)` projects a texture from three sides in the object's own space, so boxes and cylinders built in code need no UVs. `Look.wood()` and `Look.stone()` wrap it for a painted colour.

## What's held in the hand

The guns, the boathook, the lantern and the rest are modelled in code in Blender 4.2, on a
small kit of parts (`source/props/kit.py`: lathes, tubes, bent pipes, lofted stocks, and a
table of finishes such as walnut, blued steel, brass and webbing).

```bash
B="blender -b -P"
$B art/source/props/build_guns.py  -- art/props/guns           # revolver, shotgun, Sten, harpoon gun, flamer
$B art/source/props/build_tools.py -- art/props/tools          # boathook, lantern, gas bottle, bomb, hammer, can, arrow, quiver
$B art/source/props/build_straps.py -- art/props/tools/worn art/characters/callum_keeper.glb   # one keeper's straps
$B art/source/props/render_gun_icons.py -- art/props/guns art/ui/guns                          # the HUD's icons
```

- They're life size, point along Blender's -Y, and carry their wear in vertex colours: worn
  edges, darker corners. `Look.held_mat()` lays wood grain or brushed metal over that.
- Empties mark where hands and other things go: `Grip`, `Fore`, `Tip`, `Hose`, `Back`.
  `Held.prop()` stands the grip on the origin and keeps the rest as markers.
- **Straps are fitted to each keeper.** `build_straps.py` lays the gas pack's straps and the
  quiver's on that keeper's own clothes. **Run it again for a keeper whose model changes**,
  or the straps will float or sink.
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
