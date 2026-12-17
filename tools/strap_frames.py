"""Frame page of the Tourist's hands going through the backpack's straps, both bodies, two close cameras (the studio
film tools/render_pack.gd -- out --strap). Run from the project folder:
  python tools/strap_frames.py      -> export/acting/frames_tourist_strap.html (+ its folder of frames)
The numbers printed: where on the arm (2 = wrist, 3 = fingertips) it crosses the strap's loop, per 0.1 s."""
import glob, json, os, re, shutil, subprocess

GODOT = glob.glob(os.environ["LOCALAPPDATA"] + "/Microsoft/WinGet/Packages/GodotEngine.GodotEngine*/Godot_v4.7.2-stable_win64_console.exe")[0]
OUT = "export/acting/frames_tourist_strap"
FROM, LAST, FPS = 0.6, 3.5, 15      # s since the stairs start moving
RIDE = 3.0                          # s in the film when they do (1 s + LoadMoves.close_time)
LABELS = [[0.0, "hand draws back"], [0.7, "FIRST HAND: in through the strap"], [1.4, "pack up that arm, onto the shoulder"],
          [2.1, "second hand reaches back"], [2.4, "SECOND HAND: out through its strap"], [2.95, "strap up to the shoulder"]]

PAGE = r'''<!DOCTYPE html><html><head><meta charset="utf-8"><title>Tourist: the hands through the straps</title>
<style>
body{background:#16161c;color:#ddd;font:14px system-ui,sans-serif;margin:12px}
#grid{display:grid;grid-template-columns:repeat(4,1fr);gap:6px}
#grid figure{margin:0;position:relative}#grid img{width:100%;display:block;border-radius:4px}
#grid figcaption{position:absolute;left:8px;top:6px;background:#000a;padding:2px 6px;border-radius:3px;font-size:12px}
#bar{display:flex;gap:10px;align-items:center;margin:10px 0;position:sticky;top:0;background:#16161c;padding:6px 0;z-index:2}
#slider{flex:1}button{background:#333;color:#eee;border:1px solid #555;border-radius:4px;padding:5px 10px;cursor:pointer}
#t{min-width:170px;font-variant-numeric:tabular-nums}#note{width:100%;box-sizing:border-box;background:#222;color:#eee;border:1px solid #555;padding:6px;border-radius:4px}
#marks span{display:inline-block;width:6px;height:10px;margin-right:1px;background:#333;cursor:pointer}#marks span.c{background:#e8b03a}#marks span.on{outline:1px solid #fff}
#out{width:100%;height:90px;background:#111;color:#ccc;border:1px solid #444;margin-top:6px}
</style></head><body>
<div id="bar"><button id="prev">&#9664;</button><button id="play">Play</button><button id="next">&#9654;</button>
<input id="slider" type="range" min="0" max="%LAST%" value="0"><span id="t"></span>
<label><input type="checkbox" id="slow"> slow</label></div>
<div id="marks"></div>
<input id="note" placeholder="Comment on this frame (saved as you type)">
<div id="grid"></div>
<p><button id="copy">Copy comments</button> <span id="copied"></span></p><textarea id="out" readonly></textarea>
<p style="color:#888">Arrow keys step one frame (Shift = 5), Space plays. 
t = seconds since the first frame; the film runs in real time, "slow" is 1/4 speed. The camera on the neck is left off here so it does not hide the hand.</p>
<script>
const NAMES={m_0:"man, view 1",m_1:"man, view 2",f_0:"woman, view 1",f_1:"woman, view 2"};
const N=%N%, FPS=%FPS%, IDLE=0, VIEWS=%VIEWS%, KEY="frames_tourist_strap", LABELS=%LABELS%;
function what(v,k){let w="";for(const [f,l] of (LABELS[v]||[]))if(f<=k)w=l;return w;}
let store=null;try{store=window.localStorage;}catch(e){}
const notes=JSON.parse((store&&store.getItem(KEY))||"{}");
const grid=document.getElementById("grid"), s=document.getElementById("slider"), note=document.getElementById("note");
const imgs=VIEWS.map(v=>{const f=document.createElement("figure");const i=document.createElement("img");const c=document.createElement("figcaption");
 c.textContent=NAMES[v];f.append(i,c);grid.append(f);return [v,i];});
for(let k=0;k<N;k++){const m=document.createElement("span");m.title="#"+k;m.onclick=()=>go(k);document.getElementById("marks").append(m);}
// preload
for(let k=0;k<N;k++)for(const [v] of imgs){const p=new Image();p.src="frames_tourist_strap/"+v+"/"+String(k).padStart(4,"0")+".jpg";}
function lab(k){const t=((k-IDLE)/FPS).toFixed(1);const w=what(VIEWS[0],k);return "#"+k+"  t="+(k<IDLE?"":"+")+t+"s"+(k<IDLE?" (before)":"")+(w?"  "+w:"");}
function go(k){k=Math.max(0,Math.min(N-1,k));s.value=k;for(const [v,i] of imgs){i.src="frames_tourist_strap/"+v+"/"+String(k).padStart(4,"0")+".jpg";i.nextSibling.textContent=NAMES[v]+(what(v,k)?" - "+what(v,k):"");}
 document.getElementById("t").textContent=lab(k);note.value=notes[k]||"";
 document.querySelectorAll("#marks span").forEach((m,j)=>{m.className=(notes[j]?"c":"")+(j==k?" on":"");});}
function cur(){return +s.value;}
s.oninput=()=>go(cur());document.getElementById("prev").onclick=()=>go(cur()-1);document.getElementById("next").onclick=()=>go(cur()+1);
note.oninput=()=>{if(note.value.trim())notes[cur()]=note.value;else delete notes[cur()];if(store)store.setItem(KEY,JSON.stringify(notes));go(cur());};
let timer=null;const play=document.getElementById("play");
play.onclick=()=>{if(timer){clearInterval(timer);timer=null;play.textContent="Play";return;}
 play.textContent="Pause";timer=setInterval(()=>{if(cur()>=N-1)go(0);else go(cur()+1);},1000/FPS*(document.getElementById("slow").checked?4:1));};
document.addEventListener("keydown",e=>{if(e.target==note)return;const st=e.shiftKey?5:1;
 if(e.key=="ArrowRight"){go(cur()+st);e.preventDefault();}if(e.key=="ArrowLeft"){go(cur()-st);e.preventDefault();}if(e.key==" "){play.click();e.preventDefault();}});
document.getElementById("copy").onclick=()=>{const t=Object.keys(notes).map(Number).sort((a,b)=>a-b).map(k=>lab(k)+": "+notes[k]).join("\n");
 document.getElementById("out").value=t;navigator.clipboard.writeText(t).then(()=>document.getElementById("copied").textContent="copied");};
go(0);
</script></body></html>'''

