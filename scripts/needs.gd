extends Node
## M3 survival layer: fuel, fatigue, hunger, rage, driver traits, service stations, sleep and naps,
## Crown toll, towing and the totalled car.
##
## Fuel burns faster the higher you fly (cheap in the smog, expensive in the Crown) and climbing costs
## extra. Fatigue makes the controls lag, wobble and black out. Hunger speeds up fatigue and rage.
## Rage makes passengers impatient and the car twitchy; at 100 you punch the dashboard.

const DOCK_RANGE := 22.0             # metres from a station's pad centre where flying up lands you on it
const DOCK_MAX_KMH := 60.0           # ...if you're no faster than this (flying past at speed doesn't)
const DOCK_REARM := 45.0             # a station you left lands you again only after you've been this far away
const DOCK_HINT_RANGE := 90.0        # the HUD says how to land at a station this close
const STRENGTHS :=["IRON_STOMACH", "NIGHT_OWL", "SMOOTH_TALKER", "FUEL_MISER"]
const FLAWS := ["SHORT_FUSE", "HEAVY_FOOT", "INSOMNIAC", "BIG_APPETITE"]

var car: CharacterBody3D
var state: GameState
var fares: Node
var police: Node   # set by main after the police node exists (naps can end in a stop)
var cutscenes: Node                  # the totalled-car crash scene
var services: Node3D                 # the stations' models (the pump, the capsule: StationAct)
var talk: Node                       # RideTalk: no rage outburst over someone talking

var fuel := Economy.FUEL_TANK
var fatigue := 0.0
var hunger := 0.0
var rage := 0.0
var _stomach_t := 0.0                # seconds to the next growl
var strength := ""
var flaw := ""
var at_home := false                 # in the driver's room (home.gd does the actions there)

var _prev_y := 0.0
var _left_station := {}               # the station last landed at (see _station_near)
var _out_of_fuel_said := false
var _in_crown := false
var _refuel_units := 0.0
var _refuel_cost := 0.0
var _pump: AudioStreamPlayer          # fuel pump sound while refuelling
const BREATH_HALF := 1.0             # holding V: in for this long, out for this long
const DriverBreath := preload("res://scripts/driver_breath.gd")
const BREATH_DB := -10.0             # owner: half as loud as the first try (-4)
const RAGE_CHATTER := 70.0           # rage from which the driver rages out loud ...
const CHATTER_GAP := Vector2(8.0, 15.0)   # ... every this many seconds after a line
const STOMACH_FROM := 70.0           # hunger from which the stomach growls ...
const STOMACH_GAP := Vector2(30.0, 50.0)   # ... every so many seconds
const STOMACH_DB := 6.0              # a quiet recording (peaks at -12 dB)
const GROWL := 2.7                   # s the growl lasts: the hungry line comes after it (SelfTalk)
signal punching                      # the fist is on its way (rear_view.gd swings the arm; it lands PUNCH_SWING s later)
const PUNCH_LINES := [1, 7, 10]      # DRIVER_RAGE_n after which the fist lands on the panel (sparks, Economy.PUNCH_DAMAGE; owner 2026-12-24:
									# after "Move it" and "Farewell, I swear" too)
const PUNCH_SWING := 0.5              # s the fist is on its way (= driver_punch.gd HIT)
const PUNCH_AFTER := 0.35            # s after the line
const PUNCH_EVERY := 30.0            # furious (RAGE_CHATTER+): a punch at least this often (owner 2026-12-25), 25-30 s apart
const PUNCH_LEAD := 8.0              # s from the start of the longest punch line to the fist landing
const DASH := Vector3(-0.3, 0.7, -0.75)   # over the windscreen, above the panel the fist hits (car space): the sparks seen from behind
const RAGE_LINES := 10               # DRIVER_RAGE_1..10
var _chatter_t := 2.0
var _chatter_last := 0
var _punch_last := 0
var _punch_t := -1.0                # seconds until the fist lands (-1 = no punch coming)
var _since_punch := 10.0             # furious seconds since the last punch (stands still while calm, at home, breathing)
var _growled := -1e9                 # ms: the last growl
var _calm := 0.0                     # 0..1: settled back to breathe it off
var _breath_t := -1.0               # seconds into the current calming breath (-1 = none)
var _blink := 0.0                   # seconds of black screen left (micro-sleep / blackout / sleeping)
var _nap := NAP_NONE                # a nap in the air, step by step (nap())
var _nap_chance := 0.0              # ... that a patrol finds them
var _warn_timer := 0.0
var _overlay_dark: ColorRect
var _overlay_red: ColorRect
var _test := false
var _test_time := 0.0
var _test_from := 0.0
var _test_step := 0


func _ready() -> void:
	_build_overlay()
	_prev_y = car.global_position.y
	car.connect("crashed", func(_s: float) -> void: add_rage(Economy.RAGE_CRASH))
	_test = "--test-needs" in OS.get_cmdline_user_args()
	var saved: Dictionary = state.loaded.get("needs", {})
	if not saved.is_empty():
		_from_dict(saved)
	else:
		# A new career: the traits picked in the menu (test runs: the first of each).
		strength = str(Career.pending.get("strength", STRENGTHS[0]))
		flaw = str(Career.pending.get("flaw", FLAWS[0]))


# ---------------------------------------------------------------- per frame

func _physics_process(delta: float) -> void:
	if state.over or state.paused:   # paused: a cut-in scene is playing
		return
	if not _wreck.is_empty():   # saved while the old one was going down
		_replace_car()
		return
	if _pod_due:   # saved between paying for the capsule and falling asleep
		sleep_full()
	if _test:
		_run_test(delta)
	var p := car.global_position
	var speed := Vector2(car.velocity.x, car.velocity.z).length()
	var moving := speed > 5.0

	_burn_fuel(delta, p, speed)
	_tick_body(delta, moving)
	_crown_toll(delta, p)
	_stations(delta, p, speed)
	_rules_off()
	_apply_effects(delta)
	_actions(speed)

	if float(car.get("damage")) >= 100.0:
		_totalled()

	_warn_needs(delta)


