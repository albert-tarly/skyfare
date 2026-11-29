extends Node3D
## Sky, sun, day/night and smog.
## - Above the smog: light haze, plus height fog that turns everything below the smog top into a
##   solid fog floor.
## - Inside the smog: very thick distance fog that also hides the sky. Your own taxi is barely
##   visible and nothing beyond ~30 m can be seen, so you navigate by sonar.
## - Day/night follows the game clock: dark nights where the neon stands out.

var target: Node3D
var state: GameState

const SMOG_COLOR := Color(0.55, 0.5, 0.38)
const SMOG_DEEP_COLOR := Color(0.36, 0.33, 0.25)
const SKY_TOP_DAY := Color(0.22, 0.27, 0.42)
const SKY_TOP_NIGHT := Color(0.02, 0.025, 0.06)
const SKY_HORIZON_DAY := Color(0.78, 0.6, 0.48)
const SKY_HORIZON_NIGHT := Color(0.16, 0.09, 0.14)
# Vice-look experiment (Models.ENABLED): pastel day, hot pink sunset, magenta city glow at night.
const VICE_TOP_DAY := Color(0.3, 0.52, 0.85)
const VICE_HORIZON_DAY := Color(1.0, 0.7, 0.62)
const VICE_TOP_DUSK := Color(0.32, 0.2, 0.55)
const VICE_HORIZON_DUSK := Color(1.0, 0.38, 0.42)
const VICE_TOP_NIGHT := Color(0.04, 0.02, 0.1)
const VICE_HORIZON_NIGHT := Color(0.32, 0.07, 0.28)
const VICE_SUN_DAY := Color(1.0, 0.92, 0.8)
const VICE_SUN_DUSK := Color(1.0, 0.66, 0.5)

var _env: Environment
var _sun: DirectionalLight3D
var _sky_mat: ProceduralSkyMaterial


func _ready() -> void:
	_sky_mat = ProceduralSkyMaterial.new()
	_sky_mat.sky_top_color = SKY_TOP_DAY
	_sky_mat.sky_horizon_color = SKY_HORIZON_DAY
	_sky_mat.ground_horizon_color = Color(0.45, 0.38, 0.3)
	_sky_mat.ground_bottom_color = Color(0.1, 0.1, 0.1)
	var sky := Sky.new()
	sky.sky_material = _sky_mat

	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.glow_enabled = true
	if Models.ENABLED:   # softer, wider neon bloom
		_env.glow_intensity = 1.0
		_env.glow_bloom = 0.04
		_env.glow_hdr_threshold = 0.85
		_env.adjustment_enabled = true
	_env.fog_enabled = true
	_env.fog_height = World.SMOG_TOP          # the smog layer starts below this height
	_env.fog_height_density = 0.06

	var world_env := WorldEnvironment.new()
	world_env.environment = _env
	add_child(world_env)

	_sun = DirectionalLight3D.new()
	_sun.light_color = Color(1.0, 0.9, 0.78)
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 500.0
	add_child(_sun)
	_update(World.SMOG_TOP + 100.0, 12.0)


func _process(_delta: float) -> void:
	if target:
		_update(target.global_position.y, state.hour() if state else 12.0)


func _update(y: float, hour: float) -> void:
	# 0 = inside the smog, 1 = above it.
	var t := smoothstep(World.SMOG_TOP - 50.0, World.SMOG_TOP + 5.0, y)
	# Sun height: 1 at noon, 0 at 06:00 / 18:00, negative at night.
	var sun_up := sin((hour - 6.0) / 24.0 * TAU)
	var daylight := clampf(sun_up * 1.6 + 0.5, 0.0, 1.0)   # dawn/dusk already fairly bright

	_sun.rotation_degrees = Vector3(-8.0 - 62.0 * maxf(sun_up, 0.0), -35.0 + (hour - 12.0) * 10.0, 0.0)
	_sun.light_energy = lerpf(0.35, 1.0, t) * lerpf(0.04, 1.0, daylight)
	_sky_mat.sky_top_color = SKY_TOP_NIGHT.lerp(SKY_TOP_DAY, daylight)
	_sky_mat.sky_horizon_color = SKY_HORIZON_NIGHT.lerp(SKY_HORIZON_DAY, daylight)
	if Models.ENABLED:
		# Dusk peaks around sunrise/sunset (sun near the horizon).
		var dusk := clampf(1.0 - absf(sun_up) * 3.0, 0.0, 1.0)
		var top := VICE_TOP_NIGHT.lerp(VICE_TOP_DAY, daylight).lerp(VICE_TOP_DUSK, dusk * 0.8)
		var hor := VICE_HORIZON_NIGHT.lerp(VICE_HORIZON_DAY, daylight).lerp(VICE_HORIZON_DUSK, dusk)
		_sky_mat.sky_top_color = top
		_sky_mat.sky_horizon_color = hor
		_sky_mat.ground_horizon_color = hor.darkened(0.3)
		_sun.light_color = VICE_SUN_DAY.lerp(VICE_SUN_DUSK, dusk)
		# Richer colour above the smog only; inside the smog it stays brown and murky.
		_env.adjustment_saturation = lerpf(1.0, 1.25, t)
		_env.adjustment_contrast = lerpf(1.0, 1.06, t)
	_env.ambient_light_energy = lerpf(0.3, 1.0, daylight)
	# Tower windows switch on gradually from dusk (see shaders/tower_wall.gdshader).
	RenderingServer.global_shader_parameter_set("city_night", 1.0 - smoothstep(0.15, 0.8, daylight))

	_env.fog_density = lerpf(0.11, 0.0012, t)
	_env.fog_sky_affect = lerpf(1.0, 0.25, t)
	_env.fog_height_density = lerpf(0.0, 0.06, t)
	_env.fog_light_color = SMOG_DEEP_COLOR.lerp(SMOG_COLOR, t) * lerpf(0.18, 1.0, daylight)
