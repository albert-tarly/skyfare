"""Pick the trailer's music: export/trailer_music.html (tracks: tools/make_trailer_music.py)."""
import json
import os

from make_trailer_music import OUT, ROOT, STYLES

LABEL = {"synthwave": "Dark synthwave", "noir_jazz": "Noir jazz with electronic beats", "orchestral": "Orchestral trailer music", "breakbeat": "Gritty breakbeat"}
JUMPS = [["Start", 0], ["City 0:09", 9], ["Smog dive 0:35", 35], ["Rush hour 1:08", 68], ["Punch 1:36", 96], ["Police 1:55", 115], ["Home 2:23", 143], ["Lights out 2:45", 165], ["Logo 3:03", 183]]
PAGE = """<!doctype html><html lang="en"><meta charset="utf-8"><title>Trailer music: pick a track</title><style>
body{background:#14161c;color:#e4e6ea;font:16px/1.5 system-ui,sans-serif;max-width:820px;margin:0 auto;padding:24px 16px 90px}
section{border-top:1px solid #363b47;padding:16px 0}h1{font-size:25px}h2{font-size:19px;margin:0 0 8px}audio{width:100%}
button{background:#2a2f3b;color:inherit;border:1px solid #4a5162;border-radius:6px;padding:5px 12px;margin:6px 6px 6px 0;font:inherit;font-size:14px;cursor:pointer}
textarea{width:100%;box-sizing:border-box;background:#1d2029;color:inherit;border:1px solid #434a5a;border-radius:6px;padding:7px;font:inherit}
#bar{position:fixed;left:0;right:0;bottom:0;background:#1d2029;border-top:1px solid #434a5a;padding:11px;text-align:center}</style>
<h1>Which music?</h1><p>The buttons jump to roughly where each scene falls in the trailer. Under voices the music gets quieter by itself.</p><div id="v"></div>
<div id="bar"><button id="c">Copy my pick</button></div><script>
const D=/*D*/,K="trailer_music";let S={};try{S=JSON.parse(localStorage.getItem(K))||{}}catch(e){}const sv=()=>localStorage.setItem(K,JSON.stringify(S));
const el=(t,x)=>{const e=document.createElement(t);if(x)e.textContent=x;return e},all=[];
[...D.tracks,["none","None of these"]].forEach(([v,d])=>{const s=el("section"),h=el("h2"),r=el("input"),b=el("label");r.type="radio";r.name="v";r.checked=S.v===v;r.onchange=()=>{S.v=v;sv()};
b.append(r," "+d);h.append(b);s.append(h);if(v!=="none"){const a=el("audio");a.controls=true;a.preload="metadata";a.src="trailer/music/"+v+".mp3";a.onplay=()=>all.forEach(o=>o!==a&&o.pause());all.push(a);s.append(a);
D.jumps.forEach(([n,t])=>{const x=el("button",n);x.onclick=()=>{a.currentTime=t;a.play()};s.append(x)})}
const c=el("textarea");c.placeholder="Comment";c.value=S["c"+v]||"";c.oninput=()=>{S["c"+v]=c.value;sv()};s.append(c);document.getElementById("v").append(s)});
document.getElementById("c").onclick=async e=>{const o=["music = "+(S.v||"nothing picked")];[...D.tracks.map(t=>t[0]),"none"].forEach(v=>{if((S["c"+v]||"").trim())o.push(v+" # "+S["c"+v].trim())});await navigator.clipboard.writeText(o.join("\\n"));e.target.textContent="Copied"};
</script></html>"""
have = [[s, LABEL[s]] for s in STYLES if os.path.exists(os.path.join(OUT, s + ".mp3"))]
out = os.path.join(ROOT, "export", "trailer_music.html")
with open(out, "w", encoding="utf-8", newline="\n") as f:
    f.write(PAGE.replace("/*D*/", json.dumps({"tracks": have, "jumps": JUMPS})))
print(out, len(have), "tracks")
