"""The game's icon: the traced taxi alone over a big SF in SKYFARE's cut, on a dark rounded tile (owner, 2026-12-24:
no arc or swoosh, they turned to mush at small sizes). Needs Edge or Chrome to draw it (the glows are SVG
blurs Godot can't render) and ffmpeg to pack the .ico.

    python tools/make_icon.py   -> art/logo/skyfare_icon.svg, export/icon/icon_<size>.png, export/icon/skyfare.ico,
                                assets/ui/icon.png + assets/ui/skyfare.ico (the game's icons; run --import after)
                                   + export/icon/preview.html (every size, on dark and light)

Sizes up to SMALL px use a bigger taxi and simpler, more upright letters whose strokes land on whole pixels.
"""
import os
import shutil
import subprocess
import sys
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
import make_logo as ml  # noqa: E402
import make_logo_square as sq  # noqa: E402

SIZES = (16, 24, 32, 48, 64, 128, 256, 512)
SMALL = 48
TAXI_BOX = (322.0, 250.0, 1019.0, 588.0)     # what you see of the taxi, square-logo px
BROWSERS = (r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
            r"C:\Program Files\Google\Chrome\Application\chrome.exe")


def taxi_layers():
    """The square logo's shared defs and its taxi, without the light the swoosh threw on the nose."""
    sq.TOWERS = []
    sq.NOSE_GLOW = ("#1e46ff", 1660.0, 1760.0)
    s = sq.build(True)
    defs = s[s.index("<defs>"):s.index("<!-- the arc over")]
    taxi = s[s.index("<!-- the taxi, traced"):s.index("<!-- the rule under")]
    taxi = taxi[:taxi.index("<ellipse", taxi.rindex("</g>"))]     # flames(): the white-hot nose comes after the pads
    for w, o in (("12", "0.55"), ("6", "0.6")):                   # white halo along hood and nose -> faint violet
        old = f"stroke='#ffffff' stroke-width='{w}' stroke-opacity='{o}'"
        assert old in taxi, "make_logo_square.scene_light() changed"
        taxi = taxi.replace(old, f"stroke='#a060ff' stroke-width='{w}' stroke-opacity='{o}'")
    return defs, taxi


def sf(top, h, t, slant, mid):
    """S and F in SKYFARE's cut, narrower, so they can be taller: `h` high from `top`, centred on `mid`;
    t = the bars' thickness on the sign's 170 px letters."""
    m0, m1, b = (170 - t) / 2, (170 + t) / 2, 170 - t
    w = 46
    S = [(196, 0, 0), (166, t, 0), (w, t, 6), (w, m0, 6), (190, m0, 24), (190, 170, 34), (-8, 170, 0), (22, b, 0),
         (190 - w, b, 6), (190 - w, m1, 6), (0, m1, 24), (0, 0, 34)]
    F = [(0, 0, 14), (188, 0, 0), (158, t, 0), (w, t, 0), (w, m0, 0), (150, m0, 0), (122, m1, 0), (w, m1, 0),
         (w, 170, 0), (0, 170, 0)]
    k = h / 170

    def place(glyph, dx):
        return [((x + dx + slant * (85 - y)) * k, top + y * k, r * k) for x, y, r in glyph]
    s, f = place(S, 0), place(F, 222)
    xs = [p[0] for p in s + f]
    dx = mid - (min(xs) + max(xs)) / 2
    return ml.rounded(s, dx) + " " + ml.rounded(f, dx)


