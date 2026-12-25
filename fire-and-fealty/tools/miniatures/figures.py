"""Every figure in the box."""
import math
import numpy as np
from kit import Kit, vec, unit, frame, turn, POTS
from body import Man, UP, R, L, RINGS, STRANDS, WOOL, PADDED, PLANK, BEATEN, WORN
from solid import ADD, CUT, KEEP, TINT, MAIL, QUILT, HAIR, CLOTH, HIDE, GRAIN, SAND, DENT, WEAVE
import arms as w
from beasts import Horse, dog

FIGURES = {}


def figure(name, size=512, base=0.52, **kw):
    """base: how wide a base to stand it on, or 0 for something that doesn't have one."""
    def keep(f):
        def make():
            k = Kit()
            if base:
                w.base(k, base, seed=len(name) + sum(map(ord, name)), **kw)
            with k.at((0, w.LIFT, 0)):
                f(k)
            return k
        FIGURES[name] = (make, size)
        return f
    return keep



LIGHT = dict(tex=PADDED, crease=0.3)        # sleeves of a quilted jack
MAILED = dict(pot="steel", style="metal", tex=RINGS, crease=0)


# ---------------------------------------------------------------- halberdiers

@figure("halberdier_1")
def _(k):
    """At his ease, a hand on his hip."""
    m = Man(k, 11, look=0.3, sway=0.03, twist=-0.08, hips=(0.02, 0.69, 0))
    m.legs({R: (-0.13, 0.03, -0.35), L: (0.15, 0.06, 0.4)}).boots(tall=0.15)
    m.coat(hem=0.42, tex=PADDED, folds=0, deep=0.0, flare=(0.225, 0.195), crease=0.6, split=True)
    m.belt().pouch(L).scabbard(R, 0.24, dagger=True, hilt=True)
    m.mantle("dark", hem=0.02)
    hand = vec(-0.36, 0.98, 0.17)
    m.arm(R, hand, glove="leather", **LIGHT)
    m.arm(L, (0.25, 0.77, 0.15), pole=(1, 0, -0.6), along=(0.2, 0.3, 1), **LIGHT)
    m.face("moustache", brow=0.6).hat("sallet")
    w.halberd(k, (-0.38, 0.0, 0.15), hand - vec(-0.38, 0, 0.15), (-0.5, 0, 1), 1.78)


@figure("halberdier_2")
def _(k):
    """Coming on, with the point down."""
    m = Man(k, 12, look=0.1, lean=0.14, twist=-0.45, hip_turn=-0.3, hips=(0, 0.66, 0.02))
    m.legs({R: (-0.15, -0.17, -0.8), L: (0.12, 0.2, 0.1)}).boots(tall=0.16)
    m.coat(hem=0.4, pot="main", folds=10, deep=0.026, crease=0)
    m.breastplate().scabbard(L, 0.5, hilt=True)
    a, b = vec(-0.27, 0.80, 0.08), vec(0.13, 0.96, 0.38)
    way = unit(b - a)
    m.arm(R, a, along=way, pole=(-0.4, 0.2, -1), pot="main")
    m.arm(L, b, along=way, pole=(0.6, -0.8, 0), pot="main")
    m.face("full", brow=0.9, shout=0.9).hat("kettle")
    w.halberd(k, a - way * 0.42, way, (0.5, 0.3, 1), 1.72)


@figure("halberdier_3")
def _(k):
    """Leaning on it, at the end of a long watch."""
    m = Man(k, 13, look=-0.4, nod=0.06, sway=-0.05, twist=0.12, hips=(-0.03, 0.685, -0.01))
    m.legs({R: (-0.1, -0.02, -0.3), L: (0.18, 0.05, 0.5)}).boots("leather", tall=0.13, strap=True)
    m.coat(hem=0.38, pot="main", folds=11, deep=0.03, second="trim", band=0.035)
    m.belt().pouch(R, size=1.1).scabbard(L, 0.26, dagger=True, hilt=True)
    m.mantle("dark", hem=-0.01, dags=11)
    m.arm(R, (0.03, 0.95, 0.34), pole=(-1, -0.5, 0), along=(0, 1, 0))
    m.arm(L, (0.035, 1.08, 0.335), pole=(1, -0.6, 0), along=(0, 1, 0))
    m.face("stubble", brow=0.1, old=1, nose=1.15).hat("cervelliere")
    w.halberd(k, (0.02, 0, 0.36), (0.015, 1, -0.03), (1, 0, 0.6), 1.74)


# ---------------------------------------------------------------- billmen

@figure("billman_1")
def _(k):
    """A low thrust."""
    m = Man(k, 21, look=0.25, lean=0.2, twist=-0.5, hip_turn=-0.35, hips=(0, 0.63, 0.03))
    m.legs({R: (-0.17, -0.2, -0.9), L: (0.11, 0.22, 0.05)}).boots(tall=0.12)
    m.coat(hem=0.38, folds=9, deep=0.03, crease=1.2)
    m.belt().scabbard(L, 0.28, dagger=True, hilt=True)
    m.mantle("dark", hem=0.0, folds=9)
    a, b = vec(-0.26, 0.70, 0.05), vec(0.16, 0.82, 0.42)
    way = unit(b - a)
    m.arm(R, a, along=way, pole=(-0.5, 0.4, -1))
    m.arm(L, b, along=way, pole=(0.7, -0.7, 0), cuff="leather")
    m.face("stubble", brow=1.0, shout=1.0, nose=1.1).hat("cervelliere")
    w.bill(k, a - way * 0.38, way, (0, 1, 0.2), 1.6)


