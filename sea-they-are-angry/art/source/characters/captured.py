"""Movement captured from real people, put on the keepers' own bones.

Any captured human can be read: a Mixamo FBX (with its skin or without), a BVH, or an
ASF with its AMC. What comes out is not the capture: it is a list of poses of our own rig
at the game's thirty frames a second, trimmed, turned to face the way the keeper faces, and
timed so that a blow lands when the game wants it to. Those poses are kept as small files
in moves/, one for each clip, and the clip library (keeper_clips.py) plays them on every
keeper, whatever their size. So the characters build with nothing but this repository; the
captures themselves are never put in it.

TO PUT ANOTHER CAPTURED CLIP IN

1. Put its file in a folder (outside the repository), and see that its line in CLIPS below
   has its name.
2. blender -b -P art/source/characters/captured.py -- <the folder> [clips]
   It writes moves/<clip>.json, and says when in the file it took the movement to start, the
   blow to land and the end to come. If those want changing, write them in the line and do it
   again.
3. blender -b -P art/source/characters/put_clips.py -- [clips]
   puts them in the characters, in a few seconds, without building the bodies again.
4. Open the project in Godot (or run it with --import).

A line in the table says:

  file    the capture's name in the folder given, in capitals or not. An ASF/AMC pair is
          "24_01.amc", with its .asf beside it.
  take    which of an FBX's movements, by part of its name, if it has more than one.
  still   where the same person stands upright facing forward with their feet flat, to
          measure the rest from: "rest" (the pose the skeleton is stored in: Mixamo's; if
          that isn't somebody standing, how they'd stand is worked out), or (file, second).
  start, hit, end     when it starts, the blow lands, and it's over (seconds in the file).
          Left out of a blow, they're found from how the tool goes (times). For a clip that
          goes round and round, `end` is the start of the next time round.
  at, long            when the game wants the blow (seconds in), and how long the clip is.
          Between them the capture is hurried or slowed to fit.
  front   which way is forward: "rest" (as the person in the file faces: Mixamo's), "blow"
          (the way the striking hand goes out as it lands; `fist` says which hand if it isn't
          the right), "travel" (the way they go) or "body".
  hands   how many hands are on the tool: 1 leaves the left arm as it was captured, 2 puts
          it on the shaft.
  mirror  True swaps left and right.
  turn    degrees to turn the whole of it (+ left), on top of facing it forward.
  loop    it goes round and round: a walk or a run, from one landing of the left heel
          (`start`) to the next (`end`), or standing about.
  ours    only the trunk and the legs' give are the capture's: the arms, what's in them and
          the steps are ours, by this name (keeper_clips.BLOWS).
  credit  whose it is, where they ask to be named.
"""

import json
import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
MOVES = os.path.join(HERE, "moves")
FPS = 30

# ---------------------------------------------------------------- the clips

# Each clip's captures, the one we'd sooner have first: the first that's in the folder given is
# the one that's used.
#
# The boathook's three blows are meant to be Mixamo's three swings with a torch (the ones
# the game's owner picked). Until those are here, the body's turn and the give of the knees
# are a boxer's crosses, from the Ohio State University's motion lab, and the arm, the hook
# and the steps are ours (`ours`: keeper_clips.BLOWS): a cross is the same turn of the hips
# and the shoulders as a blow with a pole, and thrown in the same time.
OSU = "Open Motion Project, ACCAD, The Ohio State University (CC BY 3.0)"
OSU_STAND = ("Male2_A1_Stand.bvh", 1.0)

CLIPS = {
    "swing": [
        dict(file="Standing Torch Melee Attack 01.fbx", start=None, hit=None, end=None, at=0.18, long=0.9, hands=1),
        dict(file="Male2_E4_CrossRight.bvh", still=OSU_STAND, front="blow", start=0.50, hit=0.70, end=1.45,
             at=0.18, long=0.9, hands=1, ours="swing", credit=OSU),
    ],
    "swing2": [
        dict(file="Standing Torch Melee Attack 02.fbx", start=None, hit=None, end=None, at=0.17, long=0.9, hands=1),
        dict(file="Male2_E3_CrossLeft.bvh", still=OSU_STAND, front="blow", fist="L", start=0.59, hit=0.775, end=1.62,
             at=0.17, long=0.9, hands=1, ours="swing2", credit=OSU),
    ],
    "swing3": [
        dict(file="Standing Torch Melee Attack Stab.fbx", start=None, hit=None, end=None, at=0.21, long=1.1, hands=1),
        dict(file="Male2_E14_BodyCrossRight.bvh", still=OSU_STAND, front="blow", start=0.80, hit=1.02, end=1.80,
             at=0.21, long=1.1, hands=1, ours="swing3", credit=OSU),
    ],
    "walk": [
        dict(file="Male2_B3_Walk.bvh", still=OSU_STAND, front="travel", start=1.62, end=2.645, long=1.0, loop=True, credit=OSU),
    ],
    "run": [
        dict(file="Male1_C03_Run.bvh", still=("Male1_A1_Stand.bvh", 1.0), front="travel", start=0.62, end=1.28, long=1.0, loop=True, credit=OSU),
    ],
}

# ---------------------------------------------------------------- turns, as (w, x, y, z)


def qmul(a, b):
    a, b = np.asarray(a, float), np.asarray(b, float)
    w1, x1, y1, z1 = np.moveaxis(a, -1, 0)
    w2, x2, y2, z2 = np.moveaxis(b, -1, 0)
    return np.stack([w1 * w2 - x1 * x2 - y1 * y2 - z1 * z2,
                     w1 * x2 + x1 * w2 + y1 * z2 - z1 * y2,
                     w1 * y2 - x1 * z2 + y1 * w2 + z1 * x2,
                     w1 * z2 + x1 * y2 - y1 * x2 + z1 * w2], -1)


def qinv(q):
    return np.asarray(q, float) * np.array([1.0, -1.0, -1.0, -1.0])


def qrot(q, v):
    q, v = np.asarray(q, float), np.asarray(v, float)
    u = q[..., 1:]
    t = 2.0 * np.cross(u, v)
    return v + q[..., :1] * t + np.cross(u, t)


def qaxis(axis, degrees):
    a = np.asarray(axis, float)
    h = np.radians(np.asarray(degrees, float)) * 0.5
    return np.concatenate([np.cos(h)[..., None], np.sin(h)[..., None] * a], -1)


