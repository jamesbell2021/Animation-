"""Builds the finishes of what's held in the hand (art/source/props): a colour map and a
relief for each, near white, since the model's own colours are under them, painted on its
corners.

    python3 art/source/textures/build_textures.py [out_dir]     (default art/textures)

    grain       oiled close-grained wood, the grain along u          0.25 m a tile
    metal       gunmetal and tool steel: draw lines and scratches    0.2 m
                (metal_rough.png too: the scratches catch the light)

Everything is generated from periodic noise, so they tile seamlessly. Heights are built
first; the normal maps come from them (OpenGL convention, +Y up, as Godot expects).

(The walls, roofs, streets, timber and ground were painted here too, until they were done
over from real ones: build_scans.py.)
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

N = 512
OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", "..", "textures")


def fbm(beta=2.0, seed=0, lo=1.0):
    """Periodic fractal noise from filtered white noise: -1..1 roughly, tiles exactly.
    beta sets the falloff (higher is smoother); lo cuts frequencies below lo."""
    r = np.random.default_rng(seed)
    white = r.standard_normal((N, N))
    f = np.fft.fftfreq(N) * N
    fx, fy = np.meshgrid(f, f)
    k = np.sqrt(fx * fx + fy * fy)
    k[0, 0] = 1.0
    amp = 1.0 / k ** (beta / 2.0)
    amp[k < lo] = 0.0
    out = np.real(np.fft.ifft2(np.fft.fft2(white) * amp))
    return out / (np.abs(out).max() + 1e-9)


def stretched(sx, sy, seed, beta=2.0):
    """Noise squashed along one axis (grain, blades): sample a finer field."""
    r = np.random.default_rng(seed)
    white = r.standard_normal((N, N))
    f = np.fft.fftfreq(N) * N
    fx, fy = np.meshgrid(f, f)
    k = np.sqrt((fx * sx) ** 2 + (fy * sy) ** 2)
    k[0, 0] = 1.0
    out = np.real(np.fft.ifft2(np.fft.fft2(white) / k ** (beta / 2.0)))
    return out / (np.abs(out).max() + 1e-9)


def normal_map(h, strength):
    """Normals from a periodic height field (height in tile widths x strength)."""
    dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * 0.5 * N * strength
    dy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * 0.5 * N * strength
    # Rows run down the image; OpenGL's +Y (green) points up it.
    nx, ny, nz = -dx, dy, np.ones_like(h)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    n = np.stack([nx / ln, ny / ln, nz / ln], axis=-1)
    return ((n * 0.5 + 0.5) * 255).clip(0, 255).astype(np.uint8)


def ramp(t, *stops):
    """Colour along a ramp of (position, (r, g, b)) stops, t in 0..1, linear in sRGB."""
    t = np.clip(t, 0.0, 1.0)
    out = np.zeros(t.shape + (3,))
    pos = [s[0] for s in stops]
    cols = [np.array(s[1], dtype=float) for s in stops]
    for i in range(len(stops) - 1):
        a, b = pos[i], pos[i + 1]
        m = (t >= a) & (t <= b)
        k = ((t - a) / max(b - a, 1e-6))[..., None]
        out = np.where(m[..., None], cols[i] * (1 - k) + cols[i + 1] * k, out)
    out = np.where((t < pos[0])[..., None], cols[0], out)
    out = np.where((t > pos[-1])[..., None], cols[-1], out)
    return out


def save(name, albedo, height, strength):
    os.makedirs(OUT, exist_ok=True)
    a = (np.clip(albedo, 0, 1) * 255).astype(np.uint8)
    Image.fromarray(a, "RGB").save(os.path.join(OUT, f"{name}_albedo.png"), optimize=True)
    Image.fromarray(normal_map(height, strength), "RGB").save(os.path.join(OUT, f"{name}_normal.png"), optimize=True)
    mean = a.reshape(-1, 3).mean(axis=0) / 255.0
    print(f"TEXTURE {name}: mean colour {mean.round(3).tolist()}")
    return mean.tolist()


def grain():
    """Oiled, close-grained wood for a gun's stock or a boathook's shaft: long figure, dark
    pores, all of it running along u."""
    broad = stretched(16.0, 1.0, 901, 2.6)
    fine = stretched(46.0, 1.0, 902, 1.2)
    pores = np.clip(stretched(30.0, 1.0, 903, 0.9) * 2.6 - 0.95, 0, 1)
    t = 0.56 + broad * 0.42 + fine * 0.30 + fbm(2.8, 904) * 0.12
    col = ramp(t, (0.0, (0.52, 0.47, 0.42)), (0.45, (0.80, 0.77, 0.73)), (1.0, (1.0, 0.98, 0.95)))
    col = col * (1 - pores[..., None] * 0.42)
    h = fine * 0.4 - pores * 1.0
    return save("grain", col, h, 0.0032)


def _scratches(seed, count, longest, spread):
    """Fine scratches on the unit tile, 0..1: most of them near enough along u."""
    r = np.random.default_rng(seed)
    big = N * 2
    im = Image.new("L", (big, big), 0)
    d = ImageDraw.Draw(im)
    for _ in range(count):
        x, y = r.random(2) * big
        a = r.normal(0.0, spread) if r.random() < 0.75 else r.random() * np.pi
        ln = (0.15 + 0.85 * r.random() ** 2) * longest * big
        bend = r.normal(0.0, 0.008)
        v = int(25 + 230 * r.random() ** 4)
        pts = [(x + np.cos(a + bend * k) * ln * k / 6, y + np.sin(a + bend * k) * ln * k / 6) for k in range(7)]
        for ox in (-big, 0, big):
            for oy in (-big, 0, big):
                d.line([(px + ox, py + oy) for px, py in pts], fill=v, width=1 if r.random() < 0.8 else 2)
    return np.asarray(im.filter(ImageFilter.GaussianBlur(0.6)).resize((N, N), Image.BOX), dtype=float) / 255.0


def metal():
    """Gunmetal and tool steel that has been handled for forty years: draw lines along u,
    a mottle, scratches, and a few spots of old rust."""
    lines = stretched(70.0, 1.0, 911, 1.0)
    mott = fbm(2.0, 912, 2)
    scr = np.clip(_scratches(913, 520, 0.16, 0.16) * 1.4, 0, 1)
    spots = np.clip(fbm(1.5, 914, 9) * 3.2 - 1.55, 0, 1)
    t = 0.80 + lines * 0.10 + mott * 0.12
    col = np.stack([t, t, t * 1.01], -1)
    col = col + scr[..., None] * 0.20
    col = col * (1 - spots[..., None] * np.array([0.35, 0.50, 0.62]))
    h = lines * 0.25 - scr * 0.55 - spots * 0.8
    rough = 0.80 + mott * 0.16 + lines * 0.08 - scr * 0.30 + spots * 0.35
    Image.fromarray((np.clip(rough, 0.25, 1) * 255).astype(np.uint8), "L").save(os.path.join(OUT, "metal_rough.png"), optimize=True)
    return save("metal", col, h, 0.0016)


if __name__ == "__main__":
    grain()
    metal()
    print("WROTE", os.path.abspath(OUT))
