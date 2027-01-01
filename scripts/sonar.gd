class_name Sonar
extends Node
## Sonar: press R (gamepad Y) to send a red ring rippling out from the taxi.
## Surfaces light up as the ring passes, even inside the smog, then fade.
## Every world material gets `Sonar.overlay()` as its next pass so the ring can draw on it.
##
## Hard crashes damage it (car.sonar_health, see Car._check_impacts), and the garage repair fixes it:
## - 70-100 %: works fully;
## - below 70 %: shorter reach, the ring breaks up into flickering patches, slower to recharge;
## - below 30 %: also misfires now and then (nothing comes out);
## - 0 %: offline. Limp home blind.
##
## It comes with the Smog Permit, and the depot sells the auto-sonar: pings by itself in the smog, R held switches it (permits.gd).

@export var cooldown := 1.6

const FULL_RANGE := 200.0
const MIN_RANGE := 45.0                   # reach just before it dies
const DAMAGED := 70.0
const FAILING := 30.0
const MISFIRE_CHANCE := 0.35
const AUTO_EVERY := 2.5                   # s between the auto-sonar's pings in the smog
const HOLD := 0.6                         # s the key is held to switch the auto-sonar off / on

var car: Node3D
var state: GameState

static var _overlay: ShaderMaterial

var pings := 0                            # pings sent (the tutorial waits for one)
var _time := -1.0
var _cooldown_left := 0.0
var _auto_left := 0.0
var _held := -1.0                         # s the key has been down, -1 = up or already used
var _band := 0                            # 0 ok, 1 damaged, 2 failing, 3 offline (for the warnings)


static func overlay() -> ShaderMaterial:
	if _overlay == null:
		_overlay = ShaderMaterial.new()
		_overlay.shader = load("res://shaders/sonar_pass.gdshader")
	return _overlay


## Adds the sonar overlay as a next pass to a material (used for all world geometry).
static func apply(mat: Material) -> void:
	if mat and mat.next_pass == null:
		mat.next_pass = overlay()


## 0 ok, 1 damaged, 2 failing, 3 offline.
static func band_of(health: float) -> int:
	if health <= 0.0:
		return 3
	if health < FAILING:
		return 2
	return 1 if health < DAMAGED else 0


func _ready() -> void:
	RenderingServer.global_shader_parameter_set("sonar_time", -1.0)
	_band = band_of(_health())


func _health() -> float:
	return float(car.get("sonar_health")) if car else 100.0


func _process(delta: float) -> void:
	_cooldown_left -= delta
	var h := _health()
	var b := band_of(h)
	if b > _band and state:
		state.say(tr(["", "MSG_SONAR_DAMAGED", "MSG_SONAR_FAILING", "MSG_SONAR_BROKEN"][b]), "danger" if b == 3 else "warn", "sonar_down" if b == 3 else "sonar")
	_band = b
	var off: bool = car != null and (World.in_garage(car.global_position) or bool(car.get("scripted")))   # under a roof / in a scene / at home
	_auto(delta, off, b)
	if car and Input.is_action_just_pressed("sonar") and _cooldown_left <= 0.0:
		if off:
			pass
		elif state and not state.has("smog"):
			_cooldown_left = cooldown
			Sfx.play("k/error_004", -10.0, 0.7)
			var free := state.completed >= Economy.PERMIT_RIDES
			state.say(tr("MSG_NO_SONAR_READY") if free else tr("MSG_NO_SONAR") % [Economy.PERMIT_RIDES, state.completed,
				Economy.money(Economy.SMOG_PERMIT_PRICE)], "warn", "permit")
		elif b == 3:
			_cooldown_left = cooldown
			_fail_sound(b)
			if state:
				state.say(tr("MSG_SONAR_OFFLINE"))
		elif b == 2 and randf() < MISFIRE_CHANCE:
			_cooldown_left = cooldown
			_fail_sound(b)
			if state:
				state.say(tr("MSG_SONAR_MISFIRE"))
		else:
			ping()
	if _time >= 0.0:
		_time += delta
		if _time > 4.0:
			_time = -1.0
		RenderingServer.global_shader_parameter_set("sonar_time", _time)


## The auto-sonar: a quieter ping every AUTO_EVERY s in the smog. The key held: off / on.
func _auto(delta: float, off: bool, band: int) -> void:
	if state == null or not state.has("auto"):
		return
	if Input.is_action_just_pressed("sonar") and not off:
		_held = 0.0
	elif not Input.is_action_pressed("sonar"):
		_held = -1.0
	elif _held >= 0.0:
		_held += delta
		if _held >= HOLD:
			_held = -1.0
			state.set_auto_sonar(not state.auto_sonar())
	_auto_left -= delta
	if not state.auto_sonar() or off or state.paused or not World.in_smog(car.global_position):
		return
	if _auto_left <= 0.0 and _cooldown_left <= 0.0:
		_auto_left = AUTO_EVERY
		if band == 3 or band == 2 and randf() < MISFIRE_CHANCE:   # (heard, as by hand; owner, 2027-01-01)
			_fail_sound(band)
			return
		ping(-9.0)


## No ping came out: a dead click (offline) or a sputter (a misfire), by hand and from the auto-sonar alike.
func _fail_sound(band: int) -> void:
	if band == 3:
		Sfx.play("k/error_004", -10.0, 0.7)
	else:
		Sfx.play("k/computerNoise_000", -12.0, 0.8, "Effects", 0.0, 0.5)


## Sends a ping as far as the sonar's health allows (tests call this directly).
func ping(db := 0.0) -> void:
	var h := _health()
	var glitch := clampf((DAMAGED - h) / DAMAGED, 0.0, 1.0)
	pings += 1
	_cooldown_left = cooldown * (1.0 + glitch)
	_auto_left = AUTO_EVERY
	_time = 0.0
	RenderingServer.global_shader_parameter_set("sonar_range", lerpf(MIN_RANGE, FULL_RANGE, 1.0 - glitch))
	RenderingServer.global_shader_parameter_set("sonar_glitch", glitch)
	RenderingServer.global_shader_parameter_set("sonar_origin", car.global_position)
	RenderingServer.global_shader_parameter_set("sonar_time", 0.0)
	_ping_sound(glitch, db)


## The ping: lower and rougher as the sonar wears down, with crackles when it's damaged.
func _ping_sound(glitch: float, db: float) -> void:
	Sfx.play("fs/sonar_ping", db - 4.0 - glitch * 3.0, lerpf(1.0, 0.86, glitch))
	if glitch > 0.05:
		for i in 1 + int(glitch * 4.0):
			var tw := create_tween()
			tw.tween_interval(randf_range(0.02, 0.6))
			tw.tween_callback(Sfx.play.bind("k/glitch_00%d" % (1 + randi() % 3), -6.0 + glitch * 4.0, randf_range(0.8, 1.2)))