@figure("billman_2")
def _(k):
    """About to bring it down on somebody."""
    m = Man(k, 22, look=0.0, lean=-0.06, twist=0.25, hips=(0, 0.68, 0))
    m.legs({R: (-0.17, 0.12, -0.3), L: (0.16, -0.12, 0.7)}).boots(tall=0.17)
    m.coat(hem=0.42, tex=PADDED, folds=0, deep=0, flare=(0.23, 0.2), crease=0.5)
    m.belt().pouch(L)
    a, b = vec(-0.31, 1.25, 0.1), vec(0.13, 1.06, 0.27)
    way = unit(a - b)
    m.arm(R, a, along=way, pole=(-1, -0.4, 0.3), **LIGHT)
    m.arm(L, b, along=way, pole=(1, -0.8, 0.2), **LIGHT)
    m.face("full", brow=1.0, shout=0.5, hair="none").hat("hood", pot="dark")
    m.mantle("dark", hem=0.03)
    w.bill(k, b - way * 0.35, way, (0.5, 0.6, 1), 1.55)


@figure("billman_3")
def _(k):
    """On guard, bill across the body."""
    m = Man(k, 23, look=-0.2, lean=0.05, twist=0.2, hips=(0, 0.675, 0))
    m.legs({R: (-0.16, 0.08, -0.45), L: (0.15, -0.04, 0.45)}).boots("leather", tall=0.14, cuff=False, strap=True)
    m.coat(hem=0.36, folds=11, deep=0.03, second="trim", band=0.03)
    m.belt().scabbard(L, 0.5, hilt=True)
    a, b = vec(-0.17, 1.06, 0.27), vec(0.17, 0.72, 0.27)
    way = unit(vec(-0.42, 1, 0.12))
    b = a - way * 0.42
    m.arm(R, a, along=way, pole=(-1, -0.6, 0), glove="leather")
    m.arm(L, b, along=way, pole=(1, -0.3, -0.4), glove="leather")
    m.face("moustache", brow=0.5).hat("kettle")
    w.bill(k, a - way * 0.78, way, (0.4, 0, 1), 1.6)


# ---------------------------------------------------------------- spearmen

@figure("spearman_1")
def _(k):
    """Standing to attention, more or less."""
    m = Man(k, 31, look=0.2, twist=0.05)
    m.legs({R: (-0.12, 0.0, -0.35), L: (0.13, 0.05, 0.35)}).boots(tall=0.14)
    m.coat(hem=0.38, folds=10, deep=0.03, second="trim", band=0.035)
    m.belt().scabbard(R, 0.25, dagger=True, hilt=True)
    m.mantle("dark", hem=0.02, folds=9)
    a = vec(-0.35, 1.0, 0.18)
    m.arm(R, a)
    m.arm(L, (0.29, 0.86, 0.2), along=(-0.8, 0.5, 0.3))
    m.face("none", brow=0.2).hat("cervelliere")
    w.spear(k, (-0.36, 0, 0.17), a - vec(-0.36, 0, 0.17), (0.4, 0, 1), 1.86)
    w.shield(k, (0.31, 0.86, 0.3), (0.3, 0.05, 1), size=1.0, pts=w.disc(0.235), boss=True, bow=0.9, rim="iron")


@figure("spearman_2")
def _(k):
    """Behind the shield, point low."""
    m = Man(k, 32, look=0.15, lean=0.16, twist=-0.35, hip_turn=-0.25, hips=(0, 0.64, 0.02))
    m.legs({R: (-0.16, -0.19, -0.8), L: (0.13, 0.19, 0.1)}).boots(tall=0.16)
    m.coat(hem=0.4, tex=PADDED, folds=0, deep=0, flare=(0.225, 0.2), crease=0.5)
    m.belt().pouch(R)
    a = vec(-0.31, 0.84, 0.12)
    way = unit(vec(0.12, 0.13, 1))
    m.arm(R, a, along=way, pole=(-0.5, 0.5, -1), **LIGHT)
    m.arm(L, (0.2, 0.9, 0.33), along=(-0.8, 0.5, 0.2), **LIGHT)
    m.face("full", brow=0.8).hat("kettle")
    w.spear(k, a - way * 0.55, way, (1, 0, 0), 1.72)
    w.shield(k, (0.2, 0.86, 0.43), (0.12, 0.08, 1), size=1.0, pts=w.disc(0.245), boss=True, bow=0.9, rim="leather")


@figure("spearman_3")
def _(k):
    """An overarm jab."""
    m = Man(k, 33, look=0.05, lean=0.08, twist=-0.3, hip_turn=-0.2, hips=(0, 0.665, 0.02))
    m.legs({R: (-0.16, -0.17, -0.7), L: (0.14, 0.17, 0.2)}).boots("leather", tall=0.12, cuff=False, strap=True)
    m.coat(hem=0.4, folds=9, deep=0.03, crease=1.2)
    m.belt().scabbard(L, 0.26, dagger=True, hilt=True)
    a = vec(-0.3, 1.3, 0.12)
    way = unit(vec(0.12, -0.12, 1))
    m.arm(R, a, along=-way, pole=(-1, -0.2, -0.3))
    m.arm(L, (0.27, 0.9, 0.28), along=(-0.8, 0.5, 0.2))
    m.mantle("dark", hem=0.03, folds=10)
    m.face("chin", brow=0.9, shout=1.0, hair="none").hat("hood", pot="dark", tail=False)
    m.hat("cervelliere")
    w.spear(k, a - way * 0.72, way, (1, 0, 0), 1.72)
    w.shield(k, (0.28, 0.87, 0.385), (0.25, 0.05, 1), size=1.0, pts=w.disc(0.235), boss=True, bow=0.9, rim="iron")


