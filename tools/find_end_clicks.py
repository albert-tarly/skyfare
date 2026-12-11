"""Finds voice takes that end with a click: the speech has already faded out, then the last few windows jump up
again (a short tick after the silence). find_cutoffs.py misses these when the tick is quieter than its -20 dB cut.

    python tools/find_end_clicks.py            # list them -> export/end_clicks.tsv
    python tools/find_end_clicks.py --copies   # takes whose tick is louder than speech-35 dB: a copy with the
                                               # tick cut off (in the silence before it) + a short fade ->
                                               # export/voice_ab/click_a/<lang>/ (assets untouched), then
    powershell -File tools/make_voice_compare.ps1 -New export/voice_ab/click_a -Names cut -Label "end clicks" -Out export/voice_compare_clicks.html
    python tools/find_end_clicks.py --soft id ...  # lang/id list: no cut, only a 30 / 70 ms fade over the very end ->
                                               # export/voice_ab/click_b, click_c (page: -New ...click_b,...click_c -Names 30ms,70ms)
Owner's review (2026-12-11): the cut is right for a tick after a vowel or a stray click, but WRONG after t/k/p/d/g:
the "silence" it cuts in is the stop consonant's closure and the "tick" is its release (the end of the word).
Those takes (and ones the generator stopped mid-sound) want --soft instead (owner picked 70 ms for 31 of 31), or a new take.
Needs ffmpeg.
"""
import os
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from find_cutoffs import pcm, db, takes, RATE, ROOT  # noqa: E402

WIN = 0.0125          # 12.5 ms windows
QUIET = -45.0         # under speech by this much = the word is over
JUMP = 12.0           # a later window this much louder than the quiet before it = a tick
LAST = 0.15           # the tick must be inside the last 150 ms
AUDIBLE = -35.0       # ticks quieter than speech by more than this are not heard (encoder noise): no copy


def find(path):
    a = pcm(path)
    w = int(WIN * RATE)
    off = len(a) % w   # windows end exactly at the last sample: a tick in the last few ms is not dropped
    lv = [db(a[off + i * w:off + (i + 1) * w]) for i in range(len(a) // w)]
    if len(lv) < 40:
        return None
    top = sorted(lv)[int(0.95 * (len(lv) - 1))]
    n = int(LAST / WIN)
    for i in range(len(lv) - n, len(lv)):
        before = min(lv[max(0, i - 6):i])
        if before < top + QUIET and lv[i] > before + JUMP:
            # cut in the quietest window before the tick
            j = min(range(max(0, i - 6), i), key=lambda k: lv[k])
            return (off + (j + 0.5) * w) / RATE, lv[i] - top, len(a) / RATE
    return None


def soft(ids):
    for k in ids:
        lang, tid = k.split("/")
        src = os.path.join(ROOT, "assets", "audio", "voice", lang, tid + ".mp3")
        length = len(pcm(src)) / RATE
        for name, d in (("click_b", 0.03), ("click_c", 0.07)):
            dst = os.path.join(ROOT, "export", "voice_ab", name, lang, tid + ".mp3")
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", src, "-af",
                            "afade=t=out:st=%.3f:d=%.3f,apad=pad_dur=0.15" % (length - d, d),
                            "-c:a", "libmp3lame", "-b:a", "128k", dst], check=True)
    print("%d takes: soft copies in export/voice_ab/click_b (30 ms) and click_c (70 ms)" % len(ids))


def main():
    if "--soft" in sys.argv:
        soft([a for a in sys.argv[1:] if "/" in a])
        return
    copies = "--copies" in sys.argv
    rows = []
    for lang, tid, path in takes():
        r = find(path)
        if r:
            rows.append((lang, tid, path) + r)
    with open(os.path.join(ROOT, "export", "end_clicks.tsv"), "w", encoding="utf-8") as fh:
        for lang, tid, path, at, lvl, length in rows:
            fh.write("%s/%s\t%.3f\t%.1f\t%.2f\n" % (lang, tid, at, lvl, length))
    print("%d takes end with a tick after the silence (export/end_clicks.tsv)" % len(rows))
    if copies:
        n = 0
        for lang, tid, path, at, lvl, length in rows:
            if lvl < AUDIBLE:
                continue
            dst = os.path.join(ROOT, "export", "voice_ab", "click_a", lang, tid + ".mp3")
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", path, "-af",
                            "atrim=end=%.3f,afade=t=out:st=%.3f:d=0.03,apad=pad_dur=0.15" % (at, max(0.0, at - 0.03)),
                            "-c:a", "libmp3lame", "-b:a", "128k", dst], check=True)
            n += 1
        print("%d cut copies in export/voice_ab/click_a" % n)


if __name__ == "__main__":
    main()
