"""Smoke: four puffs on one sheet, for shaders/smoke.gdshader.

    python3 art/source/textures/build_smoke.py [preview.png]

A puff is a heap of lumps on lumps, each pushed out of round by noise, the way smoke
rolls off a fire. Kept of it, for each of the four (two by two on the sheet):
  R, G  which way its surface faces (0.5 is straight at you, R right, G up)
  B     how deep in a fold it is (dark in the creases)
  A     how thick it is, uneven, so it thins to rags from the outside in as it goes
"""
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "..", "..", "textures", "smoke.png"))
N = 512      # a puff is made at this size
CELL = 256   # and kept at this


def noise(rng, n, cells):
    """Smooth noise, about -1 to 1, `cells` lumps across."""
    g = rng.normal(size=(cells + 3, cells + 3))
    t = np.linspace(0.0, cells, n, endpoint=False) + 0.5
    i = t.astype(int)
    f = t - i
    f = f * f * f * (f * (f * 6 - 15) + 10)
    a = g[np.ix_(i, i)]
    b = g[np.ix_(i, i + 1)]
    c = g[np.ix_(i + 1, i)]
    d = g[np.ix_(i + 1, i + 1)]
    fx = f[None, :]
    fy = f[:, None]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy


def fbm(rng, n, cells, octaves, keep=0.5):
    out = np.zeros((n, n))
    k = 1.0
    total = 0.0
    for _ in range(octaves):
        out += noise(rng, n, cells) * k
        total += k
        k *= keep
        cells *= 2
    return out / total


def blur(a, r):
    """Three box blurs: near enough round."""
    for _ in range(3):
        for axis in (0, 1):
            p = np.pad(a, [(r + 1, r) if x == axis else (0, 0) for x in (0, 1)], mode="edge")
            c = np.cumsum(p, axis=axis)
            hi = np.take(c, range(2 * r + 1, c.shape[axis]), axis=axis)
            lo = np.take(c, range(0, c.shape[axis] - 2 * r - 1), axis=axis)
            a = (hi - lo) / (2 * r + 1)
    return a


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def puff(seed):
    rng = np.random.default_rng(seed)
    y, x = np.mgrid[0:N, 0:N]
    x = (x + 0.5) / N * 2 - 1
    y = 1 - (y + 0.5) / N * 2
    x0, y0 = x, y
    x = x + fbm(rng, N, 6, 4, 0.5) * 0.030
    y = y + fbm(rng, N, 6, 4, 0.5) * 0.030
    lumps = []
    # The heap, the billows standing out of it, and the curls standing out of those.
    for _ in range(20):
        d = rng.normal(size=3)
        d /= np.linalg.norm(d)
        lumps.append((d * rng.uniform(0.16, 0.50) * np.array([1.0, 0.95, 0.6]), rng.uniform(0.22, 0.34)))
    for many, small, large, out in ((70, 0.34, 0.60, 0.80), (260, 0.30, 0.56, 0.86)):
        under = list(lumps)
        for _ in range(many):
            at, r = under[rng.integers(len(under))]
            d = rng.normal(size=3)
            d[2] = abs(d[2]) * 1.2
            d /= np.linalg.norm(d)
            lumps.append((at + d * r * out, r * rng.uniform(small, large)))
    sharp = 20.0
    heap = np.zeros((N, N))
    thick = np.zeros((N, N))
    for at, r in lumps:
        dd = (x - at[0]) ** 2 + (y - at[1]) ** 2
        up = np.sqrt(np.maximum(r * r - dd, 0.0))
        heap += np.where(dd < r * r, np.exp(sharp * (at[2] + up)), 0.0)
        thick += up
    high = np.where(heap > 0, np.log(np.maximum(heap, 1e-9)) / sharp, -0.4)
    high = blur(np.maximum(high, -0.4), 3)
    shape = high * 0.55 + blur(high, 9) * 0.45
    gy, gx = np.gradient(shape, 2.0 / N)
    nx = -gx * 0.60
    ny = gy * 0.60            # (rows run down; up is up)
    ln = np.sqrt(nx * nx + ny * ny + 1.0)
    nx, ny = nx / ln, ny / ln
    fold = np.clip(0.60 + (high - blur(high, 18)) * 3.2, 0.0, 1.0)
    fold = blur(fold, 2)
    dens = 1.0 - np.exp(-blur(thick, 12) * 0.95)
    r = np.sqrt(x0 * x0 + y0 * y0)
    rag = fbm(rng, N, 5, 4, 0.55)
    dens = dens * np.clip(0.86 + 0.42 * rag, 0.15, 1.2)
    dens = np.clip(dens, 0.0, 1.0) * (1.0 - smoothstep(0.62, 0.99, r))
    # Thin at the edges, never in the middle: one of the four was a ring with a hole in it,
    # and thrown on its own (a squid's ink, over the water) that's what it looked like.
    all_ = dens.sum()
    mx, my = (dens * x0).sum() / all_, (dens * y0).sum() / all_
    heart = 1.0 - smoothstep(0.12, 0.46, np.sqrt((x0 - mx) ** 2 + (y0 - my) ** 2) - 0.05 * rag)
    dens = np.maximum(dens, dens + (0.84 - dens) * heart)
    dens = blur(dens, 3)
    return np.dstack([nx * 0.5 + 0.5, ny * 0.5 + 0.5, fold, dens])


def main():
    sheet = np.zeros((CELL * 2, CELL * 2, 4))
    for i in range(4):
        p = puff(101 + i * 17)
        p = p.reshape(CELL, N // CELL, CELL, N // CELL, 4).mean(axis=(1, 3))
        a, b = divmod(i, 2)
        sheet[a * CELL:(a + 1) * CELL, b * CELL:(b + 1) * CELL] = p
    img = (np.clip(sheet, 0, 1) * 255 + 0.5).astype(np.uint8)
    Image.fromarray(img, "RGBA").save(OUT, optimize=True)
    print("wrote", OUT, os.path.getsize(OUT) // 1024, "KB")
    if len(sys.argv) > 1:
        # As it will look: lit from the upper left on a mid grey, whole, then going.
        rows = []
        for a in (1.0, 0.55, 0.25):
            nx, ny = sheet[..., 0] * 2 - 1, sheet[..., 1] * 2 - 1
            nz = np.sqrt(np.maximum(1 - nx * nx - ny * ny, 0.0))
            li = np.array([-0.55, 0.65, 0.52])
            d = np.clip((nx * li[0] + ny * li[1] + nz * li[2] + 0.45) / 1.45, 0, 1)
            col = 0.16 * (0.10 + 1.1 * d ** 1.4) * (0.45 + 0.75 * sheet[..., 2])
            cut = 0.36 * (1 - a)
            al = smoothstep(cut, cut + 0.42, sheet[..., 3]) * a
            bg = np.where((np.mgrid[0:CELL * 2, 0:CELL * 2].sum(axis=0) // 32) % 2, 0.30, 0.24)
            v = np.clip(col * 3.2, 0, 1) * al + bg * (1 - al)
            rows.append(v)
        out = np.concatenate(rows, axis=1)
        Image.fromarray((np.clip(out, 0, 1) ** (1 / 1.4) * 255).astype(np.uint8)).save(sys.argv[1])


if __name__ == "__main__":
    main()
