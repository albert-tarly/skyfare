extends Node3D
## Police (M5): heat 0-3, Sky Patrol cruisers, traffic stops (pay / bribe / drive off), chases, busts.
##
## Heat: 0 clean, 1 pull over, 2 chase, 3 manhunt.
## - Offences count only when a patrol has you in sight (close, no wall between, you not in the smog),
##   except speeding in the Crown, where cameras catch you anywhere. Offences: speeding (boosting past a
##   patrol in the Lanes, over CROWN_LIMIT_KMH in the Crown), visible damage (50 %+), ramming a patrol car.
## - Heat 1: a cruiser comes up behind you, lights on. Slow down and stop near it within PULL_OVER_TIME and
##   the stop panel offers: pay, bribe (may fail), drive off. Not stopping in time = heat 2.
## - Heat 2: two cruisers chase you. One staying close for BUST_TIME = busted: fines + impound + hours in a
##   cell, the car waits at the leasing depot. Out of their sight long enough = lost them; the fine stays
##   as a warrant, paid at the next stop. Chasers follow you down into the top SMOG_DIVE metres of the
##   smog, slower there (SMOG_SPEED) and nearly blind: an obstacle in their way is dodged (climbing over
##   it) only SMOG_DODGE of the time, else they crash and fall burning (one fewer after you). Nobody
##   sees you in the smog, but a chaser near you tracks your heat (THERMAL_*): dive deep or get away
##   sideways. Past the smog bank they follow you down over the suburbs (LOW_Y), where there's little
##   to hide behind (SIGHT_OPEN).
## - Heat 3: a chase that drags on (or ramming them during one) brings four cruisers; busted = jail, career over.
## Cruisers fly the street grid (along a street, turning at crossings); patrols stay above the smog.
## Test flag: --test-police.

const POOL := 8
const PATROLS := 3                   # patrol cruisers kept around you in the Lanes ...
const PATROLS_CROWN := 5             # ... and in the Crown (strict up there)
const PATROLS_SUBURB := 2            # ... and low over the suburbs, the beach and the sea
const SUBURB_PATROL_Y := Vector2(45.0, 160.0)   # how high they fly out there
const PURSUERS := [0, 1, 2, 4]       # cruisers after you, by heat
const PATROL_RADIUS := 650.0
const PATROL_SPEED := Vector2(24.0, 34.0)
const CHASE_SPEED := [0.0, 64.0, 74.0, 88.0]   # the taxi: 55 m/s, ~99 boosted
const ACCEL := 45.0
const LANE := 9.0                    # street half-width the cruisers keep to
const FLOOR_Y := World.SMOG_TOP + 15.0   # they never go into the smog ...
const LOW_Y := 25.0                  # ... but past the smog bank they come down to over the suburb roofs
const YARD_Y := 3.0                  # ... and right down to the ground beside a taxi hiding between the houses
const YARD_NEAR := Vector2(16.0, 40.0)   # m sideways from the taxi: down at its height .. still over the roofs
const SMOG_DIVE := 160.0             # chasers: how far down into the smog they follow you
const SMOG_SPEED := 40.0             # m/s: their top speed in the smog (the taxi: 55, ~99 boosted)
const SMOG_LOOK := 6.0               # m: how far ahead they see an obstacle in the smog
const SMOG_DODGE := 0.5              # share of obstacles they get over in time (else: crash)
const PULL_UP := 14.0                # m/s: climbing over an obstacle
const FORMATION := [Vector3(-4.5, 3.0, 10.0), Vector3(4.5, 3.0, 10.0),
	Vector3(-4.5, -2.5, 19.0), Vector3(4.5, -2.5, 19.0)]   # chase box behind the taxi (formation_slot)
const WRECK_TIME := 6.0              # a crashed cruiser falls burning this long, then it's gone
const TOP_Y := World.CEILING - 10.0
const EDGE_Z := World.CITY_EDGE_Z - 12.0  # no patrols past the city's south edge
const SIGHT := 150.0                 # a patrol notices offences this close
const SIGHT_SUBURB := 250.0          # ... or this close over the open suburbs
const SIGHT_CHASE := 300.0           # ... and keeps track of you this far in a chase
const SIGHT_OPEN := 500.0            # ... or this far over the open suburbs
const THERMAL_RANGE := 70.0          # smog: a chaser this close sideways tracks your engine heat ...
const THERMAL_DEPTH := 180.0         # ... while you're less than this far under the smog top
const BANK_SIGHT := Vector2(45.0, 320.0)   # the thin smog bank past the last towers: sight in the thick .. thin of it
const BANK_CLEAR := World.SMOG_FADE * 0.5 + 20.0   # m past the city edge: patrols fly low from here on
const LANES_LIMIT_KMH := 240.0       # only boosting goes past it
const CROWN_LIMIT_KMH := 140.0       # cameras everywhere in the Crown
const SPEEDING_RED := 1.25           # HUD speed: yellow over the limit, red 25 % over it
const HEAD_START := 6.0              # drove off from a stop: the cruiser right beside you needs this long to get going
const SIREN_LEAD := 5.0              # a stop: you hear the siren this long before the cruiser pulls up
const DAMAGE_LIMIT := 50.0          # cracks and soot show from here (CarFx)
const PULL_OVER_TIME := 20.0
const STOP_KMH := 20.0
const STOP_RANGE := 20.0                # the cruiser pulls up 12 m off the taxi
const LOSE_TIME := [0.0, 0.0, 20.0, 30.0]
const BUST_RANGE := 14.0
const SCENE_GAP := 9.0               # m, how close the chasers come while a passenger gets in or out
const BUST_TIME := [0.0, 0.0, 5.0, 4.0]
const MANHUNT_AFTER := 60.0          # seconds of chase in their sight before more units come (heat 3)
const GRACE := 60.0                  # after a stop or losing them: no new stop for this long
const DAMAGE_GRACE := 240.0          # ... and none for the same damage for this long (time to get it fixed)

var car: CharacterBody3D
var state: GameState
var fares: Node
var needs: Node
var cutscenes: Node
var home: Node
var traffic: Node                    # borrows its crash sparks and smoke

signal lost_them(in_smog: bool)      # a chase got away (self_talk.gd)

var heat := 0
var warrant := 0.0                   # unpaid fines from chases you escaped (saved)
var fine := 0.0                      # what the current offences cost
var reasons: Array[String] = []      # translation keys of the current offences

var _cruisers: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _first := true
var _verdict := {}                   # arrested: {owed, jail}, due once the scene is over (saved)
var _resume := {}                    # a loaded stop or arrest: goes on in the first frame
const RESUME_START := 2.0            # s a loaded chase gives you to find the controls
var _waking := false                 # a patrol found the driver napping: it waits until they come round (nap_stop)
var _timer := 0.0                    # heat 1: seconds left to pull over
var _unseen := 0.0                   # chase: seconds out of their sight
var _chase_time := 0.0
var _bust := 0.0
var _caught := false                # the arrest timer ran out during a passenger's scene
var _grace := 0.0
var _damage_grace := 0.0
var _sight_timer := 0.0
var _seer: Dictionary = {}           # the nearest cruiser that has you in sight, or {}
var _last_seen := Vector3.ZERO
var _flash := 0.0
var _plate := ""
var _stopped := false                # the stop panel is open
var _bribe := 0.0
var _chance := 0.0
var _panel: Control                  # the stop: a HudKit choice card, built when it opens
var _receipt: Control                # after an arrest: the impound receipt card (G / Enter closes it)
var _receipt_then := Callable()
var _panel_layer: CanvasLayer
var _siren: AudioStreamPlayer3D
var _mats := {}
var _bump_msec := 0                  # last time a cruiser shoved the taxi
var _head_start := 0.0              # > 0: just drove off from a stop (no bust, the cruiser lags behind)
var _siren_lead := 0.0               # heat 1: seconds before the cruiser may reach you (siren already on)
var _siren_hold := false           # a cut-in keeps the siren going (heat is already 0)
var _auto_choose := false            # tests: the stop panel picks _test_choice by itself
var _test_scene := ""                # --police-scene=smog|lanes: go straight to that cut-in
var _scene_t := 0.0                  # cut-ins: last frame's time (for per-frame steps)
var _test := false
var _test_time := 0.0
var _test_step := 0
var _test_choice := 0
var _test_drive := 0.0


func _ready() -> void:
	_rng.randomize()
	_make_materials()
	for i in POOL:
		_cruisers.append(_make_cruiser())
	_siren = AudioStreamPlayer3D.new()
	_siren.bus = "World"
	_siren.unit_size = 16.0
	_siren.max_distance = 600.0
	_siren.stream = Sfx.stream("fs/amb_siren")
	add_child(_siren)
	Sfx.stop_on_exit(_siren)
	_siren.finished.connect(func() -> void:
		if heat >= 2 or _siren_hold:
			_siren.play())
	_build_panel()
	var saved: Dictionary = state.loaded.get("police", {})
	_restore(saved)
	_plate = str(car.get("plate"))
	car.connect("crashed", _on_crashed)
	var args := OS.get_cmdline_user_args()
	_test = "--test-police" in args
	_auto_choose = _test or "--test-needs" in args or "--test-tutorial" in args
	for a in args:
		if a.begins_with("--police-scene="):
			_test_scene = a.get_slice("=", 1)
		if a.begins_with("--police-from="):   # (tests: start the list at this step, its time given after a comma)
			_test_step = a.get_slice("=", 1).get_slice(",", 0).to_int()
			_test_time = a.get_slice(",", 1).to_float()


# ---------------------------------------------------------------- per frame

func _physics_process(delta: float) -> void:
	if not _resume.is_empty() and not state.over:
		_go_on()
	if heat >= 2 and not state.over and not _stopped and _ride_scene():
		_chase_in_scene(delta)
		return
	if state.over or state.paused or _stopped:
		return
	if (home and home.get("inside")) or (needs and needs.get("at_home")):
		if heat > 0:
			_lose()   # home in the smog: they don't know where you went
		return
	if not state.rule("police"):   # creative mode / tutorial: no Sky Patrol
		if heat > 0:
			_clear()
		_siren_hold = false
		if _siren.playing:
			_siren.stop()
		for c in _cruisers:
			if str(c.mode) != "off":
				_hide(c)
		return
	if str(car.get("plate")) != _plate:   # a new car after a total loss: the chase is over
		_plate = str(car.get("plate"))
		if heat > 0:
			# They were right behind you when it went down (they never lost you): the fines are due now,
			# the old warrant with them. Lost them first = it's only a warrant (see _lose).
			var owed := fine + warrant
			if owed > 0.0:
				state.charge(owed, "BANK_FINES")
				warrant = 0.0
				state.say(tr("MSG_POLICE_WRECK_FINED") % Economy.money(owed), "warn", "police")
			_clear()
			_grace = GRACE
	if _test:
		_run_test(delta)
		if _stopped or state.paused:   # a test step opened a stop or a cut-in
			return
	if _caught and heat >= 2:   # the time ran out during a passenger's scene
		_busted()
		return
	_grace -= delta
	_damage_grace -= delta
	_siren_lead -= delta
	_head_start -= delta
	_flash += delta
	var p := car.global_position
	_keep_patrols(p)
	for c in _cruisers:
		match str(c.mode):
			"patrol":
				_patrol_move(c, delta, p)
			"chase":
				if not _waking:
					_chase_move(c, delta, p)
			"wreck":
				_wreck_move(c, delta, p)
	_sight_timer -= delta
	if _sight_timer <= 0.0:
		_sight_timer = 0.2
		_seer = _find_seer(p)
		if heat == 0:
			_watch(p)
	match heat:
		1:
			_pull_over(delta, p)
		2, 3:
			_chase(delta, p)
	_lights()
	_siren_follow()


func _process(delta: float) -> void:
	if _receipt:
		var rs := get_viewport().get_visible_rect().size
		_receipt.reset_size()
		_receipt.position = Vector2((rs.x - _receipt.size.x) / 2.0, (rs.y - _receipt.size.y) / 2.0 - 60.0)
		if Input.is_action_just_pressed("use") or Input.is_action_just_pressed("ui_accept"):
			_close_receipt()
		return
	if not _stopped:
		return
	_flash += delta   # the world waits for the driver's choice, the light bar goes on blinking (owner 2026-12-27)
	_lights()
	var vs := get_viewport().get_visible_rect().size
	_panel.reset_size()
	_panel.position = Vector2((vs.x - _panel.size.x) / 2.0, (vs.y - _panel.size.y) / 2.0 - 60.0)
	for i in 3:
		if Input.is_action_just_pressed("pick_%d" % (i + 1)):
			_choose(i)
			return


## Horizontal speed in km/h (climbing fast isn't speeding).
func _flat_kmh() -> float:
	return Vector2(car.velocity.x, car.velocity.z).length() * 3.6


## Heat 0: is a patrol (or a Crown camera) seeing you break a rule?
func _watch(p: Vector3) -> void:
	if _grace > 0.0 or World.in_smog(p):
		return
	var kmh := _flat_kmh()
	if p.y >= World.CROWN_BOTTOM and kmh > CROWN_LIMIT_KMH:
		_offend("POLICE_SPEEDING_CROWN", Economy.FINE_SPEEDING)
		return
	if _seer.is_empty():
		return
	if fares and fares.call("report_shady"):   # a Shady Client on board (Passengers)
		_offend("POLICE_SHADY", Economy.FINE_SHADY)
		return
	if kmh > LANES_LIMIT_KMH:
		_offend("POLICE_SPEEDING", Economy.FINE_SPEEDING)
	elif float(car.get("damage")) >= DAMAGE_LIMIT and _damage_grace <= 0.0:
		_offend("POLICE_DAMAGE", Economy.FINE_DAMAGE)


## The tutorial's police lesson: a patrol pulls the taxi over for speeding (the stop, then the choice).
func tutorial_stop() -> void:
	_grace = 0.0
	_offend("POLICE_SPEEDING", Economy.FINE_SPEEDING)


## The stop panel is open (the driver is choosing pay / bribe / drive off).
func stopped() -> bool:
	return _stopped


## The loudspeaker cuts off whoever is talking in the cab (owner, 2026-12-20).
func _hush_cab() -> void:
	var talk := fares.get("talk") as RideTalk if fares else null
	if talk:
		talk.cut()


## Adds an offence (and its fine, doubled in the Crown) and raises the heat to at least `level`.
func _offend(reason: String, amount: float, level := 1) -> void:
	var crown := car.global_position.y >= World.CROWN_BOTTOM
	fine += amount * (Economy.FINE_CROWN_MULT if crown else 1.0)
	if not reason in reasons:
		reasons.append(reason)
	print("[police] offence %s, fine now %s, heat %d -> %d" % [reason, Economy.money(fine), heat, maxi(level, heat)])
	_set_heat(maxi(level, heat))
	state.save_game()   # (quitting doesn't shake them off)


