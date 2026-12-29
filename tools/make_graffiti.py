"""The graffiti on the city's rooftops, lift houses and stops' doors: 16 made-up pieces in one picture.
    python tools/make_graffiti.py  -> assets/textures/graffiti.png (then --import; mipmaps stay on)
Sharp and rough (owner, 2026-12-29: the first, round ones were childish): 7 spiky "wildstyle" words, 5 one-colour marker
scrawls sprayed over older ones, 4 pictures. The letters are our own skeletons (L) cut from chisel-ended bars: no font.
Our own words and pictures only: no real writers' names, no brands, no swearing. Order = tile number, 4 per row
(tower_wall.gdshader, Deck.graffiti). Needs Edge or Chrome to draw.
"""
import json, os, subprocess, sys, tempfile, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "textures", "graffiti.png")
BROWSERS = (r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe", r"C:\Program Files\Microsoft\Edge\Application\msedge.exe",
            r"C:\Program Files\Google\Chrome\Application\chrome.exe")
CHROME = ["#ffffff", "#8d99a6", "#15181d", "#d9e0e6", "#6d7680"]
BLOOD = ["#ff3b2f", "#c1121f", "#5a0008", "#e01b24", "#7a0410"]
INK = ["#3a3f47", "#14161a", "#050506", "#23262c", "#08090a"]
ACID = ["#eaff3d", "#b6f000", "#4c7a00", "#c8ff1a", "#6fa800"]
# ["wild", word, fill, outline, rim, 3D side] / ["scrawl", word, ink, the older word under it, its ink] / ["pic", which]
TILES = [["wild", "SMOG", CHROME, "#050506", "#c1121f", "#5a0008"], ["scrawl", "FUME", "#0a0a0c", "RAZE", "#9aa3ab"],
         ["wild", "ВОВК", BLOOD, "#060304", "#e8edf0", "#1c1c20"], ["pic", "skull"],
         ["scrawl", "NO AIR", "#d3121e", "VOID", "#17181c"], ["wild", "TOXIK", ACID, "#070a02", "#0a0a0c", "#2c3a08"],
         ["wild", "RUIN", INK, "#e4e9ed", "#c1121f", "#8a0a14"], ["pic", "rat"],
         ["wild", "VOID", INK, "#c6ff1a", "#050506", "#33420a"], ["scrawl", "ДИМ", "#f1f4f6", "ACID", "#a10d18"],
         ["wild", "RAZE", BLOOD, "#050506", "#c6ff1a", "#2a0206"], ["pic", "eye"],
         ["scrawl", "KRYK", "#c6ff1a", "RUIN", "#101114"], ["wild", "ACID", CHROME, "#050506", "#c6ff1a", "#26300a"],
         ["scrawl", "13 FLOOR", "#0a0a0c", "SMOG", "#b0121c"], ["pic", "fist"]]
