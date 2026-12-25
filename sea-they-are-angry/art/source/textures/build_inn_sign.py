"""The board that hangs out over the door of The Creel: a lobster and the pot he's just
walked out of, gilt lettering, and a good many winters of weather.

    python3 art/source/textures/build_inn_sign.py art/textures

Hung by scenes/harbour/town_house.gd (_hanging_sign), both sides the same.
"""
import math
import os
import random
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

W, H = 384, 496
K = 4                 # painted this much bigger, then brought down
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "..", "..", "textures")
FONT = os.path.join(HERE, "..", "..", "..", "fonts", "IMFellEnglishSC.ttf")
R = random.Random(7)

GROUND = (17, 30, 36)
GILT = (226, 184, 92)
GILT_DARK = (128, 88, 32)

w, h = W * K, H * K
img = Image.new("RGB", (w, h), GROUND)
d = ImageDraw.Draw(img)


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def stroke(draw, pts, wide, col):
    """A brush line whose width changes along it: `wide` is a number or two (start, end)."""
    a, b = wide if isinstance(wide, tuple) else (wide, wide)
    dense = []
    for i in range(len(pts) - 1):
        n = max(2, int(math.dist(pts[i], pts[i + 1]) / 3))
        dense += [(pts[i][0] + (pts[i + 1][0] - pts[i][0]) * j / n, pts[i][1] + (pts[i + 1][1] - pts[i][1]) * j / n) for j in range(n)]
    dense.append(pts[-1])
    for i, (x, y) in enumerate(dense):
        r = (a + (b - a) * i / max(1, len(dense) - 1)) * 0.5
        draw.ellipse((x - r, y - r, x + r, y + r), fill=col)


def curve(p0, p1, p2, n=40):
    return [((1 - t) ** 2 * p0[0] + 2 * t * (1 - t) * p1[0] + t * t * p2[0],
             (1 - t) ** 2 * p0[1] + 2 * t * (1 - t) * p1[1] + t * t * p2[1]) for t in [i / n for i in range(n + 1)]]


# ---- the picture: an arched window on an evening sea ----
left, right, top, foot = 0.115 * w, 0.885 * w, 0.235 * h, 0.865 * h
arch = 0.30 * w
panel = Image.new("L", (w, h), 0)
pd = ImageDraw.Draw(panel)
pd.rectangle((left, top + arch * 0.62, right, foot), fill=255)
pd.ellipse((left, top, right, top + arch * 1.24), fill=255)

scene = Image.new("RGB", (w, h))
s = ImageDraw.Draw(scene)
sky_foot = 0.555 * h
for y in range(h):
    t = max(0.0, min(1.0, (y - top) / (sky_foot - top)))
    s.line((0, y, w, y), fill=lerp((58, 104, 120), (236, 196, 128), t ** 1.4))
# Cloud, in long strokes.
for _ in range(26):
    y = top + (sky_foot - top) * R.uniform(0.15, 0.95)
    x = R.uniform(left, right)
    t = (y - top) / (sky_foot - top)
    length = R.uniform(0.12, 0.34) * w
    stroke(s, curve((x, y), (x + length * 0.5, y - R.uniform(4, 26)), (x + length, y + R.uniform(-6, 6))), (R.uniform(10, 26), 3), lerp((92, 132, 140), (250, 220, 160), t))
# The sun going down, and the light of it on the water.
sx = 0.685 * w
s.ellipse((sx - 78, sky_foot - 150, sx + 78, sky_foot + 6), fill=(252, 226, 158))
for y in range(int(sky_foot), h):
    t = min(1.0, (y - sky_foot) / (foot - sky_foot) * 1.6)
    s.line((0, y, w, y), fill=lerp((64, 112, 112), (20, 52, 62), t))
