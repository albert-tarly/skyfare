shader_type spatial;
// Suburb house windows: dark tinted glass by day; at night (global city_night, set in
// atmosphere.gd) about two thirds of the window panels glow warm, picked per 2.5 m patch.

global uniform float city_night;

uniform vec3 glass : source_color = vec3(0.12, 0.18, 0.24);
uniform vec3 lamp : source_color = vec3(1.0, 0.78, 0.5);

varying vec3 world_pos;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	ALBEDO = glass;
	METALLIC = 0.3;
	ROUGHNESS = 0.08;
	float lit = step(0.35, hash(floor(world_pos / 2.5)));
	EMISSION = lamp * lit * city_night * 2.2;
}
