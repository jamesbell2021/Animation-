"""The keepers' animation clips. animate.py's build() calls keeper_set() for the four
keepers; the solver, the gaits and what the keepers share with the drowned (staggers,
flinches, get-ups) are animate.py's.

Everything is in place: the game moves the body. The locomotion clips are one-second
cycles in step (the left heel strikes at 0, the right at half way), so the game can blend
between them; each one's real period and speed go in the .anims.json:

- walk, run, sprint: forwards.
- run_back, strafe_l, strafe_r: the twin-stick fight's moves, for a keeper who faces where
  they aim and goes another way. The trunk is held steady over the legs.

The fight's one-off clips:

- fire: a long gun's kick, on the upper body. It starts and ends in the aiming pose
  ("aim", a held loop of the same pose), so shot can follow shot.
- swing, swing2, swing3: a forehand slash, the backhand that returns it, and a heavier
  overhead finisher. Each says when its blow lands ("hit").
- roll: a forward dodge roll, the whole body, ending crouched on the feet.
- kick: a front kick to the chest, the whole body; "hit" is when the boot lands.
- die_back, die_front: collapses that end lying still (the last frame is held). They end
  where getup_back and getup_front begin, give or take where the body lies.
"""

import math

from mathutils import Quaternion, Vector

import animate as A
from animate import FWD, SIDES, X, Y, Z, body_q, ease, keyed, lerp

CYCLE_FRAMES = A.CYCLE_FRAMES
# The speeds the game moves keepers at (m/s): the run's and the sprint's strides are set
# so that the clips' own speeds come out close to these on every keeper.
RUN_SPEED = 4.5
SPRINT_SPEED = 6.5
# Backing away and side-stepping in the fast game, where keepers move at about 6 m/s.
BACK_SPEED = 5.0
STRAFE_SPEED = 5.5


def scale_of(b):
    """The keys below were set out on a body whose shoulders are 1.31 m up."""
    return b.shoulder0["R"].z / 1.31


# ---------------------------------------------------------------- carrying

def carry(b, t=0.0, swing=0.0, sway=0.0):
    """The keeper's hands: the boathook in the right, carried pointing forward and up;
    the lantern hanging from the left, a little forward of the hip."""
    b.arm_swing("R", 10.0 - 8.0 * swing, 3.0, 52.0 + 6.0 * swing, twist=8.0)
    b.tool("R", body_q(-16.0 - 4.0 * swing, 0.0, 6.0) @ FWD)
    b.arm_swing("L", 6.0 + 9.0 * swing, 5.0, 28.0 + 8.0 * swing, twist=6.0)
    # The lantern hangs plumb, swinging a little behind the arm.
    b.hand_world("L", body_q(sway, 0.0, 0.0))


def idle(b):
    """Standing: the weight shifts from foot to foot, the chest breathes, the head looks
    about. 4 s loop."""
    def pose(t):
        w = math.sin(2 * math.pi * t)
        w2 = math.sin(4 * math.pi * t + 0.6)
        breath = math.sin(2 * math.pi * t * 2.0)
        b.hips((0.014 * w, 0.0, -0.014 - 0.004 * w2), pitch=2.0, roll=-1.8 * w, yaw=2.0 * w)
        over = b.stand_feet(0.012)
        b.trunk(spine=(1.0 + 0.6 * breath, 1.2 * w, -1.0 * w), chest=(-0.5 - 1.4 * breath, 0.8 * w, -1.0 * w))
        carry(b, t, 0.08 * breath, 2.0 * w)
        b.look(4.0 + 2.0 * w2, 0.0, 8.0 * math.sin(2 * math.pi * t + 1.0), amount=0.85)
        return over
    return pose


def cycle(b, g, arms=1.0, chest_twist=6.0, head_pitch=4.0, run=False):
    """Walking or running forwards on a gait: the arms swing against the legs, the chest
    twists against the hips, the head stays level."""
    def pose(t):
        pos, lean, roll, yaw = g.pelvis(t)
        b.hips(pos, pitch=lean, roll=roll, yaw=yaw)
        over = g.legs(t)
        a = A.arm_phase(t)
        # The arms are a touch late on the legs, as a loose arm is.
        late = A.arm_phase(t - 0.04)
        tw = chest_twist * math.cos(2 * math.pi * t)
        b.trunk(spine=(lean * 0.3, -roll * 0.5, tw * 0.5), chest=(lean * 0.2, -roll * 0.4, tw * 0.6))
        if run:
            # Arms bent and pumping; the hook carried higher across the body.
            b.arm_swing("R", 18.0 - 32.0 * late * arms, 3.0, 88.0 + 10.0 * a, twist=10.0)
            b.tool("R", body_q(-30.0 + 8.0 * a, 0.0, 12.0) @ FWD)
            b.arm_swing("L", 10.0 + 30.0 * late * arms, 4.0, 70.0 + 15.0 * a, twist=8.0)
            b.hand_world("L", body_q(-12.0 * a, 0.0, 0.0))
        else:
            carry(b, t, late * arms, -7.0 * math.sin(2 * math.pi * t))
        b.look(head_pitch, 0.0, 0.0, amount=0.9)
        return over
    return pose


# ---------------------------------------------------------------- moving while aiming

