extends Node3D
## Sky, sun, day/night and smog.
## - Above the smog: light haze, plus height fog that turns everything below the smog top into a
##   solid fog floor.
## - Inside the smog: very thick distance fog that also hides the sky. Your own taxi is barely
##   visible and nothing beyond ~30 m can be seen, so you navigate by sonar.
## - Day/night follows the game clock: dark nights where the neon stands out.

var target: Node3D
var state: GameState
var cab_shot := false                      # police.gd: the camera is inside a cruiser in the smog
var indoor := false                        # the driver's room: no smog fog indoors (the window shows its own)
var menu_hour := 12.0                      # the time of day without a game clock (menu backdrop)

const SMOG_COLOR := Color(0.55, 0.5, 0.38)
const SMOG_DEEP_COLOR := Color(0.36, 0.33, 0.25)
const BANK_COLOR := Color(0.5, 0.39, 0.24)       # the smog bank seen from outside: dirty ochre-brown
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
var _sky_mat: ShaderMaterial              # shaders/sky.gdshader (gradient, sun, storm and smog bands)
var _horizon := SKY_HORIZON_DAY            # current sky horizon colour (also tints the haze)
var _sky_clock := 0.0
var _sky_due := true                       # push sky / sun values this frame (see _process)
var storm_color := Color(0.33, 0.34, 0.38)   # the storm band in the sky; set by Coast (lightning)

const SKY_UPDATE := 0.1
var _bank: CloudWall                       # billowing smog bank along the city's south edge
const MIST_DENSITY := 0.0032              # the fog in the bank's skirt, outside the city (~300 m of view)
var _misty := 0.0
var _stormy := 0.0                         # 0 inland .. 1 out over the sea (haze turns storm-grey)

const STORM_HAZE := Color(0.42, 0.44, 0.48)
const AIR_HAZE := Color(0.5, 0.62, 0.82)        # air perspective above the smog: blue-grey distance haze
const AIR_DENSITY := 0.0017                     # haze density above the smog (was 0.0012: towers looked too crisp)
const AIR_AERIAL := 0.55                        # how much far towers take the sky's colour
const STORM_SKY_TOP := 1200.0              # the storm's height in the sky (sets how tall it looks from afar)


func _ready() -> void:
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = load("res://shaders/sky.gdshader")
	_sky_mat.set_shader_parameter("storm_z", World.STORM_Z)
	_sky_mat.set_shader_parameter("storm_top", STORM_SKY_TOP)
	_sky_mat.set_shader_parameter("bank_z", World.CITY_EDGE_Z + 30.0)
	_sky_mat.set_shader_parameter("bank_top", World.SMOG_TOP + 60.0)
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.015
	noise.fractal_octaves = 3
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.generate_mipmaps = true
	tex.noise = noise
	_sky_mat.set_shader_parameter("noise_tex", tex)
	_set_sky(SKY_TOP_DAY, SKY_HORIZON_DAY, Color(0.45, 0.38, 0.3))
	var sky := Sky.new()
	sky.sky_material = _sky_mat
	# Changes often (clock, position, lightning): the fast update path. Its values are only pushed
	# about 10 times a second (_push_sky).
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_REALTIME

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
	add_to_group("atmosphere")
	_env.fog_enabled = true
	_env.fog_height = World.SMOG_TOP          # the smog layer starts below this height
	_env.fog_height_density = 0.06

	var world_env := WorldEnvironment.new()
	world_env.environment = _env
	add_child(world_env)

	_sun = DirectionalLight3D.new()
	_sun.light_color = Color(1.0, 0.9, 0.78)
	apply_quality()
	add_to_group("sky")
	_sun.directional_shadow_max_distance = 500.0
	add_child(_sun)
	_build_bank()
	_update(World.SMOG_TOP + 100.0, 12.0)


func apply_quality() -> void:
	var low := Career.quality() == "low"
	_sun.shadow_enabled = not low
	_env.glow_enabled = not low


