shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// The sea's own light (what's in it glows where it's stirred) round something adrift:
// a pale green ring of it breathing outward, and sparks.

uniform vec3 tint : source_color = vec3(0.16, 0.85, 0.70);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void fragment() {
	vec2 q = (UV - 0.5) * 2.0;
	float r = length(q);
	float swirl = noise(q * 4.0 + vec2(TIME * 0.35, -TIME * 0.25)) * 0.6 + noise(q * 9.0 - vec2(TIME * 0.5, TIME * 0.2)) * 0.4;
	float body = exp(-r * r * 5.0) * 0.55;
	float wave = fract(TIME * 0.32);
	float off = (r - 0.18 - wave * 0.62) / 0.07;
	float ring = exp(-off * off) * (1.0 - wave);
	float sparks = smoothstep(0.90, 0.99, noise(q * 26.0 + vec2(TIME * 0.6, -TIME * 0.4))) * exp(-r * r * 3.0) * 2.2;
	float edge = 1.0 - smoothstep(0.7, 1.0, r);
	// (Not over what's floating in the middle of it.)
	float clear = mix(0.22, 1.0, smoothstep(0.20, 0.42, r));
	ALBEDO = tint * (body * (0.35 + 0.9 * swirl) + ring * 0.38 * (0.4 + 0.8 * swirl) + sparks) * edge * clear;
}
