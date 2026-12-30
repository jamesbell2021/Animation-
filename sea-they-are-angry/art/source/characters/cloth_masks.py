"""Says which cloth is where on everybody: art/textures/cloth/<name>.png, one for each model.

    python3 art/source/characters/cloth_masks.py PARTS [out_dir] [names...]

PARTS is the folder cloth_parts.py wrote to (run that first; it says what every triangle was
painted as, and which way its cloth runs). The rest comes out of the .glb as the game has it.
Run both again whenever a model is built again: its texture is laid out afresh.

Each picture lies over the model's own texture, a quarter of its size or half:

    red     what it's made of (FABRICS below, times 16), and how far down a leg or a hem it is,
            where the wet gets at it (0 to 15)
    green   which way the cloth runs there: the way down the garment, as an angle in the picture
            (0 right, 64 down)
    blue    worn: over a half on the ridge of a fold, where cloth fades; under it in the
            bottom of one, where the dirt stays
    alpha   how near the edge of its piece of cloth: 255 at the hem, 1 at two centimetres and
            more (never 0: a picture's colours aren't kept where there's nothing)

and shaders/cloth.gdshaderinc reads them. wide.json, beside them, says how many metres each
model's texture is across. (A new one's import settings: tools/pack_textures.py.)

Needs numpy, Pillow and scipy.
"""
import json
import os
import struct
import sys

import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt, gaussian_filter
from scipy.spatial import cKDTree

HERE = os.path.dirname(os.path.abspath(__file__))
MODELS = os.path.join(HERE, "..", "..", "characters")
OUT = os.path.join(HERE, "..", "..", "textures", "cloth")
SIZE = 512
HEM = 0.020
# The shader's order (cloth.gdshaderinc).
FABRICS = ["skin", "hair", "wool", "twill", "canvas", "linen", "knit", "tweed", "oilskin", "leather", "rubber", "metal", "plain", "wax", "cord"]
# What each paint in build_keepers, build_townsfolk and build_creatures is.
MADE_OF = {
    "skin": "skin", "eye_white": "plain", "iris": "plain", "limbus": "plain", "pupil": "plain", "glint": "plain", "eye": "plain",
    "hair": "hair", "brows": "hair", "beard": "hair", "grey": "hair", "red_hair": "hair", "red_beard": "hair", "auburn": "hair",
    "dark_hair": "hair", "white_hair": "hair", "twine": "canvas", "twine_dark": "canvas",
    "navy": "wool", "navy_lining": "linen", "reefer": "wool", "reefer_in": "linen", "coat_wool": "wool", "coat_lining": "linen",
    "cape": "wool", "cape_lining": "linen", "cap_top": "linen", "cap_band": "wool", "cap_peak": "leather",
    "trousers": "twill", "boiler_suit": "twill", "boiler_suit_dark": "twill", "cords": "cord",
    "khaki": "canvas", "canvas": "canvas", "canvas_dark": "canvas", "smock": "canvas", "smock_dark": "canvas", "smock_lining": "linen",
    "webbing": "canvas", "orange": "canvas", "orange_dark": "canvas", "shop_coat": "canvas", "shop_coat_dark": "canvas", "shop_coat_in": "linen",
    "shirt": "linen", "linen": "linen", "apron": "linen", "apron_in": "linen", "uniform": "linen", "uniform_in": "linen", "liner": "wool",
    "tie": "linen", "ribbon": "linen", "rag": "linen", "loop": "linen", "bandage": "linen", "shroud": "linen", "mane": "hair",
    "cream": "knit", "cream_rib": "knit", "cream_knit": "knit", "cap": "knit", "gansey": "knit", "gansey_sleeve": "knit", "gansey_rib": "knit",
    "gansey_band": "knit", "jumper": "knit", "jumper_rib": "knit", "jumper_green": "knit", "scarf": "knit", "vest": "knit", "stockings": "knit",
    "aran": "knit", "aran_rib": "knit",
    "tartan": "tweed", "flat_cap": "tweed", "waistcoat": "tweed", "skirt": "tweed", "skirt_in": "linen",
    "oilskin": "oilskin", "oilskin_dark": "oilskin", "oilskin_in": "linen", "olive": "wax", "olive_dark": "wax",
    "leather": "leather", "boot_brown": "leather", "boot_cap": "leather", "boots": "leather", "boots_dark": "leather", "shoes": "leather",
    "belt": "leather", "bible": "leather", "lace": "canvas",
    "wellies": "rubber", "welly_rim": "rubber", "white_boots": "rubber", "white_rim": "rubber", "pale_sole": "rubber", "sole": "rubber", "boot": "rubber",
    "brass": "metal", "steel": "metal", "silver": "metal", "gold": "metal", "buckle_brown": "metal", "rust": "metal",
}
# What one of them has on that's of another cloth than the rest have by that name.
BUT = {
    "folk_baird": {"trousers": "wool"}, "folk_geddes": {"trousers": "wool"}, "folk_wiseman": {"trousers": "wool"},
    "drowned": {"trousers": "canvas"}, "drowned_b": {"trousers": "canvas"}, "drowned_c": {"trousers": "canvas"},
    "bloated": {"trousers": "canvas"}, "smotherer": {"trousers": "canvas"},
}
CREATURES = ("drowned", "drowned_b", "drowned_c", "bloated", "smotherer")