## A billowing cloud front just outside the last tower row, the full smog height, seen from the
## suburbs. Inside the city the distance fog hides it anyway.
func _build_bank() -> void:
	_bank = CloudWall.new()
	_bank.front_z = World.CITY_EDGE_Z + 30.0   # last tower faces are at ~EDGE - 12
	_bank.facing = 1.0
	_bank.top = World.SMOG_TOP
	_bank.top_jitter = 170.0
	_bank.puff_size = 190.0
	_bank.salt = 1
	_bank.skirt = 520.0      # the lower, the further out over the wasteland and the first gardens (owner)
	_bank.mist = 300.0
	_bank.target = target
	add_child(_bank)
	# Gaps between the puffs show the smog volume behind them (smog_volume.gd), not clear towers.


func _process(delta: float) -> void:
	if target:
		var p := target.global_position
		# Anything the sky depends on (its colours, the sun, where you are, the storm colour) is only
		# updated about 10 times a second: every change re-renders the sky's reflection lighting.
		_sky_clock += delta
		_sky_due = _sky_clock >= SKY_UPDATE
		if _sky_due:
			_sky_clock = 0.0
			_sky_mat.set_shader_parameter("player_pos", p)
			_sky_mat.set_shader_parameter("storm_color", Vector3(storm_color.r, storm_color.g, storm_color.b))
		_stormy = smoothstep(World.BEACH_Z - 900.0, World.SEA_Z + 200.0, p.z)
		_update(p.y, state.hour() if state else menu_hour, World.smog_amount(p.z))


func _set_sky(top: Color, hor: Color, ground_hor: Color) -> void:
	_horizon = hor
	if not _sky_due:
		return
	_sky_mat.set_shader_parameter("top_color", Vector3(top.r, top.g, top.b))
	_sky_mat.set_shader_parameter("horizon_color", Vector3(hor.r, hor.g, hor.b))
	_sky_mat.set_shader_parameter("ground_horizon", Vector3(ground_hor.r, ground_hor.g, ground_hor.b))


