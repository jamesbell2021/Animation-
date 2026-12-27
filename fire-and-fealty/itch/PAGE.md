# itch.io page: Fire & Fealty

`python3 tools/itch_pack.py` puts the builds, the pictures and this text in one zip, with `START-HERE.html` to work through.

What to change on https://gamesdevnisite.itch.io/fire-and-fealty for the tabletop version. The builds can be sent with
butler; everything else on this sheet is set by hand at **Dashboard > Fire & Fealty > Edit game**, because itch.io has
no other way to change it.

## Do these first

1. **Uploads:** on the new web build tick **This file will be played in the browser**, and untick it on the old one.
   Players keep getting the old game until this is done.
2. **Cover image:** `cover-630x500.png`
3. **Screenshots:** `1-siege.png` to `6-through-the-gate.png`; take the older ones down.
4. **Short description** and **Description:** below.
5. Save, open the page and play it.

## Fields

| Field | Value |
|---|---|
| Title | Fire & Fealty |
| Short description | Medieval skirmishes fought with painted lead figures on a table in 1986. For one or two players. |
| Kind of project | HTML |
| Genre | Strategy |
| Tags | `turn-based-strategy`, `medieval`, `tabletop`, `wargame`, `hex-based`, `miniatures`, `psx`, `retro`, `local-multiplayer`, `godot` |

If the page lists online multiplayer anywhere (tags, or *Multiplayer* under More information), take it off.

## Embed options

| Setting | Value |
|---|---|
| Embed in page | Manually set size, **1280 x 720** |
| Fullscreen button | On |
| Mobile friendly | On, orientation **Any**, once you've tried it on your own phone |
| Automatically start on page load | Off |
| Enable scrollbars | Off |
| SharedArrayBuffer support | Off (not needed) |

## Description

```
The table is laid, the figures are painted, and somebody has set fire to the barn.

Fire & Fealty is a turn-based medieval skirmish for one or two players, fought with painted lead miniatures on somebody's table in 1986, with the telly on in the corner and crisps by the dice. Pick your figures up, put them down, roll the die, and leave the fallen where they drop.

THIS IS A NEW VERSION
The neon original has been rebuilt as a tabletop battle. The rules and all nine battles are the same; everything you see and hear is new. Online play isn't in this version: it's you against the computer, or two people at one screen.

HOW IT PLAYS
- Each turn has six steps: loose arrows, shoot crossbows and guns, move, loose again, fight, and get the stunned back on their feet.
- Bowmen shoot twice a turn. Crossbows hit harder, but a crossbowman who shoots stands still.
- Hand cannons hit hardest of all, take a turn to reload, and sometimes go off in the gunner's face.
- Trees, scrub, doorways and stone walls all change the odds. Lean down to table height to see what your archer can see.
- Fire arrows light trees and thatch. Fire spreads, smoke blinds, and anyone indoors runs or burns.

NINE BATTLES ON FOUR BOARDS
- Tax Day
- Sir Gilbert's Bad Day
- Ambush at the Copse
- The Poacher's Run
- Meeting at the Pool
- The Brothers' Quarrel
- The Siege of Blackthorn
- Escalade at Dawn
- The Great Assault

The last three are fought over a castle, with ladders, a battering ram, bombards and trebuchets.

ON THE TABLE
- Every figure is sculpted and painted, and has a name, a face and a second sculpt for when it is wounded
- Walls crack, lose their battlements and come down where the shot lands
- A 1980s room to look round
- A ten-sided die that rolls the real result in the tray
- Lute, shawm and drum music, with a tune for each board
- A sharp, steady picture, or a 1997 console look with its wobble and dither: your choice
- Mouse, keyboard, touch or gamepad
- Your battle is saved as you play

NEW HERE?
Start with Sir Gilbert's Bad Day: a handful of figures and one very cross knight. How to play has the full rules.

Inspired by a game my brother and I loved and played together in the 1980s. Happy memories.

Inspired by the rules of Cry Havoc (Standard Games, 1981). Fire & Fealty is an independent fan remake, not connected with the original's makers or publisher.

Made by 3BL_Indie.
```

## Install instructions

```
IN YOUR BROWSER
Press Run game, then Play. The first load is about 37 MB.

WINDOWS (64-bit)
Unzip and run FireAndFealty.exe. The game isn't code-signed, so Windows may show "Windows protected your PC": choose More info, then Run anyway.

LINUX (64-bit)
Unzip and run ./FireAndFealty.x86_64
```

## AI disclosure

itch.io asks whether the project contains the output of generative AI. The declaration is yours to make; the facts are:

- **Code and text:** written with Claude Code.
- **Graphics and sound:** no image or audio generators. The figures, textures, sound effects and arrangements of the
  tunes are made by program code that was written with Claude.

## Theme (Edit theme, on the game's page)

| Setting | Value |
|---|---|
| Banner | `banner-960x300.png` |
| Background image | `background-tile.png`, set to repeat |
| Embed background | `embed-1280x720.png` (behind the Run game button) |
| Background | `#0B0605` |
| Background 2 (the panel) | `#1C110D` |
| Text | `#F3E3BD` |
| Links | `#FFBD4D` |
| Buttons | `#B3261E` |

## Devlog post for 1.2.2

```
1.2.2: new figures, broken walls and a room from 1986

Everything on the table has been made again, and so has the room around it.

- New figures. Every one is sculpted afresh in the heroic 28mm style, with a proper face, folds in the cloth and a painted base.
- Wounded figures. Anyone who is hurt is swapped for a wounded sculpt, so you can see who is in trouble without asking.
- A board to match. Ground, walls, thatch, trees and water are carved and painted the same way as the figures.
- Walls that break. Each hit leaves a hole, cracks and rubble. Battlements go next, and a breached stretch comes down in a heap.
- A room from 1986. Swing the camera round for the telly, the computer, the hi-fi and the arcade machine.
- A better die. The ten-sided die is recut, with every number whole and easy to read, and it rolls like a real one.
- A clearer picture on slow machines. The game still draws less when a computer struggles, but it now goes a little soft instead of blocky.
- Miss the old look? Options, Picture, 1997 console still gives you the low resolution, the dither and the wobble.

The rules haven't changed, and a battle saved in the last version still loads. The download is bigger, and the game asks more of a graphics card: if it runs slowly, turn the picture down in Options.
```
