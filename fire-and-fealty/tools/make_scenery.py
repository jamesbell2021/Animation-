#!/usr/bin/env python3
"""Models and paints the surfaces of the battlefield: turf, masonry, thatch, slate, timber, water.

    pip install numpy numba scipy pillow
    python3 tools/make_scenery.py [name ...]      name one or more to have a look at them in the folder you are in

Each surface is built as a relief first, blade by blade and stone by stone, and then painted the way the figures are:
a dark wash that settles in the hollows, the colour itself, and a pale dry-brushing on whatever stands proud. The relief
is kept as well, so that the lamp catches it.

textures/board.webp       5x5 squares of 256: the paint. In the order of BoardBuilder's list of surfaces
textures/board_form.webp  the same squares: which way the relief faces, and in blue how glossy it is
"""
import os
import sys
import numpy as np
from numba import njit
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "textures")
N = 512         # worked at twice the size they are kept at
KEEP = 256
SIDE = 5


def rgb(*hexes):
    c = np.array([[int(h[i:i + 2], 16) for i in (0, 2, 4)] for h in hexes]) / 255.0
    return c if len(hexes) > 1 else c[0]


def noise(cells, seed, n=N):
    """Tiling noise, 0 to 1."""
    g = np.random.default_rng(seed).random((cells, cells))
    t = np.arange(n) * cells / n
    i = t.astype(int)
    f = t - i
    f = f * f * (3 - 2 * f)
    a, b = g[np.ix_(i, i)], g[np.ix_(i, (i + 1) % cells)]
    c, d = g[np.ix_((i + 1) % cells, i)], g[np.ix_((i + 1) % cells, (i + 1) % cells)]
    return (a * (1 - f) + b * f) * (1 - f[:, None]) + (c * (1 - f) + d * f) * f[:, None]


def fractal(cells, seed, octaves=4, keep=0.5):
    v = sum(noise(cells * 2 ** o, seed + o) * keep ** o for o in range(octaves))
    return (v - v.min()) / (v.max() - v.min())


def blur(a, s):
    return gaussian_filter(a, s, mode="wrap")


def pick(palette, v):
    """v from 0 to 1 along a list of colours."""
    p = np.asarray(palette)
    x = np.clip(v, 0, 1) * (len(p) - 1)
    i = np.minimum(x.astype(int), len(p) - 2)
    f = (x - i)[..., None]
    return p[i] * (1 - f) + p[i + 1] * f


def step(v, a, b):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


@njit(cache=True)
def _strokes(H, C, x, y, a, length, wide, low, high, col0, col1, curl):
    """Blades, straws and needles, each lying over whatever it is higher than."""
    n = H.shape[0]
    for i in range(len(x)):
        px, py, ang = x[i], y[i], a[i]
        steps = int(length[i] * 1.6) + 1
        for s in range(steps):
            t = s / steps
            w = wide[i] * (1 - 0.75 * t * t)
            lift = low[i] + (high[i] - low[i]) * t
            r = int(w + 1.5)
            for dy in range(-r, r + 1):
                for dx in range(-r, r + 1):
                    d = np.sqrt(dx * dx + dy * dy) / (w + 0.3)
                    if d >= 1:
                        continue
                    h = lift + w * 0.8 * np.sqrt(1 - d * d)
                    u, v = int(px + dx) % n, int(py + dy) % n
                    if h > H[v, u]:
                        H[v, u] = h
                        for c in range(3):
                            C[v, u, c] = col0[i, c] * (1 - t) + col1[i, c] * t
            ang += curl[i] / steps
            px += np.cos(ang) / 1.6
            py += np.sin(ang) / 1.6


@njit(cache=True)
def _leaves(H, C, x, y, a, rx, ry, low, dome, tip, col):
    """Ovals, domed and tipped: leaves, pebbles, lumps."""
    n = H.shape[0]
    for i in range(len(x)):
        r = int(max(rx[i], ry[i]) + 1.5)
        c, s = np.cos(a[i]), np.sin(a[i])
        for dy in range(-r, r + 1):
            for dx in range(-r, r + 1):
                u, v = (dx * c + dy * s) / rx[i], (dy * c - dx * s) / ry[i]
                d = u * u + v * v
                if d >= 1:
                    continue
                h = low[i] + dome[i] * np.sqrt(1 - d) + tip[i] * u
                q, p = int(x[i] + dx) % n, int(y[i] + dy) % n
                if h > H[p, q]:
                    H[p, q] = h
                    for k in range(3):
                        C[p, q, k] = col[i, k]


