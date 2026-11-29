extends Node3D
## M0 grey box: builds a placeholder city, the flying car, camera and HUD in code.
## Low smog is faked with height fog: below ~90 m visibility drops sharply.

const CarScript := preload("res://scripts/car.gd")
const ChaseCameraScript := preload("res://scripts/chase_camera.gd")
const HudScript := preload("res://scripts/hud.gd")

const GRID := 9           # blocks from the centre in each direction
const BLOCK := 70.0       # metres between building centres
const HOME_PAD_HEIGHT := 115.0

var rng := RandomNumberGenerator.new()
var _materials: Array[StandardMaterial3D] = []
var _neon: Array[StandardMaterial3D] = []


func _ready() -> void:
	rng.seed = 2049
	InputSetup.register()
	_make_materials()
	_build_environment()
	_build_ground()
	_build_city()

	var car: CharacterBody3D = CarScript.new()
	car.name = "Car"
	car.position = Vector3(0, HOME_PAD_HEIGHT + 3.0, 0)
	add_child(car)

	var cam: Camera3D = ChaseCameraScript.new()
	cam.name = "ChaseCamera"
	cam.set("target", car)
	add_child(cam)
	cam.make_current()

	var hud: CanvasLayer = HudScript.new()
	hud.set("car", car)
	add_child(hud)

	# Test helper: `godot -- --autopilot` flies forward and turns slightly, for automated screenshots.
	if "--autopilot" in OS.get_cmdline_user_args():
		Input.action_press("throttle", 0.8)
		Input.action_press("yaw_left", 0.25)
		Input.action_press("descend", 0.4)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_tree().quit()


func _make_materials() -> void:
	for shade in [0.25, 0.32, 0.4, 0.48, 0.55]:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(shade, shade * 0.97, shade * 1.05)
		m.roughness = 0.9
		_materials.append(m)
	for c in [Color(1, 0.2, 0.6), Color(0.2, 0.9, 1), Color(1, 0.6, 0.1), Color(0.5, 1, 0.3)]:
		var n := StandardMaterial3D.new()
		n.albedo_color = c
		n.emission_enabled = true
		n.emission = c
		n.emission_energy_multiplier = 3.0
		_neon.append(n)


func _build_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.22, 0.27, 0.42)
	sky_mat.sky_horizon_color = Color(0.78, 0.6, 0.48)
	sky_mat.ground_horizon_color = Color(0.45, 0.38, 0.3)
	sky_mat.ground_bottom_color = Color(0.1, 0.1, 0.1)
	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.fog_enabled = true
	env.fog_light_color = Color(0.55, 0.5, 0.38)
	env.fog_density = 0.0012
	env.fog_sky_affect = 0.25
	env.fog_height = 90.0           # the smog layer starts below this height
	env.fog_height_density = 0.06

	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -35, 0)
	sun.light_color = Color(1.0, 0.9, 0.78)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 400.0
	add_child(sun)


func _build_ground() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(4000, 4000)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.12, 0.12, 0.11)
	plane.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	add_child(mi)

	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	col.shape = WorldBoundaryShape3D.new()
	body.add_child(col)
	add_child(body)


func _build_city() -> void:
	for i in range(-GRID, GRID + 1):
		for j in range(-GRID, GRID + 1):
			var centre := Vector3(i * BLOCK, 0, j * BLOCK)
			if i == 0 and j == 0:
				_build_home_pad(centre)
				continue
			if rng.randf() < 0.12:
				continue  # empty lot
			_build_tower(centre, Vector2(i, j).length() / GRID)


func _build_tower(centre: Vector3, dist_from_centre: float) -> void:
	var w := rng.randf_range(20.0, 46.0)
	var d := rng.randf_range(20.0, 46.0)
	var h := maxf(30.0, lerpf(380.0, 80.0, dist_from_centre) * rng.randf_range(0.4, 1.3))
	var mat := _materials[rng.randi() % _materials.size()]
	_add_box(centre + Vector3(0, h / 2.0, 0), Vector3(w, h, d), mat)

	# Set-back upper tier on tall towers.
	if h > 160.0 and rng.randf() < 0.6:
		var h2 := h * rng.randf_range(0.2, 0.5)
		_add_box(centre + Vector3(0, h + h2 / 2.0, 0), Vector3(w * 0.6, h2, d * 0.6), mat)

	# Neon sign sticking out of a face (also an obstacle).
	if rng.randf() < 0.55:
		var y := rng.randf_range(20.0, h - 5.0)
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		_add_box(centre + Vector3(0, y, side * (d / 2.0 + 0.4)), Vector3(w * 0.5, 4.0, 0.6),
			_neon[rng.randi() % _neon.size()])

	# Balcony / construction ledge.
	if rng.randf() < 0.35:
		var y2 := rng.randf_range(15.0, h - 5.0)
		var side2 := 1.0 if rng.randf() < 0.5 else -1.0
		_add_box(centre + Vector3(side2 * (w / 2.0 + 3.0), y2, 0), Vector3(6.0, 1.0, d * 0.7), mat)


func _build_home_pad(centre: Vector3) -> void:
	var mat := _materials[1]
	_add_box(centre + Vector3(0, HOME_PAD_HEIGHT / 2.0, 0), Vector3(26, HOME_PAD_HEIGHT, 26), mat)
	var pad := StandardMaterial3D.new()
	pad.albedo_color = Color(0.2, 0.2, 0.22)
	_add_box(centre + Vector3(0, HOME_PAD_HEIGHT + 0.25, 0), Vector3(34, 0.5, 34), pad)
	var edge := _neon[2]
	for s in [-1.0, 1.0]:
		_add_box(centre + Vector3(s * 17.0, HOME_PAD_HEIGHT + 0.6, 0), Vector3(0.4, 0.3, 34), edge, false)
		_add_box(centre + Vector3(0, HOME_PAD_HEIGHT + 0.6, s * 17.0), Vector3(34, 0.3, 0.4), edge, false)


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
