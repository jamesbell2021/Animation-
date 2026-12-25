"""Builds the guns in Blender: one GLB each in art/props/guns/.

    blender -b -P art/source/props/build_guns.py -- <out_dir> [name ...] [--preview <png_dir>]

Each gun is modelled at life size out of the kit (kit.py: its solids, its painted finish),
with its grip near the origin and its barrel along -Y in Blender (which is -Z, forward,
in the game). Empties say where it is held and where it fires from; the game reads them
by name (scenes/horde/horde_arms.gd):

    Grip  the trigger hand
    Fore  the other hand, under the fore-end (long guns only)
    Tip   the muzzle
    Hose  where the gas comes in (the flamer)

Blender axes: Z up, the gun points along -Y, its left side is +X.
"""

import math
import os
import random
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit  # noqa: E402
from kit import Thing  # noqa: E402

ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
PREVIEW = None
if "--preview" in ARGV:
    i = ARGV.index("--preview")
    PREVIEW = ARGV[i + 1]
    del ARGV[i:i + 2]
OUT = ARGV[0] if ARGV else os.path.join(os.path.dirname(__file__), "..", "..", "props", "guns")
ONLY = ARGV[1:]


# The gun points along -Y. Side views are (y, z): y negative is toward the muzzle.

def _guard(g, y0, y1, top, drop, stuff="blued"):
    """A trigger guard: a strip bowed under the triggers from y0 (front) to y1 (back)."""
    m = (y0 + y1) * 0.5
    g.pipe([(0, y0 - 0.008, top + 0.002), (0, y0 + 0.004, top - drop * 0.55), (0, m - 0.004, top - drop), (0, y1 - 0.008, top - drop * 0.72),
            (0, y1 + 0.004, top - drop * 0.2), (0, y1 + 0.022, top + 0.001)], 0.002, stuff, sides=8, flat=(0.0095, 0.0032, (1, 0, 0)))


def _trigger(g, y, top, long=0.026, stuff="steel"):
    g.pipe([(0, y, top + 0.004), (0, y - 0.0015, top - long * 0.5), (0, y - 0.006, top - long)], 0.0028, stuff, sides=8, flat=(0.006, 0.0036, (1, 0, 0)))


