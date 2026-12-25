"""Builds the game's tiling surface textures: a colour map and a normal map for each.

    python3 art/source/textures/build_textures.py [out_dir]     (default art/textures)

Everything is generated from periodic noise and wrapped Voronoi cells, so every
texture tiles seamlessly. Heights are built first; the normal maps come from them
(OpenGL convention, +Y up, as Godot expects), and the colour maps are painted from
the same cells so the light and the paint agree.

    grass    meadow turf: clumps and blades                         2 m a tile
    dirt     worn earth with pebbles                                2 m
    shingle  rounded beach pebbles in sand                          1.5 m
    rock     cliff rock: strata, cracks, lichen                     4 m
    slate    roof slates: courses of overlapping slates             1 m (5 courses)
    harl     whitewashed wet-dash roughcast                         1.6 m
    rubble   coursed rubble stonework with lime mortar              1 to 1.5 m (7 courses)
    ashlar   big dressed blocks: quay walls, copings, quoins        2 m (4 courses)
    dressed  one face of droved sandstone: sills, steps, skews      1.4 m
    granite  one face of fine-picked grey and pink granite: the
             quay's coping, the anchor's plinth                     1.2 m
    hullpaint  a painted plank hull, near white (the boats tint it)  1.4 m (10 planks)
    pantile  red clay pantiles                                      1.3 m (5 rolls, 4 courses)
    planks   weathered vertical boards                              1 m (6 boards)

  The camp, 1940s:
    corrugated  painted corrugated iron, chipped and rust-streaked   1.2 m
    concrete    board-marked concrete, pitted and stained            1.5 m
    brick       red brick in stretcher bond                          1 m
    tarfelt     tarred roofing felt, lapped and crazed               1.5 m
    rust        corroded steel with old paint                        1 m
    timber      rough-sawn, silvered softwood                        1 m
    hessian     sacking, for the sandbags                            0.5 m

  What's held in the hand (art/source/props), near white: the model's own colours are
  under them, painted on its corners:
    grain       oiled close-grained wood, the grain along u          0.25 m
    metal       gunmetal and tool steel: draw lines and scratches    0.2 m
                (metal_rough.png too: the scratches catch the light)

    python3 art/source/textures/build_textures.py art/textures camp   (only these)
    python3 art/source/textures/build_textures.py art/textures town   (only slate, harl,
                                                 rubble, ashlar, dressed, granite and pantile)
    python3 art/source/textures/build_textures.py art/textures held   (only grain and metal)

terrain.json records each ground layer's mean colour: the terrain shader takes its
colour from the painted vertex colours and its detail from these textures, divided by
their mean so the overall colour stays what the island was painted.
"""
import json
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

N = 512
OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", "..", "textures")
RNG = np.random.default_rng(7)
YY, XX = np.mgrid[0:N, 0:N] / N          # 0..1, rows (v) then columns (u)


def fbm(beta=2.0, seed=0, lo=1.0):
    """Periodic fractal noise from filtered white noise: -1..1 roughly, tiles exactly.
    beta sets the falloff (higher is smoother); lo cuts frequencies below lo."""
    r = np.random.default_rng(seed)
    white = r.standard_normal((N, N))
    f = np.fft.fftfreq(N) * N
    fx, fy = np.meshgrid(f, f)
    k = np.sqrt(fx * fx + fy * fy)
    k[0, 0] = 1.0
    amp = 1.0 / k ** (beta / 2.0)
    amp[k < lo] = 0.0
    out = np.real(np.fft.ifft2(np.fft.fft2(white) * amp))
    return out / (np.abs(out).max() + 1e-9)


def stretched(sx, sy, seed, beta=2.0):
    """Noise squashed along one axis (grain, blades): sample a finer field."""
    r = np.random.default_rng(seed)
    white = r.standard_normal((N, N))
    f = np.fft.fftfreq(N) * N
    fx, fy = np.meshgrid(f, f)
    k = np.sqrt((fx * sx) ** 2 + (fy * sy) ** 2)
    k[0, 0] = 1.0
    out = np.real(np.fft.ifft2(np.fft.fft2(white) / k ** (beta / 2.0)))
    return out / (np.abs(out).max() + 1e-9)


def voronoi(n_points, seed, jitter=1.0, aspect=(1.0, 1.0), warp=None):
    """Wrapped Voronoi on the unit tile: F1, F2 distances and the nearest cell's id.
    Points come from a jittered grid so the cells are even."""
    r = np.random.default_rng(seed)
    g = int(np.ceil(np.sqrt(n_points)))
    pts = []
    for j in range(g):
        for i in range(g):
            pts.append(((i + 0.5 + (r.random() - 0.5) * jitter) / g, (j + 0.5 + (r.random() - 0.5) * jitter) / g))
    pts = np.array(pts) % 1.0
    f1 = np.full((N, N), 9.0)
    f2 = np.full((N, N), 9.0)
    cid = np.zeros((N, N), dtype=np.int32)
    ax, ay = aspect
    U, V = (XX, YY) if warp is None else (XX + warp[0], YY + warp[1])
    for idx, (px, py) in enumerate(pts):
        for ox in (-1, 0, 1):
            for oy in (-1, 0, 1):
                dx = (U - (px + ox)) * ax
                dy = (V - (py + oy)) * ay
                d = np.sqrt(dx * dx + dy * dy)
                closer = d < f1
                f2 = np.where(closer, f1, np.minimum(f2, d))
                cid = np.where(closer, idx, cid)
                f1 = np.where(closer, d, f1)
    return f1, f2, cid, len(pts)


def cell_rand(cid, n, seed):
    r = np.random.default_rng(seed)
    return r.random(n)[cid]


