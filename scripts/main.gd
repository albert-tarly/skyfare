extends Node3D
## Wires together the car, game state, endless city, traffic, smog/sky, fares, phone, camera and HUD.
## The player starts in their garage on floor 203, inside the smog.
## Test flags: --autopilot, --perf, --spawn-y=<m>, plus GameState / Fares flags.

const CarScript := preload("res://scripts/car.gd")
const ChaseCameraScript := preload("res://scripts/chase_camera.gd")
const HudScript := preload("res://scripts/hud.gd")
const CityStreamerScript := preload("res://scripts/city_streamer.gd")
const TrafficScript := preload("res://scripts/traffic.gd")
const AtmosphereScript := preload("res://scripts/atmosphere.gd")
const SonarScript := preload("res://scripts/sonar.gd")
const RearViewScript := preload("res://scripts/rear_view.gd")
const FaresScript := preload("res://scripts/fares.gd")
const NavigatorScript := preload("res://scripts/navigator.gd")
const PhoneScript := preload("res://scripts/phone.gd")
const NeedsScript := preload("res://scripts/needs.gd")
const ServicesScript := preload("res://scripts/services.gd")
const CutscenesScript := preload("res://scripts/cutscenes.gd")

var _car: CharacterBody3D
var _state: GameState
var _hud: CanvasLayer

var _autopilot := false
var _autopilot_time := 0.0
var _autopilot_turned := false
var _perf := false
var _perf_time := 0.0
var _perf_worst := 0.0
var _perf_frames := 0


func _ready() -> void:
	InputSetup.register()
	var args := OS.get_cmdline_user_args()
	_autopilot = "--autopilot" in args
	_perf = "--perf" in args
	var spawn_y := World.HOME_PAD_Y + 1.5
	for a in args:
		if a.begins_with("--spawn-y="):
			spawn_y = a.get_slice("=", 1).to_float()

	_build_ground()

	var car: CharacterBody3D = CarScript.new()
	car.name = "Car"
	car.position = Vector3(0, spawn_y, World.HOME_PAD_Z)
	car.rotation.y = -PI / 2.0   # facing east, straight along the street
	add_child(car)
	_car = car

	_state = GameState.new()
	_state.name = "GameState"
	_state.car = car
	add_child(_state)

	var atmosphere: Node3D = AtmosphereScript.new()
	atmosphere.set("target", car)
	atmosphere.set("state", _state)
	add_child(atmosphere)

	var city: Node3D = CityStreamerScript.new()
	city.set("target", car)
	# Keep the garage and the first 250 m of street east of it free of obstacles.
	# Same for the leasing depot on the north side, in the Lanes.
	var runway: Array[AABB] = [AABB(Vector3(-40, World.HOME_PAD_Y - 15.0, World.HOME_PAD_Z - 12.0), Vector3(290, 45, 24)),
		AABB(Vector3(-40, World.LEASE_PAD_Y - 15.0, World.LEASE_PAD_Z - 12.0), Vector3(290, 45, 24))]
	city.set("keep_clear", runway)
	add_child(city)
	city.call("build_all_now")
	_build_home(city)

	var traffic: Node3D = TrafficScript.new()
	traffic.set("target", car)
	add_child(traffic)

	var cam: Camera3D = ChaseCameraScript.new()
	cam.name = "ChaseCamera"
	cam.set("target", car)
	add_child(cam)
	cam.make_current()

	var sonar: Node = SonarScript.new()
	sonar.name = "Sonar"
	sonar.set("car", car)
	add_child(sonar)

	var fares: Node3D = FaresScript.new()
	fares.name = "Fares"
	fares.set("car", car)
	fares.set("state", _state)
	fares.set("city", city)
	add_child(fares)

	var needs: Node = NeedsScript.new()
	needs.name = "Needs"
	needs.set("car", car)
	needs.set("state", _state)
	needs.set("fares", fares)
	add_child(needs)
	fares.set("needs", needs)
	_state.needs = needs

	var services: Node3D = ServicesScript.new()
	services.set("target", car)
	add_child(services)

	var navigator: Node3D = NavigatorScript.new()
	navigator.set("car", car)
	navigator.set("fares", fares)
	add_child(navigator)

	_hud = HudScript.new()
	_hud.set("car", car)
	_hud.set("state", _state)
	_hud.set("fares", fares)
	_hud.set("navigator", navigator)
	_hud.set("needs", needs)
	add_child(_hud)

	var mirror: CanvasLayer = RearViewScript.new()
	mirror.set("car", car)
	add_child(mirror)

	var phone: CanvasLayer = PhoneScript.new()
	phone.set("fares", fares)
	phone.set("car", car)
	add_child(phone)

	var cutscenes: Node3D = CutscenesScript.new()
	cutscenes.name = "Cutscenes"
	cutscenes.set("car", car)
	cutscenes.set("state", _state)
	cutscenes.set("chase_cam", cam)
	cutscenes.set("overlays", [_hud, mirror, phone, navigator])
	add_child(cutscenes)
	fares.set("cutscenes", cutscenes)
	needs.set("cutscenes", cutscenes)


