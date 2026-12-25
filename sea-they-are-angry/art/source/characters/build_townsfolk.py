"""Builds the seven of Kirkhaven, and Dod Wiseman who skippers the Mary Ann (docs/STORY.md
has who they are), with the keepers' own tools: build_keepers.py has how it's done.

Run through build_characters.py, which takes them from BUILDERS here:

    blender -b -P art/source/characters/build_characters.py -- art/characters folk_baird

They stand on the keepers' skeleton and have the keepers' clips, with open hands. Up to
eight are on the screen at once, so each is lighter than a keeper (12,000 triangles, 1024
textures), with more of the texture given to the face, and each is told from the rest,
from overhead, by one or two big shapes of colour.

For a quick look while working: `-- <out dir> <name> --look <prefix>`.
"""

import math
import os
import random
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_keepers as K  # noqa: E402
import keeper_heads as KH  # noqa: E402
import sculpt as S  # noqa: E402
from build_keepers import (FINE, FWD, MARKERS, SIDES, TAU, X, Y, Z, Head, St, Torso, Tube, around, ball, band, begin,  # noqa: E402
                           block, button, clamp, coat, coat_folds, core, coat_rows, collar, common_mats, coords, drape, drape_points,
                           fatten, finish, front_only, fuse, grid_normals, grid_object, groom, hairline, hands, joints, lapel, mat, mirror,
                           neckband, neckline, piece, pinned, placket, prism, skirt_bones, sleeves, smoothed, solid, sole_shape, sstep, sstep_,
                           sway, sweep, throat, trousers, tucked, w_leg, w_torso, wellies, without, work_boots)
from sculpt import Fold  # noqa: E402

SIZE = 1024
# How the smaller texture is shared out: a face is what people stop to talk to.
SHARE = {"skin": 2.1, "eyes": 4.0, "brows": 2.2, "hair": 1.25, "beard": 1.3, "hat": 1.25, "soles": 0.5, "boots": 0.85}

KH.LOOKS.update({
    # Sixty: a long spare face, high forehead, kind tired eyes under heavy lids.
    "baird": {"wide": 0.955, "jaw": 0.90, "chin": 0.95, "brow": 0.85, "cheek": 1.10, "hollow": 1.25, "deep": 0.0028,
              "nose_len": 1.10, "nose_wide": 0.95, "nose_out": 1.06, "hump": 0.6, "lips": 0.80, "open": 0.94, "hood": 1.0,
              "age": 0.8, "neck": 0.86, "ear": 1.12, "frown": 0.2, "smile": 0.6},
    # Forty: an open, capable face, a good wide mouth.
    "rennie": {"wide": 0.955, "jaw": 0.64, "chin": 0.74, "brow": 0.12, "cheek": 1.02, "hollow": 0.0, "deep": -0.0012,
               "nose_len": 0.91, "nose_wide": 0.72, "nose_out": 0.80, "hump": 0.0, "lips": 1.25, "open": 1.20, "hood": 0.0,
               "age": 0.10, "neck": 0.76, "ear": 0.90, "mouth": 1.14, "cords": 0.10, "low": 0.005, "full": 1.3, "rouge": 1.4, "smile": 0.8},
    # Late forties: a broad round face, a thick nose, good-humoured.
    "coull": {"wide": 1.055, "jaw": 1.06, "chin": 1.0, "brow": 0.75, "cheek": 1.05, "hollow": 0.0, "deep": 0.0010,
              "nose_len": 0.97, "nose_wide": 1.18, "nose_out": 0.98, "hump": 0.2, "lips": 0.95, "open": 1.0, "hood": 0.45,
              "age": 0.40, "neck": 1.12, "ear": 1.05, "cords": 0.4, "full": 0.7, "smile": 0.7, "frown": 0.3},
    # Fifty: a strong broad face, a firm jaw, a wide mouth that has said most things.
    "duthie": {"wide": 1.0, "jaw": 0.76, "chin": 0.80, "brow": 0.18, "cheek": 1.10, "hollow": 0.0, "deep": -0.0004,
               "nose_len": 0.97, "nose_wide": 0.88, "nose_out": 0.92, "hump": 0.15, "lips": 1.25, "open": 1.18, "hood": 0.3,
               "age": 0.42, "neck": 0.92, "ear": 0.92, "mouth": 1.16, "cords": 0.2, "low": 0.003, "full": 1.1, "jowl": 0.35,
               "rouge": 1.4, "smile": 0.5, "frown": 0.2, "apple": False},
    # Mid fifties: a soft round face, kind, that misses nothing.
    "buchan": {"wide": 0.985, "jaw": 0.68, "chin": 0.74, "brow": 0.14, "cheek": 1.0, "hollow": 0.0, "deep": 0.0,
               "nose_len": 0.93, "nose_wide": 0.82, "nose_out": 0.86, "hump": 0.1, "lips": 1.18, "open": 1.14, "hood": 0.4,
               "age": 0.50, "neck": 0.84, "ear": 0.90, "mouth": 1.08, "cords": 0.15, "low": 0.004, "full": 1.3, "jowl": 0.3,
               "rouge": 1.1, "smile": 1.0, "frown": 0.1},
    # Sixty-one: long and weathered, a big nose, straight in the eye.
    "geddes": {"wide": 1.0, "jaw": 1.02, "chin": 1.0, "brow": 1.0, "cheek": 1.1, "hollow": 0.6, "deep": 0.0020,
               "nose_len": 1.06, "nose_wide": 1.08, "nose_out": 1.08, "hump": 0.5, "lips": 0.80, "open": 0.98, "hood": 0.8,
               "age": 0.80, "neck": 1.0, "ear": 1.12, "jowl": 0.3, "full": 0.2, "smile": 0.3, "frown": 0.3},
    # Thirty-two, and looks it but for his hair: lean, grave, clear-eyed.
    "main": {"wide": 0.98, "jaw": 0.96, "chin": 1.0, "brow": 0.72, "cheek": 1.0, "hollow": 0.6, "deep": 0.0015,
             "nose_len": 1.0, "nose_wide": 0.95, "nose_out": 0.98, "hump": 0.15, "lips": 1.05, "open": 1.14, "hood": 0.2,
             "age": 0.05, "neck": 0.98, "ear": 1.0, "smile": 0.2, "frown": 0.2},
    # Late fifties: a skipper's face, creased round the eyes by forty years of weather.
    "wiseman": {"wide": 1.03, "jaw": 1.08, "chin": 1.05, "brow": 1.1, "cheek": 1.15, "hollow": 0.4, "deep": 0.0025,
                "nose_len": 1.04, "nose_wide": 1.20, "nose_out": 1.06, "hump": 0.5, "lips": 0.85, "open": 0.94, "hood": 0.8,
                "age": 0.85, "neck": 1.08, "ear": 1.08, "full": 0.3, "smile": 0.6, "frown": 0.3},
})


# ---------------------------------------------------------------- how they stand

class Bow:
    """A stoop: the back bends forward from `z0` to `z1`, by `deg` at the shoulders, and the
    neck comes up again to hold the head level. A figure is built upright and then bowed,
    joints and all; the arms hang from the shoulders as they did."""

    def __init__(self, deg, z0=1.06, z1=1.33, z2=1.455, z3=1.560):
        self.z = np.linspace(z0, z3, 200)
        self.a = math.radians(deg) * sstep_(z0, z1, self.z) * (1.0 - sstep_(z2, z3, self.z))
        dz = self.z[1] - self.z[0]
        self.y = -np.cumsum(np.sin(self.a)) * dz
        self.h = z0 + np.cumsum(np.cos(self.a)) * dz

    def trunk(self, Q):
        z = np.clip(Q[:, 2], self.z[0], self.z[-1])
        a, y, h = (np.interp(z, self.z, q) for q in (self.a, self.y, self.h))
        return np.stack([Q[:, 0], y + Q[:, 1] * np.cos(a), h + Q[:, 1] * np.sin(a) + Q[:, 2] - z], 1)

    def shift(self, p):
        """How far the point p of the trunk goes."""
        q = np.array([list(p)], float)
        return (self.trunk(q) - q)[0]

    def bow(self, P, trunk, arms, head):
        """Move the pieces (and their fine versions), the joints and the eyes."""
        arm, up = self.shift(P["shoulder.L"]), self.shift((0.0, 0.0, 1.60))
        hz = K.HEAD_AT.z

        def headed(Q):
            # As the head's weights go: the face stays as it is, the neck bends.
            k = sstep_(hz - 0.150, hz - 0.075, Q[:, 2] - 0.55 * np.minimum(0.0, Q[:, 1]) - 0.25 * np.maximum(0.0, Q[:, 1]))[:, None]
            return (Q + up) * k + self.trunk(Q) * (1.0 - k)
        def armed(Q):
            k = sstep_(1.30, 1.41, Q[:, 2])[:, None]
            return (Q + arm) * (1.0 - k) + self.trunk(Q) * k
        for obs, fn in ((trunk, self.trunk), (arms, armed), (head, headed)):
            for o in obs:
                for q in (o, FINE[o["fine"]]):
                    q.data.vertices.foreach_set("co", fn(coords(q.data)).ravel())
                    q.data.update()
        for m in MARKERS.values():
            m[1] += up[2]
            m[2] += up[1]
        out = {}
        for n, p in P.items():
            d = arm if n.split(".")[0] in ("shoulder", "elbow", "wrist", "hand", "fingers", "thumb") else \
                up if n.startswith("head") else (0, 0, 0) if "." in n else self.shift(p)
            out[n] = p + Vector(d)
        return out


def w_long(P, hem, skirt=None, follow=0.95, calf=0.6, front=0.0, middle=0.035, vent=None):
    """The trunk, and below the hips a coat or a skirt down to the knee or past it. Each side
    goes with its own thigh, so a stride can't come through it; between them the cloth is
    drawn from one to the other over `middle`, or parts at a `vent` behind. From the knee
    down the calf lifts the back of it (`calf`), and the front of a longer one hangs from
    the knee and not on out along the thigh (`front`). `skirt` is its sway bones (skirt_bones):
    the back trails out behind a little; the front hardly at all, or it would be in the
    legs."""
    trunk = w_torso(P)
    top, H, kn = P["hips"].z - 0.03, P["hip.L"].z, P["knee.L"].z

    def fn(c):
        z = c.z
        if z >= top:
            return trunk(c)
        behind = sstep(-0.02, 0.07, c.y)
        half = middle
        if vent and z < vent + 0.05:
            half = middle + (0.002 - middle) * behind * sstep(vent + 0.05, vent - 0.02, z)
        left = sstep(-half, half, c.x)
        h = sstep(H - 0.06, H + 0.05, z)
        k = clamp((top - z) / (top - hem))
        swing = (0.03 + 0.11 * behind) * k * k * (3.0 - 2.0 * k) if skirt else 0.0
        leg = min((1.0 - h) * follow, 1.0 - swing)
        shin = (front + (calf - front) * behind) * sstep(kn + 0.13, kn - 0.02, z)
        w = {"hips": 1.0 - leg - swing}
        for side, share in (("L", left), ("R", 1.0 - left)):
            w["thigh." + side] = leg * share * (1.0 - shin)
            w["shin." + side] = leg * share * shin
        if swing > 0.0:
            ang = math.atan2(c.y, c.x)
            near = {n: max(0.0, math.cos(ang - at)) ** 3 for n, at in skirt.items()}
            tot = sum(near.values()) or 1.0
            for n, v in near.items():
                w[n] = swing * v / tot
        return w
    return fn


def covered(hem, front=0.13, waist=0.97):
    """What of a pair of trousers is always covered by a long coat (trousers(hidden)): all
    but what shows between its fronts, and below its hem."""
    return lambda c: c.z > waist or (c.z > hem + 0.10 and (abs(c.x) > front or c.y > 0.0))


# ---------------------------------------------------------------- feet and legs

def stockings(P, m, tris=330, top=0.72, fat=1.0):
    """Legs in dark stockings, up into a skirt and down into shoes."""
    parts = []
    for side, sx in SIDES:
        H, Kn, A = P["hip." + side], P["knee." + side], P["ankle." + side]
        at = lambda z: H.lerp(Kn, (H.z - z) / (H.z - Kn.z)) if z > Kn.z else Kn.lerp(A, (Kn.z - z) / (Kn.z - A.z))
        t = Tube([St(at(z), a * fat, b * fat, c * fat, 2.1) for z, a, b, c in ((top, 0.070, 0.074, 0.074), (0.60, 0.060, 0.064, 0.063), (0.50, 0.052, 0.057, 0.051), (0.44, 0.049, 0.050, 0.055), (0.37, 0.0495, 0.046, 0.061),
                                                                              (0.27, 0.040, 0.039, 0.048), (0.17, 0.0315, 0.033, 0.0375), (0.115, 0.0325, 0.036, 0.040), (0.085, 0.034, 0.040, 0.041))], n=36, step=0.010)
        parts.append(piece(t.mesh("stocking." + side, m, [Fold(t.line((t.len - 0.05, 40), (t.len - 0.062, 90), (t.len - 0.048, 140)), 0.007, 0.0018, ends=0.5)], 0.0004, 3), "trousers", w=w_leg(P, side, pelvis=False), tris=tris))
    return parts


def shoes(P, m, m_sole, fat=1.0, tris=290, sole_tris=120, thick=0.022, heel=0.008, toe=0.027, top=0.104, laces=None, seed=5):
    """Plain shoes: the upper low round the ankle, a toe cap's line, a thin sole."""
    parts = []
    rnd = random.Random(seed)
    for side, sx in SIDES:
        A = P["ankle." + side]
        zc = 0.042
        foot = sweep("foot", [St((A.x, A.y + 0.084, zc), 0.022, 0.026, 0.024, 3.0), St((A.x, A.y + 0.062, zc), 0.037, 0.050, 0.030, 3.0), St((A.x, A.y + 0.005, zc), 0.040, 0.062, 0.030, 2.8),
                              St((A.x, A.y - 0.062, zc), 0.044, 0.043, 0.030, 2.8), St((A.x, A.y - 0.125, zc), 0.0475, toe + 0.002, 0.030, 3.0), St((A.x, A.y - 0.170, zc), 0.043, toe - 0.004, 0.030, 3.0),
                              St((A.x, A.y - 0.200, zc), 0.024, toe * 0.55, 0.026, 3.0)], n=28, dense=8, right=X, front=Z)
        neck = sweep("neck", [St(A + Vector((0, 0.010, -0.050)), 0.036, 0.050, 0.044), St(A + Vector((0, 0.008, -0.015)), 0.0375, 0.049, 0.045), St(Vector((A.x, A.y + 0.006, top)), 0.0385, 0.047, 0.045)], n=28, dense=8)
        b = smoothed(fatten(fuse("shoe." + side, [foot, neck], 0.0045, m), P, side, fat), 3)
        w_ = 0.05 * fat
        folds = [Fold([Vector((A.x - w_, A.y - 0.020, 0.060)), Vector((A.x - w_ * 0.4, A.y - 0.062 * fat, 0.094)), Vector((A.x + w_ * 0.4, A.y - 0.062 * fat, 0.094)), Vector((A.x + w_, A.y - 0.020, 0.060))], 0.013, 0.0026, ends=0.3),
                 Fold([Vector((A.x - w_, A.y - 0.092, 0.040)), Vector((A.x, A.y - 0.098 + rnd.uniform(-0.003, 0.003), 0.082)), Vector((A.x + w_, A.y - 0.092, 0.040))], 0.010, 0.0020, ends=0.3),
                 Fold([Vector((A.x - w_, A.y - 0.124, 0.030)), Vector((A.x, A.y - 0.134, 0.072)), Vector((A.x + w_, A.y - 0.124, 0.030))], 0.0045, 0.0014, ends=0.1)]
        b = drape(b, folds, 0.0004, seed)
        w = K.w_boot(P, side)
        parts.append(piece(b, "boots", w=w, tris=tris))
        if laces is not None:
            tree = K.BVHTree.FromObject(b, bpy.context.evaluated_depsgraph_get())
            for q in range(3):
                y, z = A.y - 0.052 - 0.017 * q, 0.16
                pts, ns = [], []
                for u in (-1.0, -0.35, 0.35, 1.0):
                    hit, n, _, _ = tree.ray_cast(Vector((A.x + u * 0.017, y, z)), Vector((0, 0, -1)))
                    if hit is not None:
                        pts.append(hit + n * 0.0015)
                        ns.append(n)
                if len(pts) == 4:
                    parts.append(piece(band("lace", pts, ns, 0.0060, 0.0028, laces), "boots", bone="foot." + side))
        so = fatten(sole_shape(P, side, thick=thick, heel=heel, wide=0.0), P, side, fat * 0.92)
        so.data.materials.append(m_sole)
        parts.append(piece(so, "soles", bone="foot." + side, tris=sole_tris))
    return parts


