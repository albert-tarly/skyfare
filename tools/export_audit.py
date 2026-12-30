"""What in export/ is no longer needed? Only reports, unless --delete is given (a few seconds).

  python tools/export_audit.py                          the groups below, biggest things first
  python tools/export_audit.py --all                    every item, not only the biggest
  python tools/export_audit.py --days 14                "old" = untouched for 14 days (default 7)
  python tools/export_audit.py --delete raw,baked       deletes these groups for good, ONLY after the owner's yes
  python tools/export_audit.py --delete review --only "acting/frames_*_lines_*"      a part of a group

Groups:
  raw     .avi films with an .mp4 of the same length beside them
  baked   frames already made into videos (acting/talk/frames, all their clips newer than the frames)
  broken  .mp4 files that don't open
  builds  Windows builds older than the newest one
  parts   cut pieces of a trailer whose finished film is gone
  orphan  old picture folders and films that no page in export/ shows
  review  old review pages with their pictures and films (owner, 2026-12-28: not needed once approved)
  sounds  old trial takes and before-edit copies (owner, 2026-12-28: not needed; the picked takes are in assets/)
  no_copy .avi films WITHOUT a full .mp4 (deleting loses the film)
KEEP below is never listed, never deleted. export/ isn't in git: nothing here can be brought back."""
import argparse
import fnmatch
import glob
import os
import re
import shutil
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "export")
KEEP = {  # path in export/ -> why
    "trailer/music": "generated music, the owner may still use it",
    "music": "songs the owner picked for the game (docs/plan_0.8.0.md)",
    "trailer/narrator/bella": "the narrator edit_trailer.py reads",
    "sound_review": "waiting for the owner's listening check",
    "playtest": "test players' reports",
    "logo_trace": "read again by logo_taxi_trace.py",
    "linux": "the Linux build",
    "icon": "the icon's sizes",
    "skyfare_logo_square.png": "finished logo", "skyfare_logo_square_no_city.png": "finished logo",
}
KEEP_BUT = {"raw", "broken"}  # these two are looked for inside KEEP folders too: the film's copy stays
PICTURES = {".png", ".jpg", ".jpeg", ".webp"}
FILMS = {".mp4", ".avi"}
SOUNDS = ("voice_ab", "voice_trials", "sfx_ab", "trailer/narrator", "trailer/narrator_farewell", "trailer/narrator_hailr")


def rel(p):
    return os.path.relpath(p, ROOT).replace("\\", "/")


def kept(r):
    return any(r == k or r.startswith(k + "/") for k in KEEP)


def seconds(path):
    """Length of a film; None = it doesn't open."""
    try:
        out = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", path],
                             capture_output=True, text=True, timeout=30).stdout.strip()
        return float(out)
    except (ValueError, subprocess.TimeoutExpired):
        return None


def opens(path):
    """An .mp4 has its index (the "moov" box); a film cut off while being written doesn't."""
    with open(path, "rb") as f:
        while len(head := f.read(8)) == 8:
            size, kind = int.from_bytes(head[:4], "big"), head[4:]
            if kind == b"moov":
                return True
            if size == 1:
                size = int.from_bytes(f.read(8), "big") - 8
            if size < 8:
                return False
            f.seek(size - 8, 1)
    return False


def scan():
    files = {}
    for folder, _, names in os.walk(ROOT):
        for n in names:
            p = os.path.join(folder, n)
            s = os.stat(p)
            files[rel(p)] = (s.st_size, s.st_mtime)
    return files


def item_of(r):
    """The thing a picture or film belongs to: its folder (one level down, two in acting/) or the file itself."""
    bits = r.split("/")
    depth = 2 if bits[0] == "acting" else 1
    return "/".join(bits[:depth]) if len(bits) > depth else r


