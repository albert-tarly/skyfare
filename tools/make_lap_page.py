"""A seated passenger acting one line alone in a studio (tools/render_lap.gd), both bodies, four sides, as a player.
  python tools/make_lap_page.py [--type ELDER] [--line BOARD_1] [--models 0,6] [--len 5.5] [--fps 15] [--title "..."] [--project <copy of the project>]
-> export/acting/lap_<type>_<line>.html (~1 min) and the measured heights over the cloth in export/acting/lap/<type>_<line>_<model>.txt"""
import argparse
import glob
import os
import subprocess
from concurrent.futures import ThreadPoolExecutor

import player_page

ap = argparse.ArgumentParser()
for name, value in [("type", "ELDER"), ("line", "BOARD_1"), ("models", "0,6"), ("len", "5.5"), ("fps", "15"), ("project", "."), ("title", "")]:
    ap.add_argument("--" + name, default=value)
args = ap.parse_args()
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
GODOT = os.path.join(os.environ["LOCALAPPDATA"], "Microsoft/WinGet/Packages",
                     "GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe", "Godot_v4.7.2-stable_win64_console.exe")
OUT = os.path.abspath("export/acting/lap").replace("\\", "/")
os.makedirs(OUT, exist_ok=True)


def render(model):
    base = f"{OUT}/{args.type}_{args.line}_{model}"
    for f in glob.glob(base + "_*.jpg"):
        os.remove(f)
    r = subprocess.run([GODOT, "--path", args.project, "--resolution", "320x200", "res://tools/render_lap.tscn", "--", f"--type={args.type}",
                        f"--line={args.line}", f"--model={model}", f"--len={args.len}", f"--fps={args.fps}", f"--out={OUT}"],
                       capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=300)
    log = (r.stdout + r.stderr).splitlines()
    with open(base + ".txt", "w", encoding="utf-8") as f:
        f.write("\n".join(l for l in log if "[lap]" in l))
    files = sorted(glob.glob(base + "_*.jpg"))
    print(model, len(files), "frames", [l for l in log if "SCRIPT ERROR" in l][:3], flush=True)
    return {"name": "man" if int(model) < 6 else "woman",
            "frames": [[int(f[-8:-4]) / 100, f"lap/{os.path.basename(f)}?{int(os.path.getmtime(f))}"] for f in files]}


with ThreadPoolExecutor(2) as pool:
    who = list(pool.map(render, args.models.split(",")))
player_page.write(f"export/acting/lap_{args.type.lower()}_{args.line.lower()}.html", args.title or f"{args.type.capitalize()}, line {args.line}",
                  [{"id": args.line, "title": "Front, above, their left, their right", "who": who}])
