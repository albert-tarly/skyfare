"""New lines review: export/lines_review.html.

Shows chosen CSV rows (EN / UK / RU) before they are voiced: for each row who says it and to whom, the
line it replaces or pairs with, and both halves of a "man speaking|woman speaking" cell separately.
Every text is editable; a tick marks a row as fine. Copy gives lines to paste back to Claude:
    KEY | lang | new text        (only the texts you changed)
    OK KEY                       (rows ticked as fine)
Run:  python tools/make_lines_review.py [regex ...]   (default: the same-sex couple and partner rows)
      python tools/make_lines_review.py --draft <file.csv>   (lines not in the game yet: a CSV with
      key,en,uk,ru,head,why,base,base_label; base = an existing CSV row shown above it as base_label.
      Draft rows stay out of i18n/strings.csv until approved: Passengers.beats would play any PAX_ row there)
"""
import csv
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "export", "lines_review.html")
DEFAULT = [r"^PAX_COUPLE_.*_FF$", r"_SAME$", r"^PAX_(WORKER_BOARD_4|TOURIST_BOARD_4|EXEC_BAD_3|PARTIER_GOOD_3|ELDER_TALK2_6)$"]
TYPES = {"EXEC": "Exec", "TOURIST": "Tourist", "VIP": "Crown resident", "PARTIER": "Partier", "SHADY": "Shady client",
         "COUPLE": "Couple", "ELDER": "Old-timer", "ANDROID": "Android", "STREAMER": "Streamer", "WORKER": "Night-shift worker"}


def note(key, rows):
    m = re.match(r"PAX_([A-Z]+)_([A-Z]+\d?)_", key)
    t = TYPES.get(m.group(1), m.group(1)) if m else ""
    part = m.group(2) if m else ""
    where = {"BOARD": "getting in", "TALK1": "conversation", "TALK2": "conversation", "ROUGH": "rough ride",
             "GOOD": "goodbye, good ride", "BAD": "goodbye, bad ride"}.get(part, part)
    if key.startswith("PAX_COUPLE_") and key.endswith("_FF"):
        base = key[:-3]
        who = "second woman (P2)" if "_P2" in base else "first woman (P1)"
        return {"head": "%s, two women: %s, %s" % (t, who, where), "base": base,
                "why": "Two women: the Ukrainian/Russian words change (English stays). Shown next to the man + woman line."}
    if key.endswith("_SAME"):
        base = key[:-5]
        return {"head": "%s, %s: same-sex partner" % (t, where), "base": base, "split": True,
                "why": "Left: a man talking about his husband. Right: a woman talking about her wife."}
    return {"head": "%s, %s: new line" % (t, where), "split": True,
            "why": "Left: a man talking about his wife. Right: a woman talking about her husband."}


def draft(path, rows):
    data = []
    for r in csv.DictReader(open(path, encoding="utf-8")):
        b = rows.get(r.get("base") or "")
        now = {"en": r["en"], "uk": r["uk"], "ru": r["ru"]}
        data.append({"k": r["key"], "now": now, "head": r["head"], "why": r["why"],
                     "split": any("|" in v for v in now.values()),
                     "base": {"k": b[0], "en": b[1], "uk": b[2], "ru": b[3], "label": r.get("base_label") or "Now"} if b else None})
    return data


def main():
    if len(sys.argv) > 2 and sys.argv[1] == "--draft":
        rows = {r[0]: r for r in csv.reader(open(os.path.join(ROOT, "i18n", "strings.csv"), encoding="utf-8"))}
        data = draft(sys.argv[2], rows)
        with open(OUT, "w", encoding="utf-8", newline="\n") as f:
            f.write(PAGE.replace("__DATA__", json.dumps(data, ensure_ascii=False)))
        print("wrote", OUT, "(%d rows)" % len(data))
        return
    pats = [re.compile(p) for p in (sys.argv[1:] or DEFAULT)]
    rows = {r[0]: r for r in csv.reader(open(os.path.join(ROOT, "i18n", "strings.csv"), encoding="utf-8"))}
    data = []
    for k, r in rows.items():
        if k == "keys" or not any(p.search(k) for p in pats):
            continue
        n = note(k, rows)
        b = rows.get(n.get("base", ""))
        data.append({"k": k, "now": {"en": r[1], "uk": r[2], "ru": r[3]}, "head": n["head"], "why": n["why"],
                     "split": bool(n.get("split")) or "|" in r[1],
                     "base": {"k": b[0], "en": b[1], "uk": b[2], "ru": b[3]} if b else None})
    data.sort(key=lambda d: (d["head"], d["k"]))
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write(PAGE.replace("__DATA__", json.dumps(data, ensure_ascii=False)))
    print("wrote", OUT, "(%d rows)" % len(data))


