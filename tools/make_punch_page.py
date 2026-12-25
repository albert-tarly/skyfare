"""Frames of tools/render_punch.gd -> export/acting/punch.html (player: the game's mirror on top, four sides under it, man / woman,
small / wide mirror, slow motion, frame by frame, a note per frame + Copy). Run by tools/punch_studio.ps1."""
import glob, json, os
O = "export/acting/"


def shots(d):
    return [f"punch/{d}/" + os.path.basename(p) for p in sorted(glob.glob(f"{O}punch/{d}/*.jpg"))]


D = {n: {"sides": shots(k), "small": shots(k + "_small"), "wide": shots(k + "_wide")} for k, n in (("m", "Man"), ("f", "Woman"))}
v = int(max(os.path.getmtime(O + p) for l in D.values() for s in l.values() for p in s))
h = '''<!doctype html><meta charset=utf-8><title>Driver's punch: studio</title><style>
body{background:#14161c;color:#e8e8ec;font:15px/1.5 system-ui;margin:20px auto;max-width:1400px;padding:0 16px}
button{background:#262a35;color:inherit;border:1px solid #3a4050;border-radius:6px;padding:6px 12px;margin:3px;cursor:pointer;font:inherit}
button.on{background:#f0b429;color:#111}img{width:100%;display:block;border-radius:8px}#r{width:100%}
#mi{margin:8px auto}h3{margin:14px 0 4px;font-size:15px;color:#aab;font-weight:600}
#t{width:100%;box-sizing:border-box;background:#1d2029;color:inherit;border:1px solid #3a4050;border-radius:6px;padding:8px;font:inherit}
#l{white-space:pre-wrap;color:#cde}.v{display:grid;grid-template-columns:repeat(4,1fr);text-align:center;color:#aab}</style>
<h2>Driver's punch: studio</h2><p>Space = play or pause, left and right arrows = one frame. The top picture is the mirror as the game draws it.</p>
<div><span id=w></span> &nbsp; <span id=z></span></div>
<img id=mi><input type=range id=r min=0 value=0><button id=pl></button><button id=s1>Full speed</button><button id=s2>Slow</button> <span id=n></span>
<h3>The same motion from four sides (the dark plate is the top panel)</h3>
<img id=im><div class=v><span>front</span><span>right side</span><span>three quarters</span><span>behind</span></div>
<h3>Note for this frame</h3><input id=t placeholder="pause on a frame and write what to change"><button id=c>Copy all notes</button><div id=l></div>
<script>const D=''' + json.dumps(D) + ''',V="?''' + str(v) + '''",HIT=18;let k="Man",m="small",i=0,play=true,slow=true,I={},N={};const $=x=>document.getElementById(x);
const KEY="punch"+V;try{N=JSON.parse(localStorage[KEY]||"{}")}catch(e){}
for(const a in D){I[a]={};for(const b in D[a])I[a][b]=D[a][b].map(s=>{const p=new Image;p.src=s+V;return p})}
function row(at,names,now,pick){at.innerHTML="";for(const a in names){const b=document.createElement("button");b.textContent=names[a];b.className=a==now?"on":"";b.onclick=()=>{pick(a);btn();show()};at.append(b)}}
function btn(){row($("w"),{Man:"Man",Woman:"Woman"},k,a=>k=a);row($("z"),{small:"Small mirror",wide:"Wide mirror"},m,a=>m=a);
$("s1").className=slow?"":"on";$("s2").className=slow?"on":"";$("pl").textContent=play?"Pause":"Play"}
const id=()=>k+", "+m+" mirror, frame "+(i+1);
function list(){$("l").textContent=Object.entries(N).map(([a,b])=>a+": "+b).join("\\n")}
function show(){$("im").src=I[k].sides[i].src;$("mi").src=I[k][m][i].src;$("mi").style.width=m=="small"?"75%":"100%";const c=D[k].sides.length;
$("r").max=c-1;$("r").value=i;$("n").textContent="frame "+(i+1)+" / "+c+(i==HIT?" (the hit)":"");if(document.activeElement!=$("t"))$("t").value=N[id()]||""}
function tick(){if(play){i=(i+1)%D[k].sides.length;show()}setTimeout(tick,slow?130:33)}
$("t").onfocus=()=>{play=false;btn();show()};
$("t").oninput=e=>{if(e.target.value)N[id()]=e.target.value;else delete N[id()];localStorage[KEY]=JSON.stringify(N);list()};
$("t").onkeydown=e=>{e.stopPropagation();if(e.key=="Enter")e.target.blur()};
$("c").onclick=()=>{navigator.clipboard.writeText($("l").textContent);$("c").textContent="Copied";setTimeout(()=>$("c").textContent="Copy all notes",1200)};
$("r").oninput=e=>{i=+e.target.value;play=false;$("t").blur();btn();show()};$("pl").onclick=()=>{play=!play;btn()};$("s1").onclick=()=>{slow=false;btn()};$("s2").onclick=()=>{slow=true;btn()};
onkeydown=e=>{const c=D[k].sides.length;if(e.key==" "){play=!play;e.preventDefault()}else if(e.key=="ArrowRight"||e.key=="ArrowLeft"){play=false;i=(i+(e.key=="ArrowRight"?1:-1)+c)%c;e.preventDefault()}btn();show()};
btn();list();show();tick()</script>'''
open(O + "punch.html", "w", encoding="utf-8").write(h)
print({k: {a: len(b) for a, b in l.items()} for k, l in D.items()})
