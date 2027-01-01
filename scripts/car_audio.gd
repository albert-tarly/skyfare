class_name CarAudio
extends Node
## The taxi's sounds (child of the car, made in Car._ready):
## - engine: a soft sci-fi hover hum + a quiet rattly rumble, pitch and volume follow speed and throttle;
##   boost lifts it, an empty tank chokes it, a wreck or the driver at home silences it;
## - thruster hiss on strafe / climb / descend, a whoosh when boost kicks in, air-brake hiss;
## - impacts in three strengths (Car.crashed: a sharp metal clank, a car crash with glass), a scrape loop while sliding along walls (Car.scraped);
## - wind (gusty) rising with speed, blowing all the time up in the Crown;
## - warnings: damage alarm from 70 %, low-fuel beep under 25 %, the engine dying when the tank is empty.
## Cut-in scenes keep the engine going (speed then comes from how the car moves).

var car: CharacterBody3D
var needs: Node                       # fuel (set by main)
var home: Node                        # silent while the driver is upstairs (set by main)

const ALARM_AT := 70.0                # damage %
const ALARM_REPEAT := 25.0            # s, while still damaged
const LOW_FUEL := 25.0
const FUEL_REPEAT := 20.0

var _turbine: AudioStreamPlayer
var _rumble: AudioStreamPlayer
var _hiss: AudioStreamPlayer
var _scrape: AudioStreamPlayer
var _wind: AudioStreamPlayer
var _prev_pos := Vector3.ZERO
var _speed := 0.0
var _scrape_left := 0.0
var _was_boosting := false
var _alarm_wait := 0.0
var _alarm_level := 0                 # 0 fine, 1 >= 70 %, 2 >= 90 %
var _fuel_wait := 0.0
var _low_fuel := false
var _empty := false
var _last_impact := 0
var _cough := 0.0                     # empty tank: time left in the current engine cut-out
var _cough_wait := 0.0


func _ready() -> void:
	_turbine = Sfx.loop("fs/engine_hum", self)
	_rumble = Sfx.loop("fs/engine_rumble", self)
	_hiss = Sfx.loop("fs/thrust_hiss", self)
	_scrape = Sfx.loop("fs/scrape_loop", self)
	_wind = Sfx.loop("fs/wind_gusty", self)
	car.connect("crashed", _on_crashed)
	car.connect("scraped", _on_scraped)
	car.connect("splashed", _on_splashed)
	car.connect("brushed", _on_brushed)
	_prev_pos = car.global_position


func _physics_process(delta: float) -> void:
	var p := car.global_position
	var moved := p.distance_to(_prev_pos) / maxf(delta, 0.001)
	_prev_pos = p
	var scripted: bool = car.get("scripted")
	var v := moved if scripted else car.velocity.length()
	if v > 400.0:
		v = _speed   # teleport (placing the car, tow): no jump in the engine note
	_speed = lerpf(_speed, v, 1.0 - exp(-8.0 * delta))

	var at_home: bool = home != null and bool(home.get("inside"))
	var wrecked: bool = float(car.get("damage")) >= 100.0 or bool(car.get_meta("burning", false))
	var thrust: float = car.get("thrust_scale")
	var c: Vector3 = Vector3.ZERO if scripted or bool(car.get("locked")) else car.get("controls")
	var boosting: bool = car.get("boosting") and not scripted
	var share := clampf(_speed / float(car.get("max_speed")), 0.0, 1.8)

	# Engine: idle hum at rest, rising whine with speed; pushing the controls adds a little bite.
	var push := clampf(absf(c.x) * 0.7 + absf(c.y) * 0.4 + absf(c.z) * 0.5, 0.0, 1.0)
	var choke := clampf((thrust - 0.25) / 0.75, 0.0, 1.0)   # 0 = out of fuel
	# Well under the file's own pitch (owner asked twice for it deeper).
	var pitch := lerpf(0.3, 0.47, minf(share, 1.0)) + maxf(share - 1.0, 0.0) * 0.12 + push * 0.025
	pitch *= lerpf(0.62, 1.0, choke)   # empty tank: the note sags right down
	if boosting:
		pitch += 0.04
	_turbine.pitch_scale = lerpf(_turbine.pitch_scale, pitch, 1.0 - exp(-6.0 * delta))
	_rumble.pitch_scale = lerpf(_rumble.pitch_scale, 0.8 + minf(share, 1.4) * 0.25, 1.0 - exp(-4.0 * delta))
	var on := not at_home and not wrecked
	# Soft hum (owner: the first-pass turbine was too loud and grating); the rattle stays well under it.
	var engine_db := lerpf(-20.0, -12.0, minf(share, 1.0)) + push * 2.0 + (2.0 if boosting else 0.0) - (1.0 - choke) * 4.0
	var rumble_db := lerpf(-25.0, -18.0, minf(share, 1.0)) + push * 2.0
	# Empty tank: the engine coughs and cuts out every few moments instead of running smoothly.
	var empty := choke < 0.05 and on
	if empty:
		_cough_wait -= delta
		_cough -= delta
		if _cough_wait <= 0.0:
			_cough = randf_range(0.25, 0.7)
			_cough_wait = _cough + randf_range(0.4, 1.3)
			Sfx.play(Sfx.variant("k/impactPlate_light_", 5), -16.0, randf_range(0.5, 0.65))   # a dull knock as it chokes
		if _cough > 0.0:
			engine_db = -60.0
			rumble_db = -50.0
	Sfx.steer(_turbine, engine_db if on else -80.0, delta, 160.0 if empty else 40.0)
	Sfx.steer(_rumble, rumble_db if on else -80.0, delta, 160.0 if empty else 40.0)

	# Thruster hiss: strafing, climbing / descending, and the quick grid turns (A/D).
	var turning := 0.0 if scripted else clampf(absf(float(car.get("_yaw_rate"))) / 3.0, 0.0, 1.0)
	var side := clampf(absf(c.y) + absf(c.z), 0.0, 1.0)
	# Strafe / climb kept low and soft (owner: it sounded like a drill at the first-pass level);
	# a turn is short, so its puff comes in fast and clearly louder.
	var hiss_db := maxf(lerpf(-45.0, -21.0, side), lerpf(-45.0, -11.0, turning))
	_hiss.pitch_scale = 0.72 + maxf(side, turning) * 0.12 + (0.1 if boosting else 0.0)
	Sfx.steer(_hiss, hiss_db if on else -80.0, delta, 240.0 if turning > 0.05 else 60.0)

	# Wind (gusty): the file is very quiet (~-31 dB RMS), so it's lifted well over 0 dB. Rises with
	# speed; up in the open Crown it blows even when hovering still, and harder with speed.
	var crown := smoothstep(World.CROWN_BOTTOM - 60.0, World.CROWN_BOTTOM + 60.0, p.y)
	var rush := clampf((_speed - 15.0) / 70.0, 0.0, 1.0)
	var wind_db := maxf(lerpf(-30.0, 3.0, rush), lerpf(-80.0, 2.0, crown)) + crown * rush * 6.0
	Sfx.steer(_wind, minf(wind_db, 11.0) if not at_home else -80.0, delta, 30.0)

	# Scraping along a wall.
	_scrape_left -= delta
	Sfx.steer(_scrape, -7.0 if _scrape_left > 0.0 else -80.0, delta, 120.0)

	if not scripted and on:
		if boosting and not _was_boosting:
			Sfx.play(Sfx.variant("k/thrusterFire_", 3), -9.0, 1.1, "Effects", 0.0, 1.0)
		if Input.is_action_just_pressed("brake") and _speed > 15.0:
			Sfx.play("fs/brake_air", -14.0, randf_range(0.95, 1.1), "Effects", 0.05, 0.9)
	_was_boosting = boosting
	_warnings(delta, at_home, wrecked)


