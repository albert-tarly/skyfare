"""Builds assets/ui/skyfare_logo.svg: SKYFARE / NEON DISPATCH neon logo with the flying taxi.

Run: python tools/make_logo.py [--ref out.svg]   (then Godot --import so the texture refreshes)
     --ref also writes a copy framed like the 2000x690 reference picture, on its dark background,
     for side-by-side checks.

Drawn in the reference picture's pixel space (2000 x 690). Every letter's corners were traced from
the reference outlines (thresholded pixels -> contour -> simplified) and are kept as they sit there,
slant included; corners with a radius are rounded with a quadratic. Letters only ever move
sideways, so their shapes stay 1:1. Godot's SVG importer (ThorVG) draws gradients, clip paths and
feGaussianBlur, which is all this uses (no <text>).
Spacing: SKYFARE's gaps are evened out optically (mean row gap per pair, capped, see title_layout);
SKYFARE and NEON DISPATCH are centred on the same axis, the taxi hangs off to the right.
"""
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

VIEW = (5, 120, 1995, 400)     # the game's crop of the reference frame
OUT_W = 975                     # the file's nominal size (Godot imports it at 2x)
AS_TRACED = False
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
# Drawn by hand in reference px: every point measured on a 10 px grid over the reference at 5x.
# About 40 curved shapes with gradients; the glow comes from a blurred copy (see build()).

# TAXI on the roof lamp: Arial Bold outlines (taken from the font with Godot's TextServer,
# size 256, y down, baseline 0) laid out flat, then projected onto the lamp's front face.
TAXI_FONT = [
    ('T', 0.0, [[(59.88, 0.0), (59.88, -153.0), (5.5, -153.0), (5.5, -184.0), (151.12, -184.0), (151.12, -153.0), (96.88, -153.0), (96.88, 0.0)]]),
    ('A', 156.0, [[(183.88, 0.0), (143.62, 0.0), (127.62, -42.0), (54.38, -42.0), (39.25, 0.0), (0.0, 0.0), (71.38, -184.0), (110.5, -184.0)], [(115.75, -73.0), (90.5, -141.0), (65.75, -73.0)]]),
    ('X', 341.0, [[(0.0, 0.0), (63.39, -95.7), (5.88, -184.0), (49.12, -184.0), (85.41, -128.94), (121.88, -184.0), (164.75, -184.0), (107.14, -95.95), (170.38, 0.0), (125.75, 0.0), (85.14, -62.33), (44.38, 0.0)]]),
    ('I', 512.0, [[(17.5, 0.0), (17.5, -184.0), (54.5, -184.0), (54.5, 0.0)]]),
]
TAXI_TRACK = 14.0       # extra letter spacing (font units), the lamp's lettering is spaced out
# Where the lettering's box lands on the lamp (TL, TR, BR, BL), from the reference's letters:
# the T's stem stands almost upright, the I leans back: the face turns away to the right.
TAXI_QUAD = [(1712.2, 241.3), (1752.0, 237.6), (1756.0, 248.6), (1713.4, 252.6)]


def _homography(quad):
    """Unit square (0,0)(1,0)(1,1)(0,1) -> quad."""
    (x0, y0), (x1, y1), (x2, y2), (x3, y3) = quad
    dx1, dy1 = x1 - x2, y1 - y2
    dx2, dy2 = x3 - x2, y3 - y2
    sx, sy = x0 - x1 + x2 - x3, y0 - y1 + y2 - y3
    den = dx1 * dy2 - dx2 * dy1
    g = (sx * dy2 - dx2 * sy) / den
    h = (dx1 * sy - sx * dy1) / den
    a, b, c = x1 - x0 + g * x1, x3 - x0 + h * x3, x0
    d, e, f = y1 - y0 + g * y1, y3 - y0 + h * y3, y0
    return lambda u, v: ((a * u + b * v + c) / (g * u + h * v + 1), (d * u + e * v + f) / (g * u + h * v + 1))


