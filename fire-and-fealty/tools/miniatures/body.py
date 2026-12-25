"""Heroic scale: big heads, big hands, thick wrists and deep folds, so that a face reads from across the table.

Figures face +Z and stand on y = 0, about 1.45 tall. Their right hand is on -X.
"""
import math
import random
import numpy as np
from kit import vec, unit, frame, turn, Place
from solid import ADD, CUT, KEEP, TINT, MAIL, QUILT, HAIR, CLOTH, HIDE, GRAIN, SAND, DENT, WEAVE

RINGS = (MAIL, 0.0055, 0.034)
STRANDS = (HAIR, 0.0065, 0.017)
WOOL = (CLOTH, 0.004, 1.0)
PADDED = (QUILT, 0.0075, 0.05)
PLANK = (GRAIN, 0.0022, 0.012)
BEATEN = (DENT, 0.0012, 0.05)
WORN = (CLOTH, 0.003, 0.6)

UP = vec(0, 1, 0)
R, L = -1, 1        # the figure's own right and left


def reach(a, c, l1, l2, pole):
    """Where the elbow or the knee goes."""
    d = c - a
    n = np.linalg.norm(d)
    far = min(n, (l1 + l2) * 0.995)
    d = d / n
    x = (l1 * l1 - l2 * l2 + far * far) / (2 * far)
    h = math.sqrt(max(0.0, l1 * l1 - x * x))
    p = np.asarray(pole, float)
    p = unit(p - d * p.dot(d))
    return a + d * x + p * h, a + d * far


def creases(p, a, b, ra, rb, n, rng, deep=1.0, around=None, flat=1.0):
    """Ridges where cloth bunches on a limb: arcs that run part of the way round and a little along."""
    ax = frame(b - a)
    for i in range(n):
        t = (i + 0.5 + rng.uniform(-0.3, 0.3)) / n
        c, r = a + (b - a) * t, ra + (rb - ra) * t
        mid = rng.uniform(0, 2 * math.pi) if around is None else around + rng.uniform(-0.7, 0.7)
        wide, slant = rng.uniform(0.7, 1.25), rng.uniform(-0.05, 0.05)
        at = lambda g, s, o: c + (ax[0] * math.sin(g) + ax[2] * math.cos(g) * flat) * r * s + ax[1] * o
        thick = 0.0125 * deep * rng.uniform(0.75, 1.2)
        p.bend(at(mid - wide, 0.94, -slant), at(mid, 1.42 / max(0.72, math.cos(wide * 0.62)) * 0.78, 0), at(mid + wide, 0.94, slant), thick, thick * 0.6, k=0.02)


