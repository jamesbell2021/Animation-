"""Weapons, shields and the ground they stand on."""
import math
import numpy as np
from kit import vec, unit, frame, turn
from body import UP, R, L, RINGS, STRANDS, WOOL, PLANK, BEATEN, WORN
from solid import ADD, CUT, KEEP, TINT, HAIR, GRAIN, SAND, DENT, WEAVE, CLOTH

LIFT = 0.12     # how high the top of a base is


def base(k, r, seed=1, rocks=2, tufts=3, flat=1.0):
    """The rim is in the side's colour, and the ground is sand, drybrushed."""
    import random
    rng = random.Random(seed * 77 + 5)
    p = k.part("enamel", "rim", fine=0.0125, weight=0.6, slack=0.0014)
    p.drum((0, -0.04, 0), (0, LIFT - 0.012, 0), r * 1.1, r * 1.0, r=0.018)
    g = k.part("earth", "earth", "grass", fine=0.013, weight=0.72, slack=0.0036)
    g.tex = (SAND, 0.0085, 0.034)
    g.drum((0, LIFT - 0.04, 0), (0, LIFT + 0.003, 0), r * 0.965, r * 0.945, r=0.012)
    spots = []
    for i in range(rocks):
        a, d = rng.uniform(0, 6.28), rng.uniform(0.62, 0.8) * r
        spots.append((a, d))
        q = k.part("earth", "stone", fine=0.013, weight=0.8)
        q.tex = (DENT, 0.006, 0.03)
        c = vec(math.sin(a) * d, LIFT, math.cos(a) * d)
        s = rng.uniform(0.035, 0.06)
        q.box(c, (s * 1.7, s * 1.2, s * 1.4), r=s * 0.3, taper=(0.6, 0.7), up=(rng.uniform(-0.3, 0.3), 1, rng.uniform(-0.3, 0.3)), front=(rng.uniform(-1, 1), 0, 1))
        q.box(c + vec(s * 0.8, -s * 0.2, s * 0.5), (s, s, s), r=s * 0.25, up=(0.4, 1, 0.2), k=0.004)
    for i in range(tufts):
        for _ in range(20):
            a, d = rng.uniform(0, 6.28), rng.uniform(0.55, 0.82) * r
            if all(abs(math.remainder(a - b, 6.283)) > 0.55 for b, _ in spots):
                break
        spots.append((a, d))
        c = vec(math.sin(a) * d, LIFT, math.cos(a) * d)
        g.ball(c, (0.07, 0.012, 0.06), k=0.02, second=0.9)
        t = k.part("hair", "grass", fine=0.0095, weight=0.6, slack=0.0045)
        for j in range(8):
            b, o = rng.uniform(0, 6.28), rng.uniform(0.008, 0.034)
            q = c + vec(math.sin(b) * o, 0, math.cos(b) * o)
            h = rng.uniform(0.05, 0.095)
            t.bend(q, q + vec(math.sin(b) * 0.008, h * 0.7, math.cos(b) * 0.008), q + vec(math.sin(b) * h * 0.55, h, math.cos(b) * h * 0.55), 0.0105, 0.0025, k=0.003)
    return g


def pole(k, a, b, r=0.0185, pot="wood"):
    p = k.part("wood", pot, fine=0.0095)
    p.tex = PLANK
    p.rod(a, b, r, r * 0.92)
    return p


