"""Photos of every line gesture and idle of one passenger type, male and female body (ActingDemo --acting-tour).

python tools/acting_tour.py ELDER [--models 0,6]   -> export/acting/poses_<type>.html (+ poses_<type>/ photos)

Each ACTS stance and IDLES entry (at half its length) is held 2.4 s and shot from two cameras (straight on,
profile). ~3 min. The page: one row per pose with the line it belongs to, a comment box, Copy ->
"<pose>: comment" lines for the chat. `--only A,B` = only poses whose name contains one of these.
"""
import csv, html, json, os, re, subprocess, sys, time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GODOT = Path(os.environ["LOCALAPPDATA"]) / "Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64_console.exe"


def opt(name, default=""):
    return sys.argv[sys.argv.index(name) + 1] if name in sys.argv else default


kind = sys.argv[1].upper()
models = opt("--models", "-1,-1").split(",")
only = opt("--only")
hand = opt("--hand")   # L or R: close photos of that hand from four sides instead (grips) -> poses_<type>_<hand>
out = ROOT / "export/acting" / f"poses_{kind.lower()}{'_' + hand if hand else ''}"
tmp = Path(os.environ["TEMP"]) / "skyfare_tour"
out.mkdir(parents=True, exist_ok=True)

runs = []
for sex, model in zip("mf", models):
    d = tmp / sex
    d.mkdir(parents=True, exist_ok=True)
    for f in d.glob("f*.png"):
        f.unlink()
    log = open(tmp / f"{sex}.log", "w", encoding="utf-8")
    runs.append((sex, d, log, subprocess.Popen(
        [str(GODOT), "--path", str(ROOT), "--write-movie", str(d / "f.png"), "--fixed-fps", "10", "--quit-after", "4000", "--",
         "--new-game", "--auto-traits", "--test-fare", f"--pax-acting={kind}", f"--acting-tour={only}", "--lang=en", *([f"--acting-tour-hand={hand}"] if hand else []),
         f"--pax-sex={sex}", f"--pax-model={model}"], stdout=log, stderr=subprocess.STDOUT)))
    time.sleep(4)

poses = []   # names in order
shots = {}   # name -> {"m_12": file, ...}
for sex, d, log, p in runs:
    p.wait()
    log.close()
    text = (tmp / f"{sex}.log").read_text(encoding="utf-8", errors="replace")
    for line in text.splitlines():
        if "SCRIPT ERROR" in line or line.startswith("[acting]"):
            print(sex, line)
        m = re.match(r"\[tour\] (\d+) (\d+) (.*)", line)
        if not m:
            continue
        frame, shot, name = int(m[1]), m[2], m[3].strip()
        src = d / f"f{frame:08d}.png"
        jpg = out / f"{re.sub(r'[^A-Za-z0-9]+', '_', name)}_{sex}_{shot}.jpg"
        if not src.exists():
            continue
        # the passenger's part of the frame, without the HUD's right column
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", str(src), "-vf", "crop=900:780:330:120,scale=450:-1", "-q:v", "3", str(jpg)])
        if name not in shots:
            poses.append(name)
            shots[name] = {}
        shots[name][f"{sex}_{shot}"] = f"{out.name}/{jpg.name}?{int(time.time())}"

lines = {}
for row in csv.reader(open(ROOT / "i18n/strings.csv", encoding="utf-8-sig")):
    if row and row[0].startswith(f"PAX_{kind}_"):
        key = row[0][len(f"PAX_{kind}_"):]
        lines.setdefault(re.sub(r"_(TO_M|TO_F)$", "", key), row[1].split("|")[0])

cards = []
for name in poses:
    key = name.split(" ")[0]
    quote = lines.get(key, lines.get(key + "_1", ""))
    imgs = "".join(f'<img loading="lazy" src="{shots[name][k]}" alt="{k}">' for k in sorted(shots[name], key=lambda k: (k[0] != "m", k)))
    cards.append(f'<section><h2>{html.escape(name)}</h2><p>{html.escape(quote)}</p><div>{imgs}</div>'
                 f'<input data-k="{html.escape(name)}" placeholder="what to change (empty = fine)"></section>')

page = f"""<!doctype html><meta charset="utf-8"><title>{kind} poses</title>
<style>body{{background:#14151a;color:#e8e8ea;font:15px/1.5 system-ui,sans-serif;margin:0 auto;max-width:1840px;padding:16px 16px 90px}}
h1{{font-size:22px}}h2{{font-size:17px;margin:26px 0 0}}p{{margin:2px 0 8px;color:#b5b6bd}}section div{{display:grid;grid-template-columns:repeat(4,1fr);gap:6px}}
img{{width:100%;border-radius:4px}}input{{width:100%;box-sizing:border-box;margin-top:6px;padding:9px;background:#22242c;color:#fff;border:1px solid #444;border-radius:5px;font:inherit}}
input.on{{border-color:#ffd23f}}footer{{position:fixed;inset:auto 0 0 0;background:#1d1f27;padding:12px 16px}}button{{font:inherit;padding:8px 20px;background:#ffd23f;border:0;border-radius:5px}}
@media(max-width:900px){{section div{{grid-template-columns:repeat(2,1fr)}}}}</style>
<h1>{kind}: every gesture, man (left two) and woman (right two)</h1>
<p>Each pose is held still here; in the game the hands move between them. Write what to change, then Copy and paste it in the chat.</p>
{"".join(cards)}
<footer><button id="c">Copy comments</button> <span id="s"></span></footer>
<script>const K={json.dumps("poses_" + kind)};const I=[...document.querySelectorAll('input')];let v={{}};try{{v=JSON.parse(localStorage[K]||'{{}}')}}catch(e){{}}
I.forEach(i=>{{i.value=v[i.dataset.k]||'';i.className=i.value?'on':'';i.oninput=()=>{{v[i.dataset.k]=i.value;i.className=i.value?'on':'';try{{localStorage[K]=JSON.stringify(v)}}catch(e){{}}}}}});
document.getElementById('c').onclick=async()=>{{const t=I.filter(i=>i.value.trim()).map(i=>i.dataset.k+': '+i.value.trim()).join('\\n')||'all poses fine';
try{{await navigator.clipboard.writeText(t)}}catch(e){{const a=document.createElement('textarea');a.value=t;document.body.append(a);a.select();document.execCommand('copy');a.remove()}}
document.getElementById('s').textContent='Copied'}};</script>"""
(ROOT / "export/acting" / f"{out.name}.html").write_text(page, encoding="utf-8")
print(len(poses), "poses ->", f"export/acting/{out.name}.html")
(out / "order.txt").write_text("\n".join(poses), encoding="utf-8")
