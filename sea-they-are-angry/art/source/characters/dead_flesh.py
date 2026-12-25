"""Forms and materials for build_creatures.py: a dead man's body, head and hands as distance
fields (sculpt.py), noise to roughen them with, and the look of what the sea has had: skin
with the veins standing dark in it, flesh where the skin has slipped, sodden wool, oilskin,
wrack and barnacle.

Every form is set out on the shared humanoid skeleton's joints (build_characters.py,
humanoid_joints), so the clips fit whatever is built here.
"""

import math

import bpy
import numpy as np

import keeper_heads as KH
import sculpt as S
from sculpt import V, cap, chain, crease, dent, ell, length, line_dist, smax, smin

TAU = 2 * math.pi


# ---------------------------------------------------------------- noise

_RNG = np.random.default_rng(11)
_PERM = _RNG.permutation(256)
_GRAD = _RNG.normal(size=(256, 3))
_GRAD /= np.linalg.norm(_GRAD, axis=1)[:, None]


def noise(P, size, seed=0):
    """Smooth noise about -1 to 1, its lumps about `size` metres (a number, or one for
    each axis) across."""
    P = np.asarray(P, float) / np.asarray(size, float) + seed * 17.31
    i = np.floor(P).astype(np.int64)
    f = P - i
    u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0)
    out = np.zeros(len(P))
    for dx in (0, 1):
        a = _PERM[(i[:, 0] + dx) & 255]
        wx = u[:, 0] if dx else 1.0 - u[:, 0]
        for dy in (0, 1):
            b = _PERM[(a + i[:, 1] + dy) & 255]
            wy = wx * (u[:, 1] if dy else 1.0 - u[:, 1])
            for dz in (0, 1):
                g = _GRAD[_PERM[(b + i[:, 2] + dz) & 255]]
                w = wy * (u[:, 2] if dz else 1.0 - u[:, 2])
                out += w * (g[:, 0] * (f[:, 0] - dx) + g[:, 1] * (f[:, 1] - dy) + g[:, 2] * (f[:, 2] - dz))
    return out * 1.7


def fbm(P, size, seed=0, octaves=3, gain=0.5):
    size = np.asarray(size, float)
    out, amp, tot = np.zeros(len(P)), 1.0, 0.0
    for k in range(octaves):
        out += amp * noise(P, size / 2.0 ** k, seed + k * 3)
        tot += amp
        amp *= gain
    return out / tot


def ridged(P, size, seed=0, octaves=2):
    """Noise with creases in it: 0 in the hollow of a crease, 1 away from them."""
    out, amp, tot = np.zeros(len(P)), 1.0, 0.0
    for k in range(octaves):
        out += amp * np.clip(np.abs(noise(P, np.asarray(size, float) / 2.0 ** k, seed + 5 * k)) / 0.35, 0.0, 1.0)
        tot += amp
        amp *= 0.5
    return out / tot


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def bell(d, r):
    return np.exp(-(d / r) ** 2)


def arr(v):
    return np.array([v[0], v[1], v[2]], float)


# ---------------------------------------------------------------- putting fields together

def within(Q, lo, hi, fn, pad=0.06, far=0.3):
    """fn(Q), worked out only for the points near its box."""
    m = ((Q > np.asarray(lo, float) - pad) & (Q < np.asarray(hi, float) + pad)).all(1)
    d = np.full(len(Q), far)
    if m.any():
        d[m] = fn(Q[m])
    return d


def frame(d, front=(0, -1, 0)):
    """A turn (3x3, columns side, front, along) for a limb running along d."""
    d = np.asarray(d, float)
    d = d / np.linalg.norm(d)
    f = np.asarray(front, float) - d * (np.asarray(front, float) @ d)
    f /= np.linalg.norm(f)
    return np.stack([np.cross(f, d), f, d], 1)


def spline(pts, n, *vals):
    """n points along a smooth line through pts, and the values given at pts carried along it:
    (points, values, ...)."""
    pts = np.asarray(pts, float)
    m = len(pts) - 1
    t = np.linspace(0.0, m, n)
    i = np.minimum(t.astype(int), m - 1)
    u = t - i

    def run(q):
        q = np.asarray(q, float)
        a, b, c, d = q[np.maximum(i - 1, 0)], q[i], q[i + 1], q[np.minimum(i + 2, m)]
        w = u[:, None] if q.ndim > 1 else u
        return 0.5 * (2 * b + (c - a) * w + (2 * a - 5 * b + 4 * c - d) * w * w + (3 * b - a - 3 * c + d) * w ** 3)
    return (run(pts),) + tuple(run(v) for v in vals)


def limb(Q, pts, a, b, u=(0, 0, 1), k=0.0, p=2.0):
    """A form through pts, oval in section: `a` is its half width along `u` at each, `b` the
    half width across that. With `p` under 2 the section goes from an oval toward a lozenge."""
    pts, u = np.asarray(pts, float), np.asarray(u, float)
    out = None
    for i in range(len(pts) - 1):
        T = pts[i + 1] - pts[i]
        L = np.linalg.norm(T)
        T = T / max(L, 1e-9)
        U = u - T * (u @ T)
        U /= np.linalg.norm(U)
        W = np.cross(T, U)
        r = Q - pts[i]
        s = r @ T
        t = np.clip(s / max(L, 1e-9), 0.0, 1.0)
        A, C = a[i] + (a[i + 1] - a[i]) * t, b[i] + (b[i + 1] - b[i]) * t
        E = np.minimum(A, C)
        x, y, z = r @ U, r @ W, s - t * L
        if p == 2.0:
            k0 = np.sqrt((x / A) ** 2 + (y / C) ** 2 + (z / E) ** 2)
            k1 = np.sqrt((x / A ** 2) ** 2 + (y / C ** 2) ** 2 + (z / E ** 2) ** 2)
        else:
            X, Y = np.abs(x / A) + 1e-6, np.abs(y / C) + 1e-6
            q = (X ** p + Y ** p) ** (1.0 / p)
            k0 = np.sqrt(q * q + (z / E) ** 2)
            k1 = np.sqrt(q * q * ((X / q) ** (2 * p - 2) / A ** 2 + (Y / q) ** (2 * p - 2) / C ** 2) + (z / E ** 2) ** 2)
        d = np.where(k1 > 1e-9, k0 * (k0 - 1.0) / np.maximum(k1, 1e-9), -E)
        out = d if out is None else (np.minimum(out, d) if k <= 0 else smin(out, d, k))
    return out


def mirrored(P, r=0.004):
    """Folded onto the left side, rounded over the middle."""
    return np.stack([np.sqrt(P[:, 0] ** 2 + r * r) - r, P[:, 1], P[:, 2]], 1)


def groove(P, d, pts, w, depth, ends=(0.25, 0.25)):
    """S.crease, dying away toward the ends of its line (`ends`: over how much of it)."""
    r, t = line_dist(P, pts)
    k = np.ones(len(P))
    if ends[0]:
        k *= step(0.0, ends[0], t)
    if ends[1]:
        k *= step(1.0, 1.0 - ends[1], t)
    return d + depth * k * np.exp(-(r / w) ** 2)


# ---------------------------------------------------------------- the body

