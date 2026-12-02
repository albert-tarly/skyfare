shader_type canvas_item;
// The menu logo as a neon sign: a slow "breathing" glow, and now and then a quick stutter where the
// tube dims for a frame or two, like a real neon sign with a tired transformer.

uniform float breathe = 0.08;            // how much the slow pulse changes the brightness
uniform float stutter = 0.45;            // how far it dims in a stutter

float hash(float x) {
	return fract(sin(x * 91.3458) * 47453.5453);
}

void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	float slow = 1.0 - breathe + breathe * sin(TIME * 1.7);
	// Every ~1/14 s a new roll; about once in 4-5 s a short run of dim frames.
	float tick = floor(TIME * 14.0);
	float burst = step(0.985, hash(floor(tick / 3.0)));
	float dim = burst * step(0.4, hash(tick)) * stutter;
	c.rgb *= slow * (1.0 - dim);
	COLOR = c;
}
