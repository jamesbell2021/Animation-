"""Builds the game's real surfaces: stone, slate, timber, iron and ground from photographs.

    python3 art/source/textures/build_scans.py --fetch SCANS          (once: 600 MB)
    python3 art/source/textures/build_scans.py SCANS [out_dir] [kinds...]
                                               (default out_dir: art/textures/scans)

The surfaces they're made from are ambientCG's (https://ambientcg.com), given to everyone
under CC0 1.0. About half are scans, made by walking round the real thing with a camera;
the rest were worked up from photographs or drawn to match them. Each comes with how rough
it is and how deep its hollows are as well as its colour. They aren't kept in the
repository (600 MB): --fetch puts them in the folder SCANS, one folder to a surface.

For each kind, three pictures that tile without a seam:

    <kind>_albedo.jpg   the colour, a little of the hollows' shade in it. Its average is
                        what it was when these pictures were painted by build_textures.py
                        (WAS, below), so every wall and roof keeps the colour it was given
                        (but the brick and the pantiles, which were redder than clay is).
    <kind>_normal.jpg   the relief (OpenGL, +Y up, as Godot has it)
    <kind>_orh.jpg      red: how much sky gets in (metals: how much is bare metal; paving:
                        how firmly each stone is set); green: roughness, about 0.85 on
                        average; blue: height

and scans.json: each kind's average colour (linear light), for shaders/terrain.gdshader.

Paving, blocks and slates are laid here stone by stone, not taken as they come: setts are
cut out of three photographs of real streets (Lay.stones finds each one) and laid eight
hundred to a tile, no two the same way up, so a street doesn't show the same stain every
four feet; flags, quay blocks and slates are faces of real rock cut to the courses the
game's kerbs, copings and eaves were made to.

Needs numpy, Pillow and scipy.
"""
import json
import os
import re
import subprocess
import sys
import zipfile

import numpy as np
from PIL import Image, ImageFile

# (Room enough to write a detailed picture tightly.)
ImageFile.MAXBLOCK = 1 << 24

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "textures", "scans")
SCANS = ""
MEANS = {}

# What each was, on average (linear light), when it was painted: see above.
WAS = {
    "ashlar": (0.1208, 0.1140, 0.1006), "brick": (0.1392, 0.0357, 0.0196), "concrete": (0.2323, 0.2236, 0.1895),
    "corrugated": (0.0451, 0.0432, 0.0229), "dirt": (0.0600, 0.0354, 0.0162), "dressed": (0.2336, 0.2159, 0.1811),
    "granite": (0.1679, 0.1534, 0.1404), "grass": (0.0442, 0.0733, 0.0119), "harl": (0.6569, 0.6401, 0.5766),
    "hessian": (0.1558, 0.1178, 0.0602), "hullpaint": (0.7843, 0.7807, 0.7782), "pantile": (0.1640, 0.0600, 0.0340),
    "planks": (0.1532, 0.1196, 0.0854), "rock": (0.0750, 0.0710, 0.0622), "rubble": (0.0958, 0.0858, 0.0716),
    "rust": (0.0597, 0.0196, 0.0081), "shingle": (0.1363, 0.1125, 0.0772), "slate": (0.0432, 0.0461, 0.0583),
    "tarfelt": (0.0089, 0.0089, 0.0080), "timber": (0.1151, 0.1043, 0.0830), "limewash": (0.72, 0.70, 0.64),
    "setts": (0.170, 0.168, 0.165), "flags": (0.235, 0.215, 0.180), "blocks": (0.200, 0.192, 0.172),
}


# ---------------------------------------------------------------- numbers and noise

def lin(c):
    """sRGB to linear light."""
    c = np.asarray(c, dtype=np.float32)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4).astype(np.float32)


def srgb(c):
    c = np.clip(c, 0.0, 1.0)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def fbm(n, beta, seed, lo=1.0, stretch=(1.0, 1.0)):
    """Noise that tiles: -1 to 1 or so. Higher beta is smoother; nothing broader than
    1/lo of the tile; stretch runs it out along x or y."""
    white = np.random.default_rng(seed).standard_normal((n, n))
    f = np.fft.fftfreq(n) * n
    fx, fy = np.meshgrid(f, f)
    k = np.sqrt((fx * stretch[0]) ** 2 + (fy * stretch[1]) ** 2)
    k[0, 0] = 1.0
    amp = k ** (-beta / 2.0)
    amp[k < lo] = 0.0
    amp[0, 0] = 0.0
    out = np.real(np.fft.ifft2(np.fft.fft2(white) * amp))
    return (out / (np.abs(out).max() + 1e-9)).astype(np.float32)


def blur(a, s):
    from scipy import ndimage
    return ndimage.gaussian_filter(a, s if a.ndim == 2 else (s, s, 0), mode="wrap")


def resize(a, n):
    """A picture (one value to a point, or several) made n points square."""
    if a.shape[0] == n and a.shape[1] == n:
        return a
    if a.ndim == 2:
        return np.asarray(Image.fromarray(a.astype(np.float32), "F").resize((n, n), Image.BOX if n < a.shape[0] else Image.BICUBIC), dtype=np.float32)
    return np.stack([resize(a[..., k], n) for k in range(a.shape[2])], -1)


def mean(c):
    return c.reshape(-1, c.shape[-1]).mean(0)


def slope(h, k):
    """Which way a height leans: the x and y of its normal, OpenGL's way round."""
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5 * k
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5 * k
    return np.stack([-dx, dy], -1)


def hollow(h, s, k):
    """1 on the high ground, less down in the hollows: s points across, k how dark."""
    return np.clip(1.0 - k * np.clip(blur(h, s) - h, 0.0, None), 0.0, 1.0)


# ---------------------------------------------------------------- the photographs

