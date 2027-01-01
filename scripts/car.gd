extends CharacterBody3D
## Arcade hover-car: throttle, turn, strafe, climb/descend, boost.
## Grid turning (default): A/D makes a quick 45° turn (owner, 2026-12-09: eighth turns for diagonals;
## two taps = into the cross street), so the car flies along the street grid or diagonally across it.
## No gravity, auto-levelling. The visible body tilts for feel; the collider stays level.

signal crashed(strength: float)      # what into: hit_vehicle, hit_wall
signal hurt(amount: float)           # a crash took this much % off and the car is still in one piece
signal scraped(strength: float)      # light contact / sliding along a wall (sparks, no damage)
signal brushed(strength: float, green: bool)   # into a lawn, or (green) a hedge or bush: springs off, no harm, a rustle
signal splashed(strength: float)     # the hull hit the sea or a pool (`water_y`, `water_wide`) (car_fx spray, car_audio splash, self-talk)

var hit_vehicle := false             # the last crash was into another car or a cruiser ...
var hit_wall := false                # ... or into something upright that stands still (self_talk.gd: "Sorry, wall.")
const WATER_TOUCH := 0.3             # car centre this high over sea level: the hull is in the water (coast.gd surface -0.6)
const WATER_DEEPEST := -1.3          # the car's centre never goes deeper than this (all but the roof under)
const WATER_DRAG := 2.2              # per second: forward / sideways speed lost in the water
const WATER_POP := 16.0              # m/s: the water throws it back up this fast ...
const WATER_PUSH := 150.0            # ... pushing this hard (m/s^2)
var _in_water := false
## The suburbs' pools (owner, 2027-01-01: "I wanna splash in the pools"): like the sea, smaller.
const POOL_Y := SuburbGen.GROUND_TOP + 0.05   # the water's surface
const POOL_TOUCH := POOL_Y + 0.9     # car centre: the hull is in the water
const POOL_DEEPEST := POOL_Y + 0.1
const POOL_POP := 14.0               # m/s
var water_y := World.SEA_LEVEL - 0.5 # the water it splashed into last ...
var water_wide := INF                # ... and how wide that is, m
var _pool_on := false                # over a pool, or still climbing out of it: the lawn under it lets the taxi through
var _pool_lawns: Array = []
var _ground_ignored := false
## Reels and sound demos press actions from code (_unstick_boost must leave them alone).
var _input_from_code := Array(OS.get_cmdline_user_args()).any(func(a: String) -> bool:
	return a.begins_with("--reel") or a.begins_with("--sound-demo") or a.begins_with("--playtest=") \
		or a == "--autopilot")

const USE_MODELS := Models.ENABLED

@export var grid_turning := true     # false = old free turning (kept for A/B testing)
@export var turn_sharpness := 9.0    # higher = snappier grid turns
const TURN_STEP := PI / 4.0          # one A/D tap: an eighth turn
@export var max_speed := 55.0        # m/s (~200 km/h)
@export var boost_multiplier := 1.8
@export var acceleration := 22.0     # m/s^2 towards the target velocity
@export var braking := 40.0          # m/s^2 when slowing down
@export var strafe_speed := 42.5          # +25% after playtest round 3
@export var strafe_acceleration := 94.0   # scaled with speed so it still reaches full strafe in ~0.45 s
@export var climb_speed := 45.0           # boost makes it ~80 m/s: smog to Lanes in ~5 s
@export var vertical_acceleration := 70.0 # quick up/down response for dodging obstacles
@export var yaw_speed := 1.5         # rad/s, free turning only
@export var min_altitude := 0.5       # only a safety net: the ground itself is solid (the hull is 0.7 m deep)
@export var max_altitude := World.CEILING

var looks := true                    # false: nobody watches (playtester.gd without a screen), the people needn't move
var damage := 0.0                    # 0..100 %
var has_sonar := true                # it comes with the Smog Permit (GameState.gear)
var sonar_health := 100.0            # 0 = sonar broken (see Sonar); knocked down by hard crashes
var mirror_y := 0.95                 # rear-view camera height inside the cab
var plate := ""                      # rear number plate text (Plates); a new car gets a new one
var scripted := false                # a cut-in scene moves the car: no physics, no input
var mirror_turn := 0.0               # rad: the mirror is this far round to the driver's right (rear_view.gd) ...
var head_turned := 0.0               # ... and the head this far now (a glance, the punch; 0 = on the road)
var punch_lean := 0.0                # the mirror's driver thrown back for the punch (0..1, rear_view.gd)
var driver: Node3D                   # the driver, seen only in the mirror (placed by rear_view.gd)
var driver_out: Node3D               # the same driver at the wheel facing forward, seen from outside (not in the mirror)
var home: Node                       # the driver's room (set by main): driver_out is hidden while they are upstairs
var fx: CarFx                        # sparks, stains, cracks, blood
## How the people inside lean (radians; see _update_sway).
var lean := Vector2.ZERO
## The driver's breath while calming down (Needs, hold V): 1 = chest full, shoulders and head up;
## 0 = breathed out, sitting as usual (Models.pose `breath`).
var breath := 0.0
var calming := 0.0                   # 0..1: settled to breathe (driver_breath.gd)
var doors: Array[Node3D] = []        # rear door pivots [right, left] (TaxiDoors.open to swing them)
var front_doors: Array[Node3D] = []  # ... the front ones
var driver_away := false             # out of the taxi, at a station (StationAct): nobody at the wheel
var controls := Vector3.ZERO         # smoothed (throttle, strafe, lift) this frame (CarAudio reads it)
var boosting := false
var audio: CarAudio