# ---------------------------------------------------------------- crossbowmen

@figure("crossbowman_1")
def _(k):
    """Taking aim."""
    m = Man(k, 41, look=-0.32, lean=0.03, twist=0.42, tilt=0.12, nod=0.06, hip_turn=0.3, hips=(0, 0.685, 0))
    m.legs({R: (-0.14, 0.1, -0.1), L: (0.14, -0.08, 0.75)}).boots(tall=0.16)
    m.coat(hem=0.42, tex=PADDED, folds=0, deep=0, flare=(0.225, 0.195), crease=0.5)
    m.belt().scabbard(R, 0.26, dagger=True, hilt=True)
    m.mantle("dark", hem=0.03)
    way = unit(vec(0.08, 0.0, 1))
    butt = vec(-0.1, 1.165, 0.12)
    m.arm(R, butt + way * 0.17 - UP * 0.05, along=(0.3, 0.5, 1), pole=(-1, -0.9, 0), **LIGHT)
    m.arm(L, butt + way * 0.42 - UP * 0.055, along=way, pole=(0.8, -1, 0), **LIGHT)
    m.face("none", brow=0.7).hat("kettle", tilt=-0.2)
    w.crossbow(k, butt, way)
    w.quiver(k, m.hips + vec(0.2, 0.06, -0.04), (0.25, 1, -0.2), (1, 0, 0), 5)


@figure("crossbowman_2")
def _(k):
    """Bow at the port, looking for a mark."""
    m = Man(k, 42, look=0.45, twist=-0.1, hips=(0.02, 0.69, 0))
    m.legs({R: (-0.13, 0.05, -0.4), L: (0.15, 0.0, 0.45)}).boots(tall=0.13)
    m.coat(hem=0.38, folds=10, deep=0.03)
    m.belt().pouch(L)
    way = unit(vec(0.75, 0.62, 0.12))
    butt = vec(-0.27, 0.70, 0.26)
    m.arm(R, butt + way * 0.16, along=way, pole=(-1, -0.4, -0.5))
    m.arm(L, butt + way * 0.46, along=way, pole=(1, -0.9, 0))
    m.face("full", brow=0.4, nose=1.15, hair="none").hat("hood", pot="dark")
    m.mantle("dark", hem=0.0, dags=11)
    w.crossbow(k, butt, way, up=(-0.3, 0.3, 1))
    w.quiver(k, m.hips + vec(-0.21, 0.05, -0.05), (-0.25, 1, -0.15), (-1, 0, 0), 5)


@figure("crossbowman_3")
def _(k):
    """Winding back for another."""
    m = Man(k, 43, look=0.0, lean=0.22, nod=0.12, hips=(0, 0.65, -0.05))
    m.legs({R: (-0.16, -0.03, -0.4), L: (0.13, 0.12, 0.3)}).boots("leather", tall=0.15, strap=True)
    m.coat(hem=0.4, tex=PADDED, folds=0, deep=0, flare=(0.23, 0.2), crease=0.5)
    m.belt()
    way = unit(vec(0.05, -0.93, 0.22))
    butt = vec(0.0, 0.76, 0.24)
    m.arm(R, (-0.12, 0.62, 0.31), along=(-1, 0, 0), pole=(-1, 0, -0.6), **LIGHT)
    m.arm(L, (0.14, 0.62, 0.31), along=(1, 0, 0), pole=(1, 0, -0.6), **LIGHT)
    m.face("moustache", brow=0.8, old=1).hat("sallet")
    m.mantle("dark", hem=0.03)
    w.crossbow(k, butt, way, up=(0, 0.2, 1), loaded=False)
    w.quiver(k, m.hips + vec(-0.2, 0.06, -0.05), (-0.2, 1, -0.3), (-1, 0, 0), 5)


# ---------------------------------------------------------------- bowmen

@figure("shortbowman_1")
def _(k):
    """Full draw."""
    m = Man(k, 51, look=1.05, twist=-1.0, hip_turn=-0.8, nod=0.0, hips=(0, 0.69, 0))
    m.legs({R: (-0.15, -0.1, -1.3), L: (0.1, 0.13, -0.3)}).boots("leather", tall=0.15)
    m.coat(hem=0.4, pot="main", folds=10, deep=0.03)
    m.belt().scabbard(L, 0.24, dagger=True, hilt=True)
    grip = vec(0.18, 1.10, 0.53)
    nock = vec(-0.13, 1.13, 0.06)
    way = unit(grip - nock)
    m.arm(L, grip, along=(0, 1, 0.0), pole=(0.6, -1, 0), cuff="leather")
    m.arm(R, nock - way * 0.02, along=(0, 1, 0), pole=(-1, 0.25, -0.6), glove="leather")
    m.face("none", brow=0.6, hair="none").hat("hood", pot="dark")
    m.mantle("dark", hem=0.02, folds=10)
    w.bow(k, grip + way * 0.01, (0, 1, 0), way, draw=nock)
    w.arrow(k, nock, way, 0.62)
    w.quiver(k, vec(-0.17, 1.06, -0.12), (-0.35, 1, -0.25), (0, 0, -1), 6)