def sword(k, hand, way, front=(0, 0, 1), length=0.72, broad=0.036, guard="brass", grip="leather", curl=0.0):
    hand, way = np.asarray(hand, float), unit(way)
    f = frame(way, front)
    b = k.part("metal", "steel", fine=0.0085, slack=0.0014, weight=1.1)
    w = broad
    pts = [(-w, 0), (w, 0), (w * 0.86, length * 0.55), (w * 0.68, length * 0.86), (0, length), (-w * 0.68, length * 0.86), (-w * 0.86, length * 0.55)]
    b.plate(hand + way * 0.07, pts, 0.026, up=way, front=f[2], bevel=0.45, r=0.001)
    for s in (1, -1):
        b.rod(hand + way * 0.08 + f[2] * 0.0155 * s, hand + way * (0.07 + length * 0.62) + f[2] * 0.0145 * s, 0.0075, 0.005, op=CUT, k=0.004)
    m = k.part("metal", guard, fine=0.008)
    for s in (1, -1):
        m.bend(hand + way * 0.066, hand + way * 0.066 + f[0] * 0.07 * s, hand + way * (0.066 + 0.024 + curl) + f[0] * 0.118 * s, 0.0145, 0.0115, k=0.004)
        m.ball(hand + way * (0.09 + curl) + f[0] * 0.12 * s, 0.0165, k=0.004)
    m.ball(hand - way * 0.104, (0.031, 0.031, 0.019), up=way, front=f[2])
    m.ball(hand - way * 0.104, (0.013, 0.013, 0.026), up=way, front=f[2], k=0.003)
    g = k.part("leather", grip, fine=0.009)
    g.tex = (GRAIN, 0.004, 0.012)
    g.rod(hand - way * 0.08, hand + way * 0.06, 0.0165, 0.0175)


def falchion(k, hand, way, front=(0, 0, 1), length=0.5):
    hand, way = np.asarray(hand, float), unit(way)
    f = frame(way, front)
    b = k.part("metal", "steel", fine=0.0085, slack=0.0014)
    b.plate(hand + way * 0.055, [(-0.02, 0), (0.024, 0), (0.026, length * 0.4), (0.05, length * 0.75), (0.036, length * 0.92), (-0.012, length), (-0.022, length * 0.8)], 0.024, up=way, front=f[2], bevel=0.45, r=0.001)
    m = k.part("metal", "iron", fine=0.008)
    m.rod(hand + way * 0.055 - f[0] * 0.05, hand + way * 0.055 + f[0] * 0.05, 0.0125)
    m.ball(hand - way * 0.075, 0.021)
    g = k.part("leather", "boots", fine=0.009)
    g.rod(hand - way * 0.065, hand + way * 0.05, 0.016)


HEATER = [(-0.2, 0.225), (-0.1, 0.236), (0, 0.24), (0.1, 0.236), (0.2, 0.225), (0.205, 0.12), (0.196, 0.02), (0.168, -0.09), (0.122, -0.18), (0.062, -0.25), (0, -0.298),
          (-0.062, -0.25), (-0.122, -0.18), (-0.168, -0.09), (-0.196, 0.02), (-0.205, 0.12)]


def shield(k, at, front, up=(0, 1, 0), size=1.0, rim="steel", boss=False, pts=HEATER, bow=0.75):
    at = np.asarray(at, float)
    f = frame(up, front)
    pts = [(x * size, y * size) for x, y in pts]
    w = max(x for x, y in pts) * 2
    h = max(y for x, y in pts) - min(y for x, y in pts)
    mid = (max(y for x, y in pts) + min(y for x, y in pts)) / 2
    p = k.part("arms", "main", "wood", arms=(at + f[1] * mid, f[0], f[1], w * 1.06, h * 1.02 if h > w * 1.15 else w * 1.06), weight=1.25, fine=0.0095)
    p.tex = (DENT, 0.0012, 0.04)
    p.plate(at, pts, 0.03, up=f[1], front=f[2], bow=bow)
    p.plate(at - f[2] * 0.016, [(x * 0.99, y * 0.99) for x, y in pts], 0.012, up=f[1], front=f[2], bow=bow, op=TINT, second=1.0, k=0.002)
    r = k.part("metal" if rim in ("steel", "iron", "brass") else "leather", rim, fine=0.0095)
    out = lambda q: at + f[0] * q[0] + f[1] * q[1] + f[2] * (0.002 - bow * q[0] ** 2)
    for i in range(len(pts)):
        r.rod(out(pts[i]), out(pts[(i + 1) % len(pts)]), 0.0165, k=0.004)
    if boss:
        b = k.part("metal", "steel", "brass", fine=0.009)
        b.ball(at + f[2] * 0.012, (0.062 * size, 0.062 * size, 0.045), up=f[1], front=f[2])
        b.ring(at + f[2] * 0.016, 0.066 * size, 0.066 * size, 0.0085, up=f[2], front=f[1], k=0.004)
        for i in range(4):
            g = i * math.pi / 2 + 0.785
            b.ball(at + f[2] * 0.02 + (f[0] * math.sin(g) + f[1] * math.cos(g)) * 0.066 * size, 0.009, k=0.002, second=1.0)