def body_field(P, g):
    """A man's naked body, without his head and hands: ribs, collar bones and shoulder
    blades, the muscles that show, knees, shins, heels and toes. P is the skeleton's joints;
    g is his build, 1 the ordinary amount of each: "flesh" (muscle), "fat", "bone" (how far
    the bones stand out), "chest", "waist", "hips" (their widths), "ribs" (how far they
    show), "belly" (negative is hollow), "arm", "leg", "foot"."""
    up, ch, sp, hp = arr(P["upper"]), arr(P["chest"]), arr(P["spine"]), arr(P["hips"])
    nk = arr(P["neck"])
    sh, el, wr = arr(P["shoulder.L"]), arr(P["elbow.L"]), arr(P["wrist.L"])
    hj, kn, an, to = arr(P["hip.L"]), arr(P["knee.L"]), arr(P["ankle.L"]), arr(P["toe.L"])
    fl, bone, rib = g.get("flesh", 1.0), g.get("bone", 1.0), g.get("ribs", 1.0)
    cw, ww, hw = g.get("chest", 1.0), g.get("waist", 1.0), g.get("hips", 1.0)
    ar, lg, ft = g.get("arm", 1.0), g.get("leg", 1.0), g.get("foot", 1.0)
    belly, kb = g.get("belly", 0.0), g.get("knobs", 1.0)
    tall = (up[2] - hp[2]) / 0.47
    arm_R, fore_R = frame(el - sh), frame(wr - el)
    thigh_R, shin_R = frame(kn - hj), frame(an - kn)

    def torso(Q):
        d = ell(Q, up + V(0, 0.002, -0.035 * tall), (0.128 * cw, 0.088 * cw, 0.100 * tall))
        d = smin(d, ell(Q, ch + V(0, 0.004, -0.005), (0.133 * cw, 0.098 * cw, 0.115 * tall)), 0.05)
        waist = ell(Q, sp + V(0, 0.004, 0.02), (0.110 * ww, 0.082 * ww, 0.140 * tall))
        d = smin(d, waist, 0.05)
        d = smin(d, ell(Q, hp + V(0, 0.010, 0.030), (0.132 * hw, 0.092 * hw, 0.085)), 0.05)
        # The arch under the ribs, and the belly drawn in beneath it (or hanging out).
        arch = [ch + V(0.0, -0.088 * cw, -0.030 * tall), ch + V(0.055 * cw, -0.082 * cw, -0.075 * tall), ch + V(0.105 * cw, -0.045 * cw, -0.135 * tall)]
        d = crease(Q, d, arch, 0.017, -0.0055 * bone * rib)
        d = dent(Q, d, sp + V(0, -0.088 * ww, 0.015), (0.075, 0.05, 0.085 * tall), -0.030 * belly)
        d = dent(Q, d, sp + V(0.0, -0.080 * ww, -0.018), (0.008, 0.02, 0.010), 0.006)
        # Ribs, running down as they come round to the front.
        zb = Q[:, 2] + 0.33 * (0.09 - Q[:, 1])
        ph = np.cos(TAU * zb / (0.0345 * tall))
        lo, hi = ch[2] - 0.115 * tall, up[2] + 0.015
        w = step(lo - 0.02, lo + 0.05, zb) * step(hi + 0.01, hi - 0.05, zb) * step(0.012, 0.05, Q[:, 0]) * step(0.105, 0.05, np.maximum(Q[:, 1], 0.0))
        d = d + (0.0036 * rib) * (0.4 - ph) * w
        # The breast, its muscle wasted or not, and the breastbone's groove.
        d = smin(d, ell(Q, up + V(0.060 * cw, -0.074 * cw, -0.030), (0.060 * cw, 0.004 + 0.029 * fl, 0.046)), 0.022)
        d = crease(Q, d, [up + V(0, -0.095, 0.030), ch + V(0, -0.098, 0.005)], 0.011, 0.0055)
        # Collar bones, and the hollows over them.
        d = smin(d, ell(Q, up + V(0.045 * cw, -0.004, 0.034), (0.088 * cw, 0.052, 0.040)), 0.030)
        cb = [up + V(0.014, -0.062, 0.052), up + V(0.068 * cw, -0.058, 0.062), up + V(0.110 * cw, -0.040, 0.060), sh + V(-0.012, -0.002, 0.044)]
        d = smin(d, chain(Q, cb, [0.0085, 0.0075, 0.0075, 0.010], 0.01), 0.014)
        d = dent(Q, d, up + V(0.066 * cw, -0.034, 0.080), (0.034, 0.018, 0.016), 0.008 * bone)
        # From the neck to the point of the shoulder.
        d = smin(d, cap(Q, nk + V(0.018, 0.004, 0.035), sh + V(-0.030, 0.010, 0.024), 0.030 * fl ** 0.5 + 0.004, 0.024), 0.030)
        # Shoulder blades, the bar across them, and the knobs of the backbone.
        d = smin(d, ell(Q, up + V(0.080 * cw, 0.076 * cw, -0.055), (0.046, 0.017, 0.070 * tall), frame((0.18, 0.05, -1.0))), 0.018)
        d = smin(d, chain(Q, [up + V(0.034, 0.088 * cw, -0.012), up + V(0.105 * cw, 0.066, 0.022), sh + V(-0.004, 0.020, 0.040)], [0.009, 0.010, 0.012], 0.01), 0.014)
        d = crease(Q, d, [nk + V(0, 0.055, 0.0), ch + V(0, 0.105 * cw, 0.0), sp + V(0, 0.095 * ww, 0.0), hp + V(0, 0.110 * hw, 0.03)], 0.018, 0.0060)
        for k in range(12):
            z = nk[2] - 0.010 - k * 0.0385 * tall
            y = np.interp(z, [hp[2], sp[2], ch[2], up[2], nk[2]], [hp[1] + 0.094 * hw, sp[1] + 0.079 * ww, ch[1] + 0.094 * cw, up[1] + 0.088 * cw, nk[1] + 0.046])
            d = smin(d, length(Q - V(0, y - 0.002, z)) - 0.0100, 0.016 / max(bone, 0.4))
        # The hips' crests, and the muscle over them.
        d = smin(d, chain(Q, [hp + V(0.066 * hw, -0.062 * hw, 0.040), hp + V(0.098 * hw, -0.036 * hw, 0.076), hp + V(0.108 * hw, 0.012, 0.084)], [0.012, 0.015, 0.014], 0.01), 0.034)
        d = smin(d, ell(Q, hp + V(0.064 * hw, 0.056 * hw, -0.012), (0.064, 0.054 * fl ** 0.5, 0.074)), 0.040)
        # The neck, its two cords, the windpipe between.
        n = g.get("neck", 1.0)
        top = nk + V(0, -0.020, 0.095)
        d = smin(d, chain(Q, [nk + V(0, 0.002, -0.02), nk + V(0, -0.004, 0.040), top], [0.050 * n, 0.0445 * n, 0.046 * n], 0.02), 0.030)
        d = smin(d, cap(Q, up + V(0, -0.028, 0.050), top + V(0, -0.006, -0.012), 0.027 * n, 0.028 * n), 0.020)
        d = smin(d, cap(Q, up + V(0.013, -0.060, 0.058), top + V(0.044 * n, 0.012, 0.006), 0.0080, 0.0090), 0.018)
        d = smin(d, ell(Q, nk + V(0, -0.060 * n, 0.036), (0.010, 0.010, 0.016)), 0.014)
        return d

    def arm(Q):
        d = chain(Q, [sh + V(-0.012, 0.0, -0.004), sh + (el - sh) * 0.5, el], [0.040 * ar, 0.0325 * ar, 0.0285 * ar], 0.02)
        d = smin(d, ell(Q, sh + (el - sh) * 0.13 + V(0.010, 0.0, 0.008), (0.037 * ar, 0.043 * ar, 0.070), arm_R), 0.026)
        d = smin(d, ell(Q, sh + (el - sh) * 0.55 + V(0.0, -0.013, 0) * ar, (0.024 * fl * ar, 0.024 * fl * ar, 0.078), arm_R), 0.014)
        d = smin(d, ell(Q, sh + (el - sh) * 0.48 + V(0.004, 0.017, 0) * ar, (0.025 * fl * ar, 0.022 * fl * ar, 0.088), arm_R), 0.016)
        # The elbow's point and its two sides.
        d = smin(d, ell(Q, el + V(0.0, 0.020 * ar, 0.002), (0.013, 0.014, 0.019)), 0.013)
        d = smin(d, ell(Q, el, (0.033 * ar * kb, 0.024 * ar * kb, 0.022), arm_R), 0.014)
        # The forearm: two long bones with the muscle bunched below the elbow.
        d = smin(d, chain(Q, [el, el + (wr - el) * 0.28, el + (wr - el) * 0.72, wr], [0.0285 * ar, 0.0320 * ar, 0.0230 * ar, 0.0195 * ar], 0.02), 0.014)
        d = smin(d, ell(Q, el + (wr - el) * 0.24 + V(0.006, -0.012, 0) * ar, (0.021 * fl * ar, 0.022 * fl * ar, 0.070), fore_R), 0.016)
        d = crease(Q, d, [el + (wr - el) * 0.30 + V(0.034, 0.002, 0) * ar, el + (wr - el) * 0.92 + V(0.026, 0.004, 0) * ar], 0.007, 0.0028 * bone)
        d = smin(d, ell(Q, wr, (0.0175 * ar, 0.0275 * ar, 0.022), fore_R), 0.012)
        d = smin(d, length(Q - (wr + V(0.013, 0.020, 0.012) * ar)) - 0.0088 * ar, 0.009)
        return d

    def leg(Q):
        d = chain(Q, [hj + V(-0.004, 0.004, 0.0), hj + (kn - hj) * 0.5 + V(0, -0.004, 0), kn], [0.078 * lg, 0.0600 * lg, 0.0420 * lg], 0.03)
        d = smin(d, ell(Q, hj + (kn - hj) * 0.46 + V(0.006, -0.024, 0) * lg, (0.046 * lg, 0.040 * fl * lg, 0.135), thigh_R), 0.030)
        d = smin(d, ell(Q, hj + (kn - hj) * 0.52 + V(0.0, 0.026, 0) * lg, (0.043 * lg, 0.038 * fl * lg, 0.125), thigh_R), 0.028)
        # Over the knee: the muscle's two teardrops, the cap, the cord to the shin.
        d = smin(d, ell(Q, kn + V(-0.022, -0.020, 0.055) * lg, (0.019, 0.020, 0.036)), 0.018)
        d = smin(d, ell(Q, kn + V(0.024, -0.018, 0.070) * lg, (0.018, 0.019, 0.040)), 0.018)
        d = smin(d, ell(Q, kn + V(0, 0.002, 0.004), (0.0450 * lg * kb, 0.0430 * lg * kb, 0.044)), 0.022)
        d = smin(d, ell(Q, kn + V(0.001, -0.043 * lg * kb, 0.008), (0.0225 * lg * kb, 0.0125, 0.0265)), 0.011)
        d = smin(d, cap(Q, kn + V(0.0, -0.040 * lg, -0.018), kn + V(0.0, -0.036 * lg, -0.052), 0.0095, 0.0115), 0.012)
        # The shin's edge, the calf's two bellies, the cord to the heel.
        d = smin(d, chain(Q, [kn, kn + (an - kn) * 0.35 + V(0, 0.006, 0), an], [0.0390 * lg, 0.0380 * lg, 0.0290 * lg], 0.02), 0.022)
        d = smin(d, chain(Q, [kn + V(-0.002, -0.029 * lg, -0.050), kn + (an - kn) * 0.5 + V(-0.004, -0.0235 * lg, 0), an + V(-0.006, -0.012, 0.03)], [0.0120, 0.0110, 0.0130], 0.01), 0.020)
        d = smin(d, ell(Q, kn + (an - kn) * 0.30 + V(-0.017, 0.034, 0) * lg, (0.026 * lg, 0.028 * fl * lg, 0.076), shin_R), 0.020)
        d = smin(d, ell(Q, kn + (an - kn) * 0.27 + V(0.018, 0.030, 0) * lg, (0.023 * lg, 0.026 * fl * lg, 0.070), shin_R), 0.018)
        d = smin(d, cap(Q, kn + (an - kn) * 0.55 + V(0, 0.038 * lg, 0), V(an[0], an[1] + 0.026, 0.052), 0.0140, 0.0150), 0.020)
        # Ankle bones, heel, the arch, the ball, and the cords along the top of the foot.
        d = smin(d, length(Q - (an + V(-0.031, -0.006, -0.010) * lg)) - 0.0110, 0.012)
        d = smin(d, length(Q - (an + V(0.031, 0.006, -0.020) * lg)) - 0.0105, 0.012)
        d = smin(d, ell(Q, V(an[0], an[1] + 0.018 * ft, 0.032 * ft), (0.0290 * ft, 0.0370 * ft, 0.034 * ft)), 0.030)
        ball = V(to[0], to[1] + 0.046 * ft, 0.024 * ft)
        d = smin(d, chain(Q, [an + V(0, 0.0, -0.022), an + V(0.0, -0.050 * ft, -0.046), ball], [0.0330 * ft, 0.0270 * ft, 0.0215 * ft], 0.02), 0.020)
        d = smin(d, ell(Q, ball, (0.0460 * ft, 0.040 * ft, 0.0225 * ft)), 0.016)
        for j in range(5):
            u = j / 4.0
            x = to[0] + (-0.034 + 0.068 * u) * ft
            r = (0.0145 - 0.0060 * u) * ft
            y0, y1 = ball[1] - (0.018 - 0.012 * u) * ft, to[1] - (0.018 - 0.040 * u * u) * ft
            d = smin(d, chain(Q, [V(x * 0.98 + 0.002, y0 + 0.02 * ft, 0.026 * ft), V(x, (y0 + y1) / 2, r * 1.55), V(x, y1, r * 0.92)], [r * 0.86, r * 0.92, r * 0.90], 0.004), 0.0045)
            d = crease(Q, d, [an + V((-0.018 + 0.036 * u) * ft, -0.055 * ft, -0.020), V(x, y0, 0.036 * ft)], 0.0042, -0.0016 * bone)
        return smax(d, -Q[:, 2], 0.008)

    hand_z = wr[2] - 0.03

    def f(Pt):
        Q = mirrored(np.asarray(Pt, float))
        d = within(Q, (0, -0.16, hp[2] - 0.13), (0.24 * max(cw, hw), 0.18, nk[2] + 0.13), torso, 0.08)
        d = smin(d, within(Q, (sh[0] - 0.06, -0.10, hand_z), (wr[0] + 0.06, 0.12, sh[2] + 0.07), arm), 0.024)
        # The skin from the ribs to the arm, front and back of the armpit.
        web = np.minimum(cap(Q, up + V(0.105 * cw, -0.046, -0.040), sh + V(0.004, -0.018, -0.045), 0.022, 0.014), cap(Q, ch + V(0.108 * cw, 0.044, 0.030), sh + V(0.004, 0.024, -0.052), 0.028, 0.016))
        web = np.minimum(web, cap(Q, up + V(0.110 * cw, 0.030, 0.0), sh + V(-0.010, 0.016, 0.0), 0.040, 0.030))
        d = smin(d, web, 0.030)
        return smin(d, within(Q, (0, -0.24, 0), (hj[0] + 0.12, 0.14, hj[2] + 0.24), leg, 0.08), 0.048)
    # The parts by themselves, on the left side (mirrored()), for a body put together otherwise.
    f.torso, f.arm, f.leg = torso, arm, leg
    return f