## Upstairs in the driver's room (home.gd): the clock runs, hunger and fatigue grow at half speed; nothing else does.
func home_tick(delta: float) -> void:
	_tick_body(delta, false, Economy.HOME_NEEDS_PACE)
	_rules_off()
	_warn_needs(delta)


## A banner when a need crosses into danger (again only after it has come back down); the HUD
## meter stays red while it lasts.
func _warn_needs(delta: float) -> void:
	_warn_timer -= delta
	if _warn_timer <= 0.0:
		_warn_timer = 1.0
		_warn_once("fatigue", fatigue, 85.0, 70.0, "WARN_FATIGUE")
		_warn_once("hunger", hunger, 85.0, 70.0, "WARN_HUNGER")
		_warn_once("rage", rage, 80.0, 60.0, "WARN_RAGE")


var _warned := {}
var _wreck := {}                     # the car is a total loss and the new one not here yet: {pax: with a passenger} (saved)
var _pod_due := false                # a sleep capsule is paid for but not slept in yet (saved)


## Creative mode / tutorial: what's switched off stays at its harmless value.
func _rules_off() -> void:
	if not state.rule("fuel"):
		fuel = Economy.FUEL_TANK
	if not state.rule("hunger"):
		hunger = 0.0
	if not state.rule("fatigue"):
		fatigue = 0.0
	if not state.rule("rage"):
		rage = 0.0
	if not state.rule("damage"):
		car.set("damage", 0.0)
		car.set("sonar_health", 100.0)


func _warn_once(id: String, v: float, on: float, off: float, key: String) -> void:
	if v > on and not _warned.get(id, false):
		_warned[id] = true
		state.say(tr(key), "warn", id)
	elif v < off:
		_warned[id] = false


func _burn_fuel(delta: float, p: Vector3, speed: float) -> void:
	var dy := p.y - _prev_y
	_prev_y = p.y
	if absf(dy) > 50.0:
		dy = 0.0   # teleport (reset, tow, tests): no fuel effect
	var share := speed / float(car.get("max_speed"))
	var speed_part := Economy.FUEL_AT_MAX_SPEED * (minf(share, 1.0) + maxf(share - 1.0, 0.0) * Economy.FUEL_BOOST)
	var burn := (Economy.FUEL_IDLE + speed_part) * _altitude_factor(p.y) * delta
	if dy > 0.0:
		burn += dy * Economy.FUEL_PER_CLIMB_M
	else:
		burn -= -dy * Economy.FUEL_REGEN_PER_DESCENT_M
	burn *= _trait_mult("FUEL_MISER", 0.8) * _trait_mult("HEAVY_FOOT", 1.25)
	fuel = clampf(fuel - burn, 0.0, Economy.FUEL_TANK)
	if fuel <= 0.0:
		car.set("thrust_scale", 0.25)
		car.set("sink", 3.0)
		if not _out_of_fuel_said:
			_out_of_fuel_said = true
			state.say(tr("MSG_OUT_OF_FUEL") % Economy.money(Economy.TOW_FEE), "danger", "fuel_out")
	else:
		car.set("sink", 0.0)
		_out_of_fuel_said = false


func _altitude_factor(y: float) -> float:
	if y < World.SMOG_TOP:
		return lerpf(Economy.FUEL_SMOG_FACTOR, 1.0, smoothstep(World.SMOG_TOP - 100.0, World.SMOG_TOP, y))
	return lerpf(1.0, Economy.FUEL_CROWN_FACTOR, smoothstep(World.CROWN_BOTTOM - 150.0, World.CROWN_BOTTOM, y))


func _tick_body(delta: float, moving: bool, pace := 1.0) -> void:
	var f_rate := Economy.FATIGUE_FLYING if moving else Economy.FATIGUE_IDLE
	var h := state.hour()
	if strength == "NIGHT_OWL" and (h >= 20.0 or h < 6.0):
		f_rate *= 0.6
	f_rate *= _trait_mult("INSOMNIAC", 1.3)
	if hunger > 70.0:
		f_rate *= 1.5
	fatigue = minf(100.0, fatigue + f_rate * pace * delta)
	hunger = minf(100.0, hunger + Economy.HUNGER_RATE * _trait_mult("IRON_STOMACH", 0.6) * _trait_mult("BIG_APPETITE", 1.4) * pace * delta)
	if hunger > 70.0:
		add_rage(0.3 * delta)
	if Input.is_action_pressed("breathe") and not at_home:
		rage = maxf(0.0, rage - Economy.RAGE_BREATHE * delta)
	else:
		rage = maxf(0.0, rage - Economy.RAGE_DECAY * delta)


func _crown_toll(delta: float, p: Vector3) -> void:
	var inside := p.y >= World.CROWN_BOTTOM and state.rule("tolls") and not state.has("crown")
	if inside and not _in_crown:
		state.say(tr("MSG_CROWN_TOLL") % Economy.money(Economy.CROWN_TOLL_PER_SECOND))
	_in_crown = inside
	if inside:
		state.charge(Economy.CROWN_TOLL_PER_SECOND * delta, "BANK_TOLL")


const NOD_EVERY := 30.0             # s at least between two "nodding off" notes (and yawns)
var _nod_t := 0.0
var _yawn_t := 0.0


## A micro-sleep's short black flash, explained: a small note, and a yawn if nobody is talking (owner, 2026-12-30). The red
## message is for real blackouts only.
func _nod_off() -> void:
	if _nod_t > 0.0:
		return
	_nod_t = NOD_EVERY
	state.say(tr("MSG_NODDING"))
	if _yawn_t <= 0.0 and not (talk and talk.call("busy")) \
			and not Sfx._voice_pool.any(func(p: AudioStreamPlayer) -> bool: return p.playing):
		yawn()


