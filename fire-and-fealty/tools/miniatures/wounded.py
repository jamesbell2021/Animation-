"""The same troops after a bad turn: down on a knee, helmet gone, head bandaged."""
import math
import numpy as np
from kit import vec, unit, frame, turn
from body import Man, UP, R, L, RINGS, WOOL, PADDED, PLANK, BEATEN, WORN
from solid import ADD, CUT, KEEP, TINT, HAIR, GRAIN, DENT, CLOTH, HIDE
from figures import figure, LIGHT, MAILED, SEAT
from beasts import Horse, dog
import arms as w

LINEN = (CLOTH, 0.004, 0.5)


def kneel(k, seed, up=L, **kw):
    """One knee on the ground, the other foot planted. up: which knee is raised."""
    kw = {"hips": (0, 0.40, -0.04), "lean": 0.2, "nod": 0.12, **kw}
    m = Man(k, seed, **kw)
    m.planted = up
    return m


def legs(m, pot="hose", style="cloth", tex=WOOL, boots="boots", tall=0.15, plate=False, crease=1.0):
    """The planted leg bends the usual way. The other shin lies along the ground behind."""
    k, rng, up = m.kit, m.rng, m.planted
    m.legs({up: (up * 0.14, 0.24, up * 0.25)}, pot, style, tex, crease=crease).boots(boots, tall=tall, cuff=not plate)
    if plate:
        m.poleyns()
    s = -up
    hip = m.hips + m.hip @ vec(s * 0.082, -0.02, 0)
    knee, foot = vec(s * 0.15, 0.065, 0.1), vec(s * 0.17, 0.06, -0.21)
    m.thigh[s], m.kneeling = (hip, 0.092, 0.07), knee
    p = k.part(style, pot)
    p.tex = tex
    p.rod(hip, knee, 0.09, 0.068, k=0.03)
    p.rod(knee, foot, 0.062, 0.045, k=0.03)
    from body import creases
    if crease:
        creases(p, hip, knee, 0.08, 0.066, 4, rng, crease)
    b = k.part("leather", boots)
    b.tex = WORN
    b.rod(knee * 0.3 + foot * 0.7, foot, 0.057, 0.05, k=0.03)
    b.rod(foot, foot + vec(0, -0.005, -0.05), 0.047, 0.045, k=0.03)
    b.rod(foot + vec(0, -0.01, -0.05), foot + vec(0, -0.045, -0.13), 0.042, 0.026, k=0.03)
    if plate:
        q = k.part("metal", "steel", "brass", fine=0.009)
        q.tex = BEATEN
        q.ball(knee + vec(0, 0.006, 0.016), (0.07, 0.066, 0.066), k=0.01)
        q.ring(knee + vec(0, 0.05, -0.012), 0.064, 0.064, 0.009, up=unit(hip - knee), k=0.004)
    return m


def bandage(m, eye=0, low=0.0):
    """Linen round the brow, slipping, with a stain coming through."""
    with m.kit.at(m.head.at, m.head.basis, m.head.size):
        p = m.kit.part("cloth", "linen", "flush", fine=0.0075, weight=1.7)
        p.tex = LINEN
        for i in range(3):
            tip = 0.16 * (i - 1) + (0.05 if i != 1 else -0.08)
            p.ring((0, 0.068 + low + (i - 1) * 0.019, -0.022), 0.107, 0.12, 0.0095, 0.0085, up=unit(vec(tip, 1, -0.12)), k=0.003)
        p.ball((0.108, 0.055, -0.055), (0.024, 0.024, 0.024), k=0.008)       # the knot, and its loose ends
        p.bend((0.112, 0.055, -0.06), (0.16, 0.03, -0.09), (0.145, -0.06, -0.09), 0.0145, 0.011, flat=0.55, front=(1, 0, 0), k=0.004)
        p.bend((0.11, 0.05, -0.065), (0.145, 0.0, -0.12), (0.115, -0.05, -0.125), 0.0145, 0.011, flat=0.55, front=(1, 0, 0), k=0.004)
        p.ball((-0.045, 0.078, 0.09), (0.036, 0.024, 0.045), op=TINT, second=1.0, k=0.016)
        p.ball((-0.058, 0.055, 0.085), (0.016, 0.03, 0.045), op=TINT, second=0.9, k=0.012)
    return m


