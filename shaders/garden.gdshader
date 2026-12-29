shader_type spatial;
render_mode cull_disabled;
// The suburbs' ground and plants (SuburbGen), no textures but the shared soft noise. `kind`: 0 lawn, 1 asphalt, 2 pavement
// slabs, 3 driveway bricks, 4 leaves (COLOR.rgb = its flowers, COLOR.a = how many of them: 0 none, 1 all over), 5 palm
// trunk, 6 palm frond (UV = across -1..1, along 0..1), 7 pool water. Details fade out with distance instead of shimmering.

global uniform float city_night;

uniform int kind = 0;
uniform vec3 color : source_color = vec3(0.3, 0.5, 0.2);
uniform sampler2D dirt_tex : repeat_enable, filter_linear_mipmap;
uniform float block = 70.0;
uniform float suburb_z = 2695.0;
uniform float beach_z = 3700.0;        // the gardens are lusher towards the sea (SuburbGen.wealth)

varying vec3 at;
varying vec3 nrm;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float joint(float x, float cell, float wide) {
	float w = max(fwidth(x), 0.0005);
	float d = abs(fract(x / cell + 0.5) - 0.5) * cell;
	return (1.0 - smoothstep(wide * 0.5 - w * 0.5, wide * 0.5 + w, d)) * min(1.0, wide / w);
}

// Small round flowers, one in some of the cells of a grid: how much of this spot is petal.
float blooms(vec2 p, float cell, float share, float px, out float id) {
	vec2 n = floor(p / cell);
	id = hash(n + 7.0);
	vec2 mid = (n + 0.5 + (vec2(hash(n + 1.7), hash(n + 9.2)) - 0.5) * 0.5) * cell;
	vec2 d = p - mid;
	float r = cell * (0.26 + 0.05 * sin(atan(d.y, d.x) * 5.0));
	float seen = 1.0 - smoothstep(cell * 0.3, cell * 1.2, px);
	float spot = 1.0 - smoothstep(r - px, r + px, length(d));
	return mix(share * 0.3, spot * step(1.0 - share, hash(n + 3.3)), seen);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	if (kind == 6) {   // fronds move in the wind, the tips most
		VERTEX.y += sin(TIME * 1.3 + at.x * 0.7 + at.z * 0.5) * 0.09 * UV.y * UV.y;
	}
}

