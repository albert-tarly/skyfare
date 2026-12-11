"""Alternatives for one ElevenLabs sound effect, and a page to listen and pick.

    python tools/sfx_trials.py neon_buzz [--force]
reads tools/sfx_trials/<name>.txt (id | seconds | influence | prompt), makes the missing takes in
export/sfx_ab/<name>/<id>.mp3 (key: ELEVENLABS_API_KEY, process or Windows user variable; never typed here),
then writes export/sfx_trials_<name>.html: the current assets/audio/el/<name>.mp3 first, then every take with
its prompt, a pick button and a comment box; the page builds a line to paste back to Claude.
"""
import html
import json
import os
import sys
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def api_key():
    k = os.environ.get("ELEVENLABS_API_KEY")
    if not k and os.name == "nt":
        import winreg
        try:
            with winreg.OpenKey(winreg.HKEY_CURRENT_USER, "Environment") as r:
                k = winreg.QueryValueEx(r, "ELEVENLABS_API_KEY")[0]
        except OSError:
            pass
    if not k:
        sys.exit("Set ELEVENLABS_API_KEY first (see make_voices.ps1).")
    return k


def main():
    name = sys.argv[1]
    force = "--force" in sys.argv
    plan = []
    with open(os.path.join(ROOT, "tools", "sfx_trials", name + ".txt"), encoding="utf-8") as f:
        for line in f:
            if line.strip() and not line.startswith("#"):
                i, sec, infl, prompt = [p.strip() for p in line.split("|", 3)]
                plan.append((i, float(sec), float(infl), prompt))
    out_dir = os.path.join(ROOT, "export", "sfx_ab", name)
    os.makedirs(out_dir, exist_ok=True)
    key = None
    for i, sec, infl, prompt in plan:
        out = os.path.join(out_dir, i + ".mp3")
        if os.path.exists(out) and not force:
            continue
        key = key or api_key()
        body = json.dumps({"text": prompt, "duration_seconds": sec, "prompt_influence": infl}).encode()
        req = urllib.request.Request("https://api.elevenlabs.io/v1/sound-generation?output_format=mp3_44100_128",
                                     data=body, method="POST",
                                     headers={"xi-api-key": key, "Accept": "audio/mpeg", "Content-Type": "application/json"})
        with urllib.request.urlopen(req) as r, open(out, "wb") as f:
            f.write(r.read())
        print("made", i)
    rows = [("current", "assets/audio/el/%s.mp3" % name, "the take in the game now", 0, 0)]
    rows += [(i, "export/sfx_ab/%s/%s.mp3" % (name, i), p, s, inf) for i, s, inf, p in plan]
    page = os.path.join(ROOT, "export", "sfx_trials_%s.html" % name)
    items = []
    for i, src, prompt, sec, inf in rows:
        rel = os.path.relpath(os.path.join(ROOT, src), os.path.dirname(page)).replace(os.sep, "/")
        meta = "" if i == "current" else " <small>%gs, follows the text %d %%</small>" % (sec, inf * 100)
        items.append(f"""<div class="t"><label><input type="radio" name="pick" value="{i}"> <b>{i}</b></label>{meta}
<audio controls preload="auto" src="{html.escape(rel)}"></audio><p>{html.escape(prompt)}</p>
<input class="c" data-id="{i}" placeholder="comment (optional)"></div>""")
    with open(page, "w", encoding="utf-8", newline="\n") as f:
        f.write(f"""<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><title>{name}: alternatives</title><style>
body {{ background: #0b0f24; color: #dfe6ff; font: 15px/1.4 system-ui, sans-serif; margin: 20px; max-width: 900px; }}
.t {{ background: #141a3a; border: 1px solid #2a3470; border-radius: 8px; padding: 10px 14px; margin: 10px 0; }}
.t p {{ color: #9aa6c8; margin: 6px 0; }} audio {{ display: block; width: 100%; margin-top: 6px; }}
.c {{ width: 100%; background: #0b1030; color: #dfe6ff; border: 1px solid #2a3470; border-radius: 4px; padding: 4px; }}
#out {{ background: #0b1030; border: 1px solid #2a3470; padding: 10px; border-radius: 6px; font-family: Consolas, monospace; white-space: pre-wrap; }}
small {{ color: #6f7aa0; }}
</style></head><body><h2>{name}: alternatives</h2>
<p>Play each one (the logo blink takes about 0.7 s; the game plays it quietly). Pick one, add comments if you like, then copy the
box at the bottom and paste it to Claude.</p>
{"".join(items)}
<button onclick="navigator.clipboard.writeText(document.getElementById('out').textContent)">Copy</button>
<div id="out"></div>
<script>
function upd() {{
  const p = document.querySelector('input[name=pick]:checked');
  let s = "{name} pick = " + (p ? p.value : "(none)");
  document.querySelectorAll('.c').forEach(c => {{ if (c.value.trim()) s += "\\n" + c.dataset.id + ": " + c.value.trim(); }});
  document.getElementById('out').textContent = s;
}}
document.querySelectorAll('input').forEach(e => e.addEventListener('input', upd)); upd();
</script></body></html>""")
    print("page:", page)


main()
