#!/usr/bin/env python3
"""Paints the small textures: sprites, dice, heraldry and the window frame. The board is painted by make_scenery.py, the
room by make_room.py and the figures by tools/miniatures.

    python3 tools/make_textures.py

paint.png  256x256, 8x8 cells of 32: swatches for small props (top two rows) and heraldry (the rest)
sprites.webp 1024x1024, 4x4 cells of 256: flames, smoke, stars, sparks
props.png  128x128, 2x2 cells of 64: rulebook pages, box lid, tin label
dice.png   512x512, 4x4 cells of 128: the shapes of the ten numbers on the die
panel.png  window frame for the interface, a 9-slice
Paint over any of them by hand and keep your version: nothing regenerates them for you.
"""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage

OUT = os.path.join(os.path.dirname(__file__), "..", "textures")
rng = np.random.default_rng(1481)
BAYER = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16.0 - 0.47


def noise(n, cells, seed):
    """Tiling value noise, 0..1."""
    r = np.random.default_rng(seed)
    g = r.random((cells, cells))
    t = np.arange(n) * cells / n
    i = t.astype(int)
    f = t - i
    f = f * f * (3 - 2 * f)
    a = g[np.ix_(i % cells, i % cells)]
    b = g[np.ix_(i % cells, (i + 1) % cells)]
    c = g[np.ix_((i + 1) % cells, i % cells)]
    d = g[np.ix_((i + 1) % cells, (i + 1) % cells)]
    fx, fy = f[None, :], f[:, None]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy


def fractal(n, cells, seed):
    v = noise(n, cells, seed) * 0.5 + noise(n, cells * 2, seed + 1) * 0.3 + noise(n, cells * 4, seed + 2) * 0.2
    return (v - v.min()) / (v.max() - v.min())


