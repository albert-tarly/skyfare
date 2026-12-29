shader_type spatial;
// One billowing cloud puff of a CloudWall (MultiMesh): a camera-facing disc whose ragged edge comes
// from a noise texture that slowly turns (rolling, haboob-like), shaded like a ball lit by the
// sun (global sun_dir), so a stack of puffs reads as a round, lumpy volume instead of flat sheets.
// Instance custom data: x = seed 0..1, y = spin speed (signed), z = metres a drifting wisp goes (0 = the wall), w = its flatness.
// The engine fog is off here; the same exponential fog is applied by hand from the globals
// atmosphere.gd sets every frame (density and colour), so puffs vanish inside the smog like
// everything else and fade with distance elsewhere.
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled, skip_vertex_transform, fog_disabled;

global uniform vec3 sun_dir;              // towards the sun (world), set by atmosphere.gd
global uniform float fog_now_density;
global uniform vec3 fog_now_color;

uniform vec3 color : source_color = vec3(0.45, 0.4, 0.3);
uniform float opacity = 0.95;
uniform float near_fade = 140.0;          // fades out when the camera is this close (flying through)
uniform float max_dist = 1000000.0;       // ... and beyond this (the storm: only seen from nearby)
uniform float backlit = 0.0;              // 1: storm lighting (dark body, faint rim) instead of sunlit balls
uniform float wall_top = 1000.0;          // for the backlit base-to-top shading
uniform float soft = 0.0;                 // > 0: fades out this close to whatever it runs into (ground, houses, towers)
uniform float out_way = 1.0;
uniform float wall_z = 0.0;
uniform float skirt = 0.0;                // the slope thins out towards its foot (CloudWall.reach)
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

varying vec3 centre;
varying float radius;
varying float seed;
varying float spin;
varying float age;       // a drifting wisp: 0 just formed .. 1 gone; -1 = part of the wall
varying float flat_k;
varying float seen;      // what's left of it by distance and fog, the same all over a puff
varying float fog;

void vertex() {
	radius = length(MODEL_MATRIX[0].xyz) * 0.5;
	seed = INSTANCE_CUSTOM.x;
	spin = INSTANCE_CUSTOM.y;
	centre = MODEL_MATRIX[3].xyz;
	// Slow drift and bobbing, different for every puff.
	centre += vec3(sin(TIME * 0.021 + seed * 40.0) * 9.0, sin(TIME * 0.033 + seed * 17.0) * 6.0, 0.0);
	age = -1.0;
	flat_k = 1.0;
	if (INSTANCE_CUSTOM.z > 0.0) {   // mist sliding down the slope and out over the ground
		flat_k = INSTANCE_CUSTOM.w;
		age = fract(TIME * 7.0 / INSTANCE_CUSTOM.z * 0.35 + seed * 13.0);
		float go = INSTANCE_CUSTOM.z * (age - 0.3);
		float steep = clamp(centre.y / wall_top, 0.0, 1.0);
		centre.z += out_way * go;
		centre.y = max(centre.y - go * steep * 4.0, min(centre.y, 12.0));
		radius *= 0.8 + 0.45 * age;
	}
	float dist = distance(centre, CAMERA_POSITION_WORLD) - radius * 0.7;
	fog = 1.0 - exp(-fog_now_density * max(dist, 0.0));
	seen = smoothstep(near_fade * 0.2, near_fade, dist) * (1.0 - smoothstep(0.75, 0.98, fog)) * (1.0 - smoothstep(max_dist * 0.6, max_dist, dist));
	if (age >= 0.0) {
		seen *= smoothstep(0.0, 0.3, age) * (1.0 - smoothstep(0.55, 1.0, age)) * (flat_k < 0.4 ? 0.55 : 0.75);
	}
	if (skirt > 0.0) {
		seen *= mix(1.0, 0.42, smoothstep(0.35, 1.0, (centre.z - wall_z) * out_way / skirt));
	}
	if (seen < 0.015) {
		radius = 0.0;    // nothing of it to see: not a pixel drawn
	}
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	vec3 world = centre + (right * VERTEX.x + up * VERTEX.y * flat_k) * radius * 2.0;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 0.98) {
		discard;
	}
	float a = TIME * spin + seed * 6.283;
	mat2 rot = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
	vec2 q = rot * p;
	float n = texture(noise_tex, q * 0.35 + vec2(seed * 7.0, seed * 3.0)).r;
	float n2 = texture(noise_tex, q * 0.9 + vec2(seed * 2.0, 0.5)).r;
	float edge = 0.72 + (n - 0.5) * 0.45 + (n2 - 0.5) * 0.2;
	float alpha = (1.0 - smoothstep(edge - 0.25, edge + 0.05, r)) * opacity;
	// Ball lighting: a sphere normal from the disc position, in world space.
	vec3 nrm = normalize((INV_VIEW_MATRIX * vec4(p.x, p.y, sqrt(max(0.0, 1.0 - r * r)), 0.0)).xyz);
	float lit = clamp(dot(nrm, normalize(sun_dir)) * 0.5 + 0.5, 0.0, 1.0);
	float shade = mix(0.5, 1.3, age < 0.0 ? lit : 0.25 + 0.6 * lit);
	// Backlit (storm): a dark body, darkest at the base of the wall, only a faint lighter rim along
	// the puff's upper edge; no bright sunny tops.
	float body = mix(0.55, 0.85, clamp(centre.y / wall_top, 0.0, 1.0));
	float rim = smoothstep(0.55, 0.95, r) * smoothstep(0.0, 0.6, p.y) * 0.25;
	shade = mix(shade, body + rim, backlit);
	vec3 col = color * shade * (0.8 + 0.4 * n2);
	alpha *= seen;
	if (age >= 0.0) {
		alpha *= 1.0 - 0.6 * r * r;
	}
	if (alpha < 0.01) {
		discard;
	}
	if (soft > 0.0) {
		vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_tex, SCREEN_UV).r, 1.0);
		alpha *= smoothstep(0.0, age >= 0.0 && flat_k < 0.4 ? soft * 0.6 : soft, VERTEX.z - behind.z / behind.w);
	}
	// Fog: tint towards the fog colour; once mostly fogged it has faded out completely (`seen`): a fog-coloured
	// but solid puff would still show as a pale silhouette against the sky.
	col = mix(col, fog_now_color, fog);
	if (alpha < 0.01) {
		discard;
	}
	ALBEDO = col;
	ALPHA = alpha;
}
