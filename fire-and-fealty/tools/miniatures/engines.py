"""The siege train, and the men who serve it."""
import math
import numpy as np
from kit import vec, unit, frame, turn
from body import Man, UP, R, L, RINGS, WOOL, PADDED, PLANK, BEATEN, WORN
from solid import ADD, CUT, KEEP, TINT, HAIR, GRAIN, DENT, CLOTH, HIDE
from figures import figure
import arms as w

TIMBER = (GRAIN, 0.0032, 0.022)


def beam(k, a, b, wide, tall=None, pot="wood", front=(0, 1, 0), part=None):
    a, b = np.asarray(a, float), np.asarray(b, float)
    p = part or k.part("wood", pot, fine=0.0135, slack=0.0036)
    p.tex = TIMBER
    p.box((a + b) / 2, (wide, np.linalg.norm(b - a), tall or wide), r=0.009, up=b - a, front=front, k=0.0)
    return p


def wheel(k, at, r, spokes=0):
    side = np.sign(at[0])
    ax = vec(side, 0, 0)
    p = k.part("wood", "wood", fine=0.013, slack=0.0036)
    p.tex = TIMBER
    at = np.asarray(at, float)
    if spokes:
        p.ring(at, r * 0.86, r * 0.86, 0.026, 0.02, up=ax)
        for i in range(spokes):
            g = i / spokes * 6.283
            p.rod(at, at + vec(0, math.cos(g), math.sin(g)) * r * 0.86, 0.02, k=0.006)
        p.drum(at - ax * 0.05, at + ax * 0.06, 0.055, 0.045, k=0.01)
    else:
        p.drum(at - ax * 0.035, at + ax * 0.035, r * 0.96, r=0.01)
        p.box(at + ax * 0.04, (0.07, r * 1.7, 0.02), r=0.006, front=ax, k=0.0)
    m = k.part("metal", "iron", "steel", fine=0.0125)
    m.ring(at, r, r, 0.013, 0.026, up=ax)
    m.drum(at + ax * 0.04, at + ax * 0.075, 0.04, 0.032, r=0.006)
    for i in range(6):
        g = i / 6 * 6.283
        m.ball(at + vec(side * 0.0, math.cos(g), math.sin(g)) * (r + 0.012), 0.012, k=0.004, second=0.8)


