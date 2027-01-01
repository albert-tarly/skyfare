"""The MP3 award songs evened out (owner, 2027-01-01: the radio sounds louder than the MP3s). As whole files they match, but a song starts
from its quiet intro, while a station is usually caught in the middle of a track.
  python tools/make_mp3_levels.py          -> export/mp3_levels/<a|b>/<song>.mp3 + export/mp3_levels.html (the owner picks)
  a = the quiet stretches lifted (up to LIFT dB, slowly), b = the same and everything MORE dB louder
  python tools/make_mp3_levels.py --use b [song ...]   the picked ones into assets/audio/music (then --import)"""
import argparse, os, re, shutil, subprocess
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MUSIC = os.path.join(ROOT, "assets", "audio", "music")
OUT = os.path.join(ROOT, "export", "mp3_levels")
SONGS = [("rusty_workhorse_taxi", "Rusty Workhorse Taxi"), ("thanks_to_the_skyline", "Thanks to the Skyline"), ("iron_signal", "Iron Signal"),
         ("salt_air_luxury", "Salt Air Luxury"), ("great_big_town", "Great Big Town")]
STATIONS = [("synthwave", "Diamond Station: Dark Synthwave", 50), ("breakbeat", "Diamond Station: Gritty Breakbeat", 60), ("noir_jazz", "Rich FM: Noir Jazz", 50)]
LEVEL, LIFT, MORE, STEP = -16.4, 6.0, 2.0, 4.0   # LUFS, dB, dB, s


def ff(*args):
    return subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-y", *args], capture_output=True, text=True, errors="replace", check=True).stderr


def short_term(path, af=""):
    log = ff("-i", path, "-vn", "-af", af + "ebur128=framelog=info", "-f", "null", "-")
    return [float(x) for x in re.findall(r" S:\s*(-?[\d.]+)", log)], float(re.findall(r"I:\s*(-?[\d.]+) LUFS", log)[-1])


def envelope(s):
    """(second, dB) every STEP s: how much the 3-second loudness is under LEVEL there. The reading looks back, so it is taken 1.5 s later."""
    n = int(len(s) / 10 / STEP) + 1
    want = []
    for i in range(n):
        at = min(max(int((i * STEP + 1.5) * 10), 29), len(s) - 1)
        want.append(max(0.0, min(LIFT, LEVEL - 0.6 - s[at])))
    last = max(i for i in range(len(s)) if s[i] > LEVEL - 6) / 10   # (its own ending still fades away)
    want = [0.0 if i * STEP > last else w for i, w in enumerate(want)]
    soft = [sum(want[max(0, i - 1):i + 2]) / len(want[max(0, i - 1):i + 2]) for i in range(n)]
    return [(i * STEP, g) for i, g in enumerate(soft)]


def make(song):
    src = os.path.join(MUSIC, song + ".mp3")
    s, was = short_term(src)
    e = envelope(s) + [(1e5, 0.0)]
    terms = "+".join("gte(t,%g)*lt(t,%g)*(%.2f+(%.3f)*(t-%g))" % (t0, t1, g0, (g1 - g0) / (t1 - t0) if t1 < 1e5 else 0, t0)
                     for (t0, g0), (t1, g1) in zip(e, e[1:]) if g0 > 0.01 or g1 > 0.01) or "0"
    lift = "volume='pow(10,(%s)/20)':eval=frame," % terms
    row = [song, was, sum(s[29:300]) / 271]
    for name, more in (("a", 0.0), ("b", MORE)):
        os.makedirs(os.path.join(OUT, name), exist_ok=True)
        dst = os.path.join(OUT, name, song + ".mp3")
        level = short_term(src, lift)[1] if name == "a" else level
        ff("-i", src, "-vn", "-af", lift + "volume=%.2fdB,alimiter=limit=0.84:level=0" % (LEVEL + more - level), "-ar", "44100", "-b:a", "192k", dst)
        t, now = short_term(dst)
        row += [now, sum(t[29:300]) / 271]
    return row


def page():
    from make_radio_cuts import PAGE
    body = '<section data-n="_"><h2>The radio, to compare with</h2>' + "".join(
        '<label>%s<audio id="%s" controls preload="none" src="../assets/audio/music/%s.mp3"></audio></label><button data-a="%s" data-t="%d">From the middle</button>'
        % (title, k, k, k, at) for k, title, at in STATIONS) + '<input placeholder="Comment"></section>'
    for k, title in SONGS:
        body += '<section data-n="%s"><h2>%s</h2>' % (k, title)
        for v, what, src in (("now", "Now", "../assets/audio/music"), ("a", "A: quiet parts lifted", "mp3_levels/a"), ("b", "B: quiet parts lifted, all a little louder", "mp3_levels/b")):
            body += '<label%s>%s<audio controls preload="none" src="%s/%s.mp3"></audio></label>' % (' class="old"' if v == "now" else "", what, src, k)
        body += '<button data-v="now">Keep now</button><button data-v="a">A</button><button data-v="b">B</button><button data-v="too loud">Still uneven</button><input placeholder="Comment"></section>'
    html = PAGE.replace("BODY", body).replace("radio_cuts:", "mp3_levels:").replace("<title>Radio cuts</title>", "<title>MP3 loudness</title>")
    html = re.sub(r"<h1>.*?</p>", "<h1>MP3 award songs: loudness</h1><p>Start a station from the middle, then a song from its start, as it happens in the game.</p>", html, count=1)
    html = html.replace('data-v="too loud">', 'data-v="still uneven">')
    open(os.path.join(ROOT, "export", "mp3_levels.html"), "w", encoding="utf-8", newline="\n").write(html)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--use", choices=["a", "b"])
    p.add_argument("songs", nargs="*")
    a = p.parse_args()
    if a.use:
        for k in a.songs or [k for k, _ in SONGS]:
            shutil.copyfile(os.path.join(OUT, a.use, k + ".mp3"), os.path.join(MUSIC, k + ".mp3"))
        return
    with ThreadPoolExecutor(4) as ex:
        for r in ex.map(make, [k for k, _ in SONGS]):
            print("%-24s now %.1f (start %.1f)   a %.1f (start %.1f)   b %.1f (start %.1f)" % tuple(r))
    page()


if __name__ == "__main__":
    main()
