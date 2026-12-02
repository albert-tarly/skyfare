shader_type spatial;
render_mode unshaded, fog_disabled;
// The driver's TV: off it's a dark glossy panel; on it shows a made-up channel (a host blob in
// front of a shifting backdrop, a headline bar and a crawling ticker), switching channels now
// and then, with scanlines and a little static.

uniform float on = 0.0;
uniform float channel_seed = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 uv = UV;
	float t = TIME;
	float ch = floor(t / 2.2 + channel_seed);
	vec3 a = vec3(hash(vec2(ch, 1.0)), hash(vec2(ch, 2.0)), hash(vec2(ch, 3.0)));
	vec3 b = vec3(hash(vec2(ch, 4.0)), hash(vec2(ch, 5.0)), hash(vec2(ch, 6.0)));
	vec3 col = mix(a, b, uv.y + 0.2 * sin(t * 1.3 + uv.x * 6.0));
	// The host: a head and shoulders, bobbing as they talk.
	vec2 head = vec2(0.5 + 0.08 * sin(ch * 3.1), 0.42 + 0.01 * sin(t * 7.0));
	float hd = length((uv - head) * vec2(1.0, 0.75));
	float body = step(0.6, uv.y) * step(abs(uv.x - head.x), 0.2 + (uv.y - 0.6) * 0.5);
	col = mix(col, vec3(0.08, 0.07, 0.1), max(step(hd, 0.11), body));
	// Headline bar and ticker.
	float bar = step(0.78, uv.y) * step(uv.y, 0.88);
	col = mix(col, vec3(0.9, 0.15, 0.2), bar);
	float ticker = step(0.88, uv.y) * step(0.5, fract((uv.x + t * 0.25) * 9.0));
	col = mix(col, vec3(1.0), ticker * 0.5);
	// Scanlines and static.
	col *= 0.85 + 0.15 * sin(uv.y * 400.0);
	col = mix(col, vec3(hash(uv * 300.0 + t)), 0.08);
	// A cut between channels flashes white.
	float cut = 1.0 - smoothstep(0.0, 0.12, fract(t / 2.2 + channel_seed) * 2.2);
	col = mix(col, vec3(1.0), cut * 0.6);
	vec3 off = vec3(0.015, 0.017, 0.02);
	ALBEDO = mix(off, col * 1.6, on);
}
