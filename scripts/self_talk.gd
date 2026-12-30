class_name SelfTalk
extends Node
## The driver talks to themself (SELF_<MOMENT>_<n> lines, voiced by the driver's look) through RideTalk.
## Only with an empty cab (except WITH_PAX: night/dawn, zones, smog), never over a police stop or chase,
## a rage outburst (rage RAGE_CHATTER+) or a passenger's line. No pause between lines (owner, 2026-12-08): a line plays whenever its moment comes, as
## long as no other line is playing; a scrape cuts into another self-talk line (not into another scrape).
## Area lines once per visit, and a visit counts again only SELF_AREA_AGAIN after the last one.

const CHECK := 0.5                   # seconds between looks at the world
const IDLE_AFTER := 20.0             # hovering with no ride this long (then again every IDLE_AGAIN)
const IDLE_AGAIN := 40.0
const CRUISE_AFTER := 35.0           # flying around with no ride this long (then again every CRUISE_AGAIN)
const CRUISE_AGAIN := 60.0
const CRUISE_KMH := 60.0
const SMOG_DEEP_Y := 350.0           # metres: the bottom third of the smog
const SMOG_OUT_AFTER := 20.0         # seconds in the smog before coming out counts
const STORM_NEAR := 700.0            # metres short of the storm wall
const DEPOT_NEAR := 140.0
const NEAR_CRASH := 80.0             # metres: a traffic crash this close
const FUEL_LOW := 20.0               # % of the tank
const HUNGRY := 70.0
const TIRED := 75.0
const NIGHT_HOUR := 21.0
const MILESTONES := [25000.0, 50000.0, 75000.0]
const NeedsScript := preload("res://scripts/needs.gd")
const DUE_AREA := 180.0              # seconds an area line may wait for a quiet moment
const REACTIONS := ["SCRAPE", "BUMP", "NEAR_CRASH", "TIP_GOOD", "TIP_NONE", "LOST_COPS", "MONEY", "WATER", "FLEE", "HIDE"]
const BANGS := ["SCRAPE", "BUMP"]     # into something that stands still / into another car (owner, 2026-12-29)
const CHASE := ["FLEE", "HIDE"]      # said while the police are after the taxi (owner, 2026-12-28); every other line waits
const FLEE_KMH := 120.0              # running like hell: this fast ...
const FLEE_AFTER := 4.0              # ... for this long with the police in sight (the loudspeaker first)
const HIDE_AFTER := 2.0              # out of their sight in the smog this long
const DUE_SMOG := 12.0               # same (short: "down into the soup" is wrong once you're deep in it) for going into / coming out of the smog
const LOW_Y := 50.0 * World.FLOOR_HEIGHT   # suburb / beach / storm lines only this low (floor 50)
const SMOG_SETTLE := 4.0             # seconds in (or out of) the smog before it counts as a change
## Moments the driver mutters even with a passenger in the back (never over the passenger's own line).
const WITH_PAX := ["NIGHT", "DAWN", "WATER", "SMOG_IN", "SMOG_OUT", "SMOG_DEEP", "STORM", "BEACH", "SUBURBS", "CROWN", "DEPOT", "FLEE", "HIDE"]
## Lines about the zone the taxi has just come into: they wait Economy.SELF_ZONE_WAIT (after entering, and after
## the last line, cut-in or pause; cut-ins pause the game, so this clock stops with them).
const ZONES := ["SMOG_IN", "SMOG_OUT", "SMOG_DEEP", "STORM", "BEACH", "SUBURBS", "CROWN", "DEPOT"]

var car: CharacterBody3D
var state: GameState
var fares: Node
var needs: Node
var police: Node
var cutscenes: Node
var home: Node
var talk: RideTalk