def normal_map(h, strength):
    """Normals from a periodic height field (height in tile widths x strength)."""
    dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * 0.5 * N * strength
    dy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * 0.5 * N * strength
    # Rows run down the image; OpenGL's +Y (green) points up it.
    nx, ny, nz = -dx, dy, np.ones_like(h)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    n = np.stack([nx / ln, ny / ln, nz / ln], axis=-1)
    return ((n * 0.5 + 0.5) * 255).clip(0, 255).astype(np.uint8)


def ramp(t, *stops):
    """Colour along a ramp of (position, (r, g, b)) stops, t in 0..1, linear in sRGB."""
    t = np.clip(t, 0.0, 1.0)
    out = np.zeros(t.shape + (3,))
    pos = [s[0] for s in stops]
    cols = [np.array(s[1], dtype=float) for s in stops]
    for i in range(len(stops) - 1):
        a, b = pos[i], pos[i + 1]
        m = (t >= a) & (t <= b)
        k = ((t - a) / max(b - a, 1e-6))[..., None]
        out = np.where(m[..., None], cols[i] * (1 - k) + cols[i + 1] * k, out)
    out = np.where((t < pos[0])[..., None], cols[0], out)
    out = np.where((t > pos[-1])[..., None], cols[-1], out)
    return out


def save(name, albedo, height, strength):
    os.makedirs(OUT, exist_ok=True)
    a = (np.clip(albedo, 0, 1) * 255).astype(np.uint8)
    Image.fromarray(a, "RGB").save(os.path.join(OUT, f"{name}_albedo.png"), optimize=True)
    Image.fromarray(normal_map(height, strength), "RGB").save(os.path.join(OUT, f"{name}_normal.png"), optimize=True)
    mean = a.reshape(-1, 3).mean(axis=0) / 255.0
    print(f"TEXTURE {name}: mean colour {mean.round(3).tolist()}")
    return mean.tolist()


def shade(albedo, height, k=0.35):
    """Bake a little of the relief into the paint (cavities darker), like hand-painted textures."""
    h = (height - height.min()) / (np.ptp(height) + 1e-9)
    return albedo * (1.0 - k + k * h)[..., None]


# ---------------------------------------------------------------- ground

def grass():
    clumps = fbm(2.6, 1)
    blades = stretched(1.0, 5.0, 2, 1.2) * 0.6 + stretched(5.0, 1.0, 3, 1.2) * 0.4
    fine = fbm(0.8, 4)
    h = clumps * 0.5 + blades * 0.35 + fine * 0.15
    t = 0.5 + clumps * 0.35 + blades * 0.2
    col = ramp(t, (0.0, (0.16, 0.24, 0.09)), (0.5, (0.27, 0.36, 0.13)), (0.85, (0.40, 0.45, 0.19)), (1.0, (0.52, 0.52, 0.27)))
    dry = fbm(3.0, 5) > 0.45
    col = np.where(dry[..., None], col * 0.6 + np.array([0.45, 0.40, 0.22]) * 0.4, col)
    return save("grass", shade(col, h, 0.3), h, 0.012)


def dirt():
    base = fbm(2.4, 11)
    f1, f2, cid, n = voronoi(400, 12)
    stones = (cell_rand(cid, n, 13) > 0.8) & (f1 < 0.01)
    dome = np.where(stones, np.sqrt(np.clip(1 - (f1 / 0.012) ** 2, 0, 1)), 0.0)
    crack = np.clip(1.0 - (f2 - f1) / 0.004, 0, 1) * (fbm(2.0, 14) > 0.2)
    h = base * 0.4 + fbm(1.0, 15) * 0.15 + dome * 0.6 - crack * 0.2
    col = ramp(0.5 + base * 0.4, (0.0, (0.22, 0.16, 0.10)), (0.5, (0.33, 0.25, 0.16)), (1.0, (0.45, 0.36, 0.24)))
    col = np.where(stones[..., None], ramp(cell_rand(cid, n, 16), (0.0, (0.30, 0.27, 0.23)), (1.0, (0.44, 0.40, 0.34))) * (0.75 + 0.25 * dome[..., None]), col)
    return save("dirt", shade(col, h, 0.25), h, 0.02)


def shingle():
    f1, f2, cid, n = voronoi(900, 21, jitter=0.9)
    size = 0.5 * (f1 + f2) * 0.0 + 0.016
    r = cell_rand(cid, n, 22)
    rad = 0.012 + r * 0.008
    dome = np.sqrt(np.clip(1 - (f1 / rad) ** 2, 0, 1))
    edge = np.clip((f2 - f1) / 0.004, 0, 1)
    peb = dome * edge
    h = peb * (0.7 + 0.3 * r) + fbm(0.6, 23) * 0.05
    tone = cell_rand(cid, n, 24)
    pcol = ramp(tone, (0.0, (0.33, 0.32, 0.30)), (0.4, (0.52, 0.49, 0.44)), (0.75, (0.66, 0.60, 0.50)), (1.0, (0.45, 0.38, 0.30)))
    sand = ramp(0.5 + fbm(1.5, 25) * 0.5, (0.0, (0.48, 0.43, 0.33)), (1.0, (0.62, 0.56, 0.43)))
    k = np.clip(peb * 3.0, 0, 1)[..., None]
    col = sand * (1 - k) + pcol * (0.8 + 0.2 * dome[..., None]) * k
    return save("shingle", shade(col, h, 0.35), h, 0.03)


