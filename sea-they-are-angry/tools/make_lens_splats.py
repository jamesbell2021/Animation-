#!/usr/bin/env python3
"""The slime that lands on the glass: art/textures/lens_splats.png, four splats in a
2 x 2 sheet (shaders/lens_slime.gdshader lights it and runs it down the glass).

    python3 tools/make_lens_splats.py

Red is how thick it lies. Beads run down from the heaviest of it: in every column, green is
how far down the one there starts from and blue how near that column is its middle.
"""
import math
import os

import numpy as np
from PIL import Image, ImageFilter

N = 256      # one splat
OUT = os.path.join(os.path.dirname(__file__), "..", "art", "textures", "lens_splats.png")
YY, XX = (np.mgrid[0:N, 0:N] + 0.5) / N


def noise(rng, n):
    """Slow wandering, n swells across, about -0.5 to 0.5."""
    a = Image.fromarray((rng.random((n + 1, n + 1)) * 255).astype("uint8")).resize((N, N), Image.BICUBIC)
    return np.asarray(a, float) / 255.0 - 0.5


def soft(a, by):
    """Out of focus: it's a hand's breadth from the lens."""
    return np.asarray(Image.fromarray((np.clip(a, 0, 1) * 255).astype("uint8")).filter(ImageFilter.GaussianBlur(by)), float) / 255.0


def splat(seed: int) -> Image.Image:
    r = np.random.default_rng(seed)
    way = r.random() * math.tau
    # Torn, not round: the same swells push it about at three sizes.
    x = XX + 0.075 * noise(r, 5) + 0.050 * noise(r, 12) + 0.02 * noise(r, 26)
    y = YY + 0.075 * noise(r, 5) + 0.050 * noise(r, 12) + 0.02 * noise(r, 26)

    def drops(rows, cut):
        f = np.zeros((N, N))
        for cx, cy, a, b in rows:
            # (Heavier below: what's on a pane hangs.)
            low = np.where(y > cy, b * 1.4, b)
            f += np.exp(-((x - cx) / a) ** 2 - ((y - cy) / low) ** 2)
        return np.clip((f - cut) / 0.35, 0, 1)

    # A few gouts of it thrown one way, each smaller than the last; drops about them; a
    # spray of small ones; and a film flung out round it all, that joins them up. (No heap
    # with arms to it, and nothing hanging in a bunch: that's a plant.)
    big, heavy = [], []
    for i in range(5):
        a, far, q = way + r.normal(0, 0.8), 0.05 + 0.055 * i + r.uniform(-0.02, 0.02), r.uniform(0.04, 0.075) * (1.15 - 0.12 * i)
        cx, cy = 0.5 + math.cos(a) * far, 0.42 + math.sin(a) * far * 0.8
        big.append((cx, cy, q * r.uniform(1.0, 1.5), q))
        heavy.append((q, cx, cy + q * 0.6))
    mid = []
    for _ in range(16):
        a, far, q = way + r.normal(0, 1.2), r.uniform(0.10, 0.36), 0.010 + 0.024 * r.random() ** 1.6
        mid.append((0.5 + math.cos(a) * far, 0.45 + math.sin(a) * far * 0.85, q * r.uniform(0.9, 1.4), q))
    fine = []
    for _ in range(60):
        a, far, q = way + r.normal(0, 1.7), r.uniform(0.06, 0.42), 0.003 + 0.007 * r.random() ** 2
        fine.append((0.5 + math.cos(a) * far, 0.47 + math.sin(a) * far * 0.9, q, q))
    film = np.exp(-(((XX - 0.5 - 0.06 * math.cos(way)) / 0.24) ** 2 + ((YY - 0.45 - 0.05 * math.sin(way)) / 0.20) ** 2))
    film = film * np.clip(0.4 + 2.2 * noise(r, 9), 0, 1) * np.clip(0.6 + 1.6 * noise(r, 20), 0, 1)
    lumps = np.clip(0.72 + 0.9 * noise(r, 9) + 0.5 * noise(r, 22), 0.25, 1.2)
    h = np.maximum.reduce([
        soft(drops(big, 0.42), 4.5) * lumps, soft(drops(mid, 0.42), 2.6) * 0.62,
        soft(drops(fine, 0.4), 1.4) * 0.45, soft(film, 3.0) * 0.62])
    side = np.minimum(np.minimum(XX, 1 - XX), np.minimum(YY, 1 - YY))
    h = h * np.clip(side / 0.06, 0, 1)

    # It runs from the three heaviest, never from two of them one above the other.
    heavy.sort(reverse=True)
    beads = []
    for _, cx, cy in heavy:
        if len(beads) < 3 and all(abs(cx - o[0]) > 0.075 for o in beads):
            beads.append((cx, cy))
    start, near = np.zeros(N), np.zeros(N)
    xs = (np.arange(N) + 0.5) / N
    for (cx, cy), wide in zip(beads, (0.030, 0.022, 0.017)):
        p = np.where(np.abs(xs - cx) < 0.075, np.exp(-((xs - cx) / wide) ** 2), 0.0)
        start = np.where(p > near, cy, start)
        near = np.maximum(near, p)
    down = [np.repeat(row[None, :], N, 0) for row in (start, near)]
    return Image.fromarray((np.clip(np.stack([h] + down, -1), 0, 1) * 255).astype("uint8"))


sheet = Image.new("RGB", (N * 2, N * 2), 0)
for i in range(4):
    sheet.paste(splat(31 + i * 7), ((i % 2) * N, (i // 2) * N))
os.makedirs(os.path.dirname(OUT), exist_ok=True)
sheet.save(OUT)
