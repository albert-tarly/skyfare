"""The 0.8.0 bounce teaser (~16 s, tall): a dive onto a lawn and into a bush, a hedge, a pool, all from the game camera, the logo, with the game's own sound (the driver's line too: said in the game, so the lips move) and music.

  python tools/render_trailer.py --project <copy> --out export/trailer/bounce_shots --tall b_game g_hedge g_pool logo
  python tools/make_bounce_teaser.py --lang en --out export/trailer/<name>.mp4 [--music breakbeat] [--from <s>]
Shots with words in them (the game's flight panel, the logo) or said in them are filmed per language: --local <folder> = that language's shots.
"""
import argparse
import json
import os
import re
import subprocess

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
# shot, segment, from s, length s, game sound dB
CUT = [("b_game", "game", 0.1, 3.9, 5), ("g_hedge", "hedge", 0.1, 2.2, 5), ("g_pool", "pool", 0.0, 9.0, 4), ("logo", "logo", 0.2, 3.4, 0)]


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--shots", default=os.path.join(ROOT, "export", "trailer", "bounce_shots"))
    p.add_argument("--local", default="")
    p.add_argument("--lang", default="en")
    p.add_argument("--music", default="breakbeat")
    p.add_argument("--from", dest="start", type=float, default=45.0)
    p.add_argument("--out", required=True)
    a = p.parse_args()
    cmd, v, s, t, said = ["ffmpeg", "-v", "error", "-y"], [], [], 0.0, [0.0, 0.0]
    for i, (shot, seg, off, n, db) in enumerate(CUT):
        base = os.path.join(a.local if a.local and os.path.exists(os.path.join(a.local, shot + ".avi")) else a.shots, shot)
        j = json.load(open(base + ".json"))
        first, last = j["segs"][seg]
        at = first / j["fps"] + off
        n = min(n, (last - first) / j["fps"] - off)
        cmd += ["-ss", "%.3f" % at, "-t", "%.3f" % n, "-i", base + ".avi"]
        v.append("[%d:v]fps=30,setsar=1,format=yuv420p,setpts=PTS-STARTPTS[v%d]" % (i, i))
        s.append("[%d:a]aresample=48000,aformat=channel_layouts=stereo,volume=%ddB,afade=in:d=0.03,afade=out:st=%.3f:d=0.05,apad,atrim=0:%.3f[a%d]" % (i, db, n - 0.05, n, i))
        if shot == "g_pool":
            log = open(base + ".log", encoding="utf-8", errors="replace").read()
            splash, *said = [t + int(re.search(r"^\[%s\] (\d+)" % w, log, re.M)[1]) / j["fps"] - at for w in ("splash", "say", "said")]
            print("splash at %.2f s, the line %.2f-%.2f s" % (splash, *said))
        t += n
    k = len(CUT)
    cmd += ["-ss", str(a.start), "-t", "%.3f" % t, "-i", os.path.join(ROOT, "assets", "audio", "music", a.music + ".mp3")]
    f = v + s + ["".join("[v%d][a%d]" % (i, i) for i in range(k)) + "concat=n=%d:v=1:a=1[vc][g]" % k,
                 "[vc]fade=out:st=%.3f:d=0.4[vo]" % (t - 0.4),
                 "[%d:a]aresample=48000,loudnorm=I=-21:TP=-2,aresample=48000,afade=in:d=0.05,afade=out:st=%.3f:d=1.2,"
                 "volume='1-0.65*min(clip((t-%.2f)/0.2,0,1),clip((%.2f-t)/0.4,0,1))':eval=frame[m]" % (k, t - 1.2, said[0] - 0.2, said[1] + 0.4),
                 "[g][m]amix=inputs=2:normalize=0,volume=4dB,alimiter=limit=0.84:level=false,atrim=0:%.3f[ao]" % t]
    cmd += ["-filter_complex", ";".join(f), "-map", "[vo]", "-map", "[ao]", "-c:v", "libx264", "-crf", "20", "-preset", "medium", "-pix_fmt", "yuv420p",
            "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart", a.out]
    subprocess.run(cmd, check=True)
    print("%s %.1f s, %.1f MB" % (a.out, t, os.path.getsize(a.out) / 1e6))


if __name__ == "__main__":
    main()
