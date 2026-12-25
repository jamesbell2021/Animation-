# Fire & Fealty: Tabletop

The medieval hex skirmish *Fire & Fealty*, remade as a battle fought with painted lead figures on a war-table and
drawn the way a 1997 console would have drawn it. Nine battles on four boards, against the computer or a friend at
the same table. Godot 4.3, GDScript, GL Compatibility renderer.

The rules are the original's, unchanged. What's new is everything you see and hear.

## Running it

Open `project.godot` in Godot 4.3 and press F5. The first time, let the editor finish importing.

The textures and sounds are in Git LFS, so clone with Git LFS installed (or run `git lfs pull`). On the very first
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
shaders/   the PlayStation part
tools/     make the textures, sounds and icon; split the web build
web/       the loading page
tests/     see below
```

**Rules and table never mix.** `Battle` changes instantly when a move is made and appends what happened to `events`
(`{"k": "kill", "id": 7, ...}`). `Playback` then acts those events out, one after another, at whatever speed the
player likes. When it finishes, `Table.sync()` puts every figure exactly where the rules say it is, so an animation
that goes wrong can never change the game. Undo, saving, the computer player and the tests all work on `Battle` alone.

**One way in.** The mouse, touch, gamepad and the computer player (`Captain`) all call the same `Battle` methods, and
those check legality themselves.

**Figures are sculpted in code.** `Sculptor` builds each one from boxes, tapers and cones with vertex colours and one
shared texture, 260 to 814 triangles each, and caches the mesh. Two men in the same kit are given different faces
and stances from their names.

**What makes it look like a PlayStation** (`shaders/`):

- the 3D is drawn at about 360 lines and blown up without smoothing, by a whole number, so every pixel is the same size;
- vertices snap to whole pixels of that picture, so models shiver as the camera moves (they slide along their own
  faces to get there, which keeps thin layers from trading places: `snap.gdshaderinc`);
- textures are mapped without perspective correction, so they swim (blended at 75%, because all of it is hard to play
  chess on);
- far away, textures switch to smaller copies of themselves, so grass and stone don't boil;
- light is worked out per vertex, from one lamp and the four nearest fires;
- colour is cut to fifteen bits with a 4 x 4 ordered dither.

All of it can be turned up, down or off under Options.

## Tests

```
godot --headless --path . -s tests/parity_test.gd -- siege        rules, against recordings of the original
godot --headless --path . -s tests/save_test.gd                   a saved battle carries on identically
godot --headless --path . -s tests/layers_test.gd                 no two surfaces in the same place
godot --headless --path . res://tests/input_test.tscn -- --no-splash           real clicks, keys and taps
godot --headless --path . res://tests/playthrough.tscn -- --no-splash --play=tax,siege   whole battles through the view
```

`layers_test` looks for faces that lie in exactly the same place, which flicker, on every board and figure.
`flicker` counts the pixels that change and change back as the camera creeps along; it needs a display.

`parity_test` replays 63 games, seven of each battle, and compares a hash of the whole state after every action with
one recorded from the original JavaScript: 23,954 states, no differences.

`-- --battle=siege --seed=4 --players=cc` on the command line starts a battle straight away (`h` human, `c`
computer, red first).

## Differences from the original

- Online play isn't here. The original's ran through a relay on its web page, and that hasn't been ported.
- A riderless horse is taken off the table. It had no effect on the rules.

See [CREDITS.md](CREDITS.md).
