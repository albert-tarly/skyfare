"""The square (1:1) Skyfare logo: the big taxi over a neon skyline, a swoosh trail curling in from the
left, SKYFARE + NEON DISPATCH under it (store page, icon, socials).

    python tools/make_logo_square.py [--transparent]   -> art/logo/skyfare_logo_square.svg
                                                          + skyfare_logo_square_no_city.svg (no towers)

Laid out in the owner's square reference's pixels (1254 x 1254). The sign (SKYFARE with the owner's
kerning, NEON DISPATCH) comes from tools/make_logo.py, the taxi from art/logo/skyfare_taxi.svg (traced
from the 3D model); the skyline, arc, swoosh, rules and the light the scene throws on the taxi are drawn
here as smooth gradient shapes.

The towers were traced from the reference and moved by SHIFT with the taxi (centres the picture). The
swoosh is drawn round our taxi: its lines near the car run with the taxi's perspective (its sides climb
~13-19 degrees to the back, converging on a point far down-left, VANISH), the loop stays round.
"""
import math
import os
import random
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_logo as ml  # noqa: E402

SIZE = 1254.0
OUT = 1024                      # the file's nominal size in px
BG = "#04061a"

# The sign: one scale for SKYFARE and NEON DISPATCH, centred on CENTRE_X
SIGN_SCALE = 0.76
CENTRE_X = 627.0
TITLE_TOP = 672.0
UNDERLINE_Y = 842.0
SIDE_RULES = False              # the thin lines either side of NEON DISPATCH (off: owner, 2026-12-10)

# Everything above the sign moves by SHIFT from where it was traced (centres the picture)
SHIFT = (-50.0, -14.0)

# The taxi (art/logo/skyfare_taxi.svg's body spans about x 1620..1940, y 235..385 in its own px)
TAXI_SCALE = 2.2
TAXI_AT = (372.0 + SHIFT[0], 262.0 + SHIFT[1])   # where that box's top-left lands
DARKEN = 0.42                   # the taxi's dark paint and shading, this much of its colour (deeper blacks)

# The taxi's perspective: its lengthwise lines meet far down-left of the picture (measured on the hood,
# the side stripes and the hover pads)
VANISH = (-750.0, 841.0)

# The arc over the city: a true circle round ARC_CX, top at ARC_TOP, through ARC_THROUGH
ARC_CX, ARC_TOP, ARC_THROUGH = 620.0, 156.0, (345.0, 318.0)
ARC_SPAN = (162.0, 18.0)        # its ends, degrees (they sink behind the towers)


def sx(p):
    return (p[0] + SHIFT[0], p[1] + SHIFT[1])


# ---------------------------------------------------------------- smooth shapes
def catmull(points, n=24):
    """Dense points along a Catmull-Rom curve through `points`."""
    pts = [points[0]] + list(points) + [points[-1]]
    out = []
    for i in range(1, len(pts) - 2):
        p0, p1, p2, p3 = pts[i - 1], pts[i], pts[i + 1], pts[i + 2]
        for k in range(n):
            t = k / n
            t2, t3 = t * t, t * t * t
            out.append(tuple(0.5 * (2 * p1[j] + (-p0[j] + p2[j]) * t + (2 * p0[j] - 5 * p1[j] + 4 * p2[j] - p3[j]) * t2
                                    + (-p0[j] + 3 * p1[j] - 3 * p2[j] + p3[j]) * t3) for j in range(2)))
    out.append(points[-1])
    return out


def smooth_path(points, closed=True):
    """A path of cubic curves through the points (Catmull-Rom turned into Bezier handles)."""
    n = len(points)
    get = (lambda i: points[i % n]) if closed else (lambda i: points[max(0, min(n - 1, i))])
    d = [f"M{points[0][0]:.1f} {points[0][1]:.1f}"]
    for i in range(n if closed else n - 1):
        p0, p1, p2, p3 = get(i - 1), get(i), get(i + 1), get(i + 2)
        c1 = (p1[0] + (p2[0] - p0[0]) / 6, p1[1] + (p2[1] - p0[1]) / 6)
        c2 = (p2[0] - (p3[0] - p1[0]) / 6, p2[1] - (p3[1] - p1[1]) / 6)
        d.append(f"C{c1[0]:.1f} {c1[1]:.1f} {c2[0]:.1f} {c2[1]:.1f} {p2[0]:.1f} {p2[1]:.1f}")
    return " ".join(d) + (" Z" if closed else "")


def ribbon(spine, width, offset=0.0, step=4):
    """A closed smooth shape along `spine` (dense points): width(t) wide, shifted offset(t) sideways."""
    left, right = [], []
    n = len(spine)
    for i, p in enumerate(spine):
        a, b = spine[max(0, i - 1)], spine[min(n - 1, i + 1)]
        dx, dy = b[0] - a[0], b[1] - a[1]
        ln = math.hypot(dx, dy) or 1.0
        nx, ny = -dy / ln, dx / ln
        t = i / (n - 1)
        o = offset(t) if callable(offset) else offset
        w = width(t) / 2
        left.append((p[0] + nx * (o + w), p[1] + ny * (o + w)))
        right.append((p[0] + nx * (o - w), p[1] + ny * (o - w)))
    pts = left[::step] + [left[-1]] + right[::-1][::step] + [right[0]]
    return smooth_path(pts)


def bump(t, peak, rise, fall, lo0, hi, lo1):
    """lo0 at t=0, easing up to hi at `peak` over `rise`, back down to lo1 at t=1 over `fall`."""
    if t < peak:
        k = max(0.0, 1 - (peak - t) / rise) if rise else 1.0
        return lo0 + (hi - lo0) * (0.5 - 0.5 * math.cos(math.pi * k))
    k = max(0.0, 1 - (t - peak) / fall) if fall else 1.0
    return lo1 + (hi - lo1) * (0.5 - 0.5 * math.cos(math.pi * k))