func _set_heat(h: int) -> void:
	var was := heat
	heat = clampi(h, 0, 3)
	if heat == was:
		return
	if was == 0:
		_siren_lead = SIREN_LEAD   # the siren comes first; the cruiser gets there no sooner than this
	match heat:
		1:
			_timer = PULL_OVER_TIME
			state.say(tr("MSG_POLICE_PULL_OVER") % [_reason_text(), int(PULL_OVER_TIME)], "warn", "police")
			# the loudspeaker right after the whoop, if they still want you to stop by then
			get_tree().create_timer(1.2, false).timeout.connect(func() -> void:
				if heat == 1 and not _stopped:
					_hush_cab()
					Sfx.voice("cop_pull_over", 0.0, "Megaphone")
					_tell_passenger())
		2:
			_unseen = 0.0
			_chase_time = 0.0
			_bust = 0.0
			_last_seen = car.global_position
			state.say(tr("MSG_POLICE_FLEEING"), "danger", "police")
		3:
			_unseen = 0.0
			state.say(tr("MSG_POLICE_MANHUNT"), "danger", "police")
	_assign_pursuers()
	var c := _nearest_chaser(car.global_position)
	if not c.is_empty():   # a short whoop when they light up
		Sfx.play_at("fs/amb_siren", (c.node as Node3D).global_position, 2.0, 1.1, "World", 500.0, 1.6)


## The passenger's word on it (Fares waits out the loudspeaker).
func _tell_passenger() -> void:
	if fares:
		fares.call("police_lights")


func _reason_text() -> String:
	var parts: Array[String] = []
	for r in reasons:
		parts.append(tr(r))
	return ", ".join(parts)


## Heat 1: stop near the cruiser in time, or it becomes a chase.
func _pull_over(delta: float, p: Vector3) -> void:
	if _waking:
		return
	_timer -= delta
	var c := _nearest_chaser(p)
	if not c.is_empty() and _flat_kmh() < STOP_KMH \
			and (c.node as Node3D).global_position.distance_to(p) < STOP_RANGE:
		_open_stop()
		return
	if _timer <= 0.0:
		_offend("POLICE_EVADING", Economy.FINE_EVADING, 2)


## Heat 2-3: out of sight long enough and you've lost them; too close for too long and you're busted.
func _chase(delta: float, p: Vector3) -> void:
	if not _seer.is_empty():
		_unseen = 0.0
		_last_seen = p
		_chase_time += delta
	else:
		_unseen += delta
	if _unseen >= float(LOSE_TIME[heat]):
		_lose(true)
		return
	if heat == 2 and _chase_time >= MANHUNT_AFTER:
		_set_heat(3)
		state.save_game()
	_count_bust(delta, p)
	if _bust >= float(BUST_TIME[heat]):
		_busted()


## The arrest timer: fills while a chaser is close (twice as fast under 40 km/h), else drains.
func _count_bust(delta: float, p: Vector3) -> void:
	var c := _nearest_chaser(p)
	var close := not c.is_empty() and (c.node as Node3D).global_position.distance_to(p) < BUST_RANGE
	if close and _head_start <= 0.0:
		_bust += delta * (2.0 if _flat_kmh() < 40.0 else 1.0)
	else:
		_bust = maxf(0.0, _bust - delta * 0.7)


## A passenger getting in or out, or their hello in the cab (Fares), is playing.
func _ride_scene() -> bool:
	return cutscenes != null and fares != null and bool(cutscenes.get("busy")) \
		and (str(cutscenes.get("_kind")) == "stairs" or bool(fares.call("in_cab_scene")))


## A chase during a passenger's scene (owner, 2026-12-18): the chasers close in and the arrest timer runs on.
## The escape and manhunt clocks wait. Once it's full, the stairs play out, the cab close-up is dropped,
## and the arrest follows (_physics_process).
func _chase_in_scene(delta: float) -> void:
	_head_start -= delta
	_flash += delta
	var p := car.global_position
	_seer = _find_seer(p)
	if not _seer.is_empty():
		_last_seen = p
	for c in _cruisers:
		if str(c.mode) == "wreck":
			_wreck_move(c, delta, p)
		elif str(c.mode) == "chase":
			var node := c.node as Node3D
			var was := node.global_position
			_chase_move(c, delta, p)
			var d := node.global_position.distance_to(p)
			if d < SCENE_GAP and d < was.distance_to(p):   # clear of the stairs and whoever is on them
				node.global_position = was
				c.vel = Vector3.ZERO
	car.velocity = Vector3.ZERO
	if not _caught:
		_count_bust(delta, p)
		_caught = _bust >= float(BUST_TIME[heat])
	if _caught:
		cutscenes.call("cut_to_end")
	_lights()
	_siren_follow()
	var left := maxf(float(BUST_TIME[heat]) - _bust, 0.0) / 2.0   # (standing still: it fills twice as fast)
	var text := "" if _bust <= 0.05 else "%s %.1f" % [tr("HUD_JAIL_IN" if heat >= 3 else "HUD_BUSTED_IN"), left]
	cutscenes.call("set_alert", "★".repeat(heat) + "   " + text if text != "" else "")


## They lost you: the fine becomes a warrant. `scene`: show them giving up (a cut-in: in the smog or up here).
func _lose(scene := false) -> void:
	lost_them.emit(World.in_smog(car.global_position))
	CareerStats.count(state.stats, "escaped")
	warrant += fine
	var crew: Array[Dictionary] = []
	for c in _cruisers:
		if str(c.mode) == "chase":
			crew.append(c)
	_clear()
	_grace = GRACE
	state.save_game()
	var msg := tr("MSG_POLICE_LOST") % Economy.money(warrant)
	if not scene or not cutscenes or crew.is_empty() or state.over:
		state.say(msg, "good", "police")
		return
	if World.in_smog(car.global_position):
		_scene_smog(crew[0], msg)
	else:
		_scene_lanes(crew, msg)


## Back to heat 0 (fines settled elsewhere); the cruisers go back to patrolling.
func _clear() -> void:
	heat = 0
	_waking = false
	fine = 0.0
	reasons.clear()
	_bust = 0.0
	_caught = false
	_timer = 0.0
	_unseen = 0.0
	_chase_time = 0.0
	_siren_lead = 0.0
	for c in _cruisers:
		if str(c.mode) == "chase":
			_to_patrol(c)


## Caught: the arrest cut-in (a cruiser alongside, doors, winch hook on the frame, towed away while
## they read you your rights), then jail (heat 3) or the impound.
func _busted() -> void:
	print("[police] busted at heat %d" % heat)
	var jail := heat >= 3 and state.rule("firing")   # creative without firing: an impound instead
	var owed := fine + warrant + Economy.IMPOUND_FEE
	var arrester := _nearest_chaser(car.global_position)
	_clear()
	_grace = GRACE
	_verdict = {"owed": owed, "jail": jail}
	CareerStats.count(state.stats, "arrests")
	state.save_game()
	if cutscenes and not arrester.is_empty() and not state.over:
		_scene_arrest(arrester, _sentence)
	else:
		_sentence()


func _sentence() -> void:
	var v := _verdict
	_verdict = {}
	if bool(v.jail):
		state.end_career(tr("END_JAIL_TITLE"), tr("END_JAIL_TEXT"))
	else:
		_impound(float(v.owed))


## Busted (not jail): fines + impound fee, the car at the leasing depot, hours in a holding cell.
func _impound(owed: float) -> void:
	state.charge(owed - Economy.IMPOUND_FEE, "BANK_FINES")
	state.charge(Economy.IMPOUND_FEE, "BANK_IMPOUND")
	warrant = 0.0
	if fares:
		fares.call("abort_ride")
	if needs:
		needs.call("add_rage", Economy.RAGE_BUSTED)
		needs.set("rage", minf(float(needs.get("rage")), 85.0))   # not at 100: that punches the dashboard
	var inside := World.garage_xf(World.LEASE_PAD_Y, -1.0, false)
	car.call("place", inside)
	if fares:
		fares.call("moved")   # (rides near the depot, not near the arrest)
	state.advance_minutes(Economy.BUSTED_HOURS * 60.0)
	state.say(tr("MSG_POLICE_BUSTED") % [Economy.money(owed), Plural.n(Economy.BUSTED_HOURS, "WORD_HOURS"), tr("LEASE_NAME")], "feed", "police")
	state.save_game()
	if state.over:
		return
	# What it all cost, itemised (the same lines are in the phone's Bank), then out of the impound.
	var lines: Array[String] = [
		tr("RECEIPT_FINES") % Economy.money(owed - Economy.IMPOUND_FEE),
		tr("RECEIPT_FEE") % Economy.money(Economy.IMPOUND_FEE),
		tr("RECEIPT_CELL") % Plural.n(Economy.BUSTED_HOURS, "WORD_HOURS"),
		tr("RECEIPT_CAR") % [tr("LEASE_NAME"), World.LEASE_FLOOR],
		tr("RECEIPT_BALANCE") % Economy.money(state.money)]
	if state.money < 0.0:
		lines.append(tr("RECEIPT_NEGATIVE"))
	_show_receipt(lines, func() -> void:
		if cutscenes:   # fades in on the car leaving the impound (the leasing depot)
			cutscenes.call("play_leave_garage", inside, World.garage_xf(World.LEASE_PAD_Y, -1.0, true), true, Callable(), "police"))


func _show_receipt(lines: Array[String], then: Callable) -> void:
	state.paused = true
	car.set("scripted", true)
	car.velocity = Vector3.ZERO
	_receipt_then = then
	_receipt = HudKit.choice_card(tr("RECEIPT_TITLE"), lines, [{"key": "G", "text": tr("RECEIPT_OK")}], HudKit.POLICE_BLUE)
	_panel_layer.add_child(_receipt)
	Sfx.play("k/error_003", -8.0, 0.6)
	if _test or _auto_choose:
		get_tree().create_timer(2.5).timeout.connect(_close_receipt)


func _close_receipt() -> void:
	if not _receipt:
		return
	_receipt.queue_free()
	_receipt = null
	state.paused = false
	car.set("scripted", false)
	var then := _receipt_then
	_receipt_then = Callable()
	then.call()


func _on_crashed(_strength: float) -> void:
	if state.paused or _stopped:
		return
	var p := car.global_position
	for c in _cruisers:
		if str(c.mode) != "off" and (c.node as Node3D).global_position.distance_to(p) < 8.0:
			_offend("POLICE_HIT", Economy.FINE_HIT_COP, 3 if heat >= 2 else 2)
			return


# ---------------------------------------------------------------- sight

## How low a cruiser may fly here: above the smog top over the city (a chaser, `deep`: SMOG_DIVE into
## it), down to the roofs past it (suburbs, beach; a chaser also in the smog bank past the last towers).
func _floor_y(at: Vector3, deep := false) -> float:
	if at.z > World.CITY_EDGE_Z + BANK_CLEAR or (deep and at.z > World.CITY_EDGE_Z - 10.0):
		if deep:   # a chaser comes down between the houses once it's next to the taxi (owner, 2026-12-20:
			# over the roofs at LOW_Y it never got within BUST_RANGE of a taxi in a yard)
			var p := car.global_position
			var low := clampf(p.y, YARD_Y, LOW_Y)
			return lerpf(low, LOW_Y, smoothstep(YARD_NEAR.x, YARD_NEAR.y, Vector2(at.x - p.x, at.z - p.z).length()))
		return LOW_Y   # chasers follow you down into the thin smog bank past the last towers
	return World.SMOG_TOP - SMOG_DIVE if deep else FLOOR_Y


## The nearest active cruiser that has the taxi in sight (no wall between), or {}. In the smog nobody
## sees you, but a chaser right above you tracks your engine heat while you're not deep enough. The thin
## bank past the last towers only shortens their sight (BANK_SIGHT): it's no hideout.
func _find_seer(p: Vector3) -> Dictionary:
	var reach := (SIGHT_SUBURB if _out_there(p) else SIGHT) if heat == 0 else (SIGHT_OPEN if p.z > EDGE_Z else SIGHT_CHASE)
	if World.in_smog(p) and p.z > World.CITY_EDGE_Z and heat >= 2:
		# The bank past the last towers is thin: a chaser close enough still makes you out in it.
		reach = lerpf(BANK_SIGHT.y, BANK_SIGHT.x, clampf(World.smog_amount(p.z), 0.0, 1.0))
	elif World.in_smog(p):
		if heat < 2 or p.y < World.SMOG_TOP - THERMAL_DEPTH:
			return {}
		for c in _cruisers:
			var cp := (c.node as Node3D).global_position
			if str(c.mode) == "chase" and Vector2(cp.x - p.x, cp.z - p.z).length() < THERMAL_RANGE:
				return c
		return {}
	var near: Array = []
	for c in _cruisers:
		if str(c.mode) == "off":
			continue
		var d := (c.node as Node3D).global_position.distance_to(p)
		if d < reach:
			near.append([d, c])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var space := get_world_3d().direct_space_state
	for i in mini(near.size(), 3):
		var c: Dictionary = near[i][1]
		var q := PhysicsRayQueryParameters3D.create((c.node as Node3D).global_position, p, World.LAYER_WORLD,
			[car.get_rid()])   # the taxi's own body is on the world layer too
		if space.intersect_ray(q).is_empty():
			return c
	return {}


func _nearest_chaser(p: Vector3) -> Dictionary:
	var best: Dictionary = {}
	var best_d := INF
	for c in _cruisers:
		if str(c.mode) != "chase":
			continue
		var d := (c.node as Node3D).global_position.distance_to(p)
		if d < best_d:
			best_d = d
			best = c
	return best


# ---------------------------------------------------------------- cruisers

## Enough cruisers after you for this heat: the nearest patrols first, then new ones from behind.
func _assign_pursuers() -> void:
	var p := car.global_position
	var want: int = PURSUERS[heat]
	var have := 0
	for c in _cruisers:
		if str(c.mode) == "chase":
			have += 1
	while have < want:
		var best: Dictionary = {}
		var best_d := INF
		for c in _cruisers:
			if str(c.mode) == "patrol":
				var d := (c.node as Node3D).global_position.distance_to(p)
				if d < best_d:
					best_d = d
					best = c
		if best.is_empty() or best_d > 450.0:
			for c in _cruisers:
				if str(c.mode) == "off":
					best = c
					_spawn_behind(c, p)
					break
		if best.is_empty():
			return
		best.mode = "chase"
		best.vel = (best.dir as Vector3) * float(best.speed)
		have += 1


## A cruiser coming up the street behind the taxi, ~300 m back, at least at the smog top.
func _spawn_behind(c: Dictionary, p: Vector3) -> void:
	var back := car.global_transform.basis.z
	back.y = 0.0
	back = back.normalized() if back.length() > 0.1 else Vector3.BACK
	var pos := p + back * 300.0
	if absf(back.x) > absf(back.z):
		pos.z = World.street_centre(p.z)
	else:
		pos.x = World.street_centre(p.x)
	pos.y = clampf(p.y, _floor_y(pos), TOP_Y)
	_show(c, pos, -back)


func _show(c: Dictionary, pos: Vector3, dir: Vector3) -> void:
	var node: AnimatableBody3D = c.node
	node.visible = true
	node.global_position = pos
	node.look_at(pos + dir, Vector3.UP)
	c.dir = dir
	c.vel = Vector3.ZERO


func _hide(c: Dictionary) -> void:
	c.mode = "off"
	var node: AnimatableBody3D = c.node
	node.visible = false
	node.global_position = Vector3(0.0, -3000.0, 0.0)


