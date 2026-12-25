"""What there is to pick up, in Blender: one GLB each in art/props/loot/.

    blender -b -P art/source/props/build_loot.py -- <out_dir> [name ...] [--preview <png_dir>]

    seaglass_a, _b, _c   bits of old bottles the sea has rolled for years
    scrap                iron worth having: a cog, a bolt and its nut, angle, a shackle
    flask                a tartan vacuum flask of something hot
    crate                a gun's crate, its lid off and laid across it, straw showing
    sacs                 what glows in the sea's creatures: a clutch of it, webbed to a stone
    sac                  one, as it falls from the thing it was in
    jars                 four sweetie jars of it in a carrying crate, as the chandler sells it
    sticks               a few lengths of driftwood
    kelp                 a hank of wet weed

Life size, on the ground at the origin (what's thrown down loose has its middle there).
"""

import math
import os
import random
import sys

import bmesh
import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.dont_write_bytecode = True
import kit  # noqa: E402
from kit import Thing, Vector  # noqa: E402

ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
PREVIEW = None
if "--preview" in ARGV:
    i = ARGV.index("--preview")
    PREVIEW = ARGV[i + 1]
    del ARGV[i:i + 2]
OUT = ARGV[0] if ARGV else os.path.join(os.path.dirname(__file__), "..", "..", "props", "loot")
ONLY = ARGV[1:]


def _shard(g, corners, thick, stuff, seed):
    """A chip of bottle with every edge rolled off it: `corners` are (angle, distance), its
    face a little hollow and a little bent, as the bottle was."""
    bm = Thing._new()
    bmesh.ops.create_icosphere(bm, subdivisions=4, radius=1.0)
    n = len(corners)
    pts = [Vector((d * math.cos(a), d * math.sin(a), 0.0)) for a, d in corners]

    def edge(a):
        # How far out the chip's side is at this angle.
        d = Vector((math.cos(a), math.sin(a), 0.0))
        for k in range(n):
            p, q = pts[k], pts[(k + 1) % n]
            e = q - p
            det = d.x * e.y - d.y * e.x
            if abs(det) < 1e-9:
                continue
            t = (p.x * e.y - p.y * e.x) / det
            u = (p.x * d.y - p.y * d.x) / det
            if t > 0.0 and -0.001 <= u <= 1.001:
                return t
        return 0.05
    for v in bm.verts:
        a = math.atan2(v.co.z, v.co.y)
        flat = min(1.0, math.hypot(v.co.y, v.co.z))
        # Out to the side quickly and then round: a slab with a rolled edge.
        out = min(1.0, flat * 1.22) if flat < 0.82 else 1.0
        soft = sum(edge(a + o) for o in (-0.22, -0.11, 0.0, 0.11, 0.22)) / 5.0
        y, z = soft * out * math.cos(a), soft * out * math.sin(a)
        deep = thick * 0.5 * math.copysign(1.0, v.co.x) * (1.0 - 0.18 * (1.0 - flat)) * (math.sqrt(max(0.0, 1.0 - flat ** 6)))
        rough = kit.noise.noise(Vector((y * 22.0 + seed, z * 22.0, v.co.x * 2.0))) * 0.0050 + kit.noise.noise(Vector((y * 60.0, z * 60.0 + seed, v.co.x * 2.0))) * 0.0016
        v.co = Vector((deep + rough + 2.6 * (y * y) - 0.004, y, z))
    Thing._layout(bm)
    return g._part(bm, stuff)


def build_seaglass_a():
    g = Thing("seaglass_a")
    _shard(g, [(0.10, 0.088), (1.25, 0.074), (2.50, 0.092), (3.95, 0.078), (5.05, 0.086)], 0.030, "seaglass", 1.0)
    return g


def build_seaglass_b():
    g = Thing("seaglass_b")
    _shard(g, [(0.35, 0.070), (1.75, 0.112), (3.30, 0.066), (4.75, 0.090)], 0.026, "seaglass_green", 2.7)
    return g


def build_seaglass_c():
    # The foot of a bottle, worn to a lens.
    g = Thing("seaglass_c")
    _shard(g, [(math.tau * k / 9 + 0.2 * math.sin(k * 3.1), 0.074 * (1.0 + 0.13 * math.sin(k * 2.1))) for k in range(9)], 0.040, "seaglass_blue", 4.2)
    return g


