"""The 0.7.2 trailer's screenplay and its review page: export/trailer_screenplay.html.

The screenplay itself is SCENES below. Every take named there must exist in assets/audio/voice/en, and the
words must fit the scene's length (both checked here). Page: play each line, keep / change / cut a scene (the
running time follows), edit the narrator, comment, Copy -> lines to paste back to Claude.
Run:  python tools/make_screenplay_page.py
"""
import csv
import json
import os
import subprocess
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VOICE = os.path.join(ROOT, "assets", "audio", "voice", "en")
OUT = os.path.join(ROOT, "export", "trailer_screenplay.html")
WORDS_PER_S = 2.6   # narrator estimate, until he is recorded

CAST = [
    ("Driver (you)", "woman, tan skin, teal hair, so she stands out in every shot"),
    ("Exec", "man, East Asian, dark suit, coffee and headset"),
    ("Tourist", "woman, fair, auburn hair, camera and backpack"),
    ("Crown resident", "woman, deep brown skin, gloves and handbag"),
    ("Old-timer", "man, dark brown skin, grey hair, walking stick"),
    ("Couple", "two women, one fair and blond, one brown with black hair"),
    ("Streamer", "man, light olive skin, blond hair"),
    ("Night-shift worker", "woman, brown skin, work clothes"),
    ("Android", "woman's body, ring of light round the head"),
    ("Partier", "man, fair, punk clothes, glow necklace and bracelets"),
    ("Shady client", "man, tan, hood up, shades, sports bag"),
    ("Sky Patrol", "two officers in caps, one dark-skinned, one fair"),
]