func _to_patrol(c: Dictionary) -> void:
	# Flies on along its street, away from the taxi (not through it).
	var away := (c.node as Node3D).global_position - car.global_position
	var dir := Vector3(1.0 if away.x >= 0.0 else -1.0, 0, 0) if absf(away.x) > absf(away.z) \
		else Vector3(0, 0, 1.0 if away.z >= 0.0 else -1.0)
	(c.node as Node3D).look_at((c.node as Node3D).global_position + dir, Vector3.UP)
	c.mode = "patrol"
	c.dir = dir
	c.speed = _rng.randf_range(PATROL_SPEED.x, PATROL_SPEED.y)


## Patrols around the player: a few in the Lanes, more in the Crown, two low over the suburbs. A patrol
## belongs to the side of the city's edge the taxi is on (_out_there); crossing it swaps them.
func _keep_patrols(p: Vector3) -> void:
	var want := PATROLS_CROWN if p.y >= World.CROWN_BOTTOM - 100.0 else PATROLS
	if _out_there(p):
		want = PATROLS_SUBURB
	var have := 0
	for c in _cruisers:
		if str(c.mode) == "patrol":
			have += 1
	for c in _cruisers:
		if have >= want:
			break
		if str(c.mode) == "off":
			_spawn_patrol(c, p, _first)
			have += 1
	_first = false


func _spawn_patrol(c: Dictionary, p: Vector3, anywhere: bool) -> void:
	var east_west := _rng.randf() < 0.5
	var dir_sign := 1.0 if _rng.randf() < 0.5 else -1.0
	var dir := Vector3(dir_sign, 0, 0) if east_west else Vector3(0, 0, dir_sign)
	var right := Vector3(-dir.z, 0, dir.x)
	var lane := _rng.randf_range(3.0, 8.0)
	var cross := World.street_centre(p.z if east_west else p.x) + _rng.randi_range(-3, 3) * World.BLOCK
	var lateral := cross + lane * (right.z if east_west else right.x)
	var along_p := p.x if east_west else p.z
	var along := along_p - dir_sign * PATROL_RADIUS * _rng.randf_range(0.4, 0.9)
	if anywhere:
		along = along_p + _rng.randf_range(250.0, PATROL_RADIUS * 0.9) * (1.0 if _rng.randf() < 0.5 else -1.0)
	var y := clampf(p.y + _rng.randf_range(-120.0, 120.0), maxf(FLOOR_Y, World.TRAFFIC_MIN), TOP_Y)
	if _out_there(p):
		y = clampf(p.y + _rng.randf_range(-40.0, 60.0), SUBURB_PATROL_Y.x, SUBURB_PATROL_Y.y)
	var pos := Vector3(along, y, lateral) if east_west else Vector3(lateral, y, along)
	if _out_there(pos) != _out_there(p) or pos.z > World.STORM_Z - 150.0:
		return
	c.mode = "patrol"
	c.lane = lane
	c.speed = _rng.randf_range(PATROL_SPEED.x, PATROL_SPEED.y)
	_show(c, pos, dir)


func _patrol_move(c: Dictionary, delta: float, p: Vector3) -> void:
	var node: AnimatableBody3D = c.node
	var dir: Vector3 = c.dir
	var pos := node.global_position
	var along_x := absf(dir.x) > 0.5
	var before := pos.x if along_x else pos.z
	pos += dir * float(c.speed) * delta
	node.global_position = pos
	var after := pos.x if along_x else pos.z
	var crossing := World.street_centre(after)
	if (before - crossing) * (after - crossing) <= 0.0 and _rng.randf() < 0.3:
		var nd := Vector3(-dir.z, 0, dir.x) if _rng.randf() < 0.5 else Vector3(dir.z, 0, -dir.x)
		var r := Vector3(-nd.z, 0, nd.x)
		if absf(nd.x) > 0.5:
			pos.z = World.street_centre(pos.z) + r.z * float(c.lane)
			pos.x = crossing
		else:
			pos.x = World.street_centre(pos.x) + r.x * float(c.lane)
			pos.z = crossing
		node.global_position = pos
		node.look_at(pos + nd, Vector3.UP)
		c.dir = nd
	pos = _keep_apart(c, pos, delta)
	node.global_position = pos
	var off := pos - p
	if Vector2(off.x, off.z).length() > PATROL_RADIUS * 1.15 or absf(off.y) > 320.0 			or _out_there(pos) != _out_there(p) or pos.z > World.STORM_Z - 150.0:
		_hide(c)   # _keep_patrols brings a fresh one in


## Past the city's south edge (suburbs, beach, sea): low patrols there, the Lanes ones stay over the city.
func _out_there(at: Vector3) -> bool:
	return at.z > EDGE_Z


## A chasing cruiser: along the street grid to just behind the taxi (heat 1) or onto its tail.
func _chase_move(c: Dictionary, delta: float, p: Vector3) -> void:
	var node: AnimatableBody3D = c.node
	var pos := node.global_position
	var goal: Vector3
	if heat <= 1:   # pulls up 12 m off the taxi on the side it comes from (never through it)
		var side := pos - p
		side.y = 0.0
		if side.length() < 0.1:
			side = car.global_transform.basis.z
		goal = p + side.normalized() * 12.0 + Vector3.UP
	elif _seer.is_empty():
		goal = _last_seen   # search where they saw you last
	else:
		goal = p + formation_slot(c)
		if p.y < LOW_Y and _out_there(p) and not _clear_line(p, goal):   # a house is in the way: right above the taxi
			goal = p + Vector3.UP * (6.0 + 5.0 * _chase_rank(c))
		# Keep the slot inside the taxi's street, or the grid route sends it round the block.
		var sx := World.street_centre(p.x)
		var sz := World.street_centre(p.z)
		if absf(p.x - sx) < LANE:
			goal.x = clampf(goal.x, sx - LANE + 1.0, sx + LANE - 1.0)
		if absf(p.z - sz) < LANE:
			goal.z = clampf(goal.z, sz - LANE + 1.0, sz + LANE - 1.0)
	goal.y = clampf(goal.y, _floor_y(goal, true), TOP_Y)
	if float(c.get("pull_up", 0.0)) > 0.0:   # getting over an obstacle in the smog first
		c.pull_up = float(c.pull_up) - delta
		node.global_position = _keep_apart(c, pos + Vector3.UP * PULL_UP * delta, delta)
		return
	var aim := _route(pos, goal)
	var to := aim - pos
	var top: float = CHASE_SPEED[maxi(heat, 1)]
	if World.in_smog(pos):   # slower in the smog (less so in the thin bank past the last towers)
		var thick := clampf(World.smog_amount(pos.z), 0.0, 1.0) if pos.z > World.CITY_EDGE_Z else 1.0
		top = lerpf(top, minf(top, SMOG_SPEED), thick * thick)
	var want_speed := minf(top, pos.distance_to(goal) * 1.2 + car.velocity.length())
	if heat <= 1 and _siren_lead > 0.0:   # heard before seen: spread the approach over the siren lead
		want_speed = minf(want_speed, pos.distance_to(goal) / maxf(_siren_lead, 0.2) + car.velocity.length())
	if _head_start > 0.0:   # still getting going after you drove off from the stop: they fall behind
		want_speed = minf(want_speed, car.velocity.length() * 0.6)
	var spd := move_toward((c.vel as Vector3).length(), want_speed, ACCEL * delta)
	if to.length() < 0.05:
		c.vel = Vector3.ZERO
		return
	var step := minf(spd * delta, to.length())   # snappy grid corners: never overshoot the crossing
	c.vel = to.normalized() * spd
	var nxt := pos + to.normalized() * step
	if World.in_smog(pos) and _smog_obstacle(c, pos, to.normalized(), step):
		return   # crashed, or pulling up
	var fl := _floor_y(nxt, true)
	if nxt.y < fl:   # never into the smog: skim its top, or climb out of the suburbs before heading in
		nxt = Vector3(nxt.x, fl, nxt.z) if pos.y >= fl - 0.5 else Vector3(pos.x, minf(pos.y + spd * delta, fl), pos.z)
	pos = nxt
	node.global_position = _keep_apart(c, pos, delta)
	var flat := Vector3(to.x, 0.0, to.z)
	if flat.length() > 0.5:
		var yaw := atan2(-flat.x, -flat.z)
		node.rotation.y = lerp_angle(node.rotation.y, yaw, 1.0 - exp(-10.0 * delta))
	elif heat <= 1:   # parked behind the taxi: face it
		node.rotation.y = lerp_angle(node.rotation.y, car.rotation.y, 1.0 - exp(-4.0 * delta))


## Which of the chasers this one is (0 = the first).
func _chase_rank(c: Dictionary) -> int:
	var k := 0
	for o in _cruisers:
		if o == c:
			break
		if str(o.mode) == "chase":
			k += 1
	return k


## Chasers that have you in sight fly in a box behind the taxi: the 1st and 2nd at the upper corners
## close behind (inside BUST_RANGE: they're the ones that bust you), the 3rd and 4th at the lower
## corners further back. Offset from the taxi, along its flight direction.
func formation_slot(c: Dictionary) -> Vector3:
	var k := _chase_rank(c)
	var head := Vector3(car.velocity.x, 0.0, car.velocity.z)
	if head.length() < 5.0:
		head = -car.global_transform.basis.z
		head.y = 0.0
	head = head.normalized() if head.length() > 0.1 else Vector3.FORWARD
	var right := Vector3(-head.z, 0.0, head.x)
	var slot: Vector3 = FORMATION[k % FORMATION.size()]   # x right, y up, z back
	return right * slot.x + Vector3.UP * slot.y - head * slot.z


## In the smog a chaser sees SMOG_LOOK metres ahead. Something solid in the way: once per obstacle it
## either pulls up over it in time (SMOG_DODGE) or hits it. True when it stops this frame for that.
func _smog_obstacle(c: Dictionary, pos: Vector3, dir: Vector3, step: float) -> bool:
	var q := PhysicsRayQueryParameters3D.create(pos, pos + dir * (step + SMOG_LOOK), World.LAYER_WORLD,
		[car.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return false
	var id := int(hit.collider_id)
	if int(c.get("dodged", 0)) == id:   # already decided to climb over this one
		c.pull_up = 0.3
		return true
	if _rng.randf() < SMOG_DODGE:
		c.dodged = id
		c.pull_up = 0.6
		return true
	_cruiser_crash(c, hit.position)
	return true


## A chaser hits something in the smog: sparks, a crunch, its lights die and it falls burning. It's out
## of the chase (no replacement comes for it).
func _cruiser_crash(c: Dictionary, at: Vector3) -> void:
	c.mode = "wreck"
	c.wreck_t = 0.0
	c.fall = (c.vel as Vector3) * -0.15 + Vector3(0.0, _rng.randf_range(0.5, 2.0), 0.0)   # bounces back off it
	c.spin = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.4, 0.4), _rng.randf_range(-1, 1)).normalized()
	c.spin_rate = _rng.randf_range(1.2, 2.8)
	_light_bar(c, false)
	if traffic:
		traffic.call("_sparks", at)
		c.smoke = traffic.call("_smoke", c.node, Vector3(2.2, 1.4, 4.8))
	Sfx.play_at("fs/impact_hard", at, 6.0, _rng.randf_range(0.8, 0.95), "World", 500.0)
	state.say(tr("MSG_POLICE_CRASHED"), "good")
	print("[police] a cruiser crashed in the smog at floor %d" % World.floor_at(at.y))


func _wreck_move(c: Dictionary, delta: float, p: Vector3) -> void:
	var node: AnimatableBody3D = c.node
	c.wreck_t = float(c.wreck_t) + delta
	var fall: Vector3 = c.fall
	fall.y -= 9.0 * delta
	fall.x = move_toward(fall.x, 0.0, 3.0 * delta)
	fall.z = move_toward(fall.z, 0.0, 3.0 * delta)
	c.fall = fall
	node.global_position += fall * delta
	node.rotate(c.spin, float(c.spin_rate) * delta)
	if float(c.wreck_t) > WRECK_TIME or node.global_position.distance_to(p) > PATROL_RADIUS:
		if c.get("smoke") is Node:
			(c.smoke as Node).queue_free()
		c.smoke = null
		c.dodged = 0
		c.pull_up = 0.0
		node.rotation = Vector3.ZERO
		_hide(c)


## Cruisers are solid: they never fly through each other or the taxi. `pos` is pushed out of other
## cruisers (both give way) and out of the taxi; one running into the taxi shoves it (a bump with
## sparks: their fault, so it isn't "ramming a patrol car"). Bodies as capsules along their headings.
func _keep_apart(c: Dictionary, pos: Vector3, delta: float) -> Vector3:
	var node := c.node as Node3D
	var fwd := -node.global_transform.basis.z
	for o in _cruisers:
		if o == c or str(o.mode) == "off" or str(o.mode) == "wreck":
			continue
		var op := (o.node as Node3D).global_position
		var d := pos - op
		var need := _reach(fwd, d) + _reach(-(o.node as Node3D).global_transform.basis.z, d)
		var dist := d.length()
		if dist < need:
			var n := d / dist if dist > 0.01 else Vector3(-fwd.z, 0.0, fwd.x)
			pos += n * (need - dist) * minf(1.0, 12.0 * delta)
	var tp := car.global_position
	var dt := pos - tp
	var need_t := _reach(fwd, dt) + _reach(-car.global_transform.basis.z, dt)
	var dist_t := dt.length()
	if dist_t < need_t:
		var n := dt / dist_t if dist_t > 0.01 else Vector3.UP
		pos = tp + n * need_t
		var closing := ((c.vel as Vector3) - car.velocity).dot(-n)   # cruiser speed into the taxi
		if closing > 3.0 and Time.get_ticks_msec() - _bump_msec > 400:
			_bump_msec = Time.get_ticks_msec()
			car.velocity -= n * closing * 0.7
			var fx: Node = car.get("fx")
			if fx:
				fx.call("contact", tp + n * need_t * 0.5, n, -n * closing, clampf(closing / 40.0, 0.1, 0.5), false)
			Sfx.play_at("fs/impact_light", tp, 0.0, _rng.randf_range(0.9, 1.1), "World", 120.0)
			c.vel = (c.vel as Vector3) * 0.3
	return pos


## How far a car's body reaches from its centre towards `d` (a 2.3 x 4.6 m body: 1.25 sideways .. 2.4 ahead).
static func _reach(fwd: Vector3, d: Vector3) -> float:
	var along := absf(fwd.normalized().dot(d.normalized())) if d.length() > 0.01 else 0.0
	return lerpf(1.25, 2.4, along * along)


