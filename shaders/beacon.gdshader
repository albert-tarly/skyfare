shader_type spatial;
render_mode unshaded;
// Red warning lamps on aerials and roof corners (CityGen._beacon): a slow blink, every tower in its own rhythm.
// From far away the lamp swells a little, so it stays a dot instead of flickering between pixels.

global uniform float city_night;
uniform float block = 70.0;   // World.BLOCK

varying float glow;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 cell = floor(world.xz / block + 0.5);
	float t = fract(TIME / mix(2.2, 3.6, hash(cell)) + hash(cell + 7.0));
	glow = smoothstep(0.0, 0.08, t) * (1.0 - smoothstep(0.3, 0.5, t));
	VERTEX += NORMAL * distance(world, CAMERA_POSITION_WORLD) * 0.0012;
}

void fragment() {
	ALBEDO = vec3(0.16, 0.01, 0.01) + vec3(1.0, 0.05, 0.03) * glow * mix(3.0, 7.0, city_night);
}