@figure("shortbowman_2")
def _(k):
    """Reaching for the next arrow."""
    m = Man(k, 52, look=0.35, twist=-0.15, sway=0.04, hips=(0.02, 0.69, 0))
    m.legs({R: (-0.13, 0.03, -0.4), L: (0.16, 0.02, 0.45)}).boots(tall=0.18)
    m.coat(hem=0.38, pot="main", folds=11, deep=0.03, second="trim", band=0.03)
    m.belt().pouch(L)
    grip = vec(0.33, 0.92, 0.27)
    m.arm(L, grip, along=(-0.25, 1, 0.1), pole=(1, -0.8, -0.2), cuff="leather")
    m.arm(R, (-0.27, 1.26, -0.02), along=(0.2, 1, 0.3), pole=(-1, 0.1, 0.6))
    m.mantle("dark", hem=0.04, folds=9)
    m.face("chin", hat=False, hair="bob", brow=0.1).hat("feltcap", pot="dark", second="main", feather=True)
    w.bow(k, grip, (-0.25, 1, 0.1), (0.5, 0.1, 1))
    w.quiver(k, vec(-0.17, 1.04, -0.15), (-0.35, 1, -0.05), (0, 0, -1), 6)
    m.baldric(s=R)


# ---------------------------------------------------------------- gunners

@figure("gunner_1")
def _(k):
    """Tiller under the arm, match in hand."""
    m = Man(k, 61, look=0.05, lean=0.05, twist=-0.2, hips=(0, 0.68, 0))
    m.legs({R: (-0.16, -0.08, -0.6), L: (0.15, 0.13, 0.25)}).boots(tall=0.17)
    m.coat(hem=0.4, tex=PADDED, folds=0, deep=0, flare=(0.23, 0.2), crease=0.5)
    m.belt().pouch(R, size=1.15)
    way = unit(vec(0.16, 0.16, 1))
    butt = vec(-0.29, 0.80, -0.3)
    m.arm(R, butt + way * 0.42, along=way, pole=(-1, 0, -0.6), glove="leather", **LIGHT)
    m.arm(L, (0.05, 1.06, 0.44), along=(-0.7, 0.2, 0.4), pole=(1, -0.5, 0), glove="leather", **LIGHT)
    m.face("full", brow=0.5, old=1, nose=1.2).hat("kettle")
    m.mantle("dark", hem=0.04)
    w.handgonne(k, butt, way)
    w.cord(k, [(0.05, 1.06, 0.44), (-0.02, 1.075, 0.47), (-0.07, 1.06, 0.49), (-0.1, 1.03, 0.485)], 0.0095, "straw")
    w.cord(k, [(0.08, 1.05, 0.43), (0.12, 0.98, 0.42), (0.11, 0.86, 0.36), (0.09, 0.8, 0.3)], 0.0095, "straw")


@figure("gunner_2")
def _(k):
    """Peg Powder, who has done this before."""
    m = Man(k, 62, look=0.2, twist=-0.1, sway=-0.03, hips=(-0.02, 0.69, 0), big=0.94)
    m.legs({R: (-0.13, 0.03, -0.35), L: (0.15, 0.04, 0.4)}).boots(tall=0.2)
    m.coat(hem=0.13, pot="main", folds=12, deep=0.034, waist=0.9, flare=(0.28, 0.26), bust=1.0)
    m.belt()
    m.apron("leather", low=0.24, style="leather", bib=False)
    m.belt().pouch(L, size=1.1)
    way = unit(vec(-0.1, 1, 0.04))
    butt = vec(-0.32, 0.12, 0.24)
    m.arm(R, butt + way * 0.72, along=way, pole=(-1, -0.5, 0), glove="leather")
    m.arm(L, (0.2, 0.79, 0.19), along=(-0.6, 0.6, 0.6), pole=(1, 0, -0.5), glove="leather")
    m.face(soft=True, hair="braid", brow=0.2).hat("kerchief")
    w.handgonne(k, butt - way * 0.1, way, front=(0, 0, 1))
    w.cord(k, [(0.2, 0.8, 0.2), (0.2, 0.88, 0.25), (0.15, 0.93, 0.27), (0.11, 0.91, 0.27)], 0.0095, "straw")
    w.cord(k, [(0.21, 0.76, 0.2), (0.25, 0.66, 0.22), (0.23, 0.56, 0.25), (0.26, 0.5, 0.24)], 0.0095, "straw")


# ---------------------------------------------------------------- sergeants

@figure("sergeant_1")
def _(k):
    """Calling them on."""
    m = Man(k, 71, look=0.35, twist=-0.15, lean=-0.03, hips=(0, 0.68, 0), big=1.05)
    m.legs({R: (-0.16, -0.09, -0.5), L: (0.15, 0.13, 0.25)}).boots(tall=0.19)
    m.coat(hem=0.38, pot="main", folds=11, deep=0.032, second="trim", band=0.04, crease=0)
    m.breastplate(faulds=2)
    m.belt(y=0.07).scabbard(L, 0.55)
    hand = vec(-0.37, 1.34, 0.12)
    m.arm(R, hand, along=(0.15, 1, 0.35), pole=(-1, -0.5, 0.2), glove="steel")
    m.arm(L, (0.31, 0.86, 0.24), along=(-0.8, 0.5, 0.2), glove="steel")
    m.pauldrons()
    m.face("full", brow=0.9, shout=1.0, nose=1.1).hat("sallet")
    w.sword(k, hand, (0.15, 1, 0.35), front=(0.3, -0.3, 1), length=0.66)
    w.shield(k, (0.32, 0.86, 0.345), (0.3, 0.05, 1), size=1.0, pts=w.disc(0.235), boss=True, bow=0.9, rim="steel")


