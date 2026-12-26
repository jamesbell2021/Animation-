"""Slime thrown out of something: four gouts of it on one sheet, for shaders/gush.gdshader.

    python3 art/source/textures/build_gush.py [preview.png]

It isn't water. It comes out in one ragged sheet that holds together, and is stretched as
it goes: the thin of it opens in a few big round holes, what's round the holes draws up
into ropes, the ropes into strings and the strings into gobbets. So a gout is a skin drawn
tight round whatever's holding it out (fingers of it, thrown further than the rest), full
of holes with thick rims to them. Kept of it, for each of the four (two by two):
  R, G  which way its surface faces (0.5 is straight at you, R right, G up)
  B     how thick it is
  A     how long it holds: cut off higher and higher as it ages, the holes open out, then
        the strings part, and the gobbets are the last to go
"""
import os
import sys

import numpy as np
from PIL import Image

from build_smoke import blur, fbm, smoothstep

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "..", "..", "textures", "gush.png"))
N = 512      # a gout is made at this size
CELL = 256   # and kept at this

yy, xx = np.mgrid[0:N, 0:N]
# Across the card from -1 to 1, and up it from the foot (0) to the top (1).
X = (xx + 0.5) / N * 2.0 - 1.0
Y = 1.0 - (yy + 0.5) / N


def rope(rng, way, long, fat, bend):
    """A finger of it: how far inside it each place on the card is (1 along its middle)."""
    out = np.zeros((N, N))
    for k in range(90):
        s = k / 89.0
        r = 0.10 + long * s
        a = way + bend * s * s
        x = np.sin(a) * r * 1.15
        y = 0.12 + np.cos(a) * r * 0.86
        # Thick at the foot, drawn thin, and a gobbet on the end of it.
        w = fat * (0.20 + 0.80 * (1.0 - s) ** 1.5)
        end = fat * 0.72 * np.sqrt(max(0.0, 1.0 - ((s - 0.93) / 0.075) ** 2)) if abs(s - 0.93) < 0.075 else 0.0
        w = max(w, end)
        d2 = ((X - x) ** 2 + (2.0 * (Y - y)) ** 2) / (w * w)
        out = np.maximum(out, np.sqrt(np.clip(1.0 - d2, 0.0, 1.0)) * w)
    return out