# Set by Needs (fuel, fatigue, rage):
var thrust_scale := 1.0              # engine power (out of fuel = weak)
var sink := 0.0                      # forced descent, m/s (out of fuel)
var settling := false                # they pressed Z: the taxi stops by itself and hangs still, no wobble (needs.gd)
var locked := false                  # blackout: no control, the car drifts
var input_lag := 0.0                 # 0..1, controls react sluggishly
var wobble := 0.0                    # 0..1, random drift

var _in := Vector3.ZERO              # smoothed (throttle, strafe, lift)
var _t := 0.0
var _yaw_rate := 0.0
var _target_yaw := 0.0
var _last_hit_msec := -1000
var _clock := 0.0            # s of game time (not the wall clock: test runs go faster than real time)
## After a crash (owner 2026-12-24: held into the wall, the taxi hit it again every 250 ms and was a wreck within a second):
const BOUNCE := 0.35        # it springs back from the wall with this share of the speed it hit it with ...
const BOUNCE_MIN := 4.0     # ... m/s
const BOUNCE_MAX := 16.0
const BOUNCE_TIME := 0.45   # s, fading, whatever the keys say
const HEAD_ON_KEEPS := 0.4  # share of the speed along the wall left after a head-on hit (a glancing one keeps it all)
const SOFT_BOUNCE := 0.3    # off lawns, hedges and bushes: softer, and nothing breaks (owner, 2027-01-01)
const SOFT_MIN := 1.5       # m/s
const SOFT_MAX := 9.0
const SOFT_FROM := 2.5      # m/s into it: slower just rests on it
const WARY_TIME := 2.0      # s after it ...
const WARY_SPEED := 5.0     # ... no faster than this at the same wall (under the 6 m/s that hurts); lasts while they press on it
const WARY_ROOM := 5.0      # m: only while something is that near ahead (a car it clipped has flown on)
var _wall := Vector3.ZERO   # the way out of what it hit last
var _bounce := 0.0
var _since_hit := INF
var _last_brush_msec := -1000
var _last_spark_msec := -1000
var _plate_labels: Array[Label3D] = []   # rear + front plate text
var _body: Node3D
var _spawn: Transform3D
var _shirt_mat: StandardMaterial3D
var _skin_mat: StandardMaterial3D
var _passenger_parts: Array = []
var passenger2_look := -1             # a second passenger on the other side of the bench (the couple), -1 = none
var passenger_type := ""              # the rider's type (Passengers.TYPES): how they act (PaxActing), what they carry
const DriverPunch := preload("res://scripts/driver_punch.gd")
const DriverBreath := preload("res://scripts/driver_breath.gd")
const DoorBake := preload("res://scripts/door_bake.gd")
var _driver_acting := DriverActing.new()   # his glances into the mirror, head moving as he speaks
var jolt := Jolt.new()                # the shake an impact gives everyone in the cab, on the same frames
var _bench: Node3D                    # a prop on the free half of the bench (bench_prop)
var _prev_vel := Vector3.ZERO
var _lean_vel := Vector2.ZERO

const LEAN_PER_ACCEL := 0.008        # rad of lean per m/s² of acceleration
const LEAN_UPRIGHT := 0.8            # share of the body's bank/pitch they lean against
const LEAN_MAX := 0.32
const PASSENGER_RECLINE := 0.4       # leaning back against the backrest
const DRIVER_RECLINE := 0.25
## The outside driver's feet origin on the Skyfare taxi's front-left seat (measured: cushion x -0.68..-0.16, top
## y -0.09, backrest's foot at z 0.08; the same hips-to-backrest spacing as PASSENGER_SEAT on the bench).
const DRIVER_SEAT := Vector3(-0.42, -0.76 - TaxiInterior.BENCH_DROP, 0.0)   # (front seats lowered with the bench: tools/logo_taxi3d.gd SEAT_DROP)
## Knees of everyone seated in the taxi (Models.pose meta "knees"): thighs up, shins forward, rad. The seats sit
## 10 cm lower since 2026-12-22 (heads under the roof), the feet stay on the cab floor (owner).
const SEAT_KNEES := Vector2(0.45, 0.45)
const PASSENGER_SCALE := 0.72                         # people are small next to the cab; 0.72 sits right on the bench
## Feet origin of the seated passenger: hips on the cushion (TaxiInterior bench), far enough forward
## that the head stays under the roof (behind z ~0.9 it slopes down into the rear window).
const PASSENGER_SEAT := Vector3(0.37, -0.75 - TaxiInterior.BENCH_DROP, 0.92 + TaxiInterior.BENCH_BACK)
## Per passenger type, how far along the bench (towards the right door, +x) they sit instead (owner:
## the Exec in the middle left the briefcase jammed against the middle armrest).
const SEAT_SHIFT := {"EXEC": 0.12, "SHADY": 0.15, "ELDER": -0.1, "TOURIST": 0.03}   # (the Elder: 10 cm in from
										# the door, the stooped head went through its window)
const ELDER_FORWARD := 0.05   # m nearer the edge: with their short legs (ElderBody.LEGS) the knees stay over it
static func seat_for(pax_type: String) -> Vector3:
	return PASSENGER_SEAT + Vector3(float(SEAT_SHIFT.get(pax_type, 0.0)), 0.0, -ELDER_FORWARD if pax_type == "ELDER" else 0.0)