## Next point on the way to `goal` along the street grid: straight at it when in the same street,
## else along this street to the crossing nearest the goal, then along the cross street.
func _route(pos: Vector3, goal: Vector3) -> Vector3:
	var sx := World.street_centre(pos.x)
	var sz := World.street_centre(pos.z)
	var gx := World.street_centre(goal.x)
	var gz := World.street_centre(goal.z)
	var in_ns := absf(pos.x - sx) < LANE   # in a north-south street
	var in_ew := absf(pos.z - sz) < LANE
	var g_ns := absf(goal.x - gx) < LANE
	var g_ew := absf(goal.z - gz) < LANE
	if (in_ns and g_ns and absf(sx - gx) < 1.0) or (in_ew and g_ew and absf(sz - gz) < 1.0) \
			or (not in_ns and not in_ew):
		return goal
	if not g_ns and not g_ew:
		# The goal is over a block (a taxi on a roof stop): straight at it once nothing is in the way,
		# else along this street until abreast of it. (Heading for the street nearest to it flipped
		# between two streets when it sat mid-block: the cruisers circled the tower for ever.)
		if _clear_line(pos, goal):
			return goal
		var abreast: Vector3
		if in_ns and in_ew:
			abreast = Vector3(goal.x, goal.y, sz) if absf(goal.x - pos.x) > absf(goal.z - pos.z) \
				else Vector3(sx, goal.y, goal.z)
		else:
			abreast = Vector3(goal.x, goal.y, sz) if in_ew else Vector3(sx, goal.y, goal.z)
		if Vector2(goal.x - pos.x, goal.z - pos.z).length() < World.BLOCK * 0.75:
			return goal   # next to it, still something in between: squeeze in anyway (never back off)
		return abreast
	if in_ns and in_ew:   # at a crossing: the longer leg first
		if absf(goal.x - pos.x) > absf(goal.z - pos.z):
			return Vector3(gx, goal.y, sz)
		return Vector3(sx, goal.y, gz)
	if in_ew:
		return Vector3(gx, goal.y, sz)
	return Vector3(sx, goal.y, gz)


## Nothing solid (towers, obstacles; not the taxi) on the straight line between two points.
func _clear_line(a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, World.LAYER_WORLD, [car.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Light bars flash red / blue on the chasing cruisers.
func _lights() -> void:
	for c in _cruisers:
		_light_bar(c, str(c.mode) == "chase")


func _light_bar(c: Dictionary, on: bool) -> void:
	var red_on := fmod(_flash * 3.0, 1.0) < 0.5
	var bars: Array = c.bars
	var lamp: OmniLight3D = c.light
	if on:
		(bars[0] as MeshInstance3D).material_override = _mats.red_on if red_on else _mats.red_off
		(bars[1] as MeshInstance3D).material_override = _mats.blue_off if red_on else _mats.blue_on
		lamp.light_color = Color(1.0, 0.1, 0.1) if red_on else Color(0.15, 0.3, 1.0)
		lamp.light_energy = 5.0
	else:
		(bars[0] as MeshInstance3D).material_override = _mats.red_off
		(bars[1] as MeshInstance3D).material_override = _mats.blue_off
		lamp.light_energy = 0.0


func _siren_follow() -> void:
	var c := _nearest_chaser(car.global_position)
	# Heat 1: the siren while the cruiser is on its way (it goes quiet once pulled up behind you).
	var coming := heat == 1 and not c.is_empty() and (_siren_lead > 0.0
		or (c.node as Node3D).global_position.distance_to(car.global_position) > STOP_RANGE * 2.0)
	if (heat < 2 and not coming) or c.is_empty():
		if _siren.playing:
			_siren.stop()
		return
	_siren.global_position = (c.node as Node3D).global_position
	if not _siren.playing:
		_siren.play()


func _make_materials() -> void:
	for spec in [["red", Color(1.0, 0.08, 0.08)], ["blue", Color(0.15, 0.3, 1.0)]]:
		var on := StandardMaterial3D.new()
		on.albedo_color = spec[1]
		on.emission_enabled = true
		on.emission = spec[1]
		on.emission_energy_multiplier = 8.0
		var off := StandardMaterial3D.new()
		off.albedo_color = (spec[1] as Color).darkened(0.6)
		_mats[str(spec[0]) + "_on"] = on
		_mats[str(spec[0]) + "_off"] = off
	_mats.body = Models.paint(Color(0.1, 0.12, 0.2)) if Models.ENABLED else StandardMaterial3D.new()


func _make_cruiser() -> Dictionary:
	var size := Vector3(2.3, 1.2, 4.6)
	var node := AnimatableBody3D.new()
	node.sync_to_physics = false
	node.collision_layer = World.LAYER_TRAFFIC
	node.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	node.add_child(col)
	var model: Node3D
	if Models.ENABLED:
		model = Models.car("sports", size, _mats.body, false)
	else:
		var mesh := BoxMesh.new()
		mesh.size = size
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = _mats.body
		model = mi
	node.add_child(model)
	var bars: Array = []
	for x in [-0.32, 0.32]:   # light bar on the roof: red left, blue right
		var bm := BoxMesh.new()
		bm.size = Vector3(0.56, 0.14, 0.3)
		var bar := MeshInstance3D.new()
		bar.mesh = bm
		bar.position = Vector3(x, size.y / 2.0 + 0.08, 0.2)
		node.add_child(bar)
		bars.append(bar)
	# "SKY | PATROL" reads left to right on both sides, flat on the paint: on the left (-X) SKY on the
	# front door, PATROL on the rear; on the right (+X) SKY on the rear door, PATROL on the front. The
	# front-door word swings with the door once that's cut (_cruiser_doors). Sized so either word fits
	# either door.
	var signs := {}
	var front_z := DOOR_CENTRE_Z - 0.06
	var px := minf(_sign_px("SIGN_POLICE_1", 0.72), _sign_px("SIGN_POLICE_2", 0.72))
	for side: float in [-1.0, 1.0]:
		var parts: Array = [["SIGN_POLICE_1", front_z], ["SIGN_POLICE_2", 0.72]] if side < 0.0 \
			else [["SIGN_POLICE_2", front_z], ["SIGN_POLICE_1", 0.72]]
		for part: Array in parts:
			var z: float = part[1]
			var l := Label3D.new()
			l.text = part[0]
			l.font_size = 64
			l.pixel_size = px
			l.modulate = Color(0.85, 0.9, 1.0)
			l.outline_size = 0
			l.position = Vector3(side * (_side_x(model, z, SIGN_Y) + 0.012), SIGN_Y, z)
			l.rotation.y = side * PI / 2.0
			l.double_sided = false
			node.add_child(l)
			if z == front_z:
				signs[side] = l   # the front-door word: it swings open with the door
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, size.y / 2.0 + 0.6, 0.2)
	lamp.omni_range = 22.0
	lamp.light_energy = 0.0
	node.add_child(lamp)
	add_child(node)
	var c := {"node": node, "model": model, "signs": signs, "bars": bars, "light": lamp, "mode": "off", "dir": Vector3.FORWARD,
		"speed": 30.0, "lane": 5.0, "vel": Vector3.ZERO}
	_hide(c)
	return c


# ---------------------------------------------------------------- caught napping

## A patrol finds the taxi hanging in the air while the driver naps: it pulls up alongside, lights on, and
## the stop opens at once (FINE_NAP). False in the smog, past the city's edge (too few patrols out
## there to find you) or during a chase.
## They are there while the screen is still dark; the stop itself opens with nap_stop().
func nap_found() -> bool:
	var p := car.global_position
	if heat > 0 or World.in_smog(p) or p.z > EDGE_Z or not state.rule("police"):
		return false
	var pick: Dictionary = {}
	for c in _cruisers:
		if str(c.mode) == "off":
			pick = c
			break
	if pick.is_empty():
		pick = _cruisers[0]
	var b := car.global_transform.basis
	var spot := p + b.x * 10.0
	var space := get_world_3d().direct_space_state
	for side: Vector3 in [b.x, -b.x, b.z, -b.z]:   # beside the taxi, on a side with no wall
		var cand := p + Vector3(side.x, 0.0, side.z).normalized() * 10.0
		var q := PhysicsRayQueryParameters3D.create(p, cand, World.LAYER_WORLD, [car.get_rid()])
		if space.intersect_ray(q).is_empty():
			spot = cand
			break
	spot.y = maxf(spot.y, FLOOR_Y)
	var fwd := -b.z
	fwd.y = 0.0
	_show(pick, spot, fwd.normalized() if fwd.length() > 0.1 else Vector3.FORWARD)
	pick.mode = "chase"
	fine = Economy.FINE_NAP * (Economy.FINE_CROWN_MULT if p.y >= World.CROWN_BOTTOM else 1.0)
	reasons.assign(["POLICE_NAP"])
	heat = 1
	_timer = PULL_OVER_TIME
	_lights()
	state.say(tr("MSG_NAP_POLICE"), "warn")
	_hush_cab()
	Sfx.voice("cop_nap_f" if Models.is_female(Career.look) else "cop_nap_m", 0.0, "Megaphone")   # "Sir! Hey, sir!..."
	print("[police] caught napping, fine %s" % Economy.money(fine))
	_waking = true
	return true


## The driver has come round (Needs): the stop opens.
func nap_stop() -> void:
	_waking = false
	if heat == 1 and not _stopped:
		_open_stop()


# ---------------------------------------------------------------- "we lost them" cut-ins

const SMOG_SCENE := 14.0
const CAB_LAYER := 1 << 11   # render layer 12: the smog cut-in's cab interior (the searchlight skips it)
const LANES_SCENE := 10.0
const RIGHTS_FROM := 8.6       # s into the arrest: the rights start as the tow sets off
const RIGHTS_EACH := 4.0       # s per rights caption (3 of them)
const TAXI_HALF_LENGTH := 2.4        # the taxi body is 2.4 x 1.4 x 4.8 (car.gd)
## The Skyfare taxi (CAR_SCRIPT.SKYFARE_TAXI): its nose reaches 3.01 m ahead of the body's origin; the bumper
## hook goes on its front corner (x 0.75, measured: z -2.83 there).
const CAR_SCRIPT := preload("res://scripts/car.gd")
const SKYFARE_NOSE := 3.01
const SKYFARE_BUMPER := Vector3(0.75, -0.3, -2.85)
const ARREST_AHEAD := 0.8            # the cruiser's front door lines up this far ahead of the taxi's nose
const DOOR_CENTRE_Z := -0.28         # the cruiser's front door centre (its local z)
const ARREST_SIDE := 2.45            # centre to centre, side by side: a hand's breadth between them
const SCREEN_AT := Vector3(-0.04, 0.24, -0.66)   # smog cab: the patrol monitor (cruiser space)
const SCREEN_TURN := Vector3(-0.25, -0.45, 0.0)   # tipped up a little, turned to the driver
const CAB_FROM := 6.0                # smog cut-in: the cab shot starts ...
const TAPS := [6.75, 7.05]           # ... the driver taps the monitor twice ...
const SAY_AT := 7.45                 # ... then says his line
## The front door's cut (TaxiDoors.build_outline): the whole side window leans in with the glass above the
## belt line ("lean"), so all of it and its frame swing out with the door; thin trim strips stay on the body.
const CRUISER_DOOR := {"z_front": -0.85, "z_back": 0.28, "y_bottom": -0.46, "y_top": 0.535, "x_min": 0.7,
	"hinge_x": 1.1, "open_angle": 1.15, "slope": [-0.2, 0.535, -0.9, 0.16], "glass": true, "sliver": 0.04,
	"lean": [0.15, 0.55]}
const CRUISER_DOOR_DEPTH := 0.08       # the door's thickness (its inner panel stays clear of the cab lining)
const SIGN_Y := -0.06                # height of the SKY / PATROL lettering on the doors
const OFFICER_LEAN := 0.75            # rad: the officer's torso out of the door (left)
const OFFICER_SCALE := 0.76          # seated in the low cruiser cab
const OFFICER_BACK := 0.15           # the arrest cab's seat this far back: bowed in the low cab, his cap went through
                                     # the windshield (owner, 2026-12-21)
const CABLE_OUT := 9.0               # winch cable paid out before the taxi gets dragged
const TOW_LANE_HALF := 14.0          # metres from a street's middle line still counted as in that street (towers <= 23 m half width)
const SMOG_CREEP := 4.0              # m/s: the cruiser feeling its way through the smog
const CAP_Y := 0.25                 # officer's cap: this far above the head bone, along the head


## In the smog: one cruiser creeps down the next street over, its roof searchlight sweeping a quarter
## circle from right to left; inside, the driver gives up; then lights off and it lifts out of the smog.
func _scene_smog(lead: Dictionary, msg: String) -> void:
	var p := car.global_position
	var ew := absf(p.z - World.street_centre(p.z)) <= absf(p.x - World.street_centre(p.x))
	var s := 1.0 if _rng.randf() < 0.5 else -1.0
	var dir := Vector3(s, 0.0, 0.0) if ew else Vector3(0.0, 0.0, s)
	var over := World.BLOCK * (1.0 if _rng.randf() < 0.5 else -1.0)   # the next street over
	var y := clampf(p.y, 60.0, World.SMOG_TOP - 25.0)
	var start := Vector3(p.x - s * 14.0, y, World.street_centre(p.z) + over) if ew \
		else Vector3(World.street_centre(p.x) + over, y, p.z - s * 14.0)
	var side := Vector3(-dir.z, 0.0, dir.x)   # the cruiser's right
	lead.mode = "scene"
	_show(lead, start, dir)
	var node: AnimatableBody3D = lead.node
	var rig := _searchlight()
	node.add_child(rig)
	rig.position = Vector3(0.0, 0.76, -0.25)   # on the roof, just ahead of the light bar
	var cab := _cab_interior(node)
	cab.visible = false
	# The roof searchlight must not light the cab from inside (lights pass through walls here): the
	# cab and the crew sit on their own render layer, which the lamp leaves out.
	for v: Node in cab.find_children("*", "VisualInstance3D", true, false):
		(v as VisualInstance3D).layers = CAB_LAYER
	var cam := _scene_camera()
	var cam_a := _clear_spot(start, start + dir * 24.0 + side * 5.0 + Vector3.UP * 1.5)
	var at_c := start + dir * SMOG_CREEP * 10.0
	var cam_c := _clear_spot(at_c, at_c + dir * 4.0 - side * 12.0 + Vector3.DOWN * 3.0)
	var st := {"voice": false, "off": false}
	var taps := {}
	_scene_t = 0.0
	_siren_hold = true
	_siren.global_position = start
	if not _siren.playing:
		_siren.play()
	var say_end := _say_until("cop_smog", SAY_AT, 10.0)
	var frame := func(t: float) -> void:
		_flash += maxf(0.0, t - _scene_t)
		_scene_t = t
		var pos := start + dir * SMOG_CREEP * minf(t, 10.0)
		if t > 10.0:
			pos += dir * 3.0 * (t - 10.0)
		if t > 10.5:
			pos.y += 3.0 * pow(t - 10.5, 2.0)   # lifts off, faster and faster
		node.global_position = pos
		_siren.global_position = pos
		var lit := t < 10.0
		_light_bar(lead, lit)
		rig.visible = lit
		(rig.get_child(0) as Node3D).rotation.y = lerpf(-PI / 4.0, PI / 4.0, smoothstep(0.3, 9.5, t))
		if not lit and not bool(st.off):
			st.off = true
			_siren_hold = false
			_siren.stop()
			Sfx.play_at("k/tick_002", pos, 0.0, 0.6, "World", 60.0)
		var in_cab := t >= CAB_FROM and t < 10.0
		cab.visible = in_cab
		get_tree().set_group("atmosphere", "cab_shot", in_cab)   # no smoke in the cab by the city's edge
		(rig.get_child(0).get_node("Housing") as Node3D).visible = not in_cab   # it'd sit inside the cab
		(lead.model as Node3D).visible = not in_cab
		for bar: Node3D in lead.bars:
			bar.visible = not in_cab
		var talking := t >= SAY_AT and t < say_end
		cutscenes.call("set_caption", tr("CUT_COP_SMOG") if talking else "")
		if talking and not bool(st.voice):
			st.voice = true
			Sfx.voice("cop_smog", -1.5)   # owner: 10 % quieter
		if in_cab:
			_cab_frame(cab, t, SAY_AT, taps)
			cam.global_position = node.to_global(Vector3(0.0, 0.72, 1.0))
			cam.look_at(node.to_global(Vector3(0.0, 0.4, -4.0)), Vector3.UP)
		elif t < CAB_FROM:
			cam.global_position = cam_a
			cam.look_at(pos + Vector3.UP * 0.3, Vector3.UP)
		else:
			cam.global_position = cam_c
			cam.look_at(pos, Vector3.UP)
		cutscenes.call("set_fade", clampf((t - 13.2) / 0.8, 0.0, 1.0))
	var done := func() -> void:
		cutscenes.call("set_fade", 0.0)
		get_tree().set_group("atmosphere", "cab_shot", false)
		rig.queue_free()
		cab.queue_free()
		cam.queue_free()
		(lead.model as Node3D).visible = true
		for bar: Node3D in lead.bars:
			bar.visible = true
		_siren_hold = false
		_siren.stop()
		_hide(lead)
		state.say(msg, "good", "police")
	cutscenes.call("play_custom", SMOG_SCENE, cam, frame, done, "police")


## Up in the Lanes / the Crown: the chasers coast to a stop, one says it's over, lights off, and each
## turns and flies off its own way.
func _scene_lanes(crew: Array[Dictionary], msg: String) -> void:
	var p := car.global_position
	crew.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return (a.node as Node3D).global_position.distance_to(p) < (b.node as Node3D).global_position.distance_to(p))
	var lead: Dictionary = crew[0]
	var lead_pos := (lead.node as Node3D).global_position
	var group: Array[Dictionary] = []
	for c in crew:
		if group.size() < 4 and (c.node as Node3D).global_position.distance_to(lead_pos) < 160.0:
			group.append(c)
			c.mode = "scene"
	var head := _snap(-(lead.node as Node3D).global_transform.basis.z)
	var ways: Array[Vector3] = [-head, Vector3(-head.z, 0.0, head.x), Vector3(head.z, 0.0, -head.x), head]
	var yaw0: Array[float] = []
	var vels: Array[Vector3] = []
	var centre := Vector3.ZERO
	for c in group:
		var n := c.node as Node3D
		yaw0.append(n.rotation.y)
		vels.append(c.vel as Vector3)
		centre += n.global_position + (c.vel as Vector3) / 2.2   # where it coasts to a stop
	centre /= float(group.size())
	var lead_stop := lead_pos + (lead.vel as Vector3) / 2.2
	var side := Vector3(-head.z, 0.0, head.x)
	var cam_pos := _clear_spot(lead_stop, lead_stop + head * 18.0 + side * 8.0 + Vector3.UP * 3.0)
	var cam := _scene_camera()
	var st := {"voice": false, "off": false}
	_scene_t = 0.0
	_siren_hold = true
	if not _siren.playing:
		_siren.play()
	var say_end := _say_until("cop_lost", 1.4, 5.0)
	var frame := func(t: float) -> void:
		var dt := maxf(0.0, t - _scene_t)
		_scene_t = t
		_flash += dt
		for i in group.size():
			var n := group[i].node as Node3D
			if t < 5.4:
				vels[i] *= exp(-2.2 * dt)
				n.global_position += vels[i] * dt
			else:
				var d := ways[i]
				n.rotation.y = lerp_angle(yaw0[i], atan2(-d.x, -d.z), smoothstep(5.4, 6.8, t))
				n.global_position += d * clampf((t - 6.2) * 14.0, 0.0, 34.0) * dt
			_light_bar(group[i], t < 5.0)
		if t < 5.0:
			_siren.global_position = (lead.node as Node3D).global_position
		elif not bool(st.off):
			st.off = true
			_siren_hold = false
			_siren.stop()
		var talking := t >= 1.4 and t < say_end
		cutscenes.call("set_caption", tr("CUT_COP_LOST") if talking else "")
		if talking and not bool(st.voice):
			st.voice = true
			Sfx.voice("cop_lost", 2.6, "Radio")   # owner: 20 % louder
		cam.global_position = cam_pos
		cam.look_at(centre, Vector3.UP)
		cutscenes.call("set_fade", clampf((t - 9.3) / 0.7, 0.0, 1.0))
	var done := func() -> void:
		cutscenes.call("set_fade", 0.0)
		cam.queue_free()
		_siren_hold = false
		_siren.stop()
		for i in group.size():
			var c := group[i]
			var n := c.node as Node3D
			c.mode = "patrol"
			c.dir = ways[i]
			c.lane = 5.0
			c.speed = _rng.randf_range(PATROL_SPEED.x, PATROL_SPEED.y)
			n.look_at(n.global_position + ways[i], Vector3.UP)
			_light_bar(c, false)
		state.say(msg, "good", "police")
	cutscenes.call("play_custom", LANES_SCENE, cam, frame, done, "police")


