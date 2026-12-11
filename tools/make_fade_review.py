"""Old / faded comparison for takes that end while still loud: export/voice_fade_review.html.

Reads export/cutoffs.tsv and export/voice_ab/fade/ (tools/find_cutoffs.py --fade). Per take: the original, the
faded copy, a pick (old / faded / redo + comment). Worst first (tail loudest against the speech). The page prints
    FADE <lang>/<id>              -> python tools/find_cutoffs.py --apply <file with those lines>
    REDO <lang>/<id>  # comment   -> a list for tools/redo/*.txt
"""
import csv
import json
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "export", "voice_fade_review.html")
FADE = os.path.join(ROOT, "export", "voice_ab", "fade")
FADE50 = os.path.join(ROOT, "export", "voice_ab", "fade50")
SKIP = os.path.join(ROOT, "export", "voice_fade_skip.txt")   # REDO lines already sent to re-recording: left out


def caption_key(tid, keys):
    """The CSV row a take speaks (make_voice_review.ps1 KeyOf, roughly)."""
    m = re.match(r"^home_tv_news_(\d+)$", tid)
    if m:
        return "HOME_TV_NEWS_" + m.group(1)
    m = re.match(r"^home_([a-z]+)_(\d+)_[mf]$", tid)
    if m:
        return "HOME_SAY_%s_%s" % (m.group(1).upper(), m.group(2))
    m = re.match(r"^driver_rage_(\d+)_[mf]$", tid)
    if m:
        return "DRIVER_RAGE_" + m.group(1)
    m = re.match(r"^cop_rights_(\d+)$", tid)
    if m:
        return "CUT_RIGHTS_" + m.group(1)
    if tid in ("cop_smog", "cop_lost"):
        return "CUT_" + tid.upper()
    if tid.startswith("cop_nap_"):
        return tid.upper()
    for k in (tid.upper(), re.sub(r"_(m|f|mm|ff)$", "", tid).upper()):
        if k in keys:
            return k
    return ""


def gender_text(text, tid):
    forms = text.split("|")
    female = tid.endswith("_f") or tid.endswith("_ff") or tid.endswith("_p2")
    return forms[1] if female and len(forms) > 1 else forms[0]


def main():
    with open(os.path.join(ROOT, "i18n", "strings.csv"), encoding="utf-8") as f:
        keys = {r["keys"]: r for r in csv.DictReader(f)}
    skip = set()
    if os.path.exists(SKIP):
        for l in open(SKIP, encoding="utf-8"):
            p = l.split("#")[0].split()
            if len(p) == 2 and p[0] == "REDO" and "50%" not in l:
                skip.add(p[1])
    rows = []
    with open(os.path.join(ROOT, "export", "cutoffs.tsv"), encoding="utf-8") as f:
        next(f)
        for l in f:
            d, lang, tid, speech, tail, length = l.rstrip("\n").split("\t")
            faded = os.path.join(FADE, lang, tid + ".mp3")
            # still cut off now (find_cutoffs.py's -20 dB; takes faded since then end in silence)
            if float(d) <= -20.0 or not os.path.exists(faded) or "%s/%s" % (lang, tid) in skip:
                continue
            half = os.path.join(FADE50, lang, tid + ".mp3")
            k = caption_key(tid, keys)
            text = gender_text(keys[k][lang], tid) if k else ""
            v = int(os.path.getmtime(faded))
            rows.append({"lang": lang, "id": tid, "db": float(d), "len": float(length), "text": text,
                         "old": "../assets/audio/voice/%s/%s.mp3" % (lang, tid),
                         "new": "voice_ab/fade/%s/%s.mp3?v=%d" % (lang, tid, v),
                         "half": "voice_ab/fade50/%s/%s.mp3?v=%d" % (lang, tid, int(os.path.getmtime(half)))
                         if os.path.exists(half) else ""})
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write(PAGE.replace("__DATA__", json.dumps(rows, ensure_ascii=False)))
    print("wrote", OUT, "(%d takes)" % len(rows))


