"""Mouth shapes for every voice take, from its sound and its caption, on this PC (no downloads, the recordings are only read).

python tools/make_lipsync.py [--langs en,uk,ru] [--show en/pax_exec_board_1_m]   ->  assets/audio/voice/mouth.txt

The caption's letters become sounds (PHONES), and the sounds are laid along the recording: per language, seven loudness bands
50 times a second, one bell curve per sound, learnt from all the takes at once (Viterbi training from a rough guess). Lips
close exactly on m, b, p that way. Gasps, screams and laughs that are not in the caption open the mouth by loudness.
Each line of mouth.txt: `lang/id <tab> digits`, FPS moments a second, five digits (0-9) each: open, ee, oo, teeth (Mouth.SHAPES), brows up.
Brows go up on sentences ending in "!" or "?" and, for LIVELY speakers, on the loud vowels.
Read by scripts/lip_track.gd. Run again after making or replacing takes (the sound measurements are cached in export/).
"""
import argparse
import csv
import math
import os
import pickle
import re
import subprocess
import sys
import warnings
from multiprocessing import Pool

warnings.filterwarnings("ignore")
import audioop

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from voice_loudness import ROOT, VOICE, ffmpeg

OUT = os.path.join(VOICE, "mouth.txt")
CACHE = os.path.join(ROOT, "export", "lipsync_cache.pickle")
RATE, HOP, WIN = 16000, 320, 480        # 50 measurements a second, 30 ms long
FPS = 30
LEAD = 0.03                             # s: a mouth moves a little before the sound
BANDS = [(80, 300), (300, 600), (600, 1000), (1000, 1700), (1700, 2600), (2600, 3900), (4300, 7800)]
ROUNDS = 7

# sound -> open, ee, oo, teeth; None = lips shut
PHONES = {
    "a": (0.95, 0, 0, 0), "e": (0.45, 0.45, 0, 0), "i": (0.05, 0.85, 0, 0), "y": (0.22, 0.5, 0, 0), "o": (0.45, 0, 0.55, 0), "u": (0.05, 0, 0.95, 0),
    "@": (0.35, 0.15, 0, 0), "m": None, "b": None, "p": None, "f": (0, 0.05, 0, 0.55), "v": (0, 0.05, 0, 0.45), "s": (0, 0.25, 0, 0.75),
    "z": (0, 0.25, 0, 0.7), "S": (0, 0, 0.5, 0.5), "t": (0.12, 0.1, 0, 0.35), "d": (0.15, 0.1, 0, 0.3), "n": (0.15, 0.1, 0, 0.2), "l": (0.28, 0.1, 0, 0.1),
    "k": (0.25, 0.1, 0, 0), "g": (0.25, 0.1, 0, 0), "h": (0.35, 0.05, 0, 0), "r": (0.22, 0, 0.2, 0.05), "j": (0.05, 0.6, 0, 0), "w": (0, 0, 0.85, 0),
}
VOWELS = "aeiyou@"
CYR = {"а": "a", "о": "o", "у": "u", "е": "je", "є": "je", "э": "e", "и": "i", "ы": "y", "і": "i", "ї": "ji", "я": "ja", "ю": "ju", "ё": "jo", "й": "j",
       "б": "b", "в": "v", "г": "g", "ґ": "g", "д": "d", "ж": "S", "з": "z", "к": "k", "л": "l", "м": "m", "н": "n", "п": "p", "р": "r", "с": "s", "т": "t",
       "ф": "f", "х": "h", "ц": "ts", "ч": "tS", "ш": "S", "щ": "S", "ь": "", "ъ": "", "'": ""}
