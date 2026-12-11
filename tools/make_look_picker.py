"""Passenger look picker: export/look_picker.html.

For each passenger type (and the driver's menu) the owner ticks which character models, skin tones and
hair colours it may use; the photos come from tools/render_looks.gd (export/looks/<model>_s<skin>_h<hair>.png).
The page prints one line per type to paste back to Claude, e.g.
    EXEC | m: 2 | f: 8 | skin: 1,2,3,4,5,6 | hair: 0,1,2
Run:  python tools/make_look_picker.py
"""
import json
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "export", "look_picker.html")

MODELS = ["M_Casual_2", "M_Casual_Hoodie", "M_Suit", "M_Beach", "M_Punk", "M_Worker",
          "F_Casual", "F_Formal", "F_Suit", "F_Punk", "F_Worker"]
SKINS = ["model's own", "fair", "light olive", "tan", "brown", "dark brown", "deep brown"]
HAIRS = ["model's own", "black", "dark brown", "grey", "blond", "auburn",
         "pink", "electric blue", "green", "violet", "teal", "platinum"]
BRIEF = {
    "EXEC": "Executive: suit, phone glued to the ear, in a hurry.",
    "TOURIST": "Tourist: camera, map, amazed by everything.",
    "VIP": "VIP: Crown resident, rich, cold, expects service.",
    "PARTIER": "Partier: night out, drunk, loud (only at night).",
    "SHADY": "Shady: hood up, nervous, maybe followed.",
    "COUPLE": "Couple: two people on the back bench (any genders: see the couple's line below).",
    "ELDER": "Elder: old, slow, kind, tells stories.",
    "ANDROID": "Android: synthetic person, polite, literal.",
    "STREAMER": "Streamer: filming the ride, dares the driver.",
    "WORKER": "Worker: after a long shift, tired, flat.",
    "DRIVER": "The driver (new-career look picker in the menu).",
}


def current_types():
    """TYPES from scripts/passengers.gd: {type: {m: [..], f: [..]}}."""
    src = open(os.path.join(ROOT, "scripts", "passengers.gd"), encoding="utf-8").read()
    out = {}
    for t, m, f in re.findall(r'"(\w+)": \{"m": \[([\d, ]*)\], "f": \[([\d, ]*)\]', src):
        out[t] = {"m": [int(x) for x in m.split(",") if x.strip()],
                  "f": [int(x) for x in f.split(",") if x.strip()]}
    out["DRIVER"] = {"m": list(range(6)), "f": list(range(6, 11))}
    return out


def main():
    types = current_types()
    data = {"models": MODELS, "skins": SKINS, "hairs": HAIRS, "brief": BRIEF, "types": types}
    html = PAGE.replace("__DATA__", json.dumps(data, ensure_ascii=False))
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write(html)
    print("wrote", OUT)


