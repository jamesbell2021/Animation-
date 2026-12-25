#!/usr/bin/env python3
"""Sculpts the loose scenery: trees, bushes, tufts of grass and lumps of stone.

    pip install numpy numba scipy scikit-image meshoptimizer
    python3 tools/make_pieces.py

Writes scenery/pieces.glb. Each piece is a mesh of its own, and MeshKit.stamp copies it into the board wherever one is
wanted. They have no paint of their own but borrow the surfaces of tools/make_scenery.py: the corner's red, green and
blue say how dark or bright the brush was there (128 leaves the colour alone), and alpha says which surface.
"""
import json
import math
import os
import struct
import sys
import numpy as np
import meshoptimizer
from numba import njit, prange
from skimage.measure import marching_cubes

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "miniatures"))
from solid import noise  # noqa: E402

OUT = os.path.join(HERE, "..", "scenery")
STONE, GRASS, ROCK, OAK, LEAVES, NEEDLES, BARK = 5, 0, 16, 17, 18, 19, 20


@njit(cache=True, parallel=True, fastmath=True)
def wobble(p, size, seed):
    out = np.empty(len(p))
    for i in prange(len(p)):
        x, y, z = p[i] / size
        out[i] = noise(x + seed, y, z) * 0.65 + noise(x * 2.3, y * 2.3 + seed, z * 2.3) * 0.35
    return out


def merge(a, b, k):
    """The nearer of two shapes, flowing into each other over k."""
    h = np.maximum(k - np.abs(a - b), 0) / k if k > 0 else 0
    return np.minimum(a, b) - h * h * k * 0.25


def limb(p, a, b, ra, rb):
    a, b = np.asarray(a, float), np.asarray(b, float)
    e = b - a
    t = np.clip((p - a) @ e / (e @ e), 0, 1)
    return np.linalg.norm(p - a - t[:, None] * e, axis=1) - (ra + (rb - ra) * t)


def way(field, p, e=0.004):
    g = np.stack([field(p + d) - field(p - d) for d in np.eye(3) * e], 1)
    return g / (np.linalg.norm(g, axis=1, keepdims=True) + 1e-9)


def sculpt(field, lo, hi, step, triangles, surface, scale, others=(), up=0.32, dark=0.75, sharp=0.012):
    """Meshes one shape. scale: how much of the world one square of its surface covers."""
    lo, hi = np.array(lo, float), np.array(hi, float)
    n = np.ceil((hi - lo) / step).astype(int) + 1
    grid = np.stack(np.meshgrid(*[np.arange(m) * step for m in n], indexing="ij"), 3).reshape(-1, 3) + lo
    v, t, _, _ = marching_cubes(field(grid).reshape(n), 0.0)
    v = np.ascontiguousarray(v * step + lo, np.float32)
    idx = t.astype(np.uint32).reshape(-1)
    out = np.zeros_like(idx)
    k = meshoptimizer.simplify(out, idx, v, target_index_count=triangles * 3, target_error=1.0)
    used, t = np.unique(out[:k], return_inverse=True)
    v, t = v[used].astype(float), t.reshape(-1, 3)
    # Wound the way round that glTF expects.
    c = v[t]
    flat = np.cross(c[:, 1] - c[:, 0], c[:, 2] - c[:, 0])
    wrong = (flat * way(field, c.mean(1))).sum(1) < 0
    t[wrong] = t[wrong][:, ::-1]
    nrm = way(field, v, sharp)
    whole = lambda p: np.min([field(p)] + [o(p) for o in others], 0)
    # Shade under and between the lumps, brightness on top of them.
    sky = np.mean([np.clip(whole(v + nrm * h * 0.6 + np.array([0, h * 0.6, 0])) / h, 0, 1) for h in (0.05, 0.12, 0.24)], 0)
    tone = 1.0 + up * nrm[:, 1] - dark * (0.8 - np.minimum(sky, 0.8))
    # The surface is wrapped on from whichever side each triangle faces most.
    flat = np.cross(v[t][:, 1] - v[t][:, 0], v[t][:, 2] - v[t][:, 0])
    side = np.abs(flat).argmax(1)
    corner = t.reshape(-1)
    face = np.repeat(side, 3)
    p = v[corner]
    uv = np.where(face[:, None] == 0, p[:, [2, 1]], np.where(face[:, None] == 1, p[:, [0, 2]], p[:, [0, 1]])) * [1, -1] / scale
    return p, nrm[corner], tone[corner], uv, np.full(len(p), surface)


def join(*parts):
    return [np.concatenate(x) for x in zip(*parts)]


# ---------------------------------------------------------------- the pieces

