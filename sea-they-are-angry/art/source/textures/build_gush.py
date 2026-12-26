"""Slime in the air: four gobs of it on one sheet, for shaders/gush.gdshader.

    python3 art/source/textures/build_gush.py [preview.png]

Each is a string of soft masses run together, heavy at the front, trailing thinner behind,
with what's come off it keeping it company. What's kept isn't its outline but how much of
it there is everywhere: cut that off low and it's one torn sheet; cut it off higher, as it
flies, and holes open in it, the necks between one mass and the next draw thin and part,
and it's gobbets. (Kept for each of the four, two by two on the sheet.)
  R, G  which way there's less of it (0.5: neither), so its edge can be rounded wherever
        it's cut (R right, G up)
  B     clots and bubbles in it
  A     how much of it there is
Nothing in it starts from a foot. Whatever does looks like something growing: a fan of
fingers was a splash by itself, and ten at once were a hedge.
"""
import os
import sys

import numpy as np
from PIL import Image

from build_smoke import blur, fbm, smoothstep

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "..", "..", "textures", "gush.png"))
N = 512      # a gob is made at this size
CELL = 256   # and kept at this
SLOPE = 5.0  # what a full R or G stands for (of A, over half a card's width)

yy, xx = np.mgrid[0:N, 0:N]
# Across the card from -1 to 1, and up it, the way it's going, from -1 to 1.
X = (xx + 0.5) / N * 2.0 - 1.0
Y = 1.0 - (yy + 0.5) / N * 2.0


def gob(seed):
    rng = np.random.default_rng(seed)
    # (Drawn about, so that no part of it's a ball.)
    wx = X + 0.13 * fbm(rng, N, 4, 3, 0.55) + 0.05 * fbm(rng, N, 11, 2, 0.5)
    wy = Y + 0.13 * fbm(rng, N, 4, 3, 0.55) + 0.05 * fbm(rng, N, 11, 2, 0.5)
    much = np.zeros((N, N))

    def mass(x, y, r, long, lean, full):
        nonlocal much
        c, s = np.cos(lean), np.sin(lean)
        dx, dy = wx - x, wy - y
        u, v = dx * c - dy * s, dx * s + dy * c
        much = much + full * np.exp(-(u * u + (v / long) ** 2) / (r * r))

    # Its spine: from behind to the front, not straight, and what it's strung with.
    way = rng.normal(0.0, 0.22)
    bend = rng.normal(0.0, 0.30)
    n = 13
    for k in range(n):
        s = k / (n - 1.0)
        y = -0.68 + 1.26 * s + rng.normal(0.0, 0.05)
        x = way * (s - 0.5) + bend * (s - 0.5) ** 2 + rng.normal(0.0, 0.06 + 0.13 * s)
        mass(x, y, 0.045 + 0.095 * s ** 1.3 * rng.uniform(0.6, 1.35), rng.uniform(1.2, 2.6), way * 0.6 + rng.normal(0.0, 0.45), rng.uniform(0.6, 1.1))
    # Arms of it thrown to the sides.
    for _ in range(int(rng.integers(5, 9))):
        s = rng.uniform(0.35, 0.95)
        side = rng.choice([-1.0, 1.0])
        x0, y0 = way * (s - 0.5), -0.66 + 1.22 * s
        for q in range(1, 4):
            mass(x0 + side * 0.14 * q + rng.normal(0.0, 0.03), y0 + rng.uniform(-0.08, 0.12) * q, (0.090 - 0.016 * q) * rng.uniform(0.7, 1.25), rng.uniform(1.0, 1.8), side * 0.9 + rng.normal(0.0, 0.3), rng.uniform(0.65, 1.0))
    # And off by themselves.
    for _ in range(18):
        a = rng.uniform(0.0, 2.0 * np.pi)
        d = rng.uniform(0.35, 0.86)
        mass(np.cos(a) * d * 0.95, np.sin(a) * d + 0.05, 0.016 + 0.045 * rng.power(0.5), rng.uniform(1.0, 2.0), rng.normal(0.0, 0.4), rng.uniform(0.7, 1.2))
    much = 1.0 - np.exp(-1.15 * much)
    # Where it's thin it goes in round holes, longer than they're wide.
    f = fbm(rng, N, 9, 2, 0.45)
    f = np.array(Image.fromarray(f.astype(np.float32)).resize((N, int(N * 1.5)), Image.BICUBIC))[:N]
    holes = smoothstep(0.10, 0.62, f)
    much = np.clip(much - 0.55 * holes * (1.0 - much) - 0.20 * holes, 0.0, 1.0)
    much *= smoothstep(1.0, 0.86, np.abs(X)) * smoothstep(1.0, 0.86, np.abs(Y))
    much = blur(much, 2)
    gy, gx = np.gradient(much, 2.0 / N)
    clots = np.clip(0.5 + 0.9 * fbm(rng, N, 16, 3, 0.6), 0.0, 1.0)
    return np.dstack([np.clip(-gx / SLOPE, -1, 1) * 0.5 + 0.5, np.clip(gy / SLOPE, -1, 1) * 0.5 + 0.5, clots, much])


def main():
    sheet = np.zeros((CELL * 2, CELL * 2, 4))
    for i in range(4):
        p = gob(17 + i * 5)
        p = p.reshape(CELL, N // CELL, CELL, N // CELL, 4).mean(axis=(1, 3))
        a, b = divmod(i, 2)
        sheet[a * CELL:(a + 1) * CELL, b * CELL:(b + 1) * CELL] = p
    img = (np.clip(sheet, 0, 1) * 255 + 0.5).astype(np.uint8)
    Image.fromarray(img, "RGBA").save(OUT, optimize=True)
    print("wrote", OUT, os.path.getsize(OUT) // 1024, "KB")
    if len(sys.argv) > 1:
        # As it ages; lit from up and to the left, and wet.
        rows = []
        for cut in (0.16, 0.34, 0.52, 0.72):
            t = np.clip(sheet[..., 3] - cut, 0.0, 1.0)
            high = np.sqrt(t)
            gx, gy = (sheet[..., 0] * 2 - 1) * SLOPE, (sheet[..., 1] * 2 - 1) * SLOPE
            nx, ny = gx * 0.11 / np.maximum(high, 0.06), gy * 0.11 / np.maximum(high, 0.06)
            ln = np.sqrt(nx * nx + ny * ny + 1.0)
            nx, ny, nz = nx / ln, ny / ln, 1.0 / ln
            d = np.clip(-0.45 * nx + 0.6 * ny + 0.66 * nz, 0, 1)
            shine = np.clip(-0.27 * nx + 0.36 * ny + 0.89 * nz, 0, 1) ** 90
            al = (smoothstep(0.0, 0.03, t) * (0.55 + 0.45 * smoothstep(0.02, 0.3, t)))[..., None]
            col = np.array([0.22, 0.30, 0.09]) * (0.25 + 0.95 * d[..., None]) * (1.5 - 1.1 * smoothstep(0.0, 0.5, t)[..., None]) * (0.75 + 0.5 * sheet[..., 2:3]) + shine[..., None] * 0.75
            rows.append(col * al + np.array([0.10, 0.11, 0.14]) * (1 - al))
        Image.fromarray((np.clip(np.hstack(rows), 0, 1) * 255).astype(np.uint8)).save(sys.argv[1])


if __name__ == "__main__":
    main()
