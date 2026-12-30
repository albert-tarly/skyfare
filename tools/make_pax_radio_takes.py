"""Takes for what passengers say about the radio (PAX_*_RADIO_*) and the police on the scanner (SCAN_POLICE_*), texts in i18n/strings.csv.
  python tools/make_pax_radio_takes.py --credits 26000 --out export/voice_ab/radio_pax [--dry] [--only <regex on lang/id>]
One take each -> <out>/a/<lang>/<id>.mp3, ending in silence and levelled to -18 LUFS; takes that are there are kept. Voices: pax_voices.txt
(ids as in the account), the acting tags of make_voices.ps1. Credits = characters sent; it stops before going over. Same-sex couples: the
second voice of their sex. Then: python tools/voice_round.py page radio_pax."""
import argparse, csv, json, os, re, subprocess, sys, threading, urllib.error, urllib.request
from concurrent.futures import ThreadPoolExecutor

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_radio_takes as m
from make_radio_cast import ROOT, spoken

ACT = {"WORKER": "[gruff] [tired] [dry humor]", "EXEC": "[brisk] [impatient] [businesslike]", "TOURIST": "[excited] [cheerful] [wide-eyed]", "VIP": "[slow] [posh] [softly condescending]",
       "PARTIER": "[very drunk] [slurring]", "SHADY": "[low voice] [tense] [almost whispering]", "COUPLE": "[irritated] [defensive]", "COUPLE2": "[sarcastic] [hurt]",
       "ELDER": "[elderly voice] [slow] [warm] [slightly shaky]", "STREAMER": "[bubbly] [loud] [talking to a camera]", "COP": "[police radio dispatcher] [deadpan] [bored]"}
TAG = {"en": "", "uk": "[native Ukrainian speaker] ", "ru": ""}
COP = {"en": "", "uk": "B31Kx7rXmNnYqp1QWHR2", "ru": "hU3rD0Yk7DoiYULTX1pD"}   # cop_driver
ps = open(os.path.join(ROOT, "tools", "make_voices.ps1"), encoding="utf-8", errors="replace").read()
COP["en"] = re.search(r'\$COP_DRIVER\s*=\s*"(\w+)"', ps)[1]
VOICE = {}
for l in open(os.path.join(ROOT, "tools", "pax_voices.txt"), encoding="utf-8"):
    q = re.match(r"(en|uk|ru)\s+pax_(\w+)\s*=\s*\S+/(\w+)", l)
    if q:
        VOICE[q[1], q[2]] = q[3]


def jobs():
    for r in csv.reader(open(os.path.join(ROOT, "i18n", "strings.csv"), encoding="utf-8", newline="")):
        k = r[0] if r else ""
        if not re.match(r"SCAN_POLICE_\d|PAX_\w+_RADIO_", k):
            continue
        for lang, cell in zip(("en", "uk", "ru"), r[1:4]):
            f = cell.split("|")
            if k.startswith("SCAN"):
                yield lang, k.lower(), f[0], "COP", COP[lang]
            elif "COUPLE" in k:   # _P2 = the woman, the others the man; the pair of one sex: a second voice for the one who differs
                p2 = k.endswith("_P2")
                yield lang, k.lower(), f[0], "COUPLE2" if p2 else "COUPLE", VOICE[lang, "couple_f" if p2 else "couple_m"]
                yield lang, k.lower() + ("_mm" if p2 else "_ff"), f[0 if p2 else -1], "COUPLE2" if p2 else "COUPLE", VOICE[lang, "couple_m2" if p2 else "couple_f2"]
            else:
                t = k.split("_")[1]
                for i, s in enumerate("mf"):
                    yield lang, k.lower() + "_" + s, f[min(i, len(f) - 1)], t, VOICE[lang, t.lower() + "_" + s]


def text(j):
    return TAG[j[0]] + ACT[j[3]] + " " + spoken(j[2], j[0]) + m.EXTRA[j[0]]


lock, left, failed = threading.Lock(), 0, threading.Event()


def make(j):
    global left
    p = os.path.join(a.out, "a", j[0], j[1] + ".mp3")
    os.makedirs(os.path.dirname(p), exist_ok=True)
    body, best = text(j), None
    for n in range(2):
        with lock:
            if failed.is_set() or left < len(body):
                break
            left -= len(body)
        q = urllib.request.Request("https://api.elevenlabs.io/v1/text-to-speech/%s?output_format=mp3_44100_128" % j[4],
                                   data=json.dumps({"text": body, "model_id": "eleven_v3", "language_code": j[0], "voice_settings": {"stability": 0.5, "similarity_boost": 0.8}}).encode(),
                                   headers={"xi-api-key": os.environ["ELEVENLABS_API_KEY"], "Content-Type": "application/json"})
        try:
            data = urllib.request.urlopen(q, timeout=90).read()
        except urllib.error.HTTPError as e:
            failed.set()   # (nothing more is sent)
            return "ERROR %s/%s: %d %s" % (j[0], j[1], e.code, e.read()[:300])
        except OSError as e:   # (the line dropped: the second try is for this too; what is missing is made by running it again)
            print("connection: %s/%s %s" % (j[0], j[1], e), flush=True)
            continue
        tmp = p + ".try%d.mp3" % n
        open(tmp, "wb").write(data)
        quiet = m.cut_extra(tmp)
        if best is None or quiet > best:
            os.replace(tmp, p)
            best = quiet
        else:
            os.remove(tmp)
        if quiet > 0:
            break
    if best is None:
        return "skipped %s/%s" % (j[0], j[1])
    e = subprocess.run(["ffmpeg", "-hide_banner", "-i", p, "-af", "ebur128=peak=true", "-f", "null", "-"], capture_output=True, text=True, encoding="utf-8", errors="replace").stderr.split("Summary:")[1]
    g = min(-18 - float(re.search(r"I:\s+(-?[\d.]+)", e)[1]), -1 - float(re.search(r"Peak:\s+(-?[\d.]+)", e)[1]))
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", p, "-af", "volume=%.2fdB" % g, "-b:a", "128k", p + ".t.mp3"], check=True)
    os.replace(p + ".t.mp3", p)
    return "" if best > 0 else "NO PAUSE %s/%s" % (j[0], j[1])


a = argparse.ArgumentParser()
a.add_argument("--credits", type=int, required=True)
a.add_argument("--out", required=True)
a.add_argument("--only", default="")
a.add_argument("--dry", action="store_true")
a = a.parse_args()
left = a.credits
todo = [j for j in jobs() if re.search(a.only, j[0] + "/" + j[1]) and not os.path.exists(os.path.join(a.out, "a", j[0], j[1] + ".mp3"))]
print(len(todo), "takes,", sum(len(text(j)) for j in todo), "credits without second tries")
if a.dry:
    for j in todo[:: max(1, len(todo) // 8)]:
        print(" ", j[0], j[1], j[4], text(j))
else:
    with ThreadPoolExecutor(3) as pool:
        for r in pool.map(make, todo):
            if r:
                print(r, flush=True)
    print("credits left of the %d: about %d" % (a.credits, left))
