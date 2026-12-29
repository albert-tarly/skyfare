shader_type spatial;
// Sonar overlay, drawn as a second pass on top of world surfaces.
// A red ring expands from `sonar_origin`; surfaces glow as it passes and fade afterwards.
// Not affected by fog, so it reveals geometry hidden in the smog.
// A damaged sonar (`sonar_glitch` > 0) reaches less far and its ring breaks up into flickering
// patches with gaps, so parts of the world stay dark.
render_mode unshaded, blend_add, depth_draw_never, fog_disabled, shadows_disabled;

global uniform vec3 sonar_origin;
global uniform float sonar_time;          // seconds since the last ping, negative = no ping
global uniform float sonar_range;         // metres the ping reaches (set per ping by Sonar)
global uniform float sonar_glitch;        // 0 = healthy .. 1 = barely working

uniform float speed = 90.0;               // ring speed, m/s
uniform float ring_width = 2.5;
uniform float afterglow = 18.0;           // metres behind the ring that keep glowing
uniform float lifetime = 3.2;             // seconds until the whole ping has faded
uniform vec3 ring_color : source_color = vec3(1.0, 0.12, 0.08);

varying vec3 world_pos;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// No ping: nothing to draw. Every corner in one spot = no pixels, instead of drawing the
	// whole city a second time for nothing.
	if (sonar_time < 0.0 || sonar_time > lifetime) {
		VERTEX = vec3(0.0);   // (not POSITION: writing it anywhere switches the normal placing off, ping or not)
	}
}

void fragment() {
	vec3 c = vec3(0.0);
	if (sonar_time >= 0.0) {
		float d = distance(world_pos, sonar_origin);
		float r = sonar_time * speed;
		float front = 1.0 - smoothstep(0.0, ring_width, abs(d - r));
		float behind = d < r ? exp(-(r - d) / afterglow) : 0.0;
		// faint contour lines behind the ring help read shapes
		float contour = smoothstep(0.88, 1.0, fract(d / 5.0)) * behind;
		float fade = (1.0 - smoothstep(sonar_range * 0.7, sonar_range, d))
			* (1.0 - smoothstep(lifetime * 0.6, lifetime, sonar_time));
		float mask = 1.0;
		if (sonar_glitch > 0.0) {
			// Patches by direction from the car (and by distance band), re-rolled ~12 times a second.
			vec3 dir = normalize(world_pos - sonar_origin + vec3(0.001));
			vec3 cell = floor(dir * 7.0) + vec3(floor(d / 12.0), floor(sonar_time * 12.0), 0.0);
			mask = step(sonar_glitch * 0.8, hash(cell));
			mask *= 1.0 - sonar_glitch * 0.5 * step(0.5, hash(vec3(floor(sonar_time * 20.0))));
		}
		c = ring_color * (front * 2.2 + behind * 0.15 + contour * 0.6) * fade * mask;
	}
	ALBEDO = c;
}
