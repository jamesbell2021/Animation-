"""White water: four bursts of it on one sheet, for shaders/white_water.gdshader.

    python3 art/source/textures/build_whitewater.py [preview.png]

Each is thrown the way a splash is: some thousands of gouts and drops flung up off the sea
from along a line, every one caught as the short streak it makes in the air, piled on one
another. Where they lie thick it's solid white, and at the edges it's strings and single
drops. Kept of it, for each of the four (two by two on the sheet):
  R, G  which way its surface faces (0.5 is straight at you, R right, G up)
  B     how deep in a fold it is (dark between the gouts)
  A     how thick it is there: cut off higher and higher as it ages, it tears into strings,
        and the strings into drops
"""
import os
import sys

import numpy as np
from PIL import Image

from build_smoke import blur, fbm, smoothstep

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "..", "..", "textures", "whitewater.png"))
N = 512      # a burst is made at this size
CELL = 256   # and kept at this


def splat(into, x, y, r, w):
    """A soft round blob, r pixels across the middle of it, at each place."""
    for k in range(len(x)):
        rad = r[k]
        reach = int(rad * 2) + 1
        cx, cy = x[k], y[k]
        x0, x1 = max(int(cx) - reach, 0), min(int(cx) + reach + 1, N)
        y0, y1 = max(int(cy) - reach, 0), min(int(cy) + reach + 1, N)
        if x0 >= x1 or y0 >= y1:
            continue
        gy, gx = np.mgrid[y0:y1, x0:x1]
        d = ((gx + 0.5 - cx) ** 2 + (gy + 0.5 - cy) ** 2) / (rad * rad)
        into[y0:y1, x0:x1] += w[k] * np.exp(-d * 1.4)


def burst(seed):
    rng = np.random.default_rng(seed)
    thick = np.zeros((N, N))
    # Tongues of it, each with its own way to go, and the drops off the end of each.
    tongues = 26
    for t in range(tongues):
        foot = rng.normal(0.0, 0.17)
        lean = foot * 1.5 + rng.normal(0.0, 0.16)
        high = rng.uniform(0.7, 1.74) * (1.0 - 0.8 * min(abs(lean), 0.8))
        fat = rng.uniform(0.5, 1.2)
        for _ in range(int(230 * fat)):
            # How far along the tongue it has got: most are still low down.
            v = high * rng.power(1.35)
            u = lean * v + foot + rng.normal(0.0, 0.028 + 0.05 * v) * fat
            fall = 0.30 * (v / high) ** 3 * high * rng.uniform(0.0, 0.35)
            px = (u * 0.5 + 0.5) * N
            py = (1.0 - (v - fall) * 0.55 - 0.045) * N
            big = (0.9 + 5.2 * rng.power(0.45)) * fat * (1.2 - 0.80 * v / high)
            # Its streak: along the way it's going.
            n = rng.integers(3, 8)
            dx, dy = lean * 0.5, -0.55
            ln = np.hypot(dx, dy)
            s = np.arange(n) * big * 0.75
            splat(thick, px + dx / ln * s, py + dy / ln * s, np.maximum(big * np.linspace(1.0, 0.35, n), 0.9), np.full(n, rng.uniform(0.25, 0.8)))
    # Spray flung clear of it.
    m = 1500
    a = rng.normal(0.0, 0.55, m)
    v = rng.uniform(0.25, 1.72, m) * np.cos(np.clip(a, -1.3, 1.3))
    px = (np.sin(a) * v * 0.62 * 0.5 + 0.5) * N
    py = (1.0 - v * 0.55 - 0.03) * N
    splat(thick, px, py, 0.7 + 1.7 * rng.power(0.5, m), rng.uniform(0.25, 1.0, m))
    # The film between the tongues, full of holes.
    y, x = np.mgrid[0:N, 0:N]
    u = (x + 0.5) / N * 2 - 1
    v = (1.0 - (y + 0.5) / N) / 0.55
    veil = np.exp(-(u / (0.24 + 0.24 * v)) ** 2) * (1.0 - smoothstep(0.35, 1.3, v))
    veil *= np.clip(0.55 + 1.5 * fbm(rng, N, 7, 5, 0.6), 0.0, 1.4)
    thick += veil * 0.7
    # Stringy, the way it's thrown: fine along it, finer across it.
    grain = fbm(rng, N, 40, 4, 0.7)
    drawn = sum(np.roll(grain, k * 3, axis=0) for k in range(-4, 5)) / 9.0
    thick *= np.clip(1.0 + 2.6 * drawn + 0.55 * grain, 0.12, 2.4)
    soft = thick
    dens = 1.0 - np.exp(-soft * 0.46)
    # Its foot is in the sea, and none of it touches the sides.
    dens *= smoothstep(0.0, 0.05, (N - y) / N) * (1.0 - smoothstep(0.86, 1.0, np.abs(u))) * smoothstep(0.0, 0.05, y / N)
    high = blur(dens, 1) * 0.5 + blur(dens, 3) * 0.5 + blur(dens, 9) * 0.6
    gy, gx = np.gradient(high, 2.0 / N)
    nx, ny = -gx * 0.16, gy * 0.16
    ln = np.sqrt(nx * nx + ny * ny + 1.0)
    fold = np.clip(0.58 + (dens - blur(dens, 9)) * 1.15, 0.0, 1.0)
    return np.dstack([nx / ln * 0.5 + 0.5, ny / ln * 0.5 + 0.5, fold, dens])


def main():
    sheet = np.zeros((CELL * 2, CELL * 2, 4))
    for i in range(4):
        p = burst(311 + i * 13)
        p = p.reshape(CELL, N // CELL, CELL, N // CELL, 4).mean(axis=(1, 3))
        a, b = divmod(i, 2)
        sheet[a * CELL:(a + 1) * CELL, b * CELL:(b + 1) * CELL] = p
    img = (np.clip(sheet, 0, 1) * 255 + 0.5).astype(np.uint8)
    Image.fromarray(img, "RGBA").save(OUT, optimize=True)
    print("wrote", OUT, os.path.getsize(OUT) // 1024, "KB")
    if len(sys.argv) > 1:
        # As it will look: moonlit on dark water, at four ages.
        rows = []
        for age in (0.05, 0.3, 0.55, 0.8):
            nx, ny = sheet[..., 0] * 2 - 1, sheet[..., 1] * 2 - 1
            nz = np.sqrt(np.maximum(1 - nx * nx - ny * ny, 0.0))
            li = np.array([-0.5, 0.75, 0.43])
            d = np.clip((nx * li[0] + ny * li[1] + nz * li[2] + 1.0) / 2.0, 0, 1)
            cut = 0.05 + 0.75 * age ** 1.25
            al = smoothstep(cut, cut + 0.24, sheet[..., 3]) * (1.0 - age * 0.35)
            col = (0.35 + 0.65 * d) * (0.55 + 0.6 * sheet[..., 2])
            v = np.clip(col, 0, 1) * al + 0.12 * (1 - al)
            rows.append(np.dstack([v * 0.86, v * 0.95, v]))
        out = np.hstack(rows)
        Image.fromarray((np.clip(out, 0, 1) ** 0.8 * 255).astype(np.uint8)).save(sys.argv[1])


if __name__ == "__main__":
    main()