def oak(seed, spread, tall):
    r = np.random.default_rng(seed)
    base = 0.5 * tall
    knee = np.array([r.normal(0, 0.03), base * 0.55, r.normal(0, 0.03)])
    top = np.array([r.normal(0, 0.05), base + 0.25, r.normal(0, 0.05)])
    forks = [top + [math.cos(a) * 0.16, 0.16, math.sin(a) * 0.16] for a in r.uniform(0, 1) + np.arange(3) * 2.09]

    def trunk(p):
        d = merge(limb(p, (0, -0.05, 0), knee, 0.085, 0.055), limb(p, knee, top, 0.055, 0.045), 0.04)
        for f in forks:
            d = merge(d, limb(p, top - [0, 0.1, 0], f, 0.035, 0.022), 0.03)
        for a in np.arange(4) * 1.57 + r.random():
            pass
        flare = np.hypot(p[:, 0], p[:, 2]) - (0.05 + 0.05 * np.exp(-np.maximum(p[:, 1], 0) * 14)) * (1 + 0.25 * np.cos(np.arctan2(p[:, 2], p[:, 0]) * 4))
        return np.maximum(merge(d, np.maximum(flare, p[:, 1] - 0.2), 0.03), -p[:, 1] - 0.03)

    balls = [(np.array([0, base + 0.42 * tall, 0]), 0.3 * spread)]
    for i in range(13):
        a, h = i * 2.4 + r.uniform(-0.4, 0.4), r.uniform(0, 1)
        out = spread * (0.36 - 0.22 * h ** 1.5) * r.uniform(0.85, 1.12)
        balls.append((np.array([math.cos(a) * out, base + (0.12 + 0.72 * h) * tall, math.sin(a) * out]), r.uniform(0.15, 0.225) * spread))

    def crown(p):
        d = np.full(len(p), 9.0)
        for c, s in balls:
            d = merge(d, np.linalg.norm((p - c) * [1, 1.15, 1], axis=1) - s, 0.035)
        return d + wobble(p, 0.085, seed) * 0.034

    m = 0.72 * spread
    return join(sculpt(crown, (-m, base - 0.2, -m), (m, base + 1.3 * tall, m), 0.026, 620, LEAVES, 0.85, up=0.36, dark=1.0, sharp=0.03),
                sculpt(trunk, (-0.3, -0.04, -0.3), (0.3, base + 0.5, 0.3), 0.017, 90, BARK, 0.6, [crown], up=0.1, dark=0.6))


def pine(seed, tall, wide):
    r = np.random.default_rng(seed)
    tiers = 6
    low = 0.24 * tall
    spin, limbs = r.uniform(0, 6.3, tiers), r.integers(6, 9, tiers)

    def crown(p):
        a, q = np.arctan2(p[:, 2], p[:, 0]), np.hypot(p[:, 0], p[:, 2])
        d = np.full(len(p), 9.0)
        for i in range(tiers):
            f = i / (tiers - 1)
            y = low + (tall - low) * (f ** 0.92) * 0.86
            rad, h = wide * (1 - 0.8 * f), (tall - low) * 0.34 * (1 - 0.25 * f)
            lobes = 0.8 + 0.2 * np.cos(a * limbs[i] + spin[i]) + 0.05 * np.cos(a * 3 + spin[i] * 2)
            # A skirt of branches: a cone, hollow underneath, drooping at the tips.
            up = p[:, 1] - y + 0.1 * (q / wide) ** 2 * 0.5
            cone = (q - rad * lobes * np.clip(1 - up / h, 0, 1) ** 0.85) * 0.72
            d = merge(d, np.maximum(cone, -up - 0.02 + 0.3 * (rad * 0.7 - q).clip(0) * -1), 0.015)
        return d + wobble(p, 0.06, seed) * 0.022

    def trunk(p):
        return np.maximum(limb(p, (0, -0.05, 0), (0, tall * 0.7, 0), 0.06, 0.02), -p[:, 1] - 0.03)

    m = wide * 1.15
    return join(sculpt(crown, (-m, low - 0.15, -m), (m, tall * 1.06, m), 0.022, 700, NEEDLES, 0.7, up=0.4, dark=0.95, sharp=0.02),
                sculpt(trunk, (-0.1, -0.04, -0.1), (0.1, tall * 0.5, 0.1), 0.017, 26, BARK, 0.6, [crown], up=0.1, dark=0.6))


def bush(seed, count, size):
    r = np.random.default_rng(seed)
    balls = [(np.array([math.cos(a) * o, h, math.sin(a) * o]), s) for a, o, h, s in
             zip(np.arange(count) * 2.4 + r.random(count), r.uniform(0.15, 0.55, count) * size, r.uniform(0.3, 0.75, count) * size, r.uniform(0.35, 0.55, count) * size)]

    def f(p):
        d = np.full(len(p), 9.0)
        for c, s in balls:
            d = merge(d, np.linalg.norm(p - c, axis=1) - s, 0.02)
        return np.maximum(d + wobble(p, 0.05, seed) * 0.02, -p[:, 1] - 0.03)
    m = size * 1.25
    return sculpt(f, (-m, -0.045, -m), (m, size * 1.5, m), 0.018, 150, LEAVES, 0.6, up=0.4, dark=0.9, sharp=0.02)