func _ready() -> void:
	crashed.connect(jolt.hit)
	motion_mode = MOTION_MODE_FLOATING
	collision_mask = World.LAYER_WORLD | World.LAYER_TRAFFIC
	_spawn = global_transform
	_target_yaw = rotation.y
	_build_collider()
	_build_visual()
	fx = CarFx.new()
	fx.car = self
	splashed.connect(fx.splash)
	fx.body = _body
	add_child(fx)
	audio = CarAudio.new()
	audio.car = self
	add_child(audio)
	if plate == "":
		set_plate(Plates.random())


func _physics_process(delta: float) -> void:
	_clock += delta
	if looks:
		_update_sway(delta)
	if scripted:
		settling = false
		boosting = false   # a cut-in flies the car: no boost (it used to stay on through a pickup)
		return
	_unstick_boost()
	if Input.is_action_just_pressed("reset_car"):
		reset_car()

	var raw_throttle := Input.get_action_strength("throttle") - Input.get_action_strength("brake")
	var raw_strafe := Input.get_action_strength("strafe_right") - Input.get_action_strength("strafe_left")
	var raw_lift := Input.get_action_strength("climb") - Input.get_action_strength("descend")
	if locked or settling:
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
	if wobble > 0.0 and not settling:
		_t += delta
		strafe += sin(_t * 1.7) * sin(_t * 0.43) * wobble
		lift += sin(_t * 1.1 + 2.0) * wobble * 0.5
	boosting = Input.is_action_pressed("boost") and not locked and not settling and (throttle > 0.0 or absf(lift) > 0.0)
	controls = Vector3(throttle, strafe, lift)

	var yaw_step := 0.0
	if grid_turning:
		if Input.is_action_just_pressed("yaw_left") and not locked:
			_target_yaw += TURN_STEP
		if Input.is_action_just_pressed("yaw_right") and not locked:
			_target_yaw -= TURN_STEP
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
	# The sea: the hull dips in, the water brakes it hard and throws it back out (owner, 2026-12-09:
	# it used to sit on the ground plane at sea level with the speedometer still showing the dive).
	var over_sea := global_position.z > World.SEA_Z
	var in_pool := _pools()
	_ground_off(over_sea or _pool_on)
	var wet := in_pool or (over_sea and global_position.y < World.SEA_LEVEL + WATER_TOUCH)
	if wet:   # in the water the stick does nothing up or down: the sea decides
		var drag := exp(-WATER_DRAG * delta)
		flat *= drag
		lateral *= drag
		vertical = move_toward(vertical, POOL_POP if in_pool else WATER_POP, WATER_PUSH * delta)
		if not _in_water:
			_in_water = true
			if not in_pool:
				water_y = World.SEA_LEVEL - 0.5
				water_wide = INF
			splashed.emit(maxf(0.0, -velocity.y) + flat.length() * 0.15)
	else:
		vertical = move_toward(vertical, climb_target, vertical_acceleration * delta)
		if _in_water and global_position.y > (POOL_TOUCH if _pool_on else World.SEA_LEVEL + WATER_TOUCH) + 0.6:
			_in_water = false
	velocity = flat + right * lateral + Vector3.UP * vertical
	if _since_hit < WARY_TIME:
		_since_hit += delta
		var out := velocity.dot(_wall)
		var least := lerpf(_bounce, 0.0, _since_hit / BOUNCE_TIME) if _since_hit < BOUNCE_TIME else -WARY_SPEED
		if out < least and (least >= 0.0 or test_move(global_transform, -_wall * WARY_ROOM)):
			velocity += _wall * (least - out)

	var before := velocity
	move_and_slide()
	_check_impacts(before)
	# Resting on a street, lawn or roof: no downward speed left over, or holding "down" there would be a
	# new crash every 250 ms (a wrecked taxi within a second).
	for i in get_slide_collision_count():
		if get_slide_collision(i).get_normal().y > 0.7 and velocity.y < 0.0:
			velocity.y = 0.0

	var lowest := World.SEA_LEVEL + WATER_DEEPEST if over_sea else POOL_DEEPEST if _pool_on else min_altitude
	global_position.y = clampf(global_position.y, lowest, max_altitude)
	if global_position.y >= max_altitude - 0.01 and velocity.y > 0.0:
		velocity.y = 0.0
	if global_position.y <= lowest + 0.01 and velocity.y < 0.0:
		velocity.y = 0.0   # down at the floor: no phantom sinking speed on the speedometer
	_tilt_body(throttle, strafe, lift, delta)


## The boost action can stay "pressed" when Shift was let go while the game didn't get the key-up
## (a cut-in, a pause menu, another window in front). If no Shift key or pad button is really down,
## let go of it. Not in scripted runs (reels, sound demos) that press the action from code.
func _unstick_boost() -> void:
	if _input_from_code or not Input.is_action_pressed("boost"):
		return
	if Input.is_physical_key_pressed(KEY_SHIFT):
		return
	for pad in Input.get_connected_joypads():
		if Input.is_joy_button_pressed(pad, JOY_BUTTON_A):
			return
	Input.action_release("boost")