def rock():
    warp = fbm(3.0, 31) * 0.08
    strata = np.sin((YY + warp) * 2 * np.pi * 7) * 0.5 + np.sin((YY + warp * 1.7) * 2 * np.pi * 19) * 0.25
    # Blocks broken along the bedding: wide, warped cells, thin irregular cracks.
    f1, f2, cid, n = voronoi(16, 32, aspect=(0.6, 1.8), warp=(fbm(2.6, 38) * 0.06, fbm(2.6, 39) * 0.03))
    cracks = np.clip(1.0 - (f2 - f1) / 0.005, 0, 1) * (0.5 + 0.5 * (fbm(2.0, 40) > -0.3))
    blocks = cell_rand(cid, n, 33)
    base = fbm(2.2, 34)
    h = base * 0.5 + strata * 0.25 + blocks * 0.15 - cracks * 0.4 + fbm(0.9, 35) * 0.1
    col = ramp(0.5 + base * 0.35 + blocks * 0.12 + strata * 0.08 - 0.06, (0.0, (0.20, 0.20, 0.20)), (0.5, (0.36, 0.35, 0.33)), (1.0, (0.52, 0.50, 0.46)))
    col = col * (1.0 - cracks[..., None] * 0.45)
    lichen = (fbm(2.0, 36) > 0.35) & (fbm(1.0, 37) > -0.1)
    col = np.where(lichen[..., None], col * 0.5 + np.array([0.52, 0.52, 0.36]) * 0.5, col)
    return save("rock", shade(col, h, 0.3), h, 0.03)


# ---------------------------------------------------------------- buildings

def slate():
    courses = 6                     # a course every 19 cm at 1.15 m a tile
    per_row = 4                     # slates about 29 cm wide
    row = np.floor(YY * courses)
    t = YY * courses - row          # 0 at the top of a course, 1 at its exposed bottom edge
    shift = (row % 2) * 0.5 / per_row
    u = (XX + shift) % 1.0
    col_i = np.floor(u * per_row)
    s = u * per_row - col_i
    sid = (row * 7 + col_i * 13).astype(int) % 997
    rnd = np.random.default_rng(41).random(997)
    rnd2 = np.random.default_rng(42).random(997)
    tilt = (rnd[sid] - 0.5) * 0.15
    # Each slate thickens toward its lower edge (it lies over the course below), with a
    # dark joint between neighbours and a shadowed lip.
    h = t * 0.6 + tilt * (s - 0.5) + fbm(1.2, 43) * 0.05
    joint = np.clip(1.0 - np.minimum(s, 1 - s) / 0.02, 0, 1)
    lip = np.clip((t - 0.93) / 0.07, 0, 1)
    h = h - joint * 0.25 - lip * 0.6
    chip = (rnd2[sid] > 0.85) & (t > 0.8) & (np.abs(s - rnd[sid]) < 0.12)
    h = np.where(chip, h - 0.2, h)
    tone = rnd[sid]
    col = ramp(tone, (0.0, (0.17, 0.19, 0.22)), (0.5, (0.24, 0.26, 0.30)), (0.8, (0.28, 0.27, 0.31)), (1.0, (0.33, 0.33, 0.35)))
    col = col * (0.85 + 0.2 * fbm(1.4, 44)[..., None] * 0.5 + 0.1)
    col = col * (1.0 - joint[..., None] * 0.6) * (1.0 - lip[..., None] * 0.5)
    moss = (fbm(2.6, 45) > 0.55) & (t > 0.5)
    col = np.where(moss[..., None], col * 0.4 + np.array([0.33, 0.38, 0.16]) * 0.6, col)
    return save("slate", col, h, 0.02)


def harl():
    # Wet-dash roughcast, limewashed: small sharp stones thrown on, the wash pooled grey
    # in the hollows and worn thin on the high spots; rain streaks under nothing at all.
    grit = fbm(0.25, 51, lo=40.0)
    lumps = fbm(1.2, 56, lo=6.0)
    f1, f2, cid, n = voronoi(1600, 52, jitter=1.0)
    pebble = np.clip(1.0 - f1 / 0.011, 0, 1) ** 0.7 * (0.35 + 0.65 * cell_rand(cid, n, 57))
    h = pebble * 0.55 + grit * 0.18 + lumps * 0.3
    grime = fbm(3.0, 54)
    patch = fbm(2.2, 58, lo=2.0)
    col = ramp(0.62 + grime * 0.22 + patch * 0.12, (0.0, (0.70, 0.69, 0.64)), (0.6, (0.88, 0.87, 0.83)), (1.0, (0.95, 0.94, 0.91)))
    col = col * (0.93 + 0.1 * pebble + 0.05 * grit)[..., None]
    streak = stretched(7.0, 0.6, 55, 1.6)
    col = col * (1.0 - np.clip(streak - 0.35, 0, 1)[..., None] * 0.22)
    return save("harl", col, h, 0.006)


def _stonework(rows, per_row, seed, joint, warp_k, round_r, row_vary, col_vary):
    """Coursed stones on the unit tile: returns (d, sid, su, sv, n) where d is each
    pixel's distance in from its stone's edge (tile widths), sid its stone, and su, sv
    its place across the stone (-0.5..0.5). Courses differ in height and wander a
    little; every stone has its own length."""
    r = np.random.default_rng(seed)
    U = (XX + fbm(2.4, seed + 1, lo=1.0) * warp_k) % 1.0
    V = (YY + fbm(2.4, seed + 2, lo=1.0) * warp_k) % 1.0
    hts = 1.0 + (r.random(rows) - 0.5) * 2.0 * row_vary
    yb = np.concatenate([[0.0], np.cumsum(hts) / hts.sum()])
    row = np.clip(np.searchsorted(yb, V, side="right") - 1, 0, rows - 1)
    d = np.zeros((N, N))
    sid = np.zeros((N, N), dtype=np.int32)
    su = np.zeros((N, N))
    sv = np.zeros((N, N))
    count = 0
    for j in range(rows):
        k = max(2, int(round(per_row * (1.0 + (r.random() - 0.5) * 0.5))))
        w = 1.0 + (r.random(k) - 0.5) * 2.0 * col_vary
        xb = np.concatenate([[0.0], np.cumsum(w) / w.sum()])
        off = r.random()
        m = row == j
        u = (U - off) % 1.0
        c = np.clip(np.searchsorted(xb, u, side="right") - 1, 0, k - 1)
        du = np.minimum(u - xb[c], xb[c + 1] - u)
        dv = np.minimum(V - yb[j], yb[j + 1] - V)
        dd = np.minimum(du, dv)
        corner = (du < round_r) & (dv < round_r)
        dd = np.where(corner, round_r - np.sqrt((round_r - du) ** 2 + (round_r - dv) ** 2), dd)
        d = np.where(m, dd, d)
        sid = np.where(m, count + c, sid)
        su = np.where(m, (u - (xb[c] + xb[c + 1]) * 0.5) / (xb[c + 1] - xb[c]), su)
        sv = np.where(m, (V - (yb[j] + yb[j + 1]) * 0.5) / (yb[j + 1] - yb[j]), sv)
        count += k
    return d, sid, su, sv, count