class Shuffle:
    """A cycle that goes any way but forwards: backwards or to a side, the trunk square to
    where the keeper faces. t 0..1, the left foot lands at 0 and the right at 0.5, as in
    animate.Gait, so these blend in step with the run. `way` is the way it travels in the
    keeper's own space (+Y is behind them, +X their left)."""

    def __init__(self, body, way, period, stance, step, drop, bob, lift, lean=4.0, apart=0.3):
        self.b = body
        L = body.leg_len
        self.way = Vector(way).normalized()
        self.period, self.stance = period, stance
        self.travel = step * L
        self.speed = self.travel / (period * stance)
        self.drop, self.bob, self.lift = drop * L, bob * L, lift * L
        self.lean = lean
        # Sideways the feet never cross: the leading foot works out to its side and the
        # trailing foot out to the other (`apart`, as a share of the step).
        self.side = self.way.x
        self.apart = apart * self.travel * abs(self.side)

    def centre(self, s):
        sx = 1.0 if s == "L" else -1.0
        return Vector((sx * self.apart, 0.0, 0.0))

    def foot(self, s, t):
        """The ankle and the foot's turn at t (0 = this foot landing)."""
        b = self.b
        sx = 1.0 if s == "L" else -1.0
        on = self.centre(s) + self.way * (self.travel * 0.5)
        off = self.centre(s) - self.way * (self.travel * 0.5)
        back = max(0.0, self.way.y)
        if t < self.stance:
            u = t / self.stance
            at = on.lerp(off, u)
            # Going backwards the toe lands first and the heel leaves last.
            if back > 0.5:
                if u < 0.25:
                    return b.foot_pose(s, "ball", 16.0 * (1.0 - ease(u / 0.25)), yaw=sx * 6.0, at=at)
                if u > 0.75:
                    return b.foot_pose(s, "heel", -8.0 * ease((u - 0.75) / 0.25), yaw=sx * 6.0, at=at)
                return b.foot_pose(s, "flat", 0.0, yaw=sx * 6.0, at=at)
            # Sideways it lands on the inside edge and pushes off the ball.
            if u > 0.6:
                return b.foot_pose(s, "ball", 14.0 * ease((u - 0.6) / 0.4), yaw=sx * 8.0, at=at)
            return b.foot_pose(s, "flat", 0.0, yaw=sx * 8.0, at=at)
        u = (t - self.stance) / (1.0 - self.stance)
        a0, _ = self.foot(s, self.stance - 1e-6)
        a1, _ = self.foot(s, 0.0)
        w = ease(u) * 0.7 + u * 0.3
        a = a0.lerp(a1, w)
        a.z += self.lift * math.sin(math.pi * u) ** 0.8
        if back > 0.5:
            # Heel up as it leaves, toes reaching down behind for the ground.
            pitch = lerp(-8.0, 16.0, ease(u)) + 10.0 * math.sin(math.pi * u)
        else:
            pitch = 14.0 * (1.0 - ease(min(1.0, u * 1.5)))
        return a, body_q(pitch, 0.0, sx * (6.0 if back > 0.5 else 8.0))

    def pose(self, t, upper):
        b = self.b
        mid = self.stance / 2.0
        # Down as each foot takes the weight, up between: twice a cycle.
        # A short contact and a flight between, like the run: lowest under the weight.
        z = -self.drop - self.bob * math.cos(4 * math.pi * (t - mid))
        lead = math.cos(2 * math.pi * (t - mid))     # +1 with the left foot under the weight
        back = self.way.y
        b.hips((-0.012 * lead * (1.0 - abs(self.side)) + 0.02 * self.side, -0.015 * back, z),
               pitch=self.lean * (1.0 - 1.6 * max(0.0, back)), roll=-2.5 * lead * (1.0 - abs(self.side)) - 5.0 * self.side,
               yaw=4.0 * lead * back)
        over = -1.0
        for s, ph in (("L", 0.0), ("R", 0.5)):
            a, q = self.foot(s, (t + 1.0 - ph) % 1.0)
            sx = 1.0 if s == "L" else -1.0
            over = max(over, b.leg(s, a, q, pole=b.sk.W["hips"] @ Vector((sx * 0.16 + 0.25 * self.side, -1.0, 0.0))))
        # The trunk comes back upright over the leaning hips, and the head level.
        b.trunk(spine=(2.0, 2.5 * self.side + 1.0 * lead * (1.0 - abs(self.side)), -2.0 * lead * back),
                chest=(2.0, 2.5 * self.side, -2.0 * lead * back))
        upper(t, math.cos(4 * math.pi * (t - mid)))
        b.look(3.0, 0.0, 0.0, amount=0.92)
        return over


def shuffle_cycle(b, g):
    def upper(t, bounce):
        # Both hands held in and steady, ready: they bounce with the steps, no more.
        b.arm_swing("R", 14.0 + 3.0 * bounce, 4.0, 74.0 + 4.0 * bounce, twist=10.0)
        b.tool("R", body_q(-22.0 + 2.0 * bounce, 0.0, 10.0) @ FWD)
        b.arm_swing("L", 10.0 - 2.0 * bounce, 6.0, 48.0 + 4.0 * bounce, twist=8.0)
        b.hand_world("L", body_q(3.0 * bounce, 0.0, 0.0))

    def pose(t):
        return g.pose(t, upper)
    return pose


# ---------------------------------------------------------------- arm-led actions

def keyed_upper(b, keys, seconds, legs=None, two_hands=False, overhead=False):
    """Arm-led actions on a standing body: the right hand to a wrist point (scaled to the
    body), the tool along a direction, the trunk turning into it. Keys: lean, twist, wrist,
    dir, lf (how far the left arm goes out for balance), and optionally sink (the knees
    give) and step (the hips go forward into the blow). `overhead`: the tool goes over the
    shoulder (Body.tool)."""
    scale = scale_of(b)

    def pose(t):
        k = keyed(keys, t * seconds)
        lf = k.get("lf", 0.0)
        sink = k.get("sink", lf)
        b.hips((0.0, -0.05 * k.get("step", 0.0) + 0.01 * lf, -0.035 * sink), pitch=k["lean"] * 0.3, yaw=k["twist"] * 0.3)
        over = b.stand_feet(0.03) if legs is None else legs(t)
        b.trunk(spine=(k["lean"] * 0.4, 0.0, k["twist"] * 0.33), chest=(k["lean"] * 0.3, 0.0, k["twist"] * 0.37))
        w = Vector(k["wrist"]) * scale
        b.arm_to("R", w, pole=b.sk.W["chest"] @ Vector((-0.8, 0.6, -0.3)))
        b.tool("R", Vector(k["dir"]), overhead=overhead)
        # The lantern arm goes out for balance as the blow comes round.
        b.arm_swing("L", 10.0 + 10.0 * lf, 14.0 + 16.0 * lf, 35.0 + 20.0 * lf)
        b.hand_world("L", body_q(-6.0 * lf, 0.0, 0.0))
        b.look(6.0, 0.0, -k["twist"] * 0.45, amount=0.7)
        return over
    return pose