func _apply_effects(delta: float) -> void:
	_nod_t = maxf(0.0, _nod_t - delta)
	_yawn_t = maxf(0.0, _yawn_t - delta)
	# Fatigue: lag from 60, wobble from 70, micro-sleeps from 80, blackout at 100.
	var lag := clampf((fatigue - 60.0) / 40.0, 0.0, 1.0) * 0.8
	var wob := clampf((fatigue - 70.0) / 30.0, 0.0, 1.0) * 0.5
	wob = maxf(wob, clampf((rage - 60.0) / 40.0, 0.0, 1.0) * 0.4)
	car.set("input_lag", lag)
	car.set("wobble", wob)
	if fatigue > 80.0 and _blink <= 0.0 and randf() < (fatigue - 80.0) / 20.0 * 0.4 * delta:
		_blink = 0.35   # micro-sleep
		_nod_off()
	if fatigue >= 100.0 and _blink <= 0.0:
		_blink = 3.0
		fatigue = 92.0   # adrenaline: you come to... for now
		state.say(tr("MSG_BLACKOUT"), "danger")
	if rage >= 100.0:
		rage = 70.0
		_punch_t = PUNCH_SWING + 0.01
	if at_home:
		_blink = 0.0   # no micro-sleeps on the way through the room
	_blink = maxf(0.0, _blink - delta)
	car.set("locked", _blink > 0.0 or _nap != NAP_NONE)
	var breathing := Input.is_action_pressed("breathe")
	if float(car.get("sink")) <= 0.0:
		car.set("thrust_scale", 0.3 if breathing else 1.0)
	_breathe(delta, breathing and not at_home)
	_rage_chatter(delta)
	if _punch_t >= 0.0:   # ("Don't punch the dashboard...": breathing it off in time stops the fist)
		var was := _punch_t
		_punch_t -= delta
		if at_home or car.get("scripted") or (_breath_t >= 0.0 and was > PUNCH_SWING):   # (once it flies, it lands)
			_punch_t = -1.0
		elif was > PUNCH_SWING and _punch_t <= PUNCH_SWING:
			punching.emit()
		elif _punch_t < 0.0:
			_punch()
	_stomach(delta)
	# Screen: darker edges when tired, black during blinks, red tint when furious.
	var dark := clampf((fatigue - 60.0) / 40.0, 0.0, 1.0) * 0.35
	if _blink > 0.0:
		dark = 1.0
	_overlay_dark.color.a = move_toward(_overlay_dark.color.a, dark, delta * (6.0 if _nap == NAP_NONE else NAP_FADE))
	_nap_tick(dark)
	_overlay_red.color.a = clampf((rage - 50.0) / 50.0, 0.0, 1.0) * 0.22


## Holding "breathe": quick deep breaths, one after another: in (el/breath_in) and out
## (el/breath_out), BREATH_HALF seconds each, the driver's chest and head rising and sinking with them
## in the mirror (car.breath; driver_breath.gd), the same curve both ways. Letting go finishes the breath under way.
## It cuts whatever is being said in the cab, by anybody, and nobody starts until it's over (owner 2026-12-25).
func _breathe(delta: float, holding: bool) -> void:
	_draw_breath(delta, holding)
	_calm = move_toward(_calm, 1.0 if _breath_t >= 0.0 else 0.0,
		delta / (DriverBreath.SETTLE_IN if _breath_t >= 0.0 else DriverBreath.SETTLE_OUT))
	car.set("calming", smoothstep(0.0, 1.0, _calm))
	var driver: Node3D = car.get("driver")
	if driver:
		driver.set_meta("breath", DriverBreath.mouth(_breath_t, BREATH_HALF))
	if _breath_t >= 0.0 and talk:
		talk.call("hush")


func _draw_breath(delta: float, holding: bool) -> void:
	if _breath_t < 0.0:
		if not holding:
			return
		_breath_t = 0.0
		Sfx.play("el/breath_in" + _voice_suffix(), BREATH_DB)
	var was := _breath_t
	_breath_t += delta
	if was < BREATH_HALF and _breath_t >= BREATH_HALF:
		Sfx.play("el/breath_out" + _voice_suffix(), BREATH_DB)
	var b := smoothstep(0.0, BREATH_HALF, _breath_t) if _breath_t < BREATH_HALF \
		else 1.0 - smoothstep(BREATH_HALF, 2.0 * BREATH_HALF, _breath_t)
	car.set("breath", b)
	if _breath_t >= 2.0 * BREATH_HALF:
		_breath_t = -1.0
		car.set("breath", 0.0)
		_draw_breath(0.0, holding)   # still held: the next breath


## Furious (RAGE_CHATTER+): the driver rages to themself now and then (DRIVER_RAGE_1..10, voiced with
## screams; a male or female take by the driver's look), never the same line twice running. Quiet
## at home and while breathing it off. One plain line, then one that ends in a punch, so that the fist lands
## at least every PUNCH_EVERY s; without a word if somebody else is talking when the time is up.
func _rage_chatter(delta: float) -> void:
	if rage < RAGE_CHATTER:
		_since_punch = minf(_since_punch, 10.0)
	if rage < RAGE_CHATTER or at_home or _breath_t >= 0.0 or car.get("scripted"):
		_chatter_t = maxf(_chatter_t, 2.0)   # a moment before the first outburst
		return
	_since_punch += delta
	if _punch_t < 0.0 and _since_punch >= PUNCH_EVERY - PUNCH_SWING:
		_punch_t = PUNCH_SWING + 0.01
	if talk and talk.call("busy"):
		_chatter_t = maxf(_chatter_t, 2.0)
		return
	_chatter_t -= delta
	if _chatter_t > 0.0 or _punch_t >= 0.0:
		return
	var left := PUNCH_EVERY - PUNCH_LEAD - _since_punch   # s until the punch line has to start
	var plain: Array = range(1, RAGE_LINES + 1).filter(func(i: int) -> bool: return i != _chatter_last and i not in PUNCH_LINES)
	var n: int = plain.pick_random()
	var length := _rage_length(n)
	var punches := left < length + 4.0   # (no room for a plain line and a breather first)
	if punches:
		n = PUNCH_LINES.filter(func(i: int) -> bool: return i != _punch_last).pick_random()
		length = _rage_length(n)
		if _since_punch + length + PUNCH_AFTER + PUNCH_SWING > PUNCH_EVERY:
			return   # too late for words: the fist comes by itself
		_punch_last = n
		_punch_t = length + PUNCH_AFTER + PUNCH_SWING
		_chatter_t = length + randf_range(CHATTER_GAP.x, CHATTER_GAP.x + 2.0)
	else:
		_chatter_t = minf(length + randf_range(CHATTER_GAP.x, CHATTER_GAP.y), left)
	_chatter_last = n
	Sfx.voice(_rage_line(n), -2.0)


