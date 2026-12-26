#!/usr/bin/env python3
"""Cuts the films from the takes tools/trailer/play_director.gd recorded.

    python3 tools/trailer/assemble.py <work_dir> gameplay|promo|trailer [output.mp4]

    gameplay  the gameplay video: how it plays, through the game's own cameras (1280x720)
    promo     the vertical one, for TikTok, Shorts and Reels (1080x1920)
    trailer   the short trailer (1280x720)

<work_dir> holds <shot>.avi and <shot>.log for every shot used (the log says where the
usable footage starts: "REC <seconds>"). The output defaults to itch/trailer/, and a
poster frame is written beside it. Intermediates go in <work_dir>/edit_<name>. Needs
ffmpeg, ffprobe, Pillow and numpy.

An edit is a list of rows (EDITS, below). A row is footage ("shot") or lettering on the
dark ("card", "title"), and how long it lasts: seconds, or bars of the music it's cut to
("2b"). Lettering is made here, in the game's own fonts. The sound is the game's own: its
music, the takes' recorded audio, a bell and the foghorn, brought to -14 LUFS with peaks
under -1 dBTP.
"""
import json
import re
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

import make_art

ROOT = Path(__file__).resolve().parents[2]
FPS = 30
NIGHT = (11, 16, 24)        # #0b1018
GOLD = (240, 196, 110)      # #f0c46e
PAPER = (232, 226, 210)     # #e8e2d2
TITLE_FONT = ROOT / "fonts/IMFellEnglishSC.ttf"
TEXT_FONT = ROOT / "fonts/SpecialElite.ttf"
AUDIO = ROOT / "audio"

BAR = 4 * 60.0 / 126.0      # one bar of music_finale.ogg (s)
SLOW = 1.0 / 6.0            # what a take filmed at 180 frames a second is played at

# ---- the edits ----
# A row: {"shot": take, "in": seconds after its REC mark, "len": how long, ...}, or
# {"card": [(text, "title" | "text", size), ...], "len": ...}, or {"title": True, "len": ...}.
# On a shot:
#   "over": [(text, kind, size), ...] lettering over the picture; "where": "low" (lower
#       left), "chip" (a small name, top left; "down": pixels lower, clear of a panel of the
#       game's) or "high" (centred, a fifth of the way down)
#   "over_in", "over_out": when it comes and goes (s into the shot; the default is its length)
#   "gain": dB on the take's own sound; "tail": seconds its sound runs on under what follows
#   "fade_in", "fade_out": seconds from and to black; "mix": seconds dissolved into it from
#       the shot before; "eq": an ffmpeg eq= string; "speed": 0.5 is half speed (no sound)
#   "zoom": 1.1 crops in by a tenth, "zoom_at": (x, y) on what, as fractions
# On a title: "short" is the name alone; with a "shot", the name comes up over that take (the
#   end of a film: filmed at 180 frames a second and played at a sixth of the speed).
# "mark": a name for the moment a row starts, for the music.
#
# "music": (file, seconds into it, from mark[+s], to mark[+s], dB, fade in, fade out)
# "hits":  (file, at mark[+s], dB)
EDITS = {}