def build_revolver():
    """A Webley Mk VI: a heavy break-top service revolver, six-inch barrel."""
    g = Thing("revolver")
    # The frame: the strap over the cylinder, the recoil plate, the lug the barrel hinges on.
    g.slab([(0.014, 0.008), (0.010, 0.046), (-0.002, 0.058), (-0.016, 0.058), (-0.016, 0.002), (-0.058, -0.004), (-0.070, 0.004), (-0.080, -0.002),
            (-0.074, -0.016), (-0.040, -0.020), (-0.018, -0.026), (-0.010, -0.044), (0.020, -0.034), (0.026, -0.012)], 0.024, "blued", bevel=0.0032)
    # The butt, square-heeled, its wooden plates screwed on.
    g.handle([(0.012, -0.016, 0.0185, 0.0125), (0.015, -0.040, 0.0170, 0.0130), (0.021, -0.066, 0.0180, 0.0140), (0.028, -0.092, 0.0205, 0.0148), (0.030, -0.099, 0.0205, 0.0142)], "blued", power=3.0)
    for sx in (-1, 1):
        g.slab([(0.000, -0.026), (0.003, -0.050), (0.009, -0.074), (0.014, -0.092), (0.040, -0.086), (0.034, -0.062), (0.028, -0.038), (0.022, -0.024)], 0.0065, "walnut_dark", bevel=0.0024, x=sx * 0.0142)
        g.screw((sx * 0.0176, 0.020, -0.060), (sx, 0, 0), 0.0036, "brass")
        g.screw((sx * 0.0122, -0.004, -0.004), (sx, 0, 0), 0.0032)
    g.hoop((0, 0.032, -0.108), 0.0085, 0.0018, "steel", axis=(1, 0, 0))
    # The cylinder, fluted, with its chambers' mouths.
    def flute(a, i):
        return 1.0 - (0.17 * max(0.0, math.cos(a * 6.0)) ** 3 if i in (2, 3, 4) else 0.0)
    g.lathe([(0.0215, 0.0), (0.0240, 0.0022), (0.0240, 0.014), (0.0240, 0.018), (0.0240, 0.041), (0.0240, 0.0425), (0.0222, 0.0445)], "steel", (0, -0.0185, 0.030), (0, -1, 0), sides=72, worn=(0, 5), wave=flute)
    for k in range(6):
        a = (k + 0.5) * math.pi / 3
        g.tube((0.0148 * math.cos(a), -0.0628, 0.030 + 0.0148 * math.sin(a)), (0.0148 * math.cos(a), -0.0634, 0.030 + 0.0148 * math.sin(a)), 0.0056, "black", sides=12, bevel=0.0)
    # Barrel: eight-sided, a rib over it, the blade of the foresight.
    g.tube((0, -0.066, 0.034), (0, -0.216, 0.034), 0.0122, "blued", r2=0.0104, sides=8, bevel=0.0012)
    g.box((0.021, 0.024, 0.030), (0, -0.074, 0.024), "blued", bevel=0.004)
    g.box((0.0075, 0.146, 0.0075), (0, -0.141, 0.0465), "blued", bevel=0.0012)
    g.box((0.0105, 0.060, 0.0080), (0, -0.036, 0.0580), "blued", bevel=0.0018)
    g.slab([(-0.190, 0.049), (-0.204, 0.0610), (-0.211, 0.0600), (-0.213, 0.049)], 0.0028, "worn", bevel=0.0006)
    g.tube((0, -0.2158, 0.034), (0, -0.2166, 0.034), 0.0058, "black", sides=12, bevel=0.0)
    for sx in (-1, 1):
        g.screw((sx * 0.0125, -0.072, 0.010), (sx, 0, 0), 0.0050)
        # The stirrup that holds it shut.
        g.pipe([(sx * 0.0135, 0.004, 0.030), (sx * 0.0135, -0.004, 0.050), (sx * 0.0090, -0.006, 0.0625)], 0.0021, "steel", sides=6)
    # Hammer, spur back; trigger; guard.
    g.slab([(0.004, 0.034), (0.010, 0.058), (0.024, 0.072), (0.036, 0.071), (0.034, 0.065), (0.022, 0.056), (0.018, 0.030)], 0.0078, "steel", bevel=0.0014)
    _trigger(g, -0.026, -0.018, 0.024)
    _guard(g, -0.052, -0.010, -0.018, 0.034)
    g.mark("Grip", (0, 0.012, -0.058))
    g.mark("Tip", (0, -0.218, 0.034))
    return g


def _stock(g, length=0.36, drop=0.045, stuff="walnut"):
    """A shoulder stock running back (+Y) from the wrist, a hand's grip at the origin, to a
    butt plate."""
    L = length
    g.loft([(-0.030, 0.000, 0.0215, 0.0180), (0.000, -0.002, 0.0205, 0.0165), (0.040, -0.007, 0.0205, 0.0160), (0.085, -0.018, 0.0250, 0.0165),
            (0.140, -0.034, 0.0360, 0.0190), (L * 0.62, -0.024 - drop * 0.72, 0.0500, 0.0215), (L * 0.85, -0.030 - drop * 0.95, 0.0590, 0.0230), (L, -0.034 - drop * 1.06, 0.0635, 0.0232)], stuff, sides=26, power=2.35)
    g.loft([(L - 0.0008, -0.034 - drop * 1.06, 0.0645, 0.0242), (L + 0.011, -0.034 - drop * 1.08, 0.0635, 0.0235), (L + 0.0135, -0.034 - drop * 1.08, 0.0590, 0.0195)], "rubber", sides=26, power=2.35, steps=2)