class Surface:
    def __init__(self, seed, base, palette):
        """Starts from a bare relief and its colours."""
        self.r = np.random.default_rng(seed)
        self.H = np.array(base, float)
        self.C = np.array(palette, float)
        self.gloss = np.zeros((N, N))

    def at(self, count):
        return self.r.random(count) * N, self.r.random(count) * N

    def between(self, count, a, b):
        return self.r.random(count) * (b - a) + a

    def strokes(self, x, y, angle, length, wide, low, high, col0, col1, curl=0.0):
        full = lambda v: np.ascontiguousarray(np.broadcast_to(np.asarray(v, float), len(x)))
        cols = lambda c: np.ascontiguousarray(np.broadcast_to(np.asarray(c, float), (len(x), 3)))
        _strokes(self.H, self.C, full(x), full(y), full(angle), full(length), full(wide), full(low), full(high), cols(col0), cols(col1), full(curl))

    def leaves(self, x, y, angle, rx, ry, low, dome, tip, col):
        full = lambda v: np.ascontiguousarray(np.broadcast_to(np.asarray(v, float), len(x)))
        cols = np.ascontiguousarray(np.broadcast_to(np.asarray(col, float), (len(x), 3)))
        _leaves(self.H, self.C, full(x), full(y), full(angle), full(rx), full(ry), full(low), full(dome), full(tip), cols)

    def paint(self, deep, wash=0.7, dry=0.5, soft=1.0, wander=0.05, seed=9):
        """deep: how strongly the lamp picks out the relief. Returns the paint and the relief, at their final size."""
        h = blur(self.H, 0.7 * soft)
        fine, mid, broad = h - blur(h, 2.2), h - blur(h, 7), h - blur(h, 24)
        tell = lambda v: v / (np.percentile(np.abs(v), 92) + 1e-6)
        ridge = np.clip(tell(fine), -1.4, 1.4) * 0.45 + np.clip(tell(mid), -1.4, 1.4) * 0.4 + np.clip(tell(broad), -1.4, 1.4) * 0.25
        tone = 0.5 + np.where(ridge > 0, ridge * dry, ridge * wash) + (fractal(9, seed) - 0.5) * wander * 2
        tone = np.clip(tone, 0, 1)[..., None]
        base = np.clip(self.C, 0, 1)
        dark = base * (0.12 + 0.3 * base)
        light = np.clip((base * 0.72 + np.array([1.0, 0.93, 0.8]) * 0.28) * 1.2, 0, 1)
        col = np.where(tone < 0.5, dark + (base - dark) * tone * 2, base + (light - base) * (tone * 2 - 1))
        h = blur(self.H, 1.0 * soft)
        gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5 * deep
        gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5 * deep
        half = lambda a: a.reshape(KEEP, 2, KEEP, 2, -1).mean((1, 3))
        length = np.sqrt(gx * gx + gy * gy + 1)
        form = half(np.dstack([-gx / length * 0.5 + 0.5, -gy / length * 0.5 + 0.5, self.gloss]))
        return half(col ** 2.2) ** (1 / 2.2), form


# ---------------------------------------------------------------- masonry

