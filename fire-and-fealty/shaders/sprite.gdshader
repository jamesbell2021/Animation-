shader_type spatial;
// Billboards for flame, smoke, sparks and markers, drawn from a MultiMesh in one call, furthest first (Effects._draw_all).
// INSTANCE_CUSTOM: x = cell in the 4x4 sheet, y = 1 to stand upright, z = roll, w = glow.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://shaders/steady.gdshaderinc"
uniform sampler2DArray tex : filter_linear_mipmap, repeat_disable;
uniform float cells = 4.0;
global uniform bool smooth_picture;
varying flat float layer;

void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = mix(INV_VIEW_MATRIX[1].xyz, normalize(vec3(0.0, 1.0, 0.0) + INV_VIEW_MATRIX[1].xyz * 0.35), INSTANCE_CUSTOM.y);
	float c = cos(INSTANCE_CUSTOM.z);
	float s = sin(INSTANCE_CUSTOM.z);
	vec2 q = mat2(vec2(c, s), vec2(-s, c)) * VERTEX.xy;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(centre + (right * q.x + up * q.y) * size, 1.0);
	layer = INSTANCE_CUSTOM.x;
}

void fragment() {
	vec4 t = smooth_picture ? texture(tex, vec3(UV, layer), calm) : blocky(tex, UV, layer);
	ALPHA = t.a * COLOR.a;
	if (!smooth_picture) {
		// The console faded things by dropping more and more pixels from a 4x4 pattern.
		ivec2 p = ivec2(FRAGCOORD.xy) % 4;
		float d = float((p.x * 5 + p.y * 7 + p.x * p.y * 3) % 16) / 16.0;
		if (t.a < 0.5 || d >= COLOR.a) {
			discard;
		}
		ALPHA = 1.0;
	}
	ALBEDO = t.rgb * COLOR.rgb;
}
