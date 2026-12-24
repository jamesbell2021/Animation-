shader_type spatial;
// The kraken's eye: a pale gold iris, ringed dark, and an octopus's pupil, a bar lying
// level across it. It looks along -Z. It takes the light (the lamp's most of all) and
// glows a little of its own; `dull` is the milk of a blinded or a dying eye.

uniform vec3 gold : source_color = vec3(1.0, 0.86, 0.35);
uniform vec3 milk : source_color = vec3(0.60, 0.64, 0.66);
uniform float glow = 0.7;
uniform float dull = 0.0;
/// How wide the pupil stands open, 0 a slit to 1.
uniform float open = 0.5;

varying vec3 dir;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float grain(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	dir = normalize(VERTEX);
}

void fragment() {
	vec3 d = normalize(dir);
	float x = atan(d.x, -d.z);
	float y = asin(clamp(d.y, -1.0, 1.0));
	float off = acos(clamp(-d.z, -1.0, 1.0));
	// The pupil: a long rounded bar, drooping a little at its ends.
	vec2 q = abs(vec2(x, y + 0.10 * x * x)) - vec2(0.56, mix(0.02, 0.17, open));
	float bar = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - 0.07;
	float w = max(fwidth(bar), 0.012);
	float pupil = 1.0 - smoothstep(-w, w, bar);
	float round_ = atan(y, x);
	float fibre = grain(vec2(round_ * 14.0, off * 3.0)) * 0.6 + grain(vec2(round_ * 34.0, off * 7.0)) * 0.4;
	vec3 iris = gold * mix(0.5, 1.12, fibre);
	// Hot round the pupil, amber further out, then the dark rim.
	iris = mix(iris, gold * vec3(0.78, 0.42, 0.16), smoothstep(0.25, 1.0, off) * 0.75);
	iris += gold * 0.35 * smoothstep(0.22, 0.0, bar);
	float rim = smoothstep(0.98, 1.22, off);
	iris = mix(iris, vec3(0.05, 0.03, 0.03), rim);
	vec3 blind = milk * mix(0.75, 1.0, fibre);
	blind = mix(blind, milk * 0.55, pupil * 0.5);
	vec3 col = mix(mix(iris, vec3(0.004), pupil), blind, dull);
	ALBEDO = col;
	EMISSION = col * glow * (1.0 - dull) * (1.0 - rim);
	ROUGHNESS = 0.06;
	SPECULAR = 0.6;
}