def qmat(m):
    """A rotation matrix (or a stack of them) as a turn."""
    m = np.asarray(m, float)
    if m.ndim > 2:
        return np.stack([qmat(x) for x in m])
    t = np.trace(m)
    if t > 0.0:
        s = math.sqrt(t + 1.0) * 2.0
        q = [0.25 * s, (m[2, 1] - m[1, 2]) / s, (m[0, 2] - m[2, 0]) / s, (m[1, 0] - m[0, 1]) / s]
    else:
        i = int(np.argmax(np.diag(m)))
        j, k = (i + 1) % 3, (i + 2) % 3
        s = math.sqrt(max(1e-12, m[i, i] - m[j, j] - m[k, k] + 1.0)) * 2.0
        q = [0.0] * 4
        q[0] = (m[k, j] - m[j, k]) / s
        q[1 + i] = 0.25 * s
        q[1 + j] = (m[j, i] + m[i, j]) / s
        q[1 + k] = (m[k, i] + m[i, k]) / s
    q = np.array(q)
    return q / np.linalg.norm(q)


def qarc(a, b):
    """The shortest turn that takes direction a to direction b."""
    a = np.asarray(a, float) / np.linalg.norm(a)
    b = np.asarray(b, float) / np.linalg.norm(b)
    c = float(a @ b)
    if c < -0.99999:
        o = np.cross(a, [1.0, 0.0, 0.0])
        if np.linalg.norm(o) < 1e-3:
            o = np.cross(a, [0.0, 1.0, 0.0])
        o /= np.linalg.norm(o)
        return np.array([0.0, *o])
    q = np.array([1.0 + c, *np.cross(a, b)])
    return q / np.linalg.norm(q)


def slerp(a, b, u):
    a, b = np.asarray(a, float), np.asarray(b, float)
    d = float(a @ b)
    if d < 0.0:
        b, d = -b, -d
    if d > 0.9995:
        q = a + (b - a) * u
    else:
        th = math.acos(min(1.0, d))
        q = (a * math.sin((1.0 - u) * th) + b * math.sin(u * th)) / math.sin(th)
    return q / np.linalg.norm(q)


# ---------------------------------------------------------------- a captured movement

class Take:
    """What a capture file says: where every joint is (P[frame, joint]) and how it's turned
    (Q[frame, joint]) in the file's own space, and the pose it's stored in (P0, Q0)."""

    def __init__(self, names, parent, fps, P, Q, P0=None, Q0=None, up="Y"):
        self.names, self.parent, self.fps = names, parent, fps
        self.P, self.Q, self.P0, self.Q0, self.up = P, Q, P0, Q0, up

    def seconds(self):
        return (len(self.P) - 1) / self.fps

    def at(self, t):
        """Every joint's place and turn `t` seconds in."""
        f = min(max(t * self.fps, 0.0), len(self.P) - 1.0)
        i = min(int(f), max(0, len(self.P) - 2))
        u = f - i
        j = min(i + 1, len(self.P) - 1)
        P = self.P[i] * (1.0 - u) + self.P[j] * u
        Q = np.stack([slerp(self.Q[i, n], self.Q[j, n], u) for n in range(len(self.names))])
        return P, Q


def euler(order, degrees):
    """Turns about the named axes one after another (as BVH channels are given)."""
    q = np.zeros(degrees.shape[:-1] + (4,))
    q[..., 0] = 1.0
    for k, a in enumerate(order):
        q = qmul(q, qaxis(np.eye(3)["XYZ".index(a)], degrees[..., k]))
    return q


def read_bvh(path):
    words = open(path, encoding="latin1").read().split()
    names, parent, offset, chans = [], [], [], []
    ends = []
    stack = []
    i = words.index("ROOT")
    cur = None
    while words[i] != "MOTION":
        w = words[i]
        if w in ("ROOT", "JOINT"):
            names.append(words[i + 1])
            parent.append(stack[-1] if stack else -1)
            offset.append(None)
            chans.append([])
            cur = len(names) - 1
            i += 2
        elif w == "End":
            # The end of a hand, a foot or the head: kept as a joint that doesn't turn.
            names.append(names[stack[-1]] + ".end")
            parent.append(stack[-1])
            offset.append(None)
            chans.append([])
            cur = len(names) - 1
            ends.append(cur)
            i += 2
        elif w == "{":
            stack.append(cur)
            i += 1
        elif w == "}":
            stack.pop()
            i += 1
        elif w == "OFFSET":
            offset[cur] = [float(x) for x in words[i + 1:i + 4]]
            i += 4
        elif w == "CHANNELS":
            n = int(words[i + 1])
            chans[cur] = words[i + 2:i + 2 + n]
            i += 2 + n
        else:
            i += 1
    n = int(words[i + 2])
    k = words.index("Time:", i) + 1
    fps = 1.0 / float(words[k])
    wide = sum(len(c) for c in chans)
    data = np.array(words[k + 1:k + 1 + n * wide], float).reshape(n, wide)
    P = np.zeros((n, len(names), 3))
    Q = np.zeros((n, len(names), 4))
    Q[..., 0] = 1.0
    col = 0
    for j, c in enumerate(chans):
        vals = data[:, col:col + len(c)]
        col += len(c)
        turn = [(x[0], vals[:, m]) for m, x in enumerate(c) if x.endswith("rotation")]
        move = {x[0]: vals[:, m] for m, x in enumerate(c) if x.endswith("position")}
        q = euler([a for a, _ in turn], np.stack([v for _, v in turn], -1)) if turn else np.tile([1.0, 0, 0, 0], (n, 1))
        off = np.tile(np.array(offset[j], float), (n, 1))
        for m, a in enumerate("XYZ"):
            if a in move:
                off[:, m] = move[a]
        p = parent[j]
        if p < 0:
            P[:, j], Q[:, j] = off, q
        else:
            P[:, j] = P[:, p] + qrot(Q[:, p], off)
            Q[:, j] = qmul(Q[:, p], q)
    return Take(names, parent, fps, P, Q)