CARRY_KEY = {"lean": 2.0, "twist": 0.0, "wrist": (-0.27, -0.16, 0.95), "dir": (-0.2, -0.85, 0.5), "lf": 0.0, "step": 0.0}

# How long the blows are, and when each lands.
SWING_TIME, SWING_HIT = 0.36, 0.12
SWING3_TIME, SWING3_HIT = 0.5, 0.2


def swing(b):
    """The boathook, forehand: a short wind-up to the right and it whips across in front,
    right to left, at chest height. The blow lands at SWING_HIT; the rest is the follow-
    through and the hook coming back to the carry."""
    keys = [
        (0.00, dict(CARRY_KEY)),
        (0.05, {"lean": 0.0, "twist": -30.0, "wrist": (-0.42, -0.02, 1.22), "dir": (-0.75, 0.2, 0.62), "lf": 0.4, "step": 0.2}),
        (SWING_HIT, {"lean": 10.0, "twist": 22.0, "wrist": (-0.1, -0.5, 1.1), "dir": (0.3, -0.95, -0.05), "lf": 1.0, "step": 1.0}),
        (0.2, {"lean": 12.0, "twist": 40.0, "wrist": (0.2, -0.38, 1.0), "dir": (0.9, -0.4, -0.15), "lf": 0.8, "step": 0.8}),
        (SWING_TIME, dict(CARRY_KEY)),
    ]
    return keyed_upper(b, keys, SWING_TIME)


def swing2(b):
    """The backhand that answers it: drawn across to the left hip and whipped back left to
    right. Same length, the blow at the same moment, so the two chain."""
    keys = [
        (0.00, dict(CARRY_KEY)),
        (0.05, {"lean": 6.0, "twist": 34.0, "wrist": (0.2, -0.3, 1.02), "dir": (0.85, -0.45, 0.25), "lf": 0.5, "step": 0.2}),
        (SWING_HIT, {"lean": 8.0, "twist": -14.0, "wrist": (-0.22, -0.52, 1.12), "dir": (-0.35, -0.93, 0.05), "lf": 1.0, "step": 1.0}),
        (0.2, {"lean": 4.0, "twist": -36.0, "wrist": (-0.48, -0.2, 1.16), "dir": (-0.92, -0.3, 0.25), "lf": 0.7, "step": 0.7}),
        (SWING_TIME, dict(CARRY_KEY)),
    ]
    return keyed_upper(b, keys, SWING_TIME)


def swing3(b):
    """The finisher: the hook heaved up over the right shoulder, the body rearing back,
    and brought down hard in front, the knees giving under it; a held beat at the bottom
    and back to the carry. The blow lands at SWING3_HIT."""
    keys = [
        (0.00, dict(CARRY_KEY, sink=0.0)),
        (0.1, {"lean": -12.0, "twist": -18.0, "wrist": (-0.3, 0.08, 1.56), "dir": (-0.2, 0.55, 0.81), "lf": 0.6, "step": -0.3, "sink": -0.2}),
        (0.15, {"lean": -4.0, "twist": -6.0, "wrist": (-0.24, -0.2, 1.62), "dir": (-0.1, -0.3, 0.95), "lf": 0.9, "step": 0.4, "sink": 0.2}),
        (SWING3_HIT, {"lean": 24.0, "twist": 12.0, "wrist": (-0.12, -0.56, 0.98), "dir": (0.1, -0.9, -0.42), "lf": 1.0, "step": 1.2, "sink": 2.2}),
        (0.3, {"lean": 27.0, "twist": 14.0, "wrist": (-0.1, -0.54, 0.9), "dir": (0.1, -0.84, -0.54), "lf": 0.9, "step": 1.1, "sink": 2.4}),
        (SWING3_TIME, dict(CARRY_KEY, sink=0.0)),
    ]
    return keyed_upper(b, keys, SWING3_TIME, overhead=True)


def flare(b):
    """Firing the flare gun: the right arm up and out toward the target, a kick of
    recoil, and down. 0.6 s."""
    keys = [
        (0.00, dict(CARRY_KEY)),
        (0.14, {"lean": -6.0, "twist": -8.0, "wrist": (-0.2, -0.55, 1.55), "dir": (-0.1, -0.7, 0.7), "lf": 0.4}),
        (0.20, {"lean": -9.0, "twist": -10.0, "wrist": (-0.22, -0.45, 1.68), "dir": (-0.1, -0.5, 0.86), "lf": 0.5}),
        (0.38, {"lean": -6.0, "twist": -8.0, "wrist": (-0.2, -0.55, 1.55), "dir": (-0.1, -0.7, 0.7), "lf": 0.4}),
        (0.60, dict(CARRY_KEY)),
    ]
    return keyed_upper(b, keys, 0.6)


def throw(b):
    """Hurling the boathook up like a harpoon: drawn back over the shoulder, the body
    leaning away, then thrown up and forward. It leaves the hand at THROW_RELEASE."""
    keys = [
        (0.00, dict(CARRY_KEY)),
        (0.22, {"lean": -12.0, "twist": -32.0, "wrist": (-0.3, 0.22, 1.5), "dir": (0.0, -0.45, 0.89), "lf": 0.6}),
        (0.32, {"lean": 4.0, "twist": 8.0, "wrist": (-0.18, -0.4, 1.68), "dir": (0.0, -0.45, 0.89), "lf": 1.0, "step": 0.8}),
        (0.45, {"lean": 14.0, "twist": 24.0, "wrist": (-0.04, -0.45, 1.15), "dir": (0.1, -0.9, -0.1), "lf": 0.8, "step": 1.0}),
        (0.80, dict(CARRY_KEY)),
    ]
    return keyed_upper(b, keys, 0.8)


def hit_arms(b, a):
    carry(b, 0.0, 0.0, 0.0)
    b.sk.turn("upper_arm.R", -14.0 * a, -8.0 * a, 0.0)
    b.sk.turn("upper_arm.L", -18.0 * a, 10.0 * a, 0.0)