def gout(seed):
    rng = np.random.default_rng(seed)
    # The fingers.
    count = int(rng.integers(6, 9))
    ways = np.linspace(-1.15, 1.15, count) + rng.normal(0.0, 0.10, count)
    longs = np.clip(rng.uniform(0.40, 0.92, count) * (1.0 - 0.28 * np.abs(ways)), 0.2, 0.84)
    ropes = np.zeros((N, N))
    for w, l in zip(ways, longs):
        ropes = np.maximum(ropes, rope(rng, w, l, rng.uniform(0.085, 0.15), rng.normal(0.0, 0.16)))
    # The skin between them: out to a hollow curve hung from one's tip to the next.
    a = np.arctan2(X / 1.15, (Y - 0.12) / 0.86)
    r = np.hypot(X / 1.15, (Y - 0.12) / 0.86)
    ends = np.interp(a, ways, longs)
    gap = np.interp(a, ways, np.arange(count))
    sag = np.sin(np.pi * (gap - np.floor(gap)))
    reach = 0.10 + ends * (0.86 - 0.46 * sag)
    reach *= smoothstep(1.62, 1.18, np.abs(a))
    inside = np.clip((reach - r) / 0.09, 0.0, 1.0)
    # The holes in it: round, bigger the further out, kept clear of one another.
    holes = np.full((N, N), 9.0)
    kept = []
    for _ in range(900):
        ha, hr = rng.uniform(-1.2, 1.2), rng.uniform(0.17, 0.80)
        size = 0.030 + 0.125 * hr * rng.uniform(0.45, 1.0)
        hx, hy = np.sin(ha) * hr * 1.15, 0.12 + np.cos(ha) * hr * 0.86
        if any(np.hypot(hx - q[0], (hy - q[1]) * 2.0) < (size + q[2]) * 1.12 for q in kept):
            continue
        kept.append((hx, hy, size))
        # (Stretched the way it's going.)
        c, s = np.cos(ha), np.sin(ha)
        dx, dy = X - hx, (Y - hy) * 2.0
        u, v = dx * c - dy * s, dx * s + dy * c
        long = rng.uniform(1.0, 1.5)
        holes = np.minimum(holes, np.sqrt(u * u + (v / long) ** 2) / size)
        if len(kept) > 34:
            break
    wob = fbm(rng, N, 9, 2, 0.5)
    open_ = holes + 0.16 * wob
    # Thin where a hole's about to be; and the rim of a hole is a rope of it.
    skin = inside * (0.016 + 0.030 * smoothstep(1.0, 1.9, open_) + 0.040 * np.exp(-((open_ - 1.18) / 0.20) ** 2))
    skin *= smoothstep(0.90, 1.10, open_)
    edge = np.exp(-((reach - r - 0.03) / 0.022) ** 2) * inside * smoothstep(0.9, 1.1, open_)
    skin += 0.030 * edge
    high = np.maximum(skin, ropes * 0.62)
    # Gobbets gone on ahead of it.
    drops = np.zeros((N, N))
    for _ in range(20):
        w = float(rng.choice(ways)) + rng.normal(0.0, 0.16)
        v = rng.uniform(0.55, 1.0)
        gx, gy = np.sin(w) * v * 0.95, 0.12 + np.cos(w) * v * 0.80
        big = 0.012 + 0.040 * rng.power(0.6)
        c, s = np.cos(w), np.sin(w)
        dx, dy = X - gx, (Y - gy) * 2.0
        u, q = dx * c - dy * s, (dx * s + dy * c) / rng.uniform(1.0, 1.9)
        drops = np.maximum(drops, np.sqrt(np.clip(1.0 - (u * u + q * q) / (big * big), 0.0, 1.0)) * big)
    high = np.maximum(high, drops)
    # Drawn smooth: it's got a skin on it.
    full = high > 0.004
    soft = 0.40 * blur(high, 2) + 0.60 * blur(high, 6)
    high = np.where(full, 0.5 * high + 0.62 * soft, 0.0)
    high = blur(high, 1)
    # The thinner it is the sooner it goes, and the foot of it with the rest.
    holds = 0.10 + 0.34 * smoothstep(1.0, 1.7, open_) + 0.30 * smoothstep(0.018, 0.060, ropes * 0.62)
    holds = np.maximum(holds, 0.40 * np.exp(-((open_ - 1.18) / 0.22) ** 2) + 0.16)
    holds = np.where(drops > 0.002, 1.0, np.maximum(holds, 0.98 * smoothstep(0.030, 0.052, ropes * 0.62) * smoothstep(0.34, 0.5, r)))
    holds += 0.10 * wob
    holds *= smoothstep(0.002, 0.010, high)
    rim = smoothstep(1.0, 0.94, np.abs(X)) * smoothstep(0.0, 0.03, Y) * smoothstep(1.0, 0.96, Y)
    sy, sx = np.gradient(high, 2.0 / N)
    nx, ny = -sx * 1.5, sy * 1.5
    ln = np.sqrt(nx * nx + ny * ny + 1.0)
    return np.dstack([nx / ln * 0.5 + 0.5, ny / ln * 0.5 + 0.5, np.clip(high / 0.11, 0.0, 1.0), np.clip(blur(holds, 1), 0.0, 1.0) * rim])


def main():
    sheet = np.zeros((CELL * 2, CELL * 2, 4))
    for i in range(4):
        p = gout(5 + i * 11)
        p = p.reshape(CELL, N // CELL, CELL, N // CELL, 4).mean(axis=(1, 3))
        a, b = divmod(i, 2)
        sheet[a * CELL:(a + 1) * CELL, b * CELL:(b + 1) * CELL] = p
    img = (np.clip(sheet, 0, 1) * 255 + 0.5).astype(np.uint8)
    Image.fromarray(img, "RGBA").save(OUT, optimize=True)
    print("wrote", OUT, os.path.getsize(OUT) // 1024, "KB")
    if len(sys.argv) > 1:
        # As it ages: whole, torn, strings, gobbets; lit from up and to the left, and wet.
        rows = []
        for cut in (0.05, 0.28, 0.46, 0.68):
            nx, ny = sheet[..., 0] * 2 - 1, sheet[..., 1] * 2 - 1
            nz = np.sqrt(np.maximum(1 - nx * nx - ny * ny, 0.02))
            d = np.clip(-0.45 * nx + 0.6 * ny + 0.66 * nz, 0, 1)
            shine = np.clip(-0.27 * nx + 0.36 * ny + 0.89 * nz, 0, 1) ** 70
            al = smoothstep(cut, cut + 0.10, sheet[..., 3])[..., None]
            col = np.array([0.34, 0.44, 0.12]) * (0.25 + 0.95 * d[..., None]) * (1.3 - 0.75 * sheet[..., 2:3]) + shine[..., None] * 0.6
            rows.append(col * al + np.array([0.07, 0.08, 0.11]) * (1 - al))
        Image.fromarray((np.clip(np.hstack(rows), 0, 1) * 255).astype(np.uint8)).save(sys.argv[1])


if __name__ == "__main__":
    main()
