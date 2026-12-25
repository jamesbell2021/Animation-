"""Horses, their harness, and the dogs."""
import math
import random
import numpy as np
from kit import vec, unit, frame, turn
from body import UP, R, L, RINGS, STRANDS, WOOL, PLANK, BEATEN, WORN, reach
from solid import ADD, CUT, KEEP, TINT, HAIR, CLOTH, HIDE, DENT, GRAIN, MAIL

COAT = (HIDE, 0.0022, 0.06)


class Horse:
    """Stands on y = 0 facing +Z, about 1.05 at the withers. step: which forefoot is off the ground."""

    def __init__(self, k, seed, step=R, arch=0.0, toss=0.0, dressed=False):
        self.k, rng = k, random.Random(seed)
        self.rng, self.step = rng, step
        p = k.part("hide", "hide", "mane", fine=0.0125, weight=0.9, slack=0.0036)
        p.tex = COAT
        self.body = p
        p.ball((0, 0.80, 0.1), (0.185, 0.21, 0.31))
        p.ball((0, 0.765, -0.12), (0.183, 0.185, 0.28), k=0.08)
        p.ball((0, 0.845, -0.36), (0.182, 0.195, 0.215), k=0.08)
        for s in (R, L):
            p.ball((s * 0.09, 0.79, 0.34), (0.082, 0.19, 0.125), front=(0, 0.35, 1), k=0.05)       # shoulder
            p.ball((s * 0.055, 0.775, 0.445), (0.062, 0.1, 0.06), k=0.04)                            # breast
            p.ball((s * 0.098, 0.74, -0.4), (0.082, 0.18, 0.15), k=0.05)                             # quarter
        p.ball((0, 0.985, 0.16), (0.055, 0.06, 0.15), k=0.08)
        # neck and head
        self.poll = poll = vec(0, 1.36 + arch * 0.03, 0.66 + toss * 0.05)
        crest = vec(0, 1.02, 0.26)
        side = (1, 0, 0)
        p.rod((0, 0.90, 0.32), poll + vec(0, -0.075, -0.02), 0.168, 0.092, flat=0.62, front=side, k=0.08)
        p.rod(crest, poll + vec(0, -0.01, -0.03), 0.09, 0.062, flat=0.55, front=side, k=0.06)
        way = unit(vec(0, -0.24 + toss * 0.18, 0.27))
        nose = poll + way * 0.36
        self.nose, self.way = nose, way
        up = unit(np.cross(way, side))
        up = up if up[1] > 0 else -up
        self.up = up
        q = lambda a, b, c=0.0: poll + way * a + up * b + vec(c, 0, 0)
        p.rod(q(0.02, -0.02), q(0.33, -0.005), 0.088, 0.055, flat=0.78, front=side, k=0.04)
        for s in (R, L):
            p.ball(q(0.07, -0.05, s * 0.04), (0.042, 0.085, 0.07), up=way, front=up, k=0.025)       # jaw
            p.ball(q(0.115, 0.036, s * 0.052), (0.02, 0.03, 0.022), up=way, front=up, k=0.02)     # brow bone
            p.bend(q(0.17, 0.0, s * 0.054), q(0.24, 0.004, s * 0.058), q(0.31, 0.0, s * 0.044), 0.011, 0.006, k=0.02)
            p.ball(q(0.355, 0.012, s * 0.036), (0.02, 0.026, 0.02), up=way, front=up, k=0.012)
            p.ball(q(0.368, 0.014, s * 0.046), (0.009, 0.014, 0.012), up=way, front=up, op=CUT, k=0.006, second=1.0)
        p.ball(q(0.345, -0.012), (0.049, 0.045, 0.05), up=way, front=up, k=0.02, second=0.45)
        p.bend(q(0.4, -0.022, -0.05), q(0.41, -0.022, 0), q(0.33, -0.03, 0.05), 0.0055, op=CUT, k=0.008, second=1.0)
        for s in (R, L):        # ears
            a = q(-0.035, 0.045, s * 0.042)
            p.bend(a, a + vec(s * 0.026, 0.065, 0.012), a + vec(s * 0.012, 0.125, 0.03), 0.024, 0.005, k=0.012)
            p.bend(a + vec(s * 0.006, 0.025, 0.02), a + vec(s * 0.03, 0.065, 0.03), a + vec(s * 0.014, 0.1, 0.035), 0.0095, 0.004, op=CUT, k=0.006, second=0.8)
        e = k.part("eye", "black", "white", fine=0.007, weight=1.6)
        for s in (R, L):
            c = q(0.122, 0.022, s * 0.058)
            e.ball(c, 0.017)
            e.ball(c + vec(s * 0.012, 0.009, 0.008), 0.006, op=TINT, second=1.0, k=0.002)
        # legs
        self.hooves = []
        for s in (R, L):
            if s == step:
                self._leg(p, vec(s * 0.1, 0.70, 0.36), vec(s * 0.1, 0.50, 0.56), vec(s * 0.1, 0.30, 0.44), vec(s * 0.1, 0.205, 0.475), 1)
            elif step == 2:
                self._leg(p, vec(s * 0.1, 0.70, 0.36), vec(s * 0.095, 0.40, 0.36 + s * 0.05), vec(s * 0.095, 0.135, 0.34 + s * 0.06), vec(s * 0.095, 0.05, 0.38 + s * 0.06), 1)
            else:
                self._leg(p, vec(s * 0.1, 0.70, 0.36), vec(s * 0.095, 0.40, 0.375), vec(s * 0.095, 0.135, 0.35), vec(s * 0.095, 0.05, 0.39), 1)
            z = 0.06 * s * (1 if step != L else -1)
            self._leg(p, vec(s * 0.11, 0.66, -0.34), vec(s * 0.105, 0.395, -0.55 + z), vec(s * 0.1, 0.135, -0.50 + z), vec(s * 0.1, 0.05, -0.455 + z), -1)
        h = k.part("leather", "black", "hide", fine=0.011)
        for c, d in self.hooves:
            h.drum(c - d * 0.052, c + d * 0.03, 0.066, 0.049, r=0.006, flat=1.1)
        m = k.part("hair", "mane", fine=0.0105, slack=0.0045)
        m.tex = (HAIR, 0.007, 0.02)
        if not dressed:
            for i in range(9):      # the mane falls to one side
                t = i / 8
                a = crest * (1 - t) + (poll + vec(0, 0.045, -0.055)) * t + vec(0, 0.045, 0)
                out = vec(0.1 + 0.02 * rng.random(), -0.02, -0.01)
                m.bend(a, a + out * 1.05 + vec(0, 0.02, 0), a + vec(0.115, -0.2 + 0.06 * t + rng.uniform(-0.02, 0.02), -0.03 + rng.uniform(-0.02, 0.02)), 0.036, 0.009, k=0.012)
        for i in range(3):
            m.bend(poll + vec(0.012 * (i - 1), 0.05, -0.02), poll + vec(0.02 * (i - 1), 0.07, 0.07), poll + vec(0.022 * (i - 1), -0.045, 0.125), 0.02, 0.006, k=0.012)
        dock = vec(0, 0.96, -0.55)
        for i in range(6):
            x = (i - 2.5) * 0.018
            m.bend(dock + vec(x * 0.4, 0, 0), dock + vec(x * 1.2, 0.07, -0.2 - 0.02 * (i % 2)), dock + vec(x * 2.6, -0.52 + 0.06 * rng.random(), -0.14 - 0.04 * (i % 3)), 0.036, 0.01, k=0.014)

    def _leg(self, p, top, knee, fet, hoof, kind):
        front = (0, 0, 1)
        p.rod(top, knee, 0.092 if kind > 0 else 0.108, 0.046 if kind > 0 else 0.05, k=0.05)
        p.ball(knee, (0.043, 0.056, 0.05), k=0.02)
        if kind < 0:
            p.ball(knee + vec(0, 0.03, -0.035), (0.026, 0.05, 0.03), k=0.025)
        p.rod(knee, fet, 0.041, 0.033, k=0.02)
        p.rod(knee * 0.8 + fet * 0.2 - vec(0, 0, 0.018), fet - vec(0, -0.01, 0.018), 0.018, 0.017, k=0.015)
        p.ball(fet, (0.041, 0.042, 0.045), k=0.015)
        p.rod(fet, hoof, 0.036, 0.045, k=0.015)
        for i in range(5):      # feather round the fetlock
            g = 1.7 + i * 0.72
            o = vec(math.sin(g), 0, math.cos(g))
            p.bend(fet + o * 0.03, fet + o * 0.058 + vec(0, -0.01, 0), fet + o * 0.058 + vec(0, -0.075, 0), 0.017, 0.006, k=0.01, second=0.35)
        d = unit(fet - hoof)
        d = unit(d * 0.35 + UP * 0.65) if hoof[1] < 0.1 else d
        self.hooves.append((hoof, d))

    def bridle(self, pot="leather", metal="brass", hand=None):
        k, q = self.k, lambda a, b, c=0.0: self.poll + self.way * a + self.up * b + vec(c, 0, 0)
        p = k.part("leather", pot, fine=0.0095, weight=1.1)
        p.ring(q(0.245, -0.008), 0.071, 0.077, 0.0085, 0.006, up=self.way, front=self.up)
        p.ring(q(0.045, 0.0), 0.082, 0.1, 0.0085, 0.006, up=unit(self.way + self.up * 0.25), front=self.up)
        for s in (R, L):
            p.bend(q(-0.01, 0.06, s * 0.05), q(0.1, -0.01, s * 0.1), q(0.3, -0.03, s * 0.058), 0.0085, k=0.002)
        m = k.part("metal", metal, fine=0.0085)
        for s in (R, L):
            m.ring(q(0.315, -0.03, s * 0.06), 0.02, 0.02, 0.006, up=(1, 0, 0))
            m.ball(q(0.045, 0.045, s * 0.075), 0.014, k=0.002)
        if hand is not None:
            for s in (R, L):
                p.bend(q(0.315, -0.045, s * 0.066), vec(s * 0.16, 1.0, 0.62), np.asarray(hand) + vec(s * 0.02, -0.02, 0.02), 0.0088, k=0.002)
        return self

    def saddle(self, cloth="main", trim="trim", war=False, straps=True, arms=False):
        k = self.k
        if cloth:
            c = k.part("cloth", cloth, trim, fine=0.0115, arms=(vec(0, 0.72, -0.12), (0, 0, 1), UP, 0.36, 0.36) if arms else None)
            c.tex = WOOL
            c.loft([(-0.36, 0.215, 0.27, 0, 0, 0.006), (-0.1, 0.222, 0.26, 0, 0, 0.002), (0.05, 0.17, 0.25), (0.115, 0.075, 0.24)], at=(0, 0.945, -0.1), box=3.2, folds=6, r=0.012)
            c.box((0, 0.60, -0.1), (0.9, 0.075, 0.9), r=0, op=TINT, second=1.0, k=0.003)
            for z in (0.16, -0.36):
                c.box((0, 0.7, z), (0.9, 0.6, 0.075), r=0, op=TINT, second=1.0, k=0.003)
        s = k.part("leather", "leather", "boots", fine=0.0105)
        s.tex = WORN
        s.box((0, 1.055, -0.08), (0.25, 0.075, 0.36), r=0.035, taper=(0.7, 0.95))
        for a, b, h in ((0.09, 0.125, 1.21 if war else 1.17), (-0.25, -0.31, 1.24 if war else 1.18)):
            s.bend((-0.125, 1.03, a), (0, h * 2 - 1.05, b), (0.125, 1.03, a), 0.024, k=0.03)
            s.ball((0, (1.06 + h) / 2, (a + b) / 2), (0.085, 0.07, 0.022), k=0.03)
        if straps:
            t = k.part("leather", "leather", "brass", fine=0.0105)
            for q in (R, L):
                t.bend((q * 0.17, 0.96, 0.12), (q * 0.27, 0.9, 0.4), (0, 0.83, 0.515), 0.0135, flat=1.0, k=0.002)
                t.bend((q * 0.14, 0.99, -0.27), (q * 0.24, 0.96, -0.48), (0, 0.93, -0.575), 0.0125, k=0.002)
                for i in range(3):
                    t.ball((q * (0.05 + 0.055 * i), 0.838 + 0.012 * i, 0.508 - 0.022 * i * i), 0.0145, k=0.002, second=1.0)
        return self

    def stirrups(self, feet):
        k = self.k
        p = k.part("leather", "leather", fine=0.0105)
        m = k.part("metal", "iron", fine=0.0085)
        for s, (x, z, _, y) in feet.items():
            p.bend((s * 0.13, 1.06, -0.06), (s * 0.27, 0.9, 0.0), (x, y + 0.13, z + 0.045), 0.0115)
            m.ring((x, y + 0.055, z + 0.05), 0.066, 0.078, 0.0088, up=(0, 0, 1), front=UP)
            m.box((x, y - 0.014, z + 0.05), (0.12, 0.018, 0.06), r=0.006, k=0.004)
        return self

    def caparison(self):
        """The knight's horse wears his arms down to the fetlocks."""
        k, rng = self.k, self.rng
        for z, rz, rx, tag in ((-0.36, 0.315, 0.262, -1), (0.3, 0.29, 0.25, 1)):
            c = k.part("arms", "main", "main", fine=0.0125, weight=1.1, slack=0.004, arms=(vec(0, 0.66, z + 0.02 * tag), (0, 0, 1), UP, 0.42, 0.42))
            c.tex = WOOL
            low = 0.27
            c.loft([(low, rx * 1.18, rz * 1.12, 0, 0.0, 0.026), (0.5, rx * 1.05, rz * 1.04, 0, 0, 0.018), (0.78, rx * 0.93, rz * 0.96, 0, 0, 0.006), (0.95, rx * 0.72, rz * 0.86, 0, 0, 0.002), (1.035 if tag < 0 else 1.05, rx * 0.36, rz * 0.62, 0, 0)],
                   at=(0, 0, z), folds=12, phase=rng.random() * 6, box=2.4, r=0.014)
            if tag > 0 and self.step in (R, L):
                c.ball((self.step * 0.1, 0.49, 0.55), (0.095, 0.12, 0.09), k=0.07)      # the knee he is lifting
                c.rod((self.step * 0.1, 0.49, 0.55), (self.step * 0.1, 0.3, 0.56), 0.09, 0.1, k=0.07)
            c.box((0, low + 0.0, z), (0.9, 0.085, 1.2), r=0, op=TINT, second=1.0, k=0.003)
            # The arms are painted from the side, so they would smear across his chest and rump: plain cloth there.
            c.box((0, 0.6, z + tag * (rz * 0.72 + 0.5)), (1.0, 1.4, 1.0), r=0, op=TINT, second=1.0, k=0.003)
            c.box((0, low - 0.05, z), (rx * 1.96, 0.25, rz * 1.9), r=0.02, op=CUT, k=0.01, second=0.0)
        n = k.part("cloth", "main", "trim", fine=0.0115)      # over the neck
        n.tex = WOOL
        way = unit(self.poll + vec(0, -0.07, -0.02) - vec(0, 0.9, 0.32))
        n.loft([(-0.03, 0.135, 0.205, 0, 0, 0.008), (0.2, 0.108, 0.158, 0, 0, 0.007), (0.36, 0.09, 0.128, 0, 0, 0.005), (0.445, 0.082, 0.112)], at=(0, 0.9, 0.32), up=way, front=(0, 0, 1), folds=9, phase=1.0, r=0.012)
        n.ring(vec(0, 0.9, 0.32) + way * 0.44, 0.084, 0.114, 0.013, up=way, front=(0, 0, 1), k=0.006, second=1.0)
        q = lambda a, b, c=0.0: self.poll + self.way * a + self.up * b + vec(c, 0, 0)
        m = k.part("metal", "steel", "brass", fine=0.0095, weight=1.3)      # plate for the face
        m.tex = BEATEN
        m.rod(q(0.0, 0.012), q(0.31, 0.012), 0.099, 0.063, flat=0.8, front=(1, 0, 0))
        m.box(q(0.15, -0.105), (0.5, 0.7, 0.2), r=0, up=self.way, front=self.up, op=CUT, k=0.006)
        for s in (R, L):
            m.ball(q(0.122, 0.022, s * 0.085), (0.04, 0.036, 0.03), up=self.way, front=self.up, op=CUT, k=0.006)
            m.ball(q(-0.03, 0.06, s * 0.055), (0.04, 0.05, 0.05), op=CUT, k=0.006)
        m.bend(q(0.03, 0.085), q(0.16, 0.1), q(0.33, 0.066), 0.0095, k=0.01, second=1.0)
        m.ball(q(0.07, 0.092), (0.032, 0.032, 0.014), up=self.way, front=self.up, k=0.004, second=1.0)
        m.rod(q(0.07, 0.092), q(0.055, 0.19), 0.013, 0.002, k=0.006, second=1.0)
        return self


