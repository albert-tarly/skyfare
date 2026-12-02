shader_type spatial;
render_mode unshaded, fog_disabled, cull_back;
// The view out of the driver's panoramic window: smog that never stops flowing past.
// One quad right behind the glass fakes depth: for each layer the view ray is carried on to a
// plane that far behind the quad (parallax), and the smog is sampled there. Far layers carry
// faint tower silhouettes, lit windows and neon smudges; near layers are thick drifting clouds.
// `city_night` (atmosphere.gd) darkens it and brings out the lights.

global uniform float city_night;

uniform vec3 day_color : source_color = vec3(0.46, 0.42, 0.35);
uniform vec3 night_color : source_color = vec3(0.075, 0.07, 0.08);
uniform float wind = 1.6;                // m/s the smog drifts sideways (+x)

varying vec3 world_pos;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * noise(p);
		p = p * 2.03 + vec2(17.1, 3.7);
		a *= 0.5;
	}
	return v;
}

// Billowing smog density (0..1) on a vertical plane, drifting with the wind and slowly churning.
float smog(vec2 p, float t, float depth) {
	vec2 q = p / (3.0 + depth * 0.35);
	q.x -= t * wind / (3.0 + depth * 0.35);
	vec2 warp = vec2(fbm(q + vec2(0.0, t * 0.05)), fbm(q + vec2(5.2, -t * 0.04)));
	return smoothstep(0.25, 0.85, fbm(q + warp * 1.6));
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 view = normalize(world_pos - CAMERA_POSITION_WORLD);
	float t = TIME;
	float night = clamp(city_night, 0.0, 1.0);
	vec3 base = mix(day_color, night_color, night);

	// Far: towers across the street, barely there.
	float far_d = 40.0;
	vec3 fp = world_pos + view * (far_d / max(view.z, 0.05));
	vec3 col = base * 0.8;
	float column = floor(fp.x / 11.0);
	float h = hash(vec2(column, 7.0));
	float wid = 0.45 + 0.4 * hash(vec2(column, 3.0));
	float in_x = smoothstep(0.0, 0.08, wid * 0.5 - abs(fract(fp.x / 11.0) - 0.5));
	float tower = in_x * step(0.3, h);
	col = mix(col, base * 0.45, tower * 0.55);
	// Their windows: a few warm dots, more at night.
	vec2 cell = floor(vec2(fp.x / 1.6, fp.y / 1.75));
	vec2 in_cell = fract(vec2(fp.x / 1.6, fp.y / 1.75));
	float lit = step(0.93 - 0.2 * night, hash(cell + floor(t / 40.0 + hash(cell) * 9.0)));
	float win = lit * step(0.25, in_cell.x) * step(in_cell.x, 0.75) * step(0.3, in_cell.y) * step(in_cell.y, 0.7);
	col += vec3(1.0, 0.72, 0.38) * win * tower * (0.25 + 0.6 * night);
	// Neon somewhere in there: soft pink and cyan smudges drifting slowly.
	vec2 g = vec2(fp.x * 0.05 - t * 0.01, fp.y * 0.08);
	float neon_a = smoothstep(0.62, 0.9, fbm(g));
	float neon_b = smoothstep(0.65, 0.92, fbm(g + vec2(9.3, 4.1)));
	col += (vec3(1.0, 0.25, 0.6) * neon_a + vec3(0.2, 0.8, 1.0) * neon_b) * (0.18 + 0.45 * night);

	// Smog layers from far to near, each closer one thicker and faster (parallax does the rest).
	for (int i = 0; i < 3; i++) {
		float d = float(i == 0) * 22.0 + float(i == 1) * 9.0 + float(i == 2) * 3.0;
		vec3 lp = world_pos + view * (d / max(view.z, 0.05));
		float s = smog(lp.xy, t * (1.0 + float(i) * 0.6), d);
		vec3 lc = base * (0.85 + 0.35 * s) + vec3(0.04, 0.025, 0.0) * (1.0 - night);
		col = mix(col, lc, s * (0.55 + 0.15 * float(i)));
	}
	// Thicker towards the bottom (the smog sinks), a hint of the lamp's warmth on the glass.
	float low = smoothstep(0.1, -0.5, view.y);
	col = mix(col, base * 0.9, low * 0.5);
	ALBEDO = col;
}
