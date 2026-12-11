"""Trims the breath that ends a take made with " [exhales]" after the text (v3 clips the last word otherwise:
the breath takes the cut). Finds the end of the speech, cuts in the dip before the breath, fades out briefly and
adds a little silence, so the take ends on the word with a short pause.

    python tools/cut_breath.py <folder or .mp3> ... [--show] [--pad 0.35]

A folder is searched for */*.mp3 (e.g. export/voice_ab/fade_end_a). The uncut take is kept next to the folder,
in <folder>_raw/<lang>/ (or <file>.raw.mp3). --show prints the decision per take and changes nothing.
Needs ffmpeg.

WARNING (owner review 2026-12-11): it cut real words in about half of the takes (soft last words look like a
breath). Prefer the uncut take with a soft 0.25 s fade at the very end; use this only with --show and listen.
"""
import os
import shutil
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from find_cutoffs import pcm, db, RATE  # noqa: E402

WIN = 0.025      # seconds per loudness window
LOOK = 2.0       # look for the breath in the last seconds of the take
SPEECH = -14.0   # a window this close to the speech level is still a word
DIP = -30.0      # a window this far under it is the gap before the breath
FADE = 0.06
MAX_BREATH = 1.0  # longer than this after the last loud word = probably soft speech: leave the take alone


def plan(path):
    a = pcm(path)
    w = int(WIN * RATE)
    lv = [db(a[i * w:(i + 1) * w]) for i in range(len(a) // w)]
    if len(lv) < 20:
        return None, "too short"
    top = sorted(lv)[int(0.95 * (len(lv) - 1))]
    first = max(0, len(lv) - int(LOOK / WIN))
    words = [i for i in range(first, len(lv)) if lv[i] > top + SPEECH]
    if not words:
        return None, "no speech near the end"
    # the breath is quieter than the words: the last word = the last loud window that has a dip after it
    for e in reversed(words):
        dips = [i for i in range(e + 1, min(len(lv), e + int(0.5 / WIN))) if lv[i] < top + DIP]
        if dips:
            d = dips[0]
            # cut in the middle of the quiet run that starts at d
            j = d
            while j + 1 < len(lv) and lv[j + 1] < top + DIP:
                j += 1
            if j >= len(lv) - 1:
                return None, "already ends in silence at %.2f s" % (d * WIN)
            if (len(lv) - j - 1) * WIN > MAX_BREATH:
                return None, "LEFT AS IS: %.2f s of quieter sound after %.2f s (soft words, not a breath?)" % (
                    (len(lv) - j - 1) * WIN, (j + 1) * WIN)
            return (d + j + 1) / 2 * WIN, "cut at %.2f s of %.2f (word ends %.2f, breath from %.2f)" % (
                (d + j + 1) / 2 * WIN, len(a) / RATE, (e + 1) * WIN, (j + 1) * WIN)
    return None, "no dip before the end (no breath found)"


def cut(path, at, pad, keep):
    if not os.path.exists(keep):
        os.makedirs(os.path.dirname(keep), exist_ok=True)
        shutil.copyfile(path, keep)
    tmp = path + ".tmp.mp3"
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", keep, "-af",
                    "atrim=end=%.3f,afade=t=out:st=%.3f:d=%.3f,apad=pad_dur=%.2f" % (at, at - FADE, FADE, pad),
                    "-c:a", "libmp3lame", "-b:a", "128k", tmp], check=True)
    os.replace(tmp, path)


def main():
    args = sys.argv[1:]
    show = "--show" in args
    pad = float(args[args.index("--pad") + 1]) if "--pad" in args else 0.35
    targets = [x for i, x in enumerate(args) if not x.startswith("--") and (i == 0 or args[i - 1] != "--pad")]
    for t in targets:
        if os.path.isdir(t):
            t = t.rstrip("/\\")
            files = [(os.path.join(t, l, f), os.path.join(t + "_raw", l, f)) for l in sorted(os.listdir(t))
                     if os.path.isdir(os.path.join(t, l)) for f in sorted(os.listdir(os.path.join(t, l))) if f.endswith(".mp3")]
        else:
            files = [(t, t[:-4] + ".raw.mp3")]
        for path, keep in files:
            src = keep if os.path.exists(keep) else path
            at, why = plan(src)
            print("%-60s %s" % (os.path.relpath(path), why))
            if at is not None and not show:
                cut(path, at, pad, keep)


if __name__ == "__main__":
    main()