@figure("sergeant_2")
def _(k):
    """Pointing out who goes first."""
    m = Man(k, 72, look=0.35, twist=0.1, hips=(0.01, 0.69, 0), big=1.06)
    m.legs({R: (-0.15, 0.06, -0.4), L: (0.15, -0.02, 0.45)}).boots(tall=0.2)
    m.coat(hem=0.36, tex=RINGS, pot="steel", style="metal", folds=9, deep=0.01, crease=0, flare=(0.22, 0.19))
    m.coat(hem=0.42, pot="main", second="trim", folds=10, deep=0.03, over=0.016, band=0.035, flare=(0.25, 0.215))
    m.belt(wide=1.2).scabbard(L, 0.55)
    m.cloak("dark", hem=0.14)
    hand = vec(-0.36, 0.80, 0.2)
    m.arm(R, hand, along=(-0.2, -1, 0.3), glove="leather", **MAILED)
    m.arm(L, (0.36, 1.14, 0.42), along=(0, 1, 0), pole=(1, -0.6, 0), glove="leather", **MAILED)
    p = k.part("leather", "leather", fine=0.0085)
    p.rod((0.36, 1.155, 0.45), (0.395, 1.17, 0.575), 0.0165, 0.0135)
    m.mantle("main", hem=0.05, second="trim")
    m.face("forked", brow=0.7, old=1, nose=1.15).hat("kettle", tilt=-0.18)
    w.sword(k, hand, (-0.2, -1, 0.3), front=(1, 0, 0), length=0.62)


# ---------------------------------------------------------------- squires

@figure("squire_1")
def _(k):
    """Shield up, sword low, visor open."""
    m = Man(k, 81, look=0.15, lean=0.06, twist=-0.2, hip_turn=-0.1, hips=(0, 0.675, 0.01), big=1.03)
    m.legs({R: (-0.16, -0.12, -0.6), L: (0.14, 0.15, 0.15)}, "steel", "metal", RINGS, crease=0).boots("steel", tall=0.05, cuff=False).poleyns()
    m.coat(hem=0.36, tex=RINGS, pot="steel", style="metal", folds=9, deep=0.01, crease=0, flare=(0.215, 0.185))
    m.coat(hem=0.44, second="trim", folds=10, deep=0.028, over=0.016, band=0.03, arms=(0.21, 0.29, 0.29), style="arms", split=True, flare=(0.245, 0.21), weight=1.1)
    m.belt(wide=1.2).scabbard(L, 0.55)
    hand = vec(-0.38, 0.86, 0.26)
    way = unit(vec(-0.12, 0.62, 0.75))
    m.arm(R, hand, along=way, glove="steel", **MAILED)
    m.arm(L, (0.27, 0.9, 0.26), along=(0.1, 1, 0.1), glove="steel", **MAILED)
    m.mantle("steel", hem=0.06, tex=RINGS, style="metal", deep=0.006)
    m.face("none", brow=0.6).hat("bascinet", visor="up")
    w.sword(k, hand, way, front=(1, 0.2, 0), length=0.7)
    w.shield(k, (0.28, 0.88, 0.355), (0.25, 0.05, 1), size=1.0)


@figure("squire_2")
def _(k):
    """Visor down, winding up."""
    m = Man(k, 82, look=-0.1, twist=0.3, lean=0.03, hips=(0, 0.68, 0), big=1.03)
    m.legs({R: (-0.16, 0.1, -0.3), L: (0.15, -0.1, 0.55)}, "steel", "metal", RINGS, crease=0).boots("steel", tall=0.05, cuff=False).poleyns()
    m.coat(hem=0.40, tex=RINGS, pot="steel", style="metal", folds=9, deep=0.01, crease=0, flare=(0.22, 0.19))
    m.coat(hem=0.46, second="trim", folds=10, deep=0.026, over=0.016, band=0.03, arms=(0.21, 0.29, 0.29), style="arms", flare=(0.235, 0.2), weight=1.1)
    m.belt(wide=1.2).scabbard(L, 0.55)
    hand = vec(-0.36, 1.3, 0.02)
    way = unit(vec(0.35, 0.85, -0.5))
    m.arm(R, hand, along=way, pole=(-1, -0.2, 0.4), glove="steel", **MAILED)
    m.arm(L, (0.27, 0.86, 0.28), along=(0.1, 1, 0.1), glove="steel", **MAILED)
    m.pauldrons()
    m.hat("bascinet", visor="down")
    m.mantle("steel", hem=0.07, tex=RINGS, style="metal", deep=0.006)
    w.sword(k, hand, way, front=(1, -0.3, 0.2), length=0.7)
    w.shield(k, (0.28, 0.84, 0.375), (0.25, 0.1, 1), size=1.0)


# ---------------------------------------------------------------- knights

@figure("knight_1")
def _(k):
    m = Man(k, 21, look=-0.15, twist=0.15, hips=(0, 0.69, 0), big=1.08, head=1.08)
    m.legs({R: (-0.17, -0.06, -0.5), L: (0.15, 0.12, 0.25)}, "steel", "metal", RINGS, thick=1.05, crease=0).boots("steel", tall=0.05, cuff=False).poleyns()
    m.coat(hem=0.32, tex=RINGS, pot="steel", style="metal", folds=9, deep=0.01, crease=0, flare=(0.205, 0.175))
    m.coat(hem=0.26, second="trim", folds=10, deep=0.03, flare=(0.295, 0.262), arms=(0.21, 0.3, 0.3), style="arms", split=True, weight=1.15, band=0.035, over=0.018)
    m.belt(wide=1.2).scabbard(L, 0.62)
    m.cloak("dark", hem=0.1)
    hand = vec(-0.42, 1.1, 0.2)
    m.arm(R, hand, along=(0.12, 1, -0.3), glove="steel", **MAILED)
    m.arm(L, (0.3, 0.86, 0.22), along=(0.2, 1, 0.1), glove="steel", **MAILED)
    m.hat("greathelm", crest="beast")
    w.sword(k, hand, (0.12, 1, -0.3), front=(0.3, 0, 1), length=0.78)
    w.shield(k, (0.33, 0.84, 0.31), (0.35, 0.05, 1), size=1.12)


