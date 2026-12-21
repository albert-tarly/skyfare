shader_type spatial;
// Tower walls with procedural windows that light up in the evening.
// No textures: each vertical face is split into window cells in world space (one per floor);
// a hash decides which cells are lit. `city_night` (0 = day, 1 = night) is set by atmosphere.gd,
// so windows switch on gradually at dusk. Far away the windows fade to their average glow
// (no shimmering).

global uniform float city_night;
global uniform float fog_now_density;  // atmosphere.gd: the current distance fog density
global uniform vec3 doorway_pos;        // fares.gd: the stop's doorway (floor level, on the wall)
global uniform vec3 doorway_out;
uniform float window_haze = 1.6;       // how much faster than the fog the window glow fades

uniform vec3 wall_color : source_color = vec3(0.4);
uniform float roughness = 0.9;
uniform vec3 window_warm : source_color = vec3(1.0, 0.78, 0.35);
uniform vec3 window_cool : source_color = vec3(1.0, 0.9, 0.6);
uniform float window_energy = 2.2;
uniform float lit_fraction = 0.38;     // share of windows lit at full night
uniform float cell_width = 4.0;        // metres
uniform float cell_height = 3.5;       // one floor
uniform float smog_top = 1050.0;       // World.SMOG_TOP: below it it's always dark, so lights stay on
uniform float switch_min = 30.0;       // each window flips on/off every 30-90 s on its own rhythm
uniform float switch_max = 90.0;

varying vec3 world_pos;
varying vec3 world_normal;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.11, 0.17, 0.13));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	ALBEDO = wall_color;
	ROUGHNESS = roughness;
	// In the smog it's always night; above it, follow the clock. Blend over 30 m at the smog top.
	float night = max(city_night, 1.0 - smoothstep(smog_top - 30.0, smog_top, world_pos.y));
	if (night > 0.01 && abs(world_normal.y) < 0.5) {
		float along = abs(world_normal.x) > 0.5 ? world_pos.z : world_pos.x;
		vec2 cell = vec2(along / cell_width, world_pos.y / cell_height);
		vec2 id = floor(cell);
		vec2 f = fract(cell);
		// Window pane inside each cell; the rest is wall.
		float pane = step(0.18, f.x) * step(f.x, 0.82) * step(0.22, f.y) * step(f.y, 0.78);
		// No windows behind a stop's doorway: every cell its frame (2.3 x 2.4 m) touches is plain wall.
		vec3 to_door = world_pos - doorway_pos;
		if (abs(dot(to_door, doorway_out)) < 1.0 && dot(world_normal, doorway_out) > 0.5) {
			float door_along = abs(world_normal.x) > 0.5 ? doorway_pos.z : doorway_pos.x;
			vec2 lo = floor(vec2((door_along - 1.15) / cell_width, (doorway_pos.y - 0.1) / cell_height));
			vec2 hi = floor(vec2((door_along + 1.15) / cell_width, (doorway_pos.y + 2.4) / cell_height));
			pane *= 1.0 - step(lo.x, id.x) * step(id.x, hi.x) * step(lo.y, id.y) * step(id.y, hi.y);
		}
		float side = dot(sign(world_normal), vec3(1.0, 2.0, 3.0));   // opposite faces differ
		// Each window re-rolls on/off every `period` seconds, with its own period and offset.
		float period = mix(switch_min, switch_max, hash(vec3(id, side + 3.0)));
		float slot = floor(TIME / period + hash(vec3(id.yx, side + 5.0)));
		float h = hash(vec3(id + vec2(slot * 13.0, slot * 7.0), side));
		float lit = step(h, lit_fraction * night);
		vec3 tint = mix(window_warm, window_cool, hash(vec3(id.yx, side + 7.0)));
		// Fade to the average when cells get smaller than a few pixels, or a few hundred metres away
		// (air perspective: far windows blur into an even glow).
		float dist = length(VERTEX);
		float far = max(smoothstep(0.25, 0.9, max(fwidth(cell.x), fwidth(cell.y))), smoothstep(180.0, 650.0, dist));
		float glow = mix(pane * lit, 0.36 * lit_fraction * night, far);
		// The glow is far brighter than the haze, so the engine fog alone left it crisp: dim it with
		// distance by the haze above the smog (capped: inside the smog the fog does the job).
		glow *= exp(-dist * min(fog_now_density, 0.004) * window_haze);
		EMISSION = tint * window_energy * glow;
	}
}
