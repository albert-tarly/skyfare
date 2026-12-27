"""A player page for scenes rendered frame by frame (play, speed, scrub, step, notes): write("export/acting/x.html", title, scenes).
scenes = [{"id", "title", "who": [{"name", "frames": [[seconds, picture beside the page], ...]}, ...]}, ...]. Used by make_station_page.py, make_lap_page.py."""
import json
import os

PAGE = """<!doctype html><html lang=en><meta charset=utf-8><meta name=viewport content="width=device-width,initial-scale=1">
<title>__TITLE__</title><style>
body{background:#14161a;color:#ddd;font:16px system-ui;margin:0 auto;padding:16px;max-width:1400px}
h1{font-size:20px;margin:0 0 12px}button{background:#2a2e36;color:#eee;border:1px solid #444;border-radius:8px;padding:9px 14px;font:inherit;cursor:pointer}
button.on{background:#ffd23c;color:#111;border-color:#ffd23c}.row{display:flex;flex-wrap:wrap;gap:8px;align-items:center;margin:10px 0}
#v{display:grid;grid-template-columns:repeat(auto-fit,minmax(320px,1fr));gap:10px}figure{margin:0}
#v img{width:100%;height:auto;display:block;background:#000;border-radius:6px}figcaption{color:#999;font-size:14px;padding:4px 2px}
input[type=range]{width:100%;height:32px;accent-color:#ffd23c}#t{min-width:110px;font-variant-numeric:tabular-nums}
#n{flex:1;min-width:200px;background:#1d2026;color:#eee;border:1px solid #444;border-radius:8px;padding:9px;font:inherit}
textarea{width:100%;box-sizing:border-box;background:#1d2026;color:#eee;border:1px solid #444;border-radius:8px;padding:9px;font:inherit}
.k{color:#888;font-size:13px}</style>
<h1>__TITLE__</h1><div class=row id=tabs></div><div id=v></div>
<input type=range id=s min=0 step=1 aria-label="Moment in the scene">
<div class=row><button id=p>Play</button><button id=b aria-label="One frame back">&#9664; frame</button><button id=f aria-label="One frame on">frame &#9654;</button>
<span id=t></span><span id=sp></span><span class=k>Space = play / pause, arrows = one frame, 1-3 = scene</span></div>
<div class=row><input id=n placeholder="A note about this moment"><button id=a>Add note</button><button id=c>Copy notes</button></div>
<textarea id=o rows=5 placeholder="Your notes collect here"></textarea>
<script>
const S=__DATA__,$=i=>document.getElementById(i),SP=[.25,.5,1,2];let k=0,i=0,on=true,speed=1,last=0,acc=0,imgs=[];
const cache=S.map(s=>s.who.map(()=>[]));
function load(n){S[n].who.forEach((w,j)=>{if(!cache[n][j].length)cache[n][j]=w.frames.map(f=>{const m=new Image();m.src=f[1];return m})})}
function len(){return Math.max(...S[k].who.map(w=>w.frames.length))}
function time(n){const f=S[k].who[0].frames;return (f[Math.min(n,f.length-1)]||[0])[0]}
function draw(){S[k].who.forEach((w,j)=>{const m=cache[k][j][Math.min(i,w.frames.length-1)];if(m)imgs[j].src=m.src});
$('s').value=i;$('t').textContent=time(i).toFixed(2)+' / '+time(len()-1).toFixed(2)+' s';$('p').textContent=on?'Pause':'Play'}
function pick(n){k=n;i=0;acc=0;load(n);$('v').innerHTML='';imgs=S[n].who.map(w=>{const g=document.createElement('figure'),m=new Image(),c=document.createElement('figcaption');
m.alt=S[n].title+', '+w.name;m.src=w.frames[0][1];c.textContent=w.name;g.append(m,c);$('v').append(g);return m});$('s').max=len()-1;
[...$('tabs').children].forEach((b,j)=>b.classList.toggle('on',j==n));draw()}
function step(d){on=false;i=(i+d+len())%len();draw()}
function play(){on=!on;acc=0;draw()}
function rate(x){speed=x;[...$('sp').children].forEach((b,j)=>b.classList.toggle('on',SP[j]==x))}
S.forEach((s,n)=>{const b=document.createElement('button');b.textContent=s.title;b.onclick=()=>pick(n);$('tabs').append(b)});
SP.forEach(x=>{const b=document.createElement('button');b.textContent=x+'x';b.style.marginRight='6px';b.onclick=()=>rate(x);$('sp').append(b)});
$('p').onclick=play;$('b').onclick=()=>step(-1);$('f').onclick=()=>step(1);$('s').oninput=e=>{on=false;i=+e.target.value;draw()};
$('o').value=localStorage.__KEY__||'';$('o').oninput=()=>localStorage.__KEY__=$('o').value;
function note(){const x=$('n').value.trim();if(!x)return;$('o').value+=S[k].id+' '+time(i).toFixed(2)+' s: '+x+'\\n';$('n').value='';localStorage.__KEY__=$('o').value}
$('a').onclick=note;$('n').onfocus=()=>{on=false;draw()};
$('c').onclick=()=>{$('o').select();if(navigator.clipboard)navigator.clipboard.writeText($('o').value);else document.execCommand('copy')};
onkeydown=e=>{const x=e.target;if(x.id=='n'){if(e.key=='Enter')note();return}if(x.id=='o')return;
if(e.key==' '){e.preventDefault();play()}else if(e.key=='ArrowLeft'){e.preventDefault();step(-1)}else if(e.key=='ArrowRight'){e.preventDefault();step(1)}
else if('123'.includes(e.key)&&S[+e.key-1])pick(+e.key-1)};
function tick(t){const d=Math.min((t-last)/1000,.2);last=t;if(on){acc+=d*speed;const gap=time(1)-time(0)||.1;
while(acc>=gap){acc-=gap;const n=(i+1)%len();if(S[k].who.some((w,j)=>{const m=cache[k][j][Math.min(n,w.frames.length-1)];return m&&!m.complete})){acc=0;break}i=n;draw()}}
requestAnimationFrame(tick)}
rate(1);pick(0);requestAnimationFrame(tick);
</script></html>"""


def write(path, title, scenes):
    key = os.path.splitext(os.path.basename(path))[0].replace("-", "_") + "Notes"
    with open(path, "w", encoding="utf-8") as f:
        f.write(PAGE.replace("__TITLE__", title).replace("__KEY__", key).replace("__DATA__", json.dumps(scenes)))
    print(path)