# ---------------------------------------------------------------- the head

HINGE = V(0.0, 0.006, -0.020)


def about_hinge(Q, a):
    """Turn points about the jaw's hinge: down by angle a."""
    c, s = math.cos(a), math.sin(a)
    y, z = Q[:, 1] - HINGE[1], Q[:, 2] - HINGE[2]
    return np.stack([Q[:, 0], HINGE[1] + c * y - s * z, HINGE[2] + s * y + c * z], 1)


def jaw_at(p, g):
    """Where a point on the shut jaw is once it has dropped."""
    a = -g.get("gape", 0.40)
    p = np.asarray(p, float).reshape(1, 3)
    q = about_hinge(p, -a)[0]
    return q + V(0, -g.get("jut", 0.010), -g.get("drop", 0.010))


def lips(g):
    """The lines of the lips, from the middle out: drawn back off the teeth."""
    up = [V(0, -0.0815, -0.0525), V(0.0100, -0.0800, -0.0520), V(0.0200, -0.0720, -0.0555), V(0.0285, -0.0560, -0.0640)]
    low = [V(0, -0.0790, -0.0850), V(0.0105, -0.0765, -0.0845), V(0.0200, -0.0680, -0.0815), V(0.0285, -0.0540, -0.0730)]
    return up, [jaw_at(p, g) for p in low]


def teeth(Pt, g):
    """What teeth are left ("gone" are missing: 1 to 16, the upper row first)."""
    x_ = np.abs(Pt[:, 0])
    Q = np.stack([x_, Pt[:, 1], Pt[:, 2]], 1)
    right = Pt[:, 0] < 0
    out = np.full(len(Pt), 0.05)
    near = (x_ < 0.045) & (Pt[:, 1] < -0.02) & (Pt[:, 2] < -0.03)
    if not near.any():
        return out
    q, r = Q[near], right[near]
    best = np.full(len(q), 0.05)
    gone = g.get("gone", (2, 9))
    tilt = frame((0, math.sin(g.get("gape", 0.40)), math.cos(g.get("gape", 0.40))))
    n = 0
    for arch, sgn, R in ((lips(g)[0], -1.0, None), (lips(g)[1], 1.0, tilt)):
        for k, x in enumerate((0.0046, 0.0136, 0.0212, 0.0262)):
            n += 1
            i = np.interp(x, [p[0] for p in arch], range(4))
            a = np.array([np.interp(i, range(4), [p[c] for p in arch]) for c in range(3)]) + V(-0.0004 * k, 0.0062, 0)
            for s in (0, 1):
                if n * 2 - 1 + s in gone:
                    continue
                long_ = (0.0092, 0.0084, 0.0090, 0.0068)[k] * (1.0 + 0.10 * (((n * 5 + s * 3) % 4) - 1.5))
                t = ell(q, a + V(0, 0, sgn * (0.0025 + long_ * 0.55)), (0.0044 - 0.0003 * k, 0.0034, long_), R)
                best = np.where(r == bool(s), np.minimum(best, t), best)
    out[near] = best
    return out


