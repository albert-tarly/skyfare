"""export/acting/lips.html: the photos of tools/render_lips.gd with a note per face."""
import glob, os

ROOT = os.path.join(os.path.dirname(__file__), "..", "export", "acting")
NAMES = {"faces": ("face_", "Every face"), "skins": ("skin_", "Skin tones"), "dark": ("dark_", "Every face with dark skin: wider nose, fuller lips"), "types": ("type_", "Special passengers"),
         "sticks": ("stick_", "Lipstick (some of the women)"), "shapes": ("shape_", "Mouth shapes for talking")}
FACE = ["casual man", "hoodie man", "suit man", "beach man", "punk man", "worker man", "casual woman", "formal woman", "suit woman", "punk woman", "worker woman"]
SKIN = ["", "fair", "light olive", "tan", "brown", "dark brown", "deep brown"]
WHO = {"m": "man", "f": "woman", "w": "moustache", "dm": "dark-skinned man", "df": "dark-skinned woman", "dw": "dark-skinned, moustache"}
SHAPE = {"rest": "closed", "open": "open (a)", "ee": "wide (e, i)", "oo": "round (o, u)", "teeth": "teeth (s, f)", "angry": "angry (the punch)"}


def label(name):
    p = name.split("_")
    if p[0] == "face":
        return FACE[int(p[1])]
    if p[0] == "dark":
        return FACE[int(p[1])] + ", " + SKIN[5 + int(p[1]) % 2]
    if p[0] == "skin":
        return SKIN[int(p[2])] + " " + WHO[p[1]]
    if p[0] == "type":
        return {"elder": "Old-Timer", "shady": "Shady", "android": "Android", "vip": "VIP"}[p[1]] + (" man" if p[2][0] == "m" else " woman") + (" 2" if p[2][1:] else "")
    if p[0] == "stick":
        return "lipstick " + str(int(p[1]) + 1)
    return WHO[p[1]] + ", " + SHAPE[p[2]]


order = list(SHAPE)
out = []
for key, (pre, title) in NAMES.items():
    files = [os.path.basename(f)[:-4] for f in glob.glob(os.path.join(ROOT, "lips", pre + "*.jpg"))]
    files.sort(key=lambda n: (n.split("_")[1], order.index(n.split("_")[2])) if pre == "shape_" else n)
    out.append("<h2>%s</h2><div class=grid>" % title)
    for n in files:
        v = int(os.path.getmtime(os.path.join(ROOT, "lips", n + ".jpg")))
        out.append('<div class=card><img loading=lazy src="lips/%s.jpg?v=%d"><b>%s</b><input data-n="%s" aria-label="Note: %s" placeholder="what to change"></div>' % (n, v, label(n), label(n), label(n)))
    out.append("</div>")
html = """<!DOCTYPE html><html lang=en><head><meta charset=utf-8><title>Lips on every face</title><style>
body{background:#14161c;color:#e8eaf0;font:16px/1.5 system-ui,sans-serif;margin:0;padding:20px;max-width:1500px}h2{margin:28px 0 10px}
.grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(min(100%%,330px),1fr));gap:14px}.card{background:#1f232c;border-radius:8px;overflow:hidden;padding-bottom:10px}
.card img{width:100%%;display:block}.card b{display:block;padding:8px 10px 4px}.card input{box-sizing:border-box;width:calc(100%% - 20px);margin:0 10px;padding:8px;background:#14161c;color:inherit;border:1px solid #444b5a;border-radius:6px;font:inherit}
.bar{position:sticky;bottom:0;background:#14161c;padding:12px 0}button{font:inherit;padding:10px 16px;border:0;border-radius:6px;background:#f2b827;color:#14161c}</style></head><body>
<h1>Lips on every face</h1><p>Step 1 of the talking mouths. Not in the game yet. Write a note under any face, press Copy and paste it into the chat.</p>%s
<div class=bar><button id=c>Copy notes</button> <span id=s></span></div><script>
const all=[...document.querySelectorAll('input')];for(const i of all){i.value=localStorage['lips '+i.dataset.n]||'';i.oninput=()=>localStorage['lips '+i.dataset.n]=i.value}
document.getElementById('c').onclick=async()=>{const t=all.filter(i=>i.value.trim()).map(i=>'lips '+i.dataset.n+': '+i.value.trim()).join('\\n')||'lips: all fine';await navigator.clipboard.writeText(t);document.getElementById('s').textContent='Copied'}
</script></body></html>""" % "\n".join(out)
open(os.path.join(ROOT, "lips.html"), "w", encoding="utf-8").write(html)
print("lips.html", html.count("class=card"))
