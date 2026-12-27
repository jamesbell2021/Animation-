#!/usr/bin/env python3
"""fonts/SeaMarks.ttf: the few signs the game's typefaces haven't got (arrows, stars, a tick,
dots, a flare's star, the endless sign), drawn here to sit with the old lettering.

    python3 tools/make_marks_font.py            (needs: pip install fonttools shapely)

Without it the game would borrow them from whatever the computer has: another shape on every
machine, blue emoji on some, and empty boxes where there's nothing to borrow. Fonts.gd puts it
behind each typeface. Measures are in ems; the lettering's capitals are 0.68 high, its small
letters 0.45, so everything is hung about MID.
"""
import math
import os

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen
from shapely.affinity import scale, translate
from shapely.geometry import Point, Polygon
from shapely.geometry.polygon import orient
from shapely.ops import unary_union

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "fonts", "SeaMarks.ttf")
EM = 2048
MID = 0.25


def worn(shape, r=0.022):
    """Corners taken off, inside and out, as type wears and ink spreads."""
    return shape.buffer(-r, 24).buffer(2 * r, 24).buffer(-r, 24)


def arrow(wide, high):
    """Pointing right, its back very slightly hollow."""
    return worn(Polygon([(0, high / 2), (wide, 0), (0, -high / 2), (wide * 0.07, 0)]))


def star(points, far, near, turn=90.0):
    return Polygon([((far if i % 2 == 0 else near) * math.cos(math.radians(turn + i * 180.0 / points)),
                     (far if i % 2 == 0 else near) * math.sin(math.radians(turn + i * 180.0 / points)))
                    for i in range(points * 2)])


def pen(path, width):
    """What a pen leaves along path(0..1) when it's width(0..1) wide."""
    n = 220
    dots = [Point(*path(i / n)).buffer(width(i / n) / 2, 12) for i in range(n + 1)]
    return unary_union([a.union(b).convex_hull for a, b in zip(dots, dots[1:])])


def endless(t):
    a = t * math.tau
    d = 1.0 + math.sin(a) ** 2
    return 0.31 * math.cos(a) / d, 0.40 * math.sin(a) * math.cos(a) / d


def tick(t):
    if t < 0.3:
        k = t / 0.3
        return -0.20 + 0.13 * k, 0.06 - 0.27 * k ** 1.25
    k = (t - 0.3) / 0.7
    return -0.07 + 0.34 * k ** 0.9, -0.21 + 0.58 * k ** 1.12


def sparkle(high, wide):
    """Four points with the sides drawn in to the middle."""
    out = []
    tips = [(0, high), (wide, 0), (0, -high), (-wide, 0)]
    for (ax, ay), (bx, by) in zip(tips, tips[1:] + tips[:1]):
        cx, cy = (ax + bx) * 0.10, (ay + by) * 0.10
        for i in range(24):
            k = i / 24
            out.append(((1 - k) ** 2 * ax + 2 * k * (1 - k) * cx + k * k * bx,
                        (1 - k) ** 2 * ay + 2 * k * (1 - k) * cy + k * k * by))
    return worn(Polygon(out), 0.006)


RIGHT, SMALL = arrow(0.36, 0.44), arrow(0.27, 0.34)
DOT, STAR = Point(0, 0).buffer(0.185, 40), worn(star(5, 0.33, 0.145), 0.010)
SHAPES = {  # sign: (name, shape about its own middle, room either side)
    "◀": ("left", scale(RIGHT, -1, 1), 0.05),
    "▶": ("right", RIGHT, 0.05),
    "▸": ("smallright", SMALL, 0.05),
    "▾": ("smalldown", Polygon([(y, -x) for x, y in SMALL.exterior.coords]), 0.05),
    "●": ("dot", scale(DOT, 0.95, 0.95), 0.06),
    "○": ("ring", DOT.difference(Point(0, 0).buffer(0.130, 40)), 0.05),
    "★": ("star", STAR, 0.03),
    "☆": ("openstar", STAR.difference(STAR.buffer(-0.042, 12)), 0.03),
    "✓": ("tick", pen(tick, lambda t: 0.035 + 0.065 * math.exp(-((t - 0.34) / 0.2) ** 2)), 0.04),
    "✦": ("flare", sparkle(0.33, 0.25), 0.04),
    "∞": ("endless", pen(endless, lambda t: 0.052 + 0.030 * abs(math.cos(t * math.tau)) ** 3), 0.05),
}


def main():
    order, cmap, glyphs, widths = [".notdef", "space"], {32: "space"}, {}, {".notdef": (EM // 2, 0), "space": (EM // 4, 0)}
    glyphs[".notdef"] = glyphs["space"] = TTGlyphPen(None).glyph()
    for sign, (name, shape, room) in SHAPES.items():
        x0, y0, x1, y1 = shape.bounds
        lift = MID if name != "tick" else 0.24
        shape = translate(shape, room - x0, lift - (0.0 if name in ("star", "openstar", "tick") else (y0 + y1) / 2)).simplify(0.0008)
        p = TTGlyphPen(None)
        for part in getattr(shape, "geoms", [shape]):
            part = orient(part, -1.0)  # the outside clockwise, the holes the other way
            for ring in [part.exterior, *part.interiors]:
                at = [(round(x * EM), round(y * EM)) for x, y in ring.coords[:-1]]
                p.moveTo(at[0])
                for q in at[1:]:
                    p.lineTo(q)
                p.closePath()
        order.append(name)
        cmap[ord(sign)] = name
        glyphs[name] = p.glyph()
        widths[name] = (round((x1 - x0 + 2 * room) * EM), round(room * EM))
    fb = FontBuilder(EM, isTTF=True)
    fb.setupGlyphOrder(order)
    fb.setupCharacterMap(cmap)
    fb.setupGlyf(glyphs)
    fb.setupHorizontalMetrics(widths)
    # no taller than either typeface, so that a line with an arrow in it is no taller than one without
    fb.setupHorizontalHeader(ascent=round(0.70 * EM), descent=-round(0.29 * EM))
    fb.setupNameTable({"familyName": "Sea Marks", "styleName": "Regular"})
    fb.setupOS2(sTypoAscender=round(0.70 * EM), sTypoDescender=-round(0.29 * EM), usWinAscent=round(0.70 * EM), usWinDescent=round(0.29 * EM))
    fb.setupPost()
    fb.font["head"].created = fb.font["head"].modified = 0  # the same file every time it's made
    fb.font.recalcTimestamp = False
    fb.save(OUT)
    print("wrote", OUT, os.path.getsize(OUT), "bytes,", len(SHAPES), "signs")


if __name__ == "__main__":
    main()