def blocks(rows, widths, seed, gap, corner, warp=5.0, uneven=0.0, bond=False):
    """Courses of stones, as (how far in from its stone's edge, a number for each stone, where in the stone)."""
    r = np.random.default_rng(seed)
    y, x = np.mgrid[0:N, 0:N].astype(float)
    x = x + (fractal(10, seed + 1) - 0.5) * warp * 2
    y = y + (fractal(10, seed + 7) - 0.5) * warp * 2
    tops = np.arange(rows + 1) * N / rows
    tops[1:-1] += r.uniform(-uneven, uneven, rows - 1)
    ym = y % N
    row = np.clip(np.searchsorted(tops, ym, side="right") - 1, 0, rows - 1)
    inside, number = np.zeros((N, N)), np.zeros((N, N))
    u, v = np.zeros((N, N)), np.zeros((N, N))
    for i in range(rows):
        cuts, at = [], 0.0
        while at < N - widths[0] * 0.5:
            cuts.append(at)
            at += r.uniform(*widths)
        cuts = np.array(cuts) * N / at
        # No joint may sit over another, or it doesn't look like a wall that would stand.
        shift = (N / len(cuts) * 0.5 * (i % 2) if bond else r.uniform(0, N))
        m = row == i
        xm = (x[m] + shift) % N
        edges = np.append(cuts, N)
        j = np.clip(np.searchsorted(edges, xm, side="right") - 1, 0, len(cuts) - 1)
        x0, x1, y0, y1 = edges[j], edges[j + 1], tops[i], tops[i + 1]
        qx = np.minimum(xm - x0, x1 - xm) - gap
        qy = np.minimum(ym[m] - y0, y1 - ym[m]) - gap
        d = np.minimum(qx, qy)
        near = (qx < corner) & (qy < corner)
        d[near] = corner - np.hypot(corner - qx[near], corner - qy[near])
        inside[m] = d
        number[m] = i * 64 + j
        u[m], v[m] = (xm - x0) / (x1 - x0), (ym[m] - y0) / (y1 - y0)
    return inside, number.astype(int), u, v


def each(number, seed):
    """A random number for each stone, spread over all its texels."""
    return np.random.default_rng(seed).random(4096)[number]


@njit(cache=True)
def _facets(n, x, y, a, b, c):
    out = np.empty((n, n))
    for v in range(n):
        for u in range(n):
            best, second, h, g = 1e9, 1e9, 0.0, 0.0
            for i in range(len(x)):
                dx, dy = u - x[i], v - y[i]
                dx -= n * np.round(dx / n)
                dy -= n * np.round(dy / n)
                d = dx * dx + dy * dy
                t = a[i] * dx + b[i] * dy + c[i]
                if d < best:
                    best, second, h, g = d, best, t, h
                elif d < second:
                    second, g = d, t
            # Along the line between two facets they are mixed, so that it has no cliff in it.
            w = min(1.0, (np.sqrt(second) - np.sqrt(best)) / 7.0)
            out[v, u] = h * (0.5 + 0.5 * w) + g * (0.5 - 0.5 * w)
    return out


def chisel(seed, count=60, steep=1.0):
    """Flat facets, each leaning its own way, as a mason's chisel leaves them. About 0 to 1."""
    r = np.random.default_rng(seed)
    lean = steep / (N / np.sqrt(count))
    h = _facets(N, r.random(count) * N, r.random(count) * N, r.normal(0, lean, count), r.normal(0, lean, count), r.random(count) * 0.5)
    return (h - h.min()) / (h.max() - h.min())


def stone(rows, widths, seed, palette, gap=2.5, corner=7, rough=1.0, mortar="4a443e", uneven=6, warp=5):
    d, k, u, v = blocks(rows, widths, seed, gap, corner, warp, uneven)
    face = step(d, -1, 9)
    lean = (each(k, seed + 2) - 0.5) * (u - 0.5) + (each(k, seed + 3) - 0.5) * (v - 0.5)
    h = face * (11 + 5 * each(k, seed + 4) + lean * 12 + (chisel(seed + 5, 110) - 0.5) * 13 * rough) + fractal(40, seed + 6, 2) * 2.2
    chip = fractal(16, seed + 8, 3)
    h -= step(chip, 0.66, 0.8) * face * 8 * step(18 - d, 0, 14)       # corners knocked off
    crack = np.abs(fractal(5, seed + 12, 4) - 0.5)
    h -= (1 - step(crack, 0.0, 0.012)) * 4 * (each(k, seed + 13) > 0.6) * face
    c = pick(palette, each(k, seed + 9) * 0.75 + fractal(12, seed + 10) * 0.35)
    c = c * step(d, -2, 3)[..., None] + rgb(mortar) * (1 - step(d, -2, 3)[..., None])
    s = Surface(seed, h, c)
    # Lichen, and green where the damp gets in.
    moss = step(fractal(7, seed + 20), 0.62, 0.8) * step(9 - d, 0, 8) * 0.55
    s.C += (rgb("6b7440") - s.C) * moss[..., None]
    return s


# ---------------------------------------------------------------- the surfaces