EDITS["trailer"] = {
    "size": (1280, 720), "out": "SeaTheyAreAngry-trailer.mp4", "poster": ("blind", 0.6), "tag": "One to four keepers · Windows and Linux",
    "rows": [
        {"shot": "dusk", "in": 0.3, "len": 3.0, "over": [("Kirkhaven, October 1987.", "text", 34)], "fade_in": 0.6, "gain": 4.0, "mark": "open"},
        {"card": [("The Board put the harbour light on a clock.", "text", 40)], "len": 1.9},
        {"shot": "fog", "in": 1.6, "len": 2.8, "gain": 4.0},
        {"card": [("The clock stuck.", "title", 76)], "len": 1.3, "mark": "stuck"},
        {"shot": "tide", "in": 0.6, "len": "1.5b", "mark": "go"},
        {"shot": "first", "in": 1.4, "len": "1b"},
        {"shot": "shotgun", "in": 0.82, "len": "1b"},
        {"shot": "kick", "in": 0.28, "len": "1b"},
        {"shot": "fire", "in": 0.4, "len": "1b"},
        {"shot": "crab", "in": 1.5, "len": "1b"},
        {"shot": "arm", "in": 0.85, "len": "1.5b"},
        {"shot": "eel", "in": 1.5, "len": "1b"},
        {"card": [("It cannot abide the light.", "title", 64)], "len": "1b"},
        {"shot": "light", "in": 1.2, "len": "2b"},
        {"shot": "eel", "in": 3.5, "len": "1b"},
        {"shot": "back", "in": 1.45, "len": "0.5b"},
        {"shot": "rise", "in": 1.9, "len": "0.5b"},
        {"shot": "eyes", "in": 0.05, "len": "1b"},
        {"shot": "blind", "in": 1.0, "len": "1b"},
        {"shot": "rear", "in": 0.2, "len": "1.5b", "tail": 2.5},
        {"title": True, "shot": "a_cover", "in": 0.325, "speed": SLOW, "len": "2b+0.8", "mark": "title"},
    ],
    "music": [("music_harbour_night.ogg", 12.0, "open", "stuck+0.25", -3.0, 1.2, 0.5),
              ("music_finale.ogg", 8 * BAR, "go", "title+3.6", -1.5, 0.02, 2.4)],
    "hits": [("bell.ogg", "stuck+0.1", -1.0), ("foghorn.ogg", "title+0.25", 0.0)],
}

NAME = 30
EDITS["gameplay"] = {
    "size": (1280, 720), "out": "SeaTheyAreAngry-gameplay.mp4", "poster": ("light", 3.4), "tag": "One to four keepers · Windows and Linux",
    "rows": [
        # Straight in: up out of the sea, four blows, a bar each, and the name.
        {"shot": "tide", "in": 0.6, "len": "1.5b", "mark": "open", "fade_in": 0.1},
        {"shot": "shotgun", "in": 0.82, "len": "1b"},
        {"shot": "fire", "in": 0.4, "len": "1b"},
        {"shot": "arm", "in": 1.75, "len": "1b"},
        {"shot": "blind", "in": 1.0, "len": "1b", "tail": 1.0},
        {"title": True, "len": "1b", "short": True},
        # Hold the Town.
        {"shot": "over", "in": 0.2, "len": 8.0, "over": [("Hold the Town", "title", NAME)], "where": "chip", "over_out": 3.4, "mark": "hold"},
        {"shot": "rescue", "in": 0.2, "len": 3.7, "over": [("Seven people to keep alive", "text", 24)], "where": "chip", "over_out": 2.8},
        {"shot": "kick", "in": 0.2, "len": 2.5, "over": [("Kick them back in", "text", 24)], "where": "chip"},
        {"shot": "third", "in": 1.6, "len": 5.4, "over": [("Overhead, over the shoulder...", "text", 24)], "where": "chip", "over_out": 2.8},
        {"shot": "first", "in": 0.2, "len": 6.0, "over": [("...or through their eyes", "text", 24)], "where": "chip", "over_out": 2.8},
        {"shot": "crab", "in": 0.9, "len": 3.8},
        {"shot": "build", "in": 0.5, "len": 2.4, "over": [("Build what they'll have to break", "text", 24)], "where": "chip"},
        {"shot": "build", "in": 6.9, "len": 3.8},
        {"shot": "light", "in": 0.8, "len": 4.4, "over": [("And the harbour light", "text", 24)], "where": "chip", "over_out": 2.8},
        {"shot": "knack", "in": 0.3, "len": 2.6},
        {"shot": "frenzy", "in": 0.4, "len": 4.2, "over": [("The frenzy: the same, at a run", "text", 24)], "where": "chip", "over_out": 3.2},
        {"shot": "split", "in": 0.9, "len": 5.0, "over": [("Two on one screen, four on a LAN", "text", 24)], "where": "chip", "over_out": 3.2, "tail": 0.6},
        # The story.
        {"shot": "s_talk", "in": 1.2, "len": 5.2, "over": [("The story", "title", NAME)], "where": "chip", "down": 66, "over_out": 3.4, "mark": "story", "mix": 0.5},
        {"shot": "s_town", "in": 1.4, "len": 4.0},
        {"shot": "s_boat", "in": 2.3, "len": 6.4},
        {"shot": "s_room", "in": 0.3, "len": 3.6},
        {"shot": "s_lamp", "in": 0.2, "len": 5.0},
        {"shot": "s_camp", "in": 0.3, "len": 4.4},
        {"shot": "eel", "in": 1.4, "len": 4.2},
        {"shot": "back", "in": 1.0, "len": 1.6, "mark": "kraken"},
        {"shot": "eyes", "in": 0.05, "len": 2.5, "tail": 0.8},
        {"shot": "s_kraken", "in": 0.2, "len": 7.6, "tail": 1.2},
        # And an evening off.
        {"shot": "f_cast", "in": 0.3, "len": 3.0, "over": [("An evening's fishing", "title", NAME)], "where": "chip", "over_out": 2.8, "mark": "fish", "mix": 0.8},
        {"shot": "f_fight", "in": 0.4, "len": 3.6},
        {"shot": "f_land", "in": 0.4, "len": 3.2, "tail": 0.8},
        {"title": True, "shot": "a_cover", "in": 0.325, "speed": SLOW, "len": 4.6, "mark": "title"},
    ],
    "music": [("music_finale.ogg", 8 * BAR, "open", "hold+0.2", -1.5, 0.02, 0.3),
              ("music_finale.ogg", 0.0, "hold", "story+0.6", -9.0, 0.6, 1.2),
              ("music_harbour_night.ogg", 12.0, "story", "kraken+0.3", -7.0, 1.0, 1.0),
              ("music_finale.ogg", 8 * BAR, "kraken", "fish+0.5", -6.0, 0.3, 1.0),
              ("music_harbour_day.ogg", 4.0, "fish", "title+0.5", -8.0, 0.8, 1.0)],
    "hits": [("foghorn.ogg", "title+0.2", -2.0)],
}

