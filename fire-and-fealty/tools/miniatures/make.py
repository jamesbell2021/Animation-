"""Casts and paints the figures.

    pip install numpy numba scipy scikit-image pillow xatlas meshoptimizer
    python tools/miniatures/make.py [name ...]        every figure whose name begins so, or all of them
    python tools/miniatures/make.py --size=256 name   a quick look

A few seconds each, one to a processor core.
"""
import os
import sys
import time
from concurrent.futures import ProcessPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
HOME = os.path.join(HERE, "..", "..", "figures")
sys.path.insert(0, HERE)


# How Godot is to import each file. Written once: after that Godot looks after them.
IMPORT = {
    ".glb": ("scene", "PackedScene", ["meshes/ensure_tangents=false", "meshes/generate_lods=false", "meshes/create_shadow_meshes=false", "meshes/light_baking=0", "animation/import=false", 'import_script/path="res://figures/thin_out.gd"']),
    "_tone.webp": ("texture", "CompressedTexture2D", ["compress/mode=1", "compress/lossy_quality=0.7", "mipmaps/generate=true", "process/fix_alpha_border=false", "detect_3d/compress_to=0"]),
    "_mask.png": ("texture", "CompressedTexture2D", ["compress/mode=0", "mipmaps/generate=true", "process/fix_alpha_border=false", "detect_3d/compress_to=0"]),
    "_form.webp": ("texture", "CompressedTexture2D", ["compress/mode=1", "compress/lossy_quality=0.6", "mipmaps/generate=true", "process/fix_alpha_border=false", "detect_3d/compress_to=0"]),
}


def settings(name):
    for end, (importer, kind, params) in IMPORT.items():
        path = os.path.join(HOME, name + end + ".import")
        if not os.path.exists(path):
            with open(path, "w") as f:
                f.write('[remap]\n\nimporter="%s"\ntype="%s"\n\n[deps]\n\nsource_file="res://figures/%s"\n\n[params]\n\n%s\n' % (importer, kind, name + end, "\n".join(params)))


def cast(name, size):
    from figures import FIGURES
    import engines, wounded  # noqa: they add their own to the box
    t = time.time()
    make, full = FIGURES[name]
    k = make().cast(size or full)
    k.save(os.path.join(HOME, name))
    settings(name)
    kb = sum(os.path.getsize(os.path.join(HOME, name + e)) for e in IMPORT) // 1024
    return "%-20s %5d triangles, %3d%% of the sheet, %4d KB, %4.1f s" % (name, len(k.mesh[3]), k.used * 100, kb, time.time() - t)


def main():
    want = [a for a in sys.argv[1:] if not a.startswith("--")]
    size = next((int(a[7:]) for a in sys.argv if a.startswith("--size=")), 0)
    from figures import FIGURES
    import engines, wounded  # noqa: they add their own to the box
    names = [n for n in FIGURES if not want or any(n.startswith(a) for a in want)]
    os.makedirs(HOME, exist_ok=True)
    cores = os.cpu_count() or 1
    jobs = min(cores, len(names))
    os.environ["NUMBA_NUM_THREADS"] = str(max(1, cores // max(1, jobs)))
    import multiprocessing
    import solid
    solid.warm()
    with ProcessPoolExecutor(jobs, multiprocessing.get_context("spawn")) as pool:
        for line in pool.map(cast, names, [size] * len(names)):
            print(line, flush=True)


if __name__ == "__main__":
    main()