## Over a pool the lawn under it lets the taxi dip in, until it has climbed out. Whether the hull is in the water.
func _pools() -> bool:
	var p := global_position
	if p.y > POOL_TOUCH + 4.0 and not _pool_on:
		return false
	var wide := SuburbGen.pool_at(p)
	if wide > 0.0 and not _pool_on:
		_pool_on = true
		water_y = POOL_Y
		water_wide = wide
		for g: Node in get_tree().get_nodes_in_group("lawn"):
			if g is StaticBody3D:
				_pool_lawns.append(g)
				add_collision_exception_with(g)
	elif _pool_on and wide == 0.0 and (p.y > POOL_TOUCH + 0.1):
		_pool_on = false
		for g: Variant in _pool_lawns:
			if is_instance_valid(g):
				remove_collision_exception_with(g)
		_pool_lawns.clear()
	return _pool_on and p.y < POOL_TOUCH


## Over the sea the ground plane (main.gd, group "ground", at sea level) must not hold the car up.
func _ground_off(off: bool) -> void:
	if off == _ground_ignored:
		return
	_ground_ignored = off
	for g in get_tree().get_nodes_in_group("ground"):
		if off:
			add_collision_exception_with(g)
		else:
			remove_collision_exception_with(g)


func at_ceiling() -> bool:
	return global_position.y > max_altitude - 8.0


func reset_car() -> void:
	place(_spawn)


## Puts the car somewhere at rest (cut-in scenes, the leasing depot).
func place(xf: Transform3D) -> void:
	global_transform = xf
	settling = false
	velocity = Vector3.ZERO
	_yaw_rate = 0.0
	_target_yaw = rotation.y
	_in = Vector3.ZERO
	_prev_vel = Vector3.ZERO
	_body.transform = Transform3D.IDENTITY
	for d in doors + front_doors:
		TaxiDoors.open(d, 0.0)


## The way it faces, or is turning to face (rad): what the save keeps.
func heading() -> float:
	return _target_yaw if grid_turning else rotation.y


## The leasing company's replacement after a total loss: no damage, new plate, at their depot.
func new_car() -> void:
	repair()
	set_passenger(false)
	var old := plate
	while plate == old:
		set_plate(Plates.random())
	place(World.garage_xf(World.LEASE_PAD_Y, -1.0, false))   # inside the depot garage


## The visible (tilting) body node.
func body() -> Node3D:
	return _body


## The passenger in the back seat, or null.
func passenger() -> Node3D:
	return _passenger_parts[0] if USE_MODELS and not _passenger_parts.is_empty() else null


## Seated person `i` (0 = the passenger, 1 = the couple's second one), or null.
func passenger_part(i: int) -> Node3D:
	return _passenger_parts[i] if USE_MODELS and i < _passenger_parts.size() else null


func set_plate(text: String) -> void:
	plate = text
	for l in _plate_labels:
		l.text = text
	for g: GlassCarving in find_children("*", "GlassCarving", true, false):   # every car has its own scratched glass
		g.car_id = text


func is_at_garage() -> bool:
	return World.at_home_garage(global_position)


func speed_kmh() -> float:
	return velocity.length() * 3.6


func floor_number() -> int:
	return World.floor_at(global_position.y)


## Compass heading of the nose: N = -Z, E = +X.
func heading_name() -> String:
	var idx := posmod(roundi(rotation.y / (PI / 2.0)), 4)
	return ["N", "W", "S", "E"][idx]


func _check_impacts(before: Vector3) -> void:
	var now := int(_clock * 1000.0)
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		var n := hit.get_normal()
		var impact := before.dot(-n)  # speed into the obstacle
		var scrape := (before + n * impact).length()   # speed along it
		if _soft(hit):
			_brush(hit, n, before, impact, scrape, now)
			continue
		if _since_hit < WARY_TIME and _since_hit > BOUNCE_TIME and n.dot(_wall) > 0.8:
			_since_hit = BOUNCE_TIME   # (still pressing against it)
		# Scraping along a wall shouldn't add damage every frame (250 ms between hits).
		if impact > 6.0 and now - _last_hit_msec >= 250:
			var dealt := (impact - 6.0) * 1.2
			damage = minf(100.0, damage + dealt)
			if damage < 100.0:
				hurt.emit(dealt)
			var strength := clampf(impact / 40.0, 0.1, 1.0)
			if has_sonar and strength >= Economy.SONAR_HIT_MIN:
				sonar_health = maxf(0.0, sonar_health - Economy.SONAR_HIT * strength)
			_last_hit_msec = now
			_last_spark_msec = now
			fx.contact(hit.get_position(), n, before, strength, true)
			var into := hit.get_collider() as CollisionObject3D
			hit_vehicle = into != null and into.collision_layer & World.LAYER_TRAFFIC != 0
			hit_wall = not hit_vehicle and absf(n.y) < 0.5
			crashed.emit(strength)
			_wall = n
			_bounce = clampf(impact * BOUNCE, BOUNCE_MIN, BOUNCE_MAX)
			_since_hit = 0.0
			var along := before + n * impact
			velocity = along * lerpf(1.0, HEAD_ON_KEEPS, impact / maxf(before.length(), 0.1)) + n * _bounce
			return
		if (impact > 1.5 or scrape > 6.0) and now - _last_spark_msec >= 70:
			_last_spark_msec = now
			var s := clampf((impact + scrape * 0.3) / 40.0, 0.0, 0.5)
			fx.contact(hit.get_position(), n, before, s, false)
			scraped.emit(s)
			return


