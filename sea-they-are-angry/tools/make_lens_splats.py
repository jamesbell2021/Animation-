#!/usr/bin/env python3
"""The slime that lands on the glass: art/textures/lens_splats.png, four splats in a
2 x 2 sheet, grey for how thick it lies (shaders/lens_slime.gdshader lights it).

    python3 tools/make_lens_splats.py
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


def splat(seed: int) -> Image.Image:
    r = np.random.default_rng(seed)
    drops = []
    # The heap of it: lopsided, wider than it's high and heavier below; gouts of the same
    # beside it, that neck into it where they're near; and drops, most of them the way it
    # was going. (Nothing stands out of it like an arm: a star of them with a run down from
    # the middle is a palm tree.)
    way = r.random() * math.tau
    for _ in range(7):
        a, far, q = r.random() * math.tau, r.uniform(0.02, 0.13), r.uniform(0.06, 0.11)
        drops.append((0.5 + math.cos(a) * far * 1.2, 0.5 + math.sin(a) * far * 0.75, q * r.uniform(1.0, 1.3), q * r.uniform(0.75, 1.0)))
    for _ in range(9):
        a, far, q = way + r.normal(0, 1.1), r.uniform(0.18, 0.32), 0.022 + 0.045 * r.random() ** 1.5
        drops.append((0.5 + math.cos(a) * far, 0.5 + math.sin(a) * far, q * r.uniform(0.9, 1.3), q))
    for _ in range(16):
        a, far, q = way + r.normal(0, 1.6), r.uniform(0.22, 0.42), 0.007 + 0.016 * r.random() ** 2.0
        drops.append((0.5 + math.cos(a) * far, 0.5 + math.sin(a) * far, q, q))
    x, y = XX + 0.05 * noise(r, 5), YY + 0.05 * noise(r, 5)
    f = np.zeros((N, N))
    for cx, cy, a, b in drops:
        f += np.exp(-((x - cx) / a) ** 2 - ((y - cy) / b) ** 2)
    shape = Image.fromarray((np.clip((f - 0.44) / 0.12, 0, 1) * 255).astype("uint8"))
    near = np.asarray(shape.filter(ImageFilter.GaussianBlur(2.5)), float) / 255.0
    wide = np.asarray(shape.filter(ImageFilter.GaussianBlur(10)), float) / 255.0
    lumps = noise(r, 8) + 0.5
    # Thin at the edges, thickest where there's most of it.
    h = near * (0.38 + 0.42 * wide * wide + 0.2 * lumps * wide) * np.clip(np.asarray(shape, float) / 160.0, 0, 1) ** 0.5
    side = np.minimum(np.minimum(XX, 1 - XX), np.minimum(YY, 1 - YY))
    h *= np.clip(side / 0.03, 0, 1)
    return Image.fromarray((np.clip(h, 0, 1) * 255).astype("uint8"))


sheet = Image.new("L", (N * 2, N * 2), 0)
for i in range(4):
    sheet.paste(splat(31 + i * 7), ((i % 2) * N, (i // 2) * N))
os.makedirs(os.path.dirname(OUT), exist_ok=True)
sheet.save(OUT)
