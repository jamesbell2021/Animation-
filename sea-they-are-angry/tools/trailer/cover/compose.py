"""Puts the cover together: the sky, what Blender drew, the shot, the name, and the colour.

    python3 compose.py work_dir out.png [WIDTHxHEIGHT] [plain]

work_dir is the one cover_scene.py drew into. The picture's made at the size it was drawn
and brought down to WIDTHxHEIGHT; "plain" leaves the name and the shot off, to look at the scene.
"""
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

from sky import fbm, rays, sky, st

TITLE_FONT = str(Path(__file__).resolve().parents[3] / "fonts/IMFellEnglishSC.ttf")
D, OUT = Path(sys.argv[1]), Path(sys.argv[2])
PLAIN = "plain" in sys.argv[3:]
SIZE = next((tuple(int(v) for v in a.split("x")) for a in sys.argv[3:] if a[0].isdigit()), None)

lay = np.load(D / "all.npy").astype(np.float32)
H, W = lay.shape[:2]
fr = np.load(D / "front.npy").astype(np.float32) if (D / "front.npy").exists() else np.zeros_like(lay)


# ---------------------------------------------------------------- small helpers
def rgb(*v):
    return np.array(v, np.float32)


def blur(m, px):
    im = Image.fromarray((np.clip(m, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(px))
    return np.asarray(im, np.float32) / 255.0


def grow(m, px):
    """Every edge moved out by so many pixels, corners rounded."""
    n = int(np.ceil(px + 0.5))
    out, p = m.copy(), np.pad(m, n)
    for dy in range(-n, n + 1):
        for dx in range(-n, n + 1):
            k = np.clip(px + 0.5 - np.hypot(dx, dy), 0, 1)
            if k > 0 and (dx or dy):
                np.maximum(out, p[n + dy:n + dy + H, n + dx:n + dx + W] * k, out=out)
    return out


def lay_on(img, colour, k):
    return img + (np.asarray(colour, np.float32) - img) * k[..., None]


def screen(img, light):
    return 1 - (1 - np.clip(img, 0, 1)) * (1 - np.clip(light, 0, 1))


def film(c, white=5.5):
    """Bright without burning out: the colour's kept as it goes over, and only the very
    brightest goes to white."""
    c = np.maximum(c, 0)
    l = c.max(-1, keepdims=True)
    k = l * (1 + l / white ** 2) / (1 + l)
    o = c / np.maximum(l, 1e-6) * k
    return o + (k - o) * np.clip((l - 3.6) / 10.0, 0, 1) * 0.8


def show(c):
    c = np.clip(c, 0, 1)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.maximum(c, 1e-9) ** (1 / 2.4) - 0.055)


# ---------------------------------------------------------------- the sky, behind it all
def picture():
    cx, cy, cz, lx, ly, lz, lens = np.load(D / "lens.npy")
    f = np.array([lx - cx, ly - cy, lz - cz])
    f /= np.linalg.norm(f)
    r = np.cross(f, [0, 0, 1.0])
    r /= np.linalg.norm(r)
    u = np.cross(r, f)
    x, y = np.meshgrid(((np.arange(W) + 0.5) / W - 0.5) / lens, (0.5 - (np.arange(H) + 0.5) / H) * H / W / lens)
    d = f + x[..., None] * r + y[..., None] * u
    d /= np.linalg.norm(d, axis=-1, keepdims=True)
    az = np.arctan2(d[..., 0] * np.sign(r[0]), -d[..., 1]).astype(np.float32)
    el = np.arcsin(d[..., 2]).astype(np.float32)
    sun = (0.0, 0.21)
    s = sky(az, el, sun) * (0.80 + 1.15 * rays(az, el, sun)[..., None])
    out = show(film((lay[..., :3] + s * (1 - lay[..., 3:4])) * 1.75) * 1.10)
    # The light that spills out of its eyes and the lamp.
    own = np.clip(lay[..., :3], 0, 4) * np.clip((lay[..., :3].max(-1) - 1.15) * (lay[..., 0] > lay[..., 2] * 1.6), 0, 1)[..., None]
    spill = np.stack([blur(own[..., i] / 3, W * 0.012) + 0.9 * blur(own[..., i] / 3, W * 0.035) for i in range(3)], -1)
    return screen(out, spill * 1.3)


# ---------------------------------------------------------------- the shotgun going off
def shot(img):
    at = {}
    for row in open(D / "marks.txt"):
        k, x, y = row.split()
        at[k] = np.array((float(x) * W, float(y) * H))
    m0 = at["muzzle"]
    ax = at["aim"] - m0
    ax = ax / max(np.hypot(*ax), 1e-6)
    gx, gy = np.meshgrid(np.arange(W) + 0.5, np.arange(H) + 0.5)
    al = ((gx - m0[0]) * ax[0] + (gy - m0[1]) * ax[1]) / W            # along the barrel, and across it
    ac = (-(gx - m0[0]) * ax[1] + (gy - m0[1]) * ax[0]) / W
    n1 = fbm(gx / W * 40, gy / W * 40, 33, 4) - 0.5
    n2 = fbm(gx / W * 95, gy / W * 95, 34, 3) - 0.5
    along = al / 0.088
    # A pear of fire: narrow at the barrel, fat past the middle, torn at the end.
    fat = 0.0055 + 0.0245 * np.sin(np.clip(along, 0, 1) ** 0.8 * math.pi) ** 0.8
    tear = 1.0 + 1.5 * n1 * st(0.1, 0.7, along) + 1.3 * n2 * st(0.1, 0.6, along)
    q = 1 - np.maximum(np.abs(ac) / np.maximum(fat * tear, 1e-6), st(0.55, 1.12, along + 0.9 * n1 + 0.7 * n2) * 1.02)
    q = np.where(al < -0.001, -1, q)
    far = np.hypot(al - 0.032, ac)
    halo = np.exp(-(far / 0.050) ** 1.4) * 0.95 + np.exp(-(far / 0.13) ** 1.2) * 0.35
    img = screen(img, halo[..., None] * rgb(1.0, 0.40, 0.05))
    hot = np.clip(q * 1.2 - np.clip(along - 0.35, 0, 1) * 0.55, 0, 1)
    red, warm, white = rgb(0.90, 0.17, 0.02), rgb(1.0, 0.78, 0.14), rgb(1.0, 0.99, 0.92)
    flame = red + (warm - red) * st(0.0, 0.22, hot)[..., None]
    flame = flame + (white - flame) * st(0.22, 0.55, hot)[..., None]
    img = img + (flame - img) * st(0.0, 0.16, q)[..., None]
    # Sparks thrown on ahead of it.
    rnd = np.random.RandomState(5)
    sparks = Image.new("L", (W * 2, H * 2), 0)
    pen = ImageDraw.Draw(sparks)
    for _ in range(26):
        a, r, l = rnd.normal(0, 0.30), rnd.uniform(0.045, 0.115), rnd.uniform(0.003, 0.010)
        v = np.array((ax[0] * math.cos(a) - ax[1] * math.sin(a), ax[0] * math.sin(a) + ax[1] * math.cos(a)))
        p0, p1 = (m0 + v * r * W) * 2, (m0 + v * (r + l) * W) * 2
        pen.line([tuple(p0), tuple(p1)], fill=int(rnd.uniform(150, 255)), width=max(1, round(W * 0.0032)))
    return lay_on(img, (1.0, 0.95, 0.62), np.asarray(sparks.resize((W, H), Image.LANCZOS), np.float32) / 255.0)


# ---------------------------------------------------------------- the name
def line_mask(text, box, bold=0.0, track=0.0, arch=0.0):
    """One line of the name, filling a box (parts of the picture: left, top, right, bottom).
    arch: how much taller the letters at the ends are than those in the middle."""
    x0, y0, x1, y1 = box[0] * W, box[1] * H, box[2] * W, box[3] * H
    size = 400
    font = ImageFont.truetype(TITLE_FONT, size)
    adv, xs = 0.0, []
    for i, ch in enumerate(text):
        xs.append(adv)
        k = font.getlength(text[i:i + 2]) - font.getlength(text[i + 1:i + 2]) if i + 1 < len(text) else font.getlength(ch)
        adv += k + track * size + (0.10 * size if ch == " " else 0.0)
    m = Image.new("L", (int(adv) + 120, size * 2), 0)
    pen = ImageDraw.Draw(m)
    for ch, x in zip(text, xs):
        pen.text((60 + x, size * 1.4), ch, font=font, fill=255, anchor="ls", stroke_width=int(bold * size))
    tw, th = round(x1 - x0), round(y1 - y0)
    m = np.asarray(m.crop(m.getbbox()).resize((tw, th), Image.LANCZOS), np.float32) / 255.0
    out = np.zeros((H, W), np.float32)
    big = int(th * (1 + arch)) + 2
    tall = th * (1 + arch * np.abs((np.arange(tw) + 0.5) / tw * 2 - 1) ** 1.7)
    yy = (np.arange(big)[:, None] + 0.5) / tall[None] * th - 0.5
    i0 = np.clip(np.floor(yy).astype(int), 0, th - 1)
    i1 = np.clip(i0 + 1, 0, th - 1)
    k = np.clip(yy - i0, 0, 1)
    drawn = np.where(yy > th - 0.5, 0, np.take_along_axis(m, i0, 0) * (1 - k) + np.take_along_axis(m, i1, 0) * k)
    left, top = round(x0), round(y0)
    n = min(big, H - top)
    out[top:top + n, left:left + tw] = drawn[:n]
    return out


def name(img):
    """Cream to gold, worn as a printed bill wears, standing on a red side with a dark edge
    round the lot; and the tips of its arms in front of the letters."""
    letters = np.maximum(line_mask("SEA THEY ARE", (0.215, 0.030, 0.785, 0.143), 0.031, 0.03),
        line_mask("ANGRY", (0.085, 0.170, 0.915, 0.365), 0.028, 0.01, arch=0.17))
    block = letters.copy()
    for k in range(1, round(W * 0.0095) + 1):
        block = np.maximum(block, np.vstack([np.zeros((k, W), np.float32), letters[:-k]]))
    edge = grow(block, W * 0.0062)
    yy = np.linspace(0, 1, H)[:, None]
    down = np.where(yy < 0.155, np.clip((yy - 0.05) / 0.10, 0, 1), np.clip((yy - 0.19) / 0.20, 0, 1))
    top, low = rgb(1.0, 0.985, 0.90), rgb(1.0, 0.86, 0.42)
    fill = np.broadcast_to(top + (low - top) * (down[..., None] ** 1.3), (H, W, 3)).copy()
    gx, gy = np.meshgrid(np.arange(W) / W * 90, np.arange(H) / W * 90)
    fill *= (1 - 0.10 * st(0.52, 0.75, fbm(gx, gy, 21, 4)))[..., None]
    before = fr[..., 3]
    img = lay_on(img, (0.10, 0.01, 0.03), blur(edge, W * 0.012) * 0.55 * (1 - before))
    out = lay_on(lay_on(lay_on(img, (0.075, 0.02, 0.045), edge), (0.62, 0.06, 0.03), block), fill, letters)
    return img * before[..., None] + out * (1 - before[..., None])


img = picture()
if not PLAIN:
    img = name(shot(img))
# The corners drawn in a little, a touch more colour, and a breath of grain.
rr = np.hypot((np.arange(W) + 0.5) / W * 2 - 1, ((np.arange(H) + 0.5) / H * 2 - 1)[:, None])
img = img * (1 - 0.16 * st(0.85, 1.45, rr))[..., None]
grey = (img * rgb(0.30, 0.59, 0.11)).sum(-1, keepdims=True)
img = grey + (img - grey) * 1.06
im = Image.fromarray((np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8))
if SIZE:
    im = im.resize(SIZE, Image.LANCZOS)
g = np.random.RandomState(1).normal(0, 2.2, (im.height, im.width, 1))
im = Image.fromarray(np.clip(np.asarray(im, np.float32) + g + 0.5, 0, 255).astype(np.uint8))
im.save(OUT, optimize=True) if OUT.suffix == ".png" else im.save(OUT, quality=93, subsampling=0, optimize=True)
print(f"{OUT}: {im.width}x{im.height}, {OUT.stat().st_size / 1e3:.0f} KB")