CYR_UK = {"и": "y", "е": "e", "щ": "StS", "г": "h"}
WORDS = dict(p.split("=") for p in """the=d@ a=@ you=ju your=jor you're=jor yours=jorz one=wan once=wans two=tu to=tu too=tu do=du does=daz done=dan don't=dont are=ar was=waz
of=av have=hav who=hu what=wat said=sed says=sez there=der their=der they're=der they=dei people=pipl i=ai i'm=aim i'll=ail i've=aiv i'd=aid eye=ai my=mai
by=bai buy=bai why=wai fly=flai flying=flaiin sky=skai try=trai cry=krai dry=drai night=nait right=rait light=lait lights=laits fight=fait tonight=tunait
be=bi he=hi she=Si we=wi me=mi been=bin being=biin some=sam someone=samwan something=samdin come=kam comes=kamz love=lav above=@bav other=ad@r
another=@nad@r mother=mad@r brother=brad@r nothing=nadin money=mani month=mans enough=inaf rough=raf tough=taf through=dru though=do thought=dot
know=no known=non knows=noz knew=nju no=no go=go going=goin gone=gon so=so also=olso ago=@go hello=helo hour=au@r hours=au@rz our=au@r out=aut
house=haus about=@baut down=daun now=nau how=hau town=taun tower=tau@r towers=tau@rz crown=kraun floor=flor floors=florz door=dor four=for pay=pei
five=faiv nine=nain time=taim times=taimz mine=main fine=fain line=lain like=laik life=laif drive=draiv driver=draiv@r drivers=draiv@rz ride=raid smile=smail
alive=@laiv live=liv give=giv woman=wum@n women=wimin could=kud would=wud should=Sud can't=kant won't=wont busy=bizi business=biznis minute=minit
minutes=minits head=hed dead=ded bread=bred ready=redi already=olredi heard=herd heart=hart great=greit break=breik early=erli eight=eit eyes=aiz
farewell=ferwel taxi=taksi police=p@lis machine=m@Sin sure=Sur sugar=Sug@r course=kors cabbie=kabi quiet=kwai@t quite=kwait view=vju new=nju few=fju
beautiful=bjut@ful water=wot@r walk=wok walks=woks talk=tok call=kol all=ol always=olweiz wall=wol walls=wolz small=smol ball=bol almost=olmost both=bos
most=most only=onli old=old cold=kold hold=hold gold=gold told=told over=ov@r open=op@n home=hom put=put pull=pul push=puS full=ful good=gud look=luk
book=buk took=tuk foot=fut blood=blad flood=flad mind=maind kind=kaind find=faind behind=bihaind child=tSaild island=ail@nd idea=aidi@ giant=dSai@nt
key=ki any=eni anyone=eniwan many=meni friend=frend friends=frendz years=jirz year=jir were=wer where=wer here=hir ear=ir hear=hir near=nir
argh=arg aargh=arg off=of office=ofis god=god okay=okei ok=okei want=want watch=watS""".split())
RULES = [("tion", "S@n"), ("sion", "S@n"), ("ture", "tS@r"), ("ough", "o"), ("augh", "o"), ("eigh", "ei"), ("igh", "ai"), ("sch", "sk"), ("tch", "tS"), ("dge", "dS"),
         ("ing", "in"), ("qu", "kw"), ("wh", "w"), ("ph", "f"), ("sh", "S"), ("ch", "tS"), ("th", "d"), ("ck", "k"), ("kn", "n"), ("wr", "r"), ("mb$", "m"),
         ("ee", "i"), ("ea", "i"), ("oo", "u"), ("ou", "au"), ("ow", "au"), ("oa", "o"), ("oi", "oi"), ("oy", "oi"), ("ai", "ei"), ("ay", "ei"), ("ei", "ei"), ("ey", "i"),
         ("ie", "i"), ("au", "o"), ("aw", "o"), ("ew", "ju"), ("ue", "u"), ("ui", "u"), ("er", "@r"), ("ir", "@r"), ("ur", "@r"), ("ar", "ar"), ("or", "or"),
         ("ed$", "d"), ("es$", "z"), ("ce", "s"), ("ci", "si"), ("cy", "si"), ("ge$", "dS"), ("y$", "i"), ("a", "a"), ("e$", ""), ("e", "e"), ("i", "y"), ("o", "o"),
         ("u", "a"), ("y", "y"), ("b", "b"), ("c", "k"), ("d", "d"), ("f", "f"), ("g", "g"), ("h", "h"), ("j", "dS"), ("k", "k"), ("l", "l"), ("m", "m"), ("n", "n"),
         ("p", "p"), ("q", "k"), ("r", "r"), ("s", "s"), ("t", "t"), ("v", "v"), ("w", "w"), ("x", "ks"), ("z", "z")]
LONG = {"a": "ei", "e": "i", "i": "ai", "o": "o", "u": "ju"}


