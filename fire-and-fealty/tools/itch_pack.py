#!/usr/bin/env python3
"""Puts everything the itch.io page needs in one zip: the three builds, the pictures, the text and a page of steps.

    python3 tools/itch_pack.py        (after exporting to build/web, build/windows and build/linux)

Unzip it and open START-HERE.html. The zips inside go to itch.io one by one; the pack itself doesn't.
"""
import io
import os
import re
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ITCH = os.path.join(ROOT, "itch")
BUILD = os.path.join(ROOT, "build")
GAME, PICTURES, TEXT = "1-game-files", "2-pictures", "3-text"


def read(*path):
    with open(os.path.join(*path), encoding="utf-8") as f:
        return f.read()


def zip_folder(folder):
    out = io.BytesIO()
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for name in sorted(os.listdir(folder)):
            if not name.startswith(".") and not name.endswith(".import"):
                z.write(os.path.join(folder, name), name)  # keeps the "may be run" mark on the Linux build
    return out.getvalue()


def block(page, heading):
    """The text between the first pair of ``` lines under a heading of PAGE.md."""
    return re.search(r"^## %s.*?^```\n(.*?)^```" % re.escape(heading), page, re.S | re.M).group(1)


version = read(ITCH, "VERSION").strip()
assert 'config/version="%s"' % version in read(ROOT, "project.godot"), "itch/VERSION and project.godot disagree"
page = read(ITCH, "PAGE.md")
pictures = sorted(f for f in os.listdir(ITCH) if f.endswith(".png"))
start = read(ITCH, "START-HERE.html")
for name in pictures:
    start = re.sub(r"(?<=[\"'(])%s(?=[\"')])" % re.escape(name), PICTURES + "/" + name, start)

field = lambda name: re.search(r"^\| %s \| (.*?) \|$" % name, page, re.M).group(1)
texts = {
    "short-description.txt": field("Short description") + "\n",
    "tags.txt": field("Tags").replace("`", "").replace(", ", "\n") + "\n",
    "description.txt": block(page, "Description"),
    "install-instructions.txt": block(page, "Install instructions"),
    "devlog.txt": block(page, "Devlog post for " + version),
}

top = "Fire-and-Fealty-%s-itch-pack" % version
target = os.path.join(BUILD, top + ".zip")
with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED) as z:
    z.writestr(top + "/START-HERE.html", start)
    for platform, name in (("web", "itch-web"), ("windows", "windows"), ("linux", "linux")):
        data = zip_folder(os.path.join(BUILD, platform))
        name = "FireAndFealty-%s.zip" % name
        with open(os.path.join(BUILD, name), "wb") as f:
            f.write(data)
        z.writestr("%s/%s/%s" % (top, GAME, name), data, zipfile.ZIP_STORED)
    for name in pictures:
        z.write(os.path.join(ITCH, name), "%s/%s/%s" % (top, PICTURES, name))
    for name, text in texts.items():
        z.writestr("%s/%s/%s" % (top, TEXT, name), text.replace("\n", "\r\n"))  # so that Notepad shows the lines
print(target, "%.1f MB" % (os.path.getsize(target) / 1e6))