def head_field(g):
    """A dead man's head, in head space (keeper_heads.py: the origin between the pupils, -y
    ahead, z up, metres): the skull's own shape under skin with nothing left behind it,
    sockets, a nose going, the jaw fallen open on a dark mouth, the lips drawn off the teeth.
    g: "gape" (radians), "gaunt", "long" (the lower face stretched), "fat", "nose" (0 gone,
    1 whole), "brow", "ears"."""
    gape, drop, jut = g.get("gape", 0.40), g.get("drop", 0.010), g.get("jut", 0.010)
    gaunt, fat = g.get("gaunt", 1.0), g.get("fat", 0.0)
    nose, brow = g.get("nose", 0.7), g.get("brow", 1.0)
    wide = g.get("wide", 1.0)
    look = {"wide": 1.0}
    lower = [V(0.0585, 0.010, -0.024), V(0.0500, -0.002, -0.066), V(0.0300, -0.042, -0.0905), V(0.0095, -0.064, -0.0975)]

    def f(Pt):
        Pt = np.asarray(Pt, float)
        Q = np.stack([(np.sqrt(Pt[:, 0] ** 2 + 0.0025 ** 2) - 0.0025) / wide, Pt[:, 1], Pt[:, 2]], 1)
        J = about_hinge(Q + V(0, jut, drop), -gape)       # in the jaw's own place, shut
        d = KH.skull(Q, look)
        # The upper jaw, the cheekbones, the brow.
        d = smin(d, ell(Q, (0, -0.030, -0.028), (0.0470, 0.0490, 0.0420)), 0.026)
        d = smin(d, ell(Q, (0, -0.0520, -0.0480), (0.0310, 0.0300, 0.0165)), 0.014)
        d = smin(d, ell(Q, (0, 0.0060, -0.0620), (0.0440, 0.0360, 0.0520)), 0.020)
        d = smin(d, chain(Q, [V(0.027, -0.0665, -0.0275), V(0.0460, -0.0560, -0.0245), V(0.0600, -0.034, -0.0170), V(0.0680, -0.004, -0.0110)], [0.0080, 0.0098, 0.0082, 0.0055], 0.01), 0.011)
        d = smin(d, chain(Q, [V(0.0060, -0.0750, 0.0120), V(0.0270, -0.0765, 0.0190), V(0.0480, -0.0590, 0.0130), V(0.0560, -0.046, -0.004)], [0.0072 * brow, 0.0084 * brow, 0.0074, 0.0058], 0.01), 0.011)
        # Temples and cheeks fallen in; or puffed out.
        d = dent(Q, d, (0.0720, -0.0300, 0.0240), (0.020, 0.030, 0.030), 0.0070 * gaunt)
        if fat:
            d = smin(d, ell(Q, (0.040, -0.036, -0.050), (0.030, 0.036, 0.030)), 0.02)
        # The sockets, deep and tilted, the eyeball sunk in each.
        d = smax(d, -ell(Q, (0.0315, -0.0860, -0.0015), (0.0205, 0.0350, 0.0150)), 0.009)
        ball = length(Q - V(0.0315, -0.0500, -0.0010)) - 0.0126
        lid = smax(length(Q - V(0.0315, -0.0500, -0.0010)) - 0.0146, np.abs(Q[:, 2] - 0.0004 + 0.10 * (Q[:, 0] - 0.0315)) * -1.0 + 0.0042, 0.002)
        lid = np.maximum(lid, Q[:, 1] + 0.036)
        d = smin(np.minimum(d, ball), lid, 0.003)
        # The nose: a thin ridge of bone, and what's left of the rest of it.
        d = smin(d, chain(Q, [V(0, -0.0720, 0.0100), V(0, -0.0835, -0.0080), V(0, -0.0850 - 0.0080 * nose, -0.0140 - 0.0100 * nose)], [0.0050, 0.0052, 0.0050], 0.004), 0.009)
        if nose > 0.05:
            d = smin(d, ell(Q, (0, -0.0850 - 0.0060 * nose, -0.0385), (0.0095, 0.0110 * nose, 0.0080)), 0.006)
            d = smin(d, ell(Q, (0.0105, -0.0810, -0.0410), (0.0060, 0.0095, 0.0068)), 0.005)
        hole = ell(Q, (0.0050 - 0.0008 * (1.0 - nose), -0.0880, -0.0440 + 0.0060 * nose + 0.0095 * (1.0 - nose)), (0.0040 + 0.0035 * (1.0 - nose), 0.0110 + 0.008 * (1.0 - nose), 0.0055 + 0.0095 * (1.0 - nose)))
        d = smax(d, -hole, 0.003)
        # The jaw, and the skin of the cheek drawn down to it from the cheekbone.
        jw = chain(J, lower, [0.0100, 0.0125, 0.0122, 0.0140], 0.012)
        jw = smin(jw, ell(J, (0, -0.0640, -0.0950), (0.0165, 0.0135, 0.0135)), 0.012)
        jw = smin(jw, ell(J, (0, -0.0400, -0.0880), (0.0260, 0.0300, 0.0085)), 0.010)
        jw = smin(jw, chain(J, [V(0, -0.0680, -0.0840), V(0.0150, -0.0630, -0.0835), V(0.0275, -0.0470, -0.0800)], [0.0085, 0.0085, 0.0080], 0.01), 0.010)
        if fat:
            jw = smin(jw, ell(J, (0.018, -0.030, -0.104), (0.040, 0.042, 0.026)), 0.03)
            jw = smin(jw, ell(J, (0.046, -0.026, -0.078), (0.026, 0.034, 0.028)), 0.022)
        d = smin(d, jw, 0.010)
        thin = 0.0042 + 0.006 * fat
        for a, b, r in ((V(0.0640, 0.004, -0.018), lower[1], 1.5), (V(0.0600, -0.018, -0.020), V(0.0460, -0.016, -0.075), 1.0), (V(0.0530, -0.036, -0.0240), V(0.0385, -0.031, -0.0830), 0.85)):
            b = jaw_at(b, g)
            mid = (a + b) / 2 - V(0.0060 * gaunt - 0.010 * fat, -0.003, 0)
            d = smin(d, chain(Q, [a, mid, b], [thin * r * 1.3, thin * r, thin * r * 1.2], 0.012), 0.013)
        # The mouth: a hollow between the two jaws, and the lips' dried rims.
        lipU, lipL = lips(g)
        hollow = 0.5 * (lipU[0] + lipL[0]) + V(0, 0.028, 0.0)
        tall = 0.5 * (lipU[0][2] - lipL[0][2])
        cave = ell(Q, hollow, (0.0245, 0.0520, max(0.006, tall - 0.0050)), frame((0, math.sin(gape * 0.5), 1.0)))
        d = smax(d, -cave, 0.004)
        d = smin(d, chain(Q, lipU, [0.0034, 0.0036, 0.0034, 0.0030], 0.003), 0.0045)
        d = smin(d, chain(Q, lipL, [0.0042, 0.0040, 0.0034, 0.0030], 0.003), 0.0045)
        # Teeth, long at the gum and some missing; the tongue swollen black behind them.
        d = smin(d, teeth(Pt / V(wide, 1, 1), g), 0.0012)
        tg = jaw_at((0, -0.036, -0.0790), g)
        d = smin(d, ell(Q, tg, (0.0155, 0.0290, 0.0085), frame((0, math.sin(gape * 0.9), 1.0))), 0.004)
        # Lines: from the nose to the mouth, round the sockets, the brow drawn up.
        d = groove(Q, d, [V(0.0160, -0.0800, -0.0400), V(0.0270, -0.0705, -0.0520), V(0.0345, -0.0560, -0.0640)], 0.0040, 0.0032)
        d = groove(Q, d, [V(0.0150, -0.0700, -0.0170), V(0.0310, -0.0680, -0.0225), V(0.0480, -0.0540, -0.0170)], 0.0028, 0.0026)
        for z in (0.038, 0.049, 0.061):
            y = -0.0790 + 0.55 * max(0.0, z - 0.040)
            d = groove(Q, d, [V(0, y, z), V(0.022, y + 0.0035, z + 0.003), V(0.040, y + 0.0150, z - 0.002)], 0.0026, 0.0018, (0, 0.5))
        d = groove(Q, d, [V(0.0040, -0.0800, 0.0080), V(0.0062, -0.0790, 0.0290)], 0.0022, 0.0026, (0, 0.5))
        if g.get("ears", 1.0):
            a = 0.32
            R = np.array([[math.cos(a), -math.sin(a), 0], [math.sin(a), math.cos(a), 0], [0, 0, 1.0]])
            q = (Q - V(0.0735, 0.016, -0.014)) @ R
            ear = ell(q, (0, 0, 0), (0.0036, 0.0145, 0.0260))
            rim = chain(q, [V(0.001, -0.0105, 0.002), V(0.003, -0.0105, 0.016), V(0.004, 0.000, 0.0255), V(0.0045, 0.0125, 0.018), V(0.004, 0.0135, 0.002), V(0.002, 0.004, -0.018), V(0.001, -0.004, -0.0245)],
                        [0.0022, 0.0025, 0.0028, 0.0028, 0.0026, 0.0026, 0.0040], 0.003)
            ear = smax(smin(ear, rim, 0.003), -ell(q, (0.0060, -0.003, -0.002), (0.0050, 0.0060, 0.0100)), 0.002)
            d = smin(d, ear, 0.006)
        return d
    return f


