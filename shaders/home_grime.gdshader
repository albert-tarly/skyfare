shader_type spatial;
// Dust and dirt lying over a surface of the driver's room (home_mess.gd): a thin sheet a few millimetres
// off it. Dust gathers along the edges and leaves the middle walked clean; stains are darker blotches;
// `rings` = what cups left behind. `web` = a cobweb spun into the corner at UV (0, 0) instead.
render_mode cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 dust : source_color = vec4(0.52, 0.48, 0.41, 1.0);
uniform vec4 stain : source_color = vec4(0.07, 0.05, 0.03, 1.0);
uniform vec2 size = vec2(1.0);         // metres
uniform float amount = 0.5;            // dust in the open
uniform float rim = 0.6;               // extra dust along the edges
uniform float rim_width = 0.5;         // m
uniform float stains = 0.5;            // how much of it is blotched
uniform vec2 stretch = vec2(1.0);      // < 1 = drawn out along that axis (runs down a wall)
uniform float seed = 0.0;
uniform vec4 rings[4];                 // x, y (m from the sheet's corner), radius, strength
uniform bool web = false;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

vec2 grad(vec2 i) {
	float a = hash(i) * TAU;
	return vec2(cos(a), sin(a));
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f0 = fract(p);
	vec2 f = f0 * f0 * (3.0 - 2.0 * f0);
	// (gradient noise: plain value noise left square patches)
	return 0.5 + 0.75 * mix(mix(dot(grad(i), f0), dot(grad(i + vec2(1.0, 0.0)), f0 - vec2(1.0, 0.0)), f.x),
		mix(dot(grad(i + vec2(0.0, 1.0)), f0 - vec2(0.0, 1.0)), dot(grad(i + vec2(1.0, 1.0)), f0 - vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * noise(p);
		p = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 2.03 + vec2(17.3, 9.1);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	if (web) {
		// Threads fanning out of the corner, sagging arcs strung between them, torn here and there.
		float r = length(UV);
		float a = atan(UV.y, UV.x) / (PI / 2.0) * 5.0;
		float spoke = abs(fract(a + 0.5) - 0.5) / 5.0 * r;
		float sag = r + 0.05 * sin(fract(a) * PI) * r;
		float arc = abs(fract(sag * 9.0 + 0.5) - 0.5) / 9.0;
		float w = fwidth(UV.x) * 0.8 + 0.0012;
		float line = max(1.0 - smoothstep(0.0, w, spoke), 1.0 - smoothstep(0.0, w, arc));
		float torn = smoothstep(0.3, 0.5, noise(UV * 6.0 + seed));
		ALBEDO = vec3(0.75);
		ALPHA = line * torn * (1.0 - smoothstep(0.65, 0.95, r)) * 0.4;
	} else {
		vec2 m = UV * size;
		vec2 p = m * stretch + seed * 7.7;
		float clumps = fbm(p * 3.0);
		float fine = fbm(p * 21.0);
		vec2 e = min(m, size - m);
		float near_edge = 1.0 - smoothstep(0.0, rim_width, min(e.x, e.y) + (clumps - 0.5) * rim_width);
		float d = (amount + rim * near_edge) * smoothstep(0.25, 0.68, clumps) * mix(0.6, 1.25, fine);
		float s = stains * smoothstep(0.5, 0.64, fbm(p * 2.4 + 31.0)) * mix(0.55, 1.0, fine);
		for (int i = 0; i < 4; i++) {
			float q = abs(length(m - rings[i].xy) - rings[i].z);
			s = max(s, rings[i].w * (1.0 - smoothstep(0.001, 0.005, q)) * smoothstep(0.25, 0.5, noise(m * 40.0 + float(i) * 5.0)));
		}
		s = clamp(s, 0.0, 1.0);
		d = clamp(d, 0.0, 1.0) * (1.0 - s * 0.7);
		float a = 1.0 - (1.0 - d) * (1.0 - s);
		ALBEDO = mix(dust.rgb, stain.rgb, s / max(s + d, 0.001));
		ALPHA = clamp(a, 0.0, 0.95) * smoothstep(0.0, 0.01, min(e.x, e.y));
	}
	ROUGHNESS = 0.97;
	SPECULAR = 0.1;
}
