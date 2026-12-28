#!/usr/bin/env python3
"""Gives the exported Windows program its own icon, name and version.

    python3 tools/brand_exe.py build/windows/SeaTheyAreAngry.exe [--icon FILE] [--name NAME] [--check]

Godot's exporter can do this only with rcedit (and Wine, off Windows); this needs neither.
It rebuilds the program's resource section in place: the icon at every size Windows asks
for, the name and version shown in a file's Properties and in Task Manager (both read from
project.godot, unless it's given another --name), and the manifest as Godot wrote it, byte for byte. Nothing else in the
file moves, and no section changes size. Run it after every export, before zipping.

It won't write a program that Windows would refuse to start (faults(), below). --check
writes nothing: it prints what a program has, and ends in failure if Windows would refuse it.
"""
import io
import re
import struct
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
ICON, GROUP, VERSION, MANIFEST = 3, 14, 16, 24
ENGLISH = 1033
PUBLISHER = "3BL_Indie"


class Pe:
    """As much of a Windows program's layout as its resources need."""

    def __init__(self, data: bytes) -> None:
        self.d = bytearray(data)
        self.pe, = struct.unpack_from("<I", self.d, 0x3C)
        if self.d[:2] != b"MZ" or self.d[self.pe:self.pe + 4] != b"PE\0\0":
            sys.exit("not a Windows program")
        count, = struct.unpack_from("<H", self.d, self.pe + 6)
        size, = struct.unpack_from("<H", self.d, self.pe + 20)
        self.opt = self.pe + 24
        magic, = struct.unpack_from("<H", self.d, self.opt)
        self.dirs = self.opt + (112 if magic == 0x20B else 96)
        self.at = None
        for i in range(count):
            o = self.opt + size + 40 * i
            name, vsize, va, rsize, raw = struct.unpack_from("<8sIIII", self.d, o)
            if name.rstrip(b"\0") == b".rsrc":
                self.at, self.vsize, self.va, self.rsize, self.raw = o, vsize, va, rsize, raw
        if self.at is None:
            sys.exit("it has no resources to change")
        signed, = struct.unpack_from("<I", self.d, self.dirs + 8 * 4 + 4)
        if signed:
            sys.exit("it's signed: change it before signing, not after")

    def resources(self) -> dict:
        """{(type, name, language): bytes}"""
        out = {}

        def walk(off: int, path: tuple) -> None:
            named, ids = struct.unpack_from("<HH", self.d, self.raw + off + 12)
            for k in range(named + ids):
                name, to = struct.unpack_from("<II", self.d, self.raw + off + 16 + 8 * k)
                if name & 0x80000000:
                    q = self.raw + (name & 0x7FFFFFFF)
                    n, = struct.unpack_from("<H", self.d, q)
                    name = self.d[q + 2:q + 2 + 2 * n].decode("utf-16-le")
                if to & 0x80000000:
                    walk(to & 0x7FFFFFFF, path + (name,))
                else:
                    rva, n, _page, _z = struct.unpack_from("<IIII", self.d, self.raw + to)
                    s = self.raw + rva - self.va
                    out[path + (name,)] = bytes(self.d[s:s + n])

        walk(0, ())
        return out

    def put(self, res: dict) -> None:
        blob = lay_out(res, self.va)
        if len(blob) > self.rsize:
            sys.exit(f"the new resources need {len(blob)} bytes and there's room for {self.rsize}: a smaller icon")
        self.d[self.raw:self.raw + self.rsize] = blob + bytes(self.rsize - len(blob))
        # The section keeps its size, with nothing in what's left over. Windows wants each one
        # to begin where the last ends: made smaller, this left a gap before the next, and
        # Windows said "This app can't run on your PC".
        size = max(self.vsize, len(blob))
        struct.pack_into("<I", self.d, self.at + 8, size)
        struct.pack_into("<I", self.d, self.dirs + 8 * 2 + 4, size)
        self.sum_up()

    def sum_up(self) -> None:
        """The header's checksum, over the file as it is now."""
        at = self.opt + 64
        struct.pack_into("<I", self.d, at, 0)
        data = bytes(self.d) + bytes(-len(self.d) % 4)
        total = 0
        for i in range(0, len(data), 1 << 20):
            part = data[i:i + (1 << 20)]
            total += sum(struct.unpack("<%dH" % (len(part) // 2), part))
        while total >> 16:
            total = (total & 0xFFFF) + (total >> 16)
        struct.pack_into("<I", self.d, at, total + len(self.d))


def faults(data: bytes) -> list:
    """What would make Windows refuse to start the program ("This app can't run on your PC"),
    by the rules it reads one by. Nothing, if it's sound. Wine doesn't keep to them: that a
    program runs there says nothing about any of this."""
    pe, = struct.unpack_from("<I", data, 0x3C)
    if data[:2] != b"MZ" or data[pe:pe + 4] != b"PE\0\0":
        return ["it isn't a Windows program"]
    machine, count = struct.unpack_from("<HH", data, pe + 4)
    size, = struct.unpack_from("<H", data, pe + 20)
    opt = pe + 24
    magic, = struct.unpack_from("<H", data, opt)
    if (machine, magic) != (0x8664, 0x20B):
        return ["it isn't for 64-bit Windows"]
    start, = struct.unpack_from("<I", data, opt + 16)
    step, grain = struct.unpack_from("<II", data, opt + 32)
    image, headers = struct.unpack_from("<II", data, opt + 56)
    kinds, = struct.unpack_from("<I", data, opt + 108)

    def up(n: int) -> int:
        return (n + step - 1) // step * step

    bad, parts, after = [], [], up(headers)
    for i in range(count):
        o = opt + size + 40 * i
        name, vsize, va, rsize, raw = struct.unpack_from("<8sIIII", data, o)
        flags, = struct.unpack_from("<I", data, o + 36)
        name = name.rstrip(b"\0").decode("latin-1")
        if va != after:
            bad.append(f"{name} begins at {va:#x} and what's before it ends at {after:#x}")
        if rsize and (raw % grain or raw + rsize > len(data)):
            bad.append(f"{name} isn't all in the file")
        after = va + up(vsize or rsize)
        parts.append((va, after, flags))
    if opt + size + 40 * count > headers:
        bad.append("the list of its sections is longer than its headers")
    if image != after:
        bad.append(f"it says it's {image:#x} long in memory and it's {after:#x}")
    if not any(va <= start < end and flags & 0x20000000 for va, end, flags in parts):
        bad.append("where it starts isn't code")
    for i in range(min(kinds, 16)):
        at, n = struct.unpack_from("<II", data, opt + 112 + 8 * i)
        # (The fifth, a signature, is by its place in the file and isn't in any section.)
        if n and not (at + n <= len(data) if i == 4 else any(va <= at and at + n <= end for va, end, _ in parts)):
            bad.append(f"table {i} isn't inside one section")
    return bad


def lay_out(res: dict, va: int) -> bytes:
    """The resource section: three levels of tables, the names, what's where, and the data."""
    tree = {}
    for (t, n, lang), data in res.items():
        tree.setdefault(t, {}).setdefault(n, {})[lang] = data

    def order(keys):
        # Names first, in order, then numbers.
        return sorted((k for k in keys if isinstance(k, str)), key=str.upper) + sorted(k for k in keys if isinstance(k, int))

    tables, names, leaves = [], {}, []

    def table(node, depth):
        me = len(tables)
        tables.append(None)
        rows = []
        for k in order(node):
            if isinstance(k, str):
                names.setdefault(k, 0)
            if depth < 2:
                rows.append((k, ("table", table(node[k], depth + 1))))
            else:
                leaves.append(node[k])
                rows.append((k, ("leaf", len(leaves) - 1)))
        tables[me] = rows
        return me

    table(tree, 0)
    where, at = [], 0
    for rows in tables:
        where.append(at)
        at += 16 + 8 * len(rows)
    for k in names:
        names[k] = at
        at += 2 + 2 * len(k)
    at += -at % 4
    entries = at
    at += 16 * len(leaves)
    spots = []
    for data in leaves:
        at += -at % 8
        spots.append(at)
        at += len(data)
    out = bytearray(at + (-at % 4))
    for rows, o in zip(tables, where):
        named = sum(isinstance(k, str) for k, _ in rows)
        struct.pack_into("<IIHHHH", out, o, 0, 0, 0, 0, named, len(rows) - named)
        for i, (k, (what, n)) in enumerate(rows):
            key = 0x80000000 | names[k] if isinstance(k, str) else k
            to = 0x80000000 | where[n] if what == "table" else entries + 16 * n
            struct.pack_into("<II", out, o + 16 + 8 * i, key, to)
    for k, o in names.items():
        struct.pack_into("<H", out, o, len(k))
        out[o + 2:o + 2 + 2 * len(k)] = k.encode("utf-16-le")
    for i, (data, o) in enumerate(zip(leaves, spots)):
        struct.pack_into("<IIII", out, entries + 16 * i, va + o, len(data), 0, 0)
        out[o:o + len(data)] = data
    return bytes(out)


def icons(img: Image.Image) -> list:
    """[(side, bytes)]: plain bitmaps up to 64, as everything can read them; PNGs above."""
    out = []
    for side in (16, 24, 32, 48, 64, 128, 256):
        im = img.resize((side, side), Image.LANCZOS)
        if side > 64:
            f = io.BytesIO()
            im.save(f, "PNG", optimize=True)
            data = f.getvalue()
            if side == 256 and len(data) > 90000:
                # (256 colours, dithered: nobody will know, and it has to fit.)
                f = io.BytesIO()
                im.convert("RGB").quantize(256, dither=Image.FLOYDSTEINBERG).save(f, "PNG", optimize=True)
                data = f.getvalue()
        else:
            r, g, b, a = im.split()
            rows = Image.merge("RGBA", (b, g, r, a)).transpose(Image.FLIP_TOP_BOTTOM).tobytes()
            head = struct.pack("<IiiHHIIiiII", 40, side, side * 2, 1, 32, 0, len(rows), 0, 0, 0, 0)
            data = head + rows + bytes((side + 31) // 32 * 4 * side)
        out.append((side, data))
    return out


def group(made: list) -> bytes:
    out = struct.pack("<HHH", 0, 1, len(made))
    for i, (side, data) in enumerate(made):
        out += struct.pack("<BBBBHHIH", side % 256, side % 256, 0, 0, 1, 32, len(data), i + 1)
    return out


def version_info(name: str, version: str, exe: str) -> bytes:
    def node(key: str, value: bytes = b"", length: int = 0, text: int = 1, kids: bytes = b"") -> bytes:
        head = 6 + len(key) * 2 + 2
        body = key.encode("utf-16-le") + b"\0\0" + bytes(-head % 4) + value
        if kids:
            body += bytes(-(6 + len(body)) % 4) + kids
        n = 6 + len(body)
        return struct.pack("<HHH", n, length, text) + body

    def pad(b: bytes) -> bytes:
        return b + bytes(-len(b) % 4)

    parts = [int(x) for x in re.findall(r"\d+", version)][:4]
    parts += [0] * (4 - len(parts))
    hi, lo = parts[0] << 16 | parts[1], parts[2] << 16 | parts[3]
    fixed = struct.pack("<13I", 0xFEEF04BD, 0x10000, hi, lo, hi, lo, 0x3F, 0, 0x40004, 1, 0, 0, 0)
    rows = b""
    for k, v in [("CompanyName", PUBLISHER), ("FileDescription", name), ("FileVersion", version), ("InternalName", Path(exe).stem),
            ("OriginalFilename", exe), ("ProductName", name), ("ProductVersion", version)]:
        rows += pad(node(k, v.encode("utf-16-le") + b"\0\0", len(v) + 1))
    strings = pad(node("StringFileInfo", kids=pad(node("040904B0", kids=rows))))
    var = node("VarFileInfo", kids=node("Translation", struct.pack("<HH", 0x409, 1200), 4, 0))
    return node("VS_VERSION_INFO", fixed, len(fixed), 0, strings + var)


def show(res: dict) -> None:
    called = {ICON: "icon", GROUP: "icon group", VERSION: "version", MANIFEST: "manifest"}
    for (t, n, lang), data in res.items():
        print(f"  {called.get(t, t)} {n} (language {lang}): {len(data)} bytes")
        if t == VERSION:
            text = data.decode("utf-16-le", "replace")
            for k in ("CompanyName", "FileDescription", "FileVersion", "ProductName", "ProductVersion"):
                i = text.find(k + "\0")
                if i >= 0:
                    print(f"    {k}: {text[i + len(k):].lstrip(chr(0)).split(chr(0))[0]}")


def refused(pe: Pe) -> None:
    bad = faults(bytes(pe.d))
    if bad:
        sys.exit("Windows would refuse to start it: " + "; ".join(bad))


def main() -> None:
    args, icon, name, check, exe = sys.argv[1:], ROOT / "art/ui/icon.png", None, False, None
    while args:
        a = args.pop(0)
        if a == "--icon":
            icon = Path(args.pop(0))
        elif a == "--name":
            name = args.pop(0)
        elif a == "--check":
            check = True
        elif exe is None and not a.startswith("-"):
            exe = Path(a)
        else:
            sys.exit(__doc__)
    if exe is None:
        sys.exit(__doc__)
    pe = Pe(exe.read_bytes())
    was = pe.resources()
    if check:
        show(was)
        refused(pe)
        print("  sound: Windows will start it")
        return
    settings = (ROOT / "project.godot").read_text()
    name = name or re.search(r'^config/name="(.*)"', settings, re.M)[1]
    version = re.search(r'^config/version="(.*)"', settings, re.M)[1]
    made = icons(Image.open(icon).convert("RGBA"))
    res = {k: v for k, v in was.items() if k[0] not in (ICON, GROUP, VERSION)}
    for i, (_side, data) in enumerate(made):
        res[(ICON, i + 1, ENGLISH)] = data
    # (Under the name Godot looks for when it gives its window an icon.)
    held = [k[1] for k in was if k[0] == GROUP]
    res[(GROUP, held[0] if held else "GODOT_ICON", ENGLISH)] = group(made)
    res[(VERSION, 1, ENGLISH)] = version_info(name, version, exe.name)
    size = len(pe.d)
    pe.put(res)
    again = Pe(bytes(pe.d)).resources()
    if again != res or len(pe.d) != size or any(again.get(k) != v for k, v in was.items() if k[0] == MANIFEST):
        sys.exit("what was written doesn't read back: left as it was")
    refused(pe)
    exe.write_bytes(pe.d)
    print(f"{exe}: {name} {version}")
    show(again)


if __name__ == "__main__":
    main()