# ---------------------------------------------------------------- hands

class Hand:
    """One hand on the skeleton's joints: a palm, four fingers of three joints curling in a
    little, a thumb, long nails. `k` its size, `long_` how long the fingers are against it,
    `bony` how thin between the joints, `curl` 0 (straight) to 1."""

    def __init__(self, P, side, k=1.0, long_=1.0, bony=0.6, curl=0.5, nail=0.010, spread=0.09):
        sx = 1.0 if side == "L" else -1.0
        W, K, T = arr(P["wrist." + side]), arr(P["hand." + side]), arr(P["thumb." + side])
        d = (K - W) / np.linalg.norm(K - W)
        a = V(0, -1, 0) - d * -d[1]
        a /= np.linalg.norm(a)
        n = np.cross(d, a) * sx
        self.W, self.K, self.d, self.a, self.n, self.k, self.bony, self.side = W, K, d, a, n, k, bony, side
        self.R = np.stack([a, n, d], 1)
        self.palm = np.linalg.norm(K - W)
        self.digits = []
        for j in range(4):
            u = 1.5 - j
            L = (0.082, 0.093, 0.087, 0.068)[j] * k * long_
            base = K + a * (u * 0.0205 * k) - d * 0.0035 * k * abs(u - 0.4)
            e = d + a * (spread * u)
            c = curl * (0.85 + 0.12 * ((j * 7) % 3))
            p1 = base + e * (L * 0.44) + n * (L * 0.06 * c)
            v2 = e * (1.0 - 0.30 * c) + n * (0.75 * c)
            p2 = p1 + v2 / np.linalg.norm(v2) * (L * 0.32)
            v3 = e * (1.0 - 0.65 * c) + n * (1.10 * c)
            v3 /= np.linalg.norm(v3)
            p3 = p2 + v3 * (L * 0.24)
            r = (0.0098, 0.0100, 0.0098, 0.0086)[j] * k
            self.digits.append(([base, p1, p2, p3], [r, r * 0.94, r * 0.86, r * 0.72], v3))
        tb = W + d * 0.022 * k + a * 0.020 * k + n * 0.004
        tt = W + (T - W) * (0.75 + 0.45 * long_) * k + a * 0.014 * k + n * 0.012 * k
        tm = (tb + tt) / 2 + (a * 0.012 + n * 0.001) * k
        v = (tt - tm) / np.linalg.norm(tt - tm)
        self.thumb = ([tb, tm, tt], [0.0140 * k, 0.0112 * k, 0.0085 * k], v)
        self.nail = nail
        pts = np.array([W] + [q for D in self.digits for q in D[0]] + self.thumb[0])
        self.lo, self.hi = pts.min(0) - 0.03, pts.max(0) + 0.03

    def field(self, Q):
        """The hand, open at the wrist (it is to be run together with an arm)."""
        W, K, d, a, n, k = self.W, self.K, self.d, self.a, self.n, self.k
        mid = (W + K) / 2
        q = chain(Q, [W - d * 0.010, W + d * 0.012], [0.0200 * k, 0.0205 * k])
        q = smin(q, S.box(Q, mid + d * 0.006, (0.0365 * k, 0.0105 * k, self.palm * 0.46), 0.010 * k, self.R), 0.016)
        q = smin(q, ell(Q, W + d * self.palm * 0.40 + a * 0.020 * k + n * 0.009 * k, (0.0150 * k, 0.0100 * k, 0.026 * k), self.R), 0.010)
        web = np.interp((Q - K) @ d / k, (0.0, 0.010, 0.020, 0.030), (0.0070, 0.0050, 0.0026, 0.0012))
        fg = None
        for pts, rs, _ in self.digits:
            one = None
            for i in range(3):
                # Thin between the joints, a knuckle at each.
                c, h = (pts[i] + pts[i + 1]) / 2, np.linalg.norm(pts[i + 1] - pts[i]) / 2
                s, t = S.seg(Q, pts[i], pts[i + 1])
                r = rs[i] + (rs[i + 1] - rs[i]) * t
                one_ = s - r * (1.0 - 0.30 * self.bony * np.sin(np.pi * np.clip(t, 0, 1)) ** 2)
                one = one_ if one is None else smin(one, one_, 0.003)
            for i in (0, 1, 2):
                one = smin(one, length(Q - pts[i] + n * 0.0030 * k) - rs[i] * (0.74 + 0.10 * self.bony), 0.004)
            fg = one if fg is None else smin(fg, one, web)
        q = smin(q, fg, 0.006)
        for pts, rs, _ in self.digits:
            s0 = W + (pts[0] - W) * 0.34
            q = groove(Q, q, [s0 - n * 0.011 * k, pts[0] - n * 0.011 * k], 0.0036, -0.0026 * self.bony, (0.5, 0))
        pts, rs, _ = self.thumb
        q = smin(q, chain(Q, pts, rs, 0.004), 0.007)
        # Nails, long and split.
        for pts, rs, v in self.digits + [self.thumb]:
            back = -n if len(pts) == 4 else a
            b0 = pts[-1] + back * rs[-1] * 0.62 - v * 0.004 * k
            q = smin(q, chain(Q, [b0, b0 + v * (0.006 * k + self.nail * 0.55), b0 + v * (0.006 * k + self.nail) - back * self.nail * 0.28], [0.0038 * k, 0.0034 * k, 0.0010]), 0.0012)
        return q

    def nails(self, Q):
        """How much of a nail each point is."""
        out = np.zeros(len(Q))
        for pts, rs, v in self.digits + [self.thumb]:
            back = -self.n if len(pts) == 4 else self.a
            b0 = pts[-1] + back * rs[-1] * 0.62 - v * 0.004 * self.k
            s, _ = S.seg(Q, b0, b0 + v * (0.006 * self.k + self.nail) - back * self.nail * 0.2)
            out = np.maximum(out, step(0.0062 * self.k, 0.0044 * self.k, s) * step(-0.0010, 0.0016, (Q - pts[-1]) @ back - rs[-1] * 0.30))
        return out

    def weights(self, Q):
        """(n, 4): how much of the hand, the fingers, the thumb and the forearm moves each
        point."""
        k = self.k
        df = np.min([chain(Q, pts, rs) for pts, rs, _ in self.digits], 0)
        tp, tr, _ = self.thumb
        dt = chain(Q, tp, tr)
        along = (Q - self.K) @ self.d
        fi = np.where(df < dt, np.clip((along / k + 0.016) / 0.036, 0, 1), 0.0)
        _, u = line_dist(Q, [self.W + self.a * 0.010 * k] + tp)
        th = np.clip((u - 0.12) / 0.55, 0, 1) * np.clip(1.0 - dt / (0.030 * k), 0, 1)
        fi = fi * (1.0 - th)
        arm = np.clip((0.014 - (Q - self.W) @ self.d) / 0.050, 0, 1) * (1.0 - th)
        return np.stack([np.clip(1.0 - fi - th - arm, 0, 1), fi, th, arm], 1)


