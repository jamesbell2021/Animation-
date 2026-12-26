shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
// The water wound round where a great arm means to come down (sea_arm.gd): the sea's own
// foam dragged round and in, and down a dark throat you can see into; and when the blow's
// coming, a red light coming up it from whatever's down there. A flat card, a metre from
// middle to edge; the hole in it is in how it's looked at.

uniform sampler2D foam_tex : filter_linear_mipmap, repeat_enable;
// How much there is of it (0 to 1), how far it has turned (radians), and how near the blow
// is (0: it's only lurking there; 1: get out of the way).
uniform float much = 0.0;
uniform float turned = 0.0;
uniform float danger = 0.0;

const vec3 FOAM = vec3(0.165, 0.245, 0.390);
const vec3 DEEP = vec3(0.002, 0.009, 0.015);
const vec3 HOT = vec3(0.56, 0.022, 0.009);
// How deep it goes, against how wide it is.
const float HOW_DEEP = 0.62;

// It's a mark for whoever's looking down on it: from the deck there's less of it.
varying float from_above;
// The way the eye's looking, over the card for each metre down (in the card's own measure).
varying vec3 ray;

void vertex() {
	from_above = smoothstep(0.28, 0.62, INV_VIEW_MATRIX[2].y);
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	ray = wp - CAMERA_POSITION_WORLD;
	ray.xz /= max(length(MODEL_MATRIX[0].xyz), 0.01);
	ray.y /= max(length(MODEL_MATRIX[0].xyz), 0.01);
}

// How far down the water is, so far from the middle of it.
float sunk(float l) {
	float a = clamp(1.0 - l / 0.86, 0.0, 1.0);
	return HOW_DEEP * a * a * (1.6 - 0.6 * a);
}

// The foam's picture wound round, `reps` whole pictures to a turn (or there'd be a seam) and
// drawn out along the way it goes; no finer than there are pixels to show it (`px`: how much
// of the card one covers).
vec3 wound(float round_, float in_, float reps, float l, float px) {
	float size = float(textureSize(foam_tex, 0).x);
	float lod = log2(max(px * reps * size / (TAU * max(l, 0.1)), 1.0));
	return textureLod(foam_tex, vec2((round_ + in_ * 0.70) * reps, in_ * reps * 0.34), lod).rgb;
}

void fragment() {
	vec2 card = UV * 2.0 - 1.0;
	if (length(card) > 1.0) {
		discard;
	}
	float px = max(length(dFdx(card)), length(dFdy(card)));
	// Down along the look till it meets the water.
	vec2 lean = ray.xz / max(-ray.y, 0.35 * length(ray));
	vec2 p = card;
	for (int i = 0; i < 6; i++) {
		p = mix(p, card + lean * sunk(length(p)), 0.75);
	}
	float l = length(p);
	float round_ = atan(p.y, p.x) / TAU;
	float in_ = log(max(l, 0.03));
	float spin = turned / TAU;
	vec3 f1 = wound(round_ + spin, in_, 2.0, l, px);
	vec3 f2 = wound(round_ + spin * 1.35, in_ + 1.7, 4.0, l, px);
	float thick = f1.r * 0.5 + f2.r * 0.5;
	float web = clamp(f1.g * 0.62 + f2.g * 0.52, 0.0, 1.0);
	float heaps = thick * 0.72 + web * 0.42 + (f1.b - 0.5) * 0.30;
	// Its edge is all rags.
	float out_ = l + (f1.b - 0.5) * 0.30 + (f2.b - 0.5) * 0.14;
	// Three long arms of white go round it and in, out of a collar of broken water.
	float arm = 0.5 + 0.5 * cos(TAU * (round_ + spin + in_ * 0.55) * 3.0);
	float collar = smoothstep(0.34, 0.68, out_) * (1.0 - smoothstep(0.74, 0.99, out_));
	float trail = arm * smoothstep(0.10, 0.40, l) * (1.0 - smoothstep(0.62, 0.92, out_));
	float broke = clamp(collar * (0.34 + 0.62 * arm) + trail * 0.66, 0.0, 1.0);
	float body = smoothstep(1.0 - broke * 0.64, 1.35 - broke * 0.64, heaps);
	float left = smoothstep(1.04 - broke * 0.85, 1.50 - broke * 0.85, web) * 0.5;
	float foam = max(body, left) * smoothstep(0.0, 0.2, broke);
	// Dark down in it, and the side of it that faces the moon the paler.
	float down = sunk(l) / HOW_DEEP;
	float wall = 0.86 - 0.34 * dot(p / max(l, 0.001), vec2(0.35, 0.94)) * smoothstep(0.0, 0.4, down) * smoothstep(0.04, 0.3, l);
	vec3 lit = FOAM * wall * mix(1.0, 0.16, smoothstep(0.0, 0.75, down)) * mix(0.50, 1.15, smoothstep(0.55, 1.0, thick));
	// The light comes from the bottom of it: strong there, and catching what goes round above.
	float glow = down * down;
	float veil = smoothstep(0.25, 0.85, f1.b * 0.55 + f2.b * 0.55);
	vec3 under = DEEP + HOT * danger * glow * mix(0.22, 0.95, veil);
	lit += HOT * danger * 0.55 * smoothstep(0.12, 0.8, down);
	float cover = 0.92 * (1.0 - smoothstep(0.34, 0.95, out_));
	ALBEDO = mix(under, lit, foam);
	ALPHA = clamp(much * mix(clamp(cover, 0.0, 1.0), 0.95, foam), 0.0, 0.95) * mix(0.3, 1.0, from_above);
}
