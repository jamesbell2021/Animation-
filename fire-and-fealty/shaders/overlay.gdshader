shader_type spatial;
// Hex markers laid over the board, in the console's half-and-half blending.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform float pulse = 0.0;
global uniform vec2 snap_res;

void vertex() {
	vec4 clip = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	if (clip.w > 0.05) {
		vec2 grid = snap_res * 0.5;
		clip.xy = floor(clip.xy / clip.w * grid + 0.5) / grid * clip.w;
	}
	clip.z += 0.0004 * clip.w;
	POSITION = clip;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a * (1.0 - pulse * (0.5 + 0.5 * sin(TIME * 5.0)));
}
