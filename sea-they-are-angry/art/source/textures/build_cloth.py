"""Builds what people's clothes are made of: eight cloths, and two ways a cloth creases.

    python3 art/source/textures/build_cloth.py --fetch SCANS        (once: 50 MB)
    python3 art/source/textures/build_cloth.py SCANS [out_dir]      (default: art/textures/cloth)

Seven of the cloths are scans of the real thing from Poly Haven (https://polyhaven.com), given
to everyone under CC0 1.0. They aren't kept in the repository: --fetch puts them in SCANS.
The knitting is made here, stitch by stitch: every loop of yarn, its three plies and the way it
goes through its neighbours. So are the creases: a sheet of cloth is given less room than it
needs, and rucks up off the body under it, as a sleeve does.

One picture comes out, fabrics.jpg: ten squares side by side (five across, two down) which the
game takes as the layers of one texture (shaders/cloth.gdshaderinc has them in this order):

    0 wool   (a pea jacket's)      1 twill (worn denim)   2 canvas   3 linen   4 knitting
    5 tweed                        6 oilskin              7 leather
    8 soft creases (cotton, wool)  9 sharp ones (oilskin, leather)

Red and green are the slope of its surface, as a normal map has it (OpenGL, +Y up), all as steep
as each other on average: the shader says how deep each is. Blue is how light it is there, a
half being its own colour.

Needs numpy, Pillow and scipy.
"""
import json
import os
import subprocess
import sys

import numpy as np
from PIL import Image, ImageFile
from scipy.ndimage import gaussian_filter, map_coordinates, zoom

ImageFile.MAXBLOCK = 1 << 25
HERE = os.path.dirname(os.path.abspath(__file__))
SIZE = 1024
TAU = 2.0 * np.pi
SCANS = {"wool": "caban", "twill": "denmin_fabric_02", "canvas": "hessian_380", "linen": "rough_linen",
         "tweed": "poly_wool_herringbone", "oilskin": "leather_white", "leather": "brown_leather"}


def fetch(folder):
    """The scans, two thousand pixels across: colour, slope and height of each."""
    os.makedirs(folder, exist_ok=True)
    get = ["curl", "-sf", "-m", "120", "-A", "asset-fetch/1.0"]
    for a in SCANS.values():
        files = json.loads(subprocess.run(get + ["https://api.polyhaven.com/files/" + a], check=True, capture_output=True).stdout)
        for kind, name in (("Diffuse", "diff"), ("nor_gl", "nor"), ("Displacement", "disp")):
            url = files[kind]["2k"]["jpg"]["url"]
            subprocess.run(get + ["-o", os.path.join(folder, "%s_%s.jpg" % (a, name)), url], check=True)
        print("fetched", a)


# ---------------------------------------------------------------- pictures that repeat

def read(folder, name, mode):
    """A scan at the size of a layer. (They're a hair off square: a few pixels in two thousand.)"""
    im = Image.open(os.path.join(folder, name)).convert(mode)
    im = im.resize((SIZE, SIZE), Image.BOX if im.size == (2 * SIZE, 2 * SIZE) else Image.LANCZOS)
    a = np.asarray(im, np.float32)
    return a / 255.0 if mode == "RGB" else a


def flat(a, size):
    """Without whatever in it is broader than `size` pixels, which would show as it repeats."""
    return a - gaussian_filter(a, size, mode='wrap')


def noise(n, size, seed):
    a = gaussian_filter(np.random.default_rng(seed).normal(size=(n, n)), size, mode='wrap')
    return (a / a.std()).astype(np.float32)


def slopes(z, step):
    """(across, up) of a height, as a normal map has them: which way it faces."""
    dx = (np.roll(z, -1, 1) - np.roll(z, 1, 1)) / (2.0 * step)
    dy = (np.roll(z, -1, 0) - np.roll(z, 1, 0)) / (2.0 * step)
    return np.stack([-dx, dy], -1)


