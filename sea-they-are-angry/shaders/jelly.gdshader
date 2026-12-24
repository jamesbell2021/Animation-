shader_type spatial;
// A moon jelly just under the surface: its bell squeezes and lets go, its arms trail
// after, and it is mostly not there. Drawn through the sea the way a fish is
// (shaders/swimmer.gdshader).
render_mode cull_disabled, depth_draw_never;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform float sea_y = -0.35;
#include "res://shaders/waves.gdshaderinc"

varying float rim;
varying float there;

void vertex() {
	float beat = sin(INSTANCE_CUSTOM.x + TIME * 1.7);
	float r = length(VERTEX.xz);
	float squeeze = 1.0 - 0.13 * max(beat, 0.0) * smoothstep(0.1, 0.5, r);
	VERTEX.xz *= squeeze;
	VERTEX.y += (0.05 * beat - 0.02) * (1.0 - r);
	float hang = max(0.0, -VERTEX.y);
	VERTEX.x += sin(TIME * 1.1 + INSTANCE_CUSTOM.x + hang * 6.0) * 0.12 * hang;
	VERTEX.z += cos(TIME * 0.9 + INSTANCE_CUSTOM.x + hang * 5.0) * 0.12 * hang;
	rim = smoothstep(0.3, 0.5, r);
	vec4 w = MODEL_MATRIX * vec4(VERTEX, 1.0);
	there = INSTANCE_CUSTOM.w * smoothstep(0.16, 0.5, normalize(INV_VIEW_MATRIX[3].xyz - w.xyz).y);
	vec4 clip = PROJECTION_MATRIX * VIEW_MATRIX * w;
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	vec2 slope;
	float plane = sea_y + sea_swell(w.xz, slope).y + 0.14 + 0.25 * storm;
	if (w.y < plane && eye.y > plane + 0.05) {
		vec3 q = eye + (w.xyz - eye) * ((plane - eye.y) / (w.y - eye.y));
		vec4 qc = PROJECTION_MATRIX * VIEW_MATRIX * vec4(q, 1.0);
		clip.z = qc.z / qc.w * clip.w;
	}
	POSITION = clip;
}

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb;
	// The rings in it show strongest.
	float ring = clamp((c.r - c.g) * 3.0, 0.0, 1.0);
	ALBEDO = c * 0.8;
	EMISSION = c * 0.06;
	ROUGHNESS = 0.4;
	ALPHA = (0.16 + 0.22 * rim + 0.4 * ring) * there;
}
