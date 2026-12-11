"""Builds assets/ui/skyfare_logo.svg: SKYFARE / NEON DISPATCH neon logo with the flying taxi.

Run: python tools/make_logo.py [--ref out.svg]   (then Godot --import so the texture refreshes)
     --kerning-page [out.html] also writes a page with a slider per SKYFARE pair and a live preview
     (default export/logo_kerning.html); its "GAPS = {...}" line goes into GAPS below.
     --ref also writes a copy framed like the 2000x690 reference picture, on its dark background,
     for side-by-side checks.

Drawn in the reference picture's pixel space (2000 x 690). Every letter's corners were traced from
the reference outlines (thresholded pixels -> contour -> simplified) and are kept as they sit there,
slant included; corners with a radius are rounded with a quadratic. Letters only ever move
sideways, so their shapes stay 1:1. Godot's SVG importer (ThorVG) draws gradients, clip paths and
feGaussianBlur, which is all this uses (no <text>).
Spacing: SKYFARE's gaps are evened out optically (mean row gap per pair, capped, see title_layout),
then the owner's GAPS set some pairs by hand (tools/make_logo.py --kerning-page builds a page with
sliders for them); SKYFARE and NEON DISPATCH are centred on the same axis, the taxi hangs off to the
right. The frame and the speed trail grow with the word.
The taxi is art/logo/skyfare_taxi.svg, traced from the 3D model (run tools/logo_taxi_trace.py first
when the model changes).
"""
import base64
import json
import math
import os
import sys

CAP = 170.0            # cap height in px
TOP = 178.0            # cap top (baseline 348)

# Traced letters: contours of (x, y, corner radius) in reference pixels; holes are extra contours.
TITLE_GLYPHS = [
    ("S", [[(439, 177, 0), (397, 213, 0), (227, 213, 12), (216, 245, 6), (397, 245, 32), (360, 348, 36),
            (107, 348, 0), (142, 313, 0), (328, 313, 10), (340, 279, 8), (160, 279, 22), (198, 177, 44)]]),
    ("K", [[(450, 178, 8), (497, 178, 0), (469, 247, 0), (571, 178, 0), (627, 178, 0), (510, 263, 0),
            (596, 348, 0), (533, 348, 0), (457, 275, 0), (428, 348, 0), (381, 348, 0)]]),
    ("Y", [[(630, 178, 0), (680, 178, 0), (707, 243, 0), (781, 178, 0), (836, 178, 0), (719, 280, 0),
            (694, 348, 0), (649, 348, 0), (675, 279, 0)]]),
    ("F", [[(845, 178, 16), (1028, 178, 0), (992, 214, 0), (877, 214, 1), (864, 247, 1), (967, 247, 0),
            (933, 282, 0), (848, 282, 0), (822, 348, 0), (777, 348, 0)]]),
    ("A", [[(1059, 178, 4), (1096, 178, 4), (1123, 348, 0), (1078, 348, 0), (1062, 235, 2), (958, 348, 0),
            (907, 348, 0)],
           [(1028, 293, 0), (1056, 293, 0), (1062, 326, 0), (995, 326, 0)]]),
    ("R", [[(1191, 178, 6), (1369, 178, 48), (1330, 283, 50), (1279, 283, 0), (1329, 348, 0), (1272, 348, 0),
            (1229, 283, 0), (1197, 283, 0), (1174, 348, 0), (1128, 348, 0)],
           [(1224, 213, 2), (1209, 250, 2), (1303, 250, 14), (1316, 213, 10)]]),
    ("E", [[(1395, 178, 20), (1570, 178, 0), (1534, 213, 0), (1428, 213, 1), (1415, 247, 1), (1514, 247, 0),
            (1486, 280, 0), (1402, 280, 1), (1390, 313, 1), (1522, 313, 0), (1494, 348, 0), (1331, 348, 24)]]),
]
# Optical spacing: each pair gets the same mean row gap (each row capped at GAP_CAP, so the open
# room under F or beside K's arms doesn't count as space) and never comes closer than MIN_GAP.
# The reference's pairs ran from 5 px (R|E) to 30 px (F|A) at their closest (too tight, owner).
TITLE_GAP = 24.0
GAP_CAP = 30.0
MIN_GAP = 22.0
# F's top bar points straight at the A's top corner: at 22 px they read as one shape, so more room
MIN_GAP_PAIR = {"FA": 32.0}
# The owner's kerning (from the kerning page): these pairs' gap where the letters come closest, ref px
GAPS = {"SK": 33.0, "KY": 13.0, "YF": 28.0, "FA": 56.0, "AR": 20.5, "RE": 18.0}

