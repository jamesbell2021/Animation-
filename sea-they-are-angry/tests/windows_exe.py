#!/usr/bin/env python3
"""The Windows program, looked over as Windows itself does before starting one.

    python3 tests/windows_exe.py [windows_release_x86_64.exe]

It takes the program Godot exports with, gives a copy our icon, name and version
(tools/brand_exe.py), and checks that Windows would start it. Then it spoils the copy, one way
at a time, to be sure that each would be caught: the first is what 2.2.0 to 2.2.2 went out
with. (They ran under Wine, which doesn't mind.) tests/run_all.sh runs it.
"""
import struct
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from brand_exe import GROUP, ICON, MANIFEST, VERSION, Pe, faults  # noqa: E402

TEMPLATE = Path.home() / ".local/share/godot/export_templates/4.3.stable/windows_release_x86_64.exe"
bad = 0


def check(what: str, ok: bool, more: str = "") -> None:
    global bad
    bad += not ok
    print(("PASS  " if ok else "FAIL  ") + what + (f" ({more})" if more and not ok else ""))


def spoilt(data: bytes, at: int, by: int) -> bytes:
    d = bytearray(data)
    n, = struct.unpack_from("<I", d, at)
    struct.pack_into("<I", d, at, n + by)
    return bytes(d)


def main() -> None:
    template = Path(sys.argv[1]) if len(sys.argv) > 1 else TEMPLATE
    if not template.is_file():
        print(f"SKIP  Godot's Windows export template isn't here ({template})")
        return
    theirs = template.read_bytes()
    check("Godot's own program is sound", faults(theirs) == [], "; ".join(faults(theirs)))
    with tempfile.TemporaryDirectory() as tmp:
        exe = Path(tmp) / "SeaTheyAreAngry.exe"
        exe.write_bytes(theirs)
        run = [sys.executable, str(ROOT / "tools/brand_exe.py"), str(exe)]
        made = subprocess.run(run, capture_output=True, text=True)
        check("ours is made", made.returncode == 0, made.stderr.strip())
        ours = exe.read_bytes()
        check("Windows would start ours", faults(ours) == [], "; ".join(faults(ours)))

        a, b = Pe(theirs), Pe(ours)
        res = b.resources()
        kinds = {k[0] for k in res}
        check("it has our icon, name and version", {ICON, GROUP, VERSION} <= kinds)
        check("its manifest is Godot's", [v for k, v in res.items() if k[0] == MANIFEST] == [v for k, v in a.resources().items() if k[0] == MANIFEST])
        # The checksum is the only thing that may differ outside the resources.
        for p in (a, b):
            struct.pack_into("<I", p.d, p.opt + 64, 0)
            p.d[p.raw:p.raw + p.rsize] = bytes(p.rsize)
        check("nothing but the resources has changed", a.d == b.d)

        size, headers = b.at + 8, b.opt + 60
        for what, d in [("a section made smaller", spoilt(ours, size, -0x9000)), ("a section made bigger", spoilt(ours, size, 0x9000)),
                ("half a download", ours[:len(ours) // 2]), ("the wrong length in memory", spoilt(ours, b.opt + 56, 0x1000)),
                ("headers too short for their list", spoilt(ours, headers, -0x200)), ("a start that isn't code", spoilt(ours, b.opt + 16, 0x5000000)),
                ("a table outside its section", spoilt(ours, b.dirs + 8 * 5, 0x100000))]:
            check("caught: " + what, faults(d) != [])
        # The demo's is called something else (scripts/pack_itch.sh).
        exe.write_bytes(theirs)
        subprocess.run(run + ["--name", "Something Else"], capture_output=True)
        demo = exe.read_bytes()
        info = b"".join(v for k, v in Pe(demo).resources().items() if k[0] == VERSION)
        check("and by another name", faults(demo) == [] and info.count("Something Else".encode("utf-16-le")) == 2)

        exe.write_bytes(spoilt(ours, size, -0x9000))
        check("--check fails for a spoilt one", subprocess.run(run + ["--check"], capture_output=True).returncode != 0)
        exe.write_bytes(ours)
        check("--check passes a sound one", subprocess.run(run + ["--check"], capture_output=True).returncode == 0)
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