def _cog(g, at, r, teeth, thick, stuff, rot):
    pts = []
    for i in range(teeth):
        for f, rr in ((-0.30, 0.84), (-0.17, 1.0), (0.17, 1.0), (0.30, 0.84)):
            a = math.tau * (i + f) / teeth
            pts.append((r * rr * math.cos(a), r * rr * math.sin(a)))
    ob = g.slab(pts, thick, stuff, bevel=0.0016)
    hub = g.lathe([(r * 0.30, -thick * 1.0), (r * 0.34, -thick * 0.85), (r * 0.34, thick * 0.85), (r * 0.30, thick * 1.0)], stuff, (0, 0, 0), (1, 0, 0), sides=20, worn=(0, 2))
    hole = g.lathe([(r * 0.17, -thick * 1.04), (r * 0.17, thick * 1.04)], "black", (0, 0, 0), (1, 0, 0), sides=14)
    e = kit.Matrix.Rotation(rot[2], 4, 'Z') @ kit.Matrix.Rotation(rot[1], 4, 'Y') @ kit.Matrix.Rotation(rot[0], 4, 'X')
    for o in (ob, hub, hole):
        o.data.transform(kit.Matrix.Translation(Vector(at)) @ e)


def _hex(a, _i):
    # A six-sided nut's flats.
    return math.cos(math.pi / 6) / math.cos((a % (math.pi / 3)) - math.pi / 6)


def build_scrap():
    g = Thing("scrap")
    _cog(g, (0.030, -0.020, 0.030), 0.105, 14, 0.022, "iron", (0.0, 1.25, 0.4))
    # A coach bolt with its nut, and a loose nut.
    a, d = Vector((-0.150, 0.075, -0.030)), Vector((0.95, -0.42, 0.24)).normalized()
    g.lathe([(0.0165, 0.0), (0.0205, 0.003), (0.0205, 0.013), (0.0165, 0.016)], "rusty", tuple(a), d, sides=24, wave=_hex, worn=(0, 2))
    g.tube(tuple(a + d * 0.014), tuple(a + d * 0.190), 0.0095, "rusty", sides=12)
    g.wrap(tuple(a + d * 0.118), tuple(a + d * 0.188), 0.0092, 0.0016, "rusty")
    g.lathe([(0.0165, 0.0), (0.0195, 0.002), (0.0195, 0.013), (0.0165, 0.015)], "worn", tuple(a + d * 0.140), d, sides=24, wave=_hex, worn=(0, 2))
    # A length of angle, bent, and a strap with its holes.
    for k, (sz, off) in enumerate((((0.300, 0.040, 0.005), (0, 0, 0)), ((0.300, 0.005, 0.040), (0, -0.0175, 0.0175)))):
        g.box(sz, (-0.010 + off[0], 0.070 + off[1], -0.058 + off[2]), "rusty", rot=(0, 0, 0), bevel=0.0012)
    g.box((0.036, 0.290, 0.005), (-0.075, -0.015, -0.028), "iron", rot=(0.10, 0.16, 0.45), bevel=0.0012)
    # A bow shackle and its pin.
    c = Vector((0.115, 0.075, -0.012))
    g.pipe([tuple(c + Vector(p)) for p in ((-0.024, 0.000, -0.030), (-0.026, 0.004, 0.004), (-0.030, 0.008, 0.030), (0.0, 0.014, 0.056), (0.030, 0.008, 0.030), (0.026, 0.004, 0.004), (0.024, 0.000, -0.030))], 0.0078, "worn", sides=10, steps=4)
    g.tube(tuple(c + Vector((-0.042, 0, -0.030))), tuple(c + Vector((0.040, 0, -0.030))), 0.0072, "iron", sides=10)
    return g


