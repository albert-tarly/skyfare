extends CharacterBody3D
## Arcade hover-car: throttle, turn, strafe, climb/descend, boost.
## Grid turning (default): A/D makes a quick 90° turn, so the car always flies along the street grid.
## No gravity, auto-levelling. The visible body tilts for feel; the collider stays level.

signal crashed(strength: float)

@export var grid_turning := true     # false = old free turning (kept for A/B testing)
@export var turn_sharpness := 9.0    # higher = snappier 90° turns
@export var max_speed := 55.0        # m/s (~200 km/h)
@export var boost_multiplier := 1.8
@export var acceleration := 22.0     # m/s^2 towards the target velocity
@export var braking := 40.0          # m/s^2 when slowing down
@export var strafe_speed := 34.0
@export var strafe_acceleration := 75.0   # sideways response, separate from the heavier forward feel
@export var climb_speed := 25.0
@export var yaw_speed := 1.5         # rad/s, free turning only
@export var min_altitude := 2.0
@export var max_altitude := World.CITY_TOP + 100.0

var damage := 0.0                    # 0..100 %
var _yaw_rate := 0.0
var _target_yaw := 0.0
var _last_hit_msec := -1000
var _body: Node3D
var _spawn: Transform3D


func _ready() -> void:
	motion_mode = MOTION_MODE_FLOATING
	_spawn = global_transform
	_target_yaw = rotation.y
	_build_collider()
	_build_visual()


func _physics_process(delta: float) -> void:
	if Input.is_action_just_pressed("reset_car"):
		reset_car()

	var throttle := Input.get_action_strength("throttle") - Input.get_action_strength("brake")
	var strafe := Input.get_action_strength("strafe_right") - Input.get_action_strength("strafe_left")
	var lift := Input.get_action_strength("climb") - Input.get_action_strength("descend")
	var boosting := Input.is_action_pressed("boost") and (throttle > 0.0 or absf(lift) > 0.0)

	var yaw_step := 0.0
	if grid_turning:
		if Input.is_action_just_pressed("yaw_left"):
			_target_yaw += PI / 2.0
		if Input.is_action_just_pressed("yaw_right"):
			_target_yaw -= PI / 2.0
		var diff := wrapf(_target_yaw - rotation.y, -PI, PI)
		yaw_step = diff * (1.0 - exp(-turn_sharpness * delta))
		_yaw_rate = yaw_step / delta
		# Keep momentum through the turn, like a sharp arcade corner.
		velocity = velocity.rotated(Vector3.UP, yaw_step)
	else:
		var yaw_in := Input.get_action_strength("yaw_left") - Input.get_action_strength("yaw_right")
		_yaw_rate = lerpf(_yaw_rate, yaw_in * yaw_speed, 1.0 - exp(-6.0 * delta))
		yaw_step = _yaw_rate * delta
	rotate_y(yaw_step)

	var forward := -global_transform.basis.z
	var right := global_transform.basis.x
	var mult := boost_multiplier if boosting else 1.0
	# Sideways (Q/E) is handled on its own so it reacts quickly; forward and vertical keep their weight.
	var lateral := velocity.dot(right)
	var rest := velocity - right * lateral
	var target := forward * throttle * max_speed * mult + Vector3.UP * lift * climb_speed * mult
	var rate := acceleration if target.length() > rest.length() else braking
	rest = rest.move_toward(target, rate * delta)
	lateral = move_toward(lateral, strafe * strafe_speed, strafe_acceleration * delta)
	velocity = rest + right * lateral

	var before := velocity
	move_and_slide()
	_check_impacts(before)

	global_position.y = clampf(global_position.y, min_altitude, max_altitude)
	_tilt_body(throttle, strafe, lift, delta)


func reset_car() -> void:
	global_transform = _spawn
	velocity = Vector3.ZERO
	_yaw_rate = 0.0
	_target_yaw = rotation.y


func speed_kmh() -> float:
	return velocity.length() * 3.6


func floor_number() -> int:
	return World.floor_at(global_position.y)


## Compass heading of the nose: N = -Z, E = +X.
func heading_name() -> String:
	var idx := posmod(roundi(rotation.y / (PI / 2.0)), 4)
	return ["N", "W", "S", "E"][idx]


func _check_impacts(before: Vector3) -> void:
	var now := Time.get_ticks_msec()
	if now - _last_hit_msec < 250:
		return  # scraping along a wall shouldn't add damage every frame
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		var impact := before.dot(-hit.get_normal())  # speed into the obstacle
		if impact > 6.0:
			damage = minf(100.0, damage + (impact - 6.0) * 1.2)
			crashed.emit(clampf(impact / 40.0, 0.1, 1.0))
			_last_hit_msec = now
			return


func _tilt_body(throttle: float, strafe: float, lift: float, delta: float) -> void:
	var t := 1.0 - exp(-5.0 * delta)
	var roll := clampf(_yaw_rate * 0.12, -0.45, 0.45) - strafe * 0.3
	var pitch := -throttle * 0.07 + lift * 0.12
	_body.rotation.z = lerpf(_body.rotation.z, roll, t)
	_body.rotation.x = lerpf(_body.rotation.x, pitch, t)


func _build_collider() -> void:
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.4, 1.4, 4.8)
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = 0.2
	add_child(col)


func _build_visual() -> void:
	_body = Node3D.new()
	_body.name = "Body"
	add_child(_body)

	var yellow := StandardMaterial3D.new()
	yellow.albedo_color = Color(0.95, 0.75, 0.1)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.1, 0.15, 0.2)
	glass.metallic = 0.6
	glass.roughness = 0.15
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.3, 0.9, 1.0)
	glow.emission_enabled = true
	glow.emission = Color(0.3, 0.9, 1.0)
	glow.emission_energy_multiplier = 4.0
	var tail := StandardMaterial3D.new()
	tail.albedo_color = Color(1, 0.1, 0.1)
	tail.emission_enabled = true
	tail.emission = Color(1, 0.1, 0.1)
	tail.emission_energy_multiplier = 3.0

	# The taxi ignores fog, so it stays visible deep in the smog while the city disappears.
	for m in [yellow, glass, glow, tail]:
		(m as BaseMaterial3D).disable_fog = true

	_add_part(Vector3(2.4, 0.8, 4.8), Vector3(0, 0, 0), yellow)          # hull
	_add_part(Vector3(2.0, 0.7, 2.4), Vector3(0, 0.75, 0.3), glass)      # cabin
	_add_part(Vector3(0.8, 0.25, 0.4), Vector3(0, 1.2, 0.3), yellow)     # roof "TAXI" sign
	_add_part(Vector3(2.2, 0.15, 0.1), Vector3(0, 0.1, 2.42), tail)      # tail light bar
	for x in [-1.1, 1.1]:
		for z in [-1.7, 1.7]:
			_add_part(Vector3(0.7, 0.2, 0.7), Vector3(x, -0.45, z), glow)  # hover thrusters

	# Headlight so the car can see a little inside the smog.
	var lamp := SpotLight3D.new()
	lamp.position = Vector3(0, 0.2, -2.5)
	lamp.spot_range = 60.0
	lamp.spot_angle = 30.0
	lamp.light_energy = 3.0
	lamp.light_color = Color(1.0, 0.95, 0.8)
	_body.add_child(lamp)


func _add_part(size: Vector3, pos: Vector3, mat: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	_body.add_child(mi)