class Scan:
    """One surface: c its colour (linear light), n its relief (x and y), r rough, h height
    (0 to 1), a the sky it sees, m metal; every one n points square."""

    def __init__(self, name, n=1024):
        d = os.path.join(SCANS, name)

        def pic(kind, colours=False):
            p = os.path.join(d, kind + ".jpg")
            if not os.path.exists(p):
                return None
            im = Image.open(p)
            if colours:
                return np.asarray(im.convert("RGB"), dtype=np.float32) / 255.0
            a = np.asarray(im, dtype=np.float32)
            if a.ndim == 3:
                a = a[..., 0]
            return a / (65535.0 if a.max() > 300 else 255.0)
        self.c = resize(lin(pic("Color", True)), n)
        nn = pic("NormalGL", True)[..., :2] * 2.0 - 1.0
        self.n = resize(nn, n)
        self.r = resize(pic("Roughness"), n)
        h = resize(pic("Displacement"), n)
        lo, hi = np.percentile(h, 0.5), np.percentile(h, 99.5)
        self.h = np.clip((h - lo) / max(hi - lo, 1e-4), 0.0, 1.0)
        a = pic("AmbientOcclusion")
        self.a = resize(a, n) if a is not None else hollow(self.h, n / 128.0, 1.5)
        m = pic("Metalness")
        self.m = resize(m, n) if m is not None else np.zeros((n, n), np.float32)

    def turned(self):
        """A quarter turn: what ran across runs down."""
        s = object.__new__(Scan)
        s.c, s.r, s.h, s.a, s.m = [np.rot90(x) for x in (self.c, self.r, self.h, self.a, self.m)]
        x, y = np.rot90(self.n[..., 0]), np.rot90(self.n[..., 1])
        s.n = np.stack([-y, x], -1)
        return s

    def rolled(self, dx, dy):
        s = object.__new__(Scan)
        s.c, s.n, s.r, s.h, s.a, s.m = [np.roll(x, (dy, dx), (0, 1)) for x in (self.c, self.n, self.r, self.h, self.a, self.m)]
        return s

    def mixed(self, other, k):
        """This one, going over to another where k (0 to 1) says."""
        s = object.__new__(Scan)
        kk = k[..., None]
        s.c = self.c * (1 - kk) + other.c * kk
        s.n = self.n * (1 - kk) + other.n * kk
        s.r, s.h, s.a, s.m = [a * (1 - k) + b * k for a, b in ((self.r, other.r), (self.h, other.h), (self.a, other.a), (self.m, other.m))]
        return s


def toned(c, target, grey=0.0, contrast=1.0):
    """A colour picture brought to an average; `grey` takes its own colours out of it,
    `contrast` draws its lights and darks apart (or together)."""
    lum = c @ np.array([0.3, 0.55, 0.15], np.float32)
    c = c * (1 - grey) + lum[..., None] * grey
    if contrast != 1.0:
        lum = np.maximum(c @ np.array([0.3, 0.55, 0.15], np.float32), 1e-4)
        c = c * ((lum / lum.mean()) ** (contrast - 1.0))[..., None]
    for _ in range(3):
        c = np.clip(c * (np.array(target, np.float32) / np.maximum(mean(c), 1e-5)), 0.0, 0.97)
    return c.astype(np.float32)


def rough85(r, spread):
    """Roughness about 0.85 on average, `spread` its usual step either way."""
    r = (r - r.mean()) / max(r.std(), 1e-4)
    return np.clip(0.85 + np.clip(r, -3.0, 3.0) * spread, 0.2, 1.0)


def save(kind, colour, nxy, red, rough, height, bump=1.0):
    """Write a kind's three pictures. `colour` is in linear light."""
    os.makedirs(OUT, exist_ok=True)

    def put(name, a, q):
        Image.fromarray((np.clip(a, 0, 1) * 255.0 + 0.5).astype(np.uint8)).save(os.path.join(OUT, f"{kind}_{name}.jpg"), quality=q, subsampling=0, optimize=True)
    put("albedo", srgb(colour), 91)
    nxy = nxy * bump
    ln = np.sqrt((nxy ** 2).sum(-1) + 1.0)
    # (Kept from lying down altogether, so nothing glitters.)
    n = np.stack([nxy[..., 0] / ln, nxy[..., 1] / ln, 1.0 / ln], -1)
    put("normal", n * 0.5 + 0.5, 92)
    h = height - np.percentile(height, 0.5)
    h = np.clip(h / max(np.percentile(h, 99.5), 1e-4), 0, 1)
    put("orh", np.stack([red, rough, h], -1), 92)
    MEANS[kind] = [round(float(v), 5) for v in mean(np.clip(colour, 0, 1))]
    size = sum(os.path.getsize(os.path.join(OUT, f"{kind}_{k}.jpg")) for k in ("albedo", "normal", "orh"))
    print(f"SCAN {kind}: {colour.shape[0]} square, {size / 1e6:.1f} MB, average {MEANS[kind]}", flush=True)


def tangent(n):
    """The x and y of a normal as a slope (so two can be added)."""
    z = np.sqrt(np.clip(1.0 - (n ** 2).sum(-1), 0.04, 1.0))
    return n / z[..., None]


def plain(kind, s, spread=0.1, shade=0.6, grey=0.0, contrast=1.0, bump=1.0, metal=False, own=0.0):
    """A surface as it comes, but for its average and a little shade in its hollows. `own`:
    how much of the photograph's own colouring it keeps, only its lightness brought round."""
    c = s.c * (1.0 - shade + shade * s.a)[..., None]
    w = np.array([0.3, 0.55, 0.15])
    was = np.array(WAS[kind])
    c = toned(c, was * (1 - own) + mean(c) * (was @ w) / (mean(c) @ w) * own, grey, contrast)
    save(kind, c, tangent(s.n), s.m if metal else s.a, rough85(s.r, spread), s.h, bump)


# ---------------------------------------------------------------- laying stones

class Lay:
    """A tile being laid, stone by stone, over a bed of dirt. Everything wraps."""

    def __init__(self, n, bed, moss=None, moss_k=None, low=0.0):
        self.n = n
        self.c = bed.c.copy()
        self.t = tangent(bed.n) * 0.7
        self.r = bed.r.copy()
        self.h = low + bed.h * 0.12
        self.top = np.zeros((n, n), np.float32)      # how much of a stone is here
        self.hold = np.ones((n, n), np.float32)
        if moss is not None:
            k = moss_k[..., None]
            self.c = self.c * (1 - k) + moss.c * k
            self.t = self.t * (1 - k) + tangent(moss.n) * k
            self.r = self.r * (1 - moss_k) + moss.r * moss_k
            self.h = self.h + moss_k * (0.05 + 0.1 * moss.h)

    def put(self, y0, x0, k, c, t, r, h, hold):
        """One stone's patch, its top-left corner at (x0, y0): k where it is."""
        hh, ww = k.shape
        iy = (np.arange(hh) + y0) % self.n
        ix = (np.arange(ww) + x0) % self.n
        g = np.ix_(iy, ix)
        kk = k[..., None]
        self.c[g] = self.c[g] * (1 - kk) + c * kk
        self.t[g] = self.t[g] * (1 - kk) + t * kk
        self.r[g] = self.r[g] * (1 - k) + r * k
        self.h[g] = self.h[g] * (1 - k) + h * k
        self.top[g] = np.maximum(self.top[g], k)
        self.hold[g] = np.where(k > 0.02, hold, self.hold[g])