def build_shotgun():
    """A side-by-side twelve-bore with outside hammers: a keeper's gun."""
    g = Thing("shotgun")
    _stock(g, 0.36, 0.045)
    # The action, its side plates let in, the hammers, the top lever.
    g.box((0.050, 0.104, 0.052), (0, -0.080, 0.003), "worn", bevel=0.0085, segs=3)
    g.loft([(-0.030, 0.004, 0.0240, 0.0230), (-0.014, 0.000, 0.0225, 0.0195), (-0.002, -0.001, 0.0215, 0.0180)], "worn", steps=3, power=3.2)
    for sx in (-1, 1):
        g.slab([(-0.118, 0.004), (-0.112, 0.016), (-0.060, 0.020), (-0.022, 0.014), (0.006, 0.006), (0.004, -0.006), (-0.026, -0.014), (-0.070, -0.018), (-0.112, -0.012)], 0.0036, "steel", bevel=0.0012, x=sx * 0.0252)
        for y, z in ((-0.100, 0.004), (-0.064, -0.006), (-0.022, 0.001)):
            g.screw((sx * 0.0270, y, z), (sx, 0, 0), 0.0030)
        # A hammer: hub, curved neck, spur.
        g.tube((sx * 0.0255, -0.044, 0.012), (sx * 0.0325, -0.044, 0.012), 0.0085, "steel", sides=16)
        g.slab([(-0.053, 0.010), (-0.051, 0.025), (-0.058, 0.034), (-0.069, 0.036), (-0.070, 0.045), (-0.058, 0.0475), (-0.046, 0.043), (-0.034, 0.045),
                (-0.021, 0.0525), (-0.016, 0.0500), (-0.027, 0.0390), (-0.037, 0.032), (-0.035, 0.010)], 0.0082, "steel", bevel=0.0018, x=sx * 0.0262)
    g.pipe([(0, -0.052, 0.0300), (0.003, -0.036, 0.0315), (0.010, -0.014, 0.0290), (0.013, 0.002, 0.0265)], 0.004, "steel", sides=8, flat=(0.0085, 0.0045, (1, 0, 0)))
    # Two barrels, swelled at the breech, a sunk rib between them, the bead.
    for sx in (-1, 1):
        g.lathe([(0.0128, 0.0), (0.0150, 0.0018), (0.0148, 0.040), (0.0128, 0.150), (0.0118, 0.420), (0.0112, 0.728), (0.0105, 0.730)], "blued", (sx * 0.0128, -0.130, 0.018), (0, -1, 0), sides=22, worn=(0, 5))
        g.tube((sx * 0.0128, -0.8598, 0.018), (sx * 0.0128, -0.8606, 0.018), 0.0090, "black", sides=16, bevel=0.0)
    g.box((0.0080, 0.726, 0.0050), (0, -0.495, 0.0275), "blued", bevel=0.0010)
    g.box((0.0080, 0.726, 0.0050), (0, -0.495, 0.0075), "blued", bevel=0.0010)
    g.lathe([(0.0018, 0.0), (0.0030, 0.0022), (0.0020, 0.0052), (0.0004, 0.0062)], "brass", (0, -0.852, 0.0295), (0, 0, 1), sides=12)
    # The fore-end, its iron and its escutcheon.
    g.loft([(-0.136, -0.008, 0.0225, 0.0235), (-0.170, -0.010, 0.0235, 0.0240), (-0.260, -0.0085, 0.0210, 0.0235), (-0.340, -0.0050, 0.0180, 0.0220), (-0.392, -0.0010, 0.0140, 0.0180), (-0.408, 0.0015, 0.0100, 0.0130)], "walnut", sides=24, power=2.2)
    g.loft([(-0.128, -0.006, 0.0225, 0.0235), (-0.139, -0.007, 0.0228, 0.0240)], "steel", power=2.4, steps=1)
    g.loft([(-0.402, 0.000, 0.0118, 0.0150), (-0.420, 0.0035, 0.0070, 0.0085)], "steel", power=2.2, steps=2)
    g.box((0.011, 0.046, 0.003), (0, -0.268, -0.0290), "steel", bevel=0.0010)
    g.screw((0, -0.252, -0.0306), (0, 0, -1), 0.0026)
    # Triggers and guard; a sling eye under the butt.
    _trigger(g, -0.062, -0.022, 0.026)
    _trigger(g, -0.036, -0.022, 0.026)
    _guard(g, -0.092, -0.014, -0.022, 0.038)
    g.hoop((0, 0.262, -0.122), 0.0085, 0.0016, "steel", axis=(1, 0, 0))
    g.mark("Grip", (0, 0.03, -0.012))
    g.mark("Fore", (0, -0.29, -0.03))
    g.mark("Tip", (0, -0.865, 0.018))
    return g


