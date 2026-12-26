// White water on the side of something big that stands in the sea: how much of it there is
// `froth_up` metres above the water there. `froth_p` is where on it (world x, z), `froth_t`
// the time, `froth_size` how high it's thrown. It climbs in tongues and falls back, and what
// has been thrown up runs down again in strings. (Needs grain(vec2). The names are long
// because an include's mustn't be the same as anything in what includes it.)
const vec3 FROTH = vec3(0.60, 0.64, 0.64);

float froth(float froth_up, vec2 froth_p, float froth_t, float froth_size) {
	float tongue = grain(froth_p * 0.9 + vec2(froth_t * 0.5, 0.0)) * 0.65 + grain(froth_p * 2.7 - vec2(0.0, froth_t * 0.9)) * 0.35;
	float top = froth_size * (0.25 + 1.3 * tongue * tongue);
	float body = smoothstep(top, top * 0.3, froth_up);
	float holes = grain(froth_p * 4.2 + vec2(0.0, froth_up * 5.0 + froth_t * 2.1)) * 0.6 + grain(froth_p * 11.0 + vec2(froth_up * 13.0 + froth_t * 3.4, 0.0)) * 0.4;
	float strings = smoothstep(0.60, 0.86, grain(froth_p * 7.0 + vec2(0.0, froth_up * 0.6 + froth_t * 1.2))) * smoothstep(top * 2.8, top * 0.6, froth_up);
	return clamp(max(smoothstep(0.12, 0.5, body * 1.3 - holes * 0.8), strings * 0.5), 0.0, 1.0) * step(-4.0, froth_up);
}