@figure("knight_2")
def _(k):
    """Striding out, wings on his helm."""
    m = Man(k, 22, look=0.2, twist=-0.25, lean=0.05, hip_turn=-0.15, hips=(0, 0.675, 0.01), big=1.08, head=1.08)
    m.legs({R: (-0.17, -0.15, -0.6), L: (0.15, 0.17, 0.15)}, "steel", "metal", RINGS, thick=1.05, crease=0).boots("steel", tall=0.05, cuff=False).poleyns()
    m.coat(hem=0.34, tex=RINGS, pot="steel", style="metal", folds=9, deep=0.01, crease=0, flare=(0.205, 0.175))
    m.coat(hem=0.3, second="trim", folds=10, deep=0.03, flare=(0.28, 0.25), arms=(0.21, 0.3, 0.3), style="arms", split=True, weight=1.15, band=0.035, over=0.018)
    m.belt(wide=1.2).scabbard(L, 0.62)
    m.cloak("dark", hem=0.12, sweep=0.05)
    hand = vec(-0.41, 0.9, 0.25)
    way = unit(vec(-0.2, 0.45, 0.85))
    m.arm(R, hand, along=way, glove="steel", **MAILED)
    m.arm(L, (0.28, 0.9, 0.27), along=(0.2, 1, 0.1), glove="steel", **MAILED)
    m.pauldrons()
    m.hat("greathelm", crest="wings")
    w.sword(k, hand, way, front=(1, 0.2, 0.1), length=0.78)
    w.shield(k, (0.3, 0.87, 0.36), (0.25, 0.05, 1), size=1.12)


# ---------------------------------------------------------------- peasants

@figure("peasant_1")
def _(k):
    """Farmer, with a fork."""
    m = Man(k, 31, look=-0.35, lean=0.1, nod=0.05, hips=(0, 0.68, -0.02))
    m.legs({R: (-0.16, -0.1, -0.5), L: (0.13, 0.13, 0.2)}, "earth", crease=1.3).boots("leather", tall=0.1, cuff=False, strap=True)
    m.coat(hem=0.4, pot="smock", folds=9, deep=0.03, crease=1.2)
    m.belt("main", tongue=False, wide=1.3).pouch(R)
    m.mantle("main", hem=0.03, folds=9)
    a, b = vec(-0.3, 0.98, 0.16), vec(0.06, 0.8, 0.3)
    way = unit(a - b)
    m.arm(R, a, pot="smock", along=way, crease=1.2)
    m.arm(L, b, pot="smock", along=way, crease=1.2)
    m.face("full", brow=0.8, shout=0.8, nose=1.2).hat("straw")
    foot = b - way * 0.55
    w.pole(k, foot, foot + way * 1.35)
    t = k.part("metal", "iron", fine=0.0088)
    top = foot + way * 1.34
    f = frame(way, (0.3, 0, 1))
    for s in (-1, 1):
        t.bend(top, top + f[0] * 0.13 * s + way * 0.02, top + f[0] * 0.085 * s + way * 0.32, 0.0165, 0.007, k=0.004)
    t.rod(top - way * 0.09, top + way * 0.02, 0.025, 0.021, k=0.006)


@figure("peasant_2")
def _(k):
    """The baker, who eats what he bakes."""
    m = Man(k, 92, look=0.1, lean=-0.05, hips=(0, 0.68, 0), big=1.04)
    m.legs({R: (-0.15, 0.03, -0.45), L: (0.15, 0.05, 0.4)}, "earth", thick=1.12).boots("leather", tall=0.08, cuff=False)
    m.coat(hem=0.4, pot="smock", folds=10, deep=0.024, waist=1.3, belly=1.12, crease=0.6, flare=(0.27, 0.25))
    m.apron("linen", low=0.3)
    m.belt("main", tongue=False, wide=1.2)
    a = vec(-0.37, 1.12, 0.2)
    bare = ("skin", "skin", "flush", (0, 0, 1))
    m.arm(R, a, pot="smock", along=(0.25, 1, 0.1), fore=bare, loose=1.08)
    m.arm(L, (0.35, 0.86, 0.24), pot="smock", along=(-0.2, 0.5, 1), fore=bare, loose=1.08)
    m.face("moustache", hat=False, hair="none", brow=0.9, shout=1.0, broad=1.12, nose=1.25)
    m.hat("feltcap", pot="linen", second="linen")
    p = k.part("wood", "straw", fine=0.0095)
    p.tex = PLANK
    way = unit(vec(0.25, 1, 0.1))
    p.rod(a - way * 0.07, a + way * 0.42, 0.016)
    p.rod(a + way * 0.09, a + way * 0.35, 0.042, k=0.004)
    s = k.part("metal", "iron", fine=0.009)
    way = unit(vec(-0.2, 0.5, 1))
    c = vec(0.35, 0.86, 0.24)
    s.rod(c - way * 0.09, c + way * 0.2, 0.0125)
    s.drum(c + way * 0.21, c + way * 0.235, 0.11, 0.118, r=0.008, k=0.006)
    s.drum(c + way * 0.225, c + way * 0.27, 0.098, 0.105, op=CUT, k=0.004)


