shader_type spatial;
// Something lying on the water (a ring spreading, a patch of foam): a flat sheet that
// rides the waves under it.
render_mode cull_disabled, depth_draw_never;

uniform sampler2D tex : filter_linear_mipmap;
uniform vec4 tint = vec4(0.8, 0.88, 0.9, 0.5);
uniform float sea_y = -0.35;
// How much of the swell is felt here (SeaWaves.calm_at: less by a shore).
uniform float calm = 1.0;

#include "res://shaders/waves.gdshaderinc"

void vertex() {
	vec4 w = MODEL_MATRIX * vec4(VERTEX, 1.0);
	vec2 slope;
	w.y = sea_y + sea_swell(w.xz, slope).y * calm + 0.07;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * w;
}

void fragment() {
	vec4 t = texture(tex, UV);
	ALBEDO = tint.rgb;
	ROUGHNESS = 0.7;
	ALPHA = t.a * tint.a;
}
