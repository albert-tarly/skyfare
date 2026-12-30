"""Radio cuts of the four trailer tracks (they stop dead for a trailer's sake) and the page to hear them on.
  python tools/make_radio_cuts.py   -> export/radio_cuts/<name>.mp3, export/radio_cuts.html
CUTS = pieces to keep (seconds in the original, joined on the bar; found by measuring the beat), then the fade at the end.
The page: before / after, a button to each join, the owner's verdict -> Copy. Into the game only after their yes (all four passed 2026-12-30: copies in
assets/audio/music; after a change here, a new yes and a new copy)."""
import html, json, os, subprocess
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC, OUT = os.path.join(ROOT, "export", "trailer", "music"), os.path.join(ROOT, "export", "radio_cuts")
LUFS = -16
EARLY, X = 0.012, 0.024      # a join sits this much before the beat; crossfade
CUTS = {
    "synthwave": ("Dark synthwave", "Diamond Station 1", [(8.75, 69.85), (78.57, 160.3)], 2.0, 0.8,
                  "The slow quiet start is shorter, the dead stop in the middle is gone, it ends on its last hit."),
    "breakbeat": ("Gritty breakbeat", "Diamond Station 2", [(0, 187)], 5.0, 0,
                  "It never stops, so only the long empty tail is shorter."),
    "noir_jazz": ("Noir jazz", "Rich FM", [(0, 66.31), (75.45, 191)], 1.5, 0,
                  "The nine seconds of fading to silence in the middle are gone. The loud chase is held back a little."),
    "orchestral": ("Orchestral", "Rich FM", [(12.05, 64.05), (80.05, 112.05), (128.05, 161.5)], 3.0, 1.2,
                   "The near-silent start, both long silences and the quiet half minute at the end are gone."),
}
EXTRA = {"noir_jazz": "acompressor=threshold=-15dB:ratio=2.5:attack=30:release=400,"}


def make(name):
    title, place, parts, out_fade, in_fade, note = CUTS[name]
    src, dst = os.path.join(SRC, name + ".mp3"), os.path.join(OUT, name + ".mp3")
    g, joins, length = "", [], 0.0
    for i, (a, b) in enumerate(parts):
        a0 = max(0, a - EARLY)
        b0 = b - EARLY + (X if i < len(parts) - 1 else 0)
        g += f"[0:a]atrim={a0:.3f}:{b0:.3f},asetpts=PTS-STARTPTS[p{i}];"
        length += b - a
        joins.append(length)
    last = "p0"
    for i in range(1, len(parts)):
        g += f"[{last}][p{i}]acrossfade=d={X}:c1=qsin:c2=qsin[j{i}];"
        last = f"j{i}"
    tail = EXTRA.get(name, "") + (f"afade=t=in:d={in_fade}," if in_fade else "") + f"afade=t=out:st={length - out_fade:.2f}:d={out_fade}"
    wav = dst[:-4] + ".wav"
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", src, "-filter_complex", g + f"[{last}]{tail}[o]", "-map", "[o]", wav], check=True)
    r = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-i", wav, "-af", "ebur128", "-f", "null", "-"], capture_output=True, text=True).stderr
    level = float(r.split("I:")[-1].split("LUFS")[0])
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", wav, "-af", f"volume={LUFS - level:.2f}dB,alimiter=limit=0.89:level=0", "-ar", "44100", "-b:a", "160k", dst], check=True)
    os.remove(wav)
    print(f"{name}: {length:.1f} s, was {level:.1f} LUFS, joins {[round(j, 1) for j in joins[:-1]]}")
    return name, title, place, note, joins[:-1], [p[1] for p in parts[:-1]]


NOISES = {   # plain white noise (owner, 2026-12-30: a brown one was too dull), at a zone's edge and under the scanner
    "noise_fm": ["-f", "lavfi", "-i", "anoisesrc=c=white:r=44100:d=24:a=0.36", "-af", "highpass=f=120:p=1,lowpass=f=15000:p=1"],
}


def extras():
    """Secrets in the Smog (owner's pick, no cut needed) at the same loudness, and the noises."""
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", os.path.join(ROOT, "export", "music", "secrets_in_the_smog.mp3"),
                    "-af", "volume=-0.7dB", "-ar", "44100", "-b:a", "160k", os.path.join(OUT, "secrets_in_the_smog.mp3")], check=True)
    for name, args in NOISES.items():
        subprocess.run(["ffmpeg", "-v", "error", "-y", *args, "-c:a", "libvorbis", "-q:a", "6", os.path.join(OUT, name + ".ogg")], check=True)


