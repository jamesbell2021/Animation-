shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;
// A glowing point that always faces the camera (Look.glint): a creature's eyes, a match, a
// flare. Far off it's as big and as bright as it has to be to be seen; close to it draws in
// to a small hot point with a faint halo, not a ball of light.

uniform vec3 color : source_color = vec3(1.0);

varying flat float far_off;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	far_off = smoothstep(4.0, 15.0, length(CAMERA_POSITION_WORLD - at));
	float size = mix(0.42, 1.0, far_off);
	vec4 v = VIEW_MATRIX * vec4(at, 1.0);
	v.xy += VERTEX.xy * size;
	POSITION = PROJECTION_MATRIX * v;
}

void fragment() {
	float d = min(length(UV - 0.5) * 2.0, 1.0);
	float far_look = 2.5 * (d < 0.25 ? mix(1.0, 0.55, d * 4.0) : 0.55 * (1.0 - d) / 0.75);
	float near_look = 0.45 * pow(1.0 - d, 2.4) + 1.3 * exp(-d * d * 70.0);
	// (By alpha, so fog on it stays inside the glow.)
	ALBEDO = color * 2.5;
	ALPHA = mix(near_look, far_look, far_off) / 2.5;
}
