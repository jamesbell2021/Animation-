"""What a creature leaves on the stones: a sheet of eight shapes, four across and two down.

    python3 art/source/textures/build_slime.py art/textures

    0-3  pools, with lobes and drops round them
    4-5  smears, thrown along +v
    6-7  spatter

red, green   the way its surface faces (a normal's x and y; it stands up off the ground,
             round at the edge like anything thick)
blue         how clotted it is
alpha        how far in from its edge: 0.5 is the edge, more is inside. shaders/slime.gdshader
             moves that line outward as a pool spreads.
"""
import os
import sys

import numpy as np
from PIL import Image

N = 256
REACH = 0.16          # what alpha measures out from the edge, in widths of a shape
OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", "..", "textures")
YY, XX = (np.mgrid[0:N, 0:N] + 0.5) / N


def fbm(seed, beta=2.0, lo=2.0, hi=64.0):
    r = np.random.default_rng(seed)
    f = np.fft.fftfreq(N) * N
    fx, fy = np.meshgrid(f, f)
    k = np.sqrt(fx * fx + fy * fy)
    k[0, 0] = 1.0
    amp = np.where((k < lo) | (k > hi), 0.0, k ** (-beta / 2.0))
    out = np.real(np.fft.ifft2(np.fft.fft2(r.standard_normal((N, N))) * amp))
    return out / (np.abs(out).max() + 1e-9)


def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b * (1 - h) + a * h - k * h * (1 - h)


def drop(x, y, r, sx=1.0, sy=1.0, seed=None):
    """How far outside a round drop each point is (less than nothing: inside)."""
    w = 0 if seed is None else fbm(seed, 2.2, 2, 20) * r * 0.55
    return np.sqrt(((XX - x) / sx) ** 2 + ((YY - y) / sy) ** 2) - r + w


def finish(d, seed):
    inside = np.maximum(-d, 0)
    # Round at the edge, nearly flat on top, and never quite level.
    rim = np.clip(inside / 0.030, 0, 1)
    h = np.sqrt(1 - (1 - rim) ** 2) * (0.75 + 0.35 * fbm(seed + 50, 2.6, 2, 12))
    h += 0.035 * fbm(seed + 51, 2.2, 6, 26) * rim
    # Bubbles standing in it, and the pits where they've burst.
    r = np.random.default_rng(seed + 52)
    for _ in range(22):
        x, y, q = r.random(), r.random(), r.uniform(0.004, 0.013)
        b = np.sqrt((XX - x) ** 2 + (YY - y) ** 2) / q
        up = 0.24 if r.random() < 0.7 else -0.2
        h += np.where(b < 1, np.sqrt(np.maximum(0, 1 - b * b)) * up, 0) * (inside > 0.02)
    clot = np.clip(0.5 + 0.75 * fbm(seed + 53, 1.9, 3, 40) + 0.25 * fbm(seed + 54, 1.2, 12, 64), 0, 1)
    gy, gx = np.gradient(h, 1.0 / N)
    k = 0.055
    nx, ny, nz = -gx * k, gy * k, np.ones_like(h)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    a = np.clip(0.5 - d / (2 * REACH), 0, 1)
    # Nothing on the shape's own border, whatever the drops did.
    side = np.minimum(np.minimum(XX, 1 - XX), np.minimum(YY, 1 - YY))
    a = np.minimum(a, np.clip(side / 0.03, 0, 1))
    return np.stack([nx / ln * 0.5 + 0.5, ny / ln * 0.5 + 0.5, clot, a], -1)


def pool(seed):
    r = np.random.default_rng(seed)
    d = drop(0.5, 0.5, 0.15, seed=seed)
    for _ in range(9):
        a, out = r.random() * 2 * np.pi, r.uniform(0.09, 0.20)
        d = smin(d, drop(0.5 + np.cos(a) * out, 0.5 + np.sin(a) * out, r.uniform(0.035, 0.085), seed=int(r.integers(1e6))), 0.05)
    # Arms it has run out along the joints, and what splashed clear.
    for _ in range(7):
        a = r.random() * 2 * np.pi
        far, bend = r.uniform(0.27, 0.40), r.uniform(-0.5, 0.5)
        for i in range(14):
            t = i / 13.0
            out = 0.16 + (far - 0.16) * t
            q = 0.024 * (1 - t) + 0.004 + (0.010 if i == 13 else 0.0)
            d = smin(d, drop(0.5 + np.cos(a + bend * t) * out, 0.5 + np.sin(a + bend * t) * out, q), 0.012)
    for _ in range(46):
        a, out = r.random() * 2 * np.pi, 0.25 + 0.21 * r.random() ** 0.8
        d = smin(d, drop(0.5 + np.cos(a) * out, 0.5 + np.sin(a) * out, 0.004 + 0.017 * r.random() ** 3), 0.008)
    return finish(d + 0.006 * fbm(seed + 9, 1.8, 5, 40), seed)


def smear(seed):
    r = np.random.default_rng(seed)
    d = np.full((N, N), 9.0)
    # Fat where it hit, drawn out into fingers, broken into drops at the end.
    for i in range(7):
        t = i / 6.0
        d = smin(d, drop(0.5 + r.normal(0, 0.07), 0.13 + 0.20 * t, 0.17 - 0.05 * t, 1.0, 0.6, seed=int(r.integers(1e6))), 0.05)
    for j in range(8):
        x, reach = 0.20 + 0.60 * (j + r.random()) / 8.0, r.uniform(0.40, 0.88)
        fat = r.uniform(0.030, 0.060)
        for i in range(30):
            t = i / 29.0
            q = fat * (1 - 0.86 * t) + (0.012 if i == 29 else 0.0)
            d = smin(d, drop(x + 0.03 * np.sin(4 * t + x * 9), 0.24 + (reach - 0.24) * t, q, 1.0, 0.8), 0.014)
    for _ in range(44):
        y = 0.30 + 0.64 * r.random() ** 0.7
        d = smin(d, drop(r.uniform(0.08, 0.92), y, 0.006 + 0.022 * r.random() ** 2.5, 1.0, 0.55), 0.008)
    return finish(d + 0.007 * fbm(seed + 9, 1.8, 5, 40), seed)


def spatter(seed):
    r = np.random.default_rng(seed)
    d = np.full((N, N), 9.0)
    for _ in range(110):
        a, out = r.random() * 2 * np.pi, 0.42 * r.random() ** 0.62
        d = smin(d, drop(0.5 + np.cos(a) * out, 0.5 + np.sin(a) * out, 0.005 + 0.036 * r.random() ** 3.4), 0.010)
    return finish(d + 0.004 * fbm(seed + 9, 1.8, 5, 40), seed)


if __name__ == "__main__":
    cells = [pool(11), pool(23), pool(37), pool(59), smear(71), smear(83), spatter(97), spatter(103)]
    sheet = np.concatenate([np.concatenate(cells[:4], 1), np.concatenate(cells[4:], 1)], 0)
    Image.fromarray((np.clip(sheet, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(os.path.join(OUT, "slime.png"), optimize=True)
    print("WROTE", os.path.join(OUT, "slime.png"), sheet.shape)
