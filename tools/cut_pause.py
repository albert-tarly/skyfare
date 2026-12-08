"""Shorten the longest pause inside an MP3 voice take without re-encoding (no ffmpeg here).

    python tools/cut_pause.py assets/audio/voice/ru/pax_exec_talk1_3_f.mp3          # halve the longest pause
    python tools/cut_pause.py <file.mp3> --keep 0.3                                  # keep 30 % of it
    python tools/cut_pause.py <file.mp3> --show                                      # only list the pauses
    python tools/cut_pause.py <file.mp3> --index 3 --keep 0.3                        # the 3rd pause listed, not the longest

Silence is found from the frames' own bit counts (a silent layer III frame carries almost no audio bits), so
nothing is decoded. Whole frames are dropped from the middle of the pause; the frames around the cut are silent,
so the bit reservoir the next frame borrows from is silence too. The Xing/Info totals are fixed afterwards.
"""
import struct
import sys

sys.path.insert(0, __file__.rsplit("\\", 1)[0].rsplit("/", 1)[0])
from trim_mp3 import frames  # noqa: E402


def loudness(data, pos, version, mono):
    """global_gain of the first granule (side info right after the header): the frame's overall level.
    (The bit count doesn't work: the encoder spends as many bits on the noise floor as on speech.)"""
    side = pos + 4
    if not data[pos + 1] & 1:          # CRC present
        side += 2
    bits = int.from_bytes(data[side:side + 32], "big")
    if version == 3:                   # MPEG-1: main_data_begin 9, private 5|3, scfsi 4|8
        off = 9 + (5 if mono else 3) + (4 if mono else 8)
    else:                              # MPEG-2(.5): main_data_begin 8, private 1|2
        off = 8 + (1 if mono else 2)
    off += 12 + 9                      # part2_3_length, big_values
    return (bits >> (256 - off - 8)) & 0xFF


def main():
    path = sys.argv[1]
    keep = 0.5
    show = "--show" in sys.argv
    if "--keep" in sys.argv:
        keep = float(sys.argv[sys.argv.index("--keep") + 1])
    data = bytearray(open(path, "rb").read())
    start = 0
    if data[:3] == b"ID3":
        size = 0
        for b in data[6:10]:
            size = (size << 7) | (b & 0x7F)
        start = 10 + size
    fr = []
    for pos, length, samples, rate in frames(data, start):
        version = (data[pos + 1] >> 3) & 3
        mono = (data[pos + 3] >> 6) == 3
        fr.append((pos, length, samples / rate, loudness(data, pos, version, mono)))
    if not fr:
        sys.exit("no MP3 frames found")
    first_is_info = any(t in data[fr[0][0]:fr[0][0] + fr[0][1]] for t in (b"Xing", b"Info"))
    body = fr[1:] if first_is_info else fr
    loud = sorted(f[3] for f in body)
    p10, p90 = loud[len(loud) // 10], loud[len(loud) * 9 // 10]
    limit = p10 + 0.3 * (p90 - p10)          # "silent" = near the quiet end of this take's levels
    runs, i = [], 0
    while i < len(body):
        if body[i][3] < limit:
            j = i
            while j < len(body) and body[j][3] < limit:
                j += 1
            if i > 0 and j < len(body) and j - i >= 8:    # inside the take (not lead-in/tail), 0.2 s or more
                runs.append((i, j))
            i = j
        else:
            i += 1
    dur = lambda r: sum(f[2] for f in body[r[0]:r[1]])
    for r in runs:
        print("pause at %.2f s, %.2f s long" % (sum(f[2] for f in body[:r[0]]), dur(r)))
    if show or not runs:
        return
    if "--index" in sys.argv:                 # the Nth pause as --show lists them (1 = first)
        r = runs[int(sys.argv[sys.argv.index("--index") + 1]) - 1]
    else:
        r = max(runs, key=dur)
    n = r[1] - r[0]
    drop = int(round(n * (1 - keep)))
    if drop < 1:
        print("pause too short to cut")
        return
    a = r[0] + (n - drop) // 2
    b = a + drop
    cut_from, cut_to = body[a][0], body[b][0]
    out = data[:cut_from] + data[cut_to:]
    if first_is_info:
        fpos, flen = fr[0][0], fr[0][1]
        head = out[fpos:fpos + flen]
        for tag in (b"Xing", b"Info"):
            k = head.find(tag)
            if k >= 0:
                flags = struct.unpack(">I", head[k + 4:k + 8])[0]
                j = fpos + k + 8
                if flags & 1:
                    out[j:j + 4] = struct.pack(">I", len(body) - drop)
                    j += 4
                if flags & 2:
                    out[j:j + 4] = struct.pack(">I", len(out) - start)
                if flags & 4:   # the seek table no longer matches: drop the flag
                    out[fpos + k + 4:fpos + k + 8] = struct.pack(">I", flags & ~4)
                break
    open(path, "wb").write(out)
    print("cut %.2f s of a %.2f s pause" % (sum(f[2] for f in body[a:b]), dur(r)))


if __name__ == "__main__":
    main()