## A lawn, a hedge or a bush (CityGen.SOFT), not the road or the driveway laid on the lawn.
func _soft(hit: KinematicCollision3D) -> bool:
	var into := hit.get_collider() as Node
	if into == null or not into.is_in_group("soft"):
		return false
	return hit.get_position().y > SuburbGen.GROUND_TOP + 0.15 or not SuburbGen.paved(hit.get_position())


func _brush(hit: KinematicCollision3D, n: Vector3, before: Vector3, impact: float, scrape: float, now: int) -> void:
	var green := hit.get_position().y > SuburbGen.GROUND_TOP + 0.15
	if impact > WARY_SPEED + 1.0 or (impact > SOFT_FROM and _since_hit >= WARY_TIME):
		_wall = n
		_bounce = clampf(impact * SOFT_BOUNCE, SOFT_MIN, SOFT_MAX)
		_since_hit = 0.0
		velocity = before + n * (impact + _bounce)
	elif impact < 1.5 and scrape < 4.0:
		return
	if now - _last_brush_msec >= 250:
		_last_brush_msec = now
		brushed.emit(clampf((impact + scrape * 0.3) / 30.0, 0.05, 1.0), green)


func _tilt_body(throttle: float, strafe: float, lift: float, delta: float) -> void:
	var t := 1.0 - exp(-5.0 * delta)
	var roll := clampf(_yaw_rate * 0.12, -0.45, 0.45) - strafe * 0.3
	var pitch := -throttle * 0.07 + lift * 0.12
	_body.rotation.z = lerpf(_body.rotation.z, roll, t)
	_body.rotation.x = lerpf(_body.rotation.x, pitch, t)


## How the people in the cab lean (radians, relative to the car; x: torso towards the car's right,
## y: towards the back). Two parts, on a damped spring so they overshoot a little and settle:
## - staying upright: when the body banks or pitches, they tip the other way (LEAN_UPRIGHT of it);
## - inertia: speeding up pushes the torso back, braking forward, strafes and corners outwards.
##   The world-space velocity change includes the turn (velocity is rotated with the car).
## Applied through the skeleton (Models.pose `lean`): the torso tips at the hips, the knees stay
## put and the shins swing the other way; nobody slides on the seat.
func _update_sway(delta: float) -> void:
	var target := Vector2.ZERO
	if not scripted:
		var acc := global_transform.basis.inverse() * ((velocity - _prev_vel) / maxf(delta, 0.001))
		target = Vector2(_body.rotation.z, -_body.rotation.x) * LEAN_UPRIGHT \
			- Vector2(acc.x, acc.z) * LEAN_PER_ACCEL
		target = target.limit_length(LEAN_MAX)
	_prev_vel = velocity
	_lean_vel += ((target - lean) * 70.0 - _lean_vel * 10.0) * delta
	lean += _lean_vel * delta
	jolt.step(delta)
	lean = lean.limit_length(LEAN_MAX * 1.3)
	if passenger():
		for p: Node3D in _passenger_parts:
			# Leaning back is stopped by the backrest; forward is free.
			var sway := Vector2(lean.x, minf(lean.y, 0.04))
			var act := p.get_node_or_null("Acting") as PaxActing
			if act:
				act.pose(sway, delta)
			else:
				Models.pose(p, 1.0, 0.0, 0.3, "Idle_Neutral", PASSENGER_RECLINE, sway)
	if driver:
		# He holds the wheel and braces; his head is right at the mirror, so a little goes a long way.
		_driver_acting.stare = punch_lean
		head_turned = mirror_turn * _driver_acting.looking()
		var acting := Jolt.compose(_driver_acting.extra(delta, passenger() != null), jolt.turns(0.7))
		acting = Jolt.compose(acting, DriverBreath.turns(calming * (1.0 - punch_lean), breath))
		Models.pose(driver, 1.0, 0.0, 0.3, "Idle_Neutral", DRIVER_RECLINE, lean * 0.15, breath,
			Jolt.compose(Jolt.compose(acting.duplicate(), DriverPunch.turns(punch_lean)), head_turn(head_turned)))
		if driver_out:
			driver_out.visible = not driver_away and not (home != null and bool(home.get("inside")))
			if driver_out.visible:
				Models.pose(driver_out, 1.0, 0.0, 0.3, "Idle_Neutral", DRIVER_RECLINE, lean * 0.15, breath,
					Jolt.compose(acting.duplicate(), head_turn(head_turned)))


## The Skyfare taxi (tools/logo_taxi3d.gd "game", the logo's car) instead of the Quaternius one. Its cab is
## lined up with the old one's (door sill, floor, roof over the bench), so the passengers' seats, the
## stairs and every hand spot on the door still fit: the model sits TAXI_AT from the body's origin.
const SKYFARE_TAXI := true
const TAXI_GLB := "res://assets/models/cars/skyfare_taxi.glb"
const TAXI_AT := Vector3(0.0, -0.88, -0.30)
## Its collider: nose -3.01, tail 2.15, pods' feet -0.96, roof 0.70 (the sign above it is left out).
const TAXI_BOX := Vector3(2.2, 1.66, 5.16)
const TAXI_BOX_AT := Vector3(0.0, -0.13, -0.43)
## Its rear doors (TaxiDoors.build_outline, car body space): the owner's marks (2026-12-22, tools/door_marker.gd)
## traced onto the model: from the B-pillar (z 0.07) to the window frame at z 1.18, sill to the crease where the
## side turns into the roof (`top_line`, measured on the model, 3 mm under it). The door's part of the side window
## goes with it and leans in with it; the door's body is 5 cm deep.
const TAXI_DOOR := {"z_front": 0.07, "z_back": 1.18, "y_bottom": -0.426, "y_top": 0.66, "x_min": 0.62,
	"hinge_x": 0.9, "open_angle": 1.15, "top_line": [[0.0, 0.65], [0.2, 0.643], [0.4, 0.612], [0.6, 0.574],
	[0.8, 0.529], [1.0, 0.456], [1.2, 0.386]], "glass": true, "sliver": 0.0,
	"lean": [0.08, 0.55], "fittings": ["sill", "armrest", "handle"]}