def build_sten():
    """A Sten Mk II: a tube, a side magazine, a skeleton butt. War surplus."""
    g = Thing("sten")
    T = 0.020
    # Receiver tube and its end cap; the perforated barrel jacket.
    g.tube((0, 0.198, T), (0, -0.196, T), 0.0200, "blued", sides=24, bevel=0.0012)
    g.lathe([(0.0150, 0.0), (0.0190, 0.003), (0.0190, 0.010), (0.0120, 0.013)], "steel", (0, 0.192, T), (0, 1, 0), sides=24, worn=(0, 2))
    g.tube((0, -0.200, T), (0, -0.334, T), 0.0185, "soot", sides=24, bevel=0.0022)
    for i in range(5):
        for k in range(6):
            a = k * math.pi / 3 + (0.5 if i % 2 else 0.0)
            y = -0.226 - i * 0.0215
            c, s = math.cos(a), math.sin(a)
            g.tube((0.0168 * c, y, T + 0.0168 * s), (0.01885 * c, y, T + 0.01885 * s), 0.0048, "black", sides=10, bevel=0.0)
    g.tube((0, -0.334, T), (0, -0.402, T), 0.0088, "blued", sides=16)
    g.tube((0, -0.4021, T), (0, -0.4028, T), 0.0050, "black", sides=12, bevel=0.0)
    # The barrel nut, knurled; the cocking slot and its handle, on the right.
    g.lathe([(0.0205, 0.0), (0.0230, 0.002), (0.0230, 0.022), (0.0205, 0.024)], "steel", (0, -0.184, T), (0, -1, 0), sides=48, worn=(0, 1, 2), wave=lambda a, i: 1.0 + (0.022 if i in (1, 2) and math.sin(a * 24) > 0 else 0.0))
    g.box((0.0022, 0.190, 0.0100), (-0.0192, 0.020, T + 0.006), "black", bevel=0.0)
    g.tube((-0.017, -0.034, T + 0.006), (-0.050, -0.034, T + 0.009), 0.0058, "worn", sides=14)
    # Magazine housing and the magazine, out to the left, ribbed.
    g.tube((0, -0.128, T), (0, -0.174, T), 0.0228, "blued", sides=24)
    g.box((0.052, 0.046, 0.032), (0.036, -0.151, T), "blued", bevel=0.0036)
    g.box((0.205, 0.033, 0.0215), (0.156, -0.151, T), "soot", bevel=0.0030)
    for sz in (-1, 1):
        for y in (-0.143, -0.159):
            g.box((0.180, 0.0030, 0.0022), (0.156, y, T + sz * 0.0112), "soot", bevel=0.0010)
    g.box((0.0060, 0.037, 0.0255), (0.2585, -0.151, T), "steel", bevel=0.0016)
    g.box((0.010, 0.022, 0.006), (0.052, -0.151, T + 0.018), "steel", rot=(0, 0.25, 0), bevel=0.0014)
    # Trigger housing, trigger, guard; the tee butt; a wooden grip.
    g.box((0.0225, 0.122, 0.030), (0, 0.030, -0.011), "blued", bevel=0.0040)
    for y in (-0.018, 0.078):
        g.screw((-0.0113, y, -0.010), (-1, 0, 0), 0.0034)
        g.screw((0.0113, y, -0.010), (1, 0, 0), 0.0034)
    _trigger(g, 0.008, -0.024, 0.026)
    _guard(g, -0.024, 0.040, -0.025, 0.036)
    g.pipe([(0, 0.196, T), (0, 0.250, T - 0.002), (0, 0.340, T - 0.012), (0, 0.428, T - 0.020)], 0.0082, "blued", sides=14)
    g.box((0.0130, 0.0120, 0.150), (0, 0.432, -0.026), "blued", bevel=0.0030)
    g.box((0.0290, 0.0190, 0.040), (0, 0.431, T + 0.006), "blued", bevel=0.0036)
    g.handle([(0.066, -0.022, 0.0180, 0.0115), (0.072, -0.044, 0.0170, 0.0130), (0.080, -0.072, 0.0175, 0.0140), (0.086, -0.096, 0.0190, 0.0142), (0.087, -0.102, 0.0175, 0.0125)], "walnut_dark")
    # Sights, a sling loop.
    g.slab([(0.158, 0.038), (0.160, 0.056), (0.176, 0.056), (0.182, 0.038)], 0.0110, "blued", bevel=0.0012)
    g.slab([(-0.187, 0.040), (-0.193, 0.057), (-0.197, 0.057), (-0.201, 0.040)], 0.0030, "worn", bevel=0.0006)
    g.hoop((0.024, 0.150, T), 0.0090, 0.0017, "steel", axis=(0, 0, 1))
    g.mark("Grip", (0, 0.074, -0.056))
    # Round the barrel nut, in front of the magazine.
    g.mark("Fore", (0, -0.211, 0.0005))
    g.mark("Tip", (0, -0.405, T))
    return g


