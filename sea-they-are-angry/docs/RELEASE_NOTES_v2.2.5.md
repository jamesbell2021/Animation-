# v2.2.5: a patch

[2.2.4](RELEASE_NOTES_v2.2.4.md) with the faults we've found in it mended. Nothing else is
different, and your logbook, settings and saved run carry on as they were.

## Mended

- **A network game leaves your own story alone.** There was one save, and the story played on a
  network used it too: the host's own story was written over at the first dawn, and losing
  together deleted everybody's. A network game has a save of its own now, on the host's
  computer, and nothing is written or deleted on anybody else's. (A story that's gone already
  can't be brought back.)
- **"Try again" on the rock is still the story.** Lose there and press it, and it was an empty
  rock: no villagers, no diary, no kraken. It begins the rock again as you came to it, with the
  same people and what came ashore with them.
- **The rock's on the sea you began the story on.** If you'd stopped and gone back to it on the
  way there, it went by whatever the title said.
- **The pause menu has the mouse in a network game**, in the third and first person too. Nothing
  on it could be clicked, and every click fired the gun or swung the boathook behind it.
- **The pause menu goes when a network game ends.** It stayed up over the card that says how it
  went.
- **A key pressed as it ends doesn't take the card away.** Lose in the middle of a jump, and the
  same key began again before you'd seen why; turn a page too many at the end of the story, and
  the credits were gone. The buttons wait a moment now.
- **When the host leaves a network game of Hold the Town, everyone's back at the title**, which
  says why. The others found themselves alone in a new town, with no word of what had happened.
- **When anybody else leaves it, their keeper goes too**, and the screen says who's left. It
  stood where it was, gun still firing if it had been, and on the last night the boat waited
  for it.
- **Another game after somebody's left** has a keeper for each of those still there, in the
  story as well. With three or four playing, whoever came after them in the list had none.
- Knocked down in a network game of Hold the Town, a player is called by their own name, as over
  their head. It used the keeper's, which nobody else there had seen.
- **The sea boils where they come up, on the slopes too.** Off the slips and the strand, nearly
  one creature in three came up beside the froth instead of out of it.
- **The horde always knows its way.** As a game of Hold the Town began, the map they find their
  way by could be made again while it was being read, and some of them went by a spoilt one for a
  moment. It was rare.
- **Pause the game as the town's people run for the boat, and they wait too.** They went on
  coming out of the kirk, and the horn sounded, with everything else stopped.
- The pause menu says that quitting takes you back to the start of the day only in the story. It
  said so in Hold the Town and at the fishing, which have no days and aren't kept.
- Leaving Hold the Town within a few seconds of the end of it put an error in the game's log. It
  did no harm.

## Known

- 2.2.4 and 2.2.5 can play each other on a network, whichever's the host, but a 2.2.4 machine
  still has the faults above: it's best if everybody has the new one.
- The Windows version passes the checks for what Windows accepts, and plays under Wine, but
  nobody has seen it running on a real Windows PC yet. Tell us how it goes, and what Settings
  says your graphics are.
- If the host's computer crashes, or drops off the network, the others' game stands still for up
  to a minute and a half before it gives up and goes back to the title.
- Steam isn't in yet. Four can play on a network, or over Tailscale or ZeroTier.