def rubble():
    # Coursed random rubble: split whin and sandstone, roughly squared, laid in courses
    # of uneven height, the lime mortar weathered back from the faces.
    d, sid, su, sv, n = _stonework(7, 4.2, 61, 0.012, 0.012, 0.022, 0.32, 0.45)
    edge = fbm(0.8, 66, lo=8.0) * 0.004
    face = np.clip((d + edge - 0.0035) / 0.011, 0, 1)
    face = face * face * (3 - 2 * face)
    tone = cell_rand(sid, n, 62)
    warm = cell_rand(sid, n, 67)
    tip = (cell_rand(sid, n, 68) - 0.5) * su + (cell_rand(sid, n, 69) - 0.5) * sv
    cleft = stretched(1.0, 2.5, 63, 1.3)
    h = face * (0.55 + 0.3 * tone + 0.35 * tip) + cleft * 0.16 * face + fbm(0.7, 70, lo=10.0) * 0.07
    col = ramp(tone * 0.75 + fbm(2.0, 64) * 0.25 + 0.1, (0.0, (0.27, 0.27, 0.27)), (0.45, (0.40, 0.39, 0.37)), (1.0, (0.55, 0.52, 0.47)))
    sand = np.array([0.50, 0.40, 0.30])
    col = np.where((warm > 0.78)[..., None], col * 0.45 + sand * 0.55 * (0.8 + 0.4 * tone[..., None]), col)
    col = col * (0.9 + 0.14 * cleft)[..., None]
    lime = np.array([0.50, 0.48, 0.43]) * (0.8 + 0.2 * fbm(0.8, 65)[..., None])
    col = col * face[..., None] + lime * (1 - face[..., None])
    lichen = (fbm(2.4, 71) > 0.6) & (face > 0.5)
    col = np.where(lichen[..., None], col * 0.55 + np.array([0.50, 0.50, 0.36]) * 0.45, col)
    return save("rubble", shade(col, h, 0.32), h, 0.02)


def ashlar():
    # Big dressed blocks, broached: the quay's face and coping, quoins, the kirk's
    # dressings. Tight joints, a drafted margin round each block, the face tooled.
    d, sid, su, sv, n = _stonework(4, 2.6, 81, 0.006, 0.003, 0.008, 0.06, 0.3)
    face = np.clip((d - 0.0015) / 0.005, 0, 1)
    margin = np.clip((d - 0.012) / 0.008, 0, 1)
    tone = cell_rand(sid, n, 82)
    tool = stretched(5.0, 0.8, 83, 1.2)
    pit = np.clip(fbm(0.5, 84, lo=20.0) - 0.45, 0, 1)
    h = face * 0.5 + margin * (0.16 + 0.1 * tone) + tool * 0.07 * margin - pit * 0.25
    col = ramp(tone * 0.6 + fbm(2.2, 85) * 0.4 + 0.2, (0.0, (0.33, 0.33, 0.32)), (0.5, (0.43, 0.42, 0.40)), (1.0, (0.52, 0.50, 0.46)))
    col = col * (0.92 + 0.1 * tool)[..., None]
    col = col * (0.5 + 0.5 * face)[..., None]
    stain = np.clip(stretched(8.0, 0.5, 86, 1.8) - 0.3, 0, 1)
    col = col * (1.0 - stain[..., None] * 0.25)
    return save("ashlar", shade(col, h, 0.25), h, 0.014)


def dressed():
    # One face of dressed sandstone, no joints: copings, sills, lintels, steps, skews.
    # Droved (fine parallel tooling), pitted by salt, rain-stained.
    tool = stretched(0.5, 6.0, 101, 1.1)
    pit = np.clip(fbm(0.4, 102, lo=24.0) - 0.5, 0, 1)
    soft = fbm(2.0, 103, lo=2.0)
    h = tool * 0.12 + soft * 0.25 - pit * 0.5
    col = ramp(0.5 + soft * 0.35 + fbm(3.0, 104) * 0.25, (0.0, (0.44, 0.43, 0.40)), (0.5, (0.56, 0.54, 0.50)), (1.0, (0.66, 0.63, 0.56)))
    col = col * (0.94 + 0.08 * tool)[..., None] * (1.0 - pit * 0.5)[..., None]
    lichen = fbm(2.3, 105) > 0.66
    col = np.where(lichen[..., None], col * 0.6 + np.array([0.58, 0.56, 0.40]) * 0.4, col)
    return save("dressed", col, h, 0.008)