def stones(name, spread, n=2048):
    """Every whole stone in a photograph of a street: its patch, with where it is in it."""
    from scipy import ndimage as nd
    s = Scan(name, n)
    h = blur(s.h, 1.5)
    loc = blur(s.h, spread)
    sd = np.sqrt(blur((s.h - loc) ** 2, spread)) + 1e-6
    sky = blur(s.a, 1.5)
    m = ((h - loc) / sd > -0.55) & (sky > np.percentile(sky, 18))
    m = nd.binary_opening(m, np.ones((5, 5)), iterations=4)
    lab, count = nd.label(m)
    out = []
    disc = np.hypot(*np.mgrid[-9:10, -9:10]) <= 9.0
    sizes = nd.sum(m, lab, range(1, count + 1))
    usual = np.median(sizes[sizes > 2000])
    for i, box in enumerate(nd.find_objects(lab)):
        a = sizes[i]
        hh, ww = box[0].stop - box[0].start, box[1].stop - box[1].start
        # Not a scrap, nor two run together, nor one cut off at the picture's edge.
        if a < usual * 0.55 or a > usual * 1.75 or a / (hh * ww) < 0.80 or max(hh, ww) > 1.75 * min(hh, ww):
            continue
        if box[0].start == 0 or box[1].start == 0 or box[0].stop == n or box[1].stop == n:
            continue
        pad = 6
        if box[0].start < pad or box[1].start < pad or box[0].stop > n - pad or box[1].stop > n - pad:
            continue
        g = (slice(box[0].start - pad, box[0].stop + pad), slice(box[1].start - pad, box[1].stop + pad))
        # Its outline as the eye has it: bites filled in, corners worn round.
        k = np.pad(lab[g] == i + 1, 40)
        k = nd.binary_fill_holes(nd.gaussian_filter(nd.binary_closing(k, disc, iterations=2).astype(np.float32), 7.0) > 0.42)
        k = k[40:-40, 40:-40]
        hs = s.h[g]
        hs = hs - np.percentile(hs[k], 50)
        out.append({"k": k.astype(np.float32), "c": s.c[g], "t": tangent(s.n[g]), "r": s.r[g], "h": hs, "pad": pad})
    # Their colours, one with another, stay; the photograph's own light goes.
    all_c = np.array([(o["c"] * o["k"][..., None]).sum((0, 1)) / o["k"].sum() for o in out])
    for o in out:
        o["mean"] = all_c.mean(0)
    print(f"  {len(out)} stones out of {name}", flush=True)
    return out


def fitted(stone, w, h, turn, rng):
    """A stone's patch made w by h points (turned over at random, and `turn` radians),
    with a margin; its slopes turned with it."""
    from scipy import ndimage as nd
    pad = stone["pad"]
    sh, sw = stone["k"].shape
    fx, fy = rng.random() < 0.5, rng.random() < 0.5
    quarter = (w > h * 1.15) != (sw > sh * 1.02) and rng.random() < 0.85
    mar = 6
    W, H = int(np.ceil(w)) + 2 * mar, int(np.ceil(h)) + 2 * mar
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    x = xx - (W - 1) * 0.5
    y = yy - (H - 1) * 0.5
    ca, sa = np.cos(turn), np.sin(turn)
    u, v = (x * ca + y * sa) / w, (-x * sa + y * ca) / h        # -0.5..0.5 across the stone
    if quarter:
        u, v = v, u
    if fx:
        u = -u
    if fy:
        v = -v
    px = (u + 0.5) * (sw - 2 * pad) + pad - 0.5
    py = (v + 0.5) * (sh - 2 * pad) + pad - 0.5
    # Shrunk first by about as much as it will be, so nothing is skipped over.
    f = max((sw - 2 * pad) / (h if quarter else w), (sh - 2 * pad) / (w if quarter else h))
    s = max(0.0, (f - 1.0) * 0.45)

    def take(a, fill=None):
        a = nd.gaussian_filter(a, s) if s > 0 else a
        return nd.map_coordinates(a, [py, px], order=1, mode="nearest" if fill is None else "constant", cval=0.0 if fill is None else fill)
    k = take(stone["k"], 0.0)
    c = np.stack([take(stone["c"][..., i]) for i in range(3)], -1)
    t = np.stack([take(stone["t"][..., i]) for i in range(2)], -1)
    if fx:
        t[..., 0] *= -1.0
    if fy:
        t[..., 1] *= -1.0
    if quarter:
        # u and v swapped over: a slope along the one is now along the other. (Down the
        # picture is -y, so both change sign.)
        t = np.stack([-t[..., 1], -t[..., 0]], -1)
    return k, c, t, take(stone["r"]), take(stone["h"]), u, v, mar


def cut(n, rows, per_row, seed, vary, shift=None):
    """Courses of stones to lay: (y0, y1, x0, x1) in points for each, rows even in height."""
    r = np.random.default_rng(seed)
    out = []
    for j in range(rows):
        w = 1.0 + (r.random(per_row) - 0.5) * 2.0 * vary
        xb = np.concatenate([[0.0], np.cumsum(w) / w.sum()]) * n
        off = r.random() * n if shift is None else (j % 2) * shift * n / per_row + (r.random() - 0.5) * 0.12 * n / per_row
        for i in range(per_row):
            out.append((j, j * n / rows, (j + 1) * n / rows, xb[i] + off, xb[i + 1] + off))
    return out


