shader_type sky;
// The sky (atmosphere.gd). Same gradient and sun disc as Godot's ProceduralSkyMaterial, plus the
// two far "weather walls" painted into the sky itself, so everything that reflects the sky (the sea)
// reflects them too, softly:
// - the storm to the south: a dark band whose top sits at the real storm's angular height from
//   where you are (low and faint from the city, towering over you at the coast), ragged on top;
// - the city's smog bank to the north, seen from outside the city (strength `bank_strength`).

// Set by atmosphere.gd about 10 times a second (each change re-renders the sky's reflections).
uniform vec3 player_pos = vec3(0.0);
uniform vec3 storm_color : source_color = vec3(0.33, 0.34, 0.38);   // from coast.gd, lightning included

uniform vec3 top_color : source_color = vec3(0.22, 0.27, 0.42);
uniform vec3 horizon_color : source_color = vec3(0.78, 0.6, 0.48);
uniform vec3 ground_horizon : source_color = vec3(0.45, 0.38, 0.3);
uniform vec3 ground_bottom : source_color = vec3(0.1, 0.1, 0.1);
uniform float sky_curve = 0.15;
uniform float ground_curve = 0.02;
uniform float sun_angle_max = 0.5236;     // 30 degrees: the glow around the sun
uniform float sun_curve = 0.15;

uniform float storm_z = 5065.0;
uniform float storm_top = 1800.0;
uniform float bank_z = 2515.0;
uniform float bank_top = 1100.0;
uniform vec3 bank_color : source_color = vec3(0.45, 0.35, 0.22);
uniform float bank_strength = 0.0;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

// How much of a wall at world z `wall_z` (up to height `top`) covers direction `dir`, seen from the
// player. Its top edge is ragged (noise along the horizon).
float wall_cover(vec3 dir, float wall_z, float top, float side) {
	vec2 g = normalize(dir.xz + vec2(0.0, 0.00001));
	float toward = g.y * side;                     // cos of the angle to straight at the wall
	if (toward <= 0.02) {
		return 0.0;
	}
	float hdist = max(abs(wall_z - player_pos.z), 1.0) / toward;
	float top_elev = atan((top - player_pos.y) / hdist);
	float n = texture(noise_tex, g * 0.9).r;   // no TIME: an animated sky re-renders its reflections every frame
	float n2 = texture(noise_tex, g * 3.7 + vec2(0.31, 0.77)).r;
	float ragged = top_elev * (0.75 + 0.5 * n) + (n2 - 0.5) * 0.02;
	float elev = asin(clamp(dir.y, -1.0, 1.0));
	float cover = 1.0 - smoothstep(ragged - 0.04 - top_elev * 0.25, ragged, elev);
	// Fades in towards straight ahead (no hard side edge) and with distance (air in between).
	cover *= smoothstep(0.02, 0.5, toward);
	cover *= exp(-hdist / 9000.0);
	return cover;
}

void sky() {
	vec3 dir = EYEDIR;
	float v_angle = acos(clamp(dir.y, -1.0, 1.0));
	vec3 col;
	if (dir.y >= 0.0) {
		float c = 1.0 - v_angle / (PI * 0.5);
		col = mix(horizon_color, top_color, clamp(1.0 - pow(1.0 - c, 1.0 / sky_curve), 0.0, 1.0));
		if (LIGHT0_ENABLED) {
			float sun_angle = acos(clamp(dot(LIGHT0_DIRECTION, dir), -1.0, 1.0));
			vec3 sun = max(LIGHT0_COLOR * LIGHT0_ENERGY, col);   // (at night it's dimmer than the sky: it was a dark spot)
			if (sun_angle < LIGHT0_SIZE) {
				col = sun;
			} else if (sun_angle < sun_angle_max) {
				float c2 = (sun_angle - LIGHT0_SIZE) / (sun_angle_max - LIGHT0_SIZE);
				col = mix(sun, col, clamp(1.0 - pow(1.0 - c2, 1.0 / sun_curve), 0.0, 1.0));
			}
		}
	} else {
		float c = (v_angle - PI * 0.5) / (PI * 0.5);
		col = mix(ground_horizon, ground_bottom, clamp(1.0 - pow(1.0 - c, 1.0 / ground_curve), 0.0, 1.0));
		// Over the city the far end of a street is haze, not a dark hole. Only what you see: the light and the
		// reflections the sky gives stay as they were.
		if (!AT_CUBEMAP_PASS) {
			col = mix(mix(horizon_color, top_color, 0.6) * 0.85, horizon_color * 0.93, bank_strength);
		}
	}
	// Weather walls over the sky (and over the sun's glow), shaded a little darker at the base.
	float shade = mix(0.75, 1.05, smoothstep(-0.05, 0.3, dir.y));
	float storm = wall_cover(dir, storm_z, storm_top, 1.0);
	col = mix(col, storm_color * shade, storm * 0.95);
	float bank = wall_cover(dir, bank_z, bank_top, -1.0) * bank_strength;
	col = mix(col, bank_color * shade, bank * 0.9);
	COLOR = col;
}