SUB_TOP, SUB_H = 430.0, 55.0
SUB_GLYPHS = [
    ("N", [[(467, 430, 0), (480, 430, 0), (492, 465, 0), (503, 430, 0), (516, 430, 0), (499, 485, 0), (486, 485, 0),
            (473, 451, 0), (463, 485, 0), (450, 485, 0)]]),
    ("E", [[(557, 430, 0), (598, 430, 0), (595, 440, 0), (566, 440, 0), (562.5, 452, 0), (587, 452, 0),
            (584, 462, 0), (559, 462, 0), (556, 475, 0), (585, 475, 0), (582, 485, 0), (539, 485, 0)]]),
    ("O", [[(637.6, 430, 8), (686.8, 430, 6), (669.7, 485, 8), (620.6, 485, 5)],
           [(648.3, 440, 4), (670.6, 440, 1), (659.7, 475, 4), (637.4, 475, 1)]]),
    ("N", [[(727, 430, 0), (740, 430, 0), (752, 465, 0), (763, 430, 0), (776, 430, 0), (759, 485, 0), (746, 485, 0),
            (733, 451, 0), (723, 485, 0), (710, 485, 0)]]),
    ("D", [[(867, 430, 0), (914.7, 430, 9), (897.6, 485, 10), (850, 485, 0)],
           [(877, 440, 0), (899.3, 440, 3), (888.4, 475, 5), (866, 475, 0)]]),
    ("I", [[(959, 430, 0), (971, 430, 0), (954, 485, 0), (942, 485, 0)]]),
    ("S", [[(1058, 430, 0), (1054.8, 440, 0), (1026, 440, 1.5), (1022.3, 452, 1.5), (1054, 452, 6),
            (1043.8, 485, 8), (999, 485, 0), (1002.2, 475, 0), (1033.8, 475, 3), (1037.5, 463, 2),
            (1005.2, 461, 6), (1014.8, 430, 8)]]),
    ("P", [[(1103, 430, 0), (1149, 430, 6), (1137.2, 467.5, 7), (1104, 467.5, 0), (1098.4, 485, 0), (1086, 485, 0)],
           [(1114, 440, 0), (1133.8, 440, 2), (1128.2, 458, 2), (1108.2, 458, 0)]]),
    ("A", [[(1203, 430, 1), (1221, 430, 0), (1223, 485, 0), (1210, 485, 0), (1210, 473.5, 0), (1188, 473.5, 0),
            (1180, 485, 0), (1167, 485, 0)],
           [(1209, 441, 0), (1210, 464, 0), (1194, 464, 0)]]),
    ("T", [[(1272, 430, 0), (1319, 430, 0), (1315.9, 440, 0), (1299, 440, 0), (1285, 485, 0), (1272, 485, 0),
            (1286, 440, 0), (1268.9, 440, 0)]]),
    ("C", [[(1400, 430, 0), (1397, 440, 0), (1367.6, 440, 3), (1356.7, 475, 2), (1386, 475, 0), (1383, 485, 0),
            (1340.8, 485, 6), (1357.9, 430, 8)]]),
    ("H", [[(1441, 430, 0), (1454, 430, 0), (1447.5, 452, 0), (1470, 452, 0), (1477, 430, 0), (1490, 430, 0),
            (1473, 485, 0), (1460, 485, 0), (1467, 462, 0), (1444, 462, 0), (1437, 485, 0), (1424, 485, 0)]]),
]

VIEW = (5, 120, 1995, 400)     # the game's crop of the reference frame (sets the rows and the scale)
OUT_W = 975                     # the file's nominal width for VIEW (Godot imports it at 2x)
ROOM = (66.0, 397.0)            # frame room left of SKYFARE and right of it (the taxi and its glow), ref px:
                                # the frame grows with the word, so wider spacing never pushes the taxi out
TRAIL_SPAN = (71.08, 1602.92)   # SKYFARE's ends when the speed trail was drawn: the trail stretches with it
AS_TRACED = False
BACK_GLOW = 0.6                 # strength of the soft glow behind the sign
BACK_GLOW_COLOR = "#000000"     # its colour (white looked washed out, owner 2026-12-10)
AXIS = 837.0                    # SKYFARE's centre in the reference; NEON DISPATCH is centred on it too


# ---------------------------------------------------------------- geometry helpers
def rounded(contour, dx=0.0):
    """Closed path through (x, y, r) corners, moved dx sideways; r > 0 rounds the corner with a
    quadratic (it may use a whole edge when the neighbouring corner is sharp, else half of it)."""
    n = len(contour)
    out = []
    for k in range(n):
        x, y, r = contour[k]
        if r <= 0:
            out.append(("L", (x + dx, y)))
            continue
        ax, ay, ar = contour[k - 1]
        bx, by, br = contour[(k + 1) % n]
        la = math.hypot(ax - x, ay - y)
        lb = math.hypot(bx - x, by - y)
        ra = min(r, la if ar <= 0 else la / 2)
        rb = min(r, lb if br <= 0 else lb / 2)
        p1 = (x + (ax - x) * ra / la + dx, y + (ay - y) * ra / la)
        p2 = (x + (bx - x) * rb / lb + dx, y + (by - y) * rb / lb)
        out.append(("L", p1))
        out.append(("Q", (x + dx, y), p2))
    d = []
    for i, seg in enumerate(out):
        if seg[0] == "L":
            d.append(("M" if i == 0 else "L") + f"{seg[1][0]:.1f} {seg[1][1]:.1f}")
        else:
            d.append(f"Q{seg[1][0]:.1f} {seg[1][1]:.1f} {seg[2][0]:.1f} {seg[2][1]:.1f}")
    return " ".join(d) + " Z"


