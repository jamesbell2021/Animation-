"""Builds the sky's cover textures: what the procedural sky adds over its gradient.

    python3 art/source/textures/build_sky.py [out_dir]     (default art/textures)

    sky_night.png  2048 x 1024  stars, the Milky Way, the moon with its halo, and
                                moonlit cloud low round the horizon
    sky_day.png    1024 x 512   broken cloud, for day, dusk and dawn
    sky_storm.png  2048 x 1024  low torn cloud from edge to edge with the moon behind it,
                                for a night of squalls or storm

Both are equirectangular panoramas (as Godot's ProceduralSkyMaterial.sky_cover wants:
u = atan2(x, -z) / 2 pi + 0.5, v = acos(y) / pi) and are ADDED to the sky, so black is
clear sky. Everything is made from noise on the sphere (the storm's on a flat ceiling
over it), so there is no seam and no pinching at the zenith. The moon is painted where the game's night light comes from
(scenes/main.gd: the sun's rotation of -42, 35 degrees), so shadows fall away from it.
"""
import os
import sys

import numpy as np
from PIL import Image

OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", "..", "textures")
MOON = np.array([0.426, 0.669, 0.609])
MOON = MOON / np.linalg.norm(MOON)


def dirs(w, h):
    u = (np.arange(w) + 0.5) / w
    v = (np.arange(h) + 0.5) / h
    uu, vv = np.meshgrid(u, v)
    theta = (uu - 0.5) * 2 * np.pi
    phi = vv * np.pi
    y = np.cos(phi)
    r = np.sin(phi)
    return np.stack([r * np.sin(theta), y, -r * np.cos(theta)], axis=-1)


def noise3(p, seed, size=32):
    """Value noise on a wrapping lattice, trilinear with a smooth step: 0..1."""
    lat = np.random.default_rng(seed).random((size, size, size))
    q = p % size
    i = np.floor(q).astype(int)
    f = q - i
    f = f * f * (3 - 2 * f)
    out = 0.0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                wgt = (f[..., 0] if dx else 1 - f[..., 0]) * (f[..., 1] if dy else 1 - f[..., 1]) * (f[..., 2] if dz else 1 - f[..., 2])
                out = out + wgt * lat[(i[..., 0] + dx) % size, (i[..., 1] + dy) % size, (i[..., 2] + dz) % size]
    return out


def fbm3(d, seed, scale, octaves=5, squash=(1.0, 1.0, 1.0)):
    p = d * np.array(squash) * scale + 7.3
    out = 0.0
    amp = 0.5
    total = 0.0
    for o in range(octaves):
        out = out + noise3(p * 2 ** o, seed + o) * amp
        total += amp
        amp *= 0.5
    return out / total


def clouds(d, seed, cover, low):
    """Cloud density 0..1: streets of broken cloud, thicker toward the horizon by `low`."""
    n = fbm3(d, seed, 2.6, 6, (1.0, 2.6, 1.0))
    wisp = fbm3(d, seed + 20, 7.0, 4, (1.0, 3.5, 1.0))
    el = np.clip(d[..., 1], 0, 1)
    bias = cover + low * (1.0 - el) ** 3
    return np.clip((n * 0.75 + wisp * 0.25 - (1.0 - bias)) / 0.22, 0, 1)