var _check := 0.0
var _calm_t := 30.0                  # a quiet start: no calm line in the first seconds
var _playing := ""                   # the moment of the self-talk line playing now
var _playing_react := false          # ... and whether it is a reaction
var _lost_wait := false              # "lost the police" is coming: nothing else before it
var _flee_t := 0.0                   # seconds of running in their sight / hiding in the smog in this chase
var _hide_t := 0.0
var _chase_said := {}                # chase lines said in this chase
var _area := ""                      # the area the taxi is in (for the area lines)
var _area_seen := {}                 # area -> time it was last talked about
var _area_since := 0.0               # _now when the taxi came into _area
var _busy_end := -1e9                # _now when a line or cut-in was last going on
var _due := {}                       # area / smog line waiting for a quiet moment -> give up at this time
var _now := 0.0
var _smog_t := 0.0
var _was_smog := false
var _smog_known := false             # _was_smog holds where the taxi really is
var _smog_flip := 0.0                # seconds the smog state has differed from _was_smog
var _deep_said := false
var _idle_t := 0.0
var _cruise_t := 0.0
var _flags := {}                     # needs said (cleared when the need is gone)
var _hour := -1.0
var _was_home := false
var _money_seen := -1.0
var _last := {}                      # moment -> last line number used
var _water_said := -1e9              # when the "cold water" line last played
var _scrape_at := -1.0               # a scrape line is due at this _now (pushed back by every new bang)
var _scrape_said := -1e9             # when the last scrape line played
const WATER_AGAIN := 90.0


func _ready() -> void:
	car.connect("crashed", _on_crashed)
	car.connect("splashed", _on_splashed)
	if fares:
		fares.connect("ride_done", _on_ride_done)
	if police:
		police.connect("lost_them", _on_lost_them)


## Hooks the traffic crash signal (main.gd: traffic is built before this node).
func watch_traffic(traffic: Node) -> void:
	traffic.connect("wreck", _on_wreck)