# ---------------------------------------------------------------- the long gun

FIRE_TIME = 0.18


def gun_pose(b, kick=0.0, breath=0.0):
    """Both hands on a long gun, the body turned side-on behind it, the butt tucked in
    under the right arm and the left hand out along the fore-end. `kick` 0..1 is the
    recoil: the gun driven back and its muzzle up, the right shoulder going with it."""
    b.hips((0.0, 0.012 * kick, -0.035 - 0.006 * kick), pitch=4.0 - 4.0 * kick, yaw=-12.0)
    over = -1.0
    for s, sx in SIDES:
        # The left foot forward, the right back and turned out.
        a, q = b.foot_pose(s, "flat", 0.0, yaw=sx * 8.0 - 10.0, at=Vector((sx * 0.035, -0.08 * sx, 0.0)))
        over = max(over, b.leg(s, a, q))
    b.trunk(spine=(3.0 - 3.0 * kick + 0.5 * breath, 0.0, -9.0 - 1.5 * kick), chest=(3.0 - 4.0 * kick - breath, 0.0, -11.0 - 2.5 * kick))
    muzzle = body_q(-6.0 * kick, 0.0, 0.0) @ FWD
    # The game's guns have the butt 0.39 m behind the hand and the fore-end ahead of it.
    grip = b.shoulder("R") + Vector((0.035, -0.2 + 0.045 * kick, -0.2 + 0.012 * kick))
    over = max(over, b.arm_to("R", grip, pole=b.sk.W["chest"] @ Vector((-0.7, 1.0, -0.2))))
    b.tool("R", muzzle)
    fore = grip + muzzle * 0.2 + Vector((0.03, 0.0, -0.035))
    over = max(over, b.arm_to("L", fore, pole=b.sk.W["chest"] @ Vector((0.7, 0.2, -0.8))))
    # The left palm up under the gun, fingers across it.
    b.sk.set_world("hand.L", Quaternion(Y, A.rad(-80.0)) @ Quaternion(X, A.rad(-80.0)))
    b.look(6.0 - 3.0 * kick, -3.0, 0.0, amount=0.85)
    return over


def aim(b):
    """The long gun held on aim: a 2 s loop, breathing."""
    def pose(t):
        return gun_pose(b, 0.0, math.sin(2 * math.pi * t))
    return pose


def fire(b):
    """One shot: from the aim the gun kicks back and up at once, and settles. FIRE_TIME."""
    keys = [(0.0, {"k": 0.0}), (0.03, {"k": 1.0}), (0.075, {"k": 0.6}), (0.13, {"k": 0.15}), (FIRE_TIME, {"k": 0.0})]

    def pose(t):
        return gun_pose(b, max(0.0, keyed(keys, t * FIRE_TIME)["k"]))
    return pose


# ---------------------------------------------------------------- work

def hammer(b):
    """One hammer blow (the game loops it): raised high over the right shoulder, brought
    down hard to land at 65% of the cycle, a small rebound. The keeper stands square to
    the work, knees bent, the left hand steadying it."""
    scale = scale_of(b)
    # `d`: how far down from level the hammer points (- up, and over past 90). It came down
    # through half a circle in the one frame.
    keys = [
        (0.00, {"w": (-0.2, -0.4, 0.9), "d": 53.0, "lean": 16.0}),
        (0.28, {"w": (-0.25, -0.2, 1.32), "d": -95.0, "lean": 6.0}),
        (0.40, {"w": (-0.24, -0.12, 1.42), "d": -122.0, "lean": 4.0}),
        (0.65, {"w": (-0.18, -0.5, 0.82), "d": 56.0, "lean": 20.0}),
        (0.78, {"w": (-0.19, -0.47, 0.86), "d": 42.0, "lean": 18.0}),
        (1.00, {"w": (-0.2, -0.4, 0.9), "d": 53.0, "lean": 16.0}),
    ]

    def pose(t):
        k = keyed(keys, t)
        b.hips((0.0, 0.03, -0.09), pitch=k["lean"] * 0.4)
        over = 0.0
        for s, sx in SIDES:
            a, q = b.foot_pose(s, "flat", 0.0, yaw=sx * 10.0, at=Vector((sx * 0.06, (-0.08 if s == "L" else 0.1), 0.0)))
            over = max(over, b.leg(s, a, q))
        b.trunk(spine=(k["lean"] * 0.4, 0.0, -4.0), chest=(k["lean"] * 0.3, 0.0, -4.0))
        w = Vector(k["w"]) * scale
        b.arm_to("R", w, pole=b.sk.W["chest"] @ Vector((-0.8, 0.4, -0.4)))
        b.tool("R", body_q(k["d"], 0.0, 5.0) @ FWD, overhead=True)
        b.arm_to("L", Vector((0.18, -0.48, 0.92)) * scale, pole=b.sk.W["chest"] @ Vector((0.9, 0.3, -0.4)))
        b.hand_turn("L", 30.0, 0.0, 0.0)
        b.look(30.0, 0.0, 0.0, amount=0.8)
        return over
    return pose


def pour(b):
    """The oil can: lifted to the lamp's filler at chest height, tipped, held while it
    glugs, and lowered. 0.9 s (the game's POUR_TIME), then held."""
    scale = scale_of(b)
    keys = [
        (0.00, {"w": (-0.24, -0.2, 0.9), "tip": 0.0, "lean": 3.0}),
        (0.25, {"w": (-0.12, -0.45, 1.18), "tip": 10.0, "lean": 8.0}),
        (0.45, {"w": (-0.06, -0.5, 1.2), "tip": 70.0, "lean": 10.0}),
        (0.85, {"w": (-0.05, -0.5, 1.19), "tip": 80.0, "lean": 10.0}),
        (1.00, {"w": (-0.06, -0.5, 1.2), "tip": 75.0, "lean": 10.0}),
    ]

    def pose(t):
        k = keyed(keys, t * 0.9)
        b.hips((0.0, 0.0, -0.02), pitch=k["lean"] * 0.3)
        over = b.stand_feet(0.03)
        b.trunk(spine=(k["lean"] * 0.4, 0.0, 6.0), chest=(k["lean"] * 0.3, 0.0, 6.0))
        b.arm_to("R", Vector(k["w"]) * scale, pole=b.sk.W["chest"] @ Vector((-0.9, 0.3, -0.3)))
        b.tool("R", body_q(0.0, 0.0, 10.0) @ FWD, up=body_q(0.0, -k["tip"], 0.0) @ Z)
        # The left hand comes under the can to steady it.
        b.arm_to("L", Vector((0.0, -0.42, 1.08)) * scale, pole=b.sk.W["chest"] @ Vector((0.9, 0.3, -0.4)))
        b.hand_turn("L", -40.0, 0.0, -30.0)
        b.look(14.0, 0.0, -6.0, amount=0.8)
        return over
    return pose