@figure("ram_1", 768, 0.92, rocks=3, tufts=5)
def _(k):
    beams = k.part("wood", "wood", fine=0.0135, slack=0.0036)
    for s in (-1, 1):
        for z in (-0.42, 0.42):
            wheel(k, (s * 0.45, 0.17, z), 0.18)
            beam(k, (s * 0.36, 0.2, z), (s * 0.3, 0.9, z), 0.075, part=beams)
            beam(k, (s * 0.355, 0.3, z), (s * 0.31, 0.62, z * 0.45), 0.05, part=beams)
        beam(k, (s * 0.36, 0.24, -0.6), (s * 0.36, 0.24, 0.6), 0.085, 0.095, front=UP, part=beams)
        beam(k, (s * 0.31, 0.88, -0.62), (s * 0.31, 0.88, 0.62), 0.07, front=UP, part=beams)
        # planks under wet hides
        n = unit(vec(s * 0.45, 0.5, 0))
        for i in range(4):
            t = (i + 0.5) / 4
            c = vec(s * 0.54, 0.74, 0) * (1 - t) + vec(s * 0.03, 1.2, 0) * t
            q = k.part("wood", "wood", fine=0.0135, slack=0.004)
            q.tex = TIMBER
            q.box(c, (0.158, 1.28 + 0.03 * (i % 2), 0.03), r=0.007, up=(0, 0, 1), front=n)
        h = k.part("hide", "hide", "leather", fine=0.0135, slack=0.004)
        h.tex = (CLOTH, 0.009, 1.6)
        for z, w1, low in ((-0.33, 0.42, 0.02), (0.3, 0.5, 0.07)):
            c = vec(s * (0.54 - low), 0.74 + low, z) * 0.46 + vec(s * 0.03, 1.2, z) * 0.54
            h.box(c + n * 0.024, (0.46, w1, 0.022), r=0.01, up=(0, 0, 1), front=n)
            for j in range(4):      # it sags between the pegs, and hangs over the eaves
                e = c - unit(vec(-s * 0.45, 0.45, 0)) * 0.235 + vec(0, 0, (j - 1.5) * w1 * 0.27)
                h.ball(e + n * 0.012 - vec(0, 0.02 + 0.015 * (j % 2), 0), (0.03, 0.055, w1 * 0.17), up=vec(-s * 0.3, 1, 0), k=0.03)
        m = k.part("metal", "iron", "steel", fine=0.0125)
        for z in (-0.55, 0.0, 0.55):
            for i in range(4):
                t = (i + 0.5) / 4
                m.ball(vec(s * 0.54, 0.74, z) * (1 - t) + vec(s * 0.03, 1.2, z) * t + n * 0.018, 0.015, k=0.0)
    r = k.part("cloth", "main", "trim", fine=0.0125)
    r.tex = WOOL
    r.rod((0, 1.225, -0.66), (0, 1.225, 0.66), 0.045)
    for z in (-0.6, -0.3, 0.0, 0.3, 0.6):
        r.ball((0, 1.225, z), (0.053, 0.053, 0.03), k=0.004, second=1.0)
    ropes = [((s * 0.03, 1.16, z), (s * 0.1, 0.66, z)) for z in (0.38, -0.38) for s in (-1, 1)]
    c = k.part("cloth", "smock", fine=0.0105)
    c.tex = (HAIR, 0.004, 0.012)
    for a, b in ropes:
        c.rod(a, b, 0.0125)
    t = k.part("wood", "wood", fine=0.0135)
    t.tex = (GRAIN, 0.006, 0.03)
    t.rod((0, 0.6, -0.76), (0, 0.6, 0.62), 0.098, 0.108)
    for z in (0.38, -0.38):
        c.ring((0, 0.6, z), 0.107, 0.107, 0.013, 0.018, up=(0, 0, 1))
    # an iron ram's head: the joke never gets old
    m = k.part("metal", "iron", "steel", fine=0.0115, weight=1.2)
    m.tex = (DENT, 0.002, 0.03)
    m.drum((0, 0.6, 0.52), (0, 0.6, 0.68), 0.118, 0.115, r=0.01)
    m.rod((0, 0.61, 0.66), (0, 0.565, 0.88), 0.105, 0.062, k=0.03)
    m.box((0, 0.535, 0.93), (0.1, 0.075, 0.07), r=0.025, k=0.03)
    for s in (-1, 1):
        m.bend((s * 0.06, 0.685, 0.72), (s * 0.23, 0.76, 0.66), (s * 0.19, 0.57, 0.62), 0.05, 0.032, k=0.01)
        m.bend((s * 0.19, 0.57, 0.62), (s * 0.165, 0.48, 0.68), (s * 0.155, 0.52, 0.79), 0.032, 0.01, k=0.01)
        m.ball((s * 0.075, 0.632, 0.79), 0.018, k=0.004, second=1.0)
    with k.at((-0.67, 0, -0.17), turn(UP, 0.12), 0.8):
        m = Man(k, 201, look=0.5, lean=0.28, hips=(0, 0.64, 0.02))
        m.legs({R: (-0.13, -0.25, -0.2), L: (0.1, 0.2, 0.1)}).boots(tall=0.14)
        m.coat(hem=0.4, folds=9, deep=0.028)
        m.belt()
        m.mantle("dark", hem=0.03)
        m.arm(R, (-0.12, 1.02, 0.44), along=(0.8, 0.4, 0), pole=(-1, -0.6, 0))
        m.arm(L, (0.17, 1.02, 0.46), along=(-0.8, 0.4, 0), pole=(1, -0.6, 0))
        m.face("stubble", brow=1.0, shout=1.0).hat("kettle")