def read_glb(path):
    """Corners, texture corners and bones of every triangle, and where each bone starts."""
    with open(path, "rb") as f:
        f.read(12)
        n, _ = struct.unpack("<II", f.read(8))
        doc = json.loads(f.read(n))
        n, _ = struct.unpack("<II", f.read(8))
        blob = f.read(n)

    def get(i):
        a = doc["accessors"][i]
        v = doc["bufferViews"][a["bufferView"]]
        kind = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}[a["componentType"]]
        wide = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[a["type"]]
        at = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        step = v.get("byteStride", 0)
        one = np.dtype(kind).itemsize * wide
        if step and step != one:
            raw = np.frombuffer(blob, np.uint8, step * a["count"], at).reshape(a["count"], step)[:, :one]
            q = np.frombuffer(raw.tobytes(), kind).reshape(-1, wide)
        else:
            q = np.frombuffer(blob, kind, a["count"] * wide, at).reshape(-1, wide)
        if a.get("normalized"):
            q = q / float(np.iinfo(kind).max)
        return q
    p = doc["meshes"][0]["primitives"][0]
    at = p["attributes"]
    idx = get(p["indices"]).reshape(-1).astype(int).reshape(-1, 3)
    skin = doc["skins"][0]
    bones = [doc["nodes"][k]["name"] for k in skin["joints"]]
    inv = get(skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
    heads = np.array([np.linalg.inv(m)[:3, 3] for m in inv])
    return {"pos": get(at["POSITION"]).astype(float), "nor": get(at["NORMAL"]).astype(float), "uv": get(at["TEXCOORD_0"]).astype(float), "tri": idx,
            "joints": get(at["JOINTS_0"]).astype(int), "weights": get(at["WEIGHTS_0"]).astype(float), "bones": bones, "heads": heads}


def joined(keys_a, keys_b, n):
    """Which of n things hang together, given pairs of them."""
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    m = coo_matrix((np.ones(len(keys_a)), (keys_a, keys_b)), shape=(n, n))
    return connected_components(m, directed=False)[1]


def groups(tri, *keys):
    """The pieces the triangles fall into, taking corners with the same keys for one point."""
    k = np.concatenate([np.round(q).astype(np.int64) for q in keys], 1)
    _, one = np.unique(k, axis=0, return_inverse=True)
    one = one.reshape(-1)
    t = one[tri]
    n = one.max() + 1
    lab = joined(np.concatenate([t[:, 0], t[:, 1]]), np.concatenate([t[:, 1], t[:, 2]]), n)
    return lab[t[:, 0]], t


def down_the_limb(g):
    """For every corner, the way down the garment there: along the limb it's on, or straight
    down."""
    kids = {"upper_arm": "forearm", "forearm": "hand", "thigh": "shin", "shin": "foot"}
    way = np.tile(np.array([0.0, -1.0, 0.0]), (len(g["bones"]), 1))
    for i, b in enumerate(g["bones"]):
        stem, _, side = b.partition(".")
        if stem in kids and kids[stem] + "." + side in g["bones"]:
            d = g["heads"][g["bones"].index(kids[stem] + "." + side)] - g["heads"][i]
            way[i] = d / np.linalg.norm(d)
        elif stem in ("hand", "fingers", "thumb"):
            d = g["heads"][g["bones"].index("hand." + side)] - g["heads"][g["bones"].index("forearm." + side)]
            way[i] = d / np.linalg.norm(d)
        elif stem == "foot":
            way[i] = [0.0, -0.3, 1.0]
    return np.einsum("ij,ijk->ik", g["weights"], way[g["joints"]])


def paint(uv, size, grow=1.5):
    """Lay the triangles out on the texture: which one each texel is of (-1: none), and where
    in it (its corners' shares)."""
    who = np.full((size, size), -1, int)
    share = np.zeros((size, size, 3))
    best = np.full((size, size), -1e9)
    P = uv * size
    for i, (a, b, c) in enumerate(P):
        lo = np.maximum(np.floor(np.min((a, b, c), 0) - grow).astype(int), 0)
        hi = np.minimum(np.ceil(np.max((a, b, c), 0) + grow).astype(int), size - 1)
        det = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
        if abs(det) < 1e-9 or (hi < lo).any():
            continue
        x, y = np.meshgrid(np.arange(lo[0], hi[0] + 1) + 0.5, np.arange(lo[1], hi[1] + 1) + 0.5)
        w1 = ((x - a[0]) * (c[1] - a[1]) - (y - a[1]) * (c[0] - a[0])) / det
        w2 = ((b[0] - a[0]) * (y - a[1]) - (b[1] - a[1]) * (x - a[0])) / det
        w = np.stack([1.0 - w1 - w2, w1, w2], -1)
        # How far inside each side it is, in texels: a little outside will do, if no other has it.
        tall = np.array([abs(det) / max(np.hypot(*(q - p)), 1e-9) for p, q in ((b, c), (c, a), (a, b))])
        inside = (w * tall).min(-1)
        box = (slice(lo[1], hi[1] + 1), slice(lo[0], hi[0] + 1))
        better = (inside > -grow) & (np.minimum(inside, 0.0) > best[box])
        best[box] = np.where(better, np.minimum(inside, 0.0), best[box])
        who[box] = np.where(better, i, who[box])
        share[box] = np.where(better[..., None], np.clip(w, 0.0, 1.0), share[box])
    return who, share / np.maximum(share.sum(-1, keepdims=True), 1e-9)


def made_of(name, paints):
    own = BUT.get(name, {})
    out = []
    for p in paints:
        q = p[:-7] if p.endswith("_combed") else p
        f = own.get(q, MADE_OF.get(q, "plain"))
        out.append(FABRICS.index(f))
    return np.array(out)


def mask(name, parts, out):
    g = read_glb(os.path.join(MODELS, name + ".glb"))
    z = np.load(os.path.join(parts, name + ".npz"))
    # ("skin.001" is Blender's second paint called skin.)
    paints = [str(q).split(".")[0] for q in z["names"]]
    kind = made_of(name, paints)
    T, pos, uv = g["tri"], g["pos"], g["uv"]
    P, U = pos[T], uv[T]
    mid = P.mean(1)
    nor = np.cross(P[:, 1] - P[:, 0], P[:, 2] - P[:, 0])
    area = 0.5 * np.linalg.norm(nor, axis=1)
    nor = nor / np.maximum(2.0 * area[:, None], 1e-12)
    # The same triangle as it was before the bake. They come out in the same order (a four-sided
    # face may be cut across the other way); if not, by its middle and the way it faces.
    same = np.arange(len(T))
    if len(z["low_mid"]) != len(T) or np.median(np.linalg.norm(z["low_mid"] - mid, axis=1)) > 0.0005:
        print("   not the model that was built: taking each triangle's nearest")
        same = cKDTree(np.concatenate([z["low_mid"], z["low_nor"] * 0.02], 1)).query(np.concatenate([mid, nor * 0.02], 1))[1]
    far = np.linalg.norm(z["low_mid"][same] - mid, axis=1)
    print("%-22s %5d triangles, one in a hundred over %.1f mm from where it was" % (name, len(T), np.percentile(far, 99) * 1000))
    fab = kind[z["low_mat"][same]]

    # ---- which way the cloth runs, one way for each island of the texture
    isle, _ = groups(T, pos * 1e5, uv * 1e5)
    e1, e2 = P[:, 1] - P[:, 0], P[:, 2] - P[:, 0]
    d1, d2 = U[:, 1] - U[:, 0], U[:, 2] - U[:, 0]
    det = d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0]
    flat = 0.5 * np.abs(det)
    ok = flat > 1e-12
    inv = np.where(ok, 1.0 / np.where(ok, det, 1.0), 0.0)
    pu = (e1 * d2[:, 1:2] - e2 * d1[:, 1:2]) * inv[:, None]     # a step along u, in metres
    pv = (e2 * d1[:, 0:1] - e1 * d2[:, 0:1]) * inv[:, None]

    def in_picture(way):
        """A way in the world as a way in the picture, for each triangle."""
        a, b, c = (pu * pu).sum(1), (pu * pv).sum(1), (pv * pv).sum(1)
        x, y = (way * pu).sum(1), (way * pv).sum(1)
        q = np.maximum(a * c - b * b, 1e-12)
        d = np.stack([(c * x - b * y) / q, (a * y - b * x) / q], 1)
        return d / np.maximum(np.linalg.norm(d, axis=1, keepdims=True), 1e-9)
    down = down_the_limb(g)[T].mean(1)
    limb = in_picture(down)
    # How it was cut, where the maker says: its own cloth's up and down, turned to point down.
    C, Q = z["low_cloth"][same].astype(float), z["low_tri"][same].astype(float)
    corner = np.argmin(np.linalg.norm(P[:, :, None] - Q[:, None], axis=-1), 2)
    C = np.take_along_axis(C, corner[..., None], 1)
    c1, c2 = C[:, 1] - C[:, 0], C[:, 2] - C[:, 0]
    cd = c1[:, 0] * c2[:, 1] - c1[:, 1] * c2[:, 0]
    good = np.abs(cd) > 1e-10
    ci = np.where(good, 1.0 / np.where(good, cd, 1.0), 0.0)
    cut = (d2 * c1[:, 0:1] - d1 * c2[:, 0:1]) * ci[:, None]
    L = np.linalg.norm(cut, axis=1)
    good &= L > 1e-9
    cut = cut / np.maximum(L, 1e-9)[:, None]
    cut = cut * np.where((cut * limb).sum(1) < 0.0, -1.0, 1.0)[:, None]
    good &= (cut * limb).sum(1) > 0.55
    way = np.where(good[:, None], cut, limb) * area[:, None]
    n = isle.max() + 1
    tot = np.stack([np.bincount(isle, way[:, k], n) for k in (0, 1)], 1)
    ang = np.arctan2(tot[:, 1], tot[:, 0])[isle]

    # ---- how big it's drawn: metres across the whole texture, by the cloth there is most of
    cloth = (fab >= 2) & (fab <= 8) | (fab >= 13)
    size_of = np.sqrt(area / np.maximum(flat, 1e-12))
    order = np.argsort(size_of[cloth])
    wide = size_of[cloth][order][np.searchsorted(np.cumsum(area[cloth][order]), 0.5 * area[cloth].sum())]

    # ---- the edges of the pieces: where the cloth stops, or turns back on itself
    piece, t = groups(T, pos * 2e4)
    e = np.concatenate([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]])
    of = np.tile(np.arange(len(T)), 3)
    key = np.sort(e, 1) @ np.array([t.max() + 1, 1])
    order = np.argsort(key, kind="stable")
    key, of_, e_ = key[order], of[order], e[order]
    first = np.r_[True, key[1:] != key[:-1]]
    count = np.diff(np.r_[np.nonzero(first)[0], len(key)])
    at = np.nonzero(first)[0]
    where = np.zeros((t.max() + 1, 3))
    where[t.ravel()] = P.reshape(-1, 3)
    pts, own = [], []
    for s, c in zip(at, count):
        f = of_[s:s + c]
        if c == 2 and (nor[f[0]] @ nor[f[1]] > 0.5) and fab[f[0]] == fab[f[1]]:
            continue
        a, b = where[e_[s, 0]], where[e_[s, 1]]
        k = max(2, int(np.linalg.norm(b - a) / 0.002))
        pts.append(a + (b - a) * np.linspace(0, 1, k)[:, None])
        own.append(np.full(k, piece[f[0]]))
    pts, own = np.concatenate(pts), np.concatenate(own)

    # ---- laid out
    who, share = paint(U, SIZE)
    on = who >= 0
    w = who[on]
    here = np.einsum("ij,ijk->ik", share[on], P[w])
    f = fab[w]
    if name in CREATURES:
        # One skin of several stuffs, torn into each other: from the fine model it was baked of.
        near = cKDTree(np.concatenate([z["fine_mid"], z["fine_nor"] * 0.01], 1)).query(np.concatenate([here, nor[w] * 0.01], 1))[1]
        f = kind[z["fine_mat"][near]]
    # (Pieces are kept apart by standing them in different places.)
    apart = 10.0
    d = cKDTree(np.concatenate([pts, own[:, None] * apart], 1)).query(np.concatenate([here, piece[w][:, None] * apart], 1), distance_upper_bound=HEM)[0]
    hem = 1.0 - np.minimum(d, HEM) / HEM
    if name in CREATURES:
        hem = hem * 0.0
    low = np.clip((0.34 - here[:, 1]) / 0.34, 0.0, 1.0) ** 0.8
    A = np.zeros((SIZE, SIZE, 4))
    A[on, 0] = f * 16 + np.round(low * 15.0)
    A[on, 1] = np.round((ang[w] / (2.0 * np.pi)) % 1.0 * 256.0) % 256
    A[on, 3] = 1.0 + np.round(hem * 254.0)

    # ---- worn along the ridges of its folds
    p = os.path.join(MODELS, "%s_%s%s.jpg" % (name, name, "" if name in CREATURES else "_normal"))
    nm = np.asarray(Image.open(p).convert("RGB"), np.float32) / 127.5 - 1.0
    k = nm.shape[0] // SIZE
    nm = nm.reshape(SIZE, k, SIZE, k, 3).mean((1, 3))
    has = on.astype(np.float32)
    mm = wide / SIZE * 1000.0

    def within(a, by):
        return gaussian_filter(a * has, by) / np.maximum(gaussian_filter(has, by), 1e-3)
    nx, ny = within(nm[..., 0], 3.0 / mm), within(-nm[..., 1], 3.0 / mm)
    turn = (np.roll(nx, -1, 1) - np.roll(nx, 1, 1) + np.roll(ny, -1, 0) - np.roll(ny, 1, 0)) * 0.5
    turn = turn - within(turn, 40.0 / mm)
    turn = np.where(on & (distance_transform_edt(on) > 1.5), turn, 0.0)
    turn = within(turn, 1.2)
    A[..., 2] = np.where(on, 127.5 + 127.0 * np.tanh(turn / max(np.percentile(np.abs(turn[on]), 90), 1e-6)), 127.5)
    # The empty places between the islands take after whatever is nearest.
    _, (iy, ix) = distance_transform_edt(~on, return_indices=True)
    A = A[iy, ix]
    Image.fromarray(np.clip(np.round(A), 0, 255).astype(np.uint8), "RGBA").save(os.path.join(out, name + ".png"), optimize=True)
    share_ = {FABRICS[i]: round(float(area[fab == i].sum()), 3) for i in range(len(FABRICS)) if (fab == i).any()}
    print("   %.3f m across, %s" % (wide, share_))
    odd = sorted({p for p in paints if (p[:-7] if p.endswith("_combed") else p) not in MADE_OF})
    if odd:
        print("   taken as they are:", ", ".join(odd))
    return round(float(wide), 4)


def main():
    parts = sys.argv[1]
    out = sys.argv[2] if len(sys.argv) > 2 else OUT
    names = sys.argv[3:] or sorted(f[:-4] for f in os.listdir(parts) if f.endswith(".npz"))
    os.makedirs(out, exist_ok=True)
    p = os.path.join(out, "wide.json")
    wide = json.load(open(p)) if os.path.exists(p) else {}
    for n in names:
        wide[n] = mask(n, parts, out)
    with open(p, "w") as f:
        json.dump(dict(sorted(wide.items())), f, indent=1)
        f.write("\n")


if __name__ == "__main__":
    main()
