"""The owner's picks from a listening page, applied; and the next round's candidates.

    python tools/voice_round.py apply <picks.txt> --cols <cols.txt> --out <name> [--cuts <cuts.txt>]
    python tools/voice_round.py takes <plan.txt> --out <name> [--clean] [--dry]   # --clean: one take per line, retaken until it ends in silence
    python tools/voice_round.py best <from> <name>  [--keep 3]   # of many plain takes per line, those that end most cleanly -> columns c, d, e
    python tools/voice_round.py prompts <list.txt> --out <name>   # "redo myself": a page of ready prompts for the ElevenLabs site
    python tools/voice_round.py mine <name>                       # the owner's own takes (export/voice_ab/<name>_mine/<lang>/<id>.mp3) -> column "mine"
    python tools/voice_round.py page <name> --title "<label>"

A round = export/voice_ab/<name>/<column>/<lang>/<id>.mp3 (columns a, b, c... = takes, fixed / fixed2 = repaired copies) and
<name>/hints.txt (a line under a caption). `apply` reads the lines the page copies ("lang/id = pick  # comment"):
  a pick without a comment         -> into assets/audio/voice (then run voice_loudness.py, make_lipsync.py, --import)
  a pick with fade / silence / breath / denoise -> the pick and a repaired copy into the new round (nothing changes unheard)
  "neither", "cuts off too early" and anything else -> needs new takes: printed, write them into a plan. A pick stays on the page.
  takes of the old round nobody picked or named stay where they are.
--cols: where the old round's columns are, "column = folder" per line (default: <old round>/<column>).
--cuts: "lang/id | seconds | fade" per line: where the words end (a breath can't be told from speech by loudness alone).
  "redo myself" -> listed apart: write them into <list.txt> ("lang/id | swaps | tags | note", several lines = several prompts to try).
Plan lines: langs | ids | column | tags | swaps | after | stability | model | langtag   ("" = the line's own; see make_voices.ps1).
"""
import argparse
import array
import html
import math
import os
import re
import shutil
import subprocess
from concurrent.futures import ThreadPoolExecutor

import clean_end

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
AB = os.path.join(ROOT, "export", "voice_ab")
ASSETS = os.path.join(ROOT, "assets", "audio", "voice")
DENOISE = ["afftdn=nr=18:nf=-38:tn=1", "afftdn=nr=10:nf=-42:tn=1"]   # strong (the owner's pick so far), gentle
PAD = 0.15


def levels(f):
    """Loudness (dB) of every 10 ms."""
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", f, "-ac", "1", "-ar", "16000", "-f", "s16le", "-"], capture_output=True).stdout
    s = array.array("h", raw)
    return [10 * math.log10(sum(x * x for x in s[i:i + 160]) / 160 + 1) for i in range(0, len(s) - 159, 160)]


def write(src, dst, start, end, fade, noise=""):
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    chain = ([noise] if noise else []) + ["atrim=%.3f:%.3f" % (start, end), "asetpts=PTS-STARTPTS",
        "afade=t=out:st=%.3f:d=%.3f" % (max(0.0, end - start - fade), fade), "apad=pad_dur=%.2f" % PAD]
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", src, "-af", ",".join(chain), "-b:a", "128k", "-ar", "44100", dst], check=True)


def repair(src, note, cut):
    """[(start, end, fade, denoise)] for the comment, one per copy worth hearing."""
    v = levels(src)
    n = len(v) * 0.01
    # A take faded once already ends in our own dead silence: fade again from its last sound, longer.
    last = max(i for i, x in enumerate(v) if x > 12) + 1
    again = len(v) - last >= 12 and "silence" not in note
    start, end = 0.0, last * 0.01 if again else n
    if "silence" in note:
        top = sorted(v)[int(len(v) * 0.95)]
        loud = [i for i, x in enumerate(v) if x > top - 38]
        if not re.search(r"\b(end|after)\b", note) or "before" in note:
            start = max(0.0, loud[0] * 0.01 - 0.06)
        if not re.search(r"\b(start|before)\b", note) or "after" in note:
            end = min(n, loud[-1] * 0.01 + 0.13)
    fades = [int(x) / 1000 for x in re.findall(r"(\d{2,3})\s*(?:ms)?", note)] if "fade" in note else []
    fade = [max(f, 0.15) if again else f for f in fades] or [0.07]
    if cut:
        return [(start, c[0], c[1], "") for c in cut]
    noises = DENOISE if "denoise" in note else [""]
    return [(start, end, f, z) for z in noises for f in fade][:2]