def dog(k, seed, pose="snarl"):
    rng = random.Random(seed)
    p = k.part("hide", "hide", "white", fine=0.0092, weight=1.2, slack=0.0026)
    p.tex = (HIDE, 0.0022, 0.035)
    low = pose != "stand"
    hurt = pose == "hurt"
    hip, sh = vec(0, 0.45, -0.27), vec(0, 0.43 if low else 0.475, 0.17)
    p.ball(sh + vec(0, -0.01, -0.02), (0.105, 0.135, 0.145))
    p.ball(sh + vec(0, -0.075, 0.045), (0.07, 0.08, 0.09), k=0.04, second=0.0)
    p.rod(sh + vec(0, 0.015, -0.03), hip, 0.105, 0.078, k=0.05)
    p.ball((sh + hip) / 2 + vec(0, 0.045, 0.02), (0.075, 0.045, 0.16), k=0.05)
    p.ball(hip, (0.088, 0.1, 0.105), k=0.05)
    legs = [(R, sh, vec(-0.1, 0.0, 0.30), 1), (L, sh, vec(0.09, 0.0, 0.12), 1), (R, hip, vec(-0.1, 0.0, -0.33), -1), (L, hip, vec(0.1, 0.0, -0.2), -1)]
    if hurt:
        legs[0] = (R, sh, vec(-0.1, 0.17, 0.27), 1)
    for s, top, foot, kind in legs:
        a = top + vec(s * 0.075, -0.03, 0.0)
        ank = foot + vec(0, 0.085, -0.012 if kind > 0 else -0.05)
        if kind > 0:
            j, _ = reach(a, ank, 0.19, 0.185, (0, 0, -1))
            p.rod(a, j, 0.06, 0.037, k=0.03)
            p.rod(j, ank, 0.034, 0.025, k=0.015)
        else:
            j, _ = reach(a, ank, 0.19, 0.19, (0, 0, 1))
            p.rod(a, j, 0.078, 0.042, k=0.035)
            p.rod(j, ank, 0.036, 0.022, k=0.015)
        p.rod(ank, foot + vec(0, 0.03, 0), 0.025, 0.026, k=0.012)
        p.ball(foot + vec(0, 0.022, 0.03), (0.034, 0.024, 0.044), k=0.012)
        for t in (-1, 0, 1):
            p.ball(foot + vec(t * 0.018, 0.02, 0.066 - abs(t) * 0.008), (0.012, 0.016, 0.016), k=0.004)
    head = vec(0, 0.52, 0.45) if hurt else vec(0, 0.60, 0.44) if low else vec(0, 0.74, 0.37)
    yaw = turn(UP, 0.12) @ turn((1, 0, 0), 0.35 if hurt else 0.1 if low else -0.05)
    p.rod(sh + vec(0, 0.045, 0.04), head + vec(0, -0.02, -0.04), 0.1, 0.075, k=0.05)
    with k.at(head, yaw):
        p.place = k.place
        p.ball((0, 0, 0), (0.079, 0.07, 0.08), k=0.03)
        p.rod((0, 0.0, 0.045), (0, -0.008, 0.155), 0.045, 0.034, flat=0.9, front=(0, 1, 0), k=0.025)
        for s in (R, L):
            p.ball((s * 0.045, -0.012, 0.035), (0.032, 0.036, 0.04), k=0.02)
            p.ball((s * 0.033, 0.034, 0.058), (0.02, 0.014, 0.018), k=0.014)
            p.ball((s * 0.026, -0.022, 0.12), (0.02, 0.022, 0.034), k=0.012)
            if pose == "snarl":
                p.bend((s * 0.052, 0.045, -0.015), (s * 0.09, 0.075, -0.055), (s * 0.095, 0.03, -0.11), 0.024, 0.008, flat=1.0, k=0.01, second=0.0)
            else:
                p.bend((s * 0.052, 0.045, -0.01), (s * 0.08, 0.11, 0.0), (s * 0.115, 0.055, 0.03), 0.024, 0.009, k=0.01)
        d = 0.045 if low and not hurt else 0.018
        p.rod((0, -0.045, 0.03), (0, -0.052 - d, 0.125), 0.034, 0.02, k=0.012)      # lower jaw
        p.bend((-0.034, -0.035 - d * 0.4, 0.15), (0, -0.036 - d * 0.45, 0.11), (0.034, -0.035 - d * 0.4, 0.15), 0.004 + d * 0.22, op=CUT, k=0.006, second=0.0)
        g = k.part("skin", "flush")
        g.ball((0, -0.045 - d * 0.55, 0.105), (0.02, 0.007, 0.05), up=(0, 1, 0.3))
        n = k.part("eye", "black", "trim", fine=0.0065, weight=1.7)
        n.ball((0, 0.012, 0.184), (0.021, 0.016, 0.015))
        for s in (R, L):
            n.ball((s * 0.037, 0.022, 0.066), 0.0135)
            n.ball((s * 0.041, 0.027, 0.077), 0.005, op=TINT, second=1.0, k=0.002)
        t = k.part("enamel", "white", fine=0.006)
        for s in (R, L):
            t.rod((s * 0.019, -0.026, 0.165), (s * 0.018, -0.056, 0.163), 0.0085, 0.002)
            t.rod((s * 0.0155, -0.058 - d * 0.9, 0.134), (s * 0.016, -0.03 - d * 0.75, 0.142), 0.0078, 0.002)
            for i in range(3):
                t.rod((s * 0.026, -0.03, 0.14 - i * 0.017), (s * 0.026, -0.043, 0.14 - i * 0.017), 0.0062, 0.002)
    p.place = k.place
    tail = hip + vec(0, 0.055, -0.085)
    p.bend(tail, tail + (vec(0, 0.02, -0.12) if hurt else vec(0, 0.02, -0.15) if low else vec(0, 0.12, -0.14)), tail + (vec(0.02, -0.2, -0.06) if hurt else vec(0.05, 0.1, -0.28) if low else vec(0.03, 0.27, -0.09)), 0.027, 0.007, k=0.02)
    # a spiked collar in the side's colour
    way = unit(head - sh - vec(0, 0.045, 0.04))
    c = sh + vec(0, 0.045, 0.04) + (head - sh - vec(0, 0.045, 0.04)) * 0.5
    b = k.part("leather", "main", fine=0.009)
    b.ring(c, 0.096, 0.096, 0.011, 0.014, up=way)
    m = k.part("metal", "steel", fine=0.0075)
    f = frame(way)
    for i in range(9):
        g = i / 9 * 6.283
        o = f[0] * math.sin(g) + f[2] * math.cos(g)
        m.rod(c + o * 0.1, c + o * 0.137, 0.0105, 0.002)
