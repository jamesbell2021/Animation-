shader_type spatial;
// Fish feeding at the top (Boil): a ragged patch of sea gone dark with them, and all of it
// going off in little splashes, each one bursting, spreading to a ring and fading. A flat
// sheet that rides the waves under it.
render_mode cull_disabled, depth_draw_never;

// 0 nothing, 1 the thick of it.
uniform float on : hint_range(0.0, 1.0) = 0.0;
uniform float radius = 3.3;
uniform float sea_y = -0.35;
uniform float calm = 1.0;
uniform vec3 foam : source_color = vec3(0.88, 0.93, 0.95);
uniform vec3 deep : source_color = vec3(0.03, 0.06, 0.08);

varying vec2 out_from;

#include "res://shaders/waves.gdshaderinc"

void vertex() {
	vec4 w = MODEL_MATRIX * vec4(VERTEX, 1.0);
	vec2 slope;
	out_from = VERTEX.xz;
	w.y = sea_y + sea_swell(w.xz, slope).y * calm + 0.06;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * w;
}

// Splashes in cells `size` across, each going off again and again in its own time and
// never twice in the same spot. x, the white of it; y, the ring round it.
vec2 pops(vec2 p, float size, float rate, float odds, float seed) {
	vec2 g = p / size;
	vec2 c = floor(g);
	vec2 best = vec2(0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 cc = c + vec2(float(x), float(y));
			float h = sea_hash(cc + seed);
			float t = TIME * rate * (0.7 + 0.6 * h) + h * 17.0;
			float n = floor(t);
			float a = fract(t);
			if (sea_hash(cc * 1.3 + vec2(n * 0.71 + seed, n * 0.37)) > odds) {
				continue;
			}
			vec2 o = vec2(sea_hash(cc + vec2(n * 1.7, seed)), sea_hash(cc.yx + vec2(n * 2.3 + seed, 3.1)));
			vec2 off = g - cc - o;
			// (Lopsided: they were all going somewhere.)
			float d = length(off) * (0.55 + 0.95 * sea_noise(off * 7.0 + h * 40.0));
			float white = smoothstep(0.32 * (1.0 - a) + 0.02, 0.02, d) * (1.0 - a);
			float r = 0.12 + 0.62 * a;
			float by = (d - r) / (0.05 + 0.06 * a);
			float ring = exp(-by * by) * (1.0 - a) * (1.0 - a);
			best = max(best, vec2(white, ring));
		}
	}
	return best;
}

void fragment() {
	float r = length(out_from) / radius + 0.34 * (sea_noise(out_from * 1.1 + TIME * 0.35) - 0.5);
	float thick = (1.0 - smoothstep(0.45, 1.0, r)) * on;
	vec2 big = pops(out_from, 1.05, 1.4, 0.72, 3.0);
	vec2 mid = pops(out_from + 11.0, 0.56, 2.0, 0.72, 9.0);
	vec2 fine = pops(out_from + 23.0, 0.27, 2.8, 0.64, 17.0);
	float white = max(max(big.x, mid.x * 0.95), fine.x * 0.8);
	float ring = max(max(big.y * 0.65, mid.y * 0.5), fine.y * 0.3);
	float f = clamp(white * 1.5 + ring, 0.0, 1.0) * smoothstep(0.02, 0.5, thick);
	// Under it the water's ruffled, and dark with fish.
	float dark = 0.62 * thick;
	ALBEDO = mix(deep, foam, f);
	ROUGHNESS = 0.55;
	SPECULAR = 0.3;
	ALPHA = clamp(max(f * 0.95, dark), 0.0, 1.0);
}
