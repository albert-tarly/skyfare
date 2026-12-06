extends Node3D
## The south coast past the suburbs (see World): the sea and the storm wall on the horizon.
## The beach itself is built per cell by SuburbGen. Flying into the storm turns you back.
## Both follow the player east-west so the coast never ends.

var car: CharacterBody3D
var state: GameState
var atmosphere: Node                          # gets the storm colour for the sky band

const STORM_HEIGHT := 650.0                   # top of the billowing front
const STORM_SKY_TOP := 2600.0                 # the grey storm sky behind it fades out up to here
const STORM_STOP := World.STORM_Z - 60.0      # furthest south the taxi can go

const WATER_Y := World.SEA_LEVEL - 0.6
const NEAR_HALF := 320.0                      # the detailed wave patch: 640 m square
const NEAR_CELL := 3.0                        # its grid spacing (m)

var _sea: MeshInstance3D                      # flat far plane
var _far_mat: ShaderMaterial
var _near: MeshInstance3D                     # wave patch around the camera
var _storm: CloudWall
var _flash := 0.0
var _warned := false


func _ready() -> void:
	var ripples := _noise_texture(512, 0.02, true)
	var foam := _noise_texture(256, 0.03, false)
	var shader: Shader = load("res://shaders/sea.gdshader")
	# Far plane: flat, everywhere.
	var quad := PlaneMesh.new()
	quad.size = Vector2(14000.0, World.STORM_Z - World.SEA_Z + 3000.0)
	_far_mat = _sea_material(shader, ripples, foam, 0.0)
	quad.material = _far_mat
	_sea = MeshInstance3D.new()
	_sea.mesh = quad
	_sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# North edge a little under the beach, so the sand slope dips into the water.
	_sea.position = Vector3(0, WATER_Y, World.SEA_Z - 120.0 + quad.size.y / 2.0)
	add_child(_sea)
	# Detailed patch with waves around the camera, when it's near the sea.
	var grid := PlaneMesh.new()
	grid.size = Vector2(NEAR_HALF * 2.0, NEAR_HALF * 2.0)
	grid.subdivide_width = int(NEAR_HALF * 2.0 / NEAR_CELL) - 1
	grid.subdivide_depth = grid.subdivide_width
	grid.material = _sea_material(shader, ripples, foam, 1.0)
	_near = MeshInstance3D.new()
	_near.mesh = grid
	_near.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_near.extra_cull_margin = 4.0   # the waves move it up and down
	_near.visible = false
	add_child(_near)

	# Storm wall: a dark, billowing cloud front facing the land.
	_storm = CloudWall.new()
	_storm.front_z = World.STORM_Z - 40.0
	_storm.facing = -1.0
	_storm.top = STORM_HEIGHT
	_storm.top_jitter = 140.0
	_storm.puff_size = 170.0
	_storm.salt = 2
	# Only seen up close (from about the shoreline); from further away the storm band painted in the
	# sky (shaders/sky.gdshader) is the storm.
	_storm.max_dist = 1400.0
	_storm.backlit = true
	_storm.target = car
	add_child(_storm)
	# Overcast storm sky right behind the front, out of reach (the storm stops you first).
	_storm.add_sheet(340.0, STORM_SKY_TOP, 1500.0, 0.96, 0.75, 1.15)


func _sea_material(shader: Shader, ripples: Texture2D, foam: Texture2D, waves: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("shore_z", World.SEA_Z)
	m.set_shader_parameter("wave_amp", waves)
	m.set_shader_parameter("ripples", ripples)
	m.set_shader_parameter("foam_noise", foam)
	Sonar.apply(m)
	return m


static func _noise_texture(size: int, freq: float, normal_map: bool) -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = freq
	noise.fractal_octaves = 4
	var tex := NoiseTexture2D.new()
	tex.width = size
	tex.height = size
	tex.seamless = true
	tex.generate_mipmaps = true
	tex.as_normal_map = normal_map
	tex.bump_strength = 6.0
	tex.noise = noise
	return tex


func _process(delta: float) -> void:
	if not car:
		return
	var p := car.global_position
	_sea.position.x = p.x
	# The wave patch follows the camera (snapped to its grid so the waves don't swim) while it's
	# low and near the sea; the far plane leaves a hole where it is.
	var cam := get_viewport().get_camera_3d()
	var eye := cam.global_position if cam else p
	var near_on := eye.z > World.SEA_Z - NEAR_HALF * 0.8 and eye.y < 350.0
	_near.visible = near_on
	if near_on:
		var c := Vector2(snappedf(eye.x, NEAR_CELL), snappedf(maxf(eye.z, World.SEA_Z - NEAR_HALF * 0.5), NEAR_CELL))
		_near.global_position = Vector3(c.x, WATER_Y, c.y)
		(_near.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("near_centre", c)
		(_near.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("near_half", NEAR_HALF)
		_far_mat.set_shader_parameter("near_centre", c)
		_far_mat.set_shader_parameter("near_half", NEAR_HALF)
	else:
		_far_mat.set_shader_parameter("near_half", 0.0)
	# Lightning: now and then the storm lights up for a moment.
	_flash = maxf(0.0, _flash - delta * 4.0)
	if p.z > World.BEACH_Z - 500.0 and randf() < delta * 0.25:
		_flash = 1.0
	# Same day/night curve as atmosphere.gd's city_night.
	var hour := state.hour() if state else 12.0
	var daylight := clampf(sin((hour - 6.0) / 24.0 * TAU) * 1.6 + 0.5, 0.0, 1.0)
	var night := 1.0 - smoothstep(0.15, 0.8, daylight)
	var base := Color(0.3, 0.31, 0.35).lerp(Color(0.05, 0.05, 0.08), night)
	var storm := base.lerp(Color(0.75, 0.78, 0.95), _flash * (0.5 + 0.5 * randf()))
	# Backlit puffs come out darker than this; the storm band in the sky (and so its reflection in
	# the sea) uses it a touch lighter, so the front reads as the darkest mass in front of it.
	_storm.set_color(storm)
	if atmosphere:
		atmosphere.set("storm_color", storm * 1.1)


func _physics_process(_delta: float) -> void:
	if not car:
		return
	var p := car.global_position
	if p.z > STORM_STOP:
		# The storm throws you back out: hard stop at its edge.
		car.global_position.z = STORM_STOP
		if car.velocity.z > 0.0:
			car.velocity.z = -4.0
		if not _warned and state:
			state.say(tr("MSG_STORM"), "warn")
			_warned = true
	elif p.z < STORM_STOP - 300.0:
		_warned = false