def _row_span(contour, y):
    """Leftmost and rightmost x where the polygon crosses row y (None if it doesn't)."""
    xs = []
    n = len(contour)
    for i in range(n):
        x1, y1, _ = contour[i]
        x2, y2, _ = contour[(i + 1) % n]
        if (y1 <= y < y2) or (y2 <= y < y1):
            xs.append(x1 + (y - y1) * (x2 - x1) / (y2 - y1))
    return (min(xs), max(xs)) if xs else None


def row_gaps(left, right):
    """Horizontal gap between two glyphs (as traced) on every row of the cap height."""
    gaps = []
    y = TOP + 2
    while y < TOP + CAP - 2:
        a = _row_span(left[0], y)
        b = _row_span(right[0], y)
        if a and b:
            gaps.append(b[0] - a[1])
        y += 1
    return gaps


def pair_shift(left, right, pair=""):
    """Extra sideways shift of `right` that gives the pair the even optical gap."""
    gaps = row_gaps(left, right)
    lo, hi = -300.0, 300.0
    for _ in range(60):
        s = (lo + hi) / 2
        if sum(min(GAP_CAP, g + s) for g in gaps) / len(gaps) < TITLE_GAP:
            lo = s
        else:
            hi = s
    if pair in GAPS:
        return GAPS[pair] - min(gaps)
    return max(s, MIN_GAP_PAIR.get(pair, MIN_GAP) - min(gaps))


def title_layout():
    """Sideways shift per letter (pairs evened out), then the word centred on AXIS."""
    if AS_TRACED:
        return [0.0] * len(TITLE_GLYPHS), 107.0, 1570.0
    shifts = [0.0]
    for i in range(1, len(TITLE_GLYPHS)):
        shifts.append(shifts[-1] + pair_shift(TITLE_GLYPHS[i - 1][1], TITLE_GLYPHS[i][1],
                                              TITLE_GLYPHS[i - 1][0] + TITLE_GLYPHS[i][0]))
    x0 = min(p[0] for c in TITLE_GLYPHS[0][1] for p in c) + shifts[0]
    x1 = max(p[0] for c in TITLE_GLYPHS[-1][1] for p in c) + shifts[-1]
    centre = AXIS - (x0 + x1) / 2
    return [s + centre for s in shifts], x0 + centre, x1 + centre


def title_geometry(axis_x=AXIS):
    shifts, x0, x1 = title_layout()
    d = [rounded(c, dx) for (_, contours), dx in zip(TITLE_GLYPHS, shifts) for c in contours]
    return " ".join(d), x0, x1


def sub_geometry(axis_x=AXIS):
    pts = [p for _, cs in SUB_GLYPHS for c in cs for p in c]
    x0, x1 = min(p[0] for p in pts), max(p[0] for p in pts)
    dx = 0.0 if AS_TRACED else axis_x - (x0 + x1) / 2
    d = [rounded(c, dx) for _, cs in SUB_GLYPHS for c in cs]
    return " ".join(d), x0 + dx, x1 + dx


def logo_view():
    """The logo's frame (VIEW's rows, SKYFARE + ROOM wide) and the file's width at VIEW's scale."""
    _, x0, x1 = title_layout()
    vx = math.floor(x0 - ROOM[0])
    vw = math.ceil(x1 + ROOM[1]) - vx
    return (vx, VIEW[1], vw, VIEW[3]), round(OUT_W * vw / VIEW[2])


def report_gaps():
    shifts, _, _ = title_layout()
    for i in range(1, len(TITLE_GLYPHS)):
        a, b = TITLE_GLYPHS[i - 1], TITLE_GLYPHS[i]
        g = row_gaps(a[1], b[1])
        d = shifts[i] - shifts[i - 1]
        mean = lambda gs: sum(min(GAP_CAP, x) for x in gs) / len(gs)
        print(f"  {a[0]}{b[0]}: reference mean {mean(g):4.1f} closest {min(g):4.1f}  ->  "
              f"mean {mean([x + d for x in g]):4.1f} closest {min(g) + d:4.1f}")


# ---------------------------------------------------------------- the taxi
# Traced from the 3D model (tools/logo_taxi3d.gd) by tools/logo_taxi_trace.py into
# art/logo/skyfare_taxi.svg: smooth shapes, gradients, soft shading and its own glow, in reference px.
# The old hand-drawn taxi is kept in art/logo/backup/.
TAXI_FILE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "art", "logo", "skyfare_taxi.svg")


def taxi_art():
    """The traced taxi's defs and layers (everything between its taxi:begin and taxi:end marks)."""
    with open(TAXI_FILE, encoding="utf-8") as f:
        s = f.read()
    return s[s.index("<!-- taxi:begin -->") + len("<!-- taxi:begin -->"):s.index("<!-- taxi:end -->")].strip()


CAR_AT = (1560.0, 210.0)   # anchor the speed trail was laid out from
# The traced taxi's front edge (leftmost silhouette x per y, reference px, before the taxi's shift):
# the fan streaks end this far inside it, so the car covers their ends
NOSE = [(286, 1661.2), (294, 1654.7), (302, 1649.3), (310, 1643.8), (318, 1638.7), (326, 1634.0), (334, 1629.2),
        (338, 1624.5), (342, 1621.2), (350, 1621.8), (358, 1623.8), (366, 1624.7), (370, 1626.2), (374, 1634.3),
        (378, 1637.0), (382, 1646.7)]


