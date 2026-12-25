"""Builds what the keepers carry besides guns, in Blender: one GLB each in art/props/tools/.

    blender -b -P art/source/props/build_tools.py -- <out_dir> [name ...] [--preview <png_dir>]

    boathook    an ash pole, tarred cord where the hands go, a spike and a hook of iron
    lantern     a paraffin hurricane lamp; its origin is the top of its bail, in the fist
    gasbottle   the flamer's bottle on a pack frame; its origin is the middle of the back
                (its straps are fitted to each keeper: build_straps.py)
    petrolbomb  a bottle of the stuff with a rag in its neck
    hammer      a claw hammer
    can         a two-gallon paraffin can with a spout, held by its handle
    arrow       a driftwood arrow fletched with gull's feathers; its origin is the nock
    quiver      a leather quiver; its origin is the middle of the back (its strap as well)

They are made of the same kit as the guns (kit.py). Blender axes: Z up, forward is -Y,
the left side is +X; the hand is at the origin.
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
OUT = ARGV[0] if ARGV else os.path.join(os.path.dirname(__file__), "..", "..", "props", "tools")
ONLY = ARGV[1:]


def build_boathook():
    g = Thing("boathook")
    # The pole: hand-shaved, so not quite true, from the butt behind the hand to the socket.
    rnd = random.Random(3)
    pole = []
    for i in range(15):
        t = i / 14.0
        y = 0.62 - 1.86 * t
        r = 0.0190 - 0.0022 * abs(t * 2.0 - 0.8) + rnd.uniform(-0.0005, 0.0005)
        pole.append((y, 0.0015 * math.sin(t * 5.0), r, r * rnd.uniform(0.97, 1.03), 0.0018 * math.sin(t * 3.7 + 1.0)))
    g.loft(pole, "ash", sides=16, power=2.0, steps=2)
    g.lathe([(0.0195, 0.0), (0.0215, 0.003), (0.0212, 0.030), (0.0225, 0.036), (0.0190, 0.052), (0.0080, 0.060)], "iron", (0, 0.590, 0), (0, 1, 0), sides=20, worn=(0, 2, 3, 4))
    # Tarred cord where the two hands go, and paint near the head to find it by in the dark.
    g.wrap((0, 0.115, 0), (0.001, -0.105, 0), 0.0185, 0.0026, "tarred")
    g.wrap((0.001, -0.500, 0), (0.001, -0.660, 0), 0.0182, 0.0026, "tarred")
    for y0, y1, stuff in ((-0.930, -0.985, "red"), (-0.985, -1.075, "white"), (-1.075, -1.130, "red")):
        g.lathe([(0.0181, 0.0), (0.0184, 0.001), (0.0182, (y0 - y1) * 0.5), (0.0184, (y0 - y1) - 0.001), (0.0181, y0 - y1)], stuff, (0.0005, y0, 0), (0, -1, 0), sides=20, worn=(0, 1, 2, 3))
    # The head: socket and rivets, a collar, the spike, and the hook turned back under it.
    g.lathe([(0.0195, 0.0), (0.0222, 0.002), (0.0222, 0.012), (0.0205, 0.016), (0.0165, 0.120), (0.0150, 0.150), (0.0180, 0.154), (0.0180, 0.164), (0.0135, 0.170)], "iron", (0, -1.190, 0), (0, -1, 0), sides=20, worn=(0, 1, 5, 6, 7))
    for y in (-1.222, -1.262):
        for sx in (-1, 1):
            g.lathe([(0.0052, 0.0), (0.0046, 0.0022), (0.0020, 0.0036)], "worn", (sx * 0.0186, y, 0), (sx, 0, 0), sides=10)
    g.lathe([(0.0140, 0.0), (0.0136, 0.050), (0.0118, 0.120), (0.0080, 0.180), (0.0014, 0.226)], "worn", (0, -1.352, 0), (0, -1, 0), sides=8, worn=(2, 3))
    hook = [(0, -1.330, -0.004), (0, -1.372, -0.012), (0, -1.412, -0.034), (0, -1.432, -0.070), (0, -1.422, -0.108), (0, -1.386, -0.132), (0, -1.342, -0.130), (0, -1.306, -0.108)]
    g.pipe(hook, 0.0112, "iron", sides=10, steps=5, r2=0.0034)
    g.mark("Grip", (0, 0, 0))
    g.mark("Fore", (0, -0.58, 0))
    g.mark("Tip", (0, -1.57, 0))
    return g


def build_lantern():
    g = Thing("lantern")
    # The bail the hand holds, hooked into the side tubes.
    g.pipe([(-0.0680, 0, -0.158), (-0.0705, 0, -0.110), (-0.0600, 0, -0.048), (-0.0330, 0, -0.010), (0, 0, 0.0), (0.0330, 0, -0.010), (0.0600, 0, -0.048), (0.0705, 0, -0.110), (0.0680, 0, -0.158)], 0.0023, "steel", sides=8)
    g.tube((-0.024, 0, -0.0045), (0.024, 0, -0.0045), 0.0058, "ash_dark", sides=12)
    # The fount, its filler and the burner with its winder.
    g.lathe([(0.0540, 0.0), (0.0625, 0.003), (0.0640, 0.010), (0.0640, 0.032), (0.0560, 0.044), (0.0320, 0.050), (0.0280, 0.052)], "green", (0, 0, -0.352), (0, 0, 1), sides=30, worn=(0, 1, 3))
    g.hoop((0, 0, -0.341), 0.0642, 0.0016, "green", axis=(0, 0, 1), segs=30, sides=6)
    g.lathe([(0.0090, 0.0), (0.0105, 0.002), (0.0105, 0.010), (0.0080, 0.013)], "brass", (0.026, -0.036, -0.309), (0.1, -0.25, 1), sides=16, worn=(0, 1, 2))
    g.lathe([(0.0270, 0.0), (0.0285, 0.003), (0.0285, 0.010), (0.0230, 0.016), (0.0130, 0.024), (0.0085, 0.030)], "brass", (0, 0, -0.301), (0, 0, 1), sides=24, worn=(0, 1, 2))
    g.tube((0, -0.020, -0.292), (0, -0.062, -0.292), 0.0017, "steel", sides=8)
    g.lathe([(0.0070, 0.0), (0.0082, 0.001), (0.0082, 0.004), (0.0070, 0.005)], "brass", (0, -0.062, -0.292), (0, -1, 0), sides=16, worn=(0, 1, 2))
    # The two side tubes that carry the draught round, and the wire about the globe.
    for sx in (-1, 1):
        g.pipe([(sx * 0.050, 0, -0.318), (sx * 0.0680, 0, -0.300), (sx * 0.0700, 0, -0.240), (sx * 0.0690, 0, -0.172), (sx * 0.0560, 0, -0.128), (sx * 0.0300, 0, -0.114)], 0.0062, "tin", sides=12, steps=5)
        g.box((0.0100, 0.0120, 0.0090), (sx * 0.0690, 0, -0.160), "tin", bevel=0.0020)
    for z in (-0.254, -0.202):
        g.hoop((0, 0, z), 0.0520, 0.0014, "steel", axis=(0, 0, 1), segs=32, sides=6)
    for a in (math.pi / 2, -math.pi / 2):
        c, s = math.cos(a), math.sin(a)
        g.pipe([(0.036 * c, 0.036 * s, -0.292), (0.050 * c, 0.050 * s, -0.262), (0.0535 * c, 0.0535 * s, -0.230), (0.050 * c, 0.050 * s, -0.196), (0.036 * c, 0.036 * s, -0.162)], 0.0014, "steel", sides=6)
    g.lathe([(0.0290, 0.0), (0.0400, 0.018), (0.0465, 0.044), (0.0465, 0.062), (0.0400, 0.090), (0.0300, 0.114), (0.0270, 0.126)], "glass", (0, 0, -0.288), (0, 0, 1), sides=28, caps=False)
    # The hood: a skirt over the globe, vented, and the cap with its ring.
    g.lathe([(0.0290, 0.0), (0.0460, 0.003), (0.0475, 0.007), (0.0340, 0.018), (0.0300, 0.024), (0.0300, 0.038), (0.0440, 0.043), (0.0440, 0.048), (0.0280, 0.062), (0.0100, 0.070), (0.0060, 0.072)], "green", (0, 0, -0.166), (0, 0, 1), sides=30, worn=(0, 1, 5, 6, 7))
    for k in range(10):
        a = k * math.tau / 10
        g.tube((0.0285 * math.cos(a), 0.0285 * math.sin(a), -0.135), (0.0305 * math.cos(a), 0.0305 * math.sin(a), -0.135), 0.0036, "black", sides=8, bevel=0.0)
    g.hoop((0, 0, -0.088), 0.0085, 0.0018, "steel", axis=(0, 1, 0), segs=16)
    # The flame on its wick (the game shows it when the lantern's lit).
    g.lathe([(0.0010, 0.0), (0.0068, 0.007), (0.0085, 0.017), (0.0062, 0.033), (0.0026, 0.048), (0.0004, 0.058)], "flame", (0, 0, -0.272), (0, 0, 1), sides=14)
    return g


def build_gasbottle():
    g = Thing("gasbottle")
    C = 0.128
    # The pack frame against the back: two uprights, three slats, a pad.
    for sx in (-1, 1):
        g.box((0.026, 0.016, 0.470), (sx * 0.082, 0.020, -0.030), "ash", bevel=0.0040)
    for z in (0.150, -0.030, -0.220):
        g.box((0.205, 0.014, 0.034), (0, 0.032, z), "ash", bevel=0.0036)
    g.box((0.185, 0.022, 0.070), (0, 0.010, 0.120), "webbing", bevel=0.0090, segs=3)
    g.box((0.185, 0.022, 0.070), (0, 0.010, -0.200), "webbing", bevel=0.0090, segs=3)
    # The bottle: a foot ring, a seam, a shoulder, chipped red paint.
    g.lathe([(0.0660, 0.0), (0.0700, 0.002), (0.0700, 0.024), (0.0680, 0.026)], "red_dark", (0, C, -0.285), (0, 0, 1), sides=30, worn=(0, 1))
    g.lathe([(0.0400, 0.0), (0.0700, 0.012), (0.0870, 0.040), (0.0880, 0.060), (0.0880, 0.195), (0.0893, 0.198), (0.0893, 0.206), (0.0880, 0.209), (0.0880, 0.350), (0.0850, 0.378), (0.0700, 0.408), (0.0420, 0.428), (0.0260, 0.434)], "red", (0, C, -0.272), (0, 0, 1), sides=32, worn=(4, 5, 6))
    # Its valve: collar, body, handwheel, the regulator with its gauge.
    g.lathe([(0.0230, 0.0), (0.0240, 0.003), (0.0240, 0.014), (0.0150, 0.018), (0.0150, 0.050), (0.0110, 0.054)], "brass", (0, C, 0.160), (0, 0, 1), sides=6, worn=(0, 1, 2))
    g.tube((0, C, 0.206), (0, C, 0.240), 0.0052, "steel", sides=10)
    g.hoop((0, C, 0.238), 0.0260, 0.0046, "iron", axis=(0, 0, 1), segs=24)
    for k in range(3):
        a = k * math.tau / 3
        g.tube((0, C, 0.238), (0.025 * math.cos(a), C + 0.025 * math.sin(a), 0.238), 0.0030, "iron", sides=8, bevel=0.0)
    g.tube((0, C, 0.194), (-0.034, C, 0.194), 0.0088, "brass", sides=12)
    g.lathe([(0.0210, 0.0), (0.0260, 0.003), (0.0260, 0.016), (0.0200, 0.022), (0.0120, 0.026)], "tin", (-0.032, C, 0.194), (-1, 0, 0), sides=24, worn=(0, 1, 2))
    g.lathe([(0.0130, 0.0), (0.0145, 0.002), (0.0145, 0.010), (0.0125, 0.011)], "brass", (-0.044, C + 0.024, 0.194), (0, 1, 0), sides=18, worn=(0, 2))
    g.tube((-0.044, C + 0.0352, 0.194), (-0.044, C + 0.0358, 0.194), 0.0115, "white", sides=18, bevel=0.0)
    g.lathe([(0.0075, 0.0), (0.0100, 0.002), (0.0100, 0.020), (0.0080, 0.022)], "brass", (-0.046, C, 0.172), (-0.3, 0, -1), sides=6, worn=(0, 1, 2))
    # Two straps round the bottle and the frame, buckled.
    for z in (0.080, -0.150):
        ring = []
        for k in range(18):
            a = math.pi * (k / 17.0)
            ring.append((0.0905 * math.cos(a), C + 0.0905 * math.sin(a), z))
        ring += [(-0.0940, 0.060, z), (-0.0700, 0.024, z), (0.0700, 0.024, z), (0.0940, 0.060, z)]
        g.pipe(ring, 0, "webbing", sides=8, steps=1, flat=(0.026, 0.0040, (0, 0, 1)), closed=True)
        g.box((0.034, 0.006, 0.034), (0.030, C + 0.0880, z), "brass", rot=(0, 0, -0.33), bevel=0.0020)
    g.mark("Hose", (-0.052, C, 0.150))
    return g


def build_petrolbomb():
    g = Thing("petrolbomb")
    g.lathe([(0.0300, 0.0), (0.0350, 0.003), (0.0360, 0.012), (0.0360, 0.110), (0.0330, 0.128), (0.0190, 0.152), (0.0135, 0.170), (0.0130, 0.196), (0.0155, 0.199), (0.0155, 0.208), (0.0130, 0.210)], "bottle", (0, 0, -0.070), (0, 0, 1), sides=26)
    g.lathe([(0.0290, 0.0), (0.0325, 0.003), (0.0330, 0.012), (0.0330, 0.092), (0.0320, 0.094)], "petrol", (0, 0, -0.066), (0, 0, 1), sides=22)
    g.lathe([(0.0364, 0.0), (0.0366, 0.001), (0.0366, 0.050), (0.0364, 0.051)], "rag", (0, 0, -0.030), (0, 0, 1), sides=26, caps=False)
    g.wrap((0, 0, 0.104), (0, 0, 0.124), 0.0136, 0.0020, "rope")
    rnd = random.Random(8)
    for k in range(5):
        a = k * math.tau / 5 + 0.2
        c, s = math.cos(a), math.sin(a)
        d = rnd.uniform(0.018, 0.034)
        up = rnd.uniform(0.148, 0.176)
        g.pipe([(0.003 * c, 0.003 * s, 0.110), (0.006 * c, 0.006 * s, 0.140), (d * 0.55 * c, d * 0.55 * s, up), (d * 0.95 * c, d * 0.95 * s, up - 0.004), (d * 1.05 * c, d * 1.05 * s, up - rnd.uniform(0.018, 0.034))], 0, "rag",
               sides=6, steps=3, flat=(rnd.uniform(0.013, 0.019), 0.0050, (-s + rnd.uniform(-0.5, 0.5), c + rnd.uniform(-0.5, 0.5), 0.2)))
    g.mark("Tip", (0, 0, 0.176))
    return g


def build_hammer():
    g = Thing("hammer")
    g.handle([(0.105, 0.0, 0.0165, 0.0120), (0.060, 0.000, 0.0175, 0.0125), (0.0, 0.0, 0.0160, 0.0118), (-0.080, 0.0, 0.0135, 0.0105), (-0.170, 0.0, 0.0120, 0.0095), (-0.262, 0.0, 0.0135, 0.0100)], "ash", sides=18, power=2.2)
    g.wrap((0, 0.090, 0), (0, -0.040, 0), 0.0158, 0.0018, "tarred")
    # The head: cheeks round the eye, the neck and face below, the claw curving back above.
    g.box((0.026, 0.034, 0.040), (0, -0.248, 0.002), "steel", bevel=0.0056, segs=3)
    g.lathe([(0.0110, 0.0), (0.0105, 0.012), (0.0120, 0.022), (0.0152, 0.028), (0.0152, 0.042), (0.0138, 0.046)], "steel", (0, -0.248, -0.016), (0, 0, -1), sides=18, worn=(2, 3, 4))
    for sx in (-1, 1):
        g.pipe([(sx * 0.0055, -0.249, 0.016), (sx * 0.0070, -0.249, 0.030), (sx * 0.0090, -0.242, 0.044), (sx * 0.0112, -0.228, 0.054), (sx * 0.0128, -0.210, 0.058)], 0, "steel", sides=8, steps=4, flat=(0.0095, 0.0105, (1, 0, 0)))
    g.tube((0, -0.262, 0.0), (0, -0.268, 0.0), 0.0088, "ash", sides=12)
    return g


def build_can():
    g = Thing("can")
    # Hangs from the hand by its strap handle, a little forward of it.
    F, Z = -0.060, -0.205
    g.box((0.118, 0.215, 0.262), (0, F, Z), "red", bevel=0.0130, segs=3)
    for z in (Z - 0.128, Z + 0.128):
        g.box((0.124, 0.221, 0.010), (0, F, z), "red_dark", bevel=0.0036)
    for sx in (-1, 1):
        for a, b in (((-0.075, 0.085), (0.075, -0.085)), ((-0.075, -0.085), (0.075, 0.085))):
            g.pipe([(sx * 0.0590, F + a[0], Z + a[1]), (sx * 0.0600, F, Z), (sx * 0.0590, F + b[0], Z + b[1])], 0.0040, "red", sides=8, steps=3)
    g.pipe([(0, F + 0.082, Z + 0.130), (0, F + 0.084, Z + 0.176), (0, F + 0.050, Z + 0.202), (0, F - 0.010, Z + 0.202), (0, F - 0.036, Z + 0.176), (0, F - 0.034, Z + 0.130)], 0, "red_dark", sides=8, steps=4, flat=(0.026, 0.0060, (1, 0, 0)))
    g.lathe([(0.0250, 0.0), (0.0270, 0.003), (0.0270, 0.012), (0.0230, 0.016)], "brass", (0, F - 0.074, Z + 0.130), (0, 0, 1), sides=24, worn=(0, 1, 2))
    g.pipe([(0, F - 0.074, Z + 0.144), (0, F - 0.078, Z + 0.180), (0, F - 0.110, Z + 0.224), (0, F - 0.160, Z + 0.250), (0, F - 0.196, Z + 0.254)], 0.0105, "tin", sides=14, r2=0.0068, steps=5)
    g.mark("Tip", (0, F - 0.198, Z + 0.254))
    return g


def _arrow(g, at=(0, 0, 0), up=(0, -1, 0), turn=0.0, long=0.70):
    """One arrow from its nock at `at`, flying along `up`."""
    q = kit.Vector((0, -1, 0)).rotation_difference(kit.Vector(up).normalized())
    o = kit.Vector(at)

    def p(x, y, z):
        c, s = math.cos(turn), math.sin(turn)
        return tuple(o + q @ kit.Vector((x * c - z * s, y, x * s + z * c)))
    g.tube(p(0, 0, 0), p(0, -long, 0), 0.0046, "ash", sides=8, bevel=0.0008)
    g.tube(p(0, 0.004, 0), p(0, -0.012, 0), 0.0058, "tarred", sides=8, bevel=0.0010)
    for y in (-0.030, -0.158):
        g.tube(p(0, y, 0), p(0, y - 0.012, 0), 0.0056, "rope", sides=8, bevel=0.0008)
    for k in range(3):
        a = math.tau * k / 3 + math.pi / 2
        c, s = math.cos(a), math.sin(a)
        bm = g._new()
        rows = []
        for y, h in ((-0.036, 0.004), (-0.044, 0.019), (-0.080, 0.021), (-0.130, 0.013), (-0.160, 0.004)):
            rows.append([bm.verts.new(p((0.0040 + d) * c - side * 0.0006 * s, y, (0.0040 + d) * s + side * 0.0006 * c)) for d, side in ((0, 1), (h, 1), (h, -1), (0, -1))])
        for r0, r1 in zip(rows, rows[1:]):
            for i in range(4):
                bm.faces.new((r0[i], r1[i], r1[(i + 1) % 4], r0[(i + 1) % 4]))
        bm.faces.new(rows[0])
        bm.faces.new(rows[-1])
        g._layout(bm)
        g._part(bm, "feather")
    return p


def build_arrow():
    g = Thing("arrow")
    p = _arrow(g)
    # A blade cut from an old saw, bound into the shaft.
    g.tube(p(0, -0.676, 0), p(0, -0.704, 0), 0.0060, "tarred", sides=8, bevel=0.0010)
    g.lathe([(0.0050, 0.0), (0.0052, 0.012), (0.0036, 0.020)], "iron", (0, -0.700, 0), (0, -1, 0), sides=8)
    g.slab([(-0.716, 0.003), (-0.726, 0.0145), (-0.734, 0.0125), (-0.778, 0.0), (-0.734, -0.0125), (-0.726, -0.0145), (-0.716, -0.003)], 0.0042, "worn", bevel=0.0016)
    g.mark("Tip", (0, -0.778, 0))
    return g


def build_quiver():
    g = Thing("quiver")
    # Slung across the back, its mouth over the right shoulder (-X).
    lean = kit.Vector((-0.42, 0.04, 0.90)).normalized()
    low = kit.Vector((0.085, 0.052, -0.250))
    g.lathe([(0.0300, 0.0), (0.0400, 0.006), (0.0430, 0.030), (0.0450, 0.300), (0.0490, 0.440), (0.0510, 0.452), (0.0480, 0.456), (0.0440, 0.445), (0.0420, 0.300)], "leather", tuple(low), tuple(lean), sides=22, worn=(0, 4, 5), caps=True)
    for h in (0.060, 0.300, 0.418):
        g.lathe([(0.0452 + h * 0.008, 0.0), (0.0476 + h * 0.008, 0.002), (0.0476 + h * 0.008, 0.016), (0.0452 + h * 0.008, 0.018)], "tarred", tuple(low + lean * h), tuple(lean), sides=22, worn=(0, 2))
    rnd = random.Random(21)
    side = lean.cross(kit.Vector((0, 1, 0))).normalized()
    other = lean.cross(side)
    for k in range(5):
        a = math.tau * k / 5 + 0.3
        off = side * 0.022 * math.cos(a) + other * 0.022 * math.sin(a)
        tip = lean + side * rnd.uniform(-0.05, 0.05) + other * rnd.uniform(-0.05, 0.05)
        # Heads down: the nock is the end that shows.
        top = low + lean * (0.640 + rnd.uniform(-0.03, 0.03)) + off + tip * 0.02
        _arrow(g, tuple(top), tuple(-tip), rnd.uniform(0, 2), 0.42)
    return g


BUILDERS = {"boathook": build_boathook, "lantern": build_lantern, "gasbottle": build_gasbottle, "petrolbomb": build_petrolbomb, "hammer": build_hammer, "can": build_can,
            "arrow": build_arrow, "quiver": build_quiver}
#: How far apart the previews stand, and how wide the picture is.
VIEW = {"boathook": 2.4, "lantern": 0.55, "gasbottle": 0.85, "petrolbomb": 0.42, "hammer": 0.55, "can": 0.62, "arrow": 0.95, "quiver": 1.0}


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
            mid = sum((ob.matrix_world @ v.co for v in ob.data.vertices), kit.Vector()) / len(ob.data.vertices)
            if name == "boathook":
                mid = kit.Vector((0, -0.45, 0))
            kit.picture(os.path.join(PREVIEW, name + ".png"), [ob], size=(900, 700), across=VIEW[name], middle=tuple(mid), eye=(2.2, -2.0, 1.1))
            if name in ("gasbottle", "quiver"):
                kit.picture(os.path.join(PREVIEW, name + "_b.png"), [ob], size=(900, 700), across=VIEW[name], middle=tuple(mid), eye=(-1.6, 2.4, 1.2))


main()