def granite():
    # Peterhead's, or near it: grey, with pink feldspar and black mica in it, and worked
    # with the point of a pick, so the face is all small pits. Worn smooth in patches.
    fine = fbm(0.3, 121, lo=60.0)
    feld = fbm(1.6, 122, lo=24.0)
    mica = fbm(0.25, 123, lo=64.0)
    broad = fbm(2.3, 124, lo=2.0)
    col = ramp(0.5 + broad * 0.7, (0.0, (0.32, 0.315, 0.305)), (0.5, (0.45, 0.44, 0.425)), (1.0, (0.56, 0.545, 0.52)))
    pink = np.clip((feld - 0.10) / 0.22, 0, 1)[..., None]
    col = col * (1 - pink * 0.55) + np.array([0.56, 0.445, 0.40]) * pink * 0.55
    pale = np.clip((fine - 0.22) / 0.2, 0, 1)[..., None]
    col = col * (1 - pale * 0.55) + np.array([0.70, 0.69, 0.66]) * pale * 0.55
    dark = np.clip((mica - 0.24) / 0.12, 0, 1)[..., None]
    col = col * (1 - dark * 0.8) + np.array([0.11, 0.11, 0.12]) * dark * 0.8
    worn = np.clip(0.5 + fbm(2.6, 126, lo=2.0) * 1.3, 0, 1)
    pick = np.clip((fbm(0.7, 125, lo=20.0) - 0.16) / 0.3, 0, 1) * (1 - 0.7 * worn)
    h = broad * 0.30 - pick * 0.55 + fine * 0.05
    return save("granite", col * (1 - 0.30 * pick)[..., None], h, 0.007)


def hullpaint():
    # A painted wooden hull, near white so the boat's own colours tint it: carvel planks
    # with their seams showing through the paint, butts here and there, the paint
    # flaked off in patches down to grey wood and old primer, rust weeping from the
    # fastenings, grime in the seams.
    planks = 10
    v = YY * planks
    row = np.floor(v)
    fv = v - row
    seam = np.clip(1.0 - np.minimum(fv, 1 - fv) / 0.06, 0, 1)
    rnd = np.random.default_rng(111).random((planks, 3))
    shift = rnd[row.astype(int) % planks, 0]
    u = (XX + shift) % 1.0
    butt = np.clip(1.0 - np.abs(u - 0.5) / 0.004, 0, 1) * (rnd[row.astype(int) % planks, 1] > 0.3)
    grain = stretched(0.35, 5.0, 112, 1.3)
    flake_n = fbm(2.3, 113, lo=3.0) + 0.12 * fbm(0.8, 114, lo=14.0) + seam * 0.1
    flake = np.clip((flake_n - 0.4) / 0.03, 0, 1)
    edge = np.clip(1.0 - np.abs(flake_n - 0.4) / 0.05, 0, 1)
    h = (rnd[row.astype(int) % planks, 2] - 0.5) * 0.12 - seam * 0.55 - butt * 0.4 - flake * 0.18 + grain * 0.05 + fbm(0.6, 115, lo=20.0) * 0.04
    paint = 0.93 + 0.06 * fbm(2.4, 116)
    col = np.stack([paint, paint, paint], axis=-1)
    wood = ramp(0.5 + grain * 0.5, (0.0, (0.34, 0.31, 0.27)), (1.0, (0.56, 0.52, 0.45)))
    col = col * (1 - flake[..., None]) + wood * flake[..., None]
    col = col * (1.0 + 0.06 * edge)[..., None] * (1.0 - 0.45 * seam * (0.5 + 0.5 * fbm(1.0, 117)))[..., None] * (1.0 - 0.4 * butt)[..., None]
    # Rust: streaks down from a scatter of fastenings.
    r = np.random.default_rng(118)
    rust = np.zeros((N, N))
    for k in range(26):
        x0, y0 = r.integers(0, N), r.integers(0, N)
        length = int(r.integers(30, 150))
        width = r.uniform(1.5, 4.0)
        ys = (np.arange(N) - y0) % N
        along = np.clip(1.0 - ys / length, 0.0, 1.0) ** 1.5
        dx = np.minimum(np.abs(np.arange(N) - x0), N - np.abs(np.arange(N) - x0))
        rust = np.maximum(rust, along[:, None] * np.exp(-(dx[None, :] / width) ** 2) * r.uniform(0.4, 1.0))
    rust = rust * (0.6 + 0.4 * fbm(0.8, 119, lo=10.0))
    col = col * (1 - rust[..., None] * 0.9) + np.array([0.42, 0.19, 0.08]) * rust[..., None] * 0.9
    grime = np.clip(stretched(6.0, 0.6, 120, 1.7) - 0.25, 0, 1)
    col = col * (1.0 - grime[..., None] * 0.22)
    return save("hullpaint", col, h, 0.012)


def pantile():
    # Red clay pantiles: S-section rolls running down the slope, each course lapped
    # over the next, fired unevenly, sooty and lichened in places.
    rolls, courses = 5, 4
    u = XX * rolls
    v = YY * courses
    fu = u - np.floor(u)
    fv = v - np.floor(v)
    tid = (np.floor(u) * 7 + np.floor(v) * 13).astype(int) % 997
    rnd = np.random.default_rng(91).random(997)
    rnd2 = np.random.default_rng(92).random(997)
    # The S: a broad round roll, and a narrow trough where the next tile's edge laps.
    roll = np.sin(np.clip(fu / 0.72, 0, 1) * np.pi) ** 0.8
    trough = -np.sin(np.clip((fu - 0.72) / 0.28, 0, 1) * np.pi) * 0.35
    lap = np.clip((fv - 0.9) / 0.1, 0, 1)
    h = roll * 0.8 + trough + (1.0 - fv) * 0.25 - lap * 0.5 + (rnd[tid] - 0.5) * 0.12 + fbm(0.8, 93, lo=8.0) * 0.04
    clay = ramp(rnd[tid], (0.0, (0.42, 0.19, 0.13)), (0.5, (0.58, 0.25, 0.14)), (0.85, (0.66, 0.33, 0.18)), (1.0, (0.50, 0.30, 0.22)))
    col = clay * (0.78 + 0.3 * roll + 0.1 * fbm(1.6, 94))[..., None]
    col = col * (1.0 - lap[..., None] * 0.55)
    col = col * (1.0 - np.clip(-trough * 2.2, 0, 1)[..., None] * 0.5)
    soot = np.clip(fbm(2.6, 95) - 0.2, 0, 1)
    col = col * (1.0 - soot[..., None] * 0.45)
    lichen = (fbm(2.2, 96) > 0.62) & (rnd2[tid] > 0.4)
    col = np.where(lichen[..., None], col * 0.5 + np.array([0.56, 0.54, 0.38]) * 0.5, col)
    return save("pantile", col, h, 0.03)