def build_flask():
    g = Thing("flask")
    r, z0, z1, sides = 0.050, 0.014, 0.206, 48
    # The can, printed with a tartan: every face takes the colour its thread crosses.
    rows = 34
    across = "RRRRDDRRLDDDRR"[:12] + ""
    along = "RRRRDDDLDDRRRRYRR"
    bm = Thing._new()
    uv = bm.loops.layers.uv[0]
    vs = [[bm.verts.new((r * math.cos(math.tau * j / sides), r * math.sin(math.tau * j / sides), z0 + (z1 - z0) * i / rows)) for j in range(sides)] for i in range(rows + 1)]
    names = ["plaid_red", "plaid_dark", "plaid_deep", "plaid_line"]
    for i in range(rows):
        for j in range(sides):
            f = bm.faces.new((vs[i][j], vs[i][(j + 1) % sides], vs[i + 1][(j + 1) % sides], vs[i + 1][j]))
            p, q = across[j % len(across)], along[i % len(along)]
            if "L" in (p, q) or "Y" in (p, q):
                f.material_index = 3
            elif p == "D" and q == "D":
                f.material_index = 1
            elif "D" in (p, q):
                f.material_index = 2
            for lp in f.loops:
                lp[uv].uv = (lp.vert.co.z / kit.TILE, j / 40)
    ob = g._part(bm, names[0])
    for n in names[1:]:
        ob.data.materials.append(kit.material(n))
    # Its foot, its shoulder, and the cup that screws on over the stopper.
    g.lathe([(0.044, 0.0), (0.0515, 0.002), (0.0530, 0.006), (0.0530, 0.015), (0.0505, 0.017)], "cream", sides=36, worn=(1, 2))
    g.lathe([(0.0505, 0.203), (0.0530, 0.205), (0.0530, 0.213), (0.0480, 0.224), (0.0400, 0.231)], "tin", sides=36, worn=(0, 1, 2))
    g.lathe([(0.0400, 0.226), (0.0440, 0.227), (0.0455, 0.230), (0.0430, 0.286), (0.0410, 0.291), (0.0300, 0.294)], "cream", sides=36, worn=(1, 3))
    for k in range(3):
        g.hoop((0, 0, 0.234 + 0.006 * k), 0.0452 - 0.0002 * k, 0.0009, "cream", axis=(0, 0, 1), segs=36, sides=5)
    # The cup's handle.
    g.pipe([(0.042, 0, 0.280), (0.064, 0, 0.279), (0.071, 0, 0.262), (0.064, 0, 0.243), (0.043, 0, 0.240)], 0.0052, "cream", sides=8, steps=4, flat=(0.013, 0.0055, (0, 1, 0)))
    g.mark("Middle", (0, 0, 0.147))
    return g


