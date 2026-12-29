"""Cuts the 0.7.2 trailer together from tools/render_trailer.py's shots.

  python tools/edit_trailer.py --shots <folder> --out export/trailer/<name>.mp4 [--tall] [--narrator chris] [--music <file>]
                               [--lang uk --ref <the English shots' folder>]   # each clip stretched to its lines

EDIT below is the cut: which seconds of which filmed stretch, the clock shown over it, the narrator's lines (nar) and where a
fade goes. Subtitles come from the voice takes the game logged while filming. Sound: every clip runs AIR s over its cuts so that
nothing clicks; the music (if any) ducks under voices; the whole mix goes to -14 LUFS (YouTube's level).
"""
import argparse
import json
import os
import subprocess
from concurrent.futures import ThreadPoolExecutor

from make_screenplay_page import ROOT, caption, caption_table
from make_trailer_voice import OUT as NARRATOR, lines as narrator_lines

FPS = 30
AIR = 0.25
BAR = 0.1          # of the height, wide only
SWEAR = (1.20, 1.66)   # s into cop_smog: the word under the radio squelch

# (shot, stretch, from s, length s, {clock, nar: [[line, at s]], tail: s its sound runs on under the next picture, fade_in, fade_out,
#  dark: s from which the picture stays black (the same in every language: the game's own next picture comes up behind it), gamma, vol}); shot None = black.
EDIT = [
    ("room", "room", 0.0, 7.0, {"nar": [[1, 0.5]], "tail": 1.8, "fade_in": 0.6}),
    ("garage", "garage", 0.8, 3.3, {"clock": "06:10"}),
    ("city", "city", 0.0, 6.0, {"nar": [[2, 0.2]]}),
    ("exec", "exec_stairs", 0.6, 4.0, {"clock": "08:10", "nar": [[3, 0.8]]}),
    ("exec", "exec_cab", 0.0, 6.1, {}),
    ("tourist", "tourist_cab", 0.0, 8.4, {"clock": "09:40"}),
    ("tourist", "dive", 0.0, 5.4, {}),
    ("vip", "burst", 0.9, 2.6, {"clock": "11:45"}),
    ("vip", "vip", 0.2, 8.8, {}),
    ("elder", "elder_cab", 0.1, 4.6, {"clock": "13:20", "tail": 3.0}),
    ("elder", "elder", 17.4, 4.0, {}),
    ("noodles", "noodles", 15.9, 3.1, {"clock": "13:45"}),
    ("couple", "couple", 0.1, 9.1, {"clock": "16:30"}),
    ("scrape", "scrape", 0.0, 2.3, {"clock": "18:00", "nar": [[4, 0.1]]}),
    ("streamer", "streamer", 0.6, 3.1, {}),
    ("worker", "worker", 0.8, 5.3, {}),
    ("fuel", "fuel", 15.8, 3.3, {"clock": "19:10"}),
    ("android", "android", 0.1, 11.6, {"clock": "19:30"}),
    ("rage", "rage", 0.0, 10.4, {"clock": "20:15", "nar": [[5, 8.4]]}),
    ("partier", "partier_stairs", 1.2, 2.8, {"clock": "21:05"}),
    ("partier", "partier_cab", 0.0, 9.3, {}),
    ("shady", "shady", 0.1, 4.8, {"clock": "21:40"}),
    ("police", "lights", 0.0, 7.0, {"clock": "21:42", "tail": 0.4}),
    ("police", "cops_cab", 0.0, 4.2, {}),
    ("police", "choice", 0.0, 2.4, {}),
    ("police", "chase", 0.3, 4.0, {}),
    ("police", "behind", 3.1, 2.3, {}),
    ("police", "wreck", 0.0, 2.2, {"gamma": 1.35}),
    ("lost", "lost", 1.8, 2.4, {"clock": "21:50"}),
    ("lost", "lost", 6.6, 3.8, {}),
    ("lost", "lost", 10.8, 1.3, {}),
    ("lost", "lost_driver", 0.1, 2.7, {}),
    ("arrive", "arrive", 0.5, 2.3, {"clock": "22:00", "gamma": 1.6}),
    ("fridge", "fridge", 3.3, 6.0, {}),
    ("tea", "tea", 3.4, 2.5, {}),
    ("tv", "tv", 0.0, 13.2, {"clock": "22:20"}),
    ("bed", "bed", 0.0, 4.6, {"clock": "22:30", "dark": 2.4}),
    (None, "", 0.0, 3.7, {"nar": [[6, 0.2]]}),
    ("again", "again", 0.0, 6.1, {"nar": [[7, 0.7]], "fade_in": 0.6}),
    ("again", "door", 0.0, 1.7, {}),
    ("logo", "logo", 0.0, 5.6, {"fade_out": 0.7}),
]


