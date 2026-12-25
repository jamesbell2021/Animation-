#!/usr/bin/env python3
"""Paints everything in the room round the table: a front room of about 1986, with the big light off.

    pip install numpy scipy numba pillow
    python3 tools/make_room.py

textures/room.webp  6x6 squares of 256, in the order of the list in view/den.gd. Every name on every box, tape and
poster is made up for this game.
"""
import math
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
from make_scenery import N, KEEP, blur, fractal, noise, pick, rgb, step

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "textures")
SIDE = 6
R = np.random.default_rng(1986)


def paper(c):
    return Image.new("RGB", (N, N), c)


def picture(a):
    return Image.fromarray(np.clip(np.round(np.asarray(a) * 255), 0, 255).astype(np.uint8))


def values(im):
    return np.asarray(im, float) / 255


def worn(im, seed, amount=0.12):
    """Handled, sunned and dusted."""
    a = values(im)
    return picture(a * (1 - amount + amount * 2 * fractal(5, seed)[..., None]) + (fractal(60, seed + 1, 2)[..., None] - 0.5) * 0.03)


def slope_down(*colours):
    return picture(pick(np.array(colours) / 255.0, np.linspace(0, 1, N)[:, None] * np.ones((1, N))))


def letters(im, xy, text, size, fill, lean=0.0, edge=None, face="DejaVuSans-Bold.ttf", wide=1.0, turn=0):
    """Lettering, leaning and stretched to taste, centred on xy."""
    font = ImageFont.truetype(face, size)
    x0, y0, x1, y1 = ImageDraw.Draw(im).textbbox((0, 0), text, font=font)
    pad = size
    m = Image.new("L", (x1 - x0 + pad * 2, y1 - y0 + pad * 2))
    ImageDraw.Draw(m).text((pad - x0, pad - y0), text, font=font, fill=255)
    w, h = m.size
    m = m.transform((int(w * wide), h), Image.AFFINE, (1 / wide, lean, -lean * h / 2, 0, 1, 0), Image.BICUBIC)
    if turn:
        m = m.rotate(turn, Image.BICUBIC, expand=True)
    at = (int(xy[0] - m.size[0] / 2), int(xy[1] - m.size[1] / 2))
    if edge:
        for r, c in edge:
            im.paste(c, at, m.filter(ImageFilter.MaxFilter(r)))
    if isinstance(fill, Image.Image):
        im.paste(fill.resize(m.size), at, m)
    else:
        im.paste(fill, at, m)


CHROME = lambda: slope_down((90, 190, 255), (235, 250, 255), (255, 255, 255), (70, 40, 90), (250, 120, 200), (255, 230, 250))


# ---------------------------------------------------------------- walls and floor

