shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
// The water wound round where a great arm means to come down (sea_arm.gd): a dark throat,
// foam torn into threads and dragged down round it, and a broken lip as wide as the blow.
// When the blow's coming, what's under it shows up through the throat, hot. A flat card, a
// metre from middle to edge.

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
// How much there is of it (0 to 1), how far it has turned (radians), and how near the blow
// is (0: it's only lurking there; 1: get out of the way).
uniform float much = 0.0;
uniform float turned = 0.0;
uniform float danger = 0.0;

const vec3 FOAM = vec3(0.50, 0.60, 0.70);
const vec3 DEEP = vec3(0.004, 0.016, 0.026);
const vec3 HOT = vec3(0.95, 0.075, 0.020);

// It's a mark for whoever's looking down on it: from the deck there's less of it.
varying float from_above;

void vertex() {
	from_above = smoothstep(0.28, 0.62, INV_VIEW_MATRIX[2].y);
}

// The noise, `reps` times round, no finer than there are pixels to show it (`px`: how much
// of the card one covers).
float wound_noise(vec2 at, float reps, float l, float px) {
	return textureLod(noise, at, log2(max(px * reps * 128.0 / (TAU * max(l, 0.12)), 1.0))).r;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float l = length(p);
	float px = max(length(dFdx(p)), length(dFdy(p)));
	if (l > 1.0) {
		discard;
	}
	float round_ = atan(p.y, p.x) / TAU;
	float in_ = log(max(l, 0.03));
	// Round it and in towards the middle at once: threads lie along that, each a good way
	// round, the ones nearer the middle dragged further. (Whole numbers of the noise go
	// round, or there'd be a seam.)
	float wound = round_ + turned / TAU + in_ * 0.62;
	float a = wound_noise(vec2(wound * 3.0, in_ * 0.22 + 0.1), 3.0, l, px);
	float b = wound_noise(vec2(wound * 8.0 + 0.3, in_ * 0.40 + 0.6 + turned * 0.013), 8.0, l, px);
	float c = wound_noise(vec2(wound * 15.0, in_ * 0.80 - turned * 0.031), 15.0, l, px);
	float threads = smoothstep(0.50, 0.70, a * 0.44 + b * 0.38 + c * 0.18);
	threads *= smoothstep(0.16, 0.62, l) * (1.0 - smoothstep(0.84, 0.97, l));
	// The lip: heaped up here, gone there.
	float ragged = textureLod(noise, vec2(round_ * 4.0 + turned / TAU * 4.0, 0.71), 0.0).r;
	float at = 0.885 + (ragged - 0.5) * 0.16;
	float lip = smoothstep(at - 0.17, at, l) * (1.0 - smoothstep(at, at + 0.07, l));
	lip *= 0.35 + 0.85 * smoothstep(0.38, 0.62, b * 0.6 + c * 0.4);
	// What's under it: a glow up the throat, breaking up as the water goes round over it.
	// (Round the throat, not in it: the very middle is a hole.)
	float glow = exp(-pow((l - 0.36) * 3.6, 2.0)) * (0.10 + 1.3 * b * a);
	float foam = clamp(threads * 0.72 + lip, 0.0, 1.0);
	float throat = 0.88 * (1.0 - smoothstep(0.30, 0.98, l));
	vec3 lit = mix(FOAM, vec3(1.0, 0.24, 0.10), danger * mix(0.88, 0.35, smoothstep(0.25, 0.9, l))) * mix(0.50, 1.0, smoothstep(0.15, 0.75, l));
	vec3 under = DEEP + HOT * glow * danger;
	float cover = clamp(max(throat, danger * glow * 0.8), 0.0, 1.0);
	ALBEDO = mix(under, lit * (0.75 + 0.6 * lip), foam);
	ALPHA = clamp(much * mix(cover, 0.95, foam), 0.0, 0.95) * mix(0.3, 1.0, from_above);
}
