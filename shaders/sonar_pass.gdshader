shader_type spatial;
// Sonar overlay, drawn as a second pass on top of world surfaces.
// A red ring expands from `sonar_origin`; surfaces glow as it passes and fade afterwards.
// Not affected by fog, so it reveals geometry hidden in the smog.
render_mode unshaded, blend_add, depth_draw_never, fog_disabled, shadows_disabled;

global uniform vec3 sonar_origin;
global uniform float sonar_time;          // seconds since the last ping, negative = no ping

uniform float speed = 90.0;               // ring speed, m/s
uniform float max_range = 200.0;
uniform float ring_width = 2.5;
uniform float afterglow = 18.0;           // metres behind the ring that keep glowing
uniform float lifetime = 3.2;             // seconds until the whole ping has faded
uniform vec3 ring_color : source_color = vec3(1.0, 0.12, 0.08);

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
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
		float fade = (1.0 - smoothstep(max_range * 0.7, max_range, d))
			* (1.0 - smoothstep(lifetime * 0.6, lifetime, sonar_time));
		c = ring_color * (front * 2.2 + behind * 0.15 + contour * 0.6) * fade;
	}
	ALBEDO = c;
}