def blood(p, spots):
    """Stains on something already made: (where, how big, how runny)."""
    for at, r, run in spots:
        p.ball(at, (r, r, r), op=TINT, second=1.0, k=r * 0.45)
        if run:
            p.rod(at, np.asarray(at) - vec(0, run, 0), r * 0.42, r * 0.25, op=TINT, second=1.0, k=r * 0.3)


def binding(m, a, b, r, n=4):
    """A bandage wound round a limb."""
    p = m.kit.part("cloth", "linen", "flush", fine=0.0085, weight=1.3)
    p.tex = LINEN
    a, b = np.asarray(a, float), np.asarray(b, float)
    way = unit(b - a)
    side = frame(way)[0]
    for i in range(n):
        p.ring(a + (b - a) * (i + 0.5) / n, r, r, 0.0085, np.linalg.norm(b - a) / n * 0.34, up=unit(way + side * 0.22 * (-1) ** i), k=0.003)
    c = (a + b) / 2 + vec(0, 0, r)
    blood(p, [(c, r * 0.62, 0.03)])


def lost(k, kind, at, yaw=0.6, **kw):
    """His helmet, on the ground where it rolled."""
    m = Man(k, 7)
    m.head.at, m.head.basis, m.head.size = np.asarray(at, float), turn(UP, yaw) @ turn((0, 0, 1), 1.15) @ turn((1, 0, 0), -0.35), 1.0
    m.hat(kind, **kw)


@figure("halberdier_w", tufts=2, rocks=1)
def _(k):
    """Hauling himself up his own halberd."""
    m = kneel(k, 311, look=0.15)
    legs(m)
    p = m.coat(hem=0.13, tex=PADDED, folds=0, deep=0.0, flare=(0.225, 0.2), crease=0.6)
    blood(p, [(m.chest((0.1, 0.2, 0.15)), 0.045, 0.07)])
    m.belt().pouch(L)
    foot = vec(-0.32, 0.0, 0.26)
    way = unit(vec(0.06, 1, -0.06))
    m.arm(R, foot + way * 0.96, along=way, pole=(-1, -0.3, 0.2), glove="leather", **LIGHT)
    m.arm(L, m.chest((0.09, 0.19, 0.2)), along=(-0.6, 0.6, 0.2), pole=(1, -0.2, -0.3), **LIGHT)
    m.mantle("dark", hem=0.03)
    m.face("moustache", hat=False, brow=-0.6, shout=0.6)
    bandage(m)
    w.halberd(k, foot, way, (-0.5, 0, 1), 1.5)
    lost(k, "sallet", (0.33, 0.095, 0.2), 2.2)


@figure("billman_w", tufts=2, rocks=1)
def _(k):
    m = kneel(k, 321, up=R, look=-0.1, sway=-0.06)
    legs(m, tall=0.13)
    m.coat(hem=0.13, folds=10, deep=0.028, crease=1.2)
    m.belt()
    m.mantle("dark", hem=0.02, folds=9)
    a = vec(0.27, 0.0, 0.3)
    way = unit(vec(0.02, 1, -0.05))
    m.arm(L, a + way * 0.86, along=way, pole=(1, -0.3, 0))
    m.arm(R, m.chest((-0.13, 0.22, 0.19)), along=(0.6, 0.6, 0.2), pole=(-1, -0.2, -0.3))
    s, e = m.shoulder[L], a + way * 0.86
    m.face("full", hat=False, brow=-0.5, shout=0.8)
    bandage(m)
    binding(m, m.feet[R][1] * 0.62 + m.hips * 0.38 + vec(-0.03, 0.0, 0), m.feet[R][1] * 0.86 + m.hips * 0.14, 0.083, 3)
    w.bill(k, a, way, (0.6, 0, 1), 1.45)
    lost(k, "cervelliere", (-0.36, 0.06, -0.06), 0.4)


@figure("spearman_w", tufts=2, rocks=1)
def _(k):
    m = kneel(k, 331, look=0.2)
    legs(m)
    p = m.coat(hem=0.13, folds=10, deep=0.028, second="trim", band=0.03)
    m.belt()
    m.mantle("dark", hem=0.03, folds=9)
    a = vec(-0.3, 0.0, 0.24)
    way = unit(vec(0.02, 1, -0.03))
    m.arm(R, a + way * 0.9, along=way, pole=(-1, -0.3, 0.1))
    m.arm(L, (0.26, 0.55, 0.23), along=(-0.8, 0.5, 0.2), pole=(1, -0.5, -0.3))
    e, wr, _ = m.wrist[R]
    binding(m, e * 0.7 + wr * 0.3, e * 0.1 + wr * 0.9, 0.062, 4)
    m.face("none", hat=False, brow=-0.9)
    bandage(m)
    w.spear(k, a, way, (0.4, 0, 1), 1.6)
    w.shield(k, (0.3, 0.36, 0.38), (0.4, 0.25, 1), size=1.0, pts=w.disc(0.235), boss=True, bow=0.9, rim="iron")


