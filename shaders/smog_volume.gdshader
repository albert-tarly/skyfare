shader_type spatial;
// The city's smog seen from outside (SmogVolume). A box over the city, from the ground up to the
// smog top and south to the city edge. Each pixel measures how far the view ray travels inside it
// before hitting something (the depth buffer) and adds that much brown smog, so from the suburbs or
// from above the streets fill with smog and the tower tops rise out of it. The smog thins out
// smoothly over the top `soft` metres, so there's no straight upper edge.
// Drawn as a full-screen pass (not on the box's faces): the box is far bigger than the camera's view
// distance, and drawing its faces left hard-edged holes where they got clipped. Smog farther than
// `fade_start`..`fade_end` fades out, like everything else does at the edge of the view.
// `strength` is 0 inside the city (the engine fog does it there).
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, blend_mix, fog_disabled, shadows_disabled;

global uniform vec3 smog_view_color;

uniform vec3 box_min = vec3(-6000.0, 0.0, -3500.0);
uniform vec3 box_max = vec3(6000.0, 1050.0, 2485.0);
uniform float soft = 260.0;
uniform float density = 0.012;
uniform float strength = 0.0;
uniform float fade_start = 3000.0;
uniform float fade_end = 3900.0;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);   // a 2x2 quad covering the screen
}

// Height integral of the smog density profile: 1 up to (top - soft), falling linearly to 0 at top.
float column(float y, float top) {
	float b = top - soft;
	if (y <= b) {
		return y;
	}
	float k = min(y, top) - b;
	return b + k - k * k / (2.0 * soft);
}

void fragment() {
	if (strength <= 0.0) {
		discard;
	}
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	v.xyz /= v.w;
	float scene = length(v.xyz);
	vec3 ro = CAMERA_POSITION_WORLD;
	vec3 rd = normalize(mat3(INV_VIEW_MATRIX) * v.xyz);
	// The part of the view ray inside the box, up to whatever the pixel shows.
	vec3 inv = 1.0 / rd;
	vec3 t0 = (box_min - ro) * inv;
	vec3 t1 = (box_max - ro) * inv;
	vec3 lo = min(t0, t1);
	vec3 hi = max(t0, t1);
	float t_in = max(max(max(lo.x, lo.y), lo.z), 0.0);
	float t_out = min(min(min(hi.x, hi.y), hi.z), scene);
	if (t_out <= t_in) {
		discard;
	}
	float y0 = ro.y + rd.y * t_in;
	float y1 = ro.y + rd.y * t_out;
	float travel;
	if (abs(rd.y) > 1e-4) {
		travel = (column(y1, box_max.y) - column(y0, box_max.y)) / rd.y;
	} else {
		travel = (t_out - t_in) * clamp((box_max.y - y0) / soft, 0.0, 1.0);
	}
	float fog = (1.0 - exp(-density * max(travel, 0.0))) * strength;
	fog *= 1.0 - smoothstep(fade_start, fade_end, t_in);
	if (fog < 0.005) {
		discard;
	}
	ALBEDO = smog_view_color;
	ALPHA = clamp(fog, 0.0, 0.98);
}