# ---------------------------------------------------------------- the taxi
def taxi_to_square(p):
    return (TAXI_AT[0] + (p[0] - 1620) * TAXI_SCALE, TAXI_AT[1] + (p[1] - 235) * TAXI_SCALE)


def taxi_transform():
    return f"translate({TAXI_AT[0] - 1620 * TAXI_SCALE:.2f} {TAXI_AT[1] - 235 * TAXI_SCALE:.2f}) scale({TAXI_SCALE:g})"


def _deepen(m):
    """A dark, greyish colour of the taxi made darker (paint, shading, glass); bright and neon ones kept."""
    h = m.group(1)
    r, g, b = int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)
    hi, lo = max(r, g, b), min(r, g, b)
    sat = (hi - lo) / hi if hi else 0.0
    if hi / 255 < 0.78 and sat < 0.65:
        r, g, b = (round(v * DARKEN) for v in (r, g, b))
    return "#%02x%02x%02x" % (r, g, b)


NOSE_GLOW = ("#f4f8ff", 1660.0, 1760.0)   # the taxi's own glow: this white from its nose, blue again by x2 (taxi px)


def _white_nose_glow(m):
    """The taxi's body glow, deep blue in the art, made white towards the nose: over the bright streaks
    there the blue read as a dark violet shadow."""
    ops = [float(v) for v in re.findall(r"stop-opacity='([\d.]+)'", m.group(0))]
    top, mid = max(ops), sum(ops) / len(ops)
    c, x1, x2 = NOSE_GLOW
    return (f"<linearGradient id='{m.group(1)}' gradientUnits='userSpaceOnUse' x1='{x1:g}' y1='0' x2='{x2:g}' y2='0'>"
            f"<stop offset='0' stop-color='{c}' stop-opacity='{top:.3f}'/><stop offset='1' stop-color='#1e46ff' "
            f"stop-opacity='{mid:.3f}'/></linearGradient>")


def taxi_art():
    art = re.sub(r"#([0-9a-fA-F]{6})\b", _deepen, ml.taxi_art())
    return re.sub(r"<linearGradient id='(txBodyGlow\d)'.*?</linearGradient>", _white_nose_glow, art, flags=re.S)


def body_path():
    s = ml.taxi_art()
    return re.search(r"<path id='txG_body0' d='([^']*)'", s).group(1)


def body_points():
    """The taxi body's outline, sampled, in square px."""
    nums = lambda t: [float(v) for v in re.findall(r"-?\d+(?:\.\d+)?", t)]
    pts, cur = [], (0.0, 0.0)
    for cmd, args in re.findall(r"([MCZ])([^MCZ]*)", body_path()):
        v = nums(args)
        if cmd == "M":
            cur = (v[0], v[1])
            pts.append(cur)
        elif cmd == "C":
            for k in range(0, len(v), 6):
                p1, p2, p3 = (v[k], v[k + 1]), (v[k + 2], v[k + 3]), (v[k + 4], v[k + 5])
                steps = max(8, int(math.dist(cur, p3) * TAXI_SCALE / 1.5))     # a point every ~1.5 px
                for i in range(1, steps + 1):
                    t = i / steps
                    a, b, c, d = (1 - t) ** 3, 3 * (1 - t) ** 2 * t, 3 * (1 - t) * t * t, t ** 3
                    pts.append((a * cur[0] + b * p1[0] + c * p2[0] + d * p3[0], a * cur[1] + b * p1[1] + c * p2[1] + d * p3[1]))
                cur = p3
    return [taxi_to_square(p) for p in pts]


def silhouette(pts, axis, pick, lo, hi, step=6.0):
    """Edge of the outline: for each `axis` value (0 = x, 1 = y) from lo to hi, the min or max of the other."""
    out = []
    v = lo
    while v <= hi:
        near = [p for p in pts if abs(p[axis] - v) <= step / 2]
        if near:
            e = pick(p[1 - axis] for p in near)
            out.append((v, e) if axis == 0 else (e, v))
        v += step
    return out


# ---------------------------------------------------------------- skyline
# Traced from the reference: (x0, x1, roof y, roof, spire (x, top) or None, colour, window colour, near)
# roofs: flat, gable (pointed), slantL / slantR (lower on that side), step (narrower crown on top)
TOWERS = [
    # far towers filling the gaps, dim
    (556, 590, 330, "flat", None, "#3a3ccf", "#6a8cff", False), (594, 622, 352, "slantR", None, "#5a3ccf", "#8a8cff", False),
    (824, 848, 296, "flat", None, "#4a3cd0", "#8aa0ff", False), (948, 972, 318, "slantL", None, "#3a4cd0", "#7ab0ff", False),
    # the left cluster, behind the trail
    (366, 383, 358, "slantL", (378, 330), "#b04cff", "#ff9cf4", True),
    (400, 420, 303, "gable", (410, 276), "#ff3cd2", "#ffffff", True),
    (421, 434, 347, "flat", None, "#8a5cff", "#d0b8ff", True),
    (449, 470, 335, "gable", (459.5, 314), "#6a6cff", "#c8e0ff", True),
    (484, 498, 295, "slantL", (495, 256), "#3a7cff", "#a8f0ff", True),
    (508, 521, 289, "step", (514.5, 270), "#ff40e0", "#ffc8ff", True),
    # the right cluster (the reference's last few towers on the far right left out: the picture leaned right)
    (788, 810, 275, "flat", (799, 258), "#c040ff", "#ffb0ff", True),
    (818, 840, 236, "gable", (829, 203), "#ff3cd8", "#ffe0ff", True),
    (843, 854, 264, "flat", None, "#d040ff", "#ff9cf8", True),
    (863, 911, 158, "step", (885, 122), "#ff3cd8", "#58e8ff", True),
    (925, 948, 261, "slantL", (929, 233), "#b050ff", "#40e8ff", True),
    (963, 978, 311, "flat", None, "#ff50e0", "#ffc0ff", True),
    (990, 1004, 344, "flat", (997, 328), "#4a6cff", "#a0c8ff", True),
    (1019, 1050, 261, "step", (1034.5, 222), "#30d0ff", "#d0ffff", True),
    (1066, 1085, 322, "slantL", None, "#30c8ff", "#c0ffff", True),
]
CITY_FLOOR = 640.0              # the towers' bottom (traced px), hidden by the fade
CITY_FADE = 440.0               # they fade out completely by this height (traced px): no towers low on the right


