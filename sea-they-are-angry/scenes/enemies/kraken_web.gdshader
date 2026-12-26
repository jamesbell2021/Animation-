shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// The skin between two of the kraken's arms, near their roots: hung between the same two
// curves the arms themselves are swept along (kraken_arm.gdshader), so it never parts
// from them. The mesh is a flat sheet: UV.x from one arm to the other, UV.y from the
// body out.

uniform vec3 one[18];
uniform vec3 two[18];
/// How far out along the arms it runs, in points of the curve: at the arms, and at the
/// middle of its hem.
uniform float reach = 11.0;
uniform float hem = 5.0;
uniform vec3 middle;
uniform float sea = -0.35;
uniform float awash = 1.0;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 pale : source_color = vec3(1.0);
uniform float clock = 0.0;
/// Told apart from the other webs by this (its folds, its ragged hem).
uniform float which = 0.0;

varying vec3 upward;
varying vec3 across;
varying vec3 outward;

vec3 along_one(float f) {
	int i = clamp(int(f), 0, 16);
	return mix(one[i], one[i + 1], f - float(i));
}

vec3 along_two(float f) {
	int i = clamp(int(f), 0, 16);
	return mix(two[i], two[i + 1], f - float(i));
}

vec3 sheet(vec2 q) {
	float edge = abs(q.x * 2.0 - 1.0);
	float f = q.y * mix(hem, reach, pow(edge, 2.2));
	vec3 a = along_one(f), b = along_two(f);
	vec3 p = mix(a, b, q.x);
	float wide = distance(a, b);
	float open = 4.0 * q.x * (1.0 - q.x);
	vec3 out_ = p - middle;
	out_.y *= 0.3;
	out_ = normalize(out_ + vec3(0.0001));
	// It bellies out and sags between the arms, and gathers in folds toward the body.
	p += (out_ * 0.14 - vec3(0.0, 0.03, 0.0)) * wide * open * q.y;
	// (Raised between the arms only: raised at the arms too, it came out through them.)
	p.y += 0.55 * smoothstep(0.0, 0.3, q.y) * smoothstep(0.0, 0.7, open);
	p += (out_ + vec3(0.0, 0.6, 0.0)) * sin(q.x * 25.1 + which * 2.1 + 0.6 * sin(clock * 0.7)) * 0.11 * open * smoothstep(0.1, 0.5, q.y);
	p.y += 0.12 * sin(clock * 1.3 + q.x * 3.0 + middle.x) * open * q.y;
	// Near the water it floats, awash, rather than sinking out of sight.
	p.y += max(sea + 0.10 - p.y, 0.0) * 0.92 * smoothstep(0.08, 0.35, q.y) * awash;
	return p;
}

void vertex() {
	vec3 p = sheet(UV);
	vec3 du = sheet(UV + vec2(0.02, 0.0)) - sheet(UV - vec2(0.02, 0.0));
	vec3 dv = sheet(UV + vec2(0.0, 0.03)) - sheet(max(UV - vec2(0.0, 0.03), vec2(0.0)));
	vec3 n = cross(du, dv);
	VERTEX = p;
	NORMAL = dot(n, n) > 0.0000001 ? normalize(n) : vec3(0.0, 1.0, 0.0);
	NORMAL *= sign(NORMAL.y + 0.0001);
	upward = (VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	across = (VIEW_MATRIX * vec4(du / max(length(du), 0.0001), 0.0)).xyz;
	outward = (VIEW_MATRIX * vec4(dv / max(length(dv), 0.0001), 0.0)).xyz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float grain(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

// How high its surface stands (metres), at so many metres across it and out: pleats that
// run from the body to the hem, and finer ones between them.
float relief(vec2 m) {
	return 0.105 * grain(vec2(m.x * 2.3, m.y * 0.30)) + 0.036 * grain(vec2(m.x * 6.1, m.y * 1.1) + 7.0);
}

void fragment() {
	// Its hem is ragged, with nicks torn out of it.
	float torn = 0.10 * grain(vec2(UV.x * 13.0, which * 5.0)) + 0.05 * grain(vec2(UV.x * 41.0, which * 3.0 + 9.0));
	float left = 1.0 - torn - UV.y;
	if (left < 0.0) {
		discard;
	}
	vec3 n = normalize(upward);
	bool under = dot(n, VIEW) < 0.0;
	// It wears the arms' own hide, from their own sheet: their backs' on top, stretched thin
	// over the middle, and their bellies' underneath. So where it leaves an arm it's the
	// same skin.
	float edge = abs(UV.x * 2.0 - 1.0);
	float s = UV.y * mix(hem, reach, pow(edge, 2.2)) / 32.0;
	vec2 at = vec2(s, under ? mix(0.275, 0.24, edge) : mix(0.02, 0.16, edge));
	vec4 t = texture(albedo_tex, at);
	vec3 g = texture(normal_tex, at).xyz * 2.0 - 1.0;
	vec2 m = vec2(UV.x * 7.0 + which * 11.0, UV.y * 9.0);
	float mottle = grain(m * 0.9) * 0.6 + grain(m * 2.7 + 5.0) * 0.4;
	float open = 1.0 - edge * edge;
	vec3 c = t.rgb * mix(1.0, 0.55 + 0.8 * mottle, open);
	float vein = pow(abs(sin(UV.x * 12.56 + 1.6 * grain(vec2(UV.y * 7.0, which)) + 0.7 * sin(UV.y * 9.0))), 18.0);
	vein = open * max(vein, 0.7 * pow(abs(sin(UV.y * 17.0 + 5.0 * grain(vec2(UV.x * 9.0, which + 4.0)))), 26.0));
	c = mix(c, c * (under ? vec3(0.62, 0.34, 0.34) : vec3(1.6, 0.85, 0.75)), vein * 0.7);
	c = mix(c, vec3(0.26, 0.17, 0.15) * (0.7 + 0.5 * mottle), smoothstep(0.22, 0.0, left) * 0.5 * open);
	ALBEDO = c * pale;
	float h = relief(m) * open;
	float e = 0.05;
	vec2 slope = vec2(relief(m + vec2(e, 0.0)) * open - h, relief(m + vec2(0.0, e)) * open - h) / e;
	n = normalize(n * max(g.z, 0.2) + across * (g.y * sign(0.5 - UV.x) - slope.x) + outward * (g.x - slope.y));
	NORMAL = under ? -n : n;
	ROUGHNESS = min(t.a, 0.55) * (0.6 + 0.5 * mottle);
	SPECULAR = 0.5;
	RIM = 0.3;
	RIM_TINT = 0.5;
	// Thin enough, away from the arms, for a light behind it to come through red.
	BACKLIGHT = vec3(0.20, 0.07, 0.05) * (1.0 - 0.6 * vein) * smoothstep(0.45, 1.0, open);
}