func _rage_line(n: int) -> String:
	return "driver_rage_%d_%s" % [n, "f" if _female() else "m"]


func _rage_length(n: int) -> float:
	var take := Sfx.voice_stream(_rage_line(n))
	return take.get_length() if take else 1.5


## The fist on the panel: the bang and sparks off the instruments.
func _punch() -> void:
	_punch_t = -1.0
	_since_punch = 0.0
	Sfx.play("own/driver_panel_hit", -3.0)
	if state.rule("damage"):
		var dmg := float(car.get("damage"))
		car.set("damage", maxf(dmg, minf(99.0, dmg + Economy.PUNCH_DAMAGE)))   # (a fist alone never totals the car)
		state.say(tr("MSG_PUNCH") % int(Economy.PUNCH_DAMAGE), "warn")
	var fx: Node = car.get("fx")
	var body: Node3D = car.call("body")
	if fx and body:   # (seen from behind too: up through the front, over the roof)
		fx.call("sparks", body.global_transform * DASH, (body.global_basis * Vector3(0.0, 1.0, 0.25)).normalized(), 70)
	var cam := get_viewport().get_camera_3d()
	if cam and cam.has_method("_on_crashed"):
		cam.call("_on_crashed", 0.25)
	(car.get("jolt") as Jolt).hit(0.0)


## Hungry (the HUNGRY line's threshold): the stomach growls at once, then every STOMACH_GAP seconds.
## Not over somebody talking, in a cut-in or at home.
func _stomach(delta: float) -> void:
	if hunger <= STOMACH_FROM:
		_stomach_t = 0.0
		return
	if at_home or car.get("scripted") or (talk and talk.call("busy")):
		return
	_stomach_t -= delta
	if _stomach_t <= 0.0:
		growl()


## The stomach growls (at once, unless it just has). Seconds until it's quiet again.
func growl() -> float:
	var since := (Time.get_ticks_msec() - _growled) / 1000.0
	if since < GROWL:
		return GROWL - since
	_growled = Time.get_ticks_msec()
	_stomach_t = randf_range(STOMACH_GAP.x, STOMACH_GAP.y)
	Sfx.play("own/driver_stomach", STOMACH_DB)
	return GROWL


## The driver yawns, in his or her own voice. Seconds until the line may follow.
func yawn() -> float:
	var line := "driver_yawn_" + ("f" if _female() else "m")
	var take := Sfx.voice_stream(line)
	if not take:
		return 0.0
	Sfx.voice(line, -2.0)
	_yawn_t = NOD_EVERY
	return take.get_length() + 0.15


## The driver's look is a woman's (Models.PEOPLE file names start with F_).
func _female() -> bool:
	return Models.is_female(Career.look)


## "f" for a woman driver's voice takes, "m" for a man's (driver_rage_*, home_*).
func voice_tag() -> String:
	return "f" if _female() else "m"


## Breathing takes: el/breath_in / breath_out, or the _f ones for a female driver.
func _voice_suffix() -> String:
	return "_f" if _female() else ""


## Fuel pumps, food stalls and sleep pods (and the garage pump at home).
func _stations(delta: float, p: Vector3, speed: float) -> void:
	var refuelling := false
	var slow := speed < 4.0
	if slow and (car.call("is_at_garage") or _on_station(p, Stations.Type.FUEL)):
		if fuel < Economy.FUEL_TANK - 0.01:
			var units := minf(Economy.REFUEL_RATE * delta, Economy.FUEL_TANK - fuel)
			var cost := units * Economy.FUEL_PRICE
			if state.spend(cost, "BANK_FUEL"):
				fuel += units
				_refuel_units += units
				_refuel_cost += cost
				refuelling = true
	if _pump == null:
		_pump = Sfx.loop("fs/fuel_pump", self)
	Sfx.steer(_pump, -2.0 if refuelling else -80.0, delta, 80.0)
	# Only the steady middle of the recording (it starts quiet and ends in a clunk).
	var at := _pump.get_playback_position()
	if at < 7.0 or at > 19.5:
		_pump.seek(randf_range(7.0, 9.0))
	if not refuelling and _refuel_units > 0.5:
		state.say(tr("MSG_REFUELED") % [Plural.n(int(_refuel_units), "WORD_UNITS"), Economy.money(_refuel_cost)])
		_refuel_units = 0.0
		_refuel_cost = 0.0


## The station under the taxi if it hovers over its pad (within 8 m above it).
func _station_here(p: Vector3) -> Dictionary:
	var st := Stations.near(p, Stations.PAD_SIZE)
	if st.is_empty():
		return {}
	var sp: Vector3 = st.pos
	var half := Stations.PAD_SIZE / 2.0 + 1.0
	if absf(p.x - sp.x) < half and absf(p.z - sp.z) < half and p.y > sp.y and p.y < sp.y + 8.0:
		return st
	return {}


## A station near enough that flying up to it lands you on it, or {}: slow enough, not from
## below the pad or from behind a wall ledge, and not the one you just left (until you've flown
## DOCK_REARM metres away from it).
func _station_near(p: Vector3) -> Dictionary:
	if not _left_station.is_empty():
		if p.distance_to(_left_station.pos) < DOCK_REARM:
			return {}
		_left_station = {}
	var st := Stations.near(p, DOCK_RANGE)
	if st.is_empty() or float(car.call("speed_kmh")) > DOCK_MAX_KMH:
		return {}
	var goal: Variant = fares.call("target") if fares else null
	if goal is Vector3 and p.distance_to(goal) < Economy.STOP_STATION_GAP:
		return {}   # pulling up to a ride stop (an old save's stop next to a pad): don't dock
	var sp: Vector3 = st.pos
	if p.y < sp.y - 2.0:
		return {}
	if st.kind == "wall" and (p - sp).dot(Stations.front_dir(st)) < -Stations.PAD_SIZE / 2.0:
		return {}
	return st


