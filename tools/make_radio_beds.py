"""News music for the radio (owner's idea, 2026-12-30): a short opening hit, then a quiet bed under the announcer (scripts/radio_host.gd).
  python tools/make_radio_beds.py [name ...]     -> export/radio_beds/<name>.mp3, levelled to -18 LUFS (existing ones are kept)
The one the owner picks per station -> assets/audio/music/bed_crown.mp3 / bed_palace.mp3. Licence: see make_trailer_music.py. Key: ELEVENLABS_API_KEY."""
import json, os, subprocess, sys, urllib.error, urllib.request
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "export", "radio_beds")
FORM = ("Instrumental radio news bulletin theme. The first two seconds: a bold, catchy opening fanfare hit. Then at once a steady, simple, repetitive background bed "
        "that leaves room for a news announcer speaking over it: no lead melody, no drops, no breaks, the same energy to the very end. No vocals. ")
STYLES = {
    "crown_1": "Style: urgent neon synthwave news theme, ticking sixteenth-note pulse, punchy synth brass stabs, tight electronic drums, 124 BPM.",
    "crown_2": "Style: tabloid city radio news, breakbeat drums, distorted bass pulse, teletype-like clicking percussion, alarm-like synth stabs, 130 BPM.",
    "crown_3": "Style: over-dramatic retro television news, brass and timpani fanfare, staccato strings ostinato, snare, slightly tongue in cheek, 120 BPM.",
    "palace_1": "Style: elegant and expensive, plucked harp and pizzicato strings, soft vibraphone chime opening, light upright bass, 90 BPM, polite and calm.",
    "palace_2": "Style: smooth lounge jazz, grand piano flourish opening, brushed drums, walking upright bass, warm Rhodes chords, 95 BPM, relaxed and wealthy.",
}


def make(name):
    path = os.path.join(OUT, name + ".mp3")
    if os.path.exists(path):
        return "kept " + path
    body = {"prompt": FORM + STYLES[name], "music_length_ms": 40000, "model_id": "music_v2_5", "force_instrumental": True}
    req = urllib.request.Request("https://api.elevenlabs.io/v1/music?output_format=mp3_44100_192", data=json.dumps(body).encode(),
                                 headers={"xi-api-key": os.environ["ELEVENLABS_API_KEY"], "Content-Type": "application/json"})
    try:
        r = urllib.request.urlopen(req, timeout=400)
        data = r.read()
    except urllib.error.HTTPError as e:
        raise SystemExit("%s: %d %s" % (name, e.code, e.read()[:400]))
    os.makedirs(OUT, exist_ok=True)
    with open(path + ".raw.mp3", "wb") as f:
        f.write(data)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", path + ".raw.mp3", "-af", "loudnorm=I=-18:TP=-1.5:LRA=11", "-ar", "44100", "-b:a", "192k", path], check=True)
    return "%s %d KB, cost header: %s" % (name, len(data) // 1024, {k: v for k, v in r.headers.items() if "cost" in k.lower() or "credit" in k.lower()})


if __name__ == "__main__":
    with ThreadPoolExecutor(2) as pool:
        for r in pool.map(make, sys.argv[1:] or STYLES):
            print(r, flush=True)
