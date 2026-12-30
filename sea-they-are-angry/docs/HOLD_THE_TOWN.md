# Hold the Town: the fast game

The first thing on the title. Kirkhaven at night, the sea
coming up over the quay in twelve waves, and seven people to keep out of it. It was made because the story plays
slowly and the fighting in it was not fun: this is all fighting.

It is a twin-stick horde game. The town is the story's (`scenes/harbour`); everything
that moves is in `scenes/horde`.

## Two paces

Chosen on the title, on the line under Hold the Town (and by the host in the LAN lobby); the
game remembers.

- **The slow tide**, the game's own: "They come on at a walk, shoulder to shoulder, and
  there's no end of them." They come up in ranks, a surge of them at a time, about twice as
  many as in the frenzy, and walk in on you across the quay. The keepers and the seven go a
  little slower too. A surge that's nearly spent brings on the next, and the last few
  stragglers of a wave hurry.
- **The frenzy**, the other: "Not so many, and every one of them running." Handfuls of
  them, one after another, as fast as they can go.

`HordeGame.frenzy` says which (`set_pace` changes it and remembers it); `TIDE`,
`SURGE_EVERY`, `KEEPER_PACE`, `FOLK_PACE` and `Swarm.KINDS` (`march` and `speed`) are the
numbers. `--hold frenzy` on the command line starts straight in it.

## Where they come from

Out of the sea, always. The water boils and froths where they're about to come up (a second
or two before the first of them, and a "The sea boils" arrow at the edge of the screen if
it's out of sight; the camera glances at it). Off the two slips and the strand they wade in
till they're out of it; along the quay they climb the wall and haul themselves over the edge
one by one, hanging on below while there's somebody above them or no room at the top.
`HordeField.fronts` are the stretches of shore they use, `Swarm.come_ashore` is the way in,
`FX.churn` (`scenes/fx/churn.gd`) the boil. `tests/slice_arrive.gd` holds every scene to it.

## Who it's for: the seven

The point of it is the seven villagers (`HordeFolk`), not the ground.

- **Between waves they are out in the streets**, and each does the crew a good turn while
  they live: Mr Baird bars the kirk doors, Isla Rennie finds scrap, Sandy Coull tends
  the light, Morag Duthie and Nurse Buchan heal, Tam Geddes hands out petrol bombs, Peter
  Main mends what's built. Lose one and that's lost too.
- **At the horn they run for the kirk.** A few are always late, and the first of the horde
  ashore go for them.
- **What gets hold of one carries them off** over its shoulder, slowly, to the sea. Kill
  it, kick it or knock it over and they drop, and run again. In the water they're gone.
  A red arrow points to anyone being carried; the seven heads under the kirk's bar show
  how each stands (gold in the kirk, white outside, red carried off, dark gone).
- **The kirk keeps them** while its doors stand. With the doors down they are dragged out
  one at a time. The doors can be mended, even from nothing.
- **It ends** when the last of the seven is taken, or when every keeper is down at once.
- **The last night (wave twelve) can't be held.** The sea doesn't stop, the doors go
  whatever is done, and the town falls. When the last of the seven is gone it is not a
  defeat: the Mary Ann sounds her horn, and every keeper still standing runs down the pier
  to her. Aboard, they're away, and playing on one machine can go straight on to the
  story's crossing (the Escape) with the keepers alone.

## How it plays

- **Run one way, shoot another.** WASD (or the left stick) moves, the mouse (or the
  right stick) aims, and the keeper faces where they aim. Hold the trigger and the gun
  fires for as long as it's held.
- **The boathook** (right button, LB) knocks everything within three metres in front
  back off its feet. It is always there and never runs out: it is how you make room.
  Keep pressing and it's three blows: a sweep from the right, one back the other way, and
  then one brought down from over the head, which hits harder and throws them further.
- **The chest kick** (Q or the middle button, RB) boots the nearest few in front of you
  off their feet: they fly as ragdolls, bowl over what they pass through, and lie
  winded where they land. Kicked off the quay they go into the sea and that is the end
  of them. A crab is too heavy to lift: it only rocks back.
- **A roll** (Space, A) takes you through a gap unharmed.
- **The revolver** never runs dry. **Crates** wash up between waves and fall from the
  dead: a shotgun, a Sten, a harpoon gun (through a whole line of them) or the flamer,
  each with so much in it. Tab (X) goes back and forth between it and the revolver.
- **The harbour light** (E, B) is the big gun. Kills fill its bar (it starts full).
  Take it and for eight seconds the beam swings from the tower to wherever you aim:
  what it falls on stops, writhes, shrieks, smokes and bursts, and each burst scalds
  the ones beside it. Whatever dies in it leaves nothing standing.
