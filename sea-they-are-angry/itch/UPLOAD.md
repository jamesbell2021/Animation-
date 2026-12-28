# Uploading Sea They Are Angry to itch.io

The downloads are made from the build, not kept in git (they are over 100 MB each). On this
machine they are in `build/itch/`:

| File | What | itch upload: "This file will be played on" |
|---|---|---|
| `SeaTheyAreAngry-2.2.4-windows.zip` | the game for Windows: the .exe, the .pck, README.txt, licences | Windows |
| `SeaTheyAreAngry-2.2.4-linux.zip` | the game for Linux: the binary (already executable), the .pck, README.txt, licences | Linux |
| `SeaTheyAreAngry-2.2.4-demo-windows.zip` | the demo, for Windows: eight minutes of play in all, then it locks | Windows, and the demo box (below) |
| `windows/`, `linux/`, `windows-demo/` | the same, unzipped, for butler | |

## The easy way: upload the zips

1. On itch.io: **Dashboard → Create new project**, and fill it in from `PAGE.md`.
2. Under **Uploads**, upload each zip and tick its platform. For the demo tick **This file is a
   demo and can be downloaded for free** as well, so that people can have it without buying the
   game. itch only shows that box when the game has a minimum price. Without one, anybody can
   download any of the files anyway: the demo's name says what it is.
3. Save as **Draft**, look at the page, download your own game from it and run it, then set
   it **Public**.

## The better way: butler (itch's command-line uploader)

butler uploads only what changed (players get small patches) and the itch app installs the
game cleanly.

1. Install butler: https://itch.io/docs/butler/installing.html
2. Log in once: `butler login`
3. Push each platform to its own channel (replace `yourname` with your itch.io user name):

   ```
   butler push build/itch/windows yourname/sea-they-are-angry:windows --userversion 2.2.4
   butler push build/itch/linux   yourname/sea-they-are-angry:linux   --userversion 2.2.4
   butler push build/itch/windows-demo yourname/sea-they-are-angry:windows-demo --userversion 2.2.4
   ```

   The channel names tell itch which platform each is, so there's nothing to tick but the
   demo's box, once.
4. Check with `butler status yourname/sea-they-are-angry`.

## Making the next version's pack

1. Change the version in `project.godot` (Application → Config → Version) and at the top of
   `itch/README.txt` and `itch/README-demo.txt`.
2. `GODOT=/path/to/godot scripts/pack_itch.sh`. It makes the ground and the like ready
   beforehand, builds both games and the demo, gives the Windows programs their icon, name and
   version, makes sure Windows would start them, puts the README and the licences beside them, and
   makes the zips. (`scripts/pack_itch.sh demo` makes only the demo.)
3. Upload the zips, or `butler push` again with the new `--userversion`.
4. If the game looks different, make the pictures and films again: `tools/trailer/README.md`.

## The demo

It's the same game with a clock in it (`autoload/demo.gd`): eight minutes of play over as many
sittings as it takes, and then one last page and nothing else. Only play is counted. On its title
the network, the fishing and starting on the rock are there to be seen, marked "in the full game".

- **To try it again yourself** once it has locked, delete `demo.json` in
  `%APPDATA%\Godot\app_userdata\Sea They Are Angry`. (Somebody determined could do the same. The
  whole game is in the demo's files, behind the clock.)
- **Its last page has a button, "Get the full game"**, which opens a search on itch.io for the
  game's name. To send people straight to the page, put its address in `PAGE`, near the top of
  `autoload/demo.gd`, and build it again.
- How long it is, what it leaves out and when it warns are the lines beside that one.

## Before going public

- **Run the Windows build on a real Windows PC.** 2.2.0, 2.2.1 and 2.2.2 wouldn't start on one
  (don't upload those). It's been mended since, but hasn't been tried on one yet.
- If Windows SmartScreen warns about an unknown publisher (it will: the .exe isn't signed),
  the README tells players to choose "More info", then "Run anyway". Signing needs a code
  signing certificate, which costs money; most itch games aren't signed.
- Decide the price and the AI-disclosure answer (see `PAGE.md`).
