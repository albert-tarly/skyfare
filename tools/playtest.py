"""Test players (scripts/playtester.gd) that play the real game like people, several at once, and what came of it.

  python tools/playtest.py                                    3 drivers x 2 careers x 3 days (~20 min)
  python tools/playtest.py --drivers careful --seeds 1-4 --days 5
  python tools/playtest.py --days 20 --total careful=40,average=40,careless=20   new careers (next seeds) until each has
                                                              played that many days: a fired driver starts over (~3 h)
  python tools/playtest.py --watch average                    look at one playing, in a window (close it to stop)
  python tools/playtest.py --report                           only add up the runs already made

Careers run in the throwaway save slots 20-29 (never the owner's), up to --jobs at a time (default 3).
Reports: export/playtest/<name>/<driver>_<seed>.json and .log; the summary goes to the screen and summary.txt there.
"""
import argparse, collections, concurrent.futures as cf, glob, json, os, queue, subprocess, sys, threading, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GODOT = os.path.expandvars(r"%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_"
                           r"8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe")
GROUPS = [("fares", ["BANK_FARE", "BANK_VOUCHER"]), ("tips", ["BANK_TIP"]), ("lease", ["BANK_LEASE"]),
          ("repairs", ["BANK_REPAIR"]), ("debt", ["BANK_DEBT_PAY"]), ("crash fines", ["BANK_PAX_FINE"]),
          ("police", ["BANK_FINES", "BANK_BRIBE", "BANK_IMPOUND"]), ("fuel", ["BANK_FUEL"]),
          ("food+pod", ["BANK_FOOD", "BANK_POD", "BANK_SNACK"]), ("Crown toll", ["BANK_TOLL"]), ("permits", ["BANK_SMOG", "BANK_CROWN", "BANK_AUTO"])]


def seeds(text):
    out = []
    for part in text.split(","):
        a, _, b = part.partition("-")
        out += range(int(a), int(b or a) + 1)
    return out


def run(job, out, days, project, slots, minutes):
    driver, seed = job
    slot = slots.get()
    base = os.path.join(out, f"{driver}_{seed}")
    try:
        with open(base + ".log", "w", encoding="utf-8") as log:
            subprocess.run([GODOT, "--headless", "--path", project, "--fixed-fps", "30", "--", "--new-game",
                            f"--playtest={driver}", f"--playtest-seed={seed}", f"--playtest-days={days}",
                            f"--playtest-out={base}.json".replace("\\", "/"), f"--test-slot={slot}", "--no-warm-up",
                            "--lang=en"], stdout=log, stderr=subprocess.STDOUT, timeout=minutes * 60)
        print(f"done {driver} {seed}", flush=True)
    except subprocess.TimeoutExpired:
        print(f"TOO LONG {driver} {seed} (see {base}.log)", flush=True)
    finally:
        slots.put(slot)


def fill(totals, days, jobs, go, out):
    """Keeps `jobs` careers going, the driver furthest behind first, until each has played its total days."""
    lock, got, going, seed = threading.Lock(), collections.Counter(), collections.Counter(), collections.Counter()

    def worker():
        while True:
            with lock:
                if all(got[k] >= t for k, t in totals.items()):
                    return
                left = {d: t - got[d] - going[d] for d, t in totals.items() if got[d] + going[d] < t}
                d = max(left, key=lambda k: left[k] / totals[k]) if left else None
                if d:
                    n = min(days, left[d])
                    seed[d] += 1
                    s = seed[d]
                    going[d] += n
            if d is None:   # somebody may still get fired early
                time.sleep(5)
                continue
            go((d, s), n)
            f = os.path.join(out, f"{d}_{s}.json")
            played = len(json.load(open(f, encoding="utf-8"))["days"]) if os.path.exists(f) else 0
            with lock:
                going[d] -= n
                got[d] += max(played, 1)   # (never forever)

    with cf.ThreadPoolExecutor(jobs) as pool:
        for w in [pool.submit(worker) for _ in range(jobs)]:
            w.result()


