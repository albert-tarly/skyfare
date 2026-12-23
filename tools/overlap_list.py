"""The list of places where a hand or arm is inside something, with pictures, for the owner to check.
python tools/overlap_list.py <cab logs dir> [<stairs logs dir>]   (logs = <TYPE>_<m|f>.txt from --hand-check at 6 fps)
-> export/acting/overlaps.html. Frame numbers = the frame pages' (export/acting/frames_<type>_lines_<m|f>.html, both cameras)."""
import glob, html, json, math, os, re, sys

A = "export/acting"
LEAST = 2.5          # cm: less is only touching
LONG, DEEP = 3, 5.0  # measured frames; or this deep, however short
GAP = 14             # page frames between two hits that still count as one moment
NAMES = {"trunk": "the body", "leg.L": "the left leg", "leg.R": "the right leg", "arm.L": "the left arm", "arm.R": "the right arm",
    "head": "the head", "seat": "the seat", "seat-bag": "the bag / box on the seat", "door": "the car door",
    "other-trunk": "the partner's body", "other-arm.L": "the partner's left arm", "other-arm.R": "the partner's right arm",
    "other-leg.L": "the partner's left leg", "other-leg.R": "the partner's right leg", "other-head": "the partner's head"}
LIMBS = {"hand": "hand", "forearm": "forearm", "arm": "upper arm"}
SHOTS = {"14": ((-0.2, 0.5, 0.0), (0.24, 0.0, 0.8)), "15": ((0.27, 0.62, 0.0), (0.27, 0.0, 0.8))}   # acting_demo.gd STILL_SHOTS


def own(w):
    return "driver" if w.endswith("_D") or w.startswith("SELF_") else w


def const(path, name):
    return float(re.search(r"const " + name + r" := (-?[\d.]+)", open(path, encoding="utf-8").read())[1])


MOVE = (0.0, -const("scripts/taxi_interior.gd", "BENCH_DROP"), const("scripts/taxi_interior.gd", "BENCH_BACK"))


def dot(a, b): return sum(p * q for p, q in zip(a, b))
def sub(a, b): return [p - q for p, q in zip(a, b)]
def cross(a, b): return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]
def unit(a): return [c / math.sqrt(dot(a, a)) for c in a]


def project(cam, p, fov):
    """Where the car-space point p falls on that camera's picture: x, y in 0..1."""
    e, t = SHOTS[cam]
    f = unit(sub([t[i] + MOVE[i] for i in range(3)], e))
    r = unit(cross(f, [0, 1, 0]))
    u = cross(r, f)
    d = sub(p, e)
    z = dot(d, f)
    if z < 0.05:
        return None
    k = 1 / math.tan(math.radians(fov) / 2)
    return 0.5 + dot(d, r) / z * k * 9 / 16 / 2, 0.5 - dot(d, u) / z * k / 2


def read(path):
    labels, hits = [], []
    for l in open(path, encoding="utf8", errors="replace"):
        m = re.match(r"\[hand\] label (\d+) ?(.*)", l)
        if m:
            labels.append((int(m[1]), m[2].strip()))
            continue
        m = re.match(r"\[hand\] (\d+) (\w+) (\d) (\S+) (\S+) ([\d.]+) (\d+) (\S+) (\S+) (\S+)", l)
        if m:
            hits.append((int(m[1]), m[2], int(m[3]), m[4], m[5], float(m[6]), int(m[7]), tuple(float(m[i]) for i in (8, 9, 10))))
    return labels, hits


def moments(hits, to_page):
    """Hits -> [(person, arm side, thing), [first, last, (worst page frame, hit), measured frames]]."""
    by = {}
    for h in hits:
        fr, _wh, p, limb, what, cm, _pc, _at = h
        kind, side = limb.split(".")
        if cm < LEAST or what.startswith("prop:") or what in ["shell", "carried", "stick"]:
            continue
        if kind == "arm" and (what == "trunk" or what.startswith("seat")) and cm < 6:
            continue   # (the armpit; leaning back into the cushion)
        k = to_page(fr)
        if k is not None:
            by.setdefault((p, side, what), []).append((k, h))
    out = []
    for key, v in by.items():
        v.sort(key=lambda e: e[0])
        g = []
        for k, h in v:
            if g and k - g[-1][1] <= GAP:
                g[-1][1] = k
                g[-1][3].add(k)
                if h[5] > g[-1][2][1][5]:
                    g[-1][2] = (k, h)
            else:
                g.append([k, k, (k, h), {k}])
        g = [m for m in g if len(m[3]) >= LONG or m[2][1][5] >= DEEP]
        if g:
            out.append((key, g))
    return sorted(out, key=lambda e: -max(m[2][1][5] for m in e[1]))


