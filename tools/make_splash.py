"""Studio splash: the Perebor Studio logo with the name under it -> assets/ui/studio_splash.png (1920x1080).

The engine shows it while it starts (project.godot application/boot_splash/image), and scripts/studio_splash.gd
keeps it up over the title screen until the bodies are warmed up (WarmUp), then fades it out.

    python tools/make_splash.py            (then run Godot with --import)
    python tools/make_splash.py --font Roboto-Italic.ttf --out export/splash_roboto.png   (a trial, assets untouched)

Logo: art/studio/perebor_logo.png (the owner's, 2026-12-21). Text: Merriweather Italic, weight 900 (owner's pick over Roboto), from
assets/fonts/Merriweather-Italic.ttf (variable font, Google Fonts, OFL); without it Segoe UI Black Italic stands in.
Drawn by Edge/Chrome headless (same as make_icon.py).
"""
import os
import subprocess
import sys
import tempfile
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "ui", "studio_splash.png")
LOGO = os.path.join(ROOT, "art", "studio", "perebor_logo.png")
FONT = os.path.join(ROOT, "assets", "fonts", "Merriweather-Italic.ttf")   # owner 2026-12-21 (over Roboto)
BG = "#000000"          # must match project.godot boot_splash/bg_color and studio_splash.gd BG
INK = "#f0f0f0"
LOGO_PX = 100           # logo height on the 1080 px image (owner 2026-12-21: the logo's own size)
TEXT_PX = 32
BROWSERS = (r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
            r"C:\Program Files\Google\Chrome\Application\chrome.exe")


def url(path: str) -> str:
    return "file:///" + path.replace("\\", "/")


def main() -> None:
    import argparse
    ap = argparse.ArgumentParser()
    ap.add_argument("--font", help="a font file in assets/fonts (default Merriweather-Italic.ttf)")
    ap.add_argument("--out", help="where to write (default assets/ui/studio_splash.png)")
    a = ap.parse_args()
    font = os.path.join(ROOT, "assets", "fonts", a.font) if a.font else FONT
    out = os.path.join(ROOT, a.out) if a.out else OUT
    if os.path.exists(out):
        os.remove(out)
    if os.path.exists(font):
        face = "@font-face { font-family: Studio; src: url('%s'); font-weight: 100 900; font-style: italic; }" % url(font)
        family = "Studio"
    else:
        print("no %s: Segoe UI Black Italic stands in" % os.path.relpath(font, ROOT))
        face, family = "", "'Segoe UI Black', 'Segoe UI'"
    html = """<!doctype html><html><head><meta charset="utf-8"><style>
%s
html, body { margin: 0; width: 1920px; height: 1080px; background: %s; overflow: hidden; }
body { display: flex; flex-direction: column; align-items: center; justify-content: center; }
img { height: %dpx; image-rendering: auto; }
div { font-family: %s; font-style: italic; font-weight: 900; font-size: %dpx; color: %s;
      margin-top: 7px; letter-spacing: 0.01em; }
</style></head><body><img src="%s"><div>Perebor Studio</div></body></html>""" % (
        face, BG, LOGO_PX, family, TEXT_PX, INK, url(LOGO))
    page = os.path.join(tempfile.gettempdir(), "skyfare_splash.html")
    open(page, "w", encoding="utf-8").write(html)
    exe = next((b for b in BROWSERS if os.path.exists(b)), None)
    if not exe:
        sys.exit("no Edge or Chrome found")
    subprocess.run([exe, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--force-device-scale-factor=1",
                    "--window-size=1920,1080", "--screenshot=" + out, url(page)],
                   check=True, capture_output=True, timeout=120)
    for _ in range(50):   # (the browser may finish writing after it exits)
        if os.path.exists(out):
            break
        time.sleep(0.1)
    print("wrote", os.path.relpath(out, ROOT))


if __name__ == "__main__":
    main()
