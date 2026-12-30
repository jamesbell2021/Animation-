shader_type spatial;
// Moonlight along a keeper's edge: drawn over their own material (as its next pass), it
// lifts them off a dark street without touching the colours of their clothes. Strongest
// on what faces up and away, as light from the sky would be. (No fog on it: their own material
// has had the fog already, and what's added over it would bring the fog's light a second time.
// Their legs went white wherever the mist lay.)
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(0.45, 0.62, 0.95);
uniform float energy = 0.55;
// (By day there's no moon: all that's left is a little of the sky.)
global uniform float daylight;

void fragment() {
	float f = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.8);
	vec3 n = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	ALBEDO = color * energy * mix(1.0, 0.10, daylight) * f * (0.35 + 0.65 * clamp(n.y * 0.6 + 0.4, 0.0, 1.0));
}