def turf(seed, blades, palette, ground, bare, straw=0.12, stones=170, tall=1.0, root=0.5):
    """Static grass, on sand and ballast. `root`: how dark the blades are at the foot."""
    lumps = fractal(5, seed) * 9
    s = Surface(seed, lumps + fractal(60, seed + 1, 2) * 3, pick(ground, fractal(20, seed + 2)))
    x, y = s.at(stones)
    size = np.minimum(s.r.gamma(3.0, 1.3, stones) + 2, 9)
    s.leaves(x, y, s.r.random(stones) * 6.3, size, size * s.between(stones, 0.6, 1), lumps[y.astype(int), x.astype(int)] + 1, size * 0.8, 0,
             pick(rgb("7c7264", "9a9080", "b0a690"), s.r.random(stones)))
    grown = fractal(6, seed + 3)
    lie = fractal(4, seed + 4, 2) * 9
    x, y = s.at(blades)
    xi, yi = x.astype(int), y.astype(int)
    keep = grown[yi, xi] + s.r.random(blades) * 0.25 > bare
    x, y, xi, yi = x[keep], y[keep], xi[keep], yi[keep]
    m = len(x)
    hue = np.clip(fractal(4, seed + 5)[yi, xi] * 0.8 + s.r.random(m) * 0.35 - 0.05, 0, 1)
    tip = pick(palette, hue)
    dry = s.r.random(m) < straw
    tip[dry] = pick(rgb("9c8a4a", "c0aa62"), s.r.random(dry.sum()))
    low = lumps[yi, xi] + s.between(m, 0, 3)
    s.strokes(x, y, lie[yi, xi] + s.r.normal(0, 0.75, m), s.between(m, 7, 17) * tall, s.between(m, 0.9, 1.7), low, low + s.between(m, 4, 14), tip * root, tip, s.r.normal(0, 0.7, m))
    return s


def grass():
    # The one surface that fills the picture. From across the table its blades are finer than a pixel, and strong contrast
    # between them would fizz whenever the camera turned.
    return turf(1, 24000, rgb("55722a", "617e2e", "6e8a36", "7c943e"), rgb("5a4c2c", "6a5c36", "7a6a42"), 0.12, straw=0.06, stones=60, root=0.72).paint(0.2, 0.3, 0.14, 1.5)


def scrub():
    return turf(11, 12500, rgb("747a34", "8c8640", "a08e48", "6a7838"), rgb("6a5230", "8a6e42", "a08654"), 0.46, 0.4, 700).paint(0.38, 0.52, 0.36)


def forest():
    s = Surface(21, fractal(5, 21) * 10, pick(rgb("2c2416", "4a3a22", "3c3a1e"), fractal(9, 22)))
    m = 5200
    x, y = s.at(m)
    col = pick(rgb("4e3a1e", "7a4e24", "94652c", "6a6a2c", "46561f", "8a4a20"), s.r.random(m))
    size = s.between(m, 4, 9)
    s.leaves(x, y, s.r.random(m) * 6.3, size, size * 0.5, fractal(5, 21)[y.astype(int), x.astype(int)] * 10 + s.between(m, 0, 7), 2.0, s.r.normal(0, 1.6, m), col)
    x, y = s.at(150)
    s.strokes(x, y, s.r.random(150) * 6.3, s.between(150, 20, 60), s.between(150, 1.2, 2.6), 12, 15, rgb("4a3826"), rgb("6e5840"), s.r.normal(0, 0.8, 150))
    m = 4200
    x, y = s.at(m)
    keep = fractal(4, 25)[y.astype(int), x.astype(int)] > 0.52
    x, y = x[keep], y[keep]
    col = pick(rgb("3a5220", "587030"), s.r.random(len(x)))
    s.strokes(x, y, s.r.random(len(x)) * 6.3, s.between(len(x), 5, 12), 1.2, 9, 19, col * 0.5, col, 0.4)
    return s.paint(0.45, 0.62, 0.42)


GREYS = rgb("6c6a68", "827e78", "918b80", "a29a8a", "7e8084", "8f8878")


def flags():
    s = stone(4, (96, 190), 31, rgb("77736e", "8b867d", "9b9485", "868686"), 2.5, 9, 0.6, uneven=10, warp=6)
    return s.paint(0.34, 0.6, 0.42)


def walls():
    return stone(6, (70, 150), 51, GREYS, 3.0, 9, 1.0, uneven=7).paint(0.46, 0.68, 0.5)