void fragment() {
	vec2 g = at.xz;
	float px = max(max(fwidth(g.x), fwidth(g.y)), 0.0005);
	float big = texture(dirt_tex, g * 0.021).r;
	float mid_n = texture(dirt_tex, g * 0.17).r;
	float near = 1.0 - smoothstep(0.03, 0.18, px);
	float fine = near > 0.0 ? textureLod(dirt_tex, g * 1.3, log2(max(px * 166.0, 1.0))).r : 0.5;   // (nothing fine is looked up where it can't be seen)
	vec3 col = color;
	float rough = 0.9;
	if (kind == 0) {
		// Mown stripes, lusher and drier patches, blades up close, daisies and buttercups in drifts.
		float stripe = smoothstep(-0.25, 0.25, sin(g.x * 1.9 + sin(g.y * 0.05)));
		col *= mix(0.88, 1.1, stripe) * (0.78 + 0.45 * big);
		float rich = smoothstep(suburb_z, beach_z - block, g.y);
		col = mix(col, vec3(0.21, 0.2, 0.06), smoothstep(mix(0.3, 0.55, rich), 0.85, mid_n) * mix(0.75, 0.3, rich));   // dry by the smog
		if (near > 0.0) {
			float lod = log2(max(px * 640.0, 1.0));
			float blade = textureLod(dirt_tex, vec2(g.x * 7.0, g.y * 2.1), lod).r * 0.6 + textureLod(dirt_tex, vec2(g.x * 2.3, g.y * 8.0), lod).r * 0.4;
			col *= mix(1.0, 0.45 + 1.1 * blade, near);
		}
		float id;
		float f = blooms(g, 0.21, 0.24 * smoothstep(0.5, 0.65, mid_n), px, id);
		col = mix(col, id < 0.65 ? vec3(0.85, 0.85, 0.8) : vec3(0.9, 0.62, 0.05), f * 0.9);
	} else if (kind == 1) {
		col *= 0.8 + 0.5 * mid_n;
		col *= mix(1.0, 0.7 + 0.6 * hash(floor(g * 28.0)), 1.0 - smoothstep(0.015, 0.06, px));   // stones in the tar
		col *= mix(1.0, 0.86 + 0.28 * fine, near);
		vec2 patch_id = floor(g / vec2(9.0, 7.0));
		vec2 in_patch = abs(fract(g / vec2(9.0, 7.0)) - 0.5) * vec2(9.0, 7.0);
		float mended = step(0.82, hash(patch_id)) * step(in_patch.x, 1.7) * step(in_patch.y, 1.1);
		col *= 1.0 - 0.35 * mended;
		float crack = abs(texture(dirt_tex, g * 0.075 + fine * 0.012).r - 0.5);
		col *= 1.0 - 0.6 * (1.0 - smoothstep(0.004, 0.011 + px * 0.1, crack)) * (1.0 - smoothstep(0.05, 0.25, px));
		// How far from the middle of the two roads here (they run on the edges of the blocks).
		vec2 off = abs(mod(g, vec2(block)) - block * 0.5);
		vec2 way = off.x < 5.0 ? off : off.yx;       // x = across the road, y = to the crossing
		float paint = 0.0;
		if (way.y > 5.0 && way.x < 5.0) {
			float along = off.x < 5.0 ? g.x : g.y;
			float zebra = step(way.x, 4.3) * step(6.2, way.y) * step(way.y, 8.6);
			paint = max(zebra * smoothstep(0.0, px, abs(fract(along / 1.1) - 0.5) - 0.25), step(9.4, way.y) * (1.0 - smoothstep(0.06, 0.06 + px, abs(way.x - 4.6))));
		}
		paint *= step(suburb_z, g.y) * (0.55 + 0.45 * smoothstep(0.3, 0.45, fine));
		col = mix(col, vec3(0.72, 0.71, 0.66), paint * 0.85);
		float lid = length(off - vec2(off.x < 5.0 ? 2.4 : 17.0, off.x < 5.0 ? 17.0 : 2.4));    // a manhole on each stretch
		col = mix(col, vec3(0.05) * (1.0 + step(0.5, fract(g.x * 7.0)) * step(0.5, fract(g.y * 7.0)) * near), 1.0 - smoothstep(0.42, 0.42 + px, lid));
		rough = 0.8;
	} else if (kind == 2) {
		col *= mix(1.0, 0.9 + 0.2 * hash(floor(g / 1.0 + 0.5)), 1.0 - smoothstep(0.2, 0.8, px));
		col *= 0.92 + 0.16 * fine;
		col *= 1.0 - 0.4 * max(joint(g.x, 1.0, 0.03), joint(g.y, 1.0, 0.03));
	} else if (kind == 3) {
		float row = floor(g.y / 0.16);
		float x = g.x + 0.16 * mod(row, 2.0);
		float seen = 1.0 - smoothstep(0.06, 0.25, px);
		col *= mix(1.0, 0.78 + 0.4 * hash(vec2(floor(x / 0.32 + 0.5), row)), seen);
		col *= 1.0 - 0.45 * max(joint(g.y, 0.16, 0.018), joint(x, 0.32, 0.018));
	} else if (kind == 4) {
		// Seen flat along whichever way it faces most.
		vec3 a = abs(nrm);
		vec2 q = a.y > max(a.x, a.z) ? at.xz : (a.x > a.z ? at.zy : at.xy);
		float qx = max(max(fwidth(q.x), fwidth(q.y)), 0.0005);
		float close = 1.0 - smoothstep(0.04, 0.2, qx);
		float leaf = texture(dirt_tex, q * 2.6).r * 0.6 + texture(dirt_tex, q.yx * 5.3).r * 0.4;
		float clump = texture(dirt_tex, q * 0.5).r;
		col *= mix(1.0, 0.3 + 1.4 * smoothstep(0.25, 0.75, leaf), close) * (0.6 + 0.8 * clump);
		col *= 0.72 + 0.4 * clamp(nrm.y + 0.4, 0.0, 1.0);      // darker underneath
		if (COLOR.a > 0.01) {
			float id;
			float f = blooms(q + leaf * 0.02, 0.17, COLOR.a, qx, id);
			f = max(f, blooms(q + 3.7, 0.23, COLOR.a * 0.8, qx, id));
			col = mix(col, COLOR.rgb * (0.75 + 0.5 * id), clamp(f, 0.0, 1.0));
		}
	} else if (kind == 5) {
		float ring = fract(at.y / 0.27 + 0.15 * sin(atan(nrm.z, nrm.x) * 2.0));
		col *= mix(1.0, 0.55 + 0.75 * ring, near) * (0.8 + 0.4 * texture(dirt_tex, vec2(at.x + at.z, at.y) * 1.3).r);
	} else if (kind == 7) {   // tiles under rippling light, brighter at night (lamps in the pool)
		vec2 bend = vec2(sin(g.y * 2.1 + TIME * 0.9), cos(g.x * 1.9 + TIME * 0.8)) * 0.09;
		vec2 b = g + bend;
		float net = abs(texture(dirt_tex, b * 0.32 + TIME * 0.012).r - texture(dirt_tex, b.yx * 0.29 - TIME * 0.015).r);
		float light = 1.0 - smoothstep(0.0, 0.07, net);
		col *= 0.8 + 0.35 * big;
		col *= 1.0 - 0.3 * max(joint(b.x, 0.5, 0.04), joint(b.y, 0.5, 0.04));
		col += vec3(0.25, 0.4, 0.4) * light * (0.35 + 0.65 * near);
		rough = 0.06;
		NORMAL = normalize((VIEW_MATRIX * vec4(bend.x * 0.5, 1.0, bend.y * 0.5, 0.0)).xyz);
		EMISSION = color * (0.12 + 0.5 * city_night) * (0.7 + 0.6 * light);
	} else {
		float across = abs(UV.x);
		float along = UV.y;
		float ax = fwidth(along * 26.0);
		float seen = 1.0 - smoothstep(0.35, 1.1, ax);
		float cut = fract(along * 26.0 - across * 3.0);
		float width = 1.0 - pow(along, 5.0) - 0.75 * (1.0 - smoothstep(0.0, 0.12, along));
		if (across > width || (across > 0.09 && seen > 0.3 && cut > 0.72)) {
			discard;
		}
		col *= (0.7 + 0.5 * along) * (0.8 + 0.4 * cut * seen);
		col = mix(col, vec3(0.3, 0.33, 0.1), (1.0 - smoothstep(0.03, 0.09, across)) * 0.7);
	}
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = kind == 4 || kind == 0 ? 0.2 : 0.4;
}
