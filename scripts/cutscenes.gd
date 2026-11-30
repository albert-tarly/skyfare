extends Node3D
## Cut-in scenes: short close-ups the player doesn't control.
## - Stairs: the taxi lines up beside the stop, electric stairs slide out of its side, the passenger
##   rides them on board (or off board) and the stairs slide back in.
## - Crash: the totalled taxi loses its lift and sinks slowly, burning, past a still camera; the scene
##   fades out and fades back in on the replacement car leaving the leasing depot garage.
## - Leaving a garage: the car floats out of the garage and stops in front of it (game start, new car).
## Scenes can follow straight on from each other (see _pending).
## While a scene plays the game is paused (state.paused), the car is scripted and the HUD, mirror and
## phone are hidden. Enter (gamepad Start) skips.

const DOOR := Vector3(1.15, -0.32, 0.2)   # door sill in car body space (right door; x flips for the left)
const STAIR_RUN := 2.6                    # horizontal length of the stairs
const STAIR_STEPS := 9
const STAIR_WIDTH := 0.85
const CAR_ABOVE := 2.5                    # car centre above the passenger's feet (= Fares.HOVER)
const FOOT_GAP := 0.7                     # from the waiting spot to the foot of the stairs
const GLIDE := 0.9                        # the taxi lines up with the stop
const EXTEND := 0.9
const RETRACT := 0.8
const WALK_SPEED := 1.4
const TURN_TIME := 0.45                   # turning round at the door
const SIT_TIME := 0.7                     # sitting down on the door sill
const SLIDE_TIME := 0.7                   # ducking and sliding along the seat into the cab
const DOOR_TIME := 0.6                    # building door sliding open or shut
const RIDE_SPEED := 1.5
const DRIFT_SINK := 5.0                   # m/s: the burning wreck sinks slowly
const DRIFT_SIDE := 2.0                   # m/s of forward drift it keeps
const CRASH_FADE_AT := 4.2
const CRASH_SWAP_AT := 5.0
const CRASH_END := 5.8
const LEAVE_WAIT := 0.5                   # leaving a garage: pause, float out, settle
const LEAVE_TIME := 2.4
const LEAVE_END := 3.5

var car: CharacterBody3D
var state: GameState
var chase_cam: Camera3D
var overlays: Array = []                  # HUD, mirror, phone, route arrows: hidden during scenes

var busy := false

var _kind := ""
var _t := 0.0
var _done: Callable
var _cam: Camera3D
var _ui: CanvasLayer
var _bars: Array[ColorRect] = []
var _fade: ColorRect
var _hidden_overlays: Array = []
var _pending: Callable                    # a scene to play straight after this one
var _chaining := false
var _leave_fade := false
var _look := Vector3.ZERO

# Stairs scene
var _boarding := true
var _shirt := Color.WHITE
var _skin := Color.WHITE
var _from: Transform3D
var _to: Transform3D
var _spot: Vector3
var _foot: Vector3
var _top: Vector3
var _away: Vector3
var _path := PackedVector3Array()        # where the passenger walks (doorway <-> stairs)
var _gate: Dictionary = {}
var _door_shut := Vector3.ZERO
var _stairs: Node3D
var _steps: Array[Node3D] = []
var _step_at: Array[float] = []           # each step's place along the stairs (0 = door, 1 = foot)
var _scroll := 0.0                        # escalator run of the treads (0..1 of the stairs length)
var _noses: Array[StandardMaterial3D] = []
var _rails: Node3D
var _person: Node3D
var _anim := ""
var _passenger_done := false
var _times := {}
var _cam_a: Vector3
var _cam_b: Vector3

# Crash scene
var _vel := Vector3.ZERO
var _spin_axis := Vector3.RIGHT
var _drift := Vector3.ZERO
var _landed := false
var _swapped := false
var _burning: Array[Node] = []
var _fire_light: OmniLight3D

static var _soft: Texture2D


func _ready() -> void:
	_cam = Camera3D.new()
	_cam.fov = 50.0
	_cam.near = 0.1
	_cam.far = 4000.0
	_cam.cull_mask = 0xFFFFF & ~CarFx.LAYER_DRIVER
	add_child(_cam)
	_ui = CanvasLayer.new()
	_ui.layer = 6
	_ui.visible = false
	add_child(_ui)
	for i in 2:
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ui.add_child(bar)
		_bars.append(bar)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(_fade)
	var skip := Label.new()
	skip.text = "CUT_SKIP"
	skip.add_theme_font_size_override("font_size", 16)
	skip.add_theme_color_override("font_color", Color(1, 1, 1, 0.55))
	skip.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	skip.position = Vector2(-150, -34)
	_bars[1].add_child(skip)