func _physics_process(delta: float) -> void:
	# Test helper: `godot -- --autopilot` flies along the street and turns once, for automated screenshots.
	if not _autopilot:
		return
	_autopilot_time += delta
	Input.action_press("throttle", 0.7)
	Input.action_release("yaw_left")
	# Turn left once, at the first intersection after 3 s.
	var car := get_node("Car") as Node3D
	var x := car.global_position.x
	if not _autopilot_turned and _autopilot_time > 3.0 and absf(x - World.street_centre(x)) < 1.5:
		Input.action_press("yaw_left")
		_autopilot_turned = true
	# Sonar ping every 2 s.
	if fmod(_autopilot_time, 2.0) < delta:
		(get_node("Sonar") as Node).call("ping")


func _process(delta: float) -> void:
	if Input.is_action_just_pressed("language"):
		_state.cycle_language()
	_garage(delta)
	_perf_log(delta)


## At the garage pad: G repairs the car for money.
func _garage(_delta: float) -> void:
	var p := _car.global_position
	var at_garage := absf(p.x) < 15.0 and p.z > 13.0 and p.z < World.HOME_PAD_Z + 8.0 \
		and absf(p.y - World.HOME_PAD_Y) < 6.0 and float(_car.call("speed_kmh")) < 15.0
	var dmg: float = _car.get("damage")
	if not at_garage or dmg < 1.0:
		_hud.set("garage_hint", "")
		return
	var cost := ceilf(dmg) * Economy.REPAIR_PER_PERCENT
	if _state.money >= cost:
		_hud.set("garage_hint", tr("HUD_REPAIR") % Economy.money(cost))
		if Input.is_action_just_pressed("use") and _state.spend(cost):
			_car.call("repair")
			_state.say(tr("MSG_REPAIRED") % Economy.money(cost))
			_state.save_game()
	else:
		_hud.set("garage_hint", tr("HUD_REPAIR_NO_MONEY") % Economy.money(cost))


## Test helper: `-- --perf` prints the worst and average frame time every 2 seconds.
func _perf_log(delta: float) -> void:
	if not _perf:
		return
	_perf_time += delta
	_perf_frames += 1
	_perf_worst = maxf(_perf_worst, delta)
	if _perf_time >= 2.0:
		var p := (get_node("Car") as Node3D).global_position
		print("perf: worst %.1f ms, avg %.1f ms, fps %d, car at (%d, %d, %d), damage %d%%" % [
			_perf_worst * 1000.0, _perf_time / _perf_frames * 1000.0, _perf_frames / _perf_time, p.x, p.y, p.z,
			(get_node("Car") as Node).get("damage")])
		_perf_time = 0.0
		_perf_worst = 0.0
		_perf_frames = 0


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_state.save_game()
		get_tree().quit()


