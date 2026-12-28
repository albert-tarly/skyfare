"""Pick the trailer's narrator: export/trailer_narrator.html (takes: tools/make_trailer_voice.py)."""
import json
import os

from make_trailer_voice import OUT, ROOT, VOICES, lines

ABOUT = {"chris": "man, charming, down-to-earth", "eric": "man, smooth, trustworthy (also one half of the game's couple)",
         "will": "man, young, relaxed optimist", "bella": "woman, professional, bright"}
page = """<!doctype html><html lang="en"><meta charset="utf-8"><title>Trailer narrator: pick a voice</title><style>
body{background:#14161c;color:#e4e6ea;font:16px/1.5 system-ui,sans-serif;max-width:820px;margin:0 auto;padding:24px 16px 90px}
section{border-top:1px solid #363b47;padding:16px 0}h1{font-size:25px}h2{font-size:19px;margin:0}.dim{color:#a3a9b5}
.l{display:flex;gap:12px;align-items:center;margin:6px 0}.l span{flex:1}button{background:#2a2f3b;color:inherit;border:1px solid #4a5162;border-radius:6px;padding:5px 12px;font:inherit;font-size:14px;cursor:pointer}
textarea{width:100%;box-sizing:border-box;background:#1d2029;color:inherit;border:1px solid #434a5a;border-radius:6px;padding:7px;font:inherit}
#bar{position:fixed;left:0;right:0;bottom:0;background:#1d2029;border-top:1px solid #434a5a;padding:11px;text-align:center}</style>
<h1>Who is Farewell's voice?</h1><p>The same seven lines by four voices. Pick one; note any line you want said differently.</p><div id="v"></div>
<div id="bar"><button id="c">Copy my pick</button></div><script>
const D=/*D*/,a=new Audio();let q=[];const nx=()=>{const s=q.shift();if(s){a.src=s;a.play()}};a.onended=()=>setTimeout(nx,350);
const K="trailer_narrator";let S={};try{S=JSON.parse(localStorage.getItem(K))||{}}catch(e){}const sv=()=>localStorage.setItem(K,JSON.stringify(S));
const u=(v,i)=>"trailer/narrator/"+v+"/nar_"+(i+1)+".mp3",el=(t,x)=>{const e=document.createElement(t);if(x)e.textContent=x;return e};
D.voices.forEach(([v,d])=>{const s=el("section"),h=el("h2"),r=el("input"),b=el("label");r.type="radio";r.name="v";r.checked=S.v===v;r.onchange=()=>{S.v=v;sv()};
b.append(r," "+v[0].toUpperCase()+v.slice(1));h.append(b);const p=el("p",d);p.className="dim";const all=el("button","Play all");all.onclick=()=>{q=D.lines.map((_,i)=>u(v,i));nx()};s.append(h,p,all);
D.lines.forEach((t,i)=>{const l=el("div"),x=el("button","Play");l.className="l";x.onclick=()=>{q=[u(v,i)];nx()};l.append(el("span",t),x);s.append(l)});
const c=el("textarea");c.placeholder="Comment";c.value=S["c"+v]||"";c.oninput=()=>{S["c"+v]=c.value;sv()};s.append(c);document.getElementById("v").append(s)});
document.getElementById("c").onclick=async e=>{const o=["narrator voice = "+(S.v||"none picked")];D.voices.forEach(([v])=>{if((S["c"+v]||"").trim())o.push(v+" # "+S["c"+v].trim())});await navigator.clipboard.writeText(o.join("\\n"));e.target.textContent="Copied"};
</script></html>"""
for v in VOICES:
    for i in range(len(lines())):
        assert os.path.exists(os.path.join(OUT, v, "nar_%d.mp3" % (i + 1))), (v, i + 1)
out = os.path.join(ROOT, "export", "trailer_narrator.html")
with open(out, "w", encoding="utf-8", newline="\n") as f:
    f.write(page.replace("/*D*/", json.dumps({"voices": [[v, ABOUT[v]] for v in VOICES], "lines": lines()})))
print(out)