@figure("crossbowman_w", tufts=2, rocks=1)
def _(k):
    m = kneel(k, 341, up=L, look=-0.25)
    legs(m)
    p = m.coat(hem=0.13, tex=PADDED, folds=0, deep=0, flare=(0.225, 0.2), crease=0.5)
    blood(p, [(m.shoulder[L] + vec(-0.04, -0.03, 0.075), 0.05, 0.08)])
    m.belt()
    m.mantle("dark", hem=0.05)
    m.arm(L, m.chest((0.0, 0.17, 0.2)), along=(-0.7, 0.5, 0.2), pole=(1, -0.5, -0.1), **LIGHT)
    way = unit(vec(-0.12, -0.9, 0.35))
    butt = vec(-0.27, 0.62, 0.1)
    m.arm(R, butt + way * 0.12, along=(-0.2, -0.3, 1), pole=(-1, 0, -0.7), **LIGHT)
    # his arm is in a sling
    s = k.part("cloth", "linen", "flush", fine=0.009, weight=1.2)
    s.tex = LINEN
    e, wr, _ = m.wrist[L]
    s.bend(e + vec(0.03, -0.02, 0.0), (e + wr) / 2 + vec(0, -0.075, 0.015), wr + vec(-0.02, -0.02, 0.0), 0.062, 0.05, k=0.02)
    s.bend(wr + vec(-0.02, 0.02, 0.035), m.chest((-0.07, 0.3, 0.2)), m.chest((-0.11, 0.42, 0.03)), 0.022, 0.018, flat=0.5, front=(0.2, 0.3, 1), k=0.02)
    blood(s, [((e + wr) / 2 + vec(0, -0.04, 0.06), 0.035, 0)])
    m.face("stubble", hat=False, brow=-0.6)
    bandage(m)
    w.crossbow(k, butt, way, up=(0.2, 0.3, 1), loaded=False)
    w.quiver(k, m.hips + vec(0.2, 0.08, -0.06), (0.25, 1, -0.2), (1, 0, 0), 4)


@figure("shortbowman_w", tufts=2, rocks=1)
def _(k):
    m = kneel(k, 351, up=L, look=0.1)
    legs(m, boots="leather")
    m.coat(hem=0.13, pot="main", folds=10, deep=0.03)
    m.belt()
    m.mantle("dark", hem=0.03, folds=9)
    grip = vec(0.3, 0.64, 0.24)
    m.arm(L, grip, along=(0.05, 1, 0), pole=(1, -0.6, -0.2), cuff="leather")
    m.arm(R, m.chest((-0.05, 0.26, 0.2)), along=(0.5, 0.7, 0.2), pole=(-1, -0.4, -0.1))
    # what hit him
    way = unit(vec(0.25, -0.12, -1))
    w.arrow(k, m.chest((-0.13, 0.31, 0.13)) - way * 0.36, way, 0.38, head=False)
    m.face("chin", hat=False, hair="bob", brow=-0.8, shout=0.7)
    bandage(m)
    w.bow(k, grip, (0.05, 1, 0), (0.5, 0, 1), size=0.58)
    w.quiver(k, m.chest((-0.15, 0.36, -0.15)), (-0.35, 1, -0.25), (0, 0, -1), 5)


@figure("gunner_w", tufts=2, rocks=1)
def _(k):
    m = kneel(k, 361, up=L, look=0.0)
    legs(m, tall=0.17)
    p = m.coat(hem=0.13, tex=PADDED, folds=0, deep=0, flare=(0.23, 0.2), crease=0.5)
    m.belt().pouch(L, size=1.1)
    m.mantle("dark", hem=0.04)
    butt = vec(-0.27, 0.0, 0.27)
    way = unit(vec(0.05, 1, -0.05))
    m.arm(R, butt + way * 0.62, along=way, pole=(-1, -0.2, 0), glove="leather", **LIGHT)
    m.arm(L, (0.17, 0.5, 0.3), along=(-0.7, 0.3, 0.4), pole=(1, -0.2, -0.5), **LIGHT)
    e, wr, _ = m.wrist[L]
    binding(m, e * 0.65 + wr * 0.35, e * 0.05 + wr * 0.95, 0.06, 4)
    m.face("full", hat=False, hair="bald", brow=-0.5, old=1, nose=1.2)
    bandage(m, low=-0.012)
    w.handgonne(k, butt, way, front=(0, 0, 1))


