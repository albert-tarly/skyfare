shader_type spatial;
render_mode unshaded;
// The city's neon signs (CityGen._sign): a board of lit glass with brighter tubes on it. One material for all of them; each
// box brings its own look: UV = metres from the middle of the face, UV2 = half the face's size, COLOR.rgb = its neon
// colour, COLOR.a = its design in 255ths: frame (4) + 4 * picture (0 none, 1-7) + 32 * second colour (3) + 96 * blank
// (no words: the picture sits big in the middle). CityGen._sign puts the words where `spot` leaves room for them.
// (Fog on: in the smog a sign shows no further than anything else.)

// How brightly the board itself shines in its neon colour, and the tubes on it (owner, 2026-12-29: "shined brightly").
uniform float board_light = 0.9;
uniform float tube_light = 2.4;

// Linear light, like COLOR: cyan, orange, pink; yellow stands in for one too close to the board's own colour.
const vec3 PALETTE[3] = vec3[3](vec3(0.03, 0.78, 1.0), vec3(1.0, 0.25, 0.01), vec3(1.0, 0.03, 0.32));
const vec3 YELLOW = vec3(1.0, 0.68, 0.02);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float rounded(vec2 p, vec2 half_size, float r) {
	vec2 q = abs(p) - half_size + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

float seg(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	return length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0));
}

// A lit tube `d` metres away. Far away it can't get thinner than a pixel: wider and dimmer instead (no shimmer).
vec3 tube(float d, float thick, vec3 color, float px) {
	float t = max(thick, px * 0.7);
	float dim = thick / t;
	float glass = 1.0 - smoothstep(t - px * 0.5, t + px * 0.5, d);
	float core = 1.0 - smoothstep(t * 0.2, t * 0.6 + px * 0.5, d);
	return (color * tube_light * glass + vec3(0.45) * core) * dim + color * 0.16 * exp(-d * 3.2);
}

// Pictures, about 1 unit in radius: distance to their lines.
float picture(vec2 p, int kind) {
	float d = 10.0;
	if (kind == 1) {   // noodle bowl with steam
		d = abs(length(p - vec2(0.0, 0.05)) - 0.8);
		d = p.y > 0.05 ? length(vec2(abs(p.x) - 0.8, p.y - 0.05)) : d;
		d = min(d, seg(p, vec2(-0.95, 0.05), vec2(0.95, 0.05)));
		for (int i = -1; i < 2; i++) {
			float x = p.x - float(i) * 0.38 - 0.08 * sin(p.y * 9.0);
			d = min(d, length(vec2(x, max(abs(p.y - 0.58) - 0.26, 0.0))));
		}
	} else if (kind == 2) {   // cocktail glass
		d = seg(p, vec2(-0.75, 0.75), vec2(0.75, 0.75));
		d = min(d, seg(vec2(abs(p.x), p.y), vec2(0.75, 0.75), vec2(0.0, -0.05)));
		d = min(d, seg(p, vec2(0.0, -0.05), vec2(0.0, -0.8)));
		d = min(d, seg(p, vec2(-0.42, -0.8), vec2(0.42, -0.8)));
		d = min(d, seg(p, vec2(0.1, 0.35), vec2(0.62, 1.0)));
	} else if (kind == 3) {   // five-pointed star
		for (int i = 0; i < 5; i++) {
			float a = 1.5708 + float(i) * 2.51327;
			d = min(d, seg(p, vec2(cos(a), sin(a)) * 0.95, vec2(cos(a + 2.51327), sin(a + 2.51327)) * 0.95));
		}
	} else if (kind == 4) {   // heart
		vec2 q = vec2(abs(p.x), p.y);
		d = q.y > 0.3 || q.x > 0.82 ? abs(length(q - vec2(0.42, 0.35)) - 0.43) : 10.0;
		d = min(d, seg(q, vec2(0.78, 0.12), vec2(0.0, -0.85)));
	} else if (kind == 5) {   // lightning
		d = seg(p, vec2(0.25, 0.95), vec2(-0.45, -0.05));
		d = min(d, seg(p, vec2(-0.45, -0.05), vec2(0.35, 0.1)));
		d = min(d, seg(p, vec2(0.35, 0.1), vec2(-0.25, -0.95)));
	} else if (kind == 6) {   // moon
		d = abs(max(length(p) - 0.9, 0.75 - length(p - vec2(0.45, 0.2))));
	} else {   // planet with a ring
		d = abs(length(p) - 0.55);
		vec2 q = mat2(vec2(0.94, 0.34), vec2(-0.34, 0.94)) * p;
		float ring = abs(length(q * vec2(1.0, 3.4)) - 1.0) * 0.42;
		d = min(d, length(p) < 0.55 && q.y > 0.0 ? d : ring);
	}
	return d;
}