def main():
    cab, stairs = sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else ""
    toc, body, total = [], [], 0
    for page in sorted(glob.glob(A + "/frames_*_lines_[mf].html")):
        t, x = re.match(r"frames_(\w+)_lines_([mf])", os.path.basename(page)).groups()
        if t == "couple" and x == "m":
            continue   # (the same ride, with the same two people, as the "f" page)
        h = open(page, encoding="utf-8").read()
        L = json.loads(re.search(r"LABELS=(\{.*?\});", h)[1])[f"{x}_14"]
        M = json.loads(re.search(r"const MAP=(\{.*?\});", h)[1])
        name = f"frames_{t}_lines_{x}"
        found = []
        f = f"{cab}/{t.upper()}_{x}.txt"
        if os.path.exists(f):
            lab, hits = read(f)
            lab = lab[1:]   # (the first = before the ride)
            n = min(len(L), len(lab))
            a, b = [l[0] for l in lab[:n]], [l[0] for l in L[:n]]
            assert [own(l[1]) for l in lab[1:n - 1]] == [own(l[1]) for l in L[1:n - 1]], (t, x)

            def cab_page(fr):
                for i in range(1, n - 1):
                    if a[i] <= fr < a[i + 1]:
                        return min(round(b[i] + (fr - a[i]) * (b[i + 1] - b[i]) / (a[i + 1] - a[i])), b[i + 1] - 1)
                return None
            found += [("cab", e) for e in moments([q for q in hits if q[1] == "cab"], cab_page)]
        else:
            print("no cab log for", t, x)
        f = f"{stairs}/{t.upper()}_{x}.txt"
        if stairs and os.path.exists(f):
            lab, hits = read(f)
            cut = [l[0] for l in lab if l[1] == "cut-in"]
            if len(cut) >= 2:
                inn, out = L[1][0], L[-1][0]

                def stairs_page(fr):
                    if fr >= cut[-1]:
                        return min(out + fr - cut[-1], len(M[f"{x}_14"]) - 1)
                    return fr - cut[0] if 0 <= fr - cut[0] < inn else None
                found += [("stairs", e) for e in moments([q for q in hits if q[1] != "cab"], stairs_page)]
            else:
                print("no getting in and out in the log of", t, x)
        elif stairs:
            print("no stairs log for", t, x)
        who = f"{t.capitalize()}, {'man' if x == 'm' else 'woman'}" if t != "couple" else "Couple, both"
        body.append(f'<h2 id="{t}_{x}">{who} <small>{len(found)} found - <a href="{name}.html" target="_blank">frame page</a></small></h2>')
        toc.append(f'<a href="#{t}_{x}">{who} ({len(found)})</a>')
        for where, ((p, side, thing), g) in found:
            total += 1
            k, hit = max((m[2] for m in g), key=lambda e: e[1][5])
            person = "" if t != "couple" else f"passenger {p + 1}: "
            title = f"{person}{'left' if side == 'L' else 'right'} {LIMBS[hit[3].split('.')[0]]} in {NAMES.get(thing, thing)}, {hit[5]:.0f} cm"
            line = [l[1] for l in L if l[0] <= k][-1] or "sitting"
            pics = ""
            for cam in ("14", "15"):
                at = project(cam, hit[7], 66 if t == "couple" else 62) if where == "cab" else None
                ring = f'<i style="left:{at[0] * 100:.1f}%;top:{at[1] * 100:.1f}%"></i>' if at and 0 < at[0] < 1 and 0 < at[1] < 1 else ""
                src = f"{name}/{x}_{cam}/{M[f'{x}_{cam}'][k]:04d}.jpg"
                pics += f'<a class="p" href="{name}.html#{k}" target="_blank"><img loading="lazy" src="{src}">{ring}</a>'
            spans = ", ".join(f'<a href="{name}.html#{m[2][0]}" target="_blank">{m[0]}{"" if m[1] == m[0] else "-" + str(m[1])}</a>' for m in g)
            ident = html.escape(f"{t} {x} #{k} {side} {thing}" + (f" p{p + 1}" if t == "couple" else ""))
            body.append(f'<div class="it" data-id="{ident}"><b>{total}. {html.escape(title)}</b> <span>worst at frame {k} ({html.escape(line)})</span>'
                f'<div class="fr">frames: {spans}</div><div class="pics">{pics}</div>'
                '<label><input type="radio" value="fix"> fix</label> <label><input type="radio" value="fine"> fine as it is</label> '
                '<input class="n" placeholder="comment"></div>')
    text = PAGE.replace("@TOC", " &middot; ".join(toc)).replace("@BODY", "\n".join(body)).replace("@N", str(total))
    open(A + "/overlaps.html", "w", encoding="utf-8", newline="").write(text)
    print(A + "/overlaps.html", total, "entries")


