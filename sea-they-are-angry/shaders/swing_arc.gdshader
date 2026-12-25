shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
// The sweep of a boathook (HordeFx.arc), marked on the ground for whoever's looking down on
// it. From behind the keeper the hook itself is there to be seen, and this would be a pale
// floor under it: each view's own camera decides (so each half of a split screen is right).

instance uniform float left = 1.0;

varying float from_above;

void vertex() {
	from_above = smoothstep(0.42, 0.68, INV_VIEW_MATRIX[2].y);
}

void fragment() {
	// Brightest at the hook's end of it, thinning in towards the hands.
	float k = COLOR.a * COLOR.a;
	ALBEDO = vec3(0.60, 0.68, 0.72) * k * left * left * from_above;
}