void fragment() {
	vec2 h = UV2;
	vec2 p = UV;
	float px = max(max(fwidth(p.x), fwidth(p.y)), 0.0005);
	int design = int(round(COLOR.a * 255.0));
	int frame = design % 4;
	int pic = (design / 4) % 8;
	vec3 main_color = COLOR.rgb;
	vec3 second = PALETTE[(design / 32) % 3];
	second = distance(second, main_color) < 0.5 ? YELLOW : second;
	bool blank = design >= 96;
	vec3 col = vec3(0.012, 0.008, 0.02) + main_color * 0.008;
	if (min(h.x, h.y) > 0.6) {   // the broad faces; the thin edges stay a dark box
		float small = min(h.x, h.y);
		float thick = clamp(small * 0.035, 0.07, 0.17);
		float edge = clamp(small * 0.1, 0.25, 0.55);
		float seed = hash(h);
		// One sign in seven has a bad contact in its frame.
		float beat = step(0.86, seed) * step(0.72, hash(vec2(floor(TIME * 9.0), seed))) * step(0.6, fract(TIME * 0.13 + seed));
		float on = 1.0 - 0.85 * beat;
		if (frame == 0) {   // double frame, two colours
			col += tube(abs(rounded(p, h - edge, small * 0.22)), thick, main_color, px) * on;
			col += tube(abs(rounded(p, h - edge - thick * 4.0, small * 0.16)), thick * 0.55, second, px);
		} else if (frame == 1) {   // a row of bulbs running round the edge
			vec2 q = h - edge * 1.15;
			float along = abs(p.x) / q.x > abs(p.y) / q.y ? p.y * sign(p.x) : -p.x * sign(p.y);
			float line = abs(rounded(p, q, 0.05));
			float gap = 0.95;
			float n = floor(along / gap);
			float bulb = length(vec2(line, (fract(along / gap) - 0.5) * gap));
			float lit = 0.3 + 0.7 * step(0.5, fract((n + floor(TIME * 5.0)) / 3.0 + 0.01));
			float shown = 1.0 - smoothstep(0.25, 0.8, px);   // far away: an even line
			col += mix(tube(line, thick * 0.6, main_color, px) * 0.8, tube(bulb, thick * 1.35, main_color, px) * lit, shown);
			col += tube(abs(rounded(p, h - edge * 0.4, 0.1)), thick * 0.4, second, px);
		} else if (frame == 2) {   // cut corners and brackets
			vec2 q = abs(p) - (h - edge);
			float cut = max(max(q.x, q.y), (q.x + q.y) * 0.7071 + small * 0.2);
			col += tube(abs(cut), thick, main_color, px) * on;
			vec2 k = abs(p) - (h - edge - thick * 5.0);
			float bracket = max(abs(max(k.x, k.y)), max(-k.x - h.x * 0.45, -k.y - h.y * 0.45));
			col += tube(bracket, thick * 0.6, second, px);
		} else {   // two bars, above and below; a wide sign has chevrons on the move at its ends
			float bars = min(length(vec2(max(abs(p.x) - h.x + edge, 0.0), abs(p.y) - h.y + edge)),
				length(vec2(max(abs(p.x) - h.x * 0.8 + edge, 0.0), abs(p.y) - h.y + edge + thick * 4.0)));
			col += tube(bars, thick, main_color, px) * on;
			float side = h.x - edge - abs(p.x);
			float chevron = abs(fract((side - abs(p.y) * 0.5) / 0.9 - TIME * 0.7) - 0.5) * 0.9;
			float room = step(side, 0.95) * step(0.0, side) * step(abs(p.y), h.y * 0.35) * step(h.y, h.x);
			col += second * 1.6 * room * (1.0 - smoothstep(thick * 0.6, thick * 0.6 + max(px, 0.03), chevron));
		}
		// The picture: big in the middle of a blank sign, else left of the words or above them.
		if (pic > 0) {
			vec2 spot = vec2(0.0);
			float r = small * 0.62;
			if (!blank) {
				bool wide = h.x > h.y;
				r = small * (wide ? 0.5 : 0.52);
				spot = wide ? vec2(-h.x + h.y * 0.95, 0.0) : vec2(0.0, h.y - h.x * 0.95);
			}
			vec2 q = (p - spot) / r;
			if (max(abs(q.x), abs(q.y)) < 1.7) {
				col += tube(picture(q, pic) * r, thick * 0.75, second, px) * (blank ? on : 1.0);
			}
		}
		// The words' own light on the board.
		col += main_color * 0.014 * exp(-max(rounded(p, h * 0.5, small * 0.3), 0.0) * 0.5);
		// The lit glass behind it all: brightest in the middle, and dark right under a tube, so the tube keeps its own colour.
		float covered = clamp(max(col.r, max(col.g, col.b)) - 0.3, 0.0, 1.0);
		col += main_color * board_light * mix(0.45, 1.0, smoothstep(0.0, -small * 0.45, rounded(p, h, small * 0.1))) * (1.0 - covered);
	}
	ALBEDO = col;
}