def read_picks(f):
    for line in open(f, encoding="utf-8-sig"):
        m = re.match(r"\s*((?:en|uk|ru)/\w+) = (\w+)(?:\s+# (.*))?$", line.rstrip())
        if m:
            yield m[1], m[2], (m[3] or "").strip()


def apply(a):
    cols = dict([x.strip() for x in l.split("=", 1)] for l in open(a.cols, encoding="utf-8") if "=" in l)
    cuts = {}
    if a.cuts:
        for l in open(a.cuts, encoding="utf-8"):
            p = [x.strip() for x in l.split("|")]
            if len(p) == 3:
                cuts.setdefault(p[0], []).append((float(p[1]), float(p[2])))
    out = os.path.join(AB, a.out)
    os.makedirs(out, exist_ok=True)
    done = {"game": 0, "repaired": 0}
    hints, retake, myself = [], [], []
    for take, pick, note in read_picks(a.picks):
        find = lambda c: os.path.join(AB, cols[c], *take.split("/")) + ".mp3"
        to = lambda c: os.path.join(out, c, *take.split("/")) + ".mp3"
        if pick != "neither" and not note:
            os.makedirs(os.path.dirname(os.path.join(ASSETS, take)), exist_ok=True)
            shutil.copy2(find(pick), os.path.join(ASSETS, take) + ".mp3")
            done["game"] += 1
            continue
        hints.append("%s | last round: %s%s" % (take, pick, ", " + note if note else ""))
        if "redo myself" in note:
            myself.append(take)
            continue
        fixable = bool(re.search("fade|silence|breath|denoise", note)) and "maybe 70ms" not in note or take in cuts
        if pick != "neither":
            os.makedirs(os.path.dirname(to(pick)), exist_ok=True)
            shutil.copy2(find(pick), to(pick))
        if fixable and pick != "neither":
            for i, (s, e, f, z) in enumerate(repair(find(pick), note, cuts.get(take))):
                write(find(pick), to(["fixed", "fixed2"][i]), s, e, f, z)
                done["repaired"] += 1
        elif fixable:   # "neither, fade 70ms": both takes, faded
            for i, c in enumerate("ab"):
                s, e, f, z = repair(find(c), note, None)[0]
                write(find(c), to(["fixed", "fixed2"][i]), s, e, f, z)
                done["repaired"] += 1
        if pick == "neither" or not fixable or re.search("too early|livelier|\\+ Т", note):
            retake.append("%s = %s  # %s" % (take, pick, note))
    with open(os.path.join(out, "hints.txt"), "w", encoding="utf-8") as f:
        f.write("\n".join(hints) + "\n")
    print("%(game)d takes into the game, %(repaired)d repaired copies" % done)
    print("the owner redoes these (%d): %s" % (len(myself), " ".join(myself)))
    print("need new takes (%d):\n  %s" % (len(retake), "\n  ".join(retake)))


