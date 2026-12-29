shader_type spatial;
// Tower walls with procedural windows that light up in the evening.
// No textures: each vertical face is split into window cells in world space (one per floor);
// a hash decides which cells are lit. `city_night` (0 = day, 1 = night) is set by atmosphere.gd,
// so windows switch on gradually at dusk. Far away the windows fade to their average glow
// (no shimmering).

global uniform float city_night;
global uniform float fog_now_density;  // atmosphere.gd: the current distance fog density
global uniform vec3 doorway_pos;        // fares.gd: the stop's doorway (floor level, on the wall)
global uniform vec3 doorway_out;
uniform float window_haze = 1.6;       // how much faster than the fog the window glow fades

uniform vec3 wall_color : source_color = vec3(0.4);
uniform float roughness = 0.9;
uniform vec3 window_warm : source_color = vec3(1.0, 0.78, 0.35);
uniform vec3 window_cool : source_color = vec3(1.0, 0.9, 0.6);
uniform float window_energy = 2.2;
uniform float lit_fraction = 0.38;     // share of windows lit at full night
uniform float cell_width = 4.0;        // metres
uniform float cell_height = 3.5;       // one floor
uniform float smog_top = 1050.0;       // World.SMOG_TOP: below it it's always dark, so lights stay on
uniform float switch_min = 30.0;       // each window flips on/off every 30-90 s on its own rhythm
uniform float switch_max = 90.0;
// Facades (0.7.3): -2 = plain walls, -1 = every tower has its own of the five styles, 0-4 = that style everywhere:
// 0 flats with framed windows, 1 ribbon windows, 2 glass wall, 3 tall columns, 4 worn concrete panels.
uniform int force_style = -2;
uniform sampler2D dirt_tex : repeat_enable, filter_linear_mipmap;   // soft noise (city_streamer.gd)
uniform float block = 70.0;            // World.BLOCK: a tower's cell, for its style

uniform sampler2D tags_tex : source_color, repeat_disable, filter_linear_mipmap_anisotropic;   // 4 x 4 graffiti (tools/make_graffiti.py)

varying vec3 world_pos;
varying vec3 world_normal;
varying flat float own_style;   // of the tower, worked out once per corner (a tower never crosses its block)
varying flat float own_every;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.11, 0.17, 0.13));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

// 1 between a and b, edges softened by w (no shimmer).
float span(float x, float a, float b, float w) {
	return smoothstep(a - w, a + w, x) * (1.0 - smoothstep(b - w, b + w, x));
}

// The window opening of a style inside its cell: x from, x to, y from, y to.
vec4 opening(int style) {
	if (style == 1) return vec4(-1.0, 2.0, 0.3, 0.8);
	if (style == 2) return vec4(0.03, 0.97, 0.16, 0.97);
	if (style == 3) return vec4(0.3, 0.7, 0.12, 0.95);
	if (style == 4) return vec4(0.28, 0.72, 0.36, 0.74);
	return vec4(0.18, 0.82, 0.22, 0.78);
}

// Graffiti number `id` at uv (0..1, y down), worn off in places.
vec4 tag(float id, vec2 uv, vec2 dx, vec2 dy, float worn) {
	vec2 cell = vec2(mod(id, 4.0), floor(id / 4.0));
	vec4 t = textureGrad(tags_tex, (cell + clamp(uv, 0.01, 0.99)) * 0.25, dx * 0.25, dy * 0.25);
	t.a *= smoothstep(0.24, 0.42, worn) * 0.92;
	return t;
}

// The graffiti on a roof at `r`: one on a `share` of the squares `cell` m wide (`shift` = where squares begin), from
// `lo` to `hi` m across, turned any of four ways.
vec4 sprayed(vec2 r, float cell, vec2 shift, float lo, float hi, float share, float seed, float worn) {
	vec2 at = r / cell + shift;
	vec2 sq = floor(at);
	float wide = mix(lo, hi, hash(vec3(sq, seed + 5.0)));
	vec2 loose = max(vec2(cell - wide * 0.9), vec2(0.0)) * (cell > 30.0 ? 0.15 : 0.8);
	vec2 g = (fract(at) - 0.5) * cell - (vec2(hash(vec3(sq, seed + 2.0)), hash(vec3(sq, seed + 3.0))) - 0.5) * loose;
	float way = floor(hash(vec3(sq, seed + 4.0)) * 4.0);
	g = way < 1.0 ? g : (way < 2.0 ? vec2(-g.y, g.x) : (way < 3.0 ? -g : vec2(g.y, -g.x)));
	vec2 size = vec2(wide, wide * (cell > 30.0 ? 0.82 : 0.5));   // the whole-roof ones: letters as tall as the roof is deep
	vec2 dx = dFdx(r) / size.x;
	vec2 dy = dFdy(r) / size.x;
	vec2 uv = g / size + 0.5;
	vec4 t = tag(floor(hash(vec3(sq, seed + 6.0)) * 15.99), uv, vec2(length(dx), 0.0) * 1.2, vec2(0.0, length(dy)) * 1.8, worn);
	t.a *= step(abs(uv.x - 0.5), 0.49) * step(abs(uv.y - 0.5), 0.49) * step(hash(vec3(sq, seed + 1.0)), share);
	return t;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec2 plot_at = floor(world_pos.xz / block + 0.5);
	own_style = floor(hash(vec3(plot_at, 4.0)) * 4.999);
	own_every = 11.0 + floor(hash(vec3(plot_at, 9.0)) * 6.0);
}

