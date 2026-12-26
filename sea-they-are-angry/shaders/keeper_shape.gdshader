shader_type spatial;
// The first of the two passes that show a keeper through a wall (keeper_ghost.gdshaderinc):
// nothing to see, only how near each hidden part of them is.
render_mode unshaded, depth_draw_always, cull_back, blend_mix, shadows_disabled;

#include "res://shaders/keeper_ghost.gdshaderinc"

void vertex() {
	from_above = smoothstep(0.52, 0.70, INV_VIEW_MATRIX[2].y);
	POSITION = in_front(PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)));
}

void fragment() {
	if (from_above * level < 0.01 || !hidden(VERTEX, depth_tex, SCREEN_UV, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX)) {
		discard;
	}
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}
