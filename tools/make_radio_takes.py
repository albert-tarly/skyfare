"""The radio announcers' real takes (texts: rows NEWS_ / AD_ / JINGLE_ + CROWN_ / PALACE_ in i18n/strings.csv; voices: tools/radio_voices.txt).
  python tools/make_radio_takes.py --credits 5000 --dry      what fits into that many credits, in which order; calls nothing
  python tools/make_radio_takes.py --credits 5000            makes it -> export/radio_takes/<lang>/<key>.mp3 (those play in the game when run
                                                             from the project, scripts/radio_host.gd); takes that are there are kept
  ... --credits 9000 --retakes <list> --out <folder>         new takes of single pieces: `lang/KEY | column | swaps (a=>b; c=>d) | tags | stability (0, 0.5, 1)` per line
                                                             -> <folder>/<column>/<lang>/<key>.mp3 (a tag may stand in a swap: before the disclaimer)
Credits = characters sent (eleven_v3), tags and retries included: it stops before going over. A piece is made in all three languages or
not at all. A cut-off ending is taken again up to twice if the credits allow. Then the owner's listening page, and only passed takes go to
assets/audio/voice/<lang>/ (+ voice_loudness.py, --import). Key: ELEVENLABS_API_KEY."""
import argparse, json, os, re, subprocess, threading, urllib.error, urllib.request
from concurrent.futures import ThreadPoolExecutor

import clean_end
from make_radio_cast import LANG_TAG, ROOT, TEXT, VOICES, spoken

OUT = os.path.join(ROOT, "export", "radio_takes")
ACT = {"NEWS_CROWN": "[radio news anchor, fast, deadpan]", "AD_CROWN": "[radio advert, hugely excited, loud]", "JINGLE_CROWN": "[radio station ident, punchy]",
       "NEWS_PALACE": "[smooth, elegant radio host, unhurried]", "JINGLE_PALACE": "[smooth, elegant radio host, unhurried]"}
LIVELY = "[luxury radio commercial, smiling, confident, lively]"   # Rich FM in Russian: "elegant, unhurried" sounded read aloud (owner, 2026-12-30)


def act(lang, key):
    return LIVELY if lang == "ru" and "PALACE" in key else ACT[key.rsplit("_", 1)[0]]


ACT["OPEN_CROWN"], ACT["OPEN_PALACE"] = "[radio news opening headline, urgent, dramatic]", "[smooth, elegant radio host, smiling]"
ACT["CLOSE_CROWN"], ACT["CLOSE_PALACE"] = "[radio news anchor, signing off, deadpan]", "[smooth, elegant radio host, signing off, smiling]"
ROLE = {"CLOSE_CROWN": "news", "CLOSE_PALACE": "rich", "OPEN_CROWN": "news", "OPEN_PALACE": "rich", "NEWS_CROWN": "news", "AD_CROWN": "ad", "JINGLE_CROWN": "news", "NEWS_PALACE": "rich", "JINGLE_PALACE": "rich"}
PICK = {}
for row in open(os.path.join(ROOT, "tools", "radio_voices.txt"), encoding="utf-8"):
    if not row.startswith("#") and row.strip():
        PICK[row.split()[0]] = dict(p.split("=") for p in row.split()[1:])


def order():
    """A bit of everything first: one jingle, two news and one advert per station, then round again."""
    pools = {k: sorted((x for x in TEXT if re.fullmatch(k + r"_\d+", x)), key=lambda x: int(x.rsplit("_", 1)[1])) for k in ACT}
    out = []
    while any(pools.values()):
        for k, n in (("OPEN_CROWN", 1), ("CLOSE_CROWN", 1), ("CLOSE_PALACE", 1), ("OPEN_PALACE", 1), ("JINGLE_CROWN", 1), ("NEWS_CROWN", 2), ("AD_CROWN", 2), ("JINGLE_PALACE", 1), ("NEWS_PALACE", 2)):
            out += pools[k][:n]
            pools[k] = pools[k][n:]
    return out


def said(lang, key):
    if "#" in key:
        swaps, tags = RETAKE[(lang, key)][:2]
        text = TEXT[key.split("#")[0]][lang]
        for x in filter(None, (y.strip() for y in swaps.split(";"))):
            old, new = x.split("=>")
            assert old in text, (lang, key, old)
            text = text.replace(old, new)
        return LANG_TAG[lang] + (tags or act(lang, key.split("#")[0])) + " " + spoken(text, lang)
    return LANG_TAG[lang] + act(lang, key) + " " + spoken(TEXT[key][lang], lang)


RETAKE = {}   # (lang, "KEY#column") -> (swaps, tags)


def path(lang, key):
    if "#" in key:
        return os.path.join(ROOT, a.out, key.split("#")[1], lang, key.split("#")[0].lower() + ".mp3")
    return os.path.join(OUT, lang, key.lower() + ".mp3")


