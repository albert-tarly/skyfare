extends CharacterBody3D
## Arcade hover-car: throttle, turn, strafe, climb/descend, boost.
## Grid turning (default): A/D makes a quick 90° turn, so the car always flies along the street grid.
## No gravity, auto-levelling. The visible body tilts for feel; the collider stays level.

signal crashed(strength: float)

const USE_MODELS := Models.ENABLED

@export var grid_turning := true     # false = old free turning (kept for A/B testing)
@export var turn_sharpness := 9.0    # higher = snappier 90° turns
@export var max_speed := 55.0        # m/s (~200 km/h)
@export var boost_multiplier := 1.8
@export var acceleration := 22.0     # m/s^2 towards the target velocity
@export var braking := 40.0          # m/s^2 when slowing down
@export var strafe_speed := 42.5          # +25% after playtest round 3
@export var strafe_acceleration := 94.0   # scaled with speed so it still reaches full strafe in ~0.45 s
@export var climb_speed := 45.0           # boost makes it ~80 m/s: smog to Lanes in ~5 s
@export var vertical_acceleration := 70.0 # quick up/down response for dodging obstacles
@export var yaw_speed := 1.5         # rad/s, free turning only
@export var min_altitude := 2.0
@export var max_altitude := World.CEILING

var damage := 0.0                    # 0..100 %
var mirror_y := 0.95                 # rear-view camera height inside the cab

# Set by Needs (fuel, fatigue, rage):
var thrust_scale := 1.0              # engine power (out of fuel = weak)
var sink := 0.0                      # forced descent, m/s (out of fuel)
var locked := false                  # blackout: no control, the car drifts
var input_lag := 0.0                 # 0..1, controls react sluggishly
var wobble := 0.0                    # 0..1, random drift

var _in := Vector3.ZERO              # smoothed (throttle, strafe, lift)
var _t := 0.0
var _yaw_rate := 0.0
var _target_yaw := 0.0
var _last_hit_msec := -1000
var _body: Node3D
var _spawn: Transform3D
var _shirt_mat: StandardMaterial3D
var _skin_mat: StandardMaterial3D
var _passenger_parts: Array = []


func _ready() -> void:
	motion_mode = MOTION_MODE_FLOATING
	collision_mask = World.LAYER_WORLD | World.LAYER_TRAFFIC
	_spawn = global_transform
	_target_yaw = rotation.y
	_build_collider()
	_build_visual()


func _physics_process(delta: float) -> void:
	if Input.is_action_just_pressed("reset_car"):
		reset_car()

	var raw_throttle := Input.get_action_strength("throttle") - Input.get_action_strength("brake")
	var raw_strafe := Input.get_action_strength("strafe_right") - Input.get_action_strength("strafe_left")
	var raw_lift := Input.get_action_strength("climb") - Input.get_action_strength("descend")
	if locked:
		raw_throttle = 0.0
		raw_strafe = 0.0
		raw_lift = 0.0
	# Input lag when tired / furious: controls follow the keys sluggishly.
	var follow := 1.0 - exp(-lerpf(40.0, 3.0, input_lag) * delta)
	_in = _in.lerp(Vector3(raw_throttle, raw_strafe, raw_lift), follow)
	var throttle := _in.x
	var strafe := _in.y
	var lift := _in.z
	# Wobble: slow random drift sideways and up/down.
	if wobble > 0.0:
		_t += delta
		strafe += sin(_t * 1.7) * sin(_t * 0.43) * wobble
		lift += sin(_t * 1.1 + 2.0) * wobble * 0.5
	var boosting := Input.is_action_pressed("boost") and not locked and (throttle > 0.0 or absf(lift) > 0.0)

	var yaw_step := 0.0
	if grid_turning:
		if Input.is_action_just_pressed("yaw_left") and not locked:
			_target_yaw += PI / 2.0
		if Input.is_action_just_pressed("yaw_right") and not locked:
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
	# Sideways (Q/E) and up/down react quickly on their own; forward keeps its weight.
	var lateral := velocity.dot(right)
	var vertical := velocity.y
	var flat := velocity - right * lateral
	flat.y = 0.0
	if not locked:   # blacked out: the car just drifts on
		var target := forward * throttle * max_speed * mult * thrust_scale
		var rate := acceleration if target.length() > flat.length() else braking
		flat = flat.move_toward(target, rate * delta)
	lateral = move_toward(lateral, strafe * strafe_speed * thrust_scale, strafe_acceleration * delta)
	var climb_target := lift * climb_speed * mult * thrust_scale - sink
	if sink > 0.0:
		climb_target = minf(climb_target, -sink)   # out of fuel: you can't climb, you sink
	vertical = move_toward(vertical, climb_target, vertical_acceleration * delta)
	velocity = flat + right * lateral + Vector3.UP * vertical

	var before := velocity
	move_and_slide()
	_check_impacts(before)

	global_position.y = clampf(global_position.y, min_altitude, max_altitude)
	if global_position.y >= max_altitude - 0.01 and velocity.y > 0.0:
		velocity.y = 0.0
	_tilt_body(throttle, strafe, lift, delta)