# ---------------------------------------------------------------- stairs

## Boarding (`boarding` true) or alighting at a stop. `spot`: where the passenger stands (feet, world).
## `side`: horizontal direction from the spot towards where the taxi should hover.
## `gate` (building stops): {door, slide, inside} from Fares; the passenger uses that doorway.
func play_stairs(boarding: bool, spot: Vector3, side: Vector3, shirt: Color, skin: Color, done: Callable,
		gate := {}) -> void:
	_begin("stairs", done)
	_boarding = boarding
	_passenger_done = false
	_shirt = shirt
	_skin = skin
	side = Vector3(side.x, 0, side.z).normalized()
	_spot = spot
	_foot = spot + side * FOOT_GAP
	_away = spot - side * 0.8
	var centre := _foot + side * (STAIR_RUN + DOOR.x) + Vector3.UP * CAR_ABOVE
	# The door facing the stop: right door (car's right = -side) or left door, whichever needs less turning.
	var yaw_right := atan2(side.z, -side.x)
	var yaw_left := atan2(-side.z, side.x)
	var cur := car.rotation.y
	var use_right := absf(wrapf(yaw_right - cur, -PI, PI)) <= absf(wrapf(yaw_left - cur, -PI, PI))
	_from = car.global_transform
	_to = Transform3D(Basis(Vector3.UP, yaw_right if use_right else yaw_left), centre)
	_top = _to * (DOOR * Vector3(1.0 if use_right else -1.0, 1.0, 1.0))
	_build_stairs()

	if Models.ENABLED:
		_person = Models.person(Models.pick_for(shirt), "Idle")
	else:
		var capsule := CapsuleMesh.new()
		capsule.radius = 0.3
		capsule.height = 1.7
		var mi := MeshInstance3D.new()
		mi.mesh = capsule
		mi.position.y = 0.85
		_person = Node3D.new()
		_person.add_child(mi)
	add_child(_person)
	_anim = "Idle"
	# Walks: out of the building's doorway (if any) to the stairs, or from the stairs back in.
	_gate = gate
	if not gate.is_empty():
		_door_shut = (gate.door as Node3D).global_position
		var inside: Vector3 = gate.inside
		_path = PackedVector3Array([inside, _spot, _foot]) if boarding else PackedVector3Array([_foot, _spot, inside])
	else:
		_path = PackedVector3Array([_spot, _foot]) if boarding else PackedVector3Array([_foot, _away])
	if boarding:
		_person.global_position = _path[0]
		_face(_path[1] - _path[0])
	else:
		_person.visible = false

	var walk := maxf(_path_length() / WALK_SPEED, 0.4)
	var ride := _top.distance_to(_foot) / RIDE_SPEED
	var t := GLIDE + EXTEND
	# Getting in: ride up, turn round at the door, sit down on the sill, duck and slide in.
	# Getting out is the same backwards, then a walk away from the stairs.
	if boarding:
		_times = {"walk": t, "ride": t + walk}
		_times.turn = _times.ride + ride
		_times.sit = _times.turn + TURN_TIME
		_times.slide = _times.sit + SIT_TIME
		_times.inside = _times.slide + SLIDE_TIME
		_times.retract = _times.inside + 0.1
		_times.end = _times.retract + RETRACT + 0.2
		_times.door_open = t - DOOR_TIME           # open by the time they start walking
		_times.door_close = t + 1.4                 # shut behind them
	else:
		_times = {"slide": t}
		_times.stand = _times.slide + SLIDE_TIME
		_times.turn = _times.stand + SIT_TIME
		_times.ride = _times.turn   # already facing the stairs: no turn
		_times.walk = _times.ride + ride
		_times.retract = _times.walk + 0.2
		_times.end = maxf(_times.walk + walk, _times.retract + RETRACT) + 0.3
		_times.door_open = _times.walk                  # opens as they head for it
		_times.door_close = _times.walk + walk + 0.1    # shuts once they're in
		if not gate.is_empty():
			_times.end = maxf(_times.end, _times.door_close + DOOR_TIME + 0.2)

	# Camera off the taxi's nose or tail (whichever has a clear view), a little out from the stop;
	# it keeps the taxi door, the stairs and the building's doorway in view.
	_look = _top.lerp(_spot if gate.is_empty() else _spot.lerp(gate.inside as Vector3, 0.5), 0.45) + Vector3.UP * 1.1
	var fwd := -_to.basis.z
	var a := _free(_look, _look + fwd * 7.5 + side * 2.4 + Vector3.UP * 0.6)
	var b := _free(_look, _look - fwd * 7.5 + side * 2.4 + Vector3.UP * 0.6)
	_cam_a = a if a.distance_to(_look) >= b.distance_to(_look) else b
	_cam_b = _look + (_cam_a - _look) * 0.82
	_place_cam(_cam_a)