def read_amc(path, asf=None, fps=120.0):
    """Acclaim's pair: the skeleton (.asf) and one movement of it (.amc)."""
    if asf is None:
        near = os.path.splitext(path)[0]
        asf = next(p for p in (near + ".asf", os.path.join(os.path.dirname(path), os.path.basename(near).split("_")[0] + ".asf"))
                   if os.path.exists(p))
    text = [ln.split("#")[0].strip() for ln in open(asf, encoding="latin1")]
    bones = {"root": {"dir": np.zeros(3), "len": 0.0, "axis": np.zeros(3), "dof": ["tx", "ty", "tz", "rx", "ry", "rz"]}}
    unit, degrees = 1.0, True
    order = ["root"]
    parent = {"root": None}
    part, bone = "", None
    for ln in text:
        w = ln.split()
        if not w:
            continue
        if w[0].startswith(":"):
            part = w[0][1:]
        elif part == "units":
            if w[0] == "length":
                unit = 1.0 / float(w[1]) * 0.0254
            elif w[0] == "angle":
                degrees = w[1].startswith("deg")
        elif part == "root":
            if w[0] == "order":
                bones["root"]["dof"] = [x.lower() for x in w[1:]]
            elif w[0] == "orientation":
                bones["root"]["axis"] = np.array(w[1:4], float)
        elif part == "bonedata":
            if w[0] == "begin":
                bone = {"dof": [], "axis": np.zeros(3), "dir": np.zeros(3), "len": 0.0}
            elif w[0] == "end":
                bones[bone["name"]] = bone
            elif w[0] == "name":
                bone["name"] = w[1]
            elif w[0] == "direction":
                bone["dir"] = np.array(w[1:4], float)
            elif w[0] == "length":
                bone["len"] = float(w[1])
            elif w[0] == "axis":
                bone["axis"] = np.array(w[1:4], float)
            elif w[0] == "dof":
                bone["dof"] = w[1:]
        elif part == "hierarchy" and w[0] not in ("begin", "end"):
            for c in w[1:]:
                parent[c] = w[0]
                order.append(c)
    frames, cur = [], None
    for ln in open(path, encoding="latin1"):
        w = ln.split()
        if not w or w[0][0] in "#:":
            continue
        if len(w) == 1 and w[0].isdigit():
            cur = {}
            frames.append(cur)
        elif cur is not None:
            cur[w[0]] = np.array(w[1:], float)
    n = len(frames)
    k = 1.0 if degrees else 180.0 / math.pi

    def xyz(a):
        """x, then y, then z, all about the axes that stay put."""
        return qmul(qaxis([0, 0, 1.0], a[..., 2]), qmul(qaxis([0, 1.0, 0], a[..., 1]), qaxis([1.0, 0, 0], a[..., 0])))
    # A "bone" here goes from its joint to its end. Each is kept as the joint it turns about.
    names = list(order) + [b + ".end" for b in order if b not in parent.values()]
    at = {b: i for i, b in enumerate(names)}
    P = np.zeros((n, len(names), 3))
    Q = np.zeros((n, len(names), 4))
    Q[..., 0] = 1.0
    P0 = np.zeros((len(names), 3))
    Q0 = np.zeros((len(names), 4))
    Q0[:, 0] = 1.0
    tail, tail0 = {}, {}
    for b in order:
        d = bones[b]
        c = xyz(d["axis"] * k)
        v = np.zeros((n, 6))
        for f, fr in enumerate(frames):
            for name, x in zip(d["dof"], fr.get(b, [])):
                if name in ("tx", "ty", "tz", "rx", "ry", "rz"):
                    v[f, ("tx", "ty", "tz", "rx", "ry", "rz").index(name)] = x
        turn = qmul(np.tile(c, (n, 1)), qmul(xyz(v[:, 3:] * k), np.tile(qinv(c), (n, 1))))
        p = parent[b]
        i = at[b]
        if p is None:
            P[:, i], Q[:, i] = v[:, :3] * unit, turn
        else:
            P[:, i], Q[:, i] = tail[p], qmul(Q[:, at[p]], turn)
            P0[i] = tail0[p]
        tail[b] = P[:, i] + qrot(Q[:, i], np.tile(d["dir"] * d["len"] * unit, (n, 1)))
        tail0[b] = P0[i] + d["dir"] * d["len"] * unit
        if b + ".end" in at:
            P[:, at[b + ".end"]], Q[:, at[b + ".end"]] = tail[b], Q[:, i]
            P0[at[b + ".end"]] = tail0[b]
    par = [at[parent[b]] if b in parent and parent[b] else -1 for b in names]
    for b in names:
        if b.endswith(".end"):
            par[at[b]] = at[b[:-4]]
    return Take(names, par, fps, P, Q, P0, Q0)


def read_fbx(path, take=None):
    """Through Blender's own importer. The file may be the skeleton alone (Mixamo's
    "Without Skin") or have a body on it."""
    import bpy
    had = set(bpy.data.objects)
    acts = set(bpy.data.actions)
    bpy.ops.import_scene.fbx(filepath=path, automatic_bone_orientation=False, use_anim=True)
    new = [o for o in bpy.data.objects if o not in had]
    rigs = [o for o in new if o.type == 'ARMATURE']
    if not rigs:
        raise SystemExit(f"{path}: no skeleton in it")
    rig = max(rigs, key=lambda o: len(o.data.bones))
    found = [a for a in bpy.data.actions if a not in acts]
    if take is not None:
        found = [a for a in found if take in a.name]
    if rig.animation_data is None:
        rig.animation_data_create()
    if found:
        rig.animation_data.action = max(found, key=lambda a: a.frame_range[1] - a.frame_range[0])
    act = rig.animation_data.action
    if act is None:
        raise SystemExit(f"{path}: nobody moves in it")
    sc = bpy.context.scene
    # (The importer sets the scene to the file's own rate.)
    fps = sc.render.fps / sc.render.fps_base
    first, last = int(round(act.frame_range[0])), int(round(act.frame_range[1]))
    names = [b.name for b in rig.data.bones]
    parent = [names.index(b.parent.name) if b.parent else -1 for b in rig.data.bones]
    # A bone's far end is a joint too, where nothing hangs from it.
    ends = [b.name for b in rig.data.bones if not b.children]
    names += [e + ".end" for e in ends]
    parent += [names.index(e) for e in ends]
    n = last - first + 1
    P = np.zeros((n, len(names), 3))
    Q = np.zeros((n, len(names), 4))
    P0 = np.zeros((len(names), 3))
    Q0 = np.zeros((len(names), 4))

    def put(P, Q, world, mat, head, tail):
        for i, b in enumerate(rig.data.bones):
            m = world @ mat(b)
            P[i] = world @ head(b)
            Q[i] = m.to_quaternion().normalized()
            if b.name in ends:
                j = names.index(b.name + ".end")
                P[j], Q[j] = world @ tail(b), Q[i]
    put(P0, Q0, rig.matrix_world, lambda b: b.matrix_local, lambda b: b.head_local, lambda b: b.tail_local)
    pose = rig.pose.bones
    for f in range(n):
        sc.frame_set(first + f)
        put(P[f], Q[f], rig.matrix_world, lambda b: pose[b.name].matrix, lambda b: pose[b.name].head, lambda b: pose[b.name].tail)
    for o in new:
        bpy.data.objects.remove(o, do_unlink=True)
    return Take(names, parent, fps, P, Q, P0, Q0, up="Z")


def read(path, take=None):
    kind = os.path.splitext(path)[1].lower()
    if kind == ".bvh":
        return read_bvh(path)
    if kind == ".amc":
        return read_amc(path)
    if kind == ".fbx":
        return read_fbx(path, take)
    raise SystemExit(f"{path}: an FBX, a BVH or an AMC is wanted")


