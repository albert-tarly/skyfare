"""Far-off stations for the taxi's scanner (scripts/radio.gd REMOTE): voices nobody can make out.
  python tools/make_mumbles.py   -> export/radio_cuts/mumble_1..8.ogg (loops), export/scanner.html (listening page)
Made from takes the game already has: chopped into bits shorter than a word, shuffled, pitched, squeezed into a narrow band, fading
in and out. No words survive, so they fit every language. To be replaced or joined by the real scanner lines (docs/plan_0.8.0.md, step 4)."""
import array, math, os, random, subprocess
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
V, OUT = os.path.join(ROOT, "assets", "audio", "voice"), os.path.join(ROOT, "export", "radio_cuts")
R, LEN = 16000, 22
LUFS = -18
# takes, pitch, band (Hz), depth of the fading, music under it
ST = [
    (["uk/home_tv_news_1", "uk/home_tv_news_2", "uk/home_tv_news_3"], 0.90, (300, 1300), 0.5, ""),
    (["en/home_tv_news_1", "en/home_tv_news_4", "en/home_tv_news_5"], 1.12, (400, 1500), 0.7, ""),
    (["ru/home_tv_news_2", "ru/home_tv_news_3", "ru/home_tv_news_5"], 0.82, (220, 1000), 0.4, ""),
    (["uk/home_tv_news_4", "uk/home_tv_news_5"], 1.20, (500, 1700), 0.8, ""),
    (["en/home_tv_news_2", "en/home_tv_news_3"], 0.78, (250, 1100), 0.6, "noir_jazz"),
    (["ru/home_tv_news_1", "ru/home_tv_news_4"], 1.06, (350, 1300), 0.6, ""),
    (["uk/home_tv_news_2", "en/home_tv_news_1"], 0.95, (300, 1200), 0.7, "secrets_in_the_smog"),
    (["en/home_tv_news_5", "ru/home_tv_news_4"], 0.86, (280, 1200), 0.5, ""),
]


def pcm(path):
    d = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(R), "-f", "s16le", "-"], capture_output=True, check=True).stdout
    return array.array("h", d)


def babble(takes, rng):
    bits = []
    for t in takes:
        a = pcm(os.path.join(V, t + ".mp3"))
        i = 0
        while i < len(a) - 4000:
            n = int(rng.uniform(0.11, 0.24) * R)
            bit = a[i:i + n]
            if bit and math.sqrt(sum(x * x for x in bit) / len(bit)) > 500:
                bits.append(bit)
            i += n
    out, x, said = array.array("h"), int(0.02 * R), 0
    end = rng.randint(9, 18)
    while len(out) < (LEN + 1) * R:
        b = array.array("h", rng.choice(bits))
        for k in range(min(x, len(b) // 2)):   # 20 ms in and out, overlapped
            b[k] = int(b[k] * k / x)
            b[-1 - k] = int(b[-1 - k] * k / x)
        at = max(0, len(out) - x)
        for k in range(len(out) - at):
            b[k] = max(-32768, min(32767, b[k] + out[at + k]))
        out = out[:at] + b
        said += 1
        if said >= end:   # a breath between sentences
            out.extend([0] * int(rng.uniform(0.25, 0.7) * R))
            said, end = 0, rng.randint(9, 18)
    return out


def make(i):
    takes, pitch, (lo, hi), depth, tune = ST[i]
    raw, dst = os.path.join(OUT, f"_m{i}.raw"), os.path.join(OUT, f"mumble_{i + 1}.ogg")
    with open(raw, "wb") as f:
        f.write(babble(takes, random.Random(i + 7)).tobytes())
    voice = (f"[0]asetrate={int(R * pitch)},aresample=44100,acompressor=threshold=-22dB:ratio=5:attack=8:release=120,"
             f"highpass=f={lo}:p=2,lowpass=f={hi}:p=2,lowpass=f={hi}:p=2,volume=10dB,asoftclip=type=tanh,"
             f"tremolo=f={0.13 + i * 0.03:.2f}:d={depth},vibrato=f=0.4:d=0.15,atrim=0:{LEN}")
    args = ["ffmpeg", "-v", "error", "-y", "-f", "s16le", "-ar", str(R), "-ac", "1", "-i", raw]
    if tune:
        args += ["-ss", "40", "-t", str(LEN), "-i", os.path.join(OUT, tune + ".mp3")]
        voice += "[v];[1]aformat=channel_layouts=mono,highpass=f=400,lowpass=f=1900,volume=-3dB,tremolo=f=0.17:d=0.6[t];[v][t]amix=2:normalize=0"
    wav = dst[:-4] + ".wav"
    subprocess.run(args + ["-filter_complex", voice + "[o]", "-map", "[o]", wav], check=True)
    r = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-i", wav, "-af", "ebur128", "-f", "null", "-"], capture_output=True, text=True).stderr
    level = float(r.split("I:")[-1].split("LUFS")[0])
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", wav, "-af", f"volume={LUFS - level:.1f}dB,alimiter=limit=0.8:level=0,afade=t=in:d=0.05,afade=t=out:st={LEN - 0.05}:d=0.05",
                    "-c:a", "libvorbis", "-q:a", "2", dst], check=True)
    os.remove(raw)
    os.remove(wav)
    return f"mumble_{i + 1}: was {level:.1f} LUFS"


def page():
    from make_radio_cuts import PAGE
    at = [88.6, 92.9, 95.3, 97.1, 99.8, 101.7, 103.9, 107.7]   # radio.gd REMOTE
    rows = [("scanner_sample", "The scanner in the game", "mp3", "The scan runs through the static until it catches something and stays; after a few seconds it is sent on."),
            ("noise_fm", "Static, version 2: white", "ogg", "Used everywhere now: between stations and at the edge of a channel's zone.")]
    rows += [(f"mumble_{i + 1}", f"Far-off station {i + 1}", "ogg", f"{at[i]} MHz" + (", with faint music under the voice" if ST[i][4] else "")) for i in range(len(ST))]
    body = "".join(f'<section data-n="{n}"><h2>{t}</h2><p>{note}</p><audio controls preload="none" src="radio_cuts/{n}.{ext}"></audio>'
                   '<div class="v">' + "".join(f'<button data-v="{v}">{v}</button>' for v in
                                               ("ok", "words can be made out", "doesn't sound like speech", "too harsh", "too loud", "too quiet", "drop it"))
                   + '</div><input placeholder="Comment"></section>' for n, t, ext, note in rows)
    p = PAGE.replace("BODY", body).replace("'radio_cuts:'", "'scanner2:'").replace("<title>Radio cuts", "<title>Scanner")
    a, b = p.index("<h1>"), p.index("<section")
    p = p[:a] + "<h1>The scanner</h1><p>Voices from far away that nobody can make out. They are made from the game's own newsreaders, chopped and shuffled.</p>" + p[b:]
    open(os.path.join(ROOT, "export", "scanner.html"), "w", encoding="utf-8", newline="\n").write(p)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    with ThreadPoolExecutor(4) as ex:
        print("\n".join(ex.map(make, range(len(ST)))))
    page()
