shader_type canvas_item;
// The menu logo as a neon sign that now and then loses contact for a moment. The blinks are driven
// by menu.gd (_neon_stutter, in step with the buzz sound): it sets `dim` for a few frames.

uniform float dim = 0.0;                 // 0 = fully lit, 1 = off

void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	c.rgb *= 1.0 - dim;
	COLOR = c;
}
