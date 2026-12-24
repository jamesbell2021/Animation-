shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// An eye going by under the water: the kraken's (kraken_eye.gdshader), pale gold with a
// bar of a pupil lying across it, swimming and breaking up with what's over it. `open`
// is its lid, `seen` how near the top it is.

uniform vec3 gold : source_color = vec3(0.80, 0.86, 0.42);
uniform float open = 1.0;
uniform float seen = 1.0;
uniform float seed = 0.0;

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
	float edge = 1.0 - smoothstep(0.62, 0.97, length(q));
	vec2 bend = vec2(noise(q * 2.6 + vec2(TIME * 0.8, seed)), noise(q * 2.6 + vec2(seed + 9.0, -TIME * 0.7))) - 0.5;
	q += bend * 0.13 + (vec2(noise(q * 9.0 + TIME * 1.7), noise(q * 9.0 - TIME * 1.5 + 5.0)) - 0.5) * 0.06;
	float r = length(q);
	float disc = 1.0 - smoothstep(0.44, 0.56, r);
	float halo = exp(-r * r * 4.2) * 0.20;
	// Its lid comes down over it.
	disc *= smoothstep(-0.08, 0.08, 0.60 * open - abs(q.y));
	// (The bar lies across its eye, along the way it's going by: seen end on it'd be a cat's.)
	vec2 b = abs(q) - vec2(0.31, 0.03);
	float bar = length(max(b, vec2(0.0))) + min(max(b.x, b.y), 0.0) - 0.045;
	disc *= mix(0.03, 1.0, smoothstep(-0.015, 0.045, bar));
	disc *= mix(1.0, 0.55, smoothstep(0.25, 0.52, r));
	float caustic = 0.70 + 0.60 * noise(q * 6.0 + vec2(TIME * 1.1, -TIME * 0.7));
	ALBEDO = gold * (disc * 0.72 * caustic + halo * open) * seen * edge;
}