def tower_outline(x0, x1, top, roof):
    b, w = CITY_FLOOR, x1 - x0
    if roof == "gable":
        return [(x0, b), (x0, top + 0.45 * w), ((x0 + x1) / 2, top), (x1, top + 0.45 * w), (x1, b)]
    if roof == "slantL":
        return [(x0, b), (x0, top + 0.5 * w), (x1, top), (x1, b)]
    if roof == "slantR":
        return [(x0, b), (x0, top), (x1, top + 0.5 * w), (x1, b)]
    if roof == "step":
        i = 0.18 * w
        shoulder = top + max(26.0, 1.6 * w)
        return [(x0, b), (x0, shoulder), (x0 + i, shoulder), (x0 + i, top + 0.35 * w), (x1 - i, top),
                (x1 - i, shoulder), (x1, shoulder), (x1, b)]
    return [(x0, b), (x0, top), (x1, top), (x1, b)]


def skyline():
    """(defs, shadows, towers): the shadows go down first, over the arc, so it sinks behind the towers."""
    defs, shadows, layers = [], [], []
    floor = CITY_FLOOR + SHIFT[1]
    for i, (x0, x1, top, roof, spire, c, wc, near) in enumerate(TOWERS):
        x0, x1, top = x0 + SHIFT[0], x1 + SHIFT[0], top + SHIFT[1]
        if spire:
            spire = sx(spire)
        gid = f"tw{i}"
        a = 1.0 if near else 0.45
        fade = CITY_FADE + SHIFT[1]
        defs.append(f"<linearGradient id='{gid}' gradientUnits='userSpaceOnUse' x1='0' y1='{top:g}' x2='0' y2='{fade:g}'>"
                    f"<stop offset='0' stop-color='{c}' stop-opacity='{0.95 * a:.2f}'/>"
                    f"<stop offset='0.3' stop-color='{c}' stop-opacity='{0.7 * a:.2f}'/>"
                    f"<stop offset='0.55' stop-color='#3a34d8' stop-opacity='{0.6 * a:.2f}'/>"
                    f"<stop offset='0.8' stop-color='#1a1a8a' stop-opacity='{0.3 * a:.2f}'/>"
                    f"<stop offset='1' stop-color='#10106a' stop-opacity='0'/></linearGradient>"
                    f"<linearGradient id='{gid}e' gradientUnits='userSpaceOnUse' x1='0' y1='{top:g}' x2='0' y2='{fade:g}'>"
                    f"<stop offset='0' stop-color='#ffffff' stop-opacity='{a:.2f}'/><stop offset='0.2' stop-color='{c}' stop-opacity='{a:.2f}'/>"
                    f"<stop offset='0.7' stop-color='{c}' stop-opacity='{0.3 * a:.2f}'/><stop offset='1' stop-color='{c}' stop-opacity='0'/></linearGradient>"
                    f"<linearGradient id='{gid}k' gradientUnits='userSpaceOnUse' x1='0' y1='{top:g}' x2='0' y2='{fade:g}'>"
                    f"<stop offset='0' stop-color='#080a2a' stop-opacity='{0.9 * a:.2f}'/><stop offset='0.7' stop-color='#080a2a' stop-opacity='{0.6 * a:.2f}'/>"
                    f"<stop offset='1' stop-color='#080a2a' stop-opacity='0'/></linearGradient>"
                    f"<linearGradient id='{gid}w' gradientUnits='userSpaceOnUse' x1='0' y1='{top:g}' x2='0' y2='{fade:g}'>"
                    f"<stop offset='0' stop-color='#ffffff' stop-opacity='{0.12 * a:.2f}'/><stop offset='1' stop-color='#ffffff' stop-opacity='0'/></linearGradient>")
        pts = [(px, py + SHIFT[1] if py == CITY_FLOOR else py) for px, py in tower_outline(x0, x1, top, roof)]
        d = "M" + " L".join(f"{px:.1f} {py:.1f}" for px, py in pts) + " Z"
        if near:     # the shadow it throws round itself (darkens the arc where it passes behind)
            shadows.append(f"<path d='{d}' fill='url(#{gid}k)' stroke='#020312' stroke-width='14' stroke-linejoin='round' "
                           f"fill-opacity='0.9' stroke-opacity='0.9' filter='url(#qM)'/>")
        out = []
        if near:     # its own glow, fading with it
            out.append(f"<path d='{d}' fill='url(#{gid}e)' fill-opacity='0.5' filter='url(#qM)'/>")
        out.append(f"<path d='{d}' fill='url(#{gid}k)'/><path d='{d}' fill='url(#{gid})'/>")
        # the lit left face: a lighter strip down the left third
        w = x1 - x0
        y_left = pts[1][1]
        y_in = y_left if roof in ("step", "flat") else y_left + (pts[2][1] - y_left) * 0.3 / max(0.01, (pts[2][0] - x0) / w)
        out.append(f"<path d='M{x0:.1f} {floor:g} L{x0:.1f} {y_left:.1f} L{x0 + 0.3 * w:.1f} {y_in:.1f} "
                   f"L{x0 + 0.3 * w:.1f} {floor:g} Z' fill='url(#{gid}w)'/>")
        edge = "M" + " L".join(f"{px:.1f} {py:.1f}" for px, py in pts)
        out.append(f"<path d='{edge}' fill='none' stroke='url(#{gid}e)' stroke-width='1.8' stroke-linejoin='round'/>")
        if spire:
            spx, spt = spire
            out.append(f"<path d='M{spx:.1f} {top + 4:.1f} L{spx:.1f} {spt:.1f}' stroke='{c}' stroke-width='2' stroke-linecap='round'/>"
                       f"<path d='M{spx:.1f} {top:.1f} L{spx:.1f} {spt:.1f}' stroke='#ffffff' stroke-width='0.8' stroke-opacity='{a:.2f}'/>"
                       f"<circle cx='{spx:.1f}' cy='{spt:.1f}' r='5' fill='{c}' fill-opacity='{0.7 * a:.2f}' filter='url(#qS)'/>")

        layers.append("".join(out))
    return "".join(defs), "\n".join(shadows), "\n".join(layers)


