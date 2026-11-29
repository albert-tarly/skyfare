extends Camera3D
## Smooth third-person chase camera with speed-based FOV and crash shake.

var target: CharacterBody3D
var distance := 12.0
var height := 4.0
var _shake := 0.0


func _ready() -> void:
	top_level = true
	fov = 70.0
	far = 4000.0
	if target:
		global_position = _desired_position()
		if target.has_signal("crashed"):
			target.connect("crashed", _on_crashed)


func _physics_process(delta: float) -> void:
	if not target:
		return
	global_position = global_position.lerp(_desired_position(), 1.0 - exp(-6.0 * delta))
	var back := target.global_transform.basis.z
	look_at(target.global_position - back * 6.0 + Vector3.UP * 1.5, Vector3.UP)

	var speed := target.velocity.length()
	fov = lerpf(fov, 70.0 + clampf(speed * 0.3, 0.0, 25.0), 1.0 - exp(-3.0 * delta))

	_shake = move_toward(_shake, 0.0, delta * 2.0)
	h_offset = randf_range(-1.0, 1.0) * _shake * 0.6
	v_offset = randf_range(-1.0, 1.0) * _shake * 0.6


func _desired_position() -> Vector3:
	var back := target.global_transform.basis.z
	return target.global_position + back * distance + Vector3.UP * height


func _on_crashed(strength: float) -> void:
	_shake = minf(1.0, _shake + strength)
