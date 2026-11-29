// Inside walls of the model taxi (TaxiInterior): the car body seen from inside.
// Vertices are baked into car-body space, so VERTEX.y is the height in the cab.
shader_type spatial;
render_mode cull_front;   // draw only the inner side of the shell

uniform vec3 trim_color : source_color = vec3(0.13, 0.12, 0.15);
uniform vec3 lining_color : source_color = vec3(0.55, 0.52, 0.5);
uniform vec3 neon_color : source_color = vec3(1.0, 0.25, 0.65);
uniform float lining_from = 0.5;  // body height where the door trim turns into roof lining
uniform float neon_y = 0.2;        // height of the neon strip running around the cab
uniform float neon_half = 0.014;
uniform float neon_energy = 3.0;
uniform float roof_cut = 0.635;     // nothing above this (the roof sign); a lining panel closes it

varying float h;

void vertex() {
	h = VERTEX.y;
}

void fragment() {
	if (h > roof_cut) {
		discard;
	}
	float lining = smoothstep(lining_from - 0.04, lining_from + 0.04, h);
	ALBEDO = mix(trim_color, lining_color, lining);
	ROUGHNESS = mix(0.6, 0.95, lining);
	float neon = 1.0 - smoothstep(neon_half * 0.6, neon_half, abs(h - neon_y));
	ALBEDO = mix(ALBEDO, neon_color, neon);
	EMISSION = neon_color * neon * neon_energy;
}