def fit(edit, a, logs):
    """The cut for another language: a clip starts as long before its first line, and ends as long after its last one, as in English."""
    out = []
    for shot, seg, start, length, o in edit:
        o = dict(o)
        if out and out[-1][:2] == (shot, seg) and out[-1][2] + out[-1][3] > start:   # (the picture before ran on into this one)
            start = out[-1][2] + out[-1][3]
        if shot:
            ref = json.load(open(os.path.join(a.ref, shot + ".json")))
            now = logs.get(shot) or logs.setdefault(shot, json.load(open(os.path.join(a.shots, shot + ".json"))))
            r0, n0 = ref["segs"][seg][0] / ref["fps"], now["segs"][seg][0] / now["fps"]
            said, left = [], [[t, f / now["fps"] - n0] for f, t in now["takes"]]
            for f, take in ref["takes"]:
                s = f / ref["fps"] - r0
                if -AIR <= s - start < length - 0.2:
                    hit = next((x for x in left if x[0] == take and x[1] > -AIR - 0.1), None)
                    if hit is None:
                        print("  %s/%s: %s wasn't said" % (shot, seg, take))
                        continue
                    left.remove(hit)
                    said.append([s, s + take_length(take, "en"), hit[1], hit[1] + take_length(take, a.lang)])
            if said:
                was_end, now_end = said[-1][1], said[-1][3]
                new = max(0.0, start + said[0][2] - said[0][0])
                # A line that runs on under the next picture (tail): the picture itself stays as long, the line at most as far.
                grow = (now_end - new) - (was_end - start)
                o["nar"] = [[n, at + grow] if at > was_end - start else [n, at] for n, at in o.get("nar", [])]
                if was_end - start > length:
                    grow = max(0.0, now_end - new - length - o.get("tail", 0.0))
                start, length = new, max(length * 0.7, length + grow)
                # The narrator, speaking first, makes room for the line.
                o["nar"] = [[n, max(0.1, min(at, said[0][2] - new - nar_length(a, n) - 0.05))] if at < said[0][2] - new else [n, at] for n, at in o["nar"]]
            length = min(length, (now["segs"][seg][1] / now["fps"] - n0) - start)
            over = said[-1][3] - start - length if said else 0.0   # (the film of this shot ends before the line does)
            if over > 0.0:
                after = [x[0] for x in now["segs"].values() if 0 <= x[0] / now["fps"] - n0 - start - length < 0.15]
                o["tail"] = 0.0 if after else over + 0.1   # (filmed on without a break: the next picture has the rest of it)
        elif out and o.get("nar"):
            late = max(0.0, out[-1][4].get("tail", 0.0) if out[-1][4].get("tail", 0.0) < 1.0 else 0.0)
            o["nar"] = [[n, at + late] for n, at in o["nar"]]
        for n, at in o.get("nar", []):
            length = max(length, min(length + 1.5, at + seconds(os.path.join(NARRATOR, a.narrator, "nar_%d.mp3" % n)) + 0.2)) if shot is None else length
        out.append((shot, seg, start, length, o))
    return out


def nar_length(a, n):
    return seconds(os.path.join(NARRATOR, a.narrator, "nar_%d.mp3" % n))


def take_length(take, lang):
    return seconds(os.path.join(ROOT, "assets", "audio", "voice", lang, take + ".mp3"))


def run(args):
    r = subprocess.run(["ffmpeg", "-v", "error", "-y"] + args, capture_output=True, text=True)
    if r.returncode:
        raise SystemExit("ffmpeg: " + r.stderr[-1500:] + "\n" + " ".join(args)[:600])


def seconds(path):
    return float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", path],
                                capture_output=True, text=True, check=True).stdout)