def build_crate():
    g = Thing("crate")
    rnd = random.Random(5)
    L, W, H, t = 0.98, 0.42, 0.34, 0.016
    # Ends and sides in planks with a gap between them, battens on the ends.
    for sx in (-1, 1):
        for k in range(3):
            g.box((t, W, H / 3 - 0.006), (sx * (L * 0.5 - t * 0.5), 0, 0.02 + H / 3 * (k + 0.5)), "ash", bevel=0.0025)
        for sy in (-1, 1):
            g.box((0.020, 0.046, H + 0.006), (sx * (L * 0.5 + 0.010), sy * (W * 0.5 - 0.030), 0.02 + H * 0.5), "ash_dark", bevel=0.003)
        # A rope handle through two holes.
        g.pipe([(sx * (L * 0.5 + 0.004), -0.070, 0.245), (sx * (L * 0.5 + 0.030), -0.062, 0.222), (sx * (L * 0.5 + 0.040), 0.0, 0.190), (sx * (L * 0.5 + 0.030), 0.062, 0.222), (sx * (L * 0.5 + 0.004), 0.070, 0.245)], 0.0105, "rope", sides=9)
        for sy in (-1, 1):
            g.lump((sx * (L * 0.5 + 0.008), sy * 0.071, 0.247), (0.014, 0.019, 0.019), "rope", rough=0.1, scale=2.0, seed=sy, detail=2)
    for sy in (-1, 1):
        for k in range(3):
            g.box((L - 2 * t, t, H / 3 - 0.006), (0, sy * (W * 0.5 - t * 0.5), 0.02 + H / 3 * (k + 0.5) + rnd.uniform(-0.001, 0.001)), "ash", bevel=0.0025)
        # Iron straps round it.
        for x in (-0.27, 0.27):
            g.box((0.034, 0.0035, H + 0.004), (x, sy * (W * 0.5 + 0.0012), 0.02 + H * 0.5), "iron", bevel=0.0008)
            for z in (0.055, 0.19, 0.325):
                g.lathe([(0.0052, 0.0), (0.0052, 0.0012), (0.0030, 0.0030)], "iron", (x, sy * (W * 0.5 + 0.0028), z), (0, sy, 0), sides=10, worn=(1,))
    for x in (-0.36, 0.36):
        g.box((0.070, W, 0.022), (x, 0, 0.011), "ash_dark", bevel=0.003)
    g.box((L - 2 * t, W - 2 * t, 0.012), (0, 0, 0.026), "ash", bevel=0.0)
    # Straw up to the brim.
    g.lump((0, 0, 0.275), (L * 0.485, W * 0.45, 0.065), "straw", rough=0.16, scale=4.0, seed=2, detail=4)
    for k in range(190):
        x, y = rnd.uniform(-0.44, 0.44), rnd.uniform(-0.17, 0.17)
        a = rnd.uniform(0, math.tau)
        ln = rnd.uniform(0.05, 0.13)
        d = Vector((math.cos(a), math.sin(a), rnd.uniform(-0.1, 0.45)))
        p = Vector((x, y, 0.325 - 0.10 * (abs(x) / 0.44) ** 3 - 0.06 * (abs(y) / 0.17) ** 3 + rnd.uniform(0.0, 0.012)))
        g.pipe([tuple(p - d * ln * 0.5), tuple(p + Vector((0, 0, 0.008))), tuple(p + d * ln * 0.5)], 0.0028, "straw_loose", sides=4, steps=2, r2=0.0016)
    # The lid, prised off and leaning on the back of it.
    lid = kit.Matrix.Translation(Vector((0.06, 0.318, 0.190))) @ kit.Matrix.Rotation(0.05, 4, 'Y') @ kit.Matrix.Rotation(-1.18, 4, 'X')
    n = len(g.parts)
    for k in range(3):
        g.box((L, W / 3 - 0.005, 0.016), (0, W / 3 * (k - 1), 0), "ash", bevel=0.0025)
    for x in (-0.34, 0.34):
        g.box((0.060, W - 0.04, 0.018), (x, 0, -0.017), "ash_dark", bevel=0.003)
        for y in (-0.15, 0.0, 0.15):
            g.pipe([(x, y, -0.024), (x + 0.002, y, -0.052), (x + 0.006, y + 0.003, -0.066)], 0.0018, "iron", sides=6, steps=2)
    for o in g.parts[n:]:
        o.data.transform(lid)
    # The gun lies on the straw here, along the crate.
    g.mark("Gun", (0, -0.01, 0.352))
    return g


def _clutch(g, sacs, seed):
    for k, (x, y, z, r) in enumerate(sacs):
        g.lump((x, y, z), (r, r * 0.94, r * 1.18), "sac", rough=0.075, scale=1.5, seed=seed + k, detail=4 if r > 0.055 else 3)


def _webs(g, sacs, rnd, foot, n):
    """Strings of slime from sac to sac, and down to what they're stuck to."""
    for k in range(n):
        a = sacs[k % len(sacs)]
        b = sacs[(k * 3 + 1) % len(sacs)]
        if k % 2 == 0 or a is b:
            g_ = rnd.uniform(0, math.tau)
            end = Vector((a[0] + math.cos(g_) * (a[3] + rnd.uniform(0.02, 0.07)), a[1] + math.sin(g_) * (a[3] + rnd.uniform(0.02, 0.07)), foot))
        else:
            end = Vector((b[0], b[1], b[2] + b[3] * 0.4))
        s = Vector((a[0], a[1], a[2])) + (end - Vector(a[:3])).normalized() * a[3] * 0.92
        mid = (s + end) * 0.5 + Vector((0, 0, -0.012 if k % 2 else 0.0))
        g.pipe([tuple(s), tuple(mid), tuple(end)], 0.0060, "slime", sides=6, steps=4, r2=0.0030)