class Man:
    """The pose first, then each layer of dress over it."""

    def __init__(self, kit, seed, hips=(0, 0.69, 0), lean=0.0, sway=0.0, twist=0.0, hip_turn=0.0, look=0.0, nod=0.0, tilt=0.0, big=1.0, head=1.12):
        self.kit, self.rng = kit, random.Random(seed)
        self.hips = vec(*hips)
        self.hip = turn(UP, hip_turn)
        self.back = turn(UP, twist) @ turn((1, 0, 0), lean) @ turn((0, 0, 1), sway)
        self.big = big
        self.chest = Place(self.hips, self.back)
        self.head = Place(self.chest((0, 0.555 * (0.96 + 0.04 * big), 0.022)), turn(UP, twist + look) @ turn((1, 0, 0), nod + lean * 0.4) @ turn((0, 0, 1), tilt), head)
        self.shoulder = {s: self.chest((s * 0.19 * big, 0.33, 0.0)) for s in (R, L)}
        self.wrist, self.thigh, self.feet = {}, {}, {}

    # -------------------------------------------------------- legs

    def legs(self, feet, pot="hose", style="cloth", tex=WOOL, second=None, thick=1.0, crease=1.0):
        """feet: {side: (x, z, which way it points)}"""
        k, rng = self.kit, self.rng
        self.feet = {}
        p = k.part(style, pot, second)
        p.tex = tex
        for s, (x, z, yaw, *lift) in feet.items():
            y = lift[0] if lift else 0.0
            way = turn(UP, yaw) @ vec(0, 0, 1)
            ankle = vec(x, y + 0.085, z)
            hip = self.hips + self.hip @ vec(s * 0.082, -0.02, 0)
            knee, ankle = reach(hip, ankle, 0.325, 0.30, way + self.hip @ vec(s * 0.12, 0, 0.5))
            self.feet[s] = (ankle, knee, way, yaw)
            self.thigh[s] = (hip, 0.092 * thick, 0.066 * thick)
            p.rod(hip, knee, 0.092 * thick, 0.065 * thick, k=0.03)
            p.ball(knee + way * 0.014, (0.056 * thick, 0.062, 0.055 * thick), front=way, k=0.03)
            p.rod(knee, ankle, 0.06 * thick, 0.042 * thick, k=0.02)
            calf = knee + (ankle - knee) * 0.33 - way * 0.022
            p.ball(calf, (0.054 * thick, 0.095, 0.052 * thick), front=way, up=knee - ankle, k=0.04)
            if crease:
                creases(p, hip * 0.35 + knee * 0.65, knee, 0.072 * thick, 0.064 * thick, 3, rng, crease)
                creases(p, knee, ankle, 0.058 * thick, 0.044 * thick, 4, rng, 0.8 * crease)
        return self

    def boots(self, pot="boots", tall=0.17, cuff=True, toe=1.0, strap=False, second=None):
        k, rng = self.kit, self.rng
        for s, (ankle, knee, way, yaw) in self.feet.items():
            p = k.part("leather", pot, second or pot)
            p.tex = WORN
            up = unit(knee - ankle)
            f = Place(ankle - vec(0, 0.085, 0), turn(UP, yaw))
            with k.at(f.at, f.basis):
                p.place = k.place
                p.rod((0, 0.05, -0.035), (0, 0.047, 0.05), 0.047, 0.045, k=0.03)
                p.ball((0, 0.04, 0.1), (0.05, 0.036, 0.075), k=0.04)
                p.rod((0, 0.036, 0.12), (0, 0.03, 0.12 + 0.065 * toe), 0.03, 0.012, k=0.03)
                p.ball((0, 0.09, 0.02), (0.042, 0.04, 0.05), k=0.03)
                p.bend((-0.045, 0.06, 0.045), (0, 0.105, 0.075), (0.045, 0.06, 0.045), 0.009, k=0.012)
                p.bend((-0.046, 0.075, 0.01), (0, 0.13, 0.05), (0.046, 0.075, 0.01), 0.009, k=0.012)
                p.box((0, -0.03, 0.05), (0.4, 0.06, 0.5), r=0.0, op=CUT, k=0.004)
                sole = k.part("leather", "black")
                sole.loft([(0.0, 0.05, 0.13, 0, 0.045), (0.014, 0.052, 0.134, 0, 0.045)], box=2.6)
            q = lambda t: ankle + up * t
            p.place = k.place
            p.rod(q(0.0), q(tall), 0.05, 0.063, k=0.03)
            creases(p, q(0.0), q(tall), 0.05, 0.06, 4, rng, 0.8)
            if cuff:
                c = k.part("leather", pot, second or pot)
                c.tex = WORN
                c.loft([(0.0, 0.072, 0.074, 0, 0, 0.004), (0.03, 0.07, 0.072, 0, 0, 0.002), (0.052, 0.066, 0.068)], at=q(tall - 0.03), up=up, front=way, folds=5, phase=rng.random() * 6, r=0.01)
            if strap:
                b = k.part("leather", "leather")
                b.ring(q(tall * 0.45), 0.06, 0.06, 0.008, 0.008, up=up)
        return self

    def poleyns(self, pot="steel"):
        """Plate over the knees and shins."""
        k = self.kit
        self.thigh = {s: (hip, r, 0.084) for s, (hip, r, _) in self.thigh.items()}
        for s, (ankle, knee, way, yaw) in self.feet.items():
            p = k.part("metal", pot, "brass", fine=0.009)
            p.tex = BEATEN
            p.ball(knee + way * 0.026, (0.068, 0.07, 0.062), front=way, k=0.01)
            for s2 in (-1, 1):
                p.ball(knee + np.cross(UP, way) * 0.066 * s2, (0.018, 0.045, 0.045), front=way, k=0.012)
            p.ring(knee + way * 0.012 - vec(0, 0.055, 0), 0.06, 0.066, 0.009, front=way, k=0.004)
            p.ring(knee + way * 0.012 + vec(0, 0.055, 0), 0.066, 0.07, 0.009, front=way, k=0.004)
        return self

    # -------------------------------------------------------- body

    def coat(self, hem=0.40, flare=(0.235, 0.205), pot="main", style="cloth", tex=WOOL, second=None, folds=10, deep=0.03, arms=None, weight=1.0,
             band=0.0, split=False, crease=1.0, belly=1.0, high=0.42, waist=1.0, over=0.0, bust=0.0):
        """Everything from the collar to the hem: tunic, gambeson, surcoat or hauberk."""
        k, rng, b = self.kit, self.rng, self.big
        a = None
        if arms:
            a = (self.chest((0, arms[0], 0)), self.back[:, 0], self.back[:, 1], arms[1], arms[2])
        p = k.part(style, pot, second, arms=a, weight=weight)
        p.tex = tex
        w = waist
        with k.at(self.hips, self.back):
            p.place = k.place
            o = over
            p.loft([(-0.05, 0.15 * w + o, 0.122 * w * belly + o), (0.075, 0.143 * w + o, 0.114 * w * belly + o, 0, 0.006), (0.2, 0.18 * b + o, 0.143 + o, 0, 0.012), (0.3, 0.2 * b + o, 0.138 + o, 0, 0.004), (0.37, 0.16 * b + o, 0.112 + o, 0, -0.004), (high, 0.09 + o, 0.082 + o, 0, 0.0)], r=0.02)
            if bust:
                for s in (R, L):
                    p.ball((s * 0.066, 0.232, 0.108 + o), (0.068, 0.064, 0.05 * bust), k=0.05)
            if crease:
                # Pulled in by the belt, and drawn from the armpits.
                for i in range(int(9 * crease)):
                    g = i / 9 * 2 * math.pi + rng.uniform(-0.25, 0.25)
                    lift = rng.uniform(0.09, 0.15)
                    at = lambda y, r: vec(math.sin(g) * (0.143 + r + o) * w, y, math.cos(g) * (0.114 + r * 0.8 + o) * w * belly + 0.008)
                    p.bend(at(0.07, -0.014), at(0.07 + lift * 0.5, 0.013), at(0.07 + lift, 0.022) + vec(rng.uniform(-0.035, 0.035), 0, 0), 0.011, 0.007, k=0.035)
                for s in (R, L):
                    p.bend((s * 0.165 * b, 0.27, 0.075), (s * 0.1, 0.23, 0.14), (s * 0.03, 0.235, 0.153), 0.013, 0.004, k=0.025)
                    p.bend((s * 0.17 * b, 0.22, 0.07), (s * 0.11, 0.17, 0.135), (s * 0.05, 0.16, 0.146), 0.012, 0.004, k=0.025)
                    p.bend((s * 0.165 * b, 0.27, -0.075), (s * 0.1, 0.24, -0.13), (s * 0.02, 0.25, -0.14), 0.013, 0.004, k=0.025)
        with k.at(self.hips, self.hip):
            p.place = k.place
            drop = hem - self.hips[1]
            skirt = [(drop, flare[0], flare[1], 0, -0.005, deep), (drop * 0.5, (flare[0] + 0.16) / 2 * 1.03, (flare[1] + 0.13) / 2 * 1.03, 0, 0, deep * 0.72), (0.0, 0.158 * w + o, 0.128 * w * belly + o, 0, 0.002, deep * 0.32), (0.085, 0.143 * w + o, 0.114 * w * belly + o, 0, 0.004)]
            self.skirt = dict(rings=skirt, folds=folds, phase=rng.random() * 6)
            p.loft(r=0.012, k=0.02, **self.skirt)
        self._drape(p, hem, 0.013 + o)
        with k.at(self.hips, self.hip):
            p.place = k.place
            if band:
                p.box((0, drop + band / 2 - 0.02, 0), (0.9, band + 0.04, 0.9), r=0, op=TINT, second=1.0, k=0.003)
            if split:
                p.box((0, drop + 0.02, flare[1]), (0.028, 0.22, 0.12), r=0.006, taper=(0.1, 1), op=CUT, k=0.012)
        self.waist = w + over / 0.15
        self.belly = belly
        return p

    def _drape(self, p, hem, over):
        """Cloth lies over the thighs: without this a stride would put a leg through the skirt."""
        back, p.place = p.place, self.kit.place
        for s, (hip, r0, r1) in self.thigh.items():
            ankle, knee = self.feet[s][:2] if s in self.feet else (None, self.kneeling)
            d = knee - hip
            steep = -d[1] / np.linalg.norm(d)
            r0, r1 = r0 + over, r1 + over
            if knee[1] < hem:       # the hem falls on the thigh
                t = (hip[1] - hem + 0.03) / -d[1]
                p.rod(hip, hip + d * t, r0, r0 + (r1 - r0) * min(t, 1), k=0.035)
            elif steep > 0.72 and ankle is not None:
                p.rod(hip, knee, r0, r1, k=0.035)
                e = ankle - knee
                p.rod(knee, knee + e * min(1, (knee[1] - hem + 0.03) / -e[1]), r1, r1 * 0.95, k=0.035)
            else:       # kneeling: it slides back off the knee
                p.rod(hip, hip + d * 0.52, r0, (r0 + r1) / 2, k=0.045)
        p.box((0, hem - 0.25, 0), (1.2, 0.5, 1.2), r=0, op=CUT, k=0.004)
        p.place = back

    def belt(self, pot="leather", metal="brass", tongue=True, y=0.075, wide=1.0):
        k = self.kit
        w, z = 0.158 * self.waist, 0.13 * self.waist * self.belly
        with k.at(self.hips, self.back):
            p = k.part("leather", pot)
            p.tex = WORN
            p.ring((0, y, 0.006), w, z, 0.0095, 0.017 * wide)
            if tongue:
                p.bend((0.03, y, z + 0.016), (0.06, y - 0.03, z + 0.04), (0.052, y - 0.15, z + 0.045), 0.013, 0.011, flat=0.5, k=0.006)
            m = k.part("metal", metal, fine=0.007)
            m.ring((0, y, z + 0.017), 0.024, 0.022, 0.0062, up=(0, 0, 1))
            m.rod((0, y, z + 0.018), (0.024, y, z + 0.02), 0.0045, k=0.002)
            if tongue:
                m.ball((0.052, y - 0.152, z + 0.045), (0.013, 0.013, 0.009), k=0.002)
        return self

    def breastplate(self, pot="steel", second="brass", faulds=3, over=0.012):
        k, b = self.kit, self.big
        o = over
        with k.at(self.hips, self.back):
            p = k.part("metal", pot, second, fine=0.0095, weight=1.2)
            p.tex = BEATEN
            p.loft([(0.085, 0.15 + o, 0.122 + o, 0, 0.008), (0.16, 0.165 * b + o, 0.145 + o, 0, 0.014), (0.24, 0.178 * b + o, 0.152 + o, 0, 0.012), (0.315, 0.165 * b + o, 0.136 + o, 0, 0.004), (0.35, 0.14 * b + o, 0.118 + o, 0, 0.0)], r=0.012)
            p.bend((0, 0.09, 0.13 + o), (0, 0.2, 0.205 + o), (0, 0.33, 0.125 + o), 0.014, 0.008, k=0.045)
            for s in (R, L):
                p.ball((s * 0.215 * b, 0.32, 0.0), (0.075, 0.115, 0.115), op=CUT, k=0.006)
            p.bend((-0.1, 0.345, 0.115), (0, 0.32, 0.16), (0.1, 0.345, 0.115), 0.0085, k=0.005, second=1.0)
            p.ring((0, 0.09, 0.008), 0.152 + o, 0.124 + o, 0.008, k=0.004, second=1.0)
            for i in range(faulds):
                y = 0.055 - i * 0.045
                g = 0.012 * i
                p.loft([(y - 0.03, 0.168 + g + o, 0.14 + g + o, 0, 0.004), (y + 0.028, 0.153 + g + o, 0.125 + g + o, 0, 0.004)], r=0.006, k=0.0)
            c = k.part("leather", "leather")
            for s in (R, L):
                c.bend((s * 0.12, 0.325, 0.12 + o), (s * 0.15, 0.42, 0.0), (s * 0.12, 0.33, -0.115 - o), 0.017, flat=0.4, front=(0, 1, 0))
        self.waist = 1.0 + (over + 0.012) / 0.15
        return self

    def apron(self, pot="linen", low=0.3, style="cloth", bib=True):
        k = self.kit
        p = k.part(style, pot, fine=0.0105)
        p.tex = WOOL if style == "cloth" else WORN
        o = 0.017
        with k.at(self.hips, self.back):
            p.place = k.place
            if bib:
                p.loft([(0.07, 0.143 * self.waist + o, 0.114 * self.waist * self.belly + o, 0, 0.006), (0.2, 0.17 + o, 0.143 + o, 0, 0.012), (0.3, 0.17 + o, 0.138 + o, 0, 0.004)], r=0.006, gap=(0.62, 2 * math.pi - 0.62), shell=0.03)
        with k.at(self.hips, self.hip):
            p.place = k.place
            d = low - self.hips[1]
            # It hangs in the same folds as whatever is under it.
            p.loft([(y, rx + o, rz + o, cx, cz, *deep) for y, rx, rz, cx, cz, *deep in self.skirt["rings"]], folds=self.skirt["folds"], phase=self.skirt["phase"], r=0.008, k=0.01)
        # As the skirt is, over the thighs, and then only the front of it kept.
        self._drape(p, low, 0.013 + o)
        with k.at(self.hips, self.hip):
            p.place = k.place
            p.box((0, d, 0.31), (0.33, 1.4, 0.6), r=0.02, op=KEEP, k=0.006, taper=(1.12, 1.0))
        return self

    def pauldrons(self, pot="steel", second="brass"):
        k = self.kit
        for s in (R, L):
            p = k.part("metal", pot, second, fine=0.0095)
            p.tex = BEATEN
            c = self.shoulder[s]
            f = Place(c, self.back)
            for i in range(3):
                at = f((s * (0.012 + i * 0.012), 0.012 - i * 0.034, 0))
                p.ball(at, (0.094 - i * 0.005, 0.078, 0.1 - i * 0.005), front=self.back[:, 2], k=0.0)
            p.ball(c - UP * 0.1 - self.back[:, 0] * s * 0.03, (0.15, 0.085, 0.15), op=CUT, k=0.004)
            p.ball(f((s * 0.095, 0.02, 0)), 0.013, k=0.002, second=1.0)
        return self

    def pouch(self, side=L, z=0.02, size=1.0, pot="leather"):
        k = self.kit
        w = 0.155 * self.waist
        a = side * 1.15
        with k.at(self.hips + self.back @ vec(side * (w + 0.028), 0.01, 0.055 + z), self.back @ turn(UP, a)):
            p = k.part("leather", pot)
            p.tex = WORN
            p.box((0, 0, 0), (0.085 * size, 0.09 * size, 0.045 * size), r=0.02, taper=(0.85, 0.7))
            f = k.part("leather", pot, "leather")
            f.tex = WORN
            f.plate((0, 0.008, 0.02 * size), [(-0.046 * size, 0.045), (0.046 * size, 0.045), (0.044 * size, 0.005), (0, -0.026), (-0.044 * size, 0.005)], 0.013, r=0.005)
            m = k.part("metal", "brass", fine=0.007)
            m.ball((0, -0.012, 0.031 * size), 0.009)
        return self

    def scabbard(self, side=L, length=0.55, pot="leather", metal="brass", hilt=False, lean=0.45, dagger=False):
        """Hangs from the belt; with `hilt` there is still a blade in it."""
        k = self.kit
        w = 0.16 * self.waist
        top = self.hips + self.back @ vec(side * (w + 0.022), 0.05, 0.03)
        way = unit(vec(side * 0.13, -1, -lean))
        front = vec(side, 0, 0)
        p = k.part("leather", pot)
        p.tex = WORN
        wide = 0.022 if dagger else 0.028
        p.rod(top, top + way * length, wide, wide * 0.6, flat=0.42, front=front)
        m = k.part("metal", metal, fine=0.008)
        m.rod(top + way * (length - 0.05), top + way * (length + 0.012), wide * 0.8, wide * 0.55, flat=0.55, front=front)
        m.rod(top - way * 0.008, top + way * 0.03, wide * 1.12, flat=0.55, front=front)
        if hilt:
            f = frame(way, front)
            m.rod(top - way * 0.018 - f[0] * (0.035 if dagger else 0.075), top - way * 0.018 + f[0] * (0.035 if dagger else 0.075), 0.011, k=0.004)
            g = k.part("leather", "leather" if pot != "leather" else "boots")
            g.tex = (GRAIN, 0.004, 0.014)
            g.rod(top - way * 0.02, top - way * 0.115, 0.015)
            m.ball(top - way * 0.13, (0.024, 0.02, 0.017), up=way, front=front)
        return self

    # -------------------------------------------------------- arms

    def arm(self, s, hand, pole=(0, -1, -0.4), pot="main", style="cloth", tex=WOOL, along=(0, 1, 0), glove=None, cuff=None, loose=1.0, crease=1.0,
            second=None, hold=True, flip=False, fore=None):
        """hand: the middle of the fist. along: the way out past the thumb, which is also the way the weapon points."""
        k, rng = self.kit, self.rng
        hand, along = np.asarray(hand, float), unit(along)
        sh = self.shoulder[s]
        elbow, wrist = reach(sh, hand, 0.245, 0.27, np.asarray(pole, float) + vec(s * 0.35, 0, 0))
        way = unit(hand - elbow)
        end = hand - way * 0.052
        p = k.part(style, pot, second)
        p.tex = tex
        inner = self.chest((s * 0.12 * self.big, 0.315, 0.0))
        p.rod(inner, sh, 0.078, 0.076, k=0.03)
        p.rod(sh, elbow, 0.076 * loose, 0.062 * loose, k=0.03)
        if fore:        # a different sleeve below the elbow
            q = k.part(*fore[:2], fore[2] if len(fore) > 2 and isinstance(fore[2], str) else None)
            q.tex = fore[-1]
        else:
            q = p
        q.ball(elbow, 0.062 * loose, k=0.03)
        q.rod(elbow, end, 0.061 * loose, 0.044, k=0.03)
        if crease:
            ax = unit(elbow - sh)
            creases(p, sh + ax * 0.05, elbow, 0.08 * loose, 0.066 * loose, 5, rng, crease)
            creases(q, elbow, end - way * 0.03, 0.06 * loose, 0.047, 4, rng, crease * 0.85)
        self.wrist[s] = (elbow, end, way)
        if cuff:
            c = k.part("leather" if cuff == "leather" else "cloth" if cuff in ("trim", "dark", "linen", "main") else "metal", cuff)
            c.tex = WORN if cuff == "leather" else (0, 0, 1)
            c.loft([(-0.012, 0.062, 0.062), (0.02, 0.055, 0.055), (0.075, 0.046, 0.046)] if cuff not in ("trim", "dark", "linen", "main") else [(0.02, 0.052, 0.052), (0.055, 0.05, 0.05)],
                   at=end - way * 0.075, up=way, r=0.008)
        if hold:
            self.fist(s, hand, along, -way, glove, flip)
        return elbow

    def fist(self, s, at, along, back, glove=None, flip=False):
        k = self.kit
        side = -s if flip else s
        style, pot = ("skin", "skin") if glove is None else (("metal", glove) if glove in ("steel", "iron") else ("leather", glove))
        f = frame(along, -np.asarray(back))
        with k.at(at, f.T):
            p = k.part(style, pot, "flush" if glove is None else pot, fine=0.0085, weight=1.25, slack=0.0022)
            p.tex = (0, 0, 1) if glove in (None, "steel", "iron") else WORN
            p.box((side * 0.006, 0, -0.02), (0.066, 0.098, 0.06), r=0.026, k=0.02)
            p.rod((side * 0.008, 0, -0.03), (0, 0, -0.075), 0.04, 0.036, k=0.03)
            for i in range(4):
                y = (1.5 - i) * 0.0245
                q = 1.0 - 0.08 * abs(i - 1.4)
                p.bend((side * 0.033, y, -0.012), (side * 0.047 * q, y * 0.98, 0.062 * q), (-side * 0.028, y * 0.94, 0.03 * q), 0.0148, 0.0125, k=0.006, second=0.25)
                p.ball((side * 0.036, y, 0.006), 0.0142, k=0.008, second=0.5)
            p.bend((-side * 0.026, 0.02, -0.035), (-side * 0.054, 0.052, 0.0), (side * 0.004, 0.052, 0.042), 0.0165, 0.0125, k=0.008)
        if glove in ("steel", "iron"):
            c = k.part("metal", glove, "brass", fine=0.009)
            b = unit(back)
            c.loft([(0.03, 0.045, 0.045), (0.075, 0.052, 0.052), (0.13, 0.068, 0.068)], at=at, up=b, r=0.007)
            c.ring(np.asarray(at) + b * 0.127, 0.066, 0.066, 0.0065, up=b, k=0.003, second=1.0)
        elif glove:
            c = k.part("leather", glove)
            c.tex = WORN
            b = unit(back)
            c.loft([(0.04, 0.043, 0.043), (0.08, 0.052, 0.052), (0.115, 0.063, 0.063)], at=at, up=b, r=0.009)

    # -------------------------------------------------------- shoulders and neck

    def mantle(self, pot="dark", hem=0.0, dags=0, second=None, wide=1.0, tex=WOOL, folds=11, style="cloth", deep=0.02, band=0):
        """The cape of a hood, or an aventail when the texture is mail."""
        k = self.kit
        p = k.part(style, pot, second)
        p.tex = tex
        with k.at(self.hips, self.back):
            p.place = k.place
            y = 0.245 + hem
            p.loft([(y, 0.262 * wide, 0.19 * wide, 0, 0.004, deep), (0.325, 0.25 * wide, 0.168 * wide, 0, 0.002, deep * 0.75), (0.385, 0.175, 0.126, 0, 0.0, deep * 0.5), (0.43, 0.092, 0.09, 0, 0.008), (0.47, 0.082, 0.085, 0, 0.012)],
                   folds=folds, phase=self.rng.random() * 6, r=0.011)
            if dags:
                for i in range(dags):
                    g = (i + 0.5) / dags * 2 * math.pi
                    c = vec(math.sin(g) * 0.29, y - 0.004, math.cos(g) * 0.215)
                    p.rod(c, c + UP * 0.045, 0.026, 0.001, flat=3.5, front=(math.cos(g), 0, -math.sin(g)), op=CUT, k=0.008)
            if band:
                p.box((0, y + band / 2 - 0.02, 0), (0.9, band + 0.04, 0.9), r=0, op=TINT, second=1.0, k=0.003)
        return p

    def cloak(self, pot="dark", hem=0.1, second=None, open_=1.35, wide=1.0, sweep=0.0):
        k = self.kit
        p = k.part("cloth", pot, second, fine=0.0095, slack=0.0026)
        p.tex = WOOL
        with k.at(self.hips, self.back):
            p.place = k.place
            d = hem - self.hips[1]
            p.loft([(d, 0.33 * wide, 0.25 * wide, sweep, -0.12, 0.034), (d * 0.45, 0.285 * wide, 0.21 * wide, sweep * 0.4, -0.07, 0.027), (0.12, 0.252 * wide, 0.18, 0, -0.03, 0.016), (0.31, 0.245, 0.165, 0, -0.01, 0.01), (0.395, 0.17, 0.13, 0, -0.004, 0.004), (0.43, 0.115, 0.108)],
                   folds=9, phase=self.rng.random() * 6, shell=0.034, gap=(-open_, open_), r=0.012)
        m = k.part("metal", "brass", fine=0.008)
        for s in (R, L):
            m.ball(self.chest((s * 0.125, 0.345, 0.118)), (0.024, 0.024, 0.012), up=UP, front=self.back[:, 2])
        return p

    def baldric(self, pot="leather", s=R, z=0.0):
        """A strap from one shoulder to the other hip."""
        k = self.kit
        with k.at(self.hips, self.back):
            p = k.part("leather", pot)
            p.tex = WORN
            for f in (1, -1):
                p.bend((s * 0.13, 0.385, 0.02 * f), (s * 0.02, 0.25, f * 0.235 + 0.01), (-s * 0.155, 0.075, f * 0.05), 0.02, flat=0.45, front=(s * 0.1, 0.05, f), k=0.004)
        return self

    # -------------------------------------------------------- head

    def face(self, beard="none", hair="short", hat=True, brow=0.0, shout=0.0, old=0.0, nose=1.0, broad=1.0, soft=False, pot="hair"):
        """brow: how cross. shout: how far the mouth is open. soft: a woman's face."""
        k, rng = self.kit, self.rng
        with k.at(self.head.at, self.head.basis, self.head.size):
            p = k.part("skin", "skin", "flush", fine=0.0062, weight=2.1, slack=0.0014)
            b = broad * (0.9 if soft else 1.0)
            nose *= 0.78 if soft and not old else 1.0
            jaw = -0.012 * shout
            p.ball((0, 0.022, -0.018), (0.092 * b, 0.108, 0.106))
            p.ball((0, -0.022, 0.03), (0.076 * b, 0.092, 0.072), k=0.04)
            p.ball((0, -0.078 + jaw, 0.04), (0.06 * b, 0.042, 0.054), k=0.035)
            p.ball((0, -0.112 + jaw, 0.072), (0.026 * b, 0.02, 0.022), k=0.028)
            for s in (R, L):
                p.ball((s * 0.049 * b, -0.024, 0.069), (0.026, 0.02, 0.022), k=0.028, second=0.45)
                p.rod((s * 0.066 * b, -0.055, 0.02), (s * 0.04 * b, -0.1 + jaw, 0.055), 0.024, 0.02, k=0.03)
                # brow
                p.bend((s * 0.007, 0.018 - 0.006 * brow, 0.098), (s * 0.032, 0.033 + 0.002 * brow, 0.106), (s * 0.063 * b, 0.018 + 0.006 * brow, 0.076), 0.0125 if not soft else 0.008, 0.01, k=0.016)
                p.ball((s * 0.036, -0.002, 0.116), (0.024, 0.0135, 0.025), op=CUT, k=0.013, second=0.35)
                # lids, over an eye of its own
                p.bend((s * 0.017, -0.001, 0.0915), (s * 0.036, 0.018 - 0.004 * brow, 0.106), (s * 0.057, -0.001, 0.08), 0.0052, 0.0045, k=0.003, second=0.2)
                p.bend((s * 0.019, -0.006, 0.091), (s * 0.036, -0.0165, 0.1), (s * 0.055, -0.006, 0.081), 0.0044, 0.004, k=0.004, second=0.5)
                p.ball((s * 0.0155 * nose, -0.041, 0.106), (0.0105 * nose, 0.0095, 0.012), k=0.007, second=0.6)
                # ears
                p.ball((s * 0.093 * b, -0.006, -0.008), (0.012, 0.03, 0.02), front=(s * 0.5, 0, 1), k=0.008, second=0.4)
                p.ball((s * 0.104 * b, -0.004, -0.002), (0.008, 0.019, 0.011), front=(s * 0.5, 0, 1), op=CUT, k=0.006, second=0.7)
                if old:
                    p.bend((s * 0.03, -0.043, 0.103), (s * 0.044, -0.062, 0.1), (s * 0.043, -0.088, 0.082), 0.004, op=CUT, k=0.01, second=0.4)
            p.bend((0, 0.016, 0.097), (0, -0.008, 0.108), (0, -0.036, 0.13 * (0.97 + 0.03 * nose)), 0.0098, 0.0148 * nose, k=0.012, second=0.15)
            p.ball((0, -0.037, 0.126), 0.0145 * nose, k=0.008, second=0.6)
            # mouth
            y = -0.074
            if shout > 0:
                p.ball((0, y + jaw * 0.6, 0.106), (0.024, 0.009 + 0.017 * shout, 0.026), op=CUT, k=0.006, second=1.0)
            else:
                p.bend((-0.026, y, 0.091), (0, y - 0.002, 0.118), (0.026, y, 0.091), 0.0035, op=CUT, k=0.007, second=1.0)
            p.bend((-0.024, y + 0.005, 0.0925), (0, y + 0.012, 0.114), (0.024, y + 0.005, 0.0925), 0.0052, k=0.006, second=0.75)
            p.bend((-0.02, y - 0.009 + jaw, 0.0935), (0, y - 0.015 + jaw, 0.114), (0.02, y - 0.009 + jaw, 0.0935), 0.0068 if not soft else 0.008, k=0.007, second=0.9)
            p.rod((0, -0.06, -0.025), (0, -0.2, -0.035), 0.062 * (0.85 if soft else 1), 0.07 * (0.85 if soft else 1), k=0.035)
            if shout > 0:
                t = k.part("enamel", "white", fine=0.006)
                t.bend((-0.02, y + 0.004, 0.083), (0, y + 0.004, 0.104), (0.02, y + 0.004, 0.083), 0.0058)
            e = k.part("eye", "white", "black", fine=0.0052, weight=2.4, slack=0.0008)
            for s in (R, L):
                e.ball((s * 0.037, -0.001, 0.0785), 0.0165, k=0)
                e.ball((s * 0.0355, 0.0, 0.096), (0.0074, 0.009, 0.006), op=TINT, second=1.0, k=0.002)
            h = k.part("hair", pot, fine=0.0085)
            h.tex = STRANDS
            for s in (R, L):
                h.bend((s * 0.011, 0.024 - 0.01 * brow, 0.1105), (s * 0.034, 0.041, 0.117), (s * 0.064, 0.02 + 0.006 * brow, 0.083), 0.0072 if not soft else 0.0058, 0.0035)
            self._hair(k, h, hair, b, rng, hat)
            self._beard(k, beard, b, jaw, y, rng, pot, p)
        return self

    def _hair(self, k, h, kind, b, rng, hat):
        if kind == "none":
            return
        c = k.part("hair", h_pot(h), fine=0.0095, slack=0.004)
        c.tex = STRANDS
        if hat:         # only what shows below it
            for s in (R, L):
                for i in range(4):
                    z = 0.05 - i * 0.045
                    c.bend((s * 0.088 * b, 0.05, z), (s * 0.108 * b, 0.0, z), (s * 0.1 * b, -0.05 - 0.012 * i, z - 0.012), 0.017, 0.011, k=0.012)
            for i in range(5):
                x = (i - 2) * 0.04
                c.bend((x, 0.03, -0.115), (x * 1.05, -0.03, -0.128), (x, -0.09, -0.1), 0.022, 0.014, k=0.012)
        elif kind == "bald":
            c.ball((0, 0.0, -0.035), (0.102 * b, 0.07, 0.1))
            c.box((0, 0.09, 0), (0.4, 0.1, 0.4), r=0, op=CUT, k=0.02)
            c.box((0, 0, 0.12), (0.4, 0.4, 0.2), r=0, op=CUT, k=0.015)
            return
        else:
            c.ball((0, 0.034, -0.026), (0.1 * b, 0.102, 0.109))
            c.ball((0, -0.045, 0.075), (0.088, 0.112, 0.08), op=CUT, k=0.02)
            for i in range(13):         # locks, falling away from the crown
                g = -2.75 + i * 0.458
                x, z = math.sin(g), math.cos(g)
                e = 0.045 if abs(g) < 0.9 else -0.03
                c.bend((x * 0.012, 0.134, z * 0.012 - 0.04), (x * 0.098, 0.13, z * 0.095 - 0.022), (x * 0.112 * b, e + rng.uniform(-0.012, 0.012), z * (0.108 if abs(g) < 0.9 else 0.125) - 0.022), 0.022, 0.013, k=0.012)
        if kind in ("bob", "long", "wild"):
            low = {"bob": -0.105, "long": -0.2, "wild": -0.13}[kind]
            n = 11
            for i in range(n):
                g = math.pi * (0.36 + 1.28 * i / (n - 1))
                x, z = math.sin(g), math.cos(g)
                out = 1.0 + rng.uniform(0, 0.16) + (0.18 if kind == "wild" else 0)
                c.bend((x * 0.085, 0.035, z * 0.09 - 0.025), (x * 0.125 * b, 0.02, z * 0.13 - 0.02), (x * 0.108 * b * out, low + rng.uniform(-0.02, 0.02), z * 0.115 * out - 0.02), 0.027, 0.011, k=0.01)
        if kind == "braid":     # brought forward over her shoulder
            for i in range(10):
                t = i / 9
                at = vec(-0.088, -0.05, -0.02) * (1 - t) ** 2 + vec(-0.15, -0.16, 0.09) * 2 * t * (1 - t) + vec(-0.085, -0.34, 0.165) * t * t
                c.ball(at + vec(0.008 * (-1) ** i, 0, 0), (0.031 - t * 0.011, 0.026, 0.028 - t * 0.009), up=(0.5 * (-1) ** i, 1, 0), k=0.003)
            for s in (R, L):    # parted in the middle
                c.bend((s * 0.004, 0.105, 0.052), (s * 0.075, 0.1, 0.092), (s * 0.098 * b, 0.0, 0.04), 0.022, 0.02, k=0.01)
                c.bend((s * 0.098 * b, 0.0, 0.04), (s * 0.108 * b, -0.05, 0.01), (s * 0.085 * b, -0.075, -0.04), 0.02, 0.02, k=0.01)
        if kind == "bowl":
            c.ring((0, 0.028, -0.012), 0.098 * b, 0.104, 0.017, 0.012, k=0.02)

    def _beard(self, k, kind, b, jaw, y, rng, pot, skin):
        if kind == "none":
            return
        if kind == "stubble":
            skin.ball((0, -0.095, 0.05), (0.07, 0.05, 0.07), op=TINT, second=0.55, strength=0.55, k=0.03)
            return
        c = k.part("hair", pot, fine=0.0072, weight=1.4, slack=0.0028)
        c.tex = STRANDS
        tache = kind in ("moustache", "full", "long", "forked")
        if kind in ("full", "long", "forked", "chin"):
            if kind != "chin":
                for s in (R, L):
                    c.bend((s * 0.087 * b, 0.0, 0.018), (s * 0.09 * b, -0.075, 0.035), (s * 0.03, -0.115 + jaw, 0.075), 0.017, 0.028, k=0.02)
            low = {"full": -0.142, "long": -0.225, "forked": -0.2, "chin": -0.15}[kind] + jaw
            for i in range(-3, 4):
                if kind == "chin" and abs(i) > 1:
                    continue
                x = i * 0.0165 * b
                end = vec(x * (0.55 if kind != "forked" else 1.0) + (0.018 * np.sign(i) if kind == "forked" else 0) + rng.uniform(-0.006, 0.006), low + abs(i) * 0.014 + (0.05 if kind == "forked" and i == 0 else 0), 0.085 - abs(i) * 0.006)
                c.bend((x * 1.1, -0.092 + jaw, 0.083 - abs(i) * 0.008), (x * 1.2, -0.12 + jaw, 0.112 - abs(i) * 0.01), end, 0.019, 0.007, k=0.012)
            c.ball((0, y + jaw * 0.5 - 0.002, 0.108), (0.021, 0.0085 + 0.018 * (jaw < 0), 0.03), op=CUT, k=0.006)
        if tache:
            for s in (R, L):
                c.bend((s * 0.004, -0.054, 0.1165), (s * 0.03, -0.054, 0.114), (s * (0.046 if kind != "moustache" else 0.054), -0.092 if kind != "moustache" else -0.082, 0.083), 0.0105, 0.005, k=0.005)

    # -------------------------------------------------------- hats and helmets

    def hat(self, kind, **kw):
        with self.kit.at(self.head.at, self.head.basis, self.head.size):
            getattr(self, "_" + kind)(**kw)
        return self

    def _hood(self, pot="dark", tail=True, second=None, up=True):
        k, rng = self.kit, self.rng
        p = k.part("cloth", pot, second)
        p.tex = WOOL
        if up:
            p.ball((0, 0.03, -0.025), (0.118, 0.12, 0.13))
            p.rod((0, 0.0, -0.025), (0, -0.15, -0.02), 0.118, 0.1, k=0.04)
            p.rod((0, 0.075, -0.1), (0, 0.06, -0.17), 0.055, 0.022, k=0.05)
            if tail:
                p.bend((0, 0.066, -0.155), (0.02, 0.05, -0.235), (0.045, -0.13, -0.19), 0.028, 0.013, k=0.02)
            # the opening, with its rolled edge
            p.ball((0, -0.012, 0.1), (0.082, 0.105, 0.1), op=CUT, k=0.01)
            p.ring((0, -0.01, 0.072), 0.0865, 0.106, 0.0115, up=(0, 0.16, 1), front=(0, 1, 0), k=0.012)
            for s in (R, L):
                p.bend((s * 0.1, 0.07, 0.03), (s * 0.13, -0.02, -0.02), (s * 0.085, -0.13, 0.03), 0.01, 0.007, k=0.02)
                p.bend((s * 0.075, 0.12, 0.0), (s * 0.12, 0.06, -0.08), (s * 0.085, -0.06, -0.1), 0.01, 0.006, k=0.02)
        else:       # pushed back, bunched on the shoulders
            p.ring((0, -0.165, -0.03), 0.105, 0.1, 0.035, k=0.02)
            p.ball((0, -0.15, -0.125), (0.09, 0.065, 0.055), k=0.04)
            p.bend((0, -0.14, -0.165), (0, -0.19, -0.23), (0.03, -0.32, -0.19), 0.03, 0.012, k=0.02)
            for i in range(5):
                g = -2.2 + i * 1.1
                p.bend((math.sin(g) * 0.09, -0.13, math.cos(g) * 0.09 - 0.03), (math.sin(g + 0.4) * 0.16, -0.155, math.cos(g + 0.4) * 0.15 - 0.03), (math.sin(g + 0.8) * 0.12, -0.2, math.cos(g + 0.8) * 0.12 - 0.03), 0.013, 0.008, k=0.015)

    def _coif(self, pot="steel", tex=RINGS):
        """Mail, or a padded cap, close round the head."""
        k = self.kit
        p = k.part("metal" if tex is RINGS else "cloth", pot)
        p.tex = tex
        p.ball((0, 0.03, -0.022), (0.108, 0.112, 0.122))
        p.rod((0, 0.0, -0.022), (0, -0.16, -0.02), 0.108, 0.108, k=0.04)
        p.ball((0, -0.016, 0.1), (0.07, 0.088, 0.09), op=CUT, k=0.01)
        p.ring((0, -0.016, 0.076), 0.074, 0.09, 0.0095, up=(0, 0.12, 1), front=(0, 1, 0), k=0.008)

    def _cap(self, pot="linen"):
        """A linen coif tied under the chin."""
        k = self.kit
        p = k.part("cloth", pot)
        p.tex = (CLOTH, 0.003, 0.7)
        p.ball((0, 0.032, -0.022), (0.11, 0.117, 0.125))
        p.ball((0, -0.05, 0.09), (0.088, 0.105, 0.085), op=CUT, k=0.01)
        for s in (R, L):
            p.bend((s * 0.1, 0.0, 0.01), (s * 0.095, -0.09, 0.04), (s * 0.01, -0.135, 0.06), 0.0095, 0.007, k=0.008)
        p.bend((0, 0.138, 0.05), (0, 0.16, -0.04), (0, 0.06, -0.135), 0.006, k=0.006)

    def _cervelliere(self, pot="steel", band="brass"):
        """The plain pot of a common soldier."""
        k = self.kit
        p = k.part("metal", pot, band, fine=0.009, weight=1.3)
        p.tex = BEATEN
        p.ball((0, 0.058, -0.026), (0.121, 0.115, 0.13))
        p.box((0, -0.04, 0), (0.5, 0.16, 0.5), r=0, op=CUT, up=(0, 1, -0.12), k=0.004)
        p.bend((0, 0.065, 0.104), (0, 0.245, 0.04), (0, 0.055, -0.157), 0.008, k=0.007)
        p.ring((0, 0.046, -0.026), 0.121, 0.13, 0.0085, 0.008, up=(0, 1, -0.12), k=0.004, second=1.0)
        for i in range(12):
            g = i / 12 * 2 * math.pi
            p.ball((math.sin(g) * 0.128, 0.046 + math.cos(g) * 0.0155, math.cos(g) * 0.137 - 0.026), 0.0058, k=0.002, second=1.0)

    def _kettle(self, pot="steel", second="brass", tilt=-0.14):
        k = self.kit
        with k.at((0, 0.082, -0.022), turn((1, 0, 0), tilt)):
            p = k.part("metal", pot, second, fine=0.0078, weight=1.3, slack=0.0024)
            p.tex = BEATEN
            p.loft([(-0.034, 0.222, 0.232), (-0.012, 0.176, 0.186), (0.006, 0.126, 0.136)], shell=0.0, r=0.007)
            p.loft([(-0.05, 0.19, 0.2), (-0.022, 0.12, 0.13)], op=CUT, k=0.006)
            p.loft([(0.0, 0.123, 0.133), (0.05, 0.118, 0.127), (0.092, 0.085, 0.092), (0.112, 0.03, 0.034)], k=0.008, r=0.012)
            p.bend((0, 0.03, 0.128), (0, 0.19, 0.02), (0, 0.03, -0.128), 0.008, k=0.008)
            p.ring((0, -0.034, 0), 0.219, 0.229, 0.0098, k=0.004)
            for i in range(10):
                g = (i + 0.5) / 10 * 2 * math.pi
                p.ball((math.sin(g) * 0.126, 0.016, math.cos(g) * 0.136), 0.0068, k=0.002, second=1.0)

    def _sallet(self, pot="steel", second="brass"):
        """Drawn out to a tail over the neck."""
        k = self.kit
        p = k.part("metal", pot, second, fine=0.009, weight=1.3)
        p.tex = BEATEN
        p.ball((0, 0.056, -0.024), (0.124, 0.12, 0.137))
        p.bend((0, 0.02, -0.09), (0, -0.02, -0.17), (0, -0.075, -0.245), 0.1, 0.035, flat=1.0, k=0.03)
        p.rod((-0.1, -0.01, -0.02), (-0.075, -0.055, -0.13), 0.03, 0.02, k=0.03)
        p.rod((0.1, -0.01, -0.02), (0.075, -0.055, -0.13), 0.03, 0.02, k=0.03)
        p.ball((0, -0.092, 0.035), (0.102, 0.135, 0.14), op=CUT, k=0.006)
        p.bend((0, -0.1, -0.09), (0, -0.09, -0.17), (0, -0.115, -0.26), 0.08, 0.03, op=CUT, k=0.006)
        p.bend((0, 0.075, 0.111), (0, 0.25, 0.02), (0, 0.01, -0.174), 0.0095, 0.007, k=0.012)
        p.ring((0, 0.056, -0.024), 0.123, 0.136, 0.007, 0.006, k=0.004, second=1.0)
        for i in range(9):
            g = -1.6 + i * 0.4
            p.ball((math.sin(g) * 0.127, 0.056, math.cos(g) * 0.14 - 0.024), 0.0062, k=0.002, second=1.0)

    def _bascinet(self, pot="steel", visor="up", second="brass"):
        """Pointed skull, mail curtain, and a visor like a dog's muzzle."""
        k = self.kit
        p = k.part("metal", pot, second, fine=0.0088, weight=1.3)
        p.tex = BEATEN
        p.loft([(-0.075, 0.116, 0.126, 0, -0.022), (0.03, 0.123, 0.134, 0, -0.022), (0.105, 0.098, 0.108, 0, -0.032), (0.165, 0.045, 0.05, 0, -0.052), (0.198, 0.008, 0.008, 0, -0.065)], r=0.008)
        p.ball((0, -0.045, 0.1), (0.078, 0.09, 0.09), op=CUT, k=0.006)
        p.ring((0, -0.045, 0.078), 0.082, 0.094, 0.0072, up=(0, 0.05, 1), front=(0, 1, 0), k=0.004, second=1.0)
        if visor == "up":
            with k.at((0, 0.03, -0.015), turn((1, 0, 0), -1.25)):
                self._muzzle(k, pot, second)
        elif visor == "down":
            with k.at((0, 0.0, -0.015)):
                self._muzzle(k, pot, second)
        else:       # off his head: dark inside
            k.part("eye", "black", fine=0.014).loft([(-0.07, 0.105, 0.115), (0.05, 0.11, 0.12)], at=(0, 0, -0.022), r=0.01)

    def _muzzle(self, k, pot, second):
        p = k.part("metal", pot, second, fine=0.0085, weight=1.3)
        p.loft([(-0.11, 0.1, 0.112), (-0.02, 0.131, 0.142), (0.062, 0.128, 0.139)], r=0.008)
        p.rod((0, -0.035, 0.085), (0, -0.05, 0.225), 0.082, 0.018, k=0.03)
        p.loft([(-0.2, 0.1, 0.1), (0.0, 0.117, 0.128), (0.12, 0.117, 0.128)], op=CUT, k=0.004)
        p.box((0, 0, -0.19), (0.5, 0.5, 0.36), r=0, op=CUT, k=0.004)
        for s in (R, L):
            p.bend((s * 0.018, 0.024, 0.165), (s * 0.06, 0.03, 0.145), (s * 0.098, 0.02, 0.1), 0.0115, k=0.004)
            p.bend((s * 0.018, 0.008, 0.16), (s * 0.06, 0.012, 0.142), (s * 0.095, 0.005, 0.1), 0.0062, op=CUT, k=0.003)
            for i in range(3):
                for j in range(2):
                    p.ball((s * (0.05 - i * 0.004), -0.045 - j * 0.024, 0.125 + i * 0.024), 0.0062, op=CUT, k=0.002)
            p.ball((s * 0.13, 0.02, -0.004), (0.014, 0.02, 0.02), k=0.003, second=1.0)
        p.bend((0, 0.055, 0.137), (0, -0.01, 0.17), (0, -0.05, 0.24), 0.006, k=0.008)

    def _greathelm(self, pot="steel", second="brass", crest=None, torse=True):
        k = self.kit
        p = k.part("metal", pot, second, fine=0.0088, weight=1.5, slack=0.0018)
        p.tex = BEATEN
        p.loft([(-0.19, 0.112, 0.142, 0, 0.012), (-0.1, 0.135, 0.158, 0, 0.004), (0.02, 0.142, 0.158, 0, 0.0), (0.09, 0.134, 0.147, 0, -0.004), (0.135, 0.108, 0.118, 0, -0.008), (0.15, 0.06, 0.066, 0, -0.008)], r=0.012)
        # a ridge down the front, so the face turns blows
        p.box((0, -0.05, 0.15), (0.03, 0.25, 0.03), r=0.012, up=(0, 1, 0.03), k=0.03)
        for s in (R, L):
            p.box((s * 0.066, 0.024, 0.15), (0.092, 0.0165, 0.1), r=0.004, front=(s * 0.42, 0, 1), op=CUT, k=0.002)
            p.bend((s * 0.012, 0.042, 0.17), (s * 0.085, 0.046, 0.165), (s * 0.135, 0.04, 0.07), 0.0095, k=0.003, second=1.0)
            p.bend((s * 0.012, 0.003, 0.17), (s * 0.085, 0.0, 0.168), (s * 0.135, 0.006, 0.07), 0.0095, k=0.003, second=1.0)
            for i in range(3):
                for j in range(3):
                    p.ball((s * (0.04 + i * 0.024), -0.05 - j * 0.027, 0.158 - i * 0.012), (0.0058, 0.0085, 0.03), op=CUT, k=0.002)
            for j in range(4):
                p.ball((s * 0.0, -0.03 - j * 0.045, 0.186), 0.007, k=0.002, second=1.0)
        p.box((0, -0.075, 0.168), (0.026, 0.2, 0.024), r=0.005, k=0.003, second=1.0)
        p.ring((0, 0.093, -0.004), 0.133, 0.146, 0.0065, k=0.003)
        p.ring((0, -0.186, 0.012), 0.111, 0.141, 0.0085, k=0.004, second=1.0)
        for i in range(12):
            g = i / 12 * 2 * math.pi
            p.ball((math.sin(g) * 0.139, 0.078, math.cos(g) * 0.151 - 0.003), 0.0062, k=0.002, second=1.0)
        # what shows through the slits
        d = k.part("eye", "black", fine=0.014)
        d.loft([(-0.05, 0.112, 0.12), (0.09, 0.11, 0.12)], r=0.01)
        if torse:       # a twist of two silks round the brow
            t = k.part("cloth", "main", "trim", fine=0.0088)
            n = 14
            for i in range(n):
                g = i / n * 2 * math.pi
                at = vec(math.sin(g) * 0.13, 0.122, math.cos(g) * 0.143 - 0.004)
                go = vec(math.cos(g), 0.55, -math.sin(g))
                t.ball(at, (0.021, 0.036, 0.021), up=go, front=at, k=0.003, second=float(i % 2))
        if crest:
            getattr(self, "_crest_" + crest)(k)

    def _crest_wings(self, k):
        """A pair of wings, spread, feathered turn about in his two colours."""
        p = k.part("enamel", "trim", "main", fine=0.0085, weight=1.3)
        for s in (R, L):
            root = vec(s * 0.045, 0.13, -0.03)
            p.bend(root, root + vec(s * 0.01, 0.12, 0), root + vec(s * 0.075, 0.2, -0.01), 0.024, 0.017, k=0.004)
            for i in range(7):
                g = 0.12 + i * 0.19
                a = root + vec(s * (0.005 + 0.004 * i), 0.13 - 0.017 * i, 0.002)
                tip = a + vec(s * math.sin(g), math.cos(g), -0.12) * (0.2 - 0.016 * i)
                p.bend(a, (a + tip) / 2 + vec(-s * 0.012, 0.02, 0), tip, 0.0235, 0.015, flat=0.5, front=(0, 0, 1), k=0.003, second=float(i % 2))

    def _crest_plume(self, k):
        p = k.part("hair", "trim", fine=0.0095)
        p.tex = (HAIR, 0.008, 0.022)
        rng = self.rng
        for i in range(9):
            g = rng.uniform(-0.5, 0.5)
            a = vec(rng.uniform(-0.02, 0.02), 0.14, -0.02)
            p.bend(a, a + vec(g * 0.12, 0.24, -0.03 + 0.03 * math.cos(i)), a + vec(g * 0.24, 0.05 + 0.05 * math.sin(i * 2), -0.2 + 0.03 * math.sin(i)), 0.03, 0.012, k=0.016)
        s = k.part("metal", "brass")
        s.drum((0, 0.13, -0.02), (0, 0.185, -0.022), 0.03, 0.022)

    def _crest_beast(self, k):
        """The fore half of a small roaring lion."""
        p = k.part("enamel", "trim", "main", fine=0.0078, weight=1.4)
        p.rod((0, 0.13, -0.045), (0, 0.235, -0.005), 0.05, 0.04, k=0.02)
        p.ball((0, 0.272, 0.012), (0.04, 0.038, 0.042), k=0.016)
        p.rod((0, 0.268, 0.035), (0, 0.262, 0.068), 0.022, 0.016, k=0.01)
        p.ball((0, 0.25, 0.078), (0.013, 0.007, 0.02), op=CUT, k=0.004, second=1.0)
        for s in (R, L):
            p.bend((s * 0.03, 0.215, 0.015), (s * 0.05, 0.2, 0.08), (s * 0.035, 0.24, 0.115), 0.018, 0.013, k=0.01)
            p.ball((s * 0.03, 0.305, 0.0), 0.012, k=0.006)
            p.bend((s * 0.03, 0.14, -0.01), (s * 0.06, 0.13, 0.04), (s * 0.045, 0.145, 0.08), 0.02, 0.014, k=0.01)
        for i in range(11):
            g = i / 11 * 2 * math.pi
            p.bend((math.sin(g) * 0.03, 0.27 + math.cos(g) * 0.03, -0.005), (math.sin(g) * 0.055, 0.268 + math.cos(g) * 0.052, -0.012), (math.sin(g) * 0.062, 0.255 + math.cos(g) * 0.055, -0.045), 0.013, 0.005, k=0.006)

    def _straw(self, pot="straw", droop=0.0):
        k = self.kit
        with k.at((0, 0.088, -0.028), turn((1, 0, 0), -0.24)):
            p = k.part("wood", pot, fine=0.0095, weight=1.2)
            p.tex = (WEAVE, 0.0032, 0.02)
            p.loft([(-0.052, 0.278, 0.285, 0, 0, 0.014), (-0.02, 0.2, 0.206, 0, 0, 0.006), (0.0, 0.124, 0.13)], folds=4, phase=self.rng.random() * 6, r=0.009)
            p.loft([(-0.09, 0.27, 0.28), (-0.028, 0.115, 0.12)], op=CUT, k=0.006)
            p.loft([(-0.01, 0.121, 0.127), (0.045, 0.113, 0.119), (0.09, 0.08, 0.085), (0.103, 0.03, 0.03)], k=0.012, r=0.014)
            b = k.part("cloth", "main")
            b.ring((0, 0.014, 0), 0.121, 0.127, 0.009, 0.012)

    def _feltcap(self, pot="main", second="trim", feather=False):
        """A soft cap with a turned-up brim."""
        k = self.kit
        p = k.part("cloth", pot, second)
        p.tex = WOOL
        p.ball((0, 0.06, -0.025), (0.118, 0.095, 0.128))
        p.box((0, -0.05, 0), (0.5, 0.14, 0.5), r=0, op=CUT, k=0.006)
        p.bend((0, 0.12, -0.02), (0.03, 0.2, -0.05), (0.09, 0.12, -0.13), 0.05, 0.03, k=0.05)
        q = k.part("cloth", second)
        q.tex = WOOL
        q.ring((0, 0.036, -0.022), 0.119, 0.13, 0.017, 0.012)
        if feather:
            f = k.part("cloth", "linen", fine=0.008)
            f.bend((-0.12, 0.04, 0.0), (-0.16, 0.18, -0.06), (-0.12, 0.2, -0.24), 0.02, 0.006, flat=0.3, front=(1, 0, 0))

    def _kerchief(self, pot="linen"):
        """Tied behind, to keep her hair out of the powder."""
        k = self.kit
        p = k.part("cloth", pot)
        p.tex = WOOL
        p.ball((0, 0.048, -0.034), (0.122, 0.118, 0.132))
        p.box((0, -0.119, 0.062), (0.5, 0.3, 0.6), r=0, up=(0, 1, -0.52), op=CUT, k=0.008)
        p.ring((0, 0.004, -0.034), 0.113, 0.142, 0.012, up=(0, 1, -0.52), k=0.01)
        p.ball((0, -0.065, -0.155), (0.026, 0.024, 0.022), k=0.012)
        for s in (R, L):
            p.bend((0, -0.065, -0.155), (s * 0.05, -0.07, -0.2), (s * 0.06, -0.17, -0.18), 0.02, 0.012, flat=0.45, front=(0, 0, 1), k=0.006)

    def _wimple(self, pot="linen"):
        k = self.kit
        p = k.part("cloth", pot)
        p.tex = WOOL
        p.ball((0, 0.035, -0.028), (0.112, 0.112, 0.125))
        p.rod((0, 0.0, -0.028), (0, -0.17, -0.03), 0.112, 0.115, k=0.04)
        p.ball((0, -0.018, 0.1), (0.074, 0.092, 0.1), op=CUT, k=0.01)
        for s in (R, L):
            for i in range(3):
                p.bend((s * 0.08, 0.1 - i * 0.05, 0.03), (s * 0.135, -0.01 - i * 0.02, -0.02 - i * 0.03), (s * 0.09, -0.15, 0.03 - i * 0.05), 0.01, 0.006, k=0.018)


def h_pot(part):
    from kit import POTS
    return POTS[part.pot]
