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

@export var cooldown := 1.6

const FULL_RANGE := 200.0
const MIN_RANGE := 45.0                   # reach just before it dies
const DAMAGED := 70.0
const FAILING := 30.0
const MISFIRE_CHANCE := 0.35

var car: Node3D
var state: GameState

static var _overlay: ShaderMaterial

var pings := 0                            # pings sent (the tutorial waits for one)
var _time := -1.0
var _cooldown_left := 0.0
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
	if car and Input.is_action_just_pressed("sonar") and _cooldown_left <= 0.0:
		if World.in_garage(car.global_position) or car.get("scripted"):   # under a roof / in a scene / at home
			pass
		elif b == 3:
			_cooldown_left = cooldown
			Sfx.play("k/error_004", -10.0, 0.7)   # dead click
			if state:
				state.say(tr("MSG_SONAR_OFFLINE"))
		elif b == 2 and randf() < MISFIRE_CHANCE:
			_cooldown_left = cooldown
			Sfx.play("k/computerNoise_000", -12.0, 0.8, "Effects", 0.0, 0.5)   # a sputter, no ping
			if state:
				state.say(tr("MSG_SONAR_MISFIRE"))
		else:
			ping()
	if _time >= 0.0:
		_time += delta
		if _time > 4.0:
			_time = -1.0
		RenderingServer.global_shader_parameter_set("sonar_time", _time)


## Sends a ping as far as the sonar's health allows (tests call this directly).
func ping() -> void:
	var h := _health()
	var glitch := clampf((DAMAGED - h) / DAMAGED, 0.0, 1.0)
	pings += 1
	_cooldown_left = cooldown * (1.0 + glitch)
	_time = 0.0
	RenderingServer.global_shader_parameter_set("sonar_range", lerpf(MIN_RANGE, FULL_RANGE, 1.0 - glitch))
	RenderingServer.global_shader_parameter_set("sonar_glitch", glitch)
	RenderingServer.global_shader_parameter_set("sonar_origin", car.global_position)
	RenderingServer.global_shader_parameter_set("sonar_time", 0.0)
	_ping_sound(glitch)


## The ping: lower and rougher as the sonar wears down, with crackles when it's damaged.
func _ping_sound(glitch: float) -> void:
	Sfx.play("fs/sonar_ping", -4.0 - glitch * 3.0, lerpf(1.0, 0.86, glitch))
	if glitch > 0.05:
		for i in 1 + int(glitch * 4.0):
			var tw := create_tween()
			tw.tween_interval(randf_range(0.02, 0.6))
			tw.tween_callback(Sfx.play.bind("k/glitch_00%d" % (1 + randi() % 3), -6.0 + glitch * 4.0, randf_range(0.8, 1.2)))