@figure("gunner_wp", tufts=2, rocks=1)
def _(k):
    """Peg again. She has had worse."""
    m = kneel(k, 362, up=L, look=0.15, big=0.94)
    legs(m, tall=0.18)
    m.coat(hem=0.06, pot="main", folds=12, deep=0.034, waist=0.9, flare=(0.29, 0.27), bust=1.0)
    m.belt()
    m.apron("leather", low=0.12, style="leather", bib=False)
    m.belt().pouch(L)
    butt = vec(-0.27, 0.0, 0.27)
    way = unit(vec(0.05, 1, -0.05))
    m.arm(R, butt + way * 0.62, along=way, pole=(-1, -0.2, 0), glove="leather")
    m.arm(L, (0.17, 0.5, 0.3), along=(-0.7, 0.3, 0.4), pole=(1, -0.2, -0.5))
    e, wr, _ = m.wrist[L]
    binding(m, e * 0.65 + wr * 0.35, e * 0.05 + wr * 0.95, 0.06, 4)
    m.face(soft=True, hat=False, hair="braid", brow=0.6)
    bandage(m)
    w.handgonne(k, butt, way, front=(0, 0, 1))


@figure("sergeant_w", tufts=2, rocks=1)
def _(k):
    """Still giving orders."""
    m = kneel(k, 371, up=L, look=0.25, lean=0.1, nod=0.0, big=1.05)
    legs(m, tall=0.18)
    m.coat(hem=0.12, pot="main", folds=11, deep=0.03, second="trim", band=0.035, crease=0)
    m.breastplate(faulds=1)
    m.belt(y=0.07)
    hand = vec(-0.27, 0.73, 0.25)
    m.arm(R, hand, along=(0, 1, 0), pole=(-1, -0.2, 0), glove="steel")
    m.arm(L, (0.27, 0.52, 0.28), along=(-0.8, 0.5, 0.2), pole=(1, -0.5, -0.3), glove="steel")
    m.pauldrons()
    m.face("full", hat=False, brow=1.0, shout=1.0, nose=1.1)
    bandage(m)
    w.sword(k, hand, (0.02, -1, 0.04), front=(0.4, 0, 1), length=0.62)
    w.shield(k, (0.3, 0.36, 0.41), (0.35, 0.25, 1), size=1.0, pts=w.disc(0.235), boss=True, bow=0.9, rim="steel")
    lost(k, "sallet", (0.05, 0.09, -0.36), 0.5)


@figure("squire_w", tufts=2, rocks=1)
def _(k):
    m = kneel(k, 381, up=L, look=0.1, big=1.03)
    legs(m, "steel", "metal", RINGS, boots="steel", tall=0.05, plate=True, crease=0)
    p = m.coat(hem=0.1, second="flush", folds=10, deep=0.028, arms=(0.21, 0.29, 0.29), style="arms", flare=(0.25, 0.215), weight=1.1, over=0.008)
    blood(p, [(m.chest((0.12, 0.13, 0.15)), 0.05, 0.1), (m.chest((0.02, -0.12, 0.2)), 0.03, 0.05)])
    m.belt(wide=1.2).scabbard(L, 0.4)
    hand = vec(-0.24, 0.72, 0.27)
    m.arm(R, hand, along=(0, 1, 0), pole=(-1, -0.2, 0), glove="steel", **MAILED)
    m.arm(L, (0.27, 0.52, 0.26), along=(0.1, 1, 0.1), pole=(1, -0.5, -0.3), glove="steel", **MAILED)
    m.mantle("steel", hem=0.06, tex=RINGS, style="metal", deep=0.006)
    m.face("none", hat=False, brow=-0.6)
    bandage(m)
    w.sword(k, hand, (0.0, -1, 0.04), front=(0.4, 0, 1), length=0.6)
    w.shield(k, (0.3, 0.4, 0.4), (0.3, 0.2, 1), size=0.95)
    lost(k, "bascinet", (-0.34, 0.1, 0.02), 0.1, visor="none")