shutil.rmtree(OUT, ignore_errors=True)
os.makedirs(OUT)
film = OUT + "/film.avi"
log = subprocess.run([GODOT, "--path", ".", "--write-movie", film, "--fixed-fps", "30", "--quit-after", "205", "--script",
                      "res://tools/render_pack.gd", "--", "out", "--strap"], capture_output=True, text=True, errors="replace")
text = log.stdout + log.stderr
for line in re.findall(r".*SCRIPT ERROR.*", text):
    print(line)
for who, t, rest in re.findall(r"\[thread\] (\d+) ([\d.]+) (.*)", text):
    if FROM <= float(t) <= LAST and round(float(t) * 30) % 3 == 0:
        print("man  " if who == "0" else "woman", t, rest)
views = ["m_0", "m_1", "f_0", "f_1"]
for v in views:
    os.makedirs(f"{OUT}/{v}")
    x, y = f"iw/2*{v[2]}+iw/2*0.14", "0" if v[0] == "m" else "ih/2"
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-ss", str(RIDE + FROM), "-t", str(LAST - FROM), "-i", film,
                    "-vf", f"fps={FPS},crop=iw/2*0.72:ih/2:{x}:{y}", "-start_number", "0", "-q:v", "2", f"{OUT}/{v}/%04d.jpg"], check=True)
os.remove(film)
n = min(len(os.listdir(f"{OUT}/{v}")) for v in views)
labels = [[max(0, round((t - FROM) * FPS)), w] for t, w in LABELS]
page = PAGE.replace("%N%", str(n)).replace("%LAST%", str(n - 1)).replace("%FPS%", str(FPS)).replace("%VIEWS%", json.dumps(views)) \
    .replace("%LABELS%", json.dumps({v: labels for v in views}))
open(OUT + ".html", "w", encoding="utf-8").write(page)
print(n, "frames ->", OUT + ".html")