def setts():
    """The town's streets: 4.8 m of granite setts, about 15 cm by 17, worn round, moss and
    dirt between them. Red is how firmly each is set, for where a street breaks up."""
    n = 2048
    rng = np.random.default_rng(1987)
    lib = stones("PavingStones070", 70) + stones("PavingStones046", 60) + stones("PavingStones119", 90)
    # A third of the last, whose stones are bigger and yellower.
    odds = np.array([1.0] * len(lib))
    third = lib[-1]["mean"]
    for i, o in enumerate(lib):
        if o["mean"] is third:
            odds[i] = 0.35
    odds /= odds.sum()
    bed = Scan("Ground048", n)
    bed.c = toned(bed.c, lin([0.22, 0.20, 0.165]), 0.35)
    moss = Scan("Moss002", n)
    moss.c = toned(moss.c, lin([0.185, 0.21, 0.10]), 0.25)
    patchy = fbm(n, 2.2, 5, 3.0) + 0.35 * fbm(n, 1.4, 6, 20.0)
    lay = Lay(n, bed, moss, smooth(0.02, 0.35, patchy) * 0.85)
    rows = 32
    wob = [fbm(256, 3.0, 40 + k, 1.0)[0] for k in range(rows + 1)]
    big = fbm(n, 2.6, 9, 2.0)
    target = np.array(WAS["setts"], np.float32) * 1.22      # (the joints are darker)
    for (j, y0, y1, x0, x1) in cut(n, rows, 27, 11, 0.24):
        o = lib[rng.choice(len(lib), p=odds)]
        cx, cy = (x0 + x1) * 0.5, (y0 + y1) * 0.5
        at = int(cx / n * 256) % 256
        # No course quite straight.
        cy += (wob[j][at] + wob[(j + 1) % rows][at]) * 2.6 + rng.normal(0.0, 0.9)
        w, h = (x1 - x0) - rng.uniform(3.0, 7.5), (y1 - y0) - rng.uniform(3.0, 7.5)
        k, c, t, r, hh, u, v, mar = fitted(o, w, h, rng.normal(0.0, 0.035), rng)
        deep = float(big[int(cy) % n, int(cx) % n])
        # Most of its photograph's own colour cast, so greys, pinks and blues lie together.
        lum = float(o["mean"] @ np.array([0.3, 0.55, 0.15]))
        tone = (target / o["mean"] * 0.4 + target / lum * 0.6) * (1.0 + np.clip(rng.normal(0.0, 0.17), -0.4, 0.45) + 0.12 * deep)
        c = np.clip(c * tone, 0.0, 0.8)
        tip = rng.normal(0.0, 0.055, 2)
        t = t * 1.1 + tip
        proud = 0.60 + rng.uniform(-0.12, 0.12)
        hh = proud + np.clip(hh, -0.5, 0.3) * 0.55 - (u * tip[0] - v * tip[1]) * 1.6
        hold = 0.37 + 0.63 * float(np.clip(0.55 * rng.random() + 0.9 * (deep * 0.5 + 0.25), 0.0, 1.0))
        lay.put(int(round(cy - h * 0.5)) - mar, int(round(cx - w * 0.5)) - mar, np.clip(k * 1.25 - 0.12, 0, 1), c, t, r, hh, hold)
    low = crowned(lay.top, 26, 1.0) * lay.top
    lay.h -= low * 0.44
    # (Smoothest at the shoulders, where the wheels ran.)
    lay.t *= (1.0 - 0.6 * low)[..., None]
    finish("setts", lay, 14.0, 0.75, 0.09, 6.0, soft=2.0)


def crowned(top, over, much):
    """Each stone's crown worn round, as a century of boots and cartwheels leaves it: how
    much lower it lies than its middle, 0 there and `much` at its edge. `over`: how many
    points in from the edge the fall begins."""
    from scipy import ndimage as nd
    into = nd.distance_transform_edt(np.pad(top > 0.5, over * 2, mode="wrap"))[over * 2:-over * 2, over * 2:-over * 2]
    fall = (1.0 - np.clip(into / over, 0.0, 1.0)) ** 2.4
    return blur(fall.astype(np.float32), 2.5) * much


def finish(kind, lay, step, shade, spread, near, wear=None, soft=0.8):
    """The laid tile's shade, slopes and pictures. `step`: how steep its edges stand;
    `soft`: how far (points) its heights are smoothed, for what looks along them."""
    h = blur(lay.h, 0.8)
    sky = hollow(h, near, 1.5) * hollow(h, near * 2.5, 0.8)
    c = lay.c * (1.0 - shade + shade * sky)[..., None]
    if wear is not None:
        c = c * wear[..., None]
    c = toned(c, WAS[kind])
    t = lay.t + slope(h, step)
    # The hold of the nearest stone, out over the joints round it.
    from scipy import ndimage as nd
    far, idx = nd.distance_transform_edt(np.pad(lay.top < 0.1, 40, mode="wrap"), return_indices=True)
    hold = np.pad(lay.hold, 40, mode="wrap")[idx[0], idx[1]][40:-40, 40:-40]
    rough = rough85(lay.r + (1.0 - lay.top) * 0.35, spread)
    save(kind, c, t, hold if kind == "setts" else sky, rough, blur(lay.h, soft))


def faces(kind, n, rows, per_row, seed, metres, src, palette, joint, vary=0.24, shift=None, chips=0.35, proud=0.5, grain=1.0,
          moss_at=0.12, round_r=0.02, cracks=0.0, step=10.0, shade=0.7, spread=0.08, near=6.0, bed_col=(0.16, 0.15, 0.13)):
    """Dressed stone laid in courses: each stone's face cut from somewhere else in a
    photograph of rock, its arrises worn and chipped, dirt and moss in the joints. Sizes
    are in metres: `metres` to the tile, `joint` across a joint. `src`: a photograph, how
    big it's taken, how much of its own colour it keeps, and of its relief."""
    rng = np.random.default_rng(seed)
    pt = n / metres
    bed = Scan("Ground048", n)
    bed.c = toned(bed.c, lin(bed_col), 0.4)
    moss = Scan("Moss002", n)
    moss.c = toned(moss.c, lin([0.165, 0.185, 0.095]), 0.3)
    patchy = fbm(n, 2.2, seed + 1, 2.0) + 0.35 * fbm(n, 1.4, seed + 2, 14.0)
    lay = Lay(n, bed, moss, smooth(moss_at, moss_at + 0.3, patchy) * 0.9)
    rag = fbm(n, 1.5, seed + 3, 8.0) * 0.6 + fbm(n, 0.9, seed + 4, 30.0) * 0.4
    src = [(Scan(name, int(n * scale)), own, flat) for name, scale, own, flat in src]
    for s, _, _ in src:
        s.lum = mean(s.c)
    for (j, y0, y1, x0, x1) in cut(n, rows, per_row, seed, vary, shift):
        s, own, flat = src[rng.integers(len(src))]
        w, h = x1 - x0, y1 - y0
        W, H = int(np.ceil(w)), int(np.ceil(h))
        oy, ox = rng.integers(0, s.r.shape[0], 2)
        iy = (np.arange(H) + oy) % s.r.shape[0]
        ix = (np.arange(W) + ox) % s.r.shape[0]
        if rng.random() < 0.5:
            iy = iy[::-1]
        fx = rng.random() < 0.5
        if fx:
            ix = ix[::-1]
        g = np.ix_(iy, ix)
        yy, xx = np.mgrid[0:H, 0:W].astype(np.float32) + 0.5
        dx, dy = np.minimum(xx, w - xx) / pt, np.minimum(yy, h - yy) / pt
        d = np.minimum(dx, dy)
        corner = (dx < round_r) & (dy < round_r)
        d = np.where(corner, round_r - np.sqrt((round_r - dx) ** 2 + (round_r - dy) ** 2), d)
        Y, X = (np.arange(H) + int(y0)) % n, (np.arange(W) + int(x0)) % n
        d = d + rag[np.ix_(Y, X)] * chips * 0.02 - joint * 0.5
        k = smooth(0.0, 0.006, d)
        worn = smooth(0.0, 0.03, d)
        tone = np.array(palette[rng.integers(len(palette))], np.float32) * (1.0 + rng.normal(0.0, 0.07))
        c = s.c[g] / s.lum
        lum = c @ np.array([0.3, 0.55, 0.15], np.float32)
        c = np.clip((c * own + lum[..., None] * (1 - own)) * tone, 0.0, 0.85) * (0.9 + 0.1 * worn)[..., None]
        t = tangent(s.n[g]) * grain * flat
        if fx:
            t[..., 0] *= -1.0
        tip = rng.normal(0.0, 0.02, 2)
        hh = proud * (0.8 + 0.2 * rng.random()) * (0.55 + 0.45 * worn) + (s.h[g] - 0.5) * 0.10 * grain * flat
        if rng.random() < cracks:
            a, off = rng.random() * np.pi, rng.normal(0.0, 0.12)
            line = np.abs((xx - w * 0.5) / pt * np.cos(a) + (yy - h * 0.5) / pt * np.sin(a) + off * w / pt + rag[np.ix_(Y, X)] * 0.02)
            gap = 1.0 - smooth(0.0, 0.009, line)
            hh = hh - gap * 0.28
            c = c * (1.0 - 0.5 * gap)[..., None]
        lay.put(int(y0), int(x0), k, c, t + tip, s.r[g], hh, 1.0)
    finish(kind, lay, step, shade, spread, near)


