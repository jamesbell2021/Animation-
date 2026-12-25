"""The keepers' heads: skull, face, ears and neck sculpted as one distance field, set out
from the landmarks of a real head, with what makes each of the four themselves in LOOKS.

Head space is in metres at a life-size head: the origin is between the pupils, x to the
keeper's left, -y the way they face, z up. The crown is at +0.115, the chin at -0.112.
"""

import math

import numpy as np

from sculpt import V, box, cap, chain, crease, dent, ell, line_dist, seg, smax, smin

EYE = V(0.0315, -0.0555, 0.0)
BALL = 0.0121

# What sets the four apart. Every number is how much of a feature, 1 the ordinary amount.
# Some need not be given: "full" (a rounded cheek), "jowl" (loose along the jaw), "smile"
# (the corners of the mouth, which rest turned down a little) and "rouge" (how red the lips
# are) are 0 if they aren't; "frown" (the lines between the brows) is 0.5; and a thick neck
# has an "apple" unless it is False.
LOOKS = {
    # In his sixties: gaunt, a heavy brow over deep eyes, a long bent nose, lined.
    "callum": {"wide": 1.0, "jaw": 1.0, "chin": 1.0, "brow": 1.35, "cheek": 1.15, "hollow": 1.6, "deep": 0.0035,
               "nose_len": 1.12, "nose_wide": 1.12, "nose_out": 1.15, "hump": 1.0, "lips": 0.75, "open": 0.92, "hood": 1.0,
               "age": 1.0, "neck": 1.0, "ear": 1.12},
    # Forty, a big square man: a broad jaw, wide cheekbones, a short thick nose.
    "hamish": {"wide": 1.07, "jaw": 1.24, "chin": 1.15, "brow": 1.2, "cheek": 1.2, "hollow": 0.7, "deep": 0.002,
               "nose_len": 0.98, "nose_wide": 1.25, "nose_out": 1.0, "hump": 0.35, "lips": 0.95, "open": 1.0, "hood": 0.6,
               "age": 0.4, "neck": 1.2, "ear": 1.0},
    # Thirty: an oval face, high cheekbones, a small straight nose, full lips, clear eyes.
    "mairi": {"wide": 0.950, "jaw": 0.62, "chin": 0.74, "brow": 0.12, "cheek": 0.94, "hollow": 0.0, "deep": -0.0016,
              "nose_len": 0.88, "nose_wide": 0.68, "nose_out": 0.76, "hump": 0.0, "lips": 1.28, "open": 1.22, "hood": 0.0,
              "age": 0.0, "neck": 0.76, "ear": 0.86, "mouth": 1.14, "cords": 0.08, "chest": True, "low": 0.006, "full": 1.4,
              "rouge": 1.5, "smile": 0.8, "frown": 0.0},
    # Twenty: lean, a clean angular jaw, a straight nose, a level brow.
    "ewan": {"wide": 0.97, "jaw": 0.98, "chin": 1.05, "brow": 0.8, "cheek": 0.95, "hollow": 1.0, "deep": 0.0005,
             "nose_len": 1.0, "nose_wide": 0.95, "nose_out": 1.0, "hump": 0.1, "lips": 1.05, "open": 1.18, "hood": 0.2,
             "age": 0.0, "neck": 0.95, "ear": 1.0},
}


# How far a whole smile lifts the corners of the mouth.
SMILE = 0.0030


def lids(look, x):
    """The heights of the upper and lower lid edges across an eye (x from its middle, out
    to the side): almond-shaped, highest a little toward the nose, the outer corner up."""
    u = np.clip(x / 0.0152, -1.0, 1.0)
    tilt = 0.0011 * u
    up = 0.0060 * look["open"] * np.clip(1.0 - np.abs(u + 0.12) ** 2.2, 0.0, 1.0) ** 0.8 + tilt
    lo = -0.0037 * look["open"] * np.clip(1.0 - np.abs(u - 0.1) ** 2.4, 0.0, 1.0) ** 0.8 + tilt
    return up, lo


def skull(P, look):
    """The bald head without its fine features: what hair and hats sit on."""
    Q = np.stack([(np.sqrt(P[:, 0] ** 2 + 0.0025 ** 2) - 0.0025) / look["wide"], P[:, 1], P[:, 2]], 1)
    d = ell(Q, (0, 0.021, 0.034), (0.0735, 0.0945, 0.0815))
    d = smin(d, ell(Q, (0.030, -0.030, 0.040), (0.040, 0.047, 0.044)), 0.03)
    d = smin(d, ell(Q, (0, 0.045, 0.005), (0.060, 0.060, 0.055)), 0.03)
    return d


