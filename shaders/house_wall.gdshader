shader_type spatial;
// Plain painted house wall / front door (SuburbGen) with an opening at the stop's doorway: Fares sets
// doorway_pos (floor level, on the wall) and doorway_out, and builds the sliding door and corridor there.

global uniform vec3 doorway_pos;
global uniform vec3 doorway_out;
uniform vec3 wall_color : source_color = vec3(0.9);
uniform float roughness = 0.85;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 d = world_pos - doorway_pos;
	float across = dot(d, cross(vec3(0.0, 1.0, 0.0), doorway_out));
	if (abs(across) < 0.71 && d.y > -0.12 && d.y < 2.03 && abs(dot(d, doorway_out)) < 0.4) {
		discard;
	}
	ALBEDO = wall_color;
	ROUGHNESS = roughness;
}
