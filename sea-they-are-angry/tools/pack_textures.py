#!/usr/bin/env python3
"""Makes the build smaller, and lighter on the graphics card: the pictures Godot takes out
of the characters' GLBs are stored nearly without loss, not wholly without, and the
surfaces' own pictures (art/textures/scans) the way a graphics card keeps them.

    python3 tools/pack_textures.py            (from sea-they-are-angry/)

They are JPEGs in the GLB, a third of a megabyte or so each, and Godot's own choice is to
keep them pixel for pixel, at seven megabytes. This sets each to "lossy", at 0.95, in its
.import file; the next import (the editor, or --editor --quit) does the work. Run it after
a first import has put the pictures there: scripts/export_windows.sh does both. (The
.import files aren't kept in git, so a fresh clone starts from Godot's choice again; it
only costs space.) Pictures that hold numbers, and any with a see-through part, are left.

The surfaces (art/source/textures/build_scans.py) are three to a kind and most of them a
thousand points square: as they come they'd fill a card with a gigabyte and take a second
each to make smaller copies of when the game starts. So they are imported compressed, for
the card to read as they are, with their smaller copies made already, and the roughness of
those worked out from the relief that's been lost in them (so wet stone far off doesn't
sparkle). Those .import files *are* kept in git; this writes them for a new kind.

So are the cloths' (art/textures/cloth): the stuffs are one picture of ten, laid five across
and two down, for the card to keep as a pile it can take any one of; and each person's map
holds numbers, which mustn't be smoothed, squeezed or recoloured.
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FOLDERS = ["art/characters", "art/wildlife"]
QUALITY = 0.95
SCANS = "art/textures/scans"
CLOTHS = "art/textures/cloth"
# Godot's importers' names for things (4.3).
PILE = {
    "compress/mode": "2", "compress/high_quality": "true", "compress/lossy_quality": "0.7", "compress/hdr_compression": "1",
    "compress/channel_pack": "1", "mipmaps/generate": "true", "mipmaps/limit": "-1", "slices/horizontal": "5", "slices/vertical": "2",
}


def has_alpha(path: Path) -> bool:
    """Whether a PNG has an alpha channel (a JPEG never has)."""
    if path.suffix != ".png":
        return False
    head = path.read_bytes()[:26]
    return head[25] in (4, 6)


def told(imp: Path, want: dict) -> bool:
    """Puts what's wanted in an .import file's settings; whether it was anything new."""
    s = imp.read_text()
    t = s
    for key, value in want.items():
        t = re.sub(rf"^{re.escape(key)}=.*$", f"{key}={value}", t, flags=re.M)
    if t != s:
        imp.write_text(t)
    return t != s


def scans() -> int:
    """How the surfaces are to be imported; returns how many were told anything new."""
    n = 0
    for imp in sorted((ROOT / SCANS).glob("*.jpg.import")):
        kind, _, what = imp.name.removesuffix(".jpg.import").rpartition("_")
        want = {
            "compress/mode": "2", "mipmaps/generate": "true", "detect_3d/compress_to": "0",
            "compress/normal_map": "1" if what == "normal" else "2",
            "roughness/mode": "3" if what == "orh" else "1",
            "roughness/src_normal": f'"res://{SCANS}/{kind}_normal.jpg"' if what == "orh" else '""',
        }
        n += told(imp, want)
    return n


def cloths() -> int:
    """How the cloths and the maps of who wears them are to be imported; how many were new."""
    pile = ROOT / CLOTHS / "fabrics.jpg.import"
    n = 0
    if not pile.exists() or "2d_array_texture" not in pile.read_text():
        pile.write_text('[remap]\n\nimporter="2d_array_texture"\ntype="CompressedTexture2DArray"\n\n[deps]\n\n'
                        f'source_file="res://{CLOTHS}/fabrics.jpg"\n\n[params]\n\n' + "".join(f"{k}={v}\n" for k, v in PILE.items()))
        n += 1
    for imp in sorted((ROOT / CLOTHS).glob("*.png.import")):
        n += told(imp, {"compress/mode": "0", "mipmaps/generate": "true", "process/fix_alpha_border": "false", "detect_3d/compress_to": "0"})
    return n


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
    print(f"{n} pictures to be stored smaller at the next import, {scans()} surfaces to be compressed, {cloths()} cloths")


if __name__ == "__main__":
    sys.exit(main())