# (title, clock, seconds, what we see, sound, [lines]); line = (who, take) or ("NARRATOR", text)
SCENES = [
    ("Good morning", "06:00", 9, "Black. A phone buzzes. The driver's room, grey smog behind the window. The bank app: LEASE -$600. Cut to the taxi's lights coming on in the garage.",
     "Phone buzz, hum of the room. No music yet.", [("NARRATOR", "Good morning, driver! Welcome to Farewell."), ("DRIVER", "self_dawn_1_f")]),
    ("The city", "06:10", 7, "The taxi swings out of the garage in one long curve, drops, levels out. The camera pulls back until the car is a yellow dot between towers.",
     "Engine rises, music starts on the turn.", [("NARRATOR", "Six hundred floors of opportunity. And you? You're your own boss.")]),
    ("The Exec", "08:10", 10, "Escalator slides out of a tower. He rides down with his coffee, gets in, never looks at her. Cab close-up for the line. Her half-face in the mirror.",
     "Beat locks in.", [("NARRATOR", "Meet inspiring people."), ("EXEC", "pax_exec_board_1_m")]),
    ("The Tourist", "09:40", 12, "Cab: she beams and raises the camera, flash. Outside: the nose tips down and the smog swallows the taxi. Red sonar ring shows walls that weren't there a second ago.",
     "Music goes muffled inside the smog.", [("TOURIST", "pax_tourist_board_2_f"), ("DRIVER", "self_smog_in_2_f")]),
    ("The Crown resident", "11:45", 10, "The taxi bursts out of the smog into hard sunlight over the Crown. Back seat: gloves, handbag upright on her knees.",
     "Music opens up, bright and clean.", [("CROWN RESIDENT", "pax_vip_talk2_1_f"), ("DRIVER", "pax_vip_talk2_2_d_f"), ("CROWN RESIDENT", "pax_vip_talk2_3_f")]),
    ("The Old-timer", "13:20", 9, "The one gentle moment. He leans on his stick, says goodbye, rides up the escalator into the yellow light. She watches him go.",
     "Music thins to one held note.", [("OLD-TIMER", "pax_elder_good_1_m")]),
    ("A hot meal", "13:45", 4, "She takes his advice: the taxi parks at the noodle bar, she eats at the little table over a 300-floor drop.",
     "Lanterns, slurp, traffic.", [("DRIVER", "self_tip_good_3_f")]),
    ("The Couple", "16:30", 10, "Both with arms folded, looking out of opposite windows. The driver's eyes flick to the mirror, then firmly back to the road.",
     "Beat returns, a little faster.", [("COUPLE 2", "pax_couple_talk1_1_p2_ff"), ("COUPLE 1", "pax_couple_talk1_2_ff"), ("DRIVER", "pax_couple_talk1_4_d_f")]),
    ("Rush hour", "18:00", 11, "Quick cuts. Streamer filming himself as a truck fills the windscreen; sparks along a wall. Worker in the same seat, same sparks, not even blinking. Doors, stairs, doors, stairs.",
     "Cuts land on the beat.", [("NARRATOR", "Every rider is a new friend!"), ("STREAMER", "pax_streamer_rough_1_m"), ("WORKER", "pax_worker_rough_1_f")]),
    ("Fuel", "19:10", 3, "Night is falling. She holds the hose at the filling station and yawns. Windows light up behind her.",
     "Pump, her yawn.", [("DRIVER", "driver_yawn_f")]),
    ("The Android", "19:30", 11, "Dark cab, lit by the ring round the android's head. It studies her. She doesn't turn round.",
     "Music almost stops: ring hum, slow bass.", [("ANDROID", "pax_android_talk2_1_f"), ("DRIVER", "pax_android_talk2_2_d_f"), ("ANDROID", "pax_android_talk2_3_f"), ("DRIVER", "pax_android_talk2_4_d_f")]),
    ("Don't punch the dashboard", "20:15", 9, "Empty cab, mirror fills the screen. Her face twists. She punches the dashboard: sparks. Silence. She breathes in, out.",
     "Music cuts dead on the hit.", [("DRIVER", "driver_rage_10_f"), ("NARRATOR", "And remember: smile!")]),
    ("The Partier", "21:05", 10, "Neon night. He sways down the escalator hugging the handrail, glowing, falls into the seat and looks around in wonder.",
     "Drunk, slowed-down version of the beat.", [("PARTIER", "pax_partier_board_3_m")]),
    ("The Shady client", "21:40", 6, "Hood, shades, sports bag beside him. A streetlight slides across his face.",
     "Low pulse. A siren far behind.", [("DRIVER", "pax_shady_talk2_1_d_f"), ("SHADY CLIENT", "pax_shady_talk2_2_m")]),
    ("Sky Patrol", "21:42", 20, "Red and blue on the cab ceiling. A cruiser pulls up behind. Pay / bribe / drive off: she picks DRIVE OFF. Four cruisers in formation down the avenue, sharp turns, traffic scattering. She drops into the smog; one cruiser follows, hits a wall and falls away burning.",
     "Full music, the loudest stretch of the trailer.", [("SKY PATROL", "cop_pull_over"), ("SHADY CLIENT", "pax_shady_police_2_m")]),
    ("Lost them", "21:50", 8, "Smog. A searchlight sweeps past, metres away. In the cruiser an officer knocks on the dead monitor. The lights go off, it lifts out. The taxi hangs in the dark.",
     "Music gone, heartbeat bass. The swear word is covered by a police radio squelch.", [("OFFICER", "cop_smog"), ("DRIVER", "self_lost_cops_1_f")]),
    ("Home", "22:00", 9, "The taxi backs into the garage. Fridge light on her face. She eats, then holds a cup of tea with both hands at the smog window.",
     "Warm, quiet, one soft chord.", [("DRIVER", "home_fridge_1_f")]),
    ("The telly", "22:20", 13, "She sits on the bed, elbow on knee, chin on hand, lit by the TV. The newsreader says it. She doesn't move, just answers.",
     "TV speaker sound.", [("TV NEWS", "home_tv_news_1"), ("DRIVER", "home_tv_1_f")]),
    ("Lights out", "22:30", 9, "She lies down. The picture fades with her eyes. In the dark, the friendly voice again.",
     "Room hum, then nothing.", [("DRIVER", "home_bed_1_f"), ("NARRATOR", "Sleep well, driver. We could never replace you.")]),
    ("Good morning, again", "06:00", 12, "The same phone buzz, the same frame as the very first shot. LEASE -$600. The door slides shut behind her. Hard cut to the neon SKYFARE: NEON DISPATCH logo flickering on. Under it: UPDATE 0.7.2.",
     "Phone buzz. Music slams back for the logo, cut off by the neon click.", [("NARRATOR", "Good morning, driver!"), ("DRIVER", "self_dawn_2_f")]),
]

QUESTIONS = [
    ("narrator", "Who is the narrator?", ["Farewell's cheerful company voice: everything he says is a lie the picture disproves (recommended)", "A deep, serious movie-trailer voice, lines rewritten to match", "No narrator, only the game's characters"]),
    ("music", "Music (the game has none yet)", ["Generate a few instrumental tracks with ElevenLabs for you to pick from, after I check the licence allows it (recommended)", "You supply a licensed track", "No music, only game sounds"]),
    ("swear", "The officer's \"I can't see shit\"", ["Cover the word with a radio squelch (recommended: safer for store pages)", "Leave it as recorded"]),
    ("format", "Picture", ["Wide 1920x1080 for YouTube and Steam (recommended)", "Tall 1080x1920 for phones", "Both, filmed separately"]),
]


