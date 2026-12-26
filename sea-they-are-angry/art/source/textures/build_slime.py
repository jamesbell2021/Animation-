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

And three of the pools again as they lie, for the story to throw on uneven ground
(slime_pool_0..2.png with the way each faces in _n, FX.pool): white where it's thin, darker
where it's deep and clotted, to be coloured by the creature.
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


def away(inside):
    """How far each point is from the edge of `inside`, in widths of a shape: less than
    nothing within it. (Along each row first, then the nearest over all the rows.)"""
    def to(mask):
        g = np.full((N, N), 1.0e4)
        run = np.full(N, 1.0e4)
        for x in range(N):
            run = np.where(mask[:, x], 0.0, run + 1.0)
            g[:, x] = run
        run = np.full(N, 1.0e4)
        for x in range(N - 1, -1, -1):
            run = np.where(mask[:, x], 0.0, run + 1.0)
            g[:, x] = np.minimum(g[:, x], run)
        y = np.arange(N, dtype=float)
        return np.stack([np.sqrt(np.min(g * g + ((y - k) ** 2)[:, None], 0)) for k in range(N)])
    return (np.where(inside, 0.5, -0.5) - to(~inside) + to(inside)) / N


def run_together(drops, seed, wander=0.020):
    """The drops (x, y, across, along) as one liquid: near ones neck into each other, and the
    edge of it all wanders. Nothing's drawn as a line: a line with a round end is a limb, and
    a fan of thin ones is a tuft of grass."""
    x = XX + wander * fbm(seed + 1, 2.0, 2, 14)
    y = YY + wander * fbm(seed + 2, 2.0, 2, 14)
    f = np.zeros((N, N))
    for cx, cy, a, b in drops:
        f += np.exp(-((x - cx) / a) ** 2 - ((y - cy) / b) ** 2)
    return away(f > 0.5)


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
    out = []
    # The body of it, lopsided; gouts round that, some run back into it; and drops.
    lean = r.random() * 2 * np.pi
    for _ in range(9):
        a, far, q = r.random() * 2 * np.pi, r.uniform(0.02, 0.15), r.uniform(0.065, 0.115)
        out.append((0.5 + np.cos(a) * far + 0.03 * np.cos(lean), 0.5 + np.sin(a) * far + 0.03 * np.sin(lean), q, q * r.uniform(0.8, 1.2)))
    for _ in range(15):
        a, far, q = lean + r.normal(0, 1.6), r.uniform(0.20, 0.34), 0.016 + 0.040 * r.random() ** 1.6
        out.append((0.5 + np.cos(a) * far, 0.5 + np.sin(a) * far, q, q * r.uniform(0.8, 1.25)))
    for _ in range(26):
        a, far, q = r.random() * 2 * np.pi, r.uniform(0.27, 0.45), 0.007 + 0.013 * r.random() ** 2.0
        out.append((0.5 + np.cos(a) * far, 0.5 + np.sin(a) * far, q, q))
    return finish(run_together(out, seed), seed)


def smear(seed):
    r = np.random.default_rng(seed)
    out = []
    # Where it hit; then what was thrown on from there, in jets that thin and part into
    # gobbets as they go. (On the ground it's 0.42 as wide as it's long: round here is long
    # there, the way it went.)
    for _ in range(7):
        q = r.uniform(0.08, 0.13)
        out.append((0.5 + r.normal(0, 0.12), 0.17 + r.uniform(-0.03, 0.09), q, q * 0.62))
    for _ in range(6):
        x, y, q = 0.5 + r.uniform(-0.30, 0.30), 0.22, r.uniform(0.060, 0.095)
        drift, fades, last = r.normal(0, 0.012), r.uniform(0.76, 0.88), r.uniform(0.55, 0.92)
        while y < last and q > 0.012:
            out.append((x, y, q, q * r.uniform(0.75, 1.05)))
            y += q * r.uniform(0.75, 1.0) + 0.10 * max(0.0, y - 0.30)
            x += drift + r.normal(0, 0.012)
            q *= fades * r.uniform(0.85, 1.12)
    for _ in range(20):
        q = 0.010 + 0.022 * r.random() ** 2.0
        out.append((r.uniform(0.12, 0.88), 0.36 + 0.56 * r.random() ** 0.7, q, q * 0.9))
    return finish(run_together(out, seed, 0.016), seed)


def spatter(seed):
    r = np.random.default_rng(seed)
    out = []
    for _ in range(84):
        a, far, q = r.random() * 2 * np.pi, 0.42 * r.random() ** 0.62, 0.008 + 0.040 * r.random() ** 3.2
        out.append((0.5 + np.cos(a) * far, 0.5 + np.sin(a) * far, q, q * r.uniform(0.75, 1.3)))
    return finish(run_together(out, seed, 0.014), seed)


def lying(cell, seed):
    """One pool as a picture of itself and a picture of the way it faces."""
    big = 2 * N
    up = lambda c: np.asarray(Image.fromarray(c.astype(np.float32)).resize((big, big), Image.BICUBIC), float)
    a, clot = up(cell[..., 3]), up(cell[..., 2])
    step = lambda lo, hi, v: (lambda t: t * t * (3 - 2 * t))(np.clip((v - lo) / (hi - lo), 0, 1))
    there, deep = step(0.485, 0.515, a), step(0.5, 0.70, a)
    skin = up(fbm(seed + 70, 2.0, 4, 26))
    light = (1 - 0.44 * deep) * (1 - 0.45 * step(0.55, 0.85, clot) * deep) * (1 + 0.55 * skin * deep)
    light = np.clip(light, 0, 1) ** (1 / 2.2)
    look = np.stack([light, light, light, there * (0.62 + 0.34 * deep)], -1)
    # (Slow swells in its skin, as well as its edge and its blisters; gentle ones, or under a
    # lamp from one side it's full of black gashes.)
    gy, gx = np.gradient(fbm(seed + 70, 2.0, 3, 14), 1.0 / N)
    nx, ny = (cell[..., 0] * 2 - 1) * 0.5 - gx * 0.014, (cell[..., 1] * 2 - 1) * 0.5 + gy * 0.014
    nz = np.sqrt(np.clip(1 - nx * nx - ny * ny, 0.05, 1))
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    return look, np.stack([nx / ln, ny / ln, nz / ln], -1) * 0.5 + 0.5


def save(picture, name, kind):
    Image.fromarray((np.clip(picture, 0, 1) * 255 + 0.5).astype(np.uint8), kind).save(os.path.join(OUT, name), optimize=True)


if __name__ == "__main__":
    cells = [pool(11), pool(23), pool(37), pool(59), smear(71), smear(83), spatter(97), spatter(103)]
    sheet = np.concatenate([np.concatenate(cells[:4], 1), np.concatenate(cells[4:], 1)], 0)
    save(sheet, "slime.png", "RGBA")
    for i, (k, seed) in enumerate(((0, 11), (1, 23), (3, 59))):
        look, faces = lying(cells[k], seed)
        save(look, "slime_pool_%d.png" % i, "RGBA")
        save(faces, "slime_pool_%d_n.png" % i, "RGB")
    print("WROTE", os.path.join(OUT, "slime.png"), sheet.shape)