def sounds_en(w: str) -> str:
    if w in WORDS:
        return WORDS[w]
    w = w.replace("'", "")
    if w in WORDS:
        return WORDS[w]
    out, i = "", 0
    while i < len(w):
        m = re.match(r"([aeiou])([bcdfgklmnprstvz])e(s|d|r)?$", w[i:])      # make, nine, rules
        if m:
            c = {"c": "s", "g": "dS"}.get(m.group(2), m.group(2))
            return out + LONG[m.group(1)] + c + {"s": "z", "d": "d", "r": "@r", None: ""}[m.group(3)]
        for a, b in RULES:
            if (a.endswith("$") and w[i:] == a[:-1]) or (not a.endswith("$") and w.startswith(a, i)):
                out += b
                i += len(a.rstrip("$"))
                break
        else:
            i += 1
    return re.sub(r"([bdfgklmnprstvz])\1", r"\1", out)


def sounds(text: str, lang: str) -> list:
    """The words of a caption as strings of sounds."""
    text = re.sub(r"%\w|\{\w+\}|\d+", " ", text.lower().replace("’", "'"))
    out = []
    for w in re.findall(r"[a-z']+|[а-яёіїєґ']+", text):
        if re.match(r"[a-z]", w):
            p = sounds_en(w)
        else:
            p = "".join(CYR_UK[c] if lang == "uk" and c in CYR_UK else CYR.get(c, "") for c in w)
        p = re.sub(r"(?<=[bvgdSzklmnprstfh])j(?=[aeou])", "", p)              # "nya" = n + a
        if p:
            out.append(p)
    return out


def captions() -> dict:
    return {r["keys"]: r for r in csv.DictReader(open(os.path.join(ROOT, "i18n", "strings.csv"), encoding="utf-8-sig"))}


def caption(rows: dict, lang: str, tid: str) -> str:
    k = tid.upper()
    if tid in COPS:
        k = COPS[tid]
    sex = k[-1] if k[-2:] in ("_M", "_F") else "F" if k.endswith("_FF") or k.endswith("_P2") else "M"
    tries = [k, re.sub(r"_(M|F)$", "", k), re.sub(r"_(MM|FF)$", "", k)]
    tries += [t.replace("HOME_", "HOME_SAY_", 1) for t in tries] + [k.replace("COP_", "CUT_")]
    for t in tries:
        if t in rows:
            forms = rows[t][lang].split("|")
            return forms[-1] if sex == "F" else forms[0]
    return ""


COPS = {}      # take -> CSV key, read from make_voices.ps1


def read_cops() -> None:
    for m in re.finditer(r'"?(cop_\w+)"?\]?\s*=\s*@\{\s*key\s*=\s*"(\w+)"', open(os.path.join(ROOT, "tools", "make_voices.ps1"), encoding="utf-8", errors="replace").read()):
        COPS[m.group(1)] = m.group(2)


