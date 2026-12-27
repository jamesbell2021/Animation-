# v2.2.4: it opens sooner, and suits itself to the computer

Windows runs it since [2.2.3](RELEASE_NOTES_v2.2.3.md). This one's about the first minute.

## Opening

- **The window says "Loading", with a line that fills**, from half a second after you start it.
  In 2.2.3 the Windows version was a blank grey window for as long as it took, which looked as if
  the game had hung.
- **It opens sooner.** The ground, the grass and the sounds were worked out by your computer
  when it started; now they come ready made.

  | Until the title's up | 2.2.3 | 2.2.4 |
  |---|---|---|
  | Windows version, the first time | 92 s | 71 s |
  | Windows version, after that | 47 s | 34 s |
  | Linux version, the first time | 81 s | 64 s |
  | Linux version, after that | 44 s | 33 s |

  (Measured on a machine with no graphics card, the Windows version under Wine: that's about as
  slow as it gets. A computer that has one should be a good deal quicker.)
- **You can close the window while it loads.** The next place shows the same line: the town, the
  fishing, the crossing, the story.

## The first fight

- **It shouldn't stop and start any more.** The first time anything's drawn on a computer, the
  graphics card has to be told how, and the picture stands still until it has been. That used to
  come in the middle of the fight: at the first creature, the first shot, the first splash. Now
  the game goes through all of it behind the loading line.
- So **the first time you open each place takes longer**, and the line says so. How much longer
  depends on the graphics card, but never more than a minute. After that it's about a second.

## Graphics

- **The first time, the game finds the graphics settings that suit your computer.** Everybody
  used to begin on High, whatever they had. It takes a second or two, under the title, and it
  looks again if you change the size of the window.
- **What you choose for yourself in Settings stays as you left it.** If you'd turned the graphics
  down in an earlier version, they stay down.
- Settings says which graphics the computer is using, under Render scale. On a laptop with two
  graphics chips, that's how to see which of them the game is on.

## Also

- On a network, the first wave of Hold the Town waits until everybody's in the town.
- Fish keep to the water: a shoal goes only where there's room for all of it.

## Known

- **Everyone in a network game needs the same version**: a 2.2.3 machine can't join a 2.2.4 one,
  or the other way about.
- The Windows version passes the checks for what Windows accepts, and plays under Wine, but
  nobody has seen it running on a real Windows PC yet. Tell us how it goes, and what Settings
  says your graphics are.
- Steam isn't in yet. Four can play on a network, or over Tailscale or ZeroTier.