func _stairs_frame() -> void:
	var g := _ease(clampf(_t / GLIDE, 0.0, 1.0))
	car.global_transform = _from.interpolate_with(_to, g)
	var body: Node3D = car.call("body")
	body.transform = body.transform.interpolate_with(Transform3D.IDENTITY, g)
	var e := clampf((_t - GLIDE) / EXTEND, 0.0, 1.0) - clampf((_t - float(_times.retract)) / RETRACT, 0.0, 1.0)
	_extend_stairs(_ease(clampf(e, 0.0, 1.0)))
	_update_door()
	if _boarding:
		_board_person()
	else:
		_alight_person()
	_place_cam(_cam_a.lerp(_cam_b, smoothstep(0.0, float(_times.end), _t)))
	if _t >= float(_times.end):
		_end_scene()


func _board_person() -> void:
	if _t >= float(_times.inside):
		if not _passenger_done:
			_person.visible = false
			_seat_passenger()
	elif _t >= float(_times.slide):
		_door_pose(1.0, _phase("slide", SLIDE_TIME))
	elif _t >= float(_times.sit):
		_door_pose(_ease(_phase("sit", SIT_TIME)), 0.0)
	elif _t >= float(_times.turn):
		_hold_pose(0.0, 0.0, 1.0)
		_person.global_position = _top
		_turn(_top - _foot, _foot - _top, _ease(_phase("turn", TURN_TIME)))
	elif _t >= float(_times.ride):
		# Electric stairs: they stand still, feet together, and ride up.
		_hold_pose(0.0, 0.0, 1.0)
		_person.global_position = _foot.lerp(_top, _phase("ride", float(_times.turn) - float(_times.ride)))
		_face(_top - _foot)
	elif _t >= float(_times.walk):
		_play("Walk")
		_walk(_phase("walk", float(_times.ride) - float(_times.walk)))


func _alight_person() -> void:
	if _t < float(_times.slide):
		return
	if not _passenger_done:
		_seat_passenger()
		_person.visible = true
	if _t < float(_times.stand):
		_door_pose(1.0, 1.0 - _phase("slide", SLIDE_TIME))
	elif _t < float(_times.turn):
		_door_pose(1.0 - _ease(_phase("stand", SIT_TIME)), 0.0)
	elif _t < float(_times.walk):
		_hold_pose(0.0, 0.0, 1.0)
		_person.global_position = _top.lerp(_foot, _phase("ride", float(_times.walk) - float(_times.ride)))
		_face(_foot - _top)
	else:
		var u := _phase("walk", maxf(_path_length() / WALK_SPEED, 0.4))
		_play("Walk" if u < 1.0 else "Idle")
		_walk(u)
		if not _gate.is_empty() and _t > float(_times.door_close) + DOOR_TIME * 0.8:
			_person.visible = false   # gone inside, door shut


## Along the walking path (_path) by distance, facing where they're going.
func _walk(u: float) -> void:
	var d := u * _path_length()
	for i in _path.size() - 1:
		var seg := _path[i].distance_to(_path[i + 1])
		if d <= seg or i == _path.size() - 2:
			_person.global_position = _path[i].lerp(_path[i + 1], clampf(d / maxf(seg, 0.001), 0.0, 1.0))
			_face(_path[i + 1] - _path[i])
			return
		d -= seg


func _path_length() -> float:
	var total := 0.0
	for i in _path.size() - 1:
		total += _path[i].distance_to(_path[i + 1])
	return total


