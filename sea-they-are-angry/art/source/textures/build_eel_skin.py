"""The Eel's skin, for the long body the game draws through its coils (shaders/eel_body.gdshader;
its head is a model of its own, with the same colours).

    python3 art/source/textures/build_eel_skin.py art/textures

u runs round the body (0.25 the back, 0.75 the belly) and v along it. Tiles both ways.
"""
import os
import sys

import numpy as np
from PIL import Image

N = 1024
OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", "..", "textures")
V, U = (np.mgrid[0:N, 0:N] + 0.5) / N
F = np.fft.fftfreq(N) * N
FX, FY = np.meshgrid(F, F)


def fbm(seed, beta=2.0, lo=2.0, hi=400.0, sx=1.0, sy=1.0):
    """Noise that tiles, about 0..1. sx, sy over 1 draw it out along u, along v."""
    r = np.random.default_rng(seed)
    k = np.hypot(FX * sx, FY * sy)
    k[0, 0] = 1.0
    amp = np.where((k < lo) | (k > hi), 0.0, k ** (-beta / 2.0))
    out = np.real(np.fft.ifft2(np.fft.fft2(r.standard_normal((N, N))) * amp))
    return np.clip(0.5 + out / (out.std() * 5.0), 0, 1)


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def blur(a, r):
    g = np.exp(-2.0 * (np.pi * r / N) ** 2 * (FX ** 2 + FY ** 2))
    return np.real(np.fft.ifft2(np.fft.fft2(a) * g))


def sample(a, u, v):
    x, y = (u % 1.0) * N - 0.5, (v % 1.0) * N - 0.5
    i, j = np.floor(x).astype(int), np.floor(y).astype(int)
    fx, fy = x - i, y - j
    p = lambda jj, ii: a[jj % N, ii % N]
    return (p(j, i) * (1 - fx) + p(j, i + 1) * fx) * (1 - fy) + (p(j + 1, i) * (1 - fx) + p(j + 1, i + 1) * fx) * fy


def cells(count, seed, bend=0.0):
    """How far from the border between the two nearest of `count` scattered points, tiling."""
    r = np.random.default_rng(seed)
    p = r.random((count, 2))
    u = U + bend * (fbm(seed + 1, 2.4, 2, 40) - 0.5)
    v = V + bend * (fbm(seed + 2, 2.4, 2, 40) - 0.5)
    a = np.full((N, N), 9.0)
    b = a.copy()
    for x, y in p:
        d = np.hypot((u - x + 0.5) % 1.0 - 0.5, (v - y + 0.5) % 1.0 - 0.5)
        b = np.where(d < a, a, np.minimum(b, d))
        a = np.minimum(a, d)
    return b - a


def over(col, c, k):
    k = np.clip(k, 0, 1)[..., None]
    return col * (1 - k) + np.asarray(c) * k


back = np.sin(U * 2 * np.pi)            # 1 on the spine, -1 under the belly
warp = fbm(3, 2.4, 2, 30) - 0.5

# ---- how it stands up: folds across the body, muscle under it, pores, scratches
folds = 1.0 - np.abs(fbm(11, 1.6, 3, 15, 1.0, 0.22) * 2 - 1) * 2.4
folds = np.clip(folds, 0, 1) ** 2.2
muscle = blur(np.abs(((V * 9 + 0.10 * np.cos(U * 4 * np.pi) + 0.35 * warp) % 1.0) - 0.5) * 2, 9)
pores = blur(fbm(12, 0.6, 60, 200), 0.8)
h = 0.55 * fbm(13, 2.6, 2, 20) + 0.20 * muscle - 0.20 * folds + 0.012 * pores
# The line down each side: a row of pits in a shallow furrow.
side = np.minimum(np.abs(U - 0.5 + 0.010 * np.sin(V * 6 * np.pi)), np.minimum(U, 1 - U))
along = np.abs((V * 26) % 1.0 - 0.5) / 26
pit = np.exp(-((np.hypot(side, along) / 0.0058) ** 2))
h += -0.022 * np.exp(-(side / 0.020) ** 2) - 0.10 * pit