@figure("bombard_1", 768, 0.88, rocks=2, tufts=4)
def _(k):
    bed = k.part("wood", "wood", fine=0.0145, slack=0.004)
    for s in (-1, 1):
        beam(k, (s * 0.17, 0.09, -0.72), (s * 0.17, 0.09, 0.62), 0.13, 0.17, front=UP, part=bed)
    for z in (-0.6, -0.15, 0.36):
        beam(k, (-0.33, 0.055, z), (0.33, 0.055, z), 0.11, 0.1, front=UP, part=bed)
    beam(k, (-0.25, 0.26, 0.34), (0.25, 0.26, 0.34), 0.14, 0.16, front=UP, part=bed)
    beam(k, (-0.22, 0.2, -0.72), (0.22, 0.2, -0.72), 0.12, 0.26, front=UP, part=bed)
    i = k.part("metal", "iron", "steel", fine=0.0125)
    for s in (-1, 1):
        for z in (-0.66, -0.2, 0.3, 0.56):
            i.box((s * 0.17, 0.1, z), (0.145, 0.185, 0.04), r=0.006, k=0.0)
            i.ball((s * 0.245, 0.12, z), 0.014, k=0.0, second=1.0)
    way = unit(vec(0, 0.17, 1))
    breech = vec(0, 0.285, -0.62)
    m = k.part("metal", "iron", "steel", fine=0.0125, weight=1.2, slack=0.0032)
    m.tex = (DENT, 0.0025, 0.04)
    m.drum(breech, breech + way * 0.45, 0.125, 0.13, r=0.02)
    m.drum(breech + way * 0.42, breech + way * 1.34, 0.195, 0.182, r=0.016, k=0.01)
    for j in range(9):      # staves, held by hoops, like the barrel it is named after
        y = 0.45 + j * 0.105
        m.ring(breech + way * y, 0.193 - j * 0.001, 0.193 - j * 0.001, 0.0165, 0.013, up=way, front=UP, k=0.004, second=0.25)
    m.ring(breech + way * 1.32, 0.187, 0.187, 0.032, 0.012, up=way, front=UP, k=0.006, second=0.4)
    for y in (0.03, 0.18, 0.33):
        m.ring(breech + way * y, 0.128, 0.128, 0.0165, 0.01, up=way, front=UP, k=0.004, second=0.25)
    m.drum(breech + way * 1.2, breech + way * 1.5, 0.132, op=CUT, k=0.006)
    for y in (0.62, 1.04):      # lifting rings
        c = breech + way * y + vec(0, 0.215, 0)
        m.ring(c + vec(0, 0.02, 0), 0.034, 0.034, 0.0105, up=(0.3, 0, 1), front=UP, k=0.004)
    b = k.part("eye", "black", fine=0.014)
    b.drum(breech + way * 1.17, breech + way * 1.215, 0.134)
    q = k.part("metal", "brass", "trim", fine=0.0105, weight=1.2)      # her badge, on the chase
    q.ball(breech + way * 0.86 + vec(0, 0.2, 0), (0.055, 0.075, 0.014), up=way, front=UP)
    r = k.part("cloth", "smock", fine=0.0105)
    r.tex = (HAIR, 0.004, 0.012)
    for y in (0.5, 0.86, 1.16):
        r.ring(breech + way * y - vec(0, 0.03, 0), 0.215, 0.235, 0.014, 0.008, up=way, front=UP)
    st = k.part("earth", "stone", fine=0.0125, slack=0.0036)
    st.tex = (DENT, 0.005, 0.03)
    for p in ((0.44, 0.08, 0.46), (0.6, 0.08, 0.36), (0.455, 0.08, 0.28), (0.5, 0.2, 0.37)):
        st.ball(p, 0.088, k=0.0)
    kg = k.part("wood", "wood", "leather", fine=0.0115)
    kg.tex = TIMBER
    kg.loft([(0.0, 0.1, 0.1), (0.12, 0.122, 0.122), (0.24, 0.1, 0.1)], at=(0.52, 0.0, -0.28), r=0.008)
    kg.drum((0.52, 0.225, -0.28), (0.52, 0.27, -0.28), 0.088, op=CUT, k=0.003)
    hp = k.part("metal", "iron", fine=0.0115)
    for y, a in ((0.045, 0.111), (0.195, 0.111)):
        hp.ring((0.52, y, -0.28), a, a, 0.0085, 0.012)
    pw = k.part("earth", "black", fine=0.012)
    pw.tex = (HIDE, 0.006, 0.02)
    pw.ball((0.52, 0.2, -0.28), (0.09, 0.045, 0.09))
    with k.at((-0.5, 0, -0.3), turn(UP, 0.6), 0.8):
        m = Man(k, 211, look=0.15, lean=0.15, hips=(0, 0.665, 0))
        m.legs({R: (-0.15, -0.12, -0.5), L: (0.14, 0.13, 0.2)}).boots(tall=0.17)
        m.coat(hem=0.4, tex=PADDED, folds=0, deep=0, crease=0.5, flare=(0.23, 0.2))
        m.belt().pouch(L)
        m.apron("leather", low=0.36, style="leather", bib=False)
        hand = vec(-0.05, 0.92, 0.47)
        a = unit(vec(0.35, -0.35, 1))
        m.arm(R, hand, along=a, pole=(-1, -0.6, 0), glove="leather", tex=PADDED, crease=0.3)
        m.arm(L, (0.27, 1.23, 0.24), along=(0, 1, 0), pole=(1, -0.2, 0.3), glove="leather", tex=PADDED, crease=0.3)
        m.face("full", brow=0.6, old=1, nose=1.2).hat("kettle")
        m.mantle("dark", hem=0.05)
        w.pole(k, hand - a * 0.2, hand + a * 0.42, 0.0145)
        w.cord(k, [hand + a * 0.36, hand + a * 0.42 + UP * 0.03, hand + a * 0.47], 0.013, "straw")


