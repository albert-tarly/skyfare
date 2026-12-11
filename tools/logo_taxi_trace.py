"""Traces the 3D logo taxi (tools/logo_taxi3d.gd) into vector art: art/logo/skyfare_taxi.svg.

Run: python tools/logo_taxi_trace.py [--render] [--fit-glow] [--bg] [--check] [--out file.svg]
  --render    first renders the passes with Godot (about two minutes, not headless); without it the
              last passes in export/logo_trace/ are used again
  --fit-glow  weighs the glow layers against the 3D render again (writes tools/logo_taxi_glow.json)
  --bg        paints the logo's dark background behind the taxi (for side-by-side checks)
  --check     prints how far the SVG (as Godot draws it) is from the 3D render, glow and car apart
Then python tools/make_logo.py puts the taxi into assets/ui/skyfare_logo.svg.

How it works (simple shapes that scale smoothly, no pixel outlines anywhere):
1. Pieces: the part-id pass (6x) is cleaned of specks (MIN_PIECE), and each part is split into its
   connected pieces (the three pods are three pieces). A piece's outline is fitted with cubic
   Bezier curves, sharp corners kept; thin trims and neon lines get extra smoothing (THIN_*) so the
   mesh's steps don't show. A piece runs on under the parts drawn after it (they hide it) but stays
   SAFE away from everything else, so neighbours never leave a hairline gap.
2. Fill: one gradient per piece (linear, or an elliptical radial one for the round glowing lenses),
   direction and colour stops fitted to the approved look (the "preview" render at 3x), on its
   darkest shade.
3. Shading: the piece's lightness (CIE L*, smoothed) is cut into a few nested zones (ZONE_*); each
   zone is a soft shape with its own fitted gradient, blurred a little. Together they rebuild the
   paint's gradual shading.
4. Lights: each light of the 3D look (the glowing edge, the glass streaks and every softbox the paint
   mirrors, rendered alone by logo_taxi3d.gd) becomes soft shapes where it reaches 25 % and 60 % of
   its peak in a piece (LEVELS), filled with a fitted gradient, blurred and clipped to the piece.
   Shading and lights stay within MARGIN of the piece's pixels.
5. Glow: blurred copies of the body, pod, lamp and neon silhouettes, behind the car (txGlow) and,
   for the neon, over it (txBloom: their bloom on the paint). Strengths are fitted to the render
   by least squares, then corrected on what Godot actually draws (--fit-glow). The car's fills are
   fitted to the look with that bloom taken out first (deglow), and the neon parts themselves are
   drawn last, crisp over their bloom (txNeon).
All coordinates are reference pixels (the 2000 x 690 frame the logo is drawn in). No numpy or PIL
here: images are raw RGBA dumps, masks are rows of Python ints (bit x = pixel x).
"""
import json
import math
import os
import re
import struct
import subprocess
import sys
from array import array
from collections import deque
from operator import mul

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
CACHE = os.path.join(ROOT, "export", "logo_trace")
OUT = os.path.join(ROOT, "art", "logo", "skyfare_taxi.svg")
GODOT = os.path.join(os.environ.get("LOCALAPPDATA", ""), "Microsoft", "WinGet", "Packages",
                     "GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe",
                     "Godot_v4.7.2-stable_win64_console.exe")

CROP = (1550, 180, 450, 250)    # the car with some room round it, reference px
VIEW = (1480, 130, 520, 360)    # the standalone SVG's frame: the car and its glow (x ends at the logo's edge)
K_SHAPE = 6                     # px per reference px for the outlines
K_LIGHT = 3                     # ... and for the light (the look was approved at 3x)
FIT_ERR = 0.12                  # how far a part's curve may stray from its traced edge, reference px
SMOOTH = 0.25                   # the traced edge is smoothed over this length first (pixel steps), ref px
SOFT_ERR, SOFT_SMOOTH = 0.45, 0.6   # the same for the blurred shading and light shapes
GLOW_ERR, GLOW_SMOOTH = 1.0, 1.5    # ... and for the glow silhouettes (blurred far more)
CORNER_DEG = 50                 # a turn sharper than this within CORNER_LEN stays a sharp corner
CORNER_LEN = 0.7
LAMP_IDS = ("lamp", "lamp_end", "text")
POD_IDS = ("pod_glow", "pod_rim")
LIGHTS = ("streak", "refl_warm", "refl_top", "refl_shoulder", "refl_violet", "refl_lamp", "refl_lamp_glow")
LEVELS = (0.25, 0.6)            # a light's shapes: where it reaches these shares of its peak in a part
MIN_PEAK = 0.06                 # a light weaker than this (0..1) in a part is left to the part's shading
MIN_SHAPE = 40                  # a light or shading shape needs this many of its part's 3x pixels
LIGHT_SOFT = 0.6                # blur of the light shapes, reference px
ZONE_STEP = 6.0                 # shading: one zone per this much lightness range in a part (CIE L*)
ZONE_MAX = 8
ZONE_SOFT = 1.0                 # blur of the shading zones, reference px
SAFE = 0.5                      # a part reaches under later parts up to this close to anything else, ref px
MARGIN = 2.0                    # the soft shapes reach this far past a piece's visible pixels (blur room), ref px
MIN_PIECE = 30                  # specks of a part smaller than this (6x pixels) join the part round them
# Thin trims and neon tubes: the 3D strips are a little stepped where they run along the car's edge,
# so their outlines are smoothed harder and only big turns stay corners (their ends get rounded)
THIN_IDS = ("gold", "line_cyan", "line_pink", "arch_rim", "pod_rim")
# The lights themselves (neon tubes, tail lights, pod lenses and rims): drawn last, over their own glow
NEON_IDS = ("line_cyan", "line_pink", "light_red", "light_pink", "light_core", "pod_glow", "pod_rim", "arch_rim")
THIN_SMOOTH = 0.8
THIN_CORNER = 2.5
THIN_ERR = 0.15


# ---------------------------------------------------------------- input
def part_ids():
    """(name, rgb) of every part, in the id pass's own table (logo_taxi3d.gd IDS)."""
    src = open(os.path.join(HERE, "logo_taxi3d.gd"), encoding="utf-8").read()
    block = src[src.index("const IDS := {"):]
    block = block[:block.index("}")]
    return [(m.group(1), (int(m.group(2)), int(m.group(3)), int(m.group(4))))
            for m in re.finditer(r'"(\w+)": Color8\((\d+), (\d+), (\d+)\)', block)]


def render_passes():
    """The id passes, the approved look and each light alone (logo_taxi3d.gd modes)."""
    os.makedirs(CACHE, exist_ok=True)
    crop = "--crop=%g,%g,%g,%g" % CROP
    jobs = [("id", K_SHAPE, "id6", None), ("id", K_LIGHT, "id3", None), ("preview", K_LIGHT, "look3", None)]
    for light in LIGHTS:
        box = light[5:] if light.startswith("refl_") else None
        jobs.append(("refl" if box else light, K_LIGHT, "p_" + light, box))
    for mode, k, name, box in jobs:
        out = os.path.join(CACHE, name + ".rgba")
        print(f"render {name} ...", flush=True)
        args = [GODOT, "--path", ROOT, "--script", "res://tools/logo_taxi3d.gd", "--", mode, out, str(k), crop]
        if box:
            args.append("--box=" + box)
        r = subprocess.run(args, capture_output=True, text=True)
        if r.returncode != 0 or not os.path.exists(out):
            sys.exit(f"render {name} failed:\n{r.stdout[-2000:]}\n{r.stderr[-2000:]}")


def load_rgba(name):
    with open(os.path.join(CACHE, name + ".rgba"), "rb") as f:
        w, h = struct.unpack("<II", f.read(8))
        data = f.read()
    assert len(data) == w * h * 4, name
    return w, h, data


def classify(w, h, data, ids):
    """Part index per pixel (0 = nothing, i + 1 = ids[i]) from an id pass."""
    px = memoryview(data).cast("I")
    lut = {}
    odd = 0
    for v in set(px):
        if (v >> 24) < 128:
            lut[v] = 0
            continue
        r, g, b = v & 255, (v >> 8) & 255, (v >> 16) & 255
        best, bd = 0, 1 << 30
        for i, (_, c) in enumerate(ids):
            dd = (r - c[0]) ** 2 + (g - c[1]) ** 2 + (b - c[2]) ** 2
            if dd < bd:
                best, bd = i + 1, dd
        lut[v] = best if bd <= 48 else 0
        odd += bd > 48
    if odd:
        print(f"  {odd} colours in the id pass match no part")
    return bytes(map(lut.__getitem__, px))


