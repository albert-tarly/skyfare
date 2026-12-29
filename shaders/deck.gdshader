shader_type spatial;
// Metal people stand on: landing pads, the taxi's landing plate and its escalator. No textures, patterns in metres.
// kind 0 = tread plate (raised lozenges), 1 = escalator tread (ribs running the way you ride), 2 = a big pad (bolted
// panels, worn paint, hazard stripes along its front edge or all round), 3 = scuffed side panel, 4 = riveted wall
// panels (rooftop huts, door frames), 5 = a sliding door's ribbed leaf, 6 = chipped paint (pumps, machines; dirtier near the
// floor, y = 0), 7 = wooden boards, 8 = glazed tiles, 9 = varnished table wood.
// Coordinates: the box's own (it's centred), except the landing plate, which is several boxes: `in_world`.

uniform int kind = 0;
uniform vec3 color : source_color = vec3(0.3, 0.31, 0.34);
uniform vec3 size = vec3(1.0);         // the box, for its edges (0 = don't care)
uniform float hazard = 0.0;            // width of the black and yellow stripes, m
uniform int hazard_at = 0;             // 0 front edge (+z), 1 all four edges, 2 round pad
uniform bool in_world = false;
uniform sampler2D dirt_tex : repeat_enable, filter_linear_mipmap;

varying vec3 pos;
varying vec3 nrm;

