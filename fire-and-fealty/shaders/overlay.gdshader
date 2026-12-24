shader_type spatial;
// Hex markers laid over the board, in the console's half-and-half blending.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://shaders/snap.gdshaderinc"
uniform float pulse = 0.0;
global uniform vec2 snap_res;

void vertex() {
	// All of these lie flat on the table.
	vec4 clip = snapped((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, MODELVIEW_NORMAL_MATRIX * vec3(0.0, 1.0, 0.0), PROJECTION_MATRIX, snap_res);
	clip.z += 0.0004 * clip.w;
	POSITION = clip;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a * (1.0 - pulse * (0.5 + 0.5 * sin(TIME * 5.0)));
}
