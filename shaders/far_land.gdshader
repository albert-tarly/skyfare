shader_type spatial;
// Far-distance land south of the city (FarLand): one long strip under the detailed cells that
// carries the wasteland, the suburbs and the beach to the horizon. The suburbs are painted by
// world position with the same grid and colours as SuburbGen (roads on the street lines, sidewalks,
// lawns, a roof and sometimes a pool per block). Up close the real cells cover it; far away the
// pattern blends into its average colour so it doesn't shimmer.

uniform float block = 70.0;
uniform float suburb_z = 2695.0;
uniform float beach_z = 4025.0;

const vec3 LAWN = vec3(0.32, 0.5, 0.24);
const vec3 ROAD = vec3(0.18, 0.18, 0.19);
const vec3 WALK = vec3(0.62, 0.6, 0.56);
const vec3 POOL = vec3(0.16, 0.66, 0.82);
const vec3 SAND = vec3(0.86, 0.78, 0.6);
const vec3 DIRT = vec3(0.36, 0.31, 0.24);

varying vec3 world_pos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

vec3 house_colour(float h) {
	if (h < 0.25) return vec3(0.93, 0.92, 0.88);
	if (h < 0.5) return vec3(0.93, 0.85, 0.7);
	if (h < 0.75) return vec3(0.95, 0.76, 0.73);
	return vec3(0.62, 0.83, 0.8);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz;
	vec3 col;
	if (p.y < suburb_z) {
		col = DIRT;
	} else if (p.y < beach_z) {
		// Position inside the block (0 = block centre); streets on the block edges.
		vec2 cell = floor(p / block + 0.5);
		vec2 local = p - cell * block;
		float edge = max(abs(local.x), abs(local.y));
		vec3 pattern = LAWN;
		if (edge > block * 0.5 - 5.0) {
			pattern = ROAD;
		} else if (edge > block * 0.5 - 7.0) {
			pattern = WALK;
		} else {
			float h = hash(cell);
			vec2 house = vec2(8.0 + 6.0 * hash(cell + 3.1), 7.0 + 4.0 * hash(cell + 7.7));
			vec2 off = (vec2(hash(cell + 1.3), hash(cell + 5.9)) - 0.5) * 14.0;
			if (abs(local.x - off.x) < house.x && abs(local.y - off.y) < house.y) {
				pattern = house_colour(h);
			} else if (h > 0.4 && abs(local.x + off.x * 0.8) < 3.0 && abs(local.y + 14.0) < 5.0) {
				pattern = POOL;
			}
		}
		// Far away: the average look (mostly lawn and roofs, a share of road).
		vec3 average = mix(mix(LAWN, vec3(0.85, 0.8, 0.74), 0.25), ROAD, 0.22);
		float blur = clamp(length(fwidth(p)) / 3.0, 0.0, 1.0);
		col = mix(pattern, average, blur);
	} else {
		col = SAND;
	}
	ALBEDO = col;
	ROUGHNESS = 0.9;
}
