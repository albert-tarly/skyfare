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
from make_screenplay_page import ROOT, SCENES

VOICES = {"chris": "iP95p4xoKVk53GoZ742B", "eric": "cjVigY5qzO86Huf0OWal", "will": "bIHbv24MWmeRgasZH58o",
          "bella": "hpp4J3VqNfWAUOO0d1Us"}
TAG = "[native American English speaker] "
# How each line is said, in order: ever so cheerful; the bedtime line soft, still smiling.
ACT = ["[warm, cheerful]", "[inspiring, upbeat]", "[bright]", "[bubbly]", "[cheerful]", "[soft, soothing, smiling]", "[warm, cheerful]"]
OUT = os.path.join(ROOT, "export", "trailer", "narrator")


def lines():
    return [text for s in SCENES for who, text in s[5] if who == "NARRATOR"]


def make(job):
    voice, n, text = job
    path = os.path.join(OUT, voice, "nar_%d.mp3" % (n + 1))
    if os.path.exists(path):
        return "kept " + path
    body = {"text": TAG + ACT[n] + " " + text, "model_id": "eleven_v3", "language_code": "en",
            "voice_settings": {"stability": 0.5, "similarity_boost": 0.8}}
    req = urllib.request.Request("https://api.elevenlabs.io/v1/text-to-speech/%s?output_format=mp3_44100_128" % VOICES[voice],
                                 data=json.dumps(body).encode(), headers={"xi-api-key": os.environ["ELEVENLABS_API_KEY"], "Content-Type": "application/json"})
    try:
        data = urllib.request.urlopen(req, timeout=90).read()
    except urllib.error.HTTPError as e:
        raise SystemExit("%s line %d: %d %s" % (voice, n + 1, e.code, e.read()[:300]))
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(data)
    return "%s %d  %s" % (voice, n + 1, text)


if __name__ == "__main__":
    assert len(ACT) == len(lines()), len(lines())
    jobs = [(v, n, t) for v in (sys.argv[1:] or VOICES) for n, t in enumerate(lines())]
    with ThreadPoolExecutor(3) as pool:
        for r in pool.map(make, jobs):
            print(r)