EDITS["promo"] = {
    # (TikTok's own lettering and buttons cover the bottom third or so, and the right-hand
    # edge: everything to read is kept high, and in from the sides.)
    "size": (1080, 1920), "out": "SeaTheyAreAngry-tiktok.mp4", "poster": ("t_light", 1.0), "tag": "Windows and Linux",
    "rows": [
        {"shot": "t_tide", "in": 0.5, "len": "1.5b", "over": [("October 1987.", "title", 84), ("Something is coming", "text", 52), ("out of the North Sea.", "text", 52)], "where": "high", "mark": "open", "gain": 3.0},
        {"shot": "t_climb", "in": 0.8, "len": "1b"},
        {"shot": "t_gun", "in": 0.0, "len": "1b"},
        {"shot": "t_kick", "in": 0.26, "len": "1b", "over": [("Kick it back in.", "title", 84)], "where": "high"},
        {"shot": "t_drum", "in": 0.3, "len": "1b", "over": [("Blow it up.", "title", 84)], "where": "high"},
        {"shot": "t_light", "in": 0.2, "len": "1.5b", "over": [("It cannot abide", "title", 84), ("the light.", "title", 84)], "where": "high"},
        {"shot": "t_crab", "in": 0.2, "len": "1b"},
        {"shot": "t_taken", "in": 0.1, "len": "1b", "over": [("Don't let it take them.", "title", 76)], "where": "high"},
        {"shot": "t_eel", "in": 0.6, "len": "0.5b"},
        {"shot": "t_eel", "in": 4.6, "len": "0.5b"},
        {"shot": "t_arm", "in": 1.95, "len": "1b"},
        {"shot": "t_rise", "in": 1.9, "len": "0.5b"},
        {"shot": "t_eyes", "in": 0.05, "len": "1b"},
        {"shot": "t_blind", "in": 0.4, "len": "1b", "tail": 1.6},
        {"title": True, "shot": "t_end", "in": 0.30, "speed": SLOW, "len": "2b", "mark": "title"},
    ],
    "music": [("music_finale.ogg", 8 * BAR, "open", "title+2.6", -1.0, 0.02, 2.0)],
    "hits": [("foghorn.ogg", "title+0.1", 0.0)],
}

W, H = 1280, 720


def run(cmd, **kw):
    return subprocess.run([str(c) for c in cmd], check=True, **kw)


def font(kind: str, size: int) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(str(TITLE_FONT if kind == "title" else TEXT_FONT), size)


def draw_lines(img: Image.Image, lines, centre_y: float, gap: float = 1.35) -> None:
    """Lines of text centred on centre_y."""
    d = ImageDraw.Draw(img)
    heights = [size * gap for _, _, size in lines]
    y = centre_y - sum(heights) / 2.0
    for (text, kind, size), h in zip(lines, heights):
        f = font(kind, size)
        box = d.textbbox((0, 0), text, font=f)
        d.text(((W - (box[2] - box[0])) / 2.0 - box[0], y + (h - size) / 2.0), text, font=f, fill=GOLD if kind == "title" else PAPER)
        y += h