@figure("peasant_3")
def _(k):
    """Gam. Nobody argues with Gam."""
    m = Man(k, 93, look=0.15, lean=0.08, twist=-0.15, hips=(0, 0.665, 0), big=0.92)
    m.legs({R: (-0.12, 0.0, -0.3), L: (0.12, 0.08, 0.3)}, "earth").boots("leather", tall=0.06, cuff=False)
    m.coat(hem=0.07, pot="main", folds=13, deep=0.036, waist=0.96, crease=1.0, flare=(0.3, 0.28), bust=0.8)
    m.belt("leather", tongue=False).pouch(L)
    m.apron("linen", low=0.16, bib=False)
    a, b = vec(-0.25, 0.92, 0.24), vec(0.14, 0.82, 0.31)
    way = unit(vec(-0.55, 0.62, 0.25))
    b = a - way * 0.38
    m.arm(R, a, pot="smock", along=way)
    m.arm(L, b, pot="smock", along=way)
    m.face(soft=True, hair="none", brow=0.9, old=1, nose=1.1, shout=0.6).hat("wimple")
    m.mantle("dark", hem=0.03, folds=10)
    foot = a - way * 0.75
    w.pole(k, foot, foot + way * 1.2, 0.016)
    h = k.part("hair", "straw", fine=0.0105, slack=0.0045)
    h.tex = (HAIR, 0.006, 0.02)
    top = foot + way * 1.18
    f = frame(way)
    for i in range(11):
        g = i / 11 * 6.283
        o = f[0] * math.sin(g) + f[2] * math.cos(g)
        h.bend(top - way * 0.05 + o * 0.012, top + way * 0.12 + o * 0.075, top + way * 0.32 + o * (0.07 + 0.02 * (i % 3)), 0.022, 0.012, k=0.01)
    c = k.part("leather", "leather")
    c.ring(top + way * 0.02, 0.036, 0.036, 0.0085, 0.012, up=way)


@figure("peasant_4")
def _(k):
    """The smith."""
    m = Man(k, 94, look=-0.1, twist=0.2, hips=(0, 0.69, 0), big=1.13)
    m.legs({R: (-0.17, 0.07, -0.4), L: (0.16, -0.05, 0.5)}, "earth", thick=1.08).boots(tall=0.17)
    m.coat(hem=0.44, pot="smock", folds=9, deep=0.025, waist=1.08)
    m.apron("leather", low=0.33, style="leather")
    m.belt("main", tongue=False, wide=1.3)
    bare = ("skin", "skin", "flush", (0, 0, 1))
    a = vec(-0.39, 1.2, 0.17)
    way = unit(vec(0.1, 1, -0.35))
    m.arm(R, a, pot="smock", along=way, fore=bare, loose=1.12)
    m.arm(L, (0.31, 0.78, 0.23), pot="smock", along=(0.4, 0.3, 1), fore=bare, loose=1.12, pole=(1, -0.3, -0.6))
    m.face("full", hat=False, hair="bald", brow=1.0, broad=1.08, nose=1.1)
    w.pole(k, a - way * 0.13, a + way * 0.42, 0.0195)
    h = k.part("metal", "iron", "steel", fine=0.0095)
    h.tex = (DENT, 0.002, 0.03)
    f = frame(way, (0.3, 0, 1))
    h.box(a + way * 0.43, (0.11, 0.21, 0.1), r=0.016, up=f[2], front=way)
    m2 = k.part("cloth", "main")
    m2.tex = WOOL
    m2.ring(m.chest((0, 0.425, 0.012)), 0.1, 0.1, 0.022, up=(0, 1, 0.25), k=0.01)
    m2.ball(m.chest((0.02, 0.385, 0.125)), (0.026, 0.024, 0.02), k=0.01)
    m2.bend(m.chest((0.02, 0.385, 0.13)), m.chest((0.045, 0.34, 0.175)), m.chest((0.03, 0.26, 0.165)), 0.02, 0.012, flat=0.6, k=0.008)


@figure("peasant_5")
def _(k):
    """Haymaking weather."""
    m = Man(k, 95, look=0.35, twist=-0.25, lean=0.08, hips=(0, 0.67, 0))
    m.legs({R: (-0.15, -0.1, -0.6), L: (0.15, 0.13, 0.2)}, "earth", crease=1.2).boots("leather", tall=0.12, cuff=False, strap=True)
    m.coat(hem=0.38, pot="smock", folds=10, deep=0.03, crease=1.2)
    m.belt("main", tongue=False, wide=1.3)
    a, b = vec(-0.3, 1.02, 0.16), vec(0.08, 0.76, 0.3)
    way = unit(a - b)
    m.arm(R, a, pot="smock", along=way)
    m.arm(L, b, pot="smock", along=way)
    m.face("none", brow=0.8, nose=1.3, hair="none").hat("hood", pot="main")
    m.mantle("main", hem=0.02, dags=9)
    foot = b - way * 0.5
    top = foot + way * 1.32
    w.pole(k, foot, top)
    f = frame(way, (0.2, 0.2, 1))
    s = k.part("metal", "steel", fine=0.0088, slack=0.0014)
    s.plate(top, [(-0.02, 0.02), (0.1, 0.075), (0.25, 0.085), (0.4, 0.03), (0.52, -0.09), (0.36, -0.03), (0.22, 0.012), (0.08, 0.0), (-0.02, -0.035)], 0.024, up=way, front=f[2], bevel=0.5, r=0.001)
    i = k.part("metal", "iron", fine=0.009)
    i.ring(top, 0.0225, 0.0225, 0.0085, 0.022, up=way)