func _process(delta: float) -> void:
	_now += delta
	_calm_t -= delta
	_check -= delta
	_scrape_due()
	if _check > 0.0:
		return
	_check = CHECK
	if state.over or Career.menu:
		return
	if talk and talk.busy() or (cutscenes and bool(cutscenes.get("busy"))):
		_busy_end = _now
	var p := car.global_position
	var at_home := home != null and bool(home.get("inside"))
	if _was_home and not at_home and bool(home.get("left_quietly")):   # a new shift (else it was said at the door)
		_moment("GARAGE", true, 3.0)
	_was_home = at_home
	if at_home:
		_smog_known = false   # home is in the smog: flying out of the garage isn't going into it
		_due.erase("SMOG_IN")
		_due.erase("SMOG_OUT")
		_hour = state.hour()   # time goes by upstairs: the morning line is said there (home.gd)
		_flags.erase("DAWN")
		_flags.erase("NIGHT")
		return
	var kmh := float(car.call("speed_kmh"))
	_chase_lines(kmh, World.in_smog(p))

	# Smog in / deep / out.
	# Hovering at the smog top flips in/out every second: a change counts after SMOG_SETTLE.
	var smog := World.in_smog(p)
	if not _smog_known:   # the first look (game start, out of the garage): no line for where it already is
		_smog_known = true
		_was_smog = smog
		_smog_flip = 0.0
		_smog_t = 0.0
	if smog == _was_smog:
		_smog_flip = 0.0
	else:
		_smog_flip += CHECK
		if _smog_flip < SMOG_SETTLE:
			smog = _was_smog
		else:
			_smog_flip = 0.0
	if smog:
		_smog_t += CHECK
		if not _was_smog:
			_due["SMOG_IN"] = _now + DUE_SMOG
		_due.erase("SMOG_OUT")
		if p.y < SMOG_DEEP_Y and not _deep_said:
			_deep_said = _moment("SMOG_DEEP")
	elif _was_smog:
		if _smog_t >= SMOG_OUT_AFTER:
			_due["SMOG_OUT"] = _now + DUE_SMOG
		_due.erase("SMOG_IN")
		_smog_t = 0.0
		_deep_said = false
	_was_smog = smog

	# Areas.
	var area := ""
	if p.z > World.STORM_Z - STORM_NEAR:
		area = "STORM"
	elif p.z > World.BEACH_Z:
		area = "BEACH"
	elif p.z > World.CITY_EDGE_Z:
		area = "SUBURBS"
	elif p.y >= World.CROWN_BOTTOM:
		area = "CROWN"
	elif p.distance_to(Vector3(0.0, World.LEASE_PAD_Y, World.LEASE_PAD_Z)) < DEPOT_NEAR:
		area = "DEPOT"
	if area in ["STORM", "BEACH", "SUBURBS"] and p.y > LOW_Y:
		area = ""   # flying over them high up: the line waits until the taxi comes down
	if area != _area:
		_due.erase(_area)
		_area = area
		_area_since = _now
		if area != "":
			_due[area] = _now + DUE_AREA
	# An area line waits for a quiet moment while the taxi is still there.
	for a: String in _due.keys():
		if _now > float(_due[a]):
			_due.erase(a)
		elif _area_line(a):
			_due.erase(a)

	# Idling / cruising with no ride.
	var trouble := (police and int(police.get("heat")) > 0) or (cutscenes and bool(cutscenes.get("busy"))) 		or _lost_wait
	if int(fares.get("stage")) == 0 and not trouble:
		_idle_t = _idle_t + CHECK if kmh < 20.0 else 0.0
		_cruise_t = _cruise_t + CHECK if kmh >= CRUISE_KMH else _cruise_t
	else:
		_idle_t = 0.0
		_cruise_t = 0.0
	if _idle_t >= IDLE_AFTER and _moment("IDLE"):
		_idle_t = IDLE_AFTER - IDLE_AGAIN
	if _cruise_t >= CRUISE_AFTER and _moment("CRUISE"):
		_cruise_t = CRUISE_AFTER - CRUISE_AGAIN

	# Needs.
	if needs:
		_need("FUEL", float(needs.get("fuel")) / Economy.FUEL_TANK * 100.0 < FUEL_LOW, float(needs.get("fuel")) > 50.0)
		_need("HUNGRY", float(needs.get("hunger")) > HUNGRY, float(needs.get("hunger")) < 40.0)
		_need("TIRED", float(needs.get("fatigue")) > TIRED, float(needs.get("fatigue")) < 40.0)

	# Time of day: night falls, a new day starts (the lease is due then).
	var h := state.hour()
	if _hour >= 0.0:
		if _hour < NIGHT_HOUR and h >= NIGHT_HOUR:
			_flags["NIGHT"] = true
		if _hour < Economy.DAY_START_HOUR and h >= Economy.DAY_START_HOUR:
			_flags["DAWN"] = true
	_hour = h
	for m in ["NIGHT", "DAWN"]:
		if _flags.get(m, false) and _moment(m):
			_flags[m] = false

	# Money milestones on the way to the goal.
	var money := state.money
	if _money_seen >= 0.0:
		for i in MILESTONES.size():
			if _money_seen < MILESTONES[i] and money >= MILESTONES[i]:
				_say("SELF_MONEY_%d" % (i + 1), true)
	_money_seen = money


## One line while running from the police in plain sight, one while hiding from them in the smog (only in it), per chase.
func _chase_lines(kmh: float, smog: bool) -> void:
	if talk == null or police == null or int(police.get("heat")) < 2:
		_flee_t = 0.0
		_hide_t = 0.0
		_chase_said.clear()
		return
	var unseen := float(police.get("_unseen"))
	_flee_t = _flee_t + CHECK if unseen <= 0.0 and not smog and kmh >= FLEE_KMH else 0.0
	_hide_t = _hide_t + CHECK if unseen > 0.0 and smog else 0.0
	for m: Array in [["FLEE", _flee_t, FLEE_AFTER], ["HIDE", _hide_t, HIDE_AFTER]]:
		if float(m[1]) >= float(m[2]) and not _chase_said.has(m[0]) and float(talk.call("_others_left")) <= 0.0 \
				and _moment(str(m[0]), true):   # (nobody else talking: the loudspeaker, a passenger)
			_chase_said[m[0]] = true