def details(say, runs, days, done, hits, money, n):
    """What the longer runs are for: the spread, the weeks, police by reason, where the damage comes from."""
    nets = sorted(sum(d["money"].values()) for d in days)
    say(f"   a day's net: worst ${nets[0]:,.0f}, middle ${nets[len(nets) // 2]:,.0f}, best ${nets[-1]:,.0f}; "
        f"{sum(v < 0 for v in nets)} of {len(nets)} days lost money")
    weeks = collections.defaultdict(list)
    for d in days:
        weeks[(d["day"] - 1) // 5].append(d)
    for w, v in sorted(weeks.items()):
        m = len(v)
        say(f"   days {w * 5 + 1}-{w * 5 + 5}: net ${sum(sum(d['money'].values()) for d in v) / m:,.0f}/day, {sum(d['rides'] for d in v) / m:.1f} rides, "
            f"{sum(d['damage'] for d in v) / m:.0f} % damage, rating {sum(d['rating'] for d in v) / m:.2f} ({m} days)")
    earned = sum(money[k] for k in ("BANK_FARE", "BANK_VOUCHER", "BANK_TIP")) / n
    fixed = -sum(money[k] for k in ("BANK_LEASE", "BANK_FUEL", "BANK_FOOD", "BANK_POD", "BANK_SNACK", "BANK_TOLL")) / n
    net = sum(money.values()) / n
    wreck = 10000 * sum(len(r["wrecks"]) for r in runs) / n
    debt = -money["BANK_DEBT_PAY"] / n

    def to_goal(v):
        return f"{95600 / v:.0f} days" if v > 0 else "never"
    say(f"   to $100,000 at this pace: {to_goal(net)}; with the wrecks' debt paid off too: {to_goal(net + debt - wreck)}; "
        f"with no crashes and no police: {to_goal(earned - fixed)}")
    why, paid = collections.Counter(), collections.Counter()
    for r in runs:
        for f in r["fines"]:
            k = "+".join(sorted(x.replace("POLICE_", "").lower() for x in f["why"])) or "?"
            why[k] += 1
            paid[k] += f["paid"]
    if why:
        say("   police: " + "; ".join(f"{k} {why[k] / n:.2f} a day, ${v / n:.0f}/day" for k, v in paid.most_common()))
    total = sum(h["damage"] for h in hits) or 1
    for title, key in (("damage by area", lambda h: h["layer"]), ("damage while", lambda h: h["doing"]),
                       ("damage by", lambda h: "traffic" if h["into"] == "traffic" else "hard hits (0.5+)" if h["s"] >= 0.5 else "light hits")):
        c = collections.Counter()
        for h in hits:
            c[key(h)] += h["damage"]
        say(f"   {title}: " + ", ".join(f"{k} {v / total:.0%}" for k, v in c.most_common()))
    where = collections.Counter(f"{w['layer']}, {w['doing']}" for r in runs for w in r["wrecks"])
    if where:
        say("   wrecked: " + "; ".join(f"{v} x {k}" for k, v in where.most_common()))
    types = collections.defaultdict(list)
    for x in done:
        types[x["type"]].append(x)
    say("   by passenger ($ with the tip, seconds, damage %, stars): " + "; ".join(
        f"{t} x{len(v)} ${sum(x['price'] * bool(x['paid']) + x['tip'] for x in v) / len(v):.0f} {sum(x['ride_s'] + x['pickup_s'] for x in v) / len(v):.0f} s "
        f"{sum(x.get('damage', 0) for x in v) / len(v):.0f} % {sum(x['stars'] for x in v) / len(v):.1f}"
        for t, v in sorted(types.items(), key=lambda q: -len(q[1]))))


def zone(x):
    return "Crown" if "Crown" in (x["from"], x["to"]) else "Smog" if "Smog" in (x["from"], x["to"]) else \
        "Suburbs" if x["from"] != x["to"] or x["to"] == "Suburbs" else "Lanes"


def add_up(out):
    lines, by = [], collections.defaultdict(list)
    for f in sorted(glob.glob(os.path.join(out, "*.json"))):
        r = json.load(open(f, encoding="utf-8"))
        by[r["driver"]].append(r)
    say = lines.append
    for driver, runs in by.items():
        days = [d for r in runs for d in r["days"]]
        rides = [x for r in runs for x in r["rides"]]
        hits = [h for r in runs for h in r["hits"]]
        n = max(len(days), 1)
        for r in runs:   # the first day also holds the next one's lease (taken at 06:00, just before the day is closed)
            if r["days"] and "BANK_LEASE" in r["days"][0]["money"]:
                r["days"][0]["money"]["BANK_LEASE"] += 600
        wrecks = sum(max(0, round((r["days"][-1]["debt"] + 500 * sum("BANK_DEBT_PAY" in d["money"] for d in r["days"])) / 10000)) for r in runs if r["days"])
        if all("wrecks" in r for r in runs):
            wrecks = sum(len(r["wrecks"]) for r in runs)
        fixed = -sum(d["money"].get("BANK_REPAIR", 0) for d in days) / runs[0].get("repair_price", 30)
        done = [x for x in rides if "stars" in x]
        lost = [x for x in rides if "lost" in x]
        say(f"== {driver}: {len(runs)} careers, {len(days)} days")
        for r in runs:
            nets = [round(d["end"] - d["start"]) for d in r["days"]]
            last = r["days"][-1] if r["days"] else {}
            say(f"   seed {r['seed']}: bank change per day {nets}, debt {last.get('debt', 0):.0f}, rating {last.get('rating', 0)}, {r['why']}")
            if r.get("permits"):
                say("      permits: " + ", ".join(f"{p['id']} on day {p['day']} after {p['rides']} rides" for p in r["permits"]))
        money = collections.Counter()
        time = collections.Counter()
        for d in days:
            for k, v in d["money"].items():
                money[k] += v
            for k, v in d["time"].items():
                time[k] += v
        say(f"   per day: net ${sum(money.values()) / n:,.0f}, {len(done) / n:.1f} rides, {len(lost) / n:.1f} lost, "
            f"{len(hits) / n:.1f} hits ({sum(h['s'] >= 0.5 for h in hits) / n:.1f} hard), {sum(d['stuck'] for d in days) / n:.1f} stuck")
        hurt = sum(d["damage"] for d in days) or fixed + 100 * wrecks
        say(f"   {wrecks} cars wrecked ($10,000 of debt each, not in the net), about {hurt / max(len(done), 1):.0f} % damage a ride")
        known = set()
        parts = []
        for name, keys in GROUPS:
            known |= set(keys)
            v = sum(money[k] for k in keys) / n
            if abs(v) >= 0.5:
                parts.append(f"{name} {v:+,.0f}")
        rest = {k: round(v / n) for k, v in money.items() if k not in known and abs(v / n) >= 0.5}
        say("   money/day: " + ", ".join(parts) + (f", other {rest}" if rest else ""))
        total = sum(time.values()) or 1
        say(f"   time awake/day {total / n / 60:.1f} min: " + ", ".join(f"{k} {v / total:.0%}" for k, v in time.most_common()))
        if done:
            m = len(done)
            mean = lambda k: sum(x.get(k, 0) for x in done) / m
            say(f"   a ride: price ${mean('price'):.0f}, tip ${mean('tip'):.0f}, trip {mean('trip'):.0f} m, to the pickup {mean('pickup_s'):.0f} s, "
                f"on board {mean('ride_s'):.0f} s (estimate {mean('est'):.0f}), stars {mean('stars'):.1f}, not paid {sum(not x['paid'] for x in done)}")
            zones = collections.defaultdict(list)
            for x in done:
                zones[zone(x)].append(x)
            say("   by area: " + "; ".join(f"{z} {len(v)} rides ${sum(x['price'] for x in v) / len(v):.0f} in "
                f"{sum(x['ride_s'] + x['pickup_s'] for x in v) / len(v):.0f} s, {sum(x.get('damage', 0) for x in v) / len(v):.0f} % damage" for z, v in zones.items()))
        if hits:
            say(f"   hits: smog {sum(h['smog'] for h in hits)}, traffic {sum(h['into'] == 'traffic' for h in hits)}, other {sum(not h['smog'] and h['into'] != 'traffic' for h in hits)}")
        if days and all("wrecks" in r for r in runs):
            details(say, runs, days, done, hits, money, n)
        say("")
    return "\n".join(lines)


def main():
    a = argparse.ArgumentParser()
    a.add_argument("--drivers", default="careful,average,careless")
    a.add_argument("--seeds", default="1-2")
    a.add_argument("--days", type=int, default=3)
    a.add_argument("--total", help="driver=days,...: start new careers until each driver has played that many (instead of --drivers, --seeds)")
    a.add_argument("--jobs", type=int, default=3)
    a.add_argument("--name", default="last")
    a.add_argument("--minutes", type=float, default=30, help="longest one career may take")
    a.add_argument("--project", default=ROOT, help="a copy of the project to play (while the real one is being edited)")
    a.add_argument("--report", action="store_true")
    a.add_argument("--watch", metavar="DRIVER", help="play one career in a window, at normal speed, to look at")
    o = a.parse_args()
    if o.watch:
        subprocess.run([GODOT, "--path", o.project, "--", "--new-game", f"--playtest={o.watch}",
                        f"--playtest-seed={seeds(o.seeds)[0]}", f"--playtest-days={o.days}", "--test-slot=29", "--lang=en"])
        return
    out = os.path.join(ROOT, "export", "playtest", o.name)
    os.makedirs(out, exist_ok=True)
    if not o.report:
        slots = queue.Queue()
        for s in range(20, 20 + min(o.jobs, 10)):
            slots.put(s)
        if o.total:
            totals = {k: int(v) for k, v in (p.split("=") for p in o.total.split(","))}
            fill(totals, o.days, min(o.jobs, 10), lambda j, n: run(j, out, n, o.project, slots, o.minutes), out)
        jobs = [] if o.total else [(d, s) for s in seeds(o.seeds) for d in o.drivers.split(",")]
        with cf.ThreadPoolExecutor(min(o.jobs, 10)) as pool:
            list(pool.map(lambda j: run(j, out, o.days, o.project, slots, o.minutes), jobs))
    text = add_up(out)
    sys.stdout.reconfigure(encoding="utf-8")
    print(text)
    open(os.path.join(out, "summary.txt"), "w", encoding="utf-8").write(text)


main()