@figure("trebuchet_1", 768, 0.92, rocks=2, tufts=4)
def _(k):
    f = k.part("wood", "wood", fine=0.0145, slack=0.004)
    for s in (-1, 1):
        beam(k, (s * 0.31, 0.06, -0.72), (s * 0.31, 0.06, 0.72), 0.11, 0.115, front=UP, part=f)
        beam(k, (s * 0.31, 0.08, 0.6), (s * 0.2, 1.42, 0.02), 0.085, front=(1, 0, 0), part=f)
        beam(k, (s * 0.31, 0.08, -0.6), (s * 0.2, 1.42, -0.02), 0.085, front=(1, 0, 0), part=f)
        beam(k, (s * 0.31, 0.08, 0.0), (s * 0.205, 1.36, 0.0), 0.07, front=(1, 0, 0), part=f)
        beam(k, (s * 0.275, 0.55, 0.4), (s * 0.275, 0.55, -0.4), 0.06, front=(1, 0, 0), part=f)
        beam(k, (s * 0.245, 0.95, 0.225), (s * 0.245, 0.95, -0.225), 0.055, front=(1, 0, 0), part=f)
        beam(k, (s * 0.5, 0.05, 0.0), (s * 0.27, 0.78, 0.0), 0.055, front=(1, 0, 0), part=f)
    for z in (-0.62, 0.0, 0.62):
        beam(k, (-0.52 if z == 0 else -0.4, 0.045, z), (0.52 if z == 0 else 0.4, 0.045, z), 0.09, 0.09, front=UP, part=f)
    m = k.part("metal", "iron", "steel", fine=0.0125)
    m.rod((-0.3, 1.42, 0), (0.3, 1.42, 0), 0.032)
    for s in (-1, 1):
        m.box((s * 0.2, 1.42, 0), (0.1, 0.13, 0.16), r=0.012, k=0.0)
        for y, z in ((0.55, 0.39), (0.55, -0.39), (0.95, 0.215), (0.95, -0.215), (0.09, 0.6), (0.09, -0.6)):
            m.ball((s * (0.325 - y * 0.07), y, z), 0.018, k=0.0, second=1.0)
    way = unit(vec(0, 0.55, 0.62))
    piv = vec(0, 1.42, 0)
    a = k.part("wood", "wood", fine=0.0125, slack=0.0036)
    a.tex = TIMBER
    a.box(piv - way * 0.42, (0.1, 1.96, 0.1), r=0.012, taper=(1.35, 1.35), up=way, front=(1, 0, 0))
    r = k.part("cloth", "smock", fine=0.0105)
    r.tex = (HAIR, 0.004, 0.012)
    for y in (-1.25, -1.0, -0.75, -0.45, -0.2, 0.2, 0.33):
        z = 0.062 + 0.016 * (y + 1.4)
        r.ring(piv + way * y, z, z, 0.0125, 0.018, up=way, front=(1, 0, 0))
    # the box of stones, hung from the short arm
    c = piv + way * 0.5
    b = k.part("wood", "main", "wood", fine=0.0135, slack=0.004, weight=1.1, arms=(c + vec(0, -0.12, 0), (0, 0, 1), UP, 0.36, 0.36))
    b.tex = TIMBER
    b.box(c + vec(0, -0.12, 0.0), (0.33, 0.36, 0.34), r=0.012, taper=(1.12, 1.12))
    b.box(c + vec(0, 0.06, 0.0), (0.3, 0.12, 0.31), r=0.01, op=CUT, k=0.004, second=1.0)
    i = k.part("metal", "iron", "steel", fine=0.0125)
    for y in (-0.26, 0.02):
        g = 0.17 + (y + 0.3) * 0.055
        for s in (-1, 1):
            i.box(c + vec(s * g, y, 0), (0.016, 0.036, g * 2.1), r=0.004, k=0.0)
            i.box(c + vec(0, y, s * (g + 0.004)), (g * 2.1, 0.036, 0.016), r=0.004, k=0.0)
    for s in (-1, 1):
        i.rod(c + vec(s * 0.075, 0.04, 0), c + vec(s * 0.075, -0.02, 0), 0.02, k=0.0)
    st = k.part("earth", "stone", fine=0.0125, slack=0.004)
    st.tex = (DENT, 0.005, 0.03)
    import random
    rng = random.Random(4)
    for j in range(12):
        st.ball(c + vec(rng.uniform(-0.12, 0.12), 0.045 + rng.uniform(-0.01, 0.03), rng.uniform(-0.12, 0.12)), (rng.uniform(0.045, 0.065), rng.uniform(0.035, 0.05), rng.uniform(0.045, 0.065)), front=(rng.random(), 0, rng.random()), k=0.004)
    tip = piv - way * 1.38
    ball = vec(0, 0.17, -0.18)
    r.rod(tip, ball + vec(0.05, 0.02, 0), 0.0105)
    r.rod(tip, ball + vec(-0.05, 0.02, 0), 0.0105)
    sl = k.part("leather", "leather", fine=0.0115)
    sl.tex = WORN
    sl.ball(ball - vec(0, 0.055, 0), (0.1, 0.055, 0.125))
    st.ball(ball + vec(0, 0.02, 0), 0.09, k=0.0)
    wd = k.part("wood", "wood", fine=0.0125)       # the winch
    wd.tex = TIMBER
    wd.rod((-0.36, 0.3, -0.62), (0.36, 0.3, -0.62), 0.046)
    for s in (-1, 1):
        beam(k, (s * 0.31, 0.08, -0.62), (s * 0.31, 0.36, -0.62), 0.08, front=(1, 0, 0), part=f)
        for g in (0.3, 1.87):
            o = vec(0, math.cos(g), math.sin(g)) * 0.15
            wd.rod(vec(s * 0.38, 0.3, -0.62) - o, vec(s * 0.38, 0.3, -0.62) + o, 0.0165, k=0.0)
    r.ring((0, 0.3, -0.62), 0.055, 0.055, 0.0125, 0.08, up=(1, 0, 0))
    r.rod((0, 0.34, -0.63), tip + vec(0, -0.04, 0), 0.0105)
    with k.at((0.62, 0, -0.3), turn(UP, -0.75), 0.8):
        m = Man(k, 221, look=-0.2, lean=0.02, twist=0.15, hips=(0, 0.68, 0))
        m.legs({R: (-0.15, 0.08, -0.4), L: (0.15, -0.04, 0.5)}).boots(tall=0.15)
        m.coat(hem=0.4, folds=10, deep=0.03, second="trim", band=0.03)
        m.belt().pouch(L)
        m.arm(L, (0.3, 1.3, 0.2), along=(0, 1, 0), pole=(1, -0.3, 0.2))
        a = vec(-0.34, 0.95, 0.24)
        m.arm(R, a, along=(0, 1, 0.1), pole=(-1, -0.4, -0.3))
        m.mantle("dark", hem=0.02, dags=10)
        m.face("moustache", brow=0.4, shout=1.0).hat("hood", pot="dark", up=False)
        m.hat("cap")
        q = unit(vec(0, 1, 0.1))
        w.pole(k, a - q * 0.55, a + q * 0.24, 0.018)
        h = k.part("wood", "wood", fine=0.0115)
        h.tex = TIMBER
        h.rod(a + q * 0.24 - vec(0.1, 0, 0), a + q * 0.24 + vec(0.1, 0, 0), 0.062)


@figure("ladder_1", 192, 0)
def _(k):
    """Carried on the shoulder by whoever has it, so it has no base."""
    way = unit(vec(0.12, 0.35, -1))
    across = unit(vec(0, 1, 0.35)) * 0.13
    mid = vec(0.3, 1.12 - w.LIFT, -0.12)
    p = k.part("wood", "wood", fine=0.0115, slack=0.0036)
    p.tex = TIMBER
    for s in (-1, 1):
        p.rod(mid - way * 0.78 + across * s, mid + way * 0.78 + across * s, 0.0245)
    c = k.part("cloth", "straw", fine=0.0095)
    for i in range(6):
        q = mid + way * (i * 0.26 - 0.65)
        p.rod(q - across * 1.18, q + across * 1.18, 0.017, k=0.0)
        for s in (-1, 1):
            c.ring(q + across * s, 0.025, 0.025, 0.0078, 0.012, up=way + across * 2)