def head_field(look):
    L = look
    J, CH, BR, CK = L["jaw"], L["chin"], L["brow"], L["cheek"]
    nl, nw, no = L["nose_len"], L["nose_wide"], L["nose_out"]
    E = EYE + V(0, L["deep"], 0)
    age = L["age"]

    mw, cords, low = L.get("mouth", 1.0), L.get("cords", 1.0), L.get("low", 0.0)
    sm = SMILE * L.get("smile", 0.0)
    def f(P):
        P = np.asarray(P, float)
        # Everything is made on one side and mirrored; the width narrows only the face.
        wide = L["wide"]
        # (rounded across the middle, so the two halves meet without a seam)
        Q = np.stack([(np.sqrt(P[:, 0] ** 2 + 0.0025 ** 2) - 0.0025) / wide, P[:, 1], P[:, 2]], 1)
        d = skull(P, look)
        # The face's block, the jaw from the ear's corner to the chin.
        face = ell(Q, (0, -0.024, -0.030), (0.0575, 0.0535, 0.072))
        d = smin(d, face, 0.03)
        gx = 0.0475 + 0.0105 * (J - 1.0) / 0.24
        jaw = chain(Q, [V(0.060, 0.012, -0.022), V(gx, -0.003, -0.066), V(0.030 * min(1.0, 0.25 + J), -0.040, -0.091 + low), V(0.010 * CH, -0.062, -0.0985 + low)],
                    [0.013, 0.0145 * min(J, 1.1), 0.0135, 0.0135], 0.012)
        d = smin(d, jaw, 0.026)
        d = smin(d, ell(Q, (0.043, -0.018, -0.046), (0.017, 0.036, 0.030)), 0.02)
        d = smin(d, ell(Q, (max(0.0, 0.026 * (CH - 0.78)), -0.0665, -0.0985 + low), (0.0135 * CH, 0.0145, 0.0125)), 0.014)
        d = smin(d, ell(Q, (0, -0.052, -0.066), (0.030, 0.029, 0.027)), 0.018)
        # Cheekbones, and the hollow under them.
        d = smin(d, chain(Q, [V(0.040, -0.0555, -0.026), V(0.0545, -0.040, -0.021), V(0.066, -0.004, -0.013)], [0.0078 * CK, 0.0082 * CK, 0.0055], 0.01), 0.022)
        d = dent(Q, d, (0.050, -0.040, -0.052), (0.022, 0.032, 0.021), 0.0026 * L["hollow"])
        d = dent(Q, d, (0.070, -0.030, 0.020), (0.018, 0.028, 0.026), 0.0025 + 0.0015 * age)
        if L.get("full"):
            d = dent(Q, d, (0.041, -0.056, -0.047), (0.019, 0.024, 0.021), -0.0042 * L["full"])
        if L.get("jowl"):
            d = dent(Q, d, (0.044, -0.036, -0.082), (0.019, 0.026, 0.017), -0.0048 * L["jowl"])
        # The brow: a level ridge (dropping toward the nose, it frowns), and the sockets
        # under it.
        d = smin(d, chain(Q, [V(0.0095, -0.0735, 0.0146), V(0.028, -0.0715, 0.0172), V(0.046, -0.056, 0.0132)],
                          [0.0062 * BR ** 0.5, 0.0072 * BR ** 0.6, 0.006], 0.01), 0.013)
        d = dent(Q, d, (0.0, -0.075, 0.0145), (0.006, 0.02, 0.006), 0.0012 * BR)
        d = smax(d, -ell(Q, (0.0305, -0.0835, -0.0005), (0.0195, 0.0195 + L["deep"], 0.0125)), 0.012)
        # The nose.
        z_tip = -0.0415 * nl
        bridge = chain(Q, [V(0, -0.0705, 0.010), V(0, -0.0795 - 0.0035 * L["hump"], -0.010), V(0, -0.0885 * no ** 0.5, z_tip + 0.004)],
                       [0.0052 * nw, 0.0056 * nw ** 0.7, 0.0068 * nw ** 0.7], 0.004)
        if no * nl > 1.1:
            # A long nose stands so far out it needs its own sides, or it is hollow behind.
            d = smin(d, chain(Q, [V(0, -0.069, -0.004), V(0, -0.077, z_tip + 0.012)], [0.0055, 0.0078], 0.004), 0.009)
        d = smin(d, bridge, 0.011)
        d = smin(d, ell(Q, (0, -0.0800, z_tip - 0.001), (0.0125 * nw, 0.0125 * no, 0.0088)), 0.006)
        d = smin(d, ell(Q, (0, -0.0915 * no ** 0.5, z_tip), (0.0086 * nw, 0.0088, 0.0080)), 0.006)
        d = smin(d, ell(Q, (0.0108 * nw, -0.0825, z_tip - 0.0036), (0.0062, 0.0098, 0.0066)), 0.0045)
        d = smax(d, -ell(Q, (0.0058 * nw, -0.0865, z_tip - 0.0108), (0.0033, 0.0058, 0.0042)), 0.0025)
        d = crease(Q, d, [V(0.0165 * nw, -0.092, z_tip + 0.003), V(0.0185 * nw, -0.079, z_tip - 0.003), V(0.0165 * nw, -0.079, z_tip - 0.010)], 0.0028, 0.0016)
        # The mouth: two lips meeting in a drawn line, turned down a touch at the corners.
        lp = L["lips"]
        mz = -0.0705
        full, Q = Q, Q / V(mw, 1, 1)
        up = chain(Q, [V(0, -0.0815, mz + 0.0036), V(0.0065, -0.0818, mz + 0.0047), V(0.0150, -0.0765, mz + 0.0026 + 0.3 * sm), V(0.0245, -0.0680, mz - 0.0008 + sm)],
                   [0.0037 * lp, 0.0040 * lp, 0.0034 * lp, 0.0016], 0.002)
        d = smin(d, up, 0.0035)
        under = chain(Q, [V(0, -0.0805, mz - 0.0050), V(0.0105, -0.0785, mz - 0.0046), V(0.0235, -0.0685, mz - 0.0018 + sm)], [0.0050 * lp, 0.0046 * lp, 0.0016], 0.002)
        d = smin(d, under, 0.0035)
        line = [V(0, -0.0865, mz - 0.0002), V(0.0075, -0.0855, mz + 0.0006), V(0.0165, -0.0800, mz - 0.0006 + 0.35 * sm), V(0.0262, -0.0705, mz - 0.0022 + sm)]
        d = crease(Q, d, line, 0.0019, 0.0032)
        d = dent(Q, d, (0.0275, -0.066, mz - 0.002 + sm), (0.004, 0.012, 0.005), 0.0016)
        d = crease(Q, d, [V(0, -0.080, mz - 0.0155), V(0.013, -0.074, mz - 0.0135)], 0.0052, 0.0030)
        Q = full
        d = crease(Q, d, [V(0, -0.0815, mz + 0.0185), V(0, -0.0835, mz + 0.009)], 0.0026, 0.0009)
        # From the nose round the mouth, under the eyes, across the forehead: deeper with age.
        d = crease(Q, d, [V(0.0205, -0.076, -0.044), V(0.030, -0.070, -0.060), V(0.034, -0.063, -0.075)], 0.0042, 0.0010 + 0.0020 * age)
        d = crease(Q, d, [V(0.0165, -0.0705, -0.0105), V(0.027, -0.0705, -0.0165), V(0.040, -0.062, -0.0145)], 0.0030, 0.0006 + 0.0016 * age)
        if age > 0.2:
            for z in (0.040, 0.051, 0.062):
                d = crease(Q, d, [V(0, -0.078, z), V(0.02, -0.076, z + 0.002), V(0.04, -0.062, z - 0.001)], 0.0021, 0.0011 * age)
            d = crease(Q, d, [V(0.0042, -0.079, 0.0095), V(0.0050, -0.078, 0.0235)], 0.0019, 0.0016 * age * L.get("frown", 0.5))
            for dz in (-0.004, 0.002, 0.008):
                d = crease(Q, d, [V(0.052, -0.050, 0.001 + dz * 0.4), V(0.064, -0.034, dz * 1.6)], 0.0017, 0.0011 * age)
        # The lids: a skin over the eyeball with an almond cut in it.
        lid = length_to(Q, E) - 0.0137
        lid = np.maximum(lid, Q[:, 1] + 0.044)
        d = smin(d, lid, 0.0045)
        ex = Q[:, 0] - E[0]
        hi, lo = lids(L, ex)
        fold = np.abs(Q[:, 2] - (hi + 0.0036)) / 0.0013
        d = d + 0.0010 * np.exp(-fold ** 2) * np.exp(-(ex / 0.013) ** 4) * (Q[:, 1] < -0.05)
        if L["hood"] > 0:
            d = smin(d, chain(Q, [V(0.021, -0.0705, 0.0088), V(0.034, -0.0705, 0.0098), V(0.0485, -0.0570, 0.0035)], [0.0025, 0.0042 * (0.7 + 0.3 * L["hood"]), 0.0028], 0.003),
                     0.006)
        slit = np.maximum(np.maximum(Q[:, 2] - hi, lo - Q[:, 2]), np.abs(ex) - 0.0152)
        # Well behind the eyeball, so no socket shows through the white of it.
        slit = np.maximum(slit, 0.0088 - length_to(Q, E))
        slit = np.maximum(slit, Q[:, 1] + 0.05)
        d = smax(d, -slit, 0.0008)
        # The ears: a dished plate with a rolled rim, a lobe, and the bowl in front.
        a = 0.32
        R = np.array([[math.cos(a), -math.sin(a), 0], [math.sin(a), math.cos(a), 0], [0, 0, 1.0]])
        er = L["ear"]
        ec = V(0.0745, 0.016, -0.016)
        q = (np.stack([Q[:, 0], Q[:, 1], Q[:, 2]], 1) - ec) @ R / er
        ear = ell(q, (0, 0, 0), (0.0040, 0.0155, 0.0270))
        rim = chain(q, [V(0.001, -0.0115, 0.002), V(0.003, -0.0115, 0.015), V(0.004, -0.004, 0.0255), V(0.0045, 0.006, 0.0265), V(0.0045, 0.0145, 0.017), V(0.004, 0.0150, 0.002), V(0.002, 0.006, -0.018), V(0.001, -0.004, -0.0265)],
                    [0.0020, 0.0025, 0.0028, 0.0028, 0.0028, 0.0026, 0.0028, 0.0046], 0.003)
        ear = smin(ear, rim, 0.003)
        ear = crease(q, ear, [V(0.006, 0.001, 0.0185), V(0.006, 0.0085, 0.010), V(0.006, 0.007, -0.005)], 0.0032, 0.0022)
        ear = smax(ear, -ell(q, (0.0065, -0.004, -0.004), (0.0052, 0.0062, 0.0085)), 0.002)
        ear = smin(ear, ell(q, (0.001, -0.0125, -0.005), (0.0028, 0.0032, 0.0046)), 0.003)
        d = smin(d, ear * er, 0.006)
        sunk = 0.009 * (1.0 - cords)
        # The neck, with the cords from behind the ears to the collarbones.
        n = L["neck"]
        neck = chain(Q * V(1, 1, 1), [V(0, 0.030, -0.050), V(0, 0.034, -0.110), V(0, 0.040, -0.200)], [0.050 * n ** 0.5, 0.0505 * n, 0.056 * n], 0.01)
        neck = smin(neck, ell(Q, (0, -0.012, -0.090), (0.034, 0.042, 0.016)), 0.02)
        neck = smin(neck, chain(Q, [V(0.052, 0.022, -0.055), V(0.034 * n, -0.004 + sunk, -0.13), V(0.014 * n, -0.012 + sunk, -0.19)], [0.010, 0.0095 * n, 0.008], 0.01), 0.012)
        if n > 0.85 and L.get("apple", True):
            neck = smin(neck, ell(Q, (0, -0.0135 * n, -0.130), (0.009, 0.0075, 0.013)), 0.014)
        d = smin(d, neck, 0.014)
        if L.get("chest"):
            # An open collar shows the hollow of the throat and the collarbones.
            d = smin(d, ell(Q, (0, 0.050, -0.262), (0.150, 0.098, 0.070)), 0.035)
            d = smin(d, chain(Q, [V(0.017, -0.025, -0.212), V(0.06, -0.022, -0.206), V(0.11, 0.006, -0.200)], [0.0045, 0.0045, 0.005], 0.01), 0.022)
        return d
    return f