def climb(b):
    """Up a ladder in front: hands on the rails, feet on the rungs, the right hand and
    left foot climbing together and then the other pair. In place: one cycle lifts the
    keeper two rungs (CLIMB_RISE), so the game plays it at climb speed / that."""
    rung = 0.3
    rise = 2 * rung
    L = b.leg_len
    lad = -0.34   # the ladder's face, in front of the hips (y)
    sh = b.shoulder0
    # The rung a foot stands on at the middle of its stride: low enough that the leg is
    # nearly straight at the bottom, and the knee comes up level with the hip at the top.
    foot_z = b.ankle0["L"].z + 0.36 * L

    def limb_path(t, phase, base_z, x, reach):
        """A hand or foot: on a rung going down at climb speed for 70% of the cycle, then
        lifted to the rung two above."""
        u = (t - phase) % 1.0
        if u < 0.7:
            z = base_z + rise * 0.5 - rise * (u / 0.7)
            return Vector((x, lad, z)), True
        v = (u - 0.7) / 0.3
        z = lerp(base_z - rise * 0.5, base_z + rise * 0.5, ease(v))
        return Vector((x, lad + reach * math.sin(math.pi * v), z)), False

    def pose(t):
        bobz = 0.02 * math.cos(4 * math.pi * t)
        b.hips((0.0, 0.04, -0.02 + bobz), pitch=8.0, roll=3.0 * math.sin(2 * math.pi * t))
        over = 0.0
        for s, sx, ph in (("L", 1.0, 0.5), ("R", -1.0, 0.0)):
            hand, _ = limb_path(t, ph, sh[s].z - 0.05, sh[s].x * 0.9, 0.1)
            over = max(over, b.arm_to(s, hand, pole=b.sk.W["chest"] @ Vector((sx * 1.0, 0.4, -0.6))))
            b.hand_turn(s, -50.0, 0.0, 0.0)
        for s, sx, ph in (("L", 1.0, 0.0), ("R", -1.0, 0.5)):
            p, planted = limb_path(t, ph, foot_z, sx * 0.1, 0.14)
            p.y = lad + 0.12 + (0.0 if planted else p.y - lad)
            q = body_q(0.0 if planted else -15.0, 0.0, sx * 8.0)
            over = max(over, b.leg(s, p, q, pole=b.sk.W["hips"] @ Vector((sx * 0.3, -1.0, 0.3))))
        b.trunk(spine=(4.0, 0.0, 0.0), chest=(2.0, 0.0, 0.0))
        b.look(-12.0, 0.0, 0.0, amount=0.7)
        return over
    return pose, rise


def kneel_work(b):
    """Down on the left knee beside a fallen keeper, both hands on them, pressing and
    shaking: a 0.8 s loop (holding interact to revive)."""
    scale = scale_of(b)
    reach = b.leg_len / 0.7

    def pose(t):
        push = 0.5 - 0.5 * math.cos(2 * math.pi * t)
        hz = b.hip_z
        b.hips((0.0, 0.08, -(hz * 0.48) - 0.02 * push), pitch=27.0 + 6.0 * push)
        over = 0.0
        # Left knee down: shin flat on the ground behind; right foot planted forward.
        ak, qk = b.foot_pose("L", "flat", 55.0, at=Vector((0.03, 0.42 * reach, 0.06)))
        over = max(over, b.leg("L", ak, qk, pole=b.sk.W["hips"] @ Vector((0.1, -1.0, -0.4))))
        af, qf = b.foot_pose("R", "flat", 0.0, yaw=-8.0, at=Vector((-0.05, -0.22 * reach, 0.0)))
        over = max(over, b.leg("R", af, qf))
        b.trunk(spine=(14.0 + 4.0 * push, 0.0, 0.0), chest=(10.0 + 4.0 * push, 0.0, 0.0))
        for s, sx in SIDES:
            w = Vector((sx * 0.1, -0.42, 0.36 - 0.05 * push)) * scale
            over = max(over, b.arm_to(s, w, pole=b.sk.W["chest"] @ Vector((sx * 1.0, 0.3, 0.0))))
            b.hand_turn(s, 40.0, 0.0, 0.0)
        b.look(45.0, 0.0, 0.0, amount=0.8)
        return over
    return pose


# ---------------------------------------------------------------- the dodge roll

ROLL_TIME = 0.5
# How far clear of the ground each joint's skin is: the roll rests the lowest of them on it.
ROLL_PADS = (("hips", 0.12), ("spine", 0.13), ("chest", 0.13), ("neck", 0.1), ("head", 0.1),
             ("upper_arm.L", 0.07), ("upper_arm.R", 0.07), ("forearm.L", 0.05), ("forearm.R", 0.05),
             ("hand.L", 0.035), ("hand.R", 0.035), ("thigh.L", 0.1), ("thigh.R", 0.1), ("shin.L", 0.06), ("shin.R", 0.06))