## `smog`: 1 in the city, 0 out past the south edge (clear air over the suburbs and the sea).
func _update(y: float, hour: float, smog := 1.0) -> void:
	# 0 = inside the smog, 1 = above it (or out of the city, where there's no smog).
	var t := maxf(smoothstep(World.SMOG_TOP - 50.0, World.SMOG_TOP + 5.0, y), 1.0 - smog)
	# Sun height: 1 at noon, 0 at 06:00 / 18:00, negative at night.
	var sun_up := sin((hour - 6.0) / 24.0 * TAU)
	var daylight := clampf(sun_up * 1.6 + 0.5, 0.0, 1.0)   # dawn/dusk already fairly bright

	if _sky_due:
		_sun.rotation_degrees = Vector3(-8.0 - 62.0 * maxf(sun_up, 0.0), -35.0 + (hour - 12.0) * 10.0, 0.0)
		_sun.light_energy = lerpf(0.35, 1.0, t) * lerpf(0.04, 1.0, daylight)
	_set_sky(SKY_TOP_NIGHT.lerp(SKY_TOP_DAY, daylight), SKY_HORIZON_NIGHT.lerp(SKY_HORIZON_DAY, daylight),
		Color(0.45, 0.38, 0.3))
	if Models.ENABLED:
		# Dusk peaks around sunrise/sunset (sun near the horizon).
		var dusk := clampf(1.0 - absf(sun_up) * 3.0, 0.0, 1.0)
		var top := VICE_TOP_NIGHT.lerp(VICE_TOP_DAY, daylight).lerp(VICE_TOP_DUSK, dusk * 0.8)
		var hor := VICE_HORIZON_NIGHT.lerp(VICE_HORIZON_DAY, daylight).lerp(VICE_HORIZON_DUSK, dusk)
		_set_sky(top, hor, hor.darkened(0.3))
		if _sky_due:
			_sun.light_color = VICE_SUN_DAY.lerp(VICE_SUN_DUSK, dusk)
		# Richer colour above the smog only; inside the smog it stays brown and murky.
		_env.adjustment_saturation = lerpf(1.0, 1.25, t)
		_env.adjustment_contrast = lerpf(1.0, 1.06, t)
	# The smog bank in the sky (north): only seen from outside the city.
	if _sky_due:
		_sky_mat.set_shader_parameter("bank_strength", 1.0 - smog)
		var bank_sky := BANK_COLOR * lerpf(0.12, 0.9, daylight)
		_sky_mat.set_shader_parameter("bank_color", Vector3(bank_sky.r, bank_sky.g, bank_sky.b))
	_env.ambient_light_energy = lerpf(0.3, 1.0, daylight)
	# Tower windows switch on gradually from dusk (see shaders/tower_wall.gdshader).
	RenderingServer.global_shader_parameter_set("city_night", 1.0 - smoothstep(0.15, 0.8, daylight))

	# Clean air out on the coast: much thinner haze than above the city, so the storm and the
	# smog bank stand out from far away.
	_env.fog_density = lerpf(0.11, AIR_DENSITY, t) * lerpf(0.4, 1.0, smog)
	_misty = _bank.inside(target.global_position) * (1.0 - smog) if target and _bank else 0.0
	_env.fog_density = maxf(_env.fog_density, MIST_DENSITY * _misty)   # flying through the smog's skirt
	_env.fog_sky_affect = lerpf(lerpf(1.0, 0.25, t), 1.0, _misty)
	# Air perspective above the smog: far towers fade into the colour of the sky behind them
	# (the engine's aerial perspective), plus the cool blue haze below. None inside the smog.
	_env.fog_aerial_perspective = AIR_AERIAL * t * t
	# The fog floor seen from above belongs to the city: none over the suburbs (the bank shows the
	# city's smog from there).
	_env.fog_height_density = lerpf(0.0, 0.06, t) * smog
	if cab_shot:   # height fog ignores distance: by the city's edge it filled the cruiser's cab
		_env.fog_height_density = 0.0
	if indoor:
		_env.fog_density = 0.0
		_env.fog_height_density = 0.0
	if _sun.visible == indoor:
		_sun.visible = not indoor   # walls don't block a light without shadows: no sun indoors
	# Inside the smog: brown. Rising out of it the haze turns a cool, sky-tinted blue.
	var air := AIR_HAZE.lerp(_horizon, 0.2)
	var smog_light := SMOG_DEEP_COLOR.lerp(SMOG_COLOR, t).lerp(air, t * t) * lerpf(0.18, 1.0, daylight)
	# Out of the city the haze takes the horizon colour, toned down (a softer pink haze).
	var clear_haze := _horizon.lerp(Color(0.62, 0.6, 0.62) * lerpf(0.2, 1.0, daylight), 0.45)
	# Near the sea the haze turns storm-grey: no pink glow over the water in front of the storm.
	clear_haze = clear_haze.lerp(STORM_HAZE * lerpf(0.15, 1.0, daylight), _stormy * 0.85)
	clear_haze = clear_haze.lerp(BANK_COLOR * lerpf(0.12, 1.0, daylight), _misty * 0.7)
	_env.fog_light_color = smog_light.lerp(clear_haze, 1.0 - smog)
	# Cloud puffs and haze sheets draw their own fog with these (cloud_puff / haze_sheet shaders).
	RenderingServer.global_shader_parameter_set("fog_now_density", _env.fog_density)
	var fc := _env.fog_light_color
	RenderingServer.global_shader_parameter_set("fog_now_color", Vector3(fc.r, fc.g, fc.b))
	_bank.set_color(BANK_COLOR * lerpf(0.12, 0.9, daylight))
	# The city's smog seen from outside (smog_volume.gdshader): the bank's brown, a little deeper.
	var inner := SMOG_DEEP_COLOR.lerp(BANK_COLOR, 0.5) * lerpf(0.1, 0.85, daylight)
	RenderingServer.global_shader_parameter_set("smog_view_color", Vector3(inner.r, inner.g, inner.b))
	# Cloud puffs are lit like balls from this direction (cloud_puff.gdshader).
	RenderingServer.global_shader_parameter_set("sun_dir", _sun.global_transform.basis.z)