# A throwaway phrase behind a long pause, cut off in that silence: the last real word always rings out (4 of 4, 2026-12-30;
# pause tags alone cut the end off in more than half of the Ukrainian and Russian news).
EXTRA = {"en": " [long pause] To be continued.", "uk": " [long pause] Далі буде.", "ru": " [long pause] Продолжение следует."}
PAUSE = 0.8      # s: the silence before the throwaway phrase is at least this long


def cut_extra(file):
    """Cuts the throwaway phrase off; the length of the silence it was cut in, 0 = none found (nothing is cut)."""
    lv = clean_end.levels(file)
    top, runs, start = max(lv), [], None
    for i, x in enumerate(lv + [0]):
        if x < top - 34:
            start = i if start is None else start
        elif start is not None:
            runs.append((start, i))
            start = None
    runs = [(a, b) for a, b in runs if (b - a) * clean_end.STEP >= PAUSE and a > len(lv) * 0.15]   # (0.4 missed one-word lines, 2026-12-30)
    if not runs:
        return 0.0
    a, b = runs[-1] if runs[-1][1] < len(lv) - 5 or len(runs) == 1 else runs[-2]   # (a silence at the very end is behind the phrase)
    end = a * clean_end.STEP + clean_end.KEEP
    tmp = file + ".t.mp3"
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", file, "-t", "%.2f" % end, "-af", "afade=out:st=%.2f:d=0.2" % (end - 0.2), "-b:a", "128k", tmp], check=True)
    os.replace(tmp, file)
    return (b - a) * clean_end.STEP


left, lock, failed = 0, threading.Lock(), threading.Event()


def make(job):
    global left
    lang, key = job
    if failed.is_set():   # (an error: nothing more is sent)
        return "skipped %s/%s" % job
    os.makedirs(os.path.dirname(path(lang, key)), exist_ok=True)
    found = None
    for k, after in enumerate([EXTRA[lang]] * 3):
        text = said(lang, key) + after
        with lock:
            if k and left < len(text):   # (the first tries were counted when the list was made)
                break
            if k:
                left -= len(text)
        body = {"text": text, "model_id": "eleven_v3", "language_code": lang, "voice_settings": {"stability": float((RETAKE.get((lang, key)) or ("", "", ""))[2] or 0.5), "similarity_boost": 0.8}}
        req = urllib.request.Request("https://api.elevenlabs.io/v1/text-to-speech/%s?output_format=mp3_44100_128" % VOICES[lang][PICK[lang][ROLE[key.split("#")[0].rsplit("_", 1)[0]]]][0],
                                     data=json.dumps(body).encode(), headers={"xi-api-key": os.environ["ELEVENLABS_API_KEY"], "Content-Type": "application/json"})
        try:
            data = urllib.request.urlopen(req, timeout=90).read()
        except urllib.error.HTTPError as e:
            failed.set()
            raise SystemExit("%s: %d %s" % (job, e.code, e.read()[:300]))
        tmp = path(lang, key) + ".try%d.mp3" % k
        with open(tmp, "wb") as f:
            f.write(data)
        quiet = cut_extra(tmp)
        if found is None or quiet > found:
            os.replace(tmp, path(lang, key))
            found = quiet
        else:
            os.remove(tmp)
        if quiet > 0.0:
            break
    return "%s/%s pause %.2f%s" % (lang, key, found, "" if found > 0.0 else "   <-- NO PAUSE: the throwaway phrase is still in")


if __name__ == "__main__":
    a = argparse.ArgumentParser()
    a.add_argument("--credits", type=int, required=True)
    a.add_argument("--dry", action="store_true")
    a.add_argument("--retakes")
    a.add_argument("--out")
    a = a.parse_args()
    left, jobs, keys = int(a.credits * 0.75), [], []   # (a quarter is kept for second tries)
    if a.retakes:
        for row in open(a.retakes, encoding="utf-8"):
            if row.strip() and not row.startswith("#"):
                p = [x.strip() for x in row.split("|")] + ["", "", ""]
                RETAKE[(p[0].split("/")[0], p[0].split("/")[1] + "#" + p[1])] = (p[2], p[3], p[4])
    for key in list(dict.fromkeys(k for _, k in RETAKE)) or order():
        new = [(l, key) for l in LANG_TAG if (not RETAKE or (l, key) in RETAKE) and not os.path.exists(path(l, key))]
        cost = sum(len(said(l, k)) + len(EXTRA[l]) for l, k in new)
        if new and cost <= left:
            left -= cost
            jobs += new
            keys.append(key)
    first = int(a.credits * 0.75) - left
    left = a.credits - first
    print("%d pieces, %d takes, %d credits; %d kept for second tries" % (len(keys), len(jobs), first, left))
    print(" ".join(keys))
    if not a.dry:
        with ThreadPoolExecutor(3) as pool:
            for r in pool.map(make, jobs):
                print(r)
        print("credits left of the %d: about %d" % (a.credits, left))