## Busted: the cruiser lines its front door up just ahead of the taxi's front bumper, the door opens,
## an officer leans out with the winch hook and hooks the bumper, the door shuts, the cruiser pulls
## away paying out cable, and when it runs out the taxi is towed off while the rights are read.
## `after` runs at the end (impound or jail).
func _scene_arrest(c: Dictionary, after: Callable) -> void:
	c.mode = "scene"
	var node := c.node as AnimatableBody3D
	var model := c.model as Node3D
	var tp := car.global_position
	var t_yaw := car.rotation.y
	var fwd := -car.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.1 else Vector3.FORWARD
	var right := Vector3(-fwd.z, 0.0, fwd.x)   # the taxi's right (its +X)
	var from := node.global_position
	# Always on the taxi's right: its own left (driver's) door faces the taxi, so the officer
	# leans out to his left with the hook in his left hand.
	var s := 1.0
	# The cruiser's door centre (its z -0.28) level with a point ARREST_AHEAD past the taxi's nose.
	var nose := SKYFARE_NOSE if CAR_SCRIPT.SKYFARE_TAXI else TAXI_HALF_LENGTH
	var spot := tp + fwd * (nose + ARREST_AHEAD + DOOR_CENTRE_Z) + right * s * ARREST_SIDE
	if from.distance_to(spot) > 60.0:
		from = spot - fwd * 30.0 + Vector3.UP * 3.0
	var from_yaw := node.rotation.y
	var c_yaw := atan2(-fwd.x, -fwd.z)
	# The tow: first across to the middle of the street (a taxi caught by a wall would be dragged through
	# it), then straight along the street. The street is the one the taxi points along, unless the taxi
	# isn't in it (nose to a wall from the cross street): then the cross street, towards the cruiser's side.
	var along := _snap(fwd)
	var lat := Vector3(absf(along.z), 0.0, absf(along.x))   # the across-the-street axis
	if absf(World.street_centre(tp.dot(lat)) - tp.dot(lat)) > TOW_LANE_HALF:
		along = _snap(right)
		lat = Vector3(absf(along.z), 0.0, absf(along.x))
	# First clear of the taxi without turning, ahead or sideways: turning at once swung the tail through its nose.
	var tow_clear := spot + (fwd * TOW_CLEAR.y if along.dot(fwd) > 0.6 else right * TOW_CLEAR.x)
	var tow_free := spot.distance_to(tow_clear)
	var to_mid := World.street_centre(tow_clear.dot(lat)) - tow_clear.dot(lat)
	var tow_turn := tow_clear + lat * to_mid + along * (absf(to_mid) + 4.0)   # a slanted run to the middle line
	var tow_first := tow_clear.distance_to(tow_turn)
	var over := _way_in(from, spot, from_yaw, c_yaw, tp, t_yaw)
	# The taxi is on the cruiser's local -s side: that front door opens.
	var doors := _cruiser_doors(c)
	var door: Node3D = doors[0] if -s > 0.0 else doors[1]   # [right (+X), left (-X)]
	var inside := _arrest_cabin(node, model, -s)
	var cop := inside.get_node("Officer") as Node3D
	var hand_target := inside.get_node("HandTarget") as Node3D
	var hand_pole := inside.get_node("HandPole") as Node3D
	var ik: SkeletonModifier3D = Models.arm_ik(cop, "L", hand_target, hand_pole)
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.45, 0.46, 0.48)
	steel.metallic = 0.9
	steel.roughness = 0.3
	var hook := _make_hook(steel)
	hook.scale = Vector3.ONE * 1.6
	add_child(hook)
	var cable := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.028
	cm.bottom_radius = 0.028
	cm.height = 1.0
	cm.radial_segments = 6
	cable.mesh = cm
	cable.material_override = steel
	add_child(cable)
	var winch_local := Vector3(-s * 0.85, -0.2, 0.15)       # the drum on the floor by the door
	var bumper_local := Vector3(s * 1.05, -0.3, -TAXI_HALF_LENGTH - 0.02)   # the taxi's front bumper, cruiser side
	if CAR_SCRIPT.SKYFARE_TAXI:
		bumper_local = SKYFARE_BUMPER * Vector3(s, 1, 1)
	var cam := _scene_camera()
	var st := {"siren": true, "door_o": false, "door_c": false, "clank": false, "whirr": false, "tug": false,
		"lines": 0, "taxi": Transform3D(Basis(Vector3.UP, t_yaw), tp), "slack": 0.0, "yaw": from_yaw, "heading": fwd}
	_scene_t = 0.0
	_siren_hold = true
	if not _siren.playing:
		_siren.play()
	var lines := ["CUT_RIGHTS_1", "CUT_RIGHTS_2", "CUT_RIGHTS_3"]
	# Each rights caption stays up for its recorded take (if any), at least RIGHTS_EACH.
	var line_end: Array[float] = []
	var at := RIGHTS_FROM
	for i in lines.size():
		var take := Sfx.voice_stream("cop_rights_%d" % (i + 1))
		at += maxf(RIGHTS_EACH, take.get_length() + 0.6 if take else 0.0)
		line_end.append(at)
	var rights_end := at
	var frame := func(t: float) -> void:
		var dt := maxf(0.0, t - _scene_t)
		_flash += dt
		_scene_t = t
		# The cruiser: alongside (0-2.8 s), waits, pulls away from 8 s.
		var go := maxf(0.0, t - 8.0)
		var dist := minf(1.4 * go * go, 16.0 * go)
		var way := _arrive(from, spot, from_yaw, c_yaw, tp.y, over, t)
		var cpos: Vector3 = way[0]
		var heading := along
		if dist > 0.0:   # towing: clear of the taxi, the slanted run to the middle of the street, then along it
			if dist < tow_free:
				cpos = spot.lerp(tow_clear, dist / tow_free)
				heading = fwd
			elif dist < tow_free + tow_first:
				cpos = tow_clear.lerp(tow_turn, (dist - tow_free) / tow_first)
				heading = (tow_turn - tow_clear).normalized()
			else:
				cpos = tow_turn + along * (dist - tow_free - tow_first)
			st.yaw = lerp_angle(float(st.yaw), atan2(-heading.x, -heading.z), 1.0 - exp(-3.0 * dt))
		else:
			st.yaw = way[1]
		if dist > 0.0:   # the trailing camera swings round with the tow, no jump
			st.heading = (st.heading as Vector3).lerp(heading, 1.0 - exp(-2.0 * dt)).normalized()
		node.global_position = cpos
		node.rotation.y = float(st.yaw)
		_light_bar(c, true)
		if t > 2.8 and bool(st.siren):
			st.siren = false
			_siren_hold = false
			_siren.stop()
		elif bool(st.siren):
			_siren.global_position = cpos
		# The front door: open 2.8-3.6, shut 7.0-7.8.
		TaxiDoors.open(door, smoothstep(2.8, 3.6, t) * (1.0 - smoothstep(7.0, 7.8, t)))
		if t > 2.8 and not bool(st.door_o):
			st.door_o = true
			Sfx.play_at("fs/door_open", cpos, 0.0, 0.9, "World", 40.0)
		if t > 7.5 and not bool(st.door_c):
			st.door_c = true
			Sfx.play_at("fs/door_close", cpos, 0.0, 0.95, "World", 40.0)
		# The officer stays in his seat, legs and hips where they are: he takes the hook off the winch
		# by his left knee (3.6-4.4), leans his torso out of the door to the left and reaches the hook
		# forward to the bumper in his left hand (4.4-6.2), hooks it, straightens up (6.4-7.2).
		var grab := smoothstep(3.6, 4.4, t)
		var lean_out := smoothstep(4.2, 5.6, t) * (1.0 - smoothstep(6.4, 7.2, t))
		Models.pose(cop, 1.0, 0.5, 0.0, "Idle_Neutral", 0.0, Vector2(-OFFICER_LEAN * lean_out, -0.25 * lean_out))
		_place_cap(cop)
		ik.influence = grab * (1.0 - smoothstep(6.4, 7.0, t))
		var winch := node.to_global(winch_local)
		var taxi_xf: Transform3D = st.taxi
		var bumper := taxi_xf * bumper_local
		var reach := smoothstep(4.6, 6.2, t)
		var hook_pos: Vector3
		if t < 4.6:
			hook_pos = winch
		elif t < 6.2:
			hook_pos = winch.lerp(bumper, reach) + Vector3.UP * sin(reach * PI) * 0.25
		else:
			hook_pos = bumper
		hand_target.global_position = hook_pos if t < 6.3 else winch.lerp(bumper, 0.4)
		hand_pole.global_position = hook_pos + Vector3.DOWN * 0.6 + fwd * 0.3
		if t >= 6.2 and not bool(st.clank):
			st.clank = true
			Sfx.play_at(Sfx.variant("k/impactMetal_heavy_", 5), bumper, 2.0, 1.1, "World", 60.0)
		# The taxi: hovers until the cable runs out, then it's dragged along on the cable (nose first).
		if t >= 8.0:
			if not bool(st.whirr):
				st.whirr = true
				Sfx.play_at("k/engineCircular_000", winch, -4.0, 1.5, "World", 40.0, 2.2)
			var hook_w := taxi_xf * bumper_local
			var pull := winch - hook_w
			var length_now := pull.length()
			if length_now > CABLE_OUT:
				if not bool(st.tug):
					st.tug = true
					Sfx.play_at(Sfx.variant("k/impactMetal_heavy_", 5), hook_w, 3.0, 0.8, "World", 60.0)
				var move := pull.normalized() * (length_now - CABLE_OUT)
				var face := Vector3(pull.x, 0.0, pull.z)
				var yaw := taxi_xf.basis.get_euler().y
				if face.length() > 0.5:
					yaw = lerp_angle(yaw, atan2(-face.x, -face.z), 1.0 - exp(-2.5 * dt))
				var sway := sin(t * 2.1) * 0.05
				taxi_xf = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, sway), taxi_xf.origin + move)
				st.taxi = taxi_xf
		car.global_transform = taxi_xf
		hook.global_position = hook_pos if t < 6.2 else taxi_xf * bumper_local
		_stretch(cable, winch, hook.global_position)
		# The rights, read out as they tow you.
		var line := -1
		if t >= RIGHTS_FROM and t < rights_end:
			line = 0
			while t >= line_end[line]:
				line += 1
		cutscenes.call("set_caption", tr(lines[line]) if line >= 0 else "")
		if line >= int(st.lines):
			st.lines = line + 1
			Sfx.voice("cop_rights_%d" % (line + 1), 0.0, "Megaphone")
		# Camera: wide as they pull up, close on the door and the bumper, then trailing the tow.
		var tpos := taxi_xf.origin
		var mid := (cpos + tpos) * 0.5
		var cam_pos: Vector3
		var look := mid
		if t < 2.8:
			cam_pos = mid - fwd * 10.0 + Vector3.UP * 4.5 - right * s * 3.0
		elif t < 8.0:
			# Over the taxi's bonnet, looking into the open door (it swings forward, out of the way).
			var door_mid := node.to_global(Vector3(-s * 0.9, -0.05, DOOR_CENTRE_Z + 0.2))
			cam_pos = bumper - fwd * 2.4 + Vector3.UP * 2.0 - right * s * 1.5
			look = door_mid.lerp(bumper, 0.3)
		else:
			cam_pos = mid - (st.heading as Vector3) * 15.0 + Vector3.UP * 6.0
		cam.global_position = _clear_spot(look, cam_pos)
		cam.look_at(look, Vector3.UP)
		cutscenes.call("set_fade", clampf((t - rights_end) / 0.8, 0.0, 1.0))
	var done := func() -> void:
		cutscenes.call("set_fade", 0.0)
		for n: Node in [hook, cable, cam, inside]:
			n.queue_free()
		TaxiDoors.open(door, 0.0)
		_siren_hold = false
		_siren.stop()
		_hide(c)
		model.visible = true
		car.call("place", Transform3D(Basis(Vector3.UP, car.rotation.y), car.global_position))
		after.call()
	cutscenes.call("play_custom", rights_end + 0.8, cam, frame, done, "police")


