#!/usr/bin/env python3
"""Paints every texture in textures/, small and in few colours, the size a PlayStation could hold.

    python3 tools/make_textures.py

board.png  256x256, 4x4 tiles of 64: ground, walls, roofs, table
paint.png  256x256, 8x8 cells of 32: figure paint (top two rows) and heraldry (the rest)
sprites.png 128x128, 4x4 cells of 32: flames, smoke, stars, sparks
props.png  128x128, 2x2 cells of 64: rulebook pages, box lid, tin label
dice.png   256x256, 4x4 cells of 64: the ten numbers of the die
panel.png  window frame for the interface, a 9-slice
Paint over any of them by hand and keep your version: nothing regenerates them for you.
"""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFont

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


def speck(img, count, colours, size=1):
    n = img.shape[0]
    for _ in range(count):
        x, y = rng.integers(0, n, 2)
        c = colours[rng.integers(len(colours))]
        img[y:y + size, x:x + size] = [int(c[i:i + 2], 16) for i in (0, 2, 4)]
    return img


def bricks(n, bw, bh, seed, colours, mortar, jitter=0.5):
    r = np.random.default_rng(seed)
    grain = fractal(n, 8, seed + 9)
    v = np.zeros((n, n))
    mask = np.zeros((n, n), bool)
    for row in range(n // bh):
        off = (row % 2) * bw // 2 + int(r.integers(-1, 2))
        tones = r.random(n // bw)
        for y in range(row * bh, row * bh + bh):
            for x in range(n):
                q = (x + off) % n
                v[y, x] = tones[q // bw] * jitter + grain[y, x] * (1 - jitter)
                if y % bh == bh - 1 or q % bw == bw - 1:
                    mask[y, x] = True
                elif y % bh == 0 or q % bw == 0:
                    v[y, x] += 0.22
                elif y % bh == bh - 2 or q % bw == bw - 2:
                    v[y, x] -= 0.18
    img = ramp(np.clip(v, 0, 1), colours)
    img[mask] = [int(mortar[i:i + 2], 16) for i in (0, 2, 4)]
    return img


def planks(n, count, seed, colours, gap, vertical=False, joints=True):
    r = np.random.default_rng(seed)
    w = n // count
    v = np.zeros((n, n))
    for i in range(count):
        streak = r.random(n)
        streak = (streak + np.roll(streak, 1) + np.roll(streak, 2)) / 3
        for y in range(i * w, i * w + w):
            v[y] = r.random() * 0.12 + (i * 37 % 10) / 22 + np.roll(streak, r.integers(0, 3)) * 0.35 + 0.1
    img = ramp(np.clip(v, 0, 1), colours)
    for i in range(count):
        img[i * w] = [int(gap[k:k + 2], 16) for k in (0, 2, 4)]
        if not joints:
            continue
        x = int(r.integers(4, n - 4))
        img[i * w:i * w + w, x] = img[i * w, 0]
        for nx in (x - 2, x + 2):
            img[i * w + w // 2, nx % n] = [40, 34, 32]
    return img.transpose(1, 0, 2).copy() if vertical else img


def board():
    n = 64
    t = {}
    g = ramp(fractal(n, 6, 1), ["40542c", "4a6030", "546c36", "5e783c", "6a8444"])
    t[0] = speck(speck(g, 60, ["768c48", "7a904c"]), 60, ["3c5226", "44582c"])          # static grass
    t[1] = speck(ramp(fractal(n, 7, 11), ["5a4a28", "6e5a30", "80693a", "8c7a42", "748040"]), 130, ["a08a4c", "4c4022", "6c7a38"])  # dry scrub
    t[2] = speck(ramp(fractal(n, 6, 21), ["2e3a1e", "3a4624", "4a4a28", "5a4c2c"]), 110, ["6e5630", "80602c", "28301a"])  # forest floor
    t[3] = bricks(n, 16, 16, 31, ["6e6a66", "7e7a74", "908a82", "a29c90"], "4e4a48")     # flagstones
    t[4] = planks(n, 6, 41, ["5a3a20", "6e4826", "82582e", "966a3a"], "2e1c10")          # floorboards
    t[5] = bricks(n, 16, 8, 51, ["66625e", "787470", "8a857e", "9c968c", "aca698"], "46423e")  # wall stone
    # wattle and daub between dark timbers
    p = ramp(fractal(n, 5, 61), ["b8a888", "c8b896", "d6c8a6"])
    im = Image.fromarray(p)
    d = ImageDraw.Draw(im)
    beam, edge = (74, 48, 30), (46, 30, 20)
    for box in ((0, 0, 63, 6), (0, 57, 63, 63), (0, 0, 6, 63), (57, 0, 63, 63), (29, 6, 35, 57)):
        d.rectangle(box, fill=beam, outline=edge)
    for a, b in (((7, 56), (28, 8)), ((36, 8), (56, 56))):
        d.line([a, b], fill=edge, width=8)
        d.line([a, b], fill=beam, width=5)
    t[6] = np.array(im)
    # thatch: hanging straw in courses
    v = np.random.default_rng(71).random((n, n))
    v = (v + np.roll(v, 1, 0) + np.roll(v, 2, 0) + np.roll(v, 3, 0)) / 4
    course = (np.arange(n) % 16) / 16
    t[7] = ramp(np.clip(v * 1.1 + 0.25 - course[:, None] * 0.45, 0, 1), ["5e4a22", "7c6230", "9a7c3e", "b4944c", "c8a85c"])
    t[8] = bricks(n, 8, 8, 81, ["3e4654", "4c5666", "5a6678", "6a7688"], "2a303c", 0.7)  # slate
    t[9] = bricks(n, 8, 8, 91, ["4e3a26", "62482e", "765838", "886a44"], "2c2016", 0.7)  # shingle
    w = fractal(n, 5, 101)
    water = ramp(w * 0.8, ["1c3a4e", "24506a", "2e6480", "3e7e98"])
    crest = (np.abs(noise(n, 6, 105) - 0.5) < 0.03) & (noise(n, 9, 106) > 0.52)
    water[crest] = [78, 134, 156]   # brighter than this, and the moat glitters like static as it slides
    t[10] = water
    t[11] = speck(ramp(fractal(n, 8, 111), ["1e1a18", "2a2420", "38302a", "463c34"]), 90, ["5e544c", "141010", "6a4428"])  # ash
    t[12] = planks(n, 2, 121, ["3a2416", "452a1a", "50311e", "5c3a24"], "22130c", joints=False)        # the table itself
    t[13] = speck(ramp(fractal(n, 9, 131), ["143024", "18382a", "1c4030"]), 60, ["245040"])  # baize
    t[14] = bricks(n, 32, 32, 141, ["4a4038", "564a40", "62554a"], "382f28", 0.3)        # earth / foam core
    t[14] = speck(ramp(fractal(n, 7, 141), ["3e2e20", "4c3826", "5a442e", "6a5238"]), 80, ["7a6246", "2e2218"])
    t[15] = planks(n, 5, 151, ["5e4426", "745530", "8a683c", "9e7c4c"], "33220f", True)  # palisade, gate, mantlet
    img = np.zeros((256, 256, 3), np.uint8)
    for i, tile in t.items():
        y, x = divmod(i, 4)
        img[y * 64:y * 64 + 64, x * 64:x * 64 + 64] = tile
    Image.fromarray(img).save(os.path.join(OUT, "board.png"))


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
    n = 32
    img = np.zeros((128, 128, 4), np.uint8)
    y, x = np.mgrid[0:n, 0:n]
    flame = [(120, 24, 10), (206, 62, 14), (246, 128, 24), (255, 206, 84), (255, 246, 196)]
    for f in range(4):                                                       # four frames of flame
        wob = np.sin(y / 5.0 + f * 1.6) * 2.4 * (1 - y / n)
        dist = np.abs(x - 15.5 - wob) / (2 + 11 * np.clip((y - 2) / n, 0, 1) ** 0.8)
        heat = 1.15 - dist - (1 - y / n) * 0.55 + (noise(n, 6, 300 + f) - 0.5) * 0.9
        for i, c in enumerate(flame):
            img[0:n, f * n:f * n + n][heat > 0.12 + i * 0.2] = (*c, 255)
    for f in range(4):                                                       # cotton-wool smoke
        r = np.hypot(x - 15.5, y - 15.5) / (9 + f * 2)
        puff = 1.15 - r + (noise(n, 5, 320 + f) - 0.5) * 0.7
        for i, c in enumerate([(96, 92, 92), (140, 136, 134), (184, 180, 174), (216, 212, 204)]):
            keep = puff > 0.15 + i * 0.18
            img[n:2 * n, f * n:f * n + n][keep] = (*c, 255)
    def cell(k, draw):
        im = Image.new("RGBA", (n, n)); draw(ImageDraw.Draw(im))
        yy, xx = divmod(k, 4); img[yy * n:yy * n + n, xx * n:xx * n + n] = np.array(im)
    cell(8, lambda d: d.polygon([(16, 2), (19, 12), (30, 13), (21, 19), (25, 29), (16, 23), (7, 29), (11, 19), (2, 13), (13, 12)], fill=(255, 220, 90), outline=(150, 96, 20)))
    cell(9, lambda d: (d.line((16, 2, 16, 29), fill=(255, 244, 190), width=3), d.line((2, 16, 29, 16), fill=(255, 244, 190), width=3), d.line((7, 7, 24, 24), fill=(255, 200, 80), width=2), d.line((24, 7, 7, 24), fill=(255, 200, 80), width=2)))
    cell(10, lambda d: d.ellipse((3, 3, 28, 28), fill=(255, 255, 255)))
    cell(11, lambda d: d.rectangle((0, 0, 31, 31), fill=(255, 255, 255)))
    cell(12, lambda d: (d.polygon([(16, 3), (25, 17), (24, 24), (16, 29), (8, 24), (7, 17)], fill=(190, 26, 26), outline=(90, 8, 12)), d.rectangle((11, 17, 13, 21), fill=(255, 150, 140))))
    shadow = np.clip(1.1 - np.hypot(x - 15.5, y - 15.5) / 15, 0, 1)
    d = np.tile(BAYER, (8, 8))
    img[3 * n:4 * n, n:2 * n][shadow + d * 0.5 > 0.4] = (0, 0, 0, 255)
    Image.fromarray(img).save(os.path.join(OUT, "sprites.png"))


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
    sheet = Image.fromarray(ramp(fractal(256, 16, 601), ["e2d6b8", "ece2c6", "f4ecd4"]))
    for i in range(10):
        cell = Image.new("1", (64, 64))
        ImageDraw.Draw(cell).text((32, 32), str(i + 1), font=lettering(27 if i < 9 else 23, False), fill=1, anchor="mm")
        if i + 1 in (6, 9):
            ImageDraw.Draw(cell).rectangle((25, 45, 39, 47), fill=1)
        sheet.paste((122, 22, 20), (i % 4 * 64, i // 4 * 64), cell)
    sheet.save(os.path.join(OUT, "dice.png"))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    board(); paint(); sprites(); panel(); props(); dice()
