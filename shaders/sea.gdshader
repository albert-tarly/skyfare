shader_type spatial;
// The sea south of the suburbs (Coast). Two meshes share this shader:
// - a detailed patch around the camera (wave_amp 1): rolling Gerstner waves, foam on the crests;
// - a huge flat plane for the rest (wave_amp 0), with the patch's square cut out (near_half).
// Both: clear in the shallows (the sand shows through, from the depth buffer), a foam line along
// the shore, two scrolling ripple normal maps that fade with distance, glossy sun highlights.
render_mode blend_mix, cull_back, depth_draw_always;

uniform vec3 deep : source_color = vec3(0.02, 0.13, 0.2);
uniform vec3 shallow : source_color = vec3(0.12, 0.5, 0.52);
uniform vec3 foam_color : source_color = vec3(0.92, 0.95, 0.95);
uniform float shore_z = 4165.0;           // waterline (World.SEA_Z)
uniform float wave_amp = 0.0;             // 1 on the detailed patch, 0 on the far plane
uniform vec2 near_centre = vec2(0.0);     // the detailed patch (world xz), cut out of the far plane
uniform float near_half = 0.0;            // its half size; 0 = no patch
uniform sampler2D ripples : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D foam_noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
// The storm and the smog bank are painted into the sky (sky.gdshader), so the engine's sky
// reflection already shows them in the water.

varying vec3 world_pos;
varying float crest;

// Gerstner wave: adds its displacement and normal terms. d = direction, x = wavelength,
// y = amplitude, z = steepness.
void gerstner(vec2 p, vec2 d, vec3 w, float t, inout vec3 disp, inout vec3 nrm) {
	float k = 6.2832 / w.x;
	float c = sqrt(9.8 / k);
	float f = k * (dot(d, p) - c * t);
	float a = w.y;
	disp += vec3(w.z * a * d.x * cos(f), a * sin(f), w.z * a * d.y * cos(f));
	nrm += vec3(-d.x * k * a * cos(f), -w.z * k * a * sin(f), -d.y * k * a * cos(f));
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	crest = 0.0;
	if (wave_amp > 0.0) {
		vec2 rel = abs(wp.xz - near_centre);
		// Calm towards the patch's edge (meets the flat plane) and in the shallows.
		float amp = wave_amp * (1.0 - smoothstep(near_half * 0.55, near_half * 0.95, max(rel.x, rel.y)))
			* smoothstep(shore_z - 10.0, shore_z + 90.0, wp.z);
		vec3 disp = vec3(0.0);
		vec3 nrm = vec3(0.0, 1.0, 0.0);
		float t = TIME;
		// Swell rolling in towards the beach (-z), plus smaller chop.
		gerstner(wp.xz, normalize(vec2(0.25, -1.0)), vec3(38.0, 0.45 * amp, 0.55), t, disp, nrm);
		gerstner(wp.xz, normalize(vec2(-0.45, -1.0)), vec3(23.0, 0.26 * amp, 0.6), t, disp, nrm);
		gerstner(wp.xz, normalize(vec2(0.8, -0.6)), vec3(13.0, 0.12 * amp, 0.5), t, disp, nrm);
		gerstner(wp.xz, normalize(vec2(-0.9, -0.4)), vec3(7.0, 0.05 * amp, 0.4), t, disp, nrm);
		VERTEX += disp;
		NORMAL = normalize(nrm);
		crest = disp.y / max(0.88 * amp, 0.001);
		wp += disp;
	}
	world_pos = wp;
}

// How far from the camera (m, along its view) the solid thing at `uv` is.
float seen_at(vec2 uv, mat4 inv_projection) {
	vec4 v = inv_projection * vec4(uv * 2.0 - 1.0, texture(depth_tex, uv).r, 1.0);
	return -v.z / v.w;
}

void fragment() {
	if (wave_amp <= 0.0 && near_half > 0.0) {
		vec2 rel = abs(world_pos.xz - near_centre);
		if (max(rel.x, rel.y) < near_half - 1.0) {
			discard;   // the detailed patch is drawn here
		}
	}
	// Water thickness along the view ray, from the depth buffer.
	float surface = -VERTEX.z;
	float thick = seen_at(SCREEN_UV, INV_PROJECTION_MATRIX) - surface;
	// On the smoothed edge of a car in front of the water the depth is the car's, not the ground's: that
	// was a white border of foam round it (owner, 2027-01-01). Look just past the edge.
	if (thick < -0.05) {
		vec2 px = 2.0 / vec2(textureSize(depth_tex, 0));
		thick = -1.0;
		thick = max(thick, seen_at(SCREEN_UV + px, INV_PROJECTION_MATRIX) - surface);
		thick = max(thick, seen_at(SCREEN_UV - px, INV_PROJECTION_MATRIX) - surface);
		thick = max(thick, seen_at(SCREEN_UV + vec2(px.x, -px.y), INV_PROJECTION_MATRIX) - surface);
		thick = max(thick, seen_at(SCREEN_UV + vec2(-px.x, px.y), INV_PROJECTION_MATRIX) - surface);
		if (thick < 0.0) {
			thick = 14.0;   // (something thicker in front on every side: plain water)
		}
	}
	thick = max(thick, 0.0);

	float fn = texture(foam_noise, world_pos.xz * 0.06 + vec2(TIME * 0.02, 0.0)).r;
	float shore_foam = 1.0 - smoothstep(0.0, 0.8 + fn * 1.6, thick);
	// Crest foam: thin streaks stretched along the wave fronts (across the -z swell), only right on
	// the highest crests, not big blobs.
	float streak = texture(foam_noise, world_pos.xz * vec2(0.09, 0.4) + vec2(TIME * 0.015, 0.0)).r;
	float lace = texture(foam_noise, world_pos.xz * 0.5 - vec2(0.0, TIME * 0.03)).r;
	float crest_foam = smoothstep(0.72, 0.97, crest) * smoothstep(0.55, 0.72, streak) * smoothstep(0.35, 0.65, lace) * 0.85;
	float foam = clamp(max(shore_foam * 0.9, crest_foam), 0.0, 1.0);

	vec3 water = mix(shallow, deep, smoothstep(0.0, 14.0, thick));
	ALBEDO = mix(water, foam_color, foam);
	ALPHA = mix(clamp(thick / 5.0, 0.2, 0.94), 1.0, foam);
	ROUGHNESS = mix(0.03, 0.7, foam);
	METALLIC = 0.0;
	SPECULAR = 0.6;

	vec2 uv = world_pos.xz;
	vec3 r1 = texture(ripples, uv * 0.045 + vec2(TIME * 0.012, TIME * 0.008)).rgb;
	vec3 r2 = texture(ripples, uv * 0.11 - vec2(TIME * 0.01, -TIME * 0.017)).rgb;
	NORMAL_MAP = normalize(r1 + r2 - 1.0) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = mix(0.7, 0.1, smoothstep(40.0, 600.0, surface));
}