## Its front doors, the driver's getting out at the stations (StationAct): the owner's marks of the same day.
const TAXI_FRONT_DOOR := {"z_front": -1.17, "z_back": 0.03, "y_bottom": -0.426, "y_top": 0.655, "x_min": 0.62,
	"hinge_x": 0.9, "open_angle": 1.15, "top_line": [[-1.17, 0.27], [-0.948, 0.435], [-0.661, 0.552], [-0.336, 0.638], [0.03, 0.655]],
	"glass": true, "sliver": 0.0, "lean": [0.08, 0.55], "fittings": ["sill", "armrest", "handle"]}
## Model parts that stay on the body when the doors are cut (by name: the GLB names its meshes by part).
const TAXI_FIXED := ["lamp", "glass_dark", "screen", "roof", "pod", "drum", "arch", "underside", "floor",
	"seat", "trim", "taxi_letters"]


func _build_collider() -> void:
	var shape := BoxShape3D.new()
	shape.size = TAXI_BOX if SKYFARE_TAXI and USE_MODELS else Vector3(2.4, 1.4, 4.8)
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = TAXI_BOX_AT if SKYFARE_TAXI and USE_MODELS else Vector3(0, 0.2, 0)
	add_child(col)


## The Skyfare taxi under `_body`, named "Model": everything on render layer 2 (hidden from the mirror,
## which sits inside) except the dark inner lining and the floor, which the mirror shows as the back cab.
func _skyfare_taxi() -> Node3D:
	var holder := Node3D.new()
	holder.name = "Model"
	var model: Node3D = Models._scene(TAXI_GLB).instantiate()
	model.rotation.y = PI          # built with the nose to +z
	model.position = TAXI_AT
	holder.add_child(model)
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var nm := str(mi.name)
		mi.layers = 1 if nm.begins_with("lining") or nm.begins_with("floor") else 2
		if nm.begins_with("glass") and not nm.begins_with("glass_dark"):
			for s in mi.mesh.get_surface_count():
				var m := mi.mesh.surface_get_material(s)
				if m:
					m.resource_name = "Windows"   # TaxiDoors: the side window goes with the door
	# The fuel cap on the driver's side flank (StationAct.FILLER): a dark well with a steel rim.
	for part: Array in [[0.062, 0.012, Color(0.55, 0.56, 0.6), 0.8], [0.048, 0.016, Color(0.03, 0.03, 0.035), 0.0]]:
		var c := CylinderMesh.new()
		c.top_radius = part[0]
		c.bottom_radius = part[0]
		c.height = part[1]
		var m := StandardMaterial3D.new()
		m.albedo_color = part[2]
		m.metallic = part[3]
		m.roughness = 0.35
		c.material = m
		var cap := MeshInstance3D.new()
		cap.name = "pod_fuel_cap"
		cap.mesh = c
		cap.position = Vector3(-0.907, -0.18, 1.45)
		cap.rotation = Vector3(0.0, 0.0, PI / 2.0 - 0.06)
		cap.layers = 2
		holder.add_child(cap)
	return holder