def takes(a):
    plan = []
    for l in open(a.plan, encoding="utf-8"):
        if l.strip() and not l.startswith("#"):
            p = [x.strip() for x in l.rstrip("\n").split("|")] + [""] * 9
            plan += [[lang.strip()] + p[1:9] for lang in p[0].split(",")]

    def clean(p):   # one take, taken again until it ends in silence (clean_end.py)
        lang, take, col = p[:3]
        if "*" in take or "," in take:
            raise SystemExit("--clean: one take per line, not " + take)
        path = os.path.join(AB, a.out, col, lang, take + ".mp3")
        os.makedirs(os.path.dirname(path), exist_ok=True)

        def make(f, after):
            tmp = col + "_tmp_%s_%s" % (lang, take)
            if not one([lang, take, tmp] + p[3:5] + [(p[5] + after).strip()] + p[6:]):
                raise SystemExit("no take: %s/%s" % (lang, take))
            shutil.move(os.path.join(AB, a.out, tmp, lang, take + ".mp3"), f)
            shutil.rmtree(os.path.join(AB, a.out, tmp))
        print(lang, take, col, "%.2f s of quiet at the end" % clean_end.best(make, path), flush=True)
        return 1

    def one(p):
        lang, ids, col, tags, swap, after, stab, model, langtag = p
        cmd = ["powershell", "-NoProfile", "-File", "tools/make_voices.ps1", "-Langs", lang, "-Only", ids, "-OutDir", "export/voice_ab/%s/%s" % (a.out, col)]
        for flag, value in (("-Tags", tags), ("-Swap", swap), ("-After", " " + after if after else ""), ("-Stability", stab), ("-Model", model), ("-LangTag", langtag)):
            if value:
                cmd += [flag, value]
        r = subprocess.run(cmd + (["-DryRun"] if a.dry else []), cwd=ROOT, capture_output=True)
        text = (r.stdout + r.stderr).decode("utf-8", "replace")
        made = len(re.findall(r"^made ", text, re.M))
        print(lang, ids, col, "made %d" % made if made else text.strip()[:300], flush=True)
        return made

    with ThreadPoolExecutor(4) as ex:
        print("%d takes made" % sum(ex.map(clean if a.clean and not a.dry else one, plan)))


def ending(f):
    """How a take ends, higher = cleaner: dB from its speech level down to its last 40 ms, and up to 0.2 s of quiet before the end."""
    v = levels(f)
    top = sorted(v)[int(len(v) * 0.9)]
    quiet = 0
    while quiet < len(v) and v[-1 - quiet] < top - 28:
        quiet += 1
    return top - sum(v[-4:]) / 4 + min(quiet, 20), quiet * 10


def best(a):
    src, out = os.path.join(AB, a.src), os.path.join(AB, a.name)
    found = {}
    for col in sorted(os.listdir(src)):
        for lang in os.listdir(os.path.join(src, col)):
            for n in os.listdir(os.path.join(src, col, lang)):
                found.setdefault(lang + "/" + n[:-4], []).append(os.path.join(src, col, lang, n))
    for take, files in sorted(found.items()):
        if len(files) >= 6:   # (fewer = each tries something else: all of them go on the page)
            files = sorted(files, key=ending, reverse=True)[:a.keep]
        for col, f in zip("cdefgh", files):
            to = os.path.join(out, col, *take.split("/")) + ".mp3"
            os.makedirs(os.path.dirname(to), exist_ok=True)
            shutil.copy2(f, to)
        print(take, " ".join("%s:%.0f dB, %d ms quiet" % (f.split(os.sep)[-3], *ending(f)) for f in files))


