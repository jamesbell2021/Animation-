# The films, the GIFs and the store stills

What makes the itch.io page's pictures, all of it from the game itself:

| | what | how long, what size |
|---|---|---|
| `itch/trailer/SeaTheyAreAngry-gameplay.mp4` | the gameplay film: the game through its own cameras, HUD and all | about two minutes, 1280x720 |
| `itch/trailer/SeaTheyAreAngry-tiktok.mp4` | the vertical one, for TikTok, Shorts and Reels | about 30 seconds, 1080x1920 |
| `itch/trailer/SeaTheyAreAngry-trailer.mp4` | the short trailer | about 45 seconds, 1280x720 |
| `itch/trailer/*-poster.jpg` | a frame of each with the name on it | |
| `itch/gifs/` | the page's small animated GIFs | each under 2.3 MB |
| `itch/screenshots/` | the page's screenshots | 1920x1080 |
| `itch/art/` | the cover, the banner, the icon, and a thumbnail for YouTube and for TikTok | |

The scripts:

- `trailer_director.gd`, `hold_director.gd`, `play_director.gd` record one shot (a "take")
  of the game with Godot's Movie Maker. Each builds on the one before it, and
  `play_director.gd` knows every shot: always run that one.
- `assemble.py` cuts the takes into a film, with its lettering and its sound.
- `make_gifs.py` cuts the GIFs from the same takes.
- `make_stills.py` takes the screenshots: one moment each of the same shots, drawn bigger, or
  (with `--from`) straight out of the takes.
- `make_art.py` makes the banner, the icon and the thumbnails: shots staged for them (`a_*`),
  and the name lettered over them.
- `cover/make_cover.sh` makes the page's cover, which isn't out of the game but is made of it:
  the kraken, a keeper and the lighthouse, posed at sunset in Blender, like the bill for an
  old monster picture. (The first cover was a dark shot of the game: at the size itch shows
  them, in a grid of dark covers, nobody stopped at it.)

Needs Godot 4.3, ffmpeg, Python 3 with Pillow and numpy (Blender 4.2 as well for the cover),
and `xvfb-run` on a machine with no display. The takes are big (a few gigabytes in all) and are not kept in git: put them in a
work folder outside the repository (below, `$WORK`).

## Record a take

```
WORK=/tmp/takes; mkdir -p $WORK
shot=over; size=1280x720          # the tall ones, t_*: size=1080x1920 or 720x1280
xvfb-run -a -s "-screen 0 ${size}x24" godot --path . --resolution $size \
    --write-movie $WORK/$shot.avi --fixed-fps 30 \
    -s res://tools/trailer/play_director.gd -- shot=$shot > $WORK/$shot.log 2>&1
```

(On a PC with a screen, leave out the `xvfb-run ...` part.) The shots:

- **Hold the Town** (`hold_director.gd`): `over third first build light crab rescue split
  knack`, played by the bot in `tools/horde_bot.gd` in the wave the table names; `frenzy`,
  the same at the quicker pace; and `kick tide wall`, staged.
- **The story and the fishing, as played** (`play_director.gd`): `s_talk s_town s_boat
  s_room s_lamp s_camp s_kraken f_cast f_fight f_land`.
- **The story, filmed** (`trailer_director.gd`; `eel back eyes` are in `play_director.gd`):
  `dusk fog hook shotgun fire pier` (Kirkhaven), `boat arm` (the Escape), `beam eel rise back
  eyes camp blind rear` (the rock).
- **Tall**, for the vertical film: `t_tide t_climb t_gun t_kick t_drum t_light t_crab t_taken
  t_eel t_arm t_rise t_eyes t_blind t_end`.
- **The key art**: `a_cover` (the thumbnail) `a_banner a_icon`. The films end on `a_cover` and `t_end` in slow
  motion: film those with `--fixed-fps 180` and `fps=180 len=1.1` after the shot's name.

Keep the `.log`: its `REC` line says where the usable footage starts, and the other two
scripts read it. The "Compile Error: Identifier not found" lines at the top of a log are
harmless (the script is read before the autoloads exist).

With no graphics card a frame takes a second or two, so a take is three to eight minutes;
two at once is as many as four cores will stand. To check a shot's staging first, ask for
stills: only the frames named are drawn, and the `lead` before each.

```
xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --resolution 1280x720 --fixed-fps 30 \
    -s res://tools/trailer/play_director.gd -- shot=fog stills=0.5,2.0,4.0 lead=6 out=$WORK
```

(Smoke, fire and slime only move on frames that are drawn, so with a short lead they hang
in heaps they never would in the game.)

Each shot is two functions: `_setup_<name>` (time of day, who stands where, what is in the
scene) and `_direct_<name>(t)` (what happens at each moment, and the camera). Its length
and scene are in the table at the top of its file; `"play": true` keeps the game's own
camera and HUD. The director hides damage numbers, name tags and cut-scene bars, mutes the
game's music (the edit lays its own), and backs up and restores `user://run.json` and
`user://profile.json`. If a take is killed part-way the save is not put back: don't kill
one, or give it a data folder of its own (`XDG_DATA_HOME=...`).

**Nothing appears from nowhere.** Whatever comes in a shot has to come as it does in the
game: up out of the boiling sea (`landing()` in the story; `rank()` in Hold the Town, or
`come_ashore`), or be there already, up on the quay and standing, when the shot starts
(`ashore()`, `lot()`, `bring()`: held still until just before the take). The first films had
them made on the spot, and they rose out of the cobbles.

## Cut a film

```
python3 tools/trailer/assemble.py $WORK gameplay
python3 tools/trailer/assemble.py $WORK promo
python3 tools/trailer/assemble.py $WORK trailer
```

Each of them ends on a slow-motion take (`a_cover`, or `t_end` for the tall one).

The cuts are the `EDITS` table at the top of `assemble.py` (what a row can say is written
above it): cards, and for each shot which take, where in it to start (seconds after its
`REC` mark) and how long, in seconds or in bars of `audio/music_finale.ogg` (126 beats a
minute), so that the cuts fall on the beat. The sound is all the game's own: its music,
each take's recorded sound, the bell and the foghorn, brought to -14 LUFS with peaks under
-1 dBTP. The script prints what it measured and the cut list.

## Make the GIFs

```
python3 tools/trailer/make_gifs.py $WORK              # all of them
python3 tools/trailer/make_gifs.py $WORK 03_the_harbour_light
```

The `GIFS` table says which take each comes from, where it starts, its length, width and
frame rate. itch.io refuses images over 3 MB, so the script steps each one down (fewer
colours, narrower, slower) until it is under 2.3 MB. If `gifsicle` is installed it is run
over them as well.

## Take the screenshots and make the key art

```
GODOT=godot python3 tools/trailer/make_stills.py                 # all of them, into itch/screenshots
GODOT=godot python3 tools/trailer/make_stills.py 05_the_eel      # one
python3 tools/trailer/make_stills.py --from $WORK                # out of the takes, at 1280x720: seconds, not minutes
GODOT=godot python3 tools/trailer/make_art.py                    # into itch/art
GODOT=godot python3 tools/trailer/make_art.py banner_960x320.png --work $WORK/art --keep   # only the lettering again
GODOT=godot BLENDER=blender tools/trailer/cover/make_cover.sh    # the cover: about four minutes on four cores
```

But for `--from`, these run the game themselves (`STILLS` and `ART`, at the top of each, say which moment of
which shot). The game's own icon, `art/ui/icon.png`, is `itch/art/icon_512.png` at 256.
