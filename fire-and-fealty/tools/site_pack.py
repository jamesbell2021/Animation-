#!/usr/bin/env python3
"""Puts the game into a checkout of the studio's website: the browser version, and the Windows and Linux downloads.

    python3 tools/site_pack.py ../../gamesdevni-site

Export Web, Windows Desktop and Linux first (see README.md). It fills two folders there, fire-and-fealty/play and
fire-and-fealty/downloads. The page round them, fire-and-fealty/index.html, is written by hand and left alone.

The site already has this very engine, for Costa Chaos, and GitHub Pages allows a site one gigabyte. So the browser
version uses that copy, which saves 35 MB, and this stops if the two engines ever differ.
"""
import filecmp, gzip, io, json, pathlib, re, shutil, sys, tarfile, zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
BUILD = ROOT / "build"
ENGINE = "silly/costa-chaos/engine"      # from the top of the site

if len(sys.argv) != 2 or not (pathlib.Path(sys.argv[1]) / "free-stuff.html").exists():
    sys.exit(__doc__)
site = pathlib.Path(sys.argv[1]).resolve()
here = site / "fire-and-fealty"
version = (ROOT / "itch/VERSION").read_text().strip()
if 'config/version="%s"' % version not in (ROOT / "project.godot").read_text():
    sys.exit("itch/VERSION and project.godot disagree")

# ---------------------------------------------------------------- in the browser
web = BUILD / "web"
for end in (".js", ".wasm", ".audio.worklet.js"):
    if not filecmp.cmp(web / ("index" + end), site / (ENGINE + end), shallow=False):
        sys.exit("The site's engine is not the one this was exported with: %s%s" % (ENGINE, end))
play = here / "play"
play.mkdir(parents=True, exist_ok=True)
shutil.copyfile(web / "index.pck", play / "fealty.pck")
for name in ("index.png", "index.icon.png", "index.apple-touch-icon.png"):
    shutil.copyfile(web / name, play / name)

page = (web / "index.html").read_text()
found = re.search(r"const config = (\{.*?\});\n", page)
config = json.loads(found.group(1))
engine = "../../" + ENGINE
config.update(executable=engine, mainPack="fealty.pck",
              fileSizes={"fealty.pck": (web / "index.pck").stat().st_size, engine + ".wasm": (web / "index.wasm").stat().st_size})
page = page.replace(found.group(0), "const config = %s;\n" % json.dumps(config, separators=(",", ":")))
assert page.count('<script src="index.js"></script>') == 1
page = page.replace('<script src="index.js"></script>', '<script src="%s.js"></script>' % engine)
page = page.replace("<!DOCTYPE html>\n", "<!DOCTYPE html>\n<!-- Fire & Fealty %s. Made by tools/site_pack.py in the game's own folder: change it there.\n"
                    "     It runs on the copy of the Godot 4.3 engine in %s. -->\n" % (version, "/" + ENGINE + ".*"), 1)
(play / "index.html").write_text(page)

# ---------------------------------------------------------------- to take away
READ_ME = """FIRE & FEALTY %(version)s - a free gift from 3BL_Indie
==============================================

A medieval battle in painted lead, for one or two players at one screen.
Inspired by a game my brother and I loved and played together in the
1980s. Happy memories.

%(start)s

Start with Sir Gilbert's Bad Day: a handful of figures and one very cross
knight. How to play, on the title screen, has the full rules. Your battle
saves itself as you go.

Running slowly? In Options, set Sharpness to a smaller number.

Inspired by the rules of Cry Havoc (Standard Games, 1981). An independent
fan remake, not connected with the original's makers or publisher.

Fonts: Jacquard 24 and Jersey 15, under the SIL Open Font Licence
(OFL-*.txt). Made with Godot Engine (godotengine.org/license).

gamesdevni.site
"""
WINDOWS = """1. Unzip this folder anywhere and double-click FireAndFealty.exe.
2. If Windows says it "protected your PC", choose More info, then Run
   anyway. We're a small studio and the program isn't signed."""
LINUX = """1. Extract this folder anywhere (tar xzf keeps the program runnable).
2. Run ./FireAndFealty.x86_64"""
papers = {name: (ROOT / "fonts" / name).read_bytes() for name in ("OFL-Jacquard.txt", "OFL-Jersey.txt")}
downloads = here / "downloads"
downloads.mkdir(exist_ok=True)

with zipfile.ZipFile(downloads / "FireAndFealty_Windows.zip", "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
    z.write(BUILD / "windows/FireAndFealty.exe", "FireAndFealty.exe")
    z.writestr("READ_ME.txt", (READ_ME % {"version": version, "start": WINDOWS}).replace("\n", "\r\n"))
    for name, text in papers.items():
        z.writestr(name, text)

with gzip.open(downloads / "FireAndFealty_Linux.tar.gz", "wb", compresslevel=9) as packed, tarfile.open(fileobj=packed, mode="w") as t:
    def add(name, data, mode):
        one = tarfile.TarInfo(name)
        one.size, one.mode, one.mtime = len(data), mode, int((BUILD / "linux/FireAndFealty.x86_64").stat().st_mtime)
        t.addfile(one, io.BytesIO(data))
    add("FireAndFealty.x86_64", (BUILD / "linux/FireAndFealty.x86_64").read_bytes(), 0o755)
    add("READ_ME.txt", (READ_ME % {"version": version, "start": LINUX}).encode(), 0o644)
    for name, text in papers.items():
        add(name, text, 0o644)

for f in sorted([*play.iterdir(), *downloads.iterdir()]):
    print("%9.1f MB  %s" % (f.stat().st_size / 1e6, f.relative_to(site)))
whole = sum(f.stat().st_size for f in site.rglob("*") if f.is_file() and ".git" not in f.relative_to(site).parts)
print("The site is now %.0f MB. GitHub Pages allows 1000." % (whole / 1e6))
if whole > 1e9:
    sys.exit("Too big: something has to go first.")