rnd = np.random.default_rng(21)
scratch = np.zeros((N, N))
for _ in range(46):
    x, y, a, L = rnd.random(), rnd.random(), rnd.normal(np.pi / 2, 0.5), rnd.uniform(0.03, 0.20)
    w = rnd.uniform(0.0007, 0.0018)
    du, dv = (U - x + 0.5) % 1.0 - 0.5, (V - y + 0.5) % 1.0 - 0.5
    t = du * np.cos(a) + dv * np.sin(a)
    d = np.abs(-du * np.sin(a) + dv * np.cos(a) + 0.10 * t * t / L)
    scratch = np.maximum(scratch, np.exp(-(d / w) ** 2) * step(L, L * 0.7, np.abs(t)))
# Rings where something with suckers has had hold of it.
rings = np.zeros((N, N))
for _ in range(9):
    x, y, q = rnd.random(), rnd.random(), rnd.uniform(0.012, 0.024)
    d = np.hypot((U - x + 0.5) % 1.0 - 0.5, (V - y + 0.5) % 1.0 - 0.5) * (1 + 0.16 * warp)
    rings = np.maximum(rings, np.exp(-((d - q) / 0.0030) ** 2) * step(0.36, 0.52, fbm(40, 1.8, 6, 60)))
h += -0.10 * scratch - 0.07 * rings

# ---- its colours, in linear light, as art/source/characters/dead_flesh.eelskin has them
col = np.ones((N, N, 3)) * (0.135, 0.163, 0.146)
col = over(col, (0.048, 0.060, 0.058), step(0.34, 0.66, fbm(31, 2.7, 2, 90) + 0.16 * back) * 0.92)
col = over(col, (0.225, 0.215, 0.115), step(0.50, 0.76, fbm(32, 2.5, 4, 120)) * 0.55)
vein = step(0.0075, 0.0015, cells(110, 33, 0.16)) * step(0.36, 0.58, fbm(34, 2.0, 3, 60))
col = over(col, (0.300, 0.290, 0.180), vein * 0.55)
under = step(-0.22, -0.80, back + (fbm(35, 2.4, 4, 120) - 0.5) * 1.0)
pale = over(np.ones((N, N, 3)) * (0.420, 0.405, 0.275), (0.235, 0.222, 0.140), step(0.50, 0.70, fbm(36, 1.9, 6, 200)) * 0.75)
pale = over(pale, (0.33, 0.20, 0.15), step(0.60, 0.80, fbm(37, 2.2, 3, 60)) * 0.35)
col = over(col, pale, under * 0.94)
col = over(col, (0.330, 0.320, 0.235), pit * 0.75)
col = over(col, (0.440, 0.420, 0.355), scratch * 0.62 + rings * 0.50)
col *= (1.0 - 0.34 * folds - 0.10 * (pores - 0.5))[..., None]
# Dirt lying in the hollows.
low = np.clip((blur(h, 16) - h) * 4.0, 0, 1)
col *= (1.0 - 0.45 * low)[..., None]

# As dark as its head is.
col *= (np.array([0.44, 0.46, 0.45]) * (1 - under[..., None]) + np.array([0.52, 0.54, 0.42]) * under[..., None])
srgb = np.where(col <= 0.0031308, col * 12.92, 1.055 * np.maximum(col, 1e-6) ** (1 / 2.4) - 0.055)
Image.fromarray((np.clip(srgb, 0, 1) * 255 + 0.5).astype(np.uint8)).save(os.path.join(OUT, "eel_albedo.png"))

h = blur(h, 0.9)
gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * N / 2
gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * N / 2
k = 0.042
nx, ny, nz = -gx * k, gy * k, np.ones_like(h)
ln = np.sqrt(nx * nx + ny * ny + nz * nz)
# How dull it is goes in the blue, which a normal map can do without.
dull = 0.17 + 0.30 * step(0.46, 0.70, fbm(51, 2.0, 4, 120)) + 0.25 * low + 0.25 * scratch + 0.10 * folds
out = np.stack([nx / ln * 0.5 + 0.5, ny / ln * 0.5 + 0.5, np.clip(dull, 0, 1)], -1)
Image.fromarray((np.clip(out, 0, 1) * 255 + 0.5).astype(np.uint8)).save(os.path.join(OUT, "eel_normal.png"))
