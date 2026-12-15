"""Photos from tools/render_outfits.gd -> export/outfits.html: every Exec / VIP outfit, tick "drop" or comment, Copy."""
import base64
import pathlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
SRC = ROOT / "export" / "outfits"
SUITS = ["white", "cream", "pink", "yellow", "grass green", "mint", "sky blue", "lilac", "coral"]
BAGS = {"black": "grey", "brown": "tan", "white": "beige", "red": "bright red", "plain": ""}
GROUPS = [
    ("exec_m", "Exec, him", ["black", "dark grey", "grey", "dark blue", "brown", "dark red"]),
    ("exec_f", "Exec, her", ["black", "dark grey", "grey", "dark blue", "brown", "dark red"]),
    ("vip_m", "VIP, him", SUITS),
    ("vip_dress", "VIP, her dress", SUITS + ["ruby", "emerald", "gold"]),
    ("vip_f", "VIP, her suit", SUITS),
]
html = ["""<!doctype html><meta charset="utf-8"><title>Exec and VIP outfits</title><style>
body{background:#1b1d24;color:#e8e8ee;font:15px system-ui;margin:24px 24px 90px}h2{margin:28px 0 8px}
.row{display:flex;flex-wrap:wrap;gap:12px}.card{background:#262a34;border-radius:8px;padding:8px}
.card b{display:block;margin-bottom:6px}.pics{display:flex;flex-wrap:wrap;gap:4px}.pics label{font-size:13px;text-align:center}
.pics img{display:block;width:150px;border-radius:4px}.pics label:has(:checked) img{opacity:.25}
input[type=text]{width:100%;box-sizing:border-box;margin-top:6px;background:#15171c;color:#fff;border:1px solid #444;padding:4px}
#bar{position:fixed;bottom:0;left:0;right:0;background:#111;padding:12px 24px}button{font-size:16px;padding:8px 18px}</style>
<h1>Exec and VIP outfits</h1><p>Tick a photo to drop that version. Add a note under any colour. Then press Copy and paste it in the chat.
These are all the glove and bag pairs that can turn up in the game.</p>"""]
for key, title, names in GROUPS:
    html.append(f"<h2>{title}</h2><div class=row>")
    for n, name in enumerate(names):
        html.append(f"<div class=card><b>{name}</b><div class=pics>")
        for f in sorted(SRC.glob(f"{key}_{n:02d}_*.png")):
            kit = f.stem.rsplit("_", 1)[1]
            gloves, bag = kit.split("-")
            kit = "plain" if kit == "plain-plain" else f"{gloves} gloves and shoes, {BAGS[bag]} bag"
            img = base64.b64encode(f.read_bytes()).decode()
            cap = "drop" if kit == "plain" else f"{kit}<br>drop"
            html.append(f'<label><img src="data:image/png;base64,{img}"><input type=checkbox data-k="{title} / {name} / {kit}"> {cap}</label>')
        html.append(f'</div><input type=text placeholder="note" data-k="{title} / {name}"></div>')
    html.append("</div>")
html.append("""<div id=bar><button onclick="copy()">Copy</button> <span id=s></span></div><script>
const K='skyfare_outfits_4',st=JSON.parse(localStorage.getItem(K)||'{}'),all=[...document.querySelectorAll('[data-k]')];
for(const e of all){const v=st[e.dataset.k+e.type];if(v)e.type=='checkbox'?e.checked=v:e.value=v;
e.oninput=()=>{st[e.dataset.k+e.type]=e.type=='checkbox'?e.checked:e.value;localStorage.setItem(K,JSON.stringify(st))}}
function copy(){const o=all.flatMap(e=>e.type=='checkbox'?(e.checked?['drop '+e.dataset.k]:[]):(e.value?[e.dataset.k+' # '+e.value]:[]));
navigator.clipboard.writeText(o.join('\\n')||'all outfits OK');s.textContent='copied '+(o.length||'"all outfits OK"')}</script>""")
out = ROOT / "export" / "outfits.html"
out.write_text("\n".join(html), encoding="utf-8")
print(out)
