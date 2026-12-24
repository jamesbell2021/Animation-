#!/usr/bin/env python3
"""Makes every sound and tune in audio/ from arithmetic. Needs numpy and ffmpeg.

    python3 tools/make_audio.py            everything
    python3 tools/make_audio.py clash die  just these

The four tunes are the ones written for the original game's one-bit beeper, scored again for a
small medieval band the way a 1997 console would have played them: a handful of short samples at
22 kHz, and one big artificial reverb over the lot.
"""
import os
import subprocess
import sys
from concurrent.futures import ProcessPoolExecutor
import numpy as np

SR = 22050
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "audio")

# ---------------------------------------------------------------- the tunes: 16 bars, 8 eighths a bar

SONGS = {
    "crossroads": dict(bpm=112, bass="march", drum="march", lead=("shawm", "recorder"),
        chords="Dm Dm C Dm Dm F C Dm Dm F G Dm C F G Dm",
        tune="""D5 - F5 E5 D5 C5 D5 A4|C5 D5 E5 F5 E5 - D5 -|E5 - G5 F5 E5 D5 C5 E5|D5 - - - A4 - - -
D5 - F5 E5 D5 C5 D5 A4|F5 G5 A5 G5 F5 E5 F5 -|G5 F5 E5 D5 C5 D5 E5 C5|D5 - - - - - . .
A5 - G5 F5 E5 F5 G5 -|F5 E5 D5 E5 F5 - A4 -|B4 C5 D5 E5 F5 E5 D5 C5|D5 - A4 - D5 - E5 -
F5 - E5 D5 C5 - D5 E5|F5 G5 A5 - G5 F5 E5 -|D5 C5 B4 C5 D5 E5 C5 -|D5 - - - D4 - . ."""),
    "village": dict(bpm=128, bass="bounce", drum="reel", lead=("recorder", "fiddle"),
        chords="G G F G G C F G G F C G Am F F G",
        tune="""G4 B4 D5 B4 G4 B4 D5 -|C5 B4 A4 G4 A4 B4 G4 -|F4 A4 C5 A4 F4 A4 C5 -|B4 A4 G4 F4 G4 - - -
G4 B4 D5 G5 F5 D5 B4 G4|E5 D5 C5 E5 G5 E5 C5 -|F5 E5 D5 C5 A4 C5 F5 -|D5 C5 B4 A4 G4 - . .
D5 - G5 - F5 E5 D5 C5|D5 - F5 - E5 D5 C5 A4|C5 E5 G5 E5 C5 E5 G5 -|F5 E5 D5 C5 B4 - G4 -
A4 C5 E5 C5 A4 C5 E5 -|F5 E5 D5 C5 A4 - F4 -|G4 A4 B4 C5 D5 E5 F5 E5|D5 B4 G4 - G4 - . ."""),
    "forest": dict(bpm=84, bass="drone", drum="heart", lead=("recorder", "lute"),
        chords="Am Am G Am F G Am Am Am F G Em F G Am Am",
        tune="""A4 - - C5 E5 - D5 -|C5 - B4 - A4 - - -|B4 - G4 - D5 - B4 -|A4 - - - . . . .
F4 - A4 - C5 - B4 A4|G4 - B4 - D5 - - -|E5 - D5 C5 B4 - C5 -|A4 - - - . . E4 -
E5 - - - G5 - E5 -|F5 - E5 - D5 - C5 -|D5 - B4 - G4 - B4 -|E5 - - - . . . .
C5 - A4 - F4 - A4 -|D5 - B4 - G4 - D5 -|C5 B4 A4 - E5 - - -|A4 - - - . . . ."""),
    "castle": dict(bpm=96, bass="march", drum="siege", lead=("fiddle", "shawm"),
        chords="Em Em C D Em Am B Em C D Em Em Am C B Em",
        tune="""E4 - G4 - B4 - E5 -|D5 E5 D5 B4 G4 - B4 -|C5 - E5 - G5 - E5 C5|D5 - F#5 E5 D5 - A4 -
B4 - E5 - G5 F#5 E5 D5|C5 - A4 - C5 E5 A5 -|B4 D#5 F#5 - D#5 - B4 -|E5 - - - . . . .
G5 - E5 - C5 - E5 G5|A5 - F#5 - D5 - F#5 A5|B5 - G5 E5 B4 E5 G5 -|F#5 E5 D5 E5 B4 - . .
A4 C5 E5 - A5 - E5 C5|G4 C5 E5 - G5 - E5 -|F#5 - D#5 - B4 - D#5 F#5|E5 - - - E4 - . ."""),
}
# The title page: the march again, slowly, by one player on a lute.
SONGS["title"] = dict(SONGS["crossroads"], bpm=76, bass="drone", drum="bell", lead=("lute", "recorder"))
TONES = dict(Dm="D F A", C="C E G", F="F A C", G="G B D", Am="A C E", Em="E G B", D="D F# A", B="B D# F#")


