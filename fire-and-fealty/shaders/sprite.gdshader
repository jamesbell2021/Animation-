shader_type spatial;
// Billboards for flame, smoke, sparks and markers, drawn from a MultiMesh in one call.
// INSTANCE_CUSTOM: x = cell in the 4x4 sheet, y = 1 to stand upright, z = roll, w = glow.
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D tex : filter_nearest, repeat_disable;
varying flat float stipple;

void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = mix(INV_VIEW_MATRIX[1].xyz, normalize(vec3(0.0, 1.0, 0.0) + INV_VIEW_MATRIX[1].xyz * 0.35), INSTANCE_CUSTOM.y);
	float c = cos(INSTANCE_CUSTOM.z);
	float s = sin(INSTANCE_CUSTOM.z);
	vec2 q = mat2(vec2(c, s), vec2(-s, c)) * VERTEX.xy;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(centre + (right * q.x + up * q.y) * size, 1.0);
	float cell = INSTANCE_CUSTOM.x;
	UV = (vec2(mod(cell, 4.0), floor(cell / 4.0)) + UV * 0.98 + 0.01) / 4.0;
	stipple = COLOR.a;
}

void fragment() {
	vec4 t = texture(tex, UV);
	// Fading is done by dropping more and more pixels from a 4x4 pattern.
	ivec2 p = ivec2(FRAGCOORD.xy) % 4;
	float d = float((p.x * 5 + p.y * 7 + p.x * p.y * 3) % 16) / 16.0;
	if (t.a < 0.5 || d >= stipple) {
		discard;
	}
	ALBEDO = t.rgb * COLOR.rgb;
}