def flags():
    """Big worn flagstones for the pavements: 3.6 m, six courses of four."""
    faces("flags", 1024, 6, 4, 31, 3.6, [("Rock041", 0.8, 0.5, 1.0), ("Concrete035", 0.7, 0.35, 1.0), ("Rock020", 0.7, 0.3, 0.4)],
          [lin([0.56, 0.55, 0.51]), lin([0.60, 0.57, 0.50]), lin([0.50, 0.52, 0.52]), lin([0.60, 0.55, 0.46])],
          0.022, cracks=0.22, chips=0.8, moss_at=0.05, near=4.0)


def blocks():
    """The pier's deck and the kerbs: 3 m, seven even courses of four (Paving._kerb cuts
    its kerbs from the middle of a course)."""
    faces("blocks", 1024, 7, 4, 77, 3.0, [("Granite003B", 0.45, 0.35, 1.0), ("Rock041", 0.7, 0.4, 1.0), ("Rock020", 0.6, 0.35, 0.45)],
          [lin([0.50, 0.495, 0.47]), lin([0.53, 0.515, 0.485]), lin([0.47, 0.47, 0.46]), lin([0.52, 0.50, 0.46])],
          0.024, vary=0.2, cracks=0.06, chips=1.0, moss_at=0.15, near=4.0)


def ashlar():
    """The quay's face, quoins, the kirk's dressings: 2 m, four even courses."""
    faces("ashlar", 1024, 4, 3, 81, 2.0, [("Rock050", 0.7, 0.35, 0.7), ("Rock020", 0.7, 0.4, 0.7), ("Rock041", 0.8, 0.4, 1.2)],
          [lin([0.40, 0.39, 0.37]), lin([0.36, 0.36, 0.35]), lin([0.45, 0.42, 0.37]), lin([0.33, 0.34, 0.34])],
          0.014, vary=0.22, chips=0.6, proud=0.42, grain=1.3, moss_at=0.22, near=5.0, bed_col=(0.22, 0.21, 0.18))


def slate():
    """Roof slates: 2.3 m, twelve courses of eight, each lapped over the course below."""
    n = 1024
    rng = np.random.default_rng(41)
    rows, per = 12, 8
    src = [Scan("Rock041", 512), Scan("Rock050", 640), Scan("Concrete035", 640)]
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    c = np.zeros((n, n, 3), np.float32)
    t = np.zeros((n, n, 2), np.float32)
    r = np.zeros((n, n), np.float32)
    h = np.zeros((n, n), np.float32)
    rag = fbm(n, 1.4, 43, 10.0)
    palette = [lin(p) for p in ([0.215, 0.235, 0.275], [0.185, 0.205, 0.235], [0.26, 0.27, 0.30], [0.235, 0.225, 0.26], [0.30, 0.31, 0.33], [0.19, 0.22, 0.225])]
    ch, cw = n / rows, n / per
    for j in range(rows):
        off = (j % 2) * 0.5 * cw
        edges = [i * cw + off + rng.normal(0.0, 1.6) for i in range(per)]
        for i in range(per):
            x0, x1 = edges[i], edges[(i + 1) % per] + (n if i == per - 1 else 0)
            y0, y1 = int(j * ch), int((j + 1) * ch)
            X = np.arange(int(np.floor(x0)), int(np.ceil(x1)))
            Y = np.arange(y0, y1)
            g = np.ix_(Y % n, X % n)
            s = src[rng.choice(3, p=[0.45, 0.35, 0.2])]
            m = s.r.shape[0]
            oy, ox = rng.integers(0, m, 2)
            sg = np.ix_((Y + oy) % m, (X + ox) % m)
            xs = (X[None, :] - x0) / (x1 - x0)
            # Its lower edge: never quite level, and some have a corner gone.
            low = rng.normal(0.0, 0.025) + (xs - 0.5) * rng.normal(0.0, 0.05) + rag[g] * 0.035
            if rng.random() < 0.06:
                side = xs if rng.random() < 0.5 else 1.0 - xs
                low = low - np.clip(0.28 - side, 0, None) * rng.uniform(0.5, 1.3)
            ty = (Y[:, None] - j * ch) / ch                    # 0 at the top of what shows, 1 at its lower edge
            on = smooth(0.0, 0.035, 0.965 + low - ty)
            side = np.minimum(xs, 1.0 - xs) * cw
            on = on * smooth(0.3, 2.2, side + rag[g] * 1.2)
            tone = palette[rng.integers(len(palette))] * (1.0 + rng.normal(0.0, 0.10))
            lum = (s.c[sg] / mean(s.c)) @ np.array([0.3, 0.55, 0.15], np.float32)
            face = tone * (lum ** 0.8)[..., None]
            c[g] = face * on[..., None] + np.array([0.006, 0.006, 0.007]) * (1 - on[..., None])
            # (Lying nearly true: tipped any more, a roof in the sun is a patchwork of glare.)
            tip = rng.normal(0.0, 0.016, 2)
            t[g] = (tangent(s.n[sg]) * 0.30 + tip) * on[..., None]
            r[g] = s.r[sg] * on + (1 - on)
            h[g] = (0.35 + 0.55 * ty + (xs - 0.5) * rng.normal(0.0, 0.12) + rng.normal(0.0, 0.04)) * on
    # Lichen, thickest on the lower edges; moss in the laps.
    fleck = fbm(n, 1.1, 45, 24.0) + 0.6 * fbm(n, 2.4, 46, 3.0)
    lichen = smooth(0.42, 0.60, fleck) * (h > 0.05)
    c = c * (1 - lichen[..., None] * 0.75) + np.array(lin([0.42, 0.43, 0.36])) * lichen[..., None] * 0.75
    moss = smooth(0.30, 0.55, fbm(n, 2.4, 47, 3.0) + 0.3 * fbm(n, 1.0, 48, 30.0)) * smooth(0.55, 0.05, h)
    c = c * (1 - moss[..., None] * 0.8) + np.array(lin([0.20, 0.24, 0.10])) * moss[..., None] * 0.8
    sky = hollow(blur(h, 0.7), 5.0, 1.3)
    c = toned(c * (0.35 + 0.65 * sky)[..., None], WAS["slate"])
    save("slate", c, t + slope(blur(h, 0.7), 7.0), sky, rough85(r + lichen * 0.5 + moss * 0.5, 0.05), h)