def card_png(lines, path: Path) -> None:
    img = Image.new("RGB", (W, H), NIGHT)
    draw_lines(img, lines, H / 2.0)
    img.save(path)


def title_png(path: Path, tag: str, short: bool = False) -> None:
    """The title card: the name, and (but on a short one) what goes under it."""
    img = Image.new("RGB", (W, H), NIGHT)
    d = ImageDraw.Draw(img)
    if H > W:
        draw_lines(img, [("Sea They", "title", 190), ("Are Angry", "title", 190)], H * 0.36, 1.05)
        d.line([(W / 2 - 170, H * 0.485), (W / 2 + 170, H * 0.485)], fill=(120, 98, 55), width=3)
        draw_lines(img, [("Keep the light burning.", "text", 56), ("", "text", 20), (tag, "text", 40)], H * 0.555)
    elif short:
        draw_lines(img, [("SEA THEY ARE ANGRY", "title", 104)], H * 0.49)
    else:
        draw_lines(img, [("SEA THEY ARE ANGRY", "title", 104)], H * 0.42)
        d.line([(W / 2 - 150, H * 0.545), (W / 2 + 150, H * 0.545)], fill=(120, 98, 55), width=2)
        draw_lines(img, [("Keep the light burning.", "text", 34), ("", "text", 14), (tag, "text", 28)], H * 0.68)
    img.save(path)


def end_png(path: Path, tag: str) -> None:
    """The name as the key art has it, to lie over the last shot."""
    under = [("Keep the light burning.", 0.29), (tag, 0.19)]
    if H > W:
        how = dict(title=["Sea They", "Are Angry"], line=0.088, top=0.095, x=0.5, under=under)
    else:
        how = dict(title=["Sea They", "Are Angry"], line=0.150, top=0.05, x=0.22, under=under)
    make_art.lettering((W, H), how).save(path)


def poster_png(path: Path) -> None:
    """The name alone, on a soft shade, to lie over the poster's frame."""
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    shade = Image.new("L", (W, H), 0)
    tall = H > W
    ImageDraw.Draw(shade).rectangle([0, 0, W, H * 0.30] if tall else [0, H * 0.62, W, H], fill=150)
    shade = shade.filter(ImageFilter.GaussianBlur(60))
    img.paste(Image.new("RGBA", (W, H), NIGHT + (255,)), (0, 0), shade)
    if tall:
        draw_lines(img, [("Sea They", "title", 170), ("Are Angry", "title", 170)], H * 0.17, 1.05)
    else:
        draw_lines(img, [("SEA THEY ARE ANGRY", "title", 96)], H * 0.83)
    img.save(path)


def over_png(lines, where: str, path: Path, down: int = 0) -> None:
    """Lettering over footage, with a soft dark edge so it reads on anything."""
    k = H / 1920.0 if H > W else 1.0
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    spots = []
    if where == "high":
        y = H * 0.185
        for text, kind, size in lines:
            f = font(kind, size)
            box = d.textbbox((0, 0), text, font=f)
            spots.append(((W - (box[2] - box[0])) / 2.0 - box[0], y))
            y += size * 1.16
    else:
        x, y = (40, 34 + down) if where == "chip" else (64, H - 96)
        for text, kind, size in lines:
            spots.append((x, y))
            y += size * 1.3
    # (High up and big, a wide soft shade first: there may be a white wall behind it.)
    for spread, blur, dark in ([(24, 46, 170), (5, 10, 235)] if where == "high" else [(2, 3, 235)]) + [(2, 2, 200)]:
        under = Image.new("L", (W, H), 0)
        ud = ImageDraw.Draw(under)
        for (text, kind, size), (x, y) in zip(lines, spots):
            ud.text((x, y), text, font=font(kind, size), fill=dark, stroke_width=spread, stroke_fill=dark)
        under = under.filter(ImageFilter.GaussianBlur(blur))
        img = Image.alpha_composite(img, Image.merge("RGBA", [Image.new("L", (W, H), c) for c in (4, 6, 10)] + [under]))
    d = ImageDraw.Draw(img)
    for (text, kind, size), (x, y) in zip(lines, spots):
        d.text((x, y), text, font=font(kind, size), fill=(GOLD if kind == "title" else PAPER) + (255,))
    img.save(path)


