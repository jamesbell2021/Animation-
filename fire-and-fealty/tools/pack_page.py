#!/usr/bin/env python3
"""Copies build/web to another folder for a host that limits the size of a file, cutting the engine into pieces.

    python3 tools/pack_page.py build/web build/page

The loading page (web/shell.html) joins the pieces again. itch.io doesn't need this: upload build/web as it is.
"""
import json
import os
import shutil
import sys

PIECE = 12_000_000
ABOUT = ("A turn-based medieval tabletop skirmish game with PlayStation-style 3D graphics. Pick a battle, then move "
         "painted lead figures over a hex board, roll dice, shoot fire arrows and storm a castle, against the computer "
         "or a friend at the same screen. A hex wargame in the manner of an old boxed miniatures game.")

src, dst = sys.argv[1:3]
os.makedirs(dst, exist_ok=True)
page = open(os.path.join(src, "index.html"), encoding="utf-8").read()
pieces = {}
for name in sorted(os.listdir(src)):
    path = os.path.join(src, name)
    if name.endswith((".wasm", ".pck")):
        data = open(path, "rb").read()
        files = []
        for i in range(0, len(data), PIECE):
            # Such hosts serve only file types they know, so every piece calls itself .wasm.
            files.append("%s.%d.wasm" % (name.replace("index.", "").replace("wasm", "engine").replace("pck", "game"), i // PIECE))
            with open(os.path.join(dst, files[-1]), "wb") as f:
                f.write(data[i:i + PIECE])
        pieces[name] = {"size": len(data), "files": files}
    elif name.endswith((".js", ".png")) and "touch-icon" not in name:
        shutil.copy(path, dst)
assert page.count("const PIECES = {};") == 1
page = page.replace("const PIECES = {};", "const PIECES = %s;" % json.dumps(pieces))
page = page.replace("</title>", '</title>\n<meta name="claude:search" content="%s">' % ABOUT, 1)
open(os.path.join(dst, "index.html"), "w", encoding="utf-8").write(page)
print({k: len(v["files"]) for k, v in pieces.items()})