## The meshes TaxiDoors cuts the rear doors out of.
func _door_roots(model: Node3D) -> Array:
	var out := []
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var keep := true
		for f: String in TAXI_FIXED:
			if str(mi.name).begins_with(f):
				keep = false
		if keep:
			out.append(mi)
	return out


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
		if SKYFARE_TAXI:
			_body.add_child(_skyfare_taxi())
		else:
			var model := Models.car("taxi", Vector3(2.4, 1.4, 4.8), Models.paint(Color(1.0, 0.76, 0.1)))
			model.position.y = 0.2
			_body.add_child(model)
			for mi in model.find_children("*", "MeshInstance3D", true, false):
				(mi as MeshInstance3D).layers = 2   # hidden from the rear-view mirror (it sits inside)
		mirror_y = 0.4  # the model's roof (0.66) is lower than the old glass box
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
	_build_driver()
	_build_plate()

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
		# Back cabin for the mirror (taxi_interior.gd); the person model is made in set_passenger.
		if SKYFARE_TAXI:
			TaxiInterior.build(_body, _body.get_node("Model"), true)
			var cut := TAXI_DOOR.duplicate()
			var trim := StandardMaterial3D.new()
			trim.albedo_color = Color(0.05, 0.05, 0.055)
			trim.roughness = 0.6
			cut["inner"] = [0.05, trim]
			cut["lining"] = ["lining", 4]   # (4 = only the mirror sees it)
			var roots := _door_roots(_body.get_node("Model"))
			roots.append(_body.get_node("CabGlass"))
			var front := TAXI_FRONT_DOOR.duplicate()
			front["inner"] = [0.05, trim]
			front["lining"] = cut.lining
			var made := DoorBake.fit(_body, roots, [cut, front], trim)   # (cut beforehand: cutting takes many seconds)
			if made.is_empty():
				var was := DoorBake.before(roots, [cut, front])
				for o: Dictionary in [cut, front]:
					var pair := TaxiDoors.build_outline(_body, roots, o)
					for pivot in pair:
						TaxiDoors.furnish(_body, pivot, o, trim, trim)
					made.append(pair)
				if DoorBake.wanted():
					DoorBake.save(was, roots, made, trim)
			doors = made[0]
			front_doors = made[1]
			for pivot in doors:
				CarFx.door_layer(pivot, CarFx.LAYER_REAR_DOOR)
			for pivot in front_doors:
				CarFx.door_layer(pivot, CarFx.LAYER_FRONT_DOOR)
		else:
			TaxiInterior.build(_body, _body.get_node("Model"))
			doors = TaxiDoors.build(_body, [_body.get_node("Model"), _body.get_node("CabShell"), _body.get_node("CabGlass")])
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
			p.scale = Vector3.ONE * PASSENGER_SCALE * Models.size_of(p)
			p.set_meta("knees", SEAT_KNEES)
			p.position = seat_for(passenger_type)   # seated: hips on the cushion, feet on the floor, facing forward
			for mi in p.find_children("*", "MeshInstance3D", true, false):
				(mi as MeshInstance3D).layers = 1 | CarFx.LAYER_PASSENGER   # blood decals hit only them
			_body.add_child(p)
			p.add_child(PaxActing.new(p, passenger_type, 1.0, self))
			p.add_child(Talker.new(p, "pax"))
			Models.pose(p, 1.0, 0.0, 0.3, "Idle_Neutral", PASSENGER_RECLINE)
			_passenger_parts = [p]
			var kind := str(PaxActing.BENCH.get(passenger_type, ""))
			if kind != "" and not _bench:
				bench_prop(kind)
			if passenger2_look >= 0:   # the couple: the other one behind the driver
				var q := Models.person(passenger2_look, "Idle")
				q.scale = Vector3.ONE * PASSENGER_SCALE * Models.size_of(q)
				q.set_meta("knees", SEAT_KNEES)
				q.position = PASSENGER_SEAT * Vector3(-1, 1, 1)
				for mi in q.find_children("*", "MeshInstance3D", true, false):
					(mi as MeshInstance3D).layers = 1 | CarFx.LAYER_PASSENGER
				_body.add_child(q)
				q.add_child(PaxActing.new(q, passenger_type, -1.0, self, "pax2"))
				q.add_child(Talker.new(q, "pax2"))
				Models.pose(q, 1.0, 0.0, 0.3, "Idle_Neutral", PASSENGER_RECLINE)
				_passenger_parts.append(q)
		return
	_shirt_mat.albedo_color = shirt
	_skin_mat.albedo_color = skin
	for part in _passenger_parts:
		(part as Node3D).visible = on


## A prop on the free half of the back bench, beside the passenger on the right (PaxActing.BENCH:
## the Worker's toolbox); "" takes it away. Real size, shrunk like the people (PASSENGER_SCALE).
const BENCH_SPOT := Vector3(-0.27, 0.935, -0.1)  # on the cushion (SEAT_SIDE) near its front, close to the leg (owner 2026-12-13); person space of the seated passenger
## The middle of the Exec's briefcase lying on the cushion (same space as BENCH_SPOT).
const CASE_SPOT := Vector3(-0.36, 0.935, 0.0)   # (-0.42 had the arm straight and the shoulder up)
## The middle of the bottom of the Shady's sports bag standing on the cushion, long side front to back.
const BAG_SPOT := Vector3(-0.41, 0.935, -0.03)
## The Tourist's backpack (car body space): on the other seat, its bottom on the cushion, leaning on the backrest.
const PACK_X := -0.27
const PACK_Y := -0.095
const PACK_TILT := 0.14
static func pack_spot() -> Vector3:
	var z := INF   # as far back as the backrest lets a straight panel go
	for p: Vector2 in TaxiInterior.SEAT_SIDE:
		if p.x > 0.95 and p.x < 1.1 and p.y > PACK_Y and p.y < PACK_Y + 0.4:
			z = minf(z, p.x - (p.y - PACK_Y) * tan(PACK_TILT))
	return Vector3(PACK_X, PACK_Y - TaxiInterior.BENCH_DROP, z - 0.01 + TaxiInterior.BENCH_BACK)   # (the bench moved, the pack stayed up in the air. owner 2026-12-24)


func bench_prop(kind: String) -> Node3D:
	if _bench:
		_bench.queue_free()
		_bench = null
	_bench = PaxProps.make(kind)
	if not _bench:
		return null
	_bench.scale = Vector3.ONE * PASSENGER_SCALE
	_bench.position = PASSENGER_SEAT + BENCH_SPOT * PASSENGER_SCALE
	if kind == "briefcase":   # lying flat on its side, the handle towards the passenger (CASE_SPOT)
		_bench.basis = Basis(Vector3.BACK, -PI * 0.5).scaled(Vector3.ONE * PASSENGER_SCALE)
		_bench.position = seat_for(passenger_type) + (CASE_SPOT + Vector3(-PaxProps.BRIEFCASE_BODY * 0.5,
			PaxProps.BRIEFCASE_THICK * 0.5, 0.0)) * PASSENGER_SCALE
	elif kind == "bag":   # standing on its bottom, long side front to back (its local +x forward, +z towards them)
		_bench.basis = Basis(Vector3.UP, PI * 0.5).scaled(Vector3.ONE * PASSENGER_SCALE)
		_bench.position = seat_for(passenger_type) + BAG_SPOT * PASSENGER_SCALE
	elif kind == "backpack":   # against the backrest
		_bench.basis = Basis(Vector3.RIGHT, PACK_TILT).scaled(Vector3.ONE * PASSENGER_SCALE)
		_bench.position = pack_spot()
	_body.add_child(_bench)
	return _bench