def icon_svg(small):
    """The icon in a 1000 px square; small = the version for sizes up to SMALL."""
    defs, taxi = taxi_layers()
    k = (930 if small else 880) / (TAXI_BOX[2] - TAXI_BOX[0])
    taxi_y = 560 - (TAXI_BOX[3] - TAXI_BOX[1]) * k if small else 105
    top, h = (625, 312.5) if small else (600, 285)      # small: whole pixels at 16, 32 and 48 px
    d = sf(top, h, 34, 0.12, 500) if small else sf(top, h, 38, 0.3, 500)
    u = h / 170                                         # SKYFARE's px -> the icon's
    path = f"<path d='{d}'"

    def ly(t):
        return top + h * t
    # the sign's own volume: a sheen over the top half with a curved edge, a dimmer foot, a bright inner rim, glints
    sheen = f"<path d='M0 {ly(-0.05):g}H1000V{ly(0.38):g}C700 {ly(0.52):g} 350 {ly(0.38):g} 0 {ly(0.52):g}Z' fill='url(#sfSheen)'/>"
    foot = f"<path d='M0 {ly(1.05):g}H1000V{ly(0.8):g}L0 {ly(0.86):g}Z' fill='#000020' fill-opacity='0.22'/>"
    behind = rims = edge = ""
    if not small:
        behind = (path + " fill='#000' stroke='#000' stroke-width='40' stroke-linejoin='round' opacity='0.45' filter='url(#sfL)'/>"
                  + path + " fill='url(#sfHue)' fill-opacity='0.75' filter='url(#sfL)'/>"
                  + path + " fill='url(#sfHue)' fill-opacity='0.9' filter='url(#sfB)'/>")
        rims = (path + f" fill='none' stroke='url(#sfRim)' stroke-width='{8 * u:g}' stroke-opacity='0.75'/>"
                + path + f" fill='none' stroke='#ffffff' stroke-width='{3 * u:g}' stroke-opacity='0.85'/>"
                + "".join(f"<path d='M{x} {ly(0.035):g}h110' stroke='#fff' stroke-width='{3.5 * u:g}' stroke-linecap='round' "
                          f"filter='url(#sfT)'/>" for x in (262, 600)))
        edge = "<rect x='6' y='6' width='988' height='988' rx='194' fill='none' stroke='#a070ff' stroke-opacity='0.7' stroke-width='12'/>"
    return f"""<svg xmlns='http://www.w3.org/2000/svg' width='1024' height='1024' viewBox='0 0 1000 1000'>
<!-- Generated by tools/make_icon.py: edit the script, not this file. -->
{defs}<defs><clipPath id='tile'><rect width='1000' height='1000' rx='200'/></clipPath>
<linearGradient id='tileG' x1='0' y1='0' x2='0' y2='1'><stop offset='0' stop-color='#2a1a7a'/><stop offset='0.6' stop-color='#100c3c'/><stop offset='1' stop-color='#04061a'/></linearGradient>
<linearGradient id='sfHue' gradientUnits='userSpaceOnUse' x1='130' y1='0' x2='870' y2='0'><stop offset='0' stop-color='#ff3cc0'/><stop offset='0.45' stop-color='#d870ff'/><stop offset='0.6' stop-color='#70b0ff'/><stop offset='1' stop-color='#20f0ff'/></linearGradient>
<linearGradient id='sfSheen' gradientUnits='userSpaceOnUse' x1='0' y1='{top}' x2='0' y2='{top + h:g}'><stop offset='0' stop-color='#fff' stop-opacity='0.6'/><stop offset='0.12' stop-color='#fff' stop-opacity='0.36'/><stop offset='0.5' stop-color='#fff' stop-opacity='0.14'/></linearGradient>
<linearGradient id='sfRim' gradientUnits='userSpaceOnUse' x1='130' y1='0' x2='870' y2='0'><stop offset='0' stop-color='#ffd2ee'/><stop offset='0.5' stop-color='#eadcff'/><stop offset='1' stop-color='#d4fcff'/></linearGradient>
<clipPath id='sfClip'><path d='{d}'/></clipPath>
<filter id='sfT' filterUnits='userSpaceOnUse' x='0' y='0' width='1000' height='1000'><feGaussianBlur stdDeviation='2'/></filter>
<filter id='sfL' x='-40%' y='-60%' width='180%' height='220%'><feGaussianBlur stdDeviation='34'/></filter>
<filter id='sfB' x='-30%' y='-30%' width='160%' height='160%'><feGaussianBlur stdDeviation='18'/></filter></defs>
<g clip-path='url(#tile)'><rect width='1000' height='1000' fill='url(#tileG)'/>
<g transform='translate({500 - (TAXI_BOX[0] + TAXI_BOX[2]) / 2 * k:.2f} {taxi_y - TAXI_BOX[1] * k:.2f}) scale({k:.4f})'>{taxi}</g>
{behind}{path} fill='url(#sfHue)'/><g clip-path='url(#sfClip)'>{sheen}{foot}{rims}</g></g>{edge}</svg>
"""