def planks():
    boards = 6
    b = np.floor(XX * boards)
    s = XX * boards - b
    rnd = np.random.default_rng(71).random(boards)
    grain = stretched(1.0, 12.0, 72, 1.6) * 0.6 + stretched(1.0, 30.0, 73, 1.2) * 0.4
    gap = np.clip(1.0 - np.minimum(s, 1 - s) / 0.03, 0, 1)
    knots = (fbm(3.4, 74) > 0.7)
    h = grain * 0.25 + rnd[b.astype(int)][...] * 0.1 - gap * 0.6 + np.where(knots, -0.1, 0.0)
    tone = 0.5 + grain * 0.3 + (rnd[b.astype(int)] - 0.5) * 0.4
    col = ramp(tone, (0.0, (0.28, 0.24, 0.20)), (0.5, (0.45, 0.40, 0.34)), (1.0, (0.60, 0.56, 0.49)))
    col = col * (1.0 - gap[..., None] * 0.7)
    nails = np.zeros_like(h)
    for row_y in (0.12, 0.62):
        d = np.sqrt(((s - 0.5) / boards) ** 2 + (YY - row_y) ** 2)
        nails = np.maximum(nails, np.clip(1 - d / 0.004, 0, 1))
    col = col * (1 - nails[..., None]) + np.array([0.20, 0.14, 0.10]) * nails[..., None]
    return save("planks", col, h, 0.02)


# ---------------------------------------------------------------- the camp (1940s)

def corrugated():
    """Corrugated iron, as the Nissen huts are clad: ridges across u (8 a tile, so about
    15 cm each at the game's 1.2 m tile), a lapped seam half way, bolts along the laps,
    olive paint chipped to rust and grey zinc, rust running down from every bolt."""
    ridges = 8
    ph = XX * ridges * 2 * np.pi
    h = np.sin(ph) * 0.5
    seam_u = np.abs(((XX * 2) % 1.0) - 0.5)            # the sheets' side laps
    lap = np.clip(1.0 - (0.5 - seam_u) / 0.012, 0, 1)
    end_v = np.abs(((YY * 2) % 1.0) - 0.5)               # their end laps
    endlap = np.clip(1.0 - (0.5 - end_v) / 0.01, 0, 1)
    h = h + endlap * 0.4
    bolts = np.zeros_like(h)
    for by in (0.02, 0.48, 0.52, 0.98):
        for bx in np.arange(0.5 / ridges, 1.0, 2.0 / ridges):
            d = np.sqrt(((XX - bx + 0.5) % 1.0 - 0.5) ** 2 + ((YY - by + 0.5) % 1.0 - 0.5) ** 2)
            bolts = np.maximum(bolts, np.clip(1 - d / 0.007, 0, 1))
    h = h + bolts * 0.5
    paint = ramp(0.5 + fbm(2.0, 81) * 0.4, (0.0, (0.24, 0.26, 0.18)), (0.5, (0.31, 0.33, 0.23)), (1.0, (0.38, 0.40, 0.29)))
    # Paint lost on the ridges' crowns and in patches: rust beneath, or the zinc.
    wear = fbm(1.6, 82) + np.clip(np.sin(ph), 0, 1) * 0.25
    rust = ramp(0.5 + fbm(1.0, 83) * 0.5, (0.0, (0.28, 0.13, 0.06)), (1.0, (0.50, 0.26, 0.11)))
    zinc = np.array([0.50, 0.50, 0.48])
    col = np.where((wear > 0.42)[..., None], rust, paint)
    col = np.where(((wear > 0.30) & (wear <= 0.42) & (fbm(2.4, 84) > 0.1))[..., None], zinc * 0.9, col)
    # Rust bleeding down the sheets from the bolts (v grows downwards in the image).
    streak = stretched(8.0, 1.0, 85, 1.4)
    bleed = np.clip(streak * 1.6 - 0.2, 0, 1) * (fbm(2.2, 86) > -0.2)
    col = col * (1 - bleed[..., None] * 0.45) + np.array([0.40, 0.18, 0.08]) * bleed[..., None] * 0.45
    col = col * (1 - bolts[..., None] * 0.5) + np.array([0.30, 0.16, 0.08]) * bolts[..., None] * 0.5
    col = col * (1.0 - lap[..., None] * 0.35) * (1.0 - endlap[..., None] * 0.2)
    return save("corrugated", shade(col, h, 0.45), h, 0.04)


def concrete():
    """Board-marked concrete, as the huts' bases and the camp's paths: the shuttering's
    boards printed in it, pitting, salt and rain stains, a little moss."""
    boards = 6
    s = (YY * boards) % 1.0
    mark = np.clip(1.0 - np.minimum(s, 1 - s) / 0.015, 0, 1) * 0.6
    grain = stretched(14.0, 1.0, 91, 1.4)
    f1, f2, cid, n = voronoi(700, 92)
    pits = (cell_rand(cid, n, 93) > 0.88) & (f1 < 0.004)
    h = fbm(1.4, 94) * 0.15 + grain * 0.06 - mark * 0.3 - np.where(pits, 0.4, 0.0)
    col = ramp(0.55 + fbm(2.6, 95) * 0.35, (0.0, (0.40, 0.39, 0.36)), (0.5, (0.55, 0.54, 0.50)), (1.0, (0.66, 0.65, 0.61)))
    stain = np.clip(stretched(6.0, 1.0, 96, 1.6) - 0.3, 0, 1)
    col = col * (1 - stain[..., None] * 0.3)
    moss = fbm(2.8, 97) > 0.6
    col = np.where(moss[..., None], col * 0.7 + np.array([0.30, 0.34, 0.16]) * 0.3, col)
    col = col * (1 - mark[..., None] * 0.25) * (1 - pits[..., None] * 0.3)
    return save("concrete", shade(col, h, 0.3), h, 0.015)