def build_sacs():
    g = Thing("sacs")
    rnd = random.Random(9)
    g.lump((0.0, 0.0, 0.055), (0.235, 0.205, 0.085), "slime", rough=0.16, scale=2.4, seed=8, detail=4)
    sacs = [(0.0, 0.0, 0.205, 0.092), (0.135, 0.030, 0.160, 0.070), (-0.118, -0.052, 0.172, 0.076), (0.040, -0.125, 0.150, 0.062), (-0.052, 0.120, 0.150, 0.066),
            (0.120, -0.100, 0.112, 0.042), (-0.170, 0.060, 0.108, 0.046), (0.098, 0.128, 0.108, 0.040), (-0.010, 0.050, 0.292, 0.040)]
    _clutch(g, sacs, 3)
    _webs(g, sacs, rnd, 0.030, 22)
    for k in range(12):
        a = rnd.uniform(0, math.tau)
        d = rnd.uniform(0.21, 0.27)
        r = rnd.uniform(0.010, 0.020)
        # Barnacles on the stone under it.
        g.lathe([(r, 0.0), (r * 0.62, r * 0.9), (r * 0.42, r * 0.86), (r * 0.30, r * 0.45)], "white", (d * math.cos(a), d * 0.82 * math.sin(a), 0.100 * math.sqrt(max(0.0, 1.0 - (d / 0.36) ** 2)) + 0.010), (math.cos(a) * 0.4, math.sin(a) * 0.4, 1), sides=9, worn=(1,))
    return g


def build_sac():
    g = Thing("sac")
    rnd = random.Random(4)
    sacs = [(0.0, 0.0, 0.0, 0.092), (0.082, 0.034, -0.026, 0.056), (-0.060, -0.066, -0.022, 0.050)]
    _clutch(g, sacs, 20)
    # What it hung by, torn.
    for k in range(5):
        a = k * 1.3
        g.pipe([(0.03 * math.cos(a), 0.03 * math.sin(a), 0.085), (0.05 * math.cos(a), 0.05 * math.sin(a), 0.130), (0.085 * math.cos(a + 0.3), 0.085 * math.sin(a + 0.3), 0.128 - 0.02 * (k % 2)), (0.115 * math.cos(a + 0.5), 0.115 * math.sin(a + 0.5), 0.070)], 0.0085, "slime", sides=7, steps=4, r2=0.0025)
    _webs(g, sacs, rnd, -0.09, 6)
    return g


def build_jars():
    g = Thing("jars")
    L, W = 0.40, 0.40
    for sx in (-1, 1):
        for z in (0.045, 0.150):
            g.box((0.012, W, 0.075), (sx * (L * 0.5 - 0.006), 0, z), "ash", bevel=0.002)
            g.box((L - 0.024, 0.012, 0.075), (0, sx * (W * 0.5 - 0.006), z), "ash", bevel=0.002)
        for sy in (-1, 1):
            g.box((0.024, 0.024, 0.205), (sx * (L * 0.5 - 0.022), sy * (W * 0.5 - 0.022), 0.1025), "ash_dark", bevel=0.002)
    g.box((L - 0.02, W - 0.02, 0.012), (0, 0, 0.012), "ash", bevel=0.001)
    for sx in (-1, 1):
        for sy in (-1, 1):
            x, y = sx * 0.090, sy * 0.090
            # The glow in it, the jar, its lid, and a cord round its neck.
            g.lathe([(0.030, 0.0), (0.066, 0.004), (0.072, 0.014), (0.072, 0.135), (0.066, 0.150), (0.030, 0.156)], "glow", (x, y, 0.028), sides=22)
            g.lathe([(0.060, 0.0), (0.0745, 0.004), (0.0765, 0.014), (0.0765, 0.200), (0.0700, 0.218), (0.0560, 0.230), (0.0540, 0.244)], "glass", (x, y, 0.022), sides=26, caps=False)
            g.lathe([(0.0560, 0.0), (0.0605, 0.002), (0.0605, 0.026), (0.0560, 0.030), (0.0200, 0.031)], "red_dark" if sx * sy > 0 else "tin", (x, y, 0.258), sides=28, worn=(1, 2))
            g.hoop((x, y, 0.253), 0.0566, 0.0024, "rope", axis=(0, 0, 1), segs=22, sides=6)
    return g


