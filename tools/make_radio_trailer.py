"""Cuts the radio trailer of 0.8.0 (about 80 s) from the r_* shots of scripts/trailer_shots.gd.

  python tools/render_trailer.py --project <copy> --out <folder> --lang uk r_dial r_city r_driver r_exec r_coast r_vip r_patrol r_shady r_award r_partier logo
  python tools/make_radio_trailer.py --shots <folder> --out export/trailer/<name>.mp4 [--lang uk] [--tall]   (tall = 9:16, the shots filmed with --tall too)

The shots carry the game's own sound (engine, city, passengers); the radio itself (music, static, announcers) is laid on here, so
that a song runs on over a cut. CUT = the pictures, each as long as what is said over it; MUSIC = which song from which clip.
"""
import argparse
import json
import os
import subprocess
from concurrent.futures import ThreadPoolExecutor

from edit_trailer import AIR, FPS, run, seconds, stamp
from make_screenplay_page import ROOT, caption, caption_table

MUSIC_DIR = os.path.join(ROOT, "assets", "audio", "music")

# (shot, stretch, from s, length s, {air: [[take on the radio, at s]], game: dB of the shot's own sound, title, fade_in, fade_out})
# length None = until the last thing said in it is over (+ rest)
CUT = [
    ("r_dial", "dial", 0.0, 6.6, {"fade_in": 0.5, "game": -9}),
    ("r_city", "city", 0.0, None, {"air": [["jingle_crown_3", 0.3]], "title": "Diamond Station · 106.6", "game": -6, "rest": 0.2}),
    ("r_city", "smog", 0.0, None, {"air": [["open_crown_1", 0.9], ["news_crown_4", 3.4]], "rest": 0.2}),
    ("r_city", "traffic", 0.0, None, {"air": [["news_crown_11", 0.3], ["close_crown_1", 4.8]], "game": -13, "rest": 0.3}),   # (last, as in the game)
    ("r_driver", "driver", 0.0, None, {"air": [["ad_crown_7", 0.3]], "rest": 0.7}),
    ("r_exec", "exec", 0.2, None, {"rest": 0.5}),
    ("r_coast", "coast", 0.0, None, {"air": [["jingle_palace_2", 0.8]], "title": "Rich FM · 90.4", "rest": 0.2}),
    ("r_coast", "villas", 0.0, None, {"air": [["news_palace_8", 0.3]], "rest": 0.3}),
    ("r_vip", "vip", 0.2, None, {"rest": 0.5}),
    ("r_patrol", "patrol", 1.8, None, {"air": [["scan_police_2", 0.5]], "game": -34, "rest": 0.2}),
    ("r_shady", "shady", 0.3, None, {"rest": 0.4}),
    ("r_award", "award", 0.0, 4.6, {}),
    ("r_partier", "partier", 0.3, None, {"rest": 0.6}),
    ("logo", "logo", 0.0, 5.2, {"fade_out": 0.8}),
]
# (file, from s of the file, first clip, clip it ends before, dB alone); the news has the station's own bed
MUSIC = [("synthwave", 40.0, 1, 2, -5.0), ("bed_crown", 0.0, 2, 4, -5.0), ("breakbeat", 45.0, 4, 6, -6.0),
         ("noir_jazz", 30.0, 6, 9, -4.0), ("rusty_workhorse_taxi", 0.0, 11, 14, -4.0)]


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--shots", required=True)
    p.add_argument("--out", required=True)
    p.add_argument("--lang", default="uk", choices=["en", "uk", "ru"])
    p.add_argument("--song-from", type=float, default=60.0, help="s into the award song")
    p.add_argument("--tall", action="store_true")
    a = p.parse_args()
    w, h = (1080, 1920) if a.tall else (1920, 1080)
    tmp = os.path.splitext(os.path.abspath(a.out))[0] + "_parts"
    os.makedirs(tmp, exist_ok=True)
    table = caption_table(a.lang)
    voice = lambda take: os.path.join(ROOT, "assets", "audio", "voice", a.lang, take + ".mp3")
    logs, clips, subs, titles, air, talk = {}, [], [], [], [], []
    t = 0.0
    for i, (shot, seg, start, length, o) in enumerate(CUT):
        log = logs.setdefault(shot, json.load(open(os.path.join(a.shots, shot + ".json"))))
        f0, f1 = [x / log["fps"] for x in log["segs"][seg]]
        said = [[at, take, True] for take, at in o.get("air", [])]
        said += [[f / log["fps"] - f0 - start, take, False] for f, take in log["takes"]
                 if f0 + start - 0.1 <= f / log["fps"] < f1 and take.startswith("pax_")]
        if length is None:
            length = max(at + seconds(voice(take)) for at, take, _ in said) + o["rest"]
        if f0 + start + length > f1 + 0.05:
            print("  short: %s has %.1f s, the cut wants %.1f" % (seg, f1 - f0 - start, length))
        for at, take, on_air in said:
            subs.append([t + at, t + at + seconds(voice(take)), caption(take, table), "Air" if on_air else "Say"])
            talk.append([t + at, t + at + seconds(voice(take))])
            if on_air:
                air.append([t + at, voice(take), take.startswith("scan_")])
        if "title" in o:
            titles.append([t + 0.2, t + 3.4, o["title"]])
        clips.append({"i": i, "src": os.path.join(a.shots, shot + ".avi"), "from": f0 + start, "len": length, "at": t, "o": o})
        t += length
    total = t
    at_clip = [c["at"] for c in clips] + [total]

    def cut(c):
        o, base = c["o"], os.path.join(tmp, "%02d" % c["i"])
        n = round((c["at"] + c["len"]) * FPS) - round(c["at"] * FPS)
        vf = "setpts=PTS-STARTPTS,fps=%d,scale=%d:%d:force_original_aspect_ratio=increase:out_range=tv,crop=%d:%d" % (FPS, w, h, w, h)
        if o.get("fade_in"):
            vf += ",fade=in:st=0:d=%g" % o["fade_in"]
        if o.get("fade_out"):
            vf += ",fade=out:st=%g:d=%g" % (c["len"] - o["fade_out"], o["fade_out"])
        run(["-ss", "%.4f" % c["from"], "-i", c["src"], "-an", "-vf", vf + ",tpad=stop_mode=clone:stop_duration=2,setsar=1,format=yuv420p",
             "-frames:v", str(n), "-c:v", "libx264", "-preset", "veryfast", "-crf", "12", base + ".mp4"])
        lead = min(AIR, c["from"])
        full = c["len"] + lead + AIR
        c["lead"] = lead
        run(["-ss", "%.4f" % (c["from"] - lead), "-i", c["src"], "-t", "%.4f" % full, "-vn", "-af",
             "volume=%gdB,afade=in:st=0:d=%g,afade=out:st=%g:d=%g,apad,atrim=0:%g" % (o.get("game", 0.0), AIR, full - AIR, AIR, full),
             "-ar", "48000", "-ac", "2", base + ".wav"])

    with ThreadPoolExecutor(3) as pool:
        list(pool.map(cut, clips))
    with open(os.path.join(tmp, "list.txt"), "w") as f:
        f.writelines("file '%02d.mp4'\n" % c["i"] for c in clips)

    whole = "aresample=48000,aformat=channel_layouts=stereo"
    pad = "apad=whole_dur=%.3f,atrim=0:%.3f" % (total, total)

    def mix(name, parts):
        """parts = [path, from s, length s or None, at s, filters]; one wav of the whole film."""
        ins, chain = [], []
        for k, (path, start, length, at, extra) in enumerate(parts):
            ins += ["-ss", "%.3f" % start] + (["-t", "%.3f" % length] if length else []) + ["-i", path]
            chain.append("[%d]%s%s,adelay=%d:all=1,%s[p%d]" % (k, whole, "," + extra if extra else "", round(max(at, 0) * 1000), pad, k))
        chain.append("".join("[p%d]" % k for k in range(len(parts))) + "amix=inputs=%d:normalize=0[out]" % len(parts))
        out = os.path.join(tmp, name + ".wav")
        run(ins + ["-filter_complex", ";".join(chain), "-map", "[out]", "-ar", "48000", "-c:a", "pcm_f32le", out])
        return out

    # The words: the game's own sound, and what is on the air (the police through a radio's narrow band).
    radio = "highpass=f=380,lowpass=f=3300,acompressor=threshold=0.1:ratio=4,volume=11dB"
    game = mix("game", [[os.path.join(tmp, "%02d.wav" % c["i"]), 0.0, None, c["at"] - c["lead"], ""] for c in clips])
    words = mix("air", [[path, 0.0, None, at, radio if police else "volume=1dB"] for at, path, police in air])
    # The dial: static and a far-off voice as long as the needle needs; Diamond Station comes in; static under the police.
    # (the shot: the voice from ~1.3 s to 3.0, the needle on Diamond Station from ~5.1)
    fade = lambda n, fin, fout: "afade=in:d=%g,afade=out:st=%g:d=%g" % (fin, n - fout, fout)
    noise = os.path.join(MUSIC_DIR, "noise_fm.ogg")
    parts = [[noise, 0.0, 5.3, 0.0, fade(5.3, 0.3, 0.3) + ",volume=-13dB"],
             [os.path.join(MUSIC_DIR, "mumble_1.ogg"), 0.0, 2.2, 1.0, fade(2.2, 0.4, 0.3) + ",volume=-4dB"],
             [os.path.join(MUSIC_DIR, "synthwave.mp3"), 38.0, 2.0, 5.0, fade(2.0, 0.3, 0.3) + ",volume=-5dB"]]
    d = at_clip[11] - at_clip[9]
    parts.append([noise, 0.0, min(d, seconds(noise)), at_clip[9], fade(min(d, seconds(noise)), 0.3, 0.4) + ",volume=-19dB"])
    for name, start, first, last, db in MUSIC:
        n = at_clip[last] - at_clip[first] + 0.3
        path = os.path.join(MUSIC_DIR, name + ".mp3")
        start = a.song_from if name.startswith("rusty") else start
        if seconds(path) - start < n:
            print("  music: %s is %.1f s too short" % (name, n - seconds(path) + start))
        parts.append([path, start, n, at_clip[first] - (0.0 if first in (1, 2) else 0.15), fade(n, 0.12, 1.2 if last == len(clips) else 0.45) + ",volume=%gdB" % db])
    music = mix("music", parts)

    # The music steps back while anybody speaks: by the clock, not by loudness, so engines don't push it down.
    gate = "+".join("clip((t-%.3f)/0.25,0,1)*clip((%.3f-t)/0.6,0,1)" % (s - 0.25, e + 0.6) for s, e in talk)
    wav = os.path.join(tmp, "mix.wav")
    run(["-i", game, "-i", words, "-i", music, "-filter_complex",
         "[2]volume='1-0.68*min(1,%s)':eval=frame[m];[0][1][m]amix=inputs=3:normalize=0,atrim=0:%.3f,loudnorm=I=-14:TP=-1.5:LRA=14,aresample=48000[out]" % (gate, total),
         "-map", "[out]", wav])
    if abs(seconds(wav) - total) > 0.2:
        raise SystemExit("the sound is %.1f s, the film %.1f s" % (seconds(wav), total))

    # (tall: bigger, above the buttons the apps lay over the bottom of the picture)
    size, side, edge, title, top = (58, 70, int(h * 0.15), 72, 170) if a.tall else (44, 240, 46, 64, 60)
    with open(os.path.join(tmp, "subs.ass"), "w", encoding="utf-8") as f:
        f.write("[Script Info]\nPlayResX: %d\nPlayResY: %d\nWrapStyle: 0\n\n[V4+ Styles]\nFormat: Name,Fontname,Fontsize,PrimaryColour,OutlineColour,"
                "BackColour,Bold,BorderStyle,Outline,Shadow,Alignment,MarginL,MarginR,MarginV\n" % (w, h))
        f.write("Style: Say,Roboto,%d,&H00FFFFFF,&H00100810,&H80000000,0,1,3,1,2,%d,%d,%d\n" % (size, side, side, edge))
        f.write("Style: Air,Roboto,%d,&H00D9BEFF,&H00100810,&H80000000,1,1,4,1,2,%d,%d,%d\n" % (size, side, side, edge))   # the Radio app's pink
        f.write("Style: Title,Roboto,%d,&H00AD73FF,&H00100810,&H80000000,1,1,3,1,7,70,60,%d\n" % (title, top))
        f.write("\n[Events]\nFormat: Layer,Start,End,Style,Text\n")
        for s, e, text, style in sorted(subs):
            f.write("Dialogue: 0,%s,%s,%s,%s\n" % (stamp(s), stamp(e), style, text.replace(" є.", "\\hє.")))   # (never a line that begins with "є.")
        for s, e, text in titles:
            f.write("Dialogue: 1,%s,%s,Title,{\\fad(150,300)}%s\n" % (stamp(s), stamp(e), text))
    esc = lambda x: x.replace("\\", "/").replace(":", "\\:")
    run(["-f", "concat", "-safe", "0", "-i", os.path.join(tmp, "list.txt"), "-i", wav, "-vf",
         "ass='%s':fontsdir='%s'" % (esc(os.path.join(tmp, "subs.ass")), esc(os.path.join(ROOT, "assets", "ui", "fonts"))),
         "-map", "0:v", "-map", "1:a", "-c:v", "libx264", "-preset", "medium", "-crf", "18", "-pix_fmt", "yuv420p", "-color_range", "tv",
         "-c:a", "aac", "-b:a", "256k", "-movflags", "+faststart", "-t", "%.3f" % total, a.out])
    for c in clips:
        print("%5.1f  %4.1f  %s" % (c["at"], c["len"], CUT[c["i"]][1]))
    print("%s  %d:%04.1f" % (a.out, total // 60, total % 60))


if __name__ == "__main__":
    main()