PAGE = r"""<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><title>Skyfare: fade-out review</title>
<style>
body{font:14px/1.45 system-ui,sans-serif;background:#14161c;color:#e8eaf0;margin:0;padding:18px 26px 170px}
h1{font-size:22px;margin:0 0 4px}.sub{color:#9aa3b5;margin-bottom:12px;max-width:1000px}
.bar{display:flex;gap:14px;flex-wrap:wrap;align-items:center;position:sticky;top:0;background:#14161c;padding:8px 0;z-index:2;border-bottom:1px solid #2c3140}
select,button,input{font:inherit}select,input[type=text]{background:#1d2029;color:#e8eaf0;border:1px solid #3a4152;border-radius:6px;padding:3px 6px}
button{background:#ffd24d;border:0;border-radius:6px;padding:4px 12px;font-weight:600;cursor:pointer}button.ghost{background:#2c3140;color:#e8eaf0}
.row{display:grid;grid-template-columns:70px 1fr 400px 360px;gap:10px;align-items:center;background:#1d2029;border:1px solid #2c3140;border-radius:8px;padding:6px 10px;margin:5px 0}
.row.done{border-color:#3d6b4a}.id{color:#6c7486;font-size:11px}.db{font-weight:700}.db.hi{color:#ff6b5b}.db.mid{color:#ffb84d}
.pl{display:flex;gap:6px;align-items:center}.pl button{padding:3px 9px}
.pick label{margin-right:8px}.pick input[type=text]{width:120px;font-size:12px}
#out{position:fixed;left:0;right:0;bottom:0;background:#0d0f14;border-top:1px solid #2c3140;padding:8px 26px}
#out textarea{width:100%;height:90px;background:#111;color:#cfe;border:1px solid #2c3140;border-radius:6px;font:12px monospace}
</style></head><body>
<h1>Fade-out review</h1>
<div class="sub">These takes stop while the voice is still loud (the last 60 ms are louder than the take's speech level
minus 20 dB). The <b>faded</b> copy has a 0.15 s fade-out over the end and 0.2 s of silence after it, nothing else changed;
<b>50%</b> (where you asked for it) fades only to half volume.
Worst first (the number = how loud the very end is against the speech, 0 = as loud as speech). Play <b>old</b> and
<b>faded</b>, pick one; <b>redo</b> = both are bad (the word itself is cut off), add a comment. <b>Copy</b> and paste the result to Claude.</div>
<div class="bar">
 <label>Language <select id="lang"><option value="">all</option><option>en</option><option>uk</option><option>ru</option></select></label>
 <label>Filter <input type="text" id="q" placeholder="take id contains..."></label>
 <label><input type="checkbox" id="open"> only not picked</label>
 <button class="ghost" onclick="allShown('fade')">faded for all shown</button>
 <button class="ghost" onclick="allShown('')">clear shown</button>
 <span id="count" style="color:#9aa3b5"></span>
</div>
<div id="list"></div>
<div id="out"><div style="display:flex;gap:10px;align-items:center"><b>Result</b><button onclick="copyOut()">Copy</button><span id="copied" style="color:#9aa3b5"></span></div>
<textarea id="res" readonly></textarea></div>
<script>
const D = __DATA__;
const KEY = "skyfare_fade_review";
const store = (() => { try { return window.localStorage; } catch (e) { return null; } })();
let S = JSON.parse((store && store.getItem(KEY)) || "null") || {};   // "lang/id" -> {p: "old"|"fade"|"redo", c: comment}
const audio = new Audio();
for (const id of ["lang", "q", "open"]) document.getElementById(id).oninput = render;
function shown(){
  const lang = document.getElementById("lang").value, q = document.getElementById("q").value.trim(), open = document.getElementById("open").checked;
  return D.filter(r => (!lang || r.lang === lang) && (!q || r.id.includes(q)) && (!open || !S[r.lang + "/" + r.id]));
}
function render(){
  const list = document.getElementById("list"); list.innerHTML = "";
  const rs = shown();
  document.getElementById("count").textContent = `${rs.length} shown, ${Object.keys(S).length} of ${D.length} picked`;
  for (const r of rs) {
    const k = r.lang + "/" + r.id, s = S[k] || {};
    const el = document.createElement("div"); el.className = "row" + (s.p ? " done" : "");
    const cls = r.db > -10 ? "hi" : r.db > -15 ? "mid" : "";
    el.innerHTML = `<div><b>${r.lang}</b> <span class="db ${cls}">${r.db.toFixed(0)} dB</span></div>
      <div>${esc(r.text)}<div class="id">${r.id} · ${r.len.toFixed(1)} s</div></div>
      <div class="pl"><button class="ghost" data-s="old">▶ old</button><button class="ghost" data-s="new">▶ faded</button>
        ${r.half ? '<button class="ghost" data-s="half">▶ 50%</button>' : ""}
        <button class="ghost" data-s="end">▶ last 1.5 s: old, faded${r.half ? ", 50%" : ""}</button></div>
      <div class="pick"><label><input type="radio" name="${k}" value="old"> old</label><label><input type="radio" name="${k}" value="fade"> faded</label>${r.half ? `<label><input type="radio" name="${k}" value="half"> 50%</label>` : ""}
        <label><input type="radio" name="${k}" value="redo"> redo</label><input type="text" placeholder="comment"></div>`;
    for (const b of el.querySelectorAll("button")) b.onclick = () => play(r, b.dataset.s);
    for (const rb of el.querySelectorAll("input[type=radio]")) {
      rb.checked = s.p === rb.value;
      rb.onchange = () => { S[k] = {p: rb.value, c: (S[k] || {}).c || ""}; save(); el.classList.add("done"); };
    }
    const cm = el.querySelector("input[type=text]"); cm.value = s.c || "";
    cm.oninput = () => { if (S[k]) { S[k].c = cm.value; save(); } };
    list.appendChild(el);
  }
  out();
}
function play(r, which){
  audio.onended = null; audio.ontimeupdate = null;
  if (which === "end") {   // the last 1.5 s of the old take, then of the faded one (and the 50 % one)
    const seq = [[r.old, 1.5], [r.new, 1.7]].concat(r.half ? [[r.half, 1.7]] : []);
    const next = () => { const s = seq.shift(); if (!s) { audio.onended = null; return; }
      audio.src = s[0]; audio.onloadedmetadata = () => { audio.currentTime = Math.max(0, audio.duration - s[1]); audio.onloadedmetadata = null; };
      audio.play(); };
    audio.onended = next; next(); return;
  } else { audio.src = which === "old" ? r.old : which === "half" ? r.half : r.new; audio.onloadedmetadata = null; }
  audio.play();
}
function allShown(p){ for (const r of shown()) { const k = r.lang + "/" + r.id; if (p) S[k] = {p, c: (S[k] || {}).c || ""}; else delete S[k]; } save(); render(); }
function save(){ if (store) store.setItem(KEY, JSON.stringify(S)); out(); }
function out(){
  const lines = [];
  for (const r of D) { const k = r.lang + "/" + r.id, s = S[k]; if (!s) continue;
    if (s.p === "fade") lines.push("FADE " + k);
    if (s.p === "half") lines.push("FADE50 " + k);
    if (s.p === "redo") lines.push("REDO " + k + (s.c ? "  # " + s.c : "")); }
  const old = Object.values(S).filter(s => s.p === "old").length;
  document.getElementById("res").value = `fade review: ${lines.filter(l => l.startsWith("FADE ")).length} faded, ${lines.filter(l => l.startsWith("FADE50")).length} half-faded, ${old} old kept, ${lines.filter(l => l.startsWith("REDO")).length} redo\n` + lines.join("\n");
}
function copyOut(){ const t = document.getElementById("res"); t.select(); navigator.clipboard.writeText(t.value);
  document.getElementById("copied").textContent = "copied"; setTimeout(() => document.getElementById("copied").textContent = "", 1500); }
function esc(s){ return String(s).replace(/[&<>"]/g, c => ({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;"}[c])); }
render();
</script></body></html>
"""

if __name__ == "__main__":
    main()