for _ in range(170):
    y = sky_foot + (foot - sky_foot) * R.random() ** 1.5 * 0.7
    near = (y - sky_foot) / (foot - sky_foot)
    shine = R.random() < 0.42
    x = sx + R.gauss(0, 60 + 160 * near) if shine else R.uniform(left, right)
    length = R.uniform(24, 70) * (0.6 + 1.6 * near)
    col = lerp((250, 214, 140), (206, 160, 96), R.random()) if shine else lerp((92, 142, 138), (12, 40, 50), R.random())
    stroke(s, curve((x - length, y), (x, y - 6 - 10 * near), (x + length, y)), 3 + 7 * near, col)
# The light, away out on its rock.
lx = 0.265 * w
s.polygon([(lx - 120, sky_foot + 4), (lx - 70, sky_foot - 34), (lx - 20, sky_foot - 46), (lx + 50, sky_foot - 30), (lx + 120, sky_foot + 4)], fill=(44, 60, 62))
for i, col in enumerate([(236, 226, 206), (168, 44, 34), (236, 226, 206), (168, 44, 34), (236, 226, 206)]):
    a, b = i / 5, (i + 1) / 5
    ya, yb = sky_foot - 44 - 190 * a, sky_foot - 44 - 190 * b
    ra, rb = 30 - 12 * a, 30 - 12 * b
    s.polygon([(lx - ra, ya), (lx + ra, ya), (lx + rb, yb), (lx - rb, yb)], fill=col)
s.rectangle((lx - 15, sky_foot - 264, lx + 15, sky_foot - 234), fill=(255, 232, 150))
s.polygon([(lx - 22, sky_foot - 264), (lx + 22, sky_foot - 264), (lx, sky_foot - 292)], fill=(120, 30, 24))
# The stones they're on.
s.polygon([(0, 0.735 * h), (0.24 * w, 0.715 * h), (0.52 * w, 0.728 * h), (0.80 * w, 0.712 * h), (w, 0.728 * h), (w, h), (0, h)], fill=(92, 74, 54))
for _ in range(240):
    x, y = R.uniform(0, w), R.uniform(0.735, 0.87) * h
    rr = R.uniform(8, 34)
    c = lerp((62, 50, 40), (168, 138, 98), R.random())
    s.ellipse((x - rr, y - rr * 0.4, x + rr, y + rr * 0.4), fill=c)
    s.arc((x - rr, y - rr * 0.4, x + rr, y + rr * 0.4), 20, 160, fill=lerp(c, (20, 16, 14), 0.6), width=4)

# ---- the creel ----
base_y = 0.748 * h
cx, half, up = 0.60 * w, 0.225 * w, 0.255 * w
lean = (0.105 * w, -0.040 * h)       # how far the far end is from the near one


def hoop(k, n=60):
    ox, oy = cx - half * 0.45 + lean[0] * k * 1.9, base_y + lean[1] * k
    return [(ox + math.cos(math.pi * i / n) * half * 0.92, oy - math.sin(math.pi * i / n) ** 0.85 * up) for i in range(n + 1)]


shade = Image.new("L", (w, h), 0)
sd = ImageDraw.Draw(shade)
sd.ellipse((cx - half * 1.75, base_y - 40, cx + half * 1.9, base_y + 90), fill=150)
scene.paste((26, 20, 18), (0, 0), shade.filter(ImageFilter.GaussianBlur(22)))
s = ImageDraw.Draw(scene)
inside = Image.new("L", (w, h), 0)
ind = ImageDraw.Draw(inside)
for i in range(30):
    ind.polygon(hoop(i / 29.0), fill=128)
scene.paste((40, 32, 26), (0, 0), inside)
s = ImageDraw.Draw(scene)
# The far hoop, then the net laced over, then the near ones.
stroke(s, hoop(1.0), 20, (92, 60, 32))
for i in range(-14, 26):
    for way in (1, -1):
        pts = []
        for j in range(25):
            k = j / 24.0
            a = (i / 12.0 + way * k * 0.55) * math.pi
            if 0.0 <= a <= math.pi:
                ox, oy = cx - half * 0.45 + lean[0] * k * 1.9, base_y + lean[1] * k
                pts.append((ox + math.cos(a) * half * 0.92, oy - math.sin(a) ** 0.85 * up))
        if len(pts) > 1:
            stroke(s, pts, 6, (206, 178, 122))