def disc(r):
    return [(math.sin(i / 20 * 2 * math.pi) * r, math.cos(i / 20 * 2 * math.pi) * r) for i in range(20)]


def halberd(k, a, way, front, length=1.72):
    """a: the foot of the shaft."""
    a, way = np.asarray(a, float), unit(way)
    top = a + way * (length - 0.3)
    f = frame(way, front)
    pole(k, a, top + way * 0.02)
    m = k.part("metal", "steel", fine=0.0085, slack=0.0014, weight=1.1)
    m.plate(top, [(0.012, 0.03), (0.06, 0.05), (0.15, 0.1), (0.178, 0.02), (0.172, -0.075), (0.13, -0.165), (0.07, -0.1), (0.012, -0.07)], 0.028, up=way, front=f[2], bevel=0.35, r=0.001)
    m.plate(top, [(-0.012, 0.02), (-0.07, 0.03), (-0.155, -0.035), (-0.09, -0.02), (-0.06, -0.04), (-0.012, -0.05)], 0.028, up=way, front=f[2], bevel=0.45, r=0.001)
    m.plate(top, [(-0.021, 0.04), (0.021, 0.04), (0.017, 0.2), (0, 0.3), (-0.017, 0.2)], 0.03, up=way, front=f[2], bevel=0.7, r=0.001)
    i = k.part("metal", "iron", "steel", fine=0.0085)
    i.drum(top - way * 0.12, top + way * 0.055, 0.026, 0.024)
    i.box(top - way * 0.16, (0.02, 0.22, 0.05), up=way, front=f[2], r=0.004, k=0.004)
    for y in (-0.09, -0.16, -0.23):
        i.ball(top + way * y + f[2] * 0.026, 0.0068, k=0.002, second=1.0)
        i.ball(top + way * y - f[2] * 0.026, 0.0068, k=0.002, second=1.0)
    e = k.part("metal", "iron", fine=0.01)
    e.drum(a, a + way * 0.05, 0.022, 0.024)


def bill(k, a, way, front, length=1.6):
    a, way = np.asarray(a, float), unit(way)
    top = a + way * (length - 0.42)
    f = frame(way, front)
    pole(k, a, top + way * 0.02)
    m = k.part("metal", "steel", fine=0.0085, slack=0.0014, weight=1.1)
    m.plate(top, [(-0.02, 0), (0.024, 0), (0.05, 0.1), (0.06, 0.18), (0.11, 0.235), (0.165, 0.225), (0.15, 0.27), (0.105, 0.305), (0.05, 0.295), (0.028, 0.32), (0.018, 0.43), (0, 0.5), (-0.014, 0.4), (-0.026, 0.27), (-0.034, 0.215), (-0.1, 0.2), (-0.036, 0.165), (-0.03, 0.08)], 0.028, up=way, front=f[2], bevel=0.45, r=0.001)
    i = k.part("metal", "iron", fine=0.009)
    i.drum(top - way * 0.1, top + way * 0.02, 0.0245, 0.028)
    i.ring(top + way * 0.012, 0.027, 0.027, 0.007, up=way, k=0.003)
    i.ring(top - way * 0.09, 0.024, 0.024, 0.006, up=way, k=0.003)