def taxi_text():
    flat = []
    for i, (_, pen, contours) in enumerate(TAXI_FONT):
        for c in contours:
            flat.append([(x + pen + i * TAXI_TRACK, y) for x, y in c])
    xs = [p[0] for c in flat for p in c]; ys = [p[1] for c in flat for p in c]
    x0, x1, y0, y1 = min(xs), max(xs), min(ys), max(ys)
    H = _homography(TAXI_QUAD)
    parts = []
    for c in flat:
        pts = [H((x - x0) / (x1 - x0), (y - y0) / (y1 - y0)) for x, y in c]
        parts.append("M" + " L".join(f"{x:.2f} {y:.2f}" for x, y in pts) + " Z")
    return " ".join(parts)


TAXI_DEFS = """
<linearGradient id='tBody' gradientUnits='userSpaceOnUse' x1='0' y1='252' x2='0' y2='368'>
<stop offset='0' stop-color='#241a48'/><stop offset='0.45' stop-color='#0b0a1d'/><stop offset='0.8' stop-color='#0f1c48'/><stop offset='1' stop-color='#2452c0'/>
</linearGradient>
<linearGradient id='tBodyTint' gradientUnits='userSpaceOnUse' x1='1608' y1='0' x2='1936' y2='0'>
<stop offset='0' stop-color='#7a4ad0' stop-opacity='0.55'/><stop offset='0.3' stop-color='#3a2a80' stop-opacity='0.12'/>
<stop offset='0.7' stop-color='#1a2a70' stop-opacity='0'/><stop offset='1' stop-color='#2a6ae0' stop-opacity='0.4'/>
</linearGradient>
<linearGradient id='tRim' gradientUnits='userSpaceOnUse' x1='1608' y1='0' x2='1936' y2='0'>
<stop offset='0' stop-color='#d8a0ff'/><stop offset='0.35' stop-color='#7a50d8' stop-opacity='0.5'/>
<stop offset='0.7' stop-color='#3070ff' stop-opacity='0.6'/><stop offset='1' stop-color='#70c8ff'/>
</linearGradient>
<linearGradient id='tGlass' gradientUnits='userSpaceOnUse' x1='1648' y1='278' x2='1752' y2='300'>
<stop offset='0' stop-color='#a476f4'/><stop offset='0.4' stop-color='#6a46c8'/><stop offset='0.75' stop-color='#2c1c66'/><stop offset='1' stop-color='#140c34'/>
</linearGradient>
<linearGradient id='tGold' gradientUnits='userSpaceOnUse' x1='1660' y1='0' x2='1860' y2='0'>
<stop offset='0' stop-color='#ffb02a'/><stop offset='0.4' stop-color='#ffc436'/><stop offset='0.62' stop-color='#ffb21e'/>
<stop offset='0.85' stop-color='#c8641c'/><stop offset='1' stop-color='#6a3030'/>
</linearGradient>
<linearGradient id='tPanel' gradientUnits='userSpaceOnUse' x1='1612' y1='0' x2='1790' y2='0'>
<stop offset='0' stop-color='#c49cff'/><stop offset='0.3' stop-color='#8a62dc'/><stop offset='0.7' stop-color='#4a3490'/><stop offset='1' stop-color='#241a50'/>
</linearGradient>
<linearGradient id='tDeck' gradientUnits='userSpaceOnUse' x1='1850' y1='0' x2='1930' y2='0'>
<stop offset='0' stop-color='#3a70d8'/><stop offset='0.5' stop-color='#8ed4ff'/><stop offset='1' stop-color='#e4faff'/>
</linearGradient>
<linearGradient id='tRoof' gradientUnits='userSpaceOnUse' x1='1700' y1='0' x2='1862' y2='0'>
<stop offset='0' stop-color='#ffc444'/><stop offset='0.45' stop-color='#ffe6a0'/><stop offset='0.7' stop-color='#c89cff'/><stop offset='1' stop-color='#f4f4ff'/>
</linearGradient>
<linearGradient id='tLine' gradientUnits='userSpaceOnUse' x1='1610' y1='0' x2='1790' y2='0'>
<stop offset='0' stop-color='#ff58b8'/><stop offset='0.3' stop-color='#58e8ff'/><stop offset='1' stop-color='#30d0ff'/>
</linearGradient>
<linearGradient id='tSign' gradientUnits='userSpaceOnUse' x1='0' y1='234' x2='0' y2='258'>
<stop offset='0' stop-color='#fff07a'/><stop offset='0.4' stop-color='#ffd41c'/><stop offset='1' stop-color='#ffa812'/>
</linearGradient>
<linearGradient id='tSignEnd' gradientUnits='userSpaceOnUse' x1='1763' y1='236' x2='1772' y2='252'>
<stop offset='0' stop-color='#ffb21c'/><stop offset='1' stop-color='#d86a10'/>
</linearGradient>
<linearGradient id='tRearGlass' gradientUnits='userSpaceOnUse' x1='1750' y1='0' x2='1860' y2='0'>
<stop offset='0' stop-color='#0c0a20'/><stop offset='1' stop-color='#1c1440'/>
</linearGradient>
<radialGradient id='tPod' cx='0.5' cy='0.55' r='0.6'>
<stop offset='0' stop-color='#ffffff'/><stop offset='0.3' stop-color='#b4fcff'/><stop offset='0.7' stop-color='#22e2ff'/><stop offset='1' stop-color='#0a7cff'/>
</radialGradient>
<linearGradient id='tHousing' x1='0' y1='0' x2='0' y2='1'>
<stop offset='0' stop-color='#1a2a78'/><stop offset='0.55' stop-color='#0a1238'/><stop offset='1' stop-color='#2a7cf0'/>
</linearGradient>
"""