func at_ceiling() -> bool:
	return global_position.y > max_altitude - 8.0


func reset_car() -> void:
	global_transform = _spawn
	velocity = Vector3.ZERO
	_yaw_rate = 0.0
	_target_yaw = rotation.y
	_in = Vector3.ZERO


func is_at_garage() -> bool:
	var p := global_position
	return absf(p.x) < 15.0 and p.z > 13.0 and p.z < World.HOME_PAD_Z + 8.0 and absf(p.y - World.HOME_PAD_Y) < 6.0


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

	if USE_MODELS:
		# Quaternius taxi (CC0) without wheels, on hover pads, the same size as the collider.
		var model := Models.car("taxi", Vector3(2.4, 1.4, 4.8), Models.paint(Color(1.0, 0.76, 0.1)))
		model.position.y = 0.2
		_body.add_child(model)
		for mi in model.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).layers = 2   # hidden from the rear-view mirror (it sits inside)
		mirror_y = 0.5   # the model's roof is lower than the old glass box
	else:
		_add_part(Vector3(2.4, 0.8, 4.8), Vector3(0, 0, 0), yellow)          # hull
		_add_part(Vector3(2.0, 0.7, 2.4), Vector3(0, 0.75, 0.3), glass)      # cabin
		var roof_sign := _add_part(Vector3(0.8, 0.25, 0.4), Vector3(0, 1.2, 0.3), yellow)  # roof "TAXI" sign
		roof_sign.layers = 2   # render layer 2 is hidden from the rear-view mirror camera
		_add_part(Vector3(2.2, 0.15, 0.1), Vector3(0, 0.1, 2.42), tail)      # tail light bar
		for x in [-1.1, 1.1]:
			for z in [-1.7, 1.7]:
				_add_part(Vector3(0.7, 0.2, 0.7), Vector3(x, -0.45, z), glow)  # hover thrusters

	_build_passenger()

	# Headlight so the car can see a little inside the smog.
	var lamp := SpotLight3D.new()
	lamp.position = Vector3(0, 0.2, -2.5)
	lamp.spot_range = 60.0
	lamp.spot_angle = 30.0
	lamp.light_energy = 3.0
	lamp.light_color = Color(1.0, 0.95, 0.8)
	_body.add_child(lamp)


## Back seat and passenger (seen in the rear-view mirror). Hidden until someone boards.
func _build_passenger() -> void:
	var seat := StandardMaterial3D.new()
	seat.albedo_color = Color(0.25, 0.12, 0.1)
	_shirt_mat = StandardMaterial3D.new()
	_skin_mat = StandardMaterial3D.new()
	for m in [seat, _shirt_mat, _skin_mat]:
		(m as BaseMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED   # readable in the dark cab
	if USE_MODELS:
		# Lower seat so it fits under the model's roof; the person model is made in set_passenger.
		_add_part(Vector3(1.6, 0.2, 0.6), Vector3(0, -0.05, 1.05), seat)    # seat cushion
		_add_part(Vector3(1.6, 0.6, 0.9), Vector3(0, -0.42, 1.05), seat)    # seat base (hides the legs)
		_add_part(Vector3(1.6, 0.6, 0.12), Vector3(0, 0.25, 1.36), seat)    # backrest
		set_passenger(false)
		return
	_add_part(Vector3(1.8, 0.25, 0.6), Vector3(0, 0.45, 1.15), seat)       # seat cushion
	_add_part(Vector3(1.8, 0.6, 0.15), Vector3(0, 0.75, 1.45), seat)       # backrest
	var torso := _add_part(Vector3(0.55, 0.45, 0.3), Vector3(0.3, 0.78, 1.2), _shirt_mat)
	var head := SphereMesh.new()
	head.radius = 0.15
	head.height = 0.3
	head.material = _skin_mat
	var mi := MeshInstance3D.new()
	mi.mesh = head
	mi.position = Vector3(0.3, 1.0, 1.18)
	_body.add_child(mi)
	_passenger_parts = [torso, mi]
	set_passenger(false)


func set_passenger(on: bool, shirt := Color.WHITE, skin := Color(0.85, 0.65, 0.5)) -> void:
	if USE_MODELS:
		for part in _passenger_parts:
			(part as Node).queue_free()
		_passenger_parts = []
		if on:
			# Same character as the one who waited at the pickup (picked from the fare's shirt colour).
			var p := Models.person(Models.pick_for(shirt), "Idle")
			p.scale = Vector3.ONE * 0.62
			p.position = Vector3(0.35, -0.62, 1.0)   # hips on the seat, legs hidden in the hull
			_body.add_child(p)
			_passenger_parts = [p]
		return
	_shirt_mat.albedo_color = shirt
	_skin_mat.albedo_color = skin
	for part in _passenger_parts:
		(part as Node3D).visible = on


func repair() -> void:
	damage = 0.0


func _add_part(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	_body.add_child(mi)
	return mi