PAGE = r"""<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><title>Skyfare: passenger looks</title>
<style>
body{font:14px/1.4 system-ui,sans-serif;background:#14161c;color:#e8eaf0;margin:0;padding:20px 28px 120px}
h1{font-size:22px;margin:0 0 4px} .sub{color:#9aa3b5;margin-bottom:18px}
.type{background:#1d2029;border:1px solid #2c3140;border-radius:10px;padding:14px 16px;margin:0 0 16px}
.type h2{font-size:17px;margin:0 0 2px;color:#ffd24d} .brief{color:#9aa3b5;margin-bottom:10px}
.row{display:flex;flex-wrap:wrap;gap:6px;align-items:center;margin:6px 0}
.lbl{width:120px;color:#9aa3b5}
.pick{border:2px solid #2c3140;border-radius:8px;cursor:pointer;padding:2px;background:#111}
.pick.on{border-color:#ffd24d}
.pick img{display:block;width:64px;height:80px;object-fit:cover;border-radius:5px}
.pick span{display:block;font-size:10px;text-align:center;color:#9aa3b5;width:64px;overflow:hidden;white-space:nowrap}
.chip{border:1px solid #3a4152;border-radius:14px;padding:3px 10px;cursor:pointer;user-select:none}
.chip.on{background:#ffd24d;color:#111;border-color:#ffd24d}
.sw{display:inline-block;width:12px;height:12px;border-radius:50%;margin-right:5px;vertical-align:-1px;border:1px solid #0006}
.preview{display:flex;flex-wrap:wrap;gap:4px;margin-top:8px}
.preview img{width:48px;height:60px;object-fit:cover;border-radius:4px}
.count{color:#9aa3b5;font-size:12px;margin-left:8px}
#out{position:fixed;left:0;right:0;bottom:0;background:#0d0f14;border-top:1px solid #2c3140;padding:10px 28px}
#out textarea{width:100%;height:70px;background:#111;color:#cfe;border:1px solid #2c3140;border-radius:6px;font:12px monospace}
button{background:#ffd24d;border:0;border-radius:6px;padding:6px 14px;font-weight:600;cursor:pointer}
</style></head><body>
<h1>Passenger looks</h1>
<div class="sub">For each passenger type tick the character models (men / women), skin tones and hair colours it may use.
Every ride picks one model, one skin tone and one hair colour at random from what is ticked. The preview row shows a sample.
When done, press <b>Copy</b> and paste the lines back to Claude.</div>
<div id="types"></div>
<div id="out"><div class="row"><b>Result</b><button onclick="copyOut()">Copy</button><span id="copied" class="count"></span></div>
<textarea id="res" readonly></textarea></div>
<script>
const D = __DATA__;
const SKINCOL = ["#888","#f5ccb0","#deab80","#c2875c","#94613d","#664026","#402617"];
const HAIRCOL = ["#888","#0d0a0a","#382112","#9e9e9e","#d9b366","#8c381a"];
const state = {};
const img = (m,s,h) => `looks/${m}_s${s}_h${h}.png`;
function build(){
  const root = document.getElementById("types");
  for (const t of Object.keys(D.brief)) {
    const cur = D.types[t] || {m:[],f:[]};
    state[t] = {models:new Set([...cur.m, ...cur.f]), skins:new Set([0,1,2,3,4,5,6]), hairs:new Set([0])};
    if (t === "ELDER") state[t].hairs = new Set([3]);
    const box = document.createElement("div"); box.className = "type";
    box.innerHTML = `<h2>${t}</h2><div class="brief">${D.brief[t]}</div>`;
    for (const [g, from, to] of [["Men",0,6],["Women",6,11]]) {
      const r = document.createElement("div"); r.className = "row";
      r.innerHTML = `<span class="lbl">${g}</span>`;
      for (let m = from; m < to; m++) {
        const p = document.createElement("div"); p.className = "pick" + (state[t].models.has(m) ? " on" : "");
        p.innerHTML = `<img src="${img(m,0,0)}"><span>${D.models[m]}</span>`;
        p.onclick = () => { toggle(state[t].models, m); p.classList.toggle("on"); refresh(t); };
        r.appendChild(p);
      }
      box.appendChild(r);
    }
    for (const [name, key, labels, cols] of [["Skin tones","skins",D.skins,SKINCOL],["Hair","hairs",D.hairs,HAIRCOL]]) {
      const r = document.createElement("div"); r.className = "row";
      r.innerHTML = `<span class="lbl">${name}</span>`;
      labels.forEach((l, i) => {
        const c = document.createElement("span"); c.className = "chip" + (state[t][key].has(i) ? " on" : "");
        c.innerHTML = `<span class="sw" style="background:${cols[i]}"></span>${l}`;
        c.onclick = () => { toggle(state[t][key], i); c.classList.toggle("on"); refresh(t); };
        r.appendChild(c);
      });
      box.appendChild(r);
    }
    const pv = document.createElement("div"); pv.className = "preview"; pv.id = "pv_" + t;
    box.appendChild(pv);
    root.appendChild(box);
    refresh(t);
  }
}
function toggle(set, v){ set.has(v) ? set.delete(v) : set.add(v); }
function refresh(t){
  const s = state[t], pv = document.getElementById("pv_" + t);
  pv.innerHTML = "";
  const ms = [...s.models].sort((a,b)=>a-b), ss = [...s.skins].sort(), hs = [...s.hairs].sort();
  let n = 0;
  for (const m of ms) for (const k of ss) for (const h of hs) {
    if (n++ >= 60) continue;
    const i = document.createElement("img"); i.src = img(m,k,h); i.title = `${D.models[m]} · ${D.skins[k]} · ${D.hairs[h]}`;
    pv.appendChild(i);
  }
  const c = document.createElement("span"); c.className = "count"; c.textContent = `${n} combinations` + (n > 60 ? " (first 60 shown)" : "");
  pv.appendChild(c);
  out();
}
function out(){
  const lines = [];
  for (const t of Object.keys(state)) {
    const s = state[t], ms = [...s.models].sort((a,b)=>a-b);
    lines.push(`${t} | m: ${ms.filter(m=>m<6).join(",")} | f: ${ms.filter(m=>m>=6).join(",")} | skin: ${[...s.skins].sort().join(",")} | hair: ${[...s.hairs].sort().join(",")}`);
  }
  document.getElementById("res").value = lines.join("\n");
}
function copyOut(){ navigator.clipboard.writeText(document.getElementById("res").value); document.getElementById("copied").textContent = "copied"; }
build();
</script></body></html>
"""

if __name__ == "__main__":
    main()
