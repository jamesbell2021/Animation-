# Credits

**Sea They Are Angry**, a 3BL_Indie game.

Made by James, Aaron, Connor and Bonnie.

- Fonts: IM FELL English by Igino Marini (SIL OFL 1.1) and Special Elite by Astigmatic (Apache 2.0). See `fonts/CREDITS.md`.
- The music and most of the sounds are synthesised in code (`art/source/music/build_music.py`, `autoload/audio.gd`). Twenty of the sounds (the sea, the wind, the rain, the gulls, the bells, the foghorn and others) are recordings, every one CC0 or public domain: each is listed with its source and licence in [docs/SOUND_CREDITS.md](docs/SOUND_CREDITS.md).
- The stone, slate, roughcast, timber, iron and ground surfaces are made from ambientCG's (ambientcg.com, CC0 1.0), and the cloth from Poly Haven's scans (polyhaven.com, CC0 1.0).
- Some of the movement is adapted from the **Open Motion Project by ACCAD/The Ohio State University**, which is licensed under a [Creative Commons Attribution 3.0 Unported License](https://creativecommons.org/licenses/by/3.0/). We changed it: see the table.
- Made with Godot Engine (godotengine.org/license).

The in-game credits screen (title menu → Credits) and the 3BL_Indie splash live in `studio/`.

## Third-party material

| What | Where | Licence |
|---|---|---|
| Godot Engine 4.3 | the engine the game runs on | MIT (godotengine.org/license) |
| IM FELL English, IM FELL English SC | `fonts/`, titles and warnings | SIL Open Font License 1.1 (Igino Marini) |
| Special Elite | `fonts/`, the logbook text and the default interface font | Apache 2.0 (Astigmatic) |
| Surfaces from ambientCG | `art/textures/scans/`, made from them by `art/source/textures/build_scans.py` (which names each one) | CC0 1.0 (docs.ambientcg.com/license) |
| Scans of cloth and leather from Poly Haven | `art/textures/cloth/fabrics.jpg`, made from them by `art/source/textures/build_cloth.py` (which names each one; the knitting and the creases in it are ours) | CC0 1.0 (polyhaven.com/license) |
| Captured movement: three takes ("E3 Cross Left", "E4 Cross Right" and "E14 Body Cross Right", second male performer) from the [Open Motion Project by ACCAD/The Ohio State University](https://accad.osu.edu/research/motion-lab/mocap-system-and-data) | the boathook's three blows, on every keeper and villager (`swing`, `swing2`, `swing3`; as poses of our own rig in `art/source/characters/moves/`) | [Creative Commons Attribution 3.0 Unported](https://creativecommons.org/licenses/by/3.0/). Changed: trimmed, timed again and fitted to our own skeleton, with the right arm, the hook and the feet made anew over the captured body |
| Captured movement: two takes ("B3 Walk", second male performer, and "C03 Run", first male performer) from the same project | how every keeper and villager walks, runs and sprints (`walk`, `run`, `sprint`; in the same folder) | The same licence. Changed: one round of each cut out and made to join up, paced and stretched to the game's speeds, fitted to our own skeleton, and given arms of our own that carry the lantern and the hook |
| Twenty recorded sounds | `audio/` (every `.ogg` not named `music_`) | CC0 or public domain, each listed in `docs/SOUND_CREDITS.md` |

Everything else in the game (models, the other textures, the rest of the animation, music, the other sounds, code) was made for it by the team. The code is MIT and the assets are reserved: see `LICENSE`. Add a row above for anything that comes in from outside, with its licence, before it is committed.

