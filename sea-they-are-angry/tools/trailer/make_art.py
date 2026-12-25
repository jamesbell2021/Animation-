#!/usr/bin/env python3
"""Makes the page's key art from the game: cover, banner, icon, and a thumbnail for each film.

    python3 tools/trailer/make_art.py [name ...] [--out DIR] [--work DIR] [--keep]

Each is one moment of a shot staged for it in tools/trailer/hold_director.gd (ART, below),
drawn by the game at twice the size, and lettered here in the game's own faces. Names make
only those. --keep letters the stills already in the work folder instead of taking them
again. GODOT is the engine's binary (default: godot); no display, and it uses xvfb-run.
"""
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[2]
TITLE = str(ROOT / "fonts/IMFellEnglishSC.ttf")
TYPED = str(ROOT / "fonts/SpecialElite.ttf")
GOLD_TOP, GOLD_LOW = (255, 226, 158), (232, 166, 66)
PALE = (232, 226, 210)

# name: shot, seconds after its take starts, frames drawn before it, the size it's drawn
# at, the size it's saved at, and its lettering: lines of the title, the height of a line
# and the top of the first (parts of the picture's height), where across (a part of its
# width), and "under" it, smaller lines and the size of each (parts of a title line's).
# "crop" takes a part of the picture first: left, top, right and bottom, as parts of its
# width and height.
ART = {
    "cover_630x500.png": dict(shot="a_cover", at=0.6, lead=20, draw=(1260, 1000), save=(630, 500),
        title=["Sea They", "Are Angry"], line=0.146, top=0.012, x=0.5),
    "banner_960x320.png": dict(shot="a_banner", at=0.6, lead=20, draw=(1920, 640), save=(960, 320),
        title=["Sea They", "Are Angry"], line=0.245, top=0.025, x=0.27, crop=(0.105, 0.105, 1.0, 1.0)),
    "icon_512.png": dict(shot="a_icon", at=1.5, lead=8, draw=(1024, 1024), save=(512, 512), title=[],
        crop=(0.17, 0.19, 0.85, 0.87)),
    "thumbnail_1920x1080.jpg": dict(shot="a_cover", at=0.6, lead=20, draw=(1920, 1080), save=(1920, 1080),
        title=["Sea They", "Are Angry"], line=0.160, top=0.050, x=0.235),
    "vertical_1080x1920.jpg": dict(shot="t_end", at=0.6, lead=20, draw=(1080, 1920), save=(1080, 1920),
        title=["Sea They", "Are Angry"], line=0.088, top=0.095, x=0.5),
}


def still(name: str, work: Path, keep: bool) -> Path | None:
    a = ART[name]
    here = work / Path(name).stem
    have = sorted(here.glob("*.png"))
    if keep and have:
        return have[0]
    here.mkdir(parents=True, exist_ok=True)
    for old in have:
        old.unlink()
    size = "%dx%d" % a["draw"]
    cmd = [os.environ.get("GODOT", "godot"), "--path", str(ROOT), "--rendering-method", "forward_plus", "--resolution", size,
           "--fixed-fps", "30", "-s", "res://tools/trailer/play_director.gd", "--",
           f"shot={a['shot']}", f"stills={a['at']}", f"lead={a['lead']}", f"out={here}"]
    if not os.environ.get("DISPLAY") and shutil.which("xvfb-run"):
        cmd = ["xvfb-run", "-a", "-s", f"-screen 0 {size}x24"] + cmd
    env = dict(os.environ, XDG_DATA_HOME=str(work / "data" / Path(name).stem))
    with open(here / "log.txt", "w") as log:
        subprocess.run(cmd, stdout=log, stderr=subprocess.STDOUT, env=env, check=False)
    have = sorted(here.glob("*.png"))
    return have[0] if have else None


