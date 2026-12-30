"""Casting for the radio (docs/plan_0.8.0.md): every candidate reads one Diamond Station news item, one advert and one Rich FM news item.
  python tools/make_radio_cast.py --dry      what would be made, and how many characters; calls nothing
  python tools/make_radio_cast.py            takes -> export/voice_ab/radio_cast/<lang>/<voice>_<role>.mp3 (kept ones stay)
  python tools/make_radio_cast.py --page     export/radio_cast.html: the owner picks a voice per role and language
Only voices already on the account: nothing is added there. Stops at the first error. Key: ELEVENLABS_API_KEY."""
import csv, html, json, os, re, sys, urllib.error, urllib.request
from concurrent.futures import ThreadPoolExecutor

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import clean_end

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "export", "voice_ab", "radio_cast")
ROLES = {"news": ("NEWS_CROWN_14", "[radio news anchor, fast, deadpan]", "Diamond Station: news"),
         "ad": ("AD_CROWN_1", "[radio advert, hugely excited, loud]", "Diamond Station: adverts"),
         "rich": ("NEWS_PALACE_2", "[smooth, elegant radio host, unhurried]", "Rich FM")}
VOICES = {
    "en": {"adam": ("pNInz6obpgDQGcFmaJgB", "man, firm"), "chris": ("iP95p4xoKVk53GoZ742B", "man, charming"), "will": ("bIHbv24MWmeRgasZH58o", "man, young, relaxed"),
           "bella": ("hpp4J3VqNfWAUOO0d1Us", "woman, bright (the trailer's narrator)"), "river": ("SAz9YHcvj6GT2YYXdXww", "neutral, calm")},
    "uk": {"nekrasov": ("9Sj8ugvpK1DmcAXyvi3a", "man, clear (the news on the TV at home)"), "ivo": ("zCW9T5OJ4bUQxldhLWUA", "man, young, calm"),
           "vev": ("ZwwNZP0QbNaQsoNgkPWr", "man, deep"), "torri": ("a30ekmfK56EKHR341YaO", "woman, young, bright"),
           "daryna": ("VRgXeW5yzeo9Vlv0JZ1A", "woman, adverts (the trailer's narrator, a Streamer)")},
    "ru": {"nikolay": ("3EuKHIEZbSzrHGNmdYsx", "man, confident (the news on the TV at home)"), "ivan": ("DhwIuljOm695yhWY4OpF", "man, adverts, warm"),
           "alina": ("dVRDrbP5ULGXB94se4KZ", "woman, young, crisp"), "larisa": ("AB9XsbSA4eLG12t2myjN", "woman, young, upbeat"),
           "nadia": ("gedzfqL7OGdPbwm0ynTP", "woman, young, crisp")}}
LANG_TAG = {"en": "[native English speaker] ", "uk": "[native Ukrainian speaker] ", "ru": ""}
with open(os.path.join(ROOT, "i18n", "strings.csv"), encoding="utf-8", newline="") as f:
    TEXT = {r[0]: dict(zip(("en", "uk", "ru"), r[1:4])) for r in csv.reader(f) if len(r) > 3}


def spoken(text, lang):
    """The spoken spellings of tools/voice_stress.txt ("+" = stress, only where the language is forced with "!")."""
    for row in open(os.path.join(ROOT, "tools", "voice_stress.txt"), encoding="utf-8"):
        p = [x.strip() for x in row.split("|")]
        if row.startswith("#") or len(p) != 3 or p[0].rstrip("!") not in (lang, "*"):
            continue
        say = p[2].replace("+", "\u0301" if p[0].endswith("!") else "")
        text = re.sub(r"(?<!\w)%s(?!\w)" % re.escape(p[1]), lambda m: say, text)
    return text


def said(lang, role):
    key, act, _ = ROLES[role]
    return LANG_TAG[lang] + act + " " + spoken(TEXT[key][lang], lang)


def make(job):
    lang, name, role = job
    path = os.path.join(OUT, lang, "%s_%s.mp3" % (name, role))
    if os.path.exists(path):
        return "kept " + path
    os.makedirs(os.path.dirname(path), exist_ok=True)

    def take(file, after):
        body = {"text": said(lang, role) + after, "model_id": "eleven_v3", "language_code": lang, "voice_settings": {"stability": 0.5, "similarity_boost": 0.8}}
        req = urllib.request.Request("https://api.elevenlabs.io/v1/text-to-speech/%s?output_format=mp3_44100_128" % VOICES[lang][name][0],
                                     data=json.dumps(body).encode(), headers={"xi-api-key": os.environ["ELEVENLABS_API_KEY"], "Content-Type": "application/json"})
        try:
            data = urllib.request.urlopen(req, timeout=90).read()
        except urllib.error.HTTPError as e:
            raise SystemExit("%s: %d %s" % (job, e.code, e.read()[:300]))
        with open(file, "wb") as f:
            f.write(data)

    return "%s quiet %.2f s" % (job, clean_end.best(take, path, 1))   # (one try: enough to judge a voice, retries eat the credits; owner had 13k, 2026-12-30)