@figure("knight_w", tufts=2, rocks=1)
def _(k):
    """Leaning on his sword. His helm he keeps: he has his pride."""
    m = kneel(k, 391, up=L, look=0.0, lean=0.16, nod=0.26, tilt=0.12, big=1.08, head=1.08)
    legs(m, "steel", "metal", RINGS, boots="steel", tall=0.05, plate=True, crease=0)
    p = m.coat(hem=0.08, second="flush", folds=10, deep=0.03, flare=(0.28, 0.25), arms=(0.21, 0.3, 0.3), style="arms", weight=1.15, over=0.012)
    blood(p, [(m.chest((0.13, 0.17, 0.15)), 0.055, 0.12), (m.chest((-0.05, -0.08, 0.2)), 0.035, 0.06), (m.chest((0.06, 0.32, 0.13)), 0.03, 0.04)])
    m.belt(wide=1.2)
    m.cloak("dark", hem=0.03, wide=1.08)
    hand = vec(-0.1, 0.74, 0.34)
    m.arm(R, hand, along=(0, 1, 0), pole=(-1, -0.3, 0), glove="steel", **MAILED)
    m.arm(L, (0.28, 0.54, 0.26), along=(0.2, 1, 0.1), pole=(1, -0.5, -0.3), glove="steel", **MAILED)
    m.pauldrons()
    m.hat("greathelm", crest="beast")
    w.sword(k, hand, (0.0, -1, 0.02), front=(0, 0, 1), length=0.63)
    w.shield(k, (0.34, 0.42, 0.36), (0.45, 0.2, 1), size=1.05)


@figure("peasant_w", tufts=2, rocks=1)
def _(k):
    m = kneel(k, 401, up=R, look=-0.1, lean=0.24)
    legs(m, "earth", boots="leather", tall=0.1, crease=1.2)
    p = m.coat(hem=0.13, pot="smock", second="flush", folds=9, deep=0.03, crease=1.2)
    blood(p, [(m.chest((-0.1, 0.16, 0.15)), 0.055, 0.08)])
    m.belt("main", tongue=False, wide=1.3)
    m.mantle("main", hem=0.03, folds=9)
    a = vec(0.28, 0.0, 0.26)
    way = unit(vec(-0.03, 1, -0.05))
    m.arm(L, a + way * 0.8, pot="smock", along=way, pole=(1, -0.3, 0))
    m.arm(R, m.chest((-0.1, 0.17, 0.2)), pot="smock", along=(0.6, 0.6, 0.2), pole=(-1, -0.2, -0.3))
    m.face("full", hat=False, brow=-0.9, shout=0.8, nose=1.2)
    bandage(m)
    w.pole(k, a, a + way * 1.12)
    t = k.part("metal", "iron", fine=0.0088)
    top = a + way * 1.11
    f = frame(way, (0.3, 0, 1))
    for s in (-1, 1):
        t.bend(top, top + f[0] * 0.13 * s + way * 0.02, top + f[0] * 0.085 * s + way * 0.32, 0.0165, 0.007, k=0.004)
    t.rod(top - way * 0.09, top + way * 0.02, 0.025, 0.021, k=0.006)
    lost(k, "straw", (-0.28, 0.17, -0.2), 0.9)


@figure("peasant_wg", tufts=2, rocks=1)
def _(k):
    """Gam, sitting it out for a moment."""
    m = kneel(k, 402, up=L, look=0.1, lean=0.14, big=0.92)
    legs(m, "earth", boots="leather", tall=0.06)
    p = m.coat(hem=0.02, pot="main", folds=13, deep=0.036, waist=0.96, flare=(0.32, 0.3), bust=0.8)
    m.belt("leather", tongue=False)
    m.apron("linen", low=0.08, bib=False)
    a = vec(-0.28, 0.0, 0.3)
    way = unit(vec(0.02, 1, -0.05))
    m.arm(R, a + way * 0.78, pot="smock", along=way, pole=(-1, -0.3, 0))
    m.arm(L, m.chest((0.08, 0.16, 0.21)), pot="smock", along=(-0.6, 0.6, 0.2), pole=(1, -0.2, -0.3))
    e, wr, _ = m.wrist[R]
    binding(m, e * 0.65 + wr * 0.35, e * 0.1 + wr * 0.9, 0.06, 4)
    m.mantle("dark", hem=0.03, folds=10)
    m.face(soft=True, hat=False, hair="bob", brow=0.9, old=1, nose=1.1)
    bandage(m)
    w.pole(k, a, a + way * 1.0, 0.016)
    h = k.part("hair", "straw", fine=0.0105, slack=0.0045)
    h.tex = (HAIR, 0.006, 0.02)
    top = a + way * 0.98
    f = frame(way)
    for i in range(11):
        g = i / 11 * 6.283
        o = f[0] * math.sin(g) + f[2] * math.cos(g)
        h.bend(top - way * 0.05 + o * 0.012, top + way * 0.12 + o * 0.075, top + way * 0.32 + o * (0.07 + 0.02 * (i % 3)), 0.022, 0.012, k=0.01)