near = hoop(0.0)
for i in range(1, 12):                 # the net across the near end, round its eye
    a = math.pi * i / 12.0
    ex, ey = cx - half * 0.45, base_y - up * 0.42
    stroke(s, [near[int(i * 5)], (ex + math.cos(a) * 62, ey - math.sin(a) * 62)], 6, (222, 194, 138))
    if i % 2:
        stroke(s, [(ex + math.cos(a + 1.5) * half * 0.9, base_y - 8), (ex + math.cos(-a) * 62, ey - math.sin(-a) * 62)], 6, (198, 168, 112))
ex, ey = cx - half * 0.45, base_y - up * 0.42
s.ellipse((ex - 60, ey - 60, ex + 60, ey + 60), fill=(24, 20, 18), outline=(168, 118, 62), width=14)
stroke(s, hoop(0.5), 22, (124, 82, 42))
stroke(s, near, 30, (74, 46, 26))
stroke(s, [(x - 4, y - 5) for x, y in near], 18, (176, 122, 64))
for k in (0.0, 0.25, 0.5, 0.75, 1.0):   # the base's slats, and its near runner
    ox, oy = cx - half * 0.45 + lean[0] * k * 1.9, base_y + lean[1] * k
    stroke(s, [(ox - half * 0.96, oy + 6), (ox + half * 0.96, oy + 6)], 24 - 8 * k, lerp((136, 92, 50), (84, 56, 34), k))
stroke(s, curve((cx + half * 1.45, base_y - 20), (cx + half * 1.9, base_y + 70), (cx + half * 0.7, base_y + 78)), 15, (216, 188, 134))
stroke(s, curve((cx + half * 0.7, base_y + 78), (cx + half * 0.1, base_y + 84), (cx + half * 0.5, base_y + 112)), 15, (196, 166, 112))

# ---- the lobster ----
DARK, BODY, LIT = (66, 14, 12), (190, 48, 26), (244, 138, 82)
beast = Image.new("RGBA", (w, h), (0, 0, 0, 0))
g = ImageDraw.Draw(beast)
org, turn, size = (0.392 * w, 0.690 * h), math.radians(-34), 0.445 * w


def at(x, y):
    """From the lobster's own space (y ahead, one unit from tail to nose) to the board."""
    x, y = x * size, -y * size
    return (org[0] + x * math.cos(turn) - y * math.sin(turn), org[1] + x * math.sin(turn) + y * math.cos(turn))


def lump(x, y, rx, ry, a=0.0, col=BODY, rim=9):
    def ring(kx, ky, ox=0.0, oy=0.0):
        pts = []
        for i in range(48):
            t = math.tau * i / 48
            px, py = math.cos(t) * rx * kx + ox, math.sin(t) * ry * ky + oy
            pts.append(at(x + px * math.cos(a) - py * math.sin(a), y + px * math.sin(a) + py * math.cos(a)))
        return pts
    grow = rim / size
    g.polygon(ring(1 + grow / rx, 1 + grow / ry), fill=DARK)
    g.polygon(ring(1, 1), fill=col)
    g.polygon(ring(0.62, 0.62, -rx * 0.22, ry * 0.18), fill=lerp(col, LIT, 0.42))
    g.polygon(ring(0.26, 0.30, -rx * 0.36, ry * 0.34), fill=lerp(col, (255, 220, 180), 0.62))


def limb(pts, wide, col=BODY):
    p = [at(*q) for q in pts]
    stroke(g, p, (wide[0] + 14, wide[1] + 12), DARK)
    stroke(g, p, wide, col)