def build_harpoon():
    """A shoulder harpoon gun: a short, fat barrel on a stock, the iron standing out of
    the muzzle with its barbs folded, a line coiled in a can under it."""
    g = Thing("harpoon")
    _stock(g, 0.33, 0.040, "ash_dark")
    B = 0.020
    g.box((0.056, 0.132, 0.062), (0, -0.092, 0.006), "iron", bevel=0.0090, segs=3)
    g.loft([(-0.032, 0.002, 0.0270, 0.0250), (-0.014, 0.000, 0.0235, 0.0200), (-0.002, -0.001, 0.0215, 0.0180)], "iron", steps=3, power=3.0)
    for sx in (-1, 1):
        for y, z in ((-0.138, 0.020), (-0.138, -0.012), (-0.052, 0.004)):
            g.screw((sx * 0.0281, y, z), (sx, 0, 0), 0.0042, "worn")
    g.pipe([(0, -0.064, 0.036), (0, -0.050, 0.052), (0, -0.030, 0.062), (0, -0.016, 0.066)], 0.0065, "worn", sides=10, r2=0.0045)
    # The barrel, banded with brass, a heavy mouth.
    g.lathe([(0.0300, 0.0), (0.0325, 0.003), (0.0315, 0.100), (0.0285, 0.380), (0.0285, 0.392), (0.0325, 0.398), (0.0325, 0.412), (0.0290, 0.416)], "blued", (0, -0.156, B), (0, -1, 0), sides=26, worn=(0, 4, 5, 6))
    for y, r in ((-0.200, 0.0328), (-0.372, 0.0308), (-0.520, 0.0296)):
        g.lathe([(r - 0.002, 0.0), (r + 0.0016, 0.002), (r + 0.0016, 0.015), (r - 0.002, 0.017)], "brass", (0, y, B), (0, -1, 0), sides=26, worn=(0, 2))
    g.tube((0, -0.5722, B), (0, -0.5730, B), 0.0190, "black", sides=18, bevel=0.0)
    # The iron: shank, a ring for the line, the leaf of the head and two barbs.
    g.tube((0, -0.480, B), (0, -0.872, B), 0.0088, "worn", sides=14)
    g.hoop((0, -0.640, B), 0.0125, 0.0026, "iron", axis=(0, 1, 0))
    g.lathe([(0.0088, 0.0), (0.0165, 0.016), (0.0130, 0.052), (0.0060, 0.092), (0.0006, 0.108)], "worn", (0, -0.856, B), (0, -1, 0), sides=4, worn=(0, 1, 2, 3))
    g.slab([(-0.888, 0.022), (-0.812, 0.066), (-0.806, 0.062), (-0.850, 0.024)], 0.0060, "worn", bevel=0.0014)
    g.slab([(-0.888, 0.018), (-0.850, 0.016), (-0.806, -0.022), (-0.812, -0.026)], 0.0060, "worn", bevel=0.0014)
    # The line can, its lid, the coil showing, and the line running to the iron.
    g.lathe([(0.0420, 0.0), (0.0450, 0.003), (0.0450, 0.078), (0.0435, 0.082)], "red", (0, -0.300, -0.114), (0, 0, 1), sides=26, worn=(0, 2))
    for z in (-0.094, -0.052):
        g.hoop((0, -0.300, z), 0.0453, 0.0014, "red", axis=(0, 0, 1), segs=26, sides=6)
    g.lathe([(0.0475, 0.0), (0.0480, 0.006), (0.0400, 0.009)], "iron", (0, -0.300, -0.033), (0, 0, 1), sides=26, worn=(0, 1))
    g.box((0.018, 0.030, 0.016), (0, -0.300, -0.020), "iron", bevel=0.003)
    g.pipe([(0, -0.338, -0.040), (0.006, -0.380, -0.062), (0.004, -0.470, -0.066), (-0.002, -0.570, -0.036), (0, -0.640, 0.007)], 0.0034, "rope", sides=7)
    # Fore grip, trigger, guard.
    g.loft([(-0.360, -0.024, 0.0200, 0.0230), (-0.400, -0.0275, 0.0225, 0.0255), (-0.460, -0.0260, 0.0210, 0.0250), (-0.500, -0.0200, 0.0150, 0.0200), (-0.510, -0.0170, 0.0100, 0.0140)], "ash_dark", sides=22, power=2.3)
    _trigger(g, -0.050, -0.022, 0.030)
    _guard(g, -0.086, -0.012, -0.024, 0.042)
    g.mark("Grip", (0, 0.03, -0.012))
    g.mark("Fore", (0, -0.43, -0.04))
    g.mark("Tip", (0, -0.96, B))
    return g


