"""Takes that end in real silence, not cut off (owner, 2026-12-29: "much better how clean are the takes").

ElevenLabs v3 often stops the file inside the last word's tail. So: a pause tag after the text, measure what is behind the last
word, take it again if that isn't silence, then trim the long pause. `best(make, path)` does it all; used by make_trailer_voice.py.
  python tools/clean_end.py <file.mp3 ...>      prints per file: quiet after the last word (s), its end (s), noise floor (dB under the peak)
"""
import array
import math
import os
import shutil
import subprocess
import sys

STEP = 0.02
AFTER = (" [short pause]", " [pause]")   # tried in turn
ENOUGH = 0.16      # s of quiet behind the last word = not cut off
KEEP = 0.45        # s left of it, the last 0.2 faded


def levels(path):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", "16000", "-f", "s16le", "-"], capture_output=True, check=True).stdout
    d, n = array.array("h", raw), int(16000 * STEP)
    return [20 * math.log10(max(1, sum(x * x for x in d[i:i + n]) / n) ** 0.5 / 32768) for i in range(0, len(d) - n, n)]


def measure(path):
    """(quiet after the last word s, where the last word ends s, noise floor dB under the peak: a real one only if there is a pause)"""
    lv = levels(path)
    top = max(lv)
    last = max(i for i, x in enumerate(lv) if x > top - 28)
    return (len(lv) - 1 - last) * STEP, (last + 1) * STEP, sorted(lv)[len(lv) // 20] - top


def trim(path):
    quiet, end, _ = measure(path)
    if quiet > KEEP + 0.05:
        tmp = path + ".t.mp3"
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", path, "-t", "%.2f" % (end + KEEP), "-af", "afade=out:st=%.2f:d=0.2" % (end + KEEP - 0.2),
                        "-b:a", "128k", tmp], check=True)
        os.replace(tmp, path)


def best(make, path, tries=6):
    """make(file, after) writes one take whose text ends with `after`. Keeps the first clean one, else the cleanest; its quiet in s."""
    found = None
    for k in range(tries):
        f = "%s.try%d.mp3" % (path, k)
        make(f, AFTER[k % len(AFTER)])
        q = measure(f)[0]
        if found is None or q > found[0]:
            found = (q, f)
        if q >= ENOUGH:
            break
    shutil.copy(found[1], path)
    for j in range(k + 1):
        os.remove("%s.try%d.mp3" % (path, j))
    trim(path)
    return found[0]


if __name__ == "__main__":
    for p in sys.argv[1:]:
        q, e, floor = measure(p)
        print("%s  quiet %.2f  end %.2f  floor %.0f dB%s" % (p, q, e, floor, "" if q >= ENOUGH else "   <-- CUT OFF"))
