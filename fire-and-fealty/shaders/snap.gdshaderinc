// Puts a corner on a whole pixel, as a PlayStation did, without disturbing what is in front of what.
//
// Moving only x and y tilts the whole face a little, so two layers lying close together (a page on a book, paint
// on a tin) would trade places as the camera moves. Instead the corner slides along its own face to the pixel, so
// every face stays exactly in its own plane. `v` and `n` are the corner and its face's normal, seen from the camera.
vec4 snapped(vec3 v, vec3 n, mat4 proj, vec2 res) {
	vec4 clip = proj * vec4(v, 1.0);
	if (clip.w < 0.05) {
		return clip;
	}
	vec2 grid = res * 0.5;
	vec2 to = floor(clip.xy / clip.w * grid + 0.5) / grid;
	vec3 ray = vec3((to.x + proj[2][0]) / proj[0][0], (to.y + proj[2][1]) / proj[1][1], -1.0);
	float across = dot(n, ray);
	float w = clip.w;
	if (abs(across) > 0.0001) {
		// A face seen nearly edge-on would slide a very long way for one pixel: eight pixels' worth is plenty.
		float most = 8.0 * w / (abs(proj[1][1]) * grid.y);
		w = clamp(dot(n, v) / across, w - most, w + most);
	}
	return vec4(to * w, proj[3][2] - proj[2][2] * w, w);
}