def build_sticks():
    g = Thing("sticks")
    rnd = random.Random(12)
    for k in range(4):
        a = k * 0.8 + 0.2
        d = Vector((math.cos(a), math.sin(a), rnd.uniform(-0.1, 0.12)))
        side = Vector((-d.y, d.x, 0))
        c = Vector((rnd.uniform(-0.02, 0.02), rnd.uniform(-0.02, 0.02), -0.045 + 0.030 * k))
        ln = rnd.uniform(0.17, 0.23)
        g.pipe([tuple(c - d * ln + side * rnd.uniform(-0.02, 0.02)), tuple(c - d * ln * 0.4 + side * rnd.uniform(-0.015, 0.015)), tuple(c + d * ln * 0.3 + side * rnd.uniform(-0.015, 0.015)), tuple(c + d * ln + side * rnd.uniform(-0.03, 0.03))], 0.023, "bleached", sides=9, steps=4, r2=0.013)
    g.pipe([(-0.05, 0.05, -0.06), (0.0, 0.075, 0.0), (0.05, 0.05, 0.06), (0.06, -0.04, 0.055), (0.0, -0.075, 0.0), (-0.06, -0.04, -0.06)], 0.0055, "tarred", sides=7, closed=True)
    return g


def build_kelp():
    g = Thing("kelp")
    rnd = random.Random(21)
    for k in range(17):
        a = k * 2.4 + rnd.uniform(-0.2, 0.2)
        d = Vector((math.cos(a), math.sin(a), 0))
        s = Vector((-d.y, d.x, 0))
        ln = rnd.uniform(0.17, 0.30)
        top = rnd.uniform(0.05, 0.12)
        pts = []
        for i in range(7):
            t = i / 6
            pts.append(tuple(d * (0.01 + ln * t) + s * 0.040 * math.sin(t * 5.0 + k) + Vector((0, 0, max(-0.075, top - 0.21 * t * t + 0.014 * math.sin(t * 13.0 + k))))))
        g.pipe(pts, 0.02, "kelp_pale" if k % 5 == 0 else "kelp", sides=6, steps=2, flat=(rnd.uniform(0.045, 0.075), 0.006, tuple(s)))
    for k in range(4):
        a = k * 1.6 + 0.5
        g.pipe([(0, 0, 0.09), (0.10 * math.cos(a), 0.10 * math.sin(a), 0.115), (0.21 * math.cos(a + 0.3), 0.21 * math.sin(a + 0.3), 0.01), (0.27 * math.cos(a + 0.5), 0.27 * math.sin(a + 0.5), -0.07)], 0.013, "kelp_pale", sides=8, steps=4, r2=0.006)
        for j in range(3):
            b = a + 0.12 * j
            g.lump((0.15 * math.cos(b) + 0.02 * j, 0.15 * math.sin(b), 0.075 - 0.02 * j), (0.015, 0.012, 0.012), "kelp_pale", rough=0.05, detail=2, seed=k * 3 + j)
    return g


BUILDERS = {"seaglass_a": build_seaglass_a, "seaglass_b": build_seaglass_b, "seaglass_c": build_seaglass_c, "scrap": build_scrap, "flask": build_flask, "crate": build_crate,
            "sacs": build_sacs, "sac": build_sac, "jars": build_jars, "sticks": build_sticks, "kelp": build_kelp}
VIEW = {"seaglass_a": 0.25, "seaglass_b": 0.25, "seaglass_c": 0.25, "scrap": 0.5, "flask": 0.42, "crate": 1.45, "sacs": 0.85, "sac": 0.42, "jars": 0.65, "sticks": 0.6, "kelp": 0.75}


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
            mid = sum((ob.matrix_world @ v.co for v in ob.data.vertices), Vector()) / len(ob.data.vertices)
            kit.picture(os.path.join(PREVIEW, name + ".png"), [ob], size=(600, 500), across=VIEW[name], middle=tuple(mid), eye=(1.8, -2.4, 1.7), samples=20)


main()