func _warnings(delta: float, at_home: bool, wrecked: bool) -> void:
	# Damage alarm: when it crosses 70 % and 90 %, then now and then while it stays that bad.
	var dmg: float = car.get("damage")
	var level := 2 if dmg >= 90.0 else (1 if dmg >= ALARM_AT else 0)
	_alarm_wait -= delta
	if level > _alarm_level or (level > 0 and _alarm_wait <= 0.0):
		if not at_home and not wrecked:
			Sfx.play("fs/alarm_damage", -2.0 if level == 1 else 1.0, 1.0, "Effects", 0.0, 2.6)
		_alarm_wait = ALARM_REPEAT
	_alarm_level = level

	if needs == null:
		return
	var fuel: float = needs.get("fuel")
	_fuel_wait -= delta
	var low := fuel < LOW_FUEL and fuel > 0.0
	if low and (not _low_fuel or _fuel_wait <= 0.0) and not at_home:
		Sfx.play("fs/beep_fuel", -8.0, 1.0, "Effects", 0.0, 1.6)
		_fuel_wait = FUEL_REPEAT
	_low_fuel = low
	var empty := fuel <= 0.0
	if empty and not _empty and not at_home:
		Sfx.play("fs/engine_die", 0.0, 0.85)
	_empty = empty


const CRASH_DB := -2.5   # crash + hard crash: owner asked for 25 % quieter (20*log10(0.75))


func _on_crashed(strength: float) -> void:
	_last_impact = Time.get_ticks_msec()
	if strength < 0.3:   # bump: the sharp clank, a bit higher
		Sfx.play("fs/impact_light", -11.0, randf_range(1.0, 1.15))
	elif strength < 0.65:   # crash: the clank, lower and louder, with the start of the big crash under it
		Sfx.play("fs/impact_light", CRASH_DB, randf_range(0.8, 0.92))
		Sfx.play("fs/impact_hard", CRASH_DB - 8.0, randf_range(1.0, 1.1), "Effects", 0.0, 0.7)
	else:   # hard crash: the full car crash with breaking glass
		Sfx.play("fs/impact_hard", CRASH_DB, randf_range(0.92, 1.02))
		Sfx.play("fs/impact_light", CRASH_DB - 4.0, randf_range(0.75, 0.85))


## The hull hits the sea: a splash, louder the harder it went in (strength ~ m/s).
func _on_splashed(strength: float) -> void:
	var k := clampf(strength / 30.0, 0.0, 1.0)
	Sfx.play("el/water_splash", lerpf(-14.0, -3.0, k), randf_range(0.95, 1.08) - k * 0.1)


## Off a hedge or a bush (branches) or a lawn (grass), nothing else to hear.
func _on_brushed(strength: float, green: bool) -> void:
	Sfx.play("el/soft_bush" if green else "el/soft_lawn", lerpf(-16.0, -3.0, sqrt(strength)), randf_range(0.9, 1.12))


func _on_scraped(strength: float) -> void:
	_scrape_left = 0.18
	_scrape.pitch_scale = clampf(0.85 + strength * 0.8, 0.85, 1.25)
	# A light knock now and then when it actually bumps (not every spark).
	var now := Time.get_ticks_msec()
	if strength > 0.12 and now - _last_impact > 350:
		_last_impact = now
		Sfx.play(Sfx.variant("k/impactMetal_light_", 5), -14.0 + strength * 10.0, randf_range(0.9, 1.15))