def rock():
    h = chisel(171, 22) * 34 + chisel(172, 130) * 12 + fractal(50, 173, 2) * 2.5
    s = Surface(171, h, pick(GREYS, fractal(6, 175)))
    return s.paint(0.4, 0.66, 0.5)


def timber(boards, seed, palette, gap, upright=False, nails=True, worn=1.0, depth=0.4, gloss=0.0, dry=0.5):
    y, x = np.mgrid[0:N, 0:N].astype(float)
    r = np.random.default_rng(seed)
    wide = N / boards
    edge = y + (fractal(6, seed + 1) - 0.5) * 5 * worn
    k = np.floor((edge % N) / wide).astype(int)
    d = np.minimum((edge % N) - k * wide, (k + 1) * wide - edge % N)
    slide = r.integers(0, N, boards)[k]
    # Grain is noise drawn out along the board, wandering round the knots.
    bend = (fractal(3, seed + 2, 3) - 0.5) * 60
    rows, cols = (y + bend) % N, ((x + slide) / 14) % N
    fine = map_coordinates(noise(128, seed + 3), [rows, cols], order=1, mode="wrap")
    wide_ = map_coordinates(noise(40, seed + 4), [rows, cols], order=1, mode="wrap")
    grain = fine * 0.55 + wide_ * 0.45
    face = step(d, 0.5, 5)
    h = face * (8 + 3 * r.random(boards)[k] + grain * 6 * worn)
    c = pick(palette, r.random(boards)[k] * 0.55 + grain * 0.55)
    s = Surface(seed, h, c * (0.35 + 0.65 * face[..., None]))
    if boards > 1 and nails:
        for i in range(boards):
            cut = r.uniform(30, N - 30)
            near = np.abs((x - cut + N / 2) % N - N / 2)
            s.H[k == i] -= ((1 - step(near, 1, 4)) * 9)[k == i]
            for side in (-9, 9):
                for part in (0.28, 0.72):
                    s.leaves(np.array([cut + side]), np.array([(i + part) * wide]), 0, 3.0, 3.0, 14, 2.5, 0, rgb("4a4646"))
    s.gloss[:] = gloss
    if upright:
        s.H, s.C, s.gloss = s.H.T, s.C.transpose(1, 0, 2), s.gloss.T
    return s.paint(depth, 0.66, dry)


def floorboards():
    return timber(6, 41, rgb("6a4426", "875a32", "a07040"), 3, gloss=0.12)


def palisade():
    return timber(5, 151, rgb("65492a", "80603a", "a07e50"), 3, True, worn=1.7, depth=0.46)


def oak():
    return timber(2, 161, rgb("3c2818", "543823", "6b4a30"), 2, nails=False, worn=1.8, depth=0.5)


def tabletop():
    return timber(3, 121, rgb("3e2415", "4d2d1a", "5c3820"), 2, nails=False, worn=0.35, depth=0.12, gloss=0.42, dry=0.25)


def plaster():
    h = fractal(6, 61, 5) * 12 + fractal(40, 62, 2) * 1.6
    crack = np.abs(fractal(3, 63, 5) - 0.5)
    h -= (1 - step(crack, 0, 0.01)) * 5
    s = Surface(61, h, pick(rgb("bfae8a", "d2c29c", "e0d2ae"), fractal(5, 64)))
    x, y = s.at(260)
    s.strokes(x, y, s.r.random(260) * 6.3, s.between(260, 8, 20), 0.8, 9, 11, rgb("b89a58"), rgb("d0b470"), 0.3)
    return s.paint(0.3, 0.55, 0.35)


def straw_roof():
    """Thatch: bundles laid in courses, each hanging over the one below."""
    s = Surface(71, np.zeros((N, N)), np.full((N, N, 3), 0.2))
    rows = 4
    for i in range(rows):
        m = 5200
        x = s.r.random(m) * N
        sag = np.sin(x / N * 6.283 * 6 + i * 2.1) * 7 + np.sin(x / N * 6.283 * 14 + i) * 3
        y = i * N / rows + s.between(m, -10, 96)
        col = pick(rgb("8a6a30", "ab8740", "c6a556", "d8bc6e", "93763c"), s.r.random(m) * 0.7 + 0.3 * s.r.random(m))
        # A straw starts under the course above and comes proud at its foot.
        part = (y - i * N / rows) / 96
        s.strokes(x, y + sag, 1.571 + s.r.normal(0, 0.1, m), s.between(m, 26, 46), s.between(m, 1.0, 1.7), 2 + 16 * part, 9 + 18 * part, col * 0.62, col, s.r.normal(0, 0.12, m))
    return s.paint(0.34, 0.68, 0.4)