# ---------------------------------------------------------------- the rest, much as they come

def harl():
    """Wet-dash roughcast, limewashed many times: weather's stains in it, hair cracks."""
    n = 1024
    a, b = Scan("PaintedPlaster017", n), Scan("Plaster007", n)
    stain = b.c / mean(b.c)
    c = a.c / mean(a.c)
    c = c ** 1.6 * (stain * 0.55 + 0.45)
    k = 1.0 - 0.10 * np.clip((0.5 - blur(a.h, 1.0)) * 4.0, 0, 1)
    c = toned(c * k[..., None], WAS["harl"], 0.2)
    save("harl", c, tangent(a.n) * 1.5 + tangent(b.n) * 0.5, a.a, rough85(a.r + b.r * 0.8, 0.07), a.h * 0.7 + b.h * 0.3)


def rubble():
    """Rubble in lime mortar: brown whin and sandstone, greyed to what these walls were."""
    plain("rubble", Scan("Bricks102"), 0.09, 0.75, grey=0.42, contrast=1.1, bump=1.15)


def limewash():
    """The same rubble whitewashed, coat over coat: only its colour (its relief is rubble's).
    Dirt where the brush didn't reach, damp coming through, flaked to the stone in places."""
    s = Scan("Bricks102")
    n = s.c.shape[0]
    lum = s.c @ np.array([0.3, 0.55, 0.15], np.float32)
    lum = lum / lum.mean()
    c = np.array(lin([0.93, 0.92, 0.88])) * (0.86 + 0.14 * np.clip(lum, 0.3, 1.6))[..., None]
    deep = 1.0 - smooth(0.25, 0.75, s.a)
    c = c * (1.0 - 0.45 * deep)[..., None]
    damp = smooth(0.05, 0.6, fbm(n, 2.4, 181, 2.0))
    c = c * (1.0 - damp[..., None] * np.array([0.10, 0.11, 0.20]))
    flaked = smooth(0.42, 0.50, fbm(n, 1.7, 182, 5.0) + 0.4 * (s.h - 0.5))
    c = c * (1 - flaked[..., None]) + np.clip(s.c * 1.9, 0, 0.6) * flaked[..., None]
    Image.fromarray((srgb(toned(c, WAS["limewash"])) * 255.0 + 0.5).astype(np.uint8)).save(os.path.join(OUT, "limewash_albedo.jpg"), quality=90, subsampling=0, optimize=True)
    print("SCAN limewash: %d square, colour only" % n)


def dressed():
    """One face of sandstone, weathered and stained: sills, steps, copings, headstones."""
    a = Scan("Concrete035")
    a.n = a.n * 0.6 + Scan("Rock041").n * 0.7
    plain("dressed", a, 0.08, 0.6, grey=0.15, contrast=0.85)


def granite():
    """One face of picked granite, grey with pink in it: the quay's coping, plinths."""
    n = 1024
    a, b, d = Scan("Granite003B", 512), Scan("Concrete044D", n), Scan("Rock020", n)
    fleck = np.tile(a.c / mean(a.c), (2, 2, 1))
    broad = (d.c / mean(d.c)) @ np.array([0.3, 0.55, 0.15], np.float32)
    c = toned(fleck * (0.6 + 0.4 * broad)[..., None] * (0.5 + 0.5 * b.a)[..., None], WAS["granite"], 0.1, 1.05)
    save("granite", c, tangent(b.n) * 1.2 + tangent(d.n) * 0.4, b.a, rough85(b.r, 0.08), b.h)


def brick():
    plain("brick", Scan("Bricks097"), 0.08, 0.7, bump=1.1, own=0.75)


def concrete():
    plain("concrete", Scan("Concrete035").mixed(Scan("Concrete042A"), smooth(-0.2, 0.3, fbm(1024, 2.4, 71, 2.0)) * 0.6), 0.08, 0.6, contrast=0.8)


def pantile():
    """Red clay pantiles: 2.6 m, eight courses of ten, an S to each, lapped over the next one
    down and over its neighbour; fired unevenly, sooty, spotted with lichen."""
    n = 1024
    rng = np.random.default_rng(91)
    rolls, courses = 10, 8
    a = Scan("RoofingTiles014B", n)
    b = Scan("Rock041", n)
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32) / n
    j = np.minimum((yy * courses).astype(int), courses - 1)
    # Each course hung a little to one side of the last.
    u = (xx * rolls + rng.normal(0.0, 0.05, courses).astype(np.float32)[j]) % rolls
    i = np.minimum(u.astype(int), rolls - 1)
    rnd = rng.random((courses, rolls, 4)).astype(np.float32)[j, i]
    fu = u - i
    rag = fbm(n, 1.4, 93, 10.0)
    fv = yy * courses - j + (rnd[..., 0] - 0.5) * 0.06 + (fu - 0.5) * (rnd[..., 1] - 0.5) * 0.09 + rag * 0.02
    roll = np.sin(np.clip(fu / 0.70, 0, 1) * np.pi) ** 0.85
    trough = np.sin(np.clip((fu - 0.70) / 0.30, 0, 1) * np.pi) * 0.38
    lip = smooth(0.90, 0.965, fv)
    h = roll * 0.62 - trough * 0.62 + fv * 0.30 * (1 - lip) + (rnd[..., 2] - 0.5) * 0.08
    edge = 1.0 - smooth(0.0, 0.045, np.minimum(fu, 1 - fu))
    h = h - edge * 0.10
    clay = np.stack([np.interp(0.5 + (rnd[..., 3] - 0.5) * 0.75, [0, 0.3, 0.7, 0.9, 1], v) for v in zip(*[lin(q) for q in ([0.44, 0.24, 0.17], [0.56, 0.30, 0.20], [0.63, 0.36, 0.23], [0.55, 0.37, 0.27], [0.36, 0.23, 0.19])])], -1)
    grit = ((b.c / mean(b.c)) @ np.array([0.3, 0.55, 0.15], np.float32)) ** 0.7
    c = clay * grit[..., None] * (0.50 + 0.50 * roll)[..., None]
    soot = smooth(0.05, 0.55, fbm(n, 2.5, 95, 2.0))
    c = c * (1.0 - 0.45 * soot)[..., None]
    fleck = fbm(n, 1.1, 96, 26.0) + 0.5 * fbm(n, 2.4, 97, 3.0)
    lichen = smooth(0.40, 0.56, fleck) * smooth(-0.1, 0.25, h)
    c = c * (1 - lichen[..., None] * 0.7) + np.array(lin([0.50, 0.49, 0.40])) * lichen[..., None] * 0.7
    moss = smooth(0.25, 0.5, fbm(n, 2.3, 98, 3.0) + 0.3 * fbm(n, 1.0, 99, 30.0)) * smooth(0.15, 0.45, trough + lip * 0.3)
    c = c * (1 - moss[..., None] * 0.7) + np.array(lin([0.22, 0.25, 0.11])) * moss[..., None] * 0.7
    c = c * (1.0 - 0.80 * lip)[..., None] * (1.0 - 0.35 * edge)[..., None]
    hh = blur(h, 0.9)
    sky = hollow(hh, 7.0, 0.9) * (1 - 0.6 * lip)
    save("pantile", toned(c * (0.4 + 0.6 * sky)[..., None], WAS["pantile"]), slope(hh, 24.0) + tangent(b.n) * 0.6, sky, rough85(b.r + lichen * 0.4 + soot * 0.15, 0.08), h)


