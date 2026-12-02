shader_type spatial;
// One billowing cloud puff of a CloudWall (MultiMesh): a camera-facing disc whose ragged edge comes
// from a noise texture that slowly turns (rolling, haboob-like), shaded like a ball lit by the
// sun (global sun_dir), so a stack of puffs reads as a round, lumpy volume instead of flat sheets.
// Instance custom data: x = seed 0..1, y = spin speed (signed).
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
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

varying vec3 centre;
varying float radius;
varying float seed;
varying float spin;

void vertex() {
	radius = length(MODEL_MATRIX[0].xyz) * 0.5;
	seed = INSTANCE_CUSTOM.x;
	spin = INSTANCE_CUSTOM.y;
	centre = MODEL_MATRIX[3].xyz;
	// Slow drift and bobbing, different for every puff.
	centre += vec3(sin(TIME * 0.021 + seed * 40.0) * 9.0, sin(TIME * 0.033 + seed * 17.0) * 6.0, 0.0);
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	vec3 world = centre + (right * VERTEX.x + up * VERTEX.y) * radius * 2.0;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) {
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
	float shade = mix(0.5, 1.3, lit);
	// Backlit (storm): a dark body, darkest at the base of the wall, only a faint lighter rim along
	// the puff's upper edge; no bright sunny tops.
	float body = mix(0.55, 0.85, clamp(centre.y / wall_top, 0.0, 1.0));
	float rim = smoothstep(0.55, 0.95, r) * smoothstep(0.0, 0.6, p.y) * 0.25;
	shade = mix(shade, body + rim, backlit);
	vec3 col = color * shade * (0.8 + 0.4 * n2);
	float dist = distance(centre, CAMERA_POSITION_WORLD) - radius * 0.7;
	alpha *= smoothstep(near_fade * 0.2, near_fade, dist);
	// Fog: tint towards the fog colour, and once mostly fogged fade out completely (a fog-coloured
	// but solid puff would still show as a pale silhouette against the sky).
	float fog = 1.0 - exp(-fog_now_density * max(dist, 0.0));
	col = mix(col, fog_now_color, fog);
	alpha *= 1.0 - smoothstep(0.5, 0.9, fog);
	alpha *= 1.0 - smoothstep(max_dist * 0.6, max_dist, dist);
	if (alpha < 0.01) {
		discard;
	}
	if (alpha < 0.01) {
		discard;
	}
	ALBEDO = col;
	ALPHA = alpha;
}