# ---------------------------------------------------------------- masks: rows of ints
def rows_of(idmap, w, h, parts):
    """Bit rows of the pixels whose part index is in `parts`."""
    tbl = bytes(49 if i in parts else 48 for i in range(256))       # "1" / "0"
    return [int(idmap[y * w:(y + 1) * w].translate(tbl)[::-1], 2) for y in range(h)]


def dilate(rows, r, w):
    full = (1 << w) - 1
    hr = []
    for m in rows:
        v = m
        for s in range(1, r + 1):
            v |= (m << s) | (m >> s)
        hr.append(v & full)
    out = []
    n = len(rows)
    for y in range(n):
        v = 0
        for yy in range(max(0, y - r), min(n, y + r + 1)):
            v |= hr[yy]
        out.append(v)
    return out


def erode(rows, r, w):
    full = (1 << w) - 1
    return [~v & full for v in dilate([~m & full for m in rows], r, w)]


def erode_cross(rows):
    n = len(rows)
    return [m & (m << 1) & (m >> 1) & (rows[y - 1] if y else 0) & (rows[y + 1] if y + 1 < n else 0)
            for y, m in enumerate(rows)]


def half(rows, h):
    """A 6x mask at 3x: a pixel is set if any of its four 6x pixels is."""
    out = []
    for y in range(h):
        m = (rows[2 * y] if 2 * y < len(rows) else 0) | (rows[2 * y + 1] if 2 * y + 1 < len(rows) else 0)
        v = 0
        for x in bits(m):
            v |= 1 << (x // 2)
        out.append(v)
    return out


def count(rows):
    return sum(m.bit_count() for m in rows)


def bits(v):
    s = bin(v)[:1:-1]
    i = s.find("1")
    while i >= 0:
        yield i
        i = s.find("1", i + 1)


def indices(rows, w):
    return [y * w + x for y, m in enumerate(rows) if m for x in bits(m)]


# ---------------------------------------------------------------- contours
# A crack is one pixel edge between an inside pixel (x, y) and an outside neighbour; d = which side
# of the inside pixel: 0 top, 1 right, 2 bottom, 3 left. Walked with the inside on the right (screen
# coordinates, y down), outlines come out clockwise (positive area) and holes anticlockwise.
NORMAL = ((0, -1), (1, 0), (0, 1), (-1, 0))


def _start(c):
    d, x, y = c
    return ((x, y), (x + 1, y), (x + 1, y + 1), (x, y + 1))[d]


def _end(c):
    d, x, y = c
    return ((x + 1, y), (x + 1, y + 1), (x, y + 1), (x, y))[d]


def loops(cracks):
    """Closed loops of cracks. Where two inside pixels touch only at a corner the walk turns right,
    so they stay apart (4-connected regions)."""
    out = {}
    for c in cracks:
        out.setdefault(_start(c), []).append(c)
    seen = set()
    res = []
    for c0 in cracks:
        if c0 in seen:
            continue
        loop = []
        c = c0
        while True:
            seen.add(c)
            loop.append(c)
            opts = out[_end(c)]
            nxt = opts[0]
            if len(opts) > 1:
                want = (c[0] + 1) % 4
                nxt = opts[0] if opts[0][0] == want else opts[1]
            if nxt == c0:
                break
            if nxt in seen:
                raise RuntimeError("crack walk lost its way")
            c = nxt
        res.append(loop)
    return res


def row_cracks(rows):
    cr = []
    n = len(rows)
    for y, m in enumerate(rows):
        if not m:
            continue
        up = rows[y - 1] if y else 0
        dn = rows[y + 1] if y + 1 < n else 0
        cr += [(0, x, y) for x in bits(m & ~up)]
        cr += [(1, x, y) for x in bits(m & ~(m >> 1))]
        cr += [(2, x, y) for x in bits(m & ~dn)]
        cr += [(3, x, y) for x in bits(m & ~(m << 1))]
    return cr


def set_cracks(members, w):
    """Cracks round a set of pixel indices (row width w)."""
    cr = []
    for i in members:
        y, x = divmod(i, w)
        if i - w not in members:
            cr.append((0, x, y))
        if i + 1 not in members:
            cr.append((1, x, y))
        if i + w not in members:
            cr.append((2, x, y))
        if i - 1 not in members:
            cr.append((3, x, y))
    return cr


def area(pts):
    return 0.5 * sum(pts[i - 1][0] * p[1] - p[0] * pts[i - 1][1] for i, p in enumerate(pts))


def loop_points(lp, k, point=None, off=(0, 0)):
    """A crack loop in reference px: each crack becomes the middle of its pixel edge, or the point
    where `point` says the iso-line crosses it. off = where the cracks' pixel grid starts."""
    ox, oy = CROP[0] + off[0] / k, CROP[1] + off[1] / k
    if point:
        pts = [point(c) for c in lp]
    else:
        pts = [(x + 0.5 + NORMAL[d][0] * 0.5, y + 0.5 + NORMAL[d][1] * 0.5) for d, x, y in lp]
    return [(ox + px / k, oy + py / k) for px, py in pts]


def _runs(m):
    s = bin(m)[:1:-1]
    out = []
    i = s.find("1")
    while i >= 0:
        j = s.find("0", i)
        if j < 0:
            j = len(s)
        out.append((i, j))
        i = s.find("1", j)
    return out


def clean_ids(idmap, w, h):
    """The id map with every speck of a part (under MIN_PIECE pixels) given to the part round it."""
    ids = bytearray(idmap)
    moved = 0
    for p in sorted(set(ids) - {0}):
        for comp in mask_components(rows_of(bytes(ids), w, h, {p})):
            if count(comp) >= MIN_PIECE:
                continue
            votes = {}
            for y, m in enumerate(a & ~b for a, b in zip(dilate(comp, 1, w), comp)):
                for x in bits(m):
                    v = ids[y * w + x]
                    if v != p:
                        votes[v] = votes.get(v, 0) + 1
            new = max(votes, key=votes.get) if votes else 0
            for y, m in enumerate(comp):
                for x in bits(m):
                    ids[y * w + x] = new
            moved += 1
    print(f"  {moved} specks joined the parts round them")
    return bytes(ids)


def mask_components(rows):
    """The 4-way connected pieces of a bit mask, each as its own rows."""
    runs = [_runs(m) for m in rows]
    parent = {(y, k): (y, k) for y, rr in enumerate(runs) for k in range(len(rr))}

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a
    for y in range(1, len(runs)):
        a, b = runs[y - 1], runs[y]
        i = j = 0
        while i < len(a) and j < len(b):
            if a[i][0] < b[j][1] and b[j][0] < a[i][1]:
                ra, rb = find((y - 1, i)), find((y, j))
                if ra != rb:
                    parent[ra] = rb
            if a[i][1] < b[j][1]:
                i += 1
            else:
                j += 1
    comps = {}
    for y, rr in enumerate(runs):
        for k, (x0, x1) in enumerate(rr):
            c = comps.setdefault(find((y, k)), {})
            c[y] = c.get(y, 0) | (((1 << (x1 - x0)) - 1) << x0)
    return [[c.get(y, 0) for y in range(len(rows))] for c in comps.values()]


# ---------------------------------------------------------------- Bezier curves
# An edge traced from pixels is a staircase. It is smoothed a little, cut at its sharp corners, and
# each stretch between two corners gets as few cubic Bezier curves as keep within the tolerance
# (P. J. Schneider, "An Algorithm for Automatically Fitting Digitized Curves", Graphics Gems, 1990).
def _unit(x, y):
    ll = math.hypot(x, y)
    return (x / ll, y / ll) if ll > 1e-12 else (0.0, 0.0)


def _bez_at(b, t):
    mt = 1.0 - t
    c0, c1, c2, c3 = mt * mt * mt, 3.0 * mt * mt * t, 3.0 * mt * t * t, t * t * t
    return (c0 * b[0][0] + c1 * b[1][0] + c2 * b[2][0] + c3 * b[3][0],
            c0 * b[0][1] + c1 * b[1][1] + c2 * b[2][1] + c3 * b[3][1])


def _chord(d):
    u = [0.0]
    for i in range(1, len(d)):
        u.append(u[-1] + math.hypot(d[i][0] - d[i - 1][0], d[i][1] - d[i - 1][1]))
    tot = u[-1] or 1.0
    return [v / tot for v in u]


def _gen_bezier(d, u, t1, t2):
    p0, p3 = d[0], d[-1]
    c00 = c01 = c11 = x0 = x1 = 0.0
    for (px, py), t in zip(d, u):
        mt = 1.0 - t
        b0, b1, b2, b3 = mt * mt * mt, 3.0 * mt * mt * t, 3.0 * mt * t * t, t * t * t
        a1x, a1y = t1[0] * b1, t1[1] * b1
        a2x, a2y = t2[0] * b2, t2[1] * b2
        c00 += a1x * a1x + a1y * a1y
        c01 += a1x * a2x + a1y * a2y
        c11 += a2x * a2x + a2y * a2y
        tx = px - (p0[0] * (b0 + b1) + p3[0] * (b2 + b3))
        ty = py - (p0[1] * (b0 + b1) + p3[1] * (b2 + b3))
        x0 += a1x * tx + a1y * ty
        x1 += a2x * tx + a2y * ty
    det = c00 * c11 - c01 * c01
    seg = math.hypot(p3[0] - p0[0], p3[1] - p0[1])
    al = ar = 0.0
    if abs(det) > 1e-12:
        al = (x0 * c11 - x1 * c01) / det
        ar = (c00 * x1 - c01 * x0) / det
    if al < 1e-6 * seg or ar < 1e-6 * seg or al > 2.0 * seg or ar > 2.0 * seg:
        al = ar = seg / 3.0
    return (p0, (p0[0] + t1[0] * al, p0[1] + t1[1] * al), (p3[0] + t2[0] * ar, p3[1] + t2[1] * ar), p3)


def _max_err(d, b, u):
    best, split = 0.0, len(d) // 2
    for i in range(1, len(d) - 1):
        qx, qy = _bez_at(b, u[i])
        e = (qx - d[i][0]) ** 2 + (qy - d[i][1]) ** 2
        if e >= best:
            best, split = e, i
    return best, split


def _newton(b, p, t):
    mt = 1.0 - t
    qx, qy = _bez_at(b, t)
    d1x = 3.0 * (mt * mt * (b[1][0] - b[0][0]) + 2.0 * mt * t * (b[2][0] - b[1][0]) + t * t * (b[3][0] - b[2][0]))
    d1y = 3.0 * (mt * mt * (b[1][1] - b[0][1]) + 2.0 * mt * t * (b[2][1] - b[1][1]) + t * t * (b[3][1] - b[2][1]))
    d2x = 6.0 * (mt * (b[2][0] - 2.0 * b[1][0] + b[0][0]) + t * (b[3][0] - 2.0 * b[2][0] + b[1][0]))
    d2y = 6.0 * (mt * (b[2][1] - 2.0 * b[1][1] + b[0][1]) + t * (b[3][1] - 2.0 * b[2][1] + b[1][1]))
    nu = (qx - p[0]) * d1x + (qy - p[1]) * d1y
    de = d1x * d1x + d1y * d1y + (qx - p[0]) * d2x + (qy - p[1]) * d2y
    if abs(de) < 1e-12:
        return t
    return min(1.0, max(0.0, t - nu / de))


def _reach(d, i, step, length):
    """The index about `length` along the points from i (step +1 or -1), clamped to the ends."""
    acc, j = 0.0, i
    while acc < length and 0 <= j + step < len(d):
        acc += math.hypot(d[j + step][0] - d[j][0], d[j + step][1] - d[j][1])
        j += step
    return j


def fit_cubic(d, t1, t2, err, depth=0):
    """Cubic curves through the points d: t1 = unit tangent leaving the first point, t2 = unit
    tangent leaving the last point backwards."""
    if t1 == (0.0, 0.0) or t2 == (0.0, 0.0):
        ch = _unit(d[-1][0] - d[0][0], d[-1][1] - d[0][1])
        t1 = t1 if t1 != (0.0, 0.0) else ch
        t2 = t2 if t2 != (0.0, 0.0) else (-ch[0], -ch[1])
    if len(d) <= 2 or depth > 14:
        dist = math.hypot(d[-1][0] - d[0][0], d[-1][1] - d[0][1]) / 3.0
        return [(d[0], (d[0][0] + t1[0] * dist, d[0][1] + t1[1] * dist),
                 (d[-1][0] + t2[0] * dist, d[-1][1] + t2[1] * dist), d[-1])]
    u = _chord(d)
    b = _gen_bezier(d, u, t1, t2)
    e, split = _max_err(d, b, u)
    e2 = err * err
    if e < e2:
        return [b]
    if e < 4.0 * e2:
        for _ in range(6):
            u = [_newton(b, p, t) for p, t in zip(d, u)]
            b = _gen_bezier(d, u, t1, t2)
            e, split = _max_err(d, b, u)
            if e < e2:
                return [b]
    a, c = _reach(d, split, -1, 0.3), _reach(d, split, 1, 0.3)
    tc = _unit(d[a][0] - d[c][0], d[a][1] - d[c][1])
    return (fit_cubic(d[:split + 1], t1, tc, err, depth + 1)
            + fit_cubic(d[split:], (-tc[0], -tc[1]), t2, err, depth + 1))


def _smooth(pts, sig, closed):
    """Gaussian smoothing along the points (sig in points); an open run keeps its ends."""
    n = len(pts)
    if sig < 0.3 or n < 5:
        return pts[:]
    r = int(math.ceil(2.5 * sig))
    ker = [math.exp(-0.5 * (o / sig) ** 2) for o in range(-r, r + 1)]
    out = []
    for i in range(n):
        rr = r if closed else min(r, i, n - 1 - i)
        if rr == 0:
            out.append(pts[i])
            continue
        sx = sy = sw = 0.0
        for o in range(-rr, rr + 1):
            px, py = pts[(i + o) % n]
            wv = ker[o + r]
            sx += wv * px
            sy += wv * py
            sw += wv
        out.append((sx / sw, sy / sw))
    return out


def _corners(pts, seg, span, cos_max):
    """Indices of the sharp corners of a closed loop: the turn between the points `span` behind
    and ahead is sharper than CORNER_DEG and the sharpest near it."""
    n = len(pts)
    cosv = [1.0] * n
    for i in range(n):
        acc, j = 0.0, i
        while acc < span:
            j = (j - 1) % n
            acc += seg[j]
            if j == i:
                break
        acc, k = 0.0, i
        while acc < span:
            acc += seg[k]
            k = (k + 1) % n
            if k == i:
                break
        ax, ay = pts[i][0] - pts[j][0], pts[i][1] - pts[j][1]
        bx, by = pts[k][0] - pts[i][0], pts[k][1] - pts[i][1]
        la, lb = math.hypot(ax, ay), math.hypot(bx, by)
        if la > 1e-9 and lb > 1e-9:
            cosv[i] = (ax * bx + ay * by) / (la * lb)
    wd = max(1, int(round(span / (sum(seg) / n))))
    out = []
    for i in range(n):
        if cosv[i] >= cos_max:
            continue
        if all(cosv[i] < cosv[(i + o) % n] for o in range(1, wd + 1)) and \
                all(cosv[i] <= cosv[(i - o) % n] for o in range(1, wd + 1)):
            out.append(i)
    return out


def fit_loop(pts, err, smooth=SMOOTH, corner_len=CORNER_LEN):
    """A closed loop of points (reference px) -> cubic segments [(p0, c1, c2, p3)]."""
    pts = [p for i, p in enumerate(pts) if p != pts[i - 1]]
    n = len(pts)
    if n < 4:
        return None
    seg = [math.hypot(pts[(i + 1) % n][0] - pts[i][0], pts[(i + 1) % n][1] - pts[i][1]) for i in range(n)]
    total = sum(seg)
    if total < 4.0 * err:
        return None
    sig = smooth / (total / n)
    corners = _corners(pts, seg, corner_len, math.cos(math.radians(CORNER_DEG)))
    if not corners:
        sm = _smooth(pts, sig, True)
        i1 = max(range(n), key=lambda i: (sm[i][0] - sm[0][0]) ** 2 + (sm[i][1] - sm[0][1]) ** 2)
        ring = sm + sm + sm
        def tan(i):
            a, c = _reach(ring, n + i, -1, 0.3), _reach(ring, n + i, 1, 0.3)
            return _unit(ring[c][0] - ring[a][0], ring[c][1] - ring[a][1])
        t0, t1 = tan(0), tan(i1)
        return (fit_cubic(sm[:i1 + 1], t0, (-t1[0], -t1[1]), err)
                + fit_cubic(sm[i1:] + [sm[0]], t1, (-t0[0], -t0[1]), err))
    out = []
    for k in range(len(corners)):
        c0 = corners[k]
        c1 = corners[(k + 1) % len(corners)]
        if c1 <= c0:
            c1 += n
        run = _smooth([pts[i % n] for i in range(c0, c1 + 1)], sig, False)
        e = min(0.4, 0.3 * sum(math.hypot(run[i + 1][0] - run[i][0], run[i + 1][1] - run[i][1])
                               for i in range(len(run) - 1)))
        a, b = _reach(run, 0, 1, e), _reach(run, len(run) - 1, -1, e)
        t0 = _unit(run[a][0] - run[0][0], run[a][1] - run[0][1])
        t1 = _unit(run[b][0] - run[-1][0], run[b][1] - run[-1][1])
        out += fit_cubic(run, t0, t1, err)
    return out


def fit_mask(rows, k, err, min_area=0.02, smooth=SMOOTH, corner_len=CORNER_LEN):
    """The outline of a bit mask as Bezier loops, in reference px."""
    res = []
    for lp in loops(row_cracks(rows)):
        pts = loop_points(lp, k)
        if abs(area(pts)) < min_area:
            continue
        segs = fit_loop(pts, err, smooth, corner_len)
        if segs:
            res.append(segs)
    return res


def num(v, nd):
    s = f"{v:.{nd}f}".rstrip("0").rstrip(".")
    return "0" if s in ("", "-0") else s


def bez_path(segloops, nd=2):
    out = []
    for segs in segloops:
        p = segs[0][0]
        s = ["M" + num(p[0], nd) + " " + num(p[1], nd)]
        for _, c1, c2, p3 in segs:
            s.append("C" + " ".join(num(v, nd) for v in (c1[0], c1[1], c2[0], c2[1], p3[0], p3[1])))
        out.append("".join(s) + "Z")
    return "".join(out)


# ---------------------------------------------------------------- gradients
def hexcol(r, g, b):
    return "#%02x%02x%02x" % (round(r), round(g), round(b))


def _lin(c):
    c /= 255.0
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


LIN = [_lin(i) for i in range(256)]


def lstar(r, g, b):
    """CIE L* (0..100) of an sRGB colour."""
    y = 0.2126 * LIN[r] + 0.7152 * LIN[g] + 0.0722 * LIN[b]
    return 116.0 * y ** (1.0 / 3.0) - 16.0 if y > 0.008856 else 903.3 * y


def _tridiag(dg, up, r):
    """Solves a symmetric tridiagonal system (diagonal dg, off-diagonal up)."""
    n = len(dg)
    cp, dp = [0.0] * n, [0.0] * n
    cp[0] = up[0] / dg[0] if n > 1 else 0.0
    dp[0] = r[0] / dg[0]
    for i in range(1, n):
        m = dg[i] - up[i - 1] * cp[i - 1]
        cp[i] = up[i] / m if i < n - 1 else 0.0
        dp[i] = (r[i] - up[i - 1] * dp[i - 1]) / m
    x = [0.0] * n
    x[-1] = dp[-1]
    for i in range(n - 2, -1, -1):
        x[i] = dp[i] - cp[i] * x[i + 1]
    return x


def fit_ramp(ts, cols, k):
    """The colour ramp over t = 0..1 with k evenly spaced stops that fits the samples best (least
    squares; a light pull towards a straight ramp where there are no samples): (stops, error)."""
    n = k - 1
    dg, up = [0.0] * k, [0.0] * k
    rhs = [[0.0] * k for _ in range(3)]
    sq = 0.0
    for t, c in zip(ts, cols):
        u = min(max(t, 0.0), 1.0) * n
        j = min(int(u), n - 1)
        f = u - j
        g = 1.0 - f
        dg[j] += g * g
        dg[j + 1] += f * f
        up[j] += g * f
        for ch in range(3):
            rhs[ch][j] += g * c[ch]
            rhs[ch][j + 1] += f * c[ch]
        sq += c[0] * c[0] + c[1] * c[1] + c[2] * c[2]
    lam = 1e-3 * (sum(dg) / k) + 1e-9
    dg2 = [v + lam * (1 if i in (0, n) else 2) for i, v in enumerate(dg)]
    up2 = [v - lam for v in up]
    vals = [_tridiag(dg2, up2, rhs[ch]) for ch in range(3)]
    err = sq
    for ch in range(3):
        v = vals[ch]
        err += sum(dg[j] * v[j] * v[j] - 2.0 * v[j] * rhs[ch][j] for j in range(k))
        err += 2.0 * sum(up[j] * v[j] * v[j + 1] for j in range(n))
    stops = [(j / n, tuple(min(255.0, max(0.0, vals[ch][j])) for ch in range(3))) for j in range(k)]
    return _thin_stops(stops), max(0.0, err)


def _thin_stops(stops, tol=1.5):
    """Drops the stops a straight blend between their neighbours already gives (within tol of 255)."""
    st = list(stops)
    i = 1
    while i < len(st) - 1:
        (o0, c0), (o1, c1), (o2, c2) = st[i - 1], st[i], st[i + 1]
        f = (o1 - o0) / (o2 - o0)
        if all(abs(c0[ch] + (c2[ch] - c0[ch]) * f - c1[ch]) <= tol for ch in range(3)):
            del st[i]
        else:
            i += 1
    return st


def _thin(px, cols, cap=4000):
    if len(px) <= cap:
        return px, cols
    step = len(px) / cap
    idx = [int(i * step) for i in range(cap)]
    return [px[i] for i in idx], [cols[i] for i in idx]


def fit_linear(px, cols, k=5):
    """The best straight gradient for the samples: direction searched every 6 degrees, then refined."""
    px, cols = _thin(px, cols)
    n = len(px)
    cx, cy = sum(x for x, _ in px) / n, sum(y for _, y in px) / n

    def at(deg):
        a = math.radians(deg)
        ux, uy = math.cos(a), math.sin(a)
        pr = [(x - cx) * ux + (y - cy) * uy for x, y in px]
        lo, hi = min(pr), max(pr)
        if hi - lo < 1e-3:
            hi = lo + 1e-3
        stops, err = fit_ramp([(v - lo) / (hi - lo) for v in pr], cols, k)
        return err, {"kind": "linear", "deg": deg, "p1": (cx + lo * ux, cy + lo * uy),
                     "p2": (cx + hi * ux, cy + hi * uy), "stops": stops, "err": err}

    best = min((at(d) for d in range(0, 180, 6)), key=lambda e: e[0])
    d0 = best[1]["deg"]
    best = min([best] + [at(d0 + o) for o in (-4.5, -3, -1.5, 1.5, 3, 4.5)], key=lambda e: e[0])
    return best[1]


def fit_radial(px, cols, k=5):
    """The best elliptical radial gradient: the ellipse from the samples' spread, centred on their
    middle or on their bright middle."""
    px, cols = _thin(px, cols)
    n = len(px)
    if n < 12:
        return None
    mx, my = sum(x for x, _ in px) / n, sum(y for _, y in px) / n
    sxx = sum((x - mx) ** 2 for x, _ in px) / n
    syy = sum((y - my) ** 2 for _, y in px) / n
    sxy = sum((x - mx) * (y - my) for x, y in px) / n
    tr, det = sxx + syy, sxx * syy - sxy * sxy
    disc = math.sqrt(max(0.0, tr * tr / 4 - det))
    ea, eb = math.sqrt(max(1e-6, tr / 2 + disc)), math.sqrt(max(1e-6, tr / 2 - disc))
    phi = 0.5 * math.atan2(2 * sxy, sxx - syy)
    cph, sph = math.cos(phi), math.sin(phi)
    lum = [(0.3 * c[0] + 0.6 * c[1] + 0.1 * c[2]) ** 2 + 1e-6 for c in cols]
    lt = sum(lum)
    centres = [(mx, my), (sum(x * w for (x, _), w in zip(px, lum)) / lt, sum(y * w for (_, y), w in zip(px, lum)) / lt)]
    best = None
    for cx, cy in centres:
        m = [math.hypot(((x - cx) * cph + (y - cy) * sph) / ea, (-(x - cx) * sph + (y - cy) * cph) / eb) for x, y in px]
        s = max(m) or 1.0
        stops, err = fit_ramp([v / s for v in m], cols, k)
        if best is None or err < best["err"]:
            best = {"kind": "radial", "m": (ea * s * cph, ea * s * sph, -eb * s * sph, eb * s * cph, cx, cy),
                    "stops": stops, "err": err}
    return best


def part_fill(px, cols):
    best = fit_linear(px, cols)
    rad = fit_radial(px, cols)
    if rad and rad["err"] < 0.8 * best["err"]:
        best = rad
    return best


def paint(gid, g):
    """(defs entry or None, fill value) for a fitted gradient."""
    st = g["stops"]
    if len(st) == 1 or all(max(abs(a - b) for a, b in zip(c, st[0][1])) < 1.5 for _, c in st):
        return None, hexcol(*st[0][1])
    stops = "".join(f"<stop offset='{num(o, 2)}' stop-color='{hexcol(*c)}'/>" for o, c in st)
    if g["kind"] == "linear":
        (x1, y1), (x2, y2) = g["p1"], g["p2"]
        return (f"<linearGradient id='{gid}' gradientUnits='userSpaceOnUse' x1='{num(x1, 1)}' y1='{num(y1, 1)}' "
                f"x2='{num(x2, 1)}' y2='{num(y2, 1)}'>{stops}</linearGradient>", f"url(#{gid})")
    m = " ".join(num(v, 3) for v in g["m"])
    return (f"<radialGradient id='{gid}' gradientUnits='userSpaceOnUse' cx='0' cy='0' r='1' "
            f"gradientTransform='matrix({m})'>{stops}</radialGradient>", f"url(#{gid})")


# ---------------------------------------------------------------- one piece of a part: fill, shading, lights
def _pos(idx, w):
    return [(CROP[0] + (i % w + 0.5) / K_LIGHT, CROP[1] + (i // w + 0.5) / K_LIGHT) for i in idx]


def _cols(idx, look):
    return [(look[4 * i], look[4 * i + 1], look[4 * i + 2]) for i in idx]


def _spread(f, bw, bh):
    """Gives every unknown (None) cell of a grid its nearest known value, so that an outline drawn on
    it runs on smoothly past the part's edge (the part's clip cuts it there)."""
    q = deque(i for i, v in enumerate(f) if v is not None)
    n = bw * bh
    while q:
        i = q.popleft()
        v = f[i]
        x = i % bw
        for j, ok in ((i - 1, x > 0), (i + 1, x < bw - 1), (i - bw, i >= bw), (i + bw, i + bw < n)):
            if ok and f[j] is None:
                f[j] = v
                q.append(j)
    return f


def _blur(f, bw, bh, passes=3):
    """Box blurs of radius 1 (three of them: about a Gaussian of 1.4 px)."""
    for _ in range(passes):
        g = f[:]
        for y in range(bh):
            o = y * bw
            for x in range(o + 1, o + bw - 1):
                g[x] = (f[x - 1] + f[x] + f[x + 1]) / 3.0
        f = g[:]
        for i in range(bw, bw * (bh - 1)):
            f[i] = (g[i - bw] + g[i] + g[i + bw]) / 3.0
    return f


def _components(members, w):
    left = set(members)
    res = []
    while left:
        s = left.pop()
        comp = {s}
        q = [s]
        while q:
            i = q.pop()
            for j in (i - 1, i + 1, i - w, i + w):
                if j in left:
                    left.discard(j)
                    comp.add(j)
                    q.append(j)
        res.append(comp)
    return res


def _iso(f, w, t):
    def point(c):
        d, x, y = c
        i = y * w + x
        nx, ny = NORMAL[d]
        fp, fq = f[i], f[i + ny * w + nx]
        a = 0.5 if fp <= fq else min(0.95, max(0.05, (fp - t) / (fp - fq)))
        return (x + 0.5 + nx * a, y + 0.5 + ny * a)
    return point


class Piece:
    """One connected piece of a part, from its 3x pixels: its fill (a gradient fitted to the look
    where the piece is darkest), its shading zones (nested soft shapes where the look gets lighter,
    on the look's lightness a little smoothed) and its light shapes (the reflections and streaks
    of the 3D look, each rendered alone)."""

    def __init__(self, rows3, w, h, look, light_data, rough=False):
        own = indices(rows3, w)
        sample_rows = erode_cross(rows3)
        if count(sample_rows) < max(20, 0.3 * len(own)):
            sample_rows = rows3                       # thin pieces: every pixel is a sample
        samples = indices(sample_rows, w)
        pad = int(math.ceil(3.0 * K_LIGHT)) + 2
        xs, ys = [i % w for i in own], [i // w for i in own]
        x0, y0 = max(0, min(xs) - pad), max(0, min(ys) - pad)
        bw, bh = min(w, max(xs) + pad + 1) - x0, min(h, max(ys) + pad + 1) - y0
        self.w, self.off, self.bw, self.bh = w, (x0, y0), bw, bh
        loc = {i: (i // w - y0) * bw + (i % w - x0) for i in own}
        sl = [loc[i] for i in samples]
        near = indices(dilate(rows3, int(math.ceil(MARGIN * K_LIGHT)), w), w)
        self.dom = [(i // w - y0) * bw + (i % w - x0) for i in near]   # where the soft shapes may go
        big = len(samples) >= MIN_SHAPE and not rough
        f = [None] * (bw * bh)
        for i in own:
            f[loc[i]] = lstar(look[4 * i], look[4 * i + 1], look[4 * i + 2])
        f = self._edge(_blur(_spread(f, bw, bh), bw, bh))
        vs = sorted(f[li] for li in sl)
        lo, hi = vs[int(0.02 * (len(vs) - 1))], vs[int(0.98 * (len(vs) - 1))]
        n = min(ZONE_MAX, int((hi - lo) / ZONE_STEP)) if big else 0
        ts = [lo + (hi - lo) * j / (n + 1) for j in range(1, n + 1)]
        self.zones = self._levels(f, ts, sl, look)
        base = [self._glob(li) for li in sl if not ts or f[li] < ts[0]]
        if len(base) < max(20, 0.1 * len(samples)):
            base = samples
        self.fill = part_fill(_pos(base, w), _cols(base, look))
        self.lights = []                              # (peak, light, [(level, loops, gradient)])
        for name in (LIGHTS if big else ()):
            data = light_data[name]
            peak = max(max(data[4 * i], data[4 * i + 1], data[4 * i + 2]) for i in samples) / 255.0
            if peak < MIN_PEAK:
                continue
            g = [None] * (bw * bh)
            for i in own:
                g[loc[i]] = max(data[4 * i], data[4 * i + 1], data[4 * i + 2]) / 255.0
            shapes = self._levels(self._edge(_spread(g, bw, bh)), [lv * peak for lv in LEVELS], sl, look)
            if shapes:
                self.lights.append((peak, name, shapes))
        self.lights.sort(key=lambda e: e[0])          # the strongest light on top

    def _glob(self, li):
        return (self.off[1] + li // self.bw) * self.w + self.off[0] + li % self.bw

    def _edge(self, f):
        """The grid's border never reaches a level, so no shape runs off the grid."""
        bw, bh = self.bw, self.bh
        for x in range(bw):
            f[x] = f[(bh - 1) * bw + x] = -1e9
        for y in range(bh):
            f[y * bw] = f[y * bw + bw - 1] = -1e9
        return f

    def _levels(self, f, ts, sl, look):
        """Nested soft shapes where the field f reaches each threshold in ts: [(level, loops, gradient)],
        each gradient fitted to the look on its own ring (up to the next threshold)."""
        bw = self.bw
        sset = set(sl)
        out = []
        for j, t in enumerate(ts):
            nxt = ts[j + 1] if j + 1 < len(ts) else 1e9
            for comp in _components([li for li in self.dom if f[li] >= t], bw):
                cs = [li for li in comp if li in sset]
                if len(cs) < MIN_SHAPE:
                    continue
                ring = [li for li in cs if f[li] < nxt]
                if len(ring) < MIN_SHAPE // 2:
                    ring = cs
                segs = []
                for lp in loops(set_cracks(comp, bw)):
                    pts = loop_points(lp, K_LIGHT, _iso(f, bw, t), self.off)
                    if abs(area(pts)) >= 0.3:
                        s = fit_loop(pts, SOFT_ERR, SOFT_SMOOTH, 2.0)
                        if s:
                            segs.append(s)
                if segs:
                    gl = [self._glob(li) for li in ring]
                    out.append((j, segs, fit_linear(_pos(gl, self.w), _cols(gl, look), 4)))
        return out


def blur_id(s):
    return "txs" + num(s, 2).replace(".", "_")


def car_svg(names, order, rows6, w6, w3, h3, id3, look, sil, rough=False, look_raw=None):
    """defs and elements of the car itself: every part's pieces with their fills, shading and lights."""
    light_data = {name: load_rgba("p_" + name)[2] for name in LIGHTS}
    safe_px = max(1, int(round(SAFE * K_SHAPE)))
    later = [0] * len(sil)
    after = {}
    for p in reversed(order):                                  # what is drawn after each part
        after[p] = later
        later = [a | b for a, b in zip(later, rows6[p])]
    defs, body, lights, blurs = [], [], [], set()
    n_ = 0
    for p in order:
        name = names[p - 1]
        own6 = rows6[p]
        # a part reaches on under the parts drawn after it (they hide it), but stays SAFE away from
        # anything else there, so a curve's small miss never shows past a later part's edge
        safe = erode([a | o for a, o in zip(after[p], own6)], safe_px, w6)
        own3 = rows_of(id3, w3, h3, {p})
        for comp in mask_components([o | (s & a) for o, s, a in zip(own6, safe, after[p])]):
            if not any(c & o for c, o in zip(comp, own6)):
                continue
            shape = (fit_mask(comp, K_SHAPE, THIN_ERR, 0.02, THIN_SMOOTH, THIN_CORNER) if name in THIN_IDS
                     else fit_mask(comp, K_SHAPE, FIT_ERR))
            if not shape:
                continue
            rows3 = [a & b for a, b in zip(half(comp, h3), own3)]
            if not count(rows3):
                rows3 = half([a & b for a, b in zip(comp, own6)], h3)   # too small at 3x: its 6x pixels
            neon = name in NEON_IDS
            pc = Piece(rows3, w3, h3, look_raw if neon and look_raw else look, light_data, rough)
            pid = f"txp{n_}"
            defs.append(f"<path id='{pid}' d='{bez_path(shape, 2)}'/>")
            gd, fill = paint(f"txf{n_}", pc.fill)
            if gd:
                defs.append(gd)
            el = [f"<!-- {name} --><use href='#{pid}' fill='{fill}'/>"]
            groups = ([(ZONE_SOFT, "shading", pc.zones)] if pc.zones else []) + \
                     [(LIGHT_SOFT, light, shapes) for _, light, shapes in pc.lights]
            if groups:
                defs.append(f"<clipPath id='txc{n_}'><use href='#{pid}'/></clipPath>")
                el.append(f"<g clip-path='url(#txc{n_})'>")
                for j, (s, label, shapes) in enumerate(groups):
                    blurs.add(s)
                    el.append(f"<g filter='url(#{blur_id(s)})'><!-- {label} -->")
                    for m, (_, segs, grad) in enumerate(shapes):
                        gd, fill = paint(f"txf{n_}_{j}_{m}", grad)
                        if gd:
                            defs.append(gd)
                        el.append(f"<path d='{bez_path(segs, 1)}' fill='{fill}'/>")
                    el.append("</g>")
                el.append("</g>")
            (lights if neon else body).append("".join(el))
            print(f"  {name:11s} {count(rows3):7d} px  {pc.fill['kind']:6s} {len(pc.fill['stops'])} stops  "
                  f"{sum(len(s) for s in shape):4d} curves  {len(pc.zones)} zones  "
                  f"{sum(len(s) for _, _, s in pc.lights)} light shapes", flush=True)
            n_ += 1
    defs += [blur_filter(blur_id(s), s) for s in sorted(blurs)]
    return defs, body, lights


# ---------------------------------------------------------------- the glow
# What lights the fog round the car: (group, grown by px, colour, blur radius in reference px, over the
# car?). Behind = only round the car; over = also on the car (the neon's bloom on the paint).
# --fit-glow weighs every candidate against the 3D render and keeps the weights in GLOW_FILE.
# "body" = every part but the lamp, fading towards the car's top like the render's halo (body_top_k).
GLOW_TRY = [
    ("body", 0, "#1e46ff", 8, False), ("body", 0, "#1e46ff", 16, False), ("body", 0, "#1e46ff", 30, False),
    ("pods", 0, "#40e0ff", 3, True), ("pods", 0, "#20c8ff", 8, True), ("pods", 0, "#20c8ff", 8, False),
    ("pods", 3, "#1a90ff", 14, True), ("pods", 3, "#1a90ff", 14, False), ("pods", 8, "#1060ff", 24, False),
    ("lamp", 0, "#ffb030", 4, True), ("lamp", 0, "#ff7c1c", 10, True), ("lamp", 0, "#ff7c1c", 10, False),
    ("lamp", 4, "#ff7c1c", 16, False), ("lamp", 8, "#ff7c1c", 26, False),
    ("cyan", 0, "#3ce6ff", 2, True), ("cyan", 2, "#3ce6ff", 5, True),
    ("red", 0, "#ff1e3c", 2, True), ("red", 2, "#ff1e3c", 5, True),
    ("pink", 0, "#ff46c8", 2, True), ("pink", 3, "#ff46c8", 6, True),
    ("lens", 0, "#9cf4ff", 2, True), ("lens", 2, "#9cf4ff", 6, True),
    ("cyan", 3, "#3ce6ff", 10, True), ("red", 3, "#ff1e3c", 10, True), ("pink", 3, "#ff46c8", 10, True),
]
GROUP_PARTS = {"pods": POD_IDS, "lamp": LAMP_IDS, "cyan": ("line_cyan", "pod_rim"),
               "red": ("light_red", "light_core"), "pink": ("light_pink", "line_pink"), "lens": ("pod_glow",)}
GLOW_FILE = os.path.join(HERE, "logo_taxi_glow.json")
BG = (0, 2, 22)          # the logo's dark background


def blur_filter(name, sigma):
    x, y, w, h = VIEW
    m = 3 * sigma
    return (f"<filter id='{name}' filterUnits='userSpaceOnUse' x='{x - m:g}' y='{y - m:g}' width='{w + 2 * m:g}' "
            f"height='{h + 2 * m:g}'><feGaussianBlur stdDeviation='{sigma:g}'/></filter>")


def halo():
    return json.load(open(os.path.join(HERE, "logo_taxi3d.json"), encoding="utf-8"))["halo"]


def glow_layers():
    """[(group, grown by, colour, radius, strength, over)]: the fitted ones, else the render's halo."""
    if os.path.exists(GLOW_FILE):
        return [tuple(v) if len(v) == 6 else tuple(v) + (False,)
                for v in json.load(open(GLOW_FILE, encoding="utf-8"))["layers"]]
    h = halo()
    return [("body", 0, h["body_col"], h["body_r"], h["body_k"], False),
            ("pods", 0, h["pod2_col"], h["pod2_r"], h["pod2_k"], False),
            ("pods", 0, h["pod_col"], h["pod_r"], h["pod_k"], False),
            ("lamp", 0, h["lamp_col"], h["lamp_r"], h["lamp_k"], False)]


def glow_svg(layers, shapes, span, white=False):
    """defs, the layers behind the car and the layers over it. A strength over 1 becomes that many
    stacked copies (alpha can't go past 1). white = each layer white at full strength (the fit's
    single-layer fields)."""
    top_k = halo()["body_top_k"]
    used = {(g, gr) for g, gr, _, _, k, _ in layers if k > 0.003}
    defs = [f"<path id='txG_{g}{gr:g}' d='{d}'/>" for (g, gr), d in shapes.items() if (g, gr) in used]
    behind, over, radii = [], [], set()
    # wide and dim first, tight and bright last: a later layer dims what is under it
    for n_, (g, gr, col, r, k, ov) in sorted(enumerate(layers), key=lambda e: -e[1][3]):
        if (g, gr) not in shapes or k <= 0.003:
            continue
        if white:
            col, k = "#ffffff", 1.0
        radii.add(r)
        copies = max(1, math.ceil(k - 1e-6))
        a = k / copies
        if g == "body":
            gid = f"txBodyGlow{n_}"
            stops = "".join(f"<stop offset='{t:g}' stop-color='{col}' stop-opacity='"
                            f"{a * (top_k + (1 - top_k) * t * t * (3 - 2 * t)):.3f}'/>" for t in (0, 0.25, 0.5, 0.75, 1))
            defs.append(f"<linearGradient id='{gid}' gradientUnits='userSpaceOnUse' x1='0' y1='{span[0]:.1f}' x2='0' "
                        f"y2='{span[1]:.1f}'>{stops}</linearGradient>")
            fill = f"fill='url(#{gid})'"
        else:
            fill = f"fill='{col}' fill-opacity='{a:.3f}'"
        fid = "txb" + num(r, 1).replace(".", "_")
        (over if ov else behind).extend([f"<g filter='url(#{fid})' {fill}><use href='#txG_{g}{gr:g}'/></g>"] * copies)
    defs += [blur_filter("txb" + num(r, 1).replace(".", "_"), r) for r in sorted(radii)]
    return defs, behind, over


def svg_doc(defs, behind, body, over, background, neon=()):
    x, y, w, h = VIEW
    bg = f"<rect x='{x}' y='{y}' width='{w}' height='{h}' fill='{hexcol(*BG)}'/>\n" if background else ""
    return (f"<svg xmlns='http://www.w3.org/2000/svg' width='{w}' height='{h}' viewBox='{x} {y} {w} {h}'>\n"
            f"<!-- Generated by tools/logo_taxi_trace.py from the 3D taxi (tools/logo_taxi3d.gd): edit those, "
            f"not this file. -->\n{bg}<!-- taxi:begin -->\n<defs>\n" + "\n".join(defs) + "\n</defs>\n"
            "<g id='txGlow'>\n" + "\n".join(behind) + "\n</g>\n<g id='txCar'>\n" + "\n".join(body)
            + "\n</g>\n<g id='txBloom'>\n" + "\n".join(over) + "\n</g>\n<g id='txNeon'>\n" + "\n".join(neon)
            + "\n</g>\n<!-- taxi:end -->\n</svg>\n")


def car_mask(sil, grow):
    """The car's silhouette at 1 px per reference px over VIEW, grown by `grow` px (< 0: shrunk)."""
    vx, vy, vw, vh = VIEW
    car = bytearray(vw * vh)
    full = (1 << K_SHAPE) - 1
    for y in range(vh):
        ry = vy + y - CROP[1]
        if not 0 <= ry < CROP[3]:
            continue
        m = 0
        for s in range(K_SHAPE):
            m |= sil[ry * K_SHAPE + s]
        for x in range(vw):
            rx = vx + x - CROP[0]
            if 0 <= rx < CROP[2] and (m >> (rx * K_SHAPE)) & full:
                car[y * vw + x] = 1
    for _ in range(abs(grow)):
        g = bytearray(car)
        for i in range(vw, vw * vh - vw):
            nb = (car[i - 1], car[i + 1], car[i - vw], car[i + vw])
            if grow > 0 and any(nb):
                g[i] = 1
            elif grow < 0 and not all(nb):
                g[i] = 0
        car = g
    return car


def look_view():
    """The 3D render over VIEW at 1 px per reference px (mean of each 3 x 3 block), 0..1 RGB."""
    vx, vy, vw, vh = VIEW
    path = os.path.join(CACHE, "look_view.rgba")
    if not os.path.exists(path):
        print("render the look for the whole frame ...", flush=True)
        subprocess.run([GODOT, "--path", ROOT, "--script", "res://tools/logo_taxi3d.gd", "--", "preview", path,
                        str(K_LIGHT), "--crop=%g,%g,%g,%g" % VIEW], capture_output=True, check=True)
    tw, th, tdata = load_rgba("look_view")
    k = K_LIGHT
    out = []
    for y in range(vh):
        for x in range(vw):
            acc = [0, 0, 0]
            for yy in range(y * k, y * k + k):
                o = (yy * tw + x * k) * 4
                for xx in range(k):
                    acc[0] += tdata[o + 4 * xx]
                    acc[1] += tdata[o + 4 * xx + 1]
                    acc[2] += tdata[o + 4 * xx + 2]
            out.append([v / (k * k * 255.0) for v in acc])
    return out


def raster(svgs, scale=1):
    """Each SVG rendered by ThorVG at `scale` px per reference px: list of RGBA byte strings
    (straight alpha)."""
    files = []
    for n_, text in enumerate(svgs):
        p = os.path.join(CACHE, f"raster{n_}.svg")
        open(p, "w", encoding="utf-8").write(text)
        files += [p, p[:-4] + ".rgba"]
    subprocess.run([GODOT, "--headless", "--path", ROOT, "--script", "res://tools/svg_raster.gd", "--", str(scale)] + files,
                   capture_output=True, check=True, timeout=600)
    return [load_rgba(f"raster{n_}")[2] for n_ in range(len(svgs))]


def fit_glow(shapes, span, sil, car):
    """Weighs the GLOW_TRY candidates against the 3D render: round the car (over the background) and
    on it (the bloom over the traced car), least squares with weights 0..1, then corrected on what
    ThorVG really draws (alpha over alpha, not added light). Writes GLOW_FILE."""
    vx, vy, vw, vh = VIEW
    target = look_view()
    rim = car_mask(sil, 2)
    inner = car_mask(sil, -1)
    outside = [i for i in range(vw * vh) if not rim[i] and (i % vw) % 3 == 0 and (i // vw) % 3 == 0]
    inside = [i for i in range(vw * vh) if inner[i] and (i % vw) % 2 == 0 and (i // vw) % 2 == 0]
    samples = outside + inside
    n_out, ns = len(outside), len(outside) + len(inside)
    bgr = f"<rect x='{vx}' y='{vy}' width='{vw}' height='{vh}' fill='{hexcol(*BG)}'/>"
    black = f"<rect x='{vx}' y='{vy}' width='{vw}' height='{vh}' fill='#000'/>"
    keys = sorted({(g, gr, r) for g, gr, _, r, _ in GLOW_TRY})
    docs = []
    for g, gr, r in keys:
        d, behind, _ = glow_svg([(g, gr, "#ffffff", r, 1.0, False)], shapes, span, white=True)
        docs.append(svg_doc(d, [black] + behind, [], [], False))
    car_defs, car_body, car_neon = car
    docs.append(svg_doc(car_defs, [bgr], car_body, [], False, car_neon))
    docs.append(svg_doc(car_defs, [], [], [], False, car_neon))
    rendered = raster(docs)
    neon_px = rendered.pop()
    fields = {key: [fd[4 * i] / 255.0 for i in samples] for key, fd in zip(keys, rendered)}
    car_px = rendered[-1]
    bg = [c / 255.0 for c in BG]
    under = [bg] * n_out + [[car_px[4 * i + c] / 255.0 for c in range(3)] for i in inside]
    vecs = []
    for g, gr, col, r, ov in GLOW_TRY:
        fl = fields[(g, gr, r)]
        cc = [int(col[1 + 2 * j:3 + 2 * j], 16) / 255.0 for j in range(3)]
        v = array("d", bytes(8 * 3 * ns))
        for s in range(n_out if not ov else ns):
            fv = fl[s]
            if s >= n_out and neon_px[4 * inside[s - n_out] + 3] > 128:
                continue
            if fv:
                u = under[s]
                v[3 * s] = fv * (cc[0] - u[0])
                v[3 * s + 1] = fv * (cc[1] - u[1])
                v[3 * s + 2] = fv * (cc[2] - u[2])
        vecs.append(v)
    n = len(GLOW_TRY)
    gram = [[0.0] * n for _ in range(n)]
    for a in range(n):
        for b in range(a, n):
            gram[a][b] = gram[b][a] = sum(map(mul, vecs[a], vecs[b]))

    def residual(px):
        return array("d", [target[i][c] - (px[4 * i + c] / 255.0 if px else under[s][c])
                           for s, i in enumerate(samples) for c in range(3)])

    def rms(res):
        o = math.sqrt(sum(v * v for v in res[:3 * n_out]) / (3 * n_out)) * 255
        i_ = math.sqrt(sum(v * v for v in res[3 * n_out:]) / max(1, 3 * (ns - n_out))) * 255
        return o, i_

    def solve(res, wts):
        """Weights in 0..1 that best explain res on top of wts (coordinate descent)."""
        rhs = [sum(map(mul, vecs[a], res)) for a in range(n)]
        dw = [0.0] * n
        for _ in range(2000):
            for a in range(n):
                if gram[a][a] > 1e-12:
                    v = dw[a] + (rhs[a] - sum(gram[a][b] * dw[b] for b in range(n))) / gram[a][a]
                    dw[a] = min(1.0 - wts[a], max(-wts[a], v))
        return [w + d for w, d in zip(wts, dw)]

    def actual(wts):
        d, behind, over = glow_svg([c[:4] + (w, c[4]) for c, w in zip(GLOW_TRY, wts)], shapes, span)
        res = residual(raster([svg_doc(d + car_defs, [bgr] + behind, car_body, over, False, car_neon)])[0])
        o, i_ = rms(res)
        return o + i_, (o, i_), res

    res0 = residual(None)
    print("glow fit: with no glow rms %.2f round the car, %.2f on it (of 255)" % rms(res0))
    wts = solve(res0, [0.0] * n)
    best, parts, res = actual(wts)
    print("  as light adds up: %.2f round, %.2f on" % parts)
    for it in range(4):
        trial = solve(res, wts)
        e, p2, r2 = actual(trial)
        print(f"  correction {it + 1}: {p2[0]:.2f} round, {p2[1]:.2f} on")
        if e >= best:
            break
        best, res, wts = e, r2, trial
    layers = []
    for (g, gr, c, r, ov), wv in zip(GLOW_TRY, wts):
        print(f"  {g:5s} +{gr} {c} r {r:>4} {'over  ' if ov else 'behind'}: {wv:.3f}")
        if wv > 0.003:
            layers.append([g, gr, c, r, round(wv, 3), ov])
    with open(GLOW_FILE, "w", encoding="utf-8", newline="\n") as f:
        json.dump({"_": "written by tools/logo_taxi_trace.py --fit-glow: the glow layers round the SVG taxi "
                        "(group, grown by px, colour, blur radius in reference px, strength, drawn over the car)",
                   "layers": layers}, f, indent=1)


def deglow(look, shapes, span):
    """The look (3x over CROP) with the glow drawn over the car taken out: the car's fills are fitted to
    the paint under the glow, and the glow layers on top put the glow back."""
    over = [l for l in glow_layers() if l[5]]
    if not over:
        return look
    d, _, ov = glow_svg(over, shapes, span)
    x, y, w, h = CROP
    px = raster([f"<svg xmlns='http://www.w3.org/2000/svg' width='{w}' height='{h}' viewBox='{x} {y} {w} {h}'>"
                 f"<defs>{''.join(d)}</defs>{''.join(ov)}</svg>"], K_LIGHT)[0]
    assert len(px) == len(look)
    out = bytearray(look)
    for i in range(3, len(px), 4):
        a = px[i]
        if a < 1:
            continue
        a = min(a / 255.0, 0.85)
        for c in (i - 3, i - 2, i - 1):
            out[c] = min(255, max(0, round((look[c] - px[c] * a) / (1.0 - a))))
    return bytes(out)


def check(svg_text):
    """How far the finished SVG (ThorVG) is from the 3D render, outside and inside the car."""
    vx, vy, vw, vh = VIEW
    target = look_view()
    got = raster([svg_text])[0]
    ids = part_ids()
    w6, h6, d6 = load_rgba("id6")
    id6 = classify(w6, h6, d6, ids)
    sil = [0] * h6
    for p in {p for p in set(id6) if p}:
        sil = [a | b for a, b in zip(sil, rows_of(id6, w6, h6, {p}))]
    car = car_mask(sil, 0)
    rim = car_mask(sil, 2)
    acc = {"glow": [0.0, 0], "car": [0.0, 0]}
    for i in range(vw * vh):
        if rim[i] and not car[i]:
            continue
        key = "car" if car[i] else "glow"
        e = sum((got[4 * i + c] / 255.0 - target[i][c]) ** 2 for c in range(3))
        acc[key][0] += e
        acc[key][1] += 3
    for k_, (e, n) in acc.items():
        print(f"  {k_}: rms {math.sqrt(e / n) * 255:.2f} of 255 over {n // 3} px")


# ---------------------------------------------------------------- the SVG
def build(background=False, fit=False):
    ids = part_ids()
    names = [n for n, _ in ids]
    w6, h6, d6 = load_rgba("id6")
    w3, h3, d3 = load_rgba("id3")
    lw, lh, look = load_rgba("look3")
    assert (w3, h3) == (lw, lh)
    print("classify ...", flush=True)
    id6 = clean_ids(classify(w6, h6, d6, ids), w6, h6)
    id3 = classify(w3, h3, d3, ids)
    present = sorted({p for p in set(id6) if p})
    rows6 = {p: rows_of(id6, w6, h6, {p}) for p in present}
    sil = [0] * h6
    for p in present:
        sil = [a | b for a, b in zip(sil, rows6[p])]
    print("glow shapes ...", flush=True)
    lamp = {names.index(n) + 1 for n in LAMP_IDS if n in names}
    shapes = {}
    for g, gr in {c[:2] for c in GLOW_TRY} | {c[:2] for c in glow_layers()}:
        parts = set(present) - lamp if g == "body" else {names.index(n) + 1 for n in GROUP_PARTS[g] if n in names}
        parts &= set(present)
        if parts:
            rows = rows_of(id6, w6, h6, parts)
            if gr:
                rows = dilate(rows, int(round(gr * K_SHAPE)), w6)
            shapes[(g, gr)] = bez_path(fit_mask(rows, K_SHAPE, GLOW_ERR, 0.5, GLOW_SMOOTH, 3.0), 1)
    top = min(y for y, m in enumerate(sil) if m)
    bot = max(y for y, m in enumerate(sil) if m)
    span = (CROP[1] + top / K_SHAPE, CROP[1] + (bot + 1) / K_SHAPE)
    print("parts ...", flush=True)
    neon = {names.index(n) + 1 for n in NEON_IDS if n in names}
    order = sorted(present, key=lambda p: (p in neon, -count(rows6[p])))   # biggest first, the lights last
    if fit:
        # the glow first, against a rough car (one gradient per piece): then the car is fitted to the
        # look without the glow over it, and the glow is weighed again against the finished car
        print("glow against the rough car ...", flush=True)
        fit_glow(shapes, span, sil, car_svg(names, order, rows6, w6, w3, h3, id3, look, sil, rough=True))
        print("parts again, under the glow ...", flush=True)
    car = car_svg(names, order, rows6, w6, w3, h3, id3, deglow(look, shapes, span), sil, look_raw=look)
    if fit:
        fit_glow(shapes, span, sil, car)
    gdefs, behind, over = glow_svg(glow_layers(), shapes, span)
    return svg_doc(gdefs + car[0], behind, car[1], over, background, car[2])


if __name__ == "__main__":
    if "--render" in sys.argv or not os.path.exists(os.path.join(CACHE, "p_" + LIGHTS[-1] + ".rgba")):
        render_passes()
        for old in ("look_view.rgba",):
            if os.path.exists(os.path.join(CACHE, old)):
                os.remove(os.path.join(CACHE, old))
    svg = build("--bg" in sys.argv, "--fit-glow" in sys.argv)
    out = OUT
    if "--out" in sys.argv:
        out = sys.argv[sys.argv.index("--out") + 1]
    with open(out, "w", encoding="utf-8", newline="\n") as f:
        f.write(svg)
    print(f"{out}: {len(svg) // 1024} KB")
    if "--check" in sys.argv:
        check(svg if "--bg" in sys.argv else svg.replace("<!-- taxi:begin -->",
              f"<rect x='{VIEW[0]}' y='{VIEW[1]}' width='{VIEW[2]}' height='{VIEW[3]}' fill='{hexcol(*BG)}'/>"))