## The building's sliding door: open between door_open and door_close (DOOR_TIME to slide).
func _update_door() -> void:
	if _gate.is_empty() or not is_instance_valid(_gate.door):
		return
	var o := _ease(_phase("door_open", DOOR_TIME)) * (1.0 - _ease(_phase("door_close", DOOR_TIME)))
	(_gate.door as Node3D).global_position = _door_shut + (_gate.slide as Vector3) * o


func _seat_passenger() -> void:
	_passenger_done = true
	if _boarding:
		car.call("set_passenger", true, _shirt, _skin)
	else:
		car.call("set_passenger", false)


func _build_stairs() -> void:
	_stairs = Node3D.new()
	add_child(_stairs)
	_steps.clear()
	_step_at.clear()
	_scroll = 0.0
	_noses.clear()
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.32, 0.33, 0.36)
	metal.metallic = 0.7
	metal.roughness = 0.35
	Sonar.apply(metal)
	var d := _foot - _top
	var hdir := Vector3(d.x, 0, d.z).normalized()          # door -> foot, flat
	var across := Vector3.UP.cross(hdir)
	var tread_basis := Basis(across, Vector3.UP, hdir)
	var depth := STAIR_RUN / STAIR_STEPS * 1.08
	for i in STAIR_STEPS:
		var step := Node3D.new()
		step.basis = tread_basis
		_stairs.add_child(step)
		_box(step, Vector3(STAIR_WIDTH, 0.05, depth), Vector3(0, -0.025, 0), metal)
		var nose := StandardMaterial3D.new()
		nose.albedo_color = Color(0.3, 0.95, 1.0)
		nose.emission_enabled = true
		nose.emission = Color(0.3, 0.95, 1.0)
		_box(step, Vector3(STAIR_WIDTH, 0.02, 0.03), Vector3(0, 0.0, depth / 2.0 - 0.015), nose)
		_noses.append(nose)
		_steps.append(step)
		_step_at.append((float(i) + 0.5) / STAIR_STEPS)
	# Side beams and glowing handrails, scaled along the stairs as they slide out.
	_rails = Node3D.new()
	_stairs.add_child(_rails)
	_rails.global_transform = Transform3D(Basis.looking_at(d, Vector3.UP), _top)
	var length := d.length()
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(1.0, 0.3, 0.7)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.3, 0.7)
	glow.emission_energy_multiplier = 2.5
	for x in [-STAIR_WIDTH / 2.0, STAIR_WIDTH / 2.0]:
		_box(_rails, Vector3(0.06, 0.14, length), Vector3(x, -0.08, -length / 2.0), metal)
		_box(_rails, Vector3(0.035, 0.035, length), Vector3(x, 0.85, -length / 2.0), glow)
	_extend_stairs(0.0)


## 0 = tucked inside the taxi, 1 = reaching the ground.
func _extend_stairs(e: float) -> void:
	_stairs.visible = e > 0.01
	# Fully out, the treads run like an escalator at the passenger's riding speed: up into the taxi
	# when boarding, down out of it when alighting. A tread leaving one end comes back at the other
	# (inside the car body at the top, from the floor at the bottom).
	if e >= 0.999:
		var run := (-1.0 if _boarding else 1.0) * RIDE_SPEED / maxf(_top.distance_to(_foot), 0.1)
		_scroll = fposmod(_scroll + run * get_process_delta_time(), 1.0)
	for i in _steps.size():
		_steps[i].global_position = _top.lerp(_foot, fposmod(_step_at[i] + _scroll, 1.0) * e)
		# Running lights chase up (boarding) or down the stairs.
		var phase := _t * 7.0 + (float(i) if _boarding else -float(i)) * 0.9
		_noses[i].emission_energy_multiplier = 1.0 + 3.0 * maxf(0.0, sin(phase))
	_rails.scale = Vector3(1.0, 1.0, maxf(e, 0.001))


func _face(dir: Vector3) -> void:
	if Vector2(dir.x, dir.z).length() > 0.01:
		_person.rotation.y = atan2(-dir.x, -dir.z)


func _play(anim: String) -> void:
	if anim != _anim:
		_anim = anim
		Models.play(_person, anim)


## Still pose (see Models.pose); the next _play() lets the animation run again.
func _hold_pose(sit: float, duck: float, together: float) -> void:
	_anim = "pose"
	Models.pose(_person, sit, duck, together)