def prompts(a):
    names = dict(re.findall(r'"(\w{20})"\s+# (.+)', open(os.path.join(ROOT, "tools", "make_voices.ps1"), encoding="utf-8-sig").read()))
    asked = {}
    for l in open(a.list, encoding="utf-8"):
        p = [x.strip() for x in l.rstrip("\n").split("|")] + [""] * 4
        if "/" not in p[0]:
            continue
        lang, take = p[0].split("/")
        quote = lambda x: "'" + x.replace("'", "''") + "'"
        cmd = "[Console]::OutputEncoding=[Text.Encoding]::UTF8; & tools/make_voices.ps1 -DryRun -OutDir export/voice_ab/none -Langs %s -Only %s" % (lang, take)
        cmd += (" -Swap " + quote(p[1]) if p[1] else "") + (" -Tags " + quote(p[2]) if p[2] else "")
        out = subprocess.run(["powershell", "-NoProfile", "-Command", cmd], cwd=ROOT, capture_output=True).stdout.decode("utf-8", "replace")
        m = re.search(r"\[(\S+), (\w+), stability ([\d.,]+)\]: (.*)", out)
        if not m:
            raise SystemExit("no prompt for %s: %s" % (p[0], out[:300]))
        asked.setdefault(p[0], []).append((m[1], m[2], m[3], m[4].strip(), p[3]))
    body = []
    for take, tries in asked.items():
        model, voice, stab = tries[0][:3]
        body.append("<section><h2>%s</h2><p>Voice: <b>%s</b> <small>(ID %s)</small><br>Model: <b>%s</b> · Stability: <b>%s</b> · Language: <b>%s</b><br>Save as: <code>%s.mp3</code></p>"
            % (take, html.escape(names.get(voice, "?")), voice, {"eleven_v3": "Eleven v3"}.get(model, model), {"0": "Creative", "0.5": "Natural", "0,5": "Natural", "1": "Robust"}.get(stab, stab),
               {"en": "English", "uk": "Ukrainian", "ru": "Russian"}[take[:2]], take.split("/")[1]))
        for t in tries:
            body.append("<div class=p><textarea readonly rows=3>%s</textarea><button>Copy</button><span>%s</span></div>" % (html.escape(t[3]), html.escape(t[4])))
        body.append("</section>")
    out = os.path.join(ROOT, "export", "voice_prompts_%s.html" % a.out)
    with open(out, "w", encoding="utf-8") as f:
        f.write("""<!DOCTYPE html><meta charset=utf-8><meta name=viewport content="width=device-width,initial-scale=1"><title>Voice prompts</title>
<style>body{background:#15171c;color:#ddd;font:16px system-ui;max-width:760px;margin:0 auto;padding:16px}section{border-top:1px solid #444;padding:8px 0 16px}h2{font-size:17px;color:#fb3}
textarea{width:100%;box-sizing:border-box;background:#222;color:#fff;border:1px solid #555;font:16px system-ui;padding:8px}button{font:15px system-ui;padding:8px 18px;margin:4px 10px 0 0;background:#f90;border:0;border-radius:8px}.p{margin:12px 0}span,small{color:#aaa}</style>
<h1>Redo myself: prompts</h1><p>On the ElevenLabs site: Text to Speech, pick the voice and settings, paste a prompt, download the take you like.</p>"""
            + "\n".join(body) + """<script>document.querySelectorAll("button").forEach(b => b.onclick = () => { const t = b.previousElementSibling; t.focus(); t.select(); document.execCommand("copy"); b.textContent = "Copied"; setTimeout(() => b.textContent = "Copy", 1200); });</script>""")
    os.makedirs(os.path.join(AB, a.out + "_mine"), exist_ok=True)
    print("%s: %d lines, %d prompts" % (out, len(asked), sum(map(len, asked.values()))))


def mine(a):
    base = os.path.join(AB, a.name + "_mine")
    n = 0
    for lang in ("en", "uk", "ru"):
        d = os.path.join(base, lang)
        for f in sorted(os.listdir(d)) if os.path.isdir(d) else []:
            if f.endswith(".mp3"):
                to = os.path.join(AB, a.name, "mine", lang, f)
                os.makedirs(os.path.dirname(to), exist_ok=True)
                shutil.copy2(os.path.join(d, f), to)
                n += 1
    print("%d of the owner's takes on the page (once in the game: add them to $HAND in make_voices.ps1)" % n)


def page(a):
    base = os.path.join(AB, a.name)
    order = ["mine", "a", "b", "fixed", "fixed2", "c", "d", "e", "f", "g"]
    cols = [c for c in order if os.path.isdir(os.path.join(base, c))]
    subprocess.run(["powershell", "-NoProfile", "-File", "tools/make_voice_compare.ps1", "-New", ",".join("export/voice_ab/%s/%s" % (a.name, c) for c in cols),
        "-Names", ",".join(cols), "-Label", a.title, "-Hints", "export/voice_ab/%s/hints.txt" % a.name, "-Out", "export/voice_compare_%s.html" % a.name], cwd=ROOT, check=True)


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    p = sub.add_parser("apply"); p.add_argument("picks"); p.add_argument("--cols", required=True); p.add_argument("--out", required=True); p.add_argument("--cuts")
    p = sub.add_parser("takes"); p.add_argument("plan"); p.add_argument("--out", required=True); p.add_argument("--dry", action="store_true"); p.add_argument("--clean", action="store_true")
    p = sub.add_parser("best"); p.add_argument("src"); p.add_argument("name"); p.add_argument("--keep", type=int, default=3)
    p = sub.add_parser("prompts"); p.add_argument("list"); p.add_argument("--out", required=True)
    p = sub.add_parser("mine"); p.add_argument("name")
    p = sub.add_parser("page"); p.add_argument("name"); p.add_argument("--title", required=True)
    args = ap.parse_args()
    {"apply": apply, "takes": takes, "best": best, "prompts": prompts, "mine": mine, "page": page}[args.cmd](args)