def tiles(seed, palette, rows, widths, corner, thick, rough, gloss=0.0, curl=0.0):
    d, k, u, v = blocks(rows, widths, seed, 1.2, corner, 2.5, 0)
    face = step(d, -0.5, 3)
    h = face * (6 + thick * v + 4 * (each(k, seed + 1) - 0.5) + (each(k, seed + 2) - 0.5) * 9 * (u - 0.5) + curl * (2 * u - 1) ** 2)
    h += face * fractal(26, seed + 3, 3) * rough
    c = pick(palette, each(k, seed + 4) * 0.8 + fractal(10, seed + 5) * 0.3)
    s = Surface(seed, h, c * (0.3 + 0.7 * face[..., None]))
    moss = step(fractal(6, seed + 6), 0.66, 0.85) * 0.5
    s.C += (rgb("66703c") - s.C) * moss[..., None]
    s.gloss[:] = gloss
    return s


def slate():
    return tiles(81, rgb("465061", "566274", "687488", "5a5c6c"), 8, (42, 74), 5, 13, 3.5, 0.18).paint(0.4, 0.66, 0.5)


def shingle():
    return tiles(91, rgb("5a4028", "755433", "8f6b42", "6d5a44"), 7, (36, 66), 3, 13, 7, curl=2).paint(0.42, 0.66, 0.5)


def water():
    y, x = np.mgrid[0:N, 0:N].astype(float)
    wx, wy = (fractal(4, 101) - 0.5) * 150, (fractal(4, 102) - 0.5) * 150
    a = map_coordinates(fractal(6, 103, 3), [(y + wy) % N, (x + wx) % N], order=1, mode="wrap")
    h = (1 - np.abs(a - 0.5) * 2) ** 2 * 13 + fractal(7, 104, 2) * 14
    h = blur(h, 4)
    s = Surface(101, h, pick(rgb("16384a", "1f5266", "2c6c7e", "3d8590"), blur(a, 5) * 0.7 + fractal(3, 105) * 0.35))
    s.gloss[:] = 1.0
    return s.paint(0.4, 0.26, 0.13, 3.0)


def ash():
    d, k, _, _ = blocks(9, (40, 80), 111, 1.5, 8, 14, 10)
    s = Surface(111, step(d, -1, 8) * (6 + 5 * each(k, 112)) + fractal(20, 113, 4) * 12, pick(rgb("1c1817", "2c2624", "3e3834"), fractal(9, 114)))
    m = 900
    x, y = s.at(m)
    size = s.between(m, 2, 6)
    s.leaves(x, y, s.r.random(m) * 6.3, size, size * 0.6, 8 + s.between(m, 0, 5), 3, 0, pick(rgb("171413", "4c4541", "6e6660"), s.r.random(m)))
    return s.paint(0.42, 0.6, 0.42)


def baize():
    s = Surface(131, fractal(80, 131, 2) * 3 + fractal(5, 132) * 2, pick(rgb("17402c", "1b4833"), fractal(6, 133)))
    m = 9000
    x, y = s.at(m)
    s.strokes(x, y, s.r.random(m) * 6.3, s.between(m, 4, 9), 0.7, 1, 4, rgb("174029"), rgb("23573d"), 1.0)
    return s.paint(0.16, 0.3, 0.2)


def earth():
    """The cut side of a tile: soil with stones in it."""
    s = Surface(141, fractal(7, 141, 5) * 14, pick(rgb("3e2c1c", "553d27", "6d5236"), fractal(8, 142)))
    m = 420
    x, y = s.at(m)
    size = s.r.gamma(3.0, 2.4, m) + 2
    s.leaves(x, y, s.r.normal(0, 0.5, m), size, size * s.between(m, 0.5, 0.9), 5, size * 0.9, 0, pick(rgb("5e5144", "80705c", "998a72", "6a4e34"), s.r.random(m)))
    return s.paint(0.42, 0.64, 0.44)