PAGE = """<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Radio cuts</title>
<style>body{margin:0 auto;max-width:760px;padding:16px 16px 110px;background:#12141a;color:#e8eaf0;font:17px/1.45 system-ui,sans-serif}
section{background:#1b1f29;border-radius:10px;padding:14px;margin:14px 0}h2{margin:0;font-size:20px}small{color:#ffd24a;font-weight:400;margin-left:8px}p{margin:6px 0 10px}
label{display:block;margin-top:10px}audio{display:block;width:100%;margin-top:4px}.old{color:#8f98aa}
button{background:#2a3040;color:inherit;border:1px solid #394154;border-radius:8px;padding:9px 12px;margin:8px 8px 0 0;font:inherit}button.on{background:#ffd24a;color:#111}
input{width:100%;box-sizing:border-box;margin-top:10px;padding:9px;background:#0e1016;color:inherit;border:1px solid #394154;border-radius:6px;font:inherit}
footer{position:fixed;bottom:0;left:0;right:0;background:#0b0d12;border-top:1px solid #394154;padding:6px 16px 14px;text-align:center}#c{background:#ffd24a;color:#111;font-weight:600}</style>
<h1>Radio cuts of the trailer music</h1><p>All four are levelled to the same loudness. The joins sit on the beat: listen whether the rhythm carries on.</p>BODY
<footer><button id="c">Copy my verdict</button></footer>
<script>const S=[...document.querySelectorAll('section')],K='radio_cuts:';
document.querySelectorAll('audio').forEach(a=>a.onplay=()=>document.querySelectorAll('audio').forEach(b=>b!==a&&b.pause()));
document.querySelectorAll('[data-t]').forEach(b=>b.onclick=()=>{const a=document.getElementById(b.dataset.a);const go=()=>{a.currentTime=+b.dataset.t;a.play()};if(a.readyState>0)go();else{a.onloadedmetadata=go;a.load()}});
S.forEach(s=>{const n=K+s.dataset.n,B=[...s.querySelectorAll('[data-v]')],I=s.querySelector('input');const show=()=>B.forEach(b=>b.classList.toggle('on',b.dataset.v===localStorage[n]));
B.forEach(b=>b.onclick=()=>{localStorage[n]=b.dataset.v;show()});I.value=localStorage[n+'#']||'';I.oninput=()=>localStorage[n+'#']=I.value;show()});
document.getElementById('c').onclick=e=>{const t=document.createElement('textarea');t.value=S.map(s=>{const n=K+s.dataset.n;return s.dataset.n+' = '+(localStorage[n]||'?')+(localStorage[n+'#']?'  # '+localStorage[n+'#']:'')}).join('\\n');
document.body.append(t);t.select();document.execCommand('copy');t.remove();e.target.textContent='Copied';setTimeout(()=>e.target.textContent='Copy my verdict',1500)}</script></html>"""


def main():
    os.makedirs(OUT, exist_ok=True)
    extras()
    with ThreadPoolExecutor(4) as ex:
        rows = list(ex.map(make, CUTS))
    body = ""
    for name, title, place, note, joins, was in rows:
        jump = "".join(f'<button data-a="{name}_c" data-t="{j - 6:.1f}">Hear join {i + 1} (6 s before)</button>' for i, j in enumerate(joins))
        body += (f'<section data-n="{name}"><h2>{title} <small>{place}</small></h2><p>{html.escape(note)}</p>'
                 f'<label>Radio cut<audio id="{name}_c" controls preload="none" src="radio_cuts/{name}.mp3"></audio></label><div>{jump}</div>'
                 f'<label class="old">Trailer version<audio controls preload="none" src="trailer/music/{name}.mp3"></audio></label>'
                 '<div class="v"><button data-v="ok">Good, use it</button><button data-v="join stumbles">Join stumbles</button>'
                 '<button data-v="too short">Too short</button><button data-v="too loud">Too loud</button><button data-v="keep the original">Keep the original</button></div>'
                 '<input placeholder="Comment"></section>')
    page = PAGE
    open(os.path.join(ROOT, "export", "radio_cuts.html"), "w", encoding="utf-8", newline="\n").write(page.replace("BODY", body))


if __name__ == "__main__":
    main()
