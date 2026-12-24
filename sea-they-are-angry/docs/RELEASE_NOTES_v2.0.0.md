# v2.0.0: Hold the Town

The game was not fun to play: the fighting was slow, three keepers on one screen did
not work, and the models did not look like the concept art. This version answers that
with a new game at the front of the title, and leaves the story where it was, behind
one button.

## Hold the Town (new, and first on the title)

Kirkhaven at night, the seven behind the kirk doors, the sea coming up over the quay
in twelve waves. A twin-stick horde fight (`docs/HOLD_THE_TOWN.md`).

- Run one way and shoot another; hold the trigger to keep firing; the boathook sweeps
  the ground clear round you; a roll takes you through a gap unharmed.
- **A chest kick** that sends creatures flying as ragdolls, and into the sea off the
  quay's edge.
- Up to 150 creatures at once, moved as one crowd. A new rank and file (the Drowned),
  with the Squid, the Bloated (which bursts and takes its neighbours with it), the
  Smotherer (which climbs what you build) and the Crab (which wrecks it).
- The revolver never runs dry; crates bring a shotgun, a Sten, a harpoon gun, a flamer.
- **The harbour light is yours to hold.** Kills charge it. Take it and the beam swings
  to wherever you aim: what it falls on writhes, shrieks, smokes and bursts.
- **Build, and they break it.** Scrap buys barricades, spikes, petrol drums, tar and
  arc lamps. The horde goes round what it can and tears down what it can't.
- The crew levels together; at each level every keeper picks one of three knacks.
- **A mess.** Sprays, chunks, stains and smears that stay on the stones, fireballs and
  smoke, and slime on the glass when something bursts beside you.
- **Overhead or third person**, at a key (V; a click of the right stick).

## Playing with others

- **Two on one machine: the screen split down the middle**, a half each, always.
- **Up to four on a network**, a machine each (Title, Play on a network). Each machine
  moves its own keeper, so nothing waits on the network to walk or aim.
- **Steam is not in.** It needs a Steam app id and the GodotSteam add-on, which only
  the owner can supply. The game's networking is written against Godot's
  `MultiplayerPeer`, so a Steam peer drops in (`docs/MULTIPLAYER.md` has the steps).
  Until then Steam's Remote Play Together works with the two-player split screen.

## Models and animation

- **The four keepers are remodelled to the concept sheet**: faceted, properly
  proportioned, in the sheet's own clothes (Callum's peacoat and knit cap, Hamish's
  wax jacket and hammer, Mairi's checked shirt, satchel and braid, Ewan's smock and
  life-jacket straps). A third of the triangles they were.
- New clips: running backwards and sideways (so a keeper faces where they aim while
  running another way), a roll, a gun's kick, three boathook swings, two deaths. Run
  and sprint strides re-measured for the new legs.

## The title

Hold the Town, its one-or-two-players line, Play on a network, The Story, and the
usual four. Everything the story needs choosing (continue, new, the rock, keepers, the
sea, its LAN game) is on the story's own page.

## Not done, or not known

- **Nobody has played this.** A bot has, and tests have (`tests/slice_horde.gd`,
  `tests/run_horde_lan.sh`). Whether it is fun, whether the waves are too hard or too
  easy, and how the guns feel in the hand are for a person to say. The numbers are at
  the top of each file in `scenes/horde`.
- **Frame rate with 150 creatures on a real graphics card is unmeasured.** It was
  built to be cheap (no physics body, script or animation tree per creature; one
  material per kind), but the machine it was made on has no graphics card.
- **Sound is unheard**: the new guns, the shriek and the light's hum are synthesised
  and were never listened to.
- The story still plays as it did, with the old slow fighting.
- The Windows build has still never been run on Windows.
