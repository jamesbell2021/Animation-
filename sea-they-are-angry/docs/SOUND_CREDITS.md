# Sound credits

Most of the game's sounds are still made in code (`autoload/audio.gd`). The ones
listed here are recordings: `audio/<key>.ogg` is played in place of the made sound
with the same key (see `_build_all()`).

Every recording below is **CC0 or public domain**. Nothing here needs attribution,
but the people who made the recordings are named anyway. The licence column is the
wording read from the source on **10 November 2026**:

- **Wikimedia Commons**: the `LicenseShortName` / `License` / `UsageTerms` fields from
  the Commons API (`action=query&prop=imageinfo&iiprop=extmetadata`), and the licence
  template on the file's own page.
- **OpenGameArt**: the "License(s)" field on the entry's page.

If a file is added or swapped, add its row here before it is committed, with the
licence read from the source page, not guessed.

## Recordings in the game

| Key | What the recording is | Source page | Author / uploader as given | Licence as read |
|---|---|---|---|---|
| `waves` (loop) | Surf on the shore of Lake Ontario at Webster, New York (shotgun microphone, 2008) | https://commons.wikimedia.org/wiki/File:Waves.ogg | Dsw4 (own work) | "Public domain" / `pd` / "Public domain"; page template `{{PD-self}}` |
| `wave_crash` | One wave breaking, from the same recording | https://commons.wikimedia.org/wiki/File:Waves.ogg | Dsw4 (own work) | as above |
| `wind` (loop) | Wind at Fisterra (Cape Finisterre), Galicia | https://commons.wikimedia.org/wiki/File:Vento_fisterra.ogg | Escoitar.org (own work) | "Public domain" / `pd` / "Public domain"; page template `{{PD-self}}` |
| `wind` (second layer, quiet) | Wind howling in a building | https://commons.wikimedia.org/wiki/File:Howling_wind.ogg | Tvabutzku1234 (own work) | "CC0" / `cc0` / "Creative Commons Zero, Public Domain Dedication"; page template `{{self\|Cc-zero}}` |
| `rain` (loop) | Rain recorded at a window ("Rain (loopable)", file `2.ogg`) | https://opengameart.org/content/rain-loopable | Ylmir | "License(s): CC0" |
| `gull_call` | Herring gull (*Larus argentatus*), Long Island, USA, September 1999: a single mew ("Gull 1", PDSounds record 241) | https://commons.wikimedia.org/wiki/File:Gull_1.ogg | avphillips | "Public domain" / `pd` / "Public domain"; page templates `{{PD-author\|avphillips}}`, `{{PD-pdsounds.org}}` |
| `gull_laugh` | The same bird's long call, from the same recording | https://commons.wikimedia.org/wiki/File:Gull_1.ogg | avphillips | as above |
| `gull_alarm` | Herring gull, Damariscotta Falls, Maine, USA, April 1998 ("Gull 2", PDSounds record 242) | https://commons.wikimedia.org/wiki/File:Gull_2.ogg | avphillips | "Public domain" / `pd` / "Public domain"; page templates `{{PD-author\|avphillips}}`, `{{PD-pdsounds.org}}` |
| `foghorn`, `foghorn_short` | The original diaphone foghorn at East Brother Island Lighthouse, California, recorded March 2024 | https://commons.wikimedia.org/wiki/File:Original_foghorn_at_East_Brother_Island_Lighthouse.ogg | Elwood P. Dowd (own work) | "CC0" / `cc0` / "Creative Commons Zero, Public Domain Dedication"; page template `{{self\|cc-zero}}` |
| `boat_horn` | Fog signal near the Nordschleuse lock, Bremerhaven, Germany | https://commons.wikimedia.org/wiki/File:Fog_signal_Bremerhaven.ogg | Tvabutzku1234 (own work) | "CC0" / `cc0` / "Creative Commons Zero, Public Domain Dedication"; page template `{{self\|Cc-zero}}` |
| `camp_bell` | An old school hand bell being rung ("Old school bell - 1", PDSounds record 688) | https://commons.wikimedia.org/wiki/File:Old_school_bell_1.ogg | ezwa | "Public domain" / `pd` / "Public domain"; page templates `{{PD-author\|ezwa}}`, `{{PD-pdsounds.org}}` |
| `kirk_bell`, `bell` | A small bronze bell (about 13 cm across, 15 cm high) struck by hand ("striking a Bell (15cm large)", PDSounds record 517); two different strokes | https://commons.wikimedia.org/wiki/File:Striking_a_bell_15cm_large.ogg | stephan | "Public domain" / `pd` / "Public domain"; page templates `{{PD-author\|stephan}}`, `{{PD-pdsounds.org}}` |
| `knock` | Knocking on wood or a door ("Knocking on Wood or Door", PDSounds record 198) | https://commons.wikimedia.org/wiki/File:Knocking_on_wood_or_door.ogg | stephan | "Public domain" / `pd` / "Public domain"; page templates `{{PD-author\|stephan}}`, `{{PD-pdsounds.org}}` |
| `generator` (loop) | A diesel lawnmower running, 30 May 2007 ("Lawnmover, Diesel", PDSounds record 286) | https://commons.wikimedia.org/wiki/File:Lawnmover_diesel.ogg | stephan | "Public domain" / `pd` / "Public domain"; page templates `{{PD-author\|stephan}}`, `{{PD-pdsounds.org}}` |
| `shotgun` | One gunshot outdoors, with its echo (file `Unkown.wav` from "Gunshots") | https://opengameart.org/content/gunshots | kurt | "License(s): CC0"; "Copyright/Attribution Notice: None needed." |
| `glass` | Glass breaking (files `bfh1_glass_breaking_01.ogg` and `bfh1_glass_breaking_06.ogg` from "75 CC0 breaking / falling / hit sfx") | https://opengameart.org/content/75-cc0-breaking-falling-hit-sfx | rubberduck | "License(s): CC0" |
| `hammer` | A hammer blow on wood with a hammer blow on metal over it (files `wood_hammer_01.ogg` and `hammer_04.ogg` from "100 CC0 metal and wood SFX") | https://opengameart.org/content/100-cc0-metal-and-wood-sfx | rubberduck | "License(s): CC0" |
| `splash` | Something heavy hitting the sea ("Ocean splash", file `cannon_miss_0.ogg`) | https://opengameart.org/content/ocean-splash | Thimras | "License(s): CC0" |
| `step` | One step on gravel (file `gravel.ogg` from "Different steps on wood, stone, leaves, gravel and mud") | https://opengameart.org/content/different-steps-on-wood-stone-leaves-gravel-and-mud | TinyWorlds | "License(s): CC0" |