@figure("peasant_6")
def _(k):
    """The carpenter's axe has other uses."""
    m = Man(k, 96, look=0.1, twist=-0.1, hips=(0.01, 0.69, 0))
    m.legs({R: (-0.15, 0.04, -0.4), L: (0.15, 0.03, 0.4)}, "hose").boots(tall=0.15)
    m.coat(hem=0.4, pot="smock", folds=10, deep=0.03)
    m.belt("main", tongue=False, wide=1.3).pouch(L, size=1.1)
    a, b = vec(-0.24, 0.80, 0.27), vec(0.1, 1.03, 0.3)
    way = unit(b - a)
    m.arm(R, a, pot="smock", along=way, pole=(-1, -0.3, -0.4))
    m.arm(L, b, pot="smock", along=way, pole=(1, -0.8, 0))
    m.face("stubble", hat=False, hair="short", brow=0.6).hat("feltcap", pot="main", second="dark")
    w.axe(k, a - way * 0.14, way, (0, 0.2, 1), 0.74, big=1.15)


# ---------------------------------------------------------------- dogs and horses

@figure("dog_1", 384, 0.5, rocks=1, tufts=2)
def _(k):
    dog(k, 1, "snarl")


@figure("dog_2", 384, 0.5, rocks=1, tufts=3)
def _(k):
    dog(k, 2, "stand")


SEAT = {R: (-0.285, 0.13, -0.15, 0.46), L: (0.285, 0.13, 0.15, 0.46)}


@figure("horse_1", 512, 0.72, tufts=4)
def _(k):
    Horse(k, 3, step=2, toss=0.5).bridle(hand=(0, 1.02, 0.18)).saddle().stirrups(SEAT)


@figure("mounted_knight_1", 768, 0.76, tufts=4)
def _(k):
    """Everything he owns is on this horse."""
    h = Horse(k, 5, step=R, arch=1.0, dressed=True)
    h.caparison().saddle(cloth=None, war=True, straps=False)
    hand = vec(-0.4, 1.32, 0.16)
    with k.at((0, 0, -0.06)):
        m = Man(k, 121, look=0.0, hips=(0, 1.14, 0), lean=0.03, big=1.08, head=1.08)
        m.legs(SEAT, "steel", "metal", RINGS, thick=1.05, crease=0).boots("steel", tall=0.05, cuff=False).poleyns()
        m.coat(hem=0.95, second="trim", folds=10, deep=0.026, flare=(0.25, 0.24), arms=(0.21, 0.3, 0.3), style="arms", weight=1.05, band=0.03, over=0.01)
        m.belt(wide=1.2)
        m.arm(R, hand, along=(-0.16, 0.86, 0.5), glove="steel", **MAILED)
        m.arm(L, (0.3, 1.32, 0.22), along=(0.2, 1, 0.1), glove="steel", **MAILED)
        m.pauldrons()
        m.hat("greathelm", crest="beast")
        w.shield(k, (0.34, 1.29, 0.3), (0.6, 0.05, 1), size=1.0)
        way = unit(vec(-0.16, 0.86, 0.5))
        p = k.part("wood", "trim", "main", fine=0.0105)
        a, b = hand - way * 0.42, hand + way * 1.0
        p.rod(a, b, 0.04, 0.024)
        for i in range(9):      # painted in a spiral, as at a fair
            c = a + (b - a) * (0.36 + i * 0.075)
            f = frame(way)
            p.box(c, (0.12, 0.034, 0.12), r=0, up=unit(way + f[0] * 0.75), op=TINT, second=1.0, k=0.003)
        s = k.part("metal", "steel", fine=0.0095)
        s.drum(hand + way * 0.075, hand + way * 0.15, 0.098, 0.04, r=0.008)
        s.rod(b - way * 0.02, b + way * 0.13, 0.03, 0.004)
        n = k.part("cloth", "main", "trim", fine=0.0105)
        n.tex = WOOL
        q = hand + way * 0.78
        n.plate(q + vec(0, -0.09, -0.17), [(-0.17, 0.1), (0.2, 0.09), (0.05, 0.02), (0.22, -0.06), (0.03, -0.075), (-0.17, -0.09)], 0.014, up=unit(vec(0, 0.8, 0.45)), front=(1, 0, 0), bow=1.6)
        n.box(q + vec(0, -0.05, -0.17), (0.3, 0.05, 0.7), r=0, up=unit(vec(0, 0.8, 0.45)), op=TINT, second=1.0, k=0.003)


@figure("mounted_squire_1", 768, 0.74, tufts=4)
def _(k):
    h = Horse(k, 7, step=R)
    h.bridle(hand=(0.12, 1.24, 0.24)).saddle().stirrups(SEAT)
    hand = vec(-0.37, 1.46, 0.16)
    way = unit(vec(-0.1, 1, 0.3))
    with k.at((0, 0, -0.06)):
        m = Man(k, 122, look=-0.1, hips=(0, 1.13, 0), lean=0.05, big=1.03)
        m.legs(SEAT, "steel", "metal", RINGS, crease=0).boots("steel", tall=0.05, cuff=False).poleyns()
        m.coat(hem=0.95, second="trim", folds=10, deep=0.024, flare=(0.24, 0.23), arms=(0.21, 0.29, 0.29), style="arms", weight=1.05, band=0.03, over=0.01)
        m.belt(wide=1.2).scabbard(L, 0.5)
        m.arm(R, hand, along=way, glove="steel", **MAILED)
        m.arm(L, (0.27, 1.3, 0.26), along=(0.1, 1, 0.1), glove="steel", **MAILED)
        m.mantle("steel", hem=0.06, tex=RINGS, style="metal", deep=0.006)
        m.face("none", brow=0.6).hat("bascinet", visor="up")
        w.sword(k, hand, way, front=(1, 0, 0.2), length=0.68)
        w.shield(k, (0.33, 1.28, 0.32), (0.7, 0.05, 1), size=0.95)