def bands(job):
    exe, path = job
    n = len(BANDS)
    f = "[0:a]aresample=%d,aformat=channel_layouts=mono,asplit=%d%s;" % (RATE, n, "".join("[i%d]" % i for i in range(n)))
    f += ";".join("[i%d]highpass=f=%d,highpass=f=%d,lowpass=f=%d,lowpass=f=%d,volume=12dB[o%d]" % (i, a, a, b, b, i) for i, (a, b) in enumerate(BANDS))
    f += ";" + "".join("[o%d]" % i for i in range(n)) + "concat=n=%d:v=0:a=1" % n
    raw = subprocess.run([exe, "-v", "error", "-i", path, "-filter_complex", f, "-f", "s16le", "-ac", "1", "-"], capture_output=True).stdout
    each = len(raw) // 2 // n
    out = []
    for t in range(max(0, (each - WIN) // HOP + 1)):
        row = []
        for b in range(n):
            at = (b * each + t * HOP) * 2
            row.append(20.0 * math.log10(audioop.rms(raw[at:at + WIN * 2], 2) + 1.0))
        out.append(row)
    return out


def features(rows: list) -> list:
    """Per moment: loudness against the take's loud parts, then each band against the whole, against the take's own average."""
    tot = [10.0 * math.log10(sum(10 ** (v / 10.0) for v in r)) for r in rows]
    top = sorted(tot)[int(len(tot) * 0.95)]
    share = [[v - t for v in r] for r, t in zip(rows, tot)]
    loud = [s for s, t in zip(share, tot) if t > top - 25.0] or share
    mean = [sum(s[b] for s in loud) / len(loud) for b in range(len(BANDS))]
    return [[max(-60.0, t - top)] + [max(-30.0, min(30.0, s[b] - mean[b])) for b in range(len(BANDS))] for t, s in zip(tot, share)]


# A rough first guess: loudness, then low .. hiss against the average.
GUESS = {"a": (-4, -5, 0, 8, 5, 0, 0, -5), "e": (-6, -2, 5, 2, 0, 4, 2, -4), "i": (-9, 4, 3, -7, -5, 5, 5, -2), "y": (-8, 2, 5, 0, 0, 3, 2, -4), "o": (-5, -2, 5, 6, -2, -4, -4, -7),
         "u": (-9, 4, 5, -2, -6, -6, -6, -7), "@": (-9, 1, 4, 2, 1, 0, 0, -4), "s": (-18, -9, -14, -12, -8, -2, 3, 16), "z": (-17, -2, -9, -9, -7, -1, 3, 13),
         "S": (-15, -9, -13, -9, -3, 6, 9, 10), "f": (-26, -4, -6, -4, -2, 0, 2, 9), "t": (-24, -5, -7, -5, -2, 2, 4, 10), "k": (-24, -4, -5, -2, 2, 4, 2, 4),
         "p": (-28, 0, -3, -2, -1, 0, 0, 3), "h": (-22, -4, -4, 0, 2, 2, 2, 4), "b": (-19, 9, 1, -4, -5, -5, -5, -4), "d": (-19, 7, 1, -4, -3, -1, 0, 1), "g": (-19, 7, 2, -3, -2, 0, 0, 0),
         "m": (-13, 8, 1, -5, -5, -5, -5, -7), "n": (-13, 8, 1, -5, -3, -2, -2, -6), "l": (-11, 4, 4, -1, -3, -1, -1, -6), "r": (-12, 2, 4, 2, 2, 0, -2, -4),
         "v": (-15, 6, 2, -3, -3, -3, -2, 0), "j": (-11, 5, 2, -7, -5, 4, 4, -2), "w": (-11, 5, 5, -1, -6, -7, -7, -7), "_": (-48, 3, -2, -2, 0, 0, 0, 4), "*": (-9, -1, 2, 3, 2, 1, 1, 0)}


def curves(means: dict, spread: dict) -> dict:
    return {p: (means[p], [0.5 / v for v in spread[p]], -0.5 * sum(math.log(v) for v in spread[p])) for p in means}


def states(words: list) -> list:
    out = ["_"]
    for w in words:
        for c in w:
            out += [c, c] if c in VOWELS and c != "@" else [c]
        out.append("_")
    return out


NOISE = 6.0       # how much better "a noise" must fit than quiet


LIVELY = {"pax_streamer": 1.0, "pax_tourist": 0.9, "pax_partier": 0.9, "pax_exec": 0.4, "pax_shady": 0.35, "pax_android": 0.3, "cop": 0.3, "driver_rage": 0.0, "hiccup": 0.0}


def moods(text: str, lang: str) -> list:
    """How far the brows go up, per word of sounds(text)."""
    out = []
    for part in re.findall(r"[^.!?\u2026]+[.!?\u2026]*", text):
        n = len(sounds(part, lang))
        end = part.strip().rstrip('"\u00bb)')
        for k in range(n):
            out.append(0.75 if end.endswith("!") else 0.6 if end.endswith("?") and k >= n * 0.4 else 0.0)
    return out


def brows(tid: str, path: list, seq: list, mood: list, feats: list) -> list:
    much = next((v for k, v in LIVELY.items() if tid.startswith(k)), 0.65)
    word, words = 0, []                                 # the word each state belongs to (a gap: the one before)
    for c in seq:
        words.append(word)
        if c == "_":
            word += 1
    first = words[1] if len(words) > 1 else 0
    raw = []
    for t, j in enumerate(path):
        w = words[j] - first
        v = mood[w] if 0 <= w < len(mood) else 0.0
        if much >= 0.9 and seq[j] in VOWELS and feats[t][0] > -4.0:
            v = max(v + 0.25, 0.55)
        raw.append(min(1.0, v) * much if 0 < j < len(seq) - 1 else 0.0)
    out = []
    for t in range(len(raw)):                           # brows are slower than lips
        near = raw[max(0, t - 9):t + 10]
        out.append(sum(near) / 19.0)
    return out


def align(job):
    """The best path of a take's moments through its sounds -> a sound per moment ("_" = quiet, "*" = a noise not in the text)."""
    feats, seq, cv = job
    if len(feats) < sum(1 for c in seq if c != "_") + 2:
        return None
    need = set(seq) | {"*"}
    like = []
    hush = []
    for f in feats:
        row = {}
        for p in need:
            m, iv, c = cv[p]
            row[p] = c - sum(map(lambda x, a, i: (x - a) * (x - a) * i, f, m, iv))
        hush.append(row["_"] >= row["*"] - NOISE)
        row["_"] = max(row["_"], row["*"] - NOISE)
        like.append(row)
    n = len(seq)
    INF = -1e18
    best = [INF] * n
    best[0] = like[0]["_"]
    if n > 1:
        best[1] = like[0][seq[1]]
    back = []
    for t in range(1, len(feats)):
        row = like[t]
        new = [0.0] * n
        bk = [0] * n
        for j in range(n):
            b, s = best[j], 0
            if j > 0 and best[j - 1] > b:
                b, s = best[j - 1], 1
            if j > 1 and seq[j - 1] == "_" and best[j - 2] > b:
                b, s = best[j - 2], 2
            new[j] = b + row[seq[j]]
            bk[j] = s
        best = new
        back.append(bk)
    j = n - 1 if n < 2 or best[n - 1] >= best[n - 2] else n - 2
    path = [j]
    for bk in reversed(back):
        j -= bk[j]
        path.append(j)
    path.reverse()
    return "".join(("_" if hush[t] else "*") if seq[j] == "_" else seq[j] for t, j in enumerate(path)), path


def learn(takes: dict, pool) -> dict:
    means = {p: list(map(float, g)) for p, g in GUESS.items()}
    spread = {p: [60.0] + [30.0] * len(BANDS) for p in GUESS}
    ids = sorted(takes)
    dims = len(BANDS) + 1
    for r in range(ROUNDS):
        cv = curves(means, spread)
        got = dict(zip(ids, pool.map(align, [(takes[i][0], takes[i][1], cv) for i in ids], chunksize=8)))
        if r == ROUNDS - 1:
            return got
        sums = {}
        for i in ids:
            if not got[i] or not takes[i][2]:
                continue
            for f, c in zip(takes[i][0], got[i][0]):
                s = sums.setdefault(c, [0, [0.0] * dims, [0.0] * dims])
                s[0] += 1
                for d in range(dims):
                    s[1][d] += f[d]
                    s[2][d] += f[d] * f[d]
        for c, (n, a, b) in sums.items():
            k = 60.0                                    # a rare sound stays near the guess
            for d in range(dims):
                old = means[c][d]
                m = (a[d] + k * old) / (n + k)
                means[c][d] = m
                spread[c][d] = max(6.0, (b[d] - 2 * m * a[d] + n * m * m + k * 25.0) / (n + k))
    return {}


def shapes(path: str, feats: list) -> list:
    """Four weights a moment, eased into each other; lips truly shut on m, b, p."""
    raw = []
    for c, f in zip(path, feats):
        loud = min(1.0, max(0.0, 1.0 + (f[0] + 3.0) / 24.0))          # 1 = as loud as the take gets
        if c == "_":
            raw.append((0.0,) * 4)
        elif c == "*":
            raw.append((0.9 * loud ** 1.5, 0.15 * loud, 0.0, 0.0))
        elif PHONES[c] is None:
            raw.append(None)
        else:
            k = 0.55 + 0.5 * loud if c in VOWELS else 1.0
            raw.append(tuple(min(1.0, v * k) for v in PHONES[c]))
    out = []
    ease = (0.12, 0.22, 0.32, 0.22, 0.12)
    for t in range(len(raw)):
        if raw[t] is None:
            out.append(None)
            continue
        v = [0.0] * 4
        for k, e in enumerate(ease):
            r = raw[min(len(raw) - 1, max(0, t + k - 2))]
            for d in range(4):
                v[d] += e * (r[d] if r else 0.0)
        out.append(v)
    res = []
    for i in range(int(len(raw) * HOP / RATE * FPS) + 1):
        at = (i / FPS + LEAD - WIN / 2 / RATE) * RATE / HOP
        a = min(len(out) - 1, max(0, int(math.floor(at))))
        b = min(len(out) - 1, a + 1)
        if out[a] is None or out[b] is None:
            res.append((0, 0, 0, 0))
        else:
            u = min(1.0, max(0.0, at - a))
            res.append(tuple(min(9, int(round(9 * (out[a][d] + (out[b][d] - out[a][d]) * u)))) for d in range(4)))
    return res


def yawn(feats: list) -> list:
    """A yawn is quiet while the mouth is widest: a slow gape from its first breath to its end."""
    on = [t for t, f in enumerate(feats) if f[0] > -38.0]
    a, b = on[0] * HOP / RATE, (on[-1] + 1) * HOP / RATE
    out = []
    for i in range(int(len(feats) * HOP / RATE * FPS) + 1):
        u = (i / FPS - a) / (b - a)
        k = min(1.0, max(0.0, u / 0.4)) if u < 0.65 else max(0.0, 1.0 - (u - 0.65) / 0.35)
        out.append((int(round(9 * k * k * (3 - 2 * k))), 0, 0, 0))
    return out


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--langs", default="en,uk,ru")
    ap.add_argument("--show", default="")
    args = ap.parse_args()
    exe = ffmpeg()
    read_cops()
    cache = pickle.load(open(CACHE, "rb")) if os.path.exists(CACHE) else {}
    rows = captions()
    lines = {}
    if os.path.exists(OUT):
        for l in open(OUT, encoding="utf-8"):
            lines[l.split("\t")[0]] = l.rstrip("\n")
    show = args.show.split(",")
    with Pool(9) as pool:
        for lang in args.langs.split(","):
            folder = os.path.join(VOICE, lang)
            ids = sorted(f[:-4] for f in os.listdir(folder) if f.endswith(".mp3") and not re.match(r"((news|ad|jingle|open|close)_(crown|palace)|scan_police)_", f))   # (the radio's announcers have no face)
            keys = {}
            for i in ids:
                st = os.stat(os.path.join(folder, i + ".mp3"))
                keys[i] = "%s/%s|%d|%d" % (lang, i, st.st_size, int(st.st_mtime))
            todo = [i for i in ids if keys[i] not in cache]
            for i, r in zip(todo, pool.imap(bands, [(exe, os.path.join(folder, i + ".mp3")) for i in todo], chunksize=4)):
                cache[keys[i]] = r
            takes, bare = {}, []
            for i in ids:
                w = sounds(caption(rows, lang, i), lang)
                if not w:
                    bare.append(i)
                takes[i] = (features(cache[keys[i]]), states(w), bool(w))
            got = learn(takes, pool)
            for l in [l for l in lines if l.startswith(lang + "/")]:
                del lines[l]
            for i in ids:
                path = got[i][0] if got[i] else "*" * len(takes[i][0])
                up = brows(i, got[i][1], takes[i][1], moods(caption(rows, lang, i), lang), takes[i][0]) if got[i] else [0.0] * len(path)
                lift = [min(9, int(round(9 * up[min(len(up) - 1, int(k / FPS * RATE / HOP))]))) for k in range(int(len(up) * HOP / RATE * FPS) + 1)]
                lines[lang + "/" + i] = "%s/%s\t%s" % (lang, i, "".join("%d%d%d%d%d" % (*s, s[0] * 0.6 if "yawn" in i else b) for s, b in zip(yawn(takes[i][0]) if "yawn" in i else shapes(path, takes[i][0]), lift)))
                if lang + "/" + i in show:
                    print(lang, i, "|", " ".join(sounds(caption(rows, lang, i), lang)))
                    for t in range(0, len(path), 50):
                        print("%4ds %s" % (t // 50, path[t:t + 50]))
                        print("      " + "".join(chr(48 + min(9, max(0, int(10 + f[0] / 5)))) for f in takes[i][0][t:t + 50]))
            allp = "".join(p[0] for p in got.values() if p)
            print("%s: %d takes; no caption: %s; too short for their text: %s; quiet %.0f%%, noises %.1f%%" % (
                lang, len(ids), ", ".join(bare) or "-", ", ".join(i for i in ids if got[i] is None) or "-", 100.0 * allp.count("_") / len(allp), 100.0 * allp.count("*") / len(allp)))
    pickle.dump(cache, open(CACHE, "wb"))
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines[k] for k in sorted(lines)) + "\n")
    print("mouth.txt: %d takes, %.0f KB" % (len(lines), os.path.getsize(OUT) / 1024))


if __name__ == "__main__":
    main()