## At the taxi door, back to the cab: `sit` 0..1 sits down on the sill, `slide` 0..1 ducks and
## slides along the seat into the cab (hidden by the body).
func _door_pose(sit: float, slide: float) -> void:
	var inward := _to.origin - _top
	inward = Vector3(inward.x, 0, inward.z).normalized()
	_hold_pose(sit, maxf(slide, sit * 0.3), 1.0)
	_person.global_position = _top + inward * (0.25 * sit + 1.1 * slide) \
		+ Vector3.DOWN * (Models.SIT_DROP * sit + 0.3 * slide)
	_face(-inward)


## 0..1 through the phase that starts at _times[name] and lasts `length` seconds.
func _phase(phase_name: String, length: float) -> float:
	return clampf((_t - float(_times[phase_name])) / maxf(length, 0.01), 0.0, 1.0)


## Turns from facing `from` to facing `to` (horizontal directions).
func _turn(from: Vector3, to: Vector3, k: float) -> void:
	_person.rotation.y = lerp_angle(atan2(-from.x, -from.z), atan2(-to.x, -to.z), k)


# ---------------------------------------------------------------- crash

## The totalled taxi sinks slowly in flames. `done` runs under the black screen (the car is swapped there).
func play_crash(done: Callable) -> void:
	_begin("crash", done)
	_landed = false
	_swapped = false
	var p := car.global_position
	var b := car.global_transform.basis
	_vel = car.velocity * 0.3
	var flat := Vector3(car.velocity.x, 0, car.velocity.z)
	_drift = flat.normalized() * DRIFT_SIDE if flat.length() > 1.0 else Vector3.ZERO
	_spin_axis = (b.x * randf_range(0.4, 1.0) + b.z * randf_range(-1.0, 1.0)).normalized()
	# A fixed witness camera that doesn't turn: the wreck starts near the top of the frame and
	# sinks down through it. Closer in the smog, where you can't see far.
	var k := 0.6 if p.y < World.SMOG_TOP else 1.0
	_look = p + Vector3.DOWN * 7.0 * k
	_place_cam(_free(p, p + (b.z * 16.0 + b.x * 9.0 + Vector3.UP * 1.0) * k))
	var fx: CarFx = car.get("fx")
	fx.sparks(p, Vector3.UP, 70)
	_burning.clear()
	# Fireball, then flames and smoke trailing behind the falling car.
	_burning.append(_particles(true, 40, 0.7, 2.2, 4.0, 11.0, 180.0, Vector3.ZERO,
		[Color(1.0, 0.95, 0.7, 1.0), Color(1.0, 0.5, 0.1, 0.9), Color(0.4, 0.05, 0.0, 0.0)], 1.0, 2.5))
	_burning.append(_particles(true, 70, 0.8, 1.0, 1.5, 4.0, 25.0, Vector3(0, 5, 0),
		[Color(1.0, 0.9, 0.5, 1.0), Color(1.0, 0.45, 0.05, 0.9), Color(0.5, 0.05, 0.0, 0.0)], 0.5, 1.2))
	# Smoke: thin per puff so overlapping puffs build a soft cloud instead of a dark disc.
	_burning.append(_particles(false, 30, 3.0, 2.6, 3.0, 6.0, 55.0, Vector3(0, 1.5, 0),
		[Color(0.1, 0.09, 0.08, 0.0), Color(0.08, 0.075, 0.07, 0.3), Color(0.22, 0.21, 0.2, 0.0)], 0.8, 4.5))
	_fire_light = OmniLight3D.new()
	_fire_light.light_color = Color(1.0, 0.5, 0.15)
	_fire_light.omni_range = 16.0
	_fire_light.light_energy = 12.0
	_fire_light.position = Vector3(0, 1.0, 0)
	car.add_child(_fire_light)
	_burning.append(_fire_light)


func _crash_physics(delta: float) -> void:
	if _landed or _swapped:
		return
	# Lift gone: it settles into a slow, wobbling sink with a little forward drift.
	_vel = _vel.move_toward(_drift + Vector3.DOWN * DRIFT_SINK, 6.0 * delta)
	var hit := car.move_and_collide(_vel * delta)
	var body: Node3D = car.call("body")
	body.rotate(_spin_axis, 0.35 * sin(_t * 1.3) * delta)
	body.rotate_y(0.35 * delta)
	if not hit:
		return
	var n := hit.get_normal()
	if n.y > 0.7:
		# Came down on a roof, ledge or the ground: it stops there and burns.
		_landed = true
		var fx: CarFx = car.get("fx")
		fx.sparks(hit.get_position(), n, 80)
		_fire_light.light_energy = 14.0
	else:
		# Against a wall (usually what totalled it): scrape down along it instead of sticking.
		_vel = _vel.slide(n) + n * 0.5
		_drift = _drift.slide(n)
		car.move_and_collide(hit.get_remainder().slide(n))


