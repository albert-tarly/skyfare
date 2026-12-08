# Builds export/translation_review.html: every string from i18n/strings.csv plus the
# suggested rewrites in tools/text_suggestions.json, with take / keep / my-variant per language
# and a Copy button for the decisions.  Usage: python tools/make_text_review.py
import csv, json, os, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
rows = list(csv.reader(open(os.path.join(ROOT, "i18n", "strings.csv"), encoding="utf-8")))
sug = json.load(open(os.path.join(ROOT, "tools", "text_suggestions.json"), encoding="utf-8"))

VOICED = ("CUT_COP_", "CUT_RIGHTS_", "DRIVER_RAGE_", "HOME_SAY_", "HOME_TV_NEWS_", "PAX_", "SELF_")
PLACES = [("PAX_", "Passenger dialogue, spoken"), ("SELF_", "Driver self-talk, spoken"), ("TUT_", "Tutorial card"), ("HOME_SAY_", "Room, spoken"), ("HOME_TV_NEWS_", "TV news, spoken"),
          ("HOME_", "Room"), ("DRIVER_RAGE_", "Driver, spoken"), ("CUT_", "Cut-in, spoken"),
          ("HUD_", "Flight HUD"), ("MSG_", "Event feed"), ("WARN_", "Event feed"), ("POLICE_", "Police stop"),
          ("RECEIPT_", "Impound receipt"), ("BANK_", "Bank app"), ("PHONE_", "Phone"), ("TRAIT_", "Traits"),
          ("RULES_", "How to play / rules"), ("RULE_", "Creative rules"), ("MENU_", "Menu"), ("NEW_", "New career"),
          ("PAUSE_", "Pause menu"), ("OVER_", "End screen"), ("END_", "End screen"), ("SET_", "Settings"),
          ("CTRL_", "Controls"), ("NAV_", "Navigator"), ("SIGN_", "3D sign"), ("DOCK_", "Station card"),
          ("HINT_", "Station hint"), ("PROMPT_", "Key prompt"), ("JOB_", "Job card"), ("TAG_", "Phone"),
          ("MODE_", "New career"), ("PRESET_", "Creative rules"), ("STOP_", "Stop names"),
          ("RIDE_", "Job card"), ("LAYER_", "City layers"), ("COMPASS_", "Compass")]

def place(k):
    for p, name in PLACES:
        if k.startswith(p):
            return name
    return "Other"

by_key = {s["k"]: s for s in sug["rows"]}
data = []
for r in rows[1:]:
    if len(r) < 4:
        continue
    k = r[0]
    s = by_key.get(k, {})
    for lang in ("en", "uk", "ru"):
        if lang in s and s[lang] == {"en": r[1], "uk": r[2], "ru": r[3]}[lang]:
            print("same as now:", k, lang, file=sys.stderr)
    data.append({"k": k, "p": place(k), "v": k.startswith(VOICED),
                 "now": {"en": r[1], "uk": r[2], "ru": r[3]},
                 "s": {l: s[l] for l in ("en", "uk", "ru") if l in s},
                 "t": s.get("t", []), "why": s.get("why", "")})
missing = set(by_key) - {d["k"] for d in data}
if missing:
    sys.exit("unknown keys in suggestions: %s" % missing)
# suggested rows first, in the order of the suggestions file
order = {k: i for i, k in enumerate(by_key)}
data.sort(key=lambda d: order.get(d["k"], 10000))

payload = json.dumps({"rows": data, "notes": sug["notes"]}, ensure_ascii=False).replace("</", "<\\/")
tpl = open(os.path.join(ROOT, "tools", "text_review_template.html"), encoding="utf-8").read()
out = os.path.join(ROOT, "export", "translation_review.html")
os.makedirs(os.path.dirname(out), exist_ok=True)
open(out, "w", encoding="utf-8", newline="\n").write(tpl.replace("/*DATA*/null", payload))
print(out, len(data), "strings,", len(by_key), "with suggestions")