# ---------------------------------------------------------------- materials

class Mix:
    """Building a material's colour, its height and its roughness up together, layer on
    layer. What is worked out on the sculpture itself comes in through its "mask" colours:
    red where the skin has gone, green where weed has taken, blue where it is wrinkled."""

    def __init__(self, name, colour, rough):
        import build_keepers as K
        self.K = K
        m = self.m = bpy.data.materials.new(name)
        m.use_nodes = True
        self.nt = m.node_tree
        self.bsdf = self.nt.nodes["Principled BSDF"]
        self.coord = self.nt.nodes.new("ShaderNodeTexCoord").outputs["Object"]
        self.uv = self.node("ShaderNodeUVMap", uv_map="cloth").outputs[0]
        sp = self.node("ShaderNodeSeparateXYZ")
        self.nt.links.new(self.uv, sp.inputs[0])
        self.u, self.v = self.n(sp.outputs[0]), self.n(sp.outputs[1])
        mk = self.node("ShaderNodeVertexColor", layer_name="mask")
        sc = self.node("ShaderNodeSeparateColor")
        self.nt.links.new(mk.outputs["Color"], sc.inputs[0])
        self.raw, self.weed, self.wrinkle = (self.n(sc.outputs[i]) for i in range(3))
        self.col = self.rgb(colour)
        self.rough = self.n(0.0) + rough
        self.bumps = []

    def node(self, kind, **kw):
        n = self.nt.nodes.new(kind)
        for k, v in kw.items():
            setattr(n, k, v)
        return n

    def n(self, v):
        return self.K.N(self.nt, v)

    def rgb(self, c):
        o = self.node("ShaderNodeRGB").outputs[0]
        o.default_value = self.K.lin(c)
        return o

    def noisy(self, scale, detail=2.0, stretch=None, src=None, bend=0.0):
        n = self.node("ShaderNodeTexNoise")
        n.inputs["Scale"].default_value = scale
        n.inputs["Detail"].default_value = detail
        n.inputs["Distortion"].default_value = bend
        src = src or self.coord
        if stretch:
            mp = self.node("ShaderNodeMapping")
            mp.inputs["Scale"].default_value = stretch
            self.nt.links.new(src, mp.inputs["Vector"])
            src = mp.outputs[0]
        self.nt.links.new(src, n.inputs["Vector"])
        return self.n(n.outputs["Fac"])

    def cells(self, scale, bend=0.03, wander=9.0, feature='DISTANCE_TO_EDGE'):
        """How far each point is from the walls between scattered cells, the walls bent."""
        w = self.node("ShaderNodeTexNoise")
        w.inputs["Scale"].default_value = wander
        w.inputs["Detail"].default_value = 3.0
        self.nt.links.new(self.coord, w.inputs["Vector"])
        s = self.node("ShaderNodeVectorMath", operation='SUBTRACT')
        self.nt.links.new(w.outputs["Color"], s.inputs[0])
        s.inputs[1].default_value = (0.5, 0.5, 0.5)
        k = self.node("ShaderNodeVectorMath", operation='SCALE')
        self.nt.links.new(s.outputs[0], k.inputs[0])
        k.inputs["Scale"].default_value = bend
        a = self.node("ShaderNodeVectorMath", operation='ADD')
        self.nt.links.new(self.coord, a.inputs[0])
        self.nt.links.new(k.outputs[0], a.inputs[1])
        v = self.node("ShaderNodeTexVoronoi", feature=feature)
        v.inputs["Scale"].default_value = scale
        self.nt.links.new(a.outputs[0], v.inputs["Vector"])
        return self.n(v.outputs["Distance"])

    def over(self, c, fac, rough=None):
        """Lay a colour (or a colour socket) over what's there."""
        n = self.node("ShaderNodeMix", data_type='RGBA')
        socks = {k: next(s for s in n.inputs if s.name == k and s.type == 'RGBA') for k in ("A", "B")}
        f = next(s for s in n.inputs if s.name == "Factor" and s.type == 'VALUE')
        if hasattr(fac, "v"):
            self.nt.links.new(fac.v, f)
        else:
            f.default_value = fac
        self.nt.links.new(self.col, socks["A"])
        self.nt.links.new(self.rgb(c) if isinstance(c, tuple) else c, socks["B"])
        self.col = next(o for o in n.outputs if o.type == 'RGBA')
        if rough is not None:
            self.rough = self.rough * (self.n(1.0) - fac if not hasattr(fac, "v") else fac * -1.0 + 1.0) + (fac * rough if hasattr(fac, "v") else fac * rough)

    def times(self, k):
        """Darken or lighten by a number socket."""
        c = self.node("ShaderNodeCombineColor")
        for i in range(3):
            self.nt.links.new(k.v, c.inputs[i])
        n = self.node("ShaderNodeMix", data_type='RGBA', blend_type='MULTIPLY')
        next(s for s in n.inputs if s.name == "Factor" and s.type == 'VALUE').default_value = 1.0
        a, b = (next(s for s in n.inputs if s.name == q and s.type == 'RGBA') for q in ("A", "B"))
        self.nt.links.new(self.col, a)
        self.nt.links.new(c.outputs[0], b)
        self.col = next(o for o in n.outputs if o.type == 'RGBA')

    def bump(self, h, deep):
        self.bumps.append((h, deep))

    def done(self):
        t = self.node("ShaderNodeVertexColor", layer_name="tone")
        n = self.node("ShaderNodeMix", data_type='RGBA', blend_type='MULTIPLY')
        next(s for s in n.inputs if s.name == "Factor" and s.type == 'VALUE').default_value = 1.0
        a, b = (next(s for s in n.inputs if s.name == q and s.type == 'RGBA') for q in ("A", "B"))
        self.nt.links.new(self.col, a)
        self.nt.links.new(t.outputs["Color"], b)
        self.nt.links.new(next(o for o in n.outputs if o.type == 'RGBA'), self.bsdf.inputs["Base Color"])
        self.nt.links.new(self.rough.max(0.08).min(1.0).v, self.bsdf.inputs["Roughness"])
        nrm = None
        for h, deep in self.bumps:
            q = self.node("ShaderNodeBump")
            q.inputs["Distance"].default_value = deep
            self.nt.links.new(h.v, q.inputs["Height"])
            if nrm is not None:
                self.nt.links.new(nrm, q.inputs["Normal"])
            nrm = q.outputs[0]
        if nrm is not None:
            self.nt.links.new(nrm, self.bsdf.inputs["Normal"])
        return self.m


WEED = (0.135, 0.145, 0.060)


def grown(x, much=1.0):
    """Weed and slime taken hold, where the mask is green."""
    k = (x.weed + (x.noisy(26.0, 3.0) - 0.5) * 0.9).step(0.42, 0.62) * much
    x.over(WEED, k * 0.80, rough=0.46)
    x.over((0.215, 0.195, 0.085), k * x.noisy(60.0, 3.0).step(0.45, 0.70) * 0.6)
    x.bump(k * x.noisy(80.0, 3.0), 0.0014)


