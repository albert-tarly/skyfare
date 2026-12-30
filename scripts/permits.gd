class_name Permits
extends RefCounted
## What the leasing depot fits to the taxi (0.8.0, docs/plan_0.8.0.md): "smog" = the Smog Permit (brings the sonar and the
## smog rides), "crown" = the Crown Permit (Crown rides, no toll), "auto" = the sonar pings by itself in the smog.
## PURE: a plain dictionary in the save ("gear", GameState.gear); ask `state.has(id)`. They belong to the driver, not to
## the car: a totalled one doesn't lose them. Sold by depot.gd.
## Test flag: --permits=all|none|smog,crown,auto (else a new career has none; review films and forced passengers have both).

const IDS := ["smog", "crown", "auto"]
const REVIEW_FLAGS := ["--pax", "--reel", "--sound-demo=", "--test-talk", "--shot="]   # (filmed as before 0.8.0)


## A new career: `full` = creative (both permits); the tutorial's training car only has the sonar.
static func fresh(full: bool, tutorial := false) -> Dictionary:
	var g := {"smog": full or tutorial, "crown": full, "auto": false, "auto_on": true, "told": []}
	for a in OS.get_cmdline_user_args():
		if REVIEW_FLAGS.any(func(f: String) -> bool: return a.begins_with(f)):
			g.smog = true
			g.crown = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--permits="):
			var list := a.get_slice("=", 1).split(",")
			for id: String in IDS:
				g[id] = "all" in list or id in list
	return g


## A save's gear. Careers from before 0.8.0: the Smog Permit free, the Crown one to buy (owner, 2026-12-30).
static func from_save(d: Dictionary) -> Dictionary:
	var g := {"smog": true, "crown": bool(d.get("creative", false)), "auto": false, "auto_on": true, "told": []}
	if d.get("gear") is Dictionary:
		g.merge(d.gear, true)
	return g


## The price now, after `rides` completed ones (0 = free).
static func price(id: String, rides: int) -> int:
	match id:
		"smog":
			return 0 if rides >= Economy.PERMIT_RIDES else Economy.SMOG_PERMIT_PRICE
		"crown":
			return Economy.CROWN_PERMIT_PRICE
	return Economy.AUTO_SONAR_PRICE


## Why it can't be had yet: "rides" (not on sale before PERMIT_RIDES), "smog" (needs the sonar first), "" = on sale.
static func locked(id: String, gear: Dictionary, rides: int) -> String:
	if id == "crown" and rides < Economy.PERMIT_RIDES:
		return "rides"
	if id == "auto" and not bool(gear.smog):
		return "smog"
	return ""


## May a ride start or end there? (World.layer_at)
static func allows(gear: Dictionary, layer: String) -> bool:
	return bool(gear.smog) if layer == "Smog" else (bool(gear.crown) if layer == "Crown" else true)
