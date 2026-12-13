"""Prop picker page for the passenger acting work (docs/passenger_acting_plan.md).

Candidates: export/prop_candidates/<cat>__<poly.pizza id>.glb + list.json (name, author, licence, url),
photos and stats from tools/render_props.gd. Writes export/prop_picker.html: per prop one pick (or
"build it in code"), a comment, picks kept in localStorage, Copy -> `cat = pick  # comment` lines.

    python tools/make_prop_picker.py
"""
import html
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DIR = os.path.join(ROOT, "export", "prop_candidates")
OUT = os.path.join(ROOT, "export", "prop_picker.html")

CATS = [  # id, title, who uses it, real size in the game
    ("briefcase", "Briefcase", "Exec (in one hand on the stairs, then on the bench beside them)", "~45 x 33 x 10 cm"),
    ("coffee_cup", "Takeaway coffee cup", "Exec (other hand; sips, holds it up on a bump)", "~9 cm wide, 13 cm tall, lid"),
    ("duffel", "Dark sports duffel bag", "Shady (carried, then on the bench under their hand)", "~60 x 30 x 30 cm, recoloured dark"),
    ("toolbox", "Toolbox", "Worker (carried, then on the bench under their hand)", "~45 x 22 x 22 cm"),
    ("walking_stick", "Walking stick", "Elder (stairs, then between the knees, both hands on top)", "~90 cm"),
    ("camera", "Compact camera", "Tourist (to the eye, click + flash)", "~11 x 7 x 4 cm"),
    ("backpack", "Small backpack", "Tourist (on the bench beside them)", "~40 x 30 x 15 cm"),
    ("handbag", "Handbag / clutch", "VIP (crook of the arm, then on the lap), Couple woman (shoulder bag)", "~28 x 20 x 10 cm"),
    ("sunglasses", "Sunglasses", "Shady (always on), recoloured dark lenses", "head size"),
    ("selfie_stick", "Selfie stick", "Streamer (phone + small ring light on top)", "~60 cm out"),
    ("phone", "Smartphone", "VIP, Partier, Couple, Streamer (today's phone is a plain box with a glowing screen)", "~7 x 15 cm"),
]
CODE_ONLY = [
    ("Bluetooth earpiece", "Exec: a tiny dark bud with a blue light that blinks now and then"),
    ("Temple light", "Android: a small ring light at the temple (blue / amber / red)"),
    ("Glow necklace", "Partier: a glowing party necklace (and bracelet)"),
    ("Sick bag", "Partier: paper bag from the seat pocket (TALK1)"),
    ("Hood", "Shady: hood up; the man's hoodie model has one, the woman's model gets one made for her"),
    ("Cash", "Paying riders: a banknote / a roll / a crumpled handful"),
]