def skin(name="skin", pale=(0.585, 0.590, 0.515), grey=(0.375, 0.405, 0.365), livid=(0.300, 0.235, 0.300), vein=(0.135, 0.125, 0.175),
         flesh=(0.245, 0.058, 0.044), veins=1.0, blotch=1.0, wet=0.42):
    """Skin that's been in the sea: grey-green and pale, blotched where the blood has
    settled, the veins showing dark through it, slipped off the flesh in places."""
    x = Mix(name, pale, wet)
    x.over(grey, x.noisy(6.0, 4.0, bend=0.6).step(0.36, 0.64))
    x.over(livid, x.noisy(4.2, 5.0, bend=0.9).step(0.50, 0.68) * 0.70 * min(1.0, blotch))
    x.over((0.33, 0.345, 0.205), x.noisy(9.0, 4.0, bend=0.4, stretch=(1.0, 1.0, 0.6)).step(0.52, 0.72) * 0.50)
    # Veins: wandering down the limbs, thick ones and threads, only here and there.
    where = x.noisy(3.4, 2.0).step(0.42, 0.60)
    v1 = (x.noisy(11.0, 2.0, (1.0, 1.0, 0.50), bend=1.1) * 2.0 - 1.0).abs().step(0.030, 0.004) * where
    v2 = (x.noisy(27.0, 2.0, (1.0, 1.0, 0.60), bend=1.4) * 2.0 - 1.0).abs().step(0.045, 0.006) * where * 0.6
    vv = v1.max(v2) * veins
    x.over(vein, vv * 0.50)
    x.bump(vv, 0.0009)
    # Pores and specks, fine wrinkles, and the deep ones of skin long in water.
    x.times(x.noisy(150.0, 2.0) * 0.30 + 0.85)
    x.bump(x.noisy(300.0, 2.0), 0.0005)
    x.bump(x.noisy(60.0, 3.0), 0.0014)
    wr = ((x.noisy(1.0, 3.0, (75.0, 75.0, 34.0), bend=0.6) * 2.0 - 1.0).abs()).step(0.0, 0.20)
    x.bump(wr * x.wrinkle + (x.wrinkle * -1.0 + 1.0), 0.0030)
    x.over(grey, (wr * -1.0 + 1.0) * x.wrinkle * 0.6)
    x.over((0.72, 0.74, 0.66), x.wrinkle * wr * 0.45)
    # Where the skin has slipped: a pale rolled edge, then wet flesh, darker deeper in.
    edge = x.raw + (x.noisy(24.0, 4.0) - 0.5) * 0.75
    lip = edge.step(0.36, 0.47)
    bare = edge.step(0.48, 0.54)
    x.over((0.60, 0.56, 0.44), lip * 0.55, rough=0.5)
    x.over(flesh, bare * 0.96, rough=0.22)
    x.over((0.095, 0.022, 0.026), bare * x.noisy(38.0, 3.0).step(0.40, 0.62) * 0.85)
    x.over((0.62, 0.50, 0.30), bare * x.noisy(1.0, 2.0, (150.0, 150.0, 22.0)).step(0.60, 0.72) * 0.55)
    x.bump(lip * 0.5 - bare, 0.0026)
    x.bump(bare * x.noisy(1.0, 3.0, (120.0, 120.0, 30.0)), 0.0022)
    x.rough = x.rough - x.noisy(8.0, 3.0).step(0.45, 0.65) * 0.14 + x.noisy(120.0, 1.0) * 0.10
    grown(x)
    return x.done()


def wool(name, colour, dark, rib=0.0062, rough=0.78):
    """Sodden knitting: ribs and stitches, stretched and matted, stained green low down."""
    x = Mix(name, colour, rough)
    k = math.pi / rib
    bend = (x.noisy(9.0, 2.0) - 0.5) * 0.030
    ribs = ((x.u + bend) * k).sin().abs().step(0.05, 0.85)
    st = (((x.v + bend) * (2.0 * math.pi / 0.0075) + ((x.u + bend) * k).sin() * 1.4).sin() * 0.5 + 0.5)
    h = ribs * (st * 0.35 + 0.65)
    x.over(dark, (h * -1.0 + 1.0) * 0.75)
    x.over(tuple(q * 1.35 + 0.015 for q in colour), x.noisy(11.0, 4.0).step(0.50, 0.70) * 0.45)
    x.over((0.19, 0.20, 0.13), x.noisy(5.0, 4.0, bend=0.5).step(0.52, 0.70) * 0.55)
    x.over((0.46, 0.46, 0.40), x.noisy(1.0, 4.0, (30.0, 30.0, 6.0)).step(0.62, 0.78) * 0.28)
    x.bump(h, 0.0022)
    x.bump(x.noisy(60.0, 3.0), 0.0020)
    x.rough = x.rough - x.noisy(7.0, 2.0).step(0.45, 0.65) * 0.16
    grown(x)
    return x.done()


def canvas(name, colour, dark, rough=0.74, mud=0.6):
    """Wet working cloth: a coarse weave, creases, mud and salt dried in tide lines."""
    x = Mix(name, colour, rough)
    x.over(dark, x.noisy(3.6, 3.0, bend=0.4).step(0.34, 0.72) * 0.75)
    x.over((0.125, 0.105, 0.072), x.noisy(7.0, 3.0).step(0.46, 0.76) * mud)
    x.over((0.36, 0.35, 0.29), (x.noisy(3.4, 4.0, bend=1.2) * 2.0 - 1.0).abs().step(0.045, 0.0) * 0.30)
    w = x.noisy(230.0, 1.0)
    x.times(w * 0.36 + 0.82)
    x.bump(w, 0.0008)
    cr = (x.noisy(1.0, 3.0, (30.0, 30.0, 12.0), bend=0.5) * 2.0 - 1.0).abs().step(0.0, 0.28)
    x.bump(cr, 0.0011)
    x.bump(x.noisy(1.0, 2.0, (22.0, 22.0, 6.0)), 0.0022)
    x.rough = x.rough - x.noisy(6.0, 2.0).step(0.45, 0.65) * 0.18
    grown(x)
    return x.done()


def oilskin(name, colour=(0.490, 0.400, 0.150), old=(0.290, 0.240, 0.110), rough=0.38):
    """Oiled canvas gone to cracks and scabs, still running with water."""
    x = Mix(name, colour, rough)
    x.over(old, x.noisy(5.0, 5.0, bend=0.7).step(0.40, 0.66) * 0.85)
    x.over((0.085, 0.075, 0.045), x.noisy(9.0, 5.0, bend=0.5).step(0.56, 0.72) * 0.8, rough=0.55)
    runs = x.noisy(1.0, 3.0, (42.0, 42.0, 4.5)).step(0.54, 0.70)
    x.over((0.13, 0.125, 0.065), runs * 0.55)
    cr = x.cells(64.0, 0.02, 30.0).step(0.0, 0.060).max(x.noisy(6.0, 3.0).step(0.60, 0.48))
    x.times(cr * 0.24 + 0.76)
    x.bump(cr, 0.0007)
    x.bump((x.noisy(1.0, 3.0, (20.0, 20.0, 9.0), bend=0.4) * 2.0 - 1.0).abs().step(0.0, 0.25), 0.0016)
    x.bump(x.noisy(80.0, 2.0), 0.0007)
    x.rough = x.rough + x.noisy(14.0, 4.0).step(0.42, 0.62) * 0.26
    grown(x)
    return x.done()


def leather(name="boot", colour=(0.085, 0.085, 0.082), rough=0.34):
    x = Mix(name, colour, rough)
    x.over((0.175, 0.170, 0.150), x.noisy(14.0, 5.0).step(0.54, 0.74) * 0.6, rough=0.6)
    x.bump((x.noisy(20.0, 3.0) * 2.0 - 1.0).abs().step(0.0, 0.25), 0.0018)
    x.bump(x.noisy(140.0, 2.0), 0.0006)
    grown(x)
    return x.done()


def wrack(name="weed", colour=(0.245, 0.225, 0.090), dark=(0.125, 0.135, 0.058), rough=0.40):
    """Bladder wrack: leathery, wet, olive going to brown, paler down its rib."""
    x = Mix(name, colour, rough)
    x.over(dark, x.noisy(13.0, 4.0).step(0.36, 0.66) * 0.85)
    x.over((0.235, 0.155, 0.060), x.noisy(9.0, 3.0).step(0.52, 0.74) * 0.6)
    x.times(x.noisy(110.0, 2.0) * 0.40 + 0.80)
    x.bump(x.noisy(60.0, 3.0), 0.0012)
    x.rough = x.rough + x.noisy(20.0, 3.0).step(0.40, 0.66) * 0.16
    return x.done()


def hair(name="hair", colour=(0.150, 0.135, 0.105), rough=0.42):
    x = Mix(name, colour, rough)
    g = x.noisy(1.0, 3.0, (620.0, 14.0, 1.0), src=x.uv)
    x.over(tuple(q * 0.45 for q in colour), g.step(0.55, 0.32))
    x.over(tuple(min(1.0, q * 1.7 + 0.02) for q in colour), g.step(0.62, 0.78) * 0.6)
    x.bump(g, 0.0014)
    return x.done()