# ---------------------------------------------------------------- whose joint is whose

# What each of our bones is called in the captures (Mixamo's and the BVHs made in
# MotionBuilder; Acclaim's from Carnegie Mellon), the best first.
CALLED = {
    "hips": ("hips", "root", "pelvis"),
    "spine": ("spine", "lowerback"),
    "chest": ("spine2", "spine1", "chest", "thorax", "upperback"),
    "neck": ("neck", "neck1", "lowerneck"),
    "head": ("head",),
    "upper_arm": ("arm", "uparm", "shoulderjoint", "humerus"),
    "forearm": ("forearm", "lowarm", "radius", "elbow"),
    "hand": ("hand", "wrist"),
    "hand_end": ("handmiddle1", "hand.end", "fingers", "fingers.end", "wrist.end"),
    "thigh": ("upleg", "thigh", "femur", "hipjoint"),
    "shin": ("leg", "lowleg", "tibia", "knee"),
    "foot": ("foot", "ankle"),
    "toe": ("toebase", "toes", "foot.end"),
}


def whose(take):
    """Our bone -> the capture's joint."""
    flat = {}
    for i, n in enumerate(take.names):
        flat.setdefault(n.split(":")[-1].replace("_", "").replace(" ", "").lower(), i)
    out = {}
    for ours, theirs in CALLED.items():
        sides = ("",) if ours in ("hips", "spine", "chest", "neck", "head") else ("L", "R")
        for s in sides:
            long, short = {"L": ("left", "l"), "R": ("right", "r"), "": ("", "")}[s]
            got = next((flat[p + t] for t in theirs for p in (long, short) if p + t in flat), None)
            if got is not None:
                out[ours + ("." + s if s else "")] = got
    need = ["hips", "chest", "head"] + [b + "." + s for b in ("upper_arm", "forearm", "hand", "thigh", "shin", "foot", "toe") for s in "LR"]
    lost = [n for n in need if n not in out]
    if lost:
        raise SystemExit(f"can't tell which joints are its {', '.join(lost)}: it has {', '.join(take.names)}")
    return out


# ---------------------------------------------------------------- on to our rig

# Our rig as it rests, for telling which way each limb's bone lies (build_keepers.joints():
# the keepers differ only in size and a little in breadth). Z up, facing -Y, left +X.
RESTS = {"upper_arm": (0.06, 0.015, -0.29), "forearm": (0.04, -0.035, -0.245), "hand": (0.007, -0.006, -0.0735)}
TRUNK = ("hips", "spine", "chest", "neck", "head")
ARMS = ("upper_arm", "forearm", "hand")
UP = np.array([0.0, 0.0, 1.0])
# A file's own axes to ours, by which of them is up.
FILE_UP = {"Z": np.eye(3), "Y": np.array([[1.0, 0, 0], [0, 0, -1.0], [0, 1.0, 0]])}


def heading(v):
    """Which way a direction along the ground points: degrees left of forward."""
    return math.degrees(math.atan2(v[0], -v[1]))


class Fitted:
    """A capture measured against its own person standing still, so it can be asked for any
    moment of itself on our rig."""

    def __init__(self, take, still=None, mirror=False):
        self.take = take
        self.who = whose(take)
        if still is None:
            P, Q = take.P0, take.Q0
        else:
            P, Q = still
        # Up is up, and as they stand they face forward.
        up = FILE_UP[take.up]
        j = self.who
        left = up @ (P[j["thigh.L"]] - P[j["thigh.R"]])
        turn = -math.degrees(math.atan2(left[1], left[0]))
        self.M = qmul(qaxis(UP, turn), qmat(up))
        P = qrot(self.M, P)
        self.Q0inv = qinv(Q)
        self.leg = float(np.mean([np.linalg.norm(P[j["shin." + s]] - P[j["thigh." + s]]) + np.linalg.norm(P[j["foot." + s]] - P[j["shin." + s]]) for s in "LR"]))
        self.hip_z = P[j["hips"]][2]
        self.ankle_z = {s: P[j["foot." + s]][2] for s in "LR"}
        self.toe_z = {s: P[j["toe." + s]][2] for s in "LR"}
        # Where each limb lies as they stand, against where ours does.
        self.lies = {}
        for s, sx in (("L", 1.0), ("R", -1.0)):
            for b, nxt in (("upper_arm", "forearm"), ("forearm", "hand"), ("hand", "hand_end")):
                ours = np.array(RESTS[b]) * [sx, 1.0, 1.0]
                there = P[j[nxt + "." + s]] - P[j[b + "." + s]] if nxt + "." + s in j else None
                self.lies[b + "." + s] = qarc(ours, there) if there is not None and np.linalg.norm(there) > 1e-6 else self.lies["forearm." + s]
            toe = P[j["toe." + s]] - P[j["foot." + s]]
            self.lies["foot." + s] = qaxis(UP, heading(toe))
        self.mirror = mirror
        self.face = 0.0

    def raw(self, t):
        """Where the joints are and how each is turned from standing, in our space."""
        P, Q = self.take.at(t)
        P = qrot(self.M, P)
        D = qmul(qmul(self.M, qmul(Q, self.Q0inv)), qinv(self.M))
        if self.face:
            f = qaxis(UP, self.face)
            P, D = qrot(f, P), qmul(f, D)
        return P, D

    def faces(self, t):
        """Which way their hips and shoulders are to the front of, at t (degrees left)."""
        P, _ = self.raw(t)
        j = self.who
        a = P[j["thigh.L"]] - P[j["thigh.R"]]
        b = P[j["upper_arm.L"]] - P[j["upper_arm.R"]]
        v = a / np.linalg.norm(a) + b / np.linalg.norm(b)
        return math.degrees(math.atan2(v[1], v[0]))

    def pose(self, t):
        """Their pose at t on our rig: lengths in leg lengths, turns from our rest pose."""
        P, D = self.raw(t)
        j = self.who
        k = 1.0 / self.leg
        q = {b: D[j[b]] for b in TRUNK if b in j}
        q.setdefault("spine", slerp(q["hips"], q["chest"], 0.5))
        q.setdefault("neck", slerp(q["chest"], q["head"], 0.5))
        for s in "LR":
            for b in ARMS:
                q[b + "." + s] = qmul(D[j[b + "." + s]], self.lies[b + "." + s])
            q["foot." + s] = qmul(D[j["foot." + s]], self.lies["foot." + s])
        h = P[j["hips"]]
        out = {"hips": np.array([h[0], h[1], h[2] - self.hip_z]) * k, "q": q, "foot": {}, "knee": {}, "toe": {}}
        for s in "LR":
            a, n, p = P[j["foot." + s]], P[j["shin." + s]], P[j["thigh." + s]]
            out["foot"][s] = np.array([a[0], a[1], a[2] - self.ankle_z[s]]) * k
            out["toe"][s] = (P[j["toe." + s]] - [0.0, 0.0, self.toe_z[s]]) * k
            # The way the knee points: out from the line between hip and ankle.
            d = (a - p) / np.linalg.norm(a - p)
            v = (n - p) - d * float((n - p) @ d)
            bend = np.linalg.norm(v) * k
            ahead = qrot(D[j["hips"]], np.array([0.12 if s == "L" else -0.12, -1.0, 0.0]))
            w = min(1.0, bend / 0.12)
            out["knee"][s] = v / max(np.linalg.norm(v), 1e-6) * w + ahead * (1.0 - w)
        if self.mirror:
            out = mirrored(out)
        return out


