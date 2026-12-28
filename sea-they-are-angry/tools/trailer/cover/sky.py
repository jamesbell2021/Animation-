"""The cover's sky: a sun going down behind the kraken, painted with numbers. Saves a wide
panorama for the light and the reflections (sky.hdr), gives the same sky for the picture
itself (compose.py), and draws the kraken's eye (eye.png).

    python3 sky.py work_dir
"""
import sys
import numpy as np
from PIL import Image


def st(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def noise(x, y, seed):
    rnd = np.random.RandomState(seed)
    t = rnd.rand(256, 256).astype(np.float32)
    xi, yi = np.floor(x).astype(int), np.floor(y).astype(int)
    u, v = x - xi, y - yi
    u, v = u * u * (3 - 2 * u), v * v * (3 - 2 * v)
    a, b = t[yi % 256, xi % 256], t[yi % 256, (xi + 1) % 256]
    c, d = t[(yi + 1) % 256, xi % 256], t[(yi + 1) % 256, (xi + 1) % 256]
    return (a * (1 - u) + b * u) * (1 - v) + (c * (1 - u) + d * u) * v


def fbm(x, y, seed, oct_=6, gain=0.52):
    s, a, n = 0.0, 1.0, 0.0
    for i in range(oct_):
        s = s + a * noise(x * 2 ** i + 17.3 * i, y * 2 ** i + 9.1 * i, seed + i)
        n += a
        a *= gain
    return s / n


def lerp(a, b, t):
    return a + (np.asarray(b, np.float32) - a) * t[..., None]


def sky(az, el, sun=(0.0, 0.10), seed=11):
    """Linear light at bearings az and heights el (radians), the sun at `sun`."""
    # From the sea up: pale gold, orange, red, then a deep blue-violet.
    e = np.clip(el / 0.95, 0, 1)
    d = np.hypot((az - sun[0]) * np.cos(el), (el - sun[1]) * 1.1)
    stops = [(0.0, (1.05, 0.56, 0.07)), (0.20, (1.10, 0.42, 0.03)), (0.42, (0.98, 0.17, 0.018)), (0.68, (0.50, 0.035, 0.03)), (1.0, (0.10, 0.012, 0.06))]
    c = np.zeros(az.shape + (3,), np.float32) + np.array(stops[0][1], np.float32)
    for (p0, c0), (p1, c1) in zip(stops[:-1], stops[1:]):
        k = st(p0, p1, e)
        c = lerp(c, c1, k)
    # The glow round the sun, wide and near.
    c += np.array([1.0, 0.48, 0.03], np.float32) * (1.1 * np.exp(-(d / 0.42) ** 1.3))[..., None]
    c += np.array([1.0, 0.74, 0.16], np.float32) * (2.2 * np.exp(-(d / 0.20) ** 1.7))[..., None]
    # Streets of cloud, lit from underneath where they're near the sun and dark above.
    x = az * 3.0
    y = 1.0 / np.maximum(np.sin(np.maximum(el, 0.02)) + 0.10, 0.05)
    n = fbm(x * y * 0.55 + 40, y * 1.7 + 7, seed)
    n2 = fbm(x * y * 0.55 + 40, y * 1.7 + 7 + 0.16, seed)
    k = st(0.50, 0.70, n) * st(0.02, 0.14, el)
    edge = np.clip((n - n2) * 7.0 + 0.45, 0, 1)
    near = np.exp(-(d / 0.8) ** 1.5)
    lit = np.array([1.9, 0.72, 0.06], np.float32) * (0.35 + 1.1 * near)[..., None]
    dark = np.array([0.42, 0.035, 0.02], np.float32) * (0.55 + 0.9 * near)[..., None]
    cl = dark + (lit - dark) * edge[..., None]
    c = c + (cl - c) * (k * 0.85)[..., None]
    return c


def rays(az, el, sun, seed=5):
    """Light fanned out from behind whatever stands in front of the sun."""
    a = np.arctan2(el - sun[1], az - sun[0])
    d = np.hypot(az - sun[0], el - sun[1])
    r = fbm(a * 5.0 + 50, a * 0 + 3.0, seed, 3)
    r = st(0.42, 0.68, r)
    return r * np.exp(-d / 0.55) * st(0.02, 0.2, d)


def panorama(path, w=1024):
    h = w // 2
    az = (np.arange(w) + 0.5) / w * 2 * np.pi - np.pi
    el = np.pi / 2 - (np.arange(h) + 0.5) / h * np.pi
    A, E = np.meshgrid(az, el)
    c = sky(A, E)
    # Behind the camera the day's gone: a cool blue-green to fill the shadows with.
    back = st(0.9, 2.4, np.abs(A))
    cool = np.array([0.10, 0.30, 0.36], np.float32) * (0.55 + 0.7 * np.clip(np.sin(E), 0, 1))[..., None]
    c = c + (cool - c) * back[..., None]
    c = np.where((E < 0)[..., None], np.array([0.02, 0.10, 0.11], np.float32), c)
    save_hdr(path, c)


def save_hdr(path, c):
    """Radiance .hdr, which Blender reads."""
    h, w, _ = c.shape
    m = np.maximum(c.max(-1), 1e-9)
    e = np.ceil(np.log2(m)).astype(int)
    f = 256.0 / 2.0 ** e
    out = np.zeros((h, w, 4), np.uint8)
    out[..., :3] = np.clip(c * f[..., None], 0, 255)
    out[..., 3] = np.clip(e + 128, 0, 255)
    with open(path, "wb") as fh:
        fh.write(b"#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n-Y %d +X %d\n" % (h, w))
        fh.write(out.tobytes())


# ---------------------------------------------------------------- the kraken's eye

def eye_picture(path, size=1024, wide=0.46, tall=0.11, gold=(1.0, 0.66, 0.06)):
    """What the game's shader draws (kraken_eye.gdshader), seen from straight ahead."""
    g = (np.arange(size) + 0.5) / size * 2 - 1
    X, Y = np.meshgrid(g, g[::-1])
    rr = np.minimum(np.hypot(X, Y), 0.9999)
    Z = np.sqrt(1 - rr ** 2)
    x, y = np.arctan2(X, Z), np.arcsin(np.clip(Y, -1, 1))
    off = np.arccos(np.clip(Z, -1, 1))
    st = lambda a, b, v: (lambda t: t * t * (3 - 2 * t))(np.clip((v - a) / (b - a), 0, 1))
    qx, qy = np.abs(x) - wide, np.abs(y + 0.10 * x * x) - tall
    bar = np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - 0.07
    pupil = 1 - st(-0.02, 0.02, bar)
    rnd = np.random.RandomState(3)
    an = (np.arctan2(y, x) / (2 * np.pi) + 0.5)
    def fib(n, seed):
        t = np.random.RandomState(seed).rand(n + 1); t[-1] = t[0]
        f = an * n; i = np.clip(f.astype(int), 0, n - 1); u = f - i; u = u * u * (3 - 2 * u)
        return t[i] * (1 - u) + t[i + 1] * u
    fibre = fib(90, 1) * 0.55 + fib(260, 2) * 0.45
    col = np.array(gold)[None, None] * (0.55 + 0.6 * fibre)[..., None]
    outer = np.array(gold) * [0.95, 0.42, 0.10]
    k = (st(0.35, 1.0, off) * 0.85)[..., None]
    col = col * (1 - k) + outer * (0.6 + 0.5 * fibre)[..., None] * k
    col += np.array(gold) * (0.45 * st(0.25, 0.0, bar))[..., None]
    rim = st(1.02, 1.24, off)[..., None]
    col = col * (1 - rim) + np.array([0.03, 0.015, 0.01]) * rim
    col = col * (1 - pupil[..., None]) + np.array([0.004, 0.003, 0.002]) * pupil[..., None]
    enc = np.where(col <= 0.0031308, col * 12.92, 1.055 * np.maximum(col, 1e-9) ** (1 / 2.4) - 0.055)
    Image.fromarray((np.clip(enc, 0, 1) * 255).astype(np.uint8)).save(path)


if __name__ == "__main__":
    panorama(sys.argv[1] + "/sky.hdr")
    eye_picture(sys.argv[1] + "/eye.png")
