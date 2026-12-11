"""Ticks after real silence at a take's very end (owner, 2026-12-11: heard in en pax_elder_talk2_2_d_m / talk2_6_m, missed
by find_end_clicks.py, whose 12.5 ms windows average a 5 ms tick down under its "audible" cut).
Here: 5 ms windows; the 120 ms before the tick are silent (under speech-55 dB, so no consonant closure: a t/k/p
release is never that far after real silence) and the last 60 ms rise 15 dB above that silence (cut where they first rise).
Copies cut 5 ms before the tick (+ 10 ms fade, 0.15 s pad) -> export/voice_ab/tick_cut/<lang>/ (assets untouched):

    python tools/find_silent_ticks.py
    powershell -File tools/make_voice_compare.ps1 -New export/voice_ab/tick_cut -Names cut -Label "silent ticks" -Out export/voice_compare_ticks.html
"""
import os
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from find_cutoffs import pcm, db, takes, RATE, ROOT  # noqa: E402

WIN = 0.005
SILENT = -55.0     # under speech by this much = silence
BEFORE = 0.08      # this long silent before the tick (0.12 missed ru pax_elder_talk2_6_m; owner reviews every copy)
LAST = 0.06        # the tick starts inside the last 60 ms
JUMP = 15.0


def find(path):
    a = pcm(path)
    w = int(WIN * RATE)
    off = len(a) % w
    lv = [db(a[off + i * w:off + (i + 1) * w]) for i in range(len(a) // w)]
    if len(lv) < 100:
        return None
    top = sorted(lv)[int(0.95 * (len(lv) - 1))]
    nb, nl = int(BEFORE / WIN), int(LAST / WIN)
    quiet = sorted(lv[len(lv) - nl - nb:len(lv) - nl])
    floor = quiet[len(quiet) // 2]          # the silence level before the last 60 ms
    if quiet[-1] >= top + SILENT or max(lv[-nl:]) < floor + JUMP:
        return None
    # cut where the tail first rises out of the silence (ticks often swell over 20-50 ms)
    i = next(k for k in range(len(lv) - nl, len(lv)) if lv[k] > floor + 5)
    return (off + (i - 1) * w) / RATE, max(lv[-nl:]) - top


def main():
    n = 0
    for lang, tid, path in takes():
        r = find(path)
        if not r:
            continue
        at, lvl = r
        dst = os.path.join(ROOT, "export", "voice_ab", "tick_cut", lang, tid + ".mp3")
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", path, "-af",
                        "atrim=end=%.3f,afade=t=out:st=%.3f:d=0.01,apad=pad_dur=0.15" % (at, at - 0.01),
                        "-c:a", "libmp3lame", "-b:a", "128k", dst], check=True)
        print("%s/%s tick %.1f dB" % (lang, tid, lvl))
        n += 1
    print("%d takes: cut copies in export/voice_ab/tick_cut" % n)


if __name__ == "__main__":
    main()