def mirrored(p):
    """The same pose in a looking-glass."""
    v = np.array([-1.0, 1.0, 1.0])
    m = np.array([1.0, 1.0, -1.0, -1.0])
    other = {"L": "R", "R": "L"}

    def swap(n):
        return n[:-1] + other[n[-1]] if n[-2:] in (".L", ".R") else n
    return {"hips": p["hips"] * v, "q": {swap(n): q * m for n, q in p["q"].items()},
            **{k: {other[s]: x * v for s, x in p[k].items()} for k in ("foot", "toe", "knee")}}


# ---------------------------------------------------------------- trimming and timing

def smooth_through(xs, ys, x):
    """A curve through the points that never turns back on itself (Fritsch-Carlson)."""
    xs, ys = np.asarray(xs, float), np.asarray(ys, float)
    d = np.diff(ys) / np.diff(xs)
    m = np.concatenate([[d[0]], np.where(d[:-1] * d[1:] > 0, 2.0 * d[:-1] * d[1:] / np.where(d[:-1] + d[1:] == 0, 1.0, d[:-1] + d[1:]), 0.0), [d[-1]]])
    i = int(min(max(np.searchsorted(xs, x) - 1, 0), len(xs) - 2))
    h = xs[i + 1] - xs[i]
    u = (x - xs[i]) / h
    return float((2 * u ** 3 - 3 * u ** 2 + 1) * ys[i] + (u ** 3 - 2 * u ** 2 + u) * h * m[i]
                 + (-2 * u ** 3 + 3 * u ** 2) * ys[i + 1] + (u ** 3 - u ** 2) * h * m[i + 1])


# How far out along what's in the hand its head is, in leg lengths (the boathook's 1.57 m).
HEAD_OUT = 1.8
AHEAD = np.array([0.0, -1.0, 0.0])


def times(f, fist="R"):
    """When a blow starts, lands and is over (seconds in the file), from how the head of the
    tool in that fist goes: it lands as that comes past in front at its fastest; it starts a
    little before the top of the wind-up, the last moment it all but stopped; and it's over
    when it has stopped again."""
    n = max(4, int(f.take.seconds() * 60))
    ts = [f.take.seconds() * i / n for i in range(n + 1)]
    head, out = [], []
    for t in ts:
        P, D = f.raw(t)
        j = f.who
        hand = qmul(D[j["hand." + fist]], f.lies["hand." + fist])
        wrist = (P[j["hand." + fist]] - P[j["hips"]]) / f.leg
        head.append(wrist + qrot(hand, AHEAD) * HEAD_OUT)
        flat = head[-1] * [1.0, 1.0, 0.0]
        out.append(max(0.0, float(flat @ AHEAD) / max(np.linalg.norm(flat), 1e-6)))
    v = np.linalg.norm(np.gradient(np.array(head), axis=0), axis=1) * 60.0
    v = np.convolve(np.pad(v, 2, mode="edge"), np.ones(5) / 5.0, "valid")
    i = int(np.argmax(v * np.array(out)))
    slow = 0.18 * v[i]
    a = i
    while a > 0 and v[a] > slow:
        a -= 1
    # (No more of the wind-up than will go in the time there is.)
    start = max(ts[0], max(ts[a] - 0.2, ts[i] - 0.6))
    z = i
    while z < n and v[z] > slow:
        z += 1
    end = min(ts[n], max(ts[z] + 0.25, ts[i] + 0.7), ts[i] + 1.3)
    return round(start, 3), round(ts[i], 3), round(end, 3)


# ---------------------------------------------------------------- where the ground goes

# A blow takes the keeper a step forward: the game shoves them on at so many m/s (`step`, in
# player.gd's BLOWS), dying away at PUSH_DECAY. The feet of a blow allow for it, so a foot
# that's standing stays where it stands.
PUSH_DECAY = 10.0


def lunged(t, step):
    """How far the game has taken the body `t` seconds into a blow (m)."""
    t = min(max(t, 0.0), step / PUSH_DECAY)
    return step * t - 0.5 * PUSH_DECAY * t * t


# ---------------------------------------------------------------- making a clip's poses

def there(folder, name):
    """A file in the folder by its name, in capitals or not. None if it isn't there."""
    return next((os.path.join(folder, n) for n in os.listdir(folder) if n.lower() == name.lower()), None)


def stands(take):
    """Whether the pose a skeleton's stored in is somebody standing straight, their arms out
    or down: what the rest can be measured from."""
    if take.P0 is None:
        return False
    j, P = whose(take), take.P0
    up = np.array([0.0, 0.0, 1.0]) if take.up == "Z" else np.array([0.0, 1.0, 0.0])

    def leans(a, b):
        d = P[j[b]] - P[j[a]]
        return math.degrees(math.acos(min(1.0, max(-1.0, float(d @ up) / max(np.linalg.norm(d), 1e-9)))))

    legs = max(180.0 - leans(a + "." + s, b + "." + s) for s in "LR" for a, b in (("thigh", "shin"), ("shin", "foot")))
    arms = max(abs(leans("upper_arm." + s, "forearm." + s) - leans("forearm." + s, "hand." + s)) for s in "LR")
    level = abs(leans("upper_arm.L", "upper_arm.R") - 90.0)
    return legs < 14.0 and leans("hips", "head") < 12.0 and arms < 25.0 and level < 8.0


def rests(take, row, folder):
    """The pose to measure a capture from (P, Q), as its line says. None: the one its own
    skeleton's stored in."""
    still = row.get("still", "rest")
    if still != "rest":
        return read(there(folder, still[0])).at(still[1])
    return None if stands(take) else stood(take)