const TOW_CLEAR := Vector2(1.9, 3.4)     # m the tow goes before it turns: sideways / ahead
const OVER_TAXI := 2.1                   # m over (or under) the taxi the cruiser passes when it is in the way
const CRUISER_HALF := Vector2(1.15, 2.3)
const TAXI_BOX := Vector3(1.2, 2.45, 3.01)   # half width, tail, nose from the taxi's origin


## The cruiser's place and heading `t` s into the arrest (there at 2.8 s). `over` 0: straight there; 1 / -1: up (down)
## first, across over (under) the taxi, then down (up) beside it.
static func _arrive(from: Vector3, spot: Vector3, from_yaw: float, to_yaw: float, taxi_y: float, over: int, t: float) -> Array:
	if over == 0:
		var k := smoothstep(0.0, 2.8, t)
		return [from.lerp(spot, k), lerp_angle(from_yaw, to_yaw, k)]
	var across := smoothstep(0.35, 2.0, t)
	var p := from.lerp(spot, across)
	p.y = lerpf(lerpf(from.y, taxi_y + OVER_TAXI * over, smoothstep(0.0, 0.8, t)), spot.y, smoothstep(1.95, 2.8, t))
	return [p, lerp_angle(from_yaw, to_yaw, across)]


## Which way in keeps the cruiser out of the taxi (_arrive's `over`): straight if that's clear.
static func _way_in(from: Vector3, spot: Vector3, from_yaw: float, to_yaw: float, taxi: Vector3, taxi_yaw: float) -> int:
	for over: int in ([0, -1, 1] if from.y < taxi.y - 1.5 else [0, 1, -1]):
		var clear := true
		for i in 57:
			var w := _arrive(from, spot, from_yaw, to_yaw, taxi.y, over, i * 0.05)
			if body_gap(w[0], w[1], taxi, taxi_yaw) < 0.02:
				clear = false
				break
		if clear:
			return over
	return 1


## Metres between the cruiser's and the taxi's bodies as boxes (negative = into each other).
static func body_gap(c: Vector3, c_yaw: float, taxi: Vector3, taxi_yaw: float) -> float:
	var high := absf(c.y - taxi.y) - 1.5
	var tb := Basis(Vector3.UP, taxi_yaw)
	var cb := Basis(Vector3.UP, c_yaw)
	var d := c - (taxi + tb.z * (TAXI_BOX.y - TAXI_BOX.z) / 2.0)
	var t_len := (TAXI_BOX.y + TAXI_BOX.z) / 2.0
	var flat := -INF
	for axis: Vector3 in [tb.x, tb.z, cb.x, cb.z]:
		var reach := TAXI_BOX.x * absf(tb.x.dot(axis)) + t_len * absf(tb.z.dot(axis)) \
			+ CRUISER_HALF.x * absf(cb.x.dot(axis)) + CRUISER_HALF.y * absf(cb.z.dot(axis))
		flat = maxf(flat, absf(d.dot(axis)) - reach)
	return maxf(high, flat)


## The cruiser's front doors, cut out of its own model the first time they're needed (measured on
## the fitted "sports" body, 2.3 x 1.2 x 4.6: B-pillar z 0.28, front wheel arch z -0.85, the
## window frame's top y 0.535, the A-pillar raking from (z -0.2, y 0.535) down to (z -0.9, y 0.16)). [right, left].
func _cruiser_doors(c: Dictionary) -> Array[Node3D]:
	if c.has("doors"):
		return c.doors
	var model := c.model as Node3D
	var trim := StandardMaterial3D.new()
	trim.albedo_color = Color(0.08, 0.085, 0.1)
	trim.roughness = 0.8
	var accent := StandardMaterial3D.new()
	accent.albedo_color = Color(0.3, 0.31, 0.33)
	accent.metallic = 0.7
	accent.roughness = 0.4
	var cut := CRUISER_DOOR.duplicate()
	cut["inner"] = [CRUISER_DOOR_DEPTH, trim]
	var doors := TaxiDoors.build_outline(model, [model], cut)
	c.doors = doors
	for pivot in doors:
		var side := float(pivot.get_meta("side", 1.0))
		# The door's inside: build_outline gave it a body (inner panel + edges); the fittings go on that.
		TaxiDoors.furnish(model, pivot, cut, trim, accent)
		var word := (c.signs as Dictionary).get(side) as Node3D
		if word:
			word.reparent(pivot, true)   # the front-door word swings open with its door
	return doors


## Pixel size that keeps a sign word (font size 64) within `width` metres, at most 0.0042.
func _sign_px(key: String, width: float) -> float:
	var w := ThemeDB.fallback_font.get_string_size(tr(key), HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x
	return minf(0.0042, width / maxf(w, 1.0))


## How far out the cruiser body's side is at (z, y): the outermost model vertex near there (all
## cruisers share the model, so it's measured once per spot).
static var _side_cache := {}
static func _side_x(model: Node3D, z: float, y: float) -> float:
	var key := Vector2(z, y)
	if _side_cache.has(key):
		return _side_cache[key]
	var best := 0.0
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or mi.mesh is PrimitiveMesh:
			continue
		var xf := Models._local_xform(mi, model)
		for surf in mi.mesh.get_surface_count():
			var verts: PackedVector3Array = mi.mesh.surface_get_arrays(surf)[Mesh.ARRAY_VERTEX]
			for v in verts:
				var w := xf * v
				if absf(w.z - z) < 0.3 and absf(w.y - y) < 0.15:
					best = maxf(best, absf(w.x))
	if best <= 0.0:
		best = 1.15
	_side_cache[key] = best
	return best


## What shows through the open front door on side `side` (-1 left, 1 right): a dark cabin shell
## (inside faces only, so the car's own body hides it from outside), the seat and the officer in a
## cap, with IK targets for the reaching hand. Freed after the scene.
func _arrest_cabin(node: Node3D, model: Node3D, side: float) -> Node3D:
	var root := Node3D.new()
	node.add_child(root)
	var lining := StandardMaterial3D.new()
	lining.albedo_color = Color(0.02, 0.02, 0.025)
	lining.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED   # a dark inside, whatever the light bar does
	lining.cull_mode = BaseMaterial3D.CULL_FRONT   # only the far walls: an inside, not a box
	# The lining = a slightly shrunk copy of the car's own body, so it always stays inside the paint
	# (a plain box poked out where the body narrows towards the roof).
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or mi.mesh is PrimitiveMesh:
			continue
		var p := mi.get_parent()
		var in_door := false
		while p and p != model:
			if p.name == ("DoorR" if side > 0.0 else "DoorL"):
				in_door = true   # the door that opens: its opening must stay open
			p = p.get_parent()
		if in_door:
			continue
		var copy := MeshInstance3D.new()
		copy.mesh = mi.mesh
		copy.material_override = lining
		copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		copy.transform = Transform3D(Basis.from_scale(Vector3(0.93, 0.9, 0.95)), Vector3.ZERO) 			* (node.global_transform.affine_inverse() * mi.global_transform)
		root.add_child(copy)
	var trim := StandardMaterial3D.new()
	trim.albedo_color = Color(0.12, 0.13, 0.16)
	_cab_box(root, Vector3(0.5, 0.1, 0.5), Vector3(side * 0.45, -0.25, OFFICER_BACK), trim)                # seat
	_cab_box(root, Vector3(0.5, 0.55, 0.1), Vector3(side * 0.45, 0.02, 0.27 + OFFICER_BACK), trim, Vector3(0.15, 0.0, 0.0))
	_cab_box(root, Vector3(1.7, 0.25, 0.4), Vector3(0.0, -0.05, -0.95), trim)                    # dashboard
	var drum := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 0.1
	dm.bottom_radius = 0.1
	dm.height = 0.22
	drum.mesh = dm
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.4, 0.42, 0.45)
	steel.metallic = 0.9
	drum.material_override = steel
	drum.rotation.z = PI / 2.0
	drum.position = Vector3(side * 0.62, -0.32, 0.15)                                            # the winch
	root.add_child(drum)
	var cop := Models.person(2, "")
	cop.name = "Officer"
	cop.add_child(Talker.new(cop, "cop"))
	cop.scale = Vector3.ONE * OFFICER_SCALE   # the low cab (the taxi's passengers get the same treatment)
	var seat := Vector3(side * 0.45, -0.48 - Models.SIT_DROP * OFFICER_SCALE, 0.05 + OFFICER_BACK)
	cop.position = seat
	cop.set_meta("seat", seat)
	root.add_child(cop)
	Models.pose(cop, 1.0, 0.5)
	var head: Transform3D = cop.get_meta("head", Transform3D(Basis(), Vector3(0.0, 1.3, 0.0)))
	var up := head.basis.y.normalized()
	var navy := StandardMaterial3D.new()
	navy.albedo_color = Color(0.06, 0.08, 0.2)
	var cap := MeshInstance3D.new()
	var capm := CylinderMesh.new()
	capm.top_radius = 0.105
	capm.bottom_radius = 0.1
	capm.height = 0.06
	cap.mesh = capm
	cap.material_override = navy
	cap.name = "Cap"   # follows the head every frame (_place_cap): it stayed behind in the windshield (owner, 2026-12-21)
	cop.add_child(cap)
	cap.transform = Transform3D(Basis.looking_at(Vector3.FORWARD - up * up.dot(Vector3.FORWARD), up), head.origin + up * CAP_Y)
	_cab_box(cap, Vector3(0.17, 0.012, 0.08), Vector3(0.0, -0.025, -0.11), lining)
	for n in ["HandTarget", "HandPole"]:
		var m := Node3D.new()
		m.name = n
		root.add_child(m)
	return root


## A tow hook: a shank and a curved hook (a half torus).
func _make_hook(mat: Material) -> Node3D:
	var root := Node3D.new()
	_cab_box(root, Vector3(0.05, 0.16, 0.05), Vector3(0.0, 0.08, 0.0), mat)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.06
	tm.outer_radius = 0.09
	ring.mesh = tm
	ring.material_override = mat
	ring.rotation.z = PI / 2.0
	ring.position = Vector3(0.0, -0.05, 0.0)
	root.add_child(ring)
	return root


