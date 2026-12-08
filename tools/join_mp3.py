"""Join two MP3 voice takes without re-encoding: the first one up to a time, then the whole second one.
For a line whose end needs its own delivery: generate the ending alone and put it after the good start.

    python tools/join_mp3.py <head.mp3> <cut_seconds> <tail.mp3> <out.mp3>

Cut the head inside a pause (python tools/cut_pause.py <head.mp3> --show lists them). Both files must be the same
MP3 format (ElevenLabs takes are 44.1 kHz layer III). The Xing/Info totals of the result are fixed.
"""
import struct
import sys

sys.path.insert(0, __file__.rsplit("\\", 1)[0].rsplit("/", 1)[0])
from trim_mp3 import frames  # noqa: E402


def parts(data):
    start = 0
    if data[:3] == b"ID3":
        size = 0
        for b in data[6:10]:
            size = (size << 7) | (b & 0x7F)
        start = 10 + size
    fr = list(frames(data, start))
    info = bool(fr) and any(t in data[fr[0][0]:fr[0][0] + fr[0][1]] for t in (b"Xing", b"Info"))
    return start, fr, info


def main():
    head_path, cut, tail_path, out_path = sys.argv[1], float(sys.argv[2]), sys.argv[3], sys.argv[4]
    head, tail = bytearray(open(head_path, "rb").read()), bytearray(open(tail_path, "rb").read())
    hs, hf, hinfo = parts(head)
    ts, tf, tinfo = parts(tail)
    if hf[0][3] != tf[0][3]:
        sys.exit("different sample rates: %d vs %d" % (hf[0][3], tf[0][3]))
    t, end, count = 0.0, hs, 0
    for pos, length, samples, rate in (hf[1:] if hinfo else hf):
        if t >= cut:
            break
        t += samples / rate
        end = pos + length
        count += 1
    body = tf[1:] if tinfo else tf
    out = head[:end] + tail[body[0][0]:]
    count += len(body)
    if hinfo:
        fpos, flen = hf[0][0], hf[0][1]
        h = out[fpos:fpos + flen]
        for tag in (b"Xing", b"Info"):
            k = h.find(tag)
            if k >= 0:
                flags = struct.unpack(">I", h[k + 4:k + 8])[0]
                j = fpos + k + 8
                if flags & 1:
                    out[j:j + 4] = struct.pack(">I", count)
                    j += 4
                if flags & 2:
                    out[j:j + 4] = struct.pack(">I", len(out) - hs)
                if flags & 4:
                    out[fpos + k + 4:fpos + k + 8] = struct.pack(">I", flags & ~4)
                break
    open(out_path, "wb").write(out)
    total = t + sum(f[2] / f[3] for f in body)
    print("head %.2f s + tail %.2f s = %.2f s" % (t, total - t, total))


if __name__ == "__main__":
    main()
