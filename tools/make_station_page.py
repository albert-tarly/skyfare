"""The driver at the stations (scripts/station_act.gd), as a player, three bodies side by side -> export/acting/stations.html
  python tools/make_station_page.py [--fps 10] [--no-render] [--project <copy of the project to render from>]
Renders tools/render_station.gd nine times (three at once, a few minutes in all), then writes the page.
--no-render = only the page, from the frames already there."""
import argparse
import glob
import os
import subprocess
from concurrent.futures import ThreadPoolExecutor

import player_page

ap = argparse.ArgumentParser()
ap.add_argument("--fps", default="10")
ap.add_argument("--no-render", action="store_true")
ap.add_argument("--project", default=".")
args = ap.parse_args()
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
GODOT = os.path.join(os.environ["LOCALAPPDATA"], "Microsoft/WinGet/Packages",
                     "GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe", "Godot_v4.7.2-stable_win64_console.exe")
OUT = os.path.abspath("export/acting/station").replace("\\", "/")
AT = [("fuel", "Filling station"), ("pod", "Sleep capsule"), ("food", "Noodle bar")]
WHO = [("2", "man"), ("7", "woman"), ("9", "punk")]
os.makedirs(OUT, exist_ok=True)


def render(job):
    at, model = job
    for f in glob.glob(f"{OUT}/{at}_{model}_*.jpg"):
        os.remove(f)
    r = subprocess.run([GODOT, "--path", args.project, "--resolution", "640x360", "--script", "res://tools/render_station.gd", "--",
                        f"--at={at}", f"--model={model}", f"--fps={args.fps}", f"--out={OUT}"],
                       capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=900)
    bad = [l for l in (r.stdout + r.stderr).splitlines() if "SCRIPT ERROR" in l]
    print(at, model, "%d frames" % len(glob.glob(f"{OUT}/{at}_{model}_*.jpg")), bad[:3], flush=True)


if not args.no_render:
    with ThreadPoolExecutor(3) as pool:
        list(pool.map(render, [(a, m) for a, _ in AT for m, _ in WHO]))

scenes = []
for at, title in AT:
    who = []
    for m, name in WHO:
        files = sorted(glob.glob(f"{OUT}/{at}_{m}_*.jpg"))
        who.append({"name": name, "frames": [[int(f[-8:-4]) / 100, f"station/{os.path.basename(f)}?{int(os.path.getmtime(f))}"] for f in files]})
    scenes.append({"id": at, "title": title, "who": who})

player_page.write("export/acting/stations.html", "The driver at the stations", scenes)