def build_flamer():
    """The weed burner turned on the sea's own: a lance with a burner bell, a brass
    valve and trigger at the hand, a second grip forward. Its hose is the game's."""
    g = Thing("flamer")
    g.tube((0, 0.115, 0.0), (0, -0.622, 0.0), 0.0135, "steel", sides=18)
    for y in (-0.200, -0.560):
        g.lathe([(0.0135, 0.0), (0.0175, 0.002), (0.0175, 0.012), (0.0135, 0.014)], "brass", (0, y, 0), (0, -1, 0), sides=6, worn=(0, 1, 2))
    g.lathe([(0.0150, 0.0), (0.0205, 0.004), (0.0205, 0.038), (0.0165, 0.042)], "brass", (0, -0.616, 0), (0, -1, 0), sides=20, worn=(0, 2))
    # The burner bell, sooted, with its air holes, rolled at the lip.
    g.lathe([(0.0200, 0.0), (0.0235, 0.006), (0.0250, 0.050), (0.0330, 0.092), (0.0470, 0.136), (0.0500, 0.143), (0.0480, 0.147), (0.0440, 0.140), (0.0300, 0.094), (0.0215, 0.050), (0.0190, 0.030)], "soot", (0, -0.655, 0), (0, -1, 0), sides=28, worn=(4, 5, 6))
    g.tube((0, -0.688, 0), (0, -0.690, 0), 0.0195, "black", sides=18, bevel=0.0)
    for k in range(6):
        a = k * math.pi / 3 + 0.3
        c, s = math.cos(a), math.sin(a)
        g.tube((0.0225 * c, -0.690, 0.0225 * s), (0.0252 * c, -0.690, 0.0252 * s), 0.0052, "black", sides=10, bevel=0.0)
    # Pilot tube alongside, clipped on.
    g.pipe([(0, -0.030, 0.026), (0, -0.090, 0.0235), (0, -0.300, 0.0235), (0, -0.600, 0.0245), (0, -0.700, 0.0350), (0, -0.780, 0.0540)], 0.0045, "brass", sides=10)
    for y in (-0.150, -0.470):
        g.box((0.0120, 0.0100, 0.0360), (0, y, 0.0110), "tin", bevel=0.0020)
    # The valve block, its wheel, the trigger lever, a gauge.
    g.box((0.043, 0.070, 0.048), (0, 0.0, 0.0), "brass", bevel=0.0060, segs=3)
    g.tube((0, 0.0, 0.022), (0, 0.0, 0.052), 0.0060, "steel", sides=12)
    g.hoop((0, 0.0, 0.053), 0.0215, 0.0040, "red", axis=(0, 0, 1), segs=24)
    for k in range(4):
        a = k * math.pi / 2 + 0.4
        g.tube((0, 0, 0.053), (0.020 * math.cos(a), 0.020 * math.sin(a), 0.053), 0.0026, "red", sides=8, bevel=0.0)
    g.lathe([(0.0130, 0.0), (0.0155, 0.002), (0.0155, 0.010), (0.0135, 0.012)], "brass", (0.0210, -0.004, 0.004), (1, 0, 0), sides=22, worn=(0, 2))
    g.tube((0.0326, -0.004, 0.004), (0.0334, -0.004, 0.004), 0.0125, "white", sides=22, bevel=0.0)
    g.pipe([(0.0338, -0.004, 0.004), (0.0338, 0.002, 0.012)], 0.0008, "black", sides=4, steps=1)
    g.pipe([(0, -0.024, -0.020), (0, -0.060, -0.032), (0, -0.115, -0.050), (0, -0.132, -0.050)], 0.004, "steel", sides=8, flat=(0.0130, 0.0055, (1, 0, 0)))
    # Hand grips: a pistol grip behind, a bound sleeve in front.
    g.handle([(0.022, -0.018, 0.0190, 0.0125), (0.030, -0.044, 0.0175, 0.0140), (0.040, -0.074, 0.0180, 0.0148), (0.048, -0.098, 0.0190, 0.0145), (0.050, -0.105, 0.0170, 0.0125)], "walnut_dark")
    g.wrap((0, -0.296, 0), (0, -0.424, 0), 0.0160, 0.0042, "leather")
    # Where the hose screws on.
    g.lathe([(0.0140, 0.0), (0.0190, 0.003), (0.0190, 0.020), (0.0150, 0.024)], "brass", (0, 0.108, 0), (0, 1, 0), sides=6, worn=(0, 1, 2))
    g.mark("Grip", (0, 0.034, -0.062))
    g.mark("Fore", (0, -0.36, 0.0))
    g.mark("Tip", (0, -0.8, 0.0))
    g.mark("Hose", (0, 0.130, 0.0))
    return g


BUILDERS = {"revolver": build_revolver, "shotgun": build_shotgun, "sten": build_sten, "harpoon": build_harpoon, "flamer": build_flamer}


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    random.seed(5)
    built = []
    for name in BUILDERS:
        if ONLY and name not in ONLY:
            continue
        ob, empties = BUILDERS[name]().finish()
        kit.export(OUT, name, ob, empties)
        built.append(ob)
    if PREVIEW:
        os.makedirs(PREVIEW, exist_ok=True)
        for k, ob in enumerate(built):
            ob.location = (0, 0.3, (len(built) * 0.5 - 0.5 - k) * 0.33)
        kit.picture(os.path.join(PREVIEW, "guns_left.png"), built, across=1.9, middle=(0, 0.05, 0), eye=(3.0, -0.9, 1.0))
        kit.picture(os.path.join(PREVIEW, "guns_right.png"), built, across=1.9, middle=(0, 0.05, 0), eye=(-3.0, -0.9, 1.0))


main()
