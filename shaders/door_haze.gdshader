shader_type spatial;
// Glowing yellow haze filling a building's doorway (fares.gd _build_gate): a few of these slices stacked
// in the shallow corridor, so a passenger walking in sinks behind more and more of them and vanishes
// into the light. `floor_glow` mode: the lit patch the doorway throws onto the floor in front (additive,
// brightest at the door, fading out and widening a little).
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 tint : source_color = vec4(1.0, 0.78, 0.35, 1.0);
uniform float strength = 0.45;      // opacity of one slice at its densest
uniform float energy = 1.6;         // how bright it glows
uniform float seed = 0.0;           // each slice drifts differently
uniform bool floor_glow = false;
// Floor patch (gate space: x across the doorway, z out of it; the quad starts at z0 and is size long):
uniform vec2 size = vec2(2.6, 3.0);
uniform float z0 = 0.05;
uniform float door_z = 0.72;          // the sliding door's plane
uniform float half_open = 0.9;        // half the doorway's width
uniform float open = 0.0;             // 0 shut .. 1 open (Cutscenes moves the door)
uniform float slide = -2.05;          // how far (and which way along x) the door slides when open
uniform vec3 src = vec3(0.0, 1.7, -0.6);   // where the light seems to come from, inside

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 uv = UV;
	if (floor_glow) {
		// The light through the doorway: a floor point is lit if the line from the light to it passes
		// through the part of the opening the door doesn't cover (so the patch takes the doorway's shape,
		// widens outwards and is cut off by the sliding door).
		float x = (uv.x - 0.5) * size.x;
		float z = z0 + uv.y * size.y;
		float lit;
		if (z < door_z) {
			lit = 1.0 - smoothstep(half_open - 0.04, half_open, abs(x));
		} else {
			float k = (door_z - src.z) / (z - src.z);
			float xd = x * k;
			float soft = 0.02 + 0.05 * (z - door_z);
			float in_open = 1.0 - smoothstep(half_open - soft, half_open, abs(xd));
			float c = slide * open;
			float covered = 1.0 - smoothstep(half_open + 0.03, half_open + 0.03 + soft, abs(xd - c));
			lit = in_open * (1.0 - covered);
		}
		float along = 1.0 - smoothstep(0.0, size.y, z - z0);
		float a = lit * along * along * smoothstep(0.0, 0.15, open);
		ALBEDO = tint.rgb * energy;
		ALPHA = clamp(a * strength, 0.0, 1.0);
	} else {
		// Soft edges, denser low down, slowly rolling smog.
		float edge = smoothstep(0.0, 0.12, uv.x) * smoothstep(1.0, 0.88, uv.x)
			* smoothstep(0.0, 0.03, uv.y);   // (no fade at the bottom: it sits on the floor)
		vec2 q = uv * vec2(3.0, 4.0) + vec2(seed * 7.3, TIME * 0.25 + seed * 3.1);
		float n = noise(q) * 0.6 + noise(q * 2.3 + vec2(TIME * 0.1, 0.0)) * 0.4;
		float dens = mix(0.75, 1.15, n) * mix(1.1, 0.8, 1.0 - uv.y);
		ALBEDO = tint.rgb * energy * mix(0.85, 1.2, n);
		ALPHA = clamp(strength * dens * edge, 0.0, 1.0);
	}
}