func _build_ground() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(8000, 8000)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.12, 0.12, 0.11)
	Sonar.apply(mat)
	plane.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	add_child(mi)

	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	col.shape = WorldBoundaryShape3D.new()
	body.add_child(col)
	add_child(body)


## Home tower at cell (0,0) with the garage pad sticking out into the street on floor 203.
func _build_home(city: Node3D) -> void:
	var tower_h := World.CROWN_BOTTOM - 200.0
	var wall: Material = city.call("material", 1)
	_add_box(Vector3(0, tower_h / 2.0, 0), Vector3(26, tower_h, 26), wall)

	var pad_mat := StandardMaterial3D.new()
	pad_mat.albedo_color = Color(0.2, 0.2, 0.22)
	Sonar.apply(pad_mat)
	var pad_y := World.HOME_PAD_Y - 0.5
	var pad_depth := World.HOME_PAD_Z + 8.0 - 13.0   # from the tower face (z=13) to past the street centre
	var pad_z := 13.0 + pad_depth / 2.0
	_add_box(Vector3(0, pad_y, pad_z), Vector3(30, 1.0, pad_depth), pad_mat)

	var edge: StandardMaterial3D = city.call("neon", 2)
	_add_box(Vector3(-15, pad_y + 0.6, pad_z), Vector3(0.4, 0.3, pad_depth), edge, false)
	_add_box(Vector3(15, pad_y + 0.6, pad_z), Vector3(0.4, 0.3, pad_depth), edge, false)
	_add_box(Vector3(0, pad_y + 0.6, pad_z + pad_depth / 2.0), Vector3(30, 0.3, 0.4), edge, false)

	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, pad_y + 8.0, pad_z)
	lamp.omni_range = 40.0
	lamp.light_energy = 2.0
	lamp.light_color = Color(1.0, 0.75, 0.4)
	add_child(lamp)
	_build_lease_depot(city, pad_mat, pad_depth)


## The leasing company's depot: a pad on the home tower's north face in the Lanes, where a
## replacement car waits after a total loss. The sign is in-world signage (English).
func _build_lease_depot(city: Node3D, pad_mat: Material, pad_depth: float) -> void:
	var pad_y := World.LEASE_PAD_Y - 0.5
	var pad_z := -13.0 - pad_depth / 2.0
	_add_box(Vector3(0, pad_y, pad_z), Vector3(30, 1.0, pad_depth), pad_mat)
	var edge: StandardMaterial3D = city.call("neon", 4)
	_add_box(Vector3(-15, pad_y + 0.6, pad_z), Vector3(0.4, 0.3, pad_depth), edge, false)
	_add_box(Vector3(15, pad_y + 0.6, pad_z), Vector3(0.4, 0.3, pad_depth), edge, false)
	_add_box(Vector3(0, pad_y + 0.6, pad_z - pad_depth / 2.0), Vector3(30, 0.3, 0.4), edge, false)
	var sign_label := Label3D.new()
	sign_label.text = "FLY-BY-NIGHT LEASING\nno questions asked"
	sign_label.font_size = 160
	sign_label.pixel_size = 0.014
	sign_label.modulate = edge.emission
	sign_label.outline_size = 0
	sign_label.position = Vector3(0, pad_y + 9.0, -13.1)
	sign_label.rotation.y = PI   # readable from the north
	sign_label.double_sided = false
	add_child(sign_label)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, pad_y + 8.0, pad_z)
	lamp.omni_range = 40.0
	lamp.light_energy = 2.0
	lamp.light_color = Color(0.6, 0.8, 1.0)
	add_child(lamp)


func _add_box(pos: Vector3, size: Vector3, mat: Material, solid := true) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	if not solid:
		mi.position = pos
		add_child(mi)
		return
	var body := StaticBody3D.new()
	body.position = pos
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	body.add_child(mi)
	add_child(body)
