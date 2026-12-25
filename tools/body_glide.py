"""Sums up tools/body_glide.gd logs: python tools/body_glide.py <log> ... -> the worst moments per person and scene:
hips far off the feet, fast glides, jumps."""
import re, sys, os
for f in sys.argv[1:]:
    R = {}
    t = open(f, encoding="utf8", errors="replace").read()
    for m in re.finditer(r"\[glide\] (\w+) (\S+) p(\d) hips (\S+) (\S+) (\S+) feet (\S+) (\S+) tilt (\S+) body (\S+) speed (\S+)", t):
        R.setdefault((m[1], m[3]), []).append([float(m[i]) for i in (2, 4, 5, 6, 7, 8, 9, 10, 11)])
    name = os.path.basename(f)[:-4]
    if "SCRIPT ERROR" in t or not R: print(name, "ERROR" if R else "NO DATA")
    for (d, p), v in R.items():
        out = []
        for i, lab in ((6, "tilt cm"), (7, "body deg"), (8, "speed m/s")):
            w = max(v[2:], key=lambda r: r[i])
            out.append(f"{lab} {w[i]:g} @{w[0]:.2f}")
        print(f"{name:11} {d:3} p{p} " + "  ".join(out))


# The legs ("[legs]" lines), outside the car: how far the hips drop, feet crossed ("apart" below 0), per person and scene.
for f in sys.argv[1:]:
    R = {}
    t = open(f, encoding="utf8", errors="replace").read()
    for m in re.finditer(r"\[legs\] (\w+) (\S+) p(\d) hip (\S+) knee (\S+) apart (\S+) stride (\S+) side (\S+) z (\S+) x (\S+)", t):
        R.setdefault((m[1], m[3]), []).append([float(m[i]) for i in (2, 4, 6, 9, 10)])
    for (d, p), v in R.items():
        o = [r for r in v if r[4] > 1.15]
        if not o:
            continue
        top = max(r[1] for r in o)
        low, close = min(o, key=lambda r: r[1]), min(o, key=lambda r: r[2])
        bad = "   <-- LOOK" if low[1] < top - 15 or close[2] < 0 else ""
        print(f"{os.path.basename(f)[:-4]:14} {d:3} p{p} hips {low[1]:.0f} of {top:.0f} cm @{low[0]:.2f}   feet apart at least {close[2]:.0f} cm @{close[0]:.2f}{bad}")