PAGE = """<!DOCTYPE html><html><head><meta charset="utf-8"><title>Hands inside things</title><style>
body{background:#16161c;color:#ddd;font:14px system-ui,sans-serif;margin:16px;max-width:1300px}a{color:#8cc4ff}h2{margin:34px 0 8px}small{font-weight:400;color:#999}
.it{background:#1f1f27;border-radius:6px;padding:10px;margin:10px 0}.it span,.fr{color:#aaa}.pics{display:grid;grid-template-columns:1fr 1fr;gap:6px;margin:8px 0}
.p{position:relative;display:block}.p img{width:100%;display:block;border-radius:4px}
.p i{position:absolute;width:56px;height:56px;margin:-30px 0 0 -30px;border:2px solid #ff4d4d;border-radius:50%}
.n{width:55%;background:#222;color:#eee;border:1px solid #555;padding:5px;border-radius:4px;margin-left:10px}
#bar{position:sticky;top:0;background:#16161c;padding:8px 0;z-index:2}
button{background:#333;color:#eee;border:1px solid #555;border-radius:4px;padding:6px 12px;cursor:pointer}
textarea{width:100%;height:120px;background:#111;color:#ccc;border:1px solid #444}</style></head><body>
<h1>Hands and arms inside something: @N places</h1>
<p>Measured through every ride: a hand or arm more than 2.5 cm deep in something. The red circle marks the spot at its worst frame.
A picture or a frame number opens the frame page there. Tick "fix" or "fine as it is", add a comment if you like, then Copy and paste it into the chat.</p>
<div id="bar"><button id="copy">Copy answers</button> <span id="done"></span></div><p>@TOC</p>
@BODY
<h2>Answers</h2><textarea id="out" readonly></textarea>
<script>
const KEY="overlaps_1";let st=null;try{st=localStorage}catch(e){}const S=JSON.parse((st&&st.getItem(KEY))||"{}");
const its=[...document.querySelectorAll(".it")];
function show(){document.getElementById("done").textContent=its.filter(d=>(S[d.dataset.id]||{}).pick).length+" of "+its.length+" answered";if(st)st.setItem(KEY,JSON.stringify(S));}
its.forEach((d,i)=>{const id=d.dataset.id,v=S[id]||(S[id]={});
 d.querySelectorAll("input[type=radio]").forEach(r=>{r.name="r"+i;r.checked=v.pick==r.value;r.onchange=()=>{v.pick=r.value;show();}});
 const n=d.querySelector(".n");n.value=v.note||"";n.oninput=()=>{v.note=n.value;show();}});
document.getElementById("copy").onclick=()=>{const t=its.map(d=>{const v=S[d.dataset.id]||{};
 return v.pick||v.note?d.dataset.id+" = "+(v.pick||"?")+(v.note?"  # "+v.note:""):""}).filter(Boolean).join("\\n");
 document.getElementById("out").value=t;navigator.clipboard.writeText(t).then(()=>document.getElementById("done").textContent="copied")};show();
</script></body></html>"""

main()