# ---------------------------------------------------------------- the arc
def arc_circle():
    dx, h = ARC_CX - ARC_THROUGH[0], ARC_THROUGH[1] - ARC_TOP
    r = (dx * dx + h * h) / (2 * h)
    return ARC_CX, ARC_TOP + r, r


def arc_point(deg):
    cx, cy, r = arc_circle()
    return cx + r * math.cos(math.radians(deg)), cy - r * math.sin(math.radians(deg))


def arc():
    """A true circle (SVG arc), glow + colour + a white core; its ends sink behind the towers."""
    cx, cy, r = arc_circle()
    (x0, y0), (x1, y1) = arc_point(ARC_SPAN[0]), arc_point(ARC_SPAN[1])
    d = f"M{x0:.1f} {y0:.1f} A{r:.1f} {r:.1f} 0 0 1 {x1:.1f} {y1:.1f}"
    return (f"<path d='{d}' fill='none' stroke='url(#arcG)' stroke-width='22' stroke-opacity='0.6' filter='url(#qM)'/>"
            f"<path d='{d}' fill='none' stroke='url(#arcG)' stroke-width='9' stroke-opacity='0.8' filter='url(#qS)'/>"
            f"<path d='{d}' fill='none' stroke='url(#arcG)' stroke-width='6' stroke-linecap='round'/>"
            f"<path d='{d}' fill='none' stroke='url(#arcW)' stroke-width='2.2' stroke-linecap='round'/>")


# ---------------------------------------------------------------- swoosh
# The trail's two edges round our taxi: from behind the windshield down along the hood's slope, out left
# round the loop, then back right under the car, climbing with its perspective
OUTER = [(525, 318), (450, 341), (350, 373), (250, 409), (162, 448), (92, 488), (56, 530), (50, 572), (66, 608),
         (134, 636), (236, 648), (360, 650), (520, 642), (720, 624), (920, 604), (1060, 590), (1150, 581)]
INNER = [(525, 345), (450, 372), (350, 410), (250, 449), (180, 484), (134, 522), (120, 560), (138, 592), (206, 610),
         (330, 609), (500, 602), (700, 588), (900, 571), (1060, 560), (1150, 557)]
# The stripes across it: (centre, half width) as fractions outer -> inner, each half width swelling and
# thinning along the trail (s: 0 at the car's top, ~0.33 round the loop, 1 at the tail):
# (start, swell at s, widest, end), gradient, opacity, glow
BANDS = [
    (0.12, (0.05, 0.42, 0.16, 0.03), "sw_hot", 0.85, "qL"),
    (0.12, (0.04, 0.42, 0.12, 0.02), "sw_hot", 1.0, None),
    (0.29, (0.012, 0.28, 0.05, 0.015), "sw_pink", 1.0, None),
    (0.45, (0.08, 0.46, 0.17, 0.05), "sw_white", 0.7, "qM"),
    (0.45, (0.05, 0.46, 0.11, 0.025), "sw_white", 1.0, None),
    (0.585, (0.01, 0.32, 0.035, 0.01), "sw_pink", 0.9, None),
    (0.665, (0.006, 0.5, 0.026, 0.012), "sw_white", 0.9, None),
    (0.78, (0.03, 0.26, 0.075, 0.025), "sw_violet", 1.0, None),
    (0.925, (0.02, 0.22, 0.06, 0.03), "sw_blue", 0.8, None),
]


def edge_points(n=320):
    def resample(pts):
        acc = [0.0]
        for a, b in zip(pts, pts[1:]):
            acc.append(acc[-1] + math.hypot(b[0] - a[0], b[1] - a[1]))
        out, j = [], 0
        for k in range(n):
            s = acc[-1] * k / (n - 1)
            while j < len(acc) - 2 and acc[j + 1] < s:
                j += 1
            f = (s - acc[j]) / ((acc[j + 1] - acc[j]) or 1)
            out.append((pts[j][0] + (pts[j + 1][0] - pts[j][0]) * f, pts[j][1] + (pts[j + 1][1] - pts[j][1]) * f))
        return out
    o = resample(catmull(OUTER, 30))
    i = resample(catmull(INNER, 30))
    return o, i