def draw(svg, png):
    exe = next((b for b in BROWSERS if os.path.exists(b)), None)
    if not exe:
        sys.exit("needs Edge or Chrome")
    if os.path.exists(png):
        os.remove(png)
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as d:
        subprocess.run([exe, "--headless", "--disable-gpu", f"--user-data-dir={d}", "--window-size=1024,1024",
                        "--default-background-color=00000000", f"--screenshot={png}", "file:///" + svg.replace("\\", "/")],
                       check=True, capture_output=True)
        for i in range(100):   # Edge may hand over to another process and return before the picture is there
            if os.path.exists(png) and os.path.getsize(png) > 0:
                break
            time.sleep(0.2)
        time.sleep(0.5)


if __name__ == "__main__":
    out = os.path.join(ROOT, "export", "icon")
    os.makedirs(out, exist_ok=True)
    big, small = os.path.join(ROOT, "art", "logo", "skyfare_icon.svg"), os.path.join(out, "small.svg")
    for path in (big, small):
        with open(path, "w", encoding="utf-8", newline="\n") as f:
            f.write(icon_svg(path == small))
    with ThreadPoolExecutor(2) as pool:
        list(pool.map(draw, (big, small), (os.path.join(out, "big_1024.png"), os.path.join(out, "small_1024.png"))))
    for n in SIZES:
        src = os.path.join(out, "small_1024.png" if n <= SMALL else "big_1024.png")
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", src, "-vf", f"scale={n}:{n}:flags=area",
                        os.path.join(out, f"icon_{n}.png")], check=True)
    # The .ico: PNG pictures in an ICO container (Windows Vista and later), 256 px at most.
    pics = [(n, open(os.path.join(out, f"icon_{n}.png"), "rb").read()) for n in SIZES if n <= 256]
    head, body, at = b"\0\0\1\0" + len(pics).to_bytes(2, "little"), b"", 6 + 16 * len(pics)
    for n, data in pics:
        head += bytes([n % 256, n % 256, 0, 0, 1, 0, 32, 0]) + len(data).to_bytes(4, "little") + (at + len(body)).to_bytes(4, "little")
        body += data
    with open(os.path.join(out, "skyfare.ico"), "wb") as f:
        f.write(head + body)
    row = "".join(f"<figure><img src='icon_{n}.png' width='{n}'><figcaption>{n}</figcaption></figure>" for n in reversed(SIZES[:-1]))
    with open(os.path.join(out, "preview.html"), "w", encoding="utf-8") as f:
        f.write("<!doctype html><meta charset='utf-8'><title>Skyfare icon</title><style>body{margin:0;font:13px sans-serif}"
                "div{display:flex;gap:20px;align-items:end;padding:24px}figure{margin:0;text-align:center}</style>"
                f"<div style='background:#1b1b1f;color:#ccc'>{row}</div><div style='background:#f1f1f1'>{row}</div>")
    # Into the game (owner, 2026-12-21): the running window's icon (project.godot application/config/icon)
    # and the exe's (export_presets.cfg application/icon).
    shutil.copy(os.path.join(out, "icon_256.png"), os.path.join(ROOT, "assets", "ui", "icon.png"))
    shutil.copy(os.path.join(out, "skyfare.ico"), os.path.join(ROOT, "assets", "ui", "skyfare.ico"))
    print("wrote", out)