## A morning line (SELF_DAWN_n) that's true today: "six hundred, gone" only when the lease was paid, "same lease"
## only with a lease; not the one said last (`last`) if there's another.
static func dawn_line(st: GameState, last := 0) -> int:
	var fits: Array[int] = [3]
	if st.rule("lease"):
		fits.append(2)
	if st.lease_paid:
		fits.append(1)
	if fits.size() > 1:
		fits.erase(last)
	return fits[randi() % fits.size()]


## A need line once when it starts (`on`), again only after it went away (`off`).
func _need(moment: String, on: bool, off: bool) -> void:
	if off:
		_flags.erase(moment)
	elif on and not _flags.has(moment):
		var wait := 0.0
		if moment == "HUNGRY" and _may_talk(false, moment):   # (owner 2026-12-24: the stomach first, then the line)
			wait = float(needs.call("growl"))
		elif moment == "TIRED" and _may_talk(false, moment):   # (a yawn first: the owner's takes, 2026-12-24)
			wait = float(needs.call("yawn"))
		if _moment(moment, false, wait):
			_flags[moment] = true


## An area's line, once per visit and not again for SELF_AREA_AGAIN. True when done with it (said or
## too soon since the last visit).
func _area_line(area: String) -> bool:
	if _now - _area_since < Economy.SELF_ZONE_WAIT:
		return false   # (still due: said once it has been there a moment)
	if _now - float(_area_seen.get(area, -1e9)) < Economy.SELF_AREA_AGAIN:
		return true
	if _moment(area):
		_area_seen[area] = _now
		return true
	return false


## Says a line of `moment` if the driver may talk now. `react`: a reaction (its own shorter gap).
## `delay`: a moment later (after a cut-in). True if it was said (or is about to be).
func _moment(moment: String, react := false, delay := 0.0) -> bool:
	var keys := Passengers.self_keys(moment)
	if keys.is_empty():
		return false
	var n := randi_range(1, keys.size())
	if keys.size() > 1 and n == int(_last.get(moment, 0)):
		n = n % keys.size() + 1   # never the same line twice running
	if moment == "LOST_COPS" and n == 1 and not _flags.get("lost_in_smog", false):
		n = randi_range(2, keys.size())   # "...the smog is bad for you" only after losing them in the smog
	if moment == "SMOG_IN" and n == 1 and not state.has("smog"):
		n = randi_range(2, keys.size())   # "...sonar on..." only with one
	if moment == "CRUISE" and n == 4:
		n = randi_range(1, 3)   # "I should get a radio": there is one now (0.8.0)
	if moment == "DAWN":
		n = dawn_line(state, int(_last.get(moment, 0)))
	if moment == "GARAGE" and n == 2 and not state.rule("lease"):
		n = 4   # ("another six hundred")
	if moment == "TIP_NONE" and n == 2 and not _flags.get("low_stars", false):
		n = 1 if randf() < 0.5 else 3   # "Two stars..." only after a bad rating
	if moment == "SCRAPE" and n == 3 and not car.get("hit_wall"):
		n = [1, 2, 4].filter(func(k: int) -> bool: return k != int(_last.get(moment, 0))).pick_random()   # "Sorry, wall." only to a wall
	if delay > 0.0:
		if not _may_talk(react, moment):
			return false
		get_tree().create_timer(delay, false).timeout.connect(_say.bind("SELF_%s_%d" % [moment, n], react))
		_last[moment] = n
		return true
	if _say("SELF_%s_%d" % [moment, n], react):
		_last[moment] = n
		return true
	return false


## Whether the driver may say a line of `moment` now. Not during cut-ins (boarding, police...), except
## the line on the way out of the home garage.
func _may_talk(react: bool, moment := "") -> bool:
	if talk == null:
		return false
	if talk.busy() and not _cuts_in(moment):
		return false
	if talk.quiet() and not react:   # a calm line waits out the quiet spell after the last one
		return false
	if moment in ZONES and _now - _busy_end < Economy.SELF_ZONE_WAIT:
		return false
	if _lost_wait and moment != "LOST_COPS":
		return false
	var scene := cutscenes != null and bool(cutscenes.get("busy"))
	if (scene or state.paused) and moment != "GARAGE":
		return false
	if int(fares.get("stage")) == 2 and moment not in WITH_PAX:   # a passenger on board (owner, 2026-12-09:
		return false                                              # night/dawn and zone lines are fine then)
	if police and int(police.get("heat")) > 0 and moment not in CHASE:
		return false
	if needs and (float(needs.get("rage")) >= NeedsScript.RAGE_CHATTER or bool(needs.get("at_home"))):
		return false
	return react or _calm_t <= 0.0