def nose_x(y):
    for (y0, x0), (y1, x1) in zip(NOSE, NOSE[1:]):
        if y <= y1:
            return x0 + (x1 - x0) * max(0.0, (y - y0) / (y1 - y0))
    return NOSE[-1][1]


def taper(x0, y0, x1, y1, w0, w1, fill, opacity=1.0, blur=None, sag=0.0):
    """A streak from (x0, y0) w0 wide to (x1, y1) w1 wide, bowed by sag px at the middle."""
    mx, my = (x0 + x1) / 2, (y0 + y1) / 2 + sag
    wm = (w0 + w1) / 2
    d = (f"M{x0:.1f} {y0 - w0 / 2:.1f} Q{mx:.1f} {my - wm:.1f} {x1:.1f} {y1 - w1 / 2:.1f} "
         f"L{x1:.1f} {y1 + w1 / 2:.1f} Q{mx:.1f} {my + wm:.1f} {x0:.1f} {y0 + w0 / 2:.1f} Z")
    f = f" filter='url(#{blur})'" if blur else ""
    o = f" fill-opacity='{opacity:g}'" if opacity < 1 else ""
    return f"<path d='{d}' fill='{fill}'{o}{f}/>"



def build(view, out_w, background=False, with_car=True):
    """The wide logo. with_car=False leaves out the speed trail and the taxi (the square logo,
    tools/make_logo_square.py, lays its own around the sign)."""
    title_d, tx0, tx1 = title_geometry()
    glints = []
    for (_, contours), dx in zip(TITLE_GLYPHS, title_layout()[0]):
        top = sorted(p[0] for p in contours[0] if p[1] <= TOP + 1)
        if len(top) < 2:
            continue
        xa, xb = top[0] + dx, top[-1] + dx
        ln = min(64.0, 0.42 * (xb - xa))
        glints.append(f"<path d='M{xa + 9:.1f} {TOP + 6:g} L{xa + 9 + ln:.1f} {TOP + 6:g}' stroke='#ffffff' stroke-width='3' "
                      f"stroke-linecap='round' stroke-opacity='0.9' filter='url(#blurT)'/>")
        glints.append(f"<circle cx='{xa + 15 + ln:.1f}' cy='{TOP + 6:g}' r='1.6' fill='#ffffff' fill-opacity='0.8' filter='url(#blurT)'/>")
    glints = "<g clip-path='url(#titleClip)'>" + "".join(glints) + "</g>"
    sub_d, sx0, sx1 = sub_geometry()
    vx, vy, vw, vh = view
    out_h = out_w * vh / vw
    cx, cy = CAR_AT
    cx += tx1 - 1570.0     # the taxi keeps its distance from the E's tip
    car_dx = tx1 - 1570.0
    tail = (cx + 52, cy + 140)    # where the trail meets the car
    trail_y = 386.0
    ty = 388.0
    fy = 322.0                       # the fan's streaks end at the taxi's nose (nose_x), each `into` px in

    def along(x):                    # a trail x drawn for SKYFARE at TRAIL_SPAN, for the word as it is now
        return tx0 + (x - TRAIL_SPAN[0]) * (tx1 - tx0) / (TRAIL_SPAN[1] - TRAIL_SPAN[0])

    def fan(x0, y0, dy, into, w0, w1, fill, opacity=1.0, blur=None, sag=0.0):
        return taper(along(x0), y0, nose_x(fy + dy) + into + car_dx, fy + dy, w0, w1, fill, opacity, blur, sag)
    trail = "\n".join([
        taper(along(55), ty, along(1600), ty - 14, 10, 44, "url(#trail)", 0.6, "blurM", sag=-2),
        taper(along(700), ty + 14, along(1560), ty + 6, 1, 4, "#2a7cff", 0.6, sag=-1),
        taper(along(55), ty, along(1560), ty - 8, 2.4, 10, "url(#trail)", sag=-2),
        taper(along(300), ty - 0.3, along(1500), ty - 7, 0.6, 3.2, "#ffffff", 0.8),
        # the thin ray the taxi's roof throws back (measured at 5x on the reference)
        taper(1500 + car_dx, 314, 1692 + car_dx, 261, 2, 12, "#ff4cf0", 0.55, "blurS"),
        taper(1520 + car_dx, 311, 1692 + car_dx, 261, 0.4, 4.6, "url(#ray)"),
        taper(1590 + car_dx, 293, 1690 + car_dx, 261.5, 0.3, 1.6, "#ffffff", 0.85),
        # the fan into the taxi's nose
        fan(1340, ty - 6, 30, 26, 8, 80, "#30d8ff", 0.55, "blurM", sag=2),
        fan(1330, ty - 40, -14, 30, 6, 44, "#8a48ff", 0.55, "blurM", sag=6),
        fan(1420, ty - 10, 24, 7, 2, 34, "#e8ffff", 0.6, "blurS", sag=3),
        fan(1260, ty - 4, 28, 4, 2, 30, "#18d8ff", 0.85, "blurS", sag=2),
        fan(1300, ty + 9, 56, 8, 3, 24, "#1a6cff", 0.8, "blurS"),
        fan(1360, ty - 34, -22, -6, 1, 18, "#a45cff", 0.85, "blurS", sag=4),
        fan(1420, ty - 41, -7, 4, 1, 8, "#e070ff", 0.8, sag=2),
        fan(1400, ty - 14, 10, 3, 1, 14, "#f4ffff", 0.95, "blurS", sag=4),
        fan(1460, ty - 20, 18, 4, 0.6, 6, "#ffffff", 0.9, sag=2),
        fan(1380, ty - 6, 34, 4, 0.8, 8, "#8ff8ff", 0.9, sag=1),
        fan(1460, ty + 6, 56, 18, 0.6, 5, "#c8fcff", 0.8),
        taper(along(1430), ty - 58, along(1530), ty - 66, 0.4, 2, "#c890ff", 0.7),
        taper(along(1480), ty - 46, along(1560), ty - 52, 0.4, 2, "#ffffff", 0.6),
    ])
    if not with_car:
        trail = ""
    bg = f"<rect x='{vx}' y='{vy}' width='{vw}' height='{vh}' fill='#000216'/>" if background else ""
    return f"""<svg xmlns='http://www.w3.org/2000/svg' width='{out_w:g}' height='{out_h:g}' viewBox='{vx} {vy} {vw} {vh}'>
<!-- Generated by tools/make_logo.py: edit the script, not this file. -->
<defs>
<filter id='blurT' filterUnits='userSpaceOnUse' x='-2000' y='-1000' width='6000' height='3000'><feGaussianBlur stdDeviation='1.3'/></filter>
<filter id='blurS' filterUnits='userSpaceOnUse' x='-2000' y='-1000' width='6000' height='3000'><feGaussianBlur stdDeviation='4'/></filter>
<filter id='blurM' filterUnits='userSpaceOnUse' x='-2000' y='-1000' width='6000' height='3000'><feGaussianBlur stdDeviation='10'/></filter>
<filter id='blurL' filterUnits='userSpaceOnUse' x='-2000' y='-1000' width='6000' height='3000'><feGaussianBlur stdDeviation='22'/></filter>
<filter id='blurXL' filterUnits='userSpaceOnUse' x='-2000' y='-1000' width='6000' height='3000'><feGaussianBlur stdDeviation='45'/></filter>
<linearGradient id='hue' gradientUnits='userSpaceOnUse' x1='{tx0:.0f}' y1='0' x2='{tx1:.0f}' y2='0'>
<stop offset='0' stop-color='#ff14ae'/><stop offset='0.2' stop-color='#ff1cc4'/><stop offset='0.34' stop-color='#f01ee0'/>
<stop offset='0.43' stop-color='#e020ee'/><stop offset='0.5' stop-color='#c040ff'/><stop offset='0.58' stop-color='#7a58ff'/>
<stop offset='0.66' stop-color='#4a9cff'/><stop offset='0.74' stop-color='#30b8ff'/><stop offset='0.86' stop-color='#10d4ff'/>
<stop offset='1' stop-color='#00f6ff'/>
</linearGradient>
<linearGradient id='sheen' gradientUnits='userSpaceOnUse' x1='0' y1='{TOP:g}' x2='0' y2='{TOP + CAP:g}'>
<stop offset='0' stop-color='#ffffff' stop-opacity='0.55'/><stop offset='0.12' stop-color='#ffffff' stop-opacity='0.3'/>
<stop offset='0.44' stop-color='#ffffff' stop-opacity='0.1'/><stop offset='0.46' stop-color='#ffffff' stop-opacity='0'/>
<stop offset='1' stop-color='#ffffff' stop-opacity='0'/>
</linearGradient>
<linearGradient id='rim' gradientUnits='userSpaceOnUse' x1='{tx0:.0f}' y1='0' x2='{tx1:.0f}' y2='0'>
<stop offset='0' stop-color='#ffd2ee'/><stop offset='0.5' stop-color='#eadcff'/><stop offset='1' stop-color='#d4fcff'/>
</linearGradient>
<linearGradient id='trail' gradientUnits='userSpaceOnUse' x1='{along(50):.0f}' y1='0' x2='{tail[0]:.0f}' y2='0'>
<stop offset='0' stop-color='#ff1cb4' stop-opacity='0'/><stop offset='0.06' stop-color='#ff1cc8'/><stop offset='0.3' stop-color='#e02ef9'/>
<stop offset='0.5' stop-color='#7aa0ff'/><stop offset='0.72' stop-color='#00e8ff'/><stop offset='1' stop-color='#7ff8ff'/>
</linearGradient>
<linearGradient id='ray' gradientUnits='userSpaceOnUse' x1='{1520 + car_dx:.0f}' y1='0' x2='{1692 + car_dx:.0f}' y2='0'>
<stop offset='0' stop-color='#4a6cff' stop-opacity='0.2'/><stop offset='0.45' stop-color='#b070ff'/><stop offset='0.8' stop-color='#ff9cff'/><stop offset='1' stop-color='#ffe0ff'/>
</linearGradient>
<linearGradient id='subFill' gradientUnits='userSpaceOnUse' x1='0' y1='{SUB_TOP:g}' x2='0' y2='{SUB_TOP + SUB_H:g}'>
<stop offset='0' stop-color='#5ef4ff'/><stop offset='0.5' stop-color='#08e6ff'/><stop offset='1' stop-color='#00c8f4'/>
</linearGradient>
<clipPath id='titleClip'><path d='{title_d}' clip-rule='evenodd'/></clipPath>
</defs>
{bg}
<!-- a weak glow behind the whole sign, so it holds up over the bright towers in the menu:
     the letters thickened by a wide stroke, then blurred -->
<g fill='{BACK_GLOW_COLOR}' stroke='{BACK_GLOW_COLOR}' stroke-linejoin='round' opacity='{BACK_GLOW:g}'>
<path d='{title_d}' stroke-width='36' filter='url(#blurL)'/>
<path d='{sub_d}' stroke-width='24' filter='url(#blurM)'/>
</g>
<!-- ambient haze behind the title -->
<path d='{title_d}' fill-rule='evenodd' fill='url(#hue)' fill-opacity='0.45' filter='url(#blurXL)'/>

<!-- speed trail: one bright line from the far left, fanning into streaks behind the taxi -->
{trail}

<!-- SKYFARE: glow, face, sheen, rim -->
<path d='{title_d}' fill-rule='evenodd' fill='url(#hue)' fill-opacity='0.75' filter='url(#blurL)'/>
<path d='{title_d}' fill-rule='evenodd' fill='url(#hue)' fill-opacity='0.9' filter='url(#blurM)'/>
<path d='{title_d}' fill='none' stroke='url(#hue)' stroke-width='5' filter='url(#blurS)'/>
<path d='{title_d}' fill-rule='evenodd' fill='url(#hue)'/>
<g clip-path='url(#titleClip)'>
<path d='M{tx0 - 60:.0f} {TOP - 4:g} L{tx1 + 60:.0f} {TOP - 4:g} L{tx1 + 60:.0f} {TOP + 0.36 * CAP:.1f} C{tx1 - 400:.0f} {TOP + 0.5 * CAP:.1f} {tx0 + 500:.0f} {TOP + 0.38 * CAP:.1f} {tx0 - 60:.0f} {TOP + 0.5 * CAP:.1f} Z' fill='url(#sheen)'/>
<path d='M{tx0 - 60:.0f} {TOP + CAP + 4:g} L{tx1 + 60:.0f} {TOP + CAP + 4:g} L{tx1 + 60:.0f} {TOP + 0.82 * CAP:.1f} L{tx0 - 60:.0f} {TOP + 0.86 * CAP:.1f} Z' fill='#000020' fill-opacity='0.14'/>
</g>
{glints}
<g clip-path='url(#titleClip)' fill='#ffffff' fill-opacity='0.08'>
<path d='M{tx0 + 140:.0f} {TOP} l60 0 l-120 {CAP} l-26 0 Z'/><path d='M{tx0 + 640:.0f} {TOP} l40 0 l-120 {CAP} l-16 0 Z'/>
<path d='M{tx0 + 1060:.0f} {TOP} l70 0 l-130 {CAP} l-30 0 Z'/>
</g>
<g clip-path='url(#titleClip)' fill='none' stroke-linejoin='round'>
<path d='{title_d}' stroke='url(#rim)' stroke-width='8' stroke-opacity='0.75'/>
<path d='{title_d}' stroke='#ffffff' stroke-width='3' stroke-opacity='0.85'/>
</g>

<!-- NEON DISPATCH -->
<path d='{sub_d}' fill-rule='evenodd' fill='#00d8ff' fill-opacity='0.55' filter='url(#blurM)'/>
<path d='{sub_d}' fill-rule='evenodd' fill='url(#subFill)'/>

<!-- the taxi, traced from the 3D model (art/logo/skyfare_taxi.svg) -->
{f"<g transform='translate({car_dx:g} 0)'>" + chr(10) + taxi_art() + chr(10) + "</g>" if with_car else ""}
</svg>
"""


