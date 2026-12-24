shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;
// Sixteen years on the bottom, laid over whatever's under it (a material_overlay): slime
// and weed thick below and thinning upward, scabs of barnacle, and everything running
// with water. `top` is how high up it the growth is thickest (its own space).

uniform float top = 0.5;
uniform float above = 1.6;

varying vec3 at;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hash(i), hash(i + vec3(1.0, 0.0, 0.0)), u.x), mix(hash(i + vec3(0.0, 1.0, 0.0)), hash(i + vec3(1.0, 1.0, 0.0)), u.x), u.y);
	float b = mix(mix(hash(i + vec3(0.0, 0.0, 1.0)), hash(i + vec3(1.0, 0.0, 1.0)), u.x), mix(hash(i + vec3(0.0, 1.0, 1.0)), hash(i + vec3(1.0, 1.0, 1.0)), u.x), u.y);
	return mix(a, b, u.z);
}

void vertex() {
	at = VERTEX;
}

void fragment() {
	float big = noise(at * vec3(1.6, 1.1, 1.6)) * 0.6 + noise(at * vec3(4.3, 2.4, 4.3)) * 0.4;
	float runs = noise(vec3(at.x * 11.0, at.y * 0.9, at.z * 11.0));
	float fine = noise(at * 17.0);
	float low = 1.0 - smoothstep(top, top + above, at.y);
	float slime = smoothstep(0.62 - low * 0.42, 0.86 - low * 0.30, big * 0.6 + runs * 0.4);
	float scab = smoothstep(0.70, 0.78, noise(at * 6.5 + 4.0) * 0.6 + low * 0.24) * smoothstep(0.42, 0.62, fine);
	vec3 weed = mix(vec3(0.012, 0.020, 0.010), vec3(0.055, 0.060, 0.020), fine);
	ALBEDO = mix(weed, vec3(0.42, 0.40, 0.33) * (0.55 + 0.45 * fine), scab);
	// (The paint that's left is dull and stained.)
	ALPHA = clamp(max(slime * 0.93, scab) + 0.42 + 0.30 * runs, 0.0, 0.97);
	ROUGHNESS = mix(0.22, 0.7, scab);
	SPECULAR = 0.6;
}