for sx_ in (-1, 1):                    # feelers, then legs
    stroke(g, curve(at(sx_ * 0.03, 0.30), at(sx_ * 0.22, 0.62), at(sx_ * (0.46 if sx_ > 0 else 0.30), 0.60 if sx_ > 0 else 0.66)), (11, 5), DARK)
    stroke(g, curve(at(sx_ * 0.03, 0.30), at(sx_ * 0.22, 0.62), at(sx_ * (0.46 if sx_ > 0 else 0.30), 0.60 if sx_ > 0 else 0.66)), (6, 3), (226, 104, 58))
    for i in range(4):
        y = 0.17 - i * 0.062
        limb([(sx_ * 0.06, y), (sx_ * 0.18, y + 0.05 - i * 0.022), (sx_ * 0.245, y - 0.05 - i * 0.022)], (13, 6), (176, 44, 26))
for i in range(5):                     # the fan of the tail
    a = math.radians(-52 + 26 * i)
    lump(math.sin(a) * 0.082, -0.425 - math.cos(a) * 0.058, 0.032, 0.066, math.pi + -a, lerp(BODY, DARK, 0.18 if i % 2 else 0.0), 8)
for i in range(6):
    lump(0.0, -0.395 + i * 0.062, 0.052 + 0.0068 * i, 0.046, 0.0, lerp(BODY, DARK, 0.10 * (i % 2)))
lump(0.0, 0.115, 0.094, 0.185)
g.polygon([at(-0.05, 0.27), at(0.05, 0.27), at(0.0, 0.375)], fill=DARK)
g.polygon([at(-0.036, 0.272), at(0.036, 0.272), at(0.0, 0.352)], fill=(214, 78, 42))
stroke(g, curve(at(-0.082, 0.075), at(0.0, 0.015), at(0.082, 0.075)), 7, DARK)
for sx_ in (-1, 1):
    ex_, ey_ = at(sx_ * 0.047, 0.292)
    g.ellipse((ex_ - 15, ey_ - 15, ex_ + 15, ey_ + 15), fill=(12, 8, 8))
    g.ellipse((ex_ - 9, ey_ - 11, ex_ - 1, ey_ - 3), fill=(240, 232, 214))
for sx_, big in ((-1, 1.0), (1, 0.84)):  # the claws: one to crush, one to cut
    wrist = (sx_ * 0.205, 0.345)
    limb([(sx_ * 0.072, 0.225), (sx_ * 0.165, 0.245), wrist], (24, 30))
    a = -sx_ * 0.16
    lump(wrist[0] + sx_ * 0.020, wrist[1] + 0.115 * big, 0.072 * big, 0.125 * big, a)
    lump(wrist[0] - sx_ * 0.048 * big, wrist[1] + 0.200 * big, 0.030 * big, 0.082 * big, a + sx_ * 0.42)
    lump(wrist[0] + sx_ * 0.052 * big, wrist[1] + 0.232 * big, 0.036 * big, 0.096 * big, a - sx_ * 0.12)
    for i in range(4):
        tx, ty = at(wrist[0] + sx_ * (0.006 + 0.008 * i) * big, wrist[1] + (0.170 + 0.032 * i) * big)
        g.ellipse((tx - 8, ty - 8, tx + 8, ty + 8), fill=(246, 214, 170))
shadow = Image.new("L", (w, h), 0)
shadow.paste(150, (18, 30), beast.split()[3])
scene.paste((22, 16, 14), (0, 0), shadow.filter(ImageFilter.GaussianBlur(14)))
scene.paste(beast, (0, 0), beast)

img.paste(scene, (0, 0), panel)
d = ImageDraw.Draw(img)

# ---- the gilding ----
d.arc((left - 6, top - 6, right + 6, top + arch * 1.24 + 6), 180, 360, fill=GILT, width=14)
for x in (left - 6, right - 8):
    d.rectangle((x, top + arch * 0.62, x + 13, foot), fill=GILT)
