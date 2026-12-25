shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
// The flash of a blast (HordeGore.blast): a ball of light with no edge to it, brightest
// through the middle.

uniform vec4 tint : source_color = vec4(1.0, 0.7, 0.3, 0.0);

void fragment() {
	float through = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	ALBEDO = tint.rgb * tint.a * through * through * through;
}