def corrugated():
    """Corrugated iron, once painted olive: zinc and rust through it, run down from the
    nails. Red is where the metal is bare."""
    n = 1024
    a = Scan("CorrugatedSteel005", n)
    # (Its own bends are square ones: these sheets are waved, eight to the tile.)
    x = np.mgrid[0:n, 0:n][1].astype(np.float32) / n
    wave = np.cos(x * 8 * 2 * np.pi)
    a.h = 0.5 + 0.5 * wave
    a.a = 0.72 + 0.28 * a.h
    lean = np.stack([np.sin(x * 8 * 2 * np.pi) * 0.85, np.zeros((n, n), np.float32)], -1)
    rust, spots = Scan("Rust005", n), Scan("Metal026", n)
    warm = spots.c[..., 0] / np.maximum(spots.c[..., 2], 1e-3)
    gone = smooth(1.6, 4.0, blur(warm, 1.0)) * 0.9
    streak = np.clip(fbm(n, 1.7, 85, 2.0, (7.0, 0.6)) * 1.8 - 0.35, 0, 1)
    gone = np.clip(gone + streak * 0.7, 0, 1)
    crown = blur(a.h, 2.0)
    zinc = smooth(0.25, 0.45, fbm(n, 1.8, 84, 3.0) + crown * 0.18) * (1 - gone)
    paint = np.array(lin([0.31, 0.33, 0.23])) * (0.85 + 0.3 * (a.c / mean(a.c)))
    c = paint * (1 - zinc[..., None]) + a.c / mean(a.c) * 0.24 * zinc[..., None]
    c = c * (1 - gone[..., None]) + rust.c * 1.4 * gone[..., None]
    c = toned(c * (0.4 + 0.6 * a.a)[..., None], WAS["corrugated"])
    r = 0.62 + 0.3 * gone - 0.22 * zinc + (spots.r - spots.r.mean()) * 0.4
    save("corrugated", c, lean + tangent(spots.n) * 0.5 * gone[..., None], np.clip(zinc * 0.9 + 0.05, 0, 1), np.clip(r, 0.25, 1.0), a.h)


def rust():
    """Corroded steel, some of it still showing."""
    a = Scan("Rust005").mixed(Scan("Metal026"), smooth(0.0, 0.4, fbm(1024, 2.2, 121, 2.0)) * 0.85)
    a.m = np.clip(a.m * 0.8, 0, 1)
    plain("rust", a, 0.12, 0.5, metal=True)


def planks():
    """Weathered boards, running up the picture (as they did), nail holes and split ends."""
    plain("planks", Scan("Planks012").mixed(Scan("Planks012").rolled(0, 0), np.zeros((1024, 1024), np.float32)).turned(), 0.09, 0.85, grey=0.35, contrast=0.95, bump=1.1)


def timber():
    """Rough-sawn, silvered: the grain runs across the picture."""
    plain("timber", Scan("Wood062"), 0.07, 0.6, grey=0.45, contrast=0.9)


def hullpaint():
    """A painted wooden hull, near white so a boat's own colours tint it: ten planks up the
    tile, their seams showing, the paint worn through to grey wood and wept with rust."""
    n = 1024
    a, w = Scan("PaintedWood009C", n), Scan("Planks027A", n)
    rows = 10
    rng = np.random.default_rng(111)
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32) / n
    fv = (yy * rows) % 1.0
    row = np.minimum((yy * rows).astype(int), rows - 1)
    rnd = rng.random((rows, 3)).astype(np.float32)
    rag = fbm(n, 1.4, 112, 8.0)
    seam = 1.0 - smooth(0.012, 0.05, np.minimum(fv, 1 - fv) + rag * 0.012)
    butt = (1.0 - smooth(0.001, 0.0045, np.abs((xx + rnd[row, 0]) % 1.0 - 0.5))) * (rnd[row, 1] > 0.3)
    gap = np.maximum(seam, butt)
    # Each plank its own piece of the photograph.
    cx = (xx * n + rnd[row, 2] * n).astype(int) % n
    cy = (yy * n + rnd[row, 0] * 7919).astype(int) % n
    pc, pn, pr, ph = a.c[cy, cx], a.n[cy, cx], a.r[cy, cx], a.h[cy, cx]
    lum = (pc / mean(pc)) @ np.array([0.3, 0.55, 0.15], np.float32)
    worn = fbm(n, 2.1, 113, 3.0) + 0.16 * fbm(n, 1.0, 114, 14.0) + 0.14 * gap + (1.0 - np.clip(ph * 1.4, 0, 1)) * 0.2
    flake = smooth(0.44, 0.49, worn)
    paint = np.clip(lum, 0.3, 1.3)[..., None] ** 0.8 * np.array([1.0, 0.995, 0.985], np.float32)
    wood = toned(w.c, lin([0.44, 0.41, 0.36]), 0.3)
    c = paint * 0.88 * (1 - flake[..., None]) + wood * flake[..., None]
    c = c * (1.0 - 0.62 * gap)[..., None]
    weep = np.zeros((n, n), np.float32)
    for _ in range(34):
        x0, y0 = rng.integers(0, n, 2)
        length, width = rng.integers(60, 300), rng.uniform(2.0, 7.0)
        along = np.clip(1.0 - ((np.arange(n) - y0) % n) / length, 0, 1) ** 1.6
        dx = np.minimum(np.abs(np.arange(n) - x0), n - np.abs(np.arange(n) - x0))
        weep = np.maximum(weep, along[:, None] * np.exp(-(dx[None, :] / width) ** 2) * rng.uniform(0.3, 0.9))
    weep = weep * (0.6 + 0.4 * fbm(n, 0.9, 119, 10.0))
    c = c * (1 - weep[..., None] * 0.85) + np.array(lin([0.42, 0.21, 0.10])) * weep[..., None] * 0.85
    h = 0.6 + (rnd[row, 2] - 0.5) * 0.12 - gap * 0.55 - flake * 0.10 + (ph - 0.5) * 0.10
    c = toned(c, WAS["hullpaint"])
    r = 0.5 + 0.35 * flake + 0.3 * gap + 0.25 * weep + (pr - pr.mean()) * 1.2
    save("hullpaint", c, tangent(pn) * (1 - flake[..., None]) + tangent(w.n) * flake[..., None] + slope(blur(h, 0.9), 9.0), hollow(h, 4.0, 1.5), np.clip(r * 1.45, 0.45, 1.0), h)


