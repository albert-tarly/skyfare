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
