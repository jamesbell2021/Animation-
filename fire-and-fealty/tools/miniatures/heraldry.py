"""Coats of arms: sixteen charges, white for the metal and black for the field. The shader puts in the side's colours.

    python tools/miniatures/heraldry.py
"""
import math
import os
from PIL import Image, ImageDraw

N = 1024        # drawn large and shrunk, for smooth edges
OUT = 128
U = N / 32.0


def lion(d):
    """Rampant, looking left as a lion should."""
    g = lambda *p: [(x * U, y * U) for x, y in p]
    f = lambda *p, w=2.0: d.line(g(*p), fill=255, width=int(w * U), joint="curve")
    dot = lambda x, y, r, c=255: d.ellipse(((x - r) * U, (y - r) * U, (x + r) * U, (y + r) * U), fill=c)
    d.polygon(g((13, 9), (18, 8.5), (21, 13), (21, 18), (23, 21), (21.5, 25), (17, 24), (15.5, 19), (12.5, 15)), fill=255)     # body
    for x, y, r in ((14.5, 7.5, 3.3), (16.8, 9.5, 3.0), (16.5, 6.2, 2.4), (17.8, 12, 2.4)):       # mane
        dot(x, y, r)
    d.polygon(g((13.5, 5), (9.3, 6.6), (9.0, 7.8), (11, 8.2), (9.4, 9.2), (10.2, 10.4), (14, 10.4)), fill=255)                  # open jaws
    f((13.5, 12.5), (9, 13), (6.5, 10.5), w=2.3); f((14.5, 16), (9.5, 17.5), (6.2, 16), w=2.3)                                  # fore paws
    f((18, 23), (13.5, 24), (12.5, 28), (9, 28.5), w=2.8); f((21, 23), (22.5, 27), (20.5, 29.5), (17, 29.5), w=2.8)             # hind legs
    f((22, 23), (26.5, 22), (26, 16), (23.5, 12.5), (26, 9), (25, 6), w=1.5)                                                    # tail
    dot(25, 5.4, 1.7); dot(27, 7.2, 1.2)
    for x, y in ((6, 9.6), (5.7, 15.4), (8.4, 28.2), (16.4, 29.3)):
        for a in (-0.7, 0.0, 0.7):
            f((x, y), (x - 1.7 * math.cos(a), y - 1.7 * math.sin(a)), w=0.8)
    dot(12.6, 6.8, 0.55, 0)


def lily(d):
    g = lambda *p: [(x * U, y * U) for x, y in p]
    d.polygon(g((16, 2.5), (18.6, 7), (19.4, 11.5), (17.6, 18), (14.4, 18), (12.6, 11.5), (13.4, 7)), fill=255)
    for s in (-1, 1):
        pts = [(16 + s * x, y) for x, y in ((2, 18), (4.2, 11.5), (7.5, 8.6), (11, 9.4), (12.6, 12.8), (11.2, 16.4), (8.6, 16.6), (9.8, 14), (8.8, 12), (6.8, 13), (5.4, 18))]
        d.polygon(g(*pts), fill=255)
        d.polygon(g(*[(16 + s * x, y) for x, y in ((1.2, 20.5), (4.6, 20.5), (7, 25), (4, 26.6), (1.4, 24.6))]), fill=255)
    d.rectangle((9.5 * U, 18.2 * U, 22.5 * U, 20.6 * U), fill=255)
    d.polygon(g((14.6, 20.5), (17.4, 20.5), (16.9, 27), (16, 29.5), (15.1, 27)), fill=255)


def draw(kind):
    im = Image.new("L", (N, N), 0)
    d = ImageDraw.Draw(im)
    box = lambda x0, y0, x1, y1, c=255: d.rectangle((x0 * U, y0 * U, x1 * U, y1 * U), fill=c)
    poly = lambda *p, c=255: d.polygon([(x * U, y * U) for x, y in p], fill=c)
    dot = lambda x, y, r, c=255: d.ellipse(((x - r) * U, (y - r) * U, (x + r) * U, (y + r) * U), fill=c)
    if kind == 0: box(12.8, 0, 19.2, 32); box(0, 10, 32, 16.4)                                  # cross
    elif kind == 1: poly((-1, 25.5), (16, 8), (33, 25.5), (33, 33.5), (16, 16.2), (-1, 33.5))   # chevron
    elif kind == 2: poly((-1, -1), (8, -1), (33, 23), (33, 33), (24, 33), (-1, 9))              # bend
    elif kind == 3: box(0, 10.5, 32, 20.5)                                                      # fess
    elif kind == 4: box(0, 0, 16, 15); box(16, 15, 32, 32)                                      # quarterly
    elif kind == 5: poly((-1, -1), (5, -1), (33, 27), (33, 33), (27, 33), (-1, 5)); poly((33, -1), (27, -1), (-1, 27), (-1, 33), (5, 33), (33, 5))   # saltire
    elif kind == 6:                                                                             # pales
        for x in (3.5, 13.5, 23.5): box(x, 0, x + 5, 32)
    elif kind == 7: lion(d)
    elif kind == 8:                                                                             # three roundels
        for x, y in ((9, 9.5), (23, 9.5), (16, 21)): dot(x, y, 4.6)
    elif kind == 9: lily(d)
    elif kind == 10:                                                                            # chief with three annulets
        box(0, 0, 32, 11.5)
        for x in (8, 16, 24): dot(x, 6, 2.6, 0); dot(x, 6, 1.2)
    elif kind == 11: poly((16, 1.5), (28, 15.5), (16, 29.5), (4, 15.5)); poly((16, 8.5), (22, 15.5), (16, 22.5), (10, 15.5), c=0)     # mascle
    elif kind == 12:                                                                            # chequy
        for y in range(6):
            for x in range(6):
                if (x + y) % 2: box(x * 5.334, y * 5.334, (x + 1) * 5.334, (y + 1) * 5.334)
    elif kind == 13:                                                                            # tower
        box(10, 12, 22, 26.5); box(8.5, 9.5, 23.5, 12.5); box(8, 25, 24, 28)
        for x in (8.5, 14.2, 19.9): box(x, 5.5, x + 3.6, 10)
        box(14, 19.5, 18, 28, 0); dot(16, 19.5, 2, 0); box(11.8, 14.6, 13, 18, 0); box(19, 14.6, 20.2, 18, 0)
    elif kind == 14: box(0, 0, 16, 32)                                                          # per pale
    else: dot(16, 16, 11); dot(16, 10.5, 9.2, 0)                                                # crescent
    return im.resize((OUT, OUT), Image.LANCZOS)


if __name__ == "__main__":
    sheet = Image.new("L", (OUT * 4, OUT * 4))
    for i in range(16):
        sheet.paste(draw(i), (i % 4 * OUT, i // 4 * OUT))
    sheet.save(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "figures", "charges.png"), optimize=True)