def band(o, i, centre, hw, step=5):
    n = len(o)
    a0, peak, hi, a1 = hw
    pinch = lambda k: min(1.0, (n - 1 - k) / (0.1 * n))      # every stripe ends in a point at the tail

    def side(sign):
        pts = []
        for k in range(n):
            s = k / (n - 1)
            f = centre + sign * bump(s, peak, peak, 1 - peak, a0, hi, a1) * pinch(k)
            pts.append((o[k][0] + (i[k][0] - o[k][0]) * f, o[k][1] + (i[k][1] - o[k][1]) * f))
        return pts
    a, b = side(-1), side(1)
    pts = a[::step] + [a[-1]] + b[::-1][::step] + [b[0]]
    return smooth_path(pts)


# light streaks inside the loop, running into the taxi's nose along its perspective (each on a line from
# VANISH): (where it ends behind the nose, length, widest, sag, colour, opacity); brush strokes
STREAKS = [
    ((392, 446), 250, 24, -6, "#8a4cff", 0.85),
    ((380, 466), 240, 11, -4, "#ffd0ff", 0.9),
    ((372, 488), 250, 27, -5, "#2a5cff", 0.9),
    ((376, 510), 235, 17, -4, "#30d8ff", 0.95),
    ((368, 478), 215, 6, -3, "#ffffff", 0.95),
    ((392, 532), 210, 20, -4, "#1aa0ff", 0.9),
    ((382, 522), 225, 5, -3, "#e8ffff", 1.0),
    ((440, 552), 190, 9, -3, "#8ff4ff", 0.9),
    ((370, 500), 190, 7, -3, "#ffffff", 0.9),
]


INTO_CAR = 60.0                 # px the loop's streaks run on under the body, so they meet it with no gap


def along_perspective(end, length, sag):
    """A streak's (start, bend, end) on the line from VANISH through `end`, `length` long, bowed by sag;
    carried INTO_CAR further, under the taxi's body."""
    dx, dy = end[0] - VANISH[0], end[1] - VANISH[1]
    ln = math.hypot(dx, dy)
    ux, uy = dx / ln, dy / ln
    end = (end[0] + ux * INTO_CAR, end[1] + uy * INTO_CAR)
    length += INTO_CAR
    start = (end[0] - ux * length, end[1] - uy * length)
    mid = ((start[0] + end[0]) / 2 - uy * sag, (start[1] + end[1]) / 2 + ux * sag)
    return start, mid, end


# The hover pads' light, measured on the taxi as placed (before SHIFT): (centre, half width, half height)
PADS = [((473, 583), 50, 9), ((653, 570), 53, 8), ((780, 514), 67, 14), ((980, 500), 65, 12)]
PAD_TILT = -6.0
CAR_SLOPE = -12.5               # degrees: the line through the pads, the taxi's lengthwise perspective
# light trailing back from the pads, under the car along its perspective: (pad, drop below it, length, widest, colour, opacity)
UNDER = [
    # (the thin white ones under the front pads read as stray lines: removed, owner 2026-12-10)
    (0, 26, 470, 22, "#1a7cff", 0.8), (1, 30, 340, 16, "#30d0ff", 0.9),
    (2, 34, 200, 12, "#2a8cff", 0.8), (3, 28, 90, 8, "#7ae8ff", 0.85),
]


def streak(a, m, b, w, c, op, glow=True):
    line = catmull([a, m, b], 24)
    shape = lambda t, w=w: 0.6 + w * math.sin(math.pi * min(1.0, t / 0.8) / 2) * (1.0 if t < 0.8 else 1 - 0.6 * (t - 0.8) / 0.2)
    s = ""
    if glow:
        s += f"<path d='{ribbon(line, lambda t: 1.0 + 1.7 * shape(t))}' fill='{c}' fill-opacity='{op * 0.55:g}' filter='url(#qM)'/>"
    return s + f"<path d='{ribbon(line, shape)}' fill='{c}' fill-opacity='{op:g}'/>"


def swoosh():
    o, i = edge_points()
    out = [f"<ellipse cx='{620 + SHIFT[0]:g}' cy='{548 + SHIFT[1]:g}' rx='560' ry='80' transform='rotate({CAR_SLOPE / 2:g} {620 + SHIFT[0]:g} {548 + SHIFT[1]:g})' fill='#1858ff' fill-opacity='0.35' filter='url(#qXL)'/>"]
    # the blue light filling the loop, brightest towards the nose
    for (cx, cy), rx, ry, c, op in (((236, 530), 165, 46, "#2048ff", 0.75), ((300, 508), 90, 30, "#30c0ff", 0.6)):
        out.append(f"<ellipse cx='{cx}' cy='{cy}' rx='{rx}' ry='{ry}' transform='rotate(-17 {cx} {cy})' "
                   f"fill='{c}' fill-opacity='{op:g}' filter='url(#qL)'/>")
    for centre, hw, grad, op, blur in BANDS:
        f = f" filter='url(#{blur})'" if blur else ""
        out.append(f"<path d='{band(o, i, centre, hw)}' fill='url(#{grad})' fill-opacity='{op:g}'{f}/>")
    for k, (end, length, w, sag, c, op) in enumerate(STREAKS):
        a, m, b = along_perspective(sx(end), length, sag)
        line = catmull([a, m, b], 24)
        # a brush stroke that keeps its full width into the car, its colour turning white-hot towards it
        shape = lambda t, w=w: 0.6 + w * math.sin(math.pi * min(1.0, t / 0.7) / 2)
        out.append(f"<defs><linearGradient id='stw{k}' gradientUnits='userSpaceOnUse' x1='{a[0]:.1f}' y1='{a[1]:.1f}' "
                   f"x2='{b[0]:.1f}' y2='{b[1]:.1f}'><stop offset='0' stop-color='#ffffff' stop-opacity='0'/>"
                   f"<stop offset='0.5' stop-color='#ffffff' stop-opacity='0.15'/><stop offset='0.78' stop-color='#ffffff' stop-opacity='0.85'/>"
                   f"<stop offset='1' stop-color='#ffffff' stop-opacity='1'/></linearGradient></defs>")
        out.append(f"<path d='{ribbon(line, lambda t: 1.0 + 1.7 * shape(t))}' fill='{c}' fill-opacity='{op * 0.55:g}' filter='url(#qM)'/>"
                   f"<path d='{ribbon(line, shape)}' fill='{c}' fill-opacity='{op:g}'/>"
                   f"<path d='{ribbon(line, lambda t: 0.75 * shape(t))}' fill='url(#stw{k})'/>")
    ang = math.radians(CAR_SLOPE)
    for pad, drop, length, w, c, op in UNDER:
        (px, py), rx, _ = PADS[pad]
        px, py = sx((px, py))
        a = (px - 0.3 * rx, py + drop)
        b = (a[0] + length * math.cos(ang), a[1] + length * math.sin(ang))
        m = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2 + 4)
        # drawn from the far end towards the pad, so the stroke swells under the car and thins away from it
        # soft light only, no crisp core (crisp edges here read as stray lines)
        line = catmull([b, m, a], 24)
        shape = lambda t, w=w: 0.6 + w * math.sin(math.pi * min(1.0, t / 0.8) / 2)
        out.append(f"<path d='{ribbon(line, lambda t: 2.0 * shape(t))}' fill='{c}' fill-opacity='{op * 0.6:g}' filter='url(#qL)'/>")
    return "\n".join(out)