def brick():
    """Common red brick in stretcher bond with lime mortar, sooted and weathered."""
    courses, per = 12, 4
    row = np.floor(YY * courses)
    t = YY * courses - row
    u = (XX + (row % 2) * 0.5 / per) % 1.0
    b = np.floor(u * per)
    sx = u * per - b
    mortar = np.clip(1.0 - np.minimum(np.minimum(sx, 1 - sx) * per * 1.6, np.minimum(t, 1 - t)) / 0.08, 0, 1)
    bid = (row * 11 + b * 7).astype(int) % 991
    rnd = np.random.default_rng(101).random(991)
    face = fbm(0.9, 102) * 0.15
    h = (1 - mortar) * (0.5 + face) - mortar * 0.3 + (rnd[bid] - 0.5) * 0.08
    bcol = ramp(rnd[bid] * 0.8 + fbm(2.0, 103) * 0.2, (0.0, (0.33, 0.14, 0.10)), (0.5, (0.47, 0.21, 0.14)), (0.85, (0.55, 0.28, 0.18)), (1.0, (0.36, 0.25, 0.20)))
    lime = np.array([0.58, 0.56, 0.51]) * (0.85 + 0.15 * fbm(0.7, 104)[..., None])
    col = bcol * (1 - mortar[..., None]) + lime * mortar[..., None]
    soot = np.clip(fbm(2.6, 105) - 0.15, 0, 1)
    col = col * (1 - soot[..., None] * 0.5)
    return save("brick", shade(col, h, 0.3), h, 0.025)


def tarfelt():
    """Tarred roofing felt on the towers' roofs: lapped strips, nailed, crazed and grey
    where the sun has had it."""
    laps = 3
    s = (YY * laps) % 1.0
    lap = np.clip(1.0 - s / 0.04, 0, 1)
    craze_f1, craze_f2, cid, n = voronoi(260, 111, aspect=(1.0, 1.0))
    craze = np.clip(1.0 - (craze_f2 - craze_f1) / 0.004, 0, 1)
    h = fbm(0.8, 112) * 0.2 + lap * 0.5 - craze * 0.15 + s * 0.1
    col = ramp(0.5 + fbm(2.2, 113) * 0.5, (0.0, (0.07, 0.07, 0.07)), (0.6, (0.13, 0.13, 0.12)), (1.0, (0.24, 0.24, 0.22)))
    faded = np.clip(fbm(2.8, 114), 0, 1)
    col = col * (1 - faded[..., None] * 0.4) + np.array([0.33, 0.33, 0.31]) * faded[..., None] * 0.4
    col = col * (1 - craze[..., None] * 0.3)
    return save("tarfelt", shade(col, h, 0.4), h, 0.015)


def rust():
    """Corroded steel: drums, the water tank, the generator's housing. Brown and orange
    bloomed over each other, pitted, scale lifting off in sheets, and a little old paint
    left with the rust creeping under its edges."""
    broad = fbm(2.3, 121, 2)
    bloom = fbm(1.8, 122, 5)
    mid = fbm(1.3, 123, 10)
    fine = fbm(0.6, 124, 24)
    pits = np.clip(-fbm(1.1, 125, 18) * 3.4 - 1.0, 0, 1)
    t = 0.47 + broad * 0.34 + bloom * 0.30 + mid * 0.16 + fine * 0.10
    col = ramp(t, (0.0, (0.12, 0.075, 0.06)), (0.32, (0.24, 0.13, 0.085)), (0.58, (0.38, 0.205, 0.11)), (0.8, (0.52, 0.30, 0.15)), (1.0, (0.63, 0.43, 0.25)))
    col = col * (1 - pits[..., None] * 0.55)
    # Scale: what's left of it stands a little proud, with a dark line under its edge.
    s = fbm(2.0, 126, 3) + mid * 0.10
    scale = np.clip((s - 0.02) / 0.015, 0, 1)
    under = np.exp(-((s + 0.005) / 0.018) ** 2)
    col = col * (0.86 + 0.16 * scale[..., None]) * (1 - under[..., None] * 0.35)
    # The last of the paint.
    p = fbm(2.1, 127, 3) + mid * 0.13
    paint = np.clip((p - 0.36) / 0.02, 0, 1)
    creep = np.exp(-((p - 0.335) / 0.03) ** 2)
    col = col + creep[..., None] * np.array([0.10, 0.035, 0.0])
    col = np.where(paint[..., None] > 0, col * (1 - paint[..., None]) + np.array([0.29, 0.31, 0.26]) * (0.9 + fine[..., None] * 0.25) * paint[..., None], col)
    h = broad * 0.10 + bloom * 0.12 + mid * 0.10 + fine * 0.05 - pits * 0.30 + scale * 0.16 + paint * 0.10
    return save("rust", shade(col, h, 0.25), h, 0.022)


def timber():
    """Rough-sawn, silvered softwood: the towers' legs and braces, the fence posts. Grain
    along u, saw marks, and drying checks."""
    grain = stretched(14.0, 1.0, 131, 1.6) * 0.7 + stretched(40.0, 1.0, 132, 1.2) * 0.3
    saw = np.sin(XX * 2 * np.pi * 40 + fbm(2.0, 133) * 3.0) * 0.15
    checks = np.clip(stretched(30.0, 1.0, 134, 2.2) * 2.0 - 1.4, 0, 1)
    h = grain * 0.35 + saw * 0.2 - checks * 0.6
    col = ramp(0.5 + grain * 0.35 + fbm(2.4, 135) * 0.15, (0.0, (0.26, 0.24, 0.21)), (0.5, (0.42, 0.40, 0.36)), (1.0, (0.56, 0.54, 0.49)))
    col = col * (1 - checks[..., None] * 0.6)
    lichen = fbm(3.0, 136) > 0.6
    col = np.where(lichen[..., None], col * 0.5 + np.array([0.55, 0.55, 0.40]) * 0.5, col)
    return save("timber", shade(col, h, 0.3), h, 0.02)