BODY_D = ("M1610 330 C1610 322 1616 317 1624 314 C1634 300 1650 283 1668 272 C1680 265 1690 261 1700 259"
          " L1770 252 C1792 251 1812 253 1830 260 C1845 266 1856 272 1862 275"
          " C1885 278 1910 281 1924 287 C1932 291 1935 298 1935 306 L1936 322 C1936 330 1932 336 1926 338"
          " C1890 342 1850 344 1820 348 C1780 354 1720 362 1680 366 C1650 368 1625 364 1615 355"
          " C1609 349 1608 340 1610 330 Z")

# Hover pods = short glowing cylinders: (cx, top y, bottom y, rx, ry); far ones first (drawn behind the body)
PODS = [(1735, 373, 384, 26, 8), (1898, 336, 349, 33, 10), (1800, 341, 355, 37, 11), (1663, 367, 383, 33, 10.5)]


def pod(cx, y0, y1, rx, ry):
    """A hover pod: dark housing (top hidden under the body), lit rim, big glowing underside."""
    r1 = rx * 0.96
    side = (f"M{cx - rx} {y0} L{cx - r1:.1f} {y1} A{r1:.1f} {ry:.1f} 0 0 0 {cx + r1:.1f} {y1}"
            f" L{cx + rx} {y0} A{rx} {ry} 0 0 1 {cx - rx} {y0} Z")
    return (f"<path d='{side}' fill='url(#tHousing)'/>"
            f"<ellipse cx='{cx}' cy='{y0}' rx='{rx}' ry='{ry}' fill='#0a1034'/>"
            f"<ellipse cx='{cx}' cy='{y1}' rx='{r1:.1f}' ry='{ry:.1f}' fill='#3a9cff'/>"
            f"<ellipse cx='{cx}' cy='{y1 + 0.6:.1f}' rx='{r1 * 0.9:.1f}' ry='{ry * 0.82:.1f}' fill='url(#tPod)'/>"
            f"<ellipse cx='{cx - rx * 0.05:.1f}' cy='{y1 + 0.4:.1f}' rx='{rx * 0.42:.1f}' ry='{ry * 0.3:.1f}' fill='#ffffff' fill-opacity='0.9'/>")