def letter(img: Image.Image, a: dict) -> Image.Image:
    """The title over the picture: gold, lit from above, on a soft dark of its own."""
    w, h = img.size
    lines = a["title"]
    if not lines:
        return img
    tall = a["line"] * h
    font = ImageFont.truetype(TITLE, int(tall * 1.02))
    mask = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(mask)
    y = a["top"] * h
    for text in lines:
        d.text((a["x"] * w, y), text, font=font, fill=255, anchor="ma")
        y += tall
    under, words = Image.new("L", (w, h), 0), []
    y += tall * 0.24
    for text, part in a.get("under", []):
        small = ImageFont.truetype(TYPED, int(tall * part))
        words.append(((a["x"] * w, y), text, small))
        ImageDraw.Draw(under).text(words[-1][0], text, font=small, fill=255, anchor="ma")
        y += tall * part * 1.55
    if words:
        soft = under.filter(ImageFilter.GaussianBlur(tall * 0.07)).point(lambda v: min(255, int(v * 2.2)))
        img = Image.composite(Image.new("RGB", (w, h), (3, 5, 10)), img, soft.point(lambda v: int(v * 0.7)))
    # Shade behind it, and the light it seems to give off.
    dark = mask.filter(ImageFilter.GaussianBlur(tall * 0.16)).point(lambda v: min(255, int(v * 1.9)))
    img = Image.composite(Image.new("RGB", (w, h), (3, 5, 10)), img, dark.point(lambda v: int(v * 0.62)))
    glow = mask.filter(ImageFilter.GaussianBlur(tall * 0.20)).point(lambda v: int(v * 0.42))
    warm = Image.composite(Image.new("RGB", (w, h), (255, 150, 40)), Image.new("RGB", (w, h)), glow)
    img = ImageChops.screen(img, warm.point(lambda v: int(v * 0.55)))
    drop = ImageChops.offset(mask, int(tall * 0.022), int(tall * 0.034)).filter(ImageFilter.GaussianBlur(tall * 0.012))
    img = Image.composite(Image.new("RGB", (w, h), (8, 5, 3)), img, drop)
    # The gold: paler at the head of each letter than at its foot.
    gold = Image.new("RGB", (1, h))
    for j in range(h):
        k = ((j - a["top"] * h) / tall) % 1.0 if j >= a["top"] * h else 0.0
        k = min(1.0, max(0.0, (k - 0.22) / 0.62))
        gold.putpixel((0, j), tuple(int(p + (q - p) * k) for p, q in zip(GOLD_TOP, GOLD_LOW)))
    img = Image.composite(gold.resize((w, h)), img, mask)
    d = ImageDraw.Draw(img)
    for at, text, small in words:
        d.text((at[0] + 2, at[1] + 2), text, font=small, fill=(4, 4, 6), anchor="ma")
        d.text(at, text, font=small, fill=PALE, anchor="ma")
    return img


def lettering(size: tuple, a: dict) -> Image.Image:
    """The title alone on nothing, to lie over a film: what letter() does to black and to
    white says how much of it there is at each point, and of what colour."""
    import numpy as np
    black, white = (np.asarray(letter(Image.new("RGB", size, (v, v, v)), a), dtype=float) for v in (0, 255))
    there = np.clip(1.0 - (white - black).mean(axis=2) / 255.0, 0.0, 1.0)
    colour = np.clip(black / np.maximum(there, 1e-3)[..., None], 0.0, 255.0)
    return Image.fromarray(np.dstack([colour, there * 255.0]).round().astype("uint8"), "RGBA")


def make(name: str, out: Path, work: Path, keep: bool) -> None:
    a = ART[name]
    src = still(name, work, keep)
    if src is None:
        print(f"{name}: no picture (see {work / Path(name).stem / 'log.txt'})")
        return
    img = Image.open(src).convert("RGB")
    if a.get("crop"):
        w, h = img.size
        x0, y0, x1, y1 = a["crop"]
        img = img.crop((int(x0 * w), int(y0 * h), int(x1 * w), int(y1 * h))).resize((w, h), Image.LANCZOS)
    img = letter(img, a).resize(a["save"], Image.LANCZOS)
    target = out / name
    if target.suffix == ".jpg":
        img.save(target, quality=92, optimize=True, subsampling=0)
    else:
        img.save(target, optimize=True)
    print(f"{target}: {img.width}x{img.height}, {target.stat().st_size / 1e3:.0f} KB", flush=True)


def main() -> None:
    args = sys.argv[1:]
    out, work, keep, names = ROOT / "itch/art", None, False, []
    while args:
        a = args.pop(0)
        if a == "--out":
            out = Path(args.pop(0)).resolve()
        elif a == "--work":
            work = Path(args.pop(0)).resolve()
        elif a == "--keep":
            keep = True
        elif a in ART:
            names.append(a)
        else:
            sys.exit(__doc__ + f"\nno picture called {a}; there are {', '.join(ART)}\n")
    out.mkdir(parents=True, exist_ok=True)
    if work is None:
        work = Path(tempfile.mkdtemp(prefix="art_"))
    for name in names or ART:
        make(name, out, work, keep)


if __name__ == "__main__":
    main()
