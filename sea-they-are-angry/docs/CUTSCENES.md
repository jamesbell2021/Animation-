# The cut scenes

Reworked 2026-12-24 after the owner's "rework the animation cut screens etc, make them
more atmospheric and impressive". The pencil keeper's log is still the game's way of
telling its story (it was the owner's idea); what changed is that nothing in it stands
still or silent any more, and that the fast game and the kraken have set pieces of
their own. Before and after sheets are in `docs/screenshots/cut_*.jpg` (`cut_kraken.jpg` is
the kraken's two scenes as they are now).

Everything here can be skipped, and none of it plays headless (tests, CI).

## The keeper's log (`scenes/ui/story_pages.gd`, `story_text.gd`)

Same pages, same words (`docs/STORY.md`), same stills (`art/story`). Now:

- **The book lies in a room.** An oil lamp's pool of light on the page that breathes
  and now and then gutters, the corners gone to dark; the writer's hand as a soft
  shadow that follows the pencil and then the letters; on storm pages rain on the
  window running down the page as shadow, and lightning that throws the window's
  glazing bars across it.
- **The drawing is pencilled in**: hard lines first, patch by patch, then the shading
  laid stroke by stroke along the hatching (3.4 s, two passes of the pencil sound).
- **Then it does not sit still.** The line boils six times a second as a drawn film's
  does; the view creeps across the drawing (a different move for every page); and the
  entry's weather moves inside it, all in pencil or in the rubbing out of pencil: rain,
  fog rolling in or lifting, the dark coming over from the west, the light's beam going
  round or held on the kraken's eye, a boat's sway, what lives in it stirring.
- **One colour in the whole book**: on "The sky cleared from the west. I had forgotten
  the colour." a wash of blue is laid over the sky from the west.
- **The words are written at a hand's pace** (30 letters a second, a breath at each
  comma and a longer one at each stop), and a page holds four seconds after its last
  word before it turns itself. Any key still turns; holding Esc still skips.
- **Every page has its own sound**: a bed (the keepers' clock, wind, sea, rain, the
  lamp's hum) and cues on the reveals (the clock stopping dead on "the clock stuck",
  the foghorn, heartbeats and a low sting on "There was something in it.", the street
  lamps going out and the kirk doors barred, the Mary Ann's horn, thunder, the kraken,
  a knock at the lighthouse door for the Board's man).
- **The last page** ("A light kept is a promise.") is written with the lamp turned
  low, and a lighthouse beam passes over the page.

How a page is played is one row of `StoryText.DIRECTION` (documented there): to change
a page's move, weather or sound, change its row.

## Hold the Town

- **The opening** (`scenes/ui/horde_intro.gd`, `shaders/sketch_live.gdshader`): 13
  seconds, the live town drawn as the log draws. From off the pier, the lamps coming on
  west to east; the kirk doors swung to and barred on the candlelight; then up over the
  keepers to the game's own view, the colour soaking in through the paper, and the
  name. Any key skips it. It plays once a sitting (Again goes straight to the fight),
  never with `HordeGame.quick`, on a LAN, headless or with a bot at the controls. Two
  on one machine see the last picture only.
- **The ending** (`scenes/ui/horde_end.gd`), in place of the boxed line of text. Held:
  the camera climbs to look down the street to the pier as first light comes up, the
  bell rings, the lamps go off for the day, and the tally is written in the corner
  with the count run up. Lost: the camera goes to the kirk; if the doors gave they
  come down; the lamps go out one after another from the quay up, the fog closes in,
  the candles go. Again and Title as before; a key brings them at once.

## The kraken (`scenes/ui/kraken_cine.gd`, called from `scenes/systems/story_rock.gd`)

Staged again on 2026-12-26 the way a creature feature stages its monster: a few shots, cut
on the lightning, and its face kept till the last of them.

- **Its coming** (8 s). The world holds (the tree is paused, as for the diary); the
  kraken, the weather, the fog and the searchlights go on. Under the guard tower, the
  lights out over empty water (`RISE_CUT`, 1.7 s). From out at sea, its back coming up
  between you and all the camp's lamps (`RISE_CUT2`, 4.4 s). From inside the wire, under the
  lamps (`RISE_CUT3`, 5.7 s). Then from as near as its arms leave room for: its eyes open,
  it rears up and roars at the camp, and it's held there two seconds (`HOLD`) before the
  keepers have their view back. The fog tears open round it as it comes, the sea breaks
  white where it stands, and the searchlights swing round on to it. The diary's line is
  under it. Any key ends it.
- **Its death** (7 s). The tower, the beam in its eyes and all its arms going; then from
  behind it, over the sound, as it goes down (`DEATH_CUT`, 3.5 s) and there's only the
  light left standing. That is held until the last look at the clearing sky takes over. The
  lamp burns on after it into the morning, and is put out once the day has come
  (`StoryRock.LAMP_OUT`).
- **In both**: nobody's name over their head, no cards, no rings round feet, and
  achievements wait till it's over (the group `hush`).

Its arms move the same way every time it comes, so where the last camera can stand was
worked out from where they go. `tests/slice_kraken.gd` runs both scenes and holds them to it:
each camera stands in the open, what it's there for is in the picture all the way through,
no arm comes nearer the lens than a metre, its eyes are shut as we come to its face and open
after, the light's held on it as it dies, and everything is put back when it's done. Move a
camera and run that.

## The end and the credits (`scenes/ui/story_end.gd`)

No box and nothing over the sky: the promise alone; then the name and what was saved;
then the credits rolling (the keepers, Kirkhaven's seven by name with the lost struck
through in pencil, who made it and with what) to the Skye Boat Song; then the name and
the promise to stay. "Back to the title" is at the foot from the first seconds.

## The title (`scenes/ui/title.gd`)

The dark slab behind the menu is now dusk with no edge to it, and the name and the
menu come up a line at a time.

## Not changed

The studio splash (`studio/`, shared with the studio's other games and kept
identical), the rock's relief-boat card (`chapter_end.gd`, LAN games only), and the
log's stills themselves: when the keepers and creatures are remodelled the stills want
making again (`tools/make_story_stills.gd`), and the pages will carry them as they are.

## Sounds added (`autoload/audio.gd`, all made in code)

`clock_tick` (loop), `type_key`, `sting_deep`, `sting_rise`, `door_slam`, `tally`.

## What nobody has heard or timed

All of this was judged from frame strips rendered in software at about a frame a
second, and no sound was heard at all. The levels of the beds and cues, the feel of
the typing sound, and every duration want a pass by ear and eye on a real machine.