d.rectangle((left - 6, foot - 4, right + 5, foot + 9), fill=GILT)
m, cut = 0.038 * w, 0.062 * w
line = [(m + cut, m), (w - m - cut, m), (w - m, m + cut), (w - m, h - m - cut), (w - m - cut, h - m), (m + cut, h - m), (m, h - m - cut), (m, m + cut), (m + cut, m)]
stroke(d, line, 13, GILT)


def letter(text, y, high, spread=0.0):
    f = ImageFont.truetype(FONT, int(high))
    total = sum(f.getlength(c) for c in text) + spread * (len(text) - 1)
    x = (w - total) / 2
    for c in text:
        for off, col in ((9, (6, 10, 12)), (4, GILT_DARK), (0, GILT)):
            d.text((x + off, y + off), c, font=f, fill=col, anchor="ls")
        d.text((x - 1, y - 3), c, font=f, fill=(246, 214, 134), anchor="ls")
        d.text((x, y), c, font=f, fill=GILT, anchor="ls")
        x += f.getlength(c) + spread


letter("The Creel", 0.180 * h, 0.128 * h, 6)
letter("Morag Duthie", 0.937 * h, 0.060 * h, 5)

# ---- and the weather ----
pic = np.asarray(img.resize((W, H), Image.LANCZOS), float) / 255.0
rng = np.random.default_rng(3)


def fbm(sx, sy, seed_beta=1.6):
    f1 = np.fft.fftfreq(H)[:, None] * H / sy
    f2 = np.fft.fftfreq(W)[None, :] * W / sx
    k = np.sqrt(f1 * f1 + f2 * f2)
    k[0, 0] = 1.0
    out = np.real(np.fft.ifft2(np.fft.fft2(rng.standard_normal((H, W))) * k ** (-seed_beta / 1.0)))
    return (out - out.mean()) / out.std()


yy, xx = np.mgrid[0:H, 0:W]
edge = np.minimum(np.minimum(xx, W - 1 - xx), np.minimum(yy, H - 1 - yy)) / 40.0
grain = fbm(5.0, 0.35, 1.1)          # up and down, the way the boards run
blotch = fbm(1.0, 1.0, 1.7)
pic *= (1.0 + 0.045 * grain + 0.05 * blotch)[..., None]
faded = pic.mean(axis=2, keepdims=True)
pic = pic * 0.90 + faded * 0.06 + 0.014
# Paint gone where the frost has got under it: bare grey wood, most at the edges.
bare = 0.75 * grain + 0.95 * blotch + 1.05 * np.clip(1.0 - edge, 0, 1) ** 2 + 0.35 * np.clip(yy / H - 0.8, 0, 1) / 0.2
gone = np.clip((bare - 2.62) * 3.2, 0, 1)[..., None]
lip = (np.clip((bare - 2.35) * 3.2, 0, 1)[..., None] - gone).clip(0, 1)
wood = np.array([0.36, 0.32, 0.27]) * (1.0 + 0.16 * grain[..., None])
pic = pic * (1.0 - 0.34 * lip)
pic = pic * (1.0 - gone) + wood * gone
# Rust weeping from the two hooks, and dirt under the top edge.
for hx in (0.5 - 0.2167 / 0.48 * 0.44, 0.5 + 0.2167 / 0.48 * 0.44):
    run = np.exp(-((xx / W - hx) / 0.011) ** 2) * np.exp(-yy / H * 7.0) * (0.75 + 0.25 * np.clip(blotch, -1, 1))
    pic = pic * (1.0 - 0.6 * run[..., None]) + np.array([0.28, 0.12, 0.05]) * 0.6 * run[..., None]
pic *= (1.0 - 0.28 * np.exp(-yy / H * 26.0))[..., None]
Image.fromarray((np.clip(pic, 0, 1) * 255).astype("uint8")).save(os.path.join(OUT, "inn_sign.png"))