def flames():
    """Over the taxi: the hover pads' white-blue light, tilted with the car, and the white-hot nose."""
    out = []
    for p, rx, ry in PADS:
        cx, cy = sx(p)
        t = f"rotate({PAD_TILT:g} {cx:g} {cy:g})"
        out.append(f"<g transform='{t}'>"
                   f"<ellipse cx='{cx:g}' cy='{cy + ry * 1.5:g}' rx='{rx * 1.7:g}' ry='{ry * 3.6:g}' fill='#1a80ff' fill-opacity='0.65' filter='url(#qL)'/>"
                   f"<ellipse cx='{cx:g}' cy='{cy:g}' rx='{rx * 1.2:g}' ry='{ry * 1.9:g}' fill='#20d8ff' fill-opacity='0.85' filter='url(#qS)'/>"
                   f"<ellipse cx='{cx:g}' cy='{cy:g}' rx='{rx * 0.8:g}' ry='{ry * 0.95:g}' fill='#9ff8ff' fill-opacity='0.9' filter='url(#qT)'/>"
                   f"<ellipse cx='{cx:g}' cy='{cy:g}' rx='{rx * 0.55:g}' ry='{ry * 0.6:g}' fill='#ffffff' filter='url(#qT)'/>"
                   "</g>")
    nx, ny = sx((392, 500))
    out.append(f"<ellipse cx='{nx:g}' cy='{ny:g}' rx='46' ry='30' fill='#b8f4ff' fill-opacity='0.55' filter='url(#qL)'/>"
               f"<ellipse cx='{nx - 14:g}' cy='{ny:g}' rx='22' ry='14' fill='#ffffff' fill-opacity='0.6' filter='url(#qM)'/>")
    return "\n".join(out)


def scene_light():
    """The scene's light on the taxi, clipped to its body: rims on the edges that face the swoosh (pink and
    white on the nose and hood, cyan along the bottom), the arc's violet-cyan on the roof, a pink sheen
    down the near side and a cool wash from below. Returns (outside the body, inside the body)."""
    pts = body_points()
    xs = [p[0] for p in pts]
    x_min, x_max = min(xs), max(xs)
    nose = silhouette(pts, 1, min, 470 + SHIFT[1], 514 + SHIFT[1])                       # the nose's left edge
    hood = silhouette(pts, 0, min, x_min + 4, x_min + 170)                            # nose -> windshield top
    roof = silhouette(pts, 0, min, x_min + 330, x_max - 8)                             # behind the TAXI sign -> tail
    belly = silhouette(pts, 0, max, x_min + 18, x_min + 330)                           # the front half's underside
    line = lambda p: smooth_path(p, closed=False)
    inset = lambda p, dx, dy: [(x + dx, y + dy) for x, y in p]
    inside = [
        # pink sheen down the near side, along the car's perspective, from the swoosh
        f"<path d='{ribbon(catmull([sx((410, 486)), sx((560, 440)), sx((740, 392))], 20), lambda t: 18 * (1 - t) + 3)}' fill='url(#lightPink)' fill-opacity='0.55' filter='url(#qM)'/>",
        f"<path d='{ribbon(catmull([sx((420, 532)), sx((560, 500)), sx((700, 470))], 20), lambda t: 12 * (1 - t) + 3)}' fill='#30c8ff' fill-opacity='0.4' filter='url(#qM)'/>",
        f"<path d='{line(inset(hood, 0, 3))}' fill='none' stroke='url(#rimHood)' stroke-width='4.5' stroke-linecap='round'/>",
        f"<path d='{line(inset(nose, 3, 0))}' fill='none' stroke='#ffe8ff' stroke-width='3.6' stroke-linecap='round'/>",
        f"<path d='{line(inset(belly, 0, -3))}' fill='none' stroke='url(#rimBelly)' stroke-width='3.6' stroke-linecap='round'/>",
        f"<path d='{line(inset(roof, 0, 2.5))}' fill='none' stroke='url(#rimRoof)' stroke-width='3.6' stroke-linecap='round'/>",
    ]
    # the arc mirrored in the rear glass behind the TAXI sign: a curve a little rounder than the roof line
    glass = catmull([sx((705, 320)), sx((750, 323)), sx((795, 334)), sx((835, 352)), sx((858, 364))], 24)
    inside += [
        f"<path d='{ribbon(glass, lambda t: 2 + 14 * math.sin(math.pi * t))}' fill='url(#glassG)' fill-opacity='0.5' filter='url(#qM)'/>",
        f"<path d='{ribbon(glass, lambda t: 1 + 6 * math.sin(math.pi * t))}' fill='url(#glassG)' fill-opacity='0.7' filter='url(#qS)'/>",
        f"<path d='{ribbon(glass, lambda t: 0.5 + 2.5 * math.sin(math.pi * t))}' fill='#ffffff' fill-opacity='0.45' filter='url(#qS)'/>",
    ]
    outside = [
        f"<path d='{line(hood)}' fill='none' stroke='#ffffff' stroke-width='12' stroke-opacity='0.55' filter='url(#qM)'/>",
        f"<path d='{line(nose)}' fill='none' stroke='#ffffff' stroke-width='6' stroke-opacity='0.6' filter='url(#qS)'/>",
        f"<path d='{line(roof)}' fill='none' stroke='url(#rimRoof)' stroke-width='12' stroke-opacity='0.75' filter='url(#qM)'/>",
        f"<path d='{line(belly)}' fill='none' stroke='#30d8ff' stroke-width='5' stroke-opacity='0.4' filter='url(#qS)'/>",
    ]
    return "\n".join(outside), "\n".join(inside), (x_min, x_max)