func _crash_frame(delta: float) -> void:
	if _fire_light and not _swapped:
		_fire_light.light_energy = move_toward(_fire_light.light_energy, randf_range(2.5, 4.5), delta * 20.0)
	if _t < CRASH_SWAP_AT:
		_fade.color.a = clampf((_t - CRASH_FADE_AT) / (CRASH_SWAP_AT - CRASH_FADE_AT), 0.0, 1.0)
	else:
		if not _swapped:
			_swap_car()
		_fade.color.a = 1.0 - clampf((_t - CRASH_SWAP_AT) / (CRASH_END - CRASH_SWAP_AT), 0.0, 1.0)
	if _t >= CRASH_END:
		_end_scene()


## Under the black screen: the wreck goes, the replacement car waits at the leasing depot.
func _swap_car() -> void:
	_swapped = true
	for n in _burning:
		if is_instance_valid(n):
			n.queue_free()
	_burning.clear()
	_fire_light = null
	var d := _done
	_done = Callable()
	if d.is_valid():
		d.call()
	if _pending.is_valid():
		_end_scene()   # the next scene (leaving the depot garage) fades in from this black
		return
	chase_cam.make_current()
	chase_cam.call("snap")


# ---------------------------------------------------------------- leaving a garage

## The car floats out of a garage (`inside` -> `outside`) while a camera out in the street watches.
## Called during another scene, it plays right after it. `fade_in`: starts from a black screen.
func play_leave_garage(inside: Transform3D, outside: Transform3D, fade_in: bool, done := Callable()) -> void:
	if busy:
		_pending = func() -> void: play_leave_garage(inside, outside, fade_in, done)
		return
	_begin("leave", done)
	_from = inside
	_to = outside
	car.call("place", inside)
	_leave_fade = fade_in
	_fade.color.a = 1.0 if fade_in else 0.0
	var out := (outside.origin - inside.origin)
	out = Vector3(out.x, 0, out.z).normalized()
	var away := Vector3(0, 0, signf(inside.origin.z))   # away from the home tower, across the street
	_look = inside.origin.lerp(outside.origin, 0.6)
	# Between the garage and where the car stops, a little off to the side: close enough to see the
	# garage through the smog.
	var cam := outside.origin - out * 6.0 + away * 9.5 + Vector3.UP * 2.0
	if absf(outside.origin.z - inside.origin.z) > 1.0:
		# A small garage against the tower: watch its mouth from along the tower face, then the
		# car comes out and veers away to the street centre.
		cam = Vector3(28.0, inside.origin.y + 3.0, inside.origin.z - away.z * 2.0)
		_look = inside.origin + Vector3(6.0, 0, 0)
	_place_cam(_free(outside.origin, cam))


func _leave_frame() -> void:
	var g := _ease(clampf((_t - LEAVE_WAIT) / LEAVE_TIME, 0.0, 1.0))
	var xf := _from.interpolate_with(_to, g)
	# Straight out of the garage mouth first, then drift over to the street centre.
	xf.origin.z = lerpf(_from.origin.z, _to.origin.z, _ease(clampf((g - 0.3) / 0.7, 0.0, 1.0)))
	xf.origin.y += sin(_t * 2.4) * 0.12 * g   # hovering
	car.global_transform = xf
	_look = _look.lerp(car.global_position, 0.08)
	_place_cam(_cam.global_position)
	if _leave_fade:
		_fade.color.a = 1.0 - clampf(_t / 0.8, 0.0, 1.0)
	if _t >= LEAVE_END:
		car.call("place", _to)
		_end_scene()