- **Petrol bombs** (F, LT) are found now and then: a blast and a pool of fire.
- The dead leave **sea-glass**. It is the crew's, not one keeper's: when it fills the
  bar across the top, the crew gains a level and *every* keeper picks one of three
  knacks (alone, the fight waits while you choose; with others it doesn't).
- They also leave **scrap**, the crew's too. **B** (Y) builds:

  | piece | scrap | what it does |
  |---|---|---|
  | Barricade | 3 | three cells of boxes and timber: they break it or go round |
  | Spikes | 3 | tears and slows what crosses; wears out |
  | Petrol drum | 4 | goes up when broken or caught in a blast: a crowd with it |
  | Tar spill | 2 | slows what wades it; any fire sets it burning |
  | Arc lamp | 6 | its light scalds and slows what stands under it |

  **R** mends what's built (and the kirk doors, standing at them) for a scrap.
- **The horde destroys what you build.** Nothing built is a wall to them: it is a long
  way round. Where going round is shorter they go round; where it isn't, they tear it
  down. So a barricade across a wynd holds them there, under your guns, until it gives.
  You can see how it's faring: it loses its stakes and top course at two thirds, its
  second course at one third, and the boards lie where they fell (`HordeWreck`). Mended,
  it has them back. A petrol drum's shell goes up with the blast and comes down burning.
- Some of each wave are **raiders**: they ignore you and go for the seven, or the kirk doors.
  There's one narrow way up to the doors: six at a time are at them, and the rest turn back
  for you (`Swarm.AT_DOORS`).
- **What hits them moves them.** A pistol shot rocks one back; a burst from the Sten walks it
  backwards; the shotgun up close puts it on its back three metres off; a petrol drum throws
  the lot. A crab hardly feels any of it.
- Between waves the tide slackens for eighteen seconds: build, mend, and anyone down
  gets up. During a wave a keeper who is down is got up by a mate standing over them.

- **Three views:** V (or a click of the right stick) goes round overhead, over the
  keeper's shoulder, and first person, each seat its own. From the ground the mouse (or
  right stick) turns the view, what's in the middle is the aim, and up is away from the
  camera. In first person the keeper's arms, legs and gun are drawn and the rest of them
  isn't (`CharacterRig.own_view`); everyone else still sees all of them. What a shot hits
  is still worked out on the flat, so looking a little high or low doesn't miss.
  (`scenes/world/eye_view.gd`; the story, played alone, has the same three on V.)
- **It is meant to be a mess.** What's shot bursts open: the slime comes out in thick gobs
  that string out and come apart as they go (`shaders/gush.gdshader`), with raw lumps among
  it; what's blown apart (a shotgun close up, a harpoon, a blast, the light) leaves only a
  pool, a smear thrown on from it and bits lying about, and those stay. In third or first
  person a Bloated or a crab going up near you slimes the glass. `HordeGore` draws all of it from pooled emitters and
  three multimeshes.
- **What's thrown lands where it would.** A body kicked or blasted at a moored boat comes
  back off her side, or lands on her deck or her wheelhouse with a thump and goes over the
  rail (`Swarm._off_boat`).
- **A fire is one fire:** fuel burning on the ground (`PixelFire.bed`) with a dozen or so
  standing out of it, that takes hold, wavers and dies down.

## The creatures

| | health | at the slow tide | in the frenzy | |
|---|---|---|---|---|
| Drowned | 24 | 1.55 m/s | 4.3 | the rank and file |
| Squid | 34 | 2.5 | 6.4 | from wave 2: flankers |
| Bloated | 95 | 1.0 | 1.9 | from wave 3: swells beside you and bursts, and takes its neighbours and your barricade with it |
| Smotherer | 75 | 1.75 | 3.5 | from wave 5: climbs over anything built |
| Crab | 420 | 1.25 | 2.5 | from wave 4, more every fourth: shrugs off a sweep, and wrecks what's built five times as fast |

(A keeper goes 6.3 m/s, and 5.3 at the slow tide.)

## How it's made

- `HordeField`: a one-metre grid over the town; a flood from the keepers (and one from
  the kirk door) gives every cell the way to go. What's built adds cost, not a wall. The
  floods are worked out on another thread (`ask`, then `take` when they're ready), so the
  fight never waits for them; `survey()` again if the streets themselves change.
- `Swarm` and `Mob`: the horde, moved in one loop, with no physics body or script per
  creature. Each wears its model with one shared material (`shaders/mob.gdshader`).
  None of them stands in another: each is as wide as it is (`girth`), gives way by weight,
  minds the one in front of it more than the ones shoving from behind, and gives the walls
  and posts their room. Where two meet in a narrow place, the one with the less far to go has
  the right of way. One that has got nowhere for `LOST_AFTER` seconds, where nobody can see
  it, goes back to the sea and comes up again nearer the fight, so a wave always ends.
  The dead and the thrown are ragdolls (`scenes/util/limp.gd`).
- `Fighter`, `HordeInput`, `HordeArms`: the keeper, their controls as a plain
  dictionary (so a pad, a bot and another machine all look the same), and the guns.
- `HordeBuild`, `HordeLoot`, `HordePerks`: what's built, what's dropped, the knacks.
- `HordeLight`: the harbour light in a keeper's hands. `HordeGore`: the mess.
- `HordeCam`, `horde_hud.gd`: a camera a seat (two: the window split), and a small HUD.
- `HordeGame` (`horde.gd`): the waves and the rules. `tools/horde_bot.gd` plays it for
  filming and soak tests.
- Tests: `tests/slice_horde.gd`; `tests/slice_tide.gd` for the two paces and the crowd;
  `tests/slice_ways.gd` for getting through the town; `tests/slice_arrive.gd` for where they
  come from; `tests/run_horde_lan.sh` for two machines; `tests/run_leave.sh` for three,
  who leave one after another.

What the numbers come to, played by the computer (`horde_bot.gd`, one keeper, December
2026): at the slow tide it reached the last night three times out of three, with three to five
of the seven still there, and a whole game took about twenty-four minutes and three thousand
of them. In the frenzy it got away on the boat once in eleven minutes, and lost all seven on
the eighth wave the other time. A person will do some things better and some worse; run it
again after changing any of the numbers.

Numbers to tune are at the top of each file: `HordeGame` (waves, breath, the doors),
`Swarm.KINDS`, `HordeArms.GUNS`, `HordeBuild.PIECES`, `Fighter` (speed, roll).