def stood(take):
    """The same skeleton standing with its arms held out, palms down, worked out from how its
    joints lie to each other as it moves: for a file that's stored some other way (one with
    no skin on it is stored however its movement begins)."""
    j = whose(take)
    A = qmat(FILE_UP[take.up])
    P, Q = qrot(A, take.P), qmul(A, take.Q)
    P0, Q0 = P[0].copy(), Q[0].copy()
    plain = {n.split(":")[-1].replace("_", "").lower(): i for i, n in enumerate(take.names)}
    X, F = np.array([1.0, 0.0, 0.0]), np.array([0.0, -1.0, 0.0])

    def own(joint, v):
        """A direction (frame by frame) in a joint's own axes, where it hardly changes."""
        m = np.mean(qrot(qinv(Q[:, joint]), v / np.maximum(np.linalg.norm(v, axis=1, keepdims=True), 1e-9)), axis=0)
        return m / max(np.linalg.norm(m), 1e-9)

    def axes(a, b):
        b = b - a * float(a @ b)
        b = b / np.linalg.norm(b)
        return np.stack([a, b, np.cross(a, b)], 1)

    def turn(joint, a, b, to_a, to_b):
        """Turn it so its own direction a points along to_a, and b as near to_b as it goes."""
        Q0[joint] = qmat(axes(to_a, to_b) @ axes(a, b).T)

    # The hips and the chest are square to the front and upright.
    sides = {}
    for b, l, r, top in (("hips", j["thigh.L"], j["thigh.R"], j.get("spine", j["chest"])),
                         ("chest", plain.get("leftshoulder", j["upper_arm.L"]), plain.get("rightshoulder", j["upper_arm.R"]), j.get("neck", j["head"]))):
        sides[b] = own(j[b], P[:, l] - P[:, r])
        turn(j[b], sides[b], own(j[b], P[:, top] - P[:, j[b]]), X, UP)
    # The rest of the trunk has its axes laid the same way as they have, if theirs agree. If
    # not, it's as the chest is when the movement begins.
    same = float(sides["hips"] @ sides["chest"]) > 0.9
    for b in ("spine", "neck", "head"):
        if b not in j:
            continue
        on = [k for k, p in enumerate(take.parent) if p == j[b]]
        if same and on:
            turn(j[b], own(j[b], P[:, on[0]] - P[:, j[b]]), sides["chest"], UP, X)
        else:
            Q0[j[b]] = qmul(Q0[j["chest"]], qmul(qinv(Q[0, j["chest"]]), Q[0, j[b]]))
    P0[j["hips"]] = 0.0
    for s, sx in (("L", 1.0), ("R", -1.0)):
        a, e, w = (j[b + "." + s] for b in ARMS)
        # An elbow bends one way, and with the palms down that's forward.
        u, f = P[:, e] - P[:, a], P[:, w] - P[:, e]
        h = np.cross(u, f)
        bend = np.linalg.norm(h, axis=1) / (np.linalg.norm(u, axis=1) * np.linalg.norm(f, axis=1))
        bent = bend > 0.2 if np.any(bend > 0.2) else bend >= np.max(bend)
        for b, v in ((a, u), (e, f)):
            m = np.mean(qrot(qinv(Q[bent, b]), h[bent]), axis=0)
            turn(b, own(b, v), m / np.linalg.norm(m), X * sx, -UP * sx)
        side = {"L": "left", "R": "right"}[s]
        first, last = plain.get(side + "handindex1"), plain.get(side + "handpinky1", plain.get(side + "handring1"))
        thumb = plain.get(side + "handthumb1")
        mid = j.get("hand_end." + s)
        if mid is not None and (first is not None and last is not None or thumb is not None):
            v = P[:, first] - P[:, last] if first is not None and last is not None else P[:, thumb] - P[:, w]
            turn(w, own(w, P[:, mid] - P[:, w]), own(w, v), X * sx, F)
        else:
            Q0[w] = qmul(Q0[e], qmul(qinv(Q[0, e]), Q[0, w]))
        P0[a] = X * sx * 0.2
        P0[e] = P0[a] + X * sx * np.linalg.norm(u[0])
        P0[w] = P0[e] + X * sx * np.linalg.norm(f[0])
        if mid is not None:
            P0[mid] = P0[w] + X * sx * np.linalg.norm(P[0, mid] - P[0, w])
        # A foot is flat where it's lowest and stillest.
        t, k, n, o = (j[b + "." + s] for b in ("thigh", "shin", "foot", "toe"))
        speed = np.linalg.norm(np.gradient(P[:, o], axis=0), axis=1) * take.fps if len(P) > 1 else np.zeros(1)
        i = int(np.argmin(P[:, n, 2] + P[:, o, 2] + 0.1 * speed))
        ahead = qaxis(UP, -heading(P[i, o] - P[i, n]))
        Q0[n] = qmul(ahead, Q[i, n])
        P0[t] = P0[j["hips"]] + qrot(Q0[j["hips"]], own(j["hips"], P[:, t] - P[:, j["hips"]])) * np.linalg.norm(P[0, t] - P[0, j["hips"]])
        long = np.linalg.norm(P[0, k] - P[0, t]), np.linalg.norm(P[0, n] - P[0, k])
        P0[k] = P0[t] - UP * long[0]
        P0[n] = P0[k] - UP * long[1]
        P0[o] = P0[n] + qrot(ahead, P[i, o] - P[i, n])
        if s == "L":
            # (Up off the ground as high as that leg holds them.)
            P0[:, 2] += P[i, n, 2] - P0[n, 2]
    return qrot(qinv(A), P0), qmul(qinv(A), Q0)


def fit(row, folder):
    """The poses of one line of the table, from its capture in `folder`."""
    path = there(folder, row["file"])
    take = read(path, row.get("take"))
    f = Fitted(take, rests(take, row, folder), row.get("mirror", False))
    start, hit, end = row.get("start"), row.get("hit"), row.get("end")
    # (The hand that strikes, in the file.)
    fist = row.get("fist", "L" if f.mirror else "R")
    if start is None or end is None or (hit is None and "at" in row):
        found = times(f, fist)
        start, hit, end = (a if a is not None else b for a, b in zip((start, hit, end), found))
        print(f"MOVE {row['file']}: start={start}, hit={hit}, end={end}, by the way it goes (it's {take.seconds():.2f} s long)")
    j = f.who
    front = row.get("front", "rest")
    if front == "blow":
        # The way the striking hand goes out to it.
        P, _ = f.raw(hit)
        f.face = -heading(P[j["hand." + fist]] - P[j["chest"]])
    elif front == "travel":
        f.face = -heading(f.raw(end)[0][j["hips"]] - f.raw(start)[0][j["hips"]])
    elif front == "body":
        f.face = -f.faces(start)
    f.face += row.get("turn", 0.0)
    long = row.get("long", end - start)
    n = max(2, round(long * FPS))
    if hit is not None:
        when = [smooth_through([0.0, row["at"], long], [start, hit, end], long * i / n) for i in range(n + 1)]
    else:
        when = [start + (end - start) * i / n for i in range(n + 1)]
    poses = [f.pose(t) for t in when]
    if row.get("loop"):
        return rounded(poses)
    # Under them, as it starts: the middle of the two feet.
    mid = (poses[0]["foot"]["L"] + poses[0]["foot"]["R"]) * 0.5 * [1.0, 1.0, 0.0]
    for p in poses:
        p["hips"] = p["hips"] - mid
        for k in ("foot", "toe"):
            for s in "LR":
                p[k][s] = p[k][s] - mid
    return poses