def caption_table(lang="en"):
    with open(os.path.join(ROOT, "i18n", "strings.csv"), encoding="utf-8-sig") as f:
        k = ["en", "uk", "ru"].index(lang) + 1
        return {r[0].lower(): r[k] or r[1] for r in csv.reader(f) if len(r) > k}


def caption(take, table):
    """The CSV text of a take: its key without the speaker / couple suffix."""
    fixed = {"cop_smog": "cut_cop_smog", "driver_yawn_f": None}
    if take in fixed:
        return table[fixed[take]] if fixed[take] else "(...)"
    names = [take, take[:-2]]
    names += ["home_say_" + n[5:] for n in names if n.startswith("home_")]
    for n in names:
        if n in table:   # ("man|woman" in one cell: the take's suffix says who speaks)
            return table[n].split("|")[-1 if take.endswith("_f") else 0]
    raise SystemExit("no text in strings.csv for take " + take)


def length(take):
    path = os.path.join(VOICE, take + ".mp3")
    if not os.path.exists(path):
        raise SystemExit("missing take " + path)
    out = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", path],
                         capture_output=True, text=True, check=True)
    return float(out.stdout)


def main():
    table = caption_table()
    takes = sorted({t for s in SCENES for who, t in s[5] if who != "NARRATOR"})
    with ThreadPoolExecutor(8) as pool:
        secs = dict(zip(takes, pool.map(length, takes)))
    scenes = []
    for title, clock, dur, see, sound, lines in SCENES:
        rows, spoken = [], 0.0
        for who, t in lines:
            s = len(t.split()) / WORDS_PER_S if who == "NARRATOR" else secs[t]
            spoken += s
            rows.append({"who": who, "text": t if who == "NARRATOR" else caption(t, table), "take": "" if who == "NARRATOR" else t, "s": round(s, 1)})
        print("%-28s %3d s, spoken %4.1f%s" % (title, dur, spoken, "   <-- TOO LONG" if spoken > dur else ""))
        scenes.append({"title": title, "clock": clock, "dur": dur, "see": see, "sound": sound, "lines": rows})
    print("total %d s" % sum(s["dur"] for s in scenes))
    data = json.dumps({"scenes": scenes, "cast": CAST, "questions": QUESTIONS}, ensure_ascii=False).replace("</", "<\\/")
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write(PAGE.replace("/*DATA*/", data))
    print(OUT)


