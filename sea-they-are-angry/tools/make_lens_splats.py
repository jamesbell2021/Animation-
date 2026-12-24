#!/usr/bin/env python3
"""The slime that lands on the glass: art/textures/lens_splats.png, four splats in a
2 x 2 sheet, grey for how thick it lies (shaders/lens_slime.gdshader lights it).

    python3 tools/make_lens_splats.py
"""
import math
import os
import random

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

N = 256      # one splat
K = 4        # drawn this much bigger, then brought down
OUT = os.path.join(os.path.dirname(__file__), "..", "art", "textures", "lens_splats.png")


def splat(seed: int) -> Image.Image:
    r = random.Random(seed)
    s = N * K
    c = s / 2
    img = Image.new("L", (s, s), 0)
    d = ImageDraw.Draw(img)

    def blob(x, y, b, squash=1.0):
        d.ellipse((x - b, y - b * squash, x + b, y + b * squash), fill=255)

    # The way it was going when it hit: most of what's thrown out is that way.
    way = r.uniform(0, math.tau)
    # The middle: a few rounds run together, off centre.
    base = r.uniform(0.12, 0.15) * s
    for _ in range(r.randint(5, 8)):
        a, off = r.uniform(0, math.tau), base * r.uniform(0.1, 0.95)
        blob(c + math.cos(a) * off, c + math.sin(a) * off, base * r.uniform(0.35, 0.8), r.uniform(0.7, 1.0))
    # Tongues out of it, bent, thick at the root, most of them short.
    for _ in range(r.randint(11, 15)):
        a = way + r.gauss(0, 1.5)
        far = base * (1.2 + abs(r.gauss(0, 0.95)) * (1.0 if math.cos(a - way) > 0 else 0.5))
        far = min(far, s * 0.44)
        w = base * r.uniform(0.12, 0.34)
        bend = r.uniform(-0.35, 0.35)
        for j in range(61):
            t = j / 60
            rad = base * 0.4 + (far - base * 0.4) * t
            aa = a + bend * t * t
            blob(c + math.cos(aa) * rad, c + math.sin(aa) * rad, w * (1.0 - 0.72 * t ** 0.7))
        aa = a + bend
        if r.random() < 0.7:
            blob(c + math.cos(aa) * far, c + math.sin(aa) * far, w * r.uniform(0.4, 0.75))
        rad = far
        for _ in range(r.randint(0, 3)):
            rad += base * r.uniform(0.15, 0.45)
            if rad < s * 0.47:
                aa += r.gauss(0, 0.06)
                blob(c + math.cos(aa) * rad, c + math.sin(aa) * rad, w * r.uniform(0.12, 0.45), r.uniform(0.7, 1.3))
    # Specks.
    for _ in range(r.randint(10, 18)):
        a, rad = way + r.gauss(0, 1.3), base * r.uniform(1.3, 3.2)
        if rad < s * 0.47:
            blob(c + math.cos(a) * rad, c + math.sin(a) * rad, base * r.uniform(0.03, 0.12))
    # Wet: where two parts meet they web together (blur it, then take the edge again).
    soft = np.asarray(img.filter(ImageFilter.GaussianBlur(s * 0.011)), float) / 255.0
    keep = np.asarray(img, float) / 255.0
    shape = np.maximum(np.clip((soft - 0.42) * 9.0, 0, 1), keep * 0.8)
    shape = Image.fromarray((shape * 255).astype("uint8")).resize((N, N), Image.LANCZOS)
    f = np.asarray(shape, float) / 255.0
    near = np.asarray(shape.filter(ImageFilter.GaussianBlur(2.5)), float) / 255.0
    wide = np.asarray(shape.filter(ImageFilter.GaussianBlur(10)), float) / 255.0
    rng = np.random.default_rng(seed)
    lumps = Image.fromarray((rng.random((9, 9)) * 255).astype("uint8")).resize((N, N), Image.BICUBIC)
    lumps = np.asarray(lumps, float) / 255.0
    # Thin at the edges, thickest where there's most of it.
    h = near * (0.38 + 0.42 * wide * wide + 0.2 * lumps * wide) * np.clip(f * 1.6, 0, 1) ** 0.5
    h[:2, :] = h[-2:, :] = 0
    h[:, :2] = h[:, -2:] = 0
    return Image.fromarray((np.clip(h, 0, 1) * 255).astype("uint8"))


sheet = Image.new("L", (N * 2, N * 2), 0)
for i in range(4):
    sheet.paste(splat(31 + i * 7), ((i % 2) * N, (i // 2) * N))
os.makedirs(os.path.dirname(OUT), exist_ok=True)
sheet.save(OUT)
