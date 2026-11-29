extends Node3D
## Sky, sun and smog.
## Smog = height fog: every surface below the smog top fades into solid fog, so inside the smog
## the buildings are invisible (lidar will reveal them later). The player's taxi ignores fog
## (its materials have disable_fog), so you can always see yourself.

var target: Node3D   # kept for API compatibility; the smog is static now

const SMOG_COLOR := Color(0.55, 0.5, 0.38)


func _ready() -> void:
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
	env.fog_light_color = SMOG_COLOR
	env.fog_density = 0.0012
	env.fog_sky_affect = 0.25
	env.fog_height = World.SMOG_TOP          # the smog layer starts below this height
	env.fog_height_density = 0.06

	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -35, 0)
	sun.light_color = Color(1.0, 0.9, 0.78)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 500.0
	add_child(sun)