func bench() -> Node3D:
	return _bench


func repair() -> void:
	damage = 0.0
	sonar_health = 100.0
	if fx:
		fx.clear()


## Only the worst of it (the garage's cheap repair): cracks and blood gone, some dents stay, the sonar as it was.
func patch_up() -> void:
	damage = minf(damage, Economy.CRITICAL_LEFT)
	if fx:
		fx.clear()   # (it scatters fresh marks for what's left)


## The cabbie at the wheel, on a render layer only the rear-view mirror sees (so the head can sit
## where the mirror needs it without poking through the body). rear_view.gd places it every frame.
## The head turned `a` rad to their right, on a still body.
static func head_turn(a: float) -> Dictionary:
	return {"Neck": Basis(Vector3.UP, -a * 0.45), "Head": Basis(Vector3.UP, -a * 0.55)}


## Where the mirror driver's head is (their space), sitting still and looking at the road.
func driver_head() -> Transform3D:
	return driver.get_meta("head_seated")


func _build_driver() -> void:
	if not USE_MODELS:
		return
	driver = Models.person(Career.look, "Idle")   # chosen in the menu (the mirror shows a slice of the face)
	driver.top_level = true
	for mi in driver.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).layers = CarFx.LAYER_DRIVER
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body.add_child(driver)
	driver.add_child(Talker.new(driver, "driver"))
	# Seated at the wheel. rear_view.gd frames his eye using where the head is when standing (the
	# measured cut) and when seated, still; the lean then moves the head within the frame.
	Models.pose(driver, 0.0)
	driver.set_meta("head_standing", driver.get_meta("head"))
	Models.pose(driver, 1.0, 0.0, 0.3, "Idle_Neutral", DRIVER_RECLINE)
	driver.set_meta("head_seated", driver.get_meta("head"))
	if SKYFARE_TAXI:   # its glass shows the cab: the same driver at the wheel, facing forward, for every camera but the mirror
		driver_out = Models.person(Career.look, "Idle")
		driver_out.name = "DriverOut"
		driver_out.scale = Vector3.ONE * PASSENGER_SCALE * Models.size_of(driver_out)
		driver_out.position = DRIVER_SEAT
		driver_out.set_meta("knees", SEAT_KNEES)
		for mi in driver_out.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).layers = CarFx.LAYER_DRIVER_OUT
		_body.add_child(driver_out)
		driver_out.add_child(Talker.new(driver_out, "driver"))
		Models.pose(driver_out, 1.0, 0.0, 0.3, "Idle_Neutral", DRIVER_RECLINE)


## Number plates under the boot and on the front bumper (render layer 2: hidden from the mirror,
## which sits inside). Both show the same number.
func _build_plate() -> void:
	_plate_labels.clear()
	if SKYFARE_TAXI and USE_MODELS:   # on the rounded tail and the nose's lower face (measured)
		_plate_at("Plate", Vector3(0, -0.36, 2.165), 0.0)
		_plate_at("PlateFront", Vector3(0, -0.38, -3.025), PI)
	else:
		_plate_at("Plate", Vector3(0, -0.02, 2.43), 0.0)
		_plate_at("PlateFront", Vector3(0, FRONT_PLATE_Y, FRONT_PLATE_Z), PI)


const FRONT_PLATE_Y := -0.16
const FRONT_PLATE_Z := -2.43


func _plate_at(node_name: String, pos: Vector3, yaw: float) -> void:
	var holder := Node3D.new()
	holder.name = node_name
	holder.position = pos
	holder.rotation.y = yaw
	_body.add_child(holder)
	var plate_mat := StandardMaterial3D.new()
	plate_mat.albedo_color = Color(0.93, 0.92, 0.85)
	plate_mat.roughness = 0.6
	plate_mat.emission_enabled = true   # lit by a plate lamp, readable at night
	plate_mat.emission = Color(0.93, 0.92, 0.85)
	plate_mat.emission_energy_multiplier = 0.35
	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color(0.1, 0.1, 0.12)
	for part in [[Vector3(0.7, 0.21, 0.02), 0.0, frame_mat], [Vector3(0.66, 0.17, 0.02), 0.006, plate_mat]]:
		var mesh := BoxMesh.new()
		mesh.size = part[0]
		mesh.material = part[2]
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.position.z = part[1]
		mi.layers = 2
		holder.add_child(mi)
	_plate_labels.append(_plate_text(holder, plate, 72, Color(0.08, 0.12, 0.35), -0.012))
	_plate_text(holder, "SKYFARE  ·  LEASED", 22, Color(0.6, 0.1, 0.1), 0.062)


func _plate_text(holder: Node3D, text: String, size: int, color: Color, y: float) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.0016
	l.outline_size = 5   # same colour: thicker, readable strokes
	l.outline_modulate = color
	l.modulate = color
	l.position = Vector3(0, y, 0.018)
	l.double_sided = false
	l.layers = 2
	holder.add_child(l)
	return l


func _add_part(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	_body.add_child(mi)
	return mi