## Stretches a 1 m cylinder between two points.
static func _stretch(mi: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var d := b - a
	var length_m := maxf(d.length(), 0.01)
	var up := d / length_m
	var side := up.cross(Vector3.UP if absf(up.y) < 0.95 else Vector3.RIGHT).normalized()
	mi.global_transform = Transform3D(Basis(side, up * length_m, side.cross(up)), (a + b) * 0.5)


## When a spoken line's caption should go: `normal_end`, or later if the recorded take (from `from`)
## runs longer.
func _say_until(line: String, from: float, normal_end: float) -> float:
	var take := Sfx.voice_stream(line)
	return maxf(normal_end, from + take.get_length() + 0.3) if take else normal_end


func _scene_camera() -> Camera3D:
	var cam := Camera3D.new()
	cam.fov = 55.0
	cam.near = 0.05
	cam.far = 4000.0
	cam.cull_mask = 0xFFFFF & ~CarFx.LAYER_DRIVER
	add_child(cam)
	return cam


## `to`, or just short of the first wall between `from` and it.
func _clear_spot(from: Vector3, to: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(from, to, World.LAYER_WORLD, [car.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return to
	var at: Vector3 = hit.position
	return at + (from - to).normalized() * 1.5


## Nearest grid direction (flat).
static func _snap(v: Vector3) -> Vector3:
	if absf(v.x) < 0.01 and absf(v.z) < 0.01:
		return Vector3.FORWARD
	if absf(v.x) > absf(v.z):
		return Vector3(signf(v.x), 0.0, 0.0)
	return Vector3(0.0, 0.0, signf(v.z))


## A roof searchlight: child 0 is the yaw pivot (0 = straight ahead), with a spot lamp and a beam cone.
func _searchlight() -> Node3D:
	var root := Node3D.new()
	var yaw := Node3D.new()
	root.add_child(yaw)
	var pitch := Node3D.new()
	pitch.rotation.x = -0.22   # aimed a little down
	yaw.add_child(pitch)
	var lamp := SpotLight3D.new()
	lamp.light_cull_mask = 0xFFFFF & ~CAB_LAYER   # never the cab interior it sits on
	lamp.spot_range = 45.0
	lamp.spot_angle = 10.0
	lamp.light_energy = 14.0
	lamp.light_color = Color(1.0, 0.96, 0.85)
	pitch.add_child(lamp)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.16
	cone.bottom_radius = 6.5
	cone.height = 38.0
	cone.cap_top = false
	cone.cap_bottom = false
	cone.radial_segments = 24
	cone.rings = 1
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/police_beam.gdshader")
	var beam := MeshInstance3D.new()
	beam.mesh = cone
	beam.material_override = mat
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam.rotation.x = PI / 2.0   # the cylinder's top (the lamp end) to the origin, the wide end ahead
	beam.position = Vector3(0.0, 0.0, -19.0)
	pitch.add_child(beam)
	# A dark can with a closed back (no glow behind it, nothing lit in the cab), the lens in front.
	var housing := Node3D.new()
	housing.name = "Housing"
	yaw.add_child(housing)
	var can_mat := StandardMaterial3D.new()
	can_mat.albedo_color = Color(0.07, 0.075, 0.09)
	can_mat.metallic = 0.6
	can_mat.roughness = 0.4
	_cab_box(housing, Vector3(0.22, 0.17, 0.3), Vector3(0.0, 0.0, 0.0), can_mat)
	_cab_box(housing, Vector3(0.06, 0.08, 0.06), Vector3(0.0, -0.11, 0.05), can_mat)   # the swivel post
	var lens := MeshInstance3D.new()
	var lq := QuadMesh.new()
	lq.size = Vector2(0.18, 0.13)
	lens.mesh = lq
	lens.material_override = Models._glow("police_lamp", Color(1.0, 0.95, 0.8), 4.0)
	lens.position = Vector3(0.0, 0.0, -0.152)
	lens.rotation.y = PI   # the quad faces +Z: turn it to face ahead
	housing.add_child(lens)
	lamp.position.z = -0.16
	beam.position.z = -19.16
	return root


## The cruiser's front seats seen from the back: dashboard, roof, pillars, seat backs, two officers in
## caps, a light flashing red / blue through the windows. Child of the cruiser (nose to -Z).
func _cab_interior(parent: Node3D) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.05, 0.055, 0.07)
	dark.roughness = 0.8
	var trim := StandardMaterial3D.new()
	trim.albedo_color = Color(0.12, 0.13, 0.16)
	trim.roughness = 0.7
	var navy := StandardMaterial3D.new()
	navy.albedo_color = Color(0.06, 0.08, 0.2)
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.45, 0.55, 0.6, 0.14)
	glass.metallic = 0.4
	glass.roughness = 0.05
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.25, 0.26, 0.28)
	metal.metallic = 0.8
	metal.roughness = 0.35
	# Cab shape (cruiser space, nose to -Z): floor -0.55, belt line 0.12, roof 0.98 in the middle,
	# dropping to 0.84 at the side windows; windscreen from the dash top (y 0.2, z -1.45) back and
	# up to the roof front (y 0.86, z -1.05).
	var ws_tilt := atan2(0.4, 0.66)   # windscreen rake: its top leans back
	# Roof: flat middle, sloping sides, a header dropping to the windscreen.
	_cab_box(root, Vector3(1.0, 0.04, 1.9), Vector3(0.0, 0.98, -0.1), trim)
	_cab_box(root, Vector3(0.3, 0.03, 0.16), Vector3(0.0, 0.955, -0.25), Models._glow("police_dome", Color(1.0, 0.95, 0.85), 0.15))  # dome light
	_cab_box(root, Vector3(1.6, 0.04, 0.34), Vector3(0.0, 0.93, -1.0), trim, Vector3(-0.3, 0.0, 0.0))
	# Windscreen and dash.
	_cab_box(root, Vector3(1.56, 0.78, 0.01), Vector3(0.0, 0.53, -1.25), glass, Vector3(ws_tilt, 0.0, 0.0))
	_cab_box(root, Vector3(1.75, 0.3, 0.6), Vector3(0.0, 0.05, -1.32), dark)                   # dashboard
	_cab_box(root, Vector3(1.7, 0.03, 0.3), Vector3(0.0, 0.215, -1.17), trim, Vector3(0.12, 0.0, 0.0))   # dash top
	# The patrol camera monitor on an arm off the centre console, turned to the driver (he taps it).
	_cab_box(root, Vector3(0.04, 0.44, 0.04), Vector3(SCREEN_AT.x, 0.0, SCREEN_AT.z - 0.03), metal)   # the arm
	var screen := Node3D.new()
	screen.name = "Screen"
	screen.position = SCREEN_AT
	screen.rotation = SCREEN_TURN
	root.add_child(screen)
	_cab_box(screen, Vector3(0.36, 0.23, 0.035), Vector3(0.0, 0.0, -0.02), dark)   # casing
	_cab_box(screen, Vector3(0.32, 0.19, 0.01), Vector3.ZERO,
		Models._glow("police_screen", Color(0.2, 0.8, 1.0), 2.5))   # the glass
	var tap := Node3D.new()   # where the driver's wrist goes, and the elbow's pull
	tap.name = "TapTarget"
	root.add_child(tap)
	var pole := Node3D.new()
	pole.name = "TapPole"
	root.add_child(pole)
	_cab_box(root, Vector3(0.28, 0.3, 0.9), Vector3(0.0, -0.36, -0.55), dark)                  # centre console
	_cab_box(root, Vector3(0.24, 0.07, 0.03), Vector3(0.0, 0.8, -1.02), metal)                 # mirror
	_cab_box(root, Vector3(0.02, 0.1, 0.02), Vector3(0.0, 0.88, -1.02), metal)
	# The driver's wheel (left seat) on its column.
	var wheel := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.16
	tm.outer_radius = 0.19
	wheel.mesh = tm
	wheel.material_override = dark
	wheel.position = Vector3(-0.42, 0.22, -0.9)
	wheel.rotation.x = PI / 2.0 - 0.45   # ring facing the driver, top leaning back
	root.add_child(wheel)
	_cab_box(root, Vector3(0.06, 0.06, 0.4), Vector3(-0.42, 0.13, -1.1), dark, Vector3(-0.45, 0.0, 0.0))
	for x: float in [-1.0, 1.0]:
		# Roof side slope down to the window top, the window pillars, the side glass, the door.
		_cab_box(root, Vector3(0.42, 0.04, 1.9), Vector3(x * 0.69, 0.915, -0.1), trim, Vector3(0.0, 0.0, -x * 0.33))
		# A-pillar: along the windscreen edge, its top inboard (towards the middle) and back.
		_cab_box(root, Vector3(0.09, 0.8, 0.08), Vector3(x * 0.79, 0.53, -1.25), dark, Vector3(ws_tilt, 0.0, x * 0.13))
		_cab_box(root, Vector3(0.1, 0.78, 0.1), Vector3(x * 0.87, 0.5, 0.15), dark, Vector3(0.0, 0.0, x * 0.12))   # B-pillar
		_cab_box(root, Vector3(0.01, 0.7, 1.4), Vector3(x * 0.89, 0.48, -0.55), glass, Vector3(0.0, 0.0, x * 0.12))
		_cab_box(root, Vector3(0.07, 0.66, 2.4), Vector3(x * 0.92, -0.21, -0.1), dark)           # door
		_cab_box(root, Vector3(0.12, 0.04, 2.3), Vector3(x * 0.88, 0.13, -0.1), trim)            # window sill
		_cab_box(root, Vector3(0.36, 0.02, 0.2), Vector3(x * 0.4, 0.86, -0.96), trim, Vector3(0.25, 0.0, 0.0))   # sun visor
		_cab_box(root, Vector3(0.48, 0.5, 0.12), Vector3(x * 0.42, 0.1, 0.32), trim, Vector3(0.12, 0.0, 0.0))   # seat back
		_cab_box(root, Vector3(0.5, 0.12, 0.55), Vector3(x * 0.42, -0.2, 0.0), trim)             # seat cushion
	for i in 2:
		var cop := Models.person(2 if i == 0 else 8, "")
		cop.name = "Driver" if i == 0 else "Partner"
		if i == 0:
			cop.add_child(Talker.new(cop, "cop"))
		cop.scale = Vector3.ONE   # (caps, seats and the camera are set up for one size)
		cop.position = Vector3(-0.42 if i == 0 else 0.42, -0.55 - Models.SIT_DROP, 0.05)
		root.add_child(cop)
		Models.pose(cop, 1.0)
		# The cap sits on the posed head (pose() leaves the head bone in meta "head", person space,
		# which may carry the rig's scale: only directions are used), tilted with it, peak forward (-Z).
		var cap := MeshInstance3D.new()
		cap.name = "Cap"
		var cm := CylinderMesh.new()
		cm.top_radius = 0.105
		cm.bottom_radius = 0.1
		cm.height = 0.06
		cap.mesh = cm
		cap.material_override = navy
		cop.add_child(cap)
		_place_cap(cop)
		_cab_box(cap, Vector3(0.17, 0.012, 0.08), Vector3(0.0, -0.025, -0.11), dark)   # peak, to the face
	var lamp := OmniLight3D.new()
	lamp.name = "Flash"
	lamp.position = Vector3(0.0, 1.15, -1.0)   # the light bar, just above the roof
	lamp.omni_range = 3.2
	lamp.light_energy = 0.5
	root.add_child(lamp)
	return root


## A loosely closed right fist (hold() turns): the fingers curl towards the palm, the thumb tucks in.
## In the idle frame the hand hangs at the side, fingers down, palm to the body (+X), so curling is a
## turn about Z; the turns add up along each finger.
func _fist() -> Dictionary:
	var out := {}
	for f in ["Index", "Middle", "Ring", "Pinky"]:
		out[f + "2.R"] = Basis(Vector3.BACK, 1.2)
		out[f + "3.R"] = Basis(Vector3.BACK, 1.3)
		out[f + "4.R"] = Basis(Vector3.BACK, 0.7)
	out["Thumb2.R"] = Basis(Vector3.BACK, 0.5)
	out["Thumb3.R"] = Basis(Vector3.BACK, 0.5)
	return out


## Puts the officer's "Cap" on his posed head (pose() leaves the head bone in meta "head", person
## space, which may carry the rig's scale: only directions are used), tilted with it, peak forward.
func _place_cap(cop: Node3D) -> void:
	var head: Transform3D = cop.get_meta("head", Transform3D(Basis(), Vector3(0.0, 1.3, 0.0)))
	var up := head.basis.y.normalized()
	(cop.get_node("Cap") as Node3D).transform = Transform3D(
		Basis.looking_at(Vector3.FORWARD - up * up.dot(Vector3.FORWARD), up), head.origin + up * CAP_Y)


## Per frame inside the cab (`t` from the start of the cab shot): the flashing light; the driver
## leans to the monitor, taps the glass twice (TAPS), sits back and turns to the partner as he speaks
## (from `talk_at`). `st` remembers which tap sounds have played.
func _cab_frame(cab: Node3D, t: float, talk_at: float, st: Dictionary) -> void:
	var red_on := fmod(_flash * 3.0, 1.0) < 0.5
	(cab.get_node("Flash") as OmniLight3D).light_color = Color(1.0, 0.15, 0.15) if red_on else Color(0.2, 0.35, 1.0)
	var driver := cab.get_node("Driver") as Node3D
	driver.rotation.y = -0.35 * smoothstep(talk_at, talk_at + 0.6, t)
	var first: float = TAPS[0]
	var last: float = TAPS[TAPS.size() - 1]
	var reach := smoothstep(first - 0.45, first - 0.1, t) * (1.0 - smoothstep(last + 0.15, last + 0.55, t))
	Models.pose(driver, 1.0, 0.0, 0.0, "Idle_Neutral", 0.0, Vector2(0.12, -0.3) * reach)
	_place_cap(driver)
	if not cab.has_meta("tap_ik"):
		Models.hold(driver, "fist", _fist(), 0.0)   # before the IK (it runs after the holds)
		cab.set_meta("tap_ik", Models.arm_ik(driver, "R", cab.get_node("TapTarget"), cab.get_node("TapPole")))
	var ik := cab.get_meta("tap_ik") as SkeletonModifier3D
	if ik:
		ik.influence = reach
	Models.hold_weight(driver, "fist", smoothstep(0.0, 0.6, reach))   # knocks with his knuckles
	# Each tap: the wrist dips to the glass and back (fingers on the glass at the bottom).
	var dip := 0.0
	for i in TAPS.size():
		var at: float = TAPS[i]
		dip = maxf(dip, 1.0 - clampf(absf(t - at) / 0.09, 0.0, 1.0))
		if t >= at and not st.has("tap%d" % i):
			st["tap%d" % i] = true
			# A knuckle on glass: the light knock from the wall scrapes (car_audio), pitched up, with a
			# faint glassy ring on top.
			Sfx.play(Sfx.variant("k/impactMetal_light_", 5), -9.0, randf_range(1.5, 1.65))
			Sfx.play("k/impactGlass_heavy_00%d" % (i + 1), -22.0, 2.1)
	var screen := cab.get_node("Screen") as Node3D
	var out := screen.global_transform.basis.z.normalized()   # the glass faces the driver
	(cab.get_node("TapTarget") as Node3D).global_position = screen.global_position + out * lerpf(0.2, 0.11, dip)
	(cab.get_node("TapPole") as Node3D).global_position = screen.global_position \
		+ cab.global_transform.basis * Vector3(0.1, -0.5, 0.5)   # elbow down and back, by his side


func _cab_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> void:
	var bm := BoxMesh.new()
	bm.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


# ---------------------------------------------------------------- the stop

## `again`: it was open when the game was saved (the wait and the anger are already counted).
func _open_stop(again := false) -> void:
	_stopped = true
	if fares:
		fares.call("police_stopped")
	state.paused = true
	car.velocity = Vector3.ZERO
	car.set("scripted", true)
	var owed := fine + warrant
	var smooth := needs != null and str(needs.get("strength")) == "SMOOTH_TALKER"
	_bribe = roundf(owed * Economy.BRIBE_SHARE * (0.8 if smooth else 1.0))
	_chance = Economy.BRIBE_CHANCE + (0.2 if smooth else 0.0)
	var lines: Array[String] = [tr("POLICE_STOP_REASON") % _reason_text(), tr("POLICE_STOP_FINE") % Economy.money(fine)]
	if warrant > 0.0:
		lines.append(tr("POLICE_STOP_WARRANT") % Economy.money(warrant))
	if _panel:
		_panel.queue_free()
	_panel = HudKit.choice_card(tr("POLICE_STOP_TITLE"), lines, [
		{"key": "1", "text": tr("POLICE_STOP_PAY") % Economy.money(owed)},
		{"key": "2", "text": tr("POLICE_STOP_BRIBE") % [Economy.money(_bribe), roundi(_chance * 100.0)]},
		{"key": "3", "text": tr("POLICE_STOP_FLEE")}], HudKit.POLICE_BLUE)
	_panel_layer.add_child(_panel)
	if again:
		pass
	elif fares and int(fares.get("stage")) == 2:   # the passenger sits through it
		fares.set("patience", maxf(0.0, float(fares.get("patience")) - Economy.STOP_PATIENCE))
	if needs and not again:
		needs.call("add_rage", Economy.RAGE_POLICE_STOP)
	if not again:
		CareerStats.count(state.stats, "stops")
		state.save_game()
	print("[police] stop: %s, owed %s" % [_reason_text(), Economy.money(owed)])
	if _auto_choose:
		get_tree().create_timer(2.5).timeout.connect(_choose.bind(_test_choice))


func _choose(i: int) -> void:
	if not _stopped:
		return
	_stopped = false
	if _panel:
		_panel.queue_free()
		_panel = null
	state.paused = false
	car.set("scripted", false)
	var owed := fine + warrant
	match i:
		0:
			state.charge(owed, "BANK_FINES")
			Sfx.play("fs/coins", -8.0)
			state.say(tr("MSG_POLICE_PAID") % Economy.money(owed), "feed")
		1:
			if _rng.randf() < _chance:
				state.charge(_bribe, "BANK_BRIBE")
				Sfx.play("fs/cash", -8.0)
				state.say(tr("MSG_POLICE_BRIBED") % Economy.money(_bribe), "good")
			else:
				owed += Economy.BRIBE_FAIL_FINE
				state.charge(owed, "BANK_FINES")
				Sfx.play("k/error_003", -4.0, 0.8)
				if needs:
					needs.call("add_rage", 10.0)
				state.say(tr("MSG_POLICE_BRIBE_FAILED") % Economy.money(owed), "danger")
		_:
			state.say(tr("MSG_POLICE_DROVE_OFF"), "danger", "police")
			_head_start = HEAD_START
			_offend("POLICE_EVADING", Economy.FINE_EVADING, 2)
			return
	warrant = 0.0
	if "POLICE_DAMAGE" in reasons:
		_damage_grace = DAMAGE_GRACE
	_clear()
	_grace = GRACE
	state.save_game()


func _build_panel() -> void:
	_panel_layer = CanvasLayer.new()
	_panel_layer.layer = 4
	add_child(_panel_layer)


# ---------------------------------------------------------------- HUD and saving

## For the HUD speedometer: 0 within the limit (or no limit: in the smog), 1 speeding, 2 well over
## (SPEEDING_RED times the limit). The Lanes limit counts whether a patrol is near or not.
func speeding_level() -> int:
	var limit := limit_kmh()
	if limit <= 0.0:
		return 0
	var kmh := _flat_kmh()
	if kmh > limit * SPEEDING_RED:
		return 2
	return 1 if kmh > limit else 0


## The speed limit where the taxi is (0 = none: in the smog), for the HUD.
func limit_kmh() -> float:
	var p := car.global_position
	if World.in_smog(p):
		return 0.0
	return CROWN_LIMIT_KMH if p.y >= World.CROWN_BOTTOM else LANES_LIMIT_KMH


## The HUD's police bar: heat 1 = pull over within `left` s; 2-3 = chase: `unseen` of `lose` s out
## of sight loses them, `bust` of `bust_max` s close by and you're caught.
func hud_info() -> Dictionary:
	return {"heat": heat, "left": maxf(_timer, 0.0), "unseen": _unseen,
		"lose": float(LOSE_TIME[heat]), "bust": _bust, "bust_max": maxf(float(BUST_TIME[heat]), 1.0)}


## Everything they have on you, and where their cars are: a stop, a chase or an arrest goes on after loading
## (owner, 2026-12-26).
func to_dict() -> Dictionary:
	var out := {"warrant": warrant}
	if Career.tutorial:   # (it resumes from the start of its lesson)
		return out
	out.merge({"grace": maxf(_grace, 0.0), "damage_grace": maxf(_damage_grace, 0.0)})
	if not _verdict.is_empty():
		out["verdict"] = _verdict
	elif heat > 0:
		out.merge({"heat": heat, "fine": fine, "reasons": reasons, "stopped": _stopped or _waking, "timer": _timer,
			"unseen": _unseen, "chase_time": _chase_time, "bust": _bust, "caught": _caught, "siren_lead": maxf(_siren_lead, 0.0),
			"last_seen": _nums(_last_seen)})
		var crew := []
		for c in _cruisers:
			if str(c.mode) in ["chase", "patrol"]:
				crew.append({"mode": c.mode, "pos": _nums((c.node as Node3D).global_position), "dir": _nums(c.dir),
					"vel": _nums(c.vel), "speed": c.speed, "lane": c.lane})
		out["cruisers"] = crew
	return out


func _restore(d: Dictionary) -> void:
	warrant = float(d.get("warrant", 0.0))
	_grace = float(d.get("grace", 0.0))
	_damage_grace = float(d.get("damage_grace", 0.0))
	if d.has("verdict"):
		_verdict = d.verdict
		_resume = d
		return
	heat = clampi(int(d.get("heat", 0)), 0, 3)
	if heat == 0:
		return
	fine = float(d.get("fine", 0.0))
	reasons.assign(d.get("reasons", []))
	_timer = float(d.get("timer", PULL_OVER_TIME))
	_unseen = float(d.get("unseen", 0.0))
	_chase_time = float(d.get("chase_time", 0.0))
	_bust = float(d.get("bust", 0.0))
	_caught = bool(d.get("caught", false))
	_siren_lead = float(d.get("siren_lead", 0.0))
	_last_seen = _vec(d.get("last_seen", []))
	_head_start = RESUME_START
	var crew: Array = d.get("cruisers", [])
	for i in mini(crew.size(), _cruisers.size()):
		var c := _cruisers[i]
		var from: Dictionary = crew[i]
		var dir := _vec(from.get("dir", []))
		_show(c, _vec(from.get("pos", [])), dir if dir.length() > 0.1 else Vector3.FORWARD)
		c.mode = str(from.get("mode", "patrol"))
		c.vel = _vec(from.get("vel", []))
		c.speed = float(from.get("speed", PATROL_SPEED.x))
		c.lane = float(from.get("lane", 5.0))
	_first = false
	_resume = d


func _go_on() -> void:
	var d := _resume
	_resume = {}
	if not _verdict.is_empty():
		_sentence()
	elif bool(d.get("stopped", false)):
		_open_stop(true)


static func _nums(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


static func _vec(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2])) if a.size() == 3 else Vector3.ZERO