def night():
    w, h = 2048, 1024
    d = dirs(w, h)
    rng = np.random.default_rng(1798)
    img = np.zeros((h, w, 3))
    # The Milky Way: a band across the sky, faint, with dark lanes in it.
    pole = np.array([0.55, 0.45, -0.70])
    pole = pole / np.linalg.norm(pole)
    band = np.exp(-(d @ pole) ** 2 / 0.035)
    lanes = fbm3(d, 5, 9.0, 5)
    milky = band * np.clip(lanes * 1.6 - 0.35, 0, 1)
    img += milky[..., None] * np.array([0.05, 0.058, 0.08])
    # Stars: scattered evenly over the sphere, most of them faint, more in the band.
    n = 4200
    v = rng.standard_normal((n * 2, 3))
    v = v / np.linalg.norm(v, axis=1)[:, None]
    keep = (v[:, 1] > -0.05) & (rng.random(n * 2) < 0.45 + 0.55 * np.exp(-(v @ pole) ** 2 / 0.05))
    v = v[keep][:n]
    mag = rng.random(len(v)) ** 8.0
    tint = rng.random(len(v))
    theta = np.arctan2(v[:, 0], -v[:, 2])
    px = (theta / (2 * np.pi) + 0.5) * w
    py = np.arccos(np.clip(v[:, 1], -1, 1)) / np.pi * h
    for k in range(len(v)):
        b = 0.10 + 0.9 * mag[k]
        col = np.array([1.0, 0.94, 0.86]) if tint[k] < 0.2 else (np.array([0.82, 0.9, 1.0]) if tint[k] > 0.7 else np.array([1.0, 1.0, 1.0]))
        rad = 1 if mag[k] < 0.6 else 2
        # Near the zenith a pixel is narrow on the sky: widen the star to keep it round.
        stretch = min(6.0, 1.0 / max(np.sin(py[k] / h * np.pi), 0.05))
        xr = int(np.ceil(rad * stretch))
        for dy in range(-rad, rad + 1):
            yy = int(py[k]) + dy
            if yy < 0 or yy >= h:
                continue
            for dx in range(-xr, xr + 1):
                fall = np.exp(-((dx / stretch) ** 2 + dy ** 2) / (0.22 + 0.5 * mag[k]))
                img[yy, (int(px[k]) + dx) % w] += col * b * fall
    # Cloud, lit by the moon: bright near her, a dim silver edge elsewhere. It hides stars.
    c = clouds(d, 40, 0.34, 0.3)
    near = np.clip((d @ MOON + 1.0) * 0.5, 0, 1) ** 6
    img *= (1.0 - c * 0.95)[..., None]
    img += (c * (0.035 + 0.3 * near))[..., None] * np.array([0.62, 0.72, 0.9])
    # The moon: a disc with seas on it, a tight glow, and a wide faint halo.
    cosang = np.clip(d @ MOON, -1, 1)
    ang = np.degrees(np.arccos(cosang))
    radius = 1.7
    disc = np.clip((radius - ang) / 0.12, 0, 1)
    seas = fbm3(d, 60, 60.0, 4)
    limb = np.sqrt(np.clip(1.0 - (ang / radius) ** 2, 0, 1))
    face = (0.75 + 0.25 * limb) * (1.0 - 0.38 * np.clip(seas * 2.4 - 0.9, 0, 1))
    glow = np.exp(-ang / 2.2) * 0.5 + np.exp(-ang / 11.0) * 0.1
    ring = np.exp(-((ang - 22.0) / 1.6) ** 2) * 0.022
    img += ((glow + ring) * (1.0 - disc))[..., None] * np.array([0.72, 0.82, 1.0])
    img = img * (1.0 - disc[..., None]) + (disc * face)[..., None] * np.array([1.0, 0.98, 0.9]) * 1.0
    # A paler band at the horizon: haze over the sea.
    el = d[..., 1]
    img += (np.exp(-np.clip(el, 0, 1) / 0.07) * 0.03)[..., None] * np.array([0.55, 0.68, 0.85])
    save("sky_night", img)


def day():
    w, h = 1024, 512
    d = dirs(w, h)
    c = clouds(d, 71, 0.4, 0.34)
    body = fbm3(d, 90, 5.0, 4, (1.0, 3.0, 1.0))
    lit = 0.5 + 0.5 * np.clip(body * 1.6 - 0.3, 0, 1)
    img = (c * lit)[..., None] * np.array([1.0, 0.98, 0.95]) * 0.55
    # The haze over the sea has the foot of the sky: cloud that ran bright all the way down
    # to the horizon met the far sea there in a line like a knife's.
    el = np.degrees(np.arcsin(np.clip(d[..., 1], -1.0, 1.0)))
    t = np.clip(el / 7.5, 0.0, 1.0)
    img *= (t * t * (3.0 - 2.0 * t))[..., None]
    save("sky_day", img)


def noise2(p, seed, size=64):
    """The same on a flat lattice: 0..1."""
    lat = np.random.default_rng(seed).random((size, size))
    q = p % size
    i = np.floor(q).astype(int)
    f = q - i
    f = f * f * f * (f * (f * 6 - 15) + 10)
    x0, y0 = i[..., 0], i[..., 1]
    x1, y1 = (x0 + 1) % size, (y0 + 1) % size
    top = lat[x0, y0] * (1 - f[..., 0]) + lat[x1, y0] * f[..., 0]
    low = lat[x0, y1] * (1 - f[..., 0]) + lat[x1, y1] * f[..., 0]
    return top * (1 - f[..., 1]) + low * f[..., 1]