# ---------------------------------------------------------------- kerning page
KERN_PAGE = r"""<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><title>SKYFARE kerning</title>
<style>
body { margin: 0; background: #000216; color: #dfe6ff; font: 15px/1.4 system-ui, sans-serif; }
header { padding: 14px 20px 4px; } h1 { font-size: 18px; margin: 0 0 4px; } p { margin: 4px 0; color: #9aa6c8; }
#stage { padding: 10px 20px; } #stage svg { display: block; max-width: 100%; height: auto; }
.ctl { display: flex; flex-wrap: wrap; gap: 10px 28px; padding: 8px 20px; }
.pair { display: flex; align-items: center; gap: 8px; min-width: 330px; }
.pair b { width: 34px; font-size: 18px; letter-spacing: 2px; }
.pair input[type=range] { width: 190px; } .pair span { width: 52px; text-align: right; font-variant-numeric: tabular-nums; }
.pair small { color: #6f7aa0; }
button { background: #1b2350; color: #dfe6ff; border: 1px solid #3a4a90; border-radius: 6px; padding: 5px 12px; cursor: pointer; }
button:hover { background: #26307a; } button.on { background: #3a4ad0; }
#out { margin: 8px 20px 20px; padding: 10px 12px; background: #0b1030; border: 1px solid #2a3470; border-radius: 6px;
       font: 14px/1.4 Consolas, monospace; user-select: all; }
.row { display: flex; gap: 8px; align-items: center; padding: 4px 20px; flex-wrap: wrap; }
#game { padding: 4px 20px 10px; } #game img { display: block; max-width: 100%; }
</style></head><body>
<header><h1>SKYFARE kerning</h1>
<p>Drag a slider: the number is the gap where the two letters come closest (reference pixels; the letters are 170 tall).
The preview is close to the game's logo but simpler (no speed trail or highlights). When you like it, copy the line at the bottom and paste it to Claude.</p></header>
<div class="row">Size: <button data-h="112">Title screen</button><button data-h="230" class="on">Medium</button><button data-h="420">Big</button>
<span style="width:20px"></span><button id="reset">Back to the current logo</button><button id="even">All pairs even (22)</button></div>
<div id="stage"></div>
<div class="ctl" id="ctl"></div>
<div class="row"><button id="copy">Copy</button><span id="copied" style="color:#6fe0a0"></span></div>
<div id="out"></div>
<div class="row" style="color:#9aa6c8">The game's logo as it is now (for comparison):</div>
<div id="game"><img src="__LOGO_SRC__" alt="current logo" style="height:230px"></div>
<script>
const D = __DATA__;
const NS = "http://www.w3.org/2000/svg";
let H = 230;
const gaps = {}; D.pairs.forEach(p => gaps[p.name] = p.now);
const stage = document.getElementById("stage");
stage.innerHTML = `<svg id="svg" xmlns="${NS}">
<defs>
<filter id="kB1" filterUnits="userSpaceOnUse" x="-2000" y="-1000" width="6000" height="3000"><feGaussianBlur stdDeviation="22"/></filter>
<filter id="kB2" filterUnits="userSpaceOnUse" x="-2000" y="-1000" width="6000" height="3000"><feGaussianBlur stdDeviation="10"/></filter>
<filter id="kB3" filterUnits="userSpaceOnUse" x="-2000" y="-1000" width="6000" height="3000"><feGaussianBlur stdDeviation="4"/></filter>
<linearGradient id="kHue" gradientUnits="userSpaceOnUse" x1="0" y1="0" x2="1" y2="0">
<stop offset="0" stop-color="#ff14ae"/><stop offset="0.2" stop-color="#ff1cc4"/><stop offset="0.34" stop-color="#f01ee0"/>
<stop offset="0.43" stop-color="#e020ee"/><stop offset="0.5" stop-color="#c040ff"/><stop offset="0.58" stop-color="#7a58ff"/>
<stop offset="0.66" stop-color="#4a9cff"/><stop offset="0.74" stop-color="#30b8ff"/><stop offset="0.86" stop-color="#10d4ff"/>
<stop offset="1" stop-color="#00f6ff"/></linearGradient>
<linearGradient id="kSub" gradientUnits="userSpaceOnUse" x1="0" y1="${D.subTop}" x2="0" y2="${D.subTop + D.subH}">
<stop offset="0" stop-color="#5ef4ff"/><stop offset="0.5" stop-color="#08e6ff"/><stop offset="1" stop-color="#00c8f4"/></linearGradient>
</defs>
<rect id="bg" fill="#000216"/>
<g id="glow1" fill="url(#kHue)" opacity="0.75" filter="url(#kB1)"></g>
<g id="glow2" fill="url(#kHue)" opacity="0.9" filter="url(#kB2)"></g>
<g id="face" fill="url(#kHue)"></g>
<g id="rim" fill="none" stroke="#ffffff" stroke-width="3" stroke-opacity="0.85" stroke-linejoin="round"></g>
<path d="${D.sub}" fill="#00d8ff" fill-opacity="0.55" filter="url(#kB2)" fill-rule="evenodd"/>
<path d="${D.sub}" fill="url(#kSub)" fill-rule="evenodd"/>
<g id="taxi">${D.taxi}</g>
</svg>`;
const layers = ["glow1", "glow2", "face", "rim"].map(id => document.getElementById(id));
const letters = layers.map(g => D.glyphs.map(gl => {
  const p = document.createElementNS(NS, "path"); p.setAttribute("d", gl.d); p.setAttribute("fill-rule", "evenodd"); g.appendChild(p); return p; }));
const ctl = document.getElementById("ctl");
D.pairs.forEach(p => {
  const div = document.createElement("div"); div.className = "pair";
  div.innerHTML = `<b>${p.name}</b><input type="range" min="0" max="90" step="0.5"><span></span><small>now ${p.now}</small>`;
  const r = div.querySelector("input"), s = div.querySelector("span");
  r.value = gaps[p.name]; s.textContent = gaps[p.name];
  r.oninput = () => { gaps[p.name] = +r.value; s.textContent = r.value; draw(); };
  p.input = r; p.label = s; ctl.appendChild(div);
});
function setAll(f) { D.pairs.forEach(p => { gaps[p.name] = f(p); p.input.value = gaps[p.name]; p.label.textContent = gaps[p.name]; }); draw(); }
document.getElementById("reset").onclick = () => setAll(p => p.now);
document.getElementById("even").onclick = () => setAll(p => 22);
document.querySelectorAll("button[data-h]").forEach(b => b.onclick = () => {
  document.querySelectorAll("button[data-h]").forEach(o => o.classList.remove("on")); b.classList.add("on"); H = +b.dataset.h; draw(); });
document.getElementById("copy").onclick = () => {
  navigator.clipboard.writeText(document.getElementById("out").textContent).then(() => {
    document.getElementById("copied").textContent = "copied"; setTimeout(() => document.getElementById("copied").textContent = "", 1500); }); };
function draw() {
  const sh = [0];
  D.pairs.forEach((p, i) => sh.push(sh[i] + gaps[p.name] - p.base));
  const x0 = D.glyphs[0].x0 + sh[0], x1 = D.glyphs[D.glyphs.length - 1].x1 + sh[sh.length - 1];
  const c = D.axis - (x0 + x1) / 2;
  letters.forEach(ls => ls.forEach((el, i) => el.setAttribute("transform", `translate(${sh[i] + c} 0)`)));
  const g = document.getElementById("kHue"); g.setAttribute("x1", x0 + c); g.setAttribute("x2", x1 + c);
  document.getElementById("taxi").setAttribute("transform", `translate(${x1 + c - D.carRef} 0)`);
  const vx = Math.floor(x0 + c - D.room[0]), vw = Math.ceil(x1 + c + D.room[1]) - vx;
  const svg = document.getElementById("svg");
  svg.setAttribute("viewBox", `${vx} ${D.viewY} ${vw} ${D.viewH}`);
  svg.setAttribute("height", H); svg.setAttribute("width", H * vw / D.viewH);
  const bg = document.getElementById("bg");
  bg.setAttribute("x", vx); bg.setAttribute("y", D.viewY); bg.setAttribute("width", vw); bg.setAttribute("height", D.viewH);
  document.querySelector("#game img").style.height = H + "px";
  document.getElementById("out").textContent = "GAPS = {" + D.pairs.map(p => `"${p.name}": ${gaps[p.name].toFixed(1)}`).join(", ") + "}";
}
draw();
</script></body></html>
"""


