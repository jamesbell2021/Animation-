# The itch.io pack

Everything for the game's itch.io page, for version 2.3.0.

- `PAGE.md`: what to type into each field of itch's project form, the tags, the order of the
  pictures, where each film and GIF goes, and a colour theme.
- `description.html`: the page's description. Open it in a browser and copy it into itch.
- `UPLOAD.md`: how to upload the builds (by hand or with butler).
- `README.txt`, `README-demo.txt`: what goes in the download beside the game, and beside the demo.
- `art/`: the cover (630x500), the banner (960x320), a square icon (512x512), and a thumbnail
  each for YouTube (1920x1080) and TikTok (1080x1920).
- `screenshots/`: seventeen, 1920x1080, in the order to upload them.
- `trailer/`: the gameplay film, the short trailer and the tall one for TikTok. itch only
  takes a YouTube or Vimeo link: upload them there first.
- `gifs/`: eleven small animated GIFs, each under 2.3 MB.

The downloads themselves are built into `build/itch/` (not kept in git). The pictures, films
and GIFs are made from the game by `tools/trailer/`.