PAGE = r"""<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><title>Skyfare: new lines review</title>
<style>
body{font:15px/1.5 system-ui,sans-serif;background:#14161c;color:#e8eaf0;margin:0;padding:20px 28px 170px;max-width:1300px}
h1{font-size:22px;margin:0 0 4px}.sub{color:#9aa3b5;margin-bottom:16px}
.row{background:#1d2029;border:1px solid #2c3140;border-radius:10px;padding:12px 14px;margin:12px 0}
.row.ok{border-color:#3f8f5a}
.head{display:flex;gap:12px;align-items:center;margin-bottom:4px}.head b{color:#ffd24d}
.key{color:#6c7486;font-size:12px}.why{color:#9aa3b5;font-size:13px;margin-bottom:8px}
.base{color:#9aa3b5;font-size:13px;border-left:3px solid #3a4152;padding-left:8px;margin:0 0 8px}
.grid{display:grid;grid-template-columns:44px 1fr 1fr;gap:6px 10px;align-items:start}
.grid.one{grid-template-columns:44px 1fr}
.lang{font-weight:700;color:#8cccff;padding-top:6px}.col{font-size:12px;color:#9aa3b5}
textarea{width:100%;box-sizing:border-box;background:#111;color:#e8eaf0;border:1px solid #3a4152;border-radius:6px;font:14px/1.4 system-ui,sans-serif;padding:5px 7px;resize:vertical;min-height:38px}
textarea.changed{border-color:#ffd24d}
label.okb{margin-left:auto;display:flex;gap:6px;align-items:center;color:#9de0b0}
#out{position:fixed;left:0;right:0;bottom:0;background:#0d0f14;border-top:1px solid #2c3140;padding:8px 28px}
#out textarea{height:90px;font:12px monospace;color:#cfe}
button{background:#ffd24d;border:0;border-radius:6px;padding:4px 14px;font-weight:600;cursor:pointer}
</style></head><body>
<h1>New lines: check the translations before voicing</h1>
<div class="sub">Each card is one line of dialogue. Edit any text right in its box (the box turns yellow), or tick
<b>fine</b> when the whole card is right. Press <b>Copy</b> at the bottom and paste the result to Claude.</div>
<div id="list"></div>
<div id="out"><div style="display:flex;gap:10px;align-items:center;margin-bottom:4px"><b>Result</b><button onclick="copyOut()">Copy</button><span id="cp" style="color:#9aa3b5"></span></div>
<textarea id="res" readonly></textarea></div>
<script>
const D = __DATA__;
const edits = {}, ok = {};
const esc = s => (s || "").replace(/&/g,"&amp;").replace(/</g,"&lt;");
const list = document.getElementById("list");
for (const d of D) {
  const box = document.createElement("div"); box.className = "row";
  box.innerHTML = `<div class="head"><b>${esc(d.head)}</b><span class="key">${d.k}</span></div><div class="why">${esc(d.why)}</div>`;
  const okb = document.createElement("label"); okb.className = "okb";
  const cb = document.createElement("input"); cb.type = "checkbox";
  cb.onchange = () => { if (cb.checked) ok[d.k] = 1; else delete ok[d.k]; box.classList.toggle("ok", cb.checked); out(); };
  okb.append(cb, document.createTextNode("fine")); box.querySelector(".head").appendChild(okb);
  if (d.base) {
    const b = document.createElement("div"); b.className = "base";
    b.innerHTML = `${esc(d.base.label || "Man + woman line")} (${d.base.k}):<br>EN: ${esc(d.base.en)}<br>UK: ${esc(d.base.uk)}<br>RU: ${esc(d.base.ru)}`;
    box.appendChild(b);
  }
  const g = document.createElement("div"); g.className = "grid" + (d.split ? "" : " one");
  if (d.split) g.innerHTML = `<span></span><span class="col">${d.k.endsWith("_SAME") ? "man speaking (about his husband)" : "man speaking"}</span><span class="col">${d.k.endsWith("_SAME") ? "woman speaking (about her wife)" : "woman speaking"}</span>`;
  for (const lang of ["en", "uk", "ru"]) {
    const l = document.createElement("span"); l.className = "lang"; l.textContent = lang.toUpperCase(); g.appendChild(l);
    const parts = d.split ? (d.now[lang].includes("|") ? d.now[lang].split("|") : [d.now[lang], d.now[lang]]) : [d.now[lang]];
    const tas = parts.map(p => { const t = document.createElement("textarea"); t.value = p; t.dataset.orig = p; g.appendChild(t); return t; });
    for (const t of tas) t.oninput = () => {
      t.classList.toggle("changed", t.value !== t.dataset.orig);
      const v = tas.map(x => x.value).join("|");
      if (v !== d.now[lang]) edits[d.k + " | " + lang] = v; else delete edits[d.k + " | " + lang];
      out();
    };
  }
  box.appendChild(g); list.appendChild(box);
}
function out(){
  const l = Object.keys(edits).sort().map(k => k + " | " + edits[k]);
  for (const k of Object.keys(ok).sort()) l.push("OK " + k);
  document.getElementById("res").value = l.join("\n");
}
function copyOut(){ navigator.clipboard.writeText(document.getElementById("res").value); document.getElementById("cp").textContent = "copied"; }
</script></body></html>
"""

if __name__ == "__main__":
    main()
