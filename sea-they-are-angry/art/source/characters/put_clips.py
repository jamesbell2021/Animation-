"""Put clips in the characters that are already built, without building their bodies again.

    blender -b -P art/source/characters/put_clips.py -- [--only name,name] [clip clip ...]

Building a character sculpts it, bakes its cloth and skin and only then makes its clips:
minutes each. When it's only the clips that have changed (keeper_clips.py, animate.py, or a
captured movement in moves/), this makes them again on the skeleton that's in the finished
.glb and puts them back into it in place of the old ones, and brings the .anims.json up to
date: a second or two each. What comes out is the same as a full build's. With no clips
named it does all of them. Open the project in Godot afterwards (or run it with --import).
"""

import json
import os
import struct
import sys

from mathutils import Matrix, Quaternion, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
OUT = os.path.normpath(os.path.join(HERE, "..", "..", "characters"))

import animate as A  # noqa: E402

KEEPERS = list(A.KEEPERS)
FOLK = ["folk_" + n for n in ("baird", "buchan", "coull", "duthie", "geddes", "main", "rennie", "wiseman")]


# ---------------------------------------------------------------- the file

class Glb:
    """A .glb taken apart and put together again with only what's in use."""

    def __init__(self, path):
        with open(path, "rb") as f:
            data = f.read()
        n = struct.unpack("<I", data[12:16])[0]
        self.path = path
        self.doc = json.loads(data[20:20 + n])
        self.bin = data[20 + n + 8:]

    def view(self, i):
        v = self.doc["bufferViews"][i]
        at = v.get("byteOffset", 0)
        return self.bin[at:at + v["byteLength"]]

    def add(self, floats, kind, limits=False):
        """New numbers, as an accessor (`kind`: SCALAR, VEC3 or VEC4)."""
        wide = {"SCALAR": 1, "VEC3": 3, "VEC4": 4}[kind]
        raw = struct.pack("<%df" % len(floats), *floats)
        self.doc["bufferViews"].append({"buffer": 0, "byteLength": len(raw), "raw": raw})
        a = {"bufferView": len(self.doc["bufferViews"]) - 1, "componentType": 5126, "count": len(floats) // wide, "type": kind}
        if limits:
            a["min"], a["max"] = [min(floats)], [max(floats)]
        self.doc["accessors"].append(a)
        return len(self.doc["accessors"]) - 1

    def write(self, path=None):
        d = self.doc
        used = set()
        for m in d.get("meshes", []):
            for p in m["primitives"]:
                used.update(p["attributes"].values())
                if "indices" in p:
                    used.add(p["indices"])
                for t in p.get("targets", []):
                    used.update(t.values())
        for s in d.get("skins", []):
            if "inverseBindMatrices" in s:
                used.add(s["inverseBindMatrices"])
        for a in d.get("animations", []):
            for s in a["samplers"]:
                used.update((s["input"], s["output"]))
        views = {d["accessors"][i]["bufferView"] for i in used if "bufferView" in d["accessors"][i]}
        views |= {im["bufferView"] for im in d.get("images", []) if "bufferView" in im}
        new_view, new_acc, blob, vs = {}, {}, bytearray(), []
        for i, v in enumerate(d["bufferViews"]):
            if i not in views:
                continue
            raw = v["raw"] if "raw" in v else self.view(i)
            blob += b"\0" * (-len(blob) % 4)
            v = {k: x for k, x in v.items() if k != "raw"}
            v["byteOffset"] = len(blob)
            blob += raw
            new_view[i] = len(vs)
            vs.append(v)
        accs = []
        for i, a in enumerate(d["accessors"]):
            if i in used:
                new_acc[i] = len(accs)
                accs.append(dict(a, bufferView=new_view[a["bufferView"]]) if "bufferView" in a else a)
        d["bufferViews"], d["accessors"] = vs, accs
        for m in d.get("meshes", []):
            for p in m["primitives"]:
                p["attributes"] = {k: new_acc[i] for k, i in p["attributes"].items()}
                if "indices" in p:
                    p["indices"] = new_acc[p["indices"]]
                if "targets" in p:
                    p["targets"] = [{k: new_acc[i] for k, i in t.items()} for t in p["targets"]]
        for s in d.get("skins", []):
            if "inverseBindMatrices" in s:
                s["inverseBindMatrices"] = new_acc[s["inverseBindMatrices"]]
        for a in d.get("animations", []):
            for s in a["samplers"]:
                s["input"], s["output"] = new_acc[s["input"]], new_acc[s["output"]]
        for im in d.get("images", []):
            if "bufferView" in im:
                im["bufferView"] = new_view[im["bufferView"]]
        blob += b"\0" * (-len(blob) % 4)
        d["buffers"] = [{"byteLength": len(blob)}]
        text = json.dumps(d, separators=(",", ":")).encode()
        text += b" " * (-len(text) % 4)
        with open(path or self.path, "wb") as f:
            f.write(struct.pack("<4sII", b"glTF", 2, 12 + 8 + len(text) + 8 + len(blob)))
            f.write(struct.pack("<I4s", len(text), b"JSON") + text)
            f.write(struct.pack("<I4s", len(blob), b"BIN\0") + blob)


# ---------------------------------------------------------------- its skeleton

class Bone:
    def __init__(self, name, parent, head, tail, turn):
        self.name, self.parent = name, parent
        self.head_local, self.tail_local = head, tail
        self.matrix_local = Matrix.Translation(head) @ turn.to_matrix().to_4x4()


class Rig:
    """The skeleton in a .glb, as animate.Skel wants one: where each bone lies at rest, in
    the space it was built in (Z up, facing -Y)."""

    def __init__(self, glb):
        import build_keepers as K
        nodes = glb.doc["nodes"]
        self.name = os.path.basename(glb.path)[:-4]
        self.nodes = {}
        joints = [j for s in glb.doc["skins"][:1] for j in s["joints"]]
        up = {c: i for i, n in enumerate(nodes) for c in n.get("children", [])}
        turn = Quaternion((1, 0, 0), 1.5707963267948966)   # Y up to Z up
        heads, turns, bones = {}, {}, {}

        def placed(i):
            if i in heads:
                return
            n = nodes[i]
            t, r = Vector(n.get("translation", (0, 0, 0))), n.get("rotation", (0, 0, 0, 1))
            q = Quaternion((r[3], r[0], r[1], r[2]))
            if up.get(i) in joints:
                placed(up[i])
                heads[i] = heads[up[i]] + turns[up[i]] @ t
                turns[i] = turns[up[i]] @ q
            else:
                heads[i], turns[i] = turn @ t, turn @ q
        for i in joints:
            placed(i)
        at = {nodes[i]["name"]: i for i in joints}
        P = K.joints()
        size = (heads[at["shin.L"]] - heads[at["thigh.L"]]).length / (P["knee.L"] - P["hip.L"]).length
        ends = {"head": (P["head_top"] - P["head_low"]).length}
        for s in "LR":
            ends["fingers." + s] = (P["fingers." + s] - P["hand." + s]).length
            ends["thumb." + s] = (P["thumb." + s] - P["wrist." + s]).length
            ends["foot." + s] = (P["toe." + s] - P["ankle." + s]).length
        next_ = {"hips": "spine", "spine": "chest", "chest": "neck", "neck": "head"}
        for s in "LR":
            next_.update({"upper_arm." + s: "forearm." + s, "forearm." + s: "hand." + s, "hand." + s: "fingers." + s,
                          "thigh." + s: "shin." + s, "shin." + s: "foot." + s})

        def made(i):
            n = nodes[i]["name"]
            if n in bones:
                return bones[n]
            parent = made(up[i]) if up.get(i) in joints else None
            if n in next_:
                tail = heads[at[next_[n]]]
            else:
                tail = heads[i] + turns[i] @ Vector((0.0, ends.get(n, 0.1) * size, 0.0))
            bones[n] = Bone(n, parent, heads[i], tail, turns[i])
            self.nodes[n] = i
            return bones[n]
        for i in joints:
            made(i)
        self.data = self
        self.bones = list(bones.values())
        self.animation_data = None


# ---------------------------------------------------------------- the clips

def solved(sk, seconds, pose_at, frames):
    """Every frame of a clip: {bone: its turns}, where the hips are, and the worst reach."""
    n = frames if frames is not None else max(2, round(seconds * A.FPS))
    clip = A.Clip(sk, "", n)
    for f in range(n + 1):
        sk.reset()
        r = pose_at(f / n)
        if isinstance(r, (int, float)):
            clip.worst_reach = max(clip.worst_reach, r)
        clip.grab()
    return clip


def put(glb, rig, name, clip):
    """A solved clip into the file, in place of the one of that name."""
    nodes = glb.doc["nodes"]
    n = len(clip.loc)
    when = glb.add([f / A.FPS for f in range(n)], "SCALAR", True)
    ends = glb.add([0.0, (n - 1) / A.FPS], "SCALAR", True)
    anim = {"channels": [], "name": name, "samplers": []}

    def channel(node, path, inp, out, how="LINEAR"):
        anim["samplers"].append({"input": inp, "interpolation": how, "output": out})
        anim["channels"].append({"sampler": len(anim["samplers"]) - 1, "target": {"node": node, "path": path}})
    for b in clip.sk.order:
        if b.startswith("sway."):
            continue
        i = rig.nodes[b]
        nd = nodes[i]
        r = nd.get("rotation", (0, 0, 0, 1))
        rest = Quaternion((r[3], r[0], r[1], r[2]))
        t0 = Vector(nd.get("translation", (0, 0, 0)))
        if b == clip.sk.root:
            channel(i, "translation", when, glb.add([x for v in clip.loc for x in t0 + rest @ v], "VEC3"))
        else:
            channel(i, "translation", ends, glb.add([*t0, *t0], "VEC3"), "STEP")
        qs = []
        for q in clip.rot[b]:
            q = rest @ q
            qs += [q.x, q.y, q.z, q.w]
        # (One that never moves needs only its two ends, as the exporter does it.)
        if all(abs(qs[k] - qs[k % 4]) < 1e-6 for k in range(len(qs))):
            channel(i, "rotation", ends, glb.add(qs[:4] * 2, "VEC4"), "STEP")
        else:
            channel(i, "rotation", when, glb.add(qs, "VEC4"))
        s0 = nd.get("scale", (1, 1, 1))
        channel(i, "scale", ends, glb.add([*s0, *s0], "VEC3"), "STEP")
    old = glb.doc.setdefault("animations", [])
    for k, a in enumerate(old):
        if a["name"] == name:
            old[k] = anim
            return
    old.append(anim)
    old.sort(key=lambda a: a["name"])


def redo(name, only, out=OUT):
    """Make a character's clips again (those named, or all) and put them in its .glb."""
    glb = Glb(os.path.join(out, name + ".glb"))
    rig = Rig(glb)
    sk = A.Skel(rig)
    if name in KEEPERS or name in FOLK:
        import keeper_clips
        folk = keeper_clips.FOLK_HANDS.get(name, keeper_clips.EMPTY) if name in FOLK else None
        clips, meta = keeper_clips.keeper_set(sk, folk)
    else:
        clips, meta = A.creature_set(sk, "drowned" if name.startswith("drowned") else name)
    path = os.path.join(out, name + ".anims.json")
    with open(path) as f:
        had = json.load(f)
    for cname, seconds, pose, loop, frames in clips:
        if only and cname not in only:
            continue
        c = solved(sk, seconds, pose, frames)
        put(glb, rig, cname, c)
        over = f"  (a limb overreaches by {c.worst_reach * 100:.1f} cm)" if c.worst_reach > 0.005 else ""
        print(f"PUT {name} {cname}: {len(c.loc)} frames{over}")
        had["clips"][cname] = meta["clips"][cname]
    had["clips"] = {n: had["clips"][n] for n in [c[0] for c in clips] if n in had["clips"]} | had["clips"]
    glb.write()
    with open(path, "w") as f:
        json.dump(had, f, indent=1)


def main(argv):
    who = KEEPERS + FOLK
    if "--only" in argv:
        i = argv.index("--only")
        who = argv[i + 1].split(",")
        argv = argv[:i] + argv[i + 2:]
    for name in who:
        redo(name, set(argv))


if __name__ == "__main__":
    main(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