PAGE = r"""<!doctype html><html lang="en"><meta charset="utf-8"><title>Skyfare 0.7.2 trailer: screenplay</title>
<style>
body{background:#14161c;color:#e4e6ea;font:16px/1.5 system-ui,sans-serif;max-width:860px;margin:0 auto;padding:24px 16px 90px}
h1{font-size:26px;margin:0 0 6px}h2{font-size:20px;margin:34px 0 8px}h3{font-size:18px;margin:0}p{margin:8px 0}
.dim{color:#a3a9b5}.scene{border-top:1px solid #363b47;padding:18px 0}.scene.cut>*:not(.head):not(.pick){opacity:.35}
.head{display:flex;gap:12px;align-items:baseline;flex-wrap:wrap}.head .dim{margin-left:auto}.clock{color:#ffd447;font-variant-numeric:tabular-nums}
.line{display:grid;grid-template-columns:132px 1fr 76px;gap:10px;margin:8px 0;align-items:start}.who{font-size:13px;color:#8fc7ff;padding-top:3px}
.nar .who{color:#ffd447}button{background:#2a2f3b;color:inherit;border:1px solid #4a5162;border-radius:6px;padding:5px 11px;font:inherit;font-size:14px;cursor:pointer}
textarea{width:100%;box-sizing:border-box;background:#1d2029;color:inherit;border:1px solid #434a5a;border-radius:6px;padding:7px;font:inherit}
.pick{display:flex;gap:16px;margin:10px 0 6px;flex-wrap:wrap}label{cursor:pointer}.q label{display:block;margin:5px 0}
td{padding:4px 14px 4px 0;vertical-align:top}td:first-child{white-space:nowrap}
#bar{position:fixed;left:0;right:0;bottom:0;background:#1d2029;border-top:1px solid #434a5a;padding:11px 16px;display:flex;gap:16px;justify-content:center;align-items:center}
@media(max-width:560px){.line{grid-template-columns:1fr 76px}.who{grid-column:1/-1}}
</style><h1>Skyfare 0.7.2 trailer: screenplay</h1>
<p>One sixteen-hour shift, 06:00 to 22:00, with nine kinds of passenger and a couple who aren't speaking. A cheerful company voice promises a dream job while the picture shows the real one. It ends where it began.</p>
<p class="dim">The characters' lines are takes already in the game: press Play to hear them. The narrator is not recorded yet; edit his words freely. Lengths are planned, not final.</p>
<h2>Cast</h2><table id="cast"></table><h2>Scenes</h2><div id="scenes"></div><h2>Four decisions</h2><div id="qs"></div>
<h2>Anything else</h2><textarea id="all" rows="3" aria-label="General comment"></textarea>
<div id="bar"><span id="total"></span><button id="copy">Copy my review</button></div>
<script>
const D=/*DATA*/;const KEY="skyfare_trailer_072";let S={};try{S=JSON.parse(localStorage.getItem(KEY))||{}}catch(e){}
const save=()=>{localStorage.setItem(KEY,JSON.stringify(S));total()};const audio=new Audio();let queue=[];
const el=(t,c,x)=>{const e=document.createElement(t);if(c)e.className=c;if(x!==undefined)e.textContent=x;return e};
const next=()=>{const t=queue.shift();if(t){audio.src="../assets/audio/voice/en/"+t+".mp3";audio.play()}};audio.onended=next;
const play=l=>{queue=[...l];next()};
const pick=i=>S["p"+i]||"keep";
function total(){let s=0;D.scenes.forEach((c,i)=>{if(pick(i)!=="cut")s+=c.dur});document.getElementById("total").textContent="Running time "+Math.floor(s/60)+":"+String(s%60).padStart(2,"0")}
D.cast.forEach(c=>{const r=el("tr");r.append(el("td","",c[0]),el("td","dim",c[1]));document.getElementById("cast").append(r)});
D.scenes.forEach((c,i)=>{const b=el("section","scene"),h=el("div","head");h.append(el("span","clock",c.clock),el("h3","",(i+1)+". "+c.title),el("span","dim",c.dur+" s"));
b.append(h,el("p","",c.see),el("p","dim","Sound: "+c.sound));
c.lines.forEach((l,j)=>{const r=el("div","line"+(l.take?"":" nar"));r.append(el("div","who",l.who));
if(l.take){r.append(el("div","",l.text));const p=el("button","","Play");p.onclick=()=>play([l.take]);r.append(p)}
else{const k="n"+i+"_"+j,t=el("textarea");t.rows=2;t.value=S[k]??l.text;t.setAttribute("aria-label","Narrator, scene "+(i+1));t.oninput=()=>{S[k]=t.value;save()};r.append(t,el("span","dim","~"+l.s+" s"))}b.append(r)});
const p=el("div","pick");["keep","change","cut"].forEach(v=>{const a=el("label"),r=el("input");r.type="radio";r.name="p"+i;r.checked=pick(i)===v;r.onchange=()=>{S["p"+i]=v;b.classList.toggle("cut",v==="cut");save()};a.append(r," "+v);p.append(a)});
const ts=c.lines.filter(l=>l.take).map(l=>l.take);if(ts.length>1){const a=el("button","","Play all lines");a.onclick=()=>play(ts);p.append(a)}
b.classList.toggle("cut",pick(i)==="cut");const t=el("textarea");t.rows=1;t.placeholder="Comment";t.value=S["c"+i]||"";t.oninput=()=>{S["c"+i]=t.value;save()};b.append(p,t);document.getElementById("scenes").append(b)});
D.questions.forEach(q=>{const b=el("div","q");b.append(el("h3","",q[1]));q[2].forEach((o,n)=>{const a=el("label"),r=el("input");r.type="radio";r.name=q[0];r.checked=(S[q[0]]||0)===n;r.onchange=()=>{S[q[0]]=n;save()};a.append(r," "+o);b.append(a)});b.append(el("p"));document.getElementById("qs").append(b)});
const all=document.getElementById("all");all.value=S.all||"";all.oninput=()=>{S.all=all.value;save()};
function review(){const o=["TRAILER REVIEW"];D.scenes.forEach((c,i)=>{const m=(S["c"+i]||"").trim();if(pick(i)!=="keep"||m)o.push("scene "+(i+1)+" ("+c.title+") = "+pick(i)+(m?"  # "+m:""));
c.lines.forEach((l,j)=>{const n=S["n"+i+"_"+j];if(!l.take&&n!==undefined&&n!==l.text)o.push("narrator "+(i+1)+" = "+n)})});
D.questions.forEach(q=>o.push(q[0]+" = "+q[2][S[q[0]]||0]));if((S.all||"").trim())o.push("general # "+S.all.trim());return o.join("\n")}
document.getElementById("copy").onclick=async e=>{await navigator.clipboard.writeText(review());e.target.textContent="Copied";setTimeout(()=>e.target.textContent="Copy my review",1500)};total();
</script></html>"""

if __name__ == "__main__":
    main()