## A reaction (a scrape, losing the police, ...) cuts into the driver's own calm line (idling, an area,
## ...); a scrape also into another reaction, but not into another scrape. Never into anyone else's line.
func _cuts_in(moment: String) -> bool:
	if talk.kind != "self":
		return false
	if moment in BANGS:
		return _playing not in BANGS
	return moment in REACTIONS and not _playing_react


func _say(key: String, react: bool) -> bool:
	if not _may_talk(react, key.trim_prefix("SELF_").rstrip("0123456789").trim_suffix("_")):
		return false
	var moment := key.trim_prefix("SELF_").rstrip("0123456789").trim_suffix("_")
	var driver_f := Models.is_female(Career.look)
	var own := "%s_%s" % [key, fares.get("last_rider")]   # (the tip line's own row for a woman / a couple)
	if Passengers.has_key(own):
		key = own
	talk.play([Passengers.line(key, driver_f, driver_f)], "self", _cuts_in(moment))
	_playing = moment
	_playing_react = moment in REACTIONS
	return true


## A burst of bangs = one scrape line, PAX_ROUGH_PAUSE after the last one, at most one per SELF_SCRAPE_GAP
## (owner, 2026-12-21: the lines still came on every repeated crash).
func _on_crashed(_strength: float) -> void:
	if talk:
		if talk.kind == "self" and not _playing_react:
			talk.stop()   # a bang silences the driver's musing at once
		talk.hold(Economy.PAX_ROUGH_PAUSE)   # calm self-talk waits out the burst
	if int(fares.get("stage")) == 2 or _now - _scrape_said < Economy.SELF_SCRAPE_GAP:
		return
	_scrape_at = _now + Economy.PAX_ROUGH_PAUSE


func _scrape_due() -> void:
	if _scrape_at < 0.0 or _now < _scrape_at:
		return
	var others: float = talk.call("_others_left") if talk else 0.0   # a rage outburst: let it finish
	if others > 0.0:
		_scrape_at = _now + others + 0.5
		return
	_scrape_at = -1.0
	if _moment("BUMP" if car.get("hit_vehicle") else "SCRAPE", true):   # (the last bang of the burst)
		_scrape_said = _now


## Into the sea: "the water's cold today" (not every bounce: once per WATER_AGAIN).
func _on_splashed(_strength: float) -> void:
	if _now - _water_said > WATER_AGAIN and _moment("WATER", true, 0.7):
		_water_said = _now


func _on_wreck(pos: Vector3) -> void:
	if pos.distance_to(car.global_position) < NEAR_CRASH:
		_moment("NEAR_CRASH", true, 0.8)


func _on_ride_done(stars: int, tip: float, paid: bool) -> void:
	if not paid:
		return
	_flags["low_stars"] = stars <= 2
	if tip > 0.0 and stars >= 4:
		if randf() < 0.5:
			_moment("TIP_GOOD", true, 2.5)
	elif tip <= 0.0 and randf() < 0.5:
		_moment("TIP_NONE", true, 2.5)


func _on_lost_them(in_smog: bool) -> void:
	_flags["lost_in_smog"] = in_smog
	_lost_cops.call_deferred()


## After the "lost them" cut-in (if any) is over: the police heat is 0 by then.
func _lost_cops() -> void:
	_lost_wait = true
	for i in 60:
		await get_tree().create_timer(0.5, false).timeout
		if not (cutscenes and bool(cutscenes.get("busy"))):
			break
	await get_tree().create_timer(1.0, false).timeout
	_lost_wait = false
	_moment("LOST_COPS", true)
