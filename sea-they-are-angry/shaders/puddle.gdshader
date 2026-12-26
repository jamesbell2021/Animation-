shader_type spatial;
// Water standing on Kirkhaven's paving, and the wet along the quay's edge: a dark skin over
// the stones, as strong as the vertices say, smooth enough for the lamps to lie in.
render_mode blend_mix, depth_draw_opaque, cull_back;

#include "res://shaders/wet_shine.gdshaderinc"

void fragment() {
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a;
	// (As smooth as the wet stone's own standing water, and no smoother: the lamps' images in
	// it are to shine, not to burn white holes in the street.)
	ROUGHNESS = 0.10;
	SPECULAR = 0.62;
	f0 = 0.16 * SPECULAR * SPECULAR;
	moon = moon_glint * 0.12;
}