def spear(k, a, way, front, length=1.75, pennon=False):
    a, way = np.asarray(a, float), unit(way)
    top = a + way * (length - 0.27)
    f = frame(way, front)
    pole(k, a, top + way * 0.02)
    m = k.part("metal", "steel", fine=0.0085, slack=0.0014, weight=1.1)
    m.plate(top, [(-0.018, 0.0), (0.018, 0.0), (0.028, 0.05), (0.05, 0.1), (0.044, 0.16), (0.02, 0.25), (0, 0.3), (-0.02, 0.25), (-0.044, 0.16), (-0.05, 0.1), (-0.028, 0.05)], 0.032, up=way, front=f[2], bevel=0.45, r=0.001)
    m.rod(top - way * 0.075, top + way * 0.1, 0.0265, 0.008, k=0.01)
    c = k.part("leather", "leather", fine=0.01)
    c.tex = (GRAIN, 0.004, 0.012)
    c.rod(top - way * 0.16, top - way * 0.085, 0.0245)


def cord(k, pts, r=0.0062, pot="linen"):
    p = k.part("cloth", pot, fine=0.0075, slack=0.0014)
    for a, b in zip(pts, pts[1:]):
        p.rod(a, b, r, k=0.002)
    return p


def crossbow(k, butt, way, up=(0, 1, 0), loaded=True):
    butt, way = np.asarray(butt, float), unit(way)
    f = frame(way, up)      # x across, z up
    f = np.array([-f[0], f[1], f[2]])
    s = k.part("wood", "wood", "brass", fine=0.0095)
    s.tex = PLANK
    s.box(butt + way * 0.3, (0.046, 0.6, 0.05), r=0.013, taper=(0.9, 0.85), up=way, front=f[2])
    s.box(butt + way * 0.05 - f[2] * 0.012, (0.05, 0.16, 0.072), r=0.016, up=way, front=f[2], k=0.02)
    m = k.part("metal", "steel", fine=0.0088)
    tip = butt + way * 0.56
    ends = []
    for q in (1, -1):
        e = tip + f[0] * 0.27 * q - way * 0.1
        m.bend(tip, tip + f[0] * 0.16 * q + way * 0.01, e, 0.0215, 0.0125, flat=1.0, k=0.004)
        ends.append(e)
    m.ring(tip + way * 0.066, 0.036, 0.048, 0.0085, up=f[2], front=way)
    b = k.part("leather", "leather", fine=0.0095)
    b.tex = (GRAIN, 0.004, 0.012)
    b.box(tip - way * 0.004, (0.062, 0.05, 0.064), r=0.012, up=way, front=f[2])
    nut = butt + way * (0.32 if loaded else 0.46) + f[2] * 0.03
    cord(k, [ends[0], nut, ends[1]], 0.0066)
    i = k.part("metal", "iron", fine=0.0085)
    i.ball(butt + way * 0.32 + f[2] * 0.022, (0.018, 0.018, 0.014), up=way, front=f[2])
    i.bend(butt + way * 0.3 - f[2] * 0.025, butt + way * 0.22 - f[2] * 0.085, butt + way * 0.1 - f[2] * 0.075, 0.0085, 0.007)
    if loaded:
        arrow(k, nut + f[2] * 0.004, way, 0.3, bolt=True)


def arrow(k, tail, way, length=0.6, bolt=False, pot="wood", head=True):
    tail, way = np.asarray(tail, float), unit(way)
    f = frame(way)
    s = k.part("wood", "straw", fine=0.008)
    s.rod(tail, tail + way * length, 0.0085)
    if head:
        m = k.part("metal", "steel", fine=0.0075)
        m.rod(tail + way * (length - 0.01), tail + way * (length + 0.055), 0.0155, 0.001)
    v = k.part("cloth", "linen", "main", fine=0.0078, slack=0.0014)
    n = 0.075 if bolt else 0.1
    for i in range(3):
        g = i * 2.094 + 0.5
        o = f[0] * math.sin(g) + f[2] * math.cos(g)
        v.plate(tail + way * 0.02, [(0, 0), (0.026, 0.0), (0.024, n * 0.7), (0, n)], 0.011, up=way, front=np.cross(o, way), k=0.001)


