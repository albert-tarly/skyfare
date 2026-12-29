"""Wall styles to pick from: photos made by tools/city_shots.gd (--facade=-2..4 --out=export/facades/<n>) -> export/facades.html"""
import json, os
ROOT = os.path.join(os.path.dirname(__file__), "..", "export")
ROWS = [("-2", "Now: plain walls", False), ("-1", "The mix: every tower has one of the five styles", False),
        ("0", "Style 1: flats with framed windows", True), ("1", "Style 2: long ribbon windows", True),
        ("2", "Style 3: glass wall", True), ("3", "Style 4: tall columns", True), ("4", "Style 5: worn concrete panels", True)]
SHOTS = ["near_10", "near_19", "lanes_10", "lanes_19", "crown_10", "crown_19"]
h = ["""<!doctype html><meta charset=utf-8><title>Tower wall styles</title><style>
body{background:#15151b;color:#eee;font:17px sans-serif;margin:24px}h2{color:#ffd23f;margin:28px 0 8px}
.g{display:grid;grid-template-columns:repeat(2,1fr);gap:6px;max-width:1500px}img{width:100%;display:block}
label{margin-right:18px}input[type=text]{width:520px;background:#22222b;color:#eee;border:1px solid #555;padding:6px}
button{font-size:18px;padding:8px 18px}textarea{width:700px;height:130px;background:#22222b;color:#eee}</style>
<h1>Tower wall styles</h1><p>Left: 10:00, right: 19:00. For each style: keep it or drop it, and a comment if something should change.</p>"""]
for n, name, pick in ROWS:
    h.append(f"<h2>{name}</h2>")
    if pick or n == "-1":
        h.append(f'<p class=r data-n="{name.split(":")[0]}">' + ("".join(f'<label><input type=radio name=r{n} value={v}> {v}</label>' for v in (["keep", "drop"] if pick else ["good", "not yet"])))
                 + ' <input type=text placeholder=comment></p>')
    h.append('<div class=g>' + "".join(f'<img loading=lazy src="facades/{n}/{s}.jpg">' for s in SHOTS) + "</div>")
h.append("""<h2>Done?</h2><button onclick="go()">Copy</button><br><br><textarea id=o></textarea><script>
const K='facades1',all=[...document.querySelectorAll('.r')];const st=JSON.parse(localStorage[K]||'{}');
all.forEach(p=>{const s=st[p.dataset.n]||{};const t=p.querySelector('[type=text]');t.value=s.t||'';
 p.querySelectorAll('[type=radio]').forEach(r=>r.checked=r.value==s.v);p.oninput=()=>{const c=p.querySelector(':checked');
 st[p.dataset.n]={v:c?c.value:'',t:t.value};localStorage[K]=JSON.stringify(st)}});
function go(){o.value='walls\\n'+all.map(p=>{const s=st[p.dataset.n]||{};return p.dataset.n+' = '+(s.v||'?')+(s.t?'  # '+s.t:'')}).join('\\n');
 o.select();navigator.clipboard&&navigator.clipboard.writeText(o.value)}</script>""")
open(os.path.join(ROOT, "facades.html"), "w", encoding="utf8").write("\n".join(h))
