"""Proofreading page for the texts added or changed since a commit, all three languages editable, the old text under it.
  python tools/make_new_texts.py --since 3b1d80f [--name texts_080]   -> export/<name>.html
The owner edits in place (kept in the browser), Copy gives `lang KEY = text` lines for the changed ones only."""
import argparse, csv, html, io, os, subprocess

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WHERE = [("SCAN_POLICE", "Scanner: police talk"), ("RADIO_CROWN_", "About Diamond Station"), ("RADIO_PALACE_", "About Rich FM"), ("RADIO_SCANNER_", "About the scanner"), ("RADIO_ANY_", "The couple who asked for no music"),
         ("JINGLE_CROWN", "Diamond Station: jingles"), ("NEWS_CROWN", "Diamond Station: news"), ("AD_CROWN", "Diamond Station: adverts"),
         ("JINGLE_PALACE", "Rich FM: jingles"), ("NEWS_PALACE", "Rich FM: news"),
         ("PERMIT_", "Depot counter"), ("DEPOT_", "Depot counter"), ("PHONE_", "Phone: Farewell"), ("NAVI_", "Phone: Navi"),
         ("BANK_", "Phone: bank"), ("MSG_", "Message on screen"), ("PROMPT_", "Key prompt"), ("HUD_", "Dashboard"), ("FPS_", "F3 counter"),
         ("CTRL_", "Controls page"), ("RULES_", "How to play"), ("TUT_", "Tutorial"), ("SET_", "Settings")]
a = argparse.ArgumentParser()
a.add_argument("--since", default="HEAD")
a.add_argument("--file", help="texts not in the game yet: a csv of the same shape (all its rows are shown)")
a.add_argument("--name", default="new_texts")
a = a.parse_args()


def rows(text):
    return {r[0]: r[1:4] for r in csv.reader(io.StringIO(text)) if len(r) > 3}


old = rows(subprocess.run(["git", "show", a.since + ":i18n/strings.csv"], cwd=ROOT, capture_output=True, check=True).stdout.decode("utf-8"))
new = rows(open(os.path.join(ROOT, "i18n", "strings.csv"), encoding="utf-8", newline="").read())
if a.file:
    old, new = {}, rows(open(os.path.join(ROOT, a.file), encoding="utf-8", newline="").read())
    new.pop("keys", None)
groups = {}
for k, v in new.items():
    if old.get(k) != v:
        groups.setdefault(next((n for p, n in WHERE if k.startswith(p) or (k.startswith("PAX_") and "_" + p in k)), "Other"), []).append(k)
body, n = "", 0
for g in list(dict.fromkeys(n for _, n in WHERE)) + ["Other"]:
    if g not in groups:
        continue
    body += f"<h2>{g}</h2>"
    for k in groups[g]:
        n += 1
        body += f'<section><code>{k}</code>'
        for i, lang in enumerate(("en", "uk", "ru")):
            was = old[k][i] if k in old and old[k][i] != new[k][i] else ""
            body += (f'<label><b>{lang}</b><textarea lang="{lang}" data-id="{lang} {k}" rows="1">{html.escape(new[k][i])}</textarea></label>'
                     + (f'<p>was: {html.escape(was)}</p>' if was else ""))
        body += "</section>"
page = """<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>New texts</title>
<style>body{margin:0 auto;max-width:900px;padding:16px 16px 110px;background:#12141a;color:#e8eaf0;font:17px/1.45 system-ui,sans-serif}
h1{font-size:24px}h2{font-size:19px;color:#ffd24a;margin:32px 0 8px}section{background:#1b1f29;border-radius:10px;padding:12px;margin:10px 0}
code{color:#8f98aa;font-size:13px}label{display:flex;gap:10px;margin-top:8px}label b{width:24px;padding-top:9px;color:#8f98aa;font-weight:600}
textarea{flex:1;min-width:0;box-sizing:border-box;background:#0e1016;color:inherit;border:1px solid #394154;border-radius:6px;padding:8px 10px;font:inherit;resize:none;overflow:hidden}
textarea.changed{border-color:#ffd24a;background:#242010}p{margin:4px 0 0 34px;color:#8f98aa;font-size:14px}
footer{position:fixed;bottom:0;left:0;right:0;background:#0b0d12;border-top:1px solid #394154;padding:12px 16px;display:flex;gap:14px;align-items:center;justify-content:center}
button{background:#ffd24a;color:#111;border:0;border-radius:8px;padding:12px 20px;font:600 17px system-ui}</style>
<h1>New texts: COUNT</h1><div>Edit right in the boxes, changed ones turn yellow and are kept in this browser. Then press Copy and paste into the chat.
Leave <code>{Tab}</code> (a drawn key), <code>%s</code>, <code>%d</code> (numbers and prices go there) and <code>\\n</code> (new line) in place.
Don't want a text at all? Empty its English box.</div>BODY
<footer><span id="n"></span><button id="c">Copy changes</button></footer>
<script>const KEY='NAME:',T=[...document.querySelectorAll('textarea')],size=t=>{t.style.height='auto';t.style.height=t.scrollHeight+2+'px'};
const list=()=>T.filter(t=>t.value!==t.defaultValue).map(t=>t.dataset.id+' = '+t.value);
function show(t){t.classList.toggle('changed',t.value!==t.defaultValue);size(t);document.getElementById('n').textContent=list().length+' changed'}
T.forEach(t=>{const s=localStorage.getItem(KEY+t.dataset.id);if(s!==null)t.value=s;show(t);t.oninput=()=>{t.value===t.defaultValue?localStorage.removeItem(KEY+t.dataset.id):localStorage.setItem(KEY+t.dataset.id,t.value);show(t)}});
onresize=()=>T.forEach(size);
document.getElementById('c').onclick=e=>{const x=document.createElement('textarea');x.value=list().join('\\n')||'All texts are fine';document.body.append(x);x.select();document.execCommand('copy');x.remove();e.target.textContent='Copied';setTimeout(()=>e.target.textContent='Copy changes',1500)}</script></html>"""
out = os.path.join(ROOT, "export", a.name + ".html")
open(out, "w", encoding="utf-8", newline="\n").write(page.replace("COUNT", str(n)).replace("BODY", body, 1).replace("NAME", a.name))
print(out, n, "texts")
