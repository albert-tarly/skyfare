extends Camera3D
## Smooth third-person chase camera with speed-based FOV, crash shake and wall collision
## (it moves in front of walls instead of clipping into them).

var target: CharacterBody3D
var distance := 12.0
var height := 4.0
var collision_mask := 1           # world geometry only; traffic doesn't push the camera around
var _shake := 0.0


func _ready() -> void:
	top_level = true
	fov = 70.0
	near = 0.1
	far = 4000.0
	cull_mask &= ~CarFx.LAYER_DRIVER   # the driver figure only exists for the rear-view mirror
	if target:
		global_position = _desired_position()
		if target.has_signal("crashed"):
			target.connect("crashed", _on_crashed)


func _physics_process(delta: float) -> void:
	if not target:
		return
	var desired := _desired_position()
	var pivot := target.global_position + Vector3.UP * 1.5
	var query := PhysicsRayQueryParameters3D.create(pivot, desired, collision_mask, [target.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		global_position = global_position.lerp(desired, 1.0 - exp(-6.0 * delta))
	else:
		# Snap in front of the wall so we never see through it.
		var hit_pos: Vector3 = hit.position
		global_position = hit_pos + (pivot - hit_pos).normalized() * 0.6

	var back := target.global_transform.basis.z
	look_at(target.global_position - back * 6.0 + Vector3.UP * 1.5, Vector3.UP)

	var speed := target.velocity.length()
	fov = lerpf(fov, 70.0 + clampf(speed * 0.3, 0.0, 25.0), 1.0 - exp(-3.0 * delta))

	_shake = move_toward(_shake, 0.0, delta * 2.0)
	h_offset = randf_range(-1.0, 1.0) * _shake * 0.6
	v_offset = randf_range(-1.0, 1.0) * _shake * 0.6


## Jump straight behind the car (after it was teleported).
func snap() -> void:
	global_position = _desired_position()
	look_at(target.global_position + Vector3.UP * 1.5, Vector3.UP)


func _desired_position() -> Vector3:
	var back := target.global_transform.basis.z
	return target.global_position + back * distance + Vector3.UP * height


func _on_crashed(strength: float) -> void:
	_shake = minf(1.0, _shake + strength)
