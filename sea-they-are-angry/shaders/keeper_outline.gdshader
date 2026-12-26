shader_type spatial;
// The second pass (keeper_ghost.gdshaderinc): the keeper in their own clothes, as if what
// hides them was smoked glass just there, with a tint of the colour that's theirs.
render_mode unshaded, depth_draw_never, cull_back, blend_mix, shadows_disabled;

#include "res://shaders/keeper_ghost.gdshaderinc"

uniform sampler2D skin : source_color, hint_default_white, filter_linear_mipmap;
// 1: its colours are on its vertices (what's in their hands).
uniform float painted = 0.0;
// Their colour, and how much of it.
uniform vec4 tint : source_color = vec4(1.0, 0.8, 0.3, 0.16);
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
	// (Lit from over the watcher's left shoulder, wherever they're looking from.)
	float lit = clamp(dot(normalize(NORMAL), normalize(vec3(-0.55, 0.65, 0.40))), 0.0, 1.0);
	vec3 own = mix(texture(skin, UV).rgb, COLOR.rgb, painted);
	own = mix(own * 1.35 + 0.035, tint.rgb, tint.a);
	ALBEDO = own * light * mix(vec3(0.42, 0.50, 0.66), vec3(1.25, 1.22, 1.15), lit);
	ALPHA = from_above * level * 0.68;
}