# ---------------------------------------------------------------- hats and hair

def surface(f, d, c=(0.0, 0.018, 0.012), far=0.22):
    """Where a ray from inside a form (head space) in the direction d comes out of it."""
    c, d = np.asarray(c, float), np.asarray(d, float)
    d = d / np.linalg.norm(d)
    r = np.linspace(0.02, far, 400)
    v = f(c + r[:, None] * d)
    i = int(np.argmax(v > 0)) if (v > 0).any() else len(r) - 1
    return c + d * r[i]


def cover(hd, name, m, f, box_, tris, part="hat", folds=(), rough=0.0, seed=1, paint=None, h=0.0024, w=None, deep=0.004):
    """A hat, a scarf, a head of hair, as a field in head space; what of it is inside the head
    is left out. `folds` are in the figure's own space."""
    co, quads = S.mesh_field(f, box_[0], box_[1], h)
    mid = co[quads].mean(1)
    quads = quads[hd.field(mid) > -deep]
    ob = hd.object(name, co, quads, m)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
    bm.to_mesh(ob.data)
    bm.free()
    if folds or rough:
        ob = drape(ob, folds, rough, seed)
    return piece(ob, part, bone=None if w else "head", w=w, tris=tris, paint=paint)


def whiskers(hd, m, full=1.0, long_=1.0, tris=640, seed=3, cheeks=0.0, tone=0.92, under_nose=0.0):
    """A beard lighter than the keepers' (build_keepers.beard): one combed layer, fuller at
    the chin, with locks only where its outline shows, and the moustache."""
    rnd = random.Random(seed)
    low = 0.012 * long_
    chin = lambda Q: S.ell(Q, (0, -0.066, -0.094 - 0.014 * long_), (0.034 + 0.006 * full, 0.022 + 0.008 * full, 0.016 + 0.018 * long_))

    def flow(p, t):
        x, y, z = p
        return (-x * 5.0 * (0.3 + t), -0.10 - 0.2 * t if z < -0.09 else (-0.12 if y < -0.03 else -0.40), -1.0)
    out = [groom(hd, "beard", m, lambda Q: full * np.interp(Q[:, 2], [-0.10, -0.06, -0.02, 0.005], [0.0085, 0.0085, 0.0046, 0.0022]), K.beard_edge(cheeks, low), flow, tris, long_=0.034, gap=0.0075, wide=0.0070, amp=0.0014, seed=seed,
                 tone=tone, more=chin, box_=((-0.085, -0.135, -0.155), (0.085, 0.03, 0.02)), part="beard", ramp=0.036)]
    st = []

    def lay(x, y, z, L, wide, thick, l0, l1, free, k=3):
        st.append(((x, y, z), L * long_ ** 0.5 * rnd.uniform(0.9, 1.12), wide, thick, l0 * full, l1 * full, free, k))
    for x, z in ((0.0, -0.106), (0.014, -0.104), (0.027, -0.099), (0.039, -0.091)):
        for sx in ((1, -1) if x else (1,)):
            lay(sx * x, -0.080 + 0.9 * max(0.0, x - 0.010), z, 0.031, 0.0190, 0.0060, 0.0095, 0.0100, 0.3)
    for sx in (1, -1):
        # The moustache, over the lip and down past the corners of the mouth.
        for x, y, z, L in ((0.0235, -0.080, -0.0555, 0.026), (0.0130, -0.086, -0.0545, 0.030), (0.0035, -0.090, -0.0540, 0.028)):
            st.append(((sx * x, y, z - under_nose), L, 0.0125, 0.0060, 0.0028, 0.0060, 1.0, 4))

    def down(p, t):
        x, y, z = p
        if z > -0.0675 and abs(x) < 0.034 and y < -0.06:
            return ((1.0 if x >= 0 else -1.0) * (0.95 - 0.5 * t), 0.2, -0.35 - 0.95 * t)
        return flow(p, t)
    out.append(hd.locks("beard_locks", st, down, m, "beard", under=True, tone=0.86))
    return out


def flat_cap(hd, m, tris=430, peak=150, seed=1):
    """A flat cap: a soft crown, low behind, pulled forward and down onto a short stiff
    peak. Returns its pieces and how far outside its lower edge a point is."""
    c, s_ = math.cos(math.radians(11)), math.sin(math.radians(11))
    R = np.array([[1, 0, 0], [0, c, -s_], [0, s_, c]])

    def edge(Q):
        ang = np.arctan2(np.abs(Q[:, 0]), -Q[:, 1] + 0.012)
        line = np.interp(ang, [0.0, 0.45, 0.9, 1.3, 1.7, 2.2, 2.7, math.pi], [0.055, 0.052, 0.043, 0.031, 0.018, 0.000, -0.013, -0.016])
        return (line - Q[:, 2]) * 0.8

    def f(Q):
        d = S.smin(hd.skull(Q) - 0.0095, S.ell(Q, (0, 0.015, 0.090), (0.099, 0.126, 0.037), R), 0.022)
        return S.smax(d, edge(Q), 0.006)
    at = lambda x, y, z: Vector(hd.out(surface(f, (x, y, z))))
    folds = []
    for sx in (1, -1):
        # The seams over it, and where it hangs slack above the ears and behind.
        folds.append(Fold([at(sx * 0.42, -1.0, 0.55), at(sx * 0.72, -0.40, 0.85), at(sx * 0.72, 0.35, 0.80), at(sx * 0.45, 1.0, 0.45)], 0.0050, 0.0015, ends=0.1))
        folds.append(Fold([at(sx * 1.0, -0.55, 0.42), at(sx * 1.0, 0.10, 0.40), at(sx * 0.75, 0.75, 0.25)], 0.017, 0.0045, sag=0.4, ends=0.5))
        folds.append(Fold([at(sx * 0.80, 0.35, 0.10), at(sx * 0.45, 0.85, 0.05), at(sx * 0.05, 1.0, 0.0)], 0.014, 0.0035, sag=0.3, ends=0.5))
    out = [cover(hd, "cap", m, f, ((-0.12, -0.13, -0.05), (0.12, 0.16, 0.15)), tris, folds=folds, rough=0.0010, seed=seed)]
    out.append(cap_peak(hd, m, 0.0575, 0.054, 0.30, 0.010, peak, spread=64.0))
    return out, edge