def tuft(seed):
    """Long grass: a dozen thick blades. They have to be thick, or they would twinkle."""
    r = np.random.default_rng(seed)
    blades = [(np.array([math.cos(a) * 0.03, -0.03, math.sin(a) * 0.03]), np.array([math.cos(a) * o, h, math.sin(a) * o])) for a, o, h in
              zip(np.arange(9) * 2.4, r.uniform(0.04, 0.17, 9), r.uniform(0.13, 0.27, 9))]

    def f(p):
        d = np.full(len(p), 9.0)
        for a, b in blades:
            d = merge(d, limb(p, a, b, 0.036, 0.007), 0.012)
        return np.maximum(d, -p[:, 1] - 0.03)
    return sculpt(f, (-0.22, -0.045, -0.22), (0.22, 0.3, 0.22), 0.0085, 110, GRASS, 0.45, up=0.35, dark=0.45)


def lump(seed, size, facets, triangles, rounding=0.012, surface=ROCK):
    """A stone with its corners knocked off."""
    r = np.random.default_rng(seed)
    ways = r.normal(0, 1, (facets, 3))
    ways /= np.linalg.norm(ways, axis=1, keepdims=True)
    half = np.array(size) / 2
    far = np.abs(ways) @ half * r.uniform(0.74, 0.9, facets)

    def f(p):
        q = np.abs(p) - half + rounding
        d = np.linalg.norm(np.maximum(q, 0), axis=1) + np.minimum(q.max(1), 0) - rounding
        for w, o in zip(ways, far):
            d = np.maximum(d, p @ w - o)
        return d
    m = half + 0.03
    return sculpt(f, -m, m, min(size) / 22, triangles, surface, 0.9, up=0.3, dark=0.0, sharp=0.02)


PIECES = {
    "oak_1": lambda: oak(1, 1.0, 1.0), "oak_2": lambda: oak(2, 0.92, 1.12), "oak_3": lambda: oak(5, 1.08, 0.92),
    "pine_1": lambda: pine(3, 1.75, 0.42), "pine_2": lambda: pine(4, 1.45, 0.38),
    "bush_1": lambda: bush(6, 6, 0.2), "bush_2": lambda: bush(7, 5, 0.17), "tuft_1": lambda: tuft(8), "tuft_2": lambda: tuft(9),
    "rock_1": lambda: lump(11, (1.3, 0.9, 1.0), 9, 70), "rock_2": lambda: lump(12, (1.0, 0.8, 1.1), 11, 70), "rock_3": lambda: lump(13, (1.5, 0.7, 0.9), 8, 60),
}


def glb(path, meshes):
    blob, views, access, out = b"", [], [], []
    for name, (p, n, tone, uv, surface) in meshes.items():
        shade = np.clip(np.round(tone * 128), 0, 255).astype(np.uint8)
        streams = [("POSITION", p.astype(np.float32), "VEC3"), ("NORMAL", n.astype(np.float32), "VEC3"), ("TEXCOORD_0", uv.astype(np.float32), "VEC2"),
                   ("COLOR_0", np.stack([shade, shade, shade, surface.astype(np.uint8)], 1), "VEC4")]
        attr = {}
        for key, a, kind in streams:
            a = np.ascontiguousarray(a)
            views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": a.nbytes, "target": 34962})
            one = {"bufferView": len(views) - 1, "componentType": 5126 if a.dtype == np.float32 else 5121, "count": len(a), "type": kind}
            if key == "POSITION":
                one.update(min=a.min(0).tolist(), max=a.max(0).tolist())
            if a.dtype == np.uint8:
                one["normalized"] = True
            access.append(one)
            attr[key] = len(access) - 1
            blob += a.tobytes()
        out.append({"name": name, "primitives": [{"attributes": attr}]})
    head = json.dumps({"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": list(range(len(out)))}], "nodes": [{"mesh": i, "name": m["name"]} for i, m in enumerate(out)],
                       "meshes": out, "buffers": [{"byteLength": len(blob)}], "bufferViews": views, "accessors": access}, separators=(",", ":")).encode()
    head += b" " * (-len(head) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(head) + len(blob)) + struct.pack("<II", len(head), 0x4E4F534A) + head + struct.pack("<II", len(blob), 0x004E4942) + blob)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    made = {n: f() for n, f in PIECES.items()}
    for n, m in made.items():
        print("%-8s %4d triangles, tone %.2f to %.2f" % (n, len(m[0]) // 3, m[2].min(), m[2].max()))
    glb(os.path.join(OUT, "pieces.glb"), made)