# ---------------------------------------------------------------- the sign
def sign():
    """SKYFARE + NEON DISPATCH from make_logo.py, as (defs, body) in the wide logo's px."""
    svg = ml.build((0, 0, 2000, 690), 2000, with_car=False)
    defs = svg[svg.index("<defs>") + 6:svg.index("</defs>")]
    body = svg[svg.index("</defs>") + 7:svg.rindex("</svg>")]
    return defs, body


def rules(sub_x0, sub_x1, sub_mid):
    s = (f"<path d='M28 {UNDERLINE_Y:g} Q627 {UNDERLINE_Y - 3:g} 1226 {UNDERLINE_Y:g}' stroke='url(#ruleG)' stroke-width='9' "
         f"fill='none' stroke-opacity='0.6' filter='url(#qM)'/>"
         + f"<path d='{ribbon(catmull([(28, UNDERLINE_Y), (627, UNDERLINE_Y - 1.5), (1226, UNDERLINE_Y)], 40), lambda t: 0.8 + 5.2 * math.sin(math.pi * t))}' fill='url(#ruleG)'/>"
         + f"<path d='{ribbon(catmull([(120, UNDERLINE_Y - 0.5), (627, UNDERLINE_Y - 1.8), (1134, UNDERLINE_Y - 0.5)], 40), lambda t: 0.3 + 1.2 * math.sin(math.pi * t))}' fill='#ffffff' fill-opacity='0.85'/>")
    if SIDE_RULES:
        for a, b, g in ((44, sub_x0 - 36, "sideL"), (sub_x1 + 36, 1210, "sideR")):
            spine = catmull([(a, sub_mid), (b, sub_mid)], 20)
            s += (f"<path d='{ribbon(spine, lambda t: 8.0)}' fill='url(#{g})' fill-opacity='0.7' filter='url(#qS)'/>"
                  f"<path d='{ribbon(spine, lambda t: 3.6)}' fill='url(#{g})'/>"
                  f"<path d='{ribbon(spine, lambda t: 1.2)}' fill='#e8ffff' fill-opacity='0.8'/>")
    return s, ((44, sub_x0 - 36), (sub_x1 + 36, 1210))