def girdle(T, z0, z1, m, w, out=0.004, thick=0.0035, part="belt", tris=170, n=72, rows=7, span=None, lining=None):
    """A belt or a waistband from z0 up to z1, lying over the folds under it across its
    whole width: all the way round, or `span` (from, to) in degrees as Torso.around has
    them."""
    a = np.radians(np.linspace(*(span or (0.0, 360.0)), n + 1))
    a = a if span else a[:-1]
    zs = np.linspace(z1, z0, rows)
    base = [[T.around(x, z) for x in a] for z in zs]
    up = np.array([[(T.on(x, z)[0] - p).dot(nr) for x, (p, nr) in zip(a, row)] for z, row in zip(zs, base)]).max(0)
    for _ in range(3):
        wide = [np.roll(up, 1), up, np.roll(up, -1)] if not span else [np.append(up[:1], up[:-1]), up, np.append(up[1:], up[-1:])]
        up = np.maximum(up, (wide[0] + wide[1] + wide[2]) / 3)
    G = np.array([[list(p + nr * (u + out)) for (p, nr), u in zip(row, up)] for row in base])
    ob = grid_object("girdle", G[:, ::-1], m, closed=not span)
    f = ob.data.polygons[len(ob.data.polygons) // 2]
    if f.normal.dot(f.center - Vector((0, 0, f.center.z))) < 0:
        ob.data.flip_normals()
    return piece(ob, part, w=w, tris=tris, after=lambda o: solid(o, thick, lining))


def shirt_collar(m, V, tris=230, point=(0.037, 1.424), top=1.480, tall=0.026, thick=0.0032):
    """A shirt's collar round a tie: a band standing close to the neck and turned down over
    itself, its two points on the chest V either side of the knot."""
    n = 61
    G = []
    for i in range(n):
        f = -1.0 + 2.0 * i / (n - 1)           # his right point, the nape, his left point
        sx, u = (1.0 if f >= 0 else -1.0), 1.0 - abs(f)
        f = abs(f)
        a = math.radians(6.0 + 174.0 * u)      # round from the front
        ca, sa = sx * math.sin(a), -math.cos(a)
        e = Vector((ca, sa, 0.0))
        up = Vector((ca * 0.0600, 0.012 + sa * (0.0610 if sa > 0 else 0.0600), top + tall * sstep(0.0, 0.55, u)))
        foot = Vector((ca * 0.0610, 0.013 + sa * 0.0620, 1.458))
        q = V.front(sx * point[0], point[1], 0.0075)[0]
        k = [(0.0, *q), (0.10, sx * 0.0520, -0.0560, 1.4340), (0.26, sx * 0.0660, -0.0230, 1.4500), (0.50, sx * 0.0690, 0.0190, 1.4650), (0.76, sx * 0.0480, 0.0660, 1.4710), (1.0, 0.0, 0.0830, 1.4720)]
        edge = Vector(K.curve([b[0] for b in k], [b[1:] for b in k], u)[0])
        roll = [foot, foot.lerp(up, 0.5), up, up + e * 0.0025 + Z * 0.0022, up + e * 0.0058 + Z * 0.0002]
        for j in range(1, 9):
            w = j / 8.0
            roll.append(roll[4].lerp(edge, w) + (e + Z * 0.3).normalized() * 0.0042 * math.sin(math.pi * w) * (0.5 + 0.5 * u))
        G.append([list(p) for p in roll])
    ob = grid_object("shirt_collar", np.array(G), m)
    f = ob.data.polygons[(n // 2) * 12 + 9]
    if f.normal.y < 0:
        ob.data.flip_normals()
    return piece(ob, "collar", bone="chest", tris=tris, after=lambda o: solid(o, thick))


def cap_peak(hd, m, z0, long_, slope, droop, tris, spread=62.0, start=0.002, thick=0.0045, bend=2.6):
    """The peak of a cap: out from the brow at the height z0, `long_` in the middle and
    nothing at `spread` degrees round, falling at `slope` and drooping at its sides."""
    G = []
    for v in np.linspace(0, 1, 9):
        row = []
        for u in np.linspace(-1, 1, 29):
            a = math.radians(spread) * u
            d = np.array([math.sin(a), -math.cos(a), 0.0])
            z = z0 - 0.0065 * u * u
            b = surface(hd.skull, (d[0], d[1], (z - 0.012) / 0.085)) + d * start
            L = 0.004 + (long_ - 0.004) * (1.0 - abs(u) ** bend)
            q = b + np.array([d[0] * 0.55, d[1], 0.0]) * L * v
            q[2] = z - slope * L * v - droop * u * u * v
            row.append(list(hd.out(q)))
        G.append(row)
    ob = grid_object("peak", np.array(G)[:, ::-1], m)
    return piece(ob, "hat", bone="head", tris=tris, after=lambda o: solid(o, thick))


def rings(hd, rows, n, m, name="rings", folds=(), rough=0.0, top=True):
    """A hat as rings: each row is a function of (angles from the front, how many) giving
    points in head space, from its lower edge to its crown."""
    a = np.arange(n) / n * TAU
    G = np.array([hd.out(r(a)) for r in rows])
    G = drape_points(G, folds, rough, 2, closed=True)
    ob = grid_object(name, G, m, closed=True, caps=(False, top))
    mid = Vector(hd.out((0.0, 0.018, 0.012)))
    if sum((f.center - mid).dot(f.normal) * f.area for f in ob.data.polygons) < 0:
        ob.data.flip_normals()
    return ob


def ring_at(hd, z, off):
    """A row for rings(): on the skull at the heights z(a), standing off(a) from it, level."""
    def row(a):
        out = []
        for q in a:
            d = np.array([math.sin(q), -math.cos(q), 0.0])
            h = float(z(q))
            r = np.linspace(0.02, 0.16, 200)
            p = np.array([0.0, 0.020, h]) + r[:, None] * d
            i = int(np.argmax(hd.skull(p) > 0.0))
            out.append(p[i] + d * float(off(q)))
        return np.array(out)
    return row


def peaked_cap(hd, white, band_m, peak_m, gold):
    """A harbour master's cap: a black band, a stiff white top wider than it, higher in
    front, a shining black peak, a gold cord and badge."""
    f_ = lambda q: 0.5 + 0.5 * math.cos(q)                       # 1 the front, 0 behind
    z0 = lambda q: 0.018 + 0.036 * f_(q)
    tall = lambda q: 0.029 + 0.005 * f_(q)
    parts = []
    sides = 22                  # both parts are cut to the same corners, or one shows through the other
    band_ = [ring_at(hd, lambda q: z0(q) + 0.006, lambda q: 0.001), ring_at(hd, z0, lambda q: 0.0080), ring_at(hd, lambda q: z0(q) + 0.003, lambda q: 0.0095),
             ring_at(hd, lambda q: z0(q) + tall(q), lambda q: 0.0105 + 0.35 * max(0.0, z0(q) + tall(q) - 0.060))]
    parts.append(piece(rings(hd, band_, sides * 3, band_m, "band", top=False), "hat", bone="head", low=rings(hd, band_, sides, band_m, "band", top=False)))
    base = ring_at(hd, lambda q: z0(q) + 0.5 * tall(q), lambda q: 0.0105)
    mid = np.array([0.0, 0.020])

    def crown(k, rise, out):
        def row(a):
            p = base(a)
            v = p[:, :2] - mid
            r = np.sqrt((v ** 2).sum(1))[:, None]
            xy = mid + v / r * (r * k + np.array([[out(q)] for q in a]))
            z = np.array([z0(q) + tall(q) for q in a])
            z = z * k ** 0.5 + (1.0 - k ** 0.5) * z.mean() + np.array([rise(q) for q in a])
            return np.concatenate([xy, z[:, None]], 1)
        return row
    c = lambda x: (lambda q: x)
    rows = [crown(1.0, c(-0.0050), c(0.0010)), crown(1.0, c(0.0), c(0.0022)), crown(1.0, lambda q: 0.012 + 0.003 * f_(q), c(0.0085)), crown(1.0, lambda q: 0.026 + 0.008 * f_(q), c(0.0175)), crown(1.0, lambda q: 0.036 + 0.010 * f_(q), c(0.0220)),
            crown(1.0, lambda q: 0.0405 + 0.011 * f_(q), c(0.0215)), crown(1.0, lambda q: 0.0440 + 0.011 * f_(q), c(0.0165)), crown(0.88, lambda q: 0.0470 + 0.010 * f_(q), c(0.0080)), crown(0.60, lambda q: 0.0520 + 0.006 * f_(q), c(0.0)), crown(0.25, c(0.0570), c(0.0))]
    # Finer between, to shade round.
    def between(i, t):
        return lambda a: rows[i](a) * (1 - t) + rows[i + 1](a) * t
    fine = [between(i, t) for i in range(len(rows) - 1) for t in (0.0, 0.5)] + [rows[-1]]
    parts.append(piece(rings(hd, fine, sides * 3, white, "crown", rough=0.0008), "hat", bone="head", low=rings(hd, rows, sides, white, "crown")))
    parts.append(cap_peak(hd, peak_m, 0.0545, 0.056, 0.62, 0.010, 170, spread=66.0, start=0.0085, bend=2.2))
    # The cord over the peak, and the badge.
    cord = [Vector(hd.out(ring_at(hd, lambda q: z0(q) + 0.007, lambda q: 0.0115)(np.array([math.radians(d)]))[0])) for d in range(-68, 69, 8)]
    o = Vector(hd.out((0.0, 0.020, 0.06)))
    parts.append(piece(band("cord", cord, [Vector((p.x - o.x, p.y - o.y, 0)).normalized() for p in cord], 0.0065, 0.0035, gold), "buckle", bone="head", tris=70, clear=True))
    b = Vector(hd.out(ring_at(hd, lambda q: z0(q) + 0.021, lambda q: 0.0115)(np.array([0.0]))[0]))
    parts.append(piece(ball("badge", b, (0.0135, 0.0045, 0.0115), gold, 2), "buckle", bone="head", tris=50))
    parts.append(piece(ball("badge_mid", b + Vector((0, -0.0035, 0.001)), (0.0062, 0.0030, 0.0062), peak_m, 1), "buckle", bone="head"))
    parts.append(piece(ball("badge_top", b + Vector((0, 0.0005, 0.0135)), (0.0070, 0.0035, 0.0048), gold, 1), "buckle", bone="head"))
    return parts, lambda Q: ((0.018 + 0.036 * (0.5 - 0.5 * (Q[:, 1] - 0.020) / np.maximum(np.hypot(Q[:, 0], Q[:, 1] - 0.020), 1e-6))) - Q[:, 2]) * 0.8


def souwester(hd, m, lining, tris=640):
    """A sou'wester: a close crown of six gores, and a brim short and turned up in front,
    long behind to shed water down the back of the coat."""
    f_ = lambda q: 0.5 + 0.5 * math.cos(q)
    z0 = lambda q: 0.006 + 0.047 * f_(q) ** 1.1
    long_ = lambda q: float(np.interp(math.acos(max(-1.0, min(1.0, math.cos(q)))), [0.0, 0.6, 1.2, 1.8, 2.5, math.pi], [0.044, 0.046, 0.050, 0.066, 0.098, 0.112]))
    fall = lambda q: float(np.interp(math.acos(max(-1.0, min(1.0, math.cos(q)))), [0.0, 0.6, 1.2, 1.8, 2.5, math.pi], [-0.30, -0.10, 0.34, 0.62, 0.86, 0.94]))
    rim = ring_at(hd, z0, lambda q: 0.0125)

    def brim(t):
        def row(a):
            p = rim(a)
            for i, q in enumerate(a):
                L, k = long_(q) * t, fall(q)
                d = np.array([math.sin(q), -math.cos(q), 0.0])
                p[i] += d * L * math.cos(k) + np.array([0.0, 0.0, -L * math.sin(k) * (0.55 + 0.45 * t)])
            return p
        return row
    c0 = np.array([0.0, 0.018, 0.012])

    def crown(t):
        def row(a):
            p = rim(a) - c0
            up = np.array([0.0, 0.10, 1.0]) / math.hypot(0.10, 1.0)
            d = p / S.length(p)[:, None] * (1.0 - t) + up * t
            d /= S.length(d)[:, None]
            r = np.full(len(d), 0.17)
            off = 0.0125 + 0.0075 * t
            for _ in range(40):
                r = r - (hd.skull(c0 + d * r[:, None]) - off) * 0.9
            return c0 + d * r[:, None]
        return row
    rows = [brim(t) for t in np.linspace(1.0, 0.0, 13)] + [crown(t) for t in np.linspace(0.05, 0.985, 24)]
    a = np.arange(96) / 96 * TAU
    at = lambda i, deg: Vector(hd.out(rows[i](np.array([math.radians(deg)]))[0]))
    folds = [Fold([at(i, d) for i in (13, 18, 23, 28, 33, 36)], 0.0052, 0.0016, ends=0.05) for d in range(30, 360, 60)]
    folds += [Fold([at(13, d) for d in range(180, 541, 10)], 0.0065, -0.0022, ends=0.01)]
    folds += [Fold([at(i, d) for d in range(180, 541, 10)], 0.0035, 0.0009, ends=0.01) for i in (2, 4, 6, 8)]
    folds += [Fold([at(3, d0), at(5, d1), at(9, d2)], 0.018, am, ends=0.5) for d0, d1, d2, am in ((150, 158, 166, 0.0050), (196, 190, 186, 0.0050), (232, 226, 222, 0.0045), (118, 126, 132, 0.0045), (60, 70, 76, 0.0030), (300, 292, 286, 0.0030))]
    ob = rings(hd, rows, 96, m, "souwester", folds, 0.0010)
    hz = float(hd.out((0, 0, 0.072))[2])
    return [piece(ob, "hat", bone="head", tris=tris, after=lambda o: solid(o, 0.0040, lining, above=hz))], lambda Q: ((0.006 + 0.047 * np.clip(0.5 - 0.5 * (Q[:, 1] - 0.020) / np.maximum(np.hypot(Q[:, 0], Q[:, 1] - 0.020), 1e-6), 0, 1) ** 1.1) - Q[:, 2]) * 0.8


def under(line, edge, lap=0.014):
    """Hair below a hat: outside the hairline, or well up under the hat's edge."""
    return lambda Q: np.maximum(line(Q), -edge(Q) - lap)


# ---------------------------------------------------------------- the eight

def build_baird():
    """The Rev. Alasdair Baird, minister, about sixty: tall, spare, a little stooped. A long
    black wool overcoat hanging open over a black clerical waistcoat, the white band at his
    neck, black trousers and shoes; thin grey hair; a small black bible in his left hand."""
    begin(0.66, coarse=True)
    name, s = "folk_baird", 1.035
    P = joints(wide=0.96, hips=0.95)
    M = common_mats(skin=(0.765, 0.585, 0.495), brows=(0.50, 0.49, 0.47), iris=(0.27, 0.33, 0.36))
    wool = mat("coat_wool", (0.150, 0.150, 0.166), relief='cloth')
    satin = mat("coat_lining", (0.130, 0.125, 0.130), relief='cloth')
    vest = mat("waistcoat", (0.098, 0.095, 0.104), relief='cloth')
    grey = mat("hair", (0.60, 0.59, 0.575), relief='hair')
    white = mat("linen", (0.82, 0.81, 0.78))
    leather = mat("shoes", (0.085, 0.078, 0.076), relief='leather')
    rnd = random.Random(17)
    hem = 0.505
    legs = trousers(P, mat("trousers", (0.125, 0.122, 0.132), relief='cloth'), end=0.080, girth=0.91, low=0.93, seat=0.94, knee=0.97, seed=5, hem=True, piles=1, gap=0.034, pile_amp=0.0045, amp=0.85, hidden=covered(hem), tris=1400)
    legs += shoes(P, leather, M["sole"], laces=mat("lace", (0.05, 0.05, 0.05)))
    trunk, arms, head = [], [], []
    # The waistcoat, buttoned up to the collar.
    V = coat_rows(P, [(0.925, 0.006, 0.150, 0.114, 0.10, 2.5), (0.97, 0.006, 0.158, 0.121, 0.11, 2.5), (1.08, 0.006, 0.148, 0.115, 0.10, 2.5), (1.29, 0.0, 0.156, 0.121, 0.11, 2.5)], neck=0.066, k=0.88, slim=0.82)
    wv = w_torso(P)
    G = V.grid(0.925, 1.488, None, n=151)
    # Its fronts come down in two points.
    v = np.clip((1.03 - G[:, :, 2]) / 0.105, 0, 1)
    G[:, :, 2] -= v * (0.030 * np.exp(-((np.abs(G[:, :, 0]) - 0.042) / 0.028) ** 2) - 0.014 * np.exp(-(G[:, :, 0] / 0.014) ** 2))
    vf = [Fold(around(V, keys), 0.020, a, sag=0.3, ends=0.45) for keys, a in (([(-30, 1.10), (0, 1.075), (28, 1.10)], 0.0045), ([(26, 1.02), (6, 1.035), (-20, 1.02)], 0.004), ([(34, 1.33), (14, 1.25), (6, 1.17)], 0.0035), ([(-34, 1.33), (-14, 1.25), (-6, 1.17)], 0.0035))]
    ob = grid_object("waistcoat", drape_points(G, vf, 0.0010, 4, closed=True, flip=True)[:, ::-1], vest, closed=True)
    V.wear(ob)
    trunk.append(piece(front_only(ob, 62), "trim", w=wv, tris=430))
    for z in (1.415, 1.345, 1.275, 1.205, 1.135, 1.065, 1.0):
        trunk.append(piece(button(V, 0.0, z, M["button"], r=0.0068, out=0.0015), "buttons", w=pinned(wv, (0, -0.1, z))))
    # The clerical collar: a plain white band right round the neck.
    ring = Tube([St((0, 0.014, 1.466), 0.0610, 0.0610, 0.0600), St((0, 0.011, 1.486), 0.0590, 0.0600, 0.0580), St((0, 0.009, 1.508), 0.0565, 0.0580, 0.0560)], n=64, step=0.003, lip=(0.0035, 0.018))
    trunk.append(neckband(ring, "band", white, w=lambda c: {"neck": 0.7, "chest": 0.3}, part="collar"))
    trunk.append(core(V, P, 0.86))
    # The overcoat.
    T = coat_rows(P, [(hem, 0.010, 0.232, 0.160, 0.176, 2.7), (0.65, 0.010, 0.217, 0.152, 0.164, 2.7), (0.82, 0.008, 0.200, 0.143, 0.148, 2.6), (0.96, 0.006, 0.182, 0.134, 0.130, 2.5),
                      (1.09, 0.006, 0.171, 0.131, 0.119, 2.5), (1.29, 0.0, 0.178, 0.136, 0.123, 2.6)], neck=0.070, k=0.98)
    open_ = lambda z: float(np.interp(z, [0.50, 0.75, 0.98, 1.18, 1.36, 1.44, 1.50], [0.118, 0.100, 0.084, 0.070, 0.066, 0.068, 0.064]))
    sk = skirt_bones(T, P, hem)
    wt = w_long(P, hem, sk, vent=0.74)
    trunk.append(coat(T, P, wool, satin, hem, 1.478, wt, coat_folds(T, rnd, 1.09, hem, 1.30, flutes=10), open_=open_, tris=2000, inside=0.80, edge=0.013, vent=0.74, hem=0.032, rim=2, sleeved=True))
    for sx in (1, -1):
        width = lambda z: float(np.interp(z, [1.13, 1.19, 1.30, 1.388, 1.422, 1.448], [0.006, 0.030, 0.066, 0.090, 0.052, 0.034]))
        trunk.append(lapel(T, sx, 1.135, 1.448, open_, width, wool, wt, tris=170))
        trunk.append(piece(T.patch("flap", mirror([(0.112, 0.903), (0.180, 0.890), (0.182, 0.932), (0.114, 0.945)], sx), wool, out=0.0015, thick=0.0045), "hem", w=wt, tris=60))
    for z in (1.105, 0.985, 0.865):
        trunk.append(piece(button(T, open_(z) + 0.030, z, M["button"], r=0.0125, out=0.002), "buttons", w=pinned(wt, T.front(open_(z) + 0.030, z)[0])))
    trunk.append(collar(wool, neckline(0.074, 0.073, 0.075, 1.464, 0.016), lambda c: 0.018 + 0.022 * c, lambda c: 0.036 + 0.002 * c, lambda c: 0.040 + 0.008 * c, 38, tris=300, lean=0.006, wave=0.0010, over=T))
    arms += sleeves(T, P, wool, girth=0.95, end=0.985, tris=760, seed=7, amp=1.0)
    # The bible: held flat between the fingers and the thumb, which goes over its edge and
    # lies on the cover when the clips have closed it (keeper_clips.FOLK_HANDS).
    arms += hands(P, M["skin"], 1.05, tris=430, thumbs={"L": ((0.0555, 0.0440, 0.0176), (0.0830, 0.0410, 0.0093))})
    W, k_, d = P["wrist.L"], P["hand.L"], (P["hand.L"] - P["wrist.L"]).normalized()
    a = (FWD - d * FWD.dot(d)).normalized()
    n = d.cross(a).normalized()
    rot = Matrix((a, n, -d)).transposed()
    cover_m, page_m = mat("bible", (0.075, 0.068, 0.070), relief='leather'), mat("pages", (0.70, 0.62, 0.44), relief='wood')
    at = k_ + d * 0.050 + a * 0.003 + n * 0.0095
    for nm, off, size, m in (("cover", n * -0.0098, (0.104, 0.0030, 0.144), cover_m), ("cover", n * 0.0098, (0.104, 0.0030, 0.144), cover_m), ("spine", a * -0.0515, (0.0045, 0.0215, 0.144), cover_m), ("pages", a * 0.0005, (0.098, 0.0172, 0.135), page_m)):
        arms.append(piece(block(nm, at + off, size, m, rot=rot, bevel=0.0012 if m is cover_m else 0.0), "kit", bone="hand.L"))
    mark_ = [at + d * (0.066 + 0.011 * i) - a * (0.012 + 0.003 * i * i) + n * 0.002 * i for i in range(4)]
    arms.append(piece(band("ribbon", mark_, [n] * 4, 0.0060, 0.0009, mat("ribbon", (0.45, 0.10, 0.10))), "kit", bone="hand.L"))
    # His head.
    hd = Head("baird", 1.0)
    head += hd.parts(M, P, tris=1850, rosy=0.75)
    head += hd.brows(M["brows"], thick=1.0, lift=0.0006, tilt=-0.0032, bushy=4, inner=0.0124)

    def hides(Q):
        c = -Q[:, 1] + 0.012
        ang = np.arctan2(np.abs(Q[:, 0]), c)
        line = np.interp(ang, [0.0, 0.30, 0.62, 0.95, 1.22, 1.5, 1.75, 2.2, 2.7, math.pi], [0.090, 0.094, 0.080, 0.052, 0.020, 0.010, 0.006, -0.026, -0.058, -0.058])
        return (line - Q[:, 2]) * 0.8
    def flow(p, t):
        x, y, z = p
        if z > 0.070 and y < 0.080:
            # Combed over from the left.
            return (-1.0, 0.20, -0.25)
        return (-0.4 * x / 0.075 if y > 0.07 else 0.0, 0.55 if y < 0.0 else 0.45 if y < 0.05 else 0.1, -0.85)
    head.append(groom(hd, "hair", grey, lambda Q: np.interp(Q[:, 2], [-0.06, 0.02, 0.07, 0.105], [0.0060, 0.0085, 0.0070, 0.0050]), hides, flow, 1050, seed=5))
    st = []

    def lk(x, y, z, L, wide, thick, l0, l1, free=1.0, k=4):
        st.append(((x, y, z), L * rnd.uniform(0.92, 1.1), wide, thick, l0, l1, free, k))
    # A few thin strands over the forehead; the edges before the ears and at the nape.
    for y, z, L in ((-0.066, 0.089, 0.080), (-0.058, 0.094, 0.084), (-0.048, 0.099, 0.086)):
        lk(0.040, y, z, L, 0.0110, 0.0020, 0.0014, 0.0030, 1.0, 5)
    for sx in (1, -1):
        for y, z, L in ((-0.034, 0.044, 0.036), (-0.024, 0.034, 0.036), (-0.013, 0.030, 0.034)):
            lk(sx * 0.072, y, z, L, 0.0125, 0.0028, 0.0034, 0.0020, 1.0, 4)
    for x in (-0.036, -0.014, 0.012, 0.034):
        lk(x, 0.112, -0.030, 0.038, 0.020, 0.0038, 0.0050, 0.0030, 1.0, 3)
    head.append(hd.locks("hair_locks", st, flow, grey, "hair", under=True))
    P = Bow(9.5).bow(P, trunk, arms, head)
    finish(name, P, s, legs + trunk + arms + head, size=SIZE, sharp=SHARE)


def build_rennie():
    """Isla Rennie, chandler, about forty: a brown shop coat to the knee, buttoned, a pencil
    in its breast pocket; a faded sea-green headscarf tied at the nape over brown hair."""
    begin(0.66, coarse=True)
    name, s = "folk_rennie", 0.945
    P = joints(wide=0.91, hips=1.01)
    M = common_mats(skin=(0.80, 0.60, 0.495), brows=(0.25, 0.155, 0.10), iris=(0.24, 0.30, 0.24))
    brown = mat("shop_coat", (0.375, 0.272, 0.180), relief='cloth')
    brown_d = mat("shop_coat_dark", (0.305, 0.220, 0.145), relief='cloth')
    inner = mat("shop_coat_in", (0.225, 0.165, 0.115), relief='cloth')
    scarf = mat("scarf", (0.365, 0.465, 0.425), relief='cloth')
    hair = mat("hair", (0.265, 0.165, 0.105), relief='hair')
    knit = mat("jumper", (0.52, 0.49, 0.42), 'rib', (0.40, 0.37, 0.31), size=0.0095)
    rnd = random.Random(23)
    hem = 0.520
    parts = trousers(P, mat("trousers", (0.180, 0.185, 0.205), relief='cloth'), end=0.082, girth=0.90, low=0.92, seat=0.94, knee=0.96, seed=9, hem=True, piles=1, gap=0.034, pile_amp=0.0045, amp=0.85, hidden=covered(hem, front=0.10, waist=0.80), tris=1150)
    parts += shoes(P, mat("shoes", (0.235, 0.145, 0.092), relief='leather'), M["sole"], fat=0.96, laces=mat("lace", (0.34, 0.25, 0.16)))
    # The jumper at her throat.
    V = coat_rows(P, [(1.20, 0.0, 0.14, 0.112, 0.10, 2.5), (1.29, 0.0, 0.146, 0.118, 0.10, 2.5)], neck=0.068, k=0.92, slim=0.9)
    parts += throat(V, P, knit, 1.235, [St((0, 0.011, 1.458), 0.0880, 0.0695, 0.0740), St((0, 0.010, 1.470), 0.0620, 0.0635, 0.0655), St((0, 0.008, 1.494), 0.0545, 0.0570, 0.0590)])
    # The coat, buttoned to the thigh and open below.
    T = coat_rows(P, [(hem, 0.010, 0.226, 0.158, 0.172, 2.6), (0.66, 0.010, 0.214, 0.150, 0.164, 2.6), (0.80, 0.009, 0.204, 0.142, 0.157, 2.5), (0.90, 0.008, 0.194, 0.135, 0.150, 2.5), (1.00, 0.006, 0.166, 0.118, 0.126, 2.4),
                      (1.08, 0.006, 0.149, 0.109, 0.110, 2.4), (1.20, 0.002, 0.155, 0.128, 0.110, 2.4), (1.285, -0.002, 0.163, 0.142, 0.113, 2.45), (1.34, 0.002, 0.166, 0.133, 0.114, 2.5)], neck=0.067, k=0.95)
    open_ = lambda z: float(np.interp(z, [0.52, 0.735, 1.27, 1.42, 1.50], [0.016, 0.0, 0.0, 0.046, 0.056]))
    sk = skirt_bones(T, P, hem)
    base = w_long(P, hem, sk, vent=0.72)

    def wt(c):
        # Below the last button the fronts part, as the vent does behind.
        if c.y < 0.0 and c.z < 0.74 and abs(c.x) < 0.05:
            c = Vector((c.x + (0.05 if c.x > 0 else -0.05) * sstep(0.74, 0.66, c.z), c.y, c.z))
        return base(c)
    folds = coat_folds(T, rnd, 1.075, hem, 1.20, flutes=11, chest=0.8)
    for keys, a_ in (([(-58, 1.055), (0, 1.035), (55, 1.052)], 0.0055), ([(40, 1.10), (95, 1.08), (150, 1.10)], 0.0060), ([(210, 1.10), (265, 1.08), (320, 1.10)], 0.0060)):
        folds.append(Fold(around(T, keys), 0.019, a_, sag=0.5, ends=0.4))
    parts.append(coat(T, P, brown, inner, hem, 1.478, wt, folds, open_=open_, tris=1900, inside=0.76, edge=0.010, vent=0.72, hem=0.030, seed=6, rim=True, sleeved=True))
    parts.append(placket(T, [(-0.012, 0.752), (0.021, 0.752), (0.021, 1.262), (-0.012, 1.262)], brown, wt, 0.0022, 0.0035, 16))
    for z in (1.232, 1.118, 1.004, 0.890, 0.776):
        parts.append(piece(button(T, 0.004, z, M["button"], r=0.0098, out=0.0060), "buttons", w=pinned(wt, T.front(0.004, z)[0])))
    for sx in (1, -1):
        width = lambda z: float(np.interp(z, [1.262, 1.30, 1.385, 1.418, 1.448], [0.005, 0.030, 0.066, 0.046, 0.032]))
        parts.append(lapel(T, sx, 1.262, 1.448, open_, width, brown, wt, tris=130, roll=0.008))
        parts.append(piece(T.patch("pocket", mirror([(0.064, 0.700), (0.166, 0.700), (0.167, 0.835), (0.063, 0.835)], sx), brown, out=0.0015, thick=0.005, puff=0.005), "hem", w=wt, tris=100))
        parts.append(piece(T.patch("pocket_top", mirror([(0.062, 0.815), (0.168, 0.815), (0.168, 0.839), (0.062, 0.839)], sx), brown_d, out=0.007, thick=0.003), "hem", w=wt, tris=50))
    parts.append(collar(brown, neckline(0.070, 0.069, 0.071, 1.464, 0.018), lambda c: 0.016 + 0.018 * c, lambda c: 0.034 + 0.002 * c, lambda c: 0.032 + 0.010 * c, 40, tris=280, lean=0.006, thick=0.0050, over=T))
    # The breast pocket: a pencil, and somebody's order folded small.
    parts.append(piece(T.patch("breast", [(0.052, 1.205), (0.122, 1.205), (0.124, 1.292), (0.052, 1.292)], brown, out=0.001, thick=0.0045, puff=0.003), "trim", w=wt, tris=90))
    parts.append(piece(T.patch("breast_top", [(0.052, 1.274), (0.125, 1.274), (0.125, 1.294), (0.052, 1.294)], brown_d, out=0.0055, thick=0.0025), "trim", w=wt, tris=40))
    for x, lean, r, z1, m in ((0.106, 0.012, 0.0042, 1.332, mat("pencil", (0.72, 0.53, 0.16))),):
        a, na = T.front(x, 1.262, 0.0125)
        b, nb = T.front(x + lean, z1, 0.0085)
        dn = (b - a).normalized()
        parts.append(piece(prism("pencil", a, b, r, r, 6, m), "kit", bone="chest"))
        parts.append(piece(prism("pencil_wood", b, b + dn * 0.010, r, r * 0.42, 6, mat("pencil_wood", (0.66, 0.50, 0.33))), "kit", bone="chest"))
        parts.append(piece(prism("pencil_lead", b + dn * 0.010, b + dn * 0.016, r * 0.42, 0.0004, 6, M["pupil"]), "kit", bone="chest"))
    p, nrm = T.front(0.079, 1.296, 0.009)
    yaw = math.atan2(nrm.y, nrm.x) + math.pi / 2
    parts.append(piece(block("order", p, (0.026, 0.0022, 0.040), mat("paper", (0.74, 0.72, 0.66)), rot=Matrix.Rotation(yaw, 3, 'Z') @ Matrix.Rotation(-0.12, 3, 'Y')), "kit", bone="chest"))
    # The half belt behind, on its two buttons.
    parts.append(piece(T.strap("half_belt", [(math.radians(90 - 46 + 92 * i / 12), 1.068) for i in range(13)], 0.036, 0.0045, brown_d, out=0.003), "belt", w=wt, tris=100))
    for ang in (52, 128):
        q, qn = T.on(math.radians(ang), 1.068, 0.0085)
        parts.append(piece(button(T, q.x, 1.068, M["button"], r=0.0090, out=0.0085, back=True), "buttons", w=wt))
    parts += sleeves(T, P, brown, girth=0.885, end=0.975, tris=720, seed=11, amp=0.95, wrist=0.98)
    parts += hands(P, M["skin"], 0.94, tris=420)

    # Her head: brown hair parted in the middle, the scarf over it and tied behind.
    hd = Head("rennie", 0.975)
    parts += hd.parts(M, P, tris=1700, rosy=0.85)
    parts += hd.brows(M["brows"], thick=0.66, lift=0.0028, inner=0.0146)

    def edge(Q):
        """Outside the scarf: across the top of the brow, over the ears, down to the nape."""
        ang = np.arctan2(np.abs(Q[:, 0]), -Q[:, 1] + 0.012)
        line = np.interp(ang, [0.0, 0.45, 0.85, 1.2, 1.5, 1.85, 2.3, 2.75, math.pi], [0.076, 0.070, 0.054, 0.034, 0.010, -0.014, -0.034, -0.047, -0.050])
        return (line - Q[:, 2]) * 0.8

    def silk(Q):
        t = 0.0165 + 0.0055 * np.exp(-(((Q - np.array([0, 0.070, 0.065])) / np.array([0.07, 0.05, 0.06])) ** 2).sum(1))
        e = edge(Q)
        # Folded under at the edge, so it's rounder there.
        return S.smax(hd.skull(Q) - t, e, 0.007)
    knot = np.array([0.0, 0.1235, -0.044])
    dirs = lambda x, y, z: Vector(hd.out(surface(silk, (x, y, z))))
    fs = []
    for sx in (1, -1):
        for (x0, y0, z0), (x1, y1, z1), (x2, y2, z2), a_ in (((0.20, 1.0, -0.42), (0.75, 0.55, 0.10), (0.80, -0.45, 0.34), 0.0028), ((0.16, 1.0, -0.36), (0.62, 0.62, 0.42), (0.55, -0.62, 0.72), 0.0026), ((0.10, 1.0, -0.30), (0.36, 0.72, 0.80), (0.22, -0.30, 1.0), 0.0022),
                                                         ((0.26, 1.0, -0.48), (0.90, 0.45, -0.14), (0.95, -0.12, 0.10), 0.0026)):
            j = rnd.uniform(-0.05, 0.05)
            fs.append(Fold([dirs(sx * x0, y0, z0), dirs(sx * (x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2 + j), dirs(sx * x1, y1, z1 + j), dirs(sx * (x1 + x2) / 2, (y1 + y2) / 2, (z1 + z2) / 2 + j), dirs(sx * x2, y2, z2)], 0.0150, a_, ends=0.6))
    pale = lambda pts: np.where((np.abs(edge((pts - hd.o) / hd.k) + 0.0125) < 0.0018)[:, None], np.array([1.34, 1.28, 1.26]), np.where((np.abs(edge((pts - hd.o) / hd.k) + 0.0185) < 0.0012)[:, None], np.array([1.22, 1.17, 1.16]), 1.0))
    parts.append(cover(hd, "scarf", scarf, silk, ((-0.11, -0.125, -0.08), (0.11, 0.15, 0.15)), 520, folds=fs, rough=0.0008, paint=pale))
    # Its point behind, the knot and the two ends, which swing.
    kn = Vector(hd.out(knot))
    sb = sway("scarf", kn, kn + Vector((0, 0.010, -0.105)), "head")

    def w_end(c):
        k = 0.7 * sstep(kn.z - 0.012, kn.z - 0.085, c.z)
        return {"head": 1.0 - k, sb: k}
    q = []
    for i in range(9):
        t = i / 8.0
        half = 0.060 * (1.0 - t) ** 0.8 + 0.004
        z = -0.030 - 0.085 * t
        q.append([list(hd.out((half * u, 0.112 + 0.012 * math.sin(math.pi * min(1.0, t * 1.4)) * (1.0 - u * u) - 0.55 * half * u * u, z + 0.010 * u * u))) for u in np.linspace(-1, 1, 11)])
    parts.append(piece(grid_object("scarf_point", np.array(q), scarf), "hat", w=w_end, tris=60, after=lambda o: solid(o, 0.0030)))
    parts.append(piece(drape(ball("knot", kn + Vector((0, 0.004, 0)), (0.0175, 0.0120, 0.0135), scarf, 3), [Fold([kn + Vector((-0.012, 0.015, 0.008)), kn + Vector((0.0, 0.018, 0.0)), kn + Vector((0.010, 0.015, -0.010))], 0.007, 0.0026)]), "hat", bone="head", tris=70))
    for sx, L in ((1, 0.098), (-1, 0.086)):
        rows = []
        for i in range(10):
            t = i / 9.0
            c = kn + Vector((sx * (0.008 + 0.030 * t ** 0.8), 0.008 + 0.016 * math.sin(t * 2.4), -L * t))
            half = float(np.interp(t, [0, 0.15, 0.6, 0.85, 1.0], [0.0065, 0.0100, 0.0190, 0.0170, 0.0030]))
            rows.append([list(c + Vector((u * half, 0.0045 * math.cos(u * 2.6 + sx) * t, 0.012 * u * sx * t))) for u in np.linspace(-1, 1, 7)])
        parts.append(piece(grid_object("scarf_end", np.array(rows)[:, ::-1], scarf), "hat", w=w_end, tris=46, after=lambda o: solid(o, 0.0028)))

    low = hairline(0.060, -0.030, -0.078)
    parts.append(hd.pelt("hair", hair, "hair", lambda Q: np.interp(Q[:, 2], [-0.08, -0.02, 0.05], [0.010, 0.010, 0.0115]) - 0.005 * np.exp(-(Q[:, 0] / 0.005) ** 2) * (Q[:, 1] < 0.0),
                         lambda Q: np.maximum(low(Q), -edge(Q) - 0.014), 300, tone=0.72))
    st = []

    def lk(x, y, z, L, wide, thick, l0, l1, free=1.0, k=5):
        st.append(((x, y, z), L * rnd.uniform(0.94, 1.08), wide, thick, l0, l1, free, k))
    for sx in (1, -1):
        for x, z, L in ((0.002, 0.079, 0.094), (0.010, 0.080, 0.090), (0.019, 0.080, 0.082), (0.029, 0.078, 0.078), (0.040, 0.072, 0.072)):
            lk(sx * x, -0.078 + 0.25 * x, z, L, 0.0165, 0.0060, 0.0085, 0.0115, 1.0, 6)
        for y, z, L in ((-0.048, 0.052, 0.062), (-0.040, 0.048, 0.070), (-0.031, 0.044, 0.066), (-0.021, 0.040, 0.056)):
            lk(sx * 0.066, y, z, L, 0.0150, 0.0055, 0.0085, 0.0095, 0.9, 5)
        for x, L in ((0.012, 0.058), (0.034, 0.060), (0.054, 0.056), (0.066, 0.050)):
            lk(sx * x, 0.108 - 5.5 * x * x, -0.042 + 0.2 * x, L, 0.026, 0.0080, 0.0090, 0.0130, 0.75, 4)

    def flow(p, t):
        x, y, z = p
        sx = 1.0 if x > 0 else -1.0
        if y > 0.02:
            return (-0.25 * sx * t, -0.2 * t, -1.0)
        if abs(x) < 0.055 and z > 0.045:
            return (sx, 0.42, -0.45 - 0.5 * t)
        return (0.05 * sx, 0.30 - 0.30 * t, -1.0)
    parts.append(hd.locks("hair_locks", st, flow, hair, "hair", under=True))
    finish(name, P, s, parts, size=SIZE, sharp=SHARE)


def spanner(at, up, out, long_, m):
    """An open spanner, `long_` from end to end, its middle at `at`, flat against what it
    hangs on (`out` is the way out of that)."""
    side = up.cross(out).normalized()
    half, jaw, tail, slot = 0.0075, 0.0205, 0.0165, 0.0088
    pts = []
    a0, a1 = math.asin(slot / jaw), math.pi - math.asin(half / jaw)
    for i in range(6):
        a = a0 + (a1 - a0) * i / 5.0
        pts.append((jaw * math.sin(a), long_ / 2 + jaw * math.cos(a)))
    a1 = math.pi - math.asin(half / tail)
    for i in range(7):
        a = a1 - 2 * a1 * i / 6.0
        pts.append((tail * math.sin(a), -long_ / 2 - tail * math.cos(a)))
    pts += [(-x, y) for x, y in pts[5::-1]]
    pts += [(-slot, long_ / 2 - 0.004), (slot, long_ / 2 - 0.004)]
    bm = bmesh.new()
    rows = [[bm.verts.new(at + side * x + up * y + out * h) for x, y in pts] for h in (0.0065, 0.0)]
    bm.faces.new(rows[0])
    bm.faces.new(rows[1][::-1])
    n = len(pts)
    for i in range(n):
        bm.faces.new((rows[0][i], rows[1][i], rows[1][(i + 1) % n], rows[0][(i + 1) % n]))
    bm.normal_update()
    bm.faces.ensure_lookup_table()
    if bm.faces[0].normal.dot(out) < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
        bm.normal_update()
    bmesh.ops.triangulate(bm, faces=bm.faces[:2])
    ob = K.new_object("spanner", bm, m)
    return ob


def build_coull():
    """Sandy Coull, ice-plant engineer, late forties, thickset: a faded blue boiler suit
    into white rubber boots, a sandy beard under a dark flat cap, a rag hanging from his
    back pocket and a spanner at his hip."""
    begin(0.66, coarse=True)
    name, s = "folk_coull", 0.985
    P = joints(wide=1.10, hips=1.06)
    M = common_mats(skin=(0.775, 0.555, 0.445), brows=(0.47, 0.335, 0.205), iris=(0.25, 0.33, 0.37))
    blue = mat("boiler_suit", (0.325, 0.385, 0.460), relief='cloth')
    blue_d = mat("boiler_suit_dark", (0.265, 0.320, 0.392), relief='cloth')
    vest = mat("vest", (0.66, 0.63, 0.56), 'rib', (0.52, 0.49, 0.43), size=0.0095)
    rubber, rim = mat("white_boots", (0.795, 0.785, 0.745), relief='leather'), mat("white_rim", (0.62, 0.60, 0.55))
    tweed = mat("flat_cap", (0.170, 0.160, 0.158), relief='cloth')
    sandy = mat("beard", (0.505, 0.365, 0.235), relief='hair')
    rnd = random.Random(31)
    legs = trousers(P, blue, end=0.372, girth=1.12, low=1.10, seed=13, piles=3, hidden=lambda c: c.z > 0.985 or (c.y > 0.05 and 0.051 < abs(c.x) < 0.111 and 0.827 < c.z < 0.913), tris=1500)
    parts = legs + wellies(P, rubber, mat("pale_sole", (0.47, 0.43, 0.37)), rim, top=0.368, tris=330, fat=1.20)
    # The top of the suit: gathered into its waistband, and out over his belly.
    T = coat_rows(P, [(0.950, 0.004, 0.174, 0.140, 0.130, 2.5), (0.975, 0.003, 0.175, 0.143, 0.127, 2.5), (1.010, 0.0, 0.184, 0.160, 0.130, 2.5), (1.06, -0.004, 0.194, 0.174, 0.133, 2.5), (1.14, -0.006, 0.196, 0.176, 0.130, 2.5),
                      (1.22, -0.004, 0.194, 0.163, 0.127, 2.5), (1.30, 0.0, 0.194, 0.149, 0.127, 2.6)], neck=0.074)
    open_ = lambda z: float(np.interp(z, [0.95, 1.36, 1.43, 1.50], [0.0, 0.0, 0.040, 0.050]))
    wt = w_torso(P)
    folds = coat_folds(T, rnd, 1.02, 0.955, 1.15, belt=0.985, chest=0.8)[:-15]
    for f in folds[12:]:
        # Its gathers, softer than a belted coat's.
        f.amp, f.w = f.amp * 0.5, f.w * 1.25
    folds += [Fold(around(T, keys), 0.024, a_, sag=0.5, ends=0.45) for keys, a_ in (([(-62, 1.13), (-20, 1.085), (30, 1.10)], 0.0060), ([(64, 1.075), (24, 1.05), (-24, 1.055)], 0.0055), ([(60, 1.22), (110, 1.17), (160, 1.19)], 0.0065), ([(300, 1.20), (250, 1.15), (200, 1.18)], 0.0065))]
    parts.append(coat(T, P, blue, blue_d, 0.955, 1.478, wt, folds, open_=open_, tris=1750, inside=1.0, edge=0.0, hem=0.0, seed=8, rim=True, sleeved=True))
    parts.append(girdle(T, 0.952, 0.992, blue_d, wt, out=0.0020, tris=210))
    parts.append(placket(T, [(-0.014, 0.990), (0.020, 0.990), (0.020, 1.350), (-0.014, 1.350)], blue, wt, 0.0016, 0.0032, 14))
    for z in (0.973, 1.070, 1.160, 1.250, 1.335):
        parts.append(piece(button(T, 0.003, z, M["button"], r=0.0085, out=0.0050), "buttons", w=pinned(wt, T.front(0.003, z)[0])))
    for sx in (1, -1):
        parts.append(piece(T.patch("pocket", mirror([(0.052, 1.165), (0.138, 1.165), (0.138, 1.262), (0.052, 1.262)], sx), blue, out=0.001, thick=0.0045, puff=0.005), "trim", w=wt, tris=110))
        parts.append(piece(T.patch("flap", mirror([(0.049, 1.236), (0.095, 1.226), (0.141, 1.236), (0.141, 1.270), (0.049, 1.270)], sx), blue_d, out=0.0065, thick=0.0035), "trim", w=wt, tris=70))
    parts.append(collar(blue, neckline(0.076, 0.075, 0.077, 1.463, 0.018), lambda c: 0.012 + 0.020 * c, lambda c: 0.040, lambda c: 0.050 - 0.010 * c, 64, tris=290, lean=0.006, thick=0.0050, over=T))
    # The collar of a wool vest at his throat.
    V = coat_rows(P, [(1.29, 0.0, 0.16, 0.118, 0.10, 2.5), (1.34, 0.0, 0.16, 0.112, 0.10, 2.5)], neck=0.070, k=0.90, slim=0.86)
    parts += throat(V, P, vest, 1.33, [St((0, 0.012, 1.457), 0.0880, 0.0715, 0.0760), St((0, 0.011, 1.467), 0.0670, 0.0680, 0.0690), St((0, 0.009, 1.482), 0.0640, 0.0660, 0.0670)], name="vest", deg=48, tris=100, lip=(0.006, 0.014), rows=(0.28, 0.56))
    parts += sleeves(T, P, blue, girth=1.08, end=0.985, tris=740, seed=19, amp=1.1, m_roll=blue_d)
    parts += hands(P, M["skin"], 1.10, tris=420)
    # The seat of the trousers, to lay pockets on: the rag and the spanner go there.
    B = Torso([(0.78, 0.008, 0.19, 0.12, 0.13, 2.6), (0.86, 0.008, 0.180, 0.124, 0.139, 2.6), (0.96, 0.006, 0.172, 0.120, 0.132, 2.6), (1.03, 0.005, 0.165, 0.115, 0.12, 2.6)])
    B.wear(legs[0])

    def seat(c, swing=0.0, sb=None):
        h = sstep(P["hip.L"].z - 0.06, P["hip.L"].z + 0.05, c.z)
        side = "L" if c.x > 0 else "R"
        w = {"hips": h, "thigh." + side: 1.0 - h}
        if sb:
            w = {b: x * (1.0 - swing) for b, x in w.items()}
            w[sb] = swing
        return w
    for sx in (1, -1):
        parts.append(piece(B.patch("back_pocket", mirror([(0.040, 0.815), (0.122, 0.815), (0.126, 0.925), (0.038, 0.925)], -sx), blue, out=0.0005, thick=0.0035, back=True), "trim", w=seat, tris=80))
    rag_m = mat("rag", (0.560, 0.470, 0.380), 'check', (0.42, 0.20, 0.17), size=0.050, relief='cloth')
    p0, n0 = B.back(-0.086, 0.915, 0.010)
    sb = sway("rag", p0, p0 - Z * 0.17, "hips")
    G, hang = [], [-1.0] * 15
    for i in range(15):
        # Out of the pocket, over the seat, and straight down from there.
        t_ = i / 14.0
        z = 0.938 - 0.185 * t_ ** 0.92
        half = 0.021 + 0.026 * math.sin(min(1.0, t_ * 1.5) * math.pi / 2)
        row = []
        for j in range(15):
            u = -1.0 + 2.0 * j / 14.0
            q, n = B.back(-0.086 + half * u * (1.0 + 0.10 * math.sin(7 * t_)), max(z, 0.80), 0.015)
            hang[j] = max(hang[j], q.y)
            wave = 0.0075 * math.sin(u * 5.2 + 0.8) * (0.5 + 0.8 * t_)
            row.append([q.x, hang[j] + 0.008 + wave, z - 0.018 * abs(u) * t_ + 0.010 * u * t_])
        G.append(row)
    parts.append(piece(grid_object("rag", np.array(G), rag_m), "kit", w=lambda c: seat(c, 0.16 * sstep(0.90, 0.76, c.z), sb), tris=170, after=lambda o: solid(o, 0.0035)))
    ang = math.radians(24)
    # It hangs in its loop, flat on his hip.
    q, n = B.on(ang, 0.990, 0.026)
    b = B.on(ang, 0.800, 0.013)[0]
    up = (q - b).normalized()
    parts.append(piece(spanner(q.lerp(b, 0.46), up, (n - up * n.dot(up)).normalized(), 0.185, M["steel"]), "kit", bone="hips", crease=math.radians(30)))
    a, n = B.on(ang, 0.940, 0.006)
    e = Z.cross(n).normalized()
    parts.append(piece(band("loop", [a - e * 0.026, a - e * 0.015 + n * 0.013, a + n * 0.018, a + e * 0.015 + n * 0.013, a + e * 0.026], [n] * 5, 0.022, 0.0025, mat("loop", (0.20, 0.13, 0.085), relief='leather')), "kit", bone="hips"))
    hd = Head("coull", 1.03)
    parts += hd.parts(M, P, tris=1620, rosy=1.15)
    parts += hd.brows(M["brows"], thick=1.15, bushy=4)
    cap, edge = flat_cap(hd, tweed)
    parts += cap
    parts.append(groom(hd, "hair", sandy, lambda Q: np.interp(Q[:, 2], [-0.06, 0.02], [0.0065, 0.0095]), under(hairline(0.060, -0.012, -0.062), edge), lambda p, t: (0.0, 0.5 if p[1] < 0.05 else 0.1, -0.9), 300, long_=0.04, seed=4))
    parts += whiskers(hd, sandy, full=1.0, long_=0.9, tris=620, seed=9)
    finish(name, P, s, parts, size=SIZE, sharp=SHARE)


def build_duthie():
    """Morag Duthie, publican, about fifty, sturdy, a strong face: a wine-red jumper with its
    sleeves pushed up, a dark skirt to below the knee, a broad white bib apron tied behind,
    dark hair up in a bun."""
    begin(0.66, coarse=True)
    name, s = "folk_duthie", 0.95
    P = joints(wide=0.98, hips=1.08)
    M = common_mats(skin=(0.800, 0.585, 0.475), brows=(0.17, 0.115, 0.09), iris=(0.23, 0.17, 0.11))
    wine = mat("jumper", (0.385, 0.128, 0.155), relief='cloth')
    wine_r = mat("jumper_rib", (0.365, 0.116, 0.142), 'rib', (0.245, 0.072, 0.092), size=0.0115)
    skirt_m, skirt_in = mat("skirt", (0.165, 0.158, 0.180), relief='cloth'), mat("skirt_in", (0.10, 0.095, 0.11))
    white = mat("apron", (0.800, 0.785, 0.735), relief='cloth')
    dark = mat("hair", (0.175, 0.115, 0.090), relief='hair')
    rnd = random.Random(41)
    hem = 0.415
    parts = stockings(P, mat("stockings", (0.150, 0.130, 0.130)), fat=1.06)
    parts += shoes(P, mat("shoes", (0.105, 0.090, 0.088), relief='leather'), M["sole"], fat=0.98, laces=mat("lace", (0.06, 0.055, 0.055)))
    # The skirt.
    K_ = Torso([(hem, 0.010, 0.222, 0.172, 0.192, 2.5), (0.60, 0.010, 0.215, 0.165, 0.188, 2.5), (0.80, 0.010, 0.207, 0.156, 0.180, 2.5), (0.90, 0.008, 0.198, 0.149, 0.168, 2.5), (1.00, 0.006, 0.170, 0.133, 0.138, 2.4), (1.06, 0.006, 0.156, 0.124, 0.118, 2.4)])
    sk = skirt_bones(K_, P, hem, names=("skirt.L", "skirt.R", "skirt.B"))
    ws = w_long(P, hem, sk, middle=0.06, front=0.40, calf=0.60)
    front = -math.pi / 2
    bib = lambda z: float(np.interp(z, [1.02, 1.06, 1.12, 1.20, 1.335], [1.12, 0.98, 0.76, 0.64, 0.555]))
    low = 0.480
    wrap = lambda z: 1.95 - 0.55 * sstep(low + 0.12, low, z) ** 2

    def aproned(c):
        """Well under the apron."""
        a = abs((math.atan2(c.y - 0.004, c.x) - front + math.pi) % TAU - math.pi)
        return a < (wrap(c.z) if c.z < 1.02 else bib(c.z)) - 0.17 and low + 0.030 < c.z < 1.295

    def pressed(G):
        # Drawn in under the apron, by its hem and its sides, more the further in.
        a = np.abs((np.arctan2(G[..., 1] - 0.004, G[..., 0]) - front + math.pi) % TAU - math.pi)
        side = (np.vectorize(wrap)(G[..., 2]) - a) * 0.20
        return 0.016 * sstep_(-0.002, 0.030, np.minimum(side, G[..., 2] - low)) * (G[..., 2] < 0.90)
    fl = []
    for i in range(12):
        d = 360.0 * (i + 0.5 + rnd.uniform(-0.25, 0.25)) / 12
        fl.append(Fold(around(K_, [(d, 0.93 - rnd.uniform(0, 0.06)), (d + rnd.uniform(-4, 4), 0.68), (d + rnd.uniform(-6, 6), hem - 0.09)], 10), 0.034, 0.0115 * rnd.uniform(0.6, 1.15), ends=0.5))
    parts.append(coat(K_, P, skirt_m, skirt_in, hem, 1.015, ws, fl, tris=1250, inside=0.66, hem=0.022, seed=3, hidden=aproned, press=pressed))
    # The jumper: fitted, ribbed at the welt, the neck and the cuffs.
    T = coat_rows(P, [(0.950, 0.007, 0.191, 0.148, 0.160, 2.45), (0.985, 0.006, 0.180, 0.143, 0.147, 2.45), (1.03, 0.005, 0.173, 0.141, 0.133, 2.4), (1.09, 0.003, 0.168, 0.143, 0.121, 2.4), (1.19, -0.002, 0.172, 0.157, 0.119, 2.4),
                      (1.275, -0.006, 0.177, 0.168, 0.120, 2.45), (1.335, -0.002, 0.175, 0.150, 0.119, 2.5)], neck=0.066, k=0.98)
    wt = w_torso(P)

    def body(c):
        # Above the hips it is the trunk's; over them it goes as the skirt under it.
        return wt(c) if c.z >= P["hips"].z - 0.03 else ws(c)
    folds = coat_folds(T, rnd, 1.05, 0.95, 0.75, belt=None, chest=0.7)[:-11]
    parts.append(coat(T, P, wine, None, 0.978, 1.492, body, folds, tris=1200, inside=0.9, hem=0.0, seed=8, thick=0.005, hidden=aproned, sleeved=True))
    w_ = T.grid(0.948, 0.992, None, n=150, step=0.004)
    parts.append(piece(without(grid_object("welt", (w_ - grid_normals(w_, True) * 0.0042)[:, ::-1], wine_r, closed=True), aproned), "hem", w=body, tris=190, after=lambda o: solid(o, 0.004)))
    neck = Tube([St((0, 0.014, 1.468), 0.0760, 0.0760, 0.0770), St((0, 0.012, 1.488), 0.0680, 0.0695, 0.0700), St((0, 0.009, 1.507), 0.0625, 0.0645, 0.0650)], n=72, step=0.004, lip=(0.006, 0.014))
    parts.append(neckband(neck, "neckband", wine_r, w=body))
    parts += sleeves(T, P, wine, girth=0.98, end=0.40, tris=620, seed=19, amp=1.15, wrist=1.01, m_roll=wine_r)
    parts += hands(P, M["skin"], 0.98, tris=640, arm=(0.30, 1.05))
    # The apron: its bib, its skirt wrapped well round her, its strings.
    white_in = mat("apron_in", (0.62, 0.61, 0.57), relief='cloth')

    def lie(ang, z, out):
        """On whatever is outermost there, smooth over its folds."""
        W = T if z > 0.950 else K_
        k = sstep(0.950, 0.915, z)
        p, n = W.around(ang, z)
        q, _ = W.on(ang, z)
        d = max(0.0115 + 0.004 * k, (q - p).dot(n) + 0.0065) + 0.0090 * sstep(0.68, 0.52, z)
        return p + n * (d + out + (0.0070 * (1.0 - k) * sstep(0.950, 0.949, z))), n

    def sheet(nm, zs, half, cols, out, m, tris, folds=()):
        G = []
        for z in zs:
            h = half(z)
            G.append([list(lie(front + h * u, z, out)[0]) for u in np.linspace(-1, 1, cols)])
        G = np.array(G)
        # The cloth bridges the hollows: smooth it both ways.
        for _ in range(3):
            H = G.copy()
            H[1:-1] = (G[:-2] + 2 * G[1:-1] + G[2:]) / 4
            G = H.copy()
            G[:, 1:-1] = (H[:, :-2] + 2 * H[:, 1:-1] + H[:, 2:]) / 4
        G = drape_points(G, folds, 0.0009, 5, flip=True)
        ob = grid_object(nm, G[:, ::-1], m)
        if ob.data.polygons[len(ob.data.polygons) // 2].normal.y > 0:
            ob.data.flip_normals()
        return piece(ob, "trim", w=body, tris=tris, after=lambda o: solid(o, 0.0035, white_in), clear=True)
    bf = [Fold([lie(front + a0, z0, 0)[0], lie(front + a1, z1, 0)[0], lie(front + a2, z2, 0)[0]], 0.020, am, ends=0.5) for a0, z0, a1, z1, a2, z2, am in
          ((0.30, 1.30, 0.16, 1.22, 0.10, 1.12, 0.0035), (-0.30, 1.29, -0.18, 1.20, -0.14, 1.11, 0.0035), (-0.45, 1.13, 0.0, 1.095, 0.42, 1.12, 0.0035))]
    parts.append(sheet("bib", np.linspace(1.335, 1.030, 34), bib, 41, 0.0, white, 190, bf))
    af = []
    for i in range(9):
        a = -1.5 + 3.0 * (i + 0.5 + rnd.uniform(-0.2, 0.2)) / 9
        af.append(Fold([lie(front + a, 1.03, 0)[0], lie(front + a * 1.02, 0.86, 0)[0], lie(front + a * 1.03, 0.66, 0)[0], lie(front + a * 1.03, low - 0.08, 0)[0]], 0.028, 0.0088 * rnd.uniform(0.6, 1.2), ends=0.35))
    parts.append(sheet("apron", np.linspace(1.040, low, 52), wrap, 71, 0.0015, white, 520, af))
    ring = [lie(front + TAU * i / 44, 1.043 + 0.010 * (0.5 - 0.5 * math.cos(TAU * i / 44)), 0.0040) for i in range(45)]
    parts.append(sheet("apron_band", np.linspace(1.061, 1.026, 6), lambda z: 1.96, 61, 0.0042, white, 170))
    parts.append(piece(band("apron_strings", [q for q, _ in ring[14:-14]], [n for _, n in ring[14:-14]], 0.019, 0.0028, white), "belt", w=body, tris=70, clear=True))
    for sx in (1, -1):
        # From the bib's corner up over the shoulder and round behind the neck, flat on her.
        loop = []
        c = Vector((0.0, 0.010, 1.400))
        q0 = lie(front + sx * 0.50, 1.328, 0.002)[0] - c
        for t_ in np.linspace(0, 1, 11):
            way = Vector(K.curve([0, 0.34, 0.56, 0.78, 1.0], [tuple(q0), (sx * 0.108, -0.075, 0.034), (sx * 0.106, 0.004, 0.062), (sx * 0.074, 0.072, 0.066), (0.0, 0.098, 0.062)], t_)[0]).normalized()
            p, n, fold = T.through(c, way)
            up = max(0.0, fold) + 0.0045
            loop.append((p + n * (up if t_ > 0 else max(up, (c + q0 - p).dot(n) + 0.001)), n))
        if sx < 0:
            loop.reverse()
        parts.append(piece(band("apron_neck", [q for q, _ in loop], [n for _, n in loop], 0.017, 0.0028, white), "belt", w=body, clear=True))
    # The bow, and its ends, which swing.
    kn, n = lie(math.pi / 2, 1.053, 0.010)
    sb = sway("apron", kn, kn + Vector((0, 0.020, -0.21)), "hips")
    parts.append(piece(drape(ball("bow_knot", kn, (0.0150, 0.0105, 0.0135), white, 3), [], 0.0008, 2), "belt", bone="hips", tris=40))

    def w_tie(c):
        # They lie on the skirt and go with it, swinging a little.
        k = 0.12 * sstep(0.03, 0.17, (c - kn).length)
        return {**{b: x * (1.0 - k) for b, x in body(c).items()}, sb: k}
    for sx in (1, -1):
        loop = [kn + Vector((sx * x, y, z)) for x, y, z in ((0.004, 0.004, 0.0), (0.030, 0.012, 0.022), (0.062, 0.010, 0.020), (0.074, 0.007, 0.002), (0.058, 0.014, -0.014), (0.028, 0.013, -0.010), (0.004, 0.006, -0.002))]
        parts.append(piece(band("bow_loop", loop, [Vector((0.25 * sx, 0.55, 0.8))] * 2 + [Vector((sx, 0.3, 0.3))] * 2 + [Vector((0.1 * sx, 0.5, -0.85))] * 3, 0.021, 0.0026, white), "belt", bone="hips", tris=60))
        tail = [kn + Vector((sx * 0.004, 0.006, -0.004))]
        for t_ in np.linspace(0.16, 1, 7):
            q, n = K_.around(math.pi / 2 - sx * (0.03 + 0.20 * t_), 1.048 - (0.20 if sx > 0 else 0.175) * t_)
            tail.append(q + n * (0.026 - 0.004 * t_))
        parts.append(piece(band("bow_end", tail, [Vector((0.15 * sx, 1.0, 0.1))] * 8, 0.022, 0.0026, white), "belt", w=w_tie, tris=46))
    hd = Head("duthie", 0.985)
    parts += hd.parts(M, P, tris=1700, rosy=1.0)
    parts += hd.brows(M["brows"], thick=0.85, lift=0.0020, inner=0.0146)
    # A plain gold stud in each ear.
    gold = mat("gold", (0.600, 0.465, 0.225))
    for sx in (1, -1):
        x = np.linspace(0.100, 0.055, 200)
        f = hd.field(np.stack([sx * x, np.full(200, 0.0125), np.full(200, -0.0395)], 1))
        parts.append(piece(ball("stud", Vector(hd.out((sx * (x[int(np.argmax(f < 0.0))] + 0.0008), 0.0125, -0.0395))), (0.0030, 0.0040, 0.0040), gold, 1), "buckle", bone="head"))
    bun = np.array([0.0, 0.118, 0.066])

    def flow(p, t):
        d = bun - p
        return tuple(d + np.array([0.0, 0.0, 0.012 if p[1] < 0.0 else 0.0]))
    def drawn(Q):
        ang = np.arctan2(np.abs(Q[:, 0]), -Q[:, 1] + 0.012)
        line = np.interp(ang, [0.0, 0.22, 0.45, 0.68, 0.92, 1.15, 1.38, 1.62, 1.8, 2.2, 2.7, math.pi], [0.0645, 0.0660, 0.0655, 0.0575, 0.040, 0.022, 0.006, 0.006, -0.002, -0.030, -0.058, -0.060])
        return (line - Q[:, 2]) * 0.8
    part_ = lambda Q: 0.0040 * np.exp(-((Q[:, 0] - 0.018) / 0.004) ** 2) * (Q[:, 1] < 0.02) * (Q[:, 2] > 0.06)
    parts.append(groom(hd, "hair", dark, lambda Q: np.interp(Q[:, 2], [-0.06, 0.0, 0.06, 0.11], [0.0070, 0.0105, 0.0130, 0.0125]) - part_(Q), drawn, flow, 860, long_=0.075, gap=0.0090, wide=0.0085, amp=0.0016, seed=6))
    B = hd.out(bun + np.array([0.0, 0.010, 0.004]))
    ball_ = ball("bun", Vector(B), (0.041, 0.031, 0.039), dark, 4)
    turns = []
    for k in range(5):
        pts = []
        for i in range(14):
            a = TAU * (k / 5.0) + 2.3 * i / 13.0
            r = 0.006 + 0.040 * i / 13.0
            y = 0.031 * math.sqrt(max(0.0, 1.0 - (r / 0.042) ** 2))
            pts.append(Vector(B) + Vector((r * math.cos(a), y, r * math.sin(a))))
        turns.append(Fold(pts, 0.013, 0.0042, ends=0.25))
    ob = drape(ball_, turns, 0.0006, 3)
    lay = ob.data.uv_layers.get("cloth")
    parts.append(piece(ob, "bun", bone="head", tris=230, paint=lambda p: np.full((len(p), 3), 0.95)))
    st = []
    for sx in (1, -1):
        for y, z, L, w0_ in ((-0.024, 0.046, 0.058, 0.0070), (-0.012, 0.036, 0.040, 0.0060)):
            st.append(((sx * 0.071, y, z), L, w0_, 0.0024, 0.0060, 0.0026, 1.0, 4))
        st.append(((sx * 0.030, 0.104, -0.046), 0.036, 0.0080, 0.0028, 0.0070, 0.0040, 0.6, 3))
    parts.append(hd.locks("hair_locks", st, lambda p, t: (0.0, 0.10, -1.0), dark, "hair", under=True))
    finish(name, P, s, parts, size=SIZE, sharp=SHARE)


def build_buchan():
    """Jean Buchan, district nurse, mid fifties: a navy cape to the hips, thrown back off her
    arms, over a pale blue-grey uniform to below the knee; white collar and cuffs, a black
    belt with a silver buckle, a fob watch, a small white cap on grey hair rolled up."""
    begin(0.66, coarse=True)
    name, s = "folk_buchan", 0.93
    P = joints(wide=0.92, hips=1.05)
    M = common_mats(skin=(0.805, 0.605, 0.505), brows=(0.42, 0.39, 0.36), iris=(0.24, 0.32, 0.38))
    navy = mat("cape", (0.140, 0.155, 0.230), relief='cloth')
    red = mat("cape_lining", (0.350, 0.125, 0.125))
    cloth = mat("uniform", (0.535, 0.590, 0.640), relief='cloth')
    cloth_in = mat("uniform_in", (0.33, 0.375, 0.42))
    white = mat("linen", (0.815, 0.810, 0.785), relief='cloth')
    black = mat("belt", (0.090, 0.085, 0.090), relief='leather')
    silver = mat("silver", (0.640, 0.650, 0.660), relief='leather')
    grey = mat("hair", (0.535, 0.525, 0.515), relief='hair')
    rnd = random.Random(53)
    hem = 0.425
    parts = stockings(P, mat("stockings", (0.125, 0.115, 0.125)), fat=0.98)
    parts += shoes(P, mat("shoes", (0.095, 0.085, 0.085), relief='leather'), M["sole"], fat=0.94, laces=mat("lace", (0.055, 0.05, 0.05)))
    # The uniform, belted, buttoned down the front.
    T = coat_rows(P, [(hem, 0.010, 0.208, 0.162, 0.180, 2.5), (0.60, 0.010, 0.201, 0.155, 0.175, 2.5), (0.80, 0.010, 0.193, 0.147, 0.167, 2.5), (0.90, 0.008, 0.184, 0.140, 0.156, 2.5), (1.00, 0.006, 0.158, 0.123, 0.129, 2.4),
                      (1.055, 0.006, 0.147, 0.116, 0.111, 2.4), (1.16, 0.002, 0.155, 0.131, 0.111, 2.4), (1.265, -0.003, 0.162, 0.146, 0.113, 2.45), (1.33, 0.001, 0.162, 0.134, 0.113, 2.5)], neck=0.064, k=0.94)
    sk = skirt_bones(T, P, hem, names=("skirt.L", "skirt.R", "skirt.B"))
    wt = w_long(P, hem, sk, middle=0.06, front=0.40, calf=0.60)
    folds = coat_folds(T, rnd, 1.06, hem, 0.95, belt=1.053, chest=0.6)
    for f in folds[12:31]:
        f.amp *= 0.55
    for f in folds[31:]:
        f.amp *= 1.45

    # How far to each side her cape hangs open, by height.
    open_ = lambda z: float(np.interp(z, [0.93, 1.16, 1.27, 1.35, 1.41, 1.45, 1.49], [0.300, 0.292, 0.240, 0.166, 0.098, 0.050, 0.036]))

    def caped(c):
        """Well under the cape."""
        return (c.y > 0.050 and 1.00 < c.z < 1.462) or (c.z > 1.36 and abs(c.x) > open_(c.z) + 0.050)
    parts.append(coat(T, P, cloth, cloth_in, hem, 1.480, wt, folds, tris=1650, inside=0.66, hem=0.024, seed=5, thick=0.005, hidden=caped, sleeved=True))
    parts.append(core(T, P, 0.96))
    parts.append(placket(T, [(-0.013, 0.660), (0.018, 0.660), (0.018, 1.020), (-0.013, 1.020)], cloth, wt, 0.0016, 0.0028, 9))
    parts.append(placket(T, [(-0.013, 1.085), (0.018, 1.085), (0.018, 1.440), (-0.013, 1.440)], cloth, wt, 0.0016, 0.0028, 10))
    for z in (0.760, 0.870, 0.975, 1.135, 1.235, 1.335):
        parts.append(piece(button(T, 0.0025, z, white, r=0.0080, out=0.0045), "buttons", w=pinned(wt, T.front(0.0025, z)[0])))
    parts.append(girdle(T, 1.031, 1.075, black, wt, out=0.0035, thick=0.0040, tris=200))
    for sx in (1, -1):
        q, n = T.front(sx * 0.0175, 1.053, 0.0125)
        parts.append(piece(block("clasp", q, (0.031, 0.0045, 0.042), silver, rot=Matrix.Rotation(math.atan2(n.y, n.x) + math.pi / 2, 3, 'Z'), bevel=0.0015), "buckle", w=pinned(wt, q)))
        parts.append(piece(ball("clasp_boss", q + n * 0.0025, (0.0095, 0.0030, 0.0135), silver, 1), "buckle", w=pinned(wt, q)))
    parts.append(collar(white, neckline(0.072, 0.0705, 0.0735, 1.480, 0.010), lambda c: 0.011 + 0.003 * c, lambda c: 0.040 - 0.016 * c, lambda c: 0.040 - 0.012 * c, 77, tris=260, lean=0.002, thick=0.0040, over=T))
    # The fob watch, on its bar.
    q, n = T.front(0.074, 1.312, 0.0045)
    yaw = Matrix.Rotation(math.atan2(n.y, n.x) + math.pi / 2, 3, 'Z')
    parts.append(piece(block("bar", q, (0.026, 0.0035, 0.0065), silver, rot=yaw), "kit", bone="chest"))
    parts.append(piece(block("fob", q - Z * 0.016 + n * 0.0005, (0.008, 0.0022, 0.026), silver, rot=yaw), "kit", bone="chest"))
    q, n = T.front(0.074, 1.272, 0.0030)
    parts.append(piece(prism("watch", q, q + n * 0.0050, 0.0132, 0.0124, 12, silver), "kit", bone="chest"))
    parts.append(piece(prism("watch_face", q + n * 0.0040, q + n * 0.0056, 0.0098, 0.0096, 10, white), "kit", bone="chest"))
    parts += sleeves(T, P, cloth, girth=0.86, end=0.975, tris=600, seed=23, amp=0.9, wrist=1.0, slack=0, m_roll=white, cuff_girth=1.10)
    parts += hands(P, M["skin"], 0.92, tris=420)
    # The cape: over the shoulders and down behind, its fronts thrown back past the arms.
    C = Torso([(0.930, 0.016, 0.304, 0.176, 0.205, 2.5), (1.10, 0.016, 0.296, 0.168, 0.188, 2.5), (1.22, 0.015, 0.284, 0.158, 0.176, 2.5), (1.32, 0.014, 0.264, 0.146, 0.163, 2.5), (1.385, 0.013, 0.239, 0.134, 0.150, 2.5),
               (1.430, 0.013, 0.200, 0.119, 0.136, 2.5), (1.460, 0.013, 0.156, 0.104, 0.119, 2.4), (1.482, 0.013, 0.114, 0.091, 0.102, 2.2), (1.498, 0.013, 0.081, 0.078, 0.084, 2.0)])
    p0, _ = C.around(math.pi / 2, 1.20)
    p1, _ = C.around(math.pi / 2, 0.93)
    cb = sway("cape", p0, p1, "chest")

    def w_cape(c):
        side = "L" if c.x > 0 else "R"
        arm = 0.92 * sstep(0.10, 0.235, abs(c.x)) * sstep(1.435, 1.26, c.z)
        low_ = sstep(1.20, 0.93, c.z) * (1.0 - arm)
        w = trunk(Vector((c.x, c.y, max(c.z, 1.17))))
        w = {b: x * (1.0 - arm - 0.14 * low_) for b, x in w.items()}
        w["upper_arm." + side] = arm
        w[cb] = 0.14 * low_
        return w
    trunk = w_torso(P)
    cf = []
    for i, d in enumerate((104, 122, 140, 160, 180, 200, 220, 238, 256)):
        d += rnd.uniform(-4, 4)
        cf.append(Fold(around(C, [(d, 1.33 - rnd.uniform(0, 0.05)), (d + rnd.uniform(-3, 3), 1.15), (d + rnd.uniform(-5, 5), 0.86)], 10), 0.030, 0.0125 * rnd.uniform(0.7, 1.15), ends=0.45))
    for sx in (1, -1):
        D = lambda d: d if sx > 0 else 360 - d
        cf.append(Fold(around(C, [(D(62), 1.41), (D(78), 1.30), (D(84), 1.12), (D(86), 0.90)], 12), 0.026, 0.0090, ends=0.4))
    parts.append(coat(C, P, navy, red, 0.930, 1.493, w_cape, cf, open_=open_, tris=950, inside=2.0, hem=0.022, edge=0.010, seed=9, thick=0.0050))
    parts.append(collar(navy, neckline(0.080, 0.077, 0.083, 1.490, 0.012), lambda c: 0.010 + 0.014 * c, lambda c: 0.030 + 0.006 * c, lambda c: 0.030 + 0.008 * c, 30, tris=190, lean=0.005, thick=0.0045, over=C))
    a, b = C.front(0.054, 1.452, 0.004)[0], C.front(-0.054, 1.452, 0.004)[0]
    link_ = [a.lerp(b, u) + Vector((0, -0.010 * math.sin(math.pi * u), -0.010 * math.sin(math.pi * u))) for u in np.linspace(0, 1, 7)]
    parts.append(piece(band("cape_strap", link_, [FWD] * 7, 0.012, 0.0025, black), "belt", bone="chest"))
    for q in (a, b):
        parts.append(piece(ball("cape_button", q + FWD * 0.003, (0.0085, 0.0045, 0.0085), silver, 1), "buttons", bone="chest"))
    # Her head: the hair drawn back off the brow and rolled up at the nape; the cap.
    hd = Head("buchan", 0.965)
    parts += hd.parts(M, P, tris=1700, rosy=0.95)
    parts += hd.brows(M["brows"], thick=0.72, lift=0.0024, inner=0.0146)

    def drawn(Q):
        ang = np.arctan2(np.abs(Q[:, 0]), -Q[:, 1] + 0.012)
        line = np.interp(ang, [0.0, 0.22, 0.45, 0.68, 0.92, 1.15, 1.38, 1.62, 1.8, 2.2, 2.7, math.pi], [0.063, 0.066, 0.066, 0.057, 0.040, 0.024, 0.012, 0.008, 0.000, -0.026, -0.046, -0.048])
        return (line - Q[:, 2]) * 0.8

    def full(Q):
        # Set in a soft wave off the brow.
        return np.interp(Q[:, 2], [-0.05, 0.0, 0.05, 0.11], [0.0090, 0.0125, 0.0150, 0.0130]) + 0.0075 * np.exp(-((Q[:, 2] - 0.088) / 0.026) ** 2 - ((Q[:, 1] + 0.045) / 0.035) ** 2)

    def flow(p, t):
        # Back over the ears, and down behind to the roll.
        x, y, z = p
        b = sstep(0.030, 0.085, y)
        return (-0.25 * x / 0.07 * (1.0 + b), 1.0 - 0.95 * b, 0.35 * sstep(-0.035, -0.060, y) - 0.12 - 1.1 * b)
    parts.append(groom(hd, "hair", grey, full, drawn, flow, 700, long_=0.070, gap=0.0090, wide=0.0090, amp=0.0018, seed=12))
    path = [(-0.074, 0.022, 0.006), (-0.071, 0.052, -0.014), (-0.055, 0.086, -0.030), (-0.028, 0.107, -0.038), (0.0, 0.113, -0.040), (0.028, 0.107, -0.038), (0.055, 0.086, -0.030), (0.071, 0.052, -0.014), (0.074, 0.022, 0.006)]
    rr = [0.0070, 0.0135, 0.0180, 0.0200, 0.0205, 0.0200, 0.0180, 0.0135, 0.0070]
    roll = Tube([St(Vector(hd.out(q)), r) for q, r in zip(path, rr)], n=32, step=0.004, right=Z, front=Vector((0, 1, 0)))
    rf = [Fold(roll.line(*[(roll.len * u, d0 + 210 * u) for u in np.linspace(0.02, 0.98, 14)], n=30), 0.0070, 0.0024, ends=0.15) for d0 in range(0, 360, 45)]
    parts.append(piece(roll.mesh("hair_roll", grey, rf, 0.0004, 3), "bun", bone="head", tris=330))
    st = []
    for sx in (1, -1):
        st.append(((sx * 0.072, -0.018, 0.040), 0.040, 0.0075, 0.0026, 0.0080, 0.0030, 1.0, 4))
    parts.append(hd.locks("hair_locks", st, lambda p, t: (0.0, 0.15, -1.0), grey, "hair", under=True))

    def seat(a, k, up):
        """A ring of the cap: k of its width, `up` above the hair under its edge."""
        out = []
        for q in a:
            x, y = 0.057 * math.sin(q) * k, 0.026 - 0.053 * math.cos(q) * k
            zs = np.linspace(0.05, 0.17, 120)
            f = hd.skull(np.stack([np.full(120, 0.057 * math.sin(q)), np.full(120, 0.026 - 0.053 * math.cos(q)), zs], 1)) - 0.0115
            z = zs[int(np.argmax(f > 0.0))]
            out.append([x, y, z + float(up(0.5 + 0.5 * math.cos(q)))])
        return np.array(out)
    high = lambda f: 0.0200 + 0.0150 * f
    rows = [(0.97, lambda f: -0.006), (1.0, lambda f: 0.0), (1.05, lambda f: 0.55 * high(f)), (1.12, high), (1.06, lambda f: high(f) + 0.0004), (1.00, lambda f: high(f) - 0.0075), (0.60, lambda f: 0.0185 + 0.005 * f), (0.22, lambda f: 0.0215)]
    cap_ = rings(hd, [(lambda a, k=k, up=up: seat(a, k, up)) for k, up in rows], 26, white, "nurse_cap")
    parts.append(piece(cap_, "hat", bone="head", crease=math.radians(35)))
    finish(name, P, s, parts, size=SIZE, sharp=SHARE)


def build_geddes():
    """Tam Geddes, harbour master, sixty-one: a navy double-breasted reefer with brass
    buttons, a white shirt and a black tie, a white-topped peaked cap, short grey hair and
    a big grey moustache."""
    begin(0.66, coarse=True)
    name, s = "folk_geddes", 0.98
    P = joints(wide=1.02, hips=0.98)
    M = common_mats(skin=(0.755, 0.560, 0.465), brows=(0.44, 0.43, 0.415), iris=(0.24, 0.32, 0.37))
    navy = mat("reefer", (0.135, 0.150, 0.222), relief='cloth')
    navy_in = mat("reefer_in", (0.085, 0.09, 0.115))
    shirt = mat("shirt", (0.80, 0.795, 0.775), relief='cloth')
    tie = mat("tie", (0.085, 0.082, 0.092), relief='cloth')
    gold = mat("gold", (0.660, 0.510, 0.235), relief='leather')
    grey = mat("hair", (0.520, 0.510, 0.495), relief='hair')
    rnd = random.Random(61)
    parts = trousers(P, mat("trousers", (0.150, 0.155, 0.185), relief='cloth'), end=0.080, girth=0.97, low=0.95, seat=0.94, knee=0.98, seed=15, hem=True, piles=1, gap=0.034, pile_amp=0.0045, amp=0.85, hidden=tucked(0.785, 0.90), coat=0.785, tris=1420)
    parts += shoes(P, mat("shoes", (0.085, 0.078, 0.076), relief='leather'), M["sole"], laces=mat("lace", (0.05, 0.05, 0.05)))
    # The shirt and tie.
    V = coat_rows(P, [(1.15, 0.0, 0.15, 0.116, 0.10, 2.5), (1.29, 0.0, 0.155, 0.118, 0.10, 2.5)], neck=0.066, k=0.90, slim=0.88)
    front_ = front_only(grid_object("shirt", V.grid(1.185, 1.478, None, n=121)[:, ::-1], shirt, closed=True), 54)
    V.wear(front_)
    parts.append(piece(front_, "trim", bone="chest", tris=130))
    parts.append(placket(V, [(-0.0215, 1.19), (0.0215, 1.19), (0.0110, 1.446), (-0.0110, 1.446)], tie, lambda c: {"chest": 1.0}, 0.0025, 0.0040, 7, clear=True))
    parts.append(piece(V.patch("tie_knot", [(-0.0095, 1.430), (0.0095, 1.430), (0.0165, 1.472), (-0.0165, 1.472)], tie, out=0.008, thick=0.0070), "trim", bone="chest", tris=40, clear=True))
    parts.append(shirt_collar(shirt, V))
    parts.append(core(V, P, 1.33))
    # The reefer, buttoned across.
    hem = 0.785
    T = coat_rows(P, [(hem, 0.006, 0.208, 0.150, 0.154, 2.7), (0.88, 0.006, 0.197, 0.143, 0.145, 2.6), (1.00, 0.005, 0.180, 0.137, 0.128, 2.5), (1.09, 0.004, 0.174, 0.136, 0.119, 2.5), (1.20, 0.001, 0.178, 0.141, 0.120, 2.5), (1.29, -0.001, 0.182, 0.143, 0.124, 2.6)], neck=0.071, k=0.98)
    open_ = lambda z: float(np.interp(z, [0.78, 1.195, 1.23, 1.42, 1.50], [0.0, 0.0, 0.006, 0.050, 0.056]))
    wt = w_torso(P, tails=0.17, skirt=skirt_bones(T, P, hem))
    folds = coat_folds(T, rnd, 1.07, hem, 0.95, flutes=9, chest=0.8)
    # The edge of the left front, lying over the right.
    folds.append(Fold([T.front(-0.066, z)[0] for z in np.linspace(hem - 0.02, 1.215, 12)], 0.0060, 0.0058, ends=0.02))
    folds.append(Fold(around(T, [(-40, 1.10), (0, 1.075), (44, 1.10)]), 0.022, 0.0050, sag=0.4, ends=0.45))
    parts.append(coat(T, P, navy, navy_in, hem, 1.478, wt, folds, open_=open_, tris=1800, inside=0.90, edge=0.0, seed=12, rim=True, sleeved=True))
    for sx in (1, -1):
        width = lambda z: float(np.interp(z, [1.205, 1.235, 1.375, 1.402, 1.448], [0.008, 0.038, 0.090, 0.060, 0.036]))
        parts.append(lapel(T, sx, 1.205, 1.448, open_, width, navy, wt, tris=160, roll=0.009))
        for z in (0.915, 1.040, 1.165):
            q = T.front(sx * 0.064, z)[0]
            parts.append(piece(button(T, sx * 0.064, z, gold, r=0.0125, out=0.0025), "buttons", w=pinned(wt, q)))
        parts.append(piece(T.patch("flap", mirror([(0.082, 0.868), (0.166, 0.858), (0.167, 0.900), (0.082, 0.910)], sx), navy, out=0.0015, thick=0.0045), "hem", w=wt, tris=60))
    parts.append(collar(navy, neckline(0.074, 0.073, 0.075, 1.466, 0.016), lambda c: 0.014 + 0.018 * c, lambda c: 0.034 + 0.002 * c, lambda c: 0.034 + 0.010 * c, 42, tris=280, lean=0.006, thick=0.0055, over=T))
    parts += sleeves(T, P, navy, girth=1.0, end=0.975, tris=740, seed=29, amp=0.95)
    for side, sx in SIDES:
        # A gold ring on each cuff.
        E, W = P["elbow." + side], P["wrist." + side]
        dl = (W - E).normalized()
        tip = E.lerp(W, 0.975)
        t = Tube([St(tip - dl * 0.048, 0.0530, 0.0550), St(tip - dl * 0.0465, 0.0572, 0.0592), St(tip - dl * 0.0365, 0.0568, 0.0588), St(tip - dl * 0.035, 0.0530, 0.0550)], n=28, step=0.003)
        ob = t.mesh("ring." + side, gold, caps=(False, False))
        parts.append(piece(ob, "cuffs", w=K.w_arm(P, side), low=t.cut_down("ring." + side, gold, (0, 1, len(t.G) - 2, len(t.G) - 1), 2, (False, False))))
    parts += hands(P, M["skin"], 1.05, tris=430)
    hd = Head("geddes", 1.0)
    parts += hd.parts(M, P, tris=1750, rosy=1.05)
    parts += hd.brows(M["brows"], thick=1.15, bushy=5)
    cap, edge = peaked_cap(hd, mat("cap_top", (0.800, 0.795, 0.770), relief='cloth'), mat("cap_band", (0.075, 0.075, 0.085), relief='cloth'), mat("cap_peak", (0.055, 0.055, 0.060)), gold)
    parts += cap
    parts.append(groom(hd, "hair", grey, lambda Q: np.interp(Q[:, 2], [-0.06, 0.02], [0.0050, 0.0075]), under(hairline(0.058, -0.010, -0.058), edge), lambda p, t: (0.0, 0.5 if p[1] < 0.05 else 0.1, -0.9), 330, long_=0.035, seed=4))
    st = []
    for sx in (1, -1):
        for x, y, z, L, wd, l1 in ((0.0040, -0.0905, -0.0520, 0.034, 0.0165, 0.0080), (0.0140, -0.0870, -0.0525, 0.034, 0.0165, 0.0080), (0.0240, -0.0800, -0.0545, 0.030, 0.0150, 0.0065), (0.0310, -0.0730, -0.0590, 0.022, 0.0110, 0.0045), (0.0090, -0.0890, -0.0565, 0.026, 0.0140, 0.0085), (0.0190, -0.0840, -0.0585, 0.024, 0.0130, 0.0075)):
            st.append(((sx * x, y, z), L, wd, 0.0068, 0.0040, l1, 1.0, 4))
        for y, z in ((-0.020, 0.020), (-0.012, 0.012)):
            st.append(((sx * 0.072, y, z), 0.034, 0.0120, 0.0028, 0.0040, 0.0020, 1.0, 3))

    def flow(p, t):
        if abs(p[0]) > 0.055:
            return (0.0, 0.1, -1.0)
        return ((1.0 if p[0] >= 0 else -1.0) * (1.0 - 0.55 * t), 0.2, -0.30 - 0.75 * t)
    parts.append(hd.locks("moustache", st, flow, grey, "beard", under=True, tone=0.88))
    finish(name, P, s, parts, size=SIZE, sharp=SHARE)


def build_main():
    """Peter Main, net-mender. He is thirty-two; his hair went white the night the Guiding
    Star was lost. A cream Aran jumper, a dark flat cap, brown cords and boots, a coil of
    tarred twine across his chest."""
    begin(0.66, coarse=True)
    name, s = "folk_main", 1.0
    P = joints(wide=1.0, hips=0.97)
    M = common_mats(skin=(0.800, 0.600, 0.500), brows=(0.50, 0.475, 0.44), iris=(0.22, 0.30, 0.33))
    cream_c, cream_d = (0.765, 0.728, 0.635), (0.600, 0.555, 0.460)
    T = coat_rows(P, [(0.900, 0.007, 0.188, 0.141, 0.152, 2.5), (0.950, 0.007, 0.183, 0.140, 0.146, 2.5), (1.02, 0.006, 0.177, 0.140, 0.131, 2.5), (1.10, 0.004, 0.175, 0.139, 0.121, 2.5), (1.20, 0.001, 0.179, 0.141, 0.121, 2.5), (1.29, 0.0, 0.181, 0.140, 0.123, 2.6)], neck=0.069, k=0.98)
    G = T.grid(1.0, 1.35, None, n=150)
    girth = float(np.sqrt((np.diff(np.concatenate([G, G[:, :1]], 1), axis=1) ** 2).sum(-1)).sum(1).mean())
    aran = mat("aran", cream_c, 'aran', cream_d, size=girth / 8.0)
    ribs = mat("aran_rib", cream_c, 'rib', cream_d, size=0.0105)
    tweed = mat("flat_cap", (0.150, 0.148, 0.160), relief='cloth')
    cord = mat("cords", (0.355, 0.255, 0.170), 'rib', (0.270, 0.190, 0.125), size=0.0085)
    snow = mat("white_hair", (0.780, 0.770, 0.745), relief='hair')
    twine = mat("twine", (0.225, 0.165, 0.115), relief='hair')
    rnd = random.Random(71)
    parts = trousers(P, cord, end=0.128, girth=1.0, low=1.06, seat=0.94, knee=0.98, seed=25, hem=True, piles=2, gap=0.034, pile_amp=0.0065, amp=0.9, hidden=lambda c: c.z > 0.985, tris=1500)
    parts += work_boots(P, mat("boots", (0.225, 0.150, 0.100), relief='leather'), mat("boots_dark", (0.165, 0.110, 0.078), relief='leather'), M["sole"], mat("lace", (0.185, 0.140, 0.105)), top=0.170, tris=330, fat=1.16, under=True)
    wt = w_torso(P)

    def body(c):
        if c.z >= P["hips"].z - 0.03:
            return wt(c)
        h = sstep(P["hip.L"].z - 0.06, P["hip.L"].z + 0.05, c.z)
        left = sstep(-0.05, 0.05, c.x)
        return {"hips": h, "thigh.L": (1.0 - h) * left, "thigh.R": (1.0 - h) * (1.0 - left)}
    folds = coat_folds(T, rnd, 1.03, 0.90, 0.80, chest=0.75)[:-11]
    parts.append(coat(T, P, aran, None, 0.947, 1.492, body, folds, tris=1800, inside=0.97, hem=0.0, seed=8, thick=0.006, sleeved=True, wrap=girth))
    w_ = T.grid(0.900, 0.962, None, n=150, step=0.004)
    k = np.linspace(1.0, 0.0, len(w_))[:, None, None]
    parts.append(piece(grid_object("welt", (w_ - grid_normals(w_, True) * (0.0050 - 0.0040 * (1.0 - k) ** 3))[:, ::-1], ribs, closed=True), "hem", w=body, tris=260, after=lambda o: solid(o, 0.005)))
    neck = Tube([St((0, 0.014, 1.464), 0.0800, 0.0800, 0.0810), St((0, 0.012, 1.486), 0.0725, 0.0740, 0.0750), St((0, 0.009, 1.508), 0.0680, 0.0705, 0.0710), St((0, 0.007, 1.522), 0.0650, 0.0680, 0.0685)], n=90, step=0.004, lip=(0.008, 0.016))
    parts.append(neckband(neck, "neckband", ribs, w=body, rows=(0.4, 0.75), every=5, folds=[Fold(neck.line((0.030, 40), (0.036, 90), (0.029, 150)), 0.010, 0.0030)], rough=0.0006))
    parts += sleeves(T, P, aran, girth=1.03, end=0.965, tris=760, seed=33, amp=0.95, wrist=0.96, m_roll=ribs)
    parts += hands(P, M["skin"], 1.05, tris=430)
    # The twine: a hank of three turns, drawn straight from his left shoulder to his right hip.
    a_, b_ = Vector((0.122, 0.010, 1.465)), Vector((-0.182, 0.006, 1.000))
    mid, along = (a_ + b_) / 2, (a_ - b_).normalized()

    def lay(q, across, up):
        # q is 0 over the shoulder, and goes round by the back.
        p, n, fold = T.through(mid, along * math.cos(q) + Y * math.sin(q), 0.42)
        g = n.cross(along.cross(Y)).normalized()
        return p + n * (max(0.0, fold) + up) + n.cross(g).normalized() * across, n
    N_ = 96
    for r, (across, up, ph, wob) in enumerate(((-0.0150, 0.0068, 0.4, 0.0030), (0.0010, 0.0100, 2.1, 0.0036), (0.0155, 0.0070, 4.4, 0.0030))):
        # Closer together where it is bound, looser at his hip and over the shoulder.
        path = []
        for i in range(N_):
            q = TAU * i / N_
            loose = 1.0 - 0.45 * math.exp(-((q - 4.71) / 0.75) ** 2)
            path.append(lay(q, across * loose + wob * math.sin(2 * q + ph) + 0.5 * wob * math.sin(5 * q + 2 * ph), up)[0])
        G = []
        for i in range(N_):
            t_ = (path[(i + 1) % N_] - path[i - 1]).normalized()
            n = lay(TAU * i / N_, 0.0, 0.0)[1]
            n = (n - t_ * n.dot(t_)).normalized()
            e = t_.cross(n)
            # Three strands, twisted together.
            G.append([list(path[i] + (n * math.cos(b) + e * math.sin(b)) * (0.0078 + 0.0011 * math.cos(3.0 * b + i * TAU / 6.0))) for b in np.linspace(0, TAU, 24, endpoint=False)])
        G = np.array(G + G[:1])
        ob = grid_object("twine", G, twine, closed=True, v=np.linspace(0, 1.25, N_ + 1))
        if ob.data.polygons[5].normal.dot(ob.data.polygons[5].center - path[0].lerp(path[1], 0.5)) < 0:
            ob.data.flip_normals()
        # One ring without an end.
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-5)
        bm.to_mesh(ob.data)
        bm.free()
        parts.append(piece(ob, "kit", w=wt, tris=250))
    for q in (-1.20, -1.95):
        # Bound in two places in front.
        t_ = [lay(q, 0.0265 * math.cos(b), 0.0025 + 0.0165 * max(0.0, math.sin(b)) ** 0.7)[0] for b in np.linspace(-0.15, math.pi + 0.15, 9)]
        c0 = lay(q, 0.0, -0.004)[0]
        parts.append(piece(band("binding", t_, [(p - c0).normalized() for p in t_], 0.017, 0.0030, mat("twine_dark", (0.150, 0.105, 0.075), relief='hair')), "kit", w=wt, tris=40))
    hd = Head("main", 1.0)
    parts += hd.parts(M, P, tris=1700, rosy=0.8)
    parts += hd.brows(M["brows"], thick=1.0, lift=0.0004, tilt=-0.0008, bushy=3)
    cap, edge = flat_cap(hd, tweed)
    parts += cap
    parts.append(groom(hd, "hair", snow, lambda Q: np.interp(Q[:, 2], [-0.06, 0.02], [0.0075, 0.0110]), under(hairline(0.060, -0.016, -0.070), edge), lambda p, t: (0.0, 0.5 if p[1] < 0.05 else 0.1, -0.9), 380, long_=0.045, seed=8))
    parts += whiskers(hd, snow, full=0.62, long_=0.30, tris=600, seed=14)
    finish(name, P, s, parts, size=SIZE, sharp=SHARE)


def build_wiseman():
    """Dod Wiseman, skipper of the Mary Ann, late fifties: a yellow oilskin jacket and
    sou'wester over a navy gansey, dark trousers, wellingtons, a grey beard."""
    begin(0.66, coarse=True)
    name, s = "folk_wiseman", 0.98
    P = joints(wide=1.08, hips=1.0)
    M = common_mats(skin=(0.735, 0.525, 0.425), brows=(0.42, 0.41, 0.395), iris=(0.25, 0.32, 0.33))
    oil = mat("oilskin", (0.660, 0.520, 0.215), relief='oil')
    oil_d = mat("oilskin_dark", (0.560, 0.435, 0.180), relief='oil')
    oil_in = mat("oilskin_in", (0.340, 0.285, 0.165))
    gansey = mat("gansey", (0.150, 0.165, 0.240), 'rib', (0.095, 0.105, 0.155), size=0.0100)
    grey = mat("beard", (0.500, 0.490, 0.475), relief='hair')
    rnd = random.Random(83)
    parts = trousers(P, mat("trousers", (0.165, 0.165, 0.185), relief='cloth'), end=0.415, girth=1.06, low=1.10, seed=35, hidden=tucked(0.745, 0.88), coat=0.745, tris=1350)
    parts += wellies(P, mat("wellies", (0.120, 0.125, 0.125), relief='leather'), M["sole"], mat("welly_rim", (0.300, 0.290, 0.270)), top=0.410, tris=330)
    # The gansey at his throat.
    V = coat_rows(P, [(1.22, 0.0, 0.16, 0.120, 0.10, 2.5), (1.29, 0.0, 0.165, 0.122, 0.10, 2.5)], neck=0.070, k=0.90, slim=0.88)
    parts += throat(V, P, gansey, 1.27, [St((0, 0.012, 1.458), 0.0920, 0.0735, 0.0780), St((0, 0.011, 1.470), 0.0685, 0.0705, 0.0715), St((0, 0.008, 1.500), 0.0655, 0.0680, 0.0685)], name="gansey", tris=130, n=80)
    # The jacket: stiff, straight, a storm flap down its front.
    hem = 0.745
    T = coat_rows(P, [(hem, 0.006, 0.228, 0.168, 0.172, 2.8), (0.87, 0.006, 0.214, 0.159, 0.161, 2.7), (0.99, 0.005, 0.201, 0.151, 0.145, 2.6), (1.10, 0.004, 0.193, 0.149, 0.131, 2.5), (1.20, 0.001, 0.194, 0.151, 0.130, 2.5), (1.29, 0.0, 0.196, 0.149, 0.131, 2.6)], neck=0.078, k=1.02)
    open_ = lambda z: float(np.interp(z, [0.74, 0.80, 1.285, 1.42, 1.50], [0.004, 0.0, 0.0, 0.046, 0.056]))
    wt = w_torso(P, tails=0.2, skirt=skirt_bones(T, P, hem))
    folds = coat_folds(T, rnd, 1.06, hem, 1.35, flutes=7)
    for f in folds:
        f.sharp = 1.7            # oilskin creases, it doesn't drape
    parts.append(coat(T, P, oil, oil_in, hem, 1.478, wt, folds, open_=open_, tris=1900, inside=0.90, edge=0.0, seed=14, rim=True, thick=0.008, sleeved=True))
    parts.append(placket(T, [(-0.030, 0.765), (0.034, 0.765), (0.034, 1.290), (-0.030, 1.290)], oil, wt, 0.0030, 0.0045, 18))
    for z in (0.815, 0.930, 1.045, 1.160, 1.265):
        parts.append(piece(button(T, 0.002, z, M["button"], r=0.0110, out=0.0080), "buttons", w=pinned(wt, T.front(0.002, z)[0])))
    parts += K.pocket(T, P, 0.068, 0.176, 0.800, 0.925, oil, oil_d, wt=wt, puff=0.007)
    parts.append(collar(oil, neckline(0.082, 0.080, 0.084, 1.462, 0.018), lambda c: 0.022 + 0.022 * c, lambda c: 0.040 + 0.004 * c, lambda c: 0.052 - 0.002 * c, 58, tris=330, lean=0.008, thick=0.0065, part="collar", lining=oil_d, over=T))
    parts += sleeves(T, P, oil, girth=1.12, end=0.965, tris=760, seed=39, amp=1.25, m_roll=oil_d)
    parts += hands(P, M["skin"], 1.12, tris=430)
    hd = Head("wiseman", 1.02)
    parts += hd.parts(M, P, tris=1650, rosy=1.2)
    parts += hd.brows(M["brows"], thick=1.2, bushy=5)
    hat, edge = souwester(hd, oil, oil_d)
    parts += hat
    parts.append(groom(hd, "hair", grey, lambda Q: np.interp(Q[:, 2], [-0.06, 0.02], [0.0070, 0.0100]), under(hairline(0.058, -0.014, -0.066), edge), lambda p, t: (0.0, 0.5 if p[1] < 0.05 else 0.1, -0.9), 330, long_=0.042, seed=6))
    parts += whiskers(hd, grey, full=1.05, long_=1.15, tris=640, seed=21, under_nose=0.0035)
    finish(name, P, s, parts, size=SIZE, sharp=SHARE)


BUILDERS = {
    "folk_baird": build_baird,
    "folk_rennie": build_rennie,
    "folk_coull": build_coull,
    "folk_duthie": build_duthie,
    "folk_buchan": build_buchan,
    "folk_geddes": build_geddes,
    "folk_main": build_main,
    "folk_wiseman": build_wiseman,
}

if __name__ == "__main__":
    # Normally run through build_characters.py; this builds the townsfolk alone.
    for n_, fn_ in BUILDERS.items():
        if K.ARGV[1:] and n_ not in K.ARGV[1:]:
            continue
        fn_()