def roll(b):
    """A forward dodge roll in ROLL_TIME: a dive off the feet, tucked tight, once over
    across the shoulders and the back, and the feet come under to land crouched and
    leaning forward, ready to run. In place (the game carries the body along): the body
    turns about its middle, and whatever part is lowest rests on the ground."""
    sk = b.sk
    keys = [
        (0.00, {"turn": 6.0, "thigh": 18.0, "knee": 30.0, "curl": 6.0, "arms": 0.0, "head": 0.0}),
        (0.12, {"turn": 62.0, "thigh": 100.0, "knee": 105.0, "curl": 34.0, "arms": 1.0, "head": 30.0}),
        (0.28, {"turn": 160.0, "thigh": 122.0, "knee": 132.0, "curl": 46.0, "arms": 0.7, "head": 40.0}),
        (0.50, {"turn": 250.0, "thigh": 124.0, "knee": 134.0, "curl": 46.0, "arms": 0.5, "head": 36.0}),
        (0.70, {"turn": 322.0, "thigh": 112.0, "knee": 122.0, "curl": 36.0, "arms": 0.3, "head": 16.0}),
        (0.86, {"turn": 354.0, "thigh": 78.0, "knee": 96.0, "curl": 20.0, "arms": 0.1, "head": 0.0}),
        (1.00, {"turn": 372.0, "thigh": 34.0, "knee": 52.0, "curl": 8.0, "arms": 0.0, "head": -4.0}),
    ]
    ankle_pad = b.ankle0["L"].z
    toe_pad = b.toe0["L"].z

    def pose(t):
        k = keyed(keys, t)
        sk.place_root(b.hips0, body_q(k["turn"], 0.0, 0.0))
        curl = k["curl"]
        b.trunk(spine=(curl, 0.0, 0.0), chest=(curl * 0.9, 0.0, 0.0), neck=(k["head"] * 0.5, 0.0, 0.0), head=(k["head"] * 0.5, 0.0, 0.0))
        for s, sx in SIDES:
            # The right leg a little behind the left, so it isn't a mirror image.
            late = 1.0 if s == "L" else 0.93
            sk.turn("thigh." + s, -k["thigh"] * late, 0.0, sx * 4.0)
            sk.turn("shin." + s, k["knee"] * late, 0.0, 0.0)
            sk.turn("foot." + s, 12.0 * math.sin(math.pi * t), 0.0, 0.0)
        a = k["arms"]
        # The hook hand tucks in across the chest; the left reaches for the ground and then
        # wraps the knees.
        b.arm_swing("R", 30.0 + 40.0 * a, 4.0 - 10.0 * a, 80.0 + 40.0 * a, twist=20.0 + 30.0 * a)
        b.tool("R", sk.W["chest"] @ (body_q(-30.0, 0.0, 40.0 + 30.0 * a) @ FWD))
        b.arm_swing("L", 20.0 + 70.0 * a, 8.0, 40.0 + 50.0 * a, twist=10.0 + 20.0 * a)
        # Rest the lowest part on the ground.
        low = 9.9
        for n, pad in ROLL_PADS:
            low = min(low, sk.H[n].z - pad)
        low = min(low, sk.tail("head").z - 0.03)
        for s, _ in SIDES:
            low = min(low, sk.H["foot." + s].z - ankle_pad * 0.8, sk.tail("foot." + s).z - toe_pad * 0.6)
        sk.off = sk.off - Vector((0.0, 0.0, low))
        sk.fk()
        return -1.0
    return pose


# ---------------------------------------------------------------- the chest kick

KICK_TIME, KICK_HIT = 0.34, 0.12


def kick(b):
    """A big front kick to the chest: the weight goes back onto the left leg, the right
    knee is driven up and the leg thrust straight out, the sole landing at chest height
    at KICK_HIT; the body leans away from it and the arms are thrown back for balance.
    Then the knee folds, the foot comes down and the keeper stands. In place."""
    L = b.leg_len
    hip = b.sk.h0["thigh.R"]
    a0 = b.ankle0["R"]
    out = Vector((a0.x * 0.6, hip.y - 0.9 * L, hip.z + 0.22 * L))
    keys = [
        (0.00, {"foot": tuple(a0), "pitch": 0.0, "lean": 0.0, "arms": 0.0, "knee": 0.0, "back": 0.0}),
        (0.06, {"foot": (a0.x, hip.y - 0.3 * L, hip.z - 0.42 * L), "pitch": -20.0, "lean": 0.5, "arms": 0.6, "knee": 1.0, "back": 0.8}),
        (KICK_HIT, {"foot": tuple(out), "pitch": -62.0, "lean": 1.0, "arms": 1.0, "knee": 0.6, "back": 1.0}),
        (0.17, {"foot": tuple(out + Vector((0.0, 0.03, -0.02))), "pitch": -58.0, "lean": 0.95, "arms": 0.9, "knee": 0.6, "back": 1.0}),
        (0.25, {"foot": (a0.x, hip.y - 0.26 * L, hip.z - 0.5 * L), "pitch": -10.0, "lean": 0.4, "arms": 0.4, "knee": 1.0, "back": 0.5}),
        (KICK_TIME, {"foot": tuple(a0), "pitch": 0.0, "lean": 0.0, "arms": 0.0, "knee": 0.0, "back": 0.0}),
    ]

    def pose(t):
        k = keyed(keys, t * KICK_TIME)
        lean, back = k["lean"], k["back"]
        # Over the standing foot and back from the blow, the hips pushed forward under it.
        b.hips((0.05 * back, 0.07 * back - 0.03 * lean, -0.035 * back), pitch=-17.0 * lean, roll=-4.0 * back, yaw=8.0 * lean)
        a, q = b.foot_pose("L", "flat", 0.0, yaw=16.0)
        over = b.leg("L", a, q)
        pole = b.sk.W["hips"] @ Vector((-0.12, -1.0, 0.9 * k["knee"]))
        over = max(over, b.leg("R", Vector(k["foot"]), body_q(k["pitch"], 0.0, -6.0), pole))
        b.trunk(spine=(5.0 * lean, 0.0, -4.0 * lean), chest=(4.0 * lean, 0.0, -5.0 * lean))
        ar = k["arms"]
        carry(b, 0.0, 0.0, 0.0)
        b.sk.turn("upper_arm.R", 30.0 * ar, -22.0 * ar, 0.0)
        b.sk.turn("upper_arm.L", 36.0 * ar, 26.0 * ar, 0.0)
        b.look(8.0, 0.0, 0.0, amount=0.85)
        return over
    return pose


