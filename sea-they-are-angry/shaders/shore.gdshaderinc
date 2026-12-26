// The sea by a shore: how far off it is, and the waves that break on it. For the water itself
// (sea.gdshader) and what lies on it close in (churn.gdshader; SeaWaves.lend_shores gives it
// the same pictures). Wants waves.gdshaderinc before it.

// How far off the shore is, in up to three places: pictures of it baked from the ground
// (Terrain.shore_picture), metres, negative ashore, and the rect each covers (x, z,
// width, depth).
uniform sampler2D shore_0 : filter_linear, repeat_disable;
uniform sampler2D shore_1 : filter_linear, repeat_disable;
uniform sampler2D shore_2 : filter_linear, repeat_disable;
uniform vec4 shore_rect_0 = vec4(9000.0, 9000.0, 1.0, 1.0);
uniform vec4 shore_rect_1 = vec4(9000.0, 9000.0, 1.0, 1.0);
uniform vec4 shore_rect_2 = vec4(9000.0, 9000.0, 1.0, 1.0);

float off_one(sampler2D map, vec4 r, vec2 p) {
	vec2 uv = (p - r.xy) / r.zw;
	vec2 outside = max(max(-uv, uv - vec2(1.0)), vec2(0.0)) * r.zw;
	return textureLod(map, clamp(uv, vec2(0.0), vec2(1.0)), 0.0).r + length(outside);
}

// How far out from the nearest shore: negative ashore.
float shore_dist(vec2 p) {
	return min(min(off_one(shore_0, shore_rect_0, p), off_one(shore_1, shore_rect_1, p)), off_one(shore_2, shore_rect_2, p));
}

// (How much of the sea gets in: waves.gdshaderinc's shelter_at.)
// The breaking wave at p, `sd` metres off: its height, before it falls over.
float surf_height(vec2 p, float sd, float ph) {
	float stand = smoothstep(8.5, 1.9, sd) * smoothstep(0.1, 1.5, sd);
	float c = 0.5 + 0.5 * sin(ph);
	// Long flat troughs between narrow crests.
	return pow(c, 3.2) * stand * surf_size(ph) * surf_run(p) * (0.17 + 0.52 * min(storm, 1.0)) * pow(shelter_at(p), 2.0);
}

// How far the sea stands above its level at p: the swell, dying in the shallows, and the surf
// that takes over from it. (SeaWaves.height, in code.)
float sea_stands(vec2 p) {
	float off = shore_dist(p);
	vec2 slope;
	float h = sea_swell(p, slope).y * (smoothstep(-0.5, 6.0, off) * 0.88 + 0.12) * mix(1.0, shelter_at(p), 0.7);
	if (off < 9.0) {
		h += surf_height(p, off, surf_phase(p, off));
	}
	return h;
}