## Flying up to a station: the taxi lands on the pad in a cut-in, and there you choose to use it
## (G / Enter) or fly on (W); then it takes off again.
func _dock(st: Dictionary) -> void:
	if st.is_empty():
		return
	_left_station = st   # whatever you pick, it won't grab you again until you've flown off
	var offer := _offer(st)
	if not cutscenes:
		if offer.can:
			_serve(st)
		return
	var line: String = offer.text
	var card := {"title": offer.title, "lines": [line.left(1).to_upper() + line.substr(1)], "options": [
		{"key": "G", "text": tr("DOCK_KEYS_DO"), "enabled": offer.can},
		{"key": "W", "text": tr("DOCK_KEYS_LEAVE")}], "roof": int(st.type) == Stations.Type.FUEL}
	cutscenes.call("play_dock", Stations.landing_xf(st), Stations.takeoff_xf(st), (st.pos as Vector3),
		card, offer.can, _serve.bind(st))
	if _test:   # --test-needs: say yes once it's down
		get_tree().create_timer(3.0).timeout.connect(func() -> void: cutscenes.call("dock_choose", true))


## What a station offers right now: {title, text, can (false: only "fly on")}.
func _offer(st: Dictionary) -> Dictionary:
	var title := ""
	var text := ""
	var can := true
	match int(st.type):
		Stations.Type.FUEL:
			title = tr("SIGN_FUEL")
			var units := minf(Economy.FUEL_TANK - fuel, maxf(state.money, 0.0) / Economy.FUEL_PRICE)
			if fuel >= Economy.FUEL_TANK - 0.5:
				text = tr("MSG_TANK_FULL")
				can = false
			elif units < 0.5:
				text = tr("MSG_NO_MONEY")
				can = false
			else:
				text = tr("DOCK_FUEL") % [Plural.n(int(units), "WORD_UNITS"), Economy.money(units * Economy.FUEL_PRICE)]
		Stations.Type.FOOD:
			title = StopNames.name_text(st.name_data)
			var price := Stations.meal_price(float((st.pos as Vector3).y))
			if state.money < price:
				text = tr("MSG_NO_MONEY")
				can = false
			else:
				text = tr("DOCK_FOOD") % Economy.money(price)
		Stations.Type.POD:
			title = tr("SIGN_PODS")
			if int(fares.get("stage")) != 0:
				text = tr("MSG_NO_SLEEP_RIDE" if int(fares.get("stage")) == 2 else "DOCK_NO_SLEEP_CALL")
				can = false
			elif state.money < Economy.POD_PRICE:
				text = tr("MSG_NO_MONEY")
				can = false
			else:
				text = tr("DOCK_POD") % [Economy.SLEEP_HOURS, Economy.money(Economy.POD_PRICE)]
	return {"title": title, "text": text, "can": can}


## What a station does once the taxi is down on its pad.
func _serve(st: Dictionary) -> void:
	match int(st.type):
		Stations.Type.FUEL:
			var units := Economy.FUEL_TANK - fuel
			var cost := minf(units * Economy.FUEL_PRICE, maxf(state.money, 0.0))
			units = cost / Economy.FUEL_PRICE
			if units < 0.5:
				state.say(tr("MSG_NO_MONEY"))
				return
			state.spend(cost, "BANK_FUEL")
			fuel += units
			# On the pad as long as the pump takes (a few litres: a moment, an empty tank: ~5 s).
			var hold := clampf(units / Economy.REFUEL_RATE * Economy.DOCK_REFUEL_SCALE, 1.2, 6.0)
			state.advance_minutes(units / Economy.REFUEL_RATE * Economy.GAME_MINUTES_PER_SECOND)
			state.save_game()
			var told := func() -> void:
				state.say(tr("MSG_REFUELED") % [Plural.n(int(units), "WORD_UNITS"), Economy.money(cost)])
			if not _act_there(st, told, hold, [units, cost]):
				Sfx.play("fs/fuel_pump", -4.0, 1.0, "Effects", 7.0, hold)
				if cutscenes:
					cutscenes.call("dock_hold", hold)
				told.call()
		Stations.Type.FOOD:
			_eat(st)
		Stations.Type.POD:
			if state.spend(Economy.POD_PRICE, "BANK_POD"):
				_pod_due = true
				state.save_game()
				# Out to black, the hours pass (the light changes) while it's dark, back in.
				var rest := func() -> void: sleep_full()
				if _act_there(st, rest):
					pass
				elif cutscenes:
					cutscenes.call("dock_hold", 3.4, true, rest)
				else:
					_blink = 1.5
					rest.call()


## The driver gets out and does it themselves (StationAct), `effect` once they are back. False: no such scene here.
func _act_there(st: Dictionary, effect: Callable, pump_time := 2.0, bill := [0.0, 0.0]) -> bool:
	if not cutscenes or not services or not Models.ENABLED or (car.get("front_doors") as Array).is_empty():
		return false
	var parts: Dictionary = services.call("parts", st)
	if parts.is_empty() and int(st.type) != Stations.Type.FOOD:
		return false
	cutscenes.call("dock_act", StationAct.new(car, Stations.landing_xf(st), int(st.type), parts, Career.look, pump_time, bill), effect)
	return true


func _on_station(p: Vector3, type: int) -> bool:
	var st := _station_here(p)
	return not st.is_empty() and int(st.type) == type


func _actions(_speed: float) -> void:
	if at_home:
		return
	var p := car.global_position
	var slow := float(car.call("speed_kmh")) < 15.0
	if not car.call("is_at_garage") and not car.get("scripted"):
		var st := _station_near(p)
		if not st.is_empty():
			_dock(st)
	if Input.is_action_just_pressed("sleep") and _nap == NAP_NONE and _may_sleep():
		if slow:
			_sleep()
		else:   # it stops by itself first: an exhausted driver's wobble alone kept it too fast for a nap (owner, 2026-12-30)
			car.set("settling", true)
			_settle_t = SETTLE_TIME
			state.say(tr("MSG_SETTLING"))
	elif bool(car.get("settling")):
		_settle_t -= get_physics_process_delta_time()
		if _settle_t <= 0.0 or AWAKE.any(func(a: String) -> bool: return Input.is_action_just_pressed(a)):
			car.set("settling", false)   # (flew on instead)
		elif slow:
			car.set("settling", false)
			_sleep()
	if Input.is_action_just_pressed("tow") and fuel <= 0.0:
		_tow()


