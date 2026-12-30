"""Measures every voice take's loudness and writes the playback gain that evens them out.

python tools/voice_loudness.py [--target LUFS] [--only <substring>]

Each file under assets/audio/voice/<lang>/ is measured with ffmpeg's EBU R128 meter (integrated
loudness, true peak). The gain for a take = target - its loudness, limited to +-MAX_GAIN dB and so
that its true peak stays under PEAK_CEIL. Result: assets/audio/voice/gain.txt (`lang/id <tab> dB`),
read by Sfx.voice() (sfx.gd) and added on top of VOICE_GAIN. Without --target it is TARGET, the median
of all takes when it was pinned, so the overall level stays where it was and only the spread goes away.
The MP3s are not touched. Run again after making or replacing takes.
"""
import argparse
import os
import re
import shutil
import statistics
import subprocess
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VOICE = os.path.join(ROOT, "assets", "audio", "voice")
OUT = os.path.join(VOICE, "gain.txt")
CACHE = os.path.join(ROOT, "export", "voice_loudness_cache.txt")   # path|size|mtime -> I, peak
TARGET = -17.3      # LUFS: the median of all takes on 2026-12-30, pinned so new takes don't shift the approved ones
MAX_GAIN = 12.0
PEAK_CEIL = -1.0


def ffmpeg() -> str:
    exe = shutil.which("ffmpeg")
    if exe:
        return exe
    base = os.path.join(os.environ.get("LOCALAPPDATA", ""), "Microsoft", "WinGet", "Packages")
    for d, _, files in os.walk(base):
        if "ffmpeg.exe" in files:
            return os.path.join(d, "ffmpeg.exe")
    raise SystemExit("ffmpeg not found (winget install Gyan.FFmpeg)")


def measure(exe: str, path: str):
    r = subprocess.run([exe, "-hide_banner", "-nostats", "-i", path, "-af", "ebur128=peak=true", "-f", "null", "-"],
                       capture_output=True, text=True, encoding="utf-8", errors="replace")
    summary = r.stderr[r.stderr.rfind("Summary:"):]
    i = re.search(r"I:\s+(-?[\d.]+|-inf) LUFS", summary)
    p = re.search(r"Peak:\s+(-?[\d.]+|-inf) dBFS", summary)
    if not i or i.group(1) == "-inf":
        return None
    return float(i.group(1)), float(p.group(1)) if p and p.group(1) != "-inf" else -60.0


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--target", type=float)
    ap.add_argument("--only", default="")
    args = ap.parse_args()
    exe = ffmpeg()
    cache = {}
    if os.path.exists(CACHE):
        for line in open(CACHE, encoding="utf-8"):
            k, i, p = line.rstrip("\n").split("\t")
            cache[k] = (float(i), float(p))
    jobs = []
    for lang in sorted(os.listdir(VOICE)):
        d = os.path.join(VOICE, lang)
        if not os.path.isdir(d):
            continue
        for f in sorted(os.listdir(d)):
            if f.endswith((".mp3", ".ogg")) and args.only in f:
                path = os.path.join(d, f)
                st = os.stat(path)
                jobs.append((f"{lang}/{os.path.splitext(f)[0]}", path, f"{lang}/{f}|{st.st_size}|{int(st.st_mtime)}"))
    todo = [j for j in jobs if j[2] not in cache]
    print(f"{len(jobs)} takes, {len(todo)} to measure")
    with ThreadPoolExecutor(max_workers=os.cpu_count() or 4) as pool:
        for (key, path, ck), res in zip(todo, pool.map(lambda j: measure(exe, j[1]), todo)):
            if res:
                cache[ck] = res
            else:
                print("  no level:", key)
    os.makedirs(os.path.dirname(CACHE), exist_ok=True)
    with open(CACHE, "w", encoding="utf-8") as fh:
        for k, (i, p) in sorted(cache.items()):
            fh.write(f"{k}\t{i}\t{p}\n")

    levels = {key: cache[ck] for key, _, ck in jobs if ck in cache}
    target = args.target if args.target is not None else TARGET
    gains = {}
    for key, (i, p) in levels.items():
        g = max(-MAX_GAIN, min(MAX_GAIN, target - i))
        g = min(g, PEAK_CEIL - p)
        gains[key] = round(g, 1)
    old = {}
    if os.path.exists(OUT) and args.only:
        for line in open(OUT, encoding="utf-8"):
            if "\t" in line:
                k, v = line.split("\t")
                old[k] = float(v)
    old.update(gains)
    with open(OUT, "w", encoding="utf-8", newline="\n") as fh:
        for k in sorted(old):
            if abs(old[k]) >= 0.1:
                fh.write(f"{k}\t{old[k]}\n")
    li = sorted(i for i, _ in levels.values())
    print(f"target {target:.1f} LUFS; takes were {li[0]:.1f} .. {li[-1]:.1f} "
          f"(10-90 %: {li[len(li) // 10]:.1f} .. {li[len(li) * 9 // 10]:.1f})")
    capped = [k for k, (i, p) in levels.items() if abs(target - i) > MAX_GAIN or target - i > PEAK_CEIL - p]
    print(f"{len(capped)} takes could not reach the target (gain or peak limit)")
    for k in sorted(capped, key=lambda k: levels[k][0])[:15]:
        print(f"  {k}: {levels[k][0]:.1f} LUFS, peak {levels[k][1]:.1f}, gain {gains[k]}")
    print("wrote", OUT)


if __name__ == "__main__":
    main()