def foliage(seed, palette, count, size):
    """Clump foliage: a mass of torn, leafy sponge."""
    s = Surface(seed, fractal(9, seed, 3) * 26, pick(palette, fractal(7, seed + 1) * 0.5) * 0.45)
    x, y = s.at(count)
    lift = s.H[y.astype(int), x.astype(int)]
    r = s.between(count, *size)
    col = pick(palette, np.clip(fractal(5, seed + 2)[y.astype(int), x.astype(int)] * 0.6 + s.r.random(count) * 0.45, 0, 1))
    s.leaves(x, y, s.r.random(count) * 6.3, r, r * 0.6, lift + s.between(count, 0, 8), 2.4, s.r.normal(0, 2.4, count), col)
    return s


def leaves():
    return foliage(181, rgb("35531f", "4b6d28", "64863a", "809a48"), 7800, (4, 8)).paint(0.42, 0.74, 0.46)


def needles():
    s = Surface(191, fractal(8, 191, 3) * 18, pick(rgb("1c2e1c", "263c24"), fractal(6, 192)))
    m = 13000
    x, y = s.at(m)
    col = pick(rgb("264a2c", "35603a", "4b7748", "5f8a52"), s.r.random(m))
    low = s.H[y.astype(int), x.astype(int)] + s.between(m, 0, 4)
    s.strokes(x, y, 1.571 + s.r.normal(0, 0.75, m), s.between(m, 8, 18), 1.1, low, low + 9, col * 0.5, col, s.r.normal(0, 0.4, m))
    return s.paint(0.4, 0.74, 0.46)


def bark():
    x = np.mgrid[0:N, 0:N][1].astype(float)
    a = map_coordinates(fractal(16, 201, 3), [np.mgrid[0:N, 0:N][0] / 4.0 % N, (x + (fractal(5, 202) - 0.5) * 60) % N], order=1, mode="wrap")
    s = Surface(201, (1 - np.abs(a - 0.5) * 2) ** 1.5 * 24 + fractal(30, 203, 2) * 3, pick(rgb("4a3a2a", "665340", "7c6a54"), fractal(8, 204)))
    return s.paint(0.42, 0.68, 0.5)


def iron():
    s = Surface(211, np.zeros((N, N)), pick(rgb("34343a", "46464e", "56565e"), fractal(6, 212)))
    x, y = s.at(900)       # hammer marks
    size = s.between(900, 12, 26)
    s.leaves(x, y, s.r.random(900) * 6.3, size, size * 0.8, s.between(900, 0, 4), 3, 0, pick(rgb("3a3a40", "4c4c54"), s.r.random(900)))
    rust = step(fractal(7, 213), 0.6, 0.85) * 0.5
    s.C += (rgb("7a4428") - s.C) * rust[..., None]
    s.gloss[:] = 0.55
    return s.paint(0.3, 0.35, 0.3)


# In the order of the list in view/board_builder.gd.
ALL = [("grass", grass), ("scrub", scrub), ("forest", forest), ("flags", flags), ("boards", floorboards), ("stone", walls), ("daub", plaster), ("thatch", straw_roof),
       ("slate", slate), ("shingle", shingle), ("water", water), ("ash", ash), ("table", tabletop), ("baize", baize), ("earth", earth), ("planks", palisade),
       ("rock", rock), ("oak", oak), ("leaves", leaves), ("needles", needles), ("bark", bark), ("iron", iron)]


def make(name):
    return dict(ALL)[name]()


def main():
    from concurrent.futures import ProcessPoolExecutor
    want = sys.argv[1:]
    names = want or [n for n, _ in ALL]
    with ProcessPoolExecutor(min(4, len(names))) as pool:
        done = list(pool.map(make, names))
    whole = [np.full((KEEP * SIDE, KEEP * SIDE, 3), v) for v in (0.5, (0.5, 0.5, 0.0))]
    for i, pair in enumerate(done):
        at = i if want else [n for n, _ in ALL].index(names[i])
        y, x = at // SIDE * KEEP, at % SIDE * KEEP
        for sheet, one in zip(whole, pair):
            sheet[y:y + KEEP, x:x + KEEP] = one
    for sheet, name in zip(whole, ("board", "board_form")):
        im = Image.fromarray(np.clip(np.round(sheet * 255), 0, 255).astype(np.uint8))
        im.save(name + ".webp" if want else os.path.join(OUT, name + ".webp"), quality=92, method=6)


if __name__ == "__main__":
    main()