def taxi_svg():
    pods = "".join(pod(*p) for p in PODS)
    return f"""<g stroke-linecap='round' stroke-linejoin='round'>
<!-- pods behind the body: far front and far rear -->
{pod(*PODS[0])}{pod(*PODS[1])}
<!-- body -->
<path d='{BODY_D}' fill='url(#tBody)'/>
<path d='{BODY_D}' fill='url(#tBodyTint)'/>
<!-- rear window with a violet reflection -->
<path d='M1745 268 C1760 260 1790 256 1815 257 C1835 260 1852 268 1860 275 L1770 284 C1764 282 1756 279 1750 275 Z' fill='url(#tRearGlass)'/>
<path d='M1798 258 C1815 258 1834 265 1848 273 L1841 275 C1828 268 1812 263 1796 262 Z' fill='#a070ff' fill-opacity='0.7'/>
<!-- side windows, A- and B-pillars -->
<path d='M1643 309 C1648 296 1660 283 1676 274 C1690 267 1712 264 1728 265 C1742 268 1752 279 1760 290 L1662 315 C1652 317 1644 315 1643 309 Z' fill='url(#tGlass)'/>
<path d='M1660 300 C1672 284 1690 272 1712 268 L1700 276 C1684 282 1672 292 1664 304 Z' fill='#c8a8ff' fill-opacity='0.28'/>
<path d='M1684 274 L1664 311' stroke='#a8ecff' stroke-width='1.7' fill='none'/>
<path d='M1724 266 C1720 276 1721 288 1728 296' stroke='#140c2a' stroke-width='3' fill='none'/>
<!-- violet side panel, gold taxi stripe, deck -->
<path d='M1611 328 C1614 321 1620 318 1630 317 L1662 318 L1762 297 L1790 296 L1790 301 L1664 330 L1612 340 Z' fill='url(#tPanel)'/>
<path d='M1658 314.5 L1758 290.5 C1776 284 1800 280.5 1830 279.5 L1856 279 C1850 284 1830 287.5 1812 290 C1792 292 1776 294 1762 295.5 L1661 318 Z' fill='url(#tGold)'/>
<path d='M1858 276 C1880 278 1905 281 1922 286 C1928 289 1931 292 1930 294 C1915 292 1890 290 1860 288 C1850 287 1846 283 1852 279 Z' fill='url(#tDeck)'/>
<!-- rim light round the body, roof edges -->
<path d='{BODY_D}' fill='none' stroke='url(#tRim)' stroke-width='1.4'/>
<path d='M1618 320 C1628 304 1646 285 1668 272 C1680 265 1692 261 1700 259' stroke='#ffa63a' stroke-width='2.2' fill='none'/>
<path d='M1700 258.5 L1770 251.8 C1792 250.8 1812 252.8 1830 259.8 C1845 265.5 1856 271 1862 275' stroke='url(#tRoof)' stroke-width='2.4' fill='none'/>
<path d='M1612 340 C1630 336 1648 332 1664 329 L1790 301' stroke='url(#tLine)' stroke-width='1.9' fill='none'/>
<!-- tail: lights, cyan lines, bumper edge -->
<path d='M1924 288 C1933 293 1936 305 1936 320 C1936 330 1932 336 1926 338' stroke='#68ccff' stroke-width='1.7' fill='none'/>
<path d='M1822 317 L1856 314' stroke='#c84a32' stroke-width='1.2' fill='none' stroke-opacity='0.85'/>
<path d='M1806 330 L1904 324' stroke='#3ed4ff' stroke-width='1.4' fill='none'/>
<path d='M1872 324.6 L1904 323' stroke='#c0ffff' stroke-width='2' fill='none'/>
<path d='M1680 362 C1710 358 1740 355 1760 352' stroke='#5ab8ff' stroke-width='1.2' fill='none' stroke-opacity='0.8'/>
<path d='M1664 331 C1665 342 1666 352 1668 362' stroke='#30407a' stroke-width='1' fill='none' stroke-opacity='0.8'/>
<path d='M1813 304.5 L1849 300.5' stroke='#ff2a50' stroke-width='5' fill='none'/>
<path d='M1813 304.5 L1849 300.5' stroke='#ffd6dc' stroke-width='1.6' fill='none'/>
<path d='M1916 297.5 L1933 300' stroke='#ff2a7a' stroke-width='4.6' fill='none'/>
<path d='M1916 297.5 L1933 300' stroke='#ffe0f0' stroke-width='1.5' fill='none'/>
<path d='M1611 342.5 L1625 339.5' stroke='#ff4fa8' stroke-width='3' fill='none'/>
<path d='M1611 342.5 L1625 339.5' stroke='#ffd0ec' stroke-width='1' fill='none'/>
<!-- near pods -->
{pod(*PODS[2])}{pod(*PODS[3])}
<!-- roof lamp: front face, end face, top highlight, lettering -->
<path d='M1693 258.5 L1696.5 246 C1698 240 1701 236.5 1706 235.8 L1757 233.8 C1760 233.7 1762 234.5 1763.5 236 L1766 252.2 C1750 253.2 1720 256.5 1693 258.5 Z' fill='url(#tSign)'/>
<path d='M1763.5 236 C1767 240 1771 246 1774.5 251 L1766 252.2 Z' fill='url(#tSignEnd)'/>
<path d='M1697.5 243 C1699.5 238 1702.5 236.2 1707 235.9 L1757 234' stroke='#fffbe0' stroke-width='1.3' fill='none' stroke-opacity='0.9'/>
<path d='{taxi_text()}' fill='#2a1206' fill-rule='evenodd'/>
</g>"""


