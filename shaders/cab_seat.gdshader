shader_type spatial;
// The taxi's back bench (taxi_interior.gd): old leather, a little grubby (owner, 2026-12-29: it looked too shiny in a city this
// dirty). Dull with worn, smoother patches where people sit, dust in the creases, faint blotches and a few dried spills.
// Coordinates: the cab's, metres (the seats are swept in place), so nothing repeats from seat to seat.

uniform vec3 color : source_color = vec3(0.2, 0.2, 0.21);
uniform float dirt = 1.0;              // 0 = clean
uniform sampler2D dirt_tex : repeat_enable, filter_linear_mipmap;   // soft noise (Deck.dirt)

varying vec3 pos;
varying vec3 nrm;

// Dried spills: x, up the seat (z on the cushion, y on the backrest), radius, strength; + = cushion, the last two = backrest.
const vec4 SPILLS[6] = {vec4(-0.40, 0.72, 0.075, 1.0), vec4(-0.24, 0.80, 0.035, 0.7), vec4(0.25, 0.70, 0.05, 0.8),
	vec4(0.47, 0.79, 0.03, 0.6), vec4(-0.27, 0.10, 0.045, 0.7), vec4(0.44, 0.16, 0.06, 0.6)};

void vertex() {
	pos = VERTEX;
	nrm = NORMAL;
}

// The noise from three sides, blended: no seams where the leather curves.
float noise(vec3 w, float scale) {
	return texture(dirt_tex, pos.zy * scale + 0.13).r * w.x + texture(dirt_tex, pos.xz * scale + 0.41).r * w.y
		+ texture(dirt_tex, pos.xy * scale + 0.77).r * w.z;
}

void fragment() {
	vec3 n = abs(normalize(nrm));
	vec3 w = pow(n, vec3(3.0));
	w /= w.x + w.y + w.z;
	float big = noise(w, 0.45);
	float mid = noise(w, 1.7);
	float fine = noise(w, 7.0);
	vec3 col = color * (0.94 + 0.12 * fine);
	float rough = 0.68;
	// Blotches and ground-in grime.
	float blot = smoothstep(0.42, 0.78, 0.7 * big + 0.3 * mid);
	col *= 1.0 - dirt * 0.26 * blot;
	// Dust: greyish brown, more of it low in the crease and on what faces up.
	float crease = smoothstep(0.1, 0.0, abs(pos.z - 0.98)) * smoothstep(0.06, -0.06, pos.y);
	float dust = clamp(0.08 * smoothstep(0.35, 0.7, mid) + 0.16 * crease * (0.5 + fine), 0.0, 1.0) * (0.5 + 0.5 * n.y);
	col = mix(col, vec3(0.2, 0.175, 0.14), dirt * dust);
	rough += 0.16 * dirt * max(blot, dust);
	// Worn smoother and a shade lighter where people slide in and lean.
	float worn = smoothstep(0.16, 0.0, abs(abs(pos.x) - 0.34)) * smoothstep(0.35, 0.6, big + 0.15 * fine);
	col *= 1.0 + 0.1 * dirt * worn;
	rough -= 0.12 * worn;
	// Spills with a darker dried rim.
	for (int i = 0; i < 6; i++) {
		vec2 at = i < 4 ? pos.xz : pos.xy;
		float side = i < 4 ? smoothstep(0.55, 0.8, n.y) : smoothstep(0.55, 0.8, n.z);
		float r = distance(at, SPILLS[i].xy) / SPILLS[i].z + (mid - 0.5) * 0.9 + (fine - 0.5) * 0.3;
		float inside = 1.0 - smoothstep(0.9, 1.0, r);
		float rim = inside * smoothstep(0.7, 0.97, r);
		col = mix(col, color * vec3(0.55, 0.47, 0.38), dirt * side * SPILLS[i].w * (0.26 * inside + 0.34 * rim));
	}
	ALBEDO = col;
	ROUGHNESS = clamp(rough, 0.5, 1.0);
	SPECULAR = 0.35;
}
