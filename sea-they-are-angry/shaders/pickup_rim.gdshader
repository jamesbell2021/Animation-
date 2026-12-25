shader_type spatial;
// Round the edge of a thing that's there to be picked up, in its own colour, so that it
// can be told from what's just lying about: laid over its materials (material_overlay).
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(1.0, 0.8, 0.4);
uniform float strength = 1.0;

void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
	float beat = 0.65 + 0.35 * sin(TIME * 3.4);
	ALBEDO = color * rim * 0.62 * beat * strength;
	ALPHA = 1.0;
}