void vertex() {
	pos = in_world ? (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz : VERTEX;
	nrm = NORMAL;
}

float line(float x, float cell, float wide) {
	float w = max(fwidth(x), 0.0005);
	float d = abs(fract(x / cell + 0.5) - 0.5) * cell;
	return (1.0 - smoothstep(wide * 0.5 - w * 0.5, wide * 0.5 + w, d)) * min(1.0, wide / w);
}

void fragment() {
	vec3 col = color;
	float rough = 0.5;
	float metal = 0.55;
	vec2 p = pos.xz;
	float px = max(max(fwidth(p.x), fwidth(p.y)), 0.0003);
	bool top = nrm.y > 0.5;
	float grime = texture(dirt_tex, p * 0.23).r;
	float fine_grime = texture(dirt_tex, p * 1.1).r;
	if (kind >= 4) {   // upright: seen flat along whichever way it faces
		vec2 q = abs(nrm.y) > 0.5 ? pos.xz : (abs(nrm.x) > 0.5 ? pos.zy : pos.xy);
		float qx = max(max(fwidth(q.x), fwidth(q.y)), 0.0003);
		float big = texture(dirt_tex, q * 0.19).r;
		float runs = texture(dirt_tex, vec2(q.x * 1.3, q.y * 0.09)).r;   // rust and rain running down
		if (kind == 4) {
			vec2 cell = vec2(0.7, 0.82);
			float seam = max(line(q.x, cell.x, 0.018), line(q.y, cell.y, 0.018));
			float lip = max(line(q.x - 0.014, cell.x, 0.01), line(q.y + 0.014, cell.y, 0.01));
			vec2 corner = (abs(fract(q / cell + 0.5) - 0.5)) * cell - 0.07;
			float bolt = 1.0 - smoothstep(0.014 - qx, 0.016 + qx, length(corner));
			float tone = fract(sin(dot(floor(q / cell), vec2(12.99, 78.23))) * 437.5);
			col *= 0.8 + 0.35 * tone;
			col *= 1.0 - 0.65 * seam;
			col *= 1.0 + 0.7 * lip + 0.8 * bolt;
		} else if (kind == 6) {
			float chip = texture(dirt_tex, q * 0.9).r * 0.65 + big * 0.4;
			float scratch = texture(dirt_tex, vec2(q.x * 0.35 + q.y * 0.2, q.y * 7.0)).r;
			col *= 0.82 + 0.3 * scratch;
			col = mix(col, vec3(0.13, 0.11, 0.1), smoothstep(0.73, 0.76, chip) * 0.75);
			col *= mix(0.45 + 0.4 * fine_grime, 1.0, smoothstep(0.25, 1.1, pos.y + big * 0.5));
		} else if (kind == 7) {
			float id = floor(q.x / 0.24);
			float tone = fract(sin(id * 91.7) * 437.5);
			float grain = texture(dirt_tex, vec2(q.x * 3.2 + tone * 7.0, q.y * 0.22 + tone * 3.0)).r;
			col *= (0.65 + 0.5 * tone) * (0.55 + 0.9 * grain);
			col *= 1.0 - 0.75 * line(q.x, 0.24, 0.016);
		} else if (kind == 9) {
			float id = floor(q.x / 0.11);
			float tone = fract(sin(id * 57.3) * 437.5);
			// Long wavy growth rings, fine pores, a dark gap between the boards.
			float wave = texture(dirt_tex, vec2(q.x * 0.9 + tone * 3.0, q.y * 0.35 + tone * 7.0)).r;
			float rings = 0.5 + 0.5 * sin((wave * 9.0 + q.x * 14.0) * 6.283);
			float pores = texture(dirt_tex, vec2(q.x * 16.0, q.y * 0.9 + tone)).r;
			col *= (0.8 + 0.4 * tone) * mix(1.0, 0.62 + 0.55 * rings, 1.0 - smoothstep(0.004, 0.02, qx)) * (0.75 + 0.5 * pores);
			col *= 1.0 - 0.8 * line(q.x, 0.11, 0.004);
		} else if (kind == 8) {
			vec2 t = q / 0.16;
			float tone = fract(sin(dot(floor(t + 0.5), vec2(12.99, 78.23))) * 437.5);
			col *= 0.72 + 0.5 * tone;
			col = mix(col, vec3(0.16, 0.14, 0.13), max(line(q.x + 0.08, 0.16, 0.012), line(q.y + 0.08, 0.16, 0.012)) * 0.8);
		} else {
			float wave = fract(q.y / 0.13);
			float seen = 1.0 - smoothstep(0.03, 0.09, qx);
			col *= mix(1.0, 0.62 + 0.75 * smoothstep(0.0, 0.75, wave) * (1.0 - smoothstep(0.86, 1.0, wave)), seen);
		}
		col *= kind == 9 ? 1.0 : 0.62 + 0.7 * big;
		col = mix(col, vec3(0.2, 0.1, 0.05), smoothstep(0.58, 0.8, runs) * (kind < 6 ? 0.55 : (kind == 9 ? 0.0 : 0.18)));
		metal = kind < 6 ? 0.35 : 0.05;
		rough = kind >= 8 ? 0.25 : (kind == 6 ? 0.45 : 0.65);
	} else if (kind == 3 || !top) {   // sides: long scuffs, plates bolted end to end
		float u = pos.x + pos.z;
		float scuff = texture(dirt_tex, vec2(u * 0.25, pos.y * 6.0)).r;
		col *= 0.75 + 0.5 * scuff;
		rough = 0.35 + 0.3 * scuff;
		if (kind == 3) {
			col *= 1.0 - 0.6 * line(u, 0.6, 0.014);
			col *= 1.0 + 0.9 * line(u + 0.045, 0.6, 0.02) * line(pos.y + 0.05, 0.1, 0.02);
		}
	} else if (kind == 0) {
		// Lozenges, every other one turned.
		vec2 c = p / 0.075;
		vec2 id = floor(c);
		vec2 f = fract(c) - 0.5;
		f = mod(id.x + id.y, 2.0) > 0.5 ? vec2(f.x + f.y, f.y - f.x) * 0.7071 : vec2(f.x - f.y, f.y + f.x) * 0.7071;
		float bump = 1.0 - smoothstep(0.75, 1.0, length(f / vec2(0.46, 0.14)));
		float shade = f.y * 2.2;
		float seen = 1.0 - smoothstep(0.012, 0.04, px);
		col *= mix(1.0, 0.82 + bump * (0.55 + shade), seen);
		col *= 0.75 + 0.5 * fine_grime;
		rough = mix(0.6, 0.35, bump * seen);
	} else if (kind == 1) {
		// Ribs wide enough to be seen from the stairs' camera, a worn yellow border at the front and the sides.
		float rib = line(p.x, 0.07, 0.036);
		col *= mix(0.3, 1.9, rib);
		col *= 0.7 + 0.6 * fine_grime;
		rough = 0.4;
		vec2 in_from = vec2(size.x * 0.5 - abs(p.x), size.z * 0.5 - p.y);
		float border = 1.0 - smoothstep(0.045 - px * 0.5, 0.045 + px * 0.5, min(in_from.x, in_from.y));
		border *= step(0.01, size.x);
		float worn = smoothstep(0.5, 0.68, fine_grime * 0.6 + grime * 0.45);
		col = mix(col, vec3(0.78, 0.5, 0.03) * (0.65 + 0.5 * fine_grime), border * (1.0 - 0.75 * worn));
		metal *= 1.0 - 0.6 * border;
	} else {
		float seam = max(line(p.x, 2.0, 0.035), line(p.y, 2.0, 0.035));
		vec2 corner = abs(fract(p / 2.0 + 0.5) - 0.5) * 2.0 - 0.16;
		float bolt = 1.0 - smoothstep(0.035 - px, 0.04 + px, length(corner));
		col *= 0.72 + 0.55 * grime;
		col = mix(col, color * 1.9, smoothstep(0.6, 0.72, fine_grime * 0.6 + grime * 0.45) * 0.45);   // paint gone
		col *= 1.0 - 0.6 * seam;
		col = mix(col, color * 1.7, bolt * 0.7);
		metal = 0.3;
		rough = 0.75;
	}
	if (hazard > 0.0 && top) {
		vec2 in_from = size.xz * 0.5 - abs(p);
		float off = hazard_at == 0 ? size.z * 0.5 - p.y : (hazard_at == 1 ? min(in_from.x, in_from.y) : size.x * 0.5 - length(p));
		float along = hazard_at == 2 ? atan(p.y, p.x) * size.x * 0.5 + off : p.x + p.y;
		float w = max(fwidth(along), 0.0005) / 0.6;
		float s = fract(along / 0.6);
		float yellow = smoothstep(0.0, w, s) * (1.0 - smoothstep(0.5, 0.5 + w, s));
		vec3 paint = mix(vec3(0.03), vec3(0.72, 0.47, 0.03), mix(yellow, 0.5, clamp(w * 1.5 - 0.5, 0.0, 1.0)));
		float worn = smoothstep(0.62, 0.8, fine_grime * 0.65 + grime * 0.45);
		float inside = step(0.08, off) * step(off, hazard + 0.08);
		col = mix(col, paint * (0.7 + 0.5 * grime), inside * (1.0 - worn * 0.85));
		metal *= 1.0 - inside * 0.7;
	}
	ALBEDO = col;
	METALLIC = metal;
	ROUGHNESS = rough;
}
