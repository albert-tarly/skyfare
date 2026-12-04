// A police searchlight's beam in the smog: a soft additive cone, brightest at the lamp and along its axis.
// Fog off on purpose: the beam is the light the smog scatters.
// Mesh: a CylinderMesh of `height`, its narrow top (+Y) at the lamp.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 tint : source_color = vec3(1.0, 0.95, 0.82);
uniform float strength = 0.55;
uniform float height = 38.0;

varying float near_lamp;

void vertex() {
	near_lamp = clamp(VERTEX.y / height + 0.5, 0.0, 1.0);   // 1 at the lamp, 0 at the far end
}

void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float core = facing * facing;                  // the cone's middle, not its rim
	ALBEDO = tint;
	float lens_soft = smoothstep(1.0, 0.95, near_lamp);   // no hard tube right at the lens (seen from the cab)
	ALPHA = strength * core * near_lamp * near_lamp * lens_soft;
}