def freq(name):
    step = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}[name[0]] + ("#" in name)
    return 440 * 2 ** ((int(name[-1]) * 12 + 12 + step - 69) / 12)


# ---------------------------------------------------------------- instruments

def t_of(secs):
    return np.arange(int(secs * SR)) / SR


def rng(seed):
    return np.random.default_rng(seed)


def shape(n, a, r):
    """Fade in over a seconds and out over r."""
    e = np.ones(n)
    a, r = min(n // 2, int(a * SR)), min(n // 2, int(r * SR))
    if a:
        e[:a] = np.linspace(0, 1, a)
    if r:
        e[-r:] *= np.linspace(1, 0, r) ** 1.5
    return e


def band(x, low, high):
    """Brick-wall band-pass: plenty for a noise burst."""
    f = np.fft.rfft(x)
    hz = np.fft.rfftfreq(len(x), 1 / SR)
    keep = 1 / (1 + (hz / high) ** 6) * (1 - 1 / (1 + (hz / max(low, 1)) ** 6) if low else 1)
    return np.fft.irfft(f * keep, len(x))


def pluck(f, secs, bright=0.5, seed=0, decay=0.996):
    """A gut string (Karplus-Strong), worked out a period at a time."""
    # Averaging each period with itself, shifted, also delays it: allow for that or it plays flat.
    late = 0.5 if f < 700 else 0.3
    period = SR / f
    n = int(period - late)
    r = rng(seed + int(f))
    buf = band(np.tile(r.uniform(-1, 1, n), 3), 0, 900 + 6500 * bright)[n:2 * n]
    # Struck near the bridge.
    buf = buf - 0.6 * np.roll(buf, max(1, n // 6))
    total = int(secs * SR)
    out = []
    got = 0
    while got < total:
        out.append(buf)
        got += n
        buf = decay * 0.5 * (buf + np.roll(buf, 1)) if f < 700 else decay * (0.7 * buf + 0.3 * np.roll(buf, 1))
    x = np.concatenate(out)[:total]
    # Whole-sample periods are out of tune up high: resample to the true pitch.
    x = np.interp(np.arange(total) * ((n + late) / period), np.arange(len(x)), x, right=0)
    return x * shape(total, 0.001, 0.05)


def pipe(f, secs, partials, vib=5.2, depth=0.006, breath=0.02, a=0.03, r=0.06, seed=1):
    t = t_of(secs)
    late = np.clip((t - 0.18) * 4, 0, 1)
    ph = 2 * np.pi * np.cumsum(f * (1 + depth * late * np.sin(2 * np.pi * vib * t))) / SR
    x = sum(g * np.sin((k + 1) * ph + k) for k, g in enumerate(partials) if f * (k + 1) < SR * 0.45)
    x = x + breath * band(rng(seed).normal(size=len(t)), f * 0.8, f * 5) * 4
    return x * shape(len(t), a, r)


def recorder(f, secs):
    return 0.5 * pipe(f, secs, [1, 0.12, 0.22, 0.04, 0.05], breath=0.03)


def shawm(f, secs):
    return 0.26 * pipe(f, secs, [0.5, 0.8, 1, 0.75, 0.5, 0.42, 0.3, 0.2, 0.14, 0.1], vib=5.8, depth=0.008, breath=0.005, a=0.02)


def fiddle(f, secs):
    p = [1 / (k + 1) * (1.5 if k in (2, 3, 6) else 1) for k in range(14)]
    return 0.3 * pipe(f, secs, p, vib=5.5, depth=0.009, breath=0.015, a=0.06, r=0.08)


def lute(f, secs):
    return 0.75 * pluck(f, max(secs, 0.9), 0.55)


def drone(f, secs):
    x = sum(pipe(f * m, secs, [1 / (k + 1) for k in range(9)], depth=0.002, breath=0.0, a=0.25, r=0.3, seed=3) for m in (1.0, 1.004, 1.5))
    return 0.09 * band(x, 0, 1400)


def drum(f=78, secs=0.32, snap=0.25, seed=5):
    t = t_of(secs)
    x = np.sin(2 * np.pi * (f * t + 1.6 * (1 - np.exp(-t * 34)))) * np.exp(-t * 11)
    return x + snap * band(rng(seed).normal(size=len(t)), 200, 3000) * np.exp(-t * 60)


def snare(secs=0.16, seed=6):
    t = t_of(secs)
    return 0.5 * band(rng(seed).normal(size=len(t)), 900, 7000) * np.exp(-t * 26) + 0.4 * np.sin(2 * np.pi * 190 * t) * np.exp(-t * 34)


def jingle(secs=0.12, seed=7, g=1.0):
    t = t_of(secs)
    x = sum(np.sin(2 * np.pi * h * t + h) for h in (5230, 6410, 7340, 8120, 9150))
    return g * 0.1 * x * np.exp(-t * 34)


def bell(f, secs=2.6):
    t = t_of(secs)
    return sum(g * np.sin(2 * np.pi * f * m * t) * np.exp(-t * d) for m, g, d in ((0.5, 0.5, 0.9), (1, 1, 1.4), (1.19, 0.6, 1.9), (1.5, 0.4, 2.4), (2.0, 0.5, 2.8), (2.74, 0.3, 4), (4.1, 0.15, 6))) * 0.3


def room(x, wet=0.25, size=1.0, length=1.6):
    """Stereo reverb from filtered noise: cheap, big, and very much of its time."""
    n = int(length * SR)
    t = np.arange(n) / SR
    out = []
    for ch in range(2):
        ir = band(rng(40 + ch).normal(size=n), 150, 4200) * np.exp(-t * 5.2 / size)
        ir[:int(0.018 * SR)] = 0
        ir /= np.sqrt((ir ** 2).sum())
        m = len(x) + n
        size2 = 1 << int(np.ceil(np.log2(m)))
        out.append(np.fft.irfft(np.fft.rfft(x, size2) * np.fft.rfft(ir, size2), size2)[:m])
    dry = np.concatenate([x, np.zeros(n)])
    return np.stack([dry + wet * c for c in out], 1)


# ---------------------------------------------------------------- playing a tune

LEADS = dict(recorder=recorder, shawm=shawm, fiddle=fiddle, lute=lute)


def song(name):
    s = SONGS[name]
    six = 60 / s["bpm"] / 4
    bars = [b.split() for b in s["tune"].replace("\n", "|").split("|")]
    chords = s["chords"].split()
    # Three times through: first player, second player, then both with everything going.
    rounds = 3
    total = int(round(16 * 16 * six * rounds * SR))
    mix = np.zeros((total + 4 * SR, 2))
    cache = {}

    def put(x, at, pan=0.0, g=1.0):
        i = int(at * SR)
        x = x[:len(mix) - i]
        mix[i:i + len(x), 0] += x * g * (1 - max(0, pan))
        mix[i:i + len(x), 1] += x * g * (1 + min(0, pan))

    def note(kind, f, secs):
        key = (kind, round(f, 2), round(secs, 4))
        if key not in cache:
            cache[key] = kind(f, secs)
        return cache[key]

    for r in range(rounds):
        for b in range(16):
            t0 = (r * 16 + b) * 16 * six
            tones = [freq(n + "3") for n in TONES[chords[b]].split()]
            root = tones[0] / 2 if tones[0] > 150 else tones[0]
            for i in range(8):
                tok = bars[b][i]
                if tok in "-.":
                    continue
                hold = 1
                while i + hold < 8 and bars[b][i + hold] == "-":
                    hold += 1
                f, secs = freq(tok), hold * 2 * six * 0.95
                at = t0 + i * 2 * six
                if r == 0 or r == 2:
                    put(note(LEADS[s["lead"][0]], f, secs), at, -0.15, 0.62)
                if r == 1:
                    put(note(LEADS[s["lead"][1]], f, secs), at, 0.15, 0.62)
                if r == 2:
                    # Second voice a sixth or so below, on a chord note.
                    below = max([x * m for x in tones for m in (1, 2, 4) if x * m < f * 0.93])
                    put(note(LEADS[s["lead"][1]], below, secs), at, 0.35, 0.34)
            # lute accompaniment
            ladder = tones + [tones[0] * 2, tones[1] * 2]
            for i in range(8):
                k = (0, 2, 3, 2, 4, 2, 3, 2)[i] if s["bass"] != "drone" else (0, 1, 2, 3, 4, 3, 2, 1)[i]
                put(note(lute, ladder[k], 0.9), t0 + i * 2 * six + 0.006 * (i % 3), 0.4, 0.3 if i % 2 else 0.4)
            if s["bass"] == "march":
                for i in range(4):
                    put(note(lute, root * (1.5 if i % 2 else 1), 0.8), t0 + i * 4 * six, 0, 0.8)
            elif s["bass"] == "bounce":
                for i in range(8):
                    put(note(lute, root * (1, 2, 1.5, 2)[i % 4], 0.5), t0 + i * 2 * six, 0, 0.6 if i % 2 else 0.8)
            else:
                put(note(drone, root * 2, 16 * six), t0, 0, 1.1)
            # percussion
            fill = b in (7, 15)
            if s["drum"] == "march":
                for p in (0, 8):
                    put(drum(), t0 + p * six, 0, 0.75)
                for p in (4, 12) + ((13, 14, 15) if fill else ()):
                    put(snare(), t0 + p * six, 0.1, 0.32)
            elif s["drum"] == "reel":
                for p in (0, 8, 14):
                    put(drum(96, 0.25), t0 + p * six, 0, 0.55)
                for p in range(0, 16, 2):
                    put(jingle(g=1.4 if p % 4 else 0.8), t0 + p * six, 0.3, 0.5)
                if r > 0:
                    for p in (4, 12) + ((13, 14, 15) if fill else ()):
                        put(snare(), t0 + p * six, 0.1, 0.22)
            elif s["drum"] == "siege":
                for p, g in ((0, 1), (3, 0.6), (8, 0.9), (11, 0.6)):
                    put(drum(58, 0.6, 0.15), t0 + p * six, 0, 0.95 * g)
                for p in (4, 12) + ((13, 14, 15) if fill else ()):
                    put(snare(), t0 + p * six, 0.1, 0.3)
                if b % 8 == 0:
                    put(note(bell, 164.8, 2.6), t0, -0.3, 0.5)
            elif s["drum"] == "heart":
                put(drum(52, 0.7, 0.05), t0, 0, 0.7)
                put(drum(52, 0.7, 0.05), t0 + 1.5 * six, 0, 0.4)
            elif b % 4 == 0:
                put(note(bell, 146.8, 2.6), t0, -0.3, 0.45)
    wet = room(mix.mean(1), 1.0, 1.35, 2.0)
    wet = wet - np.concatenate([mix.mean(1), np.zeros(len(wet) - len(mix))])[:, None]
    full = np.concatenate([mix, np.zeros((len(wet) - len(mix), 2))]) + 0.3 * wet
    # What rings on past the end is folded back over the beginning, so the loop has no seam.
    loop = full[:total].copy()
    tail = full[total:total + 6 * SR]
    loop[:len(tail)] += tail
    return loop, 0.82


# ---------------------------------------------------------------- the sounds

def n(secs, low, high, fade, seed=1):
    t = t_of(secs)
    return band(rng(seed).normal(size=len(t)), low, high) * np.exp(-t * fade)


def ring(freqs, secs, fade, g=1.0):
    t = t_of(secs)
    return g * sum(np.sin(2 * np.pi * f * t + i) * np.exp(-t * fade * (1 + i * 0.25)) for i, f in enumerate(freqs)) / len(freqs)


def sweep(f0, f1, secs, fade=0.0, wave=np.sin):
    t = t_of(secs)
    f = f0 * (f1 / f0) ** (t / secs)
    return wave(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * fade)


def at(total, *parts):
    x = np.zeros(int(total * SR))
    for when, y in parts:
        i = int(when * SR)
        y = y[:len(x) - i]
        x[i:i + len(y)] += y
    return x


def clack(seed=1, g=1.0, pitch=1.0):
    """A lead base put down on a painted board."""
    return g * at(0.22, (0, 0.9 * n(0.05, 500, 5000, 110, seed)), (0, 0.8 * ring([410 * pitch, 930 * pitch, 1480 * pitch], 0.12, 55)), (0.002, 0.16 * ring([3150 * pitch, 4730 * pitch, 6120 * pitch], 0.2, 26)))


def knock(seed=1, g=1.0, f=300):
    return g * at(0.14, (0, n(0.03, 600, 6000, 160, seed)), (0, ring([f, f * 2.3, f * 3.9], 0.13, 48)))


def boom(secs, f, seed, bright=2500):
    t = t_of(secs)
    return np.tanh(2.2 * (sweep(f * 2.2, f * 0.6, secs, 5 / secs) + 0.9 * n(secs, 30, 500, 5 / secs, seed) * 3 + 0.8 * n(secs, 300, bright, 14 / secs, seed + 1)))


def voice(f0, f1, secs, a=(700, 1200), seed=3):
    """A growl or a groan: a buzz through two resonances."""
    t = t_of(secs)
    f = f0 + (f1 - f0) * t / secs + 6 * np.sin(2 * np.pi * 21 * t)
    x = np.sign(np.sin(2 * np.pi * np.cumsum(f) / SR)) * 0.5 + rng(seed).normal(size=len(t)) * 0.2
    y = band(x, a[0] * 0.75, a[0] * 1.3) + 0.6 * band(x, a[1] * 0.8, a[1] * 1.25)
    return y * shape(len(t), 0.02, secs * 0.5)


def brass(notes, detune=1.004):
    parts, t = [], 0
    for name, secs in notes:
        f = freq(name)
        p = [1, 0.9, 0.8, 0.6, 0.45, 0.3, 0.2, 0.12]
        parts.append((t, 0.3 * pipe(f, secs, p, depth=0.004, breath=0.01, a=0.04, r=0.12) + 0.22 * pipe(f * detune / 2, secs, p, depth=0.004, breath=0, a=0.05, r=0.12)))
        t += secs * 0.98
    return at(t + 0.1, *parts)


def plucks(names, gap=0.07, secs=0.8):
    return at(gap * len(names) + secs, *[(i * gap, 0.8 * pluck(freq(x), secs, 0.6)) for i, x in enumerate(names)])


def crowd(secs, seed=9):
    r = rng(seed)
    return sum(at(secs, (r.uniform(0, 0.15), voice(r.uniform(140, 260), r.uniform(200, 340), secs * r.uniform(0.6, 0.85), (r.uniform(600, 800), r.uniform(1000, 1500)), i))) for i in range(9)) / 3


def rattle(secs, count, seed, g=0.5, f=900):
    r = rng(seed)
    return at(secs + 0.2, *[(w, knock(int(i + seed), g * r.uniform(0.4, 1), f * r.uniform(0.7, 1.5))) for i, w in enumerate(np.sort(r.uniform(0, secs, count)))])


SOUNDS = dict(
    # hands and furniture
    tick=lambda: (0.5 * knock(3, 0.5, 1500)[:900], 0, 0.2),
    click=lambda: (at(0.2, (0, knock(4, 0.8, 620)), (0.03, knock(5, 0.5, 900))), 0.05, 0.4),
    pickup=lambda: (at(0.25, (0, 0.5 * clack(2, 0.6, 1.25)), (0.02, 0.25 * n(0.12, 1500, 7000, 30, 8))), 0.06, 0.35),
    putdown=lambda: (clack(1), 0.08, 0.6),
    setup=lambda: (at(1.5, *[(w, clack(i, g, p)) for i, (w, g, p) in enumerate(((0, 1, 1), (0.16, 0.8, 1.1), (0.29, 0.9, 0.93), (0.47, 0.7, 1.05), (0.58, 0.9, 0.98), (0.8, 0.8, 1.12), (0.91, 1, 0.9), (1.15, 0.9, 1.0)))]), 0.1, 0.6),
    shake=lambda: (rattle(0.4, 13, 21, 0.45, 1300), 0.06, 0.4),
    die=lambda: (at(0.2, (0, knock(11, 1, 760)), (0.012, knock(12, 0.4, 1450))), 0.08, 0.6),
    good=lambda: (plucks(["D4", "F4", "A4", "D5"], 0.055), 0.25, 0.55),
    bad=lambda: (plucks(["A3", "F3"], 0.12), 0.25, 0.5),
    turn=lambda: (at(2.2, (0, 0.8 * bell(293.7, 2.0))), 0.3, 0.55),
    # shooting
    bow=lambda: (at(0.5, (0, 0.9 * pluck(150, 0.3, 0.9, 4, 0.97)), (0.01, 0.5 * n(0.35, 900, 5200, 11, 5) * np.linspace(0.3, 1, int(0.35 * SR)))), 0.1, 0.6),
    crossbow=lambda: (at(0.5, (0, knock(6, 1, 240)), (0.012, 0.9 * pluck(98, 0.35, 0.95, 5, 0.96)), (0.02, 0.35 * n(0.25, 1200, 7000, 16, 6))), 0.1, 0.7),
    gun=lambda: (boom(0.7, 85, 13, 6500), 0.35, 0.85),
    cannon=lambda: (boom(1.5, 46, 17, 3500), 0.5, 0.95),
    misfire=lambda: (at(0.9, (0, 0.6 * n(0.6, 2500, 9000, 6, 31)), (0.5, 0.5 * boom(0.25, 120, 33))), 0.15, 0.55),
    miss=lambda: (at(0.4, (0, 0.5 * n(0.18, 1200, 6000, 16, 41)), (0.12, knock(42, 0.7, 180))), 0.12, 0.45),
    thud=lambda: (at(0.4, (0, 1.0 * n(0.12, 80, 1400, 34, 51)), (0, 0.9 * sweep(190, 70, 0.2, 18)), (0.004, 0.2 * clack(52, 1, 1.4))), 0.12, 0.8),
    # fighting
    clash=lambda: (at(0.9, (0, 0.8 * n(0.04, 2000, 9000, 90, 61)), (0, 0.9 * ring([1870, 2790, 3910, 5230, 6470], 0.8, 7)), (0.09, 0.5 * ring([2210, 3330, 4720, 6010], 0.6, 11)), (0, 0.4 * knock(62, 1, 220))), 0.25, 0.75),
    bite=lambda: (at(0.55, (0, voice(130, 90, 0.34, (520, 1300), 65)), (0.28, 0.9 * voice(260, 150, 0.16, (800, 1700), 66)), (0.3, 0.3 * n(0.06, 800, 5000, 60, 67))), 0.12, 0.7),
    yelp=lambda: (at(0.6, (0, 0.6 * sweep(900, 1700, 0.09, 4)), (0.09, 0.6 * sweep(1650, 620, 0.22, 7)), (0.33, 0.35 * sweep(1300, 560, 0.2, 9))), 0.15, 0.5),
    wound=lambda: (at(0.5, (0, 0.8 * n(0.1, 150, 1800, 40, 71)), (0.03, 0.9 * voice(190, 120, 0.3, (640, 1100), 72))), 0.12, 0.6),
    death=lambda: (at(0.9, (0, 0.8 * n(0.1, 150, 2200, 40, 73)), (0.04, voice(210, 82, 0.62, (720, 1150), 74))), 0.2, 0.7),
    fall=lambda: (at(0.8, (0, clack(81, 1, 0.8)), (0.02, 0.4 * ring([1230, 2140, 3560, 4890], 0.5, 12)), (0.13, clack(82, 0.55, 1.05)), (0.21, clack(83, 0.3, 1.2)), (0.26, clack(84, 0.16, 1.3))), 0.12, 0.75),
    stun=lambda: (at(0.8, *[(i * 0.11, 0.5 * sweep(1500 + 300 * (i % 2), 2100 + 250 * (i % 2), 0.09, 6)) for i in range(5)]), 0.2, 0.35),
    horse=lambda: (at(1.0, (0, sum(g * sweep(1150 * m, 620 * m, 0.75, 1.6) for m, g in ((1, 0.5), (2, 0.35), (3, 0.2))) * (0.6 + 0.4 * np.sin(2 * np.pi * 17 * t_of(0.75))) * shape(int(0.75 * SR), 0.05, 0.3))), 0.25, 0.5),
    # fire and siege
    ignite=lambda: (at(1.2, (0, 0.9 * n(1.1, 120, 2600, 3.2, 91) * shape(int(1.1 * SR), 0.12, 0.6)), (0.1, 0.3 * rattle(0.7, 16, 92, 0.6, 2200))), 0.15, 0.7),
    ram=lambda: (at(1.0, (0.1, boom(0.7, 62, 101, 900)), (0.1, knock(102, 1, 130)), (0.12, 0.3 * n(0.4, 200, 2500, 9, 103))), 0.35, 0.9),
    wood=lambda: (at(0.6, (0, rattle(0.3, 5, 111, 0.7, 260)), (0.05, 0.3 * n(0.3, 300, 2600, 9, 112))), 0.12, 0.6),
    knock=lambda: (knock(113, 1, 170), 0.12, 0.7),
    stonehit=lambda: (at(1.2, (0, boom(0.6, 70, 121, 2600)), (0.05, 0.5 * rattle(0.8, 14, 122, 0.7, 420))), 0.3, 0.85),
    crumble=lambda: (at(2.4, (0, 0.9 * boom(1.8, 44, 131, 1600)), (0.1, 0.8 * rattle(1.7, 44, 132, 0.8, 300)), (0, 0.5 * n(2.2, 100, 1800, 1.8, 133))), 0.35, 0.95),
    creak=lambda: (at(0.8, (0, 0.7 * band(np.sign(sweep(34, 78, 0.6)) * 0.6, 400, 1900) * shape(int(0.6 * SR), 0.1, 0.2)), (0.52, knock(141, 1, 150))), 0.12, 0.6),
    whoosh=lambda: (0.9 * band(rng(151).normal(size=int(0.8 * SR)), 250, 1500) * shape(int(0.8 * SR), 0.3, 0.4), 0.15, 0.6),
    horn=lambda: (brass([("D4", 0.34), ("D4", 0.18), ("A4", 0.72), ("G4", 0.3), ("A4", 1.1)]), 0.5, 0.85),
    cheer=lambda: (crowd(1.5), 0.3, 0.7),
    victory=lambda: (at(5.0, (0, brass([("D4", 0.22), ("D4", 0.22), ("D4", 0.22), ("A4", 0.6), ("F4", 0.3), ("G4", 0.3), ("A4", 0.6), ("D5", 1.4)])), (0, 0.6 * drum()), (0.44, 0.6 * drum()), (2.4, 0.8 * drum(60, 0.6)), (2.3, 0.35 * crowd(2.0, 12))), 0.4, 0.9),
    defeat=lambda: (at(4.0, (0, 0.8 * fiddle(freq("D4"), 0.7)), (0.7, 0.8 * fiddle(freq("C4"), 0.7)), (1.4, 0.8 * fiddle(freq("A3"), 1.8)), (0, 0.6 * drum(50, 0.8)), (1.4, 0.6 * drum(50, 0.8)), (0, 0.4 * bell(146.8, 3))), 0.45, 0.8),
    flames=None,
)


def flames():
    """Crackle that loops: whatever runs past the end wraps round to the start."""
    total = int(4.0 * SR)
    r = rng(161)
    x = np.zeros(total)
    for _ in range(150):
        y = r.uniform(0.1, 1) ** 2 * knock(int(r.integers(1e6)), 1, r.uniform(700, 3200))[:int(r.uniform(0.01, 0.05) * SR)]
        i = int(r.integers(total))
        np.add.at(x, (np.arange(len(y)) + i) % total, y)
    bed = np.fft.irfft(np.fft.rfft(r.normal(size=total)) * (lambda hz: (hz > 60) / (1 + (hz / 420) ** 2))(np.fft.rfftfreq(total, 1 / SR)), total)
    return 0.6 * x + 0.35 * bed / np.abs(bed).max()


def save(name, x, peak, loud, stereo):
    if not stereo:
        x = x if x.ndim == 1 else x.mean(1)
    x = x / (np.abs(x).max() + 1e-9)
    if stereo:
        x = np.tanh(x * 1.35) / np.tanh(1.35)
    x = np.round(x * peak * 2047) / 2047           # twelve bits' worth of steps, like its ADPCM
    raw = (np.clip(x, -1, 1) * 32767).astype("<i2").tobytes()
    path = os.path.join(OUT, name + ".ogg")
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "s16le", "-ar", str(SR), "-ac", "2" if stereo else "1", "-i", "-",
                    "-c:a", "libvorbis", "-q:a", str(loud), "-map_metadata", "-1", "-fflags", "+bitexact", "-flags:a", "+bitexact", path], input=raw, check=True)
    return "%s.ogg %.1f s, %d KB" % (name, len(x) / SR, os.path.getsize(path) // 1024)


def make(name):
    if name.startswith("music_"):
        x, peak = song(name[6:])
        return save(name, x, peak, 3, True)
    if name == "flames":
        return save(name, flames(), 0.6, 2, False)
    x, wet, peak = SOUNDS[name]()
    if wet:
        x = room(x, wet * 2.2, 0.6, 0.9).mean(1)
        keep = np.nonzero(np.abs(x) > np.abs(x).max() * 0.004)[0]
        x = x[:keep[-1] + 1] * shape(keep[-1] + 1, 0, 0.03)
    return save(name, x, peak, 3, False)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    want = sys.argv[1:] or ["music_" + s for s in SONGS] + list(SOUNDS)
    with ProcessPoolExecutor(4) as pool:
        for line in pool.map(make, want):
            print(line)