def rec_mark(work: Path, take: str) -> float:
    log = (work / f"{take}.log").read_text(errors="replace")
    m = re.search(r"^REC ([0-9.]+)", log, re.M)
    if not m:
        sys.exit(f"{take}.log has no REC mark: record the take again")
    return float(m.group(1))


def end_of(spec, now: float, grid):
    """When a row ends. Bars are counted on the music's own grid, so cuts never drift; the
    grid starts again after anything given in seconds."""
    if isinstance(spec, (int, float)):
        return now + float(spec), None
    m = re.fullmatch(r"([0-9.]+)b(?:\+([0-9.]+))?", spec)
    if grid is None:
        grid = now
    done = round((now - grid) / BAR * 4) / 4.0
    return grid + (done + float(m.group(1))) * BAR + float(m.group(2) or 0.0), grid


def loudness(path: Path) -> dict:
    out = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-i", str(path), "-af", "ebur128=peak=true", "-f", "null", "-"],
                         capture_output=True, text=True).stderr
    tail = out[out.rfind("Summary:"):]
    return {"I": float(re.search(r"I:\s+(-?[0-9.]+) LUFS", tail).group(1)),
            "LRA": float(re.search(r"LRA:\s+(-?[0-9.]+) LU", tail).group(1)),
            "TP": float(re.search(r"Peak:\s+(-?[0-9.]+) dBFS", tail).group(1))}


def picture(work: Path, edit: Path, i: int, s: dict, tag: str) -> Path:
    """One row's footage, `lead` frames longer at its head if it dissolves in."""
    seg = edit / f"seg_{i:02d}.mp4"
    o = s["row"]
    n = s["frames"] + s["lead"]
    dur = n / FPS
    enc = ["-frames:v", n, "-r", FPS, "-c:v", "libx264", "-preset", "fast", "-crf", "12", "-pix_fmt", "yuv420p", "-an", seg]
    if "shot" not in o:
        png = edit / f"card_{i:02d}.png"
        if "title" in o:
            title_png(png, tag, bool(o.get("short")))
        else:
            card_png(o["card"], png)
        slow = "title" in o and not o.get("short")
        fades = f"fade=t=in:d={0.5 if slow else 0.15},fade=t=out:st={dur - (0.9 if slow else 0.2):.3f}:d={0.9 if slow else 0.2}"
        run(["ffmpeg", "-y", "-loglevel", "error", "-loop", "1", "-framerate", FPS, "-i", png, "-vf", f"{fades},format=yuv420p"] + enc)
        return seg
    speed = float(o.get("speed", 1.0))
    start = rec_mark(work, o["shot"]) + float(o.get("in", 0.0)) - s["lead"] / FPS * speed
    vf = [f"setpts=PTS/{speed}"] if speed != 1.0 else []
    vf.append(f"fps={FPS}")
    if "zoom" in o:
        z = float(o["zoom"])
        x, y = o.get("zoom_at", (0.5, 0.5))
        vf.append(f"crop=iw/{z}:ih/{z}:(iw-iw/{z})*{x}:(ih-ih/{z})*{y}")
    vf += [f"scale={W}:{H}:flags=lanczos", "setsar=1"]
    if "eq" in o:
        vf.append("eq=" + o["eq"])
    if "fade_in" in o:
        vf.append(f"fade=t=in:d={o['fade_in']}")
    if "fade_out" in o:
        vf.append(f"fade=t=out:st={dur - o['fade_out']:.3f}:d={o['fade_out']}")
    cmd = ["ffmpeg", "-y", "-loglevel", "error", "-ss", f"{start:.3f}", "-i", work / f"{o['shot']}.avi"]
    if "title" in o:
        png = edit / f"end_{i:02d}.png"
        end_png(png, tag)
        cmd += ["-loop", "1", "-framerate", FPS, "-i", png, "-filter_complex",
                f"[0:v]{','.join(vf)}[v];[1:v]fade=t=in:st=0.15:d=0.7:alpha=1[t];[v][t]overlay=format=auto,"
                f"fade=t=out:st={dur - 0.9:.3f}:d=0.9,format=yuv420p[o]", "-map", "[o]"]
    elif "over" in o:
        png = edit / f"over_{i:02d}.png"
        where = o.get("where", "low")
        over_png(o["over"], where, png, int(o.get("down", 0)))
        quick = 0.12 if where == "high" else 0.4
        come = float(o.get("over_in", 0.05 if where == "high" else 0.4)) + s["lead"] / FPS
        go = float(o.get("over_out", dur - 0.1)) + s["lead"] / FPS
        cmd += ["-loop", "1", "-framerate", FPS, "-i", png, "-filter_complex",
                f"[0:v]{','.join(vf)}[v];[1:v]fade=t=in:st={come:.3f}:d={quick}:alpha=1,fade=t=out:st={go - quick:.3f}:d={quick}:alpha=1[t];[v][t]overlay=format=auto,format=yuv420p[o]",
                "-map", "[o]"]
    else:
        cmd += ["-vf", ",".join(vf) + ",format=yuv420p"]
    run(cmd + enc)
    return seg