def main() -> None:
    items = json.load(open(os.path.join(DIR, "list.json"), encoding="utf-8"))
    stats_path = os.path.join(DIR, "stats.json")
    stats = json.load(open(stats_path, encoding="utf-8")) if os.path.exists(stats_path) else {}
    parts = []
    for cat, title, who, size in CATS:
        cards = []
        for it in [i for i in items if i["cat"] == cat]:
            st = stats.get(it["file"], {})
            lic = "CC0 (free, no credit needed)" if it["lic"] == "CC0" else "CC-BY (free, credit in the game's credits)"
            cards.append(
                f'<label class="card"><input type="radio" name="{cat}" value="{it["file"]}">'
                f'<img src="prop_candidates/png/{it["file"]}.png" loading="lazy">'
                f'<b>{html.escape(it["name"])}</b><span>by {html.escape(it["author"])}</span>'
                f'<span class="lic {it["lic"]}">{lic}</span><span>{st.get("tris", "?")} triangles</span>'
                f'<a href="{it["url"]}" target="_blank">3D view</a></label>')
        cards.append(f'<label class="card code"><input type="radio" name="{cat}" value="code">'
                     f'<div class="ph">simple shapes<br>built in code</div><b>Build it in code</b>'
                     f'<span>plain, matches the cab; always fits</span></label>')
        parts.append(
            f'<section><h2>{title}</h2><p class="who">{html.escape(who)} &middot; in the game: {size}</p>'
            f'<div class="row">{"".join(cards)}</div>'
            f'<input class="cm" data-cat="{cat}" placeholder="comment (colour, size, what to change)"></section>')
    code = "".join(f"<li><b>{a}</b>: {b}</li>" for a, b in CODE_ONLY)
    page = f"""<!doctype html><meta charset="utf-8"><title>Skyfare: passenger props</title>
<style>
body{{font:15px system-ui;background:#15161a;color:#ddd;margin:24px;max-width:1500px}}
h1{{margin:0 0 6px}} h2{{margin:28px 0 2px;color:#ffd34d}} .who{{margin:0 0 10px;color:#9ab}}
.row{{display:flex;flex-wrap:wrap;gap:12px}}
.card{{width:210px;background:#22242b;border:2px solid #333;border-radius:8px;padding:8px;display:flex;flex-direction:column;gap:2px;cursor:pointer}}
.card:has(input:checked){{border-color:#ffd34d;background:#2e2b1e}}
.card img,.ph{{width:210px;height:210px;border-radius:4px}} .ph{{display:flex;align-items:center;justify-content:center;text-align:center;background:#2a2d36;color:#789}}
.card input{{display:none}} .card span{{font-size:12px;color:#aaa}} .card a{{font-size:12px;color:#7bd}}
.lic.CC0{{color:#7d7!important}} .lic.CC-BY{{color:#db7!important}}
.cm{{width:600px;margin-top:8px;padding:6px;background:#22242b;color:#ddd;border:1px solid #444}}
#bar{{position:sticky;top:0;background:#15161a;padding:8px 0;z-index:2}} button{{font-size:15px;padding:6px 14px}}
textarea{{width:700px;height:120px;background:#22242b;color:#ddd}}
</style>
<h1>Passenger props: pick one per prop</h1>
<p>Click a picture to pick it. Colours and size are adjusted in the game anyway (a bag can be made black, lenses dark),
so pick by shape. "3D view" opens the model on Poly Pizza to spin it. Then Copy and paste the lines into the chat.</p>
<div id="bar"><button onclick="copyOut()">Copy picks</button> <span id="n"></span></div>
{''.join(parts)}
<section><h2>Built in code (no model needed)</h2><ul>{code}</ul>
<input class="cm" data-cat="code_props" placeholder="comment on these"></section>
<p><textarea id="out" readonly></textarea></p>
<script>
const KEY='skyfare_prop_picks';
let st={{}};try{{st=JSON.parse(localStorage.getItem(KEY)||'{{}}');}}catch(e){{}}
function save(){{try{{localStorage.setItem(KEY,JSON.stringify(st));}}catch(e){{}}count();}}
function count(){{const cats=[...new Set([...document.querySelectorAll('input[type=radio]')].map(i=>i.name))];
 document.getElementById('n').textContent=cats.filter(c=>st[c]).length+' / '+cats.length+' picked';}}
document.querySelectorAll('input[type=radio]').forEach(i=>{{if(st[i.name]===i.value)i.checked=true;
 i.addEventListener('change',()=>{{st[i.name]=i.value;save();}});}});
document.querySelectorAll('.cm').forEach(i=>{{i.value=st['#'+i.dataset.cat]||'';
 i.addEventListener('input',()=>{{st['#'+i.dataset.cat]=i.value;save();}});}});
function copyOut(){{const lines=[];
 document.querySelectorAll('.cm').forEach(i=>{{const c=i.dataset.cat,p=st[c]||'',m=st['#'+c]||'';
  if(p||m)lines.push(c+' = '+(p||'-')+(m?'  # '+m:''));}});
 const t=lines.join('\\n');document.getElementById('out').value=t;navigator.clipboard.writeText(t);}}
count();
</script>"""
    open(OUT, "w", encoding="utf-8").write(page)
    print("wrote", OUT)


if __name__ == "__main__":
    main()