# ---------------------------------------------------------------- dying

DIE_TIME = 0.8


def die_back(b):
    """Killed from in front: the chest is thrown back, the knees go, and the keeper drops
    onto their seat and out flat on their back, the head settling last. Ends as
    getup_back begins. Returns (pose, where the hips come to rest)."""
    hz = b.hips0.z
    L = b.leg_len
    lie_y = 0.62 * L
    sh = b.shoulder0
    ay = b.ankle0["L"].y
    T = DIE_TIME
    straight = lie_y - 0.04 - 0.97 * L
    gk = A.gk
    flat = gk((0, lie_y, 0.13), (-88, 0, 0), (0, 0, 0), (0, 0, 0), (0.03, straight, 0.09), (-0.03, straight, 0.09),
              -55, -60, 0, 0, (sh["L"].x + 0.06, lie_y + 0.04, 0.05), (sh["R"].x - 0.06, lie_y + 0.04, 0.05))
    keys = [
        (0.00, gk((0, 0.0, hz - 0.01), (2, 0, 0))),
        (0.10 * T, gk((0, 0.05, hz - 0.05), (-14, 0, 5), (-14, 0, 0), (16, 0, 0))),
        (0.34 * T, gk((0, 0.26, hz * 0.6), (-34, 0, 3), (-6, 0, 0), (22, 0, 0), (0.02, ay - 0.02, 0.1), (-0.02, ay - 0.05, 0.1), -6, -8, 1, 1)),
        (0.58 * T, gk((0, lie_y - 0.12, 0.17), (-58, 0, 0), (14, 0, 0), (34, 0, 0), (0.05, lie_y - 0.62 * L, 0.1), (-0.05, lie_y - 0.72 * L, 0.1),
                      -20, -28, 0.3, 0.2, None, (sh["R"].x - 0.14, lie_y + 0.12, 0.05))),
        (0.80 * T, gk((0, lie_y, 0.13), (-86, 0, 0), (4, 0, 0), (20, 0, 0), (0.03, straight + 0.05, 0.09), (-0.03, straight, 0.09),
                      -50, -58, 0, 0, (sh["L"].x + 0.08, lie_y + 0.06, 0.05), (sh["R"].x - 0.08, lie_y + 0.06, 0.05))),
        (0.92 * T, flat),
        (1.00 * T, flat),
    ]
    return A.getup_pose(b, keys, T), (0.0, lie_y, 0.13)


def die_front(b):
    """Killed from behind, or folding over a wound: the keeper doubles up, the knees hit
    the ground, and they pitch forward onto their front, arms under them. Ends as
    getup_front begins. Returns (pose, where the hips come to rest)."""
    hz = b.hips0.z
    L = b.leg_len
    shin = (b.sk.h0["foot.L"] - b.sk.h0["shin.L"]).length
    thigh = L - shin
    sh = b.shoulder0
    ay = b.ankle0["L"].y
    up = sh["L"].z - hz
    T = DIE_TIME
    # Lying: the feet where they slid to behind, the hips a leg's length ahead of them.
    foot_y = ay + 0.34
    lie_y = foot_y - 0.04 - 0.97 * L
    hand_y = lie_y - up * 0.82
    kneel_hz = 0.06 + thigh + 0.02
    knee_y = -0.2
    gk = A.gk
    flat = gk((0, lie_y, 0.15), (88, 0, 0), (0, 0, 0), (-30, 0, 0), (0.03, foot_y, 0.08), (-0.03, foot_y, 0.08),
              80, 80, -1, -1, (sh["L"].x + 0.14, hand_y, 0.04), (sh["R"].x - 0.14, hand_y, 0.04))
    keys = [
        (0.00, gk((0, 0.0, hz - 0.01), (2, 0, 0))),
        (0.12 * T, gk((0, 0.03, hz - 0.07), (16, 0, -4), (16, 0, 0), (10, 0, 0))),
        (0.36 * T, gk((0, knee_y + thigh * 0.5, kneel_hz * 0.92), (30, 0, -3), (22, 0, 0), (0, 0, 0),
                      (0.03, knee_y + shin * 0.96, 0.09), (-0.03, knee_y + shin * 0.96 + 0.03, 0.09), 70, 70, -1, -1)),
        (0.6 * T, gk((0, lie_y + 0.16, 0.3), (62, 0, 0), (8, 0, 0), (-22, 0, 0), (0.03, foot_y - 0.04, 0.08), (-0.03, foot_y - 0.02, 0.08),
                     80, 80, -1, -1, (sh["L"].x + 0.12, hand_y + 0.12, 0.04), (sh["R"].x - 0.12, hand_y + 0.12, 0.04))),
        (0.8 * T, gk((0, lie_y, 0.16), (86, 0, 0), (-4, 0, 0), (-34, 0, 0), (0.03, foot_y, 0.08), (-0.03, foot_y, 0.08),
                     80, 80, -1, -1, (sh["L"].x + 0.14, hand_y, 0.04), (sh["R"].x - 0.14, hand_y, 0.04))),
        (0.92 * T, flat),
        (1.00 * T, flat),
    ]
    return A.getup_pose(b, keys, T), (0.0, lie_y, 0.15)


# ---------------------------------------------------------------- the set

# How the hands of Kirkhaven's people (build_townsfolk.py) lie: open and easy, (left, right)
# as degrees the fingers close, or (fingers, thumb). Mr Baird's left has his bible in it,
# flat between his fingers and his thumb.
EMPTY = (16.0, 12.0)
FOLK_HANDS = {"folk_baird": ((-13.0, 14.0), 12.0)}