func _eat(st: Dictionary) -> void:
	var price := Stations.meal_price(float((st.pos as Vector3).y))
	if not state.spend(price, "BANK_FOOD"):
		state.say(tr("MSG_NO_MONEY"))
		return
	hunger = 0.0
	rage = maxf(0.0, rage - 10.0)
	state.save_game()
	var told := func() -> void: state.say(tr("MSG_ATE") % [StopNames.name_text(st.name_data), Economy.money(price)])
	if not _act_there(st, told):
		told.call()


const SETTLE_TIME := 12.0            # s to come to a stop after Z, else it's forgotten
const AWAKE := ["throttle", "strafe_left", "strafe_right", "climb", "descend"]   # pressed meanwhile: they'd rather fly on
var _settle_t := 0.0


## Z always gets an answer: why not, or true.
func _may_sleep() -> bool:
	if int(fares.get("stage")) != 0:
		if int(fares.get("stage")) == 2:
			state.say(tr("MSG_NO_SLEEP_RIDE"))
		else:   # only on the way to the pickup: nobody on board yet
			state.say(tr("MSG_NO_SLEEP_CALL") % Economy.money(Economy.CALL_OFF_FEE))
		return false
	if car.call("is_at_garage") or _on_station(car.global_position, Stations.Type.POD):
		return true
	if police and int(police.get("heat")) > 0:
		state.say(tr("MSG_NO_NAP_POLICE"))
		return false
	if fuel <= 0.0 and float(car.call("speed_kmh")) >= 15.0:   # (sinking: it can't stop)
		state.say(tr("MSG_OUT_OF_FUEL") % Economy.money(Economy.TOW_FEE), "danger", "fuel_out")
		return false
	return true


func _sleep() -> void:
	if not _may_sleep():   # (it may have changed while the taxi was stopping)
		return
	var p := car.global_position
	if car.call("is_at_garage") or _on_station(p, Stations.Type.POD):
		if not car.call("is_at_garage") and not state.spend(Economy.POD_PRICE, "BANK_POD"):
			state.say(tr("MSG_NO_MONEY"))
			return
		_blink = 1.5
		sleep_full()
		return
	else:
		# A nap in the air: half the rest, and a patrol may find you (a police stop: pay, bribe, drive off).
		nap(Economy.NAP_POLICE_CHANCE_CROWN if p.y >= World.CROWN_BOTTOM else Economy.NAP_POLICE_CHANCE)


enum {NAP_NONE, NAP_OFF, NAP_ON, NAP_WOKEN}   # dozing off (fading out), awake (fading in), awake with a patrol outside
const NAP_FADE := 1.6               # screen fade, 1/s


## Doze off in the air: the picture fades out, the hours pass in the dark, and only then does a patrol turn up (`chance`):
## the driver wakes to it already there, and the stop opens once the picture is back (owner, 2026-12-25).
func nap(chance: float) -> void:
	if _nap != NAP_NONE:
		return
	_nap = NAP_OFF
	_nap_chance = chance
	_blink = 60.0   # (dark until _nap_tick has seen it through)


func _nap_tick(dark: float) -> void:
	var a := _overlay_dark.color.a
	if _nap == NAP_OFF and a >= 0.999:
		fatigue *= 1.0 - Economy.NAP_RESTORE
		hunger = minf(100.0, hunger + 12.0)
		state.advance_minutes(Economy.NAP_HOURS * 60.0)
		_blink = 0.8
		if police and randf() < _nap_chance and police.call("nap_found"):
			_nap = NAP_WOKEN
		else:
			_nap = NAP_ON
			state.say(tr("MSG_NAP_OK") % Economy.NAP_HOURS)
		state.save_game()
	elif _nap >= NAP_ON and _blink <= 0.0 and a <= dark + 0.02:
		var woken := _nap == NAP_WOKEN
		_nap = NAP_NONE
		if woken:
			police.call("nap_stop")


## A full night's sleep (home bed, garage, sleep pod).
func sleep_full() -> void:
	_pod_due = false
	fatigue = 0.0
	hunger = minf(100.0, hunger + 25.0)
	state.say(tr("MSG_SLEPT") % Economy.SLEEP_HOURS)
	state.advance_minutes(Economy.SLEEP_HOURS * 60.0)
	state.save_game()


## The driver's room: tea from the teapot.
func home_tea() -> void:
	fatigue = maxf(0.0, fatigue - Economy.HOME_TEA_FATIGUE)
	rage = maxf(0.0, rage - Economy.HOME_TEA_RAGE)
	state.advance_minutes(Economy.HOME_TEA_MINUTES)
	state.say(tr("MSG_HOME_TEA"))


## Breathing at the window.
func home_breathe() -> void:
	rage = maxf(0.0, rage - home_breathe_rage())
	state.advance_minutes(Economy.HOME_BREATHE_MINUTES)
	state.say(tr("MSG_HOME_BREATHE"))


static func home_breathe_rage() -> float:
	return Economy.RAGE_BREATHE * 2.0 * BREATH_HALF * Economy.HOME_BREATHS


## A snack from the fridge (false: no money for it).
func home_snack() -> bool:
	if not state.spend(Economy.HOME_SNACK_PRICE, "BANK_SNACK"):
		state.say(tr("MSG_NO_MONEY"))
		return false
	hunger = maxf(0.0, hunger - Economy.HOME_SNACK_HUNGER)
	state.advance_minutes(Economy.HOME_SNACK_MINUTES)
	state.say(tr("MSG_HOME_SNACK") % Economy.money(Economy.HOME_SNACK_PRICE))
	return true


## Zoning out in front of the TV.
func home_tv() -> void:
	rage = maxf(0.0, rage - Economy.HOME_TV_RAGE)
	state.advance_minutes(Economy.HOME_TV_MINUTES)
	state.say(tr("MSG_HOME_TV"))


## The car is parked in the home garage while the driver is upstairs: fill it up (as far as the
## money goes). The car is out of reach from upstairs, so the pump can't run on its own.
func refuel_full() -> void:
	var units := minf(Economy.FUEL_TANK - fuel, maxf(state.money, 0.0) / Economy.FUEL_PRICE)
	if units < 0.5:
		return
	var cost := units * Economy.FUEL_PRICE
	state.spend(cost, "BANK_FUEL")
	fuel += units
	state.say(tr("MSG_REFUELED") % [Plural.n(int(units), "WORD_UNITS"), Economy.money(cost)])