def fbm2(p, seed, octaves, coarse):
    """Octaves of it, each turned a little; one too fine to draw out where `coarse` (how
    much of the ceiling a pixel covers) is left at its average."""
    c, s = np.cos(0.6), np.sin(0.6)
    out, total, amp, f = 0.0, 0.0, 0.5, 1.0
    q = p + 11.3
    for o in range(octaves):
        keep = np.clip(1.6 - f * coarse * 3.2, 0, 1)
        out = out + (0.5 + (noise2(q * f, seed + o) - 0.5) * keep) * amp
        total += amp
        amp *= 0.52
        f *= 2.03
        q = np.stack([q[..., 0] * c - q[..., 1] * s, q[..., 0] * s + q[..., 1] * c], axis=-1)
    return out / total


def storm():
    w, h = 2048, 1024
    d = dirs(w, h)
    up = np.clip(d[..., 1], 0.03, 1)
    # A flat ceiling of cloud, so it runs away to the horizon as a real one does.
    p = np.stack([d[..., 0] / up, d[..., 2] / up], axis=-1)
    coarse = np.pi / h / up ** 2

    def heap(at, seed, k):
        """How thick it is: heaped up in billows, the small ones on the big."""
        big = fbm2(at * k * np.array([0.8, 1.15]), seed, 3, coarse * k)
        lumps = 0.0
        amp, total, f = 0.5, 0.0, 1.7
        for o in range(5):
            n = noise2(at * k * f + 3.7 * o, seed + 40 + o)
            keep = np.clip(1.6 - f * k * coarse * 3.2, 0, 1)
            lumps = lumps + (0.62 + (1.0 - np.abs(2.0 * n - 1.0) - 0.5 - 0.12) * keep) * amp
            total += amp
            amp *= 0.55
            f *= 2.07
        return big * 0.60 + lumps / total * 0.40

    bend = np.stack([fbm2(p * 1.3, 200, 4, coarse * 1.3), fbm2(p * 1.3 + 31.7, 210, 4, coarse * 1.3)], axis=-1) - 0.5
    q = p + bend * 0.55
    thick = heap(q, 220, 1.5)
    # The side of each heap toward the moon is the lit one.
    to_moon = np.array([MOON[0], MOON[2]]) / MOON[1]
    way = to_moon - p
    way = way / np.maximum(np.linalg.norm(way, axis=-1, keepdims=True), 0.3)
    lit = np.clip((thick - heap(q + way * 0.10, 220, 1.5)) / 0.10, -1, 1)
    lo, hi = np.percentile(thick[:h // 2], 8), np.percentile(thick[:h // 2], 92)
    deep = np.clip((thick - lo) / (hi - lo), 0, 1)
    near = np.clip((d @ MOON + 1.0) * 0.5, 0, 1)
    through = 0.5 + 1.6 * near ** 6 + 5.5 * near ** 40
    # Black where it's thickest, grey where it's thin, and the moon through the thinnest.
    img = 0.030 * (1.0 - deep) ** 1.4 * through + 0.007
    img = img + np.clip(lit, 0, 1) * 0.022 * (0.35 + 0.65 * deep) * (0.6 + 0.5 * through)
    img = img * (1.0 + np.clip(lit, -1, 0) * 0.35)
    # Scud: torn rags of darker stuff going by underneath.
    rag = fbm2(p * np.array([1.6, 3.0]) + bend * 1.6 + 57.0, 260, 6, coarse * 3.0)
    img = img * (1.0 - 0.55 * np.clip((rag - 0.545) / 0.09, 0, 1))
    # The rain it's dropping hides the far end of it, and it's paler down there.
    far = np.exp(-np.clip(d[..., 1], 0, 1) / 0.06)
    img = img * (1 - far) + 0.026 * far
    col = np.clip(img, 0.002, 1)[..., None] * np.array([0.74, 0.86, 1.0])
    # (Nobody sees it from above.)
    col[h // 2 + 8:] = np.array([0.74, 0.86, 1.0]) * 0.026
    save("sky_storm", col)


def save(name, img):
    os.makedirs(OUT, exist_ok=True)
    a = (np.clip(img, 0, 1) ** (1 / 2.2) * 255).astype(np.uint8)
    Image.fromarray(a, "RGB").save(os.path.join(OUT, name + ".png"), optimize=True)
    print("SKY", name, a.shape)


if __name__ == "__main__":
    night()
    day()
    storm()