CAR_AT = (1560.0, 210.0)   # anchor the speed trail was laid out from


def taper(x0, y0, x1, y1, w0, w1, fill, opacity=1.0, blur=None, sag=0.0):
    """A streak from (x0, y0) w0 wide to (x1, y1) w1 wide, bowed by sag px at the middle."""
    mx, my = (x0 + x1) / 2, (y0 + y1) / 2 + sag
    wm = (w0 + w1) / 2
    d = (f"M{x0:.1f} {y0 - w0 / 2:.1f} Q{mx:.1f} {my - wm:.1f} {x1:.1f} {y1 - w1 / 2:.1f} "
         f"L{x1:.1f} {y1 + w1 / 2:.1f} Q{mx:.1f} {my + wm:.1f} {x0:.1f} {y0 + w0 / 2:.1f} Z")
    f = f" filter='url(#{blur})'" if blur else ""
    o = f" fill-opacity='{opacity:g}'" if opacity < 1 else ""
    return f"<path d='{d}' fill='{fill}'{o}{f}/>"



def build(view, out_w, background=False):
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
    sub_mid = SUB_TOP + SUB_H / 2
    vx, vy, vw, vh = view
    out_h = out_w * vh / vw
    rule = 250.0
    rgap = 48.0
    lx1, rx0 = sx0 - rgap, sx1 + rgap
    rules = "\n".join([
        taper(lx1 - rule, sub_mid, lx1, sub_mid, 0.8, 7, "#ff1cc8", 0.55, "blurS"),
        taper(lx1 - rule, sub_mid, lx1, sub_mid, 0.6, 5, "url(#ruleL)"),
        taper(rx0 + rule, sub_mid, rx0, sub_mid, 0.8, 7, "#05e0ff", 0.55, "blurS"),
        taper(rx0 + rule, sub_mid, rx0, sub_mid, 0.6, 5, "url(#ruleR)"),
    ])
    car = taxi_svg()
    cx, cy = CAR_AT
    cx += tx1 - 1570.0     # the taxi keeps its distance from the E's tip
    car_dx = tx1 - 1570.0
    tail = (cx + 52, cy + 140)    # where the trail meets the car
    trail_y = 386.0
    ty = 388.0
    fx, fy = 1608.0 + car_dx, 322.0      # the taxi's nose, where the trail fan ends
    trail = "\n".join([
        taper(55, ty, 1600, ty - 14, 10, 44, "url(#trail)", 0.6, "blurM", sag=-2),
        taper(700, ty + 14, 1560, ty + 6, 1, 4, "#2a7cff", 0.6, sag=-1),
        taper(55, ty, 1560, ty - 8, 2.4, 10, "url(#trail)", sag=-2),
        taper(300, ty - 0.3, 1500, ty - 7, 0.6, 3.2, "#ffffff", 0.8),
        # the thin ray the taxi's roof throws back (measured at 5x on the reference)
        taper(1500 + car_dx, 314, 1692 + car_dx, 261, 2, 12, "#ff4cf0", 0.55, "blurS"),
        taper(1520 + car_dx, 311, 1692 + car_dx, 261, 0.4, 4.6, "url(#ray)"),
        taper(1590 + car_dx, 293, 1690 + car_dx, 261.5, 0.3, 1.6, "#ffffff", 0.85),
        # the fan into the taxi's nose
        taper(1340, ty - 6, fx + 30, fy + 30, 8, 80, "#30d8ff", 0.55, "blurM", sag=2),
        taper(1330, ty - 40, fx + 50, fy - 14, 6, 44, "#8a48ff", 0.55, "blurM", sag=6),
        taper(1420, ty - 10, fx + 10, fy + 24, 2, 34, "#e8ffff", 0.6, "blurS", sag=3),
        taper(1260, ty - 4, fx + 5, fy + 28, 2, 30, "#18d8ff", 0.85, "blurS", sag=2),
        taper(1300, ty + 9, fx + 30, fy + 56, 3, 24, "#1a6cff", 0.8, "blurS"),
        taper(1360, ty - 34, fx + 15, fy - 22, 1, 18, "#a45cff", 0.85, "blurS", sag=4),
        taper(1420, ty - 41, fx + 10, fy - 7, 1, 8, "#e070ff", 0.8, sag=2),
        taper(1400, ty - 14, fx + 2, fy + 10, 1, 14, "#f4ffff", 0.95, "blurS", sag=4),
        taper(1460, ty - 20, fx, fy + 18, 0.6, 6, "#ffffff", 0.9, sag=2),
        taper(1380, ty - 6, fx + 8, fy + 34, 0.8, 8, "#8ff8ff", 0.9, sag=1),
        taper(1460, ty + 6, fx + 40, fy + 56, 0.6, 5, "#c8fcff", 0.8),
        taper(1430, ty - 58, 1530, ty - 66, 0.4, 2, "#c890ff", 0.7),
        taper(1480, ty - 46, 1560, ty - 52, 0.4, 2, "#ffffff", 0.6),
    ])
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
<linearGradient id='trail' gradientUnits='userSpaceOnUse' x1='50' y1='0' x2='{tail[0]:.0f}' y2='0'>
<stop offset='0' stop-color='#ff1cb4' stop-opacity='0'/><stop offset='0.06' stop-color='#ff1cc8'/><stop offset='0.3' stop-color='#e02ef9'/>
<stop offset='0.5' stop-color='#7aa0ff'/><stop offset='0.72' stop-color='#00e8ff'/><stop offset='1' stop-color='#7ff8ff'/>
</linearGradient>
<linearGradient id='ray' gradientUnits='userSpaceOnUse' x1='{1520 + car_dx:.0f}' y1='0' x2='{1692 + car_dx:.0f}' y2='0'>
<stop offset='0' stop-color='#4a6cff' stop-opacity='0.2'/><stop offset='0.45' stop-color='#b070ff'/><stop offset='0.8' stop-color='#ff9cff'/><stop offset='1' stop-color='#ffe0ff'/>
</linearGradient>
<linearGradient id='ruleL' gradientUnits='userSpaceOnUse' x1='{sx0 - rgap - rule:.0f}' y1='0' x2='{sx0 - rgap:.0f}' y2='0'>
<stop offset='0' stop-color='#ff1cb4' stop-opacity='0.1'/><stop offset='0.5' stop-color='#ff1cc8'/><stop offset='1' stop-color='#ff4ade'/>
</linearGradient>
<linearGradient id='ruleR' gradientUnits='userSpaceOnUse' x1='{sx1 + rgap:.0f}' y1='0' x2='{sx1 + rgap + rule:.0f}' y2='0'>
<stop offset='0' stop-color='#22f0ff'/><stop offset='0.5' stop-color='#05e4ff'/><stop offset='1' stop-color='#05c8ff' stop-opacity='0.1'/>
</linearGradient>
<linearGradient id='subFill' gradientUnits='userSpaceOnUse' x1='0' y1='{SUB_TOP:g}' x2='0' y2='{SUB_TOP + SUB_H:g}'>
<stop offset='0' stop-color='#5ef4ff'/><stop offset='0.5' stop-color='#08e6ff'/><stop offset='1' stop-color='#00c8f4'/>
</linearGradient>
<linearGradient id='carBody' x1='0' y1='0' x2='0' y2='1'>
<stop offset='0' stop-color='#2c2450'/><stop offset='0.5' stop-color='#151233'/><stop offset='1' stop-color='#07061a'/>
</linearGradient>
<linearGradient id='carSide' x1='0' y1='0' x2='1' y2='0'>
<stop offset='0' stop-color='#5a3c9a' stop-opacity='0.75'/><stop offset='0.25' stop-color='#2a2060' stop-opacity='0.4'/>
<stop offset='0.55' stop-color='#0c0a20' stop-opacity='0'/><stop offset='1' stop-color='#2a4aa0' stop-opacity='0.45'/>
</linearGradient>
<linearGradient id='carHood' x1='0' y1='0' x2='1' y2='0'>
<stop offset='0' stop-color='#ffe0ff' stop-opacity='0.9'/><stop offset='1' stop-color='#9a7aff' stop-opacity='0.6'/>
</linearGradient>
<linearGradient id='carGlass' x1='0' y1='0' x2='1' y2='1'>
<stop offset='0' stop-color='#8a5ad8'/><stop offset='0.6' stop-color='#3a2a80'/><stop offset='1' stop-color='#140f3a'/>
</linearGradient>
<linearGradient id='carGlassDark' x1='0' y1='0' x2='1' y2='1'>
<stop offset='0' stop-color='#3a2e70'/><stop offset='1' stop-color='#0c0a24'/>
</linearGradient>
<linearGradient id='carYellow' x1='0' y1='0' x2='1' y2='0'>
<stop offset='0' stop-color='#ffd84a'/><stop offset='1' stop-color='#ff9a1a'/>
</linearGradient>
<linearGradient id='carDeck' x1='0' y1='0' x2='1' y2='0'>
<stop offset='0' stop-color='#ffc832'/><stop offset='0.35' stop-color='#e8961e'/><stop offset='0.75' stop-color='#8a4a2a'/><stop offset='1' stop-color='#3a2040'/>
</linearGradient>
<linearGradient id='carSign' x1='0' y1='0' x2='0' y2='1'>
<stop offset='0' stop-color='#ffe066'/><stop offset='1' stop-color='#ffb21e'/>
</linearGradient>
<radialGradient id='podGlow' cx='0.5' cy='0.6' r='0.55'>
<stop offset='0' stop-color='#ffffff'/><stop offset='0.35' stop-color='#a8faff'/><stop offset='0.75' stop-color='#22dcff'/><stop offset='1' stop-color='#0a7aff'/>
</radialGradient>
<clipPath id='titleClip'><path d='{title_d}' clip-rule='evenodd'/></clipPath>
</defs>
{bg}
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

