shader_type spatial;
// A soft vertical haze curtain behind a CloudWall: fills the gaps between the puffs (smog bank)
// or darkens the sky behind the storm front. Densest at the bottom, fading out over `fade` metres
// below `top` (no straight edge), with slow soft streaks. Fog by hand like cloud_puff.gdshader.
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled, fog_disabled;

global uniform float fog_now_density;
global uniform vec3 fog_now_color;

uniform vec3 color : source_color = vec3(0.45, 0.36, 0.22);
uniform float opacity = 0.9;
uniform float top = 800.0;                // world height where it has faded out completely
uniform float fade = 300.0;
uniform float near_fade = 120.0;
uniform float max_dist = 1000000.0;
uniform float shade_low = 0.7;            // colour multiplier at the bottom (darker) ..
uniform float shade_high = 1.05;          // .. and at the top
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float n = texture(noise_tex, world_pos.xy * vec2(0.0007, 0.0012) + vec2(TIME * 0.002, 0.0)).r;
	float h = top - fade * (0.6 + 0.8 * n);   // a soft, uneven upper edge
	float a = opacity * (1.0 - smoothstep(h - fade * 0.5, top, world_pos.y));
	a *= 0.8 + 0.4 * n;
	float dist = distance(world_pos, CAMERA_POSITION_WORLD);
	a *= smoothstep(near_fade * 0.25, near_fade, dist);
	float u = clamp(world_pos.y / top, 0.0, 1.0);
	vec3 col = color * mix(shade_low, shade_high, u) * (0.9 + 0.2 * n);
	float fog = 1.0 - exp(-fog_now_density * dist);
	col = mix(col, fog_now_color, fog);
	a *= 1.0 - smoothstep(0.5, 0.9, fog);                   // gone where the fog would hide it
	a *= 1.0 - smoothstep(max_dist * 0.6, max_dist, dist);
	ALBEDO = col;
	ALPHA = clamp(a, 0.0, 1.0);
}
