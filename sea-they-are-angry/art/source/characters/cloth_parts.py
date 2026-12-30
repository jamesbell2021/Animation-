"""What everybody's clothes are made of, and which way they are cut.

    blender -b -P art/source/characters/cloth_parts.py -- <folder> callum_keeper drowned ...

Models each of them as build_characters.py does, but stops before any baking and writes what
the finished .glb no longer knows (one texture, one material): of every triangle, the name of
the material it was painted with and where it lies on its own piece of cloth. The next step,
cloth_masks.py, makes the pictures the game reads out of that. (A name with no model of its
own is left alone.)

<folder>/<name>.npz: `names` (the materials), and for the mesh the game has (low_) and the
fine one it was baked from (fine_): `mid`, `nor`, `mat`; the low one's `tri` (corners, metres)
and `cloth` (the same corners on the cloth, metres) besides. All as the .glb has them: Y up,
facing +Z.
"""

import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_characters as B  # noqa: E402
import build_creatures as C  # noqa: E402
import build_keepers as K  # noqa: E402

ARGV = sys.argv[sys.argv.index("--") + 1:]
OUT, NAMES = ARGV[0], ARGV[1:]


class Done(Exception):
    pass


def as_glb(p):
    return np.stack([p[..., 0], p[..., 2], -p[..., 1]], -1).astype(np.float32)


def faces_of(ob, names):
    """The middle, the way it faces, and the material of each face."""
    me = ob.data
    n = len(me.polygons)
    mid, nor, mat = np.empty(n * 3), np.empty(n * 3), np.empty(n, int)
    me.polygons.foreach_get("center", mid)
    me.polygons.foreach_get("normal", nor)
    me.polygons.foreach_get("material_index", mat)
    own = [m.name for m in me.materials]
    for q in own:
        if q not in names:
            names.append(q)
    to = np.array([names.index(q) for q in own] or [0])
    return as_glb(mid.reshape(-1, 3)), as_glb(nor.reshape(-1, 3)), to[np.clip(mat, 0, len(to) - 1)]


def grab(ob, fine, size=0, sharp=None, gloss=False):
    """In place of the bake: write down what it would have thrown away."""
    names = []
    keep = {}
    for tag, o in (("low", ob), ("fine", fine)):
        keep[tag + "_mid"], keep[tag + "_nor"], keep[tag + "_mat"] = faces_of(o, names)
    me = ob.data
    me.calc_loop_triangles()
    n = len(me.loop_triangles)
    loops, vs, of = np.empty(n * 3, int), np.empty(n * 3, int), np.empty(n, int)
    me.loop_triangles.foreach_get("loops", loops)
    me.loop_triangles.foreach_get("vertices", vs)
    me.loop_triangles.foreach_get("polygon_index", of)
    co, uv = np.empty(len(me.vertices) * 3), np.zeros(len(me.loops) * 2)
    me.vertices.foreach_get("co", co)
    if "cloth" in me.uv_layers:
        me.uv_layers["cloth"].data.foreach_get("uv", uv)
    keep["low_tri"] = as_glb(co.reshape(-1, 3)[vs].reshape(-1, 3, 3))
    keep["low_cloth"] = uv.reshape(-1, 2)[loops].reshape(-1, 3, 2).astype(np.float32)
    for q in ("low_mid", "low_nor", "low_mat"):
        keep[q] = keep[q][of]
    os.makedirs(OUT, exist_ok=True)
    np.savez_compressed(os.path.join(OUT, ob.name.split(".")[0] + ".npz"), names=np.array(names), **keep)
    print("CLOTH", ob.name, n, "triangles", len(names), "materials:", ", ".join(names))
    raise Done()


K.bake_textures = grab
MAKERS = dict(B.BUILDERS)
MAKERS.update(C.BUILDERS)
for name in NAMES:
    if name not in MAKERS:
        print("CLOTH no such model:", name)
        continue
    B.reset()
    try:
        MAKERS[name]()
    except Done:
        pass