def kerning_page(out_path):
    """A page with a slider per SKYFARE pair (gap where the letters come closest) and a live preview."""
    shifts, _, _ = title_layout()
    glyphs, pairs = [], []
    for i, (name, contours) in enumerate(TITLE_GLYPHS):
        xs = [p[0] for c in contours for p in c]
        glyphs.append({"d": " ".join(rounded(c, 0.0) for c in contours), "x0": min(xs), "x1": max(xs)})
        if i:
            a = TITLE_GLYPHS[i - 1]
            base = min(row_gaps(a[1], contours))
            pairs.append({"name": a[0] + name, "base": round(base, 3),
                          "now": round(base + shifts[i] - shifts[i - 1], 1)})
    sub_d, _, _ = sub_geometry()
    data = {"glyphs": glyphs, "pairs": pairs, "axis": AXIS, "room": ROOM, "viewY": VIEW[1], "viewH": VIEW[3],
            "carRef": 1570.0, "sub": sub_d, "subTop": SUB_TOP, "subH": SUB_H, "taxi": taxi_art()}
    with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "ui", "skyfare_logo.svg"), "rb") as f:
        logo = "data:image/svg+xml;base64," + base64.b64encode(f.read()).decode()
    html = KERN_PAGE.replace("__DATA__", json.dumps(data).replace("</", "<\\/")).replace("__LOGO_SRC__", logo)
    with open(out_path, "w", encoding="utf-8", newline="\n") as f:
        f.write(html)
    print("kerning page:", out_path)