def bow(k, grip, up, back, draw=None, size=0.62):
    """back: from the archer to the bow. draw: where the string is held, if it is."""
    grip, up, back = np.asarray(grip, float), unit(up), unit(back)
    p = k.part("wood", "wood", "linen", fine=0.009)
    p.tex = PLANK
    ends = []
    pull = 0.23 if draw is not None else 0.13
    for s in (1, -1):
        e = grip + up * s * size - back * pull
        p.bend(grip, grip + up * s * size * 0.62 + back * 0.03, e, 0.0215, 0.0105, k=0.006)
        p.ball(e, (0.013, 0.02, 0.013), up=up, k=0.004, second=1.0)
        ends.append(e)
    w = k.part("leather", "leather", fine=0.009)
    w.tex = (GRAIN, 0.004, 0.012)
    w.rod(grip - up * 0.07, grip + up * 0.07, 0.0245)
    cord(k, [ends[0], draw, ends[1]] if draw is not None else ends, 0.0058)


def quiver(k, at, way, front, n=6, pot="leather"):
    """at: the mouth. way: towards the feathers."""
    at, way = np.asarray(at, float), unit(way)
    import random
    rng = random.Random(int(abs(at.sum()) * 1000))
    p = k.part("leather", pot, fine=0.0105)
    p.tex = WORN
    p.rod(at - way * 0.4, at, 0.043, 0.056, flat=0.8, front=front)
    p.rod(at - way * 0.02, at + way * 0.1, 0.048, op=CUT, k=0.004)
    b = k.part("leather", "boots")
    b.ring(at - way * 0.022, 0.056, 0.047, 0.009, 0.008, up=way, front=front)
    b.ring(at - way * 0.3, 0.05, 0.042, 0.008, 0.006, up=way, front=front)
    f = frame(way, front)
    for i in range(n):
        g = i / n * 6.28
        o = (f[0] * math.sin(g) + f[2] * math.cos(g)) * 0.027
        arrow(k, at + o + way * rng.uniform(0.07, 0.11), -way + o * 1.2, 0.16, head=False)


def handgonne(k, butt, way, front=(0, 1, 0)):
    butt, way = np.asarray(butt, float), unit(way)
    f = frame(way, front)
    pole(k, butt, butt + way * 0.72, 0.024)
    m = k.part("metal", "iron", "steel", fine=0.0098)
    m.tex = (DENT, 0.0022, 0.03)
    a = butt + way * 0.62
    m.drum(a, a + way * 0.44, 0.052, 0.058, r=0.01)
    for y, r in ((0.0, 0.061), (0.12, 0.062), (0.26, 0.064), (0.42, 0.072)):
        m.ring(a + way * y, r - 0.008, r - 0.008, 0.0125, 0.01, up=way, k=0.003, second=0.7)
    m.drum(a + way * 0.36, a + way * 0.5, 0.034, op=CUT, k=0.004)
    m.ball(a + way * 0.05 + f[2] * 0.058, (0.02, 0.02, 0.012), up=way, front=f[2], k=0.003)
    b = k.part("eye", "black")
    b.drum(a + way * 0.35, a + way * 0.372, 0.036)
    c = k.part("leather", "boots")
    c.ring(a - way * 0.03, 0.029, 0.029, 0.009, 0.014, up=way)


def axe(k, a, way, front, length=0.62, big=1.0):
    a, way = np.asarray(a, float), unit(way)
    f = frame(way, front)
    pole(k, a, a + way * length, 0.0185)
    m = k.part("metal", "steel", fine=0.0088)
    top = a + way * (length - 0.06)
    b = big
    m.plate(top, [(-0.035 * b, 0.028), (0.02, 0.03), (0.08 * b, 0.05 * b), (0.13 * b, 0.075 * b), (0.142 * b, 0), (0.12 * b, -0.085 * b), (0.075 * b, -0.04 * b), (0.02, -0.03), (-0.035 * b, -0.028)], 0.036, up=way, front=f[2], bevel=0.35, r=0.002)
