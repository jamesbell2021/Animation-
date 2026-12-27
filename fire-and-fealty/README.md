# Fire & Fealty: Tabletop

The medieval hex skirmish *Fire & Fealty*, remade as a battle fought with painted lead figures on hand-made terrain, on
a table in somebody's front room in June 1986. Nine battles on four boards, against the computer or a
friend at the same table. Godot 4.3, GDScript, GL Compatibility renderer.

The rules are the original's, unchanged. What's new is everything you see and hear.

## Running it

Open `project.godot` in Godot 4.3 and press F5. The first time, let the editor finish importing.

The sounds are in Git LFS, so clone with Git LFS installed (or run `git lfs pull`). On the very first
import Godot reports once that it can't find the font; that's only because it hasn't imported it yet.

Builds (needs the 4.3 export templates; make the folders first):

```
godot --headless --path . --export-release Web     build/web/index.html
godot --headless --path . --export-release Windows build/windows/FireAndFealty.exe
godot --headless --path . --export-release Linux   build/linux/FireAndFealty.x86_64
```

For itch.io, zip the *contents* of `build/web` and tick "This file will be played in the browser". The build is
single-threaded, so it doesn't need the SharedArrayBuffer option. `itch/PAGE.md` has the page text and settings, with the pictures beside it.
`python3 tools/itch_pack.py` puts the three builds, the pictures, the text and a page of steps into one zip in `build`.

`python3 tools/site_pack.py ../../gamesdevni-site` puts the browser version and the two downloads into a checkout of the
studio's website, in `fire-and-fealty/play` and `fire-and-fealty/downloads`. The browser version there shares Costa
Chaos's copy of the Godot 4.3 engine, and the script stops if the two are ever different.

To have GitHub test, build and upload a new version: change `config/version` in `project.godot`, write the same number
in `itch/VERSION`, and push. `.github/workflows/fire-and-fealty.yml` does the rest, once the repository has the secret
`BUTLER_API_KEY`. It uses its own channels (`tabletop-web`, `tabletop-windows`, `tabletop-linux`), so the original
game's files stay as they are.

`web/shell.html` is the loading page. Its Play button is there for a reason: phones only allow sound that starts
inside a tap. For a host that won't take a 35 MB file, `python3 tools/pack_page.py build/web build/page` cuts the
engine into pieces and the same page joins them again.

## Controls

| | Mouse and keys | Touch | Gamepad |
|---|---|---|---|
| Pick up, choose a target | Left click | Tap (tap twice to confirm) | A |
| Put down | Right click, Esc | Tap empty ground | B |
| Slide the table | Drag, WASD | One finger | Left stick |
| Turn and tilt | Right drag, Q and E | Two fingers | Right stick, LB and RB |
| Lean in and out | Wheel | Pinch | Triggers |
| Next figure | Tab | Button | Y |
| Take back a move | U | Button | Back |
| End the step | Enter | Button | X |
| Hurry the computer | Space, or click | Tap | A |

The full list is in the game under How to play, Controls.

## How it's put together

```
core/      the rules: no nodes, no drawing, no clock
view/      the table: everything you see
autoload/  settings and sound
data/      boards, figures, battles and combat tables as JSON
figures/   the fifty-two sculpts, made by tools/miniatures
scenery/   the trees, bushes, tufts and stones, made by tools/make_pieces.py
shaders/   the paint, the lamps, and the console's faults
tools/     sculpt the figures, make the textures, sounds and icon; split the web build
web/       the loading page
tests/     see below
```

**Rules and table never mix.** `Battle` changes instantly when a move is made and appends what happened to `events`
(`{"k": "kill", "id": 7, ...}`). `Playback` then acts those events out, one after another, at whatever speed the
player likes. When it finishes, `Table.sync()` puts every figure exactly where the rules say it is, so an animation
that goes wrong can never change the game. Undo, saving, the computer player and the tests all work on `Battle` alone.

**One way in.** The mouse, touch, gamepad and the computer player (`Captain`) all call the same `Battle` methods, and
those check legality themselves.

**Figures are sculpted in code, then cast.** `tools/miniatures` builds each one as a solid in the heroic 28 mm manner
(big hands, big heads, deep folds), carves it out of a grid, thins it, unwraps it and paints it the way a painter
would: a base coat, a dark wash that settles in the folds, and a dry brush over what stands proud. The result is one
`.glb` per sculpt with a tone sheet (light and dark, plus which parts take the side's colours) and a form sheet (the
fine carving the thinned mesh lost). `figures/thin_out.gd` gives each its four coarser copies as Godot imports it, so
a figure across the table costs a fraction of one under your nose. In the game `Miniature` picks the sculpt for a fighter's
kit and state (whole, wounded, mounted, unhorsed, fallen, carrying a ladder) and paints it in its side's colours, with
skin, hair and leather from its name. Making them all again takes about six minutes on four cores:

