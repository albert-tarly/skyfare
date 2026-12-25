"""export/acting/talk.html: the talking faces filmed by tools/render_talk.gd, joined with their recordings, with a note per clip."""
import glob
import html
import os
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_lipsync as ls
from voice_loudness import ROOT, VOICE, ffmpeg

TALK = os.path.join(ROOT, "export", "acting", "talk")
WHO = {"exec": "Exec", "vip": "VIP woman, lipstick", "worker": "Worker, moustache", "elder_man": "Old-Timer, beard", "elder_woman": "Old-Timer woman",
       "partier": "Partier", "tourist": "Tourist woman", "streamer": "Streamer woman, lipstick", "driver_calm": "Driver, calm", "driver_rage_man": "Driver in a rage, man",
       "driver_rage_woman": "Driver in a rage, woman", "driver_yawn": "Driver yawning", "cop": "Police officer"}
LANGS = {"en": "English", "uk": "Ukrainian", "ru": "Russian"}


def main() -> None:
    clips = re.findall(r'^\t\["(\w+)", "(\w+)"', open(os.path.join(ROOT, "tools", "render_talk.gd"), encoding="utf-8").read(), re.M)
    exe = ffmpeg()
    ls.read_cops()
    rows = ls.captions()
    gain = dict(l.rstrip("\n").split("\t")[:2] for l in open(os.path.join(VOICE, "gain.txt"), encoding="utf-8") if "\t" in l)

    def join(job) -> str:
        lang, name, take = job
        out = os.path.join(TALK, "%s_%s.mp4" % (lang, name))
        frames = glob.glob(os.path.join(TALK, "frames", "%s_%s_*.jpg" % (lang, name)))
        if os.path.exists(out) and os.path.getmtime(out) > max(map(os.path.getmtime, frames)):
            return ""
        r = subprocess.run([exe, "-v", "error", "-y", "-framerate", "30", "-i", os.path.join(TALK, "frames", "%s_%s_%%04d.jpg" % (lang, name)),
                            "-i", os.path.join(VOICE, lang, take + ".mp3"), "-af", "volume=%sdB,apad" % gain.get(lang + "/" + take, "0"), "-shortest",
                            "-c:v", "libx264", "-crf", "20", "-g", "15", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "160k", "-movflags", "+faststart", out], capture_output=True, text=True)
        return r.stderr

    jobs = [(l, n, t) for l in LANGS for n, t in clips if glob.glob(os.path.join(TALK, "frames", "%s_%s_0000.jpg" % (l, n)))]
    with ThreadPoolExecutor(5) as ex:
        for j, e in zip(jobs, ex.map(join, jobs)):
            if e.strip():
                print(j, e)
    body = ""
    for l, title in LANGS.items():
        body += "<h2 id=%s>%s</h2><div class=grid>" % (l, title)
        for lang, n, t in jobs:
            if lang == l:
                f = "%s_%s.mp4" % (l, n)
                body += ('<div class=card><video controls playsinline preload=metadata src="talk/%s?v=%d#t=0.01"></video><b>%s</b><p>%s</p>'
                         '<div class=row><button data-s=1>Play</button><button data-s=0.5>Half speed</button><button data-t>Note this moment</button></div>'
                         '<textarea rows=2 data-n="%s %s" aria-label="Note: %s, %s" placeholder="what looks wrong"></textarea></div>') % (
                    f, int(os.path.getmtime(os.path.join(TALK, f))), WHO[n], html.escape(ls.caption(rows, l, t)) or "(a yawn, no words)", l, WHO[n], WHO[n], title)
        body += "</div>"
    page = PAGE.replace("@@BODY@@", body)
    open(os.path.join(ROOT, "export", "acting", "talk.html"), "w", encoding="utf-8").write(page)
    print("talk.html", len(jobs), "clips")


PAGE = """<!DOCTYPE html><html lang=en><head><meta charset=utf-8><meta name=viewport content="width=device-width,initial-scale=1"><title>Talking faces</title><style>
body{background:#14161c;color:#e8eaf0;font:16px/1.5 system-ui,sans-serif;margin:0;padding:20px;max-width:1500px}h2{margin:28px 0 10px}a{color:#f2b827}
.grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(min(100%,420px),1fr));gap:14px}.card{background:#1f232c;border-radius:8px;overflow:hidden;padding-bottom:10px}
video{width:100%;display:block;aspect-ratio:2;background:#000}.card b{display:block;padding:8px 10px 0}.card p{margin:0;padding:0 10px 8px;color:#b9bfcc}
.row{display:flex;flex-wrap:wrap;gap:8px;padding:0 10px 8px}button{font:inherit;min-height:42px;padding:8px 14px;border:0;border-radius:6px;background:#343b49;color:inherit;cursor:pointer}
textarea{box-sizing:border-box;width:calc(100% - 20px);margin:0 10px;padding:8px;background:#14161c;color:inherit;border:1px solid #444b5a;border-radius:6px;font:inherit}
.bar{position:sticky;bottom:0;background:#14161c;padding:12px 0}#c{background:#f2b827;color:#14161c}#o{display:none;width:100%;margin:8px 0 0}</style></head><body>
<h1>Talking faces</h1><p>Step 2 of the talking mouths: the same lines in three languages, with sound. Not in the game yet. Pause where something looks wrong and press "Note this moment"; at the end press Copy and paste it into the chat.</p>
<p><a href="#en">English</a> &nbsp; <a href="#uk">Ukrainian</a> &nbsp; <a href="#ru">Russian</a></p>@@BODY@@
<div class=bar><button id=c>Copy notes</button> <span id=s></span><textarea id=o rows=5 readonly aria-label="Notes to copy"></textarea></div><script>
const all=[...document.querySelectorAll('textarea[data-n]')],keep=i=>{try{localStorage['talk '+i.dataset.n]=i.value}catch(e){}};
for(const i of all){try{i.value=localStorage['talk '+i.dataset.n]||''}catch(e){}i.oninput=()=>keep(i)}
const vids=[...document.querySelectorAll('video')];for(const v of vids)v.onplay=()=>{for(const o of vids)if(o!==v)o.pause()};
for(const b of document.querySelectorAll('.card button'))b.onclick=()=>{const c=b.closest('.card'),v=c.querySelector('video');
if(b.dataset.s){v.playbackRate=+b.dataset.s;v.currentTime=0;v.play()}else{v.pause();const n=c.querySelector('textarea');n.value+=(n.value?'\\n':'')+'at '+v.currentTime.toFixed(1)+' s: ';keep(n);n.focus()}};
document.getElementById('c').onclick=async()=>{const t=all.filter(i=>i.value.trim()).map(i=>'talk '+i.dataset.n+': '+i.value.trim().replace(/\\n/g,'; ')).join('\\n')||'talk: all fine';
const s=document.getElementById('s'),o=document.getElementById('o');try{await navigator.clipboard.writeText(t);s.textContent='Copied'}catch(e){o.style.display='block';o.value=t;o.select();let ok=false;try{ok=document.execCommand('copy')}catch(e){}s.textContent=ok?'Copied':'Copy this text:'}}
</script></body></html>"""

if __name__ == "__main__":
    main()