void fragment() {
	ALBEDO = wall_color * COLOR.rgb;   // (COLOR: the far city's boxes, far_city.gd; white on real towers)
	ROUGHNESS = roughness;
	// Things on the walls and roofs (CityGen TRIM) say so by alpha: 0 = this very colour, 0.25 = the tower's, lighter.
	bool trim = COLOR.a < 0.5;
	if (trim) {
		ALBEDO = COLOR.a < 0.12 ? COLOR.rgb : wall_color * 1.18 + 0.015;
		if (COLOR.a > 0.3) {   // a sprayed side of a lift house (CityGen._spray): r, g = where on the tag, b = which
			vec4 t = tag(floor(COLOR.b * 16.0), COLOR.rg, dFdx(COLOR.rg), dFdy(COLOR.rg), texture(dirt_tex, world_pos.xy * 0.2 + world_pos.z * 0.2).r);
			ALBEDO = mix(ALBEDO, t.rgb, t.a);
		}
	}
	int style = trim ? -2 : force_style;
	if (style == -1) {
		style = int(own_style + 0.5);
	}
	if (style >= 0 && world_normal.y > 0.5) {   // roofs: big slabs with tarred joints, stains
		vec2 r = world_pos.xz;
		float rw = max(max(fwidth(r.x), fwidth(r.y)), 0.001);
		vec2 e = abs(fract(r / 5.0) - 0.5) * 5.0;
		float tar = smoothstep(2.5 - 0.06 - rw, 2.5 - 0.06 + rw, max(e.x, e.y)) * min(1.0, 0.12 / rw);
		float stain = texture(dirt_tex, r * 0.045).r;
		float grit = texture(dirt_tex, r * 0.6).r;
		ALBEDO *= (0.62 + 0.5 * stain) * (0.85 + 0.3 * grit) * (1.0 - 0.45 * tar) * mix(0.9, 1.06, hash(vec3(floor(r / 5.0), 3.0)));
		// Grime (owner, 2026-12-29): soot in big clouds, black along the joints, rust runs, tar patches, puddles.
		float cloud = texture(dirt_tex, r * 0.017 + 0.37).r;
		float speck = texture(dirt_tex, r * 0.21 + 0.71).r;
		ALBEDO = mix(ALBEDO, vec3(0.075, 0.065, 0.06) * (0.7 + 0.6 * grit), smoothstep(0.3, 0.8, cloud * 0.6 + speck * 0.4) * 0.72);
		ALBEDO *= 1.0 - 0.4 * smoothstep(2.0, 2.5, max(e.x, e.y) + (speck - 0.5) * 1.2);
		float rust = texture(dirt_tex, vec2(r.x * 0.5, r.y * 0.04) + 0.13).r;
		ALBEDO = mix(ALBEDO, vec3(0.17, 0.075, 0.035), smoothstep(0.6, 0.78, rust) * 0.45);
		vec2 pq = floor(r / vec2(9.0, 7.0));
		vec2 pin = abs(fract(r / vec2(9.0, 7.0)) - 0.5) * vec2(9.0, 7.0) + (grit - 0.5) * 0.25;
		float mend = step(0.72, hash(vec3(pq, 31.0))) * step(pin.x, 1.0 + 2.2 * hash(vec3(pq, 32.0))) * step(pin.y, 0.7 + 1.6 * hash(vec3(pq, 33.0)));
		ALBEDO = mix(ALBEDO, vec3(0.035, 0.034, 0.038) * (0.7 + 0.7 * grit), mend * 0.85);
		// Graffiti: now and then one over the whole roof, big ones, and small scrawls between them.
		vec2 plot = floor(r / block + 0.5);
		vec4 t = vec4(0.0);
		bool whole = hash(vec3(plot, 41.0)) < 0.3;
		if (whole) {
			t = sprayed(r, block, vec2(0.5), 27.0, 36.0, 1.0, 40.0, stain);
			ALBEDO = mix(ALBEDO, t.rgb * (0.65 + 0.35 * grit), t.a);
		} else {
			t = sprayed(r, 15.0, vec2(0.0), 7.0, 14.0, 0.5, 20.0, stain);
			ALBEDO = mix(ALBEDO, t.rgb * (0.65 + 0.35 * grit), t.a);
		}
		t = sprayed(r, 6.0, vec2(0.0), 2.2, 5.0, whole ? 0.1 : 0.2, 50.0, speck);
		ALBEDO = mix(ALBEDO, t.rgb * (0.65 + 0.35 * grit), t.a);
		// Puddles lie on top of it all: dark, smooth, the sky in them.
		float wet = smoothstep(0.62, 0.68, texture(dirt_tex, r * 0.034 + 0.55).r + (speck - 0.5) * 0.12);
		ALBEDO *= 1.0 - 0.6 * wet;
		ROUGHNESS = mix(roughness, 0.08, wet);
		SPECULAR = mix(0.4, 0.8, wet);
	}
	vec4 hole = opening(style);
	if (style >= 0 && abs(world_normal.y) < 0.5) {
		float u = abs(world_normal.x) > 0.5 ? world_pos.z : world_pos.x;
		vec2 c = vec2(u / cell_width, world_pos.y / cell_height);
		vec2 w = max(fwidth(c), vec2(0.0005));
		float detail = 1.0 - smoothstep(0.25, 0.9, max(w.x, w.y));   // gone once a cell is a few pixels
		float every = own_every;
		float wide = clamp(hole.y, 0.0, 1.0) - clamp(hole.x, 0.0, 1.0);
		float share = wide * (hole.w - hole.z) * (1.0 - 1.0 / every);
		float side_on = 1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
		vec3 sky_in = vec3(0.2, 0.26, 0.34) * side_on * side_on * side_on * (1.0 - city_night);
		vec3 glass = mix(vec3(0.035, 0.05, 0.07), ALBEDO * 0.35 + vec3(0.02, 0.04, 0.06), 0.5);
		if (detail < 0.01) {   // far away: just the average of wall and glass
			ALBEDO = mix(ALBEDO * 0.93, glass + sky_in, share);
		} else {
		vec2 g = fract(c);
		vec2 n = floor(c);
		float open = span(g.x, hole.x, hole.y, w.x) * span(g.y, hole.z, hole.w, w.y);
		float rim = style == 2 ? 0.0 : span(g.x, hole.x - 0.05, hole.y + 0.05, w.x) * span(g.y, hole.z - 0.06, hole.w + 0.05, w.y) - open;
		if (style == 1) {   // thin posts between the panes
			open *= 1.0 - span(g.x, 0.0, 0.035, w.x);
		}
		// A service floor without windows every dozen floors or so, with slats.
		float service = 1.0 - step(0.5, mod(n.y, every));
		open *= 1.0 - service;
		rim *= 1.0 - service;
		// No glass behind a stop's doorway (the lit windows below do the same).
		vec3 off = world_pos - doorway_pos;
		if (abs(dot(off, doorway_out)) < 1.0 && dot(world_normal, doorway_out) > 0.5) {
			float du = abs(world_normal.x) > 0.5 ? doorway_pos.z : doorway_pos.x;
			vec2 a = floor(vec2((du - 1.15) / cell_width, (doorway_pos.y - 0.1) / cell_height));
			vec2 b = floor(vec2((du + 1.15) / cell_width, (doorway_pos.y + 2.4) / cell_height));
			float keep = 1.0 - step(a.x, n.x) * step(n.x, b.x) * step(a.y, n.y) * step(n.y, b.y);
			open *= keep;
			rim *= keep;
		}
		vec3 wall = ALBEDO;
		// The wall: floor joints, panel seams, columns, dirt running down.
		float joint = span(g.y, -0.02, 0.03, w.y);
		wall *= 1.0 - 0.22 * joint * detail;
		if (style == 4) {
			wall *= 1.0 - 0.28 * span(g.x, -0.01, 0.02, w.x) * detail;
			wall *= mix(1.0, 0.86 + 0.24 * hash(vec3(n, 6.0)), detail);
		}
		if (style == 3) {   // columns standing out: lit on one edge, shaded on the other
			float col = 1.0 - span(g.x, 0.2, 0.8, w.x);
			wall *= mix(1.0, 0.8 + 0.42 * col - 0.3 * span(g.x, 0.8, 0.88, w.x), detail);
		}
		wall *= mix(1.0, 0.62 + 0.3 * step(0.5, fract(g.y * 6.0)), service * detail);
		float near = 1.0 - smoothstep(250.0, 700.0, length(VERTEX));
		float dirt = texture(dirt_tex, vec2(u * 0.055, world_pos.y * 0.0028)).r;
		dirt = smoothstep(0.42, 0.95, dirt) * (style == 4 ? 0.5 : (style == 2 ? 0.12 : 0.3));
		dirt += 0.3 * (1.0 - smoothstep(smog_top, smog_top + 160.0, world_pos.y));   // soot off the smog
		wall *= 1.0 - dirt * near;
		wall = mix(wall, wall * 1.28 + 0.02, rim * detail);
		// The glass: dark, each pane a little different, some with blinds; brighter at a flat angle (the sky in it).
		float pane_id = hash(vec3(n, 2.0 + dot(sign(world_normal), vec3(1.0, 2.0, 3.0))));
		glass *= 0.7 + 0.6 * pane_id;
		glass = mix(glass, vec3(0.42, 0.4, 0.36) * (0.5 + 0.5 * pane_id), step(0.86, pane_id) * step(0.45, g.y) * detail);
		glass *= 1.0 - 0.45 * span(g.y, hole.w - 0.09, hole.w + 0.05, w.y) * detail;   // the lintel's shadow
		glass += sky_in;
		float cover = mix(share, open, detail);
		ALBEDO = mix(wall, glass, cover);
		ROUGHNESS = mix(roughness, 0.22, cover);
		SPECULAR = mix(0.4, 0.7, cover);
		}
	}
	// In the smog it's always night; above it, follow the clock. Blend over 30 m at the smog top.
	float night = max(city_night, 1.0 - smoothstep(smog_top - 30.0, smog_top, world_pos.y));
	if (night > 0.01 && !trim && abs(world_normal.y) < 0.5) {
		float along = abs(world_normal.x) > 0.5 ? world_pos.z : world_pos.x;
		vec2 cell = vec2(along / cell_width, world_pos.y / cell_height);
		// Fade to the average when cells get smaller than a few pixels, or a few hundred metres away
		// (air perspective: far windows blur into an even glow).
		float dist = length(VERTEX);
		float far = max(smoothstep(0.25, 0.9, max(fwidth(cell.x), fwidth(cell.y))), smoothstep(180.0, 650.0, dist));
		float glow = 0.36 * lit_fraction * night * far;
		vec3 tint = mix(window_warm, window_cool, 0.5);
		vec2 f = fract(cell);
		// Which window it is, whether it's lit and in what colour: only worked out on a pane, and not where all is even glow
		// (2026-12-29: on every pixel of every wall it took 2-3 ms a frame on a GTX 1050 Ti).
		if (far < 1.0 && f.x >= hole.x && f.x <= hole.y && f.y >= hole.z && f.y <= hole.w) {
			vec2 id = floor(cell);
			float side = dot(sign(world_normal), vec3(1.0, 2.0, 3.0));   // opposite faces differ
			// Each window re-rolls on/off every `period` seconds, with its own period and offset.
			float period = mix(switch_min, switch_max, hash(vec3(id, side + 3.0)));
			float slot = floor(TIME / period + hash(vec3(id.yx, side + 5.0)));
			float pane = step(hash(vec3(id + vec2(slot * 13.0, slot * 7.0), side)), lit_fraction * night);
			if (pane > 0.0) {
				if (style >= 0) {   // no lit windows on a service floor; thin posts in a ribbon
					pane *= step(0.5, mod(id.y, own_every));
					pane *= style == 1 ? step(0.035, f.x) : 1.0;
				}
				// No windows behind a stop's doorway: every cell its frame (2.3 x 2.4 m) touches is plain wall.
				vec3 to_door = world_pos - doorway_pos;
				if (abs(dot(to_door, doorway_out)) < 1.0 && dot(world_normal, doorway_out) > 0.5) {
					float door_along = abs(world_normal.x) > 0.5 ? doorway_pos.z : doorway_pos.x;
					vec2 lo = floor(vec2((door_along - 1.15) / cell_width, (doorway_pos.y - 0.1) / cell_height));
					vec2 hi = floor(vec2((door_along + 1.15) / cell_width, (doorway_pos.y + 2.4) / cell_height));
					pane *= 1.0 - step(lo.x, id.x) * step(id.x, hi.x) * step(lo.y, id.y) * step(id.y, hi.y);
				}
				glow += pane * (1.0 - far);
				tint = mix(mix(window_warm, window_cool, hash(vec3(id.yx, side + 7.0))), tint, far);
			}
		}
		// The glow is far brighter than the haze, so the engine fog alone left it crisp: dim it with
		// distance by the haze above the smog (capped: inside the smog the fog does the job).
		glow *= exp(-dist * min(fog_now_density, 0.004) * window_haze);
		EMISSION = tint * window_energy * glow;
	}
}
