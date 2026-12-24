# Hold the Town: the fast game

The first thing on the title. Kirkhaven at night, the seven behind the kirk doors, and
the sea coming up over the quay in twelve waves. It was made because the story plays
slowly and the fighting in it was not fun: this is all fighting, and quick.

It is a twin-stick horde game. The town is the story's (`scenes/harbour`); everything
that moves is in `scenes/horde`.

## How it plays

- **Run one way, shoot another.** WASD (or the left stick) moves, the mouse (or the
  right stick) aims, and the keeper faces where they aim. Hold the trigger and the gun
  fires for as long as it's held.
- **The boathook** (right button, LB) sweeps everything within three metres in front
  back off its feet. It is always there and never runs out: it is how you make room.
- **The chest kick** (Q or the middle button, RB) boots the nearest few in front of you
  off their feet: they fly as ragdolls, bowl over what they pass through, and lie
  winded where they land. Kicked off the quay they go into the sea and that is the end
  of them. A crab is too heavy to lift: it only rocks back.
- **A roll** (Space, A) takes you through a gap unharmed.
- **The revolver** never runs dry. **Crates** wash up between waves and fall from the
  dead: a shotgun, a Sten, a harpoon gun (through a whole line of them) or the flamer,
  each with so much in it. Tab (X) goes back and forth between it and the revolver.
- **The harbour light** (E, B) is the big gun. Kills fill its bar (it starts full).
  Take it and for seven seconds the beam swings from the tower to wherever you aim:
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
- Some of each wave are **raiders**: they ignore you and go for the kirk doors. If the
  doors give, or every keeper is down at once, the town is lost. Twelve waves and it's held.
- Between waves the tide slackens for fourteen seconds: build, mend, and anyone down
  gets up. During a wave a keeper who is down is got up by a mate standing over them.

- **V** (a click of the right stick) goes between the overhead view and one from behind
  the keeper's shoulder. In third person the mouse (or right stick) turns the view,
  the keeper aims where it looks, and looking down brings the aim (and the light)
  nearer.
- **It is meant to be a mess.** What's shot sprays; what's blown apart (a shotgun close
  up, a harpoon, a blast, the light) leaves only a stain, a smear thrown on from it and
  bits lying about, and those stay. A Bloated or a crab going up near you slimes the
  glass. `HordeGore` draws all of it from pooled emitters and three multimeshes.

## The creatures

| | health | speed | |
|---|---|---|---|
| Drowned | 24 | fast | the rank and file |
| Squid | 34 | fastest | from wave 2: flankers |
| Bloated | 95 | slow | from wave 3: swells beside you and bursts, and takes its neighbours and your barricade with it |
| Smotherer | 75 | middling | from wave 5: climbs over anything built |
| Crab | 420 | slow | from wave 4, more every fourth: shrugs off a sweep, and wrecks what's built five times as fast |

## How it's made

- `HordeField`: a one-metre grid over the town; a flood from the keepers (and one from
  the kirk door) gives every cell the way to go. What's built adds cost, not a wall.
- `Swarm` and `Mob`: the horde, moved in one loop, with no physics body or script per
  creature. Each wears its model with one shared material (`shaders/mob.gdshader`).
- `Fighter`, `HordeInput`, `HordeArms`: the keeper, their controls as a plain
  dictionary (so a pad, a bot and another machine all look the same), and the guns.
- `HordeBuild`, `HordeLoot`, `HordePerks`: what's built, what's dropped, the knacks.
- `HordeLight`: the harbour light in a keeper's hands. `HordeGore`: the mess.
- `HordeCam`, `horde_hud.gd`: a camera a seat (two: the window split), and a small HUD.
- `HordeGame` (`horde.gd`): the waves and the rules. `tools/horde_bot.gd` plays it for
  filming and soak tests.
- Tests: `tests/slice_horde.gd`, and `tests/run_horde_lan.sh` for two machines.

Numbers to tune are at the top of each file: `HordeGame` (waves, breath, the doors),
`Swarm.KINDS`, `HordeArms.GUNS`, `HordeBuild.PIECES`, `Fighter` (speed, roll).
