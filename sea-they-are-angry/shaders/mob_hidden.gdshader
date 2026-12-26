shader_type spatial;
// A creature behind a house or a wall still shows, as a dull red shape drawn through
// whatever hides it: nothing in the fast game should be able to claw a keeper unseen.
// Drawn over everything, but only where the scene is nearer the camera than the
// creature by a good margin (so its own limbs in front of it don't count), and where what's
// in the way stands higher than any of them do: a wall or a roof. (Through each other they
// were a mass of flat pink, just when there were most of them to look at.)
// Only for a view from above: from behind the shoulder or through a keeper's own eyes, a
// wall is a wall, and what's behind it is anybody's guess. (Each view of a split screen
// goes by its own camera.)
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_back, blend_mix, shadows_disabled;

uniform vec4 color : source_color = vec4(0.95, 0.25, 0.2, 0.5);
// What's still under the sea is not to be seen at all.
uniform float sea_level = -0.6;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

const float TALLEST = 2.5;

varying float from_above;
varying flat float feet;

void vertex() {
	from_above = smoothstep(0.55, 0.75, INV_VIEW_MATRIX[2].y);
	feet = MODEL_MATRIX[3].y;
}

// Whether something tall stands between here and it.
float walled(sampler2D depths, vec2 uv, float z, mat4 from_clip, mat4 to_world) {
	vec4 v = from_clip * vec4(uv * 2.0 - 1.0, texture(depths, uv).r, 1.0);
	v.xyz /= v.w;
	return step(z + 1.3, v.z) * step(feet + TALLEST, (to_world * vec4(v.xyz, 1.0)).y);
}

void fragment() {
	float hidden = step(sea_level + 0.25, (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).y);
	hidden *= walled(depth_tex, SCREEN_UV, VERTEX.z, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
	if (hidden > 0.0) {
		// (A lamp-post's not a wall: it's got to be something wide. They came out striped with red.)
		vec2 by = vec2(0.02 * VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, 0.02);
		float across = walled(depth_tex, SCREEN_UV + vec2(by.x, 0.0), VERTEX.z, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX)
				+ walled(depth_tex, SCREEN_UV - vec2(by.x, 0.0), VERTEX.z, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
		float down = walled(depth_tex, SCREEN_UV + vec2(0.0, by.y), VERTEX.z, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX)
				+ walled(depth_tex, SCREEN_UV - vec2(0.0, by.y), VERTEX.z, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
		hidden *= min(1.0, across) * min(1.0, down);
	}
	float rim = 1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	ALBEDO = color.rgb;
	ALPHA = hidden * from_above * color.a * (0.45 + 0.55 * rim);
}