def audit(files, days):
    found = {g: [] for g in ("raw", "baked", "broken", "builds", "parts", "orphan", "review", "sounds", "no_copy")}
    taken = set()

    def add(group, path, note=""):
        if path in taken or (kept(path) and group not in KEEP_BUT):
            return
        taken.add(path)
        size = files[path][0] if path in files else sum(
            s for f, (s, _) in files.items() if f.startswith(path + "/") and f not in taken and not f.startswith(tuple(t + "/" for t in taken - {path})))
        found[group].append((size, path, note))

    films = [f for f in files if os.path.splitext(f)[1].lower() in FILMS]
    good = {f: opens(os.path.join(ROOT, f)) for f in films if f.endswith(".mp4")}
    pairs = [f for a in films if a.endswith(".avi") for f in (a, a[:-4] + ".mp4") if f in files]
    with ThreadPoolExecutor(4) as pool:
        length = dict(zip(pairs, pool.map(lambda f: seconds(os.path.join(ROOT, f)), pairs)))
    for f in films:
        if f.endswith(".mp4") and not good[f]:
            add("broken", f)
    for f in films:
        if f.endswith(".avi"):
            a, b = length[f], length.get(f[:-4] + ".mp4")
            if a and b and abs(a - b) < 0.5:
                add("raw", f)
            else:
                add("no_copy", f)

    frames = "acting/talk/frames"
    shots = [f for f in files if f.startswith(frames + "/")]
    clips = {}
    for f in shots:
        clip = re.sub(r"_\d+\.jpg$", "", os.path.basename(f))
        clips[clip] = max(clips.get(clip, 0), files[f][1])
    if shots and all(good.get(f"acting/talk/{c}.mp4") and files[f"acting/talk/{c}.mp4"][1] >= t for c, t in clips.items()):
        add("baked", frames, "%d frames, %d clips made" % (len(shots), len(clips)))

    builds = sorted((f for f in files if re.fullmatch(r"Skyfare[^/]*\.exe", f)), key=lambda f: files[f][1])
    for f in builds[:-1]:
        add("builds", f)
    for d in {f.split("/")[1] for f in files if f.startswith("trailer/") and f.count("/") > 1}:
        if d.endswith("_parts") and f"trailer/{d[:-6]}.mp4" not in files:
            add("parts", "trailer/" + d)

    old = time.time() - days * 86400
    newest = {}
    for f, (_, when) in files.items():
        for d in SOUNDS:
            if f.startswith(d + "/") and not kept(f):
                bits = f.split("/")
                newest["/".join(bits[:d.count("/") + 2])] = max(newest.get("/".join(bits[:d.count("/") + 2]), 0), when)
    for it, when in newest.items():
        if when <= old:
            add("sounds", it, time.strftime("%Y-%m-%d", time.localtime(when)))

    words = {}   # page -> every file and folder name in it (pictures inside the page itself cut out first)
    for f in files:
        if f.endswith(".html") and not f.startswith(SOUNDS):
            with open(os.path.join(ROOT, f), encoding="utf-8", errors="replace") as h:
                words[f] = set(re.findall(r"[\w.-]+", re.sub(r"base64,[A-Za-z0-9+/=]+", "", h.read())))
    items, newest = set(), {}
    for f, (_, when) in files.items():
        newest[item_of(f)] = max(newest.get(item_of(f), 0), when)
        if os.path.splitext(f)[1].lower() in PICTURES | FILMS and f not in taken and not f.startswith(("trailer/", "reel/", "home/") + SOUNDS):
            items.add(item_of(f))
    for it in items:
        if newest[it] > old:
            continue
        shown = [p for p, w in words.items() if os.path.splitext(p)[0] == it or os.path.basename(it) in w]
        note = time.strftime("%Y-%m-%d", time.localtime(newest[it])) + (", shown by " + ", ".join(shown[:3]) if shown else "")
        add("review" if shown else "orphan", it, note)
    for f in words:
        if files[f][1] <= old:
            add("review", f)
    return found


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--days", type=float, default=7)
    p.add_argument("--all", action="store_true")
    p.add_argument("--delete", default="", help="groups, comma-separated")
    p.add_argument("--only", default="*", help="with --delete: only paths like this")
    a = p.parse_args()
    if not shutil.which("ffprobe"):
        sys.exit("ffprobe (ffmpeg) not found: can't tell a full film from a broken one")
    files = scan()
    found = audit(files, a.days)
    wanted = [g for g in a.delete.split(",") if g]
    if set(wanted) - set(found):
        sys.exit("no such group: " + ", ".join(set(wanted) - set(found)))
    mb = 2 ** 20
    if not wanted:
        print("export/: %.0f MB in %d files" % (sum(s for s, _ in files.values()) / mb, len(files)))
        for g, rows in found.items():
            rows.sort(reverse=True)
            print("\n%-8s %7.0f MB  %d items" % (g, sum(r[0] for r in rows) / mb, len(rows)))
            for size, path, note in rows if a.all else rows[:12]:
                print("   %8.1f MB  %s%s" % (size / mb, path, "  (%s)" % note if note else ""))
        print("\nkept on purpose: " + ", ".join(KEEP))
        return
    gone = 0
    for g in wanted:
        for size, path, _ in found[g]:
            if not fnmatch.fnmatch(path, a.only):
                continue
            full = os.path.join(ROOT, path)
            if not os.path.exists(full):
                continue   # went with its folder
            if os.path.isdir(full):
                shutil.rmtree(full)
            else:
                os.remove(full)
            gone += size
            print("deleted", path)
    print("%.0f MB deleted" % (gone / mb))


if __name__ == "__main__":
    main()