def wallpaper():
    im = paper((201, 178, 158))
    d = ImageDraw.Draw(im)
    teal, rose, slate, mustard = (74, 134, 132), (196, 98, 104), (108, 104, 122), (206, 156, 74)
    for i in range(16):
        x, y = (i % 4) * 128 + (i // 4 % 2) * 64, (i // 4) * 128
        kind = (i * 7 + i // 4) % 4
        for ox in (0, -N):
            c = x + 64 + ox, y + 64
            if kind == 0:
                d.line([(c[0] - 40 + j * 16, c[1] + (10 if j % 2 else -10)) for j in range(6)], fill=teal, width=7, joint="curve")
            elif kind == 1:
                d.polygon([(c[0], c[1] - 24), (c[0] + 26, c[1] + 18), (c[0] - 24, c[1] + 20)], outline=rose, width=6)
            elif kind == 2:
                for j in range(9):
                    d.ellipse([c[0] - 24 + j % 3 * 20, c[1] - 24 + j // 3 * 20, c[0] - 16 + j % 3 * 20, c[1] - 16 + j // 3 * 20], fill=slate)
            else:
                d.arc([c[0] - 24, c[1] - 24, c[0] + 24, c[1] + 24], 200, 20, fill=mustard, width=8)
                d.line([(c[0] + 12, c[1] + 22), (c[0] + 34, c[1] + 2)], fill=slate, width=5)
    a = values(im) * (0.96 + 0.05 * np.sin(np.arange(N) / N * 2 * math.pi * 32))[None, :, None]
    return worn(picture(a), 1, 0.05)


def pine():
    """Tongue and groove, varnished orange."""
    y, x = np.mgrid[0:N, 0:N].astype(float)
    boards = 4
    wide = N / boards
    k = (x // wide).astype(int)
    u = x % wide
    knots = [(b, R.uniform(0.2, 0.8) * wide, R.uniform(0, N), R.uniform(5, 10)) for b in range(boards) for _ in range(3)]
    ring = u + 9 * np.sin(y / N * 2 * math.pi * (1 + k % 2) + k) + (fractal(4, 5) - 0.5) * 16
    dark = np.zeros((N, N))
    for b, kx, ky, r in knots:
        dy = (y - ky + N / 2) % N - N / 2
        d = np.hypot((u - kx) * 1.4, dy * 0.6)
        ring += np.where(k == b, np.sign(u - kx) * 16 * np.exp(-(d / 26) ** 2), 0)
        dark = np.maximum(dark, np.where(k == b, 1 - step(d, r * 0.6, r), 0))
    grain = 0.5 + 0.5 * np.sin(ring * 0.42 + np.random.default_rng(6).random(boards)[k] * 6)
    c = pick(rgb("9a5a24", "b87434", "cc8a45"), grain * 0.55 + fractal(40, 8, 2) * 0.2 + np.random.default_rng(7).random(boards)[k] * 0.25)
    c = c * (1 - 0.6 * dark[..., None])
    groove = np.minimum(u, wide - u)
    c = c * (0.3 + 0.7 * step(groove, 1, 9))[..., None] + (0.16 * np.exp(-((groove - 11) / 4) ** 2))[..., None]
    return picture(c)


def carpet():
    """The sort of swirl that was made not to show what was spilt on it."""
    y, x = np.mgrid[0:N, 0:N] / N * 2 * math.pi
    a = np.sin(2 * x + 1.6 * np.sin(y * 2 + 1)) + np.sin(2 * y + 1.8 * np.sin(x * 2)) + 0.8 * np.sin(3 * x - 2 * y + 1.5 * np.sin(y * 3))
    band = (a * 1.15) % 3.0
    c = np.where((band < 1.0)[..., None], rgb("6a3418"), np.where((band < 1.9)[..., None], rgb("a85a1e"), rgb("3f1f16")))
    line = np.minimum(np.abs(band - 1.0), np.minimum(np.abs(band - 1.9), np.minimum(band, 3 - band)))
    c = np.where((line < 0.07)[..., None], rgb("d9a04c"), c)
    flower = np.sin(4 * x) * np.sin(4 * y)
    c = np.where((flower > 0.9)[..., None], rgb("c98b3c"), c)
    pile = 0.8 + 0.4 * np.random.default_rng(12).random((N, N))
    return picture(blur(c, (0.8, 0.8, 0)) * blur(pile, 0.8)[..., None])


def artex():
    h = np.zeros((N, N))
    y, x = np.mgrid[0:N, 0:N].astype(float)
    for i in range(16):
        cx, cy = (i % 4 + (i // 4 % 2) * 0.5) * 128, (i // 4) * 128
        dx, dy = (x - cx + N / 2) % N - N / 2, (y - cy + N / 2) % N - N / 2
        d = np.hypot(dx, dy)
        h = np.where(d < 92, 0.5 + 0.5 * np.sin(d * 0.5 + np.arctan2(dy, dx)), h)
    return picture(rgb("cabfae") * (0.86 + 0.14 * h)[..., None])


def veneer(seed, *palette):
    y, x = np.mgrid[0:N, 0:N].astype(float)
    a = fractal(3, seed, 2) * 7 + y / N * 9 + fractal(6, seed + 1, 2) * 1.6
    fine = noise(128, seed + 2)[:, (np.arange(N) // 26) % N]
    return picture(pick(rgb(*palette), (a % 1.0) * 0.5 + fine * 0.35 + 0.1))


def brushed():
    lines = np.random.default_rng(31).random((N, 1)) * np.ones((1, N))
    return picture(np.array([0.62, 0.63, 0.66]) * (0.88 + 0.2 * blur(lines, (0.8, 0)))[..., None])


def plastic():
    return picture(np.array([0.86, 0.86, 0.86]) * (0.95 + 0.06 * fractal(60, 33, 2))[..., None])


def cord():
    x = np.arange(N)
    rib = 0.55 + 0.45 * np.abs(np.sin(x / N * math.pi * 20)) ** 0.7
    return picture(rgb("8a5230") * rib[None, :, None] * (0.86 + 0.28 * fractal(6, 35))[..., None])


def curtains():
    im = paper((178, 92, 40))
    d = ImageDraw.Draw(im)
    for i in range(4):
        for j in range(4):
            x, y = i * 128 + 64, j * 128 + 64
            for r, c in ((58, (112, 46, 26)), (44, (222, 158, 62)), (30, (150, 62, 30)), (14, (240, 208, 140))):
                d.rounded_rectangle([x - r, y - r, x + r, y + r], r * 0.55, fill=c)
    fold = 0.62 + 0.38 * np.abs(np.sin(np.arange(N) / N * math.pi * 6)) ** 0.8
    return picture(values(im) * fold[None, :, None])


# ---------------------------------------------------------------- machines

def castle(d, x, y, s, c):
    """The keep off the game's box, as a silhouette."""
    for a, b, w, h in ((-4, 0, 3, 5), (-1.6, 0, 3.2, 8), (1.4, 0, 3, 6), (-6.5, 0, 13, 2.6)):
        d.rectangle([x + a * s, y - h * s, x + (a + w) * s, y], fill=c)
        t = 0
        while t < w - 0.3:
            d.rectangle([x + (a + t) * s, y - (h + 0.7) * s, x + (a + t + 0.6) * s, y - h * s], fill=c)
            t += 1.2


def telly():
    """The game's own loading screen, coming in off tape."""
    im = paper((0, 0, 0))
    d = ImageDraw.Draw(im)
    y = 0
    stripes = [(214, 40, 40), (40, 214, 214)]
    i = 0
    while y < N:
        h = int(R.integers(7, 20))
        d.rectangle([0, y, N, y + h], fill=stripes[i % 2])
        y += h
        i += 1
    d.rectangle([54, 50, 458, 462], fill=(8, 8, 24))
    for j, c in enumerate(((60, 20, 110), (130, 24, 120), (214, 40, 90), (246, 110, 40), (252, 200, 60))):
        d.rectangle([54, 50 + j * 48, 458, 98 + j * 48], fill=c)
    d.ellipse([190, 150, 322, 282], fill=(255, 244, 170))
    d.rectangle([54, 290, 458, 462], fill=(20, 60, 30))
    castle(d, 256, 330, 21, (8, 8, 24))
    letters(im, (256, 372), "FIRE & FEALTY", 40, (252, 230, 70), face="DejaVuSansMono-Bold.ttf")
    letters(im, (256, 424), "LOADING . . .", 28, (240, 240, 240), face="DejaVuSansMono-Bold.ttf")
    a = values(im.resize((128, 128), Image.NEAREST).resize((N, N), Image.NEAREST).filter(ImageFilter.GaussianBlur(1.6)))
    y, x = np.mgrid[0:N, 0:N] / N - 0.5
    a = a * (0.86 + 0.14 * np.sin(np.arange(N) / N * math.pi * 128))[:, None, None] * (1.08 - 1.5 * (x ** 4 + y ** 4) * 8)[..., None]
    corner = np.hypot(np.maximum(np.abs(x) - 0.4, 0), np.maximum(np.abs(y) - 0.4, 0))
    return picture(a * (1 - step(corner, 0.085, 0.1))[..., None])


def recorder():
    """The front of a video recorder, twice as wide as it is drawn here, with the clock nobody ever set."""
    im = paper((34, 34, 38))
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, N, 200], fill=(150, 152, 158))
    d.rectangle([18, 24, 290, 176], fill=(28, 28, 32), outline=(90, 90, 96), width=6)
    d.rectangle([34, 90, 274, 96], fill=(70, 70, 76))
    d.rectangle([306, 40, 494, 120], fill=(6, 16, 16))
    letters(im, (400, 80), "12:00", 50, (70, 255, 214), face="DejaVuSansMono-Bold.ttf")
    letters(im, (400, 152), "VIDEOSTAR", 24, (40, 40, 46), 0.2)
    for i in range(6):
        d.rounded_rectangle([20 + i * 80, 262, 88 + i * 80, 330], 6, fill=(196, 198, 204) if i != 4 else (206, 50, 40), outline=(10, 10, 12), width=4)
    for i, s in enumerate(("REW", "PLAY", "FF", "STOP", "REC", "EJECT")):
        letters(im, (54 + i * 80, 366), s, 17, (210, 210, 214))
    d.rectangle([0, 420, N, N], fill=(20, 20, 22))
    for i in range(12):
        d.ellipse([40 + i * 38, 450, 54 + i * 38, 464], fill=(90, 90, 96))
    return im


def hifi():
    """Tuner on top, then the amplifier, then the twin tape deck."""
    im = paper((44, 44, 48))
    d = ImageDraw.Draw(im)
    for y in (0, 150, 300):
        d.rectangle([0, y, N, y + 5], fill=(150, 150, 156))
        d.rectangle([0, y + 146, N, y + 150], fill=(8, 8, 10))
    d.rectangle([24, 28, 380, 84], fill=(20, 40, 30))
    for i in range(24):
        d.line([(36 + i * 14, 40), (36 + i * 14, 52 if i % 4 else 62)], fill=(150, 240, 170), width=2)
    d.rectangle([214, 32, 219, 80], fill=(255, 90, 60))
    d.ellipse([410, 26, 490, 106], fill=(170, 172, 178), outline=(16, 16, 18), width=5)
    for i in range(9):      # the row of sliders that made it look like a spaceship
        x = 34 + i * 26
        d.rectangle([x, 172, x + 6, 270], fill=(12, 12, 14))
        y = 210 + int(24 * math.sin(i * 0.8))
        d.rectangle([x - 6, y, x + 12, y + 12], fill=(210, 212, 218))
    for i in range(2):
        for j in range(12):
            d.rectangle([286 + j * 17, 186 + i * 34, 298 + j * 17, 206 + i * 34], fill=((60, 230, 90) if j < 6 else (250, 200, 50) if j < 8 else (120, 24, 20)))
    for x in (300, 360, 420):
        d.ellipse([x, 252, x + 34, 286], fill=(170, 172, 178))
    for i in (0, 1):
        x = 20 + i * 246
        d.rectangle([x, 322, x + 226, 448], fill=(18, 18, 20), outline=(110, 110, 116), width=4)
        d.rectangle([x + 30, 346, x + 196, 424], fill=(196, 150, 60) if i else (190, 60, 90))
        for c in (x + 74, x + 152):
            d.ellipse([c - 17, 368, c + 17, 402], fill=(16, 16, 18))
            d.ellipse([c - 7, 378, c + 7, 392], fill=(230, 230, 230))
        for j in range(6):
            d.rectangle([x + 4 + j * 37, 464, x + 34 + j * 37, 492], fill=(180, 182, 188))
    return im


def speaker():
    im = paper((26, 24, 24))
    d = ImageDraw.Draw(im)
    for cx, cy, r in ((256, 340, 140), (256, 118, 70)):
        for q, c in ((1.0, (62, 60, 62)), (0.9, (20, 19, 20)), (0.72, (46, 44, 46)), (0.34, (18, 17, 18)), (0.24, (70, 68, 72))):
            d.ellipse([cx - r * q, cy - r * q, cx + r * q, cy + r * q], fill=c)
    a = values(im)
    y, x = np.mgrid[0:N, 0:N]
    return picture(a * (0.82 + 0.18 * ((x // 4 + y // 4) % 2))[..., None])


def keyboard():
    """A home computer from above."""
    im = paper((206, 194, 168))
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, N, 110], fill=(190, 178, 152))
    for i in range(16):
        d.rectangle([24 + i * 18, 26, 32 + i * 18, 84], fill=(120, 110, 92))
    letters(im, (412, 40), "ORBIT 64", 28, (90, 40, 30), 0.2)
    for i, c in enumerate(((190, 50, 40), (226, 140, 40), (80, 140, 80), (60, 90, 150))):
        d.rectangle([330, 66 + i * 8, 490, 72 + i * 8], fill=c)
    for row in range(5):
        x = 22 + (row % 4) * 11
        while x < 470:
            w = 30
            c, e = (74, 58, 46), (110, 90, 74)
            if row == 4:
                if x > 60:
                    d.rounded_rectangle([130, 440, 390, 476], 6, fill=e); d.rounded_rectangle([135, 442, 385, 468], 6, fill=c)
                    break
            elif x > 430 and row in (1, 2):
                w, c, e = 60, (150, 60, 40), (190, 96, 70)
            d.rounded_rectangle([x, 136 + row * 74, x + w, 194 + row * 74], 5, fill=e)
            d.rounded_rectangle([x + 3, 138 + row * 74, x + w - 3, 184 + row * 74], 5, fill=c)
            d.rectangle([x + w / 2 - 4, 150 + row * 74, x + w / 2 + 3, 164 + row * 74], fill=(230, 220, 200))
            x += w + 7
    return worn(im, 41, 0.06)


def cabinet():
    """The side of an arcade machine."""
    im = slope_down((20, 10, 50), (60, 16, 110), (190, 30, 130))
    d = ImageDraw.Draw(im)
    for i, c in enumerate(((255, 210, 60), (255, 120, 40), (240, 40, 90), (60, 220, 230))):
        d.polygon([(0, 330 + i * 34), (N, 60 + i * 34), (N, 84 + i * 34), (0, 354 + i * 34)], fill=c)
    for i in range(70):
        x, y = R.integers(0, N, 2)
        d.point([(int(x), int(y)), (int(x) + 1, int(y))], fill=(255, 255, 255))
    d.ellipse([300, 300, 500, 500], fill=(250, 150, 60)); d.ellipse([326, 306, 520, 500], fill=(140, 30, 90))
    d.line([(270, 440), (N, 356)], fill=(255, 224, 150), width=12)
    letters(im, (250, 96), "NEBULA 9", 74, CHROME(), 0.3, ((9, (20, 10, 50)), (5, (255, 60, 160))))
    return im


def arcade():
    im = paper((4, 4, 14))
    d = ImageDraw.Draw(im)
    for i in range(90):
        x, y = R.integers(0, 128, 2) * 4
        d.rectangle([x, y, x + 3, y + 3], fill=[(255, 255, 255), (120, 160, 255), (255, 160, 160)][i % 3])
    # Three wings of saucers, swooping.
    for w in range(3):
        c = [(90, 255, 120), (255, 220, 60), (255, 90, 160)][w]
        for i in range(-3, 4):
            x, y = 256 + i * 58 + w * 10 - 10, 96 + w * 66 + abs(i) * 12
            d.rectangle([x - 20, y, x + 20, y + 8], fill=c); d.rectangle([x - 10, y - 8, x + 10, y], fill=(200, 230, 255)); d.rectangle([x - 12, y + 8, x + 12, y + 12], fill=(230, 60, 60))
    d.polygon([(250, 440), (262, 412), (274, 440), (290, 456), (234, 456)], fill=(240, 240, 255))
    for y in (330, 360, 390):
        d.rectangle([260, y, 264, y + 14], fill=(255, 255, 120))
    letters(im, (110, 46), "1UP 048620", 24, (255, 80, 80), face="DejaVuSansMono-Bold.ttf")
    letters(im, (390, 46), "HI 091500", 24, (90, 220, 255), face="DejaVuSansMono-Bold.ttf")
    a = values(im) * (0.84 + 0.16 * np.sin(np.arange(N) / N * math.pi * 128))[:, None, None]
    return picture(a)


# ---------------------------------------------------------------- shelves

BRIGHT = [(178, 38, 34), (32, 74, 142), (222, 164, 44), (40, 112, 70), (92, 44, 112), (216, 100, 36), (28, 28, 34), (226, 216, 190), (30, 130, 140), (150, 26, 70)]


def spines(names, thin, thick, seed, upright=True, tall=(0.82, 1.0)):
    """A shelf, seen from the front."""
    r = np.random.default_rng(seed)
    im = paper((22, 14, 10))
    x, i = 4, 0
    while x < N - thin:
        w = int(min(r.integers(thin, thick), N - 4 - x))
        c = BRIGHT[int(r.integers(len(BRIGHT)))]
        h = int(N * r.uniform(*tall))
        one = Image.new("RGB", (h, w), c)
        d = ImageDraw.Draw(one)
        light = sum(c) > 420
        ink = (30, 24, 24) if light else [(250, 236, 190), (255, 255, 255), (250, 200, 70)][int(r.integers(3))]
        d.rectangle([0, 0, h, 3], fill=tuple(min(255, v + 46) for v in c)); d.rectangle([0, w - 4, h, w], fill=tuple(v // 2 for v in c))
        name = names[i % len(names)] if names else ""
        if name:
            for e in (h * 0.06, h * 0.9):
                d.rectangle([e, 4, e + 9, w - 5], fill=ink)
            letters(one, (h * 0.48, w / 2), name, max(11, min(int(w * 0.6), int(h * 1.45 / len(name)))), ink, 0.15 * (i % 2), face=["DejaVuSans-Bold.ttf", "DejaVuSerif-Bold.ttf"][int(r.integers(2))])
        one = one.rotate(-90, expand=True)
        im.paste(one, (x, N - h))
        x += w + 2
        i += 1
    if not upright:
        im = im.rotate(90)
    return worn(im, seed, 0.1)


BOOKS = ["THE LEADEN CROWN", "HEXES & HALBERDS", "RULES OF SIEGE", "DUNGEONS OF ZOR", "MAZE OF THE LICH", "KNIGHT ERRANT", "PIKE & SHOT", "THE GOBLIN WAR", "CASTLES", "PAINTING LEAD", "SWORD OF THULE", "STARSHIP TROUBLE", "HERALDRY", "CHOOSE YOUR DOOM", "BATTLES 1450-85"]
GAMES = ["SIEGE!", "WIZARD'S KEEP", "ORC RAIDERS", "COSMIC TRADER", "LORDS OF WAR", "HAUNTED MANOR", "FIRE & FEALTY", "GALAXY PATROL", "DRAGON'S HOARD"]
TAPES = ["SPACE CRUISER", "HOLIDAY 84", "ROBOT RAMPAGE", "FOOTBALL FINAL", "DO NOT WIPE!!", "KUNG FU KITCHEN", "NINJA NIGHTS", "TOP OF THE CHARTS", "XMAS 85", "SWORD QUEST", "HORROR DBL BILL"]


def books(): return spines(BOOKS, 22, 44, 51)
def boxes(): return spines(GAMES, 44, 84, 52, False, (0.8, 0.98))
def tapes(): return spines(TAPES, 38, 48, 54, True, (0.96, 0.97))
def records(): return spines([], 5, 10, 55, True, (0.95, 0.99))


# ---------------------------------------------------------------- pictures

def sunset():
    """The poster everybody had."""
    im = slope_down((20, 10, 60), (90, 20, 120), (230, 50, 130), (255, 150, 80), (255, 210, 120))
    d = ImageDraw.Draw(im)
    a = values(im)
    y, x = np.mgrid[0:N, 0:N].astype(float)
    sun = np.hypot(x - 256, y - 230) < 120
    bars = (y > 200) & (((y - 200) % 26) < (y - 200) / 11)
    c = pick(rgb("fff08a", "ff9a3c", "ff3c8a"), (y - 110) / 240)
    a = np.where((sun & ~bars)[..., None], c, a)
    below = y > 330
    floor = np.array([0.08, 0.02, 0.2]) * np.ones((N, N, 3))
    deep = np.maximum(y - 330, 0.5)
    lines = (np.abs(((x - 256) / deep * 3 + 0.5) % 1 - 0.5) < 0.05 + 0.4 / deep) | (np.abs((300 / deep + 0.5) % 1 - 0.5) < 0.06 + deep * 0.0003)
    floor[lines] = (0.2, 0.95, 1.0)
    im = picture(np.where(below[..., None], floor, a))
    d = ImageDraw.Draw(im)
    d.polygon([(150, 420), (166, 392), (214, 384), (244, 358), (318, 358), (352, 386), (384, 394), (388, 420)], fill=(170, 16, 40))
    d.polygon([(226, 382), (250, 362), (312, 362), (336, 384)], fill=(30, 20, 60))
    d.rectangle([150, 404, 388, 409], fill=(255, 190, 90))
    for cx in (198, 344):
        d.ellipse([cx - 21, 400, cx + 21, 442], fill=(14, 10, 24)); d.ellipse([cx - 10, 411, cx + 10, 432], fill=(200, 200, 220))
    for px, s in ((60, 1.0), (446, 1.15)):
        d.line([(px, 340), (px + 12 * s, 240), (px + 8, 150)], fill=(14, 8, 30), width=9)
        for j in range(7):
            t = math.pi * (j / 6) + 0.05
            d.line([(px + 8, 150), (px + 8 + 40 * s * math.cos(t), 150 - 34 * s * math.sin(t)), (px + 8 + 66 * s * math.cos(t), 168 - 22 * s * math.sin(t))], fill=(14, 8, 30), width=9, joint="curve")
    letters(im, (256, 56), "TURBO NIGHTS", 54, CHROME(), 0.3, ((9, (30, 10, 60)), (5, (255, 70, 170))))
    return frame(im, (244, 240, 230))


def frame(im, c, w=12):
    ImageDraw.Draw(im).rectangle([0, 0, N - 1, N - 1], outline=c, width=w)
    return worn(im, 60, 0.05)


def metal():
    im = slope_down((8, 6, 18), (50, 10, 16), (150, 30, 16), (244, 130, 30))
    d = ImageDraw.Draw(im)
    d.ellipse([150, 120, 360, 330], fill=(250, 226, 150))
    k = (12, 8, 12)
    d.polygon([(256, 200), (300, 170), (440, 90), (480, 190), (430, 180), (420, 240), (366, 222), (340, 280), (300, 262)], fill=k)      # wings
    d.polygon([(256, 200), (212, 170), (72, 90), (32, 190), (82, 180), (92, 240), (146, 222), (172, 280), (212, 262)], fill=k)
    d.polygon([(226, 210), (244, 150), (236, 122), (262, 100), (306, 122), (280, 134), (282, 200), (300, 280), (276, 380), (300, 430), (214, 430), (236, 370), (216, 290)], fill=k)
    d.polygon([(306, 122), (372, 150), (344, 160), (384, 186), (322, 152)], fill=(255, 170, 40))
    d.ellipse([264, 110, 272, 118], fill=(255, 60, 30))
    d.polygon([(0, N), (0, 440), (90, 400), (180, 450), (256, 410), (350, 452), (430, 404), (N, 446), (N, N)], fill=k)
    steel = slope_down((250, 250, 255), (130, 140, 160), (240, 240, 250), (60, 66, 84))
    letters(im, (256, 56), "WYRMFIRE", 72, steel, 0, ((11, (0, 0, 0)), (5, (200, 40, 20))), face="DejaVuSerif-Bold.ttf")
    letters(im, (256, 478), "WORLD TOUR 1986", 34, (250, 220, 140), 0, ((5, (0, 0, 0)),))
    return frame(im, (20, 16, 18))


def space():
    im = values(slope_down((6, 6, 30), (30, 14, 70), (90, 30, 110)))
    im = picture(im + (step(fractal(4, 71), 0.55, 0.95) * 0.5)[..., None] * rgb("50c8ff"))
    d = ImageDraw.Draw(im)
    for _ in range(160):
        x, y = [int(v) for v in R.integers(0, N, 2)]
        d.ellipse([x, y, x + int(R.integers(1, 4)), y + 2], fill=(255, 255, 255))
    d.ellipse([300, 60, 470, 230], fill=(240, 130, 60)); d.ellipse([330, 56, 490, 226], fill=(90, 26, 80))
    d.polygon([(60, 400), (250, 250), (330, 230), (290, 300), (170, 440)], fill=(200, 206, 220))
    d.polygon([(60, 400), (170, 440), (150, 470), (90, 450)], fill=(255, 190, 60))
    d.polygon([(200, 290), (120, 300), (60, 360), (180, 330)], fill=(120, 130, 156)); d.polygon([(256, 340), (250, 420), (200, 470), (214, 380)], fill=(120, 130, 156))
    d.polygon([(262, 262), (304, 248), (286, 282), (250, 294)], fill=(40, 180, 220))
    letters(im, (256, 66), "NEBULA 9", 74, CHROME(), 0.3, ((9, (10, 10, 40)), (5, (255, 60, 160))))
    letters(im, (300, 486), "INSERT COIN", 26, (255, 230, 90), 0.2, ((5, (0, 0, 0)),))
    return frame(im, (250, 250, 250))


def dusk():
    """Out of the window: the houses opposite, and somebody else's telly."""
    im = slope_down((24, 22, 62), (62, 40, 100), (150, 70, 116), (236, 128, 92), (250, 180, 110))
    d = ImageDraw.Draw(im)
    d.ellipse([90, 60, 134, 104], fill=(246, 240, 214)); d.ellipse([104, 54, 146, 98], fill=(42, 32, 80))
    for i in range(3):
        x = i * 200 - 60
        d.polygon([(x, 330), (x + 30, 262), (x + 170, 262), (x + 200, 330)], fill=(38, 24, 44))
        d.rectangle([x, 330, x + 200, N], fill=(54, 32, 44))
        d.rectangle([x + 140, 226, x + 168, 270], fill=(32, 20, 38))
        d.line([(x + 60, 262), (x + 60, 190)], fill=(20, 14, 28), width=4)
        for j in range(4):
            d.line([(x + 36 + j * 5, 196 + j * 9), (x + 84 - j * 5, 196 + j * 9)], fill=(20, 14, 28), width=3)
        for wx, on in ((30, i == 0), (120, i == 1)):
            for wy in (356, 440):
                lit = on != (wy == 440)
                d.rectangle([x + wx, wy, x + wx + 50, wy + 56], fill=(255, 206, 110) if lit else (36, 30, 58), outline=(196, 180, 170), width=5)
                d.line([(x + wx + 25, wy), (x + wx + 25, wy + 56)], fill=(196, 180, 170), width=4)
    a = values(im)
    y, x = np.mgrid[0:N, 0:N]
    a = a + (np.exp(-np.hypot(x - 420, y - 300) / 46) * 0.9)[..., None] * rgb("ffa040")
    im = picture(a)
    d = ImageDraw.Draw(im)
    d.line([(446, N), (446, 306), (420, 296)], fill=(16, 12, 20), width=8)
    d.rounded_rectangle([402, 290, 438, 304], 6, fill=(255, 236, 190))
    return im


def shade():
    x = np.arange(N) / N
    y = np.arange(N) / N
    c = pick(rgb("ffd890", "ffc468", "e2943a"), np.abs(y - 0.45)[:, None] * 1.7 * np.ones((1, N)))
    c = c * (0.86 + 0.14 * np.abs(np.sin(x * math.pi * 16)))[None, :, None]
    fringe = (y > 0.8)[:, None] & ((x * 64) % 1 < 0.42)[None, :]
    c = np.where(fringe[..., None], c * 0.45, c)
    c[int(0.77 * N):int(0.8 * N)] = rgb("8a4a20")
    return picture(c)


def cube():
    im = paper((16, 16, 18))
    d = ImageDraw.Draw(im)
    c = [(200, 30, 36), (30, 90, 180), (240, 200, 40), (30, 140, 70), (240, 240, 236), (236, 112, 30)]
    for i in range(9):
        x, y = 14 + i % 3 * 164, 14 + i // 3 * 164
        d.rounded_rectangle([x, y, x + 154, y + 154], 18, fill=c[[0, 4, 1, 3, 5, 2, 2, 0, 4][i]])
    return im


def magazine():
    im = slope_down((200, 40, 30), (240, 150, 50), (90, 30, 40))
    d = ImageDraw.Draw(im)
    castle(d, 340, 400, 17, (40, 16, 28))
    for t in (-1, 1):       # crossed swords behind a shield
        a, b = (170 - t * 110, 430), (170 + t * 100, 150)
        d.line([a, b], fill=(236, 240, 250), width=16)
        u = ((a[0] * 0.82 + b[0] * 0.18), (a[1] * 0.82 + b[1] * 0.18))
        d.line([(u[0] - 24, u[1] - t * 24 * 0.75), (u[0] + 24, u[1] + t * 24 * 0.75)], fill=(214, 164, 60), width=12)
    d.polygon([(90, 210), (250, 210), (250, 320), (170, 420), (90, 320)], fill=(30, 60, 130), outline=(240, 220, 160), width=10)
    d.polygon([(100, 300), (170, 240), (240, 300), (240, 336), (170, 276), (100, 336)], fill=(240, 220, 160))
    d.rectangle([0, 0, N, 104], fill=(250, 220, 60))
    letters(im, (256, 50), "LEAD & LANCE", 60, (170, 20, 26), 0.12, ((5, (30, 10, 10)),))
    letters(im, (420, 128), "No. 64   85p", 24, (255, 250, 220))
    d.rectangle([0, 456, N, N], fill=(24, 18, 30))
    letters(im, (256, 484), "FREE SCENARIO INSIDE!", 32, (255, 236, 90))
    return im


def cassette():
    im = paper((38, 38, 42))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([40, 30, 472, 372], 14, fill=(236, 226, 200))
    for i, c in enumerate(((214, 60, 40), (240, 150, 50), (246, 210, 90))):
        d.rectangle([40, 210 + i * 30, 472, 236 + i * 30], fill=c)
    letters(im, (256, 86), "MIX TAPE  SIDE A", 36, (40, 50, 130), 0.2, face="DejaVuSerif-Bold.ttf")
    d.line([(70, 130), (440, 130)], fill=(120, 110, 100), width=4)
    d.rounded_rectangle([130, 180, 382, 300], 50, fill=(20, 20, 24))
    for x in (190, 322):
        d.ellipse([x - 40, 200, x + 40, 280], fill=(240, 240, 240)); d.ellipse([x - 24, 216, x + 24, 264], fill=(24, 24, 28))
    d.polygon([(110, 512), (134, 410), (378, 410), (402, 512)], fill=(58, 58, 64))
    return im


def stereo():
    """A personal stereo, blue and silver."""
    im = paper((36, 62, 120))
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, N, 96], fill=(176, 180, 190))
    d.rounded_rectangle([60, 140, 452, 420], 18, fill=(20, 24, 34), outline=(150, 156, 170), width=8)
    d.rounded_rectangle([120, 190, 392, 370], 40, fill=(210, 150, 60))
    for x in (190, 322):
        d.ellipse([x - 34, 246, x + 34, 314], fill=(20, 24, 34))
    letters(im, (256, 48), "STROLLA", 50, (30, 40, 80), 0.25, wide=1.2)
    letters(im, (256, 464), "STEREO CASSETTE PLAYER", 24, (220, 224, 234))
    return im


def cola():
    im = paper((186, 24, 34))
    d = ImageDraw.Draw(im)
    for off in (0, 256):
        letters(im, (128 + off, 256), "FIZZ", 88, (255, 250, 240), 0.3, ((9, (110, 8, 20)),), turn=12)
        letters(im, (150 + off, 336), "COLA", 44, (255, 220, 90), 0.3, turn=12)
    d.rectangle([0, 0, N, 40], fill=(196, 198, 206)); d.rectangle([0, 472, N, N], fill=(196, 198, 206))
    return im


def crisps():
    im = slope_down((40, 150, 80), (24, 110, 60))
    d = ImageDraw.Draw(im)
    d.ellipse([70, 240, 442, 450], fill=(250, 226, 120))
    for i in range(9):
        x, y = 130 + i % 5 * 56 + i // 5 * 20, 310 + i // 5 * 50
        d.ellipse([x, y, x + 74, y + 46], fill=(236, 186, 70), outline=(190, 130, 40), width=4)
    letters(im, (256, 130), "KRINKS", 100, (255, 240, 110), 0.15, ((13, (170, 20, 30)),))
    letters(im, (256, 214), "CHEESE & ONION", 34, (255, 255, 255))
    for y in (0, 484):
        for x in range(0, N, 16):
            d.rectangle([x, y, x + 8, y + 28], fill=(20, 80, 46))
    return im


def dartboard():
    im = paper((24, 20, 20))
    d = ImageDraw.Draw(im)
    for i in range(20):
        a = i * 18 - 99
        dark = i % 2 == 0
        for r, c in ((196, (170, 30, 34) if dark else (30, 110, 60)), (184, (24, 22, 22) if dark else (226, 210, 170)), (116, (170, 30, 34) if dark else (30, 110, 60)), (104, (24, 22, 22) if dark else (226, 210, 170))):
            d.pieslice([256 - r, 256 - r, 256 + r, 256 + r], a, a + 18, fill=c)
        t = math.radians(a + 9)
        letters(im, (256 + 222 * math.cos(t), 256 + 222 * math.sin(t)), str([20, 1, 18, 4, 13, 6, 10, 15, 2, 17, 3, 19, 7, 16, 8, 11, 14, 9, 12, 5][i]), 28, (230, 226, 214))
    d.ellipse([236, 236, 276, 276], fill=(30, 110, 60)); d.ellipse([247, 247, 265, 265], fill=(170, 30, 34))
    return im


def telephone():
    """Push buttons: the last word in 1986."""
    im = paper((212, 196, 160))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([110, 90, 402, 470], 20, fill=(188, 172, 138))
    for i, s in enumerate("123456789*0#"):
        x, y = 134 + i % 3 * 86, 112 + i // 3 * 88
        d.rounded_rectangle([x, y, x + 68, y + 66], 10, fill=(66, 54, 44))
        letters(im, (x + 34, y + 32), s, 36, (240, 230, 210))
    return im


def calendar():
    im = paper((240, 234, 218))
    im.paste(slope_down((120, 170, 220), (220, 230, 230)).crop((0, 0, N, 250)), (0, 0))
    d = ImageDraw.Draw(im)
    d.polygon([(0, 250), (0, 190), (180, 150), (360, 200), (N, 170), (N, 250)], fill=(80, 130, 60))
    castle(d, 270, 190, 14, (130, 124, 118))
    d.rectangle([0, 250, N, 300], fill=(180, 40, 40))
    letters(im, (256, 275), "JUNE 1986", 34, (255, 250, 230))
    for i in range(30):
        x, y = 38 + (i + 6) % 7 * 72, 326 + (i + 6) // 7 * 35
        letters(im, (x, y), str(i + 1), 21, (180, 40, 40) if (i + 6) % 7 > 4 else (50, 46, 50))
    d.ellipse([20 + 5 * 72, 377, 56 + 5 * 72, 413], outline=(30, 60, 180), width=5)
    return worn(im, 81, 0.04)


def sleeve():
    im = paper((236, 90, 120))
    d = ImageDraw.Draw(im)
    for i, c in enumerate(((60, 200, 210), (250, 220, 80), (60, 40, 110))):
        d.polygon([(0, 150 + i * 90), (N, 20 + i * 90), (N, 90 + i * 90), (0, 220 + i * 90)], fill=c)
    d.polygon([(256, 150), (400, 420), (112, 420)], outline=(255, 255, 255), width=12)
    d.ellipse([190, 250, 322, 382], fill=(20, 16, 40))
    letters(im, (256, 70), "SYNTHETIKA", 60, (255, 255, 255), 0.2, ((7, (60, 40, 110)),))
    letters(im, (256, 466), "electric hearts", 34, (255, 255, 255), 0.2)
    return frame(im, (240, 236, 230), 6)


def corkboard():
    a = pick(rgb("8a5c30", "b07c46", "c89a62"), fractal(60, 91, 2) * 0.7 + fractal(6, 92) * 0.3)
    im = picture(a)
    d = ImageDraw.Draw(im)
    notes = [((30, 40, 210, 190), (250, 246, 236)), ((240, 30, 380, 170), (246, 226, 120)), ((400, 50, 490, 190), (240, 240, 244)), ((40, 230, 200, 460), (226, 236, 246)), ((230, 210, 480, 380), (250, 246, 236)), ((250, 400, 370, 490), (250, 170, 170)), ((390, 400, 490, 480), (200, 236, 190))]
    for i, (b, c) in enumerate(notes):
        d.rectangle([b[0] + 6, b[1] + 8, b[2] + 6, b[3] + 8], fill=(70, 44, 24)); d.rectangle(b, fill=c)
        if i in (0, 2, 4):      # snaps
            d.rectangle([b[0] + 8, b[1] + 8, b[2] - 8, b[3] - 26], fill=[(120, 170, 220), 0, (90, 110, 150), 0, (70, 120, 60)][i])
            castle(d, (b[0] + b[2]) / 2, b[3] - 26, (b[2] - b[0]) / 20, (110, 104, 100))
        else:
            for y in range(int(b[1]) + 24, int(b[3]) - 10, 18):
                d.line([(b[0] + 12, y), (b[2] - int(R.integers(14, 50)), y)], fill=(90, 90, 130), width=3)
        d.ellipse([(b[0] + b[2]) / 2 - 7, b[1] - 4, (b[0] + b[2]) / 2 + 7, b[1] + 10], fill=[(200, 40, 40), (40, 80, 180), (240, 200, 50)][i % 3])
    return im


# In the order of the list in view/den.gd.
ALL = [wallpaper, pine, carpet, artex, lambda: veneer(21, "4e2c16", "6e4022", "8a5630"), brushed, telly, recorder, hifi, speaker, books, boxes,
       tapes, records, sunset, metal, space, keyboard, cabinet, arcade, cord, dusk, curtains, shade,
       cube, magazine, cassette, stereo, cola, crisps, dartboard, telephone, calendar, sleeve, plastic, corkboard]


if __name__ == "__main__":
    sheet = Image.new("RGB", (KEEP * SIDE, KEEP * SIDE))
    for i, one in enumerate(ALL):
        sheet.paste(one().resize((KEEP, KEEP), Image.BOX), (i % SIDE * KEEP, i // SIDE * KEEP))
    sheet.save(os.path.join(OUT, "room.webp"), quality=90, method=6)