func _tow() -> void:
	state.charge(Economy.TOW_FEE, "BANK_TOW")
	fares.call("abort_ride")
	car.call("reset_car")
	fares.call("moved")
	_prev_y = car.global_position.y
	fuel = 25.0
	state.say(tr("MSG_TOWED") % Economy.money(Economy.TOW_FEE), "warn")
	state.save_game()


## The car falls burning (cut-in), then the leasing company's replacement waits at their depot.
func _totalled() -> void:
	CareerStats.count(state.stats, "wrecks")
	state.debt += Economy.TOTALLED_DEBT   # owed to the leasing company, not a bank transaction (HUD zone A shows it)
	car.set("damage", 0.0)   # (the wreck keeps its stains and cracks until it's swapped)
	var with_pax: bool = int(fares.get("stage")) == 2 and state.rule("lease")   # a passenger went down with it
	if with_pax:
		state.debt += Economy.PAX_FINE_WRECK
	_wreck = {"pax": with_pax}
	fares.call("abort_ride")
	add_rage(30.0)
	# Furious, but not at 100: that would punch the dashboard (+5 % damage) on the brand-new car
	# the moment the scene ends.
	rage = minf(rage, 85.0)
	state.save_game()
	if cutscenes:
		cutscenes.call("play_crash", _replace_car)
	else:
		_replace_car()


func _replace_car() -> void:
	var with_pax: bool = _wreck.get("pax", false)
	_wreck = {}
	car.call("new_car")   # waits inside the depot garage
	fares.call("moved")
	_prev_y = car.global_position.y
	fuel = Economy.FUEL_TANK   # a brand-new car from the leasing depot comes with a full tank
	state.say(tr("MSG_TOTALLED") % [Economy.money(Economy.TOTALLED_DEBT), tr("LEASE_NAME"), car.get("plate"), World.LEASE_FLOOR], "danger")
	if with_pax:
		state.say(tr("MSG_PAX_FINE_WRECK") % Economy.money(Economy.PAX_FINE_WRECK), "danger", "pax_fine")
	state.save_game()
	if cutscenes and not state.over:   # straight on from the black screen: it flies out of the garage
		cutscenes.call("play_leave_garage", World.garage_xf(World.LEASE_PAD_Y, -1.0, false),
			World.garage_xf(World.LEASE_PAD_Y, -1.0, true), true, Callable(), "wreck")


# ---------------------------------------------------------------- used by other systems

func add_rage(amount: float) -> void:
	if not state.rule("rage"):
		return
	rage = minf(100.0, rage + amount * _trait_mult("SHORT_FUSE", 1.6))


## Called by Fares after each ride.
func on_ride_result(stars: int, tip: float) -> void:
	if tip <= 0.0:
		add_rage(Economy.RAGE_NO_TIP)
	if stars <= 2:
		add_rage(Economy.RAGE_BAD_RATING)


## How fast passenger patience drains (rage and traits).
func patience_multiplier() -> float:
	var m := 1.0 + clampf((rage - 60.0) / 40.0, 0.0, 1.0) * 0.5
	return m * _trait_mult("SMOOTH_TALKER", 0.8)


func _trait_mult(id: String, value: float) -> float:
	return value if strength == id or flaw == id else 1.0


## For the HUD meters: 0 fine, 1 warning (effects start), 2 danger (same thresholds as _apply_effects).
func level_of(what: String) -> int:
	match what:
		"fuel":
			return _level(100.0 - fuel, 75.0, 90.0)
		"fatigue":
			return _level(fatigue, 60.0, 80.0)
		"hunger":
			return _level(hunger, 70.0, 85.0)
		"rage":
			return _level(rage, 60.0, 80.0)
	return 0


static func _level(v: float, warn: float, danger: float) -> int:
	return 2 if v >= danger else (1 if v >= warn else 0)


## What the driver can do about their state right now, for the HUD's key prompts:
## [{key ("" = no key), text, prio (lower first)}].
func prompts() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if at_home:
		return out   # the room shows its own choices
	var p := car.global_position
	var on_ride := int(fares.get("stage")) != 0
	if fuel <= 0.0:
		out.append({"key": "T", "text": tr("PROMPT_TOW") % Economy.money(Economy.TOW_FEE), "prio": 0})
	if rage > 70.0:
		out.append({"key": "V", "text": tr("PROMPT_BREATHE"), "prio": 2})
	if car.call("is_at_garage"):
		out.append({"key": "Z", "text": tr("PROMPT_SLEEP") % Economy.SLEEP_HOURS, "prio": 3})
	else:
		var st := Stations.near(p, DOCK_HINT_RANGE)
		if not st.is_empty():
			var text := ""
			match int(st.type):
				Stations.Type.FUEL:
					text = tr("HINT_FUEL") % Economy.money(Economy.FUEL_PRICE * 10.0)
				Stations.Type.FOOD:
					text = tr("HINT_FOOD") % [StopNames.name_text(st.name_data), Economy.money(Stations.meal_price(float((st.pos as Vector3).y)))]
				Stations.Type.POD:
					text = tr("HINT_POD") % Economy.money(Economy.POD_PRICE)
			out.append({"key": "", "text": text, "prio": 4})
		if fatigue > 70.0 and not on_ride:
			out.append({"key": "Z", "text": tr("PROMPT_NAP") % Economy.NAP_HOURS, "prio": 3})
	if hunger > 70.0:
		out.append({"key": "", "text": tr("HINT_HUNGRY") % nearest_text(Stations.Type.FOOD), "prio": 5})
	return out


## "↑ 420 m · floor 198": which way (relative to the taxi's nose), how far the nearest station of a
## type is and on which floor.
func nearest_text(type: int) -> String:
	var p := car.global_position
	var st := Stations.nearest(type, p)
	if st.is_empty():
		return "—"
	var sp: Vector3 = st.pos
	return "%s %s · %s" % [direction_arrow(sp), Economy.distance(Vector2(sp.x - p.x, sp.z - p.z).length()),
		floor_text(sp)]


