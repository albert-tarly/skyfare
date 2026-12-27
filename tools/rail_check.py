"""Hands on the handrail, every passenger type: python tools/rail_check.py [TYPE:m|f|mf|mm|ff[:2] ...] [--project <copy>] [--out export/acting/rail]
Runs the stairs of each (3 at a time) with --rail-check, prints how the hand lies on the rail (tools/rail_check.gd) and joins the photos
into one sheet: a row per person, riding up twice, riding down twice. ":2" = the couple's second person."""
import os, re, subprocess, sys, statistics as st
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
G = os.path.expandvars(r"%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe")
ALL = "WORKER:m WORKER:f VIP:m VIP:f ELDER:m ELDER:f STREAMER:m STREAMER:f TOURIST:m TOURIST:f SHADY:m SHADY:f PARTIER:m PARTIER:f COUPLE:mf:2 COUPLE:ff:2 COUPLE:mm".split()


def opt(name, default):
    if name in sys.argv:
        i = sys.argv.index(name)
        v = sys.argv[i + 1]
        del sys.argv[i:i + 2]
        return v
    return default


proj = opt("--project", HERE)
out = os.path.abspath(opt("--out", os.path.join(HERE, "export/acting/rail")))
who = sys.argv[1:] or ALL


def run(w):
    t, x, *second = w.split(":")
    d = os.path.join(out, w.replace(":", "_"))
    os.makedirs(d, exist_ok=True)
    for f in os.listdir(d):
        if f.endswith(".jpg"):
            os.remove(os.path.join(d, f))
    args = [G, "--path", proj, "--resolution", "1280x720", "--fixed-fps", "12", "--quit-after", "4500", "--", "--new-game", "--auto-traits", "--test-fare",
            f"--pax-acting={t}", f"--couple={x}" if t == "COUPLE" else f"--pax-sex={x}", "--acting-parts=NONE", "--lang=en", "--pax-seed=3",
            "--no-warm-up", "--rail-check", "--cut-cam-rail", f"--rail-photos={d.replace(os.sep, '/')}"]
    if second:
        args.append("--cut-cam-second")
    try:
        log = subprocess.run(args, capture_output=True, text=True, encoding="utf8", errors="replace", timeout=240).stdout
    except subprocess.TimeoutExpired as e:
        log = (e.stdout or b"").decode("utf8", "replace") if isinstance(e.stdout, bytes) else (e.stdout or "")
    open(os.path.join(d, "log.txt"), "w", encoding="utf8").write(log)
    lines = [w + (" ERRORS" if "SCRIPT ERROR" in log else "")]
    p = "1" if second else "0"
    for way in ("in", "out"):
        hands = {}   # (the one with the palm nearest to down is the one that means to hold it: a bag's hand hangs close by too)
        for m in re.finditer(rf"\[rail\] ({way}) \S+ p{p} (\w) up (\S+) out (\S+) tips (\S+) (\S+) palm (\S+) share (\S+)", log):
            v = [float(m[i]) for i in range(3, 9)]
            if 0.3 < v[5] < 0.75:
                hands.setdefault(m[2], []).append(v)
        r = min(hands.values(), key=lambda h: st.median(v[4] for v in h), default=[])
        if not r:
            lines.append(f"   {way:3} no hand on the rail")
            continue
        up, side, tu, ts, palm = (st.median(v[i] for v in r) for i in range(5))
        ok = up > 1.5 and up < 6.5 and abs(side) < 3.5 and tu < up and palm < 40
        lines.append(f"   {way:3} knuckles {up:+.1f} up {side:+.1f} out, tips {tu:+.1f} {ts:+.1f}, palm {palm:.0f} deg off   {'ok' if ok else '<-- LOOK'}")
    return "\n".join(lines)


with ThreadPoolExecutor(3) as ex:
    for r in ex.map(run, who):
        print(r, flush=True)
pics, used = [], []
for w in who:
    d = os.path.join(out, w.replace(":", "_"))
    for k in ("in0", "in1", "out0", "out1"):
        f = os.path.join(d, k + ".jpg")
        pics.append(f if os.path.exists(f) else None)
if any(pics):
    ins, flt = [], []
    for i, f in enumerate(pics):
        ins += ["-i", f] if f else ["-f", "lavfi", "-i", "color=c=gray:s=420x420:d=1"]
    per = 2 if len(who) > 3 else 1   # people side by side
    rows = -(-len(who) // per)
    while len(pics) < rows * per * 4:
        ins += ["-f", "lavfi", "-i", "color=c=gray:s=420x420:d=1"]
        pics.append(None)
    lay = "|".join(f"{(i % (4 * per)) * 420}_{(i // (4 * per)) * 420}" for i in range(len(pics)))
    sheet = os.path.join(out, "sheet.jpg")
    subprocess.run(["ffmpeg", "-v", "error", "-y", *ins, "-filter_complex",
                    "".join(f"[{i}:v]" for i in range(len(pics))) + f"xstack=inputs={len(pics)}:layout={lay}", "-frames:v", "1", "-q:v", "3", sheet])
    print("photos:", sheet, "| order:", " / ".join(who))
