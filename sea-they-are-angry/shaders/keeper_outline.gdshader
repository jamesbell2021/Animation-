shader_type spatial;
// The second pass (keeper_ghost.gdshaderinc): the keeper as if what hides them was smoked
// glass just there, a cool shadow of them with their own colour bright along every edge.
// (In their own clothes, a man behind the house was a little brown man on its roof.)
render_mode unshaded, depth_draw_never, cull_back, blend_mix, shadows_disabled;

#include "res://shaders/keeper_ghost.gdshaderinc"

// Their colour.
uniform vec4 tint : source_color = vec4(1.0, 0.8, 0.3, 1.0);
// How light it is about them.
uniform float light = 0.55;

void vertex() {
	from_above = smoothstep(0.52, 0.70, INV_VIEW_MATRIX[2].y);
	POSITION = in_front(PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)));
	// (A hair nearer than the shape it's laid on.)
	POSITION.z += POSITION.w * 0.0000015;
}

void fragment() {
	if (!hidden(VERTEX, depth_tex, SCREEN_UV, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX)) {
		discard;
	}
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = pow(smoothstep(0.18, 0.95, 1.0 - facing), 1.3);
	vec3 inside = vec3(0.045, 0.075, 0.125) + tint.rgb * 0.05;
	ALBEDO = mix(inside, tint.rgb * 1.15, rim) * mix(0.8, 1.2, light);
	ALPHA = from_above * level * mix(0.50, 0.95, rim);
}