def stamp(t):
    return "%d:%02d:%05.2f" % (t // 3600, t // 60 % 60, t % 60)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--shots", required=True)
    p.add_argument("--out", required=True)
    p.add_argument("--tall", action="store_true")
    p.add_argument("--narrator", default="bella")
    p.add_argument("--music")
    p.add_argument("--lang", default="en", choices=["en", "uk", "ru"])
    p.add_argument("--ref")
    p.add_argument("--keep", action="store_true", help="the clips are cut already: only the sound and the final film again")
    p.add_argument("--recut", default="", help="with --keep: these shots (tv,room) were filmed again, cut them anew")
    a = p.parse_args()
    w, h = (1080, 1920) if a.tall else (1920, 1080)
    tmp = os.path.splitext(os.path.abspath(a.out))[0] + "_parts"
    os.makedirs(tmp, exist_ok=True)
    logs, table, spoken = {}, caption_table(a.lang), narrator_lines(a.lang)
    clips, subs, clocks, voices, squelch = [], [], [], [], []
    t = 0.0
    edit = EDIT if a.lang == "en" else fit(EDIT, a, logs)
    for i, (shot, seg, start, length, o) in enumerate(edit):
        if shot is None:
            clips.append({"i": i, "src": None, "from": 0.0, "len": length, "speed": 1.0, "at": t, "o": o})
            log = {"fps": FPS, "segs": {}, "takes": []}
        else:
            log = logs.get(shot) or logs.setdefault(shot, json.load(open(os.path.join(a.shots, shot + ".json"))))
        f0, f1 = log["segs"].get(seg, [0, 1e9])
        speed = o.get("speed", 1.0)
        at = f0 / log["fps"] + start
        if at + length * speed > f1 / log["fps"] + 0.05:
            print("  short: %s/%s has %.1f s, the cut wants %.1f" % (shot, seg, (f1 - f0) / log["fps"], start + length * speed))
        if shot:
            clips.append({"i": i, "src": os.path.join(a.shots, shot + ".avi"), "from": at, "len": length, "speed": speed, "at": t, "o": o})
        for frame, take in log["takes"]:
            s = (frame / log["fps"] - at) / speed
            if -AIR <= s < length - 0.2:
                dur = seconds(os.path.join(ROOT, "assets", "audio", "voice", a.lang, take + ".mp3")) / speed
                if take != "driver_yawn_f":
                    subs.append([t + max(s, 0), min(t + s + dur, t + length + o.get("tail", 0.2)), caption(take, table).replace("shit", "s***"), "Say"])
                if s + dur > length + o.get("tail", 0.0) + 0.15:
                    print("  cut off: %s runs %.1f s past %s" % (take, s + dur - length, seg))
                if take == "cop_smog" and a.lang == "en":   # (milder words in the others)
                    squelch.append(t + s + SWEAR[0])
        for n, s in o.get("nar", []):
            path = os.path.join(NARRATOR, a.narrator, "nar_%d.mp3" % n)
            voices.append([t + s, path])
            subs.append([t + s, t + s + seconds(path), spoken[n - 1], "Nar"])
        if "clock" in o:
            clocks.append([t + 0.1, t + 2.0, o["clock"]])
        for n, s in o.get("nar", []):   # talking over somebody?
            e = s + seconds(os.path.join(NARRATOR, a.narrator, "nar_%d.mp3" % n))
            for x in [x for x in subs if x[3] == "Say" and x[0] < t + e - 0.05 and x[1] > t + s + 0.05]:
                print("  narrator %d (%.1f-%.1f) over: %s (%.1f-%.1f)" % (n, t + s, t + e, x[2], x[0], x[1]))
        t += length
    total = t
    subs.sort()
    for x, y in zip(subs, subs[1:]):
        x[1] = min(x[1], y[0] - 0.02) if y[0] < x[1] else x[1]

    def cut(c):
        o, base = c["o"], os.path.join(tmp, "%02d" % c["i"])
        if a.keep and EDIT[c["i"]][0] not in a.recut.split(","):
            c["lead"] = min(AIR, c["from"]) / c["speed"] if c["src"] else 0.0
            return
        n = round((c["at"] + c["len"]) * FPS) - round(c["at"] * FPS)
        vf = "setpts=(PTS-STARTPTS)/%g,fps=%d,scale=%d:%d:force_original_aspect_ratio=increase:out_range=tv,crop=%d:%d" % (c["speed"], FPS, w, h, w, h)
        if c["src"] is None:
            run(["-f", "lavfi", "-i", "color=black:s=%dx%d:r=%d" % (w, h, FPS), "-frames:v", str(n), "-vf", "setsar=1,format=yuv420p",
                 "-c:v", "libx264", "-preset", "veryfast", "-crf", "12", base + ".mp4"])
            c["lead"] = 0.0
            return run(["-f", "lavfi", "-i", "anullsrc=r=48000:cl=stereo", "-t", "%.4f" % c["len"], base + ".wav"])
        if "gamma" in o:
            vf += ",eq=gamma=%g" % o["gamma"]
        if "dark" in o:
            vf += ",fade=out:st=%g:d=0.6" % o["dark"]
        if o.get("fade_in"):
            vf += ",fade=in:st=0:d=%g" % o["fade_in"]
        if o.get("fade_out"):
            vf += ",fade=out:st=%g:d=%g" % (c["len"] - o["fade_out"], o["fade_out"])
        run(["-ss", "%.4f" % c["from"], "-i", c["src"], "-an", "-vf", vf + ",tpad=stop_mode=clone:stop_duration=2,setsar=1,format=yuv420p",
             "-frames:v", str(n), "-c:v", "libx264", "-preset", "veryfast", "-crf", "12", base + ".mp4"])
        lead = min(AIR, c["from"])
        c["lead"] = lead / c["speed"]
        full = c["len"] + c["lead"] + max(AIR, o.get("tail", 0.0))
        run(["-ss", "%.4f" % (c["from"] - lead), "-i", c["src"], "-t", "%.4f" % full, "-vn", "-af",
             "atempo=%g,volume=%gdB,afade=in:st=0:d=%g,afade=out:st=%g:d=%g,apad,atrim=0:%g" % (
                 c["speed"], o.get("vol", 0.0), o.get("fade_in", AIR), full - max(AIR, o.get("fade_out", 0)), max(AIR, o.get("fade_out", 0)), full),
             "-ar", "48000", "-ac", "2", base + ".wav"])

    with ThreadPoolExecutor(3) as pool:
        list(pool.map(cut, clips))
    with open(os.path.join(tmp, "list.txt"), "w") as f:
        f.writelines("file '%02d.mp4'\n" % c["i"] for c in clips)

    # Sound: game, voices over it, music under both.
    # (every sound padded to the whole length: with inputs ending one by one amix stopped at the end of the first clip, 2026-12-28)
    whole = "apad=whole_dur=%.3f" % total
    ins, chain = [], []
    for k, c in enumerate(clips):
        ins += ["-i", os.path.join(tmp, "%02d.wav" % c["i"])]
        chain.append("[%d]adelay=%d:all=1,%s[g%d]" % (k, max(0, round((c["at"] - c["lead"]) * 1000)), whole, k))
    chain.append("".join("[g%d]" % k for k in range(len(clips))) + "amix=inputs=%d:normalize=0[game0]" % len(clips))
    swear = "+".join("between(t,%.3f,%.3f)" % (s, s + SWEAR[1] - SWEAR[0]) for s in squelch) or "0"
    chain.append("[game0]volume=0:enable='%s'[game1]" % swear)
    k = len(clips)
    names = ["game2"]
    duck = "+".join("between(t,%.3f,%.3f)" % (s, s + seconds(v)) for s, v in voices) or "0"
    chain.append("[game1]volume=0.55:enable='%s'[game2]" % duck)
    for s, v in voices:
        ins += ["-i", v]
        chain.append("[%d]aresample=48000,aformat=channel_layouts=stereo,volume=2dB,adelay=%d:all=1,%s[n%d]" % (k, round(s * 1000), whole, k))
        names.append("n%d" % k)
        k += 1
    for s in squelch:
        d = SWEAR[1] - SWEAR[0]
        chain.append("anoisesrc=d=%g:c=white:r=48000:a=0.35,highpass=f=900,lowpass=f=3200,afade=in:d=0.01,afade=out:st=%g:d=0.03,"
                     "aformat=channel_layouts=stereo,adelay=%d:all=1,%s[sq%d]" % (d, d - 0.03, round(s * 1000), whole, len(names)))
        names.append("sq%d" % len(names))
    chain.append("".join("[%s]" % x for x in names) + "amix=inputs=%d:normalize=0[voice]" % len(names))
    # (in two steps: with the music in the same graph ffmpeg locked up on the wide cut)
    said = os.path.join(tmp, "voice.wav")
    chain.append("[voice]apad=whole_dur=%.3f,atrim=0:%.3f[all]" % (total, total))
    run(ins + ["-filter_complex", ";".join(chain), "-map", "[all]", "-ar", "48000", "-c:a", "pcm_f32le", said])
    wav = os.path.join(tmp, "mix.wav")
    end = "atrim=0:%.3f,loudnorm=I=-14:TP=-1.5:LRA=14,aresample=48000[out]" % total
    if a.music:
        run(["-i", said, "-i", a.music, "-i", said, "-filter_complex",
             "[1]aresample=48000,aformat=channel_layouts=stereo,atempo=%g,volume=-5dB[m0];" % (seconds(a.music) / total) +
             "[m0][2]sidechaincompress=threshold=0.05:ratio=5:attack=40:release=500[m1];[0][m1]amix=inputs=2:normalize=0," + end,
             "-map", "[out]", wav])
    else:
        run(["-i", said, "-filter_complex", "[0]" + end, "-map", "[out]", wav])

    for path in [said, wav]:
        if abs(seconds(path) - total) > 0.2:
            raise SystemExit("the sound is %.1f s, the film %.1f s: %s" % (seconds(path), total, path))

    # Subtitles: characters white, the narrator yellow; the clock top left.
    size, edge = (38, int(h * 0.012)) if not a.tall else (58, int(h * 0.2))
    with open(os.path.join(tmp, "subs.ass"), "w", encoding="utf-8") as f:
        f.write("[Script Info]\nPlayResX: %d\nPlayResY: %d\nWrapStyle: 0\n\n[V4+ Styles]\nFormat: Name,Fontname,Fontsize,PrimaryColour,OutlineColour,"
                "BackColour,Bold,BorderStyle,Outline,Shadow,Alignment,MarginL,MarginR,MarginV\n" % (w, h))
        side = 90 if a.tall else 200
        f.write("Style: Say,Roboto,%d,&H00FFFFFF,&H00100810,&H80000000,0,1,3,1,2,%d,%d,%d\n" % (size, side, side, edge))
        f.write("Style: Nar,Roboto,%d,&H0047D4FF,&H00100810,&H80000000,0,1,3,1,2,%d,%d,%d\n" % (size, side, side, edge))
        f.write("Style: Clock,Roboto,%d,&H0047D4FF,&H00100810,&H80000000,1,1,3,1,7,%d,60,%d\n" % (
            54 if not a.tall else 72, 70, int(h * (BAR + 0.03)) if not a.tall else 150))
        f.write("\n[Events]\nFormat: Layer,Start,End,Style,Text\n")
        for s, e, text, style in subs:
            f.write("Dialogue: 0,%s,%s,%s,%s\n" % (stamp(s), stamp(e), style, text))
        for s, e, text in clocks:
            f.write("Dialogue: 1,%s,%s,Clock,{\\fad(120,250)}%s\n" % (stamp(s), stamp(e), text))
    bars = "" if a.tall else "drawbox=0:0:iw:ih*%g:black:fill,drawbox=0:ih*%g:iw:ih:black:fill," % (BAR, 1 - BAR)
    fonts = os.path.join(ROOT, "assets", "ui", "fonts").replace("\\", "/").replace(":", "\\:")
    ass = os.path.join(tmp, "subs.ass").replace("\\", "/").replace(":", "\\:")
    run(["-f", "concat", "-safe", "0", "-i", os.path.join(tmp, "list.txt"), "-i", wav, "-vf",
         "%sass='%s':fontsdir='%s'" % (bars, ass, fonts), "-map", "0:v", "-map", "1:a", "-c:v", "libx264", "-preset", "medium", "-crf", "17",
         "-pix_fmt", "yuv420p", "-color_range", "tv", "-c:a", "aac", "-b:a", "256k", "-movflags", "+faststart", "-t", "%.3f" % total, a.out])
    print("%s  %d:%04.1f" % (a.out, total // 60, total % 60))


if __name__ == "__main__":
    main()