# ---------------------------------------------------------------- test helper

## `--test-police`: a damaged car seen by a patrol (stop, pay), speeding (stop, bribe), driving off
## (chase, busted, impound), hiding in the smog (lost them, warrant), a chase over the suburbs (they
## follow you down), a manhunt bust (jail).
func _run_test(delta: float) -> void:
	_test_time += delta
	if _test_scene != "":
		_run_scene_test()
		return
	if _test_drive <= 0.0 and heat < 2:   # busted (or lost them): the drive-off step is over
		_test_drive = -99.0
	if _test_drive > -14.0 and heat >= 2:   # driving off: full throttle east, then give up and stop; log the chase
		if _test_drive > 0.0:
			Input.action_press("throttle")
		else:
			car.velocity = Vector3.ZERO
		_test_drive -= delta
		if fmod(absf(_test_drive), 1.0) < delta:
			var c := _nearest_chaser(car.global_position)
			var cp: Vector3 = (c.node as Node3D).global_position if not c.is_empty() else Vector3.ZERO
			var in_street := absf(cp.x - World.street_centre(cp.x)) < LANE + 1.0 or absf(cp.z - World.street_centre(cp.z)) < LANE + 1.0
			print("[test] chase: taxi %d km/h at x %d, nearest cruiser %.0f m away, in a street: %s, bust %.1f s" % [
				_flat_kmh(), car.global_position.x, cp.distance_to(car.global_position), in_street, _bust])
		if _test_drive <= 0.0 and _test_drive + delta > 0.0:
			Input.action_release("throttle")
	var steps := [0.5, 1.0, 9.0, 9.5, 17.0, 17.5, 33.0, 33.5, 34.0, 60.0, 60.5, 63.0, 66.0, 70.0, 74.0, 75.0, 87.0,
		88.0, 89.0, 97.0, 105.0, 113.0, 121.0, 129.0, 130.0]
	if _test_step >= steps.size() or _test_time < float(steps[_test_step]):
		return
	var lanes := Vector3(35.0, 1300.0, 35.0)
	match _test_step:
		0:
			_park(lanes)
			_log("start")
		1:
			car.set("damage", 60.0)
			_test_choice = 0
			for c in _cruisers:
				if str(c.mode) == "patrol":
					_hide(c)
			var c0: Dictionary = _cruisers[0]
			c0.mode = "patrol"
			c0.speed = 25.0
			c0.lane = 0.0
			_show(c0, lanes + Vector3(90.0, 0.0, 0.0), Vector3.LEFT)
			_log("damage 60 %, a patrol 90 m east coming this way")
		2:
			_log("after the damage stop (paid)")
			car.set("damage", 0.0)
		3:
			_test_choice = 1
			_offend("POLICE_SPEEDING", Economy.FINE_SPEEDING)
		4:
			_log("after the speeding stop (bribe tried)")
		5:
			_test_choice = 2
			_test_drive = 4.0
			_offend("POLICE_SPEEDING", Economy.FINE_SPEEDING)
		6:
			_log("after driving off and getting busted (car at floor %d)" % World.floor_at(car.global_position.y))
		7:
			_park(lanes)
			_grace = 0.0
			_offend("POLICE_HIT", Economy.FINE_HIT_COP, 2)
		8:
			_park(Vector3(35.0, 700.0, 105.0))
			_log("chase on, hiding in the smog")
		9:
			_log("after hiding in the smog")
		10:
			_park(Vector3(35.0, World.SMOG_TOP - 60.0, 35.0))
			_offend("POLICE_HIT", Economy.FINE_HIT_COP, 2)
			_log("chase on, parked 60 m under the smog top")
		11, 12, 13, 14:
			var deepest := 0.0
			var wrecks := 0
			for c in _cruisers:
				if str(c.mode) == "chase":
					deepest = maxf(deepest, World.SMOG_TOP - (c.node as Node3D).global_position.y)
				elif str(c.mode) == "wreck":
					wrecks += 1
			var n := _nearest_chaser(car.global_position)
			var d := (n.node as Node3D).global_position.distance_to(car.global_position) if not n.is_empty() else -1.0
			_log("shallow smog: deepest chaser %.0f m under the top, nearest %.0f m, falling wrecks %d, seen: %s, bust %.1f s" % [
				deepest, d, wrecks, not _seer.is_empty(), _bust])
		15:
			_park(Vector3(35.0, 30.0, World.SUBURB_Z + 400.0))
			_offend("POLICE_HIT", Economy.FINE_HIT_COP, 2)
			_log("chase on, low over the suburbs")
		16:
			var c := _nearest_chaser(car.global_position)
			var cp: Vector3 = (c.node as Node3D).global_position if not c.is_empty() else Vector3.ZERO
			_log("12 s later over the suburbs: nearest cruiser %.0f m away at %.0f m up, out of sight %.1f s" % [
				cp.distance_to(car.global_position), cp.y, _unseen])
		17:   # a chase low over the suburbs, then into the thin smog bank past the last towers
			_clear()
			_park(Vector3(35.0, 40.0, World.CITY_EDGE_Z + 300.0))   # the suburb patrols come out
		18:
			_park(Vector3(35.0, 40.0, World.CITY_EDGE_Z + 30.0))
			_offend("POLICE_HIT", Economy.FINE_HIT_COP, 2)
			_log("chase on, hiding low in the smog bank by the suburbs")
		19, 20:
			var c := _nearest_chaser(car.global_position)
			var cp: Vector3 = (c.node as Node3D).global_position if not c.is_empty() else Vector3.ZERO
			_log("smog bank: nearest cruiser %.0f m away at %.0f m up, seen: %s, out of sight %.1f s, bust %.1f s" % [
				cp.distance_to(car.global_position), cp.y, not _seer.is_empty(), _unseen, _bust])
		21:   # hovering over a roof mid-block (a roof stop): they must get up there, not circle the tower
			_clear()
			var space := get_world_3d().direct_space_state
			var spot := Vector3(70.0, 1300.0, 70.0)
			for i in 40:   # a tower centre with its roof in the Lanes
				var at := Vector3(70.0 + 70.0 * (i % 8), World.CEILING + 20.0, 70.0 + 70.0 * int(i / 8.0))
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at,
					Vector3(at.x, World.SMOG_TOP, at.z), World.LAYER_WORLD, [car.get_rid()]))
				if not hit.is_empty() and (hit.position as Vector3).y < World.CROWN_BOTTOM - 100.0:
					spot = (hit.position as Vector3) + Vector3.UP * 4.0
					break
			var roof_y := spot.y - 4.0
			_park(spot)
			_offend("POLICE_HIT", Economy.FINE_HIT_COP, 2)
			_log("chase on, hovering over a roof at %.0f m" % roof_y)
		22, 23:
			var c := _nearest_chaser(car.global_position)
			var cp: Vector3 = (c.node as Node3D).global_position if not c.is_empty() else Vector3.ZERO
			_log("roof: nearest cruiser %.0f m away, bust %.1f s" % [cp.distance_to(car.global_position), _bust])
		24:
			_park(lanes)
			_offend("POLICE_HIT", Economy.FINE_HIT_COP, 3)
			_log("manhunt, sitting still")
	_test_step += 1


## `--test-police --police-scene=smog|lanes|nap`: a chase that they lose at once (that cut-in), or a nap
## a patrol finds (stop, paid).
func _run_scene_test() -> void:
	var lanes := Vector3(35.0, 1300.0, 35.0)
	if _test_scene == "yard":
		_run_yard_test()
		return
	if _test_step == 0 and _test_time > 0.5:
		_park(lanes)
		if _test_scene == "nap":
			needs.call("nap", 1.0)
			_log("napping")
		else:
			_offend("POLICE_HIT", Economy.FINE_HIT_COP, 3 if _test_scene == "jail" else 2)
		_test_step = 1
	elif _test_step == 1 and _test_time > 4.0:
		if _test_scene == "smog":
			_park(Vector3(35.0, 700.0, 105.0))
		elif _test_scene == "edge":   # the same cut-in in the cloud bank at the city's edge
			_park(Vector3(35.0, 700.0, World.CITY_EDGE_Z + 60.0))
		if heat > 0 and _test_scene in ["arrest", "jail"]:
			_busted()
		elif heat > 0:
			_lose(true)
		_log("after %s" % _test_scene)
		_test_step = 2
	elif _test_step == 2 and _test_time > 6.0:
		_log("scene over")
		_test_step = 3


## `--police-scene=yard`: parked low beside a suburb house, off the street: the chasers must come down and bust it.
func _run_yard_test() -> void:
	if _test_step == 0 and _test_time > 0.5:
		_park(Vector3(35.0, 40.0, World.SUBURB_Z + 400.0))   # (the houses stream in)
		_test_step = 1
	elif _test_step == 1 and _test_time > 5.0:
		var from := car.global_position
		var space := get_world_3d().direct_space_state
		for i in 400:
			var at := Vector3(from.x + _rng.randf_range(-100, 100), 2.0, from.z + _rng.randf_range(-100, 100))
			if absf(at.x - World.street_centre(at.x)) < LANE + 3.0 or absf(at.z - World.street_centre(at.z)) < LANE + 3.0:
				continue
			var q := PhysicsShapeQueryParameters3D.new()
			var ball := SphereShape3D.new()
			ball.radius = 1.6
			q.shape = ball
			q.transform.origin = at
			q.collision_mask = World.LAYER_WORLD
			q.exclude = [car.get_rid()]
			if space.intersect_shape(q, 1).is_empty() and not _clear_line(at, at + Vector3(0, 0, -20)):
				_park(at)
				break
		_offend("POLICE_HIT", Economy.FINE_HIT_COP, 2)
		_log("chase on, in a yard at %v" % car.global_position)
		_test_step = 2
	elif _test_step >= 2 and _test_step < 30 and _test_time > 5.0 + _test_step:
		var c := _nearest_chaser(car.global_position)
		if not c.is_empty():
			var cp := (c.node as Node3D).global_position
			_log("yard: nearest cruiser %.0f m away at %.0f m up, seen %s, bust %.1f s" % [
				cp.distance_to(car.global_position), cp.y, not _seer.is_empty(), _bust])
		_test_step += 1


func _park(pos: Vector3) -> void:
	car.global_position = pos
	car.velocity = Vector3.ZERO


func _log(what: String) -> void:
	print("[test] %s: heat %d, money %s, warrant %s, fine %s, day %d %s" % [what, heat,
		Economy.money(state.money), Economy.money(warrant), Economy.money(fine), state.day(), state.clock_text()])
