#!/usr/bin/env python3
"""The sea's two tiling textures (art/textures/sea_ripples.png, sea_foam.png).

sea_ripples: wind waves too small for the mesh, drawn from a Phillips spectrum (how
energy is spread over wavelengths in a real wind sea) and turned to a picture with an
inverse FFT, so it tiles. R, G: the surface's slope in x and z. B: its height. A: how
sharp the crest is (where a little foam would sit).

sea_foam: R: thick foam, a crowd of bubbles; G: lace, what's left when it thins: a net
of threads round holes of every size; B: soft patchiness for breaking either up.

Needs numpy and PIL. Run: python3 tools/make_sea_texture.py
"""
import os
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "art", "textures")
rng = np.random.default_rng(1798)


def ripples(n=512, size=12.0, wind=(0.965, 0.262), speed=3.6):
    k1 = 2 * np.pi * np.fft.fftfreq(n, d=size / n)
    kx, kz = np.meshgrid(k1, k1)
    k = np.hypot(kx, kz)
    k[0, 0] = 1e-6
    big = speed ** 2 / 9.81
    along = (kx * wind[0] + kz * wind[1]) / k
    ph = np.exp(-1.0 / (k * big) ** 2) / k ** 4 * np.abs(along) ** 1.6 * np.exp(-(k * 0.02) ** 2)
    ph[along < 0] *= 0.25
    ph[0, 0] = 0
    ph[k < 2 * np.pi / size * 1.5] = 0
    amp = np.sqrt(ph) * (rng.normal(size=k.shape) + 1j * rng.normal(size=k.shape))
    f = lambda a: np.real(np.fft.ifft2(a))
    h = f(amp)
    sx, sz = f(1j * kx * amp), f(1j * kz * amp)
    lap = f(-(k ** 2) * amp)
    s = np.sqrt((sx ** 2 + sz ** 2).mean())
    enc = lambda a, d: np.clip(a / d * 0.5 + 0.5, 0, 1)
    sharp = np.clip(-lap / np.std(lap) / 3.5, 0, 1)
    return np.dstack([enc(sx, s * 2.6), enc(sz, s * 2.6), enc(h, h.std() * 3), sharp])


def tiled_noise(n, cells, octaves=4):
    out = np.zeros((n, n))
    for o in range(octaves):
        c = cells * 2 ** o
        g = rng.random((c, c))
        t = np.arange(n) * c / n
        i = t.astype(int)
        f = t - i
        f = f * f * (3 - 2 * f)
        a, b = g[i][:, i], g[i][:, (i + 1) % c]
        d, e = g[(i + 1) % c][:, i], g[(i + 1) % c][:, (i + 1) % c]
        fx, fy = f[None, :], f[:, None]
        out += ((a * (1 - fx) + b * fx) * (1 - fy) + (d * (1 - fx) + e * fx) * fy) / 2 ** o
    out -= out.min()
    return out / out.max()


def cells(n, count, warp=None):
    """Distance to the nearest and second nearest of `count` points, tiling."""
    p = rng.random((count, 2)) * n
    y, x = np.mgrid[0:n, 0:n].astype(float)
    if warp is not None:
        x = x + warp[0]
        y = y + warp[1]
    f1 = np.full((n, n), 1e9)
    f2 = np.full((n, n), 1e9)
    for px, py in p:
        dx = np.abs(x - px) % n
        dy = np.abs(y - py) % n
        d = np.hypot(np.minimum(dx, n - dx), np.minimum(dy, n - dy))
        f2 = np.where(d < f1, f1, np.minimum(f2, d))
        f1 = np.minimum(f1, d)
    m = n / np.sqrt(count)
    return f1 / m, f2 / m


def foam(n=512):
    warp = [(tiled_noise(n, 6, 3) - 0.5) * 60, (tiled_noise(n, 6, 3) - 0.5) * 60]
    lace = np.zeros((n, n))
    for count, w in ((26, 1.0), (110, 0.75), (420, 0.45)):
        a, b = cells(n, count, warp)
        thread = np.clip(1.0 - (b - a) / 0.22, 0, 1) ** 1.6
        lace = np.maximum(lace, thread * w)
    patch = tiled_noise(n, 4, 5)
    lace = np.clip(lace * (0.55 + 0.75 * patch), 0, 1)
    a, b = cells(n, 1500)
    bubbles = np.clip(1.0 - a * 0.9, 0, 1)
    thick = np.clip(0.45 + 0.35 * bubbles + 0.45 * (tiled_noise(n, 8, 5) - 0.5) + 0.3 * lace, 0, 1)
    return np.dstack([thick, lace, patch])


if __name__ == "__main__":
    for name, a in (("sea_ripples", ripples()), ("sea_foam", foam())):
        path = os.path.normpath(os.path.join(OUT, name + ".png"))
        Image.fromarray((a * 255 + 0.5).astype("uint8")).save(path, optimize=True)
        print(path, os.path.getsize(path) // 1024, "KB")