## "▲ floor 186": the target's floor, with ▲ / ▼ if it's above / below the taxi's floor.
func floor_text(to: Vector3) -> String:
	var mine := World.floor_at(car.global_position.y)
	var theirs := World.floor_at(to.y)
	var mark := "▲ " if theirs > mine else ("▼ " if theirs < mine else "")
	return mark + tr("FLOOR_SHORT") % theirs


## ▲ ahead, ▼ behind, ◀ left, ▶ right of the taxi's nose (flat; floor_text says up or down).
func direction_arrow(to: Vector3) -> String:
	var xf := car.global_transform
	var d := to - xf.origin
	var fwd := -xf.basis.z
	var right := xf.basis.x
	var f := d.x * fwd.x + d.z * fwd.z
	var r := d.x * right.x + d.z * right.z
	if absf(f) >= absf(r):
		return "▲" if f >= 0.0 else "▼"
	return "▶" if r > 0.0 else "◀"


func in_crown() -> bool:
	return _in_crown


# ---------------------------------------------------------------- test helper

## `--test-needs`: refuel at a real pump, eat at a real stall, sleep at home, nap in the air,
## run out of fuel and get towed, total the car. Prints each result.
## `--needs-at=fuel|food|pod` goes to that station only (film it with --write-movie; `--needs-skip` = skips the scene).
func _run_test(delta: float) -> void:
	_test_time += delta
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--needs-at="):
			if _test_step == 0 and _test_time > 0.5:
				_test_step = 1
				fuel = 40.0
				hunger = 80.0
				fatigue = 70.0
				var to := Stations.takeoff_xf(Stations.nearest({"fuel": Stations.Type.FUEL, "food": Stations.Type.FOOD}.get(
					a.get_slice("=", 1), Stations.Type.POD), car.global_position))
				_park(to.origin - to.basis.z * 2.0)
				_log("at a station")
				_test_from = Time.get_ticks_msec() / 1000.0
				_dock(_station_near(car.global_position))
				if "--needs-skip" in OS.get_cmdline_user_args():   # Enter in the middle of the scene
					for down: bool in [true, false]:
						var e := InputEventAction.new()
						e.action = "confirm"
						e.pressed = down
						get_tree().create_timer(9.0 if down else 9.2).timeout.connect(Input.parse_input_event.bind(e))
			elif _test_step == 1:
				_test_step = 2
				_log("after it (%.1f s, driver out: %s, door %.2f)" % [Time.get_ticks_msec() / 1000.0 - _test_from, car.get("driver_away"),
					(car.get("front_doors") as Array)[1].rotation.y])
			return
	var steps := [0.5, 1.0, 3.5, 4.0, 4.6, 5.0, 5.6, 6.0, 9.0, 9.4, 10.0, 10.6, 11.2, 11.8]
	if _test_step >= steps.size() or _test_time < float(steps[_test_step]):
		return
	var p := car.global_position
	match _test_step:
		0:
			_log("start")
		1:
			fuel = 40.0
			var st := Stations.nearest(Stations.Type.FUEL, p)
			var xf := Stations.takeoff_xf(st)
			_park(xf.origin - xf.basis.z * 2.0)   # in the street in front of the pad, then G
			_log("next to a %s fuel station at floor %d (fuel set to 40)" % [st.kind, World.floor_at(st.pos.y)])
			_dock(_station_near(car.global_position))
		2:
			_log("after refuelling")
		3:
			hunger = 80.0
			var st2 := Stations.nearest(Stations.Type.FOOD, p)
			var xf2 := Stations.takeoff_xf(st2)
			_park(xf2.origin)
			_dock(_station_near(car.global_position))
		4:
			_log("after eating")
		5:
			fatigue = 90.0
			car.call("place", World.garage_xf(World.HOME_PAD_Y, 1.0, false))
			_prev_y = car.global_position.y
			_sleep()
		6:
			_log("after sleeping at home")
		7:
			fatigue = 80.0
			_park(Vector3(35, 1300, 35))
			_sleep()
		8:
			_log("after a nap in the Lanes")
		9:
			fuel = 0.0
		10:
			_log("out of fuel (thrust %.2f, sink %.1f)" % [car.get("thrust_scale"), car.get("sink")])
			_tow()
		11:
			_log("after tow")
			car.set("damage", 100.0)
		12:
			_log("after totalling the car")
			rage = 100.0
		13:
			_log("after rage 100 (damage now %d%%)" % int(car.get("damage")))
			print("[test] needs test done")
	_test_step += 1


func _park(pos: Vector3) -> void:
	car.global_position = pos
	car.velocity = Vector3.ZERO
	_prev_y = pos.y


func _log(what: String) -> void:
	print("[test] %s: money %s, fuel %.0f, fatigue %.0f, hunger %.0f, rage %.0f, day %d %s" % [
		what, Economy.money(state.money), fuel, fatigue, hunger, rage, state.day(), state.clock_text()])


# ---------------------------------------------------------------- UI and saving

func _build_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 3
	add_child(layer)
	_overlay_red = ColorRect.new()
	_overlay_red.color = Color(0.8, 0.0, 0.0, 0.0)
	_overlay_red.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay_red.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_overlay_red)
	_overlay_dark = ColorRect.new()
	_overlay_dark.color = Color(0, 0, 0, 0)
	_overlay_dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_overlay_dark)


func to_dict() -> Dictionary:
	return {"fuel": fuel, "fatigue": fatigue, "hunger": hunger, "rage": rage,
		"strength": strength, "flaw": flaw, "wreck": _wreck, "pod_due": _pod_due}


func _from_dict(d: Dictionary) -> void:
	fuel = float(d.get("fuel", Economy.FUEL_TANK))
	fatigue = float(d.get("fatigue", 0.0))
	hunger = float(d.get("hunger", 0.0))
	rage = float(d.get("rage", 0.0))
	strength = str(d.get("strength", STRENGTHS[0]))
	_wreck = d.get("wreck", {})
	_pod_due = bool(d.get("pod_due", false))
	flaw = str(d.get("flaw", FLAWS[0]))
