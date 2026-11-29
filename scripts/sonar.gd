class_name Sonar
extends Node
## Sonar: press R (gamepad Y) to send a red ring rippling out from the taxi.
## Surfaces light up as the ring passes, even inside the smog, then fade.
## Every world material gets `Sonar.overlay()` as its next pass so the ring can draw on it.

@export var cooldown := 1.6

var car: Node3D

static var _overlay: ShaderMaterial

var _time := -1.0
var _cooldown_left := 0.0


static func overlay() -> ShaderMaterial:
	if _overlay == null:
		_overlay = ShaderMaterial.new()
		_overlay.shader = load("res://shaders/sonar_pass.gdshader")
	return _overlay


## Adds the sonar overlay as a next pass to a material (used for all world geometry).
static func apply(mat: Material) -> void:
	if mat and mat.next_pass == null:
		mat.next_pass = overlay()


func _ready() -> void:
	RenderingServer.global_shader_parameter_set("sonar_time", -1.0)


func _process(delta: float) -> void:
	_cooldown_left -= delta
	if car and Input.is_action_just_pressed("sonar") and _cooldown_left <= 0.0:
		ping()
	if _time >= 0.0:
		_time += delta
		if _time > 4.0:
			_time = -1.0
		RenderingServer.global_shader_parameter_set("sonar_time", _time)


func ping() -> void:
	_cooldown_left = cooldown
	_time = 0.0
	RenderingServer.global_shader_parameter_set("sonar_origin", car.global_position)
	RenderingServer.global_shader_parameter_set("sonar_time", 0.0)
