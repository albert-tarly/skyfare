# Photo picker page for --acting-tune photos (export/hand_tune/<name>_<v>.png): edit ROWS, run with the output path
# (python tools/make_tune_picker.py export/hand_tune.html); the owner clicks one photo per row and pastes "name = value".
import sys

ROWS = [
    ("arm_back", "Female: left arm (toolbox), hand and elbow backwards",
     "Centimetres the hand slides back along the lid, from where it is now (minus = forwards); the elbow comes back with it. Top: from the front. Bottom: in profile. The right hand on the thigh is already 9 cm higher, with relaxed fingers.",
     list(range(-1, 6)), 2),
]


def row(kind, title, note, vals, now):
    cells = "".join(
        f'<label class="c"><input type="radio" name="{kind}" value="{v}"{" checked" if v == now else ""}>'
        f'<img src="hand_tune/{kind}_{v}.png"><span>{"+" if v > 0 else ""}{v} cm</span></label>'
        for v in vals)
    return f'<h2>{title}</h2><p>{note}</p><div class="g">{cells}</div>'


html = """<!DOCTYPE html><html><head><meta charset="utf-8"><title>Female worker hands</title><style>
body{background:#16141a;color:#eee;font:15px system-ui,sans-serif;margin:24px}
.g{display:grid;grid-template-columns:repeat(auto-fill,minmax(300px,1fr));gap:10px}
.c{display:block;border:3px solid #333;border-radius:8px;padding:4px;cursor:pointer;text-align:center}
.c img{width:100%;display:block;border-radius:4px} .c input{display:none}
.c:has(input:checked){border-color:#ffd23f;background:#2a2510}
#out{font:16px monospace;background:#000;padding:10px;margin:16px 0;display:inline-block}
button{font-size:16px;padding:8px 16px}</style></head><body>
<h1>Female worker: pick one photo per row</h1>
<p>Same worker in every photo. Each row changes one thing; the other stays where it is now.</p>
ROWS
<p>Your picks: <span id="out"></span> <button onclick="navigator.clipboard.writeText(document.getElementById('out').textContent)">Copy</button></p>
<script>
const names=["arm_back"];
function upd(){document.getElementById('out').textContent=names.map(n=>n+' = '+document.querySelector('input[name='+n+']:checked').value).join(', ');}
document.querySelectorAll('input').forEach(i=>i.addEventListener('change',upd));upd();
</script></body></html>"""
open(sys.argv[1], "w", encoding="utf-8").write(html.replace("ROWS", "".join(row(*r) for r in ROWS)))
