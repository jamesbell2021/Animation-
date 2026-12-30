#!/usr/bin/env python3
"""Makes the build smaller: the pictures Godot takes out of the characters' GLBs are
stored nearly without loss, not wholly without.

    python3 tools/pack_textures.py            (from sea-they-are-angry/)

They are JPEGs in the GLB, a third of a megabyte or so each, and Godot's own choice is to
keep them pixel for pixel, at seven megabytes. This sets each to "lossy", at 0.95, in its
.import file; the next import (the editor, or --editor --quit) does the work. Run it after
a first import has put the pictures there: scripts/export_windows.sh does both. (The
.import files aren't kept in git, so a fresh clone starts from Godot's choice again; it
only costs space.) Pictures that hold numbers, and any with a see-through part, are left.
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FOLDERS = ["art/characters", "art/wildlife"]
QUALITY = 0.95


def has_alpha(path: Path) -> bool:
    """Whether a PNG has an alpha channel (a JPEG never has)."""
    if path.suffix != ".png":
        return False
    head = path.read_bytes()[:26]
    return head[25] in (4, 6)


def main() -> None:
    n = 0
    for folder in FOLDERS:
        for imp in sorted((ROOT / folder).glob("*.import")):
            pic = imp.with_suffix("")
            if pic.suffix not in (".jpg", ".png") or not pic.exists():
                continue
            s = imp.read_text()
            # (Only what came out of a GLB: Godot notes where it got it.)
            if "generator_parameters" not in s or has_alpha(pic):
                continue
            t = re.sub(r"^compress/mode=0$", "compress/mode=1", s, flags=re.M)
            t = re.sub(r"^compress/lossy_quality=.*$", f"compress/lossy_quality={QUALITY}", t, flags=re.M)
            if t != s:
                imp.write_text(t)
                n += 1
    print(f"{n} pictures to be stored smaller at the next import")


if __name__ == "__main__":
    sys.exit(main())
