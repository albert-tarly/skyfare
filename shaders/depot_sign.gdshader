shader_type spatial;
render_mode unshaded, fog_disabled;
// The leasing depot's neon sign (depot_sign.gd): a dark board with neon tubes drawn on it: a double frame, a
// crescent moon, twinkling stars, a flying taxi with speed lines running behind it. The words are Label3Ds on top.

uniform vec2 size = vec2(21.0, 6.2);   // metres
const vec3 PINK = vec3(1.0, 0.16, 0.62);
const vec3 CYAN = vec3(0.15, 0.85, 1.0);
const vec3 AMBER = vec3(1.0, 0.62, 0.12);

float rounded(vec2 p, vec2 half_size, float r) {
	vec2 q = abs(p) - half_size + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

float seg(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	return length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0));
}

// A lit tube `d` metres away: white-hot middle, coloured glass, a glow on the board.
vec3 tube(float d, float thick, vec3 color, float on) {
	float aa = max(fwidth(d), 0.004);
	float glass = 1.0 - smoothstep(thick - aa, thick + aa, d);
	float core = 1.0 - smoothstep(thick * 0.2, thick * 0.6 + aa, d);
	vec3 lit = color * (glass * 2.4 + 0.2 * exp(-d * 5.0)) + vec3(1.1) * core;
	return lit * on + color * glass * 0.12 * (1.0 - on);
}

float car(vec2 p) {
	float d = seg(p, vec2(-1.5, -0.3), vec2(-1.45, 0.12));
	d = min(d, seg(p, vec2(-1.45, 0.12), vec2(-0.85, 0.2)));
	d = min(d, seg(p, vec2(-0.85, 0.2), vec2(-0.45, 0.62)));
	d = min(d, seg(p, vec2(-0.45, 0.62), vec2(0.4, 0.62)));
	d = min(d, seg(p, vec2(0.4, 0.62), vec2(0.85, 0.2)));
	d = min(d, seg(p, vec2(0.85, 0.2), vec2(1.55, 0.02)));
	d = min(d, seg(p, vec2(1.55, 0.02), vec2(1.5, -0.3)));
	d = min(d, seg(p, vec2(1.5, -0.3), vec2(-1.5, -0.3)));
	d = min(d, seg(p, vec2(-0.18, 0.8), vec2(0.14, 0.8)));   // the lamp on the roof
	return d;
}

void fragment() {
	vec2 p = (UV - 0.5) * vec2(size.x, -size.y);
	vec3 col = vec3(0.022, 0.012, 0.035) * (0.8 + 0.2 * step(0.04, fract(p.x / 1.5)));
	// Frame: pink outside, a thin cyan one inside.
	col += tube(abs(rounded(p, size * 0.5 - 0.22, 0.7)), 0.085, PINK, 1.0);
	col += tube(abs(rounded(p, size * 0.5 - 0.52, 0.5)), 0.04, CYAN, 1.0);
	// The moon and its stars.
	vec2 m = p - vec2(-8.15, 0.55);
	float moon = max(length(m) - 1.45, 1.25 - length(m - vec2(0.75, 0.35)));
	col += tube(abs(moon), 0.075, AMBER, 1.0);
	for (int i = 0; i < 4; i++) {
		vec2 at = i == 0 ? vec2(-7.45, 0.95) : (i == 1 ? vec2(-9.45, -1.55) : (i == 2 ? vec2(9.3, 1.9) : vec2(-6.6, 2.0)));
		vec2 q = abs(p - at);
		float star = max(q.x + q.y * 5.0, 0.0) - 0.26;
		star = min(star, q.y + q.x * 5.0 - 0.26);
		float blink = 0.35 + 0.65 * step(0.3, fract(TIME * 0.45 + float(i) * 0.37));
		col += tube(max(star * 0.3, 0.0), 0.02, vec3(0.8, 0.85, 1.0), blink);
	}
	// The taxi and the speed lines behind it, lit one after another.
	vec2 c = p - vec2(7.3, -1.25);
	col += tube(car(c), 0.06, AMBER, 1.0);
	col += tube(min(seg(c, vec2(-1.2, -0.52), vec2(-0.6, -0.52)), seg(c, vec2(0.6, -0.52), vec2(1.2, -0.52))), 0.06, CYAN, 1.0);
	float beat = floor(mod(TIME * 6.0, 6.0));
	for (int i = 0; i < 4; i++) {
		float x = 5.35 - float(i) * 0.95;
		float lift = 0.32 * float(i % 2);
		float d = min(seg(p, vec2(x - 0.6, -1.4 + lift), vec2(x, -1.4 + lift)), seg(p, vec2(x - 0.45, -0.82 + lift * 0.4), vec2(x + 0.1, -0.82 + lift * 0.4)));
		col += tube(d, 0.05, PINK, step(float(i), beat));
	}
	// Soft light of the big letters on the board.
	col += PINK * 0.07 * exp(-max(rounded(p - vec2(1.4, 1.0), vec2(7.0, 0.9), 0.8), 0.0) * 1.1);
	ALBEDO = col;
}