def hessian():
    """Sackcloth, as the sandbags are: a coarse plain weave, sand-stained and darkened
    where it's damp."""
    weave_u = np.sin(XX * 2 * np.pi * 90)
    weave_v = np.sin(YY * 2 * np.pi * 90)
    over = np.sign(np.sin(XX * 2 * np.pi * 45) * np.sin(YY * 2 * np.pi * 45))
    h = (weave_u * (over > 0) + weave_v * (over <= 0)) * 0.25 + fbm(1.2, 141) * 0.2
    col = ramp(0.5 + fbm(2.0, 142) * 0.4, (0.0, (0.42, 0.36, 0.25)), (0.6, (0.58, 0.51, 0.37)), (1.0, (0.67, 0.60, 0.45)))
    damp = np.clip(fbm(2.6, 143) * 1.5, 0, 1)
    col = col * (1 - damp[..., None] * 0.35)
    return save("hessian", shade(col, h, 0.35), h, 0.01)


def grain():
    """Oiled, close-grained wood for a gun's stock or a boathook's shaft: long figure, dark
    pores, all of it running along u."""
    broad = stretched(16.0, 1.0, 901, 2.6)
    fine = stretched(46.0, 1.0, 902, 1.2)
    pores = np.clip(stretched(30.0, 1.0, 903, 0.9) * 2.6 - 0.95, 0, 1)
    t = 0.56 + broad * 0.42 + fine * 0.30 + fbm(2.8, 904) * 0.12
    col = ramp(t, (0.0, (0.52, 0.47, 0.42)), (0.45, (0.80, 0.77, 0.73)), (1.0, (1.0, 0.98, 0.95)))
    col = col * (1 - pores[..., None] * 0.42)
    h = fine * 0.4 - pores * 1.0
    return save("grain", col, h, 0.0032)


def _scratches(seed, count, longest, spread):
    """Fine scratches on the unit tile, 0..1: most of them near enough along u."""
    r = np.random.default_rng(seed)
    big = N * 2
    im = Image.new("L", (big, big), 0)
    d = ImageDraw.Draw(im)
    for _ in range(count):
        x, y = r.random(2) * big
        a = r.normal(0.0, spread) if r.random() < 0.75 else r.random() * np.pi
        ln = (0.15 + 0.85 * r.random() ** 2) * longest * big
        bend = r.normal(0.0, 0.008)
        v = int(25 + 230 * r.random() ** 4)
        pts = [(x + np.cos(a + bend * k) * ln * k / 6, y + np.sin(a + bend * k) * ln * k / 6) for k in range(7)]
        for ox in (-big, 0, big):
            for oy in (-big, 0, big):
                d.line([(px + ox, py + oy) for px, py in pts], fill=v, width=1 if r.random() < 0.8 else 2)
    return np.asarray(im.filter(ImageFilter.GaussianBlur(0.6)).resize((N, N), Image.BOX), dtype=float) / 255.0


def metal():
    """Gunmetal and tool steel that has been handled for forty years: draw lines along u,
    a mottle, scratches, and a few spots of old rust."""
    lines = stretched(70.0, 1.0, 911, 1.0)
    mott = fbm(2.0, 912, 2)
    scr = np.clip(_scratches(913, 520, 0.16, 0.16) * 1.4, 0, 1)
    spots = np.clip(fbm(1.5, 914, 9) * 3.2 - 1.55, 0, 1)
    t = 0.80 + lines * 0.10 + mott * 0.12
    col = np.stack([t, t, t * 1.01], -1)
    col = col + scr[..., None] * 0.20
    col = col * (1 - spots[..., None] * np.array([0.35, 0.50, 0.62]))
    h = lines * 0.25 - scr * 0.55 - spots * 0.8
    rough = 0.80 + mott * 0.16 + lines * 0.08 - scr * 0.30 + spots * 0.35
    Image.fromarray((np.clip(rough, 0.25, 1) * 255).astype(np.uint8), "L").save(os.path.join(OUT, "metal_rough.png"), optimize=True)
    return save("metal", col, h, 0.0016)


HELD = (grain, metal)
CAMP = (corrugated, concrete, brick, tarfelt, rust, timber, hessian)
TOWN = (slate, harl, rubble, ashlar, dressed, granite, pantile, hullpaint)

if __name__ == "__main__":
    if len(sys.argv) > 2 and sys.argv[2] == "camp":
        # Only the camp's textures (the island's are left as they are).
        for f in CAMP:
            f()
        print("WROTE", os.path.abspath(OUT))
        sys.exit(0)
    if len(sys.argv) > 2 and sys.argv[2] == "town":
        for f in TOWN:
            f()
        print("WROTE", os.path.abspath(OUT))
        sys.exit(0)
    if len(sys.argv) > 2 and sys.argv[2] == "held":
        for f in HELD:
            f()
        print("WROTE", os.path.abspath(OUT))
        sys.exit(0)
    means = {"grass": grass(), "dirt": dirt(), "shingle": shingle(), "rock": rock()}
    for f in (slate, harl, rubble, ashlar, dressed, granite, pantile, hullpaint, planks) + CAMP + HELD:
        f()
    with open(os.path.join(OUT, "terrain.json"), "w") as fh:
        json.dump(means, fh, indent=1)
    print("WROTE", os.path.abspath(OUT))