def ramp(v, colours):
    """Map 0..1 onto a palette with ordered dithering between neighbours."""
    pal = np.array([[int(c[i:i + 2], 16) for i in (0, 2, 4)] for c in colours])
    n = v.shape[0]
    d = np.tile(BAYER, (n // 4, v.shape[1] // 4))
    i = np.clip(np.floor(v * (len(pal) - 1) + 0.5 + d * 0.8), 0, len(pal) - 1).astype(int)
    return pal[i].astype(np.uint8)


# ---- figures: greyscale-ish swatches, tinted by vertex colour ----

def grey(v, lo=0.72, hi=1.0, steps=6):
    q = np.floor(np.clip(v, 0, 1) * steps) / steps
    a = np.clip((lo + (hi - lo) * q) * 255, 0, 255).astype(np.uint8)
    return np.dstack([a, a, a])


def charge(kind, field, gold):
    """One shield, 32x32, drawn large so it reads at a few pixels."""
    im = Image.new("RGB", (32, 32), field)
    d = ImageDraw.Draw(im)
    dark = tuple(int(c * 0.55) for c in gold)
    if kind == 0:
        d.rectangle((13, 0, 18, 31), fill=gold); d.rectangle((0, 11, 31, 16), fill=gold)
    elif kind == 1:
        d.polygon([(0, 24), (16, 8), (31, 24), (31, 31), (16, 16), (0, 31)], fill=gold)
    elif kind == 2:
        d.polygon([(0, 0), (9, 0), (31, 22), (31, 31), (22, 31), (0, 9)], fill=gold)
    elif kind == 3:
        d.rectangle((0, 11, 31, 20), fill=gold)
    elif kind == 4:
        d.rectangle((0, 0, 15, 15), fill=gold); d.rectangle((16, 16, 31, 31), fill=gold)
    elif kind == 5:
        d.line((0, 0, 31, 31), fill=gold, width=7); d.line((31, 0, 0, 31), fill=gold, width=7)
    elif kind == 6:
        for x in (3, 13, 23):
            d.rectangle((x, 0, x + 5, 31), fill=gold)
    elif kind == 7:  # lion rampant, near enough
        d.polygon([(10, 28), (12, 18), (8, 14), (13, 12), (13, 6), (20, 4), (23, 9), (19, 12), (25, 15), (19, 17), (21, 23), (25, 28), (18, 28), (16, 23), (14, 28)], fill=gold)
        d.line((10, 22, 5, 16, 7, 8), fill=gold, width=2)
        d.point((19, 7), fill=dark)
    elif kind == 8:  # three roundels
        for c in ((9, 9), (23, 9), (16, 21)):
            d.ellipse((c[0] - 4, c[1] - 4, c[0] + 4, c[1] + 4), fill=gold, outline=dark)
    elif kind == 9:  # fleur-de-lis
        d.polygon([(16, 3), (20, 11), (16, 22), (12, 11)], fill=gold)
        d.arc((3, 9, 14, 22), 150, 20, fill=gold, width=3); d.arc((18, 9, 29, 22), 160, 30, fill=gold, width=3)
        d.rectangle((9, 19, 23, 21), fill=gold); d.polygon([(16, 20), (20, 28), (12, 28)], fill=gold)
    elif kind == 10:
        d.rectangle((0, 0, 31, 11), fill=gold)
        for x in (5, 14, 23):
            d.rectangle((x, 4, x + 3, 7), fill=field)
    elif kind == 11:
        d.polygon([(16, 2), (29, 16), (16, 29), (3, 16)], fill=gold); d.polygon([(16, 9), (22, 16), (16, 22), (10, 16)], fill=field)
    elif kind == 12:
        for y in range(4):
            for x in range(4):
                if (x + y) % 2:
                    d.rectangle((x * 8, y * 8, x * 8 + 7, y * 8 + 7), fill=gold)
    elif kind == 13:  # tower
        d.rectangle((9, 12, 22, 27), fill=gold)
        for x in (8, 14, 20):
            d.rectangle((x, 6, x + 3, 12), fill=gold)
        d.rectangle((14, 20, 17, 27), fill=dark)
    elif kind == 14:
        d.rectangle((0, 0, 15, 31), fill=gold)
    else:  # crescent
        d.ellipse((5, 5, 27, 27), fill=gold); d.ellipse((9, 1, 25, 18), fill=field)
    a = np.array(im).astype(float)
    a *= (0.88 + 0.12 * fractal(32, 5, 700 + kind))[:, :, None]
    a[-3:] *= 0.8
    return a.astype(np.uint8)


def paint():
    n = 32
    c = {}
    c[0] = grey(fractal(n, 5, 201), 0.86)                                    # plain enamel
    y, x = np.mgrid[0:n, 0:n]
    mail = np.where((x + (y // 2 % 2) * 2) % 4 < 2, 0.95, 0.35) * np.where(y % 2, 1.0, 0.75)
    c[1] = grey(mail, 0.45, 1.0)                                             # mail
    c[2] = grey(0.45 + 0.55 * np.abs(np.sin(y / 32 * np.pi * 2)) * (0.8 + 0.2 * fractal(n, 6, 203)), 0.6, 1.0, 9)  # plate
    folds = 0.5 + 0.5 * np.sin(x / 32 * np.pi * 8 + noise(n, 4, 205) * 2)
    c[3] = grey(folds, 0.72)                                                 # cloth folds
    c[4] = grey(fractal(n, 9, 207), 0.68)                                    # leather
    v = np.random.default_rng(209).random((n, 1)) * np.ones((1, n))
    c[5] = grey(v * 0.6 + fractal(n, 8, 209) * 0.4, 0.66)                    # wood grain
    f = Image.new("RGB", (n, n), (226, 172, 134))                            # a face, looking out of the front
    d = ImageDraw.Draw(f)
    d.rectangle((0, 0, 31, 6), fill=(196, 142, 108))
    for ex in (9, 20):
        d.rectangle((ex - 1, 10, ex + 4, 11), fill=(98, 62, 42))
        d.rectangle((ex, 13, ex + 2, 15), fill=(250, 244, 232)); d.rectangle((ex + 1, 13, ex + 2, 15), fill=(36, 28, 30))
    d.polygon([(16, 13), (18, 20), (13, 20)], fill=(204, 144, 108))
    d.rectangle((11, 24, 20, 25), fill=(140, 66, 56))
    d.rectangle((0, 28, 31, 31), fill=(188, 132, 100))
    c[6] = np.array(f)
    b = f.copy(); d = ImageDraw.Draw(b)                                       # the same face, bearded
    d.polygon([(4, 18), (11, 21), (21, 21), (28, 18), (28, 31), (4, 31)], fill=(98, 62, 36)); d.rectangle((12, 24, 19, 25), fill=(150, 78, 66))
    c[7] = np.array(b)
    c[8] = grey(np.where(rng.random((n, n)) < 0.5, 1.0, 0.0) * 0.7 + 0.3 * fractal(n, 8, 211), 0.55)  # flock
    c[9] = grey(fractal(n, 4, 213), 0.76)                                    # horse hide
    q = np.random.default_rng(215).random((n, n)); q = (q + np.roll(q, 1, 0) + np.roll(q, 2, 0)) / 3
    c[10] = grey(q, 0.5)                                                     # hair, straw
    quilt = np.where((x % 8 == 0), 0.0, 1.0) * np.where(y % 16 == 0, 0.4, 1.0)
    c[11] = grey(quilt, 0.6)                                                 # quilted gambeson
    c[12] = grey(np.full((n, n), 0.0), 0.06, 0.1)                            # darkness inside helms and barrels
    c[13] = grey(fractal(n, 7, 217), 0.55, 0.95)                             # bare lead
    img = np.zeros((256, 256, 3), np.uint8)
    for i, cell in c.items():
        yy, xx = divmod(i, 8)
        img[yy * 32:yy * 32 + 32, xx * 32:xx * 32 + 32] = cell
    for i in range(16):
        for side, (field, gold) in enumerate((((170, 34, 30), (236, 190, 84)), ((36, 66, 148), (226, 226, 214)))):
            k = 16 + side * 16 + i
            yy, xx = divmod(k, 8)
            img[yy * 32:yy * 32 + 32, xx * 32:xx * 32 + 32] = charge(i, field, gold)
    Image.fromarray(img).save(os.path.join(OUT, "paint.png"))


def sprites():
    """Cotton wool, teased out and painted: what a wargamer glues to a burning house and to the mouth of a gun."""
    n = 256
    img = np.zeros((4 * n, 4 * n, 4), float)
    y, x = (np.mgrid[0:n, 0:n] + 0.5) / n
    smooth = lambda a, b, v: (lambda t: t * t * (3 - 2 * t))(np.clip((v - a) / (b - a), 0, 1))

    def put(k, rgb, a):
        yy, xx = divmod(k, 4)
        img[yy * n:yy * n + n, xx * n:xx * n + n] = np.dstack([np.broadcast_to(rgb, (n, n, 3)) if np.ndim(rgb) == 1 else rgb, a])

    def paint(v, stops):
        at = np.linspace(0, 1, len(stops))
        return np.dstack([np.interp(v, at, [c[i] / 255 for c in stops]) for i in range(3)])

    def relief(h, strength):
        """How much a height map catches a lamp up and to the left."""
        gy, gx = np.gradient(h)
        nx, ny = -gx * n * strength, -gy * n * strength
        return (nx * -0.45 + ny * -0.62 + 0.64) / np.sqrt(nx * nx + ny * ny + 1)

    def bend(f, seed, much):
        """The same field, read through a wandering lens."""
        g = np.arange(n)
        dx = (fractal(n, 4, seed) - 0.5) * much * n
        dy = (fractal(n, 4, seed + 9) - 0.5) * much * n
        yy, xx = np.meshgrid(g, g, indexing="ij")
        return ndimage.map_coordinates(f, [yy + dy, xx + dx], order=1, mode="nearest")

    up = 1 - y
    for f in range(4):                                                       # four frames of flame
        r = np.random.default_rng(700 + f)
        heat = np.zeros((n, n))
        # A tall tongue in the middle and lower ones either side, all leaning on the same draught.
        for t, (cx, tall, wide) in enumerate([(0.5, 0.93, 0.2), (0.35, 0.66, 0.15), (0.66, 0.72, 0.15), (0.23, 0.42, 0.11), (0.78, 0.45, 0.11), (0.45, 0.5, 0.18), (0.58, 0.46, 0.18)]):
            tall *= r.uniform(0.86, 1.04)
            sway = np.sin(up * 7.5 + f * 1.6 + t * 1.3) * 0.075 * up + r.uniform(-0.03, 0.03) * up
            along = np.clip(up / tall, 0, 1)
            girth = wide * (0.62 + 1.5 * along) * (1 - along) ** 0.85 + 1e-4       # fat low down, drawn out to a point
            heat = np.maximum(heat, (1 - np.abs(x - cx - sway) / girth) * (1 - along * 0.55) * (up < tall))
        heat = bend(heat, 720 + f * 3, 0.055)
        strands = ndimage.map_coordinates(fractal(n, 12, 740 + f), np.meshgrid(np.arange(n) / 3.0, np.arange(n), indexing="ij"), order=1)   # pulled out upwards
        heat = heat * (0.86 + 0.28 * strands)
        v = np.clip(heat * 0.98 + 0.06 * (1 - up), 0, 1)
        rgb = paint(v, [(120, 14, 6), (196, 38, 8), (240, 92, 12), (255, 158, 30), (255, 212, 82), (255, 240, 170), (255, 250, 224)])
        rgb *= (0.82 + 0.3 * relief(ndimage.gaussian_filter(np.clip(heat, 0, 0.7) * 0.08 + strands * 0.005, 1.5), 2.0))[..., None]
        put(f, rgb, smooth(0.02, 0.14, heat) * smooth(0.0, 0.16, up + 0.05 * strands))
    for f in range(4):                                                       # four puffs, thinning as they grow
        r = np.random.default_rng(760 + f)
        body = np.zeros((n, n))
        for t in range(13):
            a, d = r.random() * 6.283, r.random() ** 0.5 * (0.19 + 0.025 * f)
            size = r.uniform(0.13, 0.2) + 0.012 * f
            body = np.maximum(body, np.sqrt(np.clip(1 - ((x - 0.5 - np.cos(a) * d) ** 2 + (y - 0.5 - np.sin(a) * d) ** 2) / size ** 2, 0, 1)) * size)
        body = bend(body, 780 + f * 3, 0.09)
        wool = fractal(n, 14, 800 + f)
        lit = relief(ndimage.gaussian_filter(body * 0.75 + bend(wool, 820 + f, 0.12) * 0.03, 1.2), 1.0)
        rgb = paint(np.clip(lit * 0.9 + 0.12, 0, 1), [(70, 66, 70), (118, 112, 112), (168, 163, 158), (212, 208, 200), (244, 241, 234)])
        put(4 + f, rgb, smooth(0.0, 0.1, body - 0.05 * wool) * (1 - 0.09 * f))

    fine = 4
    def cut(points, lines=None):
        """A shape with clean edges, and how deep inside it each spot is."""
        im = Image.new("L", (n * fine, n * fine))
        d = ImageDraw.Draw(im)
        if points:
            d.polygon([(px * n * fine, py * n * fine) for px, py in points], fill=255)
        for a, b, w in lines or []:
            d.line([(a[0] * n * fine, a[1] * n * fine), (b[0] * n * fine, b[1] * n * fine)], fill=255, width=int(w * n * fine))
        a = np.asarray(im.resize((n, n), Image.LANCZOS), float) / 255
        return a, ndimage.distance_transform_edt(a > 0.5) / n

    ring = lambda k, radii, turn=0.0: [(0.5 + np.sin(turn + 6.283 * i / k) * radii[i % len(radii)], 0.5 - np.cos(turn + 6.283 * i / k) * radii[i % len(radii)]) for i in range(k)]
    a, deep = cut(ring(10, [0.45, 0.2]))                                      # a star, bevelled like a badge
    face = 0.62 + 0.5 * relief(np.minimum(deep, 0.09), 1.1)
    put(8, np.array([1.0, 0.82, 0.3]) * np.where(deep < 0.022, 0.42, face)[..., None], a)
    glow = np.zeros((n, n))                                                  # a flash
    for i in range(8):
        t = 6.283 * i / 8
        far = (x - 0.5) * np.cos(t) + (y - 0.5) * np.sin(t)
        off = np.abs(-(x - 0.5) * np.sin(t) + (y - 0.5) * np.cos(t))
        reach = 0.47 if i % 2 == 0 else 0.33
        glow = np.maximum(glow, np.clip(1 - off / (0.055 * np.clip(1 - far / reach, 0, 1) + 1e-4), 0, 1) * ((far > -0.05) & (far < reach)))
    core = np.clip(1.25 - np.hypot(x - 0.5, y - 0.5) / 0.13, 0, 1)
    glow = np.clip(np.maximum(glow, core), 0, 1)
    put(9, paint(glow, [(255, 150, 40), (255, 214, 110), (255, 250, 220)]), smooth(0.02, 0.5, glow))
    put(10, np.ones(3), smooth(0.44, 0.43, np.hypot(x - 0.5, y - 0.5)))
    a, deep = cut([(0.12, 0.3), (0.42, 0.08), (0.83, 0.17), (0.94, 0.56), (0.66, 0.92), (0.22, 0.82)])   # a flake of stone or wood
    put(11, np.ones(3) * np.clip(0.55 + 0.55 * relief(np.minimum(deep, 0.16) + 0.02 * fractal(n, 6, 840), 0.9), 0, 1)[..., None], a)
    top = np.clip((y - 0.08) / 0.5, 0, 1)                                     # a drop of enamel
    drop = np.where(y < 0.62, np.abs(x - 0.5) - 0.28 * top ** 1.35, np.hypot(x - 0.5, (y - 0.62)) - 0.28)
    drop = np.where(y < 0.08, 1, drop)
    shine = np.exp(-(((x - 0.4) / 0.05) ** 2 + ((y - 0.6) / 0.09) ** 2))
    put(12, np.array([0.7, 0.07, 0.07]) * (0.55 + 0.6 * smooth(0, -0.16, drop))[..., None] + shine[..., None] * 0.8, smooth(0.006, -0.006, drop))
    put(13, np.zeros(3), smooth(0.5, 0.1, np.hypot(x - 0.5, y - 0.5)) * 0.85)     # a shadow
    Image.fromarray((np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8)).save(os.path.join(OUT, "sprites.webp"), quality=88, method=6, exact=True)


def panel():
    """Dark oak in a bronze frame. 24x24, 8 px corners."""
    n = 24
    v = np.linspace(0, 1, n)[:, None] * np.ones((1, n))
    body = ramp(1 - v, ["17100f", "1f1614", "281c18"])
    img = np.dstack([body, np.full((n, n), 238, np.uint8)])
    def ring(i, tl, br):
        img[i, i:n - i, :3] = tl; img[i:n - i, i, :3] = tl
        img[n - 1 - i, i:n - i, :3] = br; img[i:n - i, n - 1 - i, :3] = br
        img[i, i:n - i, 3] = 255; img[i:n - i, i, 3] = 255; img[n - 1 - i, i:n - i, 3] = 255; img[i:n - i, n - 1 - i, 3] = 255
    ring(0, (20, 12, 10), (12, 8, 8)); ring(1, (214, 170, 92), (112, 74, 36)); ring(2, (120, 80, 40), (190, 146, 76)); ring(3, (20, 12, 10), (40, 28, 22))
    for cy, cx in ((1, 1), (1, n - 4), (n - 4, 1), (n - 4, n - 4)):
        img[cy:cy + 3, cx:cx + 3, :3] = (236, 200, 120); img[cy + 1, cx + 1, :3] = (90, 58, 28)
    Image.fromarray(img).save(os.path.join(OUT, "panel.png"))
    # the same frame, lit, for the button under the pointer
    lit = img.astype(int); lit[4:-4, 4:-4, :3] += (44, 26, 12)
    Image.fromarray(np.clip(lit, 0, 255).astype(np.uint8)).save(os.path.join(OUT, "panel_lit.png"))
    card = np.dstack([ramp(fractal(48, 6, 400), ["cbb588", "d6c296", "dfcda4", "e6d6b0"]), np.full((48, 48), 255, np.uint8)])
    for i, c in enumerate(((70, 48, 30), (160, 128, 82), (190, 160, 112))):
        card[i, i:48 - i, :3] = c; card[47 - i, i:48 - i, :3] = c; card[i:48 - i, i, :3] = c; card[i:48 - i, 47 - i, :3] = c
    Image.fromarray(card).save(os.path.join(OUT, "parchment.png"))


def lettering(size, serif=True):
    name = "DejaVuSerif-Bold.ttf" if serif else "DejaVuSans-Bold.ttf"
    return ImageFont.truetype(name, size)


def stamp(img, xy, text, size, fill, serif=True):
    """Hard-edged lettering: no smoothing, so it stays pixels."""
    mask = Image.new("1", img.size)
    ImageDraw.Draw(mask).text(xy, text, font=lettering(size, serif), fill=1, anchor="mm")
    img.paste(fill, mask=mask)


def props():
    n = 64
    page = ["d8ccac", "e2d8ba", "ebe2c8"]
    ink = (70, 54, 44)
    a = Image.fromarray(ramp(fractal(n, 5, 501), page))                                  # the results tables
    d = ImageDraw.Draw(a)
    d.rectangle((8, 5, 54, 9), fill=(140, 34, 28))
    for i in range(11):
        d.line((6, 14 + i * 4, 57, 14 + i * 4), fill=(150, 132, 104))
        for j in range(12):
            if (i + j * 3) % 4 and i < 10:
                d.point([(9 + j * 4, 16 + i * 4), (10 + j * 4, 16 + i * 4)], fill=ink)
    b = Image.fromarray(ramp(fractal(n, 5, 502), page))                                  # rules and a woodcut
    d = ImageDraw.Draw(b)
    d.rectangle((14, 5, 50, 8), fill=ink)
    d.rectangle((8, 12, 36, 36), outline=ink)
    d.polygon([(12, 35), (15, 24), (20, 22), (23, 15), (26, 22), (31, 25), (32, 35)], fill=(120, 96, 74))
    r2 = np.random.default_rng(503)
    for y in range(12, 60, 3):
        x0 = 40 if y < 38 else 8
        d.line((x0, y, int(r2.integers(50, 58)), y), fill=(110, 92, 74))
    c = Image.fromarray(ramp(1 - np.linspace(0, 1, n)[:, None] * np.ones((1, n)), ["2a1210", "5a1a14", "8e2c18", "c4581e", "e89a34"]))  # the box lid
    d = ImageDraw.Draw(c)
    d.rectangle((0, 46, 63, 63), fill=(26, 18, 16))
    for x, h in ((4, 14), (10, 20), (16, 12), (40, 16), (48, 26), (56, 18)):
        d.rectangle((x, 46 - h, x + 5, 46), fill=(26, 18, 16)); d.point([(x, 45 - h), (x + 2, 45 - h), (x + 4, 45 - h)], fill=(26, 18, 16))
    d.polygon([(26, 46), (27, 34), (30, 30), (30, 25), (34, 25), (34, 30), (37, 34), (38, 46)], fill=(60, 40, 34))
    d.line((38, 36, 44, 18), fill=(220, 220, 210), width=1)
    stamp(c, (32, 9), "FIRE &", 11, (250, 226, 150)); stamp(c, (32, 54), "FEALTY", 13, (250, 226, 150))
    d.rectangle((0, 0, 63, 63), outline=(200, 156, 80))
    t = Image.fromarray(np.full((n, n, 3), 232, np.uint8))                               # a paint tin's label
    d = ImageDraw.Draw(t); d.rectangle((0, 20, 63, 43), fill=(255, 255, 255)); stamp(t, (32, 32), "ENAMEL", 12, (60, 60, 60), False)
    sheet = Image.new("RGB", (128, 128))
    for i, im in enumerate((a, b, c, t)):
        sheet.paste(im, ((i % 2) * n, (i // 2) * n))
    sheet.save(os.path.join(OUT, "props.png"))


def dice():
    """How far each spot is inside (light) or outside (dark) the number on a face. die.gdshader turns that into engraving
    with a clean edge at any size. A face is a kite: DiceTray._cast_die puts the middle of a cell where a circle fits best."""
    big, small, reach = 1024, 128, 0.07
    sheet = Image.new("L", (small * 4, small * 4))
    for i in range(10):
        glyph = Image.new("L", (1600, 900))
        ImageDraw.Draw(glyph).text((800, 450), str(i + 1), font=lettering(600, False), fill=255, anchor="mm")
        glyph = glyph.crop(glyph.getbbox())
        marked = i + 1 in (6, 9)      # a bar underneath, or nobody could tell which is which
        tall, middle = (0.255, 0.47) if marked else ((0.23, 0.52) if i == 9 else (0.3, 0.495))
        wide = min(tall * glyph.width / glyph.height, 0.3)
        glyph = glyph.resize((int(wide * big), int(tall * big)), Image.LANCZOS)
        cell = Image.new("L", (big, big))
        cell.paste(glyph, ((big - glyph.width) // 2, int(middle * big - glyph.height / 2)))
        if marked:
            ImageDraw.Draw(cell).rounded_rectangle((0.425 * big, 0.632 * big, 0.575 * big, 0.665 * big), 0.012 * big, fill=255)
        ink = np.asarray(cell) > 127
        far = (ndimage.distance_transform_edt(ink) - ndimage.distance_transform_edt(~ink)) / big
        level = Image.fromarray(np.clip((far / reach * 0.5 + 0.5) * 255, 0, 255).astype(np.uint8))
        sheet.paste(level.resize((small, small), Image.BOX), (i % 4 * small, i // 4 * small))
    sheet.save(os.path.join(OUT, "dice.png"), optimize=True)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    paint(); sprites(); panel(); props(); dice()