## Fire or smoke on the car (not on the spinning body, so it always rises), trailing in the world.
func _particles(additive: bool, amount: int, life: float, size: float, v_min: float, v_max: float,
		spread: float, gravity: Vector3, colors: Array, s_from: float, s_to: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.one_shot = spread >= 180.0
	p.explosiveness = 0.95 if p.one_shot else 0.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.7
	p.direction = Vector3.UP
	p.spread = spread
	p.initial_velocity_min = v_min
	p.initial_velocity_max = v_max
	p.gravity = gravity
	p.damping_min = 0.5
	p.damping_max = 1.5
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.3
	var curve := Curve.new()
	curve.max_value = maxf(s_from, s_to)
	curve.add_point(Vector2(0, s_from))
	curve.add_point(Vector2(1, s_to))
	p.scale_amount_curve = curve
	var ramp := Gradient.new()
	ramp.set_color(0, colors[0])
	ramp.set_color(1, colors[2])
	ramp.add_point(0.3, colors[1])
	p.color_ramp = ramp
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _soft_texture()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	if additive:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.disable_fog = true   # flames glow through the smog
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	quad.material = mat
	p.mesh = quad
	car.add_child(p)
	p.emitting = true
	return p


static func _soft_texture() -> Texture2D:
	if not _soft:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.3, 0.6, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.15), Color(1, 1, 1, 0)])   # soft edge
		var tex := GradientTexture2D.new()
		tex.gradient = g
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		tex.width = 64
		tex.height = 64
		_soft = tex
	return _soft


# ---------------------------------------------------------------- shared

func _begin(kind: String, done: Callable) -> void:
	busy = true
	_kind = kind
	_t = 0.0
	_done = done
	state.paused = true
	car.set("scripted", true)
	car.velocity = Vector3.ZERO if kind == "stairs" else car.velocity
	if not _chaining:   # a scene following straight on keeps the overlays it already hid
		_hidden_overlays.clear()
		for o: Node in overlays:
			if o.get("visible"):
				o.set("visible", false)
				_hidden_overlays.append(o)
	_chaining = false
	_cam.make_current()
	_ui.visible = true
	_fade.color.a = 0.0
	(_bars[1].get_child(0) as Label).text = tr("CUT_SKIP")


func _end_scene() -> void:
	if _kind == "leave":
		chase_cam.call("snap")   # it starts right behind the car out in the street
	if _kind == "stairs":
		if not _passenger_done:
			_seat_passenger()
		car.call("place", _to)
		_stairs.queue_free()
		_person.queue_free()
	if _pending.is_valid():
		# Straight on into the next scene: no control, no HUD in between.
		var d0 := _done
		_done = Callable()
		if d0.is_valid():
			d0.call()
		var next := _pending
		_pending = Callable()
		busy = false
		_chaining = true
		next.call()
		return
	busy = false
	_kind = ""
	state.paused = false
	car.set("scripted", false)
	for o: Node in _hidden_overlays:
		o.set("visible", true)
	_ui.visible = false
	chase_cam.make_current()
	var d := _done
	_done = Callable()
	if d.is_valid():
		d.call()


func _process(delta: float) -> void:
	if not busy:
		return
	_t += delta
	if _t > 0.4 and Input.is_action_just_pressed("confirm"):
		if _kind == "stairs":
			_t = float(_times.end)
		elif _kind == "leave":
			_t = LEAVE_END
		elif _t < CRASH_SWAP_AT:
			_t = CRASH_SWAP_AT
		else:
			_t = CRASH_END
	var vs := get_viewport().get_visible_rect().size
	var bar_h := vs.y * 0.1 * clampf(_t / 0.3, 0.0, 1.0)
	_bars[0].position = Vector2.ZERO
	_bars[0].size = Vector2(vs.x, bar_h)
	_bars[1].position = Vector2(0, vs.y - bar_h)
	_bars[1].size = Vector2(vs.x, bar_h)
	match _kind:
		"stairs":
			_stairs_frame()
		"crash":
			_crash_frame(delta)
		"leave":
			_leave_frame()


func _physics_process(delta: float) -> void:
	if busy and _kind == "crash":
		_crash_physics(delta)


## `to`, pulled in front of anything solid between `from` and it.
func _free(from: Vector3, to: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(from, to, World.LAYER_WORLD, [car.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return to
	var hp: Vector3 = hit.position
	return hp + (from - hp).normalized() * 0.6


func _place_cam(pos: Vector3) -> void:
	_cam.global_position = pos
	if pos.distance_to(_look) > 0.1:
		_cam.look_at(_look, Vector3.UP)


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


static func _ease(x: float) -> float:
	return x * x * (3.0 - 2.0 * x)