@figure("dog_w", 384, 0.5, rocks=1, tufts=2)
def _(k):
    dog(k, 3, "hurt")
    p = k.part("cloth", "linen", "flush", fine=0.008, weight=1.3)
    p.tex = LINEN
    for i in range(3):
        p.ring((0, 0.40 + 0.004 * i, -0.02 - i * 0.045), 0.102, 0.118, 0.0095, 0.014, up=(0.1 * (-1) ** i, 0.1, 1), front=UP, k=0.003)
    blood(p, [(vec(-0.1, 0.41, -0.06), 0.045, 0.05), (vec(0.1, 0.42, -0.04), 0.035, 0.03)])


@figure("mounted_knight_w", 768, 0.76, tufts=3)
def _(k):
    """Lance gone, slumped over the pommel, still in the saddle."""
    h = Horse(k, 5, step=2, arch=0.0, dressed=True)
    h.caparison().saddle(cloth=None, war=True, straps=False)
    with k.at((0, 0, -0.06)):
        m = Man(k, 421, look=0.1, hips=(0, 1.14, 0), lean=0.52, sway=0.12, nod=0.2, tilt=0.15, big=1.08, head=1.08)
        m.legs(SEAT, "steel", "metal", RINGS, thick=1.05, crease=0).boots("steel", tall=0.05, cuff=False).poleyns()
        p = m.coat(hem=0.95, second="flush", folds=10, deep=0.026, flare=(0.25, 0.24), arms=(0.21, 0.3, 0.3), style="arms", weight=1.05, over=0.01)
        blood(p, [(m.chest((-0.13, 0.2, 0.14)), 0.055, 0.12), (m.chest((0.08, 0.3, -0.12)), 0.05, 0.1)])
        m.belt(wide=1.2)
        m.arm(R, (-0.1, 1.3, 0.34), along=(0.9, 0.3, 0), pole=(-1, -0.6, -0.2), glove="steel", **MAILED)
        m.arm(L, (0.27, 1.2, 0.24), along=(0.2, 1, 0.1), glove="steel", **MAILED)
        m.pauldrons()
        m.hat("greathelm", crest="beast")
        w.shield(k, (0.34, 1.15, 0.28), (0.8, 0.05, 1), size=1.0)
        # a crossbow bolt in the back of the shoulder
        way = unit(vec(-0.2, -0.35, 1))
        w.arrow(k, m.chest((0.08, 0.32, -0.12)) - way * 0.24, way, 0.26, bolt=True, head=False)


@figure("mounted_squire_w", 768, 0.74, tufts=3)
def _(k):
    h = Horse(k, 7, step=2)
    h.bridle(hand=(0.1, 1.22, 0.26)).saddle().stirrups(SEAT)
    with k.at((0, 0, -0.06)):
        m = Man(k, 422, look=-0.15, hips=(0, 1.13, 0), lean=0.42, sway=-0.12, nod=0.0, tilt=-0.12, big=1.03)
        m.legs(SEAT, "steel", "metal", RINGS, crease=0).boots("steel", tall=0.05, cuff=False).poleyns()
        p = m.coat(hem=0.95, second="flush", folds=10, deep=0.024, flare=(0.24, 0.23), arms=(0.21, 0.29, 0.29), style="arms", weight=1.05, over=0.01)
        blood(p, [(m.chest((0.12, 0.2, 0.14)), 0.05, 0.1)])
        m.belt(wide=1.2).scabbard(L, 0.5)
        hand = vec(-0.36, 1.13, 0.22)
        way = unit(vec(-0.25, -0.8, 0.5))
        m.arm(R, hand, along=way, glove="steel", **MAILED)
        m.arm(L, (0.22, 1.24, 0.28), along=(0.1, 1, 0.1), glove="steel", **MAILED)
        m.mantle("steel", hem=0.06, tex=RINGS, style="metal", deep=0.006)
        m.face("none", hat=False, brow=-0.7)
        bandage(m)
        w.sword(k, hand, way, front=(1, 0, 0.2), length=0.66)
        w.shield(k, (0.31, 1.18, 0.33), (0.7, 0.05, 1), size=0.95)
