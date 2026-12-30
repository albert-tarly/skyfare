shader_type spatial;
// Scratches in the partition glass (glass_carving.gd). Never thinner on screen than a pixel or so, only fainter: in the small
// mirror picture thin lines broke up into dashes. NORMAL = the way across the stroke, UV.x = -1..1 across it, UV2.x = half its width, m.
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

const float OPACITY = 0.7;   // of every mark (owner, 2026-12-30: they were too bright)

varying float half_w;
varying float px;
varying float drawn;

void vertex() {
	float depth = -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z;
	px = max(depth, 0.01) * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	half_w = max(UV2.x, px * 0.4);
	drawn = half_w + px;
	VERTEX += NORMAL * UV.x * drawn;
	COLOR.a *= pow(clamp(UV2.x / half_w, 0.0, 1.0), 0.45);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ALPHA = OPACITY * COLOR.a * (1.0 - smoothstep(half_w - px * 0.5, half_w + px * 0.8, abs(UV.x) * drawn));
}