def rounded(poses):
    """A stretch that ends as it began, made to do so to a hair and to go nowhere: the going's
    taken out (p["goes"], the leg lengths a round takes them), and what's left between its
    last pose and its first is spread over all of them."""
    n = len(poses) - 1
    a, z = poses[0], poses[n]
    goes = (z["hips"] - a["hips"]) * [1.0, 1.0, 0.0]
    odd = {k: (z[k] - goes - a[k] if k == "hips" else {s: z[k][s] - a[k][s] - (goes if k != "knee" else 0.0) for s in "LR"}) for k in ("hips", "foot", "toe", "knee")}
    back = {b: qmul(a["q"][b], qinv(z["q"][b])) for b in a["q"]}
    still = np.array([1.0, 0.0, 0.0, 0.0])
    out = []
    for i, p in enumerate(poses):
        u = i / n
        out.append({"hips": p["hips"] - (goes + odd["hips"]) * u, "q": {b: qmul(slerp(still, back[b], u), q) for b, q in p["q"].items()},
                    **{k: {s: p[k][s] - ((goes if k != "knee" else 0.0) + odd[k][s]) * u for s in "LR"} for k in ("foot", "toe", "knee")}})
    # The body over the middle of it.
    mid = np.mean([p["hips"] for p in out[:-1]], axis=0) * [1.0, 1.0, 0.0]
    for i, p in enumerate(out):
        p["hips"] = p["hips"] - mid
        for k in ("foot", "toe"):
            p[k] = {s: p[k][s] - mid for s in "LR"}
        p["goes"] = -goes[1]
    # When each foot's on the ground: it goes back under them as fast as they go forward.
    speed = np.linalg.norm(goes) / n
    slips = {s: [min(np.linalg.norm(((out[(i + 1) % n][k][s] - out[(i - 1) % n][k][s]) / 2.0 + goes / n)[:2]) for k in ("foot", "toe")) for i in range(n)] for s in "LR"}
    down = {s: [x < 0.18 * speed or speed < 1e-3 for x in slips[s]] for s in "LR"}
    for i, p in enumerate(out):
        # (A frame's doubt between two that are down is no step.)
        p["down"] = {s: down[s][i % n] or (down[s][i - 1 if i < n else i - n - 1] and down[s][(i + 1) % n]) for s in "LR"}
    return out


ORDER = list(TRUNK) + [b + "." + s for s in "LR" for b in ARMS + ("foot",)]


def pack(name, row, poses):
    """A clip's poses as they're kept: lengths in leg lengths, turns from rest."""
    out = {"clip": name, "fps": FPS, "from": row.get("credit", ""), "long": round((len(poses) - 1) / FPS, 4),
           "hit": row.get("at"), "hands": row.get("hands", 1), "loop": bool(row.get("loop")), "ours": row.get("ours", ""),
           "turns": ORDER, "frames": []}
    if row.get("loop"):
        out["goes"] = round(float(poses[0]["goes"]), 4)
        out["round"] = round(row["end"] - row["start"], 4)
        out["down"] = {s: "".join("x" if p["down"][s] else "." for p in poses[:-1]) for s in "LR"}
    had = {}
    for p in poses:
        line = [*p["hips"]]
        for s in "LR":
            line += [*p["foot"][s], *p["knee"][s]]
        for b in ORDER:
            q = p["q"][b]
            if b in had and float(np.dot(q, had[b])) < 0.0:
                q = -q
            had[b] = q
            line += [*q]
        out["frames"].append([round(float(x), 4) for x in line])
    return out


def save(name, row, folder):
    poses = fit(row, folder)
    os.makedirs(MOVES, exist_ok=True)
    path = os.path.join(MOVES, name + ".json")
    d = pack(name, row, poses)
    frames = d.pop("frames")
    with open(path, "w") as f:
        # One pose to a line, so a change to a clip can be read as one.
        head = json.dumps(d)
        f.write(head[:-1] + ', "frames": [\n' + ",\n".join(json.dumps(x, separators=(",", ":")) for x in frames) + "\n]}\n")
    if d["loop"]:
        print(f"MOVE {name}: once round in {d['round']:.2f} s, {d['goes']:.2f} leg lengths on, from {row['file']}; on the ground: left {d['down']['L']}, right {d['down']['R']}")
        return d
    on = -(poses[-1]["hips"][1] - poses[0]["hips"][1])
    print(f"MOVE {name}: {len(frames)} poses from {row['file']}; it takes them {on:.2f} leg lengths on")
    return d


class Move:
    """A clip's poses, as they're kept in moves/."""

    def __init__(self, name):
        with open(os.path.join(MOVES, name + ".json")) as f:
            d = json.load(f)
        self.name, self.long, self.hit, self.hands = name, d["long"], d["hit"], d["hands"]
        self.loop, self.ours, self.credit = d["loop"], d["ours"], d["from"]
        self.goes, self.round, self.down = d.get("goes", 0.0), d.get("round", d["long"]), d.get("down", {})
        self.turns = d["turns"]
        self.frames = np.array(d["frames"])

    def at(self, t):
        """The pose `t` seconds in."""
        f = min(max(t * FPS, 0.0), len(self.frames) - 1.0)
        i = min(int(f), max(0, len(self.frames) - 2))
        u = f - i
        a, b = self.frames[i], self.frames[min(i + 1, len(self.frames) - 1)]
        line = a * (1.0 - u) + b * u
        q = {}
        for k, n in enumerate(self.turns):
            c = 15 + 4 * k
            q[n] = slerp(a[c:c + 4], b[c:c + 4], u)
        return {"hips": line[0:3], "foot": {"L": line[3:6], "R": line[9:12]}, "knee": {"L": line[6:9], "R": line[12:15]}, "q": q}


def has(name):
    return os.path.exists(os.path.join(MOVES, name + ".json"))