def packed(s, light, name, even=True):
    """One layer. `s` slopes, `light` round 1."""
    was = np.sqrt((s ** 2).sum(-1).mean())
    if even:
        s = s / was * 0.30
    print("%-8s slope %.3f  light %.2f to %.2f" % (name, was, np.percentile(light, 1), np.percentile(light, 99)))
    # (Steep places are laid back rather than cut off.)
    L = np.sqrt((s ** 2).sum(-1, keepdims=True))
    s = s * (np.tanh(L) / np.maximum(L, 1e-6))
    out = np.concatenate([s * 0.5 + 0.5, np.clip(light, 0.0, 2.0)[..., None] * 0.5], -1)
    return (np.clip(out, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)


# ---------------------------------------------------------------- from the scans

def scanned(folder, kind, coarse=70.0, cavity=0.10, colour=1.0):
    a = SCANS[kind]
    nor = read(folder, a + "_nor.jpg", "RGB") * 2.0 - 1.0
    s = nor[..., :2] / np.maximum(nor[..., 2:3], 0.2)
    s = np.stack([flat(s[..., k], coarse) for k in (0, 1)], -1)
    c = read(folder, a + "_diff.jpg", "RGB") ** 2.2
    lum = c @ np.array([0.30, 0.55, 0.15], np.float32)
    # Threads lighter and darker than each other, and no broad patches.
    tone = lum / np.maximum(gaussian_filter(lum, coarse, mode='wrap'), 1e-3)
    z = flat(read(folder, a + "_disp.jpg", "F"), 9.0)
    z = np.clip(z / (z.std() * 2.5), -1.0, 1.0)
    light = np.clip(tone, 0.05, 4.0) ** colour * (1.0 + cavity * z)
    return s, light / light.mean()


# ---------------------------------------------------------------- knitted

def knitted(cols=32, rows=40):
    """Stocking stitch, seen from its right side. Each row is one long thread: along x it goes
    out and back at every loop, along y up through the row above and down again, and its legs
    come to the front where the loops cross."""
    n = SIZE
    w, h = n / cols, n / rows
    z = np.full((n, n), -9.0, np.float32)
    ply = np.zeros((n, n), np.float32)
    rnd = np.random.default_rng(5)
    # A hand never draws two stitches quite alike.
    loose = 1.0 + 0.05 * rnd.normal(size=(rows, cols))
    shade = 1.0 + 0.055 * rnd.normal(size=(rows, cols)) + 0.05 * rnd.normal(size=(rows, 1))
    r = 0.200 * w
    k = 110
    t = np.arange(cols * k) / k * TAU
    which = (np.arange(cols * k) // k)
    rad = int(np.ceil(r * 0.75))
    yy, xx = np.mgrid[-rad:rad + 1, -rad:rad + 1]
    for j in range(rows):
        big = np.interp(np.arange(cols * k) / k, np.arange(cols) + 0.5, loose[j], period=cols)
        x = w * t / TAU + 0.175 * w * np.sin(2.0 * t)
        y = (j + 0.5) * h + 0.96 * h * np.cos(t) * big
        up = -0.95 * r * np.cos(2.0 * t)
        dx, dy = np.gradient(x), np.gradient(y)
        L = np.hypot(dx, dy)
        nx, ny = -dy / L, dx / L
        # Three plies, twisted round each other.
        turn = np.cumsum(L) / (r * 4.6)
        turn *= np.round(turn[-1] / TAU) * TAU / turn[-1]
        for q in range(3):
            a = turn + TAU * q / 3.0
            px, py, pz = x + nx * np.cos(a) * r * 0.46, y + ny * np.cos(a) * r * 0.46, up + np.sin(a) * r * 0.46
            rp = r * 0.64
            ix, iy = np.floor(px).astype(int), np.floor(py).astype(int)
            fx, fy = px - ix, py - iy
            for oy in range(-rad, rad + 1):
                for ox in range(-rad, rad + 1):
                    d2 = (ox + 0.5 - fx) ** 2 + (oy + 0.5 - fy) ** 2
                    on = d2 < rp * rp
                    if not on.any():
                        continue
                    hgt = (pz[on] + np.sqrt(rp * rp - d2[on])).astype(np.float32)
                    at = (iy[on] + oy) % n, (ix[on] + ox) % n
                    better = hgt > z[at]
                    # (Several samples may land on one pixel: the highest of them stays.)
                    order = np.argsort(hgt[better])
                    aa = at[0][better][order], at[1][better][order]
                    z[aa] = hgt[better][order]
                    ply[aa] = shade[j, which[on][better][order]]
    ply[z < -8.0] = 0.9
    z = np.maximum(z, -1.1 * r)
    # Wool's own fuzz over it, and rows that don't run dead straight.
    ii, jj = np.mgrid[0:n, 0:n].astype(np.float32)
    ii += 1.6 * noise(n, 36, 11) + 0.5 * noise(n, 10, 12)
    jj += 1.4 * noise(n, 36, 13) + 0.5 * noise(n, 10, 14)
    z, ply = (map_coordinates(q, [ii, jj], order=1, mode='grid-wrap') for q in (z, ply))
    z = gaussian_filter(z, 0.6, mode='wrap') + 0.04 * r * noise(n, 1.0, 15) + 0.04 * r * noise(n, 2.2, 16)
    s = slopes(z, 1.0)
    deep = np.clip((z - gaussian_filter(z, 7.0, mode='wrap')) / (0.75 * r), -1.0, 1.0)
    light = ply * (1.0 + 0.42 * deep) * (1.0 + 0.045 * noise(n, 0.9, 17))
    return s, light / light.mean()


# ---------------------------------------------------------------- creased

def sheet(n=256, cell=0.5, squeeze=(0.05, 0.02), bend=0.4, press=0.0, hold=0.0, uneven=0.6, steps=1500, seed=1, patch=28.0, shear=0.02):
    """The height of a sheet of cloth `cell` metres square that has `squeeze` (across, down)
    less room than it needs. With `press` it's drawn down on to a body it can't go through: it
    rucks up in ridges that die away, and lies flat between them. With `hold` it's held to its
    place from both sides, and runs in folds. `bend` is how stiff it is."""
    if press:
        u = np.stack([noise(n, 3, seed) * 0.03, noise(n, 3, seed + 1) * 0.03, 0.8 * np.maximum(noise(n, 5, seed + 2) + 0.8 * noise(n, 14, seed + 3), 0.0)], -1)
    else:
        u = np.stack([noise(n, 3, seed + k) * (0.05 if k < 2 else 0.35) for k in range(3)], -1)
    vel = np.zeros_like(u)
    much = np.clip(1.0 + uneven * noise(n, patch, seed + 9), 0.0, 2.5)
    way = noise(n, patch, seed + 12)
    links = []
    for di, dj, k in ((0, 1, 1.0), (1, 0, 1.0), (1, 1, 0.35), (1, -1, 0.35)):
        sq = (squeeze[0] * dj * dj + squeeze[1] * di * di) / (di * di + dj * dj)
        links.append((di, dj, k, (np.hypot(di, dj) * (1.0 + sq * much + way * di * dj * shear)).astype(np.float32)))

    def spread(a):
        return np.roll(a, 1, 0) + np.roll(a, -1, 0) + np.roll(a, 1, 1) + np.roll(a, -1, 1) - 4.0 * a
    dt = 0.32
    for s in range(steps):
        f = -bend * 0.1 * spread(spread(u))
        for di, dj, k, rest in links:
            v = np.roll(u, (-di, -dj), (0, 1)) - u
            v[..., 0] += dj
            v[..., 1] += di
            L = np.sqrt((v * v).sum(-1))
            g = (k * (L - rest) / L)[..., None] * v
            f += g
            f -= np.roll(g, (di, dj), (0, 1))
        f[..., 2] -= press + hold * u[..., 2]
        vel = (vel + dt * f) * (0.99 if s < steps * 0.8 else 0.96)
        if press:
            # (Where it lies on the body, it drags.)
            vel[..., :2] *= np.where(u[..., 2] <= 0.02, 0.95, 1.0)[..., None]
        u += dt * vel
        if press:
            low = u[..., 2] < 0.0
            u[..., 2][low] = 0.0
            vel[..., 2][low] = 0.0
    ii, jj = np.mgrid[0:n, 0:n].astype(np.float32)
    z = map_coordinates(u[..., 2], [ii - u[..., 1], jj - u[..., 0]], order=1, mode='grid-wrap')
    return z / z.std()


def larger(z, times):
    n = z.shape[0]
    q = np.pad(z, 8, mode='wrap')
    return zoom(q, times, order=3)[8 * times:(n + 8) * times, 8 * times:(n + 8) * times]


def creased(kind):
    """Long folds that die away into flat places, and sharper creases across them."""
    def soft(z, by):
        z = gaussian_filter(z, by, mode='wrap')
        return z / z.std()

    def level(z):
        # (No ridge much taller than the rest.)
        return np.tanh(z / np.percentile(z[z > z.max() * 0.03], 60))
    folds = soft(sheet(squeeze=(0.022, 0.004), bend=1.6, hold=0.0003, uneven=1.1, steps=2200, seed=3, patch=34.0), 1.5)
    if kind == "soft":
        z = folds + 0.35 * soft(sheet(squeeze=(0.035, 0.030), bend=0.22, press=0.0035, shear=0.03, seed=21), 0.8)
        z = larger(z, 4) + 0.10 * noise(SIZE, 32, 31) + 0.02 * noise(SIZE, 11, 32)
        wear = 0.16
    else:
        z = 0.6 * soft(level(sheet(squeeze=(0.035, 0.030), bend=0.12, press=0.0040, shear=0.03, seed=5)), 0.5)
        z = z + 0.4 * soft(level(sheet(squeeze=(0.032, 0.032), bend=0.07, press=0.0035, shear=0.035, seed=41)), 0.4) + 0.8 * folds
        z = larger(z, 4) + 0.05 * noise(SIZE, 28, 33) + 0.008 * noise(SIZE, 7, 34)
        wear = 0.22
    # Worn pale along the ridges, dirt at the foot of them.
    k = -(np.roll(z, 5, 0) + np.roll(z, -5, 0) + np.roll(z, 5, 1) + np.roll(z, -5, 1) - 4.0 * z)
    k = np.tanh(k / (k.std() * 1.4))
    return slopes(z, 4.0), 1.0 + wear * gaussian_filter(k, 1.2, mode='wrap')


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if "--fetch" in sys.argv:
        return fetch(args[0])
    folder = args[0]
    out = args[1] if len(args) > 1 else os.path.join(HERE, "..", "..", "textures", "cloth")
    os.makedirs(out, exist_ok=True)
    layers = [packed(*scanned(folder, "wool", cavity=0.16), "wool"),
              packed(*scanned(folder, "twill", coarse=110.0, colour=0.85), "twill"),
              packed(*scanned(folder, "canvas", cavity=0.18), "canvas"),
              packed(*scanned(folder, "linen", cavity=0.10, colour=1.4), "linen"),
              packed(*knitted(), "knitting"),
              packed(*scanned(folder, "tweed", cavity=0.14, colour=1.2), "tweed"),
              packed(*scanned(folder, "oilskin", cavity=0.05), "oilskin"),
              packed(*scanned(folder, "leather", cavity=0.14), "leather"),
              packed(*creased("soft"), "soft"),
              packed(*creased("sharp"), "sharp")]
    sheet = np.concatenate([np.concatenate(layers[k:k + 5], 1) for k in (0, 5)], 0)
    p = os.path.join(out, "fabrics.jpg")
    Image.fromarray(sheet).save(p, quality=93, subsampling=0, optimize=True)
    print(p, sheet.shape, os.path.getsize(p) // 1024, "kB")


if __name__ == "__main__":
    main()