The Commons files marked "PDSounds" came to Commons from pdsounds.org. Their pages
carry the template `{{PD-pdsounds.org}}`, which reads: "This audio file come from
pdsounds.org and has been released into the public domain by its author."

## Made in code

Everything else is made in code, including what lives round the rock and the harbour
(`gannet`, `puffin`, `seal`, `curlew`, `oystercatcher`, `porpoise_blow`, `whale_blow`,
`wings`, `fish_jump`) and the place itself (`lap`, `halyard`, `rope_creak`, `far_moan`).

## What was done to them

All of it with ffmpeg; nothing was added that is not in the table.

- Each file is a short cut from the recording, mixed to one channel at 44.1 kHz,
  with rumble below 30 Hz removed, short fades at each end of the one-shots, its
  level set against the made sound it replaces (peak no higher than -1 dBFS), and
  encoded as Ogg Vorbis (quality 5).
- The loops (`waves`, `wind`, `rain`, `generator`) are 14 to 22 s long, with the end
  crossfaded into the start so that they repeat without a join.
- `waves`, `wave_crash`: wind rumble below 90 Hz removed; on `waves` the swell is
  evened out a little (gentle compression).
- `wind`: the Fisterra recording, with the howling-wind recording 9 dB under it.
- `rain`: the left channel only; thumps below 80 Hz removed.
- `gull_*`: background below 500 Hz (700 Hz for `gull_alarm`, recorded by a
  waterfall) removed.
- `foghorn`: the diaphone's tone and the first second of its closing grunt;
  `foghorn_short`: the first second of the tone.
- `boat_horn`: one and a half seconds of the long note; wind rumble below 200 Hz removed.
- `camp_bell`: the hand bell at 0.75 times speed.
- `kirk_bell`: one stroke of the small bronze bell played at 0.24 times its speed,
  which makes it a large, slow bell. `bell`: another stroke at 0.6 times speed.
- `knock`: the last knock of each of the recording's three takes, at 0.8 times
  speed, set 0.8 s apart.
- `generator`: the mower's engine at 0.55 times speed, which makes it a slower,
  heavier engine.
- `shotgun`: more bass (5 dB at 110 Hz), then driven 14 dB into a soft clipper and a
  limiter, so its body is as loud as its crack (made louder on 10 November 2026: the owner
  found it too quiet).
- `glass`, `hammer`: the two files named in the table laid over each other.
- Highest peaks limited (a few dB) on `waves`, `wave_crash`, `wind`, `rain`,
  `camp_bell`, `splash`, `hammer`, `step` and `shotgun`.

The Commons recordings were fetched as Commons' own MP3 transcodes of the files
named above (`upload.wikimedia.org/wikipedia/commons/transcoded/...`), because the
originals were rate-limited on the day. The transcodes are the same recordings
under the same terms.

## Looked at and not used

Left out because the licence was not CC0 or public domain, or was unclear:

- "Gunshot Sounds" on OpenGameArt (opengameart.org/content/gunshot-sounds): the page
  says CC0, but the archive holds a text file that says CC BY 3.0.
- "Solo Seagull Sound Effects" on OpenGameArt: taken from somebody else's video.
- "Storm, Thunderbolts" on Commons (File:Storm_thunderbolts.ogg): marked public domain,
  but its page says it was recorded by someone other than the uploader and put up "in
  his name". It was prepared and then taken out again; the thunder is still made in
  code. If the owner is content with that provenance it can go back in.
- Anything on Commons whose API licence was CC BY or CC BY-SA (most rain, thunder,
  church bell, ship horn and engine recordings there).
