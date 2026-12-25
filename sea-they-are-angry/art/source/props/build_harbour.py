"""Things that stand about the harbour and are seen from close by.

    blender -b -P art/source/props/build_harbour.py -- art/props/harbour [lifebelt …] [--preview dir]

They stand on the ground at the origin and face -Y (toward +Z in the game). Life size.
"""

import math
import os
import random
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.dont_write_bytecode = True
import kit  # noqa: E402
from kit import Thing  # noqa: E402

ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
PREVIEW = ARGV[ARGV.index("--preview") + 1] if "--preview" in ARGV else ""
if PREVIEW:
    ARGV = ARGV[:ARGV.index("--preview")]
OUT = ARGV[0] if ARGV else "art/props/harbour"
ONLY = ARGV[1:]


def _arc(cx, cz, y, r, a, b, n):
    return [(cx + r * math.cos(a + (b - a) * i / n), y, cz + r * math.sin(a + (b - a) * i / n)) for i in range(n + 1)]


def build_lifebelt():
    """A cork ring in painted canvas on its board, with the line to throw after it."""
    g = Thing("lifebelt")
    rnd = random.Random(3)
    cz, front = 1.34, -0.055
    # The post, let into the quay, and its cap.
    g.box((0.092, 0.092, 1.80), (0, 0.030, 0.90), "white", bevel=0.007)
    g.box((0.096, 0.096, 0.22), (0, 0.030, 0.36), "red", bevel=0.006)
    g.box((0.118, 0.118, 0.020), (0, 0.030, 1.808), "white", bevel=0.005)
    # The board: four planks on two battens, a drip board over them.
    for i in range(4):
        w = 0.212
        g.box((w - 0.004, 0.020, 0.93 + rnd.uniform(-0.004, 0.004)), (-0.318 + 0.212 * i, -0.036 + rnd.uniform(-0.0015, 0.0015), cz - 0.035), "red_dark", rot=(0, rnd.uniform(-0.002, 0.002), 0), bevel=0.0035)
        for z in (cz - 0.31, cz + 0.31):
            for dx in (-0.055, 0.055):
                g.lathe([(0.0042, 0.0), (0.0042, 0.0012), (0.0026, 0.0024)], "rusty", (-0.318 + 0.212 * i + dx, -0.0462, z + rnd.uniform(-0.004, 0.004)), (0, -1, 0), sides=10, worn=(0, 1))
    for z in (cz - 0.31, cz + 0.31):
        g.box((0.80, 0.026, 0.070), (0, -0.0135, z), "red_dark", bevel=0.004)
    g.box((0.93, 0.150, 0.022), (0, -0.060, cz + 0.452), "white", rot=(0.20, 0, 0), bevel=0.005)
    # The ring: canvas over cork, red and white by eighths, a band sewn round each join.
    r, thick = 0.278, 0.066
    y = front - thick - 0.004
    for i in range(8):
        a = math.tau * (i + 0.5) / 8
        g.pipe(_arc(0, cz, y, r, a, a + math.tau / 8, 9), thick, "red" if i % 2 == 0 else "white", sides=18, steps=1, caps=False)
    for i in range(8):
        a = math.tau * (i + 0.5) / 8
        g.pipe(_arc(0, cz, y, r, a - 0.010, a + 0.010, 2), thick + 0.0016, "white", sides=18, steps=1)
    # The grab line, seized to the ring at four places and hanging slack between them.
    pts = []
    for i in range(4):
        a = math.tau * i / 4 + math.tau / 16 * 2
        for k in range(6):
            t = k / 6
            b = a + t * math.tau / 4
            sag = math.sin(t * math.pi)
            rr = r + thick + 0.006 + 0.012 * sag
            pts.append((rr * math.cos(b), y - 0.012 - 0.030 * sag, cz + rr * math.sin(b) - 0.020 * sag * (1.0 if math.sin(b) > -0.2 else 0.2)))
    g.pipe(pts, 0.0062, "rope", sides=7, steps=4, closed=True)
    for i in range(4):
        a = math.tau * i / 4 + math.tau / 16 * 2
        g.pipe(_arc(0, cz, y, r, a - 0.075, a + 0.075, 4), thick + 0.0030, "webbing", sides=18, steps=1)
    # The two hooks it lifts off.
    for sx in (-1, 1):
        x = sx * 0.115
        top = cz + math.sqrt(max(r * r - x * x, 0.0)) - thick * 0.98
        g.pipe([(x, -0.046, top - 0.035), (x, -0.060, top - 0.014), (x, y + 0.02, top - 0.008), (x, y - 0.055, top - 0.010), (x, y - 0.082, top + 0.014), (x, y - 0.084, top + 0.042)], 0.0058, "iron", sides=8, steps=4)
    # The heaving line: a coil of rope on a peg in the middle of the ring.
    g.tube((0, -0.046, cz + 0.062), (0, -0.165, cz + 0.076), 0.0095, "iron", sides=10)
    for k in range(9):
        w = 0.070 + rnd.uniform(-0.006, 0.010)
        h = 0.118 + rnd.uniform(-0.012, 0.014)
        yy = -0.062 - 0.0105 * k + rnd.uniform(-0.002, 0.002)
        cx = rnd.uniform(-0.006, 0.006)
        line = [(cx + w * math.sin(math.tau * j / 12) * (0.72 + 0.28 * (1 - math.cos(math.tau * j / 12)) / 2), yy + 0.002 * math.sin(math.tau * j / 6 + k), cz + 0.088 - h * (1 - math.cos(math.tau * j / 12))) for j in range(12)]
        g.pipe(line, 0.0056, "rope", sides=7, steps=3, closed=True)
    # (Its turns taken round the coil, to hold it.)
    for k in range(4):
        z = cz - 0.030 - 0.0118 * k
        g.pipe([(-0.076, -0.108, z), (-0.050, -0.166, z + 0.002), (0.0, -0.176, z), (0.050, -0.166, z - 0.002), (0.076, -0.108, z), (0.050, -0.058, z), (-0.050, -0.058, z)], 0.0056, "rope", sides=7, steps=3, closed=True)
    # The plate that says what it's for.
    g.box((0.46, 0.006, 0.060), (0, -0.050, cz - 0.438), "white", bevel=0.002)
    for sx in (-1, 1):
        g.screw((sx * 0.215, -0.0531, cz - 0.438), (0, -1, 0), 0.005, "iron")
    g.mark("Plate", (0, -0.0545, cz - 0.438))
    return g


BUILDERS = {"lifebelt": build_lifebelt}
VIEW = {"lifebelt": 2.1}


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    random.seed(7)
    built = []
    for name in BUILDERS:
        if ONLY and name not in ONLY:
            continue
        ob, empties = BUILDERS[name]().finish()
        kit.export(OUT, name, ob, empties)
        built.append((name, ob))
    if PREVIEW:
        os.makedirs(PREVIEW, exist_ok=True)
        for name, ob in built:
            zs = [v.co.z for v in ob.data.vertices]
            mid = (0.0, 0.0, (min(zs) + max(zs)) * 0.5)
            kit.picture(os.path.join(PREVIEW, name + ".png"), [ob], size=(900, 900), across=VIEW[name], middle=mid, eye=(1.5, -3.0, 0.9))


main()