def barnacle(name="barnacle", colour=(0.40, 0.385, 0.320), rough=0.72):
    """Barnacle and lime: grey, fluted up the sides, stained with weed."""
    x = Mix(name, colour, rough)
    x.over((0.235, 0.225, 0.165), x.noisy(60.0, 4.0).step(0.40, 0.62) * 0.8)
    x.over((0.52, 0.50, 0.43), x.noisy(120.0, 3.0).step(0.58, 0.74) * 0.6)
    x.over((0.12, 0.14, 0.06), x.noisy(22.0, 3.0).step(0.52, 0.68) * 0.5)
    x.bump(x.noisy(160.0, 3.0), 0.0022)
    return x.done()


def bone(name="bone", colour=(0.66, 0.60, 0.44), rough=0.42):
    """Teeth and claws: yellow, darker at the root, grained."""
    x = Mix(name, colour, rough)
    x.over((0.36, 0.28, 0.16), x.noisy(70.0, 3.0).step(0.42, 0.66) * 0.7)
    x.bump(x.noisy(200.0, 2.0), 0.0006)
    return x.done()


def gore(name="maw", colour=(0.165, 0.040, 0.040), dark=(0.040, 0.014, 0.018), rough=0.30):
    """The wet inside of something."""
    x = Mix(name, colour, rough)
    x.over(dark, x.noisy(40.0, 4.0).step(0.36, 0.62) * 0.85)
    x.bump(x.noisy(70.0, 3.0), 0.0016)
    return x.done()


def plain(name, colour, rough=0.6, rag=0.25, dark=None, grain=60.0, deep=0.0015):
    """Rust, rope, cork: a colour with some grain."""
    x = Mix(name, colour, rough)
    x.over(dark or tuple(q * 0.45 for q in colour), x.noisy(grain * 0.4, 4.0).step(0.40, 0.64) * (0.4 + rag))
    x.bump(x.noisy(grain, 3.0), deep)
    grown(x)
    return x.done()


def shell(name="shell", colour=(0.215, 0.118, 0.080), dark=(0.098, 0.066, 0.058), pale=(0.470, 0.350, 0.235), film=(0.150, 0.150, 0.082), rough=0.42, grains=1.0, lime=1.0):
    """A crab's shell: blotched, every inch of it beaded with little bumps worn pale at the
    tips, filmed with weed, the lime tubes of worms wandering over it."""
    x = Mix(name, colour, rough)
    x.over(dark, x.noisy(2.4, 5.0, bend=0.8).step(0.40, 0.62) * 0.85)
    x.over(film, x.noisy(4.0, 5.0, bend=0.6).step(0.50, 0.70) * 0.60, rough=0.55)
    x.times(x.noisy(9.0, 4.0) * 0.50 + 0.75)
    g = x.cells(44.0, 0.012, 20.0, 'F1')
    f = x.cells(110.0, 0.006, 30.0, 'F1')
    x.bump(g.step(0.55, 0.12) * grains, 0.0042)
    x.bump(f.step(0.55, 0.15) * grains, 0.0016)
    x.over(pale, g.step(0.30, 0.10) * (0.55 * grains) * x.noisy(5.0, 3.0).step(0.34, 0.60))
    x.bump(x.noisy(13.0, 4.0), 0.0060)
    # Cracks worn through to the pale, old and stained.
    c = (x.noisy(3.0, 4.0, bend=0.5) * 2.0 - 1.0).abs().step(0.014, 0.003) * x.noisy(2.2, 2.0).step(0.50, 0.62)
    x.over(tuple(q * 0.35 for q in dark), c * 0.9)
    x.bump(c * -1.0 + 1.0, 0.0040)
    t = (x.noisy(5.2, 1.0, bend=2.2) * 2.0 - 1.0).abs().step(0.034, 0.016) * x.noisy(3.1, 2.0).step(0.56, 0.62) * lime
    x.over((0.50, 0.47, 0.39), t * 0.85, rough=0.75)
    x.bump(t, 0.0050)
    x.rough = x.rough + x.noisy(7.0, 4.0).step(0.42, 0.66) * 0.20 - x.noisy(3.0, 2.0).step(0.50, 0.66) * 0.10
    grown(x)
    return x.done()


def slick(name="hide", colour=(0.330, 0.150, 0.138), dark=(0.160, 0.068, 0.082), pale=(0.560, 0.420, 0.365), spots=(0.095, 0.028, 0.042), rough=0.20, dots=1.0):
    """The hide of something soft and wet: flushed and blotched, freckled all over with the
    dark spots it changes colour by, fine wrinkles, the odd wart."""
    x = Mix(name, colour, rough)
    x.over(dark, x.noisy(3.0, 5.0, bend=0.9).step(0.42, 0.64) * 0.85)
    x.over(pale, x.noisy(4.6, 5.0, bend=0.7).step(0.50, 0.72) * 0.72)
    for sc, size, k in ((30.0, 0.34, 0.85), (62.0, 0.32, 0.70), (125.0, 0.34, 0.50)):
        d = x.cells(sc, 0.010, 13.0, 'F1').step(size, size * 0.62) * x.noisy(7.0, 3.0).step(0.36, 0.58)
        x.over(spots, d * k * dots)
        x.bump(d, 0.0007)
    w = (x.noisy(1.0, 3.0, (34.0, 34.0, 34.0), bend=0.8) * 2.0 - 1.0).abs().step(0.0, 0.22)
    x.bump(w, 0.0018)
    x.times(w * 0.22 + 0.80)
    x.bump(x.noisy(120.0, 2.0), 0.0006)
    x.bump(x.cells(20.0, 0.02, 9.0, 'F1').step(0.30, 0.05), 0.0034)
    x.rough = x.rough + x.noisy(11.0, 4.0).step(0.46, 0.68) * 0.20
    # Torn skin, as on the drowned.
    edge = x.raw + (x.noisy(30.0, 4.0) - 0.5) * 0.6
    x.over((0.70, 0.55, 0.50), edge.step(0.36, 0.46) * 0.6)
    x.over((0.30, 0.055, 0.060), edge.step(0.48, 0.55) * 0.95, rough=0.18)
    x.bump(edge.step(0.40, 0.55) * -1.0 + 1.0, 0.0030)
    grown(x)
    return x.done()


def eelskin(name="eel", colour=(0.150, 0.180, 0.160), dark=(0.055, 0.068, 0.066), pale=(0.440, 0.430, 0.290), rough=0.19):
    """An old conger's skin: slate going to black on the back, dirty white beneath (the mask's
    red says how far), marbled, slimed over, scratched pale."""
    x = Mix(name, colour, rough)
    x.over(dark, x.noisy(1.9, 5.0, bend=0.9).step(0.40, 0.62) * 0.85)
    x.over((0.235, 0.225, 0.120), x.noisy(3.2, 5.0, bend=0.8).step(0.52, 0.70) * 0.55)
    x.over(pale, (x.raw + (x.noisy(4.0, 5.0, bend=0.5) - 0.5) * 0.55).step(0.34, 0.66) * 0.92)
    x.over(tuple(q * 0.55 for q in pale), x.raw.step(0.4, 0.8) * x.noisy(6.0, 4.0, bend=0.7).step(0.48, 0.66) * 0.65)
    # Marbling: paler veins of colour between darker patches.
    v = x.cells(6.0, 0.10, 4.0).step(0.060, 0.010) * x.noisy(2.4, 3.0).step(0.40, 0.60)
    x.over((0.290, 0.285, 0.175), v * 0.40)
    s = (x.noisy(1.0, 3.0, (16.0, 2.2, 5.0), bend=0.3) * 2.0 - 1.0).abs().step(0.012, 0.003) * x.noisy(2.8, 2.0).step(0.54, 0.62)
    x.over((0.46, 0.44, 0.38), s * 0.7)
    x.bump(s * -1.0 + 1.0, 0.0030)
    w = (x.noisy(1.0, 3.0, (11.0, 20.0, 11.0), bend=0.6) * 2.0 - 1.0).abs().step(0.0, 0.22)
    x.bump(w, 0.0032)
    x.times(w * 0.24 + 0.80)
    x.bump(x.noisy(60.0, 3.0), 0.0016)
    x.rough = x.rough + x.noisy(5.0, 5.0).step(0.46, 0.66) * 0.22
    return x.done()
