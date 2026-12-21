"""The game's icon, made from the two logos: the traced taxi, the arc and the pink swoosh of the square logo on
a dark rounded tile, no lettering (unreadable at icon sizes). Needs Edge or Chrome to draw it (the glows are SVG
blurs Godot can't render) and ffmpeg to pack the .ico.

    python tools/make_icon.py   -> art/logo/skyfare_icon.svg, export/icon/icon_<size>.png, export/icon/skyfare.ico,
                                assets/ui/icon.png + assets/ui/skyfare.ico (the game's icons; run --import after)
                                   + export/icon/preview.html (every size, on dark and light)

Sizes up to SMALL px use a closer crop of the taxi without the swoosh's far loop.
"""
import os
import re
import subprocess
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
import make_logo_square as sq  # noqa: E402

SIZES = (16, 24, 32, 48, 64, 128, 256, 512)
SMALL = 48
# Crops of the square logo (its 1254 px space): left, top, side
CROP = (30.0, -66.0, 1030.0)
CROP_SMALL = (300.0, 60.0, 740.0)
CORNER = 0.2                    # of the side
BROWSERS = (r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
            r"C:\Program Files\Google\Chrome\Application\chrome.exe")


def icon_svg(crop):
    """The square logo without its towers, rule and sign, cropped to `crop` on a rounded tile."""
    sq.TOWERS = []
    s = sq.build(True)
    s = s[:s.index("<!-- the rule under SKYFARE")]
    x, y, w = crop
    s = re.sub(r"<svg [^>]*>", f"<svg xmlns='http://www.w3.org/2000/svg' width='1024' height='1024' viewBox='{x:g} {y:g} {w:g} {w:g}'>", s, count=1)
    s = s.replace("make_logo_square.py: edit", "make_icon.py: edit")
    r = w * CORNER
    tile = (f"<defs><clipPath id='tile'><rect x='{x:g}' y='{y:g}' width='{w:g}' height='{w:g}' rx='{r:g}'/></clipPath>"
            f"<linearGradient id='tileG' x1='0' y1='0' x2='0' y2='1'><stop offset='0' stop-color='#1a1050'/>"
            f"<stop offset='0.6' stop-color='#0c0a30'/><stop offset='1' stop-color='#04061a'/></linearGradient></defs>"
            f"<g clip-path='url(#tile)'><rect x='{x:g}' y='{y:g}' width='{w:g}' height='{w:g}' fill='url(#tileG)'/>")
    edge = w * 0.012
    rim = (f"</g><rect x='{x + edge / 2:g}' y='{y + edge / 2:g}' width='{w - edge:g}' height='{w - edge:g}' rx='{r - edge / 2:g}' "
           f"fill='none' stroke='#7a4cff' stroke-opacity='0.7' stroke-width='{edge:g}'/>")
    at = s.index("<!-- the arc over the city")
    return s[:at] + tile + s[at:] + rim + "</svg>\n"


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
    for path, crop in ((big, CROP), (small, CROP_SMALL)):
        with open(path, "w", encoding="utf-8", newline="\n") as f:
            f.write(icon_svg(crop))
        draw(path, os.path.join(out, "big_1024.png" if path == big else "small_1024.png"))
    for n in SIZES:
        src = os.path.join(out, "small_1024.png" if n <= SMALL else "big_1024.png")
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", src, "-vf", f"scale={n}:{n}:flags=lanczos",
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
    import shutil
    shutil.copy(os.path.join(out, "icon_256.png"), os.path.join(ROOT, "assets", "ui", "icon.png"))
    shutil.copy(os.path.join(out, "skyfare.ico"), os.path.join(ROOT, "assets", "ui", "skyfare.ico"))
    print("wrote", out)
