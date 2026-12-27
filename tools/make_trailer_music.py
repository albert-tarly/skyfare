"""Music candidates for the 0.7.2 trailer (Eleven Music, instrumental) -> export/trailer/music/<name>.mp3

  python tools/make_trailer_music.py [name ...]      (existing files are kept; key: ELEVENLABS_API_KEY)
Licence (checked 2026-12-27, elevenlabs.io/music-terms): the owner's personal Pro plan covers online commercial use for an indie
game; not film, TV, radio, nor a game past the "Indie Game" revenue limits. No credit needed; the store page declares AI content.
"""
import json
import os
import sys
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "export", "trailer", "music")
ARC = ("Instrumental score for a three minute cinematic video game trailer about one exhausting sixteen-hour shift of a flying taxi "
       "driver in a neon megacity. Follow this arc: 0:00 almost silent, a single soft pulse. 0:10 the groove starts, confident. "
       "0:45 bright and open. 1:00 a short tender breakdown, one held note. 1:15 the groove returns, faster and more pressing. "
       "1:45 sparse, tired, late-night. 2:05 the loudest part, a relentless high-speed chase. 2:30 sudden stop, only a low heartbeat. "
       "2:40 warm, quiet, homely chords. 3:05 one big final hit and a ringing tail. No vocals. ")
STYLES = {
    "synthwave": "Style: dark modern synthwave, analog bass arpeggios, gated drums, neon lead synth, 110 BPM.",
    "noir_jazz": "Style: noir jazz meets electronic beats, brushed drums, upright bass, muted trumpet, smoky Rhodes piano, 105 BPM, wry and world-weary.",
    "orchestral": "Style: hybrid orchestral trailer music, low strings ostinato, big percussion, brass swells and synth bass, 120 BPM.",
    "breakbeat": "Style: gritty industrial breakbeat, distorted bass, clattering metallic percussion, eerie pads, 128 BPM.",
}


def make(name):
    path = os.path.join(OUT, name + ".mp3")
    if os.path.exists(path):
        return "kept " + path
    body = {"prompt": ARC + STYLES[name], "music_length_ms": 192000, "model_id": "music_v2_5", "force_instrumental": True}
    req = urllib.request.Request("https://api.elevenlabs.io/v1/music?output_format=mp3_48000_192", data=json.dumps(body).encode(),
                                 headers={"xi-api-key": os.environ["ELEVENLABS_API_KEY"], "Content-Type": "application/json"})
    try:
        data = urllib.request.urlopen(req, timeout=600).read()
    except urllib.error.HTTPError as e:
        raise SystemExit("%s: %d %s" % (name, e.code, e.read()[:400]))
    os.makedirs(OUT, exist_ok=True)
    with open(path, "wb") as f:
        f.write(data)
    return "%s  %d KB" % (path, len(data) // 1024)


if __name__ == "__main__":
    with ThreadPoolExecutor(2) as pool:
        for r in pool.map(make, sys.argv[1:] or STYLES):
            print(r, flush=True)
