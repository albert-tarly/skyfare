"""Dialogue review: export/dialogue_review.html.

Every passenger beat (BOARD, TALK1+TALK2 conversation, ROUGH, GOOD, BAD) of every type, put together
the way the game plays it (Passengers.beats / lines in scripts/passengers.gd): per language, passenger
gender and driver gender. Play a whole sequence, change the pause after any line (negative = the next
line starts before this take's tail ends), tick takes to re-record with a comment. The page prints:
    GAP <lang> <take id> <seconds>          -> assets/audio/voice/gaps.txt (RideTalk uses it)
    REDO <lang> <take id>  # comment        -> a list for tools/redo/*.txt
Run:  python tools/make_dialogue_review.py   (then open export/dialogue_review.html in a browser)
"""
import csv
import json
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "export", "dialogue_review.html")
VOICE = os.path.join(ROOT, "assets", "audio", "voice")
LANGS = ["en", "uk", "ru"]
GAP = 0.35   # ride_talk.gd GAP
PARTS = ["BOARD", "TALK1", "TALK2", "TALK3", "TALK4", "TALK5", "TALK6", "ROUGH", "GOOD", "BAD", "POLICE"]


def rows():
    with open(os.path.join(ROOT, "i18n", "strings.csv"), encoding="utf-8") as f:
        return {r["keys"]: r for r in csv.DictReader(f)}


def types():
    src = open(os.path.join(ROOT, "scripts", "passengers.gd"), encoding="utf-8").read()
    return re.findall(r'^\t"(\w+)": \{"m":', src, re.M)


def beats(keys, t, part):
    """Same order as Passengers.beats(): a TALK part is one whole conversation."""
    out = []
    talk = part.startswith("TALK")
    conv = []
    for p in [part]:
        for n in range(1, 13):
            ks = []
            for letter in ["", "_A", "_B", "_C", "_E"]:
                for who in ["", "_P2", "_D"]:
                    for to in ["", "_TO_M", "_TO_F"]:
                        k = "PAX_%s_%s_%d%s%s%s" % (t, p, n, letter, who, to)
                        if k in keys:
                            ks.append(k)
            if not ks:
                if n > 1:
                    break
                continue
            if talk:
                conv += ks
            else:
                out.append(ks)
    if conv:
        out.append(conv)
    return out


def gender(text, female):
    """Plural.gender: the whole cell is "male text|female text"."""
    forms = text.split("|")
    return forms[1] if female and len(forms) > 1 else forms[0]


def shared():
    """Passengers.SHARED_TAKES: driver lines that play another line's take."""
    src = open(os.path.join(ROOT, "scripts", "passengers.gd"), encoding="utf-8").read()
    return dict(re.findall(r'"(PAX_\w+)": "(PAX_\w+)"', src[src.index("const SHARED_TAKES"):].split("\n}")[0]))


SHARED = shared()


def line(key, keys, lang, pax_f, drv_f, couple="mf", same=False):
    """Passengers.line(): couple "mf"/"mm"/"ff" (the speaker of the other sex than in the usual pair has
    <key>_mm / _ff takes, a <KEY>_MM / _FF row = the pair's own words); `same` = a same-sex partner
    (<KEY>_SAME rows, takes <key>_same_m / _f)."""
    base = key.replace("_TO_M", "").replace("_TO_F", "")
    who, female = "pax", pax_f
    text_key = key
    voice = key.lower()
    if base.endswith("_D"):
        who, female = "driver", drv_f
        take = SHARED.get(key, key)
        if pax_f and take + "_SHE" in keys:
            take += "_SHE"
            text_key = take
        voice = take.lower()
        voice += "_f" if female else "_m"
    elif key.startswith("PAX_COUPLE_"):
        p2 = base.endswith("_P2")
        who = "pax2" if p2 else "pax"
        female = couple != "mm" if p2 else couple == "ff"
        if couple != "mf":
            own = key + "_" + couple.upper() in keys
            if own:
                text_key = key + "_" + couple.upper()
            if own or female != p2:
                voice += "_" + couple
    else:
        if same and key + "_SAME" in keys:
            text_key = key + "_SAME"
            voice = text_key.lower()
        voice += "_f" if female else "_m"
    row = keys[text_key]
    path = None
    for ext in ("mp3", "ogg"):
        if os.path.exists(os.path.join(VOICE, lang, "%s.%s" % (voice, ext))):
            path = "../assets/audio/voice/%s/%s.%s" % (lang, voice, ext)
            break
    return {"key": key, "voice": voice, "who": who, "text": gender(row.get(lang, ""), female), "src": path}