def tarfelt():
    """Tarred roofing felt in three laps, its mineral grit worn off in places."""
    n = 512
    a = Scan("Asphalt010", n)
    yy = np.mgrid[0:n, 0:n][0].astype(np.float32) / n
    s = (yy * 3 + fbm(n, 2.5, 113, 1.0) * 0.02) % 1.0
    lap = 1.0 - smooth(0.0, 0.035, s)
    h = a.h * 0.25 + s * 0.12 + lap * 0.35
    fade = smooth(0.0, 0.6, fbm(n, 2.6, 114, 2.0))
    c = a.c / mean(a.c) * (1.0 + 0.7 * fade)[..., None] * (1.0 - 0.45 * lap)[..., None]
    save("tarfelt", toned(c, WAS["tarfelt"], 0.6), tangent(a.n) + slope(blur(h, 0.8), 6.0), hollow(h, 4.0, 1.0), rough85(a.r - lap * 0.2 + fade * 0.1, 0.09), h)


def hessian():
    """Sacking: a coarse plain weave, stained where it's lain damp."""
    n = 512
    a = Scan("Fabric061", n)
    damp = np.clip(fbm(n, 2.4, 143, 2.0) * 1.4, 0, 1)
    c = a.c / mean(a.c) * np.array(WAS["hessian"], np.float32) * (0.55 + 0.45 * a.a)[..., None] * (1.0 - 0.4 * damp)[..., None]
    save("hessian", toned(c, WAS["hessian"]), tangent(a.n) * 1.2, a.a, rough85(a.r - damp * 0.3, 0.05), a.h)


def grass():
    """Turf the wind and the salt have been at: close blades, worn to moss and litter."""
    n = 1024
    worn = smooth(0.0, 0.45, fbm(n, 2.2, 1, 2.0) + 0.3 * fbm(n, 1.2, 2, 16.0))
    a = Scan("Grass004", n)
    b = Scan("Ground037", n)
    a.c, b.c = a.c / mean(a.c) * mean(b.c), b.c
    plain("grass", a.mixed(b, worn), 0.05, 0.7, contrast=1.05)


def dirt():
    a = Scan("Ground106")
    # (No bright leaves: there isn't a tree on the rock.)
    top, low = a.c.max(-1), np.maximum(a.c.min(-1), 1e-3)
    leaf = smooth(5.0, 9.0, top / low) * smooth(0.18, 0.3, top)
    a.c = a.c * (1 - leaf[..., None]) + mean(a.c) * leaf[..., None]
    plain("dirt", a, 0.08, 0.8)


def shingle():
    plain("shingle", Scan("Rocks022"), 0.10, 0.85, contrast=1.05)


def rock():
    """The cliffs: a dark, fine-bedded schist, veined, spotted with yellow lichen."""
    a = Scan("Rock050")
    b = Scan("Rock030")
    plain("rock", a.mixed(b, smooth(0.0, 0.4, fbm(1024, 2.4, 31, 2.0)) * 0.55), 0.10, 0.8, contrast=1.2, bump=1.2)


KINDS = (setts, flags, blocks, ashlar, slate, harl, rubble, limewash, dressed, granite, brick, concrete, pantile, corrugated, rust,
         planks, timber, hullpaint, tarfelt, hessian, grass, dirt, shingle, rock)


# ---------------------------------------------------------------- fetching them

def wanted():
    """The photographs named above."""
    here = open(os.path.abspath(__file__)).read()
    return sorted(set(re.findall(r'"((?:PavingStones|PaintedPlaster|Plaster|Bricks|RoofingTiles|CorrugatedSteel|Metal|Rust|Planks|Wood|PaintedWood|Concrete|Ground|Grass|Gravel|Rocks?|Moss|Granite|Fabric|Asphalt)\d{3}[A-Z]?)"', here)))


def fetch(folder):
    keep = re.compile(r"^[A-Za-z0-9]+_2K-JPG_(Color|NormalGL|Roughness|AmbientOcclusion|Displacement|Metalness)\.jpg$")
    for name in wanted():
        d = os.path.join(folder, name)
        if os.path.exists(os.path.join(d, "Color.jpg")):
            continue
        os.makedirs(d, exist_ok=True)
        z = os.path.join(d, "in.zip")
        subprocess.run(["curl", "-sSL", "--fail", "-o", z, f"https://ambientcg.com/get?file={name}_2K-JPG.zip"], check=True)
        with zipfile.ZipFile(z) as q:
            for f in q.namelist():
                if keep.match(f):
                    with q.open(f) as a, open(os.path.join(d, f.split("_2K-JPG_")[1]), "wb") as b:
                        b.write(a.read())
        os.remove(z)
        print("FETCHED", name, flush=True)


def main():
    global SCANS, OUT
    args = sys.argv[1:]
    if args and args[0] == "--fetch":
        fetch(args[1])
        return
    if not args:
        sys.exit(__doc__)
    SCANS = args[0]
    if len(args) > 1:
        OUT = args[1]
    only = args[2:]
    told = os.path.join(OUT, "scans.json")
    if os.path.exists(told):
        MEANS.update(json.load(open(told)))
    for f in KINDS:
        if not only or f.__name__ in only:
            f()
    # (Two at once, each making some of them: neither loses the other's averages.)
    if os.path.exists(told):
        for k, v in json.load(open(told)).items():
            if only and k not in only:
                MEANS[k] = v
    with open(told, "w") as fh:
        json.dump(dict(sorted(MEANS.items())), fh, indent=1)


if __name__ == "__main__":
    main()