<!-- NEON DISPATCH + side rules -->
<path d='{sub_d}' fill-rule='evenodd' fill='#00d8ff' fill-opacity='0.55' filter='url(#blurM)'/>
<path d='{sub_d}' fill-rule='evenodd' fill='url(#subFill)'/>
{rules}

<!-- the taxi -->
<defs>
<filter id='carGlow' filterUnits='userSpaceOnUse' x='-2000' y='-1000' width='6000' height='3000'><feGaussianBlur stdDeviation='9'/></filter>
{TAXI_DEFS}
<g id='taxiArt'>{car}</g>
</defs>
<g transform='translate({car_dx:g} 0)'>
<use href='#taxiArt' filter='url(#carGlow)' opacity='0.75'/>
<ellipse cx='1772' cy='318' rx='190' ry='92' fill='#1a5cff' fill-opacity='0.35' filter='url(#blurL)'/>
<ellipse cx='1730' cy='250' rx='55' ry='26' fill='#ff8a10' fill-opacity='0.7' filter='url(#blurL)'/>
<ellipse cx='1680' cy='384' rx='60' ry='14' fill='#20e8ff' fill-opacity='0.7' filter='url(#blurL)'/>
<ellipse cx='1800' cy='368' rx='55' ry='14' fill='#20e8ff' fill-opacity='0.6' filter='url(#blurL)'/>
<ellipse cx='1880' cy='352' rx='45' ry='12' fill='#20e8ff' fill-opacity='0.55' filter='url(#blurL)'/>
<use href='#taxiArt'/>
</g>
</svg>
"""


if __name__ == "__main__":
    # --as-traced: letters exactly where the reference has them (checks the shapes 1:1)
    AS_TRACED = "--as-traced" in sys.argv
    here = os.path.dirname(os.path.abspath(__file__))
    out = os.path.join(here, "..", "assets", "ui", "skyfare_logo.svg")
    with open(out, "w", encoding="utf-8", newline="\n") as f:
        f.write(build(VIEW, OUT_W))
    if "--ref" in sys.argv:
        ref_out = sys.argv[sys.argv.index("--ref") + 1]
        with open(ref_out, "w", encoding="utf-8", newline="\n") as f:
            f.write(build((0, 0, 2000, 690), 2000, background=True))
    _, a, b = title_geometry()
    _, c, d = sub_geometry()
    print(f"title {a:.0f}..{b:.0f}, subtitle {c:.0f}..{d:.0f}, centre {(a + b) / 2:.0f} / {(c + d) / 2:.0f}")
    report_gaps()