def seqs(keys, lang, t, part, pax_f, drv_f, couple="mf", same=False):
    out = []
    for ks in beats(keys, t, part):
        lines = []
        for i, k in enumerate(ks):
            if k.endswith("_TO_M") and drv_f or k.endswith("_TO_F") and not drv_f:
                continue
            ln = line(k, keys, lang, pax_f, drv_f, couple, same)
            base = k.replace("_TO_M", "").replace("_TO_F", "")
            # Two driver answers in a row (the couple's "pick a side"): the game plays one at random.
            if base.endswith("_D") and lines and lines[-1]["who"] == "driver" and lines[-1].get("alt") is None \
                    and lines[-1]["key"].replace("_TO_M", "").replace("_TO_F", "").endswith("_D"):
                lines[-1]["alt"] = ln
                continue
            lines.append(ln)
        out.append(lines)
    return out


def gains():
    g = {}
    p = os.path.join(VOICE, "gain.txt")
    if os.path.exists(p):
        for l in open(p, encoding="utf-8"):
            if "\t" in l:
                k, v = l.rstrip("\n").split("\t", 1)
                g[k] = float(v)
    return g


def gaps():
    g = {}
    p = os.path.join(VOICE, "gaps.txt")
    if os.path.exists(p):
        for l in open(p, encoding="utf-8"):
            l = l.split("#")[0].strip()
            if l:
                lang, take, sec = l.split()[-3:]   # "GAP <lang> <take> <s>" as the page prints it, or without GAP
                g["%s/%s" % (lang, take)] = float(sec)
    return g


def main():
    keys = rows()
    data = {"gap": GAP, "gains": gains(), "gaps": gaps(), "types": types(), "seq": {}}
    for lang in LANGS:
        for t in data["types"]:
            for part in PARTS:
                # couples: man + woman / two men / two women; others: usual partner / same-sex partner
                # (only stored where a _SAME row changes the part; the page falls back to the usual one)
                variants = [(False, c, False) for c in ("mf", "mm", "ff")] if t == "COUPLE" else \
                    [(pf, "mf", sm) for pf in (False, True) for sm in (False, True)]
                for pf, couple, sm in variants:
                    if sm and not any(k + "_SAME" in keys for ks in beats(keys, t, part) for k in ks):
                        continue
                    for df in [False, True]:
                        s = seqs(keys, lang, t, part, pf, df, couple, sm)
                        if s:
                            data["seq"]["%s|%s|%s|%d|%d|%s|%d" % (lang, t, part, pf, df, couple, sm)] = s
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write(PAGE.replace("__DATA__", json.dumps(data, ensure_ascii=False)))
    print("wrote", OUT, "(%d sequences)" % len(data["seq"]))


