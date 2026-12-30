#!/usr/bin/env python3
"""Takes the itch.io page's screenshots from the films' own shots, at 1920x1080.

    python3 tools/trailer/make_stills.py [name ...] [--out DIR] [--work DIR] [--lead N]
    python3 tools/trailer/make_stills.py [name ...] --from <work_dir>

Each is one moment of a shot that tools/trailer/play_director.gd stages (STILLS, below):
the game is run up to it, the frames just before it are drawn so that smoke, fire and slime
have moved as they would in play, and the frame is saved as a JPEG in itch/screenshots
(itch.io refuses images over 3 MB, which a PNG this size can be). Names make only those.

--from takes the same moments out of takes that are already recorded (<shot>.avi and
<shot>.log, as assemble.py uses them): the size of the film, 1280x720, and done in seconds.

GODOT is the engine's binary (default: godot). With no display it runs under xvfb-run. With
no graphics card a frame this size takes some seconds, so a still is two to five minutes.
"""
import io
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
SIZE = (1920, 1080)
LIMIT = 2.4e6   # bytes: itch's limit is 3 MB

# name: (shot, seconds after its take starts, frames drawn before it, and anything else the director's
# to be told)
STILLS = {
    "01_hold_the_town": ("over", 4.9, 60),
    "02_over_the_shoulder": ("rescue", 2.7, 40),
    "03_the_harbour_light": ("light", 2.7, 45),
    "04_through_their_eyes": ("first", 2.1, 40),
    "05_the_eel": ("eel", 4.6, 40),
    "06_what_they_have_to_break": ("build", 9.3, 45),
    "07_kick_it_back_in": ("kick", 0.57, 30),
    "08_the_kraken_rises": ("rise", 3.6, 40),
    "09_the_escape": ("arm", 1.7, 40),
    "10_the_storm": ("rear", 2.6, 40),
    "11_it_cannot_abide_the_light": ("blind", 1.6, 30),
    "12_the_seven_of_kirkhaven": ("s_talk", 3.6, 20),
    "13_the_camp": ("s_camp", 1.5, 30),
    "14_an_evenings_fishing": ("f_land", 2.0, 20),
    "15_keep_the_light": ("s_lamp", 3.0, 40),
    "16_it_opens_its_eyes": ("eyes", 1.6, 60),
    "17_off_an_old_tape": ("first", 3.1, 40, "tape=1"),
}


def cut(name: str, out: Path, takes: Path) -> None:
    """The picture out of a take that's already recorded."""
    shot, at, _warm, *_more = STILLS[name]
    m = re.search(r"^REC ([0-9.]+)", (takes / f"{shot}.log").read_text(errors="replace"), re.M)
    if not m:
        sys.exit(f"{shot}.log has no REC mark: record the take again")
    png = subprocess.run(["ffmpeg", "-v", "error", "-ss", f"{float(m.group(1)) + at:.3f}", "-i", str(takes / f"{shot}.avi"),
                          "-frames:v", "1", "-f", "image2pipe", "-c:v", "png", "-"], capture_output=True, check=True).stdout
    save(name, Image.open(io.BytesIO(png)).convert("RGB"), out)


def save(name: str, img: Image.Image, out: Path) -> None:
    target = out / f"{name}.jpg"
    for q in (94, 90, 86, 80):
        img.save(target, quality=q, optimize=True, subsampling=0)
        if target.stat().st_size <= LIMIT:
            break
    print(f"{target}: {img.width}x{img.height}, {target.stat().st_size / 1e6:.2f} MB", flush=True)


def take(name: str, out: Path, work: Path, lead: int | None) -> None:
    shot, at, warm, *more = STILLS[name]
    here = work / name
    here.mkdir(parents=True, exist_ok=True)
    for old in here.glob("*.png"):
        old.unlink()
    size = "%dx%d" % SIZE
    cmd = [os.environ.get("GODOT", "godot"), "--path", str(ROOT), "--rendering-method", "forward_plus", "--resolution", size,
           "--fixed-fps", "30", "-s", "res://tools/trailer/play_director.gd", "--",
           f"shot={shot}", f"stills={at}", f"lead={lead or warm}", f"out={here}", *more]
    if not os.environ.get("DISPLAY") and shutil.which("xvfb-run"):
        cmd = ["xvfb-run", "-a", "-s", f"-screen 0 {size}x24"] + cmd
    # (A data folder of its own: nothing here touches the saves of whoever runs it.)
    env = dict(os.environ, XDG_DATA_HOME=str(work / "data" / name))
    with open(here / "log.txt", "w") as log:
        subprocess.run(cmd, stdout=log, stderr=subprocess.STDOUT, env=env, check=False)
    shots = sorted(here.glob("*.png"))
    if not shots:
        print(f"{name}: no picture (see {here / 'log.txt'})")
        return
    save(name, Image.open(shots[0]).convert("RGB"), out)


def main() -> None:
    args = sys.argv[1:]
    out, work, lead, takes, names = ROOT / "itch/screenshots", None, None, None, []
    while args:
        a = args.pop(0)
        if a == "--out":
            out = Path(args.pop(0)).resolve()
        elif a == "--work":
            work = Path(args.pop(0)).resolve()
        elif a == "--lead":
            lead = int(args.pop(0))
        elif a == "--from":
            takes = Path(args.pop(0)).resolve()
        elif a in STILLS:
            names.append(a)
        else:
            sys.exit(__doc__ + f"\nno still called {a}\n")
    out.mkdir(parents=True, exist_ok=True)
    if takes is not None:
        for name in names or STILLS:
            cut(name, out, takes)
        return
    if work is None:
        work = Path(tempfile.mkdtemp(prefix="stills_"))
    for name in names or STILLS:
        take(name, out, work, lead)


if __name__ == "__main__":
    main()
