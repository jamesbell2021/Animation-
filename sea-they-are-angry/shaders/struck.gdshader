shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
// A blow landing: the body flashes for a moment (Enemy.flash, Player._flash_hurt). From
// overhead, all of it, so a hit reads in a crowd; from the ground only its very edges catch,
// or it would be a white dummy standing there.

uniform vec3 color : source_color = vec3(1.0, 0.88, 0.70);
uniform float strength = 0.7;

varying float from_above;

void vertex() {
	from_above = smoothstep(0.52, 0.70, INV_VIEW_MATRIX[2].y);
}

void fragment() {
	float edge = 1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	ALBEDO = color * strength * mix(0.02 + 0.28 * edge * edge * edge, 0.09 + 0.55 * edge * edge, from_above);
}