def length_to(P, c):
    q = P - c
    return np.sqrt((q * q).sum(-1))


def skin_paint(look, P, stubble=0.0, rosy=1.0):
    """The colour in a face, as (n, 3) multipliers over the skin's own: ruddy cheeks, nose
    and ears, darker sockets, a lash line along the upper lids, the lips, and stubble."""
    Q = P.copy()
    Q[:, 0] = np.abs(Q[:, 0]) / look["wide"]
    t = np.ones((len(P), 3))

    def tint(k, c):
        nonlocal t
        k = np.clip(k, 0, 1)[:, None]
        t = t * (1 - k + k * np.asarray(c, float))

    def g(c, r):
        q = (Q - np.asarray(c, float)) / np.asarray(r, float)
        return np.exp(-(q * q).sum(-1))
    tint(0.75 * rosy * g((0.043, -0.055, -0.032), (0.018, 0.03, 0.016)), (1.02, 0.78, 0.74))
    tint(0.8 * rosy * g((0, -0.092, -0.042), (0.016, 0.02, 0.013)), (1.0, 0.74, 0.68))
    tint(0.7 * rosy * g((0.078, 0.016, -0.015), (0.012, 0.022, 0.03)), (1.0, 0.74, 0.68))
    tint(0.6 * g((0.0315, -0.07, 0.002), (0.018, 0.02, 0.0105)), (0.74, 0.62, 0.6))
    E = EYE + V(0, look["deep"], 0)
    ex = Q[:, 0] - E[0]
    hi, lo = lids(look, ex)
    front = (Q[:, 1] < -0.052) & (np.abs(ex) < 0.0185)
    # (Darker lashes with the "rouge".)
    lash = 0.0013 + 0.0004 * look.get("rouge", 0.0)
    tint(np.where(front, 1.0, 0.0) * np.exp(-((Q[:, 2] - hi - 0.0003) / lash) ** 2), (0.2, 0.15, 0.14))
    tint(np.where(front, 0.55, 0.0) * np.exp(-((Q[:, 2] - lo + 0.0002) / 0.0010) ** 2), (0.62, 0.4, 0.37))
    # The lips: by how near the two lip lines, and nothing where a beard covers them.
    mz = -0.0705
    Q = Q / np.array([look.get("mouth", 1.0), 1, 1])
    sm = SMILE * look.get("smile", 0.0)
    d1, _ = line_dist(Q, [V(0, -0.084, mz + 0.0032), V(0.0065, -0.084, mz + 0.0040), V(0.015, -0.079, mz + 0.0022 + 0.3 * sm), V(0.0235, -0.070, mz - 0.0010 + sm)])
    d2, _ = line_dist(Q, [V(0, -0.084, mz - 0.0048), V(0.0105, -0.082, mz - 0.0044), V(0.022, -0.070, mz - 0.0018 + sm)])
    lp = look["lips"]
    taper = np.clip((0.0262 - Q[:, 0]) / 0.012, 0.25, 1.0)
    red = look.get("rouge", 0.0)
    tint(np.clip(1.6 - d1 / (0.0030 * lp * taper), 0, 1), (0.80 - 0.03 * red, 0.55 - 0.16 * red, 0.53 - 0.10 * red))
    tint(np.clip(1.6 - d2 / (0.0036 * lp * taper), 0, 1), (0.88 - 0.03 * red, 0.62 - 0.17 * red, 0.60 - 0.11 * red))
    d3, _ = line_dist(Q, [V(0, -0.0865, mz - 0.0002), V(0.0075, -0.0855, mz + 0.0006), V(0.0165, -0.0800, mz - 0.0006 + 0.35 * sm), V(0.0262, -0.0705, mz - 0.0022 + sm)])
    tint(np.exp(-(d3 / 0.0013) ** 2) * 0.9, (0.36, 0.24, 0.23))
    if stubble > 0:
        k = np.clip((-0.046 - Q[:, 2] - 0.25 * np.abs(Q[:, 1] + 0.05)) / 0.02, 0, 1) * np.clip((0.03 - Q[:, 1]) / 0.03, 0, 1) * np.clip((Q[:, 2] + 0.13) / 0.02, 0, 1)
        k = k * np.clip(np.minimum(d1, d2) / 0.006, 0, 1)
        tint(stubble * k, (0.66, 0.68, 0.72))
    return t
