# v2.2.3: it starts on Windows

The game is the same as [2.2.2](RELEASE_NOTES_v2.2.2.md). One thing is mended:

- **Windows refused to start 2.2.0, 2.2.1 and 2.2.2**: "This app can't run on your PC". There was
  nothing wrong with the PC or the download. The last step in making the Windows program, the
  one that gives it its icon, name and version, left a gap in the file where Windows allows
  none. It had only been tried under Wine, which stands in for Windows and doesn't mind.
- Every Windows program is now checked as it's made, by the rules Windows itself uses, and a
  download that breaks one of them can't be made.

The Linux version never had the fault. It's 2.2.3 as well so that the two can play together.

## Known

- **Everyone in a network game needs the same version**: a 2.2.2 machine can't join a 2.2.3
  one, or the other way about.
- The Windows build passes those checks and plays under Wine, but nobody has seen this one
  running on a real Windows PC yet. If it's slow, turn the graphics down in Settings and say
  what card it is.
- Steam isn't in yet. Four can play on a network, or over Tailscale or ZeroTier.