def main() -> None:
    global W, H
    if len(sys.argv) < 3 or sys.argv[2] not in EDITS:
        sys.exit(__doc__)
    work = Path(sys.argv[1]).resolve()
    name = sys.argv[2]
    e = EDITS[name]
    W, H = e["size"]
    out = Path(sys.argv[3]).resolve() if len(sys.argv) > 3 else ROOT / "itch/trailer" / e["out"]
    edit = work / f"edit_{name}"
    edit.mkdir(parents=True, exist_ok=True)
    out.parent.mkdir(parents=True, exist_ok=True)

    # ---- timings (whole frames) ----
    segs, marks = [], {}
    t, grid = 0.0, None
    for row in e["rows"]:
        end, grid = end_of(row["len"], t, grid)
        f0, f1 = round(t * FPS), round(end * FPS)
        if "mark" in row:
            marks[row["mark"]] = f0 / FPS
        segs.append({"row": row, "start": f0 / FPS, "frames": f1 - f0, "lead": round(float(row.get("mix", 0.0)) * FPS)})
        t = end
    total = round(t * FPS) / FPS

    def when(spec: str) -> float:
        m = re.fullmatch(r"([a-z]+)([+-][0-9.]+)?", spec)
        return marks[m.group(1)] + float(m.group(2) or 0.0)

    # ---- pictures ----
    # Rows run together end to end; one that dissolves in is made that much longer at its
    # head, which lies over the end of what came before it.
    pieces = [picture(work, edit, i, s, e["tag"]) for i, s in enumerate(segs)]
    groups = [[0]]
    for i in range(1, len(segs)):
        if segs[i]["lead"] > 0:
            groups.append([i])
        else:
            groups[-1].append(i)
    joined = []
    for k, g in enumerate(groups):
        listing = edit / f"list_{k}.txt"
        listing.write_text("".join(f"file '{pieces[i]}'\n" for i in g))
        part = edit / f"part_{k}.mp4"
        run(["ffmpeg", "-y", "-loglevel", "error", "-f", "concat", "-safe", "0", "-i", listing, "-c", "copy", part])
        joined.append(part)
    silent = edit / "picture.mp4"
    if len(joined) == 1:
        joined[0].replace(silent)
    else:
        ins, graph, last = [], [], "[0:v]"
        for p in joined:
            ins += ["-i", p]
        for k in range(1, len(joined)):
            s = segs[groups[k][0]]
            d = s["lead"] / FPS
            graph.append(f"{last}[{k}:v]xfade=transition=fade:duration={d:.4f}:offset={s['start'] - d:.4f}[x{k}]")
            last = f"[x{k}]"
        run(["ffmpeg", "-y", "-loglevel", "error"] + ins + ["-filter_complex", ";".join(graph), "-map", last, "-r", FPS,
             "-c:v", "libx264", "-preset", "fast", "-crf", "12", "-pix_fmt", "yuv420p", silent])

    # ---- sound ----
    inputs, chains, mix = [], [], []

    def add(path, chain: str, at: float) -> None:
        n = len(inputs) // 2
        inputs.extend(["-i", str(path)])
        chains.append(f"[{n}:a]{chain},aformat=sample_fmts=fltp:sample_rates=48000:channel_layouts=stereo,adelay={max(0, round(at * 1000))}:all=1[a{n}]")
        mix.append(f"[a{n}]")

    for f, src, a, b, db, fin, fout in e["music"]:
        t0, t1 = when(a), min(when(b), total)
        add(AUDIO / f, f"aloop=loop=-1:size=2e9,atrim=start={src:.4f}:duration={t1 - t0:.3f},asetpts=PTS-STARTPTS,volume={db}dB,"
            f"afade=t=in:d={fin},afade=t=out:st={t1 - t0 - fout:.3f}:d={fout}", t0)
    for f, a, db in e["hits"]:
        add(AUDIO / f, f"volume={db}dB", when(a))
    for s in segs:
        o = s["row"]
        if "shot" not in o or float(o.get("speed", 1.0)) != 1.0:
            continue
        lead = s["lead"] / FPS
        start = rec_mark(work, o["shot"]) + float(o.get("in", 0.0)) - lead
        dur = s["frames"] / FPS + lead + float(o.get("tail", 0.0))
        fout = max(0.05, float(o.get("tail", 0.0)))
        add(work / f"{o['shot']}.avi",
            f"atrim=start={start:.3f}:duration={dur:.3f},asetpts=PTS-STARTPTS,volume={float(o.get('gain', 0.0)):.1f}dB,"
            f"afade=t=in:d={max(0.04, lead):.3f},afade=t=out:st={dur - fout:.3f}:d={fout:.3f}", s["start"] - lead)
    raw = edit / "mix_raw.wav"
    graph = ";".join(chains) + ";" + "".join(mix) + f"amix=inputs={len(mix)}:normalize=0:duration=longest,apad,atrim=duration={total:.3f},afade=t=out:st={total - 1.2:.3f}:d=1.2[out]"
    run(["ffmpeg", "-y", "-loglevel", "error"] + inputs + ["-filter_complex", graph, "-map", "[out]", "-ar", "48000", "-c:a", "pcm_s24le", raw])
    # To -14 LUFS: a plain gain, then a limiter holding the peaks under -1 dBTP, and again
    # (the limiter takes a little loudness off, so the gain is measured again).
    mixed = edit / "mix.wav"
    gain = -14.0 - loudness(raw)["I"]
    for _ in range(4):
        run(["ffmpeg", "-y", "-loglevel", "error", "-i", raw, "-af",
             f"volume={gain:.2f}dB,alimiter=limit=-2.0dB:level=false:attack=3:release=60,aresample=48000", "-c:a", "pcm_s24le", mixed])
        got = loudness(mixed)
        if abs(got["I"] + 14.0) < 0.15:
            break
        gain += -14.0 - got["I"]

    # ---- together ----
    run(["ffmpeg", "-y", "-loglevel", "error", "-i", silent, "-i", mixed, "-map", "0:v", "-map", "1:a",
         "-c:v", "libx264", "-preset", "slow", "-crf", "20", "-pix_fmt", "yuv420p", "-profile:v", "high", "-r", FPS,
         "-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-t", f"{total:.3f}", "-movflags", "+faststart", out])
    final = loudness(out)

    # ---- the poster ----
    poster = out.with_name(out.stem + "-poster.jpg")
    frame, letters = edit / "poster_frame.png", edit / "poster_title.png"
    poster_png(letters)
    take, at = e["poster"]
    run(["ffmpeg", "-y", "-loglevel", "error", "-ss", f"{rec_mark(work, take) + at:.3f}", "-i", work / f"{take}.avi",
         "-frames:v", "1", "-vf", f"scale={W}:{H}:flags=lanczos", frame])
    Image.alpha_composite(Image.open(frame).convert("RGBA"), Image.open(letters)).convert("RGB").save(poster, quality=90, optimize=True)

    print(f"{out}: {total:.2f} s, {out.stat().st_size / 1e6:.1f} MB")
    print(f"sound: {final['I']:.1f} LUFS integrated, range {final['LRA']:.1f} LU, true peak {final['TP']:.1f} dBTP")
    for s in segs:
        o = s["row"]
        what = ("TITLE over " if "title" in o and "shot" in o else "") + o.get("shot", "") or ("TITLE" if "title" in o else "card: " + " / ".join(l[0] for l in o["card"]))
        print(f"  {s['start']:6.2f}  {s['frames'] / FPS:5.2f} s  {what}")
    print(json.dumps({k: round(v, 3) for k, v in marks.items()}))


if __name__ == "__main__":
    main()