def level(path):
    """An even loudness for the page (a copy: the take stays as made), so the louder voice doesn't win."""
    import subprocess
    out = path.replace("radio_cast", "radio_cast_even")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", path, "-af", "loudnorm=I=-18:TP=-1.5:LRA=11", "-ar", "44100", "-b:a", "128k", out], check=True)


def page():
    with ThreadPoolExecutor(4) as pool:
        list(pool.map(level, [os.path.join(OUT, l, "%s_%s.mp3" % (n, r)) for l in VOICES for n in VOICES[l] for r in ROLES]))
    body = ""
    for lang, title in (("en", "English"), ("uk", "Ukrainian"), ("ru", "Russian")):
        body += "<h2>%s</h2>" % title
        for role, (key, _, what) in ROLES.items():
            body += '<section><h3>%s</h3><p>%s</p>' % (what, html.escape(TEXT[key][lang]))
            for name, (_, about) in VOICES[lang].items():
                body += ('<div><label><input type="radio" name="{l}_{r}" value="{n}"> <b>{t}</b> <i>{a}</i></label><audio controls preload="none" src="voice_ab/radio_cast_even/{l}/{n}_{r}.mp3"></audio></div>'
                         .format(l=lang, r=role, n=name, t=name.capitalize(), a=about))
            body += '<div><label><input type="radio" name="{0}_{1}" value="none"> nobody fits</label></div><textarea data-c="{0}_{1}" placeholder="Comment"></textarea></section>'.format(lang, role)
    doc = """<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Radio casting</title><style>
body{background:#14161c;color:#e4e6ea;font:17px/1.45 system-ui,sans-serif;max-width:820px;margin:0 auto;padding:16px 16px 90px}section{background:#1b1f29;border-radius:10px;padding:12px;margin:12px 0}
h2{color:#ffd24a}h3{margin:0}p{color:#a3a9b5}i{color:#a3a9b5;font-size:14px}audio{width:100%;height:38px;margin:4px 0 12px}input{width:20px;height:20px;vertical-align:middle}
textarea{width:100%;box-sizing:border-box;background:#0e1016;color:inherit;border:1px solid #394154;border-radius:6px;padding:8px;font:inherit}
#bar{position:fixed;left:0;right:0;bottom:0;background:#0b0d12;padding:12px;text-align:center}button{background:#ffd24a;border:0;border-radius:8px;padding:12px 20px;font:600 17px system-ui}</style>
<h1>Who is on the radio?</h1><p>One voice per box; the same voice may take several. These are trials: some endings are cut a little short, the real takes will be checked for that.</p>BODY<div id="bar"><button id="c">Copy my picks</button></div><script>
const K='radio_cast:',R=[...document.querySelectorAll('input')],T=[...document.querySelectorAll('textarea')],A=[...document.querySelectorAll('audio')];
R.forEach(r=>{r.checked=localStorage[K+r.name]===r.value;r.onchange=()=>localStorage[K+r.name]=r.value});T.forEach(t=>{t.value=localStorage[K+'c'+t.dataset.c]||'';t.oninput=()=>localStorage[K+'c'+t.dataset.c]=t.value});
A.forEach(a=>a.onplay=()=>A.forEach(b=>b!==a&&b.pause()));
document.getElementById('c').onclick=e=>{const x=document.createElement('textarea');x.value=T.map(t=>{const r=R.find(r=>r.name===t.dataset.c&&r.checked);return t.dataset.c+' = '+(r?r.value:'?')+(t.value.trim()?'  # '+t.value.trim():'')}).join('\\n');
document.body.append(x);x.select();document.execCommand('copy');x.remove();e.target.textContent='Copied'}</script>"""
    out = os.path.join(ROOT, "export", "radio_cast.html")
    open(out, "w", encoding="utf-8", newline="\n").write(doc.replace("BODY", body))
    print(out)


if __name__ == "__main__":
    jobs = [(l, n, r) for l in VOICES for n in VOICES[l] for r in ROLES]
    if "--page" in sys.argv:
        page()
    elif "--dry" in sys.argv:
        for l in VOICES:
            for r in ROLES:
                print(l, r, said(l, r))
        print(len(jobs), "takes,", sum(len(said(l, r)) for l, _, r in jobs), "characters, one try each")
    else:
        with ThreadPoolExecutor(3) as pool:
            for r in pool.map(make, jobs):
                print(r)
