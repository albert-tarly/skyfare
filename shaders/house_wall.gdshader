shader_type spatial;
// Suburb house walls / front doors / roofs (SuburbGen). Patterns in world space, no textures (like tower_wall):
// 0 plain paint, 1 plaster, 2 brick, 3 wood boards, 4 stone cladding, 5 roof (its kind comes with the box: COLOR.a
// 1 = gravel, 0.75 = clay tiles, 0.5 = standing-seam metal, 0.25 = grass, 0 = solar panel). They fade out with
// distance instead of shimmering. `detail` 0 = off (Settings -> Building detail).
// Walls and doors have an opening at the stop's doorway: Fares sets doorway_pos (floor level, on the wall) and
// doorway_out, and builds the sliding door and corridor there.

global uniform vec3 doorway_pos;
global uniform vec3 doorway_out;
uniform vec3 wall_color : source_color = vec3(0.9);
uniform float roughness = 0.85;
uniform int pattern = 0;
uniform float detail = 1.0;
uniform sampler2D dirt_tex : repeat_enable, filter_linear_mipmap;   // soft noise (city_streamer.gd)

varying vec3 world_pos;
varying vec3 world_normal;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// 1 on a joint `wide` metres across between cells `cell` long, softened to the pixel.
float joint(float x, float cell, float wide) {
	float w = max(fwidth(x), 0.0005);
	float d = abs(fract(x / cell + 0.5) - 0.5) * cell;
	return (1.0 - smoothstep(wide * 0.5 - w * 0.5, wide * 0.5 + w, d)) * min(1.0, wide / w);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	if (pattern < 5) {
		vec3 d = world_pos - doorway_pos;
		float across = dot(d, cross(vec3(0.0, 1.0, 0.0), doorway_out));
		if (abs(across) < 0.71 && d.y > -0.12 && d.y < 2.03 && abs(dot(d, doorway_out)) < 0.4) {
			discard;
		}
	}
	vec3 col = COLOR.a < 0.5 && pattern < 5 ? COLOR.rgb : wall_color;   // (each house its own shade: SuburbGen.SHADES)
	float rough = roughness;
	float u = abs(world_normal.x) > 0.5 ? world_pos.z : world_pos.x;
	float y = world_pos.y;
	bool upright = abs(world_normal.y) < 0.5;
	float px = max(fwidth(u), fwidth(y));
	if (pattern == 5) {
		col = COLOR.rgb;
		int kind = int(round(COLOR.a * 4.0));
		if (world_normal.y > 0.12 && detail > 0.0) {
			vec2 g = world_pos.xz;
			if (world_normal.y < 0.95) {   // a slope: rows go up it
				g = vec2(abs(world_normal.x) > abs(world_normal.z) ? world_pos.z : world_pos.x, y / sqrt(max(1.0 - world_normal.y * world_normal.y, 0.05)));
			}
			float pg = max(fwidth(g.x), fwidth(g.y));
			float grain = texture(dirt_tex, g * 0.35).r;
			if (kind == 4) {   // gravel
				float fine = 1.0 - smoothstep(0.05, 0.3, pg);
				col *= mix(1.0, 0.78 + 0.44 * hash(floor(g * 9.0)), fine) * (0.8 + 0.4 * grain);
			} else if (kind == 3) {   // clay tiles: rows of half-round tiles
				float row = floor(g.y / 0.42);
				float tile = floor(g.x / 0.3);
				float fine = 1.0 - smoothstep(0.1, 0.3, pg);
				float round_top = sin(fract(g.x / 0.3) * 3.14159);
				col *= mix(1.0, (0.62 + 0.5 * round_top) * (0.8 + 0.3 * fract(g.y / 0.42)), fine);
				col *= mix(1.0, 0.8 + 0.4 * hash(vec2(tile, row)), fine);
			} else if (kind == 2) {   // metal with raised seams
				col *= 1.0 - 0.4 * joint(g.x, 0.6, 0.06);
				col *= 0.92 + 0.16 * grain;
				rough = 0.45;
			} else if (kind == 1) {   // grass
				col *= 0.6 + 0.8 * texture(dirt_tex, g * 0.12).r;
				col *= mix(1.0, 0.8 + 0.4 * hash(floor(g * 7.0)), 1.0 - smoothstep(0.07, 0.4, pg));
			} else {   // solar panel cells
				col += vec3(0.25, 0.3, 0.35) * max(joint(g.x, 0.8, 0.035), joint(g.y, 0.8, 0.035));
				rough = 0.12;
			}
		} else if (kind == 1 || kind == 3) {   // the edge of a tiled or green roof is plain dark trim
			col = vec3(0.075, 0.07, 0.065);
		}
	} else if (upright && detail > 0.0) {
		float grain = texture(dirt_tex, vec2(u, y) * 0.16).r;
		if (pattern == 1) {   // plaster: soft clouds, a joint at each floor
			col *= 0.97 + 0.06 * grain;
		} else if (pattern == 2) {   // brick
			float row = floor(y / 0.16);
			float shifted = u + 0.22 * mod(row, 2.0);
			float mortar = max(joint(y, 0.16, 0.022), joint(shifted, 0.44, 0.022));
			float fine = 1.0 - smoothstep(0.06, 0.2, px);
			col *= mix(1.0, 0.86 + 0.28 * hash(vec2(floor(shifted / 0.44 + 0.5), row)), fine);
			col = mix(col, vec3(0.62, 0.57, 0.5), mortar * 0.75);
		} else if (pattern == 3) {   // boards, each its own shade, the grain running along
			float board = floor(y / 0.24);
			float fine = 1.0 - smoothstep(0.08, 0.25, px);
			col *= mix(1.0, 0.95 + 0.1 * hash(vec2(board, floor(u / 4.0 + hash(vec2(board, 3.0))))), fine);
			col *= mix(1.0, 0.95 + 0.1 * texture(dirt_tex, vec2(u * 0.12, y * 2.2)).r, fine);
			col *= 1.0 - 0.55 * joint(y, 0.24, 0.025);
		} else if (pattern == 4) {   // big stone slabs
			float row = floor(y / 0.825);
			float shifted = u + 0.8 * mod(row, 2.0);
			col *= 0.94 + 0.12 * hash(vec2(floor(shifted / 1.6 + 0.5), row));
			col *= 1.0 - 0.35 * max(joint(y, 0.825, 0.025), joint(shifted, 1.6, 0.025));
		}
	}
	ALBEDO = col;
	ROUGHNESS = rough;
}