PAGE = r"""<!doctype html><style>body{margin:0;background:transparent}canvas{display:block}</style><canvas id=c width=2048 height=1024></canvas><script>
const T=TILES,g=c.getContext('2d');let s=11;const R=()=>(s=(s*16807)%2147483647)/2147483647,rr=(a,b)=>a+(b-a)*R();
const L={A:[[[0,1],[.5,0],[1,1]],[[.12,.68],[.98,.6]]],B:[[[.1,1],[.1,0],[.92,.2],[.15,.47],[1,.74],[.1,1]]],C:[[[1,.12],[.3,0],[0,.5],[.3,1],[1,.84]]],
D:[[[.1,0],[.1,1],[.72,.93],[1,.45],[.6,.03],[0,0]]],E:[[[1,0],[.1,.06],[.1,.94],[1,1]],[[.1,.5],[.85,.44]]],F:[[[1,0],[.1,.06],[.1,1]],[[.1,.5],[.85,.44]]],
G:[[[1,.14],[.35,0],[0,.5],[.35,1],[.98,.9],[.95,.5],[.5,.56]]],I:[[[.5,0],[.5,1]]],K:[[[.1,0],[.1,1]],[[1,0],[.15,.55],[1,1]]],L:[[[.1,0],[.1,.95],[1,1]]],
M:[[[0,1],[.15,0],[.5,.62],[.85,0],[1,1]]],N:[[[.05,1],[.1,0],[.9,1],[.95,0]]],O:[[[.5,0],[0,.45],[.45,1],[1,.55],[.5,0]]],R:[[[.1,1],[.1,0],[.95,.22],[.15,.5],[1,1]]],
S:[[[1,.1],[.3,0],[.05,.32],[.95,.64],[.7,1],[0,.9]]],T:[[[0,.06],[1,0]],[[.52,0],[.45,1]]],U:[[[0,0],[.1,.88],[.5,1],[.9,.85],[1,0]]],V:[[[0,0],[.5,1],[1,0]]],
X:[[[0,0],[1,1]],[[1,0],[0,1]]],Y:[[[0,0],[.5,.5]],[[1,0],[.35,1]]],Z:[[[0,.06],[1,0],[0,1],[1,.94]]],'И':[[[.05,0],[.1,1],[.9,0],[.95,1]]],
'Д':[[[.05,.86],[.4,0],[.82,.05],[.88,.84]],[[-.08,.86],[1.1,.8]]],'1':[[[.2,.25],[.6,0],[.55,1]]],'3':[[[.05,.05],[.95,0],[.45,.42],[1,.7],[.05,1]]]};
L['В']=L.B;L['О']=L.O;L['К']=L.K;L['М']=L.M;
const wide=ch=>ch==' '?.45:ch=="I"||ch=="1"?.52:ch=='M'||ch=='М'?1.15:.95;
// The points of a word's bars. Each: a chisel-ended blade from a to b, longer and sharper where a stroke ends.
function word(t,h,w,gap,lean,wob){let x=0,out=[];for(const ch of t){const W=wide(ch)*h*.78;if(L[ch]){const up=wob?rr(-.09,.09)*h:0,k=wob?rr(.94,1.14):1,tilt=wob?rr(-.1,.1):0;
 for(const line of L[ch]){const P=line.map(([a,b])=>{let X=a*W-W/2,Y=(b-.5)*h*k;[X,Y]=[X*Math.cos(tilt)-Y*Math.sin(tilt),X*Math.sin(tilt)+Y*Math.cos(tilt)];return[x+W/2+X-Y*lean,Y+up]});
  const shut=Math.hypot(P[0][0]-P[P.length-1][0],P[0][1]-P[P.length-1][1])<2;out.push({P,shut})}}x+=W+gap*h}
 const all=out.flatMap(o=>o.P),x0=Math.min(...all.map(p=>p[0])),x1=Math.max(...all.map(p=>p[0]));out.forEach(o=>o.P=o.P.map(p=>[p[0]-(x0+x1)/2,p[1]]));return{out,span:x1-x0}}
function blade(a,b,w,s0,s1){const d=Math.hypot(b[0]-a[0],b[1]-a[1]),u=[(b[0]-a[0])/d,(b[1]-a[1])/d],n=[-u[1],u[0]],p=(o,al,ac)=>[o[0]+u[0]*al+n[0]*ac,o[1]+u[1]*al+n[1]*ac];
 return[p(a,-s0,-w*.5),p(a,w*.25*(s0>w?-.6:.3),w*.5),p(b,s1,w*.5),p(b,-w*.25*(s1>w?-.6:.3),-w*.5)]}
function blades(o,w,spike){const q=[];for(const{P,shut}of o)for(let i=0;i<P.length-1;i++){const a=!shut&&i==0,b=!shut&&i==P.length-2;q.push(blade(P[i],P[i+1],w*(i%2?.86:1.08),a?spike*rr(.7,1.5):w*.45,b?spike*rr(.7,1.5):w*.45))}return q}
const path=q=>{const p=new Path2D;for(const P of q){let A=0;P.forEach((v,i)=>{const z=P[(i+1)%P.length];A+=v[0]*z[1]-z[0]*v[1]});const S=A<0?[...P].reverse():P;S.forEach((v,i)=>i?p.lineTo(...v):p.moveTo(...v));p.closePath()}return p};
function arrow(P,Q,w){const a=Math.atan2(Q[1]-P[1],Q[0]-P[0]),f=(d,e)=>[Q[0]+Math.cos(a)*d-Math.sin(a)*e,Q[1]+Math.sin(a)*d+Math.cos(a)*e];return[f(w*1.5,0),f(-w*.45,w*1.05),f(0,w*.3),f(0,-w*.3),f(-w*.45,-w*1.05)]}
function spray(col,n,rx,ry){g.fillStyle=col;for(let i=0;i<n;i++){const u=R()*6.3,v=Math.sqrt(R())*1.15;g.globalAlpha=rr(.15,.6);g.beginPath();g.arc(Math.cos(u)*v*rx,Math.sin(u)*v*ry,Math.pow(R(),3)*3.4+.5,0,7);g.fill()}g.globalAlpha=1}
function drips(col,xs,y,w){g.strokeStyle=col;g.lineCap='round';for(const x of xs){const l=rr(14,58),k=w*rr(.6,1.2);g.lineWidth=k;g.beginPath();g.moveTo(x,y);g.lineTo(x+rr(-1,1),y+l);g.stroke();g.lineWidth=k*1.5;g.beginPath();g.moveTo(x,y+l);g.lineTo(x,y+l+.1);g.stroke()}g.lineCap='butt'}
function bands(f,y0,y1){const a=g.createLinearGradient(0,y0,0,y1);[0,.42,.52,.56,1].forEach((o,i)=>a.addColorStop(o,f[i]));return a}
function wild(t,fill,line,rim,side){g.lineJoin='miter';g.miterLimit=5;let h=142,W=word(t,h,0,.0,.2,1);const k=Math.min(1.25,352/W.span);W.out.forEach(o=>o.P=o.P.map(p=>[p[0]*k,p[1]]));
 const w=27,q=blades(W.out,w,34),ends=W.out.filter(o=>!o.shut),A=ends[0],Z=ends[ends.length-1];
 if(A)q.push(arrow(A.P[1],[A.P[0][0]+(A.P[0][0]-A.P[1][0])*.16,A.P[0][1]+(A.P[0][1]-A.P[1][1])*.1],w));if(Z&&Z!=A){const n=Z.P.length;q.push(arrow(Z.P[n-2],[Z.P[n-1][0]+(Z.P[n-1][0]-Z.P[n-2][0])*.14,Z.P[n-1][1]+(Z.P[n-1][1]-Z.P[n-2][1])*.06],w))}
 // shards flying off, and a long slash underneath
 for(let i=0;i<9;i++){const x=rr(-215,215),y=(R()<.5?-1:1)*rr(74,104),a=rr(-.7,.1),l=rr(14,42);q.push([[x,y],[x+Math.cos(a)*l,y+Math.sin(a)*l],[x+Math.cos(a)*l*.35+4,y+Math.sin(a)*l*.35+8]])}
 q.push([[-225,96],[40,74],[228,66],[60,88]]);
 const p=path(q);
 g.save();g.shadowColor=rim;g.shadowBlur=26;g.strokeStyle=rim;g.lineWidth=34;g.globalAlpha=.55;g.stroke(p);g.restore();
 g.strokeStyle=rim;g.lineWidth=25;g.stroke(p);
 for(let i=13;i>0;i--){g.save();g.translate(-i*1.1,i*1.2);g.strokeStyle=i>11?line:side;g.lineWidth=i>11?14:9;g.stroke(p);g.fillStyle=side;g.fill(p);g.restore()}
 g.strokeStyle=line;g.lineWidth=14;g.stroke(p);g.fillStyle=bands(fill,-72,72);g.fill(p);
 // inside the letters: hard slashes of light and dark, a lit upper edge, scratches
 g.save();g.clip(p);for(let i=0;i<16;i++){const x=rr(-230,230);g.globalAlpha=rr(.25,.6);g.fillStyle=i%2?fill[0]:fill[2];g.beginPath();g.moveTo(x,-90);g.lineTo(x+rr(5,16),-90);g.lineTo(x-52,95);g.fill()}
 g.globalAlpha=.9;g.translate(3,4);g.strokeStyle=fill[0];g.lineWidth=2.6;g.stroke(p);g.restore();
 for(const b of blades(W.out,5,8).filter(()=>R()<.45)){g.fillStyle=line;g.globalAlpha=.75;g.fill(path([b]))}g.globalAlpha=1;
 drips(line,[rr(-170,-90),rr(-60,0),rr(20,90),rr(100,170)],72,5);spray(rim,150,235,105)}
// A tag in fast strokes of a chisel marker.
function hand(t,ink,h,w,maxw,flourish){const W=word(t,h,0,.07,.34,1),k=Math.min(1,maxw/W.span);g.save();g.scale(k,1);g.fillStyle=ink;
 for(const{P}of W.out){for(let i=0;i<P.length-1;i++){const a=i==0,b=i==P.length-2;g.fill(path([blade(P[i],P[i+1],w*rr(.75,1.25),a?rr(6,26):3,b?rr(12,46):3)]))}}
 if(flourish){const x=W.span/2;g.fill(path([[[-x-34,h*.78],[x*.3,h*.6],[x+52,h*.5],[x*.2,h*.7]],[[x+52,h*.5],[x+10,h*.78],[x+2,h*.72]]]));
  const y=-h*.72;g.fill(path([blade([-x-6,y],[-x+4,y-34],w*.6,2,5),blade([-x+4,y-34],[-x+17,y-10],w*.6,2,2),blade([-x+17,y-10],[-x+30,y-38],w*.6,2,5),blade([-x+30,y-38],[-x+42,y-10],w*.6,2,2),blade([-x+42,y-10],[-x+56,y-34],w*.6,2,5),blade([-x+56,y-34],[-x+60,y],w*.6,2,2),blade([-x-6,y],[-x+62,y-3],w*.6,8,14)]))}g.restore()}
function scrawl(t,ink,old,oink){g.save();g.globalAlpha=.42;g.translate(rr(-14,14),rr(-20,8));g.rotate(rr(.03,.1));hand(old,oink,150,24,430,0);g.restore();
 g.save();g.rotate(rr(-.12,-.05));g.shadowColor=ink;g.shadowBlur=9;hand(t,ink,118,15,350,1);g.restore();drips(ink,[rr(-160,-110),rr(-60,-30),rr(0,60),rr(80,150)],52,4.5);spray(ink,120,225,95)}
const poly=(...n)=>{const o=[];for(let i=0;i<n.length;i+=2)o.push([n[i],n[i+1]]);return o},mir=P=>P.map(([x,y])=>[-x,y]);
function shape(q,fill,line,rim){const p=path(q);g.lineJoin='miter';g.miterLimit=6;g.strokeStyle=rim;g.lineWidth=24;g.stroke(p);g.strokeStyle=line;g.lineWidth=13;g.stroke(p);g.fillStyle=fill;g.fill(p)}
const cut=(col,...q)=>{g.fillStyle=col;g.fill(path(q))};const both=(col,P)=>cut(col,P,mir(P));
const PIC={skull(){const b='#050506',r='#c1121f',a='#c6ff1a';
 for(let i=0;i<13;i++){const u=-Math.PI*(i+.5)/13,l=i%2?112:138;cut(r,[[Math.cos(u-.09)*70,Math.sin(u-.09)*66-12],[Math.cos(u)*l*1.25,Math.sin(u)*l*.82-12],[Math.cos(u+.09)*70,Math.sin(u+.09)*66-12]])}
 shape([poly(-62,-78,-20,-98,24,-96,66,-74,84,-22,72,26,46,44,34,70,-34,70,-46,44,-72,26,-84,-22)],bands(['#ffffff','#cfd6dc','#8d99a6','#e3e8ec','#7b8590'],-98,70),b,r);
 both(b,poly(8,-10,76,-44,70,8,34,20,12,10));both(a,poly(22,-8,64,-30,60,2,34,10));both(b,poly(38,-15,46,-19,44,5,37,6));
 cut(b,poly(-8,12,0,-4,8,12,0,18));
 shape([poly(-30,26,30,26,40,58,20,92,-20,92,-40,58)],'#23262c',b,b);for(const x of[-18,-6,6,18])cut('#8d99a6',poly(x-3,44,x+3,44,x+2,80,x-2,80));
 for(const z of[-1,1]){const f=P=>z<0?mir(P):P;shape([f(poly(44,34,96,20,118,58,72,88,46,70))],'#3a3f47',b,b);cut(r,f(poly(66,42,94,34,104,56,74,72)));cut(b,f(poly(72,46,92,40,76,68)))}
 cut(b,poly(-6,-96,6,-66,-10,-58,8,-32,-2,-60,12,-68));drips(b,[-64,-22,26,72],78,5);spray(r,130,180,105)},
rat(){const b='#050506',r='#d3121e';g.translate(-6,6);
 shape([poly(-178,40,-150,2,-120,-14,-112,-70,-84,-96,-66,-62,-30,-72,-6,-104,18,-70,14,-46,70,-24,120,2,160,10,150,28,96,30,58,26,112,56,60,72,8,62,-44,80,-118,74),],bands(['#9aa3ab','#4d545c','#1b1e22','#3a3f47','#101114'],-104,80),b,r);
 cut(r,poly(28,-22,66,-10,42,2,24,-6));cut('#fff',poly(40,-14,50,-11,44,-6));cut(b,poly(18,-36,78,-14,60,-16,20,-26));
 cut(b,poly(154,10,166,8,158,26,144,24));cut('#5a0008',poly(24,30,146,28,100,36,112,56,58,64,20,48));
 for(const[x,l]of[[140,26],[126,19],[108,15],[90,13],[72,12]])cut('#f4f1e2',poly(x-6,27,x+6,27,x-1,27+l));for(const[x,l]of[[104,18],[86,14],[68,12],[50,12]])cut('#f4f1e2',poly(x-5,60,x+6,58,x+2,58-l));
 g.strokeStyle='#e4e9ed';g.lineWidth=3;for(const[a,d]of[[-14,-34],[-2,-14],[12,6]]){g.beginPath();g.moveTo(112,10+a*.4);g.lineTo(70+d,-10+a*2.6);g.stroke()}
 cut(b,poly(-104,-62,-86,-80,-76,-56,-92,-44));cut(b,poly(-22,-62,-6,-86,6,-62,-6,-52));for(let i=0;i<9;i++){const x=-160+i*20;cut(b,poly(x,30+i%3*8,x+22,16+i%3*10,x+6,40+i%3*8))}
 drips(r,[60,92,112],64,5);drips(b,[-110,-40],78,5);spray(r,120,210,100)},
eye(){const b='#050506',r='#c1121f',a='#c6ff1a',lash=[];
 for(let i=0;i<11;i++){const x=-150+i*30,l=i%2?34:58,y=-Math.sqrt(Math.max(0,1-(x/175)**2))*58;lash.push(poly(x-11,y+8,x+x*.22,y-l,x+11,y+8));if(i%2)lash.push(poly(x-8,-y-6,x+x*.15,-y+30,x+8,-y-6))}
 shape([...lash,poly(-206,14,-110,-46,0,-66,110,-46,206,-14,110,46,0,62,-110,44)],b,b,r);cut('#e4e9ed',poly(-170,8,-90,-34,0,-48,92,-34,172,-8,92,34,0,46,-90,32));
 cut(r,poly(0,-48,36,-38,54,0,36,38,0,47,-36,38,-54,0,-36,-38));cut(a,poly(0,-40,26,-28,38,0,26,28,0,38,-26,28,-38,0,-26,-28));cut(b,poly(0,-46,13,0,0,46,-13,0));cut('#fff',poly(14,-26,28,-18,18,-10));
 g.strokeStyle=r;g.lineWidth=3.5;for(const P of[[-158,6,-120,-4,-104,8,-64,-4],[-130,18,-98,14,-84,24,-58,12],[158,-6,122,4,102,-10,62,2],[126,18,96,12,82,22,56,14]]){g.beginPath();g.moveTo(P[0],P[1]);for(let i=2;i<8;i+=2)g.lineTo(P[i],P[i+1]);g.stroke()}
 cut(b,poly(70,-70,58,-34,76,-20,54,8,72,20,48,62,62,20,42,8,64,-20,46,-36));drips(r,[-40,-6,22,60],50,7);spray(b,130,220,100)},
fist(){const b='#050506',r='#c1121f',a='#c6ff1a',s=bands(['#ffffff','#b5bec6','#5b646d','#cfd6dc','#6d7680'],-50,96);
 for(let i=0;i<16;i++){const u=i/16*6.283+.1,l=i%2?150:205;cut(r,[[Math.cos(u-.07)*80,Math.sin(u-.07)*50],[Math.cos(u)*l,Math.sin(u)*l*.5],[Math.cos(u+.07)*80,Math.sin(u+.07)*50]])}
 shape([poly(-66,-34,64,-40,76,-4,68,40,40,60,44,104,-42,104,-46,62,-72,34,-78,0)],s,b,r);
 for(const x of[-34,0,33])cut(b,poly(x-3,-38,x+4,-38,x+5,6,x-1,18,x-5,6));cut(b,poly(-72,14,-10,22,44,8,70,22,40,20,-6,34,-50,28));cut(b,poly(-46,62,-20,58,34,64,-16,68));
 for(const x of[-52,-18,16,48])cut('#fff',poly(x-9,-26,x+7,-28,x+2,-22));
 shape([poly(-70,-50,-86,-104,-48,-76,-30,-116,-6,-78,16,-120,34,-78,66,-110,62,-54)],a,b,b);cut(b,poly(-58,-60,54,-64,52,-59,-58,-55));drips(b,[-34,-4,30],102,5);spray(r,120,200,100)}};
T.forEach((t,i)=>{g.save();g.beginPath();g.rect(i%4*512+3,(i>>2)*256+3,506,250);g.clip();g.translate(i%4*512+256,(i>>2)*256+122);
 if(t[0]=="wild"){g.scale(.83,.83);g.rotate(rr(-.05,.01));wild(...t.slice(1))}else if(t[0]=='scrawl')scrawl(...t.slice(1));else{g.scale(.92,.92);PIC[t[1]]()}
 // worn: scratches and flecks down to the wall
 g.globalCompositeOperation='destination-out';for(let k=0;k<70;k++){g.globalAlpha=rr(.3,.9);const x=rr(-240,240),y=rr(-115,115);g.beginPath();g.moveTo(x,y);g.lineTo(x+rr(2,9),y+rr(-3,3));g.lineTo(x+rr(-3,4),y+rr(1,6));g.fill()}
 g.restore()});</script>"""


def main():
    exe = next((b for b in BROWSERS if os.path.exists(b)), None)
    if not exe:
        sys.exit("needs Edge or Chrome")
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as d:
        page = os.path.join(d, "g.html")
        open(page, "w", encoding="utf8").write('<meta charset="utf-8">' + PAGE.replace("TILES", json.dumps(TILES, ensure_ascii=False)))
        shot = os.path.join(d, "g.png")
        subprocess.run([exe, "--headless", "--disable-gpu", f"--user-data-dir={d}\\p", "--window-size=2048,1024", "--virtual-time-budget=3000",
                        "--hide-scrollbars", "--default-background-color=00000000", f"--screenshot={shot}", "file:///" + page.replace("\\", "/")],
                       stderr=subprocess.DEVNULL, timeout=60)
        for _ in range(100):
            if os.path.exists(shot):
                break
            time.sleep(0.1)
        if not os.path.exists(shot):
            sys.exit("NOT MADE: the old picture stays")
        open(OUT, "wb").write(open(shot, "rb").read())
    print(OUT, os.path.getsize(OUT))


main()