def put(b, p, feet=None, aside=(0.0, 0.0)):
    """Stand a body (animate.Body) in a pose: the hips and the trunk as they were captured,
    and the feet on the ground where they were, by the leg solver. `feet`: where the feet
    go instead, {side: (x, y, z, pitch, yaw)} in metres and degrees. `aside`: the whole of it
    set over by (x, y) metres. Returns how far a leg falls short of its foot."""
    from mathutils import Quaternion, Vector
    import animate as A
    L = b.leg_len
    sk = b.sk
    sk.place_root(b.hips0 + Vector(p["hips"]) * L + Vector((*aside, 0.0)), Quaternion(p["q"]["hips"]))
    for n in ("spine", "chest", "neck", "head"):
        sk.set_world(n, Quaternion(p["q"][n]))
    over = -1.0
    for s in "LR":
        if feet is not None:
            x, y, z, pitch, yaw = feet[s]
            a, q = b.foot_pose(s, "ball" if pitch > 0.0 else "heel" if pitch < 0.0 else "flat", pitch, yaw=yaw)
            over = max(over, b.leg(s, a + Vector((x, y, z)), q, Vector(p["knee"][s])))
        else:
            x, y, z = p["foot"][s] * L
            q = Quaternion(p["q"]["foot." + s])
            a = Vector((x + aside[0], y + aside[1], max(z + b.ankle0[s].z, lowest(b, s, q))))
            over = max(over, b.leg(s, a, q, Vector(p["knee"][s])))
    return over


class Round:
    """A captured walk or run under a body, in one place, for the game to take along: t 0 to
    1, the left foot landing at 0. Whatever's on the ground goes back at exactly the clip's
    own speed, so that no foot slides."""

    def __init__(self, b, name, speed=None, period=None, drop=0.0, lean=0.0):
        """`speed` (m/s) and `period` (s): the game's, if not the capture's own. The strides
        are drawn out or in to suit. `drop`: the hips that much lower (leg lengths); `lean`:
        that much further forward (degrees)."""
        from mathutils import Quaternion, Vector
        self.b, self.m = b, Move(name)
        m, L = self.m, b.leg_len
        n = self.n = len(m.frames) - 1
        self.period = period or m.round
        self.speed = speed or m.goes * L / self.period
        self.drop, self.lean = drop, lean
        far = self.speed * self.period / (m.goes * L)
        step = self.speed * self.period / n
        poses = [m.at(i / FPS) for i in range(n)]
        self.feet = {}
        for s in "LR":
            q = [Quaternion(p["q"]["foot." + s]) for p in poses]
            at = [Vector((p["foot"][s][0] * L, p["foot"][s][1] * L * far, 0.0)) for p in poses]
            low = [lowest(b, s, x) for x in q]
            up = [max(0.0, p["foot"][s][2] * L + b.ankle0[s].z - z) for p, z in zip(poses, low)]
            on = [c == "x" for c in m.down[s]]
            # How far each is from where it'd be if what's on the ground stayed there.
            off = [None] * n
            first = next(i for i in range(n) if on[i] and not on[i - 1])
            i, had = first, Vector()
            while on[i % n] and i < first + n:
                j = i % n
                if i > first:
                    k = (i - 1) % n
                    ends = [e - b.ankle0[s] for e in (b.heel0[s], b.ball0[s])]
                    foot = min(ends, key=lambda e: (q[j] @ e).z + (q[k] @ e).z)
                    went = at[j] + q[j] @ foot - at[k] - q[k] @ foot
                    had = had + Vector((-went.x, step - went.y, 0.0))
                off[j] = had.copy()
                i += 1
            last = i - 1
            mid = sum((o for o in off if o is not None), Vector()) / (last - first + 1)
            off = [None if o is None else o - mid for o in off]
            a, z = off[last % n], off[first]
            gap = first + n - last
            for i in range(last + 1, first + n):
                u = (i - last) / gap
                off[i % n] = a.lerp(z, u * u * (3.0 - 2.0 * u))
            # Off the ground they clear it, and on it they're on it.
            self.feet[s] = [(at[i] + off[i] + Vector((0.0, 0.0, low[i] + (0.0 if on[i] else up[i]))), q[i]) for i in range(n)]

    def pose(self, t):
        """The hips, the trunk and the legs, `t` of the way round. Returns how far a leg falls
        short of its foot."""
        from mathutils import Quaternion, Vector
        b, n = self.b, self.n
        f = (t % 1.0) * n
        i = int(f) % n
        u = f - int(f)
        p = self.m.at(f / FPS)
        lean = Quaternion((1.0, 0.0, 0.0), math.radians(self.lean))
        h = Vector(p["hips"]) * b.leg_len
        b.sk.place_root(b.hips0 + h + Vector((0.0, 0.0, -self.drop * b.leg_len)), lean @ Quaternion(p["q"]["hips"]))
        for x in ("spine", "chest", "neck", "head"):
            b.sk.set_world(x, lean @ Quaternion(p["q"][x]))
        over = -1.0
        for s in "LR":
            (a0, q0), (a1, q1) = self.feet[s][i], self.feet[s][(i + 1) % n]
            over = max(over, b.leg(s, a0.lerp(a1, u), q0.slerp(q1, u), Vector(p["knee"][s])))
        return over


def standing(b):
    """Standing square, feet together, looking ahead: a pose like any other."""
    none = np.array([1.0, 0.0, 0.0, 0.0])
    zero = np.zeros(3)
    return {"hips": np.array([0.0, 0.0, -0.016]), "q": {n: none for n in ORDER}, "foot": {"L": zero, "R": zero},
            "knee": {"L": np.array([0.12, -1.0, 0.0]), "R": np.array([-0.12, -1.0, 0.0])}}


def toward(a, b, u):
    """A pose part of the way from one to another (0 to 1)."""
    if u <= 0.0:
        return a
    return {"hips": a["hips"] * (1 - u) + b["hips"] * u, "q": {n: slerp(a["q"][n], b["q"][n], u) for n in a["q"]},
            **{k: {s: a[k][s] * (1 - u) + b[k][s] * u for s in "LR"} for k in ("foot", "knee")}}


def lowest(b, s, q):
    """How high the ankle must be for no part of the foot to be in the ground."""
    from mathutils import Vector
    return max(-(q @ (Vector(c) - b.ankle0[s])).z for c in (b.heel0[s], b.ball0[s]))


def arm(b, p, s):
    """An arm as it was captured."""
    from mathutils import Quaternion
    for n in ARMS:
        b.sk.set_world(n + "." + s, Quaternion(p["q"][n + "." + s]))


# ---------------------------------------------------------------- from the command line

def rows(name, folder):
    """The line of the table to use: the first whose capture is there."""
    return next((r for r in CLIPS[name] if there(folder, r["file"])), None)


def main(argv):
    folder, only = argv[0], argv[1:]
    for name in only or CLIPS:
        r = rows(name, folder)
        if r is None:
            print(f"MOVE {name}: none of its captures is in that folder ({', '.join(x['file'] for x in CLIPS[name])}): left as it was")
            continue
        save(name, r, folder)


if __name__ == "__main__":
    main(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:])
