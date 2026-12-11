"""Finds voice takes that stop while still loud (cut off mid-sound) and makes faded copies to compare.

    python tools/find_cutoffs.py --fade50 <page result>  # "50%" lines: fade to half volume only -> voice_ab/fade50
    python tools/find_cutoffs.py --scan                 # list every take's tail level -> export/cutoffs.tsv
    python tools/find_cutoffs.py --fade [--db -20]      # takes whose last 60 ms are louder than speech-20 dB:
                                                        # a smooth fade-out + a little silence ->
                                                        # export/voice_ab/fade/<lang>/<id>.mp3 (assets untouched)
Then: python tools/make_fade_review.py -> export/voice_fade_review.html (old / faded / redo per take, worst first),
      and python tools/find_cutoffs.py --apply <file with the page's FADE lines> (originals kept in export/voice_ab/fade_orig).

Needs ffmpeg (winget). Speech level = the 95th percentile of 50 ms RMS windows; tail = RMS of the last 60 ms.
"""
import array
import math
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VOICE = os.path.join(ROOT, "assets", "audio", "voice")
OUT = os.path.join(ROOT, "export", "voice_ab", "fade")
OUT50 = os.path.join(ROOT, "export", "voice_ab", "fade50")   # fades to half volume only (--fade50)
RATE = 16000
FADE = 0.15      # seconds of fade-out over the end of the take
PAD = 0.2        # silence added after it


def pcm(path):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(RATE), "-f", "s16le", "-"],
                         capture_output=True, check=True).stdout
    a = array.array("h")
    a.frombytes(raw[:len(raw) // 2 * 2])
    return a


def db(x):
    if not len(x):
        return -120.0
    return 20.0 * math.log10(max(math.sqrt(sum(v * v for v in x) / len(x)) / 32768.0, 1e-6))


def measure(path):
    a = pcm(path)
    w = int(0.05 * RATE)
    levels = [db(a[i:i + w]) for i in range(0, max(len(a) - w, 1), w)]
    levels.sort()
    speech = levels[int(0.95 * (len(levels) - 1))] if levels else -120.0
    tail = db(a[-int(0.06 * RATE):])
    return speech, tail, len(a) / RATE


def takes():
    for lang in sorted(os.listdir(VOICE)):
        d = os.path.join(VOICE, lang)
        if not os.path.isdir(d):
            continue
        for f in sorted(os.listdir(d)):
            if f.endswith(".mp3"):
                yield lang, f[:-4], os.path.join(d, f)


def apply(listing):
    """FADE <lang>/<id> lines (export/voice_fade_review.html): the faded copy replaces the take in assets; the
    original is kept in export/voice_ab/fade_orig/<lang>/."""
    import shutil
    n = 0
    for l in open(listing, encoding="utf-8"):
        p = l.split("#")[0].split()
        if len(p) != 2 or p[0] not in ("FADE", "FADE50"):
            continue
        lang, tid = p[1].split("/")
        src = os.path.join(OUT if p[0] == "FADE" else OUT50, lang, tid + ".mp3")
        dst = os.path.join(VOICE, lang, tid + ".mp3")
        keep = os.path.join(ROOT, "export", "voice_ab", "fade_orig", lang, tid + ".mp3")
        os.makedirs(os.path.dirname(keep), exist_ok=True)
        if not os.path.exists(keep):
            shutil.copy2(dst, keep)
        shutil.copy2(src, dst)
        n += 1
    print("%d faded takes copied into assets (originals in export/voice_ab/fade_orig); run voice_loudness.py and --import" % n)


def fade50(listing):
    """Takes listed with "50%" in their comment (the page's REDO lines): a fade to half volume over the last
    FADE s, then PAD of silence -> export/voice_ab/fade50 (owner, 2026-12-10: a full fade ate the last sound)."""
    n = 0
    for l in open(listing, encoding="utf-8"):
        if "50%" not in l:
            continue
        p = l.split("#")[0].split()
        if len(p) != 2:
            continue
        lang, tid = p[1].split("/")
        path = os.path.join(VOICE, lang, tid + ".mp3")
        length = len(pcm(path)) / RATE
        dst = os.path.join(OUT50, lang, tid + ".mp3")
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        st = max(0.0, length - FADE)
        vol = "volume='if(gte(t,%.3f),1-0.5*min((t-%.3f)/%.3f,1),1)':eval=frame" % (st, st, FADE)
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", path, "-af", vol + ",apad=pad_dur=%.2f" % PAD,
                        "-c:a", "libmp3lame", "-b:a", "128k", dst], check=True)
        n += 1
    print("%d half-fade copies in %s" % (n, OUT50))


def main():
    args = sys.argv[1:]
    if "--apply" in args:
        apply(args[args.index("--apply") + 1])
        return
    if "--fade50" in args:
        fade50(args[args.index("--fade50") + 1])
        return
    limit = float(args[args.index("--db") + 1]) if "--db" in args else -20.0
    rows = []
    for lang, tid, path in takes():
        speech, tail, length = measure(path)
        rows.append((tail - speech, lang, tid, speech, tail, length, path))
    rows.sort(reverse=True)
    os.makedirs(os.path.join(ROOT, "export"), exist_ok=True)
    with open(os.path.join(ROOT, "export", "cutoffs.tsv"), "w", encoding="utf-8") as f:
        f.write("tail_vs_speech_db\tlang\ttake\tspeech_db\ttail_db\tlength_s\n")
        for r in rows:
            f.write("%.1f\t%s\t%s\t%.1f\t%.1f\t%.2f\n" % r[:6])
    flagged = [r for r in rows if r[0] > limit]
    print("%d takes, %d with a tail louder than speech %+.0f dB" % (len(rows), len(flagged), limit))
    for cut in (-20, -25, -30, -35, -40, -45):
        print("  tail > speech %+d dB: %d" % (cut, sum(1 for r in rows if r[0] > cut)))
    if "--fade" in args:
        for rel, lang, tid, _s, _t, length, path in flagged:
            dst = os.path.join(OUT, lang, tid + ".mp3")
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            start = max(0.0, length - FADE)
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", path, "-af",
                            "afade=t=out:st=%.3f:d=%.3f,apad=pad_dur=%.2f" % (start, FADE, PAD),
                            "-c:a", "libmp3lame", "-b:a", "128k", dst], check=True)
        print("faded copies in", OUT)


if __name__ == "__main__":
    main()
