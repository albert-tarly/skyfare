"""Narrator takes for the 0.7.2 trailer (ElevenLabs, English): Farewell's cheerful company voice.

  python tools/make_trailer_voice.py [voice ...]     every NARRATOR line of tools/make_screenplay_page.py by each
                                                     candidate voice -> export/trailer/narrator/<voice>/nar_<n>.mp3
Existing takes are kept (delete one to redo it). Key: ELEVENLABS_API_KEY. Stops at the first permission error.
"""
import json
import os
import sys
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import clean_end
from make_screenplay_page import ROOT, SCENES

VOICES = {"chris": "iP95p4xoKVk53GoZ742B", "eric": "cjVigY5qzO86Huf0OWal", "will": "bIHbv24MWmeRgasZH58o",
          "bella": "hpp4J3VqNfWAUOO0d1Us"}
TAG = "[native American English speaker] "
# How each line is said, in order: ever so cheerful; the bedtime line soft, still smiling.
ACT = ["[warm, cheerful]", "[inspiring, upbeat]", "[bright]", "[bubbly]", "[cheerful]", "[soft, soothing, smiling]", "[warm, cheerful]"]
OUT = os.path.join(ROOT, "export", "trailer", "narrator")
# Ukrainian and Russian (2026-12-29): folders <lang>_<voice>. Native voices already in the account for the game (tools/pax_voices.txt).
SAID = {"uk": ["Доброго ранку, водію! Вітаємо у Farewell.", "Шістсот поверхів можливостей. А ви? Ви самі собі начальник.",
               "Знайомтеся з неймовірними людьми.", "Кожен пасажир — новий друг!", "І не забувайте: усміхайтеся!",
               "Солодких снів, водію. Ви незамінні!", "Доброго ранку, водію!"],
        "ru": ["Доброе утро, водитель! Добро пожаловать в Farewell.", "Шестьсот этажей возможностей. А вы? Вы сами себе начальник.",
               "Знакомьтесь с удивительными людьми.", "Каждый пассажир — новый друг!", "И не забывайте: улыбайтесь!",
               "Сладких снов, водитель. Вы незаменимы!", "Доброе утро, водитель!"]}
SOUND = {"uk": [("Farewell", "Фервел"), ("водію", "водІю")], "ru": [("Farewell", "Фэрвел")]}   # (Farewell as in tools/voice_stress.txt)
VOICES.update({"uk_daryna": "Skyfare pax_streamer_f uk", "ru_viktoriia": "Skyfare pax_streamer_f ru",
               "uk_bella": VOICES["bella"], "ru_bella": VOICES["bella"]})
LANG_TAG = {"en": TAG, "uk": "[native Ukrainian speaker] ", "ru": ""}
KEY = {"xi-api-key": os.environ.get("ELEVENLABS_API_KEY", "")}


def account(name):
    """The id of a voice in the account by its name."""
    r = urllib.request.urlopen(urllib.request.Request("https://api.elevenlabs.io/v1/voices", headers=KEY), timeout=60)
    found = [v["voice_id"] for v in json.load(r)["voices"] if v["name"].lower() == name.lower()]
    if not found:
        raise SystemExit("not in the account: " + name)
    return found[0]


def spoken(text, lang):
    for a, b in SOUND.get(lang, []):
        text = text.replace(a, b)
    return text


def lines(lang="en"):
    if lang != "en":
        return SAID[lang]
    return [text for s in SCENES for who, text in s[5] if who == "NARRATOR"]


def make(job):
    voice, n, text = job[:3]
    act = job[3] if len(job) > 3 else ACT[n]
    path = os.path.join(OUT, voice, "nar_%d.mp3" % (n + 1))
    if os.path.exists(path):
        return "kept " + path
    os.makedirs(os.path.dirname(path), exist_ok=True)
    lang = voice[:2] if voice[2:3] == "_" else "en"

    def take(file, after):
        body = {"text": LANG_TAG[lang] + act + " " + spoken(text, lang) + after, "model_id": "eleven_v3", "language_code": lang,
                "voice_settings": {"stability": 0.5, "similarity_boost": 0.8}}
        req = urllib.request.Request("https://api.elevenlabs.io/v1/text-to-speech/%s?output_format=mp3_44100_128" % VOICES[voice],
                                     data=json.dumps(body).encode(), headers={**KEY, "Content-Type": "application/json"})
        try:
            data = urllib.request.urlopen(req, timeout=90).read()
        except urllib.error.HTTPError as e:
            raise SystemExit("%s line %d: %d %s" % (voice, n + 1, e.code, e.read()[:300]))
        with open(file, "wb") as f:
            f.write(data)

    return "%s %d  quiet %.2f s  %s" % (voice, n + 1, clean_end.best(take, path), text)


if __name__ == "__main__":
    assert len(ACT) == len(lines()), len(lines())
    jobs = [(v, n, t) for v in (sys.argv[1:] or ["bella"]) for n, t in enumerate(lines(v[:2] if v[2:3] == "_" else "en"))]
    for v in {j[0] for j in jobs}:
        if VOICES[v].startswith("Skyfare"):
            VOICES[v] = account(VOICES[v])
    with ThreadPoolExecutor(3) as pool:
        for r in pool.map(make, jobs):
            print(r)