if __name__ == "__main__":
    # --as-traced: letters exactly where the reference has them (checks the shapes 1:1)
    AS_TRACED = "--as-traced" in sys.argv
    here = os.path.dirname(os.path.abspath(__file__))
    out = os.path.join(here, "..", "assets", "ui", "skyfare_logo.svg")
    view, out_w = logo_view()
    with open(out, "w", encoding="utf-8", newline="\n") as f:
        f.write(build(view, out_w))
    if "--ref" in sys.argv:
        ref_out = sys.argv[sys.argv.index("--ref") + 1]
        with open(ref_out, "w", encoding="utf-8", newline="\n") as f:
            x0, x1 = min(0, view[0]), max(2000, view[0] + view[2])
            f.write(build((x0, 0, x1 - x0, 690), x1 - x0, background=True))
    _, a, b = title_geometry()
    _, c, d = sub_geometry()
    print(f"title {a:.0f}..{b:.0f}, subtitle {c:.0f}..{d:.0f}, centre {(a + b) / 2:.0f} / {(c + d) / 2:.0f}, "
          f"frame x {view[0]}..{view[0] + view[2]} ({out_w} px wide)")
    report_gaps()
    if "--kerning-page" in sys.argv:
        k = sys.argv.index("--kerning-page") + 1
        page = sys.argv[k] if k < len(sys.argv) and not sys.argv[k].startswith("--") else             os.path.join(here, "..", "export", "logo_kerning.html")
        kerning_page(os.path.abspath(page))
