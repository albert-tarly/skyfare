"""Gentle de-noise of a voice take (ffmpeg's FFT denoiser, noise profile tracked over the take), and the soft end
fade the owner picked for takes that stop mid-sound. Never writes into assets: candidates go to export/voice_ab/...

    python tools/denoise.py <in.mp3> <out.mp3> [--strong] [--fade 0.07]
        --strong  : more reduction (gentle = 10 dB, strong = 18 dB): try both on a review page
        --fade S  : also fade out over the last S seconds (+ 0.15 s of silence after)
    python tools/denoise.py --fade-only <in.mp3> <out.mp3> [--fade 0.07]
Needs ffmpeg.
"""
import os
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from find_cutoffs import pcm, RATE  # noqa: E402

GENTLE = "afftdn=nr=10:nf=-42:tn=1"
STRONG = "afftdn=nr=18:nf=-38:tn=1"


def run(src, dst, denoise=None, fade=0.0):
    filters = []
    if denoise:
        filters.append(denoise)
    if fade > 0.0:
        length = len(pcm(src)) / RATE
        filters.append("afade=t=out:st=%.3f:d=%.3f,apad=pad_dur=0.15" % (max(0.0, length - fade), fade))
    os.makedirs(os.path.dirname(os.path.abspath(dst)), exist_ok=True)
    tmp = dst + ".tmp.mp3"
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", src, "-af", ",".join(filters) or "anull",
                    "-c:a", "libmp3lame", "-b:a", "128k", tmp], check=True)
    os.replace(tmp, dst)


def main():
    args = sys.argv[1:]
    fade = 0.0
    if "--fade" in args:
        i = args.index("--fade")
        fade = float(args[i + 1])
        del args[i:i + 2]
    only_fade = "--fade-only" in args
    strong = "--strong" in args
    files = [a for a in args if not a.startswith("--")]
    if len(files) != 2:
        print(__doc__)
        sys.exit(1)
    run(files[0], files[1], None if only_fade else (STRONG if strong else GENTLE), fade or (0.07 if only_fade else 0.0))
    print("wrote", files[1])


if __name__ == "__main__":
    main()
