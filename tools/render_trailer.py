"""Films the 0.7.2 trailer's shots (scripts/trailer_shots.gd), each in its own run of the game.

  python tools/render_trailer.py --project <copy> --out <folder> [--tall] [--draft] [--lang uk] [shot ...]

--project  a copy of the game to film from (its override.cfg is written and removed; saves go to their own folder,
           "SkyfareFilm", never the player's). --draft = small and 15 fps, for checking. Per shot: <shot>.avi, <shot>.log and
           <shot>.json {fps, segs: {name: [in, out]}, takes: [[frame, take]]}, plus <shot>.jpg = a sheet of frames.
"""
import argparse
import json
import os
import queue
import re
import shutil
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GODOT = os.path.join(os.environ["LOCALAPPDATA"], r"Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe",
                     "Godot_v4.7.2-stable_win64_console.exe")
DRIVER_LOOK = 9 + 11 * (3 + 7 * 10)   # F_Punk, tan skin, teal hair (Models.make_look)
# shot: extra game flags
SHOTS = {"room": [], "garage": [], "city": [], "exec": ["--hello=1"], "tourist": ["--hello=2"], "vip": [], "elder": [], "noodles": [],
         "couple": [], "scrape": [], "streamer": [], "worker": [], "fuel": [], "android": [], "rage": [], "partier": ["--hello=3"],
         "shady": [], "police": [], "lost": [], "arrive": [], "fridge": [], "tea": [], "tv": [], "bed": [], "again": [], "logo": []}
# the radio trailer (tools/make_radio_trailer.py): filmed only when asked for by name
RADIO = {k: [] for k in ("r_dial", "r_city", "r_driver", "r_exec", "r_coast", "r_vip", "r_patrol", "r_shady", "r_award", "r_partier")}
# the bounce teaser (tools/make_bounce_teaser.py): the same
RADIO.update({k: [] for k in ("b_game", "g_hedge", "g_pool", "b_lawn", "b_bush", "b_hedge", "b_pool")})


def film(shot, a, size, fps, slots):
    slot = slots.get()
    try:
        film_in(shot, a, size, fps, slot)
    finally:
        slots.put(slot)


def film_in(shot, a, size, fps, slot):
    base = os.path.join(a.out, shot)
    cmd = [GODOT, "--path", a.project, "--write-movie", base + ".avi", "--fixed-fps", str(fps), "--quit-after", str(150 * fps), "--",
           "--shot=" + shot, "--new-game", "--auto-traits", "--no-warm-up", "--look=%d" % DRIVER_LOOK, "--test-slot=%d" % slot, "--lang=" + a.lang, "--pax-seed=%d" % a.seed] + {**SHOTS, **RADIO}[shot]
    t = time.time()
    with open(base + ".log", "w", encoding="utf-8", errors="replace") as log:
        subprocess.run(cmd, stdout=log, stderr=subprocess.STDOUT, timeout=1500)
    text = open(base + ".log", encoding="utf-8", errors="replace").read()
    segs, takes = {}, []
    for m in re.finditer(r"^\[(seg|take)\] (\S+) (\S+)(?: (\d+))?", text, re.M):
        if m[1] == "seg":
            segs.setdefault(m[2], [None, None])[m[3] == "out"] = int(m[4])
        else:
            takes.append([int(m[2]), m[3].split("/")[-1]])
    json.dump({"fps": fps, "size": size, "segs": segs, "takes": takes}, open(base + ".json", "w"))
    bad = sorted(set(re.findall(r"^.*(?:SCRIPT ERROR|TIMED OUT|trailer: ).*$", text, re.M)))
    print("%-9s %4.0f s  %s%s%s" % (shot, time.time() - t, " ".join("%s=%s-%s" % (k, *v) for k, v in segs.items()),
                                    "" if "[shot] done" in text else "  NOT FINISHED", "".join("\n    " + b.strip() for b in bad)), flush=True)
    good = [v for v in segs.values() if None not in v and v[1] > v[0]]
    if good:   # frames spread over the segments
        total = sum(v[1] - v[0] for v in good)
        step = max(1, total // 20)
        pick = "+".join("between(n,%d,%d)*not(mod(n-%d,%d))" % (v[0], v[1] - 1, v[0], step) for v in good)
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", base + ".avi", "-vf", "select='%s',scale=%s,tile=%s" % (
            pick, "-2:360" if a.tall else "380:-2", "10x2" if a.tall else "5x4"), "-frames:v", "1", "-fps_mode", "vfr", base + ".jpg"])


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--project", required=True)
    p.add_argument("--out", required=True)
    p.add_argument("--tall", action="store_true")
    p.add_argument("--draft", action="store_true")
    p.add_argument("--lang", default="en", choices=["en", "uk", "ru"])
    p.add_argument("--jobs", type=int, default=2)
    p.add_argument("--seed", type=int, default=3)
    p.add_argument("shots", nargs="*")
    a = p.parse_args()
    a.project, a.out = os.path.abspath(a.project), os.path.abspath(a.out)
    if os.path.samefile(a.project, ROOT):
        sys.exit("film from a copy of the project, not the project itself")
    os.makedirs(a.out, exist_ok=True)
    size = (1080, 1920) if a.tall else (1920, 1080)
    if a.draft:
        size = (size[0] // 2, size[1] // 2)
    shutil.copy(os.path.join(ROOT, "scripts", "trailer_shots.gd"), os.path.join(a.project, "scripts"))
    cfg = os.path.join(a.project, "override.cfg")
    with open(cfg, "w") as f:
        f.write('[application]\nconfig/custom_user_dir_name="Godot/app_userdata/SkyfareFilm"\n\n[autoload]\nTrailer="*res://scripts/trailer_shots.gd"\n\n'
                "[display]\nwindow/size/viewport_width=%d\nwindow/size/viewport_height=%d\nwindow/size/borderless=true\n\n"
                "[editor]\nmovie_writer/mjpeg_quality=0.95\nmovie_writer/video_quality=0.95\n" % size)
    try:
        slots = queue.Queue()
        for i in range(a.jobs):
            slots.put(27 - i)   # (a test slot each)
        with ThreadPoolExecutor(a.jobs) as pool:
            list(pool.map(lambda s: film(s, a, size, 15 if a.draft else 30, slots), a.shots or SHOTS))
    finally:
        os.remove(cfg)


if __name__ == "__main__":
    main()
