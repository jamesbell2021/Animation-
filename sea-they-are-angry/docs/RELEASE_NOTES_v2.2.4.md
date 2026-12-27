# v2.2.4: it opens sooner, and suits itself to the computer

Windows runs it since [2.2.3](RELEASE_NOTES_v2.2.3.md). This one's about the first minute.

## Opening

- **The window says "Loading", with a line that fills**, from half a second after you start it.
  In 2.2.3 it was a blank grey window for up to twenty-four seconds, which looked as if the game
  had hung.
- **It opens sooner.** The ground, the grass and the sounds were worked out by your computer
  when it started; now they come ready made.

  | Until the studio's name is up | 2.2.3 | 2.2.4 |
  |---|---|---|
  | Windows version, the first time | 40 s | 25 s |
  | Windows version, after that | 24.5 s | 19 s |
  | Linux version, the first time | 31 s | 19.5 s |
  | Linux version, after that | 24 s | 17.5 s |

  (Measured on a machine with no graphics card, the Windows version under Wine. A computer that
  has one should be quicker.)
- **You can close the window while it loads.** The next place shows the same line: the town, the
  fishing, the crossing, the story.

## Graphics

- **The first time, the game finds the graphics settings that suit your computer.** Everybody
  used to begin on High, whatever they had. It takes a second or two, under the title, and it
  looks again if you change the size of the window.
- **What you choose for yourself in Settings stays as you left it.** If you'd turned the graphics
  down in an earlier version, they stay down.
- Settings says which graphics the computer is using, under Render scale. On a laptop with two
  graphics chips, that's how to see which of them the game is on.

## Also

- Fish keep to the water: a shoal goes only where there's room for all of it.

## Known

- **Everyone in a network game needs the same version**: a 2.2.3 machine can't join a 2.2.4 one,
  or the other way about.
- The Windows version passes the checks for what Windows accepts, and plays under Wine, but
  nobody has seen it running on a real Windows PC yet. Tell us how it goes, and what Settings
  says your graphics are.
- Steam isn't in yet. Four can play on a network, or over Tailscale or ZeroTier.
