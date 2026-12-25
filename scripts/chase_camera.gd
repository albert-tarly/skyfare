extends Camera3D
## Smooth third-person chase camera with speed-based FOV, crash shake and wall collision
## (it moves in front of walls instead of clipping into them).

var target: CharacterBody3D
var distance := 12.0
var height := 4.0
var collision_mask := 1           # world geometry only; traffic doesn't push the camera around
const FRONT_DISTANCE := 9.0       # front view (held, owner 2026-12-25): this far ahead of the car, looking back at its nose
const FRONT_HEIGHT := 2.2
const HOLD := 0.3                 # s: the pad's X held this long = the front view (rear_view.gd: a shorter tap = the mirror)
var front := false
var _held := 0.0
var _chase := Vector3.ZERO        # where the usual view is, kept going while looking from the front
var _shake := 0.0


func _ready() -> void:
	top_level = true
	fov = 70.0
	near = 0.1
	far = 4000.0
	cull_mask &= ~CarFx.LAYER_DRIVER   # the driver figure only exists for the rear-view mirror
	if target:
		_chase = _desired_position()
		global_position = _chase
		if target.has_signal("crashed"):
			target.connect("crashed", _on_crashed)


func _physics_process(delta: float) -> void:
	if not target:
		return
	var desired := _desired_position()
	var pivot := target.global_position + Vector3.UP * 1.5
	_chase = _clear_of_walls(pivot, desired, _chase.lerp(desired, 1.0 - exp(-6.0 * delta)))
	var back := target.global_transform.basis.z
	_held = _held + delta if Input.is_action_pressed("mirror_view") else 0.0
	front = (Input.is_action_pressed("front_view") or _held >= HOLD) and not bool(target.get("scripted"))
	if front:   # fixed to the car: at speed a camera catching up would be run over
		var ahead := target.global_position - back * FRONT_DISTANCE + Vector3.UP * FRONT_HEIGHT
		global_position = _clear_of_walls(pivot, ahead, ahead)
		look_at(target.global_position + Vector3.UP * 0.8, Vector3.UP)
	else:
		global_position = _chase
		look_at(target.global_position - back * 6.0 + Vector3.UP * 1.5, Vector3.UP)

	var speed := target.velocity.length()
	fov = lerpf(fov, 70.0 + clampf(speed * 0.3, 0.0, 25.0), 1.0 - exp(-3.0 * delta))

	_shake = move_toward(_shake, 0.0, delta * 2.0)
	h_offset = randf_range(-1.0, 1.0) * _shake * 0.6
	v_offset = randf_range(-1.0, 1.0) * _shake * 0.6


## `free`, or in front of the wall between the car and `wanted`, so we never see through it.
func _clear_of_walls(pivot: Vector3, wanted: Vector3, free: Vector3) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(pivot, wanted, collision_mask, [target.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return free
	var hit_pos: Vector3 = hit.position
	return hit_pos + (pivot - hit_pos).normalized() * 0.6


## Jump straight behind the car (after it was teleported).
func snap() -> void:
	_chase = _desired_position()
	global_position = _chase
	look_at(target.global_position + Vector3.UP * 1.5, Vector3.UP)


func _desired_position() -> Vector3:
	var back := target.global_transform.basis.z
	return target.global_position + back * distance + Vector3.UP * height


func _on_crashed(strength: float) -> void:
	_shake = minf(1.0, _shake + strength)