```
pip install numpy scipy numba scikit-image pillow xatlas meshoptimizer
python3 tools/miniatures/make.py            # or name the ones you want
```

**The board is built to match.** `BoardBuilder` carves it from hewn blocks (`MeshKit.block`), and sets down copies of
ready-made trees and stones (`MeshKit.stamp`). Its surfaces are modelled blade by blade and stone by stone in
`tools/make_scenery.py`, then washed and dry-brushed like the figures, and come as a colour sheet and a form sheet. A
castle is some 150,000 triangles, but only a few hundred different blocks: `MeshKit` keeps each one it has cut, so
carving a breach takes a frame or two.

**Walls wear down.** How battered a stretch looks is hits taken over hits it can stand (`BoardBuilder._worn`): first craters,
cracks and a broken ledge, then battlements knocked to stumps and planks stove in, and at the end a breach, where the
rampart is a heap of its own blocks between two torn ends. Nothing about it is stored: it is carved from the rules' own count.

**The room** is `Den`: one mesh for what the lamps fall on and one for what shines by itself, in one texture sheet from
`tools/make_room.py`. Everything in it (the computer, the games, the bands, the pop) is made up.

**The light** (`shaders/`) is worked out by the shader and nothing else: one lamp over the table and the four nearest
fires for the battle, eight fixed lamps for the room.

**What keeps it steady when the camera turns:**

- `MeshKit.dress` cuts each sheet into a texture array, one swatch to a layer with its own smaller copies, so blending
  never mixes a swatch with its neighbour;
- `steady.gdshaderinc` keeps the inside of a texel flat and blends across the line between two of them over exactly one
  pixel, so lines slide instead of hopping;
- a long thin face takes only a strip of its swatch (`MeshKit.quad`), so no texels are crushed into a sliver;
- edges have four samples a pixel, and the picture is drawn at twice the size of the window and averaged down. This
  does the most good and costs the most, so a machine that can't keep it up gets the window's own size, and a really
  slow one a little less, blended up to fit so it goes soft and never blocky (`Game._watch_speed`, `screen.gdshader`);
- smoke and lifted roofs are truly see-through, not stippled.

**A 1997 console's faults** are under Options, together as "1997 console" or one by one. They all twinkle in a turn,
which is why they start switched off: 64-texel surfaces with one texel picked per pixel, and no smooth edges; vertices snapped to whole pixels
(they slide along their own faces to get there, which keeps thin layers from trading places: `snap.gdshaderinc`);
textures mapped without perspective correction, blended at 75%; and fifteen-bit colour with a 4 x 4 ordered dither.
The picture is always blown up by a whole number, so every pixel is the same size.

## Tests

```
godot --headless --path . -s tests/parity_test.gd -- siege        rules, against recordings of the original
godot --headless --path . -s tests/save_test.gd                   a saved battle carries on identically
godot --headless --path . -s tests/layers_test.gd                 no two surfaces in the same place
godot --headless --path . res://tests/dice.tscn                    flat faces, whole numbers, the right one on top
godot --headless --path . res://tests/input_test.tscn -- --no-splash           real clicks, keys and taps
godot --headless --path . res://tests/playthrough.tscn -- --no-splash --play=tax,siege   whole battles through the view
```

`layers_test` looks for faces that lie in exactly the same place, which flicker, on every board, whole and battered
(`tests/wreck.gd`), and in the room.
`flicker` turns the camera by a fraction of a pixel a frame and measures how much the finished picture jumps about; it
needs a display, and `--set=smooth:0,wobble:1` compares other picture settings.

`parity_test` replays 63 games, seven of each battle, and compares a hash of the whole state after every action with
one recorded from the original JavaScript: 23,954 states, no differences.

`-- --battle=siege --seed=4 --players=cc` on the command line starts a battle straight away (`h` human, `c`
computer, red first).

## Differences from the original

- Online play isn't here. The original's ran through a relay on its web page, and that hasn't been ported.
- A riderless horse is taken off the table. It had no effect on the rules.

See [CREDITS.md](CREDITS.md).