def build(transparent=False):
    s_defs, s_body = sign()
    _, sx0, sx1 = ml.sub_geometry()
    k = SIGN_SCALE
    sign_t = f"translate({CENTRE_X - ml.AXIS * k:.2f} {TITLE_TOP - ml.TOP * k:.2f}) scale({k:g})"
    to_x = lambda x: CENTRE_X + (x - ml.AXIS) * k
    to_y = lambda y: TITLE_TOP + (y - ml.TOP) * k
    sub_mid = to_y(ml.SUB_TOP + ml.SUB_H / 2)
    rule_svg, ((l0, l1), (r0, r1)) = rules(to_x(sx0), to_x(sx1), sub_mid)
    tw_defs, tw_shadows, tw_layers = skyline()
    light_out, light_in, (bx0, bx1) = scene_light()
    ax0, ax1 = arc_point(ARC_SPAN[0])[0], arc_point(ARC_SPAN[1])[0]
    bg = "" if transparent else (f"<rect width='{SIZE:g}' height='{SIZE:g}' fill='{BG}'/>"
                                 f"<ellipse cx='{660 + SHIFT[0]:g}' cy='{380 + SHIFT[1]:g}' rx='460' ry='280' fill='#2a1a9a' fill-opacity='0.3' filter='url(#qXL)'/>")
    blur = lambda i, sd: (f"<filter id='{i}' filterUnits='userSpaceOnUse' x='-500' y='-500' width='2300' height='2300'>"
                          f"<feGaussianBlur stdDeviation='{sd}'/></filter>")
    stops = lambda st: "".join(f"<stop offset='{min(1.0, o):g}' stop-color='{c}' stop-opacity='{a:g}'/>" for o, c, a in st)
    grad = lambda i, x0, x1, st: (f"<linearGradient id='{i}' gradientUnits='userSpaceOnUse' x1='{x0:g}' y1='0' x2='{x1:g}' y2='0'>"
                                  + stops(st) + "</linearGradient>")
    # along the trail: pink round the loop and up to the car, violet then blue along the bottom to the right
    dgrad = lambda i, st: (f"<linearGradient id='{i}' gradientUnits='userSpaceOnUse' x1='{300 + SHIFT[0]:g}' y1='{400 + SHIFT[1]:g}' "
                           f"x2='{1180 + SHIFT[0]:g}' y2='{560 + SHIFT[1]:g}'>" + stops(st) + "</linearGradient>")
    return f"""<svg xmlns='http://www.w3.org/2000/svg' width='{OUT}' height='{OUT}' viewBox='0 0 {SIZE:g} {SIZE:g}'>
<!-- Generated by tools/make_logo_square.py: edit the script, not this file. -->
<defs>
{blur('qT', 1.5)}{blur('qS', 3)}{blur('qM', 8)}{blur('qL', 18)}{blur('qXL', 40)}
{dgrad('sw_hot', [(0, '#ff1cc8', 1), (0.4, '#ff2ad8', 1), (0.62, '#a040ff', 1), (0.85, '#3a6cff', 0.8), (1.05, '#20a0ff', 0)])}
{dgrad('sw_pink', [(0, '#ff6ae8', 1), (0.4, '#ff7af0', 1), (0.62, '#c090ff', 1), (0.85, '#60b0ff', 0.8), (1.05, '#40d0ff', 0)])}
{dgrad('sw_white', [(0, '#ffe8fa', 1), (0.4, '#ffffff', 1), (0.7, '#e0f8ff', 1), (0.9, '#c0f4ff', 0.8), (1.05, '#ffffff', 0)])}
{dgrad('sw_violet', [(0, '#c040ff', 1), (0.4, '#a040ff', 1), (0.65, '#5a4cff', 1), (0.9, '#2a80ff', 0.7), (1.05, '#2080ff', 0)])}
{dgrad('sw_blue', [(0, '#7a3cff', 0.9), (0.4, '#5a3cff', 0.8), (0.7, '#2a6cff', 0.8), (1.05, '#2080ff', 0)])}
{grad('arcG', ax0, ax1, [(0, '#a040ff', 0), (0.1, '#9a40ff', 1), (0.5, '#5a6cff', 1), (0.9, '#30c8ff', 1), (1, '#30d8ff', 0)])}
{grad('arcW', ax0, ax1, [(0, '#ffffff', 0), (0.25, '#f0e0ff', 0.8), (0.5, '#ffffff', 0.9), (0.75, '#e0fbff', 0.8), (1, '#ffffff', 0)])}
{grad('rimHood', bx0, bx0 + 260, [(0, '#ffffff', 1), (0.35, '#ff8cf0', 1), (1, '#ff40e0', 0.2)])}
{grad('rimBelly', bx0, bx0 + 340, [(0, '#ffffff', 0.9), (0.3, '#6ae8ff', 0.9), (1, '#30a0ff', 0)])}
{grad('rimRoof', bx0 + 330, bx1, [(0, '#c080ff', 0.2), (0.15, '#d0a8ff', 1), (0.6, '#90c8ff', 1), (1, '#60e8ff', 0.6)])}
{grad('glassG', 650, 820, [(0, '#c890ff', 0.6), (0.4, '#b0a0ff', 1), (1, '#60e0ff', 0.8)])}
{grad('lightPink', bx0, bx0 + 400, [(0, '#ff70f0', 1), (1, '#a050ff', 0)])}
{grad('ruleG', 28, 1226, [(0, '#ff2ad0', 0), (0.08, '#ff2ad0', 1), (0.45, '#d8a0ff', 1), (0.55, '#a8d8ff', 1), (0.92, '#10d8ff', 1), (1, '#10d8ff', 0)])}
{grad('sideL', l0, l1, [(0, '#18c8ff', 0), (1, '#18e4ff', 1)])}
{grad('sideR', r0, r1, [(0, '#18e4ff', 1), (1, '#18c8ff', 0)])}
{tw_defs}
</defs>
{bg}
<!-- the arc over the city: a true circle, sinking behind the towers, which throw their shadows over it -->
{arc()}
{tw_shadows}
<!-- the skyline: towers fading into the dark, neon edges, lit windows -->
{tw_layers}
<!-- the swoosh: the taxi's trail curling in from the left, along the taxi's perspective -->
{swoosh()}
<!-- the taxi, traced from the 3D model (art/logo/skyfare_taxi.svg), its dark paint deepened -->
{light_out}
<g transform='{taxi_transform()}'>
{taxi_art()}
</g>
<!-- the scene's light on it: rims where it faces the swoosh and the arc, a sheen down its side -->
{light_in}
<!-- its hover pads' white-blue light, and the white glow where the trail meets its nose -->
{flames()}
<!-- the rule under SKYFARE and the lines beside NEON DISPATCH -->
{rule_svg}
<!-- SKYFARE + NEON DISPATCH (tools/make_logo.py) -->
<defs>{s_defs}</defs>
<g transform='{sign_t}'>
{s_body}
</g>
</svg>
"""


if __name__ == "__main__":
    here = os.path.dirname(os.path.abspath(__file__))
    out = os.path.join(here, "..", "art", "logo", "skyfare_logo_square.svg")
    if len(sys.argv) > 1 and not sys.argv[1].startswith("--"):
        out = sys.argv[1]
    with open(out, "w", encoding="utf-8", newline="\n") as f:
        f.write(build("--transparent" in sys.argv))
    print("wrote", os.path.abspath(out))
    # the same without the city: the arc alone over the taxi
    TOWERS = []
    plain = out[:-4] + "_no_city.svg"
    with open(plain, "w", encoding="utf-8", newline="\n") as f:
        f.write(build("--transparent" in sys.argv))
    print("wrote", os.path.abspath(plain))
