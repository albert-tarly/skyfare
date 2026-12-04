"""Cut an MP3 off at a given time (no re-encoding): keeps whole MPEG frames up to `seconds`
and fixes the frame/byte counts in a Xing/Info header if there is one.

    python tools/trim_mp3.py assets/audio/voice/ru/cop_smog.mp3 3.88

Cut inside a silence (no click). Used for voice takes whose end needs to go (a breath, noise).
"""
import struct
import sys

BITRATES = {  # MPEG-1 / MPEG-2(.5) layer III, kbps
    1: [0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 0],
    2: [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160, 0],
}
RATES = {3: [44100, 48000, 32000], 2: [22050, 24000, 16000], 0: [11025, 12000, 8000]}


def frames(data, pos):
    """Yields (start, length, samples) of each layer III frame from pos."""
    while pos + 4 <= len(data):
        b1, b2, b3 = data[pos + 1], data[pos + 2], data[pos + 3]
        if data[pos] != 0xFF or (b1 & 0xE0) != 0xE0:
            break
        version = (b1 >> 3) & 3          # 3 = MPEG-1, 2 = MPEG-2, 0 = MPEG-2.5
        layer = (b1 >> 1) & 3            # 1 = layer III
        if version == 1 or layer != 1:
            break
        kbps = BITRATES[1 if version == 3 else 2][b2 >> 4]
        rate = RATES[version][(b2 >> 2) & 3]
        pad = (b2 >> 1) & 1
        samples = 1152 if version == 3 else 576
        length = (samples // 8 * kbps * 1000) // rate + pad
        if kbps == 0 or length <= 0:
            break
        yield pos, length, samples, rate
        pos += length


def main():
    path, seconds = sys.argv[1], float(sys.argv[2])
    data = bytearray(open(path, "rb").read())
    start = 0
    if data[:3] == b"ID3":                       # skip an ID3v2 tag
        size = 0
        for b in data[6:10]:
            size = (size << 7) | (b & 0x7F)
        start = 10 + size
    kept_end, count, t, first = start, 0, 0.0, None
    for pos, length, samples, rate in frames(data, start):
        if first is None:
            first = (pos, length)
        if t >= seconds:
            break
        t += samples / rate
        kept_end = pos + length
        count += 1
    out = data[:kept_end]
    # A Xing/Info header (first frame) states the frame and byte totals: make them match.
    if first:
        fpos, flen = first
        head = out[fpos:fpos + flen]
        for tag in (b"Xing", b"Info"):
            i = head.find(tag)
            if i >= 0:
                flags = struct.unpack(">I", head[i + 4:i + 8])[0]
                j = fpos + i + 8
                if flags & 1:
                    out[j:j + 4] = struct.pack(">I", count - 1)   # the header frame itself is not audio
                    j += 4
                if flags & 2:
                    out[j:j + 4] = struct.pack(">I", len(out) - start)
                break
    open(path, "wb").write(out)
    print("kept %d frames, %.2f s, %d -> %d bytes" % (count, t, len(data), len(out)))


if __name__ == "__main__":
    main()