PAGE = r"""<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><title>Skyfare: dialogue review</title>
<style>
body{font:14px/1.45 system-ui,sans-serif;background:#14161c;color:#e8eaf0;margin:0;padding:18px 26px 150px}
h1{font-size:22px;margin:0 0 4px}.sub{color:#9aa3b5;margin-bottom:12px}
.bar{display:flex;gap:14px;flex-wrap:wrap;align-items:center;position:sticky;top:0;background:#14161c;padding:8px 0;z-index:2;border-bottom:1px solid #2c3140}
select,button,input{font:inherit}select{background:#1d2029;color:#e8eaf0;border:1px solid #3a4152;border-radius:6px;padding:3px 6px}
button{background:#ffd24d;border:0;border-radius:6px;padding:4px 12px;font-weight:600;cursor:pointer}
button.ghost{background:#2c3140;color:#e8eaf0}
h2{font-size:17px;color:#ffd24d;margin:22px 0 6px}
.seq{background:#1d2029;border:1px solid #2c3140;border-radius:10px;padding:10px 12px;margin:8px 0}
.seq .head{display:flex;gap:10px;align-items:center;margin-bottom:6px;color:#9aa3b5}
.ln{display:grid;grid-template-columns:22px 1fr 210px;gap:8px;align-items:center;padding:3px 4px;border-radius:6px}
.ln.playing{background:#2a3350}
.who{font-weight:700;font-size:12px}.pax{color:#8cccff}.pax2{color:#cc9eff}.driver{color:#ffd24d}
.miss{color:#ff6b5b;font-size:12px}
.gaprow{display:flex;align-items:center;gap:6px;margin:0 0 0 30px;color:#9aa3b5;font-size:12px}
.gaprow input[type=range]{width:180px}.gaprow.changed{color:#ffd24d}
.redo{display:flex;gap:4px;align-items:center;font-size:12px;color:#9aa3b5}
.redo input[type=text]{width:120px;background:#111;color:#e8eaf0;border:1px solid #3a4152;border-radius:4px;padding:1px 4px}
.alt{font-size:12px;color:#9aa3b5;margin-left:30px}
#out{position:fixed;left:0;right:0;bottom:0;background:#0d0f14;border-top:1px solid #2c3140;padding:8px 26px}
#out textarea{width:100%;height:80px;background:#111;color:#cfe;border:1px solid #2c3140;border-radius:6px;font:12px monospace}
</style></head><body>
<h1>Dialogue review</h1>
<div class="sub">Every passenger beat as the game plays it. ▶ plays the sequence with the pauses below each line
(the game's default is 0.35 s; negative = the next line comes in before this take's tail ends). Drag a pause to
change it, tick <b>redo</b> on a take that should be recorded again (with a comment). Changes collect at the bottom: press <b>Copy</b> and paste them to Claude.</div>
<div class="bar">
 <label>Language <select id="lang"><option>en</option><option>uk</option><option>ru</option></select></label>
 <label>Passenger <select id="pf"><option value="0">man</option><option value="1">woman</option></select></label>
 <label>Couple <select id="couple"><option value="mf">man + woman</option><option value="mm">two men</option><option value="ff">two women</option></select></label>
 <label>Partner <select id="same"><option value="0">wife / husband</option><option value="1">same sex</option></select></label>
 <label>Driver <select id="df"><option value="0">man</option><option value="1">woman</option></select></label>
 <label>Type <select id="type"><option value="">all</option></select></label>
 <button class="ghost" onclick="stopAll()">■ Stop</button>
</div>
<div id="list"></div>
<div id="out"><div style="display:flex;gap:10px;align-items:center"><b>Changes</b><button onclick="copyOut()">Copy</button><button class="ghost" onclick="if (confirm('Remove all marks?')) { localStorage.removeItem('dialogue_review'); location.reload(); }">Start afresh</button><span id="copied" style="color:#9aa3b5"></span></div>
<textarea id="res" readonly></textarea></div>
<script>
const D = __DATA__;
// Kept in the browser, so that a reload doesn't lose the marks; "Start afresh" empties them.
const KEPT = JSON.parse(localStorage.getItem("dialogue_review") || "{}");
const gaps = KEPT.gaps || {};      // "lang/voice" -> seconds (changed ones)
const redo = KEPT.redo || {};      // "lang/voice" -> comment
let playing = null;
for (const t of D.types) { const o = document.createElement("option"); o.textContent = t; document.getElementById("type").appendChild(o); }
for (const id of ["lang","pf","df","type","couple","same"]) document.getElementById(id).onchange = render;
const gapOf = (lang, v) => (lang + "/" + v) in gaps ? gaps[lang + "/" + v] : ((lang + "/" + v) in D.gaps ? D.gaps[lang + "/" + v] : D.gap);
function render(){
  stopAll();
  const lang = val("lang"), pf = val("pf"), df = val("df"), only = val("type");
  const list = document.getElementById("list"); list.innerHTML = "";
  for (const t of D.types) {
    if (only && t !== only) continue;
    const h = document.createElement("h2"); h.textContent = t; list.appendChild(h);
    for (const part of ["BOARD","TALK1","TALK2","TALK3","TALK4","TALK5","TALK6","ROUGH","GOOD","BAD","POLICE"]) {
      const c = t === "COUPLE" ? val("couple") : "mf", p = t === "COUPLE" ? 0 : pf;
      const s = D.seq[`${lang}|${t}|${part}|${p}|${df}|${c}|${val("same")}`] || D.seq[`${lang}|${t}|${part}|${p}|${df}|${c}|0`];
      if (!s) continue;
      s.forEach((lines, i) => list.appendChild(seqBox(lang, t, part, i, lines)));
    }
  }
}
function val(id){ return document.getElementById(id).value; }
function seqBox(lang, t, part, i, lines){
  const box = document.createElement("div"); box.className = "seq";
  const head = document.createElement("div"); head.className = "head";
  const b = document.createElement("button"); b.textContent = "▶"; head.appendChild(b);
  head.appendChild(document.createTextNode(`${part}${part.startsWith("TALK") ? " (conversation)" : " " + (i + 1)}`));
  box.appendChild(head);
  const rows = [];
  lines.forEach((ln, j) => {
    const pick = {cur: ln};
    const r = document.createElement("div"); r.className = "ln";
    r.innerHTML = `<span class="who ${ln.who}">${ln.who === "driver" ? "D" : ln.who === "pax2" ? "P2" : "P"}</span>
      <span>${esc(ln.text)} ${ln.src ? "" : '<span class="miss">(no take)</span>'}<br><span style="color:#6c7486;font-size:11px">${ln.voice}</span></span>`;
    const rd = document.createElement("span"); rd.className = "redo";
    const cb = document.createElement("input"); cb.type = "checkbox";
    const cm = document.createElement("input"); cm.type = "text"; cm.placeholder = "comment";
    const k = () => lang + "/" + pick.cur.voice;
    cb.checked = k() in redo; cm.value = redo[k()] || "";
    cb.onchange = () => { if (cb.checked) redo[k()] = cm.value; else delete redo[k()]; out(); };
    cm.oninput = () => { if (cb.checked) { redo[k()] = cm.value; out(); } };
    rd.append(cb, document.createTextNode("redo"), cm); r.appendChild(rd);
    box.appendChild(r);
    if (ln.alt) {   // the couple's "pick a side": two driver answers, the game plays one
      const a = document.createElement("div"); a.className = "alt";
      a.innerHTML = `or: <label><input type="radio" name="alt${t}${part}${i}${j}"> ${esc(ln.alt.text)}</label>
        <label><input type="radio" checked name="alt${t}${part}${i}${j}"> first answer</label>`;
      const [r1, r2] = a.querySelectorAll("input");
      r1.onchange = () => pick.cur = ln.alt; r2.onchange = () => pick.cur = ln;
      box.appendChild(a);
    }
    let g = null;
    if (j < lines.length - 1) {
      g = document.createElement("div"); g.className = "gaprow";
      const rg = document.createElement("input"); rg.type = "range"; rg.min = -1.5; rg.max = 2.0; rg.step = 0.05;
      const lab = document.createElement("span");
      const show = () => { const v = gapOf(lang, pick.cur.voice); rg.value = v; lab.textContent = `pause ${(+v).toFixed(2)} s`;
        g.classList.toggle("changed", Math.abs(v - D.gap) > 0.001); };
      rg.oninput = () => { gaps[lang + "/" + pick.cur.voice] = +rg.value; show(); out(); };
      const tr = document.createElement("button"); tr.className = "ghost"; tr.textContent = "▶ from here";
      tr.onclick = () => playSeq(rows, j, lang);
      g.append(document.createTextNode("↓"), rg, lab, tr); show();
      box.appendChild(g);
    }
    rows.push({row: r, pick});
  });
  b.onclick = () => playSeq(rows, 0, lang);
  return box;
}
function esc(s){ return (s || "").replace(/&/g,"&amp;").replace(/</g,"&lt;"); }
function stopAll(){ if (playing) { playing.stop = true; if (playing.audio) playing.audio.pause(); document.querySelectorAll(".playing").forEach(e => e.classList.remove("playing")); playing = null; } }
function playSeq(rows, from, lang){
  stopAll();
  const run = {stop: false}; playing = run;
  const ln0 = rows.map(r => r.pick.cur);
  const gmax = Math.max(...ln0.map(l => D.gains[lang + "/" + l.voice] || 0));
  const step = (j) => {
    if (run.stop || j >= rows.length) { if (!run.stop) stopAll(); return; }
    document.querySelectorAll(".playing").forEach(e => e.classList.remove("playing"));
    rows[j].row.classList.add("playing");
    const ln = rows[j].pick.cur;
    const next = () => setTimeout(() => step(j + 1), Math.max(0, gapOf(lang, ln.voice)) * 1000);
    if (!ln.src) { setTimeout(next, 1200 + ln.text.length * 55); return; }
    const a = new Audio(ln.src); run.audio = a;
    a.volume = Math.min(1, Math.pow(10, ((D.gains[lang + "/" + ln.voice] || 0) - gmax) / 20));
    const g = gapOf(lang, ln.voice);
    if (g < 0) {   // the next line comes in early: start it |g| s before the end
      a.onloadedmetadata = () => setTimeout(() => { if (!run.stop) step(j + 1); }, Math.max(0, (a.duration + g) * 1000));
    } else a.onended = next;
    a.play();
  };
  step(from);
}
function out(){
  localStorage.setItem("dialogue_review", JSON.stringify({gaps, redo}));
  const l = [];
  for (const k of Object.keys(gaps).sort()) { const [lang, v] = k.split("/"); l.push(`GAP ${lang} ${v} ${gaps[k].toFixed(2)}`); }
  for (const k of Object.keys(redo).sort()) { const [lang, v] = k.split("/"); l.push(`REDO ${lang} ${v}` + (redo[k] ? `  # ${redo[k]}` : "")); }
  document.getElementById("res").value = l.join("\n");
}
function copyOut(){ navigator.clipboard.writeText(document.getElementById("res").value); document.getElementById("copied").textContent = "copied"; }
if (D.seq && ["en", "uk", "ru"].includes(location.hash.slice(1))) document.getElementById("lang").value = location.hash.slice(1);   // (dialogue_review.html#uk)
render();
out();
</script></body></html>
"""

if __name__ == "__main__":
    main()