def keeper_set(sk, hands=None):
    """Every clip for a keeper: (clips, metadata), as animate.humanoid_set gives. `hands`
    is how the hands close (left, right) unless a clip says otherwise: left out, the right
    round the boathook and the left round the lantern's bail."""
    b = A.Body(sk)
    clips = []
    meta = {"clips": {}}
    hands = hands or (78.0, 86.0)
    L = b.leg_len

    def add(name, seconds, pose, loop, frames=None, grip=None, **info):
        gl, gr = grip if grip is not None else hands

        def eased(t):
            over = pose(t)
            for s, _ in SIDES:
                b.ease_wrist(s)
            return over
        clips.append((name, seconds, A.gripping(b, eased, gl, gr), loop, frames))
        meta["clips"][name] = dict(info, loop=loop, length=seconds if frames is None else frames / A.FPS)

    def cyc(name, pose, g):
        add(name, 1.0, pose, True, CYCLE_FRAMES, period=g.period, speed=g.speed)

    walk = A.Gait(b, 0.92, 0.6, 0.66, 0.014, 0.012, 0.11, strike=14.0, toe_off=32.0, sway=0.022, list_=3.0, yaw=6.0, lean=3.0)
    # Keepers move at 4.5 m/s, 6.5 sprinting: long-striding runs with a short contact and
    # a real flight phase. The stride is worked back from the speed, so the clips' own
    # speeds match the game's whatever the keeper's legs.
    run = A.Gait(b, 0.62, 0.23, RUN_SPEED * 0.62 * 0.23 / L, 0.085, 0.05, 0.36, strike=4.0, toe_off=40.0, heel=0.08, toe=0.45, runner=True,
                 sway=0.012, list_=2.5, yaw=9.0, lean=12.0, kick=0.3, ankle=14.0)
    sprint = A.Gait(b, 0.54, 0.2, SPRINT_SPEED * 0.54 * 0.2 / L, 0.095, 0.055, 0.44, strike=2.0, toe_off=45.0, heel=0.06, toe=0.4, runner=True,
                    sway=0.01, list_=2.0, yaw=11.0, lean=17.0, kick=0.36, ankle=14.0)
    add("idle", 4.0, idle(b), True)
    cyc("walk", cycle(b, walk), walk)
    cyc("run", cycle(b, run, run=True, chest_twist=10.0, head_pitch=6.0), run)
    cyc("sprint", cycle(b, sprint, run=True, arms=1.3, chest_twist=12.0, head_pitch=8.0), sprint)
    # Backwards and sideways, at the run's cadence: bounding steps with a short contact,
    # knees bent, the stride worked back from the speed as the run's is.
    back = Shuffle(b, Y, 0.62, 0.22, BACK_SPEED * 0.62 * 0.22 / L, 0.1, 0.04, 0.2, lean=5.0)
    left = Shuffle(b, X, 0.62, 0.22, STRAFE_SPEED * 0.62 * 0.22 / L, 0.17, 0.04, 0.2, lean=5.0, apart=0.04)
    right = Shuffle(b, -X, 0.62, 0.22, STRAFE_SPEED * 0.62 * 0.22 / L, 0.17, 0.04, 0.2, lean=5.0, apart=0.04)
    cyc("run_back", shuffle_cycle(b, back), back)
    cyc("strafe_l", shuffle_cycle(b, left), left)
    cyc("strafe_r", shuffle_cycle(b, right), right)
    for n, is_left in (("turn_l", True), ("turn_r", False)):
        add(n, 0.8, A.turn_step(b, is_left, lambda t: carry(b, t, 0.0, 3.0 * math.sin(2 * math.pi * t))), True, rate=A.TURN_STEP / 0.8)
    add("swing", SWING_TIME, swing(b), False, hit=SWING_HIT)
    add("swing2", SWING_TIME, swing2(b), False, hit=SWING_HIT)
    add("swing3", SWING3_TIME, swing3(b), False, hit=SWING3_HIT)
    # Both hands closed on the gun: the right on the grip, the left cupped under it.
    add("aim", 2.0, aim(b), True, grip=(55.0, 80.0))
    add("fire", FIRE_TIME, fire(b), False, grip=(55.0, 80.0))
    add("roll", ROLL_TIME, roll(b), False, grip=(40.0, 80.0))
    add("kick", KICK_TIME, kick(b), False, hit=KICK_HIT)
    # The left hand lies open on the work to steady it.
    add("hammer", 0.34, hammer(b), True, grip=(20.0, 90.0))
    add("pour", 0.9, pour(b), False, grip=(15.0, 85.0))
    cl, rise = climb(b)
    add("climb", 1.2, cl, True, grip=(90.0, 90.0), rise=rise)
    add("flare", 0.6, flare(b), False, grip=(75.0, 95.0))
    add("hit", 0.45, A.hit_react(b, hit_arms), False)
    add("stagger_back", 0.8, A.stagger(b, True, 0.5, carry=carry, heavy=1.6), False, travel=0.5, slide=A.STAGGER_SLIDE)
    add("stagger_fwd", 0.8, A.stagger(b, False, 0.5, carry=carry, heavy=2.2), False, travel=0.5, slide=A.STAGGER_SLIDE)
    # The hand opens as the boathook leaves it.
    let_go = A.THROW_RELEASE / 0.8

    def throw_grip(t):
        return 85.0 if t < let_go else lerp(85.0, -10.0, ease((t - let_go) / 0.12))
    add("throw", 0.8, throw(b), False, grip=(75.0, throw_grip), release=A.THROW_RELEASE)
    add("revive", 0.8, kneel_work(b), True, grip=(15.0, 15.0))
    open_hand = (8.0, 8.0)

    def slack(t):
        # The hands let go as the keeper falls.
        return lerp(70.0, 18.0, ease(t / 0.5))
    db, hb_end = die_back(b)
    df, hf_end = die_front(b)
    add("die_back", DIE_TIME, db, False, grip=(slack, slack), hips=A.rig_space(hb_end))
    add("die_front", DIE_TIME, df, False, grip=(slack, slack), hips=A.rig_space(hf_end))
    # Keepers are quick about it: being floored shouldn't cost too long.
    gb, hb, tb = A.getup_back(b, slow=0.82)
    gf, hf, tf = A.getup_front(b, slow=0.85)
    add("getup_back", tb, gb, False, grip=open_hand, hips=A.rig_space(hb))
    add("getup_front", tf, gf, False, grip=open_hand, hips=A.rig_space(hf))
    return clips, meta
